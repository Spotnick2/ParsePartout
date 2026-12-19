-- BankTabs.lua: the bank window's model (#189, docs/CORE-BANK.md 7.1). Pure:
-- no frames, no client call, so every rule the window depends on is a plain
-- function a test can call.
--
-- Its tab rules come from AltStable's Plugins/Warband/WarbandTabs.lua (MIT,
-- the same author): the categories by classID, the default tabs, Distribute,
-- Pages, RepairSelection and CombinedWindow. Rulesets, factions and the tab
-- editor are left out, and the tabs are fixed in v1 (section 12). Tabs are
-- display filters: an item no tab claims lands in "Autre", which exists only
-- while it has something.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Tabs = {}
PP.BankTabs = Tabs

-- Item classID -> category. Gems sit with trade goods and ammunition with
-- consumables, as a player sorts them; everything unlisted (containers,
-- quivers, quest items, keys, miscellaneous, an unknown class) is misc.
local CLASS_CATEGORY = {
    [2] = "equipment", [4] = "equipment",
    [0] = "consumables", [6] = "consumables",
    [7] = "tradegoods", [3] = "tradegoods",
    [5] = "reagents",
    [9] = "recipes",
}

function Tabs.CategoryOf(classID)
    return CLASS_CATEGORY[classID] or "misc"
end

Tabs.COMBINED = 3          -- tabs side by side in Combined

-- The fixed tabs, in the rail's order; their names are Locale keys.
Tabs.TABS = {
    { label = "BANK_TAB_MATERIALS", icon = "Interface\\Icons\\INV_Fabric_Linen_01",
      cats = { tradegoods = true, reagents = true } },
    { label = "BANK_TAB_CONSUMABLES", icon = "Interface\\Icons\\INV_Potion_51",
      cats = { consumables = true } },
    { label = "BANK_TAB_EQUIPMENT", icon = "Interface\\Icons\\INV_Chest_Plate06",
      cats = { equipment = true } },
    { label = "BANK_TAB_RECIPES", icon = "Interface\\Icons\\INV_Scroll_03",
      cats = { recipes = true } },
}
Tabs.OTHER = { label = "BANK_TAB_OTHER", icon = "Interface\\Icons\\INV_Misc_QuestionMark" }

-- A page's tab: its index in TABS, or "other".
function Tabs.Meta(key)
    if key == "other" then return Tabs.OTHER end
    return Tabs.TABS[key]
end

-- entries: { { cat = ..., ... }, ... }. Returns one list per tab, in tab order,
-- and the entries no tab claimed.
function Tabs.Distribute(entries, tabs)
    tabs = tabs or Tabs.TABS
    local perTab, other = {}, {}
    for i = 1, #tabs do perTab[i] = {} end
    for _, e in ipairs(entries or {}) do
        local claimed = false
        for i, t in ipairs(tabs) do
            if t.cats and t.cats[e.cat] then
                local list = perTab[i]
                list[#list + 1] = e
                claimed = true
            end
        end
        if not claimed then other[#other + 1] = e end
    end
    return perTab, other
end

-- The pages the rail shows: each tab by index, then "other" while it has
-- anything.
function Tabs.Pages(tabCount, hasOther)
    local pages = {}
    for i = 1, tabCount or 0 do pages[#pages + 1] = i end
    if hasOther then pages[#pages + 1] = "other" end
    return pages
end

local function indexOf(pages, key)
    for i, k in ipairs(pages) do if k == key then return i end end
end

-- A selection that still exists is kept. "Other" vanishing falls back to the
-- last tab; an index past the end to the last tab too.
function Tabs.RepairSelection(sel, pages)
    if #pages == 0 then return nil end
    if indexOf(pages, sel) then return sel end
    local lastTab
    for _, k in ipairs(pages) do if type(k) == "number" then lastTab = k end end
    if type(sel) == "number" and lastTab then return math.min(math.max(1, sel), lastTab) end
    return lastTab or pages[1]
end

-- Combined: which pages are on screen. The window always holds the selected
-- page, and is clamped backward at the end so it never shows blanks. It is
-- sticky: given where it was, it only moves when the selection leaves it, and
-- then by just enough. Returns the first index and the count.
function Tabs.CombinedWindow(pages, sel, prevFirst)
    local n = #pages
    if n == 0 then return 1, 0 end
    local width = math.min(Tabs.COMBINED, n)
    local at = indexOf(pages, sel) or 1
    local first = prevFirst or at
    if at < first then first = at end
    if at > first + width - 1 then first = at - width + 1 end
    first = math.max(1, math.min(first, n - width + 1))
    return first, width
end

--------------------------------------------------------------------------------
-- Entries
--------------------------------------------------------------------------------

-- An item key's id and suffix (Bank.ItemKey: "<id>" or "<id>:<bonus>").
function Tabs.KeyParts(key)
    if type(key) ~= "string" then return nil end
    local id, bonus = key:match("^(%d+):(%d+)$")
    if id then return tonumber(id), tonumber(bonus) end
    id = key:match("^(%d+)$")
    return id and tonumber(id) or nil, nil
end

-- The item string the client links and shows (V1): item:<id>, then for a
-- suffix eleven empty fields (the enchantment's included) and 1:<bonus>,
-- ArmorySheet.ItemString's layout (item:14094::::::::::::1:12745).
function Tabs.ItemString(key)
    local id, bonus = Tabs.KeyParts(key)
    if not id then return nil end
    if not bonus then return "item:" .. id end
    return "item:" .. id .. string.rep(":", 12) .. "1:" .. bonus
end

-- One entry per item key of a snapshot. info(key, id) returns icon, classID,
-- name, quality (any may be nil until the client has the item). Sorted by
-- kind, then best first, then name, then id, then key (AltStable's order):
-- two copies named alike never swap places.
function Tabs.Entries(snap, info)
    local list = {}
    if type(snap) ~= "table" or type(snap.items) ~= "table" then return list end
    for key, count in pairs(snap.items) do
        local id = Tabs.KeyParts(key)
        if id and type(count) == "number" and count > 0 then
            local icon, classID, name, quality
            if info then icon, classID, name, quality = info(key, id) end
            list[#list + 1] = {
                key = key, id = id, count = count, icon = icon, classID = classID,
                name = name, quality = quality, cat = Tabs.CategoryOf(classID),
                itemString = Tabs.ItemString(key),
            }
        end
    end
    table.sort(list, function(x, y)
        local cx, cy = x.classID or 99, y.classID or 99
        if cx ~= cy then return cx < cy end
        local qx, qy = x.quality or -1, y.quality or -1
        if qx ~= qy then return qx > qy end
        local nx, ny = x.name or ("~" .. x.id), y.name or ("~" .. y.id)
        if nx ~= ny then return nx < ny end
        if x.id ~= y.id then return x.id < y.id end
        return x.key < y.key
    end)
    return list
end

-- Whether an entry matches the search: an empty query matches everything;
-- else a plain find on the name, in lower case with French accents
-- (Directory.Lower, V11). An entry whose name isn't loaded yet doesn't match.
function Tabs.Match(entry, query)
    if type(query) ~= "string" or query == "" then return true end
    if type(entry) ~= "table" or type(entry.name) ~= "string" then return false end
    local lower = PP.Directory and PP.Directory.Lower or string.lower
    return lower(entry.name):find(lower(query), 1, true) ~= nil
end

-- A count as the cell shows it: past 999, "1.2k".
function Tabs.CountText(n)
    if type(n) ~= "number" or n <= 1 then return "" end
    if n >= 1000 then return string.format("%.1fk", n / 1000) end
    return tostring(n)
end
