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
Tab.ROW_H = 24              -- an online row (the UX pass, section 3)
Tab.ROW_TWO = 38            -- ...with a second line (an alt's main, a result)
Tab.ROW_OFF = 20            -- an offline row
Tab.HEAD_H = 24             -- a section's header
Tab.FOOT_H = 40             -- the footer with its buttons only (the polish pass)
Tab.PAD = 8                 -- the footer's margins and the gap above its buttons
Tab.HEAD_ALPHA = 0.55       -- the section headers' bar, quieter than a selected row
Tab.CLASS_ICON = 16         -- a row's class icon
Tab.BOX_W = 28              -- the boxes' column: a lead's names all start after it
Tab.ACTION_W = 92           -- a row's button
Tab.PICK_W = 150            -- the team dropdown
Tab.CONTENT_W = 300         -- the list's width until the scroll frame has its own
Tab.SENT_FOR = 120          -- s a row says "invité" or "suggéré" after its button (section 13)
Tab.TICK = 0.25             -- s between two redraws while something counts down
Tab.BG = { 0.06, 0.05, 0.04, 1 }

local tab, page
local attached = false
local hooked = setmetatable({}, { __mode = "k" })
local rows = {}             -- the list's row widgets, reused
-- The page's own state: ticks the player changed ({ [guid] = bool }), the
-- rows' own sends ({ [guid] = { at, what } }), the last refusal, the mode
-- and team the page was drawn for (checked again at a click), the ended run
-- the boxes were set from (seeded) and whether the player changed one since.
local view = { ticked = {}, sent = {}, message = nil, drawn = nil, seeded = nil, touched = false }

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
-- the one this character picked (nil: the picker first). In an addon
-- household (#5, F11), the logged-in character's own leadership only: an
-- officer without a team never leads its raider alt's.
local function teamFor(m, t)
    if m == "raider" then return t end
    local model = PP.Roster.Model()
    local me = meGuid()
    local person = model and me and model.personOf[me]
    if person and person.household then
        local c = model.charOf and model.charOf[me]
        if c and c.leads then return c.leads, true end
    elseif person and person.leads then return person.leads, true end
    local picked = me and PP.db.coreInviteTeam[me]
    return PP.Directory.TEAM[picked or ""] and picked or nil, false
end
Tab.TeamFor = teamFor

local function people(team)
    return CI.People(PP.Roster.Model(), team, meGuid())
end

-- A person's state for the list: "group", "pending" (an invite of a run still
-- out), "sent" (a row's own button used), or their presence ("main", "alt",
-- "offline").
local function statusOf(e, g)
    for guid in pairs(e.guids) do if g.guids[guid] then return "group" end end
    if Live.Core().Status(e, g) == "pending" then return "pending" end
    local sent = view.sent[e.shown.guid]
    if sent and GetTime() - sent.at < Tab.SENT_FOR then return "sent" end
    return e.where
end

local function online(status) return status == "main" or status == "alt" end

-- Ticked now: the player's own choice, else the default (an online main).
-- The choice is the person's, whichever character they're on (Codex on
-- #125: someone left out who logs on to their main stays out). After a run,
-- until a box changes, nobody it didn't seed is ticked (Inviter les restants
-- is exactly the run's rest).
-- The page's run seeds the boxes at every redraw, before any is read.
local function restants()
    local run = Live.Core().Shown()
    return run ~= nil and not view.touched and view.drawn ~= nil and run.team == view.drawn.team
end
-- The boxes are kept per GUID (#5, F16): unticking marks each GUID of the
-- entry, and an entry is unticked when any of its GUIDs is, so a relink that
-- changes an entry's members never ticks a person again.
local function tickOf(e)
    local v
    for guid in pairs(e.guids) do
        local t = view.ticked[guid]
        if t == false then return false end
        if t == true then v = true end
    end
    return v
end
local function setTick(e, on)
    for guid in pairs(e.guids) do view.ticked[guid] = on end
end

local function isTicked(e, g)
    local status = statusOf(e, g)
    local v = tickOf(e)
    if v == nil and restants() then return false end
    if v ~= nil then return v and online(status) end
    return status == "main"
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

-- Tout inviter's targets (the UX pass, section 7): the online mains not in
-- the group, not pending, no button of theirs used lately; never an alt.
local function mainsSet(list, g)
    local out, n = {}, 0
    for _, e in ipairs(list) do
        if statusOf(e, g) == "main" then
            out[e.shown.guid] = true
            n = n + 1
        end
    end
    return out, n
end
Tab.MainsSet = mainsSet

-- What the page offers now (the UX pass): "lead" (boxes and a lead's run),
-- "raider" (a button per row and Tout inviter), "suggest" (a Suggérer per
-- row). The group's rights decide, never the rank alone (section 8); a run
-- going keeps its own page.
local function kindOf(m, g, live)
    if live then return m end
    if not CI.CanInvite(g) then return "suggest" end
    return m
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

-- A start: a lead's ticked people, or a raider's mains (quiet).
local function start(quiet)
    if not stillHolds() then view.message = L("COREINV_NO_READ"); return Tab.Redraw() end
    local team = view.drawn.team
    local list = people(team)
    local g = Live.Group()
    local ticked = quiet and mainsSet(list, g) or tickedSet(list, g)
    local ok, why, arg = Live.Core().Start(team, list, ticked, quiet)
    if ok then
        view.ticked, view.message, view.touched = {}, nil, false
    else
        view.message = L(REFUSALS[why] or "COREINV_NO_EMPTY", arg)
    end
    Tab.Redraw()
end

-- The footer's main button: Annuler during a run, else a lead's start
-- (Lancer les invitations, or Inviter les restants after a run) or a raider's
-- Tout inviter.
function Tab.Launch()
    local c = Live.Core()
    if c.Current() then
        c.Cancel()
        return Tab.Redraw()
    end
    start(view.drawn ~= nil and view.drawn.mode == "raider")
end

function Tab.Convert()
    Live.Core().ConvertClick()
    Tab.Redraw()
end

-- A team picked: the plugin's tracked team follows at once, so a later
-- roster read sees no change (Codex on #125); the page starts afresh.
function Tab.Pick(key)
    -- The menu calls the selected radio's responder too: the team already
    -- shown keeps its page, Inviter les restants included (Codex on #125).
    if view.drawn and view.drawn.team == key then return Tab.Redraw() end
    local me = meGuid()
    if me and PP.Settings.SetCoreInviteTeam(me, key) then
        view.ticked, view.message = {}, nil
        return PP.CoreLead.Refresh()
    end
    Tab.Redraw()
end

-- A box clicked, or its row: past the raid's room, refused with a line
-- (section 4).
function Tab.Toggle(e, on)
    local g = Live.Group()
    if on then
        local _, n = tickedSet(people(view.drawn.team), g)
        if not isTicked(e, g) and n + 1 > Live.Core().Room(g) then
            view.message = L("COREINV_NO_ROOM", Live.Core().Room(g))
            return Tab.Redraw()
        end
    end
    setTick(e, on == true)
    view.message, view.touched = nil, true
    Tab.Redraw()
end

-- Tout sélectionner (section 5): every online character, alts included, or
-- none; never a part of them when the room is short: a line says so.
function Tab.SelectAll(on)
    local g = Live.Group()
    local list = people(view.drawn.team)
    local eligible = {}
    for _, e in ipairs(list) do
        if online(statusOf(e, g)) then eligible[#eligible + 1] = e end
    end
    if on and #eligible > Live.Core().Room(g) then
        view.message = L("COREINV_NO_ROOM_ALL", Live.Core().Room(g))
        return Tab.Redraw()
    end
    for _, e in ipairs(eligible) do setTick(e, on == true) end
    view.message, view.touched = nil, true
    Tab.Redraw()
end

-- A section folded or open, saved (En ligne too, the polish pass).
function Tab.ToggleOffline()
    PP.Settings.SetCoreInviteOffline(PP.db.coreInviteOffline == false)
    Tab.Redraw()
end
function Tab.ToggleOnline()
    PP.Settings.SetCoreInviteOnline(PP.db.coreInviteOnline == false)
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

-- A row's own button (section 13): one InviteUnit for that row's character;
-- the client makes it an invite or a suggestion to the group's leader.
function Tab.Send(e)
    if not stillHolds() or API.InCombat() then
        view.message = L(API.InCombat() and "COREINV_NO_COMBAT" or "COREINV_NO_READ")
        return Tab.Redraw()
    end
    local g = Live.Group()
    if not online(statusOf(e, g)) then return Tab.Redraw() end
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

-- The colours (section 11): the client's own font colours.
local COL = { green = "ff20ff20", gold = "ffffd100", orange = "ffff9933", red = "ffff3333", grey = "ff9d9d9d",
              white = "ffffffff", muted = "ffc8a85a" }   -- muted: a gold that informs, not warns
local function paint(colour, text) return "|c" .. COL[colour] .. text .. "|r" end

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

-- A row: a button (a click ticks its box), its box, its name, a second line
-- when needed, a state on the right or an action button.
local function row(i)
    if rows[i] then return rows[i] end
    local r = CreateFrame("Button", nil, page.content)
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetTexture(PP.Annuaire.ART.highlight)
    r.hl:SetBlendMode("ADD")
    r.hl:SetAllPoints(r)
    r.box = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
    r.box:SetSize(22, 22)
    r.box:SetPoint("LEFT", r, "LEFT", 2, 0)
    r.box:SetScript("OnClick", function(self) if r.entry then Tab.Toggle(r.entry, self:GetChecked() and true) end end)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnClick", function(self, mouse)
        if mouse == "RightButton" then              -- the game's player menu, on the character shown
            if r.entry then PP.Annuaire.Menu(r.entry.shown, self) end
            return
        end
        if r.entry and r.box:IsShown() then Tab.Toggle(r.entry, not r.box:GetChecked()) end
    end)
    r:SetScript("OnEnter", function(self)
        if not self.entry then return end
        local e = self.entry
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(PP.Annuaire.Name(e.shown, e.where ~= "offline"))
        if e.shown.level then GameTooltip:AddLine(L("COREINV_TIP_LEVEL", e.shown.level), 1, 1, 1) end
        for _, line in ipairs(self.tips or {}) do GameTooltip:AddLine(line, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    r:HookScript("OnEnter", function(self) Tab.HoverOn(self) end)
    r:SetScript("OnLeave", function(self)
        GameTooltip:Hide()
        Tab.HoverOff(self)
    end)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetTexture(PP.Annuaire.ART.classes)
    r.icon:SetSize(Tab.CLASS_ICON, Tab.CLASS_ICON)
    r.name = font(r, "GameFontHighlight", "LEFT")
    r.sub = font(r, "GameFontDisableSmall", "LEFT")
    r.state = font(r, "GameFontNormalSmall", "RIGHT")
    r.state:SetPoint("RIGHT", r, "RIGHT", -8, 0)
    r.action = button(r, Tab.ACTION_W, 20)
    r.action:SetPoint("RIGHT", r, "RIGHT", -4, 0)
    r.action:SetScript("OnClick", function() if r.onAction then r.onAction() end end)
    -- Réinviter names its whole target (Codex on #123).
    r.action:SetScript("OnEnter", function(self)
        if not r.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(r.tip)
        GameTooltip:Show()
    end)
    r.action:SetScript("OnLeave", function()
        GameTooltip:Hide()
        Tab.HoverOff(r)
    end)
    rows[i] = r
    return r
end

-- The name and its second line end where the right side begins: the button,
-- else the state, else the row's edge.
local function layoutRight(r)
    local edge = (r.action:IsShown() and r.action) or (r.state:IsShown() and r.state) or nil
    for _, fs in ipairs({ r.name, r.sub }) do
        if edge then fs:SetPoint("RIGHT", edge, "LEFT", -6, 0) else fs:SetPoint("RIGHT", r, "RIGHT", -8, 0) end
    end
end

-- A lead's Inviter on hover (the polish pass): one invite now, no warning,
-- the boxes left as they are. Shown while the pointer is on the row or on the
-- button itself.
function Tab.HoverOn(r)
    if not r.hover then return end
    r.action:SetText(r.hover[1])
    r.onAction, r.tip = r.hover[2], r.hover[3]
    r.action:Show()
    r.state:Hide()
    layoutRight(r)
end
function Tab.HoverOff(r)
    if not r.hover or r:IsMouseOver() or r.action:IsMouseOver() then return end
    r.action:Hide()
    r.onAction, r.tip = nil, nil
    r.state:SetShown(r.right ~= nil)
    layoutRight(r)
end

-- A person's line in the last run, by their key.
local function runRows(run)
    local out = {}
    for _, r in ipairs(run and run.rows or {}) do out[r.key] = r end
    return out
end

-- A run's row: its text, its colour, and whether it takes the second line.
local LINE_STATES = {
    waiting = { "COREINV_ROW_WAITING", "grey" }, invited = { "COREINV_ROW_INVITED", "gold" },
    joined = { "COREINV_ROW_JOINED", "green" }, noanswer = { "COREINV_ROW_NOANSWER", "orange", true },
    notwarned = { "COREINV_ROW_NOTWARNED", "grey", true }, notinvited = { "COREINV_ROW_NOTINVITED", "grey", true },
}
local FAILS = { declined = { "COREINV_ROW_DECLINED", "orange", true }, grouped = { "COREINV_ROW_GROUPED", "orange", true },
                error = { "COREINV_ROW_ERROR", "red", true } }
local function lineState(line)
    if line.state == "failed" then return FAILS[line.reason or "error"] or FAILS.error end
    return LINE_STATES[line.state] or LINE_STATES.waiting
end

-- One row drawn for the person `e`; its height.
local function drawRow(r, e, ctx)
    local c = Live.Core()
    local g, kind, live = ctx.g, ctx.kind, ctx.live
    local status = statusOf(e, g)
    local line = ctx.run and ctx.run[e.key]
    -- In the group, the live state says so; a run's "joined" line is only
    -- ever stale (someone who left or logged off since, #127).
    if line and (status == "group" or line.state == "joined") then line = nil end
    r.entry, r.onAction, r.tip, r.tips, r.hover = e, nil, nil, {}, nil
    r.action:Hide()
    r.box:Hide()
    local sub, right, action
    -- The second line: an alt's main (section 6), or a run's result about
    -- this person, naming the character it was about when another one shows
    -- now (Codex on #123).
    if e.where == "alt" then
        sub = paint("grey", L("COREINV_ALT_OF", PP.Annuaire.Esc(e.main.name)))
        r.tips[#r.tips + 1] = L("COREINV_ALT_OF", PP.Annuaire.Esc(e.main.name))
    end
    if line then
        local st = lineState(line)
        local text = L(st[1])
        if line.guid ~= e.shown.guid then text = L("COREINV_ROW_OTHER", PP.Annuaire.Esc(line.name), text) end
        if st[3] then sub = paint(st[2], text) else right = paint(st[2], text) end
        r.tips[#r.tips + 1] = text
        if not live and (line.state == "failed" or line.state == "noanswer") then
            if c.CanRetry(line) then
                action = { L("COREINV_RETRY"), function() Tab.Retry(line) end }
                r.tip = L("COREINV_RETRY_TIP", PP.Annuaire.Esc(line.name))
            elseif c.Pending(line.guid) then
                right = paint("gold", L("COREINV_ST_PENDING"))
            end
        end
    end
    if status == "group" then
        right = paint("green", L("COREINV_ST_GROUP"))
    elseif status == "pending" and not right then
        right = paint("gold", L("COREINV_ST_PENDING"))
    elseif status == "sent" then
        local s = view.sent[e.shown.guid]
        right = paint("gold", L(s.what == "invited" and "COREINV_ROW_INVITED" or "COREINV_ROW_SUGGESTED"))
    elseif online(status) and not live then
        if kind == "lead" then
            local ticked = isTicked(e, g)
            r.box:SetChecked(ticked)
            r.box:Show()
            if status == "alt" and not action then
                if ticked then
                    right = paint("gold", L("COREINV_INVITE_ALT"))
                elseif ctx.swap then
                    -- What the lead's start does for this alt, said on hover
                    -- (the final adjustments).
                    right = paint("muted", L("COREINV_NOTIFY_ONLY"))
                    r.tips[#r.tips + 1] = " "
                    r.tips[#r.tips + 1] = paint("gold", L("COREINV_NOTIFY_ONLY"))
                    r.tips[#r.tips + 1] = L("COREINV_NOTIFY_TIP", PP.Annuaire.Esc(e.shown.name),
                                            PP.Annuaire.Esc(e.main.name))
                end
            end
            if not action then
                r.hover = { L("COREINV_INVITE"), function() Tab.Send(e) end,
                            L("COREINV_INVITE_ONE_TIP", PP.Annuaire.Esc(e.shown.name)) }
            end
        elseif not action then
            action = { L(kind == "suggest" and "COREINV_SUGGEST" or "COREINV_INVITE"), function() Tab.Send(e) end }
        end
    end
    if action then
        r.action:SetText(action[1])
        r.onAction = action[2]
        r.action:Show()
        right = nil
    end
    r.right = right
    r.state:SetText(right or "")
    r.state:SetShown(right ~= nil)
    local offline = e.where == "offline" and status ~= "group"
    r.name:SetText(PP.Annuaire.Name(e.shown, not offline))
    r.sub:SetText(sub or "")
    r.sub:SetShown(sub ~= nil)
    r.hl:SetShown(r.box:IsShown())
    local h = offline and Tab.ROW_OFF or (sub and Tab.ROW_TWO or Tab.ROW_H)
    -- The class icon, then the name; a lead's names all after the boxes'
    -- column, offline ones too (the polish pass).
    local left = ctx.indent and Tab.BOX_W or 8
    PP.Annuaire.ClassIcon(r.icon, e.shown.classToken)
    r.icon:SetDesaturated(offline)
    r.icon:SetAlpha(offline and 0.5 or 1)
    r.icon:ClearAllPoints()
    r.icon:SetPoint("LEFT", r, "LEFT", left, 0)
    if r.icon:IsShown() then left = left + Tab.CLASS_ICON + 6 end
    r.name:ClearAllPoints()
    r.sub:ClearAllPoints()
    if sub then
        r.name:SetPoint("TOPLEFT", r, "TOPLEFT", left, -4)
        r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
    else
        r.name:SetPoint("LEFT", r, "LEFT", left, 0)
    end
    layoutRight(r)
    -- A redraw under the pointer keeps the hover's button.
    if r.hover and r:IsMouseOver() then Tab.HoverOn(r) end
    return h
end

-- A section's header: the Annuaire's collapsible-header bar, gold and
-- quieter (the polish pass); a click folds it.
local function header(parent, onClick)
    local h = CreateFrame("Button", nil, parent)
    h:SetHeight(Tab.HEAD_H)
    local ART = PP.Annuaire.ART
    local function part(key, layer)
        local t = h:CreateTexture(nil, layer)
        t:SetTexture(ART.header)
        t:SetTexCoord(unpack(ART[key]))
        t:SetVertexColor(1, 0.82, 0)
        t:SetAlpha(Tab.HEAD_ALPHA)
        return t
    end
    h.left = part("left", "BORDER")
    h.left:SetSize(76, 18)
    h.left:SetPoint("LEFT", h, "LEFT", 0, 0)
    h.right = part("right", "BORDER")
    h.right:SetSize(76, 18)
    h.right:SetPoint("RIGHT", h, "RIGHT", 0, 0)
    h.middle = part("middle", "BACKGROUND")
    h.middle:SetHeight(18)
    h.middle:SetPoint("LEFT", h.left, "RIGHT", -20, 0)
    h.middle:SetPoint("RIGHT", h.right, "LEFT", 20, 0)
    h.text = font(h, "GameFontNormal", "LEFT")
    h.toggle = h:CreateTexture(nil, "ARTWORK")
    h.toggle:SetSize(14, 14)
    h.toggle:SetPoint("LEFT", h, "LEFT", 8, 0)
    h.text:SetPoint("LEFT", h.toggle, "RIGHT", 6, 0)
    h:SetScript("OnClick", function() onClick() end)
    return h
end

-- A run's results in one line, the empty kinds left out (section 10).
local RESULTS = { { "joined", "COREINV_SUM_JOINED" }, { "declined", "COREINV_SUM_DECLINED" },
                  { "grouped", "COREINV_SUM_GROUPED" }, { "error", "COREINV_SUM_ERROR" },
                  { "noanswer", "COREINV_SUM_NOANSWER" }, { "notinvited", "COREINV_SUM_NOTINVITED" } }
local function results(run)
    local n = {}
    for _, r in ipairs(run.rows) do
        local k = r.state == "failed" and (r.reason or "error") or (r.state == "notwarned" and "notinvited" or r.state)
        n[k] = (n[k] or 0) + 1
    end
    local parts = {}
    for _, kv in ipairs(RESULTS) do
        if (n[kv[1]] or 0) > 0 then parts[#parts + 1] = L(kv[2], n[kv[1]]) end
    end
    return L("COREINV_END_" .. string.upper(run.why or "done")) .. "\n" .. table.concat(parts, " · ")
end

-- The lead's settings in two lines (section 9).
local function summary()
    local s = Live.Settings()
    local parts = {}
    if s.guild then parts[#parts + 1] = L("COREINV_SUM_GUILD") end
    if s.whisper then parts[#parts + 1] = L("COREINV_SUM_WHISPER") end
    if s.swap then parts[#parts + 1] = L("COREINV_SUM_SWAP") end
    local warn = #parts > 0 and table.concat(parts, " · ") or L("COREINV_SUM_NONE")
    local delay = (s.delay or 0) > 0 and L("COREINV_SUM_DELAY", paint("gold", L("COREINV_SECONDS", s.delay))) or L("COREINV_SUM_NODELAY")
    return warn .. "\n" .. delay
end

-- The run going, in the footer (section 10).
local function progress(cur)
    if cur.paused or API.InCombat() then return L("COREINV_RUN_PAUSED"), "GameFontHighlightSmall" end
    if cur.convertClick then return L("COREINV_RUN_CONVERT"), "GameFontHighlightSmall" end
    if cur.phase == "warning" then
        return L("COREINV_RUN_WARNING", math.min(cur.warned or 0, cur.warnTotal or 0), cur.warnTotal or 0),
            "GameFontHighlightSmall"
    end
    if cur.phase == "countdown" then
        return L("COREINV_RUN_COUNTDOWN", math.max(0, math.ceil((cur.inviteAt or 0) - GetTime()))), "GameFontNormalLarge"
    end
    local sent = 0
    for _, r in ipairs(cur.rows) do if r.state ~= "waiting" and r.state ~= "notwarned" then sent = sent + 1 end end
    return L("COREINV_RUN_INVITING", sent, #cur.rows), "GameFontHighlightSmall"
end

-- After a run of this team ends, the boxes are its people never invited, and
-- nobody else of it (the UX pass: Inviter les restants is that selection;
-- someone who declined isn't ticked again by default).
local function seed(run, list)
    if view.seeded == run then return end
    view.seeded, view.touched = run, false   -- the run itself: ids restart with a new core
    local left = Live.Core().Remaining()
    -- Exclusively: a main the lead left out of the run stays out (Codex on
    -- #125), and so does anyone else of the team, until a box changes.
    for _, e in ipairs(list) do
        local again = false
        for guid in pairs(e.guids) do if left[guid] then again = true end end
        setTick(e, again)
    end
end

-- Something counts down (a countdown, the hold, a row's sent state): the
-- page redraws a few times a second while shown.
local function ticking()
    local c = Live.Core()
    if c.Current() or c.HoldLeft() > 0 then return true end
    for _, s in pairs(view.sent) do if GetTime() - s.at < Tab.SENT_FOR then return true end end
    return false
end

local function footer(m, kind, team, list, g, run, nTicked, nReminders)
    local f = page.foot
    local c = Live.Core()
    local cur = c.Current()
    local text, object = nil, "GameFontHighlightSmall"
    local primary, secondary   -- { label, fn, enabled, tooltip }
    local options = { L("COREINV_OPTIONS"), function() PP.Options.Open("OPTIONS_CORELEAD") end, true }
    if not team then
        f:Hide()
        return
    end
    f:Show()
    if cur then
        text, object = progress(cur)
        local cancel = { L("COREINV_CANCEL"), Tab.Launch, true }
        if cur.convertClick then
            primary, secondary = { L("COREINV_CONVERT"), Tab.Convert, not API.InCombat() }, cancel
        else
            primary, secondary = cancel, m == "lead" and options or nil
        end
    elseif kind == "suggest" then
        text = L("COREINV_SUGGEST_FOOT")
    else
        local hold = c.HoldLeft()
        local blocked = API.InCombat() or hold > 0
        if kind == "lead" then
            local remaining = run and run.phase == "ended" and view.seeded == run and not view.touched
            if remaining then text = results(run) else text = summary() end
            -- With nobody ticked, the reminders alone are a start (6.8: a
            -- core all on alts; Codex on #125); the button says what it sends.
            local label, count = "COREINV_LAUNCH", nTicked
            if remaining and nTicked > 0 then label = "COREINV_REMAINING"
            elseif nTicked == 0 and nReminders > 0 then label, count = "COREINV_REMIND", nReminders end
            primary = { L(label, count), Tab.Launch, count > 0 and not blocked }
            secondary = options
        else
            local _, n = mainsSet(list, g)
            local alts = false
            for _, e in ipairs(list) do if statusOf(e, g) == "alt" then alts = true end end
            -- No sentence: the button says it, its tooltip says how (the polish pass).
            primary = { L(alts and "COREINV_INVITE_MAINS" or "COREINV_INVITE_ALL", n), Tab.Launch,
                        n > 0 and not blocked,
                        L("COREINV_RAIDER_FOOT") .. (alts and "\n" .. L("COREINV_RAIDER_MAINS") or "") }
        end
        if API.InCombat() then text = paint("red", L("COREINV_NO_COMBAT"))
        elseif hold > 0 then text = L("COREINV_NO_HOLD", math.ceil(hold)) end
    end
    -- A client line naming nobody ("Your party is full."), as the client wrote it.
    local shown = cur or run
    local last = shown and shown.lines[#shown.lines]
    if last then
        local said = paint("orange", PP.Annuaire.Esc(last))
        text = text and (text .. "\n" .. said) or said
    end
    if view.message then text, object = paint("red", view.message), "GameFontHighlightSmall" end
    f.text:SetFontObject(object)
    f.text:SetText(text or "")
    for _, spec in ipairs({ { f.primary, primary }, { f.secondary, secondary } }) do
        local b, s = spec[1], spec[2]
        b:SetShown(s ~= nil)
        if s then
            b:SetText(s[1])
            b.fn = s[2]
            b:SetEnabled(s[3] == true)
        end
        b.tip = s and s[4] or nil
    end
    f.primary:ClearAllPoints()
    f.primary:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, Tab.PAD)
    if secondary then
        f.primary:SetPoint("RIGHT", f.secondary, "LEFT", -6, 0)
    else
        f.primary:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    end
    -- As tall as what it holds: the text, then the buttons right under it
    -- (the polish pass); the list above gives way (section 10).
    local said = (text or "") ~= ""
    f.text:SetShown(said)
    local h = Tab.PAD
    if said then h = h + (f.text:GetStringHeight() or 0) + Tab.PAD end
    if primary then h = h + 24 + Tab.PAD end
    f:SetHeight(math.max(h, Tab.PAD * 2))
end

function Tab.Redraw()
    if not (page and page:IsShown()) then return end
    local m, t = mode()
    if not m then return Tab.Hide() end
    local team, fromNote = teamFor(m, t)
    view.drawn = { mode = m, team = team }
    local c = Live.Core()
    local g = Live.Group()
    local live = c.Current() ~= nil
    local kind = kindOf(m, g, live)
    page.title:SetText(L("COREINV_PAGE_TITLE"))

    -- The team: a dropdown for a lead with no team in their note (section 2),
    -- else its name.
    local picking = m == "lead" and not fromNote
    page.pick:SetShown(picking)
    page.pick:SetEnabled(not live)
    if page.pick.SetDefaultText then page.pick:SetDefaultText(L("COREINV_PICK")) end
    if picking and page.pick.GenerateMenu then page.pick:GenerateMenu() end
    if not page.pick.SetupMenu then page.pick:SetText(team and teamText(team) or L("COREINV_PICK")) end
    page.team:SetShown(not picking and team ~= nil)
    page.team:SetText(team and teamText(team) or "")

    local run = c.Shown()
    if run and run.team ~= team then run = nil end
    local list = team and people(team) or {}
    if run and run.phase == "ended" and kind == "lead" then seed(run, list) end
    local byKey = run and runRows(run) or nil
    if kind == "suggest" then byKey = nil end

    -- The counts (section 2).
    local on, off = {}, {}
    for _, e in ipairs(list) do
        -- A run's people stay where they are while it goes (section 5).
        if e.where ~= "offline" or (live and byKey and byKey[e.key]) then on[#on + 1] = e else off[#off + 1] = e end
    end
    local _, nTicked = tickedSet(list, g)
    -- The online alts left unticked: each gets the reminder at a start.
    local nReminders = 0
    if Live.Settings().swap then
        for _, e in ipairs(list) do
            if statusOf(e, g) == "alt" and not isTicked(e, g) then nReminders = nReminders + 1 end
        end
    end
    -- The counts said once each (the polish pass): the core's size here, the
    -- online in En ligne's header, what a start takes on its button; a
    -- lead's selection on the right.
    page.online:SetText(team and L(#list == 1 and "COREINV_MEMBER_ONE" or "COREINV_MEMBERS", #list) or "")
    -- What a start does (the final adjustments): "3 sélectionné(s) · 1 rappel",
    -- "Aucun sélectionné".
    local countText = ""
    if team and not live and kind == "lead" then
        countText = nTicked == 0 and L("COREINV_NONE_SELECTED") or L("COREINV_SELECTED", nTicked)
        if nReminders > 0 then
            countText = countText .. " · " .. L(nReminders == 1 and "COREINV_REMINDER_ONE" or "COREINV_REMINDERS",
                                                nReminders)
        end
    end
    page.count:SetText(countText)

    -- The list.
    local ctx = { g = g, kind = kind, live = live, run = byKey, swap = Live.Settings().swap, indent = kind == "lead" }
    local width = page.scroll:GetWidth() or 0
    if width > 0 then page.content:SetWidth(width) end
    local y, used = 0, 0
    local function place(fr, h)
        fr:ClearAllPoints()
        fr:SetPoint("TOPLEFT", page.content, "TOPLEFT", 0, -y)
        fr:SetPoint("TOPRIGHT", page.content, "TOPRIGHT", 0, -y)
        fr:SetHeight(h)
        fr:Show()
        y = y + h
    end
    page.hOn:SetShown(team ~= nil and #list > 0)
    page.hOff:SetShown(team ~= nil and #off > 0)
    page.empty:Hide()
    if team and #list > 0 then
        local openOn = PP.db.coreInviteOnline ~= false
        page.hOn.text:SetText(L("COREINV_SECTION_ONLINE", #on))
        page.hOn.toggle:SetTexture(openOn and PP.Annuaire.ART.minus or PP.Annuaire.ART.plus)
        place(page.hOn, Tab.HEAD_H)
        local selecting = kind == "lead" and not live
        page.all:SetShown(selecting)
        page.allText:SetShown(selecting)
        if selecting then
            local eligible, ticked = 0, 0
            for _, e in ipairs(on) do
                if online(statusOf(e, g)) then
                    eligible = eligible + 1
                    if isTicked(e, g) then ticked = ticked + 1 end
                end
            end
            -- Three states (the final adjustments): none, some (a dash on the
            -- empty box: the client's check button has no third state), all.
            page.all:SetChecked(eligible > 0 and ticked == eligible)
            page.allPartial:SetShown(ticked > 0 and ticked < eligible)
            page.all:SetEnabled(eligible > 0)
            page.allText:SetText(L("COREINV_SELECT_ALL"))
        end
        if not openOn then
            on = {}
        elseif #on == 0 then
            page.empty:SetText(L("COREINV_NONE_ONLINE"))
            page.empty:ClearAllPoints()
            page.empty:SetPoint("TOPLEFT", page.content, "TOPLEFT", 10, -y - 6)
            page.empty:Show()
            y = y + Tab.ROW_H
        end
        for _, e in ipairs(on) do
            used = used + 1
            local r = row(used)
            place(r, drawRow(r, e, ctx))
        end
        if #off > 0 then
            local open = PP.db.coreInviteOffline ~= false
            page.hOff.text:SetText(L("COREINV_SECTION_OFFLINE", #off))
            page.hOff.toggle:SetTexture(open and PP.Annuaire.ART.minus or PP.Annuaire.ART.plus)
            place(page.hOff, Tab.HEAD_H)
            if open then
                for _, e in ipairs(off) do
                    used = used + 1
                    local r = row(used)
                    place(r, drawRow(r, e, ctx))
                end
            end
        end
    elseif team then
        page.empty:SetText(L("COREINV_EMPTY_TEAM"))
        page.empty:ClearAllPoints()
        page.empty:SetPoint("TOPLEFT", page.content, "TOPLEFT", 10, -6)
        page.empty:Show()
    end
    for i = used + 1, #rows do rows[i]:Hide(); rows[i].entry = nil end
    page.content:SetHeight(math.max(1, y))
    footer(m, kind, team, list, g, run, nTicked, nReminders)
    -- The scroll bar's gutter only when the list scrolls: else the headers
    -- reach the footer's right margin (the polish pass).
    local fits = y <= (page.scroll:GetHeight() or 0)
    page.scroll:SetPoint("BOTTOMRIGHT", page.foot, "TOPRIGHT", fits and -12 or -30, 4)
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

    -- The header (section 2): the title, the team on its right, the counts.
    page.title = font(page, "GameFontNormalLarge", "LEFT")
    page.title:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -14)
    local tpl = PP.Annuaire.Template("WowStyle1DropdownTemplate", "UIPanelButtonTemplate")
    page.pick = CreateFrame(tpl == "UIPanelButtonTemplate" and "Button" or "DropdownButton", nil, page, tpl)
    page.pick:SetSize(Tab.PICK_W, 22)
    page.pick:SetPoint("TOPRIGHT", page, "TOPRIGHT", -12, -10)
    if tpl == "WowStyle1DropdownTemplate" then
        page.pick:SetupMenu(function(_, root)
            for _, t2 in ipairs(PP.Directory.TEAMS) do
                root:CreateRadio(teamText(t2.key), function() return view.drawn ~= nil and view.drawn.team == t2.key end,
                                 function() Tab.Pick(t2.key) end)
            end
        end)
    else
        -- No dropdown on this client: the button cycles through the teams.
        page.pick:SetScript("OnClick", function()
            local cur = view.drawn and view.drawn.team
            local teams = PP.Directory.TEAMS
            for i, t2 in ipairs(teams) do
                if t2.key == cur then return Tab.Pick(teams[i % #teams + 1].key) end
            end
            Tab.Pick(teams[1].key)
        end)
    end
    page.pick:Hide()
    page.team = font(page, "GameFontNormalLarge", "RIGHT")
    page.team:SetPoint("TOPRIGHT", page, "TOPRIGHT", -14, -14)
    page.online = font(page, "GameFontHighlightSmall", "LEFT")
    page.online:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -40)
    page.count = font(page, "GameFontHighlightSmall", "RIGHT")
    page.count:SetPoint("TOPRIGHT", page, "TOPRIGHT", -14, -40)
    page.count:SetPoint("LEFT", page.online, "RIGHT", 8, 0)

    -- The footer (sections 9, 10): a divider, a text that wraps, the buttons.
    local foot = CreateFrame("Frame", nil, page)
    foot:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
    foot:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    foot:SetHeight(Tab.FOOT_H)
    foot.divider = foot:CreateTexture(nil, "ARTWORK")
    foot.divider:SetColorTexture(1, 0.82, 0, 0.25)
    foot.divider:SetHeight(1)
    foot.divider:SetPoint("TOPLEFT", foot, "TOPLEFT", 12, 0)
    foot.divider:SetPoint("TOPRIGHT", foot, "TOPRIGHT", -12, 0)
    foot.text = foot:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    foot.text:SetJustifyH("LEFT")
    foot.text:SetJustifyV("TOP")
    foot.text:SetWordWrap(true)
    foot.text:SetPoint("TOPLEFT", foot, "TOPLEFT", 14, -8)
    foot.text:SetPoint("RIGHT", foot, "RIGHT", -14, 0)
    foot.secondary = button(foot, 84, 24)
    foot.secondary:SetPoint("BOTTOMRIGHT", foot, "BOTTOMRIGHT", -12, Tab.PAD)
    foot.primary = button(foot, 160, 24)
    for _, b in ipairs({ foot.primary, foot.secondary }) do
        b:SetScript("OnClick", function(self) if self.fn then self.fn() end end)
        b:SetScript("OnEnter", function(self)
            if not self.tip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self:GetText())
            GameTooltip:AddLine(self.tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    page.foot = foot

    -- The list, between the header and the footer, as wide as the page.
    page.scroll = CreateFrame("ScrollFrame", nil, page, "ScrollFrameTemplate")
    page.scroll:SetPoint("TOPLEFT", page, "TOPLEFT", 10, -58)
    page.scroll:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT", -30, 4)
    page.content = CreateFrame("Frame", nil, page.scroll)
    page.content:SetSize(Tab.CONTENT_W, 1)
    page.scroll:SetScrollChild(page.content)
    page.scroll:HookScript("OnSizeChanged", function(_, w)
        if type(w) == "number" and w > 0 then page.content:SetWidth(w) end
    end)
    local sb = page.scroll.ScrollBar
    if type(sb) == "table" and sb.SetHideIfUnscrollable then sb:SetHideIfUnscrollable(true) end
    page.hOn = header(page.content, function() Tab.ToggleOnline() end)
    page.all = CreateFrame("CheckButton", nil, page.hOn, "UICheckButtonTemplate")
    page.all:SetSize(22, 22)
    page.allText = font(page.hOn, "GameFontNormalSmall", "RIGHT")
    page.allText:SetPoint("RIGHT", page.hOn, "RIGHT", -8, 0)
    page.all:SetPoint("RIGHT", page.allText, "LEFT", -2, 0)
    page.all:SetScript("OnClick", function(self) Tab.SelectAll(self:GetChecked() and true) end)
    page.allPartial = page.all:CreateTexture(nil, "OVERLAY")
    page.allPartial:SetColorTexture(1, 0.82, 0)
    page.allPartial:SetSize(10, 3)
    page.allPartial:SetPoint("CENTER", page.all, "CENTER", 0, 0)
    page.allPartial:Hide()
    page.hOff = header(page.content, function() Tab.ToggleOffline() end)
    page.empty = font(page.content, "GameFontDisable", "LEFT")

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
function Tab.Reset()
    view.ticked, view.sent, view.message, view.seeded, view.touched = {}, {}, nil, nil, false
end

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

Tab._test = { view = view, rows = rows, reset = function()
    Tab.Reset()
    view.drawn = nil
end }
