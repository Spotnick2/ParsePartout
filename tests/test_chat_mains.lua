-- ChatMains.lua and ChatMainsLive.lua (#63, step E of #5,
-- docs/MAINS-IN-CHAT.md): which main a sender shows, the formats, the
-- presence lines; then on the stub client, the two filters through
-- Blizzard-shaped registries, the switch, the scope, a dedicated whisper
-- window, secret values and the Options page. Every name is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local P = loadPure("Directory.lua", "ChatMains.lua")
local D, CM = P.Directory, P.ChatMains

--------------------------------------------------------------------------------
-- The core (sections 2 and 3)
--------------------------------------------------------------------------------

local RANKS = { [0] = "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member" }
local n = 0
local function row(name, rankIndex, note, classToken)
    n = n + 1
    return { name = name, guid = string.format("Player-1-%08X", 0xC000 + n), rank = RANKS[rankIndex],
             rankIndex = rankIndex, level = 60, class = "Guerrier", classToken = classToken or "WARRIOR",
             zone = "", note = note or "", online = true }
end
local garance = row("Garance Brisefer", 4, "Parse Orange")
local ombre = row("Ombrelune Vaillefer", 5, "Main: Garance Brisefer", "MAGE")
local guessed = row("Pervenche Lin", 5, "Garance")                 -- a loose note: a guess
local eloise = row("Éloïse Brume", 4, "Parse Bleu", "PRIEST")
local eloAlt = row("Fauve Brume", 5, "Main: Éloïse Brume")
local rootAlt = row("Hugo Sable", 5, "Main: Iris Sable")           -- its main's note names someone missing
local rootMain = row("Iris Sable", 4, "Main: Jules Absent")
local model = D.Build({ garance, ombre, guessed, eloise, eloAlt, rootAlt, rootMain })

eq(CM.MainOf(model, ombre.guid, "Player-1-0000FFFF"), model.charOf[garance.guid], "an alt on an explicit note: its main")
eq(CM.MainOf(model, garance.guid, "Player-1-0000FFFF"), nil, "  a main speaking: nothing")
eq(CM.MainOf(model, ombre.guid, ombre.guid), nil, "  the player's own alt: nothing")
check(model.charOf[guessed.guid].linkGuess, "(Pervenche's link is a guess)")
eq(CM.MainOf(model, guessed.guid, nil), nil, "a guessed link: nothing")
check(model.personOf[rootAlt.guid].unlinked, "(Hugo's root is unlinked)")
eq(CM.MainOf(model, rootAlt.guid, nil), nil, "a root itself unlinked (F3): nothing")
eq(CM.MainOf(model, "Player-1-0000DEAD", nil), nil, "an unknown GUID: nothing")
eq(CM.MainOf(nil, ombre.guid, nil), nil, "no model: nothing")

-- An addon household: its chosen main.
local hm = { ombre.guid, garance.guid }
table.sort(hm)
local hmodel = D.Build({ garance, ombre }, { list = { { main = ombre.guid, members = hm } }, isolated = {} })
eq(CM.MainOf(hmodel, garance.guid, nil), hmodel.charOf[ombre.guid], "an addon household: its chosen main")

-- The formats.
local COLORS = { WARRIOR = { colorStr = "ffc79c6e" }, MAGE = { colorStr = "ff3fc7eb" }, PRIEST = { colorStr = "ffffffff" } }
local a, m = model.charOf[ombre.guid], model.charOf[garance.guid]
eq(CM.Decorate("Ombrelune Vaillefer", a, m, "first", {}), "Ombrelune Vaillefer (Garance)", "first: the main's first name")
eq(CM.Decorate("Ombrelune Vaillefer", a, m, "full", {}), "Ombrelune Vaillefer (Garance Brisefer)", "full: its whole name")
eq(CM.Decorate("Ombrelune Vaillefer", a, m, "short", {}), "Ombrelune (Garance)", "short: both first names")
eq(CM.Decorate("Ombrelune Vaillefer", a, m, "bogus", {}), "Ombrelune Vaillefer (Garance)", "an unknown format: first")
eq(CM.Decorate("|cff3fc7ebOmbrelune Vaillefer|r", a, m, "first", COLORS),
   "|cff3fc7ebOmbrelune Vaillefer|r (|cffc79c6eGarance|r)", "the main in its class colour, closed on its own")
eq(CM.Decorate("60:|cff3fc7ebOmbrelune Vaillefer|r", a, m, "short", COLORS),
   "60:|cff3fc7ebOmbrelune|r (|cffc79c6eGarance|r)", "short inside another filter's prefix and colour (F5)")
eq(CM.Decorate("Ombre V.", a, m, "short", {}), "Ombre V. (Garance)", "short on a name another filter changed: only appended")
local ea, em = model.charOf[eloAlt.guid], model.charOf[eloise.guid]
eq(CM.Decorate("Fauve Brume", ea, em, "first", {}), "Fauve Brume (Éloïse)", "an accented first name kept as written (F5)")

-- The presence lines: patterns from the client's format strings.
local ONLINE = "|Hplayer:%s|h[%s]|h has come online."
local OFFLINE = "%s has gone offline."
local FR_SHAPED = "|Hplayer:%1$s|h[%2$s]|h vient de se connecter."     -- a positional form, for the pattern only
local pats = { CM.PresencePattern(ONLINE), CM.PresencePattern(OFFLINE) }
local function suffixFor(name) return name == "Ombrelune Vaillefer" and " (Garance)" or nil end
eq(CM.Presence("|Hplayer:Ombrelune Vaillefer|h[Ombrelune Vaillefer]|h has come online.", pats, suffixFor),
   "|Hplayer:Ombrelune Vaillefer|h[Ombrelune Vaillefer]|h (Garance) has come online.", "online: after the link's closing |h")
eq(CM.Presence("Ombrelune Vaillefer has gone offline.", pats, suffixFor),
   "Ombrelune Vaillefer (Garance) has gone offline.", "offline: right after the name")
eq(CM.Presence("Garance Brisefer has gone offline.", pats, suffixFor), nil, "a name with no main: nil")
eq(CM.Presence("You are now AFK.", pats, suffixFor), nil, "any other system line: nil")
eq(CM.Presence("|Hplayer:Ombrelune Vaillefer|h[Ombrelune Vaillefer]|h vient de se connecter.",
   { CM.PresencePattern(FR_SHAPED) }, suffixFor),
   "|Hplayer:Ombrelune Vaillefer|h[Ombrelune Vaillefer]|h (Garance) vient de se connecter.", "a positional format too")
local KICK = "%s has been kicked out of the guild by %s."
local kicked = { CM.PresencePattern(KICK, 1) }
eq(CM.Presence("Ombrelune Vaillefer has been kicked out of the guild by Iris Sable.", kicked, suffixFor),
   "Ombrelune Vaillefer (Garance) has been kicked out of the guild by Iris Sable.", "a kick: after the one kicked")
eq(CM.Presence("Iris Sable has been kicked out of the guild by Ombrelune Vaillefer.", kicked, suffixFor), nil, "  never the officer")
eq(CM.Presence("Iris Sable a renvoyé Ombrelune Vaillefer de la guilde.",
   { CM.PresencePattern("%2$s a renvoyé %1$s de la guilde.", 1) }, suffixFor),
   "Iris Sable a renvoyé Ombrelune Vaillefer (Garance) de la guilde.", "  in another order of names")
eq(CM.Presence("Iris Sable a renvoyé Ombrelune Vaillefer",
   { CM.PresencePattern("%2$s a renvoyé %1$s", 1) }, suffixFor), "Iris Sable a renvoyé Ombrelune Vaillefer (Garance)", "  at the line's end")
eq(CM.Presence("|Hplayer:Ombrelune Vaillefer|h[Ombrelune Vaillefer]|h has gone offline.", { CM.PresencePattern(OFFLINE) }, suffixFor),
   "|Hplayer:Ombrelune Vaillefer|h[Ombrelune Vaillefer]|h (Garance) has gone offline.", "a name given as a link")
eq(CM.PresencePattern(OFFLINE, 2), nil, "an argument the format hasn't: no pattern")
eq(CM.PresencePattern("No name here."), nil, "a format with no name: no pattern")
eq(CM.Presence("50% done (x) has gone offline.", { CM.PresencePattern(OFFLINE) },
   function(nm) return nm == "50% done (x)" and " (M)" or nil end), "50% done (x) (M) has gone offline.",
   "magic characters in a name: matched as text")

--------------------------------------------------------------------------------
-- On the stub client
--------------------------------------------------------------------------------

ERR_FRIEND_ONLINE_SS = ONLINE
ERR_FRIEND_OFFLINE_S = OFFLINE
ERR_GUILD_JOIN_S = "%s has joined the guild."
ERR_GUILD_LEAVE_S = "%s has left the guild."
ERR_GUILD_REMOVE_SS = KICK
local k = 0
local function member(name, rank, note, online)
    k = k + 1
    return { name = name, rank = rank, level = 60, class = "WARRIOR", note = note or "", online = online ~= false,
             guid = string.format("Player-1-%08X", 0xE00 + k) }
end
WoW.guild = {
    name = "Parse Partout", myRank = 5,
    ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member" },
    members = {
        member("Aline Dubois", 5, "Main: Garance Brisefer"),     -- the player, on an alt
        member("Garance Brisefer", 4, "Parse Orange"),
        member("Ombrelune Vaillefer", 5, "Main: Garance Brisefer"),
        member("Pervenche Lin", 5, "Garance"),
        member("Éloïse Brume", 4, "Parse Bleu"),
        member("Fauve Brume", 5, "Main: Éloïse Brume"),
    },
}
local G = {}
for _, mb in ipairs(WoW.guild.members) do G[mb.name] = mb.guid end
local PP = loadAddon()
local Live, S = PP.ChatMainsLive, PP.Settings
PP.Roster.Update()

local function plainText(s) return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function line(event, name, guid)
    -- arg1 text, arg2 sender, ..., arg12 the GUID
    return WoW.senderName(event, name, "salut", name, "", "", name, "", 0, 0, "", 0, 1, guid, 0, false)
end
eq(PP.db.chatMains, false, "off by default")
check(not Live.Registered() and #WoW.senderFilters == 0, "  no filter registered: inert")
eq(line("CHAT_MSG_GUILD", "Ombrelune Vaillefer", G["Ombrelune Vaillefer"]), "Ombrelune Vaillefer", "  a line unchanged")

S.SetChatMains(true)
check(Live.Registered(), "on: registered")
eq(#WoW.senderFilters, 1, "  one sender-name filter")
local function hasPresence()
    for _, fn in ipairs(WoW.messageFilters.CHAT_MSG_SYSTEM or {}) do if fn == Live.PresenceFilter then return true end end
    return false
end
check(hasPresence(), "  and the presence filter (Accounts.lua has its own beside it)")
eq(line("CHAT_MSG_GUILD", "Ombrelune Vaillefer", G["Ombrelune Vaillefer"]), "Ombrelune Vaillefer (Garance)", "a guild line from an alt")
eq(line("CHAT_MSG_SAY", "Ombrelune Vaillefer", G["Ombrelune Vaillefer"]), "Ombrelune Vaillefer (Garance)", "  say too (everywhere)")
eq(line("CHAT_MSG_WHISPER_INFORM", "Ombrelune Vaillefer", G["Ombrelune Vaillefer"]),
   "Ombrelune Vaillefer (Garance)", "  an outgoing whisper's recipient")
eq(line("CHAT_MSG_EMOTE", "Ombrelune Vaillefer", G["Ombrelune Vaillefer"]), "Ombrelune Vaillefer", "  never an emote")
eq(line("CHAT_MSG_BN_WHISPER", "Ombrelune Vaillefer", G["Ombrelune Vaillefer"]), "Ombrelune Vaillefer", "  never a Battle.net line")
eq(line("CHAT_MSG_GUILD", "Garance Brisefer", G["Garance Brisefer"]), "Garance Brisefer", "a main: unchanged")
eq(line("CHAT_MSG_GUILD", "Aline Dubois", G["Aline Dubois"]), "Aline Dubois", "the player's own alt: unchanged")
eq(line("CHAT_MSG_GUILD", "Pervenche Lin", G["Pervenche Lin"]), "Pervenche Lin", "a guess: unchanged")
eq(line("CHAT_MSG_GUILD", "Ombrelune Vaillefer", WoW.Secret(G["Ombrelune Vaillefer"])), "Ombrelune Vaillefer",
   "a secret GUID with a plain name (A6): unchanged, no error")
eq(line("CHAT_MSG_GUILD", WoW.Secret("Ombrelune Vaillefer"), G["Ombrelune Vaillefer"]) ~= nil, true,
   "a secret name: left alone")
S.SetChatMainsFormat("full")
eq(line("CHAT_MSG_GUILD", "Ombrelune Vaillefer", G["Ombrelune Vaillefer"]), "Ombrelune Vaillefer (Garance Brisefer)", "the format: full")
eq(S.SetChatMainsFormat("bogus"), false, "  an unknown format refused")
eq(PP.db.chatMainsFormat, "full", "  the setting kept")
S.SetChatMainsFormat("first")
eq(rawget(PP.db, "chatMainsFormat"), nil, "  the default not saved")
S.SetChatMainsWhere("guild")
eq(line("CHAT_MSG_SAY", "Ombrelune Vaillefer", G["Ombrelune Vaillefer"]), "Ombrelune Vaillefer", "guild only: say unchanged")
eq(line("CHAT_MSG_OFFICER", "Ombrelune Vaillefer", G["Ombrelune Vaillefer"]), "Ombrelune Vaillefer (Garance)", "  officer still")
eq(S.SetChatMainsWhere("nowhere"), false, "  an unknown scope refused")
S.SetChatMainsWhere("all")

-- The presence lines (F1, F2, F4).
local ordinary, private = { name = "ChatFrame1" }, { name = "ChatFrame5", privateMessageList = { ["ombrelune vaillefer"] = true } }
local function sys(frame, text) return WoW.chatFilter(frame, "CHAT_MSG_SYSTEM", text, "", "", "", "", "", 0, 0, "", 0, 7, nil, 0, false) end
local online = "|Hplayer:Ombrelune Vaillefer|h[Ombrelune Vaillefer]|h has come online."
local discard, text, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14 = sys(ordinary, online)
eq(discard, false, "presence: not discarded")
eq(text, "|Hplayer:Ombrelune Vaillefer|h[Ombrelune Vaillefer]|h (Garance) has come online.", "  the main after the link")
eq(a4, "", "  the other arguments kept (F4)")
eq(a11, 7, "  to the lineID")
eq(a14, false, "  and the last")
eq(select(2, sys(ordinary, "Fauve Brume has gone offline.")), "Fauve Brume (Éloïse) has gone offline.", "  offline: after the name")
eq(select(2, sys(private, online)), online, "a dedicated whisper window: unchanged (F1)")
eq(select(2, sys(ordinary, "Fauve Brume has gone offline.")) ~= nil, true, "(again on an ordinary one)")
eq(select(2, sys(ordinary, "Fauve BRUME has gone offline.")), "Fauve BRUME (Éloïse) has gone offline.", "  case aside")
eq(select(2, sys(ordinary, "Fauve Brumé has gone offline.")), "Fauve Brumé has gone offline.",
   "a friend whose name differs only by an accent (F2): unchanged")
-- The newest read incomplete: the presence lines wait (the name and the
-- model must be the same read), and so do the lines with a sender: an alt
-- who left before it would show a former household's main (Codex on #184).
local ghost = { name = "Fantôme Gris", rank = 5, level = 1, class = "MAGE", online = false, guid = "" }
table.insert(WoW.guild.members, ghost)
PP.Roster.Update()
check(select(2, PP.Roster.Model()) ~= nil, "(the newest read incomplete)")
eq(select(2, sys(ordinary, online)), online, "an incomplete newest read: a presence line unchanged")
eq(line("CHAT_MSG_GUILD", "Ombrelune Vaillefer", G["Ombrelune Vaillefer"]), "Ombrelune Vaillefer",
   "  a guild line unchanged too")
table.remove(WoW.guild.members)
PP.Roster.Update()
eq(line("CHAT_MSG_GUILD", "Ombrelune Vaillefer", G["Ombrelune Vaillefer"]), "Ombrelune Vaillefer (Garance)",
   "  complete again: the main back")
-- Joining and leaving (section 9).
local function said(text)
    local c = 0
    for _, l in ipairs(WoW.chat) do if plainText(l):find(text, 1, true) then c = c + 1 end end
    return c
end
local function out(name)
    for i, mb in ipairs(WoW.guild.members) do if mb.name == name then return table.remove(WoW.guild.members, i) end end
end
local LEFT, JOINED = " has left the guild.", " has joined the guild."
eq(select(2, sys(ordinary, "Fauve Brume" .. LEFT)), "Fauve Brume (Éloïse)" .. LEFT, "an alt leaves, the line first: the main")
eq(select(2, sys(ordinary, "Fauve Brume has been kicked out of the guild by Ombrelune Vaillefer.")),
   "Fauve Brume (Éloïse) has been kicked out of the guild by Ombrelune Vaillefer.", "  kicked: theirs, not the officer's")
eq(select(2, sys(ordinary, "Garance Brisefer" .. LEFT)), "Garance Brisefer" .. LEFT, "  a main: unchanged")
local fauve = out("Fauve Brume")
PP.Roster.Update()
local pervenche = out("Pervenche Lin")
PP.Roster.Update()                                   -- a second change right after: still held
eq(select(2, sys(ordinary, "Fauve Brume" .. LEFT)), "Fauve Brume (Éloïse)" .. LEFT, "the roster's read first: the main still")
eq(select(2, sys(ordinary, "Pervenche Lin" .. LEFT)), "Pervenche Lin" .. LEFT, "  a guess: unchanged")
eq(select(2, sys(ordinary, "Fauve Brume has gone offline.")), "Fauve Brume has gone offline.", "  their logout: no longer a guildmate")
WoW.advance(11)
eq(select(2, sys(ordinary, "Fauve Brume" .. LEFT)), "Fauve Brume" .. LEFT, "  not kept past 10 s")

local NEW = "Nouveau dans la guilde : Fauve Brume est un alt de Éloïse Brume."
eq(select(2, sys(ordinary, "Fauve Brume" .. JOINED)), "Fauve Brume" .. JOINED, "an alt joins: the line unchanged")
sys({ name = "ChatFrame3" }, "Fauve Brume" .. JOINED)
fauve.note = ""
table.insert(WoW.guild.members, fauve)
PP.Roster.Update()
eq(said("Nouveau dans la guilde"), 0, "  in the roster, no link yet: nothing")
fauve.note = "Main: Éloïse Brume"
PP.Roster.Update()
eq(said(NEW), 1, "  the link sure: said, once")
fauve.level = 59
PP.Roster.Update()
eq(said(NEW), 1, "  not again")
sys(ordinary, "Pervenche Lin" .. JOINED)
table.insert(WoW.guild.members, pervenche)
PP.Roster.Update()
eq(said("Pervenche"), 0, "a newcomer on a guess: nothing")
WoW.advance(1801)
pervenche.note = "Main: Garance Brisefer"            -- the first change since the join (Codex on #275)
PP.Roster.Update()
eq(said("Pervenche"), 0, "  linked past 30 min: nothing")
sys(ordinary, "Pervenche Lin" .. JOINED)
S.SetChatMainsPresence(false)
WoW.advance(0.01)
fauve.level = 58
PP.Roster.Update()
eq(said("Pervenche"), 0, "the setting off: nothing said")
pervenche.note = "Garance"
S.SetChatMains(false); S.SetChatMains(true)
check(next(Live._test.joined()) == nil, "  the switch off: forgotten")
S.SetChatMainsPresence(true)
out("Fauve Brume")
PP.Roster.Update()
eq(select(2, sys(ordinary, "Fauve Brume" .. LEFT)), "Fauve Brume (Éloïse)" .. LEFT, "an alt gone at the first read after the switch: held")
-- A join line during an incomplete read is kept; one in another guild never.
table.insert(WoW.guild.members, ghost)
PP.Roster.Update()
sys(ordinary, "Fauve Brume" .. JOINED)
table.remove(WoW.guild.members)
fauve.level = 60
table.insert(WoW.guild.members, fauve)
PP.Roster.Update()
eq(said(NEW), 2, "joined during an incomplete read: said at the next complete one")
WoW.advance(1)
PP.Roster.Update()
sys(ordinary, "Fauve Brume" .. JOINED)                -- the roster and its link first (Codex on #275)
sys({ name = "ChatFrame3" }, "Fauve Brume" .. JOINED)
eq(said(NEW), 2, "the roster first: not before the line itself")
PP.Roster.Update()                                    -- a read that changes nothing
WoW.advance(0.01)
eq(said(NEW), 3, "  then said, once for two windows")
WoW.advance(1)
sys(ordinary, "Fauve Brume" .. JOINED)
S.SetChatMains(false)
WoW.advance(0.01)
eq(said(NEW), 3, "  switched off in between: nothing")
S.SetChatMains(true)

S.SetChatMainsPresence(false)
eq(select(2, sys(ordinary, online)), online, "the presence setting off: unchanged")
S.SetChatMainsPresence(true)
eq(select(2, sys(ordinary, WoW.Secret(online))) ~= nil, true, "a secret text: left alone")

-- Off removes both; on again, the same result.
S.SetChatMains(false)
check(not Live.Registered() and #WoW.senderFilters == 0 and not hasPresence(), "off: both removed")
eq(line("CHAT_MSG_GUILD", "Ombrelune Vaillefer", G["Ombrelune Vaillefer"]), "Ombrelune Vaillefer", "  unchanged")
S.SetChatMains(true)
eq(#WoW.senderFilters, 1, "on again: one filter, not two")
eq(line("CHAT_MSG_GUILD", "Ombrelune Vaillefer", G["Ombrelune Vaillefer"]), "Ombrelune Vaillefer (Garance)", "  the same result")

-- Outside Parse Partout: nothing.
WoW.guild.name = "Autre Guilde"
WoW.fire("PLAYER_GUILD_UPDATE")
PP.Roster.Update()
eq(line("CHAT_MSG_GUILD", "Ombrelune Vaillefer", G["Ombrelune Vaillefer"]), "Ombrelune Vaillefer", "another guild: unchanged")
eq(select(2, sys(ordinary, online)), online, "  presence too")
sys(ordinary, "Fauve Brume" .. JOINED)
check(next(Live._test.joined()) == nil, "  nobody who joins it is held")
WoW.guild.name = "Parse Partout"
WoW.fire("PLAYER_GUILD_UPDATE")
PP.Roster.Update()

-- The Options page « Alts et discussion »: the switch, the format, the preview.
local O = PP.Options._test
local optionsPage
for _, p in ipairs(O.pages) do if p.key == "OPTIONS_ALTS_CHAT" then optionsPage = p.frame end end
optionsPage:Show()
local box = O.chatMains
check(box:GetChecked(), "options: the switch ticked (on now)")
local function previewText() return (O.chatMainsPreview:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
eq(previewText(), "[Ombrelune Vaillefer (Garance)] : on part dans 5 ?", "  the preview, in French")
O.chatMainsFormat:OpenMenu()
WoW.pickMenu(O.chatMainsFormat, 2)
eq(PP.db.chatMainsFormat, "full", "  a format picked: the setting")
eq(previewText(), "[Ombrelune Vaillefer (Garance Brisefer)] : on part dans 5 ?", "  the preview follows")
box:SetChecked(false)
box:GetScript("OnClick")(box)
eq(PP.db.chatMains, false, "  unticking: off")
check(not Live.Registered(), "  the filters removed")
check(not O.chatMainsFormat:IsEnabled() and not O.chatMainsWhere:IsEnabled() and not O.chatMainsPresence:IsEnabled(), "  what is under it greyed out")
optionsPage:Hide()

done("test_chat_mains")
