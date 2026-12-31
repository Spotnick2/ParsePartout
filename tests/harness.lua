-- harness.lua: the addon loader and Parse Partout's test helpers. dofile it
-- after wow_stubs.lua. check / eq / done are WowTestKit's (tests/kit.lua).
-- GlassMail's harness, trimmed.

TOC = "ParsePartout.toc"

-- Every file line of the TOC, in load order (our .lua files and the embedded
-- library's .xml).
function tocLines() return Kit.tocLines(TOC) end

-- Lua files listed in the TOC, in load order.
function tocFiles() return Kit.tocFiles(TOC) end

-- The embedded libraries come from checkouts, not from Libs\ (gitignored,
-- filled by the packager): $LIBGLASS, else ..\LibGlass; $LIBFOREVERRECIPES,
-- else ..\LibForeverRecipes. No checkout fails the run loudly; a silently
-- skipped library would test nothing.
LIBGLASS_XML = "Libs\\LibGlass-1.0\\LibGlass-1.0.xml"
LIBRECIPES_XML = "Libs\\LibForeverRecipes-1.0\\LibForeverRecipes-1.0.xml"
LIBS = {
    [LIBGLASS_XML] = { env = "LIBGLASS", dir = "../LibGlass", xml = "LibGlass-1.0.xml" },
    [LIBRECIPES_XML] = { env = "LIBFOREVERRECIPES", dir = "../LibForeverRecipes", xml = "LibForeverRecipes-1.0.xml" },
}

-- TOC lines the harness doesn't load: a test double stands in for each.
DOUBLES = {
    ["Libs\\ChatThrottleLib\\ChatThrottleLib.lua"] = "ChatThrottleLib (WoW.newCTL, wow_stubs.lua)",
    -- LibStub is the real one, from LibGlass; the minimap's libraries are fakes
    -- (WoW.fakeLibs, wow_stubs.lua), set up once LibGlass has loaded.
    ["Libs\\LibStub\\LibStub.lua"] = "LibStub (LibGlass-1.0's own copy)",
    ["Libs\\CallbackHandler-1.0\\CallbackHandler-1.0.lua"] = "CallbackHandler-1.0 (unused by the fakes)",
    ["Libs\\LibDataBroker-1.1\\LibDataBroker-1.1.lua"] = "LibDataBroker-1.1 (WoW.newLDB, wow_stubs.lua)",
    ["Libs\\LibDBIcon-1.0\\LibDBIcon-1.0.lua"] = "LibDBIcon-1.0 (WoW.newLDBI, wow_stubs.lua)",
}

-- Blizzard's guild window as far as the Annuaire's tab uses it (GuildSpy's
-- test model, from CommunitiesFrame.lua:1078-1135): the side tabs, the list,
-- the two methods it hooks. Any write of a field by the addon fails.
function newCommunitiesFrame()
    local cf = CreateFrame("Frame", "CommunitiesFrame", UIParent)
    cf.CommunitiesList = CreateFrame("Frame", nil, cf)
    local above
    for _, key in ipairs({ "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab", "GuildPreferredPlaySettingsTab" }) do
        cf[key] = CreateFrame("CheckButton", nil, cf)
        cf[key]:Hide()
        -- Anchored as CommunitiesFrame.xml does: the Chat tab on the frame's
        -- right edge, each next one under the one before.
        if above then
            cf[key]:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -20)
        else
            cf[key]:SetPoint("TOPLEFT", cf, "TOPRIGHT", 0, -36)
        end
        above = cf[key]
    end
    cf.guildSelected = true
    cf.displayMode = "ROSTER"
    local modeTab = { CHAT = "ChatTab", ROSTER = "RosterTab", GUILD_BENEFITS = "GuildBenefitsTab", GUILD_INFO = "GuildInfoTab" }
    -- As CommunitiesFrameMixin:UpdateCommunitiesTabs: show the guild's tabs
    -- (only the chat and roster for a community), check the current mode's.
    function cf:UpdateCommunitiesTabs()
        for _, key in ipairs({ "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab" }) do
            self[key]:SetShown(self.guildSelected or key == "ChatTab" or key == "RosterTab")
            self[key]:SetChecked(false)
        end
        self[modeTab[self.displayMode]]:SetChecked(true)
    end
    -- As SetDisplayMode: returns early on the same mode, else updates the tabs.
    function cf:SetDisplayMode(mode)
        if self.displayMode == mode then return end
        rawset(self, "displayMode", mode)
        self:UpdateCommunitiesTabs()
    end
    -- What a tab click does: RightSideTabMixin checks it, then SetDisplayMode;
    -- then the OnClick script's hooks.
    function cf:clickTab(key, mode)
        local t = self[key]
        t:SetChecked(true)
        self:SetDisplayMode(mode)
        local hooks = t:GetScript("OnClick")
        if hooks then hooks(t, "LeftButton", false) end
    end
    -- Another club selected (a community, not the guild).
    function cf:selectClub(isGuild)
        rawset(self, "guildSelected", isGuild)
        self:UpdateCommunitiesTabs()
    end
    local mt = getmetatable(cf)
    setmetatable(cf, { __index = mt.__index, __newindex = function(_, k)
        error("the addon wrote CommunitiesFrame." .. tostring(k), 2)
    end })
    return cf
end

-- A Blizzard frame whose every field the addon may only read: the fields
-- move to a backing table (WoW.backing[w], where Blizzard's own writes go),
-- so any write by the addon fails, an existing key's too. The stub's own
-- state (_-prefixed) is written as before.
local function guard(w, name)
    local fields = {}
    for k, v in pairs(w) do
        if not (type(k) == "string" and k:sub(1, 1) == "_") then fields[k] = v end
    end
    for k in pairs(fields) do rawset(w, k, nil) end
    local index = getmetatable(w).__index
    WoW.backing[w] = fields
    setmetatable(w, {
        __index = function(t, k)
            local v = fields[k]
            if v ~= nil then return v end
            if type(index) == "function" then return index(t, k) end
            return index[k]
        end,
        __newindex = function(t, k, v)
            if type(k) == "string" and k:sub(1, 1) == "_" then rawset(t, k, v); return end
            error("the addon wrote " .. name .. "." .. tostring(k), 2)
        end,
    })
    return fields
end

-- Blizzard's group finder as far as the board's tab uses it
-- (Blizzard_GroupFinder_VanillaStyle, forever 71139: ParentFrame.lua and .xml,
-- WhoList.lua:274; the onglet run's measures): LFGParentFrame (MEDIUM, level
-- 1, 458 x 535), its three side tabs on its right edge, each 2 px under the
-- one before, its three pages (the highest frame under them at level 515),
-- the eye (HIGH 2), Who's search box (HIGH 3), and every path that selects a
-- page, each through the global PanelTemplates_SetTab (so the addon's hook
-- runs). The frame, its tabs and its pages are guarded (above). The addon is
-- loaded unless opts.notLoaded. Returns the frame and its driver:
--   click(n)       a side tab's click (LFGParentFrame_SetActiveTab)
--   nativeOpen(n)  LFGVanilla_ShowFrame: ShowUIPanel (the OnShow selects), then its own selection
--   who()          a /who result: selection 3, Browse left shown (measured)
--   entryUpdate()  LFG_LIST_ACTIVE_ENTRY_UPDATE: Blizzard's UpdateTabs, then the event
--   B              Blizzard's fields (selectedTab, the tabs)
function newLFGParentFrame(opts)
    opts = opts or {}
    local f = CreateFrame("Frame", "LFGParentFrame", UIParent)
    f:SetFrameStrata("MEDIUM")
    f:SetFrameLevel(1)
    f:SetSize(458, 535)
    f._left, f._right, f._top, f._bottom = 20, 478, 700, 165
    local tabs, pages = {}, {}
    local top = 664
    for i, key in ipairs({ "ListingTab", "BrowsingTab", "WhoListingTab" }) do
        local t = CreateFrame("Frame", nil, f, "LargeSideTabButtonTemplate")
        if i == 1 then t:SetPoint("TOPLEFT", f, "TOPRIGHT", 0, -36) else t:SetPoint("TOPLEFT", tabs[i - 1], "BOTTOMLEFT", 0, -2) end
        t._left, t._right, t._top, t._bottom = 478, 533, top, top - 55
        top = top - 57
        f[key], tabs[i] = t, t
    end
    for i, name in ipairs({ "LFGListingFrame", "LFGBrowseFrame", "LFGWhoListFrame" }) do
        pages[i] = CreateFrame("Frame", name, f)
        pages[i]:SetFrameLevel(5)
    end
    local divider = CreateFrame("Frame", nil, pages[1])
    divider:SetFrameLevel(501)
    local deepest = CreateFrame("Frame", nil, CreateFrame("Frame", nil, pages[2]))
    deepest:SetFrameLevel(515)
    local eye = CreateFrame("Frame", "LFGParentFramePortrait", f)
    eye:SetFrameStrata("HIGH")
    eye:SetFrameLevel(2)
    local whoBox = CreateFrame("EditBox", "WhoFrameEditBox", pages[3])
    whoBox:SetFrameStrata("HIGH")
    whoBox:SetFrameLevel(3)
    f.selectedTab = 1
    f:Hide()

    local B = guard(f, "LFGParentFrame")
    for i, t in ipairs(tabs) do guard(t, "LFGParentFrame tab " .. i) end
    for i, p in ipairs(pages) do guard(p, p:GetName() or ("page " .. i)) end

    -- LFGParentFrameMixin:UpdateTabs and LFGParentFrame_SetActiveTab
    -- (ParentFrame.lua:17-25, 62-70).
    local function updateTabs()
        for i, t in ipairs(tabs) do t:SetChecked(B.selectedTab == i) end
    end
    local function setActiveTab(n)
        PanelTemplates_SetTab(f, n)
        for i, p in ipairs(pages) do p:SetShown(i == n) end
        updateTabs()
    end
    f:SetScript("OnShow", function() setActiveTab(B.selectedTab or 1) end)
    if not opts.notLoaded then WoW.loadedAddOns["Blizzard_GroupFinder_VanillaStyle"] = true end

    local fx = { B = B, tabs = tabs, pages = pages, eye = eye, whoBox = whoBox }
    function fx.click(n) setActiveTab(n) end
    function fx.nativeOpen(n)
        ShowUIPanel(f)
        if f:IsShown() then setActiveTab(n or B.selectedTab) end
    end
    function fx.who() PanelTemplates_SetTab(f, 3) end
    function fx.entryUpdate()
        updateTabs()
        WoW.fire("LFG_LIST_ACTIVE_ENTRY_UPDATE")
    end
    return f, fx
end

-- Blizzard's world map as far as the guild's counts use it (#173;
-- Blizzard_MapCanvas, forever 71427): WorldMapFrame, its ScrollContainer and
-- canvas, its accessors, the pins' levels, the map's filter menu through
-- Menu.ModifyMenu, and C_Map over `maps`: { [id] = { name, parent, rect =
-- { [shown] = { left, right, top, bottom } } } } and `areas` { [id] = name }.
-- The frames are guarded. Returns the frame and its driver:
--   go(id) the map shown; zoom(s) the canvas's scale; size(w, h) the canvas's
--   size; room(w) the map area's width; focus the canvas has the mouse;
--   menu() the filter menu opened: its items
function newWorldMapFrame(maps, areas)
    local f = CreateFrame("Frame", "WorldMapFrame", UIParent)
    f:Hide()
    local container = CreateFrame("ScrollFrame", nil, f)
    local canvas = CreateFrame("Frame", nil, container)
    container:SetSize(1000, 660)
    canvas:SetSize(1002, 668)
    local fx = { id = 947, scale = 1, focus = false, container = container, canvas = canvas }
    function f:GetMapID() return fx.id end
    function f:GetCanvas() return canvas end
    function f:GetCanvasContainer() return container end
    function f:GetCanvasScale() return fx.scale end
    function f:IsCanvasMouseFocus() return fx.focus end
    local levels = { GetFrameLevelStart = function(_, kind)
        assert(kind == "PIN_FRAME_LEVEL_MAP_HIGHLIGHT", kind)
        return 2100
    end }
    function f:GetPinFrameLevelsManager() return levels end
    guard(f, "WorldMapFrame")
    guard(container, "the map's container")
    guard(canvas, "the map's canvas")
    function fx.go(id) fx.id = id end
    function fx.zoom(s) fx.scale = s end
    function fx.size(w, h) canvas:SetSize(w, h) end
    function fx.room(w) container:SetSize(w, w * 0.66) end

    C_Map = rawget(_G, "C_Map") or {}
    C_Map.GetMapInfo = function(id)
        local m = maps[id]
        return m and { mapID = id, name = m.name, parentMapID = m.parent or 0 } or nil
    end
    C_Map.GetAreaInfo = function(id) return areas[id] end
    C_Map.GetMapRectOnMap = function(id, shown)
        local r = maps[id] and maps[id].rect and maps[id].rect[shown]
        if r then return r[1], r[2], r[3], r[4] end
    end

    local modifiers = {}
    fx.modifiers = modifiers
    Menu = { ModifyMenu = function(tag, fn) modifiers[#modifiers + 1] = { tag = tag, fn = fn } end }
    function fx.menu()
        local root = WoW.menuRoot()
        for _, m in ipairs(modifiers) do
            if m.tag == "MENU_WORLD_MAP_TRACKING" then m.fn(f, root, {}) end
        end
        return root.items
    end
    return f, fx
end

-- Blizzard's Social window as far as the core invites' tab uses it
-- (Blizzard_SocialUI, forever 71309: SocialUI.lua, SocialUI.xml,
-- SocialUITemplates.lua; the social run, M5): SocialUIFrame (410 x 675), its
-- BattleNetBar, its content frames at level 7, its side tabs from a pool (55
-- high, the first at TOPRIGHT (0, -122), each next 3 px under the previous),
-- rebuilt at every Reset() (the show, SOCIAL_UI_SYSTEM_STATUS_UPDATED, the
-- FeatureAvailabilityChanged callback), a released button reused by the next
-- acquire with its OnClick kept; its callback registry (RegisterCallback,
-- TriggerEvent) and ToggleSocialUI. The frame and its tabs are guarded.
-- Returns the frame and its driver:
--   click(i)        the i-th pooled tab's click (SelectTab)
--   setCount(n)     how many tabs the next Reset() makes
--   feature()       a feature's availability changed: Reset(), then the callback
--   status()        SOCIAL_UI_SYSTEM_STATUS_UPDATED: Reset(), then the event
--   openTo(type)    SocialUIControl.OpenToTab: OpenToTabRequested
--   tabs()          the pooled tabs now
function newSocialUIFrame(opts)
    opts = opts or {}
    local f = CreateFrame("Frame", "SocialUIFrame", UIParent)
    f:SetFrameStrata("MEDIUM")
    f:SetFrameLevel(1)
    f:SetSize(410, 675)
    f.BattleNetBar = CreateFrame("Frame", nil, f)
    for _, key in ipairs({ "FriendsList", "RaidFrame" }) do
        f[key] = CreateFrame("Frame", nil, f)
        f[key]:SetFrameLevel(7)
    end
    f.Event = { FeatureAvailabilityChanged = "FeatureAvailabilityChanged", OpenToTabRequested = "OpenToTabRequested",
                OpenToTabAndSideWindowRequested = "OpenToTabAndSideWindowRequested" }
    local callbacks = {}
    function f:RegisterCallback(event, fn, owner)
        callbacks[event] = callbacks[event] or {}
        table.insert(callbacks[event], { fn = fn, owner = owner })
    end
    function f:TriggerEvent(event, ...)
        for _, c in ipairs(callbacks[event] or {}) do c.fn(c.owner, ...) end
    end
    local active, spare, made = {}, {}, {}
    local count = opts.tabs or 4
    local B
    function f:EnumerateTabs()
        local i = 0
        return function()
            i = i + 1
            return active[i]
        end
    end
    -- RefreshTabStates: the selected tab alone is checked.
    local function states()
        for _, t in ipairs(active) do t:SetChecked(t.tabData.tabType == f.selectedTab) end
    end
    local function reset()
        for _, t in ipairs(active) do
            t:Hide()
            spare[#spare + 1] = t
        end
        active = {}
        for i = 1, count do
            local t = table.remove(spare, 1)
            if not t then
                t = CreateFrame("Button", nil, f, "LargeSideTabButtonTemplate")
                t:SetSize(43, 55)
                t:SetScript("OnClick", function(self) rawset(f, "selectedTab", self._index); states() end)
                made[#made + 1] = t
                guard(t, "SocialUIFrame tab " .. #made)
            end
            t._index = i
            rawset(t, "tabData", { tabType = i })
            t:ClearAllPoints()
            if i == 1 then t:SetPoint("TOPLEFT", f, "TOPRIGHT", 0, -122) else t:SetPoint("TOPLEFT", active[i - 1], "BOTTOMLEFT", 0, -3) end
            t:Show()
            active[i] = t
        end
        states()
    end
    f.selectedTab = 1
    f:SetScript("OnShow", function() reset() end)
    f:Hide()
    WoW.loadedAddOns["Blizzard_SocialUI"] = true
    B = guard(f, "SocialUIFrame")
    _G.ToggleSocialUI = function()
        if f:IsShown() then HideUIPanel(f) else ShowUIPanel(f) end
    end

    local fx = { B = B }
    function fx.click(i)
        local t = active[i]
        t._scripts.OnClick(t, "LeftButton")
    end
    function fx.setCount(n) count = n end
    function fx.feature()
        reset()
        f:TriggerEvent("FeatureAvailabilityChanged")
    end
    function fx.status()
        reset()
        WoW.fire("SOCIAL_UI_SYSTEM_STATUS_UPDATED")
    end
    function fx.openTo(tabType) f:TriggerEvent("OpenToTabRequested", tabType) end
    function fx.tabs() return active end
    return f, fx
end

-- Blizzard's profession window as far as the crafters' tab uses it
-- (Blizzard_Professions, forever 71139: ProfessionsFrame.xml; the artisans
-- runs #645 and #647): ProfessionsFrame (MEDIUM, 673 x 594), the overview
-- tab on its right edge 60 px down, three profession tabs each 2 px under
-- the one before (Alchimie, Herboristerie, Cuisine), the crafting page (its
-- RankBar, HIGH) and the book page (its five status bars, HIGH), the highest
-- frame under them at level 608, the PortraitContainer at 620. The frame,
-- its tabs and its pages are guarded. Returns the frame and its driver:
--   open(line)   ShowUIPanel; a profession's crafting page (line) or the book
--   click(i)     a native tab's click: Blizzard's selection, then the tab's
--                OnMouseUp (the pointer on it), as the client runs them
--   close()      HideUIPanel
--   B            Blizzard's fields (selectedSkillLine, the tabs, the pages)
--   tabs, bars
function newProfessionsFrame(opts)
    opts = opts or {}
    local f = CreateFrame("Frame", "ProfessionsFrame", UIParent)
    f:SetFrameStrata("MEDIUM")
    f:SetFrameLevel(1)
    f:SetSize(673, 594)
    f._left, f._right, f._top, f._bottom = 20, 693, 700, 106
    local pc = CreateFrame("Frame", nil, f)
    pc:SetFrameLevel(620)
    f.PortraitContainer = pc
    local tabs, top = {}, 640
    local lines = { false, 171, 182, 185 }
    for i, key in ipairs({ "ProfessionsOverviewTab", "Professions1Tab", "Professions2Tab", "Professions3Tab" }) do
        local t = CreateFrame("Frame", nil, f, "LargeSideTabButtonTemplate")
        if i == 1 then t:SetPoint("TOPLEFT", f, "TOPRIGHT", 0, -60) else t:SetPoint("TOPLEFT", tabs[i - 1], "BOTTOMLEFT", 0, -2) end
        t._left, t._right, t._top, t._bottom = 693, 748, top, top - 55
        top = top - 57
        if lines[i] then t.skillLine = lines[i] end
        f[key], tabs[i] = t, t
    end
    local crafting = CreateFrame("Frame", nil, f)
    crafting:SetFrameLevel(5)
    local rank = CreateFrame("StatusBar", nil, crafting)
    rank:SetFrameStrata("HIGH")
    rank:SetFrameLevel(12)
    rank.Border = WoW.newWidget("Texture", rank)
    crafting.RankBar = rank
    local deepest = CreateFrame("Frame", nil, CreateFrame("Frame", nil, crafting))
    deepest:SetFrameLevel(608)
    local book = CreateFrame("Frame", nil, f)
    book:SetFrameLevel(5)
    local content = CreateFrame("Frame", nil, book)
    book.ProfessionsContentFrame = content
    local bars = { rank }
    for _, key in ipairs({ "PrimaryProfession1", "PrimaryProfession2", "SecondaryProfession1", "SecondaryProfession2",
                           "SecondaryProfession3" }) do
        local holder = CreateFrame("Frame", nil, content)
        local bar = CreateFrame("StatusBar", nil, holder)
        bar:SetFrameStrata("HIGH")
        bar:SetFrameLevel(20)
        bar.Border = WoW.newWidget("Texture", bar)
        holder.StatusBar = bar
        content[key] = holder
        bars[#bars + 1] = bar
    end
    f.CraftingPage, f.BookPage = crafting, book
    f.selectedSkillLine = nil
    crafting:Hide()
    book:Hide()
    f:Hide()

    local B = guard(f, "ProfessionsFrame")
    for i, t in ipairs(tabs) do guard(t, "ProfessionsFrame tab " .. i) end
    guard(crafting, "CraftingPage")
    guard(book, "BookPage")

    -- ProfessionsFrameMixin's selection (ProfessionsFrame.lua): the page, then
    -- the tabs' checkmarks (RightTabSelected).
    local function select(line)
        B.selectedSkillLine = line or nil
        crafting:SetShown(line ~= nil)
        book:SetShown(line == nil)
        for _, t in ipairs(tabs) do
            t:SetChecked((line == nil and t == tabs[1]) or (line ~= nil and t.skillLine == line))
        end
    end
    if not opts.notLoaded then WoW.loadedAddOns["Blizzard_Professions"] = true end

    local fx = { B = B, tabs = tabs, bars = bars, crafting = crafting, book = book }
    function fx.open(line)
        ShowUIPanel(f)
        if f:IsShown() then select(line) end
    end
    function fx.click(i)
        local t = tabs[i]
        select(t.skillLine)
        t._mouseOver = true
        local up = t:GetScript("OnMouseUp")
        if up then up(t, "LeftButton") end
        t._mouseOver = nil
    end
    function fx.close() HideUIPanel(f) end
    return f, fx
end

function libRoot(line)
    local L = LIBS[line]
    local root = (os.getenv(L.env) or L.dir):gsub("\\", "/"):gsub("/$", "")
    local f = io.open(root .. "/" .. L.xml, "rb")
    if not f then
        error(L.xml .. " checkout not found at " .. root .. ": clone it there or set " .. L.env, 0)
    end
    f:close()
    return root
end
function libGlassRoot() return libRoot(LIBGLASS_XML) end

-- The Lua files a library's XML loads, as paths, in order.
function libScripts(line)
    local L, root = LIBS[line], libRoot(line)
    local f = assert(io.open(root .. "/" .. L.xml, "rb"))
    local xml = f:read("*a"):gsub("<!%-%-.-%-%->", "")   -- listed in a comment is not loaded
    f:close()
    local files = {}
    for file in xml:gmatch('<Script%s+file="([^"]+)"') do
        local path = root .. "/" .. file:gsub("\\", "/")
        local src = io.open(path, "rb")
        if not src then error(L.xml .. " at " .. root .. " is missing " .. file, 0) end
        src:close()
        files[#files + 1] = path
    end
    if #files == 0 then error(L.xml .. " at " .. root .. " lists no Script files", 0) end
    return files
end

-- Load the addon the way the client does: every TOC file with (name, ns), the
-- library's XML expanded in place, then ADDON_LOADED, PLAYER_LOGIN,
-- PLAYER_ENTERING_WORLD (initial login).
-- opts.db: the saved settings. opts.plugins: the raid helpers and the raid
-- invites turned on, off by default since #291.
function loadAddon(opts)
    opts = opts or {}
    local ns = {}
    for _, line in ipairs(tocLines()) do
        local files = { line }
        if DOUBLES[line] then
            files = {}
        elseif LIBS[line] then
            files = libScripts(line)
        elseif not line:match("%.lua$") then
            error("the harness can't load TOC line " .. line, 0)
        end
        for _, file in ipairs(files) do
            assert(loadfile((file:gsub("\\", "/"))))("ParsePartout", ns)
        end
        if line == LIBGLASS_XML then WoW.fakeLibs(LibStub) end
    end
    if opts.db then ParsePartoutDB = opts.db end
    WoW.fire("ADDON_LOADED", "ParsePartout")
    -- Once loaded: a saved table before it would read as an update (What's new).
    if opts.plugins then ParsePartoutDB.raidHelpers, ParsePartoutDB.coreInvite = true, true end
    WoW.fire("PLAYER_LOGIN")
    WoW.fire("PLAYER_ENTERING_WORLD", opts.initialLogin ~= false, false)
    WoW.tick()
    return ParsePartout
end

-- ForeverProbe, the probe host (..\ForeverProbe, or $FOREVERPROBE), loaded
-- into these stubs the way the client does: every TOC file with (name, ns),
-- then its ADDON_LOADED. GlassMail's loader. It is private and local, so CI
-- sets FOREVERPROBE_OPTIONAL=1 and a probe test exits as SKIPPED there;
-- locally a missing checkout is an error, never a silent skip.
function loadForeverProbe()
    local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
    local toc = io.open(root .. "/ForeverProbe.toc", "rb")
    if not toc then
        if os.getenv("FOREVERPROBE_OPTIONAL") == "1" then
            io.write("SKIPPED: ForeverProbe isn't here (private, local only); the probe tests run locally\n")
            os.exit(0)
        end
        error("ForeverProbe checkout not found at " .. root .. ": clone it there or set FOREVERPROBE", 0)
    end
    local files = {}
    for line in toc:read("*a"):gmatch("[^\r\n]+") do
        if line:match("%.lua$") and not line:match("^#") then files[#files + 1] = root .. "/" .. line end
    end
    toc:close()
    for _, file in ipairs(files) do assert(loadfile(file))("ForeverProbe", {}) end
    WoW.fire("ADDON_LOADED", "ForeverProbe")
    return ForeverProbe
end

-- PartoutProbe (Tools\PartoutProbe), after the host: its TOC's files with
-- ("PartoutProbe", ns), then its ADDON_LOADED. Returns its test seam.
function loadPartoutProbe()
    local dir = "Tools/PartoutProbe/"
    local toc = assert(io.open(dir .. "PartoutProbe.toc", "rb"))
    local ns = {}
    for line in toc:read("*a"):gmatch("[^\r\n]+") do
        if line:match("%.lua$") and not line:match("^#") then assert(loadfile(dir .. line))("PartoutProbe", ns) end
    end
    toc:close()
    WoW.fire("ADDON_LOADED", "PartoutProbe")
    return ns._test
end

-- Pure modules (Wire, Version, Directory) are loaded with every global but a
-- few Lua builtins forbidden, reads AND writes (except the addon's own table):
-- "pure" is then enforced, not claimed. GuildSpy's harness.
local PURE_ALLOWED = { "math", "string", "table", "type", "setmetatable", "error", "tostring",
                       "tonumber", "next", "ipairs", "pairs", "assert", "select" }
function newPureEnv()
    local env = {}
    for _, k in ipairs(PURE_ALLOWED) do env[k] = _G[k] end
    return setmetatable(env, {
        __index = function(_, k)
            if k == "ParsePartout" then return nil end   -- the file's own `X = X or {}`
            error("a pure file read the global '" .. tostring(k) .. "'", 2)
        end,
        __newindex = function(t, k, v)
            if k ~= "ParsePartout" then error("a pure file wrote the global '" .. tostring(k) .. "'", 2) end
            rawset(t, k, v)
        end,
    })
end

-- Loads pure files into one forbidden-globals environment; returns its ParsePartout.
function loadPure(...)
    local env = newPureEnv()
    for i = 1, select("#", ...) do
        local chunk = assert(loadfile(select(i, ...)))
        setfenv(chunk, env)
        chunk("ParsePartout", {})
    end
    return env.ParsePartout
end

-- Chat lines printed since the last call.
local seenChat = 0
function newChat()
    local lines = {}
    for i = seenChat + 1, #WoW.chat do lines[#lines + 1] = WoW.chat[i] end
    seenChat = #WoW.chat
    return lines
end

function chatHas(pattern)
    for _, line in ipairs(WoW.chat) do
        if line:find(pattern) then return true end
    end
    return false
end
