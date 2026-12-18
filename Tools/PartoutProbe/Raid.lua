-- PartoutProbe, Raid.lua: what the raid and dungeon helpers (#194,
-- docs/RAID-HELPERS.md section 5) need to know before PR B and PR C.
--
--   /fp steps partout raidseul   alone, then in a party with your other
--                                client, then a dungeon entered and left:
--                                M0 the gate's moment (PLAYER_ENTERING_WORLD,
--                                the next frame, LOADING_SCREEN_DISABLED),
--                                M1 durability, M4 weapon enchants, M6 ready
--                                check, countdown and a mark from clicks, M6b
--                                a repair bot, a PARTY message and the group
--                                events inside the dungeon
--   /fp partout raid             what this client recorded (entries, group
--                                events, messages received)
--
-- The watcher records every world entry, with or without the procedure, so
-- the OTHER client needs only the probe deployed. Never saved or logged: a
-- name, a GUID or a link (their shapes only); zone and instance ids are kept.
-- Addon messages only on PARTY, on the test prefix, never GUILD or a channel.
-- Nothing is said in chat: a ready check, a countdown and a mark are the
-- stimulus, started by the owner's own clicks.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local show, shape = Probe.Show, Probe.Shape
local function say(msg) Probe:Say("raid: " .. msg) end

local PREFIX = "ParsePartoutT"
local TAG = "RP"              -- this file's addon messages: "RP <kind> <n>"
local KEEP = 60               -- entries and events kept
local SLOTS = 19              -- equipped slots 1-19
local HANDS = { 16, 17 }      -- main hand, off hand

local function secret(v) return type(issecretvalue) == "function" and issecretvalue(v) or false end

local function db()
    PartoutProbeDB.raid = PartoutProbeDB.raid or {}
    local d = PartoutProbeDB.raid
    d.entries = d.entries or {}     -- M0: each world entry's three readings
    d.events = d.events or {}       -- group, ready check, countdown, mark, spellcast events, in order
    d.received = d.received or {}   -- the test messages that arrived here
    d.reads = d.reads or {}         -- [label] = a durability or enchant read
    return d
end

local function push(list, item)
    list[#list + 1] = item
    while #list > KEEP do table.remove(list, 1) end
end

local function event(name, detail)
    local e = { at = time(), t = GetTime(), event = name, detail = detail }
    push(db().events, e)
    say(name .. " " .. (detail or ""))
    return e
end

--------------------------------------------------------------------------------
-- M1: durability, every slot
--------------------------------------------------------------------------------

local function durability(label)
    local out = { at = time(), slots = {}, readable = 0, secret = 0, none = 0 }
    local fn = rawget(_G, "GetInventoryItemDurability")
    for slot = 1, SLOTS do
        local ok, cur, max = Probe:Try("GetInventoryItemDurability " .. slot, fn, slot)
        local s = { cur = show(cur), max = show(max), curSecret = secret(cur), maxSecret = secret(max) }
        if not ok then
            s.error = true
        elseif s.curSecret or s.maxSecret then
            out.secret = out.secret + 1
        elseif type(cur) == "number" and type(max) == "number" and max > 0 then
            out.readable = out.readable + 1
            s.pct = math.floor(cur / max * 1000 + 0.5) / 10
        else
            out.none = out.none + 1
        end
        out.slots[slot] = s
    end
    if label then db().reads["durability " .. label] = out end
    local line = string.format("durability %s: %d readable, %d secret, %d without", label or "", out.readable, out.secret, out.none)
    say(line)
    return out, line
end

--------------------------------------------------------------------------------
-- M4: weapon enchants, both APIs
--------------------------------------------------------------------------------

local function enchants(label)
    local out = { at = time(), hands = {} }
    local get = C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo
    for _, slot in ipairs(HANDS) do
        local ok, info = Probe:Try("GetTemporaryEnchantmentInfo " .. slot, get, slot)
        local h = { ok = ok, secret = secret(info), type = type(info) }
        if ok and type(info) == "table" and not secret(info) then
            for _, k in ipairs({ "enchantID", "remainingTimeMs", "chargesRemaining", "hasExpirationTime" }) do
                local v = info[k]
                h[k] = show(v)
                h[k .. "Secret"] = secret(v)
            end
        end
        out.hands[slot] = h
    end
    local legacy = Probe.Pack(Probe:Try("GetWeaponEnchantInfo", rawget(_G, "GetWeaponEnchantInfo")))
    out.legacy = {}
    for i = 2, legacy.n do out.legacy[i - 1] = show(legacy[i]) end
    if label then db().reads["enchants " .. label] = out end
    local line = string.format("enchants %s: main %s, off %s; legacy %s", label or "",
        Probe.Describe(out.hands[16]), Probe.Describe(out.hands[17]), table.concat(out.legacy, ", "))
    say(line)
    return out, line
end

--------------------------------------------------------------------------------
-- M0: the gate's moment, recorded at every world entry
--------------------------------------------------------------------------------

-- Every call through Try: a missing function is logged, never a throw in the
-- event handler.
local function snapshot(point)
    local _, inside, kind = Probe:Try("IsInInstance", rawget(_G, "IsInInstance"))
    local info = Probe.Pack(Probe:Try("GetInstanceInfo", rawget(_G, "GetInstanceInfo")))
    table.remove(info, 1)                                  -- Try's ok
    local _, lock = Probe:Try("InCombatLockdown", rawget(_G, "InCombatLockdown"))
    local _, fighting = Probe:Try("UnitAffectingCombat", rawget(_G, "UnitAffectingCombat"), "player")
    local dur = durability(nil)
    return { point = point, t = GetTime(),
             inside = show(inside), kind = show(kind),
             infoType = show(info[2]), instanceID = show(info[8]),
             lockdown = show(lock), affecting = show(fighting), affectingSecret = secret(fighting),
             durReadable = dur.readable, durSecret = dur.secret }
end

local entry
local function record(point)
    if not entry then return end
    local s = snapshot(point)
    entry.points[#entry.points + 1] = s
    say(string.format("M0 %s: inside %s %s, info %s id %s, lockdown %s, combat %s, durability %d readable",
        point, s.inside, s.kind, s.infoType, s.instanceID, s.lockdown, s.affecting, s.durReadable))
end

--------------------------------------------------------------------------------
-- M6: the clicks. The steps panel's Run is the owner's click; the mark is a
-- secure button's /tm macro, both mouse edges, shown only out of combat.
--------------------------------------------------------------------------------

local mark = CreateFrame("Button", nil, nil, "SecureActionButtonTemplate")
mark:SetSize(160, 32)
mark:SetPoint("CENTER", 0, -180)
mark:RegisterForClicks("AnyUp", "AnyDown")
mark:SetAttribute("type", "macro")
mark:SetAttribute("macrotext", "/tm 8")
mark.text = mark:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
mark.text:SetPoint("CENTER")
mark.text:SetText("Skull on target")
mark.bg = mark:CreateTexture(nil, "BACKGROUND")
mark.bg:SetAllPoints()
mark.bg:SetColorTexture(0, 0, 0, 0.7)
mark:Hide()
local function showMark(on)
    if InCombatLockdown() then say("mark button: in combat, left as it is"); return end
    mark:SetShown(on)
end

local blocked = {}
NS.lib.onBlocked(function(ev, addon, func)       -- the module's one listener, shared (PartoutProbe.lua)
    local b = { event = ev, addon = show(addon), func = show(func), t = GetTime() }
    blocked[#blocked + 1] = b
    event("BLOCKED", ev .. " " .. b.addon .. " " .. b.func)
end)
local function blockedSince(t)
    local n = 0
    for _, b in ipairs(blocked) do if b.t >= t then n = n + 1 end end
    return n
end

local function click(label, fn, ...)
    local t = GetTime()
    local ok, a, b = Probe:Try(label, fn, ...)
    return { ok = ok, ret = show(a), ret2 = show(b), t = t }
end

local function seen(name, since)
    for i = #db().events, 1, -1 do
        local e = db().events[i]
        if e.t < since then break end
        if e.event == name then return e end
    end
    return nil
end

--------------------------------------------------------------------------------
-- Messages on PARTY, test prefix. Three forms only, parsed on receipt (Codex
-- on #216): "RP inside <n>", "RP rejoined <n>", "RP bot <spell> <n>".
--------------------------------------------------------------------------------

local SUCCESS = (Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.Success) or 0
local sent = 0
local function sendParty(kind)
    sent = sent + 1
    local text = string.format("%s %s %d", TAG, kind, sent)
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage
    local ok, res = Probe:Try("SendAddonMessage PARTY", send, PREFIX, text, "PARTY")
    local e = event("SENT", text .. " ok " .. tostring(ok) .. " result " .. show(res))
    e.kind, e.n = kind:match("^(%a+)"), sent
    e.sentOK = ok and not secret(res) and res == SUCCESS
    return e.sentOK, e.detail
end

local function parse(text)
    local n = text:match("^RP inside (%d+)$")
    if n then return { kind = "inside", n = tonumber(n) } end
    n = text:match("^RP rejoined (%d+)$")
    if n then return { kind = "rejoined", n = tonumber(n) } end
    local spell
    spell, n = text:match("^RP bot (%d+) (%d+)$")
    if spell then return { kind = "bot", spell = tonumber(spell), n = tonumber(n) } end
    return nil
end

--------------------------------------------------------------------------------
-- The repair bots (M6b): the spells that summon them, from the client's
-- SpellEffect at 71427 and 71542 (effect 28, summon: 22700 Field Repair Bot
-- 74A, NPC 14337; 1307385 Repair Bot, 254695; 1324661 Portable Repair Bot,
-- 277849), and each bot item's own use spell asked of the client (18232,
-- 279949, 287961), so a re-id still matches. Never 22704 or 1263034: those
-- craft the item (effect 24), and a craft deploys nothing (Codex on #219).
--------------------------------------------------------------------------------

local BOT_SPELLS = { [22700] = true, [1307385] = true, [1324661] = true }
local BOT_ITEMS = { 18232, 279949, 287961 }
local function isBot(spellID)
    if secret(spellID) or type(spellID) ~= "number" then return false end
    if BOT_SPELLS[spellID] then return true end
    local get = C_Item and C_Item.GetItemSpell
    for _, item in ipairs(BOT_ITEMS) do
        local ok, _, id = Probe:Try("GetItemSpell " .. item, get, item)
        if ok and not secret(id) and id == spellID then return true end
    end
    return false
end

--------------------------------------------------------------------------------
-- The watcher
--------------------------------------------------------------------------------

local repairStep = false   -- M6b: a bot's successful cast is announced on PARTY, once
local ev = CreateFrame("Frame")
local EVENTS = { "PLAYER_ENTERING_WORLD", "LOADING_SCREEN_DISABLED", "GROUP_JOINED", "GROUP_LEFT",
                 "READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED", "START_PLAYER_COUNTDOWN",
                 "CANCEL_PLAYER_COUNTDOWN", "RAID_TARGET_UPDATE", "CHAT_MSG_ADDON" }
Probe:RegisterEvents(ev, EVENTS)
local cast = CreateFrame("Frame")
cast:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
cast:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")

ev:SetScript("OnEvent", function(_, name, ...)
    if name == "PLAYER_ENTERING_WORLD" then
        local login, reload = ...
        entry = { at = time(), login = show(login), reload = show(reload), points = {} }
        push(db().entries, entry)
        record("PLAYER_ENTERING_WORLD")
        C_Timer.After(0, function() record("next frame") end)
    elseif name == "LOADING_SCREEN_DISABLED" then
        record("LOADING_SCREEN_DISABLED")
    elseif name == "GROUP_JOINED" or name == "GROUP_LEFT" then
        local category, guid = ...
        event(name, "category " .. show(category) .. " party " .. shape(guid))
    elseif name == "READY_CHECK" then
        local who, left = ...
        event(name, "by " .. shape(who) .. " time " .. show(left))
    elseif name == "READY_CHECK_CONFIRM" then
        local unit, ready = ...
        event(name, "unit " .. show(unit) .. " ready " .. show(ready))
    elseif name == "READY_CHECK_FINISHED" then
        event(name, "preempted " .. show(...))
    elseif name == "START_PLAYER_COUNTDOWN" then
        local by, left, total, inform, byName = ...
        event(name, string.format("by %s left %s total %s chat %s name %s", shape(by), show(left), show(total), show(inform), shape(byName)))
    elseif name == "CANCEL_PLAYER_COUNTDOWN" then
        local by, inform, byName = ...
        event(name, string.format("by %s chat %s name %s", shape(by), show(inform), shape(byName)))
    elseif name == "RAID_TARGET_UPDATE" then
        local _, idx = Probe:Try("GetRaidTargetIndex", rawget(_G, "GetRaidTargetIndex"), "target")
        event(name, "target's mark " .. show(idx) .. (secret(idx) and " (secret)" or ""))
    elseif name == "CHAT_MSG_ADDON" then
        local prefix, text, channel, sender = ...
        if secret(prefix) or prefix ~= PREFIX or secret(text) or type(text) ~= "string" then return end
        if text:sub(1, 3) ~= TAG .. " " then return end
        local msg = not secret(channel) and channel == "PARTY" and parse(text)
        if not msg then
            -- Anything else on the test prefix: counted, never kept.
            db().ignored = (db().ignored or 0) + 1
            return
        end
        local _, _, kind = Probe:Try("IsInInstance", rawget(_G, "IsInInstance"))
        msg.at, msg.t, msg.sender, msg.inside = time(), GetTime(), shape(sender), show(kind)
        push(db().received, msg)
        say(string.format("received %s #%d%s on PARTY from %s in %s", msg.kind, msg.n,
            msg.spell and (" spell " .. msg.spell) or "", msg.sender, msg.inside))
    end
end)

cast:SetScript("OnEvent", function(_, name, unit, castGUID, spellID)
    local found, info
    if not secret(spellID) then found, info = Probe:Try("GetSpellInfo", C_Spell and C_Spell.GetSpellInfo, spellID) end
    if not found then info = nil end
    local spell = type(info) == "table" and not secret(info) and info.name or nil
    local bot = isBot(spellID)
    event(name, string.format("spell %s%s %s, cast %s%s", show(spellID), secret(spellID) and " (secret)" or "",
        show(spell), shape(castGUID), bot and ", a repair bot" or ""))
    if name == "UNIT_SPELLCAST_SUCCEEDED" and repairStep and bot then
        repairStep = false
        local _, _, kind = Probe:Try("IsInInstance", rawget(_G, "IsInInstance"))
        say("the bot's cast, in " .. show(kind) .. ": announced from the event's handler")
        sendParty("bot " .. spellID)
    end
end)

--------------------------------------------------------------------------------
-- M6c, a repair bot seen nearby (the owner, 2026-12-17: Stakeout's way, its
-- Questie integration): every unit a client is shown, from a nameplate, the
-- target or the mouseover, its NPC id read from a plain creature GUID. Always
-- on, nothing to do: the owner plays, a bot comes up in a raid. Saved: each
-- bot sighting (its NPC id, where it was seen, whether its GUID and name were
-- plain, UnitPlayerControlled, combat, the friendly nameplates CVar), and per
-- instance type counts of the creature units seen and how many had a secret
-- GUID. Never a name, a GUID or anything of a player.
--
-- Zero sightings alone can't tell "no bot" from "a bot the client can't
-- read" (Codex on #219), so two witnesses that don't depend on the GUID: a
-- group member's bot summon (UNIT_SPELLCAST_SUCCEEDED on raidN/partyN, its
-- spell id plain; per instance type, how many group casts had a secret
-- one), and the `bot` procedure, where the owner says "I see one" and then
-- reads each source on that bot on purpose: the mouseover by typing
-- /fp partout bot with the cursor on it, the target and every nameplate shown
-- by a Read press. Each read is recorded by its shape (the bot, another NPC,
-- a secret GUID, nothing), never a name or a GUID; anything but the bot or a
-- secret GUID on the unit named is inconclusive.
--------------------------------------------------------------------------------

local BOT_NPCS = { [14337] = "Field Repair Bot 74A", [254695] = "Repair Bot", [277849] = "Portable Repair Bot" }
local SIGHTINGS = 40

local function npcOf(guid)
    if secret(guid) or type(guid) ~= "string" then return nil end
    local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
    return nil
end

local function counts(kind)
    local d = db()
    d.units = d.units or {}
    d.units[kind] = d.units[kind] or { seen = 0, secretGuid = 0, npc = 0, player = 0 }
    return d.units[kind]
end

local lastBot = {}   -- [source] = GetTime() of its last saved sighting, one a minute per source
local witness        -- the open witness, from the `bot` procedure's Seen press

-- One unit read on purpose: "bot" (one of BOT_NPCS), "secret" (its GUID is
-- secret: the client can't tell), or inconclusive: "npc" (another NPC id),
-- "player", "other" (no NPC id), "none" (no such unit).
local function shapeOf(unit)
    local okE, exists = Probe:Try("UnitExists", rawget(_G, "UnitExists"), unit)
    if not okE or secret(exists) or not exists then return { shape = "none" } end
    local _, isPlayer = Probe:Try("UnitIsPlayer", rawget(_G, "UnitIsPlayer"), unit)
    if isPlayer == true then return { shape = "player" } end
    local _, guid = Probe:Try("UnitGUID", rawget(_G, "UnitGUID"), unit)
    local _, controlled = Probe:Try("UnitPlayerControlled", rawget(_G, "UnitPlayerControlled"), unit)
    local _, name = Probe:Try("UnitName", rawget(_G, "UnitName"), unit)
    local id = npcOf(guid)
    local shape = secret(guid) and "secret" or (id and BOT_NPCS[id] and "bot") or (id and "npc") or "other"
    return { shape = shape, npc = shape == "bot" and id or nil, controlled = show(controlled), nameSecret = secret(name) }
end

local CONCLUSIVE = { bot = true, secret = true }

-- Saves one attempt of the open witness: its source and what it read.
local function attempt(source, r)
    if not witness then return false, "press Seen first" end
    r.source, r.after = source, math.floor(GetTime() - witness.gt)
    push(witness.attempts, r)
    while #witness.attempts > 20 do table.remove(witness.attempts, 1) end
    local verdict = CONCLUSIVE[r.shape] and r.shape or "inconclusive (" .. r.shape .. "): go Back and try again"
    say(string.format("M6c witness: %s read %s", source, verdict))
    return r.shape == "bot", source .. ": " .. verdict
end

-- The mouseover, read by a typed command: the cursor stays on the bot.
local function readMouseover() return attempt("mouseover", shapeOf("mouseover")) end
Probe:Command("bot", function() readMouseover() end, "the bot procedure: read the unit under the cursor (#196)")

-- Every nameplate shown now, at the press: the bot's, or how many creature
-- plates hid their GUID (inconclusive), or none at all.
local function readPlates()
    local plates, hidden = 0, 0
    for i = 1, 40 do
        local r = shapeOf("nameplate" .. i)
        if r.shape ~= "none" and r.shape ~= "player" then
            plates = plates + 1
            if r.shape == "bot" then
                r.plates = plates
                return attempt("nameplate", r)
            end
            if r.shape == "secret" then hidden = hidden + 1 end
        end
    end
    return attempt("nameplate", { shape = plates == 0 and "none" or (hidden > 0 and "hidden" or "npc"),
                                  plates = plates, hidden = hidden })
end

-- The last group bot cast, for a sighting's sinceCast.
local lastCast

local function sighted(unit, source)
    local okE, exists = Probe:Try("UnitExists", rawget(_G, "UnitExists"), unit)
    if not okE or secret(exists) or not exists then return end
    local _, _, kind = Probe:Try("IsInInstance", rawget(_G, "IsInInstance"))
    kind = (not secret(kind) and type(kind) == "string") and kind or "?"
    local c = counts(kind)
    local _, isPlayer = Probe:Try("UnitIsPlayer", rawget(_G, "UnitIsPlayer"), unit)
    if isPlayer == true then c.player = c.player + 1; return end
    c.seen = c.seen + 1
    local _, guid = Probe:Try("UnitGUID", rawget(_G, "UnitGUID"), unit)
    if secret(guid) then c.secretGuid = c.secretGuid + 1 end
    local id = npcOf(guid)
    if id then c.npc = c.npc + 1 end
    if not (id and BOT_NPCS[id]) then return end
    if lastBot[source] and GetTime() - lastBot[source] < 60 then return end
    lastBot[source] = GetTime()
    local _, name = Probe:Try("UnitName", rawget(_G, "UnitName"), unit)
    local _, controlled = Probe:Try("UnitPlayerControlled", rawget(_G, "UnitPlayerControlled"), unit)
    local cvar = rawget(_G, "C_CVar")
    local _, friends = Probe:Try("GetCVar", type(cvar) == "table" and cvar.GetCVar, "nameplateShowFriends")
    local _, lock = Probe:Try("InCombatLockdown", rawget(_G, "InCombatLockdown"))
    local d = db()
    d.bots = d.bots or {}
    local b = { at = time(), npc = id, bot = BOT_NPCS[id], source = source, unit = show(unit), inside = kind,
                nameSecret = secret(name), controlled = show(controlled), friendlyPlates = show(friends),
                combat = show(lock), sinceCast = lastCast and math.floor(GetTime() - lastCast) or nil }
    push(d.bots, b)
    while #d.bots > SIGHTINGS do table.remove(d.bots, 1) end
    say(string.format("M6c: %s (%d) from %s in %s, name secret %s, player-controlled %s, friendly plates %s, combat %s",
        b.bot, id, source, kind, tostring(b.nameSecret), b.controlled, b.friendlyPlates, b.combat))
end

-- A group member's bot cast: the deployment, independent of the bot's GUID.
local casts = CreateFrame("Frame")
Probe:RegisterEvents(casts, { "UNIT_SPELLCAST_SUCCEEDED" })
casts:SetScript("OnEvent", function(_, _, unit, _, spellID)
    local ok, err = pcall(function()
        if secret(unit) or type(unit) ~= "string" then return end
        local group = unit:match("^(raid)%d+$") or unit:match("^(party)%d+$")
        if not group then return end
        local _, _, kind = Probe:Try("IsInInstance", rawget(_G, "IsInInstance"))
        kind = (not secret(kind) and type(kind) == "string") and kind or "?"
        local c = counts(kind)
        c.groupCasts = (c.groupCasts or 0) + 1
        if secret(spellID) then c.groupCastSecret = (c.groupCastSecret or 0) + 1; return end
        if not isBot(spellID) then return end
        lastCast = GetTime()
        local d = db()
        d.deploys = d.deploys or {}
        push(d.deploys, { at = time(), spell = spellID, group = group, inside = kind })
        while #d.deploys > SIGHTINGS do table.remove(d.deploys, 1) end
        say(string.format("M6c: a group member's repair bot cast (%d) in %s", spellID, kind))
    end)
    if not ok then say("M6c: ERROR " .. show(err)) end
end)

local near = CreateFrame("Frame")
Probe:RegisterEvents(near, { "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT" })
near:SetScript("OnEvent", function(_, name, unit)
    local ok, err = pcall(function()
        if name == "NAME_PLATE_UNIT_ADDED" then
            if not secret(unit) and type(unit) == "string" then sighted(unit, "nameplate") end
        elseif name == "PLAYER_TARGET_CHANGED" then
            sighted("target", "target")
        else
            sighted("mouseover", "mouseover")
        end
    end)
    if not ok then say("M6c: ERROR " .. show(err)) end
end)

--------------------------------------------------------------------------------
-- The report and the procedure
--------------------------------------------------------------------------------

local function report()
    local d = db()
    say(string.format("%d entries, %d events, %d messages received, %d ignored", #d.entries, #d.events, #d.received, d.ignored or 0))
    for i = math.max(1, #d.entries - 3), #d.entries do
        local e = d.entries[i]
        say(string.format("entry %d: login %s reload %s, %d readings", i, e.login, e.reload, #e.points))
    end
    -- Records an earlier revision saved (Codex on #219): a cast is evidence
    -- only for a summon spell (rev 1 also kept the crafts), and a witness
    -- without `attempts` (rev 1's passive `units`) proves nothing.
    for _, w in ipairs(d.deploys or {}) do
        if isBot(w.spell) then
            say(string.format("bot summon %d by %s in %s", w.spell, w.group, w.inside))
        else
            say(string.format("not a deployment (an earlier revision's craft %s), ignored", show(w.spell)))
        end
    end
    for _, w in ipairs(d.witnesses or {}) do
        if type(w.attempts) ~= "table" then
            say(string.format("witness in %s: an earlier revision's, inconclusive", show(w.inside)))
        else
            local by = {}
            for _, a in ipairs(w.attempts) do by[#by + 1] = a.source .. ":" .. a.shape end
            say(string.format("witness in %s: %s", w.inside, #by > 0 and table.concat(by, ", ") or "nothing read"))
        end
    end
    for _, b in ipairs(d.bots or {}) do
        say(string.format("bot %s from %s in %s", b.bot, b.source, b.inside))
    end
    for kind, c in pairs(d.units or {}) do
        say(string.format("units in %s: %d creatures, %d secret GUIDs, %d NPC ids read, %d players", kind, c.seen, c.secretGuid, c.npc, c.player))
    end
    for _, r in ipairs(d.received) do
        say(string.format("received %s #%d%s in %s", r.kind, r.n, r.spell and (" spell " .. r.spell) or "", r.inside))
    end
end
Probe:Command("raid", function() report() end, "what this client recorded for the raid helpers (#194)")

local function describe(e)
    if not e then return false, "no entry recorded" end
    local parts = {}
    for _, p in ipairs(e.points) do
        parts[#parts + 1] = string.format("%s: %s %s id %s, lockdown %s, combat %s, durability %d",
            p.point, p.inside, p.kind, p.instanceID, p.lockdown, p.affecting, p.durReadable)
    end
    return #e.points > 0, "reload " .. e.reload .. "; " .. table.concat(parts, " | ")
end
local function lastEntry() return describe(db().entries[#db().entries]) end

-- A reload's reading (Codex on #216): the procedure resumes at PLAYER_LOGIN,
-- before this session's PLAYER_ENTERING_WORLD, so the step waits for THIS
-- session's entry, flagged a reload, with its readings in. A reload step the
-- owner skipped leaves the same session: its reading is passed over.
local SESSION = tostring(time()) .. ":" .. tostring(GetTime())
local function markReload(label)
    return function() db().reloadMark = { label = label, session = SESSION }; return true end
end
local function reloaded(label)
    local m = db().reloadMark
    if not m or m.label ~= label then return false, "no reload asked" end
    if m.session == SESSION then return false, "no reload happened: the step was skipped" end
    return true
end
local function entryRead()
    if not entry then return false, "waiting for this session's world entry" end
    if entry.reload ~= "true" then return false, "this session's entry isn't a reload" end
    local pew, nextFrame, lsd
    for _, p in ipairs(entry.points) do
        if p.point == "PLAYER_ENTERING_WORLD" then pew = p
        elseif p.point == "next frame" then nextFrame = p
        elseif p.point == "LOADING_SCREEN_DISABLED" then lsd = p end
    end
    if not (pew and nextFrame) then return false, "waiting for the entry's readings" end
    if not lsd and GetTime() - pew.t < 5 then return false, "waiting for LOADING_SCREEN_DISABLED" end
    local ok, line = describe(entry)
    return ok, line .. (lsd and "" or " | no LOADING_SCREEN_DISABLED within 5 s")
end
local function inCombatAtEntry()
    local p = entry and entry.points[1]
    return p ~= nil and (p.lockdown == "true" or p.affecting == "true"), p and ("lockdown " .. p.lockdown .. ", combat " .. p.affecting) or "no reading"
end

-- A click's call and the event it should bring, as two steps (Codex on
-- #216): the event may come after the click's handler returns.
local function clickStep(text, button, label, name, arg, key)
    return { text = text, button = button,
      run = function()
          local t = GetTime()
          db()[key] = t
          local r = click(label, C_PartyInfo and C_PartyInfo[name], arg)   -- looked up at the click
          return r.ok, string.format("%s: call %s, returned %s, blocked so far %d", label,
              r.ok and "ran" or "raised", r.ret, blockedSince(t))
      end }
end
local function eventStep(text, name, key)
    return { text = text,
      wait = function()
          local t = db()[key]
          local e = t and seen(name, t)
          if e then return true, e.detail end
          return false, "no " .. name .. " yet"
      end, timeout = 10,
      check = function()
          local t = db()[key] or 0
          return seen(name, t) ~= nil and blockedSince(t) == 0, string.format("%s %s, blocked %d", name, seen(name, t) and "seen" or "not seen", blockedSince(t))
      end }
end

local mark0, bot0, group0
Probe:Steps("raidseul", {
    title = "Raid helpers (#194): alone, in a party, in a dungeon",
    rev = 4,   -- 3: step 9 names its button, Cancel (the owner, run #814); 4: the bot's summon spells, not its crafts (Codex on #219)
    { text = "You need: your OTHER client with PartoutProbe, in a party with this character, THIS character the leader. Out of combat, in town.\nHave an oil or a sharpening stone, and a repair bot if this character is an engineer.\n\nPress Next when you're grouped." },
    { text = "Reading your gear's durability (M1).", auto = true,
      run = function() local out, line = durability("town"); return out.readable > 0, line end },
    { text = "Put an oil or a sharpening stone on a weapon (Skip if you have none), then press Next.",
      check = function() local out, line = enchants("applied"); return out.hands[16] ~= nil, line end },
    clickStep("Press Run: it starts a ready check from this click (M6). Answer it on both clients.",
        "Ready check", "DoReadyCheck", "DoReadyCheck", nil, "readyAt"),
    eventStep("Waiting for the ready check to start. This step ends by itself.", "READY_CHECK", "readyAt"),
    { text = "Waiting for the ready check to finish. This step ends by itself.",
      wait = function()
          local t = db().readyAt
          return t ~= nil and seen("READY_CHECK_FINISHED", t) ~= nil, "no READY_CHECK_FINISHED yet"
      end, timeout = 60 },
    clickStep("Press Run: a 10-second pull countdown from this click (M6). Watch both clients.",
        "Countdown 10", "DoCountdown 10", "DoCountdown", 10, "countAt"),
    eventStep("Waiting for the countdown to start. This step ends by itself.", "START_PLAYER_COUNTDOWN", "countAt"),
    clickStep("Press Cancel at once, before it reaches 0: it cancels the countdown (DoCountdown 0).",
        "Cancel", "DoCountdown 0", "DoCountdown", 0, "cancelAt"),
    eventStep("Waiting for the cancel. This step ends by itself.", "CANCEL_PLAYER_COUNTDOWN", "cancelAt"),
    { text = "Did the countdown show and then stop on your OTHER client too?", ask = true },
    { text = "Target your other character (or any NPC), then click the \"Skull on target\" button in the middle of the screen. This step ends when a mark changes.",
      when = function() mark0 = GetTime(); showMark(true); return true end,
      event = "RAID_TARGET_UPDATE",
      leave = function() showMark(false) end,
      check = function() return blockedSince(mark0 or 0) == 0, "blocked " .. blockedSince(mark0 or 0) end },
    { text = "Is the skull on your target? (Then right-click its portrait, Target Marker Icons, None, to clear it.)", ask = true },
    { text = "Now the dungeon (M0). Both characters walk into any dungeon's portal. When the loading screen is over, press Next.",
      check = function() return lastEntry() end },
    { text = "Inside, out of combat: press Run to send a test message on PARTY from this click (your other client records it).",
      button = "Send", run = function() return sendParty("inside") end },
    { text = "Only an engineer with a repair bot: use it now, here inside, out of combat (or press Skip). Its cast is announced to your party from the spell event's handler, not a click (M6b).",
      when = function() repairStep = true; bot0 = GetTime(); return true end,
      wait = function()
          local e = bot0 and seen("SENT", bot0)
          if e and e.kind == "bot" then return e.sentOK, e.detail end
          return false, "no repair bot cast yet"
      end, timeout = 120,
      leave = function() repairStep = false end },
    { when = function() group0 = GetTime(); return true end,
      text = "Still inside: leave the party (right-click your portrait, Leave Party), then have your OTHER client invite you back at once (before the dungeon puts you out). Press Next once you're back in the party.",
      check = function()
          local left = group0 and seen("GROUP_LEFT", group0) ~= nil
          local joined = group0 and seen("GROUP_JOINED", group0) ~= nil
          return left and joined, "GROUP_LEFT " .. tostring(left) .. ", GROUP_JOINED " .. tostring(joined)
      end },
    { text = "Press Run to send another test message on PARTY, now in the new party.",
      button = "Send", run = function() return sendParty("rejoined") end },
    { text = "Still inside, out of combat: /reload (the gate's reload inside an instance).", reload = true,
      when = markReload("inside") },
    { text = "Reading this reload's world entry. This step ends by itself.",
      when = function() return reloaded("inside") end,
      wait = entryRead, timeout = 30 },
    { text = "If you can: pull a mob and /reload IN combat (or press Skip).", reload = true,
      when = markReload("combat") },
    { text = "Reading that reload's world entry. This step ends by itself.",
      when = function() return reloaded("combat") end,
      wait = entryRead, timeout = 30,
      check = inCombatAtEntry },
    { text = "Leave the dungeon (walk out, or leave the party and wait). When the loading screen is over, press Next.",
      check = function() return lastEntry() end },
    { text = "Done. On your OTHER client type /fp partout raid, then /reload BOTH clients to save. (The bot's message there carries the number this client logged as SENT.)", reload = true },
})

-- M6c's witness: the owner sees a bot, then reads each source on it on
-- purpose. A step passes only when it read the bot; a secret GUID fails it
-- (the answer), anything else says to go Back and try again.
local function lastFrom(source, missing)
    return function()
        local last
        -- Only reads no earlier check judged (Seen starts a new list), so a
        -- Back and Next needs a new read.
        for _, a in ipairs(witness and witness.attempts or {}) do
            if a.source == source and not a.judged then last = a end
        end
        if not last then return false, missing end
        for _, a in ipairs(witness.attempts) do
            if a.source == source then a.judged = true end
        end
        local verdict = CONCLUSIVE[last.shape] and last.shape or "inconclusive (" .. last.shape .. "): go Back and try again"
        return last.shape == "bot", source .. ": " .. verdict
    end
end
Probe:Steps("bot", {
    title = "Raid helpers (#196): a repair bot, witnessed",
    rev = 2,   -- 2: each source read on purpose, the summon spells (Codex on #219)
    { text = "For a raid night. When you SEE an engineer's repair bot standing near you, press Next." },
    { text = "A repair bot is standing near you: press Seen.", button = "Seen",
      run = function()
          local _, _, kind = Probe:Try("IsInInstance", rawget(_G, "IsInInstance"))
          local cvar = rawget(_G, "C_CVar")
          local _, plates = Probe:Try("GetCVar", type(cvar) == "table" and cvar.GetCVar, "nameplateShowFriends")
          witness = { gt = GetTime(), at = time(), inside = show(kind), friendlyPlates = show(plates), attempts = {} }
          local d = db()
          d.witnesses = d.witnesses or {}
          push(d.witnesses, witness)
          while #d.witnesses > 10 do table.remove(d.witnesses, 1) end
          return true, "witness open in " .. witness.inside .. ", friendly plates " .. witness.friendlyPlates
      end },
    { text = "Put your mouse over the bot and, WITHOUT moving it, type /fp partout bot in chat (Enter). Then press Next.",
      check = lastFrom("mouseover", "no /fp partout bot typed in this step") },
    { text = "Click the bot to target it, then press Read.", button = "Read",
      run = function() attempt("target", shapeOf("target")); return true end,
      check = lastFrom("target", "nothing read") },
    { text = "Friendly nameplates on: press Shift-V (twice if they were already on), look at the bot, then press Read.",
      button = "Read", run = function() readPlates(); return true end,
      check = lastFrom("nameplate", "nothing read") },
    { text = "Was it a repair bot (Field Repair Bot 74A, Repair Bot or Portable Repair Bot)?", ask = true },
    { text = "Done. /reload when the raid allows it, to save.", reload = true },
})

NS._test = NS._test or {}
NS._test.raid = { db = db, durability = durability, enchants = enchants, snapshot = snapshot,
                  report = report, lastEntry = lastEntry, sendParty = sendParty, mark = mark, parse = parse,
                  isBot = isBot, entryRead = entryRead, npcOf = npcOf, near = near, readPlates = readPlates,
                  events = ev, cast = cast, setRepair = function(on) repairStep = on end }
