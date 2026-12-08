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
ERR_FRIEND_OFFLINE_S = "%s has gone offline."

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
local keepAnswered = false  -- a client that leaves an answered confirmation at the head
RespondToInviteConfirmation = function(invite, accept)
    responses[#responses + 1] = { invite = invite, accept = accept }
    if keepAnswered then return end
    for i, q in ipairs(queue) do if q.invite == invite then table.remove(queue, i); break end end
end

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

-- The offline alt (run #676 named B's own character): not B, not online.
local savedPeer = I.peer
check(V.hasAlt(), "the offline alt: named, offline")
I.peer = T.state.alt
check(not V.hasAlt(), "  the alt that is B: refused")
I.peer = savedPeer
table.insert(WoW.guild.members, { name = ALT, rank = 3, level = 20, class = "MAGE", online = true, guid = "Player-1-0000A17A" })
check(not V.hasAlt(), "  the alt online in the roster: refused")
WoW.guild.members[#WoW.guild.members].online = false
check(V.hasAlt(), "  offline in the roster: kept")
table.remove(WoW.guild.members)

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
responses = {}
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

-- M7's queue (Codex, #110): C's held until D's is queued behind it, then
-- answered; D's must be what is left at the head.
local D_GUID = "Player-1-0000D0D0"
local function queued(...)
    queue = { ... }
    WoW.fire("GROUP_INVITE_CONFIRMATION")
end
local C21 = { invite = 21, type = LE_INVITE_CONFIRMATION_SUGGEST, name = THIRD, guid = THIRD_GUID }
local D22 = { invite = 22, type = LE_INVITE_CONFIRMATION_SUGGEST, name = "x", guid = D_GUID }
responses = {}
V.armQueue()
queued(C21)
eq(#responses, 0, "the queue test: C's alone is held, not answered")
check(not V.queueDone(), "  the step waits for D's")
queued(C21, D22)
eq(#responses, 1, "D's queued behind: C's answered")
eq(responses[1].invite, 21, "  C's, the head")
check(V.queueDone(), "  the step completes")
check(V.queueCheck(), "  D's left at the head: the queue kept")
queued(D22)
eq(#responses, 1, "  D's is never answered")
-- A client that answered C's but kept it at the head: not a kept queue.
keepAnswered, responses = true, {}
V.armQueue()
queued(C21)
queued(C21, D22)
check(not V.queueCheck(), "C's still the head after its answer: not verified")
eq(I.auto.queue.why, "C's still the head after its answer", "  said so")
keepAnswered = false
-- Only D's after C's was already gone (answered on an empty queue): never answered, never verified.
responses = {}
V.armQueue()
queued(D22)
check(not V.queueDone() and #responses == 0, "D's alone: nothing held, nothing answered")
-- A failed answer ends it, negative, whatever the head is after.
local respond = RespondToInviteConfirmation
RespondToInviteConfirmation = function() error("refused") end
V.armQueue()
queued(C21)
queued(C21, D22)
check(V.queueDone() and not V.queueCheck(), "C's answer failed: ended, not verified")
eq(I.auto.queue.why, "answer failed", "  said so")
RespondToInviteConfirmation = respond
queued(C21, D22)
eq(I.auto.queue.why, "answer failed", "  a later event never retries it")
-- An unreadable head after the answer: inconclusive, ended.
V.armQueue()
queued(C21)
local info = GetInviteConfirmationInfo
local answeredOnce = false
RespondToInviteConfirmation = function(...)
    respond(...)
    answeredOnce = true
end
GetInviteConfirmationInfo = function(invite)
    if answeredOnce then error("unreadable") end
    return info(invite)
end
queued(C21, D22)
check(V.queueDone() and not V.queueCheck(), "the head unreadable after C's answer: ended, not verified")
check(I.auto.queue.verified == nil and I.auto.queue.why:find("inconclusive", 1, true) ~= nil, "  inconclusive")
GetInviteConfirmationInfo, RespondToInviteConfirmation = info, respond
-- Back sets the queue test aside.
V.armQueue()
queued(C21)
queued(C21, D22)
check(V.queueCheck(), "a verified queue test")
V.abandon("back")
check(not V.queueCheck() and not V.queueDone(), "  set aside by Back")

-- Stop or Back ends what is armed and what is pending (Codex, #110).
local P = V.procedures
local function leaveBy(proc, how) P[proc][2].leave(how) end
-- The setup step owns the wait for "test": a timeout ends it.
V.armPeer()
P.invitations[1].leave("timeout")
whisper("test", OTHER)
check(I.peer == nil, "the setup step timed out: a later \"test\" names nobody")
I.peer = B
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.partyInvites = {}
V.timerInvite()
leaveBy("invitations", "done")
WoW.advance(V.TIMER)
eq(invites(), 1, "a step left normally keeps the timer's invite")
WoW.partyInvites = {}
V.timerInvite()
leaveBy("invitations", "back")
WoW.advance(V.TIMER)
eq(invites(), 0, "Back: the timer's invite never goes")
check(not I.convert.armed, "  and the convert is disarmed")
WoW.sentChat = {}
V.warnTimer()
leaveBy("avertir", "stopped")
WoW.advance(V.PACE * (V.BURST + 2))
eq(#WoW.sentChat, 0, "Stop: the paced warnings never go")
V.armInv("alt")()
P.inv[3].leave("stopped")  -- a step after the inv one: only the abandon disarms
whisper("inv", B, B_GUID)
eq(invites(), 0, "Stop: B's later \"inv\" invites nobody")
V.armInv("alt")()
P.inv[2].leave("timeout")
whisper("inv", B, B_GUID)
eq(invites(), 0, "the inv step timed out: disarmed too")
WoW.group = { raid = false, leader = true, units = { { guid = B_GUID, name = B } } }
WoW.fire("GROUP_ROSTER_UPDATE")
V.armReinvite()
leaveBy("invitations", "stopped")
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")
eq(invites(), 0, "Stop: B's leaving after it invites nobody")
responses = {}
V.armAuto()
leaveBy("suggestions", "back")
queued(C21)
eq(#responses, 0, "Back: the auto-answer is off")
local d0 = #WoW.partyInvites
V.suggestTimer()
leaveBy("suggerer", "stopped")
WoW.advance(V.TIMER)
eq(#WoW.partyInvites, d0, "Stop: B's timed suggestion never goes")
-- Every step of every procedure ends them on Stop.
local every = true
for name, def in pairs(P) do
    for i, st in ipairs(def) do
        if type(st.leave) ~= "function" then every = false; print("no leave: " .. name .. " " .. i) end
    end
end
check(every, "every step of the six procedures has the leave")
-- M7 without a third character (the owner, 2026-12-08): the steps that need
-- C are passed over, their own `when` never asked; B's rights still read.
local savedThird, asked = T.state.third, false
T.state.third = nil
local function passed(def, from, to)
    local all = true
    for i = from, to do
        if type(def[i].when) ~= "function" or def[i].when() then all = false; print("not passed: " .. i) end
    end
    return all
end
check(passed(P.suggestions, 7, 15), "no C: suggestions' C steps passed over")
check(passed(P.suggerer, 2, 5), "  and suggerer's")
for i = 16, #P.suggestions do
    check(P.suggestions[i].when == nil, "  suggestions' step " .. i .. " (the convert, B's rights) still runs")
end
for i = 6, #P.suggerer do
    check(P.suggerer[i].when == nil, "  suggerer's step " .. i .. " still runs")
end
check(P.suggestions[2].wait and not P.suggestions[2].when, "  the third's step: a wait the owner skips")
eq(P.suggestions[1].wait, P.invitations[1].wait, "  B's \"test\" its own step, as in invitations")
check(not V.withThird(function() asked = true; return true end)(), "  no C: false")
check(not asked, "  the step's own when not asked")
T.state.third = savedThird
check(V.withThird(function() asked = true; return true end)(), "a C named: the step's own when decides")
check(asked, "  asked")

-- M1: each path recorded; B absent after one gets a click invite, and the
-- grouped M4 case needs B in the group (Codex, #110).
local steps1 = P.invitations
local function stepWith(text)
    for _, st in ipairs(steps1) do if st.text and st.text:find(text, 1, true) then return st end end
end
local fbTimer = stepWith("B didn't join from the timer's invite")
local fbEvent = stepWith("B didn't join from the event's invite")
local already = stepWith("B is already in your group")
check(fbTimer and fbEvent and already, "the fallback invites and the M4 case are there")
V.armPeer()
whisper("test", B, B_GUID)
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")
check(fbTimer.when() and fbEvent.when(), "B absent: the click invite is offered")
check(not already.when(), "  and the \"already in a group\" case is passed over")
WoW.partyInvites = {}
V.timerInvite()
WoW.advance(V.TIMER)
check(not V.m1Check("timer")(), "the timer's invite, B never joined: M1's timer path fails")
WoW.group = { raid = false, leader = true, units = { { guid = B_GUID, name = B } } }
WoW.fire("GROUP_ROSTER_UPDATE")
check(V.m1Check("timer")(), "B joined after it: M1's timer path holds")
check(not fbTimer.when(), "  no click invite then")
check(already.when(), "  and the M4 case runs")
check(not V.m1Check("event")(), "  the event's path isn't taken from the timer's join")

-- M4's outcome (the contract, #110): only the case's terminal line about B,
-- or for the unanswered case B's join after this send; else the whole window.
WoW.partyInvites = {}
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")
V.invite(B, "unanswered", "test")
system(string.format(ERR_INVITE_PLAYER_S, B))
WoW.fire("UI_ERROR_MESSAGE", 0, "Something unrelated.")

system(string.format(ERR_FRIEND_OFFLINE_S, B))
WoW.advance(3)
check(not V.UNANSWERED(), "the invite's own line, an unrelated one and B's friend line don't end it")
system(string.format(ERR_DECLINE_GROUP_S, OTHER))
check(not V.UNANSWERED(), "  nor another player's decline")
system(string.format(ERR_DECLINE_GROUP_S, B))
local okO, detO = V.UNANSWERED()
check(okO and detO:find("ended by B's ERR_DECLINE_GROUP_S", 1, true) ~= nil, "B's decline ends it [" .. tostring(detO) .. "]")
-- The deliberate decline: a friend line about B never ends it.
V.invite(B, "declined", "test")
system(string.format(ERR_FRIEND_OFFLINE_S, B))
check(not V.DECLINED(), "the decline wait: B's friend line doesn't end it")
system(string.format(ERR_DECLINE_GROUP_S, B))
check(V.DECLINED(), "  B's decline does")
-- The unanswered case ended by B's join after this send.
V.invite(B, "unanswered", "test")
WoW.group = { raid = false, leader = true, units = { { guid = B_GUID, name = B } } }
WoW.fire("GROUP_ROSTER_UPDATE")
local okJ, detJ = V.UNANSWERED()
check(okJ and detJ:find("B joined during the unanswered case", 1, true) ~= nil, "B's join ends it [" .. tostring(detJ) .. "]")
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")
-- Silence: the whole window.
V.invite(B, "unanswered", "test")
WoW.advance(239)
check(not V.UNANSWERED(), "no terminal line: it waits")
WoW.advance(1)
local okW, detW = V.UNANSWERED()
check(okW and detW:find("240 s elapsed with no terminal observation", 1, true) ~= nil, "  the whole window, said so")
-- A line in the same frame as the send, before it, isn't after it (line numbers).
V.invite(B, "declined", "test")
check(not V.DECLINED(), "a decline recorded before this send (same time) doesn't count")

-- Evidence is this attempt's only (the contract, #110).
system(string.format(ERR_DECLINE_GROUP_S, B))
check(V.DECLINED(), "this attempt's decline counts")
V.abandon("back")
local okA, detA = V.DECLINED()
check(not okA and detA == "no send in this attempt", "after Back the older send is set aside [" .. tostring(detA) .. "]")
V.invite(B, "declined", "test")
system(string.format(ERR_DECLINE_GROUP_S, B))
local declinedStep
for _, st in ipairs(P.invitations) do if st.produces == "declined" then declinedStep = st end end
declinedStep.leave("skipped")
check(not V.DECLINED(), "a skipped Invite button clears its send: the wait can't read an older one")
check(not V.collected("nobody")(), "a collection with no send of this attempt never completes")

-- The timers belong to the collection after their button (the contract, #110).
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.partyInvites = {}
V.timerInvite()
P.invitations[3].leave("done")
WoW.advance(V.TIMER)
eq(invites(), 0, "Done on the collection before the timer fires: the invite never goes")
check(not V.sentClean("timer")(), "  and its check fails")
V.timerInvite()
WoW.advance(V.TIMER)
P.invitations[3].leave("done")
eq(invites(), 1, "after the timer fired, the collection's leave changes nothing")
-- Refused before anything is armed: B already in the group.
WoW.group = { raid = false, leader = true, units = { { guid = B_GUID, name = B } } }
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.partyInvites = {}
local convertBefore = I.convert
local okR, errR = pcall(V.timerInvite)
check(not okR and tostring(errR):find("leave first", 1, true) ~= nil, "B in the group: the timer button throws (Retry)")
check(I.convert == convertBefore, "  nothing armed")
WoW.advance(V.TIMER)
eq(invites(), 0, "  nothing scheduled")
-- The event convert: only on B's join after this attempt's timer (or its click fallback).
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")
converts = 0
V.timerInvite()
V.invite(B, "other", "test")
WoW.group = { raid = false, leader = true, units = { { guid = B_GUID, name = B } } }
WoW.fire("GROUP_ROSTER_UPDATE")
eq(converts, 0, "B joined after another invite: no convert from the event")
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.advance(V.TIMER)
check(not V.m1Check("timer")(), "the timer's invite sent, B's only join after another invite: not M1's timer path")
WoW.group = { raid = false, leader = true, units = { { guid = B_GUID, name = B } } }
WoW.fire("GROUP_ROSTER_UPDATE")
eq(converts, 1, "B joined after the timer's invite: the convert")
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")

-- B's timed suggestion: its collection.
V.suggestTimer()
check(not V.suggestSent(), "B's timed suggestion: the collection waits")
WoW.advance(V.TIMER)
check(V.suggestSent(), "  until it goes")
V.suggestTimer()
P.suggerer[4].leave("done")
WoW.advance(V.TIMER)
check(not V.suggestSent(), "Done before it went: it never goes")

-- M5's counts: a baseline of this attempt only.
local S = V.S
V.mark("pageShows")()
check(not V.advanced("pageShows"), "a fresh mark: nothing yet")
S.pageShows = S.pageShows + 1
check(V.advanced("pageShows"), "  a show after it counts")
V.abandon("back")
check(not V.advanced("pageShows"), "  after Back the old baseline is set aside")
check(not V.placeCheck(), "no window: the placement check fails (read only, nothing placed)")

-- The taint log (Codex, #110): read back, kept until restored, restored on Stop.
PartoutProbeDB = PartoutProbeDB or {}
local cvar, refuse, ignore = "0", false, false
rawset(_G, "C_CVar", {
    GetCVar = function() return cvar end,
    SetCVar = function(_, v)
        if refuse then return false end
        if ignore then return true end
        cvar = v; return true
    end,
})
ignore = true
check(not pcall(V.taintStep, true), "a write that says yes but doesn't take: Taint on stays (Retry)")
ignore = false
check(V.taintStep(true), "taint on, read back")
refuse = true
check(not pcall(V.taintStep, false), "a refused restore: Taint off stays (Retry)")
eq(PartoutProbeDB.invTaintPrev, "0", "  the value found before is kept")
refuse = false
P.social[2].leave("stopped")
eq(cvar, "0", "Stop restores it")
eq(PartoutProbeDB.invTaintPrev, nil, "  and only then forgets it")
check(V.taintStep(false), "Taint off with nothing saved: nothing to restore, no write")
eq(cvar, "0", "  the value untouched")
-- A value that can't be read: nothing written, nothing saved.
local unreadable = true
C_CVar.GetCVar = function() if unreadable then error("no") end return cvar end
check(not pcall(V.taintStep, true), "an unreadable value before: Taint on stays (Retry), nothing written")
check(PartoutProbeDB.invTaintPrev == nil and cvar == "0", "  nothing saved, nothing changed")
unreadable = false
-- The exercise is instrumented only with a saved value and the log on.
check(not V.taintReady(), "the exercise: not instrumented before Taint on")
cvar = "2"
check(V.taintStep(true), "Taint on")
check(V.taintReady(), "  the exercise instrumented")
P.social[1].leave("back")
eq(cvar, "2", "Back restores the value before (2, not 0)")
check(not V.taintReady(), "  and the exercise isn't instrumented any more")
-- A /reload mid-exercise: the probe's next load restores it.
check(V.taintStep(true), "Taint on again")
WoW.fire("ADDON_LOADED", "PartoutProbe")
eq(cvar, "2", "the probe's load restores a saved value")
eq(PartoutProbeDB.invTaintPrev, nil, "  and forgets it")
-- Skip on Taint off restores too.
check(V.taintStep(true), "Taint on")
local taintOff
for _, st in ipairs(P.social) do if st.button == "Taint off" then taintOff = st end end
taintOff.leave("skipped")
eq(cvar, "2", "Skip on Taint off restores it")

-- No name in the log.
local log = table.concat(PartoutProbeDB.log, "\n")
for _, n in ipairs({ "Odile", "Vernet", "Remi", "Castagne", "Lise", "Arsenault", "Jules", "rendez%-vous" }) do
    check(not log:find(n), "the log never holds " .. n)
end
check(not log:find("RegisterEvent.-ERROR") and not log:find("unknown event"), "every event registered")

done("test_probe_invitations")
