-- FinderTab.lua: the group board's side tab and page in the game's group
-- finder, LFGParentFrame (#6; docs/GROUPES.md, "The tab and the page").
-- Measured on 71139 (docs/FOREVER-PROBE.md, the onglet, couverture and lister
-- runs):
--   - the tab is our own LargeSideTabButtonTemplate (not Blizzard's
--     LFGVanillaRightTabTemplate, whose OnLoad wires its own SetActiveTab),
--     2 px under the lowest side tab, as Blizzard hangs its three;
--   - the page covers Blizzard's active page and never hides it (hiding or
--     showing one runs Blizzard's code under our taint): a child of the
--     finder over its content area, one level above the highest frame of
--     Blizzard's pages (515, so 516), mouse and wheel on. Showing it clears a
--     covered edit box's focus;
--   - the band, the page's top 59 px, is two frames of ours at HIGH strata
--     around the eye (HIGH, x -7 to 57, y 10 to -54): the Who page's search
--     box and button are HIGH, so no level of the page covers them. Each
--     piece shows its part of the page's art, so the two read as one;
--   - every native selection goes through PanelTemplates_SetTab
--     (LFGParentFrame, n): one post-hook hides our page (a side tab, the
--     selected one again, a search, delist, /who, the finder's own OnShow);
--   - opening the finder from our code (ShowUIPanel) left Blizzard's actions
--     working, cold and warm (P3). In combat it doesn't show: refused first.
-- Never a field of Blizzard's frames, never a hook on their methods (the
-- taint log, porting guide): global functions and HookScript only.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local L = function(...) return PP.L(...) end
local FinderTab = {}
PP.FinderTab = FinderTab

FinderTab.ADDON = "Blizzard_GroupFinder_VanillaStyle"
FinderTab.ICON = "Interface\\AddOns\\ParsePartout\\Media\\Logo"
FinderTab.TEMPLATE = "LargeSideTabButtonTemplate"
-- Blizzard's side tabs and the page each selects (LFGParentFrame's ids).
FinderTab.NATIVE = { ListingTab = 1, BrowsingTab = 2, WhoListingTab = 3 }
FinderTab.PAGES = { "LFGListingFrame", "LFGBrowseFrame", "LFGWhoListFrame" }
FinderTab.LEVEL = 515           -- the highest level under Blizzard's pages, when the walk fails
FinderTab.MAX_LEVEL = 9000
FinderTab.WALK_DEPTH = 8
FinderTab.TAB_EDGE = 8          -- px: a side tab's left edge this close to the finder's right
-- The page in the finder's coordinates, and the band's two pieces: right of
-- the eye from x 55 (Who's search box starts at 56), and the strip under it.
FinderTab.PAGE = { left = 2, top = -21, right = -2, bottom = 2 }
FinderTab.BAND = { left = 55, bottom = -80, eyeRight = 58, eyeBottom = -55 }
FinderTab.ART = { stone = "groupfinder-Stat-StoneBG", list = "groupfinder-background", border = "common-insideframe" }
FinderTab.BG = { 0.06, 0.06, 0.07, 1 }      -- under the art, and the art's stand-in when an atlas is missing
FinderTab.STONE = { 0.16, 0.15, 0.14, 1 }
FinderTab.COUNT_FONT = "NumberFontNormal"   -- the tab's count: the client's outlined number font

local tab, page
local band = {}               -- the band's pieces, each { frame, rect, art }
local hooked = false
local selections = 0          -- native selections seen (PanelTemplates_SetTab on the finder)
local opening = 0             -- the last open's number: a later one, or the switch, supersedes it
local listeners = {}

-- fn(what, target): "shown" (with what to show first, when an open named
-- one: the minimap's click, a [Voir] link) or "hidden" (the panel, the demo).
function FinderTab.OnChange(fn) listeners[#listeners + 1] = fn end
local function notify(what, target)
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn, what, target)
        if not ok then API.Fail("finder " .. what, err) end
    end
end

local function finder()
    local f = rawget(_G, "LFGParentFrame")
    return type(f) == "table" and f or nil
end

-- The board can show: its switch on, in Parse Partout.
local function available() return PP.GroupesLive.On() and PP.Roster.Home() end

function FinderTab.IsShown() return page ~= nil and page:IsVisible() end
function FinderTab.Page() return page end
function FinderTab.Band() return band[1] and band[1].frame end

--------------------------------------------------------------------------------
-- Art
--------------------------------------------------------------------------------

local function atlasInfo(name)
    local ct = rawget(_G, "C_Texture")
    local fn = type(ct) == "table" and ct.GetAtlasInfo
    if type(fn) ~= "function" then return nil end
    local ok, info = pcall(fn, name)
    return ok and type(info) == "table" and info or nil
end

-- An atlas over `full`, shown on `tex` only for its part `part` (both
-- rectangles in the finder's coordinates: x1, y1 top left, x2, y2 bottom
-- right): the band's pieces at HIGH continue the page's art without a seam.
-- A missing atlas: the flat colour.
local function drawPart(tex, atlas, full, part, color)
    local info = atlasInfo(atlas)
    local fw, fh = full.x2 - full.x1, full.y1 - full.y2
    if not (info and info.file and fw > 0 and fh > 0) then
        tex:SetColorTexture(unpack(color))
        return
    end
    local function at(a, b, t) return a + (b - a) * t end
    tex:SetTexture(info.file)
    tex:SetTexCoord(at(info.leftTexCoord, info.rightTexCoord, (part.x1 - full.x1) / fw),
                    at(info.leftTexCoord, info.rightTexCoord, (part.x2 - full.x1) / fw),
                    at(info.topTexCoord, info.bottomTexCoord, (full.y1 - part.y1) / fh),
                    at(info.topTexCoord, info.bottomTexCoord, (full.y1 - part.y2) / fh))
end

local function stoneRect(w)
    return { x1 = FinderTab.PAGE.left, y1 = FinderTab.PAGE.top, x2 = w + FinderTab.PAGE.right, y2 = FinderTab.BAND.bottom }
end

-- The band's pieces for a finder `w` wide.
function FinderTab.BandRects(w)
    local B = FinderTab.BAND
    return {
        { x1 = B.left, y1 = FinderTab.PAGE.top, x2 = w + FinderTab.PAGE.right, y2 = B.bottom },
        { x1 = FinderTab.PAGE.left, y1 = B.eyeBottom, x2 = B.eyeRight, y2 = B.bottom },
    }
end

-- Lays the band's pieces and their art out for the finder's width (read on
-- each show: the finder is laid out by then).
local function layout(f)
    local w = tonumber(f:GetWidth()) or 0
    if w <= 0 then return end
    local full = stoneRect(w)
    page.stone:ClearAllPoints()
    page.stone:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
    page.stone:SetPoint("BOTTOMRIGHT", page, "TOPRIGHT", 0, full.y2 - full.y1)
    drawPart(page.stone, FinderTab.ART.stone, full, full, FinderTab.STONE)
    for i, q in ipairs(FinderTab.BandRects(w)) do
        local piece = band[i]
        piece.rect = q
        piece.frame:ClearAllPoints()
        piece.frame:SetPoint("TOPLEFT", page, "TOPLEFT", q.x1 - FinderTab.PAGE.left, q.y1 - FinderTab.PAGE.top)
        piece.frame:SetSize(q.x2 - q.x1, q.y1 - q.y2)
        drawPart(piece.art, FinderTab.ART.stone, full, q, FinderTab.STONE)
    end
end

--------------------------------------------------------------------------------
-- Showing and hiding the page
--------------------------------------------------------------------------------

-- The highest frame level under Blizzard's three pages (measured 515).
local function topLevel()
    local best = 0
    local function walk(fr, depth)
        local lvl = fr:GetFrameLevel()
        if type(lvl) == "number" and lvl > best then best = lvl end
        if depth < FinderTab.WALK_DEPTH then
            for _, c in ipairs({ fr:GetChildren() }) do walk(c, depth + 1) end
        end
    end
    for _, name in ipairs(FinderTab.PAGES) do
        local p = rawget(_G, name)
        if type(p) == "table" then walk(p, 0) end
    end
    return best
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

-- Blizzard's side tabs: all unchecked under our page, or, when ours goes
-- while the finder stays, checked as its own UpdateTabs does (selectedTab).
local function nativeChecked(f, restore)
    local sel = f.selectedTab
    for key, id in pairs(FinderTab.NATIVE) do
        local t = f[key]
        if type(t) == "table" and t.SetChecked then t:SetChecked(restore == true and id == sel) end
    end
end

local function clearCoveredFocus(f)
    local get = rawget(_G, "GetCurrentKeyBoardFocus")
    if type(get) ~= "function" then return end
    local ok, fo = pcall(get)
    if ok and type(fo) == "table" and fo.ClearFocus and inside(fo, f) and not inside(fo, page) then fo:ClearFocus() end
end

-- Our page over the finder's active page, at `target` when given (the
-- count's: GroupesLive); false when it can't show now.
function FinderTab.Show(target)
    local f = finder()
    if not (page and f and f:IsShown() and available()) then return false end
    local ok, top = pcall(topLevel)
    page:SetFrameStrata(f:GetFrameStrata() or "MEDIUM")
    page:SetFrameLevel(math.min((ok and top > 0 and top or FinderTab.LEVEL) + 1, FinderTab.MAX_LEVEL))
    for _, piece in ipairs(band) do piece.frame:SetFrameLevel(page:GetFrameLevel() + 2) end
    layout(f)
    page:Show()
    tab:SetChecked(true)
    nativeChecked(f, false)
    clearCoveredFocus(f)
    PP.GroupesLive.PageShown()
    notify("shown", target)
    return true
end

-- restore: the finder stays and Blizzard's selection didn't change (the
-- switch, another guild), so its tab is checked again.
function FinderTab.Hide(restore)
    if not (page and page:IsShown()) then return end
    page:Hide()
    tab:SetChecked(false)
    local f = finder()
    if restore and f and f:IsShown() then nativeChecked(f, true) end
    notify("hidden")
end

--------------------------------------------------------------------------------
-- The tab's place
--------------------------------------------------------------------------------

-- Whether `frame`'s anchors lead to `target` (another addon's tab hung under
-- ours): never placed under one, so the two can't anchor to each other.
local function reaches(frame, target, depth)
    if frame == target then return true end
    if depth > 10 or type(frame) ~= "table" or not frame.GetPoint then return false end
    for i = 1, tonumber(frame:GetNumPoints()) or 1 do
        local _, rel = frame:GetPoint(i)
        if type(rel) == "table" and rel ~= finder() and reaches(rel, target, depth + 1) then return true end
    end
    return false
end

-- The lowest shown side tab along the finder's right edge: Blizzard's, or
-- another addon's. nil before the finder is laid out.
local function lowestTab(f)
    local right = f:GetRight()
    if type(right) ~= "number" then return nil end
    local low, bottom
    for _, c in ipairs({ f:GetChildren() }) do
        if c ~= tab and c ~= page and c:IsShown() and not reaches(c, tab, 0) then
            local l, b = c:GetLeft(), c:GetBottom()
            if type(l) == "number" and type(b) == "number" and math.abs(l - right) <= FinderTab.TAB_EDGE
               and (bottom == nil or b < bottom) then
                low, bottom = c, b
            end
        end
    end
    return low
end

function FinderTab.Place()
    if not tab then return end
    local f = finder()
    local show = available()
    tab:SetShown(show)
    if not show then
        FinderTab.Hide(true)
        return
    end
    local above = lowestTab(f) or f.WhoListingTab
    tab:ClearAllPoints()
    if above then
        tab:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -2)
    else
        tab:SetPoint("TOPLEFT", f, "TOPRIGHT", 0, -36)
    end
end

-- Now, and a frame later (the finder lays its tabs out when it shows).
local function placeSoon()
    FinderTab.Place()
    C_Timer.After(0, FinderTab.Place)
end

--------------------------------------------------------------------------------
-- Building on the finder
--------------------------------------------------------------------------------

function FinderTab.Refresh()
    if not tab then return end
    tab.tooltipText = L("GROUPS_TAB_TOOLTIP")
    page.title:SetText(L("GROUPS_TITLE"))
end

-- What is new on the board (GroupesLive's count), a number at the tab's
-- corner; none at 0.
function FinderTab.DrawCount()
    if not tab then return end
    local n = PP.GroupesLive.Count().n
    tab.count:SetText(n > 99 and "99+" or tostring(n))
    tab.count:SetShown(n > 0)
end
PP.GroupesLive.OnCount(function() FinderTab.DrawCount() end)

local function build(f)
    local t, templated = API.SafeFrame("Frame", f, FinderTab.TEMPLATE, "Icon")
    if not templated then
        API.Fail("finder tab", API.Text("FINDER_TAB_TEMPLATE"))
        return false
    end
    tab = t
    tab.Icon:SetTexture(FinderTab.ICON)
    tab.Icon:SetSize(30, 30)
    tab.Icon:SetTexCoord(0.03125, 0.96875, 0.03125, 0.96875)   -- as Blizzard's tabs (LFGParentFrameRightTabMixin)
    tab:SetCustomOnMouseUpHandler(function(_, button, upInside)
        if button == "LeftButton" and upInside then FinderTab.Show() end
    end)
    tab.count = tab:CreateFontString(nil, "OVERLAY", rawget(_G, FinderTab.COUNT_FONT) and FinderTab.COUNT_FONT or "GameFontHighlight")
    tab.count:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -3, 4)
    tab.count:Hide()
    tab:SetChecked(false)       -- the template starts selected
    tab:Hide()

    page = CreateFrame("Frame", nil, f)
    page:SetPoint("TOPLEFT", f, "TOPLEFT", FinderTab.PAGE.left, FinderTab.PAGE.top)
    page:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", FinderTab.PAGE.right, FinderTab.PAGE.bottom)
    page:EnableMouse(true)
    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel", function() end)     -- the wheel stays on our page
    page:Hide()
    page.bg = page:CreateTexture(nil, "BACKGROUND", nil, -8)
    page.bg:SetAllPoints(page)
    page.bg:SetColorTexture(unpack(FinderTab.BG))
    page.stone = page:CreateTexture(nil, "BACKGROUND", nil, -5)
    -- The list's area, as Blizzard's Browse page draws it (Browse.xml:426-480).
    page.list = page:CreateTexture(nil, "BACKGROUND", nil, 0)
    page.list:SetPoint("TOPLEFT", page, "TOPLEFT", 5, FinderTab.BAND.bottom - FinderTab.PAGE.top - 3)
    page.list:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -5, 4)
    if atlasInfo(FinderTab.ART.list) then page.list:SetAtlas(FinderTab.ART.list) else page.list:SetColorTexture(unpack(FinderTab.BG)) end
    page.border = page:CreateTexture(nil, "BORDER")
    page.border:SetPoint("TOPLEFT", page, "TOPLEFT", 2, FinderTab.BAND.bottom - FinderTab.PAGE.top + 2)
    page.border:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -2, 1)
    if atlasInfo(FinderTab.ART.border) then page.border:SetAtlas(FinderTab.ART.border) end

    -- The band: its own frames at HIGH, children of the page (they show and
    -- hide with it), placed for the finder's width on each show.
    for i = 1, 2 do
        local piece = CreateFrame("Frame", nil, page)
        piece:SetFrameStrata("HIGH")
        piece:EnableMouse(true)
        local art = piece:CreateTexture(nil, "BACKGROUND")
        art:SetAllPoints(piece)
        band[i] = { frame = piece, art = art }
    end
    page.title = band[1].frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    page.title:SetPoint("TOPLEFT", band[1].frame, "TOPLEFT", 11, -9)
    page.title:SetJustifyH("LEFT")
    FinderTab.Refresh()
    FinderTab.DrawCount()
    return true
end

local frame = CreateFrame("Frame")

-- Builds the tab and the page on the finder, once; hooks once.
function FinderTab.Attach()
    if tab then return true end
    local f = finder()
    if not f or not build(f) then return false end
    if not hooked then
        hooked = true
        hooksecurefunc("PanelTemplates_SetTab", function(fr)
            if fr ~= finder() then return end
            selections = selections + 1
            FinderTab.Hide()
        end)
        f:HookScript("OnHide", function() FinderTab.Hide() end)
        f:HookScript("OnShow", placeSoon)
        API.RegisterEvents(frame, { "LFG_LIST_ACTIVE_ENTRY_UPDATE" })
    end
    placeSoon()
    return true
end

--------------------------------------------------------------------------------
-- Opening the finder on our tab: the Annuaire's button, /pp groupes
--------------------------------------------------------------------------------

-- What ToggleGroupFinderFrame checks (Blizzard_Game/Shared/Game.lua:74, and
-- LFGVanilla_ToggleFrame's CanPlayerUsePremadeGroup).
local function usable()
    local lfg, info, enum = rawget(_G, "C_LFGList"), rawget(_G, "C_LFGInfo"), rawget(_G, "Enum")
    local styles = type(enum) == "table" and enum.PremadeGroupFinderStyle
    if type(lfg) ~= "table" or type(info) ~= "table" or type(styles) ~= "table" then return false end
    local okS, style = pcall(lfg.GetPremadeGroupFinderStyle)
    if not okS or API.IsSecret(style) or style ~= styles.Vanilla then return false end
    if not API.AddOnLoaded(FinderTab.ADDON) then return false end
    local okU, can = pcall(info.CanPlayerUsePremadeGroup)
    return okU and not API.IsSecret(can) and can == true
end

-- The Locale key saying why the board can't open now, or nil.
local function blocked()
    if not PP.GroupesLive.On() then return "GROUPS_OFF" end
    if not PP.Roster.Home() then return "GROUPS_NOT_HOME" end
    if not usable() then return "GROUPS_NO_FINDER" end
    return nil
end

-- Opens the finder on our page, at `target` when given (GroupesLive: the
-- minimap's click, a [Voir] link); prints why not. The finder's own OnShow
-- selects a Blizzard tab, so our page shows a frame later, and only if no
-- selection came in between and nothing superseded this open (Show then
-- checks the finder is still shown, in Parse Partout, with the board on).
function FinderTab.Open(target)
    local why = blocked()
    if why then API.Print(L(why)); return false end
    if not FinderTab.Attach() then API.Print(L("GROUPS_NO_FINDER")); return false end
    local f = finder()
    if f:IsShown() then return FinderTab.Show(target) end
    if InCombatLockdown() then API.Print(L("GROUPS_COMBAT")); return false end
    opening = opening + 1
    local n = opening
    local ok, err = pcall(ShowUIPanel, f)
    if not ok then
        API.Fail("finder open", err)
        API.Print(L("GROUPS_NO_FINDER"))
        return false
    end
    local seen = selections
    C_Timer.After(0, function()
        if n == opening and selections == seen then FinderTab.Show(target) end   -- Show checks the finder and the guild
    end)
    return true
end

-- The switch turned (GroupesLive): an open in flight is dropped; the tab
-- shows or goes, and the page with it.
function FinderTab.Toggled()
    opening = opening + 1
    FinderTab.Place()
end

frame:SetScript("OnEvent", function(_, event, name)
    if event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" then
        -- Blizzard's UpdateTabs checked one of its tabs again under ours.
        C_Timer.After(0, function()
            local f = finder()
            if f and FinderTab.IsShown() then nativeChecked(f, false) end
        end)
    elseif event == "PLAYER_LOGIN" then
        if API.AddOnLoaded(FinderTab.ADDON) then FinderTab.Attach() end
    elseif event == "ADDON_LOADED" and name == FinderTab.ADDON then
        FinderTab.Attach()
    end
end)
API.RegisterEvents(frame, { "ADDON_LOADED", "PLAYER_LOGIN" })

-- The guild known, left or changed: the tab shows or goes.
PP.Roster.OnChange(function(what)
    if what == "guild" and tab then placeSoon() end
end)

FinderTab._test = {
    tab = function() return tab end,
    page = function() return page end,
    band = function() return band end,
    selections = function() return selections end,
    reset = function()
        tab, page, band, hooked, selections, opening = nil, nil, {}, false, 0, 0
    end,
    lowestTab = lowestTab,
    usable = usable,
}
