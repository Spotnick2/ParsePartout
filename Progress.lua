-- Progress.lua: the raid progress tab's core (#165, docs/PROGRESS-TAB.md):
-- reads the Armory pack's Warcraft Logs data (docs/PROGRESS.md) into what
-- ProgressPanel.lua draws. Pure: loaded alone in tests.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Directory = PP.Directory
local Progress = {}
PP.Progress = Progress

Progress.REV = 1
Progress.GUILD = 835737         -- Warcraft Logs' id for the guild: Tools/armory_pack.json
Progress.SITE = "https://forever.warcraftlogs.com"
-- Warcraft Logs' ranking colours, by the names its API gives; the hex codes
-- are its own (RPGLogs' branding page).
Progress.COLORS = {
    common = "666666", uncommon = "1eff00", rare = "0070ff", epic = "a335ee",
    legendary = "ff8000", astounding = "e268a8", artifact = "e5cc80",
}
Progress.RANKS = { "world", "region", "server" }

local function number(v) return type(v) == "number" and v >= 0 end
local function count(v) return number(v) and v % 1 == 0 end

local function goodZone(z)
    if type(z) ~= "table" or not count(z.id) or type(z.bosses) ~= "table" or #z.bosses == 0 then return false end
    if type(z.killed) ~= "table" then return false end
    local seen = {}
    for _, b in ipairs(z.bosses) do
        if not count(b) or seen[b] then return false end
        seen[b] = true
    end
    for _, name in ipairs(Progress.RANKS) do
        local r = z[name]
        if r ~= nil and not (type(r) == "table" and count(r[1]) and type(r[2]) == "string") then return false end
    end
    return true
end

local function goodTeam(t)
    if type(t) ~= "table" or not count(t.id) or type(t.zones) ~= "table" then return false end
    for _, z in pairs(t.zones) do
        if type(z) ~= "table" or not number(z.last) or type(z.bosses) ~= "table" then return false end
        for _, b in pairs(z.bosses) do
            if type(b) ~= "table" then return false end
            if b.kill == nil then
                if not (count(b.pulls) and number(b.best) and number(b.last)) then return false end
            elseif not number(b.kill) then return false end
        end
    end
    return true
end

-- Whether the pack's progress can be shown: its revision, its guild, its
-- shape. One malformed raid or team refuses the whole. Its age is the
-- reader's (Armory.Progress), on each read.
function Progress.Check(p)
    if type(p) ~= "table" or p.rev ~= Progress.REV or p.guild ~= Progress.GUILD or not number(p.at) then return false end
    if type(p.zones) ~= "table" or #p.zones == 0 or type(p.teams) ~= "table" then return false end
    local seen = {}
    for _, z in ipairs(p.zones) do
        if not goodZone(z) or seen[z.id] then return false end
        seen[z.id] = true
    end
    for _, t in pairs(p.teams) do
        if not goodTeam(t) then return false end
    end
    return true
end

local function zoneOf(p, id)
    for _, z in ipairs(p.zones) do if z.id == id then return z end end
end

-- The raid shown: the one asked for, else the one with the newest team log,
-- else the first; a tie goes to the first.
function Progress.Zone(p, wanted)
    if wanted and zoneOf(p, wanted) then return wanted end
    local id, newest = p.zones[1].id, 0
    for _, z in ipairs(p.zones) do
        for _, t in pairs(p.teams) do
            local tz = t.zones[z.id]
            if tz and tz.last > newest then id, newest = z.id, tz.last end
        end
    end
    return id
end

local function killed(z)
    local n = 0
    for _, b in ipairs(z.bosses) do if z.killed[b] then n = n + 1 end end
    return n
end

-- What the view draws: { at, zone, cards, rows }.
--   cards: { id, killed, total, world, region, server }, a rank { number, colour }
--   rows: the guild's, then the six teams', { guild or team, id, killed,
--     total, squares, trying }, `none` for a team with no log in this raid.
--     A square: { boss, state = "killed" | "tried" | "none", kill, pulls, best }
--     (the pack has no date for the guild's kills). `trying`: the square of
--     the boss with no kill the team pulled last.
-- The order: most bosses killed, then the lowest health left on `trying` (one
-- with it before one without), then the directory's; the teams with no log last.
function Progress.Build(p, wanted)
    local id = Progress.Zone(p, wanted)
    local zone = zoneOf(p, id)
    local out = { at = p.at, zone = id, cards = {}, rows = {} }
    for i, z in ipairs(p.zones) do
        out.cards[i] = { id = z.id, killed = killed(z), total = #z.bosses, world = z.world, region = z.region, server = z.server }
    end
    local guild = { guild = true, killed = killed(zone), total = #zone.bosses, squares = {} }
    for i, b in ipairs(zone.bosses) do
        guild.squares[i] = { boss = b, state = zone.killed[b] and "killed" or "none" }
    end
    local teams = {}
    for order, t in ipairs(Directory.TEAMS) do
        local data = p.teams[t.key]
        local tz = data and data.zones[id]
        local row = { team = t.key, id = data and data.id, order = order, killed = 0, total = #zone.bosses, squares = {}, none = tz == nil }
        for i, b in ipairs(tz and zone.bosses or {}) do
            local r, s = tz.bosses[b], { boss = b, state = "none" }
            if r and r.kill then
                s.state, s.kill = "killed", r.kill
                row.killed = row.killed + 1
            elseif r then
                s.state, s.pulls, s.best, s.last = "tried", r.pulls, r.best, r.last
                if not row.trying or s.last > row.trying.last then row.trying = s end
            end
            row.squares[i] = s
        end
        teams[order] = row
    end
    table.sort(teams, function(a, b)
        if a.none ~= b.none then return b.none end
        if a.killed ~= b.killed then return a.killed > b.killed end
        local x, y = a.trying and a.trying.best or math.huge, b.trying and b.trying.best or math.huge
        if x ~= y then return x < y end
        return a.order < b.order
    end)
    out.rows[1] = guild
    for _, row in ipairs(teams) do out.rows[#out.rows + 1] = row end
    return out
end

-- A raid's and a boss's name in a language ("fr", "en"), or nil for one this
-- version doesn't know (a newer pack).
function Progress.RaidName(id, lang)
    local a = PP.GroupesData.ACTIVITIES[PP.ProgressData.RAIDS[id] or 0]
    return a and (a[lang] or a.en)
end
function Progress.BossName(id, lang)
    local b = PP.ProgressData.BOSSES[id]
    return b and (b[lang] or b.en)
end

-- The pages on Warcraft Logs: the guild's, or a team's for a raid.
function Progress.GuildUrl() return Progress.SITE .. "/guild/id/" .. Progress.GUILD end
function Progress.TeamUrl(team, zone) return ("%s/guild/progress/%d?zone=%d"):format(Progress.SITE, team, zone) end
