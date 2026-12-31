-- QuickJoinPanel.lua: the « Rejoindre » page on the Social window (#171,
-- docs/QUICK-JOIN.md section 2), as Retail's Quick Join: one row per listed
-- group, the people we know on the left, the activity on the right; pick a
-- row, then « S'inscrire ». Its tab, place and closing are SocialTab.lua's.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local QJ = PP.QuickJoin
local Live = PP.QuickJoinLive
local L = function(...) return PP.L(...) end
local Panel = {}
PP.QuickJoinPanel = Panel

Panel.ATLAS = "friends-icon-tab-quickjoin"      -- the game's own tab icon for it
Panel.ICON = "Interface\\AddOns\\ParsePartout\\Media\\Logo"
-- The cards of the game's own page (QuickJoinSocialView.xml) and its icon for a listed group (QuickJoin.lua).
Panel.CARD, Panel.CARD_LIT, Panel.GROUP = "friends-card-quickJoin", "friends-card-quickJoin-selected", "socialqueuing-icon-group"
Panel.GAP = 3               -- between two cards
Panel.NAMES = 3             -- people named on a row; the others as "+2"
Panel.LINE = 16             -- a line's height
Panel.NAME_W = 150
Panel.ACTIVITY_X = 8 + Panel.NAME_W + 4 + 20 + 6     -- after the names and the icon
Panel.TICK = 30             -- s between two redraws of the listings' age
Panel.FRIEND = "ff82c5ff"   -- a friend's name, the game's own Battle.net blue
Panel.ROLES = { TANK = "t", HEALER = "h", DAMAGER = "d" }
Panel.REASONS = { held = "QUICKJOIN_WHY_HELD", closed = "QUICKJOIN_WHY_CLOSED", details = "QUICKJOIN_WHY_DETAILS",
                  name = "QUICKJOIN_WHY_NAME", combat = "QUICKJOIN_WHY_COMBAT", grouped = "QUICKJOIN_WHY_GROUPED",
                  gone = "QUICKJOIN_WHY_GONE", changed = "QUICKJOIN_WHY_CHANGED", unavailable = "QUICKJOIN_UNAVAILABLE",
                  failed = "QUICKJOIN_WHY_FAILED" }

local page, entry
local rows = {}
local view = {}        -- picked (the group, as it was drawn), message (the last refusal), asked (the last request: guid, who), focus (a group to pick and
                       -- bring in sight, from the toast), answered (the demo's question)

local font = PP.Annuaire.Font
local function esc(s) return PP.Annuaire.Esc(s) end
local function grey(s) return "|cff9d9d9d" .. s .. "|r" end

local function personText(p)
    if p.tie == "friend" then return "|c" .. Panel.FRIEND .. esc(p.name) .. "|r" end
    return PP.Annuaire.Name(p, true)
end

local function atlas(tex, name)
    local ct = rawget(_G, "C_Texture")
    if type(ct) == "table" and ct.GetAtlasInfo and ct.GetAtlasInfo(name) then
        tex:SetAtlas(name)
        return true
    end
    return false
end

Panel.Person, Panel.Grey, Panel.SetAtlas = personText, grey, atlas      -- the toast's too

function Panel.Activity(row) return row.names[1] and esc(row.names[1]) or L("QUICKJOIN_FINDER") end
-- « +2 activités » after the first one, or "".
function Panel.More(row)
    local n = #row.names - 1
    return n > 0 and grey(L(n == 1 and "QUICKJOIN_MORE_ONE" or "QUICKJOIN_MORE", n)) or ""
end
function Panel.Size(row) return L(row.size == 1 and "QUICKJOIN_ONE" or "QUICKJOIN_SIZE", row.size) end

function Panel.IsShown() return page ~= nil and page:IsVisible() end

-- The activity's name gives way to « +2 activités » after it, never the other way.
local function fit(r)
    local more = r.more:GetText() or ""
    local room = page.content:GetWidth() - Panel.ACTIVITY_X - 8
    if more ~= "" then room = room - math.ceil(r.more:GetUnboundedStringWidth() or 0) - 6 end
    r.activity:SetWidth(math.max(1, math.min(room, math.ceil(r.activity:GetUnboundedStringWidth() or 0) + 1)))
end
local function agoText(row) return row.at and PP.Annuaire.Ago(row.at, GetTime()) or nil end

-- A role ("t", "h", "d") with the group finder's own small icon before its name;
-- or, for a member of that `level`, as the finder's own tooltip: « Niv. 60 » and
-- the icon, last in the right column so that they line up.
local ICONS = { t = "UI-LFG-RoleIcon-Tank-Micro-GroupFinder", h = "UI-LFG-RoleIcon-Healer-Micro-GroupFinder",
                d = "UI-LFG-RoleIcon-DPS-Micro-GroupFinder" }
local function roleText(k, level)
    local ct = rawget(_G, "C_Texture")
    local there = type(ct) == "table" and ct.GetAtlasInfo and ct.GetAtlasInfo(ICONS[k])
    local icon = there and "|A:" .. ICONS[k] .. ":14:14|a"
    if level then return L("QUICKJOIN_LEVEL", level) .. " " .. (icon or L("GROUPS_ROLE_" .. k)) end
    return (icon and icon .. " " or "") .. L("GROUPS_ROLE_" .. k)
end

-- Why a group ({ guid }) can't be asked.
local function reason(why, g)
    if why == "held" then return L("QUICKJOIN_WHY_HELD", Live.Left(g)) end
    return L(Panel.REASONS[why])
end

-- `r`: a frame with its `row` (a card, or the toast), and `hint`, what a click does.
local function tooltip(r)
    local row = r.row
    if not row then return end
    local d = Live.Details(row)
    -- A card's opens past the window's side tabs, clear of them and of the close button.
    local tabs, own = not r.hint and entry.tab and entry.tab:GetRight(), r:GetRight()
    GameTooltip:SetOwner(r, "ANCHOR_RIGHT", tabs and own and math.max(0, tabs - own) or 0, 0)
    GameTooltip:SetText(row.names[1] and esc(row.names[1]) or L("QUICKJOIN_FINDER"), 1, 0.82, 0)
    for i = 2, #row.names do GameTooltip:AddLine(esc(row.names[i]), 1, 0.82, 0) end
    local named = {}
    for _, m in ipairs(d.members) do named[m.name] = true end
    local below = d.leader and named[d.leader.name]         -- the client may give the members without them
    if d.leader then named[d.leader.name] = true end
    if d.leader then
        GameTooltip:AddLine(" ")
        local who = PP.Annuaire.Name(d.leader, true)
        if below then          -- their level and place are on their line below
            GameTooltip:AddLine(L("QUICKJOIN_LEADER", who), 1, 1, 1)
        else
            GameTooltip:AddDoubleLine(d.leader.level and L("QUICKJOIN_LEADER_LEVEL", who, d.leader.level) or L("QUICKJOIN_LEADER", who),
                                      grey(esc(d.zones[d.leader.name] or " ")), 1, 1, 1)
        end
    end
    -- Whom we know, whole: a row cuts a long name and counts those past the third.
    for _, p in ipairs(row.known) do
        if not named[p.name] then GameTooltip:AddDoubleLine(personText(p), grey(esc(d.zones[p.name] or " ")), 1, 1, 1) end
    end
    if d.comment then GameTooltip:AddLine(d.comment, 0.75, 0.75, 0.75, true) end
    if agoText(row) then GameTooltip:AddLine(L("QUICKJOIN_LISTED", agoText(row)), 0.6, 0.6, 0.6) end
    if row.listed then
        local max = row.max and row.max < math.huge and row.max
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(max and L("QUICKJOIN_SIZE_OF", row.size, max) or Panel.Size(row), 1, 0.82, 0)
    end
    if #d.members > 0 then
        -- Name, place, level, role: a place not told is a dash, unless none is.
        local placed = false
        for _, m in ipairs(d.members) do placed = placed or d.zones[m.name] ~= nil end
        for _, m in ipairs(d.members) do
            local role = Panel.ROLES[m.role or ""]
            local right = role and roleText(role, m.level) or m.level and L("QUICKJOIN_LEVEL", m.level) or " "
            if placed then right = grey(esc(d.zones[m.name] or "—")) .. "   " .. right end
            GameTooltip:AddDoubleLine(PP.Annuaire.Name(m, true), right, 1, 1, 1, 0.8, 0.8, 0.8)
        end
    elseif d.counts then
        for _, k in ipairs({ "t", "h", "d" }) do
            if type(d.counts[k]) == "number" then
                GameTooltip:AddDoubleLine(roleText(k), tostring(d.counts[k]), 1, 1, 1, 0.8, 0.8, 0.8)
            end
        end
    end
    local why = Live.Blocked(row)
    r.counting, r.since = why == "held", 0
    if why then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(reason(why, row), 1, 0.6, 0.2, true)
    end
    if r.hint then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L(r.hint), 0.1, 1, 0.1)
    end
    GameTooltip:Show()
end

-- A card's or the toast's OnUpdate: the seconds left before asking again, counted
-- down under the pointer, and gone once they are over.
local function tick(r, dt)
    if not (r.counting and GameTooltip:IsShown() and GameTooltip:GetOwner() == r) then return end
    r.since = r.since + dt
    if r.since >= 1 then tooltip(r) end
end

Panel.Tooltip, Panel.Tick = tooltip, tick

-- « Chuchoter » only, as Retail's: the game's whole player menu has its own
-- request to join, a way past the 60 s.
local function menu(r)
    local util = rawget(_G, "MenuUtil")
    local row = r.row
    if not (row and type(util) == "table" and util.CreateContextMenu) then return end
    GameTooltip:Hide()
    local ok, err = pcall(util.CreateContextMenu, r, function(_, root)
        for _, p in ipairs(row.known) do
            if p.full then
                root:CreateButton(L("QUICKJOIN_WHISPER", personText(p)), function()
                    if Live.IsDemo() then return end
                    PP.GroupesLive.Whisper(p.name)
                end)
            end
        end
    end)
    if not ok then API.Fail("quick join menu", err) end
end

local function pick(row) return { guid = row.guid, id = row.id, person = QJ.Through(row).guid } end

function Panel.Pick(row)
    if Live.Blocked(row) then return end
    view.picked = pick(row)
    view.message = nil
    Panel.Redraw()
end

function Panel.Ask()
    if not view.picked then return end
    local g = view.picked
    local ok, why = Live.Ask(g)
    view.picked = nil
    if ok then          -- checked on this very read: they are in it
        view.asked = { guid = g.guid, who = personText(QJ.Person(QJ.Find(Live.Model(), g.guid), g.person)) }
    else
        view.message = reason(why, g)
    end
    Panel.Redraw()
end

local function rowFrame(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, page.content)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.card = r:CreateTexture(nil, "BACKGROUND")
    r.card:SetAllPoints(r)
    if not atlas(r.card, Panel.CARD) then r.card:SetColorTexture(1, 1, 1, 0.05) end
    for _, k in ipairs({ "hover", "picked" }) do
        local t = r:CreateTexture(nil, "BORDER")
        t:SetAllPoints(r)
        if not atlas(t, Panel.CARD_LIT) then t:SetColorTexture(1, 0.82, 0, 0.3) end
        t:SetBlendMode("ADD")
        t:SetAlpha(k == "hover" and 0.5 or 1)
        t:Hide()
        r[k] = t
    end
    r.names = {}
    for n = 1, Panel.NAMES do
        local fs = font(r, "GameFontNormal", "LEFT")
        fs:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -7 - (n - 1) * Panel.LINE)
        fs:SetWidth(Panel.NAME_W)
        fs:SetWordWrap(false)
        r.names[n] = fs
    end
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 18)
    r.icon:SetPoint("TOPLEFT", r, "TOPLEFT", 8 + Panel.NAME_W + 4, -7)
    r.icon:SetShown(atlas(r.icon, Panel.GROUP))
    r.activity = font(r, "GameFontHighlight", "LEFT")
    r.activity:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, 0)
    r.activity:SetWordWrap(false)
    r.more = font(r, "GameFontHighlightSmall", "LEFT")
    r.more:SetPoint("BOTTOMLEFT", r.activity, "BOTTOMRIGHT", 6, 0)
    r.sub = font(r, "GameFontHighlightSmall", "LEFT")
    r.sub:SetPoint("TOPLEFT", r.activity, "BOTTOMLEFT", 0, -4)
    r.sub:SetPoint("RIGHT", r, "RIGHT", -8, 0)
    r:SetScript("OnEnter", function(self)
        self.hover:SetShown(self.row ~= nil and not Live.Blocked(self.row) and not self.picked:IsShown())
        tooltip(self)
    end)
    r:SetScript("OnUpdate", tick)
    r:SetScript("OnLeave", function(self)
        self.hover:Hide()
        GameTooltip:Hide()
    end)
    r:SetScript("OnClick", function(self, button)
        if button == "RightButton" then return menu(self) end
        if self.row then Panel.Pick(self.row) end
    end)
    rows[i] = r
    return r
end

local function drawRow(r, row)
    r.row = row
    local lines = {}
    for i, p in ipairs(row.known) do
        if i > Panel.NAMES then
            lines[#lines] = lines[#lines] .. grey(" +" .. (#row.known - Panel.NAMES))
            break
        end
        lines[#lines + 1] = personText(p)
    end
    for n, fs in ipairs(r.names) do fs:SetText(lines[n] or "") end
    r.activity:SetText(Panel.Activity(row))
    r.more:SetText(Panel.More(row))
    fit(r)
    local held = Live.Held(row)
    -- Without the details, the size is only the people we know: not said. Lighter, as the whole row is dimmed.
    local bits = { row.listed and Panel.Size(row) or "|cffd9d9d9" .. L("QUICKJOIN_WAITING") .. "|r" }
    if held then bits[#bits + 1] = "|r|cff20ff20" .. L("QUICKJOIN_ASKED") elseif agoText(row) then bits[#bits + 1] = agoText(row) end
    r.sub:SetText(grey(table.concat(bits, " · ")))
    r:SetAlpha((Live.Blocked(row) and not held) and 0.6 or 1)
    r.picked:SetShown(view.picked ~= nil and view.picked.guid == row.guid)
    if r.picked:IsShown() then r.hover:Hide() end
    return math.max(#lines, 2) * Panel.LINE + 10
end

-- The question, once per account (docs/QUICK-JOIN.md section 6): a band above
-- the list, until it is answered here or in the options. Returns its height.
local function drawAsk()
    local ask = page.ask
    local open
    if Live.IsDemo() then open = not view.answered else open = PP.db.quickJoinToast == nil end
    ask:SetShown(open)
    if not open then return 0 end
    ask.title:SetText(L("QUICKJOIN_ASK_TITLE"))
    ask.text:SetText(L("QUICKJOIN_ASK"))
    ask.small:SetText(L("QUICKJOIN_ASK_LATER"))
    ask.yes:SetText(L("QUICKJOIN_ASK_YES"))
    ask.no:SetText(L("QUICKJOIN_ASK_NO"))
    local h = 10 + 4 + 4 + 8 + 22 + 10
    for _, k in ipairs({ "title", "text", "small" }) do h = h + math.ceil(ask[k]:GetStringHeight() or 0) end
    ask:SetHeight(h)
    return h + 6
end

-- The demo saves nothing: its « Activer » shows the toast on its second group.
function Panel.Answer(yes)
    if not Live.IsDemo() then return PP.Settings.SetQuickJoinToast(yes) end
    view.answered = true
    Panel.Redraw()
    if yes then PP.QuickJoinToast.Show(Live.Model().rows[2], 0) end
end

function Panel.Redraw()
    if entry and entry.count then
        local n = Live.On() and Live.Count() or 0
        PP.SocialTab.Count(entry, n)
    end
    if not (page and page:IsShown()) then return end
    if not Live.On() then return PP.SocialTab.Hide() end
    local m = Live.Model()
    local focus = view.focus
    view.focus = nil
    local target = focus and QJ.Find(m, focus)
    if target then
        view.message = nil
        if not Live.Blocked(target) then view.picked = pick(target) end
    end
    -- The pick lives as long as what the player saw: the same listing, still
    -- open, and the person the request goes through still in it.
    local through
    if view.picked then
        local row = QJ.Find(m, view.picked.guid)
        if row and row.id == view.picked.id and not Live.Blocked(row) then
            through = QJ.Person(row, view.picked.person)
        end
        if not (through and through.full) then view.picked, through = nil, nil end
    end
    page.title:SetText(L("QUICKJOIN_TITLE"))
    page.sub:SetText(L("QUICKJOIN_SUB"))
    local band = drawAsk()
    page.scroll:SetPoint("TOPLEFT", page, "TOPLEFT", 10, -58 - band)
    page.empty:SetPoint("TOPLEFT", page, "TOPLEFT", 30, -110 - band)
    page.empty:SetPoint("TOPRIGHT", page, "TOPRIGHT", -30, -110 - band)
    local y, at = 0, nil
    for i, row in ipairs(m.rows) do
        local r = rowFrame(i)
        local h = drawRow(r, row)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", page.content, "TOPLEFT", 0, -y)
        r:SetPoint("RIGHT", page.content, "RIGHT", 0, 0)
        r:SetHeight(h)
        r:Show()
        if row == target then at = y end
        if GameTooltip:IsShown() and GameTooltip:GetOwner() == r then tooltip(r) end      -- the pointer on it: this row may be another group now
        y = y + h + Panel.GAP
    end
    for i = #m.rows + 1, #rows do
        if GameTooltip:GetOwner() == rows[i] then GameTooltip:Hide() end
        rows[i]:Hide()
        rows[i].row = nil
    end
    page.content:SetHeight(math.max(1, y))
    page.empty:SetText(L(m.why and "QUICKJOIN_UNAVAILABLE" or "QUICKJOIN_EMPTY"))
    page.empty:SetShown(#m.rows == 0)
    local fits = y <= (page.scroll:GetHeight() or 0)
    page.scroll:SetPoint("BOTTOMRIGHT", page.foot, "TOPRIGHT", fits and -10 or -30, 4)
    if at then page.scroll:SetVerticalScroll(math.max(0, math.min(at, y - (page.scroll:GetHeight() or 0)))) end

    local bar = Live.Barred()
    page.join:SetText(L("QUICKJOIN_JOIN"))
    page.join:SetEnabled(view.picked ~= nil and bar == nil)
    -- What was asked is said until it can be asked again; never a refusal, the client tells none.
    local asked = view.asked and Live.Held(view.asked) and L("QUICKJOIN_ASKED_LINE", view.asked.who)
    local say = view.message or asked or ""
    if #m.rows > 0 then
        say = bar and L(Panel.REASONS[bar]) or view.message or through and L("QUICKJOIN_THROUGH", personText(through))
            or asked or L("QUICKJOIN_PICK")
    end
    page.foot.text:SetText(say)
end

local function build(p)
    page = p
    page.title = font(page, "GameFontNormalLarge", "LEFT")
    page.title:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -14)
    page.sub = font(page, "GameFontHighlightSmall", "LEFT")
    page.sub:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -40)
    page.sub:SetPoint("RIGHT", page, "RIGHT", -14, 0)
    local foot = CreateFrame("Frame", nil, page)
    foot:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
    foot:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    foot:SetHeight(44)
    foot.divider = foot:CreateTexture(nil, "ARTWORK")
    foot.divider:SetColorTexture(1, 0.82, 0, 0.25)
    foot.divider:SetHeight(1)
    foot.divider:SetPoint("TOPLEFT", foot, "TOPLEFT", 12, 0)
    foot.divider:SetPoint("TOPRIGHT", foot, "TOPRIGHT", -12, 0)
    page.foot = foot
    page.join = CreateFrame("Button", nil, foot, "UIPanelButtonTemplate")
    page.join:SetSize(120, 24)
    page.join:SetPoint("RIGHT", foot, "RIGHT", -12, 0)
    page.join:SetScript("OnClick", function() Panel.Ask() end)
    foot.text = foot:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    foot.text:SetJustifyH("LEFT")
    foot.text:SetWordWrap(true)
    foot.text:SetPoint("LEFT", foot, "LEFT", 14, 0)
    foot.text:SetPoint("RIGHT", page.join, "LEFT", -10, 0)

    local ask = CreateFrame("Frame", nil, page)
    ask:SetPoint("TOPLEFT", page, "TOPLEFT", 10, -58)
    ask:SetPoint("RIGHT", page, "RIGHT", -10, 0)
    ask.bg = ask:CreateTexture(nil, "BACKGROUND")
    ask.bg:SetAllPoints(ask)
    ask.bg:SetColorTexture(1, 0.82, 0, 0.08)
    ask.title = font(ask, "GameFontNormal", "LEFT")
    ask.title:SetPoint("TOPLEFT", ask, "TOPLEFT", 12, -10)
    ask.text = font(ask, "GameFontHighlightSmall", "LEFT")
    ask.text:SetPoint("TOPLEFT", ask.title, "BOTTOMLEFT", 0, -4)
    ask.text:SetPoint("RIGHT", ask, "RIGHT", -12, 0)
    ask.text:SetWordWrap(true)
    ask.small = font(ask, "GameFontDisableSmall", "LEFT")
    ask.small:SetPoint("TOPLEFT", ask.text, "BOTTOMLEFT", 0, -4)
    ask.small:SetPoint("RIGHT", ask, "RIGHT", -12, 0)
    ask.small:SetWordWrap(true)
    ask.yes = CreateFrame("Button", nil, ask, "UIPanelButtonTemplate")
    ask.yes:SetSize(150, 22)
    ask.yes:SetPoint("BOTTOMLEFT", ask, "BOTTOMLEFT", 12, 10)
    ask.yes:SetScript("OnClick", function() Panel.Answer(true) end)
    ask.no = CreateFrame("Button", nil, ask, "UIPanelButtonTemplate")
    ask.no:SetSize(110, 22)
    ask.no:SetPoint("LEFT", ask.yes, "RIGHT", 8, 0)
    ask.no:SetScript("OnClick", function() Panel.Answer(false) end)
    page.ask = ask

    page.scroll = CreateFrame("ScrollFrame", nil, page, "ScrollFrameTemplate")
    page.scroll:SetPoint("TOPLEFT", page, "TOPLEFT", 10, -58)
    page.scroll:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT", -30, 4)
    page.content = CreateFrame("Frame", nil, page.scroll)
    page.content:SetSize(360, 1)
    page.scroll:SetScrollChild(page.content)
    page.scroll:HookScript("OnSizeChanged", function(_, w)
        if type(w) ~= "number" or w <= 0 then return end
        page.content:SetWidth(w)
        for _, r in ipairs(rows) do
            if r.row then fit(r) end
        end
    end)
    local sb = page.scroll.ScrollBar
    if type(sb) == "table" and sb.SetHideIfUnscrollable then sb:SetHideIfUnscrollable(true) end
    page.empty = page:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    page.empty:SetWordWrap(true)
    page.empty:SetPoint("TOPLEFT", page, "TOPLEFT", 30, -110)
    page.empty:SetPoint("TOPRIGHT", page, "TOPRIGHT", -30, -110)

    local elapsed = 0
    page:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + (dt or 0)
        if elapsed < Panel.TICK then return end
        elapsed = 0
        Panel.Redraw()
    end)
    page:HookScript("OnHide", function() view.picked, view.message, view.asked, view.focus, view.answered = nil, nil, nil, nil, nil end)
end

-- guid: a group to pick and bring in sight.
function Panel.Open(guid)
    if Live.Native() then return API.Print(L("QUICKJOIN_NATIVE")) end
    if not Live.On() then return API.Print(L("QUICKJOIN_IS_OFF")) end
    view.focus = guid
    if Panel.IsShown() then         -- opening it again would hide it first, and the focus with it
        Panel.Redraw()
        return true
    end
    local ok = PP.SocialTab.Open(entry)
    if not ok then view.focus = nil end
    return ok
end

entry = PP.SocialTab.Add({ key = "quickjoin", order = 1, icon = Panel.ICON, atlas = Panel.ATLAS, counted = true,
    tip = function() return Live.Count() > 0 and L("QUICKJOIN_TIP", Live.Count()) or L("QUICKJOIN_TITLE") end,
    build = build, shown = Live.On, draw = function() Panel.Redraw() end, window = Live.Follow })
Live.OnChange(function() Panel.Redraw() end)

Panel._test = { entry = entry, rows = rows, view = view, page = function() return page end }
