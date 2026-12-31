-- PartoutProbe's chercheur procedure (Tools/PartoutProbe/Chercheur.lua, #171,
-- M17): the group finder's results and Quick Join's groups read into counts,
-- a guildmate found by name or by GUID, a secret or an absent API counted and
-- never used, no name saved, nothing asked of the server. Runs locally only
-- (ForeverProbe is private; CI skips it). Every name is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local function guidOf(id) return string.format("Player-4395-%08X", id) end
local function member(name, id)
    return { name = name, rank = 4, level = 60, class = "MAGE", className = "Mage", zone = "Orgrimmar", note = "",
             online = true, guid = guidOf(id) }
end
WoW.playerName, WoW.playerSurname = "Élodie", "Marchand"
WoW.guild = { name = "Parse Partout", myRank = 5,
    ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member", "Initiate" },
    members = { member("Élodie Marchand", 910001), member("Fabien Roux", 910002) } }

local forbidden = {}
local function never(name) return function() forbidden[#forbidden + 1] = name end end
local R = {}         -- the results: id -> { info, players }
C_LFGList = {
    GetFilteredSearchResults = function()
        local ids = {}
        for id in pairs(R) do ids[#ids + 1] = id end
        table.sort(ids)
        return #ids, ids
    end,
    GetSearchResultInfo = function(id) return R[id].info end,
    GetSearchResultLeaderInfo = function(id) return R[id].players[1] end,
    GetSearchResultPlayerInfo = function(id, i) return R[id].players[i] end,
    Search = never("Search"), ApplyToGroup = never("ApplyToGroup"),
}
local friends, bnet = {}, {}
C_FriendList = rawget(_G, "C_FriendList") or {}
C_FriendList.IsFriend = function(g) return friends[g] == true end
C_BattleNet = rawget(_G, "C_BattleNet") or {}
C_BattleNet.GetAccountInfoByGUID = function(g) return bnet[g] end
C_LFGList.HasSearchResultInfo = function(id) return R[id] ~= nil end
local G = {}         -- Quick Join's groups: guid -> { canJoin, queues, members }
C_SocialQueue = {
    IsSystemSupported = function() return true end,
    IsSystemEnabled = function() return true end,
    GetConfig = function() return {} end,
    GetAllGroups = function(nonJoinable)
        local out = {}
        for g, v in pairs(G) do if nonJoinable or v.canJoin then out[#out + 1] = g end end
        return out
    end,
    GetGroupInfo = function(g) return G[g].canJoin, #G[g].queues end,
    GetGroupQueues = function(g) return G[g].queues end,
    GetGroupMembers = function(g) return G[g].members end,
    RequestToJoin = never("RequestToJoin"), SignalToastDisplayed = never("SignalToastDisplayed"),
}

loadAddon()
ParsePartout.Roster.Update()
loadForeverProbe()
local C = loadPartoutProbe().chercheur
check(C ~= nil, "Chercheur.lua loads with the probe (its TOC line)")
newChat()

-- The finder's results.
R[1] = { info = { numMembers = 1, numGuildMates = 1 }, players = { { name = "Fabien Roux", isLeader = true } } }
R[2] = { info = { numMembers = 3, numGuildMates = 0 },
         players = { { name = "Inconnu Total", isLeader = true }, { name = "Fabien Roux", isLeader = false }, {} } }
R[3] = { info = { numMembers = 1, numGuildMates = WoW.Secret(4) }, players = { { name = WoW.Secret("Fabien Roux") } } }
R[4] = { info = { numMembers = 1, numGuildMates = 1, hasSelf = true }, players = { { name = "Élodie Marchand" } } }
local s = C.read("t")
eq(s.results .. "/" .. s.solo .. "/" .. s.groups .. "/" .. s.own, "3/2/1/1", "results, solo, groups, our own apart")
eq(s.fieldFilled .. "/" .. s.fieldZero .. "/" .. s.fieldSecret, "1/1/1", "numGuildMates: filled, zero, secret")
eq(s.leaderNamed .. "/" .. s.leaderGuild .. "/" .. s.leaderSecret, "2/1/1", "leaders: named, in the guild, secret")
eq(s.memberNamed .. "/" .. s.memberGuild .. "/" .. s.memberUnnamed .. "/" .. s.memberSecret, "3/2/1/1",
    "members: named, in the guild, unnamed, secret")
eq(s.agree .. "/" .. s.fieldLess .. "/" .. s.fieldMore, "1/1/0", "the field against the names: one agrees, one misses a member")

eq(s.mixed .. "/" .. tostring(s.mixedField[1]), "1/0", "a guildmate in a group led from outside: its own field")
local kept2 = R[2]
R[2] = nil
eq(C.read("solo").mixed, 0, "  a guildmate listed alone isn't one")
R[2] = kept2

-- Quick Join.
G["Party-1"] = { canJoin = true, queues = { { queueData = { queueType = "lfglist", lfgListID = 1, activityID = 9 } } },
                 members = { { guid = guidOf(910002), clubId = 7 } } }
G["Party-2"] = { canJoin = false, queues = {}, members = { { guid = guidOf(5) }, { guid = WoW.Secret(guidOf(910002)) } } }
WoW.fire("SOCIAL_QUEUE_UPDATE", "Party-1", 1)
local q = C.readQueue("t")
eq(q.supported .. "/" .. q.enabled, "true/true", "Quick Join: supported, enabled")
eq(q.listed .. "/" .. q.groups .. "/" .. q.joinable .. "/" .. q.withQueue, "1/2/1/1", "  groups listed, all, joinable, with a queue")
eq(q.types.lfglist, 1, "  the queue's type")
eq(q.members .. "/" .. q.mates .. "/" .. q.fromClub .. "/" .. q.mateGroups .. "/" .. q.secrets, "3/1/1/1/1",
    "  members, guildmates by GUID, from a club, groups with one, secrets")
eq(q.updates, 1, "  its event counted")
local function rel() local x = C.readQueue("r"); return x.friends .. "/" .. x.guildOnly .. "/" .. x.guildOnlyGroups .. "/" .. x.unsure end
eq(rel(), "0/1/1/0", "  a guildmate who is no friend")
G["Party-1"].members[2] = { guid = guidOf(6) }
eq(rel(), "0/1/0/0", "  with someone else in the group: not a group of only them")
G["Party-1"].members[2] = nil
friends[guidOf(910002)] = true
eq(rel(), "1/0/0/0", "  a character friend")
friends[guidOf(910002)], bnet[guidOf(910002)] = nil, { accountName = "x" }
eq(rel(), "1/0/0/0", "  a Battle.net friend")
bnet[guidOf(910002)] = WoW.Secret({})
eq(rel(), "0/0/0/1", "  a secret answer: unsure, not a non-friend")
bnet[guidOf(910002)] = nil
eq(q.info .. "/" .. q.noInfo .. "/" .. q.activity, "1/0/1", "  its listing readable, with an activity")

-- Nothing that names anyone is saved or said.
local function holds(v, what)
    if type(v) == "table" then
        for k, x in pairs(v) do if holds(k, what) or holds(x, what) then return true end end
        return false
    end
    return type(v) == "string" and v:find(what, 1, true) ~= nil
end
SlashCmdList.FOREVERPROBE("partout chercheur")
for _, what in ipairs({ "Fabien", "Inconnu", "Player-", "Party-" }) do
    check(not holds(PartoutProbeDB, what), "saved nowhere: " .. what)
end
eq(#WoW.chat, 0, "nothing in chat")

-- The system absent or raising: said, no error.
local real = C_SocialQueue
C_SocialQueue = nil
eq(C.readQueue("absent").enabled, "absent", "no C_SocialQueue: absent")
C_SocialQueue = setmetatable({ IsSystemEnabled = function() error("blocked") end }, { __index = real })
eq(C.readQueue("raised").enabled, "raised", "a raise: said")
C_SocialQueue = real
local lfg = C_LFGList
C_LFGList = nil
eq(C.read("absent").results, 0, "no C_LFGList: no result")
C_LFGList = lfg

-- The procedure, through the owner's buttons.
local root = os.getenv("FOREVERPROBE") or "../ForeverProbe"
local Driver = dofile(root .. "/testing/StepsDriver.lua")
local d = Driver.new({ advance = WoW.advance })
local P = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local kept = G
G = {}
d:Start(P, "chercheur")
eq(d:Result(1).check, "PASS", "the roster is read")
eq(d:Result(2).check, "PASS", "Quick Join's system is on")
d:Press("Next")
d:Advance(3)
eq(d:At(), 4, "waiting: no group with a guildmate yet")
G = kept
d:Advance(2)
eq(d:Result(4).check, "PASS", "  one appears without a search: PASS")
d:Press("Next")
eq(d:Result(5).check, "PASS", "a guildmate alone in the results")
d:Press("Next")
eq(d:Result(6).check, "PASS", "  and as a member")
d:Press("Next")
d:Press("Skip")
eq(d:At(), 9, "the combat step skipped: the reload")
eq(#forbidden, 0, "never a search, an application, a request to join")

-- rejoindre: a request only ever to the player's own other character.
d:Press("Skip")
local sent, mine, inGroup = {}, {}, false
ParsePartout.CraftersLive.Own = function(g) return mine[g] == true end
IsInGroup = function() return inGroup end
C_SocialQueue.GetGroupInfo = function(g) return G[g].canJoin, #G[g].queues, false, false, true, true, false, G[g].leader end
C_SocialQueue.RequestToJoin = function(g) sent[#sent + 1] = "join " .. g; return true end
C_PartyInfo = rawget(_G, "C_PartyInfo") or {}
C_PartyInfo.RequestInviteFromUnit = function(name) sent[#sent + 1] = "invite " .. name end
C_LFGList.GetActivityFullName = function(id) return id == 9 and "Donjon" or nil end
G["Party-1"].leader = guidOf(910002)
G["Party-1"].members = { { guid = guidOf(910002) } }
local join, invite = C.send("RequestToJoin"), C.send("RequestInviteFromUnit")
check(C.ownGroup() == nil, "a guildmate's group isn't ours")
join(); invite()
eq(#sent, 0, "  nothing is sent to a guildmate")
-- A guild note's link isn't proof, though the addon groups the two for display.
ParsePartout.CraftersLive.MineChar = function() return true end
join(); invite()
eq(#sent, 0, "  nor to one only linked by a guild note")
local A = ParsePartout.AltsLive.Mine()
local g2 = guidOf(910002)
A.chars[g2] = { src = "via", from = guidOf(910001) }
check(C.ownGroup() == nil, "  nor by another character's claim")
A.chars[g2] = { src = "bnet" }
check(C.ownGroup() ~= nil, "Battle.net's proof: ours")
A.excluded[g2] = 1
mine[g2] = true
check(C.ownGroup() == nil, "  « Pas à moi »: never")
A.excluded[g2], A.chars[g2] = nil, nil
G["Party-1"].members[2] = { guid = guidOf(5) }
join(); invite()
eq(#sent, 0, "  nor to our character's group with someone else in it")
G["Party-1"].members[2] = { guid = WoW.Secret(guidOf(910002)) }
join(); invite()
eq(#sent, 0, "  nor with a member the client hides")
G["Party-1"].members[2] = nil
G["Party-1"].leader = guidOf(5)
join(); invite()
eq(#sent, 0, "  nor led by someone else")
G["Party-1"].leader = guidOf(910002)
inGroup = true
join(); invite()
eq(#sent, 0, "  nor while grouped")
inGroup = false
R[1].info.activityIDs = { 9 }
d:Start(P, "rejoindre")
d:Press("Next")
d:Advance(2)
eq(d:Result(3).check, "PASS", "its dungeon's name read without a search")
eq(#sent, 0, "  nothing sent before the click")
d:Press("Request 1")
eq(table.concat(sent, "|"), "join Party-1", "the first way, one request a click")
d:Press("Yes"); d:Press("Next")
d:Press("Request 2")
eq(table.concat(sent, "|"), "join Party-1|invite Fabien Roux", "  the second")
for _, what in ipairs({ "Fabien", "Donjon", "Player-", "Party-" }) do
    check(not holds(PartoutProbeDB, what) and not holds(ForeverProbeDB, what), "  saved nowhere: " .. what)
end

done("test_probe_chercheur")
