-- PartoutProbe's fiche procedure (Tools/PartoutProbe/Fiche.lua, #134): the
-- item-string reader and rebuild, the tree, rank and item comparisons against
-- fakes, and the side tabs' edge. What it measures needs the live client.
-- Runs locally only (ForeverProbe is private; CI skips it).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

WoW.reset({ releaseNames = true })
ParsePartout, ParsePartoutDB = nil, nil
loadAddon()
loadForeverProbe()
local P = loadPartoutProbe()
newChat()
local FI = P.fiche
check(FI ~= nil, "Fiche.lua loads with the probe (its TOC line)")

-- The item string: Forever's layout (AltStable measured it). A suffixed item:
-- id, nothing to linkLevel, the level and spec, then one bonus.
local suffixed = "|cff1eff00|Hitem:14094::::::::10:1482:::1:12745:::|h[Beaded Wraps of the Sorcerer]|h|r"
local it = FI.parseItem(suffixed)
eq(it.id, 14094, "the id is the first field")
eq(it.enchant, 0, "  no enchant")
eq(#it.bonus, 1, "  one bonus, counted at field 13")
eq(it.bonus[1], 12745, "  the suffix's bonus id")
local enchanted = FI.parseItem("item:10787:254:::::::25:1482:::2:13093:13094")
eq(enchanted.enchant, 254, "an enchant is the second field")
eq(#enchanted.bonus, 2, "  two bonuses")
eq(enchanted.bonus[2], 13094, "  in order")
eq(FI.parseItem("item:288919").id, 288919, "a plain item string")
eq(#FI.parseItem("item:288919").bonus, 0, "  has no bonus")
check(FI.parseItem("|Hspell:14524|h[x]|h") == nil, "a spell link isn't an item")
check(FI.parseItem(nil) == nil, "  nor is nil")

-- The rebuild: the id, the enchant at field 2, the bonus count at field 13.
eq(FI.rebuild(14094, 0, { 12745 }), "item:14094::::::::::::1:12745", "a suffixed item, rebuilt")
eq(FI.rebuild(10787, 254, { 13093, 13094 }), "item:10787:254:::::::::::2:13093:13094", "an enchanted one with two bonuses")
eq(FI.rebuild(288919, 0, {}), "item:288919", "a plain item: trailing empties trimmed")
eq(FI.rebuild(288919, 254, nil), "item:288919:254", "  an enchant alone")
for _, s in ipairs({ "item:14094::::::::::::1:12745", "item:10787:254:::::::::::2:13093:13094" }) do
    local back = FI.parseItem(s)
    eq(FI.rebuild(back.id, back.enchant, back.bonus), s, "parse then rebuild gives " .. s .. " back")
end

-- The trees: the tables' expectation, and a fake client that agrees, then one
-- that doesn't.
local n = 0
for _ in pairs(FI.TREES) do n = n + 1 end
eq(n, 9, "nine class trees")
eq(#FI.ORDER, 9, "  all in the class order")
for _, tree in ipairs(FI.ORDER) do
    for _, skill in ipairs(FI.TREES[tree].skills) do
        check(FI.BACKGROUNDS[skill], "tree " .. tree .. "'s SkillLine " .. skill .. " has a background")
    end
end
local function display(tree)
    local t, out = FI.TREES[tree], {}
    for i = 3, 1, -1 do   -- out of order: the probe sorts by orderIndex
        out[#out + 1] = { groupID = t.groups[i], skillLineID = t.skills[i], orderIndex = i - 1, displayName = "T" .. i }
    end
    return out
end
local function nodes(tree)
    local out = {}
    for i = 1, FI.TREES[tree].nodes do out[i] = i end
    return out
end
local ok, lines = FI.checkTrees(display, nodes)
check(ok, "a client that matches the tables passes F1")
eq(#lines, 9, "  one line per tree")
check(lines[1]:find("as the tables", 1, true), "  " .. lines[1])
local swapped = function(tree)
    local d = display(tree)
    if tree == 1111 then d[1].groupID, d[3].groupID = d[3].groupID, d[1].groupID end
    return d
end
check(not FI.checkTrees(swapped, nodes), "two groups swapped in one tree fail F1")
check(not FI.checkTrees(display, function(tree) local t = nodes(tree); t[#t] = nil; return t end),
    "  so does a node fewer")
check(not FI.checkTrees(function() error("gone") end, nodes), "  and a call that raises")
check(not FI.checkTrees(function(tree)
    local d = display(tree)
    if tree == 1114 then for _, g in ipairs(d) do if g.orderIndex == 0 then g.skillLineID = 999 end end end
    return d
end, nodes), "  and a group with another SkillLine")

-- The ranks: only the description counts, never the "Rank n/m" line.
local s = FI.TREES[1117].samples[1]
local function tip(desc)
    return function(_, rank)
        return { lines = { { leftText = s.name }, { leftText = "Rank " .. rank .. "/" .. s.max },
                           { leftText = desc(rank) } } }
    end
end
local differs, _, line = FI.checkRanks(tip(function(r) return "Gives a " .. (r * 2) .. "% chance to enrage you." end), s)
check(differs, "a description that changes with the rank passes: " .. line)
differs, _, line = FI.checkRanks(tip(function() return "Gives a chance to enrage you, the same at every rank." end), s)
check(not differs, "one that doesn't change fails, although the rank line does: " .. line)
check(line:find("THE SAME", 1, true), "  and says so")
differs, _, line = FI.checkRanks(function() return nil end, s)
check(not differs and line:find("NO TEXT", 1, true), "no tooltip fails: " .. line)
eq(FI.description({ "a", "the longest line", "bc" }), "the longest line", "the description is the longest line")
check(not FI.described({ "", "Passive" }), "a tooltip of a blank name and \"Passive\" has no description (the text not loaded)")
check(FI.described({ "", "Passive", "Increases the damage dealt by your Cone of Cold spell by 35%." }), "  one with its sentence has")
eq(FI.lines({ lines = { { leftText = "L", rightText = "R" }, { leftText = "x" } } })[1], "L\tR", "a line with a right text")

-- An item against its rebuild.
local function info(link) return (link:find("14094", 1, true)) and "Beaded Wraps of the Sorcerer" or nil end
local function sameTip() return { "Beaded Wraps of the Sorcerer", "+5 Intellect" } end
local sameName, sameT, detail = FI.compareItem(suffixed, info, sameTip)
check(sameName and sameT, "a rebuild with the same name and tooltip: " .. detail)
local function shortTip(link)
    if link:find("|H", 1, true) then return { "Beaded Wraps of the Sorcerer", "+5 Intellect" } end
    return { "Beaded Wraps of the Sorcerer" }
end
sameName, sameT, detail = FI.compareItem(suffixed, info, shortTip)
check(sameName and not sameT, "a rebuild missing a line fails the tooltip")
check(detail:find("only equipped: +5 Intellect", 1, true), "  and names the line: " .. detail)
sameName = FI.compareItem(suffixed, function(link) return link:find("|H", 1, true) and "A" or "B" end, sameTip)
check(not sameName, "a different name fails")
sameName = FI.compareItem(suffixed, function() return nil end, sameTip)
check(not sameName, "  so does no name at all (an item the client doesn't know)")

-- The side tabs' edge: shown children whose left is at or past the frame's right.
local function region(l, r, shown)
    return { GetLeft = function() return l end, GetRight = function() return r end,
             IsShown = function() return shown end }
end
local frame = region(0, 800, true)
frame.GetChildren = function()
    return region(10, 790, true), region(800, 840, true), region(802, 850, true), region(801, 900, false)
end
local edge, count = FI.tabsEdge(frame)
eq(edge, 850, "the tabs' edge is the rightmost shown tab's right")
eq(count, 2, "  two shown tabs; the hidden one and the inner child don't count")

eq(#newChat(), 0, "nothing in chat")
done("test_probe_fiche")
