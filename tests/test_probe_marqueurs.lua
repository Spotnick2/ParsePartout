-- PartoutProbe's marqueurs procedure (Tools/PartoutProbe/Marqueurs.lua, #241,
-- #242, M15): the borrowed key clicks the probe's secure button (a /tm macro
-- on the mouseover else the target, its "!" form, the raidtarget action on
-- the mouseover), set and released out of combat only; « Sol » shows the
-- full-screen layer whose click runs /wm [@cursor] <n>; « Effacer » runs
-- /cwm all; the steps pass on what was recorded. Runs locally only
-- (ForeverProbe is private; CI skips it).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

-- WowTestKit #157: the global override-binding functions, into the
-- WoW.overrideBindings WoW.pressKey clicks; protected in combat.
function SetOverrideBindingClick(owner, priority, key, name, button)
    if WoW.combat then table.insert(WoW.blocked, "SetOverrideBindingClick") return end
    WoW.overrideBindings[key] = { owner = owner, name = name, button = button, priority = priority }
end
function ClearOverrideBindings(owner)
    if WoW.combat then table.insert(WoW.blocked, "ClearOverrideBindings") return end
    for key, b in pairs(WoW.overrideBindings) do
        if b.owner == owner then WoW.overrideBindings[key] = nil end
    end
end

local G = { mouseover = false, target = false }
UnitExists = function(unit)
    if unit == "mouseover" then return G.mouseover end
    if unit == "target" then return G.target end
    return false
end
IsInGroup = function() return true end
IsInRaid = function() return false end
UnitAffectingCombat = function() return false end
-- The ground markers: what the probe's /wm would have placed.
local ACTIVE = {}
function IsRaidMarkerActive(i) return ACTIVE[i] == true end

loadAddon()
local FP = loadForeverProbe()
local P = loadPartoutProbe()
newChat()
local S = P.marqueurs
check(S ~= nil, "Marqueurs.lua loads with the probe (its TOC line)")

-- Nothing borrowed before the procedure arms it.
eq(WoW.overrideBindings[S.KEY], nil, "the key untouched until armed")
check(not S.panel:IsShown() and not S.overlay:IsShown(), "panel and layer hidden")
eq(S.overlay:GetFrameStrata(), "FULLSCREEN_DIALOG", "the layer above the UI")
eq(S.clear:GetAttribute("*macrotext1"), "/cwm all", "« Effacer »: /cwm all")
eq(S.sol:GetAttribute("*type1"), nil, "« Sol » has no action of its own")

-- Armed: the key clicks the probe's button, the /tm macro.
WoW.combat = true
eq(S.arm(), false, "not armed in a fight")
eq(#WoW.blocked, 0, "  nothing tried")
WoW.combat = false
check(S.arm(), "armed out of combat")
local o = WoW.overrideBindings[S.KEY]
check(o and o.name == "PartoutProbeMarqueKey" and o.button == "LeftButton", "  the key clicks the probe's button")
eq(S.key:GetAttribute("*macrotext1"), "/tm [@mouseover,exists][] 8", "  the skull on the mouseover, else the target")
eq(S.overlay:GetAttribute("*macrotext1"), "/wm [@cursor] 1", "  the layer's ground marker 1")

WoW.secureActions = {}
G.mouseover = true
WoW.pressKey(S.KEY, true)
WoW.pressKey(S.KEY, false)
eq(#WoW.secureActions, 1, "a key press: one action, on the release")
eq(WoW.secureActions[1].macrotext, "/tm [@mouseover,exists][] 8", "  the /tm macro")
local k
for i = #S.db().log, 1, -1 do if S.db().log[i].kind == "KEY" then k = S.db().log[i]; break end end
eq(k.mouseover, "true", "  the mouseover read at the press")
eq(k.mode, "TM", "  its mode")
G.mouseover = false

check(S.setMode("TMBANG"), "the never-toggle form")
eq(S.key:GetAttribute("*macrotext1"), "/tm [@mouseover,exists][] !8", "  its text")
check(S.setMode("RT"), "the raidtarget action")
eq(S.key:GetAttribute("*type1"), "raidtarget", "  its type")
eq(S.key:GetAttribute("*unit1"), "mouseover", "  on the mouseover")
eq(S.key:GetAttribute("*marker1"), 6, "  the square")
eq(S.key:GetAttribute("*macrotext1"), nil, "  the macro's text gone")
WoW.combat = true
eq(S.setMode("TM"), false, "no change in a fight")
eq(S.key:GetAttribute("*type1"), "raidtarget", "  it stays")
WoW.combat = false
check(S.setMode("TM"), "back to /tm")

-- The ground: « Sol » shows the layer, its left click runs /wm then hides.
WoW.click(S.sol, "LeftButton", true)
check(not S.overlay:IsShown(), "« Sol »: the press shows nothing")
WoW.click(S.sol, "LeftButton", false)
check(S.overlay:IsShown(), "  the release shows the layer")
WoW.click(S.overlay, "RightButton", false)
check(not S.overlay:IsShown(), "  a right click cancels")
WoW.secureActions = {}
WoW.click(S.sol, "LeftButton", false)
WoW.click(S.overlay, "LeftButton", false)
eq(WoW.secureActions[1] and WoW.secureActions[1].macrotext, "/wm [@cursor] 1", "  a left click: /wm at the cursor")
check(not S.overlay:IsShown(), "  then hides")
check(S.setGround(8), "marker 8")
eq(S.overlay:GetAttribute("*macrotext1"), "/wm [@cursor] 8", "  its text")
ACTIVE[1], ACTIVE[8] = true, true
eq(S.markers(), "1,8", "the markers read: 1 and 8")
ACTIVE[1], ACTIVE[8] = nil, nil
eq(S.markers(), "none", "  none")

-- The procedure.
do
    local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
    local Driver = dofile(root .. "/testing/StepsDriver.lua")
    local d = Driver.new({ advance = WoW.advance })
    local function press() WoW.pressKey(S.KEY, true); WoW.pressKey(S.KEY, false) end
    d:Start(ForeverProbe.modules.PartoutProbe, "marqueurs")
    d:Press("Next")
    eq(d:Result(2).status, "done", "marqueurs: armed on arrival")
    d:Press("Yes")
    eq(d:At(), 4, "the mouseover step")
    G.target = true; G.mouseover = true
    press()
    d:Press("Next")
    eq(d:Result(4).check, "FAIL", "  a target too: not the mouseover alone, fails")
    d:Press("Back")
    G.target = false
    press()
    d:Press("Next")
    eq(d:Result(4).check, "PASS", "  the mouseover, no target: passes")
    d:Press("Yes")
    G.mouseover, G.target = false, true
    press()
    d:Press("Next")
    eq(d:Result(6).check, "PASS", "the target, nothing under the mouse: passes")
    d:Press("Yes")
    press()
    d:Press("Next")
    d:Press("Yes")
    d:Advance(1)
    eq(S.key:GetAttribute("*macrotext1"), "/tm [@mouseover,exists][] !8", "the switch to !8")
    press()
    d:Press("Next")
    eq(d:Result(11).check, "FAIL", "  one press of two: fails")
    d:Press("Back")
    press()
    d:Press("Next")
    eq(d:Result(11).check, "PASS", "  two: passes")
    d:Press("Yes")
    d:Advance(1)
    eq(S.key:GetAttribute("*type1"), "raidtarget", "the switch to raidtarget")
    G.mouseover, G.target = true, false
    WoW.secureActions = {}
    press()
    eq(WoW.secureActions[1] and WoW.secureActions[1].type, "raidtarget", "  the press runs it")
    d:Press("Next")
    eq(d:Result(14).check, "PASS", "  on the mouseover: passes")
    d:Press("Yes")
    d:Advance(1)
    eq(S.key:GetAttribute("*type1"), "macro", "back to /tm")
    press()                                            -- out of combat: not this step's
    d:Press("Next")
    eq(d:Result(17).check, "FAIL", "in combat: a press out of it fails")
    d:Press("Back")
    WoW.combat = true
    WoW.fire("PLAYER_REGEN_DISABLED")
    press()
    d:Press("Next")
    eq(d:Result(17).check, "PASS", "  in combat, on the mouseover: passes")
    eq(#WoW.blocked, 0, "  nothing blocked")
    d:Press("Yes")
    WoW.combat = false
    WoW.fire("PLAYER_REGEN_ENABLED")
    d:Advance(1)
    eq(d:At(), 20, "the ground step")
    WoW.click(S.sol, "LeftButton", false)
    WoW.click(S.overlay, "LeftButton", false)
    WoW.advance(0.6)
    d:Press("Next")
    eq(d:Result(20).check, "FAIL", "  the marker not active after: fails")
    d:Press("Back")
    ACTIVE[1] = true
    WoW.click(S.sol, "LeftButton", false)
    WoW.click(S.overlay, "LeftButton", false)
    WoW.advance(0.6)
    d:Press("Next")
    eq(d:Result(20).check, "PASS", "  marker 1 active: passes")
    d:Press("Yes")
    d:Advance(1)
    eq(S.overlay:GetAttribute("*macrotext1"), "/wm [@cursor] 8", "the switch to 8")
    ACTIVE[8] = true
    WoW.click(S.sol, "LeftButton", false)
    WoW.click(S.overlay, "LeftButton", false)
    WoW.advance(0.6)
    d:Press("Next")
    eq(d:Result(23).check, "PASS", "  marker 8 active: passes")
    d:Press("Yes")
    d:Advance(1)
    WoW.click(S.sol, "LeftButton", false)
    WoW.click(S.overlay, "LeftButton", false)
    WoW.advance(0.6)
    d:Press("Next")
    eq(d:Result(26).check, "PASS", "marker 9: recorded either way")
    check(tostring(d:Result(26).checkDetail):find("markers 1,8", 1, true), "  the markers said: " .. tostring(d:Result(26).checkDetail))
    d:Press("Yes")
    d:Advance(1)
    ACTIVE[2] = true
    WoW.click(S.sol, "LeftButton", false)             -- out of combat: not this step's
    WoW.click(S.overlay, "LeftButton", false)
    WoW.advance(0.6)
    d:Press("Next")
    eq(d:Result(29).check, "FAIL", "in combat: a ground click out of it fails")
    d:Press("Back")
    WoW.combat = true
    WoW.fire("PLAYER_REGEN_DISABLED")
    WoW.click(S.sol, "LeftButton", false)
    check(S.overlay:IsShown(), "  in combat: the layer shows")
    WoW.click(S.overlay, "LeftButton", false)
    WoW.advance(0.6)
    d:Press("Next")
    eq(d:Result(29).check, "PASS", "  in combat, marker 2 active: passes")
    d:Press("Yes")
    WoW.combat = false
    WoW.fire("PLAYER_REGEN_ENABLED")
    d:Advance(1)
    WoW.click(S.clear, "LeftButton", false)
    WoW.advance(0.6)
    d:Press("Next")
    eq(d:Result(32).check, "FAIL", "Effacer: markers still active, fails")
    d:Press("Back")
    ACTIVE = {}
    WoW.click(S.clear, "LeftButton", false)
    WoW.advance(0.6)
    d:Press("Next")
    eq(d:Result(32).check, "PASS", "  none left: passes")
    d:Press("Yes")
    eq(d:At(), 34, "the last step")
    d:Press("Skip")
    check(not S.panel:IsShown(), "leaving: the panel hidden")
    eq(WoW.overrideBindings[S.KEY], nil, "  the key given back")
end

-- The short procedure (run #879's target steps had nothing selected).
do
    local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
    local Driver = dofile(root .. "/testing/StepsDriver.lua")
    local d = Driver.new({ advance = WoW.advance })
    local function press() WoW.pressKey(S.KEY, true); WoW.pressKey(S.KEY, false) end
    d:Start(ForeverProbe.modules.PartoutProbe, "marqueurscible")
    d:Press("Next")
    eq(d:Result(2).status, "done", "marqueurscible: armed on arrival")
    eq(S.key:GetAttribute("*macrotext1"), "/tm [@mouseover,exists][] 8", "  the skull, plain form")
    G.mouseover, G.target = true, false
    press()
    d:Press("Next")
    eq(d:Result(3).check, "FAIL", "  hovering, nothing selected (run #879): fails")
    d:Press("Back")
    G.mouseover, G.target = false, true
    press()
    d:Press("Next")
    eq(d:Result(3).check, "PASS", "  selected, nothing under the mouse: passes")
    d:Press("Yes")
    press()
    d:Press("Next")
    eq(d:Result(5).check, "PASS", "the second press")
    d:Press("Yes")
    d:Advance(1)
    eq(S.key:GetAttribute("*macrotext1"), "/tm [@mouseover,exists][] !8", "the switch to !8")
    press(); press()
    d:Press("Next")
    eq(d:Result(8).check, "PASS", "  two presses: passes")
    d:Press("Yes")
    eq(d:At(), 10, "the last step")
    d:Press("Skip")
    eq(WoW.overrideBindings[S.KEY], nil, "leaving: the key given back")
    G.target = false
end

-- M15c: the game's own actions on « Crâne » and « Effacer », Shift + the key.
do
    eq(S.skull:GetAttribute("*type1"), "raidtarget", "« Crâne »: left, the game's mark")
    eq(S.skull:GetAttribute("*action1"), "toggle", "  toggled")
    eq(S.skull:GetAttribute("*type2"), "worldmarker", "  right, the game's ground marker")
    eq(S.skull:GetAttribute("*action2"), "toggle", "  toggled")
    eq(S.skull:GetAttribute("*marker2"), 8, "  the skull's")
    eq(S.clear2:GetAttribute("shift-action1"), "clear-all", "« Effacer »: Shift-left, every mark")
    eq(S.clear2:GetAttribute("*type2"), "worldmarker", "  right, the ground markers")
    eq(S.clear2:GetAttribute("*marker2"), nil, "  every one (no number)")
    local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
    local Driver = dofile(root .. "/testing/StepsDriver.lua")
    local d = Driver.new({ advance = WoW.advance })
    local function click(b, which) WoW.click(b, which, true); WoW.click(b, which, false) end
    local function update() WoW.fire("RAID_TARGET_UPDATE") end
    ACTIVE = {}
    d:Start(ForeverProbe.modules.PartoutProbe, "marqueursclic")
    d:Press("Next")
    eq(d:Result(2).status, "done", "marqueursclic: armed on arrival")
    check(S.panel2:IsShown() and not S.panel:IsShown(), "  its own panel")
    check(S.key:GetAttribute("*macrotext1"):find("/wm [mod:shift,@cursor] 8", 1, true), "  the key: Shift for the ground")
    d:Press("Yes")
    G.target = true
    WoW.secureActions = {}
    click(S.skull, "LeftButton")
    eq(WoW.secureActions[1] and WoW.secureActions[1].type, "raidtarget", "  a left click: the mark action")
    d:Press("Next")
    eq(d:Result(4).check, "FAIL", "  no mark update: fails")
    d:Press("Back")
    click(S.skull, "LeftButton"); update()
    d:Press("Next")
    eq(d:Result(4).check, "PASS", "  updated: passes")
    d:Press("Yes")
    click(S.skull, "LeftButton"); update()
    d:Press("Next")
    eq(d:Result(6).check, "PASS", "the toggle's click")
    d:Press("Yes")
    WoW.secureActions = {}
    click(S.skull, "RightButton")
    eq(WoW.secureActions[1] and WoW.secureActions[1].type, "worldmarker", "a right click: the ground marker action")
    d:Press("Next")
    eq(d:Result(8).check, "FAIL", "  nothing down: fails")
    d:Press("Back")
    click(S.skull, "RightButton"); ACTIVE[8] = true; update()
    local last = S.db().log[#S.db().log]
    eq(last.kind .. " " .. tostring(last.active), "MARKERS 8", "  each update records what is down")
    d:Press("Next")
    eq(d:Result(8).check, "PASS", "  the skull's marker down: passes")
    d:Press("Yes")
    click(S.skull, "RightButton")
    d:Press("Next")
    eq(d:Result(10).check, "FAIL", "the removal: still down, fails")
    d:Press("Back")
    click(S.skull, "RightButton"); ACTIVE[8] = nil; update()
    d:Press("Next")
    eq(d:Result(10).check, "PASS", "  gone: passes")
    d:Press("Yes")
    click(S.skull, "RightButton")
    d:Press("Next")
    eq(d:Result(12).check, "PASS", "Esc: nothing placed")
    d:Press("Yes")
    G.target, G.mouseover = false, false
    WoW.pressKey(S.KEY, true); WoW.pressKey(S.KEY, false)
    ACTIVE[8] = true
    d:Press("Next")
    eq(d:Result(14).check, "FAIL", "Shift + key: pressed without Shift, fails")
    d:Press("Back")
    WoW.shift = true
    WoW.pressKey(S.KEY, true); WoW.pressKey(S.KEY, false)
    WoW.shift = false
    d:Press("Next")
    eq(d:Result(14).check, "PASS", "  with Shift, the marker down: passes")
    d:Press("Yes")
    click(S.clear2, "RightButton")
    d:Press("Next")
    eq(d:Result(16).check, "FAIL", "Effacer's right: still down, fails")
    d:Press("Back")
    click(S.clear2, "RightButton"); ACTIVE = {}; update()
    d:Press("Next")
    eq(d:Result(16).check, "PASS", "  none: passes")
    d:Press("Yes")
    G.target = true
    click(S.skull, "LeftButton"); click(S.skull, "RightButton"); ACTIVE[8] = true
    d:Press("Next")
    eq(d:Result(18).check, "FAIL", "in combat: clicks out of it fail")
    d:Press("Back")
    WoW.combat = true
    WoW.fire("PLAYER_REGEN_DISABLED")
    click(S.skull, "RightButton")
    d:Press("Next")
    eq(d:Result(18).check, "FAIL", "  in combat, the right click alone: fails")
    d:Press("Back")
    click(S.skull, "LeftButton"); click(S.skull, "RightButton")
    d:Press("Next")
    eq(d:Result(18).check, "PASS", "  in combat: passes (its check counts the probe's blocked actions)")
    d:Press("Yes")
    WoW.combat = false
    WoW.fire("PLAYER_REGEN_ENABLED")
    d:Advance(1)
    click(S.clear2, "LeftButton"); click(S.clear2, "RightButton"); ACTIVE = {}
    d:Press("Next")
    eq(d:Result(21).check, "FAIL", "the last clear: a plain left click, fails")
    d:Press("Back")
    WoW.shift = true
    click(S.clear2, "LeftButton")
    WoW.shift = false
    click(S.clear2, "RightButton")
    d:Press("Next")
    eq(d:Result(21).check, "PASS", "  Shift-left then right: passes")
    d:Press("Yes")
    eq(d:At(), 23, "the last step")
    d:Press("Skip")
    check(not S.panel2:IsShown(), "leaving: the panel hidden")
    eq(WoW.overrideBindings[S.KEY], nil, "  the key given back")
    G.target = false
end

-- Stopped early (Codex on #243): the panel and the key go with it, at
-- once out of combat, at the fight's end in it.
do
    local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
    local Driver = dofile(root .. "/testing/StepsDriver.lua")
    local d = Driver.new({ advance = WoW.advance })
    d:Start(ForeverProbe.modules.PartoutProbe, "marqueursclic")
    d:Press("Next")
    check(S.panel2:IsShown() and WoW.overrideBindings[S.KEY] ~= nil, "marqueursclic armed")
    d:Press("Stop")
    check(not S.panel2:IsShown(), "  Stop: the panel hidden")
    eq(WoW.overrideBindings[S.KEY], nil, "  the key given back")
    d:Start(ForeverProbe.modules.PartoutProbe, "marqueurscible")
    d:Press("Next")
    check(WoW.overrideBindings[S.KEY] ~= nil, "marqueurscible armed")
    WoW.blocked = {}
    WoW.combat = true
    WoW.fire("PLAYER_REGEN_DISABLED")
    d:Start(ForeverProbe.modules.PartoutProbe, "marqueursclic")
    check(WoW.overrideBindings[S.KEY] ~= nil and S.panel:IsShown(), "  replaced in combat: kept until its end")
    local ours = 0   -- ForeverProbe's own reload button hides itself in combat
    for _, b in ipairs(WoW.blocked) do if not tostring(b):find("^ForeverProbe") then ours = ours + 1 end end
    eq(ours, 0, "  nothing of ours tried in combat")
    WoW.combat = false
    WoW.fire("PLAYER_REGEN_ENABLED")
    check(not S.panel:IsShown() and not S.panel2:IsShown(), "  the fight's end: the panels hidden")
    eq(WoW.overrideBindings[S.KEY], nil, "  the key given back")
end

-- Nothing by name in the log.
for _, e in ipairs(S.db().log) do
    check(not tostring(e.detail):find("Player%-"), "no GUID in a record: " .. tostring(e.detail))
end

done("test_probe_marqueurs")
