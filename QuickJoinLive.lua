-- QuickJoinLive.lua: Quick Join on the client (#171, docs/QUICK-JOIN.md
-- sections 4, 5 and 7): the core's reads, the events while the Social window
-- shows, the request from a click, the kill switch. Nothing is sent to the
-- guild, and nothing is saved but the setting. The game's own Quick Join is
-- switched off on Forever while its data still answers (docs/FOREVER-PROBE.md,
-- M17); if Blizzard turns it on, ours steps aside (Native).

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local QJ = PP.QuickJoin
local Live = {}
PP.QuickJoinLive = Live

Live.SETTLE = 0.5       -- s after an event, one read for all that came with it
Live.EVENTS = { "SOCIAL_QUEUE_UPDATE", "LFG_LIST_SEARCH_RESULT_UPDATED", "GROUP_ROSTER_UPDATE", "FRIENDLIST_UPDATE",
                "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ADDON_RESTRICTION_STATE_CHANGED" }

local model = { rows = {}, secret = 0 }     -- the newest read
local sent = {}                             -- requests: group GUID -> GetTime()
local gen = 0                               -- moved by a stop: an older timer does nothing
local watching, pending = false, false
local demo                                  -- /pp demo rejoindre: its model, nothing real asked
local stats = { reads = 0, asked = 0 }      -- for /pp erreurs
local listeners = {}
local frame

function Live.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed() for _, fn in ipairs(listeners) do fn() end end

local function fnOf(space, name)
    local t = rawget(_G, space)
    return type(t) == "table" and t[name] or nil
end
local function plain(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if not ok or API.IsSecret(v) then return nil end
    return v
end

-- Blizzard's own Quick Join is there: the Social window's own test (SocialUI.lua).
function Live.Native()
    return plain(fnOf("C_SocialQueue", "IsSystemSupported")) == true and plain(fnOf("C_SocialQueue", "IsSystemEnabled")) == true
end
function Live.On() return PP.db ~= nil and PP.db.quickJoin ~= false and not Live.Native() end

local function windowOpen()
    local f = rawget(_G, "SocialUIFrame")
    return type(f) == "table" and f:IsShown() == true
end

-- "First Surname", as Forever names a character. Whether Battle.net and the
-- friends list give the surname isn't measured: a name without one is shown,
-- never asked or whispered.
local function whole(name) return name:find("%S%s+%S") ~= nil end

local function named(name)
    return type(name) == "string" and not API.IsSecret(name) and name ~= "" and name or nil
end

-- Who a member is to the player: a guildmate, a Battle.net friend's character
-- or a character friend; nil for anyone else (their name can't be had whole).
local function person(guid)
    local row = PP.Roster.ByGuid(guid)
    if row and row.name then return { name = row.name, classToken = row.classToken, tie = "guild" } end
    local a = plain(fnOf("C_BattleNet", "GetGameAccountInfoByGUID"), guid)
    if type(a) == "table" and not API.IsSecret(a.playerGuid) and a.playerGuid == guid then
        local name = named(a.characterName)
        if name then return { name = name, tie = "friend", full = whole(name) } end
    end
    if plain(fnOf("C_FriendList", "IsFriend"), guid) == true then
        for i = 1, plain(fnOf("C_FriendList", "GetNumFriends")) or 0 do
            local f = plain(fnOf("C_FriendList", "GetFriendInfoByIndex"), i)
            if type(f) == "table" and not API.IsSecret(f.guid) and f.guid == guid then
                local name = named(f.name)
                if name then return { name = name, tie = "friend", full = whole(name) } end
            end
        end
    end
end

local function deps()
    return {
        secret = API.IsSecret, now = GetTime(), me = plain(UnitGUID, "player"), person = person,
        groups = fnOf("C_SocialQueue", "GetAllGroups"),
        info = function(g)
            local canJoin, _, _, _, _, _, _, leader = C_SocialQueue.GetGroupInfo(g)
            if API.IsSecret(canJoin) or canJoin ~= nil then return { canJoin = canJoin, leaderGUID = leader } end
        end,
        members = fnOf("C_SocialQueue", "GetGroupMembers"), queues = fnOf("C_SocialQueue", "GetGroupQueues"),
        has = fnOf("C_LFGList", "HasSearchResultInfo"), result = fnOf("C_LFGList", "GetSearchResultInfo"),
        activity = fnOf("C_LFGList", "GetActivityFullName"), leader = fnOf("C_LFGList", "GetSearchResultLeaderInfo"),
        member = fnOf("C_LFGList", "GetSearchResultPlayerInfo"), counts = fnOf("C_LFGList", "GetSearchResultMemberCounts"),
    }
end

local function grouped() return plain(IsInGroup) == true end

function Live.Read()
    if grouped() then sent = {} end             -- joined someone: what was asked is over
    model = QJ.Build(deps())
    stats.reads = stats.reads + 1
    return model
end

function Live.Model() return demo or model end
function Live.IsDemo() return demo ~= nil end
function Live.Count() return #Live.Model().rows end
function Live.Blocked(row) return QJ.Blocked(row, sent, GetTime()) end
function Live.Held(row) return QJ.Held(sent, row.guid, GetTime()) end
function Live.Details(row) return row.details or QJ.Details(deps(), row) end
-- What keeps the player from asking anyone now.
function Live.Barred()
    if API.InCombat() then return "combat" end
    if grouped() and not demo then return "grouped" end
end

local function soon()
    if pending or not watching then return end
    pending = true
    local mine = gen
    C_Timer.After(Live.SETTLE, function()
        if mine ~= gen then return end
        pending = false
        Live.Read()
        changed()
    end)
end

local function stop()
    gen = gen + 1
    watching, pending, demo = false, false, nil
    if frame then frame:UnregisterAllEvents() end
end

-- Follow the Social window: read and listen while it shows and the module is
-- on, nothing at all otherwise. SocialTab calls it at every placement and hide.
function Live.Follow()
    local want = Live.On() and windowOpen()
    if not want then
        if watching then stop() end
        return
    end
    if watching then return end
    watching = true
    if not frame then
        frame = CreateFrame("Frame")
        frame:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_DISABLED" then return changed() end      -- the button only
            soon()
        end)
    end
    API.RegisterEvents(frame, Live.EVENTS)
    Live.Read()
    changed()
end

-- « S'inscrire »: one click, a fresh read, one request to join through the
-- person the row showed, or the reason why not. The client answers nothing, so
-- true only means asked.
function Live.Ask(pick)
    if not Live.On() then return false, "off" end
    local now = GetTime()
    local m = demo or Live.Read()
    local p, why = QJ.Check(m, pick, sent, now, { combat = API.InCombat(), grouped = grouped() and not demo })
    if not p then
        stats.refused = why
        changed()
        return false, why
    end
    sent[pick.guid] = now
    if demo then
        API.Print(PP.L("QUICKJOIN_DEMO_ASKED", PP.Annuaire.Esc(p.name)))
    else
        local r = PP.GroupesLive.MyRoles() or {}
        local ok, err = pcall(fnOf("C_PartyInfo", "RequestInviteFromUnit"), p.name, r.t == true, r.h == true, r.d == true)
        if not ok then
            sent[pick.guid] = nil
            API.Fail("quick join", err)
            changed()
            return false, "failed"
        end
        stats.asked = stats.asked + 1
    end
    C_Timer.After(QJ.HOLD, function() if Live.On() then changed() end end)     -- askable again: a redraw only
    changed()
    return true
end

-- The setting changed (PP.Settings.SetQuickJoin): off closes the page and ends
-- everything here; on, the tab is back at once in an open window.
function Live.Toggled()
    if not Live.On() then
        stop()
        model, sent = { rows = {}, secret = 0 }, {}
    end
    PP.SocialTab.Place()
    Live.Follow()
    changed()
end

-- /pp demo rejoindre: the model shown instead of the real one until the window closes.
function Live.SetDemo(m)
    demo = m
    changed()
end

-- For /pp erreurs: what live use needs told (docs/QUICK-JOIN.md section 9).
function Live.StateText()
    if Live.Native() then return PP.L("QUICKJOIN_STATE_NATIVE") end
    if not Live.On() then return PP.L("QUICKJOIN_STATE_OFF") end
    if stats.reads == 0 then return PP.L("QUICKJOIN_STATE_IDLE") end
    local text = PP.L("QUICKJOIN_STATE_READ", stats.reads, #model.rows, model.secret, stats.asked)
    if stats.refused then text = text .. " · " .. PP.L("QUICKJOIN_STATE_REFUSED", stats.refused) end
    return text
end

PP.Roster.OnChange(function() soon() end)       -- a guildmate's name the first read lacked

Live._test = { sent = function() return sent end, watching = function() return watching end,
               frame = function() return frame end }
