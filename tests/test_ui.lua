-- The Annuaire's UI (#18): the guild window's tab (which must never write a
-- field of Blizzard's frame), the panel in both hosts, its list, search and
-- filters, the drawers inside and outside, and GuildSpy's tabs beside ours.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

-- Class art and colours, as the client has them (Blizzard_SharedXML/SharedConstants.lua).
CLASS_ICON_TCOORDS = { WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 } }
RAID_CLASS_COLORS = { WARRIOR = { colorStr = "ffc69b6d" }, MAGE = { colorStr = "ff3fc7eb" } }

local n = 0
local function member(name, rank, note, online, extra)
    n = n + 1
    local m = { name = name, rank = rank, level = 60, class = "WARRIOR", className = "Guerrier", zone = "Orgrimmar",
                note = note or "", online = online == true, guid = string.format("Player-1-%08X", n) }
    for k, v in pairs(extra or {}) do m[k] = v end
    return m
end
WoW.guild = {
    name = "Parse Partout", myRank = 5,
    ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member", "Initiate" },
    members = {
        member("Aline Dubois", 5, "", true, { class = "MAGE", className = "Mage", level = 40, guid = "Player-1-0000A11E" }),
        member("Gm Boss", 0),
        member("Emma Sapin", 1, "Parse Orange", true),
        member("Kira Orage", 4, "Parse Orange", true, { prof1 = { 171, "Alchimie" }, prof2 = { 182, "Herboristerie" } }),
        member("Kira Bouclier", 5, "Main: Kira Orage", false, { prof1 = { 202, "Ingénierie" } }),
        member("Mila Sauge", 4, "Parse Orange", false, { race = 4 }),
        member("Nox Sauge", 5, "Main: Mila Sauge", true, { zone = "Ashenvale", level = 59 }),
        member("Max Tilleul", 4, "Parse Bleu", false, { level = 58 }),
        member("Init Iate", 6),
        member("Lost Alt", 5, "Main: Nobody"),
    },
}

-- GuildSpy, as far as its tabs and panel go (GuildSpy UI.lua): loaded too.
local gsCalls = {}
GuildSpy = { UI = {} }
local GSUI = GuildSpy.UI
function GSUI.PlaceTab() gsCalls[#gsCalls + 1] = "PlaceTab" end
function GSUI.HideInGuild() gsCalls[#gsCalls + 1] = "HideInGuild" end
function GSUI.ShowInGuild() gsCalls[#gsCalls + 1] = "ShowInGuild" end
function GSUI.ShowProfessions() gsCalls[#gsCalls + 1] = "ShowProfessions" end

WoW.addonVersion = "0.2.0"     -- a packaged build: no dev tools
local PP = loadAddon()
local A, D, T = PP.Annuaire, PP.Drawers, PP.GuildTab
local function click(w, button) w._scripts.OnClick(w, button or "LeftButton") end

--------------------------------------------------------------------------------
-- The guild window's tab
--------------------------------------------------------------------------------
local cf = newCommunitiesFrame()
WoW.fire("ADDON_LOADED", "Blizzard_Communities")
cf:UpdateCommunitiesTabs()
WoW.advance(0)
local tab, host = T._test.tab(), T._test.host()
check(tab and host, "the tab and its host were made")
check(tab:IsShown(), "the tab shows with the guild's tabs")
local p = tab._points[1]
check(p and p[2] == cf.ChatTab, "  second, under the Chat tab (test_opening.lua: the rest of the order)")
eq(tab.tooltip, "Annuaire", "  named in French")
eq(tab.Icon._file, T.ICON, "  the emblem its icon")
check(not host:IsShown(), "the panel isn't shown yet")

-- GuildSpy's tab shown: ours stays second (GuildSpy's hangs under Blizzard's).
GSUI.tab = CreateFrame("CheckButton", nil, cf)
GSUI.PlaceTab()
cf:UpdateCommunitiesTabs()
WoW.advance(0)
p = tab._points[1]
check(p and p[2] == cf.ChatTab, "GuildSpy's tab shown: ours stays second")

-- A community selected: no guild tabs, no Annuaire.
cf:selectClub(false)
WoW.advance(0)
check(not tab:IsShown(), "a community hides the tab")
cf:selectClub(true)
WoW.advance(0)
check(tab:IsShown(), "the guild again shows it")

-- Our tab clicked: our panel over the content, Blizzard's tabs unchecked, GuildSpy's panel hidden.
gsCalls = {}
tab:SetChecked(true)
click(tab)
check(host:IsShown(), "the tab shows the panel")
eq(A.HostKind(), "guild", "  the directory in the guild window")
check(tab:GetChecked() and not cf.RosterTab:GetChecked(), "  our tab checked, Blizzard's not")
eq(gsCalls[1], "HideInGuild", "  GuildSpy's panel hidden")
eq(host:GetFrameStrata(), "HIGH", "the host one strata above the window")
eq(host:GetFrameLevel(), T.LEVEL, "  at its level")
-- Blizzard lays its tabs out again (a roster refresh): ours stays the checked one.
cf:UpdateCommunitiesTabs()
WoW.advance(0)
check(host:IsShown() and tab:GetChecked() and not cf.RosterTab:GetChecked(), "a re-layout keeps our tab checked")

-- /pp while the directory is in the guild window: it stays there.
SlashCmdList.PARSEPARTOUT("")
check(not PP.Window.IsShown(), "/pp leaves the directory in the guild tab")

-- GuildSpy's tab clicked: ours goes away.
GSUI.ShowInGuild()
check(not host:IsShown() and not tab:GetChecked(), "GuildSpy's panel hides ours")
-- A Blizzard tab clicked, even the current one: ours goes away.
click(tab)
cf:clickTab("RosterTab", "CHAT")
check(not host:IsShown(), "a Blizzard tab hides the panel")
click(tab)
cf:Hide()
check(not host:IsShown(), "closing the guild window hides it")
cf:Show()

--------------------------------------------------------------------------------
-- The list
--------------------------------------------------------------------------------
click(tab)
local panel = A.Panel()
check(panel:IsVisible(), "the panel is up")
eq(panel.title:GetText(), "Annuaire de guilde", "its title")
check(panel.logo:IsShown(), "  with the emblem in the guild window")
check(not panel.versions:IsShown(), "a Member's packaged build has no Versions button")
eq(panel.online.text:GetText(), "Joueurs en ligne", "the online filter")
eq(panel.cap.text:GetText(), "Niveau 60 uniquement", "the level filter names the client's cap")

local function rows()
    local _, list = WoW.drawList(panel.box, panel)
    return list or {}
end
local function headerRow(key)
    for _, r in ipairs(rows()) do if r.el.kind == "header" and r.el.key == key then return r end end
end
local function personRow(name)
    for _, r in ipairs(rows()) do
        if r.el.kind ~= "header" and r.name:GetText():find(name, 1, true) then return r end
    end
end

-- Closed sections: one header each, with its online count.
local h = headerRow("orange")
eq(h.hName:GetText(), "Parse Orange", "the team's name")
eq(h.hCount:GetText(), "2/2 en ligne", "  two persons, both online (Mila through Nox)")
eq(h.hLeft._vertex[2], PP.Directory.SECTION_COLORS.orange[2], "  its header in the team's colour")
eq(headerRow("unknown").hName:GetText(), "Rangs non reconnus", "an unmapped rank is shown")
eq(headerRow("unlinked").hName:GetText(), "Alts à relier", "  and an unlinked alt")
check(headerRow("noteam") == nil, "no 'without a team' section when empty")

-- First open: every section closed, Leadership and the friends too, since
-- this player has no team (test_alts.lua has the player's team open).
check(headerRow("direction").el.open == false and headerRow("friends").el.open == false,
    "first open: Leadership and the friends closed")
eq(next(ParsePartoutDB.annuaire.expanded or {}), nil, "  nothing saved until the player chooses")

-- Opening a team: its persons, class colours, the alts played now in the
-- nest, the others behind the chevron.
click(h)
eq(ParsePartoutDB.annuaire.expanded.orange, true, "an open section is saved")
local kira = personRow("Kira Orage")
check(kira, "Kira Orage is listed")
check(kira.name:GetText():find("|cffc69b6d", 1, true), "  in his class colour")
eq(kira.info:GetText(), "", "  a raider: nothing in the rank column (his section says it)")
check(kira.chevron:IsShown() and kira.el.open == false, "  a chevron: an offline alt, folded")
check(personRow("Kira Bouclier") == nil, "  that alt hidden")
check(not kira.treeV:IsShown(), "  no tree line on a main")
local mila = personRow("Mila Sauge")
check(mila.name:GetText():find("|cffc69b6d", 1, true), "an offline main playing an alt shows online")
check(mila.dot:IsShown(), "  the online dot")
eq(mila.zone:GetText(), "", "  no zone of her own: her alt's row has it")
check(not mila.chevron:IsShown(), "  no chevron: her only alt is the one she plays")
local nox = personRow("Nox Sauge")
check(nox and nox.el.kind == "alt", "the alt she plays, in the nest while she is folded")
check(nox.treeV:IsShown() and nox.treeH:IsShown(), "  under a '└'")
check(nox.iconDot:IsShown() and not nox.dot:IsShown(), "  its online dot on its class icon")
eq(nox.zone:GetText(), "Ashenvale", "  its zone")
eq(nox.level:GetText(), "59", "  its level")
click(kira)
check(personRow("Kira Bouclier") and personRow("Kira Bouclier").el.kind == "alt", "the chevron shows the offline alt")
check(personRow("Kira Orage").el.open, "  the person open")
check(personRow("Emma Sapin") == nil, "a leader isn't listed in the team")

-- The column headers, over their columns.
local function x(fs) return fs._points[1][4] end
eq(panel.colLevel.text:GetText(), "Niv.", "the column headers: Niv.")
eq(panel.colName.text:GetText(), "Personnage", "  Personnage")
eq(panel.colInfo.text:GetText(), "Rang · Équipe", "  Rang · Équipe")
eq(panel.colZone.text:GetText(), "Zone", "  Zone")
kira = personRow("Kira Orage")
eq(x(panel.colInfo) + 4, x(kira.info), "  'Rang · Équipe' over its column")
eq(x(panel.colZone) + 4, x(kira.zone), "  'Zone' over its column")

-- The sort (#43): a header's click sorts by its column, a second click
-- reverses it, its arrow shows the order; saved unless it's the default (by
-- name, A to Z), so a /reload keeps it.
local function before(a, b)
    local ia, ib
    for i, r in ipairs(rows()) do
        if r.el.kind ~= "header" and r.name:GetText():find(a, 1, true) then ia = ia or i end
        if r.el.kind ~= "header" and r.name:GetText():find(b, 1, true) then ib = ib or i end
    end
    return ia ~= nil and ib ~= nil and ia < ib
end
local function flipped(hd) return hd.arrow:IsShown() and hd.arrow._texCoord[3] == 1 end
check(panel.colName.arrow:IsShown() and not panel.colLevel.arrow:IsShown(), "the sort: by name until the player picks one")
check(flipped(panel.colName), "  A to Z: the arrow flipped")
eq(panel.colName.arrow._points[1][4], 8 + #"Personnage" * 7 + 3, "  after the header's text")
check(panel.colProf.arrow == nil, "  Métiers isn't sortable")
check(before("Kira Orage", "Mila Sauge"), "  Kira before Mila")
eq(ParsePartoutDB.annuaire.sort, nil, "  nothing saved")
click(panel.colName)
eq(ParsePartoutDB.annuaire.sort, "name", "a click on the column sorted: reversed, saved")
eq(ParsePartoutDB.annuaire.desc, true, "  Z to A")
check(panel.colName.arrow:IsShown() and not flipped(panel.colName), "  the arrow down")
check(before("Mila Sauge", "Kira Orage"), "  the list follows: Mila before Kira")
click(panel.colLevel)
eq(ParsePartoutDB.annuaire.sort, "level", "a click on Niv.: by level")
eq(ParsePartoutDB.annuaire.desc, true, "  highest first")
check(panel.colLevel.arrow:IsShown() and not flipped(panel.colLevel), "  the arrow on Niv., down")
check(not panel.colName.arrow:IsShown(), "  none on Personnage")
eq(panel.st.sort.by, "level", "  the list's order")
click(panel.colLevel)
eq(ParsePartoutDB.annuaire.desc, nil, "a second click: lowest first")
check(flipped(panel.colLevel), "  the arrow flipped")
click(panel.colInfo)
eq(ParsePartoutDB.annuaire.sort .. "/" .. tostring(ParsePartoutDB.annuaire.desc), "rank/true", "Rang · Équipe: highest first")
click(panel.colZone)
eq(ParsePartoutDB.annuaire.sort .. "/" .. tostring(ParsePartoutDB.annuaire.desc), "zone/nil", "Zone: A to Z")
check(flipped(panel.colZone), "  its arrow")
-- What a /reload reads back.
ParsePartoutDB.annuaire.sort, ParsePartoutDB.annuaire.desc = "level", true
A.Refresh()
check(panel.colLevel.arrow:IsShown() and not flipped(panel.colLevel), "a saved sort is read back: by level, highest first")
ParsePartoutDB.annuaire.sort = "bogus"
A.Refresh()
check(panel.colName.arrow:IsShown() and flipped(panel.colName), "  an unknown one: by name")
ParsePartoutDB.annuaire.sort, ParsePartoutDB.annuaire.desc = "zone", nil
click(panel.colName)
eq(ParsePartoutDB.annuaire.sort, nil, "back to by name, A to Z: nothing saved")
eq(ParsePartoutDB.annuaire.desc, nil, "  nor a direction")
-- Its tooltip: what a click does, and the Direction's exception.
panel.colLevel._scripts.OnEnter(panel.colLevel)
local sortTip = {}
for _, l in ipairs(GameTooltip._lines or {}) do sortTip[#sortTip + 1] = type(l) == "table" and (l.text or l[1]) or l end
panel.colLevel._scripts.OnLeave(panel.colLevel)
sortTip = table.concat(sortTip, " | ")
check(sortTip:find("Niv.", 1, true) and sortTip:find("encore pour inverser", 1, true), "the header's tooltip: how to sort")
check(sortTip:find("La Direction reste dans l'ordre des rangs.", 1, true), "  the Direction's exception")
-- One row per character: the Direction stays by name, and says so (Codex, #44).
ParsePartoutDB.showMains = false
panel.colLevel._scripts.OnEnter(panel.colLevel)
local namesTip = {}
for _, l in ipairs(GameTooltip._lines or {}) do namesTip[#namesTip + 1] = type(l) == "table" and (l.text or l[1]) or l end
panel.colLevel._scripts.OnLeave(panel.colLevel)
namesTip = table.concat(namesTip, " | ")
check(namesTip:find("La Direction reste dans l'ordre des noms.", 1, true)
      and not namesTip:find("ordre des rangs", 1, true), "  the mains unticked: in name order")
ParsePartoutDB.showMains = nil

-- The tooltip: on the main, rank (the guild's own name), note, alts, where
-- they play; on an alt's row, the alt, its main.
local function tipOf(r)
    r._scripts.OnEnter(r)
    local tip = {}
    for _, l in ipairs(GameTooltip._lines or {}) do tip[#tip + 1] = type(l) == "table" and (l.text or l[1]) or l end
    r._scripts.OnLeave(r)
    return tip
end
local tip = tipOf(personRow("Mila Sauge"))
local text = table.concat(tip, " | ")
check(tip[1]:find("Mila Sauge", 1, true), "the main's tooltip: the main")
check(text:find("Raider", 1, true) and text:find("Note : Parse Orange", 1, true) and text:find("Alts : ", 1, true),
      "  rank, note, alts")
check(text:find("En ligne sur", 1, true), "  and where she plays")
eq(tip[3], "60 Elfe de la nuit Guerrier", "  level, race and class, the client's names (#73)")
local noxTip = tipOf(personRow("Nox Sauge"))
eq(noxTip[3], "59 Guerrier", "  no race in the club: level and class, as before")
check(noxTip[1]:find("Nox Sauge", 1, true) and table.concat(noxTip, " | "):find("Main : ", 1, true),
    "the alt's row: the alt's own tooltip, naming its main")

-- Columns: the zone at the same x on a main's row and its alt's; the name
-- has the room the written class had.
eq(x(personRow("Nox Sauge").zone), x(personRow("Mila Sauge").zone), "the zone column lines up under an alt")
check(A.Columns(PP.Window.WIDTH - 54).nameW >= 170 and A.Columns(605).nameW >= 180,
    "  the name column: >= 170 in the window, >= 180 in the guild tab, beside the professions")

-- The professions (the guild club's): two cells at the end, icons only in
-- the window and the guild tab, their names too in a wide list; searched.
kira = personRow("Kira Orage")
eq(panel.colProf.text:GetText(), "Métiers", "the professions' header: Métiers")
eq(x(panel.colProf) + 4, x(kira.prof1Icon), "  over its column")
check(kira.prof1Icon:IsShown() and kira.prof2Icon:IsShown(), "Kira: two profession icons")
eq(kira.prof1Icon._file, "Interface\\Icons\\Trade_Alchemy", "  Alchimie's icon first")
eq(kira.prof2Icon._file, A.PROF_ICONS[182], "  then Herboristerie's")
check(not kira.prof1:IsShown(), "  no names: no room for them")
check(x(kira.zone) + A.Columns().zoneW < x(kira.prof1Icon), "  the zone ends before them")
check(not personRow("Mila Sauge").prof1Icon:IsShown(), "no profession: no icon")
local kiraTip = table.concat(tipOf(kira), " | ")
check(kiraTip:find("Métiers : Alchimie, Herboristerie", 1, true), "  the tooltip names them")
eq(A.ProfIcon(999), "Interface\\Icons\\INV_Misc_QuestionMark", "an unknown skill line: the question mark")
panel.body._width = 820
A.Refresh()
kira = personRow("Kira Orage")
check(kira.prof1:IsShown() and kira.prof1:GetText() == "Alchimie", "a wide list: the names too")
eq(kira.prof2:GetText(), "Herboristerie", "  both")
eq(x(kira.prof2Icon), x(kira.prof1Icon) + A.Columns(820).profW + 4, "  the second in its own column")
panel.body._width = 300
A.Refresh()
check(not personRow("Kira Orage").prof1Icon:IsShown() and not panel.colProf:IsShown(),
    "narrow: no professions (the tooltip has them)")
panel.body._width = nil
A.Refresh()
panel.search:SetText("ingenierie")
panel.search._scripts.OnTextChanged(panel.search)
local byProf = {}
for _, r in ipairs(rows()) do byProf[#byProf + 1] = r.el.kind == "header" and ("#" .. r.el.key) or r.name:GetText() end
check(#byProf == 3 and byProf[3]:find("Kira Bouclier", 1, true), "a search for a profession, without its accent: the alt that has it, under its main")
panel.search:SetText("")
panel.search._scripts.OnTextChanged(panel.search)

-- A leader's row: one line, the guild's rank name and the team's short name
-- in the rank column, the team in a colour that doesn't read as offline.
click(headerRow("direction"))
local emma = personRow("Emma Sapin")
eq(emma.info:GetText(), "|cffffd100Conclave|r · " .. A.TeamText("orange"), "a leader: rank and team")
check(A.TeamText("orange"):find("Orange|r", 1, true) and not A.TeamText("orange"):find("Parse", 1, true),
    "  the team's short name")
eq(A.TeamText("noir"), "|cffe0e0f5Noir|r", "Parse Noir's name in silver, lighter than its bar")
eq(A.TeamText("gris"), "|cff9d9d9dGris|r", "  Parse Gris's in the poor-item grey, apart from Noir's (#117)")
click(headerRow("direction"))
eq(ParsePartoutDB.annuaire.expanded.direction, false, "  closing a section is saved too")

-- Right-click: Blizzard's own guild member menu, with the club's data.
WoW.menus = {}
local kiraRow = personRow("Kira Orage")
kiraRow._scripts.OnClick(kiraRow, "RightButton")
local menu = WoW.menus[1]
eq(menu and menu.which, "COMMUNITIES_GUILD_MEMBER", "right-click: the roster's own menu")
eq(menu and menu.data.name, "Kira Orage", "  for that member")
eq(menu and menu.data.clubInfo and menu.data.clubInfo.clubId, 77, "  with the guild club's data")
eq(personRow("Kira Orage").el.open, true, "  without folding the person")
WoW.noClub = true
kiraRow._scripts.OnClick(kiraRow, "RightButton")
eq(WoW.menus[2] and WoW.menus[2].which, "FRIEND", "no guild club: the chat name's menu")
WoW.noClub = nil
-- In combat in an instance the club's data is secret (#46): the chat name's
-- menu, no error.
for _, how in ipairs({ "list", "member" }) do
    WoW.menus = {}
    WoW.clubSecret = how
    kiraRow._scripts.OnClick(kiraRow, "RightButton")
    eq(WoW.menus[1] and WoW.menus[1].which, "FRIEND", "a secret club (" .. how .. "): the chat name's menu")
end
WoW.clubSecret = nil
WoW.menus = { {}, {} }   -- the next checks count from the third menu
-- An offline main shown through its alt: the alt's menu, the one to
-- whisper or invite; the alt's row, the same.
mila = personRow("Mila Sauge")
mila._scripts.OnClick(mila, "RightButton")
eq(WoW.menus[3] and WoW.menus[3].data.name, "Nox Sauge", "a main shown through its alt: the alt's menu")
nox = personRow("Nox Sauge")
nox._scripts.OnClick(nox, "RightButton")
eq(WoW.menus[4] and WoW.menus[4].data.name, "Nox Sauge", "  and the alt's own row")

-- "Afficher les mains" unticked (the panel's checkbox, the options page's
-- too): one row per character, by name.
eq(panel.mains.text:GetText(), "Afficher les mains", "the mains checkbox")
check(panel.mains:GetChecked(), "  ticked by default")
eq(panel.mains._points[1][2], panel.online, "  after 'Joueurs en ligne'")
eq(panel.cap._points[1][2], panel.mains, "  and before the level filter")
panel.mains:SetChecked(false)
click(panel.mains)
eq(rawget(ParsePartoutDB, "showMains"), false, "  unticked: saved")
local flat = {}
for _, r in ipairs(rows()) do if r.el.kind ~= "header" then flat[#flat + 1] = r.el.kind .. ":" .. r.el.char.name end end
eq(table.concat(flat, ","), "char:Kira Bouclier,char:Kira Orage,char:Mila Sauge,char:Nox Sauge",
    "  Parse Orange: each character its own row, by name")
check(not personRow("Nox Sauge").treeV:IsShown(), "  no nest")
mila = personRow("Mila Sauge")
check(mila.name:GetText():find("|cff808080", 1, true) and not mila.dot:IsShown(), "  Mila as she is: offline")
check(not mila.chevron:IsShown(), "  no chevron")
mila._scripts.OnClick(mila, "RightButton")
eq(WoW.menus[5] and WoW.menus[5].data.name, "Mila Sauge", "  her own menu")
PP.Options._test.panel:Show()
local mainsBox = PP.Options._test.showMains
eq(mainsBox.label:GetText(), "Afficher les mains", "the options page: the same setting")
check(not mainsBox:GetChecked(), "  unticked there too")
mainsBox:SetChecked(true)
click(mainsBox)
eq(rawget(ParsePartoutDB, "showMains"), nil, "  ticked again: the default isn't saved")
check(panel.mains:GetChecked() and personRow("Nox Sauge").treeV:IsShown(), "  the panel follows")
PP.Options._test.panel:Hide()
click(personRow("Kira Orage"))                   -- folded again for what follows

-- Search: an alt reveals itself under its main; the saved state doesn't change.
panel.search:SetText("boucl")
panel.search._scripts.OnTextChanged(panel.search)
local found = rows()
eq(#found, 3, "searching an alt: its section, its main, the alt")
check(found[3].name:GetText():find("Kira Bouclier", 1, true), "  the alt under its main")
eq(ParsePartoutDB.annuaire.expanded.gris, nil, "  nothing saved by the search")
panel.search:SetText("zzz")
panel.search._scripts.OnTextChanged(panel.search)
eq(#rows(), 0, "no match: nothing listed")
check(panel.empty:IsShown() and panel.empty:GetText() == "Personne ne correspond à la recherche.", "  and why")
check(not panel.colbar:IsShown(), "  and no column headers over nothing")
panel.search:SetText("")
panel.search._scripts.OnTextChanged(panel.search)

-- The filters: saved, and the list follows.
panel.online:SetChecked(true)
click(panel.online)
eq(ParsePartoutDB.annuaire.online, true, "the online filter is saved")
check(personRow("Mila Sauge"), "online: Mila stays through Nox")
eq(headerRow("orange").hCount:GetText(), "2 joueurs en ligne", "  a header counts the players online")
eq(headerRow("bleu").hCount:GetText(), "", "  nothing when nobody is")
panel.cap:SetChecked(true)
click(panel.cap)
check(personRow("Mila Sauge") == nil, "online and level 60: Nox is 59, Mila goes")
panel.online:SetChecked(false)
click(panel.online)
panel.cap:SetChecked(false)
click(panel.cap)
eq(ParsePartoutDB.annuaire.online, nil, "an unticked filter isn't saved")
-- "Mon niveau" (#170): saved, its own range, and it follows a level gained.
local realLevel = WoW.level
WoW.level = 53
eq(panel.near.text:GetText(), "Mon niveau ±5", "the filter around my level")
eq(panel.near._points[1][2], panel.cap, "  after the level filter")
panel.near:SetChecked(true)
click(panel.near)
eq(ParsePartoutDB.annuaire.near, true, "  saved")
check(personRow("Mila Sauge") == nil, "  at 53: Nox (59) is out of reach")
check(not panel.online:GetChecked(), "  'Joueurs en ligne' isn't ticked by it")
WoW.fire("PLAYER_LEVEL_UP", 54)
check(personRow("Mila Sauge"), "  54 gained, before UnitLevel says so: Nox joins, under Mila")
eq(headerRow("orange").hCount:GetText(), "1 joueur en ligne", "  a header counts who is online in the range (Kira, 60, is not)")
eq(A.Target({ kind = "person", person = { main = "main" }, active = "alt", target = "match" }), "match",
    "  a row's menu: the character the filter listed it for")
panel.near._scripts.OnEnter(panel.near)
check(table.concat(GameTooltip._lines, "|"):find("du niveau 49 au niveau 59", 1, true), "  its tooltip says the range")
panel.near._scripts.OnLeave(panel.near)
A._test.view().level = nil
WoW.level = 60
local top = A.NearRange()
eq(top[1] .. "-" .. top[2], "55-60", "  at 60: up to the cap")
panel.near:SetChecked(false)
click(panel.near)
eq(ParsePartoutDB.annuaire.near, nil, "  unticked: not saved")
WoW.level = realLevel
-- Four boxes: short of room, the level filter's label gives up its last word.
local wasW = panel._width
panel._width = 300
A.Refresh()
eq(panel.cap.text:GetText(), "Niveau 60", "a narrow row: the short label")
panel._width = 2000
A.Refresh()
eq(panel.cap.text:GetText(), "Niveau 60 uniquement", "  a wide one: the whole label")
panel._width = wasW
A.Refresh()

-- A narrow list: no rank column, one line per row.
panel.body._width = 300
A.Refresh()
check(not personRow("Kira Orage").info:IsShown() and not panel.colInfo:IsShown(), "narrow: no rank column")
check(A.Columns(300).nameW > A.Columns(300).zoneW, "  the name gets the room")
panel.body._width = nil
A.Refresh()

-- The footer: the guild in numbers on the left, when it was read on the right.
local stats = PP.Directory.Stats(PP.Roster.Model())
eq(panel.footer:GetText(), A.StatsText(stats), "the footer counts the guild")
check(stats.alts > 0 and panel.footer:GetText():find("Alts reliés : |cffffffff" .. stats.alts .. "|r", 1, true),
      "  in French, the numbers in white")
check(panel.stamp:GetText():find("Liste lue", 1, true), "  and says when the roster was read")

-- An incomplete roster: the last complete list, labelled.
WoW.guild.hideOffline = true
PP.Roster.Update()
check(personRow("Kira Orage"), "the last complete list stays")
check(panel.footer:GetText():find("ne fournit que les membres en ligne", 1, true), "  the footer says why")
eq(panel.stamp:GetText(), "", "  over the whole line")

-- Only in Parse Partout. Another guild: no tab, no panel, nothing read, and
-- /pp says why instead of opening.
WoW.guild.name = "Autre Guilde"
PP.Roster.Update()
WoW.advance(0)
check(not host:IsShown() and not tab:IsShown(), "another guild: no tab, no panel")
eq(PP.Roster.Model(), nil, "  nothing of it read")
newChat()
SlashCmdList.PARSEPARTOUT("")
check(not PP.Window.IsShown(), "  /pp doesn't open the directory")
local said = newChat()
check(said[1] and said[1]:find("réservé aux membres de la guilde Parse Partout", 1, true), "  and says why")
-- Back in Parse Partout, offline members hidden: nothing of the read from before.
WoW.guild.name = "Parse Partout"
PP.Roster.Update()
WoW.advance(0)
check(tab:IsShown(), "back in Parse Partout: the tab again")
click(tab)
eq(#rows(), 0, "  nothing of the read from before")
check(panel.empty:GetText():find("ne fournit que les membres en ligne", 1, true), "  and the incomplete-roster notice")
WoW.guild.hideOffline = nil
PP.Roster.Update()

--------------------------------------------------------------------------------
-- The drawers, inside the guild window
--------------------------------------------------------------------------------
eq(D.Mode(), "inside", "in the guild window the drawers slide inside")
click(panel.teams)
eq(D.Current(), "teams", "Équipes opens")
check(panel.teams._locked, "  its button lit")
local clip = D._test.clip()
clip._scripts.OnUpdate(clip, D.SLIDE / 2)
check(clip:GetWidth() > 0 and clip:GetWidth() < D.WIDTH, "it slides")
D._test.finish()
eq(clip:GetWidth(), D.WIDTH, "  to its width")
local bp = panel.body._points[2]
check(bp and bp[2] == clip, "the list narrows beside it")
eq(D.Team(), "orange", "the last team opened is shown")
local teams = D._test.pages().teams
local drawn = {}
local _, trows = WoW.drawList(teams.box, teams)
for _, r in ipairs(trows) do drawn[#drawn + 1] = r.el.title or r.text:GetText() end
local listed = table.concat(drawn, " | ")
check(listed:find("Encadrement", 1, true) and listed:find("Emma Sapin", 1, true), "Encadrement: the Conclave on Parse Orange")
check(listed:find("Raideurs · 2", 1, true), "  Raideurs · 2")
for _, r in ipairs(trows) do
    if r.el.char and r.el.char.name == "Kira Orage" then
        WoW.menus = {}
        click(r)
        eq(#WoW.menus, 0, "  a left click: no menu")
        click(r, "RightButton")
        eq(WoW.menus[1] and WoW.menus[1].data.name, "Kira Orage", "  a right-click on a raider: the game's menu")
    end
end
check(listed:find("Kira Orage", 1, true) and listed:find("Mila Sauge", 1, true), "  the two raiders")
-- Opening another team in the list switches the drawer.
click(headerRow("bleu"))
eq(D.Team(), "bleu", "opening Parse Bleu switches the drawer")
-- An addon household (#5): Emma (Conclave, Orange) and Max (Bleu raider,
-- offline), Emma the display main. Bleu's list shows Max, online on Emma.
local function guidOf(name)
    for _, m in ipairs(WoW.guild.members) do if m.name == name then return m.guid end end
end
local realLinks = PP.AltsLive.Links
local hm = { guidOf("Emma Sapin"), guidOf("Max Tilleul") }
table.sort(hm)
PP.AltsLive.Links = function()
    return { list = { { main = guidOf("Emma Sapin"), members = hm } }, isolated = {}, sig = "emma" }
end
PP.Roster.Relink()
D.SelectTeam("bleu")
local hdrawn = {}
local _, hrows = WoW.drawList(teams.box, teams)
for _, r in ipairs(hrows) do hdrawn[#hdrawn + 1] = (r.el.title or r.text:GetText()) .. "~" .. tostring(r.el.right) end
local hlisted = table.concat(hdrawn, " | "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
check(hlisted:find("Max Tilleul~En ligne sur Emma Sapin", 1, true), "a household in Bleu: its Bleu raider, online on Emma")
-- The right-click menu in the drawer: the one online, else the row's own.
local function menuOf(rows, name)
    WoW.menus = {}
    for _, r in ipairs(rows) do
        if (r.el.title or r.text:GetText()):find(name, 1, true) then click(r, "RightButton") end
    end
    return WoW.menus[1] and WoW.menus[1].data.name
end
eq(menuOf(hrows, "Max Tilleul"), "Emma Sapin", "  right-click Max: Emma's menu")
eq(menuOf(hrows, "Encadrement"), nil, "  a title: no menu")
-- Emma offline, only an alt by note online: the drawer names it, as the raid
-- invites do (Codex on #182).
local emmaRow
for _, m in ipairs(WoW.guild.members) do if m.name == "Emma Sapin" then emmaRow = m end end
emmaRow.online = false
table.insert(WoW.guild.members, member("Lou Ravel", 5, "Main: Emma Sapin", true))
PP.Roster.Update()
D.SelectTeam("bleu")
hdrawn = {}
_, hrows = WoW.drawList(teams.box, teams)
for _, r in ipairs(hrows) do hdrawn[#hdrawn + 1] = (r.el.title or r.text:GetText()) .. "~" .. tostring(r.el.right) end
hlisted = table.concat(hdrawn, " | "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
check(hlisted:find("Max Tilleul~En ligne sur Lou Ravel", 1, true), "  Emma offline: online on her alt by note, Lou")
table.remove(WoW.guild.members)
emmaRow.online = true
PP.Roster.Update()
PP.AltsLive.Links = realLinks
PP.Roster.Relink()
D.SelectTeam("bleu")
-- Closing keeps the search and the open sections.
panel.search:SetText("kira")
panel.search._scripts.OnTextChanged(panel.search)
click(teams.close)
D._test.finish()
eq(D.Current(), nil, "the drawer closes")
check(not clip:IsShown(), "  and hides")
eq(panel.search:GetText(), "kira", "  the search kept")
eq(ParsePartoutDB.annuaire.expanded.orange, true, "  the open sections kept")
panel.search:SetText("")
panel.search._scripts.OnTextChanged(panel.search)
-- A team opened while the drawer is closed: the drawer reopens on it.
click(headerRow("gris"))
click(panel.teams)
D._test.finish()
eq(D.Team(), "gris", "reopened on the last team opened")
click(panel.teams)
D._test.finish()
click(headerRow("gris"))

-- A Member's packaged build: Versions never opens, even when asked directly.
D.Open("versions")
eq(D.Current(), nil, "a Member's packaged build can't open Versions")

-- The list narrows as the inside drawer slides: its rows follow at once,
-- both ways, not at the next roster read (Codex, #21).
panel.body._width = 500
A.Refresh()
check(personRow("Kira Orage").info:IsShown(), "a wide list shows the rank column")
click(panel.teams)
panel.body._width = 300                       -- the drawer's width taken from the list
clip._scripts.OnUpdate(clip, D.SLIDE / 2)
check(not personRow("Kira Orage").info:IsShown(), "  the drawer sliding in narrows the rows")
click(panel.teams)
panel.body._width = 500
D._test.finish()
check(personRow("Kira Orage").info:IsShown(), "  and closing widens them again")
panel.body._width = nil
A.Refresh()

-- Versions: a dev build shows it to any rank; opening it reads the target in the click.
WoW.addonMeta["X-Dev"] = "1"
WoW.guild.info = "Annuaire=0.2.0"
A.Refresh()
check(panel.versions:IsShown(), "a dev build shows Versions")
click(panel.versions)
eq(D.Current(), "versions", "Versions opens")
local vp = D._test.pages().versions
check(vp.target:GetText():find("Cible : 0.2.0", 1, true), "the target, read in the click")
check(vp.empty:IsShown(), "no version known yet")
click(vp.go)
check(vp.status:GetText():find("Vérification", 1, true), "Vérifier starts a check")
-- The first second also lands the throttled redraw of the start; the second
-- has only the countdown's tick.
WoW.advance(1)
WoW.advance(1)
check(vp.status:GetText():find("encore 13 s", 1, true), "  its countdown ticks each second")
local _, vrows = WoW.drawList(vp.box, vp)
local own
for _, r in ipairs(vrows) do
    if r.text:GetText():find("Aline Dubois", 1, true) then own = r end
end
check(own, "the asker's own version is listed")
WoW.menus = {}
click(own, "RightButton")
eq(WoW.menus[1] and WoW.menus[1].data.name, "Aline Dubois", "  right-click: the game's menu")
-- The deadline, then the throttled redraw (the kit's clock jumps to the end
-- of an advance first, so a redraw scheduled inside it lands after it).
WoW.advance(16)
WoW.advance(1)
check(vp.status:GetText():find("terminée", 1, true), "the check ends")
click(vp.close)
D._test.finish()
WoW.addonMeta["X-Dev"] = nil
WoW.guild.info = nil

--------------------------------------------------------------------------------
-- The standalone window: drawers outside, left when the right is off-screen
--------------------------------------------------------------------------------
click(tab)    -- hide it from the guild window first: a Blizzard tab
cf:clickTab("RosterTab", "ROSTER")
SlashCmdList.PARSEPARTOUT("")
check(PP.Window.IsShown(), "/pp opens the window")
eq(A.HostKind(), "window", "  the directory moved there")
check(not panel.logo:IsShown(), "  no emblem in the panel: the portrait has it")
eq(panel.title:GetText(), "Parse Partout", "  the guild's name beside the portrait")
eq(D.Mode(), "outside", "drawers slide outside the window")
click(panel.teams)
D._test.finish()
eq(D.Side(), "right", "on the right")
eq(clip:GetParent(), PP.Window._test.frame(), "  from the window's edge")
click(panel.teams)
D._test.finish()
local win = PP.Window._test.frame()
win._right, UIParent._right = 900, 1000
click(panel.teams)
D._test.finish()
eq(D.Side(), "left", "the left when the right would leave the screen")
click(panel.teams)
D._test.finish()
win._right, UIParent._right = nil, nil
-- Maximize: Blizzard's button pair, a bigger window, saved; restore.
check(win.MaxMin and win.MaxMin.MaximizeButton:IsShown(), "the window has a maximize button")
win.MaxMin:Maximize()
eq(win:GetWidth(), PP.Window.MAX_WIDTH, "maximized: wider")
eq(ParsePartoutDB.window.max, true, "  saved")
check(A.Columns(PP.Window.MAX_WIDTH - 14).nameW > A.Columns(PP.Window.WIDTH - 14).nameW, "  the name column grows with it")
win.MaxMin:Minimize()
eq(win:GetWidth(), PP.Window.WIDTH, "restored")
eq(ParsePartoutDB.window.max, nil, "  saved")
-- Our tab clicked while the window is open: the directory moves, the window closes.
cf:UpdateCommunitiesTabs()
WoW.advance(0)
click(tab)
check(not PP.Window.IsShown() and A.HostKind() == "guild", "the tab takes the directory from the window")

-- The language: the open texts follow.
SlashCmdList.PARSEPARTOUT("language en")
eq(panel.title:GetText(), "Guild directory", "English at once")
eq(tab.tooltip, "Directory", "  the tab's tooltip too")
SlashCmdList.PARSEPARTOUT("langue fr")

-- GuildSpy's professions tab hides ours too.
GSUI.ShowProfessions()
check(not host:IsShown(), "GuildSpy's professions hide our panel")

done("test_ui")
