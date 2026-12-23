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
ZONE = { inside = true, kind = "raid" }
INSIDE_SECRET = false
IsInInstance = function()
    if INSIDE_SECRET then return WoW.MarkSecret(0.4375, "inside"), "raid" end
    return ZONE.inside, ZONE.kind
end
GetInstanceInfo = function() return "Invented Keep", "raid", 9, "Normal", 40, 0, false, 409 end
UnitAffectingCombat = function() return false end
local SENT, RESULT = {}, 0
-- The sends of one kind: boss, kill, wipe or end.
local function sentOf(when)
    local n = 0
    for _, m in ipairs(SENT) do if m[2]:find("^RS " .. when .. " ") then n = n + 1 end end
    return n
end
C_ChatInfo.SendAddonMessage = function(prefix, text, channel)
    if prefix == "ParsePartoutT" then SENT[#SENT + 1] = { prefix, text, channel }; return RESULT end   -- the addon's own hello aside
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
eq(sentOf("boss"), 1, "an encounter ended before 10 s sends nothing during it")
-- Between pulls: one message 5 s after an end, unless a new pull comes first.
eq(sentOf("kill"), 0, "  a pull right after a kill: the kill's message cancelled")
eq(sentOf("wipe"), 1, "5 s after a wipe: one message")
eq(SENT[2][2], "RS wipe 612 2 " .. S.tag(), "  saying so, with its encounter")
eq(SENT[2][3], "RAID", "  on RAID")
local function lastSend() local l = PartoutProbeDB.soir.sends; return l[#l] end
eq(lastSend().when .. " " .. lastSend().n .. " " .. lastSend().result .. " " .. lastSend().lockdown, "wipe 2 0 false",
    "  kept with its result and the lockdown")
WoW.fire("ENCOUNTER_END", 613, "Invented Boss", 9, 40, 1)
WoW.advance(4)
eq(sentOf("kill"), 0, "4 s after a kill: not yet")
WoW.lockdown, RESULT = true, 11
WoW.advance(1.1)
WoW.lockdown, RESULT = false, 0
eq(sentOf("kill"), 1, "5 s after a kill: one message, locked down or not")
eq(lastSend().result .. " " .. lastSend().lockdown, "11 true", "  the refusal and the lockdown kept")
eq(lastSend().where, "raid", "  sent in the raid: said so")
-- Zoned out before the 5 s: sent, but never taken for an in-raid answer.
WoW.fire("ENCOUNTER_END", 616, "Invented Boss", 9, 40, 0)
ZONE.inside, ZONE.kind = false, "none"
WoW.advance(5.1)
eq(lastSend().id .. " " .. lastSend().where, "616 world", "a wipe's message sent after leaving: outside, where it was sent")
check(lastKind("SENT").detail:find("616 %d+, in world,"), "  and logged so")
ZONE.inside, ZONE.kind = true, "raid"
WoW.fire("ENCOUNTER_END", 614, "Invented Boss", 9, 40, WoW.Secret("success"))
WoW.advance(6)
eq(sentOf("end"), 1, "a secret result: sent as an end")
WoW.fire("ENCOUNTER_END", 615, "Invented Boss", 9, 40, 1)
WoW.advance(1)
S.arm(false); S.arm(true)
WoW.advance(6)
eq(sentOf("kill"), 1, "a disarm cancels it")
-- The echo of our own (NodeRadar: RAID echoes) told apart from the peer's.
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", SENT[1][2], "RAID", "Invented Name")
local got = PartoutProbeDB.soir.received[#PartoutProbeDB.soir.received]
check(got and got.from == "self", "our own message's echo: from self")
local otherTag = S.tag() == "100000" and "100001" or "100000"
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "RS boss 611 4 " .. otherTag, "RAID", "Invented Name")
got = PartoutProbeDB.soir.received[#PartoutProbeDB.soir.received]
check(got and got.id == "611" and got.n == 4 and got.channel == '"RAID"', "a received one recorded, with its channel")
eq(got.from, "peer", "  another session's tag: from the peer")
eq(got.when, "boss", "  and when it was sent")
check(got.tag == nil, "  the tag itself never saved")
WoW.fire("CHAT_MSG_ADDON", "OtherPrefix", "RS boss 1 1 " .. otherTag, "RAID", "Invented Name")
eq(#PartoutProbeDB.soir.received, 2, "  another prefix ignored")
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "RS kill 613 5 " .. otherTag, "RAID", "Invented Name")
got = PartoutProbeDB.soir.received[#PartoutProbeDB.soir.received]
eq(got.when .. " " .. got.id .. " " .. got.n .. " " .. got.from, "kill 613 5 peer", "the peer's message after a kill recorded")
eq(got.where, "raid", "  heard in the raid: said so")
ZONE.inside, ZONE.kind = false, "none"
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "RS wipe 616 6 " .. otherTag, "RAID", "Invented Name")
eq(PartoutProbeDB.soir.received[#PartoutProbeDB.soir.received].where, "world", "  one heard after leaving: outside")
ZONE.inside, ZONE.kind = true, "raid"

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

-- The class, power type and alpha path counted together, per member.
S.arm(true)
local cs = S.snapshot("class test")
eq(cs.byClass["WARRIOR power 0 alpha secret set took"], 3, "each member's class, power type, alpha and SetAlpha's result counted together")

-- An encounter: a snapshot 5 s in, then every 30 s until its end.
local function snapsLabelled(prefix)
    local n = 0
    for _, s in ipairs(PartoutProbeDB.soir.snaps) do if s.label:find(prefix, 1, true) == 1 then n = n + 1 end end
    return n
end
local before30 = snapsLabelled("encounter +")
WoW.fire("ENCOUNTER_START", 620, "Invented Boss", 9, 40)
for _ = 1, 31 do WoW.step(1.01) end
check(snapsLabelled("encounter +30 s") >= 1 or snapsLabelled("encounter +31 s") >= 1, "30 s into an encounter: a snapshot")
for _ = 1, 30 do WoW.step(1.01) end
eq(snapsLabelled("encounter +") - before30, 3, "  5 s, 30 s and 60 s in: three")
WoW.fire("ENCOUNTER_END", 620, "Invented Boss", 9, 40, 1)
for _ = 1, 40 do WoW.step(1.01) end
eq(snapsLabelled("encounter +") - before30, 3, "  none after its end")
local sentBefore = sentOf("boss")
WoW.fire("ENCOUNTER_START", 621, "Invented Boss", 9, 40)
WoW.step(1)
S.arm(false)
WoW.fire("ENCOUNTER_END", 621, "Invented Boss", 9, 40, 0)   -- unseen, disarmed
S.arm(true)
for _ = 1, 40 do WoW.step(1.01) end
eq(snapsLabelled("encounter +") - before30, 3, "a disarm ends its encounter: no snapshot after a re-arm")
eq(sentOf("boss"), sentBefore, "  nor its RAID message")

-- #256: the end's list of boss units, in each shape it could come. The end
-- itself is logged first, whatever the list does.
local function lastEnd() local l = PartoutProbeDB.soir.ends; return l[#l] end
local HOLDS = false
issecrettable = function() return HOLDS end
local function boss(id, name, hp) return { creatureID = id, creatureName = name, remainingHealthPercent = hp } end
WoW.secretBlocked = 0

WoW.fire("ENCOUNTER_END", 630, "Invented Boss", 9, 40, 0)
eq(lastEnd().shape, "absent", "no sixth argument: absent")
eq(lastEnd().argc, 5, "  five counted")
WoW.fire("ENCOUNTER_END", 631, "Invented Boss", 9, 40, 0, nil)
eq(lastEnd().shape, "nil", "a nil sixth argument: nil, not absent")
WoW.fire("ENCOUNTER_END", 632, "Invented Boss", 9, 40, 0, WoW.Secret("status"))
eq(lastEnd().shape, "secret", "a secret list: said")
eq(lastEnd().units, nil, "  never indexed")
eq(WoW.secretBlocked or 0, 0, "  nor touched")

WoW.fire("ENCOUNTER_END", 633, "Invented Council", 9, 40, 0, { boss(90001, "Invented One", 23.5), boss(90002, "Invented Two", 0) })
local e = lastEnd()
eq(e.encounter .. " " .. e.success, "633 0", "a plain list: the encounter and its result")
eq(e.shape .. " " .. e.count .. " " .. e.holdsSecret, "table 2 false", "  its shape, size and secrecy")
eq(#e.units, 2, "  each boss unit read")
eq(e.units[1].creatureID, 90001, "  its NPC id")
eq(e.units[1].creatureName, "Invented One", "  its name")
eq(e.units[1].remainingHealthPercent, 23.5, "  its health left")
eq(e.units[2].remainingHealthPercent, 0, "  a dead one's zero kept")
check(lastKind("UNITS").detail:find("creatureID 90001, creatureName Invented One, remainingHealthPercent 23.5", 1, true), "  and logged")

HOLDS = true
WoW.fire("ENCOUNTER_END", 634, "Invented Boss", 9, 40, 1,
    { boss(WoW.Secret("id"), WoW.Secret("name"), WoW.Secret("hp")), WoW.Secret("entry"), boss(90003, "Invented Three", WoW.Secret("hp3")) })
HOLDS = false
e = lastEnd()
eq(e.holdsSecret, "true", "a list holding secrets: said")
eq(e.units[1].shapes.creatureID .. " " .. e.units[1].shapes.creatureName .. " " .. e.units[1].shapes.remainingHealthPercent,
    "secret secret secret", "  each secret field by its shape")
check(e.units[1].creatureID == nil and e.units[1].creatureName == nil and e.units[1].remainingHealthPercent == nil, "  its value never saved")
eq(e.units[2].shape, "secret", "  a secret entry said, the next still read")
eq(e.units[3].creatureID, 90003, "  a plain field beside a secret one kept")
eq(e.units[3].shapes.remainingHealthPercent, "secret", "  the secret one said")
eq(WoW.secretBlocked or 0, 0, "  no secret touched")

WoW.fire("ENCOUNTER_END", 635, "Invented Boss", 9, 40, 1, {})
eq(lastEnd().count .. " " .. #lastEnd().units .. "|" .. lastEnd().keys, "0 0|", "an empty list: empty")
WoW.fire("ENCOUNTER_END", 636, "Invented Boss", 9, 40, 1, { { other = 1, npc = 2 } })
eq(lastEnd().units[1].keys, "npc other", "undocumented fields: their names kept")
WoW.fire("ENCOUNTER_END", 637, "Invented Boss", 9, 40, 1, setmetatable({}, { __index = function() error("no access") end }))
eq(lastEnd().units[1].shape, "raised", "a list that raises: said")
eq(lastKind("ENCOUNTER_END").detail:match("^%d+"), "637", "  the end itself recorded all the same")
for i = 1, 45 do WoW.fire("ENCOUNTER_END", 700 + i, "Invented Boss", 9, 40, 0) end
for i = 1, 81 do WoW.fire("ENCOUNTER_END", 745, "Invented Boss", 9, 40, 0); WoW.advance(5.1) end
eq(#PartoutProbeDB.soir.sends, 80, "80 sends kept")
eq(#PartoutProbeDB.soir.ends, 40, "40 ends kept")
eq(lastEnd().encounter, "745", "  the newest ones")
S.report()
S.arm(false)
WoW.fire("ENCOUNTER_END", 799, "Invented Boss", 9, 40, 0, { boss(1, "x", 1) })
eq(lastEnd().encounter, "745", "disarmed: no end recorded")
S.arm(true)

-- The healer command: the target read whole.
HAS_TARGET = true
SlashCmdList.FOREVERPROBE("partout soir healer")
HAS_TARGET = false
check(PartoutProbeDB.soir.healers[#PartoutProbeDB.soir.healers].label:find("command", 1, true), "/fp partout soir healer reads the target")

-- The prompt: a raid instance entered unarmed opens raidsoir; a dungeon never.
local function active() return ForeverProbeDB.steps and ForeverProbeDB.steps.active end
local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
local Driver = dofile(root .. "/testing/StepsDriver.lua")
local d = Driver.new({ advance = WoW.advance })
S.arm(false)
ZONE.kind = "raid"
WoW.fire("PLAYER_ENTERING_WORLD", true, false)
WoW.advance(1)
eq(active(), nil, "a raid entered: not asked during the loading screen's first seconds")
WoW.advance(2.5)
eq(active(), "PartoutProbe/raidsoir", "  then raidsoir asks")
d:Press("Arm")
check(S.armed(), "  Arm arms the watcher")
ZONE.inside = false; ZONE.kind = "none"
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
WoW.advance(4)
check(S.armed(), "the open world (a trip to repair) keeps it armed")
ZONE.inside = true; ZONE.kind = "raid"
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
WoW.advance(4)
check(active() ~= "PartoutProbe/raidsoir", "back in the raid, armed: not asked again")
ZONE.kind = "party"
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
WoW.advance(4)
check(not S.armed(), "a dungeon disarms")
check(active() ~= "PartoutProbe/raidsoir", "  and never asks")
ZONE.kind = "raid"
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
ZONE.inside = false; ZONE.kind = "none"
WoW.advance(4)
check(active() ~= "PartoutProbe/raidsoir", "left the raid within the 3 s: not asked")
ZONE.inside = true; ZONE.kind = "raid"
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
WoW.advance(2)
WoW.fire("PLAYER_ENTERING_WORLD", false, false)          -- a second entry 2 s later: asked from the newest
WoW.advance(1.5)
eq(active(), nil, "  the first entry's prompt is stale: not asked at its 3 s")
WoW.advance(2)
eq(active(), "PartoutProbe/raidsoir", "entered again unarmed: asked")
d:Press("Skip")
check(not S.armed(), "  Skip: not tonight, unarmed")
ForeverProbeDB.steps.active = "PartoutProbe/outils"       -- another procedure running
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
WoW.advance(4)
eq(active(), "PartoutProbe/outils", "another procedure running is never interrupted")
ForeverProbeDB.steps.active = nil
INSIDE_SECRET = true
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
WoW.advance(4)
INSIDE_SECRET = false
check(active() ~= "PartoutProbe/raidsoir", "a secret instance read: never asked")

-- The prompt open, then a dungeon before Arm: never armed there.
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
WoW.advance(4)
eq(active(), "PartoutProbe/raidsoir", "a raid's prompt open")
ZONE.kind = "party"
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
d:Press("Arm")
check(not S.armed(), "  Arm pressed in a dungeon: not armed")
local rec = ForeverProbeDB.steps.records["PartoutProbe/raidsoir"]
check(rec and tostring(rec.results[1] and rec.results[1].detail):find("not in a raid instance", 1, true), "  and says why")
ZONE.kind = "raid"

-- A ready check's starts and ends (M2b), kept apart from the log.
do
    S.arm(false)
    PartoutProbeDB.soir.checks = nil
    WoW.fire("READY_CHECK_FINISHED", true)
    eq(#(PartoutProbeDB.soir.checks or {}), 0, "unarmed: no check kept")
    S.arm(true)
    WoW.fire("READY_CHECK", "Invented Leader", 30)
    WoW.fire("READY_CHECK_FINISHED", true)
    WoW.fire("READY_CHECK", "Invented Leader", 35)
    WoW.fire("READY_CHECK_FINISHED", WoW.MarkSecret(0.3125, "preempted"))
    local out = {}
    for _, c in ipairs(PartoutProbeDB.soir.checks) do out[#out + 1] = c.what .. " " .. c.value end
    eq(table.concat(out, ", "), 'start 30, initiator "string", end true, start 35, initiator "string", end secret',
        "a check cut by another: each start and end, in order, the initiator by shape")
    check(type(PartoutProbeDB.soir.checks[1].at) == "number", "  timed")
    S.report()
    for _ = 1, 50 do WoW.fire("READY_CHECK_FINISHED", false) end
    eq(#PartoutProbeDB.soir.checks, 56, "  kept")
    for _ = 1, 50 do WoW.fire("READY_CHECK_FINISHED", false) end
    eq(#PartoutProbeDB.soir.checks, 80, "  the newest 80")
    S.arm(false)
end

eq(#POINTS, 2, "the colour curve is made once for the session")

done("test_probe_soir")
