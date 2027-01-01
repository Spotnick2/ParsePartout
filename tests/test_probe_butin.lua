-- PartoutProbe's loot recorder (Tools/PartoutProbe/Butin.lua, #324, M19): in a
-- raid instance only, by itself; rare items kept, the rest counted; never a
-- player's name or GUID. Runs locally only (CI skips it).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

LOOT_ITEM, LOOT_ITEM_MULTIPLE = "%s reçoit le butin : %s.", "%s reçoit le butin : %sx%d."
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "Vous recevez le butin : %s", "Vous recevez le butin : %s x%d"
LOOT_ITEM_PUSHED = "%s reçoit l’objet : %s."
LOOT_ITEM_WHILE_PLAYER_INELIGIBLE = "%s reçoit le butin : |TIcone:13|t%s"
local KIND = "raid"
IsInInstance = function() return KIND ~= "none", KIND end
local GUIDS = { player = "Player-1-0000000A", raid1 = "Player-1-0000000A", raid2 = "Player-1-0000000B" }
UnitGUID = function(unit) return GUIDS[unit] end
UnitIsVisible = function() return true end
UnitInRange = function() return WoW.MarkSecret(0.15625, "range") end
local QUALITY = { [101] = 4, [102] = 2, [103] = 3 }
C_Item.GetItemQualityByID = function(id) return QUALITY[id] end
local SLOTS = {}
GetNumLootItems = function() return #SLOTS end
GetLootSlotLink = function(i) return SLOTS[i].link end
GetLootSourceInfo = function(i) return unpack(SLOTS[i].from) end
C_PartyInfo.GetLootMethod = function() return 2 end
local function link(id) return "|cffa335ee|Hitem:" .. id .. "::::::::60:::::|h[Lame inventée]|h|r" end

loadAddon()
ParsePartout.API.AddOnVersion = function(name) return name == "ParsePartout" and "v9.9.9" or nil end
loadForeverProbe()
local P = loadPartoutProbe()
newChat()
local B = P.butin
check(B ~= nil, "Butin.lua loads with the probe (its TOC line)")
local d = B.db()
local function told(text, guid) WoW.fire("CHAT_MSG_LOOT", text, "Aline Dubois", "", "", "Aline Dubois", "", 0, 0, "", 0, 1, guid) end

KIND = "party"
told("Aline Dubois reçoit le butin : " .. link(101) .. ".", GUIDS.raid2)
WoW.fire("ENCOUNTER_END", 7, "Un", 1, 20, 1)
eq(#d.lines + #d.fights, 0, "a dungeon: nothing")
KIND = "raid"
WoW.fire("ENCOUNTER_START", 7, "Un", 1, 20)
WoW.fire("ENCOUNTER_END", 7, "Un", 1, 20, 1)
eq(#d.fights, 2, "a raid, nothing armed: the pull and the kill")
eq(d.fights[2].addon, '"v9.9.9"', "  with the addon's version")
WoW.advance(12)
told("Aline Dubois reçoit le butin : " .. link(101) .. "x2.", GUIDS.raid2)
local e = d.lines[1]
eq(table.concat({ e.item, e.count, e.who, e.visible, e.range, e.kill, e.since }, " "), "101 2 member true secret 7 12",
    "another's item: id, count, in sight, a secret range said, since the kill")
told("Vous recevez le butin : " .. link(103) .. " x3", GUIDS.player)
e = d.lines[2]
eq(e.who .. " " .. e.count .. " " .. e.format, "self 3 LOOT_ITEM_SELF", "one's own stack")
told("Aline Dubois reçoit le butin : " .. link(102) .. ".", GUIDS.raid2)
eq(#d.lines, 2, "a green: not kept")
eq(d.low.LOOT_ITEM, 1, "  counted")
told("Aline Dubois reçoit le butin : " .. link(199) .. ".", GUIDS.raid2)
eq(#d.lines, 3, "a quality unknown: kept")
told(WoW.Secret("text"), GUIDS.raid2)
eq(d.lines[4].text, "secret", "a secret line: said, never read")
eq(B.formatOf("Aline Dubois reçoit l’objet : " .. link(101) .. "."), "LOOT_ITEM_PUSHED", "an item given, apart")
eq(B.formatOf("Aline Dubois reçoit le butin : |TIcone:13|t" .. link(101)), "LOOT_ITEM_WHILE_PLAYER_INELIGIBLE", "one the player can't roll on, apart")
WoW.fire("ENCOUNTER_START", 8, "Deux", 1, 20)
told("Aline Dubois reçoit le butin : " .. link(101) .. ".", "Player-1-0000000C")
eq(tostring(d.lines[5].fighting) .. " " .. d.lines[5].who .. " " .. d.lines[5].kill, "true unknown 7", "in the next pull: said")

SLOTS = { { link = link(101), from = { "Creature-0-1-2-3-12345-0000ABCDEF", 1, "Creature-0-1-2-3-12346-0000ABCDEF", 2 } }, { link = link(102), from = { "Creature-0-1-2-3-12345-0000ABCDEF", 1 } } }
WoW.fire("LOOT_READY")
WoW.fire("LOOT_READY")
eq(#d.windows, 1, "a corpse's window, once")
eq(#d.windows[1].items .. " " .. table.concat(d.windows[1].items[1].from, ", "),
    "1 Creature-0-1-2-3-12345-0000ABCDEF x1, Creature-0-1-2-3-12346-0000ABCDEF x2", "  its rare items, from which corpses")
SLOTS = { { link = link(102), from = {} } }
WoW.fire("LOOT_READY")
eq(#d.windows, 1, "  only greens: not kept")

for _ = 1, 450 do told("Aline Dubois reçoit le butin : " .. link(101) .. ".", GUIDS.raid2) end
eq(#d.lines, 400, "400 lines kept")
local all = {}
local function walk(t) for k, v in pairs(t) do all[#all + 1] = tostring(k); if type(v) == "table" then walk(v) else all[#all + 1] = tostring(v) end end end
walk(d)
all = table.concat(all, " ")
check(not all:find("Aline", 1, true) and not all:find("Player-", 1, true) and not all:find("|h", 1, true), "never a name, a player's GUID or a link")
for _, c in ipairs({ { "Aline Dubois reçoit le butin : " .. link(101) .. ".", "LOOT_ITEM 1" }, { "Aline Dubois reçoit le butin : " .. link(101) .. "x4.", "LOOT_ITEM 4" },
                     { "Vous recevez le butin : " .. link(101), "LOOT_ITEM_SELF 1" }, { "Vous recevez le butin : " .. link(101) .. " x4", "LOOT_ITEM_SELF 4" } }) do
    told(c[1], GUIDS.raid2)
    eq(d.lines[#d.lines].format .. " " .. d.lines[#d.lines].count, c[2], "one or a stack, to another or to oneself: the family and the count")
end
SlashCmdList.FOREVERPROBE("partout butin")
check(not chatHas("butin"), "its report: never in chat")
done("test_probe_butin")
