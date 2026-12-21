-- ConsumablesHead.lua: what the consumables' panel says above its icons, pure
-- (#197, docs/RAID-HELPERS.md 10.9): the spec the list is for, the instance's
-- biomes and whether the equipped gear uses them, the lowest durability, and
-- the empty equipment slots.
--
-- Every client call is injected, each result checked for a secret before any
-- use. What can't be read is unknown (nil or `unread`), never fine or wrong.
-- The player's mana isn't here: the client hides it from addons, in and out of
-- combat (the porting guide).

local _, ns = ...
if not ns.ok then return end

local Head = {}
ns.ConsumablesHead = Head

Head.SLOTS = 19
-- The slots that shouldn't be empty at the level cap: not the shirt (4), the
-- ranged slot (18, a relic for some, nothing for others) nor the tabard (19).
Head.WORN = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17 }
-- What isn't for a fight, by item (Wowhead's tooltips, 2026-12-21), and why. A
-- fishing pole is known by its kind of weapon (class 2, subclass 20). Only what
-- is worn for that alone.
Head.UTILITY = {
    [11122] = "mount",      -- Carrot on a Stick
    [19979] = "swim",       -- Hook of the Master Angler
    [7996] = "fishing",     -- Worn Fishing Hat
    [19972] = "fishing",    -- Lucky Fishing Hat
    [19969] = "fishing",    -- Nat Pagle's Extreme Anglin' Boots
    [259846] = "fishing",   -- Wide-Brimmed Fishing Hat
    [276272] = "fishing",   -- Master Angler's Fishing Hat
    [7349] = "herbalism",   -- Herbalist's Gloves
    [10542] = "mining",     -- Goblin Mining Helmet
}
local WEAPON, POLE = 2, 20
local MAIN, OFF = 16, 17
local TWO_HANDS = "INVTYPE_2HWEAPON"

local function read(r, fn, ...)
    local ok, v = pcall(fn, ...)
    if not ok or r.isSecret(v) then return nil, true end
    return v, false
end

-- The item in each slot: { [slot] = id }, and { [slot] = true } for what
-- couldn't be read.
local function equipped(r)
    local ids, unread = {}, {}
    for slot = 1, Head.SLOTS do
        local id, bad = read(r, r.item, slot)
        if bad then unread[slot] = true
        elseif type(id) == "number" and id > 0 then ids[slot] = id end
    end
    return ids, unread
end

-- The biomes here: { keys (in the order shown), gear = { { slot, id, text, key, here } },
-- active = { [key] = true }, elsewhere = the keys only another wing of this raid
-- has, in order }, nil when the instance can't be read, or false outside one
-- (#262: the data has only the dungeons' and raids' biomes, so the open world's
-- go unnamed, never « none »). A piece's `unknown`: its biome is a wing's, and
-- where the player stands can't be read.
function Head.Biome(r, ids)
    local D = r.BIOMES
    if read(r, r.where) == "none" then return false end
    local map = read(r, r.instance)
    if type(map) ~= "number" then return nil end
    local here = {}
    for _, k in ipairs(D.MAPS[map] or {}) do here[k] = true end
    -- A wing whose place can't be read leaves its biomes unknown, never idle
    -- (Codex on #261): the subzone unread, or that wing's name.
    local wings, unsure = D.WINGS[map], {}
    if wings then
        local sub = read(r, r.subzone)
        for area, keys in pairs(wings) do
            local name = type(sub) == "string" and sub ~= "" and read(r, r.areaName, area)
            if type(sub) ~= "string" or sub ~= "" and (type(name) ~= "string" or name == "") then     -- a blank name is unread (Codex on #261)
                for _, k in ipairs(keys) do unsure[k] = true end
            elseif name == sub then
                for _, k in ipairs(keys) do here[k] = true end
            end
        end
    end
    local out, other = { keys = {}, gear = {}, active = {}, elsewhere = {} }, {}
    for _, keys in pairs(wings or {}) do
        for _, k in ipairs(keys) do other[k] = true end
    end
    for _, k in ipairs(D.ORDER) do
        if here[k] then out.keys[#out.keys + 1] = k elseif other[k] then out.elsewhere[#out.elsewhere + 1] = k end
    end
    for slot = 1, Head.SLOTS do
        local key = ids[slot] and D.ITEMS[ids[slot]]
        if key then
            out.gear[#out.gear + 1] = { slot = slot, id = ids[slot], text = r.itemText(slot, ids[slot]), key = key, here = here[key] == true,
                elsewhere = other[key] == true, unknown = not here[key] and unsure[key] == true }
            if here[key] then out.active[key] = true end
        end
    end
    return out
end

-- The slots with nothing in them, at the level cap only: a lower character has
-- slots nothing drops for yet. The off hand counts with a one-handed weapon.
function Head.Empty(r, ids, unread)
    local level = read(r, r.level)
    if type(level) ~= "number" or level < r.cap() then return {} end
    local out = {}
    for _, slot in ipairs(Head.WORN) do
        if not ids[slot] and not unread[slot] then
            local missing = true
            if slot == OFF then
                local loc = ids[MAIN] and read(r, r.equipLoc, ids[MAIN])
                missing = type(loc) == "string" and loc ~= "" and loc ~= TWO_HANDS
            end
            if missing then out[#out + 1] = slot end
        end
    end
    return out
end

-- Why an item isn't for a fight, or nil.
function Head.Utility(r, slot, id)
    if Head.UTILITY[id] then return Head.UTILITY[id] end
    if slot ~= MAIN then return nil end
    local ok, class, sub = pcall(r.kind, id)
    if ok and not r.isSecret(class) and not r.isSecret(sub) and class == WEAPON and sub == POLE then return "fishing" end
end

-- The warnings, the most serious first, one per reason: { level ("bad",
-- "warn", "note"), why, slots, ids, biome (a key, for a bonus idle here; why is
-- "wing" when another wing of this raid has it) }. ids[i] is slots[i]'s item, nil
-- when it can't be read.
-- r.check(kind): whether the player wants that kind.
function Head.Warnings(r, ids, unread, wear, biome)
    local out, by = {}, {}
    local function add(level, why, slot, id, key)
        local k = why .. (key or "")
        if not by[k] then
            by[k] = { level = level, why = why, slots = {}, ids = {}, biome = key }
            out[#out + 1] = by[k]
        end
        table.insert(by[k].slots, slot)
        by[k].ids[#by[k].slots] = id        -- by its slot's place: a hole for an item that can't be read (Codex on #261)
    end
    if r.check("broken") then
        for _, it in ipairs(wear) do
            if it.fraction == 0 then add("bad", "broken", it.slot, ids[it.slot]) end
        end
    end
    if r.check("empty") then
        for _, slot in ipairs(Head.Empty(r, ids, unread)) do add("bad", "empty", slot) end
    end
    if r.check("utility") then
        for slot = 1, Head.SLOTS do
            local why = ids[slot] and Head.Utility(r, slot, ids[slot])
            if why then add("warn", why, slot, ids[slot]) end
        end
    end
    if biome and r.check("biome") then
        for _, g in ipairs(biome.gear) do
            if not g.here and not g.unknown then add("note", g.elsewhere and "wing" or "biome", g.slot, g.id, g.key) end
        end
    end
    return out
end

-- { spec, biome, wear, warnings }. spec: ConsumablesOwn.Spec()'s; wear:
-- Repair.Worn()'s, with `low` when the lowest item is under the repair
-- warning's threshold.
function Head.Read(r)
    local ids, unread = equipped(r)
    local wear = ns.Repair.Worn(r.durability, r.isSecret)
    wear.low = ns.Repair.Warns(wear[1], ns.Repair.Threshold(r.threshold()))
    local biome = Head.Biome(r, ids)
    return { spec = r.spec(), biome = biome, wear = wear, warnings = Head.Warnings(r, ids, unread, wear, biome) }
end
