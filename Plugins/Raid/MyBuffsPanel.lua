-- MyBuffsPanel.lua: the panel of who is missing the player's buffs, the drawing
-- alone (#198, docs/RAID-HELPERS.md 12.1 and 12.2). MyBuffsLive.lua hands it
-- MyBuffs.Read's answer at a ready check, MyBuffsDemo.lua an invented raid's.
--
-- A line per buff: its icon, its name, how many miss it and who, then who runs
-- out and who can't be read, in words, so it never rests on colour alone.
-- With everyone buffed, one green line. The dress is the consumables panel's.
-- Its lines take the mouse's hover for their tooltips; moved and hidden as the
-- consumables' (Row.Handle).

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local L = function(...) return PP.L(...) end
local Row = ns.ConsumablesRow
local paint, COLORS = Row.Paint, Row.COLORS

local Panel = {}
ns.MyBuffsPanel = Panel

Panel.PAD = 12
Panel.HEAD = 20        -- the title's height
Panel.LINE = 24        -- a buff's
Panel.ROOM = 520       -- a line's text, at most: past it, fewer names
Panel.MOST = 12        -- the names on a line, at most
local NAME_X = 28      -- past the icon

local function groups(tt, people, key, c)
    if #people == 0 then return end
    tt:AddLine(L(key, #people), c[1], c[2], c[3])
    local i = 1
    while i <= #people do                        -- a line per subgroup
        local group, names = people[i].group, {}
        while people[i] and people[i].group == group do
            names[#names + 1] = people[i].full or "?"
            i = i + 1
        end
        local text = table.concat(names, ", ")
        tt:AddLine(group and L("MYBUFFS_TIP_GROUP", group, text) or text, 1, 1, 1, true)
    end
end

local function tip(c)
    local d = c.data
    if not d then return end
    GameTooltip:SetOwner(c, "ANCHOR_BOTTOM")
    GameTooltip:SetText(L("RAID_REPORT_" .. d.key), 1, 0.82, 0)
    groups(GameTooltip, d.missing, "MYBUFFS_TIP_MISSING", COLORS.RED)
    groups(GameTooltip, d.soon, "MYBUFFS_TIP_SOON", COLORS.ORANGE)
    groups(GameTooltip, d.unknown, "MYBUFFS_TIP_UNKNOWN", COLORS.MIST)
    if #d.missing + #d.soon + #d.unknown == 0 then
        GameTooltip:AddLine(L("MYBUFFS_OK"), COLORS.GREEN[1], COLORS.GREEN[2], COLORS.GREEN[3])
    end
    GameTooltip:Show()
end

local function makeLine(parent)
    local c = CreateFrame("Frame", nil, parent)
    c:SetHeight(Panel.LINE - 2)
    c.base = c:CreateTexture(nil, "BACKGROUND", nil, -1)      -- the glass's dark, set by the skin
    c.base:SetAllPoints()
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(20, 20)
    c.icon:SetPoint("LEFT", 2, 0)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.name = c:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    c.name:SetPoint("LEFT", NAME_X, 0)
    c.name:SetWordWrap(false)
    c.text = c:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    c.text:SetWordWrap(false)
    return Row.Hover(c, tip)
end

-- A line's text with at most `most` names.
local function text(d, most)
    local parts = {}
    if #d.missing > 0 then
        parts[1] = paint(COLORS.RED, #d.missing) .. "  " .. ns.MyBuffs.Names(d.missing, most, L)
    end
    if #d.soon > 0 then parts[#parts + 1] = paint(COLORS.ORANGE, L("MYBUFFS_SOON", #d.soon)) end
    if #d.unknown > 0 then parts[#parts + 1] = paint(COLORS.MIST, L("MYBUFFS_UNKNOWN", #d.unknown)) end
    if #parts == 0 then return paint(COLORS.GREEN, L("MYBUFFS_OK")) end
    return table.concat(parts, paint(COLORS.GREY, "  ·  "))
end

local function icon(spell)
    local ok, tex = pcall(C_Spell.GetSpellTexture, spell)
    return ok and tex or 134400                  -- INV_Misc_QuestionMark
end

-- A new panel on `parent`, hidden. :Draw(data) lays it out; showing and placing
-- it are the caller's.
function Panel.New(parent)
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
    f.shade:SetHeight(Panel.PAD + Panel.HEAD - 2)
    f.title = f.body:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    f.title:SetPoint("TOP", f, "TOP", 0, -Panel.PAD)
    f.line = f.body:CreateTexture(nil, "BORDER")
    f.line:SetPoint("TOPLEFT", f, "TOPLEFT", Panel.PAD, -Panel.PAD - Panel.HEAD)
    f.line:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Panel.PAD, -Panel.PAD - Panel.HEAD)
    f.line:SetHeight(1)
    f.fine = f.body:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    f.fine:SetPoint("CENTER", 12, 0)
    f.fine:SetTextColor(COLORS.GREEN[1], COLORS.GREEN[2], COLORS.GREEN[3])
    f.mark = f.body:CreateTexture(nil, "ARTWORK")
    f.mark:SetSize(20, 20)
    f.mark:SetPoint("RIGHT", f.fine, "LEFT", -4, 0)
    f.mark:SetAtlas("UI-LFG-ReadyMark")
    f.cards = {}                                 -- the lines; the skin darkens each one's base

    function f.Draw(self, data)
        local n = data.fine and 0 or #data
        self.fine:SetShown(data.fine)
        self.mark:SetShown(data.fine)
        self.title:SetShown(not data.fine)
        self.line:SetShown(not data.fine)
        local width, high
        if data.fine then
            self.fine:SetText(L("MYBUFFS_FINE"))
            width, high = math.ceil(self.fine:GetStringWidth()) + 48, Panel.HEAD + 20
        else
            self.title:SetText(L("MYBUFFS_TITLE"))
            width, high = math.ceil(self.title:GetStringWidth()), Panel.PAD + Panel.HEAD + 6
        end
        local names = 0
        for i = 1, n do
            local c = self.cards[i] or makeLine(self.body)
            self.cards[i], c.data = c, data[i]
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", self, "TOPLEFT", Panel.PAD, -high)
            c:SetPoint("TOPRIGHT", self, "TOPRIGHT", -Panel.PAD, -high)
            c.icon:SetTexture(icon(data[i].spell))
            c.name:SetText(L("RAID_REPORT_" .. data[i].key))
            names = math.max(names, math.ceil(c.name:GetStringWidth()))
            c:Show()
            high = high + Panel.LINE
        end
        for i = 1, n do                          -- the texts in one column, past the longest name
            local c = self.cards[i]
            c.text:ClearAllPoints()
            c.text:SetPoint("LEFT", c, "LEFT", NAME_X + names + 14, 0)
            for most = math.min(#data[i].missing, Panel.MOST), 0, -1 do
                c.text:SetText(text(data[i], math.max(most, 1)))
                if c.text:GetStringWidth() <= Panel.ROOM then break end
            end
            width = math.max(width, NAME_X + names + 14 + math.ceil(c.text:GetStringWidth()) + 6)
        end
        for i = n + 1, #self.cards do
            self.cards[i].data = nil
            self.cards[i]:Hide()
        end
        Row.Skin(self)
        self:SetSize(width + 2 * Panel.PAD, high + (n > 0 and Panel.PAD - 2 or 0))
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
