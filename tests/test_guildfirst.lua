-- "Ouvrir la fenêtre de guilde sur l'annuaire" (#24): on by default; the
-- guild window opens on the directory (also when the guild's club arrives
-- after the window opened) and our tab comes first, the Chat tab (and every
-- tab under it) one slot down. Its anchor, read just before the move, goes
-- back when the option is off or our tab hides. Nothing of CommunitiesFrame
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
local chat = cf.ChatTab

local function at(w)
    local p = w._points
    if #p ~= 1 then return #p .. " points" end
    local rel = p[1][2] == cf and "frame" or p[1][2] == tab and "ours" or p[1][2] == cf.GuildInfoTab and "info" or "?"
    return table.concat({ p[1][1], rel, p[1][3], p[1][4], p[1][5] }, " ")
end
local XML = "TOPLEFT frame TOPRIGHT 0 -36"
-- What opening the window does: Blizzard's OnShow sets its own view (its
-- SetDisplayMode hook hides ours), then our OnShow hook; a frame later, ours.
local function open()
    cf:Hide()
    cf:Show()
    cf:SetDisplayMode("ROSTER")
    cf:UpdateCommunitiesTabs()
end

-- On by default: our tab first from the start, nothing saved.
eq(PP.db.guildFirst, true, "on by default")
eq(rawget(ParsePartoutDB, "guildFirst"), nil, "  nothing saved")
eq(at(tab) .. " / " .. at(chat), XML .. " / TOPLEFT ours BOTTOMLEFT 0 -20", "  ours first, the Chat tab under it")

-- Off: Blizzard's view, our tab last, the Chat tab where it was.
PP.Settings.SetGuildFirst(false)
eq(rawget(ParsePartoutDB, "guildFirst"), false, "off: saved")
open()
WoW.advance(0)
check(not T.IsShown(), "the window opens on Blizzard's view")
eq(at(tab), "TOPLEFT info BOTTOMLEFT 0 -20", "  our tab under the Info tab")
eq(at(chat), XML, "  the Chat tab where Blizzard put it")

-- On: our tab first, the Chat tab a slot down, the others still under it.
PP.Settings.SetGuildFirst(true)
eq(rawget(ParsePartoutDB, "guildFirst"), nil, "on again: nothing saved (the default)")
eq(at(tab), XML, "  our tab where the Chat tab was")
eq(at(chat), "TOPLEFT ours BOTTOMLEFT 0 -20", "  the Chat tab under ours")
check(cf.RosterTab._points[1][2] == chat, "  the Roster tab still under the Chat tab")
check(not T.IsShown(), "  the view doesn't change before the window opens")

-- Opening the window: the directory, a frame later.
open()
check(not T.IsShown(), "opening: not before Blizzard's view is set")
WoW.advance(0)
check(T.IsShown(), "  then the directory")
eq(PP.Annuaire.HostKind(), "guild", "  in the guild window")
check(tab:GetChecked() and not cf.RosterTab:GetChecked() and not cf.ChatTab:GetChecked(), "  our tab checked, Blizzard's not")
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
-- Blizzard laying its tabs out again: ours stays first, nothing moves twice.
cf:UpdateCommunitiesTabs()
WoW.advance(0)
eq(at(tab) .. " / " .. at(chat), XML .. " / TOPLEFT ours BOTTOMLEFT 0 -20", "a re-layout keeps ours first")

-- A community selected: no tab, the Chat tab back; the guild again: first again.
cf:selectClub(false)
WoW.advance(0)
check(not tab:IsShown(), "a community: no tab")
eq(at(chat), XML, "  the Chat tab back where Blizzard put it")
-- (Blizzard lays its tabs out in its own OnShow, before ours runs.)
cf:Hide()
cf:UpdateCommunitiesTabs()
cf:Show()
WoW.advance(0)
check(not T.IsShown(), "  opening on a community shows Blizzard's view")
cf:selectClub(true)
WoW.advance(0)
eq(at(tab) .. " / " .. at(chat), XML .. " / TOPLEFT ours BOTTOMLEFT 0 -20", "the guild again: ours first")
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
PP.Settings.SetGuildFirst(false)
cf:selectClub(true)
WoW.advance(0)
check(not T.IsShown(), "  the option off before the guild arrives: Blizzard's view")
PP.Settings.SetGuildFirst(true)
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

-- Outside Parse Partout: nothing of ours, the Chat tab back.
WoW.guild.name = "Autre Guilde"
PP.Roster.Update()
WoW.advance(2)
open()
WoW.advance(0)
check(not tab:IsShown() and not T.IsShown(), "another guild: no tab, Blizzard's view")
eq(at(chat), XML, "  the Chat tab back")
WoW.guild.name = "Parse Partout"
PP.Roster.Update()
WoW.advance(2)
cf:UpdateCommunitiesTabs()
WoW.advance(0)
eq(at(tab), XML, "back in Parse Partout: ours first again")

-- Off again: everything back, and the window opens on Blizzard's view.
PP.Settings.SetGuildFirst(false)
eq(rawget(ParsePartoutDB, "guildFirst"), false, "off again: saved")
eq(at(chat), XML, "  the Chat tab back")
eq(at(tab), "TOPLEFT info BOTTOMLEFT 0 -20", "  ours last again")
open()
WoW.advance(0)
check(not T.IsShown(), "  the window opens on Blizzard's view")

-- Off, the Chat tab is never touched: a skin that moved it keeps it there.
chat:ClearAllPoints()
chat:SetPoint("TOPLEFT", cf, "TOPRIGHT", 2, -40)
cf:UpdateCommunitiesTabs()
WoW.advance(0)
eq(at(chat), "TOPLEFT frame TOPRIGHT 2 -40", "off: the Chat tab left where a skin put it")
-- On again then off (Codex, #25): the skin's place is the one put back, read
-- when we move it, not when the addon loaded.
PP.Settings.SetGuildFirst(true)
eq(at(tab), "TOPLEFT frame TOPRIGHT 2 -40", "  on again: ours takes the skin's place")
cf:UpdateCommunitiesTabs()
WoW.advance(0)
PP.Settings.SetGuildFirst(false)
eq(at(chat), "TOPLEFT frame TOPRIGHT 2 -40", "  off again, after a re-layout: the Chat tab back at the skin's place")
chat:ClearAllPoints()
chat:SetPoint("TOPLEFT", cf, "TOPRIGHT", 0, -36)

-- Its box on the options page, under "Afficher les mains".
PP.Settings.SetGuildFirst(true)
PP.Options._test.panel:Show()
local box = PP.Options._test.guildFirst
check(box:GetChecked() == true, "the options page's box: ticked (the default)")
if type(box.text) == "table" then eq(box.text:GetText(), "Ouvrir la fenêtre de guilde sur l'annuaire", "  labelled in French") end
box:SetChecked(false)
box:GetScript("OnClick")(box)
eq(rawget(ParsePartoutDB, "guildFirst"), false, "  unticking it turns it off")
check(not box:GetChecked(), "  and the box stays unticked")
eq(at(chat), XML, "  the Chat tab back at once")
box:SetChecked(true)
box:GetScript("OnClick")(box)
eq(rawget(ParsePartoutDB, "guildFirst"), nil, "  ticking it turns it back on")
eq(at(tab), XML, "  ours first at once")
PP.Options._test.panel:Hide()

done("test_guildfirst")
