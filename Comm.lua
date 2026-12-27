-- Comm.lua: ParsePartout's guild transport (#18), and the live version check
-- built on it. The transport is the base later features share (#3, #4):
--   - the prefix "ParsePartout", registered at load;
--   - sending through ChatThrottleLib (vendored; NORMAL priority unless the
--     sender says, the shared records BULK), whose callback says whether the
--     message left; without the library, the client's own call, whose result
--     says it. A callback that never comes counts as a failure after
--     SEND_TIMEOUT. A ChatThrottleLib whose queue isn't v32's (another
--     addon's newer copy) is never handed a message: its queue couldn't be
--     guarded, so our own pacer sends instead, one line per PACE s, each
--     checked as it leaves (#5, F6);
--   - receiving: every argument checked for a secret before anything else,
--     our own GUILD echo dropped (the server echoes it as "First Surname"),
--     except for the kinds in KEEP_ECHO, the text decoded (Wire) and handed
--     to its kind's handler.
-- Listens from login, whether or not the Annuaire is shown.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API, Wire = PP.API, PP.Wire
local Comm = {}
PP.Comm = Comm

Comm.PRIORITY = "NORMAL"
Comm.SEND_TIMEOUT = 10
Comm.PACE = 0.5                 -- s between the pacer's lines
Comm.QUEUE = "ParsePartout"     -- our own pipe in ChatThrottleLib's queue
-- The kinds whose GUILD echo reaches their handler: a "!pp" claim (#90) wins
-- only once its own echo is back (docs/CRAFTERS-CHAT.md 5.3, Codex F2).
Comm.KEEP_ECHO = { PA = true }

local handlers = {}
function Comm.On(kinds, fn)
    for _, k in ipairs(kinds) do handlers[k] = fn end
end

local registered = false
function Comm.Register()
    if registered then return true end
    local reg = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix
    if type(reg) ~= "function" then
        API.Fail("prefix", API.Text("PREFIX_API_MISSING"))
        return false
    end
    local ok, res = pcall(reg, Wire.PREFIX)
    -- RegisterAddonMessagePrefixResult: 0 success, 1 already registered.
    if ok and (res == 0 or res == 1) then
        registered = true
        return true
    end
    API.Fail("prefix", res)  -- a result code or an error: Fail makes it text (Codex, #41)
    return false
end

-- A message ChatThrottleLib queued instead of sending leaves later: only if
-- the player is still in the same guild by then, else it is reported unsent
-- (Codex, #21: a reply must not reach a former guildmate, nor a query
-- another guild). ChatThrottleLib has no hook for this. In v32 (the vendored
-- copy, tests/test_ctl.lua runs it) a queued message is a table in our pipe,
-- Prio[prio].ByName[queue], whose .f it calls with the message's fields; a
-- false result is a failed send. Found nothing (sent at once, or another
-- version): nothing to guard.
-- The sender's own still(), if given, is asked then too (#3: a hello must
-- not leave in combat or after a loading screen); a no from it is reported
-- as "stale". A message already reported (its timeout) never leaves: its
-- sender has moved on, and may have sent it again.
-- Whether this ChatThrottleLib is v32, the one whose queue the guard knows:
-- its version, its own Enqueue, and prio's ring and pipes. Checked BEFORE a
-- message is handed to it (F6): another copy that kept the outer tables may
-- queue elsewhere, where the guard couldn't reach (Codex on #180).
local function guardable(ctl, prio)
    if ctl.version ~= 32 or type(ctl.Enqueue) ~= "function" then return false end
    local p = type(ctl.Prio) == "table" and ctl.Prio[prio]
    return type(p) == "table" and type(p.ByName) == "table" and type(p.Ring) == "table"
end

-- Who a channel may send for, now: the guild's key on GUILD and WHISPER, only
-- Parse Partout's; on RAID and PARTY the group itself, guests of another guild
-- included (docs/RAID-HELPERS.md 3.5, #213). nil: not now. A message leaves only
-- while this answers what it did when it was handed over.
local function standing(channel)
    if channel == "RAID" or channel == "PARTY" then return API.InGroupOf(channel) and channel or nil end
    local guild = API.GuildKey()
    return guild == PP.Directory.GUILD_NAME and guild or nil
end

local function guardQueued(ctl, prio, text, channel, target, who, still, held)
    local p = type(ctl.Prio) == "table" and ctl.Prio[prio]
    local pipe = type(p) == "table" and type(p.ByName) == "table" and p.ByName[Comm.QUEUE]
    local msg = type(pipe) == "table" and pipe[#pipe]
    if type(msg) ~= "table" or msg[2] ~= text or msg[4] ~= target or type(msg.f) ~= "function" then return end
    local send = msg.f
    msg.f = function(...)
        if held.over then return false end
        if standing(channel) ~= who then return false end
        if still and not still() then held.stale = true; return false end
        return send(...)
    end
end

-- The pacer: lines in order, one per PACE s, each checked as it leaves.
local paced, pacing = {}, false
local function pace()
    local m = table.remove(paced, 1)
    if not m then pacing = false return end
    if not m.held.over then
        if standing(m.channel) ~= m.who then
            m.finish(false, m.who == m.channel and "group" or "guild")
        elseif m.still and not m.still() then
            m.finish(false, "stale")
        else
            local ok, result = pcall(C_ChatInfo.SendAddonMessage, Wire.PREFIX, m.text, m.channel, m.target)
            if not ok then m.finish(false, "error") else m.finish(result == 0, result) end
        end
        C_Timer.After(Comm.PACE, pace)
    else
        pace()                          -- reported already (its timeout): the next one at once
    end
end

-- Sends one line. done(ok, code), if given, is called exactly once: when the
-- message left (ok), or failed or never reported (code: the client's result,
-- "error" or "timeout"). A message that doesn't fit was never built (Wire).
-- still(), optional, must say yes when the message leaves, now or later from
-- ChatThrottleLib's queue or the pacer; otherwise it never does (code
-- "stale"). prio, optional: ChatThrottleLib's priority (NORMAL).
function Comm.Send(text, channel, target, done, still, prio)
    prio = prio or Comm.PRIORITY
    local called, held = false, {}
    local function finish(ok, code)
        if called then return end
        called, held.over = true, true
        if done then done(ok, code) end
    end
    if not registered and not Comm.Register() then return finish(false, "prefix") end
    -- Only from inside Parse Partout, read live: the roster the protocol
    -- checks is a read behind a guild change for up to a second (Codex, #21).
    -- Both send paths; a queued message is checked again when it leaves.
    -- On RAID and PARTY, only in such a group (standing, above).
    local who = standing(channel)
    if not who then return finish(false, (channel == "RAID" or channel == "PARTY") and "group" or "guild") end
    if still and not still() then return finish(false, "stale") end
    local ctl = rawget(_G, "ChatThrottleLib")
    if type(ctl) == "table" and type(ctl.SendAddonMessage) == "function" then
        if not guardable(ctl, prio) then
            paced[#paced + 1] = { text = text, channel = channel, target = target, finish = finish, still = still,
                                  who = who, held = held }
            if done then C_Timer.After(Comm.SEND_TIMEOUT, function() finish(false, "timeout") end) end
            if not pacing then pacing = true; pace() end
            return
        end
        local ok = pcall(ctl.SendAddonMessage, ctl, prio, Wire.PREFIX, text, channel, target, Comm.QUEUE,
            function(_, didSend, result) finish(didSend == true, held.stale and "stale" or result) end)
        if not ok then return finish(false, "error") end
        if not called then guardQueued(ctl, prio, text, channel, target, who, still, held) end
        if done then C_Timer.After(Comm.SEND_TIMEOUT, function() finish(false, "timeout") end) end
        return
    end
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, Wire.PREFIX, text, channel, target)
    if not ok then return finish(false, "error") end
    finish(result == 0, result)
end

-- CHAT_MSG_ADDON: (prefix, text, channel, sender, ...).
function Comm.OnAddonMessage(prefix, text, channel, sender)
    if API.IsSecret(prefix) or API.IsSecret(text) or API.IsSecret(channel) or API.IsSecret(sender) then return end
    if prefix ~= Wire.PREFIX or type(text) ~= "string" or type(sender) ~= "string" then return end
    -- Outside Parse Partout the roster holds no rows (Roster.Home), so no
    -- sender resolves and nothing is answered or recorded.
    local kind, fields = Wire.Decode(text)
    if channel == "GUILD" and sender == API.PlayerFullName() and not (kind and Comm.KEEP_ECHO[kind]) then
        return   -- our own echo
    end
    local fn = kind and handlers[kind]
    if not fn then return end
    local ok, err = pcall(fn, kind, fields, channel, sender)
    if not ok then API.Fail("comm:" .. kind, err) end
end

--------------------------------------------------------------------------------
-- The live version check (Versions.lua's core on the real client)
--------------------------------------------------------------------------------

-- ParsePartoutDB.versions[guild] = { target = { v, at }, reports = { [guid] = { n, v, t } } }
local function store(g)
    local db = ParsePartoutDB
    if type(db) ~= "table" then return { reports = {} } end   -- before the saved data: kept nowhere
    if type(db.versions) ~= "table" then db.versions = {} end
    local s = db.versions[g]
    if type(s) ~= "table" then
        s = {}
        db.versions[g] = s
    end
    if type(s.reports) ~= "table" then s.reports = {} end
    return s
end

local listeners = {}
function Comm.OnVersionsChanged(fn) listeners[#listeners + 1] = fn end

-- The list's listeners rebuild the open drawer: never in combat, where a
-- hello can arrive any time; once when it ends instead (Codex, #3).
local dirty = false
local function versionsChanged()
    if InCombatLockdown() then dirty = true; return end
    dirty = false
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn)
        if not ok then API.Fail("versions listener", err) end
    end
end

local check
function Comm.Check()
    if check then return check end
    local Roster = PP.Roster
    check = PP.Versions.NewCore({
        send = Comm.Send,
        now = GetTime,
        time = time,
        after = C_Timer.After,
        random = function(lo, hi) return lo + math.random() * (hi - lo) end,
        guild = Roster.Guild,
        lookup = Roster.Lookup,
        self = Roster.Self,
        isLeader = Roster.IsLeader,
        online = Roster.Online,
        version = function() return PP.WireVersion() end,
        mayAsk = function() return PP.MayCheckVersions() end,
        store = store,
        changed = versionsChanged,
    })
    -- The saved reports of the guild known now: the roster may have announced
    -- it at login before this check existed (Codex, #21).
    local g = Roster.Guild()
    if g then check.Prune(g) end
    return check
end

Comm.On({ "VQ", "VR" }, function(kind, fields, channel, sender)
    Comm.Check().OnMessage(kind, fields, channel, sender)
end)

--------------------------------------------------------------------------------
-- The hello and the out-of-date notice (Hello.lua's core on the real client)
--------------------------------------------------------------------------------

local hello
function Comm.Hello()
    if hello then return hello end
    local Roster = PP.Roster
    hello = PP.Hello.NewCore({
        send = Comm.Send,
        now = GetTime,
        after = C_Timer.After,
        random = function(lo, hi) return lo + math.random() * (hi - lo) end,
        home = function()
            local g = API.GuildKey()
            return g ~= nil and g == PP.Directory.GUILD_NAME and g == Roster.Guild()
        end,
        lookup = Roster.Lookup,
        version = function() return PP.WireVersion() end,
        dev = function() return PP.IsDev() end,
        enabled = function() return not PP.db or PP.db.hello ~= false end,
        busy = function() return InCombatLockdown() or API.ChatLockdown() end,
        record = function(row, v) Comm.Check().Record(row, v) end,
        notify = function(heard, mine)
            if not PP.db or PP.db.updateNotice == false then return false end
            API.Print(PP.LComm("NOTICE_UPDATE", heard, mine))
            return true
        end,
    })
    return hello
end

Comm.On({ "HI" }, function(kind, fields, channel, sender)
    Comm.Hello().OnMessage(kind, fields, channel, sender)
end)

PP.Roster.OnChange(function(what)
    if what == "guild" then Comm.Hello().GuildChanged() end
end)

PP.Roster.OnChange(function(what)
    if not check then return end
    if what == "guild" then
        check.Reset()
        local g = PP.Roster.Guild()
        if g then check.Prune(g) end
    else
        check.RosterChanged()
    end
end)

Comm.Register()
local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, ...)
    if event == "CHAT_MSG_ADDON" then
        Comm.OnAddonMessage(...)
    elseif event == "PLAYER_LOGIN" then
        Comm.Check()
        Comm.Hello()
    elseif event == "PLAYER_ENTERING_WORLD" then
        Comm.Hello().Entered()
    elseif event == "PLAYER_LEAVING_WORLD" then
        Comm.Hello().Left()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if dirty then versionsChanged() end
        Comm.Hello().Wake()
    end
end)
API.RegisterEvents(frame, { "CHAT_MSG_ADDON", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD",
                            "PLAYER_REGEN_ENABLED" })

Comm._test = {
    reset = function() registered, check, hello, paced, pacing = false, nil, nil, {}, false end,
    paced = function() return paced end,
    store = store,
}
