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

local recorded = Kit.checkMethods({ allow = {
    ["Frame:SetDataProvider"] = "ScrollBoxListMixin:SetDataProvider, a WowScrollBoxList's (Blizzard_SharedXML/Shared/Scroll/ScrollBox.lua:703, ScrollTemplates.xml:4)",
    ["Frame:SetPortraitToAsset"] = "PortraitFrameMixin:SetPortraitToAsset (Blizzard_SharedXML/PortraitFrame.lua:47)",
    ["Frame:SetTitle"] = "TitledPanelMixin:SetTitle, inherited by PortraitFrameMixin (Blizzard_SharedXML/PortraitFrame.lua:12)",
    ["Button:SetupMenu"] = "DropdownButtonMixin:SetupMenu, a WowStyle1DropdownTemplate's (Blizzard_Menu/DropdownButton.lua:237)",
    ["Button:GenerateMenu"] = "DropdownButtonMixin:GenerateMenu (Blizzard_Menu/DropdownButton.lua:255)",
    ["Button:SetDefaultText"] = "DropdownSelectionTextMixin:SetDefaultText, in WowStyle1DropdownMixin (Blizzard_Menu/MenuTemplates.lua:791, :982)",
} })
-- What loading plus the exercise records today, rounded down: the exercise
-- can't quietly shrink.
check(recorded >= 90, "the exercise reached the directory, its drawers and the guild tab (" .. recorded .. " recorded)")
done("test_methods")
