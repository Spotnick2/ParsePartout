-- PartoutProbe, Comptes.lua: what #5's alt detection (docs/ALTS.md) needs to
-- know about the client before anything depends on it. The owner's
-- characters only, on two clients (two WoW accounts of one Battle.net
-- account). Nothing is sent anywhere: no chat, no addon message, no whisper.
--
--   /fp partout moi <Name>, <Name>   the owner's characters on his OTHER
--                                     account(s), saved (his own names only)
--   /fp partout comptes              one scan now (a label may follow)
--   /fp steps partout comptes        the procedure:
--     both clients online, the other client logged out, switched to another
--     character; then this client after a /reload, after a character switch
--     and after a cold start, each sampled right away and once the roster is
--     complete; then what a scan costs.
--
-- Each scan measures, over the guild roster:
--   - C_AccountInfo.IsGUIDRelatedToLocalAccount: per owner character (this
--     account's and the declared ones), online or not; for everyone else a
--     COUNT of trues (the owner's OK, 2026-12-16), never a name or a GUID;
--   - the guild club's isSelf and bnetAccountId: per owner character, the
--     shape and whether it equals the logged-in character's; a count for
--     everyone else;
--   - Battle.net: BNGetInfo's BattleTag readable (its shape only), and
--     C_BattleNet.GetAccountInfoByGUID per owner character, online or not:
--     an answer, the BattleTag EQUAL to ours, the account id equal,
--     gameAccountInfo's playerGuid (absent, secret, the GUID asked or
--     another); a count of equal BattleTags among everyone else online
--     (should be 0);
--   - the time and memory each predicate costs per call, for the whole roster.
-- Never saved or logged: a BattleTag, an account id, another player's name or
-- GUID. The owner's own characters are saved by name and GUID.
--
-- The owner characters come from the roster and from what earlier reads
-- found (this account's, the declared names' GUIDs), so the early scans, made
-- before the roster arrives, still ask about them.
--
-- Also counted from load: the Battle.net and club presence events (counts
-- only, never their arguments: friend ids). And, for mains in chat (#63, step
-- E of #5), listen only: per chat type and context, whether a chat line's
-- sender GUID arrives secret, empty or plain, and what the online / offline
-- system lines carry (/fp partout chat). Counts only.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local show = Probe.Show
local function say(msg) Probe:Say("comptes: " .. msg) end

local EVENTS = { "BN_CONNECTED", "BN_DISCONNECTED", "BN_INFO_CHANGED", "BN_FRIEND_INFO_CHANGED",
    "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_ACCOUNT_OFFLINE", "BN_FRIEND_LIST_SIZE_CHANGED",
    "CLUB_MEMBER_PRESENCE_UPDATED", "CLUB_MEMBER_UPDATED", "GUILD_ROSTER_UPDATE" }
local BATCHES = { 10, 25, 50, 100 }

local M = { events = {}, since = {} }   -- since: the counts at the last report

local function isSecret(v) return issecretvalue ~= nil and issecretvalue(v) == true end
local function db()
    PartoutProbeDB.comptes = PartoutProbeDB.comptes or {}
    local d = PartoutProbeDB.comptes
    d.own = d.own or {}            -- [guid] = name: this account's characters seen by the probe
    d.other = d.other or {}        -- names the owner declared on his other account(s)
    d.otherGuids = d.otherGuids or {}  -- [guid] = name: those names found on a roster, kept for the
                                       -- early scans, whose roster may be empty (Codex on #174)
    d.samples = d.samples or {}    -- [label] = a scan
    return d
end

-- The roster: { guid, name, online } per member, and whether it is complete
-- (every row has a GUID, as many rows as members).
local function roster()
    local rows, total = {}, GetNumGuildMembers()
    if isSecret(total) or type(total) ~= "number" then return rows, false, 0 end
    for i = 1, total do
        local name, _, _, _, _, _, _, _, online, _, _, _, _, _, _, _, guid = GetGuildRosterInfo(i)
        if type(guid) == "string" and not isSecret(guid) and guid:find("^Player%-")
            and type(name) == "string" and not isSecret(name) then
            rows[#rows + 1] = { guid = guid, name = name, online = online == true }
        end
    end
    return rows, total > 0 and #rows == total, total
end

-- The probe's own record of this account's characters: the one logged in,
-- each time the probe loads, and Parse Partout's own list when there.
local function recordSelf()
    local guid = UnitGUID("player")
    if type(guid) ~= "string" or isSecret(guid) then return end
    local name, surname = UnitName("player")
    if type(name) == "string" and not isSecret(name) then
        db().own[guid] = (type(surname) == "string" and not isSecret(surname) and surname ~= "") and (name .. " " .. surname) or name
    end
end

local function lower(s) return (s:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")):lower() end

-- Owner characters on the roster: { [guid] = { name, kind = "self" | "account" | "other" } }.
local function owners(rows)
    local d, out = db(), {}
    local me = UnitGUID("player")
    local wanted = {}
    for _, n in ipairs(d.other) do wanted[lower(n)] = n end
    local ppOwn = type(ParsePartoutDB) == "table" and type(rawget(ParsePartoutDB, "craftersOwn")) == "table"
        and rawget(ParsePartoutDB, "craftersOwn") or {}
    for _, r in ipairs(rows) do
        if r.guid == me then
            out[r.guid] = { name = r.name, kind = "self" }
        elseif d.own[r.guid] or ppOwn[r.guid] then
            out[r.guid] = { name = r.name, kind = "account" }
        elseif wanted[lower(r.name)] then
            out[r.guid] = { name = r.name, kind = "other" }
            d.otherGuids[r.guid] = r.name
        end
    end
    return out
end

-- Every owner character the probe knows, on this roster or not: the roster's
-- (owners) plus the GUIDs carried from earlier reads (this account's, Parse
-- Partout's craftersOwn, the declared names found before), so a scan made
-- before the roster arrives still asks about them. { guid, name, kind, row }:
-- row is the roster row, nil when not on this roster.
local function ownerList(rows)
    local d, me = db(), UnitGUID("player")
    local byGuid = {}
    for _, r in ipairs(rows) do byGuid[r.guid] = r end
    local list, seen = {}, {}
    local function add(guid, name, kind)
        if seen[guid] or type(guid) ~= "string" or isSecret(guid) then return end
        seen[guid] = true
        if guid == me then kind = "self" end
        list[#list + 1] = { guid = guid, name = name, kind = kind, row = byGuid[guid] }
    end
    for guid, o in pairs(owners(rows)) do add(guid, o.name, o.kind) end
    if type(me) == "string" then add(me, d.own[me] or "(self)", "self") end
    for guid, name in pairs(d.own) do add(guid, name, "account") end
    local ppOwn = type(ParsePartoutDB) == "table" and rawget(ParsePartoutDB, "craftersOwn")
    if type(ppOwn) == "table" then
        for guid in pairs(ppOwn) do add(guid, "(this account)", "account") end
    end
    for guid, name in pairs(d.otherGuids) do add(guid, name, "other") end
    return list
end

-- The guild club's members by GUID: { isSelf, bnet = bnetAccountId } (raw: compared, never saved).
local function clubByGuid()
    local out = {}
    local clubId = C_Club and C_Club.GetGuildClubId and C_Club.GetGuildClubId()
    if not clubId or isSecret(clubId) then return out, "no club" end
    local ok, ids = pcall(C_Club.GetClubMembers, clubId)
    if not ok or type(ids) ~= "table" or isSecret(ids) then return out, "members unreadable" end
    for _, id in ipairs(ids) do
        local okI, info = pcall(C_Club.GetMemberInfo, clubId, id)
        if okI and type(info) == "table" and not isSecret(info) and type(info.guid) == "string" and not isSecret(info.guid) then
            out[info.guid] = { isSelf = info.isSelf, bnet = info.bnetAccountId }
        end
    end
    return out
end

local function shape(v) return Probe.Shape(v) end

-- One predicate over a list of GUIDs: results by GUID, and its cost.
local function timed(fn, guids)
    local out, worst, sum = {}, 0, 0
    local kb0 = collectgarbage("count")
    for _, g in ipairs(guids) do
        local t = debugprofilestop()
        local ok, v = pcall(fn, g)
        local ms = debugprofilestop() - t
        sum, worst = sum + ms, math.max(worst, ms)
        out[g] = ok and { v = v } or { err = true }
    end
    local kb = collectgarbage("count") - kb0
    return out, { n = #guids, ms = sum, worst = worst, kb = math.max(0, kb) }
end

-- Read with rawget: a client (or a test) without them says "absent".
local function api(name) return rawget(_G, name) end
local function relatedFn()
    local t = api("C_AccountInfo")
    return type(t) == "table" and type(t.IsGUIDRelatedToLocalAccount) == "function" and t.IsGUIDRelatedToLocalAccount or nil
end
local function bnetFn()
    local t = api("C_BattleNet")
    return type(t) == "table" and type(t.GetAccountInfoByGUID) == "function" and t.GetAccountInfoByGUID or nil
end
local function related(g) return relatedFn()(g) end
local function bnetOf(g) return bnetFn()(g) end

-- One scan, saved under its label. Returns the sample and a summary line.
local function scan(label)
    if InCombatLockdown() then return nil, "in combat: not scanned (the club is secret there)" end
    recordSelf()
    local rows, complete, total = roster()
    local ownList = ownerList(rows)
    local own = {}
    for _, o in ipairs(ownList) do own[o.guid] = o end
    local s = { label = label, at = time(), uptime = GetTime(), complete = complete, rows = #rows, total = total,
                chars = {}, others = { n = 0, online = 0, related = { t = 0, f = 0, other = 0 },
                                       bnetInfo = 0, tagEqual = 0, clubBnet = 0 } }

    -- 1. The account predicate.
    local all = {}
    for _, r in ipairs(rows) do all[#all + 1] = r.guid end
    local rel, relCost = {}, nil
    if relatedFn() then
        rel, relCost = timed(related, all)
    end
    s.relatedCost = relCost or "absent"

    -- 2. The club.
    local club, clubWhy = clubByGuid()
    s.club = clubWhy or "read"
    local me = UnitGUID("player")
    local myClub = club[me]

    -- 3. Battle.net.
    local myTag, tagShape = nil, "absent"
    local bnGetInfo = api("BNGetInfo")
    if type(bnGetInfo) == "function" then
        local ok, _, tag = pcall(bnGetInfo)
        tagShape = ok and shape(tag) or "error"
        if ok and type(tag) == "string" and not isSecret(tag) and tag ~= "" then myTag = tag end
    end
    s.myTag = tagShape
    local myInfo, myId = nil, nil
    local hasBnet = bnetFn() ~= nil
    if hasBnet then
        local ok, info = pcall(bnetOf, me)
        myInfo = ok and type(info) == "table" and not isSecret(info) and info or nil
        myId = myInfo and not isSecret(myInfo.bnetAccountID) and myInfo.bnetAccountID or nil
        s.myInfo = myInfo and { tagEqualsBNGetInfo = myTag ~= nil and myInfo.battleTag == myTag, id = shape(myInfo.bnetAccountID) }
            or "none"
    end
    -- The cost is timed over the online roster (what the addon would ask);
    -- every owner character is asked too, online, offline or not on this
    -- roster, so A2 sees what Battle.net says of a character that just logged
    -- out or was switched away from (Codex on #174).
    local online = {}
    for _, r in ipairs(rows) do if r.online then online[#online + 1] = r.guid end end
    local bn, bnCost = {}, nil
    if hasBnet then
        bn, bnCost = timed(bnetOf, online)
        for _, o in ipairs(ownList) do
            if not bn[o.guid] then
                local ok, v = pcall(bnetOf, o.guid)
                bn[o.guid] = ok and { v = v } or { err = true }
            end
        end
    end
    s.bnetCost = bnCost or "absent"
    -- The predicate too, for owner characters the roster doesn't have (yet).
    if relatedFn() then
        for _, o in ipairs(ownList) do
            if not rel[o.guid] then
                local ok, v = pcall(related, o.guid)
                rel[o.guid] = ok and { v = v } or { err = true }
            end
        end
    end

    local function relText(r)
        if not r then return "absent" end
        if r.err then return "error" end
        if isSecret(r.v) then return "<secret>" end
        return tostring(r.v)
    end
    -- gameAccountInfo.playerGuid is optional in 71427's dump: absent, secret,
    -- the GUID asked, or another one, told apart (Codex on #174).
    local function playerGuidOf(info, guid)
        if not info then return "no answer" end
        if isSecret(info.gameAccountInfo) then return "<secret>" end
        local gai = type(info.gameAccountInfo) == "table" and info.gameAccountInfo or nil
        if not gai then return "no game account" end
        local pg = gai.playerGuid
        if isSecret(pg) then return "<secret>" end
        if pg == nil or pg == "" then return "absent" end
        return pg == guid and "match" or "mismatch"
    end
    local function infoOf(b)
        return b and not b.err and type(b.v) == "table" and not isSecret(b.v) and b.v or nil
    end
    for _, o in ipairs(ownList) do
        local b = bn[o.guid]
        local info = infoOf(b)
        local cl = club[o.guid]
        local gai = info and not isSecret(info.gameAccountInfo) and type(info.gameAccountInfo) == "table" and info.gameAccountInfo or nil
        s.chars[#s.chars + 1] = {
            name = o.name, kind = o.kind, guid = o.guid,
            onRoster = o.row ~= nil, online = o.row and (o.row.online == true),
            related = relText(rel[o.guid]),
            clubSelf = cl and show(cl.isSelf) or "no row",
            clubBnet = cl and shape(cl.bnet) or "no row",
            clubBnetSame = cl and myClub and cl.bnet ~= nil and not isSecret(cl.bnet) and cl.bnet == myClub.bnet or false,
            bnet = (b == nil and "absent") or (b.err and "error") or (info == nil and shape(b.v)) or "answer",
            tagEqual = info ~= nil and myTag ~= nil and not isSecret(info.battleTag) and info.battleTag == myTag or false,
            idEqual = info ~= nil and myId ~= nil and not isSecret(info.bnetAccountID) and info.bnetAccountID == myId or false,
            playerGuid = playerGuidOf(info, o.guid),
            gameOnline = gai and show(gai.isOnline) or "none",
        }
    end
    for _, r in ipairs(rows) do
        local rr = rel[r.guid]
        local info = infoOf(bn[r.guid])
        local cl = club[r.guid]
        if not own[r.guid] then
            local x = s.others
            x.n = x.n + 1
            if r.online then x.online = x.online + 1 end
            local t = relText(rr)
            if t == "true" then x.related.t = x.related.t + 1
            elseif t == "false" then x.related.f = x.related.f + 1
            else x.related.other = x.related.other + 1 end
            if info then
                x.bnetInfo = x.bnetInfo + 1
                if myTag and not isSecret(info.battleTag) and info.battleTag == myTag then x.tagEqual = x.tagEqual + 1 end
            end
            if cl and cl.bnet ~= nil then x.clubBnet = x.clubBnet + 1 end
        end
    end
    table.sort(s.chars, function(a, b)
        if a.kind ~= b.kind then return a.kind > b.kind end
        return a.name < b.name
    end)
    db().samples[label] = s

    -- The summary line.
    local parts = {}
    for _, c in ipairs(s.chars) do
        parts[#parts + 1] = string.format("%s %s%s rel=%s bnet=%s tag=%s id=%s playerGuid=%s clubSelf=%s",
            c.kind, c.name, not c.onRoster and "(not on roster)" or (c.online and "(on)" or "(off)"), c.related, c.bnet,
            tostring(c.tagEqual), tostring(c.idEqual), c.playerGuid, c.clubSelf)
    end
    local cost = type(s.relatedCost) == "table"
        and string.format("%.3f ms/call worst %.3f, %d KB", s.relatedCost.ms / math.max(1, s.relatedCost.n), s.relatedCost.worst, s.relatedCost.kb)
        or tostring(s.relatedCost)
    local line = string.format("%s: roster %d/%d%s; BNGetInfo tag %s; others: related true %d false %d other %d, bnet answers %d, tag equal %d, club bnet %d; related cost %s | %s",
        label, s.rows, s.total, complete and "" or " (INCOMPLETE)", s.myTag, s.others.related.t, s.others.related.f,
        s.others.related.other, s.others.bnetInfo, s.others.tagEqual, s.others.clubBnet, cost, table.concat(parts, "; "))
    say(line)
    return s, line
end

-- What a batch of N calls costs at worst, for each predicate (the frame budget).
local function cost()
    if InCombatLockdown() then return nil, "in combat" end
    local rows = roster()
    local all, online = {}, {}
    for _, r in ipairs(rows) do
        all[#all + 1] = r.guid
        if r.online then online[#online + 1] = r.guid end
    end
    local out = {}
    local function batches(label, fn, list)
        if not fn then out[label] = "absent" return end
        local res = {}
        for _, n in ipairs(BATCHES) do
            local worst, i = 0, 1
            while i <= #list do
                local t = debugprofilestop()
                for j = i, math.min(#list, i + n - 1) do pcall(fn, list[j]) end
                worst = math.max(worst, debugprofilestop() - t)
                i = i + n
            end
            res[n] = worst
        end
        out[label] = res
    end
    local hasRel = relatedFn() ~= nil
    local hasBn = bnetFn() ~= nil
    batches("related", hasRel and related, all)
    batches("bnet", hasBn and bnetOf, online)
    db().cost = { at = time(), rows = #all, online = #online, worst = out }
    local parts = {}
    for _, label in ipairs({ "related", "bnet" }) do
        local r = out[label]
        if type(r) == "table" then
            local b = {}
            for _, n in ipairs(BATCHES) do b[#b + 1] = string.format("%d: %.2f ms", n, r[n]) end
            parts[#parts + 1] = label .. " worst batch " .. table.concat(b, ", ")
        else
            parts[#parts + 1] = label .. " " .. tostring(r)
        end
    end
    local line = string.format("cost over %d members (%d online): %s", #all, #online, table.concat(parts, "; "))
    say(line)
    return out, line
end

-- The events seen since the last report: "BN_FRIEND_INFO_CHANGED 3, ...".
local function eventsSince()
    local parts = {}
    for _, e in ipairs(EVENTS) do
        local n = (M.events[e] or 0) - (M.since[e] or 0)
        if n > 0 then parts[#parts + 1] = e .. " " .. n end
        M.since[e] = M.events[e] or 0
    end
    local line = #parts > 0 and table.concat(parts, ", ") or "no event"
    say("events since the last step: " .. line)
    return line
end

local frame = CreateFrame("Frame")
Probe:RegisterEvents(frame, EVENTS)
frame:SetScript("OnEvent", function(_, event) M.events[event] = (M.events[event] or 0) + 1 end)

-- Mains in chat (#63, step E of #5; its hand-off on #5, 2026-12-16), listen
-- only, from load, whatever the procedure: per chat type and context (in
-- combat or not, outside / in a dungeon / in a raid), whether the sender's GUID
-- (arg 12) arrives secret, empty or plain, and whether a plain one is on the
-- roster. And whether the "has come online" / "has gone offline" system lines
-- carry a GUID (arg 12) or a player link, and whether the name they give is one
-- roster member. Counts only: no name, no GUID, no text is saved.
local CHAT = { "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID",
               "CHAT_MSG_RAID_LEADER", "CHAT_MSG_WHISPER", "CHAT_MSG_SAY" }
-- The roster for the chat verdicts: nil while it isn't complete (at load, or
-- names secret), so a line heard then is counted "roster unknown", never a
-- miss (Codex on #174). A complete read is kept 30 s, or until the next
-- GUILD_ROSTER_UPDATE; an incomplete one 5 s.
local rosterCache = { at = -1000 }
local function rosterIndex()
    if GetTime() - rosterCache.at > (rosterCache.complete and 30 or 5) then
        local rows, complete = roster()
        local byGuid, byName = {}, {}
        for _, r in ipairs(rows) do
            byGuid[r.guid] = true
            local k = r.name:lower()
            byName[k] = (byName[k] or 0) + 1
        end
        rosterCache = { at = GetTime(), complete = complete, byGuid = byGuid, byName = byName }
    end
    return rosterCache.complete and rosterCache or nil
end
local function context()
    local where = "outside"
    local ok, inside, kind = pcall(IsInInstance)
    if ok and inside and not isSecret(kind) then where = (kind == "raid" and "raid") or (kind == "party" and "dungeon") or tostring(kind) end
    return (InCombatLockdown() and "combat " or "") .. where
end
local function bump(t, k) t[k] = (t[k] or 0) + 1 end
local function chatCounts(kind, ctx)
    local d = db()
    d.chat = d.chat or {}
    d.chat[kind] = d.chat[kind] or {}
    d.chat[kind][ctx] = d.chat[kind][ctx] or {}
    return d.chat[kind][ctx]
end
-- The client's string as a pattern: %s and %1$s become a capture.
local function patternOf(fmt)
    if type(fmt) ~= "string" or isSecret(fmt) then return nil end
    local p = fmt:gsub("%%%d%$s", "%%s")                       -- %1$s -> %s
    p = p:gsub("%%s", "\0")                                    -- each %s held aside
    p = p:gsub("([%%%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")          -- every magic character escaped
    p = p:gsub("%z", "(.-)")                                    -- each %s a capture
    return "^" .. p .. "$"
end
local function onChat(event, text, _, _, _, _, _, _, _, _, _, _, guid)
    if not PartoutProbeDB then return end
    if event == "CHAT_MSG_SYSTEM" then
        if isSecret(text) or type(text) ~= "string" then return end
        local which, name
        for _, g in ipairs({ "ERR_FRIEND_ONLINE_SS", "ERR_FRIEND_OFFLINE_S" }) do
            local p = patternOf(rawget(_G, g))
            if p then
                local a, b = text:match(p)
                if a then which, name = g, b or a break end
            end
        end
        if not which then return end
        local c = chatCounts(which, context())
        bump(c, "n")
        bump(c, isSecret(guid) and "guidSecret" or (type(guid) == "string" and guid ~= "" and "guidPlain") or "guidNone")
        if text:find("|Hplayer:", 1, true) then bump(c, "playerLink") end
        if name then
            name = Probe.Plain(name):gsub("^%[", ""):gsub("%]$", "")
            local idx = rosterIndex()
            local n = idx and (idx.byName[name:lower()] or 0)
            bump(c, not idx and "nameRosterUnknown" or (n == 1 and "nameOneMember") or (n == 0 and "nameNoMember") or "nameSeveral")
        end
        return
    end
    local c = chatCounts(event, context())
    bump(c, "n")
    if isSecret(guid) then bump(c, "guidSecret")
    elseif type(guid) ~= "string" or guid == "" then bump(c, "guidNone")
    else
        bump(c, "guidPlain")
        local idx = rosterIndex()
        bump(c, not idx and "guidRosterUnknown" or (idx.byGuid[guid] and "guidOnRoster") or "guidOffRoster")
    end
end
local chatFrame = CreateFrame("Frame")
local chatEvents = { "CHAT_MSG_SYSTEM", "GUILD_ROSTER_UPDATE" }
for _, e in ipairs(CHAT) do chatEvents[#chatEvents + 1] = e end
Probe:RegisterEvents(chatFrame, chatEvents)
chatFrame:SetScript("OnEvent", function(_, event, ...)
    -- A roster update: the next line is judged on a fresh read, so a member
    -- who just joined isn't counted off the roster (Codex on #174).
    if event == "GUILD_ROSTER_UPDATE" then rosterCache.at = -1000 return end
    local ok, err = pcall(onChat, event, ...)
    if not ok then say("chat listener error: " .. show(err)) end
end)

local function chatReport()
    local d = db().chat
    if not d then say("chat (#63): nothing heard yet") return "nothing heard yet" end
    local lines = {}
    for kind, ctxs in pairs(d) do
        for ctx, c in pairs(ctxs) do
            local parts = {}
            for k, v in pairs(c) do parts[#parts + 1] = k .. " " .. v end
            table.sort(parts)
            lines[#lines + 1] = string.format("%s [%s]: %s", kind, ctx, table.concat(parts, ", "))
        end
    end
    table.sort(lines)
    for _, l in ipairs(lines) do say("chat (#63): " .. l) end
    return table.concat(lines, " | ")
end
Probe:Command("chat", function() chatReport() end, "#63: what chat lines carried (GUID secret / plain, online lines), counts only")

local loader = CreateFrame("Frame")
Probe:RegisterEvents(loader, { "PLAYER_LOGIN" })
loader:SetScript("OnEvent", function() if PartoutProbeDB then recordSelf() end end)

-- The first step: a complete roster, and EVERY declared name exactly one
-- roster row, else the names to fix are said (the owner's own names), so a
-- typo can't silently drop a character from A1 and A2 (Codex on #174).
local function setupCheck()
    recordSelf()
    local rows, complete = roster()
    if not complete then
        if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end
        return false, "the guild roster isn't complete yet"
    end
    local d = db()
    if #d.other == 0 then return false, "no character declared: /fp partout moi <Name>, <Name>" end
    local count = {}
    for _, r in ipairs(rows) do local k = lower(r.name); count[k] = (count[k] or 0) + 1 end
    local bad = {}
    for _, n in ipairs(d.other) do
        local c = count[lower(n)] or 0
        if c ~= 1 then bad[#bad + 1] = n .. (c == 0 and " (not on the roster)" or " (several rows)") end
    end
    if #bad > 0 then return false, "fix with /fp partout moi: " .. table.concat(bad, ", ") end
    local mine, other = 0, 0
    for _, o in pairs(owners(rows)) do if o.kind == "other" then other = other + 1 else mine = mine + 1 end end
    return true, string.format("%d character(s) of this account and all %d declared on the other one(s) found on the roster", mine, other)
end

-- The procedure's gate: setupOk is set only while step 1's check holds, and
-- cleared as step 1 is entered and by /fp partout moi. A scan step without it
-- saves nothing (Codex on #174: Done or Skip on a failed setup must not
-- write a baseline).
local function setupReady()
    local ok, why = setupCheck()
    db().setupOk = ok and true or nil
    return ok, why
end

local function rosterComplete()
    local _, complete, total = roster()
    if complete then return true end
    return false, string.format("roster %s", total > 0 and "incomplete" or "not read yet")
end
local function askRoster()
    if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end
    return true
end
local NOT_SET_UP = "not scanned: step 1 (your characters) didn't pass. Stop (/fp steps stop), fix the names with /fp partout moi, and start again (/fp steps partout comptes)"
local function scanStep(label)
    return function()
        if not db().setupOk then return false, NOT_SET_UP end
        local s, line = scan(label)
        return s ~= nil, line
    end
end
local function scanWithEvents(label)
    return function()
        if not db().setupOk then return false, NOT_SET_UP end
        local ev = eventsSince()
        local s, line = scan(label)
        return s ~= nil, (line or "") .. " | events: " .. ev
    end
end

Probe:Command("moi", function(args)
    local d = db()
    if args and args:find("%S") then
        d.other, d.otherGuids, d.setupOk = {}, {}, nil
        for n in args:gmatch("[^,]+") do
            n = n:gsub("^%s+", ""):gsub("%s+$", "")
            if n ~= "" then d.other[#d.other + 1] = n end
        end
    end
    say("your characters on your other account(s): " .. (#d.other > 0 and table.concat(d.other, ", ") or "none declared"))
end, "<Name>, <Name>: your characters on your OTHER account(s)")

Probe:Command("comptes", function(args)
    scan(args and args:find("%S") and args or "by hand")
end, "one scan now: the account predicate, the club and Battle.net over the roster")

Probe:Steps("comptes", {
    title = "Alts (#5): which client APIs know your characters on both accounts",
    rev = 5,
    { text = "Two clients:\n- THIS one on a character of one account, in Parse Partout;\n- your OTHER account's client logged in on a guild character.\n\nOut of combat. Type /fp partout moi <Name>, <Name> with the names of ALL your guild characters on your OTHER account(s). This step goes on by itself once the roster is complete and every name is found; until then it says which names to fix.",
      when = function() db().setupOk = nil; return true end,
      wait = setupReady,
      check = function() return db().setupOk == true, db().setupOk and "every declared character found" or "setup not passed: nothing will be scanned" end },
    { text = "Both clients online: scanning.", auto = true, run = function() eventsSince(); return true end,
      check = scanStep("both online") },
    { text = "On your OTHER client, log out to the character screen and stay there. Wait 30 seconds, then press Next.",
      check = scanWithEvents("other logged out") },
    { text = "On your OTHER client, log in a DIFFERENT guild character of that account. Wait 1 minute, then press Next.",
      check = scanWithEvents("other switched") },
    { text = "Type /reload (or press Reload now).", reload = true },
    { text = "Right after the /reload: scanning.", auto = true, run = function() return true end,
      check = scanStep("reload, early") },
    { text = "Waiting for the guild roster to be complete.", when = askRoster, wait = rosterComplete, timeout = 120,
      check = scanStep("reload, roster complete") },
    { text = "Log out, then log in ANOTHER character of THIS account that is in Parse Partout. (Reload now isn't enough here: switch character.)", reload = true },
    { text = "Right after the character switch: scanning.", auto = true, run = function() return true end,
      check = scanStep("switch, early") },
    { text = "Waiting for the guild roster to be complete.", when = askRoster, wait = rosterComplete, timeout = 120,
      check = scanStep("switch, roster complete") },
    { text = "Exit the game completely on THIS client (the other one stays as it is), relaunch it, and log in any guild character of this account.", reload = "exit" },
    { text = "Right after a cold start: scanning.", auto = true, run = function() return true end,
      check = scanStep("cold start, early") },
    { text = "Waiting for the guild roster to be complete.", when = askRoster, wait = rosterComplete, timeout = 120,
      check = scanWithEvents("cold start, roster complete") },
    { text = "What a scan costs, in batches (out of combat; it may take a second).", auto = true,
      run = function() local out, line = cost(); return out ~= nil, line end },
    { text = "Done here. Now run the same procedure on your OTHER client (/fp steps partout comptes there, with /fp partout moi naming THIS account's characters), then type /reload on both to save.\n\nKeep the probe loaded for a few days of normal play (guild chat, a dungeon, a raid if any): it counts what chat lines carry for #63, listening only.", reload = true },
})

NS._test = NS._test or {}
NS._test.comptes = { scan = scan, cost = cost, roster = roster, owners = owners, ownerList = ownerList, eventsSince = eventsSince,
                     recordSelf = recordSelf, setupCheck = setupCheck, M = M, db = db }
