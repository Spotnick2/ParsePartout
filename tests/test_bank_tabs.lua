-- test_bank_tabs.lua: the bank window's model (#189, docs/CORE-BANK.md 7.1),
-- pure: categories, the distribution, pages, the selection, Combined's window,
-- the item strings (V1), the entries' sort, the search (V11), the counts.

dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PP = loadPure("Directory.lua", "BankTabs.lua")
local Tabs = PP.BankTabs

-- Categories.
eq(Tabs.CategoryOf(2), "equipment", "a weapon: equipment")
eq(Tabs.CategoryOf(4), "equipment", "armor: equipment")
eq(Tabs.CategoryOf(0), "consumables", "a consumable")
eq(Tabs.CategoryOf(7), "tradegoods", "trade goods")
eq(Tabs.CategoryOf(3), "tradegoods", "a gem: with trade goods")
eq(Tabs.CategoryOf(5), "reagents", "a reagent")
eq(Tabs.CategoryOf(9), "recipes", "a recipe")
eq(Tabs.CategoryOf(15), "misc", "miscellaneous: misc")
eq(Tabs.CategoryOf(nil), "misc", "not loaded yet: misc")

-- Distribution: four fixed tabs, "Autre" for the rest.
eq(#Tabs.TABS, 4, "four fixed tabs")
local entries = {
    { key = "a", cat = "tradegoods" }, { key = "b", cat = "reagents" }, { key = "c", cat = "consumables" },
    { key = "d", cat = "equipment" }, { key = "e", cat = "recipes" }, { key = "f", cat = "misc" },
}
local perTab, other = Tabs.Distribute(entries)
eq(#perTab[1], 2, "Matériaux: trade goods and reagents")
eq(#perTab[2], 1, "Consommables")
eq(#perTab[3], 1, "Équipement")
eq(#perTab[4], 1, "Recettes")
eq(#other, 1, "Autre: what no tab claims")
local _, none = Tabs.Distribute({ entries[1] })
eq(#none, 0, "  and nothing when every item is claimed")

-- Pages.
local pages = Tabs.Pages(4, false)
eq(table.concat(pages, ","), "1,2,3,4", "the pages: the four tabs")
local withOther = Tabs.Pages(4, true)
eq(withOther[5], "other", "  then Autre while it has items")
eq(Tabs.Meta("other").label, "BANK_TAB_OTHER", "Autre's label")
eq(Tabs.Meta(2).label, "BANK_TAB_CONSUMABLES", "a tab's label")

-- Selection.
eq(Tabs.RepairSelection(2, pages), 2, "a selection that exists is kept")
eq(Tabs.RepairSelection("other", pages), 4, "Autre gone: the last tab")
eq(Tabs.RepairSelection(9, pages), 4, "past the end: the last tab")
eq(Tabs.RepairSelection(nil, pages), 4, "nothing saved: the last tab")
eq(Tabs.RepairSelection("other", withOther), "other", "Autre while it exists")
eq(Tabs.RepairSelection(1, {}), nil, "no pages: nothing")

-- Combined's window: sticky, clamped backward.
local first, width = Tabs.CombinedWindow(withOther, 1, nil)
eq(first .. "/" .. width, "1/3", "Combined: three on screen from the first")
first = Tabs.CombinedWindow(withOther, 2, 1)
eq(first, 1, "  a tab on screen: it stays")
first = Tabs.CombinedWindow(withOther, 4, 1)
eq(first, 2, "  one past the window: it moves by one")
first = Tabs.CombinedWindow(withOther, "other", 2)
eq(first, 3, "  the last page: clamped so no blank")
first = Tabs.CombinedWindow(withOther, 1, 3)
eq(first, 1, "  back to the first")
first, width = Tabs.CombinedWindow({ 1, 2 }, 2, nil)
eq(first .. "/" .. width, "1/2", "  two pages: both")
first, width = Tabs.CombinedWindow({}, nil, nil)
eq(width, 0, "  none: nothing")

-- Item strings (V1): the measured layout.
eq(Tabs.ItemString("2589"), "item:2589", "a plain key: item:<id>")
eq(Tabs.ItemString("14094:12745"), "item:14094::::::::::::1:12745", "a suffix: eleven empty fields, then 1:<bonus>")
eq(Tabs.ItemString("x"), nil, "  not a key: nil")
local id, bonus = Tabs.KeyParts("14094:12745")
eq(id .. "/" .. bonus, "14094/12745", "KeyParts: the id and the bonus")
eq(select(2, Tabs.KeyParts("2589")), nil, "  a plain key: no bonus")

-- Entries: counts, the injected info, the sort.
local snap = { items = {
    ["2589"] = 20, ["14094:12745"] = 1, ["14094:12746"] = 2, ["4306"] = 5, ["929"] = 3, ["bad"] = 1, ["7"] = 0,
} }
local INFO = {
    ["2589"] = { "icon-linen", 7, "Étoffe de lin", 1 },
    ["14094:12745"] = { "icon-cloak", 4, "Cape de l'aigle", 2 },
    ["14094:12746"] = { "icon-cloak", 4, "Cape de l'ours", 2 },
    ["4306"] = { "icon-silk", 7, "Étoffe de soie", 1 },
    ["929"] = { "icon-potion", 0, nil, nil },          -- not loaded yet
}
local asked = {}
local list = Tabs.Entries(snap, function(key, itemId)
    asked[#asked + 1] = key .. "=" .. itemId
    local i = INFO[key]
    if i then return i[1], i[2], i[3], i[4] end
end)
eq(#list, 5, "one entry per item key, a bad key and a zero count left out")
eq(#asked, 5, "  the info asked once per entry, with its id")
eq(list[1].key, "929", "sorted by class first: the consumable (class 0)")
eq(list[2].name, "Cape de l'aigle", "  then armor (4), by name")
eq(list[3].name, "Cape de l'ours", "  the other suffix apart")
eq(list[4].name, "Étoffe de lin", "  then trade goods (7) by name")
eq(list[2].itemString, "item:14094::::::::::::1:12745", "  each with its item string")
eq(list[3].count, 2, "  its count")
eq(list[1].cat, "consumables", "  its category")
eq(#Tabs.Entries(nil), 0, "no snapshot: no entry")
local q = Tabs.Entries({ items = { ["10"] = 1, ["11"] = 1 } }, function(key)
    if key == "10" then return nil, 7, "B", 2 end
    return nil, 7, "B", 4
end)
eq(q[1].key, "11", "same class and name: the better quality first")

-- Search (V11): accents, case, a name not loaded yet.
check(Tabs.Match(list[4], ""), "an empty query matches everything")
check(Tabs.Match(list[4], "ÉTOFFE"), "a capital É finds é")
check(Tabs.Match(list[4], "lin"), "a part of the name")
check(not Tabs.Match(list[4], "soie"), "  another name: no")
check(not Tabs.Match(list[1], "a"), "a name not loaded yet: no match")
check(Tabs.Match({ name = "Élixir de défense" }, "DÉFENSE"), "a capital É finds a lower-case é inside a name")

-- Counts.
eq(Tabs.CountText(1), "", "a count of 1: nothing shown")
eq(Tabs.CountText(37), "37", "a count")
eq(Tabs.CountText(1234), "1.2k", "past 999: 1.2k")

done("test_bank_tabs")
