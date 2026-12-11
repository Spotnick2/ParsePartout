-- ArmoryTalentTree.lua (#134, PR E): the talent tree renderer, loaded alone
-- (no Parse Partout file before it): the grid, the edges' pieces (lit or
-- dark, down, up, across), the colours, the fit, and a drawn view on an
-- invented tree.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

ParsePartout = nil
dofile("ArmoryTalentTree.lua")
local Tree = ParsePartout.ArmoryTalentTree
local keys = 0
for _ in pairs(ParsePartout) do keys = keys + 1 end
eq(keys, 1, "loaded alone: it needs nothing of Parse Partout, and adds only itself")

--------------------------------------------------------------------------------
-- The grid and the edges
--------------------------------------------------------------------------------
local x, y = Tree.Position(1, 1)
eq(x, 35, "the first talent: Classic's corner")
eq(y, 20, "  20 down")
x, y = Tree.Position(3, 4)
eq(x, 35 + 3 * 63, "the fourth column")
eq(y, 20 + 2 * 63, "  the third tier")
eq(Tree.HEIGHT, 20 + 6 * 63 + 32 + 20, "the canvas holds seven tiers")

local function node(tier, col) return { tier = tier, col = col } end
local down = Tree.EdgePieces(node(1, 2), node(3, 2), true)
eq(#down, 2, "down a column: a branch and an arrow")
eq(down[1].sheet, "UI-TalentBranches", "  the branch")
eq(down[1].x, 35 + 63, "  in the column")
eq(down[1].y, 20 + 32, "  from the source's bottom")
eq(down[1].h, (20 + 2 * 63) - (20 + 32), "  to the target's top")
eq(down[1].w, 32, "  a talent wide")
eq(table.concat(down[1].coords, ","), "0,0.125,0,0.5", "  the down branch, lit: the sheet's top half")
eq(down[2].sheet, "UI-TalentArrows", "  the arrow")
eq(down[2].y, 20 + 2 * 63 - 16 + 2, "  over the target's top")
eq(table.concat(Tree.EdgePieces(node(1, 2), node(3, 2), false)[1].coords, ","), "0,0.125,0.5,1",
   "  dark: the bottom half")

local up = Tree.EdgePieces(node(3, 1), node(2, 1), true)
eq(#up, 1, "up a column: the branch alone")
eq(up[1].y, 20 + 63 + 32, "  between them")
eq(up[1].h, (20 + 2 * 63) - (20 + 63 + 32), "  the gap")

local right = Tree.EdgePieces(node(2, 1), node(2, 2), true)
eq(#right, 2, "across: a branch and an arrow")
eq(right[1].x, 35 + 32, "  from the left talent's side")
eq(right[1].w, 63 - 32, "  to the right one's")
eq(table.concat(right[1].coords, ","), "0.2578125,0.3828125,0,0.5", "  the right branch")
eq(table.concat(right[2].coords, ","), "1,0.5,0,0.5", "  an arrow pointing right")
eq(right[2].x, 35 + 63 - 16 + 2, "  over the target's left side")
local left = Tree.EdgePieces(node(2, 3), node(2, 2), false)
eq(table.concat(left[2].coords, ","), "0.5,1,0.5,1", "leftwards: the left arrow, dark")
eq(left[2].x, 35 + 63 + 16 - 2, "  over the target's right side")
eq(#Tree.EdgePieces(node(1, 1), node(2, 2), true), 0, "a diagonal draws nothing")
eq(#Tree.EdgePieces(node(1, 1), node(1, 1), true), 0, "  nor a talent to itself")

eq(Tree.Color("full"), Tree.FULL, "full: gold")
eq(Tree.Color("partial"), Tree.PARTIAL, "partial: green")
eq(Tree.Color("none"), Tree.NONE, "none: grey")
eq(Tree.Scale(Tree.WIDTH * 2, Tree.HEIGHT * 2), 1, "room to spare: never enlarged")
eq(Tree.Scale(Tree.WIDTH / 2, Tree.HEIGHT), 0.5, "too narrow: scaled to the width")
eq(Tree.Scale(Tree.WIDTH, Tree.HEIGHT / 4), 0.25, "too short: to the height")
eq(Tree.Scale(0, 100), 1, "no size yet: 1")
eq(Tree.Scale(nil, 100), 1, "  nil: 1")

--------------------------------------------------------------------------------
-- A view
--------------------------------------------------------------------------------
WoW.spells[7000] = { name = "Talent A", icon = 135001 }
WoW.spells[7001] = { name = "Talent B", icon = 135002 }
local TREE = { bg = "PriestDiscipline", nodes = {
    { id = 1002, tier = 1, col = 1, max = 5, rank = 0, spell = 7002, state = "none" },
    { id = 1000, tier = 1, col = 2, max = 3, rank = 3, spell = 7000, state = "full" },
    { id = 1001, tier = 2, col = 2, max = 2, rank = 1, spell = 7001, state = "partial" },
}, edges = { { from = 1000, to = 1001, type = 2, met = true }, { from = 1002, to = 1000, type = 2, met = false } } }

local parent = CreateFrame("Frame")
local v = Tree.New(parent)
local tipped
v:Draw(TREE, { tooltip = function(owner, n) tipped = { owner, n } end })
check(v:IsShown(), "drawn")
local a, b, c = v:Button(1000), v:Button(1001), v:Button(1002)
check(a and b and c, "a button per talent")
eq(a._points[1][4], 35 + 63, "  in its column")
eq(a._points[1][5], -20, "  and tier")
eq(a.icon._file, 135001, "  its spell's icon")
eq(c.icon._file, 134400, "  a spell without one: the question mark")
check(c.icon._desaturated and not a.icon._desaturated, "unlearned: greyed")
eq(a.rank:GetText(), "3", "the rank")
local r, g = a.rank:GetTextColor()
check(r == 1 and g == 0.82, "  full: gold")
r, g = b.rank:GetTextColor()
check(r == 0.1 and g == 1, "  partial: green")
eq(v.quarters[1]._file, "Interface\\TalentFrame\\PriestDiscipline-TopLeft", "the tree's background")
eq(v.quarters[4]._file, "Interface\\TalentFrame\\PriestDiscipline-BottomRight", "  in four quarters")
eq(#v.pieces.lines, 2, "a branch per edge")
eq(#v.pieces.arrows, 2, "  and an arrow each")
eq(v.pieces.lines[1]._texCoord[3], 0, "a met prerequisite: lit")
eq(v.pieces.lines[2]._texCoord[3], 0.5, "  an unmet one: dark")
eq(v.pieces.arrows[1]:GetParent(), v.frame.arrows, "arrows over the talents")
eq(v.pieces.lines[1]:GetParent(), v.frame.lines, "  branches under them")
a._scripts.OnEnter(a)
eq(tipped and tipped[2].id, 1000, "the tooltip is the caller's, on its talent")

v:Draw({ nodes = { TREE.nodes[2] }, edges = {} })
eq(v:Button(1001), nil, "a smaller tree: the extra buttons hidden")
check(not v.pieces.lines[1]:IsShown(), "  the branches too")
check(not v.quarters[1]:IsShown(), "no background named: none")
v:Fit(Tree.WIDTH / 2, Tree.HEIGHT)
eq(v.frame:GetScale(), 0.5, "fitted")
v:Hide()
check(not v:IsShown(), "hidden")

done("test_armory_tree")
