-- Crafters.lua (#8, docs/CRAFTERS.md sections 4, 5, 7): the guild crafters'
-- core, loaded pure (every global forbidden), on invented recipes and
-- characters; then the real LibForeverRecipes-1.0 through the addon's load.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PP = loadPure("Directory.lua", "Crafters.lua")
local C, Directory = PP.Crafters, PP.Directory

--------------------------------------------------------------------------------
-- The index: one flat list per spell
--------------------------------------------------------------------------------

local chars = {
    [101] = { p = { { 171, 300, 300, { 11, 12 } }, { 186, 250, 300, { 30 } } } },
    [102] = { p = { { 171, 280, 300, { 11 } } } },
    [103] = { p = { { 186, 120, 150, { 31 } } } },
    [104] = { p = "not a list" },
    [105] = { p = { { 171, 200, 225, "not a list" } } },
}
local index, n = C.Index(chars)
eq(n, 5, "every character-recipe pair counted, malformed entries skipped")
eq(#index[11], 4, "a recipe two characters know: a flat list of two pairs")
local seen = {}
for i = 1, #index[11], 2 do seen[index[11][i]] = index[11][i + 1] end
eq(seen[101], 300, "  with each one's skill in that profession")
eq(seen[102], 280, "  (the other)")
eq(index[30][2], 250, "the skill is the recipe's own profession's")
eq(index[99], nil, "a recipe nobody knows has no list")

--------------------------------------------------------------------------------
-- The catalogue: one row per item, one per enchantment
--------------------------------------------------------------------------------

-- Invented recipes, as lib:Recipes() gives them (spell, record).
local RECIPES = {
    { 11, { line = 171, makes = 5001, level = 40, learn = 150 } },  -- an item
    { 12, { line = 186, makes = 5001, level = 40, learn = 125 } },  -- the same item, another profession (Gold Bar's case)
    { 30, { line = 186, makes = 5002, level = 20, learn = 100 } },
    { 31, { line = 186, makes = 5003 } },                       -- no required level
    { 40, { line = 333, enchant = true, learn = 110 } },        -- an enchantment
    { 41, { line = 333 } },                                     -- makes nothing, not an enchantment: not listed
}
local function iter(list)
    local i = 0
    return function() i = i + 1; local e = list[i]; if e then return e[1], e[2] end end
end
local cat = C.Catalogue(iter(RECIPES))
eq(#cat.rows, 4, "three items and one enchantment; a recipe that makes nothing is left out")
local gold = cat.byKey["i5001"]
eq(#gold.spells, 2, "an item two recipes make is one row with both")
check(gold.lines[171] and gold.lines[186], "  of both professions")
eq(gold.level, 40, "  its required level")
eq(gold.learn, 125, "  the lowest skill its recipes are learned at")
local ench = cat.byKey["e40"]
check(ench and ench.enchant == 40 and ench.item == nil, "an enchantment is a row of its own, by its spell")
eq(cat.byKey["e41"], nil, "  and a recipe that makes nothing else isn't one")
eq(cat.byKey["i5003"].level, nil, "an item with no required level has none")

--------------------------------------------------------------------------------
-- Who can make a row
--------------------------------------------------------------------------------

local makers = C.CraftersOf(gold, index)
eq(#makers, 2, "each character once, whichever of the item's recipes it knows")
eq(makers[1].id, 101, "  in Armory-id order")
eq(#makers[1].spells, 2, "  a character knowing both recipes lists both")
eq(makers[1].skill, 300, "  with its best skill among them")
local byRecipe = C.ByRecipe(gold, index)
eq(#byRecipe, 2, "the drawer groups by recipe")
eq(#byRecipe[1].crafters, 2, "  each recipe with who knows it")
eq(#byRecipe[2].crafters, 1, "  (the other)")
eq(#C.CraftersOf(ench, index), 0, "nobody knows the enchantment")
eq(#C.CraftersOf(gold, nil), 0, "no index (no pack): no crafters")

--------------------------------------------------------------------------------
-- People and presence
--------------------------------------------------------------------------------

-- A roster (invented names): Zeph Quarrin's main 101 offline, his alt online;
-- 102 online; 103 unknown presence (a secret flag).
local rows = {
    { name = "Zeph Quarrin", guid = "Player-1-00000065", online = false, offline = true },   -- 101
    { name = "Lorn Vessik", guid = "Player-1-00000066", online = true, offline = false },     -- 102
    { name = "Tamsa Oruel", guid = "Player-1-00000067", online = false, offline = false },    -- 103
    { name = "Zeph Alt", guid = "Player-1-000000C8", online = true, offline = false },        -- an alt, no recipe
}
local byGuid, byId = {}, {}
for _, r in ipairs(rows) do byGuid[r.guid] = r; byId[tonumber(r.guid:match("%x+$"), 16)] = r end
local zephMain = { guid = rows[1].guid, name = rows[1].name }
local zephAlt = { guid = rows[4].guid, name = rows[4].name, linkGuess = true }
local zeph = { main = zephMain, alts = { zephAlt } }
local persons = { [rows[1].guid] = zeph, [rows[4].guid] = zeph }
local d = {
    rowOf = function(id) return byId[id] end,
    personOf = function(guid) return persons[guid] end,
    latest = function(guid) return byGuid[guid] end,
    key = Directory.Key,
}
local all = C.CraftersOf({ spells = { 11, 12, 30, 31 } }, index)
local people, counts = C.People(all, d)
eq(#people, 3, "three people")
eq(people[1].state, "online", "online first")
eq(people[1].chars[1].name, "Lorn Vessik", "  the crafter playing now")
eq(people[2].state, "alt", "then a crafter whose player is on an alt")
eq(people[2].target.name, "Zeph Alt", "  whispered on the character online")
check(people[2].guess, "  a guessed alt link says so")
eq(people[3].state, "unknown", "a secret presence is unknown, neither online nor offline")
eq(counts.online, 2, "online counts a crafter on an alt")
eq(counts.total, 3, "  of three")

-- The roster's newest row wins over the person model's snapshot.
byGuid[rows[4].guid] = { name = "Zeph Alt", guid = rows[4].guid, online = false, offline = true }
people = C.People(all, d)
local zephEntry
for _, e in ipairs(people) do if e.person == zeph then zephEntry = e end end
eq(zephEntry.state, "offline", "the alt logged off in the newest read: offline")
byGuid[rows[4].guid] = rows[4]

-- Two characters of one person who both know it are one crafter.
persons[rows[2].guid] = zeph
zeph.alts[2] = { guid = rows[2].guid, name = rows[2].name }
people, counts = C.People(all, d)
eq(#people, 2, "two crafting characters of one player: one crafter")
eq(people[1].state, "online", "  online on the crafting character")
eq(people[1].target.name, "Lorn Vessik", "  whispered there")
check(not people[1].guess, "  not a guess: the character itself crafts")
persons[rows[2].guid], zeph.alts[2] = nil, nil

-- The crafter's own row may be the model's snapshot: presence is the newest read's.
byGuid[rows[3].guid] = { name = "Tamsa Oruel", guid = rows[3].guid, online = true, offline = false }
people = C.People(C.CraftersOf({ spells = { 31 } }, index), d)
eq(people[1].state, "online", "a crafter offline in the snapshot but online in the newest read: online")
byGuid[rows[3].guid] = rows[3]

-- Online in the snapshot but missing from the newest (incomplete) read: unknown, never whispered.
local snap = { name = "Lorn Vessik", guid = rows[2].guid, online = true, offline = false }
byId[102], byGuid[rows[2].guid] = snap, nil
people, counts = C.People(C.CraftersOf({ spells = { 11 } }, index), d)
local lorn
for _, e in ipairs(people) do if e.chars[1].guid == rows[2].guid then lorn = e end end
eq(lorn.state, "unknown", "online in the snapshot, absent from the newest read: unknown")
eq(lorn.target, nil, "  no whisper target")
eq(counts.online, 1, "  not counted online (only Zeph, on an alt)")
-- Online in both: whispered on the newest row, not the snapshot's.
local fresh = { name = "Lorn Vessik", guid = rows[2].guid, online = true, offline = false }
byGuid[rows[2].guid] = fresh
people = C.People(C.CraftersOf({ spells = { 11 } }, index), d)
for _, e in ipairs(people) do if e.chars[1].guid == rows[2].guid then lorn = e end end
check(lorn.target == fresh, "  the whisper target is the newest read's row")
byId[102], byGuid[rows[2].guid] = rows[2], rows[2]

-- A character not in the roster isn't shown.
local lost = C.People({ { id = 999, skill = 300, spells = { 11 } } }, d)
eq(#lost, 0, "a pack character missing from the roster isn't added")

-- Order: same state by name, whatever the skill (every one of them knows
-- the recipe; the skill has its own column).
byGuid[rows[3].guid] = { name = "Aldo Fenwick", guid = rows[3].guid, online = true, offline = false }
byId[103] = byGuid[rows[3].guid]
people = C.People(C.CraftersOf({ spells = { 11, 30, 31 } }, index), d)
eq(people[1].chars[1].name, "Aldo Fenwick", "two online: by name, the lower skill (120) first")
eq(people[2].chars[1].name, "Lorn Vessik", "  then the higher (280)")

-- Online: sorted by the name shown, the character playing (Codex on #82):
-- Aldo offline and Zeph Quarrin online are one person, shown as Zeph, after Lorn.
local aldoOff = { name = "Aldo Fenwick", guid = rows[3].guid, online = false, offline = true }
local zephOn = { name = "Zeph Quarrin", guid = rows[1].guid, online = true, offline = false }
byGuid[rows[3].guid], byId[103], byGuid[rows[1].guid] = aldoOff, aldoOff, zephOn
local pair = { main = { guid = rows[3].guid, name = "Aldo Fenwick" }, alts = { { guid = rows[1].guid, name = "Zeph Quarrin" } } }
local savedP1, savedP3 = persons[rows[1].guid], persons[rows[3].guid]
persons[rows[1].guid], persons[rows[3].guid] = pair, pair
people = C.People(C.CraftersOf({ spells = { 11, 30, 31 } }, index), d)
eq(people[1].chars[1].name, "Lorn Vessik", "online, by the name shown: Lorn first")
eq(people[2].target.name, "Zeph Quarrin", "  then the person shown as Zeph, though Aldo sorts first among its characters")
persons[rows[1].guid], persons[rows[3].guid] = savedP1, savedP3
byGuid[rows[1].guid], byGuid[rows[3].guid], byId[103] = rows[1], rows[3], rows[3]

-- A proven character of the player's leaves its person (Codex on #82): Zeph
-- Quarrin is mine, Lorn Vessik joined to his person by a guessed note. Lorn
-- stays a guildmate, online, whispered.
persons[rows[2].guid] = zeph
zeph.alts[2] = { guid = rows[2].guid, name = rows[2].name, linkGuess = true }
d.mine = function(guid) return guid == rows[1].guid end
people = C.People(C.CraftersOf({ spells = { 11 } }, index), d)
local mineE, lornE
for _, e in ipairs(people) do
    if e.mine then mineE = e elseif e.chars[1].guid == rows[2].guid then lornE = e end
end
check(mineE and #mineE.chars == 1 and mineE.chars[1].guid == rows[1].guid, "the proven character: an entry of its own, mine")
eq(mineE.person, nil, "  without the person: its presence its own, never through a guessed link")
check(lornE and #lornE.chars == 1 and lornE.state == "online" and lornE.target.guid == rows[2].guid,
    "  the guessed one stays a guild crafter, online, whispered")
d.mine = nil
people = C.People(C.CraftersOf({ spells = { 11 } }, index), d)
eq(#people, 1, "  without the dependency: one person, as before")
persons[rows[2].guid], zeph.alts[2] = nil, nil

-- Mine, offline, the player online on another of their characters: reachable,
-- counted in Available (Codex on #82). Zeph Quarrin alone knows 30.
d.mine = function(guid) return guid == rows[1].guid end
d.self = function() return rows[4].guid end
people, counts = C.People(C.CraftersOf({ spells = { 30 } }, index), d)
check(#people == 1 and people[1].mine and people[1].state == "alt" and people[1].target.guid == rows[4].guid,
    "my offline crafter, me online elsewhere: reachable through the character playing")
eq(counts.online, 1, "  counted in Available")
d.mine = function() return false end
persons[rows[1].guid] = nil   -- no alt of his online to reach him by
people = C.People(C.CraftersOf({ spells = { 30 } }, index), d)
eq(people[1].state, "offline", "  a guildmate's offline crafter: never reached through me")
persons[rows[1].guid] = zeph
d.mine = function(guid) return guid == rows[1].guid end
d.self = nil
people, counts = C.People(C.CraftersOf({ spells = { 30 } }, index), d)
eq(people[1].state, "offline", "  without the dependency: offline, as before")
d.mine = nil

--------------------------------------------------------------------------------
-- The list: search, profession, filters, sort
--------------------------------------------------------------------------------

local NAMES = { i5001 = "Barre d'or", i5002 = "Écharpe tissée", i5003 = nil, e40 = "Enchantement : Agilité" }
local COUNTS = { i5001 = { online = 1, total = 2 }, i5002 = { online = 0, total = 1 }, i5003 = { online = 0, total = 0 },
                 e40 = { online = 3, total = 3 } }
local LINES = { [11] = 171, [12] = 186, [30] = 186, [31] = 186, [40] = 333 }
local CAN = { [12] = true }
local ld = {
    name = function(row) return NAMES[row.key] end,
    fold = Directory.Fold,
    counts = function(row) return COUNTS[row.key] end,
    canMake = function(spell) return CAN[spell] == true end,
    lineOf = function(spell) return LINES[spell] end,
}
local function keys(list) local t = {} for i, r in ipairs(list) do t[i] = r.key end return table.concat(t, ",") end
eq(keys(C.List(cat, {}, ld)), "i5001,i5002,e40,i5003", "by name: accents folded, a name still loading last")
eq(keys(C.List(cat, { text = "echarpe" }, ld)), "i5002", "the search folds accents")
eq(keys(C.List(cat, { text = "zzz" }, ld)), "", "  and a row with no name yet matches no search")
eq(keys(C.List(cat, { line = 171 }, ld)), "i5001", "a profession keeps rows one of whose recipes is of it")
eq(keys(C.List(cat, { reagents = true }, ld)), "i5001", "the bags can make one of its recipes")
eq(keys(C.List(cat, { line = 171, reagents = true }, ld)), "", "  tested with the profession on each recipe (Codex F5)")
eq(keys(C.List(cat, { known = true }, ld)), "i5001,i5002,e40", "known in the guild")
eq(keys(C.List(cat, { online = true }, ld)), "i5001,e40", "a crafter online")
eq(keys(C.List(cat, { by = "level" }, ld)), "i5002,i5001,e40,i5003", "by level, no level last")
eq(keys(C.List(cat, { by = "level", desc = true }, ld)), "i5001,i5002,e40,i5003", "  descending, no level still last")
eq(keys(C.List(cat, { by = "skill" }, ld)), "i5002,e40,i5001,i5003", "by the skill it's learned at, none last")
eq(keys(C.List(cat, { by = "crafters", desc = true }, ld)), "e40,i5001,i5002,i5003", "by crafters, most first")
eq(keys(C.List(cat, { by = "online", desc = true }, ld)), "e40,i5001,i5002,i5003", "by online, ties by name")
eq(keys(C.List(cat, { desc = true }, ld)), "e40,i5002,i5001,i5003", "by name descending, a name still loading still last")
eq(keys(C.List(cat, { by = "nonsense" }, ld)), "i5001,i5002,e40,i5003", "an unknown column sorts by name")
ld.counts = function() return nil end
eq(keys(C.List(cat, { known = true }, ld)), "", "without the pack, the crafter filters keep nothing")

--------------------------------------------------------------------------------
-- The cache: rebuilt when its source changes
--------------------------------------------------------------------------------

local cache = C.NewCache()
eq(cache.index(nil), nil, "no pack (refused, past 30 days, switched off): no index")
local packA = { chars = chars }
local ixA = cache.index(packA)
check(cache.index(packA) == ixA, "the same pack: the same index")
local ixB = cache.index({ chars = { [7] = { p = { { 171, 1, 1, { 11 } } } } } })
check(ixB ~= ixA and #ixB[11] == 2, "another pack table: rebuilt from it")
eq(cache.index(nil), nil, "  and nil again once the pack is refused")
local rev, built = 1, 0
local lib = {
    Revision = function() return rev end,
    Recipes = function() built = built + 1; return iter(RECIPES) end,
}
local c1 = cache.catalogue(lib)
check(cache.catalogue(lib) == c1 and built == 1, "the catalogue is built once per library revision")
rev = 2
check(cache.catalogue(lib) ~= c1 and built == 2, "  and again when the revision changes (borrowed results)")
cache.release()
check(cache.catalogue(lib) ~= nil and built == 3, "release drops it (the kill switch)")

--------------------------------------------------------------------------------
-- The real library, embedded
--------------------------------------------------------------------------------

WoW.reset()
ParsePartout, ParsePartoutDB = nil, nil
loadAddon()
local lib = LibStub("LibForeverRecipes-1.0", true)
check(lib ~= nil, "the addon's load brings LibForeverRecipes-1.0 (its TOC line)")
local real = ParsePartout.Crafters.Catalogue(lib:Recipes())
local items, enchants = 0, 0
for _, row in ipairs(real.rows) do
    if row.item then items = items + 1 else enchants = enchants + 1 end
end
check(items > 1500, "the real catalogue lists the items the recipes make (" .. items .. ")")
check(enchants >= 150, "  and the enchantments (" .. enchants .. ")")
local multi = 0
for _, row in ipairs(real.rows) do if #row.spells > 1 then multi = multi + 1 end end
check(multi > 0, "  some items several recipes make are one row (" .. multi .. ")")

-- CraftersSlots.lua (Tools/crafters_slots.py) places every Enchanting
-- enchantment the library has: a library with a new one goes red here until
-- the table is generated again. Its spells are the library's enchantments,
-- on a slot the tree knows.
local SLOTS = ParsePartout.CraftersSlots.SPELL
local known = {}
for _, s in ipairs({ "weapon2h", "weapon", "shield", "offhand", "neck", "cloak", "chest", "bracers", "gloves",
                     "boots", "ring" }) do known[s] = true end
local unplaced, placed = {}, 0
for spell, r in lib:Recipes() do
    if r.enchant and r.line == 333 then
        if SLOTS[spell] then placed = placed + 1 else unplaced[#unplaced + 1] = spell end
    end
end
eq(table.concat(unplaced, ","), "", "every Enchanting enchantment has its slot (" .. placed .. ")")
local stray = {}
for spell, slot in pairs(SLOTS) do
    local r = lib:Recipe(spell)
    if not (r and r.enchant and known[slot]) then stray[#stray + 1] = spell .. "=" .. tostring(slot) end
end
eq(table.concat(stray, ","), "", "  every slotted spell is one of its enchantments, on a known slot")

-- CraftersNeeds.lua (Tools/crafters_needs.py, #112) names every station and
-- tool the library's recipes need, in both languages: a library with a new
-- one goes red here until the file is generated again. Each of its ids is one
-- the library uses.
local NEEDS = ParsePartout.CraftersNeeds
local usedStations, usedTools, unnamed, withNeeds = {}, {}, {}, 0
local function named(e) return type(e) == "table" and type(e.en) == "string" and e.en ~= ""
                                and type(e.fr) == "string" and e.fr ~= "" end
for spell, r in lib:Recipes() do
    if r.station or r.tools then withNeeds = withNeeds + 1 end
    if r.station then
        usedStations[r.station] = true
        if not named(NEEDS.STATIONS[r.station]) then unnamed[#unnamed + 1] = "station " .. r.station end
    end
    for _, c in ipairs(r.tools or {}) do
        usedTools[c] = true
        if not named(NEEDS.TOOLS[c]) then unnamed[#unnamed + 1] = "tool " .. c end
    end
end
check(withNeeds > 1000, "the library gives stations and tools (r4): " .. withNeeds .. " recipes")
eq(table.concat(unnamed, ","), "", "  each named in English and French")
local strayNeeds = {}
for id in pairs(NEEDS.STATIONS) do if not usedStations[id] then strayNeeds[#strayNeeds + 1] = "station " .. id end end
for id in pairs(NEEDS.TOOLS) do if not usedTools[id] then strayNeeds[#strayNeeds + 1] = "tool " .. id end end
eq(table.concat(strayNeeds, ","), "", "  and every name is one a recipe needs")
eq(NEEDS.STATIONS[1].fr, "Enclume", "  the client's French: the anvil")

done("test_crafters")
