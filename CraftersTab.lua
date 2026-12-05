-- CraftersTab.lua: the guild crafters' side tab, page and drawer in the
-- profession window, ProfessionsFrame (#8, docs/CRAFTERS.md section 6).
-- Measured on 71139 (docs/FOREVER-PROBE.md, the artisans runs #645 and #647):
--   - the tab is our own LargeSideTabButtonTemplate, 2 px under the lowest
--     shown side tab OF THE CHAIN (whose anchors lead to the overview tab:
--     AltStable's hangs under the last profession tab; WhatsTraining's "?"
--     hangs from the window's edge, so our drawer carries it on its own);
--   - the page covers Blizzard's pages and never hides them: a child of the
--     window, one level above the highest frame under its pages, under the
--     window's PortraitContainer, mouse and wheel on; the rank bars are HIGH,
--     so a cover of ours goes over each (WhatsTraining's recipe, MIT);
--   - a native tab's click (OnMouseUp, Blizzard's own test), either page's
--     OnShow, TRADE_SKILL_SHOW / CLOSE (a profession opened by a spell, a
--     link, Esc), SKILL_LINES_CHANGED and WhatsTraining's page's OnShow each
--     close our page;
--   - the drawer opens when a row is picked and slides out of the window's
--     right edge, the side tabs riding its outer edge (the window, the
--     drawer, the tabs: Skilled's docking, the owner's ask on #82): each side
--     tab hung beside the window's right edge is hung beside the drawer's,
--     its points' shape and offsets kept (AltStable's Carry, #607), and put
--     back when it shuts. When another addon's drawer holds them (AltStable's
--     or Skilled's: the overview tab no longer hangs on the window), they stay,
--     and ours hangs on the tab column's outer edge (Codex F3).
-- Never a field of Blizzard's frames, never a hook on their methods (the
-- taint log): HookScript, events and method calls only.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local L = function(...) return PP.L(...) end
local CraftersTab = {}
PP.CraftersTab = CraftersTab

CraftersTab.ADDON = "Blizzard_Professions"
CraftersTab.ICON = "Interface\\AddOns\\ParsePartout\\Media\\Logo"
CraftersTab.TEMPLATE = "LargeSideTabButtonTemplate"
CraftersTab.NATIVE = { "ProfessionsOverviewTab", "Professions1Tab", "Professions2Tab", "Professions3Tab",
                       "Professions4Tab", "Professions5Tab", "Professions6Tab", "Professions7Tab" }
CraftersTab.PAGES = { "CraftingPage", "BookPage" }
-- Another addon's page in this window: ours closes when it shows (run #647).
CraftersTab.OTHER_PAGES = { "WhatsTrainingCraftingPage" }
CraftersTab.EVENTS = { "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "SKILL_LINES_CHANGED" }
CraftersTab.PAGE = { left = 2, top = -21, right = -2, bottom = 2 }
CraftersTab.LEVEL = 608          -- the highest level under Blizzard's pages (run #645), when the walk fails
CraftersTab.MAX_LEVEL = 9000
CraftersTab.WALK_DEPTH = 8
CraftersTab.TAB_EDGE = 8         -- px: a side tab's left edge this close to the column's
CraftersTab.DRAWER_W = 330
CraftersTab.SLIDE = 0.2          -- s: the drawer's slide (AltStable's dock.TIME, the windows' own)
CraftersTab.BG = { 0.07, 0.06, 0.05, 1 }       -- the page and the covers, under the art
-- The window's portrait corner our background leaves alone: the
-- PortraitContainer is 62x62 at (-5, 7) of the window
-- (SharedUIPanelTemplates.xml:581), the page at (2, -21), so the portrait
-- reaches 55 px right and 34 px down into the page; 2 px to spare. Blizzard's
-- pages are above the portrait's level too (no gap to slip ours under:
-- Codex on #82), but paint nothing there.
CraftersTab.PORTRAIT = { w = 57, h = 36 }

local tab, page, drawer, clip
local covers = {}
local hooked = false
local hookedOther = setmetatable({}, { __mode = "k" })
local carried                   -- region -> its points, the side tabs hung on our drawer
local slideX, closing           -- the drawer's offset in its clip frame; sliding in
local runner = CreateFrame("Frame")
local listeners = {}
local events = CreateFrame("Frame")

-- fn(what): "shown", "hidden", "drawer" (the drawer opened or shut).
function CraftersTab.OnChange(fn) listeners[#listeners + 1] = fn end
local function notify(what)
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn, what)
        if not ok then API.Fail("crafters tab " .. what, err) end
    end
end

local function window()
    local f = rawget(_G, "ProfessionsFrame")
    return type(f) == "table" and f or nil
end
CraftersTab.Window = window

-- The tab can show: the switch on, in Parse Partout.
local function available() return PP.CraftersLive.On() and PP.Roster.Home() end

function CraftersTab.IsShown() return page ~= nil and page:IsVisible() end
function CraftersTab.Page() return page end
function CraftersTab.Drawer() return drawer end
function CraftersTab.DrawerShown() return clip ~= nil and clip:IsShown() and not closing end

--------------------------------------------------------------------------------
-- The page's level and the covers
--------------------------------------------------------------------------------

-- The highest frame level under Blizzard's two pages (measured 608).
local function topLevel(f)
    local best = 0
    local function walk(fr, depth)
        local lvl = fr:GetFrameLevel()
        if type(lvl) == "number" and lvl > best then best = lvl end
        if depth < CraftersTab.WALK_DEPTH then
            for _, c in ipairs({ fr:GetChildren() }) do walk(c, depth + 1) end
        end
    end
    for _, key in ipairs(CraftersTab.PAGES) do
        local p = f[key]
        if type(p) == "table" then walk(p, 0) end
    end
    return best
end

-- Above Blizzard's pages and above another addon's page shown in the window
-- (WhatsTraining's: its page at its PortraitContainer's level - 10, run #647),
-- never above the PortraitContainer: the portrait and the title stay on top.
-- WhatsTraining's list sits higher still; it closes its page only on the
-- native tabs and its own, which only it can fix (fusionpit/WhatsTraining#81).
function CraftersTab.LevelFor(f)
    local ok, top = pcall(topLevel, f)
    local pages = (ok and top > 0) and top or CraftersTab.LEVEL
    local level = pages + 1
    for _, name in ipairs(CraftersTab.OTHER_PAGES) do
        local other = rawget(_G, name)
        if type(other) == "table" and other.IsShown and other:IsShown() then
            local lvl = other:GetFrameLevel()
            if type(lvl) == "number" and lvl + 1 > level then level = lvl + 1 end
        end
    end
    local pc = f.PortraitContainer
    local cap = type(pc) == "table" and pc.GetFrameLevel and pc:GetFrameLevel()
    if type(cap) == "number" and level >= cap and cap - 1 > pages then level = cap - 1 end
    return math.min(level, CraftersTab.MAX_LEVEL)
end

-- The rank bars, HIGH strata (the crafting page's RankBar, the overview's
-- five status bars): no level of our page covers them (run #645).
local function barsOf(f)
    local bars = {}
    local rank = f.CraftingPage and f.CraftingPage.RankBar
    if rank then bars[#bars + 1] = rank end
    local content = f.BookPage and f.BookPage.ProfessionsContentFrame
    for _, key in ipairs({ "PrimaryProfession1", "PrimaryProfession2", "SecondaryProfession1",
                           "SecondaryProfession2", "SecondaryProfession3" }) do
        local bar = content and content[key] and content[key].StatusBar
        if bar then bars[#bars + 1] = bar end
    end
    return bars
end

-- One frame of ours over each bar, children of the page (they show and hide
-- with it): HIGH, the bar's level + 10, on its border with 2 px to spare,
-- clipped, painted like the page, mouse on (WhatsTraining's recipe, run #647).
local function makeCovers(f)
    for _, bar in ipairs(barsOf(f)) do
        local edge = bar.Border or bar
        local cover = CreateFrame("Frame", nil, page)
        cover:SetPoint("TOPLEFT", edge, "TOPLEFT", -2, 2)
        cover:SetPoint("BOTTOMRIGHT", edge, "BOTTOMRIGHT", 2, -2)
        cover:SetFrameStrata("HIGH")
        cover:SetClipsChildren(true)
        cover:EnableMouse(true)
        local t = cover:CreateTexture(nil, "BACKGROUND")
        t:SetAllPoints(cover)
        t:SetColorTexture(unpack(CraftersTab.BG))
        covers[#covers + 1] = { frame = cover, bar = bar }
    end
end

-- The page's content (CraftersPanel's texts, controls and lists) sits above
-- the covers, HIGH too, one level over the highest: the covers are opaque and
-- painted over the content in MEDIUM, bands across the list and the title
-- (Codex, #82; seen in game 2026-12-05). Nothing of it reaches the portrait:
-- the title starts right of it, the controls below it.
local function coverLevels()
    local top = 0
    for _, c in ipairs(covers) do
        local lvl = c.bar:GetFrameLevel()
        local level = math.min((type(lvl) == "number" and lvl or 0) + 10, CraftersTab.MAX_LEVEL)
        c.frame:SetFrameLevel(level)
        if level > top then top = level end
    end
    page.content:SetFrameStrata("HIGH")
    page.content:SetFrameLevel(math.min(top + 1, CraftersTab.MAX_LEVEL))
end

--------------------------------------------------------------------------------
-- The native tabs' checkmarks
--------------------------------------------------------------------------------

-- The native tab Blizzard's own RightTabSelected would check now: the
-- overview on the book page, else the selected profession's.
local function nativeSelected(f)
    if f.BookPage and f.BookPage:IsShown() then return f.ProfessionsOverviewTab end
    for i = 2, #CraftersTab.NATIVE do
        local t = f[CraftersTab.NATIVE[i]]
        if t and t:IsShown() and t.skillLine ~= nil and t.skillLine == f.selectedSkillLine then return t end
    end
end

-- All unchecked under our page; or, when ours goes while the window stays
-- and no native selection happened (the switch), the page underneath's.
local function setNative(f, restore)
    local sel = restore and nativeSelected(f) or nil
    for _, key in ipairs(CraftersTab.NATIVE) do
        local t = f[key]
        if type(t) == "table" and t.SetChecked then t:SetChecked(t == sel) end
    end
end

local function inside(region, frame)
    local p = region
    for _ = 1, 30 do
        if p == nil then return false end
        if p == frame then return true end
        p = p.GetParent and p:GetParent() or nil
    end
    return false
end

local function clearCoveredFocus(f)
    local get = rawget(_G, "GetCurrentKeyBoardFocus")
    if type(get) ~= "function" then return end
    local ok, fo = pcall(get)
    if ok and type(fo) == "table" and fo.ClearFocus and inside(fo, f) and not inside(fo, page)
       and not inside(fo, drawer) then
        fo:ClearFocus()
    end
end

--------------------------------------------------------------------------------
-- The drawer and the tab anchor (one owner: Codex F3)
--------------------------------------------------------------------------------

local function points(fr)
    local out = {}
    for i = 1, tonumber(fr:GetNumPoints()) or 0 do out[i] = { fr:GetPoint(i) } end
    return out
end

-- A point beside a right edge, not under its corner: its own side LEFT, on
-- the RIGHT, at the same height (TOPLEFT on TOPRIGHT, LEFT on RIGHT,
-- BOTTOMLEFT on BOTTOMRIGHT). AltStable's Beside (Codex on AltStable #608).
local function beside(p, rp)
    if type(p) ~= "string" or type(rp) ~= "string" then return false end
    local side, onto = p:match("^(%u-)LEFT$"), rp:match("^(%u-)RIGHT$")
    return side ~= nil and side == onto
end
CraftersTab.Beside = beside

local function onEdge(region, of)
    for _, p in ipairs(points(region)) do
        if p[2] == of and beside(p[1], p[3]) then return true end
    end
    return false
end

-- The side tabs as found, on the window's edge: none is held by another
-- addon's drawer (AltStable's or Skilled's hangs the overview tab on its own).
local function tabsOnWindow(f)
    local ov = f.ProfessionsOverviewTab
    return ov == nil or onEdge(ov, f)
end

-- Each of the window's children hung beside its right edge (the overview
-- tab, the profession tabs hanging from it follow; WhatsTraining's "?"; any
-- addon's tab hung there) hung beside the drawer's instead: only the frame
-- each such point hangs from changes (AltStable's Carry). Ours and one laid
-- out elsewhere stay.
local function carry(f)
    carried = {}
    for _, c in ipairs({ f:GetChildren() }) do
        if c ~= tab and c ~= page and c ~= clip and onEdge(c, f) then
            local pts = points(c)
            carried[c] = pts
            c:ClearAllPoints()
            for _, p in ipairs(pts) do
                c:SetPoint(p[1], (p[2] == f and beside(p[1], p[3])) and drawer or p[2], p[3], p[4], p[5])
            end
        end
    end
end

-- Each put back as found (the drawer shut, the window closed, the switch
-- off), unless its owner has placed it since: then it no longer hangs on ours.
local function giveBack()
    if not carried then return end
    for region, pts in pairs(carried) do
        local ours = false
        for _, p in ipairs(points(region)) do if p[2] == drawer then ours = true end end
        if ours then
            region:ClearAllPoints()
            for _, p in ipairs(pts) do region:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
        end
    end
    carried = nil
end

-- The clip frame: where the drawer comes out from, as wide as it, as tall as
-- the window; nothing of the drawer shows left of its edge while it slides.
local function placeClip(f)
    local ov = f.ProfessionsOverviewTab
    clip:ClearAllPoints()
    clip:SetWidth(CraftersTab.DRAWER_W)
    if carried or tabsOnWindow(f) then
        clip:SetPoint("TOPLEFT", f, "TOPRIGHT", 0, 0)
        clip:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", 0, 0)
        if not carried then carry(f) end
    else
        -- Another addon's drawer holds the tabs: ours on the column's outer edge.
        local ft, ot = f:GetTop(), ov:GetTop()
        local dy = (type(ft) == "number" and type(ot) == "number") and (ft - ot) or 60
        clip:SetPoint("TOPLEFT", ov, "TOPRIGHT", 2, dy)
        local h = f:GetHeight()
        clip:SetHeight(type(h) == "number" and h > 0 and h or 594)
    end
end

local function setX(x)
    slideX = x
    drawer:ClearAllPoints()
    drawer:SetPoint("TOPLEFT", clip, "TOPLEFT", x, 0)
    drawer:SetPoint("BOTTOMLEFT", clip, "BOTTOMLEFT", x, 0)
end

local function stopSlide() runner:SetScript("OnUpdate", nil) end

-- To `target` (0 out, minus its width in), easing out, from wherever it is:
-- a click mid-way turns it round (AltStable's dock.Slide). `done` at the end.
local function slide(target, done)
    stopSlide()
    local from, elapsed = slideX or target, 0
    if from == target then
        setX(target)
        if done then done() end
        return
    end
    runner:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + (tonumber(dt) or 0)
        local p = math.min(1, elapsed / CraftersTab.SLIDE)
        setX(from + (target - from) * (1 - (1 - p) * (1 - p)))
        if p >= 1 then
            stopSlide()
            if done then done() end
        end
    end)
end

-- Out, sliding, for the row picked (CraftersPanel.Select).
function CraftersTab.OpenDrawer()
    local f = window()
    if not (clip and f and CraftersTab.IsShown()) then return false end
    local out = clip:IsShown()
    placeClip(f)
    if not out then setX(-CraftersTab.DRAWER_W) end
    clip:Show()
    closing = false
    slide(0)
    CraftersTab.Place()
    notify("drawer")
    return true
end

-- In: sliding back behind the window (its close button), or at once (the
-- page or the window going). The tabs go back when it is in.
function CraftersTab.ShutDrawer(animated)
    if not clip then return end
    local function finish()
        stopSlide()
        closing = false
        local was = clip:IsShown()
        clip:Hide()
        slideX = nil
        giveBack()
        if was then
            CraftersTab.Place()
            notify("drawer")
        end
    end
    if animated and clip:IsShown() and not closing then
        closing = true
        slide(-CraftersTab.DRAWER_W, finish)
    elseif not animated then
        finish()
    end
end

-- AltStable's own drawer (its Skills sheet) docking on this window while ours
-- holds the tabs (out, or sliding in: Codex on #82): one drawer there at a
-- time. Ours goes at once, the tabs back on the window, AltStable lays them
-- out on its sheet's edge again, and ours goes under its Skills tab after
-- that final layout (its first, during its Open, saw the tabs on our drawer).
-- Its Open is AltStable's (the owner's addon), not Blizzard's.
local function hookAltStable()
    local as = rawget(_G, "AltStable")
    local d = type(as) == "table" and rawget(as, "Drawers")
    if type(d) ~= "table" or type(d.Open) ~= "function" or type(d.Place) ~= "function" or hookedOther[d] then return end
    hookedOther[d] = true
    hooksecurefunc(d, "Open", function(key)
        if key ~= "profession" or not carried then return end
        if type(d.Docked) == "function" and not d.Docked(key) then return end
        CraftersTab.ShutDrawer()
        pcall(d.Place, key)
        CraftersTab.Place()
    end)
end

--------------------------------------------------------------------------------
-- Showing and hiding the page
--------------------------------------------------------------------------------

function CraftersTab.Show()
    local f = window()
    if not (page and f and f:IsShown() and available()) then return false end
    page:SetFrameStrata(f:GetFrameStrata() or "MEDIUM")
    page:SetFrameLevel(CraftersTab.LevelFor(f))
    coverLevels()
    page:Show()
    tab:SetChecked(true)
    setNative(f, false)
    clearCoveredFocus(f)
    PP.CraftersLive.Shown()
    notify("shown")
    return true
end

-- restore: the window stays and Blizzard's selection didn't change (the
-- switch, the guild), so the page underneath's tab is checked again (Codex F13).
function CraftersTab.Hide(restore)
    if not (page and page:IsShown()) then return end
    page:Hide()
    tab:SetChecked(false)
    CraftersTab.ShutDrawer()
    local f = window()
    if restore and f and f:IsShown() then setNative(f, true) end
    PP.CraftersLive.Hidden()
    notify("hidden")
end

--------------------------------------------------------------------------------
-- The tab's place
--------------------------------------------------------------------------------

local function reaches(fr, target, depth)
    if fr == target then return true end
    if depth > 10 or type(fr) ~= "table" or not fr.GetPoint then return false end
    for i = 1, tonumber(fr:GetNumPoints()) or 1 do
        local _, rel = fr:GetPoint(i)
        if type(rel) == "table" and rel ~= window() and reaches(rel, target, depth + 1) then return true end
    end
    return false
end

-- 2 px under the lowest shown side tab of the chain (anchored, through
-- others, to the overview tab), never one hung from ours.
local function lowestTab(f)
    local overview = f.ProfessionsOverviewTab
    local edge = overview and overview:IsShown() and overview:GetLeft() or f:GetRight()
    if type(edge) ~= "number" then return nil end
    local low, bottom
    for _, c in ipairs({ f:GetChildren() }) do
        if c ~= tab and c ~= page and c ~= clip and c:IsShown() and not reaches(c, tab, 0)
           and (overview == nil or reaches(c, overview, 0)) then
            local l, b = c:GetLeft(), c:GetBottom()
            if type(l) == "number" and type(b) == "number" and math.abs(l - edge) <= CraftersTab.TAB_EDGE
               and (bottom == nil or b < bottom) then
                low, bottom = c, b
            end
        end
    end
    return low
end

function CraftersTab.Place()
    if not tab then return end
    local f = window()
    local show = available()
    tab:SetShown(show)
    if not show then
        CraftersTab.Hide(true)
        return
    end
    local above = lowestTab(f) or f.ProfessionsOverviewTab
    tab:ClearAllPoints()
    if above then
        tab:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -2)
    else
        tab:SetPoint("TOPLEFT", f, "TOPRIGHT", 0, -60)
    end
end

-- Now, and a frame later (the window lays its tabs out when it shows).
local function placeSoon()
    CraftersTab.Place()
    C_Timer.After(0, CraftersTab.Place)
end

--------------------------------------------------------------------------------
-- Building on the window
--------------------------------------------------------------------------------

-- The texts again (the language changed): the tab's tooltip, the page and
-- the drawer when shown.
function CraftersTab.Refresh()
    if not tab then return end
    tab.tooltipText = L("CRAFTERS_TAB_TOOLTIP")
    if page:IsShown() then notify("language") end
end

local function build(f)
    local t, templated = API.SafeFrame("Frame", f, CraftersTab.TEMPLATE, "Icon")
    if not templated then
        API.Fail("crafters tab", API.Text("FINDER_TAB_TEMPLATE"))
        return false
    end
    tab = t
    tab.Icon:SetTexture(CraftersTab.ICON)
    tab.Icon:SetSize(30, 30)
    tab.Icon:SetTexCoord(0.03125, 0.96875, 0.03125, 0.96875)
    tab:SetCustomOnMouseUpHandler(function(_, button, upInside)
        if button == "LeftButton" and upInside then CraftersTab.Show() end
    end)
    tab:Hide()

    page = CreateFrame("Frame", nil, f)
    page:SetPoint("TOPLEFT", f, "TOPLEFT", CraftersTab.PAGE.left, CraftersTab.PAGE.top)
    page:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", CraftersTab.PAGE.right, CraftersTab.PAGE.bottom)
    page:EnableMouse(true)
    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel", function() end)     -- the wheel stays on our page
    page:Hide()
    -- The background in two pieces around the portrait's corner: right of it,
    -- and under it (CraftersTab.PORTRAIT).
    local P = CraftersTab.PORTRAIT
    page.bg = {}
    for i = 1, 2 do
        local t = page:CreateTexture(nil, "BACKGROUND", nil, -8)
        t:SetColorTexture(unpack(CraftersTab.BG))
        page.bg[i] = t
    end
    page.bg[1]:SetPoint("TOPLEFT", page, "TOPLEFT", P.w, 0)
    page.bg[1]:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    page.bg[2]:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -P.h)
    page.bg[2]:SetPoint("BOTTOMRIGHT", page, "BOTTOMLEFT", P.w, 0)
    page.content = CreateFrame("Frame", nil, page)
    page.content:SetAllPoints(page)
    makeCovers(f)

    -- The drawer: a panel of the game's own kind (DefaultPanelTemplate), its
    -- close button, in its clip frame; CraftersPanel fills it.
    clip = CreateFrame("Frame", nil, f)
    clip:SetClipsChildren(true)
    clip:Hide()
    local d, panelled = API.SafeFrame("Frame", clip, "DefaultPanelTemplate", "NineSlice")
    drawer = d
    drawer:SetWidth(CraftersTab.DRAWER_W)
    -- The page's own dark background inside the panel's frame (under its
    -- title bar, as the page sits in the window), so the drawer and the
    -- browser are one surface.
    drawer.bg = drawer:CreateTexture(nil, "BACKGROUND", nil, 1)
    drawer.bg:SetColorTexture(unpack(CraftersTab.BG))
    if panelled then
        local P = CraftersTab.PAGE
        drawer.bg:SetPoint("TOPLEFT", drawer, "TOPLEFT", P.left, P.top)
        drawer.bg:SetPoint("BOTTOMRIGHT", drawer, "BOTTOMRIGHT", P.right, P.bottom)
    else
        drawer.bg:SetAllPoints(drawer)
    end
    drawer:EnableMouse(true)
    local close = API.SafeFrame("Button", drawer, "UIPanelCloseButtonDefaultAnchors")
    close:SetScript("OnClick", function() CraftersTab.ShutDrawer(true) end)
    drawer.close = close
    CraftersTab.Refresh()
    return true
end

local function hookOthers()
    for _, name in ipairs(CraftersTab.OTHER_PAGES) do
        local other = rawget(_G, name)
        if type(other) == "table" and other.HookScript and not hookedOther[other] then
            hookedOther[other] = true
            other:HookScript("OnShow", function()
                if PP.CraftersLive.On() then CraftersTab.Hide() end
            end)
        end
    end
end

-- A native selection closes our page (section 6): each tab's release with
-- Blizzard's own test, each page's OnShow. Hooks can't be removed: off, they
-- return at once.
local function hookNative(f)
    for _, key in ipairs(CraftersTab.NATIVE) do
        local t = f[key]
        if type(t) == "table" and t.HookScript then
            t:HookScript("OnMouseUp", function(self, button)
                if not PP.CraftersLive.On() then return end
                if button == "LeftButton" and self:IsMouseOver() then CraftersTab.Hide() end
            end)
        end
    end
    for _, key in ipairs(CraftersTab.PAGES) do
        local p = f[key]
        if type(p) == "table" and p.HookScript then
            p:HookScript("OnShow", function()
                if PP.CraftersLive.On() then CraftersTab.Hide() end
            end)
        end
    end
    f:HookScript("OnShow", function()
        if not PP.CraftersLive.On() then return end
        hookOthers()
        placeSoon()
    end)
    f:HookScript("OnHide", function()
        if not PP.CraftersLive.On() then return end
        CraftersTab.Hide()
        giveBack()
    end)
end

local function listen(on)
    if on then API.RegisterEvents(events, CraftersTab.EVENTS) else events:UnregisterAllEvents() end
end

-- Builds the tab, the page and the drawer on the window, once; hooks once.
-- Not with the switch off: off is inert.
function CraftersTab.Attach()
    if not PP.CraftersLive.On() then return false end
    local f = window()
    if not f then return false end
    if not tab then
        if not build(f) then return false end
        notify("built")
    end
    if not hooked then
        hooked = true
        hookNative(f)
    end
    hookOthers()
    hookAltStable()
    listen(true)
    placeSoon()
    return true
end

-- The switch turned (CraftersLive.Toggled): off, the page, the drawer and the
-- tab go and the anchor is given back; on, the tab comes back.
function CraftersTab.Toggled()
    if PP.CraftersLive.On() then
        if API.AddOnLoaded(CraftersTab.ADDON) then CraftersTab.Attach() end
    else
        listen(false)
        CraftersTab.Hide(true)
        giveBack()
        if tab then tab:Hide() end
    end
end

events:SetScript("OnEvent", function(_, event)
    if not PP.CraftersLive.On() then return end
    CraftersTab.Hide()
    if event == "SKILL_LINES_CHANGED" then C_Timer.After(0, CraftersTab.Place) end
end)

local boot = CreateFrame("Frame")
boot:SetScript("OnEvent", function(_, event, name)
    if event == "PLAYER_LOGIN" then
        if API.AddOnLoaded(CraftersTab.ADDON) then CraftersTab.Attach() end
    elseif event == "ADDON_LOADED" and name == CraftersTab.ADDON then
        CraftersTab.Attach()
    end
end)
API.RegisterEvents(boot, { "ADDON_LOADED", "PLAYER_LOGIN" })

-- The guild known, left or changed: the tab shows or goes.
PP.Roster.OnChange(function(what)
    if what == "guild" and tab then placeSoon() end
end)

CraftersTab._test = {
    tab = function() return tab end,
    page = function() return page end,
    drawer = function() return drawer end,
    covers = function() return covers end,
    carried = function() return carried end,
    clip = function() return clip end,
    slideX = function() return slideX end,
    events = events,
    lowestTab = lowestTab,
    reset = function()
        tab, page, drawer, clip, covers, hooked, carried = nil, nil, nil, nil, {}, false, nil
        hookedOther = setmetatable({}, { __mode = "k" })
        events:UnregisterAllEvents()
    end,
}
