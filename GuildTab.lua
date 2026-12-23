-- GuildTab.lua: the "Annuaire" side tab of Blizzard's guild window (#18).
-- GuildSpy's measured pattern (GuildSpy UI.lua, live-tested with roster
-- sorts and note and rank edits unblocked, GlassUI docs/FOREVER-PROBE.md):
--   - a RightSideTabTemplate tab, placed after Blizzard lays its tabs out (a
--     post-hook of UpdateCommunitiesTabs, then again a frame later), shown
--     only while the guild's tabs are (GuildInfoTab shown);
--   - an opaque host over the content area, one strata above the window,
--     hidden on any mode change (SetDisplayMode) and when the window hides;
--   - Blizzard's tabs unchecked when ours shows, and again a frame later.
-- Never SetDisplayMode, never open or toggle the window, never write a field
-- of CommunitiesFrame, never touch the roster's columns or rows.
--
-- Our tab is always second, right under the Chat tab, which stays first (the
-- owner, 2026-12-02, #29): the one place we move a piece of Blizzard's, the
-- Roster tab, one slot down under ours (every other tab, Blizzard's and
-- GuildSpy's, hangs under it), and back as soon as our tab hides (a
-- community, another guild). Each of its points keeps its shape and offsets;
-- only the frame it hangs from changes, Chat to ours and back, so a skin's
-- chain keeps its gaps (EllesmereUI's 10 px, ElvUI's 1 px) and a later edit
-- of them. A Roster tab with any point hung from anything but Chat is a
-- skin's own layout, never moved; ours then goes under the lowest side tab,
-- clear of them all (#32, AltStable #607).
--
-- The option "Ouvrir la fenêtre de guilde sur l'annuaire" (PP.db.openOnDirectory,
-- #24, off by default: the player's decision) makes the directory the default
-- view: each opening of the window owes it, shown a frame after the guild's
-- tabs are first there (as a click on our tab does): at once, or when the
-- guild's club arrives later (the session's first open: no club yet, Blizzard
-- shows Chat, then CLUB_ADDED selects the guild). A click on any side tab,
-- ours or Blizzard's, settles it; a closed window never opens.
--
-- With GuildSpy: showing ours hides GuildSpy's panel, and showing GuildSpy's
-- hides ours. Either load order works (the hooks go on at PLAYER_LOGIN).

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local GuildTab = {}
PP.GuildTab = GuildTab

GuildTab.ICON = "Interface\\AddOns\\ParsePartout\\Media\\Logo"
-- Above everything in the guild window's content area (GuildSpy: a level
-- alone let the member list show through, so the strata above too).
GuildTab.LEVEL = 1300
GuildTab.PANEL_LEVEL = GuildTab.LEVEL + 2
GuildTab.BG = { 0.04, 0.045, 0.055, 1 }     -- opaque: chat and names showed through 0.97
GuildTab.STRATA_ABOVE = { BACKGROUND = "LOW", LOW = "MEDIUM", MEDIUM = "HIGH", HIGH = "DIALOG",
                          DIALOG = "FULLSCREEN", FULLSCREEN = "FULLSCREEN_DIALOG" }
GuildTab.BLIZZARD_TABS = { "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab", "GuildPreferredPlaySettingsTab" }

local tab, host
local pendingOpen                 -- this opening still owes the directory (opened with the option on)

local function guildSpyUI()
    local gs = rawget(_G, "GuildSpy")
    local ui = type(gs) == "table" and rawget(gs, "UI")
    return type(ui) == "table" and ui or nil
end

local function blizzardTabs(cf, checked)
    for _, key in ipairs(GuildTab.BLIZZARD_TABS) do
        local t = cf[key]
        if t and t.SetChecked then t:SetChecked(checked) end
    end
end

function GuildTab.IsShown() return host ~= nil and host:IsVisible() end

function GuildTab.Hide()
    if host then host:Hide() end
    if tab then tab:SetChecked(false) end
end

function GuildTab.Show()
    local cf = rawget(_G, "CommunitiesFrame")
    if not cf or not host then return end
    pendingOpen = false
    PP.Window.Hide()
    local gsui = guildSpyUI()
    if gsui and type(gsui.HideInGuild) == "function" then pcall(gsui.HideInGuild) end
    host:Show()
    tab:SetChecked(true)
    blizzardTabs(cf, false)
    PP.Annuaire.Mount(host, GuildTab.PANEL_LEVEL, "guild", host)
end

local function openOnDirectory() return PP.db ~= nil and PP.db.openOnDirectory == true end

-- The opening's directory, once our tab is there (run a frame after Blizzard
-- has set its own view: its SetDisplayMode would hide ours).
local function openPending()
    local cf = rawget(_G, "CommunitiesFrame")
    if pendingOpen and cf:IsShown() and tab:IsShown() then GuildTab.Show() end
end

-- Every point of a region, each with its count (a relative frame may be nil).
-- At least the first: the pinned WowTestKit's GetNumPoints answers nil (#89).
local function pack(...) return { n = select("#", ...), ... } end
local function pointsOf(region)
    local points = {}
    for i = 1, tonumber(region:GetNumPoints()) or 1 do
        local p = pack(region:GetPoint(i))
        if p[1] then points[#points + 1] = p end
    end
    return points
end
local function hangsFrom(points, frame)
    for _, p in ipairs(points) do
        if p[2] == frame then return true end
    end
    return false
end
-- Every point hung from `frame`: one also tied elsewhere (the window) would
-- be stretched by a move (Codex, #33).
local function hangsOnlyFrom(points, frame)
    for _, p in ipairs(points) do
        if p[2] ~= frame then return false end
    end
    return #points > 0
end
-- `points` on `region`, those hung from `from` hung from `to` instead.
local function anchorTo(region, points, from, to)
    region:ClearAllPoints()
    for _, p in ipairs(points) do
        local q = { unpack(p, 1, p.n) }
        if from ~= nil and q[2] == from then q[2] = to end
        region:SetPoint(unpack(q, 1, p.n))
    end
end
-- The lowest shown side tab, Blizzard's or GuildSpy's, by its bottom edge;
-- nil before the window is laid out (no edge yet: placed again a frame later).
local function lowestTab(cf)
    local low, bottom
    local function consider(t)
        if type(t) ~= "table" or t == tab or not t:IsShown() then return end
        local b = t:GetBottom()
        if type(b) == "number" and (bottom == nil or b < bottom) then low, bottom = t, b end
    end
    for _, key in ipairs(GuildTab.BLIZZARD_TABS) do consider(cf[key]) end
    local gsui = guildSpyUI()
    if gsui then
        consider(rawget(gsui, "tab"))
        consider(rawget(gsui, "ptab"))
    end
    return low
end

-- The visible side tabs' outer (right) edge, or nil: the Armory sheet's
-- drawer (#134) carries them on its own edge, and needs room for them too.
function GuildTab.TabsRight()
    local cf = rawget(_G, "CommunitiesFrame")
    if not cf then return nil end
    local right
    local function consider(t)
        if type(t) ~= "table" or not t.IsShown or not t:IsShown() then return end
        local r = t:GetRight()
        if type(r) == "number" and (right == nil or r > right) then right = r end
    end
    consider(tab)
    for _, key in ipairs(GuildTab.BLIZZARD_TABS) do consider(cf[key]) end
    local gsui = guildSpyUI()
    if gsui then
        consider(rawget(gsui, "tab"))
        consider(rawget(gsui, "ptab"))
    end
    return right
end

-- Ours hidden: the Roster tab under Chat again, where it hangs from ours.
local function restoreRoster(cf)
    local roster, chat = cf.RosterTab, cf.ChatTab
    if not (roster and chat and tab) then return end
    local points = pointsOf(roster)
    if hangsFrom(points, tab) then anchorTo(roster, points, tab, chat) end
end

-- After Blizzard (or GuildSpy) lays its tabs out.
function GuildTab.Place()
    local cf = rawget(_G, "CommunitiesFrame")
    if not cf or not tab then return end
    -- The option turned off settles this opening: turned on again, it waits
    -- for the next one (Codex, #25).
    if not openOnDirectory() then pendingOpen = false end
    local info = cf.GuildInfoTab
    -- Only with the guild selected, and only in the guild the addon is for.
    if not (info and info:IsShown()) or not PP.Roster.Home() then
        tab:Hide()
        GuildTab.Hide()
        restoreRoster(cf)
        return
    end
    -- Second: ours where the Roster tab hangs from Chat, as it is now
    -- (Blizzard's place, or a skin's, read on every placement: ElvUI lays it
    -- out again on each), and the Roster tab the same way from ours. Already
    -- under ours: ours hangs from Chat as the Roster tab hangs from ours, so
    -- a gap a skin set after our move is the first gap too (Codex, #33). A
    -- Roster tab a skin hung elsewhere is left as it is (#32): ours under the
    -- lowest side tab, clear of them all (Codex, #33); first, any of its
    -- points a skin left on ours goes back to Chat, so nothing hangs from ours
    -- (no anchor loop). Only a Roster tab all on Chat's chain moves: one also
    -- tied elsewhere is a skin's own layout (Codex, #33). No Roster tab, or no
    -- layout yet: right under Chat.
    local roster, chat = cf.RosterTab, cf.ChatTab
    local points = roster and chat and pointsOf(roster) or {}
    if hangsOnlyFrom(points, tab) then
        anchorTo(tab, points, tab, chat)
    elseif hangsOnlyFrom(points, chat) then
        anchorTo(tab, points)
        anchorTo(roster, points, chat, tab)
    else
        restoreRoster(cf)
        local low = #points > 0 and lowestTab(cf) or nil
        tab:ClearAllPoints()
        tab:SetPoint("TOPLEFT", low or chat or info, "BOTTOMLEFT", 0, -20)
    end
    tab:Show()
    if pendingOpen then C_Timer.After(0, openPending) end
    -- Blizzard just re-checked one of its tabs: if that was a click on it,
    -- SetDisplayMode's hook hides us right after; if we're still shown a
    -- frame later, the panel is ours and its tab must be the checked one.
    if host:IsShown() then
        C_Timer.After(0, function()
            if host:IsShown() then blizzardTabs(cf, false) end
        end)
    end
end

-- Placed now, and again a frame later (after any other hook has run).
local function placeSoon()
    GuildTab.Place()
    C_Timer.After(0, GuildTab.Place)
end

function GuildTab.Refresh()
    if tab then tab.tooltip = PP.L("TAB_TOOLTIP") end
    -- The two views' tabs (#294), under the window from our panel's left edge:
    -- our host's children, so they come and go with it. The host ends 4 above
    -- the window's bottom.
    if host and host.tabs then PP.Window.PlaceTabs(host.tabs, host, "guild", 8, -34) end
end

function GuildTab.Attach()
    local cf = rawget(_G, "CommunitiesFrame")
    if not cf or tab then return end
    tab = CreateFrame("CheckButton", nil, cf, "RightSideTabTemplate")
    tab:SetSize(32, 32)
    tab:SetFrameLevel(510)
    if tab.Icon then tab.Icon:SetTexture(GuildTab.ICON) end
    tab.tooltip2 = nil
    tab:HookScript("OnClick", function() GuildTab.Show() end)
    tab:Hide()
    GuildTab.Refresh()

    host = CreateFrame("Frame", nil, cf)
    local list = cf.CommunitiesList
    if list then
        host:SetPoint("TOPLEFT", list, "TOPRIGHT", 4, 0)
    else
        host:SetPoint("TOPLEFT", cf, "TOPLEFT", 172, -24)
    end
    host:SetPoint("BOTTOMRIGHT", cf, "BOTTOMRIGHT", -6, 4)
    host:SetFrameStrata(GuildTab.STRATA_ABOVE[cf:GetFrameStrata()] or "HIGH")
    host:SetFrameLevel(GuildTab.LEVEL)
    host:EnableMouse(true)                    -- nothing under it takes the clicks
    host.bg = host:CreateTexture(nil, "BACKGROUND")
    host.bg:SetAllPoints(host)
    host.bg:SetColorTexture(unpack(GuildTab.BG))
    host.tabs = PP.Window.MakeTabs(host, "ParsePartoutGuild")
    GuildTab.Refresh()
    host:Hide()

    hooksecurefunc(cf, "UpdateCommunitiesTabs", placeSoon)
    -- A Blizzard tab clicked (even the current one) or a mode change.
    hooksecurefunc(cf, "SetDisplayMode", GuildTab.Hide)
    cf:HookScript("OnHide", GuildTab.Hide)
    -- The option: each opening owes the directory (see the top), settled by
    -- a click on a side tab: Blizzard's here, ours in Show.
    cf:HookScript("OnShow", function()
        pendingOpen = openOnDirectory()
        C_Timer.After(0, openPending)
    end)
    for _, key in ipairs(GuildTab.BLIZZARD_TABS) do
        local t = cf[key]
        if t then t:HookScript("OnClick", function() pendingOpen = false end) end
    end
    placeSoon()
end

-- GuildSpy's tabs: its panel showing hides ours.
local hookedGuildSpy = false
function GuildTab.HookGuildSpy()
    local gsui = guildSpyUI()
    if hookedGuildSpy or not gsui then return end
    hookedGuildSpy = true
    for _, name in ipairs({ "ShowInGuild", "ShowProfessions" }) do
        if type(gsui[name]) == "function" then hooksecurefunc(gsui, name, GuildTab.Hide) end
    end
end

-- The guild known, left or changed: the tab shows or goes.
PP.Roster.OnChange(function(what)
    if what == "guild" and tab then placeSoon() end
end)

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, name)
    if event == "PLAYER_LOGIN" then
        GuildTab.HookGuildSpy()
        -- Blizzard_Communities may already be loaded.
        local ns = rawget(_G, "C_AddOns")
        if ns and ns.IsAddOnLoaded and ns.IsAddOnLoaded("Blizzard_Communities") then GuildTab.Attach() end
        placeSoon()
    elseif event == "ADDON_LOADED" and name == "Blizzard_Communities" then
        GuildTab.Attach()
    end
end)
API.RegisterEvents(frame, { "ADDON_LOADED", "PLAYER_LOGIN" })

GuildTab._test = {
    tab = function() return tab end,
    host = function() return host end,
    reset = function()
        tab, host, hookedGuildSpy, pendingOpen = nil, nil, false, false
    end,
}
