-- Directory.lua (#18): the Annuaire's rules, on fixtures. Loaded pure: every
-- global forbidden, so a stray client call fails here.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PP = loadPure("Directory.lua")
local D = PP.Directory

local RANKS = { [0] = "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member", "Initiate" }
local n = 0
local function row(name, rankIndex, note, online, level, zone, profs)
    n = n + 1
    return { name = name, guid = "Player-1-" .. string.format("%08X", n), rank = RANKS[rankIndex],
             rankIndex = rankIndex, level = level or 60, class = "Guerrier", classToken = "WARRIOR",
             zone = zone or "Orgrimmar", note = note or "", online = online == true, profs = profs }
end

local ROWS = {
    row("Gm Boss", 0),
    row("Emma Sapin", 1, "Parse Orange", true),
    row("Olga Off", 2),
    row("Cora Lead", 3, "Parse Bleu"),
    row("Kira Orage", 4, "Parse Orange", true, 60, "Ashenvale"),
    row("Kira Bouclier", 4, "Main: Kira Orage"),
    row("Max Tilleul", 4, "parse orange"),
    row("Mila Sauge", 4, "Parse Orange", false, 60),
    row("Nox Sauge", 5, "Main: Mila Sauge", true, 59, "Orgrimmar"),
    row("Lou Sauge", 5, "main : mila  sauge", false, 30, nil, { { id = 202, name = "Ingénierie" } }),
    row("Sami Sorbet", 4, "Parse Mauve - Tank"),
    row("Bleu Only", 4, "Bleu"),
    row("Two Teams", 4, "Parse Orange/Bleu"),
    row("Vert Igo", 4, "Vertigo"),
    row("Dash Mauve", 4, "Parse Mauve\226\128\148Tank"),          -- an em dash
    row("Noir Atre", 4, "Noir\195\162tre"),                         -- "Noirâtre"
    row("Quin Ami", 5, "Parse Noir", true),
    row("Alt Missing", 5, "Main: Nobody Here"),
    row("Alt Partial", 5, "Main: Kira"),                            -- two Kiras
    row("Alt Self", 5, "Main: Alt Self"),
    row("Alt Extra", 5, "Alt de Personne Ici"),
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
eq(names(D.Team(model, "orange").leaders), "Emma Sapin", "Conclave + 'Parse Orange' leads Parse Orange")
eq(names(D.Team(model, "bleu").leaders), "Cora Lead", "Core Lead + 'Parse Bleu' leads Parse Bleu")
check(not names(model.sections.orange):find("Emma"), "a leader is not listed in the team's section")
eq(names(D.Team(model, "orange").raiders), "Kira Orage, Max Tilleul, Mila Sauge", "Parse Orange's raiders (3, without Emma)")

-- Members go to Amis whatever their note says.
check(names(model.sections.friends):find("Quin Ami", 1, true), "Member + 'Parse Noir' is under Amis")
eq(#model.sections.noir, 0, "nobody under Parse Noir")

-- Team words: whole words, exactly one team.
eq(person("Sami Sorbet").team, "mauve", "'Parse Mauve - Tank'")
eq(person("Dash Mauve").team, "mauve", "an em dash separates words")
eq(person("Bleu Only").team, "bleu", "a standalone colour")
eq(person("Max Tilleul").team, "orange", "lower case")
eq(names(model.sections.noteam), "Noir Atre, Two Teams, Vert Igo", "two teams, 'Vertigo', 'Noirâtre' -> no team")
eq(D.TeamOf("\194\171 Parse Gris \194\187"), "gris", "guillemets separate words")
eq(D.TeamOf("Parse Orange, Parse Orange"), "orange", "the same team twice is one team")
-- #146: Parse Vert, the seventh core. `vert` named Parse Orange from #37 to
-- #146 (Orange's former name); it names Parse Vert now.
eq(D.TeamOf("Parse Vert"), "vert", "'Parse Vert' names Parse Vert (#146), no longer Parse Orange")
eq(D.TeamOf("Parse Vert - Orange"), nil, "  'Parse Vert - Orange': two teams now, none")
eq(D.TeamOf("Parse Orange (ex-Vert)"), nil, "  'Parse Orange (ex-Vert)': two teams too")
eq(D.TeamOf("Parse Vert/Bleu"), nil, "  'Parse Vert/Bleu': none")
eq(D.TeamOf("Orangeade"), nil, "'Orangeade' names no team")
eq(table.concat(D.LinkOf("Alt de Rex Parse Vert").words, " "), "rex",
   "  `vert` is skipped in a link, as a team word")
eq(D.TeamOf(""), nil, "an empty note names no team")

-- Alt links: resolved before ranks.
local mila = person("Mila Sauge")
eq(#mila.alts, 2, "Mila Sauge has two alts")
eq(mila.alts[1].name, "Lou Sauge", "alts by name; 'main : mila  sauge' links (case, spaces)")
eq(mila.alts[2].name, "Nox Sauge", "Nox Sauge is Mila's alt even with the rank Member")
eq(#person("Kira Orage").alts, 1, "Kira Bouclier is Kira Orage's alt")
eq(#person("\195\137lo\195\175se \195\137t\195\169").alts, 1, "a lower-case accented main name links (É/é)")
check(not mila.alts[1].linkGuess, "  a whole name in 'Main:' is no guess")
local unlinked = {}
for _, p in ipairs(model.sections.unlinked) do unlinked[p.main.name] = p.unlinked end
eq(unlinked["Alt Missing"], "missing", "a main not in the guild")
eq(unlinked["Alt Partial"], "ambiguous", "a first name two characters have")
eq(unlinked["Alt Extra"], "missing", "'Alt de' naming no one")
eq(unlinked["Alt Self"], "self", "a link to oneself")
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
-- The guild in numbers (the footer, the minimap tooltip), whatever the
-- filters: a raider played on its alt, a friend, a leader, a character whose
-- note names no one, with an alt of its own.
do
    local s = D.Stats(D.Build({ row("Stat Raid", 4, "Parse Orange", false), row("Stat Alt", 5, "Main: Stat Raid", true),
        row("Stat Seul", 5, "", false), row("Stat Chef", 1, "", true),
        row("Stat Perdu", 5, "Main: Nulle Part", false), row("Stat Suite", 5, "Main: Stat Perdu", false) }))
    eq(string.format("%d chars, %d mains, %d alts, %d to link, %d online", s.chars, s.mains, s.alts, s.unlinked, s.online),
        "6 chars, 3 mains, 2 alts, 1 to link, 2 online", "Stats: characters, mains, alts, to link, players online")
end
eq(D.RoleOf("C\195\180re Lead", 3), nil, "  but accents count: 'C\195\180re Lead' is no leader rank (Codex, #21)")
eq(D.RoleOf("\195\137LITE", 3), nil, "  an accented capital is lowered, never folded")
eq(names(model.sections.unknown), "Init Iate", "an unmapped rank -> Rangs non reconnus")

-- Text helpers.
eq(D.Lower("\195\137L\195\143SE \197\146"), "\195\169l\195\175se \197\147", "É Ï Œ lower-cased")
eq(D.Lower("\195\151"), "\195\151", "× is left alone")
eq(D.Fold("\195\137lo\195\175se \197\146uvre \195\167a \195\159"), "eloise oeuvre ca ss", "accents dropped for matching")
eq(D.Fold("\195\151"), "\195\151", "  × left alone")

--------------------------------------------------------------------------------
-- Notes as members write them (the owner, 2026-12-02: "wing it" until the
-- officers have tools): "Alt de", a first name or a surname, the start of
-- one, a note that is only a name; accents never count. All names invented.
--------------------------------------------------------------------------------
eq(D.LinkOf("Alt de Orval").how, "of", "'Alt de X'")
eq(D.LinkOf("alt of Rex").how, "of", "'Alt of X'")
eq(D.LinkOf("Alt d\226\128\153Ombre").words[1], "ombre", "'Alt d\226\128\153X' (a typographic apostrophe)")
eq(D.LinkOf("Reroll de Rex").how, "of", "'Reroll de X'")
eq(D.LinkOf("Alt Rex").how, "loose", "'Alt X': loose")
eq(D.LinkOf("Rex - alch").words[1], "rex", "a note that is a name: loose, the name first")
eq(D.LinkOf("The Ventebrune").words[1], "ventebrune", "  an article skipped")
eq(D.LinkOf("Parse Orange"), nil, "a team note is no link")
eq(D.LinkOf("Parse Orange/Bleu"), nil, "  nor a note of two teams' words")
eq(D.LinkOf("Parse Mauve - Zorbak"), nil, "  a team note naming someone stays a team note (a main's)")
local teamMain = D.Build({ row("Zorbak Sable", 5), row("Team Main", 4, "Parse Mauve - Zorbak") })
eq(names(teamMain.sections.mauve), "Team Main", "  and it stays a team note (a main's): no link to Zorbak")
eq(D.LinkOf(""), nil, "nor an empty note")

local fuzzy = D.Build({
    row("Orvalix Tonnerre", 4, "Parse Gris", false, 60),        -- mains
    row("Lucinda Sombrelune", 4, "Parse Bleu", false, 60),
    row("Lucinda Brise", 5, "", false, 40),
    row("Zorbak Sable", 5, "", false, 60),
    row("Karuzi Vent", 5, "", false, 46),
    row("Hugo Ventebrune", 4, "Parse Noir", false, 60),
    row("Serge Torchonov", 5, "", false, 60),
    row("\195\137lodie Fr\195\170ne", 5, "", false, 60),     -- "Élodie Frêne"
    row("Gus Grand", 4, "Parse Orange", false, 60),
    row("Ana Lune", 5, "", false, 60),
    row("Bea Soleil", 5, "Ana", false, 30),                       -- and Ana's note names Bea: below
    row("Lina Brumeval", 5, "Alt de Orval", true, 25),             -- alts
    row("Ondine Clair", 5, "Alt de Lucinda S", true, 25),
    row("Paul Caillou", 5, "The Ventebrune", false, 27),
    row("Roc Pierrot", 5, "Zorbak - alch", false, 41),
    row("Napo Lin", 5, "Torchonov", false, 41),
    row("Draku Memo", 5, "Karuzi", true, 46),
    row("Gael Roux", 5, "Dorvin", false, 23),                      -- a name from elsewhere
    row("Eli Accent", 5, "alt de elodie", false, 20),
    row("Petit Gus", 6, "", false, 20),
    row("Gus Bis", 4, "Petit", false, 60),                        -- a Raider naming an Initiate
    row("Chain Alt", 5, "Main: Lina Brumeval", false, 10),           -- an alt of an alt
    row("Amie Tout", 5, "Ami de Karuzi", false, 30),              -- not a link
    row("Two Teams Too", 5, "Parse Orange/Bleu", false, 30),
    row("Healix Bob", 5, "", false, 60),
    row("Role Note", 5, "Heal", false, 60),                      -- a role, not a name
})
local function fperson(name)
    for _, list in pairs(fuzzy.sections) do
        for _, p in ipairs(list) do if p.main.name == name then return p end end
    end
end
local function mainOfAlt(name)
    for guid, p in pairs(fuzzy.personOf) do
        if p.main.name ~= name then
            for _, c in ipairs(p.alts) do if c.name == name then return p.main.name, c end end
        end
    end
end
eq(mainOfAlt("Lina Brumeval"), "Orvalix Tonnerre", "'Alt de Orval': the start of a first name")
eq(mainOfAlt("Ondine Clair"), "Lucinda Sombrelune", "'Alt de Lucinda S': a first name and the start of the surname")
eq(mainOfAlt("Paul Caillou"), "Hugo Ventebrune", "'The Ventebrune': a surname alone")
eq(mainOfAlt("Roc Pierrot"), "Zorbak Sable", "'Zorbak - alch': a first name, then other words")
eq(mainOfAlt("Napo Lin"), "Serge Torchonov", "'Torchonov': a note that is a surname")
eq(mainOfAlt("Draku Memo"), "Karuzi Vent", "'Karuzi': a note that is a first name")
eq(mainOfAlt("Eli Accent"), "\195\137lodie Fr\195\170ne", "'alt de elodie' finds \195\137lodie: accents don't count")
local _, abby = mainOfAlt("Lina Brumeval")
check(abby.linkGuess, "a first name alone is a guess")
check(fperson("Gael Roux") and not fperson("Gael Roux").unlinked, "'Dorvin' names nobody here: only a note, nothing to relink")
eq(mainOfAlt("Petit Gus"), "Gus Bis", "a Raider's note naming an Initiate: the Initiate is the alt")
eq(mainOfAlt("Chain Alt"), "Orvalix Tonnerre", "a link to an alt goes on to its main")
local _, chained = mainOfAlt("Chain Alt")
check(chained.linkGuess, "  as a guess")
check(fperson("Amie Tout") and not fperson("Amie Tout").unlinked and mainOfAlt("Amie Tout") == nil,
    "'Ami de Karuzi': the name doesn't lead, no link")
check(mainOfAlt("Two Teams Too") == nil, "team words are never names")
check(mainOfAlt("Role Note") == nil and mainOfAlt("Healix Bob") == nil,
    "'Heal' alone never matches the start of 'Healix': only 'Alt de' and 'Main:' do")
eq(mainOfAlt("Bea Soleil"), "Ana Lune", "Bea's note names Ana: Bea is Ana's alt")
-- Two characters naming each other: the one that leads is the main.
local pair = D.Build({ row("Ana Lune", 5, "Bea", false, 60), row("Bea Soleil", 5, "Ana", false, 30) })
local ana = pair.sections.friends[1]
eq(ana.main.name .. ">" .. (ana.alts[1] and ana.alts[1].name or ""), "Ana Lune>Bea Soleil",
    "two notes naming each other: the higher level is the main")
-- An explicit link still fails loudly; a loose one never does.
local loud = D.Build({ row("Kim One", 5), row("Kim Two", 5), row("Alt Kim", 5, "Alt de Kim"), row("Loose Kim", 5, "Kim") })
local why = {}
for _, p in ipairs(loud.sections.unlinked) do why[p.main.name] = p.unlinked end
eq(why["Alt Kim"], "ambiguous", "'Alt de Kim', two Kims: to relink")
eq(why["Loose Kim"], nil, "'Kim', two Kims: only a note")
-- A whole name first, the holder's own included (Codex, #21): a surname
-- that starts another's never steals the link.
local whole = D.Build({ row("Mila Sauge", 5, "Main: Mila Sauge"), row("Mila Saugeline", 5) })
local wholeWhy = {}
for _, p in ipairs(whole.sections.unlinked or {}) do wholeWhy[p.main.name] = p.unlinked end
eq(wholeWhy["Mila Sauge"], "self", "'Main: Mila Sauge' by Mila Sauge, beside Mila Saugeline: a self-link")
local named = D.Build({ row("Mila Sauge", 4, "Parse Orange"), row("Mila Saugeline", 5), row("Nox Exact", 5, "Main: Mila Sauge") })
local nox = named.personOf[named.sections.orange[1].main.guid]
eq(nox.main.name .. ">" .. (nox.alts[1] and nox.alts[1].name or ""), "Mila Sauge>Nox Exact",
    "'Main: Mila Sauge' by another, beside Mila Saugeline: Mila Sauge, not ambiguous")
check(not nox.alts[1].linkGuess, "  a whole name: no guess")
-- A surname that is a team word (Codex, #38): "Main: Mila Orange" names Mila
-- Orange by her whole name, not every Mila; a trailing team label is still
-- dropped ("Alt de Rex Parse Vert" names Rex).
local teamSur = D.Build({ row("Mila Orange", 5), row("Mila Sauge", 5), row("Alt Orange", 5, "Main: Mila Orange"),
                          row("Rex Tilleul", 5), row("Alt Rex", 5, "Alt de Rex Parse Vert") })
local function mainOf(model, name)
    for _, list in pairs(model.sections) do
        for _, p in ipairs(list) do
            for _, a in ipairs(p.alts or {}) do if a.name == name then return p.main.name end end
            if p.main.name == name then return p.unlinked and ("unlinked: " .. p.unlinked) or "a main" end
        end
    end
end
eq(mainOf(teamSur, "Alt Orange"), "Mila Orange", "'Main: Mila Orange': her whole name, beside Mila Sauge")
eq(mainOf(teamSur, "Alt Rex"), "Rex Tilleul", "  a trailing team label still dropped")
local selfSur = D.Build({ row("Mila Orange", 5, "Main: Mila Orange"), row("Mila Sauge", 5) })
eq(mainOf(selfSur, "Mila Orange"), "unlinked: self", "  written by Mila Orange herself: a self-link, not Mila Sauge")
-- A name that is only a team word, and a note that is only a whole name with
-- one (Codex, #38): links, as before the rename; "Orange", "Parse Orange"
-- and "Orange - Tank" stay team notes.
local shortSur = D.Build({ row("Rex Orange", 5), row("Alt Short", 5, "Alt de Orange"), row("Bare Name", 5, "Rex Orange"),
                           row("Team Plain", 4, "Orange"), row("Team Full", 4, "Parse Orange"),
                           row("Team Tank", 4, "Orange - Tank") })
eq(mainOf(shortSur, "Alt Short"), "Rex Orange", "'Alt de Orange': Rex Orange, the one surnamed Orange")
eq(mainOf(shortSur, "Bare Name"), "Rex Orange", "a note that is only 'Rex Orange': a link to him, not a team")
eq(names(shortSur.sections.orange), "Team Full, Team Plain, Team Tank",
   "  'Orange', 'Parse Orange', 'Orange - Tank': team notes, no link")
-- A raider whose note is "Rex Orange" names a lower rank: Rex is his alt,
-- and the note gives him no team.
local raidSur = D.Build({ row("Rex Orange", 5), row("Raid Lead", 4, "Rex Orange") })
eq(mainOf(raidSur, "Rex Orange"), "Raid Lead", "a raider's 'Rex Orange' note: Rex Orange is his alt")
eq(names(raidSur.sections.noteam), "Raid Lead", "  and the note puts him in no team")
local leadSur = D.Build({ row("Rex Orange", 5), row("Lead Name", 1, "Rex Orange") })
eq(#leadSur.teams.orange.leaders, 0, "  a leader's 'Rex Orange' note: he leads no team")

-- The contract (Codex, #38, two plan rounds): every word but `orange` reads
-- as v1.0.0 read it (`vert` now naming Parse Vert, #146); `orange` is a team
-- word only in a "Parse Orange" label, or in a loose note with none of
-- v1.0.0's team words whose first two words aren't a member's whole name.
-- Everyone is a raider of the same level unless said.
local function where(model, name)
    for key, list in pairs(model.sections) do
        for _, p in ipairs(list) do
            if p.main.name == name then return p.unlinked and ("unlinked: " .. p.unlinked) or key end
            for _, a in ipairs(p.alts or {}) do if a.name == name then return "alt of " .. p.main.name end end
        end
    end
end
local function case(rows, holder, expected, label)
    eq(where(D.Build(rows), holder), expected, label)
end
local function ava(note) return row("Ava Ash", 4, note) end
local function r(name, note) return row(name, 4, note) end
-- Explicit links: v1.0.0's lookup, `orange` a name word.
case({ r("Orange Tilleul"), ava("Alt de Orange T") }, "Ava Ash", "alt of Orange Tilleul",
     "'Alt de Orange T': a first name and a surname's start (Codex, #38)")
case({ r("Tilleul Sable"), ava("Alt de Orange Tilleul") }, "Ava Ash", "unlinked: missing",
     "'Alt de Orange Tilleul' with only Tilleul Sable: missing, as in v1.0.0")
case({ r("Rex Oak"), ava("Alt de Rex Orange") }, "Ava Ash", "alt of Rex Oak", "'Alt de Rex Orange': Rex by first name")
case({ r("Vertigo Sable"), r("Rex Oak"), ava("Main: Parse Vert Rex") }, "Ava Ash", "alt of Rex Oak",
     "'Main: Parse Vert Rex': `vert` skipped, as in v1.0.0, not a prefix of Vertigo")
local guessed = D.Build({ r("Rex Oak"), ava("Main: Rex Oak Parse Vert") })
eq(where(guessed, "Ava Ash"), "alt of Rex Oak", "'Main: Rex Oak Parse Vert': Rex Oak")
check(not guessed.personOf[guessed.sections.noteam[1].main.guid].alts[1].linkGuess, "  a whole name: no guess")
local labelLink = D.LinkOf("Main: Rex - Parse Orange")
eq(table.concat(labelLink.words, " "), "rex orange", "'Main: Rex - Parse Orange': its words as v1.0.0's")
eq(D.NoteTeam("Main: Rex - Parse Orange", true), "orange", "  and its label gives Parse Orange")
-- Loose notes with `orange`: a whole name links, else a team note.
case({ r("Rex Orange"), ava("Rex Orange heal") }, "Ava Ash", "alt of Rex Orange", "'Rex Orange heal': a whole name, then a word")
case({ r("Rex Oak"), ava("Rex Orange") }, "Ava Ash", "orange", "'Rex Orange' with only Rex Oak: Parse Orange (accepted)")
case({ r("Rex Oak"), ava("Alt Rex Orange") }, "Ava Ash", "orange", "'Alt Rex Orange' with only Rex Oak: Parse Orange too")
case({ r("Rex Orange"), r("R\195\169x Orange"), ava("Rex Orange") }, "Ava Ash", "noteam",
     "'Rex Orange' beside Rex and R\195\169x Orange: ambiguous, a name: no link, no team")
case({ r("Rex Orange", "Rex Orange"), r("Rex Oak") }, "Rex Orange", "noteam", "'Rex Orange' by Rex Orange: himself, no team")
case({ r("Orange"), ava("Orange") }, "Ava Ash", "alt of Orange", "'Orange' and a member named just Orange: a link")
case({ r("Rex Oak"), ava("Rex Orange Bleu Noir") }, "Ava Ash", "alt of Rex Oak",
     "two of v1.0.0's teams cancel out: v1.0.0's lookup, Rex by first name")
-- The "Parse Orange" label: a team, never a link.
case({ r("Orange Tank"), ava("Parse Orange - Tank") }, "Ava Ash", "orange", "'Parse Orange - Tank' beside Orange Tank: the team")
case({ r("Orange Tank"), ava("Parse\226\128\148Orange - Tank") }, "Ava Ash", "orange", "  'Parse\226\128\148Orange': the label too")
case({ r("Orange Tank"), ava("Orange - Tank") }, "Ava Ash", "alt of Orange Tank", "'Orange - Tank' beside Orange Tank: a link")
case({ r("Orange Tank"), ava("Orange Tank - Parse") }, "Ava Ash", "alt of Orange Tank", "  'Orange Tank - Parse': no label")
case({ r("Orange Tank"), ava("Parse de Orange Tank") }, "Ava Ash", "alt of Orange Tank", "  'Parse de Orange Tank': no label")
case({ r("Rex Oak"), ava("Orange - Tank") }, "Ava Ash", "orange", "'Orange - Tank' without Orange Tank: the team")
case({ r("Rex Oak"), ava("Rex \226\128\148 Parse Orange") }, "Ava Ash", "orange", "'Rex \226\128\148 Parse Orange': the label (accepted)")
case({ r("Rex Oak"), ava("Parse Orange/Bleu") }, "Ava Ash", "noteam", "'Parse Orange/Bleu': two teams, no link")
-- v1.0.0's teams decide where they are.
case({ r("Mila Sauge"), ava("Mila Orange Bleu") }, "Ava Ash", "bleu", "'Mila Orange Bleu': Parse Bleu, as in v1.0.0")
case({ r("Rex Oak"), ava("Orange/Bleu Rex") }, "Ava Ash", "bleu", "'Orange/Bleu Rex': Parse Bleu, no link")
eq(D.TeamOf("Orange/Bleu Rex"), nil, "  where TeamOf alone sees two teams")
case({ ava("Vert/Orange") }, "Ava Ash", "noteam", "'Vert/Orange': two teams since #146, none")
-- The roster's path (NoteTeam, Codex on #115): a note of team words alone
-- with two teams is none, a new word among them or not.
case({ r("Rex Oak"), ava("Orange/Bleu") }, "Ava Ash", "noteam", "  'Orange/Bleu': none")
case({ r("Rex Oak"), ava("Bleu - Orange") }, "Ava Ash", "noteam", "  'Bleu - Orange': none")
case({ r("Rex Oak"), ava("Bleu Bleu") }, "Ava Ash", "bleu", "  one team twice: the team")
eq(D.NoteTeam("Orange", true), nil, "  'Orange' read as a member's name: no team, as v1.0.0 read it")
eq(D.NoteTeam("Orange/Bleu", true), "bleu", "  a name's note keeps v1.0.0's reading")
-- Parse Rouge (#114) merged into Parse Vert (#159): `rouge` is an ordinary
-- word again. A note still saying Rouge names no team until an officer
-- changes it (the owner's call), never Vert.
eq(D.TEAM.rouge, nil, "Parse Rouge is gone (#159)")
eq(D.TeamOf("Parse Rouge"), nil, "  'Parse Rouge' names no team")
eq(D.TeamOf("rouge"), nil, "  nor 'rouge'")
case({ r("Rex Oak"), ava("Rouge") }, "Ava Ash", "noteam", "  a raider's note 'Rouge': without a team, not Vert")
case({ r("Rex Oak"), ava("Parse Rouge - Tank") }, "Ava Ash", "noteam", "  'Parse Rouge - Tank': without a team")
case({ r("Rex Oak"), ava("Rouge/Bleu") }, "Ava Ash", "bleu", "  'Rouge/Bleu': Bleu alone now")
case({ r("Rex Rouge"), ava("Rex Rouge") }, "Ava Ash", "alt of Rex Rouge", "  'Rex Rouge' beside Rex Rouge: a link, as ever")
-- A retired word still keeps a note from being a guessed link (Codex on
-- #160): beside a Rex Rouge, "Parse Rouge - Tank" or "Rouge" is an old team
-- note, not his alt; only a whole name links.
case({ r("Rex Rouge", "Bleu"), ava("Parse Rouge - Tank") }, "Ava Ash", "noteam",
     "  'Parse Rouge - Tank' beside Rex Rouge: without a team, not his alt")
case({ r("Rex Rouge", "Bleu"), ava("Rouge") }, "Ava Ash", "noteam", "  'Rouge' beside Rex Rouge: not his alt by surname")
case({ r("Rex Rouge", "Bleu"), ava("Rouge - Tank") }, "Ava Ash", "noteam", "  'Rouge - Tank' beside Rex Rouge: the same")
case({ r("Rouge Tank", "Bleu"), ava("Rouge - Tank") }, "Ava Ash", "alt of Rouge Tank", "  'Rouge - Tank' beside Rouge Tank: a whole name, a link")
eq(D.LinkOf("Parse Rouge - Tank"), nil, "  a 'Parse Rouge' label is no link")
for _, s in ipairs(D.SECTIONS) do check(s ~= "rouge", "  no Parse Rouge section") end
-- Parse Vert (#146): `vert` was one of v1.0.0's team words, so it reads as
-- `bleu` does, not as the new word `orange`.
case({ r("Rex Oak"), ava("Parse Vert") }, "Ava Ash", "vert", "'Parse Vert' in the roster: Parse Vert (#146)")
case({ r("Rex Oak"), ava("Vert - Heal") }, "Ava Ash", "vert", "  'Vert - Heal': the team")
case({ r("Rex Vert"), ava("Rex Vert") }, "Ava Ash", "vert",
     "  'Rex Vert' beside Rex Vert: the team, as v1.0.0 read `vert` (unlike 'Rex Orange')")
eq(D.NoteTeam("Vert", true), "vert", "  read as a member's name too: v1.0.0's team word")
case({ r("Mila Sauge"), ava("Mila Vert Bleu") }, "Ava Ash", "alt of Mila Sauge",
     "  'Mila Vert Bleu': two of v1.0.0's teams cancel out, v1.0.0's lookup: Mila")
eq(D.SECTIONS[7], "vert", "  its section last of the teams, after Parse Noir")
eq(#D.TEAMS, 6, "  six teams (Parse Rouge merged into it, #159)")
-- Gris, Orange, Bleu and Mauve in Warcraft Logs' parse colours (the owner, #114).
local function hex(c) return string.format("%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5),
                                           math.floor(c[3] * 255 + 0.5)) end
eq(hex(D.SECTION_COLORS.gris) .. " " .. hex(D.SECTION_COLORS.orange) .. " " .. hex(D.SECTION_COLORS.bleu) .. " "
   .. hex(D.SECTION_COLORS.mauve), "666666 ff8000 0070ff a335ee", "Gris, Orange, Bleu, Mauve: the parse colours")
eq(hex(D.SECTION_COLORS.vert), "1eff00", "  Vert too, the parse green (#146)")
local gris, noir = D.SECTION_COLORS.gris, D.SECTION_COLORS.noir
check(gris[1] - noir[1] > 0.15 and gris[2] - noir[2] > 0.15, "  Noir darker than the parse grey, apart from it")
-- Cycles break on the settled team, in either order.
for _, order in ipairs({ { 1, 2 }, { 2, 1 } }) do
    local rows = { r("Zane Oak", "Main: Rex Orange"), r("Rex Orange", "Main: Zane Oak") }
    case({ rows[order[1]], rows[order[2]] }, "Zane Oak", "alt of Rex Orange",
         "an explicit 'Main: Rex Orange' gives no team: Rex leads, by name (order " .. order[1] .. ")")
end
local bleuCycle = D.Build({ r("Zane Oak", "Main: Rex Orange - Parse Bleu"), r("Rex Orange", "Main: Zane Oak") })
eq(where(bleuCycle, "Rex Orange"), "alt of Zane Oak", "  with 'Parse Bleu' too: Zane has a team and leads")
eq(where(bleuCycle, "Zane Oak"), "bleu", "  in Parse Bleu")
case({ r("Zane Oak", "Rex Orange"), r("Rex Orange", "Zane Oak") }, "Zane Oak", "alt of Rex Orange",
     "bare notes naming each other: Rex leads, by name (Codex, #38)")
eq(mainOf(shortSur, "Team Tank"), "a main", "  'Orange - Tank' doesn't link to Rex Orange")

--------------------------------------------------------------------------------
-- The list
--------------------------------------------------------------------------------

local function kinds(items)
    local out = {}
    for _, it in ipairs(items) do
        if it.kind == "header" then out[#out + 1] = "#" .. it.key
        elseif it.kind == "person" then out[#out + 1] = it.person.main.name
        elseif it.kind == "char" then out[#out + 1] = "=" .. it.char.name
        else out[#out + 1] = "  " .. it.char.name end
    end
    return table.concat(out, "|")
end
local function header(items, k)
    for _, it in ipairs(items) do if it.kind == "header" and it.key == k then return it end end
end

local closed = D.Flatten(model, {})
eq(kinds(closed), "#direction|#gris|#orange|#bleu|#mauve|#noir|#vert|#noteam|#friends|#unknown|#unlinked",
    "every header, closed; the optional ones because they have someone")
local orange = header(closed, "orange")
eq(orange.online .. "/" .. orange.total, "2/3", "Parse Orange: Kira online, Mila online through Nox, Max offline")
local emptyNoir = header(closed, "noir")
eq(emptyNoir.total, 0, "an empty team still has its header")

local open = D.Flatten(model, { expanded = { orange = true } })
eq(kinds(open):match("#orange|([^#]*)#"), "Kira Orage|Max Tilleul|Mila Sauge|  Nox Sauge|",
    "one row per main, alts folded but the one played now, nested")
for _, it in ipairs(open) do
    if it.kind == "person" and it.person.main.name == "Mila Sauge" then
        eq(it.active and it.active.name, "Nox Sauge", "offline main + online alt: shown through Nox")
        eq(it.alts, 1, "  the chevron folds one alt: Lou (Nox is in the nest)")
        eq(it.open, false, "  folded")
    end
end

local unfolded = D.Flatten(model, { expanded = { orange = true }, open = { [mila.guid] = true } })
check(kinds(unfolded):find("Mila Sauge|  Nox Sauge|  Lou Sauge", 1, true),
    "an opened person: the alt played now first, then the others")
local nNox = 0
for _, it in ipairs(unfolded) do if it.char and it.char.name == "Nox Sauge" then nNox = nNox + 1 end end
eq(nNox, 1, "  Nox once")

-- Search: main or alt; an alt reveals itself under its main and opens the section.
local found = D.Flatten(model, { search = "nox" })
eq(kinds(found), "#orange|Mila Sauge|  Nox Sauge", "searching an alt shows it under its main, alone")
eq(kinds(D.Flatten(model, { search = "MILA" })), "#orange|Mila Sauge|  Nox Sauge",
    "searching a main, any case: the main, and where she plays")
eq(kinds(D.Flatten(model, { search = "lou" })), "#orange|Mila Sauge|  Nox Sauge|  Lou Sauge",
    "searching an offline alt: under its main, after the alt played now")
eq(kinds(D.Flatten(model, { search = "nobody at all" })), "", "no match, no header")
-- A profession: folded like names (accents, case); an alt that has it under
-- its main; one row per character with the mains unticked.
eq(kinds(D.Flatten(model, { search = "INGENIER" })), "#orange|Mila Sauge|  Nox Sauge|  Lou Sauge",
    "searching a profession: the alt that has it, under its main")
eq(kinds(D.Flatten(model, { search = "ingé", mains = false })), "#orange|=Lou Sauge", "  the mains unticked: that character")
eq(kinds(D.Flatten(model, { search = "ingé", online = true })), "", "  filtered out: no match")

-- Professions in a steady order, whatever the club's: crafting, then
-- gathering, then by name (folded).
local function profsOf(list)
    local r = row("Prof Test", 5, "", true, 60, nil, list)
    local out = {}
    for _, pr in ipairs(D.Build({ r }).personOf[r.guid].main.profs) do out[#out + 1] = pr.name end
    return table.concat(out, ",")
end
eq(profsOf({ { id = 182, name = "Herboristerie" }, { id = 171, name = "Alchimie" } }), "Alchimie,Herboristerie",
    "professions: crafting before gathering")
eq(profsOf({ { id = 197, name = "Couture" }, { id = 333, name = "Enchantement" } }), "Couture,Enchantement",
    "  two crafts: by name")
eq(profsOf({ { id = 393, name = "Dépeçage" }, { id = 186, name = "Minage" } }), "Dépeçage,Minage",
    "  two gatherings: by name")
eq(profsOf({ { id = 164, name = "Forge" }, { id = 171, name = "Élixirs" } }), "Élixirs,Forge",
    "  accents folded (any client language's names)")
eq(profsOf({ { id = 186, name = "Minage" }, { id = 164, name = "Forge" } }), "Forge,Minage",
    "  Mining after Blacksmithing")

-- Online filter: persons with a character online; the counts don't move.
local onl = D.Flatten(model, { online = true, expanded = { orange = true } })
eq(kinds(onl):match("#orange|([^#]*)#"), "Kira Orage|Mila Sauge|  Nox Sauge|", "online only: Mila stays through Nox")
for _, it in ipairs(onl) do
    if it.kind == "person" and it.person.main.name == "Mila Sauge" then
        eq(it.alts, 1, "  a chevron all the same: Lou, offline")
    end
end
local onlOpen = D.Flatten(model, { online = true, expanded = { orange = true }, open = { [mila.guid] = true } })
eq(kinds(onlOpen):match("#orange|([^#]*)#"), "Kira Orage|Mila Sauge|  Nox Sauge|  Lou Sauge|",
    "  unfolded: Lou too, the filter picks persons, not a family's alts")
-- The main of a person listed through its alt: its name finds the person,
-- though the main itself is offline. Not with one row per character.
eq(kinds(D.Flatten(model, { online = true, search = "mila" })), "#orange|Mila Sauge|  Nox Sauge",
    "online only, searching an offline main shown through its alt: found")
eq(kinds(D.Flatten(model, { online = true, search = "mila", mains = false })), "",
    "  one row per character: Mila has no row, no match")
eq(kinds(D.Flatten(model, { online = true, cap = true, search = "mila" })), "",
    "  nobody of hers passing: no match")
-- An online alt the level filter drops isn't in the nest.
local capped = D.Flatten(model, { cap = true, expanded = { orange = true } })
check(kinds(capped):find("Mila Sauge", 1, true) and not kinds(capped):find("Nox Sauge", 1, true),
    "level 60 only: Mila (60) listed, Nox (59) online but out of her nest")
local onlOrange = header(onl, "orange")
eq(onlOrange.online .. "/" .. onlOrange.total, "2/3", "the online filter doesn't change the counts")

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
eq(kinds(D.Flatten(b, { cap = true, search = "lev main", expanded = {} }, 60)), "#gris|Lev Main|  Lev Alt",
    "a search finds a 59 main shown through its 60 alt (its row is listed)")
eq(kinds(D.Flatten(model, { cap = true, search = "lys" }, 60)), "", "a filtered-out alt never reveals itself")

-- "Mon niveau" (#170): the character online now, not its person's others.
local n1 = lvlModel(60, false, 30, true)                           -- offline 60 main, online 30 alt
local function near(m, lo, hi, extra)
    local st = { near = { lo, hi }, expanded = { gris = true } }
    for k, v in pairs(extra or {}) do st[k] = v end
    return D.Flatten(m, st, 60)
end
eq(kinds(near(n1, 26, 36)):match("#gris|([^#]*)#"), "Lev Main|  Lev Alt|", "near 31: a 60 main whose 30 alt is online")
eq(kinds(near(n1, 26, 36, { mains = false })):match("#gris|([^#]*)#"), "=Lev Alt|", "  one row per character: the alt alone")
eq(kinds(near(n1, 30, 30)):match("#gris|([^#]*)#"), "Lev Main|  Lev Alt|", "  both ends count")
eq(kinds(near(n1, 31, 41)):match("#gris|([^#]*)#"), "", "  a level under: nobody")
eq(kinds(near(n1, 19, 29)):match("#gris|([^#]*)#"), "", "  a level over: nobody")
eq(kinds(near(n1, 55, 60)):match("#gris|([^#]*)#"), "", "near 60: the 60 main is offline, nobody")
eq(kinds(near(n1, 26, 36, { cap = true })):match("#gris|([^#]*)#"), "", "with level 60 only: nobody is both")
-- Who the row's menu acts on: a character the filter let through (Codex on #313).
local function targetOf(m, lo, hi)
    for _, it in ipairs(near(m, lo, hi)) do if it.kind == "person" then return it.target and it.target.name end end
end
eq(targetOf(n1, 26, 36), "Lev Alt", "  the menu's target: the alt, its main offline")
eq(targetOf(lvlModel(60, true, 30, true), 26, 36), "Lev Alt", "  the main online too, out of range: still the alt")
eq(targetOf(lvlModel(32, true, 30, true), 26, 36), "Lev Main", "  both in range: the main")
local two = D.Build({ row("Lev Main", 4, "Parse Gris", false, 60), row("Abe Haut", 5, "Main: Lev Main", true, 58),
                      row("Zed Bas", 5, "Main: Lev Main", true, 30) })
eq(targetOf(two, 26, 36), "Zed Bas", "  two alts online: the one in range, not the first by name")
for _, it in ipairs(D.Flatten(n1, { online = true, expanded = { gris = true } }, 60)) do
    if it.kind == "person" then check(it.target == nil and it.active ~= nil, "  another filter: the active alt, no target of its own") end
end
local nh = header(near(n1, 26, 36), "gris")
eq(nh.online .. "/" .. nh.total, "1/1", "  the header counts who is in the range")

-- "Afficher les mains" unticked: one row per character, by name, in its
-- person's section; the filters and the search pick characters, not persons.
local flat = D.Flatten(model, { mains = false, expanded = { orange = true } })
eq(kinds(flat):match("#orange|([^#]*)#"), "=Kira Bouclier|=Kira Orage|=Lou Sauge|=Max Tilleul|=Mila Sauge|=Nox Sauge|",
    "one row per character, by name")
eq(kinds(D.Flatten(model, { mains = false, online = true, expanded = { orange = true } })):match("#orange|([^#]*)#"),
    "=Kira Orage|=Nox Sauge|", "  online only: the characters online, Nox without Mila")
eq(kinds(D.Flatten(model, { mains = false, search = "nox" })), "#orange|=Nox Sauge", "  a search: the character alone")
eq(kinds(D.Flatten(b, { mains = false, cap = true, expanded = { gris = true } }, 60)):match("#gris|([^#]*)#"), "=Lev Alt|",
    "  the level filter: the 60 alt without its 59 main")
local firstChar
for _, it in ipairs(flat) do if it.kind == "char" then firstChar = it break end end
eq(firstChar and firstChar.section, "orange", "  each row knows its section")

--------------------------------------------------------------------------------
-- The sort (#43): a column and a direction, inside each section; the
-- Direction keeps its rank order; ties by name; alts under their main.
--------------------------------------------------------------------------------

local function unmapped(r, rank, index) r.rank, r.rankIndex = rank, index return r end
local srt = D.Build({
    row("Zoe Lys", 1, "", false, 30),
    row("Bob Mare", 2, "", false, 60),
    row("Ivo Brume", 4, "Parse Gris", false, 45, "\195\137clat"),      -- "Éclat"
    row("Ada Cendre", 4, "Parse Gris", false, 60, "Feralas"),
    row("Ugo Ravel", 4, "Parse Gris", false, 60, ""),                    -- no zone
    row("Eli Faune", 4, "Parse Gris", false, 52, "Winterspring"),
    row("Eli Givre", 5, "Main: Eli Faune", true, 30, "Durotar"),
    row("Eli Jonc", 4, "Main: Eli Faune", true, 40, "Azshara"),          -- an alt at a higher rank
    row("Eli Houx", 5, "Main: Eli Faune", false, 58, "Feralas"),
    row("Eli Arum", 5, "Main: Eli Faune", false, 20, "Feralas"),
    unmapped(row("Rex Pin", 6, "", false, 10), "Initiate", 6),
    unmapped(row("Lea Pin", 6, "", false, 20), "Recrue", 7),
})
local eli = srt.sections.gris[2]
eq(eli.main.name, "Eli Faune", "the sort's model: Eli is a person in Parse Gris")
local function section(items, k)
    local out, inside = {}, false
    for _, it in ipairs(items) do
        if it.kind == "header" then inside = it.key == k
        elseif inside then out[#out + 1] = it end
    end
    return kinds(out)
end
local function sorted(by, desc, extra)
    local st = { expanded = { direction = true, gris = true, unknown = true }, sort = by and { by = by, desc = desc } }
    for k, v in pairs(extra or {}) do st[k] = v end
    return D.Flatten(srt, st)
end

eq(section(sorted(nil), "gris"), "Ada Cendre|Eli Faune|  Eli Givre|  Eli Jonc|Ivo Brume|Ugo Ravel",
    "no sort: by name, the alts played now by name")
eq(section(sorted("level", true), "gris"), "Ada Cendre|Ugo Ravel|Eli Faune|  Eli Jonc|  Eli Givre|Ivo Brume",
    "level, highest first: by the main's level, ties by name, the alts played now by level")
eq(section(sorted("level", false), "gris"), "Ivo Brume|Eli Faune|  Eli Givre|  Eli Jonc|Ada Cendre|Ugo Ravel",
    "level, lowest first: ties still A to Z")
eq(section(sorted("level", true, { open = { [eli.guid] = true } }), "gris"),
    "Ada Cendre|Ugo Ravel|Eli Faune|  Eli Jonc|  Eli Givre|  Eli Houx|  Eli Arum|Ivo Brume",
    "  unfolded: the alts played now first, then the others, each by level")
eq(section(sorted("name", true), "gris"), "Ugo Ravel|Ivo Brume|Eli Faune|  Eli Jonc|  Eli Givre|Ada Cendre",
    "name, Z to A: the alts too")
eq(section(sorted("zone", false), "gris"), "Eli Faune|  Eli Jonc|  Eli Givre|Ivo Brume|Ada Cendre|Ugo Ravel",
    "zone, A to Z: a person by the alt it plays now (Durotar, not Winterspring), accents folded "
    .. "(Éclat before Feralas), no zone last")
eq(section(sorted("zone", true), "gris"), "Ada Cendre|Ivo Brume|Eli Faune|  Eli Givre|  Eli Jonc|Ugo Ravel",
    "zone, Z to A: no zone still last")
eq(section(sorted("rank", true), "gris"), "Ada Cendre|Eli Faune|  Eli Givre|  Eli Jonc|Ivo Brume|Ugo Ravel",
    "rank: one rank in a team, so by name; alts by name (an alt shows no rank)")
eq(section(sorted("rank", true), "unknown"), "Rex Pin|Lea Pin", "rank, highest first: the lower rank index first")
eq(section(sorted("rank", false), "unknown"), "Lea Pin|Rex Pin", "  reversed")
eq(section(sorted(nil), "unknown"), "Lea Pin|Rex Pin", "  without a sort: by name")
eq(section(sorted("level", true), "direction"), "Zoe Lys|Bob Mare", "the Direction keeps its rank order: by level")
eq(section(sorted("name", false), "direction"), "Zoe Lys|Bob Mare", "  by name")
eq(section(sorted("bogus", true), "gris"), section(sorted(nil), "gris"), "an unknown column: the default order")
-- The zone a person's rows show: an offline main played through an alt the
-- level filter drops shows none (Codex, #44).
local hidden = D.Build({
    row("Ora Vent", 4, "Parse Gris", false, 60, "Winterspring"),
    row("Ora Plume", 5, "Main: Ora Vent", true, 30, "Azshara"),
    row("Pia Roc", 4, "Parse Gris", false, 60, "Feralas"),
})
local function zoneSorted(st)
    st.expanded, st.sort = { gris = true }, { by = "zone", desc = false }
    return section(D.Flatten(hidden, st, 60), "gris")
end
eq(zoneSorted({}), "Ora Vent|  Ora Plume|Pia Roc", "zone: the alt played now, in the nest, gives the zone")
eq(zoneSorted({ cap = true }), "Pia Roc|Ora Vent", "  that alt filtered out: no zone shown, so last")

-- One row per character: each sorted on its own, the Direction by name as before.
eq(section(sorted("level", true, { mains = false }), "gris"),
    "=Ada Cendre|=Ugo Ravel|=Eli Houx|=Eli Faune|=Ivo Brume|=Eli Jonc|=Eli Givre|=Eli Arum",
    "one row per character, by level: each character's own")
eq(section(sorted("rank", true, { mains = false }), "gris"),
    "=Ada Cendre|=Eli Faune|=Eli Jonc|=Ivo Brume|=Ugo Ravel|=Eli Arum|=Eli Givre|=Eli Houx",
    "  by rank: each character's own rank, then the name")
eq(section(sorted("level", true, { mains = false }), "direction"), "=Bob Mare|=Zoe Lys",
    "  the Direction ignores the sort there too")

-- Names that fold alike keep one order whatever order the client listed
-- them in (#89: a model outlives the read that built it): then by GUID.
-- Alts, a section, the Direction.
local rosa = row("Rosa Pin", 4, "Parse Orange")
local elise1, elise2 = row("\195\137lise Roy", 5, "Main: Rosa Pin"), row("Elise Roy", 5, "Main: Rosa Pin")
local ana1, ana2 = row("Ana Vif", 4, "Parse Bleu"), row("ana vif", 4, "Parse Bleu")
local theo1, theo2 = row("Th\195\169o Lune", 2), row("Theo Lune", 2)
eq(D.Key(elise1.name), D.Key(elise2.name), "(the two alts' names fold alike)")
local function order(rows)
    local model = D.Build(rows)
    local out = {}
    for _, c in ipairs(model.personOf[rosa.guid].alts) do out[#out + 1] = c.guid end
    for _, s in ipairs({ "bleu", "direction" }) do
        for _, p in ipairs(model.sections[s]) do out[#out + 1] = p.guid end
    end
    return table.concat(out, " ")
end
eq(order({ rosa, elise1, elise2, ana1, ana2, theo1, theo2 }), order({ theo2, theo1, ana2, ana1, elise2, elise1, rosa }),
    "names that fold alike: one order, whatever the client's")

-- Patch (#89): presence on the model's characters, a main's or an alt's;
-- one the model doesn't hold says so (Roster builds it again).
local patched = D.Build({ rosa, elise1 })
check(D.Patch(patched, { { guid = elise1.guid, online = true, zone = "Tanaris" } }), "Patch: an alt's presence")
local pe = patched.personOf[elise1.guid].alts[1]
check(pe.online == true and pe.zone == "Tanaris", "  online, in its zone")
check(D.Patch(patched, { { guid = rosa.guid, online = true, zone = "Gadgetzan" } })
    and patched.personOf[rosa.guid].main.zone == "Gadgetzan", "  a main's")
check(not D.Patch(patched, { { guid = elise2.guid, online = true, zone = "" } }), "  one it doesn't hold: false")

--------------------------------------------------------------------------------
-- The addon's households (#5, docs/ALTS.md section 3): locked before the
-- notes, the person's section and rank from its highest-ranked character,
-- listed in each team one of its characters names. Without links, today's
-- rules (every test above).
--------------------------------------------------------------------------------

local function H(main, ...) return { main = main.guid, members = (function(...)
    local out = {}
    for _, c in ipairs({ ... }) do out[#out + 1] = c.guid end
    table.sort(out)
    return out
end)(...) } end
local function links(list, isolated) return { list = list, isolated = isolated or {} } end

-- An officer and its Bleu raider, the officer the display main.
local off = row("Odile Brune", 2, "")
local offAlt = row("Oscar Brune", 4, "Parse Bleu")
local other = row("Paul Gris", 4, "Parse Bleu")
local m1 = D.Build({ off, offAlt, other }, links({ H(off, off, offAlt) }))
local p1 = m1.personOf[off.guid]
eq(m1.personOf[offAlt.guid], p1, "a household: one person")
eq(p1.main.guid, off.guid, "  its display main")
eq(p1.alts[1].guid, offAlt.guid, "  the other its alt")
eq(p1.alts[1].linkSource, "addon", "  linked by the addon")
eq(p1.alts[1].linkGuess, false, "  never a guess")
eq(p1.lead.guid, off.guid, "  its lead, the highest rank")
eq(p1.leads, nil, "an officer without a team leads none")
local inDirection = false
for _, p in ipairs(m1.sections.direction) do if p == p1 then inDirection = true end end
check(inDirection, "  in the Direction (the lead's role)")
local inBleu = false
for _, p in ipairs(m1.teams.bleu.raiders) do if p == p1 then inBleu = true end end
check(inBleu, "  and a raider of Parse Bleu, through its Bleu raider (a player in two places)")
eq(p1.teamChar.bleu.guid, offAlt.guid, "  that raider is the team's character")
eq(#m1.teams.bleu.leaders, 0, "  never a leader of Bleu: a raider's team implies no leadership")
eq(m1.charOf[offAlt.guid].role, "raider", "each character keeps its own role")
local m1b = D.Build({ off, offAlt }, links({ H(offAlt, off, offAlt) }))
eq(m1b.personOf[off.guid].main.guid, offAlt.guid, "the officer's raider chosen as display main")
eq(m1b.personOf[off.guid].leads, nil, "  still leads nothing: leadership only from a leader's own note")
eq(#m1b.teams.bleu.leaders, 0, "  never a leader of Bleu")

-- A raider whose display main is a Member bank alt.
local rd = row("Rémi Lac", 4, "Parse Mauve")
local bank = row("Banque Lac", 5, "")
local m2 = D.Build({ rd, bank }, links({ H(bank, rd, bank) }))
local p2 = m2.personOf[rd.guid]
eq(p2.main.guid, bank.guid, "a raider's household with a bank alt as display main")
eq(p2.lead.guid, rd.guid, "  the lead, the raider")
eq(p2.team, "mauve", "  its team, the raider's")
local inMauve = false
for _, p in ipairs(m2.sections.mauve) do if p == p2 then inMauve = true end end
check(inMauve, "  listed in Parse Mauve, never in the friends")
eq(#m2.sections.friends, 0, "  the bank alt's rank moves nothing")
eq(p2.teamChar.mauve.guid, rd.guid, "  Mauve's character is the raider")

-- Two teams in one household: a core lead of Orange, a raider of Bleu.
local cl = row("Clara Nord", 3, "Parse Orange")
local clr = row("Clément Nord", 4, "Parse Bleu")
local m3 = D.Build({ cl, clr }, links({ H(clr, cl, clr) }))
local p3 = m3.personOf[cl.guid]
eq(p3.main.guid, clr.guid, "two teams: the display main chosen, the raider")
eq(p3.leads, "orange", "  it leads Orange, the lead's own")
check(m3.teams.orange.leaders[1] == p3, "  Orange's leaders")
check(m3.teams.bleu.raiders[1] == p3, "  Bleu's raiders")
eq(m3.charOf[cl.guid].leads, "orange", "  the lead character's own leadership")
eq(m3.charOf[clr.guid].leads, nil, "  never the raider's")
-- Two core leads in one household, each its own team.
local la, lb = row("Lise Haut", 3, "Parse Orange"), row("Lou Haut", 3, "Parse Mauve")
local m4 = D.Build({ la, lb }, links({ H(la, la, lb) }))
eq(m4.charOf[la.guid].leads, "orange", "two core leads: each leads its own team")
eq(m4.charOf[lb.guid].leads, "mauve", "  the other's")
check(m4.teams.orange.leaders[1] and m4.teams.mauve.leaders[1], "  listed as a leader of both")

-- Locked: notes never move a household's characters (F5).
local x1 = row("Xavier Mont", 4, "Main: Paula Sud")       -- its own note names someone else
local x2 = row("Xena Mont", 4, "Parse Gris")
local paula = row("Paula Sud", 4, "Parse Gris")
local noteAlt = row("Yves Mont", 5, "Main: Xavier Mont")   -- an unlocked note naming a locked alt
local m5 = D.Build({ x1, x2, paula, noteAlt }, links({ H(x2, x1, x2) }))
eq(m5.personOf[x1.guid], m5.personOf[x2.guid], "a locked character's own note links nothing")
check(m5.personOf[paula.guid] ~= m5.personOf[x1.guid], "  Paula stays apart")
eq(m5.personOf[noteAlt.guid], m5.personOf[x2.guid], "a note naming a locked alt links to its household")
eq(m5.personOf[noteAlt.guid].main.guid, x2.guid, "  under the household's main")
-- A loose note that would make a locked character an alt: nothing.
local boss = row("Zoé Chef", 1, "Xena Mont")              -- loose, ranks higher than Xena
local m6 = D.Build({ x1, x2, boss }, links({ H(x2, x1, x2) }))
check(m6.personOf[boss.guid] ~= m6.personOf[x2.guid], "a loose note never makes a locked character an alt")
eq(#m6.personOf[x2.guid].alts, 1, "  the household unchanged")
local loner = row("Zed Bas", 5, "")
local x1b = row("Xavier Mont", 4, "Zed Bas")              -- a locked character's loose note
local m6b = D.Build({ x1b, x2, loner }, links({ H(x2, x1b, x2) }))
check(m6b.personOf[loner.guid] ~= m6b.personOf[x2.guid], "a locked character's loose note joins no one to its household")
local low = row("Zack Bas", 5, "Xena Mont")               -- loose, ranks lower: its alt
local m7 = D.Build({ x1, x2, low }, links({ H(x2, x1, x2) }))
eq(m7.personOf[low.guid], m7.personOf[x2.guid], "a lower rank's loose note joins the household")

-- Isolated ("Pas à moi"): no note joins it, on this client.
local mine1 = row("Ugo Rive", 4, "Parse Noir")
local notMine = row("Ulla Rive", 5, "Main: Ugo Rive")
local namesMe = row("Ursa Pic", 5, "Main: Ulla Rive")
local m8 = D.Build({ mine1, notMine, namesMe }, links({}, { [notMine.guid] = true }))
check(m8.personOf[notMine.guid] ~= m8.personOf[mine1.guid], "an excluded character's own note joins nothing")
check(m8.personOf[namesMe.guid] ~= m8.personOf[notMine.guid], "  nor does a note naming it")
local m9 = D.Build({ mine1, notMine })
eq(m9.personOf[notMine.guid], m9.personOf[mine1.guid], "  without links, its note links as before")

-- A household missing from the roster, or down to one there: ignored.
local m10 = D.Build({ off, other }, links({ H(off, off, offAlt) }))
eq(m10.personOf[off.guid].household, nil, "a household with one character on the roster: no household")
-- The Direction's order by the lead's rank.
local dm = row("Dora Mainbas", 5, "")
local dl = row("Dora Haute", 0, "")
local m11 = D.Build({ dm, dl, off }, links({ H(dm, dm, dl) }))
eq(m11.sections.direction[1].lead.guid, dl.guid, "the Direction's order: by the lead's rank, not the display main's")

done("test_directory")
