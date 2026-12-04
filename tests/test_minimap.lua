-- The minimap button and the addon compartment's entry: LibDBIcon gets the
-- saved table and keeps it, the clicks, the tooltip (the guild in numbers),
-- the setting and its box on the options page, the TOC's compartment globals,
-- and no button without the libraries. The client is French.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

-- Invented members: a raider main playing its alt, a friend, the player, a
-- character whose note names no one and an alt linked to that one.
local n = 0
local function member(name, rank, note, online)
    n = n + 1
    return { name = name, rank = rank, level = 60, class = "WARRIOR", note = note or "", online = online,
             guid = string.format("Player-1-%08X", 0x700 + n) }
end
WoW.guild.ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member", "Initiate" }
WoW.guild.members = {
    member("Aline Dubois", 5, "", true),
    member("Lou Brisant", 4, "Parse Bleu", false),
    member("Lou Second", 5, "Main: Lou Brisant", true),
    member("Tam Ferle", 5, "", false),
    member("Zed Perdu", 5, "Main: Personne Inconnue", false),
    member("Zed Suite", 5, "Main: Zed Perdu", false),
}

local PP = loadAddon()
PP.Roster.Update()
WoW.advance(2)
local B = PP.MinimapButton

local f = assert(io.open("ParsePartout.toc", "rb"))
local toc = "\n" .. f:read("*a")
f:close()
local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- Registered once, at login, with LibDBIcon's own saved table.
local ldb, ldbi = WoW.ldb, WoW.ldbi
check(ldbi and ldbi.registrations == 1, "LibDBIcon registers the button at login")
local obj = ldb and ldb.objects.ParsePartout
eq(obj and obj.type, "launcher", "a LibDataBroker launcher named ParsePartout")
eq(obj.icon, toc:match("\n## IconTexture: ([^\r\n]+)"), "  the TOC's icon")
-- A button collector merges the button and the compartment entry by title.
eq(obj.label, plain(toc:match("\n## Title: ([^\r\n]+)")), "  labelled with the TOC's title, without its colour")
check(ldbi.registered.ParsePartout == rawget(ParsePartoutDB, "minimap"), "  LibDBIcon gets ParsePartoutDB.minimap")
check(B.Available() and B.Shown(), "the button is there and shown")
local b = ldbi.buttons.ParsePartout
check(b:IsShown(), "  on the minimap")
B.Register()
eq(ldbi.registrations, 1, "registered once")
local kept = rawget(ParsePartoutDB, "minimap")
PP._test.ensureDefaults()
check(rawget(ParsePartoutDB, "minimap") == kept, "the saved table is never replaced (LibDBIcon keeps it)")

-- Left-click: the window; right-click: the options page.
local function click(mouse) b:GetScript("OnClick")(b, mouse) end
click("LeftButton")
check(PP.Window.IsShown(), "left-click opens the directory's window")
click("LeftButton")
check(not PP.Window.IsShown(), "  and closes it")
local realOpen, opened = PP.Options.Open, 0
PP.Options.Open = function() opened = opened + 1; return true end
newChat()
click("RightButton")
eq(opened, 1, "right-click opens the options page")
check(not PP.Window.IsShown(), "  not the window")
PP.Options.Open = function() return false end
click("RightButton")
local said = newChat()
check(said[1] and said[1]:find("Échap > Options > AddOns > Parse Partout", 1, true),
      "  when the page can't open, it says where it is")
PP.Options.Open = realOpen

-- The TOC's compartment functions are the addon's globals, and click the same way.
for _, key in ipairs({ "AddonCompartmentFunc", "AddonCompartmentFuncOnEnter", "AddonCompartmentFuncOnLeave" }) do
    local name = toc:match("\n## " .. key .. ": ([%w_]+)")
    check(name and rawget(_G, name) ~= nil and type(_G[name]) == "function", key .. " names a function: " .. tostring(name))
end
ParsePartout_OnAddonCompartmentClick("ParsePartout", "LeftButton")
check(PP.Window.IsShown(), "the compartment's click opens the window")
ParsePartout_OnAddonCompartmentClick("ParsePartout", "LeftButton")
check(not PP.Window.IsShown(), "  and closes it")

-- The tooltip: the title, players online, the guild in numbers, the clicks.
local function compartmentTip()
    local row = CreateFrame("Button", nil, UIParent)
    ParsePartout_OnAddonCompartmentEnter("ParsePartout", row)
    local lines = {}
    for _, l in ipairs(GameTooltip._lines or {}) do lines[#lines + 1] = plain(type(l) == "table" and (l.text or l[1]) or l) end
    check(GameTooltip:IsShown(), "  shown")
    ParsePartout_OnAddonCompartmentLeave("ParsePartout", row)
    check(not GameTooltip:IsShown(), "  and hidden on leave")
    return table.concat(lines, "|")
end
eq(compartmentTip(), "Parse Partout|2 joueurs en ligne|Personnages : 6 · Alts reliés : 2 · À relier : 1"
    .. "|Clic gauche : ouvrir ou fermer l'annuaire|Maj + clic gauche : groupes de la guilde|Clic droit : options",
   "the compartment's tooltip")
local tip = { lines = {} }
function tip:AddLine(text) self.lines[#self.lines + 1] = plain(text) end
obj.OnTooltipShow(tip)
eq(tip.lines[#tip.lines], "Glisser : déplacer autour de la minicarte", "the button's tooltip adds dragging")
-- A newer read that came back incomplete: the last complete list's numbers,
-- labelled, and no online count (Codex, #23).
WoW.guild.hideOffline = true
PP.Roster.Update()
WoW.advance(2)
local _, stale = PP.Roster.Model()
check(stale ~= nil, "an incomplete read leaves the last complete list")
local staleTip = compartmentTip()
check(not staleTip:find("en ligne", 1, true), "  no online count in the tooltip")
check(staleTip:find("|Liste incomplète : la dernière complète, lue ", 1, true)
      and staleTip:find("|Personnages : 6 · Alts reliés : 2 · À relier : 1|", 1, true),
      "  the last complete list's numbers, labelled")
WoW.guild.hideOffline = nil
PP.Roster.Update()
WoW.advance(2)
check(compartmentTip():find("|2 joueurs en ligne|", 1, true), "a complete read again: the online count is back")
-- Outside Parse Partout: no numbers.
WoW.guild.name = "Autre Guilde"
PP.Roster.Update()
WoW.advance(2)
eq(compartmentTip(), "Parse Partout|Clic gauche : ouvrir ou fermer l'annuaire|Maj + clic gauche : groupes de la guilde"
   .. "|Clic droit : options", "another guild: no numbers in the tooltip")
WoW.guild.name = "Parse Partout"
PP.Roster.Update()
WoW.advance(2)

-- The setting: LibDBIcon's `hide`, saved only while hidden.
PP.Settings.SetMinimapButton(false)
eq(ParsePartoutDB.minimap.hide, true, "hidden: LibDBIcon's hide is saved")
check(not b:IsShown() and not B.Shown(), "  the button hides")
PP.Settings.SetMinimapButton(true)
eq(ParsePartoutDB.minimap.hide, nil, "shown again: nothing saved")
check(b:IsShown() and B.Shown(), "  the button shows")

-- Its box on the options page, after "Ouvrir l'annuaire".
PP.Options._test.panel:Show()
local box = PP.Options._test.minimap
check(box:GetChecked() == true, "the options page's box is ticked while the button shows")
if type(box.text) == "table" then eq(box.text:GetText(), "Bouton de la minicarte", "  labelled in French") end
box:SetChecked(false)
box:GetScript("OnClick")(box)
eq(ParsePartoutDB.minimap.hide, true, "  unticking it hides the button")
check(not b:IsShown(), "  off the minimap")
check(not box:GetChecked(), "  and the box stays unticked")
box:SetChecked(true)
box:GetScript("OnClick")(box)
eq(ParsePartoutDB.minimap.hide, nil, "  ticking it shows it again")
PP.Options._test.panel:Hide()

-- Without the libraries, or with the name taken: no button, no error.
B._test.reset()
WoW.noMinimapLibs = true
B.Register()
check(not B.Available(), "no libraries: no button")
B.Apply()
WoW.noMinimapLibs = nil
B.Register()
check(not B.Available(), "the broker name already taken: no button")
eq(PP.failures.minimap, nil, "  and no failure")
-- A saved hide holds at login.
B._test.reset()
WoW.ldb, WoW.ldbi = nil, nil
ParsePartoutDB.minimap.hide = true
B.Register()
check(B.Available() and not WoW.ldbi.buttons.ParsePartout:IsShown(), "a saved hide keeps the button hidden at login")

done("test_minimap")
