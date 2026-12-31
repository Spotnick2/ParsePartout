-- ParsePartout.lua: bootstrap, saved settings, the settings helpers and the
-- /partout command. Loads last: every module is defined by now.

local ADDON = ...
ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local L = PP.L
local say = API.Print

-- Account-wide (ParsePartoutDB): settings, the same on every character.
local DEFAULTS = {
    language = "auto",   -- "auto" (the client's: frFR -> French, else English), "fr" or "en"
    theme = "auto",      -- the look (Theme.lua): "auto", "forever" (the game's) or "glass"
    commLanguage = "fr", -- the guild's communications (What's new): "fr" or "en", whatever the addon's
    capChat = true,      -- a guildmate reaching the level cap: the chat line (Levels.lua)
    capSound = true,     -- ...and the fanfare, its own setting
    showMains = true,    -- the Annuaire groups alts under their main ("Afficher les mains")
    overview = true,     -- ...and its second view, the Aperçu (OverviewPanel.lua, #294); off, no tab, no menu entry
    progress = true,     -- ...and the raid progress (ProgressPanel.lua, #165), with the Armory pack; off, the same
    openOnDirectory = false,  -- the guild window opens on the Annuaire, its tab second (GuildTab.lua)
    hello = true,        -- the hello module (Hello.lua): its switch; off, nothing sent, received or shown
    updateNotice = true, -- ...and under it, a line when a guildmate runs a newer release
    infoAnswer = true,   -- answering the guild's "!pp info" with the addon's pages, by a whisper (#168, AskLive.lua)
    whatsNew = true,     -- the What's new window after an update (WhatsNew.lua)
    armory = true,       -- the Armory pack (Armory.lua, #36): its switch; off, never loaded or read
    armorySheet = true,  -- ...and under it, the Armory sheet (ArmoryDrawer.lua, #134): its switch; off, no drawer
    groupBoard = true,   -- the group board (GroupesLive.lua): its switch; off, nothing sent, received or shown
    groupChat = true,    -- ...and under it, a new applicant's chat line
    groupSound = true,   -- ...and its sound, its own setting
    groupListedChat = false,   -- ...a group listed (GroupesNotify.lua, #75): a chat line, opt-in
    groupListedToast = false,  -- ...and a toast (GroupesToast.lua), opt-in, its own setting
    groupListedCombat = true,  -- ...both held until combat ends
    quickJoin = true,    -- Quick Join (QuickJoinLive.lua, #171): its switch; off, no tab, nothing read, nothing asked
    -- ...and under it, quickJoinToast (a friend or a guildmate listed: a toast) has no default: nil is not answered yet,
    -- so a saved "no" must stay saved (ensureDefaults drops what equals a default)
    quickJoinSound = false,    -- ...and its sound
    crafters = true,     -- the guild crafters (CraftersLive.lua, #8): its switch; off, no tab, nothing computed
    craftersHideOffline = false,  -- ...and under it, the drawer's "Masquer hors ligne"
    craftersNeeds = true,         -- ...and the drawer's description and Requiert line (#112)
    craftersAnswer = true,        -- ...and answering the guild's "!pp craft" by a whisper (#90, AskLive.lua)
    coreInvite = false,  -- the core leads' plugin (#107, CoreLeadGate.lua): its switch, opt-in (#291); off, never loaded, inert
    coreInviteDelay = 5,          -- ...and under it, a lead's: the seconds between the warnings and the invites
    coreInviteWhisper = true,     -- ...a whisper to each one invited
    coreInviteGuild = true,       -- ...a line in guild chat
    coreInviteSwap = true,        -- ...the notice to someone on an alt, with "inv" (6.8)
    coreInviteOffline = true,     -- ...the page's Hors ligne section open (the UX pass)
    coreInviteOnline = true,      -- ...and its En ligne section (the polish pass)
    guildMap = true,     -- the guild on the world map (#173, GuildMapLive.lua): its switch; off, nothing drawn, no menu entry
    guildMapShown = true,         -- ...and under it, the tick in the map's own filter menu
    itemNames = false,   -- an item's name in the other language (#151, ItemNames.lua): its switch, opt-in; off, never loaded, inert
    alts = true,         -- the alts shared with the guild (#5, AltsLive.lua): its switch; off, one withdrawal, then nothing sent, received or recorded
    chatMains = false,   -- a guildmate's main in chat (#63, ChatMainsLive.lua): its switch, opt-in; off, no filter registered
    chatMainsWhere = "all",       -- ...where: "all" or "guild" (guild and officer chat)
    chatMainsPresence = true,     -- ...also in the login and logout lines
    chatMainsFormat = "first",    -- ...the main's name: "first", "full" or "short" (ChatMains.FORMATS)
    bank = true,         -- the banks (#189, BankRecord.lua): its switch; off, nothing recorded, asked, sent or received
    raidHelpers = false, -- the raid and dungeon helpers (#194, RaidGate.lua): its switch, opt-in (#291); off, never loaded, inert
    raidRepair = true,            -- ...and under it, the repair warning on entering a raid (#195)
    raidRepairThreshold = 50,     -- ...below this durability, in percent: 25, 50 or 75
    raidTools = false,            -- ...the raid tools bar (#206), opt-in; its place is raidToolsPos, saved when dragged
    raidReadyReport = false,      -- ...the missing buffs in group chat at the player's ready check (#205), opt-in
    raidReal = true,              -- ...the Real left on a dungeon boss, an icon until it's looted (#201), on by default
    raidLoot = true,              -- ...what a raid boss dropped, shared with the group (#213), on by default; its place is raidLootPos
    raidMyBuffs = false,          -- ...who is missing a buff the player can cast, at a ready check (#198), opt-in
    raidLeadPanel = false,        -- ...the leader's ready check panel, in raids (#205), opt-in; its place is raidLeadPos, saved when dragged
    raidLeadFortitude = true,     -- ...what it looks for, each the leader's choice (Settings.RAID_LEAD_SHOWS, #282)
    raidLeadWild = true,
    raidLeadIntellect = true,
    raidLeadBlessing = true,
    raidLeadFood = true,
    raidLeadFlasks = true,
    raidToolsMarks = true,        -- ...the bar's marks section
    raidToolsPull = true,         -- ...its ready check and pull section
    raidToolsPullSeconds = 10,    -- ...the pull's seconds: 5, 10 or 15
    raidToolsPings = false,       -- ...the game's pings (#234), opt-in
    raidToolsPingNoTarget = "CLICK", -- ...a ping without a target (#236): CLICK, SELF or NONE
    raidToolsPingModifier = "SHIFT", -- ...the click on the target (#240): SHIFT, CTRL or ALT
    raidToolsPingInvert = false,  -- ...the plain click on the target, the modifier on the spot
    raidToolsGround = true,       -- ...a mark's ground marker on its right click (#242)
    raidToolsKeybinds = true,     -- ...the game's keys on its buttons (#238)
    raidToolsLock = false,        -- ...locked in place
    raidToolsRaid = true,         -- ...shown in raids (#229),
    raidToolsDungeon = false,     -- ...in dungeons,
    raidToolsWorld = false,       -- ...and in the world outside instances
    raidToolsOrientation = "HORIZONTAL", -- ...its layout (#233, Apotheca's settings): the direction,
    raidToolsRows = 1,            -- ...its rows (columns when vertical),
    raidToolsIconSize = 32,       -- ...its icons' size,
    raidToolsIconPadding = 6,     -- ...and the space between them
}
PP.DEFAULTS = DEFAULTS

-- The Reals waiting on every character, dropped: with the raid helpers off
-- nobody sees one looted, so turned on again they'd show it as still there.
-- What was taken today (`done`) stays.
local function forgetReals(db)
    for _, s in pairs(rawget(db, "raidReals")) do
        if type(s) == "table" then s.pending = nil end
    end
end

-- Only what the player SET is saved: everything else falls through to
-- DEFAULTS, so a changed default reaches everyone. Saved keys equal to the
-- default are dropped. Nothing may REQUIRE a value to have survived
-- (GlassChat's rule).
local function ensureDefaults()
    if type(ParsePartoutDB) ~= "table" then ParsePartoutDB = {} end
    local db = ParsePartoutDB
    for k, v in pairs(DEFAULTS) do
        if db[k] == v then db[k] = nil end
    end
    if db.language ~= nil and not PP.Locale.IsValid(db.language) then db.language = nil end
    if db.commLanguage ~= nil and not PP.Locale.IsCommValid(db.commLanguage) then db.commLanguage = nil end
    if db.theme ~= nil and not PP.Theme.IsValid(db.theme) then db.theme = nil end
    -- LibDBIcon's own table (Minimap.lua): the button's place and `hide`. Made
    -- once and never replaced, as LibDBIcon keeps a reference to it.
    if type(rawget(db, "minimap")) ~= "table" then rawset(db, "minimap", {}) end
    -- The guild crafters' favourites (#8): { [row key] = true }, "i<item>" or "e<spell>".
    if type(rawget(db, "craftersFavorites")) ~= "table" then rawset(db, "craftersFavorites", {}) end
    -- A core lead's last team picked (#107, CORE-INVITE.md section 4), per
    -- character: { [GUID] = team key }, saved only when picked.
    if type(rawget(db, "coreInviteTeam")) ~= "table" then rawset(db, "coreInviteTeam", {}) end
    -- The account's own characters, for the crafters' Vos personnages (#82):
    -- { [GUID] = true }, each one that opened the page with the module on.
    if type(rawget(db, "craftersOwn")) ~= "table" then rawset(db, "craftersOwn", {}) end
    -- The consumables at the ready check (#197), per character: { [GUID] =
    -- { on, dungeon, feralTank, ticks, checks } } (ConsumablesOwn.lua).
    if type(rawget(db, "raidConsumables")) ~= "table" then rawset(db, "raidConsumables", {}) end
    -- The dungeon bosses whose Real is taken today or waits (#201), per
    -- character: { [GUID] = { done, pending } } (Plugins/Raid/RealLive.lua).
    if type(rawget(db, "raidReals")) ~= "table" then rawset(db, "raidReals", {}) end
    if db.raidHelpers ~= true then forgetReals(db) end      -- v1.15.0 turns them off without the switch (Codex on #295)
    setmetatable(db, { __index = DEFAULTS })
    return db
end

-- Every setting goes through here: /partout and the options page.
local Settings = {}
PP.Settings = Settings

-- False for a value that isn't a language choice; the setting is left as it was.
function Settings.SetLanguage(choice)
    if not PP.Locale.IsValid(choice) then return false end
    PP.db.language = choice
    PP.Window.Refresh()
    PP.GuildTab.Refresh()
    PP.ArmoryDrawer.Relocalize()
    PP.Annuaire.Refresh()
    PP.Options.Refresh()
    PP.FinderTab.Refresh()
    PP.GroupesPanel.Refresh()
    PP.CraftersTab.Refresh()
    PP.GuildMapLive.Refresh()
    PP.BankPanel.Refresh()
    PP.CoreLeadGate.Check()     -- the core invites' page, when loaded
    PP.RaidGate.Apply()         -- the raid plugin's texts, when loaded
    PP.ConsumablesOwn.Tell()    -- the consumables' demo, when it runs
    PP.RaidGate.BindingNames()  -- its keys' names in Key Bindings (#239)
    return true
end

-- The communications' language (Locale.Communications): false for anything
-- but "fr" or "en", the setting left as it was.
function Settings.SetCommLanguage(choice)
    if not PP.Locale.IsCommValid(choice) then return false end
    if choice == DEFAULTS.commLanguage then PP.db.commLanguage = nil else PP.db.commLanguage = choice end
    PP.WhatsNew.Refresh()
    PP.Options.Refresh()
    return true
end

-- The look (Theme.lua): false for anything but its choices.
function Settings.SetTheme(choice)
    if not PP.Theme.IsValid(choice) then return false end
    if choice == DEFAULTS.theme then PP.db.theme = nil else PP.db.theme = choice end
    PP.Theme.Changed()
    return true
end

-- "Afficher les mains": the Annuaire's checkbox and the options page's.
function Settings.SetShowMains(on)
    on = on == true
    if on == DEFAULTS.showMains then PP.db.showMains = nil else PP.db.showMains = on end   -- `and on or nil` loses false
    PP.Annuaire.Refresh()
    PP.Options.Refresh()
end

-- "Afficher l'aperçu de la guilde" (#294).
function Settings.SetOverview(on)
    on = on == true
    if on == DEFAULTS.overview then PP.db.overview = nil else PP.db.overview = on end
    PP.Annuaire.OverviewChanged()
    PP.Options.Refresh()
end

-- "Afficher la progression des raids" (#165).
function Settings.SetProgress(on)
    on = on == true
    if on == DEFAULTS.progress then PP.db.progress = nil else PP.db.progress = on end
    PP.Annuaire.Refresh()
    PP.Options.Refresh()
end

-- "Ouvrir la fenêtre de guilde sur l'annuaire": its tab moves first now; the
-- window opens on the directory from its next opening.
function Settings.SetOpenOnDirectory(on)
    on = on == true
    if on == DEFAULTS.openOnDirectory then PP.db.openOnDirectory = nil else PP.db.openOnDirectory = on end
    PP.GuildTab.Place()
    PP.Options.Refresh()
end

-- "Afficher les nouveautés après une mise à jour", and the window's own "Ne
-- plus afficher" the other way round. Turned off, the notes waiting are taken
-- as seen (WhatsNew.lua).
function Settings.SetWhatsNew(on)
    on = on == true
    if on == DEFAULTS.whatsNew then PP.db.whatsNew = nil else PP.db.whatsNew = on end
    PP.WhatsNew.SettingChanged()
    PP.Options.Refresh()
end

-- "Partager la version de l'addon avec la guilde": the hello module's switch
-- (CLAUDE.md, every feature module has one). Off ends what it had pending.
function Settings.SetHello(on)
    on = on == true
    if on == DEFAULTS.hello then PP.db.hello = nil else PP.db.hello = on end
    PP.Comm.Hello().Toggled()
    PP.Options.Refresh()
end

-- "Tableau des groupes de la guilde": the group board's switch (#6, docs/
-- GROUPES.md "The kill switch"). Off ends its live state and closes the tab;
-- on starts a fresh board at once.
function Settings.SetGroupBoard(on)
    on = on == true
    if on == DEFAULTS.groupBoard then PP.db.groupBoard = nil else PP.db.groupBoard = on end
    PP.GroupesLive.Toggled()
    PP.Annuaire.Refresh()
    PP.Options.Refresh()
end

-- "Voir les amis et les membres en recherche de groupe" (#171): Quick Join's
-- switch. Off closes its page and ends everything it does.
function Settings.SetQuickJoin(on)
    on = on == true
    if on == DEFAULTS.quickJoin then PP.db.quickJoin = nil else PP.db.quickJoin = on end
    PP.QuickJoinLive.Toggled()
    PP.Options.Refresh()
end

-- "M'avertir quand...": Quick Join's toast (QuickJoinToast.lua). Both answers
-- are saved: until there is one, its page asks.
function Settings.SetQuickJoinToast(on)
    PP.db.quickJoinToast = on == true
    PP.QuickJoinLive.ToastToggled()
    PP.Options.Refresh()
end

-- ...its sound; ticking it plays it.
function Settings.SetQuickJoinSound(on)
    on = on == true
    if on == DEFAULTS.quickJoinSound then PP.db.quickJoinSound = nil else PP.db.quickJoinSound = on end
    if on then PP.QuickJoinToast.Sound() end
    PP.Options.Refresh()
end

-- "Prévenir quand une version plus récente est sortie" (Hello.lua): read
-- when the line would print.
function Settings.SetUpdateNotice(on)
    on = on == true
    if on == DEFAULTS.updateNotice then PP.db.updateNotice = nil else PP.db.updateNotice = on end
    PP.Options.Refresh()
end

-- "Données de l'Armurerie": the Armory pack's switch (#36, Armory.lua). Off,
-- the pack is never loaded nor read, and its texts go at once.
function Settings.SetArmory(on)
    on = on == true
    if on == DEFAULTS.armory then PP.db.armory = nil else PP.db.armory = on end
    PP.Armory.Toggled()
    PP.ArmoryDrawer.Toggled()
    PP.Options.Refresh()
end

-- "Fiche de l'Armurerie": the Armory sheet's switch (#134, ArmoryDrawer.lua),
-- under the Armory's. Off, no drawer: a row's click folds as before.
function Settings.SetArmorySheet(on)
    on = on == true
    if on == DEFAULTS.armorySheet then PP.db.armorySheet = nil else PP.db.armorySheet = on end
    PP.ArmoryDrawer.Toggled()
    PP.Options.Refresh()
end

-- "Artisans de la guilde": the guild crafters' switch (#8, docs/CRAFTERS.md
-- section 7). Off is inert: the tab, the page and the drawer go, the tab
-- anchor is put back, nothing is computed or loaded.
function Settings.SetCrafters(on)
    on = on == true
    if on == DEFAULTS.crafters then PP.db.crafters = nil else PP.db.crafters = on end
    PP.CraftersLive.Toggled()
    PP.AskLive.Toggled()
    PP.Options.Refresh()
end

-- "Partager mes personnages avec la guilde": the alts' switch (#5,
-- docs/ALTS.md section 5). Off, each character withdraws its claim once and
-- the directory reads notes alone; the saved choices stay.
function Settings.SetAlts(on)
    on = on == true
    if on == DEFAULTS.alts then PP.db.alts = nil else PP.db.alts = on end
    PP.AltsLive.Toggled()
    PP.Options.Refresh()
end

-- "Masquer hors ligne", in the drawer and on the options page.
function Settings.SetCraftersHideOffline(on)
    on = on == true
    if on == DEFAULTS.craftersHideOffline then PP.db.craftersHideOffline = nil else PP.db.craftersHideOffline = on end
    PP.CraftersLive.Changed("setting")
    PP.Options.Refresh()
end

-- Answering the guild's "!pp info" (#168).
function Settings.SetInfoAnswer(on)
    on = on == true
    if on == DEFAULTS.infoAnswer then PP.db.infoAnswer = nil else PP.db.infoAnswer = on end
    PP.AskLive.Toggled()
    PP.Options.Refresh()
end

-- Answering the guild's "!pp craft" (#90).
function Settings.SetCraftersAnswer(on)
    on = on == true
    if on == DEFAULTS.craftersAnswer then PP.db.craftersAnswer = nil else PP.db.craftersAnswer = on end
    PP.AskLive.Toggled()
    PP.Options.Refresh()
end

-- The drawer's description and Requiert line (#112).
function Settings.SetCraftersNeeds(on)
    on = on == true
    if on == DEFAULTS.craftersNeeds then PP.db.craftersNeeds = nil else PP.db.craftersNeeds = on end
    PP.CraftersLive.Changed("setting")
    PP.Options.Refresh()
end

-- A favourite added or taken away (a right-click on a row).
function Settings.ToggleCraftersFavorite(key)
    if type(key) ~= "string" then return end
    local favs = PP.db.craftersFavorites
    if favs[key] then favs[key] = nil else favs[key] = true end
    PP.CraftersLive.Changed("favorites")
end

-- The minimap button, shown by default. Its `hide` is LibDBIcon's, in its own
-- table: LibDBIcon's Show and Hide never write it (Minimap.lua).
function Settings.SetMinimapButton(on)
    if on == true then PP.db.minimap.hide = nil else PP.db.minimap.hide = true end
    PP.MinimapButton.Apply()
    PP.Options.Refresh()
end

-- A boolean setting: only a value other than its default is saved.
local function setOnByDefault(key, on)
    on = on == true
    if on == DEFAULTS[key] then PP.db[key] = nil else PP.db[key] = on end
end

-- A guildmate reaching the level cap (Levels.lua): the chat line and the
-- fanfare, each on by default. Off, the levels are still followed, so turning
-- one back on never says an old one. Ticking the sound plays it (GuildSpy's).
local function capMuted()
    if PP.db.capChat == false and PP.db.capSound == false then PP.Levels.Muted() end
end
function Settings.SetCapChat(on)
    setOnByDefault("capChat", on)
    capMuted()
    PP.Options.Refresh()
end
function Settings.SetCapSound(on)
    setOnByDefault("capSound", on)
    capMuted()
    if on == true then PP.Levels.Sound() end
    PP.Options.Refresh()
end

-- A new applicant to the player's listing (the group board, #6): the chat
-- line and the sound, each on by default, under the board's switch. Ticking
-- the sound plays it.
function Settings.SetGroupChat(on)
    setOnByDefault("groupChat", on)
    PP.Options.Refresh()
end
function Settings.SetGroupSound(on)
    setOnByDefault("groupSound", on)
    if on == true then PP.GroupesLive.Sound() end
    PP.Options.Refresh()
end

-- A guildmate listed a group the player could join (#75, GroupesNotify.lua):
-- a chat line and a toast, each opt-in; held until combat ends (on by
-- default); and the ranks whose groups are told.
local function listedChanged()
    PP.GroupesNotify.SettingsChanged()
    PP.Options.Refresh()
end
function Settings.SetGroupListedChat(on) setOnByDefault("groupListedChat", on); listedChanged() end
-- The core leads' plugin (#107, docs/CORE-INVITE.md section 3): its switch,
-- then a lead's settings under it.
function Settings.SetCoreInvite(on)
    setOnByDefault("coreInvite", on)
    PP.CoreLeadGate.Toggled()
    PP.Options.Refresh()
end
Settings.CORE_INVITE_DELAYS = { 0, 3, 5, 10 }
-- False for a delay that isn't one of the choices; the setting is left as it was.
function Settings.SetCoreInviteDelay(seconds)
    local ok = false
    for _, v in ipairs(Settings.CORE_INVITE_DELAYS) do if v == seconds then ok = true end end
    if not ok then return false end
    if seconds == DEFAULTS.coreInviteDelay then PP.db.coreInviteDelay = nil else PP.db.coreInviteDelay = seconds end
    PP.CoreLeadGate.Check()     -- the page's summary line
    PP.Options.Refresh()
    return true
end
function Settings.SetCoreInviteWhisper(on) setOnByDefault("coreInviteWhisper", on); PP.CoreLeadGate.Check(); PP.Options.Refresh() end
function Settings.SetCoreInviteGuild(on) setOnByDefault("coreInviteGuild", on); PP.CoreLeadGate.Check(); PP.Options.Refresh() end
function Settings.SetCoreInviteSwap(on) setOnByDefault("coreInviteSwap", on); PP.CoreLeadGate.Check(); PP.Options.Refresh() end
-- The page's Hors ligne section, open or folded (the UX pass); the page redraws itself.
function Settings.SetCoreInviteOffline(open) setOnByDefault("coreInviteOffline", open) end
function Settings.SetCoreInviteOnline(open) setOnByDefault("coreInviteOnline", open) end
-- The team a lead with none in their note picked, for that character (a
-- GUID, never a name). False for anything but a team's key.
function Settings.SetCoreInviteTeam(guid, key)
    if type(guid) ~= "string" or guid == "" or not PP.Directory.TEAM[key] then return false end
    PP.db.coreInviteTeam[guid] = key
    return true
end
-- The hold across a /reload (CORE-INVITE.md section 6): a time() value, or nil.
function Settings.SetCoreInviteHold(t)
    PP.db.coreInviteHoldUntil = type(t) == "number" and t or nil
end
-- "Nom de l'objet dans l'autre langue" (#151, docs/ITEM-NAMES.md section 4): its
-- switch, off by default. On loads the names the first time; off is inert.
-- Mains in chat (#63, docs/MAINS-IN-CHAT.md): the switch, opt-in, then
-- where, the presence lines and the format.
function Settings.SetChatMains(on)
    setOnByDefault("chatMains", on)
    PP.ChatMainsLive.Sync()
    PP.Options.Refresh()
end
function Settings.SetChatMainsPresence(on)
    setOnByDefault("chatMainsPresence", on)
    PP.Options.Refresh()
end
-- False for a value that isn't a choice; the setting is left as it was.
function Settings.SetChatMainsWhere(v)
    if v ~= "all" and v ~= "guild" then return false end
    if v == DEFAULTS.chatMainsWhere then PP.db.chatMainsWhere = nil else PP.db.chatMainsWhere = v end
    PP.Options.Refresh()
    return true
end
function Settings.SetChatMainsFormat(v)
    if PP.ChatMains.Format(v) ~= v then return false end
    if v == DEFAULTS.chatMainsFormat then PP.db.chatMainsFormat = nil else PP.db.chatMainsFormat = v end
    PP.Options.Refresh()
    return true
end

-- "Relever les banques de guilde" (#189, docs/CORE-BANK.md section 8): the
-- banks' switch. Off drops a read in progress and stops the bank guilds'
-- records; the saved snapshots, choices and consents stay.
function Settings.SetBank(on)
    setOnByDefault("bank", on)
    PP.BankRecord.Toggled()
    PP.BankLive.Toggled()
    PP.BankPanel.Toggled()
    PP.BankGuildTab.Update()
    PP.Annuaire.Refresh()
    PP.Options.Refresh()
end

-- The raid and dungeon helpers (#194, docs/RAID-HELPERS.md section 3.4): the
-- module's switch, then each feature's, then its finer settings.
-- The Reals waiting (#201) are forgotten when their switch or the module's goes
-- off, a ghost's too, kept for its run back in (Codex on #265). What was taken
-- today stays known.
function Settings.SetRaidHelpers(on)
    setOnByDefault("raidHelpers", on)
    PP.RaidGate.Toggled()
    if not on then forgetReals(PP.db) end
    PP.Options.Refresh()
end
function Settings.SetRaidRepair(on)
    setOnByDefault("raidRepair", on)
    PP.RaidGate.Toggled()
    PP.Options.Refresh()
end
-- The missing buffs report (#205): its switch, off by default; the bar's
-- « Buffs » follows it (the feature's Enable and Disable relay the bar).
function Settings.SetRaidReadyReport(on)
    setOnByDefault("raidReadyReport", on)
    PP.RaidGate.Toggled()
    PP.RaidGate.Apply("tools")
    PP.Options.Refresh()
end
-- The Real left on a dungeon boss (#201): its switch, on by default.
function Settings.SetRaidReal(on)
    setOnByDefault("raidReal", on)
    PP.RaidGate.Toggled()
    if not on then forgetReals(PP.db) end
    PP.Options.Refresh()
end
-- What a raid boss dropped (#213): its switch, on by default.
function Settings.SetRaidLoot(on)
    setOnByDefault("raidLoot", on)
    PP.RaidGate.Toggled()
    PP.Options.Refresh()
end
-- Who is missing a buff the player can cast (#198): its switch, off by default.
function Settings.SetRaidMyBuffs(on)
    setOnByDefault("raidMyBuffs", on)
    PP.RaidGate.Toggled()
    PP.Options.Refresh()
end
-- The leader's ready check panel (#205): its switch, off by default.
function Settings.SetRaidLeadPanel(on)
    setOnByDefault("raidLeadPanel", on)
    PP.RaidGate.Toggled()
    PP.Options.Refresh()
end
-- What it looks for besides the answers (#282): each check's key (the plugin's),
-- its setting and its name.
Settings.RAID_LEAD_SHOWS = {
    { key = "fortitude", setting = "raidLeadFortitude", name = "RAID_REPORT_fortitude" },
    { key = "wild", setting = "raidLeadWild", name = "RAID_REPORT_wild" },
    { key = "intellect", setting = "raidLeadIntellect", name = "RAID_REPORT_intellect" },
    { key = "blessing", setting = "raidLeadBlessing", name = "RAID_REPORT_blessing" },
    { key = "food", setting = "raidLeadFood", name = "RAID_REPORT_food" },
    { key = "flask", setting = "raidLeadFlasks", name = "RAID_REPORT_flask" },
}
function Settings.SetRaidLeadShow(setting, on)
    setOnByDefault(setting, on)
    local raid = rawget(PP, "Raid")
    if type(raid) == "table" and raid.LeadChanged then raid.LeadChanged() end
    PP.Options.Refresh()
end
-- The player's own consumables (#197), the character's settings: its switch
-- and the dungeons change where it runs; the rest redraws a row that's up.
function Settings.SetRaidConsumables(on)
    PP.ConsumablesOwn.SetOn(on == true)
    PP.RaidGate.Toggled()
    PP.Options.Refresh()
end
function Settings.SetRaidConsumablesDungeon(on)
    PP.ConsumablesOwn.SetDungeon(on == true)
    PP.RaidGate.Toggled()
    PP.Options.Refresh()
end
local function consumablesChanged()
    PP.RaidGate.Apply("consumables")
    PP.ConsumablesOwn.Tell()
    PP.Options.Refresh()
end
function Settings.SetRaidConsumablesTick(list, key, on)
    PP.ConsumablesOwn.SetTick(list, key, on == true)
    consumablesChanged()
end
function Settings.SetRaidConsumablesCheck(kind, on)
    PP.ConsumablesOwn.SetCheck(kind, on == true)
    consumablesChanged()
end
function Settings.ResetRaidConsumables(list)
    PP.ConsumablesOwn.Reset(list)
    consumablesChanged()
end
function Settings.SetRaidConsumablesFeralTank(group, on)
    PP.ConsumablesOwn.SetFeralTank(group, on == true)
    consumablesChanged()
end
Settings.RAID_REPAIR_THRESHOLDS = { 25, 50, 75 }
-- False for a threshold that isn't one of the choices; the setting is left as it was.
function Settings.SetRaidRepairThreshold(percent)
    local valid = false
    for _, t in ipairs(Settings.RAID_REPAIR_THRESHOLDS) do
        if percent == t then valid = true end
    end
    if not valid then return false end
    if percent == DEFAULTS.raidRepairThreshold then PP.db.raidRepairThreshold = nil else PP.db.raidRepairThreshold = percent end
    PP.Options.Refresh()
    return true
end
-- The raid tools bar (#206, docs/RAID-HELPERS.md section 8): its switch,
-- off by default, loads the plugin like any feature; its finer settings
-- reach a running bar through Gate.Apply (its layout waits for the end of
-- combat there).
function Settings.SetRaidTools(on)
    setOnByDefault("raidTools", on)
    PP.RaidGate.Toggled()
    PP.Options.Refresh()
end
local function setRaidTools(key, on)
    setOnByDefault(key, on)
    PP.RaidGate.Apply("tools")
    PP.Options.Refresh()
end
function Settings.SetRaidToolsMarks(on) setRaidTools("raidToolsMarks", on) end
function Settings.SetRaidToolsPull(on) setRaidTools("raidToolsPull", on) end
function Settings.SetRaidToolsPings(on) setRaidTools("raidToolsPings", on) end
-- A ping without a target (#236, M14): « cliquer un endroit » (the click
-- layer, a ground ping), « sur vous » or « rien ». The read is validated, a
-- hand-edited value the default; a value that isn't a choice is refused.
Settings.RAID_TOOLS_PING_NO_TARGET = { "CLICK", "SELF", "NONE" }
local function pingChoice(v)
    for _, c in ipairs(Settings.RAID_TOOLS_PING_NO_TARGET) do if v == c then return true end end
    return false
end
function Settings.RaidToolsPingNoTarget()
    local v = PP.db.raidToolsPingNoTarget
    if pingChoice(v) then return v end
    return DEFAULTS.raidToolsPingNoTarget
end
function Settings.SetRaidToolsPingNoTarget(v)
    if not pingChoice(v) then return false end
    if v == DEFAULTS.raidToolsPingNoTarget then PP.db.raidToolsPingNoTarget = nil else PP.db.raidToolsPingNoTarget = v end
    PP.RaidGate.Apply("tools")
    PP.Options.Refresh()
    return true
end
-- The pings' modifier (#240): the click that pings the target.
Settings.RAID_TOOLS_PING_MODIFIERS = { "SHIFT", "CTRL", "ALT" }
local function modifierChoice(v)
    for _, c in ipairs(Settings.RAID_TOOLS_PING_MODIFIERS) do if v == c then return true end end
    return false
end
function Settings.RaidToolsPingModifier()
    local v = PP.db.raidToolsPingModifier
    if modifierChoice(v) then return v end
    return DEFAULTS.raidToolsPingModifier
end
function Settings.SetRaidToolsPingModifier(v)
    if not modifierChoice(v) then return false end
    if v == DEFAULTS.raidToolsPingModifier then PP.db.raidToolsPingModifier = nil else PP.db.raidToolsPingModifier = v end
    PP.RaidGate.Apply("tools")
    PP.Options.Refresh()
    return true
end
function Settings.SetRaidToolsPingInvert(on) setRaidTools("raidToolsPingInvert", on) end
-- The ground markers (#242): on a mark's right click.
function Settings.SetRaidToolsGround(on) setRaidTools("raidToolsGround", on) end
function Settings.SetRaidToolsKeybinds(on) setRaidTools("raidToolsKeybinds", on) end
function Settings.SetRaidToolsLock(on) setRaidTools("raidToolsLock", on) end
-- Where it shows (#229): the gate reads again, so the plugin loads there, or
-- the bar turns on or off where the player is.
local function setRaidToolsWhere(key, on)
    setOnByDefault(key, on)
    PP.RaidGate.Toggled()
    PP.Options.Refresh()
end
function Settings.SetRaidToolsRaid(on) setRaidToolsWhere("raidToolsRaid", on) end
function Settings.SetRaidToolsDungeon(on) setRaidToolsWhere("raidToolsDungeon", on) end
function Settings.SetRaidToolsWorld(on) setRaidToolsWhere("raidToolsWorld", on) end
-- Its layout (#233, Apotheca's four settings). A value that isn't one of the
-- choices is refused (false), the setting left as it was; a change reaches a
-- running bar through Gate.Apply (its layout waits for the end of combat).
Settings.RAID_TOOLS_ROWS = { min = 1, max = 4, step = 1 }
Settings.RAID_TOOLS_ICON_SIZE = { min = 20, max = 60, step = 2 }
Settings.RAID_TOOLS_PADDING = { min = 0, max = 10, step = 1 }
local function inRange(v, r)
    return type(v) == "number" and v >= r.min and v <= r.max and (v - r.min) % r.step == 0
end
local function setRaidToolsLayout(key, v, valid)
    if not valid then return false end
    if v == DEFAULTS[key] then PP.db[key] = nil else PP.db[key] = v end
    PP.RaidGate.Apply("tools")
    PP.Options.Refresh()
    return true
end
-- A layout setting as the bar and the Options page read it: as saved, or
-- its default when it isn't one of its range's values (a hand-edited file:
-- 33, a string, a table). Codex on #232.
local LAYOUT_RANGES = { raidToolsRows = Settings.RAID_TOOLS_ROWS,
    raidToolsIconSize = Settings.RAID_TOOLS_ICON_SIZE, raidToolsIconPadding = Settings.RAID_TOOLS_PADDING }
function Settings.RaidToolsValue(key)
    local v = PP.db[key]
    if inRange(v, LAYOUT_RANGES[key]) then return v end
    return DEFAULTS[key]
end
function Settings.SetRaidToolsOrientation(v)
    return setRaidToolsLayout("raidToolsOrientation", v, v == "HORIZONTAL" or v == "VERTICAL")
end
function Settings.SetRaidToolsRows(n)
    return setRaidToolsLayout("raidToolsRows", n, inRange(n, Settings.RAID_TOOLS_ROWS))
end
function Settings.SetRaidToolsIconSize(n)
    return setRaidToolsLayout("raidToolsIconSize", n, inRange(n, Settings.RAID_TOOLS_ICON_SIZE))
end
function Settings.SetRaidToolsIconPadding(n)
    return setRaidToolsLayout("raidToolsIconPadding", n, inRange(n, Settings.RAID_TOOLS_PADDING))
end
Settings.RAID_TOOLS_SECONDS = { 5, 10, 15 }
-- False for seconds that aren't one of the choices; the setting is left as it was.
function Settings.SetRaidToolsPullSeconds(seconds)
    local valid = false
    for _, s in ipairs(Settings.RAID_TOOLS_SECONDS) do
        if seconds == s then valid = true end
    end
    if not valid then return false end
    if seconds == DEFAULTS.raidToolsPullSeconds then PP.db.raidToolsPullSeconds = nil else PP.db.raidToolsPullSeconds = seconds end
    PP.RaidGate.Apply("tools")
    PP.Options.Refresh()
    return true
end

function Settings.SetItemNames(on)
    setOnByDefault("itemNames", on)
    PP.ItemNames.Toggled()
    PP.Options.Refresh()
end
-- "La guilde sur la carte du monde" (#173, docs/GUILD-MAP.md section 3): the
-- module's switch, and under it the tick in the map's own filter menu. Both
-- act at once, the map open or not.
function Settings.SetGuildMap(on)
    setOnByDefault("guildMap", on)
    PP.GuildMapLive.Refresh()
    PP.Options.Refresh()
end
function Settings.SetGuildMapShown(on)
    setOnByDefault("guildMapShown", on)
    PP.GuildMapLive.Refresh()
    PP.Options.Refresh()
end
function Settings.SetGroupListedToast(on) setOnByDefault("groupListedToast", on); listedChanged() end
function Settings.SetGroupListedCombat(on) setOnByDefault("groupListedCombat", on); listedChanged() end
-- A rank muted by its key (Directory.RankKey), in ParsePartoutDB.groups.muteRanks:
-- only the muted are saved, so a rank the guild adds later is on.
function Settings.SetRankMuted(key, muted)
    if type(key) ~= "string" or key == "" then return end
    local db = ParsePartoutDB
    if type(rawget(db, "groups")) ~= "table" then rawset(db, "groups", {}) end
    local s = db.groups
    if type(s.muteRanks) ~= "table" then s.muteRanks = {} end
    s.muteRanks[key] = muted == true or nil
    if next(s.muteRanks) == nil then s.muteRanks = nil end
    listedChanged()
end

-- A dev build: the deploy script's "## X-Dev: 1" (written into its copy of
-- the TOC, never committed: `deploy.ps1 -Version 0.2.0` keeps a numeric
-- version AND the dev tools), or a version that is "dev" or the packager's
-- token left unreplaced (matched as a pattern, never written whole: the
-- packager would replace it here too). Unreadable is NOT dev.
local function unversioned(v)
    return v == nil or v == "" or v == "dev" or v:find("@project%-version@") ~= nil
end

function PP.IsDev()
    if API.AddOnMeta(ADDON or "ParsePartout", "X-Dev") == "1" then return true end
    local v = API.AddOnVersion(ADDON or "ParsePartout")
    return v ~= nil and unversioned(v)
end

function PP.VersionText()
    local v = API.AddOnVersion(ADDON or "ParsePartout")
    if unversioned(v) then return "dev" end
    return v
end

-- What this client answers an officer's version check with.
function PP.WireVersion() return PP.VersionText() end

-- Who sees the Versions drawer and may run a check: a leader rank, or anyone
-- in a dev build (to test that the other clients ignore a non-leader).
function PP.MayCheckVersions()
    return PP.IsDev() or PP.Roster.IsLeader(PP.Roster.Self())
end

local function failures()
    local any = false
    for key, err in pairs(PP.failures) do
        any = true
        say(key .. ": " .. API.Reason(err))
    end
    for _, f in ipairs(PP.eventFailures) do
        any = true
        say(L("FAILURE_EVENT", f.event, API.Reason(f.why)))
    end
    if not any then say(L("NO_FAILURES")) end
    -- The Armory pack's state (#36): a refusal is kept here, never a failure.
    local armory = PP.Armory.StateText()
    if armory then say(L("ARMORY_STATE", armory)) end
    -- The core leads' plugin (#107): loaded and how, or why not.
    local lead = PP.CoreLeadGate.StateText()
    if lead then say(L("COREINV_STATE", lead)) end
    -- The raid and dungeon helpers (#194): off, loaded and what runs, or why not.
    say(L("RAID_STATE", PP.RaidGate.StateText()))
    -- The item names (#151): off, loaded, or why not.
    say(L("ITEMNAMES_STATE", PP.ItemNames.StateText()))
    -- The alts (#5): off, waiting for a roster, or what they know.
    say(L("ALTS_STATE", PP.AltsLive.StateText()))
    -- The banks (#189): off, or what this session recorded and refused.
    say(L("BANK_STATE", PP.BankRecord.StateText()))
    local share = PP.BankLive.StateText()
    if share then say(L("BANK_SHARE", share)) end
    -- Quick Join (#171): off, idle, or what its reads and requests gave.
    say(L("QUICKJOIN_STATE", PP.QuickJoinLive.StateText()))
end

-- The command list: /partout aide (or help) prints it.
local function helpLines()
    local lines = {
        L("HELP_TOGGLE"),
        L("HELP_LANGUAGE", L("LANGUAGE_" .. PP.db.language)),
        L("HELP_OPTIONS"),
        L("HELP_FAILURES"),
        L("HELP_VERSION"),
        L("HELP_WHATSNEW"),
        L("HELP_GROUPS"),
        L("HELP_QUICKJOIN"),
        L("HELP_BANK"),
        L("HELP_BANK_TEXT"),
    }
    -- The core invites (#107): only for a character the plugin has a mode for.
    if PP.CoreLeadGate.Available() and PP.CoreLeadGate.Mode() then lines[#lines + 1] = L("HELP_LEAD") end
    if PP.RaidGate.Enabled() and PP.db.raidLeadPanel == true then lines[#lines + 1] = L("HELP_CHECK") end
    if PP.RaidGate.Enabled() and PP.db.raidLoot ~= false then lines[#lines + 1] = L("HELP_LOOT") end
    return lines
end
PP.HelpLines = helpLines

-- Every command has its French and its English name, whatever the language.
local COMMANDS = {
    aide = "help", help = "help",
    langue = "language", language = "language",
    options = "options",
    erreurs = "failures", failures = "failures",
    version = "version",
    nouveautes = "whatsnew", ["nouveautés"] = "whatsnew", whatsnew = "whatsnew",
    groupes = "groups", groups = "groups",
    rejoindre = "join", join = "join",
    ["démo"] = "demo", demo = "demo",
    meneur = "lead", lead = "lead",
    appel = "check", check = "check",
    butin = "loot", loot = "loot",
    banque = "bank", bank = "bank",
    conso = "conso", consommables = "conso", consumables = "conso",
}

local function slash(msg)
    local word, arg = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    local cmd = COMMANDS[word]
    if word == "" then
        PP.Window.Toggle()
    elseif cmd == "language" then
        if not Settings.SetLanguage(arg) then return say(L("LANGUAGE_USAGE")) end
        say(L("LANGUAGE_SET", L("LANGUAGE_" .. arg)))
    elseif cmd == "options" then
        if not PP.Options.Open() then say(L("OPTIONS_PATH")) end
    elseif cmd == "failures" then
        failures()
    elseif cmd == "version" then
        say(L("VERSION_LINE", PP.VersionText(), API.ClientBuild()))
    elseif cmd == "whatsnew" then
        PP.WhatsNew.Open()
    elseif cmd == "groups" then
        PP.FinderTab.Open()
    elseif cmd == "join" then
        PP.QuickJoinPanel.Open()
    elseif cmd == "bank" then
        if arg == "texte" or arg == "text" then
            for _, line in ipairs(PP.BankLive.Lines()) do say(line) end
        else
            PP.BankPanel.Toggle()
        end
    elseif cmd == "demo" and PP.IsDev() then
        local which, rest = arg:match("^(%S*)%s*(.-)$")
        if which == "armurerie" or which == "armory" then PP.ArmoryDemo.Start(rest)
        elseif which == "banque" or which == "bank" then PP.BankDemo.Start()
        elseif which == "conso" or which == "consommables" or which == "consumables" then PP.RaidGate.ConsumablesDemo()
        elseif which == "rejoindre" or which == "join" then PP.QuickJoinDemo.Start()
        elseif which == "real" then PP.RaidGate.RealDemo()
        elseif which == "buffs" then PP.RaidGate.MyBuffsDemo()
        elseif which == "appel" or which == "check" then PP.RaidGate.LeadDemo()
        elseif which == "butin" or which == "loot" then PP.RaidGate.LootDemo()
        else PP.GroupesDemo.Start(arg) end
    elseif cmd == "conso" and PP.IsDev() and (arg == "partout" or arg == "anywhere") then
        PP.ConsumablesOwn.SetAnywhere(not PP.ConsumablesOwn.Anywhere())
        say(L(PP.ConsumablesOwn.Anywhere() and "CONSO_ANYWHERE_ON" or "CONSO_ANYWHERE_OFF"))
        PP.RaidGate.Check()
    elseif cmd == "check" then
        PP.RaidGate.LeadToggle()
    elseif cmd == "loot" and PP.IsDev() and (arg == "partout" or arg == "anywhere") then
        PP.RaidGate.SetLootAnywhere(not PP.RaidGate.LootAnywhere())
        say(L(PP.RaidGate.LootAnywhere() and "LOOT_ANYWHERE_ON" or "LOOT_ANYWHERE_OFF"))
        PP.RaidGate.Check()
    elseif cmd == "loot" then
        PP.RaidGate.LootToggle()
    elseif cmd == "lead" and PP.CoreLeadGate.Available() then
        for _, line in ipairs(PP.CoreLeadGate.Command(arg)) do say(line) end
    else
        for _, line in ipairs(helpLines()) do say(line) end
    end
end

SLASH_PARSEPARTOUT1 = "/pp"
SLASH_PARSEPARTOUT2 = "/partout"
SLASH_PARSEPARTOUT3 = "/parsepartout"
SlashCmdList.PARSEPARTOUT = slash

local function start(key, fn)
    local ok, err = pcall(fn)
    if not ok then API.Fail(key, err) end
end

-- Whether this account ran Parse Partout before: its saved table existed
-- before ensureDefaults makes one (every version made it). The What's new
-- window tells a fresh install from an update by it.
local hadDB
local function loadDB()
    hadDB = type(ParsePartoutDB) == "table"
    PP.db = ensureDefaults()
end

local boot = CreateFrame("Frame")
boot:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON then loadDB() end
    elseif event == "PLAYER_LOGIN" then
        -- SavedVariables are read here at the latest (porting guide: not at file scope).
        if not PP.db then loadDB() end
        start("options", PP.Options.Register)
        start("minimap", PP.MinimapButton.Register)
        start("whatsnew", function() PP.WhatsNew.Start(hadDB) end)
        start("itemnames", PP.ItemNames.Start)
        start("guildmap", PP.GuildMapLive.Start)
        start("ask", PP.AskLive.Start)
        start("quickjoin", PP.QuickJoinLive.Start)
        start("raidkeys", PP.RaidGate.BindingNames)
    end
end)
API.RegisterEvents(boot, { "ADDON_LOADED", "PLAYER_LOGIN" })

PP._test = PP._test or {}
PP._test.ensureDefaults = ensureDefaults
