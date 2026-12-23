-- PartoutProbe's publier procedure (Tools/PartoutProbe/Publier.lua, #6): each
-- step's setup runs against a dev build on the stub finder, the wait that
-- follows logs the form as drawn, and that snapshot is the state the step
-- says it shows. In game only the look is left to judge (the screenshots).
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

-- The activities the steps use, as a French client reads them; the longest
-- dungeon name of five is Haches-Tripes (est).
local ACTIVITIES = {
    [799] = { fullName = "Les Mortemines", shortName = "Mortemines", categoryID = 2, maxNumPlayers = 5,
              minLevel = 0, minLevelSuggestion = 15, orderIndex = 1 },
    [808] = { fullName = "Zul’Farrak", shortName = "", categoryID = 2, maxNumPlayers = 5,
              minLevel = 0, minLevelSuggestion = 44, orderIndex = 2 },
    [813] = { fullName = "Haches-Tripes (est)", shortName = "", categoryID = 2, maxNumPlayers = 5,
              minLevel = 0, minLevelSuggestion = 55, orderIndex = 3 },
    [837] = { fullName = "Sommet du pic Rochenoire", shortName = "", categoryID = 2, maxNumPlayers = 10,
              minLevel = 0, minLevelSuggestion = 55, orderIndex = 4 },
    [836] = { fullName = "Zul’Gurub", shortName = "", categoryID = 114, maxNumPlayers = 20,
              minLevel = 0, minLevelSuggestion = 60, orderIndex = 1 },
    [839] = { fullName = "Cœur du Magma", shortName = "", categoryID = 114, maxNumPlayers = 40,
              minLevel = 0, minLevelSuggestion = 60, orderIndex = 2 },
}

WoW.reset({ releaseNames = true })
WoW.newGameTooltip()
-- The client's first tooltip line, which the probe reads.
GameTooltipTextLeft1 = { GetText = function() return GameTooltip._lines and GameTooltip._lines[1] end }
WoW.locale = "frFR"
WoW.level = 60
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
local Pb = P.publier
check(Pb ~= nil, "Publier.lua loads with the probe (its TOC line)")
local L = PP.L

eq(PP.GroupesForm.Letters(Pb.NOTE80), 80, "the long note is 80 letters, as the form counts them")

-- The instance menu's text as Blizzard's dropdown shows it (the stub keeps
-- only the generator): the selected choice's, else the default text.
local function form() return PP.GroupesForm._test.ui() and PP.GroupesForm._test.ui().publish end
local function menuText()
    local f = form()
    if not f or f.inst._probeText then return end
    f.inst._probeText = true
    f.inst.Text = { GetText = function()
        local text = f.inst._defaultText
        f.inst._menu(nil, { CreateRadio = function(_, t, isSelected) if isSelected() then text = t end end })
        return text
    end }
end

-- Walk the procedure as the panel would: each Run, then its wait until it
-- holds (the panel polls once a second), its snapshot kept by label.
local shots, errors, order = {}, {}, {}
local steps = Pb.steps
eq(steps[1].run, Pb.preflight, "the first step checks the build")
WoW.combat = true
check(not Pb.preflight(), "in combat the first step fails")
WoW.combat = false
PartoutProbeDB.publier = nil
local okPre, whyPre = Pb.preflight()
check(okPre, "a dev build out of combat passes it: " .. tostring(whyPre))
UIParent:SetScale(0.64)                          -- the owner's UI scale
eq(string.format("%.2f", finder:GetEffectiveScale()), "0.64", "the finder at the owner's scale")
for i = 2, #steps do
    local st = steps[i]
    if st.run == Pb.restore then break end           -- the end, checked below
    if st.run and not st.ask then
        local ok, err = pcall(st.run)
        if not ok then errors[#errors + 1] = i .. ": " .. tostring(err) end
    elseif st.wait then
        local label = st.screenshot:gsub("^publier ", "")
        local done, s
        for _ = 1, 15 do
            WoW.advance(1)
            menuText()
            done, s = st.wait()
            if done then break end
        end
        check(done, "the wait after a setup completes: " .. label)
        check(st.check(), "  its check passes on what it observed: " .. label)
        st.leave("done")
        check(not st.check(), "  and not on a later visit's Done without a new observation: " .. label)
        shots[label] = s or ""
        order[#order + 1] = label
    end
end
eq(#errors, 0, "no setup throws" .. (errors[1] and (": " .. errors[1]) or ""))
eq(#order, 25, "25 states shot")

local function has(label, text, msg)
    local s = shots[label] or ""
    check(s:find(text, 1, true) ~= nil, msg .. " [" .. label .. ": " .. s .. "]")
end
local function hasnt(label, text, msg)
    local s = shots[label] or ""
    check(s:find(text, 1, true) == nil, msg .. " [" .. label .. ": " .. s .. "]")
end

-- A dungeon of five, full; a spot opens; too many.
has("full", "activity 799", "the Deadmines whatever the level's default")
has("full", "menu Mortemines", "  the menu shows it")
has("full", "go Publier (off)", "full: Publier off")
has("full", "problem - ", "  no sentence")
has("full tooltip", "tooltip " .. L("GROUPS_NEED_FULL"), "  its tooltip says why")
has("spot open", "go Publier (on)", "a spot open: Publier on")
has("too many fr", "preview " .. L("GROUPS_OVER_TITLE"), "two more: the heading in the preview's place")
has("too many fr", "jusqu'à 5 joueurs", "  and the explanation")
has("too many fr", "go Publier (off)", "  Publier off")
-- English, the longest name.
has("too many en long", "Haches-Tripes (est) supports up to 5 players", "in English the explanation names the activity")
do
    local s = shots["too many en tooltip"] or ""
    local heading, tip = s:match("preview (.-) |"), s:match("tooltip (.*)$")
    check(heading ~= nil and heading == tip and heading:find("%a") ~= nil, "  Post's tooltip in English, the heading [" .. s .. "]")
end
-- The lead passed, then taken back.
has("not leader", "Seul le chef de groupe, ", "not the leader: the leader named")
has("not leader", "(off)", "  Publier off")
has("leader again", "problem - ", "the lead back: no message")
-- An edited listing that ends.
has("edited listing ended", "restored " .. L("GROUPS_RESTORED"), "an edited listing ended: the draft said to come from it")
has("edited listing ended", "go " .. L("GROUPS_PUBLISH_BTN"), "  Publier, not Mettre à jour")
has("draft as new listing", "go " .. L("GROUPS_PUBLISH_BTN") .. " (on)", "the lead back: Publier on")
-- Raids.
has("raid 10 zg", "activity 836", "raid 10 on Zul'Gurub")
has("raid 10 zg", "10/20", "  10 of 20")
has("raid 19 zg", "19/20", "raid 19: one spot")
has("raid 20 zg", "(off)", "raid 20: full, Publier off")
has("raid 24 zg", "preview " .. L("GROUPS_OVER_TITLE"), "raid 24 on Zul'Gurub: too many")
has("raid 24 mc", "activity 839", "raid 24 on Molten Core")
has("raid 24 mc", "24/40", "  24 of 40")
has("raid 39 mc", "39/40", "raid 39: one spot")
has("raid 40 mc", "(off)", "raid 40: full")
has("raid 40 unknown tooltip", "u=6", "raid 40 inconnus: six unknown")
has("raid 40 unknown tooltip", "tooltip " .. PP.GroupesForm.UnknownText(6), "  the unknown mark's tooltip")
has("estimated tooltip", "tooltip " .. L("GROUPS_EST_TITLE"), "an estimated count's tooltip")
-- Autre, 11 of a role; the long note.
has("autre 11", "activity 0", "Autre without an instance")
has("autre 11", "wanted 0/0/11", "  11 damage")
has("autre 11", "(on)", "  Publier on")
has("note 80", "note 80/80", "the 80-letter note typed")
has("note 80", "(on)", "  Publier still on")
-- The scales.
has("too many 0.8", "preview " .. L("GROUPS_OVER_TITLE"), "too many again")
has("too many 0.8", "scale 0.80", "  at an effective scale of 0.8")
has("too many 1.0", "scale 1.00", "  then 1.0")
has("raid 40 1.0", "scale 1.00", "raid 40 at 1.0")
has("raid 40 0.8", "scale 0.80", "  then 0.8")
eq(finder:GetEffectiveScale() > 0, true, "the finder has a scale")

-- A dungeon of five the menu offers: the Deadmines filtered out (Blizzard's
-- maxLevelSuggestion, as at level 47), the menu's first one instead.
local realFiltered = LFGUtil_GetFilteredActivities
LFGUtil_GetFilteredActivities = function(cat)
    local out = {}
    for _, id in ipairs(realFiltered(cat)) do if id ~= Pb.DM then out[#out + 1] = id end end
    return out
end
eq(Pb.dungeonOfFive(), 808, "the Deadmines filtered out: the menu's first dungeon of five")
LFGUtil_GetFilteredActivities = realFiltered
eq(Pb.dungeonOfFive(), 799, "  offered: the Deadmines")
WoW.activities[799].orderIndex = 9
eq(Pb.dungeonOfFive(), 799, "  even when it isn't the menu's first")
WoW.activities[799].orderIndex = 1

-- Back as found: the language, the finder's scale, no demo.
local restoreStep = steps[#steps - 2]
eq(restoreStep.run, Pb.restore, "the last action puts everything back")
check(Pb.onDemo() and form():IsShown(), "before the end, the probe's form is open on its demo")
restoreStep.run()
eq(PP.GroupesForm._test.form().activity, nil, "the end closes the probe's form first: no draft left for the live board")
check(not form():IsShown(), "  the form hidden")
eq(rawget(ParsePartoutDB, "language"), nil, "the language as found (unset)")
eq(PartoutProbeDB.publier, nil, "  and the probe forgets it")
eq(finder:GetScale(), 1, "the finder's scale as found")
eq(string.format("%.2f", finder:GetEffectiveScale()), "0.64", "  so its effective scale too")
check(not PP.GroupesDemo.Active(), "the demo ended")
local board = 0
for _, m in ipairs(WoW.addonSent) do
    local kind = PP.Wire.Decode(m.message)
    for _, k in ipairs(PP.Groupes.KINDS) do if k == kind then board = board + 1 end end
end
eq(board, 0, "nothing of the board sent (only the addon's hello)")
eq(#(WoW.invites or {}), 0, "nobody invited")

-- Stop on a setup puts everything back too, also after a /reload on the way
-- (the language kept in the probe's saved table, the in-memory state gone).
rawset(ParsePartoutDB, "language", "en")
Pb.preflight()
steps[2].run()
WoW.advance(3)
eq(rawget(ParsePartoutDB, "language"), "fr", "the run switched to French")
Pb.preflight()                                   -- started again after a /reload on the way
eq(PartoutProbeDB.publier.lang, "en", "  started again, it keeps the language the first start found")
Pb.G.readyAt = nil
steps[2].run()
WoW.advance(3)
steps[2].leave("stopped")
eq(rawget(ParsePartoutDB, "language"), "en", "Stop: the language as found")
check(not PP.GroupesDemo.Active(), "  the demo ended")
-- Stop while a wait settles, too.
Pb.preflight()
steps[2].run()
WoW.advance(3)
steps[3].leave("stopped")
eq(rawget(ParsePartoutDB, "language"), "en", "Stop while settling: the language as found")
check(not PP.GroupesDemo.Active(), "  the demo ended")

-- Codex on bc75daf. Stop drops what a setup still had queued: the form never
-- opens afterwards, on any board.
local function stepOf(prefix)
    for i, st in ipairs(steps) do if st.text:sub(1, #prefix) == prefix then return i, st end end
end
local _, pleinStep = stepOf("Press Run: French, /pp demo plein")
local _, postStep = stepOf("Press Run: post the listing")
local _, raid10Step = stepOf("Press Run: /pp demo raid 10")
local _, joinStep = stepOf("Press Run: two join")
Pb.preflight()
pleinStep.run()
pleinStep.leave("stopped")
WoW.advance(3)
check(not PP.GroupesDemo.Active(), "Stop at once: the demo ended")
check(not (form() and form():IsShown()), "  and the queued open did nothing")
-- The page closed under a setup (the demo ends with it): its queued open
-- never reaches the live board.
Pb.preflight()
pleinStep.run()
PP.GroupesDemo.Stop()
WoW.advance(3)
check(not (form() and form():IsShown()), "the demo ended under a setup: its queued open does nothing")
-- A demo started outside the run (/pp demo by hand): not the run's, so the
-- setups leave it alone.
Pb.preflight()
pleinStep.run()
WoW.advance(3)
SlashCmdList.PARSEPARTOUT("demo raid 10")
WoW.advance(2)
eq(joinStep.run(), "not done: the probe's demo isn't running (Back to a step that starts one, or Stop)",
    "a demo started by hand isn't the run's: the setups leave it alone")
PP.GroupesDemo.Stop()
WoW.advance(2)
PP.GroupesForm.Close()
-- The run's demo running, its form closed (Annuler): the wait never passes.
Pb.preflight()
pleinStep.run()
WoW.advance(3)
PP.GroupesForm.Close()
local fullWait = steps[select(1, stepOf("Press Run: French, /pp demo plein")) + 1]
Pb.G.readyAt = GetTime() - 1
local okF, whyF = fullWait.wait()
check(not okF, "the demo's form closed: the wait doesn't pass")
eq(whyF, "the demo's form isn't shown", "  and says why")
Pb.restore()
-- A setup's queued actions never reach the next setup's demo: two joins
-- queued, then a raid of 10 started at once.
Pb.preflight()
pleinStep.run()
WoW.advance(3)
joinStep.run()
raid10Step.run()
local raidWait = steps[select(1, stepOf("Press Run: /pp demo raid 10")) + 1]
local okW, sW
for _ = 1, 15 do
    WoW.advance(1)
    okW, sW = raidWait.wait()
    if okW then break end
end
check(okW and sW:find("10/20", 1, true) ~= nil, "the earlier joins never reach the raid's demo [" .. tostring(sW) .. "]")
raidWait.leave("done")
-- The demo ended (the page closed) and a live draft opened: the setups and
-- the post act on nothing, and the wait never passes.
PP.GroupesDemo.Stop()
WoW.advance(2)
PP.GroupesForm.OpenPublish(false)
WoW.advance(2)
check(form():IsShown(), "a live draft open")
local before = #WoW.addonSent
eq(postStep.run(), "not done: the probe's demo isn't running (Back to a step that starts one, or Stop)",
    "the post step refuses the live board")
eq(joinStep.run(), "not done: the probe's demo isn't running (Back to a step that starts one, or Stop)",
    "  as does every setup that starts no demo")
WoW.advance(8)
eq(#WoW.addonSent, before, "  nothing sent")
check(not PP.GroupesLive.Source().core().Model().mine, "  no listing of the player's on the live board")
local afterPost = steps[select(1, stepOf("Press Run: post the listing")) + 1]
Pb.G.readyAt = GetTime() - 1
local okL, whyL = afterPost.wait()
check(not okL, "a wait on the live form doesn't pass")
eq(whyL, "not done: the probe's demo isn't running (Back to a step that starts one, or Stop)", "  and says why")
check(not afterPost.check(), "  Done by hand fails: nothing observed")
PP.GroupesForm.Close()
Pb.restore()

-- Nothing in chat but what the demo prints.
local chat = newChat()
for _, l in ipairs(chat) do check(not l:find("publier", 1, true), "no probe line in chat: " .. l) end

done("test_probe_publier")
