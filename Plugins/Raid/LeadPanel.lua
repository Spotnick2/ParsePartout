-- LeadPanel.lua: the leader's ready check panel, the drawing alone (#205,
-- docs/RAID-HELPERS.md 13.1 and 13.3). LeadLive.lua hands it Lead.Read's answer,
-- LeadDemo.lua an invented raid's.
--
-- A title, the counts, then a row per member: the answer's mark, the name in its
-- class's colour, the subgroup, and in words and icons what holds them up. The
-- dress is the consumables panel's. It's dragged, its place saved (raidLeadPos).
-- It sends nothing and starts no check.

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local L = function(...) return PP.L(...) end
local Row, Lead = ns.ConsumablesRow, ns.Lead
local paint, COLORS = Row.Paint, Row.COLORS

local Panel = {}
ns.LeadPanel = Panel

Panel.PAD = 12
Panel.TOP = 56         -- the title, the counts and the gold line
Panel.LINE = 20        -- a member's row
Panel.ROWS = 10        -- a column's
Panel.NAME = 150       -- a name's width, at most
Panel.GAP = 18         -- between two columns
Panel.FOOT = 30        -- the button under the rows
Panel.LEAST = 300      -- the panel's width, at least

local DECLINE, PENDING, READY = "UI-LFG-DeclineMark", "UI-LFG-PendingMark", "UI-LFG-ReadyMark"
local LOOK = {
    ready = { mark = READY, color = COLORS.GREEN },
    notready = { mark = DECLINE, color = COLORS.RED },
    waiting = { mark = PENDING, color = COLORS.ORANGE },
    none = { mark = DECLINE, color = COLORS.ORANGE },
    late = { mark = PENDING, color = COLORS.GREY, grey = true },
    unknown = { mark = PENDING, color = COLORS.MIST, grey = true },
    offline = { mark = DECLINE, color = COLORS.GREY, grey = true },
}
-- A spell of each check, for its icon (Well Fed's for the food).
local SPELL = { fortitude = 10938, wild = 9885, intellect = 10157, blessing = 20217, food = 19705 }

local function icon(key)
    local ok, tex = pcall(C_Spell.GetSpellTexture, SPELL[key])
    return ok and tex or 134400                  -- INV_Misc_QuestionMark
end

-- What holds a member up, in words then icons: their answer when it isn't ready,
-- a death, buffs that can't be read, then each thing missing.
local function text(row)
    local words = {}
    if row.kind ~= "ready" then words[1] = paint(LOOK[row.kind].color, L("LEAD_IS_" .. row.kind)) end
    if row.m.dead then words[#words + 1] = paint(COLORS.RED, L("LEAD_DEAD")) end
    if row.unread then words[#words + 1] = paint(COLORS.MIST, L("LEAD_UNREAD")) end
    local icons = ""
    for _, key in ipairs(row.missing) do icons = icons .. ("|T%s:16:16:0:0:64:64:5:59:5:59|t "):format(icon(key)) end
    if icons ~= "" then words[#words + 1] = icons end
    return table.concat(words, "  ")
end

local function tip(c)
    local row = c.data
    if not row then return end
    GameTooltip:SetOwner(c, "ANCHOR_BOTTOM")
    GameTooltip:SetText(row.m.full or "?", 1, 0.82, 0)
    local color = LOOK[row.kind].color
    GameTooltip:AddLine(L("LEAD_IS_" .. row.kind), color[1], color[2], color[3])
    if row.m.dead then GameTooltip:AddLine(L("LEAD_DEAD"), COLORS.RED[1], COLORS.RED[2], COLORS.RED[3]) end
    if row.unread then GameTooltip:AddLine(L("LEAD_UNREAD_TIP"), COLORS.MIST[1], COLORS.MIST[2], COLORS.MIST[3], true) end
    for _, key in ipairs(row.missing) do
        GameTooltip:AddLine(L("LEAD_MISSING", L("RAID_REPORT_" .. key)), COLORS.RED[1], COLORS.RED[2], COLORS.RED[3])
    end
    GameTooltip:Show()
end

local function makeRow(parent)
    local c = CreateFrame("Frame", nil, parent)
    c:SetHeight(Panel.LINE - 2)
    c.base = c:CreateTexture(nil, "BACKGROUND", nil, -1)      -- the glass's dark, set by the skin
    c.base:SetAllPoints()
    c.mark = c:CreateTexture(nil, "ARTWORK")
    c.mark:SetSize(16, 16)
    c.mark:SetPoint("LEFT", 2, 0)
    c.name = c:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    c.name:SetPoint("LEFT", 22, 0)
    c.name:SetJustifyH("LEFT")
    c.name:SetWordWrap(false)
    c.group = c:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    c.text = c:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    c.text:SetWordWrap(false)
    return Row.Hover(c, tip)
end

local function classColor(m)
    local all = rawget(_G, "RAID_CLASS_COLORS")
    local c = type(all) == "table" and m.class and all[m.class]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function counts(data)
    local parts = {}
    for _, kind in ipairs(Lead.KINDS) do
        local n = data.counts[kind]
        if n then parts[#parts + 1] = paint(LOOK[kind].color, L("LEAD_COUNT_" .. kind, n)) end
    end
    return table.concat(parts, paint(COLORS.GREY, "  ·  "))
end

-- A new panel on UIParent, hidden. `closed`: the cross was clicked. :Draw(data)
-- lays it out (data.at: the hour of a check that's over); :Open() shows it at
-- its place.
function Panel.New(closed)
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetFrameStrata("DIALOG")
    f:Hide()
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        self.moving = true
        self:StartMoving()
    end)
    local function drop(self)
        self:StopMovingOrSizing()
        local x, y = self:GetLeft(), self:GetTop()
        if x and y then PP.db.raidLeadPos = { x = x, y = y } end
        self.moving = false
    end
    f:SetScript("OnDragStop", drop)
    f:SetScript("OnHide", function(self) if self.moving then drop(self) end end)   -- gone in the middle of a drag
    local level = Row.Dress(f)
    f.body = CreateFrame("Frame", nil, f)
    f.body:SetAllPoints()
    f.body:SetFrameLevel(level)
    f.shade = f.body:CreateTexture(nil, "BACKGROUND")
    f.shade:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    f.shade:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    f.shade:SetHeight(Panel.TOP - 10)
    f.title = f.body:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", Panel.PAD, -Panel.PAD)
    f.counts = f.body:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.counts:SetPoint("TOPLEFT", f, "TOPLEFT", Panel.PAD, -Panel.PAD - 19)
    f.line = f.body:CreateTexture(nil, "BORDER")
    f.line:SetPoint("TOPLEFT", f, "TOPLEFT", Panel.PAD, -Panel.TOP + 6)
    f.line:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Panel.PAD, -Panel.TOP + 6)
    f.line:SetHeight(1)
    f.fine = f.body:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    f.fine:SetPoint("TOP", f, "TOP", 0, -Panel.TOP - 3)
    f.fine:SetTextColor(COLORS.GREEN[1], COLORS.GREEN[2], COLORS.GREEN[3])
    f.close = CreateFrame("Button", nil, f.body, "UIPanelCloseButton")
    f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
    f.close:SetScript("OnClick", function()
        f:Hide()
        closed()
    end)
    f.view = CreateFrame("Button", nil, f.body, "UIPanelButtonTemplate")
    f.view:SetSize(110, 20)
    f.view:SetPoint("BOTTOM", f, "BOTTOM", 0, 9)
    f.view:SetScript("OnClick", function()
        Panel.all = not Panel.all                -- for the session
        f:Draw(f.data)
    end)
    f.cards = {}                                 -- the rows; the skin darkens each one's base

    function f.Open(self)
        if self:IsShown() then return end
        self:ClearAllPoints()
        local pos = PP.db.raidLeadPos
        if type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number" then
            self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
        else                                     -- clear of the ready check's window and its panels
            self:SetPoint("TOPRIGHT", UIParent, "RIGHT", -40, 220)
        end
        self:Show()
    end

    function f.Draw(self, data)
        self.data = data
        local rows = Lead.View(data, Panel.all)
        self.title:SetText(data.at and L("LEAD_RESULT", data.at) or L("LEAD_TITLE"))
        self.counts:SetText(counts(data))
        self.fine:SetShown(#rows == 0)
        self.fine:SetText(L("LEAD_FINE"))
        self.view:SetText(L(Panel.all and "LEAD_VIEW_SOME" or "LEAD_VIEW_ALL"))
        local name, said, grouped = 0, 0, false
        for i, row in ipairs(rows) do
            local c = self.cards[i] or makeRow(self.body)
            self.cards[i], c.data = c, row
            local look = LOOK[row.kind]
            c.mark:SetAtlas(look.mark)
            c.mark:SetDesaturated(look.grey == true)
            c.name:SetWidth(0)
            c.name:SetText(row.m.label or "?")
            c.name:SetTextColor(classColor(row.m))
            c.group:SetText(row.m.group and L("MYBUFFS_GROUP", row.m.group) or "")
            c.text:SetText(text(row))
            name = math.max(name, math.min(math.ceil(c.name:GetStringWidth()) + 2, Panel.NAME))
            said = math.max(said, math.ceil(c.text:GetStringWidth()))
            grouped = grouped or row.m.group ~= nil
        end
        local col = 22 + name + (grouped and 30 or 8) + said + 4
        for i, row in ipairs(rows) do
            local c = self.cards[i]
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", self, "TOPLEFT", Panel.PAD + math.floor((i - 1) / Panel.ROWS) * (col + Panel.GAP),
                -Panel.TOP - (i - 1) % Panel.ROWS * Panel.LINE)
            c:SetWidth(col)
            c.name:SetWidth(name)
            c.group:ClearAllPoints()
            c.group:SetPoint("LEFT", 22 + name + 6, 0)
            c.text:ClearAllPoints()
            c.text:SetPoint("LEFT", 22 + name + (grouped and 30 or 8), 0)
            c:Show()
        end
        for i = #rows + 1, #self.cards do
            self.cards[i].data = nil
            self.cards[i]:Hide()
        end
        Row.Skin(self)
        local cols = math.ceil(#rows / Panel.ROWS)
        local width = math.max(Panel.LEAST, cols * (col + Panel.GAP) - Panel.GAP, math.ceil(self.counts:GetStringWidth()),
            math.ceil(self.title:GetStringWidth()) + 24)
        local lines = math.max(1, math.min(#rows, Panel.ROWS))
        self:SetSize(width + 2 * Panel.PAD, Panel.TOP + lines * Panel.LINE + Panel.FOOT + 6)
        -- The tooltip up follows what it's about.
        local owner = GameTooltip:GetOwner()
        for _, c in ipairs(self.cards) do
            if owner == c then
                if c.data then tip(c) else GameTooltip:Hide() end
            end
        end
    end
    return f
end
