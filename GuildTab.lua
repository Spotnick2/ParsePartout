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
-- The option "Ouvrir la fenêtre de guilde sur l'annuaire" (PP.db.openOnDirectory,
-- #24, off by default: the player's decision): each opening of the window owes the directory, shown
-- a frame after the guild's tabs are first there (as a click on our tab
-- does): at once, or when the guild's club arrives later (the session's first
-- open: no club yet, Blizzard shows Chat, then CLUB_ADDED selects the guild).
-- A click on any side tab, ours or Blizzard's, settles it; a closed window
-- never opens. And our tab comes second, right under the Chat tab, which
-- always stays first (the owner, 2026-12-02): the one place we move a piece
-- of Blizzard's, the Roster tab, one slot down under ours (every other tab,
-- Blizzard's and GuildSpy's, hangs under it). Its anchor is read just before
-- we move it and put back as soon as the option is off or our tab hides.
--
-- With GuildSpy: ours goes under GuildSpy's tabs, re-placed when GuildSpy
-- places its own; showing ours hides GuildSpy's panel, and showing GuildSpy's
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
local rosterAnchor, rosterMoved   -- the Roster tab's anchor before ours moved it; whether it's moved
local pendingOpen             -- this opening still owes the directory (opened with the option on)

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
local function pack(...) return { n = select("#", ...), ... } end
local function keepRosterAnchor(roster)
    rosterAnchor = {}
    for i = 1, tonumber(roster:GetNumPoints()) or 1 do
        local p = pack(roster:GetPoint(i))
        if p[1] then rosterAnchor[#rosterAnchor + 1] = p end
    end
end
local function anchorTo(region, points)
    region:ClearAllPoints()
    for _, p in ipairs(points) do region:SetPoint(unpack(p, 1, p.n)) end
end
local function restoreRoster(cf)
    if not rosterMoved then return end
    rosterMoved = false
    anchorTo(cf.RosterTab, rosterAnchor)
end

-- The lowest tab shown among Blizzard's last guild tabs and GuildSpy's.
local function lowestTab(cf)
    local below = cf.GuildInfoTab
    local play = cf.GuildPreferredPlaySettingsTab
    if play and play:IsShown() then below = play end
    local gsui = guildSpyUI()
    for _, key in ipairs({ "tab", "ptab" }) do
        local t = gsui and rawget(gsui, key)
        if type(t) == "table" and t.IsShown and t:IsShown() then below = t end
    end
    return below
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
    local roster = cf.RosterTab
    -- Its anchor as it is now (Blizzard's, or a skin's), read before each move.
    if openOnDirectory() and roster and not rosterMoved then keepRosterAnchor(roster) end
    if openOnDirectory() and roster and #rosterAnchor > 0 then
        -- Second: ours where the Roster tab was (under Chat), Roster a slot down.
        anchorTo(tab, rosterAnchor)
        anchorTo(roster, { pack("TOPLEFT", tab, "BOTTOMLEFT", 0, -20) })
        rosterMoved = true
    else
        restoreRoster(cf)
        tab:ClearAllPoints()
        tab:SetPoint("TOPLEFT", lowestTab(cf), "BOTTOMLEFT", 0, -20)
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

-- Placed now, and again a frame later (after GuildSpy's own hook has run).
local function placeSoon()
    GuildTab.Place()
    C_Timer.After(0, GuildTab.Place)
end

function GuildTab.Refresh()
    if tab then tab.tooltip = PP.L("TAB_TOOLTIP") end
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

-- GuildSpy's tabs: its own placing moves ours, its panel showing hides ours.
local hookedGuildSpy = false
function GuildTab.HookGuildSpy()
    local gsui = guildSpyUI()
    if hookedGuildSpy or not gsui then return end
    hookedGuildSpy = true
    if type(gsui.PlaceTab) == "function" then hooksecurefunc(gsui, "PlaceTab", placeSoon) end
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
        tab, host, hookedGuildSpy, rosterAnchor, rosterMoved, pendingOpen = nil, nil, false, nil, false, false
    end,
}
