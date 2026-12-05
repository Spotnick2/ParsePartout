-- The group board's core on the client (#6, GroupesLive.lua): the client's
-- side of its dependencies (the group by GUID, the class's roles, an
-- activity's kind, the invite, the saved serial), the messages it is fed,
-- the group's debounce, the roster's stamp, the catch-up on showing the
-- page, and the switch: off at login means no core and no timer; off later
-- drains only the removals, then nothing; a guild change drops the drain.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

CLASS_ICON_TCOORDS = { WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 } }
RAID_CLASS_COLORS = { WARRIOR = { colorStr = "ffc69b6d" }, MAGE = { colorStr = "ff3fc7eb" } }

local CARL = "Player-1-0000CA41"
local function fresh(db)
    WoW.reset({ releaseNames = true })
    WoW.locale = "frFR"
    ParsePartout, ParsePartoutDB = nil, nil
    local PP = loadAddon({ db = db })
    WoW.advance(2)                       -- the roster read
    return PP
end
local function sent(kind)
    local out = {}
    for _, m in ipairs(WoW.addonSent) do
        local k, fields = ParsePartout.Wire.Decode(m.message)
        if k == kind then out[#out + 1] = { fields = fields, chatType = m.chatType, target = m.target } end
    end
    return out
end
-- A board message from Carl Martin, on GUILD unless said.
local function fromCarl(kind, m, channel)
    local line = ParsePartout.Groupes.Line(kind, m)
    WoW.fire("CHAT_MSG_ADDON", "ParsePartout", line, channel or "GUILD", "Carl Martin", "Carl Martin", 0, 0, "", 0)
end
local GL = { id = 100, rev = 100, kind = "a", activity = 0, need = { t = 1, h = 0, d = 1 }, size = 2, minLevel = 0,
             age = 0, note = "Élites aux Hinterlands, ça part d'Orgrimmar" }

--------------------------------------------------------------------------------
-- Off at login: nothing starts
--------------------------------------------------------------------------------

local PP = fresh({ groupBoard = false })
local Live = PP.GroupesLive
check(Live.Core() == nil, "off at login: no core")
check(Live._test.ticker() == nil, "  no timer")
fromCarl("GL", GL)
check(Live.Core() == nil, "  a listing heard builds nothing")
local function boardSent()
    local n = 0
    for _, kind in ipairs(ParsePartout.Groupes.KINDS) do n = n + #sent(kind) end
    return n
end
WoW.advance(60)
eq(boardSent(), 0, "  nothing of the board sent")

--------------------------------------------------------------------------------
-- On: the core, fed by Comm
--------------------------------------------------------------------------------

PP = fresh()
Live = PP.GroupesLive
local core = Live.Core()
check(core ~= nil, "on at login: a core")
check(Live._test.ticker() ~= nil, "  ticking")
fromCarl("GL", GL)
local L1 = core.Model().listings[1]
check(L1 ~= nil and L1.name == "Carl Martin", "a guildmate's listing reaches the board")
eq(L1 and L1.note, GL.note, "  its note, accents and all")
fromCarl("GL", GL, "WHISPER")
eq(#core.Model().listings, 1, "  the same entry by whisper is one listing")

-- The catch-up: the first show after a loading screen asks with the short
-- gap, later shows with the long one.
local whys = {}
local query = core.Query
core.Query = function(why) whys[#whys + 1] = why; return query(why) end
Live.PageShown()
Live.PageShown()
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
Live.PageShown()
eq(table.concat(whys, ","), "world,page,world", "the page asks after a loading screen with the short gap")
eq(#sent("GQ"), 1, "  one GQ sent")
core.Query = query

-- The group's events come in bursts (three, P7): one read a second later.
local reads = 0
local groupChanged = core.GroupChanged
core.GroupChanged = function() reads = reads + 1; return groupChanged() end
WoW.group = { leader = true, units = { { guid = CARL, name = "Carl Martin" } } }
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.fire("PARTY_LEADER_CHANGED")
WoW.advance(0.5)
eq(reads, 0, "the group read waits for the burst to end")
WoW.advance(0.5)
eq(reads, 1, "  then once")
core.GroupChanged = groupChanged
WoW.group = nil

-- Each roster read is stamped with the board's clock.
local stamps, sames = {}, {}
local rosterChanged = core.RosterChanged
core.RosterChanged = function(at, same)
    stamps[#stamps + 1], sames[#stamps + 1] = at, same
    return rosterChanged(at, same)
end
WoW.advance(30)
PP.Roster.Update()
check(#stamps >= 1 and stamps[#stamps] == GetTime(), "a roster read reaches the board, stamped now")
eq(sames[#stamps], true, "  one that changed nothing too, said so (#89)")
local zone1 = WoW.guild.members[1].zone
WoW.guild.members[1].zone = "Tanaris"
PP.Roster.Update()
eq(sames[#stamps], false, "  one that changed a row, said so")
WoW.guild.members[1].zone = zone1
PP.Roster.Update()
core.RosterChanged = rosterChanged

--------------------------------------------------------------------------------
-- The client's side of the dependencies
--------------------------------------------------------------------------------

local function guids(g)
    local out = {}
    for guid in pairs(g.guids) do out[#out + 1] = guid end
    table.sort(out)
    return table.concat(out, ",")
end
local g = Live.Group()
check(not g.inGroup and g.size == 1 and guids(g) == "", "solo: no group, size 1")
WoW.group = { leader = true, units = { { guid = CARL, name = "Carl Martin" } } }
g = Live.Group()
check(g.inGroup and g.isLeader and g.size == 2, "a party of two, led")
check(not g.raid, "  a party, not a raid")
eq(guids(g), CARL, "  the other by GUID")
WoW.group = { raid = true, units = { { guid = CARL, name = "Carl Martin" } } }
g = Live.Group()
eq(guids(g), CARL, "a raid: raid1 is the player, left out")
check(not g.isLeader, "  not its leader")
check(g.raid, "  read as a raid (the form opens on Raid)")
WoW.group = { units = { { guid = nil, name = "Carl Martin" } } }
eq(guids(Live.Group()), CARL, "an unreadable GUID: the roster's, by name")
WoW.group = { units = { { guid = WoW.MarkSecret("Player-1-5EC2E7", "guid"), name = "Carl Martin" } } }
eq(guids(Live.Group()), CARL, "a secret GUID (a string, as the client's): the roster's, by name")
WoW.group = { units = { { guid = nil, name = "Personne Inconnue" } } }
eq(guids(Live.Group()), "", "no GUID and no roster row: nobody")
WoW.group = nil

local function roles(r)
    if not r then return "nil" end
    return (r.t and "t" or "") .. (r.h and "h" or "") .. (r.d and "d" or "")
end
WoW.roles = { true, false, true }
eq(roles(Live.MyRoles()), "td", "the class's roles")
WoW.roles = { false, false, false }
eq(roles(Live.MyRoles()), "nil", "none readable: unknown (every role)")
WoW.roles = { WoW.Secret(true), true, true }
eq(roles(Live.MyRoles()), "nil", "a secret: unknown")
WoW.roles = { true, true, true }

WoW.activities[1] = { categoryID = 2, maxNumPlayers = 5 }
WoW.activities[2] = { categoryID = 114, maxNumPlayers = 0 }
WoW.activities[3] = { categoryID = 116, maxNumPlayers = 0 }
local a1, a2, a3 = Live.Activity(1), Live.Activity(2), Live.Activity(3)
eq(a1.kind .. a1.max, "d5", "a dungeon (category 2) and its maximum")
eq(a2.kind .. a2.max, "r0", "a raid (category 114)")
eq(a3.kind, "a", "anything else: other")
eq(Live.Activity(999), nil, "an unknown id: nil")

check(Live.Invite("Carl Martin"), "the invite")
eq(WoW.partyInvites[1], "Carl Martin", "  the game's, by name")
WoW.inviteThrows = "boom"
local ok, why = Live.Invite("Carl Martin")
check(ok == false and why == "invite", "a raising invite: false, never an error")
WoW.inviteThrows = nil

local s1 = Live.Serial()
local s2 = Live.Serial()
check(s2 > s1, "serials increase")
eq(ParsePartoutDB.groupSerial, s2, "  the last one saved")
ParsePartoutDB.groupSerial = s2 + 1000
check(Live.Serial() > s2 + 1000, "  above the saved one (a /reload within the second)")

--------------------------------------------------------------------------------
-- The switch: drain the removals, then nothing
--------------------------------------------------------------------------------

local SPEC = { kind = "a", activity = 0, need = { t = 1, h = 0, d = 0 }, minLevel = 0, note = "Quêtes élites" }
PP = fresh()
Live = PP.GroupesLive
core = Live.Core()
check(core.List(SPEC), "listed")
eq(#sent("GL"), 1, "  its GL leaves")
WoW.lockdown = true
PP.Settings.SetGroupBoard(false)
check(Live.Core() == nil, "off: no enabled core")
eq(#Live._test.draining(), 1, "  the old one drains its GX")
eq(#sent("GX"), 0, "  held by the lockdown")
fromCarl("GL", GL)
eq(#core.Model().listings, 0, "  nothing is received meanwhile")
WoW.advance(15)
eq(#sent("GX"), 0, "  still held")
WoW.lockdown = false
WoW.advance(15)
local gx = sent("GX")
eq(#gx, 1, "the lockdown over: the GX leaves")
eq(gx[1] and gx[1].fields[2], "x", "  taken down")
eq(#Live._test.draining(), 0, "  the drain is over")
check(Live._test.ticker() == nil, "  and the timer stopped")
local before = boardSent()
WoW.advance(300)
eq(boardSent(), before, "  nothing more of the board leaves")

-- On again: a fresh core at once.
PP.Settings.SetGroupBoard(true)
check(Live.Core() ~= nil and Live.Core() ~= core, "on again: a fresh core")
check(Live._test.ticker() ~= nil, "  ticking")
fromCarl("GL", GL)
eq(#Live.Core().Model().listings, 1, "  hearing the guild")

-- Off with nothing live: no drain.
PP.Settings.SetGroupBoard(false)
eq(#Live._test.draining(), 0, "off with nothing live: nothing to drain")
check(Live._test.ticker() == nil, "  no timer")

-- A guild change drops a drain: leaving and coming back can't revive it.
PP.Settings.SetGroupBoard(true)
check(Live.Core().List(SPEC), "listed again")
WoW.lockdown = true
PP.Settings.SetGroupBoard(false)
eq(#Live._test.draining(), 1, "draining")
WoW.guild.name = "Une autre guilde"
PP.Roster.Update()
eq(#Live._test.draining(), 0, "a guild change drops the drain")
WoW.lockdown = false
WoW.guild.name = "Parse Partout"
PP.Roster.Update()
before = #sent("GX")
WoW.advance(60)
eq(#sent("GX"), before, "  its GX never leaves")

done("test_groupes_live")
