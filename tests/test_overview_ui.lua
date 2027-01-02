-- The Aperçu on screen (#294): the two hosts' controls, the table, a click's
-- list and its end, the drawers, the switch, both languages, the sizes.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")
CLASS_ICON_TCOORDS = { WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 } }
RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43, colorStr = "ffc69b6d" }, MAGE = { r = 0.25, g = 0.78, b = 0.92, colorStr = "ff3fc7eb" } }
LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = "Guerrier", MAGE = "Mage" }

local n = 0
local function member(name, rank, note, online, class, level, prof)
    n = n + 1
    return { name = name, rank = rank, level = level or 60, class = class or "WARRIOR", className = class or "Guerrier", zone = "Orgrimmar",
             note = note or "", online = online == true, guid = string.format("Player-1-%08X", n), prof1 = prof }
end
WoW.guild = {
    name = "Parse Partout", myRank = 1,
    ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member", "Initiate" },
    members = {
        member("Aline Dubois", 1, "Parse Orange", true, "MAGE", 60, { 171, "Alchimie" }),
        member("Brune Fer", 4, "Parse Orange", true),
        member("Brune Lait", 5, "Main: Brune Fer", false, "MAGE", 30, { 171, "Alchimie" }),
        member("Cime Roc", 4, "Parse Bleu"),
        member("Dune Sel", 5, "Main: Personne Ici"),
    },
}
WoW.members = nil
WoW.addonVersion = "0.2.0"
local PP = loadAddon()
local A, D, O, W = PP.Annuaire, PP.Drawers, PP.OverviewPanel, PP.Window
local function click(w) w._scripts.OnClick(w, "LeftButton") end
local function rows()
    local out = {}
    for _, el in ipairs(A.Panel().box._dataProvider.list) do if el.kind ~= "header" then out[#out + 1] = el end end
    return out
end
local function cells() return O._test.cells() end
local function classRow(token) for _, r in ipairs(cells().rows) do if r.token == token then return r end end end
-- The Armory sheet: how often it is closed, and whom it shows.
local closed, sheet = 0, nil
local realHide = PP.ArmoryDrawer.Hide
PP.ArmoryDrawer.Hide = function(...) closed = closed + 1; sheet = nil; return realHide(...) end
PP.ArmoryDrawer.Selected = function() return sheet end

--------------------------------------------------------------------------------
-- /pp: the bottom tabs
--------------------------------------------------------------------------------
local insets
rawset(W.Get(), "SetClampRectInsets", function(_, _, _, _, bottom) insets = bottom end)
W.Show()
local panel, win = A.Panel(), W._test.frame()
local tabs = win.tabs
eq(A.View(), "list", "each session starts on the list")
eq(tabs[1]:GetText() .. ", " .. tabs[2]:GetText(), "Annuaire, Aperçu", "two tabs under the window, in French")
check(not panel.viewsButton:IsShown(), "no menu in /pp, it has tabs")
check(tabs[1]:IsShown() and tabs[1]._locked and not tabs[2]._locked, "  the list's selected")
check(O._test.frame() == nil, "  nothing built before the first visit")
local builds, realBuild = 0, PP.Overview.Build
PP.Overview.Build = function(...) builds = builds + 1; return realBuild(...) end
A.Refresh()
eq(builds, 0, "  nor computed while the list shows")

local flattened, realFlatten = 0, PP.Directory.Flatten
PP.Directory.Flatten = function(...) flattened = flattened + 1; return realFlatten(...) end
D.Open("teams")
closed = 0
click(tabs[2])
eq(A.View(), "overview", "the second tab: the Aperçu")
check(tabs[2]._locked and not tabs[1]._locked, "  selected")
check(O._test.frame():IsShown() and not panel.body:IsShown(), "  in the list's place")
check(not panel.search:IsShown() and not panel.online:IsShown() and not panel.mains:IsShown() and not panel.cap:IsShown()
    and not panel.whoAll:IsShown(), "  without its search and filters")
eq(D.Current(), "teams", "  the outside drawer stays")
check(closed > 0, "  the Armory sheet closes")
flattened = 0
A.Refresh()
eq(flattened, 0, "  the list isn't rebuilt behind it")
-- On the list, a roster read that changed nothing keeps it (docs/MEMORY-AUDIT.md);
-- what goes by the clock is read again, and a change, a filter or another pack draws it.
click(tabs[1])
do
    local function read() WoW.fire("GUILD_ROSTER_UPDATE"); WoW.advance(2) end
    read()
    flattened = 0
    local list = panel.box._dataProvider
    read()
    eq(flattened, 0, "a read that changed nothing: the list isn't built again")
    check(panel.box._dataProvider == list, "  nor given to the client again")
    -- The pointer on a row: its tooltip stays through such a read, not through a change.
    local _, drawn = WoW.drawList(panel.box)
    local over
    for _, r in ipairs(drawn) do if not over and r.el and r.el.kind == "person" then over = r end end
    over:GetScript("OnEnter")(over)
    check(GameTooltip:IsShown(), "a tooltip on a row")
    read()
    check(GameTooltip:IsShown(), "  kept by a read that changed nothing")
    WoW.guild.members[4].online = true
    read()
    check(not GameTooltip:IsShown(), "  closed by one that redraws the list")
    check(flattened == 1 and panel.box._dataProvider ~= list, "someone logs in: built again")
    WoW.guild.members[4].online = false
    read()
    flattened = 0
    A.Refresh()
    eq(flattened, 1, "  and at any other refresh")
    -- Hidden with the interface while someone logs in (the model is patched in
    -- place, the same table): the next read draws what was missed.
    local visible = panel.IsVisible
    panel.IsVisible = function() return false end
    WoW.guild.members[4].online = true
    read()
    eq(flattened, 1, "the panel hidden: a change draws nothing")
    panel.IsVisible = visible
    read()
    eq(flattened, 2, "  back, a read that changed nothing draws it")
    WoW.guild.members[4].online = false
    read()
    flattened = 1
    local realData = PP.Armory.Data
    PP.Armory.Data = function() return { built = WoW.epoch, chars = {} } end
    read()
    eq(flattened, 2, "  and when the pack shown is another")
    PP.Armory.Data = realData
    read()
end
click(tabs[2])
D.Close(true)

-- The numbers.
local mage, warrior = classRow("MAGE"), classRow("WARRIOR")
eq(warrior.count.text:GetText(), "2", "two warriors")
eq(warrior.teams.orange.text:GetText(), "1", "  one in Orange")
check(warrior.name.text:GetText():find("Guerrier", 1, true), "  named by the client")
check(not mage.teams.bleu:IsEnabled() and mage.teams.bleu.text:GetText():find("\226\128\147", 1, true), "none in Bleu: a dash, not clickable")
click(mage.teams.bleu)
eq(A.View(), "overview", "  a click there does nothing")
eq(cells().total.count.text:GetText(), "3", "three players in all")
check(O._test.texts().summary:GetText():find("Joueurs en ligne : |cffffd1002|r", 1, true), "the summary, in French")
eq(O._test.texts().profNote:GetText(), "connus pour 2 personnages sur 5", "what the professions cover")
cells().head.count._scripts.OnEnter(cells().head.count)
local tip = {}
for _, l in ipairs(GameTooltip._lines or {}) do tip[#tip + 1] = type(l) == "table" and (l.text or l[1]) or l end
check(table.concat(tip, " "):find("alts à relier (1)", 1, true), "the total's tooltip tells the unlinked left out")
cells().head.count._scripts.OnLeave(cells().head.count)
-- Hovered through a roster read: it stays, with the new number (Codex on #296).
local function tipText()
    local out = {}
    for _, l in ipairs(GameTooltip._lines or {}) do out[#out + 1] = type(l) == "table" and (l.text or l[1]) or l end
    return tostring(GameTooltip._text or "") .. " " .. table.concat(out, " ")
end
warrior.count._scripts.OnEnter(warrior.count)
check(tipText():find("Guerrier : 2", 1, true), "a count's tooltip: " .. tipText())
A.Refresh()
check(GameTooltip:IsShown() and GameTooltip:GetOwner() == warrior.count, "  an unchanged read: still there")
WoW.guild.members[4].class = "MAGE"
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(2)
check(GameTooltip:IsShown() and tipText():find("Guerrier : 1", 1, true), "  a changed one: the new number")
WoW.guild.members[4].class = "WARRIOR"
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(2)
click(tabs[1])
check(not GameTooltip:IsShown(), "  the view left: gone")
click(tabs[2])
warrior.count._scripts.OnEnter(warrior.count)
local model0 = PP.Roster.Model
PP.Roster.Model = function() return nil, "loading" end
A.Refresh()
check(not GameTooltip:IsShown(), "  no numbers any more: gone")
PP.Roster.Model = model0
A.Refresh()

--------------------------------------------------------------------------------
-- A click: who, whatever the saved filters, a search before it and closed sections
--------------------------------------------------------------------------------
local s = ParsePartoutDB.annuaire
s.online, s.expanded.orange = true, false
panel.search:SetText("personne")
A.SetSearch("personne")
local before = s.people
click(warrior.name)
eq(A.View(), "list", "a click on a class: the list")
check(tabs[1]._locked, "  its tab selected")
eq(#rows(), 2, "  as many rows as the number clicked, the offline one too")
eq(panel.search:GetText(), "", "  the old search cleared")
eq(panel.box._retained, false, "  from the top")
A.Refresh()
eq(panel.box._retained, true, "  then its place kept")
check(panel.whoAll:IsShown() and not panel.online:IsShown() and not panel.mains:IsShown() and not panel.cap:IsShown(), "  the filters give way")
eq(panel.whoText:GetText(), "Guerrier : 2", "  to who is listed")
local _, drawn = WoW.drawList(panel.box, panel)
local header
for _, r in ipairs(drawn) do if r.el.kind == "header" then header = header or r end end
check(not header.toggle:IsShown() and header.hCount:GetText() == "", "  a header without its sign and count")
local last = A.LastTeam()
click(header)
eq(s.expanded.orange, false, "  clicked, it saves nothing")
eq(A.LastTeam(), last, "  nor moves the team drawer")
eq(#rows(), 2, "  nor changes the list")
A.SetSearch("cime")
eq(#rows(), 1, "a search narrows it")
-- The roster moves: worked out again; the sheet's character gone from it.
closed, sheet = 0, { guid = WoW.guild.members[4].guid }
WoW.guild.members[4].class = "MAGE"
A.SetSearch("")
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(2)
eq(#rows(), 1, "a roster read: the list follows")
eq(closed, 1, "  the sheet of one no longer in it closes")
WoW.guild.members[4].class = "WARRIOR"
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(2)
-- Its end.
closed = 0
A.SetSearch("cime")
click(panel.whoAll)
check(panel.online:IsShown() and not panel.whoAll:IsShown(), "Tout afficher: the filters again")
eq(panel.search:GetText() .. A.ViewState().search, "", "  its search gone")
check(s.online == true and s.expanded.orange == false and s.people == before, "  the saved choices untouched")
eq(closed, 1, "  the sheet closed")
s.online = nil

-- The other selections.
click(tabs[2])
click(warrior.teams.orange)
eq(panel.whoText:GetText(), "Guerrier · Parse Orange : 1", "a cell: a class in a team")
click(tabs[2])
check(A.ViewState().who == nil, "back to the Aperçu ends that list")
click(cells().profs[1])
eq(panel.whoText:GetText(), "Alchimie : 2", "a profession: its characters, an alt too")
eq(#rows(), 2, "  listed")
click(tabs[2])
click(cells().total.count)
eq(#rows(), 3, "the total: every player")
click(tabs[2])

-- « Niveau 60 uniquement »: the table, and the lists it opens.
WoW.guild.members[4].level = 58
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(2)
local cap = O._test.capBox()
check(not cap:GetChecked() and cap.text:GetText() == "Niveau 60 uniquement", "the level tick, unticked at first")
eq(warrior.count.text:GetText(), "2", "  every level")
cap:SetChecked(true)
click(cap)
check(cap:GetChecked(), "ticked")
eq(warrior.count.text:GetText() .. "/" .. cells().total.count.text:GetText(), "1/2", "  the table counts level 60 only")
check(not warrior.teams.bleu:IsEnabled(), "  in the teams too")
eq(cells().profs[1].count:GetText(), "2", "  the professions unchanged")
click(warrior.count)
eq(panel.whoText:GetText(), "Guerrier · niveau 60 : 1", "  its list says so")
eq(#rows(), 1, "  and holds as many")
click(tabs[2])
check(cap:GetChecked(), "  still ticked, back in the Aperçu")
click(cells().head.teams.orange)
eq(panel.whoText:GetText(), "Parse Orange · niveau 60 : 2", "  a team's too")
click(tabs[2])
click(cells().total.count)
eq(panel.whoText:GetText(), "Joueurs · niveau 60 : 2", "  and the total")
click(tabs[2])
click(warrior.teams.orange)
eq(panel.whoText:GetText(), "Guerrier · Parse Orange · niveau 60 : 1", "  and a cell")
click(tabs[2])
cap:SetChecked(false)
click(cap)
eq(warrior.count.text:GetText(), "2", "unticked: every level again")
WoW.guild.members[4].level = 60
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(2)

--------------------------------------------------------------------------------
-- The guild window: a button, its own view
--------------------------------------------------------------------------------
W.Hide()
local cf = newCommunitiesFrame()
WoW.fire("ADDON_LOADED", "Blizzard_Communities")
cf:UpdateCommunitiesTabs()
WoW.advance(0)
PP.GuildTab.Show()
local other = panel.viewsButton
-- The menu's entries as the client would open it, and the one picked.
local function entries()
    local out = {}
    other._menu(other, { CreateRadio = function(_, text, isSelected, pick) out[#out + 1] = { text = text, on = isSelected(), pick = pick } end })
    return out
end
local function choose(text)
    for _, e in ipairs(entries()) do if e.text == text then return e.pick() end end
    error("no entry " .. text)
end
local function shownEntry()
    for _, e in ipairs(entries()) do if e.on then return e.text end end
end
eq(A.HostKind(), "guild", "in the guild window")
eq(A.View() .. "/" .. A.View("window"), "list/overview", "  its own view: the list, /pp left on the Aperçu")
check(panel.body:IsShown() and not O._test.frame():IsShown(), "  the list drawn")
check(other:IsShown() and #entries() == 2 and shownEntry() == "Annuaire", "  a menu there, on the list")
local made = other._generated
A.Refresh()
eq(other._generated, made, "  not made again when nothing changed")
choose("Aperçu")
eq(A.View(), "overview", "clicked: the Aperçu")
check(shownEntry() == "Aperçu" and other._generated == made + 1, "  the menu on it, its text read again")
D.Open("teams")
eq(A.View(), "list", "an inside drawer: the list first")
eq(D.Current(), "teams", "  then the drawer")
check(shownEntry() == "Annuaire" and other._generated == made + 2, "  the menu follows")
D.Close()                                     -- sliding shut
choose("Aperçu")
eq(A.View(), "overview", "back to the Aperçu, a drawer still sliding shut")
eq(D._test.clip():IsShown() and D._test.clip():GetWidth() > 1, false, "  the drawer gone at once")
D.Open("teams")
choose("Aperçu")
eq(D.Current(), nil, "  an open one too")
-- The title gives way to the buttons.
panel._width = 900
A.Refresh()
check(panel.title:IsShown(), "the title, with room")
panel._width = 300
A.Refresh()
check(not panel.title:IsShown(), "  gone without")
panel._width = nil
-- A list of who opened there ends in the other window; each keeps its view.
click(cells().total.count)
check(A.ViewState().who ~= nil and A.View() == "list", "who a count is, in the guild window")
PP.GuildTab.Hide()
closed = 0
W.Show()
check(A.ViewState().who == nil and closed > 0, "opened in /pp: that list ends, its sheet closed")
eq(A.View(), "overview", "  /pp's own view, as it was left")
check(tabs[2]._locked and not tabs[1]._locked, "  its tab right")
click(tabs[1])
W.Hide()
PP.GuildTab.Show()
choose("Aperçu")
PP.GuildTab.Hide()
W.Show()
eq(A.View() .. "/" .. A.View("guild"), "list/overview", "the other way round too")

--------------------------------------------------------------------------------
-- The languages, the sizes
--------------------------------------------------------------------------------
click(tabs[2])
local f = O._test.frame()
local function box(b)
    local p = b._points[1]
    return p[4], -p[5], p[4] + b:GetWidth(), -p[5] + b:GetHeight()
end
for _, lang in ipairs({ "fr", "en" }) do
    PP.Settings.SetLanguage(lang)
    eq(tabs[2]:GetText(), lang == "fr" and "Aperçu" or "Overview", lang .. ": the tab")
    for _, size in ipairs({ { 626, 333 }, { 626, 468 }, { 866, 608 } }) do
        f._width, f._height = size[1], size[2]
        A.Refresh()
        local name = lang .. " " .. size[1] .. "x" .. size[2]
        local all, bad, bottom = {}, 0, 0
        for _, r in ipairs({ cells().head, cells().total, unpack(cells().rows) }) do
            all[#all + 1], all[#all + 2] = r.name, r.count
            for _, b in pairs(r.teams) do all[#all + 1] = b end
        end
        for _, b in ipairs(cells().profs) do all[#all + 1] = b end
        for i, b in ipairs(all) do
            local l, t, r, bt = box(b)
            if l < 0 or t < 0 or r > size[1] or bt > size[2] then bad = bad + 1 end
            bottom = math.max(bottom, bt)
            for j = 1, i - 1 do
                local l2, t2, r2, b2 = box(all[j])
                if l < r2 and l2 < r and t < b2 and t2 < bt then bad = bad + 1 end
            end
        end
        eq(bad, 0, name .. ": every cell inside, none over another")
        eq(bottom, O.Sizes(size[1], size[2]).height - 8, "  as tall as planned, a margin under it")
        -- The stub counts 7 px a character; this font measured 5.8 in game (2026-12-23), 6.2 for safety.
        check((O._test.texts().summary:GetUnboundedStringWidth() + cap.text:GetUnboundedStringWidth()) * 6.2 / 7 + 60 <= size[1], name .. ": the tick beside the summary")
        for _, b in ipairs(cells().profs) do
            check(b.text:GetUnboundedStringWidth() + 26 + 40 <= b:GetWidth(), name .. ": " .. b.text:GetText() .. " fits")
        end
    end
end
f._width, f._height = nil, nil
PP.Settings.SetLanguage("fr")

--------------------------------------------------------------------------------
-- No list to count; another guild; the switch
--------------------------------------------------------------------------------
local realModel = PP.Roster.Model
PP.Roster.Model = function() return nil, "loading" end
A.Refresh()
check(O._test.texts().notice:IsShown() and O._test.texts().notice:GetText() ~= "", "no roster yet: the list's own notice")
check(not cells().total.count:IsShown() and not classRow("MAGE").stripe:IsShown(), "  and no table")
PP.Roster.Model = realModel
A.Refresh()
check(cells().total.count:IsShown() and not O._test.texts().notice:IsShown(), "  the table once it is read")

eq(insets, -W.TABS_H, "the tabs are kept on screen")
click(warrior.name)
W.Hide()                                      -- hidden: the state goes all the same
closed = 0
PP.Settings.SetOverview(false)
eq(rawget(ParsePartoutDB, "overview"), false, "the switch off: saved")
eq(closed, 1, "  the sheet closed")
W.Show()
check(not tabs[1]:IsShown() and not tabs[2]:IsShown(), "  no tabs")
eq(A.View("guild"), "list", "  the guild window's view ends too")
eq(insets, 0, "  nor their room under the window")
check(A.ViewState().who == nil and panel.online:IsShown() and panel.body:IsShown(), "  the plain list")
A.ShowView("overview")
A.ShowWho({ class = "MAGE" })
eq(A.View(), "list", "  nothing opens it")
check(A.ViewState().who == nil, "  nor one of its lists")
builds = 0
A.Refresh()
eq(builds, 0, "  nothing computed")
PP.Settings.SetOverview(true)
eq(rawget(ParsePartoutDB, "overview"), nil, "on again: the default, not saved")
check(tabs[2]:IsShown() and A.View() == "list", "  the tabs back, on the list")
click(tabs[2])
PP.Settings.SetOverview(false)
check(panel.body:IsShown() and not O._test.frame():IsShown(), "off while it shows: the list at once")
W.Hide()
PP.GuildTab.Show()
check(not other:IsShown(), "  no menu in the guild window either")
PP.Settings.SetOverview(true)
check(other:IsShown(), "  back with it")
PP.GuildTab.Hide()
W.Show()

A.ShowWho({ class = "WARRIOR" })
WoW.guild.name = "Autre Guilde"
PP.Roster.Update()
WoW.advance(0)
check(A.ViewState().who == nil, "another guild: that list ends")

done("test_overview_ui")
