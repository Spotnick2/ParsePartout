-- CraftersData.lua: the guild crafters' categories (#8, docs/CRAFTERS.md
-- section 4): the auction house's tree, copied as data from wow-ui-source
-- (forever) Blizzard_AuctionHouseUI/Camelot/Blizzard_AuctionData.lua. That
-- addon is load-on-demand and never loaded by us; tests/test_crafters_data.lua
-- compares this file with it when the clone is present.
--
-- Written in the source's own Enum member names ("Weapon", "Axe1H",
-- "IndexChestType"), so the comparison is name for name; Resolve turns them
-- into numbers through the client's Enum. Where Blizzard builds a branch from
-- the auction house's subclass list (C_AuctionHouse.GetAuctionItemSubClasses,
-- an auction API we don't call), the subclasses are listed here as numbers:
-- the ones the client names (probe run #645), the OBSOLETE ones left out.
--
-- A node: label, its filters, its children.
--   label: { global = "AUCTION_CATEGORY_WEAPONS" } (a client string), or
--          { sub = true } (its first filter's subclass name), or
--          { slot = true } (its first filter's slot name)
--   filters: { class, sub, slot }; sub and slot may be nil
-- An item goes to the node whose filter matches it most specifically: class,
-- subclass and slot beat class and subclass, which beat class alone (the
-- Cloak node, under Miscellaneous armor, matches cloth cloaks: section 4).
-- Pure: loaded with every global forbidden in its tests.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local CraftersData = {}
PP.CraftersData = CraftersData

-- C_Item.GetItemInfoInstant gives an item's slot as an equip-location string
-- (INVTYPE_CHEST), the tree's filters use Enum.InventoryType (Codex F4): the
-- slots the tree names, string to enum member. A slot's label is the client's
-- global of the same string (INVTYPE_CHEST = "Torse").
CraftersData.EQUIP = {
    INVTYPE_HEAD = "IndexHeadType", INVTYPE_NECK = "IndexNeckType", INVTYPE_SHOULDER = "IndexShoulderType",
    INVTYPE_BODY = "IndexBodyType", INVTYPE_CHEST = "IndexChestType", INVTYPE_ROBE = "IndexRobeType",
    INVTYPE_WAIST = "IndexWaistType", INVTYPE_LEGS = "IndexLegsType", INVTYPE_FEET = "IndexFeetType",
    INVTYPE_WRIST = "IndexWristType", INVTYPE_HAND = "IndexHandType", INVTYPE_FINGER = "IndexFingerType",
    INVTYPE_TRINKET = "IndexTrinketType", INVTYPE_CLOAK = "IndexCloakType", INVTYPE_HOLDABLE = "IndexHoldableType",
    INVTYPE_RELIC = "IndexRelicType",
}
CraftersData.SLOT_GLOBAL = {}
for equip, member in pairs(CraftersData.EQUIP) do CraftersData.SLOT_GLOBAL[member] = equip end

-- Each item class's subclass enum (Enum.<name>).
CraftersData.SUBCLASS_ENUM = {
    Weapon = "ItemWeaponSubclass", Armor = "ItemArmorSubclass", Container = "ItemContainerSubclass",
    Quiver = "ItemQuiverSubclass", Consumable = "ItemConsumableSubclass",
}

local function named(global, kids, filters)
    return { label = { global = global }, filters = filters or {}, kids = kids or {} }
end
local function sub(class, s, kids)
    return { label = { sub = true }, filters = { { class, s } }, kids = kids or {} }
end
local function slot(class, s, inv, more)
    local filters = { { class, s, inv } }
    for _, f in ipairs(more or {}) do filters[#filters + 1] = f end
    return { label = { slot = true }, filters = filters, kids = {} }
end
-- A branch Blizzard generates from a subclass list: one node per subclass.
local function subs(class, list)
    local kids = {}
    for i, s in ipairs(list) do kids[i] = sub(class, s) end
    return kids
end

local ARMOR_SLOTS = { "IndexHeadType", "IndexShoulderType", "IndexChestType", "IndexWaistType", "IndexLegsType",
                      "IndexFeetType", "IndexWristType", "IndexHandType", "IndexRelicType" }
local function material(s)
    local node = sub("Armor", s)
    for _, inv in ipairs(ARMOR_SLOTS) do
        -- Robes fold into chest.
        local more = inv == "IndexChestType" and { { "Armor", s, "IndexRobeType" } } or nil
        node.kids[#node.kids + 1] = slot("Armor", s, inv, more)
    end
    return node
end

CraftersData.TREE = {
    named("AUCTION_CATEGORY_WEAPONS", {
        named("AUCTION_SUBCATEGORY_ONE_HANDED", subs("Weapon", { "Axe1H", "Mace1H", "Sword1H", "Dagger", "Unarmed", "Wand" })),
        named("AUCTION_SUBCATEGORY_TWO_HANDED", subs("Weapon", { "Axe2H", "Mace2H", "Sword2H", "Polearm", "Staff" })),
        named("AUCTION_SUBCATEGORY_RANGED", subs("Weapon", { "Bows", "Crossbow", "Guns", "Thrown" })),
        named("AUCTION_SUBCATEGORY_MISCELLANEOUS", {
            sub("Weapon", "Fishingpole"),
            named("AUCTION_SUBCATEGORY_OTHER", nil, { { "Weapon", "Generic" } }),
        }),
    }),
    named("AUCTION_CATEGORY_ARMOR", {
        material("Plate"), material("Mail"), material("Leather"), material("Cloth"),
        named("AUCTION_SUBCATEGORY_RELIC", subs("Armor", { "Idol", "Libram", "Totem" })),
        { label = { sub = true, class = "Armor", s = "Generic" }, filters = {}, kids = {
            slot("Armor", "Generic", "IndexNeckType"),
            { label = { global = "AUCTION_SUBCATEGORY_CLOAK" }, filters = { { "Armor", "Cloth", "IndexCloakType" } }, kids = {} },
            slot("Armor", "Generic", "IndexFingerType"),
            slot("Armor", "Generic", "IndexTrinketType"),
            slot("Armor", "Generic", "IndexHoldableType"),
            sub("Armor", "Shield"),
            slot("Armor", "Generic", "IndexBodyType"),
        } },
    }),
    named("AUCTION_CATEGORY_CONTAINERS", {
        named("AUCTION_SUBCATEGORY_STANDARD_CONTAINER", subs("Container", { "Bag", "Soul" })),
        named("AUCTION_SUBCATEGORY_AMMO_CONTAINER", subs("Quiver", { "Quiver", "Ammopouch" })),
        named("AUCTION_SUBCATEGORY_REAGENT_CONTAINER", subs("Container", { "Herb", "Enchanting", "Engineering",
            "Mining", "Leatherworking", "Tacklebox", "Cooking", "Reagent" })),
    }),
    -- The auction house's consumable list, in the enum's order, item
    -- enhancements in their own branch after the bandages.
    named("AUCTION_CATEGORY_CONSUMABLES", {
        sub("Consumable", "Generic"), sub("Consumable", "Potion"), sub("Consumable", "Elixir"),
        sub("Consumable", "Flasksphials"), sub("Consumable", "Scroll"), sub("Consumable", "Fooddrink"),
        sub("Consumable", "Bandage"),
        named("AUCTION_SUBCATEGORY_ITEM_ENHANCEMENT", {
            sub("Consumable", "Itemenhancement"), sub("Consumable", "ItemenhancementTemporary"),
        }),
        sub("Consumable", "Other"), sub("Consumable", "Draught"), sub("Consumable", "Device"),
    }),
    named("AUCTION_CATEGORY_TRADE_GOODS", subs("Tradegoods", { 1, 5, 6, 7, 8, 9, 10, 11, 12 })),
    named("AUCTION_CATEGORY_PROJECTILE", subs("Projectile", { 2, 3 })),
    -- Book last (Blizzard's sort index 100); the rest in the enum's order.
    named("AUCTION_CATEGORY_RECIPES", subs("Recipe", { 1, 2, 3, 4, 5, 6, 7, 8, 9, 0 })),
    named("AUCTION_CATEGORY_QUEST_ITEMS", nil, { { "Questitem" } }),
    named("AUCTION_CATEGORY_MISCELLANEOUS", subs("Miscellaneous", { 0, 1, 2, 3, 4, 5 }), { { "Miscellaneous" } }),
}

-- The tree with numbers, through the client's Enum (injected), or nil and
-- the first name it lacks. A fresh copy: the data above is never changed.
function CraftersData.Resolve(enum)
    local function class(name)
        return type(name) == "number" and name or (enum.ItemClass and enum.ItemClass[name])
    end
    local function subclass(cname, s)
        if s == nil or type(s) == "number" then return s end
        local list = enum[CraftersData.SUBCLASS_ENUM[cname] or ""]
        return list and list[s]
    end
    local missing
    local function walk(node)
        local out = { label = {}, filters = {}, kids = {} }
        for k, v in pairs(node.label) do out.label[k] = v end
        -- The first filter's names: a slot node's label is its slot's global.
        local f1 = node.filters[1]
        if f1 then out.label.names = { f1[1], f1[2], f1[3] } end
        if node.label.class then
            out.label.class, out.label.s = class(node.label.class), subclass(node.label.class, node.label.s)
            if out.label.class == nil or out.label.s == nil then missing = missing or (node.label.class .. "." .. node.label.s) end
        end
        for i, f in ipairs(node.filters) do
            local c, s = class(f[1]), subclass(f[1], f[2])
            local inv = f[3] and enum.InventoryType and enum.InventoryType[f[3]]
            if c == nil or (f[2] ~= nil and s == nil) or (f[3] ~= nil and inv == nil) then
                missing = missing or table.concat({ tostring(f[1]), tostring(f[2]), tostring(f[3]) }, ".")
            end
            out.filters[i] = { c, s, inv }
        end
        for i, k in ipairs(node.kids) do out.kids[i] = walk(k) end
        return out
    end
    local tree = {}
    for i, n in ipairs(CraftersData.TREE) do tree[i] = walk(n) end
    if missing then return nil, missing end
    return tree
end

-- The node an item goes to in a resolved tree, and its path (the nodes from
-- the top), or nil: the most specific filter wins; the first of equals.
-- One path for the whole walk, copied only for a better match: one per node
-- was 274,000 tables for the catalogue (docs/MEMORY-AUDIT.md).
function CraftersData.Place(tree, class, s, inv)
    local best, bestScore, bestPath
    local path = {}
    local function walk(nodes, depth)
        for _, node in ipairs(nodes) do
            path[depth] = node
            for _, f in ipairs(node.filters) do
                local score
                if f[1] == class then
                    if f[2] == nil then score = 1
                    elseif f[2] == s then score = f[3] == nil and 2 or (f[3] == inv and 3 or nil) end
                end
                if score and (bestScore == nil or score > bestScore) then
                    best, bestScore, bestPath = node, score, {}
                    for i = 1, depth do bestPath[i] = path[i] end
                end
            end
            walk(node.kids, depth + 1)
        end
    end
    walk(tree, 1)
    return best, bestPath
end
