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
-- 123's compact bar (#231, the owner's addon, MIT): a glass pill, icons in
-- its metal frame and rim light, thin dividers between the sections.
-- Its size and padding are the player's since #233 (Apotheca's settings):
-- the frame and rim scale with the icon, 40 over 123's 36 px.
local PAD, DIVIDER, HANDLE_GAP = 7, 9, 6
local function frameSize(size) return math.floor(size * 40 / 36 + 0.5) end
local MEDIA = "Interface\\AddOns\\ParsePartout\\Media\\"
-- The brand gold, #e8b03a, at 123's share of a glass tint (60%).
Live.GOLD = { 0.91, 0.69, 0.23 }
Live.TINT = 0.6
Live.RIM = 0.7                   -- the rim light's alpha at rest
local HOT = { 1, 0.45, 0.2 }     -- the pull's rim while a countdown runs
local level                      -- the content's frame level, above the glass's top
local dividers = {}

local active = false     -- between Enable and Disable
local driver = false     -- the visibility driver registered
local bar, handle
local layer, header                -- the pings' click layer and its secure header (#236)
Live.NEXT = "ParsePartoutRaidToolsNext"   -- « Suivante », the bar's button (#239)
-- The keys' own hidden buttons (#241, M15), clicked by an override binding:
-- a /tm macro on the unit under the mouse, else the target. Suivante's
-- follows its mark; each mark's is fixed.
Live.NEXT_KEY = "ParsePartoutRaidToolsNextKey"
Live.MARK_KEY = "ParsePartoutRaidToolsMarkKey"
-- The client's slash commands, by their globals (the game's own names).
local function slash(name, fallback)
    local s = rawget(_G, name)
    if type(s) ~= "string" or s == "" then return fallback end
    return s
end
Live.TM = slash("SLASH_TARGET_MARKER1", "/tm")
Live.WM = slash("SLASH_WORLD_MARKER1", "/wm")
local appliedKeys, keysPending     -- Suivante's override keys as set, and a change waiting for combat's end
local buttons = {}
local nextKey, markKeys           -- the keys' hidden buttons (#241), never laid out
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

-- The pings (#234): anyone in the group, unless its leader restricted them
-- (Tools.PingPermission). The client enforces it either way, with its error.
local function pingPermission()
    local ok, restrict = false, nil
    local info = rawget(_G, "C_PartyInfo")
    if info and info.GetRestrictPings then ok, restrict = pcall(info.GetRestrictPings) end
    if not ok then restrict = nil end
    local roles, okR, role = rawget(_G, "UnitGroupRolesAssigned"), false, nil
    if type(roles) == "function" then okR, role = pcall(roles, "player") end
    if not okR then role = nil end
    local leader, assistant = ranks()
    return Tools.PingPermission(restrict, leader, assistant, role, API.IsSecret)
end

-- The bar as a whole: lit when the player may use one of the sections it
-- shows, "unknown" when none is sure, else dimmed.
local function barPermission()
    local best = "no"
    for _, s in ipairs({ { PP.db.raidToolsPings == true, pingPermission },
        { PP.db.raidToolsMarks ~= false, markPermission }, { PP.db.raidToolsPull ~= false, permission } }) do
        if s[1] then
            local p = s[2]()
            if p == "yes" then return "yes" end
            if p == "unknown" then best = "unknown" end
        end
    end
    return best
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
        GameTooltip:AddLine(L(perm == pingPermission and "RAID_TOOLS_PING_DENIED" or "RAID_TOOLS_DENIED"),
            1, 0.3, 0.2, true)
    elseif p == "unknown" then
        GameTooltip:AddLine(L("RAID_TOOLS_UNKNOWN"), 1, 0.3, 0.2, true)
    end
    GameTooltip:Show()
end
local function hideTooltip() GameTooltip:Hide() end

--------------------------------------------------------------------------------
-- The buttons.
--------------------------------------------------------------------------------

-- 123's dress on a button: a dark well, the icon (`inset` px in from the
-- edge: a symbol such as a mark; 0 for a spell icon, cropped as 123's), its
-- metal frame, its gold rim light, and the rim's hover glow.
-- A dressed button at `size` px, out of combat (layout): the icon's inset
-- scales with it (set for 32 px), the frame and rim too.
local function resize(b, size)
    b:SetSize(size, size)
    local k = math.floor(b.inset * size / 32 + 0.5)
    b.icon:ClearAllPoints()
    b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", k, -k)
    b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -k, k)
    local f = frameSize(size)
    b.frame:SetSize(f, f)
    b.rim:SetSize(f, f)
    b.hover:SetSize(f, f)
end

local function dress(b, inset)
    b:SetFrameLevel(level)
    b.inset = inset
    b.well = b:CreateTexture(nil, "BACKGROUND")
    b.well:SetAllPoints()
    b.well:SetColorTexture(0, 0, 0, 0.45)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    if inset == 0 then b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    b.frame = b:CreateTexture(nil, "ARTWORK", nil, 1)
    b.frame:SetTexture(MEDIA .. "Bar_Frame_64")
    b.frame:SetPoint("CENTER")
    b.frame:SetVertexColor(0.8, 0.8, 0.8)
    b.rim = b:CreateTexture(nil, "OVERLAY")
    b.rim:SetTexture(MEDIA .. "Bar_RimLight_64")
    b.rim:SetPoint("CENTER")
    b.rim:SetVertexColor(Live.GOLD[1], Live.GOLD[2], Live.GOLD[3], Live.RIM)
    b.hover = b:CreateTexture(nil, "OVERLAY", nil, 2)
    b.hover:SetTexture(MEDIA .. "Bar_RimLight_64")
    b.hover:SetPoint("CENTER")
    b.hover:SetBlendMode("ADD")
    b.hover:SetVertexColor(1, 0.9, 0.6, 0.9)
    b.hover:Hide()
    resize(b, 32)
end

-- A secure button, a mark's or a ping's: both mouse edges registered,
-- acting on the release. `perm`: the marks' by default.
local function secure(tip, perm, name)
    perm = perm or markPermission
    local b = CreateFrame("Button", name, bar, "SecureActionButtonTemplate")
    dress(b, 3)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("useOnKeyDown", false)
    b:SetScript("OnEnter", function(self)
        self.hover:Show()
        local title, body = tip()
        tooltip(self, title, body, perm)
    end)
    b:SetScript("OnLeave", function(self) self.hover:Hide(); hideTooltip() end)
    return b
end

-- The ground markers (#242): on a mark's right click, unless turned off.
local function groundOn() return PP.db.raidToolsGround ~= false end
-- A ground marker down: IsRaidMarkerActive reads plain (M15); anything
-- else reads as not down.
local function groundDown(m)
    return isTrue(rawget(_G, "IsRaidMarkerActive"), Tools.GROUND[m]) == true
end
local function markTip(m)
    local tip = L("RAID_TOOLS_MARK_TIP")
    if groundOn() then
        tip = tip .. "\n" .. L(groundDown(m) and "RAID_TOOLS_GROUND_REMOVE" or "RAID_TOOLS_GROUND_PLACE")
    end
    return markName(m), tip
end

-- A mark: the game's own secure actions, as Forever's marking addons use
-- them. Left, `raidtarget` toggle on the target (a second click takes the
-- mark off); right, `worldmarker` toggle with its ground marker: the
-- client's own placement (PlaceRaidMarker, its targeting circle), or the
-- marker taken up when it's down (#242).
local function markButton(m)
    local b = secure(function() return markTip(m) end)
    b.icon:SetTexture(ICON .. m)
    b:SetAttribute("*type1", "raidtarget")
    b:SetAttribute("*action1", "toggle")
    b:SetAttribute("*marker1", m)
    -- A gold line under a mark whose ground marker is down.
    b.placed = b:CreateTexture(nil, "OVERLAY")
    b.placed:SetColorTexture(Live.GOLD[1], Live.GOLD[2], Live.GOLD[3], 1)
    b.placed:SetHeight(2)
    b.placed:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMLEFT", 3, -2)
    b.placed:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", -3, -2)
    b.placed:Hide()
    return b
end

-- A key's hidden button (#241): /tm on the unit under the mouse, else the
-- target (M15: it sets, never toggles).
local function keyButton(name)
    local b = CreateFrame("Button", name, bar, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("*type1", "macro")
    b:Hide()
    return b
end
Live.PLAIN = "plain"   -- a key bound with Shift clicks this "button" (Codex on #244)

-- A mark's key (#241): the unit under the mouse, else the target. With the
-- ground markers on, Shift + the key places its ground marker under the
-- mouse, no circle (M15c: Shift-key reaches the key's override when the
-- player bound nothing to it), and marks nothing.
local function markMacro(m)
    if not groundOn() then return Live.TM .. " [@mouseover,exists][] " .. m end
    return Live.WM .. " [mod:shift,@cursor] " .. Tools.GROUND[m] .. "\n"
        .. Live.TM .. " [nomod:shift,@mouseover,exists][nomod:shift] " .. m
end

-- A ping (#234): a macro running /ping with the client's number, since an
-- addon can't ping through code (C_Ping.SendMacroPing has restrictions);
-- the ping wheel's own icon. Its name is the client's (PING_TYPE_*).
local function pingName(p)
    local name = rawget(_G, "PING_TYPE_" .. p.kit:gsub("(%l)(%u)", "%1_%2"):upper())
    if type(name) == "string" and name ~= "" then return name end
    return L("RAID_TOOLS_PING_" .. p.kit:upper())
end

-- The click layer (#236, M14): a full-screen secure button, shown by a ping
-- button's wrapped click when there's no target and the setting is
-- « cliquer un endroit » (a restricted snippet: in combat too). Its left
-- release runs /ping [@cursor] <n>, the ground under the mouse, then hides
-- it; a right click hides it, no ping. It can't ping a unit: the world's
-- mouseover is empty under it (M14). The post-body runs only on the
-- pre-body's message; useOnKeyDown false, the only edge it takes.
local function pingLayer()
    header = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    layer = CreateFrame("Button", "ParsePartoutRaidToolsPingLayer", UIParent, "SecureActionButtonTemplate")
    layer:SetAllPoints(UIParent)
    layer:SetFrameStrata("FULLSCREEN_DIALOG")
    layer:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    layer:SetAttribute("useOnKeyDown", false)
    layer:SetAttribute("*type1", "macro")
    layer.tint = layer:CreateTexture(nil, "BACKGROUND")
    layer.tint:SetAllPoints()
    layer.tint:SetColorTexture(Live.GOLD[1], Live.GOLD[2], Live.GOLD[3], 0.08)
    layer.text = layer:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    layer.text:SetPoint("TOP", 0, -120)
    layer:Hide()
    layer:HookScript("OnShow", function() layer.text:SetText(L("RAID_TOOLS_PING_LAYER")) end)
    SecureHandlerWrapScript(layer, "OnClick", header,
        [[ if button == "RightButton" then self:Hide() return false end return nil, "hide" ]],
        [[ self:Hide() ]])
end

-- A ping's tooltip (#240): which click pings the spot, which the target,
-- and what the target click does without one.
local function pingTip()
    local S = PP.Settings
    local plain, held = L("RAID_TOOLS_CLICK"), L("RAID_TOOLS_CLICK_" .. S.RaidToolsPingModifier())
    local spot, target = plain, held
    if PP.db.raidToolsPingInvert == true then spot, target = held, plain end
    return L("RAID_TOOLS_PING_TIP_SPOT", spot) .. "\n"
        .. L("RAID_TOOLS_PING_TIP_TARGET_" .. S.RaidToolsPingNoTarget(), target)
end

local function pingButton(p)
    local b = secure(function() return pingName(p), pingTip() end, pingPermission)
    b.icon:SetAtlas("Ping_Wheel_Icon_" .. p.kit)
    local slash = rawget(_G, "SLASH_PING1")
    if type(slash) ~= "string" or slash == "" then slash = "/ping" end
    b.slash, b.n = slash, p.n
    b:SetAttribute("*type1", "macro")
    b:SetAttribute("pinglayer", slash .. " [@cursor] " .. p.n)
    SecureHandlerSetFrameRef(b, "layer", layer)
    -- The spot by default, the target with the modifier (#240), or the
    -- other way round. The target click runs the macro: the target, else
    -- the player (« sur vous ») or nothing (« rien »); with no target and
    -- « cliquer un endroit », the layer as for the spot.
    SecureHandlerWrapScript(b, "OnClick", header, [[
        if down or button ~= "LeftButton" then return end
        local mod = self:GetAttribute("pingmod")
        local held = (mod == "SHIFT" and IsShiftKeyDown()) or (mod == "CTRL" and IsControlKeyDown())
            or (mod == "ALT" and IsAltKeyDown())
        if self:GetAttribute("pinginvert") then held = not held end
        if held and (UnitExists("target") or self:GetAttribute("pingmode") ~= "CLICK") then return end
        local layer = self:GetFrameRef("layer")
        layer:SetAttribute("*macrotext1", self:GetAttribute("pinglayer"))
        layer:Show()
        return false
    ]])
    return b
end

-- The pings' macros for the setting, out of combat (layout). Always a unit:
-- a /ping without one pings what the cursor is on, our own bar (Codex on
-- #232, PingManager:SendMacroPing). The target, else the player (« sur
-- vous »), else nothing: « rien », or the layer's own ping (« cliquer »).
local function pingMacros()
    local m = PP.Settings.RaidToolsPingNoTarget()
    local unit = m == "SELF" and "[@target,exists][@player] " or "[@target,exists] "
    for _, p in ipairs(Tools.PINGS) do
        local b = buttons[p.key]
        b:SetAttribute("*macrotext1", b.slash .. " " .. unit .. b.n)
        b:SetAttribute("pingmode", m)
        b:SetAttribute("pingmod", PP.Settings.RaidToolsPingModifier())
        b:SetAttribute("pinginvert", PP.db.raidToolsPingInvert == true)
    end
end

-- The right clicks, out of combat (layout): each mark's ground marker and
-- « Effacer »'s every ground marker, or, turned off, no right click on a
-- mark and « Effacer »'s every mark as before.
local function groundActions()
    local on = groundOn()
    for _, m in ipairs(Tools.MARKS) do
        local b = buttons["mark" .. m]
        b:SetAttribute("*type2", on and "worldmarker" or nil)
        b:SetAttribute("*action2", on and "toggle" or nil)
        b:SetAttribute("*marker2", on and Tools.GROUND[m] or nil)
    end
    buttons.clear:SetAttribute("type2", on and "worldmarker" or "raidtarget")
    buttons.clear:SetAttribute("action2", on and "clear" or "clear-all")
    for m, k in pairs(markKeys or {}) do
        k:SetAttribute("*macrotext1", markMacro(m))
        -- The player's key itself has Shift (Shift-F8): the mark alone, as
        -- bound; Shift can't also mean the ground (Codex on #244).
        k:SetAttribute("*type-" .. Live.PLAIN, "macro")
        k:SetAttribute("*macrotext-" .. Live.PLAIN, Live.TM .. " [@mouseover,exists][] " .. m)
    end
end
-- The gold lines: insecure textures, so in combat too.
local function placed()
    if not bar then return end
    for _, m in ipairs(Tools.MARKS) do
        local b = buttons["mark" .. m]
        b.placed:SetShown(groundOn() and groundDown(m))
    end
end
Live.Placed = placed

-- « Suivante »'s mark: its attribute, its key's macro and its icon
-- together, out of combat.
local function setCursor(i)
    cursor = i
    local m = Tools.ORDER[i]
    buttons.next:SetAttribute("marker", m)
    nextKey:SetAttribute("*macrotext1", Live.TM .. " [@mouseover,exists][] " .. m)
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
-- Its key (#241): the unit under the mouse, else the target, then advances
-- as a click does.
local function nextKeyed(_, mouse, down)
    if down or mouse ~= "LeftButton" or not active or Gate.InCombat() then return end
    if Tools.Advances({ combat = false, on = active, allowed = markPermission(),
        target = isTrue(UnitExists, "mouseover") or isTrue(UnitExists, "target") }) then
        setCursor(Tools.Advance(cursor))
    end
end

-- « Appel » and « Pull »: ordinary buttons, dressed as the marks.
local function plain(onClick, tip, texture, inset)
    local b = CreateFrame("Button", nil, bar)
    dress(b, inset)
    b.icon:SetTexture(texture)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        self.hover:Show()
        tooltip(self, tip())
    end)
    b:SetScript("OnLeave", function(self) self.hover:Hide(); hideTooltip() end)
    return b
end

local function running() return Tools.Running(countdownUntil, GetTime()) end

local function call(name, ...)
    local fn = C_PartyInfo and C_PartyInfo[name]
    if type(fn) ~= "function" then return end
    local ok, err = pcall(fn, ...)
    if not ok then API.Fail("raid tools", err) end
end

-- While a countdown runs: the seconds left on the stopwatch, its rim pulsing.
local function tick(b)
    local left = (countdownUntil or 0) - GetTime()
    b.count:SetText(math.max(0, math.ceil(left)))
    b.rim:SetAlpha(0.35 + 0.65 * math.abs(math.sin(GetTime() * math.pi)))
end

-- « Pull »'s face: its seconds at rest; the seconds left and a hot, pulsing
-- rim while a countdown runs (a click then cancels it).
local function texts()
    local b = buttons.pull
    if running() then
        b.rim:SetVertexColor(HOT[1], HOT[2], HOT[3])
        b:SetScript("OnUpdate", tick)
        tick(b)
    else
        b:SetScript("OnUpdate", nil)
        b.count:SetText(pullSeconds())
        b.rim:SetVertexColor(Live.GOLD[1], Live.GOLD[2], Live.GOLD[3])
        b.rim:SetAlpha(Live.RIM)
    end
end

-- The glass plate: LibGlass's Pearl (PP.Glass), tinted with the brand gold;
-- the frame for the content above it. A missing or failing LibGlass leaves a
-- plain dark plate.
local function plate()
    local ok, g = pcall(PP.Glass.Apply, bar, "small")
    if ok and type(g) == "table" and g.top then
        local c = Live.GOLD
        pcall(PP.Glass.SetSurfaceTint, g, c[1] * Live.TINT, c[2] * Live.TINT, c[3] * Live.TINT)
        bar.glass = g
        return g.top
    end
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints()
    bar.bg:SetColorTexture(0.08, 0.06, 0.03, 0.72)
    return bar
end

-- « Appel » and « Pull », from their button or their key (#239).
local function readyClick()
    if active and permission() == "yes" then call("DoReadyCheck") end
end
local function pullClick()
    if not active or permission() ~= "yes" then return end
    call("DoCountdown", running() and 0 or pullSeconds())
end
-- « Buffs » (#205): the report's own entry point, which refuses at once
-- when the report isn't active (a relayout held by a fight included).
local function reportOn()
    local r = ns.ReportLive
    return r ~= nil and r.Active() == true
end
local function buffsClick()
    if active and ns.ReportLive then ns.ReportLive.Post("manual") end
end

local function build()
    bar = CreateFrame("Frame", "ParsePartoutRaidTools", UIParent)
    bar:SetSize(PAD * 2 + 28, PAD * 2 + 32)
    bar:SetFrameStrata("MEDIUM")
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    local top = plate()
    level = top:GetFrameLevel() + 1
    for i = 1, 3 do
        local d = top:CreateTexture(nil, "ARTWORK")
        d:SetTexture(MEDIA .. "Bar_Divider_8x64")
        d:SetVertexColor(1, 1, 1, 0.18)
        d:Hide()
        dividers[i] = d
    end
    bar:Hide()
    -- The driver shows and hides the bar in combat too: an off waiting for
    -- the end of combat keeps the cover on it, never over nothing.
    bar:SetScript("OnShow", function() Live.Shown() end)
    bar:SetScript("OnHide", function() Live.Hidden() end)

    -- The handle: the emblem, dragged out of combat unless locked.
    handle = CreateFrame("Frame", nil, bar)
    handle:SetFrameLevel(level)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle.icon = handle:CreateTexture(nil, "ARTWORK")
    handle.icon:SetAllPoints()
    -- The crest, the emblem with transparency: Logo.tga is an opaque square,
    -- a tile on the glass (the owner's screenshot, #231).
    handle.icon:SetTexture(MEDIA .. "BankCrest")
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

    pingLayer()
    for _, m in ipairs(Tools.MARKS) do buttons["mark" .. m] = markButton(m) end

    -- « Effacer »: left, the target's mark; Shift-left, every mark; right,
    -- every ground marker (groundActions).
    buttons.clear = secure(function()
        return L("RAID_TOOLS_CLEAR"), L("RAID_TOOLS_CLEAR_TIP") .. "\n"
            .. L(groundOn() and "RAID_TOOLS_CLEAR_RIGHT_GROUND" or "RAID_TOOLS_CLEAR_RIGHT_MARKS")
    end)
    buttons.clear.icon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
    buttons.clear:SetAttribute("type1", "raidtarget")
    buttons.clear:SetAttribute("action1", "clear")
    buttons.clear:SetAttribute("shift-type1", "raidtarget")
    buttons.clear:SetAttribute("shift-action1", "clear-all")

    -- Named: its own key clicks it by name (#239, keySync).
    buttons.next = secure(function()
        return L("RAID_TOOLS_NEXT"), L("RAID_TOOLS_NEXT_TIP", markName(Tools.ORDER[cursor]))
    end, nil, Live.NEXT)
    -- "*": a Shift, Ctrl or Alt left click marks too, so no advance ever
    -- goes without its mark (a bare type1 matches no modified click).
    buttons.next:SetAttribute("*type1", "raidtarget")
    buttons.next:SetAttribute("*action1", "set")
    buttons.next.arrow = buttons.next:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    buttons.next.arrow:SetPoint("BOTTOMRIGHT", -2, 2)
    buttons.next.arrow:SetText(">")
    buttons.next:SetScript("PostClick", nextClicked)
    -- The keys' hidden buttons (#241), out of the layout's buttons table.
    nextKey = keyButton(Live.NEXT_KEY)
    nextKey:SetScript("PostClick", nextKeyed)
    markKeys = {}
    for _, m in ipairs(Tools.MARKS) do markKeys[m] = keyButton(Live.MARK_KEY .. m) end
    setCursor(1)

    for _, p in ipairs(Tools.PINGS) do buttons[p.key] = pingButton(p) end
    -- The layer goes with the bar (Codex on #232): its driver hides it in a
    -- fight too (the group gone), so the hide is wrapped, in secure code.
    SecureHandlerSetFrameRef(bar, "layer", layer)
    SecureHandlerWrapScript(bar, "OnHide", header, [[ self:GetFrameRef("layer"):Hide() ]])

    buttons.ready = plain(function() readyClick() end, function() return L("RAID_TOOLS_READY"), L("RAID_TOOLS_READY_TIP") end,
        "Interface\\RaidFrame\\ReadyCheck-Ready", 4)
    buttons.buffs = plain(function() buffsClick() end, function() return L("RAID_TOOLS_BUFFS"), L("RAID_TOOLS_BUFFS_TIP") end,
        "Interface\\Icons\\Spell_Holy_WordFortitude", 0)
    buttons.pull = plain(function() pullClick() end, function()
        if running() then return L("RAID_TOOLS_CANCEL"), L("RAID_TOOLS_CANCEL_TIP") end
        return L("RAID_TOOLS_PULL", pullSeconds()), L("RAID_TOOLS_PULL_TIP", pullSeconds())
    end, "Interface\\Icons\\INV_Misc_PocketWatch_01", 0)
    buttons.pull.count = buttons.pull:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    buttons.pull.count:SetPoint("BOTTOMRIGHT", -2, 2)

    -- The game's key, as action bars show it (#238): only on a button the
    -- game has a binding for.
    for key, b in pairs(buttons) do
        if Tools.Binding(key) then
            b.hotkey = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
            b.hotkey:SetJustifyH("RIGHT")
            b.hotkey:SetPoint("TOPRIGHT", b, "TOPRIGHT", -2, -3)
            b.hotkey:Hide()
        end
    end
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

-- The section a button belongs to: a divider stands between two.
local function section(key)
    if key:find("^mark") then return "marks" end
    if key == "clear" or key == "next" then return "order" end
    if key:find("^ping") then return "pings" end
    return "pull"
end

-- Each button's game key (#238), ActionBarActionButtonMixin:UpdateHotkeys'
-- way: GetBindingKey, then GetBindingText(key, 1), the short form. Hidden
-- with the setting off, or no key. Font strings only: in combat too.
local function bindingText(action)
    local ok, key = pcall(GetBindingKey, action)
    if not ok or type(key) ~= "string" or key == "" then return nil end
    local okT, text = pcall(GetBindingText, key, 1)
    if not okT or type(text) ~= "string" or text == "" then return nil end
    return text
end
local function hotkeys()
    if not bar then return end
    local on = PP.db.raidToolsKeybinds ~= false
    for key, b in pairs(buttons) do
        if b.hotkey then
            local own, game = Tools.Binding(key)
            local text = on and (bindingText(own) or (game and bindingText(game)))
            b.hotkey:SetText(text or "")
            b.hotkey:SetShown(text ~= nil and text ~= false)
        end
    end
end

-- Suivante's key (#239): a secure raidtarget action, so its key is an
-- override binding that clicks the button by name (GlassPearls' fishing
-- key), the player's own key(s) for PARSEPARTOUT_RAID_NEXT, set while the
-- bar is on with its marks, cleared otherwise. Out of combat only: a change
-- in a fight waits for its end. The signature first: our own calls raise
-- UPDATE_BINDINGS, which finds it done.
-- Each mark's own key (#241) the same way, to its hidden button.
local function keySync()
    if not bar then return end
    local want, sig = {}, {}
    -- `shifted`: a key with Shift in it clicks the PLAIN button, so the mark's
    -- Shift never turns the player's own chord into a ground marker.
    local function add(action, target, shifted)
        local ok, k1, k2 = pcall(GetBindingKey, action)
        if not ok then return end
        for _, k in ipairs({ k1, k2 }) do
            if type(k) == "string" and k ~= "" then
                local click = (shifted and k:find("SHIFT-", 1, true)) and Live.PLAIN or "LeftButton"
                want[#want + 1] = { k, target, click }
                sig[#sig + 1] = k .. "=" .. target .. "/" .. click
            end
        end
    end
    if active and PP.db.raidToolsMarks ~= false then
        add("PARSEPARTOUT_RAID_NEXT", Live.NEXT_KEY)
        for _, m in ipairs(Tools.MARKS) do add("PARSEPARTOUT_RAID_MARK" .. m, Live.MARK_KEY .. m, true) end
    end
    local s = table.concat(sig, " ")
    if s == appliedKeys then keysPending = false return end
    if API.InCombat() then keysPending = true return end
    keysPending = false
    appliedKeys = s
    ClearOverrideBindings(bar)
    for _, w in ipairs(want) do SetOverrideBindingClick(bar, true, w[1], w[2], w[3] or "LeftButton") end
end

-- A key's body (Bindings.xml through PP.RaidKey). Appel and Pull run their
-- button's click (DoReadyCheck and DoCountdown aren't protected); Suivante's
-- comes here only when no override took the key.
local function say(key) API.Print(L(key)) end
function Live.Key(which)
    if which == "next" or which:match("^mark%d$") then
        say((active and API.InCombat()) and "RAID_TOOLS_KEY_WAIT" or "RAID_TOOLS_KEY_OFF")
        return
    end
    if not active or not bar or PP.db.raidToolsPull == false then return say("RAID_TOOLS_KEY_OFF") end
    if permission() ~= "yes" then return say("RAID_TOOLS_DENIED") end
    if which == "ready" then readyClick() elseif which == "pull" then pullClick() end
end
PP.RaidToolsKey = Live.Key

-- Off, but something secure still answers until the fight ends (Codex on
-- #232): the bar shown (covered), Suivante's key set, or a ping's layer open.
-- No combat lockdown lets any of them go sooner.
function Live.PendingOff()
    if active then return false end
    return (bar ~= nil and bar:IsShown()) or (appliedKeys ~= nil and appliedKeys ~= "")
        or (layer ~= nil and layer:IsShown())
end
PP.RaidToolsPending = function() return Live.PendingOff() end

-- The layout settings as saved, each its default when it isn't a choice.
function Live.Settings()
    local S = PP.Settings
    return {
        vertical = PP.db.raidToolsOrientation == "VERTICAL",
        rows = S.RaidToolsValue("raidToolsRows"),
        size = S.RaidToolsValue("raidToolsIconSize"),
        gap = S.RaidToolsValue("raidToolsIconPadding"),
    }
end

-- The room along the bar's length: the screen's (UIParent's) height or
-- width, none to limit it when unreadable.
local function room(vertical)
    local ok, v = pcall(vertical and UIParent.GetHeight or UIParent.GetWidth, UIParent)
    if ok and type(v) == "number" and v > 0 then return v end
    return math.huge
end

-- Out of combat only: the buttons the switches show, on Tools.Grid (the
-- player's orientation, rows, size and padding, #233), more lines when the
-- bar would leave the screen (Tools.Fit), the handle on the left or on top,
-- the bar's size and its saved place. Returns how many buttons show.
local function layout()
    local keys = Tools.Layout(PP.db.raidToolsMarks ~= false, PP.db.raidToolsPull ~= false,
        PP.db.raidToolsPings == true, reportOn())
    for _, b in pairs(buttons) do b:Hide() end
    for _, d in ipairs(dividers) do d:Hide() end
    pingMacros()
    groundActions()
    placed()
    local s = Live.Settings()
    local hs = math.floor(s.size * 0.875 + 0.5)    -- the handle: 28 px beside 32 px icons
    local cells, divs, w, h = Tools.Fit(keys, s.rows, s.vertical, s.size, s.gap, DIVIDER, section,
        room(s.vertical), PAD * 2 + hs + HANDLE_GAP)
    handle:SetSize(hs, hs)
    handle:ClearAllPoints()
    local ox, oy
    if s.vertical then
        local width = PAD * 2 + math.max(w, hs)
        bar:SetSize(width, PAD + hs + HANDLE_GAP + h + PAD)
        handle:SetPoint("TOP", bar, "TOP", 0, -PAD)
        ox, oy = (width - w) / 2, PAD + hs + HANDLE_GAP
    else
        local height = PAD * 2 + math.max(h, hs)
        bar:SetSize(PAD + hs + HANDLE_GAP + w + PAD, height)
        handle:SetPoint("LEFT", bar, "LEFT", PAD, 0)
        ox, oy = PAD + hs + HANDLE_GAP, (height - h) / 2
    end
    for _, c in ipairs(cells) do
        local b = buttons[c.key]
        resize(b, s.size)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", bar, "TOPLEFT", ox + c.x, -(oy + c.y))
        b:Show()
    end
    hotkeys()
    keySync()
    for i, p in ipairs(divs) do
        local d = dividers[i]
        d:ClearAllPoints()
        if s.vertical then
            -- Sideways: the line's texture turned a quarter.
            d:SetSize(s.size, DIVIDER)
            d:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
        else
            d:SetSize(DIVIDER, s.size)
            d:SetTexCoord(0, 1, 0, 1)
        end
        d:SetPoint("TOPLEFT", bar, "TOPLEFT", ox + p.x, -(oy + p.y))
        d:Show()
    end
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
    for _, key in ipairs({ "ready", "buffs", "pull" }) do
        buttons[key]:SetEnabled(can)
        buttons[key].icon:SetDesaturated(not can)
    end
    -- The pings surely refused by the leader's restriction: grey (a texture,
    -- so in combat too). Unknown stays bright: the client decides.
    local pings = active and pingPermission() ~= "no"
    for _, p in ipairs(Tools.PINGS) do buttons[p.key].icon:SetDesaturated(not pings) end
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
local pendingTold                  -- the player told their off waits for the fight's end
local function reconcile(regen)
    if (regen and API.InCombat()) or (not regen and Gate.InCombat()) then
        API.RegisterEvents(waiter, { "PLAYER_REGEN_ENABLED" })
        if not active then
            coverBar()
            -- Turned off by the player while something still answers: said once.
            -- Either switch, the bar's or the module's (Codex on #232).
            local byPlayer = PP.db.raidTools == false or PP.db.raidHelpers == false
            if not pendingTold and byPlayer and Live.PendingOff() then
                pendingTold = true
                API.Print(L("RAID_TOOLS_OFF_FIGHT"))
            end
        end
        return
    end
    waiter:UnregisterEvent("PLAYER_REGEN_ENABLED")
    local wasPending = Live.PendingOff()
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
    -- A layer left open by a ping whose bar or section went away.
    if layer and (not want or PP.db.raidToolsPings ~= true) then layer:Hide() end
    keySync()                  -- Suivante's key goes with the bar
    refresh()
    pendingTold = nil
    if wasPending and not Live.PendingOff() then PP.Options.Refresh() end
end
waiter:SetScript("OnEvent", function() reconcile(true) end)

-- The report turned on or off (#205, its Enable and Disable): « Buffs »
-- appears or goes, out of combat (reconcile waits for the fight's end).
function Live.ReportChanged()
    if active then reconcile() end
end
dragWatch:SetScript("OnEvent", function()
    if not API.InCombat() then Live.StopMoving() end
end)

--------------------------------------------------------------------------------
-- The events, registered while the feature is on.
--------------------------------------------------------------------------------

local EVENTS = { "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "START_PLAYER_COUNTDOWN",
    "CANCEL_PLAYER_COUNTDOWN", "PLAYER_REGEN_ENABLED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
    "UPDATE_BINDINGS", "RAID_TARGET_UPDATE", "PLAYER_ROLES_ASSIGNED" }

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
    elseif event == "UPDATE_BINDINGS" then
        hotkeys()
        keySync()
    elseif event == "RAID_TARGET_UPDATE" then
        placed()       -- it fires for ground markers too (M15)
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        reconcile()    -- the screen's room changed: Tools.Fit again
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- The pack is dead: « Suivante » starts again at the skull.
        cursor = 1
        if bar and not API.InCombat() then setCursor(1) end
        if keysPending then keySync() end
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
    nextKey = function() return nextKey end,
    markKeys = function() return markKeys end,
    buttons = function() return buttons end,
    handle = function() return handle end,
    cursor = function() return cursor end,
    driver = function() return driver end,
    countdownUntil = function() return countdownUntil end,
    cover = function() return cover end,
    reconcile = function() reconcile() end,
    dividers = function() return dividers end,
    layer = function() return layer end,
}
