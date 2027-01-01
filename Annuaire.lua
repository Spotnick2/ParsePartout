-- Annuaire.lua: the guild directory's panel (#18). One frame, moved between
-- its two hosts as GuildSpy moves its log: ParsePartout's own window
-- (Window.lua, /pp) and the "Annuaire" tab of Blizzard's guild window
-- (GuildTab.lua). Native WoW look: Blizzard's templates and the guild
-- roster's own art. French labels (Locale.lua); what the client names
-- (classes, zones, rank names) is shown as the roster gives it, in the
-- client's language.
--
-- The rules are Directory.lua's; this file only draws Directory.Flatten's
-- items. The drawers (Équipes, Versions) are Drawers.lua's, the other views,
-- the Aperçu (#294) and the raid progress (#165), OverviewPanel.lua's and
-- ProgressPanel.lua's.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API, Directory = PP.API, PP.Directory
local L = PP.L
local Annuaire = {}
PP.Annuaire = Annuaire

Annuaire.ROW_HEIGHT = 20
Annuaire.CONTROLS_Y = 44      -- the search and the filters, from the panel's top
Annuaire.LIST_Y = 72          -- the column headers, then the list
Annuaire.COLBAR_H = 19
Annuaire.FOOTER_H = 22
Annuaire.NARROW = 430         -- a list narrower than this keeps one column after the name
Annuaire.DEFAULT_WIDTH = 600  -- the list's width before the client has laid it out
Annuaire.LOGO = "Interface\\AddOns\\ParsePartout\\Media\\Logo"
-- The guild roster's own art (Blizzard_Communities/CommunitiesMemberList.xml),
-- as GuildSpy draws its panels, so the panel looks like the tab beside it.
Annuaire.ART = {
    select = "auctionhouse-ui-row-select",     -- the Armory sheet's character (#134), the crafters' gold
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
    -- The square buttons' arrows (Blizzard_UIPanelTemplates/Shared/
    -- UIPanelTemplatesShared.lua:50, SQUARE_BUTTON_TEXCOORDS).
    arrows = "Interface\\Buttons\\SquareButtonTextures",
    arrowDown = { 0.45312500, 0.64062500, 0.20312500, 0.01562500 },
    arrowRight = { 0.42187500, 0.23437500, 0.01562500, 0.20312500 },
    -- The roster's column headers (ColumnDisplayButtonTemplate,
    -- Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:1180-1264).
    columns = "Interface\\FriendsFrame\\WhoFrame-ColumnTabs",
    colLeft = { 0, 0.078125, 0, 0.75 },
    colMiddle = { 0.078125, 0.90625, 0, 0.75 },
    colRight = { 0.90625, 0.96875, 0, 0.75 },
    colHighlight = "Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight",
    -- The sort arrow (#43): the realm list's (Blizzard_GlueXML/Mainline/
    -- RealmList.xml:109, RealmList.lua:401), drawn as is for a descending
    -- order, flipped for an ascending one.
    sortArrow = "Interface\\Buttons\\UI-SortArrow",
    sortDown = { 0, 0.5625, 0, 1 },
    sortUp = { 0, 0.5625, 1, 0 },
}
local ART = Annuaire.ART

-- Profession icons by skill line (GuildSpy's table: the classic icons, which
-- the client ships; C_TradeSkillUI.GetTradeSkillTexture isn't in Forever's
-- API dump).
Annuaire.PROF_ICONS = {
    [171] = "Interface\\Icons\\Trade_Alchemy",
    [164] = "Interface\\Icons\\Trade_BlackSmithing",
    [333] = "Interface\\Icons\\Trade_Engraving",
    [202] = "Interface\\Icons\\Trade_Engineering",
    [182] = "Interface\\Icons\\Spell_Nature_NatureTouchGrow",
    [165] = "Interface\\Icons\\Trade_LeatherWorking",
    [186] = "Interface\\Icons\\Trade_Mining",
    [393] = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01",
    [197] = "Interface\\Icons\\Trade_Tailoring",
    [356] = "Interface\\Icons\\Trade_Fishing",
    [185] = "Interface\\Icons\\INV_Misc_Food_15",
    [129] = "Interface\\Icons\\Spell_Holy_SealOfSacrifice",
}
function Annuaire.ProfIcon(id)
    return Annuaire.PROF_ICONS[id] or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local panel
local hostKind                -- "window" or "guild"

--------------------------------------------------------------------------------
-- The view state: shared by both hosts. The search is for the session; the
-- filters, the open sections and the open persons are saved (only what the
-- player set): a section the player opened or closed stays so across
-- sessions; one never touched follows the first-open default.
--------------------------------------------------------------------------------

local view = { search = "" }

local function saved()
    local db = ParsePartoutDB
    if type(db) ~= "table" then return { expanded = {}, people = {} } end
    if type(db.annuaire) ~= "table" then db.annuaire = {} end
    local s = db.annuaire
    if type(s.expanded) ~= "table" then s.expanded = {} end
    if type(s.people) ~= "table" then s.people = {} end
    return s
end

-- The player's own team: their main's (an alt follows its main), as a raider
-- or a leader's team note. Nil when it can't be told.
function Annuaire.OwnTeam(model)
    local me = model and PP.Roster.Self()
    local p = me and me.guid and model.personOf[me.guid]
    return p and (p.team or p.leads) or nil
end

-- Which sections are open: the player's choice (saved true or false), else
-- the first-open default: only the player's own team.
function Annuaire.Expanded(model)
    local s, out = saved(), {}
    local mine = Annuaire.OwnTeam(model)
    for _, sk in ipairs(Directory.SECTIONS) do
        local v = s.expanded[sk]
        if type(v) ~= "boolean" then v = sk == mine end
        out[sk] = v
    end
    return out
end

-- "Afficher les mains" (the filters' row and the options page, on by
-- default): alts under their main, a main shown online through its alt, its
-- right-click menu on that alt. Off: one row per character.
function Annuaire.ShowMains()
    return not (type(PP.db) == "table" and PP.db.showMains == false)
end

-- The list's order (#43): the column and direction the player picked, else
-- by name, A to Z.
function Annuaire.Sort()
    local s = saved()
    if Directory.SORTS[s.sort] then return { by = s.sort, desc = s.desc == true } end
    return { by = Directory.DEFAULT_SORT.by, desc = Directory.DEFAULT_SORT.desc }
end

-- A column header clicked: the first click sorts by that column, in its first
-- order (Directory.SORTS); a click on the column already sorted reverses it.
-- Saved, unless it's the default order.
function Annuaire.SortBy(by)
    if not Directory.SORTS[by] then return end
    local current, desc = Annuaire.Sort(), Directory.SORTS[by].desc
    if current.by == by then desc = not current.desc end
    local s, default = saved(), Directory.DEFAULT_SORT
    if by == default.by and desc == default.desc then
        s.sort, s.desc = nil, nil
    else
        s.sort, s.desc = by, desc or nil
    end
    Annuaire.Refresh()
end

-- "Mon niveau" (#170): the levels it keeps, NEAR either way of the character
-- played, up to the cap; nil when the client doesn't say its level.
-- view.level: the level just gained, which UnitLevel may not say yet.
Annuaire.NEAR = 5
function Annuaire.NearRange()
    local level = UnitLevel("player")
    if API.IsSecret(level) or type(level) ~= "number" or level < 1 then return nil end
    level = math.max(level, view.level or 0)
    return { math.max(1, level - Annuaire.NEAR), math.min(API.LevelCap(), level + Annuaire.NEAR) }
end

-- The state Directory.Flatten reads. Showing who an Aperçu's count is (#294),
-- only those characters, one row each, whatever the saved filters.
function Annuaire.ViewState(model)
    local s = saved()
    if view.who then
        return { search = view.search, online = false, cap = false, mains = false,
                 who = (PP.Overview.Who(model or PP.Roster.Model(), view.who)),
                 expanded = {}, open = s.people, sort = Annuaire.Sort() }
    end
    return { search = view.search, online = s.online == true, cap = s.cap == true, mains = Annuaire.ShowMains(),
             near = s.near == true and Annuaire.NearRange() or nil,
             expanded = Annuaire.Expanded(model or PP.Roster.Model()), open = s.people, sort = Annuaire.Sort() }
end

function Annuaire.SetFilter(key, on)
    saved()[key] = on and true or nil
    Annuaire.Refresh()
end

function Annuaire.SetSearch(text)
    view.search = type(text) == "string" and text or ""
    Annuaire.Refresh()
end

-- A section's header clicked: the choice is saved, open or closed. The last
-- team opened is the team drawer's.
function Annuaire.ToggleSection(key)
    local s = saved()
    local open = not Annuaire.Expanded(PP.Roster.Model())[key]
    s.expanded[key] = open
    if open and Directory.TEAM[key] then
        view.lastTeam = key
        if PP.Drawers.Current() == "teams" then PP.Drawers.SelectTeam(key) end
    end
    Annuaire.Refresh()
end

-- A person's alts shown or folded, saved by the main's GUID.
function Annuaire.TogglePerson(guid)
    local people = saved().people
    people[guid] = not people[guid] or nil
    Annuaire.Refresh()
end

function Annuaire.LastTeam() return view.lastTeam end

--------------------------------------------------------------------------------
-- The views: the list, the Aperçu (#294, docs/APERCU.md) and the raid progress
-- (#165, docs/PROGRESS-TAB.md), for the session, never saved.
-- `view.shown[host]`: the one that window shows instead of the list, each
-- keeping its own (the owner, 2026-12-23). `view.who`: the
-- list shows only who one of its counts is ({ class, team, prof, level }).
-- `view.capOnly`: the Aperçu's table counts the level cap only.
--------------------------------------------------------------------------------

function Annuaire.OverviewOn() return PP.db ~= nil and PP.db.overview ~= false end
-- Every view, in the tabs' and the menu's order.
local VIEWS = {
    { key = "list", on = function() return true end, label = function() return L("TAB_LIST") end },
    { key = "overview", on = Annuaire.OverviewOn, label = function() return L("TAB_OVERVIEW") end },
    { key = "progress", on = function() return PP.ProgressPanel.On() end, label = function() return PP.ProgressPanel.Label() end,
      tip = "PROGRESS_TAB_TIP" },
}
Annuaire.VIEWS = VIEWS
local function viewOn(name)
    for _, v in ipairs(VIEWS) do if v.key == name then return v.on() end end
    return false
end
-- The views there are now: a table of the VIEWS' own.
function Annuaire.Views()
    local out = {}
    for _, v in ipairs(VIEWS) do if v.on() then out[#out + 1] = v end end
    return out
end
-- The view of a window ("window" or "guild"), else of the one the panel is in.
function Annuaire.View(kind)
    local name = view.shown and view.shown[kind or hostKind or "window"]
    return name and viewOn(name) and name or "list"
end
local function setView(name)
    view.shown = view.shown or {}
    view.shown[hostKind or "window"] = name ~= "list" and name or nil
end
-- A view gone (its switch, the Armory's, the pack too old) leaves both windows,
-- so it doesn't come back by itself; the tabs follow what there is now. On
-- each Refresh, the panel hidden or not.
local function syncViews()
    for host, name in pairs(view.shown or {}) do
        if not viewOn(name) then view.shown[host] = nil end
    end
    local keys = {}
    for i, v in ipairs(Annuaire.Views()) do keys[i] = v.key end
    local there = table.concat(keys, " ")
    if there == view.there then return end
    view.there = there
    PP.Window.Refresh()
end

local function clearSearch()
    view.search = ""
    if panel then panel.search:SetText("") end
    view.toTop = true           -- after it: its OnTextChanged redraws the list
end

-- Leaving that list: its search goes with it, and the Armory sheet, whose
-- selection is one of its rows.
local function endWho()
    if not view.who then return end
    view.who = nil
    clearSearch()
    PP.ArmoryDrawer.Hide()
end

local function viewChanged()
    PP.Window.Refresh()         -- its bottom tabs
    Annuaire.Refresh()
end

function Annuaire.ShowView(name)
    local to = viewOn(name) and name or "list"
    endWho()
    setView(to)
    if to ~= "list" then
        PP.ArmoryDrawer.Hide()
        -- Inside the guild window a drawer takes the view's width; one still
        -- sliding shut too.
        if PP.Drawers.Mode() == "inside" then PP.Drawers.Close(true) end
    end
    viewChanged()
end

function Annuaire.ShowWho(what)
    if not Annuaire.OverviewOn() then return end
    endWho()
    setView("list")
    view.who = what
    clearSearch()
    viewChanged()
end

-- The Aperçu's « Niveau 60 uniquement ».
function Annuaire.SetOverviewCap(on)
    view.capOnly = on == true or nil
    Annuaire.Refresh()
end

function Annuaire.EndWho()
    endWho()
    viewChanged()
end

-- The switch: off, the plain list, also while the panel is hidden.
function Annuaire.OverviewChanged()
    if not Annuaire.OverviewOn() then endWho() end
    viewChanged()
end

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

-- A character's name in its class colour, grey when offline (`online`, when
-- given, decides: a main shown online through its alt).
function Annuaire.Name(c, online)
    local name = esc(c.name)
    if online == nil then online = c.online end
    if not online then return "|cff808080" .. name .. "|r" end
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

-- A small box of our own over everything, hidden, its text at the top: the
-- address to copy (ProgressPanel) and the banks' question (BankRecord). Never
-- a StaticPopup: an addon's use of that shared pool taints it, and the
-- player's Quit then fails at ForceQuit() (measured on 1.60.1.70205; #302).
function Annuaire.Box(name, parent, w, h)
    local b = CreateFrame("Frame", name, parent)
    b:Hide()
    b:SetFrameStrata("DIALOG")
    b:SetSize(w, h)
    b:EnableMouse(true)                 -- nothing under it is clicked through it
    local edge = b:CreateTexture(nil, "BACKGROUND", nil, 0)
    edge:SetAllPoints(b)
    edge:SetColorTexture(0.91, 0.72, 0.23)      -- the key's gold
    local bg = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    bg:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
    bg:SetColorTexture(0.07, 0.07, 0.08, 1)
    b.text = font(b, "GameFontHighlight", "CENTER")
    b.text:SetWordWrap(true)
    b.text:SetPoint("TOPLEFT", b, "TOPLEFT", 16, -14)
    b.text:SetPoint("TOPRIGHT", b, "TOPRIGHT", -16, -14)
    return b
end

--------------------------------------------------------------------------------
-- Rows
--------------------------------------------------------------------------------

local tipOwner

-- The alts a person plays now, in their class colours ("A, B": a player on
-- two accounts), or nil.
function Annuaire.OnlineAltNames(p)
    local names = {}
    for _, a in ipairs(Directory.OnlineAlts(p)) do names[#names + 1] = Annuaire.Name(a) end
    return #names > 0 and table.concat(names, ", ") or nil
end

-- The same as a sentence, for the tooltip: "En ligne sur A, B" when the main
-- is offline, "Aussi en ligne sur A" when it isn't. Nil when no alt is online.
function Annuaire.Presence(p)
    local names = Annuaire.OnlineAltNames(p)
    return names and L(p.main.online and "ALSO_ON_ALT" or "ON_ALT", names) or nil
end

-- A team's short name ("Mauve") in its colour; a dark team's in a lighter
-- one (Directory.TEAMS' `text`), so it doesn't read as offline.
function Annuaire.TeamText(key)
    local t = Directory.TEAM[key]
    local c = t and (t.text or t.color) or { 1, 1, 1 }
    return string.format("|cff%02x%02x%02x%s|r", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5),
        math.floor(c[3] * 255 + 0.5), L("TEAM_" .. key))
end

-- Who a row's right-click menu acts on: the row's character; for a main
-- shown online through its alt, that alt (the one to whisper or invite);
-- under "Mon niveau", the character whose level matches.
function Annuaire.Target(el)
    if el.kind ~= "person" then return el.char end
    return el.target or el.active or el.person.main
end

-- The game's player menu on a character shown anywhere in the addon (`c`: its
-- name, guid and online), from a right-click on `owner`.
function Annuaire.Menu(c, owner)
    if not c then return false end
    Annuaire.HideTip()
    return API.MemberMenu(c.name, c.guid, c.online, owner)
end

-- A person's or a character's tooltip: rank, level, race and class, zone, the
-- public note (every guild member can read it in the roster), the alts or
-- the main. The level line holds only the client's names, in its order
-- ("60 Human Paladin"), so it needs no Locale string (#73).
function Annuaire.Tooltip(owner, c, p)
    if not c then return end
    tipOwner = owner
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(Annuaire.Name(c))
    GameTooltip:AddLine(esc(c.rank), 1, 0.82, 0)
    local line = (c.level and (c.level .. " ") or "") .. (c.race and (esc(c.race) .. " ") or "") .. esc(c.class)
    GameTooltip:AddLine(line, 1, 1, 1)
    if c.zone ~= "" then GameTooltip:AddLine(esc(c.zone), 0.8, 0.8, 0.8) end
    if c.note ~= "" then GameTooltip:AddLine(L("TIP_NOTE", esc(c.note)), 0.8, 0.8, 0.8, true) end
    if p and p.main == c and #p.alts > 0 then
        local names = {}
        for _, a in ipairs(p.alts) do names[#names + 1] = Annuaire.Name(a) end
        GameTooltip:AddLine(L("TIP_ALTS", table.concat(names, ", ")), 0.8, 0.8, 0.8, true)
        if p.household then GameTooltip:AddLine(L("TIP_ADDON"), 0.25, 1, 0.25, true) end
        local presence = Annuaire.Presence(p)
        if presence then GameTooltip:AddLine(presence, 0.8, 0.8, 0.8, true) end
    elseif p and p.main ~= c then
        GameTooltip:AddLine(L("TIP_MAIN", Annuaire.Name(p.main)), 0.8, 0.8, 0.8, true)
        if c.linkSource == "addon" then GameTooltip:AddLine(L("TIP_ADDON"), 0.25, 1, 0.25, true)
        elseif c.linkGuess then GameTooltip:AddLine(L("TIP_GUESS"), 1, 0.82, 0, true) end
    end
    if p and p.main == c and p.leads then
        GameTooltip:AddLine(L("LEADS", L("SECTION_" .. p.leads)), 1, 0.82, 0)
    end
    -- The professions: with the Armory pack (#36), their skill, the
    -- secondaries and a recipe count; else the guild club's names.
    local armory = PP.Armory.Professions(c)
    if armory and #armory > 0 then
        local names, recipes = {}, 0
        for _, pr in ipairs(armory) do
            names[#names + 1] = pr.skill and L("TIP_PROF_SKILL", esc(pr.name), pr.skill, pr.max) or esc(pr.name)
            recipes = recipes + pr.recipes
        end
        GameTooltip:AddLine(L("TIP_PROFS", table.concat(names, ", ")), 0.8, 0.8, 0.8, true)
        if recipes > 0 then GameTooltip:AddLine(L(recipes == 1 and "TIP_RECIPES_ONE" or "TIP_RECIPES", recipes), 0.5, 0.5, 0.5) end
    elseif c.profs then
        local names = {}
        for _, pr in ipairs(c.profs) do names[#names + 1] = esc(pr.name) end
        GameTooltip:AddLine(L("TIP_PROFS", table.concat(names, ", ")), 0.8, 0.8, 0.8, true)
    end
    GameTooltip:Show()
    PP.Armory.Portrait(c)   -- after Show: it sizes the tooltip to hold the portrait
end
local function hideTip()
    tipOwner = nil
    GameTooltip:Hide()
end
Annuaire.HideTip = hideTip

local function line(row)
    local t = row:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(0.6, 0.6, 0.6, 0.6)
    return t
end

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
    -- A person with alts to unfold: Blizzard's square-button arrow, down when open.
    row.chevron = row:CreateTexture(nil, "ARTWORK")
    row.chevron:SetTexture(ART.arrows)
    row.chevron:SetSize(12, 12)
    -- With the Armory sheet (#134) the row's click inspects, so the chevron
    -- folds: a button larger than its 12 px arrow.
    row.fold = CreateFrame("Button", nil, row)
    row.fold:SetSize(22, Annuaire.ROW_HEIGHT)
    row.fold:SetPoint("CENTER", row.chevron, "CENTER", 0, 0)
    row.fold:RegisterForClicks("LeftButtonUp")
    row.fold:SetScript("OnClick", function(self)
        local el = self:GetParent().el
        if el and el.kind == "person" and el.alts > 0 then Annuaire.TogglePerson(el.person.guid) end
    end)
    row.fold:Hide()
    -- The character the Armory sheet shows: the crafters' gold selection.
    row.select = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.select:SetAllPoints(row)
    local ct = rawget(_G, "C_Texture")
    if type(ct) == "table" and ct.GetAtlasInfo and ct.GetAtlasInfo(ART.select) then
        row.select:SetAtlas(ART.select)
    else
        row.select:SetColorTexture(0.9, 0.7, 0.2, 0.25)
    end
    row.select:Hide()
    -- An alt: a "└" from its main, and its online dot on its class icon.
    row.treeV, row.treeH = line(row), line(row)
    row.treeV:SetSize(1, 10)
    row.treeH:SetSize(8, 1)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetTexture(ART.classes)
    row.icon:SetSize(16, 16)
    row.iconDot = row:CreateTexture(nil, "OVERLAY")
    row.iconDot:SetTexture(ART.online)
    row.iconDot:SetSize(9, 9)
    row.iconDot:SetPoint("CENTER", row.icon, "BOTTOMRIGHT", -1, 2)
    row.name = font(row, "GameFontHighlight", "LEFT")
    row.name:SetWordWrap(false)
    row.info = font(row, "GameFontHighlightSmall", "LEFT")
    row.info:SetWordWrap(false)
    row.zone = font(row, "GameFontHighlightSmall", "LEFT")
    row.zone:SetWordWrap(false)
    -- The professions: an icon each, its name when the list is wide enough.
    for i = 1, 2 do
        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(14, 14)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row["prof" .. i .. "Icon"] = icon
        local text = font(row, "GameFontHighlightSmall", "LEFT")
        text:SetWordWrap(false)
        row["prof" .. i] = text
    end
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, button)
        local el = self.el
        if not el then return end
        if button == "RightButton" then
            if el.kind ~= "header" then
                Annuaire.Menu(Annuaire.Target(el), self)
            end
            return
        end
        if el.kind == "header" then
            if not el.passive then Annuaire.ToggleSection(el.key) end
        elseif PP.ArmoryDrawer.On() then
            hideTip()
            PP.ArmoryDrawer.Toggle(el)                  -- #134: the row inspects
        elseif el.kind == "person" and el.alts > 0 then Annuaire.TogglePerson(el.person.guid) end
    end)
    -- Each row's own character: the main's on a person's row, the alt's on
    -- an alt's.
    row:SetScript("OnEnter", function(self)
        local el = self.el
        if el and el.kind == "person" then Annuaire.Tooltip(self, el.person.main, el.person)
        elseif el and el.char then Annuaire.Tooltip(self, el.char, el.person) end
    end)
    row:SetScript("OnLeave", hideTip)
end

local HEADER_PARTS = { "hLeft", "hRight", "hMiddle", "toggle", "hName", "hCount" }
local CHAR_PARTS = { "stripe", "dot", "level", "chevron", "treeV", "treeH", "icon", "iconDot", "name", "info",
                     "zone", "prof1Icon", "prof1", "prof2Icon", "prof2" }

-- The columns for a list `w` wide (the body's), under their headers: the
-- level, the character (an alt's indent only shortens its name), the rank
-- and team, the zone, the two professions, at the same x on every row. The
-- name takes what the others leave; no written class (the icon and the
-- name's colour say it, the tooltip spells it). The professions show their
-- icons, and their names too from PROF_WIDE (the window maximized). Narrow
-- (the inside drawer open): no rank and no professions, the tooltip has them.
Annuaire.NAME_X, Annuaire.ALT_SHIFT = 80, 8
Annuaire.PROF_WIDE = 760
function Annuaire.Columns(w)
    if not w or w <= 0 then w = Annuaire.DEFAULT_WIDTH end
    local right = w - 16 - 8                          -- the scroll bar
    local avail = right - Annuaire.NAME_X
    if w < Annuaire.NARROW then
        local nameW = math.floor(avail * 0.62)
        local zoneX = Annuaire.NAME_X + nameW + 6
        return { narrow = true, nameW = nameW, zoneX = zoneX, zoneW = right - zoneX, right = right }
    end
    local profNames = w >= Annuaire.PROF_WIDE
    local profW = profNames and 104 or 28
    local profX = right - (profW * 2 + 4)
    local rest = profX - 8 - Annuaire.NAME_X
    local nameW = math.floor((rest - 14) * 0.44)
    local infoW = math.floor((rest - 14) * 0.30)
    local infoX = Annuaire.NAME_X + nameW + 6
    local zoneX = infoX + infoW + 8
    return { nameW = nameW, infoX = infoX, infoW = infoW, zoneX = zoneX, zoneW = profX - 8 - zoneX,
             profX = profX, profW = profW, profNames = profNames, right = right }
end

local function at(region, row, x)
    region:ClearAllPoints()
    region:SetPoint("LEFT", row, "LEFT", x, 0)
end

-- A person: dot, level, chevron, icon, name. An alt: a "└" under the level,
-- its level under the chevron, its icon and name a little right.
local function place(row, el, cols)
    local alt = el.kind == "alt"
    local shift = alt and Annuaire.ALT_SHIFT or 0
    local x = Annuaire.NAME_X + shift
    at(row.dot, row, 6)
    at(row.level, row, alt and 38 or 18)
    at(row.chevron, row, 44)
    row.treeV:ClearAllPoints()
    row.treeV:SetPoint("BOTTOM", row, "LEFT", 28, 0)
    at(row.treeH, row, 28)
    at(row.icon, row, 60 + shift)
    at(row.name, row, x)
    row.name:SetWidth(cols.nameW - shift)
    if not cols.narrow then
        at(row.info, row, cols.infoX)
        row.info:SetWidth(cols.infoW)
    end
    at(row.zone, row, cols.zoneX)
    row.zone:SetWidth(cols.zoneW)
    if cols.profX then
        for i = 1, 2 do
            local x0 = cols.profX + (i - 1) * (cols.profW + 4)
            at(row["prof" .. i .. "Icon"], row, x0)
            at(row["prof" .. i], row, x0 + 18)
            row["prof" .. i]:SetWidth(cols.profW - 18)
        end
    end
end

-- The rank column, for a person's main only (an alt has no authority of its
-- own): a leader's rank and team ("Conclave · Orange"), an unmapped rank's
-- name, why an alt isn't linked. Raiders and friends: their section says it.
local GOLD = "|cffffd100"
local function role(el)
    if el.kind ~= "person" and el.kind ~= "char" then return "" end
    local p = el.person
    if (el.char or p.main) ~= p.main then return "" end
    local c = p.lead or p.main      -- a household's rank is its highest-ranked character's (#5)
    if p.unlinked then return "|cffff8060" .. L("UNLINKED_" .. p.unlinked) .. "|r" end
    if el.section == "direction" then
        return GOLD .. esc(c.rank) .. "|r" .. (p.leads and (" · " .. Annuaire.TeamText(p.leads)) or "")
    end
    if el.section == "unknown" then return GOLD .. esc(c.rank) .. "|r" end
    return ""
end

-- The zone column: where the character is. A main shown through its alt
-- has none: the alt's row under it has the alt's.
local function zone(el, c)
    if el.kind == "person" and el.active then return "" end
    if (c.zone or "") == "" then return "" end
    return c.online and esc(c.zone) or ("|cff808080" .. esc(c.zone) .. "|r")
end

local rowsMade = setmetatable({}, { __mode = "k" })

-- A section header's count: the online persons over all; under the online
-- filter, "N joueurs en ligne", nothing when nobody is.
local function count(el)
    if not (panel and panel.st and (panel.st.online or panel.st.near)) then return L("COUNT_ONLINE", el.online, el.total) end
    if el.online == 0 then return "" end
    return el.online == 1 and L("COUNT_PLAYERS_ONE") or L("COUNT_PLAYERS", el.online)
end

function Annuaire.InitRow(row, el)
    if not row.name then
        buildRow(row)
        rowsMade[row] = true
    end
    row.el = el
    local isHeader = el.kind == "header"
    for _, k in ipairs(HEADER_PARTS) do row[k]:SetShown(isHeader) end
    if isHeader then
        row.fold:Hide()
        row.select:Hide()
    end
    for _, k in ipairs(CHAR_PARTS) do row[k]:SetShown(not isHeader) end
    if isHeader then
        local c = Directory.SECTION_COLORS[el.key] or { 1, 1, 1 }
        for _, k in ipairs({ "hLeft", "hRight", "hMiddle" }) do row[k]:SetVertexColor(c[1], c[2], c[3]) end
        row.toggle:SetTexture(el.open and ART.minus or ART.plus)
        row.hName:SetText(L("SECTION_" .. el.key))
        row.toggle:SetShown(not el.passive)
        row.hCount:SetText(el.passive and "" or count(el))
        return
    end
    local alt, person = el.kind == "alt", el.kind == "person"
    local c = el.char or el.person.main
    local cols = panel and panel.cols or Annuaire.Columns()
    place(row, el, cols)
    row.stripe:SetShown(el.odd == true)
    row.dot:SetShown(not alt and (c.online or el.active ~= nil))
    row.iconDot:SetShown(alt and c.online == true)
    row.treeV:SetShown(alt)
    row.treeH:SetShown(alt)
    row.level:SetText(c.level and tostring(c.level) or "")
    local folds = person and el.alts > 0
    row.chevron:SetShown(folds)
    row.fold:SetShown(folds and PP.ArmoryDrawer.On())
    row.select:SetShown(PP.ArmoryDrawer.IsSelected(el))
    if folds then row.chevron:SetTexCoord(unpack(el.open and ART.arrowDown or ART.arrowRight)) end
    Annuaire.ClassIcon(row.icon, c.classToken)
    row.name:SetText(Annuaire.Name(c, (person and el.active) and true or nil))
    row.info:SetShown(not cols.narrow)
    row.info:SetText(role(el))
    row.zone:SetText(zone(el, c))
    -- The row's own character's professions (the main's on a person's row),
    -- greyed like its zone when it's offline.
    local lit = c.online or (person and el.active ~= nil)
    for i = 1, 2 do
        local pr = c.profs and c.profs[i]
        local icon, text = row["prof" .. i .. "Icon"], row["prof" .. i]
        icon:SetShown(pr ~= nil and cols.profX ~= nil)
        text:SetShown(pr ~= nil and cols.profNames == true)
        if pr then
            icon:SetTexture(Annuaire.ProfIcon(pr.id))
            icon:SetVertexColor(lit and 1 or 0.5, lit and 1 or 0.5, lit and 1 or 0.5)
            text:SetText(lit and esc(pr.name) or ("|cff808080" .. esc(pr.name) .. "|r"))
        end
    end
end

--------------------------------------------------------------------------------
-- The panel
--------------------------------------------------------------------------------

local function checkbox(parent)
    local cb = API.SafeFrame("CheckButton", parent, "UICheckButtonTemplate", "text")
    cb:SetSize(24, 24)
    return cb
end

-- A column header, in the roster's art. With a sort key it's a button: a
-- click sorts by its column (#43), its arrow shows the order.
local function colHeader(bar, sortKey)
    local h = CreateFrame(sortKey and "Button" or "Frame", nil, bar)
    h:SetHeight(Annuaire.COLBAR_H)
    local l = h:CreateTexture(nil, "BACKGROUND")
    l:SetTexture(ART.columns)
    l:SetTexCoord(unpack(ART.colLeft))
    l:SetSize(5, Annuaire.COLBAR_H)
    l:SetPoint("TOPLEFT", h, "TOPLEFT")
    local r = h:CreateTexture(nil, "BACKGROUND")
    r:SetTexture(ART.columns)
    r:SetTexCoord(unpack(ART.colRight))
    r:SetSize(4, Annuaire.COLBAR_H)
    r:SetPoint("TOPRIGHT", h, "TOPRIGHT")
    local m = h:CreateTexture(nil, "BACKGROUND")
    m:SetTexture(ART.columns)
    m:SetTexCoord(unpack(ART.colMiddle))
    m:SetPoint("TOPLEFT", l, "TOPRIGHT")
    m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
    h.text = font(h, "GameFontHighlightSmall", "LEFT")
    h.text:SetPoint("LEFT", h, "LEFT", 8, 0)
    h.text:SetPoint("RIGHT", h, "RIGHT", -4, 0)
    h.text:SetWordWrap(false)
    if not sortKey then return h end
    h.sortKey = sortKey
    -- The roster's header highlight (ColumnDisplayButtonNoScriptsTemplate).
    local hl = h:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture(ART.colHighlight)
    hl:SetBlendMode("ADD")
    hl:SetPoint("TOPLEFT", l, "TOPLEFT", 0, 4)
    hl:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, -6)
    h.arrow = h:CreateTexture(nil, "ARTWORK")
    h.arrow:SetTexture(ART.sortArrow)
    h.arrow:SetSize(9, 8)
    h.arrow:Hide()
    h:SetScript("OnClick", function(self) Annuaire.SortBy(self.sortKey) end)
    h:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.text:GetText() or "", 1, 1, 1)
        GameTooltip:AddLine(L("SORT_HINT"), nil, nil, nil, true)
        -- The Direction's own order: by rank, or by name with one row per
        -- character (Codex, #44).
        GameTooltip:AddLine(L(not view.who and Annuaire.ShowMains() and "SORT_DIRECTION" or "SORT_DIRECTION_NAMES"), nil, nil, nil, true)
        GameTooltip:Show()
    end)
    h:SetScript("OnLeave", hideTip)
    return h
end

-- A header's arrow, after its text, when the list is sorted by its column;
-- the text gives way to it.
local function markSort(h, sort)
    local on = h.sortKey ~= nil and sort.by == h.sortKey
    h.text:ClearAllPoints()
    h.text:SetPoint("LEFT", h, "LEFT", 8, 0)
    h.text:SetPoint("RIGHT", h, "RIGHT", on and -16 or -4, 0)
    if not h.arrow then return end
    h.arrow:SetShown(on)
    if not on then return end
    h.arrow:SetTexCoord(unpack(sort.desc and ART.sortDown or ART.sortUp))
    local room = math.max(0, (h:GetWidth() or 0) - 8 - 16)
    local w = h.text:GetUnboundedStringWidth() or 0
    h.arrow:ClearAllPoints()
    h.arrow:SetPoint("LEFT", h, "LEFT", 8 + math.min(w, room) + 3, -1)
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
    -- The group board (#6): the game's group finder, opened on our tab.
    local groups = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    groups:SetSize(96, 22)
    groups:SetPoint("RIGHT", teams, "LEFT", -6, 0)
    groups:SetScript("OnClick", function() PP.FinderTab.Open() end)
    panel.groups = groups
    -- The banks (#189): our bank window.
    local bank = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    bank:SetSize(96, 22)
    bank:SetScript("OnClick", function() PP.BankPanel.Toggle() end)
    panel.bank = bank
    -- The views (#294, #165), in the guild window: a menu, as a button each
    -- wouldn't fit; ParsePartout's own window has tabs.
    local menu = Annuaire.Template("WowStyle1DropdownTemplate", nil)
    local views = CreateFrame(menu and "DropdownButton" or "Button", nil, panel, menu or "UIPanelButtonTemplate")
    views:SetSize(116, 22)
    if menu then
        views:SetupMenu(function(_, root)
            for _, v in ipairs(Annuaire.Views()) do
                local item = root:CreateRadio(v.label(), function() return Annuaire.View() == v.key end, function()
                    if v.on() then Annuaire.ShowView(v.key) end
                end)
                if v.tip then item:SetTooltip(function(tip) tip:SetText(L(v.tip), 1, 1, 1, 1, true) end) end
            end
        end)
    else
        -- No such template on this client: a click goes to the next one.
        views:SetScript("OnClick", function()
            local there = Annuaire.Views()
            for i, v in ipairs(there) do
                if v.key == Annuaire.View() then return Annuaire.ShowView((there[i + 1] or there[1]).key) end
            end
        end)
    end
    views.native = menu ~= nil          -- never `menu`: the template keeps its open menu there
    panel.viewsButton = views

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
    local mains = checkbox(panel)
    mains:SetScript("OnClick", function(self) PP.Settings.SetShowMains(self:GetChecked() == true) end)
    panel.mains = mains
    local cap = checkbox(panel)
    cap:SetScript("OnClick", function(self) Annuaire.SetFilter("cap", self:GetChecked()) end)
    panel.cap = cap
    local near = checkbox(panel)
    near:SetScript("OnClick", function(self) Annuaire.SetFilter("near", self:GetChecked()) end)
    near:SetScript("OnEnter", function(self)
        local r = Annuaire.NearRange()
        if not r then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L("FILTER_NEAR", Annuaire.NEAR))
        GameTooltip:AddLine(L("FILTER_NEAR_TIP", r[1], r[2]), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    near:SetScript("OnLeave", function() GameTooltip:Hide() end)
    panel.near = near
    -- In their place while the list shows who a count is (#294).
    local all = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    all:SetSize(120, 22)
    all:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -Annuaire.CONTROLS_Y + 1)
    all:SetScript("OnClick", function() Annuaire.EndWho() end)
    panel.whoAll = all
    panel.whoText = font(panel, "GameFontNormal", "LEFT")
    panel.whoText:SetPoint("LEFT", search, "RIGHT", 14, 0)
    panel.whoText:SetPoint("RIGHT", all, "LEFT", -8, 0)
    panel.whoText:SetWordWrap(false)

    -- The list's area: the column headers, then the list. The inside drawer
    -- narrows both (Drawers.lua).
    local body = CreateFrame("Frame", nil, panel)
    panel.body = body
    body:SetScript("OnSizeChanged", function() Annuaire.Reflow() end)
    local bar = CreateFrame("Frame", nil, body)
    bar:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", body, "TOPRIGHT", -16, 0)
    bar:SetHeight(Annuaire.COLBAR_H)
    panel.colbar = bar
    panel.colLevel, panel.colName = colHeader(bar, "level"), colHeader(bar, "name")
    panel.colInfo, panel.colZone, panel.colProf = colHeader(bar, "rank"), colHeader(bar, "zone"), colHeader(bar)
    local box = CreateFrame("Frame", nil, body, "WowScrollBoxList")
    box:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -Annuaire.COLBAR_H - 2)
    box:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -16, 0)
    local scroll = CreateFrame("EventFrame", nil, body, "MinimalScrollBar")
    scroll:SetPoint("TOPLEFT", box, "TOPRIGHT", 4, 0)
    scroll:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 4, 0)
    local list = CreateScrollBoxListLinearView()
    list:SetElementExtent(Annuaire.ROW_HEIGHT)
    list:SetElementInitializer("Button", Annuaire.InitRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(box, scroll, list)
    panel.box = box
    panel.empty = font(body, "GameFontDisable", "CENTER")
    panel.empty:SetPoint("LEFT", body, "LEFT", 20, 0)
    panel.empty:SetPoint("RIGHT", body, "RIGHT", -20, 0)

    -- The footer: the guild in numbers on the left, when the roster was read
    -- on the right; a stale list's warning takes the whole line.
    panel.stamp = font(panel, "GameFontDisableSmall", "RIGHT")
    panel.stamp:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, 6)
    panel.footer = font(panel, "GameFontDisableSmall", "LEFT")
    panel.footer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 12, 6)
    panel.footer:SetPoint("RIGHT", panel.stamp, "LEFT", -12, 0)
    panel.footer:SetWordWrap(false)

    panel:SetScript("OnSizeChanged", function() Annuaire.Refresh() end)
    panel:SetScript("OnHide", function()
        hideTip()
        PP.ArmoryDrawer.Hide()                          -- #134: it goes with the panel
    end)
end

-- Moves the panel into a host: "window" (ParsePartout's window, its title
-- bar names the directory and its portrait is the emblem) or "guild" (the
-- guild window's tab). `edge` is the frame an outside drawer slides from.
function Annuaire.Mount(host, level, kind, edge)
    if not panel then build() end
    if kind ~= hostKind then endWho() end       -- that list belongs to the window it was opened in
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
    PP.ArmoryDrawer.Attach(panel, kind, kind == "guild" and (host:GetParent() or host) or edge)
    panel:Show()
    Annuaire.Refresh()
    PP.Accounts.Shown()
end

function Annuaire.Panel() return panel end
function Annuaire.HostKind() return panel and panel:IsShown() and hostKind or nil end

-- The footer's numbers, in white. With the server's account count
-- (Accounts.lua, #27): mains = accounts, alts = players - accounts, then the
-- alts the notes link (Directory.Stats). Before it, or while its players
-- aren't the roster's characters: the linked alts alone.
-- The minimap tooltip shows the same line.
local function num(n) return "|cffffffff" .. n .. "|r" end
function Annuaire.StatsText(s)
    local acc, text = PP.Accounts.Current(s.chars), nil
    if acc then
        text = L("FOOTER_STATS", num(s.chars), num(acc.accounts), num(acc.players - acc.accounts))
        if s.alts > 0 then text = text .. L(s.alts == 1 and "FOOTER_LINKED_ONE" or "FOOTER_LINKED", num(s.alts)) end
    else
        text = L("FOOTER_STATS_NOTES", num(s.chars), num(s.alts))
    end
    if s.unlinked > 0 then text = text .. L("FOOTER_UNLINKED", num(s.unlinked)) end
    return text
end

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
Annuaire.Why = why

-- The column headers over the rows' columns.
local function layOutHeaders(cols)
    local function span(h, from, to)
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", panel.colbar, "TOPLEFT", from, 0)
        h:SetWidth(math.max(8, to - from))
    end
    span(panel.colLevel, 0, 58)
    local nameEnd = (cols.narrow and cols.zoneX or cols.infoX) - 4
    span(panel.colName, 56, nameEnd + 2)
    if not cols.narrow then span(panel.colInfo, cols.infoX - 4, cols.zoneX - 2) end
    panel.colInfo:SetShown(not cols.narrow)
    span(panel.colZone, cols.zoneX - 4, (cols.profX and cols.profX - 6 or cols.right + 8))
    if cols.profX then span(panel.colProf, cols.profX - 4, cols.right + 8) end
    panel.colProf:SetShown(cols.profX ~= nil)
    panel.colLevel.text:SetText(L("COL_LEVEL"))
    panel.colName.text:SetText(L("COL_NAME"))
    panel.colInfo.text:SetText(L("COL_ROLE"))
    panel.colZone.text:SetText(L("COL_ZONE"))
    panel.colProf.text:SetText(L("COL_PROFS"))
    local sort = Annuaire.Sort()
    for _, h in ipairs({ panel.colLevel, panel.colName, panel.colInfo, panel.colZone }) do markSort(h, sort) end
end

local function layOut()
    local w = panel.body:GetWidth() or 0
    panel.laidOutAt = w
    panel.cols = Annuaire.Columns(w)
    panel.narrow = panel.cols.narrow == true
    layOutHeaders(panel.cols)
end

local function setItems(items)
    local constants = rawget(_G, "ScrollBoxConstants")
    local keep = not view.toTop         -- another list (#294) starts at its top
    view.toTop = nil
    panel.box:SetDataProvider(CreateDataProvider(items), keep and constants and constants.RetainScrollPosition or false)
end

-- The list's width changed (the inside drawer sliding, the window maximized):
-- the rows on screen are laid out again at once, without rebuilding the list
-- (Codex, #21).
-- The Armory sheet's selection on the rows shown, without redrawing the list
-- (#134: opening it changes no view state).
function Annuaire.MarkSelection()
    for row in pairs(rowsMade) do
        if row.select then row.select:SetShown(row.el ~= nil and PP.ArmoryDrawer.IsSelected(row.el)) end
    end
end

function Annuaire.Reflow()
    if not panel or not panel:IsVisible() then return end
    if (panel.body:GetWidth() or 0) == panel.laidOutAt then return end
    layOut()
    for row in pairs(rowsMade) do
        if row.el and row.el.kind ~= "header" and row:IsShown() then Annuaire.InitRow(row, row.el) end
    end
end

-- The filters' row: each checkbox after the previous one's label; the search
-- box gives up width when the labels need it (French is longer), then the
-- level filter its last word (#170: four of them).
Annuaire.SEARCH_MIN = 90
local function layOutFilters()
    local function labelW(cb)
        local fs = cb.text
        local w = fs and fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()
        return (type(w) == "number" and w > 0) and w or 100
    end
    local pw = panel:GetWidth() or 0
    local w1, w2, w3, w4
    local function room()
        w1, w2, w3, w4 = labelW(panel.online), labelW(panel.mains), labelW(panel.cap), labelW(panel.near)
        return pw - 16 - 12 - (24 + w1 + 10) - (24 + w2 + 10) - (24 + w3 + 10) - (24 + w4) - 10
    end
    local free = room()
    if pw > 0 and free < Annuaire.SEARCH_MIN then
        panel.cap.text:SetText(L("FILTER_CAP_SHORT", API.LevelCap()))
        free = room()
    end
    panel.search:SetWidth(pw > 0 and math.max(Annuaire.SEARCH_MIN, math.min(170, free)) or 170)
    panel.mains:ClearAllPoints()
    panel.mains:SetPoint("LEFT", panel.online, "RIGHT", w1 + 10, 0)
    panel.cap:ClearAllPoints()
    panel.cap:SetPoint("LEFT", panel.mains, "RIGHT", w2 + 10, 0)
    panel.near:ClearAllPoints()
    panel.near:SetPoint("LEFT", panel.cap, "RIGHT", w3 + 10, 0)
end

-- The row above the list: the search with the filters, or with who is shown
-- (#294); nothing in another view.
local function layOutControls(model, other)
    local who = view.who
    for _, cb in ipairs({ panel.online, panel.mains, panel.cap, panel.near }) do cb:SetShown(not other and not who) end
    panel.search:SetShown(not other)
    panel.whoAll:SetShown(who ~= nil)
    panel.whoText:SetShown(who ~= nil)
    if other then return end
    if not who then return layOutFilters() end
    panel.search:SetWidth(170)
    panel.whoAll:SetText(L("OVERVIEW_SHOW_ALL"))
    local n = 0
    for _ in pairs(panel.st.who) do n = n + 1 end
    panel.whoText:SetText(L("OVERVIEW_WHO", PP.OverviewPanel.Label(who, model and PP.Overview.Build(model)), n))
end

-- The title gives way to the buttons: hidden when it doesn't fit beside them
-- (five in the guild window, in French).
local function layOutTitle()
    local taken = 0
    for _, b in ipairs({ panel.versions, panel.teams, panel.groups, panel.bank, panel.viewsButton }) do
        if b:IsShown() then taken = taken + (b:GetWidth() or 0) + 6 end
    end
    local w = panel:GetWidth() or 0
    local room = w - (hostKind == "guild" and 48 or 60) - 10 - taken
    panel.title:SetShown(w <= 0 or (panel.title:GetUnboundedStringWidth() or 0) <= room)
end

-- The guild window's menu of views: its text is the one shown, read again only
-- when it, the views or the language changed (an open menu isn't replaced
-- under the pointer by a roster read).
local function drawViewsButton(shown)
    local b, labels, now = panel.viewsButton, {}, nil
    for i, v in ipairs(Annuaire.Views()) do
        labels[i] = v.label()
        if v.key == shown then now = labels[i] end
    end
    b:SetShown(hostKind == "guild" and #labels > 1)
    local sig = table.concat(labels, "/") .. "=" .. now
    if not b:IsShown() or sig == b.sig then return end
    b.sig = sig
    if b.native then b:GenerateMenu() else b:SetText(now) end
end

-- Redraws every text and the list. Cheap enough to run on each roster read
-- (one a second at most, Roster.lua) while the panel is shown. `same`: a read
-- that changed nothing (#89), so the list, and the tooltip of the row under the
-- pointer, are kept; the ages, the buttons and the drawers are read again.
-- Any other refresh owes the list, one while the panel is hidden too.
local owed, drawnPack = true, nil
function Annuaire.Refresh(same)
    if same ~= true then owed = true end
    syncViews()
    if not panel or not panel:IsVisible() then return end
    PP.Armory.Shown()   -- the first time: the Armory pack (#36), with its setting on
    syncViews()         -- the raid progress comes with it (#165)
    local pack = PP.Armory.Data()
    local keep = not owed and pack == drawnPack      -- another view always owes it
    if tipOwner and not keep then hideTip() end
    local Roster = PP.Roster
    local guild = Roster.Guild()
    panel.title:SetText(hostKind == "guild" and L("ANNUAIRE_TITLE") or esc(guild or L("ANNUAIRE_TITLE")))
    panel.teams:SetText(L("BUTTON_TEAMS"))
    panel.groups:SetText(L("BUTTON_GROUPS"))
    panel.groups:SetShown(PP.GroupesLive.On())
    -- Left of Groupes, or of Équipes when Groupes is hidden (V11); shown while
    -- the banks are on and the player may see at least one.
    local banks = PP.BankLive.Banks()
    panel.bank:SetText(L("BUTTON_BANK"))
    panel.bank:SetShown(banks ~= nil and #banks > 0)
    panel.bank:ClearAllPoints()
    panel.bank:SetPoint("RIGHT", panel.groups:IsShown() and panel.groups or panel.teams, "LEFT", -6, 0)
    panel.versions:SetText(L("BUTTON_VERSIONS"))
    panel.versions:SetShown(PP.MayCheckVersions())
    panel.teams:ClearAllPoints()
    if panel.versions:IsShown() then
        panel.teams:SetPoint("RIGHT", panel.versions, "LEFT", -6, 0)
    else
        panel.teams:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -12)
    end
    local shown = Annuaire.View()
    local other = shown ~= "list"
    drawViewsButton(shown)
    panel.viewsButton:ClearAllPoints()
    panel.viewsButton:SetPoint("RIGHT", (panel.bank:IsShown() and panel.bank) or (panel.groups:IsShown() and panel.groups)
        or panel.teams, "LEFT", -6, 0)
    layOutTitle()
    local open = PP.Drawers.Current()
    if open == "teams" then panel.teams:LockHighlight() else panel.teams:UnlockHighlight() end
    if open == "versions" then panel.versions:LockHighlight() else panel.versions:UnlockHighlight() end

    local model, reason, at = Roster.Model()
    if not guild then model = nil end
    local st = Annuaire.ViewState(model)
    panel.st = st
    local levelCap = API.LevelCap()
    panel.online.text:SetText(L("FILTER_ONLINE"))
    -- The search box's grey hint (InputBoxInstructionsTemplate's FontString).
    local hint = panel.search.Instructions
    if type(hint) == "table" then hint:SetText(L("SEARCH_HINT")) end
    panel.online:SetChecked(st.online)
    panel.mains.text:SetText(L("FILTER_MAINS"))
    panel.mains:SetChecked(st.mains)
    panel.cap.text:SetText(L("FILTER_CAP", levelCap))
    panel.cap:SetChecked(st.cap)
    panel.near.text:SetText(L("FILTER_NEAR", Annuaire.NEAR))
    panel.near:SetChecked(saved().near == true)
    layOutControls(model, other)
    -- Its character no longer one of those shown (#294): the sheet closes.
    local sheet = PP.ArmoryDrawer.Selected()
    if st.who and sheet and not sheet.demo and not st.who[sheet.guid] then PP.ArmoryDrawer.Hide() end

    panel.body:SetShown(not other)
    local items = {}
    if model and not reason then
        -- Forget the persons no longer in the guild (only on a complete read).
        for guid in pairs(st.open) do
            local p = model.personOf[guid]
            if not (p and p.guid == guid) then st.open[guid] = nil end
        end
    end
    local notice = not model and why(guild and reason or (reason == "notours" and reason) or "noguild") or nil
    if shown == "overview" then
        PP.OverviewPanel.Show(panel, model, levelCap, notice, view.capOnly == true)
    else
        PP.OverviewPanel.Hide()
    end
    if shown == "progress" then PP.ProgressPanel.Show(panel) else PP.ProgressPanel.Hide() end
    -- Kept, the rows drawn follow a width that changed.
    if keep then Annuaire.Reflow() elseif not other then layOut() end
    if model and not other and not keep then
        items = Directory.Flatten(model, st, levelCap)
        local odd = false
        for _, it in ipairs(items) do
            if it.kind == "header" then odd = false else odd = not odd; it.odd = odd end
        end
    end
    if not other and not keep then
        owed, drawnPack = false, pack
        panel.items = items
        setItems(items)
        panel.colbar:SetShown(#items > 0)
        local empty = notice
        if model and #items == 0 then empty = st.search:match("%S") and L("EMPTY_SEARCH") or L("EMPTY_FILTERS") end
        panel.empty:SetText(empty or "")
        panel.empty:SetShown(empty ~= nil)
    end
    -- The Armory pack's date (#36) after the stamp, alone over a stale list.
    local armory = PP.Armory.FooterText()
    if model and reason then
        panel.footer:SetText("|cffff8060" .. L("NOTICE_STALE", why(reason), Annuaire.Ago(at)) .. "|r")
        panel.stamp:SetText(armory or "")
    elseif model then
        panel.footer:SetText(Annuaire.StatsText(Directory.Stats(model)))
        panel.stamp:SetText(L("FOOTER_UPDATED", Annuaire.Ago(at)) .. (armory and ("  ·  " .. armory) or ""))
    else
        panel.footer:SetText("")
        panel.stamp:SetText("")
    end
    PP.Drawers.Refresh()
end

PP.Roster.OnChange(function(what)
    if what == "guild" then endWho() end        -- another guild's: nobody clicked there (#294)
    Annuaire.Refresh(what == "same")
end)

-- A level gained: the "Mon niveau" filter follows it.
local levels = CreateFrame("Frame")
levels:SetScript("OnEvent", function(_, _, level)
    if not API.IsSecret(level) and type(level) == "number" then view.level = level end
    if saved().near then Annuaire.Refresh() end
end)
API.RegisterEvents(levels, { "PLAYER_LEVEL_UP" })

Annuaire._test = {
    panel = function() return panel end,
    view = function() return view end,
    reset = function() panel, hostKind, view, owed = nil, nil, { search = "" }, true end,
}
