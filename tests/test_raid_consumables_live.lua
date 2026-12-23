-- The player's own consumables on the client (#197, docs/RAID-HELPERS.md
-- section 10): the spec from the talents, the character's settings and the
-- switch by rank (ConsumablesOwn.lua), the row at a ready check
-- (ConsumablesLive.lua), its settings page and its demo.
-- Every name is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PLUGIN, DIR = "ParsePartout_Raid", "Plugins/Raid/"
local stubLoad = C_AddOns.LoadAddOn
C_AddOns.LoadAddOn = function(name)
    if name ~= PLUGIN then return stubLoad(name) end
    local ns = {}
    for line in io.open(DIR .. PLUGIN .. ".toc"):lines() do
        line = line:gsub("%s+$", "")
        if line:match("%.lua$") and not line:match("^#") then assert(loadfile(DIR .. line))(PLUGIN, ns) end
    end
    ParsePartout._raidNs = ns
    return true, nil
end

-- ===================== The client the feature reads =====================
local AURAS, SECRET, HANDS, ENCHANT = {}, false, {}, {}
C_UnitAuras = rawget(_G, "C_UnitAuras") or {}
C_UnitAuras.GetAuraDataByIndex = function(unit, i, filter)
    assert(unit == "player" and filter == "HELPFUL")
    return AURAS[i]
end
C_Secrets = rawget(_G, "C_Secrets") or {}
C_Secrets.ShouldAurasBeSecret = function() return SECRET end
C_PaperDollInfo = rawget(_G, "C_PaperDollInfo") or {}
C_PaperDollInfo.GetTemporaryEnchantmentInfo = function(slot)
    if ENCHANT[slot] then return ENCHANT[slot] end          -- else nothing at all, as the client
end
function GetInventoryItemID(_, slot) return HANDS[slot] end
local BAGS = {}
local countWas = C_Item.GetItemCount
C_Item.GetItemCount = function(id, ...)
    if BAGS[id] then return BAGS[id] end
    return countWas and countWas(id, ...) or 0
end
local instantWas = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(id)
    if id == 902 then return 902, "", "", "", 100, 2, 10 end        -- a staff
    if id == 903 then return 903, "", "", "", 100, 2, 20 end        -- a fishing pole
    return instantWas(id)
end

-- The talents: one tree per class, three groups; SPENT[config][group].
local TREES = {
    MAGE = { { 1, "Arcane", 237 }, { 2, "Feu", 8 }, { 3, "Givre", 6 } },
    DRUID = { { 1, "Equilibre", 574 }, { 2, "Combat farouche", 134 }, { 3, "Restauration", 573 } },
}
local SPENT, GROUPS, ACTIVE, NOTREE = { [11] = {}, [12] = {} }, 1, 1, false
PlayerUtil = { GetCurrentSpecID = function() if not NOTREE then return 1482 end end }
C_ClassTalents = { GetTraitTreeForSpec = function() return 1112 end }
C_Traits = {
    GetGroupDisplayInfoByTreeID = function()
        local out = {}
        for i, t in ipairs(TREES[WoW.class]) do
            -- Handed out of order: orderIndex decides.
            table.insert(out, 1, { groupID = t[1], displayName = t[2], skillLineID = t[3], orderIndex = i, icon = 500 + i })
        end
        return out
    end,
    GetGroupCurrencyInfo = function(config)
        local out = {}
        for id, n in pairs(SPENT[config]) do
            out[#out + 1] = { traitNodeGroupID = id, currencyInfos = { { spent = n } } }
        end
        return out
    end,
}
C_SpecializationInfo = rawget(_G, "C_SpecializationInfo") or {}
C_SpecializationInfo.GetActiveSpecGroup = function() return ACTIVE end
C_SpecializationInfo.GetCombatConfigIDForSpecGroup = function(g) return 10 + g end
function GetNumSpecGroups() return GROUPS end

WoW.guild = {
    name = "Parse Partout", myRank = 4,
    ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member" },
    members = {
        { name = "Aline Dubois", rank = 4, level = 60, class = "MAGE", online = true, note = "", guid = "Player-1-0000A11E" },
        { name = "Carl Martin", rank = 1, level = 60, class = "WARRIOR", online = true, note = "", guid = "Player-1-0000CA41" },
    },
}
WoW.level, WoW.class = 60, "MAGE"
WoW.addonMeta["X-Dev"] = "1"
local PP = loadAddon({ plugins = true })
local C, Own, S = PP.Consumables, PP.ConsumablesOwn, PP.Settings
local ME = "Player-1-0000A11E"
local function line(list, key)
    for _, l in ipairs(C.Lines(list)) do if l.key == key then return l end end
end

-- ===================== The spec =====================
local function specs()
    local _, s = Own.Specs()
    return s
end
SPENT[11] = { [1] = 5, [3] = 31 }
eq(specs()[1].list .. " " .. specs()[1].name, "MAGE.frost Givre", "spec: the tree with the most points, its client name")
SPENT[11] = { [2] = 20, [3] = 20 }
eq(specs()[1].list, "MAGE.fire", "  a tie: the first in the game's order")
SPENT[11] = {}
eq(specs()[1].why, "points", "  no point spent")
NOTREE = true
eq(specs(), nil, "  no tree")
eq(Own.Sections()[1].why, "unread", "    the page says so")
NOTREE = false
local keep = C_Traits
C_Traits = nil
eq(specs(), nil, "  the API absent")
C_Traits = keep
SPENT[11] = { [3] = 31 }
C_SpecializationInfo.GetCombatConfigIDForSpecGroup = function(g)
    if g == 2 then return nil end
    return 11
end
GROUPS = 2
eq(specs()[2].why, "unread", "dual spec: the second one without a configuration")
local sec = Own.Sections()
eq(#sec .. tostring(sec[2].empty) .. tostring(sec[2].why), "2trueunread", "  its section says why, with no list")
C_SpecializationInfo.GetCombatConfigIDForSpecGroup = function(g) return 10 + g end
SPENT[12] = { [2] = 31 }
ACTIVE = 2
sec = Own.Sections()
eq(sec[1].list .. tostring(sec[1].active) .. sec[2].list .. tostring(sec[2].active), "MAGE.firetrueMAGE.frostfalse",
    "  both lists, the active one first")
eq(select(2, Own.List()), "MAGE.fire", "  the row uses the active one")
SPENT[12] = { [3] = 31 }
sec = Own.Sections()
eq(#sec .. " " .. #sec[1].groups, "1 2", "  the same list twice: one section, two groups")
ACTIVE, SPENT[12] = 1, {}

-- Feral: a choice per group.
WoW.class = "DRUID"
SPENT[11], SPENT[12] = { [2] = 31 }, { [2] = 31 }
sec = Own.Sections()
eq(#sec .. sec[1].list .. #sec[1].groups, "1DRUID.feral2", "feral twice: one damage list")
S.SetRaidConsumablesFeralTank(2, true)
sec = Own.Sections()
eq(sec[1].list .. " " .. (sec[2] and sec[2].list or "?"), "DRUID.feral DRUID.feraltank",
    "  the inactive group set to Tank: the second list comes up")
S.SetRaidConsumablesFeralTank(2, false)
eq(#Own.Sections(), 1, "  and back")
WoW.class, GROUPS, SPENT[12] = "MAGE", 1, {}
SPENT[11] = { [3] = 31 }

-- ===================== The switch, by rank =====================
local function saved() return rawget(ParsePartoutDB, "raidConsumables")[ME] end
local toggles = 0
local gateToggled = PP.RaidGate.Toggled
PP.RaidGate.Toggled = function()
    toggles = toggles + 1
    gateToggled()
end
local function rank(n)
    WoW.guild.members[1].rank = n
    WoW.guild.myRank = n
    PP.Roster.Update()
end
eq(saved(), nil, "settings: nothing saved for a default")
rank(5)
eq(Own.On(), false, "switch: a member, off")
toggles = 0
rank(4)
eq(tostring(Own.On()) .. toggles, "true1", "  a raider: on, the gate read again")
rank(4)
eq(toggles, 1, "  an unchanged roster reads nothing again")
rank(5)
eq(tostring(Own.On()) .. toggles, "false2", "  back to member: off")
for _, n in ipairs({ 0, 1, 2, 3 }) do
    rank(n)
    eq(Own.On(), true, "  rank " .. n .. ": on")
end
rank(5)
S.SetRaidConsumables(true)
eq(tostring(Own.On()) .. tostring(saved() and saved().on), "truetrue", "  a member who turns it on")
rank(4)
eq(Own.On(), true, "    stays on as a raider")
S.SetRaidConsumables(true)
eq(saved(), nil, "    a click equal to the rank's default clears it")
S.SetRaidConsumables(false)
eq(tostring(Own.On()) .. tostring(saved() and saved().on), "falsefalse", "  a raider who turns it off")
rank(3)
eq(Own.On(), false, "    stays off")
S.SetRaidConsumables(true)
eq(saved(), nil, "    and back to the default")
rank(4)

-- ===================== The ticks, per character and list =====================
local spell = line("MAGE.frost", "spellpower")
local chili = line("WARRIOR.arms", "chili")
S.SetRaidConsumablesTick("MAGE.frost", "spellpower", false)
eq(Own.Ticked("MAGE.frost", spell), false, "ticks: one off stays off")
eq(saved().ticks["MAGE.frost"].spellpower, false, "  saved as false")
eq(Own.Ticked("MAGE.fire", line("MAGE.fire", "spellpower") or spell), true, "  another list is its own")
S.SetRaidConsumablesTick("WARRIOR.arms", "chili", true)
eq(Own.Ticked("WARRIOR.arms", chili), true, "  an extra ticked")
S.SetRaidConsumablesTick("WARRIOR.arms", "chili", false)
eq(saved().ticks["WARRIOR.arms"], nil, "  back to its default: nothing kept")
eq(Own.Changed("MAGE.frost"), true, "  the list differs from Wowhead's")
local guidWas = UnitGUID
UnitGUID = function(u)
    if u == "player" then return "Player-1-0000BEEF" end
    return guidWas(u)
end
eq(Own.Ticked("MAGE.frost", spell), true, "  another character on the account has its own")
UnitGUID = guidWas
S.ResetRaidConsumables("MAGE.frost")
eq(tostring(Own.Ticked("MAGE.frost", spell)) .. tostring(saved()), "truenil", "  back to Wowhead's list, nothing kept")
ParsePartoutDB.raidConsumables[ME] = { on = "x", ticks = { ["MAGE.frost"] = "x" } }
eq(tostring(Own.On()) .. tostring(Own.Ticked("MAGE.frost", spell)), "truetrue", "  a hand-edited file: the defaults")
S.SetRaidConsumablesTick("MAGE.frost", "spellpower", false)
eq(Own.Ticked("MAGE.frost", spell), false, "    and it can still be changed")
ParsePartoutDB.raidConsumables[ME] = nil

-- ===================== The row on the client =====================
ReadyCheckFrame = CreateFrame("Frame", "ReadyCheckFrame", UIParent)
S.SetRaidRepair(false)
local function enter(kind)
    WoW.inInstance = kind
    WoW.fire("PLAYER_ENTERING_WORLD", false, false)
end
enter("party")
eq(PP.RaidGate.Runs("consumables", "party"), false, "gate: not in a dungeon by default")
S.SetRaidConsumablesDungeon(true)
eq(PP.RaidGate.Runs("consumables", "party"), true, "  ticked: in dungeons too")
eq(PP.RaidGate.Status(), "loaded", "  loaded at once")
local ns = PP._raidNs
local Live = ns.ConsumablesLive
local function active() return (" " .. table.concat(PP.Raid.Active(), " ") .. " "):find(" consumables ", 1, true) ~= nil end
eq(active(), true, "  and on")
S.SetRaidConsumablesDungeon(false)
eq(active(), false, "  unticked: off at once")
enter("raid")
eq(active(), true, "  on in a raid")

WoW.group = { raid = true, units = {} }
WoW.instanceID = 409
WoW.durability = { [5] = { 40, 100 }, [7] = { 90, 100 } }
local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function untex(s) return (s:gsub("|T.-|t ", "")) end
HANDS = { [16] = 902 }
local row
-- The payload must never be read: anything done with it raises.
local POISON = setmetatable({}, { __tostring = function() error("read") end, __index = function() error("read") end })
local function ready()
    WoW.fire("READY_CHECK", POISON, POISON)
    row = Live._test.row()
end
local function states()
    local out = {}
    for _, b in ipairs(row.tiles) do if b:IsShown() then out[b.data.key] = b.text:GetText() end end
    return out
end
eq(Live._test.row(), nil, "live: no row before a check")
WoW.now = 1000
AURAS = { { spellId = 17628, expirationTime = 1000 + 5400, icon = 7 }, { spellId = 17539, expirationTime = 1000 + 300, icon = 8 } }
BAGS[13931] = 4          -- a mage's food
local food = line("MAGE.frost", "food").items
BAGS[food[1]] = 4
local said = #WoW.sentChat
ready()
check(row and row:IsShown(), "  a check, whoever started it: the row shows")
local parts = row.parts
eq(parts.spec.text:GetText(), "Givre", "  its header: the spec, as the client names it")
eq(untex(parts.biome.text:GetText()), "Caverne", "    the instance's biome")
check(not parts.biome.icon:IsShown() and parts.biome.text:GetText():find("Media\\Biome_CAVERN:", 1, true), "      with its own icon")
check(tostring(parts.wear.icon:GetTexture()):find("Durability", 1, true), "      the durability's too")
eq(plain(parts.wear.text:GetText()), "Durabilité 40 %", "    the lowest durability")
check(parts.wear.text:GetText():find("ffc6bc", 1, true), "    in a light red under the repair warning's threshold, readable on its red patch")
check(parts.wear.alarm:IsShown() and parts.wear.text:GetFontObject() == "GameFontHighlightLarge", "      larger, on a red patch")
for _, p in pairs(parts) do p:GetScript("OnEnter")(p) end
local function cards()
    local out = {}
    for _, c in ipairs(row.cards) do if c:IsShown() then out[#out + 1] = plain(c.name:GetText() .. "/" .. c.text:GetText()) end end
    return out
end
eq(#cards(), 1, "    one card: the empty slots")
check(not row.cards[1].stripe:IsShown(), "      red, but not the broken item's stripe")
check(cards()[1]:find("^%d+ emplacements/.+ et %d+ autres · Rien d'équipé$"), "      how many, the first ones named")
check(row.native:IsShown() and not row.glass:IsShown(), "    in the game's dress")
local s = states()
eq(tostring(s.flask) .. "/" .. tostring(s.food) .. "/" .. tostring(s.weapon) .. "/" .. tostring(s.spellpower),
    "2 h/En sac/Manquant/5 min", "  each tile and its state")
local point, rel, relPoint = row:GetPoint()
check(point == "BOTTOM" and rel == ReadyCheckFrame and relPoint == "TOP", "  above the game's window")
check(row._clamped, "    never past the screen's edge")
do      -- Codex on #261: many warnings on a short screen
    local game, w = ReadyCheckFrame, {}
    w.top, w.bottom, w.high, w.screen = game._top, game._bottom, row._height, UIParent._top
    game._top, game._bottom, UIParent._top, row._height = 500, 400, 768, 200
    Live.Place(row, game)
    eq(row:GetPoint(), "BOTTOM", "place: room above: above")
    row._height = 300
    Live.Place(row, game)
    point, rel, relPoint = row:GetPoint()
    check(point == "TOP" and rel == game and relPoint == "BOTTOM", "  no room above: under the game's window, never over its buttons")
    game._bottom = 200
    Live.Place(row, game)
    eq(row:GetPoint(), "BOTTOM", "  no room under either: above, the clamp keeps it on screen")
    game._top, game._bottom, UIParent._top, row._height = w.top, w.bottom, w.screen, w.high
    Live.Place(row, game)
end
eq(#WoW.sentChat, said, "  nothing said")

-- Ten changes, one redraw on the next frame.
local draws, draw = 0, row.Draw
row.Draw = function(...)
    draws = draws + 1
    return draw(...)
end
AURAS[3] = { spellId = next(ns.BuffsData.FOOD), expirationTime = 0, icon = 9 }
for _ = 1, 5 do
    WoW.fire("UNIT_AURA", "player")
    WoW.fire("BAG_UPDATE_DELAYED")
end
eq(draws, 0, "live: ten events draw nothing at once")
WoW.advance(0.01)
eq(draws, 1, "  one redraw on the next frame")
eq(states().food, "Actif", "  the food eaten shows")
WoW.advance(Live.TICK)
eq(draws, 2, "  the minutes' own redraw")
-- A tooltip each, never a click.
for _, b in ipairs(row.tiles) do
    if b:IsShown() then b:GetScript("OnEnter")(b) end
end
check(not row.tiles[1]:GetScript("OnMouseUp") and not row.tiles[1]:GetScript("OnMouseDown"), "  no click on a tile")

-- The tooltip is the client's own, the item to use or the spell that runs,
-- whole; our lines in a tooltip of their own on top of it, the readiness first.
do
    local Row = ns.ConsumablesRow
    local function tileOf(k) for _, b in ipairs(row.tiles) do if b:IsShown() and b.data.key == k then return b end end end
    local function tip(k)
        local b = tileOf(k)
        b:GetScript("OnEnter")(b)
        return b
    end
    local b = tip("weapon")
    local sheet = Row._sheet
    eq(GameTooltip._item, b.data.item, "tooltip: missing, the item's own")
    check(not table.concat(GameTooltip._lines, "/"):find("Manquant", 1, true), "  none of our lines in it")
    check(sheet:IsShown() and sheet:GetOwner() == b, "  ours beside it, for this tile")
    eq(sheet._lines[1], PP.ConsumablesOwn.NeedName(b.data.key, b.data.slot), "  the need first")
    check(sheet._lines[2]:find("|a Manquant · rien dans vos sacs", 1, true), "    then its state")
    check(sheet._lines[3]:find("Le meilleur pour vous · ", 1, true), "    then the best for you")
    local point, rel, relPoint = sheet:GetPoint()
    check(point == "BOTTOMLEFT" and rel == GameTooltip and relPoint == "TOPLEFT", "  on top of the game's")
    -- No room above: beside it, on the side with room.
    local wasTop = UIParent._top
    UIParent._top, GameTooltip._top, sheet._height, GameTooltip._left, sheet._width = 1000, 950, 80, 500, 200
    Row.Place(sheet)
    point, rel, relPoint = sheet:GetPoint()
    check(point == "TOPRIGHT" and relPoint == "TOPLEFT", "  the screen's top too close: on its left")
    GameTooltip._left = 100
    Row.Place(sheet)
    point, rel, relPoint = sheet:GetPoint()
    check(point == "TOPLEFT" and relPoint == "TOPRIGHT", "    the left edge too: on its right")
    GameTooltip._top = 500
    Row.Place(sheet)
    eq(sheet:GetPoint(), "BOTTOMLEFT", "    room again: on top")
    UIParent._top, GameTooltip._top, sheet._height, GameTooltip._left, sheet._width = wasTop, nil, nil, nil, nil
    -- Another tooltip takes the game's: ours goes with it, at once.
    GameTooltip:SetOwner(UIParent)
    sheet:GetScript("OnUpdate")(sheet)
    check(not sheet:IsShown(), "  the game's tooltip taken by another: ours gone")
    b = tip("weapon")
    b:GetScript("OnLeave")(b)
    check(not sheet:IsShown() and not GameTooltip:IsShown(), "  left: both gone")
    b = tip("flask")
    eq(GameTooltip._spell, 17628, "  running: the spell's own")
    eq(GameTooltip._item, nil, "    not an item's, which may be another")
    check(sheet._lines[2]:find("|A:UI-LFG-ReadyMark:14:14|a Actif · encore ", 1, true), "    and what's left, after its mark")
    local flask = b.data.item
    BAGS[flask] = 2
    WoW.fire("BAG_UPDATE_DELAYED")
    WoW.advance(0.01)
    check(sheet:IsShown() and sheet._lines[3]:find("Dans vos sacs · 2 × ", 1, true), "    redrawn while up: how many wait in the bags, on one line")
    BAGS[flask] = nil
    WoW.fire("BAG_UPDATE_DELAYED")
    WoW.advance(0.01)
    b:GetScript("OnLeave")(b)
    b = tip("spellpower")
    check(sheet._lines[2]:find("à renouveler", 1, true), "  running out: renew it, in words")
    b:GetScript("OnLeave")(b)
end

-- The marks, the short names, and one line when everything is ready.
local function tile(k) for _, b in ipairs(row.tiles) do if b:IsShown() and b.data.key == k then return b end end end
local function marks()
    local out = {}
    for _, k in ipairs({ "flask", "food", "weapon", "spellpower" }) do
        local m = tile(k).mark
        out[#out + 1] = m:IsShown() and m._atlas or "-"
    end
    return table.concat(out, " ")
end
eq(marks(), "- - UI-LFG-DeclineMark auctionhouse-icon-clock", "marks: none on what is fine, a cross, a clock")
check(tile("flask").frame._vertex[2] > tile("flask").frame._vertex[1], "  a green outline on what is fine")
eq(tile("weapon").frame._vertex[2], tile("weapon").frame._vertex[1], "    not on what is missing")
do
    local was, name = C_Item.GetItemQualityColor, PP.ConsumablesOwn.Item
    C_Item.GetItemQualityColor = function() return 0.6, 0.2, 1 end
    PP.ConsumablesOwn.Item = function() return "Anathème", 1, 4 end
    eq(ns.ConsumablesRow.ItemText(1), "|cff9933ffAnathème|r", "names: an epic's own purple")
    eq(ns.ConsumablesRow.ItemText(1, 0.5), "|cffcc99ffAnathème|r", "  lighter on a warning's line")
    C_Item.GetItemQualityColor, PP.ConsumablesOwn.Item = was, name
end
eq(tile("weapon").name:GetText(), "Huile d'arme", "  one weapon: what goes on it")
AURAS[3] = nil
WoW.fire("UNIT_AURA", "player")
WoW.advance(0.01)
eq(tile("food").mark._atlas, "bag-main", "  in the bags: a bag, not the cross")
tile("food"):GetScript("OnEnter")(tile("food"))
check(ns.ConsumablesRow._sheet._lines[2]:find("prenez-en un dans vos sacs", 1, true), "    its tooltip: use one, in words")
tile("food"):GetScript("OnLeave")(tile("food"))
check(not row.ready:IsShown(), "ready: not with something missing")
local keep = AURAS
AURAS = {}
for _, l in ipairs(C.Lines("MAGE.frost")) do
    local id = l.kind == "food" and next(ns.BuffsData.FOOD) or l.kind ~= "weapon" and PP.ConsumablesData.ITEMS[l.items[1]][2]
    if id then AURAS[#AURAS + 1] = { spellId = id, expirationTime = 1000 + 5400, icon = 7 } end
end
ENCHANT[16] = { enchantID = 1, remainingTimeMs = 3600000, hasExpirationTime = true }
WoW.fire("UNIT_AURA", "player")
WoW.advance(0.01)
local fine = #Live.Tiles()
check(fine > 2 and row.ready:IsShown() and not row.tiles[1]:IsShown(), "ready: all of it, one line instead of the tiles")
eq(row.ready.text:GetText(), "Vos " .. fine .. " consommables sont prêts", "  how many")
eq(parts.spec:IsShown() and parts.spec.text:GetText(), "Givre", "  the header stays")
row.ready:GetScript("OnEnter")(row.ready)
eq(#GameTooltip._lines - 1, fine, "  the detail on hover, a line each")
check(not row.ready:GetScript("OnMouseUp"), "  no click on it")
AURAS[1].expirationTime = 1000 + 300
WoW.fire("UNIT_AURA", "player")
WoW.advance(0.01)
check(not row.ready:IsShown() and row.tiles[1]:IsShown(), "  one running out: the tiles again")
AURAS, ENCHANT[16] = keep, nil
WoW.durability[5] = { 100, 100 }
WoW.fire("UPDATE_INVENTORY_DURABILITY")
WoW.advance(0.01)
eq(plain(parts.wear.text:GetText()), "Durabilité 90 %", "live: a repair shows")

-- The equipment's warnings, as the gear changes.
local tall = row:GetHeight()
WoW.level = 40
HANDS[13], HANDS[14] = 11122, 19979
WoW.durability[16] = { 0, 100 }
WoW.fire("PLAYER_EQUIPMENT_CHANGED", 14)
WoW.advance(0.01)
local list = cards()
eq(#list, 3, "warnings: broken, for the mount, for swimming")
check(list[1]:find("· Cassé$") and list[2]:find("Vitesse de monture seulement$") and list[3]:find("Pour la nage seulement$"), "  the broken one first, each with its reason")
check(row:GetHeight() > tall, "  the panel grows")
check(row.cards[1].stripe:IsShown() and not row.cards[2].stripe:IsShown(), "  the broken one above the others: its stripe")
check(row.cards[1].back._color[4] > row.cards[2].back._color[4], "    and a stronger patch")
check(row.cards[1].text:GetText():find("|cffffc6bcCassé", 1, true), "    its reason in a light red, readable on it")
row.cards[1]:GetScript("OnEnter")(row.cards[1])
check(ns.ConsumablesRow._sheet:IsShown() and ns.ConsumablesRow._sheet._lines[2]:find("ne donne plus rien", 1, true), "    what that costs, in its tooltip")
row.cards[2]:GetScript("OnEnter")(row.cards[2])
check(not ns.ConsumablesRow._sheet:IsShown(), "    not on the others")
row.cards[2]:GetScript("OnLeave")(row.cards[2])
S.SetRaidConsumablesCheck("utility", false)
WoW.advance(0.01)
eq(#cards(), 1, "  unticked: gone at once")
S.SetRaidConsumablesCheck("utility", true)
eq((saved() or {}).checks, nil, "  the default isn't saved")
HANDS[16] = 903
WoW.fire("PLAYER_EQUIPMENT_CHANGED", 16)
WoW.advance(0.01)
check(table.concat(cards(), " "):find("Pour la pêche", 1, true), "  a fishing pole in hand")
HANDS[13], HANDS[14], HANDS[16] = nil, nil, 902
WoW.durability[16] = nil
WoW.fire("PLAYER_EQUIPMENT_CHANGED", 13)
WoW.advance(0.01)
eq(#cards(), 0, "  the gear changed: gone")
WoW.level = 60

-- A raid whose wings have their own biomes: the header follows the wing.
local mapWas, D = rawget(_G, "C_Map"), ns.BiomeData
C_Map = { GetAreaInfo = function(id) return id == 16587 and "Pics du Sud" or nil end }
local SUB = ""
GetSubZoneText = function() return SUB end
WoW.instanceID = 2981
for id, k in pairs(D.ITEMS) do if k == "SNOWY" then HANDS[13] = id break end end
S.SetRaidConsumablesCheck("biome", true)
WoW.fire("ZONE_CHANGED")
WoW.advance(0.01)
check(table.concat(cards(), " "):find("Bonus inactif dans cette aile (Neige)", 1, true), "wings: a trinket for another wing, said so")
parts.biome:GetScript("OnEnter")(parts.biome)
check(table.concat(GameTooltip._lines, " "):find("Dans d'autres ailes : ", 1, true), "  the header's tooltip names the other wings' biomes")
SUB = "Pics du Sud"
WoW.fire("ZONE_CHANGED_INDOORS")
WoW.advance(0.01)
check(not table.concat(cards(), " "):find("Bonus inactif", 1, true), "  in that wing: active, the card gone")
check(parts.biome.text:GetText():find("Neige", 1, true), "    and the header has its biome")
SUB = ""
WoW.fire("ZONE_CHANGED")
WoW.advance(0.01)
check(not parts.biome.text:GetText():find("Neige", 1, true), "    out of it: gone again")
S.SetRaidConsumablesCheck("biome", false)
HANDS[13], SUB, WoW.instanceID, C_Map = nil, "", 409, mapWas
WoW.fire("ZONE_CHANGED")
WoW.advance(0.01)

-- A line each up to three for one reason, then one for them all.
local function lines(n)
    local w = { level = "bad", why = "broken", slots = {}, ids = {} }
    for i = 1, n do w.slots[i], w.ids[i] = i, 100 + i end
    return ns.ConsumablesRow.Lines({ w, { level = "note", why = "wing", biome = "SNOWY", slots = { 13 }, ids = { 7 } } })
end
eq(#lines(3) .. " " .. lines(3)[2].slots[1] .. " " .. lines(3)[2].ids[1] .. " " .. lines(3)[4].biome, "4 2 102 SNOWY", "warnings: three broken items, a line each")
eq(#lines(4) .. " " .. #lines(4)[1].slots, "2 4", "  four: one line")

-- The look (Theme.lua): glass on demand, at once.
S.SetTheme("glass")
WoW.advance(0.01)
check(row.glass:IsShown() and not row.native:IsShown(), "look: the glass, the game's dress put away")
check(row.body:GetFrameLevel() > row.glass.surface.top:GetFrameLevel(), "  the content above it")
eq(row.shade._color[4], ns.ConsumablesRow.SHADE, "  a darker band behind the header's texts")
eq(row.glass.smoke._color[4], 0.95, "  this panel's glass 95% opaque, whatever is behind")
do
    local was = PP.Theme.Body
    PP.Theme.Body = function() return { 0, 0, 0, 0.5 }, { 0, 0, 0, 0.98 } end
    ns.ConsumablesRow.Skin(row)
    eq(row.glass.smoke._color[4], 0.98, "    more when the theme's own is")
    PP.Theme.Body = was
    ns.ConsumablesRow.Skin(row)
end
S.SetTheme("auto")
WoW.advance(0.01)
check(row.native:IsShown() and not row.glass:IsShown(), "  and back")
eq(row.shade._color[4], 0, "    none on the game's dark dialog")
do
    local was = WoW.durability
    WoW.durability = { [5] = { 100, 100 } }
    WoW.fire("UPDATE_INVENTORY_DURABILITY")
    WoW.advance(0.01)
    check(not parts.wear.alarm:IsShown() and parts.wear.text:GetFontObject() == "GameFontHighlight", "durability: repaired, no patch")
    WoW.durability = was
end

-- The tiles' lines: as many as the screen holds, evenly, in order.
do
    local Row = ns.ConsumablesRow
    local function rows(n, room) return table.concat(Row.Rows(n, room), "+") end
    eq(rows(11), "11", "lines: 11 on one")
    eq(rows(12), "12", "  12 too")
    eq(rows(14), "7+7", "  14 as two of 7, never 12 and 2")
    eq(rows(13), "7+6", "  13: the longer first")
    eq(rows(25), "9+8+8", "  25: three")
    eq(rows(3), "3", "  3 on one")
    eq(rows(0), "", "  none: none")
    eq(rows(11, 10 * Row.WIDTH), "6+5", "  a narrower screen: 11 as 6 and 5, never 10 and 1")
    eq(rows(14, 10 * Row.WIDTH), "7+7", "  14 still 7 and 7")
    eq(rows(6, 2 * Row.WIDTH), "3+3", "  however narrow, 4 a line at most is still allowed")
eq(rows(4, 2 * Row.WIDTH), "4", "    4 on one")
    eq(rows(11, 40 * Row.WIDTH), "11", "  however wide, 12 at most a line")
    -- Drawn: the lines' tiles centred, one under the other.
    local tiles = {}
    for i = 1, 14 do tiles[i] = { key = "k" .. i, state = "none" } end
    local by = {}
    local wasW = UIParent._width
    UIParent._width = 10 * Row.WIDTH / Row.ROOM + 2 * Row.PAD
    local f = Row.New(UIParent)
    f:Draw(tiles, { spec = { name = "x" }, wear = { unread = 0 }, warnings = {} })
    for i = 1, 14 do
        local _, _, _, x, y = f.tiles[i]:GetPoint()
        by[y] = (by[y] or 0) + 1
        if i == 1 or i == 8 then eq(x, -3 * Row.WIDTH, "  drawn: tile " .. i .. " starts its line") end
    end
    local counts = {}
    for _, n in pairs(by) do counts[#counts + 1] = n end
    eq(table.concat(counts, "+"), "7+7", "  14 drawn as two lines of 7")
    local _, _, _, _, y1 = f.tiles[1]:GetPoint()
    local _, _, _, _, y8 = f.tiles[8]:GetPoint()
    eq(y1 - y8, Row.HEIGHT + Row.ROWGAP, "  a gap between the lines, for their captions")
    -- A broken item that can't be read: its slot, never another item's name.
    f:Draw({}, { spec = { name = "x" }, wear = { unread = 0 }, warnings = { { level = "bad", why = "broken", slots = { 7, 16 }, ids = { nil, 902 } } } })
    check(f.cards[1].name:GetText() == ns.RepairLive.SlotText(7) and not f.cards[1].item, "  a broken item unread: its slot's name, no tooltip (Codex on #261)")
    check(f.cards[2].item == 902, "    the next one its own")
    -- The demo's window is narrow: the same lines as at a ready check.
    local narrow = CreateFrame("Frame", nil, UIParent)
    narrow:SetSize(323, 400)
    local d = Row.New(narrow)
    d:Draw(tiles, { spec = { name = "x" }, wear = { unread = 0 }, warnings = {} })
    local function lines(p)
        local by, out = {}, {}
        for i = 1, 14 do local y = select(5, p.tiles[i]:GetPoint()); by[y] = (by[y] or 0) + 1 end
        for _, k in pairs(by) do out[#out + 1] = k end
        table.sort(out)
        return table.concat(out, "+")
    end
    eq(lines(d), lines(f), "  in a narrow window: the ready check's lines, from the screen's width")
    eq(Row.Room(d), Row.Room(f), "    the same room as at a ready check")
    narrow:SetScale(2)
    eq(table.concat(Row.Rows(14, Row.Room(d)), "+"), "4+4+3+3", "  at twice the scale, half the room: 4 a line")
    UIParent._width = wasW
end

-- Codex on #261: a short screen with many warnings, neither side of the
-- game's window has room: a line per reason, then fewer lines, never over it.
do
    local Row = ns.ConsumablesRow
    local game, w = ReadyCheckFrame, {}
    w.top, w.bottom, w.screen = game._top, game._bottom, UIParent._top
    game._top, game._bottom, UIParent._top = 400, 330, 768
    eq(Live.Room(game), 368 - Live.GAP, "room: the larger side, less the gap")
    local tiles = {}
    for i = 1, 13 do tiles[i] = { key = "k" .. i, state = "none" } end
    local head = { spec = { name = "x" }, wear = { unread = 0 }, warnings = {
        { level = "bad", why = "broken", slots = { 1, 3, 5 }, ids = { 101, 103, 105 } },
        { level = "bad", why = "empty", slots = { 2, 15, 9 }, ids = {} },
        { level = "warn", why = "fishing", slots = { 1 }, ids = { 19972 } },
        { level = "warn", why = "mount", slots = { 14 }, ids = { 11122 } } } }
    local f = Row.New(UIParent)
    local function visible() local n = 0 for _, c in ipairs(f.cards) do if c:IsShown() then n = n + 1 end end return n end
    f:Draw(tiles, head)
    eq(visible(), 8, "  with room to spare: a line per item")
    local full = f:GetHeight()
    f:Draw(tiles, head, Live.Room(game))
    check(full > Live.Room(game) and f:GetHeight() <= Live.Room(game), "  too tall (" .. full .. "): it fits (" .. f:GetHeight() .. ")")
    eq(visible(), 4, "    a line per reason")
    Live.Place(f, game)
    local point, rel, relPoint, _, y = f:GetPoint()
    check(point == "BOTTOM" and rel == game and relPoint == "TOP" and y > 0
        and game._top + y + f:GetHeight() <= UIParent._top, "    above the game's window, inside the screen: never over its buttons")
    f:Draw(tiles, head, 300)
    check(f:GetHeight() <= 300, "  tighter still: it fits")
    local last
    for _, c in ipairs(f.cards) do if c:IsShown() then last = c end end
    check(visible() < 4 and last.name:GetText():find("^Et %d+ autres avertissements"), "    fewer lines, the rest counted on the last")
    check(f.cards[1].text:GetText():find("Cassé", 1, true), "    the broken one kept, first")
    check(not last.icon:IsShown() and not last.item, "    the count has no icon and no item")
    f:Draw(tiles, head, 1000)
    eq(visible(), 8, "  room again: every line")
    game._top, game._bottom = 600, 500
    eq(Live.Room(game), 500 - Live.GAP, "  room: below when below is larger")
    game._top, game._bottom = 400, 330
    local got, orig = "none", row.Draw
    row.Draw = function(self, t, h, r) got = r; return orig(self, t, h, r) end
    ready()
    WoW.fire("UNIT_AURA", "player")
    WoW.advance(0.01)
    eq(got, Live.Room(game), "  the live panel is drawn within that room")
    row.Draw = orig
    WoW.fire("READY_CHECK_FINISHED")
    game._top, game._bottom, UIParent._top = w.top, w.bottom, w.screen
end

-- What ends it.
local watch = Live._test.watcher
for _, e in ipairs({ "READY_CHECK_FINISHED", "GROUP_LEFT", "PLAYER_REGEN_DISABLED", "PLAYER_LEAVING_WORLD" }) do
    ready()
    check(row:IsShown(), "live: up before " .. e)
    WoW.fire(e)
    check(not row:IsShown(), "  " .. e .. " hides it")
    check(not watch:IsEventRegistered("UNIT_AURA") and not watch:IsEventRegistered("BAG_UPDATE_DELAYED"), "  and nothing is watched")
end
draws = 0
WoW.advance(Live.TICK * 3)
eq(draws, 0, "  nor redrawn")
ready()
ready()
draws = 0
WoW.advance(Live.TICK + 0.1)
eq(draws, 1, "live: a second check starts afresh, one timer")
WoW.fire("READY_CHECK_FINISHED")
WoW.combat = true
ready()
check(not row:IsShown(), "live: a check in combat shows nothing")
WoW.combat = false
ready()
S.SetRaidConsumables(false)
check(not row:IsShown(), "live: the switch off with the row up: gone")
check(not Live._test.ready:IsEventRegistered("READY_CHECK"), "  and no check is heard")
S.SetRaidConsumables(true)
ready()
local key = C.Lines("MAGE.frost")[1].key
check(states()[key] ~= nil, "live: the first line is up")
S.SetRaidConsumablesTick("MAGE.frost", key, false)
WoW.advance(0.01)
eq(states()[key], nil, "  unticked, it leaves the row at once")
S.ResetRaidConsumables("MAGE.frost")
SECRET = true
WoW.fire("ADDON_RESTRICTION_STATE_CHANGED", 1, 1)
WoW.advance(0.01)
eq(states().flask, "Inconnu", "live: auras gone secret: unknown, never missing")
do
    local b
    for _, t in ipairs(row.tiles) do if t:IsShown() and t.data.key == "flask" then b = t end end
    eq(b.mark._atlas, "UI-LFG-PendingMark", "  its own mark")
    check(not b.icon._desaturated and b.frame._vertex[3] > b.frame._vertex[1], "  its icon in colour, a blue edge: not what's missing")
    b:GetScript("OnEnter")(b)
    local text = table.concat(ns.ConsumablesRow._sheet:IsShown() and ns.ConsumablesRow._sheet._lines or GameTooltip._lines, "/")
    check(text:find("Inconnu · le jeu ne le montre pas", 1, true) and text:find("pas compté comme manquant", 1, true), "  its tooltip says why, and that it isn't missing")
    b:GetScript("OnLeave")(b)
end
SECRET = false
local connected = true
UnitIsConnected = function() return connected end
WoW.group.units[1] = { guid = "Player-1-0000F00D", name = "Odile Brumefer", class = "WARLOCK" }
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.advance(0.01)
eq(states().healthstone, nil, "live: a warlock joins: no Healthstone tile, it isn't ticked")
S.SetRaidConsumablesTick("MAGE.frost", "healthstone", true)
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.advance(0.01)
eq(states().healthstone, "Manquant", "  ticked: its tile")
connected = false
WoW.fire("UNIT_CONNECTION", "raid1", false)
WoW.advance(0.01)
eq(states().healthstone, nil, "  offline: gone")
S.SetRaidConsumablesTick("MAGE.frost", "healthstone", false)
WoW.fire("READY_CHECK_FINISHED")
enter("none")
WoW.fire("READY_CHECK", "x", 35)
check(not row:IsShown(), "live: outside, no row")
-- A dev build's test: a real check outside an instance, for the session.
newChat()
SlashCmdList.PARSEPARTOUT("conso partout")
check(chatHas("aussi hors instance") and Own.Anywhere(), "test: /pp conso partout, said so")
WoW.fire("READY_CHECK", "x", 35)
check(row:IsShown(), "  outside an instance: the row shows")
check(not row.parts.biome:IsShown() and row.parts.spec:IsShown() and row.parts.wear:IsShown(),
    "    no biome named there (#262): the spec and the durability stay")
WoW.fire("READY_CHECK_FINISHED")
enter("raid")
WoW.fire("READY_CHECK", "x", 35)
check(row.parts.biome:IsShown(), "    back in a raid: there again")
-- Moved and hidden (the owner, 2026-12-22).
do
    local Row, KEY = ns.ConsumablesRow, "raidConsoPos"
    local f, alt, altWas, starts, stops = Live._test.row(), false, rawget(_G, "IsAltKeyDown"), 0, 0
    local function down(b) f:GetScript("OnMouseDown")(f, b) end
    local function release(b) f:GetScript("OnMouseUp")(f, b) end
    local function where() local p, r, rp, x, y = f:GetPoint() return p .. " " .. (r == UIParent and "screen" or "?") .. " " .. rp .. " " .. tostring(x) .. " " .. tostring(y) end
    IsAltKeyDown = function() return alt end
    f.StartMoving = function() starts = starts + 1 end
    f.StopMovingOrSizing = function() stops = stops + 1 end
    f.GetCenter = function() return 300, 0 end
    local topWas = rawget(f, "GetTop")
    f.GetTop = function() return 500 end
    check(not Row.Moved(f), "move: at its own place")
    down("LeftButton"); release("LeftButton")
    eq(starts + stops, 0, "  a left drag without Alt: nothing")
    f:GetScript("OnEnter")(f)
    eq(GameTooltip:GetOwner(), f, "  its tooltip")
    f:GetScript("OnLeave")(f)
    check(GameTooltip:GetOwner() ~= f or not GameTooltip:IsShown(), "    gone with the mouse")
    alt = true
    down("RightButton")
    eq(starts, 0, "  nor Alt and the right button")
    down("LeftButton")
    check(starts == 1 and Row.Moved(f), "  Alt and a left drag: moving")
    f:ClearAllPoints()
    f:SetPoint("TOP", UIParent, "BOTTOMLEFT", 1, 2)
    WoW.advance(6)
    eq(where(), "TOP screen BOTTOMLEFT 1 2", "    a redraw meanwhile leaves it in the hand")
    alt = false
    release("RightButton")
    check(f:IsShown() and f.moving, "    a right click meanwhile: nothing")
    release("LeftButton")
    eq(stops, 1, "  dropped")
    eq(PP.db[KEY].x .. " " .. PP.db[KEY].y, "300 500", "    its place saved")
    eq(where(), "TOP screen BOTTOMLEFT 300 500", "    and kept")
    f._escale = 0.5
    WoW.advance(6)
    eq(where(), "TOP screen BOTTOMLEFT 600 1000", "    whatever its scale")
    local drawWas, room = f.Draw, nil
    f.Draw = function(self, tiles, head, r) room = r return drawWas(self, tiles, head, r) end
    local high = UIParent._top
    UIParent._top = 768
    WoW.advance(6)
    UIParent._top = high
    eq(room, 768, "    with the whole screen's height")
    f.Draw = drawWas
    f._escale = nil
    alt = false
    release("RightButton")
    check(not f:IsShown(), "  a right click: hidden")
    WoW.advance(20)
    check(not f:IsShown(), "    for this check")
    WoW.fire("READY_CHECK", "x", 35)
    check(f:IsShown(), "    back at the next one")
    eq(where(), "TOP screen BOTTOMLEFT 300 500", "      where it was put")
    alt = true
    release("RightButton")
    check(f:IsShown() and rawget(ParsePartoutDB, KEY) == nil, "  Alt and a right click: up, its place forgotten")
    check(not where():find("screen", 1, true), "    back by the game's window")
    down("LeftButton")
    f.GetCenter = function() return 310, 0 end
    WoW.fire("READY_CHECK_FINISHED")
    check(stops == 2 and not f.moving and PP.db[KEY].x == 310, "  the check over in the middle of a drag: dropped there")

    PP.db[KEY] = nil
    f.StartMoving, f.StopMovingOrSizing, f.GetCenter, f.GetTop = nil, nil, nil, topWas
    IsAltKeyDown = altWas or function() return false end
end
WoW.fire("READY_CHECK_FINISHED")
enter("none")
WoW.fire("READY_CHECK_FINISHED")
eq(rawget(saved() or {}, "anywhere"), nil, "  nothing saved")
SlashCmdList.PARSEPARTOUT("conso partout")
WoW.fire("READY_CHECK", "x", 35)
check(not Own.Anywhere() and not row:IsShown(), "  again: back to raids only")
local wasV = WoW.addonVersion
WoW.addonMeta["X-Dev"], WoW.addonVersion = nil, "1.12.0"
Own.SetAnywhere(true)
check(not Own.Anywhere(), "  never in a release")
Own.SetAnywhere(false)
WoW.addonMeta["X-Dev"], WoW.addonVersion = "1", wasV

-- The switch turned back to its default, then a demotion: the gate follows
-- (Codex on #259: the roster's callback compared with an old answer).
enter("raid")
S.SetRaidConsumables(false)
rank(4)
S.SetRaidConsumables(true)
check(Live._test.ready:IsEventRegistered("READY_CHECK"), "switch: back on in a raid, the check is heard")
rank(5)
eq(Own.On(), false, "  then demoted to member: off")
check(not Live._test.ready:IsEventRegistered("READY_CHECK"), "    and the check no longer heard")
rank(4)
check(Live._test.ready:IsEventRegistered("READY_CHECK"), "    promoted: heard again")
enter("none")

-- ===================== The settings page =====================
for _, p in ipairs(PP.Options._test.pages) do
    if p.key == "OPTIONS_CONSO" then p.frame:Show() end
end
-- Its two spec panels: the rows, titles and choices the player sees.
local consoPage, OT = nil, PP.Options._test
for _, p in ipairs(OT.pages) do if p.key == "OPTIONS_CONSO" then consoPage = p.frame end end
local conso = { }
for _, p in ipairs(OT.conso) do conso[#conso + 1] = p end
local function seen(what)
    local n = 0
    for _, p in ipairs(conso) do
        for _, w in ipairs(what == "heads" and { p.title } or p[what]) do if w:IsVisible() then n = n + 1 end end
    end
    return n
end
local function shown(list)
    local n = 0
    for _, w in ipairs(list) do if w:IsShown() then n = n + 1 end end
    return n
end
local function click(b) b:GetScript("OnClick")(b) end
eq(seen("rows"), #C.Lines("MAGE.frost"), "page: a line a need of the spec's list")
eq(conso[1].title:GetText(), "Givre |cff40d040(active)|r", "  under its client name")
check(OT.raidConsumables.note:GetText():find("Aline Dubois", 1, true), "  whose settings they are")
local r1 = conso[1].rows[1]
check(r1:GetChecked(), "  the first line ticked")
r1:SetChecked(false)
click(r1)
eq(Own.Ticked("MAGE.frost", C.Lines("MAGE.frost")[1]), false, "  a click unticks it")
check(conso[1].reset:IsShown(), "  and offers Wowhead's list back")
click(conso[1].reset)
check(r1:GetChecked() and not conso[1].reset:IsShown(), "  which ticks it again")
for _, r in ipairs(conso[1].rows) do if r:IsVisible() then r:GetScript("OnEnter")(r) end end
GROUPS, SPENT[12] = 2, { [1] = 31 }
PP.Options.Refresh()
eq(seen("heads") .. " " .. seen("rows"), "2 " .. (#C.Lines("MAGE.frost") + #C.Lines("MAGE.arcane")),
    "page: dual spec, both lists")
WoW.class, SPENT[11], SPENT[12] = "DRUID", { [2] = 31 }, { [2] = 31 }
PP.Options.Refresh()
eq(seen("heads") .. " " .. seen("tanks"), "1 2", "page: feral twice: one list, a choice for each group")
conso[1].tanks[2]:OpenMenu()
WoW.pickMenu(conso[1].tanks[2], 2)
eq(tostring(Own.FeralTank(1)) .. tostring(Own.FeralTank(2)), "falsetrue", "  Tank picked for the second group only")
eq(seen("heads"), 2, "  the second set to Tank: two lists")
S.SetRaidConsumablesFeralTank(2, false)
WoW.class, GROUPS, SPENT[11], SPENT[12] = "MAGE", 1, { [3] = 31 }, {}
S.SetRaidConsumables(false)
check(not r1:IsEnabled(), "page: off, the lines are greyed")
S.SetRaidConsumables(true)
check(r1:IsEnabled(), "  on, they aren't")
SPENT[11] = {}
PP.Options.Refresh()
eq(seen("rows"), 2, "page: no point spent: food and the Healthstone")
SPENT[11] = { [3] = 31 }

eq(#Own.CHECKS, 4, "page: the four equipment checks")
local box = OT.consoCheck_biome
S.SetRaidConsumables(false)
check(not box:IsEnabled(), "  greyed out with the switch off")
S.SetRaidConsumables(true)
check(box:IsEnabled(), "  and back")
eq(tostring(OT.consoCheck_broken:GetChecked()) .. tostring(box:GetChecked()), "truefalse", "  on, but the biome's")
box:SetChecked(true)
box:GetScript("OnClick")(box)
eq(saved().checks.biome, true, "  a tick is saved for the character")
box:SetChecked(false)
box:GetScript("OnClick")(box)
eq((saved() or {}).checks, nil, "  and back to the default, nothing is")

-- ===================== The demo =====================
local before = saved()
SlashCmdList.PARSEPARTOUT("demo conso")
local Demo = ns.ConsumablesDemo
check(Demo.Running(), "demo: /pp demo conso opens it, outside any instance")
local win, drow = Demo._test.frame()
check(drow:IsShown() and #Demo.Tiles() > 0, "  with a row")
for ci, class in ipairs(Demo.CLASSES) do
    for i, spec in ipairs(Demo.SPECS[class]) do
        click(win.classes[ci])
        click(win.specs[i])
        eq(Demo.List(), class .. "." .. spec, "demo: " .. class .. " " .. spec)
        for _, b in ipairs(win.scenes) do
            click(b)
            local has = {}
            for _, x in ipairs(Demo.Tiles()) do has[x.state] = true end
            local what = "  " .. class .. " " .. spec .. ", " .. b.scene
            if b.scene == "ready" then check(not has.none and not has.bags and not has.unknown, what .. ": nothing missing")
            elseif b.scene == "empty" then check(has.none and not has.on and not has.bags, what .. ": all missing")
            elseif b.scene == "unknown" then check(has.unknown and not has.none, what .. ": never missing")
            elseif b.scene == "bags" then
                check(has.bags and not has.on, what .. ": nothing used")
                local by, most, least = {}, 0, math.huge          -- the lines even, none left with a lone tile
                for _, t in ipairs(drow.tiles) do
                    if t:IsShown() then local y = select(5, t:GetPoint()); by[y] = (by[y] or 0) + 1 end
                end
                for _, n in pairs(by) do most, least = math.max(most, n), math.min(least, n) end
                check(most - least <= 1, what .. ": lines even (" .. most .. "/" .. least .. ")")
            else check(has.on and has.bags, what .. ": some of each") end
        end
    end
end
eq(seen("rows"), #C.Lines("DRUID.restoration"), "demo: the settings page is the invented character's")
local first = C.Lines("DRUID.restoration")[1].key
local had = #Demo.Tiles()
S.SetRaidConsumablesTick("DRUID.restoration", first, false)
eq(#Demo.Tiles(), had - 1, "  a tick changes the demo's row")
eq(saved(), before, "  and saves nothing")
eq(Own.On(), true, "  the player's own switch is untouched")
S.SetRaidConsumables(false)
eq(tostring(Own.On()) .. tostring(saved() and saved().on), "falsefalse", "  and still theirs to change, saved")
S.SetRaidConsumables(true)
-- The real row, while the demo runs: the logged-in character's list and ticks.
local class, list = Own.List()
eq(class .. " " .. list, "MAGE MAGE.frost", "demo: the real row keeps the logged-in character's list (Codex on #259)")
ParsePartoutDB.raidConsumables[ME] = { ticks = { ["MAGE.frost"] = { spellpower = false } } }
local real = {}
for _, x in ipairs(Live.Tiles()) do real[x.key] = true end
check(real.flask and not real.spellpower, "  and their own ticks")
S.SetRaidConsumablesCheck("broken", false)
eq(tostring(Own.Check("broken")) .. tostring(Live.HEAD.check("broken")), "falsetrue", "  and their own equipment checks")
S.SetRaidConsumablesCheck("broken", true)
ParsePartoutDB.raidConsumables[ME] = nil
-- Its header, and the off hand's name.
click(win.classes[1])
click(win.scenes[1])
local hands = {}
for _, b in ipairs(drow.tiles) do if b:IsShown() and b.data.kind == "weapon" then hands[#hands + 1] = b.name:GetText() end end
eq(table.concat(hands, ", "), "Main droite, Main gauche", "demo: a warrior's two hands, each named")
check(drow.parts.spec.text:GetText() == "Armes" and drow.parts.spec.icon:IsShown(), "  the spec and its icon")
check(untex(drow.parts.biome.text:GetText()):find("|cff72e572Forêt|r   |cffbfbfbf·|r   Hanté", 1, true), "  Zul'Gurub: the trinket's biome in green")
check(drow.parts.wear.text:GetText():find("72e572", 1, true) and shown(drow.cards) == 0, "  nothing worn out, no warning")
click(win.toggles[5])
check(drow.parts.wear.text:GetText():find("0 %", 1, true) and shown(drow.cards) == 2, "  gear trouble: a broken weapon, and an empty slot")
click(win.toggles[5])
click(win.toggles[6])
eq(shown(drow.cards), 1, "  the carrot left on")
drow.cards[1]:GetScript("OnEnter")(drow.cards[1])
eq(GameTooltip._item, Demo.CARROT, "    its tooltip on hover")
S.SetRaidConsumablesCheck("utility", false)
eq(shown(drow.cards), 0, "    unticked on the page: gone, saved nowhere")
check(not GameTooltip:IsShown(), "    its tooltip with it")
eq(saved(), nil, "    for the player either")
S.SetRaidConsumablesCheck("utility", true)
click(win.toggles[6])
click(win.toggles[7])
eq(untex(drow.parts.biome.text:GetText()), "Caverne", "  another raid: the trinket does nothing there")
drow.parts.biome:GetScript("OnEnter")(drow.parts.biome)
S.SetRaidConsumablesCheck("biome", true)
eq(shown(drow.cards), 1, "    said in a card when asked for")
S.SetRaidConsumablesCheck("biome", false)
local met = { FOREST = true, HAUNTED = true, CAVERN = true }
for _ = 3, #Demo.RAIDS do
    click(win.toggles[7])
    for _, k in ipairs(Demo.Head().biome.keys) do met[k] = true end
end
for _, k in ipairs(ns.BiomeData.ORDER) do
    check(met[k], "  a raid or a wing shows " .. k)
    check(io.open("Media/Biome_" .. k .. ".tga", "rb"), "    which has its icon")
    check(ns.ConsumablesRow.BiomeIcon(k):find("\\Media\\Biome_" .. k .. "$"), "      by its name")
end
for _, name in ipairs({ "Biome_COMPASS", "Durability" }) do check(io.open("Media/" .. name .. ".tga", "rb"), "  " .. name .. " exists") end
check(ns.ConsumablesRow.BiomeIcon():find("Biome_COMPASS$"), "  the compass with no biome")
click(win.toggles[7])
eq(#Demo.Head().biome.keys, 2, "  and back to the first")
click(win.toggles[8])
check(drow.glass:IsShown() and PP.db.theme == "auto", "  the glass, to look at: the setting untouched")
click(win.scenes[3])
check(drow.ready:IsShown(), "  all ready: one line")
click(win.scenes[1])
-- Every short name fits above its icon.
for _, lang in ipairs({ "fr", "en" }) do
    S.SetLanguage(lang)
    for _, cls in ipairs(Demo.CLASSES) do
        for _, spec in ipairs(Demo.SPECS[cls]) do
            for _, l in ipairs(C.Lines(cls .. "." .. spec)) do
                for _, h in ipairs(l.kind == "weapon" and { C.MAIN, C.OFF } or { false }) do
                    local n = Own.ShortName(l.key, h or nil, h ~= false)
                    local _, letters = n:gsub("[^\128-\191]", "")
                    if letters > 13 or n:find("CONSO_") then check(false, lang .. ": " .. n .. " fits above an icon") end
                end
            end
        end
    end
end
S.SetLanguage("auto")
click(win.toggles[4])
eq(seen("heads"), 2, "  dual spec: two lists")
S.SetLanguage("en")
eq(win.title:GetText(), "Ready check (demo)", "  its texts follow the language")
S.SetLanguage("auto")
do
    local f = select(2, Demo._test.frame())
    PP.db.raidConsoPos = { x = 40, y = 60 }
    Demo.Refresh()
    eq(select(4, f:GetPoint()), 40, "  at the player's own place")
    PP.db.raidConsoPos = nil
    Demo.Refresh()
    eq(select(2, f:GetPoint()), win, "  else above its window")
    f:GetScript("OnMouseUp")(f, "RightButton")
    check(not Demo.Running(), "  a right click closes it")
    SlashCmdList.PARSEPARTOUT("demo conso")
end
click(win.close)
check(not Demo.Running() and Own.Demo() == nil, "demo: closed")
eq(PP.Theme.Now(), "forever", "  its look with it")
eq(seen("rows"), #C.Lines("MAGE.frost"), "  the page is the player's again")
SlashCmdList.PARSEPARTOUT("demo conso")
check(Demo.Running(), "demo: open again")
WoW.fire("PLAYER_REGEN_DISABLED")
check(not Demo.Running(), "  a fight closes it")
SlashCmdList.PARSEPARTOUT("demo conso")
WoW.fire("READY_CHECK", "x", 35)
check(not Demo.Running(), "  so does a real ready check, whose window goes in the same place")
WoW.combat = true
SlashCmdList.PARSEPARTOUT("demo conso")
check(not Demo.Running(), "  and it doesn't open in one")
WoW.combat = false

done("test_raid_consumables_live")
