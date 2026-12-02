-- "Ouvrir la fenêtre de guilde sur l'annuaire" (#24): on by default; the
-- guild window opens on the directory (also when the guild's club arrives
-- after the window opened) and our tab comes second, right under the Chat
-- tab, which never moves: the Roster tab (and every tab under it) goes one
-- slot down. Its anchor, read just before the move, goes back when the option
-- is off or our tab hides. Nothing of CommunitiesFrame is written (the
-- harness's model fails any write).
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

local NAMES = { [cf] = "frame", [tab] = "ours", [chat] = "chat", [roster] = "roster", [cf.GuildInfoTab] = "info" }
local function at(w)
    local p = w._points
    if #p ~= 1 then return #p .. " points" end
    return table.concat({ p[1][1], NAMES[p[1][2]] or "?", p[1][3], p[1][4], p[1][5] }, " ")
end
-- Where CommunitiesFrame.xml puts them.
local CHAT, ROSTER = "TOPLEFT frame TOPRIGHT 0 -36", "TOPLEFT chat BOTTOMLEFT 0 -20"
-- Ours / the Roster tab / the Chat tab.
local function layout() return at(tab) .. " / " .. at(roster) .. " / " .. at(chat) end
local SECOND = ROSTER .. " / TOPLEFT ours BOTTOMLEFT 0 -20 / " .. CHAT
local BLIZZARD = "TOPLEFT info BOTTOMLEFT 0 -20 / " .. ROSTER .. " / " .. CHAT
-- What opening the window does: Blizzard's OnShow sets its own view (its
-- SetDisplayMode hook hides ours), then our OnShow hook; a frame later, ours.
local function open()
    cf:Hide()
    cf:Show()
    cf:SetDisplayMode("ROSTER")
    cf:UpdateCommunitiesTabs()
end

-- On by default: our tab second from the start, nothing saved.
eq(PP.db.openOnDirectory, true, "on by default")
eq(rawget(ParsePartoutDB, "openOnDirectory"), nil, "  nothing saved")
eq(layout(), SECOND, "  ours under the Chat tab, the Roster tab under ours")

-- Off: Blizzard's view, our tab last, Blizzard's tabs where they were.
PP.Settings.SetOpenOnDirectory(false)
eq(rawget(ParsePartoutDB, "openOnDirectory"), false, "off: saved")
open()
WoW.advance(0)
check(not T.IsShown(), "the window opens on Blizzard's view")
eq(layout(), BLIZZARD, "  our tab under the Info tab, Blizzard's where they were")

-- On: our tab second, the Roster tab a slot down, the others still under it.
PP.Settings.SetOpenOnDirectory(true)
eq(rawget(ParsePartoutDB, "openOnDirectory"), nil, "on again: nothing saved (the default)")
eq(layout(), SECOND, "  ours where the Roster tab was, the Roster tab under ours, the Chat tab first")
check(cf.GuildBenefitsTab._points[1][2] == roster, "  the Benefits tab still under the Roster tab")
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

-- Off again: everything back, and the window opens on Blizzard's view.
PP.Settings.SetOpenOnDirectory(false)
eq(rawget(ParsePartoutDB, "openOnDirectory"), false, "off again: saved")
eq(layout(), BLIZZARD, "  ours last, Blizzard's tabs back")
open()
WoW.advance(0)
check(not T.IsShown(), "  the window opens on Blizzard's view")

-- Off, the Roster tab is never touched: a skin that moved it keeps it there.
roster:ClearAllPoints()
roster:SetPoint("TOPLEFT", chat, "BOTTOMLEFT", 2, -24)
cf:UpdateCommunitiesTabs()
WoW.advance(0)
eq(at(roster), "TOPLEFT chat BOTTOMLEFT 2 -24", "off: the Roster tab left where a skin put it")
-- On again then off (Codex, #25): the skin's place is the one put back, read
-- when we move it, not when the addon loaded.
PP.Settings.SetOpenOnDirectory(true)
eq(at(tab), "TOPLEFT chat BOTTOMLEFT 2 -24", "  on again: ours takes the skin's place")
cf:UpdateCommunitiesTabs()
WoW.advance(0)
PP.Settings.SetOpenOnDirectory(false)
eq(at(roster), "TOPLEFT chat BOTTOMLEFT 2 -24", "  off again, after a re-layout: the Roster tab back at the skin's place")
roster:ClearAllPoints()
roster:SetPoint("TOPLEFT", chat, "BOTTOMLEFT", 0, -20)

-- Its box on the options page, under "Afficher les mains".
PP.Settings.SetOpenOnDirectory(true)
PP.Options._test.panel:Show()
local box = PP.Options._test.openOnDirectory
check(box:GetChecked() == true, "the options page's box: ticked (the default)")
if type(box.text) == "table" then eq(box.text:GetText(), "Ouvrir la fenêtre de guilde sur l'annuaire", "  labelled in French") end
box:SetChecked(false)
box:GetScript("OnClick")(box)
eq(rawget(ParsePartoutDB, "openOnDirectory"), false, "  unticking it turns it off")
check(not box:GetChecked(), "  and the box stays unticked")
eq(layout(), BLIZZARD, "  Blizzard's tabs back at once")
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
eq(rawget(ParsePartoutDB, "openOnDirectory"), nil, "  ticking it turns it back on")
eq(layout(), SECOND, "  ours second at once")
WoW.advance(0)
check(not T.IsShown(), "  the open window keeps Blizzard's view")
open()
WoW.advance(0)
check(T.IsShown(), "  the next opening: the directory")
PP.Options._test.panel:Hide()

done("test_opening")
