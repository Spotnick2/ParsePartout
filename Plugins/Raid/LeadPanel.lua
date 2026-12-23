-- LeadPanel.lua: the leader's ready check panel, the drawing alone (#205,
-- docs/RAID-HELPERS.md 13.1 and 13.3). LeadLive.lua hands it Lead.Read's answer,
-- LeadDemo.lua an invented raid's.
--
-- Two questions apart (the owner's mockup, 2026-12-22): who isn't ready, and what
-- is missing, by member then by buff. A header counts the ready. With nothing
-- to say, one green line. At the foot, how many have a flask, for information
-- alone (#FLASK). « Tous les joueurs » shows everyone by subgroup. The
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

Panel.PAD = 14
Panel.TOP = 72         -- the header: title, bar, counts and the gold line
Panel.SHORT = 42       -- the header once everyone answered ready: no bar, no counts
Panel.EDGE = 20        -- the room kept to the screen's edges
Panel.HEAD = 22        -- a section's title
Panel.SUB = 18         -- a smaller one
Panel.LINE = 20        -- a member's row
Panel.MOST = 15        -- a section's column, at most; two columns at most
Panel.ROWS = 10        -- a column of everyone's
Panel.ICON = 19        -- a missing buff on a row, each in its own column
Panel.NAME = 150       -- a name's width, at most
Panel.GAP = 18         -- between two columns
Panel.CELL = 62        -- a buff and its count
Panel.STRIP = 26       -- their height
Panel.FLASKS = 24      -- the flasks' line, above it
Panel.FOOT = 34        -- the button under it all
Panel.LEAST = 340      -- the panel's width, at least

local DECLINE, PENDING, READY = "UI-LFG-DeclineMark", "UI-LFG-PendingMark", "UI-LFG-ReadyMark"
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local LOOK = {
    ready = { mark = READY, color = COLORS.GREEN },
    notready = { mark = DECLINE, color = COLORS.RED },
    dead = { file = SKULL, color = COLORS.RED },
    waiting = { mark = PENDING, color = COLORS.ORANGE },
    none = { mark = PENDING, color = COLORS.ORANGE },
    late = { mark = PENDING, color = COLORS.GREY, grey = true },
    unknown = { mark = PENDING, color = COLORS.MIST, grey = true },
    offline = { mark = DECLINE, color = COLORS.GREY, grey = true },
}
-- A spell of each check, for its icon (Well Fed's for the food).
local SPELL = { fortitude = 10938, wild = 9885, intellect = 10157, blessing = 20217, food = 19705,
    flask = 17628 }                              -- Supreme Power's

local function icon(key)
    local ok, tex = pcall(C_Spell.GetSpellTexture, SPELL[key])
    return ok and tex or 134400                  -- INV_Misc_QuestionMark
end

local function capital(s) return (s:gsub("^%l", string.upper)) end

-- The words of a row in each list: its answer; in the preparation, and in
-- everyone's where the mark tells the answer, only that it can't be read: what
-- it lacks is in icons.
local SAYS = {
    attention = function(row) return paint(LOOK[row.kind].color, capital(L("LEAD_IS_" .. row.kind))) end,
    prep = function(row) return row.unread and paint(COLORS.MIST, capital(L("LEAD_UNREAD"))) or "" end,
    all = function(row) return row.unread and paint(COLORS.MIST, "?") or "" end,
}

local function classColor(m)
    local all = rawget(_G, "RAID_CLASS_COLORS")
    local c = type(all) == "table" and m.class and all[m.class]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

-- Lights the rows `pick` chooses, puts the others out; nil: none.
local function light(f, pick)
    for _, c in ipairs(f.cards) do c.glow:SetShown(pick ~= nil and c.data ~= nil and pick(c)) end
end

-- A member's hover: their tooltip, and their row lit in both lists.
local function tip(c)
    local row = c.data
    if not row then return end
    light(c.panel, function(other) return other.data == row end)
    GameTooltip:SetOwner(c, "ANCHOR_BOTTOM")
    GameTooltip:SetText(row.m.full or "?", 1, 0.82, 0)
    local color = LOOK[row.kind].color
    GameTooltip:AddLine(capital(L("LEAD_IS_" .. row.kind)), color[1], color[2], color[3])
    if row.kind == "dead" then
        color = LOOK[row.answer].color
        GameTooltip:AddLine(L("LEAD_ANSWER", L("LEAD_IS_" .. row.answer)), color[1], color[2], color[3])
    end
    if row.unread then GameTooltip:AddLine(L("LEAD_UNREAD_TIP"), COLORS.MIST[1], COLORS.MIST[2], COLORS.MIST[3], true) end
    for _, key in ipairs(row.missing) do
        GameTooltip:AddLine(L("LEAD_MISSING", L("RAID_REPORT_" .. key)), COLORS.RED[1], COLORS.RED[2], COLORS.RED[3])
    end
    GameTooltip:Show()
end

-- Who lacks a buff, in their class's colour, their rows lit in the preparation.
local function buffTip(c)
    local line = c.data
    if not line then return end
    local lacks = {}
    for _, row in ipairs(line.rows) do lacks[row] = true end
    light(c.panel, function(other) return other.list == "prep" and lacks[other.data] == true end)
    GameTooltip:SetOwner(c, "ANCHOR_BOTTOM")
    GameTooltip:SetText(L("RAID_REPORT_" .. line.key), 1, 0.82, 0)
    for _, row in ipairs(line.rows) do
        local name = row.m.full or "?"
        if row.m.group then name = name .. paint(COLORS.GREY, "  " .. L("MYBUFFS_GROUP", row.m.group)) end
        GameTooltip:AddLine(name, classColor(row.m))
    end
    GameTooltip:Show()
end

-- Who has no flask: a line for each subgroup, forty names being too many for one each.
local function flaskTip(c)
    local d = c.data
    if not d then return end
    local lacks, groups, order = {}, {}, {}
    for _, row in ipairs(d.rows) do
        lacks[row] = true
        local g = row.m.group or 0
        if not groups[g] then
            groups[g] = {}
            order[#order + 1] = g
        end
        table.insert(groups[g], paint({ classColor(row.m) }, row.m.label or "?"))
    end
    light(c.panel, function(other) return lacks[other.data] == true end)
    GameTooltip:SetOwner(c, "ANCHOR_BOTTOM")
    GameTooltip:SetText(#d.rows == 0 and d.unread == 0 and L("LEAD_FLASKS_ALL") or L("LEAD_FLASKS_NONE", #d.rows), 1, 0.82, 0)
    for _, g in ipairs(order) do
        local names = table.concat(groups[g], ", ")
        GameTooltip:AddLine(g > 0 and paint(COLORS.GREY, L("MYBUFFS_GROUP", g) .. "  ") .. names or names, 1, 1, 1, true)
    end
    if d.unread > 0 then GameTooltip:AddLine(L("LEAD_FLASKS_UNREAD_TIP", d.unread), COLORS.MIST[1], COLORS.MIST[2], COLORS.MIST[3], true) end
    GameTooltip:AddLine(L("LEAD_FLASKS_TIP"), COLORS.GREY[1], COLORS.GREY[2], COLORS.GREY[3], true)
    GameTooltip:Show()
end

-- A hovered part of the panel `f`: its tooltip and its lit rows go together.
local function hovered(c, f, show)
    c.panel = f
    Row.Hover(c, show)
    c:HookScript("OnLeave", function() light(f, nil) end)
    return c
end

local function makeRow(f)
    local c = CreateFrame("Frame", nil, f.body)
    c:SetHeight(Panel.LINE - 2)
    c.base = c:CreateTexture(nil, "BACKGROUND", nil, -1)      -- the glass's dark, set by the skin
    c.base:SetAllPoints()
    c.glow = c:CreateTexture(nil, "BACKGROUND")
    c.glow:SetAllPoints()
    c.glow:SetColorTexture(1, 0.82, 0, 0.22)
    c.glow:Hide()
    c.mark = c:CreateTexture(nil, "ARTWORK")
    c.mark:SetSize(16, 16)
    c.mark:SetPoint("LEFT", 2, 0)
    c.name = c:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    c.name:SetJustifyH("LEFT")
    c.name:SetWordWrap(false)
    c.group = c:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    c.text = c:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    c.text:SetWordWrap(false)
    c.icons = {}
    return hovered(c, f, tip)
end

-- What a row lacks: an icon each, from `x`, a buff always in the same column
-- (the buffs' strip's order), so the rows compare at a glance.
local function setIcons(c, row, buffs, x)
    for _, t in ipairs(c.icons) do t:Hide() end
    for i, b in ipairs(buffs) do
        for _, key in ipairs(row.missing) do
            if key == b.key then
                local t = c.icons[i]
                if not t then
                    for j = #c.icons + 1, i do
                        t = c:CreateTexture(nil, "ARTWORK")
                        t:SetSize(16, 16)
                        t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                        t:Hide()
                        c.icons[j] = t
                    end
                end
                t:SetTexture(icon(key))
                t:ClearAllPoints()
                t:SetPoint("LEFT", x + (i - 1) * Panel.ICON, 0)
                t:Show()
            end
        end
    end
end

-- An icon and its count, `size` the icon's.
local function makeCell(f, show, size)
    local c = CreateFrame("Frame", nil, f.body)
    c:SetSize(Panel.CELL - 4, size + 2)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(size, size)
    c.icon:SetPoint("LEFT", 2, 0)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.text = c:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    c.text:SetPoint("LEFT", size + 7, 0)
    return hovered(c, f, show)
end

local function counts(data)
    local parts = {}
    for _, kind in ipairs(Lead.KINDS) do
        local n = data.counts[kind]
        if n and kind ~= "ready" then
            parts[#parts + 1] = paint(LOOK[kind].color, n .. " " .. L((n > 1 and "LEAD_MANY_" or "LEAD_IS_") .. kind))
        end
    end
    return table.concat(parts, paint(COLORS.GREY, "  ·  "))
end

-- Lays a list of rows out from (x, y), `per` to a column, `list` naming its
-- words; a single column is `least` wide. Returns its width and height.
local function lay(f, rows, list, x, y, per, least)
    local at, name, said, grouped = f.used, 0, 0, false
    local left = list == "prep" and 4 or 22      -- past the mark
    local buffs = list == "attention" and {} or f.data.buffs
    for i, row in ipairs(rows) do
        local c = f.cards[at + i] or makeRow(f)
        f.cards[at + i], c.data, c.list = c, row, list
        local look = LOOK[row.kind]
        c.mark:SetShown(list ~= "prep")
        if look.file then c.mark:SetTexture(look.file) else c.mark:SetAtlas(look.mark) end
        c.mark:SetDesaturated(look.grey == true)
        c.name:SetWidth(0)
        c.name:SetText(row.m.label or "?")
        c.name:SetTextColor(classColor(row.m))
        c.group:SetText(row.m.group and L("MYBUFFS_GROUP", row.m.group) or "")
        c.text:SetText(SAYS[list](row))
        name = math.max(name, math.min(math.ceil(c.name:GetStringWidth()) + 2, Panel.NAME))
        said = math.max(said, math.ceil(c.text:GetStringWidth()))
        grouped = grouped or row.m.group ~= nil
    end
    local words = left + name + (grouped and 34 or 10)
    said = math.max(said, #buffs * Panel.ICON)
    local col = words + said + 6
    if least and #rows <= per then col = math.max(col, least) end
    for i = 1, #rows do
        local c = f.cards[at + i]
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", f, "TOPLEFT", x + math.floor((i - 1) / per) * (col + Panel.GAP), -y - (i - 1) % per * Panel.LINE)
        c:SetWidth(col)
        c.name:ClearAllPoints()
        c.name:SetPoint("LEFT", left, 0)
        c.name:SetWidth(name)
        c.group:ClearAllPoints()
        c.group:SetPoint("LEFT", left + name + 8, 0)
        c.text:ClearAllPoints()
        c.text:SetPoint("LEFT", words, 0)
        setIcons(c, rows[i], buffs, words)
        c:Show()
    end
    f.used = at + #rows
    return math.ceil(#rows / per) * (col + Panel.GAP) - Panel.GAP, math.min(#rows, per) * Panel.LINE
end

-- A section's rows: one column, or two of the same height; the rest counted.
local function section(f, rows, list, x, y, more, least)
    local shown = {}
    for i = 1, math.min(#rows, 2 * Panel.MOST) do shown[i] = rows[i] end
    local wide, high = lay(f, shown, list, x, y, #shown > Panel.MOST and math.ceil(#shown / 2) or Panel.MOST, least)
    more:SetShown(#rows > #shown)
    if #rows > #shown then
        more:SetText(L("LEAD_MORE", #rows - #shown))
        more:ClearAllPoints()
        more:SetPoint("TOPLEFT", f, "TOPLEFT", x + 4, -y - high - 3)
        high = high + Panel.SUB
    end
    return wide, high
end

-- A new panel on UIParent, hidden. `closed`: the cross or a right click. :Draw(data)
-- lays it out at its place (data.at: the hour of a check that's over).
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
        self.moving = false
        if x and y then                          -- in UIParent's units, whatever the panel's scale
            local s = self:GetScale()
            PP.db.raidLeadPos = { x = x * s, y = y * s }
        end
        self:Place()
    end
    f:SetScript("OnDragStop", drop)
    f:SetScript("OnMouseUp", function(self, button)      -- as the cross
        if button ~= "RightButton" or self.moving then return end
        self:Hide()
        closed()
    end)
    -- A result stays up unread: the screen changing under it refits it (Codex on #269).
    f:SetScript("OnEvent", function(self) self:Place() end)
    f:SetScript("OnShow", function(self) PP.API.RegisterEvents(self, { "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED" }) end)
    f:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        if self.moving then drop(self) end       -- gone in the middle of a drag
    end)
    local level = Row.Dress(f)
    f.body = CreateFrame("Frame", nil, f)
    f.body:SetAllPoints()
    f.body:SetFrameLevel(level)
    f.shade = f.body:CreateTexture(nil, "BACKGROUND")
    f.shade:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    f.shade:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    f.title = f.body:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", Panel.PAD, -Panel.PAD)
    f.ready = f.body:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    f.ready:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Panel.PAD - 22, -Panel.PAD)
    f.bar = CreateFrame("StatusBar", nil, f.body)
    f.bar:SetPoint("TOPLEFT", f, "TOPLEFT", Panel.PAD, -Panel.PAD - 21)
    f.bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Panel.PAD, -Panel.PAD - 21)
    f.bar:SetHeight(5)
    f.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    f.bar:SetStatusBarColor(COLORS.GREEN[1], COLORS.GREEN[2], COLORS.GREEN[3])
    f.bar.back = f.bar:CreateTexture(nil, "BACKGROUND")
    f.bar.back:SetAllPoints()
    f.bar.back:SetColorTexture(0, 0, 0, 0.6)
    f.counts = f.body:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    f.counts:SetPoint("TOPLEFT", f, "TOPLEFT", Panel.PAD, -Panel.PAD - 31)
    local function rule() return f.body:CreateTexture(nil, "BORDER") end
    f.line = rule()
    f.line:SetHeight(1)
    f.split, f.under = rule(), rule()            -- between the sections; above the buffs' strip
    f.split:SetWidth(1)
    f.under:SetHeight(1)
    local function head(font)
        return f.body:CreateFontString(nil, "ARTWORK", font or "GameFontNormal")
    end
    f.attention, f.prep = head(), head()
    f.byBuff = head("GameFontNormalSmall")
    f.moreAttention, f.morePrep = head("GameFontDisableSmall"), head("GameFontDisableSmall")
    f.fine = head("GameFontNormalLarge")
    f.fine:SetPoint("TOP", f, "TOP", 12, -Panel.SHORT - 4)
    f.fine:SetTextColor(COLORS.GREEN[1], COLORS.GREEN[2], COLORS.GREEN[3])
    f.mark = f.body:CreateTexture(nil, "ARTWORK")
    f.mark:SetSize(20, 20)
    f.mark:SetPoint("RIGHT", f.fine, "LEFT", -4, 0)
    f.mark:SetAtlas(READY)
    f.buffs = {}                                 -- the strip's cells
    f.flasks = makeCell(f, flaskTip, 18)
    f.close = CreateFrame("Button", nil, f.body, "UIPanelCloseButton")
    f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
    f.close:SetScript("OnClick", function()
        f:Hide()
        closed()
    end)
    f.view = CreateFrame("Button", nil, f.body, "UIPanelButtonTemplate")
    f.view:SetSize(170, 22)
    f.view:SetPoint("BOTTOM", f, "BOTTOM", 0, 9)
    f.view:SetScript("OnClick", function()
        Panel.all = not Panel.all                -- for the session
        f:Draw(f.data)
    end)
    f.cards = {}                                 -- the rows; the skin darkens each one's base

    -- Shrunk when the screen can't hold it, so no row is ever out of reach
    -- (Codex on #269), then put back at its place: an offset is in the panel's
    -- own scale. Not while it's dragged.
    function f.Place(self)
        if self.moving then return end
        local w, h = UIParent:GetWidth() - 2 * Panel.EDGE, UIParent:GetHeight() - 2 * Panel.EDGE
        local s = math.min(1, w / self:GetWidth(), h / self:GetHeight())
        self:SetScale(s)
        self:ClearAllPoints()
        local pos = PP.db.raidLeadPos
        if type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number" then
            self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x / s, pos.y / s)
        else                                     -- clear of the ready check's window and its panels
            self:SetPoint("TOPRIGHT", UIParent, "RIGHT", -40 / s, 220 / s)
        end
    end

    -- The two sections, side by side when both have something. Returns the width
    -- and height past the header.
    local function issues(self, data, top)
        local x, wide, high = Panel.PAD, 0, 0
        local att, prep = #data.attention > 0, #data.prep > 0
        self.attention:SetShown(att)
        self.moreAttention:SetShown(att)
        if att then
            self.attention:SetText(L("LEAD_ATTENTION", #data.attention))
            self.attention:SetPoint("TOPLEFT", self, "TOPLEFT", x, -top)
            local w, h = section(self, data.attention, "attention", x, top + Panel.HEAD, self.moreAttention)
            wide, high = math.max(w, math.ceil(self.attention:GetStringWidth())), Panel.HEAD + h
        end
        for _, part in ipairs({ self.prep, self.morePrep }) do part:SetShown(prep) end
        self.split:SetShown(att and prep)
        self.under:SetShown(#data.buffs > 0)
        self.byBuff:SetShown(#data.buffs > 0)
        if not prep then return wide, high end
        if att then
            x = x + wide + Panel.GAP + 1
            self.split:SetPoint("TOPLEFT", self, "TOPLEFT", x - Panel.GAP / 2, -top)
        end
        local y = top
        self.prep:SetText(L("LEAD_PREP", #data.prep))
        self.prep:ClearAllPoints()
        self.prep:SetPoint("TOPLEFT", self, "TOPLEFT", x, -y)
        y = y + Panel.HEAD
        local w, h = section(self, data.prep, "prep", x, y, self.morePrep, #data.buffs * Panel.CELL)
        w, y = math.max(w, math.ceil(self.prep:GetStringWidth()), #data.buffs * Panel.CELL), y + h
        if #data.buffs > 0 then
            self.under:ClearAllPoints()
            self.under:SetPoint("TOPLEFT", self, "TOPLEFT", x, -y - 5)
            self.under:SetWidth(w)
            self.byBuff:SetText(L("LEAD_PREP_BUFFS"))
            self.byBuff:ClearAllPoints()
            self.byBuff:SetPoint("TOPLEFT", self, "TOPLEFT", x, -y - 11)
            y = y + 11 + Panel.SUB
            for i, line in ipairs(data.buffs) do
                local c = self.buffs[i] or makeCell(self, buffTip, 22)
                self.buffs[i], c.data = c, line
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", self, "TOPLEFT", x + (i - 1) * Panel.CELL, -y)
                c.icon:SetTexture(icon(line.key))
                c.text:SetText("×" .. #line.rows)
                c:Show()
            end
            y = y + Panel.STRIP
        end
        high = math.max(high, y - top)
        self.split:SetHeight(high)
        return x + w - Panel.PAD, high
    end

    function f.Draw(self, data)
        self.data, self.used = data, 0
        local all = Panel.all
        local ready = data.counts.ready or 0
        local whole = ready == data.total        -- everyone answered ready: the short header
        local fine = not all and #data.attention + #data.prep == 0
        local top = whole and Panel.SHORT or Panel.TOP
        self.bar:SetShown(not whole)
        self.counts:SetShown(not whole)
        self.ready:SetShown(not fine)
        self.fine:SetShown(fine)
        self.mark:SetShown(fine)
        self.shade:SetHeight(top - 12)
        self.line:SetPoint("TOPLEFT", self, "TOPLEFT", Panel.PAD, -top + 7)
        self.line:SetPoint("TOPRIGHT", self, "TOPRIGHT", -Panel.PAD, -top + 7)
        for _, c in ipairs(self.buffs) do
            c.data = nil
            c:Hide()
        end
        self.view:SetText(all and L("LEAD_VIEW_SOME") or L("LEAD_VIEW_ALL", data.total))
        self.title:SetText(data.at and L("LEAD_RESULT", data.at) or L("LEAD_TITLE"))
        self.ready:SetText(L("LEAD_READY", ready, data.total))
        -- Green while the answers come; plain once all are in and something's left.
        local c = whole and { 1, 1, 1 } or COLORS.GREEN
        self.ready:SetTextColor(c[1], c[2], c[3])
        self.bar:SetMinMaxValues(0, math.max(1, data.total))
        self.bar:SetValue(ready)
        self.counts:SetText(counts(data))
        self.fine:SetText(L("LEAD_FINE", data.total))
        local width = math.max(Panel.LEAST, whole and 0 or math.ceil(self.counts:GetStringWidth()),
            math.ceil(self.title:GetStringWidth()) + math.ceil(self.ready:GetStringWidth()) + 60)
        local high = top + 28
        if fine or all then
            for _, part in ipairs({ self.attention, self.moreAttention, self.prep, self.morePrep, self.split,
                self.under, self.byBuff }) do part:Hide() end
        end
        if not fine then
            local w, h
            if all then w, h = lay(self, Lead.Roster(data), "all", Panel.PAD, top, Panel.ROWS)
            else w, h = issues(self, data, top) end
            width, high = math.max(width, w), top + h
        end
        local flasks = data.flasks
        self.flasks.data = flasks
        self.flasks:SetShown(flasks ~= nil)
        if flasks then
            self.flasks.icon:SetTexture(icon("flask"))
            self.flasks.text:SetText(L("LEAD_FLASKS", flasks.have, flasks.known)
                .. (flasks.unread > 0 and paint(COLORS.GREY, "  ·  " .. L("LEAD_FLASKS_UNREAD", flasks.unread)) or ""))
            local w = 27 + math.ceil(self.flasks.text:GetStringWidth())
            self.flasks:SetWidth(w)
            self.flasks:ClearAllPoints()
            self.flasks:SetPoint("TOPLEFT", self, "TOPLEFT", Panel.PAD, -high - 6)
            width, high = math.max(width, w), high + Panel.FLASKS + 2
        end
        for i = self.used + 1, #self.cards do
            self.cards[i].data = nil
            self.cards[i]:Hide()
        end
        Row.Skin(self)
        c = PP.Theme.Now() == "glass" and PP.Theme.Accent() or PP.Theme.GOLD
        self.split:SetColorTexture(c[1], c[2], c[3], 0.4)
        self.under:SetColorTexture(c[1], c[2], c[3], 0.4)
        self:SetSize(width + 2 * Panel.PAD, high + Panel.FOOT + 6)
        self:Place()
        -- The tooltip up follows what it's about, and the rows it lights.
        light(self, nil)
        local owner = GameTooltip:GetOwner()
        for show, list in pairs({ [tip] = self.cards, [buffTip] = self.buffs, [flaskTip] = { self.flasks } }) do
            for _, cell in ipairs(list) do
                if owner == cell then
                    if cell.data then show(cell) else GameTooltip:Hide() end
                end
            end
        end
    end
    return f
end
