-- PartoutProbe's artisans procedure (Tools/PartoutProbe/Artisans.lua, #8):
-- the guild crafters' test tab in the profession window. Against a stub
-- ProfessionsFrame: the tab goes under the lowest native tab, each native
-- selection dismisses the test page (a native tab's left-button release over
-- it, a page shown, the trade-skill and skill-line events), the switch's
-- path gives the checkmark back, the window's close hides it, the drawer's
-- anchor goes back as it was; the cold-item measure and the index's count.
-- Runs locally only (ForeverProbe is private; CI skips it).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

WoW.reset({ releaseNames = true })
ParsePartout, ParsePartoutDB = nil, nil
loadAddon()
loadForeverProbe()
local P = loadPartoutProbe()
newChat()
local Ar = P.artisans
check(Ar ~= nil, "Artisans.lua loads with the probe (its TOC line)")

local built, why = Ar.build()
check(not built and tostring(why):find("profession window") ~= nil, "no window yet: build says to open it")

-- Forever's ProfessionsFrame (Blizzard_Professions/Camelot/Blizzard_ProfessionsFrame.xml):
-- the overview tab, seven profession tabs chained 2 px under it, two pages.
local f = CreateFrame("Frame", "ProfessionsFrame", UIParent)
f:SetFrameStrata("MEDIUM")
f:SetSize(673, 594)
f._left, f._right, f._top, f._bottom = 100, 773, 800, 206
local keys = { "ProfessionsOverviewTab" }
for i = 1, 7 do keys[#keys + 1] = "Professions" .. i .. "Tab" end
local tabs = {}
local top = 740
for i, key in ipairs(keys) do
    local t = CreateFrame("Frame", nil, f, "LargeSideTabButtonTemplate")
    if i == 1 then t:SetPoint("TOPLEFT", f, "TOPRIGHT", 0, -60) else t:SetPoint("TOPLEFT", tabs[i - 1], "BOTTOMLEFT", 0, -2) end
    t._left, t._right, t._top, t._bottom = 773, 828, top, top - 55
    top = top - 57
    f[key], tabs[i] = t, t
    if i > 3 then t:Hide() end      -- a character with two professions
end
f.Professions1Tab.skillLine, f.Professions2Tab.skillLine = 171, 186
f.CraftingPage = CreateFrame("Frame", nil, f)
f.CraftingPage:SetFrameLevel(100)
local deep = CreateFrame("Frame", nil, CreateFrame("Frame", nil, f.CraftingPage))
deep:SetFrameLevel(140)
f.BookPage = CreateFrame("Frame", nil, f)
f.BookPage:SetFrameLevel(100)
f.BookPage:Hide()
f.selectedSkillLine = 186
-- The rank bars (HIGH): the crafting page's, and the overview's five.
f.CraftingPage.RankBar = CreateFrame("Frame", nil, f.CraftingPage)
f.CraftingPage.RankBar:SetFrameStrata("HIGH")
f.CraftingPage.RankBar:SetFrameLevel(120)
f.BookPage.ProfessionsContentFrame = CreateFrame("Frame", nil, f.BookPage)
for _, key in ipairs({ "PrimaryProfession1", "PrimaryProfession2", "SecondaryProfession1", "SecondaryProfession2", "SecondaryProfession3" }) do
    local p = CreateFrame("Frame", nil, f.BookPage.ProfessionsContentFrame)
    p.StatusBar = CreateFrame("Frame", nil, p)
    p.StatusBar:SetFrameStrata("HIGH")
    f.BookPage.ProfessionsContentFrame[key] = p
end
-- WhatsTraining's page in the same window (its "?" tab shows it).
local wtPage = CreateFrame("Frame", "WhatsTrainingCraftingPage", f)
wtPage:Hide()

built = Ar.build()
check(built, "with the window there, build makes our tab and page")

-- A blocked action reaches every procedure's count: the artisans listener
-- (started by build) never replaces the group board's (one module, Codex #80).
local G = P.groupes.G
local g0, a0 = G.blocked, Ar.A.blocked
WoW.fire("ADDON_ACTION_BLOCKED", "SomeAddon", "SomeFunction()")
eq(G.blocked, g0 + 1, "a blocked action still counts for the group board")
eq(Ar.A.blocked, a0 + 1, "  and for the artisans procedure")
local ui = Ar.ui()
local _, under = ui.tab:GetPoint(1)
eq(under, f.Professions2Tab, "our tab hangs under the lowest shown native tab")
local _, _, _, _, y = ui.tab:GetPoint(1)
eq(y, -2, "  2 px under it, as Blizzard chains its own")

-- Another addon's side tab under the last profession tab (AltStable's
-- Skills drawer tab, seen over ours in game): ours goes under it.
local other = CreateFrame("Frame", nil, f, "LargeSideTabButtonTemplate")
other:SetPoint("TOPLEFT", f.Professions2Tab, "BOTTOMLEFT", 0, -2)
other._left, other._right, other._top, other._bottom = 773, 828, 740 - 3 * 57, 740 - 3 * 57 - 55
f:Hide(); f:Show()
_, under = ui.tab:GetPoint(1)
eq(under, other, "another addon's tab there: ours under it")
-- A tab hung under ours is never one ours goes under.
local below = CreateFrame("Frame", nil, f, "LargeSideTabButtonTemplate")
below:SetPoint("TOPLEFT", ui.tab, "BOTTOMLEFT", 0, -2)
below._left, below._right, below._top, below._bottom = 773, 828, 740 - 5 * 57, 740 - 5 * 57 - 55
f:Hide(); f:Show()
_, under = ui.tab:GetPoint(1)
eq(under, other, "  and not under a tab hung from ours")
below:Hide()
-- A tab anchored to the window, not to the chain (WhatsTraining's "?"): a
-- drawer moving the chain would leave it behind, so ours never goes under it.
local loose = CreateFrame("Frame", nil, f, "LargeSideTabButtonTemplate")
loose:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", 0, 10)
loose._left, loose._right, loose._top, loose._bottom = 773, 828, 271, 216
f:Hide(); f:Show()
_, under = ui.tab:GetPoint(1)
eq(under, other, "  and not under a tab anchored to the window outside the chain")
loose:Hide()

-- The covers over the rank bars: one per bar, HIGH, over the bar's level, ours.
eq(#ui.covers, 6, "a cover over each rank bar (the crafting page's and the overview's five)")
eq(ui.covers[1]:GetFrameStrata(), "HIGH", "  at HIGH")
eq(ui.covers[1]:GetFrameLevel(), 130, "  ten levels over its bar")
eq(ui.covers[1]:GetParent(), ui.page, "  inside our page, so it shows and hides with it")
f.CraftingPage.RankBar:Hide()      -- the strata check below counts its own

local function release(t, button, over)
    t._mouseOver = over ~= false
    local fn = t:GetScript("OnMouseUp")
    check(fn ~= nil, "a native tab has our OnMouseUp hook")
    if fn then fn(t, button or "LeftButton") end
end
local function ours() WoW.tabUp(ui.tab) end

-- Our page over the crafting page, natives unchecked.
f.Professions2Tab:SetChecked(true)
Ar.mark()
ours()
check(ui.page:IsShown(), "our tab shows our page")
eq(ui.page:GetFrameLevel(), 141, "  one level above the highest frame under Blizzard's pages")
check(not f.Professions2Tab.SelectedTexture:IsShown(), "  Blizzard's checked tab is unchecked")
check(ui.tab.SelectedTexture:IsShown(), "  ours is checked")
eq(#Ar.A.over, 0, "  nothing draws over it yet")

-- The rank bar is HIGH (Blizzard_ProfessionsCrafting.xml:197): it draws over
-- our page, seen in game. The page's show names it; hidden, it's gone.
local rankBar = CreateFrame("Frame", nil, f.CraftingPage)
rankBar:SetFrameStrata("HIGH")
ours()
eq(#Ar.A.over, 1, "a HIGH frame inside the window is recorded as over our page")
rankBar:Hide()
ours()
eq(#Ar.A.over, 0, "  not once it's hidden")

-- A release that isn't a selection: the right button, or the pointer gone.
release(f.Professions1Tab, "RightButton")
check(ui.page:IsShown(), "a right-button release on a native tab doesn't dismiss")
release(f.Professions1Tab, "LeftButton", false)
check(ui.page:IsShown(), "a release with the pointer off the tab doesn't dismiss")

-- Each native selection dismisses it.
local function path(label, act, reason)
    Ar.mark()
    ours()
    check(ui.page:IsShown(), label .. ": our page shown first")
    act()
    local done, detail = Ar.dismissed()
    check(done, label .. ": dismissed [" .. tostring(detail) .. "]")
    check(tostring(detail):find(reason, 1, true) ~= nil, "  by " .. reason .. " [" .. tostring(detail) .. "]")
end
path("the selected tab again", function() release(f.Professions2Tab) end, "mouseup Professions2Tab")
path("the overview tab", function() release(f.ProfessionsOverviewTab) end, "mouseup ProfessionsOverviewTab")
path("the book page shown", function() f.CraftingPage:Hide(); f.BookPage:Show() end, "show BookPage")
f.BookPage:Hide(); f.CraftingPage:Show()
path("a profession cast", function() WoW.fire("TRADE_SKILL_SHOW") end, "TRADE_SKILL_SHOW")
path("a profession learned", function() WoW.fire("SKILL_LINES_CHANGED") end, "SKILL_LINES_CHANGED")
path("the trade skill closed", function() WoW.fire("TRADE_SKILL_CLOSE") end, "TRADE_SKILL_CLOSE")
path("WhatsTraining's page shown", function() wtPage:Show() end, "show WhatsTrainingCraftingPage")
wtPage:Hide()
check(#Ar.steps2 > 0, "the follow-up procedure (artisans2) is defined")

-- Each step's own action (Codex, #80): a dismissal by another way out is
-- inconclusive. What came before our page's show (opening a profession)
-- doesn't count.
local function attempt(before, act)
    Ar.mark()
    if before then before() end
    ours()
    act()
end
-- The profession under our page is 186 (Professions2Tab); Professions1Tab is 171.
f.selectedSkillLine = 186
attempt(function() release(f.Professions1Tab) end, function() WoW.fire("TRADE_SKILL_SHOW") end)
check((Ar.verdict(Ar.RULES.castSame)), "the same profession cast passes, the tab clicked before our page not counted")
check(not Ar.verdict(Ar.RULES.castOther), "  and isn't another profession's cast")
attempt(nil, function() f.selectedSkillLine = 171; WoW.fire("TRADE_SKILL_SHOW") end)
check((Ar.verdict(Ar.RULES.castOther)), "another profession cast passes its step")
check(not Ar.verdict(Ar.RULES.castSame), "  and not the same-profession step")
f.selectedSkillLine = 186
attempt(nil, function() release(f.Professions1Tab) end)
local okC, whyC = Ar.verdict(Ar.RULES.castSame)
check(not okC and tostring(whyC):find("inconclusive", 1, true) ~= nil, "a tab clicked in a cast step: inconclusive [" .. tostring(whyC) .. "]")
attempt(nil, function() WoW.fire("TRADE_SKILL_CLOSE") end)
check(not Ar.verdict(Ar.RULES.link), "Esc in the link's step: inconclusive")
attempt(nil, function() WoW.fire("TRADE_SKILL_SHOW") end)
check(not Ar.verdict(Ar.RULES.link), "a cast in the link's step: inconclusive (no link clicked)")
attempt(nil, function() WoW.clickLink("trade:Player-1-0001:197:2"); WoW.fire("TRADE_SKILL_SHOW") end)
check((Ar.verdict(Ar.RULES.link)), "the link's click, then its dismissal, passes")
check(not Ar.verdict(Ar.RULES.castSame), "  and a link click is never a cast")
attempt(nil, function() WoW.fire("TRADE_SKILL_SHOW") end)
check(not Ar.verdict(Ar.RULES.link), "  an earlier attempt's link click doesn't pass the next attempt")
attempt(nil, function() release(f.ProfessionsOverviewTab) end)
check(not Ar.verdict(Ar.RULES.otherTab), "the overview clicked in the other-tab step: inconclusive")
attempt(nil, function() release(f.Professions2Tab) end)
local okS, whyS = Ar.verdict(Ar.RULES.otherTab)
check(not okS, "the selected profession's tab again in the other-tab step: inconclusive [" .. tostring(whyS) .. "]")
check((Ar.verdict(Ar.RULES.selectedTab)), "  it passes the selected-tab step")
attempt(nil, function() release(f.Professions1Tab) end)
check((Ar.verdict(Ar.RULES.otherTab)), "another profession's tab passes the other-tab step")
check(not Ar.verdict(Ar.RULES.selectedTab), "  and not the selected-tab step")
attempt(nil, function() WoW.fire("TRADE_SKILL_CLOSE") end)
check(not Ar.verdict(Ar.RULES.whatsTraining), "the window closed in WhatsTraining's step: inconclusive")
attempt(nil, function() WoW.fire("TRADE_SKILL_SHOW") end)
check(not Ar.verdict(Ar.RULES.whatsTraining), "  and a cast there too: not its page's show")

-- The taint log (Codex, #80): each write read back; a refused restore keeps
-- the value found before, so it can be tried again.
PartoutProbeDB = PartoutProbeDB or {}
local cvar, refuse, ignore = "0", false, false
rawset(_G, "C_CVar", {
    GetCVar = function() return cvar end,
    SetCVar = function(_, v)
        if refuse then return false end
        if ignore then return true end       -- says yes, changes nothing
        cvar = v; return true
    end,
})
ignore = true
check(not Ar.setTaintLog(true), "a write that says yes but doesn't take is a failure (read back)")
ignore = false
check((Ar.setTaintLog(true)), "taint log on, read back")
eq(cvar, "1", "  it is on")
refuse = true
local okT, whyT = Ar.setTaintLog(false)
check(not okT, "a refused restore is a failure [" .. tostring(whyT) .. "]")
eq(PartoutProbeDB.artisans.taintPrev, "0", "  the value found before is kept")
check(not pcall(Ar.taintStep, false), "  the Taint off step stays (it throws, so Retry)")
refuse = false
check((Ar.setTaintLog(false)), "the retry restores it")
eq(cvar, "0", "  back as it was")
eq(PartoutProbeDB.artisans.taintPrev, nil, "  and only then forgotten")

-- Before any action, the wait doesn't pass on an earlier step's state.
Ar.mark()
local early = Ar.dismissed()
check(not early, "a new step's wait waits for our page to show")

-- The switch's path (F13): the checkmark back on the page underneath.
ours()
local okOff, offWhy = Ar.switchOff()
check(okOff, "switching off gives the checkmark back [" .. tostring(offWhy) .. "]")
check(f.Professions2Tab.SelectedTexture:IsShown(), "  on the selected profession's tab")
check(not f.Professions1Tab.SelectedTexture:IsShown() and not f.ProfessionsOverviewTab.SelectedTexture:IsShown(), "  and only there")
check(not ui.page:IsShown(), "  our page is gone")
f.CraftingPage:Hide(); f.BookPage:Show()
eq(Ar.nativeSelected(f), f.ProfessionsOverviewTab, "on the book page the overview's tab is the selected one")
f.BookPage:Hide(); f.CraftingPage:Show()

-- The window's close hides ours; it isn't there on the reopen.
ours()
f:Hide()
check(not ui.page:IsShown(), "closing the window hides our page")
Ar.A.reopen = nil
f:Show()
check(Ar.A.reopen ~= nil and not Ar.A.reopen.ours, "reopened without our page")

-- The drawer: the overview tab's anchor moved, then put back as found.
local before = { f.ProfessionsOverviewTab:GetPoint(1) }
check(Ar.drawerOpen(), "the drawer opens")
check(Ar.drawerHeld(), "  the anchor is the drawer's")
local back = Ar.drawerClose()
check(back, "the drawer closes, its anchor as found")
local after = { f.ProfessionsOverviewTab:GetPoint(1) }
for i = 1, 5 do eq(after[i], before[i], "  point field " .. i .. " as found") end

-- Items nobody has seen: placed at once; names requested, one answer
-- synchronous, the id no item has failing.
local answered = {}
rawset(_G, "C_Item", {
    GetItemInfoInstant = function(id)
        if id == Ar.NO_ITEM then return nil end
        return id, "Armure", "Tissu", "INVTYPE_CHEST", 1, 4, 1
    end,
    GetItemInventoryTypeByID = function(id) return id ~= Ar.NO_ITEM and 5 or nil end,
    GetItemNameByID = function() return nil end,
    RequestLoadItemDataByID = function(id)
        if id == Ar.COLD[1] then WoW.fire("ITEM_DATA_LOAD_RESULT", id, true) else answered[#answered + 1] = id end
    end,
})
rawset(_G, "C_Spell", { GetSpellName = function() return "Enchanter" end, RequestLoadSpellData = function() end })
local okItems = Ar.coldItems()
check(okItems, "every listed item placed at once")
check(not Ar.itemsAnswered(), "the wait waits for the answers")
for _, id in ipairs(answered) do WoW.fire("ITEM_DATA_LOAD_RESULT", id, id ~= Ar.NO_ITEM) end
check(Ar.itemsAnswered(), "  until every request is answered")
local _, report = Ar.itemsReport()
check(report:find("1 synchronous", 1, true) ~= nil, "the synchronous answer is counted [" .. report .. "]")
check(report:find("the id no item has: failed", 1, true) ~= nil, "  the id no item has fails")
check(report:find("enchantment names 4 of 4", 1, true) ~= nil, "  enchantment names counted")

-- The index: each character's recipes, a spell two characters know listed twice.
local index, n = Ar.buildIndex({ chars = {
    ["A1"] = { p = { { 171, 300, 300, { 11479, 17187 } } } },
    ["B2"] = { p = { { 186, 250, 300, { 3308 } }, { 171, 120, 150, { 11479 } } } },
} })
eq(n, 4, "the index counts every character-recipe pair")
eq(#index[11479], 2, "  a recipe two characters know lists both")
eq(index[3308][1][2], 250, "  with the skill of each")

done("test_probe_artisans")
