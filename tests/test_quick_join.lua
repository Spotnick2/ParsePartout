-- Quick Join's core (QuickJoin.lua, #171, docs/QUICK-JOIN.md sections 4 and 5):
-- the rows from the client's reads, what a secret or a missing value does, whom
-- a request goes through, the checks at a click. Every name is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")
ParsePartout = {}
dofile("QuickJoin.lua")
local QJ = ParsePartout.QuickJoin

local SECRET = {}
local world, people
local function group(id, o)
    o = o or {}
    local g = { info = { canJoin = o.canJoin ~= false, leaderGUID = o.leader or "p1" }, members = {},
                queues = { { queueData = { queueType = o.kind or "lfglist", lfgListID = id } } },
                result = { activityIDs = o.acts or { 1 }, numMembers = o.size or 1, age = o.age or 60, isDelisted = false,
                           hasSelf = false, comment = o.comment or "" } }
    for i, m in ipairs(o.members or { "p1" }) do g.members[i] = { guid = m } end
    return g
end
local order
local function deps()
    local byId = {}
    for _, g in pairs(world) do
        local q = g.queues ~= SECRET and g.queues[1]
        if q and q ~= SECRET and q.queueData ~= SECRET then byId[q.queueData.lfgListID] = g end
    end
    return { secret = function(v) return v == SECRET end, now = 1000, me = "me", person = function(g) return people[g] end,
             groups = function() return order end,
             info = function(g) return world[g].info end, members = function(g) return world[g].members end,
             queues = function(g) return world[g].queues end,
             has = function(id) local h = byId[id].has; if h == nil then return true end; return h end,
             result = function(id) return byId[id].result end,
             activity = function(a) return ({ "Scholomance", "Stratholme" })[a] end,
             max = function(a) return ({ 5, 10 })[a] end,
             leader = function(id) return byId[id].leaderInfo end,
             member = function(id, i) return byId[id].roster and byId[id].roster[i] end,
             counts = function(id) return byId[id].counts end }
end
local function build(t, o)
    world, order = t, o or {}
    if not o then for k in pairs(t) do order[#order + 1] = k end table.sort(order) end
    return QJ.Build(deps())
end
local function keys(m) local out = {} for _, r in ipairs(m.rows) do out[#out + 1] = r.guid end return table.concat(out, " ") end
people = { p1 = { name = "Bo Lune", tie = "guild" }, p2 = { name = "Abel Corbeau", tie = "friend" },
           p3 = { name = "Cléo", tie = "friend", full = false } }

-- The rows.
local m = build({ a = group(1, { age = 300, acts = { 1, 2 }, size = 3, members = { "p1", "x", "p2" } }), b = group(2, { age = 10 }) })
eq(keys(m), "b a", "the newest listing first")
eq(m.why, nil, "  available")
local a = m.rows[2]
eq(#a.known .. a.known[1].name, "2Abel Corbeau", "a row: the people we know, by name, not the stranger")
eq(table.concat(a.names, "/"), "Scholomance/Stratholme", "  its activities named")
eq(a.size, 3, "  its size from the listing")
eq(a.at, 700, "  when it was listed")
check(a.canJoin and a.listed, "  joinable, its listing read")

-- What isn't shown.
eq(keys(build({ a = group(1, { members = { "x" } }) })), "", "a group where we know nobody: no row")
eq(keys(build({ a = group(1, { members = { "p1", "me" } }) })), "", "the player's own group: no row")
eq(keys(build({ a = group(1, { kind = "pvp" }) })), "", "another queue: no row")
local w = { a = group(1), b = group(2) }
w.a.result.isDelisted, w.b.result.hasSelf = true, true
eq(keys(build(w)), "", "delisted, or ours by the listing's word: no row")
m = build({ a = group(1, { members = { "x" } }) })
eq(m.why, nil, "  nobody we know isn't « unavailable »")

-- No listing yet: a row, without a request.
w = { a = group(1) }
w.a.has = false
m = build(w)
check(m.rows[1] and not m.rows[1].listed and #m.rows[1].names == 0, "no listing yet: the row stays, unnamed")
eq(QJ.Blocked(m.rows[1], {}, 1000), "details", "  not askable")
m = build({ a = group(1, { age = 5 }), b = w.a })
eq(keys(m), "a b", "  and sorted last")

-- Secrets: the group goes, never guessed; everything secret is « unavailable ».
for _, case in ipairs({
    { "its leader", function(g) g.info.leaderGUID = SECRET end }, { "its queues", function(g) g.queues = SECRET end },
    { "a queue", function(g) g.queues[1] = SECRET end },
    { "its listing's id", function(g) g.queues[1].queueData.lfgListID = SECRET end },
    { "its members", function(g) g.members = SECRET end }, { "a member", function(g) g.members[1].guid = SECRET end },
    { "whether it has a listing", function(g) g.has = SECRET end }, { "the listing", function(g) g.result = SECRET end },
    { "the listing's age", function(g) g.result.age = SECRET end },
    { "the listing's size", function(g) g.result.numMembers = SECRET end },
}) do
    local bad = group(1)
    case[2](bad)
    m = build({ a = bad, b = group(2) }, { "a", "b" })
    eq(keys(m) .. "/" .. m.secret .. "/" .. tostring(m.why), "b/1/nil", "secret, " .. case[1] .. ": that group only")
end
w = group(1)
w.members = SECRET
eq(build({ a = w }).why, "secret", "nothing left but secrets: unavailable")
world, order = {}, SECRET
eq(QJ.Build(deps()).why, "secret", "the whole list secret: unavailable")
local d = deps()
d.groups = nil
eq(QJ.Build(d).why, "none", "no such function: unavailable")
d.groups = function() error("refused") end
eq(QJ.Build(d).why, "none", "  one that raises: the same")

-- Whom a request goes through.
local function through(o) return QJ.Through(build({ a = group(1, o) }).rows[1]) end
eq(through({ leader = "p1", members = { "p2", "p1" } }).guid, "p1", "the leader when we know them")
eq(through({ leader = "x", members = { "p1", "x", "p2" } }).guid, "p2", "  else the first by name")
eq(through({ leader = "p3", members = { "p3", "p1" } }).guid, "p1", "  never someone without their whole name")
eq(through({ leader = "p3", members = { "p3" } }), nil, "  nobody then")
eq(QJ.Blocked(build({ a = group(1, { leader = "p3", members = { "p3" } }) }).rows[1], {}, 0), "name", "  and the row says why")

-- The click.
local pick = { guid = "a", id = 1, person = "p1" }
local function asked(o, sent, state, now)
    local p, why = QJ.Check(build({ a = group(o and o.id or 1, o) }), pick, sent or {}, now or 1000, state or {})
    return p and p.name or why
end
eq(asked(), "Bo Lune", "a click on what is still there: through the person shown")
eq(asked(nil, nil, { combat = true }), "combat", "  in combat: no")
eq(asked(nil, nil, { grouped = true }), "grouped", "  in a group: no")
eq(asked({ canJoin = false }), "closed", "  closed since: no")
eq(asked({ id = 9 }), "changed", "  relisted since: no")
eq(asked({ members = { "p2" } }), "changed", "  the person gone: no, never another in their place")
eq(asked({ members = { "p2", "p1" }, leader = "p2" }), "Bo Lune", "  another leader now: the same person still")
eq(asked(nil, { a = 941 }), "held", "asked 59 s ago: no")
eq(asked(nil, { a = 940 }), "Bo Lune", "  60 s ago: again")
eq(asked({ id = 1 }, { b = 999 }), "Bo Lune", "  another group's request: nothing to do with it")
eq(select(2, QJ.Check(build({}), pick, {}, 1000, {})), "gone", "the group gone: no")
eq(select(2, QJ.Check({ rows = {}, secret = 1, why = "secret" }, pick, {}, 1000, {})), "unavailable", "unreadable now: no")

-- The tooltip's reads.
w = { a = group(1, { size = 2, comment = "Cherche tank" }) }
w.a.leaderInfo = { name = "Zoé Brume", classFilename = "MAGE", level = 58, assignedRole = "DAMAGER" }
w.a.roster = { w.a.leaderInfo, { name = SECRET, classFilename = "MAGE", assignedRole = "TANK" } }
m = build(w)
local det = QJ.Details(deps(), m.rows[1])
eq(det.leader.name .. det.leader.level, "Zoé Brume58", "details: the leader")
eq(det.comment, "Cherche tank", "  the comment as given")
eq(#det.members, 1, "  a member with a secret name left out")
w.a.result.comment = ""
w.a.leaderInfo.areaName = "Winterspring"
people.p1.zone = "Ashenvale"
det = QJ.Details(deps(), m.rows[1])
eq(tostring(det.zones["Zoé Brume"]) .. "/" .. tostring(det.zones["Bo Lune"]), "Winterspring/Ashenvale", "  where the leader and whom we know are")
w.a.leaderInfo.areaName = SECRET
det = QJ.Details(deps(), m.rows[1])
check(det.leader and det.zones["Zoé Brume"] == nil, "  a hidden place: no place, the leader still there")
people.p1.zone = nil
eq(QJ.Details(deps(), m.rows[1]).comment, nil, "  no comment: no line")
w = { a = group(1, { size = 11 }) }
w.a.counts = { TANK = 2, HEALER = 3, DAMAGER = 6 }
m = build(w)
det = QJ.Details(deps(), m.rows[1])
eq(#det.members .. "/" .. det.counts.t .. det.counts.h .. det.counts.d, "0/236", "more than ten: the role counts")

-- What is new, for the toast (section 6). `t` is the clock, `since` when we began to listen.
local function step(w, t, now, since, away)
    local mm = build(t)
    QJ.Step(w, mm, now, since or 0, away)
    return mm
end
local function told(w, mm, now)
    local out = {}
    for _, r in ipairs(QJ.Ready(w, mm, now)) do out[#out + 1] = r.guid end
    return table.concat(out, " ")
end
local function listening() local w2 = QJ.NewWatch(true) step(w2, {}, 1000) return w2 end
local W = QJ.NewWatch(true)
m = step(W, { a = group(1, { age = 1 }) }, 1000)
eq(told(W, m, 2000), "", "there when the toast is turned on: no news")
m = step(W, { a = group(1, { age = 1 }), b = group(2, { age = 3 }) }, 1010)
eq(told(W, m, 1014), "", "a new group: not at once")
eq(QJ.NextDue(W), 1015, "  due 5 s later")
eq(told(W, m, 1015), "b", "  then told")
m = step(W, { b = group(2, { age = 0 }) }, 1020)
eq(told(W, m, 1100), "", "  once, even relisted")
-- What is too old, or older than our listening.
W = listening()
m = step(W, { a = group(1, { age = 121 }) }, 2000, 1950)
eq(told(W, m, 3000), "", "a listing over 2 minutes old: silent")
W = listening()
m = step(W, { a = group(1, { age = 60 }) }, 1030, 1000)
eq(told(W, m, 3000), "", "a listing older than the login or the loading screen: silent")
-- Details that come late.
W = listening()
local bare = group(1)
bare.has = false
step(W, { a = bare }, 1000)
eq(QJ.NextDue(W), nil, "no details yet: waiting")
m = step(W, { a = group(1, { age = 20 }) }, 1020)
eq(told(W, m, 1025), "a", "  told once they come")
W = listening()
step(W, { a = bare }, 1000)
step(W, { a = bare }, 1120)
m = step(W, { a = group(1, { age = 5 }) }, 1121)
eq(told(W, m, 1200), "", "  2 minutes without them: dropped")
W = listening()
step(W, { a = bare }, 1000)
m = step(W, { a = group(1, { age = 5 }) }, 1120)
eq(told(W, m, 1200), "", "  also when they come on the first read past it")
-- Details lost after it was due: no deadline left behind, then judged again.
W = listening()
step(W, { a = group(1, { age = 1 }) }, 1010)
local lost = group(1)
lost.info = nil
m = step(W, { a = lost }, 1016)
eq(told(W, m, 1016) .. tostring(QJ.NextDue(W)), "nil", "its row gone, the group still there: nothing due")
m = step(W, { a = group(1, { age = 9 }) }, 1018)
eq(told(W, m, 1023), "a", "  told once it is back")
W = listening()
m = step(W, { a = group(1, { age = 1 }) }, 1010)
m = step(W, { a = group(1, { age = 130 }) }, 1139)
eq(told(W, m, 1139), "", "held over 2 minutes: no news any more")
-- A login: no snapshot, the age judges.
W = QJ.NewWatch()
m = step(W, { a = group(1, { age = 300 }), b = group(2, { age = 3 }) }, 1010, 1000)
eq(told(W, m, 1015), "b", "from a login: the first complete read tells what was listed since")
W = QJ.NewWatch(true)
step(W, { a = bare }, 1000)
m = step(W, { a = group(1, { age = 5 }) }, 1010)
eq(told(W, m, 1100), "", "  there at the turning on, details after: no news")
W = listening()
step(W, { a = group(1, { age = 5, members = { "x" } }) }, 1010)
m = step(W, { a = group(1, { age = 8, members = { "x", "p1" } }) }, 1013)
eq(told(W, m, 1018), "a", "  a member we know read later: told")
-- Gone before its time; away; back after ten minutes.
W = listening()
step(W, { a = group(1, { age = 1 }) }, 1010)
m = step(W, {}, 1012)
eq(QJ.NextDue(W), nil, "gone within the 5 s: nothing due")
W = listening()
step(W, { a = group(1, { age = 1 }) }, 1010, 0, true)
m = step(W, { a = group(1, { age = 5 }) }, 1014)
eq(told(W, m, 1100), "", "new while in a group or an instance: seen, not told after")
W = listening()
m = step(W, { a = group(1, { age = 1 }) }, 1010)
step(W, { a = group(1, { age = 5 }) }, 1014, 0, true)
eq(QJ.NextDue(W), nil, "  what was due is dropped too")
W = listening()
m = step(W, { a = group(1, { age = 1 }) }, 1010)
told(W, m, 1015)
step(W, {}, 1100)
m = step(W, { a = group(1, { age = 1 }) }, 1600)
eq(told(W, m, 1700), "", "back within ten minutes: the same group")
step(W, {}, 1800)
m = step(W, { a = group(1, { age = 1 }) }, 2400)
eq(told(W, m, 2405), "a", "  after ten minutes away: new again")
-- Our own group, another queue, a closed group.
W = listening()
step(W, { a = group(1, { age = 1, members = { "p1", "me" } }) }, 1010)
m = step(W, { a = group(1, { age = 5 }) }, 1014)
eq(told(W, m, 1100), "", "the group we were in: no news once we leave it")
W = listening()
step(W, { a = group(1, { kind = "pvp" }) }, 1010)
m = step(W, { a = group(1, { age = 1 }) }, 1200)
eq(told(W, m, 1205), "a", "another queue first, then the finder: new when it is listed")
W = listening()
m = step(W, { a = group(1, { age = 1, canJoin = false }), b = group(2, { age = 2 }), c = group(3, { age = 1 }) }, 1010)
eq(told(W, m, 1015), "c b", "several: the newest first, not one that takes nobody")

-- Someone joins a group already listed.
local function joins(w, mm, now)
    local rows, what = QJ.Ready(w, mm, now)
    local of = rows[1] and what[rows[1].guid]
    return of and (rows[1].guid .. " " .. of.kind .. " " .. tostring(of.who)) or ""
end
local function with(members, o)
    o = o or {}
    o.members, o.age, o.size = members, o.age or 300, o.size or #members
    return { a = group(1, o) }
end
W = QJ.NewWatch(true)
step(W, with({ "p1" }), 1000)
m = step(W, with({ "p1", "p2" }), 1100)
eq(QJ.NextDue(W), 1105, "a friend joins a listed group: due")
eq(joins(W, m, 1105), "a joined p2", "  told, by their name")
m = step(W, with({ "p1", "p2", "p3" }), 1200)
eq(joins(W, m, 1300), "", "another soon after: one toast a group in 10 minutes")
step(W, with({ "p1", "p3" }), 1800)
m = step(W, with({ "p1", "p2", "p3" }), 1900)
eq(joins(W, m, 1950), "", "back after leaving: nothing new")
W = QJ.NewWatch(true)
step(W, with({ "p1" }), 1000)
m = step(W, with({ "p1", "x" }), 1100)
eq(joins(W, m, 1200), "", "a stranger joins: nothing")
m = step(W, with({ "p1", "x", "p2" }, { size = 5 }), 1300)
eq(joins(W, m, 1305), "", "a friend, but it is full now: nothing")
W = QJ.NewWatch(true)
step(W, with({ "p1" }), 1000)
m = step(W, with({ "p1", "p2" }, { size = 5, acts = { 1, 2 } }), 1100)
eq(joins(W, m, 1105), "a joined p2", "  the largest of its activities decides")
W = QJ.NewWatch(true)
step(W, with({ "p1" }), 1000)
m = step(W, with({ "p1", "p2" }, { size = 5, acts = { 3 } }), 1100)
eq(joins(W, m, 1105), "a joined p2", "  a size the client doesn't give: no limit")
W = QJ.NewWatch(true)
step(W, with({ "p1" }), 1000)
step(W, with({ "p1", "p2" }), 1100)
m = step(W, with({ "p1" }), 1104)
eq(joins(W, m, 1105), "", "gone again before it is told: nothing")
W = QJ.NewWatch(true)
step(W, with({ "p1" }), 1000)
step(W, with({ "p1", "p2" }), 1100)
m = step(W, with({ "p1", "p2" }), 1220)
eq(joins(W, m, 1220), "", "held over 2 minutes: nothing")
W = QJ.NewWatch(true)
step(W, with({ "p1" }), 1000)
step(W, with({ "p1", "p2" }), 1100)
lost = group(1)
lost.info = nil
m = step(W, { a = lost }, 1106)
eq(tostring(QJ.NextDue(W)), "nil", "its details gone meanwhile: nothing left due")
W = QJ.NewWatch(true)
step(W, with({ "p1" }), 1000)
step(W, with({ "p1", "p2" }), 1100, 0, true)
m = step(W, with({ "p1", "p2" }), 1110)
eq(joins(W, m, 1200), "", "joined while we were in a group ourselves: nothing after")
-- They join a group of strangers: we only see it now.
W = listening()
m = step(W, with({ "p1" }), 1100, 1000)
eq(joins(W, m, 1105), "a in p1", "an old listing discovered: someone we know is in it, not « joined »")
W = listening()
m = step(W, with({ "p1" }), 1059, 1000)
eq(joins(W, m, 1105), "", "  not in the first minute of listening: the client catching up")

W = QJ.NewWatch()
step(W, with({ "p1" }), 1010, 1000)
m = step(W, with({ "p1", "p2" }), 1011, 1000)
eq(joins(W, m, 1100), "", "  nor a member read then: nobody was seen joining")

-- The arrival kept while the listing can't be read.
local function hidden(members)
    local t = with(members)
    t.a.has = false
    return t
end
W = QJ.NewWatch(true)
step(W, with({ "p1" }), 1000)
step(W, hidden({ "p1", "p2" }), 1100)
eq(tostring(QJ.NextDue(W)), "nil", "a friend joins, the details not there: nothing due")
m = step(W, with({ "p1", "p2" }), 1130)
eq(joins(W, m, 1135), "a joined p2", "  told once they are")
W = QJ.NewWatch(true)
step(W, with({ "p1" }), 1000)
step(W, hidden({ "p1", "p2" }), 1100)
m = step(W, with({ "p1" }), 1130)
eq(joins(W, m, 1135), "", "  not when they left meanwhile")
W = QJ.NewWatch(true)
step(W, with({ "p1" }), 1000)
step(W, hidden({ "p1", "p2" }), 1100)
m = step(W, with({ "p1", "p2" }), 1220)
eq(joins(W, m, 1225), "", "  nor 2 minutes late")
W = listening()
step(W, hidden({ "p1" }), 1100, 1000)
m = step(W, with({ "p1" }), 1110, 1000)
eq(joins(W, m, 1115), "a in p1", "an old listing found before its details: told too")
-- Several arrive.
W = QJ.NewWatch(true)
step(W, with({ "p1" }), 1000)
step(W, with({ "p1", "p2" }), 1100)
m = step(W, with({ "p1", "p3" }), 1103)
eq(joins(W, m, 1105), "a joined p3", "the first one left before the telling: the next one is told")
W = QJ.NewWatch(true)
step(W, with({ "p1" }), 1000)
step(W, with({ "p1", "p3" }), 1100)
m = step(W, with({ "p1", "p2", "p3" }), 1103)
eq(joins(W, m, 1105), "a joined p3", "  both there: the first to come")
W = QJ.NewWatch(true)
step(W, with({ "p1" }), 1000)
step(W, with({ "p1", "p2" }), 1100)
m = step(W, with({ "p1", "p2", "p3" }), 1103)
eq(joins(W, m, 1105), "a joined p2", "  whatever their names' order")
m = step(W, with({ "p1", "p2", "p3" }), 1110)
eq(tostring(QJ.NextDue(W)), "nil", "  and the other isn't told after")
W = QJ.NewWatch(true)
step(W, {}, 1000)
step(W, with({ "x" }), 1100)
m = step(W, with({ "x", "p1" }), 1102)
eq(joins(W, m, 1107), "a in p1", "a group just found, its members coming in: nobody « joined »")
W = QJ.NewWatch(true)
step(W, with({ "p1" }), 1000)
m = step(W, with({ "p1", "p2" }, { size = 5 }), 1100)
eq(joins(W, m, 1105), "", "a full group")
step(W, with({ "p1", "p2" }, { size = 5 }), 1110)
eq(tostring(QJ.NextDue(W)), "nil", "  isn't tried again and again")

-- The same group lists something else.
W = QJ.NewWatch(true)
step(W, { a = group(1, { age = 300 }) }, 1000)
m = step(W, { a = group(2, { age = 400 }) }, 1100)
eq(tostring(QJ.NextDue(W)), "nil", "another id, the same age: an edit, no news")
m = step(W, { a = group(2, { age = 3 }) }, 1200)
eq(tostring(QJ.NextDue(W)), "nil", "  the same id, a new age: nor that")
m = step(W, { a = group(3, { age = 3 }) }, 1300)
eq(joins(W, m, 1305), "a listed nil", "a new listing by a group already seen: told")
m = step(W, { a = group(4, { age = 3 }) }, 1400)
eq(joins(W, m, 1405), "", "  one more within 10 minutes: not told")
m = step(W, { a = group(5, { age = 3 }) }, 2000)
eq(QJ.NextDue(W), 2005, "  after: due again")
lost = group(5)
lost.info = nil
step(W, { a = lost }, 2002)
eq(tostring(QJ.NextDue(W)), "nil", "  its details gone: nothing due")
m = step(W, { a = group(5, { age = 8 }) }, 2005)
eq(joins(W, m, 2010), "a listed nil", "  back: told")

W = QJ.NewWatch(true)
step(W, {}, 1000)
step(W, { a = group(1, { age = 3 }) }, 1100, 0, true)
m = step(W, { a = group(2, { age = 23 }) }, 1120)
eq(joins(W, m, 1125), "", "a young listing we weren't told of, edited: another id, still no news")

-- Whose name.
local function face(o) return QJ.Face(build({ a = group(1, o) }).rows[1]).name end
people.p1.rank, people.p2.rank, people.p3.rank = 3, 2, 1
eq(face({ members = { "p1", "p2" } }), "Abel Corbeau", "a friend before the guildmate who leads")
eq(face({ members = { "p1", "p2", "p3" } }), "Cléo", "  a Battle.net friend before both")
eq(QJ.Through(build({ a = group(1, { members = { "p1", "p2" } }) }).rows[1]).name, "Bo Lune", "  the request still goes to the leader")

done("test_quick_join")
