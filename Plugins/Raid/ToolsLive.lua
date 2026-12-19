-- ToolsLive.lua: the raid tools bar on the client (#206, docs/RAID-HELPERS.md
-- section 8). The marks are Blizzard's own secure action (`raidtarget`, which
-- calls the protected SetRaidTarget); « Appel » and « Pull » are ordinary
-- buttons calling C_PartyInfo. Nothing is written to chat or sent: the game's
-- own marks, ready check and countdown are what the raid sees.
--
-- Shown in a group, raid or party, by a state driver on [@raid1,exists] and
-- [@party1,exists] ([group:raid] reads false in combat), in the content the
-- player chose (raidToolsRaid, raidToolsDungeon, raidToolsWorld: the gate,
-- #229). In combat the bar and its secure buttons can't be
-- built, laid out, moved, shown or hidden: those changes wait for
-- PLAYER_REGEN_ENABLED, where `reconcile` makes the bar match the feature's
-- state as it is then (an off then on in one fight, or a raid left in a
-- fight, ends right). Everything else (the events, « Appel » and « Pull »,
-- the countdown's timer, the order) stops at once on Disable.

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local API = PP.API
local Gate = PP.RaidGate
local Tools = ns.Tools
local KEY = "tools"

local Live = {}
ns.ToolsLive = Live

Live.VISIBILITY = "[@raid1,exists] show; [@party1,exists] show; hide"
Live.DIM = 0.45
local ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local SIZE, GAP, HANDLE, WIDE = 28, 2, 24, 58

local active = false     -- between Enable and Disable
local driver = false     -- the visibility driver registered
local bar, handle
local buttons = {}
local cursor = 1
local countdownUntil, countdownToken
local moving = false     -- a drag started; its stop, refused in combat, waits
local waiter = CreateFrame("Frame")
-- While a drag runs: PLAYER_REGEN_DISABLED, whose handlers still run before
-- the lockdown, stops it there, so a fight never starts with the bar on the
-- cursor. A drag still running in the lockdown stops at its end (reconcile).
local dragWatch = CreateFrame("Frame")

local function L(key, ...) return PP.L(key, ...) end

local function isTrue(fn, ...)
    local ok, v = pcall(fn, ...)
    return ok and not API.IsSecret(v) and v == true
end

-- The player's leader and assistant reads; a raise reads as nil.
local function ranks()
    local okL, leader = pcall(UnitIsGroupLeader, "player")
    local okA, assistant = pcall(UnitIsGroupAssistant, "player")
    if not okL then leader = nil end
    if not okA then assistant = nil end
    return leader, assistant
end

-- « Appel » and « Pull »: "yes", "no" or "unknown" (Tools.Permission).
local function permission()
    local leader, assistant = ranks()
    return Tools.Permission(leader, assistant, API.IsSecret)
end

-- The marks: the same in a raid, anyone in a party (Tools.MarkPermission).
local function markPermission()
    local ok, inRaid = pcall(IsInRaid)
    if not ok then inRaid = nil end
    local leader, assistant = ranks()
    return Tools.MarkPermission(inRaid, leader, assistant, API.IsSecret)
end

-- The bar as a whole: the marks' when they show, else Appel and Pull's.
local function barPermission()
    if PP.db.raidToolsMarks ~= false then return markPermission() end
    return permission()
end

local function markName(m)
    local name = rawget(_G, "RAID_TARGET_" .. m)
    if type(name) == "string" and name ~= "" then return name end
    return tostring(m)
end

local function pullSeconds() return Tools.PullSeconds(PP.db.raidToolsPullSeconds) end

--------------------------------------------------------------------------------
-- The tooltips: what a button does, and why it may not.
--------------------------------------------------------------------------------

-- `perm`: whose permission the button needs, permission() by default.
local function tooltip(owner, title, body, perm)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetText(title, 1, 0.82, 0)
    if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
    local p = (perm or permission)()
    if p == "no" then
        GameTooltip:AddLine(L("RAID_TOOLS_DENIED"), 1, 0.3, 0.2, true)
    elseif p == "unknown" then
        GameTooltip:AddLine(L("RAID_TOOLS_UNKNOWN"), 1, 0.3, 0.2, true)
    end
    GameTooltip:Show()
end
local function hideTooltip() GameTooltip:Hide() end

--------------------------------------------------------------------------------
-- The buttons.
--------------------------------------------------------------------------------

-- A secure button, a mark's: both mouse edges registered, acting on the
-- release.
local function secure(tip)
    local b = CreateFrame("Button", nil, bar, "SecureActionButtonTemplate")
    b:SetSize(SIZE, SIZE)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("useOnKeyDown", false)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b:SetScript("OnEnter", function(self)
        local title, body = tip()
        tooltip(self, title, body, markPermission)
    end)
    b:SetScript("OnLeave", hideTooltip)
    return b
end

local function markButton(m)
    local b = secure(function() return markName(m), L("RAID_TOOLS_MARK_TIP") end)
    b.icon:SetTexture(ICON .. m)
    b:SetAttribute("*type1", "raidtarget")
    b:SetAttribute("action", "set")
    b:SetAttribute("shift-action1", "clear")
    b:SetAttribute("marker", m)
    return b
end

-- « Suivante »'s mark: its attribute and its icon together, out of combat.
local function setCursor(i)
    cursor = i
    local m = Tools.ORDER[i]
    buttons.next:SetAttribute("marker", m)
    buttons.next.icon:SetTexture(ICON .. m)
end

-- « Suivante »: a left release out of combat, on, allowed and with a target
-- advances; a right release resets, out of combat. No type2: a right click
-- marks nothing.
local function nextClicked(_, mouse, down)
    if down or not active or Gate.InCombat() then return end
    if mouse == "RightButton" then
        setCursor(1)
    elseif mouse == "LeftButton" and Tools.Advances({ combat = false, on = active, allowed = markPermission(),
        target = isTrue(UnitExists, "target") }) then
        setCursor(Tools.Advance(cursor))
    end
end

local function plain(onClick, tip)
    local b = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    b:SetSize(WIDE, SIZE - 4)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self) tooltip(self, tip()) end)
    b:SetScript("OnLeave", hideTooltip)
    return b
end

local function running() return Tools.Running(countdownUntil, GetTime()) end

local function call(name, ...)
    local fn = C_PartyInfo and C_PartyInfo[name]
    if type(fn) ~= "function" then return end
    local ok, err = pcall(fn, ...)
    if not ok then API.Fail("raid tools", err) end
end

local function texts()
    buttons.ready:SetText(L("RAID_TOOLS_READY"))
    buttons.pull:SetText(running() and L("RAID_TOOLS_CANCEL") or L("RAID_TOOLS_PULL", pullSeconds()))
end

local function build()
    bar = CreateFrame("Frame", "ParsePartoutRaidTools", UIParent)
    bar:SetSize(HANDLE + 4, SIZE + 6)
    bar:SetFrameStrata("MEDIUM")
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints()
    bar.bg:SetColorTexture(0, 0, 0, 0.55)
    bar:Hide()
    -- The driver shows and hides the bar in combat too: an off waiting for
    -- the end of combat keeps the cover on it, never over nothing.
    bar:SetScript("OnShow", function() Live.Shown() end)
    bar:SetScript("OnHide", function() Live.Hidden() end)

    -- The handle: the emblem, dragged out of combat unless locked.
    handle = CreateFrame("Frame", nil, bar)
    handle:SetSize(HANDLE, SIZE)
    handle:SetPoint("LEFT", 2, 0)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle.icon = handle:CreateTexture(nil, "ARTWORK")
    handle.icon:SetSize(HANDLE - 2, HANDLE - 2)
    handle.icon:SetPoint("CENTER")
    handle.icon:SetTexture("Interface\\AddOns\\ParsePartout\\Media\\Logo")
    handle:SetScript("OnDragStart", function()
        if PP.db.raidToolsLock or Gate.InCombat() then return end
        bar:StartMoving()
        moving = true
        API.RegisterEvents(dragWatch, { "PLAYER_REGEN_DISABLED" })
    end)
    -- A drag that ends in combat can't stop there (the bar parents secure
    -- buttons): it stops, and its place is saved, at the end of combat.
    handle:SetScript("OnDragStop", function()
        if Gate.InCombat() then
            API.RegisterEvents(waiter, { "PLAYER_REGEN_ENABLED" })
            return
        end
        Live.StopMoving()
    end)
    handle:SetScript("OnEnter", function(self)
        tooltip(self, L("RAID_TOOLS_TITLE"), L(PP.db.raidToolsLock and "RAID_TOOLS_LOCKED" or "RAID_TOOLS_MOVE"),
            barPermission)
    end)
    handle:SetScript("OnLeave", hideTooltip)

    for _, m in ipairs(Tools.MARKS) do buttons["mark" .. m] = markButton(m) end

    buttons.clear = secure(function() return L("RAID_TOOLS_CLEAR"), L("RAID_TOOLS_CLEAR_TIP") end)
    buttons.clear.icon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
    buttons.clear:SetAttribute("type1", "raidtarget")
    buttons.clear:SetAttribute("action1", "clear")
    buttons.clear:SetAttribute("type2", "raidtarget")
    buttons.clear:SetAttribute("action2", "clear-all")

    buttons.next = secure(function()
        return L("RAID_TOOLS_NEXT"), L("RAID_TOOLS_NEXT_TIP", markName(Tools.ORDER[cursor]))
    end)
    -- "*": a Shift, Ctrl or Alt left click marks too, so no advance ever
    -- goes without its mark (a bare type1 matches no modified click).
    buttons.next:SetAttribute("*type1", "raidtarget")
    buttons.next:SetAttribute("*action1", "set")
    buttons.next.arrow = buttons.next:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    buttons.next.arrow:SetPoint("BOTTOMRIGHT", -1, 1)
    buttons.next.arrow:SetText(">")
    buttons.next:SetScript("PostClick", nextClicked)
    setCursor(1)

    buttons.ready = plain(function()
        if active and permission() == "yes" then call("DoReadyCheck") end
    end, function() return L("RAID_TOOLS_READY"), L("RAID_TOOLS_READY_TIP") end)
    buttons.pull = plain(function()
        if not active or permission() ~= "yes" then return end
        call("DoCountdown", running() and 0 or pullSeconds())
    end, function()
        if running() then return L("RAID_TOOLS_CANCEL"), L("RAID_TOOLS_CANCEL_TIP") end
        return L("RAID_TOOLS_PULL", pullSeconds()), L("RAID_TOOLS_PULL_TIP", pullSeconds())
    end)
end

-- Out of combat only: a drag's end, and the bar's place saved.
function Live.StopMoving()
    if not moving then return end
    moving = false
    dragWatch:UnregisterEvent("PLAYER_REGEN_DISABLED")
    bar:StopMovingOrSizing()
    local point, _, rel, x, y = bar:GetPoint(1)
    if type(point) == "string" and type(rel) == "string" and type(x) == "number" and type(y) == "number" then
        PP.db.raidToolsPos = { point = point, rel = rel, x = x, y = y }
    end
end

-- Out of combat only: the buttons the switches show, in a row, the bar's
-- width and its saved place. Returns how many buttons show.
local function layout()
    local keys = Tools.Layout(PP.db.raidToolsMarks ~= false, PP.db.raidToolsPull ~= false)
    for _, b in pairs(buttons) do b:Hide() end
    local x = HANDLE + 2 + GAP
    for _, key in ipairs(keys) do
        local b = buttons[key]
        b:ClearAllPoints()
        b:SetPoint("LEFT", bar, "LEFT", x, 0)
        b:Show()
        x = x + b:GetWidth() + GAP
    end
    bar:SetWidth(x + 2)
    local pos = PP.db.raidToolsPos
    bar:ClearAllPoints()
    if type(pos) == "table" and type(pos.point) == "string" and type(pos.rel) == "string"
        and type(pos.x) == "number" and type(pos.y) == "number" then
        bar:SetPoint(pos.point, UIParent, pos.rel, pos.x, pos.y)
    else
        bar:SetPoint("CENTER", UIParent, "CENTER", 0, -200)
    end
    return #keys
end

-- « Appel » and « Pull », and the bar's alpha: dimmed only when the player
-- may not use it (never for combat: the marks work in combat, M13). In a
-- party a member may mark: lit, Appel and Pull alone disabled.
local function refresh()
    if not bar then return end
    local can = active and permission() == "yes"
    buttons.ready:SetEnabled(can)
    buttons.pull:SetEnabled(can)
    bar:SetAlpha((active and barPermission() == "yes") and 1 or Live.DIM)
    texts()
end

--------------------------------------------------------------------------------
-- The protected side, out of combat only.
--------------------------------------------------------------------------------

-- Turned off in a fight, the bar can't hide or stop taking clicks until its
-- end (its secure buttons). A frame of ours, never protected, so shown in
-- combat: placed over the bar in the HIGH strata, it takes the mouse, so
-- no mark or clear goes out while the feature is off (Codex on #228).
local cover = CreateFrame("Frame", nil, UIParent)
cover:SetFrameStrata("HIGH")
cover:EnableMouse(true)
cover:Hide()
cover:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(L("RAID_TOOLS_TITLE"), 1, 0.82, 0)
    GameTooltip:AddLine(L("RAID_TOOLS_OFF_PENDING"), 1, 1, 1, true)
    GameTooltip:Show()
end)
cover:SetScript("OnLeave", hideTooltip)
local function coverBar()
    if not bar or not bar:IsShown() then return end
    local left, bottom = bar:GetLeft(), bar:GetBottom()
    if type(left) ~= "number" or type(bottom) ~= "number" then return end
    cover:ClearAllPoints()
    cover:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
    cover:SetSize(bar:GetWidth(), bar:GetHeight())
    cover:Show()
end
-- The bar shown by its driver while the feature is off (an off waiting for
-- the end of combat): covered. Hidden: the cover goes with it.
function Live.Shown()
    if not active then coverBar() end
end
function Live.Hidden() cover:Hide() end

-- Makes the bar match the feature's state now; in combat, waits for its end.
-- At that end (`regen`) only the lockdown counts: the fight is over, and a
-- protected change needs no more.
local function reconcile(regen)
    if (regen and API.InCombat()) or (not regen and Gate.InCombat()) then
        API.RegisterEvents(waiter, { "PLAYER_REGEN_ENABLED" })
        if not active then coverBar() end
        return
    end
    waiter:UnregisterEvent("PLAYER_REGEN_ENABLED")
    Live.StopMoving()
    local shown = 0
    if active then
        if not bar then build() end
        shown = layout()
        setCursor(cursor)
    end
    local want = active and shown > 0
    if want and not driver then
        RegisterStateDriver(bar, "visibility", Live.VISIBILITY)
        driver = true
    elseif not want and driver then
        UnregisterStateDriver(bar, "visibility")
        driver = false
    end
    if bar and not want then bar:Hide() end
    refresh()
end
waiter:SetScript("OnEvent", function() reconcile(true) end)
dragWatch:SetScript("OnEvent", function()
    if not API.InCombat() then Live.StopMoving() end
end)

--------------------------------------------------------------------------------
-- The events, registered while the feature is on.
--------------------------------------------------------------------------------

local EVENTS = { "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "START_PLAYER_COUNTDOWN",
    "CANCEL_PLAYER_COUNTDOWN", "PLAYER_REGEN_ENABLED" }

local function countdownEnds()
    countdownUntil, countdownToken = nil, nil
    if bar then texts() end
end

-- « Annuler » until `untilTime` (GetTime's clock), unless a cancel or a new
-- start comes first.
local function follow(untilTime)
    if not untilTime then return end
    countdownUntil = untilTime
    local token = {}
    countdownToken = token
    C_Timer.After(untilTime - GetTime() + 0.05, function()
        if countdownToken == token then countdownEnds() end
    end)
    if bar then texts() end
end

-- A countdown already running when the bar turns on (its start came before
-- our events): Blizzard's own TimerTracker (Blizzard_FrameXML Timer.lua,
-- 71542) keeps it in timerList, a player countdown's `type`, `isFree` and
-- `endTime` (GetTime's clock; one already past reads as over, Tools.Running).
-- Read only, each field checked; anything else reads as none.
function Live.RunningCountdown()
    local tracker = rawget(_G, "TimerTracker")
    local kinds = Enum and Enum.StartTimerType
    local kind = type(kinds) == "table" and kinds.PlayerCountdown
    if type(tracker) ~= "table" or kind == nil or type(tracker.timerList) ~= "table" then return nil end
    for _, t in pairs(tracker.timerList) do
        if type(t) == "table" then
            local tType, free, ends = t.type, t.isFree, t.endTime
            if not API.IsSecret(tType) and not API.IsSecret(free) and not API.IsSecret(ends)
                and tType == kind and not free and type(ends) == "number" then
                return ends
            end
        end
    end
    return nil
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, _, remaining)
    if event == "START_PLAYER_COUNTDOWN" then
        follow(Tools.Started(GetTime(), remaining, API.IsSecret))
    elseif event == "CANCEL_PLAYER_COUNTDOWN" then
        countdownEnds()
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- The pack is dead: « Suivante » starts again at the skull.
        cursor = 1
        if bar and not API.InCombat() then setCursor(1) end
        refresh()
    else
        refresh()
    end
end)

local function unregister()
    for _, e in ipairs(EVENTS) do events:UnregisterEvent(e) end
end

ns.Feature({
    key = KEY,
    Enable = function()
        active = true
        cursor = 1
        cover:Hide()
        API.RegisterEvents(events, EVENTS)
        local ok, ends = pcall(Live.RunningCountdown)
        if ok then follow(ends) end
        reconcile()
        refresh()
    end,
    Disable = function()
        active = false
        unregister()
        countdownUntil, countdownToken = nil, nil
        refresh()
        reconcile()
    end,
    -- A setting or the language changed while it runs: the texts at once,
    -- the layout and the order's restart out of combat (in a fight « Suivante »
    -- keeps its mark, and the end of combat restarts it anyway).
    Apply = function()
        if not Gate.InCombat() then cursor = 1 end
        refresh()
        reconcile()
    end,
})

Live._test = {
    bar = function() return bar end,
    buttons = function() return buttons end,
    handle = function() return handle end,
    cursor = function() return cursor end,
    driver = function() return driver end,
    countdownUntil = function() return countdownUntil end,
    cover = function() return cover end,
}
