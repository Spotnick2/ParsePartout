-- Quick Join on the client (QuickJoinLive.lua, QuickJoinPanel.lua, #171,
-- docs/QUICK-JOIN.md): the tab and its count, the rows, the pick and the
-- request, the events only while the Social window shows, the kill switch,
-- Blizzard's own turned on, the demo. Every name is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

RAID_CLASS_COLORS = { WARRIOR = { colorStr = "ffc69b6d" } }
local G = { me = "Player-1-0000A001", bo = "Player-1-0000A002", ana = "Player-1-0000A003", paul = "Player-1-0000A004",
            solo = "Player-1-0000A005", out = "Player-1-0000A006" }
local function member(name, guid) return { name = name, rank = 5, level = 60, class = "WARRIOR", note = "", online = true, guid = guid } end
WoW.guild = { name = "Parse Partout", myRank = 5,
    ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member" },
    members = { member("Aline Dubois", G.me), member("Bo Tilleul", G.bo), member("Ana Vallon", G.ana) } }

-- C_SocialQueue and the finder's reads, as M17 and M18 found them.
local groups, native, reads = {}, false, 0
local SECRET = {}
local realSecret = issecretvalue
function issecretvalue(v) return v == SECRET or (realSecret and realSecret(v)) or false end
local function of(id) for _, g in ipairs(groups) do if g.id == id then return g end end end
local function by(guid) for _, g in ipairs(groups) do if g.guid == guid then return g end end end
C_SocialQueue = {
    IsSystemSupported = function() return native end, IsSystemEnabled = function() return native end,
    GetAllGroups = function()
        reads = reads + 1
        if groups == SECRET then return SECRET end
        local out = {}
        for i, g in ipairs(groups) do out[i] = g.guid end
        return out
    end,
    GetGroupInfo = function(guid)
        local g = by(guid)
        return g.canJoin ~= false, 1, false, false, false, #g.members == 1, false, g.leader or g.members[1]
    end,
    GetGroupMembers = function(guid) local o = {} for i, m in ipairs(by(guid).members) do o[i] = { guid = m } end return o end,
    GetGroupQueues = function(guid) return { { queueData = { queueType = "lfglist", lfgListID = by(guid).id } } } end,
}
C_LFGList.HasSearchResultInfo = function(id) return of(id) ~= nil end
C_LFGList.GetSearchResultInfo = function(id)
    local g = of(id)
    return { activityIDs = g.acts or { 1 }, numMembers = g.size or #g.members, age = g.age or 0, isDelisted = false, hasSelf = false, comment = "Vite" }
end
C_LFGList.GetActivityFullName = function() return "Scholomance" end
C_LFGList.GetSearchResultLeaderInfo = function() return { name = "Bo Tilleul", classFilename = "WARRIOR", level = 60, assignedRole = "TANK" } end
C_LFGList.GetSearchResultPlayerInfo = C_LFGList.GetSearchResultLeaderInfo
C_BattleNet.GetGameAccountInfoByGUID = function(guid)
    if guid == G.paul then return { characterName = "Paul Ombre", playerGuid = guid } end
    if guid == G.solo then return { characterName = "Solène", playerGuid = guid } end
    if guid == G.out then return { characterName = "Autre Perso", playerGuid = "Player-1-0000FFFF" } end
end
local asked = {}
C_PartyInfo = C_PartyInfo or {}
C_PartyInfo.RequestInviteFromUnit = function(...) asked[#asked + 1] = { ... } end
UnitGetAvailableRoles = function() return true, false, true end
local menuItems
MenuUtil = { CreateContextMenu = function(owner, gen)
    menuItems = {}
    gen(owner, { CreateButton = function(_, text, fn) menuItems[#menuItems + 1] = { text = text, fn = fn } end })
end }

local social, sx = newSocialUIFrame()
local PP = loadAddon()
PP.Roster.Update()
local Live, Panel, QJ = PP.QuickJoinLive, PP.QuickJoinPanel, PP.QuickJoin
local T = Panel._test
local function open() ShowUIPanel(social); WoW.advance(0) end
local function row(i) return T.rows[i] end
local function click(w, b) w._scripts.OnClick(w, b or "LeftButton") end
local function foot() return T.page().foot.text:GetText() end
local function has(s, part) return (s or ""):find(part, 1, true) ~= nil end

--------------------------------------------------------------------------------
-- The tab and the events
--------------------------------------------------------------------------------

groups = { { guid = "g1", id = 1, members = { G.bo }, age = 120 }, { guid = "g2", id = 2, members = { G.out, G.paul, G.ana }, age = 5 } }
WoW.fire("SOCIAL_QUEUE_UPDATE", "g1", 1)
WoW.advance(5)
eq(reads, 0, "the Social window shut: nothing read")
open()
local tab = T.entry.tab
check(tab:IsShown(), "the window shown: the tab")
eq(T.entry.count:GetText(), "2", "  the number of groups on it")
check(T.entry.count:IsShown(), "  shown")
tab._scripts.OnEnter(tab)
eq(GameTooltip._lines[1], "Rejoindre (2)", "  and in its tooltip")
local before = reads
WoW.fire("SOCIAL_QUEUE_UPDATE", "g1", 1)
WoW.fire("LFG_LIST_SEARCH_RESULT_UPDATED", 1)
eq(reads, before, "events: no read at once")
WoW.advance(0.6)
eq(reads, before + 1, "  one for both, a moment later")
check(Panel.Open() and Panel.IsShown(), "/pp rejoindre: the page")

--------------------------------------------------------------------------------
-- The rows
--------------------------------------------------------------------------------

check(row(1):IsShown() and row(2):IsShown(), "two rows")
check(has(row(1).names[1]:GetText(), "Ana Vallon") and has(row(1).names[2]:GetText(), "Paul Ombre"), "the newest first: a guildmate and a friend")
eq(row(1).names[3]:GetText(), "", "  not a game account that is on another character")
check(has(row(1).names[2]:GetText(), Panel.FRIEND), "  the friend in the friends' colour")
eq(row(1).activity:GetText(), "Scholomance", "  its activity")
check(has(row(2).sub:GetText(), "1 joueur") and has(row(2).sub:GetText(), "il y a 2 min"), "  its size and age")
row(1)._scripts.OnEnter(row(1))
local tip = table.concat(GameTooltip._lines, "|")
check(has(tip, "Scholomance") and has(tip, "Chef : ") and has(tip, "Vite"), "the tooltip: activity, leader, comment")
row(1)._scripts.OnLeave(row(1))
click(row(1), "RightButton")
eq(#menuItems, 2, "right-click: whisper, one per person known")
menuItems[2].fn()
eq(WoW.tells[#WoW.tells], "Paul Ombre", "  the whisper box on them")

--------------------------------------------------------------------------------
-- The request
--------------------------------------------------------------------------------

local join = T.page().join
check(not join:IsEnabled(), "nothing picked: no request")
row(2)._scripts.OnEnter(row(2))
check(row(2).hover:IsShown(), "the pointer on a row lights its card")
click(row(2))
check(not row(2).hover:IsShown(), "  not on top of the pick's own light")
check(row(2).picked:IsShown() and join:IsEnabled(), "a click picks the row")
check(has(foot(), "Bo Tilleul"), "  and says whom it goes through")
eq(#asked, 0, "  nothing asked yet")
click(join)
eq(#asked, 1, "S'inscrire: one request")
eq(asked[1][1], "Bo Tilleul", "  to them")
eq(tostring(asked[1][2]) .. tostring(asked[1][3]) .. tostring(asked[1][4]), "truefalsetrue", "  with the class's roles")
check(has(row(2).sub:GetText(), "Demandé"), "  the row says so")
click(row(2))
check(not join:IsEnabled(), "  and can't be picked again")
WoW.advance(61)
click(row(2))
check(join:IsEnabled(), "a minute later: it can")
-- What changed between the pick and the click.
groups[1].id = 7
click(join)
eq(#asked, 1, "relisted since the pick: nothing asked")
check(has(foot(), "a changé"), "  and says why")
-- The person picked stays the one asked, whoever joins or leads.
local was = groups[1]
WoW.fire("SOCIAL_QUEUE_UPDATE", "g1", 1)
WoW.advance(0.6)
click(row(2))
was.members, was.leader = { G.bo, G.paul }, G.paul
WoW.fire("SOCIAL_QUEUE_UPDATE", "g1", 1)
WoW.advance(0.6)
check(join:IsEnabled() and has(foot(), "Bo Tilleul"), "another leader we know: still through the person picked")
was.members = { G.paul }
WoW.fire("SOCIAL_QUEUE_UPDATE", "g1", 1)
WoW.advance(0.6)
check(not join:IsEnabled() and not has(foot(), "Paul Ombre"), "that person gone: the pick is over, nobody in their place")
was.members, was.leader = { G.bo }, nil
-- The pointer on a row that becomes another group.
row(1)._scripts.OnEnter(row(1))
local names = C_LFGList.GetActivityFullName
C_LFGList.GetActivityFullName = function() return "Stratholme" end
local gone = table.remove(groups, 2)
WoW.fire("SOCIAL_QUEUE_UPDATE", "g2", 1)
WoW.advance(0.6)
eq(GameTooltip._lines[1], "Stratholme", "the row under the pointer is another group: its tooltip")
row(1)._scripts.OnLeave(row(1))
C_LFGList.GetActivityFullName = names
table.insert(groups, gone)
WoW.fire("SOCIAL_QUEUE_UPDATE", "g2", 1)
WoW.advance(0.6)
row(2)._scripts.OnEnter(row(2))
table.remove(groups, 2)
WoW.fire("SOCIAL_QUEUE_UPDATE", "g2", 1)
WoW.advance(0.6)
check(not GameTooltip:IsShown(), "  the row gone: no tooltip left")
table.insert(groups, gone)
-- Combat and a group of our own.
WoW.fire("SOCIAL_QUEUE_UPDATE", "g1", 1)
WoW.advance(0.6)
click(row(2))
WoW.combat = true
WoW.fire("PLAYER_REGEN_DISABLED")
check(not join:IsEnabled() and has(foot(), "combat"), "in combat: the button off, and why")
Panel.Ask()
eq(#asked, 1, "  nothing asked")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.advance(0.6)
WoW.group = { units = {} }
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.advance(0.6)
check(not join:IsEnabled() and has(foot(), "déjà dans un groupe"), "in a group: the button off, and why")
eq(next(Live._test.sent()), nil, "  what was asked is over")
WoW.group = nil
-- A request the client raises on: said, recorded, and askable again.
C_PartyInfo.RequestInviteFromUnit = function() error("refused") end
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.advance(0.6)
click(row(2))
click(join)
check(PP.failures["quick join"] ~= nil and has(foot(), "refusé"), "the client raises: recorded and said")
eq(next(Live._test.sent()), nil, "  not held")
-- A friend whose surname the client doesn't give: shown, never asked.
groups = { { guid = "g3", id = 3, members = { G.solo } } }
WoW.fire("SOCIAL_QUEUE_UPDATE", "g3", 1)
WoW.advance(0.6)
check(has(row(1).names[1]:GetText(), "Solène") and not row(2):IsShown(), "a name without its surname: shown")
click(row(1))
check(not join:IsEnabled(), "  never picked")
click(row(1), "RightButton")
eq(#menuItems, 0, "  nor whispered")
-- A character friend: their entry in the friends list, by GUID.
C_FriendList = rawget(_G, "C_FriendList") or {}
C_FriendList.IsFriend = function(guid) return guid == G.out end
C_FriendList.GetNumFriends = function() return 2 end
C_FriendList.GetFriendInfoByIndex = function(i)
    return ({ { name = "Quelqu'un Autre", guid = "Player-1-0000EEEE" }, { name = "Odile Rive", guid = G.out } })[i]
end
groups = { { guid = "g4", id = 4, members = { G.out } } }
WoW.fire("SOCIAL_QUEUE_UPDATE", "g4", 1)
WoW.advance(0.6)
check(has(row(1).names[1]:GetText(), "Odile Rive"), "a character friend: named from the friends list")
-- Several activities, a name too long for the row in a group too big for its members' list.
C_LFGList.GetActivityFullName = function(a) return ({ "Scholomance", "Stratholme", "Pic Rochenoire" })[a] end
local function relist(g)
    groups = { g }
    WoW.fire("SOCIAL_QUEUE_UPDATE", g.guid, 1)
    WoW.advance(0.6)
end
relist({ guid = "g5", id = 5, members = { G.out }, acts = { 1, 2, 3 }, size = 28 })
eq(row(1).activity:GetText(), "Scholomance", "several activities: the first one's name alone")
check(has(row(1).more:GetText(), "+2 activités"), "  the others counted after it")
row(1).activity.GetUnboundedStringWidth = function() return 500 end
row(1).more.GetUnboundedStringWidth = function() return 60 end
T.page().content:SetWidth(360)
Panel.Redraw()
eq(row(1).activity:GetWidth(), 360 - Panel.ACTIVITY_X - 8 - 66, "  a long name leaves them their room")
T.page().scroll._scripts.OnSizeChanged(T.page().scroll, 340)
eq(row(1).activity:GetWidth(), 340 - Panel.ACTIVITY_X - 8 - 66, "  also when the list narrows for its scroll bar")
row(1)._scripts.OnEnter(row(1))
check(has(table.concat(GameTooltip._lines, "|"), "Odile Rive"), "the tooltip names whom we know in full, no members listed")
row(1)._scripts.OnLeave(row(1))
relist({ guid = "g5", id = 5, members = { G.out }, acts = { 1, 2 } })
check(has(row(1).more:GetText(), "+1 activité") and not has(row(1).more:GetText(), "activités"), "  one other: singular")
relist({ guid = "g1", id = 1, members = { G.bo } })
eq(row(1).more:GetText(), "", "  one activity: nothing after it")
row(1)._scripts.OnEnter(row(1))
local _, times = table.concat(GameTooltip._lines, "|"):gsub("Bo Tilleul", "")
eq(times, 2, "  someone listed as leader and member isn't named a third time")
row(1)._scripts.OnLeave(row(1))
local info = C_LFGList.HasSearchResultInfo
C_LFGList.HasSearchResultInfo = function() return false end
relist({ guid = "g1", id = 1, members = { G.bo } })
check(has(row(1).sub:GetText(), "En attente des détails") and not has(row(1).sub:GetText(), "joueur"), "no details yet: said, not a size we don't know")
C_LFGList.HasSearchResultInfo = info
-- Secret, then empty.
groups = SECRET
WoW.fire("SOCIAL_QUEUE_UPDATE", "g3", 1)
WoW.advance(0.6)
check(T.page().empty:IsShown() and has(T.page().empty:GetText(), "Indisponible"), "all secret: unavailable, not empty")
check(not row(1):IsShown() and not T.entry.count:IsShown(), "  no old row, no count")
groups = {}
WoW.fire("ADDON_RESTRICTION_STATE_CHANGED", 0, 0)
WoW.advance(0.6)
check(has(T.page().empty:GetText(), "Aucun ami"), "the restriction lifted: read again, nobody listed")

--------------------------------------------------------------------------------
-- Inert
--------------------------------------------------------------------------------

groups = { { guid = "g1", id = 1, members = { G.bo } } }
WoW.fire("SOCIAL_QUEUE_UPDATE", "g1", 1)
HideUIPanel(social)
local heard = 0
for _, e in ipairs(Live.EVENTS) do if Live._test.frame():IsEventRegistered(e) then heard = heard + 1 end end
eq(heard, 0, "the window shut: no event registered")
before = reads
WoW.advance(2)
WoW.fire("SOCIAL_QUEUE_UPDATE", "g1", 1)
WoW.advance(2)
eq(reads, before, "the window shut: the read that waited and the events do nothing")
open()
Panel.Open()
eq(reads, before + 1, "shown again: read at once")
PP.Settings.SetQuickJoin(false)
eq(rawget(ParsePartoutDB, "quickJoin"), false, "off: saved")
check(not Panel.IsShown() and not tab:IsShown(), "  the page and the tab gone")
before = reads
WoW.fire("SOCIAL_QUEUE_UPDATE", "g1", 1)
WoW.advance(2)
eq(reads, before, "  nothing read")
newChat()
SlashCmdList.PARSEPARTOUT("rejoindre")
check(not Panel.IsShown() and chatHas("désactivé"), "  /pp rejoindre says so")
eq(select(2, Live.Ask({ guid = "g1", id = 1, person = G.bo })), "off", "  a request refused before any read")
eq(Live.StateText(), PP.L("QUICKJOIN_STATE_OFF"), "  and /pp erreurs")
PP.Settings.SetQuickJoin(true)
check(tab:IsShown() and T.entry.count:GetText() == "1", "on in the open window: the tab and its count back at once")
eq(rawget(ParsePartoutDB, "quickJoin"), nil, "  the default: nothing saved")
-- Blizzard turns its own on.
Panel.Open()
native = true
WoW.fire("SOCIAL_UI_SOCIAL_QUEUE_SYSTEM_STATUS_UPDATED")       -- alone, as with no view of Blizzard's to pass it on
WoW.advance(0)
check(not tab:IsShown() and not Panel.IsShown() and not Live._test.watching(), "Blizzard's own on: ours steps aside")
native = false
sx.status()
WoW.advance(0)
check(tab:IsShown(), "  and comes back without it")
HideUIPanel(social)

--------------------------------------------------------------------------------
-- The demo
--------------------------------------------------------------------------------

WoW.addonVersion = "dev"
local was = #asked
PP.QuickJoinDemo.Start()
WoW.advance(0)
WoW.advance(0)
check(Live.IsDemo() and Panel.IsShown(), "/pp demo rejoindre: the page on invented groups")
check(row(4):IsShown() and has(row(2).names[3]:GetText(), "+1"), "  four groups, a fourth name counted")
for i = 1, 4 do row(i)._scripts.OnEnter(row(i)); row(i)._scripts.OnLeave(row(i)) end
click(row(1))
newChat()
click(join)
eq(#asked, was, "  nothing asked")
check(chatHas("rien n'est envoyé"), "  and says so")
HideUIPanel(social)
check(not Live.IsDemo(), "the window shut: the demo over")

done("test_quick_join_ui")
