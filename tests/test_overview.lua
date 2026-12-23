-- Overview.lua (#294): the Aperçu's counting rules, and that every number
-- opens exactly as many rows. Loaded pure: no client call.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PP = loadPure("Directory.lua", "Overview.lua")
local D, O = PP.Directory, PP.Overview

local RANKS = { [0] = "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member", "Initiate" }
local rows, guid, n = {}, {}, 0
local function add(name, rankIndex, note, class, level, online, profs)
    n = n + 1
    guid[name] = string.format("Player-1-%08X", n)
    local list
    for _, id in ipairs(profs or {}) do list = list or {}; list[#list + 1] = { id = id, name = "Prof" .. id } end
    rows[n] = { name = name, guid = guid[name], rank = RANKS[rankIndex], rankIndex = rankIndex, level = level,
                class = class, classToken = class, zone = "", note = note or "", online = online == true, profs = list }
end
add("Aube Dor", 1, "Parse Orange", "PRIEST", 60, false, { 171, 182 })          -- a leader of Orange
add("Brume Fer", 4, "Parse Orange", "WARRIOR", 60, true)
add("Brume Lait", 5, "Main: Brume Fer", "MAGE", 30, false, { 197 })              -- an alt by its note
add("Cime Roc", 4, "Parse Bleu", "WARRIOR", 58)                                  -- a household: two teams
add("Cime Eau", 4, "Parse Orange", "SHAMAN", 60, true, { 171 })
add("Dune Sel", 5, "", nil, 40)                                                  -- no class read
add("Ebene Nuit", 5, "", "ROGUE", nil)                                           -- no level read
add("Foin Sec", 5, "Main: Personne Ici", "HUNTER", 60, true, { 171 })          -- unlinked
add("Foin Vert", 5, "Main: Foin Sec", "DRUID", 20, false, { 186 })               -- a note's alt under it
add("Gel Blanc", 4, "Parse Vert", "PALADIN", 60)                                 -- a household, twice in one team
add("Gel Noir", 4, "Parse Vert", "WARLOCK", 60)
local links = { list = { { members = { guid["Cime Roc"], guid["Cime Eau"] }, main = guid["Cime Roc"] },
                         { members = { guid["Gel Blanc"], guid["Gel Noir"] }, main = guid["Gel Noir"] } }, isolated = {} }
local model = D.Build(rows, links)
local d = O.Build(model, 60)

eq(d.guild.players, 7 - 1 + 0, "players: one a person, the unlinked and the alts left out")
eq(d.guild.classes.WARRIOR, 2, "a class counts mains: Brume and Cime")
eq(d.guild.classes.MAGE, 0, "  not an alt's class")
eq(d.guild.classes.SHAMAN, 0, "  nor a household's other character")
eq(d.guild.classes.HUNTER, 0, "  nor an unlinked character's; a class at zero is there")
eq(d.guild.unknown, 1, "a class the roster didn't give: in the total, in no class")
eq(d.unlinked, 1, "the unlinked are told")
eq(d.max, 2, "the largest class")
eq(d.teams.orange.players, 3, "Orange: its leader, its raider, the household's character")
eq(d.teams.orange.classes.SHAMAN, 1, "  by the character that is in it, not the main")
eq(d.teams.orange.classes.PRIEST, 1, "  a leader counts")
eq(d.teams.bleu.classes.WARRIOR, 1, "  the same player in Bleu too, by the other one")
eq(d.teams.vert.players, 1, "two of a household's characters in one team: one player")
eq(d.teams.noir.players, 0, "a team without anyone")
eq(d.online, 2, "online: a main, or an alt (Cime); not the unlinked")
eq(d.capped, 3, "at the cap: mains only")
eq(d.average, 56, "the average of the known levels: (60 + 60 + 58 + 40 + 60) / 5, rounded")
eq(d.profs[171], 3, "a profession counts characters, an unlinked one too")
eq(d.profs[197], 1, "  an alt")
eq(d.profs[186], 1, "  an unlinked one's alt")
eq(d.profs[164], 0, "  none: zero")
eq(d.profNames[171], "Prof171", "  the roster's own name for it")
eq(d.known .. "/" .. d.chars, "5/11", "how many characters show one")

-- Every number is the size of its set, and the rows the list then shows,
-- whatever the saved filters and closed sections.
local function listed(what)
    local who = O.Who(model, what)
    local chars, headers = 0, 0
    for _, it in ipairs(D.Flatten(model, { who = who, mains = false, expanded = {}, sort = D.DEFAULT_SORT }, 60)) do
        if it.kind == "header" then
            headers = headers + 1
            check(it.passive and it.open, "  its headers passive and open")
        else
            eq(it.kind, "char", "  one row a character")
            check(who[it.char.guid], "  only those asked for")
            chars = chars + 1
        end
    end
    return chars, headers
end
local function same(count, what, name)
    local _, size = O.Who(model, what)
    eq(size, count, name .. ": the set")
    eq((listed(what)), count, name .. ": the rows")
end
same(d.guild.players, {}, "every player")
for _, token in ipairs(O.CLASSES) do
    same(d.guild.classes[token], { class = token }, token)
    for _, t in ipairs(D.TEAMS) do
        same(d.teams[t.key].classes[token], { class = token, team = t.key }, token .. " in " .. t.key)
    end
end
for _, t in ipairs(D.TEAMS) do same(d.teams[t.key].players, { team = t.key }, t.key) end
for _, id in ipairs(O.PROFS) do same(d.profs[id], { prof = id }, "profession " .. id) end
-- At the cap only: the table and its lists; the summary and the professions stay.
local c = O.Build(model, 60, true)
eq(c.guild.players, 3, "at the cap only: the mains at 60")
eq(c.guild.players, c.capped, "  as many as the summary says")
eq(c.guild.classes.WARRIOR .. "/" .. c.max, "1/1", "  Cime Roc, 58, left out; the bars follow")
eq(c.teams.bleu.players .. "/" .. c.teams.orange.players, "0/3", "  a team by the character in it: Cime Eau, 60, stays in Orange")
eq(c.guild.classes.ROGUE, 0, "  a level the roster didn't give isn't the cap")
eq(c.average .. "/" .. c.online .. "/" .. c.profs[171], d.average .. "/" .. d.online .. "/" .. d.profs[171], "  the summary and the professions unchanged")
same(c.guild.players, { level = 60 }, "every player at the cap")
for _, token in ipairs(O.CLASSES) do
    same(c.guild.classes[token], { class = token, level = 60 }, token .. " at the cap")
    for _, t in ipairs(D.TEAMS) do
        same(c.teams[t.key].classes[token], { class = token, team = t.key, level = 60 }, token .. " at the cap in " .. t.key)
    end
end
for _, t in ipairs(D.TEAMS) do same(c.teams[t.key].players, { team = t.key, level = 60 }, t.key .. " at the cap") end
local _, headers = listed({ class = "PRIEST" })
eq(headers, 1, "no empty section in that list")

-- A search narrows it; by a name of someone else's, nothing.
local function found(text)
    local c = 0
    for _, it in ipairs(D.Flatten(model, { who = O.Who(model, { team = "orange" }), mains = false, search = text }, 60)) do
        if it.kind == "char" then c = c + 1 end
    end
    return c
end
eq(found("cime"), 1, "searched: Cime Eau alone, not the main who isn't in the team")
eq(found("gel"), 0, "  nobody of another team")

-- Nobody to average, nobody at all.
local none = O.Build(D.Build({}), 60)
eq(none.average, nil, "no level known: no average")
eq(none.guild.players .. "/" .. none.max .. "/" .. none.chars, "0/0/0", "an empty guild")
local odd = O.Build(D.Build({ { name = "Hors Liste", guid = "Player-1-0000FFFF", rank = "Member", rankIndex = 5, level = 60,
    class = "?", classToken = "DEATHKNIGHT", zone = "", note = "" } }), 60)
eq(odd.guild.unknown .. "/" .. odd.guild.players, "1/1", "a class that isn't one of the nine: in the total only")
eq(select(2, O.Who(nil, {})), 0, "no model: nobody")

done("test_overview")
