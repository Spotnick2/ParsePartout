-- PartoutProbe's signaux procedure (Tools/PartoutProbe/Signaux.lua, #236, M14):
-- « Ping here » shows the full-screen layer through a restricted snippet (in
-- combat too), the layer's left click runs its /ping macro then hides it, a
-- right click hides it without one, « On me » pings the target or the
-- player, the macro only changes out of combat, and the steps pass on what
-- the layer recorded. Runs locally only (ForeverProbe is private; CI skips it).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local G = { mouseover = false, target = false }
UnitExists = function(unit)
    if unit == "mouseover" then return G.mouseover end
    if unit == "target" then return G.target end
    return false
end
IsInGroup = function() return true end
IsInRaid = function() return false end
UnitAffectingCombat = function() return false end
C_Ping = rawget(_G, "C_Ping") or {}
C_Ping.IsPingSystemEnabled = function() return true end
-- A window opens from the third ping on, as run #873's did (3 s).
local PINGS = 0
C_Ping.GetCooldownInfo = function()
    if PINGS >= 3 then return { startTimeMs = 1000, endTimeMs = 4000 } end
    return { startTimeMs = 0, endTimeMs = 0 }
end

loadAddon()
local FP = loadForeverProbe()
local P = loadPartoutProbe()
newChat()
local S = P.signaux
check(S ~= nil, "Signaux.lua loads with the probe (its TOC line)")

-- The layer: a secure macro, hidden, the cursor's ping.
eq(S.overlay:GetAttribute("*type1"), "macro", "the layer: a macro")
eq(S.overlay:GetAttribute("*macrotext1"), "/ping [@cursor] 1", "  /ping at the cursor, Attack (1)")
check(not S.overlay:IsShown(), "  hidden")
eq(S.overlay:GetFrameStrata(), "FULLSCREEN_DIALOG", "  above the UI")
eq(S.overlay:GetAttribute("useOnKeyDown"), false, "  acting on the release, the edge it takes")
eq(S.me:GetAttribute("*macrotext1"), "/ping [@target,exists][@player] 3", "« On me »: the target, else the player")
eq(S.here:GetAttribute("*type1"), nil, "« Ping here » has no action of its own")

-- « Ping here »: a left release shows the layer, nothing else does.
WoW.secureActions = {}
WoW.click(S.here, "LeftButton", true)
check(not S.overlay:IsShown(), "« Ping here »: the press shows nothing")
WoW.click(S.here, "RightButton", false)
check(not S.overlay:IsShown(), "  nor a right click")
WoW.click(S.here, "LeftButton", false)
check(S.overlay:IsShown(), "  a left release shows the layer")
eq(#WoW.secureActions, 0, "  and runs no action")

-- The layer: a right click hides it, no ping; a left click pings, then hides.
WoW.click(S.overlay, "RightButton", false)
check(not S.overlay:IsShown(), "the layer: a right click hides it")
eq(#WoW.secureActions, 0, "  without a ping")
WoW.click(S.here, "LeftButton", false)
G.mouseover = true
WoW.click(S.overlay, "LeftButton", false)
eq(#WoW.secureActions, 1, "  a left click: one action")
eq(WoW.secureActions[1].type, "macro", "  the macro")
eq(WoW.secureActions[1].macrotext, "/ping [@cursor] 1", "  its text")
check(not S.overlay:IsShown(), "  then hidden")
local last = S.db().log[#S.db().log]
for i = #S.db().log, 1, -1 do if S.db().log[i].kind == "LAYER" then last = S.db().log[i]; break end end
eq(last.mouseover, "true", "  the click's mouseover read before the action")
G.mouseover = false

-- In combat: the snippet shows and hides the layer, nothing blocked.
WoW.combat = true
WoW.click(S.here, "LeftButton", false)
check(S.overlay:IsShown(), "in combat: the layer shows")
WoW.click(S.overlay, "LeftButton", false)
check(not S.overlay:IsShown(), "  and hides after its ping")
eq(#WoW.blocked, 0, "  nothing blocked")
local b0 = #WoW.blocked
eq(S.setMacro(S.MOUSEOVER), false, "  the macro isn't changed in combat")
eq(#WoW.blocked, b0, "  not even tried: nothing blocked")
eq(S.overlay:GetAttribute("*macrotext1"), S.CURSOR, "  it stays")
WoW.combat = false
check(S.setMacro(S.MOUSEOVER), "out of combat: the mouseover first")
eq(S.overlay:GetAttribute("*macrotext1"), "/ping [@mouseover,exists] 1; [@cursor] 1", "  its text")

-- The procedure.
do
    local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
    local Driver = dofile(root .. "/testing/StepsDriver.lua")
    local d = Driver.new({ advance = WoW.advance })
    d:Start(ForeverProbe.modules.PartoutProbe, "signaux")
    d:Press("Next")
    eq(d:Result(2).status, "done", "signaux: the panel on arrival")
    check(S.panel:IsShown(), "  shown")
    eq(S.overlay:GetAttribute("*macrotext1"), S.CURSOR, "  the cursor's macro again")
    d:Press("Yes")
    eq(d:At(), 4, "the ground step")
    d:Press("Next")
    eq(d:Result(4).check, "FAIL", "  no layer click: fails")
    d:Press("Back")
    WoW.click(S.here, "LeftButton", false)
    WoW.click(S.overlay, "LeftButton", false)
    d:Press("Next")
    eq(d:Result(4).check, "PASS", "  a left click on the layer, hidden after: passes")
    d:Press("Back")
    WoW.click(S.overlay, "LeftButton", false)
    WoW.click(S.here, "LeftButton", false)
    d:Press("Next")
    eq(d:Result(4).check, "FAIL", "  the layer left showing: fails")
    WoW.click(S.overlay, "RightButton", false)
    d:Press("Yes"); d:Press("Yes")
    eq(d:At(), 7, "the cancel step")
    WoW.click(S.here, "LeftButton", false)
    WoW.click(S.overlay, "LeftButton", false)
    d:Press("Next")
    eq(d:Result(7).check, "FAIL", "  a left click isn't a cancel: fails")
    d:Press("Back")
    WoW.click(S.here, "LeftButton", false)
    WoW.click(S.overlay, "RightButton", false)
    d:Press("Next")
    eq(d:Result(7).check, "PASS", "  a right click: passes")
    d:Press("Yes")
    WoW.click(S.here, "LeftButton", false)
    WoW.click(S.overlay, "LeftButton", false)
    d:Press("Next")
    d:Press("Yes")
    d:Advance(1)
    eq(S.overlay:GetAttribute("*macrotext1"), S.MOUSEOVER, "the switch to the mouseover macro")
    while d:At() < 16 do d:Press("Skip") end
    WoW.click(S.here, "LeftButton", false)             -- shown before the pull
    WoW.combat = true
    WoW.fire("PLAYER_REGEN_DISABLED")
    WoW.click(S.overlay, "LeftButton", false)
    d:Press("Next")
    eq(d:Result(16).check, "FAIL", "in combat: a layer shown before the fight proves nothing, fails")
    d:Press("Back")
    WoW.combat = true
    WoW.fire("PLAYER_REGEN_DISABLED")
    G.target = true
    WoW.click(S.here, "LeftButton", false)
    WoW.click(S.overlay, "LeftButton", false)
    d:Press("Next")
    eq(d:Result(16).check, "FAIL", "in combat with a target at the click: fails (Codex on #237)")
    d:Press("Back")
    G.target = true                                    -- Codex's case: the ping had a target...
    WoW.click(S.here, "LeftButton", false)
    WoW.click(S.overlay, "LeftButton", false)
    G.target = false                                   -- ...then, cleared, a cancel
    WoW.click(S.here, "LeftButton", false)
    WoW.click(S.overlay, "RightButton", false)
    d:Press("Next")
    eq(d:Result(16).check, "FAIL", "  the left click had a target, a later cancel had none: fails")
    d:Press("Back")
    WoW.click(S.here, "LeftButton", false)
    WoW.click(S.overlay, "LeftButton", false)
    d:Press("Next")
    eq(d:Result(16).check, "PASS", "in combat: shown in combat, clicked with no target, hidden: passes")
    d:Press("Yes")
    WoW.combat = false
    WoW.fire("PLAYER_REGEN_ENABLED")
    d:Advance(1)
    eq(d:Result(18).status, "done", "the end of combat ends its wait")
    for _ = 1, 4 do WoW.click(S.here, "LeftButton", false); WoW.click(S.overlay, "LeftButton", false) end
    d:Press("Next")
    eq(d:Result(19).check, "FAIL", "the cooldown: four of five fails")
    d:Press("Back")
    for i = 1, 5 do
        WoW.click(S.here, "LeftButton", false); WoW.click(S.overlay, "LeftButton", false)
        PINGS = PINGS + 1
        WoW.advance(0.3)
        if i == 4 then                                 -- a cancel: no ping, no sample
            local samples = 0
            for _, e in ipairs(S.db().log) do if e.kind == "COOLDOWN" then samples = samples + 1 end end
            WoW.click(S.here, "LeftButton", false); WoW.click(S.overlay, "RightButton", false)
            WoW.advance(0.3)
            local after = 0
            for _, e in ipairs(S.db().log) do if e.kind == "COOLDOWN" then after = after + 1 end end
            eq(after, samples, "  a cancel reads no sample")
        end
    end
    -- A late sample from an attempt before the step (a timer landing after
    -- it started): never this step's.
    local log = S.db().log
    log[#log + 1] = { n = log[#log].n + 1, kind = "COOLDOWN", origin = 1, window = 9000 }
    d:Press("Next")
    eq(d:Result(19).check, "PASS", "  five: passes")
    -- The step's attempts since it was entered (Back doesn't restart it):
    -- the four that failed, then these five; windows from the 7th on.
    check(tostring(d:Result(19).checkDetail):find("cooldown open after 3 (attempts 7,8,9), longest 3000 ms", 1, true),
        "  every sample by its attempt, not the last, no cancel: " .. tostring(d:Result(19).checkDetail))
    local origins = 0
    for _, e in ipairs(S.db().log) do if e.kind == "COOLDOWN" and e.origin then origins = origins + 1 end end
    check(origins >= 9, "  each sample names its attempt")
    d:Press("Yes")
    PINGS = 0
    for _ = 1, 3 do WoW.click(S.here, "LeftButton", false); WoW.click(S.overlay, "LeftButton", false) end
    d:Press("Next")
    eq(d:Result(21).check, "FAIL", "the count: three of four fails")
    d:Press("Back")
    for _ = 1, 4 do WoW.click(S.here, "LeftButton", false); WoW.click(S.overlay, "LeftButton", false) end
    d:Press("Next")
    eq(d:Result(21).check, "PASS", "  four: passes")
end

-- Nothing by name in the log.
for _, e in ipairs(S.db().log) do
    check(not tostring(e.detail):find("Player%-"), "no GUID in a record: " .. tostring(e.detail))
end

done("test_probe_signaux")
