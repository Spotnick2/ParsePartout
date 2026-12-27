-- LootDemo.lua: /pp demo butin (dev builds), the boss's loot window on an
-- invented boss, anywhere (#213): the real drawing and its real place, on items
-- the client has. Nothing is sent, and its button writes nothing in chat.

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local API = PP.API
local L = function(...) return PP.L(...) end

local Demo = {}
ns.LootDemo = Demo

-- A weapon, a cloak, two of one ring, a robe: any epic or rare will do, if
-- Forever has it (one it lacks says « Chargement… » for ever).
Demo.ITEMS = { { "17075", 1 }, { "18510", 1 }, { "18821", 2 }, { "14152", 1 } }

local panel
local on, posted = false, false

local function stop()
    on = false
    if panel then
        panel:UnregisterAllEvents()
        panel:Hide()
    end
end

function Demo.Draw()
    if not on then return end
    local rows = {}
    for i, it in ipairs(Demo.ITEMS) do
        rows[i] = ns.LootLive.Item(it[1])
        rows[i].count = it[2]
    end
    panel:Draw({ title = L("LOOT_BOSS", L("LOOT_DEMO_BOSS")), rows = rows,
        button = L(posted and "LOOT_PUBLISHED" or "LOOT_PUBLISH_RAID"), live = not posted })
    ns.LootLive.Place(panel)
    panel:Show()
end

PP.ConsumablesOwn.OnItems(function() Demo.Draw() end)

-- /pp demo butin: opens or closes it (RaidGate.LootDemo).
PP.Raid.LootDemo = function()
    if on then stop() return true end
    if PP.RaidGate.InCombat() then return false end
    if not panel then
        panel = ns.LootPanel.New(UIParent, function()
            posted = true
            Demo.Draw()
        end)
        ns.ConsumablesRow.Handle(panel, "raidLootPos", function() ns.LootLive.Place(panel) end, stop, "LOOT_HIDE")
        panel:SetScript("OnEvent", stop)
    end
    API.RegisterEvents(panel, { "PLAYER_REGEN_DISABLED" })
    on, posted = true, false
    Demo.Draw()
    return true
end

Demo._test = { panel = function() return panel end }
