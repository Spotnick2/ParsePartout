-- Every widget method the addon calls must exist on this client.
--
-- The stub answers any method call (a no-op for ones it does not implement),
-- so a call to a method Forever lacks would otherwise pass silently. This
-- exercises the addon, then Kit.checkMethods checks each recorded
-- "Type:Method" pair against the pinned build's widget methods. It fails,
-- never skips, when the data is missing or nothing was recorded.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

-- Class art and colours, as the client has them (SharedConstants.lua).
CLASS_ICON_TCOORDS = { WARRIOR = { 0, 0.25, 0, 0.25 } }
RAID_CLASS_COLORS = { WARRIOR = { colorStr = "ffc69b6d" } }

-- A guild with every kind of row: a leader with a team, a raider and its
-- alt (offline main, online alt), a friend, an unknown rank, an unlinked alt.
local n = 0
local function member(name, rank, note, online)
    n = n + 1
    return { name = name, rank = rank, level = 60, class = "WARRIOR", className = "Guerrier", zone = "Orgrimmar",
             note = note or "", online = online, guid = string.format("Player-1-%08X", n) }
end
WoW.guild = {
    name = "Parse Partout", myRank = 5,
    ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member", "Initiate" },
    members = {
        member("Aline Dubois", 5, "", true),
        member("Emma Sapin", 1, "Parse Orange", true),
        member("Mila Sauge", 4, "Parse Orange", false),
        member("Nox Sauge", 5, "Main: Mila Sauge", true),
        member("Init Iate", 6, "", false),
        member("Lost Alt", 5, "Main: Nobody", false),
    },
}
WoW.addonMeta["X-Dev"] = "1"      -- the Versions drawer too

-- Exercise everything so every method is recorded.
local PP = loadAddon()
WoW.fireAllRegistered()
WoW.tick()
PP.Options._test.panel:Show()
for _, cmd in ipairs({ "", "", "help", "failures", "version", "options", "nouveautes" }) do
    SlashCmdList.PARSEPARTOUT(cmd)
end

local function click(w) w._scripts.OnClick(w, "LeftButton") end
local function drawAll(box, parent)
    local _, rows = WoW.drawList(box, parent)
    for _, r in ipairs(rows or {}) do
        if r._scripts.OnEnter then r._scripts.OnEnter(r) end
        if r._scripts.OnLeave then r._scripts.OnLeave(r) end
    end
    return rows or {}
end

-- The standalone window: every section open, a person open, the search, both
-- filters, both drawers (outside), a version check.
SlashCmdList.PARSEPARTOUT("")
local A, D = PP.Annuaire, PP.Drawers
local panel = A.Panel()
for _, key in ipairs(PP.Directory.SECTIONS) do A.ToggleSection(key) end
for _, r in ipairs(drawAll(panel.box, panel)) do
    if r.el.kind == "person" and r.el.alts > 0 then click(r); r._scripts.OnClick(r, "RightButton"); break end
end
local win = PP.Window._test.frame()
win.MaxMin:Maximize()
win.MaxMin:Minimize()
drawAll(panel.box, panel)
panel.search:SetText("nox")
panel.search._scripts.OnTextChanged(panel.search)
drawAll(panel.box, panel)
panel.search:SetText("")
panel.search._scripts.OnTextChanged(panel.search)
for _, cb in ipairs({ panel.online, panel.cap }) do
    cb:SetChecked(true); click(cb); cb:SetChecked(false); click(cb)
end
panel.body._width = 300
A.Refresh()
drawAll(panel.box, panel)
panel.body._width = nil
click(panel.teams)
WoW.tick(D.SLIDE)
local pages = D._test.pages()
drawAll(pages.teams.box, pages.teams)
click(panel.versions)
D._test.finish()
click(pages.versions.go)
WoW.advance(16)
WoW.advance(1)
pages.versions.chase:SetChecked(true)
click(pages.versions.chase)
drawAll(pages.versions.box, pages.versions)
click(pages.versions.close)
D._test.finish()
PP.Window.Hide()

-- The guild window's tab, its panel, its drawers (inside).
local cf = newCommunitiesFrame()
WoW.fire("ADDON_LOADED", "Blizzard_Communities")
cf:UpdateCommunitiesTabs()
WoW.advance(0)
local tab = PP.GuildTab._test.tab()
click(tab)
drawAll(panel.box, panel)
click(panel.teams)
D._test.finish()
click(panel.teams)
D._test.finish()
cf:clickTab("RosterTab", "CHAT")
cf:Hide()
WoW.addonMeta["X-Dev"] = nil

-- The guild window opening on the directory, its tab first (#24).
PP.Settings.SetOpenOnDirectory(true)
cf:Hide()
cf:Show()
WoW.advance(0)
PP.Settings.SetOpenOnDirectory(false)
cf:Hide()

-- The minimap button, its setting, the compartment's tooltip.
local mb = WoW.ldbi.buttons.ParsePartout
mb:GetScript("OnClick")(mb, "LeftButton")
mb:GetScript("OnClick")(mb, "LeftButton")
ParsePartout_OnAddonCompartmentEnter("ParsePartout", mb)
ParsePartout_OnAddonCompartmentLeave("ParsePartout", mb)
PP.Settings.SetMinimapButton(false)
PP.Settings.SetMinimapButton(true)

-- The group board (#6): the finder's tab and page, opened, switched off and on.
local lfg, lfgx = newLFGParentFrame()
WoW.fire("ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
WoW.advance(0)
SlashCmdList.PARSEPARTOUT("groupes")
WoW.advance(0)
lfgx.click(2)
WoW.tabUp(PP.FinderTab._test.tab(), "LeftButton", true)
lfgx.entryUpdate()
WoW.advance(0)
PP.Settings.SetGroupBoard(false)
PP.Settings.SetGroupBoard(true)
HideUIPanel(lfg)
-- The board's panel, its two forms, a listing's row, and the demo (dev).
WoW.activities[799] = { fullName = "Les Mortemines", shortName = "Mortemines", categoryID = 2, maxNumPlayers = 5,
                        minLevel = 0, minLevelSuggestion = 15, orderIndex = 1 }
SlashCmdList.PARSEPARTOUT("groupes")
WoW.advance(1)
WoW.fire("CHAT_MSG_ADDON", "ParsePartout", PP.Groupes.Line("GL", { id = 7, rev = 7, kind = "d", activity = 799,
    need = { t = 1, h = 1, d = 1 }, size = 2, minLevel = 15, age = 0, note = "Élites" }), "GUILD", "Carl Martin", "Carl Martin", 0, 0, "", 0)
WoW.step(1.1)
PP.GroupesForm.OpenPublish(false)
PP.GroupesForm.Close()
PP.GroupesForm.OpenAvail(false)
PP.GroupesForm.Close()
WoW.addonMeta["X-Dev"] = "1"
SlashCmdList.PARSEPARTOUT("demo groupe")
WoW.advance(10)
HideUIPanel(lfg)
WoW.addonMeta["X-Dev"] = nil

-- The guild crafters (#8): the profession window's tab, page and drawer; a
-- real recipe of the library, known by an online crafter, a main playing an
-- alt and an offline one; the categories, the headers, the menus, the drawer's
-- buttons, the anchor rule both ways, the switch.
local recipes = LibStub("LibForeverRecipes-1.0")
local spell, made, reagent
for s, r in recipes:Recipes() do
    if not spell and r.makes and r.reagents and #r.reagents > 0 then spell, made, reagent = s, r.makes, r.reagents[1] end
end
WoW.items[made] = { name = "Objet fabriqué", class = 0, sub = 1, quality = 2 }
WoW.items[reagent] = { name = "Composant", class = 7, sub = 9 }
WoW.pack = { format = 1, built = WoW.epoch - 86400, guild = 212003, chars = {
    [1] = { p = { { 171, 300, 300, { spell } } } }, [3] = { p = { { 171, 280, 300, { spell } } } },
    [6] = { p = { { 171, 250, 300, { spell } } } } } }
PP.Armory._test.reset()
local prof, pfx = newProfessionsFrame()
WoW.fire("ADDON_LOADED", "Blizzard_Professions")
pfx.open(171)
WoW.advance(0)
local CT, CP = PP.CraftersTab, PP.CraftersPanel
WoW.tabUp(CT._test.tab(), "LeftButton", true)
local cui = CP._ui()
local craftRows = drawAll(cui.list)
for _, b in ipairs(craftRows) do
    if b.el.row.item == made then
        b._scripts.OnClick(b, "RightButton")
        click(b)
    end
end
for _, b in ipairs(drawAll(cui.nodes)) do b._scripts.OnClick(b) end
for _, h in pairs(cui.cols) do
    click(h)
    h._scripts.OnEnter(h)
    h._scripts.OnLeave(h)
end
cui.packTip._scripts.OnEnter(cui.packTip)
cui.packTip._scripts.OnLeave(cui.packTip)
for _, dd in ipairs({ cui.prof, cui.filters }) do
    local root = WoW.menuRoot()
    dd._menu(dd, root)
    for _, it in ipairs(root.items) do
        if it.select then it.select() end      -- a group's title and its divider have none
    end
end
if cui.filters._default then cui.filters._default() end
CP.Select(PP.CraftersLive.Catalogue().byKey["i" .. made])
CP._du().iconButton._scripts.OnEnter(CP._du().iconButton)
CP._du().iconButton._scripts.OnLeave(CP._du().iconButton)
for _, f in ipairs(CP._used()) do
    if f.whisper then click(f.whisper) end
    if f.box then click(f.box) end
    if f._scripts.OnEnter then
        f._scripts.OnEnter(f)
        f._scripts.OnLeave(f)
    end
end
cui.search:SetText("objet")
cui.search._scripts.OnTextChanged(cui.search)
CT.ShutDrawer()
WoW.loadedAddOns["AltStable"] = true
CT.OpenDrawer()
WoW.loadedAddOns["AltStable"] = nil
pfx.click(2)
WoW.fire("TRADE_SKILL_CLOSE")
pfx.close()
PP.Settings.SetCrafters(false)
PP.Settings.SetCrafters(true)

-- The guild on the world map (#173): a bubble, its tooltip, the corner's, the menu.
WoW.guild.members[2].zone = "Durotar"
local worldMap, wfx = newWorldMapFrame({ [947] = { name = "Azeroth" },
    [1411] = { name = "Durotar", parent = 947, rect = { [947] = { 0.1, 0.5, 0.2, 0.8 } } } }, { [14] = "Durotar" })
PP.Roster.Update()
PP.GuildMapLive.Refresh()
worldMap:Show()
local spot = PP.GuildMapLive._test.bubbles()[1]
check(spot ~= nil, "a bubble on the map")
spot._mouseOver, wfx.focus = true, true
WoW.tick()
wfx.zoom(2)
WoW.tick()
local badge = PP.GuildMapLive._test.corner()
badge._scripts.OnEnter(badge)
badge._scripts.OnLeave(badge)
for _, it in ipairs(wfx.menu()) do if it.select then it.select(); it.select() end end
worldMap:Hide()

-- The bank window (#189, CORE-BANK.md 7.9): a snapshot with an item of each
-- tab and one in Autre, every view, the rail, the switch, the search, a cell's
-- tooltip and clicks, an item arriving late, the demo, the Annuaire's button.
WoW.items[2589] = { name = "Étoffe de lin", class = 7, quality = 1 }
WoW.items[14094] = { name = "Cape", class = 4, quality = 2 }
WoW.items[5060] = { name = "Clé", class = 12, quality = 1, cold = true }
ParsePartoutDB.banks = ParsePartoutDB.banks or {}
ParsePartoutDB.banks["guild#5"] = { v = 1, bank = "guild", src = "Parse Partout", at = GetServerTime() - 60,
    by = "Player-1-00000001", rank = 5, money = 12345, items = { ["2589"] = 20, ["14094:12745"] = 1, ["5060"] = 1 } }
WoW.fire("PLAYER_ENTERING_WORLD")   -- out of the loading screen fireAllRegistered left
SlashCmdList.PARSEPARTOUT("banque")
local BP = PP.BankPanel._test
for _, b in ipairs(BP.rail()) do if b:IsShown() then click(b); b._scripts.OnEnter(b); b._scripts.OnLeave(b) end end
click(BP.buttons().combined)
click(BP.buttons().prev)
click(BP.buttons().single)
for _, c in ipairs(BP.cells()) do
    if c:IsShown() and c.entry then c._scripts.OnEnter(c); click(c); c._scripts.OnLeave(c) end
end
local age = BP.texts().age
age._scripts.OnEnter(age)
age._scripts.OnLeave(age)
BP.search():SetText("lin")
BP.search():SetText("")
WoW.answerItems()
WoW.advance(0.01)
for _, b in ipairs(BP.banks()) do if b:IsShown() then click(b) end end
local bf = BP.frame()
bf._scripts.OnDragStart(bf)
bf._scripts.OnDragStop(bf)
PP.BankPanel.Close()
SlashCmdList.PARSEPARTOUT("demo banque")
PP.BankPanel.Close()
SlashCmdList.PARSEPARTOUT("")
local ap = PP.Annuaire.Panel()
if ap.bank:IsShown() then click(ap.bank) end
PP.BankPanel.Close()

-- The vault's side tab (D2): built on a stub GuildBankFrame, shown, placed,
-- its tooltip and click (docking), watched, the vault closing.
UIParent:SetSize(2400, 1350)
local vault = CreateFrame("Frame", "GuildBankFrame", UIParent)
vault._right = 766
for i = 1, 3 do CreateFrame("Frame", "GuildBankTab" .. i, vault) end
vault:Hide()
WoW.fire("ADDON_LOADED", "Blizzard_GuildBankUI")
vault:Show()
local vt = PP.BankGuildTab._test.tab()
vt.button._scripts.OnEnter(vt.button)
vt.button._scripts.OnLeave(vt.button)
click(vt.button)
WoW.tick(PP.BankGuildTab.WATCH + 0.01)
vault:Hide()

local recorded = Kit.checkMethods({ allow = {
    ["Frame:ScrollToNearest"] = "ScrollBoxListMixin:ScrollToNearest, a WowScrollBoxList's (Blizzard_SharedXML/Shared/Scroll/ScrollBox.lua:813)",
    ["Frame:SetDataProvider"] = "ScrollBoxListMixin:SetDataProvider, a WowScrollBoxList's (Blizzard_SharedXML/Shared/Scroll/ScrollBox.lua:703, ScrollTemplates.xml:4)",
    ["Frame:SetPortraitToAsset"] = "PortraitFrameMixin:SetPortraitToAsset (Blizzard_SharedXML/PortraitFrame.lua:47)",
    ["Frame:SetTitle"] = "TitledPanelMixin:SetTitle, inherited by PortraitFrameMixin (Blizzard_SharedXML/PortraitFrame.lua:12)",
    ["Frame:Init"] = "MinimalSliderWithSteppersMixin:Init (Blizzard_SharedXML/Shared/Slider/MinimalSlider.lua)",
    ["Button:SetupMenu"] = "DropdownButtonMixin:SetupMenu, a WowStyle1DropdownTemplate's (Blizzard_Menu/DropdownButton.lua:237)",
    ["Button:GenerateMenu"] = "DropdownButtonMixin:GenerateMenu (Blizzard_Menu/DropdownButton.lua:255)",
    ["Button:IsMenuOpen"] = "DropdownButtonMixin:IsMenuOpen (Blizzard_Menu/DropdownButton.lua:275)",
    ["Button:CloseMenu"] = "DropdownButtonMixin:CloseMenu (Blizzard_Menu/DropdownButton.lua:133)",
    ["Button:SetDefaultText"] = "DropdownSelectionTextMixin:SetDefaultText, in WowStyle1DropdownMixin (Blizzard_Menu/MenuTemplates.lua:791, :982)",
    ["Button:SetDefaultCallback"] = "WowDropdownFilterBehaviorMixin:SetDefaultCallback, a WowStyle1FilterDropdownTemplate's (Blizzard_Menu/MenuTemplates.lua:929, :970, :1005)",
    ["Button:SetIsDefaultCallback"] = "WowDropdownFilterBehaviorMixin:SetIsDefaultCallback (Blizzard_Menu/MenuTemplates.lua:934)",
    ["Button:ValidateResetState"] = "WowDropdownFilterBehaviorMixin:ValidateResetState (Blizzard_Menu/MenuTemplates.lua:953)",
    ["Frame:IsThumbMouseDown"] = "ScrollBarMixin:IsThumbMouseDown, a ScrollFrameTemplate's ScrollBar (Blizzard_SharedXML/Shared/Scroll/ScrollBar.lua:292)",
    ["Frame:SetHideIfUnscrollable"] = "ScrollBarMixin:SetHideIfUnscrollable, a ScrollFrameTemplate's ScrollBar (Blizzard_SharedXML/Shared/Scroll/ScrollBar.lua:209, SecureUIPanelTemplates.lua:23)",
} })
-- What loading plus the exercise records today, rounded down: the exercise
-- can't quietly shrink.
check(recorded >= 90, "the exercise reached the directory, its drawers and the guild tab (" .. recorded .. " recorded)")
done("test_methods")
