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
local PP = loadAddon()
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
eq(y(tab), -354, "  under 4 pooled tabs 55 high: -354, as measured (M5)")
eq(select(2, tab:GetPoint(1)), social, "  hung from the window")
for count = 0, 6 do
    sx.setCount(count)
    sx.feature()
    WoW.advance(0)
    eq(y(tab), Tab.SlotY(count, count > 0 and 55 or tab:GetHeight()), "a rebuild with " .. count .. " pooled tabs: our slot")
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
eq(page().title:GetText(), "Invitations de core", "  its title")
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
-- The list
--------------------------------------------------------------------------------

SlashCmdList.PARSEPARTOUT("meneur")
WoW.advance(0)
eq(page().team:GetText():find("Parse Orange", 1, true) ~= nil, true, "the lead's core from the note: Parse Orange")
eq(shownNames(), "Bram Tilleul, Cora Vallon, Dino Pré, Iris Seconde", "its people but the player, the alt's name shown")
check(rowOf("Bram Tilleul").box:IsShown() and rowOf("Bram Tilleul").box:GetChecked(), "an online main: ticked")
eq(rowOf("Bram Tilleul").state:GetText(), "En ligne", "  online")
local iris = rowOf("Iris Seconde")
check(iris.box:IsShown() and not iris.box:GetChecked(), "on an alt: a box, unticked")
eq(iris.state:GetText(), "Sur un alt", "  said")
check(not rowOf("Dino Pré").box:IsShown(), "offline: no box")
eq(rowOf("Dino Pré").state:GetText(), "Hors ligne", "  said")
check(page().status:GetText():find("2 coché", 1, true) ~= nil, "the status line: two ticked")
check(page().summary:GetText():find("un chuchotement à chacun, une ligne en guilde, un mot à ceux sur un alt", 1, true) ~= nil,
    "the summary: what the run will do")
check(page().summary:GetText():find("puis 5 s d'attente", 1, true) ~= nil, "  and the delay")
PP.Settings.SetCoreInviteDelay(0)
check(page().summary:GetText():find("aussitôt", 1, true) ~= nil, "a setting changed: the summary follows")
PP.Settings.SetCoreInviteDelay(5)
-- Unticked, then ticked again.
rowOf("Cora Vallon").box:SetChecked(false)
click(rowOf("Cora Vallon").box)
check(not rowOf("Cora Vallon").box:GetChecked(), "unticked")
check(page().status:GetText():find("1 coché", 1, true) ~= nil, "  one ticked")
rowOf("Cora Vallon").box:SetChecked(true)
click(rowOf("Cora Vallon").box)
-- Ticking past the raid's room: refused with a line.
WoW.group = { raid = true, leader = true, units = {} }
for i = 1, 37 do WoW.group.units[i] = { guid = string.format("Player-1-%08X", 0xF00 + i), name = "Autre " .. i } end
WoW.fire("GROUP_ROSTER_UPDATE")
iris = rowOf("Iris Seconde")
iris.box:SetChecked(true)
click(iris.box)
check(not iris.box:GetChecked(), "a raid of 38, two seats, two ticked: a third refused")
check(page().line:GetText():find("Plus de place : 2 place", 1, true) ~= nil, "  with a line saying so")
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")

--------------------------------------------------------------------------------
-- A run through the client
--------------------------------------------------------------------------------

eq(page().launch:GetText(), "Lancer les invitations", "the button")
click(page().launch)
eq(#sent("GUILD"), 1, "the click: the guild line at once")
eq(sent("GUILD")[1].text, "Invitations pour Parse Orange dans 5 s : quittez vos groupes.", "  its text")
eq(page().launch:GetText(), "Annuler", "  the button becomes Annuler")
WoW.advance(0)
eq(#sent("WHISPER"), 1, "the first whisper from a timer")
WoW.advance(1)
eq(#sent("WHISPER"), 3, "then the rest, paced: two warnings and the alt's notice")
eq(sent("WHISPER")[3].target, "Iris Seconde", "  the notice to the alt")
check(page().status:GetText():find("Invitations dans", 1, true) ~= nil, "the countdown shown")
eq(#WoW.partyInvites, 0, "  nothing invited yet")
WoW.advance(5)
eq(table.concat(WoW.partyInvites, ", "), "Bram Tilleul, Cora Vallon", "the countdown's end: both invited")
eq(rowOf("Bram Tilleul").state:GetText(), "Invité", "  the row says so")
check(PP.db.coreInviteHoldUntil ~= nil, "  the hold saved")
-- Bram joins: the party.
WoW.group = { raid = false, leader = true, units = { { guid = G["Bram Tilleul"], name = "Bram Tilleul" } } }
WoW.fire("GROUP_ROSTER_UPDATE")
eq(rowOf("Bram Tilleul").state:GetText(), "Dans le groupe", "joined: in the group")
eq(Live.Core().Shown().rows[1].state, "joined", "  the run's row joined (GROUP_ROSTER_UPDATE)")
-- Cora declines: the client's line.
WoW.fire("CHAT_MSG_SYSTEM", "Cora Vallon declines your group invitation.")
eq(rowOf("Cora Vallon").state:GetText(), "Refusé ou expiré", "a decline line: the row")
-- Iris logs on to her main and whispers inv.
WoW.fire("CHAT_MSG_WHISPER", "inv", "Iris Caron", "", "", "Iris Caron", "", 0, 0, "", 0, 1, G["Iris Caron"])
eq(WoW.partyInvites[3], "Iris Caron", "inv from the main: invited at once")
-- The row's name is the character a start would invite (the alt shown); the
-- run's line names the one it invited (Codex on #123).
check(rowOf("Iris Seconde").name:GetText():find("Iris Seconde", 1, true) ~= nil, "  the row: the alt shown")
eq(tostring(rowOf("Iris Seconde").level:GetText()), "60", "  at the alt's level")
eq(rowOf("Iris Seconde").state:GetText(), "Iris Caron : Invité", "  its state names the main invited")
-- In the group on another character: the group wins over the run's line.
WoW.group.units[2] = { guid = G["Iris Seconde"], name = "Iris Seconde" }
WoW.fire("GROUP_ROSTER_UPDATE")
eq(rowOf("Iris Seconde").state:GetText(), "Dans le groupe", "the alt in the group: the row says so")
WoW.group.units[2] = nil
WoW.fire("GROUP_ROSTER_UPDATE")
-- A line naming nobody: shown as the client wrote it.
WoW.fire("CHAT_MSG_SYSTEM", "Your party is full.")
eq(page().line:GetText(), "Your party is full.", "a line naming nobody: shown")
WoW.fire("CHAT_MSG_SYSTEM", "Something else entirely.")
eq(page().line:GetText(), "Your party is full.", "  any other line: ignored")
-- Cancel: the run ends, Réinviter on the decline.
click(page().launch)
check(page().status:GetText():find("Annulé", 1, true) ~= nil, "Annuler: ended")
local cora = rowOf("Cora Vallon")
check(cora.action:IsShown() and cora.action:GetText() == "Réinviter", "a declined row: Réinviter")
eq(rowOf("Iris Seconde").state:GetText(), "Iris Caron : Invitation en attente", "ended, the main's invite still out: said, naming the main")
WoW.fire("CHAT_MSG_SYSTEM", "Iris Caron declines your group invitation.")
local iris = rowOf("Iris Seconde")
check(iris.name:GetText():find("Iris Seconde", 1, true) ~= nil and iris.box:IsShown(),
      "ended, the main's invite declined: the box beside the alt a start would invite")
eq(iris.state:GetText(), "Iris Caron : Pas de réponse", "  the line names the main (no answer by the cancel)")
eq(iris.action:GetText(), "Réinviter", "  Réinviter offered")
iris.action:GetScript("OnEnter")(iris.action)
eq(GameTooltip._lines[1], "Réinviter Iris Caron", "  its tooltip names its whole target (Codex on #123)")
iris.action:GetScript("OnLeave")(iris.action)
check(not GameTooltip._shown, "  gone on leaving")
-- The next batch's choice beside the result (Codex on #123): shown, editable.
check(cora.box:IsShown() and cora.box:GetChecked(), "  her box beside it, ticked: an online main")
cora.box:SetChecked(false)
click(cora.box)
check(rowOf("Cora Vallon").box:IsShown() and not rowOf("Cora Vallon").box:GetChecked(), "  unticked by a click")
rowOf("Cora Vallon").box:SetChecked(true)
click(rowOf("Cora Vallon").box)
cora = rowOf("Cora Vallon")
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
Tab.Redraw()
check(page().status:GetText():find("avant le /reload", 1, true) ~= nil, "a new session's core: the hold said")
check(not page().launch:IsEnabled(), "  the button disabled")
WoW.advance(CI.HOLD + 1)
Tab.Redraw()
check(page().launch:IsEnabled(), "  then enabled")
WoW.advance(200)
check(not old.Current(), "the retry's run ended by its time")

-- A cancel during the warnings: Inviter les restants warns them again.
local guilds = #sent("GUILD")
PP.Roster.Changed()
click(page().launch)
eq(#sent("GUILD"), guilds, "a roster read queued: no start")
check(not Live.Core().Current(), "  no run")
WoW.advance(PP.Roster.COALESCE)
click(page().launch)
click(page().launch)
check(page().remaining:IsShown(), "cancelled during the warnings: Inviter les restants")
eq(page().remaining:GetText(), "Inviter les restants", "  its label")
click(page().remaining)
eq(#sent("GUILD"), guilds + 2, "  its click: a new run, warned again")
check(Live.Core().Current() ~= nil, "  live")
-- A loading screen ends it.
WoW.fire("LOADING_SCREEN_ENABLED")
check(page().status:GetText():find("écran de chargement", 1, true) ~= nil, "a loading screen: the run stopped")
-- Combat pauses the warnings; its end resumes them.
local whispers = #sent("WHISPER")
click(page().launch)
WoW.combat = true
WoW.fire("PLAYER_REGEN_DISABLED")
WoW.advance(1)
eq(#sent("WHISPER"), whispers, "combat during the warnings: none sent")
check(page().status:GetText():find("En pause", 1, true) ~= nil, "  paused, said")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.advance(1)
check(#sent("WHISPER") > whispers, "  the combat's end: they go on")
click(page().launch)
-- A full party and a convert not seen: Passer en raid, then the invites.
WoW.advance(CI.HOLD + 1)
WoW.group = { raid = false, leader = true, units = {} }
for i = 1, 4 do WoW.group.units[i] = { guid = string.format("Player-1-%08X", 0xE00 + i), name = "Ami " .. i } end
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.convertRefused = true
PP.Settings.SetCoreInviteDelay(0)
local invites, converts = #WoW.partyInvites, WoW.converts
click(page().launch)
WoW.advance(1)
eq(WoW.converts, converts + 1, "a full party: the convert asked, through the client")
eq(#WoW.partyInvites, invites, "  no invite in a party")
WoW.advance(CI.CONVERT_WAIT)
check(page().convert:IsShown(), "no raid 5 s later: Passer en raid")
eq(page().convert:GetText(), "Passer en raid", "  its label")
WoW.convertRefused = nil
click(page().convert)
eq(WoW.converts, converts + 2, "  its click converts")
check(not page().convert:IsShown(), "  the button gone")
WoW.fire("GROUP_ROSTER_UPDATE")
check(#WoW.partyInvites > invites, "the raid seen: the invites go")
click(page().launch)
PP.Settings.SetCoreInviteDelay(5)
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.advance(CI.HOLD + 1)

--------------------------------------------------------------------------------
-- A lead who can't invite: per-row buttons (6.1)
--------------------------------------------------------------------------------

WoW.group = { raid = false, leader = false, units = { { guid = "Player-1-0000F999", name = "Autre Chef" } } }
WoW.fire("GROUP_ROSTER_UPDATE")
check(not page().launch:IsShown(), "in someone else's party: no start")
check(page().status:GetText():find("pas chef du groupe", 1, true) ~= nil, "  said")
local bram = rowOf("Bram Tilleul")
eq(bram.action:GetText(), "Suggérer", "  a row's button: Suggérer")
local before = #WoW.partyInvites
click(bram.action)
eq(#WoW.partyInvites, before + 1, "  one call per click")
eq(rowOf("Bram Tilleul").state:GetText(), "Suggéré", "  the row says so")
check(not rowOf("Bram Tilleul").action:IsShown(), "  no second button")
WoW.group.raid, WoW.group.assistant = true, true
WoW.fire("GROUP_ROSTER_UPDATE")
check(page().launch:IsShown(), "an assistant in a raid: the start again")
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")

--------------------------------------------------------------------------------
-- The switch, a raider, a lead with no team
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
click(page().launch)
check(Live.Core().Current() ~= nil, "a run")
newChat()
PP.Settings.SetCoreInvite(false)
check(not Live.Core().Current(), "the switch off: the run ended")
check(chatHas("Invitations de core arrêtées"), "  and a line says why")
PP.Settings.SetCoreInvite(true)
WoW.advance(300)

-- A raider of Bleu: their core, a button per row.
me.rank, me.note = RANK.raider, "Bleu"
WoW.guild.myRank = RANK.raider
PP.Roster.Update()
eq(select(1, PP.CoreLead.Mode()), "raider", "a raider with a team: the raider mode")
check(not Live.Active(), "  no run's events: only a lead's")
SlashCmdList.PARSEPARTOUT("meneur")
WoW.advance(0)
eq(shownNames(), "Noé Carde, Paul Ombre", "  their core's people")
check(not page().launch:IsShown(), "  no start")
eq(rowOf("Noé Carde").action:GetText(), "Inviter", "  solo: Inviter")
before = #WoW.partyInvites
click(rowOf("Noé Carde").action)
eq(WoW.partyInvites[before + 1], "Noé Carde", "  its click: one invite")
eq(rowOf("Noé Carde").state:GetText(), "Invité", "  said")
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
PP.db.coreInvite = nil

-- A lead with no team in the note: the picker.
me.rank, me.note = RANK.officer, ""
WoW.guild.myRank = RANK.officer
PP.Roster.Update()
SlashCmdList.PARSEPARTOUT("meneur")
WoW.advance(0)
eq(page().team:GetText(), "Choisissez un core :", "an officer with no team: the picker first")
check(Tab._test.pickers[3]:IsShown(), "  its buttons")
eq(shownNames(), "", "  nobody listed yet")
-- Orange's run cancelled, then Bleu picked: no Inviter les restants for Bleu
-- from Orange's results (Codex on #123).
click(Tab._test.pickers[2])
click(page().launch)
click(page().launch)
check(page().remaining:IsShown(), "Orange cancelled during its warnings: Inviter les restants")
click(Tab._test.pickers[3])
check(not page().remaining:IsShown(), "  Bleu picked: hidden")
local core, starts = Live.Core(), 0
local realStart = core.Start
core.Start = function(...) starts = starts + 1; return realStart(...) end
Tab.Remaining()
eq(starts, 0, "  and its call starts nothing for Bleu")
core.Start = realStart
click(Tab._test.pickers[3])
eq(PP.db.coreInviteTeam[me.guid], "bleu", "Bleu picked: saved for this character, by GUID")
eq(shownNames(), "Noé Carde, Paul Ombre", "  its people")
me.rank, me.note = RANK.lead, "Lead Orange"
WoW.guild.myRank = RANK.lead
PP.Roster.Update()
check(not Tab._test.pickers[3]:IsShown(), "a team in the note: no picker")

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
    ["Frame:SetHideIfUnscrollable"] = "ScrollBarMixin:SetHideIfUnscrollable, a ScrollFrameTemplate's ScrollBar (Blizzard_SharedXML/Shared/Scroll/ScrollBar.lua:209, SecureUIPanelTemplates.lua:23)",
} })

done("test_core_invite_ui")
