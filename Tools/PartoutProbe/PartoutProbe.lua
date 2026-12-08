-- PartoutProbe: what Parse Partout's guild features (#9 invite requests, #18
-- the Annuaire) need to know about the live client, measured rather than
-- assumed. A ForeverProbe module: /fp partout for the commands, /fp steps
-- partout <name> for the procedures.
--
-- Three procedures (docs/FOREVER-PROBE.md says what each measures and why):
--   owner    the owner, two accounts in the guild, no invite rights: guild
--            state and strings, the guild info text, addon messages between
--            two clients, a whisper sent from a click, from a timer and from
--            a chat link's click.
--   officer  an officer with invite rights and a consenting non-member: the
--            invite from a click, what comes back (sent, declined, joined,
--            already in a guild, nobody by that name), whisper + invite in one
--            click, the notes written from a click.
--   annuaire the owner's two clients (#18): the roster's completeness (with
--            "show offline" on and off), rank names, the guild info text's
--            version marker from a click, a GUILD query answered 2-5 s later
--            by an addon WHISPER to the sender string the GUILD message
--            carried, and whether a member can rewrite their own public note.
--            The other client answers by itself: it only needs the probe.
-- Groupes.lua adds the group board's (#6): finder, onglet, groupes, instance.
--
-- Rules (ForeverProbe's guide): lines go to /fp and PartoutProbeDB.log, never
-- to chat; the only chat lines are deliberate stimuli (the link to click).
-- Nothing another player wrote is logged: a whisper is logged by shape only,
-- and the name it came from stays in memory for the whisper back. Other
-- players' names (the whisperer, the target, anyone in a system line) are
-- logged as a label and a shape ("the target [2 words]"), never spelled out:
-- a system line is logged as the global it matches and its arguments' shapes,
-- or by its shape alone when it matches none; notes by shape and by whether
-- they hold our marker, never their text; GUIDs by shape.
-- Addon messages use a test prefix of their own, never the addon's.

local ADDON, NS = ...
local MAX_LOG = 3000
local PREFIX = "ParsePartoutT"          -- the test prefix (Parse Partout's dev mode uses it too)
local COLLECT = 10                       -- seconds: any line after an attempt is collected, and a plain wait ends
local RECORD = 300                       -- seconds: guild lines are still collected for the attempt (join, decline)
local NOBODY = "Zzqx Qzzv"               -- a name nobody has, for the "not found" result
local MARKER = "PartoutProbe"            -- the note text the officer procedure writes

local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local function say(msg) Probe:Say(msg) end
local show = Probe.Show

local REPLY_MIN, REPLY_SPAN = 2, 3      -- seconds: the annuaire reply waits 2-5 s, as the addon's will
local REPLY_WATCH = 5                    -- seconds: system lines after that reply are logged (a "No player named" line?)
local NOTE_WAIT = 5                      -- seconds: the other client re-reads the roster before answering a note query
-- Retail's rank flag 10 is "Edit Public Note": flags[i] is GUILDCONTROL_OPTION<i>
-- (Blizzard_GuildControlUI.lua:103 and 424-431). The client's own label for it
-- is logged next to the value, so the reading can be checked.
local EDIT_PUBLIC_NOTE = 10

-- In-memory state for the procedures; never saved (names of other players).
local state = {
    target = nil,        -- the officer procedure's non-member, /fp partout target <name>
    whisperer = nil,     -- who last whispered us (owner procedure), for the whisper back
    alt = nil,           -- the owner's offline character, /fp partout alt <name> (core invites, #107)
    third = nil,         -- a consenting third character, /fp partout tiers <name> (suggestions, #107)
    pongs = {},          -- { { from, channel, n } } answers to our pings
    pingN = 0,
    attempt = nil,       -- { what, name, t, lines } the action being watched
    linkResult = nil,    -- the chat link's click: { ok, err }
    timerResult = nil,   -- the timer whisper: { ok, err }
    replyWatch = nil,    -- { t, n }: our annuaire whisper reply was just sent
    ann = {              -- the annuaire procedure
        n = 0, askAt = nil, route = {},   -- queries sent; route[n] = { channel, sender (shape), at, same }
        noteN = 0, notes = {}, phase = {},  -- note queries; notes[n] = what the other client sees; phase.edit / .restore = n
    },
}

-- A dotted global path read with rawget, so a strict stub never trips.
local function get(path)
    local v = _G
    for part in path:gmatch("[^.]+") do
        if type(v) ~= "table" then return nil end
        v = rawget(v, part)
    end
    return v
end

local function secret(v)
    local is = get("issecretvalue")
    return is ~= nil and is(v) == true
end

local function plainString(v)
    return type(v) == "string" and not secret(v)
end

-- A chat test stimulus: a line this probe writes to chat ON PURPOSE (the
-- link the owner clicks). Diagnostics never come here.
local function stimulus(msg) print("|cffe8b03aPartoutProbe|r " .. msg) end

--------------------------------------------------------------------------------
-- Guild strings: the localized globals, turned into patterns
--------------------------------------------------------------------------------

-- The globals a guild invite can answer with. ERR_GUILD_* is read whole
-- from _G (whatever this build has); these are the others worth having.
-- Not ERR_INVITE_PLAYER_S: that is the GROUP invite ("You have invited %s to
-- join your group."), and counting it as a guild line put an invited
-- player's name in the saved log (#18).
local EXTRA_GLOBALS = { "ERR_ALREADY_IN_GUILD_S", "ERR_ALREADY_INVITED_TO_GUILD_S",
    "ERR_BAD_PLAYER_NAME_S", "ERR_CHAT_PLAYER_NOT_FOUND_S", "ERR_PLAYER_NOT_FOUND_S" }

local function guildGlobals()
    local names = {}
    for k, v in pairs(_G) do
        if type(k) == "string" and k:find("^ERR_GUILD_") and plainString(v) then names[#names + 1] = k end
    end
    for _, k in ipairs(EXTRA_GLOBALS) do
        if plainString(rawget(_G, k)) then names[#names + 1] = k end
    end
    table.sort(names)
    return names
end

-- A format string as an anchored pattern: magic characters escaped, each
-- %s / %d / %n$s a capture (GuildSpy's Patterns.lua approach, names with spaces).
local function toPattern(fmt)
    local p = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")   -- "%1$s" is now "%1%$s"
    p = p:gsub("%%%d%%%$[sd]", "(.+)"):gsub("%%[sd]", "(.+)")
    return "^" .. p .. "$"
end

-- { { name, pattern, hasCaptures } } for a list of globals. A string with no
-- %s has no capture: its match is the whole line, never an argument. With
-- minLiteral, a string with fewer fixed characters is left out ("%s" alone
-- would match every line).
local function patternsOf(names, minLiteral)
    local out = {}
    for _, name in ipairs(names) do
        local ok, p = pcall(toPattern, rawget(_G, name))
        local fixed = ok and #p:gsub("%(%.%+%)", ""):gsub("%%(.)", "%1") - 2
        if ok and fixed >= (minLiteral or 0) then out[#out + 1] = { name, p, p:find("(.+)", 1, true) ~= nil } end
    end
    return out
end

local patterns   -- the guild strings, built on first use
local function guildPatterns()
    if not patterns then patterns = patternsOf(guildGlobals()) end
    return patterns
end

-- Every other ERR_* string of this client: they name a line that isn't a
-- guild one (a group invite, a "No player named") without logging its text,
-- which can hold anyone's name. Built on first use, from whatever this build has.
local others
local function otherPatterns()
    if others then return others end
    local guild, names = {}, {}
    for _, name in ipairs(guildGlobals()) do guild[name] = true end
    for k, v in pairs(_G) do
        if type(k) == "string" and k:find("^ERR_") and not guild[k] and plainString(v) and v ~= "" then
            names[#names + 1] = k
        end
    end
    table.sort(names)
    others = patternsOf(names, 6)
    return others
end

-- Under pcall: toPattern leaves a "%f" or a trailing "%" as it is, and Lua
-- only rejects those when a match reaches them.
local function matchIn(list, line)
    for _, e in ipairs(list) do
        local caps = { pcall(string.match, line, e[2]) }
        if caps[1] and caps[2] then
            table.remove(caps, 1)
            return e[1], e[3] and caps or {}
        end
    end
    return nil
end

-- The guild global a line matches and its captures, or nil.
local function whichGlobal(text)
    if not plainString(text) then return nil end
    return matchIn(guildPatterns(), Probe.Plain(text))
end

-- Any ERR_ global a line matches (guild ones first), its captures, and
-- whether it is a guild line; nil when it matches none.
local function whichAny(text)
    if not plainString(text) then return nil end
    local line = Probe.Plain(text)
    local g, caps = matchIn(guildPatterns(), line)
    if g then return g, caps, true end
    g, caps = matchIn(otherPatterns(), line)
    if g then return g, caps, false end
    return nil
end

--------------------------------------------------------------------------------
-- Reading the guild state
--------------------------------------------------------------------------------

local function one(label, path, ...)
    local fn = get(path)
    local r = Probe.Pack(Probe:Try(label or path, fn, ...))
    if r[1] then
        local out = {}
        for i = 2, r.n do out[#out + 1] = show(r[i]) end
        say(label .. " = " .. (#out > 0 and table.concat(out, ", ") or "(nothing)"))
    end
    return r[1] == true, r[2]
end

-- The roster row of a name ("First Surname"), as plain values, or nil.
local function rosterRow(name)
    if not plainString(name) then return nil end
    local okN, n = Probe:Try("GetNumGuildMembers", get("GetNumGuildMembers"))
    if not okN or type(n) ~= "number" or secret(n) then return nil end
    for i = 1, n do
        local r = Probe.Pack(Probe:Try("GetGuildRosterInfo", get("GetGuildRosterInfo"), i))
        if r[1] and plainString(r[2]) and r[2] == name then
            return { index = i, name = r[2], rankIndex = r[4], publicNote = r[8], officerNote = r[9], online = r[10],
                     guid = r[18] }
        end
    end
    return nil
end

local function playerName()
    local ok, a, b = Probe:Try("UnitName", get("UnitName"), "player")
    if not ok or not plainString(a) then return nil end
    if a:find(" ") or not plainString(b) or b == "" then return a end
    return a .. " " .. b
end

local function guildName()
    local ok, g = Probe:Try("GetGuildInfo", get("GetGuildInfo"), "player")
    return ok and plainString(g) and g or nil
end

-- A name's shape, never the name: "2 words", "2 words-realm" (the realm
-- suffix is a question of its own: does the server stamp one?).
local function nameShape(name)
    local base, realm = name:match("^(.-)%-(.+)$")
    base = base or name
    local words = select(2, base:gsub("%S+", ""))
    return words .. (words == 1 and " word" or " words") .. (realm and "-realm" or "")
end

-- A name as the log may hold it: ours, the guild's and the made-up one as
-- they are; anyone else as a label (whisperer, target) and the name's shape.
local function who(name)
    if name == nil then return "nobody" end
    if not plainString(name) then return Probe.Shape(name) end
    if name == NOBODY or name == playerName() or name == guildName() then return show(name) end
    local base = name:match("^(.-)%-") or name
    local label = ((base == state.whisperer or name == state.whisperer) and "the whisperer")
        or ((base == state.target or name == state.target) and "the target")
        or ((base == state.alt or name == state.alt) and "the offline alt")
        or ((base == state.third or name == state.third) and "the third") or "a name"
    return label .. " [" .. nameShape(name) .. "]"
end

-- A line with the whisperer's and the target's names replaced by labels.
local function redact(text)
    for _, e in ipairs({ { state.target, "<target>" }, { state.whisperer, "<whisperer>" },
                         { state.alt, "<alt>" }, { state.third, "<third>" } }) do
        if plainString(e[1]) and e[1] ~= "" then text = (text:gsub(e[1]:gsub("%p", "%%%0"), e[2])) end
    end
    return text
end

local function readState()
    say("client " .. table.concat({ GetBuildInfo() }, " ", 1, 2) .. ", locale " .. show(GetLocale and GetLocale()))
    local _, inGuild = one("IsInGuild", "IsInGuild")
    one("GetGuildInfo(player)", "GetGuildInfo", "player")
    local _, canInvite = one("CanGuildInvite", "CanGuildInvite")
    one("C_GuildInfo.IsGuildOfficer", "C_GuildInfo.IsGuildOfficer")
    one("IsGuildLeader", "IsGuildLeader")
    one("CanEditPublicNote", "CanEditPublicNote")
    one("C_GuildInfo.CanEditOfficerNote", "C_GuildInfo.CanEditOfficerNote")
    one("C_GuildInfo.CanViewOfficerNote", "C_GuildInfo.CanViewOfficerNote")
    one("C_ChatInfo.InChatMessagingLockdown", "C_ChatInfo.InChatMessagingLockdown")
    one("GetNumGuildMembers", "GetNumGuildMembers")
    -- Rank permissions: can a member who can't invite read who can? (Answers
    -- whether rank flags could ever replace each client's own CanGuildInvite.)
    local okR, ranks = one("GuildControlGetNumRanks", "GuildControlGetNumRanks")
    if okR and type(ranks) == "number" and not secret(ranks) then
        for r = 1, math.min(ranks, 10) do
            local ok, flags = Probe:Try("GuildControlGetRankFlags(" .. r .. ")", get("C_GuildInfo.GuildControlGetRankFlags"), r)
            if ok then say("rank " .. r .. " flags: " .. Probe.Describe(flags)) end
        end
    end
    local me = rosterRow(playerName())
    if me then
        say("own roster row: rankIndex " .. show(me.rankIndex) .. ", guid " .. Probe.Shape(me.guid)
            .. ", public note " .. Probe.Shape(me.publicNote) .. ", officer note " .. Probe.Shape(me.officerNote))
    else
        say("own roster row: not found (roster not loaded yet?)")
    end
    return inGuild, canInvite
end

local function readGlobals()
    local names = guildGlobals()
    for _, k in ipairs(names) do say(k .. " = " .. show(rawget(_G, k))) end
    say(#names .. " guild-related globals")
    return #names
end

-- The Annuaire's version marker in the guild info text (#18): "Annuaire=0.2.0"
-- or "ParsePartout=0.2.0", any case. Returns the key and the version (a
-- version string, fine to log), or nil. Nothing else of the text is kept.
local MARKER_KEYS = { "annuaire", "parsepartout" }
local function markerOf(text)
    if not plainString(text) then return nil end
    local low = text:lower()
    for _, key in ipairs(MARKER_KEYS) do
        local v = low:match(key .. "%s*=%s*v?(%d[%w%.%-]*)")
        if v then return key, v:sub(1, 32) end
    end
    return nil
end

local function markerText(text)
    if secret(text) then return "unreadable (secret)" end
    local key, v = markerOf(text)
    return key and (key .. "=" .. v) or "none"
end

-- C_GuildInfo.GetInfoText has HasRestrictions: read it from the click that
-- calls this, and log only its shape and the version marker (the guild's
-- text is the guild's).
local function readInfoText()
    local ok, text = Probe:Try("C_GuildInfo.GetInfoText", get("C_GuildInfo.GetInfoText"))
    local marker = ok and markerText(text) or "not read"
    say("GetInfoText: " .. (ok and Probe.Shape(text) or "failed") .. ", marker " .. marker)
    local okG, textG = Probe:Try("GetGuildInfoText", get("GetGuildInfoText"))
    say("GetGuildInfoText: " .. (okG and Probe.Shape(textG) or "failed"))
    return ok and Probe.Shape(text), "marker " .. marker, okG and Probe.Shape(textG)
end

--------------------------------------------------------------------------------
-- Addon messages on the test prefix: ping / pong between two clients
--------------------------------------------------------------------------------

local function sendAddon(text, channel, target)
    local ok, res = Probe:Try("SendAddonMessage " .. channel, get("C_ChatInfo.SendAddonMessage"), PREFIX, text, channel, target)
    say("SendAddonMessage " .. channel .. (target and (" to " .. who(target)) or "") .. " -> " .. show(ok and res))
    return ok, res
end

local function ping(target)
    state.pingN = state.pingN + 1
    state.pongs = {}
    return sendAddon("PING " .. state.pingN, target and "WHISPER" or "GUILD", target)
end

-- What an AM reply may carry after its number: a note's shape exactly as
-- noteShape makes it ("the marker", "empty", "missing", or Probe.Shape's
-- "<secret>", "str<length>" or a type name). Anything else, a name or a
-- note's words, is never logged nor kept (Codex, #21).
local SHAPE_WORDS = { ["the marker"] = true, empty = true, missing = true, ["<secret>"] = true,
    ["nil"] = true, number = true, boolean = true, table = true, ["function"] = true,
    userdata = true, thread = true }
local function isNoteShape(s)
    return plainString(s) and (SHAPE_WORDS[s] == true or s:match("^str%d+$") ~= nil)
end

-- Our own messages on the test prefix, logged as text; anything else by shape.
-- AN carries a GUID: logged by its shape. AM, only when it carries a shape.
local OURS = { "^PING %d+$", "^PONG %d+$", "^AQ %d+$", "^AR %d+$", "^AD %d+$" }
local function addonText(text)
    for _, p in ipairs(OURS) do if text:match(p) then return show(text) end end
    local m, rest = text:match("^AM (%d+) (.+)$")
    if m then
        if isNoteShape(rest) then return show(text) end
        return show("AM " .. m) .. " [not a shape: " .. Probe.Shape(rest) .. "]"
    end
    local n, guid = text:match("^AN (%d+) (%S+)$")
    if n then return show("AN " .. n) .. " [guid " .. Probe.Shape(guid) .. "]" end
    return Probe.Shape(text)
end

-- A GUID's server field ("Player-<server>-<hex>"): a realm hint only, never
-- a key (porting guide, "The realm is hidden"). Logged as a number.
local function serverField(guid)
    if not plainString(guid) then return nil end
    return guid:match("^Player%-(%d+)%-")
end

local function rosterRowByGuid(guid)
    if not plainString(guid) then return nil end
    local okN, n = Probe:Try("GetNumGuildMembers", get("GetNumGuildMembers"))
    if not okN or type(n) ~= "number" or secret(n) then return nil end
    for i = 1, n do
        local r = Probe.Pack(Probe:Try("GetGuildRosterInfo", get("GetGuildRosterInfo"), i))
        if r[1] and plainString(r[18]) and r[18] == guid then
            return { index = i, name = r[2], rankIndex = r[4], publicNote = r[8], guid = r[18] }
        end
    end
    return nil
end

-- Whether another character's server field matches ours: "same", "different"
-- or "unknown", plus both numbers (realm hints, no names).
local function sameServer(name)
    local mine = rosterRow(playerName())
    local theirs = rosterRow(name)
    local a, b = mine and serverField(mine.guid), theirs and serverField(theirs.guid)
    if not a or not b then return "unknown", a, b end
    return (a == b) and "same" or "different", a, b
end

local function noteShape(text)
    if plainString(text) and text == MARKER then return "the marker" end
    if plainString(text) and text == "" then return "empty" end
    return Probe.Shape(text)
end

-- The other client's side of the annuaire procedure: it answers by itself.
local function annAnswer(text, channel, sender)
    local q = text:match("^AQ (%d+)$")
    if q then
        -- A GUILD query: the reply goes by WHISPER, 2-5 s later, to the
        -- sender string exactly as the GUILD message carried it.
        local delay = REPLY_MIN + math.random() * REPLY_SPAN
        local same, a, b = sameServer(sender)
        say(string.format("AQ %s on %s from %s (server field %s: mine %s, theirs %s): WHISPER reply in %.1f s",
            q, show(channel), who(sender), same, show(a), show(b), delay))
        C_Timer.After(delay, function()
            sendAddon("AR " .. q, "WHISPER", sender)
            state.replyWatch = { t = GetTime(), n = q }
        end)
        return true
    end
    local nq, guid = text:match("^AN (%d+) (%S+)$")
    if nq then
        -- A note query: re-read the roster, then say what that row's public
        -- note is, by shape ("the marker", "empty", "str12", "missing").
        Probe:Try("C_GuildInfo.GuildRoster", get("C_GuildInfo.GuildRoster"))
        C_Timer.After(NOTE_WAIT, function()
            local row = rosterRowByGuid(guid)
            local seen = row and noteShape(row.publicNote) or "missing"
            say("AN " .. nq .. ": that row's public note is " .. seen)
            sendAddon("AM " .. nq .. " " .. seen, "GUILD")
        end)
        return true
    end
    return false
end

-- The asking client's side: the replies.
local function annHeard(text, channel, sender)
    local r = text:match("^AR (%d+)$")
    if r then
        local n = tonumber(r)
        local same = sameServer(sender)
        state.ann.route[n] = { channel = channel, sender = nameShape(sender), at = GetTime(), same = same }
        local after = state.ann.askAt and string.format("%.1f s after the query", GetTime() - state.ann.askAt) or "no query sent"
        say("AR " .. r .. " arrived on " .. show(channel) .. " from " .. who(sender) .. ", " .. after .. ", server field " .. same)
        return true
    end
    local nm, seen = text:match("^AM (%d+) (.+)$")
    if nm then
        local n = tonumber(nm)
        -- Only the answer to our pending note query, on GUILD, carrying a
        -- shape. Anything else is dropped, its words never logged nor kept.
        if channel ~= "GUILD" or not isNoteShape(seen) or n ~= state.ann.noteN or state.ann.notes[n] ~= nil then
            say("AM " .. nm .. " ignored: not a shape answering the pending note query")
            return true
        end
        state.ann.notes[n] = seen
        say("AM " .. nm .. ": the other client sees " .. seen)
        return true
    end
    return false
end

local function onAddon(prefix, text, channel, sender)
    if prefix ~= PREFIX or not plainString(text) or not plainString(sender) then return end
    say("ADDON " .. show(channel) .. " from " .. who(sender) .. ": " .. addonText(text))
    if sender == playerName() then return end   -- our own GUILD echo
    local n = text:match("^PING (%d+)$")
    if n then
        if channel == "WHISPER" then sendAddon("PONG " .. n, "WHISPER", sender) else sendAddon("PONG " .. n, "GUILD") end
        return
    end
    n = text:match("^PONG (%d+)$")
    if n then
        table.insert(state.pongs, { from = sender, channel = channel, n = tonumber(n) })
        return
    end
    if annAnswer(text, channel, sender) then return end
    annHeard(text, channel, sender)
end

--------------------------------------------------------------------------------
-- Restricted actions: whispers and invites, from the calling click
--------------------------------------------------------------------------------

local function sendChat()
    return get("C_ChatInfo.SendChatMessage") or get("SendChatMessage")
end

local function whisper(name, text, how)
    if not plainString(name) then say("whisper " .. how .. ": no target"); return false end
    local ok, err = Probe:Try("SendChatMessage WHISPER (" .. how .. ")", sendChat(), text, "WHISPER", nil, name)
    say("whisper " .. how .. " to " .. who(name) .. " -> " .. (ok and "no error" or show(err)))
    return ok
end

-- Watch what comes back: for COLLECT seconds any system line or UI info/error
-- message, then for RECORD seconds the guild lines (a join or a decline can
-- take minutes). The host logs ADDON_ACTION_BLOCKED/FORBIDDEN itself.
local function startAttempt(what, name)
    state.attempt = { what = what, name = name, t = GetTime(), lines = {} }
    say("ATTEMPT " .. what .. " " .. who(name))
end

-- A line that matches no global, by shape: its text can hold anyone's name.
-- It says only whether the target's, the whisperer's or the made-up name is in it.
local function unrecognized(text)
    if not plainString(text) then return "unrecognized line " .. show(text) end
    local plain, said = redact(Probe.Plain(text)), {}
    if plain:find("<target>", 1, true) then said[#said + 1] = "the target" end
    if plain:find("<whisperer>", 1, true) then said[#said + 1] = "the whisperer" end
    if plain:find("<alt>", 1, true) then said[#said + 1] = "the offline alt" end
    if plain:find("<third>", 1, true) then said[#said + 1] = "the third" end
    if plain:find(NOBODY, 1, true) then said[#said + 1] = "the made-up name" end
    return "unrecognized line " .. Probe.Shape(text) .. (#said > 0 and (", naming " .. table.concat(said, " and ")) or "")
end

-- A system line is logged as the global it matches and its arguments'
-- labels, or by its shape when it matches none: never its text (#18: a group
-- invite once logged the invited player's name). Only guild lines are
-- logged outside an attempt, and collected past its first COLLECT seconds.
local function note(kind, text)
    local a = state.attempt
    local g, caps, isGuild = whichAny(text)
    local line
    if g then
        local args = {}
        for i, c in ipairs(caps) do args[i] = who(c) end
        line = kind .. " [" .. g .. "]" .. (#args > 0 and (" " .. table.concat(args, ", ")) or "")
    else
        line = kind .. ": " .. unrecognized(text)
    end
    local rw = state.replyWatch
    if rw and GetTime() - rw.t <= REPLY_WATCH then
        say("AFTER REPLY " .. rw.n .. ": " .. line)   -- the annuaire whisper reply: did it print anything?
    end
    local age = a and GetTime() - a.t
    if a and (age <= COLLECT or (isGuild and age <= RECORD)) then
        a.lines[#a.lines + 1] = string.format("+%.1fs %s", age, line)
        say("RESULT " .. a.what .. " " .. a.lines[#a.lines])
    elseif isGuild then
        say("GUILD LINE " .. line)   -- passive: guild lines seen outside an attempt
    end
end

local function invite(name, what)
    if not plainString(name) then say("invite " .. what .. ": no target"); return false end
    startAttempt(what, name)
    local ok, err = Probe:Try("C_GuildInfo.Invite", get("C_GuildInfo.Invite"), name)
    say("C_GuildInfo.Invite(" .. who(name) .. ") -> " .. (ok and "no error" or show(err)))
    return ok
end

-- A wait-step function, its result the lines collected. Without `stop`, done
-- once COLLECT seconds have passed since the attempt. With `stop`, done only
-- when `stop(attempt)` holds: the step's timeout records a FAIL otherwise.
local function collected(stop)
    return function()
        local a = state.attempt
        if not a then return false, "no attempt yet: press Run on the step before" end
        local lines = table.concat(a.lines, " | ")
        if stop then
            if stop(a) then return true, #a.lines .. " lines", lines end
            return false, #a.lines .. " lines so far"
        end
        if GetTime() - a.t >= COLLECT then return true, #a.lines .. " lines", lines end
        return false, string.format("collecting %.0f s", COLLECT - (GetTime() - a.t))
    end
end

-- A stop condition: a line of a global whose name starts with `name`
-- (ERR_GUILD_DECLINE takes ERR_GUILD_DECLINE_S and ERR_GUILD_DECLINE_AUTO_S).
local function sawGlobal(name)
    return function(a)
        for _, l in ipairs(a.lines) do if l:find("[" .. name, 1, true) then return true end end
        return false
    end
end

-- Notes, by GUID, from the calling click (C_GuildInfo.SetNote has HasRestrictions).
-- A note as the log may hold it: noteShape (above), never its text.
local saved = {}   -- the target's notes before the test, to put back (memory only)
-- Returns ok and a redacted summary, never the row: a step's returns are saved.
local function readNotes(name)
    local row = rosterRow(name)
    if not row then say("notes: " .. who(name) .. " not in the roster"); return false end
    local summary = "public " .. noteShape(row.publicNote) .. ", officer " .. noteShape(row.officerNote)
        .. ", guid " .. Probe.Shape(row.guid)
    say("notes of " .. who(name) .. ": " .. summary)
    return true, summary
end

local function writeNote(name, isPublic, text)
    if not readNotes(name) then return false end
    local row = rosterRow(name)
    if not row then return false end
    if saved.name ~= name then saved = { name = name, public = row.publicNote, officer = row.officerNote } end
    local okSet, err = Probe:Try("C_GuildInfo.SetNote", get("C_GuildInfo.SetNote"), row.guid, text, isPublic)
    say("SetNote(" .. (isPublic and "public" or "officer") .. ") -> " .. (okSet and "no error" or show(err)))
    return okSet
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON then return end
        Probe:Ready()
        if type(PartoutProbeDB) ~= "table" then PartoutProbeDB = {} end
        if type(PartoutProbeDB.log) ~= "table" then PartoutProbeDB.log = {} end
        Probe:UseLog(PartoutProbeDB.log, MAX_LOG)
        PartoutProbeDB.loads = (PartoutProbeDB.loads or 0) + 1
        local reg = get("C_ChatInfo.RegisterAddonMessagePrefix")
        local ok, res = Probe:Try("RegisterAddonMessagePrefix", reg, PREFIX)
        say("loaded (" .. PartoutProbeDB.loads .. " loads), prefix " .. PREFIX .. " -> " .. show(ok and res)
            .. ". /fp partout for the commands, /fp steps for the procedures")
    elseif event == "CHAT_MSG_ADDON" then
        onAddon(...)
    elseif event == "CHAT_MSG_WHISPER" then
        local text, sender = ...
        local guid = select(12, ...)
        say("WHISPER text " .. Probe.Shape(text) .. ", sender " .. Probe.Shape(sender) .. ", guid " .. Probe.Shape(guid))
        if plainString(sender) then state.whisperer = sender end
    elseif event == "CHAT_MSG_SYSTEM" then
        note("SYSTEM", (...))
    elseif event == "UI_INFO_MESSAGE" or event == "UI_ERROR_MESSAGE" then
        local kind, text = ...
        note(event .. "(" .. show(kind) .. ")", text)
    end
end)
Probe:RegisterEvents(events, { "ADDON_LOADED", "CHAT_MSG_ADDON", "CHAT_MSG_WHISPER", "CHAT_MSG_SYSTEM",
    "UI_INFO_MESSAGE", "UI_ERROR_MESSAGE" })

-- The chat link's click (measured route: EventRegistry's SetItemRef callback).
local registry = get("EventRegistry")
if registry and registry.RegisterCallback then
    Probe:Try("EventRegistry SetItemRef", registry.RegisterCallback, registry, "SetItemRef", function(_, link)
        if type(link) ~= "string" or secret(link) or link ~= "addon:partoutprobe:whisper" then return end
        local ok = whisper(state.whisperer, "PartoutProbe : chuchotement depuis un lien", "link click")
        state.linkResult = { ok = ok }
    end, Probe)
end

--------------------------------------------------------------------------------
-- The Annuaire (#18): roster completeness, rank names, who can edit a note
--------------------------------------------------------------------------------

-- Rows a roster read gives: how many, how many distinct GUIDs, how many miss
-- a name, a rank name or a GUID. readRow(i) returns name, rank name, GUID
-- (or nil past the end); rows past `total` are read too (up to 5), in case
-- the count and the rows disagree.
local function countRows(total, readRow)
    local c, seenGuid = { rows = 0, guids = 0, missing = 0 }, {}
    for i = 1, (total or 0) + 5 do
        local name, rank, guid = readRow(i)
        if name ~= nil or guid ~= nil then
            c.rows = c.rows + 1
            local full = plainString(name) and name ~= "" and plainString(rank) and rank ~= ""
                and plainString(guid) and guid ~= ""
            if not full then c.missing = c.missing + 1 end
            if plainString(guid) and guid ~= "" and not seenGuid[guid] then
                seenGuid[guid] = true
                c.guids = c.guids + 1
            end
        end
    end
    c.complete = type(total) == "number" and total > 0 and c.rows == total and c.guids == total and c.missing == 0
    return c
end

-- The roster as this client sees it now, with "show offline" as it is.
local function census()
    local okT, total, online = Probe:Try("GetNumGuildMembers", get("GetNumGuildMembers"))
    if not okT or secret(total) or type(total) ~= "number" then total = nil end
    if secret(online) or type(online) ~= "number" then online = nil end
    local okS, so = Probe:Try("GetGuildRosterShowOffline", get("GetGuildRosterShowOffline"))
    local showOffline = "unreadable"
    if okS and not secret(so) and type(so) == "boolean" then showOffline = tostring(so) end
    -- What Blizzard's checkbox writes (CommunitiesMemberList.lua:574-582):
    -- logged beside the legacy flag, to see which one, if either, drops rows.
    local okC, cv = Probe:Try("GetCVar", get("GetCVar"), "communitiesShowOffline")
    local cvar = (okC and plainString(cv)) and cv or "unreadable"
    local c = countRows(total, function(i)
        local r = Probe.Pack(Probe:Try("GetGuildRosterInfo", get("GetGuildRosterInfo"), i))
        if not r[1] then return nil end
        return r[2], r[3], r[18]
    end)
    local summary = string.format("show offline %s, communitiesShowOffline %s, total %s, online %s, rows %d, distinct GUIDs %d, rows missing name/rank/GUID %d: %s",
        showOffline, cvar, show(total), show(online), c.rows, c.guids, c.missing, c.complete and "COMPLETE" or "INCOMPLETE")
    say("CENSUS " .. summary)
    return summary, showOffline
end

-- The Member rank's "Edit Public Note" flag: our own rank's flags (the owner
-- is a Member), flag EDIT_PUBLIC_NOTE. Returns true/false, or nil when it
-- can't be read, and the client's label for that flag.
local function readEditFlag()
    local label = rawget(_G, "GUILDCONTROL_OPTION" .. EDIT_PUBLIC_NOTE)
    label = plainString(label) and label or nil
    local ok, _, _, rankIndex = Probe:Try("GetGuildInfo", get("GetGuildInfo"), "player")
    if not ok or secret(rankIndex) or type(rankIndex) ~= "number" then return nil, label end
    local okF, flags = Probe:Try("GuildControlGetRankFlags(" .. (rankIndex + 1) .. ")",
        get("C_GuildInfo.GuildControlGetRankFlags"), rankIndex + 1)
    if not okF or secret(flags) or type(flags) ~= "table" then return nil, label end
    local v = flags[EDIT_PUBLIC_NOTE]
    if secret(v) or type(v) ~= "boolean" then return nil, label end
    return v, label
end

-- What the own-note test shows. Only a readable flag that is OFF lets a
-- result say anything about members: with it on, editing proves nothing.
local function selfEditVerdict(flag, sawMarker)
    if flag == false then
        return sawMarker and "self-edit possible with the permission off"
            or "self-edit not possible with the permission off"
    end
    return "inconclusive (permission " .. (flag == true and "on" or "unreadable") .. ")"
end

local function annState()
    local okL, locale = Probe:Try("GetLocale", get("GetLocale"))
    say("locale " .. show(okL and locale))
    local summary = census()
    local names = {}
    local okR, ranks = Probe:Try("GuildControlGetNumRanks", get("GuildControlGetNumRanks"))
    if okR and not secret(ranks) and type(ranks) == "number" then
        for r = 1, math.min(ranks, 10) do
            local ok, n = Probe:Try("GuildControlGetRankName(" .. r .. ")", get("GuildControlGetRankName"), r)
            names[#names + 1] = ok and show(n) or "?"
        end
    end
    local rankText = #names > 0 and table.concat(names, ", ") or "unreadable"
    say("rank names (1 = guild master): " .. rankText)
    local okC, can = Probe:Try("CanEditPublicNote", get("CanEditPublicNote"))
    local flag, label = readEditFlag()
    local me = rosterRow(playerName())
    local perms = "CanEditPublicNote " .. show(okC and can) .. ", own rank's flag " .. EDIT_PUBLIC_NOTE
        .. " (" .. show(label) .. ") " .. show(flag) .. ", own server field " .. show(me and serverField(me.guid))
    say(perms)
    return show(okL and locale), summary, "ranks: " .. rankText, perms
end

local function annAsk()
    state.ann.n = state.ann.n + 1
    state.ann.route[state.ann.n] = nil
    state.ann.askAt = GetTime()
    local ok, res = sendAddon("AQ " .. state.ann.n, "GUILD")
    return show(ok and res), "query " .. state.ann.n
end

-- The route step's own observation: the reply to the LAST query only.
local function annRoute()
    local got = state.ann.route[state.ann.n]
    if got then
        return true, string.format("AR %d on %s from [%s], %.1f s after the query, server field %s",
            state.ann.n, show(got.channel), got.sender, got.at - (state.ann.askAt or got.at), got.same)
    end
    return false, "waiting for the other client's whisper (2-5 s)"
end

-- Ask the other client what it sees in our own public note (`phase`: "edit"
-- or "restore"). The query carries our GUID; the log shows its shape.
local function annNoteQuery(phase)
    local me = rosterRow(playerName())
    if not me or not plainString(me.guid) then return false, "own roster row not found" end
    state.ann.noteN = state.ann.noteN + 1
    state.ann.notes[state.ann.noteN] = nil
    state.ann.phase[phase] = state.ann.noteN
    local ok, res = sendAddon("AN " .. state.ann.noteN .. " " .. me.guid, "GUILD")
    return show(ok and res), phase .. " query " .. state.ann.noteN
end

local function annNoteSeen(phase)
    return function()
        local n = state.ann.phase[phase]
        local seen = n and state.ann.notes[n]
        if seen then return true, "the other client sees: " .. seen end
        return false, "waiting for the other client (about " .. NOTE_WAIT .. " s)"
    end
end

local function annOwnNote()
    local me = rosterRow(playerName())
    local okC, can = Probe:Try("CanEditPublicNote", get("CanEditPublicNote"))
    local flag, label = readEditFlag()
    local text = "own public note " .. (me and noteShape(me.publicNote) or "(row not found)")
        .. ", CanEditPublicNote " .. show(okC and can) .. ", flag " .. EDIT_PUBLIC_NOTE .. " (" .. show(label) .. ") " .. show(flag)
    say(text)
    return text
end

local function annVerdict()
    local flag = readEditFlag()
    local n = state.ann.phase.edit
    local seen = n and state.ann.notes[n]
    local verdict = selfEditVerdict(flag, seen == "the marker")
    say("VERDICT own-note self-edit: " .. verdict .. " (flag " .. show(flag) .. ", the other client saw " .. show(seen) .. ")")
    return verdict, "flag " .. show(flag), "seen " .. show(seen)
end

--------------------------------------------------------------------------------
-- Commands
--------------------------------------------------------------------------------

Probe:Command("state", function() readState() end, "guild state, permissions, rank flags, own roster row")
Probe:Command("globals", function() readGlobals() end, "the guild strings of this client's language")
Probe:Command("info", function() readInfoText() end, "the guild info text's shape (C_GuildInfo.GetInfoText)")
Probe:Command("target", function(args)
    local name = (args or ""):match("^%s*(.-)%s*$")
    state.target = name ~= "" and name or nil
    say("target = " .. who(state.target))
end, "<First Surname>: the non-member for the officer procedure")
-- Core invites (#107): names kept in memory only, never saved or logged.
Probe:Command("alt", function(args)
    local name = (args or ""):match("^%s*(.-)%s*$")
    state.alt = name ~= "" and name or nil
    say("offline alt = " .. who(state.alt))
end, "<First Surname>: your offline character, for the invitations' offline cases (#107)")
Probe:Command("tiers", function(args)
    local name = (args or ""):match("^%s*(.-)%s*$")
    state.third = name ~= "" and name or nil
    say("third = " .. who(state.third))
end, "<First Surname>: a consenting third character, for the suggestions (#107)")
Probe:Command("ping", function(args)
    local name = (args or ""):match("^%s*(.-)%s*$")
    ping(name ~= "" and name or nil)
end, "[First Surname]: a ping on the test prefix, GUILD (or WHISPER to a name)")
Probe:Command("census", function() annState() end, "the roster's completeness, rank names, who can edit a note (#18)")
Probe:Command("clear", function() Probe:ClearLog(); say("log cleared") end, "empty the saved log")

--------------------------------------------------------------------------------
-- Procedures
--------------------------------------------------------------------------------

local function pongs(channel)
    return function()
        for _, p in ipairs(state.pongs) do
            if p.channel == channel and p.n == state.pingN then return true, "pong from " .. who(p.from) .. " on " .. channel end
        end
        return false, "waiting for a pong on " .. channel
    end
end

Probe:Steps("owner", {
    title = "Owner: guild state, addon messages, whispers from clicks",
    rev = 3,
    { text = "Log in a character of Parse Partout on this account. Press Read.", button = "Read",
      run = readState, check = function() local f = get("IsInGuild"); return f ~= nil and f() == true, "in a guild" end },
    { text = "The guild strings of this client's language.", auto = true, run = readGlobals },
    { text = "Read the guild info text, from this click (logs its shape only).", button = "Read",
      run = readInfoText },
    { text = "On your other account: log in a guild member, deploy with -Probe there too and /reload. Then press Run here: a ping to the guild on the test prefix.",
      button = "Ping guild", run = function() return ping(nil) end },
    { text = "Waiting for the other client's pong (GUILD).", wait = pongs("GUILD"), timeout = 60 },
    { text = "From the other account, whisper this character anything (\"test\").",
      event = "CHAT_MSG_WHISPER", shapeOnly = true },
    { text = "Press Run: whispers back to that character, from this click.", button = "Whisper back",
      run = function() return whisper(state.whisperer, "PartoutProbe : chuchotement depuis un clic", "click") end },
    { text = "Did the other character get \"chuchotement depuis un clic\"?", ask = true },
    { text = "Press Run: a whisper sent 1 s later from a timer, not from the click. Watch /fp for a blocked-action line.",
      button = "Timer whisper", run = function()
          state.timerResult = nil
          C_Timer.After(1, function()
              state.timerResult = { ok = whisper(state.whisperer, "PartoutProbe : chuchotement depuis un minuteur", "timer") }
          end)
          return "scheduled"
      end },
    { text = "Did the other character get \"chuchotement depuis un minuteur\"?", ask = true },
    { text = "Press Run: a link is printed in chat. Then click [Chuchoter] in the chat line.", button = "Print link",
      run = function()
          state.linkResult = nil
          stimulus("cliquez : |cffe8b03a|Haddon:partoutprobe:whisper|h[Chuchoter]|h|r (test du probe)")
          return "printed"
      end },
    { text = "Waiting for the link's click.", wait = function()
          if state.linkResult then return true, "clicked, whisper " .. (state.linkResult.ok and "sent" or "failed") end
          return false, "click [Chuchoter] in chat"
      end, timeout = 120 },
    { text = "Did the other character get \"chuchotement depuis un lien\"?", ask = true },
    { text = "Press Run: an addon whisper to that character (\"First Surname\").", button = "Ping whisper",
      run = function() return ping(state.whisperer) end },
    { text = "Waiting for the other client's pong (WHISPER).", wait = pongs("WHISPER"), timeout = 60 },
    { text = "Type /reload to save the results.", reload = true },
})

Probe:Steps("officer", {
    title = "Officer: guild invite from a click, results, notes",
    rev = 3,
    { text = "You need an officer who can invite, and a non-member online who agrees to be invited (a real recruit, or someone you remove after). Type /fp partout target First Surname with their exact name, then Next.",
      check = function() return state.target ~= nil, who(state.target) end },
    { text = "Your guild state.", auto = true, run = readState,
      check = function() local f = get("CanGuildInvite"); return f ~= nil and f() == true, "CanGuildInvite" end },
    { text = "The guild strings of this client's language.", auto = true, run = readGlobals },
    { text = "Press Invite: C_GuildInfo.Invite(target) from this click. Ask them to DECLINE.", button = "Invite",
      run = function() return invite(state.target, "plain") end },
    { text = "Collecting what comes back.", wait = collected(), timeout = 60 },
    { text = "Did they get the guild invite window?", ask = true },
    { text = "Waiting for their decline.", wait = collected(sawGlobal("ERR_GUILD_DECLINE")), timeout = 90 },
    { text = "Press Run: a whisper and the invite, in this one click. Ask them to ACCEPT this time.",
      button = "Whisper + Invite", run = function()
          local w = whisper(state.target, "PartoutProbe : un membre m'a demandé de t'inviter dans la guilde", "click, before invite")
          local i = invite(state.target, "whisper+invite")
          return w, i
      end },
    { text = "Did they get both the whisper and the invite?", ask = true },
    { text = "Waiting for them to join.", wait = collected(sawGlobal("ERR_GUILD_JOIN_S")), timeout = 120 },
    { text = "Press Run: invite them again, now that they are in the guild.", button = "Invite again",
      run = function() return invite(state.target, "already in guild") end },
    { text = "Collecting.", wait = collected(), timeout = 60 },
    { text = "Press Run: invite a name nobody has.", button = "Invite nobody",
      run = function() return invite(NOBODY, "nobody") end },
    { text = "Collecting.", wait = collected(), timeout = 60 },
    { text = "Press Run: read their notes.", button = "Read notes", run = function() return readNotes(state.target) end },
    { text = "Press Run: write \"PartoutProbe\" in their public note, from this click.", button = "Write public",
      run = function() return writeNote(state.target, true, MARKER) end },
    { text = "Press Run: write \"PartoutProbe\" in their officer note, from this click.", button = "Write officer",
      run = function() return writeNote(state.target, false, MARKER) end },
    { text = "Wait a few seconds, then press Run: read the notes back.", button = "Read back",
      run = function() return readNotes(state.target) end,
      check = function()
          local row = rosterRow(state.target)
          return row ~= nil and row.publicNote == MARKER,
              row and ("public " .. noteShape(row.publicNote) .. ", officer " .. noteShape(row.officerNote))
      end },
    { text = "Press Run: put their notes back as they were.", button = "Restore", run = function()
          if saved.name ~= state.target then return false, "nothing saved" end
          local a = writeNote(state.target, true, saved.public or "")
          local b = writeNote(state.target, false, saved.officer or "")
          return a, b
      end },
    { text = "Read the guild info text, from this click (its shape only).", button = "Read", run = readInfoText },
    { text = "Type /reload to save the results.", reload = true },
})

-- The Annuaire (#18), on the owner's two clients. This client (A) runs the
-- panel; the other (B) only needs the probe loaded: it answers by itself.
Probe:Steps("annuaire", {
    title = "Annuaire: roster completeness, the version marker, the reply route, own-note edits",
    rev = 1,
    { text = "Both accounts: deploy with -Probe, log in a guild character on each, /reload both.\nThis panel runs here (client A). The other client (B) answers by itself.\nOpen the guild window's Roster on this client, then press Next." },
    { text = "This client's state: locale, the roster as it is now, rank names, who can edit a public note.",
      auto = true, run = annState,
      check = function() local f = get("IsInGuild"); return f ~= nil and f() == true, "in a guild" end },
    { text = "In the Roster, UNTICK \"Show offline members\" (Afficher les membres hors ligne).\nThen press Count.",
      button = "Count", run = census },
    { text = "TICK \"Show offline members\" again.\nThen press Count.", button = "Count", run = census,
      -- The checkbox writes the CVar, never the legacy flag: check what it set.
      check = function()
          local ok, v = pcall(get("GetCVar") or error, "communitiesShowOffline")
          if ok and secret(v) then return false, "communitiesShowOffline <secret>" end
          return ok and v == "1", "communitiesShowOffline " .. show(ok and v)
      end },
    { text = "Read the guild info text, from this click: its length and the Annuaire's version marker only (Annuaire=x.y.z or ParsePartout=x.y.z).",
      button = "Read", run = readInfoText },
    { text = "Press Ask: a GUILD query on the test prefix. Client B answers 2-5 s later by an addon WHISPER to the sender name the GUILD message carried.",
      button = "Ask", run = annAsk },
    { text = "Waiting for client B's whisper.", wait = annRoute, timeout = 15,
      check = function()
          local got = state.ann.route[state.ann.n]
          return got ~= nil and got.channel == "WHISPER", got and ("on " .. show(got.channel)) or "nothing arrived"
      end },
    { text = "Did either client print a chat line about it, such as \"No player named ... is currently playing\"?",
      ask = true },
    { text = "Your own public note. In the Roster, look at your character's public note and WRITE IT DOWN somewhere (you put it back at the end).\nThen press Read.",
      button = "Read", run = annOwnNote },
    { text = "In the Roster, open your own character and set your public note to exactly:\nPartoutProbe\nCould you change it?",
      ask = true },
    { text = "Press Ask B: client B re-reads the roster and says what it sees in your note.", button = "Ask B",
      run = function() return annNoteQuery("edit") end },
    { text = "Waiting for client B (about 5 s).", wait = annNoteSeen("edit"), timeout = 40,
      check = function()
          local n = state.ann.phase.edit
          local seen = n and state.ann.notes[n]
          return seen == "the marker", "client B sees " .. show(seen)
      end },
    { text = "Put your public note back as it was (what you wrote down). Then press Ask B.", button = "Ask B",
      run = function() return annNoteQuery("restore") end },
    { text = "Waiting for client B (about 5 s).", wait = annNoteSeen("restore"), timeout = 40,
      check = function()
          local n = state.ann.phase.restore
          local seen = n and state.ann.notes[n]
          return seen ~= nil and seen ~= "the marker", "client B sees " .. show(seen)
      end },
    { text = "The own-note verdict.", auto = true, run = annVerdict },
    { text = "Optional (Skip if not now): from inside a dungeon, with client B outside it, press Ask.",
      button = "Ask", run = annAsk },
    { text = "Waiting for client B's whisper.", wait = annRoute, timeout = 15 },
    { text = "Type /reload on BOTH clients to save the results.", reload = true },
})

-- Blocked actions: ForeverProbe keeps one OnBlocked listener per module, and
-- every file here is PartoutProbe, so one listener hands each event to every
-- file that asked (a second Probe:OnBlocked would replace the first's).
local blockedListeners = {}
local function onBlocked(fn)
    blockedListeners[#blockedListeners + 1] = fn
    if #blockedListeners == 1 then
        Probe:OnBlocked(function(...)
            for _, f in ipairs(blockedListeners) do
                local ok, err = pcall(f, ...)
                if not ok then say("|cffff6060ERROR|r a blocked-action listener: " .. show(err)) end
            end
        end)
    end
end

-- What Groupes.lua (the group board's procedures, #6) shares with this file:
-- the helpers, the test prefix and the pings' state (its peer is a pong's sender).
NS.lib = { get = get, secret = secret, plainString = plainString, stimulus = stimulus, nameShape = nameShape,
    playerName = playerName, rosterRow = rosterRow, sendAddon = sendAddon, ping = ping, state = state,
    PREFIX = PREFIX, onBlocked = onBlocked, whichAny = whichAny, who = who, unrecognized = unrecognized,
    rosterRowByGuid = rosterRowByGuid, NOBODY = NOBODY }

NS._test = { Probe = Probe, state = state, toPattern = toPattern, whichGlobal = whichGlobal, whichAny = whichAny,
    PREFIX = PREFIX, invite = invite, whisper = whisper, readNotes = readNotes, writeNote = writeNote,
    readInfoText = readInfoText, collected = collected, sawGlobal = sawGlobal, ping = ping,
    markerOf = markerOf, countRows = countRows, census = census, selfEditVerdict = selfEditVerdict,
    readEditFlag = readEditFlag, serverField = serverField, annState = annState, annAsk = annAsk,
    annRoute = annRoute, annNoteQuery = annNoteQuery, annNoteSeen = annNoteSeen, annVerdict = annVerdict,
    annOwnNote = annOwnNote }
