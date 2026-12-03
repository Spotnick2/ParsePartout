-- Versions.lua (#18): the officers' version check, as several protocol cores
-- on one simulated guild (GuildSpy's test_guildsync pattern). GUILD reaches
-- every other client, WHISPER the one named; a send's result is scripted.
-- Loaded pure, with Directory's rank rules.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PP = loadPure("Wire.lua", "Version.lua", "Directory.lua", "Versions.lua")
local Versions, Wire, Directory = PP.Versions, PP.Wire, PP.Directory

local clock, timers, roster, byKey, clients, sent, results
local function after(s, fn) timers[#timers + 1] = { at = clock + s, fn = fn } end
local function advance(s)
    local target = clock + s
    while true do
        local best, bi
        for i, t in ipairs(timers) do if t.at <= target and (not best or t.at < best.at) then best, bi = t, i end end
        if not best then break end
        table.remove(timers, bi)
        clock = math.max(clock, best.at)
        best.fn()
    end
    clock = target
end
-- The one member by that name (any case), or nil: none, or two (ambiguous).
local function lookup(name)
    return byKey[Directory.Key(name)] or nil
end
local function isLeader(row) return Directory.RoleOf(row.rank, row.rankIndex) == "leader" end
local function member(name, rank, rankIndex, online)
    local r = { name = name, guid = "G-" .. name:gsub(" ", ""), rank = rank, rankIndex = rankIndex, online = online ~= false }
    roster[#roster + 1] = r
    local k = Directory.Key(name)
    if byKey[k] == nil then byKey[k] = r else byKey[k] = false end
    return r
end

local deliver
local function client(name, version)
    local c = { name = name, version = version, stores = {}, guild = "Parse Partout", dev = false, changes = 0, jitter = 0.5 }
    c.core = Versions.NewCore({
        send = function(text, channel, target, done)
            local res = results[name .. ":" .. channel] or 0
            sent[#sent + 1] = { from = name, text = text, channel = channel, target = target, result = res }
            if done then done(res == 0, res) end
            if res == 0 then deliver(c, text, channel, target) end
        end,
        now = function() return clock end,
        time = function() return 1000000 + clock end,
        after = after,
        random = function(lo, hi) return c.jitter end,
        guild = function() return c.guild end,
        lookup = lookup,
        self = function() return lookup(name) end,
        isLeader = isLeader,
        online = function()
            local o = {}
            for _, r in ipairs(roster) do if r.online then o[r.guid] = true end end
            return o
        end,
        version = function() return c.version end,
        mayAsk = function() local me = lookup(name); return c.dev or (me ~= nil and isLeader(me)) end,
        store = function(g) c.stores[g] = c.stores[g] or {}; return c.stores[g] end,
        changed = function() c.changes = c.changes + 1 end,
    })
    clients[name] = c
    return c
end
-- GUILD: every other client in the same guild (our own echo is Comm's to drop).
-- WHISPER: the client with that name, if it is online.
local function reachable(c)
    local r = lookup(c.name)
    return r and r.online
end
function deliver(from, text, channel, target)
    local kind, fields = Wire.Decode(text)
    if channel == "WHISPER" then
        local c = clients[target]
        if c and reachable(c) then c.core.OnMessage(kind, fields, channel, from.name) end
        return
    end
    for name, c in pairs(clients) do
        if name ~= from.name and c.guild == from.guild and reachable(c) then
            c.core.OnMessage(kind, fields, channel, from.name)
        end
    end
end
local function reset()
    clock, timers, roster, byKey, clients, sent, results = 0, {}, {}, {}, {}, {}, {}
end
local function count(kind, channel)
    local n = 0
    for _, s in ipairs(sent) do
        if Wire.Decode(s.text) == kind and (not channel or s.channel == channel) and s.result == 0 then n = n + 1 end
    end
    return n
end
local function replies(c)
    local n = 0
    for _ in pairs(c.core.check and c.core.check.replies or {}) do n = n + 1 end
    return n
end
local function statuses(c)
    local names, online = {}, {}
    for _, r in ipairs(roster) do names[r.guid] = r.name; if r.online then online[r.guid] = true end end
    local out = {}
    for _, row in ipairs(c.core.Rows(names, online)) do out[#out + 1] = row.name .. "=" .. row.status end
    return table.concat(out, ", ")
end

--------------------------------------------------------------------------------
-- A leader's check, answered by every member running the addon.
--------------------------------------------------------------------------------
reset()
member("Leia Lead", "Officier", 2)
member("Mona Member", "Member", 5)
member("Raoul Raider", "Raider", 4)
member("Sol Silence", "Raider", 4)                 -- online, no addon
member("Off Line", "Raider", 4, false)
local leia = client("Leia Lead", "0.2.0")
local mona = client("Mona Member", "0.1.0")
local raoul = client("Raoul Raider", "v0.2.0")
client("Off Line", "0.2.0")

leia.core.ReadTarget(function() return true, "Bienvenue !\nAnnuaire=0.2.0" end)
local t, state = leia.core.Target()
eq(t and t.v, "0.2.0", "the target read from the Guild Information")
eq(state, "verified", "read inside the click: verified")
check(leia.core.Ask(), "a leader may ask")
eq(count("VQ", "GUILD"), 1, "one VQ on GUILD")
check(leia.core.check ~= nil, "the check starts once the VQ has left")
check(leia.core.check.snapshot["G-SolSilence"] and not leia.core.check.snapshot["G-OffLine"],
    "online members at that moment are asked, offline ones aren't")
eq(count("VR"), 0, "nobody answers before the random wait")
advance(1)
eq(count("VR", "WHISPER"), 2, "two members answer, by whisper")
for _, s in ipairs(sent) do
    if Wire.Decode(s.text) == "VR" then eq(s.target, "Leia Lead", "the answer goes to the asker, by name") end
end
eq(replies(leia), 3, "the two answers and the asker's own version")
eq(statuses(leia), "Mona Member=outdated, Sol Silence=pending, Leia Lead=current, Raoul Raider=current",
    "before the deadline: outdated, pending, up to date")
advance(Versions.DEADLINE)
eq(statuses(leia), "Mona Member=outdated, Sol Silence=noanswer, Leia Lead=current, Raoul Raider=current",
    "after the deadline: the silent one is 'Sans réponse'")
check(clients["Mona Member"].core.check == nil, "answering starts no check of one's own")

-- A late answer, after the deadline, is ignored.
leia.core.OnMessage("VR", { leia.core.check.nonce, "0.0.1" }, "WHISPER", "Sol Silence")
check(not leia.core.check.replies["G-SolSilence"], "an answer after the deadline is ignored")

-- A hello later (Hello.lua): the saved report takes it, the check's row keeps
-- its answer and that answer's time (Codex, #3).
local function rowOf(c, name)
    local names, online = {}, {}
    for _, r in ipairs(roster) do names[r.guid] = r.name; if r.online then online[r.guid] = true end end
    for _, row in ipairs(c.core.Rows(names, online)) do if row.name == name then return row end end
end
local answeredAt = rowOf(leia, "Mona Member").at
local before = clock
clock = clock + 100            -- later, without running the timers the next tests count on
leia.core.Record(lookup("Mona Member"), "0.3.0")
clock = before
eq(leia.stores["Parse Partout"].reports["G-MonaMember"].v, "0.3.0", "a hello updates the saved report")
local mrow = rowOf(leia, "Mona Member")
check(mrow.version == "0.1.0" and mrow.at == answeredAt, "  the check's row keeps its answer and its time")

-- The asker can't ask again within the cooldown.
local ok, why = leia.core.Ask()
check(not ok and why == "cooldown", "a second check within 30 s is refused")
check(leia.core.Cooldown() > 0, "with a cooldown left")

--------------------------------------------------------------------------------
-- Who is answered
--------------------------------------------------------------------------------
-- A non-leader's check (a dev build shows the button) is ignored by everyone.
reset()
member("Leia Lead", "Officier", 2)
member("Mona Member", "Member", 5)
client("Leia Lead", "0.2.0")
mona = client("Mona Member", "0.1.0")
mona.dev = true
check(mona.core.Ask(), "a dev build may send a check")
advance(10)
eq(count("VR"), 0, "nobody answers a Member's check")

-- An ambiguous sender (two members by that name) is ignored.
reset()
member("Twin Name", "Officier", 2)
member("twin name", "Member", 5)
member("Mona Member", "Member", 5)
mona = client("Mona Member", "0.1.0")
mona.core.OnMessage("VQ", { "abc" }, "GUILD", "Twin Name")
advance(10)
eq(count("VR"), 0, "a sender matching two members is ignored")

-- The wrong channels, and a malformed nonce.
reset()
member("Leia Lead", "Officier", 2)
member("Mona Member", "Member", 5)
leia = client("Leia Lead", "0.2.0")
mona = client("Mona Member", "0.1.0")
mona.core.OnMessage("VQ", { "abc" }, "WHISPER", "Leia Lead")
mona.core.OnMessage("VQ", { "not hex!" }, "GUILD", "Leia Lead")
advance(10)
eq(count("VR"), 0, "a VQ by whisper, or with a bad nonce, is ignored")
leia.core.Ask()
local nonce = leia.core.check.nonce
leia.core.OnMessage("VR", { nonce, "9.9.9" }, "GUILD", "Mona Member")
eq(replies(leia), 1, "a VR on GUILD is ignored (only the asker's own)")
leia.core.OnMessage("VR", { nonce, "1.0|cffff" }, "WHISPER", "Mona Member")
eq(replies(leia), 1, "a VR with an unsafe version is ignored")
leia.core.OnMessage("VR", { nonce, "0.1.0" }, "WHISPER", "Nobody Known")
eq(replies(leia), 1, "a VR from outside the roster is ignored")
leia.core.OnMessage("VR", { nonce, "0.1.0" }, "WHISPER", "Mona Member")
leia.core.OnMessage("VR", { nonce, "0.2.0" }, "WHISPER", "Mona Member")
eq(leia.core.check.replies["G-MonaMember"], "0.1.0", "one answer per character: a second one is ignored")

--------------------------------------------------------------------------------
-- Failures and changes during a check
--------------------------------------------------------------------------------
-- A send that fails: no check, a failure shown, nobody asked.
reset()
member("Leia Lead", "Officier", 2)
member("Mona Member", "Member", 5)
leia = client("Leia Lead", "0.2.0")
client("Mona Member", "0.1.0")
results["Leia Lead:GUILD"] = 11
leia.core.Ask()
check(leia.core.check == nil, "a VQ that didn't leave starts no check")
eq(leia.core.failed and leia.core.failed.code, 11, "the failure and its code are kept for the list")
advance(10)
eq(count("VR"), 0, "nobody was asked")

-- The asker is demoted, or logs off, during the members' random wait.
for _, change in ipairs({ "demoted", "offline" }) do
    reset()
    local lr = member("Leia Lead", "Officier", 2)
    member("Mona Member", "Member", 5)
    leia = client("Leia Lead", "0.2.0")
    client("Mona Member", "0.1.0")
    leia.core.Ask()
    if change == "demoted" then lr.rank, lr.rankIndex = "Member", 5 else lr.online = false end
    advance(10)
    eq(count("VR"), 0, "no answer when the asker was " .. change .. " during the wait")
end

-- The asker loses its rank mid-check: the check ends, late answers can't update it.
reset()
local lr = member("Leia Lead", "Officier", 2)
member("Mona Member", "Member", 5)
leia = client("Leia Lead", "0.2.0")
mona = client("Mona Member", "0.1.0")
mona.jitter = 5
leia.core.Ask()
lr.rank, lr.rankIndex = "Member", 5
leia.core.RosterChanged()
check(leia.core.check == nil, "a check ends when its asker loses the rank")

-- A guild change drops everything held.
reset()
member("Leia Lead", "Officier", 2)
member("Mona Member", "Member", 5)
leia = client("Leia Lead", "0.2.0")
client("Mona Member", "0.1.0").jitter = 5
leia.core.Ask()
leia.guild = "Autre Guilde"
leia.core.Reset()
advance(10)
check(leia.core.check == nil, "a guild change ends the check")

-- Overlapping checks: an answer to the previous nonce is ignored.
reset()
member("Leia Lead", "Officier", 2)
member("Mona Member", "Member", 5)
leia = client("Leia Lead", "0.2.0")
client("Mona Member", "0.1.0")
leia.core.Ask()
local old = leia.core.check.nonce
advance(Versions.ASK_COOLDOWN + 1)
leia.core.Ask()
check(leia.core.check.nonce ~= old, "a new check has a new nonce")
leia.core.OnMessage("VR", { old, "0.1.0" }, "WHISPER", "Mona Member")
check(not leia.core.check.replies["G-MonaMember"], "an answer to the previous check is ignored")

-- A member who logs in after the check started is not 'Sans réponse'.
reset()
member("Leia Lead", "Officier", 2)
local late = member("Late Comer", "Raider", 4, false)
leia = client("Leia Lead", "0.2.0")
leia.core.Ask()
late.online = true
advance(Versions.DEADLINE + 1)
check(not statuses(leia):find("Late Comer", 1, true), "a late login wasn't asked, so it isn't listed")

--------------------------------------------------------------------------------
-- Throttles
--------------------------------------------------------------------------------
-- Nine leaders ask within a minute: a member answers at most eight.
reset()
local leaders = {}
for i = 1, 9 do
    member("Lead Number" .. string.char(64 + i), "Officier", 2)
    leaders[i] = client("Lead Number" .. string.char(64 + i), "0.2.0")
end
member("Mona Member", "Member", 5)
client("Mona Member", "0.1.0")
for i = 1, 9 do leaders[i].core.Ask() end
advance(10)
local monaAnswers = 0
for _, s in ipairs(sent) do if s.from == "Mona Member" then monaAnswers = monaAnswers + 1 end end
eq(monaAnswers, 8, "eight answers a minute at most")
-- One asker is answered once per 30 s, even with a new nonce.
reset()
member("Leia Lead", "Officier", 2)
member("Mona Member", "Member", 5)
client("Leia Lead", "0.2.0")
mona = client("Mona Member", "0.1.0")
mona.core.OnMessage("VQ", { "aa01" }, "GUILD", "Leia Lead")
mona.core.OnMessage("VQ", { "aa02" }, "GUILD", "Leia Lead")
advance(10)
eq(count("VR"), 1, "one answer per asker in 30 s")
-- A Member's queries never spend the answer budget: a flood of them before a
-- leader's query, and the leader is still answered.
reset()
member("Leia Lead", "Officier", 2)
member("Mona Member", "Member", 5)
for i = 1, Versions.ANSWERS_PER_MIN do member("Spam Member" .. string.char(64 + i), "Member", 5) end
client("Leia Lead", "0.2.0")
mona = client("Mona Member", "0.1.0")
for i = 1, Versions.ANSWERS_PER_MIN do
    mona.core.OnMessage("VQ", { string.format("%x", i) }, "GUILD", "Spam Member" .. string.char(64 + i))
end
mona.core.OnMessage("VQ", { "abc" }, "GUILD", "Leia Lead")
advance(10)
eq(count("VR"), 1, "the leader is answered after a Member's flood")

-- A guild of 370 online, all running the addon.
reset()
member("Leia Lead", "Officier", 2)
leia = client("Leia Lead", "0.2.0")
for i = 1, 369 do
    local name = "Member Number" .. i
    member(name, "Member", 5)
    client(name, "0.2.0").jitter = Versions.JITTER_MIN + (i % 75) / 10
end
leia.core.Ask()
advance(Versions.DEADLINE + 1)
eq(replies(leia), 370, "370 answers (369 + the asker's own) before the deadline")
check(leia.core.check.over, "and the check is over")

--------------------------------------------------------------------------------
-- The target, the saved reports
--------------------------------------------------------------------------------
reset()
member("Leia Lead", "Officier", 2)
leia = client("Leia Lead", "0.2.0")
leia.core.ReadTarget(function() return false end)
local t1, s1 = leia.core.Target()
eq(t1, nil, "never read: no target")
eq(s1, "unreadable", "and why")
leia.core.ReadTarget(function() return true, "Annuaire=0.2.0" end)
leia.core.ReadTarget(function() return false end)
local t2, s2 = leia.core.Target()
eq(t2 and t2.v, "0.2.0", "an unreadable text keeps the last target")
check(t2 and not t2.verified, "unverified")
eq(s2, "unverified", "and says so")
leia.core.ReadTarget(function() return true, "Plus de marqueur" end)
local t3, s3 = leia.core.Target()
eq(t3, nil, "a marker removed from the text clears the target")
eq(s3, "none", "'Cible non définie'")

local st = leia.stores["Parse Partout"]
st.reports = { A = { n = "Old", v = "0.1.0", t = 1000000 - 61 * 86400 }, B = { n = "New", v = "0.1.0", t = 1000000 } }
leia.core.Prune("Parse Partout")
check(st.reports.A == nil and st.reports.B ~= nil, "reports older than 60 days are dropped")

done("test_versions")
