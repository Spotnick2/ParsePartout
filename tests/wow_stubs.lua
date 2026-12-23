-- wow_stubs.lua: Parse Partout's WoW: Forever mock for Lua 5.1 unit tests.
-- dofile("tests/wow_stubs.lua") FIRST in every test; drive it via the WoW table.
--
-- The mechanics are WowTestKit's core (tests/kit.lua loads the commit and the
-- build tests/kit.pin names): strict globals, secrets, events checked against
-- the build, widgets that record every method called, print with the
-- stray-"|" check, timers, hooksecurefunc, fire / fireAllRegistered / tick,
-- check / eq / done. Its README is the reference. This file adds the client
-- APIs the addon touches and the widget methods the core doesn't have.

dofile("tests/kit.lua")
local Methods = WoW.Methods

--------------------------------------------------------------------------------
-- Widgets: the methods the core doesn't have
--------------------------------------------------------------------------------

-- A button's state textures: Set*Texture(file) makes one, Get*Texture reads it.
for _, state in ipairs({ "Normal", "Pushed", "Highlight", "Checked", "Disabled" }) do
    local key = "_" .. state:lower() .. "Texture"
    Methods["Set" .. state .. "Texture"] = function(b, file)
        b[key] = b[key] or WoW.newWidget("Texture", b)
        b[key]._file = file
    end
    Methods["Get" .. state .. "Texture"] = function(b) return b[key] end
end
function Methods.SetTextureSliceMargins(t, l, tp, r, b) t._slice = { l, tp, r, b } end
-- Dragging: StartMoving / StopMovingOrSizing are only recorded.
function Methods.SetMovable(w, on) w._movable = on == true end
function Methods.IsMovable(w) return w._movable == true end
-- A texture's coordinates and tint (the class icon, the section headers).
function Methods.SetTexCoord(w, ...) w._texCoord = { ... } end
function Methods.SetVertexColor(w, r, g, b) w._vertex = { r, g, b } end
-- A FontString's text width: 7 px a visible character (colour codes take none).
function Methods.GetUnboundedStringWidth(w)
    local plain = (w._text or ""):gsub("|T.-|t", "  "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return #plain * 7
end
-- A button lit while its drawer is open.
function Methods.LockHighlight(w) w._locked = true end
function Methods.UnlockHighlight(w) w._locked = false end

-- Blizzard's mixins, which the dump's widget walk can't see (test_methods
-- allows each pair, citing the file):
-- A WowScrollBoxList's data: the list it was given (ScrollBoxListMixin:SetDataProvider),
-- and whether its scroll was kept (true: ScrollBoxConstants.RetainScrollPosition).
function Methods.SetDataProvider(w, dp, retain) w._dataProvider = dp; w._retained = retain end
-- Its two choices (Blizzard_SharedXML/Shared/Scroll/ScrollBox.lua:16).
ScrollBoxConstants = { RetainScrollPosition = true, DiscardScrollPosition = false }
-- ScrollBoxListMixin:ScrollToNearest: the indexes asked for, in order.
function Methods.ScrollToNearest(w, i) w._nearest = w._nearest or {}; w._nearest[#w._nearest + 1] = i end
-- A WowStyle1DropdownTemplate's menu (DropdownButtonMixin:SetupMenu): the
-- generator, run by a test with a fake root; GenerateMenu re-reads the selection.
function Methods.SetupMenu(w, fn) w._menu = fn end
-- A description put on an open menu replaces it under the player's click
-- (DropdownButton.lua, RegisterMenu): counted in _replaced.
function Methods.GenerateMenu(w)
    w._generated = (w._generated or 0) + 1
    if w._open then w._replaced = (w._replaced or 0) + 1 end
end
-- Its life: opening regenerates it, and only while enabled; closing fires
-- OnMenuClose (DropdownButton.lua:88 and :108-141).
function Methods.IsMenuOpen(w) return w._open == true end
function Methods.OpenMenu(w)
    if w._open or not w:IsEnabled() then return end
    w:GenerateMenu()
    w._items = {}
    w._menu(w, { CreateRadio = function(_, text, isSelected, pick)
        w._items[#w._items + 1] = { text = text, selected = isSelected, pick = pick }
    end })
    w._open = true
end
function Methods.CloseMenu(w)
    if not w._open then return end
    w._open = false
    if w._onMenuClose then w._onMenuClose() end
end
-- A choice in the open menu: no answer closes it; a truthy one that isn't
-- MenuResponse.Close or CloseAll leaves it open (Menu.lua:2339-2363).
function WoW.pickMenu(w, i)
    local answer = w._items[i].pick()
    if answer == nil or answer == 3 or answer == 4 then w:CloseMenu() end
end
-- Its text when nothing is selected (DropdownSelectionTextMixin:SetDefaultText,
-- Blizzard_Menu/MenuTemplates.lua:791, in WowStyle1DropdownMixin).
function Methods.SetDefaultText(w, text) w._defaultText = text end
-- A WowStyle1FilterDropdownTemplate's reset button (WowDropdownFilterBehaviorMixin,
-- Blizzard_Menu/MenuTemplates.lua:929-957): the reset callback, the "all
-- defaults" test, and the button shown unless that test says so.
function Methods.SetDefaultCallback(w, fn) w._default = fn end
function Methods.SetIsDefaultCallback(w, fn) w._isDefault = fn end
function Methods.ValidateResetState(w)
    if w._isDefault then w._resetShown = not w._isDefault() end
end
-- PortraitFrameMixin:SetPortraitToAsset and TitledPanelMixin:SetTitle
-- (Blizzard_SharedXML/PortraitFrame.lua:47 and :11).
function Methods.SetPortraitToAsset(w, tex) w._portrait = tex end
function Methods.SetTitle(w, text) w._title = text end

--------------------------------------------------------------------------------
-- Templates: what each makes that the addon reaches (the field each is proved
-- by, as API.SafeFrame checks), unless the test says the template is missing
-- (WoW.missingTemplates[name]: CreateFrame then returns a bare frame, as the
-- client does). Sources: wow-ui-source forever (CheckButtonTemplates.xml:50,
-- RightSideTab.xml's parentKey="Icon", SharedUIPanelTemplates.xml:658).
--------------------------------------------------------------------------------

WoW.missingTemplates = {}
local function templateFontString(w, font)
    local fs = WoW.newWidget("FontString", w)
    fs._fontTemplate = font
    return fs
end
local function unlessMissing(build)
    return function(w, t) if not WoW.missingTemplates[t] then build(w, t) end end
end
WoW.templates.UICheckButtonTemplate = unlessMissing(function(w) w.text = templateFontString(w, "GameFontNormalSmall") end)
-- CheckButtonTemplates.xml:1-12: its label, parentKey="text", a child of the button.
WoW.templates.UIRadioButtonTemplate = unlessMissing(function(w) w.text = templateFontString(w, "GameFontNormalSmall") end)
-- WowStyle1DropdownTemplate (Blizzard_Menu/Mainline/MenuTemplates.xml:3): its
-- text, cut when _truncated says so; its callbacks (CallbackRegistryMixin).
WoW.templates.WowStyle1DropdownTemplate = unlessMissing(function(w)
    w.Text = templateFontString(w, "GameFontHighlight")
    rawset(w, "RegisterCallback", function(self, event, fn)
        assert(event == "OnMenuClose", "an event of the dropdown's")
        self._onMenuClose = fn
    end)
end)
-- A button's text, as wide as its font string would be (6 px a byte).
function Methods.GetTextWidth(w) return 6 * #(w:GetText() or "") end
function Methods.IsTruncated(fs) return fs._truncated == true end
-- A button's hit area past its edges, and its hover kept while disabled.
function Methods.SetHitRectInsets(w, ...) w._insets = { ... } end
function Methods.SetMotionScriptsWhileDisabled(w, on) w._hoverDisabled = on == true end
-- UIPanelScrollFrameTemplate's bar (SecureScrollTemplates.xml:36).
WoW.templates.UIPanelScrollFrameTemplate = unlessMissing(function(w) w.ScrollBar = CreateFrame("Slider", nil, w) end)
-- MinimalSliderWithSteppersTemplate (Blizzard_SharedXML/Shared/Slider/
-- MinimalSlider.lua and .xml): its slider between two arrows. Init's fourth
-- argument is the number of steps; any change of value tells the callback, a
-- SetValue too; an arrow moves one step, never past an end.
MinimalSliderWithSteppersMixin = { Event = { OnValueChanged = "OnValueChanged" } }
WoW.templates.MinimalSliderWithSteppersTemplate = unlessMissing(function(w)
    w.Slider, w.Back, w.Forward = CreateFrame("Slider", nil, w), CreateFrame("Button", nil, w), CreateFrame("Button", nil, w)
    local step, enabled, changed = nil, true, nil
    local function set(_, v)
        local lo, hi = w.Slider:GetMinMaxValues()
        w.Slider:SetValue(math.max(lo, math.min(hi, v)))
    end
    rawset(w, "Init", function(_, v, lo, hi, steps)
        step = (hi - lo) / steps
        w.Slider:SetMinMaxValues(lo, hi)
        set(w, v)
        w.Slider:SetScript("OnValueChanged", function(_, now) if changed then changed(w, now) end end)
    end)
    rawset(w, "SetValue", set)
    rawset(w, "SetEnabled", function(_, on)
        enabled = on
        for _, x in ipairs({ w.Slider, w.Back, w.Forward }) do x:SetEnabled(on) end
    end)
    rawset(w, "IsEnabled", function() return enabled end)
    rawset(w, "RegisterCallback", function(_, event, fn)
        assert(event == "OnValueChanged", "an event of the slider's")
        changed = fn
    end)
    w.Back:SetScript("OnClick", function() set(w, w.Slider:GetValue() - step) end)
    w.Forward:SetScript("OnClick", function() set(w, w.Slider:GetValue() + step) end)
end)
WoW.templates.UIPanelButtonTemplate = unlessMissing(function(w) w.Text = templateFontString(w, "GameFontNormal") end)
WoW.templates.RightSideTabTemplate = unlessMissing(function(w) w.Icon = WoW.newWidget("Texture", w) end)
WoW.templates.PortraitFrameTemplate = unlessMissing(function(w)
    w.PortraitContainer = CreateFrame("Frame", nil, w)
    w.PortraitContainer.portrait = WoW.newWidget("Texture", w.PortraitContainer)
    w.CloseButton = CreateFrame("Button", nil, w)
end)
-- MaximizeMinimizeButtonFrameMixin (Blizzard_SharedXML/Mainline/
-- SharedUIPanelTemplates.lua:674-749): its two buttons, its callbacks, and
-- which button shows (the maximize one while restored).
WoW.templates.MaximizeMinimizeButtonFrameTemplate = unlessMissing(function(w)
    w.MaximizeButton = CreateFrame("Button", nil, w)
    w.MinimizeButton = CreateFrame("Button", nil, w)
    function w:SetOnMaximizedCallback(fn) self.maximizedCallback = fn end
    function w:SetOnMinimizedCallback(fn) self.minimizedCallback = fn end
    function w:IsMinimized() return self.isMinimized end
    function w:Maximize(_, skip)
        if self.maximizedCallback and not skip then self.maximizedCallback(self) end
        self.isMinimized = false
        self.MaximizeButton:Hide(); self.MinimizeButton:Show()
    end
    function w:Minimize(_, skip)
        if self.minimizedCallback and not skip then self.minimizedCallback(self) end
        self.isMinimized = true
        self.MaximizeButton:Show(); self.MinimizeButton:Hide()
    end
end)

-- GameTooltip (FrameXML; the kit leaves it to each repo, as GuildSpy's stub
-- does): it keeps its lines (_lines, SetText being line 1) and its owner.
-- WoW.newGameTooltip() makes it again after a WoW.reset({ releaseNames = true }).
function WoW.newGameTooltip()
    GameTooltip = CreateFrame("Frame", "GameTooltip", UIParent)
    GameTooltip._lines = {}
    function GameTooltip:SetOwner(owner) self._owner, self._lines = owner, {} end
    -- SetText(text [, r, g, b, alpha, wrap]): the client raises on an alpha
    -- that isn't a number (a wrap flag passed 5th, Bugsy 2026-12-05).
    function GameTooltip:SetText(text, r, g, b, a)
        if a ~= nil and type(a) ~= "number" then
            error("bad argument #5 to 'SetText' (Usage: self:SetText(text [, color, alpha, wrap]))", 2)
        end
        self._lines = { text }
    end
    function GameTooltip:AddLine(text) table.insert(self._lines, text) end
    -- A two-column line: its left and right texts, a tab between.
    function GameTooltip:AddDoubleLine(l, r) table.insert(self._lines, tostring(l) .. "\t" .. tostring(r)) end
    function GameTooltip:Show() self._shown = true end
    function GameTooltip:Hide() self._shown, self._owner = false, nil end
    -- No script fires here: which calls fire OnTooltipCleared is what the probe's
    -- armurerie procedure measures in game (#36).
    function GameTooltip:GetOwner() return self._owner end
    function GameTooltip:ClearLines() self._lines = {} end
end
WoW.newGameTooltip()

-- The retail list widgets Forever ships (Blizzard_SharedXML/Shared/Scroll):
-- the view keeps its row initializer, so a test can draw a row with it.
function CreateScrollBoxListLinearView()
    local view = {}
    function view:SetElementExtent(h) self.extent = h end
    function view:SetElementInitializer(frameType, fn) self.rowType, self.initializer = frameType, fn end
    return view
end
ScrollUtil = { InitScrollBoxListWithScrollBar = function(box, bar, view) box._view, box._bar = view, bar end }
function CreateDataProvider(list)
    local dp = { list = list or {} }
    function dp:GetSize() return #self.list end
    return dp
end
-- Draws every element of a list with its initializer, as the client would
-- when it scrolls into view; returns how many.
function WoW.drawList(box, parent)
    local view, dp = box._view, box._dataProvider
    if not (view and dp) then return 0 end
    local rows = {}
    for i, el in ipairs(dp.list) do
        rows[i] = CreateFrame("Button", nil, parent or box)
        view.initializer(rows[i], el)
    end
    return #dp.list, rows
end

--------------------------------------------------------------------------------
-- Globals
--------------------------------------------------------------------------------

SlashCmdList = {}
UISpecialFrames = {}
Enum = { UITextureSliceMode = { Stretched = 0, Tiled = 1 },
         -- Blizzard_APIDocumentationGenerated/RestrictedActionsConstantsDocumentation.lua
         AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 },
         AddOnRestrictionState = { Inactive = 0, Activating = 1, Active = 2 } }
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a } end
function GetBuildInfo() return "1.60.1", "70790", "Nov 4 2026", 16001 end
-- The client's locale: French by default, the addon's main language.
WoW.locale = "frFR"
function GetLocale() return WoW.locale end

-- The TOC: its Version (WoW.addonVersion), any other field (WoW.addonMeta,
-- e.g. the deploy script's X-Dev), and the addons loaded (WoW.loadedAddOns).
WoW.addonVersion = "dev"
C_AddOns = {
    GetAddOnMetadata = function(name, field)
        if field == "Version" then return WoW.addonVersion end
        return WoW.addonMeta[field]
    end,
    IsAddOnLoaded = function(name) return WoW.loadedAddOns[name] == true end,
}
function GetMaxLevelForPlayerExpansion() return 60 end
-- Shift held (the minimap's Shift-click): WoW.shift.
WoW.shift = false
function IsShiftKeyDown() return WoW.shift == true end

WoW.categories = {}
Settings = {
    RegisterCanvasLayoutCategory = function(frame, name)
        local c = { frame = frame, name = name, id = #WoW.categories + 1 }
        function c:GetID() return self.id end
        table.insert(WoW.categories, c)
        return c
    end,
    RegisterAddOnCategory = function(c) c.registered = true end,
    RegisterCanvasLayoutSubcategory = function(parent, frame, name)
        local c = Settings.RegisterCanvasLayoutCategory(frame, name)
        c.parent = parent
        return c
    end,
    OpenToCategory = function(id) WoW.openedCategory = id end,
}

--------------------------------------------------------------------------------
-- The player and the guild
--
-- WoW.guild = { name, realm, myRank (0-based), ranks = { "Maître", ... },
--   members = { { name, rank, level, class, note, onote, online, guid }, ... },
--   canInvite, isOfficer, isLeader, canEditPublic, canEditOfficer, canViewOfficer,
--   info (the guild info text) } or nil (not in a guild).
--
-- MEASURED (GuildSpy, 1.60.1.70338): GetGuildRosterInfo returns 17 values in
-- Retail's order, the GUID last, the name "First Surname" with no realm, the
-- rank index 0-based; the officer note "" for a character that can't view it.
-- GetGuildInfo's 4th return is the GUILD's realm. UnitName("player") gives the
-- surname in its second return (AltStable #56).
--------------------------------------------------------------------------------

-- ChatThrottleLib v32 (vendored, Libs\ChatThrottleLib): the harness doesn't
-- load the real one. This double sends through C_ChatInfo at once and calls
-- back as v32 does, callbackFn(callbackArg, didSend, sendResult); with
-- WoW.ctlHold it keeps them until WoW.ctlDeliver(n), and with
-- WoW.ctlNoCallback the callback never comes. A held message sits where v32
-- keeps it, Prio[prio].ByName[queue], as v32's message (.f and its fields),
-- so Comm's guard wraps it as on the client (#5, F6), and delivering calls
-- its .f; WoW.ctlHeld lists them in order.
local function ctlSend(m)
    local result = C_ChatInfo.SendAddonMessage(m.prefix, m.text, m.chattype, m.target)
    if m.callback and not WoW.ctlNoCallback then m.callback(m.arg, result == 0, result) end
end
function WoW.newCTL()
    local function prio() return { ByName = {}, Ring = {}, Blocked = {} } end
    local ctl = {
        version = 32,
        Prio = { ALERT = prio(), NORMAL = prio(), BULK = prio() },
        Enqueue = function() end,   -- v32's own, which Comm looks for: the double queues itself
    }
    ctl.SendAddonMessage = function(self, p, prefix, text, chattype, target, queueName, callback, arg)
        assert(#text <= 255, "ChatThrottleLib: message too long")
        local m = { prio = p, prefix = prefix, text = text, chattype = chattype, target = target,
                    queueName = queueName, callback = callback, arg = arg }
        if not WoW.ctlHold then return ctlSend(m) end
        local msg = { prefix, text, chattype, target, n = 4, f = C_ChatInfo.SendAddonMessage, entry = m }
        local name = queueName or prefix
        local pipe = self.Prio[p].ByName[name]
        if not pipe then
            pipe = { name = name }
            self.Prio[p].ByName[name] = pipe
        end
        pipe[#pipe + 1] = msg
        m.msg, m.pipe, m.ctl = msg, pipe, self
        table.insert(WoW.ctlHeld, m)
    end
    return ctl
end
function WoW.ctlDeliver(n)
    local sent = 0
    while #WoW.ctlHeld > 0 and (not n or sent < n) do
        local m = table.remove(WoW.ctlHeld, 1)
        if m.msg then
            for i, x in ipairs(m.pipe) do if x == m.msg then table.remove(m.pipe, i) break end end
            if #m.pipe == 0 then m.ctl.Prio[m.prio].ByName[m.pipe.name] = nil end
            local result = m.msg.f(m.prefix, m.text, m.chattype, m.target)
            if result == false or result == nil then result = 9 end   -- v32: false is GeneralError
            if m.callback and not WoW.ctlNoCallback then m.callback(m.arg, result == 0, result) end
        else
            ctlSend(m)
        end
        sent = sent + 1
    end
    return sent
end

-- Fake LibDataBroker-1.1 and LibDBIcon-1.0: the vendored Libs\ aren't loaded
-- in tests (harness DOUBLES; GuildSpy's way). LibStub itself is the REAL one
-- the embedded LibGlass-1.0 brings; WoW.fakeLibs then answers these two names
-- with the fakes, every other from the real one. The fakes record what they
-- are given: WoW.ldb.objects, WoW.ldbi.registered / .buttons. WoW.noMinimapLibs
-- answers nil for both, as a client without them.
local function fakeLib(major)
    if WoW.noMinimapLibs then return nil end
    if major == "LibDataBroker-1.1" then WoW.ldb = WoW.ldb or WoW.newLDB(); return WoW.ldb end
    if major == "LibDBIcon-1.0" then WoW.ldbi = WoW.ldbi or WoW.newLDBI(); return WoW.ldbi end
end
function WoW.fakeLibs(stub)
    setmetatable(stub, { __call = function(self, major, silent)
        if WoW.noMinimapLibs and (major == "LibDataBroker-1.1" or major == "LibDBIcon-1.0") then
            if silent then return nil end
            error("Cannot find a library instance of " .. tostring(major), 2)
        end
        return fakeLib(major) or self:GetLibrary(major, silent)
    end })
end
function WoW.newLDB()
    local lib = { objects = {} }
    function lib:NewDataObject(name, obj)
        if self.objects[name] then return nil end   -- as the real one: a name already taken
        self.objects[name] = obj
        return obj
    end
    return lib
end
function WoW.newLDBI()
    local lib = { registered = {}, buttons = {}, registrations = 0 }
    function lib:Register(name, obj, db)
        self.registrations = self.registrations + 1
        local b = CreateFrame("Button", "LibDBIcon10_" .. name, UIParent)
        b:SetScript("OnClick", function(self, mouse) obj.OnClick(self, mouse) end)
        b.dataObject, b.db = obj, db
        if db.hide then b:Hide() end
        self.registered[name], self.buttons[name] = db, b
    end
    -- As the real one (LibDBIcon-1.0 MINOR 56): Show and Hide only show or
    -- hide the button; neither touches the saved table.
    function lib:Show(name) self.buttons[name]:Show() end
    function lib:Hide(name) self.buttons[name]:Hide() end
    function lib:GetMinimapButton(name) return self.buttons[name] end
    return lib
end

local function resetGuild()
    WoW.playerName, WoW.playerSurname = "Aline", "Dubois"
    WoW.guild = {
        name = "Parse Partout", realm = "Doomhowl", myRank = 3,
        ranks = { "Maître de guilde", "Officier", "Vétéran", "Membre" },
        members = {
            { name = "Aline Dubois", rank = 3, level = 40, class = "MAGE", online = true, guid = "Player-1-0000A11E" },
            { name = "Carl Martin", rank = 1, level = 60, class = "WARRIOR", online = true, guid = "Player-1-0000CA41",
              note = "Tank", onote = "Officier" },
        },
        info = "Discord : discord.gg/exemple",
    }
    WoW.prefixes, WoW.addonSent, WoW.addonResult = {}, {}, nil
    WoW.sentChat, WoW.chatSendThrows = {}, nil
    WoW.invites, WoW.notesSet = {}, {}
    WoW.lockdown = false
    WoW.itemRefCallbacks = {}
    WoW.hyperlinkCallbacks = {}
    WoW.addonMeta, WoW.loadedAddOns = {}, {}
    WoW.ctlHeld, WoW.ctlHold, WoW.ctlNoCallback = {}, false, false
    ChatThrottleLib = WoW.newCTL()
end
table.insert(WoW.onReset, resetGuild)
resetGuild()

function UnitName(unit) if unit == "player" then return WoW.playerName, WoW.playerSurname end end

local function guild() return WoW.guild end
local function capability(key) return function() return guild() ~= nil and guild()[key] == true end end

function IsInGuild() return guild() ~= nil end
function GetGuildInfo(unit)
    local gd = guild()
    if unit ~= "player" or not gd then return nil end
    return gd.name, gd.ranks[gd.myRank + 1], gd.myRank, gd.realm
end
function GetNumGuildMembers()
    local gd = guild()
    if not gd then return 0, 0 end
    local online = 0
    for _, m in ipairs(gd.members) do if m.online then online = online + 1 end end
    return #gd.members, online
end
-- With the legacy show-offline flag off, the roster lists the online members
-- only while GetNumGuildMembers still counts everyone: Classic's GuildFrame
-- semantics, the worst case (unmeasured on Forever: PartoutProbe's census).
local function rosterRow(gd, i)
    if not gd.hideOffline then return gd.members[i] end
    local n = 0
    for _, m in ipairs(gd.members) do
        if m.online then n = n + 1; if n == i then return m end end
    end
end
function GetGuildRosterInfo(i)
    local gd = guild()
    local m = gd and rosterRow(gd, i)
    if not m then return nil end
    local onote = gd.canViewOfficer and m.onote or ""
    return m.name, gd.ranks[m.rank + 1], m.rank, m.level, m.className or m.class, m.zone or "",
        m.note or "", onote or "", (issecretvalue(m.online) and m.online) or (m.online and true or false),  -- a secret flag passes through (#6)
        0, m.class, -1, 0, false, false, 3, m.guid
end
-- The legacy roster's show-offline flag (SetGuildRosterShowOffline's; never
-- the addon's): WoW.guild.hideOffline turns it off. Blizzard's guild window
-- doesn't use it: its checkbox writes the communitiesShowOffline CVar and
-- filters its own list (CommunitiesMemberList.lua:574-582), WoW.cvars here.
function GetGuildRosterShowOffline() return not (guild() and guild().hideOffline) end
WoW.cvars = { communitiesShowOffline = "1" }
function GetCVarBool(name) return WoW.cvars[name] == "1" end
function GetCVar(name) return WoW.cvars[name] end
function GuildControlGetNumRanks() return guild() and #guild().ranks or 0 end
-- 1-based, as the client's (the roster's rankIndex is 0-based).
function GuildControlGetRankName(i) return guild() and guild().ranks[i] or "" end

-- What the pointer is over when a mouse button goes down (GLOBAL_MOUSE_DOWN):
-- WoW.mouseFoci, a list of frames (none: the world). DoesAncestryIncludeAny
-- is Blizzard's (FrameUtil.lua): a frame of the list is `ancestry` or under it.
WoW.mouseFoci = {}
table.insert(WoW.onReset, function() WoW.mouseFoci = {} end)
function GetMouseFoci() return WoW.mouseFoci end
function DoesAncestryIncludeAny(ancestry, frames)
    for _, f in ipairs(frames or {}) do
        local p = f
        while p do
            if p == ancestry then return true end
            p = p.GetParent and p:GetParent() or nil
        end
    end
    return false
end

-- The guild as a club (C_Club), as far as Blizzard's member menu and the
-- professions read it: member ids are the roster's indexes; a member's
-- prof1 / prof2 = { skillLineId, name }, with rank 1 (all Forever serves,
-- GuildSpy's probe). WoW.noClub: no guild club. WoW.clubSecret, as in combat
-- in an instance (#46, Bugsy on 71139): "list", the member list is a secret
-- table; "member", each member's info is. A secret keeps its type, so
-- MarkSecret: `type(x) == "table"` passes, as it did in game.
C_Club = {
    GetGuildClubId = function() if guild() and not WoW.noClub then return 77 end end,
    GetClubInfo = function(id) if id == 77 then return { clubId = 77, clubType = 2, name = guild().name } end end,
    GetClubMembers = function(id)
        local out = {}
        if id == 77 then for i in ipairs(guild().members) do out[#out + 1] = i end end
        if WoW.clubSecret == "list" then WoW.MarkSecret(out, "club members") end
        return out
    end,
    GetMemberInfo = function(id, memberId)
        local m = id == 77 and guild().members[memberId]
        if not m then return nil end
        local p1, p2 = m.prof1 or {}, m.prof2 or {}
        local info = { memberId = memberId, name = m.name, guid = m.guid, presence = m.online and 1 or 2,
                       isSelf = m.name == WoW.playerName .. " " .. WoW.playerSurname,
                       profession1ID = p1[1], profession1Name = p1[2], profession1Rank = p1[1] and 1,
                       profession2ID = p2[1], profession2Name = p2[2], profession2Rank = p2[1] and 1,
                       race = m.race }
        if WoW.clubSecret == "member" then WoW.MarkSecret(info, "member info") end
        return info
    end,
    GetClubPrivileges = function() return { canDestroy = false } end,
    GetAssignableRoles = function() return {} end,
}
-- A race id's name, as the French client gives it (#73); nil for an id it
-- doesn't know. WoW.raceCalls counts the calls (API.RaceName keeps names).
WoW.raceCalls = 0
local RACE_NAMES = { [1] = "Humain", [2] = "Orc", [3] = "Nain", [4] = "Elfe de la nuit", [5] = "Mort-vivant",
                     [6] = "Tauren", [7] = "Gnome", [8] = "Troll" }
C_CreatureInfo = {
    GetRaceInfo = function(id)
        WoW.raceCalls = WoW.raceCalls + 1
        if RACE_NAMES[id] then return { raceName = RACE_NAMES[id], raceID = id } end
    end,
}
-- Blizzard's UnitPopup menus (Blizzard_UnitPopup): each open is kept, with
-- its menu name and data, in WoW.menus.
WoW.menus = {}
function UnitPopup_OpenMenu(which, data) table.insert(WoW.menus, { which = which, data = data }) end
CanGuildInvite = capability("canInvite")
CanEditPublicNote = capability("canEditPublic")
IsGuildLeader = capability("isLeader")
function GetGuildInfoText() return guild() and guild().info or "" end

-- C_GuildInfo.Invite and SetNote are recorded, never acted on.
C_GuildInfo = {
    GuildRoster = function() end,
    IsGuildOfficer = capability("isOfficer"),
    CanEditOfficerNote = capability("canEditOfficer"),
    CanViewOfficerNote = capability("canViewOfficer"),
    GetInfoText = function() return guild() and guild().info or "" end,
    Invite = function(name) table.insert(WoW.invites, name) end,
    SetNote = function(guid, note, isPublic)
        table.insert(WoW.notesSet, { guid = guid, note = note, isPublic = isPublic })
    end,
    MemberExistsByName = function(name)
        for _, m in ipairs(guild() and guild().members or {}) do if m.name == name then return true end end
        return false
    end,
    GuildControlGetRankFlags = function(rank) return { rank <= 2, rank <= 1 } end,
}

-- Localized system strings: enUS, as read from the client (GuildSpy's probe, 70338).
ERR_GUILD_JOIN_S = "%s has joined the guild."
ERR_GUILD_LEAVE_S = "%s has left the guild."
ERR_GUILD_INVITE_S = "You have invited %s to join your guild."
ERR_GUILD_DECLINE_S = "%s declines your guild invitation."
ERR_GUILD_DECLINE_AUTO_S = "%s has automatically declined your guild invitation." -- not from that probe: Retail's wording, unmeasured on Forever

--------------------------------------------------------------------------------
-- Chat: addon messages, chat messages, links
--
-- A GUILD addon message is recorded in WoW.addonSent and, as the server does,
-- echoed to its sender as CHAT_MSG_ADDON (measured, 70205: the sender is
-- "First Surname"). WoW.addonResult: what a send answers (0: success).
-- SendChatMessage is recorded in WoW.sentChat; WoW.chatSendThrows makes it raise.
--------------------------------------------------------------------------------

local function playerFullName() return WoW.playerName .. " " .. WoW.playerSurname end
C_ChatInfo = {
    RegisterAddonMessagePrefix = function(prefix)
        WoW.prefixes[prefix] = true
        return 0
    end,
    SendAddonMessage = function(prefix, message, chatType, target)
        assert(#message <= 255, "an addon message over 255 bytes")
        -- WoW.addonFailTo[target]: a send to that one answers that code (#189).
        local result = (WoW.addonFailTo and target and WoW.addonFailTo[target]) or WoW.addonResult or 0
        if result ~= 0 then return result end
        table.insert(WoW.addonSent, { prefix = prefix, message = message, chatType = chatType, target = target })
        if chatType == "GUILD" and guild() then
            local me = playerFullName()
            WoW.fire("CHAT_MSG_ADDON", prefix, message, "GUILD", me, me, 0, 0, "", 0)
        end
        return 0
    end,
    SendChatMessage = function(text, chatType, language, target)
        if WoW.chatSendThrows then error(WoW.chatSendThrows) end
        table.insert(WoW.sentChat, { text = text, chatType = chatType, target = target })
    end,
    InChatMessagingLockdown = function() return WoW.lockdown == true end,
}

-- EventRegistry: a chat link's click, dispatched as build 71139's FrameXML
-- does. ChatFrameMixin:OnHyperlinkClick fires "ChatFrame.OnHyperlinkClick"
-- (chatFrame, link, text, button) for every link (ChatFrame.lua:20), then
-- SetItemRef; only the addon: link handler fires "SetItemRef" (link, text,
-- button, frame) (ItemRefHandlersShared.lua:281). Each callback gets its
-- owner first.
EventRegistry = {
    RegisterCallback = function(self, event, fn, owner)
        if event == "SetItemRef" then table.insert(WoW.itemRefCallbacks, { fn = fn, owner = owner }) end
        if event == "ChatFrame.OnHyperlinkClick" then
            WoW.hyperlinkCallbacks = WoW.hyperlinkCallbacks or {}
            table.insert(WoW.hyperlinkCallbacks, { fn = fn, owner = owner })
        end
    end,
}
function WoW.clickLink(link, button)
    button = button or "LeftButton"
    local chatFrame = rawget(_G, "ChatFrame1")
    for _, c in ipairs(WoW.hyperlinkCallbacks or {}) do c.fn(c.owner, chatFrame, link, "[link]", button) end
    if type(link) == "string" and link:sub(1, 6) == "addon:" then
        for _, c in ipairs(WoW.itemRefCallbacks) do c.fn(c.owner, link, "[link]", button, chatFrame) end
    end
end

--------------------------------------------------------------------------------
-- The group and the group finder (#6)
--
-- WoW.group = { raid, leader, units = { { guid, name }, ... } } (the others,
-- not the player) or nil (solo). P7 (71139): UnitGUID("party1") is readable
-- and the roster's, GetUnitName(unit, false) gives "First Surname", raid1 is
-- the player. WoW.roles: UnitGetAvailableRoles' three; WoW.level the player's.
-- C_PartyInfo.InviteUnit records each name in WoW.partyInvites, or raises
-- WoW.inviteThrows (it returns nothing: the dump). The finder's frame is
-- newLFGParentFrame() (harness.lua); ShowUIPanel shows a frame, except in
-- combat (P3: it returns, the finder doesn't show).
--------------------------------------------------------------------------------

local function resetGroup()
    WoW.group, WoW.roles, WoW.level = nil, { true, true, true }, 40
    WoW.partyInvites, WoW.inviteThrows = {}, nil
    WoW.converts, WoW.convertRefused = 0, nil
    WoW.finderStyle, WoW.canUseFinder = 2, true      -- Vanilla, usable
    WoW.activities = {}
end
table.insert(WoW.onReset, resetGroup)
resetGroup()

local function playerGuid()
    for _, m in ipairs(guild() and guild().members or {}) do
        if m.name == playerFullName() then return m.guid end
    end
    return "Player-1-00000001"
end
local function unitOf(unit)
    local g = WoW.group
    if not g or type(unit) ~= "string" then return nil end
    local i = tonumber(unit:match("^party(%d+)$") or "")
    if i and not g.raid then return g.units[i] end
    i = tonumber(unit:match("^raid(%d+)$") or "")
    if i and g.raid then
        if i == 1 then return { guid = playerGuid(), name = playerFullName() } end
        return g.units[i - 1]
    end
    return nil
end
function IsInGroup() return WoW.group ~= nil end
function IsInRaid() return WoW.group ~= nil and WoW.group.raid == true end
function GetNumGroupMembers() return WoW.group and #WoW.group.units + 1 or 0 end
function UnitIsGroupLeader(unit) return unit == "player" and WoW.group ~= nil and WoW.group.leader == true end
-- The core invites (#107): a raid assistant (WoW.group.assistant).
function UnitIsGroupAssistant(unit) return unit == "player" and WoW.group ~= nil and WoW.group.assistant == true end
function UnitGUID(unit)
    if unit == "player" then return playerGuid() end
    local u = unitOf(unit)
    return u and u.guid
end
function GetUnitName(unit)
    if unit == "player" then return playerFullName() end
    local u = unitOf(unit)
    return u and u.name
end
function UnitLevel(unit) if unit == "player" then return WoW.level end end
function UnitGetAvailableRoles(unit)
    if unit == "player" then return WoW.roles[1], WoW.roles[2], WoW.roles[3] end
end
C_PartyInfo = {
    InviteUnit = function(name)
        if WoW.inviteThrows then error(WoW.inviteThrows) end
        table.insert(WoW.partyInvites, name)
    end,
    -- The core invites (#107): each call counted in WoW.converts; the group
    -- becomes a raid unless WoW.convertRefused (M2: 0.2 s later, an event).
    ConvertToRaid = function()
        WoW.converts = (WoW.converts or 0) + 1
        if WoW.group and not WoW.convertRefused then WoW.group.raid = true end
    end,
}

-- LFGConstantsDocumentation.lua:126-135 (forever).
Enum.PremadeGroupFinderStyle = { Disabled = 0, Mainline = 1, Vanilla = 2 }
-- WoW.activities[id] = GetActivityInfoTable's table (French names, P9).
C_LFGList = {
    GetPremadeGroupFinderStyle = function() return WoW.finderStyle end,
    GetActivityInfoTable = function(id) return WoW.activities[id] end,
}
C_LFGInfo = { CanPlayerUsePremadeGroup = function() return WoW.canUseFinder end }

-- The board's panel and forms (#6):
--   UnitClass: the localized name and the token, WoW.class for the player
--     (MAGE unless a test sets it), a unit's `class` for party and raid units.
--   PixelUtil.SetSize (Blizzard_SharedXML/PixelUtil.lua:49): a size snapped
--     to whole pixels; here as given.
--   ChatFrameUtil.SendTell (P5: the whisper box on a name): each name in WoW.tells.
--   C_LFGList.GetAvailableActivities(cat): WoW.activities' ids of that
--     category, by id; GetAvailableCategories: Forever's five (P9).
--   LFGUtil_GetFilteredActivities (Blizzard_LFGVanilla_ParentFrame.lua:246):
--     an activity whose minLevelSuggestion is over the player's level goes.
local CLASS_NAMES = { WARRIOR = "Guerrier", PALADIN = "Paladin", HUNTER = "Chasseur", ROGUE = "Voleur",
    PRIEST = "Prêtre", SHAMAN = "Chaman", MAGE = "Mage", WARLOCK = "Démoniste", DRUID = "Druide" }
function UnitClass(unit)
    local token
    if unit == "player" then token = WoW.class else
        local u = unitOf(unit)
        token = u and u.class
    end
    if not token then return nil end
    return CLASS_NAMES[token] or token, token
end
PixelUtil = { SetSize = function(region, w, h) region:SetSize(w, h) end }
ChatFrameUtil = { SendTell = function(name) table.insert(WoW.tells, name) end }

-- Modified clicks and the chat box (#136):
--   IsModifiedClick(action): WoW.modifiers[action], a binding held.
--   ChatFrameUtil.InsertLink (ChatFrameUtilOverrides.lua): each link in
--     WoW.inserted, true (it went somewhere).
--   ChatFrameUtil.GetActiveWindow: WoW.activeBox, a test's edit box or nil.
--   ChatFrameUtil.OpenChat(text, frame): each { text, frame } in WoW.opened.
--   DressUpLink(link): each link in WoW.dressed.
--   DEFAULT_CHAT_FRAME: a plain table, the frame OpenChat is given.
WoW.modifiers, WoW.inserted, WoW.opened, WoW.dressed = {}, {}, {}, {}
function IsModifiedClick(action) return WoW.modifiers[action] == true end
ChatFrameUtil.InsertLink = function(text) table.insert(WoW.inserted, text); return true end
ChatFrameUtil.GetActiveWindow = function() return WoW.activeBox end
ChatFrameUtil.OpenChat = function(text, frame) table.insert(WoW.opened, { text = text, frame = frame }) end
function DressUpLink(link) table.insert(WoW.dressed, link); return true end

-- The chat's two filter registries (#63; Blizzard_ChatFrameBase/Shared/
-- ChatFrameFilters.lua), deduplicated by function as Blizzard's are:
--   WoW.senderName(event, name, arg1..arg14): the sender-name filters in
--     order, as GetDecoratedSenderName runs them; a nil keeps the name.
--   WoW.chatFilter(frame, event, arg1..arg14): an event's message filters,
--     as ProcessMessageEventFilters does: a true first return discards the
--     line; a second return replaces the arguments with every return from
--     the second on; else the next filter. Gives (discard, arg1..argN).
WoW.senderFilters, WoW.messageFilters = {}, {}
local function indexOf(list, fn)
    for i, f in ipairs(list) do if f == fn then return i end end
end
ChatFrameUtil.AddSenderNameFilter = function(fn)
    if not indexOf(WoW.senderFilters, fn) then table.insert(WoW.senderFilters, fn) end
end
ChatFrameUtil.RemoveSenderNameFilter = function(fn)
    local i = indexOf(WoW.senderFilters, fn)
    if i then table.remove(WoW.senderFilters, i) end
end
ChatFrameUtil.AddMessageEventFilter = function(event, fn)
    WoW.messageFilters[event] = WoW.messageFilters[event] or {}
    if not indexOf(WoW.messageFilters[event], fn) then table.insert(WoW.messageFilters[event], fn) end
end
ChatFrameUtil.RemoveMessageEventFilter = function(event, fn)
    local list = WoW.messageFilters[event]
    local i = list and indexOf(list, fn)
    if i then table.remove(list, i) end
end
function WoW.senderName(event, name, ...)
    for _, fn in ipairs(WoW.senderFilters) do
        local out = fn(event, name, ...)
        if out ~= nil then name = out end
    end
    return name
end
local function pack(...) return { n = select("#", ...), ... } end
function WoW.chatFilter(frame, event, ...)
    local args = pack(...)
    for _, fn in ipairs(WoW.messageFilters[event] or {}) do
        local r = pack(fn(frame, event, unpack(args, 1, args.n)))
        if r[1] then return true end
        if r[2] then args = pack(unpack(r, 2, r.n)) end
    end
    return false, unpack(args, 1, args.n)
end
DEFAULT_CHAT_FRAME = { name = "ChatFrame1" }
-- An active chat edit box with a draft, its caret at `cursor` (the end by
-- default): Insert puts text at the caret, as EditBox:Insert does.
function WoW.chatBox(draft, cursor)
    draft = draft or ""
    return { text = draft, cursor = cursor or #draft,
             GetText = function(self) return self.text end,
             SetText = function(self, s) self.text = s; self.cursor = math.min(self.cursor, #s) end,
             SetCursorPosition = function(self, n) self.cursor = n end,
             Insert = function(self, s)
                 self.text = self.text:sub(1, self.cursor) .. s .. self.text:sub(self.cursor + 1)
                 self.cursor = self.cursor + #s
             end }
end
C_LFGList.GetAvailableActivities = function(cat)
    local out = {}
    for id, info in pairs(WoW.activities) do
        if info.categoryID == cat then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end
C_LFGList.GetAvailableCategories = function() return { 2, 114, 116, 118, 120 } end
function LFGUtil_GetFilteredActivities(cat)
    local out = {}
    for _, id in ipairs(C_LFGList.GetAvailableActivities(cat)) do
        local s = WoW.activities[id].minLevelSuggestion or 0
        if not (s > 0 and s > (WoW.level or 0)) then out[#out + 1] = id end
    end
    return out
end
local function resetPanel() WoW.class, WoW.tells = "MAGE", {} end
table.insert(WoW.onReset, resetPanel)
resetPanel()
function ShowUIPanel(frame) if not WoW.combat then frame:Show() end end
function HideUIPanel(frame) frame:Hide() end
-- PanelTemplates_SetTab (SharedUIPanelTemplates.lua:441) writes the frame's
-- selectedTab: into a guarded frame's backing table (WoW.backing, harness.lua).
WoW.backing = setmetatable({}, { __mode = "k" })
function PanelTemplates_SetTab(frame, id)
    local b = WoW.backing[frame]
    if b then b.selectedTab = id else rawset(frame, "selectedTab", id) end
end
-- WowTestKit: the kit models the focus (WoW.focus) but not the global.
function GetCurrentKeyBoardFocus() return WoW.focus end
-- Atlases by name (C_Texture.GetAtlasInfo's fields the addon reads); an
-- unknown one is nil, as on the client.
WoW.atlases = {
    ["groupfinder-Stat-StoneBG"] = { file = 1000001, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 0.5 },
    ["groupfinder-background"] = { file = 1000002, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1 },
    ["common-insideframe"] = { file = 1000003, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1 },
}
C_Texture = { GetAtlasInfo = function(name) return WoW.atlases[name] end }
-- WowTestKit #156: a snippet's macro-conditional functions
-- (RestrictedEnvironment.lua's DIRECT_MACRO_CONDITIONAL_NAMES), read at call
-- time so a test's own UnitExists is the one the snippet sees.
WoW.SECURE_SCOPE.UnitExists = function(...) return UnitExists(...) end
-- WowTestKit #156 too: the modifier reads the client's restricted
-- environment has (RestrictedEnvironment.lua:88), the stub's when defined.
for _, name in ipairs({ "IsShiftKeyDown", "IsControlKeyDown", "IsAltKeyDown" }) do
    WoW.SECURE_SCOPE[name] = function()
        local fn = rawget(_G, name)
        return fn and fn() or nil
    end
end
-- WowTestKit #157: the global override-binding functions (the kit models a
-- snippet's SetBindingClick only), into the same WoW.overrideBindings that
-- WoW.pressKey clicks; protected in combat, refused into WoW.blocked.
function SetOverrideBindingClick(owner, priority, key, name, button)
    if WoW.combat then table.insert(WoW.blocked, "SetOverrideBindingClick") return end
    WoW.overrideBindings[key] = { owner = owner, name = name, button = button, priority = priority }
end
function ClearOverrideBindings(owner)
    if WoW.combat then table.insert(WoW.blocked, "ClearOverrideBindings") return end
    for key, b in pairs(WoW.overrideBindings) do
        if b.owner == owner then WoW.overrideBindings[key] = nil end
    end
end
-- Client files by path (GetFileIDFromPath): the application's icons.
WoW.fileIds = { ["Interface\\Common\\mini-hourglass"] = 136247, ["Interface\\RaidFrame\\ReadyCheck-Ready"] = 136814 }
function GetFileIDFromPath(path) return WoW.fileIds[path] end

-- SidePanelTabButtonMixin through LargeSideTabButtonTemplate
-- (Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua:309-390,
-- SharedUIPanelTemplates.xml:1008): its icon and selected texture, SetChecked,
-- the custom mouse-up handler. WoW.tabUp(tab, button, upInside) is a click's
-- release, as its OnMouseUp runs the handler.
WoW.templates.LargeSideTabButtonTemplate = unlessMissing(function(w)
    w.Icon = WoW.newWidget("Texture", w)
    w.SelectedTexture = WoW.newWidget("Texture", w)
    w.SelectedTexture:Hide()
    function w:SetChecked(on) self.SelectedTexture:SetShown(on == true) end
    function w:SetCustomOnMouseUpHandler(fn) self.customMouseUpHandler = fn end
end)
function WoW.tabUp(tab, button, upInside)
    if tab.customMouseUpHandler then tab.customMouseUpHandler(tab, button or "LeftButton", upInside ~= false) end
end

-- Strict globals: any read of an undefined global is an error, except the
-- addon's own globals that are legitimately nil before first assignment.
-- LibStub: the embedded library's own loader reads _G.LibStub before creating it.
-- ForeverProbe and the probe's saved table: the probe's tests load the host.
Kit.strict({ ParsePartout = true, ParsePartoutDB = true, LibStub = true,
    ForeverProbe = true, ForeverProbeDB = true, PartoutProbeDB = true })

-- The Armory pack (#36): what the reader touches. LoadAddOn answers as
-- measured (docs/ARMORY.md): "MISSING" unless a test installs a pack
-- (WoW.pack: its data, or WoW.packReason for a refusal). The secondaries'
-- names as a French client gives them. date() is the client's os.date.
WoW.pack, WoW.packReason, WoW.packLoads = nil, nil, 0
C_AddOns.LoadAddOn = function(name)
    if name ~= "ParsePartout_Armory" then return false, "MISSING" end
    if WoW.packReason then return false, WoW.packReason end
    if WoW.pack == nil then return false, "MISSING" end
    WoW.packLoads = WoW.packLoads + 1
    ParsePartoutArmoryData = WoW.pack
    return true, nil
end
C_TradeSkillUI = { GetTradeSkillDisplayName = function(id)
    return ({ [171] = "Alchimie", [182] = "Herboristerie", [185] = "Cuisine", [129] = "Secourisme", [356] = "Pêche" })[id]
end }
date = rawget(_G, "date") or os.date
-- GameTooltip: OnTooltipCleared fires on SetOwner, ClearLines and Hide, as
-- measured (FOREVER-PROBE.md A3); its padding is kept (Blizzard resets it on hide).
do
    local function cleared(self)
        local fn = self._scripts and self._scripts.OnTooltipCleared
        if fn then fn(self) end
    end
    local setOwner, clearLines, hide = GameTooltip.SetOwner, GameTooltip.ClearLines, GameTooltip.Hide
    function GameTooltip:SetOwner(...) cleared(self); return setOwner(self, ...) end
    function GameTooltip:ClearLines(...) cleared(self); return clearLines(self, ...) end
    function GameTooltip:Hide(...) cleared(self); self._padding = nil; return hide(self, ...) end
    function GameTooltip:SetPadding(r, b) self._padding = { r, b } end
    -- Show sizes it as the client does, roughly: WoW.tipLine (14) a line, 10 of
    -- border, plus the bottom padding.
    WoW.tipLine = 14
    local show = GameTooltip.Show
    function GameTooltip:Show(...)
        self._height = 10 + WoW.tipLine * #(self._lines or {}) + (self._padding and self._padding[2] or 0)
        return show(self, ...)
    end
end
WoW.Methods.SetMask = function(t, mask) t._mask = mask end

--------------------------------------------------------------------------------
-- The guild crafters (#8)
--------------------------------------------------------------------------------

-- The item enums CraftersData.Resolve reads, as the client documents them
-- (wow-ui-source forever, Blizzard_APIDocumentationGenerated/
-- ItemConstantsDocumentation.lua; build 71139).
Enum.ItemClass = { Consumable = 0, Container = 1, Weapon = 2, Gem = 3, Armor = 4, Reagent = 5, Projectile = 6,
    Tradegoods = 7, ItemEnhancement = 8, Recipe = 9, CurrencyTokenObsolete = 10, Quiver = 11, Questitem = 12, Key = 13,
    PermanentObsolete = 14, Miscellaneous = 15, Glyph = 16, Battlepet = 17, WoWToken = 18, Profession = 19, Housing = 20 }
Enum.ItemWeaponSubclass = { Axe1H = 0, Axe2H = 1, Bows = 2, Guns = 3, Mace1H = 4, Mace2H = 5, Polearm = 6, Sword1H = 7,
    Sword2H = 8, Warglaive = 9, Staff = 10, Bearclaw = 11, Catclaw = 12, Unarmed = 13, Generic = 14, Dagger = 15,
    Thrown = 16, Obsolete3 = 17, Crossbow = 18, Wand = 19, Fishingpole = 20 }
Enum.ItemArmorSubclass = { Generic = 0, Cloth = 1, Leather = 2, Mail = 3, Plate = 4, Cosmetic = 5, Shield = 6,
    Libram = 7, Idol = 8, Totem = 9, Sigil = 10, Relic = 11 }
Enum.ItemContainerSubclass = { Bag = 0, Soul = 1, Herb = 2, Enchanting = 3, Engineering = 4, Gem = 5, Mining = 6,
    Leatherworking = 7, Inscription = 8, Tacklebox = 9, Cooking = 10, Reagent = 11 }
Enum.ItemQuiverSubclass = { ObsoleteQuiver = 0, ObsoleteBolts = 1, Quiver = 2, Ammopouch = 3 }
Enum.ItemConsumableSubclass = { Generic = 0, Potion = 1, Elixir = 2, Flasksphials = 3, Scroll = 4, Fooddrink = 5,
    Itemenhancement = 6, Bandage = 7, Other = 8, VantusRune = 9, UtilityCurio = 10, CombatCurio = 11, Relic = 12,
    Draught = 13, Device = 14, ItemenhancementTemporary = 15 }
Enum.InventoryType = { IndexNonEquipType = 0, IndexHeadType = 1, IndexNeckType = 2, IndexShoulderType = 3,
    IndexBodyType = 4, IndexChestType = 5, IndexWaistType = 6, IndexLegsType = 7, IndexFeetType = 8, IndexWristType = 9,
    IndexHandType = 10, IndexFingerType = 11, IndexTrinketType = 12, IndexWeaponType = 13, IndexShieldType = 14,
    IndexRangedType = 15, IndexCloakType = 16, Index2HweaponType = 17, IndexBagType = 18, IndexTabardType = 19,
    IndexRobeType = 20, IndexWeaponmainhandType = 21, IndexWeaponoffhandType = 22, IndexHoldableType = 23,
    IndexAmmoType = 24, IndexThrownType = 25, IndexRangedrightType = 26, IndexQuiverType = 27, IndexRelicType = 28,
    IndexProfessionToolType = 29, IndexProfessionGearType = 30, IndexEquipablespellOffensiveType = 31,
    IndexEquipablespellUtilityType = 32, IndexEquipablespellDefensiveType = 33, IndexEquipablespellWeaponType = 34 }

-- Items and spells as the client holds them. WoW.items[id] = { name, class,
-- sub, equip (the INVTYPE_ string), icon, quality, cold }: a cold item's name
-- comes only after RequestLoadItemDataByID, with ITEM_DATA_LOAD_RESULT
-- (WoW.answerItems(); WoW.items[id].fails answers false). An item not in
-- WoW.items is unknown to the client. WoW.spells[id] = { name, icon, cold,
-- fails } the same way. WoW.bags[id]: the count in the bags. WoW.subclasses
-- ["class.sub"]: GetItemSubClassInfo's name. Requests are recorded.
WoW.items, WoW.spells, WoW.bags, WoW.subclasses = {}, {}, {}, {}
WoW.itemRequests, WoW.spellRequests = {}, {}
local QUALITY = { [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
                  [4] = { 0.64, 0.21, 0.93 } }
C_Item = {
    GetItemInfoInstant = function(id)
        local it = WoW.items[id]
        if not it then return nil end
        return id, "", "", it.equip or "", it.icon or 134400, it.class, it.sub
    end,
    GetItemNameByID = function(id)
        local it = WoW.items[id]
        if it and not it.cold then return it.name end
    end,
    RequestLoadItemDataByID = function(id)
        table.insert(WoW.itemRequests, id)
        WoW.answerNow()
    end,
    GetItemQualityByID = function(id) local it = WoW.items[id]; return it and it.quality end,
    GetItemQualityColor = function(q) local c = QUALITY[q]; if c then return c[1], c[2], c[3], "" end end,
    GetItemIconByID = function(id) local it = WoW.items[id]; return it and (it.icon or 134400) end,
    GetItemCount = function(id) return WoW.bags[id] or 0 end,
    GetItemSubClassInfo = function(class, sub) return WoW.subclasses[class .. "." .. sub] end,
}
C_Spell = {
    GetSpellName = function(id)
        local s = WoW.spells[id]
        if s and not s.cold then return s.name end
    end,
    GetSpellTexture = function(id) local s = WoW.spells[id]; return s and (s.icon or 136243) end,
    -- A spell's description (#112): "" while its data isn't loaded (the API's
    -- documentation: SpellDocumentation.lua), nil for no spell.
    GetSpellDescription = function(id)
        local s = WoW.spells[id]
        if not s then return nil end
        return (not s.cold and s.desc) or ""
    end,
    IsSpellDataCached = function(id) local s = WoW.spells[id]; return s ~= nil and not s.cold end,
    -- A spell's link (#136): nil while its data isn't loaded.
    GetSpellLink = function(id)
        local s = WoW.spells[id]
        if s and not s.cold then return "|cff71d5ff|Hspell:" .. id .. ":0|h[" .. s.name .. "]|h|r" end
    end,
    RequestLoadSpellData = function(id)
        table.insert(WoW.spellRequests, id)
        WoW.answerNow()
    end,
}
-- WoW.answerAtOnce: the client answers inside the request, as it did in game
-- (2026-12-05: ITEM_DATA_LOAD_RESULT before the request returned); the
-- deepest nesting of requests is WoW.requestDepthMax.
function WoW.answerNow()
    if not WoW.answerAtOnce then return end
    WoW.requestDepth = (WoW.requestDepth or 0) + 1
    WoW.requestDepthMax = math.max(WoW.requestDepthMax or 0, WoW.requestDepth)
    local ok, err = pcall(WoW.answerItems)
    WoW.requestDepth = WoW.requestDepth - 1
    if not ok then error(err, 0) end
end
-- Answers every request made so far, as the server does a moment later.
function WoW.answerItems()
    local items, spells = WoW.itemRequests, WoW.spellRequests
    WoW.itemRequests, WoW.spellRequests = {}, {}
    for _, id in ipairs(items) do
        local it = WoW.items[id]
        local ok = it ~= nil and not it.fails
        if ok then it.cold = nil end
        WoW.fire("ITEM_DATA_LOAD_RESULT", id, ok)
    end
    for _, id in ipairs(spells) do
        local s = WoW.spells[id]
        local ok = s ~= nil and not s.fails
        if ok then s.cold = nil end
        WoW.fire("SPELL_DATA_LOAD_RESULT", id, ok)
    end
end
-- An item link string's name, full link and quality (the Armory sheet, #134):
-- nil until the item is loaded; the full link carries the string as given.
function C_Item.GetItemInfo(link)
    local id = tonumber(tostring(link):match("item:(%d+)"))
    local it = id and WoW.items[id]
    if not it or it.cold then return nil end
    local full = "|cffffffff|H" .. tostring(link):match("item:[%d:%-]*") .. "|h[" .. it.name .. "]|h|r"
    return it.name, full, it.quality
end
-- Money as the client writes it with coin icons (the bank window, #189): the
-- stub writes "<g>g <s>s <c>c" so a test can read it.
C_CurrencyInfo = {
    GetCoinTextureString = function(copper)
        return string.format("%dg %ds %dc", math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
    end,
}
-- The item links a modified click handed to the client.
WoW.modifiedClicks = {}
function HandleModifiedItemClick(link) table.insert(WoW.modifiedClicks, link); return true end
function GameTooltip:SetHyperlink(link)
    local id = tonumber(tostring(link):match("item:(%d+)"))
    self._lines, self._item, self._spell, self._link = { id and C_Item.GetItemNameByID(id) or "" }, id, nil, link
end

-- The tooltip's item and spell: its first line is the name (as the client's).
function GameTooltip:SetItemByID(id)
    self._lines, self._item, self._spell = { C_Item.GetItemNameByID(id) or "" }, id, nil
end
function GameTooltip:SetSpellByID(id)
    self._lines, self._item, self._spell = { C_Spell.GetSpellName(id) or "" }, nil, id
end

-- The templates the crafters' page and drawer use (what each makes that the
-- addon reaches): DefaultPanelTemplate and InsetFrameTemplate's NineSlice
-- (Blizzard_SharedXML/Mainline/SharedBasicControls.xml, SharedUIPanelTemplates.xml),
-- SearchBoxTemplate's Instructions (SharedUIPanelTemplates.xml), a
-- ScrollFrameTemplate's ScrollBar (its OnLoad, ScrollFrame_OnLoad, makes it:
-- Blizzard_SharedXML/SecureUIPanelTemplates.xml:24, SecureUIPanelTemplates.lua:23).
WoW.templates.DefaultPanelTemplate = unlessMissing(function(w)
    w.NineSlice = CreateFrame("Frame", nil, w)
    w.TitleContainer = CreateFrame("Frame", nil, w)
    w.TitleContainer.TitleText = templateFontString(w.TitleContainer, "GameFontNormal")
end)
WoW.templates.InsetFrameTemplate = unlessMissing(function(w)
    w.NineSlice = CreateFrame("Frame", nil, w)
    w.Bg = WoW.newWidget("Texture", w)
end)
WoW.templates.SearchBoxTemplate = unlessMissing(function(w) w.Instructions = templateFontString(w, "GameFontDisable") end)
WoW.templates.ScrollFrameTemplate = unlessMissing(function(w) w.ScrollBar = CreateFrame("EventFrame", nil, w) end)
-- A ScrollBar's SetHideIfUnscrollable (ScrollBarMixin, Blizzard_SharedXML/Shared/Scroll/ScrollBar.lua:209).
function Methods.SetHideIfUnscrollable(w, on) w._hideIfUnscrollable = on == true end
-- Its thumb held down (ScrollBarMixin:IsThumbMouseDown, ScrollBar.lua:292): a test sets _thumbDown.
function Methods.IsThumbMouseDown(w) return w._thumbDown == true end
-- A filter dropdown's menu root, for a test to run SetupMenu's generator:
-- each radio and checkbox kept with its text, its test and its action.
function WoW.menuRoot()
    local root = { items = {} }
    local function add(kind, text, isSelected, select)
        local item = { kind = kind, text = text, isSelected = isSelected, select = select }
        table.insert(root.items, item)
        return item
    end
    function root:CreateRadio(text, isSelected, select) return add("radio", text, isSelected, select) end
    function root:CreateCheckbox(text, isSelected, select) return add("checkbox", text, isSelected, select) end
    function root:CreateTitle(text) return add("title", text) end
    function root:CreateDivider() return add("divider") end
    return root
end

-- "!pp" questions (#90): IsInInstance answers WoW.inInstance: true (a
-- dungeon), or the instance type itself ("raid", "pvp"; the banks, #189).
function IsInInstance()
    if type(WoW.inInstance) == "string" then return true, WoW.inInstance end
    return WoW.inInstance == true, WoW.inInstance and "party" or "none"
end

-- The raid helpers (#194): GetInstanceInfo's 8th return is WoW.instanceID
-- (nil outside); UnitAffectingCombat("player") is WoW.unitCombat, else
-- WoW.combat (after a /reload in combat the lockdown reads false while this
-- is true, FOREVER-PROBE.md, raidseul); the equipped slots' durability is
-- WoW.durability[slot] = { cur, max } and their links WoW.equipLinks[slot].
function GetInstanceInfo()
    local kind = select(2, IsInInstance())
    return "Instance", kind, 0, "", 40, 0, false, WoW.instanceID
end
function UnitAffectingCombat(unit)
    if unit ~= "player" then return false end
    if WoW.unitCombat ~= nil then return WoW.unitCombat end
    return WoW.combat == true
end
function GetInventoryItemDurability(slot)
    local d = WoW.durability and WoW.durability[slot]
    if not d then return nil, nil end
    return d[1], d[2]
end
function GetInventoryItemLink(unit, slot)
    return WoW.equipLinks and WoW.equipLinks[slot]
end

-- WowTestKit #149: GetServerTime (the shared records' revs, #5): a fixed
-- epoch plus the stub clock, so it moves with WoW.advance.
WoW.serverEpoch = WoW.serverEpoch or 1797000000
function GetServerTime() return WoW.serverEpoch + math.floor(WoW.now or 0) end

-- Battle.net (#5, the alts): BNGetInfo's BattleTag (WoW.bnTag) and
-- C_BattleNet.GetAccountInfoByGUID's answer for an online character
-- (WoW.bnAccounts[guid] = { battleTag, playerGuid }), as PR A measured them
-- (docs/FOREVER-PROBE.md). Nil by default: no Battle.net answer.
WoW.bnAccounts = WoW.bnAccounts or {}
function BNGetInfo() return nil, WoW.bnTag, nil, "", false, false, true end
C_BattleNet = rawget(_G, "C_BattleNet") or {}
C_BattleNet.SendGameData = C_BattleNet.SendGameData or function() return 0 end   -- ChatThrottleLib's (test_ctl)
function C_BattleNet.GetAccountInfoByGUID(guid)
    local a = WoW.bnAccounts[guid]
    if not a then return nil end
    return { battleTag = a.battleTag, bnetAccountID = 1, gameAccountInfo = { playerGuid = a.playerGuid } }
end

-- The guild bank (#189, the banks' recorder): WoW.guildBank = { tabs = { {
-- viewable, slots = { [slot] = { id, count, suffix, nolink } } }, ... },
-- money, loaded = { [tab] = true } } or nil (no bank). A tab not `loaded`
-- reads empty, as the client's unfilled cache does (FOREVER-PROBE.md, B2).
-- GUILDBANKBAGSLOTS_CHANGED carries no tab, as on Forever.
-- Forever's item string (CORE-BANK.md 7.1, V1): a suffix is a bonus ID,
-- field 13 the count, then the IDs and a modifier; the 7th field empty.
local function bankLink(id, bonus)
    local tail = (bonus and bonus ~= 0) and ("1:" .. bonus .. ":1:28:2") or ""
    return ("|cff1eff00|Hitem:%d::::::::30:1482:::%s|h[Invented]|h|r"):format(id, tail)
end
local function bankTab(tab)
    local b = WoW.guildBank
    return b and b.tabs[tab]
end
function GetNumGuildBankTabs() return WoW.guildBank and #WoW.guildBank.tabs or 0 end
function GetGuildBankTabInfo(tab)
    local t = bankTab(tab)
    if not t then return nil end
    return "Invented tab", 133784, t.viewable == true, true, 0
end
function GetGuildBankItemInfo(tab, slot)
    local t = bankTab(tab)
    local s = t and t.slots[slot]
    if not s or not WoW.guildBank.loaded[tab] then return nil end
    return 134400, s[2]
end
function GetGuildBankItemLink(tab, slot)
    local t = bankTab(tab)
    local s = t and t.slots[slot]
    if not s or s[4] or not WoW.guildBank.loaded[tab] then return nil end
    return bankLink(s[1], s[3])
end
function GetGuildBankMoney() return WoW.guildBank and WoW.guildBank.money or 0 end
function QueryGuildBankTab(tab) WoW.guildBankQueries[#WoW.guildBankQueries + 1] = tab end
function SetCurrentGuildBankTab() error("the addon must never select a guild bank tab") end
function GetCurrentGuildBankTab() return 1 end

-- The vault: opens through the interaction manager (GUILDBANKFRAME_OPENED
-- never fires on Forever), then the window's own slots update; closes.
Enum.PlayerInteractionType = Enum.PlayerInteractionType or {}
Enum.PlayerInteractionType.GuildBanker = Enum.PlayerInteractionType.GuildBanker or 10
Enum.PlayerInteractionType.Merchant = Enum.PlayerInteractionType.Merchant or 5
function WoW.openBank()
    WoW.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.GuildBanker)
    for i in ipairs(WoW.guildBank and WoW.guildBank.tabs or {}) do WoW.guildBank.loaded[i] = true end
    WoW.fire("GUILDBANKBAGSLOTS_CHANGED")
end
function WoW.closeBank()
    WoW.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.GuildBanker)
end

-- StaticPopup (#189, the banks' consent): StaticPopup_Show keeps what it
-- showed in WoW.popups; WoW.popupAnswer(dialog, yes) clicks Yes or No.
StaticPopupDialogs = rawget(_G, "StaticPopupDialogs") or {}
YES, NO = rawget(_G, "YES") or "Oui", rawget(_G, "NO") or "Non"
CLOSE = rawget(_G, "CLOSE") or "Fermer"
function StaticPopup_Show(which, a1, a2, data)
    local d = StaticPopupDialogs[which]
    if not d then return nil end
    local dialog = { which = which, text = d.text:format(a1 or "", a2 or ""), data = data }
    WoW.popups[#WoW.popups + 1] = dialog
    if d.hasEditBox then            -- GameDialogMixin:GetEditBox (Blizzard_StaticPopup_Game/GameDialog.lua:574)
        local box = CreateFrame("EditBox")
        box.HighlightText = function(self) self._highlighted = self:GetText() end
        dialog.GetEditBox = function() return box end
        dialog.Hide = function() dialog.hidden = true end
        box.GetParent = function() return dialog end
    end
    if d.OnShow then d.OnShow(dialog, data) end
    return dialog
end
function WoW.popupAnswer(dialog, yes)
    local d = StaticPopupDialogs[dialog.which]
    dialog.hidden = true
    if yes then d.OnAccept(dialog, dialog.data) else d.OnCancel(dialog, dialog.data, "clicked") end
end
-- Escape, as StaticPopup_CallEscapeHandler does it on 71427: OnEscape, else
-- OnCancel with "clicked" unless noCancelOnEscape.
function WoW.popupEscape(dialog)
    local d = StaticPopupDialogs[dialog.which]
    dialog.hidden = true
    if d.OnEscape then d.OnEscape(dialog, dialog.data, "clicked")
    elseif d.OnCancel and not d.noCancelOnEscape then d.OnCancel(dialog, dialog.data, "clicked") end
end
function StaticPopup_Hide(which)
    for _, dialog in ipairs(WoW.popups) do
        if dialog.which == which then dialog.hidden = true end
    end
end

local function resetBank()
    WoW.guildBank, WoW.guildBankQueries, WoW.popups = nil, {}, {}
end
table.insert(WoW.onReset, resetBank)
resetBank()
