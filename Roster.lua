-- Roster.lua: the guild roster as the Annuaire reads it (#18). Reads the
-- client's roster into plain rows, says whether a read is complete, keeps the
-- last complete read of this session for this guild, and answers "which ONE
-- member has this name" for the transport.
--
-- Never changes the guild window's settings: "Show offline members" is the
-- player's (GuildSpy's rule). A read with it off, or with a row the client
-- hasn't filled yet, is incomplete: the directory then shows the last
-- complete read, labelled, or a notice. Lookups use the newest read anyway:
-- a sender is online, so an online-only roster still has its row.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local Roster = {}
PP.Roster = Roster

Roster.REQUEST_GAP = 30   -- s between two roster requests to the server
Roster.COALESCE = 1       -- s: a burst of GUILD_ROSTER_UPDATE is one read
-- s between two scans of the guild club (professions, races): a table per
-- member, in the 1.2 MB each read threw away in a guild of 443 (#93). Under
-- Levels' 60 s poll, so a client with no other read scans at each poll.
Roster.CLUB_GAP = 55

local guild               -- the guild key of what is held
local rows, byKey, byGuid = {}, {}, {}
local why = "notread"     -- why the newest read isn't complete, nil when it is
local complete            -- { rows, at, model }: the last complete read of this guild
local lastRequest, pending
local relinkDeferred      -- the households changed in combat: the model is rebuilt after it
local applied             -- the households the newest model was built with (a roster rebuild in combat keeps them)
local profs               -- the last professions read, kept while the club is secret (#46)
local profsDeferred       -- the newest read found the club secret: read again once it lifts
local races               -- the last race ids read, by GUID, kept as profs are (#73)
local clubAt              -- GetTime() of the last scan of the club
local covered = {}        -- the GUIDs that scan read whole: anyone else in the roster scans again
local listeners = {}

-- fn(what): "guild" (the guild changed: drop everything about the old one),
-- "rows" (a read that changed something: a member, a field, why it isn't
-- complete) or "same" (a read that changed nothing, #89). In a big guild
-- GUILD_ROSTER_UPDATE comes every few seconds, mostly with nothing new: on
-- "same" the rows, the lookups and the model are the last read's, and a
-- listener skips what only a change can alter. It still hears of the read,
-- for what goes by the clock: an age on screen, a retry, the group board's
-- logoff rule (docs/GROUPES.md).
function Roster.OnChange(fn) listeners[#listeners + 1] = fn end
local function notify(what)
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn, what)
        if not ok then API.Fail("roster:" .. what, err) end
    end
end

-- A value checked for a secret BEFORE anything else, then for its type.
local function str(v) if not API.IsSecret(v) and type(v) == "string" then return v end end
local function num(v) if not API.IsSecret(v) and type(v) == "number" then return v end end

-- Whether the legacy roster's show-offline flag reads off. Only names the
-- cause of missing rows: Blizzard's guild window never sets it (its checkbox
-- writes the communitiesShowOffline CVar and filters its own list,
-- CommunitiesMemberList.lua:574-582), so no setting decides completeness.
local function offlineHidden()
    local showOffline = rawget(_G, "GetGuildRosterShowOffline")
    if type(showOffline) ~= "function" then return false end
    local ok, on = pcall(showOffline)
    return ok and not API.IsSecret(on) and on == false
end

-- Two professions lists ({ { id, name } }) with the same content.
local function sameProfs(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" or #a ~= #b then return false end
    for i = 1, #a do
        if a[i].id ~= b[i].id or a[i].name ~= b[i].name then return false end
    end
    return true
end

-- Whether a read scans the guild club too (#93); ReadClient adds the members it
-- meets that the last scan didn't read whole. A profession or a race changes
-- rarely, so not at every read: with nothing held, CLUB_GAP s after the last
-- scan, or for such a member (a join, a login before the club is filled, a
-- secret: #46). A profession learned or dropped then shows at the first read
-- after the gap: the roster's events, or Levels' poll (GuildSpy's own when it
-- is loaded).
local function clubDue()
    return not profs or GetTime() - clubAt >= Roster.CLUB_GAP
end

-- One read of the client's roster: its valid rows, why it isn't complete
-- (nil when it is: a positive total, that many valid rows, distinct GUIDs),
-- and what changed since the newest read (#89): nil (nothing), "presence"
-- (only online, offline or zone, in the rows listed in `moved`) or "rows"
-- (a member in or out, a name, a rank, a level, a note, a class, professions,
-- a race). The client's order doesn't count: it re-sorts its roster (the
-- guild window's columns). An unchanged member keeps the newest read's row
-- table and a changed one gets a new table: a row is never changed in place.
-- The rows decide completeness, whatever hides members (GuildSpy's
-- API.ReadRoster checks, measured 70338); "offline" when rows are missing
-- with the legacy flag off.
function Roster.ReadClient()
    local out, reason = {}, nil
    local total = num((GetNumGuildMembers()))
    if not total or total <= 0 then return out, "empty" end
    -- The roster once, all but the professions and races; then those, from the
    -- club's scan when one is due.
    local due = clubDue()
    local seen, kind, moved = {}, nil, nil
    for i = 1, total do
        local name, rank, rankIndex, level, class, zone, note, _, online, _, token,
              _, _, _, _, _, guid = GetGuildRosterInfo(i)
        name, rank, rankIndex, guid = str(name), str(rank), num(rankIndex), str(guid)
        if name and name ~= "" and rank and rankIndex and guid and guid:find("^Player%-") and not seen[guid] then
            seen[guid] = true
            due = due or not covered[guid]
            level, class, token = num(level), str(class) or "", str(token)
            zone, note = str(zone) or "", str(note) or ""
            -- Read as a plain false: proof of a logoff. A secret flag reads
            -- neither online nor offline (the group board's hiding rule, #6).
            local on = not API.IsSecret(online) and online == true
            local off = not API.IsSecret(online) and online == false
            local was = byGuid[guid]
            local same = was and was.name == name and was.rank == rank and was.rankIndex == rankIndex
                and was.level == level and was.class == class and was.classToken == token
                and was.note == note
            if same and was.online == on and was.offline == off and was.zone == zone then
                out[#out + 1] = was
            else
                local r = { name = name, guid = guid, rank = rank, rankIndex = rankIndex, level = level,
                            class = class, classToken = token, zone = zone, note = note,
                            online = on, offline = off }
                out[#out + 1] = r
                if same then
                    kind = kind or "presence"
                    moved = moved or {}
                    moved[#moved + 1] = r
                else
                    kind = "rows"
                end
            end
        else
            reason = "rows"
        end
    end
    if due then
        -- Unreadable in combat in an instance (#46): the last read's professions,
        -- so the icons don't vanish for the fight, and a read again once it lifts.
        local read, readRaces, members, hidden = API.ClubProfessions()
        profsDeferred = read == nil or hidden
        profs = read or profs or {}
        races = readRaces or races or {}             -- the same rule for the races (#73)
        clubAt, covered = GetTime(), members or {}
    end
    for i, r in ipairs(out) do
        local was, pr, race = byGuid[r.guid], profs[r.guid], API.RaceName(races[r.guid])
        if was and was.race == race and sameProfs(was.profs, pr) then
            r.profs, r.race = was.profs, race
        else
            if r == was then
                r = {}
                for k, v in pairs(was) do r[k] = v end
                out[i] = r
            end
            r.profs, r.race, kind = pr, race, "rows"
        end
    end
    -- Distinct GUIDs, each one the newest read's: the same members if as many.
    if #out ~= #rows then kind = "rows" end
    if reason and offlineHidden() then reason = "offline" end
    return out, reason, kind, moved
end

-- True only in the guild the addon is for (Directory.GUILD_NAME). Anywhere
-- else, and before the client knows the guild, the directory, its tab and
-- its messages stay off.
function Roster.Home()
    return guild ~= nil and guild == PP.Directory.GUILD_NAME
end

-- Reads the roster now. Called (coalesced) on every roster event.
function Roster.Update()
    local g = API.GuildKey()
    if g ~= guild then
        guild, complete, lastRequest = g, nil, nil   -- a new guild's roster isn't held back by the gap
        applied, relinkDeferred = nil, nil
        profs, races = nil, nil                       -- nor its professions and races the old guild's
        covered, profsDeferred = {}, nil
        notify("guild")
        if Roster.Home() then Roster.Request() end
    end
    if not Roster.Home() then
        -- Nothing of another guild is read or kept.
        local r = g and "notours" or "noguild"
        if why == r and #rows == 0 then
            notify("same")
            return
        end
        rows, byKey, byGuid, why = {}, {}, {}, r
        notify("rows")
        return
    end
    local read, reason, kind, moved = Roster.ReadClient()
    -- Another reason, or a complete read and none held (a new guild): a change.
    if reason ~= why or (not reason and not complete) then kind = "rows" end
    if not kind then
        -- Nothing changed (#89): the rows, the lookups and the model stand.
        -- A complete read is still the newest complete one (the footer's age).
        if not reason then complete.at = time() end
        notify("same")
        return
    end
    local Key = PP.Directory.Key
    rows, byKey, byGuid, why = read, {}, {}, reason
    for _, r in ipairs(read) do
        local k = Key(r.name)
        if byKey[k] == nil then byKey[k] = r else byKey[k] = false end   -- false: two of them
        byGuid[r.guid] = r
    end
    if not reason then
        -- Only presence moved since the last complete read (the newest, as
        -- the reason is the same): its model is patched, not rebuilt (#89).
        if kind == "presence" and (not complete.model or PP.Directory.Patch(complete.model, moved)) then
            complete.rows, complete.at = read, time()
        else
            complete = { rows = read, at = time() }
        end
    end
    notify("rows")
end

-- The newest read's rows when it is complete, in Parse Partout; nil otherwise
-- (no read yet, an incomplete read, another guild). Levels.lua compares them.
function Roster.CompleteRows()
    if why or not complete then return nil end
    return complete.rows
end

-- A roster event: one read a second at most.
function Roster.Changed()
    if pending then return end
    pending = true
    C_Timer.After(Roster.COALESCE, function()
        pending = false
        Roster.Update()
    end)
end

-- Whether a roster event's read is queued (Changed): the newest read may be
-- out of date until it lands and notifies. CoreLeadGate waits for it (#107).
function Roster.Pending() return pending == true end

-- Asks the server for a fresh roster, at most every REQUEST_GAP seconds in one
-- guild, and only in the guild the addon is for.
function Roster.Request()
    if not Roster.Home() then return false end
    local now = GetTime()
    if lastRequest and now - lastRequest < Roster.REQUEST_GAP then return false end
    lastRequest = now
    API.RequestRoster()
    return true
end

-- The directory's model from the last complete read, built once per read:
-- model (or nil: no complete read yet), why the newest read isn't complete
-- (nil: the model is current), and when the model's read was taken.
-- The model merges the addon's households (#5, AltsLive.Links); `sig` is
-- what it was built with.
local function links()
    local live = rawget(PP, "AltsLive")
    if type(live) == "table" and type(live.Links) == "function" then return live.Links() end
    return nil
end
function Roster.Model()
    if complete and not complete.model then
        local l = links()
        -- A roster change in combat rebuilds with the households already
        -- shown: new ones still wait for the end of combat (F12).
        if applied ~= nil and API.InCombat() and (l and l.sig or "") ~= (applied and applied.sig or "") then
            l, relinkDeferred = applied or nil, true
        end
        applied = l or false
        complete.model = PP.Directory.Build(complete.rows, l)
        complete.sig = l and l.sig or ""
    end
    return complete and complete.model, why, complete and complete.at
end

-- The households changed (AltsLive.OnChange, coalesced): the model is built
-- again from the held rows, and the listeners hear "rows" once, only when
-- the households or the exclusions really changed (F12), never in combat
-- (then once it ends).
function Roster.Relink()
    if not complete or not complete.model then return end   -- built with them on its first use
    local l = links()
    if (l and l.sig or "") == complete.sig then return end
    if API.InCombat() then relinkDeferred = true return end
    relinkDeferred = false
    complete.model = nil
    notify("rows")
end

-- The ONE member with that name (any case, spaces collapsed), or nil: none,
-- two (never guessed), or a name that isn't a plain string.
function Roster.Lookup(name)
    name = str(name)
    if not name then return nil end
    return byKey[PP.Directory.Key(name)] or nil
end
function Roster.ByGuid(guid) return byGuid[guid] end
function Roster.Self() return Roster.Lookup(API.PlayerFullName()) end
-- The guild's key, only when it is the guild the addon is for.
function Roster.Guild() return Roster.Home() and guild or nil end

-- Who is online now, and every name, by GUID (the version list).
function Roster.Online()
    local o = {}
    for _, r in ipairs(rows) do if r.online then o[r.guid] = true end end
    return o
end
function Roster.Names()
    local n = {}
    for _, r in ipairs(rows) do n[r.guid] = r.name end
    return n
end

function Roster.IsLeader(row)
    return row ~= nil and PP.Directory.RoleOf(row.rank, row.rankIndex) == "leader"
end

-- After a read that found the guild club secret (#46): the end of combat or
-- any addon restriction lifting reads again. Nothing else would: a roster
-- request may fire no event, and with GuildSpy loaded there is no poll
-- (Levels.lua). Which restriction hides the club isn't measured, so any
-- type's Inactive counts; a read still secret keeps waiting for the next.
local function liftsSecret(event, kind, state)
    if not profsDeferred then return false end
    if event == "PLAYER_REGEN_ENABLED" then return true end
    local S = rawget(_G, "Enum") and Enum.AddOnRestrictionState
    return not API.IsSecret(state) and S ~= nil and state == S.Inactive
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, a1, a2)
    if event == "PLAYER_LOGIN" then
        Roster.Update()        -- asks for a fresh roster once the guild is known to be ours
    elseif event == "PLAYER_REGEN_ENABLED" or event == "ADDON_RESTRICTION_STATE_CHANGED" then
        if liftsSecret(event, a1, a2) then Roster.Changed() end
        if event == "PLAYER_REGEN_ENABLED" and relinkDeferred then Roster.Relink() end
    else
        Roster.Changed()
    end
end)
API.RegisterEvents(frame, { "PLAYER_LOGIN", "GUILD_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE", "GUILD_RANKS_UPDATE",
                            "PLAYER_REGEN_ENABLED", "ADDON_RESTRICTION_STATE_CHANGED" })

Roster._test = {
    reset = function()
        guild, rows, byKey, byGuid, why, complete, lastRequest, pending = nil, {}, {}, {}, "notread", nil, nil, nil
        relinkDeferred, applied = nil, nil
        profs, profsDeferred, races = nil, nil, nil
    end,
}
