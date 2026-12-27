-- LootPanel.lua: the window of what a boss dropped, the drawing alone (#213,
-- docs/RAID-HELPERS.md 14.1). LootLive.lua hands it a list, LootDemo.lua an
-- invented one. The dress, the move and the hide are the ready check panels'.

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local L = function(...) return PP.L(...) end
local Row = ns.ConsumablesRow
local paint, COLORS = Row.Paint, Row.COLORS

local Panel = {}
ns.LootPanel = Panel

Panel.PAD = 14
Panel.HEAD = 40        -- the title and « Vu jusqu'ici »
Panel.LINE = 30        -- an item's
Panel.ICON = 26
Panel.FOOT = 34        -- the button under it all
Panel.LEAST = 250      -- its width, at least
Panel.NAME = 320       -- a name's, at most

local function tip(c)
    if not c.data then return end
    GameTooltip:SetOwner(c, "ANCHOR_RIGHT")
    if not pcall(GameTooltip.SetHyperlink, GameTooltip, c.data.link or c.data.string) then return GameTooltip:Hide() end
    GameTooltip:Show()
end

-- A click on an item: Shift links it, Ctrl tries it on; the rest (Alt and a
-- drag, a right click) is the panel's.
local function makeLine(f)
    local c = CreateFrame("Frame", nil, f.body)
    c:SetHeight(Panel.LINE - 2)
    c.base = c:CreateTexture(nil, "BACKGROUND", nil, -1)      -- the glass's dark, set by the skin
    c.base:SetAllPoints()
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(Panel.ICON, Panel.ICON)
    c.icon:SetPoint("LEFT", 1, 0)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.name = c:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    c.name:SetPoint("LEFT", Panel.ICON + 8, 0)
    c.name:SetJustifyH("LEFT")
    c.name:SetWordWrap(false)
    c.count = c:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    c.count:SetPoint("RIGHT", -4, 0)
    Row.Hover(c, tip)
    if c.SetMouseClickEnabled then c:SetMouseClickEnabled(true) end
    c:SetScript("OnMouseDown", function(_, button) f:GetScript("OnMouseDown")(f, button) end)
    c:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" and not f.moving and c.data and c.data.link then
            return HandleModifiedItemClick(c.data.link)
        end
        f:GetScript("OnMouseUp")(f, button)
    end)
    return c
end

-- A new panel, hidden. :Draw(data) lays it out; showing and placing it are the
-- caller's. data: { title, rows = { { icon, link, string, count } }, button
-- (its text, nil: none), live (whether it can be clicked) }. `publish`: the click.
function Panel.New(parent, publish)
    local f = CreateFrame("Frame", nil, parent)
    f:SetFrameStrata("DIALOG")
    f:Hide()
    local level = Row.Dress(f)
    f.body = CreateFrame("Frame", nil, f)
    f.body:SetAllPoints()
    f.body:SetFrameLevel(level)
    f.shade = f.body:CreateTexture(nil, "BACKGROUND")
    f.shade:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    f.shade:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    f.shade:SetHeight(Panel.PAD + Panel.HEAD - 6)
    f.title = f.body:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    f.title:SetPoint("TOP", f, "TOP", 0, -Panel.PAD)
    f.title:SetWordWrap(false)
    f.sub = f.body:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    f.sub:SetPoint("TOP", f.title, "BOTTOM", 0, -3)
    f.line = f.body:CreateTexture(nil, "BORDER")
    f.line:SetPoint("TOPLEFT", f, "TOPLEFT", Panel.PAD, -Panel.PAD - Panel.HEAD + 6)
    f.line:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Panel.PAD, -Panel.PAD - Panel.HEAD + 6)
    f.line:SetHeight(1)
    f.button = CreateFrame("Button", nil, f.body, "UIPanelButtonTemplate")
    f.button:SetPoint("BOTTOM", f, "BOTTOM", 0, 9)
    f.button:SetScript("OnClick", function() publish() end)
    f.cards = {}                                 -- the lines; the skin darkens each one's base

    function f.Draw(self, data)
        self.title:SetText(data.title)
        self.sub:SetText(L("LOOT_SO_FAR"))
        local width, high = math.ceil(self.title:GetStringWidth()), Panel.PAD + Panel.HEAD
        for i, row in ipairs(data.rows) do
            local c = self.cards[i] or makeLine(self)
            self.cards[i], c.data = c, row
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", self, "TOPLEFT", Panel.PAD, -high)
            c:SetPoint("TOPRIGHT", self, "TOPRIGHT", -Panel.PAD, -high)
            c.icon:SetTexture(row.icon or 134400)            -- INV_Misc_QuestionMark
            c.name:SetWidth(0)
            c.name:SetText(row.link and row.link:gsub("|h%[(.-)%]|h", "|h%1|h") or paint(COLORS.GREY, L("LOOT_LOADING")))
            c.count:SetText(row.count > 1 and L("LOOT_COUNT", row.count) or "")
            local name = math.min(math.ceil(c.name:GetStringWidth()) + 2, Panel.NAME)
            c.name:SetWidth(name)
            width = math.max(width, Panel.ICON + 8 + name + 12 + math.ceil(c.count:GetStringWidth()) + 4)
            c:Show()
            high = high + Panel.LINE
        end
        for i = #data.rows + 1, #self.cards do
            self.cards[i].data = nil
            self.cards[i]:Hide()
        end
        self.button:SetShown(data.button ~= nil)
        if data.button then
            self.button:SetText(data.button)
            self.button:SetEnabled(data.live == true)
            self.button:SetSize(math.max(170, math.ceil(self.button:GetTextWidth() or 0) + 30), 22)
        end
        Row.Skin(self)
        self:SetSize(math.max(width, Panel.LEAST) + 2 * Panel.PAD, high + (data.button and Panel.FOOT + 6 or Panel.PAD - 2))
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
