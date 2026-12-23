-- The core leads' plugin's frame (#107, docs/CORE-INVITE.md sections 2, 3
-- and 10): Parse Partout loads ParsePartout_CoreLead only when the start gate
-- holds (the switch, Parse Partout, a complete read, the player's own row a
-- leader rank or the raider rank with a team), out of combat (else at the
-- combat's end, the gate read again), and once: a refusal is recorded, never
-- retried. Loaded, it hears every roster notification and switch change. A
-- PLUGIN_API mismatch installs nothing. A release lists the Invitations de raid page and
-- loads the plugin since PR D; without CoreLeadGate.LIVE, only a dev build
-- does (checked with LIVE turned off). The plugin's TOC
-- and packaging: test_toc. Every name is
-- invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local function guidOf(id) return string.format("Player-1-%08X", id) end
local function member(name, id, extra)
    local m = { name = name, rank = 5, level = 60, class = "WARRIOR", note = "", online = true, guid = guidOf(id) }
    for k, v in pairs(extra or {}) do m[k] = v end
    return m
end
local RANK = { gm = 0, officer = 2, lead = 3, raider = 4, member = 5 }
WoW.guild = {
    name = "Parse Partout", myRank = 5,
    ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member" },
    members = {
        member("Aline Dubois", 0xC01),                                     -- the player
        member("Bram Tilleul", 0xC02, { rank = RANK.lead, note = "Lead Orange" }),
        member("Cora Vallon", 0xC03, { rank = RANK.raider, note = "Orange" }),
    },
}
local me = WoW.guild.members[1]
local function as(rank, note)
    me.rank, me.note = RANK[rank], note or ""
    WoW.guild.myRank = me.rank
end

-- The plugin, loaded as the client would: its TOC's files in order, one
-- private table. Anything else goes to the stub's own LoadAddOn.
local PLUGIN = "ParsePartout_CoreLead"
local DIR = "Plugins/CoreLead/"
local function pluginFiles()
    local files = {}
    for line in io.open(DIR .. PLUGIN .. ".toc"):lines() do
        line = line:gsub("%s+$", "")
        if line:match("%.lua$") and not line:match("^#") then files[#files + 1] = line end
    end
    return files
end
local loads, refuse, raise = 0, nil, nil
local stubLoad = C_AddOns.LoadAddOn
C_AddOns.LoadAddOn = function(name)
    if name ~= PLUGIN then return stubLoad(name) end
    loads = loads + 1
    if raise then error(raise) end
    if refuse then return false, refuse end
    local ns = {}
    for _, f in ipairs(pluginFiles()) do assert(loadfile(DIR .. f))(PLUGIN, ns) end
    return true, nil
end

-- A release first: LIVE, so the Invitations de raid page and the plugin for a leader.
as("lead", "Lead Orange")
WoW.addonVersion = "1.5.0"
local PP = loadAddon({ plugins = true })
local Gate, S = PP.CoreLeadGate, PP.Settings
local function names()
    local out = {}
    for i = 2, #WoW.categories do out[#out + 1] = WoW.categories[i].name end
    return table.concat(out, ", ")
end
eq(names(), "Guilde, Alts et discussion, Groupes, Invitations de raid, Raid et donjons, Préparation au combat, Barre d'outils de raid, Artisans et objets, Banques", "a release lists the page (LIVE)")
PP.Roster.Update()
eq(Gate.Mode(), "lead", "  a leader rank is the lead mode")
eq(loads, 1, "  and a release loads the plugin (CoreLeadGate.LIVE)")
WoW.addonVersion = "dev"

-- From here a dev build. A fresh session: the gate idle, no plugin.
local function fresh()
    Gate._test.reset()
    PP.CoreLead = nil
    loads, refuse, raise = 0, nil, nil
    PP.failures.corelead, PP.failures["corelead api"], PP.failures["corelead refresh"] = nil, nil, nil
end

-- A member without a core never loads: a member's rank, a raider without a team.
fresh()
as("member", "Orange")
PP.Roster.Update()
eq(Gate.Mode(), nil, "a member's rank: no mode")
eq(loads, 0, "  nothing loaded")
as("raider", "")
PP.Roster.Update()
eq(Gate.Mode(), nil, "a raider without a team: no mode")
eq(loads, 0, "  nothing loaded")
-- Not Parse Partout: nothing, whatever the rank.
WoW.guild.name = "Autre Guilde"
as("lead", "Lead Orange")
PP.Roster.Update()
eq(Gate.Mode(), nil, "another guild: no mode")
eq(loads, 0, "  nothing loaded")
WoW.guild.name = "Parse Partout"

-- An incomplete read: no mode, nothing loaded, even for a leader.
WoW.guild.members[3].guid = nil   -- another row unfilled; ours is fine
PP.Roster.Update()
eq(Gate.Mode(), nil, "an incomplete read: no mode")
eq(loads, 0, "  nothing loaded")
WoW.guild.members[3].guid = guidOf(0xC03)

-- The switch off: never loads.
fresh()
as("lead", "Lead Orange")
S.SetCoreInvite(false)
eq(rawget(PP.db, "coreInvite"), nil, "the switch off, the default: nothing saved (#291)")
PP.Roster.Update()
eq(loads, 0, "the switch off: a leader's read loads nothing")
-- On again: the gate read at once, the plugin loaded.
S.SetCoreInvite(true)
eq(rawget(PP.db, "coreInvite"), true, "  on again: saved")
eq(loads, 1, "  the switch on: loaded")
eq(Gate.Status(), "loaded", "  its status")

-- A raider with a team loads in raider mode; the plugin keeps it.
fresh()
as("raider", "Orange")
PP.Roster.Update()
local mode, team = Gate.Mode()
eq(mode, "raider", "the raider rank with a team: the raider mode")
eq(team, "orange", "  its person's team")
eq(loads, 1, "  loaded")
check(type(PP.CoreLead) == "table" and type(PP.CoreLead.Refresh) == "function", "  PP.CoreLead installed")
mode, team = PP.CoreLead.Mode()
eq(mode, "raider", "  the plugin read the gate on its load")
eq(team, "orange", "  and the team")

-- Loaded, it hears every notification and switch change, in either direction.
local refreshes = 0
local refresh = PP.CoreLead.Refresh
PP.CoreLead.Refresh = function() refreshes = refreshes + 1; return refresh() end
PP.Roster.Update()
eq(refreshes, 1, "an unchanged read (\"same\"): Refresh")
eq(loads, 1, "  never loaded twice")
as("member")
PP.Roster.Update()
eq(refreshes, 2, "a demotion: Refresh")
eq(PP.CoreLead.Mode(), nil, "  the plugin inert")
as("lead", "Lead Orange")
PP.Roster.Update()
eq(refreshes, 3, "a promotion: Refresh")
eq(PP.CoreLead.Mode(), "lead", "  the lead mode")
-- An incomplete read changes nothing for the plugin (section 3).
WoW.guild.members[3].guid = nil   -- another row unfilled; ours is fine
PP.Roster.Update()
eq(refreshes, 4, "an incomplete read: Refresh")
eq(PP.CoreLead.Mode(), "lead", "  the mode kept")
WoW.guild.members[3].guid = guidOf(0xC03)
PP.Roster.Update()
S.SetCoreInvite(false)
eq(refreshes, 6, "the switch off: Refresh")
eq(PP.CoreLead.Mode(), nil, "  the plugin inert")
S.SetCoreInvite(true)
eq(refreshes, 7, "the switch on: Refresh")
eq(PP.CoreLead.Mode(), "lead", "  the lead mode back")
-- Another guild: inert.
WoW.guild.name = "Autre Guilde"
PP.Roster.Update()
eq(PP.CoreLead.Mode(), nil, "another guild: the plugin inert")
WoW.guild.name = "Parse Partout"
PP.Roster.Update()
-- A Refresh that raises is recorded, never propagated.
PP.CoreLead.Refresh = function() error("boum") end
PP.Roster.Update()
check(PP.failures["corelead refresh"] and tostring(PP.failures["corelead refresh"]):find("boum", 1, true),
    "a Refresh that raises: recorded in /pp erreurs")

-- A leader in combat: it waits for the combat's end.
fresh()
as("lead", "Lead Orange")
WoW.combat = true
PP.Roster.Update()
eq(loads, 0, "in combat: nothing loaded")
eq(Gate.Status(), "waiting", "  it waits")
PP.Roster.Update()
eq(Gate.Status(), "waiting", "  another read in combat: still waiting")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
eq(loads, 1, "the combat over: loaded, out of combat")
WoW.fire("PLAYER_REGEN_ENABLED")
eq(loads, 1, "  another combat's end loads nothing more")

-- The combat's end reads the whole gate again: the switch turned off in the
-- meantime (here without a notification), nothing loads.
fresh()
WoW.combat = true
PP.Roster.Update()
eq(Gate.Status(), "waiting", "in combat again: waiting")
PP.db.coreInvite = false
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
eq(loads, 0, "  the switch off by the combat's end: nothing loads")
eq(Gate.Status(), "idle", "  no longer waiting")
PP.db.coreInvite = true
-- ...and the rank lost while waiting, read at the combat's end.
WoW.combat = true
PP.Roster.Update()
eq(Gate.Status(), "waiting", "waiting once more")
WoW.addonVersion = "1.5.0"   -- a release before LIVE, unnoticed until the gate is read
Gate.LIVE = false
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
eq(loads, 0, "  a gate that no longer holds at the combat's end: nothing loads")
WoW.addonVersion = "dev"
Gate.LIVE = true

-- A roster event's read queued as the combat ends (Codex, #119): the gate
-- waits for it, and a demotion it brings means nothing loads.
fresh()
as("lead", "Lead Orange")
WoW.combat = true
PP.Roster.Update()
eq(Gate.Status(), "waiting", "a lead in combat: waiting")
as("member")
PP.Roster.Changed()                     -- the demotion's event, its read a second away
check(PP.Roster.Pending(), "  a read queued")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
eq(loads, 0, "  the combat over with a read queued: nothing loads yet")
WoW.advance(PP.Roster.COALESCE)
check(not PP.Roster.Pending(), "  the read lands")
eq(loads, 0, "  and its demotion: never loaded")
eq(Gate.Status(), "idle", "  idle")
-- The same with no change: the queued read's notification loads it.
as("lead", "Lead Orange")
PP.Roster.Update()
fresh()
PP.Roster.Changed()
S.SetCoreInvite(false)
S.SetCoreInvite(true)
eq(loads, 0, "the switch on with a read queued: it waits for the read")
WoW.advance(PP.Roster.COALESCE)
eq(loads, 1, "  the read lands, the gate holds: loaded")

-- A refused load: recorded once with the client's reason, never tried again.
fresh()
refuse = "DISABLED"
PP.Roster.Update()
eq(loads, 1, "a refused load is tried")
eq(Gate.Status(), "refused", "  refused")
eq(PP.failures.corelead, "DISABLED", "  the client's reason in /pp erreurs")
eq(#newChat(), 0, "  never a chat line")
refuse = nil
PP.Roster.Update()
S.SetCoreInvite(false)
S.SetCoreInvite(true)
eq(loads, 1, "  not tried again this session")
-- A load that raises: the same.
fresh()
raise = "kaput"
PP.Roster.Update()
eq(Gate.Status(), "refused", "a load that raises: refused")
check(PP.failures.corelead and PP.failures.corelead:find("kaput", 1, true), "  the error in /pp erreurs")
raise = nil
PP.Roster.Update()
eq(loads, 1, "  not tried again")

-- A PLUGIN_API mismatch: every plugin file runs, and nothing is installed.
fresh()
PP.PLUGIN_API = PP.PLUGIN_API + 1
PP.Roster.Update()
eq(loads, 1, "a mismatched plugin is loaded")
eq(PP.CoreLead, nil, "  but installs nothing: no PP.CoreLead")
eq(PP.API.Reason(PP.failures["corelead api"]),
    "le module des meneurs (ParsePartout_CoreLead) ne correspond pas à cette version de Parse Partout : mettez-les à jour ensemble",
    "  one /pp erreurs reason, in French")
PP.Roster.Update()
eq(loads, 1, "  and Parse Partout has nothing to call on it")
PP.PLUGIN_API = PP.PLUGIN_API - 1
-- Each file but the first starts with the guard (a return ends only its own file).
local files = pluginFiles()
eq(files[1], "Contract.lua", "the contract is the plugin's first file")
for i = 2, #files do
    local first
    for line in io.open(DIR .. files[i]):lines() do
        if not line:match("^%s*%-%-") and not line:match("^%s*$") and not line:match("^local _, ns = %.%.%.$") then
            first = line
            break
        end
    end
    eq(first, "if not ns.ok then return end", "  " .. files[i] .. " starts with the guard")
end

-- /pp erreurs says where the plugin stands: loaded and how, or why not, the
-- first reason found, in French.
local function state(text, why)
    eq(Gate.StateText(), text, why)
end
-- What /pp erreurs prints now (newChat: only the new lines), found as plain text.
local function erreurs(text)
    newChat()
    SlashCmdList.PARSEPARTOUT("erreurs")
    for _, line in ipairs(newChat()) do
        if line:find(text, 1, true) then return true end
    end
    return false
end
local function said(text, why) check(erreurs("Invitations de raid : " .. text), why) end
fresh()
S.SetCoreInvite(false)
state("non chargé : désactivé dans les options", "the switch off")
WoW.guild.name = "Autre Guilde"
as("lead", "Lead Orange")
PP.Roster.Update()
S.SetCoreInvite(true)
state("non chargé : hors de Parse Partout", "another guild")
WoW.guild.name = "Parse Partout"
fresh()
as("member")
WoW.guild.members[3].guid = nil
PP.Roster.Update()
state("non chargé : la liste de la guilde n'est pas encore complète", "an incomplete read")
WoW.guild.members[3].guid = guidOf(0xC03)
PP.Roster.Update()
state("non chargé : le rang Member n'est ni de la direction, ni celui des raiders", "a member's rank, named as the client gives it")
said("non chargé : le rang Member", "  /pp erreurs says it")
as("raider", "")
PP.Roster.Update()
state("non chargé : raider sans équipe (sa note n'en nomme pas)", "a raider without a team")
WoW.playerName = "Zoé"
PP.Roster.Update()
state("non chargé : ce personnage n'est pas dans la liste de la guilde", "a character not in the roster")
WoW.playerName = "Aline"
as("raider", "Orange")
WoW.combat = true
PP.Roster.Update()
state("chargement après le combat", "in combat")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
state("chargé, mode raider (Orange)", "loaded as a raider, the team named")
said("chargé, mode raider (Orange)", "  /pp erreurs says it")
as("lead", "Lead Orange")
PP.Roster.Update()
state("chargé, mode meneur", "a lead")
as("member")
PP.Roster.Update()
state("chargé, inactif pour ce personnage", "demoted once loaded: inactive")
fresh()
as("lead", "Lead Orange")
refuse = "DISABLED"
PP.Roster.Update()
state("non chargé, refusé par le jeu (DISABLED)", "refused, the client's reason")
fresh()
PP.PLUGIN_API = PP.PLUGIN_API + 1
PP.Roster.Update()
state("chargé, mais d'une autre version que Parse Partout : rien n'est installé", "a mismatched plugin")
PP.PLUGIN_API = PP.PLUGIN_API - 1
fresh()
state("pas encore chargé", "the gate holds, no read heard yet")
WoW.addonVersion = "1.5.0"
Gate.LIVE = false
state(nil, "a release before LIVE: no line")
check(not erreurs("Invitations de raid"), "  /pp erreurs says nothing of it")
Gate.LIVE = true
state("pas encore chargé", "  a release with LIVE: the line")
WoW.addonVersion = "dev"

-- /pp meneur: the state; in a dev build, a test mode that makes the logged-in
-- character a lead or a team's raider whatever its rank, for the session.
local function pp(msg)
    newChat()
    SlashCmdList.PARSEPARTOUT(msg)
    return table.concat(newChat(), "\n")
end
local function has(out, text) return out:find(text, 1, true) ~= nil end
fresh()
as("member")
PP.Roster.Update()
check(has(pp("meneur"), "Invitations de raid : non chargé : le rang Member"), "/pp meneur: the state")
local out = pp("meneur essai meneur")
check(has(out, "Mode d'essai : ce personnage compte comme meneur jusqu'au prochain /reload"), "the test mode as a lead: said")
check(has(out, "Invitations de raid : chargé, mode meneur (essai)"), "  loaded, marked as a test")
eq(loads, 1, "  the plugin loaded for a Member")
eq(Gate.Mode(), "lead", "  the gate's mode")
eq(PP.CoreLead.Mode(), "lead", "  the plugin's")
eq(rawget(PP.db, "coreInviteTrial"), nil, "  nothing saved")
out = pp("meneur essai raider Orange")
check(has(out, "compte comme raider Orange"), "as an Orange raider: said")
local tm, tt = PP.CoreLead.Mode()
check(tm == "raider" and tt == "orange", "  the plugin's mode and team")
pp("meneur essai raider mauve")
eq(select(2, Gate.Mode()), "mauve", "  another team: Mauve")
out = pp("meneur essai raider vert")
check(has(out, "compte comme raider Vert"), "  Parse Vert (#146): said by its name")
eq(select(2, Gate.Mode()), "vert", "  its mode")
pp("meneur essai raider Orange")
check(has(pp("meneur essai raider rouge"), "/pp meneur essai meneur, essai raider <équipe>, essai non"),
    "Rouge, merged into Vert (#159): no longer a team, the usage")
check(has(pp("meneur essai raider violet"), "/pp meneur essai meneur, essai raider <équipe>, essai non"),
    "an unknown team: the usage")
eq(select(2, Gate.Mode()), "orange", "  the test mode unchanged")
out = pp("lead test off")
check(has(out, "Mode d'essai terminé"), "the English words: test off")
eq(Gate.Mode(), nil, "  the rank counts again")
eq(PP.CoreLead.Mode(), nil, "  the plugin inert")
check(has(out, "chargé, inactif pour ce personnage"), "  and it says so")
pp("lead test lead")
eq(Gate.Mode(), "lead", "test lead: a lead")
-- The test mode needs Parse Partout and a complete read like the rest.
WoW.guild.name = "Autre Guilde"
PP.Roster.Update()
eq(Gate.Mode(), nil, "another guild: no mode, test or not")
WoW.guild.name = "Parse Partout"
PP.Roster.Update()
-- A release ignores it, even with LIVE on: the rank counts, the command is refused.
WoW.addonVersion = "1.5.0"
Gate.LIVE = true
eq(Gate.Mode(), nil, "a release: the test mode ignored")
check(has(pp("meneur essai meneur"), "/pp meneur essai meneur"), "  its command gives the usage")
eq(Gate.Mode(), nil, "  and sets nothing")
check(has(pp("meneur"), "Invitations de raid : chargé"), "  /pp meneur still says where it stands")
Gate.LIVE = false
check(not has(pp("meneur"), "Invitations de raid"), "a release before LIVE: /pp meneur isn't a command")
Gate.LIVE = true
WoW.addonVersion = "dev"
pp("meneur essai non")

-- The settings: the delay one of 0/3/5/10, the default unsaved.
eq(PP.db.coreInviteDelay, 5, "the delay: 5 s by default")
eq(S.SetCoreInviteDelay(7), false, "  7 isn't a choice")
eq(PP.db.coreInviteDelay, 5, "  and changes nothing")
eq(S.SetCoreInviteDelay(10), true, "  10 is")
eq(rawget(PP.db, "coreInviteDelay"), 10, "  saved")
S.SetCoreInviteDelay(5)
eq(rawget(PP.db, "coreInviteDelay"), nil, "  the default: nothing saved")
for _, k in ipairs({ "Whisper", "Guild", "Swap" }) do
    local key = "coreInvite" .. k
    eq(PP.db[key], true, key .. ": on by default")
    S["SetCoreInvite" .. k](false)
    eq(rawget(PP.db, key), false, "  off is saved")
    S["SetCoreInvite" .. k](true)
    eq(rawget(PP.db, key), nil, "  on again: nothing saved")
end

-- The page: a lead sees the lead settings, greyed while off; anyone else the note.
fresh()
as("lead", "Lead Orange")
PP.Roster.Update()
local O = PP.Options._test
local meneurs
for _, p in ipairs(O.pages) do if p.key == "OPTIONS_CORELEAD" then meneurs = p end end
meneurs.frame:Show()
-- The delay: a dropdown of four choices (the UX pass), its radio the saved one.
local dd = O.coreInviteDelay
local function menu()
    local out = {}
    dd._menu(dd, { CreateRadio = function(_, text, isSelected, pick)
        out[#out + 1] = { text = text, selected = isSelected(), pick = pick }
    end })
    return out
end
local items = menu()
eq(#items, 4, "the delay: four choices")
eq(items[1].text .. "|" .. items[4].text, "Aucun|10 secondes", "  from none to 10 seconds")
check(items[3].selected and not items[1].selected, "  5 s selected")
check(dd:IsVisible() and O.coreInviteWhisper:IsVisible() and O.coreInviteSwap:IsVisible(), "a lead sees the lead settings")
check(not O.coreInviteMember:IsVisible(), "  not the members' note")
check(dd:IsEnabled() and O.coreInviteGuild:IsEnabled(), "  enabled while on")
O.coreInvite:SetChecked(false)
O.coreInvite:GetScript("OnClick")(O.coreInvite)
eq(PP.db.coreInvite, false, "the page's switch turns it off")
check(not dd:IsEnabled() and not O.coreInviteGuild:IsEnabled(), "  the lead settings greyed out")
S.SetCoreInvite(true)
items[4].pick()
eq(rawget(PP.db, "coreInviteDelay"), 10, "a choice sets the delay")
items = menu()
check(items[4].selected and not items[3].selected, "  and the menu follows")
S.SetCoreInviteDelay(5)
as("raider", "Orange")
PP.Roster.Update()
PP.Options.Refresh()
check(not dd:IsVisible() and not O.coreInviteWhisper:IsVisible() and not O.coreInviteSwap:IsVisible(), "a raider: no lead settings")
check(O.coreInvite:IsVisible() and O.coreInviteMember:IsVisible(), "  the switch and the note")
meneurs.frame:Hide()

done("test_corelead")
