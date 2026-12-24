-- ProgressPanel.lua: the raid progress (#165, docs/PROGRESS-TAB.md), the
-- directory panel's third view: a card per raid (bosses killed, the ranks), a
-- table for the raid picked (the guild, then each team, a square per boss) and
-- the source. Drawn from Progress.Build on each Annuaire.Refresh while it
-- shows; built on the first visit; no event, no timer.
--
-- It fits both hosts without scrolling: the guild window leaves 626 x 333.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Directory, Progress, Annuaire = PP.Directory, PP.Progress, PP.Annuaire
local L = PP.L
local Panel = {}
PP.ProgressPanel = Panel

Panel.PAD = 8
Panel.CARD_H, Panel.HEAD_H, Panel.FOOT_H = 74, 18, 22
Panel.ROW_MIN, Panel.ROW_MAX = 22, 30
Panel.NAME_W, Panel.SQUARES_W, Panel.COUNT_W = 90, 262, 50
Panel.SQUARE, Panel.SQUARE_MIN, Panel.SQUARE_GAP = 14, 8, 2
Panel.COPY_W, Panel.COPY_H = 400, 124
-- Warcraft Logs' emblem, unedited as its owner asks: never tinted nor cropped.
Panel.LOGO = "Interface\\AddOns\\ParsePartout\\Media\\WarcraftLogs"
local BAR = "Interface\\TargetingFrame\\UI-StatusBar"
local GAP = 8
local GUILD_COLOR = { 0.91, 0.72, 0.23 }        -- the key's gold

local frame, cards, head, rows, source, link, copy
local picked                    -- the raid clicked, by its Warcraft Logs id, for the session

function Panel.On()
    return PP.db ~= nil and PP.db.progress ~= false and PP.Armory.Progress() ~= nil
end

-- The view's name with the emblem before it: the tab's and the menu's.
function Panel.Label() return "|T" .. Panel.LOGO .. ":16:16|t " .. L("TAB_PROGRESS") end

local function raidName(id) return Progress.RaidName(id, PP.Locale.Current()) or L("PROGRESS_RAID", id) end
local function bossName(id) return Progress.BossName(id, PP.Locale.Current()) or L("PROGRESS_BOSS", id) end
local function percent(best) return best > 0 and math.max(1, math.floor(best + 0.5)) or 0 end

local function rankText(key, rank)
    local hex = Progress.COLORS[rank[2]]
    local text = tostring(rank[1])
    return L("PROGRESS_" .. key, hex and ("|cff" .. hex .. text .. "|r") or text)
end

--------------------------------------------------------------------------------
-- The address to copy: an addon can't open a browser
--------------------------------------------------------------------------------

-- A box of our own, never a StaticPopup: an addon's use of that shared pool
-- taints it, and the player's Quit then fails at ForceQuit() (measured on
-- 1.60.1.70205; Codex on #299). A child of the view: it goes with it.
local function closeCopy()
    if copy then copy:Hide() end
end

local function buildCopy()
    copy = CreateFrame("Frame", nil, frame)
    copy:Hide()
    copy:SetFrameStrata("DIALOG")
    copy:SetSize(Panel.COPY_W, Panel.COPY_H)
    copy:SetPoint("CENTER", frame, "CENTER", 0, 0)
    copy:EnableMouse(true)              -- nothing under it is clicked through it
    local edge = copy:CreateTexture(nil, "BACKGROUND", nil, 0)
    edge:SetAllPoints(copy)
    edge:SetColorTexture(unpack(GUILD_COLOR))
    local bg = copy:CreateTexture(nil, "BACKGROUND", nil, 1)
    bg:SetPoint("TOPLEFT", copy, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", copy, "BOTTOMRIGHT", -1, 1)
    bg:SetColorTexture(0.07, 0.07, 0.08, 1)
    copy.text = Annuaire.Font(copy, "GameFontHighlight", "CENTER")
    copy.text:SetWordWrap(true)
    copy.text:SetPoint("TOPLEFT", copy, "TOPLEFT", 16, -14)
    copy.text:SetPoint("TOPRIGHT", copy, "TOPRIGHT", -16, -14)
    copy.box = CreateFrame("EditBox", nil, copy, "InputBoxTemplate")
    copy.box:SetAutoFocus(false)
    copy.box:SetHeight(20)
    copy.box:SetPoint("BOTTOMLEFT", copy, "BOTTOMLEFT", 22, 44)
    copy.box:SetPoint("BOTTOMRIGHT", copy, "BOTTOMRIGHT", -16, 44)
    copy.box:SetScript("OnEnterPressed", closeCopy)
    copy.box:SetScript("OnEscapePressed", closeCopy)
    copy.close = CreateFrame("Button", nil, copy, "UIPanelButtonTemplate")
    copy.close:SetSize(110, 22)
    copy.close:SetPoint("BOTTOM", copy, "BOTTOM", 0, 12)
    copy.close:SetScript("OnClick", closeCopy)
end

function Panel.Copy(url)
    if not copy then buildCopy() end
    copy.text:SetText(L("PROGRESS_COPY"))
    copy.close:SetText(CLOSE or "OK")
    copy:Show()
    copy.box:SetText(url)
    copy.box:SetFocus()
    copy.box:HighlightText()
end

--------------------------------------------------------------------------------
-- The pieces
--------------------------------------------------------------------------------

local function tooltip(b, lines)
    b:SetScript("OnEnter", function(self)
        local list = lines(self)
        if not list then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(list[1], 1, 1, 1)
        for i = 2, #list do GameTooltip:AddLine(list[i], nil, nil, nil, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
end

local function highlight(b)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b)
    hl:SetTexture(Annuaire.ART.highlight)
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.5)
end

local function put(b, x, y, w, h)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
    b:SetSize(w, h)
end

local function text(parent, template, justify)
    local fs = Annuaire.Font(parent, template, justify)
    fs:SetWordWrap(false)
    return fs
end

local function newCard()
    local c = CreateFrame("Button", nil, frame)
    c.edge = c:CreateTexture(nil, "BACKGROUND", nil, 0)
    c.edge:SetAllPoints(c)
    c.bg = c:CreateTexture(nil, "BACKGROUND", nil, 1)
    c.bg:SetPoint("TOPLEFT", c, "TOPLEFT", 1, -1)
    c.bg:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -1, 1)
    c.bg:SetColorTexture(0.07, 0.07, 0.08, 1)
    highlight(c)
    c.name = text(c, "GameFontNormalSmall", "LEFT")        -- « Les profondeurs des Saisons » beside its count
    c.name:SetPoint("TOPLEFT", c, "TOPLEFT", 8, -6)
    c.count = text(c, "GameFontHighlightSmall", "RIGHT")
    c.count:SetPoint("TOPRIGHT", c, "TOPRIGHT", -8, -6)
    c.name:SetPoint("RIGHT", c.count, "LEFT", -6, 0)
    c.track = c:CreateTexture(nil, "ARTWORK", nil, 0)
    c.track:SetPoint("TOPLEFT", c, "TOPLEFT", 8, -23)
    c.track:SetPoint("TOPRIGHT", c, "TOPRIGHT", -8, -23)
    c.track:SetHeight(6)
    c.track:SetColorTexture(1, 1, 1, 0.08)
    c.bar = c:CreateTexture(nil, "ARTWORK", nil, 1)
    c.bar:SetPoint("TOPLEFT", c.track, "TOPLEFT", 0, 0)
    c.bar:SetTexture(BAR)
    c.bar:SetVertexColor(unpack(GUILD_COLOR))
    c.world = text(c, "GameFontHighlightLarge", "LEFT")
    c.world:SetPoint("TOPLEFT", c, "TOPLEFT", 8, -34)
    c.world:SetPoint("RIGHT", c, "RIGHT", -8, 0)
    c.under = text(c, "GameFontHighlightSmall", "LEFT")
    c.under:SetPoint("TOPLEFT", c, "TOPLEFT", 8, -55)
    c.under:SetPoint("RIGHT", c, "RIGHT", -8, 0)
    c:SetScript("OnClick", function(self)
        picked = self.id
        Annuaire.Refresh()
    end)
    tooltip(c, function(self) return { raidName(self.id), L("PROGRESS_CARD_TIP") } end)
    return c
end

-- What a boss's square says.
local function squareLines(b)
    local s = b.square
    if not s then return nil end
    local out = { bossName(s.boss) }
    if s.kill then out[2] = L("PROGRESS_KILLED_ON", PP.Armory.DateText(s.kill))
    elseif s.state == "killed" then out[2] = L("PROGRESS_KILLED")
    elseif s.state == "tried" then
        out[2] = L("PROGRESS_TRIED", percent(s.best), s.pulls)
        out[3] = L("PROGRESS_TRIED_TIP")
    else out[2] = L("PROGRESS_NOT_KILLED", PP.Armory.DateText(b.at)) end
    return out
end

local function newSquare()
    local b = CreateFrame("Frame", nil, frame)
    b:EnableMouse(true)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetAllPoints(b)
    tooltip(b, squareLines)
    return b
end

local function newRow()
    local r = { squares = {} }
    r.stripe = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    r.stripe:SetTexture(Annuaire.ART.stripe)
    r.stripe:SetTexCoord(unpack(Annuaire.ART.stripeCoords))
    r.name = CreateFrame("Button", nil, frame)
    highlight(r.name)
    r.name.text = text(r.name, "GameFontHighlight", "LEFT")
    r.name.text:SetPoint("LEFT", r.name, "LEFT", 4, 0)
    r.name.text:SetPoint("RIGHT", r.name, "RIGHT", -2, 0)
    r.name:SetScript("OnClick", function(self) if self.url then Panel.Copy(self.url) end end)
    tooltip(r.name, function(self) return self.url and { self.label, L("PROGRESS_TEAM_LINK") } end)
    r.none = text(frame, "GameFontDisable", "LEFT")
    r.count = text(frame, "GameFontHighlight", "CENTER")
    r.trying = CreateFrame("Frame", nil, frame)
    r.trying:EnableMouse(true)
    r.trying.text = text(r.trying, "GameFontHighlightSmall", "LEFT")
    r.trying.text:SetPoint("LEFT", r.trying, "LEFT", 4, 0)
    r.trying.text:SetPoint("RIGHT", r.trying, "RIGHT", -4, 0)
    tooltip(r.trying, squareLines)
    return r
end

local function hideOwnTip()
    local owner = GameTooltip:GetOwner()
    local up = owner
    while up and up.GetParent do
        if up == frame then return GameTooltip:Hide() end
        up = up:GetParent()
    end
end

local function build(host)
    frame = CreateFrame("Frame", nil, host)
    frame:Hide()
    frame:SetPoint("TOPLEFT", host, "TOPLEFT", 4, -Annuaire.CONTROLS_Y)
    frame:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -4, Annuaire.FOOTER_H)
    -- Hidden with its view or its window: nothing of it stays on screen.
    frame:SetScript("OnHide", function() hideOwnTip(); closeCopy() end)
    cards, rows = {}, {}
    head = { name = CreateFrame("Frame", nil, frame), bosses = text(frame, "GameFontNormalSmall", "LEFT"),
             trying = text(frame, "GameFontNormalSmall", "LEFT") }
    head.name:EnableMouse(true)
    head.name.text = text(head.name, "GameFontNormalSmall", "LEFT")
    head.name.text:SetPoint("LEFT", head.name, "LEFT", 4, 0)
    tooltip(head.name, function()
        return { L("PROGRESS_TEAM"), L("PROGRESS_TEAM_TIP"), L("PROGRESS_GUILD_TIP") }
    end)
    for i = 1, #Directory.TEAMS + 1 do rows[i] = newRow() end
    source = text(frame, "GameFontDisableSmall", "LEFT")
    source:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", Panel.PAD + 4, 5)
    link = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    link:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -Panel.PAD, 0)
    link:SetScript("OnClick", function() Panel.Copy(Progress.GuildUrl()) end)
end

-- The sizes for a frame w x h and a raid of n bosses: the rows take the spare
-- height (22 to 30); the squares narrow past 16 bosses, and past what 8 px
-- allows there are none, the count alone.
function Panel.Sizes(w, h, n)
    local s = { inner = w - 2 * Panel.PAD }
    local lines = #Directory.TEAMS + 1
    local fixed = Panel.CARD_H + Panel.HEAD_H + Panel.FOOT_H + 3 * GAP
    s.row = math.max(Panel.ROW_MIN, math.min(Panel.ROW_MAX, math.floor((h - fixed) / lines)))
    s.height = fixed + lines * s.row
    s.square = math.min(Panel.SQUARE, math.floor((Panel.SQUARES_W + Panel.SQUARE_GAP) / n) - Panel.SQUARE_GAP)
    if s.square < Panel.SQUARE_MIN then s.square = nil end
    s.trying = s.inner - Panel.NAME_W - Panel.SQUARES_W - Panel.COUNT_W
    return s
end

local function drawCards(data, s)
    local n = #data.cards
    local w = math.floor((s.inner - (n - 1) * GAP) / n)
    for i, d in ipairs(data.cards) do
        local c = cards[i] or newCard()
        cards[i] = c
        c.id = d.id
        put(c, Panel.PAD + (i - 1) * (w + GAP), 0, w, Panel.CARD_H)
        if d.id == data.zone then c.edge:SetColorTexture(1, 0.82, 0, 0.9) else c.edge:SetColorTexture(1, 1, 1, 0.15) end
        c.name:SetText(raidName(d.id))
        c.count:SetText(d.killed .. "/" .. d.total)
        c.bar:SetSize(math.max(1, (w - 16) * d.killed / d.total), 6)
        c.bar:SetShown(d.killed > 0)
        c.world:SetText(d.world and rankText("WORLD", d.world) or "")
        local under = {}
        if d.region then under[#under + 1] = rankText("REGION", d.region) end
        if d.server then under[#under + 1] = rankText("SERVER", d.server) end
        c.under:SetText(table.concat(under, "    "))
        c:Show()
    end
    for i = n + 1, #cards do cards[i]:Hide() end
end

local STATE_ALPHA = { killed = 1, tried = 0.4 }
local function drawRow(r, d, data, s, y, odd)
    local color = d.guild and GUILD_COLOR or Directory.TEAM[d.team].text or Directory.TEAM[d.team].color
    r.stripe:ClearAllPoints()
    r.stripe:SetPoint("TOPLEFT", frame, "TOPLEFT", Panel.PAD, -y)
    r.stripe:SetSize(s.inner, s.row)
    r.stripe:SetShown(odd)
    put(r.name, Panel.PAD, y, Panel.NAME_W, s.row)
    r.name.label = d.guild and L("PROGRESS_GUILD") or Annuaire.TeamText(d.team)
    r.name.text:SetText(d.guild and ("|cffe8b83a" .. r.name.label .. "|r") or r.name.label)
    r.name.url = d.id and Progress.TeamUrl(d.id, data.zone) or nil
    r.name:SetEnabled(r.name.url ~= nil)
    local x = Panel.PAD + Panel.NAME_W
    put(r.none, x, y, Panel.SQUARES_W, s.row)
    r.none:SetText(d.none and L("PROGRESS_NO_LOG") or "")
    for i = 1, math.max(#d.squares, #r.squares) do
        local sq, b = d.squares[i], r.squares[i]
        if sq and s.square then
            if not b then b = newSquare(); r.squares[i] = b end
            b.square, b.at = sq, data.at
            put(b, x + (i - 1) * (s.square + Panel.SQUARE_GAP), y + (s.row - Panel.SQUARE) / 2, s.square, Panel.SQUARE)
            local a = STATE_ALPHA[sq.state]
            if a then b.tex:SetColorTexture(color[1], color[2], color[3], a) else b.tex:SetColorTexture(1, 1, 1, 0.1) end
            b:Show()
        elseif b then b:Hide() end
    end
    put(r.count, x + Panel.SQUARES_W, y, Panel.COUNT_W, s.row)
    r.count:SetText(not d.none and (d.killed .. "/" .. d.total) or "")
    put(r.trying, x + Panel.SQUARES_W + Panel.COUNT_W, y, s.trying, s.row)
    r.trying.square, r.trying.at = d.trying, data.at
    r.trying.text:SetText(d.trying and L("PROGRESS_TRYING", bossName(d.trying.boss), percent(d.trying.best), d.trying.pulls) or "")
end

function Panel.Hide()
    if frame then frame:Hide() end
end

-- Draws the view over the directory's list. Shown only while Panel.On().
function Panel.Show(host)
    local p = PP.Armory.Progress()
    if not p then return Panel.Hide() end
    if not frame then build(host) end
    frame:SetFrameLevel(host:GetFrameLevel() + 2)
    frame:Show()
    local data = Progress.Build(p, picked)
    local s = Panel.Sizes(frame:GetWidth() or 0, frame:GetHeight() or 0, data.rows[1].total)
    drawCards(data, s)
    local y = Panel.CARD_H + GAP
    put(head.name, Panel.PAD, y, Panel.NAME_W, Panel.HEAD_H)
    head.name.text:SetText(L("PROGRESS_TEAM"))
    put(head.bosses, Panel.PAD + Panel.NAME_W, y, Panel.SQUARES_W, Panel.HEAD_H)
    head.bosses:SetText(L("PROGRESS_BOSSES"))
    put(head.trying, Panel.PAD + s.inner - s.trying + 4, y, s.trying - 4, Panel.HEAD_H)
    head.trying:SetText(L("PROGRESS_LAST_TRIED"))
    y = y + Panel.HEAD_H
    for i, d in ipairs(data.rows) do
        drawRow(rows[i], d, data, s, y, i % 2 == 1)
        y = y + s.row
    end
    local read = L("PROGRESS_SOURCE", PP.Armory.DateText(data.at))
    source:SetText(time() - data.at > PP.Armory.STALE and ("|cffff9933" .. read .. "|r") or read)
    link:SetText("|T" .. Panel.LOGO .. ":14:14|t " .. L("PROGRESS_LINK"))
    local label = link:GetFontString()
    link:SetSize((label and label:GetUnboundedStringWidth() or 160) + 28, Panel.FOOT_H)
    -- Hovered through a redraw: its tooltip follows.
    local owner = GameTooltip:GetOwner()
    if owner and owner.GetParent and owner:GetParent() == frame then
        if owner:IsShown() then
            GameTooltip:Hide()
            owner:GetScript("OnEnter")(owner)
        else GameTooltip:Hide() end
    end
end

Panel._test = {
    frame = function() return frame end,
    parts = function() return { cards = cards, head = head, rows = rows, source = source, link = link, copy = copy } end,
    reset = function() frame, copy, picked = nil, nil, nil end,
}
