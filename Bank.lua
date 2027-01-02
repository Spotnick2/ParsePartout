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
-- PR C adds the snapshot on the wire (Payload, Identity, Newer) and who may
-- see a bank (MaySee); BankLive.lua carries it.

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
-- suffix. On Forever a suffix is a bonus ID (CORE-BANK.md 7.1, V1): field 13
-- is the bonus count, the IDs follow; the 7th field is always empty, and a
-- modifier (1:28:<n>) may come after the bonus list. Over 82 143 measured
-- links the count was never above 1: the first bonus ID is the suffix. Nil
-- for anything else.
function Bank.ItemKey(link)
    if type(link) ~= "string" then return nil end
    local s = link:match("|Hitem:([%-%d:]+)|h") or link:match("^item:([%-%d:]+)$")
    if not s then return nil end
    local f = {}
    for n in (s .. ":"):gmatch("([%-%d]*):") do f[#f + 1] = tonumber(n) or 0 end
    local id, suffix = f[1], ((f[13] or 0) >= 1 and f[14]) or 0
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

--------------------------------------------------------------------------------
-- PR C: a snapshot on the wire (section 6). Its contents are a payload of
-- space-separated tokens, canonical (the same snapshot always gives the same
-- text), numbers in base 36 to fit a worst-case bank (F9):
--   s<name>          the guild it was recorded in, EncodeName'd
--   m<money>|m-      its gold in copper, or unknown
--   <id>[.<suffix>][*<count>]   one per item key, sorted; the count left out
--                    when it is 1
-- Its hash covers the store key (the bank and, for the guild's, the rank) and
-- the payload, so `src` too (F2). Its identity, what a client announces:
--   g<rank>.<at>.<by>.<hash>             Parse Partout's bank, per rank
--   <team>.<at>.<by>.<hash>.<srctag>     a core's; srctag, the hash of the
--                                        guild's NameKey, says which guild
-- `by` is the recorder's GUID without "Player-".
--------------------------------------------------------------------------------

Bank.MAX_KEYS = 8 * Bank.SLOTS     -- 784: every slot of every tab a different item
Bank.MAX_LINES = 40                -- BD lines a snapshot may take (F9)
Bank.MAX_ENTRIES = 14              -- identities one BK record carries: 6 cores, 8 ranks
Bank.MAX_COUNT = 1e7

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
function Bank.B36(n)
    n = math.floor(n)
    if n == 0 then return "0" end
    local neg = n < 0
    if neg then n = -n end
    local t = {}
    while n > 0 do
        local r = n % 36
        t[#t + 1] = DIGITS:sub(r + 1, r + 1)
        n = (n - r) / 36
    end
    return (neg and "-" or "") .. table.concat(t):reverse()
end
function Bank.UnB36(s)
    if type(s) ~= "string" or not s:find("^%-?[0-9a-z]+$") or #s > 10 then return nil end
    if s:sub(1, 1) == "-" then
        local n = tonumber(s:sub(2), 36)
        return n and -n or nil
    end
    return tonumber(s, 36)
end

-- A 32-bit hash of a text, in base 36 (at most 7 characters).
function Bank.Hash(text)
    local h = 5381
    for i = 1, #text do h = (h * 33 + text:byte(i)) % 4294967296 end
    return Bank.B36(h)
end

-- The tag that names a core's bank guild in its identity.
function Bank.SourceTag(name)
    local k = Bank.NameKey(name)
    return k and Bank.Hash(k) or nil
end

local function compact(guid)
    return type(guid) == "string" and guid:match("^Player%-(%d+%-%x+)$") or nil
end

-- An item key's token, or nil.
local function itemToken(key, count)
    local id, suffix = key:match("^(%d+):?(%-?%d*)$")
    id = tonumber(id)
    if not id or id <= 0 or type(count) ~= "number" or count < 1 or count > Bank.MAX_COUNT
        or count ~= math.floor(count) then return nil end
    local t = Bank.B36(id)
    if suffix ~= "" then t = t .. "." .. Bank.B36(tonumber(suffix)) end
    if count ~= 1 then t = t .. "*" .. Bank.B36(count) end
    return t
end

-- The snapshot's payload, or nil (an item key or count it can't carry).
function Bank.Payload(snap)
    if type(snap) ~= "table" or type(snap.src) ~= "string" or type(snap.items) ~= "table" then return nil end
    local tokens = {}
    for key, count in pairs(snap.items) do
        local t = type(key) == "string" and itemToken(key, count)
        if not t then return nil end
        tokens[#tokens + 1] = t
    end
    if #tokens > Bank.MAX_KEYS then return nil end
    table.sort(tokens)
    local money = type(snap.money) == "number" and snap.money >= 0 and snap.money == math.floor(snap.money)
        and ("m" .. Bank.B36(snap.money)) or "m-"
    table.insert(tokens, 1, money)
    table.insert(tokens, 1, "s" .. Bank.EncodeName(snap.src))
    return table.concat(tokens, " ")
end

-- A payload read back: { src, money (or nil), items }, or nil when anything
-- in it is malformed, repeated or out of range.
function Bank.ParsePayload(text)
    if type(text) ~= "string" then return nil end
    local tokens = {}
    for tok in text:gmatch("%S+") do
        tokens[#tokens + 1] = tok
        if #tokens > Bank.MAX_KEYS + 2 then return nil end
    end
    local src = tokens[1] and tokens[1]:match("^s(.+)$")
    src = src and Bank.DecodeName(src)
    local clean = src and Bank.CleanName(src)
    if not clean or clean ~= src then return nil end
    local m = tokens[2] and tokens[2]:match("^m(.+)$")
    if not m then return nil end
    local money
    if m ~= "-" then
        money = Bank.UnB36(m)
        if not money or money < 0 then return nil end
    end
    local items, last = {}, nil
    for i = 3, #tokens do
        local tok = tokens[i]
        if last and tok <= last then return nil end    -- canonical: sorted, no repeat
        last = tok
        local id, suffix, count = tok:match("^([0-9a-z]+)%.?(%-?[0-9a-z]*)%*?([0-9a-z]*)$")
        id = Bank.UnB36(id)
        local n = count == "" and 1 or Bank.UnB36(count)
        if not id or id <= 0 or not n or n < 1 or n > Bank.MAX_COUNT or (count ~= "" and n == 1) then return nil end
        local key = tostring(id)
        if suffix ~= "" then
            local s = Bank.UnB36(suffix)
            if not s or s == 0 then return nil end
            key = key .. ":" .. tostring(s)
        end
        if items[key] or itemToken(key, n) ~= tok then return nil end
        items[key] = n
    end
    return { src = src, money = money, items = items }
end

-- The payload's chunks for BD lines (each fits one line with the largest
-- header), or nil when it takes more than MAX_LINES.
function Bank.Chunks(hash, payload)
    local Wire = PP.Wire
    local function fits(chunk)
        return Wire.Encode("BD", hash, Bank.MAX_LINES .. "/" .. Bank.MAX_LINES, chunk) ~= nil
    end
    local out, cur = {}, nil
    for tok in payload:gmatch("%S+") do
        local try = cur and (cur .. " " .. tok) or tok
        if fits(try) then
            cur = try
        else
            if not cur or not fits(tok) then return nil end
            out[#out + 1] = cur
            cur = tok
            if #out >= Bank.MAX_LINES then return nil end
        end
    end
    if cur then out[#out + 1] = cur end
    if #out > Bank.MAX_LINES then return nil end
    return out
end

-- Whether an identity's payload can be sent whole: worked out once, as an
-- identity never changes (an announcement asks at every roster change).
function Bank.Fits(id)
    if id.fits == nil then id.fits = Bank.Chunks(id.hash, id.payload) ~= nil end
    return id.fits
end

-- A snapshot's identity: { key, bank, rank, team, at, by, hash, tag, text,
-- payload }, or nil when it can't be carried. Memoised per snapshot table
-- and its stamp and gold (the recorder updates those in place).
local memo = setmetatable({}, { __mode = "k" })
function Bank.Identity(snap)
    if type(snap) ~= "table" then return nil end
    local m = memo[snap]
    if m and m.at == snap.at and m.money == snap.money then return m.id end
    local by, at = compact(snap.by), snap.at
    local team = Bank.TeamOf(snap.bank)
    local guild = snap.bank == Bank.GUILD and type(snap.rank) == "number" and snap.rank >= 0
    local id
    if by and type(at) == "number" and at > 0 and at == math.floor(at) and (team or guild) then
        local payload = Bank.Payload(snap)
        if payload then
            local key = Bank.StoreKey(snap)
            local hash = Bank.Hash(key .. "\n" .. payload)
            local tag = team and Bank.SourceTag(snap.src) or nil
            local text = (team or ("g" .. snap.rank)) .. "." .. Bank.B36(at) .. "." .. by .. "." .. hash
                .. (tag and ("." .. tag) or "")
            id = { key = key, bank = snap.bank, rank = guild and snap.rank or nil, team = team, at = at,
                   by = snap.by, hash = hash, tag = tag, text = text, payload = payload }
        end
    end
    memo[snap] = { at = snap.at, money = snap.money, id = id }
    return id
end

-- An announced identity read back, or nil. A stamp more than FUTURE s ahead
-- of `now` is refused.
function Bank.ParseEntry(text, now)
    if type(text) ~= "string" or #text > 120 then return nil end
    local where, at, by, hash, tag = text:match("^(%w+)%.([0-9a-z]+)%.(%d+%-%x+)%.([0-9a-z]+)%.?([0-9a-z]*)$")
    if not where then return nil end
    at = Bank.UnB36(at)
    if not at or at <= 0 or #hash > 7 or (type(now) == "number" and at > now + Bank.FUTURE) then return nil end
    local e = { at = at, by = "Player-" .. by, hash = hash, text = text }
    local rank = where:match("^g(%d+)$")
    if rank then
        if tag ~= "" then return nil end
        e.bank, e.rank = Bank.GUILD, tonumber(rank)
        e.key = Bank.GUILD .. "#" .. e.rank
    else
        if not teamKnown(where) or tag == "" or #tag > 7 then return nil end
        e.bank, e.team, e.tag = Bank.CoreBank(where), where, tag
        e.key = e.bank
    end
    return e
end

-- Whether identity `a` wins over `b` (section 6, F7): the newer stamp; equal
-- stamps, the lower recorder, then the lower hash. Nothing wins over itself.
function Bank.Newer(a, b)
    if not a then return false end
    if not b then return true end
    if a.at ~= b.at then return a.at > b.at end
    if a.by ~= b.by then return a.by < b.by end
    return a.hash < b.hash
end

-- Whether a character may see a bank (section 3), by a model: Parse Partout's
-- bank of rank r, a character of rank index r (its own, F6); a core's, a
-- character whose person the directory lists among that core's leaders or
-- raiders, never through a guessed note link (F6).
function Bank.MaySee(model, guid, key)
    local c = type(model) == "table" and model.charOf and model.charOf[guid]
    if not c then return false end
    local rank = type(key) == "string" and key:match("^guild#(%d+)$")
    if rank then return c.rankIndex == tonumber(rank) end
    local team = Bank.TeamOf(key)
    if not team or c.linkGuess then return false end
    local p = model.personOf[guid]
    local t = model.teams and model.teams[team]
    if not p or not t then return false end
    for _, list in ipairs({ t.leaders, t.raiders }) do
        for _, q in ipairs(list) do if q == p then return true end end
    end
    return false
end

return Bank
