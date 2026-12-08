-- PartoutProbe, Invitations.lua: what core invites (#107, docs/CORE-INVITE.md
-- section 9) need from the client, measured before the plugin is written.
-- The owner's two clients: A (the leader, runs the panel) and B (the other
-- account, only needs the probe). Out of combat and instances.
--
--   /fp steps partout invitations   M1 the invite from a timer and from an
--                                   event, M2 the convert to a raid without a
--                                   click, M4 what comes back (system lines)
--   /fp steps partout avertir       M3 the warnings: a party line and 10
--                                   whispers from one click, then paced
--   /fp steps partout inv           M6 an "inv" whisper read and answered
--   /fp steps partout social        M5 a tab and a page on the Social window
--   /fp steps partout suggestions   M7 a suggested invite answered (A), with a
--   /fp steps partout suggerer      consenting third character (B's panel)
--
-- NEVER WHERE THE GUILD READS (the owner, 2026-12-07): this file sends only
-- whispers to B or to the owner's offline alt, and A and B's own PARTY / RAID
-- lines. `chat` refuses any other chat type or recipient, and invites go only
-- to B, the offline alt, the third character and a made-up name.
--
-- Names stay in memory (B from its "test" whisper, the alt and the third from
-- /fp partout alt|tiers): the log holds labels and shapes ("the whisperer
-- [2 words]"), system lines as the global they match, never anyone's words.
--
-- THE LIFECYCLE (the contract agreed with Codex for #110, four rounds):
--  - Timers: every delayed send captures I.timerGen; cancelTimers() bumps it.
--    The collection step after the button that started them owns them: its
--    leave cancels them on every outcome, Done included.
--  - Arms (awaitPeer, the convert, the reinvite, inv, the auto-answer and the
--    queue test) are ended by the leave of the step that owns them, on every
--    outcome. The M1 convert spans the join wait and the click fallback, and
--    is owned by "Waiting for B to join and the convert".
--  - Evidence: every send, burst, join, line, convert, inv and queue record
--    carries I.evGen; waits and checks accept only the current generation.
--    It advances on a procedure's fresh start and on abandon() (Stop, Back).
--    Every measurement wait has a check that re-reads its evidence, so a wait
--    reached by Back and completed by hand FAILs without fresh evidence.
--    Identity (B, the alt, the third) and live state are read live.
--  - Skip never abandons: on an ask it skips the answer; a producer button
--    skipped (`produces`) clears its send, so its collection can't read an
--    older one.
--  - abandon() (Stop, Back on any step): timers cancelled, arms off, M5's
--    cached evidence cleared, the taint log restored.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local L = NS.lib
local get, secret, plainString = L.get, L.secret, L.plainString
local show = Probe.Show
local function say(msg) Probe:Say("invitations: " .. msg) end

local TIMER = 5          -- s: the first batch's countdown (the plugin's default delay)
local COLLECT = 10       -- s: what comes back after a send is collected this long
local BURST = 10         -- whispers in a warning burst
local PACE = 0.2         -- s: the paced burst's step
local CONVERT_WAIT = 15  -- s: the convert's verdict, after its call
local SUGGEST_WAIT = 15  -- s: B's timed suggestion, collected
local MARK = "PartoutProbe"
local MAX_LINES = 300

local I = {
    peer = nil,          -- B's name, from its "test" whisper (memory only)
    awaitPeer = false,
    sends = {},          -- label -> { id, ev, seq0, label, how, t, ok, err, target }
    bursts = {},         -- how -> { ev, t, calls, failed, informs }
    lines = {},          -- { seq, ev, t, text, global, aboutB }: system lines and UI messages, labelled
    blocked = {},        -- { t, what }
    informs = 0,         -- CHAT_MSG_WHISPER_INFORM count (never the text)
    convert = nil,       -- { ev, armed, how, t, ok, err, raidAfter }
    reinvite = nil,      -- { ev, armed, wasGrouped }
    confirm = { party = 0, convert = 0 },
    inv = nil,           -- M6: { ev, round, armed, result }
    auto = nil,          -- M7: { armed, hold, seen, answered, results, baseEv, queue }
    received = {},       -- on B: the warnings received, how -> count
    timerGen = 0,        -- bumped by cancelTimers(): older timers do nothing
    evGen = 0,           -- the current evidence generation
    sendSeq = 0,         -- each send's unique id
    lineSeq = 0,         -- each recorded line's number (order across equal times and trims)
    lastInviteB = nil,   -- the id of the last invite to B
    joins = {},          -- { ev, t, afterId }: B seen joining, after which invite
    grouped = false,     -- B in the group at the last roster update
}

local function now() return GetTime() end

local function later(secs, fn)
    local g = I.timerGen
    C_Timer.After(secs, function() if I.timerGen == g then fn() end end)
end
local function cancelTimers() I.timerGen = I.timerGen + 1 end
local function freshStart() I.evGen = I.evGen + 1 end
local function current(rec) return type(rec) == "table" and rec.ev == I.evGen end
local function sendOf(label)
    local s = I.sends[label]
    return current(s) and s or nil
end

local function bare(name) return (name:gsub("%-.*$", "")) end
local function same(a, b) return plainString(a) and plainString(b) and bare(a) == bare(b) end
-- A name as the log may hold it: B by its role here (the core's "whisperer"
-- is whoever whispered last), anyone else as the core labels them.
local function who(name)
    if same(name, I.peer) then return "B [" .. L.nameShape(name) .. "]" end
    return L.who(name)
end

local function lockdown()
    local ok, v = pcall(get("C_ChatInfo.InChatMessagingLockdown") or error)
    return ok and v
end
local function inCombat()
    local ok, v = pcall(get("InCombatLockdown") or error)
    return ok and v
end
local function context()
    return "lockdown " .. show(lockdown()) .. ", combat " .. show(inCombat())
end

--------------------------------------------------------------------------------
-- What may be sent, and to whom
--------------------------------------------------------------------------------

local CHAT_TYPES = { PARTY = true, RAID = true, WHISPER = true }

local function knownTarget(name, withMadeUp)
    if not plainString(name) then return false end
    local s = L.state
    return same(name, I.peer) or same(name, s.alt) or same(name, s.third) or (withMadeUp and name == L.NOBODY)
end

-- The only sender here. A whisper goes only to B or the offline alt; every
-- line starts with MARK. Returns ok, and the error or the refusal.
local function chat(text, chatType, target, how)
    if not CHAT_TYPES[chatType] then
        say("REFUSED a " .. show(chatType) .. " line: this probe never writes where the guild reads")
        return false, "refused"
    end
    if chatType == "WHISPER" and not (same(target, I.peer) or same(target, L.state.alt)) then
        say("REFUSED a whisper to " .. who(target) .. ": only B or the offline alt")
        return false, "refused"
    end
    if type(text) ~= "string" or text:sub(1, #MARK) ~= MARK then
        say("REFUSED a line without the probe's mark")
        return false, "refused"
    end
    local send = get("C_ChatInfo.SendChatMessage") or get("SendChatMessage")
    local ok, err = Probe:Try("SendChatMessage " .. chatType .. " (" .. how .. ")", send, text, chatType, nil,
        chatType == "WHISPER" and target or nil)
    return ok, err
end

-- A send's record, of this evidence generation: what comes after it is read from it.
local function newSend(label, how, target)
    I.sendSeq = I.sendSeq + 1
    local s = { id = I.sendSeq, ev = I.evGen, seq0 = I.lineSeq, label = label, how = how, t = now(), target = target,
                informs0 = I.informs }
    I.sends[label] = s
    return s
end

-- An invite, recorded under `label`: to B, the alt, the third or the made-up name only.
local function invite(name, label, how)
    if not knownTarget(name, true) then
        say("REFUSED an invite to " .. who(name) .. " (" .. label .. ")")
        return false
    end
    local s = newSend(label, how, who(name))
    if same(name, I.peer) then I.lastInviteB = s.id end
    local r = Probe.Pack(Probe:Try("C_PartyInfo.InviteUnit (" .. label .. ", " .. how .. ")",
        get("C_PartyInfo.InviteUnit"), name))
    s.ok, s.err = r[1], (not r[1]) and r[2] or nil
    s.ret = r[1] and r.n > 1 and show(r[2]) or nil
    say(string.format("INVITE %s to %s from %s: %s%s, %s", label, s.target, how,
        s.ok and "no error" or ("ERROR " .. show(s.err)), s.ret and (", returned " .. s.ret) or "", context()))
    return s.ok
end

--------------------------------------------------------------------------------
-- What comes back
--------------------------------------------------------------------------------

-- A system line or UI message as the log may hold it: the global it matches
-- and its arguments' labels, or its shape; then the global and whether B is
-- one of its arguments.
local function label(text)
    local g, caps = L.whichAny(text)
    if not g then return L.unrecognized(text) end
    local args, aboutB = {}, false
    for i, c in ipairs(caps or {}) do
        args[i] = who(c)
        if same(c, I.peer) then aboutB = true end
    end
    return "[" .. g .. "]" .. (#args > 0 and (" " .. table.concat(args, ", ")) or ""), g, aboutB
end

local function record(kind, text)
    local l, g, aboutB = label(text)
    I.lineSeq = I.lineSeq + 1
    local line = { seq = I.lineSeq, ev = I.evGen, t = now(), text = kind .. " " .. l, global = g, aboutB = aboutB }
    I.lines[#I.lines + 1] = line
    if #I.lines > MAX_LINES then table.remove(I.lines, 1) end
    say("LINE " .. line.text)
end

-- The lines after a send (by number), with their age after it.
local function linesAfter(s)
    local out = {}
    for _, l in ipairs(I.lines) do
        if l.seq > s.seq0 then out[#out + 1] = string.format("+%.1fs %s", l.t - s.t, l.text) end
    end
    return out
end
local function blockedSince(t)
    local n = 0
    for _, b in ipairs(I.blocked) do if b.t >= t then n = n + 1 end end
    return n
end
local function summary(s)
    local lines = linesAfter(s)
    return string.format("call %s, %d line(s): %s; blocked %d", s.ok and "ok" or ("ERROR " .. show(s.err)),
        #lines, #lines > 0 and table.concat(lines, " | ") or "none", blockedSince(s.t))
end

-- A wait (and its check): done once `secs` passed after this attempt's send
-- `label`. Its detail: the call, the lines after it, blocked actions.
local function collected(label, secs)
    return function()
        local s = sendOf(label)
        if not s then return false, "no send in this attempt" end
        local age = now() - s.t
        if age < (secs or COLLECT) then return false, string.format("%d line(s), %.0f s", #linesAfter(s), age) end
        return true, summary(s)
    end
end

-- M4's terminal observations, per case: a line about B whose global is in
-- the case's set (or, for the unanswered case, B joining after this send).
-- Anything else stays in the record and never shortens the window.
local TERMINAL = {
    declined = { ERR_DECLINE_GROUP_S = true },
    unanswered = { ERR_DECLINE_GROUP_S = true, ERR_JOINED_GROUP_S = true, ERR_RAID_MEMBER_ADDED_S = true },
}
local function outcome(label, secs, set, joinEnds)
    return function()
        local s = sendOf(label)
        if not s then return false, "no send in this attempt" end
        for _, l in ipairs(I.lines) do
            if l.seq > s.seq0 and l.aboutB and set[l.global] then
                return true, string.format("ended by B's %s at +%.1f s; %s", l.global, l.t - s.t, summary(s))
            end
        end
        if joinEnds then
            for _, j in ipairs(I.joins) do
                if j.afterId == s.id then
                    return true, string.format("B joined during the %s case at +%.1f s; %s", label, j.t - s.t, summary(s))
                end
            end
        end
        local age = now() - s.t
        if age >= secs then
            return true, string.format("%d s elapsed with no terminal observation; %s", secs, summary(s))
        end
        return false, string.format("%.0f of %d s, no terminal observation yet", age, secs)
    end
end
local function sentClean(label)
    return function()
        local s = sendOf(label)
        if not s then return false, "no send in this attempt" end
        local b = blockedSince(s.t)
        return s.ok == true and b == 0, "call " .. (s.ok and "ok" or "failed") .. ", blocked " .. b
    end
end

--------------------------------------------------------------------------------
-- The group
--------------------------------------------------------------------------------

local function groupUnits()
    local okR, raid = pcall(get("IsInRaid") or error)
    local okN, n = pcall(get("GetNumGroupMembers") or error)
    if not (okN and type(n) == "number") or secret(n) then return {}, false end
    local units = {}
    if okR and raid == true then
        for i = 1, n do units[#units + 1] = "raid" .. i end
    else
        for i = 1, math.max(n - 1, 0) do units[#units + 1] = "party" .. i end
    end
    return units, okR and raid == true
end

-- The unit holding a name (base names compared), or nil.
local function unitOf(name)
    if not plainString(name) then return nil end
    for _, u in ipairs((groupUnits())) do
        local ok, n = pcall(get("GetUnitName") or error, u, false)
        if ok and same(n, name) then return u end
    end
    return nil
end
local function peerInGroup() return unitOf(I.peer) ~= nil end
local function inRaid()
    local ok, v = pcall(get("IsInRaid") or error)
    return ok and v == true
end

local function convert(how)
    local c = { ev = I.evGen, how = how, t = now() }
    I.convert = c
    local ok, err = Probe:Try("C_PartyInfo.ConvertToRaid (" .. how .. ")", get("C_PartyInfo.ConvertToRaid"))
    c.ok, c.err = ok, (not ok) and err or nil
    if inRaid() then c.raidAfter = 0 end
    say("CONVERT from " .. how .. ": " .. (ok and "no error" or ("ERROR " .. show(err))) .. ", in a raid at once "
        .. show(c.raidAfter == 0) .. ", " .. context())
end

-- The convert from the event: only on B's join after this attempt's timer
-- invite or its click fallback.
local function eligible(id)
    local t, k = sendOf("timer"), sendOf("timer-click")
    return id ~= nil and ((t and t.id == id) or (k and k.id == id)) and true or false
end

local function onRoster()
    local inNow = peerInGroup()
    local joined
    if inNow and not I.grouped then
        joined = { ev = I.evGen, t = now(), afterId = I.lastInviteB }
        I.joins[#I.joins + 1] = joined
        say("B joined, after the invite #" .. show(I.lastInviteB))
    end
    I.grouped = inNow
    local c = I.convert
    if joined and c and c.armed and current(c) and not inRaid() and eligible(joined.afterId) then
        c.armed = false
        convert("GROUP_ROSTER_UPDATE")
    elseif c and c.t and current(c) and not c.raidAfter and inRaid() then
        c.raidAfter = now() - c.t
        say(string.format("IsInRaid true %.2f s after the convert (%s)", c.raidAfter, c.how))
    end
    local r = I.reinvite
    if r and r.armed and current(r) then
        if inNow then
            r.wasGrouped = true
        elseif r.wasGrouped then
            r.armed = false
            invite(I.peer, "event", "GROUP_ROSTER_UPDATE")
        end
    end
end

--------------------------------------------------------------------------------
-- M6: an "inv" whisper
--------------------------------------------------------------------------------

local function isInv(text) return plainString(text) and text:lower():match("^%s*inv%s*$") ~= nil end

local function onInv(text, sender, guid)
    local v = I.inv
    if not (v and v.armed and current(v)) then return end
    local r = {
        text = secret(text) and "<secret>" or Probe.Shape(text), sender = secret(sender) and "<secret>" or Probe.Shape(sender),
        guid = secret(guid) and "<secret>" or Probe.Shape(guid),
    }
    if not same(sender, I.peer) then
        if secret(sender) then say("a whisper while armed, sender secret: not taken") end
        return
    end
    v.armed = false
    r.word = isInv(text)
    local row = plainString(guid) and L.rosterRowByGuid(guid) or nil
    r.resolved = row ~= nil and same(row.name, sender)
    r.rowFound = row ~= nil
    v.result = r
    say(string.format("INV (%s): text %s, sender %s, guid %s; the whole word %s, GUID -> roster row %s, its name the sender's %s",
        v.round, r.text, r.sender, r.guid, show(r.word), show(r.rowFound), show(r.resolved)))
    if r.word then r.invited = invite(sender, "inv-" .. v.round, "CHAT_MSG_WHISPER") end
end

--------------------------------------------------------------------------------
-- M7: a suggestion answered
--------------------------------------------------------------------------------

local function thirdGuid()
    local row = L.rosterRow(L.state.third)
    return row and plainString(row.guid) and row.guid or nil
end

-- The queue's head: "none", "unreadable" (a throw, a secret id, no plain
-- GUID), or "ok" with its fields. Only the head can be read.
local function readHead()
    local okN, inv = Probe:Try("GetNextPendingInviteConfirmation", get("GetNextPendingInviteConfirmation"))
    if not okN then return "unreadable" end
    if inv == nil then return "none" end
    if secret(inv) then return "unreadable" end
    local r = Probe.Pack(Probe:Try("GetInviteConfirmationInfo", get("GetInviteConfirmationInfo"), inv))
    local c = { invite = inv, ok = r[1], type = r[2], name = r[3], guid = r[4] }
    if not r[1] or not plainString(r[4]) then return "unreadable", c end
    return "ok", c
end

local function finishQueue(q, verified, why)
    q.done, q.verified, q.why = true, verified, why
    say("QUEUE: " .. why .. " (verified " .. show(verified) .. ")")
end

local function onConfirmation()
    local a = I.auto or { seen = 0, answered = 0, results = {} }
    I.auto = a
    a.seen = a.seen + 1
    local st, c = readHead()
    local suggest = rawget(_G, "LE_INVITE_CONFIRMATION_SUGGEST")
    local tg = thirdGuid()
    local res = { n = a.seen, armed = a.armed == true, head = st }
    if c then
        res.invite = Probe.Shape(c.invite)
        res.type = show(c.type) .. (suggest ~= nil and c.type == suggest and " (SUGGEST)" or "")
        res.name = secret(c.name) and "<secret>" or who(c.name)
        res.guid = secret(c.guid) and "<secret>" or Probe.Shape(c.guid)
        res.third = st == "ok" and tg ~= nil and c.guid == tg
    end
    local thirdsSuggestion = st == "ok" and suggest ~= nil and c.type == suggest and res.third
    local function answer()
        local ok, err = Probe:Try("RespondToInviteConfirmation (event)", get("RespondToInviteConfirmation"), c.invite, true)
        res.answered, res.err = ok, (not ok) and show(err) or nil
        if ok then a.answered = a.answered + 1 end
        return ok
    end
    local q = a.queue
    if a.armed and a.hold and q and current(q) then
        -- The queue test: C's held until a later event, then answered once;
        -- what the head is right after says what was pending behind it.
        if q.done then
            -- ended: no answer, no retry
        elseif not q.first then
            if thirdsSuggestion then q.first, res.held = c.invite, true end
        elseif st ~= "ok" then
            finishQueue(q, nil, "inconclusive: the head unreadable at the later event")
        elseif c.invite ~= q.first then
            finishQueue(q, false, "C's left the head before its answer")
        else
            q.answered = answer()
            if not q.answered then
                finishQueue(q, false, "answer failed")
            else
                local st2, d = readHead()
                q.after = st2
                if st2 == "unreadable" then
                    finishQueue(q, nil, "inconclusive: the head unreadable after C's answer")
                elseif st2 == "none" then
                    finishQueue(q, false, "no confirmation pending after C's answer")
                elseif d.invite == q.first then
                    finishQueue(q, false, "C's still the head after its answer")
                elseif d.guid == tg then
                    finishQueue(q, false, "the third's again at the head")
                else
                    finishQueue(q, true, "a distinct non-C confirmation was pending right after C's answer")
                end
            end
        end
    elseif a.armed and thirdsSuggestion then
        answer()
    end
    a.results[#a.results + 1] = res
    say(string.format("GROUP_INVITE_CONFIRMATION #%d: head %s %s, type %s, name %s, guid %s, the third's %s; armed %s, answered %s%s",
        res.n, st, show(res.invite), show(res.type), show(res.name), show(res.guid), show(res.third), show(res.armed),
        show(res.answered), res.err and (" ERROR " .. res.err) or ""))
end

-- On B: its own rights, read for the suggestions.
local function readRights(phase)
    local okC, can = Probe:Try("C_PartyInfo.CanInvite", get("C_PartyInfo.CanInvite"))
    local okA, assist = Probe:Try("UnitIsGroupAssistant(player)", get("UnitIsGroupAssistant"), "player")
    local okL, leader = Probe:Try("UnitIsGroupLeader(player)", get("UnitIsGroupLeader"), "player")
    local d = string.format("%s: CanInvite %s, assistant %s, leader %s, raid %s", phase, show(okC and can),
        show(okA and assist), show(okL and leader), show(inRaid()))
    say("RIGHTS " .. d)
    return true, d
end

-- On A: B's role, as A sees it.
local function readPeerRole()
    local u = unitOf(I.peer)
    if not u then return false, "B isn't in the group" end
    local okA, assist = Probe:Try("UnitIsGroupAssistant(B)", get("UnitIsGroupAssistant"), u)
    local d = "B (" .. u .. "): assistant " .. show(okA and assist)
    say(d)
    return true, d
end

--------------------------------------------------------------------------------
-- M3: the warnings
--------------------------------------------------------------------------------

local function warnText(n, how) return string.format("%s : avertissement %d/%d (%s)", MARK, n, BURST, how) end

local function burstRecord(how)
    local s = newSend("burst-" .. how, how)
    s.ok = true
    local b = { ev = I.evGen, t = s.t, calls = 0, failed = 0, informs = I.informs, send = s }
    I.bursts[how] = b
    return b
end
local function burstSend(b, chatType, text, target, how)
    local ok, err = chat(text, chatType, target, how)
    b.calls = b.calls + 1
    if not ok then
        b.failed = b.failed + 1
        b.send.ok, b.send.err = false, err
    end
end

local function needPeer() if not I.peer then error("no B: whisper test first", 0) end end

local function warnClick()
    needPeer()
    local b = burstRecord("click")
    burstSend(b, "PARTY", MARK .. " : ligne de groupe (le substitut de la ligne de guilde)", nil, "click")
    for n = 1, BURST do burstSend(b, "WHISPER", warnText(n, "clic"), I.peer, "click") end
    say(string.format("WARN click: %d calls, %d failed, %s", b.calls, b.failed, context()))
    return b.failed == 0, b.calls .. " calls"
end

local function warnTimer()
    needPeer()
    local b = burstRecord("timer")
    local peer = I.peer
    later(PACE, function() burstSend(b, "PARTY", MARK .. " : ligne de groupe (minuteur)", nil, "timer") end)
    for n = 1, BURST do
        later(PACE * (n + 1), function()
            burstSend(b, "WHISPER", warnText(n, "minuteur"), peer, "timer")
            if n == BURST then say(string.format("WARN timer: %d calls, %d failed, %s", b.calls, b.failed, context())) end
        end)
    end
    return true, "started"
end

local function burstVerdict(how)
    return function()
        local b = I.bursts[how]
        if not current(b) then return false, "no burst in this attempt" end
        local left = I.informs - b.informs
        local lines = linesAfter(b.send)
        return b.failed == 0 and b.calls == BURST + 1 and left >= BURST and blockedSince(b.t) == 0,
            string.format("%d calls, %d failed, %d whispers left (CHAT_MSG_WHISPER_INFORM), blocked %d, %d line(s)%s",
                b.calls, b.failed, left, blockedSince(b.t), #lines, #lines > 0 and (": " .. table.concat(lines, " | ")) or "")
    end
end

-- On B: our own marked lines from A, counted (only their numbers, our text).
local function onReceived(text, kind)
    if not plainString(text) or text:sub(1, #MARK) ~= MARK then return end
    local n, how = text:match("avertissement (%d+)/%d+ %((.-)%)")
    local key = how and (kind .. " " .. how) or kind
    I.received[key] = (I.received[key] or 0) + 1
    say(string.format("RECEIVED %s%s (%d so far)", key, n and (" #" .. n) or "", I.received[key]))
end

--------------------------------------------------------------------------------
-- M5: the Social window
--------------------------------------------------------------------------------

local S = { attached = false, hooked = setmetatable({}, { __mode = "k" }), windowShows = 0, rebuilds = 0, feature = 0,
            requests = 0, pooledClicks = 0, pageShows = 0, closedBy = nil, places = 0 }
local CONTENT = { "FriendsList", "RecentAlliesList", "QuickJoinFrame", "FriendRequestsList", "RecruitAFriendFrame", "RaidFrame" }
local SLOT_Y, SLOT_GAP = -122, 3     -- SocialUI.lua's SetUpNewTab (71309)
local LOGO = "Interface\\AddOns\\ParsePartout\\Media\\Logo.tga"

local function social() return rawget(_G, "SocialUIFrame") end

local function pooled(f)
    local list = {}
    pcall(function() for t in f:EnumerateTabs() do list[#list + 1] = t end end)
    return list
end

-- The tab's offset under n pooled tabs `h` high.
local function slotY(n, h) return SLOT_Y - n * (h + SLOT_GAP) end

local function topLevel(f)
    local best = 0
    local function walk(fr, depth)
        local lvl = fr:GetFrameLevel()
        if type(lvl) == "number" and lvl > best then best = lvl end
        if depth < 8 then for _, c in ipairs({ fr:GetChildren() }) do walk(c, depth + 1) end end
    end
    for _, key in ipairs(CONTENT) do
        local c = f[key]
        if type(c) == "table" and c.GetFrameLevel then walk(c, 0) end
    end
    return best
end

local function hidePage(why)
    if S.page and S.page:IsShown() then
        S.page:Hide()
        S.closedBy = why
        if S.tab then S.tab:SetChecked(false) end
        say("PAGE hidden: " .. why)
    end
end

local function showPage(why)
    local f = social()
    if not (f and S.page and f:IsShown()) then return false end
    local ok, top = pcall(topLevel, f)
    S.page:SetFrameLevel(math.min((ok and top or 500) + 1, 9000))
    S.page:Show()
    S.tab:SetChecked(true)
    S.pageShows = S.pageShows + 1
    S.closedBy = nil
    S.level = { top = ok and top or show(top), ours = S.page:GetFrameLevel(), strata = S.page:GetFrameStrata(),
                window = f:GetFrameStrata() }
    say(string.format("PAGE shown (%s): level %s over Blizzard's top %s, strata %s (window %s)", why, show(S.level.ours),
        show(S.level.top), show(S.level.strata), show(S.level.window)))
    return true
end

local function hookPooled(list)
    for _, t in ipairs(list) do
        if not S.hooked[t] then
            S.hooked[t] = true
            t:HookScript("OnClick", function()
                S.pooledClicks = S.pooledClicks + 1
                hidePage("a pooled tab's click")
            end)
        end
    end
end

-- What the window and our tab measure now, read only: nothing anchored,
-- shown or moved (Codex, #110: a check must not repair what it judges).
local function measure()
    local f = social()
    if not (f and S.tab and f:IsShown() and S.tab:IsShown()) then return nil, "the window or our tab isn't shown" end
    local list = pooled(f)
    local h = (list[1] and list[1]:GetHeight()) or S.tab:GetHeight() or 0
    local low
    for _, t in ipairs(list) do
        local b = t:GetBottom()
        if type(b) == "number" and (not low or b < low) then low = b end
    end
    local top = S.tab:GetTop()
    return { count = #list, h = h, want = slotY(#list, h),
             gap = (type(low) == "number" and type(top) == "number") and (low - top) or nil }
end
local function describe(m)
    return string.format("%d pooled tabs, %s high, our slot %s, gap under the lowest %s px", m.count, show(m.h),
        show(m.want), m.gap and string.format("%.1f", m.gap) or "?")
end

-- Our tab under the last pooled one (the UI's upkeep, never evidence).
local function place(why)
    local f = social()
    if not (f and S.tab) then return end
    local list = pooled(f)
    hookPooled(list)
    local h = (list[1] and list[1]:GetHeight()) or S.tab:GetHeight() or 0
    S.tab:ClearAllPoints()
    S.tab:SetPoint("TOPLEFT", f, "TOPRIGHT", 0, slotY(#list, h))
    S.tab:Show()
    S.places = S.places + 1
    local m = measure()
    say("PLACE (" .. why .. "): " .. (m and describe(m) or "not measurable"))
end

local function attach()
    if S.attached then return true end
    local f = social()
    if not f then say("no SocialUIFrame"); return false end
    S.attached = true
    local okT, tab = pcall(CreateFrame, "Frame", nil, f, "LargeSideTabButtonTemplate")
    if not okT then say("LargeSideTabButtonTemplate ERROR " .. show(tab)); S.attached = false; return false end
    S.tab = tab
    if tab.Icon then tab.Icon:SetTexture(LOGO); tab.Icon:SetSize(30, 30) end
    if tab.SetCustomOnMouseUpHandler then
        tab:SetCustomOnMouseUpHandler(function(_, button, upInside)
            if button == "LeftButton" and upInside then showPage("our tab") end
        end)
    end
    tab:Hide()
    local page = CreateFrame("Frame", nil, f)
    page:SetPoint("TOPLEFT", f.BattleNetBar or f, f.BattleNetBar and "BOTTOMLEFT" or "TOPLEFT", 0, 5)
    page:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
    page:EnableMouse(true)
    local bg = page:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.06, 0.03, 1)
    local text = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    text:SetPoint("CENTER")
    text:SetText("PartoutProbe : page de test (#107)")
    page:Hide()
    S.page = page
    f:HookScript("OnShow", function()
        S.windowShows = S.windowShows + 1
        C_Timer.After(0, function() place("window shown") end)
    end)
    f:HookScript("OnHide", function() hidePage("the window hid") end)
    local ev = f.Event or {}
    local function on(name, fn)
        Probe:Try("SocialUIFrame:RegisterCallback " .. name, f.RegisterCallback, f, ev[name] or name, fn, S)
    end
    on("FeatureAvailabilityChanged", function()
        S.feature = S.feature + 1
        say("FeatureAvailabilityChanged #" .. S.feature)
        C_Timer.After(0, function() place("feature change") end)
    end)
    on("OpenToTabRequested", function(_, tabType)
        S.requests = S.requests + 1
        hidePage("OpenToTabRequested " .. show(tabType))
    end)
    on("OpenToTabAndSideWindowRequested", function(_, tabType, side)
        S.requests = S.requests + 1
        hidePage("OpenToTabAndSideWindowRequested " .. show(tabType) .. " " .. show(side))
    end)
    if f:IsShown() then place("attached") end
    say("attached to SocialUIFrame")
    return true
end

--------------------------------------------------------------------------------
-- The taint log
--------------------------------------------------------------------------------

-- Each write read back (SetCVar's `success` can be false). The value found
-- before is saved only from a readable value, before any write, and kept until
-- its restore reads back; a saved one is restored at the probe's next load.
local function readTaint()
    local ok, v = pcall(get("C_CVar.GetCVar") or error, "taintLog")
    if not ok or v == nil or secret(v) then return nil end
    local s = tostring(v)
    return s ~= "" and s or nil
end
local function setTaintLog(on)
    local db = PartoutProbeDB
    if type(db) ~= "table" then return false, "no saved variables yet: nothing written" end
    local want
    if on then
        if db.invTaintPrev == nil then
            local prev = readTaint()
            if not prev then return false, "taintLog unreadable: nothing written" end
            db.invTaintPrev = prev
        end
        want = "1"
    else
        if db.invTaintPrev == nil then return true, "nothing to restore" end
        want = db.invTaintPrev
    end
    local okS, success = pcall(get("C_CVar.SetCVar") or error, "taintLog", want)
    local is = readTaint()
    if not (okS and success ~= false and is == want) then
        local why = string.format("taintLog not set to %s: SetCVar %s, reads %s", want,
            okS and show(success) or ("threw " .. show(success)), show(is))
        say(why)
        return false, why
    end
    if not on then db.invTaintPrev = nil end
    say("taintLog " .. is)
    return true, "taintLog " .. is
end
-- A taint button's step stays (Retry) until the write reads back.
local function taintStep(on)
    local ok, text = setTaintLog(on)
    if not ok then error(text, 0) end
    return true, text
end
-- Restores a saved value, if any; a failure keeps it ("restore pending").
local function restorePending(why)
    local db = PartoutProbeDB
    if type(db) ~= "table" or db.invTaintPrev == nil then return true end
    local ok, d = setTaintLog(false)
    say(ok and ("taint log restored (" .. why .. ")") or ("taint log restore pending (" .. why .. "): " .. d))
    return ok
end
-- The exercise is instrumented: a saved value before, and the log reading 1.
local function taintReady()
    local db = PartoutProbeDB
    local ok = type(db) == "table" and db.invTaintPrev ~= nil and readTaint() == "1"
    return ok, ok and "taint log on, the value before saved" or "not instrumented: the taint log isn't on (Back to Taint on)"
end

--------------------------------------------------------------------------------
-- A procedure abandoned (Stop, Back, another started): nothing stays
--------------------------------------------------------------------------------

local function endAwait() I.awaitPeer = false end
local function disarmAuto() if I.auto then I.auto.armed, I.auto.hold = false, false end end
local function disarmReinvite() if I.reinvite then I.reinvite.armed = false end end
local function disarmInv() if I.inv then I.inv.armed = false end end
local function disarmConvert() if I.convert then I.convert.armed = false end end

local function abandon(how)
    cancelTimers()
    freshStart()
    endAwait()
    disarmInv()
    disarmReinvite()
    disarmConvert()
    disarmAuto()
    S.closedBy, S.level = nil, nil
    restorePending("left by " .. show(how))
    say("left by " .. show(how) .. ": every arm and pending timer ended, earlier evidence set aside")
end

local ABANDON = { stopped = true, back = true }
-- Probe:Steps, each step's leave: its own first, then a skipped producer's
-- send cleared, then abandon() on Stop or Back.
local function steps(name, def)
    for _, st in ipairs(def) do
        local own, produces = st.leave, st.produces
        st.leave = function(how)
            if own then own(how) end
            if how == "skipped" and produces then
                I.sends[produces] = nil
                local burst = produces:match("^burst%-(.+)$")
                if burst then I.bursts[burst] = nil end
            end
            if ABANDON[how] then abandon(how) end
        end
    end
    Probe:Steps(name, def)
    return def
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, ...)
    if event == "CHAT_MSG_WHISPER" then
        local text, sender = ...
        local guid = select(12, ...)
        if I.awaitPeer and plainString(text) and plainString(sender) and text:lower():match("^%s*test%s*$") then
            I.peer, I.awaitPeer = sender, false
            say("B is " .. who(sender) .. " (its \"test\" whisper)")
        end
        onInv(text, sender, guid)
        onReceived(text, "whisper")
    elseif event == "CHAT_MSG_PARTY" or event == "CHAT_MSG_PARTY_LEADER" or event == "CHAT_MSG_RAID"
        or event == "CHAT_MSG_RAID_LEADER" then
        onReceived((...), "group line")
    elseif event == "CHAT_MSG_WHISPER_INFORM" then
        I.informs = I.informs + 1
    elseif event == "CHAT_MSG_SYSTEM" then
        record("SYSTEM", (...))
    elseif event == "UI_ERROR_MESSAGE" or event == "UI_INFO_MESSAGE" then
        local kind, text = ...
        record(event .. "(" .. show(kind) .. ")", text)
    elseif event == "GROUP_ROSTER_UPDATE" then
        onRoster()
    elseif event == "INVITE_TO_PARTY_CONFIRMATION" then
        local name, willConvert = ...
        I.confirm.party = I.confirm.party + 1
        say("INVITE_TO_PARTY_CONFIRMATION #" .. I.confirm.party .. ": " .. who(name) .. ", willConvertToRaid " .. show(willConvert))
    elseif event == "CONVERT_TO_RAID_CONFIRMATION" then
        I.confirm.convert = I.confirm.convert + 1
        say("CONVERT_TO_RAID_CONFIRMATION #" .. I.confirm.convert)
    elseif event == "GROUP_INVITE_CONFIRMATION" then
        onConfirmation()
    elseif event == "PARTY_INVITE_REQUEST" then
        say("PARTY_INVITE_REQUEST from " .. who((...)))
    elseif event == "SOCIAL_UI_SYSTEM_STATUS_UPDATED" then
        S.rebuilds = S.rebuilds + 1
        if S.attached then C_Timer.After(0, function() place("system status") end) end
    elseif event == "ADDON_LOADED" and (...) == ADDON then
        -- The saved variables are here, before any procedure resumes: a taint
        -- log left on (a /reload mid-exercise) goes back as it was.
        restorePending("load")
    end
end)
Probe:RegisterEvents(frame, { "CHAT_MSG_WHISPER", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID",
    "CHAT_MSG_RAID_LEADER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_SYSTEM", "UI_ERROR_MESSAGE", "UI_INFO_MESSAGE",
    "GROUP_ROSTER_UPDATE", "INVITE_TO_PARTY_CONFIRMATION", "CONVERT_TO_RAID_CONFIRMATION", "GROUP_INVITE_CONFIRMATION",
    "PARTY_INVITE_REQUEST", "SOCIAL_UI_SYSTEM_STATUS_UPDATED", "ADDON_LOADED" })

L.onBlocked(function(event, addon, func)
    I.blocked[#I.blocked + 1] = { t = now(), what = show(event) .. " " .. show(func) }
end)

--------------------------------------------------------------------------------
-- Step helpers
--------------------------------------------------------------------------------

-- A procedure's first step: a fresh evidence generation, then B's "test".
local function armPeer()
    freshStart()
    I.awaitPeer, I.peer = true, nil
    I.joins, I.lastInviteB, I.grouped = {}, nil, false
    return true
end
-- B again mid-procedure (inv: the alt, then the main), the evidence kept.
local function rearmPeer()
    I.awaitPeer, I.peer, I.grouped = true, nil, false
    return true
end
local function peerSet()
    if I.peer then return true, "B " .. who(I.peer) end
    return false, "waiting for B's whisper \"test\""
end
local function waitFor(fn, what)
    return function()
        if fn() then return true, what end
        return false, "waiting: " .. what
    end
end
local function grouped() return peerInGroup() end
local function solo()
    local ok, v = pcall(get("IsInGroup") or error)
    return ok and v == false
end
-- The offline alt: named, not B, and not online in the roster (run #676 named
-- B's own character, so its "offline" whisper reached B: nothing measured).
local function hasAlt()
    local alt = L.state.alt
    if not plainString(alt) then return false, "no offline alt: /fp partout alt <First Surname>" end
    if same(alt, I.peer) then return false, "the offline alt is B: name a character that isn't logged in" end
    local row = L.rosterRow(alt)
    if row and not secret(row.online) and row.online then
        return false, "the offline alt is online: name a character that isn't logged in"
    end
    return true
end
local function inviteB(label, how) return function() return invite(I.peer, label, how or "click") end end
local function begin() freshStart(); return true end

-- M1's timer: refused (the button stays, Retry) without B or with B already
-- in the group, before anything is armed or scheduled.
local function timerInvite()
    needPeer()
    if peerInGroup() then error("B is in the group: leave first", 0) end
    local peer = I.peer
    I.convert = { ev = I.evGen, armed = true }
    I.sends.timer, I.sends["timer-click"] = nil, nil
    later(TIMER, function() invite(peer, "timer", "C_Timer " .. TIMER .. " s after the click") end)
    say("timer started: the invite in " .. TIMER .. " s; the convert armed for B's join after it")
    return true, "started"
end

local function convertVerdict()
    local c = I.convert
    if not (current(c) and c.t) then return false, "no convert in this attempt yet" end
    if c.raidAfter then
        return true, string.format("raid %.2f s after the convert from %s", c.raidAfter, c.how)
    end
    if now() - c.t >= CONVERT_WAIT then return true, "no raid " .. CONVERT_WAIT .. " s after the convert from " .. c.how end
    return false, "waiting for IsInRaid"
end
local function convertCheck()
    local c = I.convert
    if not current(c) then return false, "no convert in this attempt" end
    return c.ok == true and c.raidAfter ~= nil, "from " .. show(c.how) .. ", call " .. show(c.ok)
        .. ", raid after " .. show(c.raidAfter)
end

local function armReinvite()
    I.reinvite = { ev = I.evGen, armed = true, wasGrouped = peerInGroup() }
    I.sends.event = nil
    return true
end

local function armInv(round)
    return function()
        I.inv = { ev = I.evGen, round = round, armed = true }
        I.sends["inv-" .. round] = nil
        return true
    end
end
local function invDone(round)
    return function()
        local v = I.inv
        if not (current(v) and v.round == round and v.result) then return false, "waiting for B's \"inv\"" end
        local s = sendOf("inv-" .. round)
        if s and now() - s.t < 3 then return false, "collecting" end
        return true, "taken"
    end
end
local function invCheck(round)
    return function()
        local v = I.inv
        local r = current(v) and v.round == round and v.result
        if not r then return false, "no \"inv\" in this attempt" end
        local s = sendOf("inv-" .. round)
        return r.word and r.resolved and s ~= nil and s.ok == true and blockedSince(s.t) == 0,
            string.format("text %s, sender %s, guid %s, whole word %s, resolved %s, invite %s, blocked %d", r.text, r.sender,
                r.guid, show(r.word), show(r.resolved), s and show(s.ok) or "none", s and blockedSince(s.t) or 0)
    end
end

local function auto()
    I.auto = I.auto or { seen = 0, answered = 0, results = {} }
    return I.auto
end
local function armAuto()
    local a = auto()
    a.armed, a.hold, a.queue = true, false, nil
    a.base, a.answeredBase, a.baseEv = a.seen, a.answered, I.evGen
    return true
end
local function markConfirmations()
    local a = auto()
    a.armed, a.hold, a.queue = false, false, nil
    a.base, a.answeredBase, a.baseEv = a.seen, a.answered, I.evGen
    return true
end
local function confirmations(n)
    return function()
        local a = I.auto
        if not (a and a.baseEv == I.evGen) then return false, "not marked in this attempt" end
        if a.seen - a.base >= n then
            local r = a.results[#a.results]
            return true, string.format("%d confirmation(s); last: head %s, type %s, name %s, guid %s, the third's %s, answered %s",
                a.seen - a.base, show(r.head), show(r.type), show(r.name), show(r.guid), show(r.third), show(r.answered))
        end
        return false, "waiting for GROUP_INVITE_CONFIRMATION"
    end
end
local function autoAnswered()
    local a = I.auto
    local ok = a ~= nil and a.baseEv == I.evGen and a.answered > a.answeredBase
    return ok, "answered " .. show(a and (a.answered - (a.answeredBase or 0)))
end
-- M7's queue: C's suggestion held until a later confirmation, then answered.
local function armQueue()
    armAuto()
    I.auto.hold, I.auto.queue = true, { ev = I.evGen }
    return true
end
local function queueDone()
    local q = I.auto and I.auto.queue
    if not current(q) then return false, "no queue test in this attempt" end
    if q.done then return true, q.why end
    if q.first then return false, "C's held, waiting for a later confirmation" end
    return false, "waiting for C's suggestion"
end
local function queueCheck()
    local q = I.auto and I.auto.queue
    if not (current(q) and q.done) then return false, "no queue verdict in this attempt" end
    return q.verified == true, q.why
end

-- M1's two paths, each checked by B's join after that very send.
local function m1Check(label)
    return function()
        local s = sendOf(label)
        if not s then return false, "no " .. label .. " invite in this attempt" end
        local joined = false
        for _, j in ipairs(I.joins) do if j.afterId == s.id then joined = true end end
        return s.ok == true and joined, string.format("invite %s, B joined after it %s", show(s.ok), show(joined))
    end
end
local function absent()
    return not peerInGroup(), "B is in the group"
end
local function thirdSet()
    if not (plainString(L.state.third) and I.peer) then
        return false, "waiting for B's \"test\" and /fp partout tiers <First Surname>"
    end
    if not thirdGuid() then return false, "the third isn't in the guild's roster" end
    return true, "B and the third set"
end
-- M7 without a third character (the owner has two accounts, 2026-12-08): a
-- step that needs C is passed over when none was named, its own `when` (if
-- any) asked only when one was.
local function withThird(fn)
    return function()
        if not plainString(L.state.third) then return false, "no third character C" end
        if fn then return fn() end
        return true
    end
end

-- On B: C suggested from a timer.
local function suggestTimer()
    local third = L.state.third
    if not plainString(third) then error("no third: /fp partout tiers <First Surname>", 0) end
    I.sends["suggest-timer"] = nil
    later(TIMER, function() invite(third, "suggest-timer", "C_Timer " .. TIMER .. " s after the click") end)
    return true, "started"
end
local function suggestSent()
    local s = sendOf("suggest-timer")
    if not s then return false, "waiting for the timed suggestion" end
    return true, "sent: call " .. (s.ok and "ok" or ("ERROR " .. show(s.err)))
end

local function socialShown()
    local f = social()
    if not attach() then return false, "waiting for the Social window" end
    return f:IsShown() and S.places > 0, "waiting for the window"
end
local function placeCheck()
    local m, why = measure()
    if not m then return false, why end
    return m.gap ~= nil and math.abs(m.gap - SLOT_GAP) <= 1.5, describe(m)
end
-- A count's baseline, of this evidence generation: Back sets it aside.
local function mark(key)
    return function()
        S[key .. "Base"], S[key .. "Gen"] = S[key], I.evGen
        return true
    end
end
local function advanced(key)
    return S[key .. "Gen"] == I.evGen and S[key] > (S[key .. "Base"] or math.huge)
end
local function pageClosedBy(want)
    return function()
        local ok = advanced("pageShows") and S.closedBy ~= nil and (want == nil or S.closedBy == want)
        return ok, "shows since the mark " .. show(advanced("pageShows")) .. ", closed by " .. show(S.closedBy)
    end
end

--------------------------------------------------------------------------------
-- The procedures
--------------------------------------------------------------------------------

local SETUP = "Both accounts: deploy with -Probe and /reload. B on its main, in the guild. Nobody in a group, "
    .. "out of combat and instances.\nOptional: /fp partout alt <First Surname> names a character of yours that is NOT\n"
    .. "logged in (not B, either account), for the offline cases; skipped if it is B or online.\n"
    .. "From B, whisper this character: test"

local function grouped_(what) return function() return peerInGroup(), "B isn't in the group: " .. what end end

local DECLINED = outcome("declined", 90, TERMINAL.declined)
local UNANSWERED = outcome("unanswered", 240, TERMINAL.unanswered, true)

local INVITATIONS = steps("invitations", {
    title = "Core invites (#107): M1 the invite from a timer and an event, M2 the convert, M4 what comes back",
    rev = 3,
    { text = SETUP, when = armPeer, wait = peerSet, timeout = 600, leave = endAwait },
    { text = "Press Invite in 5 s: InviteUnit(B) from a timer 5 s after this click.\n"
        .. "When B joins, this client converts the group to a raid from GROUP_ROSTER_UPDATE (no click).",
      button = "Invite in 5 s", run = timerInvite, produces = "timer" },
    { text = "Waiting for the timer's invite, then 10 s of what comes back.", wait = collected("timer"), timeout = 30,
      check = sentClean("timer"), leave = cancelTimers },
    { text = "On B: did the invite appear? Accept it.", ask = true },
    { text = "Waiting for B in the group (the timer's invite).", wait = waitFor(grouped, "B in the group"), timeout = 60,
      check = m1Check("timer") },
    { text = "B didn't join from the timer's invite. Press Invite (from this click); on B, accept.\n"
        .. "The convert stays armed for B's join.", when = absent, button = "Invite", run = inviteB("timer-click"),
      produces = "timer-click" },
    { text = "Waiting for B to join and the convert from the event.", wait = convertVerdict, timeout = 120,
      check = convertVerdict, leave = disarmConvert },
    { text = "No raid from the event. Press Convert: ConvertToRaid from this click.",
      when = function() return not inRaid() and peerInGroup(), "already a raid (or B isn't here)" end,
      button = "Convert", run = function() convert("click"); return true end },
    { text = "Waiting for the raid.", when = function() return current(I.convert) and I.convert.how == "click", "no click convert" end,
      wait = convertVerdict, timeout = 30, check = convertVerdict },
    { text = "The convert's verdict.", auto = true, run = function() return true end, check = convertCheck },
    { text = "On B: leave the group.\nThis client invites B again from its first GROUP_ROSTER_UPDATE without B (no click).",
      when = armReinvite, wait = collected("event"), timeout = 180, check = sentClean("event"), leave = disarmReinvite },
    { text = "On B: did the invite appear? Accept it.", ask = true },
    { text = "Waiting for B in the group (the event's invite).", wait = waitFor(grouped, "B in the group"), timeout = 60,
      check = m1Check("event") },
    { text = "B didn't join from the event's invite. Press Invite (from this click); on B, accept.", when = absent,
      button = "Invite", run = inviteB("event-click"), produces = "event-click" },
    { text = "Waiting for B in the group.", wait = waitFor(grouped, "B in the group"), timeout = 120 },
    { text = "M4. Press Invite: B is already in your group.", when = grouped_("no \"already in a group\" case"),
      button = "Invite", run = inviteB("already"), produces = "already" },
    { text = "Collecting.", when = grouped_("nothing sent"), wait = collected("already"), timeout = 30,
      check = collected("already") },
    { text = "On B: leave the group.", wait = waitFor(solo, "out of the group"), timeout = 120 },
    { text = "Press Invite, then on B press Decline.", button = "Invite", run = inviteB("declined"), produces = "declined" },
    { text = "Waiting for B's decline (ERR_DECLINE_GROUP_S about B; else the whole 90 s).", wait = DECLINED,
      timeout = 120, check = DECLINED },
    { text = "Press Invite: a made-up name nobody has.", button = "Invite",
      run = function() return invite(L.NOBODY, "nobody", "click") end, produces = "nobody" },
    { text = "Collecting.", wait = collected("nobody"), timeout = 30, check = collected("nobody") },
    { text = "Press Invite: your offline alt.", when = hasAlt, button = "Invite",
      run = function() return invite(L.state.alt, "offline", "click") end, produces = "offline" },
    { text = "Collecting.", when = hasAlt, wait = collected("offline"), timeout = 30, check = collected("offline") },
    { text = "Press Invite, and on B leave the popup alone (don't answer).\nThe next step waits up to 4 min for it to expire.",
      button = "Invite", run = inviteB("unanswered"), produces = "unanswered" },
    { text = "Waiting for the invite to end: B's decline or join line, or B joining; else the whole 4 min.\n"
        .. "Watch B's popup: note roughly when it goes.", wait = UNANSWERED, timeout = 260, check = UNANSWERED },
    { text = "On B: did the popup go away by itself?", ask = true },
    { text = "Press Invite. On B leave the popup alone.", button = "Invite", run = inviteB("pending1"), produces = "pending1" },
    { text = "Press Invite again, while the first is pending.", button = "Invite again", run = inviteB("pending2"),
      produces = "pending2" },
    { text = "Collecting.", wait = collected("pending2"), timeout = 30, check = collected("pending2") },
    { text = "On B: is there only one invite popup?", ask = true },
    { text = "On B: decline it. Then press Invite here and leave B's new popup alone.", button = "Invite",
      run = inviteB("reload"), produces = "reload" },
    { text = "Now /reload this client (a loading screen) while B's popup is up.", reload = true },
    { text = "On B: accept the invite now. Waiting for the group.",
      wait = function()
          local ok, n = pcall(get("GetNumGroupMembers") or error)
          return ok and type(n) == "number" and n >= 2, "waiting for the group"
      end, timeout = 90 },
    { text = "On B: did accepting the invite after A's /reload put B in A's group?", ask = true },
    { text = "Leave the group, then /reload to save the results.", reload = true },
})

local AVERTIR = steps("avertir", {
    title = "Core invites (#107): M3 the warnings, a party line and 10 whispers",
    rev = 3,
    { text = SETUP, when = armPeer, wait = peerSet, timeout = 600, leave = endAwait },
    { text = "Press Invite (this click). On B, accept.", button = "Invite", run = inviteB("group") },
    { text = "Waiting for B in the group.", wait = waitFor(grouped, "B in the group"), timeout = 120 },
    { text = "Press Warn: from this one click, a party line, then " .. BURST .. " whispers to B.", button = "Warn",
      run = warnClick, produces = "burst-click" },
    { text = "Collecting.", wait = collected("burst-click"), timeout = 30, check = burstVerdict("click") },
    { text = "On B: did the party line and all " .. BURST .. " whispers arrive, numbered 1 to " .. BURST .. "?", ask = true },
    { text = "Press Warn from a timer: a party line, then a whisper every " .. PACE .. " s, " .. BURST .. " in all.",
      button = "Warn (timer)", run = warnTimer, produces = "burst-timer" },
    { text = "Collecting.", wait = collected("burst-timer", COLLECT + PACE * (BURST + 1)), timeout = 40,
      check = burstVerdict("timer"), leave = cancelTimers },
    { text = "On B: did the party line and all " .. BURST .. " paced whispers arrive?", ask = true },
    { text = "Press Whisper: one to your offline alt.", when = hasAlt, button = "Whisper", produces = "offlineWhisper",
      run = function()
          local s = newSend("offlineWhisper", "click", "the offline alt")
          s.ok, s.err = chat(MARK .. " : chuchotement hors ligne", "WHISPER", L.state.alt, "click")
          return s.ok
      end },
    { text = "Collecting.", when = hasAlt, wait = collected("offlineWhisper"), timeout = 30,
      check = collected("offlineWhisper") },
    { text = "Leave the group, then /reload BOTH clients to save the results (B's counts are in its log).", reload = true },
})

local INV = steps("inv", {
    title = "Core invites (#107): M6 an \"inv\" whisper, from an alt and from a main",
    rev = 3,
    { text = "On B: log onto an alt that is in the guild (not your main). Nobody in a group.\nFrom B's alt, whisper this character: test",
      when = armPeer, wait = peerSet, timeout = 900, leave = endAwait },
    { text = "From B's alt, whisper this character: inv\nThis client reads it and invites from the whisper's handler.",
      when = armInv("alt"), wait = invDone("alt"), timeout = 300, check = invCheck("alt"), leave = disarmInv },
    { text = "On B's alt: did the invite arrive? Decline it.", ask = true },
    { text = "On B: log onto your main. From it, whisper this character: test", when = rearmPeer, wait = peerSet,
      timeout = 900, leave = endAwait },
    { text = "From B's main, whisper this character: inv", when = armInv("main"), wait = invDone("main"), timeout = 300,
      check = invCheck("main"), leave = disarmInv },
    { text = "On B's main: did the invite arrive? Decline it.", ask = true },
    { text = "Type /reload to save the results.", reload = true },
})

local SUGGESTIONS = steps("suggestions", {
    title = "Core invites (#107): M7 a suggested invite, answered from the event",
    rev = 4,
    { text = "From B, whisper this character: test", when = armPeer, wait = peerSet, timeout = 600, leave = endAwait },
    { text = "A third character C, online, not in a group, who agreed (asked by whisper, never in guild chat)?\n"
        .. "Here and on B: /fp partout tiers <C's First Surname>.\n"
        .. "No C: press Skip. The steps that need C are passed over; B's rights are still read.",
      wait = thirdSet, timeout = 900 },
    { text = "Press Invite (this click). On B, accept.", button = "Invite", run = inviteB("group") },
    { text = "Waiting for B in the group.", wait = waitFor(grouped, "B in the group"), timeout = 120 },
    { text = "B's role as this client sees it.", auto = true, run = readPeerRole },
    { text = "On B: /fp steps partout suggerer, then press Read there. Then Next here." },
    { text = "On B: press Suggest (from a click). Don't answer the popup here yet.", when = withThird(markConfirmations),
      wait = confirmations(1), timeout = 300, check = confirmations(1) },
    { text = "Did Blizzard's popup show here, asking to invite C?", ask = true, screenshot = "suggestion popup",
      when = withThird() },
    { text = "Ask C by whisper: did C get an invite before you answered? (Yes: C got one already)", ask = true,
      when = withThird() },
    { text = "Decline the popup here. Then Next.", when = withThird() },
    { text = "Auto-answer armed. On B: press Suggest in 5 s (a timer).", when = withThird(armAuto), wait = confirmations(1),
      timeout = 300, leave = disarmAuto, check = autoAnswered },
    { text = "Did the popup here close by itself, or never show?", ask = true, when = withThird() },
    { text = "Ask C: did the invite arrive? (C declines it)", ask = true, when = withThird() },
    { text = "Optional, with a fourth character D who agreed (Skip otherwise): on B press Suggest (C), then type /invite D.\n"
        .. "C's is held here until a later confirmation, then answered by itself; D's popup must stay for you.",
      when = withThird(armQueue), wait = queueDone, timeout = 300, check = queueCheck, leave = disarmAuto },
    { text = "Did D's popup stay up for you to decide? (Decline it)", ask = true, when = withThird() },
    { text = "Press Convert (this click).", button = "Convert", run = function() convert("click"); return true end },
    { text = "Waiting for the raid.", wait = convertVerdict, timeout = 30, check = convertVerdict },
    { text = "On B: press Read (a raid, not assistant). Then Next." },
    { text = "Make B an assistant (right-click B in the raid frame), then press Read B. On B: press Read.",
      button = "Read B", run = readPeerRole },
    { text = "Leave the group, then /reload BOTH clients to save the results.", reload = true },
})

local SUGGERER = steps("suggerer", {
    title = "Core invites (#107): M7 on B, the suggestions and B's rights",
    rev = 4,
    { text = "With a third character C, name it here first: /fp partout tiers <C's First Surname> (none: the\n"
        .. "suggestion steps are passed over). In A's party, press Read.", when = begin,
      button = "Read", run = function() return readRights("party") end },
    { text = "Press Suggest: InviteUnit(C) from this click.", button = "Suggest", when = withThird(),
      run = function() return invite(L.state.third, "suggest-click", "click") end, produces = "suggest-click" },
    { text = "Press Suggest in 5 s: from a timer.", button = "Suggest in 5 s", run = suggestTimer, when = withThird(),
      produces = "suggest-timer" },
    { text = "Waiting for the timed suggestion to go.", wait = suggestSent, timeout = SUGGEST_WAIT, check = suggestSent,
      leave = cancelTimers, when = withThird() },
    { text = "Optional (D): press Suggest, then type /invite D. Skip otherwise.", button = "Suggest", when = withThird(),
      run = function() return invite(L.state.third, "suggest-queue", "click") end, produces = "suggest-queue" },
    { text = "When A has converted to a raid: press Read.", button = "Read", run = function() return readRights("raid") end },
    { text = "When A has made you an assistant: press Read.", button = "Read",
      run = function() return readRights("raid, assistant") end },
    { text = "Type /reload to save the results.", reload = true },
})

local SOCIAL = steps("social", {
    title = "Core invites (#107): M5 a tab and a page on the Social window",
    rev = 3,
    { text = "Open the Social window (O).", when = begin, wait = socialShown, timeout = 300, check = placeCheck,
      screenshot = "our tab under Blizzard's" },
    { text = "Click our tab (Parse Partout's emblem, under the last tab).", when = mark("pageShows"),
      wait = function() return advanced("pageShows") and S.page:IsShown(), "waiting for our page" end, timeout = 300,
      screenshot = "our page",
      check = function()
          return advanced("pageShows") and S.level ~= nil and S.level.ours > (tonumber(S.level.top) or 0),
              "level " .. show(S.level and S.level.ours) .. " over " .. show(S.level and S.level.top)
      end },
    { text = "Does our page cover the whole content area (nothing of Blizzard's showing through), with the window's tabs still clickable?",
      ask = true },
    { text = "Click the tab that is lit (Blizzard's selected one, under our page).",
      wait = function() return S.closedBy ~= nil, "waiting for our page to close" end, timeout = 300,
      check = function() return S.closedBy == "a pooled tab's click", show(S.closedBy) end },
    { text = "Click our tab, then another of Blizzard's tabs.", when = mark("pageShows"),
      wait = pageClosedBy(), timeout = 300, check = pageClosedBy("a pooled tab's click") },
    { text = "Close the window (Esc), then open it again (O).", when = mark("windowShows"),
      wait = function() return advanced("windowShows") and social():IsShown(), "waiting" end, timeout = 300,
      check = function()
          if not advanced("windowShows") then return false, "no reopening since the mark" end
          return placeCheck()
      end, screenshot = "after reopening" },
    { text = "Click our tab. Then press your Raid key (the bind that opens the Raid tab), or type /raidinfo.",
      when = mark("pageShows"), wait = pageClosedBy(), timeout = 300,
      check = function()
          local ok, d = pageClosedBy()()
          return ok, d .. ", window shown " .. show(social():IsShown())
      end },
    { text = "Did the window go to the Raid page (Yes), or close (No)?", ask = true },
    { text = "Open the window if needed, click our tab, then press Esc.", when = mark("pageShows"),
      wait = function() return advanced("pageShows") and not social():IsShown(), "waiting for the window to close" end,
      timeout = 300, check = function() return advanced("pageShows") and not social():IsShown(), "closed since the mark" end },
    { text = "Did one Esc close the whole window?", ask = true },
    { text = "Press Taint on: the taint log on (the value before saved first; read back; Retry until it is).",
      button = "Taint on", run = function() return taintStep(true) end },
    { text = "Open the window, click our tab, then Raid's tab, and use the Raid page a little "
        .. "(hover its buttons, open Raid Info). Then Next.\nStop or Back puts the taint log back as it was.",
      when = taintReady, check = taintReady },
    { text = "Press Taint off: the taint log back as it was (read back; Retry until it is).", button = "Taint off",
      run = function() return taintStep(false) end,
      leave = function(how) if how ~= "done" then restorePending("Taint off " .. how) end end },
    { text = "The counts.", auto = true, run = function()
          return true, string.format("window shows %d, rebuilds %d, FeatureAvailabilityChanged %d, open requests %d, pooled clicks %d, places %d",
              S.windowShows, S.rebuilds, S.feature, S.requests, S.pooledClicks, S.places)
      end },
    { text = "Type /reload to save the results (the session reads Logs\\taint.log).", reload = true },
})

NS._test = NS._test or {}
NS._test.invitations = { I = I, S = S, chat = chat, withThird = withThird, hasAlt = hasAlt, invite = invite, collected = collected, onRoster = onRoster,
    timerInvite = timerInvite, armReinvite = armReinvite, armInv = armInv, invCheck = invCheck, armAuto = armAuto,
    markConfirmations = markConfirmations, confirmations = confirmations, warnClick = warnClick, warnTimer = warnTimer,
    burstVerdict = burstVerdict, convertCheck = convertCheck, convertVerdict = convertVerdict, slotY = slotY, isInv = isInv,
    armPeer = armPeer, peerSet = peerSet, attach = attach, place = place, showPage = showPage, label = label,
    outcome = outcome, TERMINAL = TERMINAL, DECLINED = DECLINED, UNANSWERED = UNANSWERED, abandon = abandon,
    armQueue = armQueue, queueDone = queueDone, queueCheck = queueCheck, m1Check = m1Check, setTaintLog = setTaintLog,
    taintStep = taintStep, taintReady = taintReady, restorePending = restorePending, suggestTimer = suggestTimer,
    suggestSent = suggestSent, cancelTimers = cancelTimers, freshStart = freshStart, measure = measure,
    placeCheck = placeCheck, mark = mark, advanced = advanced, autoAnswered = autoAnswered, sentClean = sentClean,
    procedures = { invitations = INVITATIONS, avertir = AVERTIR, inv = INV, suggestions = SUGGESTIONS,
        suggerer = SUGGERER, social = SOCIAL },
    TIMER = TIMER, COLLECT = COLLECT, BURST = BURST, PACE = PACE, MARK = MARK }
