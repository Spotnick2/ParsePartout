-- PartoutProbe's core-invite procedures (Tools/PartoutProbe/Invitations.lua,
-- #107, docs/CORE-INVITE.md section 9): nothing sent where the guild reads,
-- invites only to the named characters, B taken only from its "test"
-- whisper, the timer and event invite paths, the convert from the event, the
-- warning bursts, "inv", the suggestion answered only for the third, the
-- Social window's tab slot, and no name in the log.
-- Runs locally only (ForeverProbe is private; CI skips it).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

WoW.reset({ releaseNames = true })
-- The system lines' globals, set before the probe builds its patterns.
ERR_INVITE_PLAYER_S = "You have invited %s to join your group."
ERR_DECLINE_GROUP_S = "%s declines your group invitation."
ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."

local B, B_GUID = "Odile Vernet", "Player-1-0000B0B0"
local ALT, THIRD, THIRD_GUID = "Remi Castagne", "Lise Arsenault", "Player-1-00003333"
local OTHER = "Jules Tremblay"
table.insert(WoW.guild.members, { name = B, rank = 3, level = 40, class = "PRIEST", online = true, guid = B_GUID })
table.insert(WoW.guild.members, { name = THIRD, rank = 3, level = 40, class = "ROGUE", online = true, guid = THIRD_GUID })
table.insert(WoW.guild.members, { name = OTHER, rank = 3, level = 40, class = "MAGE", online = true, guid = "Player-1-00004444" })

-- What the group stubs don't have: the convert, the suggestions' queue.
local converts, responses = 0, {}
C_PartyInfo.ConvertToRaid = function()
    converts = converts + 1
    if WoW.group then WoW.group.raid = true end
end
LE_INVITE_CONFIRMATION_SUGGEST = 2
local queue = {}
GetNextPendingInviteConfirmation = function() return queue[1] and queue[1].invite end
GetInviteConfirmationInfo = function(invite)
    for _, q in ipairs(queue) do
        if q.invite == invite then return q.type, q.name, q.guid, false, false end
    end
end
RespondToInviteConfirmation = function(invite, accept) responses[#responses + 1] = { invite = invite, accept = accept } end

ParsePartout, ParsePartoutDB = nil, nil
loadAddon()
loadForeverProbe()
local T = loadPartoutProbe()
newChat()
local V = T.invitations
check(V ~= nil, "Invitations.lua loads with the probe (its TOC line)")
local I = V.I

local function whisper(text, sender, guid)
    WoW.fire("CHAT_MSG_WHISPER", text, sender, "", "", sender, "", 0, 0, "", 0, 1, guid or "", 0, false, false, false)
end
local function system(text) WoW.fire("CHAT_MSG_SYSTEM", text) end
local function invites() return #WoW.partyInvites end

-- B: only from a "test" whisper, while armed.
whisper("test", OTHER)
check(I.peer == nil, "unarmed, a \"test\" whisper names nobody")
V.armPeer()
whisper("bonjour", OTHER)
check(I.peer == nil, "armed, another whisper names nobody")
whisper(" Test ", B, B_GUID)
eq(I.peer, B, "armed, B's \"test\" names B")
check(V.peerSet(), "  and the step completes")
whisper("test", OTHER)
eq(I.peer, B, "  a later \"test\" doesn't replace B")

-- Never where the guild reads.
for _, t in ipairs({ "GUILD", "OFFICER", "SAY", "YELL", "CHANNEL", "EMOTE", "INSTANCE_CHAT" }) do
    local ok = V.chat(V.MARK .. " : x", t, nil, "test")
    check(not ok, t .. " is refused")
end
check(not V.chat(V.MARK .. " : x", "WHISPER", OTHER, "test"), "a whisper to anyone but B or the alt is refused")
check(not V.chat(V.MARK .. " : x", "WHISPER", nil, "test"), "a whisper to nobody is refused")
check(not V.chat("salut", "PARTY", nil, "test"), "a line without the probe's mark is refused")
eq(#WoW.sentChat, 0, "  nothing sent")
check(V.chat(V.MARK .. " : x", "PARTY", nil, "test"), "a party line goes")
check(V.chat(V.MARK .. " : x", "WHISPER", B, "test"), "a whisper to B goes")
check(not V.chat(V.MARK .. " : x", "WHISPER", ALT, "test"), "a whisper to the alt before it is named is refused")
-- /fp partout alt and tiers name them, in memory.
SlashCmdList.FOREVERPROBE("partout alt " .. ALT)
SlashCmdList.FOREVERPROBE("partout tiers  " .. THIRD .. " ")
eq(T.state.alt, ALT, "/fp partout alt names the alt")
eq(T.state.third, THIRD, "/fp partout tiers names the third")
check(V.chat(V.MARK .. " : x", "WHISPER", ALT, "test"), "a whisper to the alt then goes")
for _, m in ipairs(WoW.sentChat) do
    check(m.chatType == "PARTY" or m.chatType == "WHISPER", "  every line sent is PARTY or WHISPER")
end
WoW.sentChat = {}

-- Invites only to B, the alt, the third, the made-up name.
check(not V.invite(OTHER, "x", "test"), "an invite to anyone else is refused")
eq(invites(), 0, "  none sent")
check(V.invite(T.state.alt, "x", "test") and V.invite(THIRD, "y", "test"), "the alt and the third can be invited")
WoW.partyInvites = {}

-- M1: the timer path; M2: the convert from the event.
check(V.timerInvite(), "the timer starts")
WoW.advance(V.TIMER - 0.5)
eq(invites(), 0, "no invite before the timer")
WoW.advance(0.5)
eq(WoW.partyInvites[1], B, "the invite to B from the timer")
system(string.format(ERR_INVITE_PLAYER_S, B))
local fin, detail = V.collected("timer")()
check(not fin, "the collection waits")
WoW.advance(V.COLLECT)
fin, detail = V.collected("timer")()
check(fin, "then completes")
check(detail:find("[ERR_INVITE_PLAYER_S] B [2 words]", 1, true) ~= nil, "  the line as its global, B as a label")
WoW.fire("GROUP_ROSTER_UPDATE")
eq(converts, 0, "no convert before B is in the group")
WoW.group = { raid = false, leader = true, units = { { guid = B_GUID, name = B } } }
WoW.fire("GROUP_ROSTER_UPDATE")
eq(converts, 1, "B's join converts, from the event")
WoW.fire("GROUP_ROSTER_UPDATE")
eq(converts, 1, "  once")
check(V.convertCheck(), "the convert's verdict: a raid")
eq(I.convert.how, "GROUP_ROSTER_UPDATE", "  from the event")

-- M1: the event path, on B's leaving (never before B was there).
local kept = WoW.group
WoW.group = nil
V.armReinvite()
WoW.partyInvites = {}
WoW.fire("GROUP_ROSTER_UPDATE")
eq(invites(), 0, "armed before B joined: a roster update without B invites nobody")
WoW.group = kept
V.armReinvite()
WoW.partyInvites = {}
WoW.fire("GROUP_ROSTER_UPDATE")
eq(invites(), 0, "B still here: no invite")
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")
eq(WoW.partyInvites[1], B, "B gone: invited from the event")
WoW.fire("GROUP_ROSTER_UPDATE")
eq(invites(), 1, "  once")

-- M3: the warnings.
WoW.sentChat = {}
check(V.warnClick(), "one click warns")
eq(#WoW.sentChat, V.BURST + 1, "  a party line and " .. V.BURST .. " whispers")
eq(WoW.sentChat[1].chatType, "PARTY", "  the party line first")
for i = 2, #WoW.sentChat do eq(WoW.sentChat[i].target, B, "  whisper " .. (i - 1) .. " to B") end
check(not V.burstVerdict("click")(), "the verdict wants the whispers to leave")
for _ = 1, V.BURST do WoW.fire("CHAT_MSG_WHISPER_INFORM", "x", B) end
check(V.burstVerdict("click")(), "  all " .. V.BURST .. " left")
WoW.sentChat = {}
V.warnTimer()
eq(#WoW.sentChat, 0, "the paced burst sends nothing at once")
WoW.advance(V.PACE * (V.BURST + 2))
eq(#WoW.sentChat, V.BURST + 1, "  then all of it")

-- On B: our marked lines counted, anyone else's ignored.
whisper(V.MARK .. " : avertissement 3/10 (clic)", "Aline Dubois")
eq(I.received["whisper clic"], 1, "a marked warning is counted")
whisper("rendez-vous ce soir", "Aline Dubois")
eq(I.received.whisper, nil, "  another whisper isn't")

-- M6: inv.
check(V.isInv("inv") and V.isInv(" INV ") and not V.isInv("invite") and not V.isInv("inv stp"), "inv, the whole word")
I.peer = ALT
table.insert(WoW.guild.members, { name = ALT, rank = 3, level = 20, class = "MAGE", online = true, guid = "Player-1-0000A17A" })
V.armInv("alt")()
WoW.partyInvites = {}
whisper("inv", OTHER, "Player-1-00004444")
eq(invites(), 0, "another guildmate's inv isn't taken")
whisper("invite moi", ALT, "Player-1-0000A17A")
eq(invites(), 0, "not the whole word: no invite")
check(I.inv.result and I.inv.result.word == false, "  but recorded")
V.armInv("alt")()
whisper("inv", ALT, "Player-1-0000A17A")
eq(WoW.partyInvites[1], ALT, "the peer's inv: invited from the handler")
check(I.inv.result.resolved, "  its GUID resolves to the sender's roster row")
WoW.advance(3)
check(V.invCheck("alt")(), "  the step passes")
whisper("inv", ALT, "Player-1-0000A17A")
eq(invites(), 1, "  disarmed after one")
V.armInv("main")()
whisper("inv", ALT, WoW.MarkSecret("Player-1-0000A17A-x", "guid"))
check(I.inv.result.guid == "<secret>" and not I.inv.result.resolved, "a secret GUID is shown so, never resolved")

-- M7: a suggestion answered only when armed, a SUGGEST, for the third.
local function confirmation(id, type_, guid)
    queue = { { invite = id, type = type_, name = THIRD, guid = guid } }
    WoW.fire("GROUP_INVITE_CONFIRMATION")
end
V.markConfirmations()
confirmation(11, LE_INVITE_CONFIRMATION_SUGGEST, THIRD_GUID)
eq(#responses, 0, "unarmed: Blizzard's popup decides")
check(V.confirmations(1)(), "  the confirmation is recorded")
V.armAuto()
confirmation(12, 1, THIRD_GUID)
eq(#responses, 0, "armed, not a suggestion: not answered")
confirmation(13, LE_INVITE_CONFIRMATION_SUGGEST, "Player-1-00004444")
eq(#responses, 0, "armed, another character: not answered")
confirmation(14, LE_INVITE_CONFIRMATION_SUGGEST, THIRD_GUID)
eq(#responses, 1, "armed, the third's suggestion: answered")
eq(responses[1].invite, 14, "  the queue's head")
check(responses[1].accept == true, "  accepted")

-- M5: the tab's slot under n pooled tabs (SocialUI.lua: -122, then 3 px apart).
eq(V.slotY(0, 40), -122, "under no tab: the first slot")
eq(V.slotY(6, 40), -122 - 6 * 43, "under six 40 px tabs")

-- No name in the log.
local log = table.concat(PartoutProbeDB.log, "\n")
for _, n in ipairs({ "Odile", "Vernet", "Remi", "Castagne", "Lise", "Arsenault", "Jules", "rendez%-vous" }) do
    check(not log:find(n), "the log never holds " .. n)
end
check(not log:find("RegisterEvent.-ERROR") and not log:find("unknown event"), "every event registered")

done("test_probe_invitations")
