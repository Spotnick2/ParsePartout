-- "Ouvrir la fenêtre de guilde sur l'annuaire" (#24): off by default; on, the
-- guild window opens on the directory and our tab comes first, the Chat tab
-- (and every tab under it) one slot down. Its anchor goes back as it was when
-- the option is off or our tab hides. Nothing of CommunitiesFrame is written
-- (the harness's model fails any write).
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

-- Off by default: Blizzard's view, our tab last, the Chat tab where it was.
eq(PP.db.guildFirst, false, "off by default")
open()
WoW.advance(0)
check(not T.IsShown(), "the window opens on Blizzard's view")
eq(at(tab), "TOPLEFT info BOTTOMLEFT 0 -20", "  our tab under the Info tab")
eq(at(chat), XML, "  the Chat tab where Blizzard put it")

-- On: our tab first, the Chat tab a slot down, the others still under it.
PP.Settings.SetGuildFirst(true)
eq(rawget(ParsePartoutDB, "guildFirst"), true, "on: saved")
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
eq(rawget(ParsePartoutDB, "guildFirst"), nil, "off: nothing saved")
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
chat:ClearAllPoints()
chat:SetPoint("TOPLEFT", cf, "TOPRIGHT", 0, -36)

-- Its box on the options page, under "Afficher les mains".
PP.Options._test.panel:Show()
local box = PP.Options._test.guildFirst
check(not box:GetChecked(), "the options page's box: unticked by default")
if type(box.text) == "table" then eq(box.text:GetText(), "Ouvrir la fenêtre de guilde sur l'annuaire", "  labelled in French") end
box:SetChecked(true)
box:GetScript("OnClick")(box)
eq(rawget(ParsePartoutDB, "guildFirst"), true, "  ticking it turns it on")
eq(at(tab), XML, "  ours first at once")
box:SetChecked(false)
box:GetScript("OnClick")(box)
eq(rawget(ParsePartoutDB, "guildFirst"), nil, "  unticking it turns it off")
check(not box:GetChecked(), "  and the box stays unticked")
PP.Options._test.panel:Hide()

done("test_guildfirst")
