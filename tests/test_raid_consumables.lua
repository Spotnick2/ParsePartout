-- The player's own consumables at a ready check (#197, docs/RAID-HELPERS.md
-- section 10): the generated lists, and the pure core (Consumables.lua): the
-- lines of a list, the tiles and their states. The client's side is in
-- test_raid_consumables_live.lua.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

WoW.level = 60
local PP = loadAddon()
local C, D = PP.Consumables, PP.ConsumablesData

-- ===================== The generated data =====================
local count = 0
for list, rows in pairs(D.LISTS) do
    count = count + 1
    local seen = {}
    for _, row in ipairs(rows) do
        check(D.NEEDS[row[1]] ~= nil and not seen[row[1]], list .. ": " .. row[1] .. " is a need, once")
        seen[row[1]] = true
    end
    check(seen.food and seen.weapon and seen.healthstone, list .. " has food, a weapon and the Healthstone")
    for _, line in ipairs(C.Lines(list)) do
        check(#line.items > 0, list .. " " .. line.key .. " has items")
        for _, id in ipairs(line.items) do check(D.ITEMS[id] ~= nil, list .. " " .. line.key .. ": " .. id .. " is known") end
    end
    local key = "CONSO_SPEC_" .. (list:gsub("%.", "_"))
    check(PP.L(key) ~= key, list .. " has a name")
end
eq(count, 28, "data: 28 lists")
local trees = 0
for _, list in pairs(D.TREES) do
    trees = trees + 1
    check(D.LISTS[list] ~= nil, "data: a tree's list " .. list)
end
eq(trees, 27, "data: 27 trees")
for key in pairs(D.NEEDS) do check(PP.L("CONSO_NEED_" .. key) ~= "CONSO_NEED_" .. key, "  a name for " .. key) end
check(D.FLASKS[17629], "data: Chromatic Resistance is a flask")
check(not D.FLASKS[17624], "  Petrification isn't")
eq(C.ListOf(134, false) .. " " .. C.ListOf(134, true), "DRUID.feral DRUID.feraltank", "data: feral's two lists")
eq(C.ListOf(38), "ROGUE.combat", "  a rogue's Combat")
eq(C.ListOf(6, true), "MAGE.frost", "  the tank choice is feral's alone")

local function line(list, key)
    for _, l in ipairs(C.Lines(list)) do if l.key == key then return l end end
end
eq(line("MAGE.frost", "spellpower").items[1], 13454, "lines: the guide's item first")
eq(line("MAGE.frost", "spellpower").items[2], 9155, "  then the weaker ones")
check(line("WARRIOR.fury", "agility").on, "lines: agility is ticked by default")
eq(line("WARRIOR.arms", "chili").on, false, "  an extra isn't")

-- ===================== The tiles =====================
local SEC = {}
local FOOD, AI = { [1249520] = true }, { [10157] = true }
local W                       -- the invented state a tile test reads
local function world(t)
    W = { auras = {}, bags = {}, enchant = {}, weapon = {}, level = 60, warlock = false }
    for k, v in pairs(t or {}) do W[k] = v end
    return W
end
local R = {
    isSecret = function(v) return v == SEC end,
    FOOD = FOOD, INTELLECT = AI,
    now = function() return 1000 end,
    level = function() return W.level end,
    aurasSecret = function()
        if W.secretRaise then error("x") end
        return W.secret or false
    end,
    aura = function(i)
        if W.raiseAt == i then error("Auras cannot be accessed") end
        return W.auras[i]
    end,
    enchant = function(slot)
        if W.enchant[slot] == "raise" then error("x") end
        if W.enchant[slot] then return W.enchant[slot] end      -- else nothing at all, as the client
    end,
    weapon = function(slot)
        local w = W.weapon[slot]
        if w then return w[1], w[2], w[3] end
    end,
    count = function(id)
        if W.bags[id] == "raise" then error("x") end
        return W.bags[id] or 0
    end,
    warlock = function() return W.warlock end,
}
local function aura(id, left) return { spellId = id, expirationTime = left and 1000 + left or 0, icon = 42 } end
local only
local function tiles(list, class)
    return C.Tiles(list, class or "MAGE", function(l)
        if only then return l.key == only end
        return l.on
    end, R)
end
-- The first tile of one need, and how many it has.
local function one(list, key, class)
    only = key
    local t = tiles(list, class)
    only = nil
    return t[1] or {}, #t
end
local ELIXIR = 17539        -- the Greater Arcane Elixir's

-- An elixir through every state.
world({ auras = { aura(ELIXIR, 1800) } })
local t = one("MAGE.frost", "spellpower")
eq(tostring(t.state) .. " " .. tostring(t.left) .. " " .. tostring(t.icon), "on 1800 42", "elixir: running, its time and its icon")
world({ auras = { aura(ELIXIR, 600) } })
eq(one("MAGE.frost", "spellpower").state, "on", "  ten minutes left: still fine")
world({ auras = { aura(ELIXIR, 599) } })
eq(one("MAGE.frost", "spellpower").state, "soon", "  just under: runs out soon")
world({ auras = { aura(ELIXIR) } })
t = one("MAGE.frost", "spellpower")
eq(tostring(t.state) .. tostring(t.left), "onnil", "  one that doesn't expire: no time")
world({ bags = { [9155] = 3 } })
t = one("MAGE.frost", "spellpower")
eq(tostring(t.state) .. " " .. tostring(t.item) .. " " .. tostring(t.count), "bags 9155 3", "  a weaker one in the bags counts")
world({ bags = { [9155] = 3, [13454] = 1 } })
eq(one("MAGE.frost", "spellpower").item, 13454, "  the best one held is named")
world()
t = one("MAGE.frost", "spellpower")
eq(tostring(t.state) .. " " .. tostring(t.item), "none 13454", "  nothing: none, the best one named")
world({ auras = { aura(D.ITEMS[9155][2], 900) } })
eq(one("MAGE.frost", "spellpower").state, "on", "  a weaker elixir running counts")
world({ auras = { aura(ELIXIR, 60), aura(D.ITEMS[9155][2], 900) } })
eq(one("MAGE.frost", "spellpower").left, 900, "  two of them: the one that lasts longest")
world({ auras = { aura(ELIXIR, 60), aura(D.ITEMS[9155][2]) } })
eq(one("MAGE.frost", "spellpower").left, nil, "  one that never ends is the longest")

-- Unknown beats missing.
for what, w in pairs({
    ["the client says auras are secret"] = { secret = true },
    ["a secret answer"] = { secret = SEC },
    ["the question raises"] = { secretRaise = true },
    ["a raise halfway"] = { auras = { aura(1, 9), aura(ELIXIR, 9) }, raiseAt = 2 },
    ["a secret aura"] = { auras = { SEC } },
    ["a secret id"] = { auras = { { spellId = SEC, expirationTime = 0 } } },
    ["a secret expiry"] = { auras = { { spellId = ELIXIR, expirationTime = SEC } } },
}) do
    world(w)
    eq(one("MAGE.frost", "spellpower").state, "unknown", "unknown: " .. what .. ", with an empty bag")
end
local many = {}
for i = 1, 300 do many[i] = aura(i, 100) end
world({ auras = many })
eq(one("MAGE.frost", "spellpower").state, "unknown", "  a walk that never reaches its end")
world({ bags = { [13454] = "raise" } })
eq(one("MAGE.frost", "spellpower").state, "unknown", "  absent and a count that can't be read")
world({ bags = { [13454] = "raise", [9155] = 2 } })
eq(one("MAGE.frost", "spellpower").state, "bags", "  a count read beside it says yes")
world({ bags = { [13454] = SEC } })
eq(one("MAGE.frost", "spellpower").state, "unknown", "  a secret count")

-- Levels.
world({ level = 40, bags = { [13454] = 5 } })
t = one("MAGE.frost", "spellpower")
eq(tostring(t.state) .. " " .. tostring(t.item), "none 9155", "level 40: the level 47 elixir doesn't count, the level 37 one is named")
world({ level = 40 })
eq(select(2, one("MAGE.frost", "flask")), 0, "  no flask at that level: no tile")
world({ level = 40, auras = { aura(17628, 900) } })
eq(one("MAGE.frost", "flask").state, "on", "  unless one is running")

-- Flask and food by any aura of the kind.
world({ auras = { aura(17629, 900) } })
eq(one("MAGE.frost", "flask").state, "on", "flask: any flask counts, Chromatic Resistance")
world({ auras = { aura(17624, 900) } })
eq(one("MAGE.frost", "flask").state, "none", "  not Petrification")
world({ auras = { aura(1249520, 900) } })
eq(one("MAGE.frost", "food").state, "on", "food: any combat food's buff")
world({ auras = { aura(1249521, 900) } })
eq(one("MAGE.frost", "food").state, "none", "  another buff isn't")

-- A buff that covers a need.
world({ auras = { aura(10157, 900) } })
eq(select(2, one("DRUID.balance", "intellect")), 0, "covered: Arcane Intellect on the player, no intellect tile")
eq(one("DRUID.balance", "crit").state, "none", "  the crit tile stays, the Owl's own")
world({ auras = { aura(27681, 900) } })
eq(select(2, one("PRIEST.holy", "spirit")), 0, "  Prayer of Spirit, no spirit tile")
eq(one("DRUID.balance", "intellect").state, "none", "  spirit's buff leaves intellect alone")
world()
eq(one("PRIEST.holy", "spirit").state, "none", "  without the buff: a tile")
world({ secret = true })
eq(one("DRUID.balance", "intellect").state, "unknown", "  auras unreadable: unknown, not covered")

-- The Healthstone and what is only counted.
local STONE = line("MAGE.frost", "healthstone").items[1]
world({ bags = { [STONE] = 1 } })
eq(select(2, one("MAGE.frost", "healthstone")), 0, "Healthstone: no warlock, no tile")
W.warlock = true
t = one("MAGE.frost", "healthstone")
eq(tostring(t.state) .. tostring(t.count), "have1", "  a warlock: held")
W.bags = {}
eq(one("MAGE.frost", "healthstone").state, "none", "  none held")
W.bags = { [STONE] = "raise" }
eq(one("MAGE.frost", "healthstone").state, "unknown", "  a count that can't be read")
W.warlock = SEC
eq(select(2, one("MAGE.frost", "healthstone")), 0, "  a warlock that can't be read: no tile")

-- The hands.
local SWORD, MACE, STAFF, DAGGER = { 5, 2, 7 }, { 5, 2, 4 }, { 5, 2, 10 }, { 5, 2, 15 }
local function hands(list, class, main, off, enchant, bags)
    world({ weapon = { [16] = main, [17] = off }, bags = bags, enchant = enchant })
    only = "weapon"
    local out = {}
    for _, x in ipairs(tiles(list, class)) do out[#out + 1] = x.slot .. x.state end
    only = nil
    return table.concat(out, " ")
end
local ON = { enchantID = 7, remainingTimeMs = 1800000, hasExpirationTime = true }
eq(hands("WARRIOR.fury", "WARRIOR", SWORD, MACE, {}, { [12404] = 5 }), "16bags 17none",
    "hands: a sharp stone fits the sword, not the mace")
eq(hands("WARRIOR.fury", "WARRIOR", SWORD, { 5, 4, 6 }), "16none", "  a shield has no tile")
local FIST, BIG = { 5, 2, 13 }, { 5, 2, 8 }
eq(hands("WARRIOR.fury", "WARRIOR", FIST, nil, {}, { [12643] = 5 }), "16bags", "  a weightstone fits a fist weapon (Codex on #259)")
eq(hands("WARRIOR.fury", "WARRIOR", FIST, nil, {}, { [12404] = 5 }), "16none", "  a sharp stone doesn't")
eq(hands("WARRIOR.fury", "WARRIOR", FIST, nil, {}, { [18262] = 5 }), "16bags", "  the Elemental one does")
eq(hands("MAGE.frost", "MAGE", SWORD, nil, {}, { [277489] = 1 }), "16bags", "  the sword scroll on a one-handed sword")
eq(hands("MAGE.frost", "MAGE", BIG, nil, {}, { [277489] = 1 }), "16none", "    not on a two-handed one")
eq(hands("WARRIOR.fury", "WARRIOR"), "", "  nor an empty hand")
eq(hands("WARRIOR.fury", "WARRIOR", { 5, 2, 20 }), "", "  nor a fishing pole")
eq(hands("MAGE.frost", "MAGE", { 5, 2, 20 }), "", "  not even for an oil, which fits any weapon")
eq(hands("MAGE.frost", "MAGE", DAGGER, { 5, 2, 7 }), "16none", "  no off hand for a mage")
world({ level = 19, weapon = { [16] = DAGGER } })
eq(select(2, one("ROGUE.combat", "weapon", "ROGUE")), 0, "  a level 19 rogue has no poison yet: no tile")
eq(hands("MAGE.frost", "MAGE", STAFF), "16none", "  a staff has its tile")
eq(hands("SHAMAN.enhancement", "SHAMAN", MACE, MACE, { [16] = ON }), "16on 17none", "  an enhancement shaman has two, any enchant counts")
eq(hands("SHAMAN.elemental", "SHAMAN", MACE, MACE), "16none", "  another shaman one")
eq(hands("ROGUE.combat", "ROGUE", SWORD, SWORD,
    { [16] = ON, [17] = { enchantID = 3, remainingTimeMs = 60000, hasExpirationTime = true } }), "16on 17soon", "  a poison about to end")
eq(hands("ROGUE.combat", "ROGUE", SWORD, nil, { [16] = { enchantID = 7, remainingTimeMs = 0, hasExpirationTime = false } }),
    "16on", "  one that doesn't expire")
eq(hands("ROGUE.combat", "ROGUE", SWORD, nil, { [16] = "raise" }), "16unknown", "  an enchant that can't be read")
eq(hands("ROGUE.combat", "ROGUE", SWORD, nil, { [16] = { enchantID = SEC } }), "16unknown", "  a secret one")
eq(hands("ROGUE.combat", "ROGUE", { SEC }), "16unknown", "  a weapon that can't be read")

-- No spec: any food and the Healthstone, by level.
world({ warlock = true, bags = { [13933] = 2 } })
local none = tiles(nil)
eq(#none, 1, "no spec: one tile")
eq(none[1].key .. none[1].state, "foodbags", "  food in the bags")
eq(one(nil, "healthstone").state, "none", "  the Healthstone when ticked")
for list in pairs(D.LISTS) do
    local on, late = true, false
    for _, l in ipairs(C.Lines(list)) do
        if l.key == "healthstone" then on = l.on end
        if not l.on then late = true elseif late then late = "mixed" break end
    end
    check(not on and late == true, list .. ": the Healthstone not ticked by default, the extras last")
end
world({ level = 10, bags = { [13933] = 2 } })
eq(tiles(nil)[1].state, "none", "  a food too high in level doesn't count")

-- What goes on a weapon, for its short name.
for item, want in pairs({ [20750] = "oil", [20747] = "oil", [3829] = "oil", [12404] = "stone", [12643] = "stone", [18262] = "stone",
    [8928] = "poison", [8985] = "poison", [277500] = "scroll", [277501] = "scroll", [277502] = "scroll" }) do
    eq(ParsePartout.Consumables.Coating(item), want, "coating: " .. item)
end
eq(ParsePartout.Consumables.Coating(nil), nil, "  no item: none")

done("test_raid_consumables")
