-- Consumables.lua: the player's own consumables, the core, pure (#197,
-- docs/RAID-HELPERS.md section 10). Every client read is handed in:
-- ConsumablesOwn.lua (the character's settings and spec) and the raid plugin's
-- ConsumablesLive.lua (the row at the ready check) feed it.
--
-- A list is a spec's needs (ConsumablesData.LISTS, from Wowhead's guides). A
-- need is one line of the settings and one tile of the row, met by the
-- guide's item or a weaker one of the same kind. What can't be read is
-- unknown, never missing.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local D = PP.ConsumablesData
local C = {}
PP.Consumables = C

C.SOON = 600               -- under ten minutes left: runs out soon
C.WALK = 255               -- the auras walked at most: past it, the walk isn't trusted
C.MAIN, C.OFF = 16, 17     -- the weapon slots
C.WEAPON = 2               -- item class Weapon
-- Subclasses no coating goes on (Apotheca's list): bows, guns, miscellaneous,
-- thrown, crossbows, wands, fishing poles.
C.UNCOATABLE = { [2] = true, [3] = true, [14] = true, [16] = true, [18] = true, [19] = true, [20] = true }
-- What a stone or a mage's scroll fits, by weapon subclass: the client's
-- SpellEquippedItems at 71542 (a weightstone goes on a fist weapon too, the
-- sword scroll on a one-handed sword alone).
local STONE = { [0] = "sharp", [1] = "sharp", [6] = "sharp", [7] = "sharp", [8] = "sharp", [15] = "sharp",
                [4] = "blunt", [5] = "blunt", [10] = "blunt", [13] = "blunt" }
local SCROLL = { [10] = "staff", [15] = "dagger", [7] = "sword" }
-- Who coats the off hand too.
local OFF_HAND = { ROGUE = true, WARRIOR = true, ["SHAMAN.enhancement"] = true }

--------------------------------------------------------------------------------
-- The lists
--------------------------------------------------------------------------------

-- With no spec: any combat food, and the Healthstone (not ticked, as everywhere).
local ANY = { { "food", {}, { "food_any" } }, { "healthstone", {}, { "healthstone" } } }

local lines = {}
-- A list's lines, in order: { key, kind, on (its default tick), items (best
-- first: the guide's, then the weaker ones) }. No list: ANY's.
function C.Lines(list)
    local k = list or ""
    if lines[k] then return lines[k] end
    local out = {}
    for _, row in ipairs(list and D.LISTS[list] or ANY) do
        local need = D.NEEDS[row[1]]
        local items, seen = {}, {}
        local function add(ids)
            for _, id in ipairs(ids) do
                if not seen[id] then
                    seen[id] = true
                    items[#items + 1] = id
                end
            end
        end
        add(row[2])
        for _, group in ipairs(row[3]) do add(D.MORE[group]) end
        out[#out + 1] = { key = row[1], kind = need.kind, on = need.on and not row[4], items = items }
    end
    lines[k] = out
    return out
end

-- The list of a talent tree (its skill line); feral's tank one when chosen.
function C.ListOf(line, tank)
    local list = D.TREES[line]
    if list == "DRUID.feral" and tank then return "DRUID.feraltank" end
    return list
end

function C.Usable(id, level)
    local it = D.ITEMS[id]
    return it ~= nil and (type(level) ~= "number" or it[1] <= level)
end

-- The item that stands for a line: its first usable one, else its first.
function C.Best(line, level)
    for _, id in ipairs(line.items) do
        if C.Usable(id, level) then return id end
    end
    return line.items[1]
end

--------------------------------------------------------------------------------
-- The spec, from the talents
--------------------------------------------------------------------------------

-- Each spec group's tree with the most points (a tie: the first in the game's
-- order): { active, [g] = { line, name, icon } or { why } }, or nil when the
-- class's trees can't be read. why: "points" (none spent), "unread".
-- r: tree() the class's trait tree, displays(tree), groups() how many spec
-- groups, active(), config(g), points(config, ids); isSecret.
function C.Specs(r)
    local function call(fn, ...)
        local ok, v = pcall(fn, ...)
        if not ok or r.isSecret(v) then return nil end
        return v
    end
    local function number(v) return not r.isSecret(v) and type(v) == "number" and v or nil end
    local tree = number(call(r.tree))
    local displays = tree and call(r.displays, tree)
    if type(displays) ~= "table" or #displays == 0 then return nil end
    local order, ids = {}, {}
    for i, d in ipairs(displays) do
        if type(d) ~= "table" or not number(d.groupID) or not number(d.skillLineID) then return nil end
        order[i] = d
    end
    table.sort(order, function(a, b) return (number(a.orderIndex) or 0) < (number(b.orderIndex) or 0) end)
    for i, d in ipairs(order) do ids[i] = d.groupID end

    local out = { active = number(call(r.active)) or 1 }
    for g = 1, math.max(1, math.min(number(call(r.groups)) or 1, 2)) do
        local config = number(call(r.config, g))
        local infos = config and config > 0 and call(r.points, config, ids)
        if type(infos) ~= "table" then
            out[g] = { why = "unread" }
        else
            local spent = {}
            local readable = true
            for _, info in ipairs(infos) do
                local c = type(info) == "table" and type(info.currencyInfos) == "table" and info.currencyInfos[1]
                local n = type(c) == "table" and number(c.spent)
                local id = type(info) == "table" and number(info.traitNodeGroupID)
                if id and n then spent[id] = n elseif c then readable = false end
            end
            local best, most
            for _, d in ipairs(order) do
                local n = spent[d.groupID] or 0          -- a tree with no point has no entry
                if n > (most or 0) then best, most = d, n end
            end
            if not readable then out[g] = { why = "unread" }
            elseif not best then out[g] = { why = "points" }
            else
                local name = best.displayName
                out[g] = { line = best.skillLineID, name = not r.isSecret(name) and type(name) == "string" and name or nil,
                           icon = number(best.icon) }
            end
        end
    end
    return out
end

--------------------------------------------------------------------------------
-- The tiles
--------------------------------------------------------------------------------

-- The player's helpful auras, { [spell id] = { left (seconds, nil when it
-- doesn't expire), icon } }, or nil when any of it can't be trusted.
local function auras(r)
    local okS, secret = pcall(r.aurasSecret)
    if not okS or r.isSecret(secret) or secret == true then return nil end
    local now = r.now()
    local out = {}
    for i = 1, C.WALK do
        local ok, a = pcall(r.aura, i)
        if not ok or r.isSecret(a) then return nil end
        if a == nil then return out end
        if type(a) ~= "table" then return nil end
        local id, ends = a.spellId, a.expirationTime
        if r.isSecret(id) or type(id) ~= "number" or r.isSecret(ends) or type(ends) ~= "number" then return nil end
        local left = ends > 0 and math.max(0, ends - now) or nil
        local had = out[id]
        if not had or (had.left and (not left or left > had.left)) then
            out[id] = { left = left, icon = not r.isSecret(a.icon) and a.icon or nil }
        end
    end
    return nil
end

-- The one that lasts longest among the auras `has(id)` accepts.
local function longest(have, has)
    local best
    for id, a in pairs(have) do
        if has(id) and (not best or (best.left and (not a.left or a.left > best.left))) then
            best = { spell = id, left = a.left, icon = a.icon }
        end
    end
    return best
end

-- A line's items in the bags: the best usable one held and its count, whether
-- any is usable at all, and whether every count was read.
local function bags(line, r, level, fits)
    local usable, read, first = false, true, nil
    for _, id in ipairs(line.items) do
        if C.Usable(id, level) and (not fits or fits(id)) then
            usable = true
            first = first or id
            local ok, n = pcall(r.count, id)
            if not ok or r.isSecret(n) or type(n) ~= "number" then read = false
            elseif n > 0 then return { item = id, count = n, usable = true, read = true } end
        end
    end
    return { item = first, count = 0, usable = usable, read = read }
end

local function finish(t, running, held)
    t.item, t.count = held.item, held.count
    if running then
        t.left, t.icon, t.spell = running.left, running.icon, running.spell
        t.state = running.left and running.left < C.SOON and "soon" or "on"
    elseif held.count > 0 then t.state = "bags"
    elseif held.read then t.state = "none"
    else t.state = "unknown" end
    return t
end

-- What an item puts on a weapon: "oil", "stone", "scroll" or "poison"; nil for
-- none we know.
function C.Coating(item)
    local row = item and D.ITEMS[item]
    if not row then return nil end
    local fit = row[3]
    if fit then return (fit == "any" or fit == "sharp" or fit == "blunt") and "stone" or "scroll" end
    for _, group in ipairs({ "poison_instant", "poison_deadly" }) do
        for _, id in ipairs(D.MORE[group]) do if id == item then return "poison" end end
    end
    return "oil"
end

local function weapon(out, line, r, level, slot)
    local ok, id, class, sub = pcall(r.weapon, slot)
    local known = ok and not r.isSecret(id) and not r.isSecret(class) and not r.isSecret(sub)
    local t = { key = "weapon", kind = "weapon", slot = slot, line = line }
    if not known then
        t.state = "unknown"
        t.item = C.Best(line, level)
        out[#out + 1] = t
        return
    end
    if type(id) ~= "number" or class ~= C.WEAPON or C.UNCOATABLE[sub] then return end
    local held = bags(line, r, level, function(item)
        local fit = D.ITEMS[item][3]
        if not fit then return true end
        if fit == "any" then return STONE[sub] ~= nil end
        return STONE[sub] == fit or SCROLL[sub] == fit
    end)
    local okE, e = pcall(r.enchant, slot)
    local running
    if not okE or r.isSecret(e) or (e ~= nil and type(e) ~= "table") then
        running = "unknown"
    elseif e then
        local expires, ms = e.hasExpirationTime, e.remainingTimeMs
        if r.isSecret(e.enchantID) or r.isSecret(expires) or r.isSecret(ms) then running = "unknown"
        elseif type(e.enchantID) == "number" and e.enchantID > 0 then
            running = { left = expires ~= false and type(ms) == "number" and ms / 1000 or nil }
        end
    end
    if running == nil and not held.usable then return end
    if running == "unknown" then
        t.item, t.count, t.state = held.item or C.Best(line, level), held.count, "unknown"
    else
        finish(t, running, held)
    end
    out[#out + 1] = t
end

-- A class buff on the player that makes a need pointless: only these two, and
-- only while the buff is read on the player (the owner; Codex F21).
function C.Covered(key, have, r)
    local ids = key == "intellect" and r.INTELLECT or key == "spirit" and D.SPIRIT or nil
    if not ids or not have then return false end
    for id in pairs(have) do
        if ids[id] then return true end
    end
    return false
end

-- The row's tiles for a list: { key, kind, slot (a weapon's), state, left,
-- icon, spell, item, count, line }. state: "on", "soon", "bags", "none",
-- "unknown"; "have" for what is only counted (a Healthstone, a potion).
-- ticked(line) says whether the player wants it; class is the player's token.
-- r: isSecret, now(), level(), aurasSecret(), aura(i), enchant(slot),
-- weapon(slot) (item id, class, subclass), count(item), warlock() (one is
-- connected in the group), FOOD and INTELLECT (the plugin's BuffsData).
function C.Tiles(list, class, ticked, r)
    local out = {}
    local okL, level = pcall(r.level)
    if not okL or r.isSecret(level) or type(level) ~= "number" then level = nil end
    local have = auras(r)
    for _, line in ipairs(C.Lines(list)) do
        if ticked(line) then
            if line.kind == "weapon" then
                weapon(out, line, r, level, C.MAIN)
                if OFF_HAND[class] or OFF_HAND[list or ""] then weapon(out, line, r, level, C.OFF) end
            elseif line.kind == "bags" then
                local held = bags(line, r, level)
                local wanted = held.usable
                if line.key == "healthstone" and wanted then
                    local ok, w = pcall(r.warlock)
                    wanted = ok and not r.isSecret(w) and w == true
                end
                if wanted then
                    out[#out + 1] = { key = line.key, kind = line.kind, line = line, item = held.item, count = held.count,
                        state = held.count > 0 and "have" or held.read and "none" or "unknown" }
                end
            elseif not C.Covered(line.key, have, r) then
                local held = bags(line, r, level)
                local t = { key = line.key, kind = line.kind, line = line }
                local running
                if have then
                    local set = line.kind == "flask" and D.FLASKS or line.kind == "food" and r.FOOD
                    if not set then
                        set = {}
                        for _, id in ipairs(line.items) do
                            if D.ITEMS[id][2] then set[D.ITEMS[id][2]] = true end
                        end
                    end
                    running = longest(have, function(id) return set[id] == true end)
                end
                if running or held.usable then
                    if have then finish(t, running, held)
                    else t.item, t.count, t.state = held.item, held.count, "unknown" end
                    out[#out + 1] = t
                end
            end
        end
    end
    return out
end
