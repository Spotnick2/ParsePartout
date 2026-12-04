-- GroupesDemo.lua: the group board with invented data, on dev builds only
-- (#6, docs/GROUPES.md, "The demo"): /pp demo [groupe, quatre, plein, raid
-- [6 à 40] [inconnus], membre, vide ou un]; while it runs, /pp demo + or -
-- (a member joins or leaves) and chef (the lead passed or taken back).
--
-- A real core (Groupes.NewCore) hears invented guildmates through its own
-- OnMessage, from lines built and decoded as the wire would carry them. Its
-- sends go nowhere and its invites invite nobody; a few answers are played
-- back so every state can be seen: the first application of a session is
-- invited, the third refused; a listing gets applicants; an invited
-- applicant joins a few seconds later. It ends when our page hides or the
-- board is switched off, and nothing of it is saved (its serials included).
--
-- The guildmates, their notes and their GUIDs are wholly invented (the notes
-- stand for what players type, so they are data, not Locale strings).

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Groupes = PP.Groupes
local L = PP.L
local GroupesDemo = {}
PP.GroupesDemo = GroupesDemo

GroupesDemo.LEVEL = 58            -- the player's level only when the client can't say
GroupesDemo.REFRESH = 180         -- invented entries are heard again, as a real owner refreshes
GroupesDemo.SCENARIOS = { [""] = "solo", solo = "solo", groupe = "group", group = "group", plein = "full", full = "full",
                          quatre = "four", four = "four", raid = "raid", membre = "member", member = "member",
                          vide = "empty", empty = "empty", un = "one", one = "one" }

-- The player's own level: the demo filters as the live board does (a level
-- 47 doesn't see a group for 55 as compatible).
function GroupesDemo.Level()
    local lvl = UnitLevel and UnitLevel("player")
    if PP.API.IsSecret(lvl) or type(lvl) ~= "number" or lvl < 1 then return GroupesDemo.LEVEL end
    return lvl
end

local FIRST = { "Annick", "Hugo", "Léa", "Maxime", "Kira", "Paul", "Jeanne", "Éloi", "Maëlle", "Noé",
                "Rosalie", "Félix", "Anaïs", "Théo", "Zoé", "Gaël", "Inès", "Jérôme", "Océane", "Loïc" }
local LAST = { "Dubois", "Sapin", "Frêne", "Tilleul", "Orage", "Chêne", "Lapin", "Bouleau", "Érable", "Mélèze",
               "Saule", "Tremble", "Cèdre", "Pruche", "Épinette", "Noyer", "Charme", "Sorbier", "Aulne", "Hêtre" }
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local PEOPLE = 50
-- Guildmates with long names, for the rows' and the members' widths.
GroupesDemo.LONG_NAMES = { [7] = "Marie-Évangéline Bouleau-Tremblay", [25] = "Jean-Sébastien Létourneau-Gagnon",
                           [49] = "Anne-Clémentine Beauregard-Lévesque" }

-- Invented guildmate i: one name per i (a first name and a surname never
-- repeat together), a class, a level from 38 to 60.
function GroupesDemo.Person(i)
    local f = (i - 1) % #FIRST
    local s = ((i - 1) * 7 + math.floor((i - 1) / #FIRST)) % #LAST
    local level = 60 - ((i * 7) % 23)
    return { guid = string.format("Player-0-DE%06d", i), name = GroupesDemo.LONG_NAMES[i] or (FIRST[f + 1] .. " " .. LAST[s + 1]),
             classToken = CLASSES[(i * 5) % #CLASSES + 1], level = level, online = true, offline = false }
end

-- The board as it is heard: listings (by person), availabilities.
GroupesDemo.LISTINGS = {
    { who = 1, activity = 799, kind = "d", need = "1/1/1", size = 2, minLevel = 15, age = 2,
      note = "on part d'Orgrimmar, vocal pas obligatoire" },
    { who = 2, activity = 808, kind = "d", need = "0/1/2", size = 2, minLevel = 44, age = 6, note = "" },
    { who = 3, activity = 839, kind = "r", need = "2/4/9", size = 25, minLevel = 60, age = 12,
      note = "MC complet, butin au chef, départ 20 h" },
    { who = 4, activity = 0, kind = "a", need = "0/0/2", size = 2, minLevel = 45, age = 5,
      note = "quêtes élites aux Hinterlands, on finit la chaîne du marteau" },
    { who = 5, activity = 811, kind = "d", need = "1/0/2", size = 2, minLevel = 52, age = 18,
      note = "Course rapide jusqu'à l'Empereur, on connaît le chemin ; il faut un tank patient" },
    { who = 6, activity = 813, kind = "d", need = "0/1/1", size = 3, minLevel = 55, age = 1, note = "Haches-Tripes, tour rapide" },
    { who = 7, activity = 816, kind = "d", need = "1/1/2", size = 1, minLevel = 58, age = 25, note = "" },
    { who = 8, activity = 797, kind = "d", need = "1/0/0", size = 4, minLevel = 58, age = 7, note = "il nous manque juste le tank" },
    { who = 9, activity = 838, kind = "r", need = "1/3/8", size = 20, minLevel = 60, age = 30, note = "Onyxia, résistance au feu non requise" },
    { who = 10, activity = 836, kind = "r", need = "1/2/6", size = 11, minLevel = 56, age = 40, note = "" },
    { who = 11, activity = 1607, kind = nil, need = "0/1/1", size = 3, minLevel = 0, age = 3, note = "première fois ici, soyez indulgents" },
    { who = 12, activity = 809, kind = "d", need = "0/0/1", size = 4, minLevel = 45, age = 50,
      note = "il manque un DPS, on attend devant la porte" },
    { who = 13, activity = 803, kind = "d", need = "1/1/2", size = 1, minLevel = 26, age = 9, note = "Gnomeregan, quêtes de Gelbin" },
    { who = 14, activity = 805, kind = "d", need = "0/1/2", size = 2, minLevel = 28, age = 0, note = "" },
}
GroupesDemo.FLAGS = {
    { who = 15, kind = "d", activity = 803, roles = "d", age = 3, note = "Gnomeregan ou Mortemines, dispo 2 h" },
    { who = 16, kind = "a", activity = 0, roles = "thd", age = 9, note = "" },
    { who = 17, kind = "r", activity = 0, roles = "h", age = 15, note = "soins pour MC ou Onyxia ce soir" },
    { who = 18, kind = "d", activity = 0, roles = "t", age = 1, note = "" },
    { who = 19, kind = "d", activity = 808, roles = "hd", age = 22, note = "ZF pour la quête du marteau" },
    { who = 20, kind = "a", activity = 0, roles = "d", age = 40,
      note = "n'importe quoi tant que ça bouge, je suis là jusqu'à minuit" },
    -- A long name with a note at its 60 letters, for a long instance name;
    -- then a long instance name without a note (one line).
    { who = 49, kind = "d", activity = 801, roles = "d", age = 6,
      note = "Brassenoire pour les quêtes, puis on enchaîne si ça te tente" },
    { who = 50, kind = "d", activity = 816, roles = "d", age = 12, note = "" },
}
GroupesDemo.APPLY_NOTES = { "dispo 1 h, vocal ok", "", "première fois dans cette instance", "j'ai la clé" }
-- Alts, whose main the rows name.
GroupesDemo.MAINS = { [5] = 31, [12] = 33, [17] = 35 }

local demo          -- the running demo, or nil
local serialBase = 1000000

-- Invented guildmate i, unless the player has that name (then nobody).
local function people(d, i)
    local p = d.rows["Player-0-DE" .. string.format("%06d", i)]
    if p and p.name == d.self.name then return nil end
    return p
end

-- The line a guildmate would send, decoded as Comm would hand it over.
local function deliver(d, kind, m, channel, sender)
    if demo ~= d then return end
    local line = Groupes.Line(kind, m)
    local k, fields = PP.Wire.Decode(line)
    if k then d.core.OnMessage(k, fields, channel, sender) end
end

local function later(d, s, fn)
    C_Timer.After(s, function() if demo == d then fn() end end)
end

local function kindOf(id, fallback)
    if id == 0 then return fallback or "a" end
    local a = PP.GroupesLive.Activity(id)
    return a and a.kind or nil
end

local function groupChanged(d)
    local g = d.group
    g.size = 1
    for _ in pairs(g.guids) do g.size = g.size + 1 end
    g.inGroup = g.size > 1
    g.raid = g.size > 5
    d.core.GroupChanged()
end

-- An invited applicant accepts a few seconds later.
local function join(d, row)
    if d.group.guids[row.guid] then return end
    d.group.guids[row.guid] = true
    d.order[#d.order + 1] = row.guid
    if not d.group.inGroup then d.group.isLeader = true end
    groupChanged(d)
end

-- Applicants for the player's listing: invented guildmates outside the group
-- whose class can take a role still wanted and whose level passes.
local function applicants(d, fields)
    local id, need, minLevel = fields[1], fields[5] or "", tonumber(fields[7]) or 0
    local t, h, dd = need:match("^(%d+)/(%d+)/(%d+)$")
    local wanted = { t = tonumber(t) or 0, h = tonumber(h) or 0, d = tonumber(dd) or 0 }
    local count = d.scenario == "raid" and 5 or 3
    local sent = 0
    for i = 21, PEOPLE do
        if sent >= count then break end
        local row = people(d, i)
        if row and not d.group.guids[row.guid] and not d.applied[row.guid] and row.level >= minLevel then
            local can = PP.GroupesPanel.ClassRoles(row.classToken)
            local role
            for _, r in ipairs({ "h", "t", "d" }) do if can[r] and wanted[r] > 0 and not role then role = r end end
            if role then
                sent = sent + 1
                d.applied[row.guid] = true
                d.n = d.n + 1
                local op = serialBase + d.n
                local note = GroupesDemo.APPLY_NOTES[(sent - 1) % #GroupesDemo.APPLY_NOTES + 1]
                later(d, 1.5 + sent * 2, function()
                    deliver(d, "GA", { id = id, op = op, role = role, note = note }, "WHISPER", row.name)
                end)
            end
        end
    end
end

-- What the player's core sent, played back where the demo answers.
local function react(d, kind, fields, channel, target)
    if kind == "GA" then
        d.applications = d.applications + 1
        local code = d.applications == 1 and "i" or d.applications == 3 and "f" or nil
        if code then
            later(d, code == "i" and 4 or 7, function()
                deliver(d, "GR", { id = fields[1], op = fields[2], code = code }, "WHISPER", target)
            end)
        end
    elseif kind == "GL" and channel == "GUILD" and not d.listed[fields[1]] then
        d.listed[fields[1]] = true
        applicants(d, fields)
    end
end

local function seedEntries(d)
    if d.scenario == "empty" then return end
    for i, s in ipairs(GroupesDemo.LISTINGS) do
        if d.scenario == "one" and i > 1 then break end
        local row = people(d, s.who)
        local kind = s.kind or kindOf(s.activity)
        if row and kind and kindOf(s.activity, kind) == kind then
            local id = 2000000 + i
            d.seeds[#d.seeds + 1] = { kind = "GL", sender = row.name, age = s.age, m = { id = id, rev = id, kind = kind,
                activity = s.activity, need = s.need, size = s.size, minLevel = s.minLevel, note = s.note } }
        end
    end
    for i, s in ipairs(GroupesDemo.FLAGS) do
        if d.scenario == "one" then break end
        local row = people(d, s.who)
        if row then
            local id = 3000000 + i
            d.seeds[#d.seeds + 1] = { kind = "LF", sender = row.name, age = s.age, m = { id = id, rev = id, kind = s.kind,
                activity = s.activity, roles = s.roles, note = s.note } }
        end
    end
end

-- Every invented entry heard again, its age grown with the demo's time.
local function hearAll(d)
    local minutes = math.floor((GetTime() - d.started) / 60)
    for _, s in ipairs(d.seeds) do
        s.m.age = math.min(1440, s.age + minutes)
        deliver(d, s.kind, s.m, "GUILD", s.sender)
    end
    d.heard = GetTime()
end

-- The scenarios' groups: the player solo, leading a party of 3, of 4 (long
-- names, two "Hugo"), a full party of 5 (one long name) or a raid of 6 to 40
-- (24 by default; two members' classes unreadable), or a member of a party
-- of 3 whose leader has a listing. More than 5 is a raid.
local function setupGroup(d)
    local g = d.group
    local add = function(i)
        local row = people(d, i)
        if row then g.guids[row.guid] = true; d.order[#d.order + 1] = row.guid end
    end
    if d.scenario == "group" then
        g.isLeader = true; add(22); add(23)
    elseif d.scenario == "four" then
        g.isLeader = true; add(7); add(22); add(2)
    elseif d.scenario == "full" then
        g.isLeader = true; add(22); add(23); add(24); add(25)
    elseif d.scenario == "raid" then
        g.isLeader = true
        for i = 47 - ((d.raidSize or 24) - 1), 46 do add(i) end
        for _, i in ipairs(d.manyUnknown and { 41, 42, 43, 44, 45, 46 } or { 45, 46 }) do
            local row = people(d, i)
            if row and g.guids[row.guid] then d.unknown[row.guid] = true end
        end
    elseif d.scenario == "member" then
        g.isLeader = false; add(47); add(48)
        d.leader = people(d, 47) or people(d, 48)
        d.seeds[#d.seeds + 1] = { kind = "GL", sender = d.leader.name, age = 4, m = { id = 2000100, rev = 2000100,
            kind = "d", activity = 799, need = "1/1/0", size = 3, minLevel = 15, note = "Mortemines, on part bientôt" } }
    end
    g.size = 1
    for _ in pairs(g.guids) do g.size = g.size + 1 end
    g.inGroup = g.size > 1
    g.raid = g.size > 5
end

local function newDemo(scenario, raidSize, manyUnknown)
    local d = { scenario = scenario, raidSize = raidSize, manyUnknown = manyUnknown, rows = {}, byName = {}, seeds = {}, order = {}, unknown = {}, applied = {},
                listed = {}, n = 0, applications = 0, started = GetTime(),
                group = { inGroup = false, isLeader = false, size = 1, guids = {} } }
    local function plain(v) if PP.API.IsSecret(v) then return nil end return v end
    local guid, name = plain(UnitGUID("player")), plain(GetUnitName("player", false))
    local _, token = UnitClass("player")
    token = plain(token)
    d.self = { guid = type(guid) == "string" and guid or "Player-0-DE000000", name = type(name) == "string" and name or "?",
               level = GroupesDemo.Level(), classToken = token, online = true, offline = false }
    for i = 1, PEOPLE do
        local row = GroupesDemo.Person(i)
        if row.name ~= d.self.name then d.rows[row.guid], d.byName[row.name] = row, row end
    end
    d.rows[d.self.guid], d.byName[d.self.name] = d.self, d.self
    d.mains = {}
    for alt, main in pairs(GroupesDemo.MAINS) do
        local a, m = people(d, alt), people(d, main)
        if a and m then d.mains[a.guid] = m.name end
    end
    setupGroup(d)
    seedEntries(d)
    local lastSerial
    d.core = Groupes.NewCore({
        send = function(text, channel, target, done)
            local kind, fields = PP.Wire.Decode(text)
            if done then later(d, 0.2, function() done(true) end) end
            if kind then react(d, kind, fields, channel, target) end
        end,
        now = GetTime,
        after = function(s, fn) later(d, s, fn) end,
        random = function(lo, hi) return lo + math.random() * (hi - lo) end,
        guild = function() return "demo" end,
        lookup = function(n) return d.byName[n] end,
        byGuid = function(g) return d.rows[g] end,
        self = function() return d.self end,
        group = function() return d.group end,
        myLevel = function() return d.self.level end,
        myRoles = PP.GroupesLive.MyRoles,
        lockdown = function() return false end,
        activity = PP.GroupesLive.Activity,
        invite = function(n)
            local row = d.byName[n]
            if row then later(d, 3, function() join(d, row) end) end
            return true
        end,
        serial = function() lastSerial = Groupes.NextSerial(time(), lastSerial); return lastSerial end,
        changed = function() PP.GroupesLive.Changed() end,
    })
    d.source = {
        live = false,
        core = function() return demo == d and d.core or nil end,
        byGuid = function(g) return d.rows[g] end,
        mainName = function(g) return d.mains[g] end,
        me = function()
            local g = d.group
            return { guid = d.self.guid, level = d.self.level, roles = PP.GroupesLive.MyRoles(),
                     classToken = d.self.classToken, inGroup = g.inGroup, isLeader = g.isLeader, size = g.size,
                     raid = g.raid }
        end,
        members = function()
            local out = { { guid = d.self.guid, name = d.self.name, classToken = d.self.classToken, level = d.self.level, me = true } }
            for _, guid in ipairs(d.order) do
                local row = d.rows[guid]
                if d.group.guids[guid] then
                    out[#out + 1] = { guid = guid, name = row.name, level = row.level,
                                      classToken = not d.unknown[guid] and row.classToken or nil }
                end
            end
            return out, d.leader and d.leader.name or nil
        end,
        whisper = function() return false end,
    }
    return d
end

function GroupesDemo.Source() return demo and demo.source or nil end
function GroupesDemo.Active() return demo ~= nil end

-- /pp demo [scenario] (dev builds only: the slash command checks), with the
-- board on, through the real opener (the demo is the source before our page
-- shows, so nothing is asked of the guild).
-- A raid's options: its size (6 to 40) and "inconnus" (six members whose
-- class can't be read, instead of two), in either order.
GroupesDemo.UNKNOWN_WORDS = { inconnus = true, unknown = true }
function GroupesDemo.Start(arg)
    local words = {}
    for w in (arg or ""):gmatch("%S+") do words[#words + 1] = w end
    local word = words[1] or ""
    if GroupesDemo.CHANGES[word] then return GroupesDemo.Change(GroupesDemo.CHANGES[word]) end
    local scenario = GroupesDemo.SCENARIOS[word]
    local n, many, bad = nil, false, false
    for i = 2, #words do
        local num = tonumber(words[i])
        if num and n == nil then n = num
        elseif GroupesDemo.UNKNOWN_WORDS[words[i]] and not many then many = true
        else bad = true end
    end
    if not scenario or bad or ((n or many) and scenario ~= "raid") or (n and (n < 6 or n > 40 or n % 1 ~= 0)) then
        PP.API.Print(L("GROUPS_DEMO_USAGE")); return false
    end
    if not PP.GroupesLive.On() then PP.API.Print(L("GROUPS_OFF")); return false end
    GroupesDemo.Stop()
    local d = newDemo(scenario, n, many)
    demo = d
    hearAll(d)
    if scenario == "solo" then
        -- Four applications, where the level allows: the first is invited,
        -- the third refused, the others wait.
        local m = d.core.Model()
        for _, act in ipairs({ 799, 808, 805, 803 }) do
            for _, l in ipairs(m.listings) do
                if l.activity == act then
                    for _, r in ipairs({ "t", "h", "d" }) do
                        if d.core.Apply(l.key, r, act == 808 and "dispo jusqu'à 23 h, vocal ok" or "") then break end
                    end
                end
            end
        end
    end
    d.ticker = C_Timer.NewTicker(PP.GroupesLive.TICK, function()
        if demo ~= d then return end
        d.core.Tick()
        if GetTime() - d.heard >= GroupesDemo.REFRESH then hearAll(d) end
    end)
    if not PP.FinderTab.Open() then GroupesDemo.Stop(); return false end
    PP.GroupesLive.Changed()
    return true
end

-- While the demo runs: a guildmate joins (+) or the last one leaves (-),
-- or the player passes the lead to a member or takes it back (chef). The
-- open board and form follow, as they follow a live group.
GroupesDemo.CHANGES = { ["+"] = "join", ["-"] = "leave", chef = "lead", lead = "lead" }
function GroupesDemo.Change(what)
    local d = demo
    if not d then PP.API.Print(L("GROUPS_DEMO_USAGE")); return false end
    local g = d.group
    if what == "join" then
        if g.size >= 40 then return false end
        for i = 2, PEOPLE do
            local row = people(d, i)
            if row and not g.guids[row.guid] then
                g.guids[row.guid] = true
                d.order[#d.order + 1] = row.guid
                if not g.inGroup then g.isLeader = true end
                groupChanged(d)
                return true
            end
        end
        return false
    elseif what == "leave" then
        for k = #d.order, 1, -1 do
            local guid = d.order[k]
            if g.guids[guid] then
                g.guids[guid] = nil
                table.remove(d.order, k)
                if d.leader and d.leader.guid == guid then d.leader, g.isLeader = nil, true end
                groupChanged(d)
                return true
            end
        end
        return false
    end
    if not g.inGroup then return false end
    if g.isLeader then
        local first
        for _, guid in ipairs(d.order) do if g.guids[guid] and not first then first = d.rows[guid] end end
        g.isLeader, d.leader = false, first
    else
        g.isLeader, d.leader = true, nil
    end
    groupChanged(d)
    return true
end

function GroupesDemo.Stop()
    local d = demo
    if not d then return end
    demo = nil
    if d.ticker then d.ticker:Cancel() end
    d.core.Reset()
    PP.GroupesLive.Changed()
end

-- The demo lasts while our page shows.
PP.FinderTab.OnChange(function(what)
    if what == "hidden" then GroupesDemo.Stop() end
end)

GroupesDemo._test = { demo = function() return demo end }
