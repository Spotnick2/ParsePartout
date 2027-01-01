-- PartoutProbe, Butin.lua: who is told what was looted (#324, M19,
-- docs/FOREVER-PROBE.md). The boss loot window reads CHAT_MSG_LOOT for what
-- the master looter took before anyone opened the corpse: does every client
-- in the raid get those lines, from how far, in what words, and plain?
--
-- Passive, and it sends nothing, so unlike raidsoir it asks nothing: in a RAID
-- instance each client records by itself, a /reload included.
--
--   /fp partout butin     what this client recorded
--
-- Saved: each line about a rare item or better (the item's id, its count, which
-- family of the client's formats, whether the receiver is the player, in sight and in
-- range, the seconds since the last kill), the rest counted only; each loot
-- window's items with their corpses (creature GUIDs); each kill and pull.
-- Never a player's name or GUID, nor a line's text.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local show = Probe.Show
local function say(msg) Probe:Say("butin: " .. msg) end

local LINES, WINDOWS, FIGHTS = 400, 150, 80
local RARE = 3

local function secret(v) return type(issecretvalue) == "function" and issecretvalue(v) or false end
-- A read as text: raised, secret, or the plain value.
local function val(ok, v)
    if not ok then return "raised" end
    if secret(v) then return "secret" end
    return show(v)
end
local function lib(ns, name)
    local t = rawget(_G, ns)
    return type(t) == "table" and t[name] or nil
end
local function call(name, ...) return Probe:Try(name, rawget(_G, name), ...) end

local function db()
    PartoutProbeDB.butin = PartoutProbeDB.butin or {}
    local d = PartoutProbeDB.butin
    d.lines, d.windows, d.fights = d.lines or {}, d.windows or {}, d.fights or {}
    d.low = d.low or {}              -- [what]: lines not kept, counted
    return d
end
local function keep(list, e, most)
    list[#list + 1] = e
    while #list > most do table.remove(list, 1) end
end

local function inRaid()
    local ok, inside, kind = call("IsInInstance")
    return ok and not secret(inside) and not secret(kind) and inside and kind == "raid" or false
end

-- The client's own formats, the longest words first: a line is of the first one
-- whose words before the link it has. A stack's (_MULTIPLE) are the same words
-- in French and English, so this names the family; `count` says the stack.
local FORMATS = { "LOOT_ITEM_WHILE_PLAYER_INELIGIBLE", "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_PUSHED",
    "LOOT_ITEM_CREATED_SELF", "LOOT_ITEM_CREATED", "LOOT_ITEM_SELF", "LOOT_ITEM" }
local function formatOf(text)
    for _, name in ipairs(FORMATS) do
        local f = rawget(_G, name)
        if type(f) == "string" then
            local who, words = f:match("^(%%s)(.-)%%s")
            if not who then words = f:match("^(.-)%%s") end
            if words and words ~= "" then
                local at = text:find(words, 1, true)
                if at and (who and at > 1 or not who and at == 1) then return name end
            end
        end
    end
    return "other"
end

local function quality(id)
    local ok, q = Probe:Try("GetItemQualityByID", lib("C_Item", "GetItemQualityByID"), id)
    if ok and not secret(q) and type(q) == "number" then return q end
    return nil
end

-- The receiver, by the event's GUID: me, a member (in sight? in range?), or neither.
local function receiver(guid)
    if secret(guid) then return "secret" end
    if type(guid) ~= "string" or guid == "" then return "no GUID" end
    local function is(unit)
        local ok, g = call("UnitGUID", unit)
        return ok and not secret(g) and g == guid
    end
    if is("player") then return "self" end
    for i = 1, 40 do
        local unit = "raid" .. i
        if is(unit) then return "member", val(call("UnitIsVisible", unit)), val(call("UnitInRange", unit)) end
    end
    return "unknown"
end

local kill, killAt, fighting          -- the last kill's encounter and time; a pull since
local function stamp(e)
    e.at, e.kill, e.fighting = time(), kill, fighting
    e.since = killAt and math.floor((GetTime() - killAt) * 10 + 0.5) / 10 or nil
    return e
end

local function line(...)
    local text, guid = ..., (select(12, ...))
    local lock = val(Probe:Try("InChatMessagingLockdown", lib("C_ChatInfo", "InChatMessagingLockdown")))
    if secret(text) or type(text) ~= "string" then
        keep(db().lines, stamp({ text = secret(text) and "secret" or type(text), lockdown = lock }), LINES)
        say("a line: " .. (secret(text) and "secret" or type(text)))
        return
    end
    local id, after = text:match("|Hitem:(%d+)[^|]*|h.-|h|?r?()")
    local what = formatOf(text)
    id = tonumber(id)
    local q = id and quality(id)
    if not id or q and q < RARE then
        local low = db().low
        low[what] = (low[what] or 0) + 1
        return
    end
    local who, visible, range = receiver(guid)
    local e = stamp({ format = what, item = id, quality = q, count = tonumber(text:match("^ ?x(%d+)", after)) or 1,
        who = who, visible = visible, range = range, lockdown = lock })
    keep(db().lines, e, LINES)
    say(string.format("%s, item %d x%d, to %s (visible %s, in range %s), %s s after kill %s", what, id, e.count, who,
        show(visible), show(range), show(e.since), show(kill)))
end

local last                            -- the last window's items: LOOT_READY can come twice
local function window()
    local ok, n = call("GetNumLootItems")
    if not ok or secret(n) or type(n) ~= "number" then return end
    local items, sig = {}, {}
    for i = 1, math.min(n, 40) do
        local okL, link = call("GetLootSlotLink", i)
        local id = okL and not secret(link) and type(link) == "string" and tonumber(link:match("|Hitem:(%d+)")) or nil
        local q = id and quality(id)
        if id and (not q or q >= RARE) then
            local r = { Probe:Try("GetLootSourceInfo", rawget(_G, "GetLootSourceInfo"), i) }
            local from = {}
            for k = 2, #r, 2 do
                local g = r[1] and r[k]
                if secret(g) then from[#from + 1] = "secret"
                elseif type(g) == "string" and not g:find("^Player") then from[#from + 1] = g .. " x" .. val(true, r[k + 1]) end
            end
            items[#items + 1] = { item = id, quality = q, from = from }
            sig[#sig + 1] = id .. "<" .. table.concat(from, ",")
        end
    end
    sig = table.concat(sig, ";")
    if sig == "" or sig == last then return end
    last = sig
    local okM, method = Probe:Try("GetLootMethod", lib("C_PartyInfo", "GetLootMethod"))
    keep(db().windows, stamp({ items = items, method = val(okM, method) }), WINDOWS)
    say(string.format("a loot window: %d items kept of %d", #items, n))
end

local function fight(what, id, success)
    local e = stamp({ what = what, id = val(true, id), success = val(true, success) })
    e.addon = ParsePartout and ParsePartout.API and ParsePartout.API.AddOnVersion and val(pcall(ParsePartout.API.AddOnVersion, "ParsePartout")) or "absent"
    keep(db().fights, e, FIGHTS)
end

local ev = CreateFrame("Frame")
Probe:RegisterEvents(ev, { "CHAT_MSG_LOOT", "LOOT_READY", "ENCOUNTER_START", "ENCOUNTER_END" })
ev:SetScript("OnEvent", function(_, name, ...)
    if not inRaid() then return end
    if name == "CHAT_MSG_LOOT" then
        line(...)
    elseif name == "LOOT_READY" then
        window()
    elseif name == "ENCOUNTER_START" then
        fighting = true
        fight("start", (...))
    else
        local id, _, _, _, success = ...
        fighting = nil
        if not secret(success) and success == 1 then kill, killAt, last = val(true, id), GetTime(), nil end
        fight("end", id, success)
    end
end)

Probe:Command("butin", function()
    local d = db()
    say(string.format("%d lines, %d loot windows, %d pulls and ends", #d.lines, #d.windows, #d.fights))
    for _, e in ipairs(d.lines) do
        say(e.text and "a line: " .. e.text or string.format("%s, item %s x%s, to %s (visible %s, in range %s), %s s after kill %s", e.format, show(e.item),
            show(e.count), e.who, show(e.visible), show(e.range), show(e.since), show(e.kill)))
    end
    for what, n in pairs(d.low) do say(what .. ": " .. n .. " more, not rare") end
end, "who is told what was looted in a raid (#324): what this client recorded")

NS._test = NS._test or {}
NS._test.butin = { db = db, formatOf = formatOf }
