-- ConsumablesRow.lua: the row of the player's consumables, the drawing alone
-- (#197, docs/RAID-HELPERS.md 10.5 and 10.6). ConsumablesLive.lua hands it the
-- tiles at a ready check, ConsumablesDemo.lua an invented character's.
--
-- A tile: the icon in the bar's dress, a mark in its corner (the game's own
-- ready, refused and pending marks), and the state under it in words or
-- minutes, so it never rests on colour alone. The row takes the mouse's hover
-- for its tooltips, never a click.

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local API = PP.API
local L = function(...) return PP.L(...) end
local Own = PP.ConsumablesOwn
local MEDIA = "Interface\\AddOns\\ParsePartout\\Media\\"
local UNKNOWN_ICON = 134400     -- INV_Misc_QuestionMark

local Row = {}
ns.ConsumablesRow = Row

Row.SIZE = 40          -- an icon
Row.WIDTH = 58         -- a tile: the text under it needs more than the icon
Row.HEIGHT = 62        -- its icon and its text
Row.PAD = 10
Row.LINE = 10          -- the tiles on a line

-- Each state's mark, its text's colour, and whether the icon is greyed.
local LOOK = {
    on = { mark = "UI-LFG-ReadyMark", color = { 0.45, 0.9, 0.45 } },
    soon = { mark = "UI-LFG-ReadyMark", color = { 1, 0.55, 0.1 } },
    have = { mark = "UI-LFG-ReadyMark", color = { 0.45, 0.9, 0.45 } },
    bags = { mark = "UI-LFG-DeclineMark", color = { 1, 0.82, 0 } },
    none = { mark = "UI-LFG-DeclineMark", color = { 1, 0.35, 0.3 }, grey = true },
    unknown = { mark = "UI-LFG-PendingMark", color = { 0.75, 0.75, 0.75 }, grey = true },
}

-- What's left of a buff, short: « 45 min », « 2 h ».
function Row.Left(seconds)
    if seconds < 60 then return L("CONSO_LEFT_LAST") end
    if seconds < 5400 then return L("CONSO_LEFT_MIN", math.floor(seconds / 60)) end
    return L("CONSO_LEFT_HOUR", math.floor(seconds / 3600 + 0.5))
end

local function stateText(t)
    if t.state == "on" or t.state == "soon" then return t.left and Row.Left(t.left) or L("CONSO_ON") end
    if t.state == "have" then return L("CONSO_COUNT", t.count) end
    return L("CONSO_" .. t.state)
end

local function itemText(id)
    local name, _, quality = Own.Item(id)
    if not name then return L("CONSO_ITEM_LOADING") end
    local ok, r, g, b = pcall(C_Item.GetItemQualityColor, quality or 1)
    if ok and type(r) == "number" and type(b) == "number" then
        return ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, name)
    end
    return name
end

local function tooltip(tile)
    local t = tile.data
    if not t then return end
    GameTooltip:SetOwner(tile, "ANCHOR_TOP")
    GameTooltip:SetText(Own.NeedName(t.key, t.slot), 1, 0.82, 0)
    local c = LOOK[t.state].color
    local say = "CONSO_TIP_" .. t.state
    if t.state == "on" and not t.left then say = "CONSO_TIP_on_forever" end
    GameTooltip:AddLine(L(say, t.left and Row.Left(t.left) or t.count), c[1], c[2], c[3], true)
    if t.spell then
        local ok, name = pcall(C_Spell.GetSpellName, t.spell)
        if ok and not API.IsSecret(name) and type(name) == "string" and name ~= "" then
            GameTooltip:AddLine(name, 1, 1, 1, true)
        end
    end
    if t.item and t.state ~= "have" then
        GameTooltip:AddLine(L(t.count and t.count > 0 and "CONSO_TIP_ITEM_COUNT" or "CONSO_TIP_ITEM",
            itemText(t.item), t.count), 0.85, 0.85, 0.85, true)
    elseif t.item then
        GameTooltip:AddLine(itemText(t.item), 1, 1, 1, true)
    end
    if t.key == "intellect" or t.key == "spirit" then
        GameTooltip:AddLine(L("CONSO_USELESS_" .. t.key), 0.6, 0.6, 0.6, true)
    end
    GameTooltip:Show()
end

local function makeTile(parent)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(Row.WIDTH, Row.HEIGHT)
    b.well = b:CreateTexture(nil, "BACKGROUND")
    b.well:SetSize(Row.SIZE, Row.SIZE)
    b.well:SetPoint("TOP")
    b.well:SetColorTexture(0, 0, 0, 0.6)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints(b.well)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local edge = Row.SIZE * 40 / 36        -- the bar's frame art around its icon
    b.frame = b:CreateTexture(nil, "ARTWORK", nil, 1)
    b.frame:SetTexture(MEDIA .. "Bar_Frame_64")
    b.frame:SetPoint("CENTER", b.well, "CENTER")
    b.frame:SetSize(edge, edge)
    b.frame:SetVertexColor(0.8, 0.8, 0.8)
    b.mark = b:CreateTexture(nil, "OVERLAY")
    b.mark:SetSize(20, 20)
    b.mark:SetPoint("BOTTOMRIGHT", b.well, "BOTTOMRIGHT", 6, -4)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("TOP", b.well, "BOTTOM", 0, -6)
    b.text:SetWidth(Row.WIDTH)
    b:EnableMouse(true)
    if b.SetMouseClickEnabled then b:SetMouseClickEnabled(false) end
    b:SetScript("OnEnter", tooltip)
    b:SetScript("OnLeave", function(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
    return b
end

-- A new row on `parent`, hidden: :Draw(tiles) shows it (or hides it with none).
function Row.New(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetFrameStrata("DIALOG")
    f:Hide()
    f.back = f:CreateTexture(nil, "BACKGROUND")
    f.back:SetAllPoints()
    f.back:SetColorTexture(0.03, 0.03, 0.05, 0.82)
    f.line = f:CreateTexture(nil, "BORDER")
    f.line:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    f.line:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    f.line:SetHeight(1)
    f.line:SetColorTexture(0.91, 0.69, 0.23, 0.7)
    f.tiles = {}
    function f.Draw(self, tiles)
        local n = #tiles
        if n == 0 then self:Hide() return end
        local lines = math.ceil(n / Row.LINE)
        self:SetSize(math.min(n, Row.LINE) * Row.WIDTH + 2 * Row.PAD, lines * Row.HEIGHT + 2 * Row.PAD - 4)
        for i, t in ipairs(tiles) do
            local b = self.tiles[i] or makeTile(self)
            self.tiles[i] = b
            local line = math.floor((i - 1) / Row.LINE)
            local held = math.min(n - line * Row.LINE, Row.LINE)      -- this line's tiles, centred
            b:ClearAllPoints()
            b:SetPoint("TOP", self, "TOP", ((i - 1) % Row.LINE - (held - 1) / 2) * Row.WIDTH,
                -Row.PAD - line * Row.HEIGHT)
            local look = LOOK[t.state]
            local _, icon
            if t.item then _, icon = Own.Item(t.item) end
            b.icon:SetTexture(t.icon or icon or UNKNOWN_ICON)
            b.icon:SetDesaturated(look.grey == true)
            b.icon:SetAlpha(look.grey and 0.6 or 1)
            b.mark:SetAtlas(look.mark)
            b.text:SetText(stateText(t))
            b.text:SetTextColor(look.color[1], look.color[2], look.color[3])
            b.data = t
            b:Show()
            if GameTooltip:GetOwner() == b then tooltip(b) end
        end
        for i = n + 1, #self.tiles do
            self.tiles[i].data = nil
            self.tiles[i]:Hide()
        end
        self:Show()
    end
    return f
end
