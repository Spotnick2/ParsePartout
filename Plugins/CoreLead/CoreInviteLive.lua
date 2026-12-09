-- CoreInviteLive.lua: the core invites' run fed by the client (#107,
-- docs/CORE-INVITE.md sections 6 and 8). CoreInvite.lua is the logic; this
-- file gives it the client's calls, its events and the saved hold, and keeps
-- them live while the plugin has a mode (a lead's run or a raider's Tout
-- inviter, the UX pass) with the switch on.
--
-- What it reads, measured on 71309 (docs/FOREVER-PROBE.md):
--   - the group: IsInGroup, IsInRaid, UnitIsGroupLeader/Assistant, the GUIDs
--     of party1-4 or raid1-N (the player left out), each read through
--     API.IsSecret;
--   - the invites' outcome by the client's own globals (M4): a decline and an
--     expiry are ERR_DECLINE_GROUP_S, a target already grouped (or a second
--     invite to one still pending) ERR_ALREADY_IN_GROUP_S; an offline or
--     unknown name ERR_CHAT_PLAYER_NOT_FOUND_S (a whisper) or
--     ERR_BAD_PLAYER_NAME_S (an invite); a full group names nobody;
--   - an `inv` whisper: CHAT_MSG_WHISPER's text, sender and 12th argument,
--     the GUID, plain outside an instance (M6).
-- Sent: the guild line and the whispers through C_ChatInfo.SendChatMessage
-- (the warnings paced by the core, M3), invites through
-- C_PartyInfo.InviteUnit and the convert through C_PartyInfo.ConvertToRaid
-- (M1, M2: no click needed).

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local API = PP.API
local CI = PP.CoreInvite
local Live = {}
PP.CoreInviteLive = Live

-- The system lines the run reads, by the client's globals (never a shape of
-- ours); one the client lacks is skipped.
Live.LINES = {
    { kind = "declined", global = "ERR_DECLINE_GROUP_S" },
    { kind = "grouped", global = "ERR_ALREADY_IN_GROUP_S" },
    { kind = "notfound", global = "ERR_CHAT_PLAYER_NOT_FOUND_S" },
    { kind = "notfound", global = "ERR_BAD_PLAYER_NAME_S" },
    { global = "ERR_GROUP_FULL" },
    { global = "ERR_RAID_GROUP_FULL" },
}
Live.EVENTS = { "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "CHAT_MSG_SYSTEM", "CHAT_MSG_WHISPER",
                "PLAYER_REGEN_ENABLED", "LOADING_SCREEN_ENABLED" }

local core
local active = false
local listeners = {}

-- fn(): the run or the group changed (the page redraws).
function Live.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed()
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn)
        if not ok then API.Fail("corelead page", err) end
    end
end

local function plain(v)
    if API.IsSecret(v) then return nil end
    return v
end

-- The group now, as the core reads it.
function Live.Group()
    local g = { inGroup = plain(IsInGroup()) == true, guids = {} }
    if not g.inGroup then
        g.size = 1
        return g
    end
    g.isRaid = plain(IsInRaid()) == true
    g.isLeader = plain(UnitIsGroupLeader("player")) == true
    local assist = rawget(_G, "UnitIsGroupAssistant")
    g.isAssistant = type(assist) == "function" and plain(assist("player")) == true
    local n = plain(GetNumGroupMembers())
    n = type(n) == "number" and n or 1
    g.size = math.max(n, 1)
    local me = plain(UnitGUID("player"))
    local units = {}
    if g.isRaid then
        for i = 1, n do units[#units + 1] = "raid" .. i end
    else
        for i = 1, 4 do units[#units + 1] = "party" .. i end
    end
    for _, unit in ipairs(units) do
        local guid = plain(UnitGUID(unit))
        if type(guid) == "string" and guid ~= "" and guid ~= me then g.guids[guid] = true end
    end
    return g
end

function Live.Settings()
    local db = PP.db
    return { delay = db.coreInviteDelay, whisper = db.coreInviteWhisper ~= false, guild = db.coreInviteGuild ~= false,
             swap = db.coreInviteSwap ~= false }
end

local function formats()
    local out = {}
    for _, l in ipairs(Live.LINES) do
        local fmt = rawget(_G, l.global)
        if type(fmt) == "string" and fmt ~= "" then out[#out + 1] = { kind = l.kind, fmt = fmt } end
    end
    return out
end

local function send(text, chatType, target)
    local ci = rawget(_G, "C_ChatInfo")
    local fn = type(ci) == "table" and ci.SendChatMessage or rawget(_G, "SendChatMessage")
    fn(text, chatType, nil, target)
end

-- The core, made once: its runs and pending invites live for the session.
function Live.Core()
    if core then return core end
    core = CI.New({
        now = GetTime,
        clock = time,
        after = function(s, fn) C_Timer.After(s, fn) end,
        group = Live.Group,
        inCombat = function() return API.InCombat() end,
        lockdown = function() return API.ChatLockdown() end,
        settings = Live.Settings,
        text = function(...) return PP.LComm(...) end,
        guildLine = function(text) send(text, "GUILD") end,
        whisper = function(name, text) send(text, "WHISPER", name) end,
        invite = function(name) C_PartyInfo.InviteUnit(name) end,
        convert = function() C_PartyInfo.ConvertToRaid() end,
        hold = function() return PP.db.coreInviteHoldUntil end,
        setHold = function(t) PP.Settings.SetCoreInviteHold(t) end,
        fail = function(key, err) API.Fail(key, err) end,
        changed = changed,
    })
    return core
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, ...)
    if not active then return end
    local c = Live.Core()
    if event == "GROUP_ROSTER_UPDATE" or event == "PARTY_LEADER_CHANGED" then
        c.GroupChanged()
    elseif event == "CHAT_MSG_SYSTEM" then
        local text = plain((...))
        local kind, name = CI.ParseLine(text, formats())
        if kind then c.SystemLine(kind, name) end
    elseif event == "CHAT_MSG_WHISPER" then
        local text, sender = ...
        local guid = select(12, ...)
        c.Whisper(plain(text), plain(guid), plain(sender))
    elseif event == "PLAYER_REGEN_ENABLED" then
        c.CombatEnded()
        changed()
    elseif event == "LOADING_SCREEN_ENABLED" then
        c.LoadingScreen()
    end
end)

-- Live while the plugin has a mode. Turned off with a run going (the switch,
-- the rank, another guild): the run ends and a chat line says why, since the
-- page is gone (section 3).
-- An authority change (a new mode or team, the switch off): a run going
-- ends, and a chat line says so.
function Live.EndRun()
    if core and core.Current() then
        core.AuthorityLost()
        API.Print(PP.L("COREINV_AUTHORITY_LOST"))
    end
end

function Live.SetActive(on)
    on = on == true
    if on == active then return end
    active = on
    if on then
        API.RegisterEvents(frame, Live.EVENTS)
        return
    end
    frame:UnregisterAllEvents()
    Live.EndRun()
end
function Live.Active() return active end

Live._test = { frame = frame, reset = function() core, active = nil, false; frame:UnregisterAllEvents() end }
