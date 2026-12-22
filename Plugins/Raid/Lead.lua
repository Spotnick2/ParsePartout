-- Lead.lua: the leader's ready check panel, its core, pure (#205,
-- docs/RAID-HELPERS.md section 13): who answered what, what each member lacks,
-- and who needs attention. LeadLive.lua feeds it.
--
-- The answers come from GetReadyCheckStatus alone, kept under the GUID the unit
-- has when it's read: it's nil already when the check ends (M2), and a slot can
-- change hands. Whatever can't be read is unknown, never a fault.

local _, ns = ...
if not ns.ok then return end

local Report = ns.Report
local Lead = {}
ns.Lead = Lead

local STATUS = { ready = true, notready = true, waiting = true }

-- A check: who was asked, by GUID, and each one's answer.
function Lead.New() return { answers = {}, here = {} } end

-- The statuses now: `list` = { { guid, status } }, either nil when unreadable.
-- The first sweep fixes who was asked. An answer given stays when a later read
-- fails; one still awaited becomes unknown.
function Lead.Sweep(c, list)
    local first = not c.asked
    if first then c.asked = {} end
    c.here = {}
    for _, e in ipairs(list) do
        if e.guid then
            c.here[e.guid] = true
            if first then c.asked[e.guid] = true end
            local was = c.answers[e.guid]
            if STATUS[e.status] then c.answers[e.guid] = e.status
            elseif was ~= "ready" and was ~= "notready" then c.answers[e.guid] = nil end
        else
            c.here[e] = true          -- a member with no GUID to read: never known to have answered
            if first then c.doubt = true end
        end
    end
end

-- Whether every member asked and still here is known to have answered. `gone`:
-- the GUIDs of the offline, who can't.
function Lead.Answered(c, gone)
    for guid in pairs(c.here) do
        if type(guid) ~= "string" then return false end
        local a = c.answers[guid]
        if c.asked[guid] and not gone[guid] and a ~= "ready" and a ~= "notready" then return false end
    end
    return next(c.here) ~= nil
end

-- A member's answer: ready, notready, waiting, none (the check over, its whole
-- time known to have passed), late (joined since) or unknown.
local function answer(c, m, over, timed)
    if not m.guid then return "unknown" end
    if not c.asked[m.guid] then return c.doubt and "unknown" or "late" end
    local a = c.answers[m.guid] or "unknown"
    if over and a == "waiting" then return timed and "none" or "unknown" end
    return a
end

-- The rows' order: who holds the raid up first.
local RANK = { notready = 1, none = 2, waiting = 2, offline = 3, dead = 4, late = 5, unknown = 6, ready = 7 }
local function rank(row)
    if row.kind ~= "ready" then return RANK[row.kind] end
    return row.m.dead and RANK.dead or row.attention and RANK.ready or RANK.ready + 1
end
Lead.KINDS = { "ready", "notready", "waiting", "none", "late", "unknown", "offline" }

-- What to show: { rows, counts, attention }. `members`: Report.Read's, and the
-- rest of the group with `offline` or nothing read. Each row: { m, kind (its
-- answer, or offline), missing = the checks' keys, unread, attention }, sorted
-- by who holds the raid up. `counts`: how many of each KINDS.
function Lead.Read(c, members, buffs, food, over, timed)
    local connected = {}
    for _, m in ipairs(members) do if not m.offline then connected[#connected + 1] = m end end
    local checks = Report.Checks(connected, buffs, food)
    local out = { rows = {}, counts = {}, attention = 0 }
    for _, m in ipairs(members) do
        local row = { m = m, kind = m.offline and "offline" or answer(c, m, over, timed), missing = {} }
        if not m.offline and not m.dead then
            row.unread = not m.auras or not m.name
            for _, b in ipairs(checks) do
                if Report.Lacks(m, b) then row.missing[#row.missing + 1] = b.key end
            end
        end
        row.attention = row.kind ~= "ready" or m.dead == true or row.unread == true or #row.missing > 0
        if row.attention then out.attention = out.attention + 1 end
        out.counts[row.kind] = (out.counts[row.kind] or 0) + 1
        out.rows[#out.rows + 1] = row
    end
    table.sort(out.rows, function(a, b)
        local x, y = rank(a), rank(b)
        if x ~= y then return x < y end
        if (a.m.group or 0) ~= (b.m.group or 0) then return (a.m.group or 0) < (b.m.group or 0) end
        if a.m.full ~= b.m.full then return (a.m.full or "") < (b.m.full or "") end
        return a.m.unit < b.m.unit
    end)
    return out
end

-- The rows of a view: those needing attention, or everyone by subgroup.
function Lead.View(data, all)
    local out = {}
    for i, row in ipairs(data.rows) do
        if all or row.attention then out[#out + 1] = { row = row, i = i } end
    end
    if all then
        table.sort(out, function(a, b)
            local x, y = a.row.m.group or 0, b.row.m.group or 0
            if x ~= y then return x < y end
            return a.i < b.i
        end)
    end
    for i, e in ipairs(out) do out[i] = e.row end
    return out
end
