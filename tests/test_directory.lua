-- Directory.lua (#18): the Annuaire's rules, on fixtures. Loaded pure: every
-- global forbidden, so a stray client call fails here.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PP = loadPure("Directory.lua")
local D = PP.Directory

local RANKS = { [0] = "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member", "Initiate" }
local n = 0
local function row(name, rankIndex, note, online, level, zone)
    n = n + 1
    return { name = name, guid = "Player-1-" .. string.format("%08X", n), rank = RANKS[rankIndex],
             rankIndex = rankIndex, level = level or 60, class = "Guerrier", classToken = "WARRIOR",
             zone = zone or "Orgrimmar", note = note or "", online = online == true }
end

local ROWS = {
    row("Gm Boss", 0),
    row("Emma Sapin", 1, "Parse Vert", true),
    row("Olga Off", 2),
    row("Cora Lead", 3, "Parse Bleu"),
    row("Kira Orage", 4, "Parse Vert", true, 60, "Ashenvale"),
    row("Kira Bouclier", 4, "Main: Kira Orage"),
    row("Max Tilleul", 4, "parse vert"),
    row("Mila Sauge", 4, "Parse Vert", false, 60),
    row("Nox Sauge", 5, "Main: Mila Sauge", true, 59, "Orgrimmar"),
    row("Lou Sauge", 5, "main : mila  sauge", false, 30),
    row("Sami Sorbet", 4, "Parse Mauve - Tank"),
    row("Bleu Only", 4, "Bleu"),
    row("Two Teams", 4, "Parse Vert/Bleu"),
    row("Vert Igo", 4, "Vertigo"),
    row("Dash Mauve", 4, "Parse Mauve\226\128\148Tank"),          -- an em dash
    row("Noir Atre", 4, "Noir\195\162tre"),                         -- "Noirâtre"
    row("Quin Ami", 5, "Parse Noir", true),
    row("Alt Missing", 5, "Main: Nobody Here"),
    row("Alt Partial", 5, "Main: Mila"),
    row("Alt Self", 5, "Main: Alt Self"),
    row("Alt Chain", 5, "Main: Nox Sauge"),
    row("Alt Extra", 5, "Main: Mila Sauge tank"),
    row("Init Iate", 6),
    row("\195\137lo\195\175se \195\137t\195\169", 4, "Parse Gris"),   -- "Éloïse Été"
    row("Alt Accent", 5, "Main: \195\169lo\195\175se \195\169t\195\169"), -- "éloïse été"
}
local model = D.Build(ROWS)

local function names(list)
    local out = {}
    for _, p in ipairs(list) do out[#out + 1] = p.main.name end
    return table.concat(out, ", ")
end
local function person(name)
    for _, list in pairs(model.sections) do
        for _, p in ipairs(list) do if p.main.name == name then return p end end
    end
end

-- Leaders: Direction, by rank. A team note makes a leader that team's leadership, not a raider.
eq(names(model.sections.direction), "Gm Boss, Emma Sapin, Olga Off, Cora Lead", "Direction, ordered by rank")
eq(names(D.Team(model, "vert").leaders), "Emma Sapin", "Conclave + 'Parse Vert' leads Parse Vert")
eq(names(D.Team(model, "bleu").leaders), "Cora Lead", "Core Lead + 'Parse Bleu' leads Parse Bleu")
check(not names(model.sections.vert):find("Emma"), "a leader is not listed in the team's section")
eq(names(D.Team(model, "vert").raiders), "Kira Orage, Max Tilleul, Mila Sauge", "Parse Vert's raiders (3, without Emma)")

-- Members go to Amis whatever their note says.
check(names(model.sections.friends):find("Quin Ami", 1, true), "Member + 'Parse Noir' is under Amis")
eq(#model.sections.noir, 0, "nobody under Parse Noir")

-- Team words: whole words, exactly one team.
eq(person("Sami Sorbet").team, "mauve", "'Parse Mauve - Tank'")
eq(person("Dash Mauve").team, "mauve", "an em dash separates words")
eq(person("Bleu Only").team, "bleu", "a standalone colour")
eq(person("Max Tilleul").team, "vert", "lower case")
eq(names(model.sections.noteam), "Noir Atre, Two Teams, Vert Igo", "two teams, 'Vertigo', 'Noirâtre' -> no team")
eq(D.TeamOf("\194\171 Parse Gris \194\187"), "gris", "guillemets separate words")
eq(D.TeamOf("Parse Vert, Parse Vert"), "vert", "the same team twice is one team")
eq(D.TeamOf(""), nil, "an empty note names no team")

-- Alt links: resolved before ranks, never guessed.
local mila = person("Mila Sauge")
eq(#mila.alts, 2, "Mila Sauge has two alts")
eq(mila.alts[1].name, "Lou Sauge", "alts by name; 'main : mila  sauge' links (case, spaces)")
eq(mila.alts[2].name, "Nox Sauge", "Nox Sauge is Mila's alt even with the rank Member")
eq(#person("Kira Orage").alts, 1, "Kira Bouclier is Kira Orage's alt")
eq(#person("\195\137lo\195\175se \195\137t\195\169").alts, 1, "a lower-case accented main name links (É/é)")
local unlinked = {}
for _, p in ipairs(model.sections.unlinked) do unlinked[p.main.name] = p.unlinked end
eq(unlinked["Alt Missing"], "missing", "a main not in the guild")
eq(unlinked["Alt Partial"], "missing", "a partial name is never guessed")
eq(unlinked["Alt Extra"], "missing", "the whole rest of the note is the name")
eq(unlinked["Alt Self"], "self", "a link to oneself")
eq(unlinked["Alt Chain"], "chain", "a link to an alt")
eq(D.MainName(model, mila.alts[2].guid), "Mila Sauge", "an alt's main, for the version list")
eq(D.MainName(model, mila.guid), nil, "a main has no main")
-- Two characters whose names only differ in case: ambiguous.
local amb = D.Build({ row("Dup Name", 5), row("dup name", 5), row("Alt Dup", 5, "Main: Dup Name") })
eq(amb.sections.unlinked[1].unlinked, "ambiguous", "a main name matching two characters")
local blank = D.Build({ row("Alt Blank", 5, "Main:"), row("Alt Spaces", 5, "main :   ") })
eq(blank.sections.unlinked[1].unlinked, "missing", "a blank 'Main:' names no one (Codex, #21)")
eq(blank.sections.unlinked[2].unlinked, "missing", "  nor does one with only spaces")

-- Ranks: rank 0 leads under any name; an unmapped rank is shown, not guessed.
eq(D.RoleOf("Le Chef", 0), "leader", "a renamed rank 0 still leads")
eq(D.RoleOf("  core   LEAD ", 3), "leader", "rank names: trimmed, spaces collapsed, any case")
eq(names(model.sections.unknown), "Init Iate", "an unmapped rank -> Rangs non reconnus")

-- Text helpers.
eq(D.Lower("\195\137L\195\143SE \197\146"), "\195\169l\195\175se \197\147", "É Ï Œ lower-cased")
eq(D.Lower("\195\151"), "\195\151", "× is left alone")

--------------------------------------------------------------------------------
-- The list
--------------------------------------------------------------------------------

local function kinds(items)
    local out = {}
    for _, it in ipairs(items) do
        if it.kind == "header" then out[#out + 1] = "#" .. it.key
        elseif it.kind == "person" then out[#out + 1] = it.person.main.name
        else out[#out + 1] = "  " .. it.char.name end
    end
    return table.concat(out, "|")
end
local function header(items, k)
    for _, it in ipairs(items) do if it.kind == "header" and it.key == k then return it end end
end

local closed = D.Flatten(model, {})
eq(kinds(closed), "#direction|#gris|#vert|#bleu|#mauve|#noir|#noteam|#friends|#unknown|#unlinked",
    "every header, closed; the optional ones because they have someone")
local vert = header(closed, "vert")
eq(vert.online .. "/" .. vert.total, "2/3", "Parse Vert: Kira online, Mila online through Nox, Max offline")
local emptyNoir = header(closed, "noir")
eq(emptyNoir.total, 0, "an empty team still has its header")

local open = D.Flatten(model, { expanded = { vert = true } })
eq(kinds(open):match("#vert|([^#]*)#"), "Kira Orage|Max Tilleul|Mila Sauge|", "one row per main, alts folded")
for _, it in ipairs(open) do
    if it.kind == "person" and it.person.main.name == "Mila Sauge" then
        eq(it.active and it.active.name, "Nox Sauge", "offline main + online alt: 'Sur Nox Sauge'")
        eq(it.alts, 2, "'2 alts'")
    end
end

local unfolded = D.Flatten(model, { expanded = { vert = true }, open = { [mila.guid] = true } })
check(kinds(unfolded):find("Mila Sauge|  Lou Sauge|  Nox Sauge", 1, true), "an opened person shows its alts")

-- Search: main or alt; an alt reveals itself under its main and opens the section.
local found = D.Flatten(model, { search = "nox" })
eq(kinds(found), "#vert|Mila Sauge|  Nox Sauge", "searching an alt shows it under its main, alone")
eq(kinds(D.Flatten(model, { search = "MILA" })), "#vert|Mila Sauge", "searching a main, any case")
eq(kinds(D.Flatten(model, { search = "nobody at all" })), "", "no match, no header")

-- Online filter: persons with a character online; the counts don't move.
local onl = D.Flatten(model, { online = true, expanded = { vert = true } })
eq(kinds(onl):match("#vert|([^#]*)#"), "Kira Orage|Mila Sauge|", "online only: Mila stays through Nox")
local onlVert = header(onl, "vert")
eq(onlVert.online .. "/" .. onlVert.total, "2/3", "the online filter doesn't change the counts")

-- The level filter (Codex, review round 2).
local function lvlModel(mainLevel, mainOnline, altLevel, altOnline)
    return D.Build({ row("Lev Main", 4, "Parse Gris", mainOnline, mainLevel),
                     row("Lev Alt", 5, "Main: Lev Main", altOnline, altLevel) })
end
local a = lvlModel(60, false, 59, true)                            -- offline 60 main, online 59 alt
local h = header(D.Flatten(a, { cap = true }, 60), "gris")
eq(h.online .. "/" .. h.total, "0/1", "level filter: offline 60 main + online 59 alt = 0/1")
eq(kinds(D.Flatten(a, { cap = true, online = true, expanded = { gris = true } }, 60)):match("#gris|([^#]*)#"), "",
    "both filters: that person is hidden")
local b = lvlModel(59, false, 60, true)                            -- offline 59 main, online 60 alt
local hb = header(D.Flatten(b, { cap = true }, 60), "gris")
eq(hb.online .. "/" .. hb.total, "1/1", "the reverse = 1/1")
local bItems = D.Flatten(b, { cap = true, expanded = { gris = true }, open = { [b.sections.gris[1].guid] = true } }, 60)
eq(kinds(bItems):match("#gris|([^#]*)#"), "Lev Main|  Lev Alt|", "the main row stays; the 60 alt is listed")
eq(kinds(D.Flatten(b, { cap = true, search = "lev main", expanded = {} }, 60)), "",
    "a search matches only characters that pass the filters")
eq(kinds(D.Flatten(model, { cap = true, search = "lys" }, 60)), "", "a filtered-out alt never reveals itself")

done("test_directory")
