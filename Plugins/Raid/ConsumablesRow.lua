-- ConsumablesRow.lua: the panel of the player's consumables, the drawing alone
-- (#197, docs/RAID-HELPERS.md 10.5, 10.6 and 10.9). ConsumablesLive.lua hands
-- it the tiles and the header at a ready check, ConsumablesDemo.lua an
-- invented character's.
--
-- The header: the spec, the instance's biomes, the lowest durability. Under it,
-- only when there is one, a line per equipment warning. Then a tile per need: its
-- short name, the icon in the bar's dress with a mark in its corner for what
-- asks for something (a clock, a bag, a cross), and the state under it in
-- words or minutes, so it never rests on colour alone. With everything ready,
-- one line instead of the tiles, the detail on hover (Astra's review, the
-- owner, 2026-12-21). In the game's dress or in glass (Theme.lua). Its parts take the
-- mouse's hover for their tooltips, never a click: the panel under them takes
-- those that move it and hide it (Row.Handle).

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
Row.WIDTH = 76         -- a tile: its name needs more than the icon
Row.HEIGHT = 80        -- its name, its icon and its state
Row.PAD = 12
Row.MOST = 12          -- the tiles on a line, at most, when the screen has room
Row.FEWEST = 4         -- and at least, however narrow
Row.ROOM = 0.9         -- the share of the screen's width the tiles may take
Row.ROWGAP = 6         -- between two lines of tiles
Row.HEAD = 20          -- the header's height
Row.GAP = 18           -- between two parts of the header, at least
Row.READY = 26         -- the one line when everything is ready
Row.CARD = 28          -- a warning's line, the space under it included
Row.LIFT = 0.4         -- how much lighter a warning's item name is than its quality's colour
Row.SHADE = 0.35       -- the glass's darker band behind the texts
Row.OPAQUE = 0.95      -- the ready check panels' glass, at least (the owner, 2026-12-22: read over anything)
Row.SPLIT = 3          -- the items of one reason with a line each

local GREEN, ORANGE, RED = { 0.45, 0.9, 0.45 }, { 1, 0.55, 0.1 }, { 1, 0.35, 0.3 }
local PALE = { 1, 0.78, 0.74 }          -- red text on a red patch: lighter, to be read
local MIST = { 0.6, 0.75, 0.95 }       -- what can't be read: neither fine nor missing
local GOLD, GREY, WHITE = { 1, 0.82, 0 }, { 0.75, 0.75, 0.75 }, { 1, 1, 1 }

local EDGE, FINE = { 0.8, 0.8, 0.8 }, { 0.5, 0.95, 0.5 }        -- an icon's outline, and what is fine's

-- Each state's mark (none for what is fine), its text's colour, whether the
-- icon is greyed (missing) or only dimmed (unknown), and its outline.
local LOOK = {
    on = { color = GREEN, fine = true, tip = "UI-LFG-ReadyMark" },
    have = { color = GREEN, fine = true, tip = "UI-LFG-ReadyMark" },
    soon = { mark = "auctionhouse-icon-clock", tint = ORANGE, color = ORANGE },
    bags = { mark = "bag-main", color = GOLD },
    none = { mark = "UI-LFG-DeclineMark", color = RED, grey = true },
    -- Not greyed like what's missing: its own colour, a blue edge and a word.
    unknown = { mark = "UI-LFG-PendingMark", tint = MIST, color = MIST, edge = MIST, dim = true },
}

local function paint(c, text) return ("|cff%02x%02x%02x%s|r"):format(c[1] * 255, c[2] * 255, c[3] * 255, text) end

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

-- How many tiles go on each line: as many as `room` (pixels) holds, at most
-- MOST and at least FEWEST, then spread evenly over the lines it takes, in
-- order: 11 on one line, 14 as 7 and 7, never 10 and a lone 1.
function Row.Rows(n, room)
    local most = Row.MOST
    if type(room) == "number" and room > 0 then
        most = math.max(Row.FEWEST, math.min(most, math.floor(room / Row.WIDTH)))
    end
    local out, left = {}, n
    local lines = math.ceil(n / most)
    for i = 1, lines do
        out[i] = math.ceil(left / (lines - i + 1))
        left = left - out[i]
    end
    return out
end

-- The room for the tiles, in the panel's own units: the screen's width
-- (UIParent's, whatever the panel hangs from: the demo's window is narrow, so
-- it lays out as at a ready check), through both effective scales.
function Row.Room(f)
    local ok, wide, screen, mine = pcall(function()
        return UIParent:GetWidth(), UIParent:GetEffectiveScale(), f:GetEffectiveScale()
    end)
    if not ok or type(wide) ~= "number" or type(screen) ~= "number" or type(mine) ~= "number" or mine <= 0 then return nil end
    return wide * screen / mine * Row.ROOM - 2 * Row.PAD
end

-- Whether every tile is fine: running with time to spare, or in the bags for
-- what is only counted. One unknown is enough to show them all.
function Row.AllReady(tiles)
    for _, t in ipairs(tiles) do
        if t.state ~= "on" and t.state ~= "have" then return false end
    end
    return #tiles > 0
end

-- An item's name in its quality's colour; `lift` (0 to 1) lightens it, for an
-- epic's purple over a red line.
function Row.ItemText(id, lift)
    local name, _, quality = Own.Item(id)
    if not name then return L("CONSO_ITEM_LOADING") end
    local ok, r, g, b = pcall(C_Item.GetItemQualityColor, quality or 1)
    if ok and type(r) == "number" and type(b) == "number" then
        local up = function(c) return c + (1 - c) * (lift or 0) end
        return paint({ up(r), up(g), up(b) }, name)
    end
    return name
end

-- The tile's own lines, the readiness first: the need, its state after its
-- mark, the item, then why a state is what it is. On one line each, but the
-- explanations.
local function summary(tt, t, first)
    local look = LOOK[t.state]
    local c = look.color
    local running = t.state == "on" or t.state == "soon"
    if first then tt:SetText(Own.NeedName(t.key, t.slot), 1, 0.82, 0)
    else tt:AddLine(Own.NeedName(t.key, t.slot), 1, 0.82, 0) end
    local say = "CONSO_TIP_" .. t.state
    if t.state == "on" and not t.left then say = "CONSO_TIP_on_forever" end
    tt:AddLine(("|A:%s:14:14|a "):format(look.tip or look.mark) .. L(say, t.left and Row.Left(t.left)), c[1], c[2], c[3])
    if t.item and t.count and t.count > 0 then
        tt:AddLine(L("CONSO_TIP_ITEM_COUNT", t.count, Row.ItemText(t.item)), 0.85, 0.85, 0.85)
    elseif t.item and not running then
        tt:AddLine(L("CONSO_TIP_ITEM", Row.ItemText(t.item)), 0.85, 0.85, 0.85)
    end
    if t.state == "unknown" then tt:AddLine(L("CONSO_TIP_UNKNOWN_WHY"), GREY[1], GREY[2], GREY[3], true) end
    if t.key == "intellect" or t.key == "spirit" then
        tt:AddLine(L("CONSO_USELESS_" .. t.key), 0.6, 0.6, 0.6, true)
    end
end

-- Over the panel, never on it: an item's tooltip is tall.
local function above(w)
    GameTooltip:SetOwner(w, "ANCHOR_NONE")
    local top, mine = w.panel:GetTop(), w:GetTop()
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("BOTTOM", w, "TOP", 0, (top and mine and top - mine or 0) + 4)
end

-- Our lines in a tooltip of their own, on top of the game's item or spell
-- tooltip, so the readiness is read first and the game's tooltip stays whole
-- (another addon's lines in it included). Beside it when the screen's top
-- leaves no room. Gone with the game's tooltip, or when it changes owner.
local sheet
local function card(owner)
    if not sheet then
        sheet = CreateFrame("GameTooltip", "ParsePartoutConsumablesTip", UIParent, "GameTooltipTemplate")
        sheet:SetFrameStrata("TOOLTIP")
        sheet:SetClampedToScreen(true)
        sheet:SetScript("OnUpdate", function(self)
            if GameTooltip:GetOwner() ~= self.owner or not GameTooltip:IsShown() then self:Hide() end
        end)
        sheet:SetScript("OnHide", function(self) self.owner = nil end)
        Row._sheet = sheet
    end
    sheet:SetOwner(owner, "ANCHOR_NONE")
    sheet.owner = owner
    return sheet
end
function Row.Place(s)
    s:ClearAllPoints()
    local top, high, room = GameTooltip:GetTop(), s:GetHeight(), UIParent:GetTop()
    if top and high and room and top + high + 2 > room then
        local left, wide = GameTooltip:GetLeft(), s:GetWidth()
        if left and wide and left > wide + 2 then s:SetPoint("TOPRIGHT", GameTooltip, "TOPLEFT", -2, 0)
        else s:SetPoint("TOPLEFT", GameTooltip, "TOPRIGHT", 2, 0) end
    else
        s:SetPoint("BOTTOMLEFT", GameTooltip, "TOPLEFT", 0, 2)
    end
end
local function hideCard() if sheet then sheet:Hide() end end

-- What runs is its spell's own tooltip, what doesn't the item's to use; our
-- lines above it. A weapon's coating has no spell to show: our lines alone.
local function tooltip(tile)
    local t = tile.data
    if not t then return end
    above(tile)
    local running = t.state == "on" or t.state == "soon"
    local game = running and t.spell or not running and t.item
    if not game then
        hideCard()
        summary(GameTooltip, t, true)
        GameTooltip:Show()
        return
    end
    if running then GameTooltip:SetSpellByID(t.spell) else GameTooltip:SetItemByID(t.item) end
    GameTooltip:Show()
    local s = card(tile)
    summary(s, t, true)
    s:SetMinimumWidth(math.floor(GameTooltip:GetWidth() or 0))
    s:Show()
    Row.Place(s)
end

-- A warning's line: its item; a broken one says, on top, what that costs
-- (the line itself stays short: its slot and « Cassé »).
local function cardTip(c)
    if not c.item then return end
    above(c)
    GameTooltip:SetItemByID(c.item)
    GameTooltip:Show()
    if not c.critical then return hideCard() end
    local s = card(c)
    s:SetText(L("CONSO_WARN_broken"), RED[1], RED[2], RED[3])
    s:AddLine(L("CONSO_WARN_BROKEN_TIP"), 1, 1, 1, true)
    s:SetMinimumWidth(math.floor(GameTooltip:GetWidth() or 0))
    s:Show()
    Row.Place(s)
end

-- Everything ready: the tiles' detail, a line each.
local function readyTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(L("CONSO_READY_TITLE"), 1, 0.82, 0)
    for _, t in ipairs(self.tiles or {}) do
        GameTooltip:AddDoubleLine(Own.NeedName(t.key, t.slot), stateText(t), 1, 1, 1, GREEN[1], GREEN[2], GREEN[3])
    end
    GameTooltip:Show()
end

--------------------------------------------------------------------------------
-- The header
--------------------------------------------------------------------------------

local function percent(fraction) return L("CONSO_PERCENT", math.floor(fraction * 100)) end

-- Each part: its icon, its text and its tooltip, from ConsumablesHead's answer.
local PARTS = {}
PARTS.spec = {
    look = function(h)
        local s = h.spec
        if s.why then return nil, paint(ORANGE, L("CONSO_SPEC_NONE")) end
        return s.icon, s.name
    end,
    tip = function(h)
        GameTooltip:SetText(h.spec.name or L("CONSO_SPEC_NONE"), 1, 0.82, 0)
        if h.spec.why then GameTooltip:AddLine(L("CONSO_WHY_" .. h.spec.why), ORANGE[1], ORANGE[2], ORANGE[3], true) end
        GameTooltip:AddLine(L(h.spec.why and "CONSO_HEAD_SPEC_SHORT" or "CONSO_HEAD_SPEC_TIP"), 0.85, 0.85, 0.85, true)
    end,
}
-- The header's own icons (Astra's, 2026-12-21), a gold one per biome; the
-- compass where the biome is none or can't be read; nothing outside an
-- instance (#262).
function Row.BiomeIcon(key) return MEDIA .. "Biome_" .. (key or "COMPASS") end
PARTS.biome = {
    look = function(h)
        local b, names = h.biome, {}
        if b == false then return nil, nil end
        if not b then return Row.BiomeIcon(), paint(GREY, "?") end
        for i, k in ipairs(b.keys) do
            local name = L("BIOME_" .. k)
            names[i] = ("|T%s:18:18|t "):format(Row.BiomeIcon(k))
                .. (b.active[k] and paint(GREEN, name) or name)
        end
        if #names > 0 then return nil, table.concat(names, "   " .. paint(GREY, "·") .. "   ") end
        return Row.BiomeIcon(), paint(GREY, L("BIOME_NONE"))
    end,
    tip = function(h)
        GameTooltip:SetText(L("BIOME_TITLE"), 1, 0.82, 0)
        local b = h.biome
        if not b then
            GameTooltip:AddLine(L("CONSO_TIP_unknown"), GREY[1], GREY[2], GREY[3], true)
            return
        end
        if #b.elsewhere > 0 then
            local names = {}
            for i, k in ipairs(b.elsewhere) do names[i] = L("BIOME_" .. k) end
            GameTooltip:AddLine(L("BIOME_WINGS", table.concat(names, ", ")), 1, 1, 1, true)
        end
        GameTooltip:AddLine(L(#b.gear > 0 and "BIOME_GEAR" or "BIOME_NO_GEAR"), 0.85, 0.85, 0.85, true)
        for _, g in ipairs(b.gear) do
            local c = g.here and GREEN or g.unknown and GREY or ORANGE
            GameTooltip:AddDoubleLine(g.text,
                L(g.here and "BIOME_ACTIVE" or g.unknown and "BIOME_UNSURE" or "BIOME_IDLE", L("BIOME_" .. g.key)), 1, 1, 1, c[1], c[2], c[3])
        end
    end,
}
PARTS.wear = {
    look = function(h)
        local w = h.wear
        local text = w[1] and paint(w.low and PALE or GREEN, percent(w[1].fraction)) or paint(GREY, w.unread > 0 and "?" or "-")
        if w[1] and w.unread > 0 then text = text .. paint(GREY, " ?") end
        return MEDIA .. "Durability", L("CONSO_WEAR", text), w.low
    end,
    tip = function(h)
        local w = h.wear
        GameTooltip:SetText(L("CONSO_WEAR_TITLE"), 1, 0.82, 0)
        local worn = 0
        for _, it in ipairs(w) do
            if it.fraction < 1 then
                worn = worn + 1
                local c = ns.Repair.Warns(it, ns.Repair.Threshold(PP.db.raidRepairThreshold)) and RED or WHITE
                GameTooltip:AddDoubleLine(ns.RepairLive.SlotText(it.slot), percent(it.fraction), 1, 1, 1, c[1], c[2], c[3])
            end
        end
        if w.unread > 0 then GameTooltip:AddLine(L("CONSO_WEAR_UNREAD"), GREY[1], GREY[2], GREY[3], true)
        elseif w[1] and worn == 0 then GameTooltip:AddLine(L("CONSO_WEAR_FULL"), GREEN[1], GREEN[2], GREEN[3], true) end
    end,
}

-- A frame that only hovers: `tip` fills the tooltip, gone when the mouse leaves.
local function hover(f, tip)
    f:EnableMouse(true)
    if f.SetMouseClickEnabled then f:SetMouseClickEnabled(false) end
    f.tip = tip
    f:SetScript("OnEnter", tip)
    f:SetScript("OnLeave", function(self)
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
        hideCard()
    end)
    return f
end

local function makePart(f, key)
    local p = CreateFrame("Frame", nil, f.body)
    p:SetHeight(Row.HEAD)
    p.icon = p:CreateTexture(nil, "ARTWORK")
    p.icon:SetSize(Row.HEAD, Row.HEAD)
    p.icon:SetPoint("LEFT")
    if key == "spec" then p.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end      -- the game's icons have a border, ours a margin
    p.text = p:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    p.text:SetWordWrap(false)
    p.alarm = p:CreateTexture(nil, "BACKGROUND")
    p.alarm:SetPoint("TOPLEFT", -4, 3)
    p.alarm:SetPoint("BOTTOMRIGHT", 4, -3)
    p.alarm:SetColorTexture(RED[1], RED[2], RED[3], 0.3)
    p.alarm:Hide()
    return hover(p, function(self)
        if not f.head then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        PARTS[key].tip(f.head)
        GameTooltip:Show()
    end)
end

-- Sets a part, and returns its width. `alarm`: a red patch behind it and a
-- larger font, for a durability under the repair warning's threshold (the
-- detail stays the warnings' line).
local function setPart(p, key, head)
    local icon, text, alarm = PARTS[key].look(head)
    p:SetShown(text ~= nil)                                 -- no text: the part isn't there (#262)
    if text == nil then return 0 end
    p.text:SetFontObject(alarm and "GameFontHighlightLarge" or "GameFontHighlight")
    p.alarm:SetShown(alarm == true)
    if icon then p.icon:SetVertexColor(1, alarm and 0.55 or 1, alarm and 0.5 or 1) end
    p.icon:SetShown(icon ~= nil)
    if icon then p.icon:SetTexture(icon) end
    p.text:ClearAllPoints()
    p.text:SetPoint("LEFT", p, "LEFT", icon and Row.HEAD + 6 or 0, 0)
    p.text:SetText(text)
    local w = math.ceil(p.text:GetStringWidth()) + (icon and Row.HEAD + 6 or 0)
    p:SetWidth(w)
    return w
end

--------------------------------------------------------------------------------
-- The tiles
--------------------------------------------------------------------------------

local function makeTile(parent)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(Row.WIDTH, Row.HEIGHT)
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.name:SetPoint("TOP")
    b.name:SetWidth(Row.WIDTH)
    b.name:SetWordWrap(false)
    b.well = b:CreateTexture(nil, "BACKGROUND")
    b.well:SetSize(Row.SIZE, Row.SIZE)
    b.well:SetPoint("TOP", 0, -15)
    b.well:SetColorTexture(0, 0, 0, 0.6)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints(b.well)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local edge = Row.SIZE * 40 / 36        -- the bar's frame art around its icon
    b.frame = b:CreateTexture(nil, "ARTWORK", nil, 1)
    b.frame:SetTexture(MEDIA .. "Bar_Frame_64")
    b.frame:SetPoint("CENTER", b.well, "CENTER")
    b.frame:SetSize(edge, edge)
    b.mark = b:CreateTexture(nil, "OVERLAY")
    b.mark:SetSize(20, 20)
    b.mark:SetPoint("BOTTOMRIGHT", b.well, "BOTTOMRIGHT", 6, -4)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.text:SetPoint("TOP", b.well, "BOTTOM", 0, -6)
    b.text:SetWidth(Row.WIDTH)
    b.text:SetWordWrap(false)
    return hover(b, tooltip)
end

local function setTile(b, t, hands)
    local look = LOOK[t.state]
    local _, icon
    if t.item then _, icon = Own.Item(t.item) end
    b.name:SetText(Own.ShortName(t.key, t.slot, hands, t.item))
    b.icon:SetTexture(t.icon or icon or UNKNOWN_ICON)
    b.icon:SetDesaturated(look.grey == true)
    local edge = look.edge or look.fine and FINE or EDGE
    b.frame:SetVertexColor(edge[1], edge[2], edge[3])
    b.icon:SetAlpha((look.grey or look.dim) and 0.6 or 1)
    b.mark:SetShown(look.mark ~= nil)
    if look.mark then
        b.mark:SetAtlas(look.mark)
        local c = look.tint or WHITE
        b.mark:SetVertexColor(c[1], c[2], c[3])
    end
    b.text:SetText(stateText(t))
    b.text:SetTextColor(look.color[1], look.color[2], look.color[3])
    b.data = t
end

--------------------------------------------------------------------------------
-- The equipment's warnings
--------------------------------------------------------------------------------

local AMBER = { 1, 0.7, 0.15 }
local LEVEL = { bad = RED, warn = AMBER, note = AMBER }
local SIGN = { bad = { 1, 0.5, 0.42 }, warn = { 1, 0.85, 0.35 }, note = { 1, 0.85, 0.35 } }     -- the triangles, brighter
local EMPTY_ICON = "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
local NAME_X = 60          -- the names' left edge: past the triangle and the icon

local function makeCard(parent)
    local c = CreateFrame("Frame", nil, parent)
    c:SetHeight(Row.CARD - 2)
    c.base = c:CreateTexture(nil, "BACKGROUND", nil, -1)      -- the glass's dark under the colour
    c.base:SetAllPoints()
    c.base:SetColorTexture(0, 0, 0, 0)
    c.back = c:CreateTexture(nil, "BACKGROUND")
    c.back:SetAllPoints()
    c.stripe = c:CreateTexture(nil, "ARTWORK")
    c.stripe:SetPoint("TOPLEFT")
    c.stripe:SetPoint("BOTTOMLEFT")
    c.stripe:SetWidth(3)
    c.stripe:SetColorTexture(RED[1], RED[2], RED[3], 1)
    c.sign = c:CreateTexture(nil, "ARTWORK")
    c.sign:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
    c.sign:SetDesaturated(true)         -- its own yellow gone: the severity's colour
    c.sign:SetSize(20, 20)
    c.sign:SetPoint("LEFT", 6, 0)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(20, 20)
    c.icon:SetPoint("LEFT", 32, 0)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.name = c:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    c.name:SetPoint("LEFT", NAME_X, 0)
    c.name:SetWordWrap(false)
    c.text = c:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    c.text:SetWordWrap(false)
    return hover(c, cardTip)
end

-- The lines that come before every other: a broken item.
function Row.Critical(w) return w.why == "broken" end

-- A line per item or empty slot; past SPLIT of them for one reason, one line
-- for them all.
-- `split`: past how many items a reason takes one line (0: one line each,
-- the compact panel); `keep`: the lines shown at most, the rest counted on a
-- last line, the most serious kept since they come first.
function Row.Lines(warnings, split, keep)
    local out = {}
    for _, w in ipairs(warnings) do
        if #w.slots > (split or Row.SPLIT) then out[#out + 1] = w
        else
            for i, slot in ipairs(w.slots) do
                out[#out + 1] = { level = w.level, why = w.why, biome = w.biome, slots = { slot }, ids = { w.ids[i] } }
            end
        end
    end
    if keep and #out > keep then
        local more = { level = "note", why = "more", slots = {}, ids = {}, more = #out - keep }
        for i = keep + 1, #out do
            local l = out[i].level
            if l == "bad" or l == "warn" and more.level == "note" then more.level = l end
            out[i] = nil
        end
        out[#out + 1] = more
    end
    return out
end

-- What a line says: its item (in its quality's colour) or its empty slot,
-- then where and why.
local function setCard(c, w)
    local color, slots = LEVEL[w.level], {}
    c.icon:SetShown(w.why ~= "more")
    if w.why == "more" then                     -- the compact panel's last line
        c.item, c.critical = nil, false
        c.name:SetText(L("CONSO_WARN_MORE_LINES", w.more))
        c.text:SetText("")
        c.stripe:Hide()
        local sign = SIGN[w.level]
        c.sign:SetVertexColor(sign[1], sign[2], sign[3])
        c.back:SetColorTexture(color[1], color[2], color[3], 0.08)
        return
    end
    for i = 1, math.min(#w.slots, Row.SPLIT) do slots[i] = ns.RepairLive.SlotText(w.slots[i]) end
    local where = table.concat(slots, ", ")
    if #w.slots > Row.SPLIT then where = where .. " " .. L("CONSO_TIP_MORE", #w.slots - Row.SPLIT) end
    local why = paint(Row.Critical(w) and PALE or color, L("CONSO_WARN_" .. w.why, w.biome and L("BIOME_" .. w.biome)))
    local name, icon
    if #w.slots > 1 then name = L(w.why == "empty" and "CONSO_WARN_SLOTS" or "CONSO_WARN_MANY", #w.slots)
    elseif w.why == "empty" or not w.ids[1] then name = where        -- its slot, when its item can't be read
    else name = Row.ItemText(w.ids[1], Row.LIFT) end
    if w.why == "empty" then icon = EMPTY_ICON elseif w.ids[1] then icon = select(2, Own.Item(w.ids[1])) end
    c.item = #w.slots == 1 and w.ids[1] or nil
    c.icon:SetTexture(icon or UNKNOWN_ICON)
    c.name:SetText(name)
    c.text:SetText(name == where and why or where .. " · " .. why)
    local sign = SIGN[w.level]
    c.sign:SetVertexColor(sign[1], sign[2], sign[3])
    -- A broken item gives nothing at all: above the other red lines, a stripe
    -- and a stronger patch, its slot and reason kept.
    local critical = Row.Critical(w)
    c.critical = critical
    c.stripe:SetShown(critical)
    c.back:SetColorTexture(color[1], color[2], color[3], critical and 0.24 or 0.08)
end

--------------------------------------------------------------------------------
-- The panel
--------------------------------------------------------------------------------

-- The two dresses, each on its own frame under the content: the game's dark
-- dialog with its thin metal edge, and LibGlass's material. Returns the level
-- the content goes at. No glass when LibGlass fails: the game's then.
local function dress(f)
    local n = CreateFrame("Frame", nil, f, "BackdropTemplate")
    f.native = n
    n:SetAllPoints()
    n.back = n:CreateTexture(nil, "BACKGROUND")
    n.back:SetPoint("TOPLEFT", 3, -3)
    n.back:SetPoint("BOTTOMRIGHT", -3, 3)
    n.back:SetColorTexture(0.05, 0.045, 0.04, 0.92)
    if n.SetBackdrop then
        n:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14 })
        n:SetBackdropBorderColor(0.6, 0.6, 0.62)
    end
    local level = n:GetFrameLevel()
    local host = CreateFrame("Frame", nil, f)
    host:SetAllPoints()
    host.smoke = host:CreateTexture(nil, "BACKGROUND", nil, -8)
    host.smoke:SetPoint("TOPLEFT", 4, -4)
    host.smoke:SetPoint("BOTTOMRIGHT", -4, 4)
    local ok, g = pcall(PP.Glass.Apply, host, "large")
    if ok and type(g) == "table" and g.top then
        f.glass, host.surface = host, g
        level = math.max(level, g.top:GetFrameLevel())
    end
    host:Hide()
    return level + 1
end

local function skin(f)
    local glass = f.glass ~= nil and PP.Theme.Now() == "glass"
    f.native:SetShown(not glass)
    if f.glass then f.glass:SetShown(glass) end
    if glass then
        local tint, smoke = PP.Theme.Body()
        pcall(PP.Glass.SetSurfaceTint, f.glass.surface, tint[1], tint[2], tint[3], tint[4])
        f.glass.smoke:SetColorTexture(smoke[1], smoke[2], smoke[3], math.max(smoke[4], Row.OPAQUE))
    end
    local c = glass and PP.Theme.Accent() or PP.Theme.GOLD
    f.line:SetColorTexture(c[1], c[2], c[3], 0.7)
    -- The glass lets the world through: a darker band behind the header's
    -- texts and under each warning, for bright or moving scenery. The game's
    -- dialog is dark enough.
    f.shade:SetColorTexture(0, 0, 0, glass and Row.SHADE or 0)
    for _, card in ipairs(f.cards) do card.base:SetColorTexture(0, 0, 0, glass and Row.SHADE or 0) end
end

-- The player's buffs' panel wears the same (MyBuffsPanel.lua, #198): a frame
-- with `line`, `shade` and `cards`, each with its `base`.
Row.Dress, Row.Skin, Row.Hover, Row.Paint = dress, skin, hover, paint

--------------------------------------------------------------------------------
-- Moved and hidden (the owner, 2026-12-22), this panel and the player's buffs':
-- Alt and a left drag move it, a right click hides it, Alt and a right click
-- give it back its own place. The place saved is its top's middle, so the title
-- stays put whatever the panel holds.

-- Whether the player moved it, or is moving it.
function Row.Moved(f)
    local pos = PP.db[f.place]
    return f.moving == true or type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number"
end

-- Puts it where the player did; false when they never moved it.
function Row.PlaceMoved(f)
    if not Row.Moved(f) then return false end
    if f.moving then return true end             -- in their hand
    local pos, s = PP.db[f.place], f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    f:ClearAllPoints()
    f:SetPoint("TOP", UIParent, "BOTTOMLEFT", pos.x / s, pos.y / s)
    return true
end

-- `key`: where its place is saved; `placed`: puts it at its place, after a drop;
-- `dismiss`: the right click, `hides` what it says (the ready check's by default).
function Row.Handle(f, key, placed, dismiss, hides)
    f.place = key
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    local function drop(self)
        if not self.moving then return end
        self:StopMovingOrSizing()
        self.moving = false
        local x, y = self:GetCenter(), self:GetTop()
        if x and y then                          -- in UIParent's units
            local s = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
            PP.db[key] = { x = x * s, y = y * s }
        end
    end
    f:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" or not IsAltKeyDown() then return end
        GameTooltip:Hide()
        self.moving = true
        self:StartMoving()
    end)
    f:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" and self.moving then
            drop(self)
            placed()
        elseif button == "RightButton" and not self.moving then
            if not IsAltKeyDown() then return dismiss() end
            PP.db[key] = nil
            placed()
        end
    end)
    f:SetScript("OnEnter", function(self)
        if self.moving then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L("PANEL_MOVE"), 1, 1, 1)
        GameTooltip:AddLine(L(hides or "PANEL_HIDE"), 1, 1, 1)
        if Row.Moved(self) then GameTooltip:AddLine(L("PANEL_BACK"), 1, 1, 1) end
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function(self)
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
    f:SetScript("OnHide", function(self)
        drop(self)                               -- a fight or the check's end in the middle of a drag
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
end

Row.COLORS = { GREEN = GREEN, ORANGE = ORANGE, RED = RED, MIST = MIST, GREY = GREY }

-- A new panel on `parent`, hidden: :Draw(tiles, head) shows it. It's placed by
-- its bottom, so it grows upward.
function Row.New(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetFrameStrata("DIALOG")
    f:Hide()
    local level = dress(f)
    f.body = CreateFrame("Frame", nil, f)
    f.body:SetAllPoints()
    f.body:SetFrameLevel(level)
    f.parts = {}
    for _, key in ipairs({ "spec", "biome", "wear" }) do f.parts[key] = makePart(f, key) end
    f.parts.spec:SetPoint("TOPLEFT", f, "TOPLEFT", Row.PAD, -Row.PAD + 2)
    f.parts.biome:SetPoint("TOP", f, "TOP", 0, -Row.PAD + 2)
    f.parts.wear:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Row.PAD, -Row.PAD + 2)
    f.shade = f.body:CreateTexture(nil, "BACKGROUND")
    f.shade:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    f.shade:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    f.shade:SetHeight(Row.PAD + Row.HEAD - 2)
    f.line = f.body:CreateTexture(nil, "BORDER")
    f.line:SetPoint("TOPLEFT", f, "TOPLEFT", Row.PAD, -Row.PAD - Row.HEAD - 2)
    f.line:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Row.PAD, -Row.PAD - Row.HEAD - 2)
    f.line:SetHeight(1)
    f.ready = hover(CreateFrame("Frame", nil, f.body), readyTip)
    f.ready:SetHeight(Row.READY)
    f.ready.text = f.ready:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    f.ready.text:SetPoint("CENTER", 12, 0)
    f.ready.text:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
    f.ready.mark = f.ready:CreateTexture(nil, "ARTWORK")
    f.ready.mark:SetSize(20, 20)
    f.ready.mark:SetPoint("RIGHT", f.ready.text, "LEFT", -4, 0)
    f.ready.mark:SetAtlas("UI-LFG-ReadyMark")
    f.tiles, f.cards = {}, {}

    -- `room`: the height the panel may take. Past it, first a line per reason,
    -- then fewer lines, the rest counted (Codex on #261: never over the
    -- game's window's buttons). The tiles always show.
    function f.Draw(self, tiles, head, room)
        self:Layout(tiles, head)
        if not room or self:GetHeight() <= room then return end
        self:Layout(tiles, head, 0)
        local over = self:GetHeight() - room
        if over <= 0 then return end
        local lines = #Row.Lines(head.warnings, 0)
        self:Layout(tiles, head, 0, math.max(lines - math.ceil(over / Row.CARD) - 1, 0))
    end

    function f.Layout(self, tiles, head, split, keep)
        self.head = head
        local side, middle = 0, 0
        for key, p in pairs(self.parts) do
            local w = setPart(p, key, head)
            if key == "biome" then middle = w else side = math.max(side, w) end
        end
        local width = middle + 2 * (side + Row.GAP)         -- the biome in the exact middle
        local y = Row.PAD + Row.HEAD + 9                    -- under the gold line

        local warnings, names = Row.Lines(head.warnings, split, keep), 0
        for i, w in ipairs(warnings) do
            local c = self.cards[i] or makeCard(self.body)
            self.cards[i], c.panel = c, self
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", self, "TOPLEFT", Row.PAD, -y)
            c:SetPoint("TOPRIGHT", self, "TOPRIGHT", -Row.PAD, -y)
            setCard(c, w)
            names = math.max(names, math.ceil(c.name:GetStringWidth()))
            c:Show()
            y = y + Row.CARD
        end
        for i = 1, #warnings do                             -- the reasons in one column, past the longest name
            local text = self.cards[i].text
            text:ClearAllPoints()
            text:SetPoint("LEFT", self.cards[i], "LEFT", NAME_X + names + 20, 0)
            width = math.max(width, NAME_X + names + 20 + math.ceil(text:GetStringWidth()) + 12)
        end
        for i = #warnings + 1, #self.cards do self.cards[i]:Hide() end
        skin(self)
        if #warnings > 0 then y = y + 6 end

        local ready = Row.AllReady(tiles)
        local n = ready and 0 or #tiles
        self.ready:SetShown(ready)
        if ready then
            self.ready.tiles = tiles
            self.ready.text:SetText(#tiles == 1 and L("CONSO_READY_ONE") or L("CONSO_READY_ALL", #tiles))
            self.ready:ClearAllPoints()
            self.ready:SetPoint("TOP", self, "TOP", 0, -y + 2)
            self.ready:SetWidth(math.ceil(self.ready.text:GetStringWidth()) + 60)
            y = y + Row.READY
        end
        local rows = Row.Rows(n, Row.Room(self))
        width = math.max(width, (rows[1] or 0) * Row.WIDTH)
        local hands = false
        for _, t in ipairs(tiles) do hands = hands or t.slot == PP.Consumables.OFF end
        local i = 0
        for line, held in ipairs(rows) do                   -- each line's tiles, centred
            for k = 1, held do
                i = i + 1
                local b = self.tiles[i] or makeTile(self.body)
                self.tiles[i], b.panel = b, self
                b:ClearAllPoints()
                b:SetPoint("TOP", self, "TOP", (k - 1 - (held - 1) / 2) * Row.WIDTH,
                    -y - (line - 1) * (Row.HEIGHT + Row.ROWGAP))
                setTile(b, tiles[i], hands)
                b:Show()
            end
        end
        for i = n + 1, #self.tiles do
            self.tiles[i].data = nil
            self.tiles[i]:Hide()
        end
        y = y + #rows * Row.HEIGHT + math.max(#rows - 1, 0) * Row.ROWGAP
        self:SetSize(width + 2 * Row.PAD, y + (n > 0 and 4 or 2))
        self:Show()
        -- The tooltip up follows what it's about.
        local owner = GameTooltip:GetOwner()
        for _, list in ipairs({ { self.parts.spec, self.parts.biome, self.parts.wear, self.ready }, self.tiles, self.cards }) do
            for _, w in ipairs(list) do
                if owner == w then
                    if w:IsShown() and (list ~= self.cards or w.item) then w.tip(w) else GameTooltip:Hide() end
                end
            end
        end
    end
    return f
end
