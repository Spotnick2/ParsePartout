-- CoreInviteTab.lua: the core invites' side tab and page on Blizzard's Social
-- window, SocialUIFrame (#107, docs/CORE-INVITE.md sections 5 and 13).
-- Measured on 71309 (docs/FOREVER-PROBE.md, the social procedure, M5):
--   - the side tabs are a pool rebuilt at every Reset() (the window's show,
--     SOCIAL_UI_SYSTEM_STATUS_UPDATED, the FeatureAvailabilityChanged
--     callback); the first hangs at the window's TOPRIGHT (0, -122), each next
--     one 3 px under the previous. Ours is our own LargeSideTabButtonTemplate
--     in the slot under the last pooled tab, placed again a frame after each
--     rebuild;
--   - the page is ours, over the content frames' rect (BattleNetBar's
--     bottom-left (0, 5) to the window's bottom-right (-2, 2)), one level
--     above the highest content frame; the window's tabs stay clickable;
--   - it closes on any pooled tab's click (the selected one included, which
--     Blizzard's SelectTab ignores: a HookScript on each pooled button, once
--     per button), on OpenToTabRequested and OpenToTabAndSideWindowRequested
--     (the Raid key, /raidinfo), on the window's hide, and when the plugin
--     loses its mode;
--   - nothing written in the taint log while Blizzard's Raid page was used
--     under ours.
-- Never a field of Blizzard's frames, never a hook on their methods:
-- HookScript, the window's callback registry (RegisterCallback, as
-- EventRegistry) and our own frames.

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local API = PP.API
local CI = PP.CoreInvite
local Live = PP.CoreInviteLive
local L = function(...) return PP.L(...) end
local Tab = {}
PP.CoreInviteTab = Tab

Tab.ICON = "Interface\\AddOns\\ParsePartout\\Media\\Logo"
Tab.TEMPLATE = "LargeSideTabButtonTemplate"
Tab.SLOT_Y, Tab.SLOT_GAP = -122, 3          -- SocialUI.lua's SetUpNewTab (71309)
Tab.CONTENT = { "FriendsList", "RecentAlliesList", "QuickJoinFrame", "FriendRequestsList", "RecruitAFriendFrame",
                "RaidFrame" }
Tab.MAX_LEVEL = 9000
Tab.WALK_DEPTH = 8
Tab.ROW_H = 20
Tab.SENT_FOR = 120          -- s a row says "invité" or "suggéré" after its button (section 13)
Tab.TICK = 0.25             -- s between two redraws while something counts down
Tab.BG = { 0.06, 0.05, 0.04, 1 }

local tab, page
local attached = false
local hooked = setmetatable({}, { __mode = "k" })
local rows = {}             -- the list's row widgets, reused
local pickers = {}          -- the team picker's buttons
-- The page's own state: ticks the player changed ({ [guid] = bool }), the
-- raider buttons' sends ({ [guid] = { at, what } }), the last refusal, and
-- the mode and team the page was drawn for (checked again at a click).
local view = { ticked = {}, sent = {}, message = nil, drawn = nil }

local function social()
    local f = rawget(_G, "SocialUIFrame")
    return type(f) == "table" and f or nil
end

local function mode()
    local CoreLead = rawget(PP, "CoreLead")
    if type(CoreLead) ~= "table" then return nil end
    return CoreLead.Mode()
end

function Tab.IsShown() return page ~= nil and page:IsVisible() end
function Tab.Page() return page end
function Tab.Button() return tab end

--------------------------------------------------------------------------------
-- The tab's slot and the page's level
--------------------------------------------------------------------------------

local function pooled(f)
    local list = {}
    pcall(function() for t in f:EnumerateTabs() do list[#list + 1] = t end end)
    return list
end

-- The offset of the slot under n pooled tabs `h` high.
function Tab.SlotY(n, h) return Tab.SLOT_Y - n * (h + Tab.SLOT_GAP) end

local function topLevel(f)
    local best = 0
    local function walk(fr, depth)
        local lvl = fr:GetFrameLevel()
        if type(lvl) == "number" and lvl > best then best = lvl end
        if depth < Tab.WALK_DEPTH then for _, c in ipairs({ fr:GetChildren() }) do walk(c, depth + 1) end end
    end
    for _, key in ipairs(Tab.CONTENT) do
        local c = f[key]
        if type(c) == "table" and c.GetFrameLevel then walk(c, 0) end
    end
    return best
end

function Tab.Hide()
    if page and page:IsShown() then page:Hide() end
    if tab then tab:SetChecked(false) end
end

local function hookPooled(list)
    for _, t in ipairs(list) do
        if not hooked[t] then
            hooked[t] = true
            t:HookScript("OnClick", function() Tab.Hide() end)
        end
    end
end

-- Our tab under the last pooled one while the plugin has a mode; else gone,
-- and the page with it.
function Tab.Place()
    local f = social()
    if not (f and tab) then return end
    if not mode() then
        tab:Hide()
        Tab.Hide()
        return
    end
    local list = pooled(f)
    hookPooled(list)
    local h = (list[1] and list[1]:GetHeight()) or tab:GetHeight() or 0
    tab:ClearAllPoints()
    tab:SetPoint("TOPLEFT", f, "TOPRIGHT", 0, Tab.SlotY(#list, h))
    tab:Show()
end

--------------------------------------------------------------------------------
-- What the page lists
--------------------------------------------------------------------------------

local function plain(v)
    if API.IsSecret(v) then return nil end
    return v
end
local function meGuid() return plain(UnitGUID("player")) end

-- The team the page is for: a raider's own; a lead's from their note, else
-- the one this character picked (nil: the picker first).
local function teamFor(m, t)
    if m == "raider" then return t end
    local model = PP.Roster.Model()
    local me = meGuid()
    local person = model and me and model.personOf[me]
    if person and person.leads then return person.leads, true end
    local picked = me and PP.db.coreInviteTeam[me]
    return PP.Directory.TEAM[picked or ""] and picked or nil, false
end
Tab.TeamFor = teamFor

local function people(team)
    return CI.People(PP.Roster.Model(), team, meGuid())
end

-- A person's state for the list: "group", "pending", "sent" (a raider's button
-- used), or their presence ("main", "alt", "offline").
local function statusOf(e, g, m)
    for guid in pairs(e.guids) do if g.guids[guid] then return "group" end end
    if m == "lead" then
        local s = Live.Core().Status(e, g)
        if s ~= e.where then return s end
    end
    local sent = view.sent[e.shown.guid]
    if sent and GetTime() - sent.at < Tab.SENT_FOR then return "sent" end
    return e.where
end

local function online(status) return status == "main" or status == "alt" end

-- Ticked now: the player's own choice, else the default (an online main).
local function isTicked(e, g)
    local v = view.ticked[e.shown.guid]
    if v ~= nil then return v and online(Live.Core().Status(e, g)) end
    return Live.Core().TickedByDefault(e, g)
end

local function tickedSet(list, g)
    local out, n = {}, 0
    for _, e in ipairs(list) do
        if isTicked(e, g) then
            out[e.shown.guid] = true
            n = n + 1
        end
    end
    return out, n
end

--------------------------------------------------------------------------------
-- The clicks
--------------------------------------------------------------------------------

-- The gate again at a click (section 13, Codex F4): the page's mode and team
-- still hold on a complete read with no roster event's read still queued (a
-- demotion may be in it; Codex on #123); else the page is redrawn.
local function stillHolds()
    if not (view.drawn and PP.CoreLeadGate.Enabled() and PP.Roster.Home() and PP.Roster.CompleteRows())
        or PP.Roster.Pending() then
        return false
    end
    local m, t = mode()
    return m == view.drawn.mode and (m ~= "raider" or t == view.drawn.team)
end

local REFUSALS = { running = "COREINV_NO_RUNNING", combat = "COREINV_NO_COMBAT", hold = "COREINV_NO_HOLD",
                   rights = "COREINV_NO_RIGHTS", empty = "COREINV_NO_EMPTY", room = "COREINV_NO_ROOM",
                   lockdown = "COREINV_NO_LOCKDOWN", guild = "COREINV_NO_GUILD" }

local function start(ticked)
    if not stillHolds() then view.message = L("COREINV_NO_READ"); return Tab.Redraw() end
    local team = view.drawn.team
    local list = people(team)
    if not ticked then ticked = tickedSet(list, Live.Group()) end
    local ok, why, arg = Live.Core().Start(team, list, ticked)
    if ok then
        view.ticked, view.message = {}, nil
    else
        view.message = L(REFUSALS[why] or "COREINV_NO_EMPTY", arg)
    end
    Tab.Redraw()
end

function Tab.Launch()
    local c = Live.Core()
    if c.Current() then
        c.Cancel()
        return Tab.Redraw()
    end
    start()
end

-- Inviter les restants: only for the team the shown run was for (Codex on #123).
function Tab.Remaining()
    local run = Live.Core().Shown()
    if not (view.drawn and run and run.team == view.drawn.team) then return Tab.Redraw() end
    start(Live.Core().Remaining())
end

function Tab.Convert()
    Live.Core().ConvertClick()
    Tab.Redraw()
end

function Tab.Pick(key)
    local me = meGuid()
    if me and PP.Settings.SetCoreInviteTeam(me, key) then view.ticked, view.message = {}, nil end
    Tab.Redraw()
end

-- A box clicked: past the raid's room, refused with a line (section 4).
function Tab.Toggle(e, on)
    local g = Live.Group()
    if on then
        local _, n = tickedSet(people(view.drawn.team), g)
        if not isTicked(e, g) and n + 1 > Live.Core().Room(g) then
            view.message = L("COREINV_NO_ROOM", Live.Core().Room(g))
            return Tab.Redraw()
        end
    end
    view.ticked[e.shown.guid] = on == true
    view.message = nil
    Tab.Redraw()
end

-- Réinviter on a row of the last run (6.7).
function Tab.Retry(row)
    if not stillHolds() then
        view.message = L("COREINV_NO_READ")
        return Tab.Redraw()
    end
    local ok, why = Live.Core().Retry(row)
    view.message = (not ok and why) and L(REFUSALS[why] or "COREINV_NO_RIGHTS") or nil
    Tab.Redraw()
end

-- A raider's button (section 13): one InviteUnit for that row's character; the
-- client makes it an invite or a suggestion to the group's leader.
function Tab.Send(e)
    if not stillHolds() or API.InCombat() then
        view.message = L(API.InCombat() and "COREINV_NO_COMBAT" or "COREINV_NO_READ")
        return Tab.Redraw()
    end
    local g = Live.Group()
    if not online(statusOf(e, g, view.drawn.mode)) then return Tab.Redraw() end
    local can = CI.CanInvite(g)
    local ok, err = pcall(C_PartyInfo.InviteUnit, e.shown.name)
    if not ok then
        API.Fail("corelead invite", err)
        view.message = L("COREINV_NO_SEND")
    else
        view.sent[e.shown.guid] = { at = GetTime(), what = can and "invited" or "suggested" }
        view.message = nil
    end
    Tab.Redraw()
end

--------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------

local function font(parent, object, justify)
    local fs = parent:CreateFontString(nil, "ARTWORK", object)
    if justify then fs:SetJustifyH(justify) end
    fs:SetWordWrap(false)
    return fs
end

local function button(parent, w, h)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h)
    return b
end

local function teamText(key)
    local t = PP.Directory.TEAM[key]
    local c = t and (t.text or t.color) or { 1, 1, 1 }
    return string.format("|cff%02x%02x%02x%s|r", c[1] * 255, c[2] * 255, c[3] * 255, L("SECTION_" .. key))
end

local function row(i)
    if rows[i] then return rows[i] end
    local r = CreateFrame("Frame", nil, page.content)
    r:SetSize(page.content:GetWidth(), Tab.ROW_H)
    r:SetPoint("TOPLEFT", page.content, "TOPLEFT", 0, -(i - 1) * Tab.ROW_H)
    r.box = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
    r.box:SetSize(22, 22)
    r.box:SetPoint("LEFT", r, "LEFT", 0, 0)
    r.box:SetScript("OnClick", function(self) if r.entry then Tab.Toggle(r.entry, self:GetChecked() and true) end end)
    r.name = font(r, "GameFontHighlightSmall", "LEFT")
    r.name:SetPoint("LEFT", r, "LEFT", 26, 0)
    r.name:SetWidth(150)
    r.level = font(r, "GameFontHighlightSmall", "RIGHT")
    r.level:SetPoint("LEFT", r.name, "RIGHT", 4, 0)
    r.level:SetWidth(22)
    r.state = font(r, "GameFontNormalSmall", "LEFT")
    r.state:SetPoint("LEFT", r.level, "RIGHT", 10, 0)
    r.state:SetPoint("RIGHT", r, "RIGHT", -88, 0)
    r.action = button(r, 84, 18)
    r.action:SetPoint("RIGHT", r, "RIGHT", -2, 0)
    r.action:SetScript("OnClick", function() if r.onAction then r.onAction() end end)
    -- Réinviter names its whole target: the state column cuts a long name
    -- (Codex on #123).
    r.action:SetScript("OnEnter", function(self)
        if not r.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(r.tip)
        GameTooltip:Show()
    end)
    r.action:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = r
    return r
end

-- A person's line in the last run, by their key.
local function runRows(run)
    local out = {}
    for _, r in ipairs(run and run.rows or {}) do out[r.key] = r end
    return out
end

local ROW_STATES = { waiting = "COREINV_ROW_WAITING", invited = "COREINV_ROW_INVITED", joined = "COREINV_ROW_JOINED",
                     notwarned = "COREINV_ROW_NOTWARNED", notinvited = "COREINV_ROW_NOTINVITED",
                     noanswer = "COREINV_ROW_NOANSWER" }
local FAILS = { declined = "COREINV_ROW_DECLINED", grouped = "COREINV_ROW_GROUPED", error = "COREINV_ROW_ERROR" }
local STATUSES = { main = "COREINV_ST_ONLINE", alt = "COREINV_ST_ALT", offline = "COREINV_ST_OFFLINE",
                   group = "COREINV_ST_GROUP", pending = "COREINV_ST_PENDING" }

local function drawRow(r, e, g, m, perRow, run, live)
    local c = Live.Core()
    local status = statusOf(e, g, m)
    local line = run and run[e.key]
    if line and status == "group" then line = nil end
    -- The name is the character shown now, the one the box and a start would
    -- invite; a run's line about another one (an alt invited, the main online
    -- since) names that character, the one Réinviter targets (Codex on #123).
    r.entry = e
    r.name:SetText(PP.Annuaire.Name(e.shown, e.where ~= "offline"))
    r.level:SetText(e.shown.level or "")
    r.onAction, r.tip = nil, nil
    r.action:Hide()
    r.box:Hide()
    if line then
        local key = line.state == "failed" and FAILS[line.reason or "error"] or ROW_STATES[line.state]
        local function say(k)
            local text = L(k)
            if line.guid ~= e.shown.guid then text = L("COREINV_ROW_OTHER", PP.Annuaire.Esc(line.name), text) end
            r.state:SetText(text)
        end
        say(key or "COREINV_ROW_WAITING")
        -- The next batch's choice stays beside the result (Codex on #123).
        if not live and online(status) then
            r.box:SetChecked(isTicked(e, g))
            r.box:Show()
        end
        if not live and (line.state == "failed" or line.state == "noanswer") then
            if c.CanRetry(line) then
                r.action:SetText(L("COREINV_RETRY"))
                r.onAction = function() Tab.Retry(line) end
                r.tip = L("COREINV_RETRY_TIP", PP.Annuaire.Esc(line.name))
                r.action:Show()
            elseif c.Pending(line.guid) then
                say("COREINV_ST_PENDING")
            end
        end
        return
    end
    if status == "sent" then
        local s = view.sent[e.shown.guid]
        r.state:SetText(L(s.what == "invited" and "COREINV_ROW_INVITED" or "COREINV_ROW_SUGGESTED"))
        return
    end
    r.state:SetText(L(STATUSES[status] or "COREINV_ST_OFFLINE"))
    if not online(status) then return end
    if perRow then
        r.action:SetText(L(CI.CanInvite(g) and "COREINV_INVITE" or "COREINV_SUGGEST"))
        r.onAction = function() Tab.Send(e) end
        r.action:Show()
    elseif not live then
        r.box:SetChecked(isTicked(e, g))
        r.box:Show()
    end
end

local function counts(run)
    local n = { joined = 0, failed = 0, noanswer = 0, notinvited = 0 }
    for _, r in ipairs(run.rows) do
        local k = r.state == "notwarned" and "notinvited" or r.state
        if n[k] then n[k] = n[k] + 1 end
    end
    return n
end

local function statusLine(m, run, perRow, nTicked)
    local c = Live.Core()
    local cur = c.Current()
    if m == "raider" then return L("COREINV_RAIDER_HINT") end
    if cur then
        if cur.paused or API.InCombat() then return L("COREINV_RUN_PAUSED") end
        if cur.phase == "warning" then return L("COREINV_RUN_WARNING", #cur.queue) end
        if cur.phase == "countdown" then
            return L("COREINV_RUN_COUNTDOWN", math.max(0, math.ceil((cur.inviteAt or 0) - GetTime())))
        end
        if cur.convertClick then return L("COREINV_RUN_CONVERT") end
        return L("COREINV_RUN_INVITING")
    end
    if perRow then return L("COREINV_NOT_LEADER") end
    local left = c.HoldLeft()
    if left > 0 then return L("COREINV_NO_HOLD", math.ceil(left)) end
    if run and run.phase == "ended" then
        local n = counts(run)
        return L("COREINV_END_" .. string.upper(run.why or "done")) .. " " ..
            L("COREINV_END_COUNTS", n.joined, n.failed, n.noanswer, n.notinvited)
    end
    return L("COREINV_READY", nTicked)
end

local function summary()
    local s = Live.Settings()
    local parts = {}
    if s.whisper then parts[#parts + 1] = L("COREINV_SUM_WHISPER") end
    if s.guild then parts[#parts + 1] = L("COREINV_SUM_GUILD") end
    if s.swap then parts[#parts + 1] = L("COREINV_SUM_SWAP") end
    local warn = #parts > 0 and table.concat(parts, ", ") or L("COREINV_SUM_NONE")
    local delay = (s.delay or 0) > 0 and L("COREINV_SUM_DELAY", s.delay) or L("COREINV_SUM_NODELAY")
    return L("COREINV_SUMMARY", warn, delay)
end

-- Something counts down (a countdown, the hold, a raider's sent rows): the
-- page redraws a few times a second while shown.
local function ticking()
    local c = Live.Core()
    if c.Current() or c.HoldLeft() > 0 then return true end
    for _, s in pairs(view.sent) do if GetTime() - s.at < Tab.SENT_FOR then return true end end
    return false
end

function Tab.Redraw()
    if not (page and page:IsShown()) then return end
    local m, t = mode()
    if not m then return Tab.Hide() end
    local team, fromNote = teamFor(m, t)
    view.drawn = { mode = m, team = team }
    page.title:SetText(L("COREINV_PAGE_TITLE"))
    local c = Live.Core()
    local g = Live.Group()
    -- The picker: a lead with no team in their note (section 4).
    local picking = m == "lead" and not fromNote
    for i, p in ipairs(pickers) do
        local key = PP.Directory.TEAMS[i].key
        p:SetText(L("TEAM_" .. key))
        if key == team then p:LockHighlight() else p:UnlockHighlight() end
        p:SetShown(picking)
    end
    page.team:SetText(team and teamText(team) or L("COREINV_PICK"))
    page.team:ClearAllPoints()
    if picking then
        page.team:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -66)
    else
        page.team:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -40)
    end
    page.scroll:ClearAllPoints()
    page.scroll:SetPoint("TOPLEFT", page.team, "BOTTOMLEFT", -4, -24)
    page.scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -30, 96)

    local run = c.Shown()
    if run and run.team ~= team then run = nil end
    local live = c.Current() ~= nil
    local perRow = m == "raider" or (m == "lead" and not live and not CI.CanInvite(g))
    local list = team and people(team) or {}
    -- Per-row buttons replace the last run's results: its Réinviter needs
    -- invite rights the player no longer has.
    local byKey = (run and not perRow) and runRows(run) or nil
    for i, e in ipairs(list) do
        local r = row(i)
        drawRow(r, e, g, m, perRow, byKey, live)
        r:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide(); rows[i].entry = nil end
    page.content:SetHeight(math.max(1, #list * Tab.ROW_H))
    page.empty:SetShown(team ~= nil and #list == 0)
    page.empty:SetText(L("COREINV_EMPTY_TEAM"))

    local _, nTicked = tickedSet(list, g)
    page.status:SetText(team and statusLine(m, run, perRow, nTicked) or "")
    local last = run and run.lines[#run.lines]
    page.line:SetText(view.message and ("|cffff4040" .. view.message .. "|r") or (last and PP.Annuaire.Esc(last) or ""))

    local lead = m == "lead" and team ~= nil and not perRow
    page.summary:SetShown(lead)
    page.options:SetShown(lead)
    page.summary:SetText(summary())
    page.options:SetText(L("COREINV_OPTIONS"))
    page.launch:SetShown(lead or (m == "lead" and live))
    page.launch:SetText(L(live and "COREINV_CANCEL" or "COREINV_LAUNCH"))
    page.launch:SetEnabled(live or (not API.InCombat() and c.HoldLeft() == 0))
    local cur = c.Current()
    page.convert:SetShown(cur ~= nil and cur.convertClick == true)
    page.convert:SetText(L("COREINV_CONVERT"))
    page.remaining:SetShown(lead and not live and run ~= nil and next(c.Remaining()) ~= nil)
    page.remaining:SetText(L("COREINV_REMAINING"))
    page.ticking = ticking()
end

--------------------------------------------------------------------------------
-- Building, showing, opening
--------------------------------------------------------------------------------

local function build(f)
    local t, templated = API.SafeFrame("Frame", f, Tab.TEMPLATE, "Icon")
    if not templated then
        API.Fail("corelead tab", API.Text("COREINV_TAB_TEMPLATE"))
        return false
    end
    tab = t
    tab.Icon:SetTexture(Tab.ICON)
    tab.Icon:SetSize(30, 30)
    tab.Icon:SetTexCoord(0.03125, 0.96875, 0.03125, 0.96875)
    tab:SetCustomOnMouseUpHandler(function(_, b, upInside)
        if b == "LeftButton" and upInside then Tab.Show() end
    end)
    tab:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L("COREINV_TAB_TIP"))
        GameTooltip:Show()
    end)
    tab:HookScript("OnLeave", function() GameTooltip:Hide() end)
    tab:Hide()

    page = CreateFrame("Frame", nil, f)
    local bar = f.BattleNetBar
    if type(bar) == "table" then
        page:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, 5)
    else
        page:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -60)
    end
    page:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
    page:EnableMouse(true)
    page:Hide()
    page.bg = page:CreateTexture(nil, "BACKGROUND", nil, -8)
    page.bg:SetAllPoints(page)
    page.bg:SetColorTexture(unpack(Tab.BG))
    page.title = font(page, "GameFontNormalLarge", "LEFT")
    page.title:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -14)
    for i = 1, #PP.Directory.TEAMS do
        local key = PP.Directory.TEAMS[i].key
        local p = button(page, 62, 20)
        p:SetPoint("TOPLEFT", page, "TOPLEFT", 12 + (i - 1) * 64, -40)
        p:SetScript("OnClick", function() Tab.Pick(key) end)
        p:Hide()
        pickers[i] = p
    end
    page.team = font(page, "GameFontNormal", "LEFT")
    page.status = font(page, "GameFontHighlightSmall", "LEFT")
    page.status:SetPoint("TOPLEFT", page.team, "BOTTOMLEFT", 0, -6)
    page.status:SetPoint("RIGHT", page, "RIGHT", -14, 0)

    page.scroll = CreateFrame("ScrollFrame", nil, page, "ScrollFrameTemplate")
    page.content = CreateFrame("Frame", nil, page.scroll)
    page.content:SetSize(360, 1)
    page.scroll:SetScrollChild(page.content)
    local sb = page.scroll.ScrollBar
    if type(sb) == "table" and sb.SetHideIfUnscrollable then sb:SetHideIfUnscrollable(true) end
    page.empty = font(page, "GameFontDisable", "CENTER")
    page.empty:SetPoint("TOP", page.scroll, "TOP", 0, -20)

    page.line = font(page, "GameFontHighlightSmall", "LEFT")
    page.line:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 14, 74)
    page.line:SetPoint("RIGHT", page, "RIGHT", -14, 0)
    page.summary = font(page, "GameFontDisableSmall", "LEFT")
    page.summary:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 14, 52)
    page.summary:SetPoint("RIGHT", page, "RIGHT", -84, 0)
    page.options = button(page, 70, 20)
    page.options:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -12, 48)
    page.options:SetScript("OnClick", function() PP.Options.Open("OPTIONS_CORELEAD") end)
    page.launch = button(page, 180, 24)
    page.launch:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 12, 14)
    page.launch:SetScript("OnClick", function() Tab.Launch() end)
    page.convert = button(page, 120, 24)
    page.convert:SetPoint("LEFT", page.launch, "RIGHT", 8, 0)
    page.convert:SetScript("OnClick", function() Tab.Convert() end)
    page.remaining = button(page, 150, 24)
    page.remaining:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -12, 14)
    page.remaining:SetScript("OnClick", function() Tab.Remaining() end)

    local elapsed = 0
    page:SetScript("OnUpdate", function(_, dt)
        if not page.ticking then return end
        elapsed = elapsed + (dt or 0)
        if elapsed < Tab.TICK then return end
        elapsed = 0
        Tab.Redraw()
    end)
    return true
end

-- Attach to the Social window once (the plugin's load, or Blizzard_SocialUI's).
function Tab.Attach()
    if attached then return true end
    local f = social()
    if not f then return false end
    if not build(f) then return false end
    attached = true
    f:HookScript("OnShow", function() C_Timer.After(0, Tab.Place) end)
    f:HookScript("OnHide", function() Tab.Hide() end)
    local ev = type(f.Event) == "table" and f.Event or {}
    local function on(name, fn)
        local ok, err = pcall(f.RegisterCallback, f, ev[name] or name, fn, Tab)
        if not ok then API.Fail("corelead " .. name, err) end
    end
    on("FeatureAvailabilityChanged", function() C_Timer.After(0, Tab.Place) end)
    on("OpenToTabRequested", function() Tab.Hide() end)
    on("OpenToTabAndSideWindowRequested", function() Tab.Hide() end)
    if f:IsShown() then Tab.Place() end
    return true
end

-- Our page, over Blizzard's content; false when it can't show now.
function Tab.Show()
    local f = social()
    if not (f and page and f:IsShown() and mode()) then return false end
    local ok, top = pcall(topLevel, f)
    page:SetFrameLevel(math.min((ok and top or 500) + 1, Tab.MAX_LEVEL))
    page:Show()
    tab:SetChecked(true)
    Tab.Redraw()
    return true
end

-- /pp meneur: the Social window (opened when shut, out of combat), then our
-- page a frame later, once Blizzard's own OnShow selected its tab. Prints why
-- not; true when on its way.
function Tab.Open()
    if not mode() then return false end
    if not Tab.Attach() then API.Print(L("COREINV_NO_WINDOW")); return false end
    local f = social()
    if f:IsShown() then return Tab.Show() end
    if API.InCombat() then API.Print(L("COREINV_NO_COMBAT")); return false end
    local toggle = rawget(_G, "ToggleSocialUI")
    local ok, err = pcall(toggle)
    if not ok then
        API.Fail("corelead open", err)
        API.Print(L("COREINV_NO_WINDOW"))
        return false
    end
    C_Timer.After(0, function() Tab.Show() end)
    return true
end

-- The plugin's mode or inputs changed: the tab placed or gone, the page redrawn.
function Tab.Refresh()
    if not attached then Tab.Attach() end
    Tab.Place()
    Tab.Redraw()
end

-- A new mode or team (section 2: an authority change): the row feedback goes.
function Tab.Reset() view.ticked, view.sent, view.message = {}, {}, nil end

Live.OnChange(function() Tab.Redraw() end)

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, name)
    if event == "SOCIAL_UI_SYSTEM_STATUS_UPDATED" then
        if attached then C_Timer.After(0, Tab.Place) end
    elseif event == "ADDON_LOADED" and name == "Blizzard_SocialUI" then
        Tab.Refresh()
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PARTY_LEADER_CHANGED" or event == "PLAYER_REGEN_DISABLED"
        or event == "PLAYER_REGEN_ENABLED" then
        Tab.Redraw()
    end
end)
API.RegisterEvents(frame, { "SOCIAL_UI_SYSTEM_STATUS_UPDATED", "ADDON_LOADED", "GROUP_ROSTER_UPDATE",
                            "PARTY_LEADER_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" })

Tab._test = { view = view, rows = rows, pickers = pickers, reset = function()
    Tab.Reset()
    view.drawn = nil
end }
