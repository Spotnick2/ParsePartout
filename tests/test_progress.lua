-- Progress.lua and ProgressData.lua (#165): what of the pack is refused, the
-- raid shown first, the rows' order, the squares, the names. Invented data.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")
local PP = loadPure("Directory.lua", "GroupesData.lua", "ProgressData.lua", "Progress.lua")
local P = PP.Progress

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end
local GOOD = {
    rev = 1, at = 5000, guild = 835737,
    zones = {
        { id = 3001, bosses = { 251084 }, killed = { [251084] = true }, world = { 88, "legendary" }, region = { 68, "epic" } },
        { id = 3003, bosses = { 11, 12, 13, 14 }, killed = { [11] = true, [12] = true, [13] = true } },
    },
    teams = {
        noir = { id = 1, zones = { [3003] = { last = 900, bosses = { [11] = { kill = 100 }, [12] = { pulls = 2, best = 40, last = 300 } } } } },
        bleu = { id = 2, zones = { [3003] = { last = 800, bosses = { [11] = { kill = 100 }, [12] = { pulls = 5, best = 60, last = 200 },
            [14] = { pulls = 9, best = 20.4, last = 700 }, [13] = { pulls = 1, best = 5, last = 600 } } } } },
        orange = { id = 3, zones = { [3003] = { last = 700, bosses = { [11] = { kill = 90 }, [99] = { kill = 90 } } } } },
        gris = { id = 4, zones = { [3003] = { last = 600, bosses = { [11] = { kill = 100 }, [12] = { kill = 200 } } },
                                   [3001] = { last = 100, bosses = {} } } },
        rose = { id = 5, zones = {} },
    },
}
check(P.Check(GOOD), "the pack's data, as built")
check(not P.Check(nil) and not P.Check("x"), "nothing, or no table: refused")
for name, spoil in pairs({
    ["another revision"] = function(p) p.rev = 2 end,
    ["another guild"] = function(p) p.guild = 1 end,
    ["no date"] = function(p) p.at = nil end,
    ["a date that isn't a number"] = function(p) p.at = "5000" end,
    ["a date that is NaN"] = function(p) p.at = 0 / 0 end,
    ["no raids"] = function(p) p.zones = {} end,
    ["no raids' table"] = function(p) p.zones = nil end,
    ["no teams' table"] = function(p) p.teams = nil end,
    ["a raid that is no table"] = function(p) p.zones[2] = 1 end,
    ["a raid twice"] = function(p) p.zones[2].id = 3001 end,
    ["a raid without id"] = function(p) p.zones[1].id = nil end,
    ["a raid without bosses"] = function(p) p.zones[2].bosses = {} end,
    ["a boss twice"] = function(p) p.zones[2].bosses[2] = 11 end,
    ["a boss that isn't a number"] = function(p) p.zones[2].bosses[2] = "12" end,
    ["no kills' table"] = function(p) p.zones[2].killed = nil end,
    ["a rank without its colour"] = function(p) p.zones[1].world = { 88 } end,
    ["a rank that isn't a number"] = function(p) p.zones[1].region = { "x", "rare" } end,
    ["a team that is no table"] = function(p) p.teams.noir = 1 end,
    ["a team without id"] = function(p) p.teams.noir.id = nil end,
    ["a team without raids' table"] = function(p) p.teams.noir.zones = nil end,
    ["a team's raid without its date"] = function(p) p.teams.noir.zones[3003].last = nil end,
    ["a team's raid without bosses"] = function(p) p.teams.noir.zones[3003].bosses = nil end,
    ["a team's boss that is no table"] = function(p) p.teams.noir.zones[3003].bosses[11] = true end,
    ["a kill that isn't a date"] = function(p) p.teams.noir.zones[3003].bosses[11].kill = true end,
    ["an attempt without its health"] = function(p) p.teams.noir.zones[3003].bosses[12].best = nil end,
    ["an attempt without its pulls"] = function(p) p.teams.noir.zones[3003].bosses[12].pulls = nil end,
    ["an attempt without its date"] = function(p) p.teams.noir.zones[3003].bosses[12].last = nil end,
}) do
    local p = copy(GOOD)
    spoil(p)
    eq(P.Check(p), false, "refused: " .. name)
end

eq(P.Zone(GOOD), 3003, "first shown: the raid of the newest team log")
eq(P.Zone(GOOD, 3001), 3001, "  else the one picked")
eq(P.Zone(GOOD, 4000), 3003, "  one picked that is gone: as if none")
local tie = copy(GOOD)
tie.teams = { noir = { id = 1, zones = { [3003] = { last = 5, bosses = {} }, [3001] = { last = 5, bosses = {} } } } }
eq(P.Zone(tie), 3001, "  the same date: the first raid")
tie.teams = {}
eq(P.Zone(tie), 3001, "  no log at all: the first raid")

local d = P.Build(GOOD)
eq(d.at .. " " .. d.zone, "5000 3003", "the date and the raid shown")
eq(#d.cards, 2, "a card per raid")
eq(d.cards[2].killed .. "/" .. d.cards[2].total, "3/4", "  the guild's kills")
check(d.cards[1].world[1] == 88 and d.cards[1].region[2] == "epic" and d.cards[1].server == nil, "  its ranks, one missing left out")
local order = {}
for i, r in ipairs(d.rows) do order[i] = r.guild and "guild" or r.team end
-- Two kills; then one kill, by the health left on the last boss tried (20, 40), one with nothing tried after them; then no log.
eq(table.concat(order, " "), "guild gris bleu noir orange mauve vert", "the guild, then the teams in order")
local bleu, orange = d.rows[3], d.rows[5]
eq(bleu.trying.boss, 14, "the boss pulled last, not the closest to dead nor the furthest in the raid's order")
eq(bleu.squares[3].state .. " " .. bleu.squares[1].state .. " " .. bleu.squares[1].kill, "tried killed 100", "a square per boss")
eq(orange.killed .. "/" .. orange.total, "1/4", "a kill of a boss this raid doesn't list isn't counted")
eq(orange.squares[2].state, "none", "  never tried")
check(orange.trying == nil and not orange.none, "  nothing tried")
local mauve = d.rows[6]
check(mauve.none and mauve.id == nil and #mauve.squares == 0, "no log: nothing drawn, never 0 out of 4")
eq(d.rows[1].squares[4].state .. " " .. d.rows[1].squares[1].state, "none killed", "the guild's squares")
check(d.rows[1].squares[1].kill == nil and d.rows[1].trying == nil, "  no date nor boss in progress for the guild")
d = P.Build(GOOD, 3001)
eq(d.rows[2].team .. " " .. tostring(d.rows[2].none), "gris false", "another raid: the team with a log first")
check(d.rows[3].none and d.rows[3].id == 3, "  one with a log elsewhere: none here, its page still known")

tie.teams = { noir = { id = 1, zones = { [3003] = { last = 5, bosses = {} } } } }
eq(P.Build(tie, 3003).rows[2].team, "noir", "a log with no kill nor attempt: still before the teams with none")

-- The names: both languages, the raids', and the pack's configuration covered.
eq(P.RaidName(3002, "fr") .. "/" .. P.RaidName(3002, "en"), "Sommet d’Hyjal/Hyjal Summit", "a raid's name")
eq(P.BossName(3349, "fr") .. "/" .. P.BossName(3349, "en"), "Le roi sauvage/The Wild King", "a boss's name")
check(P.RaidName(3004, "fr") == nil and P.BossName(1, "fr") == nil, "  one this version doesn't know: nil")
local f = assert(io.open("Tools/armory_pack.json", "rb"))
local config = f:read("*a")
f:close()
eq(tonumber(config:match('"warcraft_logs"%s*:%s*{%s*"guild"%s*:%s*(%d+)')), P.GUILD, "the guild is the builder's")
local n = 0
for id in config:match('"zones"%s*:%s*%[([^%]]*)%]'):gmatch("%d+") do
    n = n + 1
    check(P.RaidName(tonumber(id), "fr") ~= nil, "the builder's raid " .. id .. " has its name")
end
eq(n, 3, "  the three of them")
local count = 0
for _, b in pairs(PP.ProgressData.BOSSES) do
    count = count + 1
    check(type(b.en) == "string" and type(b.fr) == "string", "a name in each language")
end
eq(count, 23, "every boss of the three raids")
-- Against the client's tables, where they are saved.
local compared = 0
for lang, path in pairs({ en = "../References/Forever/db/", fr = "../References/Forever/db/frFR/" }) do
    local t = io.open(path .. "forever-dungeonencounter-1.60.1.71619.csv", "rb")
    if t then
        local text = t:read("*a")
        t:close()
        for id, b in pairs(PP.ProgressData.BOSSES) do
            local client = tostring(PP.ProgressData.CLIENT[id] or id)
            compared = compared + 1
            check(text:find("\n" .. b[lang] .. "," .. client .. ",", 1, true) or text:find('\n"' .. b[lang] .. '",' .. client .. ",", 1, true),
                "the client's own name: " .. b[lang])
        end
    end
end
check(compared == 46 or compared == 0, "both languages compared, or no table here (CI): " .. compared)

eq(P.GuildUrl(), "https://forever.warcraftlogs.com/guild/id/835737", "the guild's page")
eq(P.TeamUrl(3, 3003), "https://forever.warcraftlogs.com/guild/progress/3?zone=3003", "a team's, on a raid")

done("test_progress")
