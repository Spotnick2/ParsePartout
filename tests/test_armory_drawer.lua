-- The Armory sheet's drawer (#134, ArmoryDrawer.lua): a row's click opens the
-- character it shows, the same click closes it, another switches; the
-- chevron folds; the equipment by section, items loading, the two-hander
-- holding the off-hand, the item link; the talent groups and trees and their
-- summary; one drawer at a time with Équipes; closed with the panel, the
-- switches, the member leaving or the pack expiring. Every name, id, item and
-- tree is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

CLASS_ICON_TCOORDS = { WARRIOR = { 0, 0.25, 0, 0.25 }, PRIEST = { 0.5, 0.75, 0.25, 0.5 } }
RAID_CLASS_COLORS = { WARRIOR = { colorStr = "ffc69b6d" }, PRIEST = { colorStr = "ffffffff" } }
-- The client's class names (Blizzard_FrameXMLBase/Constants.lua): the demo's header.
LOCALIZED_CLASS_NAMES_MALE = { PRIEST = "Prêtre", WARRIOR = "Guerrier" }

local function guidOf(id) return string.format("Player-4395-%08X", id) end
local function member(name, id, extra)
    local m = { name = name, rank = 4, level = 60, class = "PRIEST", className = "Prêtre", zone = "Orgrimmar",
                note = "Parse Orange", online = true, guid = guidOf(id) }
    for k, v in pairs(extra or {}) do m[k] = v end
    return m
end
WoW.guild = {
    name = "Parse Partout", myRank = 5,
    ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member", "Initiate" },
    members = {
        member("Lune Verger", 900001, { race = 8 }),
        member("Lune Cendre", 900002, { rank = 5, note = "Main: Lune Verger", online = false, class = "WARRIOR",
                                        className = "Guerrier", level = 42 }),
        member("Oscar Pin", 900003, { class = "WARRIOR", className = "Guerrier" }),
        member("Sol Ravin", 900004),
        member("Tom Sureau", 900005),
        member("Rémi Saule", 900006, { online = false }),
        member("Rémi Noisetier", 900007, { rank = 5, note = "Main: Rémi Saule" }),
    },
}

-- Items and spells: the chest and a talent not loaded yet.
WoW.items[11001] = { name = "Heaume inventé", quality = 3, equip = "INVTYPE_HEAD", class = 4, sub = 1 }
WoW.items[11003] = { name = "Robe inventée", quality = 4, equip = "INVTYPE_ROBE", class = 4, sub = 1, cold = true }
WoW.items[11004] = { name = "Grand bâton", quality = 2, equip = "INVTYPE_2HWEAPON", class = 2, sub = 10 }
WoW.items[11005] = { name = "Épée courte", quality = 1, equip = "INVTYPE_WEAPON", class = 2, sub = 7 }
WoW.items[11006] = { name = "Anneau inventé", quality = 3, equip = "INVTYPE_FINGER", class = 4, sub = 0, cold = true }
WoW.spells[7000] = { name = "Talent A" }
WoW.spells[7001] = { name = "Talent B", cold = true }
WoW.spells[7010] = { name = "Talent S" }
WoW.spells[7020] = { name = "Talent O" }

local function gear(slots)
    local parts = {}
    for i = 1, 17 do parts[i] = slots[i] or "" end
    return table.concat(parts, ";")
end
local DAY = 86400
local BUILT = WoW.epoch - 3 * DAY
local DEFS = { rev = 1, build = "test", classes = { [5] = {
    { group = 1, skill = 613, icon = 1, name = "Discipline", nameFr = "Discipline",
      nodes = { [1000] = { 1, 2, 3, 6000, 7000 }, [1001] = { 2, 2, 2, 6001, 7001 }, [1002] = { 1, 1, 5, 6002, 7002 } },
      edges = { { 1000, 1001, 2 } } },
    { group = 2, skill = 56, icon = 2, name = "Holy", nameFr = "Sacré",
      nodes = { [1010] = { 1, 1, 5, 6010, 7010 } }, edges = {} },
    { group = 3, skill = 78, icon = 3, name = "Shadow Magic", nameFr = "Magie de l'ombre",
      nodes = { [1020] = { 1, 1, 1, 6020, 7020 } }, edges = {} },
}, [1] = {
    { group = 4, skill = 26, icon = 4, name = "Arms", nameFr = "Armes", nodes = { [2000] = { 1, 1, 5, 6100, 7100 } }, edges = {} },
    { group = 5, skill = 256, icon = 5, name = "Fury", nameFr = "Fureur", nodes = { [2010] = { 1, 2, 5, 6110, 7110 } }, edges = {} },
    { group = 6, skill = 257, icon = 6, name = "Protection", nameFr = "Protection",
      nodes = { [2020] = { 1, 1, 1, 6120, 7120 } }, edges = {} },
} } }

-- The client's talent tooltips (C_TooltipInfo.GetTraitEntry): a name line,
-- then the text at the rank once loaded, else a blank and "Passif" (measured,
-- docs/FOREVER-PROBE.md F3).
WoW.traitText = {}
C_TooltipInfo = rawget(_G, "C_TooltipInfo") or {}
function C_TooltipInfo.GetTraitEntry(entry, rank)
    local t = WoW.traitText[entry .. ":" .. tostring(rank)]
    if not t then return { lines = { { leftText = "" }, { leftText = "Passif" } } } end
    return { lines = { { leftText = "Le nom" }, { leftText = t, leftColor = { r = 1, g = 0.82, b = 0 } } } }
end
WoW.pack = { format = 1, built = BUILT, guild = 212003, talents = DEFS, chars = {
    [900001] = { a = 1, g = gear({ [1] = "11001:254", [5] = "11003:0:13093", [11] = "11006:0", [15] = "11004:0" }),
                 t = "1;5,0,1,1000,3,1001,2,1020,1;0,4,0,1010,4", ug = BUILT - DAY, ut = BUILT - 2 * DAY },
    [900002] = { g = gear({ [12] = "11006:0:13094", [15] = "11005:0" }), ug = BUILT, t = "1;0,5,0,2010,5" },
    [900004] = { t = "1;x,9,0,0", ut = BUILT },
    [900005] = { g = gear({}), t = "2;0,0,0;0,0,3", ug = BUILT - DAY, ut = BUILT - DAY },
    [900006] = { t = "1;x,3,0,0;0,0,0" },
    [900007] = { t = "1;0,0,0" },
} }

WoW.addonVersion = "0.2.0"
local PP = loadAddon()
local A, Dr, D = PP.Annuaire, PP.ArmoryDrawer, PP.Drawers
local T = Dr._test
local function click(w, button) w._scripts.OnClick(w, button or "LeftButton") end

check(not Dr.On(), "no pack read yet: the sheet is off, rows fold as before")
PP.Window.Show()
local panel = A.Panel()
check(panel:IsVisible() and PP.Armory.Data() ~= nil, "the Annuaire shows and reads the pack")
check(Dr.On(), "  the sheet is on")
-- A pack without the sheet (the daily one while its `sheet` is off): off.
check(not Dr.HasSheet({ format = 1, chars = { [1] = { p = {} }, [2] = { a = 1 } } }), "a pack without the sheet: off")
check(Dr.HasSheet({ format = 1, chars = { [1] = { a = 1 }, [2] = { g = "x" } } }), "  one character's equipment: on")
check(Dr.HasSheet({ format = 1, chars = { [1] = { t = "1;0,0,0" } } }), "  one's talents: on")
check(Dr.HasSheet({ format = 1, chars = {}, talents = {} }), "  the trees: on")
check(not Dr.HasSheet(nil), "  no pack: off")
local realData = PP.Armory.Data
local bare = { format = 1, built = BUILT, guild = 212003, chars = { [900001] = { a = 1 } } }
PP.Armory.Data = function() return bare end
check(not Dr.On(), "the pack read without the sheet: the sheet is off")
PP.Armory.Data = realData

local function rows()
    local _, list = WoW.drawList(panel.box, panel)
    return list or {}
end
local function rowOf(name)
    for _, r in ipairs(rows()) do
        if r.el.kind ~= "header" and r.name:GetText():find(name, 1, true) then return r end
    end
end
for _, r in ipairs(rows()) do
    if r.el.kind == "header" and r.el.key == "orange" and not r.el.open then click(r) end
end

--------------------------------------------------------------------------------
-- The row and the chevron
--------------------------------------------------------------------------------
local lune = rowOf("Lune Verger")
check(lune and lune.chevron:IsShown() and lune.fold:IsShown(), "a person with an offline alt: the chevron is a button")
check(not rowOf("Oscar Pin").fold:IsShown(), "  none without alts")
click(lune)
check(Dr.IsShown(), "a row's click opens the sheet")
check(rowOf("Lune Cendre") == nil, "  and folds nothing")
eq(Dr.Selected().guid, guidOf(900001), "  on the character the row shows")
lune = rowOf("Lune Verger")
check(lune.select:IsShown(), "  its row selected")
check(not rowOf("Oscar Pin").select:IsShown(), "  no other")
local dock = T.dock()
local p = dock.panel
check(p.name:GetText():find("Lune Verger", 1, true), "the header: the name")
WoW.menus = {}
click(p.head, "RightButton")
eq(WoW.menus[1] and WoW.menus[1].data.name, A.Target(lune.el).name, "  right-click it: the menu the row opens")
eq(p.title:GetText(), "Armurerie", "the title bar: Armurerie")
eq(p.info:GetText(), "Niveau 60 Troll Prêtre", "  its level, race and class")
eq(p.guild:GetText(), "|cffa0a0a0Raider|r · " .. A.TeamText("orange"), "  then its rank, muted, and team")
eq(p.scroll.ScrollBar._hideIfUnscrollable, true, "the list's scroll bar, shown when it runs past")
eq(p.portrait._file, "Interface\\AddOns\\ParsePartout_Armory\\Portraits\\64\\900001.tga", "  the pack's portrait")
eq(dock.clip:GetParent(), PP.Window._test.frame(), "it hangs from the window")
eq(Dr.Side(), "right", "  on the right")
eq(dock.X(), -Dr.WIDTH, "  from behind the window")
WoW.tick(PP.Dock.SLIDE)
eq(dock.X(), 0, "it slides out")

--------------------------------------------------------------------------------
-- The equipment
--------------------------------------------------------------------------------
local function itemRows()
    local out = {}
    for _, r in ipairs(T.rows()) do if r:IsShown() then out[#out + 1] = r end end
    return out
end
local function itemRow(slotText, nth)
    local seen = 0
    for _, r in ipairs(itemRows()) do
        if r.slot:GetText() == slotText then
            seen = seen + 1
            if seen == (nth or 1) then return r end
        end
    end
end
eq(#itemRows(), 17, "a row per slot")
local head = itemRow("Tête")
eq(head.name:GetText(), "Heaume inventé", "the head's item, named by the client")
eq(head.enchant:GetText(), "+", "  enchanted")
local r, g, b = head.name:GetTextColor()
check(math.abs(r) < 0.01 and math.abs(b - 0.87) < 0.01, "  in its quality's colour")
local chest = itemRow("Torse")
eq(chest.name:GetText(), "Chargement…", "an item not loaded: loading")
eq(chest.enchant:GetText(), "", "  no enchant")
eq(itemRow("Main gauche").name:GetText(), "Arme à deux mains", "the off-hand held by the two-hander")
eq(itemRow("Cou").name:GetText(), "Vide", "an empty slot")
check(not itemRow("Cou").icon:IsShown(), "  no icon")
WoW.answerItems()
eq(chest.name:GetText(), "Chargement…", "the answer redraws on the next frame, not inside it")
WoW.advance(0)
eq(itemRow("Torse").name:GetText(), "Robe inventée", "  then the name")
local sections = {}
for _, fs in ipairs({ p.list:GetRegions() }) do
    if fs.GetText and fs:IsShown() and fs:GetText() then sections[fs:GetText()] = true end
end
check(sections["Armure"] and sections["Accessoires"] and sections["Armes"], "three sections")

-- The item tooltip and link.
local robe = itemRow("Torse")
robe._scripts.OnEnter(robe)
eq(GameTooltip._link, "item:11003::::::::::::1:13093", "the tooltip: the item string, its suffix")
check(Dr.OwnsTooltip(), "  the drawer's")
robe._scripts.OnLeave(robe)
click(robe)
eq(WoW.modifiedClicks[1], "|cffffffff|Hitem:11003::::::::::::1:13093|h[Robe inventée]|h|r", "a click hands its full link on")
WoW.modifiedClicks = {}
click(itemRow("Cou"))
eq(#WoW.modifiedClicks, 0, "  an empty slot hands nothing")

--------------------------------------------------------------------------------
-- The talents
--------------------------------------------------------------------------------
local trees = T.trees()
check(p.groups[1]:IsShown() and p.groups[2]:IsShown(), "two groups: the switch")
eq(p.groups[1].label:GetText(), "1 · Discipline", "  each named after its leading tree")
eq(p.groups[2].label:GetText(), "2 · Sacré", "  the other's")
check(p.groups[1].check:IsShown() and not p.groups[2].check:IsShown(), "  the active one checked")
check(p.groups[1].marked and not p.groups[2].marked, "  the one shown edged in gold")
eq(p.groups[1].edge._color[2], 0.82, "  gold")
p.groups[1]._scripts.OnEnter(p.groups[1])
eq(GameTooltip._lines[1], "La spécialisation active", "  the active one's tooltip")
p.groups[1]._scripts.OnLeave(p.groups[1])
eq(Dr.Group(), 1, "the active group shown")
eq(trees[1].name:GetText(), "Discipline", "the trees, in French")
eq(trees[2].name:GetText(), "Sacré", "  Sacré")
eq(trees[3].name:GetText(), "Magie de l'ombre", "  Magie de l'ombre")
eq(trees[1].points:GetText(), "5", "  their points")
eq(trees[2].points:GetText(), "0", "  0")
check(trees[2].icon._desaturated, "  an empty tree greyed")
trees[1]._scripts.OnEnter(trees[1])
local lines = GameTooltip._lines
eq(lines[1], "Discipline", "the summary: the tree")
eq(lines[2], "5 points", "  its points")
eq(lines[3], "Talent A\t3/3", "  the learned talents in tier/column order")
eq(lines[4], "Chargement…\t2/2", "  a spell not loaded: loading")
eq(lines[5], "Cliquer pour voir l'arbre", "  then the hint")
eq(#lines, 5, "  the unlearned left out")
WoW.answerItems()
WoW.advance(0)
eq(GameTooltip._lines[4], "Talent B\t2/2", "  then its name, under the pointer")
trees[1]._scripts.OnLeave(trees[1])
click(p.groups[2])
eq(Dr.Group(), 2, "the other group")
check(p.groups[2].marked and not p.groups[1].marked, "  edged in gold now")
check(p.groups[1].check:IsShown(), "  the active one still checked")
eq(trees[2].points:GetText(), "4", "  its points")
trees[3]._scripts.OnEnter(trees[3])
eq(GameTooltip._lines[3], "Aucun talent appris.", "  a tree with none learned says so")
trees[3]._scripts.OnLeave(trees[3])
check(p.date:GetText():find("Équipement : il y a 4 j", 1, true) and p.date:GetText():find("Talents : il y a 5 j", 1, true),
      "the dates: equipment and talents apart when they differ")
p.dates._scripts.OnEnter(p.dates)
eq(GameTooltip._lines[1], "Équipement : il y a 4 j", "  each on hover")
eq(GameTooltip._lines[2], "Talents : il y a 5 j", "  both")
p.dates._scripts.OnLeave(p.dates)

--------------------------------------------------------------------------------
-- Switching, the alt, closing
--------------------------------------------------------------------------------
click(rowOf("Sol Ravin"))
eq(Dr.Selected().guid, guidOf(900004), "another row switches")
eq(Dr.Group(), 1, "  its active group")
check(not rowOf("Lune Verger").select:IsShown() and rowOf("Sol Ravin").select:IsShown(), "  the selection moves")
eq(p.empty:GetText(), "Pas d'équipement dans l'Armurerie pour ce personnage.", "no equipment: said")
check(p.empty:IsShown() and #itemRows() == 0, "  no rows")
eq(p.talentNote:GetText(), "Détail indisponible : les points seulement.", "totals only: said")
check(not p.groups[1]:IsShown(), "  one group: no switch")
eq(trees[1].points:GetText(), "9", "  the points still")

click(rowOf("Tom Sureau"))
eq(#itemRows(), 17, "nothing equipped: every slot empty")
eq(Dr.Group(), 2, "the second group active: shown")
check(p.groups[2].check:IsShown() and not p.groups[1].check:IsShown(), "  checked")
check(p.groups[2].marked, "  and shown")
eq(p.groups[1].label:GetText(), "Spé 1", "  a group without points: no tree to name it")
eq(p.groups[2].label:GetText(), "2 · Magie de l'ombre", "  the other named")
eq(p.date:GetText(), "Mis à jour il y a 4 j", "the same age: said once")
click(p.groups[1])
eq(itemRow("Main droite").name:GetText(), "Vide", "  the main hand empty")
eq(itemRow("Main gauche").name:GetText(), "Vide", "  the off-hand empty, not held")
eq(trees[1].points:GetText(), "0", "0 points: the trees, at 0")

local remi = rowOf("Rémi Saule")
check(remi and remi.el.active ~= nil, "a main played through an online alt")
click(remi)
eq(Dr.Selected().guid, guidOf(900006), "  the row inspects the main it shows, not the alt")
check(p.groups[1]:IsShown() and not p.talentNote:IsShown(), "two groups, one the points only: the switch, no note under it")
eq(Dr.GuildLine({ rank = "Officier" }, { person = { leads = "orange", team = "gris" } }),
   "|cffa0a0a0Officier|r · " .. A.TeamText("orange"), "a leader's line: the team they lead")
eq(Dr.GuildLine({}, { kind = "char" }), "", "  no rank nor team: nothing")
-- The rows under the header: none left empty.
click(rowOf("Lune Verger"))
local twoGroups = p.bodyTop
eq(p.groups[1]._points[1][5], -(30 + 2 + 14 + 3 + 14 + 2 + 14 + 8), "the groups right under the header's three lines")
local tw = 0
for _, b in ipairs(T.trees()) do tw = tw + b:GetWidth() end
eq(tw + 8, Dr.WIDTH - 28, "the tree buttons share the row")
check(T.trees()[3]:GetWidth() > T.trees()[1]:GetWidth(), "  by their names' widths: the long one wider")
eq(T.trees()[2]._points[1][4], 14 + T.trees()[1]:GetWidth() + 4, "  side by side")
click(rowOf("Lune Verger").fold)
click(rowOf("Lune Cendre"))
check(not p.groups[1]:IsShown(), "one group: no groups' row")
eq(p.bodyTop, twoGroups - 28, "  and no gap for it")
local short = {}
for i, b in ipairs(T.trees()) do short[i] = b:GetWidth() end
eq(short[1] + short[2] + short[3] + 8, Dr.WIDTH - 28, "short names: the room left shared out")
local tb = T.trees()
eq(short[3] - short[1], tb[3].name:GetUnboundedStringWidth() - tb[1].name:GetUnboundedStringWidth(), "  each keeps its name's width")
p.info:SetText(string.rep("x", 60))
Dr.Layout(p)
eq(p.bodyTop, twoGroups - 28 + 14, "a long race and class wraps: what is under it moves down")
eq(p.bodyTop, -T.trees()[1]._points[1][5] + 36 + 6, "  the body right under the tree buttons")
p.info:SetText("x")
p.guild:SetText("")
Dr.Layout(p)
eq(T.trees()[1]._points[1][5], -(30 + 48 + 8), "a short header: the rows under the portrait")
click(rowOf("Sol Ravin"))
check(p.talentNote:IsShown(), "the points only: its note")
eq(T.trees()[1]._points[1][5], p.talentNote._points[1][5] - 16, "  the trees under it")
click(rowOf("Lune Verger").fold)
eq(Dr.InfoLine({ level = 12 }), "Niveau 12", "  no race nor class: the level alone")

click(rowOf("Oscar Pin"))
check(p.empty:IsShown(), "a character the pack doesn't have: no equipment")
eq(p.talentNote:GetText(), "Pas de talents dans l'Armurerie.", "  nor talents")
check(not trees[1]:IsShown(), "  no tree")

click(rowOf("Lune Verger").fold)
local alt = rowOf("Lune Cendre")
check(alt and alt.el.kind == "alt", "the chevron unfolds the alts")
check(Dr.Selected().guid == guidOf(900003), "  without touching the sheet")
click(alt)
eq(Dr.Selected().guid, guidOf(900002), "an alt's row inspects the alt")
eq(itemRow("Main droite").name:GetText(), "Épée courte", "  its equipment")
eq(itemRow("Main gauche").name:GetText(), "Vide", "  a one-hander leaves the off-hand empty")
eq(itemRow("Doigt", 2).name:GetText(), "Anneau inventé", "  its ring (loaded for the main's)")
check(not rowOf("Lune Verger").select:IsShown(), "  the main's row isn't selected")
eq(p.portrait._file, A.ART.classes, "no portrait in the pack: the class icon")

local cendre = rowOf("Lune Cendre")
click(cendre)
WoW.tick(PP.Dock.SLIDE)
WoW.advance(1)
check(not Dr.IsShown(), "the same row closes it")
eq(Dr.Selected(), nil, "  nothing selected")
check(not cendre.select:IsShown(), "  the row unmarked, the list not redrawn")

-- One drawer at a time.
click(rowOf("Lune Verger"))
click(panel.teams)
check(not Dr.IsShown(), "Équipes closes the sheet")
eq(D.Current(), "teams", "  and opens")
click(rowOf("Lune Verger"))
check(Dr.IsShown() and D.Current() == nil, "the sheet closes Équipes at once")
click(panel.teams)
click(panel.teams)
check(D._test.clip():IsShown(), "Équipes sliding in")
click(rowOf("Lune Verger"))
check(Dr.IsShown() and not D._test.clip():IsShown(), "  the sheet finishes that slide at once")
click(rowOf("Lune Verger"))
WoW.tick(PP.Dock.SLIDE)

-- A load left behind: the same ring on two characters, the drawer switched,
-- then closed before the answer. Nothing redraws, nothing is asked again.
WoW.items[11006].cold = true
click(rowOf("Lune Cendre"))
check(T.pendingItems()[11006] == true, "a ring loading")
click(rowOf("Lune Verger"))
eq(#WoW.itemRequests, 1, "  the same ring on another: asked once")
click(rowOf("Lune Verger"))
WoW.tick(PP.Dock.SLIDE)
WoW.advance(1)
local draws = 0
local realDraw = Dr.Draw
Dr.Draw = function(...) draws = draws + 1; return realDraw(...) end
WoW.answerItems()
WoW.advance(0)
eq(draws, 0, "  closed before the answer: no redraw")
eq(next(T.pendingItems()), nil, "  nothing pending")
Dr.Draw = realDraw

-- A redraw queued for one character, the sheet switched before the frame:
-- the stale one is dropped.
WoW.items[11003].cold = true
click(rowOf("Lune Verger"))
WoW.answerItems()
draws = 0
Dr.Draw = function(...) draws = draws + 1; return realDraw(...) end
click(rowOf("Tom Sureau"))
eq(draws, 1, "switched: drawn once")
WoW.advance(0)
eq(draws, 1, "  the redraw queued for the other one dropped")
Dr.Draw = realDraw
click(rowOf("Tom Sureau"))
WoW.tick(PP.Dock.SLIDE)
WoW.advance(1)

--------------------------------------------------------------------------------
-- English
--------------------------------------------------------------------------------
click(rowOf("Lune Verger"))
click(p.groups[2])
PP.Settings.SetLanguage("en")
eq(trees[2].name:GetText(), "Holy", "the language changed: the open sheet follows")
eq(Dr.Group(), 2, "  on the same group")
eq(itemRow("Tête") and itemRow("Tête").slot:GetText(), nil, "  no French slot")
eq(itemRow("Head").name:GetText(), "Heaume inventé", "  the slots in English")
eq(p.groups[2].label:GetText(), "2 · Holy", "  the group named in English")
eq(p.title:GetText(), "Armory", "  the title")
check(p.date:GetText():find("Equipment: 4 d ago", 1, true), "  the dates")
click(rowOf("Lune Verger"))
WoW.tick(PP.Dock.SLIDE)
WoW.advance(1)
PP.Settings.SetLanguage("fr")

--------------------------------------------------------------------------------
-- The tree view (PR E)
--------------------------------------------------------------------------------
click(rowOf("Lune Verger"))
eq(Dr.View(), "gear", "opened: the equipment")
click(trees[1])
local shown, index = Dr.View()
eq(shown, "tree", "a tree button: its tree in the body")
eq(index, 1, "  the first")
check(p.treeArea:IsShown() and not p.scroll:IsShown(), "  in place of the list")
check(p.back:IsShown(), "  with the way back")
eq(p.back:GetText(), "« Équipement", "  « Équipement")
check(trees[1].marked and not trees[2].marked, "  its button edged in gold")
trees[1]._scripts.OnEnter(trees[1])
check(GameTooltip._lines[#GameTooltip._lines] ~= "Cliquer pour voir l'arbre", "  its tooltip without the hint")
trees[1]._scripts.OnLeave(trees[1])
local tv = T.view()
local full = tv:Button(1000)
check(full and tv:Button(1001) and tv:Button(1002), "the talents drawn")
WoW.traitText["6000:3"] = "Augmente les dégâts de vos sorts de 30 % pendant 10 s."
full._scripts.OnEnter(full)
eq(GameTooltip._lines[1], "Talent A", "a talent's tooltip: its name")
eq(GameTooltip._lines[2], "Rang 3/3", "  its rank")
eq(GameTooltip._lines[3], WoW.traitText["6000:3"], "  the client's text at that rank")
eq(#GameTooltip._lines, 3, "  without the name's line again")
check(Dr.OwnsTooltip(), "  the drawer's")
local unlearned = tv:Button(1002)
WoW.traitText["6002:1"] = "Augmente votre Intelligence de 2 % par rang appris."
unlearned._scripts.OnEnter(unlearned)
eq(GameTooltip._lines[2], "Rang 0/5", "an unlearned talent: rank 0")
eq(GameTooltip._lines[3], WoW.traitText["6002:1"], "  described at rank 1")
local partial = tv:Button(1001)
WoW.spells[7001].cold = nil
partial._scripts.OnEnter(partial)
eq(#GameTooltip._lines, 2, "the text not loaded: the name and rank alone")
eq(GameTooltip._lines[2], "Rang 2/2", "  its rank")
WoW.traitText["6001:2"] = "Réduit le temps d'incantation de vos soins de 0,5 s."
WoW.fire("SPELL_TEXT_UPDATE", 7001)
eq(#GameTooltip._lines, 2, "  the text arrives: not redrawn inside the event")
WoW.advance(0)
eq(GameTooltip._lines[3], WoW.traitText["6001:2"], "  then the tooltip has it")
WoW.traitText["6001:2"] = nil
partial._scripts.OnEnter(partial)
full._scripts.OnEnter(full)
WoW.traitText["6001:2"] = "Réduit le temps d'incantation de vos soins de 0,5 s."
WoW.fire("SPELL_TEXT_UPDATE", 7001)
WoW.advance(0)
eq(GameTooltip._lines[1], "Talent A", "  the pointer moved on: the other tooltip left alone")
full._scripts.OnLeave(full)
WoW.traitText["6001:2"] = nil
partial._scripts.OnEnter(partial)
trees[2]._scripts.OnEnter(trees[2])
WoW.traitText["6001:2"] = "Réduit le temps d'incantation de vos soins de 0,5 s."
WoW.fire("SPELL_TEXT_UPDATE", 7001)
WoW.advance(0)
eq(GameTooltip._lines[1], "Sacré", "  moved to a tree button: its tooltip left alone")
trees[2]._scripts.OnLeave(trees[2])

click(p.groups[2])
eq(select(2, Dr.View()), 1, "the other group: the same tree")
eq(tv:Button(1000).rank:GetText(), "0/3", "  its ranks")
click(trees[2])
eq(select(2, Dr.View()), 2, "another tree")
eq(tv:Button(1010).rank:GetText(), "4/5", "  drawn")
click(p.groups[1])

-- Switching while a tree shows.
click(rowOf("Tom Sureau"))
shown, index = Dr.View()
check(shown == "tree" and index == 2, "the same class: the same tree (not his primary, the third)")
click(rowOf("Lune Cendre"))
shown, index = Dr.View()
check(shown == "tree" and index == 2, "another class: its primary tree")
eq(trees[2].name:GetText(), "Fureur", "  hers")
check(tv:Button(2010) and not tv:Button(1010), "  her talents")
click(rowOf("Sol Ravin"))
eq(Dr.View(), "gear", "no tree to draw (the points only): the equipment")
click(trees[1])
eq(Dr.View(), "gear", "  a tree button does nothing then")
click(rowOf("Lune Verger"))
eq(Dr.View(), "gear", "  and it stays the equipment")
click(trees[3])
click(p.back)
eq(Dr.View(), "gear", "« Équipement: back to the list")
check(not trees[3].marked, "  no tree button edged")
check(p.scroll:IsShown() and not p.treeArea:IsShown(), "  the list again")
click(trees[3])
click(rowOf("Lune Verger"))
WoW.tick(PP.Dock.SLIDE)
WoW.advance(1)
click(rowOf("Lune Verger"))
eq(Dr.View(), "gear", "reopened: the equipment")
click(rowOf("Lune Verger"))
WoW.tick(PP.Dock.SLIDE)
WoW.advance(1)

--------------------------------------------------------------------------------
-- What closes it
--------------------------------------------------------------------------------
click(rowOf("Lune Verger"))
PP.Window.Hide()
check(not Dr.IsShown(), "the panel hiding closes it")
PP.Window.Show()
panel = A.Panel()

click(rowOf("Lune Verger"))
PP.Settings.SetArmorySheet(false)
check(not Dr.IsShown() and not Dr.On(), "its switch off closes it")
eq(ParsePartoutDB.armorySheet, false, "  saved")
check(not rowOf("Lune Verger").fold:IsShown(), "  the chevron a plain arrow again")
check(rowOf("Lune Cendre") ~= nil, "  (the alt still unfolded)")
click(rowOf("Lune Verger"))
check(rowOf("Lune Cendre") == nil and not Dr.IsShown(), "  the row's click folds, as before")
click(rowOf("Lune Verger"))
PP.Settings.SetArmorySheet(true)
eq(rawget(ParsePartoutDB, "armorySheet"), nil, "on again: the default isn't saved")

click(rowOf("Lune Verger"))
PP.Settings.SetArmory(false)
check(not Dr.IsShown() and not Dr.On(), "the Armory's switch off closes it")
PP.Settings.SetArmory(true)

-- A read that learns the race, the view kept.
click(rowOf("Tom Sureau"))
Dr.ShowTree(1)
eq(p.info:GetText(), "Niveau 60 Prêtre", "no race in the club yet: level and class")
WoW.guild.members[5].race = 8
WoW.guild.members[5].rank = 2
WoW.guild.members[5].note = "Parse Bleu"
WoW.advance(PP.Roster.CLUB_GAP)         -- the club's next scan (#93)
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)
eq(p.info:GetText(), "Niveau 60 Troll Prêtre", "a read that learns it: the open header shows it")
eq(p.guild:GetText(), "|cffa0a0a0Officier|r · " .. A.TeamText("bleu"), "  and the rank and team it learned")
eq(select(1, Dr.View()), "tree", "  the tree still shown")
WoW.guild.members[5].race, WoW.guild.members[5].rank, WoW.guild.members[5].note = nil, 4, "Parse Orange"
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)
click(rowOf("Lune Cendre"))
WoW.guild.members[2].level = 43
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)
eq(p.info:GetText(), "Niveau 43 Guerrier", "an alt's level learned: its header too")
eq(Dr.Selected().key, "alt:" .. guidOf(900002), "  still its alt row's selection")
check(Dr.IsSelected(rowOf("Lune Cendre").el), "  the row still marked")
click(rowOf("Lune Cendre"))
WoW.tick(PP.Dock.SLIDE)
check(not Dr.IsShown(), "  and the same row closes it")
click(rowOf("Lune Cendre"))
WoW.guild.members[2].level = 42
-- The client's ScrollBox inits its rows inside the Annuaire's refresh, the
-- roster listener before the drawer's: the rows it drew are the ones seen.
local drawn
local realRefresh = A.Refresh
A.Refresh = function(...)
    realRefresh(...)
    drawn = rows()
end
local function drawnRow(name)
    for _, r in ipairs(drawn) do
        if r.el.kind ~= "header" and r.name:GetText():find(name, 1, true) then return r end
    end
end
local cendre2 = WoW.guild.members[2]
cendre2.note, cendre2.rank, cendre2.online = "Parse Orange", 4, true
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)
eq(Dr.Selected().key, "person:" .. guidOf(900002), "an alt become its own person: its person row")
check(drawnRow("Lune Cendre").select:IsShown(), "  that row marked at once, the list drawn before")
cendre2.note, cendre2.rank, cendre2.online = "Main: Lune Verger", 5, false
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)
check(drawnRow("Lune Cendre").select:IsShown(), "  and back as an alt, its alt row marked")
A.Refresh = realRefresh
PP.Settings.SetShowMains(false)
click(rowOf("Lune Cendre"))
eq(Dr.Selected().key, "char:" .. guidOf(900002), "the flat list: a char row")
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)
check(Dr.IsSelected(rowOf("Lune Cendre").el), "  still marked after a read")
click(rowOf("Lune Cendre"))
WoW.tick(PP.Dock.SLIDE)
check(not Dr.IsShown(), "  and the same row closes it")
PP.Settings.SetShowMains(true)
click(rowOf("Sol Ravin"))
WoW.guild.members[4].note = "Main: Tom Sureau"
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)
eq(Dr.Selected().key, "alt:" .. guidOf(900004), "a main become an alt: its alt row, never the new main's")
WoW.guild.members[4].note = "Parse Orange"
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)

click(rowOf("Sol Ravin"))
table.remove(WoW.guild.members, 4)
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.tick(PP.Dock.SLIDE)
WoW.advance(1)
check(not Dr.IsShown(), "the inspected member leaving closes it")

WoW.pack.built = WoW.epoch - PP.Armory.TTL + 10      -- expiring in 10 s
-- One timer for that second, however many characters are looked at.
local after, late = C_Timer.After, 0
C_Timer.After = function(s, fn)
    if s > 5 then late = late + 1 end
    return after(s, fn)
end
for _ = 1, 20 do
    click(rowOf("Lune Verger"))
    click(rowOf("Tom Sureau"))
end
eq(late, 1, "twenty switches: one timer for the pack's deadline")
C_Timer.After = after
click(rowOf("Lune Verger"))
check(Dr.IsShown(), "open again")
WoW.advance(12)
check(not Dr.IsShown(), "the pack expiring closes it")
check(not Dr.On(), "  and the rows fold again")

--------------------------------------------------------------------------------
-- In the guild window: the side tabs riding the drawer's outer edge
--------------------------------------------------------------------------------
WoW.pack.built = BUILT
PP.Window.Hide()
local cf = newCommunitiesFrame()
WoW.fire("ADDON_LOADED", "Blizzard_Communities")
cf:UpdateCommunitiesTabs()
WoW.advance(0)
local tab = PP.GuildTab._test.tab()
click(tab)
panel = A.Panel()
check(panel:IsVisible() and A.HostKind() == "guild", "the Annuaire in the guild window")
local function geometry(w, v) rawset(w, "_right", v) end
geometry(cf, 800); geometry(cf.ChatTab, 830); geometry(tab, 832); UIParent._right = 2000
local function chatOn() local q = cf.ChatTab._points[1]; return q[2], q[1], q[3], q[4], q[5] end
local tabOn = tab._points[1][2]
local under = CreateFrame("Frame", nil, cf)
under:SetPoint("TOPLEFT", cf, "BOTTOMRIGHT", 0, 0)
click(rowOf("Lune Verger"))
check(Dr.IsShown(), "a row's click opens the sheet there")
eq(dock.clip:GetParent(), cf, "  hung from the guild window")
local pt = dock.clip._points[1]
eq(pt[1], "TOPLEFT", "  its left edge")
eq(pt[2], cf, "  on the window's right")
eq(pt[4], 0, "  right on it")
eq(Dr.Side(), "right", "  on the right")
local on, a, b, x, y = chatOn()
eq(on, dock.panel, "  the side tabs carried on the drawer's outer edge")
check(a == "TOPLEFT" and b == "TOPRIGHT" and x == 0 and y == -36, "  their point's shape and offsets kept")
eq(#cf.ChatTab._points, 1, "  one point, as found")
eq(tab._points[1][2], tabOn, "  ours, hung from Chat's, untouched")
eq(under._points[1][2], cf, "  a frame under the window's corner, not beside its edge, stays")
WoW.tick(PP.Dock.SLIDE)
click(rowOf("Lune Verger"))
eq((chatOn()), dock.panel, "  sliding in, the tabs still ride it")
WoW.tick(PP.Dock.SLIDE)
on, a, b, x, y = chatOn()
check(on == cf and a == "TOPLEFT" and b == "TOPRIGHT" and x == 0 and y == -36, "  shut: the tabs back on the window, as found")
-- A tab its owner has placed meanwhile stays where its owner put it.
click(rowOf("Lune Verger"))
cf.ChatTab:ClearAllPoints()
cf.ChatTab:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 5, -5)
click(rowOf("Lune Verger"))
WoW.tick(PP.Dock.SLIDE)
eq((chatOn()), UIParent, "  a tab placed since stays")
cf.ChatTab:ClearAllPoints()
cf.ChatTab:SetPoint("TOPLEFT", cf, "TOPRIGHT", 0, -36)
-- The screen's edge: the left, the tabs left alone; the tabs' own width counts.
UIParent._right = 1140
click(rowOf("Lune Verger"))
eq(Dr.Side(), "left", "the left when the drawer and the tabs would leave the screen")
eq(dock.clip._points[1][1], "TOPRIGHT", "  its right edge on the window's left")
eq((chatOn()), cf, "  the tabs stay on the window")
-- Open, it follows its window: moved where the right fits, it turns right.
UIParent._right = 2000
WoW.tick(Dr.WATCH / 2)
eq(Dr.Side(), "left", "  not before its check")
WoW.tick(Dr.WATCH / 2)
eq(Dr.Side(), "right", "  the window moved: on the right again")
eq((chatOn()), dock.panel, "  the tabs carried")
eq(T.dock().X(), 0, "  out")
UIParent._right = 1000
WoW.tick(Dr.WATCH)
eq(Dr.Side(), "left", "  and back to the left")
eq((chatOn()), cf, "  the tabs given back")
click(PP.GuildTab._test.tab())
cf:clickTab("RosterTab", "CHAT")
check(not Dr.IsShown(), "a Blizzard tab closes it with the panel")
geometry(cf, nil); geometry(cf.ChatTab, nil); geometry(tab, nil); UIParent._right = nil

--------------------------------------------------------------------------------
-- The demo: invented people, the pack's trees
--------------------------------------------------------------------------------
local Demo = PP.ArmoryDemo
eq(Demo.Talents({ class = "PRIEST", talents = { 2, { 21, 30, 0 }, { 0, 4, 0 } } }, DEFS),
   "2;10,5,0,1002,5,1000,3,1001,2,1010,5;0,4,0,1010,4", "the demo's talents laid on the trees, node by node")
eq(Demo.Talents({ class = "PRIEST", talents = { 1, { 2, 0, 1 } } }, DEFS), "1;2,0,1,1002,2,1020,1",
   "  a partial rank where the points run out")
eq(Demo.Talents({ class = "MAGE", talents = { 1, { 31, 20, 0 } } }, DEFS), "1;x,31,20,0",
   "  no trees for the class: the totals")
eq(Demo.Talents({ class = "MAGE" }, DEFS), nil, "  none")
check(PP.ArmorySheet.DecodeTalents(Demo.Talents(Demo.PEOPLE[1], DEFS)) ~= nil, "  the pack's format")
for i, person in ipairs(Demo.PEOPLE) do
    if person.gear then
        local slots = {}
        for k = 1, 17 do slots[k] = person.gear[k] or "" end
        check(PP.ArmorySheet.DecodeGear(table.concat(slots, ";")) ~= nil, "  person " .. i .. "'s gear decodes")
    end
end
local realRace = PP.API.RaceName
PP.API.RaceName = function(id) return id == 95 and "Éolide de l'Ordre suprême" or nil end
Demo.Start("1")
PP.API.RaceName = realRace
check(Dr.IsShown() and Dr.Selected().demo ~= nil, "/pp demo armurerie 1: the sheet on an invented priest")
eq(Dr.Selected().char.race, "Éolide de l'Ordre suprême", "  of the longest race, the client's name")
p = dock.panel
check(p.name:GetText():find("Ysolde Démo", 1, true), "  named")
eq(p.info:GetText(), "Niveau 60 Éolide de l'Ordre suprême Prêtre", "  her race and class")
eq(p.info:GetStringHeight(), 28, "  on two lines")
check(p.head:GetHeight() > 48 and p.head:GetHeight() == 2 + p.name:GetStringHeight() + 3 + 28 + 2 + p.guild:GetStringHeight(),
    "  the right-click's area as tall as the header")
eq(p.guild:GetText(), "|cffa0a0a0Raider|r · " .. A.TeamText("orange"), "  and team")
eq(p.date:GetText(), "Mis à jour il y a 14 h", "  both snapshots the same age")
eq(T.trees()[1].points:GetText(), "10", "  on the pack's trees")
eq(p.portrait._file, A.ART.classes, "  the class icon")
eq(#itemRows(), 17, "  her equipment")
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)
check(Dr.IsShown(), "  not in the roster, and kept")
Demo.Start("")
eq(Dr.Selected().char.name, "Bartholomé de la Haute-Tour-des-Brumes", "no number: the next one")
check(p.date:GetText():find(" · ", 1, true), "  his apart")
Demo.Start("5")
check(p.empty:IsShown() and not T.trees()[1]:IsShown(), "nothing in the Armory: said")
PP.Settings.SetArmorySheet(false)
check(Dr.IsShown(), "the demo stays with the switch off")
Demo.Start("1")
check(Dr.IsShown(), "  and opens: it needs no pack")
WoW.menus = {}
click(p.head, "RightButton")
eq(#WoW.menus, 0, "  an invented character: no menu")
PP.Settings.SetArmorySheet(true)
PP.Window.Hide()
check(not Dr.IsShown(), "closed with the window")
WoW.timers = {}

done("test_armory_drawer")
