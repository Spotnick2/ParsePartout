-- GroupesLive.lua: the group board's core (Groupes.lua) on the real client
-- (#6; docs/GROUPES.md). It builds the core with the client's calls (Comm's
-- transport, the roster, the group, the activities, the invite), feeds it the
-- board's messages and events, ticks it every 15 s, and owns the switch
-- (PP.db.groupBoard, docs/GROUPES.md "The kill switch"):
--   - read before anything starts: off at login, no core, no timer;
--   - turned off, the core ends its live state through the normal paths and
--     keeps ticking only its removals (GX, LX, GW) until none is left, then
--     resets itself. Nothing is received meanwhile;
--   - turned on again, a fresh core starts at once, with the query timing the
--     old one handed on;
--   - a guild change resets every core, a draining one included.
-- And what the board tells the player when its page is closed (PR D): a new
-- applicant's chat line with its [Voir] link and the sound, and the count of
-- what is new (Groupes.lua's Unseen) that our tab and the minimap button show.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API, Groupes, Roster = PP.API, PP.Groupes, PP.Roster
local GroupesLive = {}
PP.GroupesLive = GroupesLive

GroupesLive.TICK = 15            -- s between two ticks of the cores
GroupesLive.GROUP_DEBOUNCE = 1   -- s: GROUP_ROSTER_UPDATE comes in bursts (three, P7)
GroupesLive.REDRAW_GAP = 0.5     -- s between two redraws
GroupesLive.CATEGORY_KIND = { [2] = "d", [114] = "r" }   -- Donjons, Raids; anything else "a"
GroupesLive.SOUND = 8960         -- a new applicant: the ready check's (P10, picked by ear)
GroupesLive.SOUND_GAP = 15       -- s: at most one sound in that time
GroupesLive.LINK = "^addon:ParsePartout:g:(%d+)"

local core                       -- the enabled core, or nil
local draining = {}              -- switched-off cores still sending their removals
local carry                      -- the query timing the last switched-off core handed on
local ticker
local sinceWorld = true          -- a loading screen since the page last asked
local listeners = {}
local links, linkN = {}, 0       -- [Voir]: [n] = a target; n never reused in the session
local lastSound                  -- when the last applicant's sound played
local NONE = { n = 0, applicants = 0, answers = 0, listings = 0, targets = {} }
local count = NONE               -- the last count (Recount)
local countListeners = {}

-- The switch, before the saved settings: off.
function GroupesLive.On() return PP.db ~= nil and PP.db.groupBoard ~= false end
function GroupesLive.Core() return core end

-- fn(): the board's model changed (the panel redraws).
function GroupesLive.OnChange(fn) listeners[#listeners + 1] = fn end
-- #75's hooks (GroupesNotify): fn(info) for a listing observed (the core's
-- alert "listing"); fn() after each redraw, once the panel has marked what it
-- shows seen and the count is current; fn() when the board is reset (the
-- switch, a guild change).
local listedListeners, afterDraw, resetListeners = {}, {}, {}
function GroupesLive.OnListed(fn) listedListeners[#listedListeners + 1] = fn end
function GroupesLive.AfterDraw(fn) afterDraw[#afterDraw + 1] = fn end
function GroupesLive.OnReset(fn) resetListeners[#resetListeners + 1] = fn end
local function each(list, what, ...)
    for _, fn in ipairs(list) do
        local ok, err = pcall(fn, ...)
        if not ok then API.Fail(what, err) end
    end
end
local drawQueued, lastDraw = false, nil
local function redraw()
    drawQueued, lastDraw = false, GetTime()
    each(listeners, "groupes redraw")
    GroupesLive.Recount()
    each(afterDraw, "groupes after draw")
end
-- At most twice a second, never inside the core's own call.
local function changed()
    if drawQueued then return end
    drawQueued = true
    local wait = lastDraw and math.max(0, lastDraw + GroupesLive.REDRAW_GAP - GetTime()) or 0
    C_Timer.After(wait, redraw)
end
GroupesLive.Changed = changed   -- the demo's core reports through it too

--------------------------------------------------------------------------------
-- The client's side of the core's dependencies
--------------------------------------------------------------------------------

local function plain(v) if not API.IsSecret(v) then return v end end

-- The others in the group, by GUID: UnitGUID, else the roster by the unit's
-- "First Surname" (P7: both readable on 71139). Raid units include the player.
function GroupesLive.Group()
    local inGroup = plain(IsInGroup()) == true
    local n = plain(GetNumGroupMembers())
    n = type(n) == "number" and n or 0
    local guids = {}
    local raid = inGroup and plain(IsInRaid()) == true
    if inGroup then
        local prefix, count = raid and "raid" or "party", raid and n or n - 1
        for i = 1, count do
            local unit = prefix .. i
            local guid = plain(UnitGUID(unit))
            if type(guid) ~= "string" then
                local name = plain(GetUnitName(unit, false))
                local row = type(name) == "string" and Roster.Lookup(name) or nil
                guid = row and row.guid
            end
            if type(guid) == "string" then guids[guid] = true end
        end
        local me = plain(UnitGUID("player"))
        if type(me) == "string" then guids[me] = nil end
    end
    return { inGroup = inGroup, isLeader = inGroup and plain(UnitIsGroupLeader("player")) == true,
             size = inGroup and math.max(n, 1) or 1, guids = guids, raid = raid }
end

-- The class's roles (UnitGetAvailableRoles: tank, healer, dps), nil when
-- unknown: the core then offers every role.
function GroupesLive.MyRoles()
    local fn = rawget(_G, "UnitGetAvailableRoles")
    if type(fn) ~= "function" then return nil end
    local ok, t, h, d = pcall(fn, "player")
    if not ok or API.IsSecret(t) or API.IsSecret(h) or API.IsSecret(d) then return nil end
    local roles = { t = t == true or nil, h = h == true or nil, d = d == true or nil }
    if not (roles.t or roles.h or roles.d) then return nil end
    return roles
end

-- An activity's kind (by its category) and its maximum, or nil.
function GroupesLive.Activity(id)
    local lfg = rawget(_G, "C_LFGList")
    local fn = type(lfg) == "table" and lfg.GetActivityInfoTable
    if type(fn) ~= "function" then return nil end
    local ok, info = pcall(fn, id)
    if not ok or type(info) ~= "table" then return nil end
    local cat, max = plain(info.categoryID), plain(info.maxNumPlayers)
    return { kind = GroupesLive.CATEGORY_KIND[cat] or "a", max = type(max) == "number" and max or 0 }
end

-- The game's invite, from the leader's click (P4). It returns nothing; a
-- raise never breaks the click.
function GroupesLive.Invite(name)
    local party = rawget(_G, "C_PartyInfo")
    local fn = type(party) == "table" and party.InviteUnit
    if type(fn) ~= "function" then return false, "invite" end
    if not pcall(fn, name) then return false, "invite" end
    return true
end

-- The group as the panel shows it (the publish form's chips): every member,
-- the player first, { guid, name, classToken, level, me }; and the leader's
-- name when it isn't the player. Raid units include the player.
function GroupesLive.Members()
    local out, leader = {}, nil
    local function add(unit, me)
        local name = plain(GetUnitName(unit, false))
        if type(name) ~= "string" or name == "" then return end
        local _, token = UnitClass(unit)
        local guid = plain(UnitGUID(unit))
        if type(guid) ~= "string" then
            local row = Roster.Lookup(name)
            guid = row and row.guid
        end
        out[#out + 1] = { guid = guid, name = name, classToken = plain(token), level = plain(UnitLevel(unit)), me = me }
        if not me and plain(UnitIsGroupLeader(unit)) == true then leader = name end
    end
    add("player", true)
    if plain(IsInGroup()) == true then
        local n = plain(GetNumGroupMembers())
        n = type(n) == "number" and n or 0
        local raid = plain(IsInRaid()) == true
        local me = plain(UnitGUID("player"))
        for i = 1, raid and n or n - 1 do
            local unit = (raid and "raid" or "party") .. i
            if not (raid and plain(UnitGUID(unit)) == me) then add(unit, false) end
        end
    end
    return out, leader
end

-- What the panel's eligibility reads about the player (Groupes.Eligible's
-- `me`, without `leading`: the model says that).
function GroupesLive.Me()
    local self = Roster.Self()
    local g = GroupesLive.Group()
    local _, token = UnitClass("player")
    return { guid = self and self.guid, level = plain(UnitLevel("player")) or 0, roles = GroupesLive.MyRoles(),
             classToken = plain(token), inGroup = g.inGroup, isLeader = g.isLeader, size = g.size, raid = g.raid }
end

-- The game's whisper box on a guildmate (P5: ChatFrameUtil.SendTell from a
-- click opens it on the name; the player types and sends).
function GroupesLive.Whisper(name)
    local util = rawget(_G, "ChatFrameUtil")
    local fn = type(util) == "table" and util.SendTell
    if type(fn) ~= "function" or type(name) ~= "string" then return false end
    return (pcall(fn, name))
end

--------------------------------------------------------------------------------
-- What the player is told (PR D): the applicant's line and sound, the count
--------------------------------------------------------------------------------

-- The applicant's sound, following the game's sound settings. Ticking its
-- setting plays it too.
function GroupesLive.Sound()
    local play = rawget(_G, "PlaySound")
    if type(play) == "function" then pcall(play, GroupesLive.SOUND, "SFX") end
end

-- A [Voir] link to a target: |Haddon:ParsePartout:g:<n>|h, n a session
-- counter, never a name or a GUID. The map is cleared with the board (a
-- guild change, the switch); n keeps growing, so an old link never names a
-- newer entry.
function GroupesLive.Link(target)
    linkN = linkN + 1
    links[linkN] = target
    return "|cffe8b03a|Haddon:ParsePartout:g:" .. linkN .. "|h[" .. PP.L("GROUPS_VIEW") .. "]|h|r"
end
local function forgetLinks() links = {} end

-- The core's alert: a new applicant to the player's listing (once per
-- applicant per listing, the core's rule). One chat line, "Théo Mousse
-- postule comme Soigneur pour Zul'Farrak. [Voir]", and the sound at most
-- once in SOUND_GAP; each its own setting.
function GroupesLive.Alert(what, info)
    if what == "listing" then
        if GroupesLive.On() then each(listedListeners, "groupes listed", info) end
        return
    end
    if what ~= "applicant" or not GroupesLive.On() then return end
    local P = PP.GroupesPanel
    if PP.db.groupChat ~= false then
        local who = P.Person(GroupesLive.LiveSource, info.guid, info.name).name
        local link = GroupesLive.Link({ what = "applicant", token = Groupes.ApplicantToken(info) })
        local a = P.Activity(info.activity)
        if a then API.Print(PP.L("GROUPS_ALERT_APPLICANT", who, P.RoleWord(info.role), a.name, link))
        else API.Print(PP.L("GROUPS_ALERT_APPLICANT_ANY", who, P.RoleWord(info.role), link)) end
    end
    if PP.db.groupSound ~= false then
        local t = GetTime()
        if not lastSound or t - lastSound >= GroupesLive.SOUND_GAP then
            lastSound = t
            GroupesLive.Sound()
        end
    end
end

-- The count on the live board (never the demo's), with the panel's filters:
-- a listing counts when the board would list it as one the player can join.
-- None outside Parse Partout: a guild change resets the core. fn(count): it
-- changed.
function GroupesLive.OnCount(fn) countListeners[#countListeners + 1] = fn end
function GroupesLive.Count() return count end
-- m: the live core's Model() just read, when the caller has it.
function GroupesLive.Recount(m)
    local new = NONE
    if core then
        m = m or core.Model()
        new = core.Unseen(PP.GroupesPanel.CountFilter(GroupesLive.LiveSource, m), m)
    end
    local was = count.n
    count = new
    if new.n == was then return count end
    for _, fn in ipairs(countListeners) do
        local ok, err = pcall(fn, count)
        if not ok then API.Fail("groupes count", err) end
    end
    return count
end

-- Opens the finder on our page at what the count names first (the minimap's
-- left-click); false when nothing is new.
function GroupesLive.OpenNew()
    local c = GroupesLive.Recount()
    if c.n == 0 then return false end
    PP.FinderTab.Open(c.targets[1])
    return true
end

-- A [Voir] click, from either mouse button (measured: porting guide): the
-- finder on our page at its target; an unknown or forgotten one opens the
-- board.
function GroupesLive.OnLink(link)
    if type(link) ~= "string" then return false end
    local n = link:match(GroupesLive.LINK)
    if not n then return false end
    PP.FinderTab.Open(links[tonumber(n)])
    return true
end
local registry = rawget(_G, "EventRegistry")
if type(registry) == "table" and type(registry.RegisterCallback) == "function" then
    registry:RegisterCallback("SetItemRef", function(_, link) GroupesLive.OnLink(link) end, GroupesLive)
end

-- A new serial over the saved last one (docs/GROUPES.md, "Serials").
function GroupesLive.Serial()
    local s = Groupes.NextSerial(time(), PP.db and tonumber(PP.db.groupSerial))
    if PP.db then PP.db.groupSerial = s end
    return s
end

local function build()
    core = Groupes.NewCore({
        send = PP.Comm.Send,
        now = GetTime,
        after = C_Timer.After,
        random = function(lo, hi) return lo + math.random() * (hi - lo) end,
        guild = Roster.Guild,
        lookup = Roster.Lookup,
        byGuid = Roster.ByGuid,
        self = Roster.Self,
        group = GroupesLive.Group,
        myLevel = function() return plain(UnitLevel("player")) or 0 end,
        myRoles = GroupesLive.MyRoles,
        lockdown = API.ChatLockdown,
        activity = GroupesLive.Activity,
        invite = GroupesLive.Invite,
        serial = GroupesLive.Serial,
        alert = GroupesLive.Alert,
        changed = changed,
    }, carry)
    carry = nil
    return core
end

--------------------------------------------------------------------------------
-- The tick and the switch
--------------------------------------------------------------------------------

local function tick()
    for i = #draining, 1, -1 do
        local c = draining[i]
        c.Tick()
        if not c.Draining() then table.remove(draining, i) end
    end
    if core then core.Tick() end
end

-- The timer runs while a core does, enabled or draining.
local function syncTicker()
    local wanted = core ~= nil or #draining > 0
    if wanted and not ticker then
        ticker = C_Timer.NewTicker(GroupesLive.TICK, function() tick(); syncTicker() end)
    elseif ticker and not wanted then
        ticker:Cancel()
        ticker = nil
    end
end

-- Starts or ends the board after the setting changed (PP.Settings.SetGroupBoard).
function GroupesLive.Toggled()
    if GroupesLive.On() then
        if not core then build() end
    elseif core then
        carry = core.Disable()
        if core.Draining() then draining[#draining + 1] = core end
        core = nil
    end
    forgetLinks()
    each(resetListeners, "groupes reset")
    syncTicker()
    PP.FinderTab.Toggled()
    GroupesLive.Recount()
    changed()
end

-- What the panel draws from and acts on: the live board, or the demo's
-- (GroupesDemo, dev builds), never both.
local liveSource = {
    live = true,
    core = function() return core end,
    byGuid = Roster.ByGuid,
    mainName = function(guid) return PP.Directory.MainName(Roster.Model(), guid) end,
    me = GroupesLive.Me,
    members = GroupesLive.Members,
    whisper = GroupesLive.Whisper,
}
function GroupesLive.Source()
    local demo = PP.GroupesDemo and PP.GroupesDemo.Source()
    return demo or liveSource
end
GroupesLive.LiveSource = liveSource

-- Our page shown (FinderTab): catch up, with the shorter gap after a loading
-- screen. Never for the demo.
function GroupesLive.PageShown()
    if not core or not GroupesLive.Source().live then return end
    core.Query(sinceWorld and "world" or "page")
    sinceWorld = false
end

-- Off, there is no enabled core: nothing is received (a draining one hears nothing).
PP.Comm.On(Groupes.KINDS, function(kind, fields, channel, sender)
    if not core then return end
    core.OnMessage(kind, fields, channel, sender)
end)

Roster.OnChange(function(what)
    if what == "guild" then
        for _, c in ipairs(draining) do c.Reset() end
        draining = {}
        if core then core.Reset() end
        forgetLinks()
        each(resetListeners, "groupes reset")
        syncTicker()
        GroupesLive.Recount()
    elseif core then
        -- Every read, one that changed nothing too: it is still a read newer
        -- than an entry's last message (the logoff rule, #89).
        core.RosterChanged(GetTime(), what == "same")
    end
end)

local groupDue = false
local function groupSoon()
    if groupDue then return end
    groupDue = true
    C_Timer.After(GroupesLive.GROUP_DEBOUNCE, function()
        groupDue = false
        if core then core.GroupChanged() end
    end)
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        if GroupesLive.On() and not core then build() end
        syncTicker()
    elseif event == "PLAYER_ENTERING_WORLD" then
        sinceWorld = true
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PARTY_LEADER_CHANGED" then
        if core then groupSoon() end
    end
end)
API.RegisterEvents(frame, { "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED" })

GroupesLive._test = {
    draining = function() return draining end,
    ticker = function() return ticker end,
    reset = function()
        if ticker then ticker:Cancel() end
        core, draining, carry, ticker, sinceWorld, drawQueued, lastDraw, groupDue = nil, {}, nil, nil, true, false, nil, false
        links, linkN, lastSound, count = {}, 0, nil, NONE
    end,
    links = function() return links end,
}
