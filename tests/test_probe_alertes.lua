-- PartoutProbe's chef and candidat procedures (Tools/PartoutProbe/Alertes.lua,
-- #6, PR D's acceptance run on two clients): each wait completes on what its
-- own client has when the other client did its part, and each check passes
-- then. The other client is played by its messages (as the wire carries
-- them). Steps that need a real group, a /reload or a logoff are left to the
-- game. Names are invented.
-- Runs locally only (ForeverProbe is private; CI skips it).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

CLASS_ICON_TCOORDS = { WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 },
                       PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, DRUID = { 0.7421875, 0.98828125, 0, 0.25 } }
RAID_CLASS_COLORS = { WARRIOR = { colorStr = "ffc69b6d" }, MAGE = { colorStr = "ff3fc7eb" },
                      PRIEST = { colorStr = "ffffffff" }, DRUID = { colorStr = "ffff7c0a" } }

local ACTIVITIES = {
    [799] = { fullName = "Les Mortemines", shortName = "Mortemines", categoryID = 2, maxNumPlayers = 5,
              minLevel = 0, minLevelSuggestion = 15, orderIndex = 1 },
    [808] = { fullName = "Zul’Farrak", shortName = "", categoryID = 2, maxNumPlayers = 5,
              minLevel = 0, minLevelSuggestion = 44, orderIndex = 2 },
}
local DENISE, FELIX = "Player-1-0000D0E1", "Player-1-0000F311"
PlaySound = function() end
for i = 1, 12 do
    _G["GameTooltipTextLeft" .. i] = { GetText = function() return GameTooltip._lines and GameTooltip._lines[i] end }
end

local finder, PP, P
local function fresh()
    WoW.reset({ releaseNames = true })
    WoW.newGameTooltip()
    WoW.locale = "frFR"
    WoW.roles = { false, false, true }
    WoW.class = "MAGE"
    for id, a in pairs(ACTIVITIES) do WoW.activities[id] = a end
    table.insert(WoW.guild.members, { name = "Denise Roy", rank = 3, level = 38, class = "PRIEST", online = true, guid = DENISE })
    table.insert(WoW.guild.members, { name = "Félix Gagnon", rank = 3, level = 50, class = "WARRIOR", online = true, guid = FELIX })
    WoW.addonMeta["X-Dev"] = "1"
    ParsePartout, ParsePartoutDB, PartoutProbeDB = nil, nil, nil
    WoW.ldb, WoW.ldbi = nil, nil
    finder = newLFGParentFrame()
    PP = loadAddon()
    WoW.advance(2)
    loadForeverProbe()
    P = loadPartoutProbe()
    newChat()
    -- LibDBIcon's own OnEnter, which the double leaves out: the data
    -- object's tooltip on GameTooltip.
    local b = WoW.ldbi.buttons.ParsePartout
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_NONE")
        self.dataObject.OnTooltipShow(GameTooltip)
        GameTooltip:Show()
    end)
    return P.alertes
end
local function from(name, kind, m, channel)
    WoW.fire("CHAT_MSG_ADDON", "ParsePartout", ParsePartout.Groupes.Line(kind, m), channel or "GUILD", name, name, 0, 0, "", 0)
    WoW.advance(1)
end
local function core() return PP.GroupesLive.Core() end
local function gl(id, activity, need)
    return { id = id, rev = id, kind = "d", activity = activity, need = need or { t = 0, h = 1, d = 2 }, size = 2,
             minLevel = 0, age = 0, note = "" }
end
local function shown()                          -- the board as the client sizes it
    WoW.advance(1)
    local panel = PP.GroupesPanel._test.panel()
    panel.scroll:SetHeight(400)
    PP.GroupesPanel.Redraw(false)
end
local function mapClick()
    local b = WoW.ldbi.buttons.ParsePartout
    b:GetScript("OnClick")(b, "LeftButton")
    WoW.advance(1)
end
-- A step's wait, polled as the panel does (once a second).
local function waits(st, label)
    local ok, d
    for _ = 1, 10 do
        ok, d = st.wait()
        if ok then break end
        WoW.advance(1)
    end
    check(ok, label .. " [" .. tostring(d) .. "]")
    return ok
end
local function checks(st, label)
    local ok, d = st.check()
    check(ok, label .. " [" .. tostring(d) .. "]")
end
local function link(line) return line and line:match("|H(addon:ParsePartout:g:%d+)|h") end

--------------------------------------------------------------------------------
-- chef, on A (the player leads; Denise Roy is B)
--------------------------------------------------------------------------------

local A = fresh()
check(A ~= nil, "Alertes.lua loads with the probe (its TOC line)")
local chef = A.chef
local ok, why = chef[1].run()
check(ok, "chef: the first step passes in Parse Partout, solo, the line and sound on [" .. tostring(why) .. "]")
PP.Settings.SetGroupSound(false)
check(not chef[1].run(), "  not with the sound off")
PP.Settings.SetGroupSound(true)

check(core().List({ kind = "d", activity = 808, need = { t = 0, h = 1, d = 2 }, minLevel = 0, note = "" }), "A posts")
waits(chef[2], "chef 2: the listing, the finder closed")
local id1 = core().Model().mine.id

from("Denise Roy", "GA", { id = id1, op = 10, role = "h", note = "" }, "WHISPER")
local line1 = newChat()[1]
waits(chef[3], "chef 3: B's application")
checks(chef[3], "  one line, the button's count")
eq(chef[3].screenshot, "chef applicant line", "  screenshotted")

chef[5].run()
checks(chef[5], "chef 5: the tooltip's line and the left-click's")
chef[5].leave("done")

WoW.clickLink(link(line1), "RightButton")
shown()
waits(chef[6], "chef 6: [Voir] (right button): at B's row, the count gone")

finder:Hide()
check(not chef[7].wait(), "chef 7: B's first application still pending: waiting")
from("Denise Roy", "GW", { id = id1, op = 10 }, "WHISPER")
from("Denise Roy", "GA", { id = id1, op = 12, role = "h", note = "" }, "WHISPER")
waits(chef[7], "chef 7: B's new application")
checks(chef[7], "  no second line, one applicant, the button's 1")

mapClick()
shown()
waits(chef[8], "chef 8: the button's left-click: at B's row")

chef[9].when()
finder:Hide()
check(not chef[9].wait(), "chef 9: the finder closed first")
WoW.shift = true
mapClick()
WoW.shift = false
waits(chef[9], "  Shift + left-click: the board, no target")

finder:Hide()
mapClick()
waits(chef[10], "chef 10: nothing new: the directory")
checks(chef[10], "  count 0")
_G.ParsePartoutWindow:Hide()

chef[11].when()
WoW.combat = true
WoW.clickLink(link(line1))
WoW.advance(1)
waits(chef[11], "chef 11: in combat, the finder closed: refused with the line")
checks(chef[11], "  the finder stays closed")
WoW.combat = nil

PP.FinderTab.Open()
shown()
core().Decline(DENISE)
waits(chef[12], "chef 12: Refuser")

core().TakeDown()
WoW.advance(1)
check(not chef[13].wait(), "chef 13: the listing taken down: waiting")
check(core().List({ kind = "d", activity = 808, need = { t = 0, h = 1, d = 1 }, minLevel = 0, note = "" }), "  a listing of two spots")
WoW.advance(1)
local _, d13 = chef[13].wait()
check(d13:find("one spot", 1, true) ~= nil, "  two spots: asks for one [" .. tostring(d13) .. "]")
core().TakeDown()
WoW.advance(1)
check(core().List({ kind = "d", activity = 808, need = { t = 0, h = 1, d = 0 }, minLevel = 0, note = "" }), "  one spot")
finder:Hide()
waits(chef[13], "  then it passes")
local id2 = core().Model().mine.id

from("Denise Roy", "LF", { id = 700, rev = 700, kind = "d", activity = 0, roles = "h", age = 0, note = "" })
waits(chef[14], "chef 14: B available")

from("Denise Roy", "GA", { id = id2, op = 20, role = "h", note = "" }, "WHISPER")
waits(chef[16], "chef 16: B's application to the new listing")
checks(chef[16], "  a second line, the button's 1")

PP.FinderTab.Open()
shown()
core().Invite(DENISE)
shown()
waits(chef[17], "chef 17: Inviter")
checks(chef[17], "  an invited row has no Inviter")

eq(chef[21].button, "Turn off", "chef 21: the switch's button")
chef[21].run()
checks(chef[21], "  off: no count anywhere")
chef[22].run()
checks(chef[22], "chef 22: on again")
finder:Hide()

--------------------------------------------------------------------------------
-- candidat, on B (the player applies; Félix Gagnon is A)
--------------------------------------------------------------------------------

local B = fresh()
local cand = B.candidat
ok, why = cand[1].run()
check(ok, "candidat: the first step passes in Parse Partout, solo [" .. tostring(why) .. "]")

from("Félix Gagnon", "GL", gl(100, 799))
waits(cand[2], "candidat 2: A's listing counted")
checks(cand[2], "  on the button")
eq(PartoutProbeDB.alertes.leader, FELIX, "  A remembered for after a /reload")

PP.FinderTab.Open()
shown()
waits(cand[3], "candidat 3: the board shown, the count gone")

local key = FELIX .. "/L"
check(core().Apply(key, "d", ""), "B applies")
waits(cand[4], "candidat 4: the application")

core().Withdraw(key)
WoW.advance(11)
check(not cand[5].wait(), "candidat 5: withdrawn: waiting")
check(core().Apply(key, "d", ""), "  B applies again")
waits(cand[5], "  the new application")

finder:Hide()
local app = core()._test.apps()[key]
from("Félix Gagnon", "GR", { id = 100, op = app.op, code = "d" }, "WHISPER")
waits(cand[6], "candidat 6: A's refusal counted")
checks(cand[6], "  on the button")

PP.FinderTab.Open()
shown()
waits(cand[7], "candidat 7: the answer shown: the count gone")

finder:Hide()
check(not cand[8].wait(), "candidat 8: A's first listing still up: waiting")
from("Félix Gagnon", "GX", { id = 100, reason = "x" })
check(not cand[8].wait(), "candidat 8: A's listing taken down: waiting")
from("Félix Gagnon", "GL", gl(200, 799, { t = 0, h = 0, d = 1 }))
waits(cand[8], "  A's new listing")
eq(PartoutProbeDB.alertes.id2, 200, "  its id remembered for after the /reload")
check(cand[9].reload == true, "candidat 9: the /reload")
waits(cand[10], "candidat 10: A's listing there (the query, here already known)")

check(core().RaiseFlag({ kind = "d", activity = 0, roles = "d", note = "" }), "B makes itself available")
waits(cand[11], "candidat 11: available, the finder closed")

-- Each wait has a timeout, each screenshot a label of its procedure.
for name, steps in pairs({ chef = chef, candidat = cand }) do
    for i, st in ipairs(steps) do
        if st.wait then check((st.timeout or 0) > 0, name .. " " .. i .. ": a wait with a timeout") end
        if st.screenshot then check(st.screenshot:find("^" .. name .. " ") ~= nil, name .. " " .. i .. ": its screenshot's label") end
    end
end

done("test_probe_alertes")
