-- ArmoryTalentTree.lua (#134, PR E): the talent tree renderer, loaded alone
-- (no Parse Partout file before it): the grid, the edges' pieces (lit or
-- dark, down, up, across), the colours, the layout over the canvas, and a
-- drawn view on an invented tree.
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
-- A canvas whose grid comes out round: 32 px icons, 80 across, 48 down.
local g = Tree.Layout(292, 340)
eq(g.size, 32, "the icons as large as the cells allow")
eq(g.stepX, 80, "  the four columns spread across the width")
eq(g.stepY, 48, "  the seven tiers down the height")
local x, y = Tree.Position(g, 1, 1)
eq(x, 10, "the first talent: the margin in")
eq(y, 10, "  and down")
x, y = Tree.Position(g, 7, 4)
eq(x + g.size, 292 - 10, "the last column: at the margin on the right")
eq(y + g.size, 340 - 10, "  the last tier: at the bottom's")
eq(Tree.Layout(2000, 2000).size, Tree.MAX_SIZE, "room to spare: never above MAX_SIZE")
eq(Tree.Layout(100, 100).size, Tree.MIN_SIZE, "  cramped: never under MIN_SIZE")
local d = Tree.Layout(nil, 0)
check(d.w == Tree.WIDTH and d.h == Tree.HEIGHT, "no size yet: Classic's canvas")

local function node(tier, col) return { tier = tier, col = col } end
local down = Tree.EdgePieces(g, node(1, 2), node(3, 2), true)
eq(#down, 2, "down a column: a branch and an arrow")
eq(down[1].sheet, "UI-TalentBranches", "  the branch")
eq(down[1].x, 10 + 80, "  in the column")
eq(down[1].y, 10 + 32, "  from the source's bottom")
eq(down[1].h, (10 + 2 * 48) - (10 + 32), "  to the target's top")
eq(down[1].w, 32, "  a talent wide")
eq(table.concat(down[1].coords, ","), "0,0.125,0,0.5", "  the down branch, lit: the sheet's top half")
eq(down[2].sheet, "UI-TalentArrows", "  the arrow")
eq(down[2].y, 10 + 2 * 48 - 16 + 2, "  over the target's top")
eq(table.concat(Tree.EdgePieces(g, node(1, 2), node(3, 2), false)[1].coords, ","), "0,0.125,0.5,1",
   "  dark: the bottom half")
local big = Tree.Layout(2000, 2000)
local _, by = Tree.Position(big, 3, 2)
eq(Tree.EdgePieces(big, node(1, 2), node(3, 2), true)[2].y, by - 20 + 2.5, "  the arrow grows with the icons")

local up = Tree.EdgePieces(g, node(3, 1), node(2, 1), true)
eq(#up, 1, "up a column: the branch alone")
eq(up[1].y, 10 + 48 + 32, "  between them")
eq(up[1].h, (10 + 2 * 48) - (10 + 48 + 32), "  the gap")

local right = Tree.EdgePieces(g, node(2, 1), node(2, 2), true)
eq(#right, 2, "across: a branch and an arrow")
eq(right[1].x, 10 + 32, "  from the left talent's side")
eq(right[1].w, 80 - 32, "  to the right one's")
eq(table.concat(right[1].coords, ","), "0.2578125,0.3828125,0,0.5", "  the right branch")
eq(table.concat(right[2].coords, ","), "1,0.5,0,0.5", "  an arrow pointing right")
eq(right[2].x, 10 + 80 - 16 + 2, "  over the target's left side")
local left = Tree.EdgePieces(g, node(2, 3), node(2, 2), false)
eq(table.concat(left[2].coords, ","), "0.5,1,0.5,1", "leftwards: the left arrow, dark")
eq(left[2].x, 10 + 80 + 16 - 2, "  over the target's right side")
eq(#Tree.EdgePieces(g, node(1, 1), node(2, 2), true), 0, "a diagonal draws nothing")
eq(#Tree.EdgePieces(g, node(1, 1), node(1, 1), true), 0, "  nor a talent to itself")

eq(Tree.Color("full"), Tree.FULL, "full: gold")
eq(Tree.Color("partial"), Tree.PARTIAL, "partial: green")
eq(Tree.Color("none"), Tree.NONE, "none: grey")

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
eq(v.frame._points[1] and v.frame._points[1][2], parent, "the view fills its parent")
v:Fit(292, 340)
local tipped
v:Draw(TREE, { tooltip = function(owner, n) tipped = { owner, n } end })
check(v:IsShown(), "drawn")
local a, b, c = v:Button(1000), v:Button(1001), v:Button(1002)
check(a and b and c, "a button per talent")
eq(a._points[1][4], 10 + 80, "  in its column")
eq(a._points[1][5], -10, "  and tier")
eq(a:GetWidth(), 32, "  the grid's size")
eq(a.icon._file, 135001, "  its spell's icon")
eq(c.icon._file, 134400, "  a spell without one: the question mark")
check(c.icon._desaturated and not a.icon._desaturated, "unlearned: greyed")
eq(a.rank:GetText(), "3/3", "the rank out of its max")
eq(c.rank:GetText(), "0/5", "  an unlearned one's too")
local r, g = a.rank:GetTextColor()
check(r == 1 and g == 0.82, "  full: gold")
r, g = b.rank:GetTextColor()
check(r == 0.1 and g == 1, "  partial: green")
eq(v.quarters[1]._file, "Interface\\TalentFrame\\PriestDiscipline-TopLeft", "the tree's background")
eq(v.quarters[4]._file, "Interface\\TalentFrame\\PriestDiscipline-BottomRight", "  in four quarters")
eq(v.quarters[4]._points[1][4], 256 * 292 / Tree.PAINTED_W, "  its painted part stretched across the canvas")
eq(v.quarters[4]._points[1][5], -256 * 340 / Tree.PAINTED_H, "  and down it, behind the last tier")
eq(v.quarters[4]:GetWidth(), 64 * 292 / Tree.PAINTED_W, "  each quarter its share")
check(Tree.PAINTED_W == 296 and Tree.PAINTED_H == 332, "  Classic's window on it, 296 by 332")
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
v:Draw(TREE)
v.frame._scripts.OnSizeChanged(v.frame, 2000, 2000)
a = v:Button(1000)
eq(a:GetWidth(), Tree.MAX_SIZE, "its parent resized: laid out again, the icons larger")
x = Tree.Position(Tree.Layout(2000, 2000), 1, 2)
eq(a._points[1][4], x, "  and spread over it")
eq(v.pieces.lines[1]:GetHeight(), Tree.EdgePieces(Tree.Layout(2000, 2000), TREE.nodes[2], TREE.nodes[3], true)[1].h,
   "  the branches too")
v:Hide()
check(not v:IsShown(), "hidden")

done("test_armory_tree")
