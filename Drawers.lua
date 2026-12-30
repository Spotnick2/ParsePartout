-- Drawers.lua: the Annuaire's two drawers (#18), Équipes and Versions, one
-- open at a time. AltStable's idea, not its code: a drawer slides over 0.2 s
-- (ease-out) inside a clipping frame.
--   - outside: from the standalone window's edge, on its right, or on its
--     left when the right would leave the screen;
--   - inside: in the guild window's tab, within our own panel: the directory
--     narrows beside it, so nothing of Blizzard's moves.
-- Closing a drawer keeps the list's search, scroll and open sections.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API, Directory = PP.API, PP.Directory
local L = PP.L
local Drawers = {}
PP.Drawers = Drawers

Drawers.WIDTH = 250
Drawers.SLIDE = 0.2
Drawers.ROW_HEIGHT = 20
Drawers.REFRESH_GAP = 0.5     -- the version list redraws twice a second at most

local clip                    -- the clipping frame whose width slides
local pages = {}              -- name -> content frame
local current                 -- the open drawer's name, or nil
local mode, side = "outside", "right"
local anim                    -- { from, to, t }
local team                    -- the team the Équipes drawer shows
local chaseOnly = false

local function width() return clip and clip:GetWidth() or 0 end

local function setWidth(w)
    clip:SetWidth(math.max(w, 0.001))
    clip:SetShown(w > 0.5)
end

local function onUpdate(_, elapsed)
    if not anim then return end
    anim.t = anim.t + (elapsed or 0)
    local p = math.min(1, anim.t / Drawers.SLIDE)
    local eased = 1 - (1 - p) * (1 - p)
    setWidth(anim.from + (anim.to - anim.from) * eased)
    if p >= 1 then
        anim = nil
        clip:SetScript("OnUpdate", nil)
        if not current then for _, page in pairs(pages) do page:Hide() end end
    end
    -- Inside, the list narrows with the drawer: its rows follow (Codex, #21).
    if mode == "inside" then PP.Annuaire.Reflow() end
end

local function slide(to)
    anim = { from = width(), to = to, t = 0 }
    clip:Show()
    clip:SetScript("OnUpdate", onUpdate)
end

local function ensureClip()
    if clip then return end
    clip = CreateFrame("Frame", nil, UIParent)
    clip:SetClipsChildren(true)
    clip:Hide()
end

-- Where the drawer opens (outside: right of the window, unless that would
-- leave the screen), and the list's right edge (inside: beside the drawer).
local function anchor(panel, edge)
    clip:ClearAllPoints()
    local body = panel.body
    body:ClearAllPoints()
    body:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -PP.Annuaire.LIST_Y)
    if mode == "inside" then
        clip:SetParent(panel)
        clip:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -4, -PP.Annuaire.LIST_Y)
        clip:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, PP.Annuaire.FOOTER_H)
        body:SetPoint("BOTTOMRIGHT", clip, "BOTTOMLEFT", -4, 0)
    else
        clip:SetParent(edge)
        local right = edge:GetRight()
        local screen = UIParent:GetRight()
        side = (right and screen and right + Drawers.WIDTH > screen) and "left" or "right"
        if side == "right" then
            clip:SetPoint("TOPLEFT", edge, "TOPRIGHT", -2, -24)
            clip:SetPoint("BOTTOMLEFT", edge, "BOTTOMRIGHT", -2, 24)
        else
            clip:SetPoint("TOPRIGHT", edge, "TOPLEFT", 2, -24)
            clip:SetPoint("BOTTOMRIGHT", edge, "BOTTOMLEFT", 2, 24)
        end
        body:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, PP.Annuaire.FOOTER_H)
    end
    clip:SetFrameStrata(panel:GetFrameStrata())
    clip:SetFrameLevel(panel:GetFrameLevel() + 5)
    -- The pages hang from the edge the drawer slides from: outside on the
    -- right, from the window's side; inside, from the list's side.
    for _, page in pairs(pages) do
        page:ClearAllPoints()
        local from = (mode == "outside" and side == "right") and "RIGHT" or "LEFT"
        page:SetPoint("TOP" .. from, clip, "TOP" .. from, 0, 0)
        page:SetPoint("BOTTOM" .. from, clip, "BOTTOM" .. from, 0, 0)
        page:SetWidth(Drawers.WIDTH)
    end
end

local hostPanel, hostEdge

-- The panel's host changed: the drawer follows it, closed at once.
function Drawers.Attach(panel, newMode, edge)
    ensureClip()
    mode, hostPanel, hostEdge = newMode, panel, edge
    current, anim = nil, nil
    clip:SetScript("OnUpdate", nil)
    for _, page in pairs(pages) do page:Hide() end
    anchor(panel, edge)
    setWidth(0)
end

function Drawers.Current() return current end
function Drawers.Mode() return mode end
function Drawers.Side() return side end
function Drawers.Team() return team end

--------------------------------------------------------------------------------
-- The pages
--------------------------------------------------------------------------------

local function font(parent, object, justify) return PP.Annuaire.Font(parent, object, justify) end

local function page(name, titleKey)
    local f = CreateFrame("Frame", nil, clip, "InsetFrameTemplate")
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints(f)
    f.bg:SetTexture(PP.Annuaire.ART.background, "REPEAT", "REPEAT")
    f.bg:SetHorizTile(true)
    f.bg:SetVertTile(true)
    f.title = font(f, "GameFontNormal", "LEFT")
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -10)
    f.titleKey = titleKey
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() Drawers.Close() end)
    f.close = close
    f:Hide()
    pages[name] = f
    return f
end

local function list(f, top, initializer)
    local box = CreateFrame("Frame", nil, f, "WowScrollBoxList")
    box:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -top)
    box:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 6)
    local bar = CreateFrame("EventFrame", nil, f, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 2, 0)
    bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 2, 0)
    local v = CreateScrollBoxListLinearView()
    v:SetElementExtent(Drawers.ROW_HEIGHT)
    v:SetElementInitializer("Button", initializer)
    ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, v)
    f.box = box
    f.empty = font(f, "GameFontDisable", "CENTER")
    f.empty:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -24)
    f.empty:SetPoint("RIGHT", box, "RIGHT", -8, 0)
end

local function setItems(f, items)
    local constants = rawget(_G, "ScrollBoxConstants")
    f.box:SetDataProvider(CreateDataProvider(items), constants and constants.RetainScrollPosition)
end

-- A drawer row: a title ({ title }) or a character with a right-hand text.
local function initRow(row, el)
    if not row.text then
        row.hl = row:CreateTexture(nil, "HIGHLIGHT")
        row.hl:SetAllPoints(row)
        row.hl:SetTexture(PP.Annuaire.ART.highlight)
        row.hl:SetBlendMode("ADD")
        row.hl:SetAlpha(0.5)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetTexture(PP.Annuaire.ART.classes)
        row.icon:SetSize(14, 14)
        row.icon:SetPoint("LEFT", row, "LEFT", 6, 0)
        row.right = font(row, "GameFontHighlightSmall", "RIGHT")
        row.right:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        row.text = font(row, "GameFontHighlightSmall", "LEFT")
        row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.text:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
        row.text:SetWordWrap(false)
        row.head = font(row, "GameFontNormal", "LEFT")
        row.head:SetPoint("LEFT", row, "LEFT", 6, 0)
        row:SetScript("OnEnter", function(self)
            if self.el and self.el.char then PP.Annuaire.Tooltip(self, self.el.char, self.el.person) end
        end)
        row:SetScript("OnLeave", PP.Annuaire.HideTip)
        -- The game's player menu, as in the directory: for someone shown
        -- online on an alt, that alt's.
        row:RegisterForClicks("RightButtonUp")
        row:SetScript("OnClick", function(self, button)
            if button == "RightButton" and self.el then PP.Annuaire.Menu(self.el.active or self.el.char, self) end
        end)
    end
    row.el = el
    local isTitle = el.title ~= nil
    row.head:SetShown(isTitle)
    row.head:SetText(el.title or "")
    for _, part in ipairs({ row.icon, row.text, row.right }) do part:SetShown(not isTitle) end
    if isTitle then return end
    if el.char then PP.Annuaire.ClassIcon(row.icon, el.char.classToken) else row.icon:Hide() end
    row.text:SetText(el.text or "")
    row.right:SetText(el.right or "")
end
Drawers.InitRow = initRow

--------------------------------------------------------------------------------
-- Équipes
--------------------------------------------------------------------------------

local function teamName(key) return L("SECTION_" .. key) end

local function buildTeams()
    local f = page("teams", "BUTTON_TEAMS")
    local tpl = PP.Annuaire.Template("WowStyle1DropdownTemplate", "UIPanelButtonTemplate")
    local dd = CreateFrame(tpl == "UIPanelButtonTemplate" and "Button" or "DropdownButton", nil, f, tpl)
    dd:SetSize(180, 22)
    dd:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -34)
    if tpl == "WowStyle1DropdownTemplate" then
        dd:SetupMenu(function(_, root)
            for _, t in ipairs(Directory.TEAMS) do
                root:CreateRadio(teamName(t.key), function() return team == t.key end,
                                 function() Drawers.SelectTeam(t.key) end)
            end
        end)
    else
        dd.cycles = true
        dd:SetScript("OnClick", function()
            for i, t in ipairs(Directory.TEAMS) do
                if t.key == team then Drawers.SelectTeam(Directory.TEAMS[i % #Directory.TEAMS + 1].key); return end
            end
        end)
    end
    f.dropdown = dd
    list(f, 64, initRow)
end

-- A person in a team's list: its row. An addon household (#5) shows the
-- character that names this team, or the one it plays now.
local function personItem(p, teamKey)
    local c = p.main
    local active = Directory.ActiveAlt(p)
    if p.household and teamKey and p.teamChar and p.teamChar[teamKey] then
        c, active = p.teamChar[teamKey], nil
        if not c.online then
            for _, o in ipairs(Directory.Others(p, c)) do
                if o.online then active = o break end
            end
        end
    end
    local right
    if active then right = PP.L("ON_ALT", PP.Annuaire.Name(active))
    elseif c.zone ~= "" then right = c.online and PP.Annuaire.Esc(c.zone) or ("|cff808080" .. PP.Annuaire.Esc(c.zone) .. "|r") end
    return { char = c, person = p, active = active, text = PP.Annuaire.Name(c), right = right }
end

local function refreshTeams()
    local f = pages.teams
    if not team then team = PP.Annuaire.LastTeam() or Directory.TEAMS[1].key end
    if f.dropdown.cycles then f.dropdown:SetText(teamName(team))
    elseif f.dropdown.GenerateMenu then f.dropdown:GenerateMenu() end
    local model = PP.Roster.Model()
    local data = Directory.Team(model, team)
    local items = { { title = L("TEAM_LEADERS") } }
    for _, p in ipairs(data.leaders) do items[#items + 1] = personItem(p, team) end
    if #data.leaders == 0 then items[#items + 1] = { text = "|cff808080" .. L("TEAM_NONE") .. "|r" } end
    items[#items + 1] = { title = L("TEAM_RAIDERS", #data.raiders) }
    for _, p in ipairs(data.raiders) do items[#items + 1] = personItem(p, team) end
    setItems(f, items)
    f.empty:SetShown(false)
end

function Drawers.SelectTeam(key)
    if not Directory.TEAM[key] then return end
    team = key
    if current == "teams" then refreshTeams() end
end

--------------------------------------------------------------------------------
-- Versions
--------------------------------------------------------------------------------

local function check() return PP.Comm.Check() end

-- Inside a click only: GetInfoText is restricted (Compat.lua).
local function readTarget()
    check().ReadTarget(API.GuildInfoTextFromClick)
end

local function buildVersions()
    local f = page("versions", "BUTTON_VERSIONS")
    f.target = font(f, "GameFontHighlightSmall", "LEFT")
    f.target:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -32)
    f.target:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    f.target:SetWordWrap(true)
    local go = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    go:SetSize(96, 22)
    go:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -62)
    go:SetScript("OnClick", function()
        readTarget()
        check().Ask()
        Drawers.Refresh(true)
    end)
    f.go = go
    f.status = font(f, "GameFontHighlightSmall", "LEFT")
    f.status:SetPoint("LEFT", go, "RIGHT", 8, 0)
    f.status:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    f.status:SetWordWrap(true)
    local chase = API.SafeFrame("CheckButton", f, "UICheckButtonTemplate", "text")
    chase:SetSize(24, 24)
    chase:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -88)
    chase:SetScript("OnClick", function(self)
        chaseOnly = self:GetChecked() == true
        Drawers.Refresh(true)
    end)
    f.chase = chase
    list(f, 114, initRow)
end

local function targetText(c)
    local t, state = c.Target()
    if state == "verified" and t then return L("TARGET", PP.Annuaire.Esc(t.v), PP.Annuaire.Ago(t.at)) end
    if state == "none" then return L("TARGET_NONE") end
    if t then return L("TARGET_UNVERIFIED", PP.Annuaire.Esc(t.v), PP.Annuaire.Ago(t.at)) end
    return L("TARGET_UNREADABLE")
end

local STATUS_COLOR = { outdated = "ffff6060", noanswer = "ffffb040", pending = "ffb0b0b0",
                       reported = "ffffffff", current = "ff60ff60", cached = "ff909090" }

local function versionItem(r, model, now)
    local Esc = PP.Annuaire.Esc
    local char = PP.Roster.ByGuid(r.guid)
    local name = char and PP.Annuaire.Name(char) or Esc(r.name)
    local main = model and Directory.MainName(model, r.guid)
    if main then name = name .. " |cff808080" .. L("MAIN_OF", Esc(main)) .. "|r" end
    local label = L("STATUS_" .. r.status)
    if r.status == "cached" then label = label .. " · " .. PP.Annuaire.Ago(r.at, now) end
    local right = (r.version and (Esc(r.version) .. " ") or "") .. "|c" .. STATUS_COLOR[r.status] .. label .. "|r"
    return { char = char, text = name, right = right }
end

local function refreshVersions()
    local f = pages.versions
    local c = check()
    f.target:SetText(targetText(c))
    f.go:SetText(L("CHECK"))
    f.chase.text:SetText(L("TO_CHASE"))
    f.chase:SetChecked(chaseOnly)
    local wait = c.Cooldown()
    f.go:SetEnabled(wait <= 0 and c.sending == nil)
    local status
    if c.sending then status = L("CHECK_SENDING")
    elseif c.failed then status = "|cffff6060" .. L("CHECK_FAILED", tostring(c.failed.code)) .. "|r"
    elseif c.check then
        local n = 0
        for _ in pairs(c.check.replies) do n = n + 1 end
        if c.check.over then status = L("CHECK_DONE", n)
        else status = L("CHECK_RUNNING", n, math.max(0, math.ceil(c.check.deadline and (c.check.deadline - GetTime()) or 0))) end
    end
    if wait > 0 and not c.sending and (not c.check or c.check.over) then
        status = (status and (status .. "\n") or "") .. L("CHECK_COOLDOWN", math.ceil(wait))
    end
    f.status:SetText(status or "")
    local rows = c.Rows(PP.Roster.Names(), PP.Roster.Online())
    if chaseOnly then rows = PP.Version.ToChase(rows) end
    local model, now = PP.Roster.Model(), time()
    local items = {}
    for _, r in ipairs(rows) do items[#items + 1] = versionItem(r, model, now) end
    setItems(f, items)
    f.empty:SetText(chaseOnly and L("CHASE_EMPTY") or L("VERSIONS_EMPTY"))
    f.empty:SetShown(#items == 0)
    -- The countdowns: once a second while a check runs or the cooldown lasts.
    if (c.check and not c.check.over) or wait > 0 then Drawers.Tick() end
end

local ticking = false
function Drawers.Tick()
    if ticking then return end
    ticking = true
    C_Timer.After(1, function()
        ticking = false
        if current == "versions" then Drawers.Refresh(true) end
    end)
end

--------------------------------------------------------------------------------
-- Opening and closing
--------------------------------------------------------------------------------

local BUILD = { teams = buildTeams, versions = buildVersions }
local REFRESH = { teams = refreshTeams, versions = refreshVersions }

local pendingRefresh, lastRefresh = false, nil

-- Redraws the open drawer: at once when `now`, else twice a second at most.
function Drawers.Refresh(now)
    if not current or not pages[current] then return end
    local p = pages[current]
    p.title:SetText(L(p.titleKey))
    if now or not lastRefresh or GetTime() - lastRefresh >= Drawers.REFRESH_GAP then
        lastRefresh = GetTime()
        REFRESH[current]()
        return
    end
    if pendingRefresh then return end
    pendingRefresh = true
    C_Timer.After(Drawers.REFRESH_GAP, function()
        pendingRefresh = false
        Drawers.Refresh(true)
    end)
end

function Drawers.Open(name)
    if not BUILD[name] or not clip or not hostPanel then return end
    if name == "versions" and not PP.MayCheckVersions() then return end
    -- Inside, it slides beside the list: another view gives way (#294).
    if mode == "inside" and PP.Annuaire.View() ~= "list" then PP.Annuaire.ShowView("list") end
    if PP.ArmoryDrawer then PP.ArmoryDrawer.Hide() end      -- one drawer at a time (#134)
    if not pages[name] then
        BUILD[name]()
        anchor(hostPanel, hostEdge)
    end
    for n, p in pairs(pages) do p:SetShown(n == name) end
    local was = current
    current = name
    if name == "versions" then readTarget() end        -- the click that opened it
    if name == "teams" and not was then team = PP.Annuaire.LastTeam() or team end
    if not was then
        if mode == "outside" then anchor(hostPanel, hostEdge) end  -- the side, for where the window is now
        slide(Drawers.WIDTH)
    end
    Drawers.Refresh(true)
    PP.Annuaire.Refresh()
end

-- Closed, sliding; at once (`now`) when the Armory sheet takes its place
-- (#134: one drawer at a time, the list's width back before it opens).
-- now: at once, also a drawer still sliding in from an earlier close (the
-- Armory sheet opening mid-slide gets the list's width back: Codex on #139).
function Drawers.Close(now)
    if not current and not (now and anim) then return end
    current = nil
    if now then
        anim = nil
        clip:SetScript("OnUpdate", nil)
        setWidth(0)
        for _, page in pairs(pages) do page:Hide() end
        if mode == "inside" then PP.Annuaire.Reflow() end
    else
        slide(0)
    end
    PP.Annuaire.Refresh()
end

function Drawers.Toggle(name)
    if current == name then Drawers.Close() else Drawers.Open(name) end
end

-- A check's progress and every answer redraw the Versions drawer.
PP.Comm.OnVersionsChanged(function() if current == "versions" then Drawers.Refresh() end end)

Drawers._test = {
    clip = function() return clip end,
    pages = function() return pages end,
    finish = function() if anim then onUpdate(nil, Drawers.SLIDE) end end,
    reset = function()
        clip, pages, current, mode, side, anim, team, chaseOnly = nil, {}, nil, "outside", "right", nil, nil, false
        hostPanel, hostEdge, pendingRefresh, lastRefresh, ticking = nil, nil, false, nil, false
    end,
}
