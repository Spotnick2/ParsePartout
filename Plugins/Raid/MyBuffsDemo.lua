-- MyBuffsDemo.lua: /pp demo buffs (dev builds), the panel of who is missing the
-- player's buffs on an invented raid (#198). A stand-in for the game's ready
-- check window, holding the demo's own buttons, and the real panel under it: its
-- rules, its drawing and its tooltips are the real ones, only the raid is
-- invented. Nothing is cast, sent or saved.

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local API = PP.API
local L = function(...) return PP.L(...) end

local Demo = {}
ns.MyBuffsDemo = Demo

Demo.CLASSES = { "PRIEST", "DRUID", "MAGE", "PALADIN" }
Demo.SCENES = { "raid", "party", "fine" }
local S = { class = "PRIEST", scene = "raid" }
Demo.state = S
local NOW = 1000

-- Wholly invented: a name, a class, a subgroup, and what they have: "on",
-- "soon", "none", "unknown" or "dead".
local PEOPLE = {
    { "Aubépine", "PRIEST", 1, "on" }, { "Brasier", "MAGE", 1, "on" }, { "Corvin", "WARRIOR", 1, "on" },
    { "Dentelle", "DRUID", 1, "soon" }, { "Écorce", "HUNTER", 1, "on" },
    { "Farandole", "WARLOCK", 2, "none" }, { "Givrelin", "MAGE", 2, "none" }, { "Hululotte", "PRIEST", 2, "none" },
    { "Ivraie", "ROGUE", 2, "none" }, { "Jonquille", "PALADIN", 2, "none" },
    { "Korrigan", "WARRIOR", 3, "on" }, { "Luciole", "SHAMAN", 3, "none" }, { "Mirabelle", "HUNTER", 3, "none" },
    { "Noisetier", "DRUID", 3, "soon" }, { "Ondine", "MAGE", 3, "unknown" },
    { "Pivoine", "WARLOCK", 4, "dead" }, { "Quenouille", "PRIEST", 4, "on" }, { "Roncier", "ROGUE", 4, "unknown" },
    { "Sarrasin", "PALADIN", 4, "on" }, { "Tisane", "SHAMAN", 4, "none" },
}

function Demo.Read()
    local all = ns.MyBuffs.Mine(S.class, function() return true end, ns.BuffsData)
    local members = {}
    for i = 1, S.scene == "party" and 5 or #PEOPLE do
        -- The party: the raid's third group, a bit of each.
        local p = PEOPLE[S.scene == "party" and i + 10 or i]
        local what, auras = S.scene == "fine" and "on" or p[4], nil
        if what ~= "unknown" then
            auras = {}
            if what == "on" or what == "soon" then
                for _, b in ipairs(all) do auras[b.spell] = NOW + (what == "on" and 3000 or 300) end
            end
        end
        members[i] = { name = p[1], full = p[1], label = p[1], class = p[2], group = S.scene ~= "party" and p[3] or nil,
            dead = what == "dead", auras = auras }
    end
    return ns.MyBuffs.Read(members, all, NOW, PP.Consumables.SOON)
end

local frame, panel

local function button(x, y, click)
    local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    b:SetSize(104, 22)
    b:SetPoint("TOPLEFT", frame, "TOPLEFT", 12 + (x - 1) * 108, y)
    b:SetScript("OnClick", function() click(); Demo.Refresh() end)
    return b
end

-- Where the real one goes: the player's own place, else beside this window.
local function place()
    if ns.ConsumablesRow.PlaceMoved(panel) then return end
    panel:ClearAllPoints()
    panel:SetPoint("TOP", frame, "BOTTOM", 0, -ns.MyBuffsLive.GAP)
end

local function build()
    local f = CreateFrame("Frame", "ParsePartoutMyBuffsDemo", UIParent)
    frame = f
    f:SetSize(452, 100)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, -10)
    f:SetFrameStrata("DIALOG")
    f:Hide()
    local back = f:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.06, 0.05, 0.04, 0.95)
    f.title = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    f.title:SetPoint("TOP", 0, -12)
    f.classes, f.scenes = {}, {}
    for i, class in ipairs(Demo.CLASSES) do
        f.classes[i] = button(i, -36, function() S.class = class end)
    end
    for i, scene in ipairs(Demo.SCENES) do
        f.scenes[i] = button(i, -64, function() S.scene = scene end)
    end
    f.glass = button(4, -64, function()
        S.glass = not S.glass
        PP.Theme.Preview(S.glass and "glass" or "forever")
    end)
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetPoint("TOPRIGHT", 2, 2)
    f.close:SetScript("OnClick", function() Demo.Stop() end)
    panel = ns.MyBuffsPanel.New(f)
    ns.ConsumablesRow.Handle(panel, "raidMyBuffsPos", place, function() Demo.Stop() end)
    f:SetScript("OnEvent", function() Demo.Stop() end)
end

local function pressed(b, on)
    if on then b:LockHighlight() else b:UnlockHighlight() end
end

function Demo.Refresh()
    if not Demo.Running() then return end
    frame.title:SetText(L("CONSO_DEMO_TITLE"))
    local names = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
    for i, class in ipairs(Demo.CLASSES) do
        frame.classes[i]:SetText(type(names) == "table" and names[class] or class)
        pressed(frame.classes[i], class == S.class)
    end
    for i, scene in ipairs(Demo.SCENES) do
        frame.scenes[i]:SetText(L("MYBUFFS_DEMO_" .. scene))
        pressed(frame.scenes[i], scene == S.scene)
    end
    frame.glass:SetText(L("CONSO_DEMO_glass"))
    pressed(frame.glass, S.glass)
    panel:Draw(Demo.Read())
    place()
    panel:Show()
end

function Demo.Running() return frame ~= nil and frame:IsShown() end

function Demo.Stop()
    if not Demo.Running() then return end
    frame:UnregisterAllEvents()
    frame:Hide()
    PP.Theme.Preview(nil)
end

-- /pp demo buffs: opens or closes it (RaidGate.MyBuffsDemo).
PP.Raid.MyBuffsDemo = function()
    if Demo.Running() then Demo.Stop() return true end
    if PP.RaidGate.InCombat() then return false end
    if not frame then build() end
    API.RegisterEvents(frame, { "PLAYER_REGEN_DISABLED", "READY_CHECK" })   -- the real window goes there
    S.glass = PP.Theme.Now() == "glass"
    frame:Show()
    Demo.Refresh()
    return true
end

Demo._test = { frame = function() return frame, panel end }
