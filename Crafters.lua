-- Crafters.lua: the guild crafters' core (#8, docs/CRAFTERS.md sections 4, 5
-- and 7). Who in the guild can make an item: the recipes from
-- LibForeverRecipes-1.0, who knows them from the Armory pack (#36), who is
-- playing from the roster. Every client dependency is injected (Groupes.lua's
-- pattern), so it is testable alone: pure, loaded with every global forbidden
-- in its tests. The UI (the profession window's tab, its own PR) builds on it.
--
--   Index(chars)          spell -> { armoryId, skill, armoryId, skill, ... }
--   Catalogue(recipes)    one row per item a recipe makes, one per enchantment
--   CraftersOf(row, ix)   the characters who can make a row, each once
--   ByRecipe(row, ix)     the same, grouped by recipe (the drawer)
--   People(chars, d)      those characters as people, with their presence
--   Counter(index, d)     fn(row): People's counts alone, for a whole list
--   List(cat, opts, d)    the rows a search, a profession and the filters keep, sorted
--   NewCache()            the index and the catalogue, rebuilt only when their source changes

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Crafters = {}
PP.Crafters = Crafters

--------------------------------------------------------------------------------
-- The index: who knows which recipe (section 5)
--------------------------------------------------------------------------------

-- From the pack's characters ({ [armoryId] = { p = { { line, skill, max,
-- { spells } } } } }): one flat list per recipe spell, an Armory id and its
-- skill in that recipe's profession. A flat list costs one table per spell
-- (one table per pair was 4.8 MB for 30,841 pairs: probe run #645). Returns
-- the index and the number of pairs.
function Crafters.Index(chars)
    local index, n = {}, 0
    for id, c in pairs(chars or {}) do
        if type(c) == "table" and type(c.p) == "table" then
            for _, p in ipairs(c.p) do
                if type(p) == "table" and type(p[4]) == "table" then
                    local skill = tonumber(p[2]) or 0
                    for _, spell in ipairs(p[4]) do
                        local list = index[spell]
                        if not list then list = {}; index[spell] = list end
                        list[#list + 1] = id
                        list[#list + 1] = skill
                        n = n + 1
                    end
                end
            end
        end
    end
    return index, n
end

--------------------------------------------------------------------------------
-- The catalogue (section 4)
--------------------------------------------------------------------------------

-- From the library's recipes (an iterator over spell, record: lib:Recipes()).
-- One row per item, however many recipes make it (Gold Bar: Codex F5); one
-- row per enchantment, by its spell. A recipe that makes nothing and isn't an
-- enchantment (Disenchant, campfires) isn't listed. A row:
--   { key, item or nil, enchant = spell or nil, spells = { sorted },
--     level = the item's required level or nil, learn = the lowest skill its
--     recipes are learned at or nil, lines = { [skill line] = true } }
function Crafters.Catalogue(recipes)
    local rows, byKey = {}, {}
    for spell, r in recipes do
        if type(r) == "table" then
            local key
            if r.makes then key = "i" .. r.makes
            elseif r.enchant then key = "e" .. spell end
            if key then
                local row = byKey[key]
                if not row then
                    row = { key = key, item = r.makes, enchant = (not r.makes) and spell or nil, spells = {}, lines = {},
                            level = r.level, learn = r.learn }
                    byKey[key] = row
                    rows[#rows + 1] = row
                end
                row.spells[#row.spells + 1] = spell
                if r.line then row.lines[r.line] = true end
                if row.level == nil then row.level = r.level end
                if r.learn and (row.learn == nil or r.learn < row.learn) then row.learn = r.learn end
            end
        end
    end
    for _, row in ipairs(rows) do table.sort(row.spells) end
    table.sort(rows, function(a, b) return a.key < b.key end)
    return { rows = rows, byKey = byKey }
end

--------------------------------------------------------------------------------
-- Who can make a row
--------------------------------------------------------------------------------

-- The characters who know one of the row's recipes, each once, with their
-- best skill among those recipes and the spells they know of it:
-- { { id, skill, spells = { ... } } }, in Armory-id order. keep(id): only those.
function Crafters.CraftersOf(row, index, keep)
    local byId, out = {}, {}
    for _, spell in ipairs(row.spells) do
        local list = index and index[spell]
        if list then
            for i = 1, #list, 2 do
                local id, skill = list[i], list[i + 1]
                local c = byId[id]
                if not c and (not keep or keep(id)) then
                    c = { id = id, skill = skill, spells = {} }
                    byId[id] = c
                    out[#out + 1] = c
                elseif c and skill > c.skill then
                    c.skill = skill
                end
                if c then c.spells[#c.spells + 1] = spell end
            end
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

-- The row's recipes, each with the characters who know it (the drawer groups
-- an item's crafters by recipe: Codex F5): { { spell, crafters = { { id, skill } } } }.
function Crafters.ByRecipe(row, index)
    local out = {}
    for _, spell in ipairs(row.spells) do
        local list, crafters = index and index[spell], {}
        if list then
            for i = 1, #list, 2 do crafters[#crafters + 1] = { id = list[i], skill = list[i + 1] } end
        end
        table.sort(crafters, function(a, b) return a.id < b.id end)
        out[#out + 1] = { spell = spell, crafters = crafters }
    end
    return out
end

--------------------------------------------------------------------------------
-- People and presence (section 5; Codex F8)
--------------------------------------------------------------------------------

-- Presence from a roster row: online, offline, or unknown (a secret flag
-- reads neither: Roster.ReadClient).
local function presence(row)
    if not row then return "unknown" end
    if row.online then return "online" end
    if row.offline then return "offline" end
    return "unknown"
end
Crafters.Presence = presence

-- A person's own character (the model's, which carries linkGuess) by guid.
local function modelChar(person, guid)
    if person.main.guid == guid then return person.main end
    for _, a in ipairs(person.alts or {}) do if a.guid == guid then return a end end
end

local STATE_ORDER = { online = 1, alt = 2, unknown = 3, offline = 4 }
Crafters.STATE_ORDER = STATE_ORDER

-- The crafters as people. d:
--   rowOf(armoryId)  a roster row for that character (the model's, perhaps
--                    a snapshot), or nil: one not in the roster isn't shown
--                    (never adding a character)
--   personOf(guid)   the Annuaire's person ({ main, alts }), or nil
--   latest(guid)     the newest roster row for a guid (Roster.ByGuid): the
--                    model may be the last complete snapshot, so presence
--                    and the whisper target never come from it; nil (not in
--                    the newest read) is unknown
--   key(name)        the name's sorting key (Directory.Key)
--   mine(guid)       optional: true for a character proven the player's own
--                    (the one playing, recorded, AltStable's, a certain
--                    link). Those form one entry of their own (mine = true,
--                    no person), so the rest of their person keeps its own
--                    presence and whisper (#82: a guessed alt grouped with a
--                    proven one read "Votre alt" and lost its Chuchoter)
--   self()           optional: the GUID of the character playing; an entry of
--                    the player's own, none of it online, is reachable through
--                    it (state alt, never whispered: Codex on #82)
-- One entry per person, two alts who both craft it are one:
--   { person, chars = { crafter rows }, skill (the best), skills (by guid:
--     each crafter character's own), state, target (the row to whisper),
--     guess (the alt link is a guess) }
-- state: online (a crafter character is), alt (another of the person's
-- characters is: "En ligne sur <alt>"), unknown, offline.
-- Order: online, on an alt, unknown, offline; then name (all of them know
-- the recipe; the drawer shows each one's skill in its own column). Also
-- returns the counts: { online (online or on an alt), total }.
function Crafters.People(crafters, d)
    local entries, byPerson = {}, {}
    for _, c in ipairs(crafters) do
        local row = d.rowOf(c.id)
        if row then
            local own = d.mine and d.mine(row.guid) or false
            local person = not own and d.personOf(row.guid) or nil
            local pkey = own and byPerson or person or row
            local e = byPerson[pkey]
            if not e then
                e = { person = person, chars = {}, skill = c.skill, skills = {}, mine = own or nil }
                byPerson[pkey] = e
                entries[#entries + 1] = e
            elseif c.skill > e.skill then
                e.skill = c.skill
            end
            e.chars[#e.chars + 1] = row
            if not e.skills[row.guid] or c.skill > e.skills[row.guid] then e.skills[row.guid] = c.skill end
        end
    end
    local counts = { online = 0, total = #entries }
    for _, e in ipairs(entries) do
        local state, target, guess = "offline", nil, false
        local anyUnknown = false
        for _, row in ipairs(e.chars) do
            -- The newest read only: a character it lacks (an incomplete read)
            -- is unknown, whatever the snapshot said, and is never whispered.
            local latest = d.latest(row.guid)
            local p = presence(latest)
            if p == "online" and state ~= "online" then state, target = "online", latest end
            if p == "unknown" then anyUnknown = true end
        end
        if state ~= "online" and e.person then
            -- Another of the person's characters online: main first, then the alts by name.
            local others = { e.person.main }
            for _, a in ipairs(e.person.alts or {}) do others[#others + 1] = a end
            for _, other in ipairs(others) do
                local isCrafter = false
                for _, row in ipairs(e.chars) do if row.guid == other.guid then isCrafter = true end end
                if not isCrafter and presence(d.latest(other.guid)) == "online" then
                    state, target = "alt", d.latest(other.guid)
                    -- A guessed link (c.linkGuess) on either side makes it a guess.
                    guess = other.linkGuess == true
                    for _, row in ipairs(e.chars) do
                        local mc = modelChar(e.person, row.guid)
                        if mc and mc.linkGuess then guess = true end
                    end
                    break
                end
            end
        end
        if state ~= "online" and e.mine and d.self then
            -- One of mine: the character playing reaches it.
            local me = d.self()
            local latest = me and d.latest(me)
            if presence(latest) == "online" then state, target = "alt", latest end
        end
        if state == "offline" and anyUnknown then state = "unknown" end
        e.state, e.target, e.guess = state, target, guess
        if state == "online" or state == "alt" then counts.online = counts.online + 1 end
        table.sort(e.chars, function(a, b) return d.key(a.name) < d.key(b.name) end)
        -- Sorted by the name the drawer shows: online, the character
        -- playing; otherwise the first by name (#82: Zoe online under A).
        local shown = e.chars[1]
        if state == "online" and target then
            for _, row in ipairs(e.chars) do if row.guid == target.guid then shown = row end end
        end
        e.sortKey = d.key(shown.name)
    end
    table.sort(entries, function(a, b)
        if a.state ~= b.state then return STATE_ORDER[a.state] < STATE_ORDER[b.state] end
        return a.sortKey < b.sortKey
    end)
    return entries, counts
end

-- People's counts without its people: a function of a row, { online, total },
-- always what the second return of People(CraftersOf(row, index), d) says.
-- The list's counts of the whole catalogue were 36 MB of garbage through
-- People (docs/MEMORY-AUDIT.md). Who a character is and who is online is
-- read once: a counter is for one index and one roster read, never kept longer.
-- Second return: whether that Armory id's person counts as online.
function Crafters.Counter(index, d)
    local OWN = {}                              -- the group of the player's own characters
    local groupOf, charOn, groupOn = {}, {}, {} -- by Armory id (group: false, not in the roster); by group
    local seen, lit, n = {}, {}, 0              -- by group: the last row it was counted in, and counted online in
    local function on(guid) return guid ~= nil and presence(d.latest(guid)) == "online" end
    local function resolve(id)
        local row = d.rowOf(id)
        if not row then
            groupOf[id] = false
            return false
        end
        local own = d.mine and d.mine(row.guid)
        local person = not own and d.personOf(row.guid) or nil
        local group = own and OWN or person or row
        if groupOn[group] == nil then
            local any = false
            if own then
                any = d.self ~= nil and on(d.self())
            elseif person then
                any = on(person.main.guid)
                for _, a in ipairs(person.alts or {}) do any = any or on(a.guid) end
            end
            groupOn[group] = any
        end
        groupOf[id], charOn[id] = group, on(row.guid)
        return group
    end
    return function(row)
        n = n + 1
        local online, total = 0, 0
        for _, spell in ipairs(row.spells) do
            local list = index[spell]
            for i = 1, list and #list or 0, 2 do
                local id = list[i]
                local group = groupOf[id]
                if group == nil then group = resolve(id) end
                if group then
                    if seen[group] ~= n then seen[group], total = n, total + 1 end
                    if lit[group] ~= n and (groupOn[group] or charOn[id]) then lit[group], online = n, online + 1 end
                end
            end
        end
        return { online = online, total = total }
    end, function(id)
        local group = groupOf[id]
        if group == nil then group = resolve(id) end
        return group and (groupOn[group] or charOn[id]) or false
    end
end

--------------------------------------------------------------------------------
-- The line: who can make it, for the chat (#136, docs/CRAFTERS-CHAT.md section 2)
--------------------------------------------------------------------------------

Crafters.LINE_BYTES = 255   -- the chat's limit, in bytes

-- A roster name can't open a chat escape: | doubled.
local function chatSafe(s) return (tostring(s):gsub("|", "||")) end
Crafters.ChatSafe = chatSafe

-- One reachable person, by the character a whisper reaches: online, that
-- character's own skill (never the best of another); on an alt, the person's
-- best, "alt", "alt ?" when the alt link is a guess.
local function personText(e, text)
    local name = chatSafe(e.target.name)
    if e.state == "online" then
        return text("CRAFTERS_LINE_SKILL", name, e.skills and e.skills[e.target.guid] or e.skill)
    end
    return text(e.guess and "CRAFTERS_LINE_ALT_GUESS" or "CRAFTERS_LINE_ALT", name, e.skill)
end

-- The line for an item: "[link] : 3 en ligne : A (300), B (295), C (290, alt).
-- 12 dans la guilde." head = { link, name }: the client's link, or nil before
-- the item is loaded; the plain name, used without a link or when the link
-- doesn't fit. people and counts are Crafters.People's; text(key, ...) the
-- communications' language (PP.LComm). At most maxBytes, every byte counted,
-- the link's markup included: names are dropped whole into "+N", nothing is
-- ever cut out of a link or the string. nil when nothing fits (Codex F7).
function Crafters.Line(head, people, counts, text, maxBytes)
    maxBytes = maxBytes or Crafters.LINE_BYTES
    local heads = {}
    if type(head.link) == "string" and head.link ~= "" then heads[#heads + 1] = head.link end
    if type(head.name) == "string" and head.name ~= "" then heads[#heads + 1] = chatSafe(head.name) end
    local shown = {}
    for _, e in ipairs(people) do
        if (e.state == "online" or e.state == "alt") and e.target and type(e.target.name) == "string" then
            shown[#shown + 1] = personText(e, text)
        end
    end
    for _, h in ipairs(heads) do
        if counts.total == 0 then
            local line = text("CRAFTERS_LINE_NOBODY", h)
            if #line <= maxBytes then return line end
        elseif counts.online == 0 or #shown == 0 then
            local line = text("CRAFTERS_LINE_NONE_ONLINE", h) .. " " .. text("CRAFTERS_LINE_TOTAL", counts.total)
            if #line <= maxBytes then return line end
        else
            local tail = " " .. text("CRAFTERS_LINE_TOTAL", counts.total)
            for k = #shown, 0, -1 do
                local list = table.concat(shown, ", ", 1, k)
                local rest = counts.online - k
                if rest > 0 then list = list .. (k > 0 and ", " or "") .. text("CRAFTERS_LINE_MORE", rest) end
                local line = text("CRAFTERS_LINE_ONLINE", h, counts.online, list) .. tail
                if #line <= maxBytes then return line end
            end
        end
    end
    return nil
end

--------------------------------------------------------------------------------
-- The list: search, profession, filters, sort (section 4)
--------------------------------------------------------------------------------

-- The columns a header sorts by; ties go by name, then by key.
Crafters.SORTS = { name = true, level = true, skill = true, online = true, crafters = true }
Crafters.DEFAULT_SORT = "name"

-- The rows the options keep, sorted. opts:
--   text      the folded search (d.fold), matched against the folded name
--   line      a skill line: only rows one of whose recipes is of it
--   known     only rows someone in the guild knows
--   online    only rows a crafter online can make (one playing an alt counts)
--   reagents  only rows one of whose recipes the bags can make (d.canMake(spell)),
--             tested together with `line` on each recipe
--   by, desc  the column and its direction (default: name, ascending)
-- d: name(row) (nil while it loads: such a row matches no search and sorts
-- last by name), fold(s), counts(row) ({ online, total }, nil without the
-- pack), canMake(spell), lineOf(spell).
function Crafters.List(cat, opts, d)
    opts = opts or {}
    local out = {}
    local text = opts.text and opts.text ~= "" and opts.text or nil
    for _, row in ipairs(cat.rows) do
        local keep = true
        if text then
            local name = d.name(row)
            keep = name ~= nil and d.fold(name):find(text, 1, true) ~= nil
        end
        if keep and (opts.line or opts.reagents) then
            keep = false
            for _, spell in ipairs(row.spells) do
                if (not opts.line or d.lineOf(spell) == opts.line) and (not opts.reagents or d.canMake(spell)) then
                    keep = true
                    break
                end
            end
        end
        if keep and (opts.known or opts.online) then
            local c = d.counts(row)
            keep = c ~= nil and (not opts.known or c.total > 0) and (not opts.online or c.online > 0)
        end
        if keep then out[#out + 1] = row end
    end
    local by = Crafters.SORTS[opts.by or ""] and opts.by or Crafters.DEFAULT_SORT
    local names = {}
    local function nameKey(row)
        local k = names[row]
        if k == nil then
            local n = d.name(row)
            k = n and d.fold(n) or false
            names[row] = k
        end
        return k
    end
    -- The counts read once a row, not at each comparison: 769,000 reads in one
    -- step of the memoire run #1082.
    local counted = {}
    if by == "online" or by == "crafters" then
        for _, row in ipairs(out) do
            local c = d.counts(row)
            counted[row] = c and (by == "online" and c.online or c.total) or nil
        end
    end
    local function value(row)
        if by == "level" then return row.level end
        if by == "skill" then return row.learn end
        return counted[row]
    end
    -- A name still loading sorts last in either direction.
    local function byName(a, b, desc)
        local ka, kb = nameKey(a), nameKey(b)
        if ka ~= kb then
            if ka == false then return false end
            if kb == false then return true end
            if desc then return ka > kb end
            return ka < kb
        end
        if desc then return a.key > b.key end
        return a.key < b.key
    end
    table.sort(out, function(a, b)
        if by ~= "name" then
            local va, vb = value(a), value(b)
            if va ~= vb then
                if va == nil then return false end      -- no value: last, either way
                if vb == nil then return true end
                if opts.desc then return va > vb end
                return va < vb
            end
            return byName(a, b)
        end
        return byName(a, b, opts.desc)
    end)
    return out
end

--------------------------------------------------------------------------------
-- The cache: rebuilt only when its source changes (Codex F7, F9)
--------------------------------------------------------------------------------

-- index(data): the index of an accepted pack, or nil for nil (the switch
-- off, the pack refused or past 30 days: every read goes through
-- Armory.Data, so a refused pack takes its index with it, freed here). Keyed
-- to the pack table it came from.
-- catalogue(lib): the catalogue of the library's active revision (results
-- are valid for one revision: rebuilt when Revision() changes).
-- release(): drops both (the kill switch).
function Crafters.NewCache()
    local cache = {}
    local packData, index, pairsN
    local libRev, catalogue
    function cache.index(data)
        if data == nil then
            packData, index, pairsN = nil, nil, nil
            return nil
        end
        if data ~= packData then
            index, pairsN = Crafters.Index(data.chars)
            packData = data
        end
        return index, pairsN
    end
    function cache.catalogue(lib)
        local rev = lib:Revision()
        if rev ~= libRev or not catalogue then
            catalogue = Crafters.Catalogue(lib:Recipes())
            libRev = rev
        end
        return catalogue
    end
    function cache.release()
        packData, index, pairsN, libRev, catalogue = nil, nil, nil, nil, nil
    end
    return cache
end
