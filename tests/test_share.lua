-- Share.lua (#5, docs/ALTS.md section 4): the shared records' transport,
-- several clients on one simulated guild whose lines leave when each test
-- says, each checked as it leaves (Comm.Send's still). Every name and GUID is
-- invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local P = loadPure("Wire.lua", "Share.lua")
local Share, Wire = P.Share, P.Wire

--------------------------------------------------------------------------------
-- The simulated guild
--------------------------------------------------------------------------------

local EPOCH = 1797000000
local clock, timers, roster, clients, wire, hold, sent
local function after(s, fn) timers[#timers + 1] = { at = clock + s, fn = fn } end
local function advance(s)
    local target = clock + s
    while true do
        local best, bi
        for i, t in ipairs(timers) do
            if t.at <= target + 1e-9 and (not best or t.at < best.at - 1e-9) then best, bi = t, i end
        end
        if not best then break end
        table.remove(timers, bi)
        clock = math.max(clock, best.at)
        best.fn()
    end
    clock = target
end

-- A line leaves: still() asked first (a no: done(false, "stale")), then every
-- other client in the guild hears it, then done(true).
local function leave(m)
    if m.still and not m.still() then
        if m.done then m.done(false, "stale") end
        return
    end
    sent[#sent + 1] = { from = m.from.name, text = m.text, prio = m.prio, channel = m.channel }
    for _, c in ipairs(clients) do
        if c ~= m.from and c.inGuild then
            local kind, fields = Wire.Decode(m.text)
            if kind then c.core.OnMessage(kind, fields, m.channel, m.from.name) end
        end
    end
    if m.done then m.done(true, 0) end
end
local function release(n)
    local i = 0
    while #wire > 0 and (not n or i < n) do
        leave(table.remove(wire, 1))
        i = i + 1
    end
end

local function newClient(name, guid)
    local c = { name = name, guid = guid, rev = EPOCH, tokens = { "d" .. guid:sub(8) }, combat = false,
                lockdown = false, inGuild = true, receiving = true, saved = {}, sentRevs = {}, changed = {},
                fails = {} }
    c.core = Share.NewCore({
        send = function(text, channel, target, done, still, prio)
            local m = { from = c, text = text, channel = channel, done = done, still = still, prio = prio }
            if hold then wire[#wire + 1] = m else leave(m) end
        end,
        now = function() return clock end,
        serverTime = function() return EPOCH + math.floor(clock) end,
        after = after,
        random = function(lo, hi) return c.pick and c.pick(lo, hi) or lo end,
        home = function() return c.inGuild end,
        guild = function() return c.inGuild and "Parse Partout" or nil end,
        lookup = function(n) local g = roster[n]; return g and { guid = g, name = n } or nil end,
        combat = function() return c.combat end,
        lockdown = function() return c.lockdown end,
        store = function(code, g)
            if c.noSaved then return nil end
            c.saved[code] = c.saved[code] or {}
            c.saved[code][g] = c.saved[code][g] or {}
            return c.saved[code][g]
        end,
        fail = function(k, e) c.fails[#c.fails + 1] = k .. ": " .. tostring(e) end,
    })
    c.topic = c.core.Topic({
        code = "ZZ",
        receiving = function() return c.receiving end,
        claim = function()
            if c.nothing then return nil end
            return { rev = c.rev, tokens = c.tokens }
        end,
        accept = function(_, _, tokens) return #tokens > 0 and tokens[1] ~= "bad" end,
        changed = function(g) c.changed[#c.changed + 1] = g end,
        sent = function(rev) c.sentRevs[#c.sentRevs + 1] = rev end,
    })
    clients[#clients + 1] = c
    return c
end

local A_GUID, B_GUID, C_GUID, D_GUID = "Player-1-0000A001", "Player-1-0000B002", "Player-1-0000C003", "Player-1-0000D004"
local function reset()
    clock, timers, clients, wire, hold, sent = 0, {}, {}, {}, false, {}
    roster = { ["Aube Ferrand"] = A_GUID, ["Bastien Lory"] = B_GUID, ["Céline Varo"] = C_GUID,
               ["Denis Morel"] = D_GUID }
end
local function count(pred)
    local n = 0
    for _, m in ipairs(sent) do if pred(m) then n = n + 1 end end
    return n
end
local function from(name, kind) return count(function(m) return m.from == name and m.text:find("^PP1\t" .. kind .. "\t") end) end
local function rec(c, guid) return c.topic.Record(guid) end

--------------------------------------------------------------------------------
-- The first record, the ask, the answers
--------------------------------------------------------------------------------

reset()
local A = newClient("Aube Ferrand", A_GUID)
local B = newClient("Bastien Lory", B_GUID)
local C = newClient("Céline Varo", C_GUID)
for _, c in ipairs(clients) do c.core.Entered() end
advance(Share.FIRST_MIN - 1)
eq(#sent, 0, "nothing before FIRST_MIN s after the loading screen")
advance(1)
eq(from("Aube Ferrand", "ZZ"), 1, "each client's record once its delay is over")
eq(sent[1].prio, "BULK", "  at BULK priority")
eq(sent[1].channel, "GUILD", "  on GUILD")
eq(rec(B, A_GUID).rev, A.rev, "B keeps A's record")
eq(rec(B, A_GUID).text, A.tokens[1], "  its payload")
eq(#A.sentRevs, 1, "the topic is told its record left whole")
-- The ask: A's comes first (the clients ran in order), the others had heard it.
eq(from("Aube Ferrand", "AQ"), 1, "the first client asks once its record left")
eq(from("Bastien Lory", "AQ"), 0, "  one who heard an ask within ASK_QUIET doesn't ask")
eq(from("Céline Varo", "AQ"), 0, "  nor another")
-- B and C sent their records in the same second, before hearing A's ask: their
-- records pay it.
advance(Share.ANSWER_MAX + 1)
eq(from("Bastien Lory", "ZZ"), 1, "a record sent after the ask pays it: no second line")
check(rec(A, B_GUID) and rec(A, C_GUID), "A has everyone's record")

-- A newcomer's ask is answered once by each client, after the cooldown.
local D = newClient("Denis Morel", D_GUID)
D.core.Entered()
advance(Share.FIRST_MIN)
eq(from("Denis Morel", "ZZ"), 1, "the newcomer's record")
eq(from("Denis Morel", "AQ"), 1, "  and its ask: it heard none")
advance(Share.ASK_QUIET)
reset()
A = newClient("Aube Ferrand", A_GUID)
B = newClient("Bastien Lory", B_GUID)
A.core.Entered(); B.core.Entered()
advance(Share.FIRST_MIN)
sent = {}
D = newClient("Denis Morel", D_GUID)
advance(Share.ASK_QUIET + 1)                -- the others' asks are old now
D.core.Entered()
advance(Share.FIRST_MIN)
eq(from("Denis Morel", "AQ"), 1, "a newcomer asks once its record left")
advance(Share.ANSWER_MIN + 1)
eq(from("Aube Ferrand", "ZZ"), 1, "  A answers once, its cooldown over")
eq(from("Bastien Lory", "ZZ"), 1, "  so does B")
check(rec(D, A_GUID) and rec(D, B_GUID), "  the newcomer has every record")
-- Several asks: still one answer each.
sent = {}
A.core.OnMessage("AQ", { "ZZ" }, "GUILD", "Denis Morel")
A.core.OnMessage("AQ", { "ZZ" }, "GUILD", "Bastien Lory")
A.core.OnMessage("AQ", { "ZZ" }, "GUILD", "Denis Morel")
advance(Share.ANSWER_MAX)
eq(from("Aube Ferrand", "ZZ"), 0, "asks within the cooldown: no answer yet")
advance(Share.COOLDOWN)
eq(from("Aube Ferrand", "ZZ"), 1, "  one answer when it ends, however many asks")
eq(from("Aube Ferrand", "AQ"), 0, "an ask is never answered by an ask")
-- The same with the lines queued as they leave (ChatThrottleLib): one answer.
sent, hold = {}, true
A.core.OnMessage("AQ", { "ZZ" }, "GUILD", "Denis Morel")
A.core.OnMessage("AQ", { "ZZ" }, "GUILD", "Bastien Lory")
A.core.OnMessage("AQ", { "ZZ" }, "GUILD", "Denis Morel")
advance(Share.COOLDOWN + Share.ANSWER_MAX)
release()
advance(1)
release()
eq(from("Aube Ferrand", "ZZ"), 1, "  queued: still one answer for three asks")
hold = false

--------------------------------------------------------------------------------
-- Changes, and what leaves
--------------------------------------------------------------------------------

reset()
A = newClient("Aube Ferrand", A_GUID)
B = newClient("Bastien Lory", B_GUID)
A.core.Entered(); B.core.Entered()
advance(Share.FIRST_MAX)
sent = {}
A.rev, A.tokens = A.rev + 5, { "x1", "x2" }
A.topic.Changed()
advance(Share.DEBOUNCE - 1)
eq(from("Aube Ferrand", "ZZ"), 0, "a change waits DEBOUNCE s")
A.topic.Changed()                         -- a second change restarts the wait
advance(1)
eq(from("Aube Ferrand", "ZZ"), 0, "  restarted by another change")
advance(Share.DEBOUNCE)
eq(from("Aube Ferrand", "ZZ"), 1, "  then one record")
eq(rec(B, A_GUID).text, "x1 x2", "B has the new one")

-- A record that changes while queued never leaves: the new one does (F17).
hold, sent = true, {}
A.rev, A.tokens = A.rev + 1, { "old" }
A.topic.Changed()
advance(Share.DEBOUNCE)
eq(#wire, 1, "the record is queued")
A.rev, A.tokens = A.rev + 1, { "new" }
release(1)
eq(#sent, 0, "  its rev changed before it left: it doesn't")
advance(0)
release()
eq(rec(B, A_GUID).text, "new", "  the current one is sent instead")
hold = false

-- Combat, chat lockdown and loading screens: nothing leaves.
sent = {}
A.combat = true
A.rev = A.rev + 1
A.topic.Changed()
advance(Share.DEBOUNCE + Share.POLL * 2)
eq(#sent, 0, "in combat nothing is sent")
A.combat = false
A.core.Wake()
eq(from("Aube Ferrand", "ZZ"), 1, "  combat over: the owed record leaves")
sent, hold = {}, true
A.rev = A.rev + 1
A.topic.Changed()
advance(Share.DEBOUNCE)
A.lockdown = true
release()
eq(#sent, 0, "chat lockdown as it leaves: it doesn't")
A.lockdown = false
advance(Share.POLL)
release()
eq(from("Aube Ferrand", "ZZ"), 1, "  sent once the lockdown is over")
sent = {}
A.rev = A.rev + 1
A.topic.Changed()
advance(Share.DEBOUNCE)
A.core.Left()
release()
eq(#sent, 0, "a loading screen before it leaves: it doesn't")
advance(Share.POLL * 3)
release()
eq(#sent, 0, "  nor during it")
A.core.Entered()
release()
eq(from("Aube Ferrand", "ZZ"), 1, "  sent when it ends")
hold = false

--------------------------------------------------------------------------------
-- Receiving: who counts, which record wins
--------------------------------------------------------------------------------

reset()
B = newClient("Bastien Lory", B_GUID)
B.core.Entered()
local function line(rev, payload, part, ver)
    local _, f = Wire.Decode(Wire.Encode("ZZ", ver or "1", rev, part or "1/1", payload))
    return f
end
local function hear(c, sender, rev, payload, part, channel, ver)
    c.core.OnMessage("ZZ", line(rev, payload, part, ver), channel or "GUILD", sender)
end
local now = EPOCH
hear(B, "Aube Ferrand", now, "p1", nil, "WHISPER")
eq(rec(B, A_GUID), nil, "a whisper isn't a record")
hear(B, "Zoé Inconnue", now, "p1")
eq(rec(B, "Player-1-0000FFFF"), nil, "nor a line from someone not on the roster")
hear(B, "Aube Ferrand", now, "p1", nil, nil, "2")
eq(rec(B, A_GUID), nil, "nor another line format")
hear(B, "Aube Ferrand", now + Share.FUTURE + 5, "p1")
eq(rec(B, A_GUID), nil, "nor a rev too far ahead of the server clock")
hear(B, "Aube Ferrand", now, "bad")
eq(rec(B, A_GUID), nil, "nor what the topic refuses")
hear(B, "Aube Ferrand", now, "p1")
eq(rec(B, A_GUID).text, "p1", "a member's record is kept")
eq(B.changed[#B.changed], A_GUID, "  and the topic told")
hear(B, "Aube Ferrand", now - 1, "older")
eq(rec(B, A_GUID).text, "p1", "an older rev loses")
hear(B, "Aube Ferrand", now, "p0")
eq(rec(B, A_GUID).text, "p0", "the same rev, other text: the lower text wins")
hear(B, "Aube Ferrand", now, "p1")
eq(rec(B, A_GUID).text, "p0", "  whichever order they came in")
local n = #B.changed
hear(B, "Aube Ferrand", now, "p0")
eq(#B.changed, n, "  the same record again changes nothing")
rec(B, A_GUID).extra = "kept"
hear(B, "Aube Ferrand", now + 1, "p2")
eq(rec(B, A_GUID).extra, "kept", "a newer record keeps the fields it doesn't know")
B.inGuild = false
hear(B, "Aube Ferrand", now + 2, "p3")
B.inGuild = true
eq(rec(B, A_GUID).text, "p2", "outside the home guild nothing is recorded")
B.receiving = false
hear(B, "Aube Ferrand", now + 2, "p3")
eq(rec(B, A_GUID).text, "p2", "the topic switched off: nothing is recorded")
B.receiving = true

-- Combat and loading screens: lines held, handled afterwards, in order.
B.combat = true
hear(B, "Aube Ferrand", now + 3, "c1")
hear(B, "Aube Ferrand", now + 4, "c2")
eq(rec(B, A_GUID).text, "p2", "in combat a line is held, not handled")
eq(#B.core._test.buffer(), 2, "  kept raw")
B.combat = false
B.core.Wake()
eq(rec(B, A_GUID).text, "c2", "combat over: held lines handled in order")
B.combat = true
for i = 1, Share.BUFFER + 5 do hear(B, "Aube Ferrand", now + 4 + i, "b" .. i) end
eq(#B.core._test.buffer(), Share.BUFFER, "at most BUFFER lines are held, the oldest dropped")
B.combat = false
B.core.Wake()
check(#B.core._test.buffer() > 0, "  handled DRAIN a frame, not all at once")
advance(1)
eq(#B.core._test.buffer(), 0, "  the rest on the next frames")
eq(rec(B, A_GUID).text, "b" .. (Share.BUFFER + 5), "  the newest wins")
B.core.Left()
hear(B, "Aube Ferrand", now + 300, "l1")
eq(rec(B, A_GUID).text, "b" .. (Share.BUFFER + 5), "in a loading screen a line is held")
B.core.Entered()
eq(rec(B, A_GUID).text, "l1", "  and handled once it ends")
B.combat = true
hear(B, "Aube Ferrand", now + 301, "g1")
B.core.GuildChanged()
B.combat = false
B.core.Wake()
eq(rec(B, A_GUID).text, "l1", "a guild change drops held lines")

--------------------------------------------------------------------------------
-- Records in several lines (F14)
--------------------------------------------------------------------------------

reset()
A = newClient("Aube Ferrand", A_GUID)
B = newClient("Bastien Lory", B_GUID)
A.core.Entered(); B.core.Entered()
local many = {}
for i = 1, 30 do many[i] = string.format("d1-%08X", i) end
A.tokens = many
local out = A.core._test.lines("ZZ", A.rev, many)
check(out and #out == 2, "30 GUID tokens: two lines")
for _, l in ipairs(out) do check(#l <= Wire.MAX_BYTES, "  each within 255 bytes") end
advance(Share.FIRST_MIN)
eq(rec(B, A_GUID).text, table.concat(many, " "), "B assembles them into the whole record")
local huge = {}
for i = 1, 70 do huge[i] = string.format("d1-%08X", i) end
local none, why = A.core._test.lines("ZZ", A.rev, huge)
check(none == nil and why == "too long", "70 tokens: over three lines or 765 bytes, never sent")
check(A.core._test.lines("ZZ", A.rev, { "a b" }) == nil, "a token with a space is refused")

-- Parts in any order; one missing: nothing; conflicting duplicates: nothing.
local r0 = EPOCH + 50
hear(B, "Aube Ferrand", r0, "y2", "2/2")
eq(rec(B, A_GUID).rev < r0, true, "one part of two: not yet")
hear(B, "Aube Ferrand", r0, "y1", "1/2")
eq(rec(B, A_GUID).text, "y1 y2", "  both, in any order: the record")
hear(B, "Aube Ferrand", r0 + 1, "z1", "1/2")
hear(B, "Aube Ferrand", r0 + 1, "zX", "1/2")
hear(B, "Aube Ferrand", r0 + 1, "z2", "2/2")
eq(rec(B, A_GUID).text, "y1 y2", "a part heard twice differently: the record is dropped")
hear(B, "Aube Ferrand", r0 + 2, "w1", "1/3")
advance(Share.ASSEMBLY_TTL + 1)
hear(B, "Aube Ferrand", r0 + 2, "w2", "2/3")
hear(B, "Aube Ferrand", r0 + 2, "w3", "3/3")
eq(rec(B, A_GUID).text, "y1 y2", "parts more than ASSEMBLY_TTL s apart: dropped")
local before = B.core._test.open()
hear(B, "Aube Ferrand", r0 + 3, "v1", "1/4")
eq(B.core._test.open(), before, "four parts: refused before anything is kept")
advance(Share.ASSEMBLY_TTL + 1)
hear(B, "Aube Ferrand", r0 + 3, "v1", "1/2")
for i = 1, Share.MAX_OPEN + 2 do
    roster["Membre " .. i] = string.format("Player-1-0000E%03d", i)
    hear(B, "Membre " .. i, r0, "m", "1/2")
end
eq(B.core._test.open(), Share.MAX_OPEN, "at most MAX_OPEN records assembled at once")

--------------------------------------------------------------------------------
-- Departures, rejoining, pruning, the saved store
--------------------------------------------------------------------------------

reset()
B = newClient("Bastien Lory", B_GUID)
B.core.Entered()
hear(B, "Aube Ferrand", EPOCH, "a1")
hear(B, "Céline Varo", EPOCH, "c1")
B.core.Present({ [B_GUID] = true, [C_GUID] = true })
eq(rec(B, A_GUID), nil, "a member gone from a complete read: the record is retired")
eq(B.saved.ZZ["Parse Partout"].floors[A_GUID].rev, EPOCH, "  its rev kept as a floor")
eq(B.changed[#B.changed], A_GUID, "  and the topic told")
check(rec(B, C_GUID) ~= nil, "  the others stay")
hear(B, "Aube Ferrand", EPOCH - 1, "old")
eq(rec(B, A_GUID), nil, "rejoined: a record older than the floor is refused")
hear(B, "Aube Ferrand", EPOCH, "a1")
eq(rec(B, A_GUID).text, "a1", "  one at the floor's rev, heard as a member, counts again")
eq(B.saved.ZZ["Parse Partout"].floors[A_GUID], nil, "  the floor goes")
B.combat = true
hear(B, "Aube Ferrand", EPOCH + 9, "held")
B.core.Present({ [B_GUID] = true, [C_GUID] = true })
B.combat = false
B.core.Wake()
eq(rec(B, A_GUID), nil, "a departure drops the member's held lines")

local s = B.saved.ZZ["Parse Partout"]
s.floors["Player-1-0000F001"] = { rev = 1, at = EPOCH - Share.FLOOR_TTL - 10 }
B.core.Prune()
eq(s.floors["Player-1-0000F001"], nil, "a floor older than FLOOR_TTL is pruned")
check(s.floors[A_GUID] ~= nil, "  a recent one stays")
local cap = Share.CAP
Share.CAP = 3
s.records["Player-1-0000F002"] = { rev = 1, text = "x", heard = EPOCH - 100 }
s.records["Player-1-0000F003"] = { rev = 1, text = "x", heard = EPOCH - 50 }
s.records["Player-1-0000F004"] = { rev = 1, text = "x", heard = EPOCH }
B.core.Prune()
local left = 0
for _ in pairs(s.records) do left = left + 1 end
for _ in pairs(s.floors) do left = left + 1 end
eq(left, 3, "past CAP: pruned down to it")
eq(s.floors[A_GUID], nil, "  floors first")
eq(s.records["Player-1-0000F002"], nil, "  then the record heard longest ago")
Share.CAP = cap

-- A newer schema's store is read only: the session keeps its own.
reset()
B = newClient("Bastien Lory", B_GUID)
B.saved.ZZ = { ["Parse Partout"] = { v = 2, records = { [A_GUID] = { rev = 1, text = "future" } }, extra = "x" } }
B.core.Entered()
hear(B, "Aube Ferrand", EPOCH, "a1")
eq(B.saved.ZZ["Parse Partout"].records[A_GUID].text, "future", "a newer store isn't written")
eq(rec(B, A_GUID).text, "a1", "  the session keeps its own")

--------------------------------------------------------------------------------
-- The switch, a guild change, failures
--------------------------------------------------------------------------------

reset()
A = newClient("Aube Ferrand", A_GUID)
B = newClient("Bastien Lory", B_GUID)
A.core.Entered(); B.core.Entered()
advance(Share.FIRST_MAX)
sent = {}
A.receiving = false
A.rev, A.tokens = A.rev + 1, { "withdrawn" }
A.topic.Toggled()
advance(Share.DEBOUNCE)
eq(from("Aube Ferrand", "ZZ"), 1, "switched off: the topic's last record (a withdrawal) still leaves")
eq(from("Aube Ferrand", "AQ"), 0, "  without an ask")
eq(rec(B, A_GUID).text, "withdrawn", "  B has it")
A.core.OnMessage("AQ", { "ZZ" }, "GUILD", "Bastien Lory")
advance(Share.COOLDOWN + Share.ANSWER_MAX)
eq(from("Aube Ferrand", "ZZ"), 1, "  an ask isn't answered while off")
A.nothing = true
A.topic.Changed()
advance(Share.DEBOUNCE)
eq(from("Aube Ferrand", "ZZ"), 1, "nothing to say (claim nil): nothing sent")
A.nothing, A.receiving = false, true
A.topic.Toggled()
advance(Share.DEBOUNCE)
eq(from("Aube Ferrand", "ZZ"), 2, "switched on again: the record")
eq(from("Aube Ferrand", "AQ"), 1, "  and an ask (none heard within ASK_QUIET)")

sent = {}
A.core.GuildChanged()
advance(Share.FIRST_MIN)
eq(from("Aube Ferrand", "ZZ"), 1, "a guild change: the record owed to the new guild")

-- A failed send is retried once.
reset()
A = newClient("Aube Ferrand", A_GUID)
A.core.Entered()
hold = true
advance(Share.FIRST_MIN)
eq(#wire, 1, "the record is queued")
local m = table.remove(wire, 1)
m.done(false, 9)                          -- the client refused it
advance(Share.RETRY)
eq(#wire, 1, "a failed send: retried after RETRY s")
m = table.remove(wire, 1)
m.done(false, 9)
advance(Share.RETRY * 3)
eq(#wire, 0, "  once only")
hold = false

--------------------------------------------------------------------------------
-- Codex on #180
--------------------------------------------------------------------------------

-- 1. The ask is owed until it leaves: held back by combat, it goes after.
reset()
A = newClient("Aube Ferrand", A_GUID)
A.core.Entered()
advance(Share.FIRST_MAX)
D = newClient("Denis Morel", D_GUID)             -- after A's ask: D heard none
sent, hold = {}, true
D.core.Entered()
advance(Share.FIRST_MIN)
release(1)                                       -- D's record leaves
eq(from("Denis Morel", "ZZ"), 1, "the newcomer's record left")
eq(#wire, 1, "  its ask is queued")
D.combat = true
release()
eq(from("Denis Morel", "AQ"), 0, "  combat as the ask would leave: it doesn't")
D.combat = false
D.core.Wake()
release()
eq(from("Denis Morel", "AQ"), 1, "  combat over: the ask is sent after all")
hold = false
advance(Share.COOLDOWN)                          -- A's answer waits for its cooldown
check(rec(D, A_GUID) ~= nil, "  and answered")
hold = true
-- An ask heard meanwhile settles it instead.
reset()
A = newClient("Aube Ferrand", A_GUID)
A.core.Entered()
advance(Share.FIRST_MAX)
D = newClient("Denis Morel", D_GUID)
sent, hold = {}, true
D.core.Entered()
advance(Share.FIRST_MIN)
release(1)
D.core.Left()
release()
D.core.OnMessage("AQ", { "ZZ" }, "GUILD", "Aube Ferrand")   -- heard in the loading screen: held
D.core.Entered()
release()
eq(from("Denis Morel", "AQ"), 0, "an ask heard before ours could leave settles ours")
hold = false
-- A peer's ask heard while ours is queued, same world: ours stays home.
reset()
A = newClient("Aube Ferrand", A_GUID)
A.core.Entered()
advance(Share.FIRST_MAX)
D = newClient("Denis Morel", D_GUID)
sent, hold = {}, true
D.core.Entered()
advance(Share.FIRST_MIN)
release(1)                                       -- D's record leaves, its ask queued
eq(#wire, 1, "our ask is queued")
D.core.OnMessage("AQ", { "ZZ" }, "GUILD", "Aube Ferrand")
release()
eq(from("Denis Morel", "AQ"), 0, "  a peer's ask heard meanwhile: ours never leaves")
advance(Share.POLL * 2); release()
eq(from("Denis Morel", "AQ"), 0, "  nor later")
hold = false

-- 2. An answer whose sends all fail frees the reservation: the next ask is answered.
reset()
A = newClient("Aube Ferrand", A_GUID)
A.core.Entered()
advance(Share.FIRST_MAX + Share.COOLDOWN)
hold = true
wire = {}
A.core.OnMessage("AQ", { "ZZ" }, "GUILD", "Denis Morel")
advance(Share.ANSWER_MAX)
eq(#wire, 1, "an ask: the answer is queued")
table.remove(wire, 1).done(false, 9)
advance(Share.RETRY)
eq(#wire, 1, "  failed: retried")
table.remove(wire, 1).done(false, 9)
advance(Share.RETRY * 2)
eq(#wire, 0, "  failed again: given up")
A.core.OnMessage("AQ", { "ZZ" }, "GUILD", "Denis Morel")
advance(Share.ANSWER_MAX)
eq(#wire, 1, "  a later ask is answered again")
hold, wire = false, {}

-- 3. A departure read in combat changes the stores only once it ends.
reset()
B = newClient("Bastien Lory", B_GUID)
B.core.Entered()
hear(B, "Aube Ferrand", EPOCH, "a1")
local seen = #B.changed
B.combat = true
hear(B, "Aube Ferrand", EPOCH + 1, "held")
B.core.Present({ [B_GUID] = true })
eq(rec(B, A_GUID) and rec(B, A_GUID).text, "a1", "a departure in combat: the record stays for now")
eq(#B.changed, seen, "  the topic isn't told in combat")
eq(#B.core._test.buffer(), 0, "  the former member's held line is dropped at once")
B.combat = false
B.core.Wake()
eq(rec(B, A_GUID), nil, "  combat over: retired")
eq(B.changed[#B.changed], A_GUID, "  and the topic told")
B.core.Left()
hear(B, "Céline Varo", EPOCH, "c1")
B.core.Present({ [B_GUID] = true })
B.core.Entered()
eq(rec(B, C_GUID), nil, "a departure in a loading screen: applied before its held lines are handled")

-- Left and back within the same combat: the departure still counts.
reset()
B = newClient("Bastien Lory", B_GUID)
B.core.Entered()
hear(B, "Aube Ferrand", EPOCH + 5, "a1")
B.combat = true
B.core.Present({ [B_GUID] = true })                          -- gone
B.core.Present({ [B_GUID] = true, [A_GUID] = true })         -- back, same combat
B.combat = false
B.core.Wake()
eq(rec(B, A_GUID), nil, "left and rejoined in one combat: the old record is retired")
eq(B.saved.ZZ["Parse Partout"].floors[A_GUID].rev, EPOCH + 5, "  its rev kept as a floor")
hear(B, "Aube Ferrand", EPOCH + 4, "older")
eq(rec(B, A_GUID), nil, "  an older claim after the rejoin is refused")
hear(B, "Aube Ferrand", EPOCH + 5, "a1")
eq(rec(B, A_GUID) and rec(B, A_GUID).text, "a1", "  a fresh one at the floor counts")
-- A guild change forgets the departures waiting.
reset()
B = newClient("Bastien Lory", B_GUID)
B.core.Entered()
hear(B, "Aube Ferrand", EPOCH, "a1")
B.combat = true
B.core.Present({ [B_GUID] = true })
B.core.GuildChanged()
B.combat = false
B.core.Wake()
check(rec(B, A_GUID) ~= nil, "a guild change drops the departures waiting: none applied after it")

-- 5. The cap holds as records arrive.
reset()
B = newClient("Bastien Lory", B_GUID)
B.core.Entered()
local cap2 = Share.CAP
Share.CAP = 3
for i = 1, 5 do
    roster["Membre " .. i] = string.format("Player-1-0000E%03d", i)
    advance(1)
    hear(B, "Membre " .. i, EPOCH + i, "m" .. i)
end
local kept = 0
for _ in pairs(B.topic.Records()) do kept = kept + 1 end
eq(kept, 3, "past CAP, adding a record evicts the one heard longest ago")
eq(rec(B, "Player-1-0000E001"), nil, "  the oldest first")
check(rec(B, "Player-1-0000E005") ~= nil, "  the newest stays")
Share.CAP = cap2

--------------------------------------------------------------------------------
-- ShareLive: the core on the stub client
--------------------------------------------------------------------------------

local PP = loadAddon()
PP.Roster.Update()
local LW = PP.Wire
local myRev = GetServerTime()
local live = PP.ShareLive.Topic({
    code = "ZZ", saved = "zzTest",
    receiving = function() return true end,
    claim = function() return { rev = myRev, tokens = { "mine" } } end,
    accept = function() return true end,
})
WoW.ctlHold, WoW.ctlHeld = true, {}
WoW.advance(Share.FIRST_MAX + 1)
local ours
for _, m in ipairs(WoW.ctlHeld) do if LW.Decode(m.text) == "ZZ" then ours = m end end
check(ours ~= nil, "live: our record is sent once its delay is over")
eq(ours and ours.prio, "BULK", "  at BULK")
eq(ours and ours.chattype, "GUILD", "  on GUILD")
WoW.ctlHold = false
WoW.ctlDeliver()
local carl = PP.Roster.Lookup("Carl Martin")
local function hearLive(rev, payload)
    local text = LW.Encode("ZZ", "1", tostring(rev), "1/1", payload)
    WoW.fire("CHAT_MSG_ADDON", "ParsePartout", text, "GUILD", "Carl Martin", "Carl Martin", 0, 0, "", 0)
end
hearLive(GetServerTime(), "carl")
eq(ParsePartoutDB.zzTest["Parse Partout"].records[carl.guid].text, "carl", "live: a guildmate's record is saved")
eq(live.Record(carl.guid).text, "carl", "  and read through the handle")
WoW.combat = true
hearLive(GetServerTime() + 1, "combat")
eq(live.Record(carl.guid).text, "carl", "live: in combat it is held")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
eq(live.Record(carl.guid).text, "combat", "  handled when combat ends")
local members = WoW.guild.members
local without = {}
for _, m in ipairs(members) do if m.name ~= "Carl Martin" then without[#without + 1] = m end end
WoW.guild.members = without
PP.Roster.Update()
eq(live.Record(carl.guid), nil, "live: gone from a complete roster read, the record is retired")
check(ParsePartoutDB.zzTest["Parse Partout"].floors[carl.guid] ~= nil, "  its floor kept")
WoW.guild.members = members
PP.Roster.Update()

done("test_share")
