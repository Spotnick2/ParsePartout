-- ProgressData.lua: the raid progress tab's names (#165, docs/PROGRESS-TAB.md
-- section 5). A boss by Warcraft Logs' id, in both languages: the client's own
-- names (DungeonEncounter, enUS and frFR, 1.60.1.71619). Warcraft Logs' ids
-- are the client's, except Onyxia's (251084, the client's 1084). A raid by its
-- Warcraft Logs zone: its activity in GroupesData.lua. tests/test_progress.lua
-- compares this with the saved tables where they are.

ParsePartout = ParsePartout or {}
ParsePartout.ProgressData = {
    RAIDS = { [3001] = 1612, [3002] = 1987, [3003] = 1988 },
    CLIENT = { [251084] = 1084 },
    BOSSES = {
        -- Onyxia's Lair
        [251084] = { en = "Onyxia", fr = "Onyxia" },
        -- Hyjal Summit
        [3337] = { en = "Bandalar, Summit Guardian", fr = "Bandalar, gardien du sommet" },
        [3338] = { en = "Old Gloomlurker", fr = "Vieux Sombrerôdeur" },
        [3345] = { en = "Gharalis the Abyssal", fr = "Gharalis l’Abyssal" },
        [3346] = { en = "Kathris the Haunted", fr = "Kathris la Hantée" },
        [3344] = { en = "Ancient of Decay", fr = "Ancien de la putréfaction" },
        [3339] = { en = "Time-Lost Battalion", fr = "Bataillon perdu dans le temps" },
        [3340] = { en = "Sylvestris and Stormwraith", fr = "Sylvestris et Voltombre" },
        [3341] = { en = "Priestess of the Eclipse", fr = "Prêtresse de l’éclipse" },
        [3342] = { en = "The Restoration of Ala'ro", fr = "La restauration d’Ala’ro" },
        [3343] = { en = "Tracker Stillwind", fr = "Pisteur Mortebrise" },
        [3347] = { en = "Council of Thorns", fr = "Conseil des Épines" },
        [3348] = { en = "Nythus the Dreambound", fr = "Nythus le Ligerêve" },
        [3349] = { en = "The Wild King", fr = "Le roi sauvage" },
        -- The Barrow Deeps
        [3491] = { en = "Chillhowl", fr = "Froidhurle" },
        [3486] = { en = "Elder Tangleclaw", fr = "Ancien Griffe-nouée" },
        [3489] = { en = "Khalith the Dreadspinner", fr = "Khalith la Tisseffroi" },
        [3483] = { en = "Well of Sorrow", fr = "Puits du chagrin" },
        [3484] = { en = "Amethrax", fr = "Améthrax" },
        [3487] = { en = "Del'lynar Songwood", fr = "Del’lynar Chantebois" },
        [3485] = { en = "Torment of the Sayaad", fr = "Tourment des Sayaads" },
        [3490] = { en = "Sonya Darkhallow", fr = "Sonya Sanctombre" },
        [3488] = { en = "Umbrinoth", fr = "Umbrinoth" },
    },
}
