-- SocialTab.lua: the host of our side tabs on Blizzard's Social window,
-- SocialUIFrame (#171, docs/QUICK-JOIN.md section 3). Taken out of the raid
-- invites' CoreInviteTab.lua (#107, docs/CORE-INVITE.md section 5) so that two
-- tabs of ours share the slots under Blizzard's, with one page open at a time.
-- Measured on 71309 (docs/FOREVER-PROBE.md, the social procedure, M5):
--   - the side tabs are a pool rebuilt at every Reset() (the window's show,
--     SOCIAL_UI_SYSTEM_STATUS_UPDATED, the FeatureAvailabilityChanged
--     callback); the first hangs at the window's TOPRIGHT (0, -122), each next
--     one 3 px under the previous. Ours are our own LargeSideTabButtonTemplate
--     in the slots under the last pooled tab, placed again a frame after each
--     rebuild;
--   - a page is ours, over the content frames' rect (BattleNetBar's
--     bottom-left (0, 5) to the window's bottom-right (-2, 2)), one level
--     above the highest content frame; the window's tabs stay clickable;
--   - it closes on any pooled tab's click (the selected one included, which
--     Blizzard's SelectTab ignores: a HookScript on each pooled button, once
--     per button), on OpenToTabRequested and OpenToTabAndSideWindowRequested
--     (the Raid key, /raidinfo), on the window's hide, on our other tab, and
--     when its feature no longer wants its tab;
--   - nothing written in the taint log while Blizzard's Raid page was used
--     under ours.
-- Never a field of Blizzard's frames, never a hook on their methods:
-- HookScript, the window's callback registry (RegisterCallback, as
-- EventRegistry) and our own frames.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local L = function(...) return PP.L(...) end
local Social = {}
PP.SocialTab = Social

Social.ADDON = "Blizzard_SocialUI"
Social.TEMPLATE = "LargeSideTabButtonTemplate"
Social.SLOT_Y, Social.SLOT_GAP = -122, 3          -- SocialUI.lua's SetUpNewTab (71309)
Social.CONTENT = { "FriendsList", "RecentAlliesList", "QuickJoinFrame", "FriendRequestsList", "RecruitAFriendFrame",
                   "RaidFrame" }
Social.MAX_LEVEL = 9000
Social.WALK_DEPTH = 8
Social.BG = { 0.06, 0.05, 0.04, 1 }
-- A tab's count, as SocialUITabMixin's: centred under the icon, which it lifts; 2 px higher, off the selected tab's border.
Social.COUNT_FONT, Social.COUNT_Y, Social.LIFT = "GameFontHighlightSmall", 8, 5
Social.DIM = 0.6            -- our own icon on a tab not selected (Blizzard's have a second, duller atlas)

local entries = {}          -- what Add was given, by order; each gets its `tab` and `page` when built
local attached = false
local hooked = setmetatable({}, { __mode = "k" })
local frame

local function window()
    local f = rawget(_G, "SocialUIFrame")
    return type(f) == "table" and f or nil
end

local function pooled(f)
    local list = {}
    pcall(function() for t in f:EnumerateTabs() do list[#list + 1] = t end end)
    return list
end

-- The offset of the slot under n tabs `h` high.
function Social.SlotY(n, h) return Social.SLOT_Y - n * (h + Social.SLOT_GAP) end

local function topLevel(f)
    local best = 0
    local function walk(fr, depth)
        local lvl = fr:GetFrameLevel()
        if type(lvl) == "number" and lvl > best then best = lvl end
        if depth < Social.WALK_DEPTH then for _, c in ipairs({ fr:GetChildren() }) do walk(c, depth + 1) end end
    end
    for _, key in ipairs(Social.CONTENT) do
        local c = f[key]
        if type(c) == "table" and c.GetFrameLevel then walk(c, 0) end
    end
    return best
end

-- A tab of ours selected or not, its icon with it.
local function check(e, on)
    e.tab:SetChecked(on)
    if not e.tab.activeAtlas then
        local v = on and 1 or Social.DIM
        e.tab.Icon:SetVertexColor(v, v, v)
    end
end

-- Blizzard's own tabs: none looks selected under a page of ours; the window's
-- selected one again without it, as its RefreshTabStates does. SetChecked
-- writes no field.
local function natives(restore)
    local f = window()
    if not f then return end
    for _, t in ipairs(pooled(f)) do
        local data = t.tabData
        if t.SetChecked then
            t:SetChecked(restore and type(data) == "table" and data.tabType ~= nil and data.tabType == f.selectedTab or false)
        end
    end
end

-- Whether a page was open.
local function close(e)
    local was = e.page ~= nil and e.page:IsShown()
    if was then e.page:Hide() end
    if e.tab then check(e, false) end
    return was
end

-- An entry's count on its tab, none at 0.
function Social.Count(e, n)
    if not e.count then return end
    e.count:SetText(n > 99 and "99+" or tostring(n))
    e.count:SetShown(n > 0)
    local x, y = e.tab:GetFinalIconAnchorOffsets()
    e.tab.Icon:SetPoint("CENTER", x, y)
end

-- The window shown, rebuilt or gone: the features that listen while it shows.
local function tell()
    for _, e in ipairs(entries) do if e.window then e.window() end end
end

-- Whichever page of ours is open.
function Social.Hide()
    local was = false
    for _, e in ipairs(entries) do was = close(e) or was end
    if was then natives(true) end
end

local function hookPooled(list)
    for _, t in ipairs(list) do
        if not hooked[t] then
            hooked[t] = true
            t:HookScript("OnClick", Social.Hide)
        end
    end
end

-- The tab and the page's shell, then the feature's own drawing on it. A
-- client without the template: recorded once, that tab never offered.
local function build(e, f)
    local t, templated = API.SafeFrame("Frame", f, Social.TEMPLATE, "Icon")
    if not templated then
        e.failed = true
        if t then t:Hide() end
        API.Fail(e.key .. " tab", API.Text("COREINV_TAB_TEMPLATE"))
        return
    end
    local ct = e.atlas and rawget(_G, "C_Texture")
    if type(ct) == "table" and ct.GetAtlasInfo and ct.GetAtlasInfo(e.atlas) then
        -- The template's SetChecked swaps them.
        t.activeAtlas = e.atlas
        t.inactiveAtlas = ct.GetAtlasInfo(e.atlas .. "-inactive") and e.atlas .. "-inactive" or e.atlas
    else
        t.Icon:SetTexture(e.icon)
        t.Icon:SetSize(33, 33)
    end
    if e.counted then
        local x, y = t:GetIconAnchorOffsetsForTabArt()
        e.count = t:CreateFontString(nil, "OVERLAY", Social.COUNT_FONT)
        e.count:SetPoint("BOTTOM", x, Social.COUNT_Y)
        e.count:Hide()
        t.GetFinalIconAnchorOffsets = function() return x, y + (e.count:IsShown() and Social.LIFT or 0) end
    end
    t:SetCustomOnMouseUpHandler(function(_, b, upInside)
        if b == "LeftButton" and upInside then Social.Show(e) end
    end)
    t:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(type(e.tip) == "function" and e.tip() or L(e.tip))
        GameTooltip:Show()
    end)
    t:HookScript("OnLeave", function() GameTooltip:Hide() end)
    t:Hide()

    local page = CreateFrame("Frame", nil, f)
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
    page.bg:SetColorTexture(unpack(Social.BG))
    e.tab, e.page = t, page
    check(e, false)         -- the template starts selected
    e.build(page)
end

local function placeSoon() C_Timer.After(0, Social.Place) end

-- The window's hooks once, then each tab not built yet; false without a window.
local function attach()
    local f = window()
    if not f then return false end
    if not attached then
        attached = true
        f:HookScript("OnShow", placeSoon)
        f:HookScript("OnHide", function()
            Social.Hide()
            tell()
        end)
        local ev = type(f.Event) == "table" and f.Event or {}
        local function on(name, fn)
            local ok, err = pcall(f.RegisterCallback, f, ev[name] or name, fn, Social)
            if not ok then API.Fail("social " .. name, err) end
        end
        on("FeatureAvailabilityChanged", placeSoon)
        on("OpenToTabRequested", function() Social.Hide() end)
        on("OpenToTabAndSideWindowRequested", function() Social.Hide() end)
    end
    for _, e in ipairs(entries) do
        if not e.tab and not e.failed then build(e, f) end
    end
    return true
end

-- Our tabs under the last pooled one, in order, those whose feature wants one
-- now; the others gone, and their page with them.
function Social.Place()
    if not attach() then return end
    local f = window()
    local list = pooled(f)
    hookPooled(list)
    local slot, closed, open = #list, false, false
    for _, e in ipairs(entries) do
        if e.tab and e.shown() then
            local h = (list[1] and list[1]:GetHeight()) or e.tab:GetHeight() or 0
            e.tab:ClearAllPoints()
            e.tab:SetPoint("TOPLEFT", f, "TOPRIGHT", 0, Social.SlotY(slot, h))
            e.tab:Show()
            slot = slot + 1
            open = open or e.page:IsShown()
        elseif e.tab then
            e.tab:Hide()
            closed = close(e) or closed
        end
    end
    if open or closed then natives(not open) end       -- a rebuild selected Blizzard's again
    tell()
end

-- An entry's page, over Blizzard's content and instead of our other one;
-- false when it can't show now.
function Social.Show(e)
    local f = window()
    if not (f and e.page and f:IsShown() and e.shown()) then return false end
    Social.Hide()
    local ok, top = pcall(topLevel, f)
    e.page:SetFrameLevel(math.min((ok and top or 500) + 1, Social.MAX_LEVEL))
    e.page:Show()
    natives(false)
    check(e, true)
    e.draw()
    return true
end

-- From a slash command: the Social window (opened when shut, out of combat),
-- then the entry's page a frame later, once Blizzard's own OnShow selected its
-- tab. Prints why not; true when on its way.
function Social.Open(e)
    if not e.shown() then return false end
    Social.Place()
    if not e.page then API.Print(L("COREINV_NO_WINDOW")); return false end
    if window():IsShown() then return Social.Show(e) end
    if API.InCombat() then API.Print(L("COREINV_NO_COMBAT")); return false end
    local ok, err = pcall(rawget(_G, "ToggleSocialUI"))
    if not ok then
        API.Fail(e.key .. " open", err)
        API.Print(L("COREINV_NO_WINDOW"))
        return false
    end
    C_Timer.After(0, function() Social.Show(e) end)
    return true
end

-- A feature's tab: { key (its failures' name), order (from the top), icon,
-- tip (a Locale key, or a function giving the text), build(page), shown(),
-- draw() }, and if it wants them: atlas (the client's icon, its "-inactive"
-- one when not selected, else `icon`), counted (Social.Count), window() (called at every
-- placement and when the window hides). Placed at once when the window is
-- there. Returns the entry: its `tab` and `page` once built.
function Social.Add(e)
    entries[#entries + 1] = e
    table.sort(entries, function(a, b) return a.order < b.order end)
    if not frame then
        frame = CreateFrame("Frame")
        frame:SetScript("OnEvent", function(_, event, name)
            if event ~= "ADDON_LOADED" then
                placeSoon()
            elseif name == Social.ADDON then
                Social.Place()
            end
        end)
        -- The second is Blizzard's Quick Join turned on or off: its own view
        -- passes it on, but isn't there while the client says unsupported (M17).
        API.RegisterEvents(frame, { "SOCIAL_UI_SYSTEM_STATUS_UPDATED", "SOCIAL_UI_SOCIAL_QUEUE_SYSTEM_STATUS_UPDATED", "ADDON_LOADED" })
    end
    Social.Place()
    return e
end
