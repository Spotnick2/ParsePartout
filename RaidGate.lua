-- RaidGate.lua: Parse Partout's side of the raid and dungeon helpers (#194,
-- docs/RAID-HELPERS.md section 3.2). The plugin, ParsePartout_Raid, is
-- load-on-demand: this file decides when to load it and tells it when its
-- inputs change. With every feature off it never loads.
--
-- The gate: the module's switch (`raidHelpers`) on, at least one feature in
-- FEATURES on and running in the current instance type (IsInInstance's, right
-- at PLAYER_ENTERING_WORLD: measured, FOREVER-PROBE.md, raidseul), and out of
-- combat, read as the lockdown OR UnitAffectingCombat("player"): after a
-- /reload in combat the lockdown still reads false at PLAYER_ENTERING_WORLD
-- while the player is in the fight (run #816). In combat it waits for
-- PLAYER_REGEN_ENABLED, where the whole gate is read again. Read at every
-- PLAYER_ENTERING_WORLD and switch change; no guild or group condition.
--
-- A refused load (disabled, missing) or one that raised is recorded once in
-- /pp erreurs and not tried again this session. Once loaded, every world
-- entry and switch change calls PP.Raid.Refresh(): the plugin turns each
-- feature on or off from the context (the client can't unload an addon).

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local Gate = {}
PP.RaidGate = Gate

Gate.ADDON = "ParsePartout_Raid"

-- The built features, one row each: its key, its setting, and the instance
-- types (IsInInstance's second return) it runs in. The plugin reads `where`
-- from here, so the two can't disagree. A type's value is true, or the
-- setting that chooses it (the bar's content, #229: "none" is the world
-- outside instances). A setting may be a function answering true or not: the
-- consumables' are the character's (#197, ConsumablesOwn.lua).
Gate.FEATURES = {
    { key = "repair", setting = "raidRepair", where = { raid = true } },
    { key = "tools", setting = "raidTools",
        where = { raid = "raidToolsRaid", party = "raidToolsDungeon", none = "raidToolsWorld" } },
    -- The missing buffs report (#205): wherever a group checks, town included.
    { key = "report", setting = "raidReadyReport", where = { raid = true, party = true, none = true } },
    -- The player's own consumables at a ready check (#197).
    { key = "consumables", setting = function() return PP.ConsumablesOwn.On() end,
        where = { raid = true, party = function() return PP.ConsumablesOwn.Dungeon() or PP.ConsumablesOwn.Anywhere() end,
            none = function() return PP.ConsumablesOwn.Anywhere() end } },
    -- The Tarnished Undermine Real left on a dungeon boss (#201).
    { key = "real", setting = "raidReal", where = { party = true } },
    -- Who is missing a buff the player can cast, at a ready check (#198): only
    -- for the classes that have one, so nothing loads for the others.
    { key = "mybuffs", setting = function() return PP.db.raidMyBuffs == true and Gate.CanBuff() end,
        where = { raid = true, party = true, none = function() return PP.ConsumablesOwn.Anywhere() end } },
    -- Who isn't ready and why, for the leader and assistants (#205): raids only
    -- (the owner, 2026-12-22), its demo aside.
    { key = "lead", setting = "raidLeadPanel", where = { raid = true } },
    -- What a boss dropped, shared with the group (#213): raids; dungeons in the
    -- session's test mode (dev builds, `/pp butin partout`).
    { key = "loot", setting = "raidLoot", where = { raid = true, party = function() return Gate.LootAnywhere() end } },
}

local lootAnywhere = false
function Gate.LootAnywhere() return lootAnywhere and PP.IsDev() == true end
function Gate.SetLootAnywhere(on) lootAnywhere = on == true end

-- The classes with a group buff in BuffsData.lua (test_raid_mybuffs compares them).
Gate.BUFFERS = { PRIEST = true, DRUID = true, MAGE = true, PALADIN = true }
function Gate.CanBuff()
    local ok, _, class = pcall(UnitClass, "player")
    return ok and not API.IsSecret(class) and Gate.BUFFERS[class] == true
end

-- "idle", "waiting" (for the end of combat), "loaded" or "refused".
local status = "idle"
local refusal
local waiter

function Gate.Status() return status end
function Gate.Enabled() return PP.db ~= nil and PP.db.raidHelpers ~= false end

-- The instance type and id now: "raid", "party", "none"... and
-- GetInstanceInfo()'s 8th return. A secret or a raise reads as "none".
function Gate.Context()
    local ok, inside, kind = pcall(IsInInstance)
    if not ok or API.IsSecret(inside) or API.IsSecret(kind) or type(kind) ~= "string" then return "none", nil end
    local id
    local okI, _, _, _, _, _, _, _, instanceID = pcall(GetInstanceInfo)
    if okI and not API.IsSecret(instanceID) and type(instanceID) == "number" then id = instanceID end
    return kind, id
end

local function feature(key)
    for _, f in ipairs(Gate.FEATURES) do
        if f.key == key then return f end
    end
    return nil
end

-- Whether a feature should run in an instance type: the module and its own
-- switch on, and the type one of its `where`, true or its setting on.
function Gate.Runs(key, kind)
    local f = feature(key)
    if not f or not Gate.Enabled() then return false end
    if type(f.setting) == "function" then
        if f.setting() ~= true then return false end
    elseif PP.db[f.setting] == false then
        return false
    end
    local w = f.where[kind]
    if type(w) == "function" then return w() == true end
    if type(w) == "string" then return PP.db[w] == true end
    return w == true
end

-- Whether any feature runs in this instance type.
local function wanted(kind)
    for _, f in ipairs(Gate.FEATURES) do
        if Gate.Runs(f.key, kind) then return true end
    end
    return false
end

-- The player is in a fight: the lockdown, or UnitAffectingCombat (true before
-- the lockdown after a /reload in combat, run #816).
function Gate.InCombat()
    if API.InCombat() then return true end
    local ok, v = pcall(UnitAffectingCombat, "player")
    return ok and not API.IsSecret(v) and v == true
end

-- The plugin's Refresh, when it installed one (a PLUGIN_API mismatch installs nothing).
local function refresh()
    local Raid = rawget(PP, "Raid")
    if type(Raid) ~= "table" or type(Raid.Refresh) ~= "function" then return end
    local ok, err = pcall(Raid.Refresh)
    if not ok then API.Fail("raid refresh", err) end
end

local function load()
    local loaded, reason = API.LoadAddOn(Gate.ADDON)
    if loaded then
        status = "loaded"
        refresh()
    else
        -- nil: the call raised; false: the client's refusal (MISSING, DISABLED...).
        status = "refused"
        refusal = reason or "?"
        API.Fail("raid", refusal)
    end
end

local function stopWaiting()
    if waiter then waiter:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    if status == "waiting" then status = "idle" end
end

-- Loads the plugin when the gate holds, or tells it what changed.
function Gate.Check()
    if status == "loaded" then return refresh() end
    if status == "refused" then return end
    if not wanted((Gate.Context())) then return stopWaiting() end
    if Gate.InCombat() then
        if status == "waiting" then return end
        status = "waiting"
        if not waiter then
            waiter = CreateFrame("Frame")
            waiter:SetScript("OnEvent", function()
                stopWaiting()
                Gate.Check()
            end)
        end
        API.RegisterEvents(waiter, { "PLAYER_REGEN_ENABLED" })
        return
    end
    stopWaiting()
    load()
end

-- A switch changed (Settings.SetRaidHelpers and each feature's): on, the gate
-- is read; off, a loaded plugin turns that feature off in its Refresh.
function Gate.Toggled() Gate.Check() end

-- A demo of the plugin's (dev builds): the plugin loaded for it, wherever the
-- player is, then its demo opened or closed; `refused`, the line when it can't.
local function demo(name, refused)
    if status ~= "loaded" and status ~= "refused" and not Gate.InCombat() then
        stopWaiting()
        load()
    end
    local Raid = rawget(PP, "Raid")
    local toggle = type(Raid) == "table" and Raid[name]
    if type(toggle) ~= "function" or not toggle() then API.Print(PP.L(refused)) end
end
-- /pp demo conso (#197), real (#201), buffs (#198), appel (#205) and butin (#213).
function Gate.LootDemo() demo("LootDemo", "LOOT_DEMO_REFUSED") end
function Gate.ConsumablesDemo() demo("ConsumablesDemo", "CONSO_DEMO_REFUSED") end
function Gate.RealDemo() demo("RealDemo", "RAID_REAL_DEMO_REFUSED") end
function Gate.MyBuffsDemo() demo("MyBuffsDemo", "MYBUFFS_DEMO_REFUSED") end
function Gate.LeadDemo() demo("LeadDemo", "LEAD_DEMO_REFUSED") end

-- /pp appel (#205): the leader's panel, shown again or closed. Loads nothing.
function Gate.LeadToggle()
    local Raid = rawget(PP, "Raid")
    local toggle = type(Raid) == "table" and Raid.LeadToggle
    if type(toggle) ~= "function" or not toggle() then API.Print(PP.L("LEAD_NOTHING")) end
end

-- /pp butin (#213): the newest boss's loot, shown again or hidden. Loads nothing.
function Gate.LootToggle()
    local Raid = rawget(PP, "Raid")
    local toggle = type(Raid) == "table" and Raid.LootToggle
    if type(toggle) ~= "function" or not toggle() then API.Print(PP.L("LOOT_NOTHING")) end
end

-- A feature's finer setting or the language changed: a loaded plugin's
-- features take it (PP.Raid.Apply); nothing loads for it.
function Gate.Apply(key)
    if status ~= "loaded" then return end
    local Raid = rawget(PP, "Raid")
    if type(Raid) ~= "table" or type(Raid.Apply) ~= "function" then return end
    local ok, err = pcall(Raid.Apply, key)
    if not ok then API.Fail("raid apply", err) end
end

local entry = CreateFrame("Frame")
entry:SetScript("OnEvent", function() Gate.Check() end)
API.RegisterEvents(entry, { "PLAYER_ENTERING_WORLD" })

-- One line for /pp erreurs, in the addon's language.
function Gate.StateText()
    if not Gate.Enabled() then return PP.L("RAID_STATE_OFF") end
    if status == "loaded" then
        local Raid = rawget(PP, "Raid")
        if type(Raid) ~= "table" or type(Raid.Active) ~= "function" then return PP.L("RAID_STATE_MISMATCH") end
        local on = Raid.Active()
        if #on == 0 then return PP.L("RAID_STATE_INERT") end
        local names = {}
        for _, key in ipairs(on) do names[#names + 1] = PP.L("RAID_FEATURE_" .. key) end
        return PP.L("RAID_STATE_ACTIVE", table.concat(names, ", "))
    end
    if status == "waiting" then return PP.L("RAID_STATE_WAITING") end
    if status == "refused" then return PP.L("RAID_STATE_REFUSED", API.Reason(refusal)) end
    return PP.L("RAID_STATE_IDLE")
end

Gate._test = {
    reset = function()
        stopWaiting()
        status, refusal = "idle", nil
    end,
}

--------------------------------------------------------------------------------
-- The raid tools bar's own keys (#239, Bindings.xml): Suivante, Appel and
-- Pull, which the game has no binding for. Their names in Key Bindings, in
-- the addon's language (at login and on a language change).
--------------------------------------------------------------------------------

function Gate.BindingNames()
    BINDING_HEADER_PARSEPARTOUT = "Parse Partout"
    BINDING_NAME_PARSEPARTOUT_RAID_NEXT = PP.L("RAID_TOOLS_KEY_NEXT")
    BINDING_NAME_PARSEPARTOUT_RAID_READY = PP.L("RAID_TOOLS_KEY_READY")
    BINDING_NAME_PARSEPARTOUT_RAID_PULL = PP.L("RAID_TOOLS_KEY_PULL")
    -- Each mark's (#241), by the client's own mark names.
    for m = 1, 8 do
        local name = rawget(_G, "RAID_TARGET_" .. m)
        if type(name) ~= "string" or name == "" then name = tostring(m) end
        _G["BINDING_NAME_PARSEPARTOUT_RAID_MARK" .. m] = PP.L("RAID_TOOLS_KEY_MARK", name)
    end
end

-- The bar turned off in a fight but still answering until its end (the
-- plugin's PP.RaidToolsPending): the Options page says so.
function Gate.ToolsPending()
    local f = PP.RaidToolsPending
    if type(f) ~= "function" then return false end
    local ok, v = pcall(f)
    return ok and v == true
end

-- A key's body: the bar's, once the plugin is loaded (PP.RaidToolsKey),
-- else a line saying the bar isn't active here. Suivante's key reaches it
-- only when no override took the key (ToolsLive's keySync).
function PP.RaidKey(which)
    local key = PP.RaidToolsKey
    if type(key) == "function" then
        local ok, err = pcall(key, which)
        if not ok then API.Fail("raid key", err) end
        return
    end
    API.Print(PP.L("RAID_TOOLS_KEY_OFF"))
end

