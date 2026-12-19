-- BankLive.lua: the banks shared, PR C of #189 (docs/CORE-BANK.md section 6).
-- A snapshot is far beyond a shared record (765 bytes), so its identity is
-- announced and its contents pulled:
--   - BK, a shared record (`ask` on): the identities this client holds and
--     could send whole, at most MAX_ENTRIES, a core's only while its guild is
--     still the team's resolved assignment. Republished when the holdings
--     change, never because a BK was heard (F7).
--   - The background pull, the trial (the owner, 2026-12-17): an identity of
--     a bank the player may see (section 3), newer than its own copy and
--     announced by an online holder, is pulled DELAY_MIN..MAX s after it was
--     first heard (heard again, its delay stands); one bank at a time, a pull
--     started every COOLDOWN s at most; never in combat, a loading screen, a
--     raid or a battleground. What waits is looked at again every TICK s
--     (G1: a record heard again changes nothing in Share).
--   - The pull: `BQ <identity>` whispered to one holder; its lines `BD <hash>
--     <i>/<n> <chunk>` from that holder only, FIRST s for the first, WHOLE s
--     for all; else the next holder, then the next newest identity still
--     newer than our copy (F8). Checked whole (the hash, the guild, the stamp,
--     newest wins), saved, and announced in turn.
--   - The answer: a whispered BQ, from exactly one roster member by its exact
--     name, the newest read complete, the asker allowed to see that bank by
--     OUR directory, the identity still held; one answer per asker a minute,
--     PER_MINUTE in all, AT_ONCE being sent (G2); its lines one at a time,
--     each checked again as it leaves.
-- Nothing is sent, answered or pulled in combat or a loading screen; a
-- request heard then is dropped. The switch `bank` (BankRecord's) off is
-- inert: the pull and the answers stop, nothing waits.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API, Bank, Wire = PP.API, PP.Bank, PP.Wire
local Live = {}
PP.BankLive = Live

Live.DELAY_MIN, Live.DELAY_MAX = 60, 300
Live.COOLDOWN = 600
Live.TICK = 10
Live.FIRST, Live.WHOLE = 20, 60
Live.PER_ASKER, Live.PER_MINUTE, Live.AT_ONCE = 60, 4, 2
Live.PRIORITY = "BULK"

local Rec = PP.BankRecord
local handle
local loading = true            -- the client starts in a loading screen
local seen = {}                 -- identity text -> when it may be pulled (its delay)
local tried = {}                -- identity text -> { [holder GUID] = true }
local P                         -- the pull under way
local lastStart                 -- GetTime() of the last pull started
local ticking = false
local answers = { active = 0, times = {}, by = {} }
local waiting                   -- why a pull waits now, for /pp erreurs
local stats

local function resetStats()
    stats = { started = 0, completed = 0, timedout = 0, rejected = 0, answered = 0, refused = 0,
              sent = 0, received = 0 }
end
resetStats()

local function now() return GetTime() end
local function serverNow() return GetServerTime() end
local function on() return Rec.On() end
local function home()
    local g = API.GuildKey()
    return g ~= nil and g == PP.Directory.GUILD_NAME and g == PP.Roster.Guild()
end
local function dbTable(key)
    local db = PP.db
    if type(db) ~= "table" then return nil end
    local t = rawget(db, key)
    if type(t) ~= "table" then
        t = {}
        rawset(db, key, t)
    end
    return t
end
local function banks() return dbTable("banks") or {} end
local function model()
    if not home() then return nil end
    local m, why = PP.Roster.Model()
    if why then return nil end
    return m
end

-- Why nothing may be sent now, or nil.
local function busy()
    if loading then return "loading" end
    if API.InCombat() then return "combat" end
    if API.ChatLockdown() then return "lockdown" end
    local ok, inside, kind = pcall(IsInInstance)
    if ok and inside and (kind == "raid" or kind == "pvp") then return "instance" end
    return nil
end

-- The guild a core's bank is now assigned to, as its tag, or nil (none, a
-- clear, refused, not resolved yet).
local function assignedTag(team)
    local t = Rec.Team(team)
    if type(t) ~= "table" or t.refused or type(t.name) ~= "string" then return nil end
    return Bank.SourceTag(t.name)
end

-- Whether an identity's bank still goes with its guild: Parse Partout's
-- always, a core's only while its guild is the team's assignment (F2).
local function assigned(id)
    if id.bank == Bank.GUILD then return true end
    return id.team ~= nil and id.tag ~= nil and id.tag == assignedTag(id.team)
end

-- Our copy of a bank, and its identity, as far as freshness goes: one of a
-- guild no longer the team's assignment counts as none (Codex on #215), or a
-- core switched back to its old guild would never take that guild's snapshot
-- over a newer one of the other.
local function own(key)
    local snap = banks()[key]
    local id = Bank.Identity(snap)
    if id and assigned(id) then return snap, id end
    return nil, nil
end

--------------------------------------------------------------------------------
-- The announcement (BK)
--------------------------------------------------------------------------------

-- What we hold and could send whole, newest first, MAX_ENTRIES at most.
local function holdings()
    local out = {}
    for _, snap in pairs(banks()) do
        local id = Bank.Identity(snap)
        if id and assigned(id) and (id.bank ~= Bank.GUILD or snap.src == PP.Directory.GUILD_NAME)
            and Bank.Chunks(id.hash, id.payload) then
            out[#out + 1] = id
        end
    end
    table.sort(out, function(a, b) return a.text < b.text end)
    while #out > Bank.MAX_ENTRIES do table.remove(out) end
    return out
end

-- Our record: its rev is this character's own counter, moved only when the
-- text does (BankRecord's claim, Codex on #192).
local function claim()
    if not on() or not home() then return nil end
    local guid = API.PlayerGuid()
    if not guid then return nil end
    local tokens = {}
    for _, id in ipairs(holdings()) do tokens[#tokens + 1] = id.text end
    if #tokens == 0 then return nil end
    local text = table.concat(tokens, " ")
    local pub = dbTable("bankAnnounced")
    local p = pub[guid]
    if type(p) ~= "table" or type(p.rev) ~= "number" or p.text ~= text then
        local old = type(p) == "table" and tonumber(p.rev) or 0
        p = { rev = math.max(old + 1, serverNow()), text = text }
        pub[guid] = p
    end
    return { rev = p.rev, tokens = tokens }
end

local sentText
local function claimText()
    local c = claim()
    return c and table.concat(c.tokens, " ") or nil
end
local function announceIfChanged()
    local text = claimText()
    if text and text ~= sentText then handle.Changed() end
end

--------------------------------------------------------------------------------
-- The pull
--------------------------------------------------------------------------------

local evaluate

-- Each bank the player may see, its identities newer than our copy, newest
-- first, each with its online holders not yet tried, by name.
local function candidates()
    local m = model()
    local self = API.PlayerGuid()
    if not m or not self then return {} end
    local t, byKey = serverNow(), {}
    for guid, r in pairs(handle.Records()) do
        local row = guid ~= self and PP.Roster.ByGuid(guid)
        if row and row.online and type(r) == "table" and type(r.text) == "string" then
            for tok in r.text:gmatch("%S+") do
                local e = Bank.ParseEntry(tok, t)
                if e and Bank.MaySee(m, self, e.key) and assigned(e)
                    and Bank.Newer(e, select(2, own(e.key))) and not (tried[e.text] or {})[guid] then
                    local k = byKey[e.key] or {}
                    byKey[e.key] = k
                    k[e.text] = k[e.text] or { e = e, holders = {} }
                    table.insert(k[e.text].holders, { guid = guid, name = row.name })
                end
            end
        end
    end
    local out = {}
    for key, list in pairs(byKey) do
        local ids = {}
        for _, c in pairs(list) do
            table.sort(c.holders, function(a, b) return a.name < b.name end)
            ids[#ids + 1] = c
        end
        table.sort(ids, function(a, b) return Bank.Newer(a.e, b.e) end)
        out[#out + 1] = { key = key, ids = ids }
    end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out
end

local function tick()
    if ticking then return end
    ticking = true
    C_Timer.After(Live.TICK, function()
        ticking = false
        evaluate()
    end)
end

-- The window's listeners (CORE-BANK.md 7.4): a snapshot saved, an
-- announcement heard, a pull started or ended.
local listeners = {}
function Live.OnChange(fn) listeners[#listeners + 1] = fn end
local function notify(what)
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn, what)
        if not ok then API.Fail("bank listener", err) end
    end
end

local function finish(result)
    if not P then return end
    local key = P.key
    P = nil
    notify("pull")
    if result == "completed" then
        stats.completed = stats.completed + 1
    elseif result == "timeout" then
        stats.timedout = stats.timedout + 1
    end
    if key then tick() end
end

-- Asks the current holder, or moves on: the next holder, the next identity.
local ask
local function nextHolder()
    if not P then return end
    local c = P.ids[P.idx]
    local h = c and c.holders[P.h + 1]
    if h then
        P.h = P.h + 1
        return ask()
    end
    -- This identity's holders are done: the next newest still newer than ours.
    repeat
        P.idx, P.h = P.idx + 1, 0
        c = P.ids[P.idx]
    until not c or Bank.Newer(c.e, select(2, own(P.key)))
    if not c then return finish("timeout") end
    return nextHolder()
end

function ask()
    local c = P.ids[P.idx]
    local h = c.holders[P.h]
    P.gen = (P.gen or 0) + 1
    local pull, gen, holder = P, P.gen, h
    P.holder, P.parts, P.n, P.got = h, {}, nil, 0
    local line = Wire.Encode("BQ", c.e.text)
    -- The pull this request belongs to, not only its generation: each pull
    -- starts its own at 1, and a finished pull's timer must never move the
    -- next one on (V3, CORE-BANK.md 7.6).
    local function current() return P ~= nil and P == pull and P.gen == gen end
    -- A holder counts as tried only once our BQ has left (Codex on #215): a
    -- request the guards held back (combat, a raid) ends this pull, the
    -- holder still a candidate after the restriction and the cooldown.
    -- A send that failed on its way (a timeout, the client's refusal) moves
    -- on to the next holder, this one tried (Codex on #215); only our own
    -- guards' no ("stale", "guild") ends the pull.
    PP.Comm.Send(line, "WHISPER", h.name, function(ok, code)
        if ok then
            tried[c.e.text] = tried[c.e.text] or {}
            tried[c.e.text][h.guid] = true
        elseif current() then
            if code == "stale" or code == "guild" then return finish("blocked") end
            tried[c.e.text] = tried[c.e.text] or {}
            tried[c.e.text][h.guid] = true
            nextHolder()
        end
    end, function() return current() and on() and home() and not busy() end, Live.PRIORITY)
    C_Timer.After(Live.FIRST, function()
        if current() and P.got == 0 then nextHolder() end
    end)
    C_Timer.After(Live.WHOLE, function()
        if current() and P.holder == holder then nextHolder() end
    end)
end

-- From the newest identity whose own delay is over (Codex on #215: a newer
-- one announced since keeps its jitter), then the older ones in order.
local function start(cand, first)
    stats.started = stats.started + 1
    lastStart = now()
    P = { key = cand.key, ids = cand.ids, idx = first, h = 0 }
    notify("pull")
    nextHolder()
end

function evaluate()
    waiting = nil
    if not on() or not home() then return end
    if P then return end
    local list = candidates()
    if #list == 0 then return end
    local t = now()
    local due, first
    for _, cand in ipairs(list) do
        for i, c in ipairs(cand.ids) do
            seen[c.e.text] = seen[c.e.text] or (t + Live.DELAY_MIN + math.random() * (Live.DELAY_MAX - Live.DELAY_MIN))
            if not due and seen[c.e.text] <= t then due, first = cand, i end
        end
    end
    if due then
        local why = busy()
        if not why and lastStart and t - lastStart < Live.COOLDOWN then why = "cooldown" end
        if why then
            waiting = why
        else
            start(due, first)
        end
    end
    if not P then tick() end
end

-- A BD line from the holder asked.
local function onPart(fields, sender)
    if not P or not P.holder then return end
    local row = PP.Roster.Lookup(sender)
    if not row or row.name ~= sender or row.guid ~= P.holder.guid then return end
    local c = P.ids[P.idx]
    local hash, part, chunk = fields[1], fields[2], fields[3]
    if hash ~= c.e.hash or type(part) ~= "string" or type(chunk) ~= "string" then return end
    local i, n = part:match("^(%d+)/(%d+)$")
    i, n = tonumber(i), tonumber(n)
    stats.received = stats.received + 1
    if not i or not n or n < 1 or n > Bank.MAX_LINES or i < 1 or i > n or (P.n and P.n ~= n)
        or (P.parts[i] and P.parts[i] ~= chunk) then
        stats.rejected = stats.rejected + 1
        return nextHolder()
    end
    P.n = n
    if not P.parts[i] then
        P.parts[i] = chunk
        P.got = P.got + 1
    end
    if P.got < n then return end
    local payload = table.concat(P.parts, " ", 1, n)
    local e = c.e
    local data = Bank.ParsePayload(payload)
    local ok = data and Bank.Hash(e.key .. "\n" .. payload) == e.hash
        and (e.bank == Bank.GUILD and data.src == PP.Directory.GUILD_NAME
             or e.tag ~= nil and Bank.SourceTag(data.src) == e.tag)
    local m = model()
    local snap = ok and { v = Bank.SNAPSHOT, bank = e.bank, src = data.src, at = e.at, by = e.by,
                          rank = e.rank, money = data.money, items = data.items } or nil
    local id = snap and Bank.Identity(snap)
    if not id or id.text ~= e.text then
        stats.rejected = stats.rejected + 1
        return nextHolder()
    end
    local store = banks()
    local mine, mineId = own(e.key)
    if not (m and Bank.MaySee(m, API.PlayerGuid(), e.key) and assigned(e)
            and Bank.Newer(id, mineId) and Bank.Replaces(mine, snap)) then
        return finish("stale")
    end
    store[e.key] = snap
    finish("completed")
    notify("saved")
    announceIfChanged()
end

--------------------------------------------------------------------------------
-- The answer
--------------------------------------------------------------------------------

-- The snapshot we hold for an identity, or nil.
local function holding(e)
    local snap = banks()[e.key]
    local id = Bank.Identity(snap)
    if id and id.text == e.text and assigned(id) then return snap, id end
    return nil
end

local function onRequest(fields, sender)
    if not on() or not home() or busy() then return end
    if not PP.Roster.CompleteRows() or PP.Roster.Pending() then return end
    local row = PP.Roster.Lookup(sender)
    if not row or row.name ~= sender or row.guid == API.PlayerGuid() then return end
    local e = Bank.ParseEntry(fields[1], serverNow())
    local m = model()
    local id
    if e then id = select(2, holding(e)) end
    if not id or not m or not Bank.MaySee(m, row.guid, e.key) then return end
    -- The caps (G2): one per asker a minute, PER_MINUTE in all, AT_ONCE.
    local t = now()
    local recent = {}
    for _, at in ipairs(answers.times) do if t - at < 60 then recent[#recent + 1] = at end end
    answers.times = recent
    if (answers.by[row.guid] and t - answers.by[row.guid] < Live.PER_ASKER) or #recent >= Live.PER_MINUTE
        or answers.active >= Live.AT_ONCE then
        stats.refused = stats.refused + 1
        return
    end
    local chunks = Bank.Chunks(id.hash, id.payload)
    if not chunks then return end
    stats.answered = stats.answered + 1
    answers.by[row.guid] = t
    answers.times[#answers.times + 1] = t
    answers.active = answers.active + 1
    local guid, n = row.guid, #chunks
    local deadline = t + Live.WHOLE
    -- Checked as each line leaves, against a settled roster (Codex on #215):
    -- while a roster event's read is queued, the model may still show a rank
    -- the asker just lost. A line held back only for that is sent again once
    -- the read lands (send's retry), checked afresh, before the asker's
    -- WHOLE s are out; any other no ends the answer.
    local unsettled = false
    local function still()
        unsettled = false
        if not on() or not home() or busy() then return false end
        if not PP.Roster.CompleteRows() or PP.Roster.Pending() then
            unsettled = true
            return false
        end
        local r = PP.Roster.Lookup(sender)
        local mm = model()
        return r ~= nil and r.guid == guid and r.name == sender and mm ~= nil
            and Bank.MaySee(mm, guid, e.key) and holding(e) ~= nil
    end
    local send
    local function retry(i)
        if now() >= deadline then answers.active = answers.active - 1 return end
        send(i)
    end
    function send(i)
        if i > n then answers.active = answers.active - 1 return end
        local line = Wire.Encode("BD", id.hash, i .. "/" .. n, chunks[i])
        PP.Comm.Send(line, "WHISPER", sender, function(ok, code)
            if ok then
                stats.sent = stats.sent + 1
                return send(i + 1)
            end
            if code == "stale" and unsettled then return C_Timer.After(1, function() retry(i) end) end
            answers.active = answers.active - 1
        end, still, Live.PRIORITY)
    end
    send(1)
end

-- Whispers only; in combat or a loading screen a request is dropped, and a
-- line of ours stays unanswered (the holder's own guards hold it).
PP.Comm.On({ "BQ", "BD" }, function(kind, fields, channel, sender)
    if channel ~= "WHISPER" or not on() then return end
    if kind == "BQ" then return onRequest(fields, sender) end
    if loading or API.InCombat() then return end
    onPart(fields, sender)
end)

--------------------------------------------------------------------------------
-- The topic, the events, the switch, the state
--------------------------------------------------------------------------------

handle = PP.ShareLive.Topic({
    code = "BK", saved = "bankAnnounces", ask = true,
    receiving = on,
    claim = claim,
    accept = function(_, _, tokens)
        if #tokens > Bank.MAX_ENTRIES then return false end
        local t = serverNow()
        for _, tok in ipairs(tokens) do if not Bank.ParseEntry(tok, t) then return false end end
        return true
    end,
    changed = function() evaluate(); notify("heard") end,
    sent = function() sentText = claimText() end,
})

Rec.OnChange(function()
    if not on() then return end
    announceIfChanged()
    evaluate()
end)

PP.Roster.OnChange(function(what)
    if what == "guild" then
        P, seen, tried, sentText, waiting = nil, {}, {}, nil, nil
    elseif what == "rows" then
        if not on() then return end
        announceIfChanged()
        evaluate()
    end
end)

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LEAVING_WORLD" then
        loading = true
    elseif event == "PLAYER_ENTERING_WORLD" then
        loading = false
        evaluate()
    elseif event == "PLAYER_REGEN_ENABLED" or event == "ZONE_CHANGED_NEW_AREA" then
        evaluate()
    end
end)
API.RegisterEvents(frame, { "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_REGEN_ENABLED",
                            "ZONE_CHANGED_NEW_AREA" })

-- Whether a loading screen is on (the window never opens then, V4).
function Live.Loading() return loading end

-- The switch (Settings.SetBank): off ends the pull and drops what waits.
function Live.Toggled()
    P, seen, tried, waiting = nil, {}, {}, nil
    handle.Toggled()
    if on() then evaluate() end
end

--------------------------------------------------------------------------------
-- /pp banque and /pp erreurs
--------------------------------------------------------------------------------

-- A bank's name; outside Parse Partout a guild bank says its rank (V6: an
-- account may hold several).
function Live.BankName(key, withRank)
    local rank = key:match("^guild#(%d+)$")
    if rank and withRank then return PP.L("BANK_NAME_GUILD_RANK", tonumber(rank) + 1) end
    if rank then return PP.L("BANK_NAME_GUILD") end
    local team = Bank.TeamOf(key)
    return team and PP.L("BANK_NAME_CORE", PP.L("TEAM_" .. team)) or key
end

-- Who recorded a snapshot (#217): this account's character, by the name kept
-- when it was recorded here; else the guildmate its GUID names, unverified.
local function recorder(snap)
    if type(snap.byName) == "string" and snap.byName ~= "" then return PP.L("BANK_RECORDER_OWN", snap.byName) end
    local by = PP.Roster.ByGuid(snap.by)
    if by and by.name then return PP.L("BANK_RECORDER", by.name) end
    return PP.L("BANK_UNKNOWN_RECORDER")
end

local function gold(money)
    if type(money) ~= "number" then return PP.L("BANK_GOLD_UNKNOWN") end
    return PP.L("BANK_GOLD", math.floor(money / 10000))
end

-- The lines /pp banque prints: each bank the player may see now.
-- Outside Parse Partout (a bank alt, #217): the banks this account holds,
-- a core's only while the account's saved resolution still gives its guild
-- to that core; no directory, so no holders and no eligibility.
local function outside()
    local sources = dbTable("bankSources") or {}
    local list, store = { outside = true }, banks()
    for key, snap in pairs(store) do
        local team = type(snap) == "table" and Bank.TeamOf(snap.bank)
        local src = team and type(snap.src) == "string" and sources[Bank.NameKey(snap.src)]
        if type(snap) == "table" and (snap.bank == Bank.GUILD or (type(src) == "table" and src.team == team)) then
            list[#list + 1] = { key = key, snap = snap, id = Bank.Identity(snap), holders = 0 }
        end
    end
    table.sort(list, function(a, b) return a.key < b.key end)
    return list
end

-- The banks the player may see now (V6, CORE-BANK.md 7.4): the window's and
-- /pp banque's one list. Returns the list, or nil and why: "off", or
-- "noroster" (the roster, or the guild's name, not read yet). At home, each
-- { key, snap, id, newest, newer, holders, pulling }: snap only while its
-- guild is still the bank's assignment; a core whose assignment was cleared
-- or refused isn't listed. Outside Parse Partout (#217), list.outside, the
-- account's banks with no holders.
function Live.Banks()
    if not on() then return nil, "off" end
    -- The account's view only where we know we are outside Parse Partout:
    -- in a guild whose name can't be read yet, the rank and team checks wait
    -- for the roster (Codex on #218).
    local g = API.GuildKey()
    if g == nil and IsInGuild() then return nil, "noroster" end
    if g ~= PP.Directory.GUILD_NAME then return outside() end
    local m, self = model(), API.PlayerGuid()
    if not m or not self then return nil, "noroster" end
    local keys = {}
    local c = m.charOf[self]
    if c and type(c.rankIndex) == "number" then keys[#keys + 1] = Bank.GUILD .. "#" .. c.rankIndex end
    for _, t in ipairs(PP.Directory.TEAMS) do
        local key = Bank.CoreBank(t.key)
        if Bank.MaySee(m, self, key) and assignedTag(t.key) then keys[#keys + 1] = key end
    end
    -- The holders announcing each identity, and the newest known per bank.
    local holders, newest = {}, {}
    local st = serverNow()
    for _, r in pairs(handle.Records()) do
        if type(r) == "table" and type(r.text) == "string" then
            for tok in r.text:gmatch("%S+") do
                local e = Bank.ParseEntry(tok, st)
                if e and assigned(e) then
                    holders[e.text] = (holders[e.text] or 0) + 1
                    if Bank.Newer(e, newest[e.key]) then newest[e.key] = e end
                end
            end
        end
    end
    local list = {}
    for _, key in ipairs(keys) do
        local snap, id = own(key)
        list[#list + 1] = {
            key = key, snap = snap, id = id, newest = newest[key],
            newer = Bank.Newer(newest[key], id) and newest[key] or nil,
            holders = id and holders[id.text] or 0,
            pulling = P ~= nil and P.key == key,
        }
    end
    return list
end

function Live.Lines()
    local list, why = Live.Banks()
    if why == "off" then return { PP.L("BANK_LIST_OFF") } end
    if not list then return { PP.L("BANK_LIST_NOROSTER") } end
    local st, out = serverNow(), {}
    if list.outside then
        if #list == 0 then return { PP.L("BANK_LIST_OUTSIDE_NONE") } end   -- none current (Codex on #218)
        out[1] = PP.L("BANK_LIST_OUTSIDE")
        for _, b in ipairs(list) do
            local n, total = Bank.Count(b.snap)
            out[#out + 1] = PP.L("BANK_LIST_LOCAL", Live.BankName(b.key, true), tostring(b.snap.src),
                PP.Annuaire.Ago(b.snap.at, st), gold(b.snap.money), n, total, recorder(b.snap), b.id and b.id.hash or "-")
        end
        return out
    end
    for _, b in ipairs(list) do
        if b.snap then
            local n, total = Bank.Count(b.snap)
            out[#out + 1] = PP.L("BANK_LIST_LINE", Live.BankName(b.key), b.snap.src, PP.Annuaire.Ago(b.snap.at, st),
                gold(b.snap.money), n, total, recorder(b.snap), b.holders, b.id.hash)
            if b.newer then out[#out + 1] = PP.L("BANK_LIST_NEWER") end
        else
            out[#out + 1] = PP.L(b.newest and "BANK_LIST_KNOWN" or "BANK_LIST_NONE", Live.BankName(b.key))
        end
    end
    if #list == 0 then out[#out + 1] = PP.L("BANK_LIST_NOBANK") end
    return out
end

-- The window starts a pull (7.6): at once for the bank shown, past the
-- background's delay and cooldown, through the same candidates and pull; when
-- no pull runs, nothing forbids one (busy()), and none started in the last
-- WANT_GAP s (V5: one holder may announce two banks, and its per-asker cap
-- would refuse the second within its minute). True when one started.
Live.WANT_GAP = 60
function Live.Want(key)
    if P or not on() or not home() or busy() then return false end
    if lastStart and now() - lastStart < Live.WANT_GAP then return false end
    for _, cand in ipairs(candidates()) do
        if cand.key == key then
            start(cand, 1)
            return true
        end
    end
    return false
end

-- Recorder and gold, as the list writes them, for the window's header.
Live.Recorder, Live.Gold = recorder, gold

-- /pp erreurs: the session's counters (G3).
function Live.StateText()
    if not on() then return nil end
    local s = PP.L("BANK_SHARE_STATE", stats.started, stats.completed, stats.timedout, stats.answered,
        stats.refused, stats.sent, stats.received)
    if stats.rejected > 0 then s = s .. "; " .. PP.L("BANK_SHARE_REJECTED", stats.rejected) end
    if P then
        s = s .. "; " .. PP.L("BANK_SHARE_PULLING")
    elseif waiting then
        s = s .. "; " .. PP.L("BANK_SHARE_WAIT_" .. waiting)
    end
    return s
end

Live._test = {
    reset = function()
        P, seen, tried, lastStart, waiting, sentText = nil, {}, {}, nil, nil, nil
        answers = { active = 0, times = {}, by = {} }
        resetStats()
    end,
    handle = function() return handle end,
    stats = function() return stats end,
    pull = function() return P end,
    evaluate = function() evaluate() end,
    loading = function() return loading end,
    busy = function() return busy() end,
}
