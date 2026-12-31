-- Directory.lua: the Annuaire's rules (#18): who is whose alt, who goes in
-- which section, and what the list shows for a search and filters. Pure: no
-- client call, loaded with every global forbidden in its tests. The roster
-- comes in as plain rows (Roster.lua reads it); the UI draws what Flatten
-- returns.
--
-- The guild's teams, colours and rank names are hardcoded here: permanent
-- data. Who is in which team is never hardcoded: it is read from the live
-- roster's public notes, so an officer moves someone by editing one note.
-- Notes are this prototype's source; officer-pushed data (#4) or Discord can
-- become a second input to TeamOf without touching the UI.

ParsePartout = ParsePartout or {}
local Directory = {}
ParsePartout.Directory = Directory

-- The guild's rank names (the guild's own data, the same on every client),
-- compared trimmed, spaces collapsed, case-insensitive, accents kept. Rank
-- index 0 is always the guild master, whatever its name.
-- The guild this addon is for: the directory, its tab and its messages work
-- only in it (owner, 2026-12-02). Guild names are unique region-wide and the
-- same text in every client (Compat's API.GuildKey).
Directory.GUILD_NAME = "Parse Partout"

Directory.RANKS = {
    ["guild master"] = "leader", ["conclave"] = "leader", ["officier"] = "leader", ["core lead"] = "leader",
    ["raider"] = "raider",
    ["member"] = "friend",
}

-- The six raid teams, in the guild's order (Parse Vert last, #146; Parse
-- Rouge, #114, merged into it, #159). `key` is the word a note names;
-- the displayed names ("Parse Orange") are Locale.lua's SECTION_<key>.
-- `color` tints a team's header bar; `text`, when given, is its name's colour
-- in a row, lighter than the offline grey (a dark grey reads as disabled).
-- Gris, Orange, Bleu, Mauve and Vert are Warcraft Logs' parse colours (#666666,
-- #ff8000, #0070ff, #a335ee, #1eff00: the guild's name and its teams come from them;
-- the owner, #114, #146). Noir is its Discord category's dot, near-black, so
-- it stays apart from the parse grey. In a row, Gris is WoW's
-- poor-item grey and Noir a bright silver, told apart at a glance (#117).
Directory.TEAMS = {
    { key = "gris",  color = { 102 / 255, 102 / 255, 102 / 255 }, text = { 157 / 255, 157 / 255, 157 / 255 } },   -- #666666; text #9d9d9d
    { key = "orange", color = { 1, 128 / 255, 0 } },                               -- #ff8000
    { key = "bleu",  color = { 0, 112 / 255, 1 }, text = { 0.40, 0.62, 1.00 } },   -- #0070ff
    { key = "mauve", color = { 163 / 255, 53 / 255, 238 / 255 } },              -- #a335ee
    { key = "noir",  color = { 0.17, 0.16, 0.19 }, text = { 0.88, 0.88, 0.96 } },   -- text: silver (#117)
    { key = "vert",  color = { 30 / 255, 1, 0 } },                                 -- #1eff00 (#146)
}
-- A word that names a team since v1.0.0 and was an ordinary word in it: Parse
-- Orange's (#37 renamed Parse Vert, 2026-12-02). `vert` was a team word in
-- v1.0.0, so Parse Vert's (#146) is not: from 2026-12-02 to #146 it named Parse
-- Orange, until every note said Orange.
Directory.NEW_TEAMS = { orange = true }
-- A new word whose team is gone: Parse Rouge's (#114), merged into Parse Vert
-- (#159). It names no team, so a note still saying Rouge leaves its raider
-- without one until an officer changes it (the owner, #159), never Vert. It
-- still reads as a new word for the links (Codex on #160): a "Parse Rouge"
-- label is no link, and a note with it links only by a whole name, so
-- "Rouge - Tank" is never a guess at a Rex Rouge.
Directory.RETIRED_TEAMS = { rouge = true }
local TEAM = {}
for _, t in ipairs(Directory.TEAMS) do TEAM[t.key] = t end
Directory.TEAM = TEAM
-- A note's word -> its team's key.
local TEAM_WORD = {}
for key in pairs(TEAM) do TEAM_WORD[key] = key end
-- A new word (orange, and the retired rouge) was an ordinary word before:
-- part of a member's name, maybe ("Rex Orange"). Notes are read as v1.0.0
-- read them, with LEGACY_WORD, v1.0.0's team words; a new word counts as a
-- team word only where NoteTeam says (Codex, #38), a retired one never.
local RENAMED = {}
for key in pairs(Directory.NEW_TEAMS) do RENAMED[key] = true end
for key in pairs(Directory.RETIRED_TEAMS) do RENAMED[key] = true end
local LEGACY_WORD = {}
for w, key in pairs(TEAM_WORD) do
    if not RENAMED[w] then LEGACY_WORD[w] = key end
end

-- The sections, in order. Optional ones show only when someone is in them.
Directory.SECTIONS = { "direction", "gris", "orange", "bleu", "mauve", "noir", "vert", "noteam", "friends",
                       "unknown", "unlinked" }
Directory.OPTIONAL = { noteam = true, unknown = true, unlinked = true }
Directory.SECTION_COLORS = {
    direction = { 0.90, 0.69, 0.23 }, friends = { 0.74, 0.56, 0.30 },
    noteam = { 0.55, 0.50, 0.45 }, unknown = { 0.55, 0.50, 0.45 }, unlinked = { 0.70, 0.30, 0.25 },
}
for _, t in ipairs(Directory.TEAMS) do Directory.SECTION_COLORS[t.key] = t.color end

--------------------------------------------------------------------------------
-- Text
--------------------------------------------------------------------------------

-- Lower case, with the Latin-1 capitals of UTF-8 too (É -> é, À -> à, Œ -> œ):
-- Lua 5.1's lower() only knows ASCII.
local function lower(s)
    s = s:lower():gsub("\195([\128-\158])", function(c)
        if c == "\151" then return nil end              -- × has no lower case
        return "\195" .. string.char(c:byte() + 32)
    end)
    return (s:gsub("\197\146", "\197\147"))
end
Directory.Lower = lower

-- Lower case without accents, for matching only (what is shown keeps them):
-- "Éloïse" and "eloise" are the same name. The Latin-1 letters of UTF-8 and
-- Œ; × and ÷ stay.
local FOLD = {}
do
    local function range(from, to, base)
        for b = from, to do FOLD["\195" .. string.char(b)] = base end
    end
    range(128, 133, "a") range(160, 165, "a")
    range(136, 139, "e") range(168, 171, "e")
    range(140, 143, "i") range(172, 175, "i")
    range(146, 150, "o") range(178, 182, "o")
    range(153, 156, "u") range(185, 188, "u")
    FOLD["\195\134"], FOLD["\195\166"] = "ae", "ae"
    FOLD["\195\135"], FOLD["\195\167"] = "c", "c"
    FOLD["\195\144"], FOLD["\195\176"] = "d", "d"
    FOLD["\195\145"], FOLD["\195\177"] = "n", "n"
    FOLD["\195\152"], FOLD["\195\184"] = "o", "o"
    FOLD["\195\157"], FOLD["\195\189"], FOLD["\195\191"] = "y", "y", "y"
    FOLD["\195\158"], FOLD["\195\190"] = "th", "th"
    FOLD["\195\159"] = "ss"
    FOLD["\197\146"], FOLD["\197\147"] = "oe", "oe"
end
local function fold(s)
    return (s:lower():gsub("[\195\197][\128-\191]", FOLD))
end
Directory.Fold = fold

local function collapse(s)
    return (s:gsub("%s+", " "):match("^ ?(.-) ?$"))
end
-- A name's matching key: no case, no accents, single spaces. Search, links
-- and sorting use it.
local function key(name) return fold(collapse(name)) end
Directory.Key = key

-- UTF-8 punctuation that separates words like ASCII punctuation does:
-- — – ‘ ’ “ ” … « » · and the no-break spaces.
local UTF8_PUNCT = {
    "\226\128\148", "\226\128\147", "\226\128\152", "\226\128\153", "\226\128\156", "\226\128\157",
    "\226\128\166", "\226\128\175", "\194\171", "\194\187", "\194\183", "\194\160",
}

-- A note's words, lower case, accents dropped. A word is a run of letters
-- and digits ("Noirâtre" is one word, "noiratre", so it never reads as
-- "noir"); an apostrophe splits ("d'Orval" is "d", "orval").
function Directory.Words(note)
    local s = fold(type(note) == "string" and note or "")
    for _, p in ipairs(UTF8_PUNCT) do s = s:gsub(p, " ") end
    s = s:gsub("[%p%c]", " ")
    local words = {}
    for w in s:gmatch("[%w\128-\255]+") do words[#words + 1] = w end
    return words
end

-- The team a note names: exactly one distinct team, else nil.
-- "Parse Orange", "parse orange", "Parse Mauve - Tank", "Bleu" name one;
-- "Orangeade" and "Parse Orange/Bleu" don't.
local function teamIn(words, map)
    local found
    for _, w in ipairs(words) do
        local key = map[w]
        if key then
            if found and found ~= key then return nil end
            found = key
        end
    end
    return found
end
function Directory.TeamOf(note)
    return teamIn(Directory.Words(note), TEAM_WORD)
end

-- Any of v1.0.0's team words, even two teams that cancel out.
local function hasLegacy(words)
    for _, w in ipairs(words) do if LEGACY_WORD[w] then return true end end
    return false
end
-- Any renamed team's new word.
local function hasRenamed(words)
    for _, w in ipairs(words) do if RENAMED[w] then return true end end
    return false
end
-- "Parse Orange": `parse` right before a new word (punctuation between
-- them splits nothing here: "Parse—Orange" counts, "Parse de Orange" not).
local function labelled(words)
    for i = 1, #words - 1 do
        if words[i] == "parse" and RENAMED[words[i + 1]] then return true end
    end
    return false
end

-- Words that are never a name in a link: the links' own words, articles,
-- v1.0.0's team words (a new word stays a possible name).
local SKIP = { main = true, alt = true, alts = true, reroll = true, the = true, le = true, la = true,
               les = true, of = true, de = true, d = true, du = true, parse = true }
for w in pairs(LEGACY_WORD) do SKIP[w] = true end
local ALT_WORD = { alt = true, reroll = true }
local GLUE = { of = true, de = true, d = true, du = true }

-- What a public note says about its character's main, or nil (no link, a
-- team note, an empty note). The owner's rule (2026-12-02): notes are
-- whatever members wrote, so the directory "wings it" until officers have
-- better tools.
--   { how = "main", words }   "Main: X" (a colon): this character is X's alt
--   { how = "of", words }     "Alt de X", "Alt of X", "Alt d'X", "Reroll de X": the same
--   { how = "loose", words }  "Alt X", "Alt: X", or a note that is only a
--                             name ("Karuzo", "Zorbak - alch"): maybe,
--                             the direction decided by rank
-- `words` are the note's words after the keyword, without the SKIP words;
-- the name is the first of them, maybe with the next (a surname).
-- `wholeOnly`: a loose note with a new team word and none of v1.0.0's
-- ("Orange - Tank", "Rex Orange"): a team note unless its first two words
-- are a member's whole name, so nothing else is tried (Codex, #38).
function Directory.LinkOf(note)
    if type(note) ~= "string" then return nil end
    local words = Directory.Words(note)
    if #words == 0 then return nil end
    local how, from
    if note:match("^%s*[Mm][Aa][Ii][Nn]%s*:") then how, from = "main", 2
    elseif ALT_WORD[words[1]] and GLUE[words[2]] then how, from = "of", 3
    elseif teamIn(words, LEGACY_WORD) or labelled(words) then return nil
    elseif ALT_WORD[words[1]] then how, from = "loose", 2
    else how, from = "loose", 1 end
    local rest = {}
    for i = from, #words do
        if not SKIP[words[i]] then rest[#rest + 1] = words[i] end
    end
    if how == "loose" and #rest == 0 then return nil end
    local wholeOnly = how == "loose" and hasRenamed(words) and not hasLegacy(words)
    return { how = how, words = rest, wholeOnly = wholeOnly or nil }
end

-- The team a note gives its character (Codex, #38). v1.0.0's reading,
-- except for a new team word: it counts in a "Parse Orange" label, and in a
-- note with none of v1.0.0's team words that isn't a name (`asName`: an
-- explicit link, or a whole name found for a `wholeOnly` note).
-- A note of team words alone ("Orange/Bleu", "Orange - Bleu") names no name:
-- it is read with every team word, so two teams are none (Codex on #115).
-- Unless the note is a name (`asName`: "Orange", a member named Orange).
local function onlyTeams(words)
    for _, w in ipairs(words) do
        if not TEAM_WORD[w] and w ~= "parse" then return false end
    end
    return #words > 0
end
function Directory.NoteTeam(note, asName)
    local words = Directory.Words(note)
    if labelled(words) or (not asName and onlyTeams(words)) then return teamIn(words, TEAM_WORD) end
    if asName or hasLegacy(words) then return teamIn(words, LEGACY_WORD) end
    return teamIn(words, TEAM_WORD)
end

-- The character a link's words name, or nil and why ("missing", "ambiguous",
-- "self"). The name leads: its first word, maybe with the next. In order,
-- the first that finds anyone decides:
--   0. a whole name, the holder's own included: "Main: Mila Sauge" names
--      Mila Sauge even beside a Mila Saugeline, and written by Mila Sauge
--      herself it is a self-link (Codex, #21);
--   1. a first name and the start of its surname ("Lucinda S");
--   2. a first name or a surname, whole ("Karuzo", "Macphisto");
--   3. after "Main:" or "Alt de" only, the start of one, 4 letters or more
--      ("Alt de Orval", a note cut short); a note that is only a word
--      ("Heal") never matches a name's start ("Healix").
-- The holder never names itself. Two or more found: ambiguous. `exact` when
-- the words are a whole name and nothing else.

-- Step 0 alone: the first two words as a whole name. Nothing when no one
-- has that name. One word is a one-word name (its first name and surname).
local function wholeName(words, holder, index)
    local w1 = words[1]
    local w2 = words[2] or w1
    if not w1 then return nil end
    local whole, self = {}, false
    for _, c in ipairs(index.first[w1] or {}) do
        if c.sur == w2 then
            if c == holder then self = true else whole[#whole + 1] = c end
        end
    end
    if self then return nil, "self" end
    if #whole == 1 then return whole[1], nil, #words == 2 end
    if #whole > 1 then return nil, "ambiguous" end
end

local function matchName(words, holder, index, prefixOk)
    local w1, w2 = words[1], words[2]
    if not w1 then return nil, "missing" end
    local function decide(hits)
        local found, n, self = nil, 0, false
        for c in pairs(hits) do
            if c == holder then self = true else found, n = c, n + 1 end
        end
        if n == 1 then return found end
        if n > 1 then return nil, "ambiguous" end
        if self then return nil, "self" end
    end
    local hits = {}
    if w2 then
        local m, why, exact = wholeName(words, holder, index)
        if m or why then return m, why, exact end
        for _, c in ipairs(index.first[w1] or {}) do
            if c.sur:sub(1, #w2) == w2 then hits[c] = true end
        end
        if next(hits) then return decide(hits) end
    end
    for _, c in ipairs(index.first[w1] or {}) do hits[c] = true end
    for _, c in ipairs(index.sur[w1] or {}) do hits[c] = true end
    if not next(hits) and prefixOk and #w1 >= 4 then
        for part, list in pairs(index.first) do
            if part:sub(1, #w1) == w1 then for _, c in ipairs(list) do hits[c] = true end end
        end
        for part, list in pairs(index.sur) do
            if part:sub(1, #w1) == w1 then for _, c in ipairs(list) do hits[c] = true end end
        end
    end
    if not next(hits) then return nil, "missing" end
    local m, why = decide(hits)
    return m, why, m and #words == 1 and m.first == w1 and m.sur == w1
end

-- Who leads a pair the notes leave undecided: the higher rank, then the
-- higher level, then a team note, then the name.
local function leads(a, b)
    if (a.rankIndex or 99) ~= (b.rankIndex or 99) then return (a.rankIndex or 99) < (b.rankIndex or 99) end
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
    local ta, tb = a.noteTeam ~= nil, b.noteTeam ~= nil
    if ta ~= tb then return ta end
    return a.key < b.key
end

-- "leader", "raider", "friend", or nil for a rank this guild hasn't mapped.
-- Case and spaces don't count, accents do: a rank decides who may run the
-- officer check, so "Côre Lead" is an unrecognized rank, never "Core Lead"
-- (Codex, #21). Accents are folded only where nothing is authorized (search,
-- alt notes).
-- A rank name's key: trimmed, single spaces, lower case, accents kept (the
-- RANKS rule; never Key's folding, which would merge "Élu" and "Elu").
function Directory.RankKey(rankName)
    if type(rankName) ~= "string" then return nil end
    return lower(collapse(rankName))
end

function Directory.RoleOf(rankName, rankIndex)
    if rankIndex == 0 then return "leader" end
    local k = Directory.RankKey(rankName)
    return k and Directory.RANKS[k] or nil
end

--------------------------------------------------------------------------------
-- The model
--------------------------------------------------------------------------------

local FIELDS = { "name", "guid", "rank", "rankIndex", "level", "class", "classToken", "zone", "note", "online",
                 "profs", "race" }

-- Ties by name, A to Z, then GUID: two names that fold alike keep one order
-- whatever order the client listed them in (#89).
local function byName(a, b)
    if a.key ~= b.key then return a.key < b.key end
    return (a.guid or "") < (b.guid or "")
end

-- A character's professions in a steady order, so each column of the grid
-- mostly reads one way: crafting first, gathering second (by skill line:
-- Herbalism, Mining, Skinning), then by name. The club lists them as they
-- were learned (seen in game, #21).
Directory.GATHERING = { [182] = true, [186] = true, [393] = true }
local function profOrder(a, b)
    local ga, gb = Directory.GATHERING[a.id] == true, Directory.GATHERING[b.id] == true
    if ga ~= gb then return gb end
    return key(a.name or "") < key(b.name or "")
end

-- The automatic main's order (Alts.AutoFirst): the higher rank, the higher
-- level, the name, the GUID.
local function autoFirst(a, b)
    if (a.rankIndex or 99) ~= (b.rankIndex or 99) then return (a.rankIndex or 99) < (b.rankIndex or 99) end
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
    if a.key ~= b.key then return a.key < b.key end
    return (a.guid or "") < (b.guid or "")
end

-- A household's person (#5, docs/ALTS.md section 3, F11): its section, rank
-- and leadership from its highest-ranked character, `p.lead`, never from the
-- chosen display main; each character's own role, and the leader's own team;
-- the person listed in each team a leader or raider character's note names.
function Directory.PlaceHousehold(model, p, hh)
    local list = {}
    for i, c in ipairs(hh.chars) do list[i] = c end
    table.sort(list, autoFirst)
    p.household, p.householdKey, p.lead, p.teamChar = list, hh.key, list[1], {}
    for _, c in ipairs(list) do
        c.role = Directory.RoleOf(c.rank, c.rankIndex)
        c.leads = c.role == "leader" and c.noteTeam or nil
        if (c.role == "leader" or c.role == "raider") and c.noteTeam and not p.teamChar[c.noteTeam] then
            p.teamChar[c.noteTeam] = c
        end
    end
    local role = p.lead.role
    p.role = role
    if role == "leader" then
        p.leads = p.lead.leads
        table.insert(model.sections.direction, p)
    elseif role == "raider" then
        p.team = p.lead.noteTeam
        if not p.team then
            for _, c in ipairs(list) do
                if c.role == "raider" and c.noteTeam then p.team = c.noteTeam break end
            end
        end
        table.insert(model.sections[p.team or "noteam"], p)
    elseif role == "friend" then
        table.insert(model.sections.friends, p)
    else
        table.insert(model.sections.unknown, p)
    end
    for _, t in ipairs(Directory.TEAMS) do
        local c = p.teamChar[t.key]
        if c then table.insert(model.teams[t.key][c.role == "leader" and "leaders" or "raiders"], p) end
    end
end

-- rows: { name, guid, rank (rank name), rankIndex, level, class (display, the
-- client's language), classToken, zone, note, online, profs, race (the
-- client's race name, or nil, #73) }, one per member, from a
-- COMPLETE roster (Roster.lua refuses an incomplete one).
--
-- A person is a main and its linked alts; everything about a person (its
-- section, team, authority) comes from its main. Alt links are resolved
-- before anything else, from the notes (Directory.LinkOf):
--   - "Main: X" and "Alt de X" link this character to the one X names; when
--     X names no one, two, or itself, the character goes to "unlinked";
--   - a loose note ("Karuzo", "Alt Karuzo") links the pair when it names
--     exactly one character, the higher rank the main; otherwise it is only
--     a note;
--   - a link to an alt goes on to that alt's main; two characters naming
--     each other: the one that leads (`leads`) is the main.
-- A link that isn't a whole name in a "Main:" or "Alt de" note is a guess
-- (`c.linkGuess`): the tooltip says so.
--
-- links (#5, docs/ALTS.md section 3), optional: the households the addon
-- resolved (AltsLive.Links): { list = { { members = { GUID... }, main = GUID }
-- ... }, isolated = { [GUID] = true } }. A household's characters are fixed
-- first and LOCKED (F5): their own notes link nothing, a note naming one
-- links to its household's main, and a loose note that would make one an
-- alt links nothing. `isolated`: the player's own "Pas à moi" characters,
-- which no note joins to anyone on this client. A household's person takes
-- its section and rank from its highest-ranked character (`p.lead`), and is
-- listed in every team one of its leader or raider characters names
-- (`p.teamChar`); each character keeps its own role (`c.role`) and, for a
-- leader, its own team (`c.leads`). Without links, today's rules exactly.
function Directory.Build(rows, links)
    local chars = {}
    local index = { first = {}, sur = {} }
    local function add(t, k, c)
        local list = t[k]
        if not list then list = {} t[k] = list end
        list[#list + 1] = c
    end
    for _, r in ipairs(rows) do
        local c = {}
        for _, f in ipairs(FIELDS) do c[f] = r[f] end
        c.online = c.online == true
        c.key = key(c.name)
        -- Professions: { { id, name } } (the client's names), in profOrder,
        -- searched folded.
        c.profKeys = {}
        if type(c.profs) == "table" then
            local sorted = {}
            for i, pr in ipairs(c.profs) do sorted[i] = pr end
            table.sort(sorted, profOrder)
            c.profs = sorted
            for _, pr in ipairs(sorted) do c.profKeys[#c.profKeys + 1] = key(pr.name or "") end
        else
            c.profs = nil
        end
        c.first = c.key:match("^(%S+)") or ""
        c.sur = c.key:match("(%S+)$") or ""
        chars[#chars + 1] = c
        add(index.first, c.first, c)
        if c.sur ~= c.first then add(index.sur, c.sur, c) end
    end

    -- 0. The addon's households (#5): locked before any note is read.
    local byGuid = {}
    for _, c in ipairs(chars) do byGuid[c.guid] = c end
    local lockMain, households = {}, {}
    local isolated = links and type(links.isolated) == "table" and links.isolated or {}
    for _, h in ipairs(links and links.list or {}) do
        local members, mainC, hasMain = {}, byGuid[h.main], false
        for _, g in ipairs(h.members or {}) do
            local c = byGuid[g]
            if c and not lockMain[c] then
                members[#members + 1] = c
                if c == mainC then hasMain = true end
            end
        end
        if hasMain and #members >= 2 then
            local lowest
            for _, c in ipairs(members) do
                lockMain[c] = mainC
                c.linkSource = "addon"
                if not lowest or c.guid < lowest then lowest = c.guid end
            end
            households[mainC] = { chars = members, key = lowest }
        end
    end

    -- 1. Alt links: what each note says, then chains and pairs resolved.
    -- Each character's team (`noteTeam`) is settled here, once: grouping and
    -- leads() read it (Codex, #38).
    local mainOf, why, guess, loose = {}, {}, {}, {}
    for _, c in ipairs(chars) do
        local link = Directory.LinkOf(c.note)
        local asName = false
        if link then
            local m, reason, exact
            if link.wholeOnly then
                m, reason = wholeName(link.words, c, index)
                asName = m ~= nil or reason ~= nil
            else
                m, reason, exact = matchName(link.words, c, index, link.how ~= "loose")
                asName = link.how ~= "loose"
            end
            if lockMain[c] or isolated[c.guid] or (m and isolated[m.guid]) then
                -- A locked character's note links nothing (its household
                -- does), and no note joins an isolated one (#5).
            elseif link.how ~= "loose" then
                -- One naming a locked character links to its household's
                -- main (the chains below), and one that would make a locked
                -- character an alt is undone by the households' own links.
                if m then mainOf[c], guess[c] = m, not exact else why[c] = reason end
            elseif m then
                -- A loose note names its main, unless that one ranks lower:
                -- then it names an alt.
                if (m.rankIndex or 99) > (c.rankIndex or 99) then
                    loose[m] = loose[m] or {}
                    table.insert(loose[m], c)
                else
                    loose[c] = loose[c] or {}
                    table.insert(loose[c], m)
                end
            end
        end
        c.noteTeam = Directory.NoteTeam(c.note, asName)
    end
    -- A loose link counts when the character's own note links nothing and
    -- every loose link agrees.
    for c, mains in pairs(loose) do
        if not mainOf[c] and not why[c] then
            local one = mains[1]
            for _, m in ipairs(mains) do if m ~= one then one = nil break end end
            if one then mainOf[c], guess[c] = one, true end
        end
    end
    -- The households' own links, over anything a note said.
    for c, m in pairs(lockMain) do
        why[c], guess[c] = nil, nil
        mainOf[c] = c ~= m and m or nil
    end
    -- Chains end at a main; a loop is broken at the character that leads.
    for _, c in ipairs(chars) do
        local seen, at = { [c] = true }, c
        while mainOf[at] and not seen[mainOf[at]] do
            at = mainOf[at]
            seen[at] = true
        end
        if mainOf[at] then                        -- a loop: `at` points back into it
            local top = at
            local x = mainOf[at]
            while x ~= at do
                if leads(x, top) then top = x end
                x = mainOf[x]
            end
            mainOf[top] = nil
        end
    end
    for _, c in ipairs(chars) do
        local m, hops = mainOf[c], 0
        while m and mainOf[m] do m, hops = mainOf[m], hops + 1 end
        if m then
            if hops > 0 then guess[c] = true end
            mainOf[c] = m
            c.linkGuess = guess[c] == true
        end
    end

    -- 2. People, grouped by their main.
    local model = { sections = {}, teams = {}, personOf = {}, charOf = byGuid }
    for _, s in ipairs(Directory.SECTIONS) do model.sections[s] = {} end
    for _, t in ipairs(Directory.TEAMS) do model.teams[t.key] = { leaders = {}, raiders = {} } end
    local personFor = {}
    for _, c in ipairs(chars) do
        if not mainOf[c] then
            local p = { main = c, alts = {}, guid = c.guid, key = c.key }
            personFor[c] = p
            model.personOf[c.guid] = p
            local hh = households[c]
            if hh then
                Directory.PlaceHousehold(model, p, hh)
            elseif why[c] then
                p.unlinked = why[c]
                table.insert(model.sections.unlinked, p)
            else
                local role = Directory.RoleOf(c.rank, c.rankIndex)
                p.role = role
                if role == "leader" then
                    table.insert(model.sections.direction, p)
                    p.leads = c.noteTeam
                    if p.leads then table.insert(model.teams[p.leads].leaders, p) end
                elseif role == "raider" then
                    p.team = c.noteTeam
                    table.insert(model.sections[p.team or "noteam"], p)
                    if p.team then table.insert(model.teams[p.team].raiders, p) end
                elseif role == "friend" then
                    table.insert(model.sections.friends, p)
                else
                    table.insert(model.sections.unknown, p)
                end
            end
        end
    end
    for _, c in ipairs(chars) do
        local m = mainOf[c]
        if m then
            local p = personFor[m]
            table.insert(p.alts, c)
            model.personOf[c.guid] = p
        end
    end

    -- 3. Order: the leaders by rank, everyone else by name; alts by name.
    local function byRank(a, b)
        local ra, rb = (a.lead or a.main).rankIndex or 99, (b.lead or b.main).rankIndex or 99
        if ra ~= rb then return ra < rb end
        return byName(a, b)
    end
    for s, list in pairs(model.sections) do table.sort(list, s == "direction" and byRank or byName) end
    for _, t in pairs(model.teams) do
        table.sort(t.leaders, byRank)
        table.sort(t.raiders, byName)
    end
    for _, p in pairs(personFor) do table.sort(p.alts, byName) end
    return model
end

-- Presence moved and nothing else (Roster.Update, #89): each row's character
-- takes its online and zone. Nothing Build makes depends on them: Stats,
-- OnlineAlts, ActiveAlt and Flatten read them when called. False when a
-- row's character isn't in the model (build it again then).
function Directory.Patch(model, rows)
    for _, r in ipairs(rows) do
        local p = model.personOf[r.guid]
        local c = p and p.main.guid == r.guid and p.main or nil
        if p and not c then
            for _, a in ipairs(p.alts) do
                if a.guid == r.guid then c = a break end
            end
        end
        if not c then return false end
        c.online, c.zone = r.online == true, r.zone
    end
    return true
end

-- The guild in numbers, whatever the filters: characters; mains (one per
-- person); the alts linked to them; the characters whose note names a main
-- that can't be found ("unlinked", each counted once, any alt linked to it
-- among the alts); persons with a character online, as the section headers
-- count them. The footer and the minimap tooltip show them.
function Directory.Stats(model)
    local s = { chars = 0, mains = 0, alts = 0, unlinked = 0, online = 0 }
    for _, sk in ipairs(Directory.SECTIONS) do
        for _, p in ipairs(model.sections[sk]) do
            if sk == "unlinked" then s.unlinked = s.unlinked + 1 else s.mains = s.mains + 1 end
            s.alts = s.alts + #p.alts
            local on = p.main.online == true
            for _, a in ipairs(p.alts) do on = on or a.online == true end
            if on then s.online = s.online + 1 end
        end
    end
    s.chars = s.mains + s.unlinked + s.alts
    return s
end

-- The main's name beside an alt (the version list's "Main : X"), or nil.
function Directory.MainName(model, guid)
    local p = model and model.personOf[guid]
    if p and p.main.guid ~= guid then return p.main.name end
    return nil
end

-- A person's alts online now, by name (a player on two accounts has more
-- than one).
function Directory.OnlineAlts(p)
    local out = {}
    for _, c in ipairs(p.alts) do if c.online then out[#out + 1] = c end end
    return out
end

-- An online alt standing in for an offline main ("En ligne sur <alt>"), or nil.
function Directory.ActiveAlt(p)
    if p.main.online then return nil end
    return Directory.OnlineAlts(p)[1]
end

-- A person's characters other than `anchor` (a household's, the one naming
-- a team, #5), in the one order the Équipes drawer and the raid invites both
-- use (Codex on #182): the display main and every alt, the addon's or a
-- note's, by name, then GUID.
function Directory.Others(p, anchor)
    local out = {}
    if p.main ~= anchor then out[#out + 1] = p.main end
    for _, a in ipairs(p.alts) do if a ~= anchor then out[#out + 1] = a end end
    table.sort(out, function(a, b)
        if a.key ~= b.key then return (a.key or "") < (b.key or "") end
        return a.guid < b.guid
    end)
    return out
end

--------------------------------------------------------------------------------
-- The sort (#43)
--------------------------------------------------------------------------------

-- The columns a header click sorts by, each with the order of its first
-- click: level and rank highest first, name and zone A to Z. Until the player
-- picks one, the list is by name, A to Z. The Direction keeps its rank order
-- whatever the choice (the owner, #43): a short list ordered by meaning.
Directory.SORTS = { level = { desc = true }, name = { desc = false }, rank = { desc = true }, zone = { desc = false } }
Directory.DEFAULT_SORT = { by = "name", desc = false }

-- Two characters by a column: true or false, nil when they tie. A higher
-- rank is a lower index; a character without a zone comes last either way.
local function compareBy(by, desc, a, b, zoneOf)
    local x, y
    if by == "level" then
        x, y = a.level or 0, b.level or 0
    elseif by == "rank" then
        x, y = -(a.rankIndex or 99), -(b.rankIndex or 99)
    elseif by == "zone" then
        x, y = zoneOf(a), zoneOf(b)
        if x ~= y and (x == "" or y == "") then return y == "" end
    else
        x, y = a.key, b.key
    end
    if x == y then return nil end
    if desc then return x > y end
    return x < y
end

-- Ties by name, A to Z, then GUID: the same order from one read to the next.
local byNameThenGuid = byName

-- A person whose rows show no zone: sorted as a character without one.
local NOWHERE = { zone = "" }

-- The orders Flatten sorts with: characters (one row per character), persons
-- (a person's row is its main's, but its zone is the one its rows show: the
-- alt it plays now, in its nest) and alts under their main (an alt shows no
-- rank: by name under a rank sort).
local function sorters(sort)
    local by, desc, zones = sort.by, sort.desc == true, {}
    local function zoneOf(c)
        local z = zones[c]
        if not z then z = key(c.zone or ""); zones[c] = z end
        return z
    end
    local function chars(a, b)
        local r = compareBy(by, desc, a, b, zoneOf)
        if r ~= nil then return r end
        return byNameThenGuid(a, b)
    end
    local function persons(a, b)
        local r = compareBy(by, desc, a.sortChar, b.sortChar, zoneOf)
        if r ~= nil then return r end
        return byNameThenGuid(a.p.main, b.p.main)
    end
    return chars, persons, by == "rank" and byNameThenGuid or chars
end

--------------------------------------------------------------------------------
-- The list
--------------------------------------------------------------------------------

-- The display items for a view state:
--   st = { search = "text", online = bool, cap = bool, mains = bool,
--          expanded = { [sectionKey] = true }, open = { [mainGuid] = true },
--          sort = { by = a Directory.SORTS key, desc = bool } or nil (the
--          model's order: the Direction by rank, the others by name),
--          near = { lo, hi } or nil (#170, "Mon niveau"): only characters online
--          now with a level in that range, whatever their person's others,
--          who = { [GUID] = true } or nil: only these characters (#294, the
--          Aperçu's click; with mains = false), every section open, its
--          header passive, the empty ones left out }
--   levelCap: the client's level cap (the "Niveau 60 uniquement" filter).
-- Items, in order:
--   { kind = "header", key, online, total, open, passive (with st.who) }
--   { kind = "person", person, section, active (an online alt for an offline
--     main, or nil), alts (how many it folds), open }
--   { kind = "alt", char, person, section }: the alts the person plays now,
--     folded or not, then (unfolded) the others, by name
-- or, with st.mains == false ("Afficher les mains" unticked), one row per
-- character, by name within its person's section:
--   { kind = "char", char, person, section }
-- With st.sort, each section but the Direction follows it instead of the
-- name: its persons, each group of a person's alts, its characters.
-- A character passes when it meets every checked filter. A person shows when
-- one of its characters passes: its main row always, the alts it plays now
-- (in the nest) if they pass; unfolded, all its alts. A search (a name or a
-- profession) matches passing characters, and the main of a person listed
-- (its row is shown); a match on an alt opens its person and section
-- without changing the saved state. Header counts are
-- online / total persons and follow the level filter, never the online
-- filter (so "en ligne" never turns them into 4/4).
function Directory.Flatten(model, st, levelCap)
    st = st or {}
    local expanded, open = st.expanded or {}, st.open or {}
    local cap = levelCap or 60
    local search = st.search and key(st.search) or ""
    if search == "" then search = nil end
    local near = st.near
    local function levelOk(c)
        local l = c.level or 0
        return (not st.cap or l >= cap) and (not near or (l >= near[1] and l <= near[2]))
    end
    local who = st.who
    local onlineOnly = st.online or near ~= nil
    local function passes(c) return levelOk(c) and (not onlineOnly or c.online) and (not who or who[c.guid] == true) end
    local function hit(c)
        if c.key:find(search, 1, true) then return true end
        for _, k in ipairs(c.profKeys or {}) do if k:find(search, 1, true) then return true end end
        return false
    end
    local charOrder, personOrder, altOrder
    if st.sort and Directory.SORTS[st.sort.by] then charOrder, personOrder, altOrder = sorters(st.sort) end

    local items = {}
    for _, sk in ipairs(Directory.SECTIONS) do
        local persons = model.sections[sk]
        if #persons > 0 or not Directory.OPTIONAL[sk] then
            local total, online, visible = 0, 0, {}
            for _, p in ipairs(persons) do
                local counted, on = false, false
                local passing, matched = {}, {}
                for i = 0, #p.alts do
                    local c = i == 0 and p.main or p.alts[i]
                    if levelOk(c) then
                        counted = true
                        if c.online then on = true end
                    end
                    if passes(c) then
                        passing[#passing + 1] = c
                        if search and hit(c) then matched[c] = true end
                    end
                end
                -- A person listed through an alt still shows its main's row:
                -- the main's name finds it, whatever the filters say of the
                -- main itself (seen in game, #21). Not with one row per
                -- character: the main has no row there.
                if search and st.mains ~= false and hit(p.main) then
                    matched[p.main] = true
                end
                if counted then
                    total = total + 1
                    if on then online = online + 1 end
                end
                if #passing > 0 and (not search or next(matched)) then
                    visible[#visible + 1] = { p = p, passing = passing, matched = matched }
                end
            end
            local sorted = charOrder ~= nil and sk ~= "direction"
            if sorted and st.mains ~= false then
                for _, v in ipairs(visible) do
                    v.sortChar = st.sort.by == "rank" and v.p.lead or v.p.main
                    if st.sort.by == "zone" and Directory.ActiveAlt(v.p) then
                        -- The main's row shows no zone: the zone shown is its
                        -- nest's, an online alt the filters let through; none
                        -- shown, none to sort by (Codex, #44).
                        v.sortChar = NOWHERE
                        for _, c in ipairs(v.passing) do
                            if c ~= v.p.main and c.online then v.sortChar = c break end
                        end
                    end
                end
                table.sort(visible, personOrder)
            end
            if #visible > 0 or not (search or who) then
                local isOpen = expanded[sk] == true or search ~= nil or who ~= nil
                items[#items + 1] = { kind = "header", key = sk, online = online, total = total, open = isOpen,
                                      passive = who ~= nil or nil }
                if isOpen and st.mains == false then
                    local chars = {}
                    for _, v in ipairs(visible) do
                        for _, c in ipairs(v.passing) do
                            if not search or v.matched[c] then
                                chars[#chars + 1] = { kind = "char", char = c, person = v.p, section = sk }
                            end
                        end
                    end
                    local order = sorted and charOrder or byNameThenGuid
                    table.sort(chars, function(a, b) return order(a.char, b.char) end)
                    for _, it in ipairs(chars) do items[#items + 1] = it end
                elseif isOpen then
                    for _, v in ipairs(visible) do
                        local p = v.p
                        local userOpen = open[p.guid] == true
                        -- The alts played now (that the filters let through)
                        -- stay in the nest, folded or not: they say where the
                        -- person is. The chevron folds all the others, whatever
                        -- the filters: they pick persons, and the player who
                        -- unfolds one wants its whole family (the owner, #21).
                        local playing, inNest, folded, shown = {}, {}, 0, {}
                        for _, c in ipairs(v.passing) do
                            if c ~= p.main and c.online then
                                playing[#playing + 1] = c
                                inNest[c] = true
                            end
                        end
                        for _, c in ipairs(p.alts) do
                            if not inNest[c] then
                                folded = folded + 1
                                if userOpen or v.matched[c] then shown[#shown + 1] = c end
                            end
                        end
                        if sorted then
                            table.sort(playing, altOrder)
                            table.sort(shown, altOrder)
                        end
                        items[#items + 1] = { kind = "person", person = p, section = sk,
                                              active = Directory.ActiveAlt(p), alts = folded,
                                              -- "Mon niveau": who the row is listed for, all
                                              -- online; the main first when it is one (Codex on #313).
                                              target = near and v.passing[1] or nil,
                                              open = userOpen or #shown > 0 }
                        for _, c in ipairs(playing) do
                            items[#items + 1] = { kind = "alt", char = c, person = p, section = sk }
                        end
                        for _, c in ipairs(shown) do
                            items[#items + 1] = { kind = "alt", char = c, person = p, section = sk }
                        end
                    end
                end
            end
        end
    end
    return items
end

-- The team drawer: { leaders = {person...}, raiders = {person...} } for a team.
function Directory.Team(model, teamKey)
    return model and model.teams[teamKey] or { leaders = {}, raiders = {} }
end

return Directory
