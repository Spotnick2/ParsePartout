-- Groupes.lua: the guild group board's protocol core (#6). docs/GROUPES.md
-- holds the rules; this file is them, with every client call injected
-- (Versions.lua's pattern), so several cores run on one simulated guild in
-- tests. Pure: loaded with every global forbidden in its tests. GroupesLive.lua
-- (PR C) builds the real one; until then nothing in game creates a core.
--
-- What travels (Wire lines on the ParsePartout prefix):
--   GL listing    id rev kind activity need size minLevel age note   GUILD; WHISPER answering GQ
--   GX taken down id reason                                           GUILD
--   GQ "send me your entries"                                         GUILD
--   GA apply      id op role note                                     WHISPER to the leader
--   GW withdraw   id op                                               WHISPER to the leader
--   GR answer     id op code                                          WHISPER to the applicant
--   LF available  id rev kind activity roles age note                 GUILD; WHISPER answering GQ
--   LX lowered    id                                                  GUILD
-- Only identity and counts travel: level, class and main come from the
-- receiver's roster. Serials (id, rev, op) are compared only between messages
-- of the same sender.
--
-- Text is French first: notes carry é, à, œ, ’ and « ». Every pattern on a
-- note uses explicit byte ranges (never %s, %c, %a: under a Latin-1 C locale
-- %s matches 0xA0, the second byte of "à"), and limits count characters.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Groupes = {}
PP.Groupes = Groupes

Groupes.KINDS = { "GL", "GX", "GQ", "GA", "GW", "GR", "LF", "LX" }

Groupes.REFRESH = 180           -- s between two copies of an unchanged entry
Groupes.EXPIRY = 420            -- s unheard before an entry expires on the others
Groupes.EDIT_GAP = 10           -- s between two copies of a changing entry
Groupes.LIFETIME = 3600         -- s an entry lives on its owner's side
Groupes.EXTEND_WINDOW = 600     -- s before the end when Prolonger is offered
Groupes.RECORD_KEEP = 600       -- s a record outlives its entry's end or expiry
Groupes.MAX_LISTINGS, Groupes.MAX_FLAGS = 50, 100
Groupes.BUDGET, Groupes.BUDGET_WINDOW = 20, 60     -- board messages per sender per window
Groupes.QUERY_GAP = 300         -- s since the last GQ before the page asks again
Groupes.QUERY_GAP_WORLD = 60    -- the same after a loading screen
Groupes.QUERY_MIN = 60          -- s between two GQ, whatever asks
Groupes.QUERY_RETRY = 60        -- s after a timed-out GQ before another
Groupes.SEND_TIMEOUT = 10       -- Comm.SEND_TIMEOUT: a GQ in flight at switch-off may still leave
Groupes.ANSWER_GAP = 60         -- s: one answer per asker
Groupes.ANSWERS_PER_MIN = 20
Groupes.JITTER_MIN, Groupes.JITTER_MAX = 0.5, 3
Groupes.APP_LIFETIME = 1800     -- s an application lives, both sides
Groupes.INVITE_WAIT = 120       -- s an invited row waits before Réinviter
Groupes.MAX_OPEN_APPS = 5
Groupes.APPLY_GAP = 10          -- s between two applications to one leader
Groupes.MAX_WAITING = 30        -- pending or invited rows on one listing
Groupes.ENDED_WINDOW = 60       -- s an ended application can still turn joined
Groupes.GHOST_GAP = 60          -- s between two GR c to one applicant
Groupes.REMOVAL_DEADLINE = 420  -- s a GX / LX is retried before it is given up
Groupes.NOTE_LISTING, Groupes.NOTE_APPLY, Groupes.NOTE_FLAG = 80, 40, 60

local ROLES = { "t", "h", "d" }
local KIND_OK = { d = true, r = true, a = true }
local REASONS = { x = true, f = true, e = true, l = true, r = true }
local CODES = { i = true, d = true, f = true, c = true }

--------------------------------------------------------------------------------
-- Text and fields
--------------------------------------------------------------------------------

-- A note as both sides keep it: control characters become spaces, every "|"
-- goes (no chat escape can be built from one), runs of spaces collapse, the
-- ends are trimmed, and at most `max` characters stay (a letter and its
-- combining accent are one). Stray bytes that aren't UTF-8 are dropped.
function Groupes.CleanNote(s, max)
    if type(s) ~= "string" then return "" end
    s = s:gsub("[%z\1-\31\127]", " ")
    s = s:gsub("|", "")
    s = s:gsub("  +", " ")
    local chars = PP.Wire.Graphemes(s)
    local first, last = 1, #chars
    while first <= last and chars[first] == " " do first = first + 1 end
    if max and last - first + 1 > max then last = first + max - 1 end
    while last >= first and chars[last] == " " do last = last - 1 end
    return table.concat(chars, "", first, last)
end

-- The next serial: never behind the clock (time() * 100) and always past the
-- last one this character allocated (saved: a /reload in the same second
-- can't reuse one).
function Groupes.NextSerial(t, last)
    return math.max(math.floor(t) * 100, (last or 0) + 1)
end

-- A group's capacity: the activity's maximum when positive, else 5 for a
-- dungeon, 40 for a raid, none for anything else (filled only by need).
function Groupes.Capacity(kind, max)
    if type(max) == "number" and max > 0 then return max end
    if kind == "d" then return 5 end
    if kind == "r" then return 40 end
    return nil
end

local function needTotal(n) return n.t + n.h + n.d end
local function needText(n) return n.t .. "/" .. n.h .. "/" .. n.d end
local function copyNeed(n) return { t = n.t, h = n.h, d = n.d } end

local function digits(s, maxLen)
    return type(s) == "string" and #s >= 1 and #s <= maxLen and not s:find("[^0-9]")
end
local function serial(s) return digits(s, 12) and tonumber(s) or nil end
local function int(s, lo, hi)
    if not digits(s, 7) then return nil end
    local n = tonumber(s)
    if n < lo or n > hi then return nil end
    return n
end
local function parseNeed(s)
    if type(s) ~= "string" then return nil end
    local t, h, d = s:match("^([0-9][0-9]?)/([0-9][0-9]?)/([0-9][0-9]?)$")
    if not t then return nil end
    t, h, d = tonumber(t), tonumber(h), tonumber(d)
    if t > 40 or h > 40 or d > 40 then return nil end
    return { t = t, h = h, d = d }
end
local function validRoles(s) return type(s) == "string" and s ~= "" and s:find("^t?h?d?$") ~= nil end

-- A message's fields, checked; nil when any is bad. Extra fields are ignored.
local PARSE = {
    GL = function(f)
        local m = { id = serial(f[1]), rev = serial(f[2]), kind = KIND_OK[f[3] or ""] and f[3],
                    activity = int(f[4], 0, 999999), need = parseNeed(f[5]), size = int(f[6], 1, 40),
                    minLevel = int(f[7], 0, 99), age = int(f[8], 0, 1440),
                    note = Groupes.CleanNote(f[9] or "", Groupes.NOTE_LISTING) }
        if not (m.id and m.rev and m.kind and m.activity and m.need and m.size and m.minLevel and m.age) then return nil end
        if m.rev < m.id then return nil end
        if m.activity == 0 and (m.kind ~= "a" or m.note == "") then return nil end
        return m
    end,
    LF = function(f)
        local m = { id = serial(f[1]), rev = serial(f[2]), kind = KIND_OK[f[3] or ""] and f[3],
                    activity = int(f[4], 0, 999999), roles = validRoles(f[5]) and f[5] or nil,
                    age = int(f[6], 0, 1440), note = Groupes.CleanNote(f[7] or "", Groupes.NOTE_FLAG) }
        if not (m.id and m.rev and m.kind and m.activity and m.roles and m.age) or m.rev < m.id then return nil end
        return m
    end,
    GX = function(f)
        local id = serial(f[1])
        if not id then return nil end
        return { id = id, reason = REASONS[f[2] or ""] and f[2] or "x" }
    end,
    LX = function(f)
        local id = serial(f[1])
        return id and { id = id } or nil
    end,
    GQ = function() return {} end,
    GA = function(f)
        local m = { id = serial(f[1]), op = serial(f[2]), role = f[3],
                    note = Groupes.CleanNote(f[4] or "", Groupes.NOTE_APPLY) }
        if not (m.id and m.op) or (m.role ~= "t" and m.role ~= "h" and m.role ~= "d") then return nil end
        return m
    end,
    GW = function(f)
        local m = { id = serial(f[1]), op = serial(f[2]) }
        return (m.id and m.op) and m or nil
    end,
    GR = function(f)
        local m = { id = serial(f[1]), op = serial(f[2]), code = f[3] }
        return (m.id and m.op and CODES[m.code or ""]) and m or nil
    end,
}
function Groupes.Parse(kind, fields)
    local p = PARSE[kind]
    if not p or type(fields) ~= "table" then return nil end
    return p(fields)
end

-- The line for a message; the last field (the note, where there is one) is
-- cut to fit the 255 bytes.
local FIELDS = {
    GL = { "id", "rev", "kind", "activity", "need", "size", "minLevel", "age", "note" },
    LF = { "id", "rev", "kind", "activity", "roles", "age", "note" },
    GX = { "id", "reason" }, LX = { "id" }, GQ = {},
    GA = { "id", "op", "role", "note" }, GW = { "id", "op" }, GR = { "id", "op", "code" },
}
local function num(v) return type(v) == "number" and string.format("%.0f", v) or v end
-- The pure environment has no global unpack.
local function unpackList(t, n, i)
    i = i or 1
    if i > n then return end
    return t[i], unpackList(t, n, i + 1)
end
function Groupes.Line(kind, m)
    local names = FIELDS[kind]
    if not names then return nil, "kind" end
    local list = {}
    for i, k in ipairs(names) do
        local v = m[k]
        if k == "need" and type(v) == "table" then v = needText(v) end
        list[i] = num(v)
    end
    return PP.Wire.EncodeFit(kind, unpackList(list, #names))
end

--------------------------------------------------------------------------------
-- Eligibility: one rule for Groupes compatibles, the Apply action and the
-- check at the source
--------------------------------------------------------------------------------

-- listing: { guid, need, size, capacity, minLevel, hidden }
-- me: { guid, level, roles ({t=true,...}, or nil: every role), inGroup, leading }
-- true and the roles one may apply as, or false and why: "own", "leading",
-- "group", "offline", "full", "level", "role".
function Groupes.Eligible(listing, me)
    if listing.guid == me.guid then return false, "own" end
    if me.leading then return false, "leading" end
    if me.inGroup then return false, "group" end
    if listing.hidden then return false, "offline" end
    if listing.capacity and listing.size >= listing.capacity then return false, "full" end
    if (listing.minLevel or 0) > 0 and (me.level or 0) < listing.minLevel then return false, "level" end
    local roles = {}
    for _, r in ipairs(ROLES) do
        if (listing.need[r] or 0) > 0 and (not me.roles or me.roles[r]) then roles[#roles + 1] = r end
    end
    if #roles == 0 then return false, "role" end
    return true, roles
end

-- What the count shows (PR D) is marked seen by token, the panel's own row
-- keys: a listing by its entry key and id, an applicant by GUID and op, an
-- answer by its listing's key, the op and what it said (i: an invite, e: an
-- end). A new id, op or answer is new again.
function Groupes.ListingToken(l) return "L:" .. tostring(l.key) .. ":" .. tostring(l.id) end
function Groupes.ApplicantToken(a) return "A:" .. tostring(a.guid) .. ":" .. tostring(a.op) end
function Groupes.AnswerToken(key, app)
    local what = app.state == "invited" and "i" or (app.result and "e") or nil
    if not what then return nil end
    return "R:" .. tostring(key) .. ":" .. tostring(app.op) .. ":" .. what
end

--------------------------------------------------------------------------------
-- The core
--------------------------------------------------------------------------------

-- deps (all functions):
--   send(text, channel, target, done, still)   Comm.Send: done(ok, code) once; still() asked as it leaves
--   now()          session seconds         after(s, fn)    random(lo, hi)
--   guild()        the guild's key, or nil (Parse Partout only)
--   lookup(name)   the ONE roster row by that name, or nil      byGuid(guid)   self()
--                  rows: { guid, name, level, offline }
--   group()        { inGroup, isLeader, size, guids = { [guid] = true } } (the others, not the player)
--   myLevel()      myRoles()   the class's roles { t = true, ... }, or nil when unknown
--   lockdown()     the client refuses addon messages now
--   activity(id)   { kind = "d" | "r" | "a", max = n } for a known activity, or nil
--   invite(name)   true, or false and why (GroupesLive's pcall of C_PartyInfo.InviteUnit)
--   serial()       a new serial (Groupes.NextSerial over the saved last one)
--   alert(what, info)   "applicant": a new one to the player's listing; "listing": a
--                  listing id never accepted from its sender, { key, guid, id, age, channel } (#75)
--   changed()
-- carry: the query timing of a core switched off before this one (Disable).
function Groupes.NewCore(d, carry)
    local G = Groupes
    local core = {}
    local gen = 0                 -- the guild generation: callbacks from an older one do nothing
    local enabled, finished = true, false
    local entries = {}            -- [guid .. "/" .. "L"|"F"] = what was heard
    local own = {}                -- own.L the player's listing, own.F the player's availability
    local draft                   -- the ended listing Republier offers
    local removals = {}           -- GX / LX kept until sent
    local outbox = {}             -- GW / GR, retried once
    local apps = {}               -- [listing key] = the player's application to it
    local lastApplyTo = {}        -- [leader guid] = when
    local budget = {}             -- [guid] = { times }
    local answered, answerTimes = {}, {}
    local ghostAt = {}            -- [guid] = when GR c was last sent
    local seen = {}               -- [token] = true: drawn on the visible page (Seen)
    -- [sender guid] = the highest listing id accepted from them (GL or GX),
    -- whatever the channel, kept past record expiry and eviction: a listing
    -- is observed once (#75's "a group was listed"), never again after a
    -- catch-up, a refresh or the record's return. Reset clears it.
    local observed = {}
    carry = carry or {}
    local query = { lastSent = carry.lastSent, notBefore = carry.notBefore, pending = false }
    -- When this core last heard the board (an entry or a removal accepted)
    -- and last asked the guild (its own GQ known sent, never a carried one):
    -- the panel's "Mis à jour" (#76).
    local heardAt, askedAt

    local function now() return d.now() end
    local function changed() if d.changed then d.changed() end end
    local function lockdown() return d.lockdown ~= nil and d.lockdown() == true end
    local function live(e) return e ~= nil and not e.ended end
    local function group()
        local g = d.group() or {}
        g.guids = g.guids or {}
        g.size = g.size or 1
        return g
    end
    local function open(app) return app ~= nil and (app.state == "sent" or app.state == "invited") end
    local function reasonOf(code)
        if code == 11 then return "lockdown" end
        if code == 3 or code == "timeout" then return "throttle" end    -- the client's, or ChatThrottleLib's queue
        return tostring(code)
    end

    local function send(kind, channel, target, m, done, still)
        local text = G.Line(kind, m)
        if not text then
            if done then done(false, "encode") end
            return
        end
        d.send(text, channel, target, done, still)
    end

    ----------------------------------------------------------------------------
    -- What leaves: removals and the retried whispers
    ----------------------------------------------------------------------------

    local function drop(list, rec)
        rec.alive = false
        for i, r in ipairs(list) do
            if r == rec then table.remove(list, i); return end
        end
    end

    -- A GX / LX: retried each tick until it leaves or REMOVAL_DEADLINE. A
    -- timeout is a failure: Comm never sends a line after reporting it.
    local function sendRemoval(r)
        if not r.alive or r.sending or lockdown() then return end
        r.sending = true
        send(r.kind, "GUILD", nil, { id = r.id, reason = r.reason }, function(ok)
            r.sending = false
            if r.alive and ok then drop(removals, r) end
        end, function() return r.alive and r.gen == gen and now() < r.deadline end)
    end
    local function addRemoval(kind, id, reason)
        local r = { kind = kind, id = id, reason = reason, deadline = now() + G.REMOVAL_DEADLINE, gen = gen, alive = true }
        removals[#removals + 1] = r
        sendRemoval(r)
    end

    -- A GW or GR: sent now, retried once at the next clear tick, then dropped.
    -- A GW is a removal (it drains after the switch-off); a GR is ordinary.
    local function sendOutbox(rec)
        if not rec.alive or rec.sending or lockdown() then return end
        rec.tries = rec.tries + 1
        rec.sending = true
        send(rec.kind, "WHISPER", rec.target, rec.m, function(ok)
            rec.sending = false
            if rec.alive and (ok or rec.tries >= 2) then drop(outbox, rec) end
        end, function() return rec.alive and rec.gen == gen and rec.still() end)
    end
    -- key: for a GW, its listing's entry key (pinned in the cache while it waits).
    local function addOutbox(kind, target, m, still, removal, key)
        local rec = { kind = kind, target = target, m = m, still = still, removal = removal, key = key, tries = 0,
                      gen = gen, alive = true }
        outbox[#outbox + 1] = rec
        sendOutbox(rec)
    end

    ----------------------------------------------------------------------------
    -- The player's own entries
    ----------------------------------------------------------------------------

    local function age(e) return math.max(0, math.min(1440, math.floor((now() - e.postedAt) / 60))) end
    local function message(e)
        if e.t == "L" then
            return "GL", { id = e.id, rev = e.rev, kind = e.kind, activity = e.activity, need = e.need, size = e.size,
                           minLevel = e.minLevel, age = age(e), note = e.note }
        end
        return "LF", { id = e.id, rev = e.rev, kind = e.kind, activity = e.activity, roles = e.roles, age = age(e),
                       note = e.note }
    end

    -- One copy on GUILD, only while its id and rev are the entry's current
    -- ones and it isn't ended (still()). A refused or timed-out send leaves it
    -- dirty for the next tick (Comm never sends a line after its timeout).
    local function sendOwn(e)
        if not live(e) or e.sending or not enabled or lockdown() then return end
        local rev, g0 = e.rev, gen
        local kind, m = message(e)
        e.sending = true
        send(kind, "GUILD", nil, m, function(ok, code)
            if g0 ~= gen or own[e.t] ~= e then return end
            e.sending = false
            if ok then
                e.lastSentAt = now()
                if e.rev == rev then e.dirty = false end
            end
        end, function() return enabled and g0 == gen and own[e.t] == e and not e.ended and e.rev == rev end)
    end

    local flushOwn
    function flushOwn(e)
        if not live(e) then return end
        local t = now()
        if e.dirty then
            local since = e.lastSentAt and t - e.lastSentAt
            if not since or since >= G.EDIT_GAP then
                sendOwn(e)
            elseif not e.flushAt then
                e.flushAt = e.lastSentAt + G.EDIT_GAP
                local g0 = gen
                d.after(e.flushAt - t, function()
                    e.flushAt = nil
                    if g0 == gen and own[e.t] == e then flushOwn(e) end
                end)
            end
        elseif not e.lastSentAt or t - e.lastSentAt >= G.REFRESH then
            sendOwn(e)
        end
    end

    local function bump(e)
        e.rev = d.serial()
        e.dirty = true
    end

    local function endOwn(t, reason)
        local e = own[t]
        if not live(e) then return end
        e.ended, e.endedAt = reason or "x", now()
        if t == "L" then
            addRemoval("GX", e.id, e.ended)
            if e.ended == "f" or e.ended == "e" then
                draft = { kind = e.kind, activity = e.activity, minLevel = e.minLevel, note = e.note,
                          reason = e.ended, capacity = e.capacity }
            end
            e.regs, e.alerted, e.declined = {}, {}, {}
        else
            addRemoval("LX", e.id)
        end
        changed()
    end

    local function checkFilled(L)
        if not live(L) then return false end
        if needTotal(L.need) == 0 or (L.capacity and L.size >= L.capacity) then
            endOwn("L", "f")
            return true
        end
        return false
    end

    ----------------------------------------------------------------------------
    -- The leader's registers (docs/GROUPES.md, "Applying: the contract")
    ----------------------------------------------------------------------------

    local function regFor(L, guid)
        local reg = L.regs[guid]
        if not reg then
            reg = { guid = guid, op = 0 }
            L.regs[guid] = reg
        end
        return reg
    end
    local function hasRow(reg) return reg.role ~= nil and (reg.outcome == "pending" or reg.outcome == "invited") end

    -- Rule 8: in the group. Any outcome becomes joined; the first membership
    -- credits the role the board invited for, when it invited for one.
    local function join(L, reg)
        reg.outcome, reg.invitedAt = "joined", nil
        if reg.everJoined then return end
        reg.everJoined = true
        local r = reg.invitedRole
        if r and r ~= "ambiguous" and L.need[r] and L.need[r] > 0 then
            L.need[r] = L.need[r] - 1
            bump(L)
        end
    end
    local function settle(L)
        if not checkFilled(L) then flushOwn(L) end
        changed()
    end

    local function answer(L, row, op, code)
        local g0, id = gen, L.id
        addOutbox("GR", row.name, { id = id, op = op, code = code }, function() return enabled and g0 == gen end, false)
    end

    local function waiting(L)
        local n = 0
        for _, reg in pairs(L.regs) do if hasRow(reg) then n = n + 1 end end
        return n
    end

    local function onApply(row, m)
        local L = own.L
        if not live(L) or m.id ~= L.id then
            -- A ghost (a /reload, a replaced or ended listing): "no such listing".
            local t = now()
            if ghostAt[row.guid] and t - ghostAt[row.guid] < G.GHOST_GAP then return end
            ghostAt[row.guid] = t
            local g0 = gen
            addOutbox("GR", row.name, { id = m.id, op = m.op, code = "c" }, function() return enabled and g0 == gen end, false)
            return
        end
        local reg = regFor(L, row.guid)
        reg.name = row.name
        if m.op < reg.op then return end                                   -- rule 1
        local members = group().guids
        if m.op == reg.op then                                             -- rule 4
            if reg.outcome == "withdrawn" then return end                   -- a withdrawal wins a tie
            if members[row.guid] then join(L, reg); settle(L); return end
            if reg.outcome == "refused" then answer(L, row, m.op, "f")
            elseif reg.outcome == "declined" then answer(L, row, m.op, "d") end
            return
        end
        local hadRow = hasRow(reg)                                          -- rule 5
        reg.op, reg.role, reg.note, reg.heardAt, reg.hidden = m.op, m.role, m.note, now(), false
        if members[row.guid] then join(L, reg); settle(L); return end
        if reg.everJoined then reg.outcome = "refused"; answer(L, row, m.op, "f"); changed(); return end
        if L.declined[row.guid] then reg.outcome = "declined"; answer(L, row, m.op, "d"); changed(); return end
        local level = row.level or 0
        if (L.need[m.role] or 0) <= 0 or (L.minLevel > 0 and level < L.minLevel)
            or (L.capacity and L.size >= L.capacity) or (not hadRow and waiting(L) >= G.MAX_WAITING) then
            reg.outcome = "refused"
            answer(L, row, m.op, "f")
            changed()
            return
        end
        reg.outcome, reg.since, reg.invitedAt = "pending", now(), nil
        if not L.alerted[row.guid] then
            L.alerted[row.guid] = true
            if d.alert then d.alert("applicant", { guid = row.guid, name = row.name, role = m.role, note = m.note,
                                                   activity = L.activity, kind = L.kind, op = m.op }) end
        end
        changed()
    end

    local function onWithdraw(row, m)                                     -- rule 3
        local L = own.L
        if not live(L) or m.id ~= L.id then return end
        local reg = regFor(L, row.guid)
        if m.op < reg.op then return end
        reg.op, reg.outcome, reg.role, reg.note, reg.invitedAt = m.op, "withdrawn", nil, nil, nil
        reg.heardAt, reg.hidden = now(), false
        changed()
    end

    ----------------------------------------------------------------------------
    -- The player's applications
    ----------------------------------------------------------------------------

    local function endApp(app, state)
        app.state, app.endedAt = state, now()
        app.result = (state == "refused" or state == "declined" or state == "closed") or nil
    end
    -- The listing at key ended (a GX, a replacement): its applications close,
    -- with the GX's reason when it gave one (f: the group filled).
    local function closeApps(k, uptoId, why)
        local app = apps[k]
        if open(app) and app.id <= uptoId then
            endApp(app, "closed")
            app.why = why
        end
    end

    local function onAnswer(row, m)
        local k = row.guid .. "/L"
        local app = apps[k]
        if not app or app.leaderGuid ~= row.guid or app.id ~= m.id or app.op ~= m.op then return end
        if not open(app) then return end                                   -- terminal states stay terminal
        if m.code == "i" then
            if app.gotInvite then return end                               -- its first receipt only
            app.gotInvite, app.state, app.invitedAt = true, "invited", now()
        elseif m.code == "d" then endApp(app, "declined")
        elseif m.code == "f" then endApp(app, "refused")
        else
            -- GR c: the leader has no such listing (a /reload's ghost). Its id
            -- is retired like a GX's, so it can't be applied to again; a newer
            -- id of that leader's is left alone.
            endApp(app, "closed")
            local rec = entries[k]
            if rec and rec.id == m.id and not rec.removed then
                rec.removed, rec.removedAt, rec.reason, rec.touched = true, now(), "x", now()
            end
        end
        changed()
    end

    ----------------------------------------------------------------------------
    -- Receiving entries
    ----------------------------------------------------------------------------

    -- A listing with an open application, or a withdrawal still to send, is
    -- never evicted: it stays pinned, its GW can still leave, and a GX or a
    -- newer id from its leader still closes it.
    local function withdrawing(k)
        for _, rec in ipairs(outbox) do
            if rec.key == k then return true end              -- drop() takes sent ones out
        end
        return false
    end
    local function evict(t)
        local n, oldest = 0, nil
        for _, rec in pairs(entries) do
            if rec.t == t then
                n = n + 1
                local pinned = t == "L" and (open(apps[rec.key]) or withdrawing(rec.key))
                if not pinned and (not oldest or (rec.touched or 0) < (oldest.touched or 0)) then oldest = rec end
            end
        end
        if n >= (t == "L" and G.MAX_LISTINGS or G.MAX_FLAGS) and oldest then entries[oldest.key] = nil end
    end
    local function record(row, t)
        local k = row.guid .. "/" .. t
        local rec = entries[k]
        if not rec then
            evict(t)
            rec = { key = k, guid = row.guid, t = t }
            entries[k] = rec
        end
        return rec
    end

    local function current(rec)
        return rec ~= nil and rec.kind ~= nil and not rec.removed and now() - rec.heardAt < G.EXPIRY
    end

    local function onEntry(row, m, channel, t)
        local k = row.guid .. "/" .. t
        local rec = entries[k]
        if rec and rec.id then
            if m.id < rec.id then return end
            if m.id == rec.id and (rec.removed or m.rev < rec.rev) then return end
        end
        rec = record(row, t)
        if t == "L" and rec.id and m.id > rec.id then closeApps(k, m.id - 1) end
        if t == "F" and m.activity ~= 0 and m.kind ~= "a" then
            local info = d.activity(m.activity)
            if info and info.kind ~= m.kind then m.activity = 0 end     -- a known id of another kind
        end
        if rec.id ~= m.id or not rec.rev or m.rev > rec.rev then
            rec.kind, rec.activity, rec.note = m.kind, m.activity, m.note
            if t == "L" then
                rec.need, rec.size, rec.minLevel = m.need, m.size, m.minLevel
                local info = m.activity ~= 0 and d.activity(m.activity) or nil
                rec.capacity = G.Capacity(m.kind, info and info.max)
            else
                rec.roles = m.roles
            end
        end
        rec.id, rec.rev, rec.removed, rec.removedAt = m.id, m.rev, false, nil
        rec.name, rec.via = row.name, channel
        rec.heardAt, rec.touched, rec.hidden = now(), now(), false
        rec.start = now() - m.age * 60
        heardAt = now()
        -- A listing id never accepted from this sender: one observation
        -- (#75), with its age and channel; the live side decides whether to
        -- tell the player.
        if t == "L" and m.id > (observed[row.guid] or 0) then
            observed[row.guid] = m.id
            if d.alert then d.alert("listing", { key = k, guid = row.guid, id = m.id, age = m.age, channel = channel }) end
        end
        changed()
    end

    local function onRemoval(row, m, t)
        local k = row.guid .. "/" .. t
        local rec = entries[k]
        if rec and rec.id and m.id < rec.id then return end
        rec = record(row, t)
        rec.id, rec.removed, rec.removedAt, rec.reason, rec.touched = m.id, true, now(), m.reason, now()
        if t == "L" then
            closeApps(k, m.id, m.reason)
            if m.id > (observed[row.guid] or 0) then observed[row.guid] = m.id end
        end
        heardAt = now()
        changed()
    end

    -- Only owners answer, with their own entries, by WHISPER: the quota is
    -- reserved first, then a wait, then everything is checked again and the
    -- answer is built from the entry as it is then.
    local function onQuery(row)
        if not live(own.L) and not live(own.F) then return end
        local t = now()
        if answered[row.guid] and t - answered[row.guid] < G.ANSWER_GAP then return end
        local recent = {}
        for _, at in ipairs(answerTimes) do if t - at < 60 then recent[#recent + 1] = at end end
        answerTimes = recent
        if #answerTimes >= G.ANSWERS_PER_MIN then return end
        answered[row.guid] = t
        answerTimes[#answerTimes + 1] = t
        local g0, guid, name = gen, row.guid, row.name
        d.after(d.random(G.JITTER_MIN, G.JITTER_MAX), function()
            if g0 ~= gen or not enabled or not d.guild() then return end
            local again = d.lookup(name)
            if not again or again.guid ~= guid then return end
            for _, tt in ipairs({ "L", "F" }) do
                local e = own[tt]
                if live(e) then
                    local kind, m = message(e)
                    local rev = e.rev
                    send(kind, "WHISPER", name, m, nil,
                        function() return enabled and g0 == gen and own[tt] == e and not e.ended and e.rev == rev end)
                end
            end
        end)
    end

    local CHANNELS = {
        GL = { GUILD = true, WHISPER = true }, LF = { GUILD = true, WHISPER = true },
        GX = { GUILD = true }, LX = { GUILD = true }, GQ = { GUILD = true },
        GA = { WHISPER = true }, GW = { WHISPER = true }, GR = { WHISPER = true },
    }
    local HANDLERS = {
        GL = function(row, m, channel) onEntry(row, m, channel, "L") end,
        LF = function(row, m, channel) onEntry(row, m, channel, "F") end,
        GX = function(row, m) onRemoval(row, m, "L") end,
        LX = function(row, m) onRemoval(row, m, "F") end,
        GQ = function(row) onQuery(row) end,
        GA = function(row, m) onApply(row, m) end,
        GW = function(row, m) onWithdraw(row, m) end,
        GR = function(row, m) onAnswer(row, m) end,
    }

    local function spend(guid)
        local t, kept = now(), {}
        for _, at in ipairs(budget[guid] or {}) do if t - at < G.BUDGET_WINDOW then kept[#kept + 1] = at end end
        if #kept >= G.BUDGET then budget[guid] = kept; return false end
        kept[#kept + 1] = t
        budget[guid] = kept
        return true
    end

    -- A decoded message from another client (Comm has checked secrets, the
    -- prefix and our own GUILD echo).
    function core.OnMessage(kind, fields, channel, sender)
        if not enabled then return end
        local allowed = CHANNELS[kind]
        if not allowed or not allowed[channel] or not d.guild() then return end
        local row = d.lookup(sender)
        if not row then return end
        local me = d.self()
        if me and me.guid == row.guid then return end
        if not spend(row.guid) then return end
        local m = G.Parse(kind, fields)
        if m then HANDLERS[kind](row, m, channel) end
    end

    ----------------------------------------------------------------------------
    -- Catching up: one query
    ----------------------------------------------------------------------------

    local function tryQuery()
        if not query.pending or query.token or not enabled then return false end
        local t = now()
        if query.notBefore and t < query.notBefore then return false end
        if query.lastSent and t - query.lastSent < G.QUERY_MIN then return false end
        if not d.guild() or not d.self() or lockdown() then return false end   -- still pending
        local token = {}
        query.token, query.sentAt = token, t
        send("GQ", "GUILD", nil, {}, function(ok, code)
            if query.token ~= token then return end
            query.token, query.sentAt = nil, nil
            if ok then
                query.lastSent, query.pending = now(), false
                askedAt = query.lastSent
                changed()
            elseif code == "timeout" then
                query.notBefore = now() + G.QUERY_RETRY       -- the token is gone: a queued copy can't leave
            end
        end, function() return enabled and query.token == token end)
        return true
    end

    -- why: "page" (the board shown) or "world" (after a loading screen).
    function core.Query(why)
        if not enabled then return false end
        local gap = why == "world" and G.QUERY_GAP_WORLD or G.QUERY_GAP
        if query.lastSent and now() - query.lastSent < gap then return false end
        query.pending = true
        return tryQuery()
    end

    ----------------------------------------------------------------------------
    -- The leader's actions
    ----------------------------------------------------------------------------

    local function meInfo()
        local g = group()
        local me = d.self()
        return { guid = me and me.guid, level = d.myLevel(), roles = d.myRoles(), inGroup = g.inGroup,
                 leading = live(own.L) }
    end

    local function checkSpec(spec, noteMax)
        if not KIND_OK[spec.kind or ""] then return nil, "kind" end
        local a = spec.activity or 0
        if type(a) ~= "number" or a < 0 or a > 999999 or a % 1 ~= 0 then return nil, "activity" end
        return Groupes.CleanNote(spec.note or "", noteMax)
    end

    local function int(v, lo, hi) return type(v) == "number" and v >= lo and v <= hi and v % 1 == 0 end

    -- A listing's fields, checked as the receivers' Parse checks them, so
    -- nothing is posted or edited that the others would drop: the fields, or
    -- nil and why. size: the group's, for the capacity check.
    local function listingFields(spec, size)
        local note, why = checkSpec(spec, G.NOTE_LISTING)
        if not note then return nil, why end
        local activity = spec.activity or 0
        if activity == 0 and (spec.kind ~= "a" or note == "") then return nil, "note" end
        local info = activity ~= 0 and d.activity(activity) or nil
        local cap = G.Capacity(spec.kind, info and info.max)
        -- The group against the activity first: a full or oversized group has
        -- nothing to recruit, whatever the roles say.
        if cap and size > cap then return nil, "over" end
        if cap and size >= cap then return nil, "full" end
        local need = spec.need or {}
        for _, r in ipairs(ROLES) do
            if not int(need[r], 0, 40) then return nil, "need" end
        end
        need = copyNeed(need)
        if needTotal(need) == 0 then return nil, "need" end
        local minLevel = spec.minLevel or 0
        if not int(minLevel, 0, 99) then return nil, "level" end
        if cap and size + needTotal(need) > cap then return nil, "count" end
        return { kind = spec.kind, activity = activity, need = need, minLevel = minLevel, note = note, capacity = cap }
    end

    -- spec: { kind, activity, need = {t,h,d}, minLevel, note }. true, or false and why.
    function core.List(spec)
        if not enabled then return false, "off" end
        if not d.guild() or not d.self() then return false, "roster" end
        if live(own.L) then return false, "listed" end
        local g = group()
        if g.inGroup and not g.isLeader then return false, "leader" end
        local size = g.inGroup and g.size or 1
        local f, why = listingFields(spec, size)
        if not f then return false, why end
        if live(own.F) then endOwn("F") end                                 -- posting lowers it
        local id = d.serial()
        local L = { t = "L", id = id, rev = id, kind = f.kind, activity = f.activity, need = f.need, size = size,
                    minLevel = f.minLevel, note = f.note, capacity = f.capacity, postedAt = now(),
                    endsAt = now() + G.LIFETIME, dirty = true, regs = {}, alerted = {}, declined = {} }
        own.L, draft = L, nil
        for guid in pairs(g.guids) do join(L, regFor(L, guid)) end           -- there at posting: nothing credited
        flushOwn(L)
        changed()
        return true
    end

    -- Changes to the live listing: any of need, note, minLevel, activity.
    function core.Edit(spec)
        local L = own.L
        if not enabled or not live(L) then return false, "none" end
        local f, why = listingFields({ kind = L.kind, activity = spec.activity or L.activity, need = spec.need or L.need,
                                       minLevel = spec.minLevel or L.minLevel, note = spec.note or L.note }, L.size)
        if not f then return false, why end
        L.need, L.activity, L.note, L.capacity, L.minLevel = f.need, f.activity, f.note, f.capacity, f.minLevel
        bump(L)
        flushOwn(L)
        changed()
        return true
    end

    function core.TakeDown() endOwn("L", "x") end

    -- Prolonger, in the entry's last EXTEND_WINDOW seconds. t: "L" (default) or "F".
    function core.Extend(t)
        local e = own[t or "L"]
        if not enabled or not live(e) or e.endsAt - now() > G.EXTEND_WINDOW then return false end
        e.endsAt = now() + G.LIFETIME
        changed()
        return true
    end

    -- Rule 6: Inviter, on a pending row only.
    function core.Invite(guid)
        local L = own.L
        if not enabled or not live(L) then return false, "none" end
        local reg = L.regs[guid]
        if not reg or reg.outcome ~= "pending" or not reg.role then return false, "state" end
        if reg.hidden then return false, "offline" end
        local g = group()
        if g.guids[guid] then join(L, reg); settle(L); return false, "member" end
        if g.inGroup and not g.isLeader then return false, "leader" end
        local row = d.byGuid(guid)
        local ok, why = d.invite(row and row.name or reg.name)
        if not ok then return false, why or "invite" end
        reg.outcome, reg.invitedAt = "invited", now()
        if reg.invitedRole == nil then reg.invitedRole = reg.role
        elseif reg.invitedRole ~= reg.role then reg.invitedRole = "ambiguous" end
        answer(L, { name = row and row.name or reg.name }, reg.op, "i")
        changed()
        return true
    end

    -- Rule 7: Refuser.
    function core.Decline(guid)
        local L = own.L
        if not enabled or not live(L) then return false, "none" end
        local reg = L.regs[guid]
        if not reg or not hasRow(reg) then return false, "state" end
        if group().guids[guid] then join(L, reg); settle(L); return false, "member" end
        reg.outcome = "declined"
        L.declined[guid] = true
        local row = d.byGuid(guid)
        answer(L, { name = row and row.name or reg.name }, reg.op, "d")
        changed()
        return true
    end

    -- Inviter on an availability: a plain invite (no role, the need unchanged),
    -- which makes any later credit for that GUID ambiguous. id: the
    -- availability the row showed; only that one, still current and not
    -- hidden, is invited (a held row can't invite after an LX, an expiry, a
    -- logoff or a replacement).
    function core.InviteFlag(guid, id)
        local L = own.L
        if not enabled or not live(L) then return false, "none" end
        local g = group()
        if g.guids[guid] then join(L, regFor(L, guid)); settle(L); return false, "member" end
        local rec = entries[guid .. "/F"]
        if not current(rec) or rec.hidden or rec.id ~= id then return false, "gone" end
        if g.inGroup and not g.isLeader then return false, "leader" end
        local reg = regFor(L, guid)
        local row = d.byGuid(guid)
        local ok, why = d.invite(row and row.name or rec.name)
        if not ok then return false, why or "invite" end
        reg.invitedRole = "ambiguous"
        changed()
        return true
    end

    -- Republier: the ended listing's draft, when posting it again is offered.
    function core.Republish()
        if not draft or live(own.L) then return nil end
        local g = group()
        if g.inGroup and not g.isLeader then return nil end
        if draft.reason == "f" and draft.capacity and (g.inGroup and g.size or 1) >= draft.capacity then return nil end
        return { kind = draft.kind, activity = draft.activity, minLevel = draft.minLevel, note = draft.note }
    end

    ----------------------------------------------------------------------------
    -- The player's availability and applications
    ----------------------------------------------------------------------------

    -- spec: { kind, activity (0: any), roles ("thd" subset), note }. Raises it,
    -- or changes it (same id, a new rev).
    function core.RaiseFlag(spec)
        if not enabled then return false, "off" end
        if not d.guild() or not d.self() then return false, "roster" end
        if live(own.L) then return false, "listing" end
        if group().inGroup then return false, "group" end
        local note, why = checkSpec(spec, G.NOTE_FLAG)
        if not note then return false, why end
        if not validRoles(spec.roles) then return false, "roles" end
        local F = own.F
        if live(F) then
            F.kind, F.activity, F.roles, F.note = spec.kind, spec.activity or 0, spec.roles, note
            bump(F)
        else
            local id = d.serial()
            F = { t = "F", id = id, rev = id, kind = spec.kind, activity = spec.activity or 0, roles = spec.roles,
                  note = note, postedAt = now(), endsAt = now() + G.LIFETIME, dirty = true }
            own.F = F
        end
        flushOwn(F)
        changed()
        return true
    end
    function core.LowerFlag() endOwn("F") end

    local function openCount()
        local n = 0
        for _, app in pairs(apps) do if open(app) then n = n + 1 end end
        return n
    end

    local function listingView(rec)
        return { key = rec.key, guid = rec.guid, name = rec.name, id = rec.id, rev = rec.rev, kind = rec.kind,
                 activity = rec.activity, need = copyNeed(rec.need), size = rec.size, minLevel = rec.minLevel,
                 note = rec.note, capacity = rec.capacity, start = rec.start, heardAt = rec.heardAt,
                 hidden = rec.hidden, expired = now() - rec.heardAt >= G.EXPIRY }
    end
    -- Postuler: true, or false and why (Eligible's reasons, "gone", "slots",
    -- "wait", "lockdown").
    function core.Apply(k, role, note)
        if not enabled then return false, "off" end
        local rec = entries[k]
        if not current(rec) or rec.t ~= "L" then return false, "gone" end
        local ok, roles = G.Eligible(listingView(rec), meInfo())
        if not ok then return false, roles end
        local can = false
        for _, r in ipairs(roles) do if r == role then can = true end end
        if not can then return false, "role" end
        if not open(apps[k]) and openCount() >= G.MAX_OPEN_APPS then return false, "slots" end
        local t = now()
        if lastApplyTo[rec.guid] and t - lastApplyTo[rec.guid] < G.APPLY_GAP then return false, "wait" end
        note = G.CleanNote(note or "", G.NOTE_APPLY)
        local app = { key = k, leaderGuid = rec.guid, leaderName = rec.name, id = rec.id, role = role, note = note,
                      since = t }
        apps[k] = app
        seen[G.ListingToken(rec)] = true          -- applied to: never new again (the count)
        if lockdown() then
            app.state, app.reason = "failed", "lockdown"
            changed()
            return false, "lockdown"
        end
        app.op, app.state = d.serial(), "sent"
        lastApplyTo[rec.guid] = t
        local g0, op = gen, app.op
        send("GA", "WHISPER", rec.name, { id = rec.id, op = op, role = role, note = note }, function(sent, code)
            -- A failure fails it, a timeout included (Comm never sends a line
            -- after reporting its timeout); "stale" means it was withdrawn,
            -- replaced or ended before it could leave.
            if g0 ~= gen or apps[k] ~= app or app.state ~= "sent" then return end
            if not sent and code ~= "stale" then
                app.state, app.reason = "failed", reasonOf(code)
                changed()
            end
        end, function() return enabled and g0 == gen and apps[k] == app and app.op == op and app.state == "sent" end)
        changed()
        return true
    end

    -- Retirer: cleared at once; the GW has its own record, sent until it
    -- leaves or the listing ends (also after joining a group or applying again).
    local function withdraw(k)
        local app = apps[k]
        if not open(app) then
            if app and app.state == "failed" then apps[k] = nil; changed(); return true end
            return false
        end
        endApp(app, "withdrawn")
        local g0, id = gen, app.id
        addOutbox("GW", app.leaderName, { id = id, op = app.op }, function()
            local rec = entries[k]
            return g0 == gen and rec ~= nil and rec.id == id and not rec.removed
        end, true, k)
        changed()
        return true
    end
    function core.Withdraw(k)
        if not enabled then return false end
        return withdraw(k)
    end

    -- A result line (refused, declined, closed) or a failed application
    -- dismissed.
    function core.Dismiss(k)
        local app = apps[k]
        if app and (app.result or app.state == "failed") then apps[k] = nil; changed() end
    end

    ----------------------------------------------------------------------------
    -- Events from the client
    ----------------------------------------------------------------------------

    -- GROUP_ROSTER_UPDATE (debounced) and PARTY_LEADER_CHANGED.
    function core.GroupChanged()
        if not enabled then return end
        local g = group()
        local L = own.L
        if live(L) then
            if g.inGroup and not g.isLeader then
                endOwn("L", "l")
            else
                for guid in pairs(g.guids) do join(L, regFor(L, guid)) end
                local size = g.inGroup and g.size or 1
                if size ~= L.size then L.size = size; bump(L) end
                if not checkFilled(L) then flushOwn(L) end
            end
        end
        if g.inGroup then
            local t = now()
            for _, app in pairs(apps) do
                local recent = app.endedAt and t - app.endedAt < G.ENDED_WINDOW
                if g.guids[app.leaderGuid] and app.state ~= "joined" and (open(app) or recent) then
                    app.state, app.endedAt, app.result = "joined", t, nil
                end
            end
            for k, app in pairs(apps) do if open(app) then withdraw(k) end end
            if live(own.F) then endOwn("F") end
        end
        changed()
    end

    -- After each roster read (stamped with now() by GroupesLive): an entry,
    -- or an applicant, whose owner reads plainly offline in a read newer than
    -- its last message is hidden until its next message. A missing row or a
    -- secret flag proves nothing. `same`: the read changed no row (Roster's
    -- "same", #89), so the board redraws only for an entry it hid.
    function core.RosterChanged(readAt, same)
        readAt = readAt or now()
        local hid = false
        local function check(guid, item)
            if item.hidden or not item.heardAt or item.heardAt >= readAt then return end
            local row = d.byGuid(guid)
            if row and row.offline == true then item.hidden, hid = true, true end
        end
        for _, rec in pairs(entries) do if rec.kind and not rec.removed then check(rec.guid, rec) end end
        if live(own.L) then for guid, reg in pairs(own.L.regs) do check(guid, reg) end end
        if hid or not same then changed() end
    end

    ----------------------------------------------------------------------------
    -- The tick (every 15 s, GroupesLive)
    ----------------------------------------------------------------------------

    local function copy(list)
        local out = {}
        for i, v in ipairs(list) do out[i] = v end
        return out
    end
    local function draining()
        if #removals > 0 then return true end
        for _, rec in ipairs(outbox) do if rec.removal then return true end end
        return false
    end

    function core.Tick()
        local t = now()
        for _, r in ipairs(copy(removals)) do
            if t >= r.deadline then drop(removals, r) else sendRemoval(r) end
        end
        for _, rec in ipairs(copy(outbox)) do
            if not rec.still() or (not enabled and not rec.removal) then drop(outbox, rec)
            elseif rec.tries < 2 then sendOutbox(rec) end
        end
        if not enabled then
            if not finished and not draining() then core.Reset(); finished = true end
            return
        end
        for _, tt in ipairs({ "L", "F" }) do
            local e = own[tt]
            if live(e) and t >= e.endsAt then endOwn(tt, "e") end
            flushOwn(own[tt])
        end
        local L = own.L
        if live(L) then
            for _, reg in pairs(L.regs) do
                if reg.outcome == "invited" and t - reg.invitedAt >= G.INVITE_WAIT then
                    reg.outcome, reg.invitedAt = "pending", nil
                end
                if hasRow(reg) and t - reg.since >= G.APP_LIFETIME then reg.outcome = "expired" end
            end
        end
        for k, app in pairs(apps) do
            if app.state == "invited" and t - app.invitedAt >= G.INVITE_WAIT then app.state = "sent" end
            if open(app) and t - app.since >= G.APP_LIFETIME then endApp(app, "expired") end
            if app.endedAt and not app.result and t - app.endedAt >= G.ENDED_WINDOW then apps[k] = nil end
        end
        for k, rec in pairs(entries) do
            local ended = rec.removed and rec.removedAt or (rec.heardAt and rec.heardAt + G.EXPIRY)
            if ended and t - ended >= G.RECORD_KEEP and not open(apps[k]) then entries[k] = nil end
        end
        tryQuery()
        changed()
    end

    ----------------------------------------------------------------------------
    -- The kill switch and the guild
    ----------------------------------------------------------------------------

    -- The guild changed, or the drain is over: nothing held is about it any more.
    function core.Reset()
        gen = gen + 1
        for _, r in ipairs(removals) do r.alive = false end
        for _, rec in ipairs(outbox) do rec.alive = false end
        entries, own, draft, removals, outbox, apps = {}, {}, nil, {}, {}, {}
        lastApplyTo, budget, answered, answerTimes, ghostAt, seen = {}, {}, {}, {}, {}, {}
        observed = {}
        query = { pending = false }
        heardAt, askedAt = nil, nil
        changed()
    end

    -- Off: the live state ends through the normal paths, then only the
    -- removals keep going (Tick) until none is left, and the core resets.
    -- Returns the query timing for the next core: a GQ still in flight counts
    -- as possibly sent (its timeout, then QUERY_RETRY).
    function core.Disable()
        local out = { lastSent = query.lastSent, notBefore = query.notBefore }
        if not enabled then return out end
        endOwn("L", "x")
        endOwn("F")
        for k, app in pairs(apps) do if open(app) then withdraw(k) end end
        if query.token and query.sentAt then
            out.notBefore = math.max(out.notBefore or 0, query.sentAt + G.SEND_TIMEOUT + G.QUERY_RETRY)
        end
        query.token = nil
        enabled = false
        for _, rec in ipairs(copy(outbox)) do if not rec.removal then drop(outbox, rec) end end
        if not draining() then core.Reset(); finished = true end
        changed()
        return out
    end
    function core.Enabled() return enabled end
    function core.Draining() return not enabled and not finished end

    ----------------------------------------------------------------------------
    -- What the board shows
    ----------------------------------------------------------------------------

    -- Per role, the current invites still waiting (not yet in the group): the
    -- leader's warning on a second invite for the last spot (9.2.2).
    local function invitesByRole(L, members)
        local n = { t = 0, h = 0, d = 0 }
        for guid, reg in pairs(L.regs) do
            if reg.outcome == "invited" and reg.role and not members[guid] then n[reg.role] = n[reg.role] + 1 end
        end
        return n
    end

    function core.Model()
        local t = now()
        local members = group().guids
        local m = { listings = {}, flags = {}, apps = {}, republish = core.Republish(),
                    updatedAt = (heardAt and askedAt) and math.max(heardAt, askedAt) or heardAt or askedAt }
        for k, rec in pairs(entries) do
            if rec.kind and not rec.removed then
                -- Only the listing applied to: a leader's replacement (a new
                -- id) never carries the last one's application or answer.
                local app = apps[k]
                if app and app.id ~= rec.id then app = nil end
                local expired = t - rec.heardAt >= G.EXPIRY
                if rec.t == "L" and (not expired or open(app)) then
                    local v = listingView(rec)
                    v.app = app and { state = app.state, role = app.role, op = app.op, reason = app.reason, since = app.since,
                                      result = app.result, why = app.why } or nil
                    m.listings[#m.listings + 1] = v
                elseif rec.t == "F" and not expired then
                    m.flags[#m.flags + 1] = { key = k, guid = rec.guid, name = rec.name, id = rec.id, rev = rec.rev,
                                              kind = rec.kind, activity = rec.activity, roles = rec.roles,
                                              note = rec.note, start = rec.start, hidden = rec.hidden }
                end
            end
        end
        for k, app in pairs(apps) do
            m.apps[#m.apps + 1] = { key = k, leaderGuid = app.leaderGuid, leaderName = app.leaderName, id = app.id,
                                    op = app.op, role = app.role, state = app.state, reason = app.reason, since = app.since,
                                    result = app.result, why = app.why }
        end
        local L = own.L
        if L then
            local v = { id = L.id, rev = L.rev, kind = L.kind, activity = L.activity, need = copyNeed(L.need),
                        size = L.size, minLevel = L.minLevel, note = L.note, capacity = L.capacity,
                        postedAt = L.postedAt, endsAt = L.endsAt, ended = L.ended, applicants = {} }
            if live(L) then
                for guid, reg in pairs(L.regs) do
                    if reg.role and (hasRow(reg) or reg.outcome == "joined") then
                        v.applicants[#v.applicants + 1] = { guid = guid, name = reg.name, role = reg.role,
                            note = reg.note, op = reg.op, outcome = reg.outcome, since = reg.since,
                            invitedAt = reg.invitedAt, hidden = reg.hidden, member = members[guid] == true }
                    end
                end
                v.invites = invitesByRole(L, members)
            end
            m.mine = v
        end
        local F = own.F
        if F then
            m.myFlag = { id = F.id, rev = F.rev, kind = F.kind, activity = F.activity, roles = F.roles, note = F.note,
                         endsAt = F.endsAt, ended = F.ended }
        end
        return m
    end

    -- The count (PR D): new applicants to the player's listing (pending, not
    -- hidden, not in the group yet), answers to the player's applications (an
    -- invite, an end), and listings `wanted(listing)` accepts (by default,
    -- those the player can join: Eligible; one applied to is seen by Apply);
    -- never availabilities. Each until Seen. targets: what a click opens, in that
    -- order (applicants and answers oldest first, listings newest first).
    -- m: core.Model() just read, when the caller has it.
    function core.Unseen(wanted, m)
        m = m or core.Model()
        if not wanted then
            local me = meInfo()
            wanted = function(l) return (G.Eligible(l, me)) end
        end
        local out = { n = 0, applicants = 0, answers = 0, listings = 0, targets = {} }
        local apps_, answers, listings = {}, {}, {}
        local mine = m.mine
        if mine and not mine.ended then
            for _, a in ipairs(mine.applicants or {}) do
                local tok = G.ApplicantToken(a)
                if a.outcome == "pending" and not a.member and not a.hidden and not seen[tok] then
                    apps_[#apps_ + 1] = { what = "applicant", token = tok, guid = a.guid, op = a.op, at = a.since or 0 }
                end
            end
        end
        for _, app in ipairs(m.apps) do
            local tok = G.AnswerToken(app.key, app)
            if tok and not seen[tok] then
                answers[#answers + 1] = { what = "answer", token = tok, key = app.key, at = app.since or 0 }
            end
        end
        for _, l in ipairs(m.listings) do
            local tok = G.ListingToken(l)
            if not l.expired and not seen[tok] and wanted(l) then
                listings[#listings + 1] = { what = "listing", token = tok, key = l.key, id = l.id, at = -(l.start or 0) }
            end
        end
        for _, list in ipairs({ apps_, answers, listings }) do
            table.sort(list, function(a, b)
                if a.at ~= b.at then return a.at < b.at end
                return a.token < b.token
            end)
            for _, t in ipairs(list) do out.targets[#out.targets + 1] = t end
        end
        out.applicants, out.answers, out.listings = #apps_, #answers, #listings
        out.n = #out.targets
        return out
    end

    -- Marks what the visible page drew; true when anything was new.
    function core.Seen(tokens)
        local new = false
        for _, tok in ipairs(tokens) do
            if tok and not seen[tok] then seen[tok], new = true, true end
        end
        return new
    end

    core._test = {
        entries = function() return entries end, own = function() return own end, apps = function() return apps end,
        removals = function() return removals end, outbox = function() return outbox end,
        query = function() return query end,
    }
    return core
end

return Groupes
