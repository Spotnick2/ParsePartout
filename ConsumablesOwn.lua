-- ConsumablesOwn.lua: the character's side of the consumables (#197,
-- docs/RAID-HELPERS.md 10.2 and 10.6): its settings, whether the row is on for
-- it, its spec read from the talents, and the items' names and icons.
--
-- Everything is the character's (the owner, 2026-12-21), in
-- ParsePartoutDB.raidConsumables[guid] = { on, dungeon, feralTank, ticks, checks },
-- only what differs from the defaults. On by default for a raider and the
-- ranks above, by the character's own rank in Parse Partout, off for everyone
-- else; the player's own choice wins either way.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local C = PP.Consumables
local Own = {}
PP.ConsumablesOwn = Own

--------------------------------------------------------------------------------
-- The character's settings
--------------------------------------------------------------------------------

local demo        -- the demo's character (ConsumablesDemo): its settings live and die with it

local function guid() return API.PlayerGuid() end

-- The character's table, or nil; `make` creates it. The demo stands in for
-- the ticks and the feral choice only: whether the row runs stays the player's.
-- `live`: the logged-in character's, even while the demo runs (the real row).
local function mine(key, make, live)
    if demo and not live and key ~= "on" and key ~= "dungeon" then return demo.settings end
    local all = PP.db and rawget(PP.db, "raidConsumables")
    local id = guid()
    if type(all) ~= "table" or not id then return nil end
    if type(all[id]) ~= "table" and make then all[id] = {} end
    return type(all[id]) == "table" and all[id] or nil
end

-- Sets a value (nil clears it), dropping the tables left empty.
local function set(path, value)
    local t = mine(path[1], value ~= nil)
    if not t then return end
    local chain = { t }
    for i = 1, #path - 1 do
        local k = path[i]
        if type(t[k]) ~= "table" then
            if value == nil then return end
            t[k] = {}
        end
        t = t[k]
        chain[#chain + 1] = t
    end
    t[path[#path]] = value
    for i = #chain, 2, -1 do
        if next(chain[i]) == nil then chain[i - 1][path[i - 1]] = nil end
    end
    if next(chain[1]) == nil and not (demo and chain[1] == demo.settings) then
        rawget(PP.db, "raidConsumables")[guid()] = nil
    end
end

local function get(live, ...)
    local t = mine((...), false, live)
    for i = 1, select("#", ...) do
        if type(t) ~= "table" then return nil end
        t = t[(select(i, ...))]
    end
    return t
end

-- The last rank read for the character, this session: an incomplete read
-- changes nothing. true for a raider and above, false for another rank.
local ranks = {}
local function readRank()
    local id = guid()
    if not id or not PP.Roster.Home() or not PP.Roster.CompleteRows() then return end
    local row = PP.Roster.ByGuid(id)
    if not row then return end
    local role = PP.Directory.RoleOf(row.rank, row.rankIndex)
    ranks[id] = role == "raider" or role == "leader"
end

-- The default of the switch: on for a raider and above, in Parse Partout.
function Own.Default()
    local id = guid()
    return id ~= nil and PP.Roster.Home() and ranks[id] == true
end
-- Whether the row is on for this character (RaidGate's setting).
function Own.On()
    local v = get(false, "on")
    if type(v) == "boolean" then return v end
    return Own.Default()
end
function Own.Dungeon() return get(false, "dungeon") == true end

-- A dev build's test, for the session only, never saved: a real ready check
-- outside an instance shows the panel too (`/pp conso partout`).
local anywhere = false
function Own.Anywhere() return anywhere and PP.IsDev() == true end
function Own.SetAnywhere(on) anywhere = on == true end
function Own.FeralTank(group, live) return get(live, "feralTank", group) == true end

-- Whether a line of a list is ticked: the player's choice, else its default.
function Own.Ticked(list, line, live)
    local v = get(live, "ticks", list or "", line.key)
    if type(v) == "boolean" then return v end
    return line.on
end
function Own.Changed(list) return get(false, "ticks", list or "") ~= nil end

-- Each setter: a value equal to the default is cleared, so a new default
-- reaches everyone who left it alone.
local was = false          -- the switch's answer the gate last acted on
function Own.SetOn(on)
    if on == Own.Default() then set({ "on" }, nil) else set({ "on" }, on) end
    was = Own.On()         -- its caller toggles the gate (Settings)
end
function Own.SetDungeon(on) set({ "dungeon" }, on or nil) end
function Own.SetFeralTank(group, on) set({ "feralTank", group }, on or nil) end
function Own.SetTick(list, key, on)
    for _, line in ipairs(C.Lines(list)) do
        if line.key == key then
            if on == line.on then set({ "ticks", list or "", key }, nil) else set({ "ticks", list or "", key }, on) end
        end
    end
end
-- The equipment's checks (10.9), in the page's order, and their defaults. The
-- biome's is opt-in (#200): most of that gear is for one biome, and a raid keeps its own.
Own.CHECKS = { { key = "broken", on = true }, { key = "empty", on = true }, { key = "utility", on = true },
    { key = "biome", on = false } }
local function checkDefault(kind)
    for _, c in ipairs(Own.CHECKS) do if c.key == kind then return c.on end end
    return false
end
function Own.Check(kind, live)
    local v = get(live, "checks", kind)
    if type(v) == "boolean" then return v end
    return checkDefault(kind)
end
function Own.SetCheck(kind, on)
    if on == checkDefault(kind) then set({ "checks", kind }, nil) else set({ "checks", kind }, on) end
end
function Own.Reset(list) set({ "ticks", list or "" }, nil) end

-- A tick, the feral choice or the language changed (Settings): the demo redraws.
local told = {}
function Own.OnChange(fn) told[#told + 1] = fn end
function Own.Tell() for _, fn in ipairs(told) do fn() end end

-- The roster can come after PLAYER_ENTERING_WORLD, and a rank can change: the
-- gate is read again only when the answer moved.
PP.Roster.OnChange(function()
    if not PP.db then return end
    readRank()
    local now = Own.On()
    if now == was then return end
    was = now
    PP.RaidGate.Toggled()
    PP.Options.Refresh()
end)

--------------------------------------------------------------------------------
-- The spec
--------------------------------------------------------------------------------

local function api(ns, name)
    local t = rawget(_G, ns)
    local fn = type(t) == "table" and t[name]
    assert(type(fn) == "function", ns .. "." .. name .. " is absent")
    return fn
end
local READS = {
    isSecret = API.IsSecret,
    tree = function()
        local spec = api("PlayerUtil", "GetCurrentSpecID")()
        if API.IsSecret(spec) or type(spec) ~= "number" then return nil end
        return api("C_ClassTalents", "GetTraitTreeForSpec")(spec)
    end,
    displays = function(tree) return api("C_Traits", "GetGroupDisplayInfoByTreeID")(tree) end,
    groups = function() return GetNumSpecGroups() end,
    active = function() return api("C_SpecializationInfo", "GetActiveSpecGroup")() end,
    config = function(g) return api("C_SpecializationInfo", "GetCombatConfigIDForSpecGroup")(g) end,
    points = function(config, ids) return api("C_Traits", "GetGroupCurrencyInfo")(config, ids) end,
}

-- The class token played, and its specs (Consumables.Specs), each group with
-- its `list`; the demo's while it runs, unless `live`.
function Own.Specs(live)
    if demo and not live then return demo.class, demo.specs() end
    local ok, _, class = pcall(UnitClass, "player")
    if not ok or API.IsSecret(class) then class = nil end
    local specs = C.Specs(READS)
    for g = 1, 2 do
        local s = specs and specs[g]
        if s and s.line then s.list = C.ListOf(s.line, Own.FeralTank(g, live)) end
    end
    return class, specs
end
-- The class and the list the real row uses now, never the demo's; no list:
-- no spec, any food.
function Own.List()
    local class, specs = Own.Specs(true)
    local s = specs and specs[specs.active]
    return class, s and s.list
end

-- The active spec as the panel names it: { name, icon }, or { why } when there
-- is none to read. A feral says which of its two lists is used.
function Own.Spec(live)
    local _, specs = Own.Specs(live)
    local s = specs and specs[specs.active]
    if not s or not s.list then return { why = s and s.why or "unread" } end
    local name = s.name or "?"
    if s.line and (s.list == "DRUID.feral" or s.list == "DRUID.feraltank") then
        name = name .. " (" .. PP.L(Own.FeralTank(specs.active, live) and "CONSO_FERAL_TANK" or "CONSO_FERAL_DPS") .. ")"
    end
    return { name = name, icon = s.icon }
end

-- The settings page's sections, the active spec's first: { list, name, icon,
-- groups (the spec groups on it), active, why }. Two groups on one list are
-- one section. With no spec to read for the active group: `why`, and the
-- short list the row then uses (list nil). A second group that can't be read
-- has its `why` and no list to show (`empty`).
function Own.Sections()
    local _, specs = Own.Specs()
    if not specs then return { { why = "unread", groups = {}, active = true } } end
    local out = {}
    for _, g in ipairs({ specs.active, specs.active == 1 and 2 or 1 }) do
        local s = specs[g]
        local active = g == specs.active
        if active and not (s and s.list) then
            out[1] = { why = s and s.why or "unread", groups = { g }, active = true }
        elseif s and out[1] and out[1].list and out[1].list == s.list then
            out[1].groups[2] = g
        elseif s then
            out[#out + 1] = { list = s.list, name = s.name, icon = s.icon, groups = { g }, active = active,
                why = not s.list and (s.why or "unread") or nil, empty = not s.list or nil }
        end
    end
    return out
end

--------------------------------------------------------------------------------
-- The items, as the client names them
--------------------------------------------------------------------------------

local pending, listeners = {}, {}    -- item id -> true while asked, false once answered
function Own.OnItems(fn) listeners[#listeners + 1] = fn end

local function plain(v) if API.IsSecret(v) then return nil end return v end

-- An item's name (nil until the client has it: asked once), icon and quality.
function Own.Item(id)
    local ok, _, _, _, _, icon = pcall(C_Item.GetItemInfoInstant, id)
    icon = ok and plain(icon) or nil
    local okN, name, _, quality = pcall(C_Item.GetItemInfo, "item:" .. id)
    name = okN and plain(name) or nil
    if type(name) ~= "string" or name == "" then
        name = nil
        if pending[id] == nil then
            pending[id] = true                 -- before the request: it can answer at once
            if not pcall(C_Item.RequestLoadItemDataByID, id) then pending[id] = false end
        end
    end
    return name, icon, okN and plain(quality) or nil
end

local queued = false
local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, _, id)
    if API.IsSecret(id) or not pending[id] then return end
    pending[id] = false
    if queued then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        for _, fn in ipairs(listeners) do fn() end
    end)
end)
API.RegisterEvents(events, { "ITEM_DATA_LOAD_RESULT" })

-- A need's name; « Arme (main gauche) » for the off hand.
function Own.NeedName(key, slot)
    if slot == C.OFF then return PP.L("CONSO_NEED_weapon_off") end
    return PP.L("CONSO_NEED_" .. key)
end

-- The short one, above an icon: « Main gauche »; with `hands`, both weapons
-- are shown and the main one is « Main droite »; with one, what goes on it
-- (`item`): « Huile », « Pierre d'arme ».
function Own.ShortName(key, slot, hands, item)
    if key == "weapon" and hands then return PP.L(slot == C.OFF and "CONSO_SHORT_offhand" or "CONSO_SHORT_mainhand") end
    local coating = key == "weapon" and C.Coating(item)
    if coating then return PP.L("CONSO_SHORT_" .. coating) end
    return PP.L("CONSO_SHORT_" .. key)
end

--------------------------------------------------------------------------------
-- The demo (ConsumablesDemo.lua, dev builds)
--------------------------------------------------------------------------------

-- `d`: { class, specs(), settings = {} }, or nil at its end. While it runs the
-- settings page shows and changes the demo's character, saved nowhere.
function Own.SetDemo(d)
    demo = d
    PP.Options.Refresh()
end
function Own.Demo() return demo end

Own._test = { reset = function() ranks, was = {}, false end }
