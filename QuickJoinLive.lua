-- QuickJoinLive.lua: Quick Join on the client (#171, docs/QUICK-JOIN.md
-- sections 4, 5 and 7): the core's reads, the events while the Social window
-- shows or the toast is on (QuickJoinToast.lua), the request from a click, the kill switch. Nothing is sent to the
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
                "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ADDON_RESTRICTION_STATE_CHANGED",
                "PLAYER_LEAVING_WORLD", "PLAYER_ENTERING_WORLD", "SOCIAL_UI_SOCIAL_QUEUE_SYSTEM_STATUS_UPDATED" }

local model = { rows = {}, here = {}, members = {}, secret = 0 }     -- the newest read
local sent = {}                             -- requests: group GUID -> GetTime()
local gen = 0                               -- moved by a stop: an older timer does nothing
local watching, pending = false, false
local opened = false                        -- the Social window, at the last look
local loading, entered = false, 0           -- a loading screen; when the last one ended
local login = false                         -- listening since the login, not since the player turned it on
local wakeAt                                -- the toast's next read
local demo                                  -- /pp demo rejoindre: its model, nothing real asked
local stats = { reads = 0, asked = 0 }      -- for /pp erreurs
local listeners, readers = {}, {}
local frame

function Live.OnChange(fn) listeners[#listeners + 1] = fn end
function Live.OnRead(fn) readers[#readers + 1] = fn end      -- fn(model): after each real read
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

-- The toast: only once the player said yes (nil: not asked yet).
function Live.ToastOn() return Live.On() and PP.db.quickJoinToast == true end
function Live.Loading() return loading end
function Live.Entered() return entered end
function Live.FromLogin() return login end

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
-- `rank`, whose name goes first: 1 a Battle.net friend, 2 a friend, 3 a guildmate.
-- `zone`, where they are, nil when it isn't told.
local function person(guid)
    local a = plain(fnOf("C_BattleNet", "GetGameAccountInfoByGUID"), guid)
    local bnet = type(a) == "table" and not API.IsSecret(a.playerGuid) and a.playerGuid == guid
    local friend = plain(fnOf("C_FriendList", "IsFriend"), guid) == true
    local row = PP.Roster.ByGuid(guid)
    if row and row.name then
        return { name = row.name, classToken = row.classToken, tie = "guild", rank = bnet and 1 or friend and 2 or 3,
                 zone = row.online and named(row.zone) or nil }
    end
    if bnet then
        local name = named(a.characterName)
        if name then return { name = name, tie = "friend", rank = 1, full = whole(name), zone = named(a.areaName) } end
    end
    if friend then
        for i = 1, plain(fnOf("C_FriendList", "GetNumFriends")) or 0 do
            local f = plain(fnOf("C_FriendList", "GetFriendInfoByIndex"), i)
            if type(f) == "table" and not API.IsSecret(f.guid) and f.guid == guid then
                local name = named(f.name)
                if name then return { name = name, tie = "friend", rank = 2, full = whole(name), zone = named(f.area) } end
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
        activity = fnOf("C_LFGList", "GetActivityFullName"),
        max = function(act) return C_LFGList.GetActivityInfoTable(act).maxNumPlayers end, leader = fnOf("C_LFGList", "GetSearchResultLeaderInfo"),
        member = fnOf("C_LFGList", "GetSearchResultPlayerInfo"), counts = fnOf("C_LFGList", "GetSearchResultMemberCounts"),
    }
end

local function grouped() return plain(IsInGroup) == true end

function Live.Read()
    if grouped() then sent = {} end             -- joined someone: what was asked is over
    model = QJ.Build(deps())
    stats.reads = stats.reads + 1
    if not demo then for _, fn in ipairs(readers) do fn(model) end end
    return model
end

function Live.Grouped() return grouped() end
function Live.Model() return demo or model end
function Live.IsDemo() return demo ~= nil end
function Live.Count() return #Live.Model().rows end
function Live.Blocked(row) return QJ.Blocked(row, sent, GetTime()) end
function Live.Held(row) return QJ.Held(sent, row.guid, GetTime()) end
-- Seconds before that group can be asked again.
function Live.Left(row) return math.max(1, math.ceil(QJ.HOLD - (GetTime() - (sent[row.guid] or 0)))) end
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

-- One more read in `delay` s, for the toast.
function Live.Wake(delay)
    local at, mine = GetTime() + delay, gen
    if wakeAt and wakeAt <= at then return end
    wakeAt = at
    C_Timer.After(delay, function()
        if mine ~= gen or wakeAt ~= at then return end
        wakeAt = nil
        Live.Read()
        changed()
    end)
end

local function stop()
    gen = gen + 1
    watching, pending, demo, loading, login, wakeAt = false, false, nil, false, false, nil
    if frame then frame:UnregisterAllEvents() end
end

-- Read and listen while the module is on and the Social window shows, or the
-- toast is on; nothing at all otherwise. SocialTab calls it at every placement
-- and hide.
function Live.Follow()
    local isOpen = windowOpen()
    local newly = isOpen and not opened
    opened = isOpen
    if not isOpen then demo = nil end
    if not (Live.On() and (isOpen or Live.ToastOn())) then
        if watching then
            stop()
            changed()
        end
        return
    end
    if watching then
        if newly then Live.Read() end
        return changed()
    end
    watching = true
    if not frame then
        frame = CreateFrame("Frame")
        frame:SetScript("OnEvent", function(_, event)
            if not Live.On() then return Live.Follow() end      -- Blizzard's own came on
            if event == "PLAYER_REGEN_DISABLED" then return changed() end      -- the button only
            if event == "PLAYER_LEAVING_WORLD" then loading = true return end
            if event == "PLAYER_ENTERING_WORLD" then loading, entered = false, GetTime() end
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
        model, sent = { rows = {}, here = {}, members = {}, secret = 0 }, {}
    end
    PP.SocialTab.Place()
    Live.Follow()
    changed()
end

-- The login: the toast listens from here, behind the loading screen.
function Live.Start()
    if not Live.ToastOn() then return end
    login = true
    Live.Follow()
    loading = true
end

-- The toast's setting changed: on, what is listed now is no news.
function Live.ToastToggled()
    local was = watching
    Live.Follow()
    if was and Live.ToastOn() then Live.Read() end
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
