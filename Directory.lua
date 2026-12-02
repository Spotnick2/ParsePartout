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

-- The five raid teams, in the guild's order. `key` is the word a note names;
-- the displayed names ("Parse Vert") are Locale.lua's SECTION_<key>.
Directory.TEAMS = {
    { key = "gris",  color = { 0.62, 0.63, 0.66 } },
    { key = "vert",  color = { 0.28, 0.72, 0.30 } },
    { key = "bleu",  color = { 0.26, 0.50, 0.92 } },
    { key = "mauve", color = { 0.62, 0.40, 0.88 } },
    { key = "noir",  color = { 0.36, 0.36, 0.40 } },
}
local TEAM = {}
for _, t in ipairs(Directory.TEAMS) do TEAM[t.key] = t end
Directory.TEAM = TEAM

-- The sections, in order. Optional ones show only when someone is in them.
Directory.SECTIONS = { "direction", "gris", "vert", "bleu", "mauve", "noir", "noteam", "friends", "unknown", "unlinked" }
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

local function collapse(s)
    return (s:gsub("%s+", " "):match("^ ?(.-) ?$"))
end
local function key(name) return lower(collapse(name)) end
Directory.Key = key

-- UTF-8 punctuation that separates words like ASCII punctuation does:
-- — – ‘ ’ “ ” … « » · and the no-break spaces.
local UTF8_PUNCT = {
    "\226\128\148", "\226\128\147", "\226\128\152", "\226\128\153", "\226\128\156", "\226\128\157",
    "\226\128\166", "\226\128\175", "\194\171", "\194\187", "\194\183", "\194\160",
}

-- A note's words, lower case. A word is a run of ASCII letters and digits or
-- of UTF-8 letters ("Noirâtre" stays one word, so it never reads as "noir").
function Directory.Words(note)
    local s = lower(type(note) == "string" and note or "")
    for _, p in ipairs(UTF8_PUNCT) do s = s:gsub(p, " ") end
    s = s:gsub("[%p%c]", " ")
    local words = {}
    for w in s:gmatch("[%w\128-\255]+") do words[#words + 1] = w end
    return words
end

-- The team a note names: exactly one distinct team word, else nil.
-- "Parse Vert", "parse vert", "Parse Mauve - Tank", "Bleu" name one;
-- "Vertigo" and "Parse Vert/Bleu" don't.
function Directory.TeamOf(note)
    local found
    for _, w in ipairs(Directory.Words(note)) do
        if TEAM[w] then
            if found and found ~= w then return nil end
            found = w
        end
    end
    return found
end

-- The main an alt's note names ("Main: First Surname", any case, spaces
-- around the colon optional), or nil when the note isn't an alt link. The
-- whole rest of the note is the name: an empty string is a link to nobody.
function Directory.MainOf(note)
    if type(note) ~= "string" then return nil end
    local rest = note:match("^%s*[Mm][Aa][Ii][Nn]%s*:%s*(.-)%s*$")
    if not rest then return nil end
    return collapse(rest)
end

-- "leader", "raider", "friend", or nil for a rank this guild hasn't mapped.
function Directory.RoleOf(rankName, rankIndex)
    if rankIndex == 0 then return "leader" end
    if type(rankName) ~= "string" then return nil end
    return Directory.RANKS[key(rankName)]
end

--------------------------------------------------------------------------------
-- The model
--------------------------------------------------------------------------------

local FIELDS = { "name", "guid", "rank", "rankIndex", "level", "class", "classToken", "zone", "note", "online" }

local function byName(a, b) return a.key < b.key end

-- rows: { name, guid, rank (rank name), rankIndex, level, class (display, the
-- client's language), classToken, zone, note, online }, one per member, from a
-- COMPLETE roster (Roster.lua refuses an incomplete one).
--
-- A person is a main and its linked alts; everything about a person (its
-- section, team, authority) comes from its main. An alt link is resolved
-- before anything else and never guessed: a missing, ambiguous, self or
-- chained link puts the character in "unlinked".
function Directory.Build(rows)
    local chars, byKey = {}, {}
    for _, r in ipairs(rows) do
        local c = {}
        for _, f in ipairs(FIELDS) do c[f] = r[f] end
        c.online = c.online == true
        c.key = key(c.name)
        chars[#chars + 1] = c
        if byKey[c.key] == nil then byKey[c.key] = c else byKey[c.key] = false end   -- false: two of them
    end

    -- 1. Alt links.
    local mainOf, why = {}, {}
    for _, c in ipairs(chars) do
        local target = Directory.MainOf(c.note)
        if target then
            -- A blank "Main:" names no one: missing, never the false that
            -- marks two members of one name (Codex, #21).
            local m
            if target ~= "" then m = byKey[key(target)] end
            if m == false then why[c] = "ambiguous"
            elseif not m then why[c] = "missing"
            elseif m == c then why[c] = "self"
            elseif Directory.MainOf(m.note) then why[c] = "chain"
            else mainOf[c] = m end
        end
    end

    -- 2. People, grouped by their main.
    local model = { sections = {}, teams = {}, personOf = {} }
    for _, s in ipairs(Directory.SECTIONS) do model.sections[s] = {} end
    for _, t in ipairs(Directory.TEAMS) do model.teams[t.key] = { leaders = {}, raiders = {} } end
    local personFor = {}
    for _, c in ipairs(chars) do
        if not mainOf[c] then
            local p = { main = c, alts = {}, guid = c.guid, key = c.key }
            personFor[c] = p
            model.personOf[c.guid] = p
            if why[c] then
                p.unlinked = why[c]
                table.insert(model.sections.unlinked, p)
            else
                local role = Directory.RoleOf(c.rank, c.rankIndex)
                p.role = role
                if role == "leader" then
                    table.insert(model.sections.direction, p)
                    p.leads = Directory.TeamOf(c.note)
                    if p.leads then table.insert(model.teams[p.leads].leaders, p) end
                elseif role == "raider" then
                    p.team = Directory.TeamOf(c.note)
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
        if a.main.rankIndex ~= b.main.rankIndex then return (a.main.rankIndex or 99) < (b.main.rankIndex or 99) end
        return a.key < b.key
    end
    for s, list in pairs(model.sections) do table.sort(list, s == "direction" and byRank or byName) end
    for _, t in pairs(model.teams) do
        table.sort(t.leaders, byRank)
        table.sort(t.raiders, byName)
    end
    for _, p in pairs(personFor) do table.sort(p.alts, byName) end
    return model
end

-- The main's name beside an alt (the version list's "Main : X"), or nil.
function Directory.MainName(model, guid)
    local p = model and model.personOf[guid]
    if p and p.main.guid ~= guid then return p.main.name end
    return nil
end

-- An online alt standing in for an offline main ("Sur <alt>"), or nil.
function Directory.ActiveAlt(p)
    if p.main.online then return nil end
    for _, c in ipairs(p.alts) do if c.online then return c end end
    return nil
end

--------------------------------------------------------------------------------
-- The list
--------------------------------------------------------------------------------

-- The display items for a view state:
--   st = { search = "text", online = bool, cap = bool,
--          expanded = { [sectionKey] = true }, open = { [mainGuid] = true } }
--   levelCap: the client's level cap (the "Niveau 60 uniquement" filter).
-- Items, in order:
--   { kind = "header", key, online, total, open }
--   { kind = "person", person, section, active (an online alt for an offline
--     main, or nil), alts (how many), open }
--   { kind = "alt", char, person }
-- A character passes when it meets every checked filter. A person shows when
-- one of its characters passes: its main row always, its alts only if they
-- pass. A search matches passing characters only; a match on an alt opens
-- its person and section without changing the saved state. Header counts are
-- online / total persons and follow the level filter, never the online
-- filter (so "en ligne" never turns them into 4/4).
function Directory.Flatten(model, st, levelCap)
    st = st or {}
    local expanded, open = st.expanded or {}, st.open or {}
    local cap = levelCap or 60
    local search = st.search and key(st.search) or ""
    if search == "" then search = nil end
    local function levelOk(c) return not st.cap or (c.level or 0) >= cap end
    local function passes(c) return levelOk(c) and (not st.online or c.online) end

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
                        if search and c.key:find(search, 1, true) then matched[c] = true end
                    end
                end
                if counted then
                    total = total + 1
                    if on then online = online + 1 end
                end
                if #passing > 0 and (not search or next(matched)) then
                    visible[#visible + 1] = { p = p, passing = passing, matched = matched }
                end
            end
            if not search or #visible > 0 then
                local isOpen = expanded[sk] == true or search ~= nil
                items[#items + 1] = { kind = "header", key = sk, online = online, total = total, open = isOpen }
                if isOpen then
                    for _, v in ipairs(visible) do
                        local p = v.p
                        local userOpen = open[p.guid] == true
                        local shown = {}
                        for _, c in ipairs(v.passing) do
                            if c ~= p.main and (userOpen or v.matched[c]) then shown[#shown + 1] = c end
                        end
                        items[#items + 1] = { kind = "person", person = p, section = sk,
                                              active = Directory.ActiveAlt(p), alts = #p.alts,
                                              open = userOpen or #shown > 0 }
                        for _, c in ipairs(shown) do items[#items + 1] = { kind = "alt", char = c, person = p } end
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
