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
local MARK = "PartoutProbe"
local MAX_LINES = 300

local I = {
    peer = nil,          -- B's name, from its "test" whisper (memory only)
    awaitPeer = false,
    sends = {},          -- label -> { label, how, t, ok, err, target }
    bursts = {},         -- how -> { t, calls, failed, informs }
    lines = {},          -- { t, kind, text }: system lines and UI messages, labelled
    blocked = {},        -- { t, what }
    informs = 0,         -- CHAT_MSG_WHISPER_INFORM count (never the text)
    convert = nil,       -- { armed, how, t, ok, err, raidAfter }
    reinvite = nil,      -- { armed, wasGrouped }
    confirm = { party = 0, convert = 0 },
    inv = nil,           -- M6: { round, armed, result }
    auto = nil,          -- M7: { armed, hold, seen, answered, results, queue }
    received = {},       -- on B: the warnings received, how -> count
    gen = 0,             -- bumped when a procedure is abandoned: older timers do nothing
    lastInviteB = nil,   -- the label of the last invite to B
    joins = {},          -- { t, after }: B seen joining, after which invite
    grouped = false,     -- B in the group at the last roster update
}

local function now() return GetTime() end

-- A timer that does nothing once the procedure was stopped or stepped back.
local function later(secs, fn)
    local g = I.gen
    C_Timer.After(secs, function() if I.gen == g then fn() end end)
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

-- An invite, recorded under `label`: to B, the alt, the third or the made-up name only.
local function invite(name, label, how)
    if not knownTarget(name, true) then
        say("REFUSED an invite to " .. who(name) .. " (" .. label .. ")")
        return false
    end
    local s = { label = label, how = how, t = now(), target = who(name), lines0 = #I.lines, informs0 = I.informs }
    I.sends[label] = s
    if same(name, I.peer) then I.lastInviteB = label end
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
-- and its arguments' labels, or its shape.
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
    local line = { t = now(), text = kind .. " " .. l, global = g, aboutB = aboutB }
    I.lines[#I.lines + 1] = line
    if #I.lines > MAX_LINES then table.remove(I.lines, 1) end
    say("LINE " .. line.text)
end

-- The lines since a send, with their age after it.
local function since(t)
    local out = {}
    for _, l in ipairs(I.lines) do
        if l.t >= t then out[#out + 1] = string.format("+%.1fs %s", l.t - t, l.text) end
    end
    return out
end
local function blockedSince(t)
    local n = 0
    for _, b in ipairs(I.blocked) do if b.t >= t then n = n + 1 end end
    return n
end

-- A wait: done once `secs` passed after the send `label` (or `need` lines came
-- after at least 2 s). Its detail: the call, the lines, blocked actions.
local function collected(label, secs, need)
    return function()
        local s = I.sends[label]
        if not s then return false, "waiting for the send" end
        local lines, age = since(s.t), now() - s.t
        local done = age >= (secs or COLLECT) or (need and #lines >= need and age >= 2)
        if not done then return false, string.format("%d line(s), %.0f s", #lines, age) end
        return true, string.format("call %s, %d line(s): %s; blocked %d", s.ok and "ok" or ("ERROR " .. show(s.err)),
            #lines, #lines > 0 and table.concat(lines, " | ") or "none", blockedSince(s.t))
    end
end
-- A wait for the outcome of the invite `label`: done on a line about B after
-- the send that isn't the invite's own acknowledgement (ERR_INVITE_PLAYER_S),
-- else after the whole `secs`. A line that names nobody, or someone else, or
-- can't be matched to a global, is never taken as B's outcome (Codex, #110).
local function outcome(label, secs)
    local full = collected(label, secs)
    return function()
        local s = I.sends[label]
        if not s then return false, "waiting for the send" end
        for _, l in ipairs(I.lines) do
            if l.t >= s.t and l.aboutB and l.global ~= "ERR_INVITE_PLAYER_S" then
                local _, detail = collected(label, 0)()
                return true, "B's outcome " .. l.text .. "; " .. detail
            end
        end
        return full()
    end
end
local function sentClean(label)
    return function()
        local s = I.sends[label]
        if not s then return false, "no send" end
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
    local c = { how = how, t = now() }
    I.convert = c
    local ok, err = Probe:Try("C_PartyInfo.ConvertToRaid (" .. how .. ")", get("C_PartyInfo.ConvertToRaid"))
    c.ok, c.err = ok, (not ok) and err or nil
    if inRaid() then c.raidAfter = 0 end
    say("CONVERT from " .. how .. ": " .. (ok and "no error" or ("ERROR " .. show(err))) .. ", in a raid at once "
        .. show(c.raidAfter == 0) .. ", " .. context())
end

local function onRoster()
    local inNow = peerInGroup()
    if inNow and not I.grouped then
        I.joins[#I.joins + 1] = { t = now(), after = I.lastInviteB }
        say("B joined, after the invite " .. show(I.lastInviteB))
    end
    I.grouped = inNow
    local c = I.convert
    if c and c.armed and not inRaid() and peerInGroup() then
        c.armed = false
        convert("GROUP_ROSTER_UPDATE")
    elseif c and c.t and not c.raidAfter and inRaid() then
        c.raidAfter = now() - c.t
        say(string.format("IsInRaid true %.2f s after the convert (%s)", c.raidAfter, c.how))
    end
    local r = I.reinvite
    if r and r.armed then
        if peerInGroup() then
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
    if not (v and v.armed) then return end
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

local function readConfirmation()
    local okN, invite = Probe:Try("GetNextPendingInviteConfirmation", get("GetNextPendingInviteConfirmation"))
    if not okN or invite == nil then return nil end
    local r = Probe.Pack(Probe:Try("GetInviteConfirmationInfo", get("GetInviteConfirmationInfo"), invite))
    return { invite = invite, ok = r[1], type = r[2], name = r[3], guid = r[4], rolesInvalid = r[5], willConvert = r[6] }
end

local function onConfirmation()
    local a = I.auto or { seen = 0, answered = 0, results = {} }
    I.auto = a
    a.seen = a.seen + 1
    local c = readConfirmation()
    local suggest = rawget(_G, "LE_INVITE_CONFIRMATION_SUGGEST")
    local tg = thirdGuid()
    local res = { n = a.seen, armed = a.armed == true }
    if c then
        res.invite = secret(c.invite) and "<secret>" or Probe.Shape(c.invite)
        res.type = show(c.type) .. (suggest ~= nil and c.type == suggest and " (SUGGEST)" or "")
        res.name = secret(c.name) and "<secret>" or who(c.name)
        res.guid = secret(c.guid) and "<secret>" or Probe.Shape(c.guid)
        res.third = tg ~= nil and plainString(c.guid) and c.guid == tg
    end
    local function answer()
        local ok, err = Probe:Try("RespondToInviteConfirmation (event)", get("RespondToInviteConfirmation"), c.invite, true)
        res.answered, res.err = ok, (not ok) and show(err) or nil
        if ok then a.answered = a.answered + 1 end
        return ok
    end
    if a.armed and c and suggest ~= nil and c.type == suggest and res.third then
        local q = a.queue
        if not (a.hold and q) then
            answer()
        elseif not q.first then
            -- The queue test: C's is held until a second confirmation is queued behind it.
            q.first = c.invite
            res.held = true
        elseif c.invite == q.first and a.seen - (a.base or 0) >= 2 and not q.answered then
            q.answered = answer()
            -- What is left at the head once C's is answered: D's, still pending?
            local d = readConfirmation()
            q.after = d and { invite = secret(d.invite) and "<secret>" or Probe.Shape(d.invite),
                third = plainString(d.guid) and d.guid == tg, same = d.invite == q.first } or "none"
            q.verified = q.answered and d ~= nil and not q.after.third
            say("QUEUE: C's answered " .. show(q.answered) .. "; then the head " .. (d and (show(q.after.invite)
                .. ", the third's " .. show(q.after.third) .. ", C's again " .. show(q.after.same)) or "none")
                .. "; D kept " .. show(q.verified))
        end
    end
    a.results[#a.results + 1] = res
    say(string.format("GROUP_INVITE_CONFIRMATION #%d: queue head %s, type %s, name %s, guid %s, the third's %s; armed %s, answered %s%s",
        res.n, show(res.invite), show(res.type), show(res.name), show(res.guid), show(res.third), show(res.armed),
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
    local b = { t = now(), calls = 0, failed = 0, informs = I.informs, lines0 = #I.lines }
    I.bursts[how] = b
    I.sends["burst-" .. how] = { label = "burst-" .. how, how = how, t = b.t, ok = true }
    return b
end
local function burstSend(b, chatType, text, target, how)
    local ok, err = chat(text, chatType, target, how)
    b.calls = b.calls + 1
    if not ok then
        b.failed = b.failed + 1
        I.sends["burst-" .. how].ok = false
        I.sends["burst-" .. how].err = err
    end
end

local function warnClick()
    if not I.peer then return false, "no B: whisper test first" end
    local b = burstRecord("click")
    burstSend(b, "PARTY", MARK .. " : ligne de groupe (le substitut de la ligne de guilde)", nil, "click")
    for n = 1, BURST do burstSend(b, "WHISPER", warnText(n, "clic"), I.peer, "click") end
    say(string.format("WARN click: %d calls, %d failed, %s", b.calls, b.failed, context()))
    return b.failed == 0, b.calls .. " calls"
end

local function warnTimer()
    if not I.peer then return false, "no B: whisper test first" end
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
        if not b then return false, "no burst" end
        local left = I.informs - b.informs
        local lines = since(b.t)
        return b.failed == 0 and left >= BURST and blockedSince(b.t) == 0,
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

-- Our tab under the last pooled one; what Blizzard's tabs and ours measure.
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
    local low
    for _, t in ipairs(list) do
        local b = t:GetBottom()
        if type(b) == "number" and (not low or b < low) then low = b end
    end
    local top = S.tab:GetTop()
    S.gap = (type(low) == "number" and type(top) == "number") and (low - top) or nil
    S.count = #list
    say(string.format("PLACE (%s): %d pooled tabs, %s high, our tab at %s, gap under the lowest %s px", why, #list,
        show(h), show(slotY(#list, h)), S.gap and string.format("%.1f", S.gap) or "?"))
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
    local label = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    label:SetPoint("CENTER")
    label:SetText("PartoutProbe : page de test (#107)")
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

-- Artisans.lua's pattern: each write read back (SetCVar's `success` can be
-- false), the value found before kept until its restore reads back.
local function setTaintLog(on)
    local db = PartoutProbeDB
    local getC, setC = get("C_CVar.GetCVar"), get("C_CVar.SetCVar")
    local function read()
        local ok, v = pcall(getC or error, "taintLog")
        return ok and v ~= nil and tostring(v) or nil
    end
    local want
    if on then
        if db and db.invTaintPrev == nil then db.invTaintPrev = read() or "0" end
        want = "1"
    else
        want = db and db.invTaintPrev or "0"
    end
    local okS, success = pcall(setC or error, "taintLog", want)
    local is = read()
    if not (okS and success ~= false and is == want) then
        local why = string.format("taintLog not set to %s: SetCVar %s, reads %s", want,
            okS and show(success) or ("threw " .. show(success)), show(is))
        say(why)
        return false, why
    end
    if not on and db then db.invTaintPrev = nil end
    say("taintLog " .. is)
    return true, "taintLog " .. is
end
-- A taint button's step stays (Retry) until the write reads back.
local function taintStep(on)
    local ok, text = setTaintLog(on)
    if not ok then error(text, 0) end
    return true, text
end

--------------------------------------------------------------------------------
-- A procedure abandoned (Stop, Back, another started): nothing armed stays
--------------------------------------------------------------------------------

local function disarmAuto() if I.auto then I.auto.armed, I.auto.hold = false, false end end

local function abandon(how)
    I.gen = I.gen + 1
    I.awaitPeer = false
    if I.inv then I.inv.armed = false end
    if I.reinvite then I.reinvite.armed = false end
    if I.convert then I.convert.armed = false end
    disarmAuto()
    local db = PartoutProbeDB
    if db and db.invTaintPrev ~= nil then setTaintLog(false) end
    say("left by " .. show(how) .. ": every arm and pending timer ended")
end

local ABANDON = { stopped = true, back = true }
-- Probe:Steps, each step's leave ending what is armed when the procedure is
-- stopped or stepped back (its own leave first).
local function steps(name, def)
    for _, st in ipairs(def) do
        local own = st.leave
        st.leave = function(how)
            if own then own(how) end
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
    end
end)
Probe:RegisterEvents(frame, { "CHAT_MSG_WHISPER", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID",
    "CHAT_MSG_RAID_LEADER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_SYSTEM", "UI_ERROR_MESSAGE", "UI_INFO_MESSAGE",
    "GROUP_ROSTER_UPDATE", "INVITE_TO_PARTY_CONFIRMATION", "CONVERT_TO_RAID_CONFIRMATION", "GROUP_INVITE_CONFIRMATION",
    "PARTY_INVITE_REQUEST", "SOCIAL_UI_SYSTEM_STATUS_UPDATED" })

L.onBlocked(function(event, addon, func)
    I.blocked[#I.blocked + 1] = { t = now(), what = show(event) .. " " .. show(func) }
end)

--------------------------------------------------------------------------------
-- Step helpers
--------------------------------------------------------------------------------

local function armPeer()
    I.awaitPeer, I.peer = true, nil
    I.joins, I.lastInviteB, I.grouped = {}, nil, false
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
local function hasAlt() return plainString(L.state.alt), "no offline alt: /fp partout alt <First Surname>" end
local function inviteB(label, how) return function() return invite(I.peer, label, how or "click") end end

local function timerInvite()
    if not I.peer then return false, "no B: whisper test first" end
    local peer = I.peer
    I.convert = { armed = true }
    I.sends.timer = nil
    later(TIMER, function() invite(peer, "timer", "C_Timer " .. TIMER .. " s after the click") end)
    say("timer started: the invite in " .. TIMER .. " s; the convert armed for B's join")
    return true, "started"
end

local function convertVerdict()
    local c = I.convert
    if not (c and c.t) then return false, "no convert yet" end
    if c.raidAfter then
        return true, string.format("raid %.2f s after the convert from %s", c.raidAfter, c.how)
    end
    if now() - c.t >= CONVERT_WAIT then return true, "no raid " .. CONVERT_WAIT .. " s after the convert from " .. c.how end
    return false, "waiting for IsInRaid"
end
local function convertCheck()
    local c = I.convert
    return c ~= nil and c.ok == true and c.raidAfter ~= nil, c and ("from " .. show(c.how) .. ", call " .. show(c.ok)
        .. ", raid after " .. show(c.raidAfter)) or "no convert"
end

local function armReinvite()
    I.reinvite = { armed = true, wasGrouped = peerInGroup() }
    I.sends.event = nil
    return true
end

local function armInv(round)
    return function()
        I.inv = { round = round, armed = true }
        return true
    end
end
local function invDone(round)
    return function()
        local v = I.inv
        if not (v and v.round == round and v.result) then return false, "waiting for B's \"inv\"" end
        local s = I.sends["inv-" .. round]
        if s and now() - s.t < 3 then return false, "collecting" end
        return true, "taken"
    end
end
local function invCheck(round)
    return function()
        local r = I.inv and I.inv.result
        if not r then return false, "nothing" end
        local s = I.sends["inv-" .. round]
        return r.word and r.resolved and s ~= nil and s.ok == true and blockedSince(s.t) == 0,
            string.format("text %s, sender %s, guid %s, whole word %s, resolved %s, invite %s, blocked %d", r.text, r.sender,
                r.guid, show(r.word), show(r.resolved), s and show(s.ok) or "none", s and blockedSince(s.t) or 0)
    end
end

local function armAuto()
    I.auto = I.auto or { seen = 0, answered = 0, results = {} }
    I.auto.armed, I.auto.base, I.auto.answeredBase = true, I.auto.seen, I.auto.answered
    return true
end
local function confirmations(n)
    return function()
        local a = I.auto or { seen = 0 }
        local base = a.base or 0
        if a.seen - base >= n then
            local r = a.results[#a.results]
            return true, string.format("%d confirmation(s); last: type %s, name %s, guid %s, the third's %s, answered %s",
                a.seen - base, show(r.type), show(r.name), show(r.guid), show(r.third), show(r.answered))
        end
        return false, "waiting for GROUP_INVITE_CONFIRMATION"
    end
end
local function markConfirmations()
    I.auto = I.auto or { seen = 0, answered = 0, results = {} }
    I.auto.base, I.auto.armed = I.auto.seen, false
    return true
end
-- M7's queue: C's suggestion held until a second confirmation is queued
-- behind it, then answered; D's must be what is left at the head.
local function armQueue()
    armAuto()
    I.auto.hold, I.auto.queue = true, {}
    return true
end
local function queueDone()
    local q = I.auto and I.auto.queue
    if q and q.answered ~= nil then return true, "C's answered " .. show(q.answered) end
    if q and q.first then return false, "C's held, waiting for D's behind it" end
    return false, "waiting for C's suggestion"
end
local function queueCheck()
    local q = I.auto and I.auto.queue
    if not q then return false, "no queue test" end
    return q.verified == true, string.format("C's held %s, answered %s, then at the head %s",
        show(q.first ~= nil), show(q.answered), type(q.after) == "table"
            and (show(q.after.invite) .. " (the third's " .. show(q.after.third) .. ")") or show(q.after))
end

-- An arm that ends with its step, however it is left.
local function disarmReinvite() if I.reinvite then I.reinvite.armed = false end end
local function disarmInv() if I.inv then I.inv.armed = false end end
local function disarmConvert() if I.convert then I.convert.armed = false end end
-- M1's two paths, each recorded: did B join after that invite?
local function joinedAfter(label)
    for _, j in ipairs(I.joins) do if j.after == label then return true end end
    return false
end
local function m1Check(label)
    return function()
        local s = I.sends[label]
        local joined = joinedAfter(label)
        return s ~= nil and s.ok == true and joined, string.format("invite %s, B joined after it %s",
            s and show(s.ok) or "never sent", show(joined))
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

local function suggestTimer()
    local third = L.state.third
    if not plainString(third) then return false, "no third: /fp partout tiers <First Surname>" end
    later(TIMER, function() invite(third, "suggest-timer", "C_Timer " .. TIMER .. " s after the click") end)
    return true, "started"
end

local function socialShown()
    local f = social()
    if not attach() then return false, "waiting for the Social window" end
    return f:IsShown() and S.places > 0, "waiting for the window"
end
local function placeCheck()
    return S.gap ~= nil and math.abs(S.gap - SLOT_GAP) <= 1.5, string.format("%s pooled tabs, gap %s px",
        show(S.count), S.gap and string.format("%.1f", S.gap) or "?")
end
local function mark(key) return function() S[key .. "Base"] = S[key]; return true end end

--------------------------------------------------------------------------------
-- The procedures
--------------------------------------------------------------------------------

local SETUP = "Both accounts: deploy with -Probe and /reload. B on its main, in the guild. Nobody in a group, "
    .. "out of combat and instances.\nOptional: /fp partout alt <First Surname> names your offline alt (the offline cases).\n"
    .. "From B, whisper this character: test"

local function grouped_(what) return function() return peerInGroup(), "B isn't in the group: " .. what end end

local INVITATIONS = steps("invitations", {
    title = "Core invites (#107): M1 the invite from a timer and an event, M2 the convert, M4 what comes back",
    rev = 2,
    { text = SETUP, when = armPeer, wait = peerSet, timeout = 600 },
    { text = "Press Invite in 5 s: InviteUnit(B) from a timer 5 s after this click.\n"
        .. "When B joins, this client converts the group to a raid from GROUP_ROSTER_UPDATE (no click).",
      button = "Invite in 5 s", run = timerInvite },
    { text = "Waiting for the timer's invite, then 10 s of what comes back.", wait = collected("timer"), timeout = 30,
      check = sentClean("timer") },
    { text = "On B: did the invite appear? Accept it.", ask = true },
    { text = "Waiting for B in the group (the timer's invite).", wait = waitFor(grouped, "B in the group"), timeout = 60,
      check = m1Check("timer") },
    { text = "B didn't join from the timer's invite. Press Invite (from this click); on B, accept.\n"
        .. "The convert stays armed for B's join.", when = absent, button = "Invite", run = inviteB("timer-click") },
    { text = "Waiting for B to join and the convert from the event.", wait = convertVerdict, timeout = 120,
      leave = disarmConvert },
    { text = "No raid from the event. Press Convert: ConvertToRaid from this click.",
      when = function() return not inRaid() and peerInGroup(), "already a raid (or B isn't here)" end,
      button = "Convert", run = function() convert("click"); return true end },
    { text = "Waiting for the raid.", when = function() return I.convert and I.convert.how == "click", "no click convert" end,
      wait = convertVerdict, timeout = 30 },
    { text = "The convert's verdict.", auto = true, run = function() return true end, check = convertCheck },
    { text = "On B: leave the group.\nThis client invites B again from its first GROUP_ROSTER_UPDATE without B (no click).",
      when = armReinvite, wait = collected("event"), timeout = 180, check = sentClean("event"), leave = disarmReinvite },
    { text = "On B: did the invite appear? Accept it.", ask = true },
    { text = "Waiting for B in the group (the event's invite).", wait = waitFor(grouped, "B in the group"), timeout = 60,
      check = m1Check("event") },
    { text = "B didn't join from the event's invite. Press Invite (from this click); on B, accept.", when = absent,
      button = "Invite", run = inviteB("event-click") },
    { text = "Waiting for B in the group.", wait = waitFor(grouped, "B in the group"), timeout = 120 },
    { text = "M4. Press Invite: B is already in your group.", when = grouped_("no \"already in a group\" case"),
      button = "Invite", run = inviteB("already") },
    { text = "Collecting.", when = grouped_("nothing sent"), wait = collected("already"), timeout = 30 },
    { text = "On B: leave the group.", wait = waitFor(solo, "out of the group"), timeout = 120 },
    { text = "Press Invite, then on B press Decline.", button = "Invite", run = inviteB("declined") },
    { text = "Waiting for the decline's line (a line about B; else the full 90 s).", wait = outcome("declined", 90),
      timeout = 120 },
    { text = "Press Invite: a made-up name nobody has.", button = "Invite",
      run = function() return invite(L.NOBODY, "nobody", "click") end },
    { text = "Collecting.", wait = collected("nobody"), timeout = 30 },
    { text = "Press Invite: your offline alt.", when = hasAlt, button = "Invite",
      run = function() return invite(L.state.alt, "offline", "click") end },
    { text = "Collecting.", when = hasAlt, wait = collected("offline"), timeout = 30 },
    { text = "Press Invite, and on B leave the popup alone (don't answer).\nThe next step waits up to 4 min for it to expire.",
      button = "Invite", run = inviteB("unanswered") },
    { text = "Waiting for the invite to expire: a line about B other than the invite's own, else the full 4 min.\n"
        .. "Watch B's popup: note roughly when it goes.", wait = outcome("unanswered", 240), timeout = 260 },
    { text = "On B: did the popup go away by itself?", ask = true },
    { text = "Press Invite. On B leave the popup alone.", button = "Invite", run = inviteB("pending1") },
    { text = "Press Invite again, while the first is pending.", button = "Invite again", run = inviteB("pending2") },
    { text = "Collecting.", wait = collected("pending2"), timeout = 30 },
    { text = "On B: is there only one invite popup?", ask = true },
    { text = "On B: decline it. Then press Invite here and leave B's new popup alone.", button = "Invite",
      run = inviteB("reload") },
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
    rev = 2,
    { text = SETUP, when = armPeer, wait = peerSet, timeout = 600 },
    { text = "Press Invite (this click). On B, accept.", button = "Invite", run = inviteB("group") },
    { text = "Waiting for B in the group.", wait = waitFor(grouped, "B in the group"), timeout = 120 },
    { text = "Press Warn: from this one click, a party line, then " .. BURST .. " whispers to B.", button = "Warn",
      run = warnClick },
    { text = "Collecting.", wait = collected("burst-click"), timeout = 30, check = burstVerdict("click") },
    { text = "On B: did the party line and all " .. BURST .. " whispers arrive, numbered 1 to " .. BURST .. "?", ask = true },
    { text = "Press Warn from a timer: a party line, then a whisper every " .. PACE .. " s, " .. BURST .. " in all.",
      button = "Warn (timer)", run = warnTimer },
    { text = "Collecting.", wait = collected("burst-timer", COLLECT + PACE * (BURST + 1)), timeout = 40,
      check = burstVerdict("timer") },
    { text = "On B: did the party line and all " .. BURST .. " paced whispers arrive?", ask = true },
    { text = "Press Whisper: one to your offline alt.", when = hasAlt, button = "Whisper",
      run = function()
          I.sends.offlineWhisper = { label = "offlineWhisper", how = "click", t = now() }
          local ok, err = chat(MARK .. " : chuchotement hors ligne", "WHISPER", L.state.alt, "click")
          I.sends.offlineWhisper.ok, I.sends.offlineWhisper.err = ok, err
          return ok
      end },
    { text = "Collecting.", when = hasAlt, wait = collected("offlineWhisper"), timeout = 30 },
    { text = "Leave the group, then /reload BOTH clients to save the results (B's counts are in its log).", reload = true },
})

local INV = steps("inv", {
    title = "Core invites (#107): M6 an \"inv\" whisper, from an alt and from a main",
    rev = 2,
    { text = "On B: log onto an alt that is in the guild (not your main). Nobody in a group.\nFrom B's alt, whisper this character: test",
      when = armPeer, wait = peerSet, timeout = 900 },
    { text = "From B's alt, whisper this character: inv\nThis client reads it and invites from the whisper's handler.",
      when = armInv("alt"), wait = invDone("alt"), timeout = 300, check = invCheck("alt"), leave = disarmInv },
    { text = "On B's alt: did the invite arrive? Decline it.", ask = true },
    { text = "On B: log onto your main. From it, whisper this character: test", when = armPeer, wait = peerSet, timeout = 900 },
    { text = "From B's main, whisper this character: inv", when = armInv("main"), wait = invDone("main"), timeout = 300,
      check = invCheck("main"), leave = disarmInv },
    { text = "On B's main: did the invite arrive? Decline it.", ask = true },
    { text = "Type /reload to save the results.", reload = true },
})

local SUGGESTIONS = steps("suggestions", {
    title = "Core invites (#107): M7 a suggested invite, answered from the event",
    rev = 2,
    { text = "Needs a third character C, online, not in a group, who agreed (asked by whisper, never in guild chat).\n"
        .. "Here and on B: /fp partout tiers <C's First Surname>.\nFrom B, whisper this character: test",
      when = armPeer, wait = thirdSet, timeout = 900 },
    { text = "Press Invite (this click). On B, accept.", button = "Invite", run = inviteB("group") },
    { text = "Waiting for B in the group.", wait = waitFor(grouped, "B in the group"), timeout = 120 },
    { text = "B's role as this client sees it.", auto = true, run = readPeerRole },
    { text = "On B: /fp steps partout suggerer, then press Read there. Then Next here." },
    { text = "On B: press Suggest (from a click). Don't answer the popup here yet.", when = markConfirmations,
      wait = confirmations(1), timeout = 300 },
    { text = "Did Blizzard's popup show here, asking to invite C?", ask = true, screenshot = "suggestion popup" },
    { text = "Ask C by whisper: did C get an invite before you answered? (Yes: C got one already)", ask = true },
    { text = "Decline the popup here. Then Next." },
    { text = "Auto-answer armed. On B: press Suggest in 5 s (a timer).", when = armAuto, wait = confirmations(1),
      timeout = 300, leave = disarmAuto,
      check = function() return I.auto.answered > (I.auto.answeredBase or 0), "answered " .. I.auto.answered end },
    { text = "Did the popup here close by itself, or never show?", ask = true },
    { text = "Ask C: did the invite arrive? (C declines it)", ask = true },
    { text = "Optional, with a fourth character D who agreed (Skip otherwise): on B press Suggest (C), then type /invite D.\n"
        .. "C's is held here until D's is queued behind it, then answered by itself; D's popup must stay for you.",
      when = armQueue, wait = queueDone, timeout = 300, check = queueCheck, leave = disarmAuto },
    { text = "Did D's popup stay up for you to decide? (Decline it)", ask = true },
    { text = "Press Convert (this click).", button = "Convert", run = function() convert("click"); return true end },
    { text = "Waiting for the raid.", wait = convertVerdict, timeout = 30 },
    { text = "On B: press Read (a raid, not assistant). Then Next." },
    { text = "Make B an assistant (right-click B in the raid frame), then press Read B. On B: press Read.",
      button = "Read B", run = readPeerRole },
    { text = "Leave the group, then /reload BOTH clients to save the results.", reload = true },
})

local SUGGERER = steps("suggerer", {
    title = "Core invites (#107): M7 on B, the suggestions and B's rights",
    rev = 2,
    { text = "Name C here: /fp partout tiers <C's First Surname>. In A's party, press Read.", button = "Read",
      run = function() return readRights("party") end },
    { text = "Press Suggest: InviteUnit(C) from this click.", button = "Suggest",
      run = function() return invite(L.state.third, "suggest-click", "click") end },
    { text = "Press Suggest in 5 s: from a timer.", button = "Suggest in 5 s", run = suggestTimer },
    { text = "Optional (D): press Suggest, then type /invite D. Skip otherwise.", button = "Suggest",
      run = function() return invite(L.state.third, "suggest-queue", "click") end },
    { text = "When A has converted to a raid: press Read.", button = "Read", run = function() return readRights("raid") end },
    { text = "When A has made you an assistant: press Read.", button = "Read",
      run = function() return readRights("raid, assistant") end },
    { text = "Type /reload to save the results.", reload = true },
})

local SOCIAL = steps("social", {
    title = "Core invites (#107): M5 a tab and a page on the Social window",
    rev = 2,
    { text = "Open the Social window (O).", wait = socialShown, timeout = 300, check = placeCheck,
      screenshot = "our tab under Blizzard's" },
    { text = "Click our tab (Parse Partout's emblem, under the last tab).", when = mark("pageShows"),
      wait = function() return S.page ~= nil and S.page:IsShown(), "waiting for our page" end, timeout = 300,
      screenshot = "our page",
      check = function() return S.level ~= nil and S.level.ours > (tonumber(S.level.top) or 0), "level " .. show(S.level and S.level.ours) .. " over " .. show(S.level and S.level.top) end },
    { text = "Does our page cover the whole content area (nothing of Blizzard's showing through), with the window's tabs still clickable?",
      ask = true },
    { text = "Click the tab that is lit (Blizzard's selected one, under our page).",
      wait = function() return not S.page:IsShown(), "waiting for our page to close" end, timeout = 300,
      check = function() return S.closedBy == "a pooled tab's click", show(S.closedBy) end },
    { text = "Click our tab, then another of Blizzard's tabs.", when = mark("pageShows"),
      wait = function() return S.pageShows > S.pageShowsBase and not S.page:IsShown(), "waiting" end, timeout = 300,
      check = function() return S.closedBy == "a pooled tab's click", show(S.closedBy) end },
    { text = "Close the window (Esc), then open it again (O).", when = mark("windowShows"),
      wait = function() return S.windowShows > S.windowShowsBase and social():IsShown(), "waiting" end, timeout = 300,
      check = placeCheck, screenshot = "after reopening" },
    { text = "Click our tab. Then press your Raid key (the bind that opens the Raid tab), or type /raidinfo.",
      when = mark("pageShows"),
      wait = function() return S.pageShows > S.pageShowsBase and not S.page:IsShown(), "waiting" end, timeout = 300,
      check = function() return S.closedBy ~= nil, show(S.closedBy) .. ", window shown " .. show(social():IsShown()) end },
    { text = "Did the window go to the Raid page (Yes), or close (No)?", ask = true },
    { text = "Open the window if needed, click our tab, then press Esc.", when = mark("pageShows"),
      wait = function() return S.pageShows > S.pageShowsBase and not social():IsShown(), "waiting for the window to close" end,
      timeout = 300 },
    { text = "Did one Esc close the whole window?", ask = true },
    { text = "Press Taint on: the taint log on (read back; Retry until it is).", button = "Taint on",
      run = function() return taintStep(true) end },
    { text = "Open the window, click our tab, then Raid's tab, and use the Raid page a little "
        .. "(hover its buttons, open Raid Info). Then Next.\nStop or Back puts the taint log back as it was." },
    { text = "Press Taint off: the taint log back as it was (read back; Retry until it is).", button = "Taint off",
      run = function() return taintStep(false) end },
    { text = "The counts.", auto = true, run = function()
          return true, string.format("window shows %d, rebuilds %d, FeatureAvailabilityChanged %d, open requests %d, pooled clicks %d, places %d",
              S.windowShows, S.rebuilds, S.feature, S.requests, S.pooledClicks, S.places)
      end },
    { text = "Type /reload to save the results (the session reads Logs\\taint.log).", reload = true },
})

NS._test = NS._test or {}
NS._test.invitations = { I = I, S = S, chat = chat, invite = invite, collected = collected, onRoster = onRoster,
    timerInvite = timerInvite, armReinvite = armReinvite, armInv = armInv, invCheck = invCheck, armAuto = armAuto,
    markConfirmations = markConfirmations, confirmations = confirmations, warnClick = warnClick, warnTimer = warnTimer,
    burstVerdict = burstVerdict, convertCheck = convertCheck, slotY = slotY, isInv = isInv, armPeer = armPeer,
    peerSet = peerSet, attach = attach, place = place, showPage = showPage, label = label,
    outcome = outcome, abandon = abandon, armQueue = armQueue, queueDone = queueDone, queueCheck = queueCheck,
    m1Check = m1Check, setTaintLog = setTaintLog, taintStep = taintStep, suggestTimer = suggestTimer,
    procedures = { invitations = INVITATIONS, avertir = AVERTIR, inv = INV, suggestions = SUGGESTIONS,
        suggerer = SUGGERER, social = SOCIAL },
    TIMER = TIMER, COLLECT = COLLECT, BURST = BURST, PACE = PACE, MARK = MARK }
