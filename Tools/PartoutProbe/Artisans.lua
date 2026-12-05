-- PartoutProbe, Artisans.lua: the guild crafters' tab in the profession
-- window, before any UI code (#8, docs/CRAFTERS.md section 8).
--   /fp steps partout artisans
--
-- What it measures:
--   1. the tab: a test tab of ours under the lowest of Blizzard's side tabs;
--   2. selections: which signals fire for each way of selecting a native page
--      (OnMouseUp on each side tab, OnShow on the window and both pages,
--      TRADE_SKILL_SHOW / CLOSE, SKILL_LINES_CHANGED), and whether each path
--      dismisses our test page, the already-visible page and the external
--      opens (a profession cast, a tradeskill link) included; the native
--      checkmark when ours closes without a native selection (Codex F13);
--   3. the page: its level over Blizzard's pages; Blizzard's actions after,
--      with the taint log on;
--   4. the drawer: ProfessionsOverviewTab's anchor moved, through a refresh of
--      the tabs, and put back;
--   5. category names without the auction house: the AUCTION_* globals and
--      the item class and subclass names;
--   6. items nobody has seen this session: GetItemInfoInstant and
--      GetItemInventoryTypeByID at once, ITEM_DATA_LOAD_RESULT's answers;
--      enchantment spell names;
--   7. the crafters index's cost, built from the real Armory pack;
--   8. combat with the window open.
--
-- Our page and tab follow FinderTab's rules: never a field of Blizzard's
-- frames written, never a hook on their methods (HookScript on their frames,
-- methods called: SetChecked, SetPoint for the drawer's one anchor).
-- The log holds counts, ids and our own strings: no guildmate's name.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local L = NS.lib
local get = L.get
local show = Probe.Show
local function say(msg) Probe:Say("artisans: " .. msg) end

local NATIVE = { "ProfessionsOverviewTab", "Professions1Tab", "Professions2Tab", "Professions3Tab",
                 "Professions4Tab", "Professions5Tab", "Professions6Tab", "Professions7Tab" }
local PAGES = { "CraftingPage", "BookPage" }
-- Signals that are a native selection: each one dismisses our page.
local EVENTS = { "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "SKILL_LINES_CHANGED" }
local WATCH = { "TRADE_SKILL_LIST_UPDATE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
                "ITEM_DATA_LOAD_RESULT", "SPELL_DATA_LOAD_RESULT" }
local DRAWER_WIDTH = 200
-- Items made by recipes learned at 275 and more (the shared recipe list,
-- 2026-11-27), unlikely to be in a fresh session's cache, and one id no item has.
local COLD = { 7068, 12422, 12633, 12792, 13459, 13934, 14137, 15050, 15069, 15092, 16022, 17193,
               18413, 19047, 19164, 19690, 20380, 20750, 22197, 22663, 228175, 250337, 250599, 252478 }
local NO_ITEM = 999999
local ENCHANTS = { 13948, 13947, 20008, 20020 }
-- The auction house tree's names (Blizzard_AuctionHouseUI/Camelot/Blizzard_AuctionData.lua).
local AH_GLOBALS = { "AUCTION_CATEGORY_WEAPONS", "AUCTION_CATEGORY_ARMOR", "AUCTION_CATEGORY_CONTAINERS",
    "AUCTION_CATEGORY_CONSUMABLES", "AUCTION_CATEGORY_TRADE_GOODS", "AUCTION_CATEGORY_PROJECTILE",
    "AUCTION_CATEGORY_RECIPES", "AUCTION_CATEGORY_QUEST_ITEMS", "AUCTION_CATEGORY_MISCELLANEOUS",
    "AUCTION_SUBCATEGORY_ONE_HANDED", "AUCTION_SUBCATEGORY_TWO_HANDED", "AUCTION_SUBCATEGORY_RANGED",
    "AUCTION_SUBCATEGORY_MISCELLANEOUS", "AUCTION_SUBCATEGORY_CLOAK", "AUCTION_SUBCATEGORY_RELIC",
    "AUCTION_SUBCATEGORY_ITEM_ENHANCEMENT", "AUCTION_SUBCATEGORY_OTHER", "AUCTION_SUBCATEGORY_STANDARD_CONTAINER",
    "AUCTION_SUBCATEGORY_REAGENT_CONTAINER", "AUCTION_SUBCATEGORY_AMMO_CONTAINER" }
local CLASSES = { 0, 1, 2, 4, 5, 6, 7, 9, 11, 12, 15 }   -- Enum.ItemClass the tree uses
local SUBS = 20

local A = {
    sigN = 0, since = {}, showN = 0, hideN = 0, hideWhy = nil, base = {},
    blocked = 0, items = nil, spells = nil, cost = nil, combat = nil, saved = nil, reopen = nil,
}
local ui                        -- { tab, page }
local hooked, events = false, nil

local function frame()
    local f = get("ProfessionsFrame")
    return type(f) == "table" and f or nil
end
local function db()
    local d = get("PartoutProbeDB")
    if type(d) ~= "table" then return nil end
    d.artisans = d.artisans or {}
    return d.artisans
end
local function now()
    local fn = get("debugprofilestop")
    return fn and fn() or 0
end
local function rect(r)
    if not (r and r.GetLeft) then return nil end
    local l, t, rr, b = r:GetLeft(), r:GetTop(), r:GetRight(), r:GetBottom()
    if not (l and t and rr and b) then return nil end
    return { x1 = l, y1 = t, x2 = rr, y2 = b }
end
local function rectText(q)
    if not q then return "unplaced" end
    return string.format("%.0f,%.0f to %.0f,%.0f", q.x1, q.y1, q.x2, q.y2)
end
local function checked(t)
    local st = t and t.SelectedTexture
    return st ~= nil and st.IsShown ~= nil and st:IsShown() == true
end

--------------------------------------------------------------------------------
-- The window's state
--------------------------------------------------------------------------------

-- Each native tab: shown, its skill line, checked, where it sits.
local function tabsText()
    local f = frame()
    if not f then return "no ProfessionsFrame" end
    local parts = {}
    for _, key in ipairs(NATIVE) do
        local t = f[key]
        if t and t:IsShown() then
            parts[#parts + 1] = string.format("%s%s line %s %s", key, checked(t) and "*" or "",
                show(t.skillLine), rectText(rect(t)))
        end
    end
    return #parts .. " shown: " .. table.concat(parts, "; ")
end

local function pagesText()
    local f = frame()
    if not f then return "no ProfessionsFrame" end
    local parts = {}
    for _, key in ipairs(PAGES) do
        local p = f[key]
        parts[#parts + 1] = key .. " " .. (p and (show(p:IsShown()) .. " level " .. show(p:GetFrameLevel())) or "absent")
    end
    parts[#parts + 1] = "selectedSkillLine " .. show(f.selectedSkillLine)
    parts[#parts + 1] = "ours " .. show(ui and ui.page:IsShown())
    return table.concat(parts, ", ")
end

-- The highest frame level under Blizzard's two pages.
local function topLevel()
    local f = frame()
    local best, seen = 0, 0
    local function walk(fr, depth)
        seen = seen + 1
        local ok, lvl = pcall(function() return fr:GetFrameLevel() end)
        if ok and type(lvl) == "number" and lvl > best then best = lvl end
        if depth < 8 then for _, c in ipairs({ fr:GetChildren() }) do walk(c, depth + 1) end end
    end
    for _, key in ipairs(PAGES) do
        local p = f and f[key]
        if p then walk(p, 0) end
    end
    return best, seen
end

local function professions()
    local fn = get("GetProfessions")
    if not fn then return "GetProfessions absent" end
    local list = { fn() }
    local parts = {}
    for i = 1, 7 do
        local idx = list[i]
        if idx then
            local info = { pcall(get("GetProfessionInfo") or error, idx) }
            parts[#parts + 1] = string.format("[%d] line %s %s/%s", i, show(info[8]), show(info[4]), show(info[5]))
        end
    end
    return #parts .. " professions: " .. table.concat(parts, ", ")
end

local function state(label)
    local text = tabsText() .. " | " .. pagesText()
    say((label or "state") .. ": " .. text)
    return true, text
end

--------------------------------------------------------------------------------
-- Our tab and page
--------------------------------------------------------------------------------

-- The native tab Blizzard's own RightTabSelected would check now: the
-- overview on the book page, else the selected profession's.
local function nativeSelected(f)
    if f.BookPage and f.BookPage:IsShown() then return f.ProfessionsOverviewTab end
    for i = 2, #NATIVE do
        local t = f[NATIVE[i]]
        if t and t:IsShown() and t.skillLine ~= nil and t.skillLine == f.selectedSkillLine then return t end
    end
end

local function setNative(f, restore)
    local sel = restore and nativeSelected(f) or nil
    for _, key in ipairs(NATIVE) do
        local t = f[key]
        if t and t.SetChecked then Probe:Try("SetChecked " .. key, t.SetChecked, t, t == sel) end
    end
    return sel
end

local function hidePage(why, restore)
    if not (ui and ui.page:IsShown()) then return end
    ui.page:Hide()
    if ui.tab then ui.tab:SetChecked(false) end
    A.hideWhy, A.hideN = why, A.hideN + 1
    local f = frame()
    local sel = (restore and f and f:IsShown()) and setNative(f, true) or nil
    say("our page hidden: " .. why .. (restore and (", checkmark back on " .. show(sel and (sel.skillLine or "overview"))) or ""))
end

local function signal(what, dismiss)
    A.sigN = A.sigN + 1
    A.since[what] = (A.since[what] or 0) + 1
    local ours = ui ~= nil and ui.page:IsShown()
    if dismiss and ours then hidePage(what) end
end

-- Whether `fr`'s anchors lead to `target`: a tab another addon hung under
-- ours is never one ours goes under (FinderTab's rule).
local function reaches(fr, target, depth)
    if fr == target then return true end
    if depth > 10 or type(fr) ~= "table" or not fr.GetPoint then return false end
    for i = 1, tonumber(fr:GetNumPoints()) or 1 do
        local _, rel = fr:GetPoint(i)
        if type(rel) == "table" and rel ~= frame() and reaches(rel, target, depth + 1) then return true end
    end
    return false
end

-- 2 px under the lowest shown side tab of the chain, Blizzard's or another
-- addon's (AltStable's hangs under the last profession tab), as FinderTab
-- does. The column is the overview tab's left edge, which follows a drawer
-- that moved it. A tab anchored to the window and not to the chain
-- (WhatsTraining's "?", run #645) stays behind when a drawer moves the chain,
-- so ours never hangs under it.
local TAB_EDGE = 8
local function lowestTab(f)
    local overview = f.ProfessionsOverviewTab
    local edge = overview and overview:IsShown() and overview:GetLeft() or f:GetRight()
    if type(edge) ~= "number" then return nil end
    local low, bottom
    for _, c in ipairs({ f:GetChildren() }) do
        if c ~= ui.tab and c ~= ui.page and c:IsShown() and not reaches(c, ui.tab, 0)
           and (overview == nil or reaches(c, overview, 0)) then
            local l, b = c:GetLeft(), c:GetBottom()
            if type(l) == "number" and type(b) == "number" and math.abs(l - edge) <= TAB_EDGE
               and (bottom == nil or b < bottom) then
                low, bottom = c, b
            end
        end
    end
    return low
end

local function place()
    if not ui then return end
    local f = frame()
    local low = lowestTab(f)
    ui.tab:ClearAllPoints()
    if low then ui.tab:SetPoint("TOPLEFT", low, "BOTTOMLEFT", 0, -2)
    else ui.tab:SetPoint("TOPLEFT", f, "TOPRIGHT", 0, -60) end
    return low
end

-- What draws over our page: shown frames inside the window at a higher
-- strata than ours (the rank bar is HIGH, Blizzard_ProfessionsCrafting.xml:197;
-- FinderTab covers the Who search box with a band at HIGH for the same reason).
local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6,
                 FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
local function nameOf(fr)
    local ok, n = pcall(function() return fr:GetDebugName() end)
    if ok and type(n) == "string" and n ~= "" then return n end
    return tostring(fr.GetObjectType and fr:GetObjectType() or "frame")
end
local function above()
    local f = frame()
    local mine = STRATA[ui.page:GetFrameStrata()] or 3
    local found = {}
    local function walk(fr, depth)
        if fr == ui.page then return end
        local s = STRATA[fr:GetFrameStrata()] or 0
        if s > mine and fr:IsVisible() then
            found[#found + 1] = nameOf(fr) .. " " .. tostring(fr:GetFrameStrata()) .. " " .. rectText(rect(fr))
            return
        end
        if depth < 10 then for _, c in ipairs({ fr:GetChildren() }) do walk(c, depth + 1) end end
    end
    for _, c in ipairs({ f:GetChildren() }) do walk(c, 1) end
    A.over = found
    return found
end

-- Every side tab along the column, with its icon: Blizzard's, ours, any addon's.
local function sideTabs()
    local f = frame()
    local overview = f.ProfessionsOverviewTab
    local edge = overview and overview:GetLeft() or f:GetRight()
    local parts = {}
    for _, c in ipairs({ f:GetChildren() }) do
        local l = c:GetLeft()
        if c:IsShown() and type(l) == "number" and type(edge) == "number" and math.abs(l - edge) <= 8 then
            local icon = c.Icon and c.Icon.GetTexture and c.Icon:GetTexture()
            local who = c == ui.tab and "ours" or "another addon's"
            for _, key in ipairs(NATIVE) do if f[key] == c then who = key end end
            parts[#parts + 1] = who .. " icon " .. show(icon) .. " " .. rectText(rect(c))
        end
    end
    say("side tabs: " .. table.concat(parts, "; "))
    return #parts
end

local function showPage(how)
    local f = frame()
    if not (ui and f and f:IsShown()) then return false, "the profession window isn't shown" end
    local top, seen = topLevel()
    ui.page:SetFrameStrata(f:GetFrameStrata())
    ui.page:SetFrameLevel(math.min(top + 1, 9000))
    -- A path's signals count from our page's show: what the owner did before
    -- (opening a profession) is not the step's action.
    A.since = {}
    A.under = { line = f.selectedSkillLine, book = f.BookPage ~= nil and f.BookPage:IsShown() }
    A.tabLine, A.link = nil, nil
    ui.page:Show()
    ui.tab:SetChecked(true)
    setNative(f, false)
    local okF, fo = pcall(get("GetCurrentKeyBoardFocus") or error)
    if okF and type(fo) == "table" and fo.ClearFocus and fo ~= ui.page then
        fo:ClearFocus()
        say("cleared a covered edit box's focus")
    end
    A.showN = A.showN + 1
    local over = above()
    say(string.format("our page shown (%s): level %d (highest under the pages %d, %d frames); over it: %s", how,
        ui.page:GetFrameLevel(), top, seen, #over > 0 and table.concat(over, "; ") or "nothing"))
    return true, how
end

local function hookNative(f)
    for _, key in ipairs(NATIVE) do
        local t = f[key]
        if t and t.HookScript then
            Probe:Try("HookScript OnMouseUp " .. key, t.HookScript, t, "OnMouseUp", function(_, button)
                -- Blizzard's own test (SidePanelTabButtonMixin): the left button, released over the tab.
                local over = t:IsMouseOver()
                if button == "LeftButton" and over then A.tabLine = t.skillLine or "overview" end
                signal("mouseup " .. key .. (button == "LeftButton" and over and "" or " (ignored)"),
                    button == "LeftButton" and over)
            end)
        end
    end
    for _, key in ipairs(PAGES) do
        local p = f[key]
        if p and p.HookScript then
            Probe:Try("HookScript OnShow " .. key, p.HookScript, p, "OnShow", function() signal("show " .. key, true) end)
        end
    end
    -- A tradeskill link's own click, told apart from what it causes. A chat
    -- link's click fires "ChatFrame.OnHyperlinkClick" (chatFrame, link, text,
    -- button) for every link type (ChatFrame.lua:20, 71139); "SetItemRef" is
    -- fired for addon: links only (ItemRefHandlersShared.lua:281, Codex #80).
    local registry = get("EventRegistry")
    if registry and registry.RegisterCallback then
        Probe:Try("EventRegistry ChatFrame.OnHyperlinkClick", registry.RegisterCallback, registry,
            "ChatFrame.OnHyperlinkClick", function(_, _, link)
            if type(link) == "string" and link:sub(1, 6) == "trade:" then A.link = true; signal("link clicked", false) end
        end, A)
    end
    -- Another addon's page in this window (WhatsTraining's, from its "?" tab):
    -- ours closes when it shows.
    local other = get("WhatsTrainingCraftingPage")
    if type(other) == "table" and other.HookScript then
        Probe:Try("HookScript OnShow WhatsTrainingCraftingPage", other.HookScript, other, "OnShow",
            function() signal("show WhatsTrainingCraftingPage", true) end)
        say("WhatsTraining's page hooked")
    end
    f:HookScript("OnShow", function()
        A.reopen = { ours = ui ~= nil and ui.page:IsShown() }
        signal("window shown", false)
        place()
        C_Timer.After(0, function() if ui then place() end end)
    end)
    f:HookScript("OnHide", function()
        signal("window hidden", false)
        hidePage("window hidden")
    end)
end

local function onEvent(_, event, ...)
    if event == "ITEM_DATA_LOAD_RESULT" then
        local id, ok = ...
        local it = A.items and A.items.byId[id]
        if it and it.answer == nil then
            it.answer = { ok = ok == true, ms = now() - it.at, sync = it.requesting == true }
            A.items.answered = A.items.answered + 1
        end
        return
    end
    if event == "SPELL_DATA_LOAD_RESULT" then
        local id, ok = ...
        local s = A.spells and A.spells[id]
        if s and s.answer == nil then
            local okN, n = pcall(get("C_Spell.GetSpellName") or error, id)
            s.answer = { ok = ok == true, name = okN and n ~= nil }
        end
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        local f = frame()
        A.combat = { window = f ~= nil and f:IsShown(), ours = ui ~= nil and ui.page:IsShown(), tab = ui ~= nil and ui.tab:IsShown() }
        say("combat starts: window " .. show(A.combat.window) .. ", our page " .. show(A.combat.ours))
    elseif event == "PLAYER_REGEN_ENABLED" and A.combat then
        A.combat.ended = true
        say("combat ends: " .. pagesText())
    end
    local dismiss = false
    for _, e in ipairs(EVENTS) do if e == event then dismiss = true end end
    signal(event, dismiss)
    if event == "SKILL_LINES_CHANGED" then C_Timer.After(0, function() if ui then place() end end) end
end

local function listen()
    if events then return end
    events = CreateFrame("Frame")
    events:SetScript("OnEvent", onEvent)
    local all = {}
    for _, e in ipairs(EVENTS) do all[#all + 1] = e end
    for _, e in ipairs(WATCH) do all[#all + 1] = e end
    Probe:RegisterEvents(events, all)
    L.onBlocked(function(event, addon, func)
        A.blocked = A.blocked + 1
        say("blocked: " .. show(event) .. " " .. show(addon) .. " " .. show(func))
    end)
end

-- The rank bars are HIGH strata (the crafting page's RankBar, the overview's
-- five status bars): no level of our page covers them (run #645). One frame
-- of ours over each, WhatsTraining's recipe (MIT): HIGH, the bar's level
-- + 10, on its border with 2 px to spare, clipped, painted like the page.
local function barsOf(f)
    local bars = {}
    local rank = f.CraftingPage and f.CraftingPage.RankBar
    if rank then bars[#bars + 1] = { "RankBar", rank } end
    local content = f.BookPage and f.BookPage.ProfessionsContentFrame
    for _, key in ipairs({ "PrimaryProfession1", "PrimaryProfession2", "SecondaryProfession1",
                           "SecondaryProfession2", "SecondaryProfession3" }) do
        local bar = content and content[key] and content[key].StatusBar
        if bar then bars[#bars + 1] = { key, bar } end
    end
    return bars
end
local function makeCovers(f, page)
    local covers, names = {}, {}
    for _, b in ipairs(barsOf(f)) do
        local bar = b[2]
        local edge = bar.Border or bar
        local cover = CreateFrame("Frame", nil, page)
        cover:SetPoint("TOPLEFT", edge, "TOPLEFT", -2, 2)
        cover:SetPoint("BOTTOMRIGHT", edge, "BOTTOMRIGHT", 2, -2)
        cover:SetFrameStrata("HIGH")
        cover:SetFrameLevel(math.min((bar:GetFrameLevel() or 0) + 10, 9000))
        if cover.SetClipsChildren then cover:SetClipsChildren(true) end
        cover:EnableMouse(true)
        local t = cover:CreateTexture(nil, "BACKGROUND")
        t:SetAllPoints()
        t:SetColorTexture(0.05, 0.12, 0.2, 1)
        covers[#covers + 1], names[#names + 1] = cover, b[1]
    end
    say(#covers .. " covers over the rank bars: " .. (#names > 0 and table.concat(names, ", ") or "none found"))
    return covers
end

local function build()
    local f = frame()
    if not f then return false, "open the profession window once (the micro button)" end
    if ui then place(); return true, "built" end
    local okT, tab = Probe:Try("CreateFrame LargeSideTabButtonTemplate", CreateFrame, "Frame", nil, f,
        "LargeSideTabButtonTemplate")
    if not (okT and tab) then return false, "no LargeSideTabButtonTemplate" end
    tab.Icon:SetTexture("Interface\\AddOns\\ParsePartout\\Media\\Logo")
    tab.Icon:SetSize(30, 30)
    tab.Icon:SetTexCoord(0.03125, 0.96875, 0.03125, 0.96875)
    tab:SetCustomOnMouseUpHandler(function(_, button, upInside)
        if button == "LeftButton" and upInside then showPage("our tab") end
    end)
    local page = CreateFrame("Frame", nil, f)
    page:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -21)
    page:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
    page:EnableMouse(true)
    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel", function() end)
    local bg = page:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.12, 0.2, 0.97)
    local label = page:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    label:SetPoint("CENTER")
    label:SetText("PartoutProbe : page Artisans de test")
    page:Hide()
    local covers = makeCovers(f, page)
    ui = { tab = tab, page = page, covers = covers }
    if not hooked then hooked = true; hookNative(f) end
    listen()
    local low = place()
    say("window " .. string.format("%.0f x %.0f", f:GetWidth() or 0, f:GetHeight() or 0) .. ", strata "
        .. show(f:GetFrameStrata()) .. ", level " .. show(f:GetFrameLevel()))
    local under = "the window's corner"
    for _, key in ipairs(NATIVE) do if low and f[key] == low then under = key end end
    if low and under == "the window's corner" then under = "another addon's tab" end
    say("our tab under " .. under .. ": " .. rectText(rect(tab)))
    local loaded = get("C_AddOns.IsAddOnLoaded")
    say("Skilled loaded " .. show(loaded and loaded("Skilled")) .. ", AltStable loaded " .. show(loaded and loaded("AltStable")))
    state("built")
    sideTabs()
    return true, tabsText()
end

--------------------------------------------------------------------------------
-- Paths: each counts the signals since the step began
--------------------------------------------------------------------------------

local function mark()
    A.base = { show = A.showN, hide = A.hideN }
    A.since = {}
    return true
end
local function sinceText()
    local parts = {}
    for k, n in pairs(A.since) do parts[#parts + 1] = k .. (n > 1 and (" x" .. n) or "") end
    table.sort(parts)
    return #parts > 0 and table.concat(parts, ", ") or "no signal"
end
-- Our page was shown since the step began, then dismissed.
local function dismissed()
    if not ui then return false, "not built" end
    if A.showN > (A.base.show or 0) and A.hideN > (A.base.hide or 0) and not ui.page:IsShown() then
        return true, "dismissed by " .. show(A.hideWhy) .. "; signals: " .. sinceText()
    end
    if ui.page:IsShown() then return false, "our page shows: now do the step's action" end
    return false, "click our tab (Guilde, under Blizzard's)"
end
-- Whether the dismissal came from the step's own action (Codex, #80): `want`
-- lists what the dismissing signal must start with, `deny` the signals that
-- mean another way out was taken (a tab clicked during a cast step, Esc
-- during the link's). Either one failing makes the attempt inconclusive.
local function starts(s, prefixes)
    for _, p in ipairs(prefixes or {}) do
        if type(s) == "string" and s:sub(1, #p) == p then return p end
    end
end
local function verdict(rule)
    local ok, d = dismissed()
    if not ok or not rule then return ok, d end
    if rule.want and not starts(A.hideWhy, rule.want) then
        return false, "inconclusive: not dismissed by the step's action (" .. table.concat(rule.want, " or ") .. "): " .. d
    end
    for sig in pairs(A.since) do
        local hit = starts(sig, rule.deny)
        if hit then return false, "inconclusive: " .. hit .. " came first or with it: " .. d end
    end
    -- Which profession: the tab clicked (tab) or the one shown after (shown),
    -- against the one under our page when it opened.
    local under = A.under and A.under.line
    if rule.tab then
        local same = A.tabLine ~= nil and A.tabLine == under
        if A.tabLine == nil or (rule.tab == "same") ~= same then
            return false, string.format("inconclusive: the tab clicked was %s, the profession under our page %s (the step wants the %s one): %s",
                show(A.tabLine), show(under), rule.tab, d)
        end
    end
    if rule.shown then
        local f = frame()
        local now = f and f.selectedSkillLine
        if (rule.shown == "same") ~= (now ~= nil and now == under) then
            return false, string.format("inconclusive: the profession shown now is %s, under our page it was %s (the step wants the %s one): %s",
                show(now), show(under), rule.shown, d)
        end
    end
    if rule.link and not A.link then
        return false, "inconclusive: no tradeskill link was clicked: " .. d
    end
    return true, d
end
local function path(text, screenshot, rule)
    return { text = text .. "\nThe step ends by itself once our page is gone; press Done if it stays.",
        when = mark, wait = dismissed, timeout = 180, screenshot = screenshot,
        check = function()
            local ok, d = verdict(rule)
            say("path: " .. d .. " | " .. tabsText())
            return ok and not ui.page:IsShown(), d
        end }
end
-- Ways out that aren't a step's action: a native tab, the window closed.
local CLICKS = { "mouseup Professions", "show BookPage", "TRADE_SKILL_CLOSE", "window hidden", "show WhatsTraining" }
local RULES = {
    selectedTab = { want = { "mouseup Professions", "show CraftingPage", "TRADE_SKILL_SHOW" }, tab = "same",
                    deny = { "mouseup ProfessionsOverviewTab", "show BookPage", "TRADE_SKILL_CLOSE", "window hidden" } },
    overview = { want = { "mouseup ProfessionsOverviewTab", "show BookPage" },
                 deny = { "TRADE_SKILL_CLOSE", "window hidden" } },
    otherTab = { want = { "mouseup Professions", "show CraftingPage", "TRADE_SKILL_SHOW" }, tab = "other",
                 deny = { "mouseup ProfessionsOverviewTab", "show BookPage", "TRADE_SKILL_CLOSE", "window hidden" } },
    -- A cast or a link: whatever dismisses, never a click or a close; a cast
    -- is never a link click, and the link step needs the link's own click.
    castSame = { deny = { "link clicked", unpack(CLICKS) }, shown = "same" },
    castOther = { deny = { "link clicked", unpack(CLICKS) }, shown = "other" },
    link = { deny = CLICKS, link = true },
    whatsTraining = { want = { "show WhatsTrainingCraftingPage" }, deny = { "TRADE_SKILL_CLOSE", "window hidden" } },
}

-- The kill switch's path (F13): ours closes with no native selection, and
-- the native tab of the page underneath gets its checkmark back.
local function switchOff()
    if not (ui and ui.page:IsShown()) then return false, "show our page first (our tab)" end
    hidePage("switch off", true)
    local f = frame()
    local sel = nativeSelected(f)
    return sel ~= nil and checked(sel), "checked after: " .. tabsText()
end

local function printLink()
    local fn = get("C_TradeSkillUI.GetTradeSkillListLink")
    local ok, link = pcall(fn or error)
    if not (ok and type(link) == "string") then return false, "no link (open one of your professions first): " .. show(link) end
    L.stimulus("lien de métier (test du probe) : " .. link)
    return true, "printed"
end

--------------------------------------------------------------------------------
-- The drawer: the overview tab's anchor moved and put back
--------------------------------------------------------------------------------

local function points(t)
    local out = {}
    for i = 1, t:GetNumPoints() do out[i] = { t:GetPoint(i) } end
    return out
end
local function pointsText(list)
    local parts = {}
    for _, p in ipairs(list) do parts[#parts + 1] = string.format("%s %s %.0f,%.0f", show(p[1]), show(p[3]), p[4] or 0, p[5] or 0) end
    return table.concat(parts, "; ")
end

local function drawerOpen()
    local f = frame()
    local t = f and f.ProfessionsOverviewTab
    if not t then return false, "no overview tab" end
    if not A.saved then A.saved = points(t) end
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", f, "TOPRIGHT", DRAWER_WIDTH, -60)
    if not A.drawer then
        local d = CreateFrame("Frame", nil, f)
        d:SetPoint("TOPLEFT", f, "TOPRIGHT", 0, -30)
        d:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", 0, 30)
        d:SetWidth(DRAWER_WIDTH - 4)
        local bg = d:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.2, 0.15, 0.05, 0.95)
        A.drawer = d
    end
    A.drawer:Show()
    say("drawer open: was " .. pointsText(A.saved) .. ", now " .. pointsText(points(t)))
    return true, tabsText()
end
local function drawerHeld()
    local t = frame().ProfessionsOverviewTab
    local p = points(t)[1]
    local ok = p ~= nil and p[1] == "TOPLEFT" and math.abs((p[4] or 0) - DRAWER_WIDTH) < 0.5
    return ok, "after the refresh: " .. pointsText(points(t)) .. " | " .. tabsText()
end
local function drawerClose()
    local f = frame()
    local t = f and f.ProfessionsOverviewTab
    if not (t and A.saved) then return false, "nothing to put back" end
    t:ClearAllPoints()
    for _, p in ipairs(A.saved) do t:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
    if A.drawer then A.drawer:Hide() end
    local back = pointsText(points(t))
    local same = back == pointsText(A.saved)
    A.saved = nil
    return same, "put back: " .. back
end

--------------------------------------------------------------------------------
-- Names, items, cost
--------------------------------------------------------------------------------

local function names()
    local loaded = get("C_AddOns.IsAddOnLoaded")
    local ah = loaded and loaded("Blizzard_AuctionHouseUI")
    local missing = {}
    for _, g in ipairs(AH_GLOBALS) do
        local v = get(g)
        if type(v) == "string" then say(g .. " = " .. show(v)) else missing[#missing + 1] = g end
    end
    local classInfo, subInfo = get("C_Item.GetItemClassInfo"), get("C_Item.GetItemSubClassInfo")
    local nSub = 0
    for _, c in ipairs(CLASSES) do
        local okC, name = pcall(classInfo or error, c)
        local subs = {}
        for s = 0, SUBS do
            local okS, sname = pcall(subInfo or error, c, s)
            if okS and type(sname) == "string" and sname ~= "" then subs[#subs + 1] = s .. "=" .. sname; nSub = nSub + 1 end
        end
        say(string.format("class %d %s: %s", c, show(okC and name), table.concat(subs, ", ")))
    end
    local text = string.format("auction house loaded %s; %d of %d AUCTION_* globals present%s; %d subclass names",
        show(ah), #AH_GLOBALS - #missing, #AH_GLOBALS, #missing > 0 and (" (missing " .. table.concat(missing, ", ") .. ")") or "", nSub)
    say(text)
    return #missing == 0, text
end

local function coldItems()
    local instant, inv, name, request = get("C_Item.GetItemInfoInstant"), get("C_Item.GetItemInventoryTypeByID"),
        get("C_Item.GetItemNameByID"), get("C_Item.RequestLoadItemDataByID")
    A.items = { byId = {}, list = {}, answered = 0, asked = 0, instant = 0, named = 0 }
    local ids = {}
    for _, id in ipairs(COLD) do ids[#ids + 1] = id end
    ids[#ids + 1] = NO_ITEM
    for _, id in ipairs(ids) do
        -- pcall's tuple: ok, itemID, itemType, itemSubType, itemEquipLoc, icon, classID, subClassID.
        local p = Probe.Pack(pcall(instant or error, id))
        local okN, nm = pcall(name or error, id)
        local it = { id = id, named = okN and nm ~= nil }
        if p[1] and p[2] ~= nil then A.items.instant = A.items.instant + 1 end
        local okI, invType = pcall(inv or error, id)
        it.inv = okI and invType or nil
        say(string.format("item %d: instant %s, class %s sub %s equip %s | inventory type %s | name cached %s",
            id, p[1] and (p[2] ~= nil and "answered" or "nothing") or ("error " .. show(p[2])), show(p[7]), show(p[8]),
            show(p[5]), show(it.inv), show(it.named)))
        if it.named then A.items.named = A.items.named + 1 end
        A.items.byId[id], A.items.list[#A.items.list + 1] = it, it
        if not it.named then
            it.at, it.requesting = now(), true
            A.items.asked = A.items.asked + 1
            Probe:Try("RequestLoadItemDataByID " .. id, request, id)
            it.requesting = false
        end
    end
    A.spells = {}
    local spellName, spellReq = get("C_Spell.GetSpellName"), get("C_Spell.RequestLoadSpellData")
    for _, id in ipairs(ENCHANTS) do
        local okN, n = pcall(spellName or error, id)
        A.spells[id] = { named = okN and n ~= nil }
        if not A.spells[id].named then Probe:Try("RequestLoadSpellData " .. id, spellReq, id) end
    end
    local text = string.format("%d items, %d placed at once, %d names already cached, %d requested",
        #ids, A.items.instant, A.items.named, A.items.asked)
    say(text)
    return A.items.instant >= #COLD, text
end

local function itemsAnswered()
    local it = A.items
    if not it then return false, "not run" end
    if it.answered < it.asked then return false, it.answered .. " of " .. it.asked .. " answered" end
    return true, it.answered .. " answered"
end
local function itemsReport()
    local it = A.items
    if not it then return false, "not run" end
    local ok, failed, sync, slowest = 0, 0, 0, 0
    for _, x in ipairs(it.list) do
        local a = x.answer
        if a then
            if a.ok then ok = ok + 1 else failed = failed + 1 end
            if a.sync then sync = sync + 1 end
            if a.ms > slowest then slowest = a.ms end
        end
    end
    local spellsNamed = 0
    for _, s in pairs(A.spells or {}) do if s.named or (s.answer and s.answer.name) then spellsNamed = spellsNamed + 1 end end
    local noItem = it.byId[NO_ITEM] and it.byId[NO_ITEM].answer
    local text = string.format("%d of %d asked answered: %d loaded, %d failed (the id no item has: %s), %d synchronous, slowest %.0f ms; enchantment names %d of %d",
        it.answered, it.asked, ok, failed, noItem and (noItem.ok and "loaded" or "failed") or "no answer", sync, slowest,
        spellsNamed, #ENCHANTS)
    say(text)
    return true, text
end

-- The crafters index (CRAFTERS.md section 5): spell -> { armory id, skill },
-- from the pack Parse Partout accepted.
local function buildIndex(data)
    local index, pairsN = {}, 0
    for id, c in pairs(data.chars or {}) do
        for _, p in ipairs(c.p or {}) do
            local skill, recipes = p[2], p[4]
            for _, spell in ipairs(recipes or {}) do
                local list = index[spell]
                if not list then list = {}; index[spell] = list end
                list[#list + 1] = { id, skill }
                pairsN = pairsN + 1
            end
        end
    end
    return index, pairsN
end

local function packData()
    local data = get("ParsePartout.Armory.Data")
    local ok, d = pcall(data or error)
    return ok and type(d) == "table" and d or nil
end
local function packReady()
    local shown = get("ParsePartout.Armory.Shown")
    if shown then pcall(shown) end
    if packData() then return true, "the pack is loaded" end
    return false, "waiting for the Armory pack (Parse Partout, its switch on, out of combat)"
end
local function cost()
    local d = packData()
    if not d then return false, "no pack" end
    local runs = {}
    local spells, pairsN
    for i = 1, 3 do
        collectgarbage("collect")
        local kb0, t0 = collectgarbage("count"), now()
        local index, n = buildIndex(d)
        local ms = now() - t0
        local kb = collectgarbage("count") - kb0
        spells = 0
        for _ in pairs(index) do spells = spells + 1 end
        pairsN = n
        runs[i] = string.format("%.1f ms %.0f KB", ms, kb)
    end
    local chars = 0
    for _ in pairs(d.chars or {}) do chars = chars + 1 end
    A.cost = string.format("%d characters, %d recipe spells, %d pairs: %s", chars, spells, pairsN, table.concat(runs, "; "))
    say("index: " .. A.cost)
    return true, A.cost
end

--------------------------------------------------------------------------------
-- The taint log
--------------------------------------------------------------------------------

-- Each write is read back (SetCVar's own `success` can be false, and a
-- pcall's true says only that it didn't throw: Codex, #80). The value found
-- before is kept until the restore is read back, so a failed restore can be
-- tried again.
local function setTaintLog(on)
    local d = db()
    local getC, setC = get("C_CVar.GetCVar"), get("C_CVar.SetCVar")
    local function read()
        local ok, v = pcall(getC or error, "taintLog")
        return ok and v ~= nil and tostring(v) or nil
    end
    local want
    if on then
        if d and d.taintPrev == nil then d.taintPrev = read() or "0" end
        want = "1"
    else
        want = d and d.taintPrev or "0"
    end
    local okS, success = pcall(setC or error, "taintLog", want)
    local now = read()
    if not (okS and success ~= false and now == want) then
        return false, string.format("taintLog not set to %s: SetCVar %s, reads %s", want,
            okS and show(success) or ("threw " .. show(success)), show(now))
    end
    if not on and d then d.taintPrev = nil end
    return true, "taintLog " .. now
end

--------------------------------------------------------------------------------
-- The procedure
--------------------------------------------------------------------------------

-- A taint button's step stays (Retry) until the write reads back: the
-- experiment never starts uninstrumented, nor the cleanup ends unrestored.
local function taintStep(on)
    local ok, text = setTaintLog(on)
    if not ok then error(text, 0) end
    return true, text
end
local function windowShown()
    local f = frame()
    if f and f:IsShown() then return true, "shown" end
    return false, "waiting for the profession window"
end
local function blockedNone() return A.blocked == 0, A.blocked .. " blocked" end

Probe:Command("artisans", function() state("now") end, "the profession window's tabs and pages now (#8)")

local steps = {
    title = "Guild crafters (#8): our tab in the profession window, its paths, the drawer, names, items, cost",
    rev = 3,
    { text = "Before anything else this session: don't open the auction house. Measuring the auction house's names and items nobody has seen yet.",
      auto = true, run = function()
          listen()
          local okN, n = names()
          local _, i = coldItems()
          return okN, n .. " | " .. i
      end },
    { text = "Waiting for the items' answers.", wait = itemsAnswered, timeout = 20, check = itemsReport },
    { text = "Open the profession window (the micro button), then press Build: our test tab appears under Blizzard's.",
      button = "Build", run = build, check = function() return ui ~= nil, tabsText() end, screenshot = "artisans tab" },
    { text = "The professions this character knows.", auto = true, run = function() local t = professions(); say(t); return true, t end },
    path("Open one of your professions (its tab). Click our tab, then click that same profession's tab again (the one selected under ours).",
        "artisans after the selected tab", RULES.selectedTab),
    path("Click our tab, then click the overview tab (the book, at the top).", nil, RULES.overview),
    path("Click our tab, then click the overview tab again (selected under ours).", nil, RULES.overview),
    path("Click our tab, then another profession's tab. (Skip if you have only one.)", nil, RULES.otherTab),
    path("Open a profession. Click our tab, then cast that same profession from your spellbook or an action bar.", nil, RULES.castSame),
    path("Click our tab, then cast another profession from your spellbook or an action bar. (Skip if you have only one.)", nil, RULES.castOther),
    { text = "Open a profession, then press Link: its link is printed in chat.", button = "Link", run = printLink },
    path("Click our tab, then click the link in chat.", nil, RULES.link),
    { text = "Click our tab, then press Off: our page closes as Parse Partout's switch would (no native selection).",
      button = "Off", run = switchOff, check = function() return ui ~= nil and not ui.page:IsShown(), tabsText() end,
      screenshot = "artisans after off" },
    { text = "Is the tab of the page you see checked (highlighted), and only that one?", ask = true },
    { text = "Click our tab, then press Esc (the window closes). Open it again with the micro button.",
      when = function() mark(); A.reopen = nil; return true end,
      wait = function()
          if A.reopen then return true, "reopened, our page shown at the reopen " .. show(A.reopen.ours) end
          return false, "waiting for the reopen"
      end, timeout = 180, check = function() return A.reopen ~= nil and not A.reopen.ours and not ui.page:IsShown(), tabsText() end,
      screenshot = "artisans reopened" },
    { text = "Optional (Skip if not at a trainer): with our page shown, learn a free profession (Cooking, First Aid, Fishing).",
      when = mark, wait = function()
          if (A.since.SKILL_LINES_CHANGED or 0) > 0 then return true, "learned; signals: " .. sinceText() end
          return false, "waiting for SKILL_LINES_CHANGED"
      end, timeout = 300, check = function() return not ui.page:IsShown(), sinceText() .. " | " .. tabsText() end },
    { text = "Press Taint on: the taint log stays on until the end (Finish turns it off; /fp partout taintoff if you stop early).",
      button = "Taint on", run = function() return taintStep(true) end },
    { text = "Click our tab. Then click and scroll where Blizzard's controls sit under it (the recipe list, the search box, Create).\nDid any of Blizzard's controls react?", ask = true },
    { text = "Close our page (a native tab). Now use the window: search a recipe, select one, craft one if you can, open the overview.\nDid any error or \"blocked\" message appear?",
      ask = true, check = blockedNone },
    { text = "Close AltStable's Skills drawer if it is out (its tab). Then press Drawer: the overview tab and the tabs under it move right, a brown test drawer in the gap.",
      button = "Drawer", run = drawerOpen, screenshot = "artisans drawer" },
    { text = "Cast one of your professions (the spellbook or a bar), so Blizzard refreshes its tabs.",
      event = "TRADE_SKILL_SHOW", check = drawerHeld, screenshot = "artisans drawer after refresh" },
    { text = "Press Back: the tabs go back to their place.", button = "Back", run = drawerClose, screenshot = "artisans drawer closed" },
    { text = "Building the crafters index from the Armory pack (Parse Partout loads it, out of combat).",
      wait = packReady, timeout = 30 },
    { text = "Measuring the index (three builds).", auto = true, run = cost },
    { text = "Open the profession window, click our tab, then start a fight (a monster or a training dummy).",
      when = function() A.combat = nil; return true end,
      wait = function() return A.combat ~= nil, "waiting for combat" end, timeout = 300 },
    { text = "In combat: click a native tab, then our tab, then close the window with Esc.\nDid any error or \"blocked\" message appear?",
      ask = true, check = blockedNone },
    { text = "Leave combat.", wait = function() return A.combat and A.combat.ended, "waiting for the end of combat" end, timeout = 300,
      check = function() return true, tabsText() end },
    { text = "Press Taint off: the taint log goes back as it was.", button = "Taint off", run = function() return taintStep(false) end },
    { text = "Type /reload to save the results.", reload = true },
}
Probe:Steps("artisans", steps)
Probe:Command("taintoff", function() say(select(2, setTaintLog(false))) end, "the artisans procedure's taint log back as it was (#8)")

-- What run #645 left open (docs/FOREVER-PROBE.md, C2 and C3): the paths whose
-- step ended before our tab was clicked, the covers over the rank bars, and
-- WhatsTraining's page.
local OURS = "First click our tab, the lowest one (the guild bag): the blue test page shows. Then "
local function wtLoaded()
    local loaded = get("C_AddOns.IsAddOnLoaded")
    local ok, yes = pcall(loaded or error, "WhatsTraining")
    return ok and yes == true, "WhatsTraining isn't loaded"
end
local steps2 = {
    title = "Guild crafters (#8), the rest: four paths, the covers over the rank bars, WhatsTraining's page",
    rev = 1,
    { text = "Open the profession window (the micro button), then press Build: our test tab appears at the bottom of the tab column.",
      button = "Build", run = function() listen(); return build() end,
      check = function() return ui ~= nil, tabsText() end, screenshot = "artisans2 tab" },
    path("Open one of your professions (its tab). " .. OURS .. "click another profession's tab.", nil, RULES.otherTab),
    path("Open one of your professions. " .. OURS .. "cast that same profession (the spellbook or an action bar).", nil, RULES.castSame),
    path(OURS .. "cast another of your professions (the spellbook or an action bar).", nil, RULES.castOther),
    { text = "Open one of your professions, then press Link: its link is printed in chat.", button = "Link", run = printLink },
    path(OURS .. "click the link in chat.", nil, RULES.link),
    (function()
        local s = path(OURS .. "click WhatsTraining's tab (the \"?\").", "artisans2 after whatstraining", RULES.whatsTraining)
        s.when = function()
            local ok, why = wtLoaded()
            if ok then mark() end
            return ok, why
        end
        return s
    end)(),
    { text = "Click WhatsTraining's tab (the \"?\"): its page shows. Then click our tab.\nIs WhatsTraining's page gone, only our blue page left?",
      ask = true, when = wtLoaded, screenshot = "artisans2 ours over whatstraining" },
    { text = "Open one of your professions, then click our tab.\nDoes the rank bar (\"Tailoring 175/225\") still show over the blue page?",
      ask = true, screenshot = "artisans2 rank bar covered" },
    { text = "Click the overview tab (the book, at the top), then our tab.\nDo any of the profession bars still show over the blue page?",
      ask = true, screenshot = "artisans2 overview bars covered" },
    { text = "Press Taint on: the taint log stays on until Taint off, two steps on (/fp partout taintoff if you stop early).",
      button = "Taint on", run = function() return taintStep(true) end },
    { text = "Open one of your professions and click our tab. Over the blue page: roll the mouse wheel, then click a few times on its left half, where the recipe list is underneath. Then click the profession's tab to come back.\nDid the recipe list scroll, or did another recipe get selected?",
      ask = true, check = blockedNone },
    { text = "Press Taint off: the taint log goes back as it was.", button = "Taint off", run = function() return taintStep(false) end },
    { text = "Type /reload to save the results.", reload = true },
}
Probe:Steps("artisans2", steps2)

NS._test = NS._test or {}
NS._test.artisans = { steps = steps, steps2 = steps2, A = A, verdict = verdict, RULES = RULES,
    setTaintLog = setTaintLog, taintStep = taintStep, build = build, showPage = showPage, hidePage = hidePage, mark = mark,
    dismissed = dismissed, switchOff = switchOff, names = names, coldItems = coldItems, itemsAnswered = itemsAnswered,
    itemsReport = itemsReport, buildIndex = buildIndex, cost = cost, drawerOpen = drawerOpen, drawerHeld = drawerHeld,
    drawerClose = drawerClose, onEvent = onEvent, ui = function() return ui end, nativeSelected = nativeSelected,
    COLD = COLD, NO_ITEM = NO_ITEM }
