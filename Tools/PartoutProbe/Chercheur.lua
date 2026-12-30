-- PartoutProbe, Chercheur.lua: M17, a guildmate in the game's own group
-- finder (#171), before anything is drawn on Blizzard's rows.
--
--   /fp steps partout chercheur   with a guildmate listed in the finder (your
--                                 other account's character will do), first as
--                                 a leader, then as a plain member of a group:
--                                 the owner searches, the probe reads the
--                                 results
--   /fp partout chercheur         reads the results on hand now, and reports
--
-- For each result: whether numGuildMates is filled, and how many of the names
-- the client gives (the leader's, each member's) are in Parse Partout's
-- roster. And the other route, the owner's idea (2026-12-30): Retail's Quick
-- Join, C_SocialQueue, whose groups of friends and guildmates need no search.
-- Forever ships it; its tab can be hidden by a game rule (DisableQuickJoin).
-- Is the system on, and does it list a guildmate's group? It reads only: it never searches, applies, asks to join, invites or
-- writes in chat. Never saved or logged: a name, a GUID, a comment or a title.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local function say(msg) Probe:Say("chercheur: " .. msg) end

local MAX_MEMBERS = 40

local function secret(v) return type(issecretvalue) == "function" and issecretvalue(v) or false end

local function db()
    PartoutProbeDB.chercheur = PartoutProbeDB.chercheur or {}
    return PartoutProbeDB.chercheur
end

-- A client read: "raised", "secret", or the value (nil too).
local function ask(name, ...)
    local lfg = rawget(_G, "C_LFGList")
    local fn = type(lfg) == "table" and lfg[name]
    if type(fn) ~= "function" then return nil, "absent" end
    local ok, a, b = Probe:Try("C_LFGList." .. name, fn, ...)
    if not ok then return nil, "raised" end
    if secret(a) or secret(b) then return nil, "secret" end
    return a, nil, b
end

-- Is this name a guildmate's? true, false, or nil when it can't be told (no
-- name, a secret one, no complete roster).
local function inGuild(name)
    local Roster = ParsePartout and ParsePartout.Roster
    if secret(name) or type(name) ~= "string" or name == "" or not Roster then return nil end
    return Roster.Lookup(name) ~= nil
end

-- Reads every result on hand into counts only.
local function read(label)
    local s = { label = label, t = GetTime(), combat = InCombatLockdown() and true or false,
                results = 0, solo = 0, groups = 0, own = 0,
                fieldFilled = 0, fieldZero = 0, fieldSecret = 0, fieldOther = 0,
                leaderNamed = 0, leaderUnnamed = 0, leaderSecret = 0, leaderGuild = 0,
                memberNamed = 0, memberUnnamed = 0, memberSecret = 0, memberGuild = 0,
                agree = 0, fieldLess = 0, fieldMore = 0, blocked = 0 }
    local total, why, list = ask("GetFilteredSearchResults")
    s.total, s.why = type(total) == "number" and total or nil, why
    for _, id in ipairs(type(list) == "table" and list or {}) do
        local info, bad = ask("GetSearchResultInfo", id)
        if type(info) ~= "table" then
            s.blocked = s.blocked + 1
            s.why = s.why or bad
        elseif not secret(info.hasSelf) and info.hasSelf == true then
            s.own = s.own + 1
        else
            s.results = s.results + 1
            local n = info.numMembers
            n = not secret(n) and type(n) == "number" and n or 0
            if n > 1 then s.groups = s.groups + 1 else s.solo = s.solo + 1 end
            local field = info.numGuildMates
            if secret(field) then s.fieldSecret, field = s.fieldSecret + 1, nil
            elseif type(field) ~= "number" then s.fieldOther, field = s.fieldOther + 1, nil
            elseif field > 0 then s.fieldFilled = s.fieldFilled + 1
            else s.fieldZero = s.fieldZero + 1 end
            local leader, leaderWhy = ask("GetSearchResultLeaderInfo", id)
            local lname = type(leader) == "table" and leader.name
            if leaderWhy == "secret" or secret(lname) then s.leaderSecret = s.leaderSecret + 1
            elseif type(lname) == "string" and lname ~= "" then
                s.leaderNamed = s.leaderNamed + 1
                if inGuild(lname) then s.leaderGuild = s.leaderGuild + 1 end
            else s.leaderUnnamed = s.leaderUnnamed + 1 end
            -- The members, the leader among them.
            local mates = 0
            for i = 1, math.min(n, MAX_MEMBERS) do
                local m, mWhy = ask("GetSearchResultPlayerInfo", id, i)
                local name = type(m) == "table" and m.name
                if mWhy == "secret" or secret(name) then s.memberSecret = s.memberSecret + 1
                elseif type(name) == "string" and name ~= "" then
                    s.memberNamed = s.memberNamed + 1
                    if inGuild(name) then mates = mates + 1 end
                else s.memberUnnamed = s.memberUnnamed + 1 end
            end
            s.memberGuild = s.memberGuild + mates
            if field then
                if field == mates then s.agree = s.agree + 1
                elseif field < mates then s.fieldLess = s.fieldLess + 1
                else s.fieldMore = s.fieldMore + 1 end
            end
        end
    end
    local d = db()
    d.reads = d.reads or {}
    d.reads[#d.reads + 1] = s
    while #d.reads > 20 do table.remove(d.reads, 1) end
    return s
end

local function text(s)
    return string.format("%s: %d results (%d solo, %d groups), own %d, unreadable %d%s, combat %s; "
        .. "numGuildMates >0 on %d, 0 on %d, secret %d, other %d; leaders named %d (in the guild %d), unnamed %d, secret %d; "
        .. "members named %d (in the guild %d), unnamed %d, secret %d; the field against the names: same %d, fewer %d, more %d",
        s.label, s.results, s.solo, s.groups, s.own, s.blocked, s.why and (" (" .. s.why .. ")") or "", tostring(s.combat),
        s.fieldFilled, s.fieldZero, s.fieldSecret, s.fieldOther, s.leaderNamed, s.leaderGuild, s.leaderUnnamed,
        s.leaderSecret, s.memberNamed, s.memberGuild, s.memberUnnamed, s.memberSecret, s.agree, s.fieldLess, s.fieldMore)
end

local function reading(label)
    local s = read(label)
    say(text(s))
    return s
end

--------------------------------------------------------------------------------
-- Quick Join's system
--------------------------------------------------------------------------------

local updates = 0
local queueFrame = CreateFrame("Frame")
queueFrame:SetScript("OnEvent", function() updates = updates + 1 end)
Probe:RegisterEvents(queueFrame, { "SOCIAL_QUEUE_UPDATE" })

-- One plain value of a client function: its text, "secret", "raised", "absent".
local function plainRead(ns, name, ...)
    local t = rawget(_G, ns)
    local fn = type(t) == "table" and t[name]
    if type(fn) ~= "function" then return nil, "absent" end
    local r = { Probe:Try(ns .. "." .. name, fn, ...) }
    if not r[1] then return nil, "raised" end
    for i = 2, 9 do if secret(r[i]) then return nil, "secret" end end
    return r[2], nil, unpack(r, 3, 9)
end
local function word(v, why) return why or tostring(v) end

local function rule()
    local e = rawget(_G, "Enum")
    local id = e and e.GameRule and e.GameRule.DisableQuickJoin
    if id == nil then return "no such rule" end
    return word(plainRead("C_GameRules", "IsGameRuleActive", id))
end
-- The guild club's own box, "Quick Join" in its notification settings.
local function clubShares()
    local id, why = plainRead("C_Club", "GetGuildClubId")
    if why or id == nil then return why or "no club" end
    local info, bad = plainRead("C_Club", "GetClubInfo", id)
    if bad or type(info) ~= "table" then return bad or "no info" end
    if secret(info.socialQueueingEnabled) then return "secret" end
    return tostring(info.socialQueueingEnabled)
end

-- Is this guildmate also a friend, Battle.net's or the character's? true,
-- false, or nil when either read can't say. Quick Join lists both, so only a
-- guildmate who is no friend shows that the guild alone is enough.
local function isFriend(guid)
    local account, w1 = plainRead("C_BattleNet", "GetAccountInfoByGUID", guid)
    local friend, w2 = plainRead("C_FriendList", "IsFriend", guid)
    if (not w1 and account ~= nil) or (not w2 and friend == true) then return true end
    if w1 or w2 then return nil end
    return false
end

local function readQueue(label)
    local q = { label = label, t = GetTime(), combat = InCombatLockdown() and true or false, updates = updates,
                supported = word(plainRead("C_SocialQueue", "IsSystemSupported")),
                enabled = word(plainRead("C_SocialQueue", "IsSystemEnabled")),
                rule = rule(), club = clubShares(), groups = 0, joinable = 0, withQueue = 0, members = 0, mates = 0,
                fromClub = 0, mateGroups = 0, secrets = 0, types = {},
                friends = 0, guildOnly = 0, unsure = 0, guildOnlyGroups = 0, info = 0, noInfo = 0, activity = 0 }
    local cfg, cfgWhy = plainRead("C_SocialQueue", "GetConfig")
    q.config = cfgWhy or type(cfg)
    local shown, shownWhy = plainRead("C_SocialQueue", "GetAllGroups")
    q.listed = shownWhy or (type(shown) == "table" and #shown) or type(shown)
    local all, why = plainRead("C_SocialQueue", "GetAllGroups", true, true)
    q.why = why
    local Roster = ParsePartout and ParsePartout.Roster
    for _, g in ipairs(type(all) == "table" and all or {}) do
        q.groups = q.groups + 1
        local canJoin, bad = plainRead("C_SocialQueue", "GetGroupInfo", g)
        if bad == "secret" then q.secrets = q.secrets + 1 elseif canJoin == true then q.joinable = q.joinable + 1 end
        local queues, qBad = plainRead("C_SocialQueue", "GetGroupQueues", g)
        if qBad == "secret" then q.secrets = q.secrets + 1 end
        if type(queues) == "table" and #queues > 0 then
            q.withQueue = q.withQueue + 1
            for _, one in ipairs(queues) do
                local kind = type(one) == "table" and type(one.queueData) == "table" and one.queueData.queueType
                kind = secret(kind) and "secret" or tostring(kind)
                q.types[kind] = (q.types[kind] or 0) + 1
                -- Its listing, readable without a search?
                local id = kind == "lfglist" and one.queueData.lfgListID
                if id and not secret(id) then
                    if plainRead("C_LFGList", "HasSearchResultInfo", id) == true then q.info = q.info + 1
                    else q.noInfo = q.noInfo + 1 end
                end
                local act = kind == "lfglist" and one.queueData.activityID
                if act and not secret(act) then q.activity = q.activity + 1 end
            end
        end
        local members, mBad = plainRead("C_SocialQueue", "GetGroupMembers", g)
        if mBad == "secret" then q.secrets = q.secrets + 1 end
        local any, alone = false, false
        for _, m in ipairs(type(members) == "table" and members or {}) do
            q.members = q.members + 1
            if secret(m.guid) or secret(m.clubId) then q.secrets = q.secrets + 1
            else
                if m.clubId ~= nil then q.fromClub = q.fromClub + 1 end
                if Roster and type(m.guid) == "string" and Roster.ByGuid(m.guid) then
                    q.mates = q.mates + 1
                    any = true
                    local f = isFriend(m.guid)
                    if f == nil then q.unsure = q.unsure + 1
                    elseif f then q.friends = q.friends + 1
                    else q.guildOnly, alone = q.guildOnly + 1, true end
                end
            end
        end
        if any then q.mateGroups = q.mateGroups + 1 end
        if alone then q.guildOnlyGroups = q.guildOnlyGroups + 1 end
    end
    local d = db()
    d.queues = d.queues or {}
    d.queues[#d.queues + 1] = q
    while #d.queues > 20 do table.remove(d.queues, 1) end
    return q
end

local function queueText(q)
    local kinds = {}
    for k, n in pairs(q.types) do kinds[#kinds + 1] = k .. " " .. n end
    table.sort(kinds)
    return string.format("quick join, %s: supported %s, enabled %s, DisableQuickJoin %s, the guild's box %s, config %s, "
        .. "updates %d; groups listed %s, all %d%s (joinable %d, with a queue %d: %s); members %d (in the guild %d, "
        .. "from a club %d), groups with a guildmate %d, secrets %d, combat %s; guildmates who are friends %d, not friends %d "
        .. "(in %d groups), unsure %d; listings readable %d, not %d, with an activity %d",
        q.label, q.supported, q.enabled, q.rule, q.club, q.config, q.updates, tostring(q.listed), q.groups,
        q.why and (" (" .. q.why .. ")") or "", q.joinable, q.withQueue, #kinds > 0 and table.concat(kinds, ", ") or "none",
        q.members, q.mates, q.fromClub, q.mateGroups, q.secrets, tostring(q.combat),
        q.friends, q.guildOnly, q.guildOnlyGroups, q.unsure, q.info, q.noInfo, q.activity)
end
local function queueReading(label)
    local q = readQueue(label)
    say(queueText(q))
    return q
end

-- A step's check: a guildmate found by either route.
local function found(label, field)
    return function()
        local s = reading(label)
        return s.results > 0 and (s.fieldFilled > 0 or s[field] > 0), text(s)
    end
end

Probe:Steps("chercheur", {
    title = "A guildmate in the group finder (#171)",
    rev = 1,
    { text = "Reading Parse Partout's roster.", auto = true,
      run = function() return ParsePartout and ParsePartout.Roster and ParsePartout.Roster.Model() ~= nil end,
      check = function()
          local R = ParsePartout and ParsePartout.Roster
          local model, reason = nil, "Parse Partout isn't loaded"
          if R then model, reason = R.Model() end
          return model ~= nil and reason == nil, model and "the roster is read" or tostring(reason)
      end },
    { text = "Quick Join's system, before any search.", auto = true,
      run = function() return queueReading("before").enabled end,
      check = function()
          local q = db().queues[#db().queues]
          return q.supported == "true" and q.enabled == "true", queueText(q)
      end },
    { text = "On your other account, with a character of the guild and alone: open the group finder and list yourself for any dungeon. (A guildmate already listed there will do.)\nThen press Next here." },
    { text = "Don't search yet. Quick Join should list that character by itself: waiting up to a minute.",
      wait = function()
          local q = readQueue("listed, no search")
          return q.mateGroups > 0, "no group with a guildmate yet"
      end, timeout = 60,
      check = function()
          local q = queueReading("listed, no search")
          return q.mateGroups > 0, queueText(q)
      end },
    { text = "Here: open the group finder's Browse page, pick that dungeon and search, until you SEE that character in the list. Then press Next.",
      check = found("guildmate alone", "leaderGuild") },
    { text = "Now a guildmate who is NOT the leader: a listed group led by someone outside the guild, with a guildmate in it. If you can't get one, press Skip.\nSearch again until you see that group, then press Next.",
      check = found("guildmate as a member", "memberGuild") },
    { text = "Clear the filter or pick a busy category, search again with a long list, then press Next. It shows how the reads go for groups without guildmates.",
      check = function()
          local s = reading("a long list")
          return s.results > 0, text(s)
      end },
    { text = "Optional: get in combat with a mob, the finder open with results in it, and press Next during the fight. Else press Skip.",
      check = function()
          local s, q = reading("in combat"), queueReading("in combat")
          return s.combat and s.results > 0, text(s) .. " | " .. queueText(q)
      end },
    { text = "Done. /reload to save.", reload = true },
})

Probe:Command("chercheur", function()
    reading("now")
    queueReading("now")
    say(#db().reads .. " reads saved")
end, "a guildmate in the group finder's results and in Quick Join (#171): reads them, counts only")

NS._test = NS._test or {}
NS._test.chercheur = { read = read, text = text, db = db, readQueue = readQueue, queueText = queueText }
