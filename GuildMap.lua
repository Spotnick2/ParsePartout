-- GuildMap.lua: the guild on the world map, the core (#173, docs/GUILD-MAP.md).
-- Which online guildmates are in which zone, and what each map shows of them.
-- Pure: every client call is passed in, so the tests load it alone. The
-- frames, the map's menu and the switches are GuildMapLive.lua's.
--
--   Places(rows, self, mapOf)         the online rows by place, and their count
--   Bubbles(places, shown, parentOf)  one per direct child map of the shown one
--   Corner(places, shown, isZone)     the corner badge: who is here, or everywhere
--   Cut(list, max)                    a tooltip's first lines, and how many are left

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local GuildMap = {}
PP.GuildMap = GuildMap

GuildMap.MAX_NAMES = 15      -- a tooltip's guildmates
GuildMap.MAX_PLACES = 15     -- ...and its places
local DEPTH = 10             -- the map tree is three deep: a broken one never loops

local function byLevel(a, b)
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
    return a.name < b.name
end

-- The most crowded first, then by name.
local function byCount(a, b)
    if a.count ~= b.count then return a.count > b.count end
    return a.text < b.text
end

-- rows: the roster's complete read. self: the player's GUID, left out. mapOf:
-- a roster zone text's map, or nil (a dungeon, a raid, a battleground).
-- Returns { { text, map or nil, count, people } }, the most crowded first, and
-- how many are online. Someone online with no readable zone is at a place whose
-- text is "". Nil when another member's presence can't be told (neither online
-- nor offline: a secret flag): no count is better than a wrong one.
function GuildMap.Places(rows, self, mapOf)
    local places, byKey, total = {}, {}, 0
    for _, r in ipairs(rows) do
        if r.guid ~= self then
            if r.online then
                local text = r.zone or ""
                local map = text ~= "" and mapOf(text) or nil
                local key = map or text
                local p = byKey[key]
                if not p then
                    p = { text = text, map = map, count = 0, people = {} }
                    byKey[key] = p
                    places[#places + 1] = p
                end
                p.count = p.count + 1
                p.people[p.count] = r
                total = total + 1
            elseif not r.offline then
                return nil
            end
        end
    end
    for _, p in ipairs(places) do table.sort(p.people, byLevel) end
    table.sort(places, byCount)
    return places, total
end

-- The direct child of `shown` that `map` is or descends from, or nil.
local function childOf(map, shown, parentOf)
    for _ = 1, DEPTH do
        local parent = parentOf(map)
        if not parent or parent == 0 then return nil end
        if parent == shown then return map end
        map = parent
    end
    return nil
end

-- The bubbles of the map `shown`: { { map, count, places } }, by map id. A
-- place counts on the child of `shown` it descends from: a zone on its
-- continent, the whole continent on Azeroth.
function GuildMap.Bubbles(places, shown, parentOf)
    local out, byMap = {}, {}
    for _, p in ipairs(places) do
        local child = p.map and childOf(p.map, shown, parentOf)
        if child then
            local b = byMap[child]
            if not b then
                b = { map = child, count = 0, places = {} }
                byMap[child] = b
                out[#out + 1] = b
            end
            b.count = b.count + p.count
            b.places[#b.places + 1] = p
        end
    end
    table.sort(out, function(a, b) return a.map < b.map end)
    return out
end

-- The corner badge, a count of 0 included: it is also the switch (#176). On a
-- zone's map (isZone: one of the data's, never the map's type), who is there:
--   { here = true, count, people }
-- On any other, everyone online:
--   { count, zones = places on a map, elsewhere = the others, unknown = n }
function GuildMap.Corner(places, shown, isZone)
    if isZone(shown) then
        for _, p in ipairs(places) do
            if p.map == shown then return { here = true, count = p.count, people = p.people } end
        end
        return { here = true, count = 0, people = {} }
    end
    local c = { count = 0, zones = {}, elsewhere = {}, unknown = 0 }
    for _, p in ipairs(places) do
        c.count = c.count + p.count
        if p.map then c.zones[#c.zones + 1] = p
        elseif p.text ~= "" then c.elsewhere[#c.elsewhere + 1] = p
        else c.unknown = p.count end
    end
    return c
end

-- The first `max` of a list, and how many are left out. One line over the
-- limit is shown rather than counted: "and 1 more" takes the same room.
function GuildMap.Cut(list, max)
    if #list <= max + 1 then return list, 0 end
    local out = {}
    for i = 1, max do out[i] = list[i] end
    return out, #list - max
end
