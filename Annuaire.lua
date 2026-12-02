-- Annuaire.lua: the guild directory's panel (#18). One frame, moved between
-- its two hosts as GuildSpy moves its log: ParsePartout's own window
-- (Window.lua, /pp) and the "Annuaire" tab of Blizzard's guild window
-- (GuildTab.lua). Native WoW look: Blizzard's templates and the guild
-- roster's own art. French labels (Locale.lua); what the client names
-- (classes, zones, rank names) is shown as the roster gives it, in the
-- client's language.
--
-- The rules are Directory.lua's; this file only draws Directory.Flatten's
-- items. The drawers (Équipes, Versions) are Drawers.lua's.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API, Directory = PP.API, PP.Directory
local L = PP.L
local Annuaire = {}
PP.Annuaire = Annuaire

Annuaire.ROW_HEIGHT = 20
Annuaire.CONTROLS_Y = 44      -- the search and the filters, from the panel's top
Annuaire.LIST_Y = 72          -- the list
Annuaire.FOOTER_H = 22
Annuaire.NARROW = 430         -- a list narrower than this drops the class column
Annuaire.LOGO = "Interface\\AddOns\\ParsePartout\\Media\\Logo"
-- The guild roster's own art (Blizzard_Communities/CommunitiesMemberList.xml),
-- as GuildSpy draws its panels, so the panel looks like the tab beside it.
Annuaire.ART = {
    background = "Interface\\FrameGeneral\\UI-Background-Marble",
    stripe = "Interface\\GuildFrame\\GuildFrame",
    stripeCoords = { 0.36230469, 0.38183594, 0.95898438, 0.99804688 },
    highlight = "Interface\\FriendsFrame\\UI-FriendsFrame-HighlightBar",
    classes = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes",
    online = "Interface\\FriendsFrame\\StatusIcon-Online",
    header = "Interface\\Buttons\\CollapsibleHeader",
    left = { 0.17578125, 0.47265625, 0.29687500, 0.54687500 },
    right = { 0.17578125, 0.47265625, 0.01562500, 0.26562500 },
    middle = { 0.48046875, 0.98046875, 0.01562500, 0.26562500 },
    plus = "Interface\\Buttons\\UI-PlusButton-Up",
    minus = "Interface\\Buttons\\UI-MinusButton-Up",
}
local ART = Annuaire.ART

local panel
local hostKind                -- "window" or "guild"

--------------------------------------------------------------------------------
-- The view state: shared by both hosts. The search is for the session; the
-- filters and the open sections are saved (only what the player set).
--------------------------------------------------------------------------------

local view = { search = "", open = {} }

local function saved()
    local db = ParsePartoutDB
    if type(db) ~= "table" then return {} end
    if type(db.annuaire) ~= "table" then db.annuaire = {} end
    local s = db.annuaire
    if type(s.expanded) ~= "table" then s.expanded = {} end
    return s
end

-- The state Directory.Flatten reads.
function Annuaire.ViewState()
    local s = saved()
    return { search = view.search, online = s.online == true, cap = s.cap == true,
             expanded = s.expanded or {}, open = view.open }
end

function Annuaire.SetFilter(key, on)
    saved()[key] = on and true or nil
    Annuaire.Refresh()
end

function Annuaire.SetSearch(text)
    view.search = type(text) == "string" and text or ""
    Annuaire.Refresh()
end

-- A section's header clicked. The last team opened is the team drawer's.
function Annuaire.ToggleSection(key)
    local s = saved()
    s.expanded[key] = not s.expanded[key] or nil
    if s.expanded[key] and Directory.TEAM[key] then
        view.lastTeam = key
        if PP.Drawers.Current() == "teams" then PP.Drawers.SelectTeam(key) end
    end
    Annuaire.Refresh()
end

function Annuaire.TogglePerson(guid)
    view.open[guid] = not view.open[guid] or nil
    Annuaire.Refresh()
end

function Annuaire.LastTeam() return view.lastTeam end

--------------------------------------------------------------------------------
-- Text helpers
--------------------------------------------------------------------------------

-- A guildmate's text shown as is: a "|" would open an escape sequence.
function Annuaire.Esc(s) return (tostring(s or ""):gsub("|", "||")) end
local esc = Annuaire.Esc

-- "il y a 3 min", "il y a 2 h", "il y a 4 j".
function Annuaire.Ago(t, now)
    if type(t) ~= "number" then return "" end
    local d = math.max(0, (now or time()) - t)
    if d < 60 then return L("AGO_NOW") end
    if d < 3600 then return L("AGO_MIN", math.floor(d / 60)) end
    if d < 86400 then return L("AGO_HOUR", math.floor(d / 3600)) end
    return L("AGO_DAY", math.floor(d / 86400))
end

-- A character's name in its class colour, grey when offline.
function Annuaire.Name(c)
    local name = esc(c.name)
    if not c.online then return "|cff808080" .. name .. "|r" end
    local colors = rawget(_G, "RAID_CLASS_COLORS")
    local cc = c.classToken and type(colors) == "table" and colors[c.classToken]
    if cc and type(cc.colorStr) == "string" then return "|c" .. cc.colorStr .. name .. "|r" end
    return name
end

function Annuaire.ClassIcon(tex, token)
    local coords = rawget(_G, "CLASS_ICON_TCOORDS")
    local c = token and type(coords) == "table" and coords[token]
    if c then tex:SetTexCoord(unpack(c)) end
    tex:SetShown(c ~= nil)
end

local function font(parent, object, justify)
    local fs = parent:CreateFontString(nil, "ARTWORK", object)
    if justify then fs:SetJustifyH(justify) end
    return fs
end
Annuaire.Font = font

-- A Blizzard template, or the fallback when this client doesn't have it.
function Annuaire.Template(name, fallback)
    local exists = rawget(_G, "DoesTemplateExist")
    if exists and not exists(name) then return fallback end
    return name
end

--------------------------------------------------------------------------------
-- Rows
--------------------------------------------------------------------------------

local tipOwner

-- A person's or a character's tooltip: rank, level and class, zone, the
-- public note (every guild member can read it in the roster), the alts.
function Annuaire.Tooltip(owner, c, p)
    if not c then return end
    tipOwner = owner
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(Annuaire.Name(c))
    GameTooltip:AddLine(esc(c.rank), 1, 0.82, 0)
    local line = (c.level and (c.level .. " ") or "") .. esc(c.class)
    GameTooltip:AddLine(line, 1, 1, 1)
    if c.zone ~= "" then GameTooltip:AddLine(esc(c.zone), 0.8, 0.8, 0.8) end
    if c.note ~= "" then GameTooltip:AddLine(L("TIP_NOTE", esc(c.note)), 0.8, 0.8, 0.8, true) end
    if p and p.main == c and #p.alts > 0 then
        local names = {}
        for _, a in ipairs(p.alts) do names[#names + 1] = Annuaire.Name(a) end
        GameTooltip:AddLine(L("TIP_ALTS", table.concat(names, ", ")), 0.8, 0.8, 0.8, true)
    end
    if p and p.main == c and p.leads then
        GameTooltip:AddLine(L("LEADS", L("SECTION_" .. p.leads)), 1, 0.82, 0)
    end
    GameTooltip:Show()
end
local function hideTip()
    tipOwner = nil
    GameTooltip:Hide()
end
Annuaire.HideTip = hideTip

local function buildRow(row)
    -- A section header: Blizzard's collapsible-header bar, tinted.
    row.hLeft = row:CreateTexture(nil, "BORDER")
    row.hLeft:SetTexture(ART.header)
    row.hLeft:SetTexCoord(unpack(ART.left))
    row.hLeft:SetSize(76, 16)
    row.hLeft:SetPoint("LEFT", row, "LEFT", 3, 0)
    row.hRight = row:CreateTexture(nil, "BORDER")
    row.hRight:SetTexture(ART.header)
    row.hRight:SetTexCoord(unpack(ART.right))
    row.hRight:SetSize(76, 16)
    row.hRight:SetPoint("RIGHT", row, "RIGHT", -3, 0)
    row.hMiddle = row:CreateTexture(nil, "BACKGROUND")
    row.hMiddle:SetTexture(ART.header)
    row.hMiddle:SetTexCoord(unpack(ART.middle))
    row.hMiddle:SetHeight(16)
    row.hMiddle:SetPoint("LEFT", row.hLeft, "RIGHT", -20, 0)
    row.hMiddle:SetPoint("RIGHT", row.hRight, "LEFT", 20, 0)
    row.toggle = row:CreateTexture(nil, "ARTWORK")
    row.toggle:SetSize(14, 14)
    row.toggle:SetPoint("LEFT", row.hLeft, "LEFT", 8, 0)
    row.hName = font(row, "GameFontNormalSmall", "LEFT")
    row.hName:SetPoint("LEFT", row.toggle, "RIGHT", 6, 1)
    row.hCount = font(row, "GameFontNormalSmall", "RIGHT")
    row.hCount:SetPoint("RIGHT", row.hRight, "RIGHT", -10, 1)
    -- A character.
    row.stripe = row:CreateTexture(nil, "BACKGROUND")
    row.stripe:SetAllPoints(row)
    row.stripe:SetTexture(ART.stripe)
    row.stripe:SetTexCoord(unpack(ART.stripeCoords))
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(row)
    hl:SetTexture(ART.highlight)
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.5)
    row.dot = row:CreateTexture(nil, "ARTWORK")
    row.dot:SetTexture(ART.online)
    row.dot:SetSize(12, 12)
    row.level = font(row, "GameFontHighlightSmall", "CENTER")
    row.level:SetWidth(24)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetTexture(ART.classes)
    row.icon:SetSize(16, 16)
    row.name = font(row, "GameFontHighlight", "LEFT")
    row.name:SetWordWrap(false)
    row.class = font(row, "GameFontHighlightSmall", "LEFT")
    row.class:SetWordWrap(false)
    row.class:SetWidth(90)
    row.alts = font(row, "GameFontNormalSmall", "RIGHT")
    row.alts:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.alts:SetWidth(60)
    row.detail = font(row, "GameFontHighlightSmall", "LEFT")
    row.detail:SetWordWrap(false)
    row.detail:SetPoint("RIGHT", row.alts, "LEFT", -6, 0)
    row:SetScript("OnClick", function(self)
        local el = self.el
        if not el then return end
        if el.kind == "header" then Annuaire.ToggleSection(el.key)
        elseif el.kind == "person" and el.alts > 0 then Annuaire.TogglePerson(el.person.guid) end
    end)
    row:SetScript("OnEnter", function(self)
        local el = self.el
        if el and el.kind == "person" then Annuaire.Tooltip(self, el.person.main, el.person)
        elseif el and el.kind == "alt" then Annuaire.Tooltip(self, el.char, el.person) end
    end)
    row:SetScript("OnLeave", hideTip)
end

local HEADER_PARTS = { "hLeft", "hRight", "hMiddle", "toggle", "hName", "hCount" }
local CHAR_PARTS = { "stripe", "dot", "level", "icon", "name", "class", "alts", "detail" }

-- Columns: x of each part, from the row's left; an alt is indented.
local function place(row, indent, narrow)
    row.dot:ClearAllPoints()
    row.dot:SetPoint("LEFT", row, "LEFT", 6 + indent, 0)
    row.level:ClearAllPoints()
    row.level:SetPoint("LEFT", row, "LEFT", 20 + indent, 0)
    row.icon:ClearAllPoints()
    row.icon:SetPoint("LEFT", row, "LEFT", 46 + indent, 0)
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row, "LEFT", 66 + indent, 0)
    row.name:SetWidth(136 - indent)
    row.class:ClearAllPoints()
    row.class:SetPoint("LEFT", row, "LEFT", 206, 0)
    row.class:SetShown(not narrow)
    row.detail:ClearAllPoints()
    row.detail:SetPoint("LEFT", row, "LEFT", narrow and 206 or 300, 0)
    row.detail:SetPoint("RIGHT", row.alts, "LEFT", -6, 0)
end

-- The detail column: why an alt isn't linked, an unmapped rank's name, an
-- offline main's online alt and its zone, or the zone.
local function detail(el, c)
    local p = el.person
    if el.kind == "person" then
        if p.unlinked then return "|cffff8060" .. L("UNLINKED_" .. p.unlinked) .. "|r" end
        if el.section == "unknown" then return esc(c.rank) end
        if el.active then
            return L("ON_ALT", Annuaire.Name(el.active)) .. (el.active.zone ~= "" and (" · " .. esc(el.active.zone)) or "")
        end
    end
    if c.zone == "" then return "" end
    return c.online and esc(c.zone) or ("|cff808080" .. esc(c.zone) .. "|r")
end

function Annuaire.InitRow(row, el)
    if not row.name then buildRow(row) end
    row.el = el
    local isHeader = el.kind == "header"
    for _, k in ipairs(HEADER_PARTS) do row[k]:SetShown(isHeader) end
    for _, k in ipairs(CHAR_PARTS) do row[k]:SetShown(not isHeader) end
    if isHeader then
        local c = Directory.SECTION_COLORS[el.key] or { 1, 1, 1 }
        for _, k in ipairs({ "hLeft", "hRight", "hMiddle" }) do row[k]:SetVertexColor(c[1], c[2], c[3]) end
        row.toggle:SetTexture(el.open and ART.minus or ART.plus)
        row.hName:SetText(L("SECTION_" .. el.key))
        row.hCount:SetText(L("COUNT_ONLINE", el.online, el.total))
        return
    end
    local c = el.kind == "alt" and el.char or el.person.main
    place(row, el.kind == "alt" and 18 or 0, panel and panel.narrow)
    row.stripe:SetShown(el.odd == true)
    row.dot:SetShown(c.online or el.active ~= nil)
    row.level:SetText(c.level and tostring(c.level) or "")
    Annuaire.ClassIcon(row.icon, c.classToken)
    row.name:SetText(Annuaire.Name(c))
    row.class:SetText(esc(c.class))
    row.detail:SetText(detail(el, c))
    if el.kind == "person" and el.alts > 0 then
        row.alts:SetText((el.open and "- " or "+ ") .. (el.alts == 1 and L("ALTS_ONE") or L("ALTS_MANY", el.alts)))
    else
        row.alts:SetText("")
    end
end

--------------------------------------------------------------------------------
-- The panel
--------------------------------------------------------------------------------

local function checkbox(parent, label)
    local cb = API.SafeFrame("CheckButton", parent, "UICheckButtonTemplate", "text")
    cb:SetSize(24, 24)
    return cb
end

local function build()
    panel = CreateFrame("Frame", nil, UIParent)
    panel:Hide()
    panel.bg = panel:CreateTexture(nil, "BACKGROUND")
    panel.bg:SetAllPoints(panel)
    panel.bg:SetTexture(ART.background, "REPEAT", "REPEAT")
    panel.bg:SetHorizTile(true)
    panel.bg:SetVertTile(true)

    panel.logo = panel:CreateTexture(nil, "ARTWORK")
    panel.logo:SetSize(32, 32)
    panel.logo:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -6)
    panel.logo:SetTexture(Annuaire.LOGO)
    panel.title = font(panel, "GameFontNormalLarge", "LEFT")

    local versions = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    versions:SetSize(96, 22)
    versions:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -12)
    versions:SetScript("OnClick", function() PP.Drawers.Toggle("versions") end)
    versions:SetScript("OnEnter", function(self)
        if not PP.IsDev() then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:SetText(L("CHECK_DEV"), 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    versions:SetScript("OnLeave", hideTip)
    panel.versions = versions
    local teams = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    teams:SetSize(96, 22)
    teams:SetScript("OnClick", function() PP.Drawers.Toggle("teams") end)
    panel.teams = teams

    local search = CreateFrame("EditBox", nil, panel, "SearchBoxTemplate")
    search:SetSize(170, 20)
    search:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -Annuaire.CONTROLS_Y)
    search:SetAutoFocus(false)
    search:HookScript("OnTextChanged", function(self) Annuaire.SetSearch(self:GetText() or "") end)
    panel.search = search

    local online = checkbox(panel)
    online:SetPoint("LEFT", search, "RIGHT", 12, 0)
    online:SetScript("OnClick", function(self) Annuaire.SetFilter("online", self:GetChecked()) end)
    panel.online = online
    local cap = checkbox(panel)
    cap:SetScript("OnClick", function(self) Annuaire.SetFilter("cap", self:GetChecked()) end)
    panel.cap = cap

    -- The list's area: the inside drawer narrows it (Drawers.lua).
    local body = CreateFrame("Frame", nil, panel)
    panel.body = body
    body:SetScript("OnSizeChanged", function() Annuaire.Reflow() end)
    local box = CreateFrame("Frame", nil, body, "WowScrollBoxList")
    box:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    box:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -16, 0)
    local bar = CreateFrame("EventFrame", nil, body, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 4, 0)
    bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 4, 0)
    local list = CreateScrollBoxListLinearView()
    list:SetElementExtent(Annuaire.ROW_HEIGHT)
    list:SetElementInitializer("Button", Annuaire.InitRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, list)
    panel.box = box
    panel.empty = font(body, "GameFontDisable", "CENTER")
    panel.empty:SetPoint("LEFT", body, "LEFT", 20, 0)
    panel.empty:SetPoint("RIGHT", body, "RIGHT", -20, 0)

    panel.footer = font(panel, "GameFontDisableSmall", "LEFT")
    panel.footer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 12, 6)
    panel.footer:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
    panel.footer:SetWordWrap(false)

    panel:SetScript("OnSizeChanged", function() Annuaire.Refresh() end)
    panel:SetScript("OnHide", hideTip)
end

-- Moves the panel into a host: "window" (ParsePartout's window, its title
-- bar names the directory and its portrait is the emblem) or "guild" (the
-- guild window's tab). `edge` is the frame an outside drawer slides from.
function Annuaire.Mount(host, level, kind, edge)
    if not panel then build() end
    hostKind = kind
    panel:SetParent(host)
    panel:ClearAllPoints()
    panel:SetAllPoints(host)
    panel:SetFrameStrata(host:GetFrameStrata())
    panel:SetFrameLevel(level)
    panel.logo:SetShown(kind == "guild")
    panel.title:ClearAllPoints()
    panel.title:SetPoint("LEFT", panel, "TOPLEFT", kind == "guild" and 48 or 60, -22)
    PP.Drawers.Attach(panel, kind == "guild" and "inside" or "outside", edge)
    panel:Show()
    Annuaire.Refresh()
end

function Annuaire.Panel() return panel end
function Annuaire.HostKind() return panel and panel:IsShown() and hostKind or nil end

-- The notice when there's no list to show, or the footer's warning when the
-- list shown is the last complete one.
local function why(reason)
    if reason == "noguild" then return L("NOTICE_NOGUILD") end
    if reason == "notours" then return L("NOTICE_NOTOURS", PP.Directory.GUILD_NAME) end
    -- No advice to tick Blizzard's checkbox: it only filters Blizzard's list.
    if reason == "offline" then return L("NOTICE_OFFLINE") end
    if reason == "rows" then return L("NOTICE_ROWS") end
    return L("NOTICE_LOADING")
end

-- Whether the list is too narrow for the class column.
local function isNarrow()
    local w = panel.body:GetWidth() or 0
    return w > 0 and w < Annuaire.NARROW
end

-- The list's width changed (the inside drawer sliding, the window resized):
-- when it crosses NARROW, the rows are laid out again (Codex, #21).
function Annuaire.Reflow()
    if not panel or not panel:IsVisible() then return end
    if isNarrow() ~= (panel.narrow == true) then Annuaire.Refresh() end
end

-- Redraws every text and the list. Cheap enough to run on each roster read
-- (one a second at most, Roster.lua) while the panel is shown.
function Annuaire.Refresh()
    if not panel or not panel:IsVisible() then return end
    if tipOwner then hideTip() end
    local Roster = PP.Roster
    local guild = Roster.Guild()
    panel.title:SetText(hostKind == "guild" and L("ANNUAIRE_TITLE") or esc(guild or L("ANNUAIRE_TITLE")))
    panel.teams:SetText(L("BUTTON_TEAMS"))
    panel.versions:SetText(L("BUTTON_VERSIONS"))
    panel.versions:SetShown(PP.MayCheckVersions())
    panel.teams:ClearAllPoints()
    if panel.versions:IsShown() then
        panel.teams:SetPoint("RIGHT", panel.versions, "LEFT", -6, 0)
    else
        panel.teams:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -12)
    end
    local open = PP.Drawers.Current()
    if open == "teams" then panel.teams:LockHighlight() else panel.teams:UnlockHighlight() end
    if open == "versions" then panel.versions:LockHighlight() else panel.versions:UnlockHighlight() end

    local st = Annuaire.ViewState()
    local levelCap = API.LevelCap()
    panel.online.text:SetText(L("FILTER_ONLINE"))
    panel.online:SetChecked(st.online)
    panel.cap.text:SetText(L("FILTER_CAP", levelCap))
    panel.cap:SetChecked(st.cap)
    panel.cap:ClearAllPoints()
    local w = panel.online.text.GetUnboundedStringWidth and panel.online.text:GetUnboundedStringWidth() or 100
    panel.cap:SetPoint("LEFT", panel.online, "RIGHT", (w or 100) + 10, 0)

    panel.narrow = isNarrow()
    local model, reason, at = Roster.Model()
    if not guild then model = nil end
    local items = {}
    if model then
        items = Directory.Flatten(model, st, levelCap)
        local odd = false
        for _, it in ipairs(items) do
            if it.kind == "header" then odd = false else odd = not odd; it.odd = odd end
        end
    end
    panel.items = items
    local constants = rawget(_G, "ScrollBoxConstants")
    panel.box:SetDataProvider(CreateDataProvider(items), constants and constants.RetainScrollPosition)

    local empty
    if not model then empty = why(guild and reason or (reason == "notours" and reason) or "noguild")
    elseif #items == 0 then empty = st.search:match("%S") and L("EMPTY_SEARCH") or L("EMPTY_FILTERS") end
    panel.empty:SetText(empty or "")
    panel.empty:SetShown(empty ~= nil)
    if model and reason then
        panel.footer:SetText("|cffff8060" .. L("NOTICE_STALE", why(reason), Annuaire.Ago(at)) .. "|r")
    elseif model then
        panel.footer:SetText(L("FOOTER_UPDATED", Annuaire.Ago(at)))
    else
        panel.footer:SetText("")
    end
    PP.Drawers.Refresh()
end

PP.Roster.OnChange(function() Annuaire.Refresh() end)

Annuaire._test = {
    panel = function() return panel end,
    view = function() return view end,
    reset = function() panel, hostKind, view = nil, nil, { search = "", open = {} } end,
}
