-- Alts.lua: the alts detected by the addon (#5, docs/ALTS.md sections 1 to
-- 3). Pure: no client call, every input handed in. AltsLive.lua feeds it.
--
-- Three parts:
--   - Mine (section 1): this account's household, ParsePartoutDB.altsMine,
--     decided from local evidence only. Each character has a source:
--       account    logged in on this WoW account
--       altstable  AltStable says "self" (this WoW account)
--       bnet       Battle.net says its BattleTag is ours (another account)
--       altown     AltStable says "own-account" (another account, proven)
--       via        listed as direct (`d`) by a first-hand claim of one of
--                  the above (`from`)
--   - The claim (section 2): what the logged-in character says, an AL record
--     on the shared transport (Share.lua): `<main>@<mainAt>` then each member,
--     `d<guid>` on this WoW account (account, altstable) or `i<guid>` on
--     another (bnet, altown, via). GUIDs compact, "serverId-hex".
--   - Resolution (section 3): every client turns the guild's claims into
--     households, pairwise mutual cliques built greedily, and their mains.

ParsePartout = ParsePartout or {}
local Alts = {}
ParsePartout.Alts = Alts

Alts.VERSION = 1             -- altsMine's schema
Alts.CAP = 24                -- characters in a household, and members in a claim
Alts.FUTURE = 300            -- s: a mainAt further ahead of the server clock is refused
Alts.CHAR_TTL = 180 * 86400  -- s: a character in no complete roster for this long leaves `chars`

-- A source's strength: a stronger proof replaces a weaker one, never the
-- reverse. `d` on the wire for the sources on this WoW account.
Alts.RANK = { account = 5, altstable = 4, bnet = 3, altown = 2, via = 1 }
Alts.SAME_ACCOUNT = { account = true, altstable = true }

--------------------------------------------------------------------------------
-- GUIDs
--------------------------------------------------------------------------------

-- "Player-1-0000C001" <-> "1-0000C001".
function Alts.Compact(guid)
    return type(guid) == "string" and guid:match("^Player%-(%d+%-%x+)$") or nil
end
function Alts.Full(compact)
    if type(compact) ~= "string" or not compact:find("^%d+%-%x+$") then return nil end
    return "Player-" .. compact
end

--------------------------------------------------------------------------------
-- Mine
--------------------------------------------------------------------------------

-- altsMine, made whole: its tables present, unknown fields kept. A newer
-- schema's is left alone (AltsLive keeps a session copy then): returns the
-- table and whether it is newer.
function Alts.Normalize(m)
    if type(m) ~= "table" then m = {} end
    if type(m.v) == "number" and m.v > Alts.VERSION then return m, true end
    m.v = Alts.VERSION
    for _, k in ipairs({ "chars", "excluded", "revoked", "published" }) do
        if type(m[k]) ~= "table" then m[k] = {} end
    end
    if type(m.main) ~= "table" or type(m.main.at) ~= "number" or type(m.main.guid) ~= "string" then
        m.main = { guid = "-", at = 0 }
    end
    if type(m.rev) ~= "number" then m.rev = 0 end
    return m, false
end

local function sourceOf(m, guid)
    local c = m.chars[guid]
    return type(c) == "table" and Alts.RANK[c.src] and c.src or nil
end
Alts.SourceOf = sourceOf

-- Whether a character counts here: known, not excluded, not revoked.
function Alts.Counts(m, guid)
    return sourceOf(m, guid) ~= nil and m.excluded[guid] == nil and m.revoked[guid] == nil
end

-- The imports that came from `from`: dropped (its proof went, or it no
-- longer lists them). True when one went.
local function dropImports(m, from, keep)
    local gone = false
    for guid, c in pairs(m.chars) do
        if type(c) == "table" and c.src == "via" and c.from == from and not (keep and keep[guid]) then
            m.chars[guid] = nil
            gone = true
        end
    end
    return gone
end

-- The main back to automatic when it named that character.
local function unmain(m, guid, at)
    if m.main.guid == guid then
        m.main = { guid = "-", at = math.max(at or 0, m.main.at + 1) }
    end
end

-- A proof that a character is the player's. An excluded one is never
-- rediscovered; a revoked one only by Battle.net or by being logged in here.
-- A weaker proof never replaces a stronger one. Returns true when the
-- character or its source changed (the claim may change).
function Alts.Prove(m, guid, src, name, now, from)
    if not Alts.RANK[src] or type(guid) ~= "string" then return false end
    if m.excluded[guid] ~= nil then return false end
    if m.revoked[guid] ~= nil then
        if src ~= "bnet" and src ~= "account" then return false end
        m.revoked[guid] = nil
    end
    local c = m.chars[guid]
    if type(c) ~= "table" or not Alts.RANK[c.src] then
        m.chars[guid] = { name = name, src = src, seen = now, from = src == "via" and from or nil }
        return true
    end
    if type(name) == "string" then c.name = name end
    if Alts.RANK[src] <= Alts.RANK[c.src] then return false end
    c.src, c.from = src, nil              -- in place: unknown fields kept
    return true
end

-- Battle.net positively contradicts a character (section 1, F3): it and its
-- imports go, and it stays out until a new positive match. Only characters
-- proven from another account (bnet, altown, via) are revalidated.
function Alts.Revoke(m, guid, at)
    local src = sourceOf(m, guid)
    if src ~= "bnet" and src ~= "altown" and src ~= "via" then return false end
    m.revoked[guid] = at
    m.chars[guid] = nil
    dropImports(m, guid)
    unmain(m, guid, at)
    return true
end

-- "Pas à moi" (F2): excluded, its imports gone, never a main.
function Alts.Exclude(m, guid, at)
    if type(guid) ~= "string" or m.excluded[guid] ~= nil then return false end
    m.excluded[guid] = at
    dropImports(m, guid)
    unmain(m, guid, at)
    return true
end
-- Its undo.
function Alts.Include(m, guid)
    if m.excluded[guid] == nil then return false end
    m.excluded[guid] = nil
    return true
end

-- The player picks the main ("-": automatic). Stamped once, newer than the
-- one it replaces.
function Alts.SetMain(m, guid, now)
    if guid ~= "-" and not Alts.Counts(m, guid) then return false end
    m.main = { guid = guid, at = math.max(now, m.main.at + 1) }
    return true
end

-- Whether a main choice beats another: the newer, then the lower value ("-"
-- before any GUID, then the GUID text), so every account converges (F4).
local function beats(guid, at, other, otherAt)
    if at ~= otherAt then return at > otherAt end
    return guid < other
end
Alts.Beats = beats

-- A first-hand claim of one of this account's directly proven characters
-- (section 1, "Imported"): its `d` members come in as `via`, the ones it no
-- longer lists as `d` go, and its newer main is adopted. Nothing from a
-- `via`, an excluded or a revoked character. veto(guid), optional: Battle.net
-- positively contradicts a member, which is then revoked instead of imported,
-- whatever order the roster is checked in (Codex on #181). True when anything
-- changed.
function Alts.Absorb(m, from, claim, now, nameOf, veto)
    local src = sourceOf(m, from)
    if not src or src == "via" or not Alts.Counts(m, from) then return false end
    local changed, keep = false, {}
    for guid, how in pairs(claim.members) do
        if how == "d" and guid ~= from then
            if sourceOf(m, guid) == nil and m.revoked[guid] == nil and veto and veto(guid) then
                m.revoked[guid] = now
                changed = true
            else
                keep[guid] = true
                if Alts.Prove(m, guid, "via", nameOf and nameOf(guid), now, from) then changed = true end
            end
        end
    end
    if dropImports(m, from, keep) then changed = true end
    local main, at = claim.main, claim.mainAt
    if at > 0 and (main == "-" or (Alts.Counts(m, main))) and beats(main, at, m.main.guid, m.main.at) then
        m.main = { guid = main, at = at }
        changed = true
    end
    return changed
end

-- Characters seen in a complete roster at `now`; those in none for CHAR_TTL
-- go (never `self`). True when one went.
function Alts.Seen(m, inRoster, now, self)
    local gone = false
    for guid, c in pairs(m.chars) do
        if type(c) ~= "table" then
            m.chars[guid] = nil
        elseif inRoster(guid) then
            c.seen = now
        elseif guid ~= self and type(c.seen) == "number" and now - c.seen > Alts.CHAR_TTL then
            m.chars[guid] = nil
            gone = true
        end
    end
    return gone
end

--------------------------------------------------------------------------------
-- The claim
--------------------------------------------------------------------------------

-- The tokens a character publishes: its household in the roster (itself
-- first), or a withdrawal (`-@0`, itself alone) when it is excluded or off
-- the roster. inRoster(guid) is the current complete roster.
function Alts.Tokens(m, self, inRoster)
    local me = Alts.Compact(self)
    if not me then return nil end
    if m.excluded[self] ~= nil or not inRoster(self) or not Alts.Counts(m, self) then
        return { "-@0", "d" .. me }, true
    end
    local main = m.main.guid
    local mainTok = main == "-" and "-" or Alts.Compact(main)
    if not mainTok then mainTok, main = "-", "-" end
    local out = { mainTok .. "@" .. string.format("%d", m.main.at), (Alts.SAME_ACCOUNT[sourceOf(m, self)] and "d" or "i") .. me }
    local others = {}
    for guid in pairs(m.chars) do
        if guid ~= self and Alts.Counts(m, guid) and inRoster(guid) and Alts.Compact(guid) then
            others[#others + 1] = guid
        end
    end
    table.sort(others)
    for _, guid in ipairs(others) do
        if #out - 1 >= Alts.CAP then break end
        out[#out + 1] = (Alts.SAME_ACCOUNT[sourceOf(m, guid)] and "d" or "i") .. Alts.Compact(guid)
    end
    return out, false
end

-- The withdrawal alone: `-@0 d<self>`.
function Alts.Withdrawal(self)
    local me = Alts.Compact(self)
    return me and { "-@0", "d" .. me } or nil
end

-- The rev for these tokens: unchanged while the text is, else newer than any
-- before it and at least the server clock (section 2, "Time"). Kept in
-- altsMine (rev, text, wd: whether that text is a withdrawal).
function Alts.Stamp(m, tokens, now, withdrawal)
    local text = table.concat(tokens, " ")
    -- A withdrawal is a new rev even when its text is a lone character's
    -- claim (Codex on #181): its send must be recorded as a withdrawal.
    if text ~= m.text or (withdrawal == true) ~= (m.wd == true) then
        m.rev = math.max((m.rev or 0) + 1, now)
        m.text, m.wd = text, withdrawal == true
    end
    return m.rev
end

-- A received claim's tokens, or nil when invalid: the sender among its
-- members, at most CAP of them, each once, a mainAt no further than FUTURE
-- ahead of `now`. { main = "-" or GUID, mainAt, members = { [GUID] = "d"|"i" },
-- n }.
function Alts.Parse(tokens, sender, now)
    if type(tokens) ~= "table" or #tokens < 2 or #tokens > Alts.CAP + 1 then return nil end
    local mainTok, atText = tostring(tokens[1]):match("^([^@]+)@(%d+)$")
    if not mainTok or #atText > 13 then return nil end
    local mainAt = tonumber(atText)
    if not mainAt or mainAt > now + Alts.FUTURE then return nil end
    local main = mainTok == "-" and "-" or Alts.Full(mainTok)
    if not main then return nil end
    local members, n = {}, 0
    for i = 2, #tokens do
        local how, compact = tostring(tokens[i]):match("^([di])(.+)$")
        local guid = Alts.Full(compact)
        if not guid or members[guid] then return nil end
        members[guid], n = how, n + 1
    end
    if not members[sender] then return nil end
    return { main = main, mainAt = mainAt, members = members, n = n }
end

--------------------------------------------------------------------------------
-- Resolution
--------------------------------------------------------------------------------

-- Who is the automatic main: the highest rank (lowest index), the highest
-- level, then the name, then the GUID.
local function nameKey(r)
    local Directory = ParsePartout.Directory
    local n = type(r.name) == "string" and r.name or ""
    return Directory and Directory.Key(n) or n:lower()
end
function Alts.AutoFirst(a, b)
    if (a.rankIndex or 99) ~= (b.rankIndex or 99) then return (a.rankIndex or 99) < (b.rankIndex or 99) end
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
    local ka, kb = nameKey(a), nameKey(b)
    if ka ~= kb then return ka < kb end
    return a.guid < b.guid
end

-- claims: { [GUID] = { rev, claim = Alts.Parse's } }, the newest first-hand
-- claim per claimant, our own included; rows: { [GUID] = roster row }, the
-- current complete roster. Returns { list = { household... }, of = { [GUID]
-- = household } }; a household is { members = { GUID... } (sorted), set,
-- main = GUID, chosen = whether a claim chose it }. A character alone is in
-- none: its notes decide.
function Alts.Resolve(claims, rows)
    local order = {}
    for guid, c in pairs(claims) do
        if rows[guid] and type(c) == "table" and c.claim then order[#order + 1] = guid end
    end
    table.sort(order, function(a, b)
        local ra, rb = claims[a].rev or 0, claims[b].rev or 0
        if ra ~= rb then return ra > rb end
        return a < b
    end)
    local function agree(a, b)
        return claims[a].claim.members[b] ~= nil and claims[b].claim.members[a] ~= nil
    end
    local out = { list = {}, of = {} }
    local taken = {}
    for _, seed in ipairs(order) do
        if not taken[seed] then
            local h = { seed }
            for _, x in ipairs(order) do
                if #h >= Alts.CAP then break end
                if x ~= seed and not taken[x] then
                    local all = true
                    for _, y in ipairs(h) do
                        if not agree(x, y) then all = false break end
                    end
                    if all then h[#h + 1] = x end
                end
            end
            if #h >= 2 then
                local set = {}
                for _, g in ipairs(h) do taken[g], set[g] = true, true end
                table.sort(h)
                -- The main: the newest choice among its members' claims, when
                -- it names one of them (or automatic); else automatic.
                local bestGuid, bestAt
                for _, g in ipairs(h) do
                    local c = claims[g].claim
                    if c.mainAt > 0 and (not bestAt or beats(c.main, c.mainAt, bestGuid, bestAt)) then
                        bestGuid, bestAt = c.main, c.mainAt
                    end
                end
                local main, chosen
                if bestGuid and bestGuid ~= "-" and set[bestGuid] then
                    main, chosen = bestGuid, true
                else
                    local first
                    for _, g in ipairs(h) do
                        local r = rows[g]
                        if not first or Alts.AutoFirst(r, rows[first]) then first = g end
                    end
                    main, chosen = first, false
                end
                local hh = { members = h, set = set, main = main, chosen = chosen }
                out.list[#out.list + 1] = hh
                for _, g in ipairs(h) do out.of[g] = hh end
            end
        end
    end
    table.sort(out.list, function(a, b) return a.main < b.main end)
    return out
end

return Alts
