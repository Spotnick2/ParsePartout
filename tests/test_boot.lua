-- Bootstrap: saved settings, the login build warning, /partout, the window and
-- the options page. The client is French (wow_stubs.lua), the main language.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

-- Missing SavedVariables still load.
ParsePartoutDB = nil
local PP = loadAddon()
eq(type(ParsePartoutDB), "table", "missing saved variables become a table")
eq(PP.db, ParsePartoutDB, "the addon keeps the saved table")
check(not chatHas("n'est pas celui"), "no build warning on the checked build")
check(not chatHas("impossible d'enregistrer"), "every event registered")

-- Only what the player set is saved; the rest follows the shipped defaults.
eq(rawget(ParsePartoutDB, "language"), nil, "an untouched setting isn't saved")
eq(PP.db.language, "auto", "it reads the shipped default")
ParsePartoutDB = { language = "auto" }
PP._test.ensureDefaults()
eq(rawget(ParsePartoutDB, "language"), nil, "a saved value equal to the default is dropped")
ParsePartoutDB = { language = "de" }
PP._test.ensureDefaults()
eq(rawget(ParsePartoutDB, "language"), nil, "a language this version doesn't know is dropped")
PP.db = ParsePartoutDB

-- The options: registered once at login, the main page then each module's
-- right under it, in order (#67: one page ran past the Settings panel), named
-- in the language at login. Blank-proof: every page hidden at creation, and
-- the first one shown, whichever it is, builds them all. The stub client is a
-- dev build, so Invitations de raid is listed (#107: only there until the plugin works;
-- test_corelead checks a release leaves it out).
eq(#WoW.categories, 10, "the main page and nine module pages")
check(WoW.categories[1].registered, "the main page is an AddOns category")
eq(WoW.categories[1].name, "Parse Partout", "  named after the addon")
local names = {}
for i = 2, #WoW.categories do
    local c = WoW.categories[i]
    check(c.parent == WoW.categories[1], "  page " .. i .. " is under the main page")
    check(not c.registered, "  page " .. i .. " isn't a category of its own")
    names[#names + 1] = c.name
end
eq(table.concat(names, ", "), "Guilde, Alts et discussion, Groupes, Invitations de raid, Raid et donjons, Barre d'outils de raid, Préparation au combat, Artisans et objets, Banques", "  in order, named in French")
local pages = PP.Options._test.pages
local panel = PP.Options._test.panel
eq(pages[1].frame, panel, "the main page comes first")
for i, p in ipairs(pages) do
    check(not p.frame:IsShown(), "page " .. i .. " is hidden at creation")
    eq(WoW.categories[i].frame, p.frame, "  and registered in its place")
end
check(not PP.Options.built, "nothing is built before a page shows")
pages[5].frame:Show()
check(PP.Options.built, "a module's page shown first builds every page")
check(PP.Options._test.groupBoard and PP.Options._test.minimap and PP.Options._test.capSound,
    "  its own controls and the others'")
pages[5].frame:Hide()
panel:Show()
local where = { open = 1, whatsNewOpen = 1, minimap = 1, language = 1, commLanguage = 1, theme = 1, whatsNew = 1, moduleCoreInvite = 1, moduleRaidHelpers = 1, moduleItemNames = 1, hello = 1, updateNotice = 1, showMains = 2, openOnDirectory = 2, armory = 2, armorySheet = 2,
    alts = 3, chatMains = 3, chatMainsWhere = 3, chatMainsPresence = 3, chatMainsFormat = 3,
    groupBoard = 4, groupChat = 4, groupSound = 4, groupListedChat = 4, groupListedToast = 4, groupListedCombat = 4,
    coreInvite = 5, coreInviteWhisper = 5, coreInviteGuild = 5, coreInviteSwap = 5, coreInviteDelay = 5,
    raidHelpers = 6, raidRepair = 6, raidThreshold = 6, raidReal = 6, raidReadyReport = 6, raidMyBuffs = 6, raidLeadPanel = 6,
    raidLeadFortitude = 6, raidLeadWild = 6, raidLeadIntellect = 6, raidLeadBlessing = 6, raidLeadFood = 6, raidLeadFlasks = 6,
    raidTools = 7, raidToolsMarks = 7, raidToolsPull = 7, raidToolsPings = 7, raidToolsKeybinds = 7, raidToolsPingInvert = 7, raidToolsLock = 7, raidToolsRaid = 7, raidToolsRows = 7,
    raidToolsIconSize = 7, raidToolsIconPadding = 7,
    raidConsumables = 8, raidConsumablesDungeon = 8, crafters = 9, craftersHideOffline = 9, craftersNeeds = 9, craftersAnswer = 9, itemNames = 9, bank = 10, bankSave = 10, bankDefault = 10,
    guildMap = 2, guildMapShown = 2, capChat = 2, capSound = 2 }
for name, i in pairs(where) do
    local w = PP.Options._test[name]
    while w and w ~= pages[i].frame do w = w:GetParent() end
    check(w, name .. " is on page " .. i)
end
-- Every grey line wraps inside the page: the French runs longer (#67).
local notes = PP.Options._test.notes
eq(#notes, 3, "the grey lines of the pages not on the kit yet (#285)")
for i, fs in ipairs(notes) do
    eq(fs:GetWidth(), PP.Options.NOTE_WIDTH, "  line " .. i .. " has the page's width")
end
check(PP.Options.NOTE_WIDTH + 64 + 16 <= 690, "  inside the canvas from the deepest indent")

-- /pp, and the older names: one command.
eq(SLASH_PARSEPARTOUT1, "/pp", "/pp")
eq(SLASH_PARSEPARTOUT2, "/partout", "/partout")
eq(SLASH_PARSEPARTOUT3, "/parsepartout", "/parsepartout")

-- The window: not built at load, built on first open, closed by Esc. A
-- native portrait frame, the emblem its portrait, the directory inside.
check(PP.Window._test.frame() == nil, "the window isn't built at load")
newChat()
SlashCmdList.PARSEPARTOUT("")
check(PP.Window.IsShown(), "/pp opens the window")
local w = PP.Window._test.frame()
eq(UISpecialFrames[#UISpecialFrames], PP.Window._test.FRAME_NAME, "Esc closes it")
eq(w:GetName(), PP.Window._test.FRAME_NAME, "  by its name")
check(w.native, "a native portrait frame")
eq(w._portrait, PP.Window.PORTRAIT, "  the emblem its portrait")
eq(w._title, "Annuaire de guilde", "  its title in French")
check(PP.Annuaire.Panel():IsVisible() and PP.Annuaire.HostKind() == "window", "the directory is in it")
SlashCmdList.PARSEPARTOUT("")
check(not PP.Window.IsShown(), "/pp again closes it")
SlashCmdList.PARSEPARTOUT("")
eq(PP.Window._test.frame(), w, "it is built once")
PP.Window.Hide()
PP.Options._test.open:GetScript("OnClick")()
check(PP.Window.IsShown(), "the options page's button opens it")
PP.Window.Hide()
eq(#newChat(), 0, "nothing said in chat")

-- /partout: French and English command names alike.
SlashCmdList.PARSEPARTOUT("aide")
eq(#newChat(), #PP.HelpLines(), "/partout aide prints the help list")
SlashCmdList.PARSEPARTOUT("help")
eq(#newChat(), #PP.HelpLines(), "  and so does /partout help")
SlashCmdList.PARSEPARTOUT("erreurs")
local lines = newChat()
check(lines[1] and lines[1]:find("aucune erreur", 1, true), "/partout erreurs reports none")
SlashCmdList.PARSEPARTOUT("failures")
lines = newChat()
check(lines[1] and lines[1]:find("aucune erreur", 1, true), "  and so does /partout failures")
SlashCmdList.PARSEPARTOUT("version")
lines = newChat()
local versionLine = "version dev, client 1.60.1.70790"
eq(lines[1] and lines[1]:sub(-#versionLine), versionLine,
   "/partout version: a deployed copy's dev and the client's build, nothing more (#20)")
SlashCmdList.PARSEPARTOUT("options")
eq(WoW.openedCategory, WoW.categories[1]:GetID(), "/partout options opens the page")

-- A failure recorded anywhere shows up in /partout erreurs.
PP.API.Fail("demo", "boom")
newChat()
SlashCmdList.PARSEPARTOUT("erreurs")
lines = newChat()
check(lines[1] and lines[1]:find("demo: boom", 1, true), "/partout erreurs lists recorded failures")
PP.failures.demo = nil

-- No build line at login, whatever the build: a new build is a diff, checked
-- centrally, and the addon never announces the build it was checked on (#20).
local realBuild = GetBuildInfo
GetBuildInfo = function() return "1.60.1", "99999", "Nov 9 2026", 16001 end
newChat()
WoW.fire("PLAYER_ENTERING_WORLD", true, false)
eq(#newChat(), 0, "a dev build says nothing at login on another build")
WoW.addonVersion = "1.2.0"
eq(PP.VersionText(), "1.2.0", "a release shows its version")
check(not PP.IsDev(), "  and isn't a dev build")
-- The deploy script's flag: a test version that keeps the dev tools.
WoW.addonMeta["X-Dev"] = "1"
check(PP.IsDev(), "X-Dev: 1 is a dev build")
eq(PP.VersionText(), "1.2.0", "  that keeps its numeric version")
eq(PP.WireVersion(), "1.2.0", "  on the wire too")
WoW.addonMeta["X-Dev"] = nil
WoW.addonVersion = "dev"
eq(PP.WireVersion(), "dev", "a plain deploy answers dev")
GetBuildInfo = realBuild

-- Without the portrait template, a plain window, still titled and closable.
PP.Window.Hide()
PP.Window._test.reset()
WoW.missingTemplates.PortraitFrameTemplate = true
SlashCmdList.PARSEPARTOUT("")
local plain = PP.Window._test.frame()
check(not plain.native and plain.fallbackTitle and plain.CloseButton, "a fallback frame")
eq(plain.fallbackTitle:GetText(), "Annuaire de guilde", "  titled")
WoW.missingTemplates.PortraitFrameTemplate = nil
PP.Window.Hide()

done("test_boot")
