-- ConsumablesLive.lua: the player's own consumables at a ready check, on the
-- client (#197, docs/RAID-HELPERS.md 10.6). READY_CHECK, whoever started it,
-- shows a row above the game's window; its payload is never read. Nothing is
-- sent or said, no item is used, no field of Blizzard's frame is written.
--
-- While the row is up, and only then, what can change it asks for one redraw
-- on the next frame. It goes at the check's end, when the group is left, a
-- fight starts, a loading screen comes or the feature is turned off, and
-- doesn't come back for that check; the player's right click hides it the same.

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local API = PP.API
local Gate = PP.RaidGate
local Own = PP.ConsumablesOwn
local C = PP.Consumables
local Data = ns.BuffsData
local KEY = "consumables"

local Live = {}
ns.ConsumablesLive = Live

Live.TICK = 5          -- seconds between two redraws of the minutes
Live.GAP = 8           -- the row above the game's window
Live.WATCH = { "WEAPON_ENCHANT_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "GROUP_ROSTER_UPDATE",
    "UPDATE_INVENTORY_DURABILITY", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
    "UNIT_CONNECTION", "ADDON_RESTRICTION_STATE_CHANGED", "READY_CHECK_FINISHED", "GROUP_LEFT",
    "PLAYER_REGEN_DISABLED", "PLAYER_LEAVING_WORLD" }
local ENDS = { READY_CHECK_FINISHED = true, GROUP_LEFT = true, PLAYER_REGEN_DISABLED = true, PLAYER_LEAVING_WORLD = true }

local function isTrue(fn, ...)
    local ok, v = pcall(fn, ...)
    return ok and not API.IsSecret(v) and v == true
end

local INTELLECT
for _, b in ipairs(Data.BUFFS) do if b.key == "intellect" then INTELLECT = b.ids end end

-- Whether a connected warlock is in the group, the player included.
local function warlock()
    local home = rawget(_G, "LE_PARTY_CATEGORY_HOME") or 1
    local n = GetNumGroupMembers(home)
    if API.IsSecret(n) or type(n) ~= "number" then n = 0 end
    local units = ns.Report.Units(isTrue(IsInRaid, home), n)
    for _, unit in ipairs(units) do
        local ok, _, class = pcall(UnitClass, unit)
        if ok and not API.IsSecret(class) and class == "WARLOCK" and isTrue(UnitIsConnected, unit) then return true end
    end
    return false
end

Live.READS = {
    isSecret = API.IsSecret,
    FOOD = Data.FOOD, INTELLECT = INTELLECT,
    now = function() return GetTime() end,
    level = function() return UnitLevel("player") end,
    aurasSecret = function()
        local s = rawget(_G, "C_Secrets")
        local fn = type(s) == "table" and s.ShouldAurasBeSecret
        if type(fn) ~= "function" then return false end
        return fn()
    end,
    aura = function(i) return C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL") end,
    enchant = function(slot) return C_PaperDollInfo.GetTemporaryEnchantmentInfo(slot) end,
    weapon = function(slot)
        local id = GetInventoryItemID("player", slot)
        if API.IsSecret(id) or id == nil then return id end
        local known, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
        if known == nil then error("no item info") end
        return id, class, sub
    end,
    count = function(id) return C_Item.GetItemCount(id) end,
    warlock = warlock,
}

-- The tiles now, always the logged-in character's (Codex on #259).
function Live.Tiles()
    local class, list = Own.List()
    return C.Tiles(list, class, function(line) return Own.Ticked(list, line, true) end, Live.READS)
end

-- The header's (10.9).
Live.HEAD = {
    isSecret = API.IsSecret, BIOMES = ns.BiomeData,
    spec = function() return Own.Spec(true) end,
    instance = function() return (select(8, GetInstanceInfo())) end,
    where = function() return (select(2, GetInstanceInfo())) end,
    subzone = function() return GetSubZoneText() end,
    areaName = function(id) return C_Map.GetAreaInfo(id) end,
    item = function(slot) return GetInventoryItemID("player", slot) end,
    itemText = ns.RepairLive.ItemText,
    equipLoc = function(id) return (select(4, C_Item.GetItemInfoInstant(id))) end,
    kind = function(id) return select(6, C_Item.GetItemInfoInstant(id)) end,
    check = function(kind) return Own.Check(kind, true) end,
    durability = function(slot) return GetInventoryItemDurability(slot) end,
    threshold = function() return PP.db.raidRepairThreshold end,
    level = Live.READS.level, cap = API.LevelCap,
}
function Live.Head() return ns.ConsumablesHead.Read(Live.HEAD) end

local row, act          -- the frame, and the activation it's up for (nil: down)
local queued = false
local watcher = CreateFrame("Frame")

function Live.IsUp() return act ~= nil end
-- The panel when it's on the screen: the player's buffs (#198) go around it.
function Live.Shown() return act ~= nil and row and row:IsShown() and row or nil end
local function moved() ns.MyBuffsLive.Place() end

local function hide()
    act = nil
    for _, e in ipairs(Live.WATCH) do pcall(watcher.UnregisterEvent, watcher, e) end
    pcall(watcher.UnregisterEvent, watcher, "UNIT_AURA")
    if row then row:Hide() end
    moved()
end

local function draw()
    if act == nil then return end
    if not ns.Current(KEY, act) then hide() return end
    local game = rawget(_G, "ReadyCheckFrame")
    local own = ns.ConsumablesRow.Moved(row)     -- where the player put it: the whole screen's height
    row:Draw(Live.Tiles(), Live.Head(), own and UIParent:GetTop() or not own and Live.Room(game) or nil)
    if not own then Live.Place(row, game) else ns.ConsumablesRow.PlaceMoved(row) end
    moved()
end

-- The height the panel may take: the larger of the screen's room above the
-- game's window and below it; nil when it can't be read.
function Live.Room(game)
    if type(game) ~= "table" then return nil end
    local top, bottom, screen = game:GetTop(), game:GetBottom(), UIParent:GetTop()
    if not (top and bottom and screen) then return nil end
    return math.max(screen - top, bottom) - Live.GAP
end

-- Above the game's window, growing upward; under it when the screen's top
-- has no room for it (many warnings on a short screen, Codex on #261), never
-- over its buttons. Clamped to the screen when neither side has room.
function Live.Place(f, game)
    f:ClearAllPoints()
    if type(game) ~= "table" then f:SetPoint("CENTER", UIParent, "CENTER", 0, 100) return end
    local top, bottom, high, screen = game:GetTop(), game:GetBottom(), f:GetHeight(), UIParent:GetTop()
    if top and bottom and high and screen and top + Live.GAP + high > screen and bottom - Live.GAP - high >= 0 then
        f:SetPoint("TOP", game, "BOTTOM", 0, -Live.GAP)
    else
        f:SetPoint("BOTTOM", game, "TOP", 0, Live.GAP)
    end
end

local function redrawSoon()
    if queued or act == nil then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        draw()
    end)
end

local function show()
    if not row then
        row = ns.ConsumablesRow.New(UIParent)
        ns.ConsumablesRow.Handle(row, "raidConsoPos", draw, hide)
    end
    act = ns.Activation(KEY)
    local token = {}
    Live.token = token
    API.RegisterEvents(watcher, Live.WATCH)
    local ok, err = pcall(watcher.RegisterUnitEvent, watcher, "UNIT_AURA", "player")
    if not ok then API.Fail("raid consumables", err) end
    draw()
    local function tick()
        if act == nil or Live.token ~= token then return end
        draw()
        C_Timer.After(Live.TICK, tick)
    end
    C_Timer.After(Live.TICK, tick)
end

watcher:SetScript("OnEvent", function(_, event)
    if ENDS[event] then hide() else redrawSoon() end
end)

local ready = CreateFrame("Frame")
ready:SetScript("OnEvent", function()
    if Gate.InCombat() then return end
    show()
end)

Own.OnItems(redrawSoon)

ns.Feature({
    key = KEY,
    Enable = function() API.RegisterEvents(ready, { "READY_CHECK" }) end,
    Disable = function()
        ready:UnregisterEvent("READY_CHECK")
        hide()
    end,
    Apply = redrawSoon,
})

Live._test = { row = function() return row end, watcher = watcher, ready = ready }
