-- ArmorySheet.lua (#134, docs/ARMORY.md section 7): the sheet's core, loaded
-- pure (every global forbidden), on an invented pack entry and invented trees
-- (their ids made up, their shapes Talents.lua's).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PP = loadPure("ArmorySheet.lua")
local S = PP.ArmorySheet

--------------------------------------------------------------------------------
-- The equipment
--------------------------------------------------------------------------------

local function gearString(slots)
    local parts = {}
    for i = 1, 17 do parts[i] = slots[i] or "" end
    return table.concat(parts, ";")
end
local G = gearString({ [1] = "11001:254", [7] = "11003:0:13093", [15] = "11004:803:1:2", [16] = nil })

local slots = S.DecodeGear(G)
eq(#slots, 17, "17 slots")
eq(slots[1].item, 11001, "the head's item")
eq(slots[1].enchant, 254, "  its enchant")
eq(#slots[1].bonus, 0, "  no bonus")
eq(slots[2], false, "an empty slot is false")
eq(slots[7].bonus[1], 13093, "a suffix is a bonus")
eq(slots[15].bonus[2], 2, "two bonuses kept in order")
for _, bad in ipairs({ "", "1:2", gearString({}) .. ";", G:gsub("11001:254", "11001"), G:gsub("11001:254", "x:254"),
                       G:gsub("11001:254", "11001::254"),
                       G:gsub("11001:254", "0x10:254"), G:gsub("11001:254", "1e3:254"), 42 }) do
    eq(S.DecodeGear(bad), nil, "malformed gear: " .. tostring(bad):sub(1, 30))
end
check(S.DecodeGear(gearString({})) ~= nil, "all slots empty is a snapshot")

-- The link string: the layout the probe verified (fiche, F4).
eq(S.ItemString({ item = 14094, enchant = 0, bonus = { 12745 } }), "item:14094::::::::::::1:12745", "a suffix")
eq(S.ItemString({ item = 10787, enchant = 254, bonus = { 13093, 13094 } }), "item:10787:254:::::::::::2:13093:13094",
   "an enchant and two bonuses")
eq(S.ItemString({ item = 5, enchant = 0, bonus = {} }), "item:5", "neither: the bare id")
eq(S.ItemString({ item = 5, enchant = 7, bonus = {} }), "item:5:7", "an enchant only")

local rows = S.Gear(G)
eq(#rows, 17, "a row per slot")
eq(rows[1].slot, "HEAD", "in the pack's order")
eq(rows[1].section, "armor", "  with its section")
eq(rows[4].invSlot, 15, "the back's inventory slot")
eq(rows[2].item, nil, "an empty row has no item")
eq(rows[2].link, nil, "  nor a link")
eq(rows[15].link, "item:11004:803:::::::::::2:1:2", "a row's link")
eq(rows[16].section, "weapons", "the off-hand is a weapon")
eq(S.Gear(nil), nil, "no snapshot: no rows")
local sections = {}
for _, r in ipairs(rows) do sections[r.section] = (sections[r.section] or 0) + 1 end
eq(sections.armor, 9, "9 armour slots")
eq(sections.accessories, 5, "5 accessories")
eq(sections.weapons, 3, "3 weapons")

--------------------------------------------------------------------------------
-- The talents
--------------------------------------------------------------------------------

local d = S.DecodeTalents("1;5,0,1,1000,3,1001,2,1020,1;0,4,0,1010,4")
eq(d.active, 1, "the active group")
eq(d[1].spent[1], 5, "the first tree's points")
eq(d[1].ranks[1001], 2, "a node's rank")
eq(d[2].ranks[1010], 4, "the second group")
local x = S.DecodeTalents("2;0,0,0;x,9,0,0")
eq(x[2].ranks, nil, "a totals-only group has no ranks")
eq(x[2].spent[1], 9, "  but its totals")
eq(x[1].ranks and next(x[1].ranks), nil, "0 points: placed, nothing learned")
for _, bad in ipairs({ "0;0,0,0", "3;0,0,0", "2;0,0,0", "1", "1;0,0", "1;0,0,0,5", "1;x,0,0,0,1,1",
                       "1;0,,0", "1;0,0,0;0,0,0;0,0,0", "1;a,0,0", 7 }) do
    eq(S.DecodeTalents(bad), nil, "malformed talents: " .. tostring(bad))
end

-- Invented trees for a priest: three trees, tiers and columns, edges.
local DEFS = { rev = 1, build = "test", classes = { [5] = {
    { group = 1, skill = 613, icon = 1, bg = "PriestDiscipline", name = "Discipline", nameFr = "Discipline",
      nodes = { [1000] = { 1, 2, 3, 6000, 7000 }, [1001] = { 2, 2, 2, 6001, 7001 }, [1002] = { 1, 1, 5, 6002, 7002 },
                [1003] = { 2, 1, 1, 6003, 7003 } },
      edges = { { 1000, 1001, 2 } } },
    { group = 2, skill = 56, icon = 2, bg = "PriestHoly", name = "Holy", nameFr = "Sacré",
      nodes = { [1010] = { 1, 1, 5, 6010, 7010 } }, edges = {} },
    { group = 3, skill = 78, icon = 3, bg = "PriestShadow", name = "Shadow Magic", nameFr = "Magie de l'ombre",
      nodes = { [1020] = { 1, 1, 1, 6020, 7020 }, [1021] = { 2, 1, 1, 6021, 7021 } },
      edges = { { 1020, 1021, 0 } } },
} } }

local T = S.Talents("1;5,0,1,1000,3,1001,2,1020,1;0,4,0,1010,4", DEFS, "PRIEST", true)
eq(T.active, 1, "the active group")
local g1 = T.groups[1]
eq(g1.placed, true, "placed node by node")
eq(g1.primary, 1, "its primary tree: the largest")
eq(g1.trees[2].name, "Sacré", "the French name")
eq(S.Talents("1;0,0,0", DEFS, "PRIEST", false).groups[1].trees[3].name, "Shadow Magic", "the English name")
local disc = g1.trees[1]
eq(disc.spent, 5, "a tree's points")
eq(disc.bg, "PriestDiscipline", "  its background")
eq(disc.nodes[1].id, 1002, "nodes in tier then column order")
eq(disc.nodes[2].id, 1000, "  (tier 1, column 2)")
eq(disc.nodes[3].id, 1003, "  (tier 2, column 1)")
eq(disc.nodes[4].id, 1001, "  (tier 2, column 2)")
eq(disc.nodes[2].state, "full", "3 of 3: full")
eq(disc.nodes[4].state, "full", "2 of 2: full")
eq(disc.nodes[1].state, "none", "unlearned")
eq(disc.nodes[1].rank, 0, "  rank 0")
eq(disc.nodes[2].spell, 7000, "a node's spell")
eq(disc.nodes[2].entry, 6000, "  and its entry")
eq(disc.edges[1].met, true, "a prerequisite fully learned: met")
eq(#S.Learned(disc), 2, "the summary: the two learned talents")
eq(S.Learned(disc)[1].id, 1000, "  in tier order")
eq(g1.trees[3].edges[1].met, true, "a drawn-only edge is always met")
eq(S.Talents("1;0,0,0", DEFS, "PRIEST").groups[1].trees[3].edges[1].met, true, "  its source unlearned too")

local partial = S.Talents("1;2,0,0,1000,2", DEFS, "PRIEST").groups[1]
eq(partial.trees[1].nodes[2].state, "partial", "2 of 3: partial")
eq(partial.trees[1].edges[1].met, false, "a prerequisite not fully learned: not met")
eq(T.groups[2].primary, 2, "the other group's own primary")
eq(T.groups[2].trees[2].nodes[1].rank, 4, "  and its ranks")

local tot = S.Talents("2;0,0,0;x,9,0,0", DEFS, "PRIEST").groups[2]
eq(tot.placed, false, "totals only")
eq(tot.trees[1].spent, 9, "  its points kept")
eq(tot.trees[1].nodes[1].rank, 0, "  no rank guessed")
eq(tot.trees[1].edges[1].met, false, "  nor an edge")
eq(tot.trees[3].edges[1].met, false, "  not even a drawn-only one")
eq(S.Talents("1;0,0,0", DEFS, "PRIEST").groups[1].primary, nil, "0 points: no primary tree")
eq(S.Talents("1;3,3,0,1002,3,1010,3", DEFS, "PRIEST").groups[1].primary, nil, "a tie: no primary tree")
local stray = S.Talents("1;1,0,0,9999,1", DEFS, "PRIEST").groups[1]
eq(stray.placed, false, "a node the class lacks: totals only, never part of a build")
eq(stray.trees[1].nodes[2].rank, 0, "  nothing placed")
eq(S.Talents("1;5,0,0,1000,9", DEFS, "PRIEST").groups[1].trees[1].nodes[2].rank, 3, "a rank above max is capped")

local none, why = S.Talents(nil, DEFS, "PRIEST")
eq(none, nil, "no talent data")
eq(why, "none", "  said as such")
eq(select(2, S.Talents("1;0,0,0", { rev = 2, classes = {} }, "PRIEST")), "rev", "another revision")
eq(select(2, S.Talents("1;0,0,0", nil, "PRIEST")), "rev", "no trees")
eq(select(2, S.Talents("1;0,0,0", DEFS, "MAGE")), "class", "no trees for the class")
eq(select(2, S.Talents("1;0,0,0", DEFS, nil)), "class", "no class")
eq(select(2, S.Talents("1;0,0,0", { rev = 1, classes = { [5] = { DEFS.classes[5][1] } } }, "PRIEST")), "class",
   "a class without its three trees")

--------------------------------------------------------------------------------
-- A character's sheet
--------------------------------------------------------------------------------

local m = S.Model({ g = G, ug = 100, t = "1;0,0,0", ut = 200, p = {} }, DEFS, "PRIEST", true)
eq(#m.gear, 17, "the sheet's gear")
eq(m.gearDate, 100, "  its own date")
eq(m.talentDate, 200, "the talents' own date")
eq(m.talents.active, 1, "the talents")
eq(m.why, nil, "  nothing missing")
local bare = S.Model({ p = {} }, DEFS, "PRIEST")
eq(bare.gear, nil, "a character without a snapshot: no gear")
eq(bare.talents, nil, "  nor talents")
eq(bare.why, "none", "  said as such")
eq(S.Model(nil, DEFS, "PRIEST"), nil, "no entry: no sheet")

done("test_armory_sheet")
