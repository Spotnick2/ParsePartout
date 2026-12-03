-- Version.lua: versions, the guild's target marker and the version list's
-- statuses (#18). Pure: no client call, loaded with every global forbidden in
-- its tests.
--
-- A version is what the packager writes into the TOC from the tag: "v0.2.0",
-- "0.2.0", "v0.2.0-beta1". Components compare as numbers (1.10.0 > 1.9.0;
-- 1.4 = 1.4.0) and a pre-release sorts before its release. Anything else
-- ("dev", an unreplaced token, "v0.1.0-5-g1a2b3c4") is unparseable: shown as
-- is, never classified.

ParsePartout = ParsePartout or {}
local Version = {}
ParsePartout.Version = Version

local PRE = { alpha = 1, beta = 2, rc = 3 }

-- { nums = {1, 10, 0}, pre = nil | {rank, n} }, or nil.
function Version.Parse(s)
    if type(s) ~= "string" then return nil end
    s = s:match("^%s*(.-)%s*$"):gsub("^[vV]", "")
    local core, rest = s:match("^(%d[%d%.]*)(.*)$")
    if not core or core:find("%.%.") or core:find("%.$") then return nil end
    local nums = {}
    for n in core:gmatch("%d+") do nums[#nums + 1] = tonumber(n) end
    if #nums > 4 then return nil end
    local pre
    if rest ~= "" then
        local kind, n = rest:lower():match("^%-(%a+)(%d*)$")
        if not kind or not PRE[kind] then return nil end
        pre = { PRE[kind], tonumber(n) or 0 }
    end
    return { nums = nums, pre = pre }
end

-- -1, 0 or 1; nil when either side is unparseable.
function Version.Compare(a, b)
    a = type(a) == "table" and a or Version.Parse(a)
    b = type(b) == "table" and b or Version.Parse(b)
    if not a or not b then return nil end
    for i = 1, math.max(#a.nums, #b.nums) do
        local x, y = a.nums[i] or 0, b.nums[i] or 0
        if x ~= y then return x < y and -1 or 1 end
    end
    if not a.pre and not b.pre then return 0 end
    if not a.pre then return 1 end
    if not b.pre then return -1 end
    for i = 1, 2 do
        if a.pre[i] ~= b.pre[i] then return a.pre[i] < b.pre[i] and -1 or 1 end
    end
    return 0
end

-- The guild's target from its Guild Information text: the first
-- "Annuaire=0.2.0" or "ParsePartout=0.2.0", case-insensitive, as a whole word.
-- nil when there is none (or it doesn't parse).
function Version.Marker(text)
    if type(text) ~= "string" then return nil end
    local lower = " " .. text:lower()
    local best, value
    for _, key in ipairs({ "annuaire", "parsepartout" }) do
        local at, _, v = lower:find("[^%w]" .. key .. "%s*=%s*([%w%.%-]+)")
        if at and (not best or at < best) then best, value = at, v end
    end
    if value and Version.Parse(value) then return (value:gsub("^v", "")) end
    return nil
end

-- A version string received from another client, or nil: at most 32 bytes of
-- letters, digits, dots and dashes (nothing else is shown).
function Version.Safe(s)
    if type(s) ~= "string" or s == "" or #s > 32 or not s:find("^[%w%.%-]+$") then return nil end
    return s
end

-- The order of the list: what an officer acts on first.
Version.ORDER = { outdated = 1, noanswer = 2, pending = 3, reported = 4, current = 5, cached = 6 }

-- One row per character worth showing, sorted.
--   a.target  = { v = "0.2.0", verified = true } or nil
--   a.check   = { snapshot = {[guid] = true}, replies = {[guid] = version},
--                 replyAt = {[guid] = epoch}, over = bool } or nil
--   a.reports = { [guid] = { n = name, v = version, t = epoch } }
--   a.online  = { [guid] = true }   (now)
--   a.names   = { [guid] = name }   (the current roster)
-- Row: { guid, name, version, status, at, online }. Statuses:
--   current / outdated: answered this check, against a verified target;
--   reported: answered, no verified target (or a version that doesn't parse);
--   pending:  asked, online, the deadline not reached yet;
--   noanswer: asked, still online at the deadline, no answer;
--   cached:   not part of this check's answers: its last report.
-- Silence never means "not installed".
function Version.Rows(a)
    local check, reports, online = a.check, a.reports or {}, a.online or {}
    local seen, rows = {}, {}
    local function add(guid)
        if seen[guid] then return end
        seen[guid] = true
        local rep = reports[guid]
        local name = (a.names and a.names[guid]) or (rep and rep.n)
        if not name then return end
        local row = { guid = guid, name = name, online = online[guid] == true, at = rep and rep.t }
        local answered = check and check.replies[guid]
        if answered then
            -- The check's answer with its own time: a later hello updates the cache, not this row.
            row.version, row.at = answered, (check.replyAt and check.replyAt[guid]) or row.at
            local cmp
            if a.target and a.target.verified then cmp = Version.Compare(answered, a.target.v) end
            if cmp == nil then row.status = "reported"
            elseif cmp < 0 then row.status = "outdated"
            else row.status = "current" end
        elseif check and check.snapshot[guid] and row.online then
            row.version = rep and rep.v
            row.status = check.over and "noanswer" or "pending"
        elseif rep then
            row.version, row.status = rep.v, "cached"
        else
            return
        end
        rows[#rows + 1] = row
    end
    if check then
        for guid in pairs(check.snapshot) do add(guid) end
        for guid in pairs(check.replies) do add(guid) end
    end
    for guid in pairs(reports) do add(guid) end
    table.sort(rows, function(x, y)
        local ox, oy = Version.ORDER[x.status], Version.ORDER[y.status]
        if ox ~= oy then return ox < oy end
        return x.name:lower() < y.name:lower()
    end)
    return rows
end

-- "À relancer": confirmed outdated and online first, then online without an
-- answer. Rows() already sorts them in that order.
function Version.ToChase(rows)
    local out = {}
    for _, r in ipairs(rows) do
        if r.online and (r.status == "outdated" or r.status == "noanswer") then out[#out + 1] = r end
    end
    return out
end

return Version
