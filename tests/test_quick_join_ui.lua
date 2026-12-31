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
local setOwner, offset = GameTooltip.SetOwner, nil
GameTooltip.SetOwner = function(self, owner, anchor, x, y) offset = x; return setOwner(self, owner, anchor, x, y) end
row(1).GetRight, tab.GetRight = function() return 360 end, function() return 420 end
row(1)._scripts.OnEnter(row(1))
eq(offset, 60, "a card's tooltip opens past the side tabs")
check(has(tip, "Scholomance") and has(tip, "Chef : ") and has(tip, "Vite"), "the tooltip: activity, leader, comment")
check(has(tip, "3 joueurs") and not has(tip, "/") and not has(tip, "Cliquez"), "  how many, the most unknown; no hint on a card")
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
check(has(row(2).sub:GetText(), "Demandé") and has(row(2).sub:GetText(), "1 joueur"), "  the row says so, its size still there")
check(has(foot(), "Invitation demandée via") and has(foot(), "Bo Tilleul"), "  and the footer, through whom")
WoW.advance(22)
row(2)._scripts.OnEnter(row(2))
local function hint() return table.concat(GameTooltip._lines, "|") end
check(has(hint(), "dans 38 s"), "  the tooltip, when it can be asked again")
WoW.advance(1)
row(2)._scripts.OnUpdate(row(2), 0.5)
check(has(hint(), "dans 38 s"), "  redrawn once a second")
row(2)._scripts.OnUpdate(row(2), 0.5)
check(has(hint(), "dans 37 s"), "  counting down")
row(2)._scripts.OnLeave(row(2))
click(row(1))
check(has(foot(), "Ana Vallon") or has(foot(), "Paul Ombre"), "  another group picked: the footer is about it")
T.view.picked = nil
Panel.Redraw()
check(has(foot(), "Invitation demandée via"), "  not any more: what was asked again")
click(row(2))
check(not join:IsEnabled(), "  and can't be picked again")
WoW.advance(38)
check(not has(row(2).sub:GetText(), "Demandé") and has(row(2).sub:GetText(), "il y a"), "a minute later: the row as before")
T.view.picked = nil
Panel.Redraw()
check(not has(foot(), "demandée"), "  the footer too")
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
    return ({ { name = "Quelqu'un Autre", guid = "Player-1-0000EEEE" }, { name = "Odile Rive", guid = G.out, area = "Tanaris" } })[i]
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
check(has(table.concat(GameTooltip._lines, "|"), "Tanaris"), "  and where they are")
row(1)._scripts.OnLeave(row(1))
relist({ guid = "g5", id = 5, members = { G.out }, acts = { 1, 2 } })
check(has(row(1).more:GetText(), "+1 activité") and not has(row(1).more:GetText(), "activités"), "  one other: singular")
relist({ guid = "g1", id = 1, members = { G.bo } })
eq(row(1).more:GetText(), "", "  one activity: nothing after it")
row(1)._scripts.OnEnter(row(1))
local _, times = table.concat(GameTooltip._lines, "|"):gsub("Bo Tilleul", "")
eq(times, 2, "  someone listed as leader and member isn't named a third time")
check(not has(table.concat(GameTooltip._lines, "|"), "—"), "  nobody's place told: no dashes")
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
-- The question and the toast (section 6)
--------------------------------------------------------------------------------

local Toast, S = PP.QuickJoinToast, PP.Settings
ChatAlertFrame, BNToastFrame = CreateFrame("Frame", nil, UIParent), CreateFrame("Frame", nil, UIParent)
ChatAlertFrame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 10, 200)
ChatAlertFrame.GetLeft = function() return 10 end
BNToastFrame:Hide()
local sounds = 0
local realSound = Toast.Sound
Toast.Sound = function() sounds = sounds + 1 end
local serial = 10
local function list(who, age, o)            -- someone gets listed, and the client says so
    serial = serial + 1
    o = o or {}
    local g = { guid = "t" .. serial, id = serial, members = { who }, age = age or 0, acts = o.acts, size = o.size }
    table.insert(groups, 1, g)
    WoW.fire("SOCIAL_QUEUE_UPDATE", g.guid, 1)
    WoW.advance(0.6)
    return g
end
local function text(k) return Toast._test.frame()[k]:GetText() end
groups = { { guid = "g1", id = 1, members = { G.bo } } }
Panel.Open()
WoW.advance(0)
local ask = T.page().ask
check(ask:IsShown() and has(ask.title:GetText(), "Notifications") and has(ask.text:GetText(), "un membre propose ou rejoint un groupe"), "the page asks, above the list")
check(row(1):IsShown(), "  the list still there")
local top = select(5, T.page().scroll:GetPoint(1))
HideUIPanel(social)
eq(rawget(ParsePartoutDB, "quickJoinToast"), nil, "the window shut: not an answer")
check(not Live._test.watching(), "  and nothing listened to")
Panel.Open()
WoW.advance(0)
check(ask:IsShown(), "  asked again at the next opening")
click(ask.no)
check(not ask:IsShown(), "« Non »: gone")
check(select(5, T.page().scroll:GetPoint(1)) > top, "  the list takes its room")
eq(rawget(ParsePartoutDB, "quickJoinToast"), false, "  saved")
PP._test.ensureDefaults()
eq(rawget(ParsePartoutDB, "quickJoinToast"), false, "  and kept by the next login")
HideUIPanel(social)
list(G.ana)
WoW.advance(10)
check(not Toast.Shown() and not Live._test.watching(), "  no toast")
-- « Oui ».
ParsePartoutDB.quickJoinToast = nil
Panel.Open()
WoW.advance(0)
click(ask.yes)
eq(rawget(ParsePartoutDB, "quickJoinToast"), true, "« Oui »: saved")
WoW.advance(10)
check(not Toast.Shown(), "  what is on the page doesn't toast")
list(G.paul)
WoW.advance(10)
check(not Toast.Shown(), "  nor what comes while the page is open")
HideUIPanel(social)
check(Live._test.watching(), "the window shut: still listening")
groups = {}
local g = list(G.ana, 2, { acts = { 1, 2, 3 }, size = 4 })
check(not Toast.Shown(), "a guildmate listed: not at once")
WoW.advance(5.5)
check(Toast.Shown() and has(text("text"), "Ana Vallon"), "  5 s later, their toast")
check(has(text("text"), "propose « ") and has(text("text"), "Scholomance") and not has(text("text"), "activité") and text("count") == "1", "  the activity, how many groups; no room for the other activities")
eq(sounds, 0, "  silent")
local f = Toast._test.frame()
f.text.GetUnboundedStringWidth = function() return Toast.TEXT end
Toast.Show(Live.Model().rows[1], 0)
check(has(text("text"), "+2 activités"), "  named when there is room")
eq(select(2, f:GetPoint(1)), ChatAlertFrame, "  over the chat box, where Blizzard's alerts go")
local function again() Toast.Show(Live.Model().rows[1], 0) return f:GetPoint(1) end
BNToastFrame:Show()
eq(select(2, again()), BNToastFrame, "  above Battle.net's toast when that one shows")
BNToastFrame:Hide()
QuickJoinToastButton = CreateFrame("Button", nil, UIParent)
QuickJoinToastButton.GetLeft = function() return 10 end
QuickJoinToastButton:SetFrameStrata("LOW")
QuickJoinToastButton:SetFrameLevel(4)
local pt, rel, rp, dx = again()
check(pt == "LEFT" and rel == QuickJoinToastButton and rp == "CENTER" and dx == -16, "Blizzard's social button there: ours laid right over it")
check(f:GetFrameStrata() == "LOW" and f:GetFrameLevel() > 4 and f.button:GetWidth() > 32, "  above it, and covering it")
check(QuickJoinToastButton:IsShown() and QuickJoinToastButton:GetAlpha() == 1, "  which is left as it is")
QuickJoinToastButton.isOnRight = true
pt, rel, rp, dx = again()
check(pt == "RIGHT" and rp == "CENTER" and dx == 16 and f.bar:GetPoint(1) == "RIGHT" and select(3, f.button:GetPoint(1)) == "RIGHT", "  mirrored with the chat's buttons on the right")
QuickJoinToastButton:Hide()
eq(select(2, again()), ChatAlertFrame, "  hidden: as without it")
local function tick() f._scripts.OnUpdate(f, 0) return select(2, f:GetPoint(1)) end
BNToastFrame:Show()
eq(tick(), BNToastFrame, "Battle.net's toast comes while it shows: it moves above")
BNToastFrame:Hide()
eq(tick(), ChatAlertFrame, "  and back down after")
QuickJoinToastButton:Show()
eq(tick(), QuickJoinToastButton, "  the social button back: over it")
local binding = true
KeybindFrames_InQuickKeybindMode = function() return binding end
tick()
check(not f:IsMouseEnabled(), "binding keys: the pointer goes to the button under it")
binding = false
tick()
check(f:IsMouseEnabled(), "  ours again after")
KeybindFrames_InQuickKeybindMode = nil
QuickJoinToastButton:Hide()
local r1 = Live.Model().rows[1]
local lead = r1.leaderGuid
r1.leaderGuid = "someone"
Toast.Show(r1, 0)
check(has(text("text"), " · ") and not has(text("text"), "propose"), "who we name isn't the leader: no « lists »")
r1.leaderGuid = lead
Toast.Show(r1, 0, { kind = "in", who = r1.known[1].guid })
check(has(text("text"), " · ") and not has(text("text"), "propose"), "  so is an old listing we discover")
Toast.Show(Live.Model().rows[1], 2)
check(has(text("text"), PP.L("GROUPS_TOAST_MORE", 2)) and not has(text("text"), "activités"), "several at once: the other groups, not the other activities")
local names1 = Live.Model().rows[1].names
Live.Model().rows[1].names = {}
Toast.Show(Live.Model().rows[1], 0)
check(has(text("text"), "cherche un groupe"), "an activity without a name")
Live.Model().rows[1].names = names1
QuickJoinToastButton = nil
f._scripts.OnEnter(f)
check(GameTooltip:IsShown() and has(table.concat(GameTooltip._lines, "|"), "Chef : "), "the pointer on it: the group's tooltip")
check(has(table.concat(GameTooltip._lines, "|"), "Cliquez pour voir le groupe"), "  and what a click does")
f.GetRight = function() return 300 end
f._scripts.OnEnter(f)
eq(offset, 0, "  right beside it")
f.row.max = 5
local atlasInfo = C_Texture and C_Texture.GetAtlasInfo
C_Texture = C_Texture or {}
C_Texture.GetAtlasInfo = function() return {} end
f._scripts.OnEnter(f)
tip = table.concat(GameTooltip._lines, "|")
check(has(tip, "4/5 joueurs") and has(tip, "Niv. 60 |A:UI-LFG-RoleIcon-Tank-Micro-GroupFinder:14:14|a"), "  of how many, and each one's level and role icon")
check(not has(tip, "niveau 60"), "  the leader's level not twice")
C_Texture.GetAtlasInfo = atlasInfo
f._scripts.OnLeave(f)
Live._test.sent()[f.row.guid] = GetTime() - 57
f._scripts.OnEnter(f)
local function toastTip() return table.concat(GameTooltip._lines, "|") end
check(has(toastTip(), "dans 3 s"), "asked from the page meanwhile: the toast's tooltip counts too")
WoW.advance(1)
f._scripts.OnUpdate(f, 1)
check(has(toastTip(), "dans 2 s"), "  down")
WoW.advance(3)
f._scripts.OnUpdate(f, 1)
check(not has(toastTip(), "refaire une demande"), "  and no wait left once it is over")
f._scripts.OnLeave(f)
f.age = 0
local over = false
f.IsMouseOver = function() return over end
f._scripts.OnUpdate(f, 1)
eq(f:GetAlpha(), 1, "faded in")
over = true
f._scripts.OnUpdate(f, 60)
check(Toast.Shown() and f:GetAlpha() > 0.99, "it stays under the pointer")
over = false
f._scripts.OnUpdate(f, 0.3)
check(Toast.Shown() and f:GetAlpha() < 1, "  then fades")
WoW.combat = true
newChat()
click(f)
check(Toast.Shown() and not social:IsShown(), "in combat, the window shut: it stays")
WoW.combat = false
click(f)
WoW.advance(0)
check(not Toast.Shown() and Panel.IsShown(), "a click: the page")
check(row(1).picked:IsShown() and T.view.picked.guid == g.guid, "  on that group, picked")
HideUIPanel(social)
-- One a minute, merged; the sound.
S.SetQuickJoinSound(true)
eq(sounds, 1, "the sound ticked: heard")
groups = {}
list(G.bo, 3)
list(G.paul)
WoW.advance(20)
check(not Toast.Shown(), "within the minute: held")
WoW.advance(40)
check(Toast.Shown() and has(text("text"), "Paul Ombre") and has(text("text"), PP.L("GROUPS_TOAST_MORE1")), "  then one toast for both, the newest named")
eq(sounds, 2, "  with its sound")
f._scripts.OnUpdate(f, 10.1)
check(not Toast.Shown(), "ten seconds: gone")
-- Combat and a loading screen hold it; joining a group, leaving the finder close it.
WoW.advance(61)
groups = {}
WoW.combat = true
WoW.fire("PLAYER_REGEN_DISABLED")
list(G.ana)
WoW.advance(10)
check(not Toast.Shown(), "in combat: held")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.advance(0.6)
check(Toast.Shown(), "  the combat over: told")
groups = {}
WoW.fire("SOCIAL_QUEUE_UPDATE", "x", 1)
WoW.advance(0.6)
check(not Toast.Shown(), "no longer listed: the toast closes")
WoW.advance(61)
list(G.ana)
WoW.fire("PLAYER_LEAVING_WORLD")
WoW.advance(10)
check(not Toast.Shown(), "a loading screen: held")
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
WoW.advance(0.6)
check(Toast.Shown(), "  told after")
WoW.group = { units = {} }
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.advance(0.6)
check(not Toast.Shown(), "in a group: closed")
WoW.advance(61)
groups = {}
list(G.bo)
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.advance(10)
check(not Toast.Shown(), "  what came meanwhile isn't told after")
WoW.fire("PLAYER_LEAVING_WORLD")
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
WoW.advance(5)
list(G.ana, 30)
WoW.advance(10)
check(not Toast.Shown(), "listed before the loading screen, learned after: silent")
WoW.inInstance = true
list(G.paul)
WoW.inInstance = nil
WoW.advance(10)
check(not Toast.Shown(), "in an instance: not told, nor after")
-- Where people are: the roster's zone, only of someone online; Battle.net's.
local zoned = { guid = "z", id = 901, members = { G.bo, G.paul } }
local bnetInfo = C_BattleNet.GetGameAccountInfoByGUID
C_BattleNet.GetGameAccountInfoByGUID = function(guid)
    return guid == G.paul and { characterName = "Paul Ombre", playerGuid = guid, areaName = "Orgrimmar" } or nil
end
groups = { zoned }
local boRow = PP.Roster.ByGuid(G.bo)
local wasZone, wasOn = boRow.zone, boRow.online
boRow.zone, boRow.online = "Stratholme", true
Live.Read()
local zones = Live.Details(Live.Model().rows[1]).zones
eq(tostring(zones["Bo Tilleul"]) .. "/" .. tostring(zones["Paul Ombre"]), "Stratholme/Orgrimmar", "where a guildmate and a friend are")
row(1).row = Live.Model().rows[1]
row(1)._scripts.OnEnter(row(1))
tip = table.concat(GameTooltip._lines, "|")
check(has(tip, "Stratholme|r   Niv. 60"), "  in the tooltip, on the member's line")
local infoOf = C_LFGList.GetSearchResultPlayerInfo
C_LFGList.GetSearchResultPlayerInfo = function(_, i)
    return { name = i == 1 and "Bo Tilleul" or "Inconnue Brume", classFilename = "WARRIOR", level = 58, assignedRole = "TANK" }
end
row(1)._scripts.OnEnter(row(1))
check(has(table.concat(GameTooltip._lines, "|"), "—|r   Niv. 58"), "  a dash for one whose place isn't told")
C_LFGList.GetSearchResultPlayerInfo = function(_, i)
    return i == 2 and { name = "Inconnue Brume", classFilename = "WARRIOR", level = 58, assignedRole = "TANK" } or nil
end
row(1)._scripts.OnEnter(row(1))
tip = table.concat(GameTooltip._lines, "|")
check(has(tip, "niveau 60") and has(tip, "Stratholme") and has(tip, "Inconnue Brume"), "  the leader missing from the members: their level and place stay at the top")
C_LFGList.GetSearchResultPlayerInfo = infoOf
zoned.size = 28
Live.Read()
row(1).row = Live.Model().rows[1]
row(1)._scripts.OnEnter(row(1))
tip = table.concat(GameTooltip._lines, "|")
check(has(tip, "niveau 60") and has(tip, "Stratholme") and has(tip, "Orgrimmar"), "  a raid: beside the leader and whom we know")
zoned.size = nil
Live.Read()
row(1)._scripts.OnLeave(row(1))
boRow.online = false
eq(Live.Details(Live.Model().rows[1]).zones["Bo Tilleul"], nil, "  not where someone offline was")
boRow.zone, boRow.online = wasZone, wasOn
C_BattleNet.GetGameAccountInfoByGUID = bnetInfo
-- A guildmate who is a friend too is named first.
local isFriend, isBnet = C_FriendList.IsFriend
C_FriendList.IsFriend = function(guid) return guid == G.bo end
groups = { { guid = "both", id = 900, members = { G.ana, G.bo }, age = 300 } }
Live.Read()
eq(QJ.Face(Live.Model().rows[1]).guid, G.bo, "a guildmate who is a friend: before the other guildmates")
C_BattleNet.GetGameAccountInfoByGUID, isBnet = function(guid) return guid == G.ana and { characterName = "Ana", playerGuid = guid } or nil end, C_BattleNet.GetGameAccountInfoByGUID
Live.Read()
eq(QJ.Face(Live.Model().rows[1]).guid, G.ana, "  a Battle.net friend before them")
C_BattleNet.GetGameAccountInfoByGUID, C_FriendList.IsFriend = isBnet, isFriend
-- Someone joins one already listed.
WoW.advance(61)
groups = {}
local joinedGroup = list(G.bo)
WoW.advance(5.5)
Toast.Hide()
WoW.advance(601)
table.insert(joinedGroup.members, G.ana)
C_LFGList.GetActivityInfoTable = function() return { maxNumPlayers = 5 } end
WoW.fire("SOCIAL_QUEUE_UPDATE", joinedGroup.guid, 1)
WoW.advance(6.5)
check(Toast.Shown() and has(text("text"), "Ana Vallon") and has(text("text"), "a rejoint « "), "a guildmate joins a listed group: told so")
Toast.Hide()
WoW.advance(601)
table.insert(joinedGroup.members, G.paul)
joinedGroup.size = 5
WoW.fire("SOCIAL_QUEUE_UPDATE", joinedGroup.guid, 1)
WoW.advance(6.5)
check(not Toast.Shown(), "  not when that fills it")
groups = {}
-- Off.
list(G.bo)
WoW.advance(5.5)
check(Toast.Shown(), "one more")
S.SetQuickJoinToast(false)
check(not Toast.Shown() and not Live._test.watching(), "the toast off: closed, nothing listened to")
S.SetQuickJoinToast(true)
WoW.advance(61)
list(G.ana)
S.SetQuickJoin(false)
S.SetQuickJoin(true)
WoW.advance(61)
check(not Toast.Shown(), "Quick Join off then on: what was waiting is gone, what is listed is no news")
list(G.paul)
WoW.advance(5.5)
native = true
WoW.fire("SOCIAL_UI_SOCIAL_QUEUE_SYSTEM_STATUS_UPDATED")
check(not Toast.Shown() and not Live._test.watching(), "Blizzard's own on, the window shut: closed at once")
native = false
-- Turned on from the options, the window open on another tab.
S.SetQuickJoinToast(false)
groups = {}
WoW.advance(61)
open()
S.SetQuickJoinToast(true)
list(G.ana)
WoW.advance(5.5)
check(Toast.Shown(), "turned on with the window open: the very next listing is told")
Toast.Hide()
before = reads
Live.Wake(1)
Live.Wake(5)
WoW.advance(1.1)
eq(reads, before + 1, "a later wake doesn't replace a sooner one")
WoW.addonVersion = "dev"
PP.QuickJoinDemo.Start()
WoW.advance(0)
WoW.advance(0)
check(Live.IsDemo(), "the demo, the toast on")
HideUIPanel(social)
check(not Live.IsDemo() and Live._test.watching(), "  the window shut: the demo over, still listening")
-- The login.
Live.Start()
check(Live._test.watching() and Live.Loading(), "the login with the toast on: listening, behind the loading screen")
WoW.fire("PLAYER_ENTERING_WORLD", true, false)
check(not Live.Loading(), "  until it ends")
HideUIPanel(social)
S.SetQuickJoinToast(false)
rawset(ParsePartoutDB, "quickJoinToast", true)
WoW.advance(61)
groups = SECRET
Live.Start()
WoW.fire("PLAYER_ENTERING_WORLD", true, false)
WoW.advance(5)
groups = {}
list(G.ana, 2)
WoW.advance(5.5)
check(Toast.Shown(), "the login's first reads hidden: what is listed since is still told")
-- A click on it with the page already open.
Panel.Open()
WoW.advance(0)
Toast.Show(Live.Model().rows[1], 0)
click(f)
check(Panel.IsShown() and row(1).picked:IsShown() and join:IsEnabled(), "clicked with the page open: that group picked")
HideUIPanel(social)
S.SetQuickJoinSound(false)
S.SetQuickJoinToast(false)
Live.Start()
check(not Live._test.watching(), "  with it off: nothing")
Toast.Sound = realSound
groups = { { guid = "g1", id = 1, members = { G.bo } } }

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
check(ask:IsShown(), "  the question, though it is answered")
click(ask.yes)
check(not ask:IsShown() and Toast.Shown() and has(text("text"), "Bastien Lune") and not has(text("text"), "+3"), "  « Activer » shows a toast, one name on it")
eq(rawget(ParsePartoutDB, "quickJoinToast"), false, "  and saves nothing")
HideUIPanel(social)
check(not Live.IsDemo(), "the window shut: the demo over")
check(not Toast.Shown(), "  its toast too")

done("test_quick_join_ui")
