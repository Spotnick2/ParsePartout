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
        member("Emma Sapin", 1, "Parse Vert", true),
        member("Kira Orage", 4, "Parse Vert", true),
        member("Kira Bouclier", 5, "Main: Kira Orage"),
        member("Mila Sauge", 4, "Parse Vert"),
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
local function click(w) w._scripts.OnClick(w, "LeftButton") end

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
check(p and p[2] == cf.GuildInfoTab, "  under the Info tab")
-- Blizzard's Preferred Play tab, when the client shows it: ours goes under it.
cf.GuildPreferredPlaySettingsTab:Show()
cf:UpdateCommunitiesTabs()
WoW.advance(0)
p = tab._points[1]
check(p and p[2] == cf.GuildPreferredPlaySettingsTab, "  under Preferred Play when it shows")
cf.GuildPreferredPlaySettingsTab:Hide()
cf:UpdateCommunitiesTabs()
WoW.advance(0)
eq(tab.tooltip, "Annuaire", "  named in French")
eq(tab.Icon._file, T.ICON, "  the emblem its icon")
check(not host:IsShown(), "the panel isn't shown yet")

-- GuildSpy's tab shown: ours goes under it, re-placed when GuildSpy places its own.
GSUI.tab = CreateFrame("CheckButton", nil, cf)
GSUI.PlaceTab()
WoW.advance(0)
p = tab._points[1]
check(p and p[2] == GSUI.tab, "under GuildSpy's tab once GuildSpy places it")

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
local h = headerRow("vert")
eq(h.hName:GetText(), "Parse Vert", "the team's name")
eq(h.hCount:GetText(), "2/2 en ligne", "  two persons, both online (Mila through Nox)")
eq(h.hLeft._vertex[2], PP.Directory.SECTION_COLORS.vert[2], "  its header in the team's colour")
eq(headerRow("unknown").hName:GetText(), "Rangs non reconnus", "an unmapped rank is shown")
eq(headerRow("unlinked").hName:GetText(), "Alts à relier", "  and an unlinked alt")
check(headerRow("noteam") == nil, "no 'without a team' section when empty")

-- Opening a team: its persons, the client's class names, an offline main's alt.
click(h)
eq(ParsePartoutDB.annuaire.expanded.vert, true, "an open section is saved")
local kira = personRow("Kira Orage")
check(kira, "Kira Orage is listed")
check(kira.name:GetText():find("|cffc69b6d", 1, true), "  in his class colour")
eq(kira.class:GetText(), "Guerrier", "  his class in the client's language")
eq(kira.alts:GetText(), "+ 1 alt", "  one alt, folded")
local mila = personRow("Mila Sauge")
check(mila.name:GetText():find("|cff808080", 1, true), "an offline main is grey")
check(mila.detail:GetText():find("Sur ", 1, true) and mila.detail:GetText():find("Nox Sauge", 1, true)
      and mila.detail:GetText():find("Ashenvale", 1, true), "  'Sur Nox Sauge' and where")
check(mila.dot:IsShown(), "  online through an alt")
click(mila)
check(personRow("Nox Sauge"), "a person opened shows its alts")
eq(personRow("Mila Sauge").alts:GetText(), "- 1 alt", "  and says so")
check(personRow("Emma Sapin") == nil, "a leader isn't listed in the team")

-- The tooltip: rank (the guild's own name), note, alts.
mila = personRow("Mila Sauge")
mila._scripts.OnEnter(mila)
local tip = {}
for _, l in ipairs(GameTooltip._lines or {}) do tip[#tip + 1] = type(l) == "table" and (l.text or l[1]) or l end
local text = table.concat(tip, "\n")
check(text:find("Raider", 1, true) and text:find("Note : Parse Vert", 1, true) and text:find("Alts : ", 1, true),
      "the tooltip: rank, note, alts")
mila._scripts.OnLeave(mila)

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
panel.search:SetText("")
panel.search._scripts.OnTextChanged(panel.search)

-- The filters: saved, and the list follows.
panel.online:SetChecked(true)
click(panel.online)
eq(ParsePartoutDB.annuaire.online, true, "the online filter is saved")
check(personRow("Mila Sauge"), "online: Mila stays through Nox")
panel.cap:SetChecked(true)
click(panel.cap)
check(personRow("Mila Sauge") == nil, "online and level 60: Nox is 59, Mila goes")
panel.online:SetChecked(false)
click(panel.online)
panel.cap:SetChecked(false)
click(panel.cap)
eq(ParsePartoutDB.annuaire.online, nil, "an unticked filter isn't saved")

-- A narrow list drops the class column.
panel.body._width = 300
A.Refresh()
check(not personRow("Kira Orage").class:IsShown(), "narrow: no class column")
panel.body._width = nil
A.Refresh()

-- An incomplete roster: the last complete list, labelled.
WoW.guild.hideOffline = true
PP.Roster.Update()
check(personRow("Kira Orage"), "the last complete list stays")
check(panel.footer:GetText():find("ne fournit que les membres en ligne", 1, true), "  the footer says why")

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
eq(D.Team(), "vert", "the last team opened is shown")
local teams = D._test.pages().teams
local drawn = {}
local _, trows = WoW.drawList(teams.box, teams)
for _, r in ipairs(trows) do drawn[#drawn + 1] = r.el.title or r.text:GetText() end
local listed = table.concat(drawn, " | ")
check(listed:find("Encadrement", 1, true) and listed:find("Emma Sapin", 1, true), "Encadrement: the Conclave on Parse Vert")
check(listed:find("Raideurs · 2", 1, true), "  Raideurs · 2")
check(listed:find("Kira Orage", 1, true) and listed:find("Mila Sauge", 1, true), "  the two raiders")
-- Opening another team in the list switches the drawer.
click(headerRow("bleu"))
eq(D.Team(), "bleu", "opening Parse Bleu switches the drawer")
-- Closing keeps the search and the open sections.
panel.search:SetText("kira")
panel.search._scripts.OnTextChanged(panel.search)
click(teams.close)
D._test.finish()
eq(D.Current(), nil, "the drawer closes")
check(not clip:IsShown(), "  and hides")
eq(panel.search:GetText(), "kira", "  the search kept")
eq(ParsePartoutDB.annuaire.expanded.vert, true, "  the open sections kept")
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
check(personRow("Kira Orage").class:IsShown(), "a wide list shows the class column")
click(panel.teams)
panel.body._width = 300                       -- the drawer's width taken from the list
clip._scripts.OnUpdate(clip, D.SLIDE / 2)
check(not personRow("Kira Orage").class:IsShown(), "  the drawer sliding in narrows the rows")
click(panel.teams)
panel.body._width = 500
D._test.finish()
check(personRow("Kira Orage").class:IsShown(), "  and closing widens them again")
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
