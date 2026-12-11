-- ArmorySheet.lua: the Armory sheet's core (#134, docs/ARMORY.md section 7):
-- a guildmate's equipment and talents from the Armory pack, as models the
-- drawer draws. Pure: no client call, every input passed in, so the tests load
-- it alone.
--
-- The pack keeps each character's sheet as two strings (a quarter of the memory
-- of tables, measured in game): only the character the drawer shows is decoded.
--   g = "item:enchant[:bonus...];...": 17 slots in SLOTS' order, "" when empty;
--   t = "active;group;group": a group is "s1,s2,s3" then "node,rank" pairs, or
--       "x,s1,s2,s3" when only its totals are known (never a guessed build).
-- The trees are the pack's Talents.lua (ParsePartoutArmoryData.talents, rev 1):
-- per class, three trees, each nodes [TraitNodeID] = { tier, column, max,
-- entry, spell } and edges { from, to, type }.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Sheet = {}
PP.ArmorySheet = Sheet

Sheet.REV = 1          -- the Talents.lua revision this reader knows

-- The slots, in the pack's order (Battle.net's, armory_pack.py SHEET_SLOTS):
-- its key, the client's inventory slot (for the empty slot's icon) and its
-- section on the sheet.
Sheet.SLOTS = {
    { "HEAD", 1, "armor" }, { "NECK", 2, "accessories" }, { "SHOULDER", 3, "armor" },
    { "BACK", 15, "armor" }, { "CHEST", 5, "armor" }, { "WRIST", 9, "armor" },
    { "HANDS", 10, "armor" }, { "WAIST", 6, "armor" }, { "LEGS", 7, "armor" },
    { "FEET", 8, "armor" }, { "FINGER_1", 11, "accessories" }, { "FINGER_2", 12, "accessories" },
    { "TRINKET_1", 13, "accessories" }, { "TRINKET_2", 14, "accessories" },
    { "MAIN_HAND", 16, "weapons" }, { "OFF_HAND", 17, "weapons" }, { "RANGED", 18, "weapons" },
}
Sheet.SECTIONS = { "armor", "accessories", "weapons" }

-- The class tokens' ids (ChrClasses), the Talents.lua's keys.
Sheet.CLASS_IDS = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5,
                    SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }

-- TraitEdge types: 2 a prerequisite, 3 required, 0 drawn only.
Sheet.EDGE_DRAWN = 0

local function split(s, sep)
    local out = {}
    for part in (s .. sep):gmatch("([^" .. sep .. "]*)" .. sep) do out[#out + 1] = part end
    return out
end

local function numbers(s)
    local out = {}
    for _, part in ipairs(split(s, s:find(":", 1, true) and ":" or ",")) do
        local n = tonumber(part)
        if not n or not part:match("^%d+$") then return nil end
        out[#out + 1] = n
    end
    return out
end

-- g's 17 slots: each false (empty) or { item, enchant, bonus = { ... } }; nil
-- when the string isn't one.
function Sheet.DecodeGear(g)
    if type(g) ~= "string" then return nil end
    local parts = split(g, ";")
    if #parts ~= #Sheet.SLOTS then return nil end
    local out = {}
    for i, part in ipairs(parts) do
        if part == "" then
            out[i] = false
        else
            local n = numbers(part)
            if not n or #n < 2 then return nil end
            local bonus = {}
            for j = 3, #n do bonus[#bonus + 1] = n[j] end
            out[i] = { item = n[1], enchant = n[2], bonus = bonus }
        end
    end
    return out
end

-- The item string the client links and shows: item:id:enchant, ten empty
-- fields, then the bonus count and bonuses; trailing empty fields dropped.
-- Measured: PartoutProbe's fiche, F4, 17 of 17 the equipped item's tooltip.
function Sheet.ItemString(slot)
    local f = { tostring(slot.item), (slot.enchant or 0) > 0 and tostring(slot.enchant) or "" }
    for _ = 3, 12 do f[#f + 1] = "" end
    if slot.bonus and #slot.bonus > 0 then
        f[#f + 1] = tostring(#slot.bonus)
        for _, b in ipairs(slot.bonus) do f[#f + 1] = tostring(b) end
    end
    while #f > 1 and f[#f] == "" do f[#f] = nil end
    return "item:" .. table.concat(f, ":")
end

-- t: { active = i, [i] = { spent = { a, b, c }, ranks = { [node] = rank } } };
-- a totals-only group has ranks = nil. nil when the string isn't one.
function Sheet.DecodeTalents(t)
    if type(t) ~= "string" then return nil end
    local parts = split(t, ";")
    local active = tonumber(parts[1])
    if not parts[1]:match("^[12]$") or #parts < 2 or #parts > 3 or not parts[active + 1] then return nil end
    local out = { active = active }
    for i = 2, #parts do
        local body = parts[i]
        local totals = body:match("^x,(.*)$")
        local n = numbers(totals or body)
        if not n or #n < 3 or (totals and #n ~= 3) or (#n - 3) % 2 ~= 0 then return nil end
        local g = { spent = { n[1], n[2], n[3] } }
        if not totals then
            g.ranks = {}
            for j = 4, #n, 2 do g.ranks[n[j]] = n[j + 1] end
        end
        out[i - 1] = g
    end
    return out
end

-- The equipment rows, in SLOTS' order: { slot, invSlot, section, item,
-- enchant, bonus, link } (item nil when the slot is empty). nil without a
-- snapshot.
function Sheet.Gear(g)
    local slots = Sheet.DecodeGear(g)
    if not slots then return nil end
    local rows = {}
    for i, def in ipairs(Sheet.SLOTS) do
        local s = slots[i]
        rows[i] = { slot = def[1], invSlot = def[2], section = def[3],
                    item = s and s.item or nil, enchant = s and s.enchant or nil,
                    bonus = s and s.bonus or nil, link = s and Sheet.ItemString(s) or nil }
    end
    return rows
end

local function state(rank, max)
    if rank <= 0 then return "none" end
    return rank >= max and "full" or "partial"
end

-- One group's three trees: { name, icon, bg, skill, spent, nodes, edges }.
-- nodes in tier then column order: { id, tier, col, max, rank, entry, spell,
-- state }; edges: { from, to, type, met } (met: the source fully learned; a
-- drawn-only edge is always met). A totals-only group's trees have no rank
-- (ranks = false on the group). A node the class's trees lack makes the group
-- totals only too: never a partial build.
local function trees(classDef, group, fr)
    local placed = group.ranks ~= nil
    if placed then
        local known = {}
        for _, tree in ipairs(classDef) do
            for id in pairs(tree.nodes) do known[id] = true end
        end
        for id in pairs(group.ranks) do
            if not known[id] then placed = false end
        end
    end
    local out = {}
    for i, tree in ipairs(classDef) do
        local nodes, rankOf = {}, {}
        for id, n in pairs(tree.nodes) do
            local rank = placed and math.min(group.ranks[id] or 0, n[3]) or 0
            rankOf[id] = rank
            nodes[#nodes + 1] = { id = id, tier = n[1], col = n[2], max = n[3], rank = rank,
                                  entry = n[4], spell = n[5], state = state(rank, n[3]) }
        end
        table.sort(nodes, function(a, b)
            if a.tier ~= b.tier then return a.tier < b.tier end
            if a.col ~= b.col then return a.col < b.col end
            return a.id < b.id
        end)
        local maxOf = {}
        for _, n in ipairs(nodes) do maxOf[n.id] = n.max end
        local edges = {}
        for _, e in ipairs(tree.edges or {}) do
            local met = e[3] == Sheet.EDGE_DRAWN or (rankOf[e[1]] or 0) >= (maxOf[e[1]] or 1)
            edges[#edges + 1] = { from = e[1], to = e[2], type = e[3], met = placed and met or false }
        end
        out[i] = { name = fr and tree.nameFr or tree.name, icon = tree.icon, bg = tree.bg,
                   skill = tree.skill, spent = group.spent[i] or 0, nodes = nodes, edges = edges }
    end
    return out, placed
end

-- The tree a group mostly uses: its largest spent, nil on a tie or 0.
function Sheet.Primary(group)
    local best, bestN, tie = nil, 0, false
    for i, n in ipairs(group.spent) do
        if n > bestN then best, bestN, tie = i, n, false
        elseif n == bestN and n > 0 then tie = true end
    end
    return (not tie) and best or nil
end

-- The talents: { active, groups = { [i] = { spent, primary, placed, trees } } },
-- or nil and why: "none" (no talent data for the character), "rev" (trees of
-- another revision), "class" (no trees for its class).
function Sheet.Talents(t, defs, classToken, fr)
    local decoded = Sheet.DecodeTalents(t)
    if not decoded then return nil, "none" end
    if type(defs) ~= "table" or defs.rev ~= Sheet.REV or type(defs.classes) ~= "table" then
        return nil, "rev"
    end
    local classDef = defs.classes[Sheet.CLASS_IDS[classToken or ""] or -1]
    if type(classDef) ~= "table" or #classDef ~= 3 then return nil, "class" end
    local out = { active = decoded.active, groups = {} }
    for i = 1, 2 do
        local g = decoded[i]
        if g then
            local tr, placed = trees(classDef, g, fr)
            out.groups[i] = { spent = g.spent, primary = Sheet.Primary(g), placed = placed, trees = tr }
        end
    end
    return out
end

-- A character's sheet from its pack entry: { gear, gearDate, talents,
-- talentDate, why }. gear nil: no equipment snapshot; talents nil: see why.
function Sheet.Model(entry, defs, classToken, fr)
    if type(entry) ~= "table" then return nil end
    local talents, why = Sheet.Talents(entry.t, defs, classToken, fr)
    return { gear = Sheet.Gear(entry.g), gearDate = tonumber(entry.ug),
             talents = talents, talentDate = tonumber(entry.ut), why = why }
end

-- The learned talents of a tree, in tier then column order (the tree button's
-- summary tooltip).
function Sheet.Learned(tree)
    local out = {}
    for _, n in ipairs(tree.nodes) do
        if n.rank > 0 then out[#out + 1] = n end
    end
    return out
end
