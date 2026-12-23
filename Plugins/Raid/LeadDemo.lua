-- LeadDemo.lua: /pp demo appel (dev builds), the leader's ready check panel on an
-- invented raid, anywhere (#205). A small window of buttons and the real panel,
-- its rules, its drawing and its place the real ones. Nothing is sent, no check
-- started.

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local API = PP.API
local L = function(...) return PP.L(...) end

local Demo = {}
ns.LeadDemo = Demo

Demo.SIZES = { 10, 20, 40 }
Demo.SCENES = { "running", "result", "fine", "messy" }
local S = { size = 20, scene = "running" }
Demo.state = S

-- Wholly invented.
local NAMES = { "Aubépine", "Brasier", "Corvin", "Dentelle", "Écorce", "Farandole", "Givrelin", "Hululotte", "Ivraie",
    "Jonquille", "Korrigan", "Luciole", "Mirabelle", "Noisetier", "Ondine", "Pivoine", "Quenouille", "Roncier",
    "Sarrasin", "Tisane" }
local CLASSES = { "PRIEST", "WARRIOR", "MAGE", "DRUID", "ROGUE", "PALADIN", "HUNTER", "WARLOCK", "SHAMAN" }
local FLASKS = {}
for id in pairs(PP.ConsumablesData.FLASKS) do FLASKS[#FLASKS + 1] = id end
table.sort(FLASKS)

function Demo.Read()
    local D, fine = ns.BuffsData, S.scene == "fine"
    local full = { [next(D.FOOD)] = true }
    for _, b in ipairs(D.BUFFS) do full[next(b.ids)] = true end
    local core, statuses, members = ns.Lead.New(), {}, {}
    for i = 1, S.size do
        local first = NAMES[(i - 1) % #NAMES + 1]
        local surname = i > #NAMES and "Dubois" or "Vaillefer"
        local m = { unit = ("raid%02d"):format(i), guid = "demo" .. i, class = CLASSES[(i - 1) % #CLASSES + 1], name = first,
            full = first .. " " .. surname, group = math.ceil(i / 5), dead = false, auras = full }
        m.label = S.size > #NAMES and m.full or first
        local status = "ready"
        if S.scene == "messy" then                                           -- the layout's worst: a bit of everything, often
            if i % 8 == 2 or i % 8 == 3 or i % 8 == 5 then                   -- fifteen of forty, each lacking other things
                m.auras = {}
                for j, b in ipairs(D.BUFFS) do
                    if (i + j) % 3 == 0 then m.auras[next(b.ids)] = true end
                end
                if i % 2 == 0 then m.auras[next(D.FOOD)] = true end
            elseif i % 16 == 7 then m.auras = nil end
            if i % 8 == 0 then m.offline, m.auras, status = true, nil, "waiting"
            elseif i % 3 == 1 then status = "waiting"
            elseif i % 9 == 5 then status = "notready"
            elseif i % 13 == 6 then m.dead = true end
        elseif not fine then
            if i == 3 then m.auras = {}                                      -- ready, with nothing on
            elseif i == 4 then m.auras = { [next(D.BUFFS[1].ids)] = true }
            elseif i == 5 then status = "notready"
            elseif i == 6 or i % 9 == 0 then status = "waiting"
            elseif i == 7 then m.offline, m.auras, status = true, nil, "waiting"
            elseif i == 8 then m.auras = nil
            elseif i == 10 then m.dead = true end
        end
        if m.auras and (fine or i % 3 ~= 0) then                             -- two of three with a flask
            local own = { [FLASKS[i % #FLASKS + 1]] = true }
            for id in pairs(m.auras) do own[id] = true end
            m.auras = own
        end
        statuses[i], members[i] = { guid = m.guid, status = status }, m
    end
    ns.Lead.Sweep(core, statuses)
    if not fine and S.scene ~= "messy" then members[2].guid = "demo-late" end                       -- joined since
    local d = ns.Lead.Read(core, members, D.BUFFS, D.FOOD, S.scene ~= "running" and S.scene ~= "messy", true,
        PP.ConsumablesData.FLASKS, ns.LeadLive.Wants)
    if S.scene == "result" or fine then d.at = "21:04" end
    return d
end

local frame, panel

local function button(x, y, click)
    local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    b:SetSize(104, 22)
    b:SetPoint("TOPLEFT", frame, "TOPLEFT", 12 + (x - 1) * 108, y)
    b:SetScript("OnClick", function() click(); Demo.Refresh() end)
    return b
end

local function build()
    local f = CreateFrame("Frame", "ParsePartoutLeadDemo", UIParent)
    frame = f
    f:SetSize(452, 100)
    f:SetPoint("CENTER", UIParent, "CENTER", -200, -10)
    f:SetFrameStrata("DIALOG")
    f:Hide()
    local back = f:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.06, 0.05, 0.04, 0.95)
    f.title = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    f.title:SetPoint("TOP", 0, -12)
    f.sizes, f.scenes = {}, {}
    for i, size in ipairs(Demo.SIZES) do
        f.sizes[i] = button(i, -36, function() S.size = size end)
    end
    for i, scene in ipairs(Demo.SCENES) do
        f.scenes[i] = button(i, -64, function() S.scene = scene end)
    end
    f.glass = button(4, -36, function()
        S.glass = not S.glass
        PP.Theme.Preview(S.glass and "glass" or "forever")
    end)
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetPoint("TOPRIGHT", 2, 2)
    f.close:SetScript("OnClick", function() Demo.Stop() end)
    panel = ns.LeadPanel.New(function() Demo.Stop() end)
    f:SetScript("OnEvent", function() Demo.Stop() end)
end

local function pressed(b, on)
    if on then b:LockHighlight() else b:UnlockHighlight() end
end

function Demo.Refresh()
    if not Demo.Running() then return end
    frame.title:SetText(L("CONSO_DEMO_TITLE"))
    for i, size in ipairs(Demo.SIZES) do
        frame.sizes[i]:SetText(L("LEAD_DEMO_SIZE", size))
        pressed(frame.sizes[i], size == S.size)
    end
    for i, scene in ipairs(Demo.SCENES) do
        frame.scenes[i]:SetText(L("LEAD_DEMO_" .. scene))
        pressed(frame.scenes[i], scene == S.scene)
    end
    frame.glass:SetText(L("CONSO_DEMO_glass"))
    pressed(frame.glass, S.glass)
    panel:Draw(Demo.Read())
    panel:Show()
end

function Demo.Running() return frame ~= nil and frame:IsShown() end

function Demo.Stop()
    if not Demo.Running() then return end
    frame:UnregisterAllEvents()
    frame:Hide()
    panel:Hide()
    PP.Theme.Preview(nil)
end

-- /pp demo appel: opens or closes it (RaidGate.LeadDemo).
PP.Raid.LeadDemo = function()
    if Demo.Running() then Demo.Stop() return true end
    if PP.RaidGate.InCombat() then return false end
    if not frame then build() end
    API.RegisterEvents(frame, { "PLAYER_REGEN_DISABLED", "READY_CHECK" })   -- the real panel goes there
    S.glass = PP.Theme.Now() == "glass"
    frame:Show()
    Demo.Refresh()
    return true
end

Demo._test = { frame = function() return frame, panel end }
