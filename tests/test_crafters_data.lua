-- CraftersData.lua (#8, docs/CRAFTERS.md section 4): the auction house's
-- tree as data. Placement on an enum made from the tree's own names (runs
-- everywhere); then, with the wow-ui-source clone (forever) present, every
-- name against the client's Enum documentation and every filter against
-- Blizzard_AuctionData.lua. CI has no clone: that part says so and skips.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PP = loadPure("CraftersData.lua")
local CD = PP.CraftersData

-- An enum from the tree's names: each name a number of its own.
local function stubEnum()
    local enum, next = { ItemClass = {}, InventoryType = {} }, 1
    local function put(t, name)
        if type(name) == "string" and t[name] == nil then t[name] = next; next = next + 1 end
    end
    local function walk(nodes)
        for _, n in ipairs(nodes) do
            local fl = {}
            for _, f in ipairs(n.filters) do fl[#fl + 1] = f end
            if n.label.class then fl[#fl + 1] = { n.label.class, n.label.s } end
            for _, f in ipairs(fl) do
                put(enum.ItemClass, f[1])
                local en = CD.SUBCLASS_ENUM[f[1]]
                if en then enum[en] = enum[en] or {}; put(enum[en], f[2]) end
                put(enum.InventoryType, f[3])
            end
            walk(n.kids)
        end
    end
    walk(CD.TREE)
    enum.InventoryType.IndexRobeType = enum.InventoryType.IndexRobeType or 999
    return enum
end

local function placement(enum, tree)
    local function place(class, sub, inv)
        local cid = enum.ItemClass[class]
        local en = CD.SUBCLASS_ENUM[class]
        local sid = type(sub) == "number" and sub or (en and enum[en][sub])
        local node, path = CD.Place(tree, cid, sid, inv and enum.InventoryType[inv])
        return node, path
    end
    local node, path = place("Armor", "Cloth", "IndexCloakType")
    eq(node and node.label.global, "AUCTION_SUBCATEGORY_CLOAK", "a cloth cloak goes to Cloak, under Miscellaneous armor")
    eq(path and path[1].label.global, "AUCTION_CATEGORY_ARMOR", "  in Armor")
    node, path = place("Armor", "Cloth", "IndexRobeType")
    eq(node and node.filters[1][3], enum.InventoryType.IndexChestType, "a cloth robe folds into the cloth chest")
    node = place("Armor", "Cloth", "IndexHeadType")
    eq(node and node.filters[1][3], enum.InventoryType.IndexHeadType, "a cloth helm: the cloth head node")
    node, path = place("Armor", "Cloth", "IndexNeckType")
    eq(node and #node.kids, 9, "cloth with a slot the tree hasn't: the Cloth node itself")
    node = place("Armor", "Generic", "IndexFingerType")
    eq(node and node.filters[1][3], enum.InventoryType.IndexFingerType, "a ring: Miscellaneous armor's ring node")
    node, path = place("Weapon", "Dagger")
    eq(path and path[2].label.global, "AUCTION_SUBCATEGORY_ONE_HANDED", "a dagger: one-handed weapons")
    node = place("Consumable", "Itemenhancement")
    check(node ~= nil, "an item enhancement has its node")
    node, path = place("Consumable", "Potion")
    eq(path and path[1].label.global, "AUCTION_CATEGORY_CONSUMABLES", "a potion: Consumables")
    node, path = place("Tradegoods", 5)
    eq(path and path[1].label.global, "AUCTION_CATEGORY_TRADE_GOODS", "cloth: Trade Goods, by its subclass number")
    node = place("Miscellaneous", 99)
    eq(node and node.label.global, "AUCTION_CATEGORY_MISCELLANEOUS", "an unknown miscellaneous subclass: the class node")
    eq(CD.Place(tree, -1, 0, nil), nil, "a class the tree hasn't: nowhere (the UI's Miscellaneous)")
end

-- The path is the node's own ancestors, whatever the walk went through before
-- (a deeper, weaker match) or after it; the first of equal matches wins.
do
    local function node(id, filters, kids) return { id = id, filters = filters or {}, kids = kids or {} } end
    local t = {
        node("a", { { 1 } }, { node("a1", nil, { node("a11", { { 1, 2 } }) }), node("a2") }),
        node("b", nil, { node("b1", { { 1, 2, 3 } }), node("b2", { { 1, 2, 3 } }) }),
        node("c", nil, { node("c1", nil, { node("c11", nil, { node("c111") }) }) }),
    }
    local function at(...)
        local n, path = CD.Place(t, ...)
        local ids = {}
        for i, p in ipairs(path or {}) do ids[i] = p.id end
        return (n and n.id or "-") .. ":" .. table.concat(ids, "/"), path
    end
    local first, kept = at(1, 2, 3)
    eq(first, "b1:b/b1", "a deep weak match, then a shallower better one; the first of two equals")
    eq(at(1, 2, 9), "a11:a/a1/a11", "  the deeper one when it is the best")
    eq(at(1, 9, 9), "a:a", "  the class alone: the top node")
    eq(at(7), "-:", "  none: no path")
    eq(#kept .. kept[1].id .. kept[2].id, "2bb1", "  a path already given never changes")
end

local stub = stubEnum()
local tree = assert(CD.Resolve(stub))
placement(stub, tree)
local broken = stubEnum()
broken.ItemWeaponSubclass.Dagger = nil
local none, missing = CD.Resolve(broken)
check(none == nil and missing == "Weapon.Dagger.nil", "a name the client lacks: nil, and which [" .. tostring(missing) .. "]")
check(CD.TREE[1].filters ~= nil and CD.Resolve(stub) ~= tree, "Resolve returns a fresh copy")

--------------------------------------------------------------------------------
-- Against the client's own files (the wow-ui-source clone, forever)
--------------------------------------------------------------------------------

local SRC = os.getenv("WOWUISOURCE") or "C:/Projects/WoW/wow-ui-source"
local function read(path)
    local f = io.open(SRC .. "/" .. path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end
local docs = read("Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemConstantsDocumentation.lua")
local ah = read("Interface/AddOns/Blizzard_AuctionHouseUI/Camelot/Blizzard_AuctionData.lua")
if not (docs and ah) then
    io.write("test_crafters_data: no wow-ui-source clone at " .. SRC .. ": the comparison with Blizzard's files is skipped\n")
    done("test_crafters_data")
    return
end

-- The client's enums, from its documentation: { [enum] = { [name] = value } }.
local enum = {}
for _, text in ipairs({ docs }) do
    for name, body in text:gmatch('Name = "([%w_]+)",%s*Type = "Enumeration",.-Fields =%s*(%b{})') do
        local t = {}
        for field, value in body:gmatch('Name = "([%w_]+)",%s*Type = "[%w_]+",%s*EnumValue = (%-?%d+)') do
            t[field] = tonumber(value)
        end
        enum[name] = t
    end
end
check(enum.ItemClass and enum.ItemClass.Weapon == 2, "the documentation's ItemClass read (Weapon = 2)")
check(enum.InventoryType and enum.InventoryType.IndexCloakType ~= nil, "  and InventoryType")
local real, lacking = CD.Resolve(enum)
check(real ~= nil, "every name in the tree is the client's [" .. tostring(lacking) .. "]")
if real then placement(enum, real) end

-- The equip locations GetItemInfoInstant gives, each to a documented slot,
-- and every slot the tree names reachable from one (#8: placing an item).
for equip, member in pairs(CD.EQUIP) do
    check(enum.InventoryType[member] ~= nil, equip .. " maps to a documented slot (" .. member .. ")")
end
local function slots(nodes)
    for _, n in ipairs(nodes) do
        for _, f in ipairs(n.filters) do
            if f[3] then check(CD.SLOT_GLOBAL[f[3]] ~= nil, "  the tree's slot " .. f[3] .. " has an equip location") end
        end
        slots(n.kids)
    end
end
slots(CD.TREE)
-- The stub client's item enums (wow_stubs.lua) are the documentation's.
for _, name in ipairs({ "ItemClass", "ItemWeaponSubclass", "ItemArmorSubclass", "ItemContainerSubclass",
                        "ItemQuiverSubclass", "ItemConsumableSubclass", "InventoryType" }) do
    local same = true
    for k, v in pairs(enum[name]) do if Enum[name][k] ~= v then same = false end end
    for k, v in pairs(Enum[name]) do if enum[name][k] ~= v then same = false end end
    check(same, "the stub's Enum." .. name .. " is the documentation's")
end

-- Every filter in Blizzard's Weapons, Armor and Containers branches is ours
-- and the other way round, by name (the Consumables and generated branches
-- come from an auction API at run time: section 4).
local function key(c, s, i) return table.concat({ c or "", s or "", i or "" }, "/") end
local theirs = {}
local slots = {}
for t in (ah:match("local ArmorInventoryTypes = (%b{})") or ""):gmatch("Enum%.InventoryType%.([%w_]+)") do slots[#slots + 1] = t end
eq(#slots, 9, "Blizzard's armor slots read")
for line in ah:gmatch("[^\n]+") do
    if line:find("SubCategoryAndFilter%(") or line:find(":AddFilter%(") then
        local c, s, i = line:match("Enum%.ItemClass%.([%w_]+),%s*Enum%.Item%w+Subclass%.([%w_]+),%s*Enum%.InventoryType%.([%w_]+)")
        if not c then c, s = line:match("Enum%.ItemClass%.([%w_]+),%s*Enum%.Item%w+Subclass%.([%w_]+)") end
        if c then theirs[key(c, s, i)] = true end
        local pc, ps = line:match("CreatePair%(Enum%.ItemClass%.([%w_]+),%s*Enum%.Item%w+Subclass%.([%w_]+)")
        if pc then theirs[key(pc, ps)] = true end
    elseif line:find("CreatePair%(Enum") then
        local pc, ps = line:match("CreatePair%(Enum%.ItemClass%.([%w_]+),%s*Enum%.Item%w+Subclass%.([%w_]+)")
        if pc then theirs[key(pc, ps)] = true end
    end
    local bc, bs = line:match("AddBulkInventoryTypeCategories%(Enum%.ItemClass%.([%w_]+),%s*Enum%.ItemArmorSubclass%.([%w_]+)")
    if bc then for _, t in ipairs(slots) do theirs[key(bc, bs, t)] = true end end
end
-- Consumables are built from the auction API there: theirs names only the
-- two enhancement subclasses, ours lists the rest as data.
local ours = {}
local function collect(nodes)
    for _, n in ipairs(nodes) do
        for _, f in ipairs(n.filters) do
            if type(f[2]) ~= "number" and f[1] ~= "Questitem" and f[1] ~= "Miscellaneous" and f[1] ~= "Consumable" then
                ours[key(f[1], f[2], f[3])] = true
            end
        end
        collect(n.kids)
    end
end
collect(CD.TREE)
for k in pairs(theirs) do
    if not k:find("^Consumable/") then check(ours[k], "Blizzard's filter " .. k .. " is ours") end
end
for k in pairs(ours) do check(theirs[k], "our filter " .. k .. " is Blizzard's") end
for g in ah:gmatch("(AUCTION_[%u_]+)") do
    if g:find("^AUCTION_CATEGORY_") or g:find("^AUCTION_SUBCATEGORY_") then
        local found = false
        local function find(nodes) for _, n in ipairs(nodes) do if n.label.global == g then found = true end find(n.kids) end end
        find(CD.TREE)
        check(found, "Blizzard's " .. g .. " is one of our labels")
    end
end

done("test_crafters_data")
