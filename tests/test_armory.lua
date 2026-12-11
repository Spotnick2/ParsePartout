-- The Armory pack's reader (#36, docs/ARMORY.md section 6): loaded the first
-- time the Annuaire shows, after combat if in combat, never with its switch
-- off; joined by the GUID's hex id, never adding a character; the skills, the
-- secondaries and a recipe count in the tooltip, the portrait inside it until
-- the tooltip clears; the footer's date, orange past 15 days, refused past
-- 30 on every read; a foreign or unknown pack refused; LoadAddOn's refusals
-- kept for /pp erreurs, not failures. Every name and id is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

CLASS_ICON_TCOORDS = { WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 } }
RAID_CLASS_COLORS = { WARRIOR = { colorStr = "ffc69b6d" }, MAGE = { colorStr = "ff3fc7eb" } }

local function guidOf(id) return string.format("Player-4395-%08X", id) end
local function member(name, id, extra)
    local m = { name = name, rank = 4, level = 60, class = "WARRIOR", className = "Guerrier", zone = "Orgrimmar",
                note = "", online = false, guid = guidOf(id) }
    for k, v in pairs(extra or {}) do m[k] = v end
    return m
end
WoW.guild = {
    name = "Parse Partout", myRank = 5,
    ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member", "Initiate" },
    members = {
        member("Aline Dubois", 900001, { online = true, prof1 = { 171, "Alchimie" }, prof2 = { 182, "Herboristerie" } }),
        member("Bram Tilleul", 900002, { prof1 = { 171, "Alchimie" } }),
        member("Cora Vallon", 900003),
        member("Dino Pré", 900004, { prof1 = { 182, "Herboristerie" } }),
    },
}

local DAY = 86400
local BUILT = WoW.epoch - 3 * DAY
local function pack(over)
    local p = { format = 1, built = BUILT, guild = 212003, chars = {
        [900001] = { p = { { 171, 300, 300, { 1, 2, 3 } }, { 182, 280, 300, { 4 } }, { 185, 225, 300, { 5, 6 } } }, a = 1 },
        [900002] = { p = { { 171, 150, 225, { 7 } }, { 202, 100, 150, { 8, 9 } } } },
        [900003] = { a = 1 },
        [900500] = { p = { { 171, 1, 75, { 10 } } }, a = 1 },     -- not in the roster
    } }
    for k, v in pairs(over or {}) do p[k] = v end
    return p
end

WoW.addonVersion = "0.2.0"
local PP = loadAddon()
local A, Ar = PP.Armory, PP.Annuaire
local T = Ar and A._test

-- Ids: the GUID's last field, hex; anything else nil.
eq(A.IdOf("Player-4395-000A598A"), 678282, "the GUID's last field, hex, is the Armory id")
eq(A.IdOf(guidOf(900001)), 900001, "  an invented one")
for _, bad in ipairs({ "Creature-0-1-2-3-4-000A598A", "Player-4395-", "Player-4395-XYZ", "000A598A",
                       "Player-4395-0000000000000A598A", 42 }) do
    eq(A.IdOf(bad), nil, "  malformed: " .. tostring(bad))
end
eq(A.IdOf(nil), nil, "  nil")

-- Not loaded before the Annuaire shows.
WoW.pack = pack()
eq(WoW.packLoads, 0, "nothing loads before the Annuaire shows")
eq(A.StateText(), nil, "  and /pp erreurs has nothing to say")

local function charOf(name)
    local model = PP.Roster.Model()
    for _, m in ipairs(WoW.guild.members) do
        if m.name == name then
            local p = model.personOf[m.guid]
            if p.main.guid == m.guid then return p.main end
            for _, a in ipairs(p.alts) do if a.guid == m.guid then return a end end
        end
    end
end
local owner = CreateFrame("Button")
local function tip(name)
    Ar.Tooltip(owner, charOf(name))
    return table.concat(GameTooltip._lines, " | ")
end
local function portrait()
    local t = T.texture()
    return t ~= nil and t:IsShown() == true
end

PP.Window.Show()
local panel = Ar.Panel()
check(panel:IsVisible(), "the Annuaire shows")
eq(WoW.packLoads, 1, "the pack loads the first time it shows")
eq(T.status(), "loaded", "  and is accepted")
-- The talent trees (#134): through the same checks as the characters.
eq(A.Definitions(), nil, "no Talents.lua: no trees")
WoW.pack.talents = { rev = 1, classes = {} }
eq(A.Definitions(), WoW.pack.talents, "Talents.lua's trees")
eq(A.Definitions(BUILT + 31 * DAY), nil, "  none past 30 days")
WoW.pack.talents = "not a table"
eq(A.Definitions(), nil, "  nor a malformed one")
WoW.pack.talents = nil
Ar.Refresh()
Ar.Refresh()
eq(WoW.packLoads, 1, "  once a session")
check(panel.stamp:GetText():find("Armurerie : " .. A.DateText(BUILT), 1, true), "the footer gives its date")
check(A.DateText(BUILT):match("^%d+ %S+$"), "  as day and month: " .. A.DateText(BUILT))

-- The join never adds a character: 900500 is in the pack, not the roster.
local shown = 0
for _ in pairs(PP.Roster.Model().personOf) do shown = shown + 1 end
eq(shown, 4, "the model is the roster's four, whatever the pack holds")
eq(PP.Roster.Model().personOf[guidOf(900500)], nil, "  900500, only in the pack, isn't in it")

-- The tooltip.
local t = tip("Aline Dubois")
check(t:find("Métiers : Alchimie 300/300, Herboristerie 280/300, Cuisine 225/300", 1, true),
    "skills from the pack, the secondaries after, named by the client")
check(t:find("6 recettes", 1, true), "  and the recipes counted")
check(portrait(), "  the portrait shows")
eq(T.texture()._file, "Interface\\AddOns\\ParsePartout_Armory\\Portraits\\64\\900001.tga", "  her file")
eq(T.texture()._mask, "Interface\\CharacterFrame\\TempPortraitAlphaMask", "  round")
eq(T.texture()._width, 40, "  drawn at 40, as the probe showed it")
eq(GameTooltip._padding and GameTooltip._padding[1], 48, "  the lines kept clear of it")
eq(GameTooltip._padding[2], 0, "  a long tooltip: no room added below")

t = tip("Bram Tilleul")
check(t:find("Métiers : Alchimie 150/225", 1, true) and not t:find("202", 1, true) and not t:find("Ingénierie", 1, true),
    "a primary only in the pack isn't shown")
check(t:find("1 recette", 1, true) and not t:find("recettes", 1, true), "  one recipe, singular")
check(not portrait(), "  no portrait listed: none (the last one went with SetOwner)")
eq(GameTooltip._padding and GameTooltip._padding[1], 0, "  and its padding")

t = tip("Cora Vallon")
check(not t:find("Métiers", 1, true), "no professions anywhere: no line")
check(portrait(), "  her portrait still shows")
-- A tooltip shorter than the portrait grows to hold it, and the room it
-- gained goes with the next tooltip.
WoW.tipLine = 8                       -- her 4 lines: 42 high, the portrait needs 56
tip("Cora Vallon")
eq(GameTooltip._padding[2], 14, "a short tooltip: the room it lacks added below")
eq(GameTooltip:GetHeight(), 56, "  so it holds the portrait and its margins")
t = tip("Dino Pré")
check(t:find("Métiers : Herboristerie", 1, true) and not t:find("/", 1, true), "not in the pack: the club's names")
check(not portrait(), "  no portrait")
eq(GameTooltip._padding[2], 0, "  and the room added for Cora went with her tooltip")
WoW.tipLine = 14

-- The portrait goes whenever the tooltip clears (measured: A3).
for _, how in ipairs({ "SetOwner", "ClearLines", "Hide" }) do
    tip("Aline Dubois")
    check(portrait(), "  shown again")
    if how == "SetOwner" then GameTooltip:SetOwner(CreateFrame("Frame"), "ANCHOR_CURSOR")
    elseif how == "ClearLines" then GameTooltip:ClearLines()
    else GameTooltip:Hide() end
    check(not portrait(), "the portrait goes on " .. how)
end

-- Its age, checked on every read.
WoW.epoch = BUILT + 16 * DAY
Ar.Refresh()
check(panel.stamp:GetText():find("|cffff9933Armurerie : il y a 16 jours|r", 1, true), "past 15 days: orange, in days")
check(tip("Aline Dubois"):find("300/300", 1, true), "  still shown")
WoW.epoch = BUILT + 30 * DAY
check(A.ForGuid(guidOf(900001)) ~= nil, "  30 days to the second: still")
WoW.epoch = BUILT + 30 * DAY + 1
eq(A.ForGuid(guidOf(900001)), nil, "past 30 days: refused, on the next read")
t = tip("Aline Dubois")
check(t:find("Métiers : Alchimie, Herboristerie", 1, true) and not t:find("/", 1, true), "  the club's names again")
check(not portrait(), "  no portrait")
Ar.Refresh()
check(panel.stamp:GetText():find("trop ancienne (30 jours)", 1, true), "  and the footer says so")
WoW.epoch = BUILT + 3 * DAY

-- A stale roster's notice takes the footer's left; the date stays on the right.
WoW.guild.hideOffline = true
PP.Roster.Update()
check(panel.footer:GetText():find("ne fournit que les membres en ligne", 1, true), "a stale roster: its notice")
eq(panel.stamp:GetText(), "Armurerie : " .. A.DateText(BUILT), "  the pack's date alone on the right")
WoW.guild.hideOffline = nil
PP.Roster.Update()
check(panel.stamp:GetText():find("Liste lue", 1, true), "  complete again: the stamp and the date")

-- /pp erreurs keeps what became of it.
newChat()
SlashCmdList.PARSEPARTOUT("erreurs")
check(chatHas("Armurerie : pack du " .. A.DateText(BUILT) .. " chargé"), "/pp erreurs: the pack loaded")

-- In English.
PP.Settings.SetLanguage("en")
check(panel.stamp:GetText():find("Armory: %a+ %d+"), "in English: Armory: and the date")
check(tip("Aline Dubois"):find("6 recipes", 1, true), "  the recipes")
PP.Settings.SetLanguage("auto")

-- The kill switch.
tip("Aline Dubois")
check(portrait(), "a portrait up...")
PP.Settings.SetArmory(false)
eq(ParsePartoutDB.armory, false, "off: saved")
check(not portrait(), "  the portrait goes at once")
check(not panel.stamp:GetText():find("Armurerie", 1, true), "  the footer's date goes")
eq(A.ForGuid(guidOf(900001)), nil, "  nothing is read")
t = tip("Aline Dubois")
check(not t:find("/", 1, true) and not t:find("recette", 1, true) and not portrait(), "  the tooltip is the club's")
eq(A.FooterText(), nil, "  no footer text")
PP.Settings.SetArmory(true)
eq(rawget(ParsePartoutDB, "armory"), nil, "on again: the default, not saved")
check(panel.stamp:GetText():find("Armurerie", 1, true), "  the date is back")
eq(WoW.packLoads, 1, "  from the pack already loaded")

-- Off before the first show: never loaded; on with the Annuaire open: loaded.
T.reset()
WoW.packLoads = 0
PP.Settings.SetArmory(false)
Ar.Refresh()
eq(WoW.packLoads, 0, "off: the Annuaire shows, nothing loads")
eq(A.StateText(), nil, "  nothing tried")
PP.Settings.SetArmory(true)
eq(WoW.packLoads, 1, "turned on with the Annuaire open: it loads")
check(panel.stamp:GetText():find("Armurerie", 1, true), "  and the footer shows it")

-- In combat it waits.
T.reset()
WoW.packLoads = 0
WoW.combat = true
Ar.Refresh()
eq(T.status(), "waiting", "in combat: it waits")
eq(WoW.packLoads, 0, "  nothing loaded")
check(A.StateText():find("après le combat", 1, true), "  /pp erreurs says so")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
eq(WoW.packLoads, 1, "the combat over: it loads")
check(panel.stamp:GetText():find("Armurerie", 1, true), "  and the Annuaire redraws")
WoW.fire("PLAYER_REGEN_ENABLED")
eq(WoW.packLoads, 1, "  once")

-- Turned off while it waits: the wait ends, nothing loads.
T.reset()
WoW.packLoads = 0
WoW.combat = true
Ar.Refresh()
PP.Settings.SetArmory(false)
eq(T.status(), "idle", "off while waiting: the wait ends")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
eq(WoW.packLoads, 0, "  nothing loads after the combat")
PP.Settings.SetArmory(true)
eq(WoW.packLoads, 1, "  on again: it loads")

-- Another surface that reads the pack (the guild crafters, #8): it waits
-- too, is redrawn after the combat while it's on, and drops out when off.
local surfaceOn, refreshed = true, 0
local surface = { on = function() return surfaceOn end, refresh = function() refreshed = refreshed + 1 end }
T.reset()
WoW.packLoads = 0
WoW.combat = true
A.Shown(surface)
eq(T.status(), "waiting", "another surface in combat: it waits too")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
eq(WoW.packLoads, 1, "  the combat over: it loads")
eq(refreshed, 1, "  and that surface redraws")
T.reset()
WoW.packLoads = 0
WoW.combat = true
A.Shown(surface)
surfaceOn = false
A.Drop(surface)
eq(T.status(), "idle", "the only surface waiting switched off: the wait ends")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
eq(WoW.packLoads, 0, "  nothing loads")
surfaceOn = true
T.reset()
WoW.packLoads = 0
WoW.combat = true
A.Shown(surface)
surfaceOn = false
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
eq(WoW.packLoads, 0, "a waiting surface off by the combat's end: nothing loads for it (Codex F11)")
eq(refreshed, 1, "  nor is it redrawn")
surfaceOn = true
T.reset()
WoW.packLoads = 0
WoW.combat = true
Ar.Refresh()
A.Shown(surface)
A.Drop(surface)
eq(T.status(), "waiting", "the Annuaire waiting too: a surface dropped leaves the wait")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
eq(WoW.packLoads, 1, "  which loads for the Annuaire")
eq(refreshed, 1, "  without redrawing the dropped surface")
T.reset()
WoW.packLoads = 0
WoW.combat = true
Ar.Refresh()
A.Shown(surface)
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
eq(refreshed, 2, "a surface that joins the Annuaire's wait is redrawn too")

-- Refusals: kept for /pp erreurs, never failures, nothing shown.
local function session(setup)
    T.reset()
    WoW.pack, WoW.packReason = pack(), nil
    rawset(_G, "ParsePartoutArmoryData", nil)
    setup()
    Ar.Refresh()
    return A.StateText()
end
local cases = {
    { "not installed", function() WoW.pack = nil end, "pack non installé" },
    { "disabled", function() WoW.packReason = "DISABLED" end, "pack désactivé pour ce personnage" },
    { "another reason", function() WoW.packReason = "DEP_MISSING" end, "pack non chargé (DEP_MISSING)" },
    { "an unknown format", function() WoW.pack = pack({ format = 2 }) end, "format du pack inconnu" },
    { "another guild", function() WoW.pack = pack({ guild = 7 }) end, "celui d'une autre guilde" },
    { "no data", function() WoW.pack = pack({ chars = "x" }) end, "pas de données lisibles" },
    { "no date", function() WoW.pack = pack({ built = "hier" }) end, "pas de données lisibles" },
}
for _, c in ipairs(cases) do
    local state = session(c[2])
    check(state and state:find(c[3], 1, true), c[1] .. ": " .. tostring(state))
    eq(PP.failures.armory, nil, "  not a failure")
    eq(A.ForGuid(guidOf(900001)), nil, "  nothing read")
    check(not (panel.stamp:GetText() or ""):find("Armurerie", 1, true), "  no footer date")
end

-- LoadAddOn raising is a failure.
local real = C_AddOns.LoadAddOn
C_AddOns.LoadAddOn = function() error("boom") end
session(function() end)
check(PP.failures.armory and tostring(PP.failures.armory):find("boom", 1, true), "LoadAddOn raising: a failure")
C_AddOns.LoadAddOn = real

-- Options: the switch, in the Annuaire's section.
PP.Options._test.panel:Show()
local box = PP.Options._test.armory
check(box and box:GetChecked(), "Options: the switch, ticked by default")
box:SetChecked(false)
box._scripts.OnClick(box)
eq(ParsePartoutDB.armory, false, "  unticking it turns it off")
box:SetChecked(true)
box._scripts.OnClick(box)
eq(rawget(ParsePartoutDB, "armory"), nil, "  ticking it back on")

done("test_armory")
