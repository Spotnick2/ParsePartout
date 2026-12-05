-- GroupesNotify.lua: "a group was listed" (#75; docs/GROUPES.md, "A group
-- was listed"). When a guildmate posts a listing the player could join, a
-- chat line with [Voir] and a toast (GroupesToast.lua), each opt-in, from the
-- ranks the player didn't mute. Quiet by design (the owner: "the key here is
-- non-intrusive"): no sound, at most one emission a minute, nothing during a
-- loading screen, nothing in combat unless asked, never for what the board
-- already shows.
--   - The trigger is the core's (Groupes.lua): a listing id never accepted
--     from its sender. Told only when it came on GUILD and is fresh (its wire
--     age 0 or 1: built in its first 120 s), so a catch-up answer (WHISPER)
--     or the first refresh a reloaded client hears stays silent.
--   - Queued only if the player could join it as first heard (the count's
--     filter on that copy): a later edit of the same id that makes it
--     joinable is not a new post (#66's case, not this one).
--   - Queued as its exact token (sender, type, id), never the entry key a
--     newer id would take over. The core observes an id once (a reset
--     clears both), so the queue holds no duplicate.
--   - Flushed after the board's redraw (GroupesLive.AfterDraw), once the
--     panel has marked what it shows seen and the count is current: a token
--     is told only while the count holds it (Groupes.Eligible under the
--     board's filters, not seen, not expired, not hidden) and its poster's
--     rank isn't muted. So a player in a group is never told.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API, Groupes, GroupesLive, Roster = PP.API, PP.Groupes, PP.GroupesLive, PP.Roster
local L = function(...) return PP.L(...) end
local Notify = {}
PP.GroupesNotify = Notify

Notify.FRESH_AGE = 1      -- min: a first copy this old at most is a new post
Notify.GAP = 60           -- s between two emissions
Notify.RANK_BOXES = 10    -- the guild's ranks the options page can show (the game's maximum)

local queue = {}              -- tokens waiting, oldest first (the core observes each once)
local lastEmit                -- when the last emission went out (a reset keeps it: still one a minute)
local wakeDue = false         -- a wake at the end of the pacing gap is scheduled
local loading = true          -- a loading screen: from load to the first PLAYER_ENTERING_WORLD, then each one

--------------------------------------------------------------------------------
-- Settings
--------------------------------------------------------------------------------

-- Opt-in, both off by default (an explicit true, never Options' default-on).
function Notify.ChatOn() return PP.db ~= nil and PP.db.groupListedChat == true end
function Notify.ToastOn() return PP.db ~= nil and PP.db.groupListedToast == true end
function Notify.On() return Notify.ChatOn() or Notify.ToastOn() end
-- "Attendre la fin du combat", on by default.
function Notify.CombatHold() return PP.db == nil or PP.db.groupListedCombat ~= false end

-- The ranks the player muted, by Directory.RankKey: a rank not listed is on,
-- so one the guild adds later is too.
local function muted()
    local db = ParsePartoutDB
    local s = type(db) == "table" and rawget(db, "groups")
    return type(s) == "table" and type(s.muteRanks) == "table" and s.muteRanks or nil
end
function Notify.RankMuted(key)
    local m = muted()
    return key ~= nil and m ~= nil and m[key] == true
end
-- A poster's rank allowed: the roster row's rank name, normalised; a row or
-- a rank not found is allowed (the roster may lag).
function Notify.RankAllowed(guid)
    local row = guid and Roster.ByGuid(guid)
    local key = row and PP.Directory.RankKey(row.rank)
    return not Notify.RankMuted(key)
end

-- The guild's ranks for the options page, by the client's names, highest
-- first: { { name, key } }; or nil and the locale key that says why.
-- GuildControlGetRankName is 1-based (the roster's rankIndex is 0-based).
function Notify.Ranks()
    if not Roster.Home() then return nil, "OPTIONS_GROUP_RANKS_NONE" end
    local count, nameOf = rawget(_G, "GuildControlGetNumRanks"), rawget(_G, "GuildControlGetRankName")
    if type(count) ~= "function" or type(nameOf) ~= "function" then return nil, "OPTIONS_GROUP_RANKS_WAIT" end
    local ok, n = pcall(count)
    if not ok or API.IsSecret(n) or type(n) ~= "number" or n < 1 then return nil, "OPTIONS_GROUP_RANKS_WAIT" end
    local out, keys = {}, {}
    for i = 1, math.min(n, Notify.RANK_BOXES) do
        local got, name = pcall(nameOf, i)
        if not got or API.IsSecret(name) or type(name) ~= "string" or name == "" then
            return nil, "OPTIONS_GROUP_RANKS_WAIT"
        end
        local key = PP.Directory.RankKey(name)
        if key and key ~= "" and not keys[key] then          -- two names that normalise alike: one box
            keys[key] = true
            out[#out + 1] = { name = name, key = key }
        end
    end
    return out
end

--------------------------------------------------------------------------------
-- What is told
--------------------------------------------------------------------------------

local function guidOf(key) return type(key) == "string" and key:match("^(.*)/L$") or nil end

-- The count's target for that listing token, while the player would be told
-- about it (count: GroupesLive.Count(), or a fresh one); else nil.
function Notify.Valid(token, count)
    count = count or GroupesLive.Count()
    for _, tg in ipairs(count.targets or {}) do
        if tg.what == "listing" and tg.token == token then
            return Notify.RankAllowed(guidOf(tg.key)) and tg or nil
        end
    end
    return nil
end

local function find(model, key, id)
    for _, l in ipairs(model.listings) do
        if l.key == key and l.id == id then return l end
    end
    return nil
end

-- The listing a target names, as the model has it now.
function Notify.Listing(tg)
    local core = GroupesLive.Core()
    if not (core and tg) then return nil end
    return find(core.Model(), tg.key, tg.id)
end

-- "Tank, Soigneur": the roles sought, in the board's order.
function Notify.RolesText(need)
    local out = {}
    for _, r in ipairs(PP.GroupesPanel.ROLES) do
        if need and (need[r] or 0) > 0 then out[#out + 1] = PP.GroupesPanel.RoleWord(r) end
    end
    if #out == 0 then return L("GROUPS_LISTED_ANY") end
    return table.concat(out, ", ")
end

-- The chat line: "Hugo Sapin recrute pour Zul'Farrak : Tank, Soigneur.
-- Niv. 44+. Et 2 autres groupes. [Voir]"; no instance the client names:
-- "Hugo Sapin recrute (sortie à Strangleronce) : ...".
function Notify.Line(l, others, link)
    local P = PP.GroupesPanel
    local who = P.Person(GroupesLive.LiveSource, l.guid, l.name).name
    local tail = {}
    if (l.minLevel or 0) > 0 then tail[#tail + 1] = L("GROUPS_LISTED_LEVEL", l.minLevel) end
    if others == 1 then tail[#tail + 1] = L("GROUPS_LISTED_MORE1")
    elseif others > 1 then tail[#tail + 1] = L("GROUPS_LISTED_MORE", others) end
    tail[#tail + 1] = link
    local roles, rest = Notify.RolesText(l.need), table.concat(tail, " ")
    local a = P.Activity(l.activity)
    if a then return L("GROUPS_LISTED", who, a.name, roles, rest) end
    local what = type(l.note) == "string" and l.note ~= "" and l.note or P.KindText(l.kind)
    return L("GROUPS_LISTED_OTHER", who, what, roles, rest)
end

--------------------------------------------------------------------------------
-- The queue
--------------------------------------------------------------------------------

local function clear() queue = {} end

-- The core observed a listing (GroupesLive.OnListed): its entry is already
-- this copy, so the model shows it as first heard. Never while the demo owns
-- the board: closing the finder ends it at once, before the redraw that
-- would drop it (Flush drops what was queued before the demo started).
function Notify.Observed(info)
    if not Notify.On() or not GroupesLive.Source().live then return end
    if type(info) ~= "table" or info.channel ~= "GUILD" then return end
    if type(info.age) ~= "number" or info.age > Notify.FRESH_AGE then return end
    local core = GroupesLive.Core()
    local model = core and core.Model()
    local l = model and find(model, info.key, info.id)
    if not (l and PP.GroupesPanel.CountFilter(GroupesLive.LiveSource, model)(l)) then return end
    queue[#queue + 1] = Groupes.ListingToken(info)
    GroupesLive.Changed()
end

-- Held: a loading screen, or combat with "Attendre la fin du combat".
function Notify.Holding()
    return loading or (Notify.CombatHold() and API.InCombat())
end

-- One wake at a time; one left over from before a reset only redraws.
local function wake(delay)
    if wakeDue then return end
    wakeDue = true
    C_Timer.After(delay, function()
        wakeDue = false
        GroupesLive.Changed()
    end)
end

local function emit(tg, others)
    local l = Notify.Listing(tg)
    if not l then return end
    if Notify.ChatOn() then API.Print(Notify.Line(l, others, GroupesLive.Link(tg))) end
    if Notify.ToastOn() then PP.GroupesToast.Show(l, tg, others) end
end

-- After each redraw: the shown toast checked, then what waits, told if it
-- may be now. The newest is named (the count's order: listings newest
-- first), the others that are still valid counted. Both outputs off, the
-- queue was dropped by the setter.
function Notify.Flush()
    PP.GroupesToast.Check()
    if not GroupesLive.Source().live then return clear() end     -- the demo owns the board (dev builds)
    if #queue == 0 or Notify.Holding() then return end
    local t = GetTime()
    if lastEmit and t - lastEmit < Notify.GAP then
        wake(lastEmit + Notify.GAP - t)
        return
    end
    local count = GroupesLive.Count()
    local keep = {}
    for _, tok in ipairs(queue) do
        if Notify.Valid(tok, count) then keep[tok] = true end
    end
    clear()
    local named, others = nil, 0
    for _, tg in ipairs(count.targets or {}) do
        if keep[tg.token] then
            if named then others = others + 1 else named = tg end
        end
    end
    if not named then return end
    lastEmit = t
    emit(named, others)
end

-- A setting changed (PP.Settings): the toast's own off closes it at once;
-- both outputs off drop what waits; the combat hold turned off may release
-- it, a rank muted closes the toast at the next redraw.
function Notify.SettingsChanged()
    if not Notify.ToastOn() then PP.GroupesToast.Hide() end
    if not Notify.On() then clear() end
    GroupesLive.Changed()
end

GroupesLive.OnListed(Notify.Observed)
GroupesLive.AfterDraw(Notify.Flush)
-- A reset (the board off, a guild change): what waits was the old core's. The
-- toast closes with the count, recounted at once (GroupesLive).
GroupesLive.OnReset(clear)
-- The count changed outside a redraw (the panel marked rows seen): the
-- toast's listing may be one of them.
GroupesLive.OnCount(function() PP.GroupesToast.Check() end)

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LEAVING_WORLD" then
        loading = true
    elseif event == "PLAYER_ENTERING_WORLD" then
        loading = false
        if #queue > 0 then GroupesLive.Changed() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if #queue > 0 then GroupesLive.Changed() end
    elseif event == "GROUP_ROSTER_UPDATE" then
        -- Joining a group closes the toast at once, ahead of the board's
        -- debounce: that group can't be joined any more.
        local inGroup = IsInGroup()
        if not API.IsSecret(inGroup) and inGroup == true then PP.GroupesToast.Hide() end
    end
end)
API.RegisterEvents(frame, { "PLAYER_LEAVING_WORLD", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
                            "GROUP_ROSTER_UPDATE" })
