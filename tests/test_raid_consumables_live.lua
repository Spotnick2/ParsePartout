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
local PP = loadAddon()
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
local s = states()
eq(tostring(s.flask) .. "/" .. tostring(s.food) .. "/" .. tostring(s.weapon) .. "/" .. tostring(s.spellpower),
    "2 h/En sac/Aucun/5 min", "  each tile and its state")
local point, rel, relPoint = row:GetPoint()
check(point == "BOTTOM" and rel == ReadyCheckFrame and relPoint == "TOP", "  above the game's window")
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
eq(states().flask, "?", "live: auras gone secret: unknown, never missing")
SECRET = false
local connected = true
UnitIsConnected = function() return connected end
WoW.group.units[1] = { guid = "Player-1-0000F00D", name = "Odile Brumefer", class = "WARLOCK" }
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.advance(0.01)
eq(states().healthstone, "Aucun", "live: a warlock joins: the Healthstone's tile")
connected = false
WoW.fire("UNIT_CONNECTION", "raid1", false)
WoW.advance(0.01)
eq(states().healthstone, nil, "  offline: gone")
WoW.fire("READY_CHECK_FINISHED")
enter("none")
WoW.fire("READY_CHECK", "x", 35)
check(not row:IsShown(), "live: outside, no row")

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
local conso = PP.Options._test.conso
local function shown(list)
    local n = 0
    for _, w in ipairs(list) do if w:IsShown() then n = n + 1 end end
    return n
end
local function click(b) b:GetScript("OnClick")(b) end
eq(shown(conso.rows), #C.Lines("MAGE.frost"), "page: a line a need of the spec's list")
eq(conso.heads[1].name:GetText(), "Givre |cff40d040(active)|r", "  under its client name")
check(PP.Options._test.consoHint:GetText():find("Aline Dubois", 1, true), "  whose settings they are")
local r1 = conso.rows[1]
check(r1.box:GetChecked(), "  the first line ticked")
r1.box:SetChecked(false)
click(r1.box)
eq(Own.Ticked("MAGE.frost", C.Lines("MAGE.frost")[1]), false, "  a click unticks it")
check(conso.heads[1].reset:IsShown(), "  and offers Wowhead's list back")
click(conso.heads[1].reset)
check(r1.box:GetChecked() and not conso.heads[1].reset:IsShown(), "  which ticks it again")
for _, r in ipairs(conso.rows) do if r:IsShown() then r:GetScript("OnEnter")(r) end end
GROUPS, SPENT[12] = 2, { [1] = 31 }
PP.Options.Refresh()
eq(shown(conso.heads) .. " " .. shown(conso.rows), "2 " .. (#C.Lines("MAGE.frost") + #C.Lines("MAGE.arcane")),
    "page: dual spec, both lists")
WoW.class, SPENT[11], SPENT[12] = "DRUID", { [2] = 31 }, { [2] = 31 }
PP.Options.Refresh()
eq(shown(conso.heads) .. " " .. shown(conso.tanks), "1 2", "page: feral twice: one list, a choice for each group")
click(conso.tanks[2][2])
eq(shown(conso.heads), 2, "  the second set to Tank: two lists")
S.SetRaidConsumablesFeralTank(2, false)
WoW.class, GROUPS, SPENT[11], SPENT[12] = "MAGE", 1, { [3] = 31 }, {}
S.SetRaidConsumables(false)
check(not r1.box:IsEnabled(), "page: off, the lines are greyed")
S.SetRaidConsumables(true)
check(r1.box:IsEnabled(), "  on, they aren't")
SPENT[11] = {}
PP.Options.Refresh()
eq(shown(conso.rows), 2, "page: no point spent: food and the Healthstone")
SPENT[11] = { [3] = 31 }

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
            elseif b.scene == "bags" then check(has.bags and not has.on, what .. ": nothing used")
            else check(has.on and has.bags, what .. ": some of each") end
        end
    end
end
eq(shown(conso.rows), #C.Lines("DRUID.restoration"), "demo: the settings page is the invented character's")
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
ParsePartoutDB.raidConsumables[ME] = nil
click(win.toggles[4])
eq(shown(conso.heads), 2, "  dual spec: two lists")
S.SetLanguage("en")
eq(win.title:GetText(), "Ready check (demo)", "  its texts follow the language")
S.SetLanguage("auto")
click(win.close)
check(not Demo.Running() and Own.Demo() == nil, "demo: closed")
eq(shown(conso.rows), #C.Lines("MAGE.frost"), "  the page is the player's again")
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
