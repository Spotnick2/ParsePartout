-- ArmoryTalentTree.lua: a talent tree drawn Classic's way (#134, PR E), read
-- only. It knows nothing of Parse Partout: it draws the tree model it is given
-- (ArmorySheet's: nodes with tier, column, max, rank, state, spell; edges with
-- from, to, met), and asks its caller for the tooltip, so another addon can
-- take it as is. The only line naming Parse Partout is the one that registers
-- it.
--
-- The art is the client's own Classic talent art (Interface\TalentFrame,
-- measured rendering on Forever: docs/FOREVER-PROBE.md, F5): the class
-- tree's background in four quarters, stretched to the canvas, and the
-- branches and arrows (each sheet's top half lit, its bottom half dark); the
-- grid is spread over the canvas, each rank on a badge. Forever's trees have
-- only straight edges (every class at 1.60.1.71346): down a column (one
-- hunter edge goes up) or across to the next column.

local Tree = {}
ParsePartout = ParsePartout or {}
ParsePartout.ArmoryTalentTree = Tree

Tree.ART = "Interface\\TalentFrame\\"
Tree.COLS, Tree.TIERS = 4, 7   -- Classic's grid
Tree.WIDTH, Tree.HEIGHT = 320, 384  -- Classic's background, the canvas before a size is known
-- Its painted part: Classic showed it through a 296 x 332 window (its
-- TalentFrameScrollFrame), the rest is dark. That part is stretched over the
-- whole canvas, so the art runs behind the last tier (Astra's review).
Tree.PAINTED_W, Tree.PAINTED_H = 296, 332
Tree.MARGIN = 10               -- from the canvas's edges to the outer talents
Tree.MIN_SIZE, Tree.MAX_SIZE = 24, 40  -- a talent's icon
Tree.INSET = 2                 -- an arrow's overlap of its talent, at 32
-- Left and right texture coordinates; the top half of each sheet is lit.
Tree.BRANCH_DOWN = { 0, 0.125 }
Tree.BRANCH_RIGHT = { 0.2578125, 0.3828125 }
Tree.ARROW_DOWN = { 0, 0.5 }   -- the sheet's "top" arrow: it points into a talent from above
Tree.ARROW_RIGHT = { 1, 0.5 }
Tree.ARROW_LEFT = { 0.5, 1 }
Tree.FULL = { 1, 0.82, 0 }     -- every rank: gold
Tree.PARTIAL = { 0.1, 1, 0.1 } -- some: green
Tree.NONE = { 0.5, 0.5, 0.5 }
-- The background's quarters: name, x, y, width, height at Classic's 320x384,
-- stretched to the canvas.
Tree.QUARTERS = { { "-TopLeft", 0, 0, 256, 256 }, { "-TopRight", 256, 0, 64, 256 },
                  { "-BottomLeft", 0, 256, 256, 128 }, { "-BottomRight", 256, 256, 64, 128 } }

-- The grid spread over a w by h canvas: the four columns across its width,
-- the seven tiers down its height, the icons as large as the cells allow
-- (between MIN_SIZE and MAX_SIZE). A missing size is Classic's canvas.
function Tree.Layout(w, h)
    if type(w) ~= "number" or w <= 0 then w = Tree.WIDTH end
    if type(h) ~= "number" or h <= 0 then h = Tree.HEIGHT end
    local M = Tree.MARGIN
    local size = math.floor(math.min((w - 2 * M) / Tree.COLS * 0.6, (h - 2 * M) / Tree.TIERS * 0.72))
    size = math.max(Tree.MIN_SIZE, math.min(Tree.MAX_SIZE, size))
    return { w = w, h = h, size = size, left = M, top = M,
             stepX = (w - 2 * M - size) / (Tree.COLS - 1),
             stepY = (h - 2 * M - size) / (Tree.TIERS - 1) }
end

-- A talent's top-left corner in the canvas, y downwards.
function Tree.Position(g, tier, col)
    return g.left + (col - 1) * g.stepX, g.top + (tier - 1) * g.stepY
end

local function piece(sheet, coords, lit, x, y, w, h)
    local top = lit and 0 or 0.5
    return { sheet = sheet, coords = { coords[1], coords[2], top, top + 0.5 }, x = x, y = y, w = w, h = h }
end

-- An edge's pieces in grid g: { sheet, coords {l, r, t, b}, x, y, w, h } in
-- canvas coordinates. Down a column: a branch from the source's bottom to the
-- target's top and an arrow into it; up a column, the branch alone (Classic
-- had no upward arrow); across: a branch between them and an arrow into the
-- target's side. Any other shape draws nothing.
function Tree.EdgePieces(g, a, b, lit)
    local S = g.size
    local I = Tree.INSET * S / 32
    local ax, ay = Tree.Position(g, a.tier, a.col)
    local bx, by = Tree.Position(g, b.tier, b.col)
    local out = {}
    if a.col == b.col and a.tier ~= b.tier then
        local topY, bottomY = math.min(ay, by) + S, math.max(ay, by)
        out[1] = piece("UI-TalentBranches", Tree.BRANCH_DOWN, lit, ax, topY, S, bottomY - topY)
        if b.tier > a.tier then
            out[2] = piece("UI-TalentArrows", Tree.ARROW_DOWN, lit, bx, by - S / 2 + I, S, S)
        end
    elseif a.tier == b.tier and a.col ~= b.col then
        local leftX, rightX = math.min(ax, bx) + S, math.max(ax, bx)
        out[1] = piece("UI-TalentBranches", Tree.BRANCH_RIGHT, lit, leftX, ay, rightX - leftX, S)
        if b.col > a.col then
            out[2] = piece("UI-TalentArrows", Tree.ARROW_RIGHT, lit, bx - S / 2 + I, by, S, S)
        else
            out[2] = piece("UI-TalentArrows", Tree.ARROW_LEFT, lit, bx + S / 2 - I, by, S, S)
        end
    end
    return out
end

-- The colour of a talent's border and rank.
function Tree.Color(state)
    if state == "full" then return Tree.FULL end
    if state == "partial" then return Tree.PARTIAL end
    return Tree.NONE
end

--------------------------------------------------------------------------------
-- The view
--------------------------------------------------------------------------------

local function spellIcon(spell)
    local cs = rawget(_G, "C_Spell")
    if type(cs) ~= "table" or type(cs.GetSpellTexture) ~= "function" then return nil end
    local ok, icon = pcall(cs.GetSpellTexture, spell)
    if not ok then return nil end
    local isSecret = rawget(_G, "issecretvalue")
    if isSecret and isSecret(icon) then return nil end
    return icon
end

local View = {}
View.__index = View

-- A view filling `parent`: Classic's background stretched to it, the grid
-- spread over it, laid out again whenever its size changes (Codex on #140).
function Tree.New(parent)
    local v = setmetatable({ buttons = {}, pieces = { lines = {}, arrows = {} }, quarters = {} }, View)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    v.frame = f
    f.black = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    f.black:SetAllPoints(f)
    f.black:SetColorTexture(0, 0, 0, 1)
    for i = 1, #Tree.QUARTERS do v.quarters[i] = f:CreateTexture(nil, "BACKGROUND") end
    -- Branches under the talents, arrows over them (Classic's order).
    f.lines = CreateFrame("Frame", nil, f)
    f.lines:SetAllPoints(f)
    f.talents = CreateFrame("Frame", nil, f)
    f.talents:SetAllPoints(f)
    f.arrows = CreateFrame("Frame", nil, f)
    f.arrows:SetAllPoints(f)
    f.arrows:SetFrameLevel(f.talents:GetFrameLevel() + 5)
    f:SetScript("OnSizeChanged", function(_, w, h) v:Fit(w, h) end)
    return v
end

-- The canvas is w by h: the tree drawn is laid out again on it.
function View:Fit(w, h)
    self.grid = Tree.Layout(w, h)
    if self.tree then self:Lay() end
end

local function talentButton(v, i)
    local b = v.buttons[i]
    if b then return b end
    b = CreateFrame("Button", nil, v.frame.talents)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetPoint("TOPLEFT", b, "TOPLEFT", -2, 2)
    b.border:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -2)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints(b)
    -- Its rank out of its max on a dark badge at its corner, as easy to read
    -- as in the summary.
    b.rank = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.rank:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 7, -5)
    b.badge = b:CreateTexture(nil, "OVERLAY", nil, -1)
    b.badge:SetPoint("TOPLEFT", b.rank, "TOPLEFT", -2, 1)
    b.badge:SetPoint("BOTTOMRIGHT", b.rank, "BOTTOMRIGHT", 2, -1)
    b.badge:SetColorTexture(0, 0, 0, 0.85)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b)
    hl:SetColorTexture(1, 1, 1, 0.15)
    b:SetScript("OnEnter", function(self)
        if v.tooltip and self.node then v.tooltip(self, self.node) end
    end)
    b:SetScript("OnLeave", function()
        local tip = rawget(_G, "GameTooltip")
        if tip then tip:Hide() end
    end)
    v.buttons[i] = b
    return b
end

local function pieceTexture(v, kind, i)
    local pool = v.pieces[kind]
    local t = pool[i]
    if not t then
        t = v.frame[kind]:CreateTexture(nil, "ARTWORK")
        pool[i] = t
    end
    return t
end

-- Draws `tree` (ArmorySheet's model). opts: tooltip(button, node), icon(node).
function View:Draw(tree, opts)
    opts = opts or {}
    self.tooltip = opts.tooltip
    self.tree = tree
    for i, q in ipairs(Tree.QUARTERS) do
        local t = self.quarters[i]
        if tree.bg then
            t:SetTexture(Tree.ART .. tree.bg .. q[1])
            t:Show()
        else
            t:Hide()
        end
    end
    local n = 0
    for _, node in ipairs(tree.nodes) do
        n = n + 1
        local b = talentButton(self, n)
        b.node = node
        b.icon:SetTexture((opts.icon and opts.icon(node)) or spellIcon(node.spell) or 134400)
        b.icon:SetDesaturated(node.rank == 0)
        local c = Tree.Color(node.state)
        b.border:SetColorTexture(c[1], c[2], c[3], node.rank > 0 and 1 or 0.6)
        b.rank:SetText(node.rank .. "/" .. node.max)
        b.rank:SetTextColor(c[1], c[2], c[3])
        b:Show()
    end
    for i = n + 1, #self.buttons do
        self.buttons[i].node = nil
        self.buttons[i]:Hide()
    end
    self:Lay()
    self.frame:Show()
end

-- Where everything goes on the canvas: the background's quarters, the
-- talents, the branches and arrows.
function View:Lay()
    local f, tree = self.frame, self.tree
    local g = self.grid or Tree.Layout(f:GetWidth(), f:GetHeight())
    self.grid = g
    local sx, sy = g.w / Tree.PAINTED_W, g.h / Tree.PAINTED_H
    for i, q in ipairs(Tree.QUARTERS) do
        local t = self.quarters[i]
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", f, "TOPLEFT", q[2] * sx, -q[3] * sy)
        t:SetSize(q[4] * sx, q[5] * sy)
    end
    local byId = {}
    for _, b in ipairs(self.buttons) do
        local node = b.node
        if node then
            byId[node.id] = node
            local x, y = Tree.Position(g, node.tier, node.col)
            b:SetSize(g.size, g.size)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
        end
    end
    local used = { lines = 0, arrows = 0 }
    for _, e in ipairs(tree.edges) do
        local a, b = byId[e.from], byId[e.to]
        if a and b then
            for _, pc in ipairs(Tree.EdgePieces(g, a, b, e.met)) do
                local kind = pc.sheet == "UI-TalentArrows" and "arrows" or "lines"
                used[kind] = used[kind] + 1
                local t = pieceTexture(self, kind, used[kind])
                t:SetTexture(Tree.ART .. pc.sheet)
                t:SetTexCoord(pc.coords[1], pc.coords[2], pc.coords[3], pc.coords[4])
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", f, "TOPLEFT", pc.x, -pc.y)
                t:SetSize(pc.w, pc.h)
                t:Show()
            end
        end
    end
    for kind, pool in pairs(self.pieces) do
        for i = used[kind] + 1, #pool do pool[i]:Hide() end
    end
end

-- The talent button showing node `id`, if drawn.
function View:Button(id)
    for _, b in ipairs(self.buttons) do
        if b:IsShown() and b.node and b.node.id == id then return b end
    end
end

function View:Hide() self.frame:Hide() end
function View:IsShown() return self.frame:IsShown() end
