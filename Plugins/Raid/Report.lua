-- Report.lua: the ready check's report of missing buffs, its core, pure
-- (#205, docs/RAID-HELPERS.md section 9). Every client read is handed in:
-- ReportLive.lua feeds it.
--
-- Who is missing a class buff or a combat food, from the group's own units
-- (raidN in a raid, player and partyN in a party: no pets, the player once).
-- Unknown is never missing: a member whose auras can't be read is counted,
-- never named. Measured (M16, run #901, 71542): another member's auras read
-- plainly by index near and far, even not visible; UnitInRange is secret.

local _, ns = ...
if not ns.ok then return end

local Report = {}
ns.Report = Report

Report.AURAS = 100               -- the helpful auras walked per member, at most: past it, unknown
Report.MAX_BYTES = 255           -- a chat line's limit
Report.MAX_LINES = 6             -- the header and five buffs
-- Who Intellect applies to: the mana classes, by class token.
Report.MANA = { MAGE = true, PRIEST = true, WARLOCK = true, DRUID = true, PALADIN = true,
                SHAMAN = true, HUNTER = true }

-- The units to read: raid1..raidN in a raid, the player and party1..N in a
-- party. `count`: GetNumGroupMembers.
function Report.Units(inRaid, count)
    local units = {}
    if inRaid then
        for i = 1, math.min(count, 40) do units[#units + 1] = "raid" .. i end
    else
        units[1] = "player"
        for i = 1, math.min(count - 1, 4) do units[#units + 1] = "party" .. i end
    end
    return units
end

local function plain(isSecret, ok, v, kind)
    return ok and not isSecret(v) and type(v) == kind
end

-- One member's helpful auras, each spell id with when it ends (the longest
-- when an id comes twice; true when there's no end to read: none, or secret),
-- and how many; or nil when the walk can't be trusted (a raise, a secret aura
-- or id, no end to the list: its partial result dropped).
function Report.Walk(unit, aura, isSecret)
    local ids, n = {}, 0
    for i = 1, Report.AURAS do
        local ok, a = pcall(aura, unit, i)
        if not ok or isSecret(a) then return nil end
        if a == nil then return ids, n end
        if type(a) ~= "table" then return nil end
        local id = a.spellId
        if isSecret(id) or type(id) ~= "number" then return nil end
        local left, had = a.expirationTime, ids[id]
        if isSecret(left) or type(left) ~= "number" or left <= 0 then left = true end
        if had == nil or had ~= true and (left == true or left > had) then ids[id] = left end
        n = n + 1
    end
    return nil
end

-- The members: `r` holds the reads, each fn(unit) with the client's returns:
-- exists, connected, dead, class (the token), visible, name, group (the
-- subgroup, nil in a party), aura(unit, i), and feign (a hunter feigning
-- death reads as dead and is not: #198) and full (the name with its surname:
-- UnitName gives another member's first name alone). Kept: existing, connected, a
-- plain class token. Each: { class, dead, name, full, label, group, auras },
-- `name` the first name, `label` what to call them on a short line: the first
-- name, or the full one when two members share it (Codex on #266), where
-- `auras` is nil when unknown (an invisible member with no aura read is
-- unknown too: an empty read across a zone isn't measured, M16b).
function Report.Read(units, r, isSecret)
    local members = {}
    for _, unit in ipairs(units) do
        local okE, exists = pcall(r.exists, unit)
        local okC, connected = pcall(r.connected, unit)
        local okK, class = pcall(r.class, unit)
        if plain(isSecret, okE, exists, "boolean") and exists
            and plain(isSecret, okC, connected, "boolean") and connected
            and plain(isSecret, okK, class, "string") then
            local m = { unit = unit, class = class }
            local okD, dead = pcall(r.dead, unit)
            -- A death that can't be read: not a recipient, as a dead one.
            m.dead = not plain(isSecret, okD, dead, "boolean") or dead
            if m.dead and r.feign then
                local okF, feign = pcall(r.feign, unit)
                if plain(isSecret, okF, feign, "boolean") and feign then m.dead = false end
            end
            local okN, name = pcall(r.name, unit)
            if plain(isSecret, okN, name, "string") and name ~= "" then m.name = name:match("^(%S+)") end
            m.full = m.name
            if m.name and r.full then
                local okL, full = pcall(r.full, unit)
                if plain(isSecret, okL, full, "string") and full ~= "" then m.full = full end
            end
            local okG, group = pcall(r.group, unit)
            if plain(isSecret, okG, group, "number") then m.group = group end
            local ids, n = Report.Walk(unit, r.aura, isSecret)
            if ids and n == 0 then
                local okV, visible = pcall(r.visible, unit)
                if not (plain(isSecret, okV, visible, "boolean") and visible) then ids = nil end
            end
            m.auras = ids
            members[#members + 1] = m
        end
    end
    local shared = {}
    for _, m in ipairs(members) do
        if m.name then shared[m.name] = (shared[m.name] or 0) + 1 end
    end
    for _, m in ipairs(members) do m.label = shared[m.name] == 1 and m.name or m.full end
    return members
end

local function hasAny(auras, ids)
    for id in pairs(auras) do
        if ids[id] then return true end
    end
    return false
end

-- What to look for: the buffs whose class is in the group (connected, dead or
-- alive: a dead priest is raised and buffs), and food always. The leader's
-- panel uses the same two rules (#205, Lead.lua).
function Report.Checks(members, buffs, food)
    local present = {}
    for _, m in ipairs(members) do
        if m.class then present[m.class] = true end
    end
    local checks = {}
    for _, b in ipairs(buffs) do
        if present[b.class] then checks[#checks + 1] = b end
    end
    checks[#checks + 1] = { key = "food", ids = food }
    return checks
end

-- Whether a check is looked for on a member: Intellect only on the mana classes.
function Report.Applies(m, b)
    return b.key ~= "intellect" or Report.MANA[m.class] == true
end

-- Whether a member is known to lack a check: alive, read and named.
function Report.Lacks(m, b)
    return Report.Applies(m, b) and not m.dead and m.auras ~= nil and m.name ~= nil and not hasAny(m.auras, b.ids)
end

-- Who is missing what. `buffs`: BuffsData.BUFFS ({ key, class, ids }),
-- `food`: BuffsData.FOOD. Returns { missing = members missing at least one,
-- unknown = members not read, rows = { { key, people } } }, the rows in the
-- buffs' order, food last, each row's people by subgroup, then name.
function Report.Missing(members, buffs, food)
    local checks = Report.Checks(members, buffs, food)

    local rows, missingSet, unknown = {}, {}, 0
    for _, m in ipairs(members) do
        if not m.dead and (not m.auras or not m.name) then unknown = unknown + 1 end
    end
    for _, b in ipairs(checks) do
        local people = {}
        for _, m in ipairs(members) do
            if Report.Lacks(m, b) then
                people[#people + 1] = m
                missingSet[m] = true
            end
        end
        if #people > 0 then
            table.sort(people, function(a, c)
                if (a.group or 0) ~= (c.group or 0) then return (a.group or 0) < (c.group or 0) end
                return a.full < c.full
            end)
            rows[#rows + 1] = { key = b.key, people = people }
        end
    end
    local missing = 0
    for _ in pairs(missingSet) do missing = missing + 1 end
    return { missing = missing, unknown = unknown, rows = rows }
end

-- The chat lines, through `L(key, ...)` (the addon's language): the
-- header, then one per buff, each at most MAX_BYTES, a list cut short
-- ending " +N"; MAX_LINES in all. `inRaid`: names carry their subgroup.
function Report.Lines(result, L, inRaid)
    local head
    if result.missing == 0 then head = L("RAID_REPORT_NONE") else head = L("RAID_REPORT_HEADER", result.missing) end
    if result.unknown > 0 then head = head .. L("RAID_REPORT_UNREADABLE", result.unknown) end
    local lines = { head }
    for _, row in ipairs(result.rows) do
        if #lines >= Report.MAX_LINES then break end
        local prefix = L("RAID_REPORT_LINE", L("RAID_REPORT_" .. row.key), "")
        local names = ""
        local n = #row.people
        for i, m in ipairs(row.people) do
            local item = m.label .. ((inRaid and m.group) and ("(" .. m.group .. ")") or "")
            local next = names == "" and item or (names .. ", " .. item)
            local rest = n - i
            -- Room for " +N" while others remain.
            local tail = rest > 0 and #(" +" .. rest) or 0
            if #prefix + #next + tail > Report.MAX_BYTES then
                names = names .. " +" .. (n - i + 1)
                break
            end
            names = next
        end
        lines[#lines + 1] = prefix .. names
    end
    return lines
end
