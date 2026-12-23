-- ChatMainsLive.lua: the mains in chat on the client (#63, step E of #5,
-- docs/MAINS-IN-CHAT.md). Two filters of Blizzard's (ChatFrameFilters.lua):
-- a sender-name filter for the lines with a sender, a message filter for the
-- presence lines on CHAT_MSG_SYSTEM. Both are registered while the switch
-- `chatMains` is on and removed when it turns off: off is inert. Every value
-- read is checked for secrecy first; nothing is saved.
--
-- The presence lines are the login and logout ones, and the guild's leave and
-- kick lines (section 9). A join line can't name a main, nobody knows it yet:
-- the newcomer's name is held, and a line of ours says whose alt they are once
-- the link is sure.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local ChatMains = PP.ChatMains
local Live = {}
PP.ChatMainsLive = Live

local function plain(v) return not API.IsSecret(v) end
function Live.On() return PP.db ~= nil and PP.db.chatMains == true end
local function colors() return rawget(_G, "RAID_CLASS_COLORS") end

-- The directory's model: Roster keeps one only in Parse Partout, and drops
-- it on a guild change.
local function model() return PP.Roster.Model() end

-- The sender-name filter (section 3): called as (event, decoratedName,
-- arg1..arg14, discordInfo), arg12 the sender's GUID; a nil keeps the name.
-- Registered only while the switch is on. Only on a current model, as the
-- presence lines: an alt who left before an incomplete read would still show
-- the old household's main (Codex on #184).
function Live.SenderFilter(event, name, ...)
    if not plain(event) or type(event) ~= "string" then return nil end
    local events = PP.db.chatMainsWhere == "guild" and ChatMains.GUILD_EVENTS or ChatMains.EVENTS
    if not events[event] then return nil end
    if not plain(name) or type(name) ~= "string" or name == "" then return nil end
    local guid = select(12, ...)
    if not plain(guid) or type(guid) ~= "string" then return nil end   -- A6: secret in raid combat
    local m, why = model()
    if not m or why then return nil end
    local main = ChatMains.MainOf(m, guid, API.PlayerGuid())
    if not main then return nil end
    return ChatMains.Decorate(name, m.charOf[guid], main, PP.db.chatMainsFormat, colors())
end

Live.GONE = 10            -- s a former member's main is kept, for a leave line the roster's read beat
Live.JOINED = 1800        -- s a newcomer's link is waited for

-- The lines' patterns, from the client's own strings, once: a login or a
-- logout; a member gone (of a kick, the first name: the second is the
-- officer's); a member in.
local patterns
local function linePatterns()
    if not patterns then
        patterns = {}
        for kind, list in pairs({ here = { { "ERR_FRIEND_ONLINE_SS" }, { "ERR_FRIEND_OFFLINE_S" } },
                                  gone = { { "ERR_GUILD_LEAVE_S" }, { "ERR_GUILD_REMOVE_SS", 1 } },
                                  joined = { { "ERR_GUILD_JOIN_S" } } }) do
            patterns[kind] = {}
            for _, p in ipairs(list) do table.insert(patterns[kind], ChatMains.PresencePattern(rawget(_G, p[1]), p[2])) end
        end
    end
    return patterns
end

local last                          -- the newest current model
local gone, joined = {}, {}         -- by name, lower case: { main, at } of a former member on an alt; when a newcomer came

local function suffix(main) return main and ChatMains.Suffix(main, PP.db.chatMainsFormat, colors()) or nil end
-- The one member a line names, exactly.
local function member(shown)
    local row = PP.Roster.Lookup(shown)
    return row and PP.Directory.Lower(row.name) == PP.Directory.Lower(shown) and row or nil
end
local function mainOf(m, row) return row and ChatMains.MainOf(m, row.guid, API.PlayerGuid()) end

-- The newcomers whose link is sure now, said once each; one held past JOINED
-- is dropped first, whatever is known by then (Codex on #275).
local function announce()
    if not Live.On() or PP.db.chatMainsPresence == false then return end
    for name, at in pairs(joined) do if GetTime() - at > Live.JOINED then joined[name] = nil end end
    local m, why = model()
    if not m or why then return end
    for name in pairs(joined) do
        local row = member(name)
        local main = mainOf(m, row)
        if main then
            joined[name] = nil
            API.Print(PP.L("CHATMAINS_JOINED", PP.Annuaire.Name(m.charOf[row.guid], true), PP.Annuaire.Name(main, true)))
        end
    end
end
-- A join is checked once by itself too, after its line: the roster's read can
-- have come first, and one that changes nothing says nothing (Codex on #275).
local queued = false
local function hold(shown)
    joined[PP.Directory.Lower(shown)] = GetTime()
    if queued then return end
    queued = true
    C_Timer.After(0, function() queued = false; announce() end)
end

-- The message filter (section 3): `false` alone leaves the line, `false`
-- and every argument with the new text changes it (F4). Never in a
-- dedicated whisper window, which takes a system line only when its text
-- is exactly the original (F1); only on a current model, the name the
-- line shows being exactly one guildmate's own name (F2).
function Live.PresenceFilter(frame, event, text, ...)
    if not Live.On() or PP.db.chatMainsPresence == false then return false end
    if not plain(text) or type(text) ~= "string" then return false end
    if type(frame) == "table" then
        local private = frame.privateMessageList
        if not plain(private) or private then return false end
    end
    local pats = linePatterns()
    ChatMains.Presence(text, pats.joined, function(shown)      -- once per chat frame: the same name
        if PP.Roster.Home() then hold(shown) end
    end)
    local m, why = model()
    if not m or why then return false end
    local out = ChatMains.Presence(text, pats.here, function(shown)
        return suffix(mainOf(m, member(shown)))
    end) or ChatMains.Presence(text, pats.gone, function(shown)
        local row = member(shown)
        local e = not row and gone[PP.Directory.Lower(shown)]
        return suffix(row and mainOf(m, row) or e and GetTime() - e.at <= Live.GONE and e.main)
    end)
    if out then return false, out, ... end
    return false
end

-- A roster read that changed something: an alt who is no longer there is held
-- for a leave line still to come, and a newcomer whose link is now sure is said.
local function onRoster(what)
    if what == "guild" then last, gone, joined = nil, {}, {} return end
    if what ~= "rows" or not Live.On() or PP.db.chatMainsPresence == false then return end
    local m, why = model()
    if not m or why then return end
    if m ~= last then
        gone = last and gone or {}
        for name, e in pairs(gone) do if GetTime() - e.at > Live.GONE then gone[name] = nil end end
        for guid, c in pairs(last and last.charOf or {}) do
            if not m.charOf[guid] then
                gone[PP.Directory.Lower(c.name)] = { main = ChatMains.MainOf(last, guid, API.PlayerGuid()), at = GetTime() }
            end
        end
        last = m
    end
    announce()
end
PP.Roster.OnChange(onRoster)

-- Both filters to match the switch: added when it is on, removed when off.
local registered, missing = false, false
function Live.Sync()
    local util = rawget(_G, "ChatFrameUtil")
    local ok = type(util) == "table" and type(util.AddSenderNameFilter) == "function"
        and type(util.RemoveSenderNameFilter) == "function" and type(util.AddMessageEventFilter) == "function"
        and type(util.RemoveMessageEventFilter) == "function"
    if not ok then
        if Live.On() and not missing then
            missing = true
            API.Fail("chat mains", API.Text("CHATMAINS_MISSING"))
        end
        return
    end
    local want = Live.On()   -- the registries find a filter by its function: a second add or remove does nothing
    if want then
        util.AddSenderNameFilter(Live.SenderFilter)
        util.AddMessageEventFilter("CHAT_MSG_SYSTEM", Live.PresenceFilter)
        local m, why = model()
        if not why then last = m end
    else
        util.RemoveSenderNameFilter(Live.SenderFilter)
        util.RemoveMessageEventFilter("CHAT_MSG_SYSTEM", Live.PresenceFilter)
        last, gone, joined = nil, {}, {}
    end
    registered = want
end
function Live.Registered() return registered end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function() Live.Sync() end)
API.RegisterEvents(frame, { "PLAYER_LOGIN" })

Live._test = { reset = function() registered, missing, patterns = false, false, nil end, joined = function() return joined end }
