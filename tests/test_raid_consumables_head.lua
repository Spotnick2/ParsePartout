-- The consumables panel's header (#197, docs/RAID-HELPERS.md section 10.9):
-- the instance's biomes and the gear that uses them, the durability, the empty
-- slots. Pure: every read is invented here.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local ns = { ok = true }
for _, f in ipairs({ "Repair", "BiomeData", "ConsumablesHead" }) do
    assert(loadfile("Plugins/Raid/" .. f .. ".lua"))("ParsePartout_Raid", ns)
end
local Head, D = ns.ConsumablesHead, ns.BiomeData
local SECRET = {}
local MAPS = { MAPS = { [1] = { "FOREST", "HAUNTED" }, [2] = { "CAVERN" }, [3] = {} }, ORDER = D.ORDER,
    WINGS = { [2] = { [70] = { "SNOWY", "CAVERN" }, [71] = { "SWAMP" } } },
    ITEMS = { [500] = "HAUNTED", [501] = "DESERT", [502] = "DESERT" } }

local W                    -- the invented world
local function world(over)
    W = { map = 1, where = "raid", sub = "", items = {}, loc = "INVTYPE_WEAPON", level = 60, wear = {}, threshold = 50,
        kind = { 2, 7 }, checks = { broken = true, empty = true, utility = true, biome = true } }
    for slot = 1, 17 do if slot ~= 4 then W.items[slot] = 1 end end
    for k, v in pairs(over or {}) do W[k] = v end
end
local function raise(v)
    if v == "raise" then error("refused") end
    return v
end
local R = {
    isSecret = function(v) return v == SECRET end, BIOMES = MAPS,
    spec = function() return { name = "Givre" } end,
    instance = function() return raise(W.map) end,
    where = function() return raise(W.where) end,
    subzone = function() return raise(W.sub) end,
    areaName = function(id) return ({ [70] = "Aile froide", [71] = "Aile humide" })[id] end,
    item = function(slot) return raise(W.items[slot]) end,
    itemText = function(slot, id) return slot .. ":" .. id end,
    equipLoc = function() return raise(W.loc) end,
    kind = function() if W.kind == "raise" then error("no") end return W.kind[1], W.kind[2] end,
    check = function(kind) return W.checks[kind] end,
    durability = function(slot) local d = W.wear[slot]; if d == "raise" then error("no") end; if d then return d[1], d[2] end end,
    threshold = function() return W.threshold end,
    level = function() return raise(W.level) end, cap = function() return 60 end,
}
local function read(over) world(over); return Head.Read(R) end
local function keys(h) return h.biome and table.concat(h.biome.keys, " ") or "nil" end
local function warn(h, why)
    for _, w in ipairs(h.warnings) do if w.why == why then return w end end
end
local function empty(h) local w = warn(h, "empty"); return w and table.concat(w.slots, " ") or "" end
local function all(h)
    local out = {}
    for i, w in ipairs(h.warnings) do out[i] = w.level .. ":" .. w.why .. ":" .. table.concat(w.slots, "+") end
    return table.concat(out, " ")
end

-- ===================== The biomes =====================
eq(keys(read()), "FOREST HAUNTED", "biome: the instance's, in the order shown")
eq(keys(read({ map = 3 })), "", "  an instance with none")
eq(keys(read({ map = 99 })), "", "  an instance the data doesn't know")
eq(keys(read({ map = SECRET })), "nil", "  a secret map: unknown, not none")
eq(keys(read({ map = "raise" })), "nil", "  a read that raises: the same")
eq(keys(read({ map = 2, sub = "Aile froide" })), "SNOWY CAVERN", "  a wing adds its own, never twice")
eq(keys(read({ map = 2, sub = "Aile humide" })), "SWAMP CAVERN", "    the raid's stays")
eq(keys(read({ map = 2, sub = "Ailleurs" })), "CAVERN", "    another subzone adds nothing")
eq(keys(read({ map = 2, sub = SECRET })), "CAVERN", "    nor a secret one")
local function other(o) return table.concat(read(o).biome.elsewhere, " ") end
eq(other({ map = 2 }), "SWAMP SNOWY", "  what only the other wings have, in order")
eq(other({ map = 2, sub = "Aile froide" }), "SWAMP", "    not what this wing has")
eq(other(), "", "    nothing in a raid without wings")
eq(keys(read({ map = 1, sub = "Aile froide" })), "FOREST HAUNTED", "    nor a wing of another raid")
eq(read({ where = "none" }).biome, false, "  outside an instance: no biome named, not « none » (#262)")
eq(keys(read({ where = "party" })), "FOREST HAUNTED", "    a dungeon's: read")
eq(keys(read({ where = SECRET })), "FOREST HAUNTED", "    where it is unread: the map decides, as before")
eq(read({ where = "none", map = SECRET }).biome, false, "    outside, the map unread: still nothing named")

local h = read()
eq(#h.biome.gear .. tostring(next(h.biome.active)), "0nil", "gear: none with a biome bonus")
world()
W.items[13], W.items[14] = 500, 501
h = Head.Read(R)
eq(h.biome.gear[1].text .. " " .. h.biome.gear[1].key .. tostring(h.biome.gear[1].here), "13:500 HAUNTEDtrue", "  a trinket that works here")
eq(h.biome.gear[2].key .. tostring(h.biome.gear[2].here), "DESERTfalse", "  one that doesn't")
eq(tostring(h.biome.active.HAUNTED) .. tostring(h.biome.active.DESERT), "truenil", "  only the first lights its biome")
W.items[13] = SECRET
eq(#Head.Read(R).biome.gear, 1, "  a secret item is skipped")

-- The real data: each raid of the game.
for map, want in pairs({ [309] = "FOREST HAUNTED", [409] = "CAVERN", [249] = "CAVERN", [469] = "CAVERN", [509] = "DESERT",
    [531] = "DESERT", [533] = "HAUNTED", [2981] = "FOREST MOUNTAIN", [3052] = "CAVERN" }) do
    eq(table.concat(D.MAPS[map] or {}, " "), want, "data: raid " .. map)
end

-- ===================== The durability =====================
h = read({ wear = { [5] = { 80, 100 }, [16] = { 45, 100 }, [3] = { 45, 100 }, [7] = { 0, 0 } } })
eq(h.wear[1].slot .. " " .. h.wear[2].slot .. " " .. h.wear[3].slot .. " " .. #h.wear, "3 16 5 3", "wear: the most worn first, a tie by slot")
eq(h.wear.low, true, "  under the threshold")
eq(read({ wear = { [5] = { 50, 100 } } }).wear.low, false, "  exactly at it: fine")
eq(read({ wear = { [5] = { 60, 100 } }, threshold = 75 }).wear.low, true, "  the player's own threshold")
eq(read({ wear = { [5] = { 60, 100 } }, threshold = "x" }).wear.low, false, "  a bad one: the default")
h = read({ wear = { [5] = { 90, 100 }, [6] = { SECRET, 100 }, [7] = "raise" } })
eq(#h.wear .. " " .. h.wear.unread, "1 2", "  what can't be read is counted apart")
h = read()
eq(#h.wear .. h.wear.unread .. tostring(h.wear.low), "00false", "  nothing with a durability: no warning")

-- ===================== The empty slots =====================
eq(empty(read()), "", "empty: everything worn")
world()
W.items[2], W.items[15] = nil, nil
eq(empty(Head.Read(R)), "2 15", "  the neck and the back")
W.items[4], W.items[18], W.items[19] = nil, nil, nil
eq(empty(Head.Read(R)), "2 15", "  never the shirt, the ranged slot or the tabard")
W.items[2] = SECRET
eq(empty(Head.Read(R)), "15", "  one that can't be read isn't empty")
W.level = 59
eq(empty(Head.Read(R)), "", "  not below the level cap")
W.level = SECRET
eq(empty(Head.Read(R)), "", "    nor with a level that can't be read")
world()
W.items[17] = nil
eq(empty(Head.Read(R)), "17", "  the off hand beside a one-handed weapon")
W.loc = "INVTYPE_2HWEAPON"
eq(empty(Head.Read(R)), "", "    not with a two-handed one")
W.loc = nil
eq(empty(Head.Read(R)), "", "    nor with a weapon the client doesn't know yet")
W.items[16] = nil
eq(empty(Head.Read(R)), "16", "  no weapon at all: the main hand alone")

-- ===================== The warnings =====================
eq(all(read()), "", "warnings: none with everything fine")
world({ wear = { [16] = { 0, 100 }, [5] = { 1, 100 }, [7] = { 0, 80 } } })
W.items[2], W.items[14], W.items[13], W.items[11], W.items[10] = nil, 11122, 501, 502, 500
h = Head.Read(R)
eq(all(h), "bad:broken:7+16 bad:empty:2 warn:mount:14 note:biome:11+13",
    "  the most serious first, one per reason; 1 % isn't broken, a bonus that works says nothing")
eq(table.concat(warn(h, "broken").ids, " ") .. "/" .. #warn(h, "empty").ids, "1 1/0", "  with their items, none for an empty slot")
eq(warn(h, "biome").biome, "DESERT", "  and the biome")
for _, kind in ipairs({ { "broken", "broken" }, { "empty", "empty" }, { "utility", "mount" }, { "biome", "biome" } }) do
    W.checks[kind[1]] = false
    h = Head.Read(R)
    check(not warn(h, kind[2]), "  « " .. kind[1] .. " » unticked: gone")
    W.checks[kind[1]] = true
end
MAPS.ITEMS[503] = "SWAMP"
W.map, W.items[12] = 2, 503
h = Head.Read(R)
check(all(h):find("note:biome:10 note:biome:11+13 note:wing:12", 1, true), "  a bonus another wing has is said apart")
W.sub = "Aile humide"
check(not warn(Head.Read(R), "wing"), "    and works there")
W.sub = SECRET
h = Head.Read(R)
check(not warn(h, "wing") and h.biome.gear[3].unknown, "    where the player stands unread: unknown, not idle (Codex on #261)")
check(warn(h, "biome") ~= nil and not h.biome.gear[1].unknown, "      the raid's own biomes still said")
W.sub = "Aile froide"
local was = R.areaName
R.areaName = function(id) if id == 71 then error("no") end return was(id) end
check(not warn(Head.Read(R), "wing"), "    a wing's name unread: unknown too")
R.areaName = function(id) if id == 71 then return "" end return was(id) end
check(not warn(Head.Read(R), "wing"), "    or blank: unknown too (Codex on #261)")
R.areaName = was
W.sub = ""
check(warn(Head.Read(R), "wing") and not Head.Read(R).biome.gear[3].unknown, "    outside every wing, read: idle, said")
W.map = SECRET
check(not warn(Head.Read(R), "biome"), "  a raid that can't be read: no word on the biome")
W.map, W.where = 1, "none"
check(not warn(Head.Read(R), "biome") and not warn(Head.Read(R), "wing"), "  outside an instance: none either (#262)")
W.where = "raid"
world({ wear = { [16] = { 0, 100 }, [7] = { 0, 80 } } })
W.items[7] = SECRET
h = Head.Read(R)
local b = warn(h, "broken")
eq(table.concat(b.slots, " ") .. "/" .. tostring(b.ids[1]) .. " " .. tostring(b.ids[2]), "7 16/nil 1",
    "  a broken item that can't be read: its slot, no other item's id in its place (Codex on #261)")
for id, why in pairs(Head.UTILITY) do
    world()
    W.items[1] = id
    eq(all(Head.Read(R)), "warn:" .. why .. ":1", "  item " .. id .. ": " .. why)
end
eq(all(read({ kind = { 2, 20 } })), "warn:fishing:16", "  a fishing pole, by its kind of weapon, in the main hand only")
eq(all(read({ kind = { 4, 20 } })), "", "    not another class of item")
eq(all(read({ kind = { 2, SECRET } })) .. all(read({ kind = "raise" })), "", "    nor what can't be read")
world({ kind = { 2, 20 } })
W.items[1] = 19972
eq(all(Head.Read(R)), "warn:fishing:1+16", "  the pole and the hat: one card")
eq(read().spec.name, "Givre", "spec: handed over as read")

done("test_raid_consumables_head")
