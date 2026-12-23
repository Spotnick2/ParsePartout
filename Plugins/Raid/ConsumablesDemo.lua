-- ConsumablesDemo.lua: /pp demo conso (dev builds), the consumables' row on an
-- invented character, nothing eaten or drunk (#197; the owner, 2026-12-21).
-- A stand-in for the game's ready check window where the real one shows, the
-- real row above it, and under it: the nine classes, their specs, what the
-- character has on and in their bags. The row, its rules and its tooltips are
-- the real ones; only the reads are invented.
--
-- While it runs, the options page « Préparation au combat » is the invented
-- character's: its ticks change the row at once and are saved nowhere.

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local API = PP.API
local L = function(...) return PP.L(...) end
local C, D, Own = PP.Consumables, PP.ConsumablesData, PP.ConsumablesOwn

local Demo = {}
ns.ConsumablesDemo = Demo

Demo.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
Demo.SPECS = {      -- in the game's order
    WARRIOR = { "arms", "fury", "protection" }, PALADIN = { "holy", "protection", "retribution" },
    HUNTER = { "beastmastery", "marksmanship", "survival" }, ROGUE = { "assassination", "combat", "subtlety" },
    PRIEST = { "discipline", "holy", "shadow" }, SHAMAN = { "elemental", "enhancement", "restoration" },
    MAGE = { "arcane", "fire", "frost" }, WARLOCK = { "affliction", "demonology", "destruction" },
    DRUID = { "balance", "feral", "feraltank", "restoration" },
}
Demo.SCENES = { "mixed", "bags", "ready", "empty", "unknown" }
-- The specs' icons, as the talent window shows them.
local ICONS = {
    WARRIOR = { "Ability_Rogue_Eviscerate", "Ability_Warrior_InnerRage", "INV_Shield_06" },
    PALADIN = { "Spell_Holy_HolyBolt", "Spell_Holy_DevotionAura", "Spell_Holy_AuraOfLight" },
    HUNTER = { "Ability_Hunter_BeastTaming", "Ability_Marksmanship", "Ability_Hunter_SwiftStrike" },
    ROGUE = { "Ability_Rogue_Eviscerate", "Ability_BackStab", "Ability_Stealth" },
    PRIEST = { "Spell_Holy_WordFortitude", "Spell_Holy_HolyBolt", "Spell_Shadow_ShadowWordPain" },
    SHAMAN = { "Spell_Nature_Lightning", "Spell_Nature_LightningShield", "Spell_Nature_MagicImmunity" },
    MAGE = { "Spell_Holy_MagicalSentry", "Spell_Fire_FireBolt02", "Spell_Frost_FrostBolt02" },
    WARLOCK = { "Spell_Shadow_DeathCoil", "Spell_Shadow_Metamorphosis", "Spell_Shadow_RainOfFire" },
    DRUID = { "Spell_Nature_StarFall", "Ability_Racial_BearForm", "Ability_Racial_BearForm", "Spell_Nature_HealingTouch" },
}
-- What each class holds, by weapon subclass: main hand, off hand.
local HANDS = { WARRIOR = { 7, 4 }, PALADIN = { 5 }, HUNTER = { 6 }, ROGUE = { 15, 15 }, SHAMAN = { 4, 4 } }
local STAFF = { 10 }
local MIXED = { "on", "bags", "soon", "none", "on" }

local S = { class = "MAGE", spec = 1, scene = "mixed", dual = false, covered = false, warlock = true, young = false,
    gear = false, carrot = false, zone = 1 }
Demo.state = S
local frame, row

-- Feral has two lists on one tree, chosen as in the game: by the settings
-- page's round buttons or the demo's own two.
local function feral(i) return S.class == "DRUID" and (i == 2 or i == 3) end
local function listOf(i, group)
    if feral(i) then i = Own.FeralTank(group) and 3 or 2 end
    return S.class .. "." .. Demo.SPECS[S.class][i]
end
function Demo.List() return listOf(S.spec, 1) end

-- What the invented character's line n is doing in this scene.
local function doing(n)
    if S.scene == "mixed" then return MIXED[(n - 1) % #MIXED + 1] end
    if S.scene == "ready" then return "on" end
    return S.scene
end

-- The reads of the scene, for Consumables.Tiles.
function Demo.Reads()
    local real = ns.ConsumablesLive.READS
    local level = S.young and 40 or 60
    local auras, counts, enchants = {}, {}, {}
    local function put(spell, left, item)
        local _, icon = Own.Item(item)
        auras[#auras + 1] = { spellId = spell, expirationTime = left, icon = icon }
    end
    for n, line in ipairs(C.Lines(Demo.List())) do
        local what = doing(n)
        local item = C.Best(line, level)
        local left = what == "on" and 52 * 60 or what == "soon" and 6 * 60 or nil
        if line.kind == "weapon" then
            if left then enchants[C.MAIN] = left end
            if what == "on" and S.scene == "ready" then enchants[C.OFF] = left end
            if what == "bags" or S.scene == "mixed" then
                for _, id in ipairs(line.items) do counts[id] = 5 end
            end
        elseif line.kind == "bags" then
            if what ~= "none" and what ~= "empty" then counts[item] = 3 end
        elseif left then
            local spell = line.kind ~= "food" and D.ITEMS[item][2] or next(real.FOOD)
            put(spell, left, item)
            counts[item] = 2
        elseif what == "bags" then
            counts[item] = 5
        end
    end
    if S.covered then
        put(next(real.INTELLECT), 50 * 60, 13512)
        put(next(D.SPIRIT), 50 * 60, 13512)
    end
    local hands = HANDS[S.class] or STAFF
    return {
        isSecret = API.IsSecret, FOOD = real.FOOD, INTELLECT = real.INTELLECT,
        now = function() return 0 end,
        level = function() return level end,
        aurasSecret = function() return S.scene == "unknown" end,
        aura = function(i) return auras[i] end,
        enchant = function(slot)
            if S.scene == "unknown" then error("demo") end
            local left = enchants[slot]
            return left and { enchantID = 1, remainingTimeMs = left * 1000, hasExpirationTime = true } or nil
        end,
        weapon = function(slot)
            local sub = hands[slot - C.MAIN + 1]
            if sub then return 1, C.WEAPON, sub end
        end,
        count = function(id) return counts[id] or 0 end,
        warlock = function() return S.warlock end,
    }
end

function Demo.Tiles()
    local list = Demo.List()
    return C.Tiles(list, S.class, function(line) return Own.Ticked(list, line) end, Demo.Reads())
end

-- The header's reads, in a trinket for the forests: Zul'Gurub, then raids and
-- wings (an area id) that show every biome between them;
-- « gear »: a broken weapon and nothing around the neck; « carrot »: the trinket
-- left on from the ride.
Demo.RAIDS = { { 309 }, { 409 }, { 531 }, { 2981, 16587 }, { 3052, 17182 }, { 3052, 17183 } }
Demo.TRINKET, Demo.CARROT, Demo.STAFF = 18470, 11122, 18609
function Demo.Head()
    local wear = S.gear and { [16] = 0, [5] = 64, [7] = 71 } or { [16] = 82, [5] = 90, [7] = 96 }
    return ns.ConsumablesHead.Read({
        isSecret = API.IsSecret, BIOMES = ns.BiomeData,
        spec = function() return Own.Spec() end,
        instance = function() return Demo.RAIDS[S.zone][1] end,
        where = function() return "raid" end,
        subzone = function() return Demo.RAIDS[S.zone][2] and "wing" or "" end,
        areaName = function(id) return id == Demo.RAIDS[S.zone][2] and "wing" or nil end,
        item = function(slot)
            if slot == 2 and S.gear then return nil end
            return slot == 13 and Demo.TRINKET or slot == 14 and S.carrot and Demo.CARROT or slot == 16 and Demo.STAFF or 1
        end,
        itemText = function(_, id) return ns.ConsumablesRow.ItemText(id) end,
        equipLoc = function() return "INVTYPE_2HWEAPON" end,
        kind = function() return C.WEAPON, 10 end,
        check = function(kind) return Own.Check(kind) end,
        durability = function(slot) if wear[slot] then return wear[slot], 100 end end,
        threshold = function() return PP.db.raidRepairThreshold end,
        level = function() return S.young and 40 or 60 end, cap = function() return 60 end,
    })
end

-- The invented character's talents, for the options page: the spec shown, and
-- with dual spec the next one.
local function specs()
    local function group(i, g)
        local list = listOf(i, g)
        return { list = list, name = L("CONSO_SPEC_" .. (list:gsub("%.", "_"))),
            icon = "Interface\\Icons\\" .. ICONS[S.class][i] }
    end
    local other = S.spec % #Demo.SPECS[S.class] + 1
    if feral(S.spec) then other = 4 end
    return { active = 1, group(S.spec, 1), S.dual and group(other, 2) or nil }
end

--------------------------------------------------------------------------------
-- The window
--------------------------------------------------------------------------------

local function button(parent, width, click)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetScript("OnClick", function() click(b); Demo.Refresh(true) end)
    return b
end

local function className(class)
    local names = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
    return type(names) == "table" and names[class] or class
end

-- Where the real one goes: the player's own place, else beside this window.
local function place()
    if ns.ConsumablesRow.PlaceMoved(row) then return end
    row:ClearAllPoints()
    row:SetPoint("BOTTOM", frame, "TOP", 0, ns.ConsumablesLive.GAP)
end

local function build()
    local f = CreateFrame("Frame", "ParsePartoutConsumablesDemo", UIParent)
    frame = f
    f:SetSize(323, 112)                      -- the game's window, at its place
    f:SetPoint("CENTER", UIParent, "CENTER", 0, -10)
    f:SetFrameStrata("DIALOG")
    f:Hide()
    local back = f:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.06, 0.05, 0.04, 0.95)
    f.title = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    f.title:SetPoint("TOP", 0, -12)
    f.text = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    f.text:SetPoint("CENTER", 0, 0)
    f.text:SetWidth(290)

    local p = CreateFrame("Frame", nil, f)
    p:SetSize(560, 204)
    p:SetPoint("TOP", f, "BOTTOM", 0, -14)
    local pback = p:CreateTexture(nil, "BACKGROUND")
    pback:SetAllPoints()
    pback:SetColorTexture(0.03, 0.03, 0.05, 0.9)

    f.classes = {}
    local coords = rawget(_G, "CLASS_ICON_TCOORDS")
    for i, class in ipairs(Demo.CLASSES) do
        local b = CreateFrame("Button", nil, p)
        b:SetSize(32, 32)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", 94 + (i - 1) * 42, -12)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
        local c = type(coords) == "table" and coords[class]
        if c then b.icon:SetTexCoord(c[1], c[2], c[3], c[4]) end
        b.gold = b:CreateTexture(nil, "BACKGROUND")
        b.gold:SetPoint("TOPLEFT", -3, 3)
        b.gold:SetPoint("BOTTOMRIGHT", 3, -3)
        b.gold:SetColorTexture(0.91, 0.69, 0.23, 1)
        b.class = class
        b:SetScript("OnClick", function() S.class, S.spec = class, 1; Demo.Refresh(true) end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(className(class))
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.classes[i] = b
    end
    f.specs = {}
    for i = 1, 4 do f.specs[i] = button(p, 132, function()
        S.spec = i
        if feral(i) then Own.SetFeralTank(1, i == 3) end
    end) end
    f.scenes = {}
    for i, scene in ipairs(Demo.SCENES) do
        local b = button(p, 104, function() S.scene = scene end)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", 12 + (i - 1) * 108, -86)
        b.scene = scene
        f.scenes[i] = b
    end
    f.toggles = {}
    for i, key in ipairs({ "covered", "warlock", "young", "dual", "gear", "carrot", "zone", "glass" }) do
        local b = button(p, 132, function()
            if key == "zone" then S.zone = S.zone % #Demo.RAIDS + 1 return end
            S[key] = not S[key]
            if key == "glass" then PP.Theme.Preview(S.glass and "glass" or "forever") end
        end)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", 10 + (i - 1) % 4 * 136, i <= 4 and -114 or -142)
        b.key = key
        f.toggles[i] = b
    end
    f.options = button(p, 180, function() PP.Options.Open("OPTIONS_CONSO") end)
    f.options:SetPoint("BOTTOMRIGHT", p, "BOTTOM", -4, 10)
    f.close = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    f.close:SetSize(180, 22)
    f.close:SetPoint("BOTTOMLEFT", p, "BOTTOM", 4, 10)
    f.close:SetScript("OnClick", function() Demo.Stop() end)

    row = ns.ConsumablesRow.New(f)
    ns.ConsumablesRow.Handle(row, "raidConsoPos", place, function() Demo.Stop() end)
    f:SetScript("OnEvent", function() Demo.Stop() end)
end

local function pressed(b, on)
    if on then b:LockHighlight() else b:UnlockHighlight() end
end

-- Redraws the demo; `page`: the options page too (its character changed).
function Demo.Refresh(page)
    if not Demo.Running() then return end
    frame.title:SetText(L("CONSO_DEMO_TITLE"))
    frame.text:SetText(L("CONSO_DEMO_TEXT"))
    for _, b in ipairs(frame.classes) do b.gold:SetShown(b.class == S.class) end
    local list = Demo.SPECS[S.class]
    if feral(S.spec) then S.spec = Own.FeralTank(1) and 3 or 2 end
    for i, b in ipairs(frame.specs) do
        b:SetShown(list[i] ~= nil)
        if list[i] then
            b:ClearAllPoints()
            b:SetPoint("TOP", b:GetParent(), "TOP", (i - (#list + 1) / 2) * 136, -56)
            b:SetText(L("CONSO_SPEC_" .. S.class .. "_" .. list[i]))
            pressed(b, i == S.spec)
        end
    end
    for _, b in ipairs(frame.scenes) do
        b:SetText(L("CONSO_DEMO_" .. b.scene))
        pressed(b, b.scene == S.scene)
    end
    for _, b in ipairs(frame.toggles) do
        b:SetText(L("CONSO_DEMO_" .. b.key))
        if b.key ~= "zone" then pressed(b, S[b.key]) end
    end
    frame.options:SetText(L("CONSO_DEMO_OPTIONS"))
    frame.close:SetText(L("CONSO_DEMO_CLOSE"))
    local d = Own.Demo()
    d.class = S.class
    row:Draw(Demo.Tiles(), Demo.Head())
    place()
    if page then PP.Options.Refresh() end
end

function Demo.Running() return frame ~= nil and frame:IsShown() end

function Demo.Start()
    if PP.RaidGate.InCombat() then return false end
    if not frame then build() end
    API.RegisterEvents(frame, { "PLAYER_REGEN_DISABLED", "READY_CHECK" })   -- the real window goes there
    S.glass = PP.Theme.Now() == "glass"
    frame:Show()
    Own.SetDemo({ class = S.class, specs = specs, settings = {} })
    Demo.Refresh(true)
    return true
end

function Demo.Stop()
    if not Demo.Running() then return end
    frame:UnregisterEvent("PLAYER_REGEN_DISABLED")
    frame:UnregisterEvent("READY_CHECK")
    frame:Hide()
    PP.Theme.Preview(nil)
    Own.SetDemo(nil)
end

Own.OnItems(function() Demo.Refresh() end)
Own.OnChange(function() Demo.Refresh() end)

-- /pp demo conso: opens or closes it (RaidGate.ConsumablesDemo).
PP.Raid.ConsumablesDemo = function()
    if Demo.Running() then Demo.Stop() return true end
    return Demo.Start()
end

Demo._test = { frame = function() return frame, row end }
