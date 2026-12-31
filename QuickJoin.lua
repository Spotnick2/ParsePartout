-- QuickJoin.lua: Quick Join's core (#171, docs/QUICK-JOIN.md sections 4 and
-- 5): the friends and guildmates listed in the game's group finder, from what
-- the client already knows (C_SocialQueue), without a search and without any
-- message of ours. Pure: every client call injected. One pass makes the rows;
-- a value the client keeps secret drops its group, never guessed.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local QJ = {}
PP.QuickJoin = QJ

QJ.HOLD = 60            -- s before a second request to the same group
QJ.MEMBERS = 10         -- members named in the tooltip; above, the role counts

-- fn(...)'s first value, or nil and why: "secret", "none" (absent, raised or
-- nothing). `secret(v)` says whether the client hides v.
local function reader(d)
    return function(fn, ...)
        if type(fn) ~= "function" then return nil, "none" end
        local ok, v = pcall(fn, ...)
        if not ok then return nil, "none" end
        if d.secret(v) then return nil, "secret" end
        if v == nil then return nil, "none" end
        return v
    end
end

-- A field of a client's table: its value when plain, and whether it is secret.
local function field(d, t, key)
    local v = t[key]
    if d.secret(v) then return nil, true end
    return v, false
end

-- The people we know in a group (section 4), each name bound to their GUID.
local function peopleOf(d, members)
    local out = {}
    for _, m in ipairs(members) do
        local p = d.person(m)
        if p then
            out[#out + 1] = { guid = m, name = p.name, classToken = p.classToken, tie = p.tie, full = p.full ~= false }
        end
    end
    table.sort(out, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.guid < b.guid
    end)
    return out
end

-- Whom a request goes through: the leader when we know them, else the first by
-- name; only someone whose whole name we have.
function QJ.Through(row)
    local first
    for _, p in ipairs(row.known) do
        if p.full then
            if p.guid == row.leaderGuid then return p end
            first = first or p
        end
    end
    return first
end

-- The person with that GUID in a row, nil when they aren't in it any more.
function QJ.Person(row, guid)
    for _, p in ipairs(row.known) do if p.guid == guid then return p end end
end

-- One group: its row, or nil and why ("secret", or false: not ours to show).
local function rowOf(d, read, g)
    local info, why = read(d.info, g)           -- { canJoin, leaderGUID }
    if not info then return nil, why == "secret" and why end
    local canJoin, s1 = field(d, info, "canJoin")
    local leaderGuid, s2 = field(d, info, "leaderGUID")
    if s1 or s2 then return nil, "secret" end

    local queues, qWhy = read(d.queues, g)
    if type(queues) ~= "table" then return nil, qWhy == "secret" and qWhy end
    local queue = queues[1]
    if d.secret(queue) then return nil, "secret" end
    local data = type(queue) == "table" and queue.queueData
    if d.secret(data) then return nil, "secret" end
    if type(data) ~= "table" then return nil, false end
    local kind, s3 = field(d, data, "queueType")
    local id, s4 = field(d, data, "lfgListID")
    if s3 or s4 then return nil, "secret" end
    if kind ~= "lfglist" then return nil, false end

    local members, mWhy = read(d.members, g)
    if type(members) ~= "table" then return nil, mWhy == "secret" and mWhy end
    local guids = {}
    for _, m in ipairs(members) do
        if d.secret(m) then return nil, "secret" end
        local guid, s = field(d, m, "guid")
        if s then return nil, "secret" end
        if guid == d.me then return nil, false end      -- the player's own group
        if type(guid) == "string" then guids[#guids + 1] = guid end
    end
    local known = peopleOf(d, guids)
    if #known == 0 then return nil, false end

    local row = { guid = g, canJoin = canJoin == true, leaderGuid = leaderGuid, id = id, known = known,
                  size = #guids, names = {} }
    local has, hWhy
    if id ~= nil then has, hWhy = read(d.has, id) end
    if hWhy == "secret" then return nil, "secret" end
    if has ~= true then return row end                  -- no listing yet: a row without its button
    local r, rWhy = read(d.result, id)
    if rWhy == "secret" then return nil, "secret" end
    if type(r) ~= "table" then return row end
    local acts, a1 = field(d, r, "activityIDs")
    local size, a2 = field(d, r, "numMembers")
    local age, a3 = field(d, r, "age")
    local gone, a4 = field(d, r, "isDelisted")
    local mine, a5 = field(d, r, "hasSelf")
    if a1 or a2 or a3 or a4 or a5 then return nil, "secret" end
    if gone == true or mine == true then return nil, false end
    row.listed = true
    if type(size) == "number" and size > 0 then row.size = size end
    if type(age) == "number" and age >= 0 then row.at, row.age = d.now - age, age end
    for _, act in ipairs(type(acts) == "table" and acts or {}) do
        local name = not d.secret(act) and read(d.activity, act)
        if type(name) == "string" and name ~= "" then row.names[#row.names + 1] = name end
    end
    return row
end

-- Every listed group we know someone in, the newest listing first: { rows, secret (groups hidden by the
-- client), why } where why is "none" (no data to be had) or "secret" (all of it hidden): the page then
-- says it is unavailable, never "nobody".
function QJ.Build(d)
    local read = reader(d)
    local groups, why = read(d.groups)
    if type(groups) ~= "table" then return { rows = {}, secret = why == "secret" and 1 or 0, why = why or "none" } end
    local m = { rows = {}, secret = 0 }
    for _, g in ipairs(groups) do
        if d.secret(g) then
            m.secret = m.secret + 1
        else
            local row, no = rowOf(d, read, g)
            if row then m.rows[#m.rows + 1] = row elseif no == "secret" then m.secret = m.secret + 1 end
        end
    end
    if #m.rows == 0 and m.secret > 0 then m.why = "secret" end
    table.sort(m.rows, function(a, b)
        if a.at ~= b.at then
            if not (a.at and b.at) then return a.at ~= nil end
            return a.at > b.at
        end
        return a.guid < b.guid
    end)
    return m
end

function QJ.Find(m, guid)
    for _, row in ipairs(m.rows) do if row.guid == guid then return row end end
end

-- Whether a group had a request in the last HOLD seconds.
function QJ.Held(sent, guid, now)
    local at = sent[guid]
    return at ~= nil and now - at < QJ.HOLD
end

-- What keeps a row from being asked, whoever clicks: nil when nothing does.
function QJ.Blocked(row, sent, now)
    if QJ.Held(sent, row.guid, now) then return "held" end
    if not row.canJoin then return "closed" end
    if not row.listed then return "details" end
    if not QJ.Through(row) then return "name" end
end

-- The click, on a fresh read `m`: `pick` is what the player saw, { guid, id,
-- person (a GUID) }. The person to ask through, or nil and the reason. The same
-- person or nobody: never another member in their place (section 5).
function QJ.Check(m, pick, sent, now, state)
    if state.combat then return nil, "combat" end
    if state.grouped then return nil, "grouped" end
    if m.why then return nil, "unavailable" end
    local row = QJ.Find(m, pick.guid)
    if not row then return nil, "gone" end
    local no = QJ.Blocked(row, sent, now)
    if no then return nil, no end
    if row.id ~= pick.id then return nil, "changed" end
    local p = QJ.Person(row, pick.person)
    if not p then return nil, "changed" end
    if not p.full then return nil, "name" end
    return p
end

-- The tooltip's part that is read on hover: the leader, the comment (given as
-- it is, for a font string only), the members or the role counts.
function QJ.Details(d, row)
    local out = { members = {} }
    if not row.listed then return out end
    local read = reader(d)
    local r = read(d.result, row.id)
    if type(r) == "table" then
        local c, s = field(d, r, "comment")
        if not s and type(c) == "string" and c ~= "" then out.comment = c end
    end
    local function player(p)
        if type(p) ~= "table" then return nil end
        local name, a = field(d, p, "name")
        local class, b = field(d, p, "classFilename")
        local role, c = field(d, p, "assignedRole")
        local level, e = field(d, p, "level")
        if a or b or c or e or type(name) ~= "string" or name == "" then return nil end
        return { name = name, classToken = class, role = role, level = type(level) == "number" and level > 0 and level or nil }
    end
    out.leader = player(read(d.leader, row.id))
    if row.size <= QJ.MEMBERS then
        for i = 1, row.size do
            local p = player(read(d.member, row.id, i))
            if p then out.members[#out.members + 1] = p end
        end
    else
        local counts = read(d.counts, row.id)
        if type(counts) == "table" then
            local t, a = field(d, counts, "TANK")
            local h, b = field(d, counts, "HEALER")
            local g, c = field(d, counts, "DAMAGER")
            if not (a or b or c) then out.counts = { t = t, h = h, d = g } end
        end
    end
    return out
end
