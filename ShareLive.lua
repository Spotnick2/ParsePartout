-- ShareLive.lua: Share.lua's core on the client (#5, docs/ALTS.md section 4),
-- as Comm.lua builds Hello's: the transport's lines through Comm (BULK,
-- checked again as they leave), its moments from the client's events, the
-- departures from each complete roster read, and its saved stores in
-- ParsePartoutDB[<topic's saved key>][<guild>].
--
-- No topic is registered here: a feature calls ShareLive.Topic(spec) (Share's
-- spec, plus `saved`, its ParsePartoutDB key) and owns its switch. With no
-- topic, nothing is sent or kept.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local Live = {}
PP.ShareLive = Live

local saved = {}       -- topic code -> its ParsePartoutDB key
local core

local function home()
    local g = API.GuildKey()
    return g ~= nil and g == PP.Directory.GUILD_NAME and g == PP.Roster.Guild()
end

-- The saved table for that topic and guild, made if absent; nil before the
-- saved data is read (the session keeps it then).
local function store(code, g)
    local db, key = PP.db, saved[code]
    if type(db) ~= "table" or not key then return nil end
    local all = rawget(db, key)
    if type(all) ~= "table" then
        all = {}
        rawset(db, key, all)
    end
    if type(all[g]) ~= "table" then all[g] = {} end
    return all[g]
end

function Live.Core()
    if core then return core end
    local Roster = PP.Roster
    core = PP.Share.NewCore({
        send = function(text, channel, target, done, still, prio)
            PP.Comm.Send(text, channel, target, done, still, prio)
        end,
        now = GetTime,
        serverTime = function() return GetServerTime() end,
        after = function(s, fn) C_Timer.After(s, fn) end,
        random = function(lo, hi) return lo + math.random() * (hi - lo) end,
        home = home,
        guild = function() return home() and PP.Roster.Guild() or nil end,
        lookup = Roster.Lookup,
        combat = API.InCombat,
        lockdown = API.ChatLockdown,
        store = store,
        fail = API.Fail,
    })
    return core
end

-- The topics' kinds and the ask reach the core (Comm checked the rest).
function Live.OnMessage(kind, fields, channel, sender)
    if core then core.OnMessage(kind, fields, channel, sender) end
end

-- Registers a topic: Share's spec plus `saved`, its ParsePartoutDB key.
-- Returns Share's handle.
function Live.Topic(spec)
    assert(type(spec.saved) == "string", "ShareLive: a topic names its saved key")
    saved[spec.code] = spec.saved
    PP.Comm.On({ spec.code, "AQ" }, Live.OnMessage)
    return Live.Core().Topic(spec)
end

local function present()
    local rows = PP.Roster.CompleteRows()
    if not core or not rows then return end
    local guids = {}
    for _, r in ipairs(rows) do guids[r.guid] = true end
    core.Present(guids)
end

PP.Roster.OnChange(function(what)
    if not core then return end
    if what == "guild" then
        core.GuildChanged()
        core.Prune()
    elseif what == "rows" then
        present()
    end
end)

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event)
    if not core then return end
    if event == "PLAYER_ENTERING_WORLD" then
        core.Entered()
    elseif event == "PLAYER_LEAVING_WORLD" then
        core.Left()
    elseif event == "PLAYER_REGEN_ENABLED" then
        core.Wake()
    elseif event == "PLAYER_LOGIN" then
        core.Prune()
    end
end)
API.RegisterEvents(frame, { "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_REGEN_ENABLED" })

-- Built at load, so it sees the first loading screen end whenever a topic
-- registers.
Live.Core()

Live._test = {
    reset = function() core, saved = nil, {}; Live.Core() end,
    store = store,
}
