-- AltsLive.lua: the alts on the client (#5, docs/ALTS.md). Alts.lua's rules
-- fed with this client's evidence, and its AL record on the shared transport
-- (ShareLive.lua, topic "AL", saved in ParsePartoutDB.altsClaims).
--
-- The evidence (section 1), checked out of combat on each complete roster
-- read, on Battle.net's friend events (one pass a second at most) and at
-- CHECKS s after login:
--   - account: the logged-in character, and the account's craftersOwn;
--   - altstable / altown: AltStable's provenance, "self" / "own-account";
--   - bnet: an online guildmate whose BattleTag is ours (API.BnetMatch); a
--     positively different one revokes a bnet, altown or via character;
--   - via: the `d` members of a first-hand claim of a directly proven one.
-- Its switch, `alts`, on by default: off, nothing is received or recorded,
-- and each character of the account sends one withdrawal, once, if it ever
-- published (section 2, "Withdrawal").
--
-- Live.Households() is the guild's households (Alts.Resolve) for the
-- directory; Live.OnChange(fn) hears when they may have changed.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local Alts = PP.Alts
local Live = {}
PP.AltsLive = Live

Live.CHECKS = { 60, 180, 600, 1200 }   -- s after login: a Battle.net pass
Live.COALESCE = 1                      -- s: a burst of friend events or changes is one

local mine                   -- altsMine in use (a session copy when the saved one is newer)
local handle                 -- the AL topic's handle
local rowsSet, rowsByGuid    -- the current complete roster, nil without one
local parsed = {}            -- GUID -> { text, rev, claim }: the records parsed
local households, dirty = nil, true
local listeners = {}
local passQueued, passDeferred, notifyQueued = false, false, false
local sessionSent, firstQueued = false, false   -- a claim of ours left this session; our first one's timer
local firstMissed = false    -- the transport's first send found nothing to say (no complete roster yet)

function Live.On() return PP.db ~= nil and PP.db.alts ~= false end

local function now() return GetServerTime() end

local function copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = copy(v) end
    return out
end

-- altsMine, made whole on first use. A newer schema's is read only: the
-- session works on a copy (section 1).
function Live.Mine()
    if mine then return mine end
    if type(PP.db) ~= "table" then return nil end
    local m, newer = Alts.Normalize(rawget(PP.db, "altsMine"))
    if newer then
        local c = copy(m)
        c.v = nil
        mine = Alts.Normalize(c)
    else
        rawset(PP.db, "altsMine", m)
        mine = m
    end
    return mine
end

local function inRoster(guid) return rowsSet ~= nil and rowsSet[guid] == true end
local function nameOf(guid)
    local r = rowsByGuid and rowsByGuid[guid]
    return r and r.name or nil
end

-- Whether this character's last published claim is still live: a
-- withdrawal is owed for it (section 2).
local function owes(m, self)
    local p = m.published[self]
    return type(p) == "table" and not p.withdrawn
end

-- What this character says now, { rev, tokens }, or nil (nothing to say).
local function claim()
    local m, self = Live.Mine(), API.PlayerGuid()
    if not m or not self or not rowsSet then return nil end
    local tokens, wd
    if Live.On() then
        tokens, wd = Alts.Tokens(m, self, inRoster)
    else
        tokens, wd = Alts.Withdrawal(self), true
    end
    if not tokens or (wd and not owes(m, self)) then return nil end
    return { rev = Alts.Stamp(m, tokens, now(), wd), tokens = tokens }
end
local function claimOrMiss()
    local c = claim()
    if not c and not sessionSent then firstMissed = true end
    return c
end

-- One of this account's own characters' claims, as it last went out
-- (altsMine.published), parsed once per text (#187).
local ownParsed = {}
local function ownClaim(guid, p)
    local o = ownParsed[guid]
    if o and o.text == p.text and o.rev == p.rev then return o.claim end
    local tokens = {}
    for tok in p.text:gmatch("%S+") do tokens[#tokens + 1] = tok end
    o = { text = p.text, rev = p.rev, claim = Alts.Parse(tokens, guid, now()) }
    ownParsed[guid] = o
    return o.claim
end

-- A guildmate's saved claim, parsed once per text.
local function claimOf(guid)
    local r = handle and handle.Record(guid)
    if type(r) ~= "table" or type(r.text) ~= "string" then
        parsed[guid] = nil
        return nil
    end
    local p = parsed[guid]
    if p and p.text == r.text and p.rev == r.rev then return p end
    local tokens = {}
    for tok in r.text:gmatch("%S+") do tokens[#tokens + 1] = tok end
    p = { text = r.text, rev = r.rev, claim = Alts.Parse(tokens, guid, now()) }
    parsed[guid] = p
    return p
end

local function notify()
    if notifyQueued then return end
    notifyQueued = true
    C_Timer.After(Live.COALESCE, function()
        notifyQueued = false
        for _, fn in ipairs(listeners) do
            local ok, err = pcall(fn)
            if not ok then API.Fail("alts:listener", err) end
        end
    end)
end
function Live.OnChange(fn) listeners[#listeners + 1] = fn end

-- Something this account decides changed: the claim is sent again (10 s
-- later) when its text did, and the households are worked out again.
-- Until a claim of ours has left this session, the transport's first send
-- (FIRST_MIN to FIRST_MAX s after the loading screen) carries it. Only when
-- that one found nothing to say does a change get its own jittered first
-- send (Codex on #181), so clients logging in together don't send together.
local function changed()
    if sessionSent then handle.Changed() return end
    if not firstMissed or firstQueued then return end
    firstQueued = true
    local Share = PP.Share
    C_Timer.After(Share.FIRST_MIN + math.random() * (Share.FIRST_MAX - Share.FIRST_MIN), function()
        firstQueued = false
        if not sessionSent then handle.Changed() end
    end)
end

local function touched()
    dirty = true
    local m, self = Live.Mine(), API.PlayerGuid()
    if handle and m and self and rowsSet and Live.On() then
        local tokens = Alts.Tokens(m, self, inRoster)
        if tokens and table.concat(tokens, " ") ~= m.text then changed() end
    end
    notify()
end

-- Battle.net positively says an online member is someone else's: a new
-- import is refused and revoked (Codex on #181).
local function veto(guid)
    local r = rowsByGuid and rowsByGuid[guid]
    return r ~= nil and r.online == true and API.BnetMatch(guid) == "other"
end

-- One character's evidence (section 1). row: its roster row. True when the
-- household changed.
local function check(guid, row)
    local m = Live.Mine()
    local t = now()
    local name = row and row.name
    local changed = false
    if guid == API.PlayerGuid() then changed = Alts.Prove(m, guid, "account", name, t) or changed end
    local kind = API.AltStableKind(guid)
    if kind == "self" then
        changed = Alts.Prove(m, guid, "altstable", name, t) or changed
    elseif kind == "own-account" then
        changed = Alts.Prove(m, guid, "altown", name, t) or changed
    end
    if row and row.online then
        local bn = API.BnetMatch(guid)
        if bn == "match" then
            changed = Alts.Prove(m, guid, "bnet", name, t) or changed
        elseif bn == "other" then
            changed = Alts.Revoke(m, guid, t) or changed
        end
    end
    local src = Alts.SourceOf(m, guid)
    if src and src ~= "via" and Alts.Counts(m, guid) then
        local p = claimOf(guid)
        if p and p.claim then changed = Alts.Absorb(m, guid, p.claim, t, nameOf, veto) or changed end
    end
    return changed
end

-- Every member checked: never in combat (then once it ends), never without
-- a complete roster or with the switch off.
local function pass()
    if not Live.On() or not rowsSet or not Live.Mine() then return end
    if API.InCombat() then passDeferred = true return end
    passDeferred = false
    local m, changed = Live.Mine(), false
    local own = rawget(PP.db, "craftersOwn")
    if type(own) == "table" then
        for guid, yes in pairs(own) do
            if yes == true and inRoster(guid) then
                changed = Alts.Prove(m, guid, "account", nameOf(guid), now()) or changed
            end
        end
    end
    for guid, row in pairs(rowsByGuid) do
        changed = check(guid, row) or changed
    end
    if changed then touched() end
end
Live.Pass = pass

local function queuePass()
    if passQueued then return end
    passQueued = true
    C_Timer.After(Live.COALESCE, function()
        passQueued = false
        pass()
    end)
end

-- The guild's households now (Alts.Resolve), our own current claim among
-- the claims (F9); nil with the switch off or without a complete roster.
function Live.Households()
    if not Live.On() or not rowsSet or not handle then return nil end
    local m = Live.Mine()
    if households and m and (households.rev ~= m.rev or households.text ~= m.text) then dirty = true end
    if dirty or not households then
        local claims = {}
        for guid in pairs(handle.Records()) do
            if rowsSet[guid] then
                local p = claimOf(guid)
                if p and p.claim then claims[guid] = { rev = p.rev, claim = p.claim } end
            end
        end
        local self = API.PlayerGuid()
        -- This account's other characters' claims as they went out (#187):
        -- a client never hears its own lines, so without them its own
        -- household would never be confirmed here, though guildmates hold
        -- those very claims. Never one the player excluded since (F2), nor
        -- one retired by a departure.
        for guid, p in pairs(m and m.published or {}) do
            if type(p) == "table" and not p.withdrawn and not p.left and m.excluded[guid] == nil
               and type(p.text) == "string" and type(p.rev) == "number" then
                local c = ownClaim(guid, p)
                if c then claims[guid] = { rev = p.rev, claim = c } end
            end
        end
        if m and self and rowsSet[self] then
            -- Our claim at the rev it goes out with (Codex on #181): stamped
            -- now, so the send that follows carries the same rev.
            local tokens, wd = Alts.Tokens(m, self, inRoster)
            local c = tokens and Alts.Parse(tokens, self, now())
            if c then claims[self] = { rev = Alts.Stamp(m, tokens, now(), wd), claim = c } end
        end
        households = Alts.Resolve(claims, rowsByGuid)
        households.rev, households.text = m and m.rev, m and m.text
        dirty = false
    end
    return households
end

-- What the directory merges (Directory.Build's `links`, #5 section 3): the
-- households, the player's own excluded characters (no note joins them on
-- this client), and `sig`, a text that changes exactly when they do
-- (Roster.Relink). Empty with the switch off: notes alone.
function Live.Links()
    local out = { list = {}, isolated = {}, sig = "" }
    local h = Live.Households()
    if not h then return out end
    local parts = {}
    for _, hh in ipairs(h.list) do
        out.list[#out.list + 1] = hh
        parts[#parts + 1] = hh.main .. "=" .. table.concat(hh.members, ",")
    end
    local m = Live.Mine()
    local ex = {}
    for guid in pairs(m and m.excluded or {}) do
        out.isolated[guid] = true
        ex[#ex + 1] = guid
    end
    table.sort(ex)
    if #parts > 0 or #ex > 0 then out.sig = table.concat(parts, ";") .. "|" .. table.concat(ex, ",") end
    return out
end

handle = PP.ShareLive.Topic({
    code = "AL", saved = "altsClaims",
    receiving = Live.On,
    claim = claimOrMiss,
    accept = function(guid, _, tokens) return Alts.Parse(tokens, guid, now()) ~= nil end,
    changed = function(guid)
        parsed[guid] = nil
        dirty = true
        local m = Live.Mine()
        if m and Live.On() and rowsByGuid and rowsByGuid[guid] and check(guid, rowsByGuid[guid]) then
            touched()
        else
            notify()
        end
    end,
    sent = function(rev)
        sessionSent = true
        local m, self = Live.Mine(), API.PlayerGuid()
        if m and self and rev == m.rev then m.published[self] = { rev = rev, withdrawn = m.wd == true, text = m.text } end
    end,
})

-- The switch (Settings.SetAlts): on, the next pass and claim; off, the
-- withdrawal (claim() gives it) and notes alone in the directory.
function Live.Toggled()
    households, dirty = nil, true
    handle.Toggled()
    if Live.On() then queuePass() end
    notify()
end

-- The Options page's list (PR D, docs/ALTS.md section 5): the player's
-- characters on the latest complete roster, the excluded ones too, this one
-- first, then by name. Each: guid, name, classToken, online, src, from (the
-- name its import came through) and state: "self", "confirmed" (its own
-- claim lists this one back: one household), "detected" or "excluded" (an
-- excluded one stays listed, for its undo, even once its entry has gone; a
-- revoked one has no entry: never listed). Then the saved main
-- ("-": automatic). Nil before a complete read or with the switch off.
function Live.Characters()
    local m, self = Live.Mine(), API.PlayerGuid()
    if not Live.On() or not m or not rowsByGuid or not self then return nil end
    local h = Live.Households()
    local home = h and h.of[self]
    local seen, out = {}, {}
    local function add(guid)
        local row = rowsByGuid[guid]
        if seen[guid] or not row then return end
        local c = m.chars[guid]
        seen[guid] = true
        local state
        if guid == self then state = "self"
        elseif m.excluded[guid] ~= nil then state = "excluded"
        elseif home and h.of[guid] == home then state = "confirmed"
        else state = "detected" end
        out[#out + 1] = { guid = guid, name = row.name, classToken = row.classToken, online = row.online == true,
                          src = type(c) == "table" and c.src or nil,
                          from = type(c) == "table" and c.from and nameOf(c.from) or nil, state = state }
    end
    add(self)
    for guid in pairs(m.chars) do add(guid) end
    for guid in pairs(m.excluded) do add(guid) end
    table.sort(out, function(a, b)
        if (a.state == "self") ~= (b.state == "self") then return a.state == "self" end
        if a.name ~= b.name then return a.name < b.name end
        return a.guid < b.guid
    end)
    return out, m.main.guid
end

-- /pp erreurs: off, waiting for a roster, or what it knows.
function Live.StateText()
    if not Live.On() then return PP.L("ALTS_STATE_OFF") end
    local list = Live.Characters()
    if not list then return PP.L("ALTS_STATE_WAITING") end
    local mine, confirmed = 0, 0
    for _, e in ipairs(list) do
        if e.state ~= "excluded" then mine = mine + 1 end
        if e.state == "confirmed" then confirmed = confirmed + 1 end
    end
    local h = Live.Households()
    return PP.L("ALTS_STATE_ON", mine, confirmed, h and #h.list or 0)
end

-- The player's choices (Options, PR D): "Pas à moi", its undo, the main.
function Live.Exclude(guid)
    local m = Live.Mine()
    if m and Alts.Exclude(m, guid, now()) then touched() return true end
    return false
end
function Live.Include(guid)
    local m = Live.Mine()
    if m and Alts.Include(m, guid) then
        touched()
        queuePass()
        return true
    end
    return false
end
function Live.SetMain(guid)
    local m = Live.Mine()
    if m and Alts.SetMain(m, guid, now()) then touched() return true end
    return false
end

PP.Roster.OnChange(function(what)
    if what == "guild" then
        rowsSet, rowsByGuid, parsed, households, dirty = nil, nil, {}, nil, true
        sessionSent, firstMissed = false, false
        notify()
    elseif what == "rows" then
        local rows = PP.Roster.CompleteRows()
        if not rows then return end
        rowsSet, rowsByGuid = {}, {}
        for _, r in ipairs(rows) do
            rowsSet[r.guid], rowsByGuid[r.guid] = true, r
        end
        dirty = true
        local m = Live.Mine()
        if m and Live.On() then
            Alts.Seen(m, inRoster, now(), API.PlayerGuid())
            -- A departure on a complete read retires a saved claim of ours
            -- (#187, section 3: a rejoin needs a fresh claim); its next send
            -- replaces it. The rest of the entry stays: it says whether a
            -- withdrawal is owed. Off, nothing is recorded (Codex on #188).
            for guid, p in pairs(m.published) do
                if type(p) == "table" and not rowsSet[guid] then p.left = true end
            end
        end
        pass()
        touched()
        -- The first send found nothing to say: the roster now complete, it is
        -- tried again, whether or not the text changed since the last
        -- session, and an owed withdrawal too (Codex on #181).
        if firstMissed and not sessionSent then changed() end
    end
end)

-- The directory follows the households (Roster.Relink rebuilds only when
-- they changed).
Live.OnChange(function() PP.Roster.Relink() end)

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        for _, s in ipairs(Live.CHECKS) do C_Timer.After(s, pass) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if passDeferred then pass() end
    else
        queuePass()             -- BN_FRIEND_INFO_CHANGED, BN_FRIEND_ACCOUNT_ONLINE
    end
end)
API.RegisterEvents(frame, { "PLAYER_LOGIN", "PLAYER_REGEN_ENABLED", "BN_FRIEND_INFO_CHANGED",
                            "BN_FRIEND_ACCOUNT_ONLINE" })

Live._test = {
    reset = function()
        mine, rowsSet, rowsByGuid, parsed, households, dirty = nil, nil, nil, {}, nil, true
        ownParsed = {}
        passQueued, passDeferred, notifyQueued = false, false, false
        sessionSent, firstQueued, firstMissed = false, false, false
    end,
    handle = function() return handle end,
}
