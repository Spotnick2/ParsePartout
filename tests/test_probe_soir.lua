-- PartoutProbe's raidsoir procedure (Tools/PartoutProbe/Soir.lua, #194,
-- docs/RAID-HELPERS.md section 5): the watcher records only when armed; the
-- raid's members read by token and counted (secret, plain, raised); auras
-- walked, Judgement of Wisdom identified by id; one RAID test message per
-- encounter, cancelled by its end; deaths as transitions; loot by shape;
-- never a name, a GUID or a link. Runs locally only (CI skips it).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local RAIDN = { "raid1", "raid2", "raid3" }
GetNumGroupMembers = function() return #RAIDN end
local HAS_TARGET = false
UnitExists = function(unit)
    for _, u in ipairs(RAIDN) do if u == unit then return true end end
    if unit == "target" then return HAS_TARGET end
    return unit == "player" or unit == "boss1"
end
UnitInRaid = function(unit) return unit == "target" and 3 or nil end
UnitClass = function(unit) return "Invented Class", unit == "target" and "PRIEST" or "WARRIOR", 5 end
UnitIsUnit = function(a, b) return a == "raid1" and b == "player" end
UnitGroupRolesAssigned = function(unit) return unit == "raid3" and "TANK" or "DAMAGER" end
UnitPowerType = function() return 0 end
-- Unique secret values: MarkSecret marks the value itself, everywhere.
UnitPowerMax = function(unit) if unit == "raid1" then return 4321 end return WoW.MarkSecret(1234.5, "max") end
-- The curve's result: a colour whose alpha is secret (a unique value), or
-- for raid2 under SECRET_COLOUR the colour itself secret.
SECRET_COLOUR = false
local ALPHA = WoW.MarkSecret(0.8125, "alpha")
local CURVED = {}
UnitPowerPercent = function(unit, _, _, curve)
    CURVED[#CURVED + 1] = curve
    if SECRET_COLOUR and unit == "raid2" then return WoW.Secret("colour") end   -- a proxy: indexing it is a touch
    return { GetRGBA = function() return 1, 1, 1, ALPHA end }
end
GetReadyCheckStatus = function(unit) return unit == "raid2" and "waiting" or "ready" end
local DEAD = {}
UnitIsDeadOrGhost = function(unit) return DEAD[unit] == true end
UnitHasIncomingResurrection = function() return true end
local AURAS = { player = { { spellId = 1459 } }, raid2 = { { spellId = 1243 } }, boss1 = { { spellId = 20355 } } }
local THROW = {}
C_UnitAuras = { GetAuraDataByIndex = function(unit, i)
    if THROW[unit] then error("secret aura access") end
    return AURAS[unit] and AURAS[unit][i]
end }
C_Secrets = { ShouldAurasBeSecret = function() return false end }
local POINTS = {}
C_CurveUtil = { CreateColorCurve = function()
    return { AddPoint = function(_, x, c) POINTS[#POINTS + 1] = { x, c } end }
end }
C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function() return nil end }
GetNumLootItems = function() return 2 end
GetLootSlotLink = function(i) return "|cffa335ee|Hitem:" .. (19000 + i) .. "::::::::60:::::|h[Invented Blade]|h|r" end
GetLootSourceInfo = function() return "Creature-0-1-2-3-12345-0000ABCDEF", 1 end
C_PartyInfo.GetLootMethod = function() return 3 end
IsInInstance = function() return true, "raid" end
GetInstanceInfo = function() return "Invented Keep", "raid", 9, "Normal", 40, 0, false, 409 end
UnitAffectingCombat = function() return false end
local SENT = {}
C_ChatInfo.SendAddonMessage = function(prefix, text, channel)
    if prefix == "ParsePartoutT" then SENT[#SENT + 1] = { prefix, text, channel } end   -- the addon's own hello aside
    return 0
end

loadAddon()
local FP = loadForeverProbe()
local P = loadPartoutProbe()
newChat()
local S = P.soir
check(S ~= nil, "Soir.lua loads with the probe (its TOC line)")

local function lastKind(kind)
    local l = PartoutProbeDB.soir.log
    for i = #l, 1, -1 do if l[i].kind == kind then return l[i] end end
end

-- Disarmed: nothing recorded, nothing sent.
WoW.fire("READY_CHECK", "Invented Leader", 30)
WoW.fire("ENCOUNTER_START", 610, "Invented Boss", 9, 40)
WoW.advance(11)
eq(PartoutProbeDB.soir and #PartoutProbeDB.soir.log or 0, 0, "disarmed: nothing recorded")
eq(#SENT, 0, "  nothing sent")
WoW.fire("ENCOUNTER_END", 610, "Invented Boss", 9, 40, 0)

-- Armed: a ready check reads every member by token.
S.arm(true)
WoW.fire("READY_CHECK", "Invented Leader", 30)
local snap = PartoutProbeDB.soir.snaps[#PartoutProbeDB.soir.snaps]
check(snap and snap.label == "ready check", "a ready check takes a snapshot")
eq(snap.roles.DAMAGER, 2, "  roles counted: two DAMAGER")
eq(snap.roles.TANK, 1, "  one TANK")
eq(snap.powerMax.number, 1, "  one plain power max (your own)")
eq(snap.powerMax.secret, 2, "  two secret ones")
eq(snap.alpha.secret, 3, "  the colour curve's alpha read, secret, for each member")
eq(snap.setAlpha.took, 3, "  and handed to SetAlpha, which took it")
-- A secret colour: said, never indexed or compared; the other members still read.
SECRET_COLOUR = true
WoW.secretBlocked = 0
local sc = S.snapshot("secret colour")
SECRET_COLOUR = false
eq(sc.alpha["colour secret"], 1, "a secret colour result: said so")
eq(sc.alpha.secret, 2, "  the other members still read")
eq(WoW.secretBlocked or 0, 0, "  the secret never touched (no GetRGBA on it)")
eq(#POINTS, 2, "  the colour curve made once, two points")
eq(POINTS[1][1], 0, "  alpha 0 at fraction 0")
check(POINTS[2][1] > 0 and POINTS[2][1] < 0.1, "  alpha 1 just above")
eq(POINTS[1][2].a, 0, "  the first point transparent (CreateColor's alpha)")
eq(POINTS[2][2].a, 1, "  the second opaque")
check(CURVED[1] ~= nil and CURVED[1].AddPoint ~= nil, "  UnitPowerPercent given the colour curve")

-- M5: a healer the owner targets, read whole; none targeted, said.
local ok0, d0 = S.healer("test")
check(not ok0 and d0 == "no target", "no target: no healer read")
HAS_TARGET = true
local okH = S.healer("out of combat")
local h = PartoutProbeDB.soir.healers[#PartoutProbeDB.soir.healers]
check(okH and h.class == "PRIEST" and h.role == "DAMAGER", "a healer's class and role kept together")
check(h.alpha == "secret" and h.set == "took" and h.inRaid == "true", "  with its alpha path and its raid membership")
check(h.name == nil and h.unit == nil, "  no name, no unit saved")
HAS_TARGET = false
eq(snap.ready.waiting, 1, "  one member waiting")
eq(snap.aurasSecretValue, false, "  ShouldAurasBeSecret's answer kept")
eq(snap.walks[1].unit, "player", "  the player's auras walked")
eq(snap.walks[2].unit, "raid2", "  and the first other member's (never the player's own raidN)")
eq(snap.walks[2].plain, 1, "  one plain aura there")
local rc = lastKind("READY_CHECK")
check(not tostring(rc.detail):find("Invented Leader", 1, true), "  the initiator's name never kept")

-- M11: Judgement of Wisdom on boss1, by id; a throwing read said.
check(snap.walks[3].unit == "boss1" and snap.walks[3].jow, "JoW identified on boss1 by its id")
AURAS.boss1 = { { spellId = WoW.MarkSecret(20186.5, "id") } }
local w = S.walk("boss1", "HARMFUL")
check(not w.jow and w.jowSecret == 1, "  a secret spell id: not identified, counted")
THROW.boss1 = true
w = S.walk("boss1", "HARMFUL")
check(w.raised and not w.jow, "  a throwing read: raised, never a guess")
THROW.boss1 = nil

-- M8, M10: one RAID test message at 10 s into an encounter.
WoW.fire("ENCOUNTER_START", 611, "Invented Boss", 9, 40)
WoW.advance(5.1)
eq(PartoutProbeDB.soir.snaps[#PartoutProbeDB.soir.snaps].label, "encounter +5 s", "a snapshot 5 s into the encounter")
WoW.advance(5)
eq(#SENT, 1, "one message 10 s in")
eq(SENT[1][1], "ParsePartoutT", "  on the test prefix")
eq(SENT[1][3], "RAID", "  on RAID")
eq(SENT[1][2], "RS boss 611 1 " .. S.tag(), "  naming the encounter, with this session's tag")
check(S.tag():match("^%d+$"), "  the tag a number")
WoW.fire("ENCOUNTER_END", 611, "Invented Boss", 9, 40, 1)
WoW.fire("ENCOUNTER_START", 612, "Invented Boss", 9, 40)
WoW.advance(3)
WoW.fire("ENCOUNTER_END", 612, "Invented Boss", 9, 40, 0)
WoW.advance(10)
eq(#SENT, 1, "an encounter ended before 10 s sends nothing")
-- The echo of our own (NodeRadar: RAID echoes) told apart from the peer's.
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", SENT[1][2], "RAID", "Invented Name")
local got = PartoutProbeDB.soir.received[#PartoutProbeDB.soir.received]
check(got and got.from == "self", "our own message's echo: from self")
local otherTag = S.tag() == "100000" and "100001" or "100000"
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "RS boss 611 4 " .. otherTag, "RAID", "Invented Name")
got = PartoutProbeDB.soir.received[#PartoutProbeDB.soir.received]
check(got and got.id == "611" and got.n == 4 and got.channel == '"RAID"', "a received one recorded, with its channel")
eq(got.from, "peer", "  another session's tag: from the peer")
check(got.tag == nil, "  the tag itself never saved")
WoW.fire("CHAT_MSG_ADDON", "OtherPrefix", "RS boss 1 1 " .. otherTag, "RAID", "Invented Name")
eq(#PartoutProbeDB.soir.received, 2, "  another prefix ignored")

-- M9: deaths as transitions, in combat only; a player's UNIT_DIED, not a creature's.
WoW.combat = true
WoW.advance(1.1); WoW.step(1.1)
DEAD.raid2 = true
WoW.step(1.1)
check(lastKind("DEATH") and lastKind("DEATH").detail:find("alive %-> dead"), "a member's death seen by the poll")
DEAD.raid2 = nil
WoW.step(1.1)
check(lastKind("DEATH").detail:find("dead %-> alive"), "  and the return")
local before = #PartoutProbeDB.soir.log
WoW.fire("UNIT_DIED", "Creature-0-1-2-3-4-5")
eq(#PartoutProbeDB.soir.log, before, "a creature's death not recorded")
WoW.fire("UNIT_DIED", "Player-1-0000ABCD")
eq(lastKind("UNIT_DIED").detail, "a Player GUID", "  a player's: its kind only")
WoW.fire("INCOMING_RESURRECT_CHANGED", "raid2")
check(lastKind("INCOMING_RESURRECT_CHANGED").detail:find("incoming true", 1, true), "an incoming resurrection read")
WoW.combat = false
local deaths = 0
for _, e in ipairs(PartoutProbeDB.soir.log) do if e.kind == "DEATH" then deaths = deaths + 1 end end
DEAD.raid3 = true
WoW.step(1.1); WoW.step(1.1)
DEAD.raid3 = nil
WoW.step(1.1)
local after = 0
for _, e in ipairs(PartoutProbeDB.soir.log) do if e.kind == "DEATH" then after = after + 1 end end
eq(after, deaths, "out of combat: no poll, no transition")

-- M12: loot by shape.
WoW.fire("LOOT_OPENED")
local l = lastKind("LOOT_OPENED")
check(l.detail:find("link string/source Creature", 1, true), "loot: the link's shape, the source's GUID kind")
check(l.detail:find("loot method 3", 1, true), "  the loot method")

-- Never a name, a GUID or a link, anywhere.
local all = {}
for _, e in ipairs(PartoutProbeDB.soir.log) do all[#all + 1] = tostring(e.detail) end
local text = table.concat(all, "\n") .. table.concat(PartoutProbeDB.log or {}, "\n")
check(not text:find("Invented Name", 1, true) and not text:find("Invented Leader", 1, true), "no player name logged")
check(not text:find("0000ABCD", 1, true) and not text:find("Hitem:", 1, true), "no GUID or link logged")
check(not text:find(S.tag(), 1, true), "the session's tag never logged")

-- The procedure: arms on its first step; each wait counts only its own.
S.arm(false)
do
    local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
    local Driver = dofile(root .. "/testing/StepsDriver.lua")
    local d = Driver.new({ advance = WoW.advance })
    d:Start(ForeverProbe.modules.PartoutProbe, "raidsoir")
    check(S.armed(), "raidsoir: armed on its first step")
    d:Press("Next")
    eq(d:At(), 2, "  the healer's read out of combat")
    HAS_TARGET = true
    d:Press("Read healer")
    HAS_TARGET = false
    check(tostring(d:Result(2).detail):find("out of combat: in raid true, role DAMAGER, class PRIEST", 1, true), "  a known healer's read")
    WoW.fire("READY_CHECK_FINISHED", false)              -- the last record before the next step... is this one's? no:
    d:Press("Back"); d:Press("Skip")                     -- the wait entered again after it
    d:Advance(1)
    eq(d:At(), 3, "  a finish just before the step doesn't end its wait")
    WoW.fire("ENCOUNTER_START", 600, "Invented Boss", 9, 40)   -- a pull during this step
    WoW.fire("ENCOUNTER_END", 600, "Invented Boss", 9, 40, 0)
    WoW.fire("READY_CHECK", "Invented Leader", 30)
    WoW.fire("READY_CHECK_FINISHED", false)
    d:Advance(1)
    eq(d:At(), 4, "  its finish does")
    d:Advance(1)
    eq(d:At(), 4, "  the pull during the step before isn't this step's start")
    WoW.fire("ENCOUNTER_START", 613, "Invented Boss", 9, 40)
    d:Advance(1)
    eq(d:At(), 5, "  the encounter's start")
    d:Press("Read")
    check(tostring(d:Result(5).detail):find("auras walks", 1, true), "  Read takes a snapshot")
    eq(d:At(), 6, "  then the healer in combat")
    WoW.fire("ENCOUNTER_END", 613, "Invented Boss", 9, 40, 1)   -- a short fight: over during the reads
    d:Press("Read healer")
    eq(d:At(), 7, "  then the end's wait")
    d:Advance(1)
    eq(d:At(), 8, "  an end during the Read steps counts (the baseline is the pull's step)")
end
do
    -- An earlier fight's end never counts for the end's wait.
    local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
    local Driver = dofile(root .. "/testing/StepsDriver.lua")
    local d = Driver.new({ advance = WoW.advance })
    d:Start(ForeverProbe.modules.PartoutProbe, "raidsoir")
    d:Press("Next"); d:Press("Skip")
    WoW.fire("READY_CHECK_FINISHED", false)
    d:Advance(1)
    WoW.fire("ENCOUNTER_END", 614, "Invented Boss", 9, 40, 0)  -- before the pull's step
    WoW.fire("ENCOUNTER_START", 615, "Invented Boss", 9, 40)
    d:Advance(1)
    eq(d:At(), 5, "a new start")
    d:Press("Read"); d:Press("Skip")
    d:Advance(1)
    eq(d:At(), 7, "  ENCOUNTER_END of an earlier fight doesn't count")
    WoW.fire("ENCOUNTER_END", 615, "Invented Boss", 9, 40, 1)
    d:Advance(1)
    eq(d:At(), 8, "  this one's does")
end

eq(#POINTS, 2, "the colour curve is made once for the session")

-- A step counts only records after its start's number, never the one at it.
S.arm(true)
WoW.fire("READY_CHECK_FINISHED", false)
local mark = S.current() - 1                             -- the finish's number (its snapshot follows)
eq(PartoutProbeDB.soir.log[#PartoutProbeDB.soir.log - 1].kind, "READY_CHECK_FINISHED", "  (the finish, then its snapshot)")
check(S.since(mark, "READY_CHECK_FINISHED") == nil, "since: the record at the start's number isn't the step's")
check(S.since(mark - 1, "READY_CHECK_FINISHED") ~= nil, "  one after it is")

done("test_probe_soir")
