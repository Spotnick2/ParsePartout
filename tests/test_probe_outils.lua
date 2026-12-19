-- PartoutProbe's outils procedure (Tools/PartoutProbe/Outils.lua, #206, M13):
-- the bar's secure buttons carry section 8.2's bindings, the visibility
-- driver is [@raid1,exists] (shown in combat, hidden when the raid goes),
-- Suivante advances once per left release out of combat and resets on a
-- right release, the permission reads stay secret-safe, nothing is logged
-- by name. Runs locally only (ForeverProbe is private; CI skips it).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local RAID = { in1 = true, mark = nil, target = true, leader = true }
UnitIsGroupLeader = function() return RAID.leader end
WoW.CONDITIONS.exists = function(_, unit) return unit == "raid1" and RAID.in1 end
UnitExists = function(unit) return unit == "target" and RAID.target end
GetRaidTargetIndex = function() return RAID.mark end
IsInRaid = function() return RAID.in1 end
IsEveryoneAssistant = function() return false end
IsInInstance = function() return false, "none" end
GetInstanceInfo = function() return "Invented Town", "none", 0, "", 0, 0, false, 0 end
UnitAffectingCombat = function() return false end
local CALLS = {}
local REFUSE = false
C_PartyInfo.DoReadyCheck = function()
    CALLS[#CALLS + 1] = "ready"
    -- The client's refusal comes inside the call, before the step moves on.
    if REFUSE then WoW.fire("UI_ERROR_MESSAGE", 50, "You are not the raid leader.") end
end
C_PartyInfo.DoCountdown = function(n) CALLS[#CALLS + 1] = n; return true end

loadAddon()
local FP = loadForeverProbe()
local P = loadPartoutProbe()
newChat()
local O = P.outils
check(O ~= nil, "Outils.lua loads with the probe (its TOC line)")

-- Section 8.2's bindings, as the attributes resolve them.
local function attr(b, k) return b:GetAttribute(k) end
eq(attr(O.skull, "*type1"), "raidtarget", "a mark: *type1 raidtarget")
eq(attr(O.skull, "action"), "set", "  action set (never a toggle)")
eq(attr(O.skull, "shift-action1"), "clear", "  shift-action1 clear")
eq(attr(O.skull, "marker"), 8, "  its marker")
eq(attr(O.skull, "type"), nil, "  no bare type (it would act on every button)")
eq(attr(O.clear, "action1"), "clear", "Effacer: left clears")
eq(attr(O.clear, "action2"), "clear-all", "  right clears every mark")
eq(attr(O.nextB, "type2"), nil, "Suivante: no type2")
eq(attr(O.nextB, "action1"), "set", "  action1 set")
for _, b in ipairs({ O.skull, O.cross, O.clear, O.nextB }) do
    eq(attr(b, "useOnKeyDown"), false, "  useOnKeyDown false on " .. b.text:GetText())
end

-- A right click on a mark button and on Suivante runs no secure action.
WoW.secureActions = {}
O.skull:Click("RightButton", false)
O.nextB:Click("RightButton", false)
eq(#WoW.secureActions, 0, "a right click on a mark or on Suivante does nothing secure")
O.skull:Click("LeftButton", true)
eq(#WoW.secureActions, 0, "the down edge does nothing (useOnKeyDown false)")
O.skull:Click("LeftButton", false)
eq(#WoW.secureActions, 1, "the release acts, once")
eq(WoW.secureActions[1].type, "raidtarget", "  as raidtarget")

-- Hidden until armed; the driver shows it in a raid.
check(not O.bar:IsShown(), "the bar is hidden before the procedure")
local ok = O.arm()
check(ok, "armed out of combat")
eq(WoW.stateDrivers[O.bar]["state-visibility"], "[@raid1,exists] show; hide", "the driver: a unit test, never [group:raid]")
check(O.bar:IsShown(), "  shown in a raid")

-- Suivante: once per left release, out of combat, with a target.
eq(O.cursor(), 1, "Suivante starts on skull")
O.nextB:Click("LeftButton", true)
eq(O.cursor(), 1, "  the down edge doesn't advance")
O.nextB:Click("LeftButton", false)
eq(O.cursor(), 2, "  the release advances")
eq(attr(O.nextB, "marker"), 7, "  the marker follows (cross)")
O.nextB:Click("LeftButton", false); O.nextB:Click("LeftButton", false); O.nextB:Click("LeftButton", false)
eq(O.cursor(), 4, "  stays on the order's last")
RAID.target = false
O.nextB:Click("RightButton", false)
eq(O.cursor(), 1, "a right release resets, with no target too")
O.nextB:Click("LeftButton", false)
eq(O.cursor(), 1, "  no target: no advance")
RAID.target = true

-- In combat: the bar stays (the driver), SetAlpha recorded, no advance.
WoW.combat = true
WoW.fire("PLAYER_REGEN_DISABLED")
WoW.step(0.6)
check(O.bar:IsShown(), "in combat the bar stays shown")
local function lastKind(kind)
    local l = PartoutProbeDB.outils.log
    for i = #l, 1, -1 do if l[i].kind == kind then return l[i] end end
end
check(lastKind("ALPHA") and lastKind("ALPHA").took, "  SetAlpha on it in combat recorded as taken")
local b = lastKind("BAR")
check(b and b.shown and b.label == "combat +0.5 s", "  the bar read half a second in")
O.nextB:Click("LeftButton", false)
eq(O.cursor(), 1, "  Suivante doesn't advance in combat")
check(lastKind("HELD").detail:find("in combat", 1, true), "  and says so")
check(not O.disarm(), "  disarm waits out of combat")

-- Removed from the raid in combat: the driver hides it.
RAID.in1 = false
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.step(0.3)
check(not O.bar:IsShown(), "removed from the raid in combat: hidden")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.step(0.3)
eq(O.bar:GetAlpha(), 1, "combat ended: alpha back")
RAID.in1 = true
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.step(0.3)
check(O.bar:IsShown(), "back in a raid: shown again")

-- Permission reads: a secret one is said, never compared.
-- A unique value: MarkSecret marks the value itself, everywhere.
UnitIsGroupAssistant = function() return WoW.MarkSecret(0.375, "assistant") end
local p = O.perm("test")
eq(p.assistant, "secret", "a secret permission read is said secret")
eq(p.everyone, "false", "  a plain one as it is")

-- A countdown's timeRemaining (the second argument at 71542: initiatedBy,
-- timeRemaining, totalTime), secret or not; nothing by name.
WoW.fire("START_PLAYER_COUNTDOWN", "Player-1-0000ABCD", WoW.MarkSecret(9.5, "remaining"), 10, true, "Invented Name")
local s = lastKind("START_PLAYER_COUNTDOWN")
check(s.secret, "a secret timeRemaining is recorded as secret")
WoW.fire("START_PLAYER_COUNTDOWN", "Player-1-0000ABCD", 9, WoW.MarkSecret(10.25, "total"), true, "Invented Name")
s = lastKind("START_PLAYER_COUNTDOWN")
check(not s.secret and s.detail:find("timeRemaining 9", 1, true), "  a secret totalTime isn't a secret timeRemaining")
WoW.fire("UI_ERROR_MESSAGE", 50, "You are not the raid leader.")
check(lastKind("UI_ERROR_MESSAGE").detail:find("not the raid leader", 1, true), "the client's message recorded")
local all = {}
for _, e in ipairs(PartoutProbeDB.outils.log) do all[#all + 1] = tostring(e.detail) end
local text = table.concat(all, "\n") .. table.concat(PartoutProbeDB.log or {}, "\n")
check(not text:find("Invented Name", 1, true) and not text:find("0000ABCD", 1, true), "no name or GUID logged")

check(O.disarm(), "disarmed out of combat")
check(not O.bar:IsShown() and WoW.stateDrivers[O.bar]["state-visibility"] == nil, "  the bar hidden, its driver gone")

-- The procedure: the in-combat step passes only when the driver kept the bar.
do
    local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
    local Driver = dofile(root .. "/testing/StepsDriver.lua")
    local d = Driver.new({ advance = WoW.advance })
    d:Start(ForeverProbe.modules.PartoutProbe, "outils")
    d:Press("Next")
    eq(d:Result(2).status, "done", "outils: the bar armed on arrival")
    check(O.bar:IsShown(), "  shown")
    d:Press("Yes")
    RAID.mark = nil
    eq(d:At(), 4, "the first mark step")
    O.skull:Click("LeftButton", false)
    RAID.mark = WoW.MarkSecret(8, "mark")
    WoW.fire("RAID_TARGET_UPDATE")
    d:Advance(1)
    eq(d:Result(4).check, "PASS", "  a mark update, nothing blocked: passes")
    check(tostring(d:Result(4).checkDetail):find("target's mark secret", 1, true), "  the readback's shape said")
    d:Press("Next")
    eq(d:Result(5).check, "PASS", "  the same mark again: no update, passes (the update of the step before, same frame, isn't its)")

    -- Suivante: three left clicks, both edges, a mark each.
    while d:At() < 13 do d:Press("Skip") end
    O.nextB:Click("LeftButton", false)                   -- an earlier visit's click
    d:Press("Back"); d:Press("Skip")                     -- entered again: its when starts it anew
    eq(O.cursor(), 1, "Suivante: entering the step puts the order back on skull")
    for _ = 1, 2 do
        O.nextB:Click("LeftButton", true); O.nextB:Click("LeftButton", false)
        WoW.fire("RAID_TARGET_UPDATE")
    end
    d:Press("Next")
    eq(d:Result(13).check, "FAIL", "  two clicks of three: fails (the earlier visit's click isn't counted)")
    d:Press("Back")
    O.nextB:Click("LeftButton", true); O.nextB:Click("LeftButton", false)
    WoW.fire("RAID_TARGET_UPDATE")
    d:Press("Next")
    eq(d:Result(13).check, "PASS", "  the third: three releases, three marks, the cursor on the 4th, passes")
    check(tostring(d:Result(13).checkDetail):find("3 up, 3 down", 1, true), "  both edges counted apart")
    d:Press("Back")
    O.nextB:Click("LeftButton", false)                   -- a fourth: the cursor stays on the last
    d:Press("Next")
    eq(d:Result(13).check, "FAIL", "  a fourth click: four releases, not one per mark, fails")
    d:Press("Yes")
    RAID.target = false
    O.nextB:Click("RightButton", false)
    RAID.target = true
    d:Press("Next")
    eq(d:Result(15).check, "PASS", "a right release on no target: reset, no mark, passes")

    -- In combat: the step needs the bar still shown and Suivante held.
    WoW.combat = true
    WoW.fire("PLAYER_REGEN_DISABLED")
    WoW.step(0.6)
    O.nextB:Click("LeftButton", false)
    RAID.in1 = false                                     -- as [group:raid] would: hidden at the pull
    WoW.step(0.3)
    WoW.fire("PLAYER_REGEN_DISABLED")
    WoW.step(0.6)
    d:Press("Next")
    eq(d:Result(16).check, "FAIL", "in combat with the bar hidden: fails")
    d:Press("Back")
    RAID.in1 = true
    WoW.step(0.3)
    WoW.fire("PLAYER_REGEN_DISABLED")
    WoW.step(0.6)
    d:Press("Next")
    eq(d:Result(16).check, "PASS", "in combat: shown, held, nothing blocked: passes")
    d:Press("Yes")
    WoW.combat = false
    WoW.fire("PLAYER_REGEN_ENABLED")
    d:Advance(1)
    eq(d:Result(18).status, "done", "the end of combat ends its wait")

    -- The countdown's natural end: watched after the click, a start required.
    d:Press("Next")
    eq(d:At(), 20, "the countdown's click")
    d:Press("Countdown 5")
    eq(CALLS[#CALLS], 5, "  DoCountdown(5) from the click")
    eq(d:At(), 21, "  then its watch")
    WoW.fire("START_PLAYER_COUNTDOWN", "Player-1-0000ABCD", 5, 5, true)   -- the server's answer, after the click
    d:Advance(5)
    eq(d:At(), 21, "  still watching at 5 s, no cancel yet")
    d:Advance(4)
    eq(d:Result(21).check, "PASS", "  8 s on: the start seen, passes")
    check(tostring(d:Result(21).checkDetail):find("starts 1 (want 1), cancels 0", 1, true), "  no cancel at a natural end, said")
    d:Press("Back"); d:Press("Back")
    d:Press("Countdown 5")
    WoW.fire("START_PLAYER_COUNTDOWN", "Player-1-0000ABCD", 5, 5, true)
    d:Advance(2)
    WoW.fire("CANCEL_PLAYER_COUNTDOWN", "Player-1-0000ABCD", false)
    d:Advance(1)
    eq(d:At(), 22, "  a cancel event ends the watch early")
    check(tostring(d:Result(21).checkDetail):find("cancels 1", 1, true), "  and is counted")
    d:Press("Back"); d:Press("Back")
    d:Press("Countdown 5")
    d:Advance(9)
    eq(d:Result(21).check, "FAIL", "  no start recorded: no cancel means nothing, fails")

    -- The leader hands over; only then a plain member.
    eq(d:At(), 22, "the handover")
    d:Press("Next")
    eq(d:Result(22).check, "FAIL", "  still leader: fails")
    d:Press("Back")
    RAID.leader = false
    d:Press("Next")
    eq(d:Result(22).check, "PASS", "  a plain member now: passes")

    -- A Run's answer is read by its question, after the server's reply.
    d:Press("Next")
    eq(d:At(), 24, "the member's ready check")
    d:Press("Ready check")
    eq(CALLS[#CALLS], "ready", "  DoReadyCheck from the click")
    WoW.fire("READY_CHECK", "Invented Leader", 30)
    d:Press("Yes")
    check(tostring(d:Result(25).checkDetail):find("1 ready checks", 1, true), "  the question's check sees the ready check after the click")
    d:Press("Back"); d:Press("Back")
    REFUSE = true
    d:Press("Ready check")
    REFUSE = false
    d:Press("No")
    check(tostring(d:Result(25).checkDetail):find("client message 50", 1, true), "  and a refusal raised inside the click")

    -- Cancelling another's countdown: the other client's start, before the click, counted.
    while d:At() < 34 do d:Press("Skip") end
    WoW.fire("START_PLAYER_COUNTDOWN", "Player-1-0000ABCD", 10, 10, true)
    d:Press("Cancel")
    eq(CALLS[#CALLS], 0, "  DoCountdown(0) from the click")
    WoW.fire("CANCEL_PLAYER_COUNTDOWN", "Player-1-0000ABCD", false)
    d:Press("Yes")
    check(tostring(d:Result(35).checkDetail):find("starts 1, cancels 1", 1, true), "the other's start and the cancel both counted")

    -- Everyone assistant and the demotion in combat: marks, ready check, countdown.
    while d:At() < 37 do d:Press("Skip") end
    eq(d:At(), 37, "the everyone-assistant walk follows")
    d:Press("Next")
    d:Press("Ready check")
    WoW.fire("READY_CHECK", "Invented Leader", 30)
    d:Press("Yes")
    check(tostring(d:Result(39).checkDetail):find("Everyone assistant, ready check", 1, true), "  everyone assistant: its ready check")
    d:Press("Countdown 10")
    eq(CALLS[#CALLS], 10, "  and its countdown")
    d:Press("Yes")
    check(tostring(d:Result(41).checkDetail):find("Everyone assistant, countdown", 1, true), "  read by its question")
    d:Press("Next")
    eq(d:At(), 43, "the demotion in combat: a mark")
    O.clear:Click("RightButton", false)                  -- a stray clear-all in the set step: not the next step's
    d:Press("Next")
    eq(d:At(), 44, "  then clear-all, its own step")
    d:Press("Next")
    eq(d:Result(44).check, "FAIL", "  no right release on Effacer: fails")
    d:Press("Back")
    O.clear:Click("RightButton", true)
    O.clear:Click("RightButton", false)
    WoW.fire("UI_ERROR_MESSAGE", 50, "You are not the raid leader.")
    d:Press("Next")
    eq(d:Result(44).check, "PASS", "  one right release on Effacer: passes")
    local cd = tostring(d:Result(44).checkDetail)
    check(cd:find("demoted in combat, clear-all", 1, true) and cd:find("client message 50", 1, true)
        and cd:find("right releases 1 (want 1)", 1, true), "  the refusal and the release recorded")
    d:Press("Yes")
    eq(d:At(), 46, "then its ready check and countdown")
    d:Press("Ready check")
    d:Press("Yes")
    check(tostring(d:Result(47).checkDetail):find("Demoted in combat, ready check", 1, true), "  demoted in combat: its ready check")
    d:Press("Countdown 10")
    d:Press("Yes")
    check(tostring(d:Result(49).checkDetail):find("Demoted in combat, countdown", 1, true), "  and its countdown")

    -- Removed from the raid in combat: hidden; invited back: shown.
    while d:At() < 51 do d:Press("Skip") end
    WoW.combat = true
    WoW.fire("PLAYER_REGEN_DISABLED")
    WoW.step(0.3)
    d:Press("Next")
    eq(d:Result(51).check, "FAIL", "in combat, still in the raid: the bar shown, fails")
    d:Press("Back")
    RAID.in1 = false
    WoW.fire("GROUP_ROSTER_UPDATE")
    WoW.step(0.3)
    d:Press("Next")
    eq(d:Result(51).check, "PASS", "removed in combat: the driver hid the bar, passes")
    WoW.combat = false
    WoW.fire("PLAYER_REGEN_ENABLED")
    d:Advance(1)
    d:Press("Next")
    eq(d:Result(53).check, "FAIL", "  not back in the raid yet: fails")
    d:Press("Back")
    RAID.in1 = true
    WoW.fire("GROUP_ROSTER_UPDATE")
    WoW.step(0.3)
    d:Press("Next")
    eq(d:Result(53).check, "PASS", "  invited back: shown again (an early Next kept the bar), passes")
    check(O.bar:IsShown(), "the last step shown: the bar still there")
    d:Press("Back")
    check(O.bar:IsShown(), "  a Back from it keeps the bar")
    d:Press("Next")
    d:Press("Skip")
    check(not O.bar:IsShown() and WoW.stateDrivers[O.bar]["state-visibility"] == nil, "  leaving it takes the bar and its driver away")
end

done("test_probe_outils")
