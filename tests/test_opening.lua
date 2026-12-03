-- Our tab always second, right under the Chat tab, which never moves: the
-- Roster tab (and every tab under it) goes one slot down, and back when our
-- tab hides (#29). Each point keeps its shape and offsets, only the frame it
-- hangs from changes, so a skin's layout is kept (#32). "Ouvrir la
-- fenêtre de guilde sur l'annuaire" (#24), off by default, makes the
-- directory the default view: the guild window opens on it (also when the
-- guild's club arrives after the window opened). Nothing of CommunitiesFrame
-- is written (the harness's model fails any write).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

CLASS_ICON_TCOORDS = { WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 } }
RAID_CLASS_COLORS = { WARRIOR = { colorStr = "ffc69b6d" }, MAGE = { colorStr = "ff3fc7eb" } }

local PP = loadAddon()
local T = PP.GuildTab
local cf = newCommunitiesFrame()
WoW.fire("ADDON_LOADED", "Blizzard_Communities")
cf:UpdateCommunitiesTabs()
WoW.advance(0)
local tab = T._test.tab()
local chat, roster = cf.ChatTab, cf.RosterTab
-- WowTestKit #89 (fixed after our pin): the pinned kit's GetNumPoints
-- answers nil; the Roster tab's points are read through it.
roster.GetNumPoints = function(self) return #self._points end

local NAMES = { [cf] = "frame", [tab] = "ours", [chat] = "chat", [roster] = "roster", [cf.GuildInfoTab] = "info" }
local function at(w)
    local p = w._points
    if #p ~= 1 then return #p .. " points" end
    return table.concat({ p[1][1], NAMES[p[1][2]] or "?", p[1][3], p[1][4], p[1][5] }, " ")
end
-- Every point, in order.
local function all(w)
    local out = {}
    for _, p in ipairs(w._points) do
        out[#out + 1] = table.concat({ p[1], NAMES[p[2]] or "?", p[3], p[4], p[5] }, " ")
    end
    return table.concat(out, " + ")
end
-- Where CommunitiesFrame.xml puts them.
local CHAT, ROSTER = "TOPLEFT frame TOPRIGHT 0 -36", "TOPLEFT chat BOTTOMLEFT 0 -20"
-- Ours / the Roster tab / the Chat tab.
local function layout() return at(tab) .. " / " .. at(roster) .. " / " .. at(chat) end
local SECOND = ROSTER .. " / TOPLEFT ours BOTTOMLEFT 0 -20 / " .. CHAT
-- What opening the window does: Blizzard's OnShow sets its own view (its
-- SetDisplayMode hook hides ours), then our OnShow hook; a frame later, ours.
local function open()
    cf:Hide()
    cf:Show()
    cf:SetDisplayMode("ROSTER")
    cf:UpdateCommunitiesTabs()
end

-- Off by default (the owner, 2026-12-02: the player's decision): Blizzard's
-- view. Our tab second all the same (#29), the others still under the Roster tab.
eq(PP.db.openOnDirectory, false, "off by default")
eq(rawget(ParsePartoutDB, "openOnDirectory"), nil, "  nothing saved")
open()
WoW.advance(0)
check(not T.IsShown(), "the window opens on Blizzard's view")
eq(layout(), SECOND, "  our tab second: where the Roster tab was, the Roster tab under ours, the Chat tab first")
check(cf.GuildBenefitsTab._points[1][2] == roster, "  the Benefits tab still under the Roster tab")

-- On: the same tabs, the directory the default view.
PP.Settings.SetOpenOnDirectory(true)
eq(rawget(ParsePartoutDB, "openOnDirectory"), true, "on: saved")
eq(layout(), SECOND, "  the same tabs")
check(not T.IsShown(), "  the view doesn't change before the window opens")

-- Opening the window: the directory, a frame later.
open()
check(not T.IsShown(), "opening: not before Blizzard's view is set")
WoW.advance(0)
check(T.IsShown(), "  then the directory")
eq(PP.Annuaire.HostKind(), "guild", "  in the guild window")
check(tab:GetChecked() and not roster:GetChecked() and not chat:GetChecked(), "  our tab checked, Blizzard's not")
-- Blizzard's tabs stay one click away.
cf:clickTab("RosterTab", "CHAT")
check(not T.IsShown(), "a Blizzard tab goes back to its view")
-- The window closed in the frame it opened: nothing moves, /pp's window stays.
SlashCmdList.PARSEPARTOUT("")
check(PP.Window.IsShown(), "/pp's window open")
open()
cf:Hide()
WoW.advance(0)
check(PP.Window.IsShown() and PP.Annuaire.HostKind() == "window", "  closed in the same frame: the directory stays in /pp's window")
PP.Window.Hide()
cf:Show()
-- Blizzard laying its tabs out again: ours stays second, nothing moves twice.
cf:UpdateCommunitiesTabs()
WoW.advance(0)
eq(layout(), SECOND, "a re-layout keeps ours second")

-- A community selected: no tab, the Roster tab back; the guild again: second again.
cf:selectClub(false)
WoW.advance(0)
check(not tab:IsShown(), "a community: no tab")
eq(at(roster) .. " / " .. at(chat), ROSTER .. " / " .. CHAT, "  the Roster tab back where Blizzard put it")
-- (Blizzard lays its tabs out in its own OnShow, before ours runs.)
cf:Hide()
cf:UpdateCommunitiesTabs()
cf:Show()
WoW.advance(0)
check(not T.IsShown(), "  opening on a community shows Blizzard's view")
cf:selectClub(true)
WoW.advance(0)
eq(layout(), SECOND, "the guild again: ours second")
check(T.IsShown(), "  and the guild's first view of that opening is the directory")
cf:selectClub(false)
cf:selectClub(true)
WoW.advance(0)
check(not T.IsShown(), "  once only: the guild again in the same opening, Blizzard's view")

-- The session's first open (Codex, #25): no club yet, so Blizzard shows Chat
-- with no club; a moment later CLUB_ADDED selects the guild and lays the tabs
-- out again. The directory still opens.
local function coldOpen()
    cf:Hide()
    cf:selectClub(false)
    cf:Show()
    WoW.advance(0)
    WoW.advance(1)
end
coldOpen()
check(not T.IsShown() and not tab:IsShown(), "first open, no club yet: Blizzard's view")
cf:selectClub(true)
check(not T.IsShown(), "  the guild arrives: not before Blizzard's view is set")
WoW.advance(0)
check(T.IsShown(), "  then the directory")
-- A side tab clicked meanwhile settles it: Blizzard's view stays.
coldOpen()
cf:clickTab("ChatTab", "CHAT")
cf:selectClub(true)
WoW.advance(0)
check(not T.IsShown(), "  a Blizzard tab clicked before the guild arrives: Blizzard's view")
-- Closed before the guild arrives: nothing opens.
coldOpen()
cf:Hide()
cf:selectClub(true)
WoW.advance(0)
check(not T.IsShown(), "  closed before the guild arrives: nothing")
-- The option turned off while the opening waits: Blizzard's view.
coldOpen()
PP.Settings.SetOpenOnDirectory(false)
cf:selectClub(true)
WoW.advance(0)
check(not T.IsShown(), "  the option off before the guild arrives: Blizzard's view")
PP.Settings.SetOpenOnDirectory(true)
-- Off then on again before the guild arrives: this opening is settled.
coldOpen()
PP.Settings.SetOpenOnDirectory(false)
PP.Settings.SetOpenOnDirectory(true)
cf:selectClub(true)
WoW.advance(0)
check(not T.IsShown(), "  off and on again before the guild arrives: Blizzard's view, the next opening's")
-- As Blizzard does it: its tabs laid out inside its own OnShow, before our
-- hook runs, and not again. The directory a frame later all the same.
cf:Hide()
cf:UpdateCommunitiesTabs()
cf:Show()
WoW.advance(0)
check(T.IsShown(), "Blizzard's layout inside its OnShow: the directory a frame later")
-- The opening alone owes it, whatever lays the tabs out: no layout at all
-- after the window shows, the directory all the same.
cf:Hide()
cf:UpdateCommunitiesTabs()
WoW.advance(0)
cf:Show()
WoW.advance(0)
check(T.IsShown(), "  no layout after the window shows: the directory all the same")
-- A Blizzard tab clicked in the opening's first frame: its view.
cf:Hide()
cf:UpdateCommunitiesTabs()
cf:Show()
cf:clickTab("RosterTab", "CHAT")
WoW.advance(0)
check(not T.IsShown(), "  a Blizzard tab clicked in that frame: its view")

-- Outside Parse Partout: nothing of ours, the Roster tab back.
WoW.guild.name = "Autre Guilde"
PP.Roster.Update()
WoW.advance(2)
open()
WoW.advance(0)
check(not tab:IsShown() and not T.IsShown(), "another guild: no tab, Blizzard's view")
eq(at(roster) .. " / " .. at(chat), ROSTER .. " / " .. CHAT, "  the Roster tab back")
WoW.guild.name = "Parse Partout"
PP.Roster.Update()
WoW.advance(2)
cf:UpdateCommunitiesTabs()
WoW.advance(0)
eq(layout(), SECOND, "back in Parse Partout: ours second again")

-- Off again: the window opens on Blizzard's view, our tab still second.
PP.Settings.SetOpenOnDirectory(false)
eq(rawget(ParsePartoutDB, "openOnDirectory"), nil, "off again: nothing saved (the default)")
eq(layout(), SECOND, "  our tab still second")
open()
WoW.advance(0)
check(not T.IsShown(), "  the window opens on Blizzard's view")

-- A skin's place for the Roster tab (Codex, #25): the one read when we move
-- it, not when the addon loaded, and the one put back when ours hides.
cf:selectClub(false)
WoW.advance(0)
roster:ClearAllPoints()
roster:SetPoint("TOPLEFT", chat, "BOTTOMLEFT", 2, -24)
cf:selectClub(true)
WoW.advance(0)
eq(at(tab), "TOPLEFT chat BOTTOMLEFT 2 -24", "a skin's place for the Roster tab: ours takes it")
cf:UpdateCommunitiesTabs()
WoW.advance(0)
cf:selectClub(false)
WoW.advance(0)
eq(at(roster), "TOPLEFT chat BOTTOMLEFT 2 -24", "  ours hidden, after a re-layout: the Roster tab back at the skin's place")
-- No place of the Roster tab to take (a client without it laid out): ours
-- right under Chat.
roster:ClearAllPoints()
cf:selectClub(true)
WoW.advance(0)
eq(at(tab), "TOPLEFT chat BOTTOMLEFT 0 -20", "no Roster place to take: ours right under Chat")
cf:selectClub(false)
WoW.advance(0)
roster:SetPoint("TOPLEFT", chat, "BOTTOMLEFT", 0, -20)
cf:selectClub(true)
WoW.advance(0)
eq(layout(), SECOND, "  laid out again: ours second, the Roster tab under it")

-- A skin's layout (#32, AltStable #607): each point keeps its shape and its
-- offsets; only the frame it hangs from changes, Chat to ours and back.
-- EllesmereUI's chain, 10 px apart: the same gap under ours.
cf:selectClub(false)
WoW.advance(0)
roster:ClearAllPoints()
roster:SetPoint("TOPLEFT", chat, "BOTTOMLEFT", 0, -10)
cf:selectClub(true)
eq(at(tab) .. " / " .. at(roster), "TOPLEFT chat BOTTOMLEFT 0 -10 / TOPLEFT ours BOTTOMLEFT 0 -10",
   "(at once, before the next frame's placement)")
WoW.advance(0)
eq(at(tab) .. " / " .. at(roster), "TOPLEFT chat BOTTOMLEFT 0 -10 / TOPLEFT ours BOTTOMLEFT 0 -10",
   "EllesmereUI's 10 px gap: ours takes the Roster tab's place, the Roster tab the same gap under ours")
cf:UpdateCommunitiesTabs()
WoW.advance(0)
eq(at(tab) .. " / " .. at(roster), "TOPLEFT chat BOTTOMLEFT 0 -10 / TOPLEFT ours BOTTOMLEFT 0 -10", "  a re-layout: unchanged")
-- Its one-time pass, run after our move, tightens the Roster tab under ours:
-- the gap stays, also back under Chat.
roster:ClearAllPoints()
roster:SetPoint("TOPLEFT", tab, "BOTTOMLEFT", 0, -6)
cf:UpdateCommunitiesTabs()
WoW.advance(0)
eq(at(tab) .. " / " .. at(roster), "TOPLEFT chat BOTTOMLEFT 0 -6 / TOPLEFT ours BOTTOMLEFT 0 -6",
   "  a gap a skin set under ours: kept, and the first gap follows it (Codex, #33)")
cf:selectClub(false)
WoW.advance(0)
eq(at(roster), "TOPLEFT chat BOTTOMLEFT 0 -6", "  ours hidden: the Roster tab back under Chat, that gap kept")
-- ElvUI lays the tabs out again on each UpdateCommunitiesTabs, 1 px apart:
-- the Roster tab under Chat again while ours shows.
cf:selectClub(true)
WoW.advance(0)
roster:ClearAllPoints()
roster:SetPoint("TOPLEFT", chat, "BOTTOMLEFT", 0, -1)
cf:UpdateCommunitiesTabs()
WoW.advance(0)
eq(at(tab) .. " / " .. at(roster), "TOPLEFT chat BOTTOMLEFT 0 -1 / TOPLEFT ours BOTTOMLEFT 0 -1",
   "ElvUI's re-layout while ours shows: ours second again, at its gap")
-- A row: ours second in it.
cf:selectClub(false)
WoW.advance(0)
roster:ClearAllPoints()
roster:SetPoint("LEFT", chat, "RIGHT", 4, 0)
cf:selectClub(true)
WoW.advance(0)
eq(at(tab) .. " / " .. at(roster), "LEFT chat RIGHT 4 0 / LEFT ours RIGHT 4 0", "a skin's row: ours second in it")
cf:selectClub(false)
WoW.advance(0)
eq(at(roster), "LEFT chat RIGHT 4 0", "  ours hidden: the row as it was")
-- A Roster tab a skin hung from anything but Chat: never moved. Ours goes
-- under the lowest shown side tab, by its bottom edge (Codex, #33: under
-- Chat, it overlapped a Roster tab the skin put just below). The kit has no
-- layout: the edges are given.
roster:ClearAllPoints()
roster:SetPoint("TOPLEFT", cf, "TOPRIGHT", 0, -80)
cf:selectClub(true)
WoW.advance(0)
eq(at(roster), "TOPLEFT frame TOPRIGHT 0 -80", "a Roster tab hung from the window: left alone")
eq(at(tab), "TOPLEFT chat BOTTOMLEFT 0 -20", "  before any layout (no edges): ours under Chat")
local play = cf.GuildPreferredPlaySettingsTab
local bottoms = { [chat] = 632, [roster] = 568, [cf.GuildBenefitsTab] = 504, [cf.GuildInfoTab] = 440, [play] = 300 }
for t, b in pairs(bottoms) do t.GetBottom = function() return b end end
cf:UpdateCommunitiesTabs()
WoW.advance(0)
eq(at(roster), "TOPLEFT frame TOPRIGHT 0 -80", "  laid out: the Roster tab still left alone")
eq(at(tab), "TOPLEFT info BOTTOMLEFT 0 -20", "  ours under the lowest shown tab (not the hidden Preferred Play)")
local gsTab = CreateFrame("CheckButton", nil, UIParent)
gsTab.GetBottom = function() return 376 end
NAMES[gsTab] = "guildspy"
rawset(_G, "GuildSpy", { UI = { tab = gsTab } })
cf:UpdateCommunitiesTabs()
WoW.advance(0)
eq(at(tab), "TOPLEFT guildspy BOTTOMLEFT 0 -20", "  GuildSpy's tab lower still: ours under it")
rawset(_G, "GuildSpy", nil)
cf:selectClub(false)
WoW.advance(0)
eq(at(roster), "TOPLEFT frame TOPRIGHT 0 -80", "  ours hidden: still left alone")
-- Tied to Chat and to the window at once (Codex, #33): moving the Chat point
-- alone would stretch it. Left as it is, both points; ours under the lowest.
roster:ClearAllPoints()
roster:SetPoint("TOPLEFT", chat, "BOTTOMLEFT", 0, -10)
roster:SetPoint("BOTTOMRIGHT", cf, "TOPRIGHT", 32, -110)
local MIXED = "TOPLEFT chat BOTTOMLEFT 0 -10 + BOTTOMRIGHT frame TOPRIGHT 32 -110"
cf:selectClub(true)
WoW.advance(0)
eq(all(roster), MIXED, "a Roster tab tied to Chat and to the window: both points kept")
eq(at(tab), "TOPLEFT info BOTTOMLEFT 0 -20", "  ours under the lowest shown tab")
cf:selectClub(false)
WoW.advance(0)
eq(all(roster), MIXED, "  ours hidden: both points still kept")
-- A skin ties the Roster tab to the window too after our move: its point on
-- ours goes back to Chat, so ours hangs from nothing that hangs from it.
roster:ClearAllPoints()
roster:SetPoint("TOPLEFT", chat, "BOTTOMLEFT", 0, -20)
cf:selectClub(true)
WoW.advance(0)
eq(at(roster), "TOPLEFT ours BOTTOMLEFT 0 -20", "(second again)")
roster:SetPoint("BOTTOMRIGHT", cf, "TOPRIGHT", 32, -120)
bottoms[roster] = 100
roster.GetBottom = function() return 100 end
cf:UpdateCommunitiesTabs()
WoW.advance(0)
eq(all(roster), "TOPLEFT chat BOTTOMLEFT 0 -20 + BOTTOMRIGHT frame TOPRIGHT 32 -120",
   "tied to the window after our move: its point on ours back on Chat, the skin's kept")
eq(at(tab), "TOPLEFT roster BOTTOMLEFT 0 -20", "  ours under the lowest tab, the Roster tab now, which no longer hangs from ours")
for t in pairs(bottoms) do t.GetBottom = nil end
cf:selectClub(false)
WoW.advance(0)
roster:ClearAllPoints()
roster:SetPoint("TOPLEFT", chat, "BOTTOMLEFT", 0, -20)
cf:selectClub(true)
WoW.advance(0)
eq(layout(), SECOND, "Blizzard's layout again: ours second")

-- Its box on the options page, under "Afficher les mains".
PP.Settings.SetOpenOnDirectory(true)
PP.Options._test.panel:Show()
local box = PP.Options._test.openOnDirectory
check(box:GetChecked() == true, "the options page's box: ticked once on")
if type(box.text) == "table" then eq(box.text:GetText(), "Ouvrir la fenêtre de guilde sur l'annuaire", "  labelled in French") end
box:SetChecked(false)
box:GetScript("OnClick")(box)
eq(rawget(ParsePartoutDB, "openOnDirectory"), nil, "  unticking it turns it off")
check(not box:GetChecked(), "  and the box stays unticked")
eq(layout(), SECOND, "  our tab stays second")
-- Ticked with the guild window open on Blizzard's view (Codex, #25): the tab
-- moves at once, the view only from the next opening. (Opened with no
-- layout after it shows: nothing else settles the opening.)
cf:Hide()
cf:UpdateCommunitiesTabs()
WoW.advance(0)
cf:Show()
WoW.advance(0)
check(cf:IsShown() and not T.IsShown(), "  (the window open on Blizzard's view, the option off)")
box:SetChecked(true)
box:GetScript("OnClick")(box)
eq(rawget(ParsePartoutDB, "openOnDirectory"), true, "  ticking it turns it back on")
eq(layout(), SECOND, "  the same tabs")
WoW.advance(0)
check(not T.IsShown(), "  the open window keeps Blizzard's view")
open()
WoW.advance(0)
check(T.IsShown(), "  the next opening: the directory")
PP.Options._test.panel:Hide()

done("test_opening")
