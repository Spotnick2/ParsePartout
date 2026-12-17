-- The guild on the world map (#173, docs/GUILD-MAP.md): the core (places,
-- bubbles, corner), its zone data, then the live side on a fake map: counts by
-- zone and by continent, one size at every zoom, no mouse taken, tooltips, the
-- tick in the map's menu, the switches, another guild, the gamepad map. Every
-- member is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

--------------------------------------------------------------------------------
-- The core, pure
--------------------------------------------------------------------------------

local C = loadPure("GuildMap.lua").GuildMap
local D = loadPure("GuildMapData.lua").GuildMapData

local zones = 0
for id, area in pairs(D.AREA) do
    zones = zones + 1
    check(type(id) == "number" and type(area) == "number" and area > 0, "map " .. tostring(id) .. " has an area")
end
eq(zones, 50, "fifty zones")
check(D.BUILD:find("^1%.60%.1%.%d+$") ~= nil, "the data names its build")
eq(D.AREA[947], nil, "  no continent nor world in it")

local function row(guid, name, level, zone, online)
    return { guid = guid, name = name, level = level, zone = zone, online = online, offline = not online }
end
-- 1 the world; 10 and 20 its continents; 11, 12 and 21 their zones.
local PARENT = { [1] = 0, [10] = 1, [20] = 1, [11] = 10, [12] = 10, [21] = 20 }
local function parentOf(id) return PARENT[id] end
local MAP = { ["Les Tarides"] = 11, ["Durotar"] = 12, ["Durotar (zone)"] = 12, ["Strangleronce"] = 21 }
local function mapOf(text) return MAP[text] end
local function isZone(id) return id == 11 or id == 12 or id == 21 end
local rows = {
    row("me", "Moi", 60, "Les Tarides", true),
    row("a", "Garance", 22, "Les Tarides", true),
    row("b", "Basile", 60, "Les Tarides", true),
    row("c", "Anouk", 60, "Les Tarides", true),
    row("d", "Dino", 12, "Durotar", true),
    row("e", "Elio", 13, "Durotar (zone)", true),
    row("f", "Flore", 40, "Strangleronce", true),
    row("g", "Gaspard", 40, "Les Mortemines", true),
    row("h", "Hugo", 40, nil, true),
    row("i", "Ines", 40, "Durotar", false),
}
local places, total = C.Places(rows, "me", mapOf)
eq(total, 8, "everyone online but the player")
eq(places[1].text .. " " .. places[1].count, "Les Tarides 3", "the most crowded place first")
local names = {}
for _, p in ipairs(places[1].people) do names[#names + 1] = p.name end
eq(table.concat(names, ", "), "Anouk, Basile, Garance", "  its people by level, then name")
eq(places[2].map .. " " .. places[2].count, "12 2", "two names of one map are one place")
eq(#places, 5, "  and three others: a zone, a dungeon, no zone")
rows[#rows + 1] = { guid = "z", name = "Zoe", level = 1 }
eq(C.Places(rows, "me", mapOf), nil, "a presence unknown: no count at all")
rows[#rows] = { guid = "me", name = "Moi", level = 1 }
check(C.Places(rows, "me", mapOf) ~= nil, "  the player's own doesn't matter")
rows[#rows] = nil

local function bubbles(shown)
    local out = {}
    for _, b in ipairs(C.Bubbles(places, shown, parentOf)) do out[#out + 1] = b.map .. ":" .. b.count end
    return table.concat(out, " ")
end
eq(bubbles(10), "11:3 12:2", "a continent: its own zones")
eq(bubbles(20), "21:1", "  the other one")
eq(bubbles(1), "10:5 20:1", "the world: each continent's sum")
eq(#C.Bubbles(places, 1, parentOf)[1].places, 2, "  with its zones")
eq(bubbles(11), "", "a zone has none")
PARENT[30], PARENT[31] = 31, 30
eq(#C.Bubbles({ { text = "x", map = 30, count = 1, people = {} } }, 1, parentOf), 0, "a looping map tree ends")

local c = C.Corner(places, 11, isZone)
check(c.here and c.count == 3 and #c.people == 3, "a zone's corner: who is here")
c = C.Corner({}, 11, isZone)
check(c.here and c.count == 0 and #c.people == 0, "  nobody: zero here")
c = C.Corner(places, 10, isZone)
eq(c.count, 8, "any other map's: everyone online")
eq(#c.zones .. " " .. #c.elsewhere .. " " .. c.unknown, "3 1 1", "  zones, elsewhere and unknown apart")
eq(c.elsewhere[1].text, "Les Mortemines", "  a dungeon is elsewhere")
c = C.Corner({}, 10, isZone)
check(not c.here and c.count == 0 and #c.zones == 0, "  nobody online: zero")

local many = {}
for i = 1, 16 do many[i] = i end
local cut, more = C.Cut(many, 15)
eq(#cut .. " " .. more, "16 0", "one over the limit is shown, not counted")
many[17] = 17
cut, more = C.Cut(many, 15)
eq(#cut .. " " .. more, "15 2", "two over: the first fifteen and 'and 2 more'")

--------------------------------------------------------------------------------
-- On the client
--------------------------------------------------------------------------------

RAID_CLASS_COLORS = { WARRIOR = { colorStr = "ffc69b6d" }, MAGE = { colorStr = "ff3fc7eb" } }
-- The real ids: Azeroth 947, Kalimdor 1414, the Eastern Kingdoms 1415.
local DARKSHORE, DUROTAR, STRANGLE
for id, area in pairs(D.AREA) do
    if area == 148 then DARKSHORE = id elseif area == 14 then DUROTAR = id elseif area == 33 then STRANGLE = id end
end
check(DARKSHORE and DUROTAR and STRANGLE, "three known zones are in the data")
local maps = {
    [947] = { name = "Azeroth" },
    [1414] = { name = "Kalimdor", parent = 947, rect = { [947] = { 0.1, 0.5, 0.2, 0.8 } } },
    [1415] = { name = "Royaumes de l'Est", parent = 947, rect = { [947] = { 0.6, 0.8, 0.2, 0.8 } } },
    -- French: the map's name isn't the zone's.
    [DARKSHORE] = { name = "Sombrivage", parent = 1414, rect = { [1414] = { 0.3, 0.5, 0.1, 0.3 } } },
    [DUROTAR] = { name = "Durotar", parent = 1414, rect = { [1414] = { 0.5, 0.7, 0.4, 0.6 } } },
    [STRANGLE] = { name = "Strangleronce", parent = 1415 },      -- no rect: the client may answer nothing
}
local areas = { [148] = "Sombrivage (Darkshore)", [14] = "Durotar", [33] = "Strangleronce" }

local n = 0
local function member(name, level, zone, online, note, rank)
    n = n + 1
    return { name = name, rank = rank or 5, level = level, class = "MAGE", zone = zone, online = online, note = note,
             guid = string.format("Player-1-%08X", 0xC00 + n) }
end
WoW.guild.ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member", "Initiate" }
WoW.guild.myRank = 5
WoW.guild.members = {
    { name = "Aline Dubois", rank = 5, level = 40, class = "MAGE", zone = "Durotar", online = true, guid = "Player-1-0000A11E" },
    member("Garance Orme", 60, "Sombrivage (Darkshore)", true, "Orange", 4),
    member("Basile Houx", 31, "Sombrivage (Darkshore)", true),
    member("Dino Laurier", 12, "Durotar", true),
    member("Flore Buis", 44, "Strangleronce", true),
    member("Gaspard Tilleul", 20, "Les Mortemines", true),
    member("Ines Charme", 20, "Durotar", false),
}
local map, fx = newWorldMapFrame(maps, areas)
local PP = loadAddon()
local Live, S = PP.GuildMapLive, PP.Settings
PP.Roster.Update()

local function plain(s) return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function corner() return Live._test.corner() end
local function shownBubbles()
    local out = {}
    for _, b in ipairs(Live._test.bubbles()) do out[#out + 1] = maps[b.data.map].name .. " " .. b.text:GetText() end
    table.sort(out)
    return table.concat(out, ", ")
end
-- Every bubble frame still showing, drawn on this map or left from another.
local function showing()
    local count = 0
    for _, w in ipairs(Live._test.all()) do if w:IsShown() then count = count + 1 end end
    return count
end
local function bubbleOf(id)
    for _, b in ipairs(Live._test.bubbles()) do if b.data.map == id then return b end end
end
local function tip()
    local out = {}
    for i, l in ipairs(GameTooltip._lines) do out[i] = plain(l) end
    return table.concat(out, "\n")
end
local function none(what)
    eq(#Live._test.bubbles(), 0, what .. ": no bubble")
    eq(showing(), 0, "  nor one left over")
    check(corner() == nil or not corner():IsShown(), "  no corner")
end
-- Hidden by the tick or the badge's click: only the badge, greyed out.
local function hidden(what)
    eq(#Live._test.bubbles(), 0, what .. ": no bubble")
    eq(showing(), 0, "  nor one left over")
    check(corner():IsShown(), "  the corner stays")
    eq(plain(corner().text:GetText()), "Membres de la guilde", "  without a count")
    eq(corner().edge._color[1], 0.5, "  in grey")
end
-- Shown, but the roster can't be read: the switch without a count.
local function waiting(what)
    eq(#Live._test.bubbles(), 0, what .. ": no bubble")
    eq(showing(), 0, "  nor one left over")
    check(corner():IsShown(), "  the corner stays")
    eq(plain(corner().text:GetText()), "Membres de la guilde", "  without a count")
    eq(corner().edge._color[1], Live.GOLD[1], "  in gold")
end
local function click() corner()._scripts.OnClick(corner(), "LeftButton") end
eq(next(PP.failures), nil, "loading records no failure")

none("the map closed")
map:Show()
eq(shownBubbles(), "Kalimdor 3, Royaumes de l'Est 1", "Azeroth: a count on each continent")
eq(plain(corner().text:GetText()), "5 en ligne", "  the corner: everyone online but the player")
fx.go(1414)
WoW.tick()
eq(shownBubbles(), "Durotar 1, Sombrivage 2", "Kalimdor: its zones, matched by the area's name, the player not counted")
fx.go(1415)
WoW.tick()
eq(shownBubbles(), "", "a zone the client gives no place for: no bubble")
eq(showing(), 0, "  and none left over from the other map")
eq(plain(corner().text:GetText()), "5 en ligne", "  still in the corner's count")

-- Where and how big: the middle of the zone, one size at every zoom.
fx.go(1414)
WoW.tick()
local b = bubbleOf(DARKSHORE)
local function at(w)
    local p, rel, rp, x, y = w:GetPoint(1)
    return p .. " " .. rp .. " " .. string.format("%.2f %.2f", x * w:GetScale(), y * w:GetScale()), rel
end
local where, rel = at(b)
eq(where, "CENTER TOPLEFT 400.80 -133.60", "a bubble is at its zone's middle")
check(rel == fx.canvas, "  on the canvas")
eq(b:GetNumPoints(), 1, "  one anchor")
eq(b:GetWidth(), 23, "  2.3 % of the map's width")
fx.zoom(4)
WoW.tick()
eq(b:GetScale(), 0.25, "zoomed in four times: a quarter of the scale, one size on screen")
eq((at(b)), where, "  at the same place on the canvas")
fx.size(2004, 1336)
WoW.tick()
eq((at(bubbleOf(DARKSHORE))), "CENTER TOPLEFT 801.60 -267.20", "the canvas resized: the place follows")
fx.room(500)
WoW.tick()
eq(bubbleOf(DARKSHORE):GetWidth(), 16, "a small map: never under 16")
fx.room(3000)
WoW.tick()
eq(bubbleOf(DARKSHORE):GetWidth(), 24, "a huge one: never over 24")
fx.room(1000); fx.size(1002, 668); fx.zoom(1)
WoW.tick()
eq(bubbleOf(DARKSHORE)._level, 2101, "over the zone's highlight")
eq(bubbleOf(DARKSHORE)._mouse, false, "a bubble takes no mouse")
eq(table.concat(corner()._registeredClicks, " "), "LeftButtonUp", "  the corner, a left click")
eq((at(corner())), "BOTTOMRIGHT BOTTOMRIGHT -4.00 37.00", "  above the quest log's toggle, whose left is RestedXP's")

-- The tooltips.
b = bubbleOf(DARKSHORE)
b._mouseOver = true
WoW.tick()
eq(GameTooltip:GetOwner(), nil, "over a bubble but not the map's: no tooltip")
fx.focus = true
WoW.tick()
eq(tip(), "Sombrivage\n60 Garance Orme\tOrange\n31 Basile Houx\t ", "a zone's: level, name and team, by level")
check(GameTooltip._lines[2]:find("|cff3fc7ebGarance Orme|r", 1, true) ~= nil, "  in their class colour")
b._mouseOver = false
WoW.tick()
eq(GameTooltip:IsShown(), false, "left: it closes")
local other = CreateFrame("Frame")
GameTooltip:SetOwner(other); GameTooltip:SetText("autre"); GameTooltip:Show()
b._mouseOver = true
WoW.tick()
eq(GameTooltip:GetOwner(), other, "another's tooltip isn't taken")
GameTooltip:Hide()
WoW.tick()
eq(GameTooltip:GetOwner(), b, "  once it goes, ours comes")
GameTooltip:SetOwner(other); GameTooltip:Show()
b._mouseOver = false
WoW.tick()
check(GameTooltip:IsShown() and GameTooltip:GetOwner() == other, "leaving never closes another's")
GameTooltip:Hide()
fx.go(947)
WoW.tick()
bubbleOf(1414)._mouseOver = true
WoW.tick()
eq(tip(), "Kalimdor\nSombrivage (Darkshore)\t2\nDurotar\t1", "a continent's: its zones and their counts")
for _, w in ipairs(Live._test.bubbles()) do w._mouseOver = false end
WoW.tick()
corner()._scripts.OnEnter(corner())
eq(tip(), "Membres de la guilde\nSombrivage (Darkshore)\t2\nDurotar\t1\nStrangleronce\t1\nAilleurs\nLes Mortemines\t1\nCliquez pour masquer",
   "the corner's: every place, the dungeons apart")
corner()._scripts.OnLeave(corner())
eq(GameTooltip:IsShown(), false, "  left: it closes")
fx.go(DARKSHORE)
WoW.tick()
eq(shownBubbles(), "", "a zone's map: no bubble")
eq(plain(corner().text:GetText()), "2 ici", "  the corner says who is here")
corner()._scripts.OnEnter(corner())
eq(tip(), "Membres de la guilde\n60 Garance Orme\tOrange\n31 Basile Houx\t \nCliquez pour masquer", "  and names them")
fx.go(STRANGLE)
WoW.guild.members[5].zone = "Durotar"
PP.Roster.Update()
eq(plain(corner().text:GetText()), "0 ici", "nobody here: the corner says so")
eq(tip(), "Membres de la guilde\nCliquez pour masquer", "  and its open tooltip follows")
corner()._scripts.OnLeave(corner())

-- A roster read while the map shows; one that changed nothing draws nothing.
fx.go(1414)
WoW.tick()
eq(shownBubbles(), "Durotar 2, Sombrivage 2", "someone changed zone: redrawn")
local draws, mapRect = 0, C_Map.GetMapRectOnMap
C_Map.GetMapRectOnMap = function(...) draws = draws + 1; return mapRect(...) end
PP.Roster.Update()
WoW.tick(); WoW.tick()
eq(draws, 0, "an unchanged read and idle frames draw nothing")
WoW.guild.members[4].online = WoW.MarkSecret({}, "online")
PP.Roster.Update()
waiting("a presence the client hides")
corner()._scripts.OnEnter(corner())
eq(tip(), "Membres de la guilde\nEn attente de la liste de la guilde\nCliquez pour masquer", "  its tooltip says why")
click()
hidden("  a click then hides")
eq(tip(), "Membres de la guilde\nCliquez pour afficher", "    its tooltip following")
click()
waiting("  another shows: the switch is still there")
corner()._scripts.OnLeave(corner())
WoW.guild.members[4].online = true
PP.Roster.Update()
eq(shownBubbles(), "Durotar 2, Sombrivage 2", "  back with it")

-- The map's own menu.
local items = fx.menu()
eq(#items, 2, "the map's filter menu: a divider and a tick")
eq(items[1].kind .. " " .. items[2].kind .. " " .. items[2].text, "divider checkbox Membres de la guilde", "  named in French")
eq(items[2].isSelected(), true, "  ticked by default")
items[2].select()
eq(items[2].isSelected(), false, "a click unticks it")
eq(rawget(PP.db, "guildMapShown"), false, "  saved")
hidden("unticked, the map still open")
WoW.tick()
PP.Roster.Update()
map:Hide(); map:Show()
hidden("  the same after a tick, a read or a new opening")
eq(#fx.menu(), 2, "  the menu keeps its tick, to bring them back")
items[2].select()
eq(shownBubbles(), "Durotar 2, Sombrivage 2", "ticked again: drawn at once")
eq(rawget(PP.db, "guildMapShown"), nil, "  the default isn't saved")
eq(corner().edge._color[1], Live.GOLD[1], "  the corner in gold again")

-- The corner's click (#176): the same setting as the menu's tick.
local asks, ask = 0, PP.Roster.Request
PP.Roster.Request = function(...) asks = asks + 1; return ask(...) end
corner()._scripts.OnEnter(corner())
click()
hidden("a click on the corner")
eq(fx.menu()[2].isSelected(), false, "  the menu's tick follows")
eq(tip(), "Membres de la guilde\nCliquez pour afficher", "  its tooltip too, at once")
fx.go(STRANGLE)
WoW.tick()
map:Hide(); map:Show()
hidden("  hidden on another map, and at a new opening")
eq(asks, 0, "  and the roster isn't asked for")
click()
eq(plain(corner().text:GetText()), "0 ici", "shown again where nobody is: the corner is still there")
eq(asks, 1, "  the roster asked for")
click()
local completeRows = PP.Roster.CompleteRows
PP.Roster.CompleteRows = function() return nil end
map:Hide(); map:Show()
hidden("hidden, opened before the roster is complete")
click()
waiting("  shown then: the switch stays")
PP.Roster.CompleteRows = completeRows
fx.go(1414)
WoW.tick()
eq(shownBubbles(), "Durotar 2, Sombrivage 2", "  and the bubbles are back")
bubbleOf(DUROTAR)._mouseOver = true
WoW.tick()
eq(GameTooltip:GetOwner(), bubbleOf(DUROTAR), "a bubble's tooltip is up")
fx.menu()[2].select()
eq(GameTooltip:IsShown(), false, "  hidden from the menu: it goes")
for _, w in ipairs(Live._test.all()) do w._mouseOver = false end
S.SetGuildMap(false)
none("hidden, then the module off")
S.SetGuildMap(true)
hidden("  on again: still hidden")
InputUtil = { IsGamepadUIEnabled = function() return true end }
WoW.tick()
none("hidden, with the gamepad")
InputUtil = nil
WoW.tick()
hidden("  back to the mouse")
click()
eq(shownBubbles(), "Durotar 2, Sombrivage 2", "shown again")
PP.Roster.Request = ask

-- The module's switch: nothing drawn, no menu entry, at once.
S.SetGuildMap(false)
none("switched off, the map open")
eq(#fx.menu(), 0, "  no menu entry")
S.SetGuildMap(true)
eq(shownBubbles(), "Durotar 2, Sombrivage 2", "switched on: drawn at once")
eq(#fx.menu(), 2, "  the entry is back")
eq(#fx.modifiers, 1, "  the menu was extended once")
S.SetLanguage("en")
eq(fx.menu()[2].text, "Guildmates", "in English")
eq(plain(corner().text:GetText()), "5 online", "  the corner too, at once")
S.SetLanguage("auto")

-- The gamepad's map has its own focus and cursor: left alone.
InputUtil = { IsGamepadUIEnabled = function() return true end }
fx.go(947)
WoW.tick()
none("the gamepad UI")
eq(#fx.menu(), 0, "  no menu entry")
InputUtil = nil
fx.go(1414)
WoW.tick()
eq(shownBubbles(), "Durotar 2, Sombrivage 2", "  back without it")
-- The style changing on the open map, nothing else moving (Codex on #175).
local asked, request = 0, PP.Roster.Request
PP.Roster.Request = function(...) asked = asked + 1; return request(...) end
local pad = false
InputUtil = { IsGamepadUIEnabled = function() return pad end }
bubbleOf(DUROTAR)._mouseOver = true
WoW.tick()
check(GameTooltip:IsShown(), "a bubble's tooltip is up")
pad = true
WoW.tick()
none("the gamepad taken up, the map open")
eq(GameTooltip:IsShown(), false, "  its tooltip goes")
map:Hide(); map:Show()
none("  nor at a new opening")
eq(asked, 0, "  and the roster isn't asked for")
pad = false
PP.Roster.Update()
WoW.tick()
eq(shownBubbles(), "Durotar 2, Sombrivage 2", "back to the mouse: drawn at once")
eq(asked, 1, "  and the roster asked for")
WoW.tick(); WoW.tick()
eq(asked, 1, "  once")
for _, w in ipairs(Live._test.all()) do w._mouseOver = false end
WoW.tick()
InputUtil, PP.Roster.Request = nil, request

-- The map closed; an error is recorded and never raised.
map:Hide()
none("closed")
C_Map.GetMapRectOnMap = function() error("rect refused") end
check(pcall(function() map:Show(); WoW.tick() end), "an error in the drawing doesn't raise")
check(PP.failures["guildmap"] ~= nil, "  and is recorded")
none("  nothing half drawn")
C_Map.GetMapRectOnMap = mapRect
PP.failures["guildmap"] = nil
map:Hide(); map:Show()
eq(shownBubbles(), "Durotar 2, Sombrivage 2", "drawn again at the next opening")
C_Map.GetMapRectOnMap = function() error("rect refused") end
fx.go(947)
WoW.tick()
none("an error on the next map: the last one's bubbles go")
-- One bubble already drawn when the next one fails, after a map without any:
-- none was counted yet (Codex on #175).
C_Map.GetMapRectOnMap = mapRect
fx.go(DARKSHORE)
WoW.tick()
local calls = 0
C_Map.GetMapRectOnMap = function(...)
    calls = calls + 1
    if calls == 2 then error("rect refused") end
    return mapRect(...)
end
fx.go(1414)
WoW.tick()
eq(calls, 2, "an error at the second bubble")
none("  the first one goes too")
C_Map.GetMapRectOnMap = mapRect
PP.failures["guildmap"] = nil
fx.go(DARKSHORE)
WoW.tick()
fx.go(1414)
WoW.tick()

-- Another guild: nothing, the menu's entry included.
WoW.guild.name = "Autre Guilde"
PP.Roster.Update()
none("another guild")
eq(#fx.menu(), 0, "  no menu entry")
WoW.guild.name = "Parse Partout"
PP.Roster.Update()
eq(shownBubbles(), "Durotar 2, Sombrivage 2", "back in Parse Partout: drawn again")
eq(next(PP.failures), nil, "no failure recorded")

done("test_guild_map")
