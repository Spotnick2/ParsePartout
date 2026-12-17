-- PartoutProbe smoke test: it loads as a ForeverProbe module, registers only
-- real events, and its commands and actions run against the stub guild. What
-- it measures needs the live client; this only keeps it from breaking there.
-- Its lines go to the console and PartoutProbeDB.log, never to chat (the one
-- exception: the link it prints on purpose). Runs locally only (ForeverProbe is
-- private; CI skips it).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

-- Two client strings that aren't guild lines (enUS): a group invite and the
-- "No player named" a whisper to a missing name prints. Set before the probe
-- builds its patterns.
ERR_INVITE_PLAYER_S = "You have invited %s to join your group."
ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
-- Two the probe must survive: a "%f" Lua rejects when a match reaches it,
-- and a catch-all that would match every line.
ERR_ZZ_FRONTIER = "%f to go"
ERR_ZZ_ANY = "%s"

loadAddon()
local FP = loadForeverProbe()
local P = loadPartoutProbe()
newChat()

eq(type(PartoutProbeDB), "table", "the probe's saved table exists")
eq(PartoutProbeDB.loads, 1, "it counts sessions")
check(P.Probe.log == PartoutProbeDB.log, "its ForeverProbe log is PartoutProbeDB.log, bound at ADDON_LOADED")
check(WoW.prefixes[P.PREFIX], "the test prefix is registered")
eq(P.PREFIX, "ParsePartoutT", "  and it is the test prefix, never the addon's")

local seen = 0
local function newLog()
    local lines = {}
    for i = seen + 1, #PartoutProbeDB.log do lines[#lines + 1] = PartoutProbeDB.log[i] end
    seen = #PartoutProbeDB.log
    return table.concat(lines, "\n")
end
newLog()

-- state: the guild, permissions, rank flags, the own roster row.
SlashCmdList.FOREVERPROBE("partout state")
local log = newLog()
check(log:find("CanGuildInvite = false", 1, true), "state reads CanGuildInvite")
check(log:find('GetGuildInfo(player) = "Parse Partout"', 1, true), "state reads the guild")
check(log:find("rank 4 flags:", 1, true), "state reads each rank's flags")
check(log:find("own roster row: rankIndex 3", 1, true), "state finds the player's own roster row")

-- globals: the guild strings, read whole from _G.
SlashCmdList.FOREVERPROBE("partout globals")
log = newLog()
check(log:find('ERR_GUILD_JOIN_S = "%s has joined the guild."', 1, true), "globals lists the join string")
check(log:find("6 guild-related globals", 1, true), "  and counts them (the group invite isn't one)")

-- Patterns: names with a surname, positional specifiers.
check(("Bob Smith has joined the guild."):find(P.toPattern(ERR_GUILD_JOIN_S)), "the join pattern takes a two-word name")
check(not ("Bob Smith has joined the raid."):find(P.toPattern(ERR_GUILD_JOIN_S)), "  and nothing else")
check(("Bob a rejoint Les Gens."):find(P.toPattern("%1$s a rejoint %2$s.")), "a positional %1$s matches")
eq(P.whichGlobal("|cffffff00Bob Smith has joined the guild.|r"), "ERR_GUILD_JOIN_S", "a coloured line is recognized")
eq(P.whichGlobal("You are now AFK."), nil, "a line that isn't a guild string isn't")

-- info: the guild info text, by shape only.
SlashCmdList.FOREVERPROBE("partout info")
log = newLog()
check(log:find("GetInfoText: str", 1, true), "info logs the text's shape")
check(not log:find("discord", 1, true), "  never the text itself")

-- Addon messages on the test prefix: ping, our own echo ignored, pongs counted.
WoW.addonSent = {}
SlashCmdList.FOREVERPROBE("partout ping")
eq(#WoW.addonSent, 1, "ping sends once (our own GUILD echo is not answered)")
eq(WoW.addonSent[1].message, "PING 1", "  PING 1")
eq(WoW.addonSent[1].chatType, "GUILD", "  on GUILD")
eq(WoW.addonSent[1].prefix, "ParsePartoutT", "  on the test prefix")
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "PING 7", "GUILD", "Carl Martin", "Carl Martin", 0, 0, "", 0)
eq(WoW.addonSent[2] and WoW.addonSent[2].message, "PONG 7", "another client's ping is answered")
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "PONG 1", "GUILD", "Carl Martin", "Carl Martin", 0, 0, "", 0)
eq(#P.state.pongs, 1, "a pong to our ping is counted")
WoW.fire("CHAT_MSG_ADDON", "ParsePartout", "PING 8", "GUILD", "Carl Martin", "Carl Martin", 0, 0, "", 0)
eq(#WoW.addonSent, 2, "the addon's own prefix is left alone")
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "PING 9", "WHISPER", "Carl Martin", "Aline Dubois", 0, 0, "", 0)
eq(WoW.addonSent[3] and WoW.addonSent[3].chatType, "WHISPER", "a whispered ping is answered by whisper")
eq(WoW.addonSent[3] and WoW.addonSent[3].target, "Carl Martin", "  to its sender")

-- A whisper: logged by shape, the sender kept in memory for the whisper back.
newLog()
WoW.fire("CHAT_MSG_WHISPER", "salut, tu peux m'inviter ?", "Zed Outsider", "", "", "Zed Outsider", "", 0, 0, "",
    0, 1, "Player-1-0000ABCD", 0, false, false, false)
log = newLog()
check(log:find("WHISPER text str", 1, true), "a whisper is logged by shape")
check(not log:find("Zed", 1, true) and not log:find("inviter", 1, true), "  never its sender or its words")
eq(P.state.whisperer, "Zed Outsider", "the sender is kept in memory")

-- The link's click whispers back (SetItemRef callback).
WoW.clickLink("addon:partoutprobe:whisper")
eq(WoW.sentChat[1] and WoW.sentChat[1].target, "Zed Outsider", "the link's click whispers the last whisperer")
eq(WoW.sentChat[1] and WoW.sentChat[1].chatType, "WHISPER", "  as a whisper")
check(P.state.linkResult and P.state.linkResult.ok, "  and records it")
WoW.clickLink("addon:other:thing")
eq(#WoW.sentChat, 1, "another addon's link does nothing")

-- The whole reply flow keeps the whisperer's name out of the log (Codex P2 on #10).
P.whisper(P.state.whisperer, "x", "click")
P.ping(P.state.whisperer)
eq(WoW.addonSent[#WoW.addonSent].target, "Zed Outsider", "the addon whisper goes to the whisperer's name")
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "PONG " .. P.state.pingN, "WHISPER", "Zed Outsider", "Aline Dubois", 0, 0, "", 0)
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "Zed's own words", "WHISPER", "Zed Outsider", "Aline Dubois", 0, 0, "", 0)
log = newLog()
check(not log:find("Zed", 1, true), "replies, pings and pongs never log the whisperer's name")
check(log:find("whisper link click to the whisperer [2 words]", 1, true), "  but a label and its shape")
check(log:find("to the whisperer [2 words] -> ", 1, true), "  for the addon whisper too")
check(log:find("from the whisperer [2 words]: str", 1, true), "  and another message on the prefix by shape")

-- The invite: recorded, then what comes back collected and named.
newLog()
P.state.whisperer, P.state.target = nil, "Zed Outsider"
P.invite("Zed Outsider", "plain")
eq(WoW.invites[1], "Zed Outsider", "invite calls C_GuildInfo.Invite with the name verbatim")
WoW.fire("CHAT_MSG_SYSTEM", "You have invited Zed Outsider to join your guild.")
WoW.fire("UI_ERROR_MESSAGE", 1, "Something else")
local a = P.state.attempt
eq(#a.lines, 2, "what comes back during the attempt is collected")
check(a.lines[1]:find("[ERR_GUILD_INVITE_S]", 1, true), "  and the invite string is named")
local finished = P.collected()
check(not finished(), "the collection waits")
WoW.advance(11)
check(finished(), "  and ends after its window")
WoW.fire("CHAT_MSG_SYSTEM", "Bob Smith has left the guild.")
eq(#a.lines, 3, "a guild line is still collected after the window")
WoW.fire("CHAT_MSG_SYSTEM", "Bob Smith has come online.")
eq(#a.lines, 3, "  any other line is not")
log = newLog()
check(not log:find("Zed", 1, true) and not log:find("Bob", 1, true), "the target's and others' names are never logged")
check(log:find("[ERR_GUILD_INVITE_S] the target [2 words]", 1, true), "  the target by label and shape")
check(log:find("[ERR_GUILD_LEAVE_S] a name [2 words]", 1, true), "  anyone else by shape")

-- A group invite is not a guild line, and no system line ever logs a name
-- (#18: the saved log once held an invited player's name in full).
eq(P.whichGlobal("You have invited Bob Smith to join your group."), nil, "a group invite is not a guild line")
P.state.attempt = nil
newLog()
WoW.fire("CHAT_MSG_SYSTEM", "You have invited Bob Smith to join your group.")
log = newLog()
check(not log:find("GUILD LINE", 1, true), "  nor logged as one outside an attempt")
check(not log:find("Bob", 1, true), "  and the invited player's name is never logged")
P.invite("Zed Outsider", "plain")
WoW.fire("CHAT_MSG_SYSTEM", "You have invited Bob Smith to join your group.")
WoW.fire("CHAT_MSG_SYSTEM", "Bob Smith has come online.")
WoW.fire("CHAT_MSG_SYSTEM", "Zed Outsider is not available.")
log = newLog()
check(not log:find("Bob", 1, true) and not log:find("Zed", 1, true), "lines collected in an attempt never log a name")
check(log:find("[ERR_INVITE_PLAYER_S] a name [2 words]", 1, true), "  a known non-guild line: its global and shapes")
check(log:find("unrecognized line str26", 1, true), "  an unknown one: its shape only")
check(log:find("naming the target", 1, true), "  and whether it names the target")
WoW.advance(11)
WoW.fire("CHAT_MSG_SYSTEM", "You have invited Bob Smith to join your group.")
eq(#P.state.attempt.lines, 3, "a non-guild line isn't collected after the window")

-- A wait for the join completes on the join line only, however late (Codex P2 on #10).
P.invite("Zed Outsider", "whisper+invite")
local joined = P.collected(P.sawGlobal("ERR_GUILD_JOIN_S"))
WoW.advance(11)
check(not joined(), "the join wait doesn't end after the collection window")
WoW.advance(60)
check(not joined(), "  nor after a minute without a join")
WoW.fire("CHAT_MSG_SYSTEM", "Zed Outsider has joined the guild.")
check(joined(), "  but on the join line, 71 s after the invite")
WoW.fire("CHAT_MSG_SYSTEM", "Zed Outsider-Realm has joined the guild.")
check(newLog():find("the target [2 words-realm]", 1, true), "a realm-stamped name logs as such")
P.invite("Zed Outsider", "plain")
local declined = P.collected(P.sawGlobal("ERR_GUILD_DECLINE"))
WoW.fire("CHAT_MSG_SYSTEM", "Zed Outsider has automatically declined your guild invitation.")
check(declined(), "the decline wait takes the automatic decline")
P.state.target = nil

-- Notes: shapes and the marker, never their text, in the log or the step result (Codex P2 on #10).
newLog()
local okN, summary = P.readNotes("Carl Martin")
check(okN, "notes are read from the roster")
eq(type(summary), "string", "  their result is a summary, not the roster row")
log = newLog() .. summary
check(not log:find("Tank", 1, true) and not log:find("Officier", 1, true), "  never the notes' text")
check(summary:find("public str", 1, true), "  but their shape")
WoW.guild.members[2].note = "PartoutProbe"
check(select(2, P.readNotes("Carl Martin")):find("public the marker", 1, true), "our marker is named as such")
WoW.guild.members[2].note = "Tank"

-- Notes, by GUID, from roster rows.
P.writeNote("Carl Martin", true, "PartoutProbe")
eq(WoW.notesSet[1] and WoW.notesSet[1].guid, "Player-1-0000CA41", "SetNote takes the member's GUID")
eq(WoW.notesSet[1] and WoW.notesSet[1].isPublic, true, "  public note")
check(not P.writeNote("Nobody Here", true, "x"), "a name not in the roster writes nothing")

-- The Annuaire (#18): the version marker in the guild info text.
eq(select(2, P.markerOf("Bienvenue !\nAnnuaire=1.4.2\nDiscord : x")), "1.4.2", "the marker's version is read")
eq(P.markerOf("annuaire = v0.2.0-beta1"), "annuaire", "  in any case, with spaces and a v")
eq(select(2, P.markerOf("annuaire = v0.2.0-beta1")), "0.2.0-beta1", "  a pre-release kept whole")
eq(P.markerOf("ParsePartout=0.3.0"), "parsepartout", "  or under the ParsePartout key")
eq(P.markerOf("Discord : discord.gg/exemple"), nil, "  none when absent")
eq(P.markerOf(nil), nil, "  none without a text")
WoW.guild.info = "Bienvenue ! Annuaire=1.4.2"
newLog()
SlashCmdList.FOREVERPROBE("partout info")
log = newLog()
check(log:find("marker annuaire=1.4.2", 1, true), "info logs the marker")
check(not log:find("Bienvenue", 1, true), "  never the rest of the text")
WoW.guild.info = "Discord : discord.gg/exemple"

-- Roster completeness: rows, distinct GUIDs, rows missing a field.
local function reader(rows)
    return function(i) local r = rows[i]; if r then return r[1], r[2], r[3] end end
end
check(P.countRows(3, reader({ { "A B", "Raider", "G1" }, { "C D", "Raider", "G2" }, { "E F", "Member", "G3" } })).complete,
    "three full rows of three: complete")
local c = P.countRows(3, reader({ { "A B", "Raider", "G1" }, { "C D", "Raider", "G1" }, { "E F", "Member", "G3" } }))
check(not c.complete and c.guids == 2, "a duplicated GUID is not complete")
c = P.countRows(3, reader({ { "A B", "", "G1" }, { "C D", "Raider", "G2" }, { "E F", "Member", "G3" } }))
check(not c.complete and c.missing == 1, "a row without a rank name is not")
c = P.countRows(3, reader({ { "A B", "Raider", "G1" }, { "C D", "Raider", "G2" } }))
check(not c.complete and c.rows == 2, "fewer rows than the total is not")
check(not P.countRows(0, reader({})).complete, "an empty roster is not")
newLog()
SlashCmdList.FOREVERPROBE("partout census")
log = newLog()
check(log:find("total 2, online 2, rows 2, distinct GUIDs 2, rows missing name/rank/GUID 0: COMPLETE", 1, true),
    "census counts the stub roster")
check(log:find("show offline true", 1, true), "  and reads show-offline")
check(log:find("communitiesShowOffline 1,", 1, true), "  and the CVar Blizzard's checkbox writes (Codex, #21)")
WoW.cvars.communitiesShowOffline = "0"
SlashCmdList.FOREVERPROBE("partout census")
check(newLog():find("communitiesShowOffline 0,", 1, true), "  as it is")
WoW.cvars.communitiesShowOffline = "1"
local showOffline = GetGuildRosterShowOffline
GetGuildRosterShowOffline = nil
SlashCmdList.FOREVERPROBE("partout census")
log = newLog()
GetGuildRosterShowOffline = showOffline
check(log:find("show offline unreadable", 1, true), "  and says when show-offline can't be read")

-- Who can rewrite a public note: the verdict needs the flag readable and off.
eq(P.selfEditVerdict(false, true), "self-edit possible with the permission off", "verdict: flag off, marker seen")
eq(P.selfEditVerdict(false, false), "self-edit not possible with the permission off", "  flag off, not seen")
eq(P.selfEditVerdict(true, true), "inconclusive (permission on)", "  flag on: inconclusive, whatever was seen")
eq(P.selfEditVerdict(nil, true), "inconclusive (permission unreadable)", "  unreadable: inconclusive")
eq(P.readEditFlag(), nil, "the stub's rank flags have no flag 10: unreadable")

-- The reply route, client B's side: a GUILD query answered 2-5 s later by an
-- addon WHISPER to the sender string exactly as the GUILD message carried it.
newLog()
WoW.addonSent = {}
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "AQ 4", "GUILD", "Carl Martin-Doomhowl", "Aline Dubois", 0, 0, "", 0)
eq(#WoW.addonSent, 0, "a query is not answered at once")
WoW.advance(1.9)
eq(#WoW.addonSent, 0, "  nor before 2 s")
WoW.advance(3.2)
local sent = WoW.addonSent[1]
eq(sent and sent.message, "AR 4", "the query is answered within 5 s")
eq(sent and sent.chatType, "WHISPER", "  by WHISPER")
eq(sent and sent.target, "Carl Martin-Doomhowl", "  to the sender string exactly as the GUILD message carried it")
WoW.fire("CHAT_MSG_SYSTEM", "No player named 'Carl Martin-Doomhowl' is currently playing.")
log = newLog()
check(log:find("AFTER REPLY 4: SYSTEM [ERR_CHAT_PLAYER_NOT_FOUND_S] a name [2 words-realm]", 1, true),
    "a system line after the reply is logged, by its global")
check(not log:find("Carl", 1, true), "  and no name is logged on the way")

-- Client A's side: the query, then the whisper completes the wait.
WoW.addonSent = {}
P.annAsk()
eq(WoW.addonSent[1] and WoW.addonSent[1].message, "AQ 1", "Ask sends a query")
eq(WoW.addonSent[1] and WoW.addonSent[1].chatType, "GUILD", "  on GUILD (its own echo is not answered)")
eq(#WoW.addonSent, 1, "  and nothing else")
check(not P.annRoute(), "the route step waits")
WoW.advance(3)
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "AR 1", "WHISPER", "Carl Martin", "Aline Dubois", 0, 0, "", 0)
local okRoute, detail = P.annRoute()
check(okRoute, "  and completes on the whisper")
check(detail:find('on "WHISPER" from [2 words]', 1, true), "  recording its channel and the sender's shape")
check(detail:find("server field same", 1, true), "  and whether both characters share a server field")
P.annAsk()
check(not P.annRoute(), "a new query waits for its own reply, not the last one")

-- The own-note test: our GUID goes out; client B says what it sees.
newLog()
WoW.addonSent = {}
P.annNoteQuery("edit")
eq(WoW.addonSent[1] and WoW.addonSent[1].message, "AN 1 Player-1-0000A11E", "Ask B sends our GUID on GUILD")
check(not newLog():find("0000A11E", 1, true), "  logged only by its shape")
WoW.addonSent = {}
WoW.guild.members[1].note = "PartoutProbe"
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "AN 9 Player-1-0000A11E", "GUILD", "Carl Martin", "Carl Martin", 0, 0, "", 0)
eq(#WoW.addonSent, 0, "client B re-reads the roster before answering")
WoW.advance(6)
eq(WoW.addonSent[1] and WoW.addonSent[1].message, "AM 9 the marker", "  then says what that row's note is, by shape")
WoW.guild.members[1].note = nil
check(not P.annNoteSeen("edit")(), "the note wait waits")
-- A reply that isn't a shape, a reply by whisper, a reply to another query:
-- dropped, and its words never reach the log (Codex, #21).
newLog()
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "AM 1 Carl Martin", "GUILD", "Carl Martin", "Carl Martin", 0, 0, "", 0)
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "AM 1 the marker", "WHISPER", "Carl Martin", "Aline Dubois", 0, 0, "", 0)
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "AM 7 the marker", "GUILD", "Carl Martin", "Carl Martin", 0, 0, "", 0)
check(not P.annNoteSeen("edit")(), "a name, a whisper or another query's number: not an answer")
local forged = newLog()
check(not forged:find("Carl", 1, true) and forged:find("not a shape: str11", 1, true), "  the name never logged, only its shape")
eq(P.state.ann.notes[1], nil, "  nor kept")
eq(P.state.ann.notes[7], nil, "  nor an answer to a query never sent")
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "AM 1 the marker", "GUILD", "Carl Martin", "Carl Martin", 0, 0, "", 0)
check(P.annNoteSeen("edit")(), "  and completes on client B's answer")
eq(P.annVerdict(), "inconclusive (permission unreadable)", "an unreadable flag: the verdict is inconclusive")
local realFlags = C_GuildInfo.GuildControlGetRankFlags
GUILDCONTROL_OPTION10 = "Edit Public Note"
C_GuildInfo.GuildControlGetRankFlags = function(rankOrder)   -- 1-based: only our Member rank (index 3) is off
    local t = {}
    for i = 1, 21 do t[i] = (rankOrder ~= 4) end
    return t
end
local flag, label = P.readEditFlag()
eq(flag, false, "flag 10 is read from our own rank's flags (a Member's, off)")
eq(label, "Edit Public Note", "  with the client's own label for it")
eq(P.annVerdict(), "self-edit possible with the permission off", "flag off and the marker seen: self-edit possible")
WoW.guild.members[1].note = "PartoutProbe"
check(P.annOwnNote():find("own public note the marker, CanEditPublicNote false, flag 10 (\"Edit Public Note\") false", 1, true),
    "the own-note step reads our note by shape, the permission and the flag")
WoW.guild.members[1].note = nil
C_GuildInfo.GuildControlGetRankFlags = realFlags

-- The group board's procedures (#6), in Groupes.lua: the same module, its own file.
local Gp = P.groupes
check(Gp ~= nil, "Groupes.lua loads with the probe (its TOC line)")

-- The thumbnails' table: the client tables' dungeon and raid activities.
eq(#Gp.ART, 56, "56 dungeon and raid activities")
eq(#Gp.ACTIVITY_IDS, 114, "114 activity ids, the client table's")
local idCount, dup = {}, false
for _, id in ipairs(Gp.ACTIVITY_IDS) do
    if idCount[id] then dup = true end
    idCount[id] = true
end
check(not dup, "  none twice")
local withArt, known = 0, true
for _, e in ipairs(Gp.ART) do
    if e[3] then withArt = withArt + 1 end
    if not idCount[e[1]] or (e[2] ~= 2 and e[2] ~= 114) then known = false end
end
eq(withArt, 47, "47 of them with a loading screen")
check(known, "  each one an activity of the table, a dungeon or a raid")
eq(Gp.artPages(), 5, "the thumbnails: 5 pages of 12")
eq(#Gp.artEntries(1), 12, "  12 on the first")
eq(#Gp.artEntries(5), 8, "  8 on the last")
eq(Gp.artEntries(2)[1][1], Gp.ART[13][1], "  the second starts at the 13th")
check(math.abs(Gp.scaleFor(0.64, 0.8) - 0.8) < 1e-9, "the frame scale for an effective 0.64 under a UI of 0.8")

-- The band at HIGH strata, shaped around the eye.
local pieces = Gp.bandPiecesFor(458, nil)
eq(#pieces, 2, "the band: two pieces around the eye (the XML's reading)")
eq(pieces[1].x1, 58, "  one right of the eye")
eq(pieces[2].x2, 58, "  one in the strip below it, to the same edge")
eq(pieces[2].y1, -55, "  from just under the eye")
eq(#Gp.bandPiecesFor(458, { x1 = 0, y1 = 0, x2 = 60, y2 = -90 }), 1, "an eye reaching below the band: one piece")
eq(Gp.bandPiecesFor(458, { x1 = 0, y1 = 0, x2 = 61.2, y2 = -50.5 })[1].x1, 63, "a measured eye moves the band's edge")
eq(Gp.bandPiecesFor(458, nil, { x1 = 56.4, y1 = -40, x2 = 311, y2 = -60 })[1].x1, 56, "the band starts where Who's box does")
eq(Gp.bandPiecesFor(458, nil, { x1 = 70, y1 = -40, x2 = 311, y2 = -60 })[1].x1, 58, "  never right of the eye's edge")

-- couverture: each click inside our page's area, by the frame that took it.
local oursF, theirs, eyeF = CreateFrame("Frame"), CreateFrame("Frame", "BlizzardTestControl"), CreateFrame("Frame")
Gp.mine[oursF] = "test page"
rawset(_G, "LFGParentFramePortrait", eyeF)
local tally = Gp.newTally()
eq(Gp.tallyClick(tally, 100, -200, 458, 535, oursF), "ours", "couverture: a click on our page is ours")
eq(Gp.tallyClick(tally, 100, -200, 458, 535, theirs), "Blizzard's", "  one on a Blizzard frame inside the page is Blizzard's")
eq(Gp.tallyClick(tally, 100, -200, 458, 535, nil), "Blizzard's", "  one on nothing inside it counts against the cover")
eq(Gp.tallyClick(tally, 30, -40, 458, 535, eyeF), "the eye", "  the eye is counted apart")
eq(Gp.tallyClick(tally, 470, -200, 458, 535, theirs), "outside", "  a side tab's click is outside")
eq(Gp.tallyClick(tally, 100, -10, 458, 535, theirs), "outside", "  so is the title bar's")
eq(Gp.tallyClick(tally, 100, -534, 458, 535, theirs), "outside", "  and the bottom edge")
rawset(_G, "LFGParentFramePortrait", nil)
eq(tally.blizz, 2, "  two counted against the cover")
check(tally.names[1]:find("BlizzardTestControl", 1, true), "  named")
check(not Gp.coverResult(tally), "  which fails the step")
local clean = Gp.newTally()
for _ = 1, 4 do Gp.tallyClick(clean, 100, -200, 458, 535, oursF) end
check(not Gp.coverResult(clean), "  four clicks are too few to tell")
Gp.tallyClick(clean, 200, -300, 458, 535, oursF)
local okC = Gp.coverResult(clean)
check(okC, "  five, all ours, pass")
clean.keys = 1
check(not Gp.coverResult(clean), "  a Blizzard edit box taking the keyboard fails it")
local through = Gp.newTally()
for _ = 1, 5 do Gp.tallyClick(through, 100, -200, 458, 535, oursF) end
Gp.tallyClick(through, 150, -250, 458, 535, theirs)
check(not Gp.coverResult(through), "  one click reaching Blizzard's fails it, however many were ours")

-- lister (rev 2): the shipped board, not the probe's stand-in page.
local realP = CreateFrame("Frame")
local realRow = CreateFrame("Button", nil, CreateFrame("Frame", nil, realP))
local boardFns = {}
rawset(_G, "ParsePartout", { FinderTab = { Page = function() return realP end,
    OnChange = function(fn) boardFns[#boardFns + 1] = fn end } })
local board = Gp.newTally()
eq(Gp.tallyClick(board, 100, -200, 458, 535, realRow), "ours", "lister: a click on a row of the shipped board is ours")
eq(Gp.tallyClick(board, 100, -200, 458, 535, theirs), "Blizzard's", "  Blizzard's still counted against it")
check(Gp.hookReal(), "  the board's shows are followed")
Gp.mark()
Gp.G.tabN = 1
realP:Show()
check(not Gp.realOver(1)(), "  a board already shown before the step doesn't count")
for _, fn in ipairs(boardFns) do fn("shown") end
check(Gp.realOver(1)(), "  shown over Lister: the step goes on")
check(Gp.coverShown(), "  its clicks are watched")
check(not Gp.realOver(2)(), "  over another tab: not")
realP:Hide()
check(not Gp.realOver(1)(), "  hidden: not")
check(not Gp.coverShown(), "  nor watched")
rawset(_G, "ParsePartout", nil)
check(not Gp.realOver(1)(), "  no board loaded: not")
eq(Gp.tallyClick(board, 100, -200, 458, 535, realRow), "Blizzard's", "  without the board, its frames are no longer ours")

-- The finder now: no finder in the stub client, said so.
newLog()
SlashCmdList.FOREVERPROBE("partout finder")
log = newLog()
check(log:find("LFGParentFrame absent; at load: not seen", 1, true), "finder: says there's no finder, and how it was found at load")
check(not Gp.openFinder("test"), "opening needs a finder")
WoW.clickLink("addon:partoutprobe:whisper")
eq(Gp.G.links, 0, "the whisper link isn't ours")
WoW.clickLink("addon:partoutprobe:groupes")
eq(Gp.G.links, 1, "  the [Voir] link's click is")
check(Gp.G.openN == 0, "  and opens nothing without a finder")

-- The activities, with a stub finder API: names saved under the client's locale.
local realLFG = rawget(_G, "C_LFGList")
C_LFGList = {
    GetAvailableCategories = function() return { 2, 114, 120 } end,
    GetAvailableActivities = function(cat) return cat == 2 and { 799, 808 } or { 839 } end,
    GetActivityInfoTable = function(id)
        if id == 1997 then return nil end
        return { fullName = "Activité " .. id, shortName = "", categoryID = id == 839 and 114 or 2,
            maxNumPlayers = id == 839 and 40 or 5, minLevel = 10, minLevelSuggestion = 15, maxLevelSuggestion = 21 }
    end,
}
check(Gp.readActivities(), "activities: read")
log = newLog()
local saved = PartoutProbeDB.groupes and PartoutProbeDB.groupes.activities.frFR
eq(saved and saved[799] and saved[799].full, "Activité 799", "  every name saved under the client's locale")
local named = 0
for _ in pairs(saved or {}) do named = named + 1 end
eq(named, 113, "  113 named: the one with no name left out")
check(log:find("category 2: ? in the filtered picker, 2 available", 1, true), "  the counts per category")
check(log:find("799 Activité 799: maxNumPlayers 5, minLevel 10, suggested 15-21", 1, true), "  each one's size and levels")
check(log:find("C_LFGList.GetCategoryInfo is absent", 1, true), "  and what the client lacks")
rawset(_G, "C_LFGList", realLFG)

-- The peer: the GUILD pong's sender, kept in memory, logged by its shape.
SlashCmdList.FOREVERPROBE("partout ping")
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "PONG " .. P.state.pingN, "WHISPER", "Carl Martin", "Aline Dubois", 0, 0, "", 0)
check(not Gp.peerFromPong(), "the peer: a whispered pong isn't the guild's")
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "PONG " .. P.state.pingN, "GUILD", "Carl Martin", "Carl Martin", 0, 0, "", 0)
local found, what = Gp.peerFromPong()
check(found, "  the GUILD pong's sender is")
eq(what, "the peer [2 words]", "  logged by its shape")
eq(Gp.G.peer, "Carl Martin", "  kept in memory")

-- P8: the advert, then the roster's reads until the peer reads plainly offline.
newLog()
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "AD 1764800000", "GUILD", "Carl Martin", "Carl Martin", 0, 0, "", 0)
eq(Gp.G.advert and Gp.G.advert.guid, "Player-1-0000CA41", "the advert: its sender's roster GUID")
WoW.fire("GUILD_ROSTER_UPDATE")
check(Gp.G.advert.offlineAt == nil, "  a read with the peer online: not offline")
WoW.guild.members[2].online = false
WoW.fire("GUILD_ROSTER_UPDATE")
check(Gp.G.advert.offlineAt ~= nil, "  the first read with a plain false: offline")
log = newLog()
check(log:find("roster read 2, ", 1, true) and log:find("the peer offline", 1, true), "  each read logged")
check(not log:find("Carl", 1, true), "  never by name")
WoW.guild.members[2].online = true

-- P6: an addon message with a secret value is counted and logged by shape.
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", WoW.Secret("PING 3"), "GUILD", "Carl Martin", "Carl Martin", 0, 0, "", 0)
eq(Gp.G.secretAddon, 1, "a secret addon message is counted")
log = newLog()
check(log:find("text <secret>", 1, true), "  and logged by shape")

-- P6: B's pings, by channel and only from B; what can't be told apart counted on its own.
Gp.heardBase()
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", WoW.Secret("PING 4"), "GUILD", "Carl Martin", "Carl Martin", 0, 0, "", 0)
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", WoW.Secret("PING 5"), "WHISPER", "Carl Martin", "Aline Dubois", 0, 0, "", 0)
check(not Gp.heard(), "P6: two secret messages aren't B's pings")
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "PING 6", "GUILD", "Carl Martin", "Carl Martin", 0, 0, "", 0)
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "PING 7", "GUILD", "Carl Martin", "Carl Martin", 0, 0, "", 0)
check(not Gp.heard(), "  nor two GUILD pings")
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "PING 8", "WHISPER", "Zed Outsider", "Aline Dubois", 0, 0, "", 0)
check(not Gp.heard(), "  nor a whisper from someone else")
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "PING 9", "WHISPER", "Carl Martin", "Aline Dubois", 0, 0, "", 0)
local ok6, detail6 = Gp.heard()
check(ok6, "  B's ping on each channel is")
eq(detail6, "from B: GUILD yes, WHISPER yes; unidentifiable (secret) 2", "  the secret ones counted apart")
newLog()

-- The Armory pack's procedure (#36), in Armory.lua: the same module, its own file.
local Ar = P.armory
check(Ar ~= nil, "Armory.lua loads with the probe (its TOC line)")
eq(Ar.armoryId("Player-4395-000A598A"), 678282, "the Armory id is the GUID's last field, read as hex (porting guide)")
eq(Ar.armoryId("Player-1-0000A11E"), 41246, "  any server field")
eq(Ar.armoryId("Creature-0-1-2-3-4-5"), nil, "  not for a creature")
eq(Ar.armoryId("Player-1-XYZ"), nil, "  nor a malformed one")
eq(Ar.armoryId(nil), nil, "  nor nothing")

-- A fake client for the pack: found, load on demand, not loaded; disabled
-- it refuses; enabled it loads and defines the data.
local savedGuid = rawget(_G, "UnitGUID")
UnitGUID = function(unit) if unit == "player" then return "Player-1-0000A11E" end end
local saved = {}
for _, k in ipairs({ "GetAddOnInfo", "IsAddOnLoadOnDemand", "IsAddOnLoaded", "GetAddOnEnableState",
    "DisableAddOn", "EnableAddOn", "LoadAddOn" }) do saved[k] = C_AddOns[k] end
local pack = { enabled = 2, loaded = false }
C_AddOns.GetAddOnInfo = function(name)
    if name == "ParsePartout_Armory" then return name, "Armurerie", "", true, "DEMAND_LOADED", "INSECURE" end
    return nil, nil, nil, false, "MISSING"
end
C_AddOns.IsAddOnLoadOnDemand = function(name) return name == "ParsePartout_Armory" end
C_AddOns.IsAddOnLoaded = function(name)
    if name == "ParsePartout_Armory" then return pack.loaded, pack.loaded end
    return saved.IsAddOnLoaded(name)
end
-- Like the client (run #855), a per-character change takes the GUID: a name changes nothing.
local function isMe(who) return who ~= nil and who == UnitGUID("player") end
C_AddOns.GetAddOnEnableState = function() return pack.enabled end
C_AddOns.DisableAddOn = function(_, who) if isMe(who) then pack.enabled = 0 end end
C_AddOns.EnableAddOn = function(_, who) if isMe(who) then pack.enabled = 2 end end
pack.loads = 0
C_AddOns.LoadAddOn = function(name)
    pack.loads = pack.loads + 1
    if name ~= "ParsePartout_Armory" then return false, "MISSING" end
    if pack.enabled == 0 then return false, "DISABLED" end
    pack.loaded = true
    ParsePartoutArmoryData = { format = 1, built = 0, guild = 0, chars = {
        [900001] = { p = { { 171, 300, 300, { 2330, 2332 } }, { 185, 1, 75, { 2538 } } }, a = 1 },
        [900002] = { p = {}, a = 1 } } }
    return true, nil
end
debugprofilestop = rawget(_G, "debugprofilestop") or function() return 0 end

local okB, before = Ar.before()
check(okB, "before any load: found, load on demand, not loaded")
eq(before.reason, "DEMAND_LOADED", "  GetAddOnInfo's reason is kept")
local okM, loadedM, reasonM = Ar.loadMissing()
check(okM and loadedM == false, "a missing name doesn't load")
eq(reasonM, "MISSING", "  and its reason is kept")
local realLoad = C_AddOns.LoadAddOn
C_AddOns.LoadAddOn = function() return true, nil end
check(not Ar.loadMissing(), "  a client that says it loaded a missing name fails the step")
C_AddOns.LoadAddOn = function() error("no such API") end
check(not Ar.loadMissing(), "  a LoadAddOn that throws isn't a refusal")
eq(Ar.obs().missing.ok, false, "  and the step's check sees the call failed")
C_AddOns.LoadAddOn = realLoad
local okD, loadedD, reasonD = Ar.loadDisabled()
check(okD, "the pack disabled: the load is refused")
eq(reasonD, "DISABLED", "  for its reason")
eq(pack.enabled, 2, "  and the pack is enabled again")
check(rawget(_G, "ParsePartoutArmoryData") == nil, "  no data was defined")
local realDisable, realEnable = C_AddOns.DisableAddOn, C_AddOns.EnableAddOn
C_AddOns.DisableAddOn = function() end
local loadsBefore = pack.loads
check(not Ar.loadDisabled(), "  a pack that never got disabled isn't a measurement")
eq(Ar.obs().disabled.valid, false, "  and the step's check sees it")
eq(pack.loads, loadsBefore, "  and no load is asked, so the next step's load stays the first (run #855)")
check(not pack.loaded, "  nothing loaded")
C_AddOns.DisableAddOn, C_AddOns.EnableAddOn = realDisable, function() end
check(not Ar.loadDisabled(), "  nor one left disabled afterwards")
C_AddOns.LoadAddOn = function() error("no such API") end
C_AddOns.EnableAddOn = realEnable
check(not Ar.loadDisabled(), "  nor one whose LoadAddOn throws")
C_AddOns.LoadAddOn, pack.enabled = realLoad, 2
WoW.combat = true
local okC, whyC = Ar.loadPack()
eq(okC, nil, "in combat the load isn't tried")
eq(whyC, "in combat", "  and says why")
check(not pack.loaded, "  nothing loaded")
WoW.combat = false
local okL, load = Ar.loadPack()
check(okL, "out of combat the pack loads")
eq(load.chars, 2, "  its characters are counted")
eq(load.recipes, 3, "  and its recipes")
eq(PartoutProbeDB.armory.load.chars, 2, "  saved for the session to read")
eq(load.fresh, true, "  a first load")
local okL2, load2 = Ar.loadPack()
check(not okL2, "a second load isn't a measurement of the load (run #855 timed one)")
eq(load2.fresh, false, "  and says so")

-- Both procedures start with the four load steps, then their own.
local def = Ar.withLoadSteps({ title = "t", rev = 9, { text = "own 1" }, { text = "own 2" } })
eq(#def, 6, "the load steps come first, then the procedure's own")
eq(def[5].text, "own 1", "  in order")
eq(def[6].text, "own 2", "  all of them")
eq(def.rev, 9, "  its fields kept")

-- The portraits and the tooltip are judged in game (screenshots); here they
-- only run without an error, and the tooltip's clearing is counted.
check(Ar.showBoard(), "the portrait board shows")
WoW.advance(2)
eq(#Ar.CANDIDATES, 6, "  six candidates, the missing file included")
check(PartoutProbeDB.armory.portraits.t64 ~= nil, "  and the client's word on each is saved a second later")
check(Ar.showTip("inside"), "the tooltip with its portrait inside shows")
check(Ar.showTip("beside"), "  and beside")
Ar.hideTip()
local okT, cleared = Ar.clearedTest()
check(cleared["ClearLines"] ~= nil and cleared["Hide"] ~= nil, "what clears the tooltip is tried three ways")
eq(okT, cleared["SetOwner (a new owner)"].fired > 0, "  the step passes only when a new owner fires OnTooltipCleared")

-- Profession names and the player's own character, from the club and skills.
C_TradeSkillUI = rawget(_G, "C_TradeSkillUI") or {}
local savedName = C_TradeSkillUI.GetTradeSkillDisplayName
C_TradeSkillUI.GetTradeSkillDisplayName = function(id) return id ~= 393 and ("métier " .. id) or "" end
local okN, detailN = Ar.readNames()
check(not okN, "a SkillLine without a name fails the names check")
eq(detailN, "11 of 12 named", "  and says how many have one")
eq(PartoutProbeDB.armory.names.names[171], "métier 171", "  the names are saved with the locale")
C_TradeSkillUI.GetTradeSkillDisplayName = savedName

WoW.guild.members[1].prof1 = { 171, "Alchimie" }
local okO, own = Ar.readOwn()
check(okO, "the player's own Armory id is read")
eq(own.armoryId, 41246, "  from its GUID")
eq(own.club[1].id, 171, "  and its first profession's id from its own club row")
eq(own.profs, 1, "  one profession to compare with the Armory's")
WoW.guild.members[1].prof1 = nil
local okNP, noProf = Ar.readOwn()
check(not okNP, "  an id without a club profession leaves nothing to compare: the step fails")
eq(noProf.profs, 0, "  and says none was read")
UnitGUID = savedGuid
for k, fn in pairs(saved) do C_AddOns[k] = fn end
ParsePartoutArmoryData = nil
newLog()

-- comptes (#5): the owner's characters on both accounts, what the account and
-- Battle.net APIs say of them, and nothing about anyone else but counts.
do
    local Co = P.comptes
    local saved = { ai = rawget(_G, "C_AccountInfo"), bn = rawget(_G, "C_BattleNet"), info = rawget(_G, "BNGetInfo"),
                    prof = rawget(_G, "debugprofilestop") }
    local TAG = "Ownertag#4242"
    local OTHER_TAG = "Strangertag#77"
    -- Aline (this account, logged in), Carl (a guildmate), and two invented
    -- characters: Hugo Vertpré (the owner's other account, online) and Inès
    -- Roucas (the other account, offline).
    table.insert(WoW.guild.members, { name = "Hugo Vertpré", rank = 3, level = 30, class = "PRIEST", online = true, guid = "Player-1-0000B0B0" })
    table.insert(WoW.guild.members, { name = "Inès Roucas", rank = 3, level = 12, class = "ROGUE", online = false, guid = "Player-1-0000C0C0" })
    local mine = { ["Player-1-0000A11E"] = true, ["Player-1-0000B0B0"] = true, ["Player-1-0000C0C0"] = true }
    C_AccountInfo = { IsGUIDRelatedToLocalAccount = function(g) return mine[g] == true end }
    local accounts = {
        ["Player-1-0000A11E"] = { battleTag = TAG, bnetAccountID = 1, gameAccountInfo = { playerGuid = "Player-1-0000A11E", isOnline = true } },
        ["Player-1-0000B0B0"] = { battleTag = TAG, bnetAccountID = 1, gameAccountInfo = { playerGuid = "Player-1-0000B0B0", isOnline = true } },
        -- Inès, offline: Battle.net still answers, its game account without a playerGuid.
        ["Player-1-0000C0C0"] = { battleTag = TAG, bnetAccountID = 1, gameAccountInfo = { isOnline = false } },
        ["Player-1-0000CA41"] = { battleTag = OTHER_TAG, bnetAccountID = 9, gameAccountInfo = { playerGuid = "Player-1-0000CA41", isOnline = true } },
    }
    C_BattleNet = { GetAccountInfoByGUID = function(g) return accounts[g] end }
    BNGetInfo = function() return nil, TAG, nil, "", false, false, true end
    local clock = 0
    debugprofilestop = function() clock = clock + 0.01; return clock end
    newLog()

    SlashCmdList.FOREVERPROBE("partout moi Hugo Vertpré, inès roucas")
    eq(#Co.db().other, 2, "moi saves the owner's other-account names")
    local okSetup, whySetup = Co.setupCheck()
    check(okSetup, "the setup passes when every declared name is one roster row")
    SlashCmdList.FOREVERPROBE("partout moi Hugo Vertpré, Inès Rouca")
    okSetup, whySetup = Co.setupCheck()
    check(not okSetup and whySetup:find("Inès Rouca (not on the roster)", 1, true), "  a mistyped name fails it, and is named")
    SlashCmdList.FOREVERPROBE("partout moi Hugo Vertpré, inès roucas")
    local held, heldOwn = WoW.guild.members, {}
    for k, v in pairs(Co.db().own) do heldOwn[k] = v end
    WoW.guild.members = {}   -- (the stub's player GUID then is a default one, recorded: put back)
    okSetup, whySetup = Co.setupCheck()
    WoW.guild.members = held
    Co.db().own = heldOwn
    check(not okSetup and whySetup:find("isn't complete", 1, true), "  so does a roster not complete yet")
    local s = Co.scan("test")
    check(s ~= nil, "a scan runs")
    eq(#s.chars, 3, "  the owner's three characters on the roster are reported")
    local by = {}
    for _, c in ipairs(s.chars) do by[c.name] = c end
    eq(by["Aline Dubois"].kind, "self", "  the logged-in one is self")
    eq(by["Hugo Vertpré"].kind, "other", "  a declared name is the other account's, case aside")
    eq(by["Inès Roucas"].kind, "other", "  matched case-insensitively")
    eq(by["Hugo Vertpré"].related, "true", "  the account predicate's answer is kept per owner character")
    eq(by["Hugo Vertpré"].tagEqual, true, "  an online other-account character: its BattleTag equals ours")
    eq(by["Hugo Vertpré"].idEqual, true, "  and its account id")
    eq(by["Hugo Vertpré"].playerGuid, "match", "  and the game account names that GUID")
    eq(by["Inès Roucas"].online, false, "an offline owner character")
    eq(by["Inès Roucas"].bnet, "answer", "  is asked of Battle.net all the same (A2: after a logout or a switch)")
    eq(by["Inès Roucas"].tagEqual, true, "  its answer compared")
    eq(by["Inès Roucas"].playerGuid, "absent", "  a game account without playerGuid says absent, not a mismatch")
    eq(by["Aline Dubois"].playerGuid, "match", "  the logged-in one's matches")
    accounts["Player-1-0000C0C0"].gameAccountInfo.playerGuid = "Player-1-0000B0B0"
    local sm = Co.scan("mismatch")
    for _, c in ipairs(sm.chars) do by[c.name] = c end
    eq(by["Inès Roucas"].playerGuid, "mismatch", "  another character's GUID is a mismatch")
    accounts["Player-1-0000C0C0"].gameAccountInfo.playerGuid = WoW.MarkSecret("Player-1-0000C0C0-secret", "guid")
    sm = Co.scan("secret")
    for _, c in ipairs(sm.chars) do by[c.name] = c end
    eq(by["Inès Roucas"].playerGuid, "<secret>", "  a secret one is said secret")
    accounts["Player-1-0000C0C0"].gameAccountInfo.playerGuid = nil

    -- An early scan, before the roster: the owner characters found before are still asked.
    local members = WoW.guild.members
    WoW.guild.members = {}
    local se = Co.scan("early")
    local meEarly = UnitGUID("player")
    WoW.guild.members = members
    eq(se.complete, false, "an early scan sees no roster")
    local early = {}
    for _, c in ipairs(se.chars) do early[c.name] = c end
    check(early["Hugo Vertpré"] and early["Inès Roucas"], "  the other account's characters found earlier are carried")
    eq(early["Hugo Vertpré"].onRoster, false, "  and said not on this roster")
    eq(early["Hugo Vertpré"].related, "true", "  the account predicate still asked")
    eq(early["Hugo Vertpré"].bnet, "answer", "  Battle.net too")
    local selfSeen
    for _, c in ipairs(se.chars) do if c.kind == "self" then selfSeen = c end end
    -- (The stub's player GUID comes from its roster: here the empty one's default.)
    check(selfSeen and selfSeen.guid == meEarly and selfSeen.related ~= "absent", "  the logged-in character as well")
    eq(se.others.n, 0, "  and nobody else")
    eq(s.others.n, 1, "everyone else is counted")
    eq(s.others.related.f, 1, "  the guildmate: the predicate said false")
    eq(s.others.bnetInfo, 1, "  a Battle.net answer for him is counted")
    eq(s.others.tagEqual, 0, "  but his BattleTag isn't ours")
    eq(s.myTag, "str13", "BNGetInfo's BattleTag is kept as a shape")
    -- Nothing names the guildmate, nor any BattleTag, in the log or the saved table.
    local function dump(v, seen)
        seen = seen or {}
        if type(v) ~= "table" then return tostring(v) end
        if seen[v] then return "" end
        seen[v] = true
        local out = {}
        for k, x in pairs(v) do out[#out + 1] = tostring(k) .. "=" .. dump(x, seen) end
        return table.concat(out, ",")
    end
    local saved_ = dump(PartoutProbeDB.comptes)
    local log_ = newLog()
    for _, text in ipairs({ saved_, log_ }) do
        check(not text:find(TAG, 1, true), "no BattleTag of ours is saved or logged")
        check(not text:find(OTHER_TAG, 1, true), "  nor the guildmate's")
        check(not text:find("Carl", 1, true), "  nor the guildmate's name")
        check(not text:find("0000CA41", 1, true), "  nor his GUID")
    end
    WoW.combat = true
    local sc, why = Co.scan("combat")
    eq(sc, nil, "in combat nothing is scanned")
    check(why:find("in combat", 1, true), "  and it says why")
    WoW.combat = false
    local out = Co.cost()
    check(type(out.related) == "table" and out.related[10] ~= nil, "the cost is measured per batch size")
    check(type(out.bnet) == "table", "  for Battle.net too")
    C_AccountInfo = nil
    local s2 = Co.scan("no predicate")
    eq(s2.relatedCost, "absent", "a client without the predicate says so")

    -- Mains in chat (#63): counts only, by chat type and context.
    ERR_FRIEND_ONLINE_SS = "|Hplayer:%s|h[%s]|h has come online."
    ERR_FRIEND_OFFLINE_S = "%s has gone offline."
    local function chat(event, text, sender, guid)
        WoW.fire(event, text, sender, "", "", "", "", 0, 0, "", 0, 1, guid)
    end
    -- Before the roster is complete, the roster verdict is unknown, never a miss.
    WoW.guild.members = {}
    chat("CHAT_MSG_GUILD", "tôt", "Carl Martin", "Player-1-0000CA41")
    chat("CHAT_MSG_SYSTEM", "Carl Martin has gone offline.", "", "")
    WoW.guild.members = members
    WoW.advance(6)
    chat("CHAT_MSG_GUILD", "salut", "Carl Martin", "Player-1-0000CA41")
    chat("CHAT_MSG_GUILD", "re", "Zed Inconnu", "Player-1-0000FFFF")
    chat("CHAT_MSG_GUILD", "ok", "Carl Martin", WoW.MarkSecret("Player-1-0000CA41-secret", "guid"))
    WoW.combat = true
    chat("CHAT_MSG_PARTY", "pull", "Carl Martin", "")
    WoW.combat = false
    chat("CHAT_MSG_SYSTEM", "|Hplayer:Carl Martin|h[Carl Martin]|h has come online.", "", "")
    chat("CHAT_MSG_SYSTEM", "Carl Martin has gone offline.", "", "")
    chat("CHAT_MSG_SYSTEM", "You are now AFK.", "", "")
    -- A member who joins: the roster update makes the next line read a fresh roster.
    table.insert(WoW.guild.members, { name = "Noé Arcand", rank = 5, level = 5, class = "WARRIOR", online = true, guid = "Player-1-0000D0D0" })
    WoW.fire("GUILD_ROSTER_UPDATE")
    chat("CHAT_MSG_OFFICER", "bonjour", "Noé Arcand", "Player-1-0000D0D0")
    table.remove(WoW.guild.members)
    local ch = PartoutProbeDB.comptes.chat
    eq(ch.CHAT_MSG_OFFICER.outside.guidOnRoster, 1, "a member who just joined is on the roster after its update")
    eq(ch.CHAT_MSG_GUILD.outside.guidRosterUnknown, 1, "a line heard before the roster is complete: unknown")
    eq(ch.ERR_FRIEND_OFFLINE_S.outside.nameRosterUnknown, 1, "  an offline line too")
    eq(ch.CHAT_MSG_GUILD.outside.n, 4, "guild lines are counted by context")
    eq(ch.CHAT_MSG_GUILD.outside.guidOnRoster, 1, "  a plain GUID on the roster")
    eq(ch.CHAT_MSG_GUILD.outside.guidOffRoster, 1, "  one that isn't")
    eq(ch.CHAT_MSG_GUILD.outside.guidSecret, 1, "  a secret one, never compared")
    eq(ch.CHAT_MSG_PARTY["combat outside"].guidNone, 1, "a party line in combat, no GUID")
    eq(ch.ERR_FRIEND_ONLINE_SS.outside.playerLink, 1, "the online line carries a player link")
    eq(ch.ERR_FRIEND_ONLINE_SS.outside.nameOneMember, 1, "  its name is one roster member")
    eq(ch.ERR_FRIEND_OFFLINE_S.outside.nameOneMember, 1, "the offline line's name too")
    eq(ch.ERR_FRIEND_OFFLINE_S.outside.guidNone, 2, "  without a GUID")
    local chatSaved = dump(ch)
    check(not chatSaved:find("Carl", 1, true) and not chatSaved:find("salut", 1, true) and not chatSaved:find("CA41", 1, true)
        and not chatSaved:find("tôt", 1, true),
        "no name, text or GUID of a chat line is saved")
    check(not newLog():find("Carl", 1, true), "  nor logged")
    ERR_FRIEND_ONLINE_SS, ERR_FRIEND_OFFLINE_S = nil, nil

    -- The procedure through its panel: a failed setup saves no sample, even
    -- when Done is pressed on it; a good one goes on by itself.
    C_AccountInfo = { IsGUIDRelatedToLocalAccount = function(g) return mine[g] == true end }
    local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
    local Driver = dofile(root .. "/testing/StepsDriver.lua")
    local d = Driver.new({ advance = WoW.advance })
    local Module = ForeverProbe.modules.PartoutProbe
    PartoutProbeDB.comptes.samples = {}
    SlashCmdList.FOREVERPROBE("partout moi Hugo Vertpré, Inès Rouca")
    d:Start(Module, "comptes")
    d:Advance(3)
    eq(d:At(), 1, "a mistyped name holds the procedure on step 1")
    local v = d:View()
    check(tostring(v.status):find("Inès Rouca", 1, true) or tostring(v.body):find("Inès Rouca", 1, true),
        "  and the panel names it")
    d:Press("Done")
    eq(d:Result(1).check, "FAIL", "Done on a failed setup: step 1 fails")
    eq(d:Result(2).check, "FAIL", "  and the scan after it refuses")
    check(tostring(d:Result(2).checkDetail):find("/fp steps stop", 1, true), "  saying to stop and start again (Back doesn't poll a wait step)")
    eq(PartoutProbeDB.comptes.samples["both online"], nil, "  saving no sample")
    SlashCmdList.FOREVERPROBE("steps stop")
    SlashCmdList.FOREVERPROBE("partout moi Hugo Vertpré, Inès Roucas")
    d:Start(Module, "comptes")
    d:Advance(2)
    eq(d:Result(1).check, "PASS", "every name found: step 1 goes on by itself")
    eq(d:Result(2).check, "PASS", "  and the first scan runs")
    check(PartoutProbeDB.comptes.samples["both online"] ~= nil, "  its sample saved")
    SlashCmdList.FOREVERPROBE("steps stop")
    -- A new run skipping step 1 at once: the last run's pass doesn't carry over.
    PartoutProbeDB.comptes.samples = {}
    Co.db().other = { "Personne Ici" }
    d:Start(Module, "comptes")
    d:Press("Skip")
    eq(d:Result(2).check, "FAIL", "a new run's step 1 skipped: the scan refuses")
    eq(PartoutProbeDB.comptes.samples["both online"], nil, "  saving no sample")
    SlashCmdList.FOREVERPROBE("steps stop")

    table.remove(WoW.guild.members)
    table.remove(WoW.guild.members)
    C_AccountInfo, C_BattleNet, BNGetInfo, debugprofilestop = saved.ai, saved.bn, saved.info, saved.prof
    PartoutProbeDB.comptes = nil
    newLog()
end

-- The procedures are defined.
SlashCmdList.FOREVERPROBE("steps")
local listed = { owner = false, officer = false, annuaire = false, finder = false, onglet = false, groupes = false,
    instance = false, couverture = false, lister = false, armurerie = false, chargement = false, publier = false,
    comptes = false }
for _, l in ipairs(FP.lines) do
    for name in pairs(listed) do
        if l.text:find("partout " .. name .. "%f[^%w]") then listed[name] = true end   -- the whole name
    end
end
check(listed.owner, "the owner procedure is listed")
check(listed.officer, "the officer procedure is listed")
check(listed.annuaire, "the annuaire procedure is listed")
for _, name in ipairs({ "finder", "onglet", "couverture", "lister", "groupes", "instance" }) do
    check(listed[name], "the " .. name .. " procedure is listed (#6)")
end
check(listed.armurerie, "the armurerie procedure is listed (#36)")
check(listed.publier, "the publier procedure is listed (#6, the publishing form's states)")
check(listed.comptes, "the comptes procedure is listed (#5, the alts' detection)")

-- Nothing in chat but the deliberate stimulus (none was printed here).
eq(#newChat(), 0, "nothing in chat")

done("test_probe")
