-- PartoutProbe's tableau procedure (Tools/PartoutProbe/Tableau.lua, #6): the
-- board beside the V3 frames. Each setup runs against a dev build on the
-- stub finder, the wait that follows logs the board as drawn, and that
-- snapshot is the state its label names, in both languages at the three
-- scales. In game only the look is left to judge (the screenshots).
-- Runs locally only (ForeverProbe is private; CI skips it).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

CLASS_ICON_TCOORDS = { WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 },
                       PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, DRUID = { 0.7421875, 0.98828125, 0, 0.25 },
                       PALADIN = { 0, 0.25, 0.5, 0.75 }, ROGUE = { 0.49609375, 0.7421875, 0, 0.25 },
                       HUNTER = { 0, 0.25, 0.25, 0.5 }, WARLOCK = { 0.7421875, 0.98828125, 0.25, 0.5 },
                       SHAMAN = { 0.25, 0.49609375, 0.25, 0.5 } }
RAID_CLASS_COLORS = {}
for class in pairs(CLASS_ICON_TCOORDS) do RAID_CLASS_COLORS[class] = { colorStr = "ffffffff" } end

local ACTIVITIES = {
    [799] = { fullName = "Les Mortemines", shortName = "Mortemines", categoryID = 2, maxNumPlayers = 5,
              minLevel = 0, minLevelSuggestion = 15, orderIndex = 1 },
    [808] = { fullName = "Zul’Farrak", shortName = "", categoryID = 2, maxNumPlayers = 5,
              minLevel = 0, minLevelSuggestion = 44, orderIndex = 2 },
    [836] = { fullName = "Zul’Gurub", shortName = "", categoryID = 114, maxNumPlayers = 20,
              minLevel = 0, minLevelSuggestion = 60, orderIndex = 1 },
    [839] = { fullName = "Cœur du Magma", shortName = "", categoryID = 114, maxNumPlayers = 40,
              minLevel = 0, minLevelSuggestion = 60, orderIndex = 2 },
}

WoW.reset({ releaseNames = true })
WoW.newGameTooltip()
GameTooltipTextLeft1 = { GetText = function() return GameTooltip._lines and GameTooltip._lines[1] end }
WoW.locale = "frFR"
WoW.level = 47
WoW.roles = { false, false, true }
WoW.class = "MAGE"
for id, a in pairs(ACTIVITIES) do WoW.activities[id] = a end
WoW.addonMeta["X-Dev"] = "1"
ParsePartout, ParsePartoutDB = nil, nil
local finder = newLFGParentFrame()
local PP = loadAddon()
WoW.advance(2)
loadForeverProbe()
local P = loadPartoutProbe()
newChat()
local Tb = P.tableau
check(Tb ~= nil, "Tableau.lua loads with the probe (its TOC line)")

local steps = Tb.steps
eq(steps[1].run, Tb.preflight, "the first step checks the build")
WoW.combat = true
check(not Tb.preflight(), "in combat the first step fails")
WoW.combat = false
PartoutProbeDB.tableau = nil
local okPre, whyPre = Tb.preflight()
check(okPre, "a dev build out of combat in Parse Partout passes it: " .. tostring(whyPre))
UIParent:SetScale(0.64)                          -- the owner's UI scale

-- Each setup runs by itself (auto); the wait after it completes.
local shots, errors, order = {}, {}, {}
for i = 2, #steps do
    local st = steps[i]
    if st.run == Tb.restore then break end
    if st.run then
        check(st.auto == true, "a setup runs on arriving at its step: " .. i)
        local ok, err = pcall(st.run)
        if not ok then errors[#errors + 1] = i .. ": " .. tostring(err) end
        -- The page as the client sizes it: the stub's list has no height of its own.
        local panel = PP.GroupesPanel._test.panel()
        if panel and (panel.scroll:GetHeight() or 0) == 0 then panel.scroll:SetHeight(300) end
    elseif st.wait then
        local label = st.screenshot:gsub("^tableau ", "")
        local done, s
        for _ = 1, 20 do
            WoW.advance(1)
            done, s = st.wait()
            if done then break end
        end
        check(done, "the wait after a setup completes: " .. label)
        check(st.check(), "  its check passes on what it observed: " .. label)
        st.leave("done")
        check(not st.check(), "  and not on a later Done without a new observation: " .. label)
        shots[label] = s or ""
        order[#order + 1] = label
    end
end
eq(#errors, 0, "no setup throws" .. (errors[1] and (": " .. errors[1]) or ""))
eq(#order, 54, "54 states shot: 9 states, 2 languages, 3 scales")

local function has(label, text, msg)
    local s = shots[label] or ""
    check(s:find(text, 1, true) ~= nil, msg .. " [" .. label .. ": " .. s .. "]")
end
local function hasnt(label, text, msg)
    local s = shots[label] or ""
    check(s:find(text, 1, true) == nil, msg .. " [" .. label .. ": " .. s .. "]")
end
for _, scale in ipairs({ "0.64", "0.80", "1.00" }) do
    for _, lang in ipairs({ "fr", "en" }) do
        local function at(st) return st .. " " .. lang .. " " .. scale end
        has(at("1 browsing"), "scale " .. scale, "at the effective scale " .. scale)
        has(at("1 browsing"), "language " .. lang, "  in " .. lang)
        has(at("1 browsing"), "mode browse", "frame 1: the board")
        has(at("1 browsing"), "listing=", "  its listings")
        hasnt(at("1 browsing"), "apply=", "  no application form")
        has(at("2 applying"), "apply=1", "frame 2: one application form open, inline")
        check((tonumber((shots[at("15 long board")] or ""):match("scroll (%d+)")) or 0) > 0, "frame 15: scrolled down the long board")
        has(at("17 long texts"), "tooltip ", "frame 17: a tooltip")
        hasnt(at("17 long texts"), "tooltip -", "  shown")
        has(at("9 publishing"), "mode publish", "frame 9: the publish form")
        has(at("quatre"), "mode publish", "the quatre demo: the publish form")
        has(at("10 leader"), "mode browse", "frame 10: the board, leading")
        has(at("10 leader"), "mine=1", "  Mon groupe")
        has(at("10 leader"), "applicant=3", "  three applicants")
        has(at("11 raid"), "mine=1", "frame 11: a raid's Mon groupe")
        has(at("11 raid"), "applicant=5", "  its five applicants")
        has(at("1 browsing"), "scroll 0", "  at the top")
        has(at("available"), "mode avail", "the availability panel")
        has(at("available"), "| fit ok", "  its instance's menu measured inside it")
    end
end

-- Back as found.
local restoreStep = steps[#steps - 2]
eq(restoreStep.run, Tb.restore, "the last action puts everything back")
restoreStep.run()
eq(rawget(ParsePartoutDB, "language"), nil, "the language as found (unset)")
eq(PartoutProbeDB.tableau, nil, "  and the probe forgets it")
eq(finder:GetScale(), 1, "the finder's scale as found")
check(not PP.GroupesDemo.Active(), "the demo ended")
local board = 0
for _, m in ipairs(WoW.addonSent) do
    local kind = PP.Wire.Decode(m.message)
    for _, k in ipairs(PP.Groupes.KINDS) do if k == kind then board = board + 1 end end
end
eq(board, 0, "nothing of the board sent")

-- The availability's measure, as the client lays the panel out (the stub
-- lays nothing out: its edges set by hand).
local av = PP.GroupesForm._test.ui().avail
av:Show(); av.inst:Show()
av._right, av.inst._left, av.inst._right = 450, 280, 442
check(Tb.fitAvail(), "the instance's menu inside the panel: fits")
av.inst._right = 480
local fitOk, fitWhy = Tb.fitAvail()
check(not fitOk, "  past its right edge: doesn't [" .. tostring(fitWhy) .. "]")
av._right, av.inst._left, av.inst._right = nil, nil, nil
-- A shot whose measure came out past the edge fails its step.
local availSettle
for _, st in ipairs(steps) do
    if st.screenshot == "tableau available fr 0.64" then availSettle = st end
end
Tb.G.obs["available fr 0.64"] = "scale 0.64 | mode avail | fit OUT: the instance's menu 200 wide, its right end -30 inside the panel"
check(availSettle and not availSettle.check(), "a measure past the edge fails the availability's step")
Tb.G.obs["available fr 0.64"] = nil

done("test_probe_tableau")
