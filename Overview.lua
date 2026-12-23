-- Overview.lua: the Aperçu's numbers (#294, docs/APERCU.md): players by class,
-- each team by class, professions by character, from Directory.Build's model.
-- Pure: no client call, loaded alone in tests.
--
-- A number on screen and the list its click opens can't disagree: both count
-- with eachPlayer and eachWithProf.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Directory = PP.Directory
local Overview = {}
PP.Overview = Overview

-- Forever's nine classes in the client's order (CLASS_SORT_ORDER,
-- Blizzard_FrameXMLBase/Camelot/Constants.lua).
Overview.CLASSES = { "WARRIOR", "PALADIN", "PRIEST", "SHAMAN", "DRUID", "ROGUE", "MAGE", "WARLOCK", "HUNTER" }
-- The primary professions by skill line: the crafts, then the gathering ones.
Overview.PROFS = { 171, 164, 333, 202, 165, 197, 182, 186, 393 }

local isClass = {}
for _, token in ipairs(Overview.CLASSES) do isClass[token] = true end

-- fn(character, person) for each player: the guild's by their main, without
-- the "unlinked" (a note naming a main nobody can be: maybe someone already
-- counted); a team's as the Équipes drawer lists them, by the character that
-- is in the team. `atLeast`: only the characters counted that are that level
-- or above (one whose level the roster didn't give is not).
local function eachPlayer(model, team, atLeast, each)
    local function fn(c, p)
        if not atLeast or (c.level or 0) >= atLeast then each(c, p) end
    end
    if team then
        local t = Directory.Team(model, team)
        for _, list in ipairs({ t.leaders, t.raiders }) do
            for _, p in ipairs(list) do fn(p.teamChar and p.teamChar[team] or p.main, p) end
        end
        return
    end
    for _, sk in ipairs(Directory.SECTIONS) do
        if sk ~= "unlinked" then
            for _, p in ipairs(model.sections[sk]) do fn(p.main, p) end
        end
    end
end

-- fn(character, its profession) for each character, alts and unlinked included.
local function eachWithProf(model, fn)
    for _, c in pairs(model.charOf) do
        for _, pr in ipairs(c.profs or {}) do fn(c, pr) end
    end
end

-- The characters a click shows: what = { class, team, prof, level }, each
-- optional (prof alone; none of them: every player; level: that one or above). A set of GUIDs, and its size.
function Overview.Who(model, what)
    local set, n = {}, 0
    if not model then return set, n end
    local function add(c)
        if not set[c.guid] then set[c.guid] = true; n = n + 1 end
    end
    if what.prof then
        eachWithProf(model, function(c, pr) if pr.id == what.prof then add(c) end end)
    else
        eachPlayer(model, what.team, what.level, function(c)
            if not what.class or c.classToken == what.class then add(c) end
        end)
    end
    return set, n
end

-- One place (the guild, or a team): its players, by class, and those whose
-- class the roster didn't give.
local function tally(model, team, atLeast)
    local t = { players = 0, unknown = 0, classes = {} }
    for _, token in ipairs(Overview.CLASSES) do t.classes[token] = 0 end
    eachPlayer(model, team, atLeast, function(c)
        t.players = t.players + 1
        if isClass[c.classToken or ""] then t.classes[c.classToken] = t.classes[c.classToken] + 1
        else t.unknown = t.unknown + 1 end
    end)
    return t
end

-- The Aperçu's numbers:
--   guild = { players, unknown, classes = { [token] = n } }, teams = { [key] = the same },
--   online (players with a character online), capped (mains at the cap),
--   average (the mains' known levels, rounded; nil without one),
--   unlinked (the players left out), max (the largest class),
--   profs = { [id] = characters }, profNames = { [id] = the roster's name },
--   known (characters showing a profession), chars (all of them).
-- `capOnly`: guild, teams and max count only the characters at the cap.
function Overview.Build(model, cap, capOnly)
    cap = cap or 60
    local d = { online = 0, capped = 0, max = 0, unlinked = #model.sections.unlinked,
                teams = {}, profs = {}, profNames = {}, known = 0, chars = 0 }
    local sum, levels = 0, 0
    eachPlayer(model, nil, nil, function(c, p)
        if c.online or #Directory.OnlineAlts(p) > 0 then d.online = d.online + 1 end
        local level = c.level or 0
        if level > 0 then sum, levels = sum + level, levels + 1 end
        if level >= cap then d.capped = d.capped + 1 end
    end)
    if levels > 0 then d.average = math.floor(sum / levels + 0.5) end
    local atLeast = capOnly and cap or nil
    d.guild = tally(model, nil, atLeast)
    for _, n in pairs(d.guild.classes) do d.max = math.max(d.max, n) end
    for _, t in ipairs(Directory.TEAMS) do d.teams[t.key] = tally(model, t.key, atLeast) end

    for _, id in ipairs(Overview.PROFS) do d.profs[id] = 0 end
    local shows = {}
    eachWithProf(model, function(c, pr)
        if d.profs[pr.id] then d.profs[pr.id] = d.profs[pr.id] + 1 end
        d.profNames[pr.id] = d.profNames[pr.id] or pr.name
        if not shows[c] then shows[c] = true; d.known = d.known + 1 end
    end)
    for _ in pairs(model.charOf) do d.chars = d.chars + 1 end
    return d
end

return Overview
