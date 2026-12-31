-- The group board's tab and page in the game's group finder (#6,
-- FinderTab.lua): the tab under Blizzard's, the page over the active page at
-- the measured level, the band at HIGH around the eye, every native
-- selection hiding ours, the opener's checks and its deferred finish, the
-- switch. Nothing of Blizzard's finder is written: the harness's model fails
-- any write of a field of the frame, its tabs or its pages.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

CLASS_ICON_TCOORDS = { WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 } }
RAID_CLASS_COLORS = { WARRIOR = { colorStr = "ffc69b6d" }, MAGE = { colorStr = "ff3fc7eb" } }

local f, fx = newLFGParentFrame()
local PP = loadAddon()
WoW.advance(0)
local T = PP.FinderTab
local tab, page, band = T._test.tab(), T._test.page(), T._test.band()

local function checked(t) return t.SelectedTexture:IsShown() end
-- Blizzard's three tabs, checked (x) or not (-).
local function natives()
    local out = {}
    for i, t in ipairs(fx.tabs) do out[i] = checked(t) and "x" or "-" end
    return table.concat(out)
end
local function sentKinds(kind)
    local n = 0
    for _, m in ipairs(WoW.addonSent) do
        if PP.Wire.Decode(m.message) == kind then n = n + 1 end
    end
    return n
end
local function clearSent() WoW.addonSent = {} end
local function rel(w, i) local p = w._points[i or 1]; return p and p[2] end

-- Attached at login (the finder was loaded), in Parse Partout.
check(PP.Roster.Home(), "in Parse Partout")
check(tab ~= nil and page ~= nil, "the tab and the page are built at login")
check(tab:IsShown(), "  the tab shows")
check(rel(tab) == fx.tabs[3], "  under Blizzard's Who tab")
eq(tab._points[1][3] .. " " .. tab._points[1][5], "BOTTOMLEFT -2", "  2 px below it, as Blizzard's own")
eq(tab.Icon:GetTexture(), T.ICON, "  our emblem as its icon")
eq(tab.tooltipText, "Groupes de la guilde", "  its tooltip, in French")
check(not checked(tab), "  not selected before its first click")
check(not page:IsShown(), "  the page hidden")
eq(#band, 2, "the band is two pieces")
eq(band[1].frame._strata, "HIGH", "  at HIGH strata")
eq(band[2].frame._strata, "HIGH", "  both")

-- Our click: left button, released inside. The finder must be shown.
f:Show()
eq(natives(), "x--", "the finder opens on Lister")
WoW.tabUp(tab, "RightButton", true)
check(not page:IsShown(), "a right click does nothing")
WoW.tabUp(tab, "LeftButton", false)
check(not page:IsShown(), "a release outside the tab does nothing")
clearSent()
WoW.tabUp(tab, "LeftButton", true)
check(page:IsShown(), "our tab shows the page")
check(checked(tab), "  checks our tab")
eq(natives(), "---", "  unchecks Blizzard's three")
eq(page._strata, "MEDIUM", "  at the finder's strata")
eq(page:GetFrameLevel(), 516, "  one level above the highest under Blizzard's pages (515)")
eq(band[1].frame:GetFrameLevel(), 518, "  the band two above it, at HIGH")
eq(band[1].frame:GetWidth(), 458 - 2 - 55, "  the band right of the eye, from x 55 to the right edge")
eq(band[2].frame:GetWidth() .. "x" .. band[2].frame:GetHeight(), "56x25", "  and the strip under the eye")
eq(page.title:GetText(), "Groupes de la guilde", "  the title, in French")
eq(sentKinds("GQ"), 1, "  the board asks for the guild's entries")
eq(fx.B.selectedTab, 1, "  Blizzard's selection unchanged")
check(fx.pages[1]:IsShown(), "  Lister still shown beneath (covered, never hidden)")

-- Every native selection hides ours: each side tab, the selected one again.
for n = 1, 3 do
    WoW.tabUp(tab, "LeftButton", true)
    check(page:IsShown(), "ours again before selection " .. n)
    fx.click(n)
    check(not page:IsShown(), "  Blizzard's tab " .. n .. " hides ours")
    check(not checked(tab), "  our tab unchecked")
    eq(natives(), ({ "x--", "-x-", "--x" })[n], "  Blizzard checks its own")
end
WoW.tabUp(tab, "LeftButton", true)
fx.click(3)
check(not page:IsShown(), "the selected tab clicked again hides ours")
WoW.tabUp(tab, "LeftButton", true)
fx.who()
check(not page:IsShown(), "a /who result hides ours")
-- Another frame's selection is none of ours.
WoW.tabUp(tab, "LeftButton", true)
PanelTemplates_SetTab(CreateFrame("Frame"), 2)
check(page:IsShown(), "another frame's PanelTemplates_SetTab leaves ours")
-- The finder hidden (Esc, its close button).
HideUIPanel(f)
check(not page:IsShown(), "the finder hidden hides ours")
-- A native open selects (its OnShow, then LFGVanilla_ShowFrame's own).
fx.nativeOpen(2)
check(f:IsShown() and not page:IsShown(), "a native open shows Blizzard's page, not ours")

-- Blizzard's listing changes under ours: its UpdateTabs checks one of its
-- tabs; a frame later ours unchecks it, the page still shown.
WoW.tabUp(tab, "LeftButton", true)
fx.entryUpdate()
eq(natives(), "-x-", "LFG_LIST_ACTIVE_ENTRY_UPDATE: Blizzard checks its tab again")
WoW.advance(0)
eq(natives(), "---", "  a frame later, unchecked")
check(page:IsShown(), "  our page still shown")
fx.click(2)
fx.entryUpdate()
WoW.advance(0)
eq(natives(), "-x-", "our page hidden: an entry update leaves Blizzard's tabs as they are")
WoW.tabUp(tab, "LeftButton", true)
fx.entryUpdate()
fx.click(2)
WoW.advance(0)
eq(natives(), "-x-", "  ours hidden within the frame: the same")

-- Showing ours clears a covered edit box's focus, never one of ours.
fx.click(3)
fx.whoBox:SetFocus()
WoW.tabUp(tab, "LeftButton", true)
eq(WoW.focus, nil, "showing ours clears the focus of Who's search box")
local mine = CreateFrame("EditBox", nil, band[1].frame)
mine:SetFocus()
WoW.tabUp(tab, "LeftButton", true)
check(WoW.focus == mine, "  not of our own edit box")
mine:ClearFocus()
fx.click(2)

--------------------------------------------------------------------------------
-- The opener: the Annuaire's button and /pp groupes
--------------------------------------------------------------------------------

local function closeAll()
    HideUIPanel(f)
    WoW.advance(0)
    newChat()
    clearSent()
end

-- Closed: ShowUIPanel, Blizzard's OnShow selects, ours a frame later.
closeAll()
SlashCmdList.PARSEPARTOUT("groupes")
check(f:IsShown(), "/pp groupes opens the finder")
check(not page:IsShown(), "  ours not yet: Blizzard's OnShow selected its tab")
WoW.advance(0)
check(page:IsShown(), "  ours a frame later")
eq(natives(), "---", "  Blizzard's tabs unchecked")
closeAll()
SlashCmdList.PARSEPARTOUT("groups")
WoW.advance(0)
check(page:IsShown(), "/pp groups, the English name, too")
-- Open already: ours at once.
fx.click(1)
SlashCmdList.PARSEPARTOUT("groupes")
check(page:IsShown(), "the finder already open: ours at once")

-- A selection between the open and its finish wins: ours stays hidden, and
-- nothing is asked.
closeAll()
PP.FinderTab.Open()
fx.click(2)
WoW.advance(0)
check(f:IsShown() and not page:IsShown(), "a selection before the finish keeps ours hidden")
-- The finder closed before the finish.
closeAll()
PP.FinderTab.Open()
HideUIPanel(f)
WoW.advance(0)
check(not f:IsShown() and not page:IsShown(), "the finder closed before the finish: nothing shows")

-- In combat: refused, the finder untouched.
closeAll()
WoW.combat = true
check(not PP.FinderTab.Open(), "in combat: refused")
check(not f:IsShown(), "  the finder stays closed")
check(chatHas("ne s'ouvre pas en combat"), "  and the player is told why")
WoW.combat = false

-- The finder unusable: its style, the character, the addon not loaded.
for _, case in ipairs({ { "finderStyle", 1, "the Mainline style" }, { "canUseFinder", false, "a character who can't use it" } }) do
    closeAll()
    local was = WoW[case[1]]
    WoW[case[1]] = case[2]
    check(not PP.FinderTab.Open(), "refused with " .. case[3])
    check(not f:IsShown(), "  the finder stays closed")
    check(chatHas("n'est pas offerte à ce personnage"), "  the reason")
    WoW[case[1]] = was
end
closeAll()
WoW.loadedAddOns["Blizzard_GroupFinder_VanillaStyle"] = nil
check(not PP.FinderTab.Open(), "refused when the finder's addon isn't loaded")
WoW.loadedAddOns["Blizzard_GroupFinder_VanillaStyle"] = true

-- The Annuaire's button opens it too, and shows only with the board on.
closeAll()
SlashCmdList.PARSEPARTOUT("")
local panel = PP.Annuaire.Panel()
check(panel.groups:IsShown(), "the Annuaire's Groupes button shows")
eq(panel.groups:GetText(), "Groupes", "  its label, in French")
panel.groups._scripts.OnClick(panel.groups, "LeftButton")
WoW.advance(0)
check(page:IsShown(), "  a click opens the finder on our page")
SlashCmdList.PARSEPARTOUT("")

--------------------------------------------------------------------------------
-- The switch (docs/GROUPES.md, "The kill switch")
--------------------------------------------------------------------------------

-- Off with our page shown: the page and the tab go, Blizzard's selected tab
-- is checked again, the button hides.
fx.click(2)
WoW.tabUp(tab, "LeftButton", true)
eq(natives(), "---", "ours over Parcourir")
PP.Settings.SetGroupBoard(false)
check(not page:IsShown(), "off: our page hides")
check(not tab:IsShown(), "  the tab hides")
eq(natives(), "-x-", "  Blizzard's selected tab checked again")
eq(rawget(ParsePartoutDB, "groupBoard"), false, "  saved off")
SlashCmdList.PARSEPARTOUT("")
check(not panel.groups:IsShown(), "  the Annuaire's button hides")
SlashCmdList.PARSEPARTOUT("")
newChat()
check(not PP.FinderTab.Open(), "  /pp groupes refused")
check(chatHas("cochez%-le dans les options"), "  and says where to turn it on")
-- An open in flight when the switch goes off finishes nothing.
PP.Settings.SetGroupBoard(true)
check(tab:IsShown(), "on: the tab is back")
eq(rawget(ParsePartoutDB, "groupBoard"), nil, "  the default, nothing saved")
closeAll()
PP.FinderTab.Open()
PP.Settings.SetGroupBoard(false)
WoW.advance(0)
check(not page:IsShown(), "an open in flight is dropped by the switch")
PP.Settings.SetGroupBoard(true)
closeAll()
PP.FinderTab.Open()
PP.Settings.SetGroupBoard(false)
PP.Settings.SetGroupBoard(true)
WoW.advance(0)
check(not page:IsShown(), "  also when it is turned back on before the finish")

-- The Options page's box.
PP.Options._test.panel:Show()
local box = PP.Options._test.groupBoard
check(box:GetChecked(), "the Options box is ticked")
box:SetChecked(false)
box._scripts.OnClick(box)
eq(PP.db.groupBoard, false, "  unticked: the board is off")
check(not tab:IsShown(), "  the tab hides")
box:SetChecked(true)
box._scripts.OnClick(box)
check(tab:IsShown(), "  ticked again: back")

--------------------------------------------------------------------------------
-- Another guild: no tab, no page, no open
--------------------------------------------------------------------------------

fx.click(1)
WoW.tabUp(tab, "LeftButton", true)
WoW.guild.name = "Une autre guilde"
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(2)
check(not PP.Roster.Home(), "in another guild")
check(not tab:IsShown(), "  the tab hides")
check(not page:IsShown(), "  the page with it")
eq(natives(), "x--", "  Blizzard's tab checked again")
closeAll()
check(not PP.FinderTab.Open(), "  /pp groupes refused")
check(chatHas("réservé à la guilde Parse Partout"), "  the reason")
WoW.guild.name = "Parse Partout"
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(2)
check(tab:IsShown(), "back in Parse Partout: the tab is back")

--------------------------------------------------------------------------------
-- The tab's place beside another addon's
--------------------------------------------------------------------------------

-- Another addon's tab under Blizzard's Who tab: ours goes under it.
local other = CreateFrame("Frame", nil, f)
other:SetPoint("TOPLEFT", fx.tabs[3], "BOTTOMLEFT", 0, -2)
other._left, other._top, other._bottom = 478, 548, 493
T.Place()
check(rel(tab) == other, "ours under another addon's tab, the lowest")
-- One hung under ours (its anchor chain leads to ours): never ours under it.
other:ClearAllPoints()
other:SetPoint("TOPLEFT", tab, "BOTTOMLEFT", 0, -2)
other._top, other._bottom = 440, 385
T.Place()
check(rel(tab) == fx.tabs[3], "one hung under ours: ours stays under Blizzard's")
other:Hide()
T.Place()
check(rel(tab) == fx.tabs[3], "a hidden one is skipped")
-- A hidden tab along the edge, lower than Blizzard's: skipped too.
local hidden = CreateFrame("Frame", nil, f)
hidden._left, hidden._top, hidden._bottom = 478, 400, 345
hidden:Hide()
T.Place()
check(rel(tab) == fx.tabs[3], "a hidden tab along the edge is skipped")
-- A shown frame away from the right edge (the bottom row's buttons) isn't a side tab.
local button = CreateFrame("Frame", nil, f)
button._left, button._top, button._bottom = 40, 190, 168
T.Place()
check(rel(tab) == fx.tabs[3], "a frame away from the right edge isn't a side tab")

--------------------------------------------------------------------------------
-- Attached late: the finder's addon loads after login
--------------------------------------------------------------------------------

local function fresh()
    WoW.reset({ releaseNames = true })
    WoW.locale = "frFR"
    ParsePartout, ParsePartoutDB = nil, nil
end
fresh()
local PP2 = loadAddon()
WoW.advance(0)
check(PP2.FinderTab._test.tab() == nil, "no finder at login: nothing built")
local f2, fx2 = newLFGParentFrame()
WoW.fire("ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
WoW.advance(0)
local tab2 = PP2.FinderTab._test.tab()
check(tab2 ~= nil and tab2:IsShown(), "attached when the finder's addon loads")
check(rel(tab2) == fx2.tabs[3], "  under Blizzard's Who tab")
f2:Show()
WoW.tabUp(tab2, "LeftButton", true)
check(PP2.FinderTab.IsShown(), "  and works")

-- Off at login: the tab is built hidden, and nothing opens.
fresh()
local f3 = newLFGParentFrame()
local PP3 = loadAddon({ db = { groupBoard = false } })
WoW.advance(0)
check(not PP3.FinderTab._test.tab():IsShown(), "off at login: no tab")
check(not PP3.FinderTab.Open(), "  no open")
check(not f3:IsShown(), "  the finder untouched")

done("test_finder")
