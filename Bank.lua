-- Bank.lua: the core banks' and the guild bank's pure core (#189,
-- docs/CORE-BANK.md). Loadable alone in tests: it reads the directory's model
-- and calls nothing of the client.
--
-- PR B (recording only) uses:
--   - the banks: "guild" (Parse Partout's own) and "core:<team>" (a core's
--     bank guild), section 3;
--   - the bank guild a core uses (section 4): DEFAULT_GUILD, the core's own
--     name, unless its lead names another (a BG record, "-" for none);
--     AuthorOf, who may name it (F14); Resolve, each team's guild and the
--     table the bank alt reads (bankSources);
--   - a snapshot (section 5): ItemKey, StoreKey, Replaces.
-- PR C adds the encoding, the identity and the transfer.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Bank = {}
PP.Bank = Bank

Bank.GUILD = "guild"
-- A core's bank guild by default: the core's own name (the owner,
-- 2026-12-17). The guild's own names, never the player's language.
Bank.DEFAULT_GUILD = {
    gris = "Parse Gris", orange = "Parse Orange", bleu = "Parse Bleu",
    mauve = "Parse Mauve", noir = "Parse Noir", vert = "Parse Vert",
}
Bank.NAME_MAX = 24        -- a guild name's characters, as the client allows
Bank.FUTURE = 300         -- s: a stamp further ahead of the server clock is refused
Bank.SLOTS = 98           -- a tab's slots (MAX_GUILDBANK_SLOTS_PER_TAB)

local function teamKnown(team)
    local D = PP.Directory
    return type(team) == "string" and D ~= nil and D.TEAM[team] ~= nil
end

function Bank.CoreBank(team) return "core:" .. team end
function Bank.TeamOf(bank)
    local t = type(bank) == "string" and bank:match("^core:(%l+)$") or nil
    return teamKnown(t) and t or nil
end

--------------------------------------------------------------------------------
-- Names on the wire (F4): Wire escapes no space and Share splits on them, so a
-- guild name is percent-encoded: "%", "@", spaces and control characters.
--------------------------------------------------------------------------------

function Bank.EncodeName(s)
    return (s:gsub("[%%@%s%c]", function(c) return string.format("%%%02X", c:byte()) end))
end

-- The name, or nil for a malformed one (a "%" not followed by two hex digits).
function Bank.DecodeName(s)
    if type(s) ~= "string" or s:gsub("%%%x%x", ""):find("%%") then return nil end
    return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

-- A guild name's key, for matching (Codex on #192): a lead may type "coffre
-- azur" for the client's "Coffre Azur". ASCII and the Latin-1 capitals in
-- UTF-8 (À to Þ, not ×) lowered; nothing else folded, so two guilds stay two.
function Bank.NameKey(name)
    if type(name) ~= "string" then return nil end
    return (name:lower():gsub("\195([\128-\158])", function(c)
        if c == "\151" then return nil end
        return "\195" .. string.char(c:byte() + 32)
    end))
end

-- A name a lead may give: trimmed, not empty, at most NAME_MAX characters
-- (UTF-8 counted as the client counts them), no control character. Nil and
-- why otherwise.
function Bank.CleanName(s)
    if type(s) ~= "string" then return nil, "empty" end
    s = s:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
    if s == "" then return nil, "empty" end
    if s:find("%c") then return nil, "invalid" end
    local chars = select(2, s:gsub("[^\128-\191]", ""))
    if chars > Bank.NAME_MAX then return nil, "long" end
    return s
end

--------------------------------------------------------------------------------
-- The BG record (section 4): `<team> <name>@<at>`, or `<team> -@<at>` for an
-- explicit clear ("no bank guild for that core, whatever the default").
--------------------------------------------------------------------------------

-- name: a guild name, or false for the clear.
function Bank.ChoiceTokens(team, name, at)
    return { team, (name and Bank.EncodeName(name) or "-") .. "@" .. string.format("%d", at) }
end

-- { team, name (string or false), at } or nil. A stamp more than FUTURE s
-- ahead of `now` is refused.
function Bank.ParseChoice(tokens, now)
    if type(tokens) ~= "table" or #tokens ~= 2 then return nil end
    local team = tokens[1]
    if not teamKnown(team) then return nil end
    local enc, atText = tostring(tokens[2]):match("^([^@]+)@(%d+)$")
    if not enc or #atText > 13 then return nil end
    local at = tonumber(atText)
    if type(now) == "number" and at > now + Bank.FUTURE then return nil end
    if enc == "-" then return { team = team, name = false, at = at } end
    local name = Bank.DecodeName(enc)
    if not name or Bank.CleanName(name) ~= name then return nil end
    return { team = team, name = name, at = at }
end

--------------------------------------------------------------------------------
-- Who may name a core's bank guild (F14): a leader rank of its own, and its
-- team from its own note: `c.leads` in an addon household; for a notes-only
-- person, `p.leads` only when the character IS the person's main. A Member
-- linked by a note to a lead shares that lead's p.leads, and never gains the
-- right through it. Stricter than CoreInvite's team choice, and apart from it.
--------------------------------------------------------------------------------

-- The team that character may name the bank guild of, or nil.
function Bank.AuthorOf(model, guid)
    if type(model) ~= "table" or type(guid) ~= "string" then return nil end
    local c = model.charOf and model.charOf[guid]
    local p = model.personOf and model.personOf[guid]
    if not c or not p then return nil end
    if PP.Directory.RoleOf(c.rank, c.rankIndex) ~= "leader" then return nil end
    local team
    if p.household then
        team = c.leads
    elseif p.main and p.main.guid == guid then
        team = p.leads
    end
    return teamKnown(team) and team or nil
end

--------------------------------------------------------------------------------
-- Resolution, per team (F5): among the choices of the characters AuthorOf
-- makes that team's authors, the newest `at` wins, then the lower author
-- GUID; none, the default. Refused (F2): Parse Partout itself, and a guild two
-- teams name (both fail closed until one changes). Names compare without
-- case for the refusals.
--------------------------------------------------------------------------------

-- choices: { [guid] = { team, name, at } } (first-hand, ours included).
-- Returns teams, { [team] = { name (string, or false: none), at, by (nil:
-- the default), refused ("home" or "twice") } }, and sources, the bank
-- alt's table: { [guild name] = { team, at } }, refused and cleared ones
-- left out. Keyed by Bank.NameKey, each with its name as the lead wrote it
-- ({ team, at, name }), so the vault's lookup matches whatever the case.
function Bank.Resolve(model, choices)
    local best = {}
    for guid, ch in pairs(choices or {}) do
        if type(ch) == "table" and Bank.AuthorOf(model, guid) == ch.team then
            local b = best[ch.team]
            if not b or ch.at > b.at or (ch.at == b.at and guid < b.by) then
                best[ch.team] = { name = ch.name, at = ch.at, by = guid }
            end
        end
    end
    local teams, count = {}, {}
    local home = Bank.NameKey(PP.Directory.GUILD_NAME)
    for _, t in ipairs(PP.Directory.TEAMS) do
        local e = best[t.key] or { name = Bank.DEFAULT_GUILD[t.key] or false, at = 0 }
        teams[t.key] = e
        if e.name then
            local k = Bank.NameKey(e.name)
            if k == home then e.refused = "home" end
            count[k] = (count[k] or 0) + 1
        end
    end
    local sources = {}
    for _, t in ipairs(PP.Directory.TEAMS) do
        local e = teams[t.key]
        if e.name and not e.refused and count[Bank.NameKey(e.name)] > 1 then e.refused = "twice" end
        if e.name and not e.refused then sources[Bank.NameKey(e.name)] = { team = t.key, at = e.at, name = e.name } end
    end
    return teams, sources
end

--------------------------------------------------------------------------------
-- Snapshots (section 5): { v, bank, src (the guild's name), at, by (the
-- recorder's GUID), rank (its rank index), money, items = { [key] = count } }.
--------------------------------------------------------------------------------

Bank.SNAPSHOT = 1

-- An item's key from its link: its ID, plus ":<suffix>" when it has a random
-- suffix (the item string's 7th field). Nil for anything else.
function Bank.ItemKey(link)
    if type(link) ~= "string" then return nil end
    local s = link:match("|Hitem:([%-%d:]+)|h") or link:match("^item:([%-%d:]+)$")
    if not s then return nil end
    local f = {}
    for n in (s .. ":"):gmatch("([%-%d]*):") do f[#f + 1] = tonumber(n) or 0 end
    local id, suffix = f[1], f[7] or 0
    if type(id) ~= "number" or id <= 0 then return nil end
    if suffix ~= 0 then return string.format("%d:%d", id, suffix) end
    return string.format("%d", id)
end

-- Where a snapshot is kept in ParsePartoutDB.banks: one per core bank, and
-- one per recorder rank for the guild's (section 3, F3).
function Bank.StoreKey(snap)
    if snap.bank == Bank.GUILD then return Bank.GUILD .. "#" .. tostring(snap.rank) end
    return snap.bank
end

local function hasItems(snap) return type(snap) == "table" and type(snap.items) == "table" and next(snap.items) ~= nil end
Bank.HasItems = hasItems

-- Whether `new` replaces `old` in the store: never an empty one over one
-- with items (an unfilled cache reads empty); else the newer stamp.
function Bank.Replaces(old, new)
    if type(old) ~= "table" then return true end
    if hasItems(old) and not hasItems(new) then return false end
    return (new.at or 0) >= (old.at or 0)
end

-- Distinct items and their total, for a summary.
function Bank.Count(snap)
    local keys, total = 0, 0
    for _, n in pairs(type(snap) == "table" and snap.items or {}) do
        keys, total = keys + 1, total + n
    end
    return keys, total
end

return Bank
