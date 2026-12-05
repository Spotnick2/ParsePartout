-- Groupes.lua (#6): the group board's protocol core, as several cores on one
-- simulated guild (test_versions.lua's pattern, docs/GROUPES.md's rules).
-- GUILD reaches every other online client, WHISPER the one named. A client's
-- sends can be held (ChatThrottleLib busy: still() asked on release, a
-- timeout after 10 s, after which Comm never sends it), refused (a scripted
-- result) or delivered later.
-- Names are invented, with the accents a French Canadian guild types.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PP = loadPure("Wire.lua", "Directory.lua", "Groupes.lua")
local G, Wire, Directory = PP.Groupes, PP.Wire, PP.Directory

local ACTIVITIES = {
    [799] = { kind = "d", max = 5 },     -- Mortemines
    [808] = { kind = "d", max = 5 },     -- Zul'Farrak
    [839] = { kind = "r", max = 40 },    -- Cœur du Magma
    [1607] = { kind = "d", max = 0 },    -- a Forever dungeon with no maximum: 5 by default
}
local CHANNEL = { GL = "GUILD", GX = "GUILD", GQ = "GUILD", LF = "GUILD", LX = "GUILD",
                  GA = "WHISPER", GW = "WHISPER", GR = "WHISPER" }

--------------------------------------------------------------------------------
-- The simulated guild
--------------------------------------------------------------------------------
local W
local function world()
    W = { clock = 0, timers = {}, byKey = {}, byGuid = {}, n = 0, clients = {}, sent = {}, held = {}, inbox = {},
          results = {}, holdSend = {}, holdDeliver = false, lockdown = {}, invites = {}, groups = {},
          epoch = 1764800000 }
end
local function after(s, fn) W.timers[#W.timers + 1] = { at = W.clock + s, fn = fn } end
local function advance(s)
    local target = W.clock + s
    while true do
        local best, bi
        for i, t in ipairs(W.timers) do if t.at <= target and (not best or t.at < best.at) then best, bi = t, i end end
        if not best then break end
        table.remove(W.timers, bi)
        W.clock = math.max(W.clock, best.at)
        best.fn()
    end
    W.clock = target
end
local function lookup(name) return W.byKey[Directory.Key(name)] or nil end
local function member(name, level)
    W.n = W.n + 1
    local r = { name = name, guid = string.format("Player-1-%08X", W.n), level = level or 60, offline = false }
    local k = Directory.Key(name)
    if W.byKey[k] == nil then W.byKey[k] = r else W.byKey[k] = false end
    W.byGuid[r.guid] = r
    return r
end
local function guidOf(name) return lookup(name).guid end
local function keyOf(name, t) return guidOf(name) .. "/" .. (t or "L") end

local function groupOf(name)
    for _, g in ipairs(W.groups) do if g.members[name] then return g end end
end
local function party(leader, name)
    local g = groupOf(leader)
    if not g then
        g = { leader = leader, members = { [leader] = true } }
        W.groups[#W.groups + 1] = g
    end
    g.members[name] = true
end
local function leaveGroup(name)
    local g = groupOf(name)
    if not g then return end
    g.members[name] = nil
    local left = 0
    for _ in pairs(g.members) do left = left + 1 end
    if left < 2 then
        for i, x in ipairs(W.groups) do if x == g then table.remove(W.groups, i) end end
    end
end
local function groupInfo(name)
    local g = groupOf(name)
    if not g then return { inGroup = false, isLeader = false, size = 1, guids = {} } end
    local guids, n = {}, 0
    for nm in pairs(g.members) do
        n = n + 1
        if nm ~= name then guids[guidOf(nm)] = true end
    end
    return { inGroup = n > 1, isLeader = g.leader == name, size = n, guids = guids }
end

local deliver
local function leave(m)
    W.sent[#W.sent + 1] = { from = m.from.name, text = m.text, channel = m.channel, target = m.target }
    m.finish(true, 0)
    if W.holdDeliver then W.inbox[#W.inbox + 1] = m else deliver(m) end
end
local function netSend(c, text, channel, target, done, still)
    local m = { from = c, text = text, channel = channel, target = target }
    local called = false
    function m.finish(ok, code)
        if called then return end
        called, m.over = true, true
        if done then done(ok, code) end
    end
    m.still = still
    if still and not still() then return m.finish(false, "stale") end
    local res = W.results[c.name] or 0
    if res ~= 0 then return m.finish(false, res) end
    if W.holdSend[c.name] then
        W.held[#W.held + 1] = m
        after(10, function() m.finish(false, "timeout") end)    -- Comm's SEND_TIMEOUT
        return
    end
    leave(m)
end
-- ChatThrottleLib lets go of what it held: still() is asked again then.
local function release()
    local held = W.held
    W.held = {}
    for _, m in ipairs(held) do
        if m.over then                                    -- reported (its timeout): Comm drops it
        elseif m.still and not m.still() then m.finish(false, "stale") else leave(m) end
    end
end
local function online(name) local r = lookup(name); return r and not r.offline end
function deliver(m)
    local function to(c)
        local kind, fields = Wire.Decode(m.text)
        c.core.OnMessage(kind, fields, m.channel, m.from.name)
    end
    if m.channel == "WHISPER" then
        local c = W.clients[m.target]
        if c and online(c.name) then to(c) end
        return
    end
    for name, c in pairs(W.clients) do
        if name ~= m.from.name and online(name) then to(c) end
    end
end
local function deliverInbox(order)
    local inbox = W.inbox
    W.inbox = {}
    for _, i in ipairs(order or {}) do deliver(inbox[i]) end
    if not order then for _, m in ipairs(inbox) do deliver(m) end end
end

local function client(name, opts)
    opts = opts or {}
    local row = lookup(name)
    local c = { name = name, guid = row.guid, level = row.level, roles = opts.roles, last = opts.last or 0,
                alerts = {}, listed = {}, inviteFails = false }
    c.core = G.NewCore({
        send = function(text, channel, target, done, still) return netSend(c, text, channel, target, done, still) end,
        now = function() return W.clock end,
        after = after,
        random = function(lo) return lo end,
        guild = function() return "Parse Partout" end,
        lookup = lookup,
        byGuid = function(guid) return W.byGuid[guid] end,
        self = function() return lookup(name) end,
        group = function() return groupInfo(name) end,
        myLevel = function() return c.level end,
        myRoles = function() return c.roles end,
        lockdown = function() return W.lockdown[name] == true end,
        activity = function(id) return ACTIVITIES[id] end,
        invite = function(target)
            if c.inviteFails then return false, "invite" end
            W.invites[#W.invites + 1] = { from = name, to = target }
            return true
        end,
        serial = function()
            c.last = G.NextSerial(W.epoch + math.floor(W.clock), c.last)
            return c.last
        end,
        alert = (not opts.noAlert) and function(what, info)
            if what == "listing" then c.listed[#c.listed + 1] = info else c.alerts[#c.alerts + 1] = info end
        end or nil,
        changed = function() c.changes = (c.changes or 0) + 1 end,
    }, opts.carry)
    W.clients[name] = c
    return c
end

-- What left the clients, decoded.
local function decode(text)
    local kind, fields = Wire.Decode(text)
    return kind, G.Parse(kind, fields)
end
local function sentOf(kind, from, to)
    local out = {}
    for _, s in ipairs(W.sent) do
        local k, m = decode(s.text)
        if k == kind and (not from or s.from == from) and (not to or s.target == to) then
            m.channel = s.channel
            out[#out + 1] = m
        end
    end
    return out
end
local function codes(from, to)
    local t = {}
    for _, m in ipairs(sentOf("GR", from, to)) do t[#t + 1] = m.code end
    return table.concat(t, ",")
end
-- A message from `from` straight into `to`'s core, as Comm hands it over.
local function inj(to, from, kind, m, channel)
    local k, f = Wire.Decode(assert(G.Line(kind, m)))
    to.core.OnMessage(k, f, channel or CHANNEL[kind], from)
end
local function nt(n) return n.t .. "/" .. n.h .. "/" .. n.d end
local function listingOf(c, owner)
    for _, l in ipairs(c.core.Model().listings) do if l.guid == guidOf(owner) then return l end end
end
local function flagOf(c, owner)
    for _, f in ipairs(c.core.Model().flags) do if f.guid == guidOf(owner) then return f end end
end
local function mine(c) return c.core.Model().mine end
local function applicants(c)
    local m = mine(c)
    return m and m.applicants or {}
end
local function reg(c, name) return c.core._test.own().L.regs[guidOf(name)] end
local function appTo(c, owner) return c.core._test.apps()[keyOf(owner)] end
local function tick(...)
    for i = 1, select("#", ...) do select(i, ...).core.Tick() end
end
local SPEC = { kind = "d", activity = 799, need = { t = 1, h = 1, d = 2 }, minLevel = 15,
               note = "on part d\226\128\153Orgrimmar, vocal à l\226\128\153entrée" }
local function post(c, spec)
    spec = spec or SPEC
    return c.core.List({ kind = spec.kind, activity = spec.activity, need = { t = spec.need.t, h = spec.need.h, d = spec.need.d },
                         minLevel = spec.minLevel, note = spec.note })
end

-- The usual guild: a leader, two applicants, a fourth member.
local A, B, C
local function guild(opts)
    world()
    member("Hugo Sapin", 60)
    member("Théo Mousse", 40)
    member("Léa Frêne", 52)
    member("Éloïse Lapierre", 12)
    A = client("Hugo Sapin", { roles = { t = true, d = true } })
    B = client("Théo Mousse", { roles = { t = true, h = true, d = true } })
    C = client("Léa Frêne", { roles = { h = true, d = true } })
    if not (opts and opts.noPost) then check(post(A), "the leader posts") end
end
local function lid() return mine(A).id end
-- An availability from `name` as A hears it; its id.
local flagSerial = 5000
local function flagUp(name)
    flagSerial = flagSerial + 1
    inj(A, name, "LF", { id = flagSerial, rev = flagSerial, kind = "a", activity = 0, roles = "thd", age = 0, note = "" })
    return flagSerial
end

--------------------------------------------------------------------------------
-- Encoding
--------------------------------------------------------------------------------
local cases = {
    GL = { id = 176480000000, rev = 176480000005, kind = "d", activity = 799, need = { t = 1, h = 0, d = 3 }, size = 2,
           minLevel = 15, age = 4, note = "Mortemines, vocal à l\226\128\153entrée" },
    LF = { id = 5, rev = 7, kind = "a", activity = 0, roles = "hd", age = 0, note = "dispo \194\171ce soir\194\187" },
    GX = { id = 5, reason = "f" }, LX = { id = 5 }, GQ = {},
    GA = { id = 5, op = 9, role = "h", note = "Prêtre, 1 h" }, GW = { id = 5, op = 9 }, GR = { id = 5, op = 9, code = "i" },
}
for _, kind in ipairs(G.KINDS) do
    local k, m = decode(assert(G.Line(kind, cases[kind])))
    eq(k, kind, kind .. ": the kind comes back")
    for field, v in pairs(cases[kind]) do
        if field == "need" then eq(m and nt(m.need), nt(v), "  " .. field)
        else eq(m and m[field], v, "  " .. kind .. " " .. field) end
    end
end

local function parses(kind, ...)
    local k, f = Wire.Decode(Wire.Encode(kind, ...))
    return G.Parse(k, f) ~= nil
end
local GL_OK = { "5", "5", "d", "799", "1/1/2", "1", "15", "0", "note" }
local function gl(i, v)
    local f = {}
    for j, x in ipairs(GL_OK) do f[j] = x end
    if i then f[i] = v end
    return parses("GL", f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], f[9])
end
check(gl(), "a valid GL parses")
check(not gl(1, "5a"), "an id with a letter is dropped")
check(not gl(1, "1234567890123"), "a 13-digit serial is dropped")
check(not gl(2, "4"), "a rev below its id is dropped")
check(not gl(3, "x"), "an unknown kind is dropped")
check(not gl(4, "1000000"), "an activity past 999999 is dropped")
check(not gl(5, "41/0/0"), "a need past 40 is dropped")
check(not gl(5, "1/1"), "a need without three counts is dropped")
check(not gl(6, "0"), "a size of 0 is dropped")
check(not gl(6, "41"), "a size past 40 is dropped")
check(not gl(7, "100"), "a minimum level past 99 is dropped")
check(not gl(8, "1441"), "an age past a day is dropped")
check(not gl(4, "0"), "no instance with a dungeon is dropped")
check(not parses("GL", "5", "5", "a", "0", "1/1/2", "1", "0", "0", " | "), "no instance and a note that cleans to nothing")
check(parses("GL", "5", "5", "a", "0", "1/1/2", "1", "0", "0", "quêtes élites"), "no instance with a note: kept")
check(parses("GL", "5", "5", "d", "799", "1/1/2", "1", "15", "0", "note", "extra"), "an extra field is ignored")
check(not parses("GA", "5", "6", "x", ""), "an unknown role is dropped")
check(not parses("GR", "5", "6", "z"), "an unknown answer is dropped")
check(not parses("LF", "5", "5", "a", "0", "", "0", ""), "an availability without roles is dropped")
check(not parses("LF", "5", "5", "a", "0", "dt", "0", ""), "roles out of order are dropped")
check(not parses("GW", "5"), "a withdrawal without its op is dropped")
eq(G.Parse(Wire.Decode(Wire.Encode("GX", "5", "?"))).reason, "x", "an unknown reason reads x")

-- EncodeFit: the note is cut to the 255 bytes, never inside a character nor
-- between a letter and its accent; "%" and "|" count 3 once escaped.
local function wholeChars(s)
    local n = 0
    for ch in s:gmatch("[%z\1-\127\192-\247][\128-\191]*") do
        local b = ch:byte()
        local want = b < 0x80 and 1 or b < 0xE0 and 2 or b < 0xF0 and 3 or 4
        if #ch ~= want then return false end
        n = n + #ch
    end
    return n == #s
end
for _, unit in ipairs({ "\195\169", "\226\130\172", "\240\157\132\158", "e\204\129", "%", "a" }) do
    for pad = 0, 3 do
        local note = string.rep("x", pad) .. string.rep(unit, 300)
        local line = Wire.EncodeFit("GA", "176480000000", "176480000001", "h", note)
        local _, f = Wire.Decode(line)
        local got = f[4]
        local units = (#got - pad) / #unit
        local ok = #line <= 255 and wholeChars(got) and units % 1 == 0
            and got == string.rep("x", pad) .. string.rep(unit, units)
            and #line + #Wire.Esc(unit) > 255
        check(ok, "EncodeFit cuts whole characters (" .. #unit .. "-byte unit, offset " .. pad .. "): " .. #line .. " bytes")
    end
end
eq(Wire.EncodeFit("GA", string.rep("1", 250), "2", "h", "x"), nil, "a fixed part too long is refused")

-- CleanNote: a "|" never survives, control characters become spaces, and the
-- accents stay: "à" ends in 0xA0, which a locale-dependent %s would match.
eq(G.CleanNote("  Salut |cffff0000rouge|r\n\tà  plus  "), "Salut cffff0000rouger à plus", "CleanNote strips, collapses, trims")
eq(G.CleanNote("\195\160"), "\195\160", "  à is kept whole")
eq(G.CleanNote("Note\194\160: ok"), "Note\194\160: ok", "  a non-breaking space is kept")
eq(G.CleanNote("\128\191abc"), "abc", "  stray bytes that aren't UTF-8 go")
eq(G.CleanNote(string.rep("é", 50), 40), string.rep("é", 40), "  a limit counts characters, not bytes")
eq(G.CleanNote("ae\204\129", 2), "ae\204\129", "  a letter and its combining accent count as one")

--------------------------------------------------------------------------------
-- Serials
--------------------------------------------------------------------------------
local last, prev, rising = 0, 0, true
for _ = 1, 20 do
    last = G.NextSerial(1000, last)
    if last <= prev then rising = false end
    prev = last
end
check(rising, "serials rise within one second")
check(G.NextSerial(1000, last) > last, "  a /reload with the clock frozen: still rising (the saved last)")
check(G.NextSerial(1001, last) > last, "  one second on after a burst: still rising")
check(G.NextSerial(1001, 0) > last, "  the save lost in a crash, restarting a second later: still rising")

guild()
eq(mine(A).rev, mine(A).id, "posting: rev = id")
A.core.Edit({ note = "autre" })
check(mine(A).rev > mine(A).id, "after an edit: rev > id")

--------------------------------------------------------------------------------
-- A listing reaches the guild; expiry and removal
--------------------------------------------------------------------------------
guild()
local l = listingOf(B, "Hugo Sapin")
check(l ~= nil, "a listing reaches a guildmate")
eq(l and l.activity, 799, "  its instance by id")
eq(l and nt(l.need), "1/1/2", "  the roles sought")
eq(l and l.capacity, 5, "  its capacity, from the activity")
eq(l and l.note, SPEC.note, "  the note, accents intact")
eq(#sentOf("GL", "Hugo Sapin"), 1, "  one GL")
advance(419)
check(listingOf(B, "Hugo Sapin") ~= nil, "still there at 6:59 unheard")
advance(1)
check(listingOf(B, "Hugo Sapin") == nil, "expired at 7:00")
tick(A)
check(listingOf(B, "Hugo Sapin") ~= nil, "a refresh of the same id brings it back: expiry is not a removal")
local oldId = lid()
A.core.TakeDown()
check(listingOf(B, "Hugo Sapin") == nil, "taken down: gone")
eq(sentOf("GX", "Hugo Sapin")[1].reason, "x", "  GX x")
inj(B, "Hugo Sapin", "GL", { id = oldId, rev = oldId, kind = "d", activity = 799, need = { t = 1, h = 1, d = 2 }, size = 1,
                             minLevel = 15, age = 1, note = "x" })
check(listingOf(B, "Hugo Sapin") == nil, "  a removed id never comes back")

-- Two changes within 10 s are one GL; a lower rev is ignored.
guild()
advance(2)
A.core.Edit({ note = "première" })
advance(3)
A.core.Edit({ note = "deuxième" })
eq(#sentOf("GL", "Hugo Sapin"), 1, "two changes within 10 s: nothing yet")
advance(5)
eq(#sentOf("GL", "Hugo Sapin"), 2, "  then one GL")
eq(listingOf(B, "Hugo Sapin").note, "deuxième", "  with the last change")
inj(B, "Hugo Sapin", "GL", { id = lid(), rev = lid(), kind = "d", activity = 799, need = { t = 1, h = 1, d = 2 }, size = 1,
                             minLevel = 15, age = 1, note = "ancienne" }, "WHISPER")
eq(listingOf(B, "Hugo Sapin").note, "deuxième", "a late copy with a lower rev is ignored")

-- An edit the others' decoder would drop is refused, and nothing is sent.
guild()
local glCount = #sentOf("GL", "Hugo Sapin")
local okE, whyE = A.core.Edit({ minLevel = 100 })
check(not okE and whyE == "level", "an edit to minimum level 100: refused")
okE, whyE = A.core.Edit({ minLevel = 15.5 })
check(not okE and whyE == "level", "  a fractional level: refused")
okE, whyE = A.core.Edit({ need = { t = 41, h = 0, d = 0 } })
check(not okE and whyE == "need", "  a need past 40: refused")
okE, whyE = A.core.Edit({ activity = 1000000 })
check(not okE and whyE == "activity", "  an activity past 999999: refused")
advance(10)
tick(A)
eq(#sentOf("GL", "Hugo Sapin"), glCount, "  nothing sent")
eq(mine(A).minLevel, 15, "  the listing unchanged")
check(A.core.Edit({ minLevel = 99 }), "  minimum level 99: accepted")

-- A GL held past its timeout never leaves; the entry stays due and leaves at the next tick.
guild({ noPost = true })
W.holdSend["Hugo Sapin"] = true
post(A)
advance(10)
W.holdSend["Hugo Sapin"] = nil
release()
eq(#sentOf("GL", "Hugo Sapin"), 0, "a GL past its timeout never leaves")
tick(A)
eq(#sentOf("GL", "Hugo Sapin"), 1, "  the next tick sends it")

--------------------------------------------------------------------------------
-- Ownership and order: entries are keyed by sender GUID
--------------------------------------------------------------------------------
guild({ noPost = true })
local function glFrom(id, note) return { id = id, rev = id, kind = "d", activity = 808, need = { t = 0, h = 1, d = 1 },
                                         size = 3, minLevel = 40, age = 2, note = note or "" } end
inj(B, "Hugo Sapin", "GL", glFrom(500, "Hugo"))
inj(B, "Léa Frêne", "GL", glFrom(500, "Léa"))
check(listingOf(B, "Hugo Sapin") and listingOf(B, "Léa Frêne"), "two leaders with the same id: two listings")
inj(B, "Léa Frêne", "GX", { id = 500, reason = "x" })
check(listingOf(B, "Hugo Sapin") ~= nil, "  a GX removes only its sender's")
inj(B, "Éloïse Lapierre", "GL", glFrom(200, "B"))
inj(B, "Éloïse Lapierre", "GL", glFrom(100, "A en retard"), "WHISPER")
eq(listingOf(B, "Éloïse Lapierre").id, 200, "a late copy of an older id never replaces a newer one")
inj(B, "Éloïse Lapierre", "GX", { id = 300, reason = "x" })
inj(B, "Éloïse Lapierre", "GL", glFrom(300))
check(listingOf(B, "Éloïse Lapierre") == nil, "a removal heard before its announcement holds")
inj(B, "Éloïse Lapierre", "GL", glFrom(400))
eq(listingOf(B, "Éloïse Lapierre") and listingOf(B, "Éloïse Lapierre").id, 400, "  a newer id shows")
inj(B, "Éloïse Lapierre", "GX", { id = 400, reason = "x" }, "WHISPER")
check(listingOf(B, "Éloïse Lapierre") ~= nil, "a GX by whisper is ignored (wrong channel)")
inj(B, "Personne Inconnue", "GL", glFrom(600))
eq(#B.core.Model().listings, 2, "an unknown sender is ignored")
member("Zoé Duval") member("Zoé Duval")
inj(B, "Zoé Duval", "GL", glFrom(600))
eq(#B.core.Model().listings, 2, "two members with that name: ignored")

-- A budget per sender: 20 board messages a minute.
guild({ noPost = true })
for i = 1, 25 do inj(B, "Léa Frêne", "GL", { id = 100, rev = 100 + i, kind = "d", activity = 808,
    need = { t = 0, h = 1, d = 1 }, size = 3, minLevel = 40, age = 0, note = "n" .. i }) end
eq(listingOf(B, "Léa Frêne").note, "n20", "the 21st message in 60 s is dropped")
inj(B, "Hugo Sapin", "GL", glFrom(700))
check(listingOf(B, "Hugo Sapin") ~= nil, "  another sender is unaffected")
advance(60)
inj(B, "Léa Frêne", "GL", { id = 100, rev = 200, kind = "d", activity = 808, need = { t = 0, h = 1, d = 1 }, size = 3,
                            minLevel = 40, age = 0, note = "après" })
eq(listingOf(B, "Léa Frêne").note, "après", "  a minute on: heard again")

-- Caps: 50 listings, the oldest heard goes first.
guild({ noPost = true })
for i = 1, 51 do
    member(string.format("Recrue %02d", i))
    advance(1)
    inj(B, string.format("Recrue %02d", i), "GL", glFrom(1000 + i))
end
eq(#B.core.Model().listings, 50, "at most 50 listings")
check(listingOf(B, "Recrue 01") == nil and listingOf(B, "Recrue 51") ~= nil, "  the oldest heard went")
-- ...but never one with an open application.
guild({ noPost = true })
member("Recrue 01")
inj(B, "Recrue 01", "GL", glFrom(1001))
check(B.core.Apply(keyOf("Recrue 01"), "h"), "an application to the oldest listing")
for i = 2, 51 do
    member(string.format("Recrue %02d", i))
    advance(1)
    inj(B, string.format("Recrue %02d", i), "GL", glFrom(1000 + i))
end
check(listingOf(B, "Recrue 01") ~= nil, "  at the cap, the listing applied to stays")
check(listingOf(B, "Recrue 02") == nil, "  the oldest without an application goes")
check(B.core.Withdraw(keyOf("Recrue 01")), "  it can be withdrawn")
eq(#sentOf("GW", "Théo Mousse", "Recrue 01"), 1, "  its GW leaves")
-- A withdrawal still queued keeps its listing pinned until its GW leaves.
guild({ noPost = true })
member("Recrue 01")
inj(B, "Recrue 01", "GL", glFrom(1001))
B.core.Apply(keyOf("Recrue 01"), "h")
W.holdSend["Théo Mousse"] = true
B.core.Withdraw(keyOf("Recrue 01"))
for i = 2, 51 do
    member(string.format("Recrue %02d", i))
    advance(0.1)
    inj(B, string.format("Recrue %02d", i), "GL", glFrom(1000 + i))
end
eq(#B.core.Model().listings, 50, "a withdrawal still queued: the cache holds 50")
check(listingOf(B, "Recrue 01") ~= nil and listingOf(B, "Recrue 02") == nil, "  its listing pinned, the next oldest gone")
W.holdSend["Théo Mousse"] = nil
release()
eq(#sentOf("GW", "Théo Mousse", "Recrue 01"), 1, "a GW held while the cache filled: it still leaves")
member("Recrue 52")
advance(0.1)
inj(B, "Recrue 52", "GL", glFrom(1052))
check(listingOf(B, "Recrue 01") == nil, "  once it left, the listing is no longer pinned")

--------------------------------------------------------------------------------
-- What leaves the queue (still())
--------------------------------------------------------------------------------
guild({ noPost = true })
W.holdSend["Hugo Sapin"] = true
post(A)
A.core.TakeDown()
release()
eq(#sentOf("GL", "Hugo Sapin"), 0, "a GL held past a take-down never leaves")
eq(#sentOf("GX", "Hugo Sapin"), 1, "  the GX does")
W.holdSend["Hugo Sapin"] = nil

guild()
W.holdSend["Hugo Sapin"] = true
A.core.Edit({ note = "plus tard" })
advance(10)                                       -- its copy waits in ChatThrottleLib
A.core.Edit({ note = "encore" })
W.sent = {}
release()
eq(#sentOf("GL", "Hugo Sapin"), 0, "a held copy whose rev went stale never leaves")
W.holdSend["Hugo Sapin"] = nil
tick(A)
local gls = sentOf("GL", "Hugo Sapin")
eq(#gls, 1, "  the current rev leaves at the next tick")
eq(gls[1] and gls[1].note, "encore", "  the newer one")

-- The query token: a GQ held past its timeout never leaves; the next waits 60 s.
guild()
W.holdSend["Théo Mousse"] = true
check(B.core.Query("page"), "a query leaves")
advance(10)
release()
eq(#sentOf("GQ"), 0, "held past its timeout: it never leaves")
W.holdSend["Théo Mousse"] = nil
tick(B)
eq(#sentOf("GQ"), 0, "  no second one before 60 s")
advance(60)
tick(B)
eq(#sentOf("GQ"), 1, "  then the query, still wanted, leaves")
-- A reset (a guild change) while a GQ waits in the queue: only the new core's query leaves.
guild()
W.holdSend["Théo Mousse"] = true
B.core.Query("page")
B.core.Reset()
B.core.Query("page")
release()
W.holdSend["Théo Mousse"] = nil
eq(#sentOf("GQ"), 1, "a GQ queued before a reset never leaves; the new one does")
-- A known failure keeps it wanted, with no gap.
guild()
W.results["Théo Mousse"] = 11
B.core.Query("page")
W.results["Théo Mousse"] = nil
tick(B)
eq(#sentOf("GQ"), 1, "a refused query is retried at the next tick")

-- A removal is kept until sent, and given up after 7 min.
guild()
W.lockdown["Hugo Sapin"] = true
A.core.TakeDown()
tick(A)
eq(#sentOf("GX"), 0, "under a lockdown the GX waits")
W.lockdown["Hugo Sapin"] = nil
tick(A)
eq(#sentOf("GX"), 1, "  and leaves at the first clear tick")
tick(A)
eq(#sentOf("GX"), 1, "  once")
guild()
W.lockdown["Hugo Sapin"] = true
A.core.TakeDown()
advance(420)
tick(A)
W.lockdown["Hugo Sapin"] = nil
tick(A)
eq(#sentOf("GX"), 0, "a removal past its 7 min is given up")
-- A send refused by the throttle (result 3) leaves the entry dirty for the next tick.
guild({ noPost = true })
W.results["Hugo Sapin"] = 3
post(A)
eq(#sentOf("GL"), 0, "a GL refused by the throttle")
W.results["Hugo Sapin"] = nil
tick(A)
eq(#sentOf("GL"), 1, "  is sent at the next tick")

--------------------------------------------------------------------------------
-- Catching up: one query
--------------------------------------------------------------------------------
guild()
local B2 = client("Théo Mousse", { last = B.last })                    -- B after a /reload: nothing heard
B = B2
check(listingOf(B, "Hugo Sapin") == nil, "after a /reload the board is empty")
check(B.core.Query("page"), "the page asks")
eq(#sentOf("GQ"), 1, "  one GQ on GUILD")
eq(sentOf("GQ")[1].channel, "GUILD", "  on GUILD")
A.core.Edit({ note = "modifiée pendant l\226\128\153attente" })
advance(0.5)
local answer = sentOf("GL", "Hugo Sapin", "Théo Mousse")
eq(#answer, 1, "only the owner answers, by whisper, after its wait")
eq(answer[1] and answer[1].rev, mine(A).rev, "  built from the entry as it is then")
eq(#sentOf("GL", "Léa Frêne"), 0, "a guildmate with nothing listed doesn't answer")
check(listingOf(B, "Hugo Sapin") ~= nil, "  the board is refilled")
advance(100)
check(not B.core.Query("page"), "no second query from the page within 5 min")
check(B.core.Query("world"), "  after a loading screen, 60 s is enough")
-- Many askers, one owner: 20 answers a minute.
guild()
for i = 1, 25 do
    member(string.format("Recrue %02d", i))
    inj(A, string.format("Recrue %02d", i), "GQ", {})
end
advance(3)
local whispered = 0
for _, s in ipairs(W.sent) do if s.from == "Hugo Sapin" and s.channel == "WHISPER" then whispered = whispered + 1 end end
eq(whispered, 20, "an owner answers 20 askers a minute")

-- "Mis à jour" (#76): the later of the last board message accepted and the
-- last GQ known sent.
guild({ noPost = true })
eq(B.core.Model().updatedAt, nil, "updated: nothing heard or asked yet")
W.holdSend["Théo Mousse"] = true
B.core.Query("page")
advance(1)
eq(B.core.Model().updatedAt, nil, "  a GQ still in the queue isn't an update")
W.holdSend["Théo Mousse"] = nil
release()
eq(B.core.Model().updatedAt, 1, "  a GQ known sent is")
advance(30)
inj(B, "Hugo Sapin", "GL", glFrom(500))
eq(B.core.Model().updatedAt, 31, "  a listing heard is")
advance(30)
inj(B, "Hugo Sapin", "GL", glFrom(400), "WHISPER")
eq(B.core.Model().updatedAt, 31, "  an older copy the board ignores isn't")
inj(B, "Hugo Sapin", "GL", glFrom(500))
eq(B.core.Model().updatedAt, 61, "  the same listing sent again is")
advance(30)
inj(B, "Léa Frêne", "LF", { id = 700, rev = 700, kind = "a", activity = 0, roles = "hd", age = 0, note = "" })
eq(B.core.Model().updatedAt, 91, "  an availability heard is")
advance(30)
inj(B, "Hugo Sapin", "GX", { id = 500, reason = "x" })
eq(B.core.Model().updatedAt, 121, "  a removal is")
advance(400)
B.core.Query("page")
eq(B.core.Model().updatedAt, 521, "  a later GQ moves it on")
local fresh = client("Théo Mousse", { last = B.last, carry = { lastSent = W.clock } })
eq(fresh.core.Model().updatedAt, nil, "  a GQ carried from a core switched off isn't this core's")
B.core.Reset()
eq(B.core.Model().updatedAt, nil, "  a reset forgets it")

--------------------------------------------------------------------------------
-- The application contract: the leader's register
--------------------------------------------------------------------------------
local function ga(op, role, note) return { id = lid(), op = op, role = role, note = note or "" } end
local function gw(op) return { id = lid(), op = op } end

-- Every delivery order of two applications and their two withdrawals: no row
-- in the end, and no alert after the last withdrawal.
local msgs = { { "GA", 10, "h" }, { "GA", 12, "d" }, { "GW", 10 }, { "GW", 12 } }
local function permutations(n)
    local out = {}
    local function go(prefix, used)
        if #prefix == n then out[#out + 1] = { unpack(prefix) }; return end
        for i = 1, n do
            if not used[i] then
                used[i] = true
                prefix[#prefix + 1] = i
                go(prefix, used)
                prefix[#prefix] = nil
                used[i] = false
            end
        end
    end
    go({}, {})
    return out
end
local orders, clean = 0, 0
for _, order in ipairs(permutations(4)) do
    guild()
    local alertsAfter = 0
    local withdrawnLast = false
    for _, i in ipairs(order) do
        local msg = msgs[i]
        local before = #A.alerts
        if msg[1] == "GA" then inj(A, "Théo Mousse", "GA", ga(msg[2], msg[3])) else inj(A, "Théo Mousse", "GW", gw(msg[2])) end
        if withdrawnLast then alertsAfter = alertsAfter + #A.alerts - before end
        if msg[1] == "GW" and msg[2] == 12 then withdrawnLast = true end
    end
    orders = orders + 1
    if #applicants(A) == 0 and alertsAfter == 0 and #A.alerts <= 1 then clean = clean + 1 end
end
eq(clean, orders, "all 24 orders of two applications and two withdrawals end with no row and no late alert")

-- GA(12) and GW(12) in both orders, then a join by a plain /inv and two
-- scans: no row (an older application's role doesn't come back).
for _, order in ipairs({ "GA first", "GW first" }) do
    guild()
    inj(A, "Théo Mousse", "GA", ga(10, "h"))
    if order == "GA first" then
        inj(A, "Théo Mousse", "GA", ga(12, "d"))
        inj(A, "Théo Mousse", "GW", gw(12))
    else
        inj(A, "Théo Mousse", "GW", gw(12))
        inj(A, "Théo Mousse", "GA", ga(12, "d"))
    end
    party("Hugo Sapin", "Théo Mousse")
    A.core.GroupChanged()
    A.core.GroupChanged()
    eq(#applicants(A), 0, order .. ", then a plain /inv: no applicant row")
    eq(nt(mine(A).need), "1/1/2", "  the need unchanged")
    eq(mine(A).size, 2, "  the size follows the group")
end
guild()
inj(A, "Théo Mousse", "GA", ga(12, "d"))
party("Hugo Sapin", "Théo Mousse")
A.core.GroupChanged()
inj(A, "Théo Mousse", "GW", gw(12))
A.core.GroupChanged()
eq(#applicants(A), 0, "a GW between the two scans: no row either")
eq(nt(mine(A).need), "1/1/2", "  the need unchanged")

-- An invite as healer, then a withdrawal and a new application as damage,
-- then the game's invite accepted: healer credited, in both orders.
for _, order in ipairs({ "join seen first", "GA seen first" }) do
    guild()
    inj(A, "Théo Mousse", "GA", ga(10, "h"))
    check(A.core.Invite(guidOf("Théo Mousse")), order .. ": Inviter")
    inj(A, "Théo Mousse", "GW", gw(10))
    advance(2)
    if order == "join seen first" then
        party("Hugo Sapin", "Théo Mousse")
        A.core.GroupChanged()
        inj(A, "Théo Mousse", "GA", ga(12, "d"))
    else
        inj(A, "Théo Mousse", "GA", ga(12, "d"))
        party("Hugo Sapin", "Théo Mousse")
        A.core.GroupChanged()
    end
    eq(nt(mine(A).need), "1/0/2", "  the healer spot is credited, damage unchanged")
    eq(codes("Hugo Sapin"), "i", "  no refusal")
    eq(reg(A, "Théo Mousse").outcome, "joined", "  joined")
end
for _, order in ipairs({ "join seen first", "GA seen first" }) do
    guild({ noPost = true })
    post(A, { kind = "d", activity = 799, need = { t = 0, h = 1, d = 0 }, minLevel = 0, note = "" })
    inj(A, "Théo Mousse", "GA", ga(10, "h"))
    A.core.Invite(guidOf("Théo Mousse"))
    inj(A, "Théo Mousse", "GW", gw(10))
    if order == "join seen first" then
        party("Hugo Sapin", "Théo Mousse")
        A.core.GroupChanged()
        inj(A, "Théo Mousse", "GA", ga(12, "d"))
    else
        inj(A, "Théo Mousse", "GA", ga(12, "d"))
        party("Hugo Sapin", "Théo Mousse")
        A.core.GroupChanged()
    end
    eq(mine(A).ended, "f", "only a healer sought, " .. order .. ": filled")
end

-- Roles are credited only for the board's own invite.
local function joinedNeed(setup)
    guild()
    setup()
    party("Hugo Sapin", "Théo Mousse")
    A.core.GroupChanged()
    return nt(mine(A).need)
end
eq(joinedNeed(function() inj(A, "Théo Mousse", "GA", ga(10, "h")) end), "1/1/2",
    "a plain invite with no board attempt: the need unchanged")
eq(joinedNeed(function()
    inj(A, "Théo Mousse", "GA", ga(10, "h"))
    A.core.Decline(guidOf("Théo Mousse"))
end), "1/1/2", "a declined applicant joining by a plain invite: unchanged")
eq(joinedNeed(function() inj(A, "Théo Mousse", "GW", gw(12)) end), "1/1/2", "a GW before any GA, then a join: unchanged")
eq(joinedNeed(function()
    inj(A, "Théo Mousse", "GA", ga(10, "h"))
    A.core.Invite(guidOf("Théo Mousse"))
    inj(A, "Théo Mousse", "GA", ga(12, "d"))
    A.core.Invite(guidOf("Théo Mousse"))
end), "1/1/2", "invites for two roles (ambiguous): unchanged")
eq(joinedNeed(function()
    inj(A, "Théo Mousse", "GA", ga(10, "h"))
    A.core.Invite(guidOf("Théo Mousse"))
    check(A.core.InviteFlag(guidOf("Théo Mousse"), flagUp("Théo Mousse")), "  the availability's Inviter")
end), "1/1/2", "a healer invite, then a plain invite from the availability: unchanged")
eq(joinedNeed(function()
    inj(A, "Théo Mousse", "GA", ga(10, "h"))
    A.core.Invite(guidOf("Théo Mousse"))
    advance(120)
    tick(A)
    check(reg(A, "Théo Mousse").outcome == "pending", "  an invite lapses after 120 s: Réinviter")
end), "1/0/2", "a lapsed healer invite, then a chat /inv accepted: healer credited (the board saw one role)")

-- The stale click: already in the group, the roster's debounce not run yet.
guild()
inj(A, "Théo Mousse", "GA", ga(10, "h"))
A.core.Invite(guidOf("Théo Mousse"))
inj(A, "Théo Mousse", "GA", ga(12, "d"))
party("Hugo Sapin", "Théo Mousse")
local invites = #W.invites
local ok, why = A.core.Invite(guidOf("Théo Mousse"))
check(not ok and why == "member", "Inviter on a member: refused, as a member")
eq(#W.invites, invites, "  no game invite")
eq(reg(A, "Théo Mousse").invitedRole, "h", "  the invited role unchanged")
eq(nt(mine(A).need), "1/0/2", "  joined, the healer spot credited")
guild()
inj(A, "Théo Mousse", "GA", ga(10, "h"))
A.core.Invite(guidOf("Théo Mousse"))
party("Hugo Sapin", "Théo Mousse")
A.core.InviteFlag(guidOf("Théo Mousse"))
eq(reg(A, "Théo Mousse").invitedRole, "h", "the availability's Inviter on a member: not ambiguous")
eq(nt(mine(A).need), "1/0/2", "  the healer spot credited")
guild()
inj(A, "Théo Mousse", "GA", ga(10, "h"))
A.core.Decline(guidOf("Théo Mousse"))
party("Hugo Sapin", "Théo Mousse")
inj(A, "Théo Mousse", "GA", ga(12, "d"))
eq(codes("Hugo Sapin"), "d", "a GA from a declined member: no second answer")
guild()
inj(A, "Théo Mousse", "GA", ga(10, "h"))
party("Hugo Sapin", "Théo Mousse")
A.core.Decline(guidOf("Théo Mousse"))
eq(codes("Hugo Sapin"), "", "Refuser on a member: no GR d")
eq(reg(A, "Théo Mousse").outcome, "joined", "  joined")

-- A first contact by a plain /inv, or there at posting: a former member's
-- applications are refused, with no row, alert or credit.
guild()
party("Hugo Sapin", "Théo Mousse")
A.core.GroupChanged()
leaveGroup("Théo Mousse")
A.core.GroupChanged()
inj(A, "Théo Mousse", "GA", ga(10, "h"))
inj(A, "Théo Mousse", "GA", ga(12, "h"))
eq(codes("Hugo Sapin"), "f,f", "a former member (a plain /inv) applying twice: refused twice")
eq(#applicants(A), 0, "  no row")
eq(#A.alerts, 0, "  no alert")
eq(nt(mine(A).need), "1/1/2", "  no credit")
guild({ noPost = true })
party("Hugo Sapin", "Théo Mousse")
check(post(A, { kind = "d", activity = 799, need = { t = 1, h = 1, d = 1 }, minLevel = 0, note = "" }), "posting in a group of two")
leaveGroup("Théo Mousse")
A.core.GroupChanged()
inj(A, "Théo Mousse", "GA", ga(10, "h"))
eq(codes("Hugo Sapin"), "f", "a member there at posting, who left and applies: refused")
guild({ noPost = true })
B.core.RaiseFlag({ kind = "a", activity = 0, roles = "thd", note = "dispo" })
post(A)
check(A.core.InviteFlag(guidOf("Théo Mousse"), flagOf(A, "Théo Mousse").id), "the availability's Inviter")
party("Hugo Sapin", "Théo Mousse")
A.core.GroupChanged()
A.core.GroupChanged()
eq(#applicants(A), 0, "an availability's invitee joining: no applicant row")
eq(mine(A).size, 2, "  the size updates")

-- A duplicate GA after leaving gets no answer; a new one is refused.
guild()
inj(A, "Théo Mousse", "GA", ga(10, "h"))
A.core.Invite(guidOf("Théo Mousse"))
party("Hugo Sapin", "Théo Mousse")
A.core.GroupChanged()
inj(A, "Théo Mousse", "GA", ga(12, "d"))
leaveGroup("Théo Mousse")
A.core.GroupChanged()
inj(A, "Théo Mousse", "GA", ga(12, "d"))
eq(codes("Hugo Sapin"), "i", "a GA arriving while a member, repeated after leaving: no answer")
inj(A, "Théo Mousse", "GA", ga(14, "d"))
eq(codes("Hugo Sapin"), "i,f", "  a new one: refused")
eq(nt(mine(A).need), "1/0/2", "  credited once")

-- The availability's Inviter before any application makes it ambiguous.
guild()
A.core.InviteFlag(guidOf("Théo Mousse"), flagUp("Théo Mousse"))
inj(A, "Théo Mousse", "GA", ga(10, "h"))
A.core.Invite(guidOf("Théo Mousse"))
party("Hugo Sapin", "Théo Mousse")
A.core.GroupChanged()
eq(nt(mine(A).need), "1/1/2", "an availability invite before the application: ambiguous, need unchanged")

-- A declined applicant who accepts an earlier invite anyway: credited once.
guild()
inj(A, "Théo Mousse", "GA", ga(10, "h"))
A.core.Invite(guidOf("Théo Mousse"))
A.core.Decline(guidOf("Théo Mousse"))
party("Hugo Sapin", "Théo Mousse")
A.core.GroupChanged()
A.core.GroupChanged()
eq(nt(mine(A).need), "1/0/2", "a declined applicant accepting the earlier invite: credited once")

-- A lost decline, then a new GA after the role filled: the decline first.
guild()
inj(A, "Théo Mousse", "GA", ga(10, "h"))
W.results["Hugo Sapin"] = 11
A.core.Decline(guidOf("Théo Mousse"))
W.results["Hugo Sapin"] = nil
A.core.Edit({ need = { t = 1, h = 0, d = 2 } })
inj(A, "Théo Mousse", "GA", ga(12, "h"))
inj(A, "Théo Mousse", "GA", ga(12, "h"))
eq(codes("Hugo Sapin"), "d,d", "a new GA after a lost decline: GR d, not f; a duplicate gets it again")

-- Every roster scan sees the member again: the role is credited once.
guild()
inj(A, "Théo Mousse", "GA", ga(10, "d"))
A.core.Invite(guidOf("Théo Mousse"))
party("Hugo Sapin", "Théo Mousse")
A.core.GroupChanged()
A.core.GroupChanged()
A.core.GroupChanged()
eq(nt(mine(A).need), "1/1/1", "three scans of a joined damage dealer: one damage spot credited")

-- A credited member who leaves, /reloads and applies again: refused, no second credit.
guild()
inj(A, "Théo Mousse", "GA", ga(10, "h"))
A.core.Invite(guidOf("Théo Mousse"))
party("Hugo Sapin", "Théo Mousse")
A.core.GroupChanged()
leaveGroup("Théo Mousse")
A.core.GroupChanged()
inj(A, "Théo Mousse", "GA", ga(20, "h"))
eq(codes("Hugo Sapin"), "i,f", "a credited member applying again: refused")
eq(nt(mine(A).need), "1/0/2", "  no second credit")

-- The alert: once per GUID per listing, across withdrawals.
guild()
inj(A, "Théo Mousse", "GA", ga(10, "h", "Prêtresse... non : Prêtre"))
inj(A, "Théo Mousse", "GW", gw(10))
inj(A, "Théo Mousse", "GA", ga(12, "d"))
eq(#A.alerts, 1, "one alert per applicant per listing, across withdraw and reapply")
eq(A.alerts[1].note, "Prêtresse... non : Prêtre", "  with the note")
eq(A.alerts[1].kind .. " " .. A.alerts[1].activity .. " " .. A.alerts[1].op, "d 799 10", "  the listing's kind and activity, the op")

-- The leader's checks: a role not sought, a level under the minimum, 30 waiting.
guild()
A.core.Edit({ need = { t = 1, h = 0, d = 2 } })
inj(A, "Théo Mousse", "GA", ga(10, "h"))
eq(codes("Hugo Sapin"), "f", "a role no longer sought: refused")
inj(A, "Éloïse Lapierre", "GA", ga(10, "d"))
eq(codes("Hugo Sapin"), "f,f", "a level under the minimum (from the roster): refused")
guild()
for i = 1, 31 do
    member(string.format("Recrue %02d", i), 60)
    inj(A, string.format("Recrue %02d", i), "GA", ga(10 + i, "d"))
end
eq(#applicants(A), 30, "at most 30 waiting rows")
eq(codes("Hugo Sapin"), "f", "  the 31st refused")
inj(A, "Recrue 05", "GA", ga(100, "t"))
eq(#applicants(A), 30, "  a replacement by an applicant already waiting isn't refused")
eq(reg(A, "Recrue 05").role, "t", "  its row takes the new role")

-- The per-role count of current invites (the warning on a second invite for
-- the last spot).
guild()
inj(A, "Théo Mousse", "GA", ga(10, "h"))
inj(A, "Léa Frêne", "GA", ga(10, "h"))
A.core.Invite(guidOf("Théo Mousse"))
A.core.Invite(guidOf("Léa Frêne"))
eq(mine(A).invites.h, 2, "two healers invited for one spot: counted")
party("Hugo Sapin", "Théo Mousse")
eq(mine(A).invites.h, 1, "  a member no longer counts")

-- Inviter only on a pending row; in a group and not its leader, refused.
guild()
inj(A, "Théo Mousse", "GA", ga(10, "h"))
A.core.Invite(guidOf("Théo Mousse"))
check(not A.core.Invite(guidOf("Théo Mousse")), "an invited row has no Inviter")
guild()
inj(A, "Théo Mousse", "GA", ga(10, "h"))
A.core.Invite(guidOf("Théo Mousse"))
advance(120)
tick(A)
local invited = #W.invites
check(A.core.Invite(guidOf("Théo Mousse")), "Réinviter after 120 s: another game invite")
eq(#W.invites, invited + 1, "  sent")
guild()
inj(A, "Théo Mousse", "GA", ga(10, "h"))
A.inviteFails = true
local okInv, whyInv = A.core.Invite(guidOf("Théo Mousse"))
check(not okInv and whyInv == "invite", "an invite that raises: refused, the click unbroken")
eq(reg(A, "Théo Mousse").outcome, "pending", "  the row still pending")

--------------------------------------------------------------------------------
-- The application contract: the applicant's side, through the network
--------------------------------------------------------------------------------
guild()
check(B.core.Apply(keyOf("Hugo Sapin"), "h", "Prêtre, dispo 1 h"), "B applies")
eq(reg(A, "Théo Mousse").outcome, "pending", "  a pending row on the leader's side")
eq(reg(A, "Théo Mousse").note, "Prêtre, dispo 1 h", "  with the note")
eq(#A.alerts, 1, "  one alert")
check(not B.core.Apply(keyOf("Hugo Sapin"), "d"), "applying again within 10 s: refused at the source")
advance(10)
check(B.core.Apply(keyOf("Hugo Sapin"), "d"), "  10 s on: a second application to the same listing")
eq(#applicants(A), 1, "  still one row")
eq(#A.alerts, 1, "  still one alert")
eq(reg(A, "Théo Mousse").role, "d", "  the row is the newer application")
-- A withdrawal whose GW fails, then a new application: the old GW, retried,
-- can't touch it.
local firstOp = appTo(B, "Hugo Sapin").op
W.results["Théo Mousse"] = 11
B.core.Withdraw(keyOf("Hugo Sapin"))
W.results["Théo Mousse"] = nil
advance(10)
check(B.core.Apply(keyOf("Hugo Sapin"), "h"), "a new application after a withdrawal that didn't leave")
tick(B)
eq(#sentOf("GW", "Théo Mousse"), 1, "  the old GW is retried")
eq(sentOf("GW", "Théo Mousse")[1].op, firstOp, "  with its own op")
eq(reg(A, "Théo Mousse").outcome, "pending", "  the new application stands")
-- A late invite for an older op is ignored.
inj(B, "Hugo Sapin", "GR", { id = lid(), op = firstOp, code = "i" })
eq(appTo(B, "Hugo Sapin").state, "sent", "a late GR i for an older op is ignored")
-- The answer for the current one counts once.
A.core.Invite(guidOf("Théo Mousse"))
eq(appTo(B, "Hugo Sapin").state, "invited", "GR i: invited")
advance(120)
tick(B)
eq(appTo(B, "Hugo Sapin").state, "sent", "  120 s on: back to sent")
inj(B, "Hugo Sapin", "GR", { id = lid(), op = appTo(B, "Hugo Sapin").op, code = "i" })
eq(appTo(B, "Hugo Sapin").state, "sent", "  a repeated GR i after the timer changes nothing")

-- Refusals in reverse order: no application stays open, the slot is free.
guild()
B.core.Apply(keyOf("Hugo Sapin"), "h")
local op1 = appTo(B, "Hugo Sapin").op
advance(10)
B.core.Apply(keyOf("Hugo Sapin"), "d")
local op2 = appTo(B, "Hugo Sapin").op
inj(B, "Hugo Sapin", "GR", { id = lid(), op = op2, code = "f" })
inj(B, "Hugo Sapin", "GR", { id = lid(), op = op1, code = "f" })
eq(appTo(B, "Hugo Sapin").state, "refused", "two refusals in reverse order: refused")
check(appTo(B, "Hugo Sapin").result, "  a result line to dismiss")
B.core.Dismiss(keyOf("Hugo Sapin"))
eq(appTo(B, "Hugo Sapin"), nil, "  dismissed")

-- Five open applications at most; a refusal frees a slot at once.
guild({ noPost = true })
for i = 1, 6 do
    local name = string.format("Chef %02d", i)
    member(name, 60)
    local leader = client(name)
    post(leader)
end
for i = 1, 5 do check(B.core.Apply(keyOf(string.format("Chef %02d", i)), "d"), "application " .. i) end
local okSix, whySix = B.core.Apply(keyOf("Chef 06"), "d")
check(not okSix and whySix == "slots", "a 6th open application: refused at the source")
inj(B, "Chef 01", "GR", { id = W.clients["Chef 01"].core.Model().mine.id, op = appTo(B, "Chef 01").op, code = "f" })
check(B.core.Apply(keyOf("Chef 06"), "d"), "  a refusal frees a slot at once")

-- A known failure fails the application; a timeout doesn't.
guild()
W.results["Théo Mousse"] = 11
B.core.Apply(keyOf("Hugo Sapin"), "h")
eq(appTo(B, "Hugo Sapin").state, "failed", "a GA refused by the client: failed")
eq(appTo(B, "Hugo Sapin").reason, "lockdown", "  result 11: the lockdown reason")
B.core.Dismiss(keyOf("Hugo Sapin"))
eq(appTo(B, "Hugo Sapin"), nil, "  OK dismisses a failed application (Codex, #56)")
W.results["Théo Mousse"] = 3
advance(10)
B.core.Apply(keyOf("Hugo Sapin"), "h")
eq(appTo(B, "Hugo Sapin").reason, "throttle", "  result 3: the throttle's own reason")
W.results["Théo Mousse"] = nil
W.lockdown["Théo Mousse"] = true
advance(10)
local okL, whyL = B.core.Apply(keyOf("Hugo Sapin"), "h")
check(not okL and whyL == "lockdown", "applying under a lockdown fails at once")
W.lockdown["Théo Mousse"] = nil
advance(10)
W.holdSend["Théo Mousse"] = true
B.core.Apply(keyOf("Hugo Sapin"), "h")
advance(10)
eq(appTo(B, "Hugo Sapin").state, "failed", "a GA past its timeout: failed (Comm never sends it after)")
eq(appTo(B, "Hugo Sapin").reason, "throttle", "  as the throttle")
release()
eq(reg(A, "Théo Mousse"), nil, "  and it never leaves")
W.holdSend["Théo Mousse"] = nil
-- A held GA withdrawn, or overtaken by a join, never leaves; the GW does.
guild()
W.holdSend["Théo Mousse"] = true
B.core.Apply(keyOf("Hugo Sapin"), "h")
B.core.Withdraw(keyOf("Hugo Sapin"))
release()
W.holdSend["Théo Mousse"] = nil
eq(#sentOf("GA", "Théo Mousse"), 0, "a held GA withdrawn before it left: it never leaves")
eq(#sentOf("GW", "Théo Mousse"), 1, "  the GW does")
eq(#A.alerts, 0, "  the leader is never alerted")
guild()
W.holdSend["Théo Mousse"] = true
B.core.Apply(keyOf("Hugo Sapin"), "h")
party("Hugo Sapin", "Théo Mousse")
B.core.GroupChanged()
release()
W.holdSend["Théo Mousse"] = nil
eq(#sentOf("GA", "Théo Mousse"), 0, "a held GA overtaken by joining the group: it never leaves")
-- A held GA superseded by a new application never leaves.
guild()
W.holdSend["Théo Mousse"] = true
B.core.Apply(keyOf("Hugo Sapin"), "h")
advance(10)
B.core.Apply(keyOf("Hugo Sapin"), "d")
release()
eq(#sentOf("GA", "Théo Mousse"), 1, "of two held applications, only the current one leaves")
eq(sentOf("GA", "Théo Mousse")[1].role, "d", "  the newer")
W.holdSend["Théo Mousse"] = nil

-- The listing expires on the applicant's side; the leader's refresh at
-- minute nine brings it back, and the invite counts.
guild()
B.core.Apply(keyOf("Hugo Sapin"), "h")
advance(419)
check(not listingOf(B, "Hugo Sapin").expired, "a listing applied to, 6:59 unheard: not expired")
advance(1)
check(listingOf(B, "Hugo Sapin").expired, "  7:00: expired")
advance(120)
local pinned = listingOf(B, "Hugo Sapin")
check(pinned and pinned.expired, "expired locally, the listing applied to stays, disabled")
eq(appTo(B, "Hugo Sapin").state, "sent", "  the application kept")
tick(A)
A.core.Invite(guidOf("Théo Mousse"))
eq(appTo(B, "Hugo Sapin").state, "invited", "  the refresh brings it back; the invite counts")

-- Withdraw, apply again while solo, accept the outstanding invite: the leader
-- sees the join first, then the GA: joined, no refusal. A GR f before B's own
-- group update still ends joined.
guild()
B.core.Apply(keyOf("Hugo Sapin"), "h")
A.core.Invite(guidOf("Théo Mousse"))
B.core.Withdraw(keyOf("Hugo Sapin"))
advance(10)
W.holdDeliver = true
B.core.Apply(keyOf("Hugo Sapin"), "d")
W.holdDeliver = false
party("Hugo Sapin", "Théo Mousse")
A.core.GroupChanged()
deliverInbox()
eq(reg(A, "Théo Mousse").outcome, "joined", "the join seen before the new GA: joined")
eq(codes("Hugo Sapin"), "i", "  no refusal")
eq(nt(mine(A).need), "1/0/2", "  the healer spot credited")
inj(B, "Hugo Sapin", "GR", { id = lid(), op = appTo(B, "Hugo Sapin").op, code = "f" })
B.core.GroupChanged()
eq(appTo(B, "Hugo Sapin").state, "joined", "a GR f before B's own group update: still joined")

-- Expiry at the edge: invited at 29:59, expired at 30:00, the group update at 30:01.
guild()
B.core.Apply(keyOf("Hugo Sapin"), "h")
advance(1799)
A.core.Invite(guidOf("Théo Mousse"))
advance(1)
tick(A, B)
eq(reg(A, "Théo Mousse").outcome, "expired", "at 30:00 the leader's row expires")
eq(appTo(B, "Hugo Sapin").state, "expired", "  and the application")
advance(1)
party("Hugo Sapin", "Théo Mousse")
A.core.GroupChanged()
B.core.GroupChanged()
eq(reg(A, "Théo Mousse").outcome, "joined", "the group update at 30:01: joined on the leader's side")
eq(appTo(B, "Hugo Sapin").state, "joined", "  and on the applicant's")
eq(nt(mine(A).need), "1/0/2", "  the healer spot credited")

-- Joining a group withdraws one's other applications and lowers one's availability.
guild()
post(C, { kind = "d", activity = 808, need = { t = 1, h = 1, d = 1 }, minLevel = 0, note = "" })
B.core.RaiseFlag({ kind = "d", activity = 0, roles = "hd", note = "" })
B.core.Apply(keyOf("Hugo Sapin"), "h")
B.core.Apply(keyOf("Léa Frêne"), "h")
party("Hugo Sapin", "Théo Mousse")
B.core.GroupChanged()
eq(appTo(B, "Hugo Sapin").state, "joined", "joining the leader's group: joined")
eq(appTo(B, "Léa Frêne").state, "withdrawn", "  the other application withdrawn")
eq(#sentOf("GW", "Théo Mousse", "Léa Frêne"), 1, "  by a GW")
eq(#sentOf("LX", "Théo Mousse"), 1, "  the availability lowered")

-- A new listing from the same leader (a /reload, then a new post) replaces
-- the old one: its applications close.
guild()
B.core.Apply(keyOf("Hugo Sapin"), "h")
local oldListing = lid()
A = client("Hugo Sapin", { last = A.last })
post(A)
eq(appTo(B, "Hugo Sapin").state, "closed", "a replacing listing closes the application to the old one")
eq(appTo(B, "Hugo Sapin").id, oldListing, "  the old one's")
eq(listingOf(B, "Hugo Sapin").id, lid(), "  the new listing shows")

-- The leader /reloads: an application to the ghost gets GR c.
guild()
local ghostId = lid()
A = client("Hugo Sapin", { last = A.last })
B.core.Apply(keyOf("Hugo Sapin"), "h")
eq(codes("Hugo Sapin"), "c", "an application to a listing the leader no longer has: GR c")
eq(appTo(B, "Hugo Sapin").state, "closed", "  the application closes")
eq(listingOf(B, "Hugo Sapin"), nil, "  the ghost listing is retired")
advance(10)
local okG, whyG = B.core.Apply(keyOf("Hugo Sapin"), "d")
check(not okG and whyG == "gone", "  and can't be applied to again")
inj(A, "Théo Mousse", "GA", { id = ghostId, op = 176500000000, role = "d", note = "" })
eq(codes("Hugo Sapin"), "c", "  GR c once per applicant per 60 s")
post(A)
check(listingOf(B, "Hugo Sapin") ~= nil, "  the leader's new listing shows")
check(B.core.Apply(keyOf("Hugo Sapin"), "h"), "  and can be applied to")
-- A GR c for an older id leaves a newer listing alone.
guild()
B.core.Apply(keyOf("Hugo Sapin"), "h")
local oldOp, oldL = appTo(B, "Hugo Sapin").op, lid()
inj(B, "Hugo Sapin", "GL", { id = oldL + 50, rev = oldL + 50, kind = "d", activity = 799, need = { t = 1, h = 1, d = 2 },
                             size = 1, minLevel = 15, age = 0, note = "" })
inj(B, "Hugo Sapin", "GR", { id = oldL, op = oldOp, code = "c" })
eq(listingOf(B, "Hugo Sapin").id, oldL + 50, "a GR c for an older id leaves the newer listing")
-- The replacement carries nothing of the listing applied to (Codex, #56):
-- the old application stays apart, under its own id.
do
    local m = B.core.Model()
    local repl, kept
    for _, l in ipairs(m.listings) do if l.key == keyOf("Hugo Sapin") then repl = l end end
    for _, a in ipairs(m.apps) do if a.key == keyOf("Hugo Sapin") then kept = a end end
    eq(repl and repl.id, oldL + 50, "the model: the replacement listing")
    eq(repl and repl.app, nil, "  without the replaced listing's application")
    eq(kept and kept.id, oldL, "  which stays apart, under its own id")
end

--------------------------------------------------------------------------------
-- Lifecycle
--------------------------------------------------------------------------------
-- Refresh, lifetime, Prolonger.
guild()
check(not A.core.Extend(), "Prolonger isn't offered before the last 10 min")
for _ = 1, 12 do advance(15); tick(A) end
eq(#sentOf("GL", "Hugo Sapin"), 2, "an unchanged listing is refreshed every 3 min")
advance(3000 - W.clock)
check(A.core.Extend(), "Prolonger in the last 10 min")
advance(3599)
tick(A)
check(not mine(A).ended, "  the hour starts again")
advance(1)
tick(A)
eq(mine(A).ended, "e", "the lifetime over: ended")
eq(sentOf("GX", "Hugo Sapin")[1].reason, "e", "  GX e")
check(A.core.Republish() ~= nil, "  Republier offered after an expiry")
eq(A.core.Republish().note, SPEC.note, "  with the old note")
post(A)
eq(A.core.Republish(), nil, "  posting clears the draft")
A.core.TakeDown()
eq(A.core.Republish(), nil, "a take-down offers nothing")

-- Filled by need and by size; capacity.
guild({ noPost = true })
post(A, { kind = "d", activity = 799, need = { t = 0, h = 1, d = 0 }, minLevel = 0, note = "" })
inj(A, "Théo Mousse", "GA", ga(10, "h"))
A.core.Invite(guidOf("Théo Mousse"))
party("Hugo Sapin", "Théo Mousse")
A.core.GroupChanged()
eq(mine(A).ended, "f", "the last role credited: filled")
eq(sentOf("GX", "Hugo Sapin")[1].reason, "f", "  GX f")
eq(A.core.Republish() ~= nil, true, "  Republier offered: the group is below its capacity")
guild({ noPost = true })
post(A, { kind = "d", activity = 1607, need = { t = 1, h = 1, d = 2 }, minLevel = 0, note = "" })
eq(mine(A).capacity, 5, "an activity without a maximum: a dungeon holds 5")
for _, n in ipairs({ "Théo Mousse", "Léa Frêne", "Éloïse Lapierre" }) do party("Hugo Sapin", n) end
member("Kira Orage")
party("Hugo Sapin", "Kira Orage")
A.core.GroupChanged()
eq(mine(A).ended, "f", "the group reaches its capacity: filled")
eq(A.core.Republish(), nil, "  no Republier for a full group")
eq(G.Capacity("r", 0), 40, "a raid without a maximum: 40")
eq(G.Capacity("a", nil), nil, "anything else: no capacity")
eq(G.Capacity("d", 10), 10, "a positive maximum wins")
guild({ noPost = true })
local okC, whyC = A.core.List({ kind = "d", activity = 799, need = { t = 1, h = 1, d = 3 }, minLevel = 0, note = "" })
check(not okC and whyC == "count", "size plus roles sought past the capacity: refused")
local okN, whyN = A.core.List({ kind = "a", activity = 0, need = { t = 0, h = 0, d = 2 }, minLevel = 0, note = "" })
check(not okN and whyN == "note", "no instance without a note: refused")
-- A full or oversized group: its own reason, before the roles' (the form
-- says it first; the core refuses it whatever the form sends).
guild({ noPost = true })
for _, n in ipairs({ "Théo Mousse", "Léa Frêne", "Éloïse Lapierre" }) do party("Hugo Sapin", n) end
member("Kira Orage")
party("Hugo Sapin", "Kira Orage")
local okF, whyF = A.core.List({ kind = "d", activity = 799, need = { t = 0, h = 0, d = 0 }, minLevel = 0, note = "" })
check(not okF and whyF == "full", "a full group: refused as full, not for its roles")
member("Noé Saule")
party("Hugo Sapin", "Noé Saule")
local okO, whyO = A.core.List({ kind = "d", activity = 799, need = { t = 1, h = 0, d = 0 }, minLevel = 0, note = "" })
check(not okO and whyO == "over", "more members than the activity holds: refused as such")
check(A.core.List({ kind = "a", activity = 0, need = { t = 0, h = 0, d = 2 }, minLevel = 0, note = "six de plus" }),
      "  an activity without a capacity: never full")

-- Posting only solo or as the group's leader; losing the lead takes it down.
guild({ noPost = true })
party("Hugo Sapin", "Théo Mousse")
local okL2, whyL2 = B.core.List(SPEC)
check(not okL2 and whyL2 == "leader", "in a group and not its leader: no posting")
check(post(A, { kind = "d", activity = 799, need = { t = 1, h = 1, d = 1 }, minLevel = 0, note = "" }), "  its leader posts")
groupOf("Hugo Sapin").leader = "Théo Mousse"
A.core.GroupChanged()
eq(mine(A).ended, "l", "the lead lost: taken down")
eq(sentOf("GX", "Hugo Sapin")[1].reason, "l", "  GX l")
eq(A.core.Republish(), nil, "  no Republier")

-- Logoff: hidden by a roster read newer than the last message, never by an
-- older one, a secret flag or a missing row; shown again by a message.
guild()
advance(5)
lookup("Hugo Sapin").offline = true
B.core.RosterChanged(W.clock - 6)
check(not listingOf(B, "Hugo Sapin").hidden, "a roster read older than the listing's last message: shown")
B.core.RosterChanged(W.clock)
check(listingOf(B, "Hugo Sapin").hidden, "a newer read with the owner plainly offline: hidden")
local okH, whyH = B.core.Apply(keyOf("Hugo Sapin"), "h")
check(not okH and whyH == "offline", "  and can't be applied to")
lookup("Hugo Sapin").offline = false
tick(A)
advance(180)
tick(A)
check(not listingOf(B, "Hugo Sapin").hidden, "a newer message shows it again")
lookup("Hugo Sapin").offline = false                     -- a secret flag reads neither online nor offline
advance(1)
B.core.RosterChanged(W.clock)
check(not listingOf(B, "Hugo Sapin").hidden, "a secret flag hides nothing")
W.byGuid[guidOf("Hugo Sapin")] = nil
B.core.RosterChanged(W.clock)
check(not listingOf(B, "Hugo Sapin").hidden, "a missing row hides nothing")
-- A read that changed nothing (Roster's "same", #89) still hides: the owner
-- read offline, a message heard (logged in, said it, logged off before the
-- roster saw it), then the same offline read again. The board redraws only
-- for what it hid (Codex on #89's plan).
W.byGuid[guidOf("Hugo Sapin")] = lookup("Hugo Sapin")
lookup("Hugo Sapin").offline = true
advance(1)
B.core.RosterChanged(W.clock)
check(listingOf(B, "Hugo Sapin").hidden, "(the owner read offline: hidden)")
advance(180)
tick(A)
check(not listingOf(B, "Hugo Sapin").hidden, "(a message heard: shown)")
advance(1)
local redraws = B.changes or 0
B.core.RosterChanged(W.clock, true)
check(listingOf(B, "Hugo Sapin").hidden, "the same offline read again, after the message: hidden")
eq((B.changes or 0) - redraws, 1, "  redrawn")
advance(1)
B.core.RosterChanged(W.clock, true)
eq((B.changes or 0) - redraws, 1, "  a read that changed nothing and hid nothing: not redrawn")
B.core.RosterChanged(W.clock, false)
eq((B.changes or 0) - redraws, 2, "  one that changed rows: redrawn")
lookup("Hugo Sapin").offline = false

--------------------------------------------------------------------------------
-- Availabilities
--------------------------------------------------------------------------------
guild({ noPost = true })
check(B.core.RaiseFlag({ kind = "d", activity = 808, roles = "hd", note = "Zul\226\128\153Farrak ou Mortemines" }),
    "an availability is raised")
local f = flagOf(A, "Théo Mousse")
eq(f and f.roles, "hd", "  it reaches the guild with its roles")
eq(f and f.activity, 808, "  and its instance")
inj(A, "Léa Frêne", "LF", { id = 9, rev = 9, kind = "d", activity = 839, roles = "h", age = 0, note = "" })
eq(flagOf(A, "Léa Frêne").activity, 0, "an instance of another kind reads 0")
local flagId = flagOf(A, "Théo Mousse").id
B.core.RaiseFlag({ kind = "d", activity = 799, roles = "h", note = "" })
advance(10)
eq(flagOf(A, "Théo Mousse").activity, 799, "changing it: the new instance, 10 s on")
eq(flagOf(A, "Théo Mousse").id, flagId, "  the same id")
check(flagOf(A, "Théo Mousse").rev > flagId, "  a new rev")
local okF, whyF = A.core.RaiseFlag({ kind = "a", activity = 0, roles = "d", note = "" })
check(okF, "a leader without a listing may raise one")
post(A)
eq(#sentOf("LX", "Hugo Sapin"), 1, "posting lowers one's availability")
local okF2, whyF2 = A.core.RaiseFlag({ kind = "a", activity = 0, roles = "d", note = "" })
check(not okF2 and whyF2 == "listing", "  and a player with a listing can't raise one")
B.core.LowerFlag()
eq(flagOf(A, "Théo Mousse"), nil, "lowered: gone")
guild({ noPost = true })
B.core.RaiseFlag({ kind = "a", activity = 0, roles = "t", note = "" })
advance(3600)
tick(B)
eq(#sentOf("LX", "Théo Mousse"), 1, "an availability lowers itself after an hour")

-- The availability's Inviter: only the one the row showed, current and visible.
guild()
local invitesBefore = #W.invites
local okI, whyI = A.core.InviteFlag(guidOf("Théo Mousse"), 1234)
check(not okI and whyI == "gone", "Inviter on an availability never heard: refused")
B.core.RaiseFlag({ kind = "a", activity = 0, roles = "thd", note = "" })
local fid = flagOf(A, "Théo Mousse").id
B.core.LowerFlag()
okI, whyI = A.core.InviteFlag(guidOf("Théo Mousse"), fid)
check(not okI and whyI == "gone", "  lowered (LX): refused")
guild()
B.core.RaiseFlag({ kind = "a", activity = 0, roles = "thd", note = "" })
fid = flagOf(A, "Théo Mousse").id
advance(420)
okI, whyI = A.core.InviteFlag(guidOf("Théo Mousse"), fid)
check(not okI and whyI == "gone", "  expired: refused")
guild()
B.core.RaiseFlag({ kind = "a", activity = 0, roles = "thd", note = "" })
fid = flagOf(A, "Théo Mousse").id
advance(5)
lookup("Théo Mousse").offline = true
A.core.RosterChanged(W.clock)
okI, whyI = A.core.InviteFlag(guidOf("Théo Mousse"), fid)
check(not okI and whyI == "gone", "  hidden as offline: refused")
lookup("Théo Mousse").offline = false
guild()
B.core.RaiseFlag({ kind = "a", activity = 0, roles = "thd", note = "" })
fid = flagOf(A, "Théo Mousse").id
inj(A, "Théo Mousse", "LF", { id = fid + 10, rev = fid + 10, kind = "a", activity = 0, roles = "t", age = 0, note = "" })
okI, whyI = A.core.InviteFlag(guidOf("Théo Mousse"), fid)
check(not okI and whyI == "gone", "  a row showing a replaced availability: refused")
eq(#W.invites, 0, "  none of these invited anyone")
check(A.core.InviteFlag(guidOf("Théo Mousse"), fid + 10), "  the current one: invited")
eq(#W.invites, 1, "  one invite")

--------------------------------------------------------------------------------
-- The count (PR D): Unseen and Seen
--------------------------------------------------------------------------------
local function unseen(c, wanted) return c.core.Unseen(wanted) end
local function whats(u)
    local t = {}
    for _, x in ipairs(u.targets) do t[#t + 1] = x.what end
    return table.concat(t, ",")
end

-- A listing one can join is new until seen; one's own never.
guild()
local uB = unseen(B)
eq(uB.n .. " " .. whats(uB), "1 listing", "a guildmate's listing one can join: counted")
local tokA = G.ListingToken(listingOf(B, "Hugo Sapin"))
eq(uB.targets[1].token, tokA, "  its token, the panel's row key")
eq(tokA, "L:" .. keyOf("Hugo Sapin") .. ":" .. lid(), "  by entry key and id")
eq(uB.targets[1].key, keyOf("Hugo Sapin"), "  the target names the entry")
eq(unseen(A).n, 0, "one's own listing: never counted")
eq(unseen(B, function() return false end).n, 0, "wanted refuses it: not counted")
check(B.core.Seen({ tokA }), "Seen marks it")
check(not B.core.Seen({ tokA }), "  a second time, nothing new")
eq(unseen(B).n, 0, "  then it no longer counts")
A.core.Edit({ need = { t = 1, h = 0, d = 2 } })
eq(unseen(B).n, 0, "an edit (a new rev) is still the listing seen")
A.core.TakeDown()
advance(2)
post(A)
eq(unseen(B).n, 1, "posted again (a new id): new again")

-- By default, only what the player can join (Eligible): not from a group.
guild()
party("Léa Frêne", "Théo Mousse")
eq(unseen(B).n, 0, "in a group: no listing counted")

-- Applicants: pending ones, by GUID and op.
guild()
inj(A, "Théo Mousse", "GA", ga(10, "h"))
local uA = unseen(A)
eq(uA.n .. " " .. whats(uA), "1 applicant", "a new applicant: counted")
eq(uA.targets[1].token, "A:" .. guidOf("Théo Mousse") .. ":10", "  by GUID and op")
eq(uA.applicants, 1, "  in the applicants' count")
A.core.Seen({ uA.targets[1].token })
eq(unseen(A).n, 0, "  seen: no longer")
inj(A, "Théo Mousse", "GW", gw(10))
inj(A, "Théo Mousse", "GA", ga(12, "d"))
eq(unseen(A).n, 1, "  a new application (a new op): new again, though not alerted")
A.core.Invite(guidOf("Théo Mousse"))
eq(unseen(A).n, 0, "  invited: no longer counted")
inj(A, "Léa Frêne", "GA", ga(10, "h"))
eq(unseen(A).n, 1, "another applicant")
party("Hugo Sapin", "Léa Frêne")
eq(unseen(A).n, 0, "  in the group already, before the group's debounce: not counted")
A.core.GroupChanged()
eq(unseen(A).n, 0, "  who joined: no longer")

-- Answers: an invite, then an end; the listing applied to isn't counted.
guild()
check(B.core.Apply(keyOf("Hugo Sapin"), "h", ""), "B applies")
eq(unseen(B).n, 0, "the listing applied to: not counted, no answer yet")
A.core.Invite(guidOf("Théo Mousse"))
local uI = unseen(B)
eq(uI.n .. " " .. whats(uI), "1 answer", "an invite: counted")
eq(uI.targets[1].token, "R:" .. keyOf("Hugo Sapin") .. ":" .. appTo(B, "Hugo Sapin").op .. ":i", "  by listing, op and what it said")
B.core.Seen({ uI.targets[1].token })
eq(unseen(B).n, 0, "  seen")
advance(121)
tick(B)
eq(unseen(B).n, 0, "  back to sent after 120 s: nothing to count")
A.core.Decline(guidOf("Théo Mousse"))
eq(whats(unseen(B)), "answer", "a decline: a new answer")
B.core.Dismiss(keyOf("Hugo Sapin"))
eq(unseen(B).n, 0, "  dismissed: gone, and the listing applied to isn't new again")

-- The order a click opens: answers before listings, listings newest first.
guild()
member("Zoé Bouleau", 30)
local Z = client("Zoé Bouleau")
check(B.core.Apply(keyOf("Hugo Sapin"), "h", ""), "B applies to A")
A.core.Invite(guidOf("Théo Mousse"))
advance(10)
check(post(Z, { kind = "d", activity = 808, need = { t = 0, h = 1, d = 1 }, minLevel = 0, note = "" }), "Z posts")
advance(10)
check(post(C, { kind = "d", activity = 808, need = { t = 1, h = 0, d = 1 }, minLevel = 0, note = "" }), "then C")
local uO = unseen(B)
eq(whats(uO), "answer,listing,listing", "an answer first, then the listings")
eq(uO.targets[2].key .. " " .. uO.targets[3].key, keyOf("Léa Frêne") .. " " .. keyOf("Zoé Bouleau"), "  the newest listing first")
eq(uO.answers .. "/" .. uO.listings, "1/2", "  counted by kind")
-- A leader counts no listing (Eligible: leading); with a wanted that takes
-- every one, the applicants still come first.
inj(C, "Théo Mousse", "GA", { id = mine(C).id, op = 30, role = "d", note = "" })
eq(whats(unseen(C)), "applicant", "a leader: the applicant, no listing")
eq(whats(unseen(C, function() return true end)), "applicant,listing,listing", "  applicants before listings")

-- A guild change forgets what was seen.
guild()
B.core.Seen({ G.ListingToken(listingOf(B, "Hugo Sapin")) })
local id0 = lid()
B.core.Reset()
inj(B, "Hugo Sapin", "GL", { id = id0, rev = id0, kind = "d", activity = 799, need = { t = 1, h = 1, d = 2 }, size = 1,
                             minLevel = 15, age = 0, note = "" })
eq(unseen(B).n, 1, "after a reset, the same listing counts again")

--------------------------------------------------------------------------------
-- Eligibility
--------------------------------------------------------------------------------
local L0 = { guid = "x", need = { t = 0, h = 1, d = 0 }, size = 3, capacity = 5, minLevel = 20 }
local function elig(over, me)
    local l2 = {}
    for k2, v in pairs(L0) do l2[k2] = v end
    for k2, v in pairs(over or {}) do l2[k2] = v end
    local m2 = { guid = "me", level = 30 }
    for k2, v in pairs(me or {}) do m2[k2] = v end
    local okE, r = G.Eligible(l2, m2)
    return okE and table.concat(r, "") or r
end
eq(elig(), "h", "eligible: the roles one may apply as")
eq(elig({ guid = "me" }), "own", "one's own listing")
eq(elig(nil, { leading = true }), "leading", "a leader with a live listing never applies")
eq(elig(nil, { inGroup = true }), "group", "in a group")
eq(elig({ hidden = true }), "offline", "the owner hidden as offline")
eq(elig({ size = 5 }), "full", "full")
eq(elig(nil, { level = 19 }), "level", "under the minimum level")
eq(elig(nil, { roles = { t = true, d = true } }), "role", "no needed role the class can take")
eq(elig({ need = { t = 1, h = 1, d = 0 } }, { roles = nil }), "th", "unknown roles: every role")

--------------------------------------------------------------------------------
-- The kill switch: the live state ends through the normal paths, then only
-- the removals drain, then the core resets.
--------------------------------------------------------------------------------
guild()
W.sent = {}
A.core.Disable()
eq(#sentOf("GX", "Hugo Sapin"), 1, "off with a live listing: GX")
eq(sentOf("GX", "Hugo Sapin")[1].reason, "x", "  x")
check(not A.core.Draining(), "  sent: nothing left to drain")
inj(A, "Théo Mousse", "GQ", {})
inj(A, "Théo Mousse", "GA", { id = 1, op = 2, role = "h", note = "" })
for _ = 1, 40 do advance(15); tick(A) end
eq(#W.sent, 1, "  then nothing: no answer, no refresh")
check(not A.core.Query("page"), "  no query")

guild()
post(C, { kind = "d", activity = 808, need = { t = 1, h = 1, d = 1 }, minLevel = 0, note = "" })
B.core.RaiseFlag({ kind = "a", activity = 0, roles = "thd", note = "" })
B.core.Apply(keyOf("Hugo Sapin"), "h")
B.core.Apply(keyOf("Léa Frêne"), "d")
W.sent = {}
B.core.Disable()
eq(#sentOf("LX", "Théo Mousse"), 1, "off with an availability and two applications: LX")
eq(#sentOf("GW", "Théo Mousse"), 2, "  and two GW")
for _ = 1, 40 do advance(15); tick(B) end
eq(#W.sent, 3, "  then nothing")

guild({ noPost = true })
B.core.RaiseFlag({ kind = "a", activity = 0, roles = "t", note = "" })
W.lockdown["Théo Mousse"] = true
post(B, { kind = "a", activity = 0, need = { t = 0, h = 0, d = 2 }, minLevel = 0, note = "quêtes" })
W.sent = {}
B.core.Disable()
check(B.core.Draining(), "an LX and a GX blocked by a lockdown at switch-off: draining")
tick(B)
eq(#W.sent, 0, "  nothing leaves under the lockdown")
W.lockdown["Théo Mousse"] = nil
tick(B)
eq(#sentOf("LX", "Théo Mousse") + #sentOf("GX", "Théo Mousse"), 2, "  both leave at the first clear tick")
tick(B)
check(not B.core.Draining(), "  then the old core resets")
eq(B.core.Model().mine, nil, "  holding nothing")

guild()
W.holdSend["Hugo Sapin"] = true
inj(A, "Théo Mousse", "GA", ga(10, "h"))
A.core.Invite(guidOf("Théo Mousse"))
A.core.Disable()
W.sent = {}
release()
eq(#sentOf("GR", "Hugo Sapin"), 0, "a queued GR doesn't leave after off")
eq(#sentOf("GX", "Hugo Sapin"), 1, "  the removal does")
W.holdSend["Hugo Sapin"] = nil

-- A GQ in flight at switch-off counts as possibly sent: a quick off-on sends
-- no second GQ before its timeout plus 60 s.
guild()
W.holdSend["Théo Mousse"] = true
B.core.Query("page")
advance(1)
local carry = B.core.Disable()
W.holdSend["Théo Mousse"] = nil
B = client("Théo Mousse", { last = B.last, carry = carry })
advance(1)
B.core.Query("page")
release()
eq(#sentOf("GQ"), 0, "off and on again: the first GQ is stale, no second one yet")
advance(66)
tick(B)
eq(#sentOf("GQ"), 0, "  not before its timeout plus 60 s")
advance(2)
tick(B)
eq(#sentOf("GQ"), 1, "  then one")

-- A removal given up after its 7 min ends the drain.
guild()
W.lockdown["Hugo Sapin"] = true
A.core.Disable()
check(A.core.Draining(), "off under a lockdown: draining")
advance(420)
tick(A)
check(not A.core.Draining(), "  the GX given up after 7 min: the old core resets")
W.lockdown["Hugo Sapin"] = nil

-- Off, the core hears nothing.
guild()
A.core.Disable()
inj(A, "Léa Frêne", "GL", { id = 900, rev = 900, kind = "d", activity = 808, need = { t = 0, h = 1, d = 1 }, size = 3,
                            minLevel = 0, age = 0, note = "" })
inj(A, "Léa Frêne", "LF", { id = 901, rev = 901, kind = "a", activity = 0, roles = "h", age = 0, note = "" })
eq(#A.core.Model().listings + #A.core.Model().flags, 0, "off: a listing or availability heard is not kept")

-- A guild change while draining drops the pending removals.
guild()
W.lockdown["Hugo Sapin"] = true
A.core.Disable()
A.core.Reset()
W.lockdown["Hugo Sapin"] = nil
tick(A)
eq(#sentOf("GX"), 0, "a guild change while draining: the removal is dropped")

--------------------------------------------------------------------------------
-- A listing observed (#75): d.alert("listing") for an id never accepted from
-- its sender, by any channel, with its age and channel; the live side
-- decides whether to tell (GroupesNotify.lua).
--------------------------------------------------------------------------------
do
    local function obs(c) return c.listed[#c.listed] end
    local function gl(id, age, rev) return { id = id, rev = rev or id, kind = "d", activity = 808,
        need = { t = 0, h = 1, d = 1 }, size = 2, minLevel = 0, age = age or 0, note = "" } end

    guild()
    eq(#B.listed, 1, "a new listing on GUILD: one observation")
    local o = obs(B)
    eq(o.key, keyOf("Hugo Sapin"), "  its entry key")
    eq(o.guid, guidOf("Hugo Sapin"), "  its sender")
    eq(o.id, lid(), "  its id")
    eq(o.age, 0, "  its age")
    eq(o.channel, "GUILD", "  its channel")
    eq(#C.listed, 1, "  every guildmate observes it")
    eq(#A.listed, 0, "  never the poster")
    advance(180)
    tick(A)
    eq(#sentOf("GL", "Hugo Sapin"), 2, "a refresh went out")
    eq(#B.listed, 1, "  a refresh: no observation")
    A.core.Edit({ note = "on part" })
    advance(10)
    eq(#B.listed, 1, "  an update (a higher rev): none")
    inj(B, "Hugo Sapin", "GL", gl(lid() - 1), "WHISPER")
    eq(#B.listed, 1, "  an older id: none")
    check(#B.alerts == 0, "  never an applicant alert")
    inj(B, "Léa Frêne", "LF", { id = 990, rev = 990, kind = "a", activity = 0, roles = "h", age = 0, note = "" })
    check(flagOf(B, "Léa Frêne") ~= nil and #B.listed == 1, "  an availability: never observed as a listing")

    -- By WHISPER (the catch-up answer): observed, its channel WHISPER; the
    -- same id and rev on GUILD afterwards: nothing more.
    guild({ noPost = true })
    inj(B, "Léa Frêne", "GL", gl(900, 4), "WHISPER")
    eq(#B.listed, 1, "a catch-up answer: one observation")
    eq(obs(B).channel .. " " .. obs(B).age, "WHISPER 4", "  by WHISPER, with its age")
    inj(B, "Léa Frêne", "GL", gl(900, 5), "GUILD")
    eq(#B.listed, 1, "  then its refresh on GUILD: none")

    -- A cold core (a /reload) hearing a refresh first: observed with the
    -- refresh's age, so the live side stays silent; an edit built at 75 s
    -- carries age 1 (the documented repeat).
    guild({ noPost = true })
    inj(B, "Léa Frêne", "GL", gl(910, 3), "GUILD")
    eq(obs(B).age, 3, "a refresh heard first: its age, 3")
    inj(B, "Éloïse Lapierre", "GL", gl(920, 1, 925), "GUILD")
    eq(obs(B).age, 1, "  an edit built at 75 s: age 1")

    -- The watermark outlives the record: an entry dropped (10 min after its
    -- expiry), then an equal copy: no observation, though the core takes it.
    guild({ noPost = true })
    inj(B, "Léa Frêne", "GL", gl(930))
    eq(#B.listed, 1, "a listing observed")
    advance(420 + 600 + 15)
    tick(B)
    inj(B, "Léa Frêne", "GL", gl(930, 18), "GUILD")
    check(listingOf(B, "Léa Frêne") ~= nil, "  its record dropped: the same id is taken again")
    eq(#B.listed, 1, "  but not observed again")
    inj(B, "Léa Frêne", "GL", gl(931))
    eq(#B.listed, 2, "  a newer id: observed")
    -- Evicted at the cap, then heard again: none.
    guild({ noPost = true })
    for i = 1, 51 do
        member(string.format("Recrue %02d", i))
        advance(1)
        inj(B, string.format("Recrue %02d", i), "GL", gl(1000 + i))
    end
    eq(#B.listed, 51, "51 listings observed")
    check(listingOf(B, "Recrue 01") == nil, "  the oldest evicted at the cap")
    inj(B, "Recrue 51", "GX", { id = 1051, reason = "x" })
    inj(B, "Recrue 01", "GL", gl(1001, 2))
    check(listingOf(B, "Recrue 01") ~= nil, "  heard again: back")
    eq(#B.listed, 51, "  not observed again")

    -- A GX raises it: its GL arriving after the record is gone, none.
    guild({ noPost = true })
    inj(B, "Léa Frêne", "GX", { id = 940, reason = "x" })
    advance(600 + 15)
    tick(B)
    inj(B, "Léa Frêne", "GL", gl(940))
    check(listingOf(B, "Léa Frêne") ~= nil, "a removal heard first, its record dropped: the GL is taken")
    eq(#B.listed, 0, "  but never observed: the removal raised the watermark")

    -- A sender the roster can't resolve: none; once it can, the next id: one.
    guild({ noPost = true })
    inj(B, "Nora Bélanger", "GL", gl(950))
    eq(#B.listed, 0, "an unresolved sender: none")
    member("Nora Bélanger")
    inj(B, "Nora Bélanger", "GL", gl(951))
    eq(#B.listed, 1, "  resolved, its next id: one")

    -- A reset (a guild change) clears it.
    guild()
    B.core.Reset()
    inj(B, "Hugo Sapin", "GL", gl(lid(), 0), "GUILD")
    eq(#B.listed, 2, "after a reset, the same id: observed again")

    -- The board's messages are the same with or without the hook.
    local function trace(noAlert)
        world()
        member("Hugo Sapin", 60)
        member("Théo Mousse", 40)
        A = client("Hugo Sapin", { roles = { t = true, d = true } })
        B = client("Théo Mousse", { roles = { t = true, h = true, d = true }, noAlert = noAlert })
        post(A)
        advance(2)
        B.core.Apply(keyOf("Hugo Sapin"), "h", "dispo")
        advance(200)
        tick(A, B)
        local out = {}
        for _, x in ipairs(W.sent) do out[#out + 1] = x.from .. ">" .. x.channel .. ">" .. x.text end
        return table.concat(out, " ~ ")
    end
    local with, without = trace(false), trace(true)
    check(with ~= "" and with == without, "the same messages with the alert hook or without it")
end

done("test_groupes")
