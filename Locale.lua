-- Locale.lua: every player-facing string, French first, with its English.
--
-- French is the addon's main language: a new string is written in French
-- first, then in English. PP.L(key, ...) returns the current language's text,
-- formatted with string.format when arguments are given.
--
-- The language is the player's choice (ParsePartoutDB.language): "auto"
-- follows the client (frFR -> French, any other locale -> English), "fr" and
-- "en" force one. A key missing from the current language falls back to the
-- French text, then to the key itself, so a gap shows rather than breaks.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Locale = {}
PP.Locale = Locale

Locale.LANGUAGES = { "auto", "fr", "en" }

local STRINGS = {
    fr = {
        OPTIONS_VERSION = "Version %s pour World of Warcraft: Forever, par Spotnick",
        OPTIONS_OPEN = "Ouvrir l'annuaire",
        OPTIONS_MINIMAP = "Bouton de la minicarte",
        OPTIONS_CAP_CHAT = "Annoncer dans la discussion qui atteint le niveau %d",
        OPTIONS_CAP_SOUND = "Jouer un son quand un membre atteint le niveau %d",
        OPTIONS_CAP_HINT = "Avec GuildSpy chargé, c'est lui qui l'annonce, avec son propre son.",
        OPTIONS_HELLO = "Partager la version de l'addon avec la guilde",
        OPTIONS_HELLO_HINT = "À la connexion, l'addon dit sa version à la guilde et apprend la leur. Décoché : rien n'est envoyé, reçu ni signalé.",
        OPTIONS_UPDATE_NOTICE = "Prévenir quand une version plus récente de l'addon est sortie",
        OPTIONS_UPDATE_NOTICE_HINT = "Une ligne dans la discussion, une fois par session, quand un membre de la guilde l'a déjà.",
        NOTICE_UPDATE = "Une version plus récente de Parse Partout est sortie : %s (vous avez la %s). Mettez-la à jour depuis CurseForge.",
        OPTIONS_LANGUAGE = "Langue",
        OPTIONS_COMM_LANGUAGE = "Langue des communications",
        OPTIONS_COMM_LANGUAGE_HINT = "Les nouveautés, quelle que soit la langue de l'addon.",
        OPTIONS_HINT = "Tapez /pp aide pour toutes les commandes.",
        OPTIONS_ANNUAIRE = "Annuaire",
        OPTIONS_MAINS_HINT = "Les alts sous leur main, qui s'affiche en ligne quand il joue un alt. Décoché : une ligne par personnage.",
        OPTIONS_OPEN_DIRECTORY = "Ouvrir la fenêtre de guilde sur l'annuaire",
        OPTIONS_OPEN_DIRECTORY_HINT = "Sinon, elle s'ouvre sur la vue du jeu. L'onglet de l'annuaire reste juste sous celui de la discussion.",
        OPTIONS_WHATSNEW = "Afficher les nouveautés après une mise à jour",
        OPTIONS_WHATSNEW_HINT = "Une fois, à la première connexion avec la nouvelle version, hors combat.",
        OPTIONS_WHATSNEW_OPEN = "Nouveautés",
        WHATSNEW_TITLE = "Nouveautés",
        WHATSNEW_INTRO = "Ce qui change dans Parse Partout.",
        WHATSNEW_VERSION = "Version %s",
        WHATSNEW_DONT_SHOW = "Ne plus afficher",
        WHATSNEW_CLOSE = "Fermer",
        WHATSNEW_NONE = "Aucune note de version pour cette version.",
        LANGUAGE_auto = "Celle du jeu",
        LANGUAGE_fr = "Français",
        LANGUAGE_en = "English",
        HELP_TOGGLE = "/pp (ou /partout) - ouvrir ou fermer l'annuaire",
        HELP_LANGUAGE = "/pp langue auto/fr/en - la langue de l'addon (%s)",
        HELP_OPTIONS = "/pp options - ouvrir la page d'options",
        HELP_FAILURES = "/pp erreurs - ce qui n'a pas pu se construire ou s'enregistrer",
        HELP_VERSION = "/pp version - la version de l'addon et celle du jeu",
        HELP_WHATSNEW = "/pp nouveautes - les nouveautés des dernières versions",
        LANGUAGE_SET = "langue : %s",
        LANGUAGE_USAGE = "/pp langue auto/fr/en",

        -- The Annuaire (#18). Class names, zones and rank names are never
        -- here: they come from the client, in its language.
        ANNUAIRE_TITLE = "Annuaire de guilde",
        TAB_TOOLTIP = "Annuaire",
        BUTTON_TEAMS = "Équipes",
        BUTTON_VERSIONS = "Versions",
        FILTER_ONLINE = "Joueurs en ligne",
        FILTER_MAINS = "Afficher les mains",
        FILTER_CAP = "Niveau %d uniquement",
        COL_LEVEL = "Niv.",
        COL_NAME = "Personnage",
        COL_ROLE = "Rang · Équipe",
        COL_PROFS = "Métiers",
        SEARCH_HINT = "Nom ou métier",
        TIP_PROFS = "Métiers : %s",
        COL_ZONE = "Zone",
        SORT_HINT = "Clic : trier par cette colonne, encore pour inverser l'ordre",
        SORT_DIRECTION = "La Direction reste dans l'ordre des rangs.",
        SORT_DIRECTION_NAMES = "La Direction reste dans l'ordre des noms.",
        SECTION_direction = "Direction",
        SECTION_gris = "Parse Gris",
        SECTION_orange = "Parse Orange",
        SECTION_bleu = "Parse Bleu",
        SECTION_mauve = "Parse Mauve",
        SECTION_noir = "Parse Noir",
        SECTION_noteam = "Raideurs sans équipe",
        SECTION_friends = "Amis de la guilde",
        SECTION_unknown = "Rangs non reconnus",
        SECTION_unlinked = "Alts à relier",
        COUNT_ONLINE = "%d/%d en ligne",
        COUNT_PLAYERS_ONE = "1 joueur en ligne",
        COUNT_PLAYERS = "%d joueurs en ligne",
        ON_ALT = "En ligne sur %s",
        ALSO_ON_ALT = "Aussi en ligne sur %s",
        TEAM_gris = "Gris",
        TEAM_orange = "Orange",
        TEAM_bleu = "Bleu",
        TEAM_mauve = "Mauve",
        TEAM_noir = "Noir",
        TIP_MAIN = "Main : %s",
        TIP_GUESS = "Lien deviné d'après les notes",
        LEADS = "Encadre %s",
        UNLINKED_missing = "main introuvable",
        UNLINKED_ambiguous = "plusieurs personnages de ce nom",
        UNLINKED_self = "se désigne lui-même",
        TIP_NOTE = "Note : %s",
        TIP_ALTS = "Alts : %s",
        FOOTER_UPDATED = "Liste lue %s",
        FOOTER_STATS = "Personnages : %s · Mains : %s · Alts : %s",
        FOOTER_LINKED = " (%s reliés)",
        FOOTER_LINKED_ONE = " (%s relié)",
        FOOTER_STATS_NOTES = "Personnages : %s · Alts reliés : %s",
        FOOTER_UNLINKED = " · À relier : %s",
        TIP_CLICK_LEFT = "Clic gauche : ouvrir ou fermer l'annuaire",
        TIP_CLICK_RIGHT = "Clic droit : options",
        TIP_DRAG = "Glisser : déplacer autour de la minicarte",
        TIP_STALE = "Liste incomplète : la dernière complète, lue %s",
        NOTICE_NOGUILD = "Vous n'êtes pas dans une guilde.",
        NOTICE_NOTOURS = "L'annuaire est réservé aux membres de la guilde %s.",
        NOTICE_LOADING = "Lecture de la liste de guilde…",
        NOTICE_OFFLINE = "Liste incomplète : le jeu ne fournit que les membres en ligne.",
        NOTICE_ROWS = "Liste incomplète : la liste de guilde se charge encore.",
        NOTICE_STALE = "%s Affichage de la dernière liste complète, lue %s.",
        EMPTY_SEARCH = "Personne ne correspond à la recherche.",
        EMPTY_FILTERS = "Personne ne correspond aux filtres.",
        AGO_NOW = "à l'instant",
        AGO_MIN = "il y a %d min",
        AGO_HOUR = "il y a %d h",
        AGO_DAY = "il y a %d j",
        CLOSE = "Fermer",

        TEAM_LEADERS = "Encadrement",
        TEAM_RAIDERS = "Raideurs · %d",
        TEAM_NONE = "Personne",

        TARGET = "Cible : %s, lue %s",
        TARGET_NONE = "Cible non définie : ajoutez « Annuaire=x.y.z » à l'information de guilde.",
        TARGET_UNVERIFIED = "Cible non vérifiée : %s, lue %s.",
        TARGET_UNREADABLE = "Cible non vérifiée : l'information de guilde est illisible.",
        CHECK = "Vérifier",
        CHECK_SENDING = "Envoi…",
        CHECK_RUNNING = "Vérification : %d réponses, encore %d s",
        CHECK_DONE = "Vérification terminée : %d réponses",
        CHECK_FAILED = "Échec de l'envoi (%s)",
        CHECK_COOLDOWN = "Nouvelle vérification possible dans %d s",
        CHECK_DEV = "Version de développement : tout rang peut vérifier, et les autres clients ignorent un rang qui ne dirige pas.",
        TO_CHASE = "À relancer",
        STATUS_current = "À jour",
        STATUS_outdated = "À mettre à jour",
        STATUS_noanswer = "Sans réponse",
        STATUS_pending = "En attente",
        STATUS_reported = "Version déclarée",
        STATUS_cached = "Dernière version connue",
        MAIN_OF = "Main : %s",
        VERSIONS_EMPTY = "Aucune version connue : cliquez sur Vérifier.",
        CHASE_EMPTY = "Personne à relancer.",
        OPTIONS_PATH = "Échap > Options > AddOns > Parse Partout",
        NO_FAILURES = "aucune erreur enregistrée",
        VERSION_LINE = "version %s, client %s",
        LEVEL_CAP = "%s a atteint le niveau %d, le niveau maximum !",
        COULD_NOT_REGISTER = "impossible d'enregistrer",
        REGISTER_REFUSED = "refusé",
        FAILURE_EVENT = "événement %s : %s",
        PREFIX_API_MISSING = "C_ChatInfo.RegisterAddonMessagePrefix est absent",
    },
    en = {
        OPTIONS_VERSION = "Version %s for World of Warcraft: Forever, by Spotnick",
        OPTIONS_OPEN = "Open the directory",
        OPTIONS_MINIMAP = "Minimap button",
        OPTIONS_CAP_CHAT = "Say in chat who reaches level %d",
        OPTIONS_CAP_SOUND = "Play a sound when a guildmate reaches level %d",
        OPTIONS_CAP_HINT = "With GuildSpy loaded, GuildSpy announces it instead, with its own sound.",
        OPTIONS_HELLO = "Share the addon's version with the guild",
        OPTIONS_HELLO_HINT = "At login, the addon tells the guild its version and learns theirs. Unticked: nothing is sent, received or shown.",
        OPTIONS_UPDATE_NOTICE = "Tell me when a newer version of the addon is out",
        OPTIONS_UPDATE_NOTICE_HINT = "A line in chat, once a session, when a guildmate already has it.",
        NOTICE_UPDATE = "A newer version of Parse Partout is out: %s (you have %s). Update it from CurseForge.",
        OPTIONS_LANGUAGE = "Language",
        OPTIONS_COMM_LANGUAGE = "Communications language",
        OPTIONS_COMM_LANGUAGE_HINT = "What's new, whatever the addon's language.",
        OPTIONS_HINT = "Type /pp help for every command.",
        OPTIONS_ANNUAIRE = "Directory",
        OPTIONS_MAINS_HINT = "Alts under their main, who shows online while playing an alt. Unticked: one row per character.",
        OPTIONS_OPEN_DIRECTORY = "Open the guild window on the directory",
        OPTIONS_OPEN_DIRECTORY_HINT = "Otherwise it opens on the game's view. The directory's tab stays right under the Chat tab.",
        OPTIONS_WHATSNEW = "Show what's new after an update",
        OPTIONS_WHATSNEW_HINT = "Once, at the first login with the new version, out of combat.",
        OPTIONS_WHATSNEW_OPEN = "What's new",
        WHATSNEW_TITLE = "What's new",
        WHATSNEW_INTRO = "What changes in Parse Partout.",
        WHATSNEW_VERSION = "Version %s",
        WHATSNEW_DONT_SHOW = "Don't show this again",
        WHATSNEW_CLOSE = "Close",
        WHATSNEW_NONE = "No release notes for this version.",
        LANGUAGE_auto = "The game's",
        LANGUAGE_fr = "Français",
        LANGUAGE_en = "English",
        HELP_TOGGLE = "/pp (or /partout) - open or close the directory",
        HELP_LANGUAGE = "/pp language auto/fr/en - the addon's language (%s)",
        HELP_OPTIONS = "/pp options - open the options page",
        HELP_FAILURES = "/pp failures - what failed to build or register",
        HELP_VERSION = "/pp version - the addon's version and the game's build",
        HELP_WHATSNEW = "/pp whatsnew - what's new in the latest releases",
        LANGUAGE_SET = "language: %s",
        LANGUAGE_USAGE = "/pp language auto/fr/en",

        ANNUAIRE_TITLE = "Guild directory",
        TAB_TOOLTIP = "Directory",
        BUTTON_TEAMS = "Teams",
        BUTTON_VERSIONS = "Versions",
        FILTER_ONLINE = "Online players",
        FILTER_MAINS = "Show mains",
        FILTER_CAP = "Level %d only",
        COL_LEVEL = "Lvl",
        COL_NAME = "Character",
        COL_ROLE = "Rank · Team",
        COL_PROFS = "Professions",
        SEARCH_HINT = "Name or profession",
        TIP_PROFS = "Professions: %s",
        COL_ZONE = "Zone",
        SORT_HINT = "Click: sort by this column, again to reverse the order",
        SORT_DIRECTION = "Leadership stays in rank order.",
        SORT_DIRECTION_NAMES = "Leadership stays in name order.",
        SECTION_direction = "Leadership",
        SECTION_gris = "Parse Gris",
        SECTION_orange = "Parse Orange",
        SECTION_bleu = "Parse Bleu",
        SECTION_mauve = "Parse Mauve",
        SECTION_noir = "Parse Noir",
        SECTION_noteam = "Raiders without a team",
        SECTION_friends = "Friends of the guild",
        SECTION_unknown = "Unrecognized ranks",
        SECTION_unlinked = "Alts to link",
        COUNT_ONLINE = "%d/%d online",
        COUNT_PLAYERS_ONE = "1 player online",
        COUNT_PLAYERS = "%d players online",
        TEAM_gris = "Gris",
        TEAM_orange = "Orange",
        TEAM_bleu = "Bleu",
        TEAM_mauve = "Mauve",
        TEAM_noir = "Noir",
        TIP_MAIN = "Main: %s",
        TIP_GUESS = "Link guessed from the notes",
        ON_ALT = "Online on %s",
        ALSO_ON_ALT = "Also online on %s",
        LEADS = "Leads %s",
        UNLINKED_missing = "main not found",
        UNLINKED_ambiguous = "several characters by that name",
        UNLINKED_self = "names itself",
        TIP_NOTE = "Note: %s",
        TIP_ALTS = "Alts: %s",
        FOOTER_UPDATED = "Roster read %s",
        FOOTER_STATS = "Characters: %s · Mains: %s · Alts: %s",
        FOOTER_LINKED = " (%s linked)",
        FOOTER_LINKED_ONE = " (%s linked)",
        FOOTER_STATS_NOTES = "Characters: %s · Linked alts: %s",
        FOOTER_UNLINKED = " · To link: %s",
        TIP_CLICK_LEFT = "Left-click: open or close the directory",
        TIP_CLICK_RIGHT = "Right-click: options",
        TIP_DRAG = "Drag: move around the minimap",
        TIP_STALE = "Incomplete roster: the last complete one, read %s",
        NOTICE_NOGUILD = "You are not in a guild.",
        NOTICE_NOTOURS = "The directory is for members of the %s guild.",
        NOTICE_LOADING = "Reading the guild roster…",
        NOTICE_OFFLINE = "Incomplete list: the game only gives the online members.",
        NOTICE_ROWS = "Incomplete list: the guild roster is still loading.",
        NOTICE_STALE = "%s Showing the last complete list, read %s.",
        EMPTY_SEARCH = "Nobody matches the search.",
        EMPTY_FILTERS = "Nobody matches the filters.",
        AGO_NOW = "just now",
        AGO_MIN = "%d min ago",
        AGO_HOUR = "%d h ago",
        AGO_DAY = "%d d ago",
        CLOSE = "Close",

        TEAM_LEADERS = "Leadership",
        TEAM_RAIDERS = "Raiders · %d",
        TEAM_NONE = "Nobody",

        TARGET = "Target: %s, read %s",
        TARGET_NONE = "No target set: add \"Annuaire=x.y.z\" to the guild information.",
        TARGET_UNVERIFIED = "Target not verified: %s, read %s.",
        TARGET_UNREADABLE = "Target not verified: the guild information can't be read.",
        CHECK = "Check",
        CHECK_SENDING = "Sending…",
        CHECK_RUNNING = "Checking: %d answers, %d s left",
        CHECK_DONE = "Check finished: %d answers",
        CHECK_FAILED = "Sending failed (%s)",
        CHECK_COOLDOWN = "Another check possible in %d s",
        CHECK_DEV = "Development build: any rank may check, and other clients ignore a rank that doesn't lead.",
        TO_CHASE = "To follow up",
        STATUS_current = "Up to date",
        STATUS_outdated = "Needs updating",
        STATUS_noanswer = "No answer",
        STATUS_pending = "Waiting",
        STATUS_reported = "Reported version",
        STATUS_cached = "Last known version",
        MAIN_OF = "Main: %s",
        VERSIONS_EMPTY = "No version known yet: click Check.",
        CHASE_EMPTY = "Nobody to follow up.",
        OPTIONS_PATH = "Esc > Options > AddOns > Parse Partout",
        NO_FAILURES = "no failures recorded",
        VERSION_LINE = "version %s, client %s",
        LEVEL_CAP = "%s reached level %d, the level cap!",
        COULD_NOT_REGISTER = "could not register",
        REGISTER_REFUSED = "refused",
        FAILURE_EVENT = "event %s: %s",
        PREFIX_API_MISSING = "C_ChatInfo.RegisterAddonMessagePrefix is missing",
    },
}
Locale.STRINGS = STRINGS

function Locale.IsValid(choice)
    for _, v in ipairs(Locale.LANGUAGES) do if v == choice then return true end end
    return false
end

-- The client's locale, read once per call (GetLocale can't change mid-session,
-- but the tests switch it). Only frFR maps to French.
local function clientLanguage()
    local ok, loc = pcall(GetLocale)
    if ok and loc == "frFR" then return "fr" end
    return "en"
end

-- The language in use: "fr" or "en". Before the saved settings are read, the
-- client's.
function Locale.Current()
    local choice = PP.db and PP.db.language or "auto"
    if choice == "fr" or choice == "en" then return choice end
    return clientLanguage()
end

local function text(lang, key, ...)
    local s = STRINGS[lang][key] or STRINGS.fr[key] or key
    if select("#", ...) > 0 then return s:format(...) end
    return s
end

function PP.L(key, ...) return text(Locale.Current(), key, ...) end

-- The guild's communications (the What's new window) have their own
-- language, French unless the player chose English, whatever the addon's
-- (ParsePartoutDB.commLanguage; the owner, 2026-12-03). PP.LComm reads them.
Locale.COMM_LANGUAGES = { "fr", "en" }
function Locale.IsCommValid(choice) return choice == "fr" or choice == "en" end
function Locale.Communications()
    local choice = PP.db and PP.db.commLanguage
    if Locale.IsCommValid(choice) then return choice end
    return "fr"
end
function PP.LComm(key, ...) return text(Locale.Communications(), key, ...) end
