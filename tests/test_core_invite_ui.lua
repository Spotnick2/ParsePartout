-- The core invites' tab, page and live wiring (#107, docs/CORE-INVITE.md
-- sections 5, 6, 8 and 13): the tab in the slot under the Social window's
-- pooled tabs after every rebuild, the page over Blizzard's content and every
-- path that closes it, the list (ticks, presence), a run from the click to the
-- invites through the client's calls, the lines and whispers it reads, the
-- raider page's buttons, a lead's team picker, the switch, /pp meneur. The
-- core's own rules: test_core_invite. Every name is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

RAID_CLASS_COLORS = { WARRIOR = { colorStr = "ffc69b6d" } }
CLASS_ICON_TCOORDS = { WARRIOR = { 0, 0.25, 0, 0.25 } }
-- The client's own formats (GlobalStrings, enUS shapes; the stub client's
-- language doesn't matter: the run reads whatever the client defines).
ERR_DECLINE_GROUP_S = "%s declines your group invitation."
ERR_ALREADY_IN_GROUP_S = "%s is already in a group."
ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
ERR_BAD_PLAYER_NAME_S = "Cannot find player '%s'."
ERR_GROUP_FULL = "Your party is full."

local n = 0
local function member(name, rank, note, online)
    n = n + 1
    return { name = name, rank = rank, level = 60, class = "WARRIOR", note = note or "", online = online ~= false,
             guid = string.format("Player-1-%08X", 0xD00 + n) }
end
local RANK = { gm = 0, officer = 2, lead = 3, raider = 4, member = 5 }
WoW.guild = {
    name = "Parse Partout", myRank = RANK.lead,
    ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member" },
    members = {
        member("Aline Dubois", RANK.lead, "Lead Orange"),              -- the player
        member("Bram Tilleul", RANK.raider, "Orange"),
        member("Cora Vallon", RANK.raider, "Orange"),
        member("Dino Pré", RANK.raider, "Orange", false),
        member("Iris Caron", RANK.raider, "Orange", false),
        member("Iris Seconde", RANK.member, "Main: Iris Caron"),
        member("Noé Carde", RANK.raider, "Bleu"),
        member("Paul Ombre", RANK.raider, "Bleu"),
        member("Noé Second", RANK.member, "Main: Noé Carde"),
    },
}
WoW.guild.members[5].level = 58       -- Iris Caron: a level apart from her alt's
local G = {}
for _, m in ipairs(WoW.guild.members) do G[m.name] = m.guid end
local me = WoW.guild.members[1]

-- The plugin, loaded as the client would (test_corelead's loader).
local PLUGIN, DIR = "ParsePartout_CoreLead", "Plugins/CoreLead/"
local loads = 0
local stubLoad = C_AddOns.LoadAddOn
C_AddOns.LoadAddOn = function(name)
    if name ~= PLUGIN then return stubLoad(name) end
    loads = loads + 1
    local ns = {}
    for line in io.open(DIR .. PLUGIN .. ".toc"):lines() do
        line = line:gsub("%s+$", "")
        if line:match("%.lua$") and not line:match("^#") then assert(loadfile(DIR .. line))(PLUGIN, ns) end
    end
    return true, nil
end

local social, sx = newSocialUIFrame()
WoW.addonVersion = "1.5.0"          -- a release: LIVE
local PP = loadAddon({ plugins = true })
PP.Settings.SetQuickJoin(false)         -- its tab would take the first slot (test_social_tab has both)
PP.Roster.Update()
eq(loads, 1, "a lead in a release: the plugin loaded")
eq(PP.CoreLead.Mode(), "lead", "  the lead mode")
local Tab, Live, CI = PP.CoreInviteTab, PP.CoreInviteLive, PP.CoreInvite
check(Live.Active(), "  the run's events live")

local function click(w) w._scripts.OnClick(w, "LeftButton") end
local function y(w) return select(5, w:GetPoint(1)) end
local function sent(chatType)
    local out = {}
    for _, m in ipairs(WoW.sentChat) do if m.chatType == chatType then out[#out + 1] = m end end
    return out
end
local function rowOf(name)
    for _, r in ipairs(Tab._test.rows) do
        if r:IsShown() and r.entry and r.entry.shown.name == name then return r end
    end
end
local function shownNames()
    local out = {}
    for _, r in ipairs(Tab._test.rows) do if r:IsShown() and r.entry then out[#out + 1] = r.entry.shown.name end end
    return table.concat(out, ", ")
end
local function page() return Tab.Page() end

--------------------------------------------------------------------------------
-- The tab's slot
--------------------------------------------------------------------------------

ShowUIPanel(social)
WoW.advance(0)
local tab = Tab.Button()
check(tab:IsShown(), "the window shown: our tab")
check(tostring(tab.Icon:GetTexture()):find("TabRaid", 1, true) ~= nil, "  the gold bag on it")
eq(y(tab), -354, "  under 4 pooled tabs 55 high: -354, as measured (M5)")
eq(select(2, tab:GetPoint(1)), social, "  hung from the window")
for count = 0, 6 do
    sx.setCount(count)
    sx.feature()
    WoW.advance(0)
    eq(y(tab), PP.SocialTab.SlotY(count, count > 0 and 55 or tab:GetHeight()), "a rebuild with " .. count .. " pooled tabs: our slot")
end
sx.setCount(5)
sx.status()
WoW.advance(0)
eq(y(tab), -122 - 5 * 58, "the system status event: placed again")
sx.setCount(4)
HideUIPanel(social)
ShowUIPanel(social)
WoW.advance(0)
eq(y(tab), -354, "shown again: the slot under 4")

--------------------------------------------------------------------------------
-- The page and what closes it
--------------------------------------------------------------------------------

WoW.tabUp(tab, "LeftButton", true)
check(Tab.IsShown(), "our tab's click: the page")
eq(page():GetFrameLevel(), 8, "  one level over Blizzard's content (7)")
eq(page().title:GetText(), "Invitations de raid", "  its title")
check(tab.SelectedTexture:IsShown(), "  our tab checked")
sx.click(2)
check(not Tab.IsShown(), "a pooled tab's click: closed")
check(not tab.SelectedTexture:IsShown(), "  our tab unchecked")
WoW.tabUp(tab, "LeftButton", true)
sx.click(2)
check(not Tab.IsShown(), "the selected tab's click again: closed too")
-- A rebuild with a button new to the pool: hooked too.
sx.setCount(6)
sx.feature()
WoW.advance(0)
WoW.tabUp(tab, "LeftButton", true)
sx.click(6)
check(not Tab.IsShown(), "a pooled button new since the first placement: hooked")
sx.setCount(4)
sx.feature()
WoW.advance(0)
WoW.tabUp(tab, "LeftButton", true)
sx.openTo(4)
check(not Tab.IsShown(), "an open request (the Raid key): closed")
WoW.tabUp(tab, "LeftButton", true)
HideUIPanel(social)
check(not Tab.IsShown(), "the window's hide: closed")
ShowUIPanel(social)
WoW.advance(0)
check(not Tab.IsShown(), "  the window shown again: Blizzard's page, not ours")
HideUIPanel(social)
-- /pp meneur opens the window, then the page a frame later.
SlashCmdList.PARSEPARTOUT("meneur")
check(social:IsShown(), "/pp meneur: the window opened")
WoW.advance(0)
check(Tab.IsShown(), "  then the page")
HideUIPanel(social)
WoW.combat = true
newChat()
SlashCmdList.PARSEPARTOUT("meneur")
check(not social:IsShown(), "/pp meneur in combat: the window stays shut")
check(chatHas("Pas pendant un combat"), "  and says why")
WoW.combat = false

--------------------------------------------------------------------------------
-- The list (the UX pass, section 15: the header, the sections, the rows)
--------------------------------------------------------------------------------

local function foot() return page().foot end
local function footText() return foot().text:GetText() or "" end
local function primary() return foot().primary end
local function has(s, part) return (s or ""):find(part, 1, true) ~= nil end

SlashCmdList.PARSEPARTOUT("meneur")
WoW.advance(0)
eq(page().title:GetText(), "Invitations de raid", "the page's title")
check(has(page().team:GetText(), "Parse Orange") and page().team:IsShown(), "the lead's core from the note: its name")
check(not page().pick:IsShown(), "  no dropdown: the note names it")
eq(page().online:GetText(), "4 membres", "the counts: the core's size (the polish pass)")
eq(page().count:GetText(), "2 sélectionné(s) · 1 rappel", "  the ticked, and the alt's reminder (the final adjustments)")
eq(shownNames(), "Bram Tilleul, Cora Vallon, Iris Seconde, Dino Pré", "the online first, the alt's name shown")
eq(page().hOn.text:GetText(), "En ligne (3)", "  under En ligne (3)")
eq(page().hOff.text:GetText(), "Hors ligne (1)", "  then Hors ligne (1)")
local bram = rowOf("Bram Tilleul")
check(bram.box:IsShown() and bram.box:GetChecked(), "an online main: ticked")
check(not bram.state:IsShown() and not bram.sub:IsShown(), "  no state, one line")
-- The class icon, then the name; offline names after the boxes' column too.
check(bram.icon:IsShown() and not bram.icon._desaturated, "  its class icon, in colour")
eq(select(4, bram.icon:GetPoint(1)), Tab.BOX_W, "  after the box")
local nameX = select(4, bram.name:GetPoint(1))
eq(nameX, Tab.BOX_W + Tab.CLASS_ICON + 6, "  the name after the icon")
eq(bram:GetHeight(), Tab.ROW_H, "  a normal row")
local iris = rowOf("Iris Seconde")
check(iris.box:IsShown() and not iris.box:GetChecked(), "on an alt: a box, unticked")
check(has(iris.sub:GetText(), "Alt de Iris Caron"), "  its main on the second line")
eq(iris:GetHeight(), Tab.ROW_TWO, "  a taller row")
eq(iris.state:GetText(), "|cffc8a85aAvertir seulement|r", "  the notice only, said in a muted gold")
iris:GetScript("OnEnter")(iris)
check(has(table.concat(GameTooltip._lines, "|"),
          "Iris Seconde recevra un chuchotement lui demandant de se connecter sur Iris Caron et de vous chuchoter « inv »."),
      "  its tooltip says what the start does")
iris:GetScript("OnLeave")(iris)
-- A right-click: the game's player menu on the character shown, no box touched.
WoW.menus = {}
iris._scripts.OnClick(iris, "RightButton")
eq(WoW.menus[1] and WoW.menus[1].data.name, "Iris Seconde", "  a right-click: the menu of the alt playing")
check(not iris.box:GetChecked(), "  her box left as it was")
local dino = rowOf("Dino Pré")
WoW.menus = {}
dino._scripts.OnClick(dino, "RightButton")
eq(WoW.menus[1] and WoW.menus[1].data.name, "Dino Pré", "  offline: a right-click opens his menu too")
check(not dino.box:IsShown() and not dino.state:IsShown() and not dino.action:IsShown(), "offline: nothing but the name")
check(has(dino.name:GetText(), "|cff808080"), "  greyed")
eq(dino:GetHeight(), Tab.ROW_OFF, "  a compact row")
check(dino.icon:IsShown() and dino.icon._desaturated and dino.icon:GetAlpha() == 0.5, "  its icon greyed and faded")
eq(select(4, dino.name:GetPoint(1)), nameX, "  its name in line with the online names")
-- The section headers: quieter bars, both folding.
eq(page().hOn.middle:GetAlpha(), Tab.HEAD_ALPHA, "the headers' bar faded")
check(page().hOn.toggle:IsShown(), "  En ligne folds too")
-- The row's tooltip: the level, the alt's main.
iris:GetScript("OnEnter")(iris)
check(has(table.concat(GameTooltip._lines, "|"), "Niveau 60") and has(table.concat(GameTooltip._lines, "|"), "Alt de Iris Caron"),
    "a row's tooltip: the level and the main")
iris:GetScript("OnLeave")(iris)
-- The footer: the settings, the start with its count, Options.
eq(footText(), "Guilde · Chuchotements · Rappel aux alts\nLes invitations commencent après |cffffd1005 secondes|r",
   "the footer: the settings, the delay in gold")
-- The footer as tall as what it holds: the buttons right under the text.
eq(foot():GetHeight(), Tab.PAD + foot().text:GetStringHeight() + Tab.PAD + 24 + Tab.PAD, "  no gap above the buttons")
-- The scroll bar's gutter only when the list scrolls.
local function gutter() local _, _, _, x = page().scroll:GetPoint(2); return x end
page().scroll:SetHeight(400)
Tab.Redraw()
eq(gutter(), -12, "a list that fits: the headers to the footer's margin")
page().scroll:SetHeight(40)
Tab.Redraw()
eq(gutter(), -30, "  one that scrolls: room for the bar")
page().scroll:SetHeight(400)
Tab.Redraw()
eq(primary():GetText(), "Lancer les invitations (2)", "  the start, counted")
check(primary():IsEnabled(), "  enabled")
eq(foot().secondary:GetText(), "Options", "  and Options")
PP.Settings.SetCoreInviteDelay(0)
check(has(footText(), "Invitations sans délai"), "a setting changed: the footer follows")
PP.Settings.SetCoreInviteDelay(5)
PP.Settings.SetCoreInviteSwap(false)
check(not rowOf("Iris Seconde").state:IsShown(), "no notice to alts: the alt's row promises none")
eq(page().count:GetText(), "2 sélectionné(s)", "  and the header counts no reminder")
PP.Settings.SetCoreInviteSwap(true)
-- A box, then a row's click.
local cora = rowOf("Cora Vallon")
cora.box:SetChecked(false)
click(cora.box)
check(not rowOf("Cora Vallon").box:GetChecked(), "unticked by its box")
eq(page().count:GetText(), "1 sélectionné(s) · 1 rappel", "  counted at once")
eq(primary():GetText(), "Lancer les invitations (1)", "  and on the button")
click(rowOf("Cora Vallon"))
check(rowOf("Cora Vallon").box:GetChecked(), "a click on the row ticks it again")
click(rowOf("Iris Seconde"))
check(rowOf("Iris Seconde").box:GetChecked(), "the alt ticked")
check(has(rowOf("Iris Seconde").state:GetText(), "Inviter cet alt"), "  invited as the alt, said")
click(rowOf("Iris Seconde"))
click(rowOf("Dino Pré"))
eq(page().count:GetText(), "2 sélectionné(s) · 1 rappel", "an offline row's click: nothing")
-- Tout sélectionner: every online one, the alt too, then none.
check(page().all:IsShown() and not page().all:GetChecked(), "Tout sélectionner, unchecked: the alt isn't")
check(page().allPartial:IsShown(), "  some ticked: its dash (the third state)")
eq(page().allText:GetText(), "Tout sélectionner", "  its label")
page().all:SetChecked(true)
click(page().all)
eq(page().count:GetText(), "3 sélectionné(s)", "  checked: all three, the alt included, no reminder left")
check(page().all:GetChecked(), "  and it stays checked")
check(not page().allPartial:IsShown(), "  no dash")
page().all:SetChecked(false)
click(page().all)
eq(page().count:GetText(), "Aucun sélectionné · 1 rappel", "  unchecked: none, said so, the alt's reminder left")
check(not page().all:GetChecked() and not page().allPartial:IsShown(), "  an empty box, no dash")
eq(primary():GetText(), "Envoyer les rappels (1)", "  the reminder alone: a start, said (Codex on #125)")
check(primary():IsEnabled(), "  enabled")
PP.Settings.SetCoreInviteSwap(false)
eq(page().count:GetText(), "Aucun sélectionné", "  no reminders: nothing")
check(not primary():IsEnabled(), "  nothing to start")
PP.Settings.SetCoreInviteSwap(true)
Tab._test.view.ticked, Tab._test.view.touched = {}, true   -- the defaults, as after a box changed
Tab.Redraw()
-- Hors ligne folded, saved, open again.
click(page().hOff)
eq(shownNames(), "Bram Tilleul, Cora Vallon, Iris Seconde", "Hors ligne folded: its rows gone")
eq(page().hOff.text:GetText(), "Hors ligne (1)", "  its count kept")
eq(rawget(PP.db, "coreInviteOffline"), false, "  saved")
click(page().hOff)
eq(shownNames(), "Bram Tilleul, Cora Vallon, Iris Seconde, Dino Pré", "open again")
eq(rawget(PP.db, "coreInviteOffline"), nil, "  the default: nothing saved")
eq(page().hOn.toggle:GetTexture(), PP.Annuaire.ART.minus, "En ligne open: its minus")
click(page().hOn)
eq(shownNames(), "Dino Pré", "En ligne folded: its rows gone, Hors ligne kept")
eq(page().hOn.toggle:GetTexture(), PP.Annuaire.ART.plus, "  its plus")
eq(rawget(PP.db, "coreInviteOnline"), false, "  saved")
check(page().all:IsShown(), "  Tout sélectionner still there")
click(page().hOn)
eq(shownNames(), "Bram Tilleul, Cora Vallon, Iris Seconde, Dino Pré", "  open again")
eq(rawget(PP.db, "coreInviteOnline"), nil, "  nothing saved")
-- A lead's Inviter on hover (the polish pass): one invite, no warning, the
-- boxes left alone.
bram = rowOf("Bram Tilleul")
check(not bram.action:IsShown(), "a lead's row: no button until hovered")
bram._mouseOver = true
bram:GetScript("OnEnter")(bram)
check(bram.action:IsShown() and bram.action:GetText() == "Inviter", "  hovered: Inviter")
Tab.Redraw()
bram = rowOf("Bram Tilleul")
check(bram.action:IsShown() and bram.action:GetText() == "Inviter", "  a redraw under the pointer keeps it")
iris = rowOf("Iris Seconde")
iris._mouseOver = true
iris:GetScript("OnEnter")(iris)
check(iris.action:IsShown() and not iris.state:IsShown(), "  on an alt: the button over its state")
iris._mouseOver = false
iris:GetScript("OnLeave")(iris)
check(not iris.action:IsShown() and iris.state:IsShown(), "  left: its state back")
bram.action._mouseOver = true
bram._mouseOver = true
bram:GetScript("OnLeave")(bram)
check(bram.action:IsShown(), "  the pointer onto the button: it stays")
bram.action:GetScript("OnEnter")(bram.action)
eq(GameTooltip._lines[1], "Inviter Bram Tilleul tout de suite, sans annonce ni chuchotement.", "  its tooltip says how")
local hoverInvites, hoverGuild, hoverWhisper = #WoW.partyInvites, #sent("GUILD"), #sent("WHISPER")
click(bram.action)
eq(WoW.partyInvites[hoverInvites + 1], "Bram Tilleul", "  its click: the invite")
eq(#sent("GUILD") + #sent("WHISPER"), hoverGuild + hoverWhisper, "  no guild line, no whisper")
bram = rowOf("Bram Tilleul")
eq(bram.state:GetText(), "|cffffd100Invité|r", "  the row says so")
check(not bram.box:IsShown(), "  no box: not in the next start")
eq(page().count:GetText(), "1 sélectionné(s) · 1 rappel", "  the others' boxes as they were")
bram._mouseOver, bram.action._mouseOver = false, false
bram.action:GetScript("OnLeave")(bram.action)
check(not bram.action:IsShown(), "  no button on a row already invited")
Tab._test.view.sent = {}
WoW.partyInvites = {}       -- the run below counts its own
Tab.Redraw()
-- Ticking past the raid's room: refused with a line; Tout sélectionner too.
WoW.group = { raid = true, leader = true, units = {} }
for i = 1, 37 do WoW.group.units[i] = { guid = string.format("Player-1-%08X", 0xF00 + i), name = "Autre " .. i } end
WoW.fire("GROUP_ROSTER_UPDATE")
iris = rowOf("Iris Seconde")
iris.box:SetChecked(true)
click(iris.box)
check(not rowOf("Iris Seconde").box:GetChecked(), "a raid of 38, two seats, two ticked: a third refused")
check(has(footText(), "Plus de place : 2 place"), "  with a line saying so")
page().all:SetChecked(true)
click(page().all)
check(has(footText(), "Pas assez de place pour tout sélectionner : 2"), "Tout sélectionner past the room: refused, said")
eq(page().count:GetText(), "2 sélectionné(s) · 1 rappel", "  nothing changed")
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")
Tab._test.view.message = nil

--------------------------------------------------------------------------------
-- A run through the client
--------------------------------------------------------------------------------

click(primary())
eq(#sent("GUILD"), 1, "the click: the guild line at once")
eq(sent("GUILD")[1].text, "Invitations pour Parse Orange dans 5 s : quittez vos groupes.", "  its text")
eq(primary():GetText(), "Annuler", "  the button becomes Annuler")
check(foot().secondary:IsShown() and foot().secondary:GetText() == "Options", "  Options beside it")
eq(footText(), "Avertissement des joueurs… 0/3", "  the warnings counted: two whispers and the alt's notice")
check(not rowOf("Bram Tilleul").box:IsShown(), "  no boxes during a run")
check(not page().all:IsShown() and not page().allText:IsShown(), "  nor Tout sélectionner")
eq(page().count:GetText(), "", "  nor a count")
rowOf("Cora Vallon")._mouseOver = true
rowOf("Cora Vallon"):GetScript("OnEnter")(rowOf("Cora Vallon"))
check(not rowOf("Cora Vallon").action:IsShown(), "  nor a hover's Inviter")
rowOf("Cora Vallon")._mouseOver = false
eq(rowOf("Bram Tilleul").state:GetText(), "|cff9d9d9dÀ inviter|r", "  a row in the run: to invite")
WoW.advance(0)
eq(#sent("WHISPER"), 1, "the first whisper from a timer")
eq(footText(), "Avertissement des joueurs… 1/3", "  counted")
WoW.advance(1)
eq(#sent("WHISPER"), 3, "then the rest, paced: two warnings and the alt's notice")
eq(sent("WHISPER")[3].target, "Iris Seconde", "  the notice to the alt")
eq(footText(), "Invitations dans 5 s.", "the countdown")
eq(foot().text:GetFontObject(), "GameFontNormalLarge", "  in large gold")
eq(#WoW.partyInvites, 0, "  nothing invited yet")
WoW.advance(5)
eq(table.concat(WoW.partyInvites, ", "), "Bram Tilleul, Cora Vallon", "the countdown's end: both invited")
eq(rowOf("Bram Tilleul").state:GetText(), "|cffffd100Invité|r", "  the row says so, in gold")
eq(footText(), "Invitations envoyées : 2/2", "  the footer counts them")
-- Someone of the run logging off: their row stays put while it goes (section 5).
WoW.guild.members[3].online = false
PP.Roster.Update()
eq(shownNames(), "Bram Tilleul, Cora Vallon, Iris Seconde, Dino Pré", "a run's person offline: still under En ligne")
WoW.guild.members[3].online = true
PP.Roster.Update()
check(PP.db.coreInviteHoldUntil ~= nil, "  the hold saved")
-- Bram joins: the party.
WoW.group = { raid = false, leader = true, units = { { guid = G["Bram Tilleul"], name = "Bram Tilleul" } } }
WoW.fire("GROUP_ROSTER_UPDATE")
eq(rowOf("Bram Tilleul").state:GetText(), "|cff20ff20Dans le groupe|r", "joined: in the group, in green")
eq(Live.Core().Shown().rows[1].state, "joined", "  the run's row joined (GROUP_ROSTER_UPDATE)")
-- Cora declines: the client's line.
WoW.fire("CHAT_MSG_SYSTEM", "Cora Vallon declines your group invitation.")
cora = rowOf("Cora Vallon")
eq(cora.sub:GetText(), "|cffff9933Refusé ou expiré|r", "a decline: on the row's second line, in orange")
eq(cora:GetHeight(), Tab.ROW_TWO, "  a taller row")
-- Iris logs on to her main and whispers inv.
WoW.fire("CHAT_MSG_WHISPER", "inv", "Iris Caron", "", "", "Iris Caron", "", 0, 0, "", 0, 1, G["Iris Caron"])
eq(WoW.partyInvites[3], "Iris Caron", "inv from the main: invited at once")
-- The row's name is the character a start would invite (the alt shown); the
-- run's line names the one it invited (Codex on #123).
iris = rowOf("Iris Seconde")
check(has(iris.name:GetText(), "Iris Seconde"), "  the row: the alt shown")
eq(iris.state:GetText(), "|cffffd100Iris Caron · Invité|r", "  its state names the main invited")
-- In the group on another character: the group wins over the run's line.
WoW.group.units[2] = { guid = G["Iris Seconde"], name = "Iris Seconde" }
WoW.fire("GROUP_ROSTER_UPDATE")
eq(rowOf("Iris Seconde").state:GetText(), "|cff20ff20Dans le groupe|r", "the alt in the group: the row says so")
WoW.group.units[2] = nil
WoW.fire("GROUP_ROSTER_UPDATE")
-- A line naming nobody: shown as the client wrote it.
WoW.fire("CHAT_MSG_SYSTEM", "Your party is full.")
check(has(footText(), "Your party is full."), "a line naming nobody: shown")
WoW.fire("CHAT_MSG_SYSTEM", "Something else entirely.")
check(not has(footText(), "Something else"), "  any other line: ignored")
-- Cancel: the run ends, its results in the footer, Réinviter on the decline.
click(primary())
check(has(footText(), "Annulé."), "Annuler: ended")
check(has(footText(), "Dans le groupe (1) · Refusé ou expiré (1) · Sans réponse (1)"),
    "  the results, the empty kinds left out")
cora = rowOf("Cora Vallon")
check(cora.action:IsShown() and cora.action:GetText() == "Réinviter", "a declined row: Réinviter")
-- The next batch's choice beside the result (Codex on #123): shown, and the
-- one who declined isn't ticked again (the run's people never invited are).
check(cora.box:IsShown() and not cora.box:GetChecked(), "  her box beside it, unticked after her decline")
eq(primary():GetText(), "Lancer les invitations (0)", "  nobody left to invite")
check(not primary():IsEnabled(), "  so no start")
click(cora)
check(rowOf("Cora Vallon").box:GetChecked(), "  ticked by a click")
check(has(footText(), "Guilde · Chuchotements"), "  a box changed: the settings again")
click(rowOf("Cora Vallon"))
cora = rowOf("Cora Vallon")
eq(rowOf("Iris Seconde").state:GetText(), "|cffffd100Invitation en attente|r", "ended, the main's invite still out: said")
eq(rowOf("Iris Seconde").sub:GetText(), "|cffff9933Iris Caron · Pas de réponse|r", "  the result naming the main")
WoW.fire("CHAT_MSG_SYSTEM", "Iris Caron declines your group invitation.")
iris = rowOf("Iris Seconde")
check(has(iris.name:GetText(), "Iris Seconde") and iris.box:IsShown(),
      "ended, the main's invite declined: the box beside the alt a start would invite")
eq(iris.action:GetText(), "Réinviter", "  Réinviter offered")
iris.action:GetScript("OnEnter")(iris.action)
eq(GameTooltip._lines[1], "Réinviter Iris Caron", "  its tooltip names its whole target (Codex on #123)")
iris.action:GetScript("OnLeave")(iris.action)
check(not GameTooltip._shown, "  gone on leaving")
-- In the group on the alt since: the group wins, no Réinviter for the main.
WoW.group.units[2] = { guid = G["Iris Seconde"], name = "Iris Seconde" }
WoW.fire("GROUP_ROSTER_UPDATE")
iris = rowOf("Iris Seconde")
check(not iris.action:IsShown() and not has(iris.sub:GetText(), "Pas de réponse"), "the alt joined: no result, no Réinviter")
eq(iris.state:GetText(), "|cff20ff20Dans le groupe|r", "  in the group")
WoW.group.units[2] = nil
WoW.fire("GROUP_ROSTER_UPDATE")
-- The run ended, Bram leaves the group and logs off: no "Dans le groupe"
-- left from the run (#127).
local bramUnit = WoW.group.units[1]
WoW.group.units[1] = nil
WoW.fire("GROUP_ROSTER_UPDATE")
eq(Live.Core().Shown().rows[1].state, "joined", "#127: the run's row still says joined")
check(not has(rowOf("Bram Tilleul").state:GetText(), "Dans le groupe"), "#127: left the group: not said in it")
WoW.guild.members[2].online = false
PP.Roster.Update()
local bram = rowOf("Bram Tilleul")
check(not has(bram.state:GetText(), "Dans le groupe") and not has(bram.sub:GetText(), "Dans le groupe"),
      "#127: offline too: not said in it")
WoW.guild.members[2].online = true
PP.Roster.Update()
WoW.group.units[1] = bramUnit
WoW.fire("GROUP_ROSTER_UPDATE")
eq(rowOf("Bram Tilleul").state:GetText(), "|cff20ff20Dans le groupe|r", "#127: back in the group: said again")
-- A roster event's read still queued: Réinviter waits for it (Codex on #123).
PP.Roster.Changed()
click(cora.action)
eq(#WoW.partyInvites, 3, "a roster read queued: Réinviter sends nothing")
WoW.advance(PP.Roster.COALESCE)
click(rowOf("Cora Vallon").action)
eq(WoW.partyInvites[4], "Cora Vallon", "  its click invites again")

-- The hold after a /reload: the start refused, the seconds counted.
check(PP.db.coreInviteHoldUntil > time(), "the hold runs past now")
local old = Live.Core()
Live._test.reset()
Live.SetActive(true)
Tab._test.view.ticked, Tab._test.view.touched = {}, true   -- the defaults, as after a box changed
Tab.Redraw()
check(has(footText(), "avant le /reload"), "a new session's core: the hold said")
check(not primary():IsEnabled(), "  the button disabled")
WoW.advance(CI.HOLD + 1)
Tab.Redraw()
check(primary():IsEnabled(), "  then enabled")
WoW.advance(200)
check(not old.Current(), "the retry's run ended by its time")

-- A cancel during the warnings: the boxes are its people never invited, and
-- the button says Inviter les restants until a box changes.
local guilds = #sent("GUILD")
PP.Roster.Changed()
click(primary())
eq(#sent("GUILD"), guilds, "a roster read queued: no start")
check(not Live.Core().Current(), "  no run")
WoW.advance(PP.Roster.COALESCE)
click(primary())
click(primary())
eq(primary():GetText(), "Inviter les restants (1)", "cancelled during the warnings: Inviter les restants")
check(rowOf("Cora Vallon").box:GetChecked(), "  the one never invited, ticked")
click(rowOf("Iris Seconde"))
eq(primary():GetText(), "Lancer les invitations (2)", "  a box changed: Lancer les invitations")
click(rowOf("Iris Seconde"))
click(primary())
eq(#sent("GUILD"), guilds + 2, "  its click: a new run, warned again")
check(Live.Core().Current() ~= nil, "  live")
-- A loading screen ends it.
WoW.fire("LOADING_SCREEN_ENABLED")
check(has(footText(), "écran de chargement"), "a loading screen: the run stopped")
-- Combat pauses the warnings; its end resumes them.
local whispers = #sent("WHISPER")
Tab._test.view.ticked, Tab._test.view.touched = {}, true   -- the defaults, as after a box changed
Tab._test.view.touched = true
Tab.Redraw()
click(primary())
WoW.combat = true
WoW.fire("PLAYER_REGEN_DISABLED")
WoW.advance(1)
eq(#sent("WHISPER"), whispers, "combat during the warnings: none sent")
check(has(footText(), "En pause"), "  paused, said")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.advance(1)
check(#sent("WHISPER") > whispers, "  the combat's end: they go on")
click(primary())
-- A full party and a convert not seen: Passer en raid, then the invites.
WoW.advance(CI.HOLD + 1)
WoW.group = { raid = false, leader = true, units = {} }
for i = 1, 4 do WoW.group.units[i] = { guid = string.format("Player-1-%08X", 0xE00 + i), name = "Ami " .. i } end
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.convertRefused = true
PP.Settings.SetCoreInviteDelay(0)
Tab._test.view.ticked, Tab._test.view.touched = {}, true   -- the defaults, as after a box changed
Tab.Redraw()
local invites, converts = #WoW.partyInvites, WoW.converts
click(primary())
WoW.advance(1)
eq(WoW.converts, converts + 1, "a full party: the convert asked, through the client")
eq(#WoW.partyInvites, invites, "  no invite in a party")
WoW.advance(CI.CONVERT_WAIT)
eq(primary():GetText(), "Passer en raid", "no raid 5 s later: Passer en raid, the main button")
eq(foot().secondary:GetText(), "Annuler", "  Annuler beside it")
check(has(footText(), "pas passé en raid"), "  said")
WoW.convertRefused = nil
click(primary())
eq(WoW.converts, converts + 2, "  its click converts")
eq(primary():GetText(), "Annuler", "  the button back to Annuler")
WoW.fire("GROUP_ROSTER_UPDATE")
check(#WoW.partyInvites > invites, "the raid seen: the invites go")
click(primary())
PP.Settings.SetCoreInviteDelay(5)
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.advance(CI.HOLD + 1)

-- A main the lead left out stays out of Inviter les restants (Codex on #125).
Tab._test.view.ticked, Tab._test.view.sent, Tab._test.view.touched = {}, {}, true
Tab.Redraw()
click(rowOf("Cora Vallon"))
check(rowOf("Bram Tilleul").box:GetChecked() and not rowOf("Cora Vallon").box:GetChecked(), "Cora left out")
click(primary())
check(Live.Core().Current() ~= nil, "  a run for Bram")
click(primary())
eq(primary():GetText(), "Inviter les restants (1)", "cancelled in its warnings: the rest is Bram")
check(rowOf("Bram Tilleul").box:GetChecked(), "  Bram ticked")
check(not rowOf("Cora Vallon").box:GetChecked(), "  Cora, left out by the lead, still out")
-- The choice is the person's (Codex on #125): Iris, left out on her alt,
-- logs on to her main and stays out.
check(not rowOf("Iris Seconde").box:GetChecked(), "  Iris on her alt: out")
WoW.guild.members[5].online, WoW.guild.members[6].online = true, false
PP.Roster.Update()
check(rowOf("Iris Caron") and not rowOf("Iris Caron").box:GetChecked(), "  on her main now: still out")
eq(primary():GetText(), "Inviter les restants (1)", "  the rest still Bram")
-- Someone new to the core since the run: out too, until a box changes.
local paulRow = WoW.guild.members[8]
paulRow.note = "Orange"
PP.Roster.Update()
check(rowOf("Paul Ombre") and not rowOf("Paul Ombre").box:GetChecked(), "  a newcomer to the core: out")
paulRow.note = "Bleu"
WoW.guild.members[5].online, WoW.guild.members[6].online = false, true
PP.Roster.Update()
-- Nobody ticked, a reminder left: the start sends it alone (6.8).
click(rowOf("Bram Tilleul"))
eq(primary():GetText(), "Envoyer les rappels (1)", "Bram unticked too: the reminder alone")
local remindWhispers, remindInvites = #sent("WHISPER"), #WoW.partyInvites
click(primary())
WoW.advance(0)
eq(#sent("WHISPER"), remindWhispers + 1, "  its click: one whisper")
eq(sent("WHISPER")[#sent("WHISPER")].target, "Iris Seconde", "  to the alt")
eq(#WoW.partyInvites, remindInvites, "  no invite")
click(primary())
WoW.advance(300)
-- A ticked alt never invited is in the rest: the person's key, whichever
-- character the run took (Codex on #125).
Tab._test.view.ticked, Tab._test.view.touched = {}, true
Tab.Redraw()
click(rowOf("Iris Seconde"))
click(primary())
click(primary())
check(rowOf("Iris Seconde").box:GetChecked(), "a ticked alt, cancelled before its invite: in the rest")
WoW.advance(300)
Tab._test.view.ticked, Tab._test.view.touched = {}, false

--------------------------------------------------------------------------------
-- A lead who can't invite: Suggérer per row (section 8)
--------------------------------------------------------------------------------

WoW.group = { raid = false, leader = false, units = { { guid = "Player-1-0000F999", name = "Autre Chef" } } }
WoW.fire("GROUP_ROSTER_UPDATE")
check(not primary():IsShown(), "in someone else's party: no start")
check(not foot().secondary:IsShown(), "  no Options")
eq(page().count:GetText(), "", "  no count")
check(has(footText(), "chaque suggestion va séparément"), "  the footer says where suggestions go")
check(not page().all:IsShown() and not page().allText:IsShown(), "  no Tout sélectionner")
bram = rowOf("Bram Tilleul")
eq(bram.action:GetText(), "Suggérer", "  a row's button: Suggérer")
check(not bram.box:IsShown(), "  no box")
local before = #WoW.partyInvites
click(bram.action)
eq(#WoW.partyInvites, before + 1, "  one call per click")
eq(rowOf("Bram Tilleul").state:GetText(), "|cffffd100Suggéré|r", "  the row says so")
check(not rowOf("Bram Tilleul").action:IsShown(), "  no second button")
WoW.group.raid, WoW.group.assistant = true, true
WoW.fire("GROUP_ROSTER_UPDATE")
check(primary():IsShown() and primary():IsEnabled() and primary():GetText() ~= "Annuler",
      "an assistant in a raid: the start again")
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")

--------------------------------------------------------------------------------
-- The switch, an authority change, a raider, a lead with no team
--------------------------------------------------------------------------------

PP.Settings.SetCoreInvite(false)
check(not tab:IsShown(), "the switch off: no tab")
check(not Tab.IsShown(), "  no page")
check(not Live.Active(), "  nothing live")
PP.Settings.SetCoreInvite(true)
check(tab:IsShown(), "on again: the tab")

-- A run going when the switch goes off: ended, and a chat line says so.
SlashCmdList.PARSEPARTOUT("meneur")
WoW.advance(0)
Tab._test.view.ticked, Tab._test.view.touched = {}, true   -- the defaults, as after a box changed
Tab.Redraw()
click(primary())
check(Live.Core().Current() ~= nil, "a run")
newChat()
PP.Settings.SetCoreInvite(false)
check(not Live.Core().Current(), "the switch off: the run ended")
check(chatHas("Invitations de raid arrêtées"), "  and a line says why")
PP.Settings.SetCoreInvite(true)
WoW.advance(300)

-- A lead's note naming another team during a run: ended too (Codex on #125).
SlashCmdList.PARSEPARTOUT("meneur")
WoW.advance(0)
Tab._test.view.ticked, Tab._test.view.touched = {}, true   -- the defaults, as after a box changed
Tab.Redraw()
click(primary())
check(Live.Core().Current() ~= nil and Live.Core().Current().team == "orange", "Orange's run")
newChat()
me.note = "Lead Bleu"
PP.Roster.Update()
check(not Live.Core().Current(), "the note now Lead Bleu: Orange's run ended")
check(chatHas("Invitations de raid arrêtées"), "  said")
eq(shownNames(), "Noé Carde, Paul Ombre", "  the page on Bleu")
me.note = "Lead Orange"
PP.Roster.Update()
WoW.advance(300)

-- A run going when the player becomes a raider: ended too (an authority change).
SlashCmdList.PARSEPARTOUT("meneur")
WoW.advance(0)
Tab._test.view.ticked, Tab._test.view.touched = {}, true   -- the defaults, as after a box changed
Tab.Redraw()
click(primary())
check(Live.Core().Current() ~= nil, "a lead's run")
newChat()
me.rank, me.note = RANK.raider, "Orange"
WoW.guild.myRank = RANK.raider
PP.Roster.Update()
eq(select(1, PP.CoreLead.Mode()), "raider", "the lead now a raider")
check(not Live.Core().Current(), "  the lead's run ended")
check(chatHas("Invitations de raid arrêtées"), "  said")
WoW.advance(300)

-- A raider of Bleu: their core, a button per row, Tout inviter.
me.rank, me.note = RANK.raider, "Bleu"
PP.Roster.Update()
eq(select(1, PP.CoreLead.Mode()), "raider", "a raider with a team: the raider mode")
check(Live.Active(), "  the run's events live: Tout inviter is a run")
SlashCmdList.PARSEPARTOUT("meneur")
WoW.advance(0)
eq(shownNames(), "Noé Carde, Paul Ombre", "  their core's people")
check(has(page().team:GetText(), "Parse Bleu") and not page().pick:IsShown(), "  their core's name, no dropdown")
eq(page().count:GetText(), "", "  no count on the right: the button has it")
eq(page().online:GetText(), "2 membres", "  the core's size")
check(not page().allText:IsShown(), "  no Tout sélectionner, its label neither (the owner's screenshot)")
check(not rowOf("Noé Carde").box:IsShown(), "  no boxes")
eq(select(4, rowOf("Noé Carde").icon:GetPoint(1)), 8, "  the icon at the row's start: no boxes' column")
eq(rowOf("Noé Carde").action:GetText(), "Inviter", "  solo: Inviter")
eq(footText(), "", "  no sentence in the footer")
check(not foot().text:IsShown(), "  its text hidden")
eq(foot():GetHeight(), Tab.PAD + 24 + Tab.PAD, "  the footer only as tall as the button")
eq(primary():GetText(), "Tout inviter (2)", "  Tout inviter, counted")
primary():GetScript("OnEnter")(primary())
eq(GameTooltip._lines[2], "Invitations immédiates, sans annonce ni chuchotement.", "  its tooltip says how")
primary():GetScript("OnLeave")(primary())
check(not foot().secondary:IsShown(), "  no Options: a lead's settings")
before = #WoW.partyInvites
click(rowOf("Noé Carde").action)
eq(WoW.partyInvites[before + 1], "Noé Carde", "  a row's click: one invite")
eq(rowOf("Noé Carde").state:GetText(), "|cffffd100Invité|r", "  said")
eq(primary():GetText(), "Tout inviter (1)", "  one left for Tout inviter")
-- The gate again at the click (section 13): a page drawn for another team,
-- or the switch off before the page heard of it, sends nothing.
local paul = rowOf("Paul Ombre")
Tab._test.view.drawn.team = "orange"
before = #WoW.partyInvites
click(paul.action)
eq(#WoW.partyInvites, before, "a page drawn for another team: nothing sent")
eq(rowOf("Paul Ombre").entry.shown.name, "Paul Ombre", "  the page redrawn for the right one")
PP.db.coreInvite = false
click(rowOf("Paul Ombre").action)
eq(#WoW.partyInvites, before, "the switch off, unheard: nothing sent")
PP.db.coreInvite = true
-- Tout inviter: no guild line, no whisper, the mains invited at once.
local guildN, whisperN = #sent("GUILD"), #sent("WHISPER")
click(primary())
WoW.advance(0)
WoW.advance(0)
eq(WoW.partyInvites[before + 1], "Paul Ombre", "Tout inviter: the main left invited")
eq(#WoW.partyInvites, before + 1, "  only him: Noé's invite is out")
eq(#sent("GUILD"), guildN, "  no guild line")
eq(#sent("WHISPER"), whisperN, "  no whisper")
eq(rowOf("Paul Ombre").state:GetText(), "|cffffd100Invité|r", "  his row says so")
check(has(footText(), "Invitations envoyées : 1/1"), "  the footer counts it")
eq(primary():GetText(), "Annuler", "  Annuler while it goes")
WoW.fire("CHAT_MSG_SYSTEM", "Your party is full.")
click(primary())
eq(footText(), "|cffff9933Your party is full.|r", "  ended: the client's line alone in the footer")
WoW.advance(300)
-- An alt online, its main offline: Tout inviter leaves it out, and says so.
local noe = WoW.guild.members[7]
noe.online = false
PP.Roster.Update()
Tab.Redraw()
eq(shownNames(), "Noé Second, Paul Ombre", "Noé on an alt")
eq(rowOf("Noé Second").action:GetText(), "Inviter", "  the alt invited by its own button")
eq(primary():GetText(), "Inviter les principaux (1)", "  the button says it")
primary():GetScript("OnEnter")(primary())
check(has(GameTooltip._lines[2], "Personnages principaux seulement"), "  its tooltip: mains only")
primary():GetScript("OnLeave")(primary())
-- Nobody online.
WoW.guild.members[8].online, WoW.guild.members[9].online = false, false
PP.Roster.Update()
Tab.Redraw()
check(page().empty:IsShown() and page().empty:GetText() == "Personne de ce core n'est en ligne.", "nobody online: said")
eq(primary():GetText(), "Tout inviter (0)", "  nothing to invite")
check(not primary():IsEnabled(), "  disabled")
noe.online, WoW.guild.members[8].online, WoW.guild.members[9].online = true, true, true
PP.Roster.Update()

-- A lead with no team in the note: the dropdown.
me.rank, me.note = RANK.officer, ""
WoW.guild.myRank = RANK.officer
PP.Roster.Update()
SlashCmdList.PARSEPARTOUT("meneur")
WoW.advance(0)
check(page().pick:IsShown() and not page().team:IsShown(), "an officer with no team: the dropdown, no name")
eq(page().pick._defaultText, "Choisir un core", "  its text before a pick")
eq(shownNames(), "", "  nobody listed yet")
local choices = {}
page().pick._menu(page().pick, { CreateRadio = function(_, text, isSelected, pick)
    choices[#choices + 1] = { text = text, selected = isSelected(), pick = pick }
end })
eq(#choices, #PP.Directory.TEAMS, "  every team in it")
check(has(choices[3].text, "Parse Bleu") and has(choices[3].text, "|cff"), "  each in its colour")
-- Orange's run cancelled, then Bleu picked: no Inviter les restants for Bleu
-- from Orange's results (Codex on #123).
-- Orange picked while the roster read is incomplete: the plugin's team is
-- learnt only at the next complete read, which then names the run's own team.
local complete = PP.Roster.CompleteRows
PP.Roster.CompleteRows = function() return nil end
choices[2].pick()
PP.Roster.CompleteRows = complete
Tab._test.view.ticked, Tab._test.view.touched = {}, true   -- the defaults, as after a box changed
Tab.Redraw()
click(primary())
check(not page().pick:IsEnabled(), "a run going: the dropdown disabled")
-- A roster read after the pick: the run is the picked team's, it goes on
-- (Codex on #125).
PP.Roster.Update()
check(Live.Core().Current() ~= nil, "a roster read after a pick and a start: the run goes on")

click(primary())
check(page().pick:IsEnabled(), "  enabled again")
check(has(primary():GetText(), "Inviter les restants"), "Orange cancelled during its warnings: Inviter les restants")
-- Orange picked again (the menu calls the selected radio too): the rest kept
-- (Codex on #125).
local rest = primary():GetText()
choices[2].pick()
eq(primary():GetText(), rest, "  Orange picked again: the rest kept")
choices[3].pick()
eq(PP.db.coreInviteTeam[me.guid], "bleu", "Bleu picked: saved for this character, by GUID")
-- A pick saved before Parse Rouge merged into Parse Vert (#159): the picker again.
PP.db.coreInviteTeam[me.guid] = "rouge"
eq(Tab.TeamFor("lead"), nil, "a saved Rouge, no longer a team: no team, the picker (#159)")
PP.db.coreInviteTeam[me.guid] = "bleu"
eq(Tab.TeamFor("lead"), "bleu", "  Bleu saved: Bleu")
eq(shownNames(), "Noé Carde, Paul Ombre", "  its people")
-- The pick is the plugin's team at once: a roster read after it keeps the
-- page's selection (Codex on #125).
click(rowOf("Noé Carde"))
PP.Roster.Update()
check(not rowOf("Noé Carde").box:GetChecked(), "  a box changed, then a roster read: kept")
click(rowOf("Noé Carde"))
check(has(primary():GetText(), "Lancer les invitations"), "  no Inviter les restants from Orange's run")
me.rank, me.note = RANK.lead, "Lead Orange"
WoW.guild.myRank = RANK.lead
PP.Roster.Update()
check(not page().pick:IsShown(), "a team in the note: no dropdown")

--------------------------------------------------------------------------------
-- Addon households (#5, docs/ALTS.md section 3, F11): the logged-in
-- character's own role and team decide, never its household's.
--------------------------------------------------------------------------------
local odile = member("Odile Brune", RANK.officer, "")
local olaf = member("Olaf Haut", RANK.officer, "Lead Orange")
table.insert(WoW.guild.members, odile)
table.insert(WoW.guild.members, olaf)
local realLinks = PP.AltsLive.Links
local function household(...)
    local m = {}
    for _, g in ipairs({ ... }) do m[#m + 1] = g end
    table.sort(m)
    local list = { { main = m[1], members = m } }
    PP.AltsLive.Links = function() return { list = list, isolated = {}, sig = table.concat(m, ",") } end
    PP.Roster.Model()
    PP.Roster.Relink()
end
-- An officer's Bleu raider, logged in on the raider.
me.rank, me.note = RANK.raider, "Bleu"
WoW.guild.myRank = RANK.raider
PP.Roster.Update()
household(odile.guid, me.guid)
local mode, team = PP.CoreLeadGate.Mode()
eq(mode .. "|" .. tostring(team), "raider|bleu", "a household: the officer's Bleu raider keeps raider mode for Bleu")
-- Its officer, logged in, leads nothing it didn't name: the picker.
me.rank, me.note = RANK.lead, ""
WoW.guild.myRank = RANK.lead
odile.rank, odile.note = RANK.raider, "Bleu"
PP.db.coreInviteTeam[me.guid] = nil     -- no team picked earlier
PP.Roster.Update()
household(odile.guid, me.guid)
eq(PP.CoreLeadGate.Mode(), "lead", "a core lead without a team, its raider alt in Bleu: lead mode")
eq(PP.CoreInviteTab.TeamFor("lead"), nil, "  its team not taken from the raider alt: the picker")
-- Two core leads in one household: each logs in to its own team.
me.note = "Lead Mauve"
PP.Roster.Update()
household(olaf.guid, me.guid)
eq(PP.CoreInviteTab.TeamFor("lead"), "mauve", "two leads in one household: this character's own team, not the household's")
-- The boxes are kept per GUID (F16): an untick survives a relink that
-- changes the entry's key.
me.note = "Lead Orange"
PP.Roster.Update()
household(odile.guid, olaf.guid)          -- a household that doesn't touch Orange's raiders
SlashCmdList.PARSEPARTOUT("meneur")
WoW.advance(0)
Tab._test.view.ticked, Tab._test.view.touched = {}, true
Tab.Redraw()
check(rowOf("Cora Vallon") and rowOf("Cora Vallon").box:GetChecked(), "Cora ticked")
click(rowOf("Cora Vallon"))
check(not rowOf("Cora Vallon").box:GetChecked(), "  unticked")
household(G["Bram Tilleul"], G["Cora Vallon"])   -- Bram and Cora found one person: its key is Bram's
Tab.Redraw()
check(rowOf("Bram Tilleul") and rowOf("Cora Vallon") == nil, "a relink: one entry, shown on Bram")
check(not rowOf("Bram Tilleul").box:GetChecked(), "  still unticked: Cora's untick holds for the whole person")
PP.AltsLive.Links = realLinks
table.remove(WoW.guild.members)
table.remove(WoW.guild.members)
me.rank, me.note = RANK.lead, "Lead Orange"
WoW.guild.myRank = RANK.lead
PP.Roster.Update()
PP.Roster.Relink()

--------------------------------------------------------------------------------
-- The line formats (pure)
--------------------------------------------------------------------------------

eq(CI.LinePattern("%s declines your group invitation."), "^(.+) declines your group invitation%.$", "a format's pattern")
eq(CI.LinePattern("%1$s est déjà dans un groupe."), "^(.+) est déjà dans un groupe%.$", "  a positional one")
local fm = { { kind = "declined", fmt = ERR_DECLINE_GROUP_S }, { fmt = ERR_GROUP_FULL } }
local k, who = CI.ParseLine("Cora Vallon declines your group invitation.", fm)
eq(k .. "|" .. who, "declined|Cora Vallon", "a line parsed: its kind and name")
eq(CI.ParseLine("Your party is full.", fm), "Your party is full.", "  one naming nobody: itself")
eq(CI.ParseLine("Your party is full!", fm), nil, "  anything else: nil")

-- Every widget method the page called exists on this client (test_methods' check).
Kit.checkMethods({ allow = {
    ["Button:SetupMenu"] = "DropdownButtonMixin:SetupMenu, a WowStyle1DropdownTemplate's (Blizzard_Menu/DropdownButton.lua:237)",
    ["Button:GenerateMenu"] = "DropdownButtonMixin:GenerateMenu (Blizzard_Menu/DropdownButton.lua:255)",
    ["Button:SetDefaultText"] = "DropdownSelectionTextMixin:SetDefaultText, in WowStyle1DropdownMixin (Blizzard_Menu/MenuTemplates.lua:791, :982)",
    ["Frame:SetHideIfUnscrollable"] = "ScrollBarMixin:SetHideIfUnscrollable, a ScrollFrameTemplate's ScrollBar (Blizzard_SharedXML/Shared/Scroll/ScrollBar.lua:209, SecureUIPanelTemplates.lua:23)",
} })

done("test_core_invite_ui")
