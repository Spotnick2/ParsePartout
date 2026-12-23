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
local RANK = { notready = 1, dead = 2, offline = 3, none = 4, waiting = 4, late = 5, unknown = 6, ready = 7 }
Lead.KINDS = { "ready", "notready", "waiting", "none", "offline", "late", "unknown" }

local function byPlace(a, b)
    if (a.m.group or 0) ~= (b.m.group or 0) then return (a.m.group or 0) < (b.m.group or 0) end
    if a.m.full ~= b.m.full then return (a.m.full or "") < (b.m.full or "") end
    return a.m.unit < b.m.unit
end

-- What to show, two questions apart: who isn't ready, and what's missing.
-- `members`: Report.Read's, and the rest of the group with `offline` or nothing
-- read. Returns { total, counts (how many of each of KINDS: the answers, the
-- offline apart; the dead by what they answered), rows (everyone, who
-- holds the raid up first), attention (the rows not ready), prep (those lacking
-- something, then those unread), buffs = { { key, rows } } (who lacks each) }.
-- A row: { m, kind, answer, missing = the checks' keys, unread }. Its kind is
-- its answer, but offline or dead first: one who clicked ready and is dead has
-- answered, and still holds the raid up. With `flasks` (the flasks' auras):
-- flasks = { have, known, unread, rows (who has none) }, for information alone:
-- never an issue, and nobody dead, offline or unread is without one.
-- `want(key)`: whether the leader wants that check (no function: all); one they
-- don't is as if it weren't looked for. Who isn't ready is always there.
function Lead.Read(c, members, buffs, food, over, timed, flasks, want)
    local connected = {}
    for _, m in ipairs(members) do if not m.offline then connected[#connected + 1] = m end end
    local checks = {}
    for _, b in ipairs(Report.Checks(connected, buffs, food)) do
        if not want or want(b.key) then checks[#checks + 1] = b end
    end
    local out = { rows = {}, counts = {}, attention = {}, prep = {}, buffs = {}, total = #members }
    for _, m in ipairs(members) do
        local row = { m = m, answer = answer(c, m, over, timed), missing = {} }
        row.kind = m.offline and "offline" or m.dead and "dead" or row.answer
        if not m.offline and not m.dead then
            row.unread = #checks > 0 and (not m.auras or not m.name)
            for _, b in ipairs(checks) do
                if Report.Lacks(m, b) then row.missing[#row.missing + 1] = b.key end
            end
        end
        local said = m.offline and "offline" or row.answer
        out.counts[said] = (out.counts[said] or 0) + 1
        out.rows[#out.rows + 1] = row
    end
    table.sort(out.rows, function(a, b)
        if RANK[a.kind] ~= RANK[b.kind] then return RANK[a.kind] < RANK[b.kind] end
        return byPlace(a, b)
    end)
    for _, row in ipairs(out.rows) do
        if row.kind ~= "ready" then out.attention[#out.attention + 1] = row end
        if row.unread or #row.missing > 0 then out.prep[#out.prep + 1] = row end
    end
    table.sort(out.prep, function(a, b)
        if a.unread ~= b.unread then return b.unread end
        return byPlace(a, b)
    end)
    for _, b in ipairs(checks) do
        local line = { key = b.key, rows = {} }
        for _, row in ipairs(out.prep) do
            if Report.Lacks(row.m, b) then line.rows[#line.rows + 1] = row end
        end
        if #line.rows > 0 then out.buffs[#out.buffs + 1] = line end
    end
    if flasks and (not want or want("flask")) then
        local f, check = { have = 0, known = 0, unread = 0, rows = {} }, { key = "flask", ids = flasks }
        for _, row in ipairs(out.rows) do
            if row.m.offline or row.m.dead or not row.m.auras or not row.m.name then f.unread = f.unread + 1
            else
                f.known = f.known + 1
                if Report.Lacks(row.m, check) then f.rows[#f.rows + 1] = row else f.have = f.have + 1 end
            end
        end
        table.sort(f.rows, function(a, b) return byPlace(a, b) end)
        out.flasks = f
    end
    return out
end

-- Everyone, by subgroup, who holds the raid up first in each.
function Lead.Roster(data)
    local out, at = {}, {}
    for i, row in ipairs(data.rows) do out[i], at[row] = row, i end
    table.sort(out, function(a, b)
        local x, y = a.m.group or 0, b.m.group or 0
        if x ~= y then return x < y end
        return at[a] < at[b]
    end)
    return out
end
