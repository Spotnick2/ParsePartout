-- ArmoryDemo.lua: `/pp demo armurerie [1-5]` (development builds, #134): the
-- Armory sheet on invented people, to look at without the guild's pack. Their
-- items are real (the client's ItemSparse, 1.60.1.71346), so the client draws
-- them; their talents are laid on the installed pack's trees (Talents.lua),
-- whatever the pack holds for the guild. Nothing is saved, sent or read from
-- the roster: the people aren't in it.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Demo = {}
PP.ArmoryDemo = Demo

-- Slots in the pack's order (ArmorySheet.SLOTS): 1 head, 2 neck, 3 shoulder,
-- 4 back, 5 chest, 6 wrist, 7 hands, 8 waist, 9 legs, 10 feet, 11-12 fingers,
-- 13-14 trinkets, 15 main hand, 16 off hand, 17 ranged.
Demo.PEOPLE = {
    -- A full set: a staff (the off-hand held), a wand, enchants, two groups with partial ranks;
    -- the client's longest race name, 95 (High Order Skyborne, Éolide de l'Ordre suprême), so
    -- the header's second line wraps.
    { name = "Ysolde Démo", class = "PRIEST", race = 95, level = 60, talents = { 1, { 21, 30, 0 }, { 0, 11, 40 } },
      gear = { [1] = "21517:0", [2] = "18814:0", [3] = "21354:0", [4] = "22658:0", [5] = "21663:1891",
               [6] = "22655:0", [7] = "22654:2614", [8] = "22761:0", [9] = "21530:0", [10] = "21373:0",
               [11] = "21681:0", [12] = "19147:0", [13] = "21625:0", [14] = "19395:0", [15] = "21275:2504",
               [17] = "279246:0" } },
    -- Dual wield, a gun, a long name, empty slots; one group.
    { name = "Bartholomé de la Haute-Tour-des-Brumes", class = "WARRIOR", level = 60, talents = { 1, { 31, 20, 0 } },
      gear = { [1] = "21669:0", [2] = "21664:0", [5] = "22669:1891", [7] = "22670:0", [9] = "21667:0",
               [10] = "21388:0", [11] = "18821:0", [13] = "21670:0", [15] = "19019:1900", [16] = "21244:1900",
               [17] = "21272:0" } },
    -- A shield and a libram; the talents' totals only.
    { name = "Ombeline Démo", class = "PALADIN", level = 60, totals = "1;x,31,0,20",
      gear = { [3] = "21391:0", [8] = "21388:0", [15] = "21268:0", [16] = "21269:0", [17] = "22402:0" } },
    -- Low level, a few greens, no talent yet.
    { name = "Pip Démo", class = "DRUID", level = 12, totals = "1;0,0,0",
      gear = { [5] = "4243:0", [10] = "2309:0", [15] = "6214:0" } },
    -- Nothing in the Armory.
    { name = "Néant Démo", class = "MAGE", level = 60 },
}

local function gearString(slots)
    if not slots then return nil end
    local parts = {}
    for i = 1, #PP.ArmorySheet.SLOTS do parts[i] = slots[i] or "" end
    return table.concat(parts, ";")
end

-- A group laid on a class's trees: each tree's points spent node by node, in
-- tier then column order, the last one partial when the points run out.
local function groupString(trees, budget)
    local spent, ranks = { 0, 0, 0 }, {}
    for i, tree in ipairs(trees) do
        local nodes = {}
        for id, n in pairs(tree.nodes or {}) do nodes[#nodes + 1] = { id = id, tier = n[1], col = n[2], max = n[3] } end
        table.sort(nodes, function(a, b)
            if a.tier ~= b.tier then return a.tier < b.tier end
            if a.col ~= b.col then return a.col < b.col end
            return a.id < b.id
        end)
        local left = budget[i] or 0
        for _, n in ipairs(nodes) do
            if left <= 0 then break end
            local r = math.min(n.max, left)
            ranks[#ranks + 1] = n.id .. "," .. r
            spent[i], left = spent[i] + r, left - r
        end
    end
    local out = table.concat(spent, ",")
    if #ranks > 0 then out = out .. "," .. table.concat(ranks, ",") end
    return out
end

function Demo.Talents(person, defs)
    if person.totals then return person.totals end
    if not person.talents then return nil end
    local classes = type(defs) == "table" and defs.classes
    local trees = type(classes) == "table" and classes[PP.ArmorySheet.CLASS_IDS[person.class] or -1]
    if type(trees) ~= "table" or #trees ~= 3 then
        local b = person.talents[2]
        return person.talents[1] .. ";x," .. b[1] .. "," .. b[2] .. "," .. b[3]
    end
    local groups = { tostring(person.talents[1]) }
    for i = 2, #person.talents do groups[#groups + 1] = groupString(trees, person.talents[i]) end
    return table.concat(groups, ";")
end

local last = 0
-- Opens the sheet on the n-th person, or the next one.
function Demo.Start(arg)
    local n = tonumber(arg)
    if not (n and Demo.PEOPLE[n]) then n = last % #Demo.PEOPLE + 1 end
    last = n
    local person = Demo.PEOPLE[n]
    PP.Window.Show()
    local now = time()
    local names = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
    local c = { name = person.name, guid = "Demo-" .. n, classToken = person.class, level = person.level,
                class = type(names) == "table" and names[person.class] or nil, race = PP.API.RaceName(person.race),
                rank = "Raider", online = true }
    local entry
    if person.gear or person.talents or person.totals then
        -- The first's two snapshots the same age (said once), the others' apart.
        local ug = now - 14 * 3600
        entry = { g = gearString(person.gear), t = Demo.Talents(person, PP.Armory.Definitions()),
                  ug = ug, ut = n == 1 and ug or now - 2 * 86400 }
    end
    return PP.ArmoryDrawer.ShowCharacter({ kind = "person", person = { main = c, team = "orange" }, section = "orange" },
                                         entry or {})
end
