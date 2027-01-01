-- The guild crafters' tab, page and drawer (#8, docs/CRAFTERS.md sections
-- 4-7): the tab in the profession window under the lowest native tab; the
-- page over Blizzard's, under the portrait, the rank bars covered; a native
-- selection closing it; the drawer docked with the anchor rule (Codex F3);
-- the categories, the search, the profession and the filters, the counts and
-- "—" without the pack; the item names asked for in bounded batches; the
-- drawer's materials and people, Chuchoter, Masquer hors ligne; the
-- favourites; the 30-day limit; the kill switch, inert. Every name and id is
-- invented, the recipe library's included.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43, colorStr = "ffc69b6d" },
                      MAGE = { r = 0.25, g = 0.78, b = 0.92, colorStr = "ff3fc7eb" } }
-- Alchemy's icon, as the client gives a profession's; none for the others.
C_TradeSkillUI.GetTradeSkillTexture = function(line) return line == 171 and 136240 or nil end
local ALCHEMY = "|T136240:16:16:0:0|t Alchimie"

local function guidOf(id) return string.format("Player-4395-%08X", id) end
local function member(name, id, extra)
    local m = { name = name, rank = 4, level = 60, class = "MAGE", className = "Mage", zone = "Orgrimmar",
                note = "", online = false, guid = guidOf(id) }
    for k, v in pairs(extra or {}) do m[k] = v end
    return m
end
WoW.guild = {
    name = "Parse Partout", myRank = 5,
    ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member", "Initiate" },
    members = {
        member("Élodie Marchand", 910001, { online = true }),
        member("Fabien Roux", 910002, { class = "WARRIOR" }),
        member("Gaspard Roux", 910003, { online = true, note = "Main: Fabien Roux", zone = "Cœur du Magma" }),
        member("Hélène Brun", 910004),
        member("Ivo Sarrazin", 910005),
    },
}

-- The recipe library, as LibForeverRecipes-1.0 answers (r1's record): 5001
-- and 5002 both make the potion (an item made two ways, Codex F5).
local RECIPES = {
    [5001] = { spell = 5001, line = 171, makes = 7001, level = 20, reagents = { 7101, 2, 7102, 1 } },
    [5002] = { spell = 5002, line = 171, makes = 7001, level = 20, reagents = { 7103, 1 }, learn = 125, src = "v" },
    [5003] = { spell = 5003, line = 333, enchant = true, reagents = { 7104, 3 } },
    [5004] = { spell = 5004, line = 164, makes = 7002, level = 45, reagents = { 7105, 12 }, learn = 210, src = "td" },
    [5005] = { spell = 5005, line = 171, makes = 7003, reagents = {} },
    [5006] = { spell = 5006, line = 171, makes = 7004, level = 30, reagents = { 7101, 1 } },
}
-- What the client holds: 7003 it doesn't know, 7004's name comes later.
WoW.items = {
    [7001] = { name = "Potion de vigueur", class = 0, sub = 1, quality = 1 },
    [7002] = { name = "Cuirasse d'ardoise", class = 4, sub = 4, equip = "INVTYPE_CHEST", quality = 2 },
    [7004] = { name = "Élixir tardif", class = 0, sub = 2, quality = 1, cold = true },
    [7101] = { name = "Racine pâle", class = 7, sub = 9 }, [7102] = { name = "Fiole vide", class = 7, sub = 11 },
    [7103] = { name = "Pétale noir", class = 7, sub = 9 }, [7104] = { name = "Poussière d'étoile", class = 7, sub = 12 },
    [7105] = { name = "Barre d'ardoise", class = 7, sub = 7 },
}
WoW.spells = { [5001] = { name = "Potion de vigueur" }, [5002] = { name = "Potion de vigueur (variante)" },
               [5003] = { name = "Enchantement de bracelets : rêve" } }
WoW.subclasses = { ["0.1"] = "Potion", ["0.2"] = "Élixir", ["4.4"] = "Plaques" }
WoW.bags = { [7101] = 2, [7102] = 1 }
-- The auction house's atlases, which Forever's client has (Blizzard_AuctionHouseUI).
for _, name in ipairs({ "auctionhouse-nav-button", "auctionhouse-nav-button-select", "auctionhouse-nav-button-highlight",
                        "auctionhouse-nav-button-secondary", "auctionhouse-nav-button-secondary-select",
                        "auctionhouse-nav-button-secondary-highlight", "auctionhouse-nav-button-tertiary-filterline",
                        "auctionhouse-ui-row-select", "auctionhouse-ui-row-highlight", "auctionhouse-rowstripe-1",
                        "auctionhouse-rowstripe-2", "auctionhouse-ui-sortarrow", "auctionhouse-icon-favorite" }) do
    WoW.atlases[name] = { file = 1000100, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1 }
end

local DAY = 86400
local BUILT = WoW.epoch - 3 * DAY
local function pack(over)
    local p = { format = 1, built = BUILT, guild = 212003, chars = {
        [910001] = { p = { { 171, 300, 300, { 5001 } } } },
        [910002] = { p = { { 171, 250, 300, { 5001, 5002 } } } },
        [910004] = { p = { { 333, 290, 300, { 5003 } } } },
        [910005] = { p = { { 164, 270, 300, { 5004 } } } },
        [910900] = { p = { { 171, 300, 300, { 5001 } } } },      -- not in the roster
    } }
    for k, v in pairs(over or {}) do p[k] = v end
    return p
end
WoW.pack = pack()

local PP = loadAddon()
-- LibStub is LibGlass's, there once the addon has loaded.
local lib = LibStub:NewLibrary("LibForeverRecipes-Test", 1)
lib.rev = 1
function lib:Revision() return self.rev end
function lib:Recipe(spell)
    local r = RECIPES[spell]
    if not r then return nil end
    local copy = {}
    for k, v in pairs(r) do copy[k] = v end
    return copy
end
function lib:Recipes()
    local k
    return function()
        local r
        k, r = next(RECIPES, k)
        return k, r
    end
end

local Live, Tab, Panel = PP.CraftersLive, PP.CraftersTab, PP.CraftersPanel
Live.LIB = "LibForeverRecipes-Test"
local T = Tab._test

-- Nothing before the window: Blizzard_Professions is load on demand.
eq(T.tab(), nil, "no tab before the profession window loads")

-- AltStable's drawers, as the owner's AltStable has them (Drawers.lua): its
-- Open docks its sheet on the window, Place lays the side tabs out on it.
local asDocked, asPlaced = false, 0
local asOpen = function() asDocked = true end
local asPlace = function() asPlaced = asPlaced + 1 end
rawset(_G, "AltStable", { Drawers = {
    -- Through locals: our hook wraps Open once, as on the client.
    Open = function(...) return asOpen(...) end,
    Docked = function() return asDocked and {} or nil end,
    Place = function(...) return asPlace(...) end,
} })

local prof, fx = newProfessionsFrame()
WoW.fire("ADDON_LOADED", "Blizzard_Professions")
local tab, page, drawer = T.tab(), T.page(), T.drawer()
check(tab ~= nil and page ~= nil and drawer ~= nil, "the tab, the page and the drawer are built when it loads")
eq(tab._template, "LargeSideTabButtonTemplate", "  our own side tab, the game's template")
eq(tab:GetParent(), prof, "  a child of the window")
check(not page:IsShown(), "  the page hidden")

-- The tab: under the lowest native tab, a frame after the window shows.
fx.open(171)
WoW.advance(0)
check(tab:IsShown(), "the tab shows with the window")
check(not tab.SelectedTexture:IsShown(), "  not selected before its first click")
local p, rel, rp, x, y = tab:GetPoint(1)
check(p == "TOPLEFT" and rel == fx.tabs[4] and rp == "BOTTOMLEFT" and x == 0 and y == -2,
    "  2 px under the lowest profession tab")
check(not page:IsShown(), "  the page waits for a click")

-- Showing the page.
WoW.tabUp(tab, "LeftButton", true)
check(page:IsShown(), "a click on the tab shows the page")
check(fx.crafting:IsShown(), "  Blizzard's page stays (covered, never hidden)")
eq(page:GetFrameLevel(), 609, "  one level above the highest frame under Blizzard's pages")
eq(page:GetFrameStrata(), "MEDIUM", "  in the window's strata")
check(tab.SelectedTexture:IsShown(), "  our tab checked")
for i, t in ipairs(fx.tabs) do check(not t.SelectedTexture:IsShown(), "  native tab " .. i .. " unchecked") end
local covers = T.covers()
eq(#covers, 6, "a cover over each rank bar")
for i, c in ipairs(covers) do
    check(c.frame:GetFrameStrata() == "HIGH" and c.frame:GetFrameLevel() == c.bar:GetFrameLevel() + 10,
        "  cover " .. i .. ": HIGH, the bar's level + 10")
end
local content = page.content
eq(content:GetFrameStrata(), "HIGH", "the page's content in HIGH too (the covers painted over it in game)")
for i, c in ipairs(covers) do
    check(content:GetFrameLevel() > c.frame:GetFrameLevel(), "  above cover " .. i)
end
eq(WoW.packLoads, 1, "the page loads the Armory pack")

-- The window's portrait: our background leaves its corner alone (the
-- portrait is under Blizzard's pages' level, so under ours too).
local bg = page.bg
p, rel, rp, x, y = bg[1]:GetPoint(1)
check(#bg == 2 and rel == page and p == "TOPLEFT" and x == Tab.PORTRAIT.w and y == 0, "the background starts right of the portrait")
p, rel, rp, x, y = bg[2]:GetPoint(1)
check(p == "TOPLEFT" and x == 0 and y == -Tab.PORTRAIT.h, "  and under it")
p, rel, rp, x, y = bg[2]:GetPoint(2)
check(p == "BOTTOMRIGHT" and rp == "BOTTOMLEFT" and x == Tab.PORTRAIT.w, "  only as wide as the corner")

-- The drawer: shut until a row is picked.
check(not Tab.DrawerShown(), "the drawer waits for a pick")
-- Another addon's tab hung beside the window's edge (WhatsTraining's "?"),
-- and one laid out along its bottom.
local sideTab = CreateFrame("Frame", nil, prof)
sideTab:SetPoint("BOTTOMLEFT", prof, "BOTTOMRIGHT", 0, 10)
local bottomTab = CreateFrame("Frame", nil, prof)
bottomTab:SetPoint("TOPRIGHT", prof, "BOTTOMRIGHT", -10, 0)
Panel.Select(Live.Catalogue().byKey.i7001)
local clip = T.clip()
check(Tab.DrawerShown() and clip:IsShown(), "a pick opens it")
p, rel, rp = clip:GetPoint(1)
check(rel == prof and rp == "TOPRIGHT", "  out of the window's right edge")
eq(T.slideX(), -Tab.DRAWER_W, "  from behind the window")
WoW.tick(Tab.SLIDE / 2)
check(T.slideX() > -Tab.DRAWER_W and T.slideX() < 0, "  sliding out (" .. T.slideX() .. ")")
WoW.tick(Tab.SLIDE)
eq(T.slideX(), 0, "  out")
p, rel = prof.ProfessionsOverviewTab:GetPoint(1)
eq(rel, drawer, "the tabs ride the drawer's outer edge (the window, the drawer, the tabs)")
p, rel, rp, x, y = sideTab:GetPoint(1)
check(rel == drawer and p == "BOTTOMLEFT" and rp == "BOTTOMRIGHT" and y == 10, "  another addon's side tab too, its offsets kept")
p, rel = bottomTab:GetPoint(1)
check(rel == prof and T.carried()[bottomTab] == nil, "  one along the window's bottom stays, untouched")
check(T.carried()[sideTab] ~= nil and T.carried()[prof.ProfessionsOverviewTab] ~= nil, "  their points kept to give back")

-- The list.
local ui = Panel._ui()
check(ui.title:GetParent() == content and ui.search:GetParent() == content and ui.cats:GetParent() == content
      and ui.items:GetParent() == content, "  the title, the controls and the lists are on it")
local function rows() return ui.list._dataProvider.list end
local function names()
    local out = {}
    for i, el in ipairs(rows()) do out[i] = Live.Label(el.row) end
    return table.concat(out, ", ")
end
-- Names: 7004 is asked for, 7003 is unknown to the client.
eq(#rows(), 5, "five rows: an item made two ways is one row, the enchantment its own")
WoW.answerItems()
WoW.advance(0)
eq(names(), "Cuirasse d'ardoise, Élixir tardif, Enchantement de bracelets : rêve, Potion de vigueur, #7003",
    "by name, accents folded; a name the client never gave last, as its id")
eq(Live.Waiting(), 0, "  nothing left to ask for")
local function rowOf(label)
    for _, el in ipairs(rows()) do if Live.Label(el.row) == label then return el.row end end
end
local potion, cuirass, enchant = rowOf("Potion de vigueur"), rowOf("Cuirasse d'ardoise"),
                                 rowOf("Enchantement de bracelets : rêve")
eq(Live.Counts(potion).total, 2, "the potion's crafters: two of the roster (the one not in it never added)")
eq(Live.Counts(potion).online, 2, "  both online, one on an alt")
eq(Live.Counts(enchant).online, 0, "the enchantment's one crafter is offline")

-- A drawn row: the icon, the quality colour, green online counts.
local n, drawn = WoW.drawList(ui.list)
local potionRow
for _, b in ipairs(drawn) do if b.el.row == potion then potionRow = b end end
eq(potionRow.name:GetText(), "Potion de vigueur", "a row: its name")
eq(potionRow.level:GetText(), "20", "  its level")
eq(potionRow.online:GetText(), "|cff1eff002|r", "  the online count in green")
eq(potionRow.crafters:GetText(), "2", "  the crafters")
for _, b in ipairs(drawn) do
    if b.el.row == cuirass then
        local r, g = b.name:GetTextColor()
        check(r == 0.12 and g == 1, "  the cuirass in its quality's colour")
    end
end
check(n == 5 and drawn[1].stripe._atlas == "auctionhouse-rowstripe-1" and drawn[2].stripe._atlas == "auctionhouse-rowstripe-2",
    "  the auction house's stripes, alternating")

-- The row's tooltip: the game's item, then the crafters.
potionRow:GetScript("OnEnter")(potionRow)
eq(GameTooltip._item, 7001, "the row's tooltip is the item's")
check(table.concat(GameTooltip._lines, " | "):find("2 disponibles sur 2", 1, true), "  then the crafters counted, available of all")
check(table.concat(GameTooltip._lines, " | "):find("Élodie Marchand, Gaspard Roux", 1, true),
    "  and who is online, the alt by its own name")
potionRow:GetScript("OnLeave")(potionRow)

-- Sorting by a column: the first click puts the most online first.
Panel.SortBy("online")
eq(Live.Label(rows()[1].row), "Potion de vigueur", "sorting by En ligne: the most first")
Panel.SortBy("online")
eq(Live.Label(rows()[#rows()].row), "Potion de vigueur", "  again: the fewest first")
Panel.SortBy("name")

-- The categories: the auction house's, the empty ones left out.
local function nodeLabels()
    local out = {}
    for _, el in ipairs(Panel.Nodes()) do out[#out + 1] = el.label end
    return table.concat(out, ", ")
end
eq(nodeLabels(), "Tous les objets, Favoris, AUCTION_CATEGORY_ARMOR, AUCTION_CATEGORY_CONSUMABLES, "
    .. "AUCTION_CATEGORY_MISCELLANEOUS, Enchantements", "the categories with an item, folded")
local consumables
for _, el in ipairs(Panel.Nodes()) do if el.label == "AUCTION_CATEGORY_CONSUMABLES" then consumables = el end end
check(consumables.fold and not consumables.open, "  Consumables folds")
Panel.SelectNode(consumables.id)
eq(nodeLabels(), "Tous les objets, Favoris, AUCTION_CATEGORY_ARMOR, AUCTION_CATEGORY_CONSUMABLES, Potion, Élixir, "
    .. "AUCTION_CATEGORY_MISCELLANEOUS, Enchantements", "  a click opens it: its subcategories by the client's names")
eq(names(), "Élixir tardif, Potion de vigueur", "  and lists its items")
local potionNode
for _, el in ipairs(Panel.Nodes()) do if el.label == "Potion" then potionNode = el end end
eq(potionNode.depth, 2, "  a subcategory is the second level")
Panel.SelectNode(potionNode.id)
eq(names(), "Potion de vigueur", "a subcategory lists only its own")
local nodes, nodeButtons = WoW.drawList(ui.nodes)
local sel = 0
for _, b in ipairs(nodeButtons) do if b.sel:IsShown() then sel = sel + 1; eq(b.el.label, "Potion", "  the selected one lit") end end
eq(sel, 1, "  only it")
for _, b in ipairs(nodeButtons) do
    if b.el.label == "Tous les objets" then eq(b.normal._atlas, "auctionhouse-nav-button", "  the auction house's buttons") end
    if b.el.label == "Potion" then eq(b.normal._atlas, "auctionhouse-nav-button-secondary", "  its secondary ones") end
end
Panel.SelectNode("ench")
eq(names(), "Enchantement de bracelets : rêve", "Enchantements: the enchantments")
local misc
for _, el in ipairs(Panel.Nodes()) do if el.label == "AUCTION_CATEGORY_MISCELLANEOUS" then misc = el end end
Panel.SelectNode(misc.id)
eq(names(), "#7003", "an item the client doesn't know goes to Miscellaneous")
Panel.SelectNode("all")

-- The search, the profession, the filters.
ui.search:SetText("elixir")
ui.search:GetScript("OnTextChanged")(ui.search)
eq(names(), "Élixir tardif", "the search ignores accents")
ui.search:SetText("")
ui.search:GetScript("OnTextChanged")(ui.search)
local root = WoW.menuRoot()
ui.prof._menu(ui.prof, root)
eq(root.items[1].text, "Tous les métiers", "the profession menu: all first")
local labels = {}
for _, it in ipairs(root.items) do labels[#labels + 1] = it.text end
eq(table.concat(labels, ", "), "Tous les métiers, 164, 333, " .. ALCHEMY,
    "  then each, by the client's name, with its icon when the client has one")
root.items[2].select()
eq(names(), "Cuirasse d'ardoise", "  one profession's items")
root.items[1].select()
local froot = WoW.menuRoot()
ui.filters._menu(ui.filters, froot)
local fkinds = {}
for _, it in ipairs(froot.items) do fkinds[#fkinds + 1] = it.kind end
eq(table.concat(fkinds, " "), "title checkbox checkbox divider title checkbox",
    "the filters: the guild's two, then mine, each group titled")
eq(froot.items[1].text .. " / " .. froot.items[5].text, "Dans la guilde / Pour moi", "  the groups")
eq(froot.items[3].text, "Disponible maintenant", "  online or on an alt: available now")
eq(ui.filters:GetText(), "Filtres", "  none on: the button says Filtres")
froot.items[3].select()
eq(names(), "Potion de vigueur", "  a crafter online")
eq(ui.filters:GetText(), "Filtres (1)", "  one on: counted on the button")
check(ui.filters._resetShown == true, "  and Blizzard's reset button shown")
froot.items[3].select()
check(ui.filters._resetShown == false, "  none on: the reset button hidden")
froot.items[6].select()
eq(names(), "Élixir tardif, Potion de vigueur", "  the reagents in my bags")
froot.items[2].select()
eq(ui.filters:GetText(), "Filtres (2)", "  two on: two")
ui.filters._default()
eq(ui.filters:GetText(), "Filtres", "  the reset turns every filter off")
eq(Panel.FilterCount(), 0, "  none left on")
froot.items[2].select()
eq(names(), "Cuirasse d'ardoise, Enchantement de bracelets : rêve, Potion de vigueur", "  known in the guild")
eq(ui.count:GetText(), "3 objets", "  the matching items counted")
froot.items[2].select()

-- A new list starts at the top; the same one redrawn keeps its place (#97:
-- from Tous les objets scrolled down, Enchantements opened at its bottom).
local function kept() return ui.list._retained end
Live.Changed("roster")
eq(kept(), true, "the same list redrawn (a roster read): its scroll kept")
Panel.SelectNode("ench")
eq(kept(), false, "  another category: back to the top")
Panel.Redraw()
eq(kept(), true, "  that one redrawn: kept")
Panel.SelectNode("all")
eq(kept(), false, "  Tous les objets again: the top")
ui.search:SetText("elixir")
eq(kept(), false, "  a search: the top (SetText runs OnTextChanged, as the client does)")
ui.search:SetText("")
local proot = WoW.menuRoot()
ui.prof._menu(ui.prof, proot)
proot.items[2].select()
eq(kept(), false, "  a profession: the top")
proot.items[1].select()
froot.items[3].select()
eq(kept(), false, "  a filter: the top")
froot.items[3].select()
Panel.SortBy("online")
eq(kept(), false, "  a sort: the top")
Panel.SortBy("online")
eq(kept(), false, "  the sort reversed: the top")
Panel.SortBy("name")
Panel.SortBy("level")
eq(Panel._view.desc, false, "  Niveau after the name: the same direction (low to high)")
eq(kept(), false, "  another column alone: the top")
Panel.SortBy("name")
Live.Changed("pack")
eq(kept(), true, "  the pack read again: kept")

-- The drawer: the potion's two recipes, each with its materials and people.
Panel.Select(potion)
local function drawn_()
    local out = {}
    for _, f in ipairs(Panel._used()) do out[#out + 1] = f end
    return out
end
local du = Panel._du()
eq(drawer.TitleContainer.TitleText:GetText(), "Détails de la recette", "the drawer's title in its own title bar")
local bgPoint, _, _, bgX, bgY = drawer.bg:GetPoint(1)
eq(bgPoint .. " " .. bgX .. " " .. bgY, "TOPLEFT 2 -21", "  the page's dark background, under its title bar")
eq(table.concat(drawer.bg._color, ","), table.concat(Tab.BG, ","), "  in the page's colour")
eq(du.name:GetText(), "Potion de vigueur", "the drawer: the item")
eq(du.prof:GetText(), ALCHEMY, "  its profession, with its icon")
check(not du.info:IsShown(), "  two recipes: no recipe details in the header")
eq(du.name._maxLines, 2, "  the name wraps, on two lines at most")
local kinds = {}
for _, f in ipairs(drawn_()) do kinds[#kinds + 1] = f.kind end
eq(table.concat(kinds, " "), "recipe section reagent reagent section summary person alt recipe info section reagent section summary alt",
    "  each recipe: its details, materials and crafters (Codex F5)")
local els = drawn_()
eq(els[1].text:GetText(), "Recette : Potion de vigueur — Alchimie", "  a recipe's header: its spell and profession")
eq(els[2].right:GetText(), "Possédé / Requis", "  the materials: Possédé / Requis")
check(els[2]:IsMouseEnabled(), "  its header has a tooltip")
els[2]:GetScript("OnEnter")(els[2])
check(GameTooltip._lines[1]:find("La banque ne compte pas", 1, true), "  saying the bags count, not the bank")
eq(els[3].count:GetText(), "|cff1eff002|r / 2", "  a reagent I have enough of: green, the need neutral")
eq(els[4].text:GetText(), "Fiole vide", "  by the client's name")
els[4]:GetScript("OnEnter")(els[4])
eq(GameTooltip._item, 7102, "  the reagent's own tooltip")
eq(els[5].text:GetText(), "Artisans de la guilde (2)", "  the crafters counted")
eq(els[5].right:GetText(), "Compétence", "  the skill column's header")
check(not els[5]:IsMouseEnabled(), "  no tooltip on it")
eq(els[6].text:GetText(), "1 en ligne · 1 sur un autre perso", "  online and on an alt")
eq(els[10].text:GetText(), "Apprise à 125 · marchand", "  the second recipe's details from the library")
eq(els[12].count:GetText(), "|cffc85a500|r / 1", "  one I lack: a muted red")
check(els[7].name:GetText():find("|cff3fc7ebÉlodie Marchand|r", 1, true), "an online crafter in her class colour")
eq(els[7].skill:GetText(), "300", "  her skill in its own column")
check(els[7].whisper:IsShown() and els[7].whisper.target == "Élodie Marchand", "  Chuchoter on her")
check(els[7].whisper.secondary, "  the board's secondary button, not the red one")
eq(els[7].whisper:GetText(), "Chuchoter", "  its text")
check(els[8].sub:GetText():find("En ligne sur Gaspard Roux", 1, true), "one on an alt: the alt named")
els[8].whisper:GetScript("OnClick")(els[8].whisper)
eq(WoW.tells[#WoW.tells], "Gaspard Roux", "  Chuchoter opens a whisper to the alt playing")
-- A right-click: the game's menu, on the one Chuchoter reaches.
WoW.menus = {}
els[7]:GetScript("OnMouseUp")(els[7], "LeftButton", true)
eq(#WoW.menus, 0, "  a left click on a crafter: no menu")
els[7]:GetScript("OnMouseUp")(els[7], "RightButton", false)
eq(#WoW.menus, 0, "  a right-click released off the row: no menu")
els[7]:GetScript("OnMouseUp")(els[7], "RightButton", true)
els[8]:GetScript("OnMouseUp")(els[8], "RightButton", true)
eq(WoW.menus[1] and WoW.menus[1].data.name, "Élodie Marchand", "  a right-click: her menu")
eq(WoW.menus[2] and WoW.menus[2].data.name, "Gaspard Roux", "  on an alt: the alt's")
-- Where the one Chuchoter reaches is (#154): the zone, before the whisper line.
local function tipHas(text)
    for _, l in ipairs(GameTooltip._lines) do if l == text then return true end end
    return false
end
els[7]:GetScript("OnEnter")(els[7])
eq(GameTooltip._lines[#GameTooltip._lines - 1], "Zone : Orgrimmar", "an online crafter's tooltip: her zone, before Chuchoter's line")
els[8]:GetScript("OnEnter")(els[8])
check(tipHas("Zone : Cœur du Magma"), "  on an alt: the alt's zone, where Chuchoter reaches")
check(not tipHas("Zone : Orgrimmar"), "  not the crafter's own")
local alt = els[8].el.e.target
alt.zone = "Cœur|du Magma"
els[8]:GetScript("OnEnter")(els[8])
check(tipHas("Zone : Cœur||du Magma"), "  a zone's | escaped")
alt.zone = ""
els[8]:GetScript("OnEnter")(els[8])
for _, l in ipairs(GameTooltip._lines) do check(not l:find("^Zone"), "  no zone known: no line (" .. l .. ")") end
alt.zone = "Cœur du Magma"
PP.Settings.SetLanguage("en")
els[8]:GetScript("OnEnter")(els[8])
check(tipHas("Zone: Cœur du Magma"), "  in English")
PP.Settings.SetLanguage("auto")

-- #136: Shift and Ctrl, Partager (docs/CRAFTERS-CHAT.md section 3).
local POTION_LINK = "|cffffffff|Hitem:7001|h[Potion de vigueur]|h|r"
local POTION_LINE = POTION_LINK .. " : 2 en ligne : Élodie Marchand (300), Gaspard Roux (250, alt). 2 dans la guilde."
eq(Live.Link(potion), POTION_LINK, "an item's link: the client's")
eq(Live.Link(enchant), "|cff71d5ff|Hspell:5003:0|h[Enchantement de bracelets : rêve]|h|r", "  an enchantment's: its spell's")
eq(Live.ShareLine(potion), POTION_LINE, "the line: the link, who is reachable with their skill, the total")
PP.Settings.SetCommLanguage("en")
eq(Live.ShareLine(potion), POTION_LINK .. ": 2 online: Élodie Marchand (300), Gaspard Roux (250, alt). 2 in the guild.",
   "  in the guild's communications language, whatever the addon's")
PP.Settings.SetCommLanguage("fr")
local share = du.share
check(share:IsShown(), "Partager shows, once, in the drawer's header")
eq(share:GetText(), "Partager", "  its text")
check(share.secondary, "  the board's secondary button")
eq(select(2, du.prof:GetPoint(2)), share, "  the profession line stops at its left")
share:GetScript("OnEnter")(share)
check(GameTooltip._lines[1]:find("Rien n'est envoyé", 1, true), "  its tooltip says nothing is sent")
share:GetScript("OnClick")(share)
eq(#WoW.opened, 1, "no chat box open: Partager opens one")
eq(WoW.opened[1].text, POTION_LINE, "  with the line")
eq(WoW.opened[1].frame, DEFAULT_CHAT_FRAME, "  on the main chat frame (CHAT_FOCUS_OVERRIDE left alone)")
eq(#WoW.inserted, 0, "  never through InsertLink (Codex F8)")
WoW.activeBox = WoW.chatBox("Qui fait ça ? ")
share:GetScript("OnClick")(share)
eq(WoW.activeBox.text, "Qui fait ça ? " .. POTION_LINE, "a box open: the line goes in after the draft")
eq(#WoW.opened, 1, "  no other box opened")
-- The caret inside the draft: the line still goes at its end, after a space
-- (EditBox:Insert would split it: Codex on #156), the caret after it.
WoW.activeBox = WoW.chatBox("Qui fait ça ?", 3)
share:GetScript("OnClick")(share)
eq(WoW.activeBox.text, "Qui fait ça ? " .. POTION_LINE, "the caret inside the draft: the line at its end, after a space")
eq(WoW.activeBox.cursor, #WoW.activeBox.text, "  the caret after it")
WoW.activeBox = WoW.chatBox(string.rep("x", 255 - #POTION_LINE))
newChat()
share:GetScript("OnClick")(share)
eq(#WoW.activeBox.text, 255 - #POTION_LINE, "a draft the line and its space wouldn't fit beside: left alone")
check(chatHas("La ligne ne tient pas dans le message en cours."), "  and said")
WoW.activeBox = WoW.chatBox(string.rep("x", 255 - #POTION_LINE - 1))
share:GetScript("OnClick")(share)
eq(#WoW.activeBox.text, 255, "  one that fits exactly, the space counted: in")
WoW.activeBox = nil
WoW.opened = {}
-- Without the pack, Partager is gone.
PP.Settings.SetArmory(false)
check(not du.share:IsShown(), "the pack off: no Partager")
PP.Settings.SetArmory(true)
check(du.share:IsShown(), "  back with it")

-- Shift on a row: the link where the client's Shift-click puts it; nothing
-- selected, no favourite. Ctrl: the dressing room.
_, drawn = WoW.drawList(ui.list)
local function listRow(row)
    for _, b in ipairs(drawn) do if b.el.row == row then return b end end
end
Panel.Select(nil)
WoW.modifiers.CHATLINK = true
listRow(potion):GetScript("OnClick")(listRow(potion), "LeftButton")
eq(WoW.inserted[#WoW.inserted], POTION_LINK, "Shift on a row: its link inserted")
eq(Panel.SelectedRow(), nil, "  the row not selected")
listRow(potion):GetScript("OnClick")(listRow(potion), "RightButton")
check(not Live.Favorite(potion.key), "  Shift and a right-click: no favourite either")
listRow(enchant):GetScript("OnClick")(listRow(enchant), "LeftButton")
eq(WoW.inserted[#WoW.inserted], Live.Link(enchant), "  an enchantment: its spell's link")
WoW.items[7002].cold = true
local before = #WoW.inserted
listRow(cuirass):GetScript("OnClick")(listRow(cuirass), "LeftButton")
eq(#WoW.inserted, before, "  an item not loaded: no link, nothing inserted")
eq(Panel.SelectedRow(), nil, "  and the click still consumed")
WoW.items[7002].cold = nil
WoW.modifiers.CHATLINK = nil
WoW.modifiers.DRESSUP = true
listRow(cuirass):GetScript("OnClick")(listRow(cuirass), "LeftButton")
eq(WoW.dressed[#WoW.dressed], Live.Link(cuirass), "Ctrl on a row: the item in the dressing room")
eq(Panel.SelectedRow(), nil, "  the row not selected")
listRow(enchant):GetScript("OnClick")(listRow(enchant), "LeftButton")
eq(#WoW.dressed, 1, "  an enchantment: no look, nothing")
eq(Panel.SelectedRow(), nil, "  and consumed")
Panel.Select(potion)
-- The drawer's icon, now a button.
eq(du.iconButton:GetObjectType(), "Button", "the drawer's icon is a button")
du.iconButton:GetScript("OnClick")(du.iconButton)
eq(#WoW.dressed, 2, "  Ctrl on it: the dressing room")
WoW.modifiers.DRESSUP = nil
WoW.modifiers.CHATLINK = true
du.iconButton:GetScript("OnClick")(du.iconButton)
eq(WoW.inserted[#WoW.inserted], POTION_LINK, "  Shift on it: the link")
WoW.modifiers.CHATLINK = nil
before = #WoW.inserted
du.iconButton:GetScript("OnClick")(du.iconButton)
Panel.Select(nil)
listRow(potion):GetScript("OnClick")(listRow(potion), "LeftButton")
eq(#WoW.inserted + #WoW.dressed, before + 2, "no modifier: nothing linked or dressed")
eq(Panel.SelectedRow(), potion, "  a plain click selects, as before")
els = drawn_()

-- Offline: listed under their count, or only counted.
Panel.Select(enchant)
kinds = {}
for _, f in ipairs(drawn_()) do kinds[#kinds + 1] = f.kind end
eq(table.concat(kinds, " "), "section reagent section summary section offline", "the enchantment's one crafter offline")
eq(drawn_()[4].text:GetText(), "Personne en ligne", "  nobody reachable: the summary says so, no zero")
eq(drawn_()[5].text:GetText(), "Hors ligne (1)", "  under Hors ligne (1)")
eq(drawn_()[6].name:GetText(), "|cff39b3d3Hélène Brun|r", "  in her class colour, dimmed")
eq(drawn_()[6].skill:GetText(), "290", "  her skill in the same column")
drawn_()[6]:GetScript("OnEnter")(drawn_()[6])
eq(GameTooltip._lines[2], "Compétence : 290", "  her tooltip: her skill")
eq(#GameTooltip._lines, 2, "  and no whisper line: she can't be reached, nor a zone")
WoW.menus = {}
drawn_()[6]:GetScript("OnMouseUp")(drawn_()[6], "RightButton", true)
eq(WoW.menus[1] and WoW.menus[1].data.name, "Hélène Brun", "  a right-click: her menu, offline too")
drawn_()[4].box:SetChecked(true)
drawn_()[4].box:GetScript("OnClick")(drawn_()[4].box)
check(PP.db.craftersHideOffline, "Masquer hors ligne is saved")
kinds = {}
for _, f in ipairs(drawn_()) do kinds[#kinds + 1] = f.kind end
eq(table.concat(kinds, " "), "section reagent section summary info", "  the offline go, their count stays")
eq(drawn_()[5].text:GetText(), "1 artisan hors ligne masqué", "  a muted line, not an empty section")
PP.Settings.SetCraftersHideOffline(false)

-- What a recipe needs besides its materials (#112): Requiert, before them:
-- the station, the tools in the library's order, then the tool items by their
-- item names. The names are CraftersNeeds.lua's (the client's own), in the
-- addon's language; an id it doesn't name says its number.
RECIPES[5004].station, RECIPES[5004].tools, RECIPES[5004].toolitems = 1, { 162, 999 }, { 7106 }
WoW.items[7106] = { name = "Silex et amadou", class = 7, sub = 11 }
-- Its spell is the client's, loaded, without a description (most item recipes).
WoW.spells[5004] = { name = "Cuirasse d'ardoise" }
local function kindsNow()
    local out = {}
    for _, f in ipairs(drawn_()) do out[#out + 1] = f.kind end
    return table.concat(out, " ")
end
Panel.Select(cuirass)
eq(kindsNow():sub(1, 23), "needs section reagent s", "the cuirass's Requiert line, before its materials")
eq(drawn_()[1].text:GetText(), "|cffffd100Requiert :|r Enclume, Marteau de forgeron, Outil nº 999, Silex et amadou",
    "  the station, the tools in order, one unnamed by its number, the tool item by its name")
PP.db.language = "en"
Panel.DrawDrawer()
eq(drawn_()[1].text:GetText(), "|cffffd100Requires:|r Anvil, Blacksmith Hammer, Tool #999, Silex et amadou",
    "  in English: the client's English names")
PP.db.language = nil
Panel.Select(potion)
check(not kindsNow():find("needs", 1, true), "  a recipe that needs nothing more: no Requiert line")

-- Its description: "" until the spell's data is loaded, then asked for once;
-- nothing shows meanwhile. SPELL_TEXT_UPDATE draws the drawer again with it.
local DESC = string.rep("Fond l'ardoise en une cuirasse. ", 5)
WoW.spells[5004].cold, WoW.spells[5004].desc = true, DESC
WoW.spellRequests = {}
local function asked(id)
    local n = 0
    for _, s in ipairs(WoW.spellRequests) do if s == id then n = n + 1 end end
    return n
end
Panel.Select(cuirass)
eq(drawn_()[1].kind, "needs", "a description not loaded yet: no line, no Chargement…")
eq(asked(5004), 1, "  its spell's data asked for")
Panel.DrawDrawer()
eq(asked(5004), 1, "  once")
WoW.spells[5004].cold = nil
local textRedraws, realRedrawT = 0, Panel.Redraw
Panel.Redraw = function(...) textRedraws = textRedraws + 1; return realRedrawT(...) end
WoW.fire("SPELL_TEXT_UPDATE", 5004)
eq(drawn_()[1].kind, "needs", "  its text came: drawn on the next frame, not inside the event")
WoW.fire("SPELL_TEXT_UPDATE", 5004)
WoW.advance(0)
Panel.Redraw = realRedrawT
eq(textRedraws, 0, "  the drawer alone, not the list")
eq(drawn_()[1].kind .. " " .. drawn_()[2].kind, "desc needs", "  its text came: the drawer draws it, above Requiert")
eq(drawn_()[1].text:GetText(), DESC, "  the game's own text")
local duN = Panel._du()
check(duN.heights[1] > Panel.H.desc, "  a long one wraps: its height is its lines' (" .. duN.heights[1] .. ")")
eq(duN.tops[2], duN.heights[1], "  Requiert right under it")
eq(drawn_()[1]:GetHeight(), duN.heights[1], "  its frame as tall")
-- SPELL_DATA_LOAD_RESULT brings it too (the enchantment's).
WoW.spells[5003].cold, WoW.spells[5003].desc = true, "Augmente l'Esprit de 3."
local textDraws = 0
Live.OnChange(function(what) if what == "text" then textDraws = textDraws + 1 end end)
Panel.Select(enchant)
eq(drawn_()[1].kind, "section", "the enchantment's description not loaded: its materials first")
WoW.answerItems()
WoW.advance(0)
eq(drawn_()[1].kind, "desc", "  its data loaded: the description drawn")
eq(drawn_()[1].text:GetText(), "Augmente l'Esprit de 3.", "  its text")
eq(textDraws, 1, "  once for the load result and its text update")
-- The client answering inside the request, which the drawer makes while it
-- draws (Codex on #113): that draw ends whole, one set of rows; the
-- description comes on the next frame.
WoW.spells[5003].cold = true
Live._test.described()[5003] = nil
WoW.answerAtOnce = true
Panel.DrawDrawer()
WoW.answerAtOnce = nil
local duA = Panel._du()
eq(#duA.tops, #Panel._used(), "  answered inside the request: one row per frame drawn")
local rising = true
for i = 2, #duA.tops do if duA.tops[i] <= duA.tops[i - 1] then rising = false end end
check(rising, "  and no row drawn over another")
eq(drawn_()[1].kind, "section", "  the description not in that draw")
WoW.advance(0)
eq(drawn_()[1].kind, "desc", "  but on the next frame")

-- The option, under the module's switch: off, neither line, nothing asked.
PP.Settings.SetCraftersNeeds(false)
eq(rawget(PP.db, "craftersNeeds"), false, "the option off is saved")
eq(kindsNow():sub(1, 7), "section", "  the enchantment: neither line")
Panel.Select(cuirass)
check(not kindsNow():find("needs", 1, true) and not kindsNow():find("desc", 1, true), "  the cuirass: neither line")
eq(Live.Description(5004), nil, "  no description read")
eq(#Live.Needs(5004), 0, "  no requirement")
PP.Settings.SetCraftersNeeds(true)
eq(rawget(PP.db, "craftersNeeds"), nil, "  on again: the default, nothing saved")
eq(drawn_()[1].kind, "desc", "  both lines back")
RECIPES[5004].station, RECIPES[5004].tools, RECIPES[5004].toolitems = nil, nil, nil
WoW.spells[5004], WoW.spells[5003].desc = nil, nil

-- Favourites: a right-click.
local rowsDrawn
_, rowsDrawn = WoW.drawList(ui.list)
for _, b in ipairs(rowsDrawn) do
    if b.el.row == cuirass then b:GetScript("OnClick")(b, "RightButton") end
end
check(Live.Favorite(cuirass.key), "a right-click makes a favourite")
check(PP.db.craftersFavorites[cuirass.key], "  saved")
Panel.SelectNode("fav")
eq(names(), "Cuirasse d'ardoise", "  listed under Favoris")
PP.Settings.ToggleCraftersFavorite(cuirass.key)
eq(names(), "", "  and gone again")
eq(ui.empty:GetText(), "Aucun objet ne correspond.", "  the list says so")
Panel.SelectNode("all")

-- The roster changes: presence redrawn.
WoW.guild.members[3].online = false
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)
eq(Live.Counts(potion).online, 1, "a roster read redraws the counts (the alt logged off)")
WoW.guild.members[3].online = true
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)
-- A read that changed nothing (#89): the counts kept, the page told of it
-- (an incomplete read's age). AltStable learning which characters are the
-- player's reads them again (Codex on #89's plan).
local heard = {}
Live.OnChange(function(what) heard[#heard + 1] = what end)
local counted = Live.Counts(potion)
-- The page and the drawer drawn, counted (#92: an open page redrew the list
-- and the drawer on every such read, 11.4 MB a minute in game, run #905).
local redraws, drawers = 0, 0
local realRedraw, realDrawer = Panel.Redraw, Panel.DrawDrawer
Panel.Redraw = function(...) redraws = redraws + 1; return realRedraw(...) end
Panel.DrawDrawer = function(...) drawers = drawers + 1; return realDrawer(...) end
Panel.Select(enchant)
check(PP.CraftersTab.Page():IsVisible() and drawers > 0, "the page shown, a pick in the drawer")
-- Another pick: the list kept, the highlight moved, the drawer worked out once.
do
    local details, people, realDetail, realPeople = 0, 0, Live.Detail, Live.People
    Live.Detail = function(...) details = details + 1 return realDetail(...) end
    Live.People = function(...) people = people + 1 return realPeople(...) end
    local _, drawnRows = WoW.drawList(ui.list)
    local provider = ui.list._dataProvider
    redraws, drawers = 0, 0
    Panel.Select(potion)
    eq(redraws .. "/" .. drawers .. "/" .. details .. "/" .. people, "0/1/1/0", "a pick: the drawer drawn once, its people once, the list kept")
    check(ui.list._dataProvider == provider, "  the same list")
    local lit = {}
    for _, b in ipairs(drawnRows) do if b.sel:IsShown() then lit[#lit + 1] = b.el.row.key end end
    eq(table.concat(lit, ","), potion.key, "  that row alone lit")
    Panel.Select(enchant)
    Live.Detail, Live.People = realDetail, realPeople
end
redraws, drawers = 0, 0
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)
check(Live.Counts(potion) == counted, "a roster read that changed nothing: the counts kept")
eq(heard[#heard], "read", "  the page told of the read")
eq(redraws, 0, "  a complete read: the list not redrawn (#92)")
eq(drawers, 0, "  nor the drawer")
local asCallbacks, realAltStable = {}, rawget(_G, "AltStable")
rawset(_G, "AltStable", { PUBLIC_API_VERSION = 1, PUBLIC_API_FEATURES = {},
                 GetCharacterProvenance = function() return "third-party" end,
                 RegisterCallback = function(event, fn) asCallbacks[event] = fn end })
Live._test.watchAltStable()
eq(asCallbacks.ProvenanceChanged, nil, "AltStable without its provenance feature: not watched")
_G.AltStable.PUBLIC_API_FEATURES.provenance = true
Live._test.watchAltStable()
check(asCallbacks.ProvenanceChanged ~= nil, "AltStable's ProvenanceChanged watched")
asCallbacks.ProvenanceChanged("ProvenanceChanged")
check(Live.Counts(potion) ~= counted, "  a provenance change: the counts read again")
eq(heard[#heard], "own", "  and redrawn")
_G.AltStable.RegisterCallback = function() error("boom") end
check(not PP.API.AltStableOn("ProvenanceChanged", "provenance", function() end), "  its error stays its own")
rawset(_G, "AltStable", realAltStable)

-- An incomplete read: the drawer says presence may be off.
table.insert(WoW.guild.members, member("", 910099))
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)
Panel.Select(enchant)
local notes = {}
for _, f in ipairs(Panel._used()) do if f.kind == "note" then notes[#notes + 1] = f.text:GetText() end end
check(notes[1] and notes[1]:find("Liste incomplète : la liste de guilde se charge encore.", 1, true),
    "an incomplete roster read: the drawer says so (" .. tostring(notes[1]) .. ")")
-- Still incomplete, a read that changed nothing: the notice's age moves, so
-- the drawer is redrawn, and only the drawer (#92).
local function staleNote()
    for _, f in ipairs(Panel._used()) do if f.kind == "note" then return f.text:GetText() end end
end
local before = staleNote()
WoW.advance(130)
redraws, drawers = 0, 0
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)
check(select(2, PP.Roster.Model()) ~= nil, "  still incomplete")
eq(redraws, 0, "  a read that changed nothing: the list not redrawn")
check(drawers > 0, "  the drawer redrawn")
check(staleNote() ~= before and staleNote():find("il y a 2 min", 1, true),
    "  its age moved (" .. tostring(before) .. " -> " .. tostring(staleNote()) .. ")")
-- The page hidden: nothing drawn.
PP.CraftersTab.Page():Hide()
redraws, drawers = 0, 0
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)
eq(drawers, 0, "  the page hidden: nothing drawn")
PP.CraftersTab.Page():Show()
Panel.Redraw, Panel.DrawDrawer = realRedraw, realDrawer
table.remove(WoW.guild.members)
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)
Panel.Select(enchant)
notes = {}
for _, f in ipairs(Panel._used()) do if f.kind == "note" then notes[#notes + 1] = f.text:GetText() end end
eq(#notes, 0, "  complete again: no notice")

-- The drawer's close: it slides back in, the tabs with it; the page stays.
local ov = prof.ProfessionsOverviewTab
drawer.close:GetScript("OnClick")(drawer.close)
check(not Tab.DrawerShown() and clip:IsShown(), "the drawer's close: it slides back in")
WoW.tick(Tab.SLIDE / 2)
check(T.slideX() < 0 and T.slideX() > -Tab.DRAWER_W, "  sliding (" .. T.slideX() .. ")")
WoW.tick(Tab.SLIDE)
check(not clip:IsShown() and page:IsShown(), "  in, the page stays")
p, rel, rp, x, y = ov:GetPoint(1)
check(rel == prof and rp == "TOPRIGHT" and y == -60, "  the overview tab back as found")
p, rel, rp, x, y = sideTab:GetPoint(1)
check(rel == prof and p == "BOTTOMLEFT" and y == 10, "  the other side tab too")
eq(T.carried(), nil, "  nothing kept")
Panel.Select(enchant)
WoW.tick(Tab.SLIDE * 2)
check(Tab.DrawerShown() and T.slideX() == 0, "a pick opens it again")

-- A native tab's click closes the page; the anchor goes back.
fx.click(2)
check(not page:IsShown(), "a native tab's click closes the page")
check(not Tab.DrawerShown() and not clip:IsShown(), "  and the drawer, at once")
p, rel, rp, x, y = ov:GetPoint(1)
check(rel == prof and rp == "TOPRIGHT" and y == -60, "  the overview tab back as found")
eq(T.carried(), nil, "  nothing kept")
eq(Panel.SelectedRow(), nil, "  the pick goes with the page")
check(not tab.SelectedTexture:IsShown(), "  our tab unchecked")
check(fx.tabs[2].SelectedTexture:IsShown(), "  Blizzard's checked its own")

-- Profession opened by a spell or a link: the page closes too.
WoW.tabUp(tab, "LeftButton", true)
check(page:IsShown(), "shown again")
WoW.fire("TRADE_SKILL_SHOW")
check(not page:IsShown(), "TRADE_SKILL_SHOW closes it")

-- Another addon's drawer holds the tabs (AltStable's or Skilled's, out on
-- this window): they stay, ours hangs on the column's outer edge.
WoW.tabUp(tab, "LeftButton", true)
check(not Tab.DrawerShown(), "shown again: no drawer before a pick")
local sheet = CreateFrame("Frame", nil, UIParent)
ov:ClearAllPoints()
ov:SetPoint("TOPLEFT", sheet, "TOPRIGHT", 0, -60)
Panel.Select(potion)
check(Tab.DrawerShown(), "another addon's drawer out: ours still opens")
p, rel = ov:GetPoint(1)
eq(rel, sheet, "  the overview tab stays on that drawer")
p, rel, rp = clip:GetPoint(1)
check(rel == ov and rp == "TOPRIGHT", "  ours hangs on the tab column's outer edge")
eq(T.carried(), nil, "  nothing moved")
Tab.ShutDrawer()
check(page:IsShown() and not Tab.DrawerShown(), "the drawer shut keeps the page")
ov:ClearAllPoints()
ov:SetPoint("TOPLEFT", prof, "TOPRIGHT", 0, -60)

-- AltStable's drawer docking while ours is out: ours goes at once, the tabs
-- back on the window for AltStable to lay out on its sheet.
-- AltStable's Skills tab, as its Place lays it out: under the last profession
-- tab while the overview tab hangs on the window or its sheet, else (the
-- overview on our drawer) straight on its sheet.
local last = fx.tabs[#fx.tabs]
local asTab = CreateFrame("Frame", nil, prof)
asTab._left, asTab._right, asTab._top, asTab._bottom = last._left, last._right, last._bottom - 2, last._bottom - 57
local function asLayout()
    asPlaced = asPlaced + 1
    local _, on = ov:GetPoint(1)
    asTab:ClearAllPoints()
    if on == prof or on == sheet then
        asTab:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -2)
    else
        asTab:SetPoint("TOPLEFT", sheet, "TOPRIGHT", 0, -60)
    end
end
asPlace = asLayout
-- Its Open docks the sheet and lays the tabs out, then our post-hook runs.
asOpen = function() asDocked = true; asLayout() end
asLayout()
Tab.Place()
p, rel = tab:GetPoint(1)
eq(rel, asTab, "AltStable's Skills tab under the profession tabs: ours under it")
local function handedOff(what)
    check(not Tab.DrawerShown() and not clip:IsShown() and T.carried() == nil, what .. ": ours goes at once")
    p, rel = ov:GetPoint(1)
    eq(rel, prof, "  the tabs back on the window")
    p, rel = asTab:GetPoint(1)
    eq(rel, last, "  AltStable lays its tab out again, under the profession tabs")
    p, rel = tab:GetPoint(1)
    eq(rel, asTab, "  ours under it, not on the same slot (Codex on #82)")
end

-- AltStable's drawer docking while ours is out: ours goes at once, the tabs
-- back on the window for AltStable to lay out on its sheet.
Panel.Select(potion)
WoW.tick(Tab.SLIDE * 2)
check(T.carried() ~= nil, "ours out, the tabs on it")
AltStable.Drawers.Open("profession")
handedOff("AltStable's drawer docking")
asDocked = false

-- The same while ours is sliding shut: it still holds the tabs.
Panel.Select(potion)
WoW.tick(Tab.SLIDE * 2)
drawer.close:GetScript("OnClick")(drawer.close)
WoW.tick(Tab.SLIDE / 2)
check(clip:IsShown() and T.carried() ~= nil, "ours sliding in, still holding the tabs")
AltStable.Drawers.Open("profession")
handedOff("AltStable's drawer docking mid-slide")
WoW.tick(Tab.SLIDE * 2)
p, rel = asTab:GetPoint(1)
eq(rel, last, "  the slide's end changes nothing after")
asDocked = false
asTab:ClearAllPoints()
asTab:Hide()
Tab.Place()

-- Another addon's page over Blizzard's (WhatsTraining's): ours above it,
-- under the portrait; its show closes ours.
fx.close()
check(not page:IsShown(), "the window's close takes the page")
fx.open(171)
WoW.advance(0)
local wt = CreateFrame("Frame", "WhatsTrainingCraftingPage", prof)
wt:SetFrameLevel(615)
WoW.advance(0)
fx.close()
fx.open(171)
WoW.advance(0)
WoW.tabUp(tab, "LeftButton", true)
eq(page:GetFrameLevel(), 616, "WhatsTraining's page shown: ours one above it")
wt:SetFrameLevel(630)
Tab.Hide()
WoW.tabUp(tab, "LeftButton", true)
eq(page:GetFrameLevel(), 619, "  never up to the portrait")
wt:Hide()
wt:Show()
check(not page:IsShown(), "  its show closes ours")
wt:Hide()

-- WhatsTraining's public API, version 2 (12.1.0-beta2, #193): read-only as
-- its Api.lua makes it; ours closes its page as it shows, and its
-- CraftingPageShown callback closes ours.
local wtCalls, wtCallbacks = { close = 0 }, {}
local wtImpl = {
    version = 2,
    Event = { CRAFTING_PAGE_SHOWN = "CraftingPageShown" },
    CloseCraftingPage = function() wtCalls.close = wtCalls.close + 1; wt:Hide() end,
    RegisterCallback = function(owner, event, fn)
        wtCallbacks[event] = wtCallbacks[event] or {}
        wtCallbacks[event][owner] = fn
    end,
    UnregisterCallback = function(owner, event)
        if wtCallbacks[event] then wtCallbacks[event][owner] = nil end
    end,
}
local function wtFire(event)
    for _, fn in pairs(wtCallbacks[event] or {}) do fn(event) end
end
local function wtListening()
    return next(wtCallbacks.CraftingPageShown or {}) ~= nil
end
rawset(_G, "WT_API", setmetatable({}, { __index = wtImpl, __metatable = false,
    __newindex = function() error("WT_API is read-only", 2) end }))
fx.close()
fx.open(171)
WoW.advance(0)
check(wtListening(), "WhatsTraining's API: our callback registered as the window shows")
wt:SetFrameLevel(630)
wt:Show()
WoW.tabUp(tab, "LeftButton", true)
eq(wtCalls.close, 1, "  our tab's click closes its page through its API")
check(not wt:IsShown() and page:IsShown(), "  its page hidden, ours shown")
eq(page:GetFrameLevel(), Tab.LevelFor(prof), "  ours at its own level, not raised over a closed page")
check(page:GetFrameLevel() < 615, "  under where its page was: " .. page:GetFrameLevel())
wtFire("CraftingPageShown")
check(not page:IsShown() and not tab.SelectedTexture:IsShown(), "  its CraftingPageShown closes ours and unchecks our tab")

-- An older WhatsTraining (version 1): today's hook and level, nothing called.
wtImpl.version = 1
wt:SetFrameLevel(615)
wt:Show()
WoW.tabUp(tab, "LeftButton", true)
eq(wtCalls.close, 1, "version 1: its API not called")
check(wt:IsShown(), "  its page left alone")
eq(page:GetFrameLevel(), 616, "  ours one above it, as before")
wt:Hide()
wt:Show()
check(not page:IsShown(), "  its show still closes ours (the hook)")
wt:Hide()
wtImpl.version = 2

-- Its API raising: our page still shows, the error recorded once.
PP.failures.whatstraining = nil
wtImpl.CloseCraftingPage = function() error("boum") end
WoW.tabUp(tab, "LeftButton", true)
check(page:IsShown(), "its API raising: our page shows all the same")
check(PP.failures.whatstraining and tostring(PP.failures.whatstraining):find("boum", 1, true),
    "  the error recorded for /pp erreurs")
wtImpl.CloseCraftingPage = function() wtCalls.close = wtCalls.close + 1; wt:Hide() end
PP.failures.whatstraining = nil
Tab.Hide()

-- Names in bounded batches; one never answered is given up on.
Live._test.reset()
Live.MAX_PENDING = 1
WoW.items[7004].cold = true
WoW.itemRequests = {}
WoW.tabUp(tab, "LeftButton", true)
local cat = Live.Catalogue()
local elixir, unknown = cat.byKey.i7004, cat.byKey.i7003
eq(Live.Waiting(), 2, "two names asked for")
eq(#WoW.itemRequests, 1, "  one at a time (the batch)")
local first = WoW.itemRequests[1]
WoW.answerItems()
eq(#WoW.itemRequests, 1, "  an answer starts the next")
check(WoW.itemRequests[1] ~= first, "  the other")
WoW.advance(Live.NAME_TIMEOUT + 1)
eq(Live.Waiting(), 0, "  not answered in 10 s: given up")
check(Live.Label(elixir) ~= nil and Live.Label(unknown) == "#7003", "  shown by its id")
Live.MAX_PENDING = 20

-- Without the pack: "—", and the drawer says why.
PP.Settings.SetArmory(false)
eq(Live.Index(), nil, "the Armory switch off: no index")
eq(ui.pack:GetText(), "Armurerie : désactivée dans les options (page Guilde)", "  the page redraws by itself and says why")
_, rowsDrawn = WoW.drawList(ui.list)
eq(rowsDrawn[1].online:GetText(), "—", "  the counts read —")
Panel.Select(potion)
local last = drawn_()[#drawn_()]
eq(last.kind, "note", "  the drawer explains")
check(last.text:GetText():find("Sans le pack Armurerie", 1, true), "  " .. last.text:GetText())
PP.Settings.SetArmory(true)
check(Live.Counts(potion) ~= nil, "on again: the counts are back")
check(ui.pack:GetText():find("Armurerie mise à jour le ", 1, true), "  and the header its date")

-- The 30-day limit: refused at built + TTL + 1, redrawn by its timer.
Tab.Hide()
PP.Armory._test.reset()
WoW.pack = pack({ built = WoW.epoch - PP.Armory.TTL + 5 })
WoW.tabUp(tab, "LeftButton", true)
check(Live.Counts(potion) ~= nil, "a pack 30 days old less 5 s is read")
local redraws = 0
Live.OnChange(function(what) if what == "pack" then redraws = redraws + 1 end end)
WoW.advance(6)
eq(redraws, 1, "  its timer redraws at the first refused second")
eq(Live.Counts(potion), nil, "  then no counts")
check(ui.pack:GetText():find("trop ancien", 1, true), "  the header says why: " .. ui.pack:GetText())

-- The language changed with the page open: the tab's tooltip and the page.
local frTip = tab.tooltipText
PP.Settings.SetLanguage("en")
check(tab.tooltipText ~= frTip and tab.tooltipText == PP.L("CRAFTERS_TAB_TOOLTIP"), "a language change: the tab's tooltip")
eq(ui.title:GetText(), "Guild Crafts", "  the open page redrawn")
eq(ui.filters:GetText(), "Filters", "  the filter button")
check(ui.count:GetText():find("^%d+ items$"), "  the item count: " .. ui.count:GetText())
PP.Settings.SetLanguage("auto")
eq(tab.tooltipText, frTip, "  and back")

-- Two of one person's characters craft it, the second by name online: the
-- row names the one Chuchoter whispers.
Tab.Hide()
PP.Armory._test.reset()
local twin = pack()
twin.chars[910003] = { p = { { 171, 240, 300, { 5001 } } } }   -- below Fabien's 250
WoW.pack = twin
WoW.tabUp(tab, "LeftButton", true)
local potion2 = Live.Catalogue().byKey.i7001
Panel.Select(potion2)
local roux
for _, f in ipairs(drawn_()) do
    if f.kind == "person" and f.whisper.target == "Gaspard Roux" then roux = f end
end
check(roux ~= nil, "two crafters of one person, one online: online, Chuchoter on him")
check(roux and roux.name:GetText():find("Gaspard Roux", 1, true) and not roux.name:GetText():find("Fabien", 1, true),
    "  the row names him, not the first by name (" .. tostring(roux and roux.name:GetText()) .. ")")
eq(roux and roux.skill:GetText(), "240", "  with his own skill, not the person's best")
roux:GetScript("OnEnter")(roux)
eq(GameTooltip._lines[1], "|cff3fc7ebGaspard Roux|r", "  his tooltip: his name")
eq(GameTooltip._lines[2] .. " | " .. GameTooltip._lines[3],
    "|cffc69b6dFabien Roux|r\tCompétence : 250 | |cff3fc7ebGaspard Roux|r\tCompétence : 240",
    "  each of the person's crafters with their own skill")
eq(GameTooltip._lines[#GameTooltip._lines], "Chuchoter s'adresse à Gaspard Roux.", "  and who Chuchoter reaches")

-- Playing Gaspard Roux: the person's crafters are mine, first, never
-- whispered; the guild's list is the others.
WoW.playerName, WoW.playerSurname = "Gaspard", "Roux"
Panel.Select(potion2)
kinds = {}
for _, f in ipairs(drawn_()) do kinds[#kinds + 1] = f.kind end
eq(table.concat(kinds, " "), "recipe section reagent reagent section mine mine section summary person "
    .. "recipe info section reagent section mine section note",
    "playing a crafter: Vos personnages, then the guild's")
eq(drawn_()[#drawn_()].text:GetText(), "Aucun autre artisan connu dans la guilde.",
    "  a recipe only mine: no other crafter, said so")
local mineRows = {}
for _, f in ipairs(drawn_()) do if f.kind == "mine" then mineRows[#mineRows + 1] = f end end
eq(drawn_()[5].text:GetText(), "Vos personnages", "  its section")
eq(mineRows[1].name:GetText() .. " " .. mineRows[1].skill:GetText() .. " / " .. mineRows[1].label:GetText(),
    "|cffc69b6dFabien Roux|r 250 / Votre alt", "  my alt on one line: its skill, which of mine where Chuchoter would be")
eq(mineRows[2].label:GetText(), "Vous", "  the one I'm playing")
eq(mineRows[1].bg._atlas, "auctionhouse-ui-row-select", "  highlighted")
check(not mineRows[1].whisper, "  never a Chuchoter")
eq(drawn_()[8].text:GetText(), "Autres artisans de la guilde (1)", "  then the other crafters, without mine")
eq(drawn_()[9].text:GetText(), "1 en ligne", "  nor the summary")
local mineEntry
for _, e in ipairs(Live.Detail(potion2).recipes[1].people) do if e.mine then mineEntry = e end end
check(mineEntry and #mineEntry.chars == 2, "  the core's own entry: both of mine, proven one by one")
WoW.playerName, WoW.playerSurname = "Aline", "Dubois"

-- Live.MineChar: a character proven mine on its own evidence (Codex on #82).
do
    local me, other = PP.API.PlayerGuid(), guidOf(940001)
    local P = { main = { guid = me }, alts = { { guid = other } } }
    local model = { personOf = { [me] = P, [other] = P } }
    check(Live.MineChar(me, model), "MineChar: the one I play")
    check(Live.MineChar(other, model), "  an alt of my person, no link a guess")
    P.alts[1].linkGuess = true
    check(not Live.MineChar(other, model), "  its link a guess: not proven")
    P.alts[1].linkGuess, P.main.linkGuess = nil, true
    check(not Live.MineChar(other, model), "  my own link a guess: not proven")
    P.main.linkGuess = nil
    model.personOf[other] = { main = { guid = other }, alts = {} }
    check(not Live.MineChar(other, model), "  another person's: not mine")
    check(not Live.MineChar(other, nil), "  no model: not mine")
end

-- Which crafters are mine: the character I play, even without an Annuaire
-- person; one of my person's for sure; never through a guessed link.
local meGuid = PP.API.PlayerGuid()
local crafterC = { name = "Odile Vasseur", guid = guidOf(930001) }
check(Panel.Mine({ chars = { { guid = meGuid } } }, meGuid), "mine: the character I play, no person needed")
check(Panel.Mine({ chars = { crafterC }, person = { main = crafterC, alts = { { guid = meGuid } } } }, meGuid),
    "  my alt for sure: mine")
check(not Panel.Mine({ chars = { crafterC }, person = { main = crafterC, alts = { { guid = meGuid, linkGuess = true } } } },
    meGuid), "  linked to me by a guess: not mine")
check(not Panel.Mine({ chars = { crafterC } }, nil), "  my GUID unknown: nothing is mine")
local m, g = Panel.Mine({ chars = { crafterC }, target = { guid = meGuid },
                          person = { main = crafterC, alts = { { guid = meGuid, linkGuess = true } } } }, meGuid)
check(m and g, "  a guess, online as me (Chuchoter would reach me): mine, unconfirmed")
m, g = Panel.Mine({ chars = { crafterC }, person = { main = crafterC, alts = { { guid = meGuid } } } }, meGuid)
check(m and not g, "  a sure link: mine, confirmed")
-- The account's own characters: each one that opened the page.
check(not Panel.Mine({ chars = { crafterC } }, meGuid), "  a crafter of no link: not mine")
PP.db.craftersOwn[crafterC.guid] = true
m, g = Panel.Mine({ chars = { crafterC } }, meGuid)
check(m and not g, "  one this account opened the page on: mine, confirmed")
PP.db.craftersOwn[crafterC.guid] = nil
WoW.playerName, WoW.playerSurname = "Odile", "Vasseur"
PP.db.craftersOwn = {}
Live.Shown()
check(PP.db.craftersOwn[PP.API.PlayerGuid()], "the page shown: this character recorded as the account's own")
PP.db.crafters = false
PP.db.craftersOwn = {}
Live.Shown()
check(PP.db.craftersOwn[PP.API.PlayerGuid()] == nil, "  the module off: nothing recorded")
PP.db.crafters = nil
PP.db.craftersOwn = {}
WoW.playerName, WoW.playerSurname = "Aline", "Dubois"
-- AltStable's word, when it's there: its own characters, synced accounts too.
local provenance = {}
_G.AltStable = { PUBLIC_API_VERSION = 1, PUBLIC_API_FEATURES = { provenance = true },
                 GetCharacterProvenance = function(guid) return provenance[guid] or "third-party" end }
provenance[crafterC.guid] = "own-account"
check(Panel.Mine({ chars = { crafterC } }, meGuid), "AltStable: one of my other account's characters is mine")
provenance[crafterC.guid] = "self"
check(Panel.Mine({ chars = { crafterC } }, meGuid), "  one it scanned on this account too")
provenance[crafterC.guid] = "third-party"
check(not Panel.Mine({ chars = { crafterC } }, meGuid), "  a third party's isn't")
provenance[crafterC.guid] = "own-account"
_G.AltStable.PUBLIC_API_VERSION = 2
check(not Panel.Mine({ chars = { crafterC } }, meGuid), "  another API version: not read")
_G.AltStable.PUBLIC_API_VERSION, _G.AltStable.PUBLIC_API_FEATURES = 1, {}
check(not Panel.Mine({ chars = { crafterC } }, meGuid), "  without its provenance feature: not read")
_G.AltStable.PUBLIC_API_FEATURES.provenance = true
_G.AltStable.GetCharacterProvenance = function() error("boom") end
check(not Panel.Mine({ chars = { crafterC } }, meGuid), "  its error stays its own")
_G.AltStable = nil

-- A guessed link: a gold "?", the tooltip says it's a guess. One online as
-- the player is theirs, unconfirmed: under Vos personnages, "Votre alt ?",
-- never a Chuchoter.
local realDetail = Live.Detail
local me = PP.API.PlayerGuid()
local guessed = { chars = { { name = "Odile Vasseur", guid = guidOf(930001), classToken = "MAGE" } }, skill = 250,
                  skills = {}, state = "alt", guess = true, target = { name = "Aline Dubois", guid = me } }
local other = { chars = { { name = "Rémi Castel", guid = guidOf(930002) } }, skill = 200, skills = {}, state = "alt",
                guess = true, target = { name = "Yanis Castel", guid = guidOf(930003) } }
Live.Detail = function() return { pack = true, recipes = { { spell = 5004, line = 164, reagents = {},
    people = { guessed, other }, counts = { online = 2, total = 2 }, alt = 2 } } } end
Panel.Select(Live.Catalogue().byKey.i7002)
local g1, g2 = drawn_()[3], drawn_()[6]
eq(drawn_()[2].text:GetText(), "Vos personnages", "a guess online as me: under Vos personnages")
eq(g1.kind .. " " .. g1.label:GetText(), "mine Votre alt |cffffd100?|r", "  \"Votre alt\" and a gold ?")
check(not g1.whisper, "  no Chuchoter")
eq(drawn_()[4].text:GetText(), "Autres artisans de la guilde (1)", "  the guild's list without it")
eq(g2.sub:GetText(), "|cffff9933En ligne sur Yanis Castel|r |cffffd100?|r", "another's guessed link: the gold ?")
check(g2.whisper:IsShown() and g2.whisper.target == "Yanis Castel", "  and Chuchoter on the alt")
g2:GetScript("OnEnter")(g2)
local tip = table.concat(GameTooltip._lines, " | ")
check(tip:find("Lien possible", 1, true) and tip:find("sans confirmation", 1, true), "  the tooltip says it's a guess: " .. tip)
g1:GetScript("OnEnter")(g1)
tip = table.concat(GameTooltip._lines, " | ")
check(tip:find("Lien possible", 1, true), "  mine by a guess: its tooltip says so too: " .. tip)
check(not tip:find("Chuchoter", 1, true), "  and never offers to whisper me")

-- The stress case: 140 crafters, 34 online, ten materials; a redraw reuses
-- every frame.
local big, mats = {}, {}
for i = 1, 140 do
    local c = { name = string.format("Artisan%03d Essai", i), guid = guidOf(940000 + i), classToken = "MAGE" }
    big[i] = { chars = { c }, skill = 300, skills = {}, state = i <= 34 and "online" or "offline",
               target = i <= 34 and c or nil }
end
for i = 1, 10 do mats[i] = { item = 7101, need = i, have = 2 } end
Live.Detail = function() return { pack = true, recipes = { { spell = 5004, line = 164, reagents = mats, people = big,
    counts = { online = 34, total = 140 }, alt = 0 } } } end
Panel.DrawDrawer()
local used = Panel._used()
eq(#used, 1 + 10 + 1 + 1 + 34 + 1 + 106, "140 crafters and ten materials: every row drawn")
local h = Panel._du().content:GetHeight()
check(h > 140 * 20, "  the content as tall as they are (" .. h .. ")")
local before = {}
for _, f in ipairs(used) do before[f] = true end
Panel.DrawDrawer()
local reused = 0
for _, f in ipairs(Panel._used()) do if before[f] then reused = reused + 1 end end
eq(reused, #used, "  a redraw makes no new frame")
-- Its scroll stops on a row's top: a crafter's two lines never part.
local du_ = Panel._du()
eq(#du_.tops, #used, "  every row's top known")
du_.scroll:SetVerticalScroll(du_.tops[14] + 5)
eq(du_.scroll:GetVerticalScroll(), du_.tops[15], "  scrolled down into a row: on to the next row's top")
du_.scroll:SetVerticalScroll(du_.tops[15] - 5)
eq(du_.scroll:GetVerticalScroll(), du_.tops[14], "  scrolled up into one: back to its top")
eq(Panel.SnapOffset({ 0, 26, 48, 86 }, 30, 0), 48, "SnapOffset: down to the next top")
eq(Panel.SnapOffset({ 0, 26, 48, 86 }, 60, 86), 48, "  up to the top before")
eq(Panel.SnapOffset({ 0, 26, 48, 86 }, -3, 26), 0, "  never above the first")
-- The thumb held still, the bar sets the same offset every frame: it stays
-- on one row, the nearest (#97: by direction, it flipped between two).
local bar = du_.scroll.ScrollBar
du_.scroll:SetVerticalScroll(0)
bar._thumbDown = true
local near = du_.tops[14] + math.floor((du_.tops[15] - du_.tops[14]) / 3)
local seen = {}
for _ = 1, 4 do
    du_.scroll:SetVerticalScroll(near)
    seen[#seen + 1] = du_.scroll:GetVerticalScroll()
end
eq(table.concat(seen, " "), table.concat({ du_.tops[14], du_.tops[14], du_.tops[14], du_.tops[14] }, " "),
    "  the thumb held between two rows: the nearer one, frame after frame")
local far = du_.tops[15] - math.floor((du_.tops[15] - du_.tops[14]) / 3)
du_.scroll:SetVerticalScroll(far)
du_.scroll:SetVerticalScroll(far)
eq(du_.scroll:GetVerticalScroll(), du_.tops[15], "  nearer the next one: that one, and it stays")
bar._thumbDown = nil
du_.scroll:SetVerticalScroll(du_.tops[15] - 5)
eq(du_.scroll:GetVerticalScroll(), du_.tops[14], "  let go, the wheel snaps by direction again: a little up is a row up")
eq(Panel.NearestTop({ 0, 26, 48, 86 }, 30), 26, "NearestTop: the closer top")
eq(Panel.NearestTop({ 0, 26, 48, 86 }, 40), 48, "  either way")
eq(Panel.NearestTop({ 0, 26, 48, 86 }, 500), 86, "  past the last: the last")
eq(Panel.NearestTop({ 0, 26, 48, 86 }, -3), 0, "  never above the first")
-- Its bottom edge cuts nothing: a row that doesn't fit waits, and a heading
-- with no row under it too.
du_.scroll:SetHeight(300)
du_.scroll:SetVerticalScroll(0)
Panel.DrawDrawer()
local lastShown, firstHidden = 0, nil
for i, f in ipairs(du_.frames) do
    if f:IsShown() then lastShown = i elseif not firstHidden then firstHidden = i end
end
check(firstHidden ~= nil and lastShown == firstHidden - 1, "  the rows the view holds shown, the rest hidden")
check(du_.tops[lastShown] + du_.heights[lastShown] <= 300, "  the last one shown whole")
eq(du_.kinds[firstHidden] .. " " .. du_.kinds[firstHidden + 1] .. " " .. du_.kinds[firstHidden + 2], "section summary person",
    "  next, the crafters' heading and summary")
check(du_.tops[firstHidden + 1] + du_.heights[firstHidden + 1] <= 300
      and du_.tops[firstHidden + 2] + du_.heights[firstHidden + 2] > 300,
    "  which fit, but no crafter under them does: they wait")
du_.scroll:SetVerticalScroll(du_.tops[#du_.tops])
check(du_.frames[#du_.frames]:IsShown(), "  scrolled to the end: the last crafter shown")
-- The same recipe redrawn (a roster read, a name, the bags): where it was (Codex on #82).
du_.scroll:SetVerticalScroll(du_.tops[40])
Live.Changed("bags")
WoW.advance(0.1)
eq(du_.scroll:GetVerticalScroll(), du_.tops[40], "  the same recipe redrawn: the reader stays where they were")
check(du_.frames[40]:IsShown() and du_.frames[40].kind == "person", "  the same crafter at the top")
Panel.Select(Live.Catalogue().byKey.i7001)
eq(du_.scroll:GetVerticalScroll(), 0, "  a new pick: back to the top")
Panel.Select(Live.Catalogue().byKey.i7002)
du_.scroll:SetHeight(0)
eq(table.concat((function()
    local s = Panel.WholeRows({ 0, 20, 40, 60 }, { 20, 20, 20, 20 }, { "offline", "section", "offline", "offline" }, 0, 55)
    local o = {}
    for i = 1, 4 do o[i] = tostring(s[i]) end
    return o
end)(), " "), "true false false false", "WholeRows: a heading with no row fitting under it waits")
eq(table.concat((function()
    local s = Panel.WholeRows({ 0, 20, 40 }, { 20, 20, 20 }, { "section", "summary", "offline" }, 0, 45)
    local o = {}
    for i = 1, 3 do o[i] = tostring(s[i]) end
    return o
end)(), " "), "false false false", "  a section and its summary with no row: both wait")
eq(Panel.PadContent({ 0, 26, 48, 86, 110 }, 130, 50), 136, "PadContent: its end a row's top")
eq(Panel.PadContent({ 0, 26 }, 40, 50), 40, "  shorter than the view: as is")
Live.Detail = realDetail

-- The third column: Niveau while a row has a level, Compétence (the skill
-- it's learned at) for the enchantments, none when neither.
eq(Panel.LevelColumn({ { learn = 100 }, { level = 5 } }), "level", "the third column: Niveau while a row has a level")
eq(Panel.LevelColumn({ { learn = 100 }, {} }), "skill", "  else the skill it's learned at")
eq(Panel.LevelColumn({ {} }), nil, "  else none")
Panel.SelectNode("ench")
check(not ui.cols.level:IsShown() and Panel.levelCol == nil, "an enchantment without a known skill: no third column")
_, rowsDrawn = WoW.drawList(ui.list)
check(rowsDrawn[1] and not rowsDrawn[1].level:IsShown(), "  nor in its row")
RECIPES[5003].learn = 90
lib.rev = lib.rev + 1                    -- the catalogue rebuilt
Panel.SortBy("level")
Panel.SelectNode("ench")
eq(ui.cols.level.text:GetText(), "Compétence", "the enchantments: Compétence in its place")
_, rowsDrawn = WoW.drawList(ui.list)
eq(rowsDrawn[1].level:GetText(), "90", "  the skill it's learned at")
eq(Panel._view.by, "skill", "  a sort by level moves to the skill")
check(ui.cols.level.arrow:IsShown(), "  its arrow on it")
Panel.SelectNode("all")
eq(ui.cols.level.text:GetText(), "Niveau", "  Niveau back with the items")
eq(Panel._view.by, "level", "  and the sort with it")
-- The redraw's own switch keeps the list's place: the player changed
-- nothing (Codex on #98, #99). Under Favoris, the cuirass is the one row
-- with a level.
local enchRow
for _, r in ipairs(Live.Catalogue().rows) do if r.enchant then enchRow = r end end
PP.Settings.ToggleCraftersFavorite(cuirass.key)
PP.Settings.ToggleCraftersFavorite(enchRow.key)
Panel.SelectNode("fav")
eq(Panel._view.by .. " " .. ui.cols.level.text:GetText(), "level Niveau", "Favoris sorted by Niveau, the cuirass in it")
PP.Settings.ToggleCraftersFavorite(cuirass.key)
eq(Panel._view.by .. " " .. ui.cols.level.text:GetText(), "skill Compétence",
    "  the cuirass gone: the redraw turns the column to Compétence")
eq(kept(), true, "  the list keeps its place")
PP.Settings.ToggleCraftersFavorite(cuirass.key)
eq(Panel._view.by, "level", "  the cuirass back: Niveau")
eq(kept(), true, "  its place kept again")
Panel.SortBy("level")
eq(kept(), false, "  the column's header clicked (the other direction): the top")
PP.Settings.ToggleCraftersFavorite(cuirass.key)
PP.Settings.ToggleCraftersFavorite(enchRow.key)
Panel.SelectNode("all")
Panel.SortBy("name")
RECIPES[5003].learn = nil
lib.rev = lib.rev + 1

-- The Enchantements' slots: from the client's table; one it doesn't place
-- is under Autres. Under them the names lose "Enchant".
local nodeIds = function()
    local out = {}
    for _, n in ipairs(Panel.Nodes()) do
        if n.id:sub(1, 4) == "ench" then out[#out + 1] = n.id .. "=" .. n.label end
    end
    return table.concat(out, ",")
end
Panel.SelectNode("all")
eq(nodeIds(), "ench=Enchantements", "Enchantements folded: no slot")
ui.nodes._nearest = {}
Panel.SelectNode("ench")
local nodesNow = Panel.Nodes()
eq(table.concat(ui.nodes._nearest, ","), #nodesNow .. "," .. (#nodesNow - 1),
    "  opened: the tree scrolls to its last slot, then to it")
eq(nodeIds(), "ench=Enchantements,ench:other=Autres", "  open: the slots it has, one the table doesn't place under Autres")
PP.CraftersSlots.SPELL[5003] = "bracers"
Panel.Redraw()
eq(nodeIds(), "ench=Enchantements,ench:bracers=Bracelets", "  one the table places: its slot")
Panel.SelectNode("ench:bracers")
_, rowsDrawn = WoW.drawList(ui.list)
eq(rowsDrawn[1] and rowsDrawn[1].el.row.key, "e5003", "  a slot lists its enchantments")
eq(#Live.Rows({ node = "ench:boots" }), 0, "  and only those")
local realName = Live.Name
Live.Name = function(row) return row.enchant and "Enchantement de bracelets - Rêve" or realName(row) end
Panel.Redraw()
_, rowsDrawn = WoW.drawList(ui.list)
eq(rowsDrawn[1].name:GetText(), "Rêve", "  under its slot: only what it does")
Panel.SelectNode("ench")
_, rowsDrawn = WoW.drawList(ui.list)
eq(rowsDrawn[1].name:GetText(), "Bracelets - Rêve", "  under Enchantements: its slot and what it does")
Panel.SelectNode("all")
check(Panel.RowLabel(Live.Catalogue().byKey.e5003) == "Enchantement de bracelets - Rêve", "  elsewhere: its whole name")
Panel.SelectNode("ench:bracers")
Live.Name = function(row) return row.enchant and "Enchantement sans tiret" or realName(row) end
eq(Panel.RowLabel(Live.Catalogue().byKey.e5003), "Enchantement sans tiret", "  a name without \" - \": whole")
PP.CraftersSlots.SPELL[5003] = nil
Live.Name = function(row) return row.enchant and "Enchantement mystère - Rêve" or realName(row) end
Panel.SelectNode("ench")
eq(Panel.RowLabel(Live.Catalogue().byKey.e5003), "Enchantement mystère - Rêve",
    "  one the table doesn't place: whole, no slot to say")
Live.Name = realName
Panel.SelectNode("all")
Panel.Select(Live.Catalogue().byKey.i7001)

-- A material the client doesn't hold yet: asked for, its id until it
-- comes, then its name (#82: "#4361").
WoW.items[7107] = { name = "Gemme tardive", class = 7, sub = 12, cold = true }
WoW.itemRequests = {}
Live.Detail = function() return { pack = true, recipes = { { spell = 5004, line = 164,
    reagents = { { item = 7107, need = 1, have = 0 } }, people = {}, counts = { online = 0, total = 0 }, alt = 0 } } } end
Panel.Select(Live.Catalogue().byKey.i7002)
local function matName()
    for _, f in ipairs(drawn_()) do if f.kind == "reagent" then return f.text:GetText() end end
end
eq(matName(), "Chargement…", "a material the client doesn't hold: Chargement… meanwhile")
local asked = false
for _, id in ipairs(WoW.itemRequests) do if id == 7107 then asked = true end end
check(asked, "  its name asked for")
WoW.answerItems()
WoW.advance(0.1)
eq(matName(), "Gemme tardive", "  then its name, the drawer redrawn")
-- Nobody online but a presence unknown: not said for sure (Codex on #82).
Live.Detail = function() return { pack = true, recipes = { { spell = 5004, line = 164, reagents = {},
    people = { { state = "unknown", chars = { { guid = "Player-4395-0DE00001", name = "Ivo Sarrazin" } },
                 skill = 100, skills = {} } }, counts = { online = 0, total = 1 }, alt = 0 } } } end
Panel.Select(Live.Catalogue().byKey.i7002)
local summaryText
for _, f in ipairs(drawn_()) do if f.kind == "summary" then summaryText = f.text:GetText() end end
eq(summaryText, "Personne en ligne confirmé", "a presence unknown: nobody confirmed online")
eq(Panel.SummaryText(0, 0, 0), "Personne en ligne", "  everyone known offline: nobody online")
Live.Detail = realDetail
Panel.Select(Live.Catalogue().byKey.i7001)

-- The page shown again: the events it keeps between shows are no refusal
-- (the client answers false to one registered again: in game, #82).
local realRegister = Live._test.events.RegisterEvent
Live._test.events.RegisterEvent = function(self, e)
    if self:IsEventRegistered(e) then return false end
    return realRegister(self, e)
end
local failuresBefore = #PP.eventFailures
Live.Hidden()
Live.Shown()
Live.Shown()
eq(#PP.eventFailures, failuresBefore, "the page shown again: no event reported refused")
Live._test.events.RegisterEvent = realRegister

-- The bags change with the page open: Sacs / Requis and the reagents filter follow.
local function reagentCount(item)
    for _, f in ipairs(drawn_()) do
        if f.kind == "reagent" and f.el.item == item then return f.count:GetText() end
    end
end
eq(reagentCount(7101), "|cff1eff002|r / 2", "the bags: enough")
-- Without the reagents filter, the bags redraw the drawer, not the list.
local redraws, realRedraw = 0, Panel.Redraw
Panel.Redraw = function(...) redraws = redraws + 1; return realRedraw(...) end
WoW.bags[7101] = 1
WoW.fire("BAG_UPDATE_DELAYED")
Panel.Redraw = realRedraw
eq(redraws, 0, "  no reagents filter: the list isn't redrawn")
eq(reagentCount(7101), "|cffffb8331|r / 2", "  the drawer's count follows: some, amber")
WoW.bags[7101] = 2
WoW.fire("BAG_UPDATE_DELAYED")
local fr2 = WoW.menuRoot()
ui.filters._menu(ui.filters, fr2)
fr2.items[6].select()
eq(names(), "Élixir tardif, Potion de vigueur", "  the reagents filter on")
WoW.bags[7101] = 1
WoW.fire("BAG_UPDATE_DELAYED")
eq(reagentCount(7101), "|cffffb8331|r / 2", "  one moved out of the bags: amber at once")
eq(names(), "Élixir tardif", "  and the filter drops what I can't make now")
WoW.bags[7101] = 2
WoW.fire("BAG_UPDATE_DELAYED")
fr2.items[6].select()

-- One recipe: its details in the header; the inset starts under the
-- header's lowest line.
local cuirass2 = Live.Catalogue().byKey.i7002
Panel.Select(cuirass2)
check(du.info:IsShown(), "one recipe: its details in the header")
eq(du.info:GetText(), "Apprise à 210 · entraîneur, butin", "  the skill it's learned at and where")
local shortTop = Panel.LayoutHeader()
local realHeight = du.name.GetStringHeight
du.name.GetStringHeight = function() return 36 end        -- a name on two lines
local longTop = Panel.LayoutHeader()
du.name.GetStringHeight = realHeight
check(longTop > shortTop, "  a name on two lines moves the details down (" .. shortTop .. " -> " .. longTop .. ")")
local _, _, _, _, insetY = du.inset:GetPoint(1)
eq(insetY, -longTop, "  the inset under it")
Panel.LayoutHeader()

-- The list: zeros dimmed, online green, crafters neutral; a favourite's star.
eq(Panel.CountText(0, true), "|cff8080800|r", "the list: a zero dimmed")
eq(Panel.CountText(2, true), "|cff1eff002|r", "  someone online, green")
eq(Panel.CountText(3, false), "3", "  the crafters, neutral")
eq(Panel.CountText(nil, true), "—", "  without the pack, a dash")
PP.Settings.ToggleCraftersFavorite(cuirass2.key)
local starred
_, rowsDrawn = WoW.drawList(ui.list)
for _, b in ipairs(rowsDrawn) do
    if b.el.row.key == cuirass2.key then starred = b.star:IsShown() end
end
check(starred, "  a favourite shows its star")
PP.Settings.ToggleCraftersFavorite(cuirass2.key)

-- The headers' tooltips, the date's.
ui.cols.online:GetScript("OnEnter")(ui.cols.online)
check(GameTooltip._lines[2]:find("joignables maintenant", 1, true), "a column's tooltip says what it counts")
Panel.PackTip(ui.packTip)
check(table.concat(GameTooltip._lines, " "):find("Battle.net", 1, true), "the date's tooltip: where the data comes from")
check(table.concat(GameTooltip._lines, " "):find("en direct", 1, true), "  and that presence is live")

-- A list box keeps whole rows.
local holder, box = CreateFrame("Frame"), CreateFrame("Frame")
holder:SetHeight(200)
Panel.Snap(box, holder, 32, 4, 24)
eq(box:GetHeight(), 144, "a list's box: whole rows (6 of 24 in 164)")
holder:SetHeight(300)
holder:GetScript("OnSizeChanged")(holder)
eq(box:GetHeight(), 264, "  again when its container's size changes")
Tab.Hide()
WoW.bags[7101] = 1
WoW.fire("BAG_UPDATE_DELAYED")
check(not Live._test.events:IsEventRegistered("BAG_UPDATE_DELAYED"), "  the page hidden: the bags no longer followed")
check(not Live._test.events:IsEventRegistered("SPELL_TEXT_UPDATE"), "  nor the descriptions (#112)")
WoW.bags[7101] = 2

-- The pack arriving after the page opened (the Armory switch turned on): its
-- 30-day timer armed then.
PP.Armory._test.reset()
PP.Settings.SetArmory(false)
WoW.pack = pack({ built = time() - PP.Armory.TTL + 5 })
WoW.tabUp(tab, "LeftButton", true)
local packs = 0
Live.OnChange(function(what) if what == "pack" then packs = packs + 1 end end)
PP.Settings.SetArmory(true)
check(Live.Counts(potion2) ~= nil, "the Armory switch on with the page open: the pack read")
local before = packs
WoW.advance(6)
eq(packs - before, 1, "  its timer redraws at the first refused second")
check(ui.pack:GetText():find("trop ancien", 1, true), "  the header says why: " .. ui.pack:GetText())

-- One timer per deadline, however often the page shows.
do
    local after, late = C_Timer.After, 0
    Live._test.reset()
    PP.Armory._test.reset()
    WoW.pack = pack({ built = time() - PP.Armory.TTL + 500 })
    C_Timer.After = function(s, fn)
        if s > 400 then late = late + 1 end
        return after(s, fn)
    end
    for _ = 1, 10 do
        Tab.Hide()
        WoW.tabUp(tab, "LeftButton", true)
    end
    eq(late, 1, "the page shown ten times: one timer for the pack's deadline")
    C_Timer.After = after
end

-- A pack read with the page never shown (a question in chat): freed at its
-- deadline, with no other access.
do
    Tab.Hide()
    Live._test.reset()
    PP.Armory._test.reset()
    WoW.pack = pack({ built = time() - PP.Armory.TTL + 5 })
    PP.Armory.Shown(Live._surface)
    local held = setmetatable({ Live.Index() }, { __mode = "v" })
    check(held[1] ~= nil, "the pack read, the page shut")
    WoW.advance(7)
    collectgarbage("collect")
    collectgarbage("collect")
    eq(held[1], nil, "  its index freed at the first refused second")
    PP.Armory._test.reset()
    WoW.pack = pack({ built = time() - 100 })
    WoW.tabUp(tab, "LeftButton", true)
end

-- The drawer shut: its rows hold nobody any more.
Panel.Select(potion2)
local shownRows = {}
for _, f in ipairs(Panel._used()) do shownRows[#shownRows + 1] = f end
check(#shownRows > 0, "the drawer drawn")
Tab.ShutDrawer()
local holding = 0
for _, f in ipairs(shownRows) do
    if f.el or (f.whisper and f.whisper.target) then holding = holding + 1 end
end
eq(holding .. "/" .. #Panel._used(), "0/0", "  shut: its rows released, with no person or name in them")
Panel.Select(potion2)
check(#Panel._used() == #shownRows, "  opened again: drawn again")
-- Sliding in, it is still on screen: its rows stay, whatever is redrawn.
WoW.tick(PP.Dock.SLIDE)
Tab.ShutDrawer(true)
check(Tab.Drawer():IsVisible() and not Tab.DrawerShown(), "  sliding shut")
Panel.Redraw()
eq(#Panel._used(), #shownRows, "  its rows kept through the slide")
WoW.tick(PP.Dock.SLIDE)
eq(#Panel._used(), 0, "  released at its end")

-- Another library revision: the same item, other recipes, its counts read again.
-- Nobody makes it now: nothing to share.
do
    Panel.Select(Live.Catalogue().byKey.i7001)
    check(Live.Counts(Live.Catalogue().byKey.i7001).total > 0 and Panel._du().share:IsShown(), "the potion, made by someone: Partager")
    local a, b, revision = RECIPES[5001], RECIPES[5002], lib.Revision
    RECIPES[5001], RECIPES[5002] = nil, nil
    RECIPES[5999] = { spell = 5999, line = 171, makes = 7001, reagents = {} }
    function lib:Revision() return 2 end
    eq(Live.Counts(Live.Catalogue().byKey.i7001).total, 0, "another revision, its recipe unknown to all: counted again")
    Panel.Redraw()
    check(not Panel._du().share:IsShown(), "  nobody makes it: no Partager")
    RECIPES[5001], RECIPES[5002], RECIPES[5999], lib.Revision = a, b, nil, function() return 3 end
    Panel.Redraw()
    check(revision ~= nil and Panel._du().share:IsShown(), "  back")
end

-- A row's tooltip builds the people online alone.
do
    local C, built = PP.Crafters, 0
    local real = C.People
    C.People = function(list, d) built = built + #list return real(list, d) end
    local row = Live.Catalogue().byKey.i7001
    local c, names = Live.Counts(row), Live.OnlineNames(row)
    C.People = real
    check(c.online > 0 and #names > 0 and #C.CraftersOf(row, (Live.Index())) > built,
        "the tooltip's names: " .. #names .. ", from " .. built .. " crafters, not all of them")
end

-- The kill switch: off is inert.
local _, listRows = WoW.drawList(ui.list)
Live.Counts(Live.Catalogue().byKey.i7001)
local heldIndex = setmetatable({ (Live.Index()) }, { __mode = "v" })
PP.Settings.SetCrafters(false)
local holders = 0
for _, b in ipairs(listRows) do if b.el then holders = holders + 1 end end
check(#listRows > 0 and holders == 0, "off: no list button holds a row")
collectgarbage("collect")
collectgarbage("collect")
eq(heldIndex[1], nil, "  the index, its counts and people let go")
eq(ui.list._dataProvider:GetSize() + ui.nodes._dataProvider:GetSize(), 0, "off: both lists emptied")
check(not tab:IsShown() and not page:IsShown() and not Tab.DrawerShown(), "off: the tab, the page and the drawer go")
check(not T.events:IsEventRegistered("TRADE_SKILL_SHOW"), "  no event")
check(not Live._test.events:IsEventRegistered("ITEM_DATA_LOAD_RESULT"), "  no name asked for")
eq(next(Live._test.described()), nil, "  the descriptions asked for forgotten (#112)")
eq(#Live.Rows({}), 0, "  nothing listed")
eq(Live.Catalogue(), nil, "  the catalogue released")
check(not wtListening(), "  WhatsTraining's callback unregistered (#193)")
fx.close()
fx.open(171)
WoW.advance(0)
check(not tab:IsShown(), "  the window's show brings nothing back")
check(not wtListening(), "  nor WhatsTraining's callback")
PP.Settings.SetCrafters(true)
WoW.advance(0)
check(tab:IsShown(), "on: the tab is back")
check(wtListening(), "  WhatsTraining's callback with it")

-- Outside Parse Partout: no tab.
WoW.guild.name = "Autre Guilde"
WoW.fire("PLAYER_GUILD_UPDATE")
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)
check(not tab:IsShown(), "outside Parse Partout: no tab")

-- The real library: every item placed somewhere.
Live.LIB = "LibForeverRecipes-1.0"
Live._test.reset()
local real = Live.Catalogue()
check(real and #real.rows > 1000, "the real library's catalogue: " .. (real and #real.rows or 0) .. " rows")
local unplaced = 0
for _, row in ipairs(real.rows) do
    if row.item and next(row.nodes) == nil then unplaced = unplaced + 1 end
end
eq(unplaced, 0, "  each item in a category (unknown ones under Miscellaneous)")

-- Its names: a batch asked for, the rest queued; the client then answers
-- the queued ones inside each request (cached items). Never nested: in game
-- that nested once per queued name, a C stack overflow (2026-12-05).
WoW.itemRequests, WoW.spellRequests, WoW.requestDepthMax = {}, {}, 0
Live.Shown()
Live.Rows({})
check(#Live._test.queue() > 100, "the real library's names: most queued (" .. #Live._test.queue() .. ")")
WoW.answerAtOnce = true
local answered, answerErr = pcall(WoW.answerItems)
WoW.answerAtOnce = nil
check(answered, "  answered inside the requests, no error: " .. tostring(answerErr))
eq(WoW.requestDepthMax, 1, "  each request returns before the next starts")
eq(Live.Waiting(), 0, "  every name answered")

done("test_crafters_ui")
