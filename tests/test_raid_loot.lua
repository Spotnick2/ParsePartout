-- What a raid boss dropped, shown to the raid (#213, docs/RAID-HELPERS.md
-- section 14): whose loot a corpse is, the merge between several simulated
-- clients, what's posted; then on the client the events, the window, the
-- button, the group's messages, the demo. Off, nothing loads or listens.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PLUGIN, DIR = "ParsePartout_Raid", "Plugins/Raid/"
local SECRET = 77777
local function guid(npc, n, zone, kind)
    return (kind or "Creature") .. "-0-1-3001-" .. (zone or 7) .. "-" .. npc .. "-00000000" .. (n or "AA")
end
local function link(id, bonus)
    return "|cffa335ee|Hitem:" .. id .. (bonus and string.rep(":", 12) .. "1:" .. bonus or "::::::::20:257::::::") .. "|h[Objet " .. id .. "]|h|r"
end
local function row(id, from, quality, l) return { kind = 1, link = l or link(id), quality = quality or 4, from = from } end

-- ===================== The core =====================
local pure = { ok = true }
assert(loadfile("Wire.lua"))()
assert(loadfile("Bank.lua"))()
assert(loadfile(DIR .. "BossData.lua"))(PLUGIN, pure)
assert(loadfile(DIR .. "Loot.lua"))(PLUGIN, pure)
local Loot, Wire, Bank = pure.Loot, ParsePartout.Wire, ParsePartout.Bank

do
    local kind, zone, id = Loot.Source("Creature-0-3112-3001-42-249790-0000ABCDEF")
    eq(tostring(kind) .. " " .. tostring(zone) .. " " .. tostring(id), "Creature 42 249790", "a corpse's GUID")
    eq(Loot.Source(guid(5, "AA", 7, "GameObject")), "GameObject", "a chest's")
    for _, bad in ipairs({ "Player-1-00000001", "Item-0-1-3001-7-5-00", "Creature-0-1", "", 5 }) do
        eq(Loot.Source(bad), nil, "not a source: " .. tostring(bad))
    end
end

local clock = 1000
local function client()
    local c = { loot = {}, changes = {}, dungeon = {} }
    local function at(slot) return c.loot[slot] end
    c.core = Loot.New({
        bosses = pure.BossData, dungeonBoss = function(npc) return c.dungeon[npc] == true end,
        isSecret = function(v) return v == SECRET end, now = function() return clock end,
        itemKey = Bank.ItemKey, encode = Wire.Encode,
        changed = function(list, fresh) c.changes[#c.changes + 1] = { list = list, fresh = fresh } end,
        loot = {
            count = function() return #c.loot end,
            type = function(s) return at(s).kind end,
            link = function(s) return at(s).link end,
            info = function(s) return 1, "x", 1, nil, at(s).quality end,
            sources = function(s) return unpack(at(s).from) end,
        },
    })
    return c
end
local function show(c, list)
    list = list or c.core.Newest()
    if not list then return "" end
    local t = {}
    for _, item in ipairs(list.items) do t[#t + 1] = item .. "x" .. c.core.Total(list, item) end
    table.sort(t)
    return list.enc .. "/" .. list.zone .. " " .. table.concat(t, " ")
end
local function hand(from, ...)       -- from's messages, to each other client; how many
    local out = from.core.Outgoing()
    for _, m in ipairs(out) do
        check(#m.text <= 255, "a message fits: " .. #m.text)
        local kind, fields = Wire.Decode(m.text)
        for _, to in ipairs({ ... }) do to.core.Receive(kind, fields) end
        m.sent()
    end
    return #out
end
-- Two bosses with one encounter each, from the generated list.
local BOSS, ENC, ADD, BOSS2, ENC2
do
    local homes = {}
    for _, npcs in pairs(pure.BossData) do for npc, b in pairs(npcs) do if b then homes[npc] = (homes[npc] or 0) + 1 end end end
    local encs = {}
    for enc in pairs(pure.BossData) do encs[#encs + 1] = enc end
    table.sort(encs)
    for _, enc in ipairs(encs) do
        local boss, add
        for npc, b in pairs(pure.BossData[enc]) do
            if b and homes[npc] == 1 then boss = boss or npc elseif not b then add = add or npc end
        end
        if boss and add and not ENC then BOSS, ENC, ADD = boss, enc, add
        elseif boss and not ENC2 and ENC then BOSS2, ENC2 = boss, enc end
    end
end
check(ENC and ENC2, "the list has two such bosses")

do  -- whose loot
    local c = client()
    eq(c.core.Encounter(guid(BOSS)), ENC, "a boss's corpse, its kill missed: its encounter's")
    eq(c.core.Encounter(guid(ADD)), nil, "  an add's: nobody's")
    eq(c.core.Encounter(guid(5, "AA", 7, "GameObject")), nil, "  a chest: nobody's")
    eq(c.core.Encounter(guid(999)), nil, "  ordinary trash: nobody's")
    c.core.Kill(ENC, "B", 0)
    eq(c.core.Encounter(guid(ADD)), nil, "a wipe: no kill")
    c.core.Kill(ENC, "B", 1)
    eq(c.core.Encounter(guid(ADD)), ENC, "after the kill: an add's")
    eq(c.core.Encounter(guid(5, "AA", 7, "GameObject")), ENC, "  a chest")
    eq(c.core.Encounter(guid(999)), nil, "  never ordinary trash")
    eq(c.core.Encounter(guid(BOSS2)), ENC2, "  another boss's stays its own")
    clock = clock + Loot.OPEN
    eq(c.core.Encounter(guid(ADD)), ENC, "5 min later: still")
    clock = clock + 1
    eq(c.core.Encounter(guid(ADD)), nil, "  past them: no more")
    c.core.Kill(ENC, "B", 1)
    c.core.Pull()
    eq(c.core.Encounter(guid(ADD)), nil, "the next pull: no more")
    c.core.Kill(SECRET, "B", 1); c.core.Kill(ENC, "B", SECRET)
    eq(c.core.Encounter(guid(ADD)), nil, "a secret encounter or result: no kill")
end
do  -- the council, in two encounters
    local c = client()
    eq(c.core.Encounter(guid(250082)), nil, "a boss of two encounters, no kill seen: nobody's")
    c.core.Kill(3347, "Conseil", 1); c.core.Pull()
    eq(c.core.Encounter(guid(250082)), 3347, "  the one seen killed")
    c.core.Kill(3337, "Bandalar", 1); c.core.Pull()
    eq(c.core.Encounter(guid(250082)), nil, "  both seen: nobody's")
end
do  -- the read
    local c = client()
    c.core.Kill(ENC, "B", 1)
    c.loot = { row(100, { guid(BOSS), 1 }), row(101, { guid(BOSS), 1 }, 2), { kind = 3, link = link(9), quality = 4, from = { guid(BOSS), 1 } },
        row(100, { guid(BOSS), 1 }), row(102, { guid(BOSS), 1, guid(999), 1 }, 3), row(103, { guid(999), 1 }) }
    eq(c.core.Read(), false, "read whole")
    eq(show(c), ENC .. "/7 100x2 102x1", "two copies count two; no green, currency or trash's; a shared row gives each source its own")
    check(c.changes[1].fresh and #c.changes == 1, "  one change, a list begun")
    c.core.Read()
    eq(#c.changes, 1, "  the same corpse again: nothing new")
    c.loot = { row(100, { guid(BOSS), 1 }) }
    c.core.Read()
    eq(show(c), ENC .. "/7 100x2 102x1", "  half taken: nothing lost")
    c.loot = { row(100, { guid(ADD, "BB"), 1 }), row(104, { guid(ADD, "BB"), 1 }, 4, link(104, 12745)) }
    c.core.Read()
    eq(show(c), ENC .. "/7 100x3 102x1 104:12745x1", "another corpse of the kill adds up, a suffix kept")
    check(not c.changes[2].fresh, "  the same list")
    c.loot = { { kind = 1, quality = 4, from = { guid(BOSS), 1 } }, row(105, { guid(BOSS), 1 }) }
    eq(c.core.Read(), true, "a link not there yet: to read again")
    check(show(c):find("105x1", 1, true), "  the rest is in")
    c.loot = { row(106, { guid(BOSS), 1 }, SECRET), row(107, { SECRET, 1 }), { kind = SECRET } }
    eq(c.core.Read(), true, "a secret quality: to read again")
    check(not show(c):find("10[67]"), "  a secret source: not read")
    c.core.Pull()
    c.loot = { row(108, { guid(ADD, "BB"), 1 }) }
    c.core.Read()
    check(show(c):find("108x1", 1, true), "a corpse already listed stays its kill's after a pull")
    c.core.Clear()
    eq(c.core.Newest(), nil, "cleared: nothing")
    eq(c.core.Encounter(guid(ADD, "BB")), nil, "  not whose a corpse was either")
end
do  -- several clients
    local a, b, z = client(), client(), client()
    for _, c in ipairs({ a, b, z }) do c.core.Kill(ENC, "B", 1) end
    a.loot = { row(100, { guid(BOSS), 1 }), row(101, { guid(BOSS), 1 }) }
    b.loot = { row(101, { guid(BOSS), 1 }) }
    a.core.Read(); b.core.Read()
    eq(hand(a, b, z), 1, "the opener tells the others, once")
    eq(hand(a, b, z), 0, "  and no more")
    eq(hand(b, a, z), 0, "  a second one who saw no more: nothing to say")
    eq(show(z), ENC .. "/7 100x1 101x1", "a client that opened nothing has the list")
    eq(show(b), show(a), "  the same everywhere")
    b.loot = { row(101, { guid(BOSS), 1 }), row(101, { guid(BOSS), 1 }) }
    b.core.Read()
    eq(hand(b, a, z), 1, "one who sees a second copy says so")
    eq(show(z), ENC .. "/7 100x1 101x2", "  the larger count, not the sum")
    -- another copy of the instance
    a.loot = { row(100, { guid(BOSS, "AA", 8), 1 }) }
    a.core.Read(); hand(a, z)
    eq(show(z), ENC .. "/8 100x1", "another instance's kill: another list")
end
do  -- a long list, in any order, a part lost
    local a, b = client(), client()
    a.core.Kill(ENC, "B", 1)
    for i = 1, 30 do a.loot[i] = row(200000 + i, { guid(BOSS), 1 }, 4, link(200000 + i, 12345)) end
    a.core.Read()
    local out = a.core.Outgoing()
    check(#out > 1, "a long list: several messages, " .. #out)
    for i = #out, 1, -1 do
        check(#out[i].text <= 255, "  each fits")
        local k, f = Wire.Decode(out[i].text)
        if i ~= 1 then b.core.Receive(k, f) end
    end
    local held = #b.core.Newest().items
    check(held > 0 and held < 30, "  one lost: a shorter list, " .. held)
    eq(#a.core.Outgoing(), #out, "  nothing sent yet: all still to say")
    b.core.Receive(Wire.Decode(out[1].text))
    eq(#b.core.Newest().items, 30, "  it comes: all of it")
end
do  -- a pull
    local a, z = client(), client()
    a.core.Kill(ENC, "B", 1); z.core.Kill(ENC, "B", 1)
    a.loot = { row(100, { guid(BOSS), 1 }) }
    a.core.Read()
    local out = a.core.Outgoing()
    a.core.Pull()
    eq(#a.core.Outgoing(), 0, "a pull: what wasn't sent never is")
    z.core.Pull()
    z.core.Receive(Wire.Decode(out[1].text))
    eq(show(z), ENC .. "/7 100x1", "heard after a pull: listed")
    eq(z.changes[1].fresh, false, "  but no reason to open")
    z.core.Kill(ENC2, "C", 1)
    z.core.Receive(Wire.Decode(Wire.Encode("BL", "1", ENC2, guid(BOSS2), "100*1")))
    eq(z.changes[2].fresh, true, "  the next kill's is")
    z.core.Pull()
    z.loot = { row(100, { guid(BOSS, "AA", 9), 1 }) }
    z.core.Read()
    eq(z.changes[3].fresh, true, "  what the player opens is, a pull or not")
    z.core.Receive(Wire.Decode(Wire.Encode("BL", "1", ENC2, guid(BOSS, "AA", 9), "101*1")))
    eq(show(z), ENC .. "/9 100x1 101x1", "a corpse is one encounter's, whatever a message says")
end
do  -- not what we write
    local c = client()
    local G = guid(BOSS)
    for _, f in ipairs({ { "2", ENC, G, "5*1" }, { "1", "x", G, "5*1" }, { "1", ENC, "Player-1-01", "5*1" }, { "1", ENC, G },
        { "1", ENC, G, "5*0" }, { "1", ENC, G, "5*100" }, { "1", ENC, G, "5" }, { "1", ENC, G, "a*1" }, { "1", ENC, G, "5:*1" },
        { "1", ENC, G, "5*1", "5:1:2*1" }, { "1", ENC, G, "5*-1" }, {}, { "1" }, { "1", ENC } }) do
        for i = 1, #f do f[i] = tostring(f[i]) end
        c.core.Receive("BL", f)
    end
    c.core.Receive("BP", { "1", tostring(ENC), "x", "5*1" })
    eq(#c.changes, 0, "a message we don't write changes nothing")
    eq(c.core.Newest(), nil, "  no list")
    for i = 1, 45 do c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS, "AA", i), "5*1" }) end
    eq(show(c), ENC .. "/45 5x1", "many lists: the newest")
    c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS, "BB", 1), "6*1" })
    eq(show(c), ENC .. "/1 6x1", "  the oldest forgotten")
    c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS, "AA", 45), "7*1" })
    for i = 100, 130 do c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS, "AA", i), "5*0" }) end
    check(c.core.Newest() ~= nil, "  a count of 0 is refused: it pushes no list out")
    c = client()
    for i = 1, 45 do c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS, string.format("%02X", i), 45), "5*1" }) end
    eq(show(c), ENC .. "/45 5x" .. Loot.SOURCES, "  its sources bounded")
end
do  -- posted
    local a, b = client(), client()
    a.core.Kill(ENC, "B", 1)
    local function list(c) return c.core.Newest() end
    local function left(c)
        local t = {}
        for _, it in ipairs(c.core.Unposted(list(c))) do t[#t + 1] = it.item .. "x" .. it.count .. "/" .. it.total end
        return table.concat(t, " ")
    end
    a.loot = { row(100, { guid(BOSS), 1 }) }
    a.core.Read(); hand(a, b)
    b.loot = { row(100, { guid(ADD, "BB"), 1 }), row(101, { guid(ADD, "BB"), 1 }) }
    b.core.Kill(ENC, "B", 1)
    b.core.Read()
    local function post(c, ...)
        local texts, all = c.core.PostedMessages(list(c), c.core.Unposted(list(c)))
        c.core.Posted(list(c), all)
        for _, t in ipairs(texts) do for _, to in ipairs({ ... }) do to.core.Receive(Wire.Decode(t)) end end
    end
    post(a, b)
    eq(left(a), "", "posted: nothing left")
    eq(left(b), "100x1/2 101x1/1", "  who knew more still has it to post")
    post(b, a)
    hand(b, a)
    eq(left(a), "", "the second copy posted (a total of 2), said before the loot itself: nothing left")
    eq(show(a), ENC .. "/7 100x2 101x1", "  though it has both")
end
do  -- links another addon, or anyone, wrote in the group's chat
    local c = client()
    local function left()
        local t = {}
        for _, it in ipairs(c.core.Unposted(c.core.Newest())) do t[#t + 1] = it.item .. "x" .. it.count .. "/" .. it.total end
        return table.concat(t, " ")
    end
    c.core.Chat(link(100))
    c.core.Kill(ENC, "B", 1)
    c.core.Chat(SECRET); c.core.Chat("rien ici"); c.core.Chat("|Hspell:5|h[Sort]|h")
    c.core.Chat("{rt3} Gargul : " .. link(100))
    c.core.Chat(link(102, 7))
    eq(#c.changes, 0, "a link before the list: remembered, nothing drawn")
    c.loot = { row(100, { guid(BOSS), 1 }), row(100, { guid(ADD), 1 }), row(101, { guid(BOSS), 1 }), row(102, { guid(BOSS), 1 }),
        row(102, { guid(BOSS), 1 }, 4, link(102, 7)) }
    c.core.Read()
    eq(left(), "100x1/2 101x1/1 102x1/1", "  then posted: one copy, its suffix alone; not what was said before the kill")
    local n = #c.changes
    c.core.Chat("bravo")
    eq(#c.changes, n, "  a line with no link: nothing drawn")
    c.core.Chat("Reste " .. link(101) .. " " .. link(100) .. " et " .. link(102))
    eq(left(), "", "three links in a line: all posted")
    eq(#c.changes, n + 1, "  drawn once")
    eq(c.changes[#c.changes].fresh, false, "  and it opens nothing")
    c.loot = { row(103, { guid(BOSS, "CC"), 1 }), row(103, { guid(BOSS, "CD"), 1 }) }
    c.core.Read()
    c.core.Chat("Butin (B) : " .. link(103) .. " x2")
    eq(left(), "", "« x2 » after a link: two copies")
    c.core.Posted(c.core.Newest(), { { item = "103", count = 2 } })
    c.loot = { row(103, { guid(BOSS, "CE"), 1 }) }
    c.core.Read()
    eq(left(), "103x1/3", "the same post, read in chat and told by the addon: counted once")
    c.core.Kill(ENC2, "C", 1)
    c.loot = { row(103, { guid(BOSS2), 1 }) }
    c.core.Read()
    eq(left(), "103x1/1", "the next kill: its links start over")
    c.core.Kill(ENC, "B", 1)
    n = #c.changes
    c.core.Chat(link(103))
    eq(left(), "103x1/1", "  a new kill's links aren't the list before's")
    eq(#c.changes, n, "    nor redraw it")
    c.loot = { row(103, { guid(BOSS2, "AB", 9), 1 }) }
    c.core.Read()
    eq(left(), "103x1/1", "  nor another boss's, its corpse opened late")

    c = client()                         -- a /reload after the kill: no kill seen
    c.core.Chat(link(100))
    c.loot = { row(100, { guid(BOSS), 1 }) }
    c.core.Read()
    eq(left(), "100x1/1", "no kill seen, no list: a link says nothing")
    c.core.Chat(link(100))
    eq(left(), "", "  with a list: the newest one's")
end
do  -- the chat's lines
    local items = {}
    for i = 1, 6 do items[i] = { item = tostring(i), count = i == 2 and 3 or 1, link = link(200000 + i) } end
    local lines = Loot.Lines("Butin (X) : ", items, 255)
    check(#lines > 1, "several lines")
    local all, n = "", 0
    for _, l in ipairs(lines) do
        check(#l.text <= 255 and l.text:sub(1, 12) == "Butin (X) : ", "  each fits, with its head")
        all, n = all .. l.text, n + #l.items
    end
    eq(n, 6, "  every item")
    for i = 1, 6 do check(all:find(link(200000 + i), 1, true), "  its link whole") end
    check(all:find(link(200002) .. " x3", 1, true), "  a count")
end

-- ===================== The client =====================
WoW.level = 60
WoW.guild = { name = "Parse Partout", myRank = 1, ranks = { "GM", "Member" }, members = {
    { name = "Aline Dubois", rank = 1, level = 60, class = "WARRIOR", className = "Guerrier", note = "", online = true, guid = "Player-1-0000A11E" } } }
local plugin, loads = nil, 0
local stubLoad = C_AddOns.LoadAddOn
C_AddOns.LoadAddOn = function(name)
    if name ~= PLUGIN then return stubLoad(name) end
    loads = loads + 1
    plugin = {}
    for line in io.open(DIR .. PLUGIN .. ".toc"):lines() do
        line = line:gsub("%s+$", "")
        if line:match("%.lua$") and not line:match("^#") then assert(loadfile(DIR .. line))(PLUGIN, plugin) end
    end
    return true
end
IsAltKeyDown = function() return false end
local loot = {}
GetNumLootItems = function() return #loot end
GetLootSlotType = function(i) return loot[i].kind end
GetLootSlotLink = function(i) return loot[i].link end
GetLootSlotInfo = function(i) return 1, "x", 1, nil, loot[i].quality end
GetLootSourceInfo = function(i) return unpack(loot[i].from) end
local function enter(kind)
    WoW.inInstance, WoW.instanceID = kind, 3001
    WoW.fire("PLAYER_ENTERING_WORLD", false, false)
end
for i = 100, 110 do WoW.items[i] = { name = "Objet " .. i, icon = 1000 + i, quality = 4 } end
WoW.items[200] = { name = "Lent", icon = 1200, quality = 4, cold = true }
local function party(raid) WoW.group = { raid = raid, units = { { guid = "Player-1-00000002", name = "Bastien Roy" } } } end

local PP = loadAddon({ plugins = true })
local S, T = PP.Settings, PP.Theme
eq(PP.db.raidLoot, true, "on by default")
for _, set in ipairs({ "SetRaidRepair", "SetRaidReal", "SetRaidLoot" }) do S[set](false) end
eq(rawget(ParsePartoutDB, "raidLoot"), false, "  turned off: saved")
party(true)
enter("raid")
eq(loads, 0, "off: a raid loads nothing")
S.SetRaidLoot(true)
eq(loads, 1, "turned on inside: loaded")
eq(rawget(ParsePartoutDB, "raidLoot"), nil, "  the default again: nothing saved")
local Live = plugin.LootLive
local events = Live._test.events
local function panel() return Live._test.panel() end
local function up() return panel() ~= nil and panel():IsShown() end
local function rows()
    local t = {}
    for _, c in ipairs(panel().cards) do
        if c:IsShown() then t[#t + 1] = c.name:GetText() .. (c.count:GetText() ~= "" and " " .. c.count:GetText() or "") end
    end
    return table.concat(t, " | ")
end
local function sent(kind)
    local out = {}
    for _, m in ipairs(WoW.addonSent) do
        local k = Wire.Decode(m.message)
        if m.prefix == "ParsePartout" and k == kind then out[#out + 1] = m end
    end
    return out
end
local function receive(text, channel, sender) WoW.fire("CHAT_MSG_ADDON", "ParsePartout", text, channel, sender, sender, 0, 0, "", 0) end
Wire = PP.Wire
local function bl(enc, src, ...) return Wire.Encode("BL", "1", enc, src, ...) end

for _, e in ipairs(Live.EVENTS) do check(events:IsEventRegistered(e), "listens: " .. e) end
eq(PP.Raid.LootToggle(), false, "nothing yet: /pp butin has nothing")
WoW.combat = true
WoW.fire("ENCOUNTER_START", ENC, "Boss", 1, 20)
WoW.fire("ENCOUNTER_END", ENC, "Boss", 1, 20, 1)
WoW.lockdown = true
loot = { row(100, { guid(BOSS), 1 }), row(101, { guid(BOSS), 1 }), row(100, { guid(BOSS), 1 }) }
WoW.fire("LOOT_READY"); WoW.fire("LOOT_OPENED")
check(not up(), "still in combat: not opened")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
check(up(), "  at its end: opened")
eq(rows(), "|cffffffff|Hitem:100|hObjet 100|h|r ×2 | |cffffffff|Hitem:101|hObjet 101|h|r", "  its lines, the count")
eq(panel().sub:GetText(), PP.L("LOOT_SO_FAR"), "  seen so far")
eq(panel().button:GetText(), PP.L("LOOT_PUBLISH_RAID"), "  the button")
check(panel().title:GetText():find("Boss", 1, true) or panel().title:GetText() ~= "", "  the boss's name")
eq(#sent("BL"), 0, "the chat locked down: nothing sent")
WoW.lockdown = false
WoW.advance(1)
eq(#sent("BL"), 1, "  a second after it lifts: sent")
eq(sent("BL")[1].chatType, "RAID", "    to the raid")
eq(#WoW.sentChat, 0, "nothing in chat by itself")
WoW.fire("LOOT_READY")
eq(#sent("BL"), 1, "the same corpse again: nothing more")

-- the group's messages
receive(bl(ENC, guid(ADD, "BB"), "102*1"), "RAID", "Inconnu Total")
receive(bl(ENC, guid(ADD, "BB"), "102*1"), "GUILD", "Bastien Roy")
receive(bl(ENC, guid(ADD, "BB"), "102*1"), "PARTY", "Bastien Roy")
check(not rows():find("102"), "from outside the raid, or another channel: ignored")
receive(bl(ENC, guid(ADD, "BB"), "102*1"), "RAID", "Bastien Roy")
check(rows():find("Objet 102", 1, true), "from a raid member: added")
receive(bl(ENC, guid(ADD, "BB"), "200*1"), "RAID", "Bastien Roy")
check(rows():find(PP.L("LOOT_LOADING"), 1, true), "an item the client hasn't loaded: loading")
check(not panel().button:IsEnabled(), "  no post without its link")
WoW.answerItems()
WoW.advance(0.1)
check(rows():find("Lent", 1, true) and panel().button:IsEnabled(), "  loaded: there")

-- a line's tooltip and clicks
do
    local c = panel().cards[1]
    c:GetScript("OnEnter")(c)
    eq(GameTooltip._item, 100, "a line's tooltip: the item")
    c:GetScript("OnMouseUp")(c, "LeftButton")
    check(WoW.modifiedClicks[#WoW.modifiedClicks]:find("item:100", 1, true), "a click: the client's modified click")
    c:GetScript("OnMouseUp")(c, "RightButton")
    check(not up(), "a right click on it: hidden")
    receive(bl(ENC, guid(ADD, "CC"), "103*1"), "RAID", "Bastien Roy")
    check(not up(), "  more of the same kill doesn't bring it back")
    eq(PP.Raid.LootToggle(), true, "/pp butin does")
    check(up() and rows():find("103", 1, true), "  with it")
    SlashCmdList.PARSEPARTOUT("butin")
    check(not up(), "  and hides it")
    SlashCmdList.PARSEPARTOUT("loot")
    check(up(), "  its English name too")
end

-- the button
local function press() panel().button:GetScript("OnClick")(panel().button) end
WoW.lockdown = true
press()
eq(#WoW.sentChat, 0, "the chat locked: nothing posted")
eq(#sent("BP"), 0, "  nor said posted")
check(panel().button:IsEnabled(), "  still to post")
WoW.lockdown = false
press()
check(#WoW.sentChat > 0, "a click posts")
for _, m in ipairs(WoW.sentChat) do
    eq(m.chatType, "RAID", "  to the raid")
    check(#m.text <= 255 and m.text:find("Butin", 1, true) == 1, "  a line that fits, in the guild's language")
end
eq(#sent("BP"), 1, "  and tells the others")
eq(panel().button:GetText(), PP.L("LOOT_PUBLISHED"), "  then « Publié »")
check(not panel().button:IsEnabled(), "    greyed")
local posts = #WoW.sentChat
press()
eq(#WoW.sentChat, posts, "  a click more: nothing")
receive(bl(ENC, guid(ADD, "DD"), "100*1"), "RAID", "Bastien Roy")
check(panel().button:IsEnabled(), "a third copy found: to post")
press()
eq(#WoW.sentChat, posts + 1, "  one line")
check(not WoW.sentChat[#WoW.sentChat].text:find(" x", 1, true), "  that copy alone")
check(sent("BP")[2].message:find("100*3", 1, true), "  the others told the total")

-- another addon's lines, in the group's chat
do
    local n = 0
    local function found()
        n = n + 1
        receive(bl(ENC, guid(ADD, "E" .. n), "100*1"), "RAID", "Bastien Roy")
        check(panel().button:IsEnabled(), "one more copy: to post")
    end
    local function say(event, text) WoW.fire(event, text, "Bastien Roy") end
    for _ = 1, 3 do say("CHAT_MSG_RAID", link(100)) end          -- the three posted above
    for _, event in ipairs({ "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING" }) do
        found()
        for _, other in ipairs({ "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER" }) do say(other, link(100)) end
        check(panel().button:IsEnabled(), "  a subgroup's chat isn't the raid's")
        say(event, "{rt3} Gargul : " .. link(100))
        check(not panel().button:IsEnabled(), "  linked by another addon: greyed, " .. event)
        eq(panel().button:GetText(), PP.L("LOOT_PUBLISHED"), "    « Publié »")
    end
    party(false)
    for _, event in ipairs({ "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER" }) do
        n = n + 1
        receive(bl(ENC, guid(ADD, "E" .. n), "100*1"), "PARTY", "Bastien Roy")
        check(panel().button:IsEnabled(), "in a party, one more copy")
        say("CHAT_MSG_RAID", link(100))
        check(panel().button:IsEnabled(), "  no raid: its chat says nothing")
        say(event, link(100))
        check(not panel().button:IsEnabled(), "  linked: greyed, " .. event)
    end
    party(true)
end

-- the next pull
WoW.combat = true
WoW.fire("ENCOUNTER_START", ENC2, "Deux", 1, 20)
check(not up(), "the next pull: closed")
WoW.combat = false
receive(bl(ENC, guid(ADD, "EE", 9), "104*1"), "RAID", "Bastien Roy")
check(not up(), "  late news of the last one opens nothing")
WoW.fire("ENCOUNTER_END", ENC2, "Deux", 1, 20, 1)
receive(bl(ENC2, guid(BOSS2), "105*1"), "RAID", "Bastien Roy")
check(up(), "the next kill, from a member: opened")
eq(rows(), "|cffffffff|Hitem:105|hObjet 105|h|r", "  its loot alone")
do
    local n = #sent("BL")
    loot = { row(108, { guid(next(plugin.RealData.npc), "FA"), 1 }) }
    WoW.fire("LOOT_READY")
    eq(#sent("BL"), n, "a dungeon boss's id in a raid: nobody's")
    WoW.addonResult = 3
    loot = { row(109, { guid(BOSS2, "FB"), 1 }) }
    WoW.fire("LOOT_READY")
    WoW.addonResult = nil
    WoW.advance(Live.RETRY + 0.1)
    eq(#sent("BL"), n + 1, "refused, then tried again")
    WoW.addonResult = 3
    loot = { row(110, { guid(BOSS2, "FC"), 1 }) }
    WoW.fire("LOOT_READY")
    WoW.advance(Live.RETRY * Live.TRIES + 1)
    WoW.addonResult = nil
    WoW.advance(60)
    eq(#sent("BL"), n + 1, "  refused three times: no more")
end

-- a refused message, and a link that comes late
do
    local n = #sent("BL")
    WoW.addonResult = 3
    loot = { row(106, { guid(BOSS2), 1 }), { kind = 1, quality = 4, from = { guid(BOSS2), 1 } } }
    WoW.fire("LOOT_READY")
    eq(#sent("BL"), n, "refused: not sent")
    WoW.addonResult = nil
    loot[2].link = link(107)
    WoW.advance(0.6)
    check(rows():find("107", 1, true), "a link that comes late: read half a second later")
    WoW.advance(3)
    local text = ""
    for i = n + 1, #sent("BL") do text = text .. sent("BL")[i].message end
    check(text:find("106*1", 1, true) and text:find("107*1", 1, true), "  both sent in the end")
end

-- off, another group, leaving
do  -- held in the throttle while the group changes
    WoW.advance(5)
    local n = #sent("BL")
    WoW.ctlHold = true
    loot = { row(108, { guid(BOSS2, "FD"), 1 }) }
    WoW.fire("LOOT_READY")
    WoW.fire("GROUP_LEFT"); WoW.fire("GROUP_JOINED")
    WoW.ctlHold = false
    check(WoW.ctlDeliver() > 0, "a message held")
    eq(#sent("BL"), n, "queued for one raid, another by then: never sent")
end
WoW.fire("GROUP_JOINED")
check(not up() and PP.Raid.LootToggle() == false, "another group: forgotten")
WoW.fire("ENCOUNTER_END", ENC, "Boss", 1, 20, 1)
loot = { row(100, { guid(BOSS), 1 }) }
WoW.lockdown = true
WoW.fire("LOOT_READY")
check(up(), "a kill: opened")
local n = #sent("BL")
WoW.fire("GROUP_LEFT")
WoW.lockdown = false
WoW.advance(5)
eq(#sent("BL"), n, "a group left before it's sent: never sent")
WoW.fire("ENCOUNTER_END", ENC, "Boss", 1, 20, 1)
WoW.fire("LOOT_READY")
check(up(), "again")
-- GlassPearls' faster loot: read before it takes a row, the hook only once
S.SetRaidLoot(false)
GlassPearls = { Reals = { BeforeLoot = function() end } }
S.SetRaidLoot(true); S.SetRaidLoot(false); S.SetRaidLoot(true)
do
    local reads, count = 0, GetNumLootItems
    GetNumLootItems = function() reads = reads + 1 return count() end
    WoW.fire("ENCOUNTER_END", ENC, "Boss", 1, 20, 1)
    GlassPearls.Reals.BeforeLoot()
    eq(reads, 1, "GlassPearls about to take the loot: read first, once")
    check(up(), "  and shown")
    S.SetRaidLoot(false)
    GlassPearls.Reals.BeforeLoot()
    eq(reads, 1, "  off: not read")
    S.SetRaidLoot(true)
    WoW.fire("ENCOUNTER_END", ENC, "Boss", 1, 20, 1)
    WoW.fire("LOOT_READY")
    check(up(), "  on again: from the start")
    GetNumLootItems = count
end
S.SetRaidLoot(false)
check(not up(), "off: hidden")
for _, e in ipairs(Live.EVENTS) do check(not events:IsEventRegistered(e), "  deaf: " .. e) end
receive(bl(ENC, guid(BOSS), "100*1"), "RAID", "Bastien Roy")
eq(PP.Raid.LootToggle(), false, "  a member's message: ignored")
S.SetRaidLoot(true)


-- dungeons, the test mode
enter("none")
WoW.addonVersion = "dev"
party(false)
enter("party")
check(not events:IsEventRegistered("LOOT_READY"), "a dungeon: not there")
if PP.IsDev() then
    SlashCmdList.PARSEPARTOUT("butin partout")
    check(events:IsEventRegistered("LOOT_READY"), "  in the test mode: there")
    local npc = next(plugin.RealData.npc)
    WoW.fire("ENCOUNTER_END", 267, "Omokk", 1, 5, 1)
    loot = { row(100, { guid(npc), 1 }, 3) }
    WoW.fire("LOOT_READY")
    check(up(), "  a dungeon boss's loot")
    eq(panel().title:GetText(), PP.L("LOOT_BOSS", "Omokk"), "  the name the client gave")
    eq(panel().button:GetText(), PP.L("LOOT_PUBLISH_PARTY"), "  to the party")
    eq(sent("BL")[#sent("BL")].chatType, "PARTY", "  and sent there")
    SlashCmdList.PARSEPARTOUT("butin partout")
    check(not events:IsEventRegistered("LOOT_READY") and not up(), "  back: gone")
    PP.RaidGate.SetLootAnywhere(true)
    WoW.addonVersion = "v1.16.0"
    eq(PP.RaidGate.LootAnywhere(), false, "  never in a release")
    WoW.addonVersion = "dev"
    PP.RaidGate.SetLootAnywhere(false)
else
    check(false, "the test client is a dev build")
end

-- the demo
SlashCmdList.PARSEPARTOUT("demo butin")
local demo = plugin.LootDemo._test.panel()
check(demo and demo:IsShown(), "the demo shows")
local before, chat = #WoW.addonSent, #WoW.sentChat
demo.button:GetScript("OnClick")(demo.button)
check(#WoW.addonSent == before and #WoW.sentChat == chat, "  its button sends nothing")
eq(demo.button:GetText(), PP.L("LOOT_PUBLISHED"), "  but shows it done")
WoW.fire("PLAYER_REGEN_DISABLED")
check(not demo:IsShown(), "  a fight closes it")

done("test_raid_loot")
