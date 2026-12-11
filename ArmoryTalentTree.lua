-- ArmoryTalentTree.lua: a talent tree drawn Classic's way (#134, PR E), read
-- only. It knows nothing of Parse Partout: it draws the tree model it is given
-- (ArmorySheet's: nodes with tier, column, max, rank, state, spell; edges with
-- from, to, met), and asks its caller for the tooltip, so another addon can
-- take it as is. The only line naming Parse Partout is the one that registers
-- it.
--
-- The art is the client's own Classic talent art (Interface\TalentFrame,
-- measured rendering on Forever: docs/FOREVER-PROBE.md, F5): the class
-- tree's background in four quarters, the branches and arrows (each sheet's
-- top half lit, its bottom half dark), the rank border. Forever's trees have
-- only straight edges (every class at 1.60.1.71346): down a column (one
-- hunter edge goes up) or across to the next column.

local Tree = {}
ParsePartout = ParsePartout or {}
ParsePartout.ArmoryTalentTree = Tree

Tree.ART = "Interface\\TalentFrame\\"
Tree.SIZE = 32                 -- a talent's icon
Tree.STEP_X, Tree.STEP_Y = 63, 63
Tree.LEFT, Tree.TOP = 35, 20   -- the first talent's corner in the canvas
Tree.TIERS = 7
Tree.WIDTH = 320               -- the background's width; its height follows the tiers
Tree.HEIGHT = Tree.TOP + (Tree.TIERS - 1) * Tree.STEP_Y + Tree.SIZE + 20
Tree.INSET = 2                 -- an arrow's overlap of its talent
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
-- stretched to the canvas's height.
Tree.QUARTERS = { { "-TopLeft", 0, 0, 256, 256 }, { "-TopRight", 256, 0, 64, 256 },
                  { "-BottomLeft", 0, 256, 256, 128 }, { "-BottomRight", 256, 256, 64, 128 } }

-- A talent's top-left corner in the canvas, y downwards.
function Tree.Position(tier, col)
    return Tree.LEFT + (col - 1) * Tree.STEP_X, Tree.TOP + (tier - 1) * Tree.STEP_Y
end

local function piece(sheet, coords, lit, x, y, w, h)
    local top = lit and 0 or 0.5
    return { sheet = sheet, coords = { coords[1], coords[2], top, top + 0.5 }, x = x, y = y, w = w, h = h }
end

-- An edge's pieces: { sheet, coords {l, r, t, b}, x, y, w, h } in canvas
-- coordinates. Down a column: a branch from the source's bottom to the
-- target's top and an arrow into it; up a column, the branch alone (Classic
-- had no upward arrow); across: a branch between them and an arrow into the
-- target's side. Any other shape draws nothing.
function Tree.EdgePieces(a, b, lit)
    local S, I = Tree.SIZE, Tree.INSET
    local ax, ay = Tree.Position(a.tier, a.col)
    local bx, by = Tree.Position(b.tier, b.col)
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

-- The scale that fits the canvas in w by h, never above 1.
function Tree.Scale(w, h)
    if type(w) ~= "number" or type(h) ~= "number" or w <= 0 or h <= 0 then return 1 end
    return math.min(1, w / Tree.WIDTH, h / Tree.HEIGHT)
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

-- A view in `parent`: a canvas, scaled to fit and centred.
function Tree.New(parent)
    local v = setmetatable({ buttons = {}, pieces = { lines = {}, arrows = {} }, quarters = {} }, View)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(Tree.WIDTH, Tree.HEIGHT)
    f:SetPoint("CENTER", parent, "CENTER", 0, 0)
    v.frame = f
    f.black = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    f.black:SetAllPoints(f)
    f.black:SetColorTexture(0, 0, 0, 1)
    local stretch = Tree.HEIGHT / 384
    for i, q in ipairs(Tree.QUARTERS) do
        local t = f:CreateTexture(nil, "BACKGROUND")
        t:SetPoint("TOPLEFT", f, "TOPLEFT", q[2], -q[3] * stretch)
        t:SetSize(q[4], q[5] * stretch)
        v.quarters[i] = t
    end
    -- Branches under the talents, arrows over them (Classic's order).
    f.lines = CreateFrame("Frame", nil, f)
    f.lines:SetAllPoints(f)
    f.talents = CreateFrame("Frame", nil, f)
    f.talents:SetAllPoints(f)
    f.arrows = CreateFrame("Frame", nil, f)
    f.arrows:SetAllPoints(f)
    f.arrows:SetFrameLevel(f.talents:GetFrameLevel() + 5)
    return v
end

function View:Fit(w, h)
    self.frame:SetScale(Tree.Scale(w, h))
end

local function talentButton(v, i)
    local b = v.buttons[i]
    if b then return b end
    local S = Tree.SIZE
    b = CreateFrame("Button", nil, v.frame.talents)
    b:SetSize(S, S)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetPoint("TOPLEFT", b, "TOPLEFT", -2, 2)
    b.border:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -2)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints(b)
    b.rankBorder = b:CreateTexture(nil, "OVERLAY")
    b.rankBorder:SetTexture(Tree.ART .. "TalentFrame-RankBorder")
    b.rankBorder:SetSize(S, S)
    b.rankBorder:SetPoint("CENTER", b, "BOTTOMRIGHT", 0, 0)
    b.rank = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.rank:SetPoint("CENTER", b.rankBorder, "CENTER", 0, 0)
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
    local f = self.frame
    for i, q in ipairs(Tree.QUARTERS) do
        local t = self.quarters[i]
        if tree.bg then
            t:SetTexture(Tree.ART .. tree.bg .. q[1])
            t:Show()
        else
            t:Hide()
        end
    end
    local byId, n = {}, 0
    for _, node in ipairs(tree.nodes) do
        byId[node.id] = node
        n = n + 1
        local b = talentButton(self, n)
        local x, y = Tree.Position(node.tier, node.col)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
        b.node = node
        b.icon:SetTexture((opts.icon and opts.icon(node)) or spellIcon(node.spell) or 134400)
        b.icon:SetDesaturated(node.rank == 0)
        local c = Tree.Color(node.state)
        b.border:SetColorTexture(c[1], c[2], c[3], node.rank > 0 and 1 or 0.6)
        b.rank:SetText(tostring(node.rank))
        b.rank:SetTextColor(c[1], c[2], c[3])
        b:Show()
    end
    for i = n + 1, #self.buttons do
        self.buttons[i].node = nil
        self.buttons[i]:Hide()
    end
    local used = { lines = 0, arrows = 0 }
    for _, e in ipairs(tree.edges) do
        local a, b = byId[e.from], byId[e.to]
        if a and b then
            for _, pc in ipairs(Tree.EdgePieces(a, b, e.met)) do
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
    f:Show()
end

-- The talent button showing node `id`, if drawn.
function View:Button(id)
    for _, b in ipairs(self.buttons) do
        if b:IsShown() and b.node and b.node.id == id then return b end
    end
end

function View:Hide() self.frame:Hide() end
function View:IsShown() return self.frame:IsShown() end
