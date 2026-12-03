-- Comm.lua: ParsePartout's guild transport (#18), and the live version check
-- built on it. The transport is the base later features share (#3, #4):
--   - the prefix "ParsePartout", registered at load;
--   - sending through ChatThrottleLib (vendored, NORMAL priority), whose
--     callback says whether the message left; without the library, the
--     client's own call, whose result says it. A callback that never comes
--     counts as a failure after SEND_TIMEOUT;
--   - receiving: every argument checked for a secret before anything else,
--     our own GUILD echo dropped (the server echoes it as "First Surname"),
--     the text decoded (Wire) and handed to its kind's handler.
-- Listens from login, whether or not the Annuaire is shown.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API, Wire = PP.API, PP.Wire
local Comm = {}
PP.Comm = Comm

Comm.PRIORITY = "NORMAL"
Comm.SEND_TIMEOUT = 10
Comm.QUEUE = "ParsePartout"     -- our own pipe in ChatThrottleLib's queue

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
-- version): nothing to guard. The sender's still() (Comm.Send) is checked
-- there too: a message that went stale while it waited never leaves (#6).
local function guardQueued(ctl, text, target, guild, still)
    local prio = type(ctl.Prio) == "table" and ctl.Prio[Comm.PRIORITY]
    local pipe = type(prio) == "table" and type(prio.ByName) == "table" and prio.ByName[Comm.QUEUE]
    local msg = type(pipe) == "table" and pipe[#pipe]
    if type(msg) ~= "table" or msg[2] ~= text or msg[4] ~= target or type(msg.f) ~= "function" then return end
    local send = msg.f
    msg.f = function(...)
        if guild == nil or API.GuildKey() ~= guild then return false end
        if still and not still() then return false end
        return send(...)
    end
end

-- Sends one line. done(ok, code), if given, is called exactly once: when the
-- message left (ok), or failed or never reported (code: the client's result,
-- "error" or "timeout"). A message that doesn't fit was never built (Wire).
-- still(), if given, is asked right before the line leaves, now or when
-- ChatThrottleLib releases it: false and it never leaves (code "stale"). A
-- callback after the timeout is ignored, but the line may still leave then:
-- still() is what stops an outdated one (the group board, #6).
function Comm.Send(text, channel, target, done, still)
    local called = false
    local function finish(ok, code)
        if called then return end
        called = true
        if done then done(ok, code) end
    end
    if not registered and not Comm.Register() then return finish(false, "prefix") end
    -- Only from inside Parse Partout, read live: the roster the protocol
    -- checks is a read behind a guild change for up to a second (Codex, #21).
    -- Both send paths; a queued message is checked again when it leaves.
    local guild = API.GuildKey()
    if guild == nil or guild ~= PP.Directory.GUILD_NAME then return finish(false, "guild") end
    if still and not still() then return finish(false, "stale") end
    local ctl = rawget(_G, "ChatThrottleLib")
    if type(ctl) == "table" and type(ctl.SendAddonMessage) == "function" then
        local ok = pcall(ctl.SendAddonMessage, ctl, Comm.PRIORITY, Wire.PREFIX, text, channel, target, Comm.QUEUE,
            function(_, didSend, result) finish(didSend == true, result) end)
        if not ok then return finish(false, "error") end
        if not called then guardQueued(ctl, text, target, guild, still) end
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
    if channel == "GUILD" and sender == API.PlayerFullName() then return end   -- our own echo
    local kind, fields = Wire.Decode(text)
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
        changed = function()
            for _, fn in ipairs(listeners) do
                local ok, err = pcall(fn)
                if not ok then API.Fail("versions listener", err) end
            end
        end,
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
    end
end)
API.RegisterEvents(frame, { "CHAT_MSG_ADDON", "PLAYER_LOGIN" })

Comm._test = {
    reset = function() registered, check = false, nil end,
    store = store,
}
