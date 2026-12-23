-- OverviewPanel.lua: the Aperçu (#294, docs/APERCU.md), the directory panel's
-- second view: a line of totals, one table (a row per class, a column per
-- team) and the professions. A click on a count shows who, in the list
-- (Annuaire.ShowWho). Drawn from Overview.Build on each Annuaire.Refresh while
-- it shows; built on the first visit; no event, no timer.
--
-- It fits both hosts without scrolling: the guild window leaves 626 x 333.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API, Directory, Overview, Annuaire = PP.API, PP.Directory, PP.Overview, PP.Annuaire
local L = PP.L
local Panel = {}
PP.OverviewPanel = Panel

Panel.PAD = 8
Panel.SUMMARY_H, Panel.HEAD_H, Panel.PROF_H = 20, 20, 20
Panel.ROW_MIN, Panel.ROW_MAX = 18, 30
Panel.CLASS_W, Panel.COUNT_W, Panel.TEAM_W, Panel.BAR_MIN = 120, 40, 52, 40
Panel.BAR = "Interface\\TargetingFrame\\UI-StatusBar"
local GAP = 8                       -- between the three blocks (three of them, 24 in all)
local DASH = "|cff606060\226\128\147|r"

local frame, summary, capBox, notice, profTitle, profNote
local head, rows, total, profs      -- cells: see cell()

-- What a selection is called: "Mage · Parse Orange", "Alchimie", "Joueurs".
local function className(token)
    local names = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
    local name = type(names) == "table" and names[token]
    return type(name) == "string" and name or token
end
local function profName(id, data)
    return data and data.profNames[id] or API.SkillLineName(id) or "?"
end
function Panel.Label(what, data)
    if what.prof then return Annuaire.Esc(profName(what.prof, data)) end
    local parts = {}
    if what.class then parts[#parts + 1] = className(what.class) end
    if what.team then parts[#parts + 1] = L("SECTION_" .. what.team) end
    if #parts == 0 then parts[1] = L("OVERVIEW_PLAYERS") end
    if what.level then parts[#parts + 1] = L("OVERVIEW_AT_CAP", what.level) end
    return table.concat(parts, " · ")
end

local function classColor(token)
    local colors = rawget(_G, "RAID_CLASS_COLORS")
    local c = type(colors) == "table" and colors[token]
    if type(c) ~= "table" then return 0.8, 0.8, 0.8, "ffcccccc" end
    return c.r or 0.8, c.g or 0.8, c.b or 0.8, c.colorStr or "ffcccccc"
end

-- A place that may be clicked: `what` is its selection, `n` its count (zero:
-- not clickable), `tip` its tooltip's lines.
local function cell(justify)
    local b = CreateFrame("Button", nil, frame)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b)
    hl:SetTexture(Annuaire.ART.highlight)
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.5)
    b.text = Annuaire.Font(b, "GameFontHighlightSmall", justify or "CENTER")
    b.text:SetPoint("LEFT", b, "LEFT", 2, 0)
    b.text:SetPoint("RIGHT", b, "RIGHT", -2, 0)
    b.text:SetWordWrap(false)
    b:SetScript("OnClick", function(self)
        if self.what and self.n and self.n > 0 then Annuaire.ShowWho(self.what) end
    end)
    b:SetScript("OnEnter", function(self)
        if not self.what then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L("OVERVIEW_WHO", self.label or "", self.n or 0), 1, 1, 1)
        for _, line in ipairs(self.tip or {}) do GameTooltip:AddLine(line, nil, nil, nil, true) end
        if self.n and self.n > 0 then GameTooltip:AddLine(L("OVERVIEW_CLICK"), 0.5, 0.8, 1, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
    return b
end

local function fill(b, what, n, data, text)
    b.what, b.n, b.label, b.tip = what, n, Panel.Label(what, data), nil
    b.text:SetText(text or (n > 0 and tostring(n) or DASH))
    b:SetEnabled(n > 0)
    if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
end

local function put(b, x, y, w, h)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
    b:SetSize(w, h)
end

-- One line of the table: the name (a class's with its icon and bar), the
-- guild's count, a cell a team.
local function tableRow(token)
    local r = { token = token, name = cell("LEFT"), count = cell(), teams = {} }
    if token then
        r.stripe = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        r.stripe:SetTexture(Annuaire.ART.stripe)
        r.stripe:SetTexCoord(unpack(Annuaire.ART.stripeCoords))
        r.icon = r.name:CreateTexture(nil, "ARTWORK")
        r.icon:SetTexture(Annuaire.ART.classes)
        r.icon:SetSize(14, 14)
        r.icon:SetPoint("LEFT", r.name, "LEFT", 4, 0)
        r.name.text:ClearAllPoints()
        r.name.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.name.text:SetWidth(Panel.CLASS_W - 28)
        r.bar = r.name:CreateTexture(nil, "ARTWORK")
        r.bar:SetTexture(Panel.BAR)
    end
    for _, t in ipairs(Directory.TEAMS) do r.teams[t.key] = cell() end
    return r
end

local function build(host)
    frame = CreateFrame("Frame", nil, host)
    frame:Hide()
    frame:SetPoint("TOPLEFT", host, "TOPLEFT", 4, -Annuaire.CONTROLS_Y)
    frame:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -4, Annuaire.FOOTER_H)
    summary = Annuaire.Font(frame, "GameFontHighlight", "LEFT")
    summary:SetPoint("TOPLEFT", frame, "TOPLEFT", Panel.PAD + 4, -3)
    summary:SetWordWrap(false)
    capBox = API.SafeFrame("CheckButton", frame, "UICheckButtonTemplate", "text")
    capBox:SetSize(22, 22)
    capBox:SetScript("OnClick", function(self) Annuaire.SetOverviewCap(self:GetChecked() == true) end)
    summary:SetPoint("RIGHT", capBox, "LEFT", -8, 0)
    notice = Annuaire.Font(frame, "GameFontDisable", "CENTER")
    notice:SetPoint("LEFT", frame, "LEFT", 20, 0)
    notice:SetPoint("RIGHT", frame, "RIGHT", -20, 0)
    head, rows, profs = tableRow(), {}, {}
    for i, token in ipairs(Overview.CLASSES) do rows[i] = tableRow(token) end
    total = tableRow()
    total.line = frame:CreateTexture(nil, "ARTWORK")
    total.line:SetColorTexture(1, 0.82, 0, 0.35)
    profTitle = Annuaire.Font(frame, "GameFontNormal", "LEFT")
    profNote = Annuaire.Font(frame, "GameFontDisableSmall", "RIGHT")
    for i, id in ipairs(Overview.PROFS) do
        local b = cell("LEFT")
        b.id = id
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(14, 14)
        b.icon:SetPoint("LEFT", b, "LEFT", 4, 0)
        b.icon:SetTexture(Annuaire.ProfIcon(id))
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.count = Annuaire.Font(b, "GameFontHighlightSmall", "RIGHT")
        b.count:SetPoint("RIGHT", b, "RIGHT", -14, 0)
        b.text:ClearAllPoints()
        b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
        b.text:SetPoint("RIGHT", b.count, "LEFT", -6, 0)
        profs[i] = b
    end
end

-- The sizes for a frame w x h: the table's rows take the spare height (18 to
-- 30), the bar the spare width.
function Panel.Sizes(w, h)
    local s = { inner = w - 2 * Panel.PAD }
    s.bar = math.max(Panel.BAR_MIN,
        s.inner - Panel.CLASS_W - Panel.COUNT_W - #Directory.TEAMS * Panel.TEAM_W)
    local lines = #Overview.CLASSES + 1
    local fixed = Panel.SUMMARY_H + Panel.HEAD_H + 18 + 3 * Panel.PROF_H + 3 * GAP
    s.row = math.max(Panel.ROW_MIN, math.min(Panel.ROW_MAX, math.floor((h - fixed) / lines)))
    s.height = fixed + lines * s.row
    s.prof = math.floor(s.inner / 3)
    return s
end

local function layOut(s, max, guild)
    local x0, y = Panel.PAD, Panel.SUMMARY_H + GAP
    local nameW = Panel.CLASS_W + s.bar
    local function line(r, h)
        put(r.name, x0, y, nameW, h)
        put(r.count, x0 + nameW, y, Panel.COUNT_W, h)
        local x = x0 + nameW + Panel.COUNT_W
        for _, t in ipairs(Directory.TEAMS) do
            put(r.teams[t.key], x, y, Panel.TEAM_W, h)
            x = x + Panel.TEAM_W
        end
        y = y + h
    end
    line(head, Panel.HEAD_H)
    for i, r in ipairs(rows) do
        r.stripe:ClearAllPoints()
        r.stripe:SetPoint("TOPLEFT", frame, "TOPLEFT", x0, -y)
        r.stripe:SetSize(s.inner, s.row)
        r.stripe:SetShown(i % 2 == 1)
        local n = guild and guild.classes[r.token] or 0
        r.bar:ClearAllPoints()
        r.bar:SetPoint("LEFT", r.name, "LEFT", Panel.CLASS_W, 0)
        r.bar:SetSize(max > 0 and math.max(1, (s.bar - 8) * n / max) or 1, s.row - 8)
        r.bar:SetShown(n > 0)
        line(r, s.row)
    end
    total.line:ClearAllPoints()
    total.line:SetPoint("TOPLEFT", frame, "TOPLEFT", x0, -y)
    total.line:SetSize(s.inner, 1)
    line(total, s.row)
    y = y + GAP
    profTitle:ClearAllPoints()
    profTitle:SetPoint("TOPLEFT", frame, "TOPLEFT", x0 + 4, -y)
    profNote:ClearAllPoints()
    profNote:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -x0 - 4, -y)
    y = y + 18
    for i, b in ipairs(profs) do
        local col, r = (i - 1) % 3, math.floor((i - 1) / 3)
        put(b, x0 + col * s.prof, y + r * Panel.PROF_H, s.prof, Panel.PROF_H)
    end
end

-- Hidden (the list's turn); its tooltip goes with it.
function Panel.Hide()
    if frame then frame:Hide() end
end

-- The cell the tooltip is on, or nil.
local function tipCell()
    local owner = GameTooltip:GetOwner()
    return owner and owner.GetParent and owner:GetParent() == frame and owner or nil
end
local function hideOwnTip()
    if tipCell() then GameTooltip:Hide() end
end

-- Draws the view over the directory's list, for a model, or `why` there is
-- none (the list's own notice). `capOnly`: the table counts the level cap only.
function Panel.Show(host, model, cap, why, capOnly)
    if not frame then
        build(host)
        frame:SetScript("OnHide", hideOwnTip)
    end
    frame:SetFrameLevel(host:GetFrameLevel() + 2)
    frame:Show()
    local data = model and Overview.Build(model, cap, capOnly)
    local level = capOnly and cap or nil         -- in each selection of the table
    local parts = { head.name, head.count, total.name, total.count, total.line, profTitle, profNote, summary, capBox }
    for _, r in ipairs({ head, total }) do for _, b in pairs(r.teams) do parts[#parts + 1] = b end end
    for _, r in ipairs(rows) do
        parts[#parts + 1], parts[#parts + 2] = r.name, r.count
        for _, b in pairs(r.teams) do parts[#parts + 1] = b end
        if not data then r.stripe:Hide() end
    end
    for _, b in ipairs(profs) do parts[#parts + 1] = b end
    for _, part in ipairs(parts) do part:SetShown(data ~= nil) end
    notice:SetText(not data and why or "")
    notice:SetShown(not data)
    if not data then return hideOwnTip() end

    local g = data.guild
    layOut(Panel.Sizes(frame:GetWidth() or 0, frame:GetHeight() or 0), data.max, g)
    local function gold(v) return "|cffffd100" .. tostring(v or "\226\128\147") .. "|r" end
    summary:SetText(L("OVERVIEW_SUMMARY", gold(data.online), cap, gold(data.capped), gold(data.average)))
    capBox.text:SetText(L("FILTER_CAP", cap))
    capBox:SetChecked(capOnly == true)
    capBox:ClearAllPoints()
    capBox:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -Panel.PAD - (capBox.text:GetUnboundedStringWidth() or 0) - 4, 1)

    -- The header's names are the columns' own selections, as their totals are.
    head.name.what, head.name.n = nil, nil
    head.name.text:SetText("|cffffd100" .. L("OVERVIEW_CLASS") .. "|r")
    head.name:SetEnabled(false)
    fill(head.count, { level = level }, g.players, data, "|cffffd100" .. L("OVERVIEW_ALL") .. "|r")
    fill(total.name, { level = level }, g.players, data, "|cffffd100" .. L("OVERVIEW_TOTAL") .. "|r")
    fill(total.count, { level = level }, g.players, data)
    local tip = { L("OVERVIEW_PLAYERS_TIP") }
    if data.unlinked > 0 then tip[#tip + 1] = L("OVERVIEW_UNLINKED_TIP", data.unlinked) end
    if g.unknown > 0 then tip[#tip + 1] = L("OVERVIEW_UNKNOWN_TIP", g.unknown) end
    head.count.tip, total.name.tip, total.count.tip = tip, tip, tip
    for _, t in ipairs(Directory.TEAMS) do
        local team, what = data.teams[t.key], { team = t.key, level = level }
        fill(head.teams[t.key], what, team.players, data, Annuaire.TeamText(t.key))
        fill(total.teams[t.key], what, team.players, data)
        if team.unknown > 0 then
            local line = { L("OVERVIEW_UNKNOWN_TIP", team.unknown) }
            head.teams[t.key].tip, total.teams[t.key].tip = line, line
        end
    end
    for _, r in ipairs(rows) do
        local cr, cg, cb, hex = classColor(r.token)
        local n = g.classes[r.token]
        fill(r.name, { class = r.token, level = level }, n, data, "|c" .. hex .. className(r.token) .. "|r")
        fill(r.count, { class = r.token, level = level }, n, data)
        Annuaire.ClassIcon(r.icon, r.token)
        r.bar:SetVertexColor(cr, cg, cb)
        for _, t in ipairs(Directory.TEAMS) do
            fill(r.teams[t.key], { class = r.token, team = t.key, level = level }, data.teams[t.key].classes[r.token], data)
        end
    end
    profTitle:SetText(L("COL_PROFS"))
    profNote:SetText(L("OVERVIEW_KNOWN", data.known, data.chars))
    for _, b in ipairs(profs) do
        local n = data.profs[b.id]
        fill(b, { prof = b.id }, n, data, Annuaire.Esc(profName(b.id, data)))
        b.count:SetText(n > 0 and tostring(n) or DASH)
    end
    -- Hovered through a roster read: its tooltip stays, with the new numbers
    -- (Codex on #296).
    local hovered = tipCell()
    if hovered then hovered:GetScript("OnEnter")(hovered) end
end

Panel._test = {
    frame = function() return frame end,
    cells = function() return { head = head, rows = rows, total = total, profs = profs } end,
    capBox = function() return capBox end,
    texts = function() return { summary = summary, notice = notice, profNote = profNote } end,
    reset = function() frame = nil end,
}
