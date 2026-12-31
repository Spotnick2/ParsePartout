-- QuickJoinDemo.lua: /pp demo rejoindre (dev builds), the Quick Join page on
-- invented groups (#171), to look at it with nobody listed. Nothing is asked
-- or whispered, and it ends when the window closes.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Demo = {}
PP.QuickJoinDemo = Demo

local function group(n, minutes, names, known, details)
    details = details or { members = {} }
    details.zones = details.zones or {}
    local people = {}
    for i, k in ipairs(known) do
        people[i] = { guid = "demo-" .. n .. "-" .. i, name = k[1], classToken = k[2], tie = k[3] or "guild", rank = k[3] and 2 or 3, full = true }
    end
    return { guid = "demo-" .. n, id = n, canJoin = true, listed = minutes ~= nil, leaderGuid = people[1].guid, known = people,
             size = #details.members > 0 and #details.members or #people, names = names,
             at = minutes and GetTime() - minutes * 60 or nil, details = details }
end

function Demo.Start()
    if not PP.QuickJoinLive.On() then return PP.QuickJoinPanel.Open() end
    local function who(name, class, role, level) return { name = name, classToken = class, role = role, level = level or 60 } end
    local rows = {
        group(1, 0, { "Scholomance" }, { { "Garance Vaillefer", "DRUID" } },
            { leader = who("Garance Vaillefer", "DRUID"), comment = "Cherche tank et dps", members = { who("Garance Vaillefer", "DRUID", "HEALER") } }),
        group(2, 6, { "Stratholme", "Scholomance", "Pic Rochenoire" },
            { { "Armel Corbeau", "WARRIOR" }, { "Bastien Lune", "MAGE", "friend" }, { "Coline Orage", "PRIEST" }, { "Doriane Sable", "ROGUE" } },
            { leader = who("Armel Corbeau", "WARRIOR"), members = { who("Armel Corbeau", "WARRIOR", "TANK"), who("Bastien Lune", "MAGE", "DAMAGER"),
                who("Coline Orage", "PRIEST", "HEALER"), who("Doriane Sable", "ROGUE", "DAMAGER", 58) },
              zones = { ["Armel Corbeau"] = "Stratholme", ["Bastien Lune"] = "Orgrimmar", ["Coline Orage"] = "Maleterres de l'est" } }),
        group(3, 75, { "Cœur du Magma" }, { { "Églantine des Hauts-Plateaux", "PALADIN" } },
            { leader = who("Hector Brumaire", "WARLOCK"), members = {}, counts = { t = 3, h = 7, d = 18 },
              zones = { ["Hector Brumaire"] = "Mont Rochenoire", ["Églantine des Hauts-Plateaux"] = "Steppes ardentes" } }),
        group(4, nil, {}, { { "Isaure Ronce", nil, "friend" } }, nil),
    }
    rows[1].max, rows[2].max, rows[3].max, rows[3].size = 5, 5, 40, 28
    if PP.QuickJoinPanel.Open() then
        -- After the window's own first read and the page's opening, a frame later.
        C_Timer.After(0, function() PP.QuickJoinLive.SetDemo({ rows = rows, secret = 0 }) end)
    end
end
