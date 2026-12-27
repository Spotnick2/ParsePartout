-- Who is missing a buff the player can cast, at a ready check (#198,
-- docs/RAID-HELPERS.md section 12): the pure core (MyBuffs.lua), what it needs
-- from the report's reads (Report.lua), then the client side (MyBuffsLive.lua):
-- the check's life, its one throttled refresh, the panel's place around the
-- game's window and the consumables' panel, its drawing and its demo.
-- Every name is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PLUGIN, DIR = "ParsePartout_Raid", "Plugins/Raid/"
local SECRET = {}
local function isSecret(v) return v == SECRET end
local pure = { ok = true }
for _, file in ipairs({ "BuffsData.lua", "Report.lua", "MyBuffs.lua" }) do assert(loadfile(DIR .. file))(PLUGIN, pure) end
local M, R, D = pure.MyBuffs, pure.Report, pure.BuffsData

local FORT, PRAYER, SPIRIT, MARK, INT, KINGS, MIGHT = 10938, 21564, 27841, 9885, 10157, 20217, 25291

-- ===================== The player's buffs =====================
local function mine(class, ...)
    local learned, out = {}, {}
    for _, id in ipairs({ ... }) do learned[id] = true end
    local list = M.Mine(class, function(id) return learned[id] == true end, D)
    for i, b in ipairs(list) do out[i] = b.key .. ":" .. b.spell end
    return table.concat(out, " "), list
end
eq(mine("PRIEST", 1243, FORT, PRAYER), "fortitude:21564", "mine: a priest without Divine Spirit; the icon from the highest rank")
eq(mine("PRIEST", FORT, SPIRIT), "fortitude:10938 spirit:27841", "  with it")
eq(mine("PRIEST"), "", "  nothing learned: nothing")
eq(mine("DRUID", MARK), "wild:9885", "  a druid")
eq(mine("MAGE", INT, FORT), "intellect:10157", "  a mage, only a mage's")
eq(mine("PALADIN", KINGS), "blessing:20217", "  a paladin")
eq(mine("WARRIOR", FORT), "", "  a warrior: nothing")
check(D.MINE[1].ids[27681], "data: Prayer of Spirit counts")
for _, b in ipairs(D.BUFFS) do check(b.key ~= "spirit", "  and the chat report doesn't look for " .. b.key .. "'s Spirit") end

-- ===================== Who is missing what =====================
local NOW = 1000
local function who(name, class, group, auras, dead) return { name = name, full = name, label = name, class = class, group = group, auras = auras, dead = dead } end
local function names(list)
    local out = {}
    for i, m in ipairs(list) do out[i] = m.name or "?" end
    return table.concat(out, ",")
end
local function read(members, buffs) return M.Read(members, buffs, NOW, 600) end
local function say(members, buffs)
    local r = read(members, buffs)
    if not r then return "nothing" end
    local out = {}
    for i, l in ipairs(r) do out[i] = l.key .. " -" .. names(l.missing) .. " ~" .. names(l.soon) .. " ?" .. names(l.unknown) end
    return (r.fine and "fine " or "") .. table.concat(out, " | ")
end
local _, FORTS = mine("PRIEST", FORT)
local _, BOTH = mine("PRIEST", FORT, SPIRIT)
local _, INTS = mine("MAGE", INT)
local _, BLESS = mine("PALADIN", KINGS)

eq(say({ who("Ana", "PRIEST", 1, { [FORT] = 5000 }), who("Bo", "ROGUE", 1, {}) }, FORTS), "fortitude -Bo ~ ?", "read: missing")
eq(say({ who("Ana", "PRIEST", 1, { [FORT] = 5000 }), who("Bo", "ROGUE", 1, { [PRAYER] = 5000 }) }, FORTS),
    "fine fortitude - ~ ?", "  the group version counts: everyone has it")
eq(say({ who("Ana", "MAGE", 1, { [INT] = true }), who("Bo", "WARRIOR", 1, {}), who("Cy", "HUNTER", 1, {}) }, INTS),
    "intellect -Cy ~ ?", "  Intellect: never a warrior")
eq(say({ who("Ana", "PRIEST", 1, {}), who("Bo", "ROGUE", 1, {}) }, BOTH), "fortitude -Ana,Bo ~ ? | spirit -Ana ~ ?",
    "  nor Spirit a rogue")
eq(say({ who("Ana", "MAGE", 1, { [INT] = true }), who("Bo", "WARRIOR", 1, nil), who("Cy", "MAGE", 1, { [INT] = true }) }, INTS),
    "fine intellect - ~ ?", "  an unreadable warrior isn't Intellect's unknown")
eq(say({ who("Ana", "MAGE", 1, { [INT] = true }), who("Bo", "WARRIOR", 1, {}) }, INTS), "nothing",
    "  nobody else to give it to: nothing, not « everyone »")
eq(say({ who("Ana", "PRIEST", 1, { [FORT] = true }), who("Bo", "ROGUE", 1, {}, true) }, FORTS), "nothing", "  the dead are left out")
eq(say({ who("Ana", "PRIEST", 1, { [FORT] = true }), who("Bo", "ROGUE", 1, nil), who("Cy", "MAGE", 1, { [FORT] = true }) }, FORTS),
    "fortitude - ~ ?Bo", "  an unknown alone: said, never « everyone »")
eq(say({ who("Ana", "PRIEST", 1, { [FORT] = true }), who(nil, "ROGUE", 1, {}) }, FORTS), "fortitude - ~ ??", "  no name to read: unknown")
eq(say({ who("Bo", "ROGUE", 1, {}), who("Cy", "ROGUE", 1, {}) }, BOTH), "fortitude -Bo,Cy ~ ?", "  no line for a buff nobody here can have")
eq(say({}, FORTS), "nothing", "  nobody: nothing")
eq(say({ who("Ana", "PRIEST", 1, {}) }, {}), "nothing", "  no buff: nothing")

local function ending(auras, buffs)
    return say({ who("Ana", "PALADIN", 1, { [KINGS] = true, [FORT] = true }), who("Bo", "ROGUE", 1, auras) }, buffs or FORTS)
end
eq(ending({ [FORT] = NOW + 599 }), "fortitude - ~Bo ?", "ending: under ten minutes, shown alone")
eq(ending({ [FORT] = NOW + 600 }), "fine fortitude - ~ ?", "  ten minutes: fine")
eq(ending({ [FORT] = NOW - 1 }), "fortitude - ~Bo ?", "  just over")
eq(ending({ [KINGS] = NOW + 60, [MIGHT] = NOW + 3000 }, BLESS), "fine blessing - ~ ?", "  two blessings: the longest decides")
eq(ending({ [KINGS] = NOW + 3000, [MIGHT] = NOW + 60 }, BLESS), "fine blessing - ~ ?", "    either way round")
eq(ending({ [KINGS] = true, [MIGHT] = NOW + 60 }, BLESS), "fine blessing - ~ ?", "  one with no end to read: it runs")

do      -- the issue's example: 20 players, 3 missing over two subgroups, 1 unreadable
    local raid = {}
    for i = 1, 20 do raid[i] = who(("N%02d"):format(i), "ROGUE", math.ceil(i / 5), { [FORT] = true }) end
    raid[3].auras, raid[17].auras, raid[19].auras = {}, {}, {}
    raid[8].auras = nil
    local l = read(raid, FORTS)[1]
    eq(#l.missing .. " " .. #l.unknown, "3 1", "the issue's raid: three missing, one unknown")
    eq(names(l.missing), "N17,N19,N03", "  the subgroup missing the most first")
    raid[1].auras, raid[2].auras = {}, {}
    raid[16].auras = {}
    eq(names(read(raid, FORTS)[1].missing), "N01,N02,N03,N16,N17,N19", "  as many: the lower subgroup first, then by name")
end

local function LL(key, n) return key == "MYBUFFS_GROUP" and "G" .. n or key end
local five = { who("Ana", "X", 2), who("Bo", "X", 2), who("Cy", "X", 5), who("Di", "X", 5) }
eq(M.Names(five, 9, LL), "G2 Ana, Bo · G5 Cy, Di", "names: by subgroup")
eq(M.Names(five, 3, LL), "G2 Ana, Bo · G5 Cy, +1", "  cut, the rest counted")
eq(M.Names(five, 2, LL), "G2 Ana, Bo, +2", "  cut between two subgroups")
eq(M.Names({ who("Ana", "X"), who("Bo", "X") }, 9, LL), "Ana, Bo", "  a party: no subgroup")

-- ===================== What Report.lua hands over =====================
local function walk(list) return R.Walk("raid1", function(_, i) return list[i] end, isSecret) end
eq(walk({ { spellId = 5, expirationTime = 77 } })[5], 77, "walk: when it ends")
for name, v in pairs({ zero = 0, secret = SECRET, text = "x" }) do
    eq(walk({ { spellId = 5, expirationTime = v } })[5], true, "  " .. name .. ": no end to read")
end
eq(walk({ { spellId = 5 } })[5], true, "  absent: the same")
eq(walk({ { spellId = 5, expirationTime = 9 }, { spellId = 5, expirationTime = 7 } })[5], 9, "  twice: the longest")
eq(walk({ { spellId = 5, expirationTime = 7 }, { spellId = 5, expirationTime = 9 } })[5], 9, "    either way round")
eq(walk({ { spellId = 5, expirationTime = 0 }, { spellId = 5, expirationTime = 9 } })[5], true, "    one without an end wins")
eq(walk({ { spellId = 5, expirationTime = 9 }, { spellId = 5, expirationTime = 0 } })[5], true, "    either way round")
local many = {}
for i = 1, 99 do many[i] = { spellId = i } end
local ids, n = walk(many)
check(ids and ids[99] and n == 99, "  99 auras: all read, past the 40th")
many[100] = { spellId = 100 }
eq(walk(many), nil, "  no end to the list: unknown")
local function feigning(feign)
    local yes = function() return true end
    return R.Read({ "raid1" }, { exists = yes, connected = yes, dead = yes, visible = yes, feign = feign,
        class = function() return "HUNTER" end, name = function() return "Ana" end,
        group = function() return 1 end, aura = function() end }, isSecret)[1].dead
end
eq(feigning(function() return true end), false, "read: a hunter feigning death is alive")
eq(feigning(function() return false end), true, "  a dead one is dead")
eq(feigning(function() return SECRET end), true, "  a secret answer: dead")
eq(feigning(function() error("x") end), true, "  a raise: dead")
eq(feigning(nil), true, "  no such read: dead")

-- ===================== On the client =====================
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
local G, KNOWN, HIDDEN, READS = {}, { [FORT] = true }, false, 0
local NUM
C_UnitAuras = rawget(_G, "C_UnitAuras") or {}
C_UnitAuras.GetAuraDataByIndex = function(unit, i, filter)
    assert(filter == "HELPFUL")
    READS = READS + (i == 1 and unit == "raid1" and 1 or 0)
    local a = G[unit] and G[unit].auras[i]
    return a and { spellId = a[1], expirationTime = a[2] } or nil
end
C_Secrets = rawget(_G, "C_Secrets") or {}
C_Secrets.ShouldAurasBeSecret = function() return HIDDEN end
C_SpellBook = rawget(_G, "C_SpellBook") or {}
C_SpellBook.IsSpellKnown = function(id) return KNOWN[id] == true end
local classWas = UnitClass
function UnitClass(u)
    if G[u] then return "x", G[u].class end
    return classWas(u)
end
local nameWas = UnitName
-- As the client: the surname is the second return; GetUnitName has both.
function UnitName(u)
    if G[u] then return G[u].name:match("^(%S+)%s*(.*)$") end
    return nameWas(u)
end
function GetUnitName(u) return G[u] and G[u].name end
function UnitExists(u) return G[u] ~= nil or u == "player" end
function UnitIsConnected(u) return G[u] ~= nil and not G[u].offline end
function UnitIsDeadOrGhost(u) return G[u] ~= nil and G[u].dead == true end
function UnitIsFeignDeath(u) return G[u] ~= nil and G[u].feign == true end
function UnitIsVisible() return true end
function GetRaidRosterInfo(i) return "x", 0, G["raid" .. i] and G["raid" .. i].group end
local ASKED
function GetNumGroupMembers(category) ASKED = category; return NUM end
WoW.spells[FORT] = { name = "Mot de pouvoir : Robustesse", icon = 135987 }

WoW.guild = { name = "Parse Partout", myRank = 4,
    ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member" },
    members = { { name = "Aline Dubois", rank = 4, level = 60, class = "PRIEST", online = true, note = "", guid = "Player-1-0000A11E" } } }
WoW.level, WoW.class = 60, "PRIEST"
WoW.addonMeta["X-Dev"] = "1"
ReadyCheckFrame = CreateFrame("Frame", "ReadyCheckFrame", UIParent)
-- The client doesn't measure the colour codes; the stub counts them.
local widthWas = WoW.Methods.GetStringWidth
WoW.Methods.GetStringWidth = function(fs)
    local was = fs._text
    fs._text = type(was) == "string" and was:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or was
    local w = widthWas(fs)
    fs._text = was
    return w
end
local PP = loadAddon({ plugins = true })
local S = PP.Settings
S.SetRaidRepair(false)
S.SetRaidLoot(false)
S.SetRaidConsumables(false)

local LONG = 10000
local function raid()
    G = { raid1 = { class = "PRIEST", name = "Aline Dubois", group = 1, auras = { { FORT, LONG } } },
        raid2 = { class = "WARRIOR", name = "Bastien Roc", group = 2, auras = {} },
        raid3 = { class = "MAGE", name = "Colombe Azur", group = 2, auras = { { PRAYER, LONG } } } }
    NUM = 3
    WoW.group = { raid = true, units = {} }
end
raid()
WoW.now = 1000
local function enter(kind)
    WoW.inInstance = kind
    WoW.fire("PLAYER_ENTERING_WORLD", false, false)
end
local POISON = setmetatable({}, { __tostring = function() error("read") end, __index = function() error("read") end })
local Live, ns
local function ready() WoW.fire("READY_CHECK", POISON, POISON) end
local function finish() WoW.fire("READY_CHECK_FINISHED") end
local function panel() return Live._test.panel() end
local function up() return panel() ~= nil and panel():IsShown() end
local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function text(i)
    local c = panel().cards[i or 1]
    return c and c:IsShown() and plain(c.name:GetText() .. " / " .. c.text:GetText()) or nil
end
local function active() return (" " .. table.concat(PP.Raid.Active(), " ") .. " "):find(" mybuffs ", 1, true) ~= nil end

-- The switch and the gate.
eq(PP.db.raidMyBuffs, false, "switch: off by default")
enter("raid")
eq(PP.RaidGate.Status(), "idle", "  nothing loads for it")
S.SetRaidMyBuffs(true)
eq(PP.RaidGate.Status(), "loaded", "  on: loaded")
ns = PP._raidNs
Live = ns.MyBuffsLive
check(active() and Live._test.ready:IsEventRegistered("READY_CHECK"), "  a check is heard")
for _, class in ipairs({ "WARRIOR", "ROGUE", "HUNTER", "SHAMAN", "WARLOCK", "PRIEST", "DRUID", "MAGE", "PALADIN" }) do
    local has = false
    for _, list in ipairs({ ns.BuffsData.BUFFS, ns.BuffsData.MINE }) do
        for _, b in ipairs(list) do has = has or b.class == class end
    end
    WoW.class = class
    eq(PP.RaidGate.CanBuff(), has, "gate: " .. class .. ", as the data says")
    eq(PP.RaidGate.Runs("mybuffs", "raid"), has, "  runs or not")
end
WoW.class = "WARRIOR"
PP.RaidGate.Check()
check(not active() and not Live._test.ready:IsEventRegistered("READY_CHECK"), "  a warrior: nothing heard")
WoW.class = "PRIEST"
eq(PP.RaidGate.Runs("mybuffs", "party"), true, "  in dungeons too")
eq(PP.RaidGate.Runs("mybuffs", "none"), false, "  not in the world")
PP.ConsumablesOwn.SetAnywhere(true)
eq(PP.RaidGate.Runs("mybuffs", "none"), true, "    but with /pp conso partout")
PP.ConsumablesOwn.SetAnywhere(false)
eq(PP.RaidGate.Runs("mybuffs", "pvp"), false, "  nor a battleground")
PP.RaidGate.Check()

-- A check.
eq(panel(), nil, "live: no panel before a check")
local said = #WoW.sentChat
ready()
check(up(), "  a check, its payload never read: the panel")
eq(panel().title:GetText(), "Vos buffs", "  its title")
eq(text(), "Robustesse / 1  G2 Bastien", "  who misses it, by group")
eq(text(2), nil, "    no line for a buff not learned")
eq(panel().cards[1].icon:GetTexture(), 135987, "    the spell's icon")
eq(ASKED, nil, "  the current group is read, an instance's too")
eq(#WoW.sentChat, said, "  nothing said")
check(not panel().cards[1]:GetScript("OnMouseUp") and not panel().cards[1]:GetScript("OnMouseDown"), "  never a click")

-- One refresh for many events, at most one every EVERY s.
READS = 0
G.raid2.auras = { { FORT, LONG } }
for _ = 1, 10 do
    WoW.fire("UNIT_AURA", "raid2")
    WoW.fire("UNIT_FLAGS", "raid2")
end
WoW.advance(Live.EVERY - 0.1)
eq(READS, 0, "refresh: not before its time")
WoW.advance(0.11)
eq(READS, 1, "  then one read for twenty events")
check(up() and panel().fine:IsShown() and not panel().title:IsShown(), "  the buff cast: everyone has it")
eq(panel().fine:GetText(), "Tout le monde a vos buffs", "    in words")
eq(text(), nil, "    no line left")
WoW.advance(2)
READS = 0
WoW.fire("UNIT_AURA", "raid2")
WoW.advance(0.01)
eq(READS, 1, "  a change after a quiet moment: at once")
for _, unit in ipairs({ "target", "nameplate3", "raidpet1", "partypet1", "boss1" }) do WoW.fire("UNIT_AURA", unit) end
WoW.advance(1)
eq(READS, 1, "  another unit's auras: no read")
for _, e in ipairs({ { "UNIT_AURA", "player" }, { "UNIT_AURA", "party1" }, { "UNIT_AURA", WoW.Secret("raid1") }, { "GROUP_ROSTER_UPDATE" },
    { "UNIT_CONNECTION", "raid3", false }, { "UNIT_FLAGS", "raid3" }, { "ADDON_RESTRICTION_STATE_CHANGED", 4, 1 } }) do
    ready()                               -- its ticker five seconds away
    WoW.advance(Live.EVERY)
    READS = 0
    WoW.fire(unpack(e))
    WoW.advance(Live.EVERY)
    eq(READS, 1, "  " .. e[1] .. ": one read")
end
ready()
READS = 0
WoW.advance(Live.TICK * 2 + 1)
eq(READS, 2, "  and one every five seconds on its own")

-- The states on the panel.
G.raid1.auras = { { FORT, GetTime() + 100 } }
G.raid2.auras = {}
G.raid3.class = "ROGUE"
G.raid4 = { class = "DRUID", name = "Doris Lame", group = 1, auras = { { FORT, LONG } }, dead = true }
G.raid5 = { class = "HUNTER", name = "Edgar Vif", group = 1, auras = {}, dead = true, feign = true }
G.raid6 = { class = "HUNTER", name = "Flore Vent", group = 1, auras = {}, offline = true }
G.raid7 = { class = "HUNTER", name = "Gaspard Houx", group = 1, auras = { { WoW.Secret(5), 1 } } }
NUM = 7
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.advance(1)
eq(text(), "Robustesse / 2  G1 Edgar · G2 Bastien  ·  1 à renouveler  ·  illisibles : 1", "states: each apart, the dead and the offline left out")
local tipLines = function()
    local out = {}
    for _, l in ipairs(GameTooltip._lines) do out[#out + 1] = type(l) == "table" and (l.text or l[1]) or l end
    return table.concat(out, " / ")
end
panel().cards[1]:GetScript("OnEnter")(panel().cards[1])
local t = tipLines()
for _, want in ipairs({ "Robustesse", "Sans ce buff : 2", "Groupe 1 : Edgar Vif", "Groupe 2 : Bastien Roc", "Moins de 10 minutes : 1", "Groupe 1 : Aline Dubois",
    "Buffs illisibles pour l'instant : 1", "Groupe 1 : Gaspard Houx" }) do
    check(t:find(want, 1, true), "  on hover: " .. want .. " in " .. t)
end
G.raid5.auras = { { FORT, LONG } }
WoW.fire("UNIT_AURA", "raid5")
WoW.advance(1)
check(tipLines():find("Sans ce buff : 1", 1, true), "  the tooltip up follows a buff cast")
KNOWN[SPIRIT] = true
WoW.advance(Live.TICK + 1)
eq(text(2), "Esprit divin / 2  G1 Aline, Edgar  ·  illisibles : 1", "  a spell learned meanwhile: its own line, the mana classes only")
KNOWN[SPIRIT] = nil
G.raid1.auras, G.raid2.auras = { { FORT, LONG }, { SPIRIT, LONG } }, { { FORT, LONG } }
WoW.fire("UNIT_AURA", "raid1")
WoW.advance(1)
eq(text(), "Robustesse / illisibles : 1", "  nobody missing, one unknown: only that")
G.raid2.auras = { { FORT, WoW.Secret(5) } }
WoW.fire("UNIT_AURA", "raid2")
WoW.advance(1)
eq(text(), "Robustesse / illisibles : 1", "  a secret end alone: a buff that runs")
HIDDEN = true
READS = 0
WoW.fire("UNIT_AURA", "raid1")
WoW.advance(1)
eq(text(), "Robustesse / illisibles : 5", "  the auras secret: everyone alive unknown, nothing kept from before")
eq(READS, 0, "    none asked for")
HIDDEN = false
finish()
check(not up(), "  the check over: gone")

do      -- Codex on #266: one first name for two members, one of them buffed
    raid()
    G.raid4 = { class = "ROGUE", name = "Bastien Pin", group = 2, auras = { { FORT, LONG } } }
    NUM = 4
    ready()
    eq(text(), "Robustesse / 1  G2 Bastien Roc", "names: a shared first name, the surname says who")
    panel().cards[1]:GetScript("OnEnter")(panel().cards[1])
    check(tipLines():find("Groupe 2 : Bastien Roc", 1, true), "  and on hover")
    G.raid4.auras = {}
    WoW.fire("UNIT_AURA", "raid4")
    WoW.advance(1)
    eq(text(), "Robustesse / 2  G2 Bastien Pin, Bastien Roc", "  both missing it: both named whole")
    G.raid4.name = "Basile Pin"
    WoW.fire("GROUP_ROSTER_UPDATE")
    WoW.advance(1)
    eq(text(), "Robustesse / 2  G2 Basile, Bastien", "  no longer shared: first names")
    local was = GetUnitName
    G.raid4.name = "Bastien Pin"
    for name, fn in pairs({ secret = function() return WoW.Secret("x") end, raising = function() error("x") end }) do
        GetUnitName = fn                  -- for our read alone: the board asks for names too
        local ok, r = pcall(Live.Read)
        GetUnitName = was
        eq(ok and ns.MyBuffs.Names(r[1].missing, 9, PP.L), "G2 Bastien, Bastien", "  a " .. name .. " full name: the first one still")
    end
    -- The chat report names them the same way.
    local lines = table.concat((ns.ReportLive.Lines()), " | ")
    check(lines:find("Bastien Pin(2), Bastien Roc(2)", 1, true), "  the chat report too: " .. lines)
    finish()
    raid()
end

do      -- a long line keeps to its room
    raid()
    for i = 4, 40 do G["raid" .. i] = { class = "ROGUE", name = ("Nomtreslong%02d"):format(i), group = math.ceil(i / 5), auras = {} } end
    NUM = 40
    ready()
    local c = panel().cards[1]
    check(c.text:GetStringWidth() <= ns.MyBuffsPanel.ROOM, "long: inside its room")
    check(plain(c.text:GetText()):find("^38  G2 .+, %+%d+$"), "  the rest counted")
    finish()
    raid()
end

-- What ends a check, what doesn't start one.
for _, e in ipairs({ "READY_CHECK_FINISHED", "GROUP_LEFT", "PLAYER_REGEN_DISABLED", "PLAYER_LEAVING_WORLD" }) do
    ready()
    check(up(), "ends: up")
    WoW.fire(e)
    check(not up(), "  " .. e .. ": gone")
    READS = 0
    WoW.fire("UNIT_AURA", "raid2")
    WoW.advance(Live.TICK * 2)
    eq(READS, 0, "    and nothing read after it")
end
WoW.combat = true
ready()
check(not up(), "  a check in combat: nothing")
WoW.combat = false
NUM = 1
G = { raid1 = { class = "PRIEST", name = "Aline Dubois", group = 1, auras = {} } }
ready()
check(not up(), "  alone: nothing")
raid()
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.advance(1)
check(up(), "    someone joins during the check: the panel comes")
KNOWN[FORT] = nil
WoW.advance(Live.TICK + 1)
check(not up(), "  nothing learned: gone")
READS = 0
WoW.fire("UNIT_AURA", "raid2")
WoW.advance(1)
eq(READS, 0, "    and nobody read for it")
ns.MyBuffsLive.Place()
check(not up(), "    the consumables' panel moving doesn't bring it back")
KNOWN[FORT] = true
WoW.advance(Live.TICK + 1)
check(up(), "    and back")
finish()

-- A second check starts afresh, and nothing from the first reaches it.
ready()
WoW.advance(Live.EVERY)
WoW.fire("UNIT_AURA", "raid2")          -- check A's refresh, due at once
finish()
ready()
READS = 0
WoW.advance(0.01)
eq(READS, 0, "second check: the first one's refresh does nothing")
WoW.advance(Live.TICK + Live.EVERY)
eq(READS, 1, "  and its ticker is gone: one read, not two")
G.raid2.auras = { { FORT, LONG } }
ready()
check(panel().fine:IsShown(), "  a check during a check: read at once")
finish()
raid()

-- A party.
WoW.group = { raid = false, units = {} }
G = { player = { class = "PRIEST", name = "Aline Dubois", auras = { { FORT, LONG } } },
    party1 = { class = "WARRIOR", name = "Bastien Roc", auras = {} } }
NUM = 2
ready()
eq(text(), "Robustesse / 1  Bastien", "a party: no subgroup")
finish()
raid()

-- ===================== Its place =====================
-- The stub doesn't lay out: each frame's edges are set by hand. The panel's own
-- height is what it asks for.
local C = ns.ConsumablesLive
S.SetRaidConsumables(true)
local other
local function at(f, top, bottom) f._top, f._bottom = top, bottom end
UIParent._top, UIParent._bottom = 768, 0
at(ReadyCheckFrame, 450, 350)
local function place()
    local point, rel, relPoint, _, y = panel():GetPoint()
    if not up() then return "hidden" end
    return point .. " " .. (rel == ReadyCheckFrame and "game" or rel == other and "conso" or "?") .. " " .. relPoint .. " " .. y
end
local UNDER, ABOVE = "TOP game BOTTOM -8", "BOTTOM game TOP 8"
-- The consumables' panel put where its own rule sends it, the edges following.
local realPlace, SIDE = C.Place, "above"
C.Place = function(f, game)
    realPlace(f, game)
    if SIDE == "above" then at(f, game._top + 8 + 150, game._top + 8)
    elseif SIDE == "under" then at(f, game._bottom - 8, game._bottom - 8 - 150)
    else at(f, 768, 300) end                     -- clamped over the game's window
end
ready()
other = C._test.row()
check(other:IsShown() and up(), "place: both panels up")
eq(place(), UNDER, "  the consumables' above: ours under the game's window")
SIDE = "under"
WoW.fire("BAG_UPDATE_DELAYED")
WoW.advance(0.01)
eq(place(), ABOVE, "  it moves under: ours goes above, at once")
at(ReadyCheckFrame, 740, 640)
WoW.fire("BAG_UPDATE_DELAYED")
WoW.advance(0.01)
eq(place(), "TOP conso BOTTOM -8", "  no room above: under the consumables'")
at(ReadyCheckFrame, 740, 170)
WoW.fire("BAG_UPDATE_DELAYED")
WoW.advance(0.01)
eq(place(), "hidden", "  no room anywhere: hidden, never over the buttons")
at(ReadyCheckFrame, 450, 350)
SIDE = "above"
WoW.fire("BAG_UPDATE_DELAYED")
WoW.advance(0.01)
eq(place(), UNDER, "    room again: back")
at(ReadyCheckFrame, 130, 30)
WoW.fire("BAG_UPDATE_DELAYED")
WoW.advance(0.01)
eq(place(), "BOTTOM conso TOP 8", "  no room under: above the consumables'")
at(ReadyCheckFrame, 450, 350)
SIDE = "over"
WoW.fire("BAG_UPDATE_DELAYED")
WoW.advance(0.01)
eq(place(), "TOP conso BOTTOM -8", "  the consumables' clamped over the game's window: under both")
SIDE = "under"
WoW.fire("BAG_UPDATE_DELAYED")
WoW.advance(0.01)
eq(place(), ABOVE, "  (above)")
S.SetRaidConsumables(false)
check(not other:IsShown(), "  the consumables' turned off during the check")
eq(place(), UNDER, "    ours takes the usual place")
finish()
-- Either order of the two features' handlers: the same place.
S.SetRaidConsumables(true)
for _, side in ipairs({ "above", "under" }) do
    SIDE = side
    local want = side == "above" and UNDER or ABOVE
    for _, order in ipairs({ { Live, C }, { C, Live } }) do
        for _, l in ipairs(order) do
            local r = l._test.ready
            r:GetScript("OnEvent")(r, "READY_CHECK", POISON, POISON)
        end
        eq(place(), want, "  the consumables' " .. side .. ", " .. (order[1] == Live and "ours" or "theirs") .. " first")
        finish()
    end
end
S.SetRaidConsumables(false)
C.Place = realPlace
-- Scales: everything on the screen's own measure.
at(ReadyCheckFrame, 450, 60)
ready()
local high = panel():GetHeight()
eq(place(), high + 8 <= 60 and UNDER or ABOVE, "scale: the same for all")
at(ReadyCheckFrame, 450, high + 9)
Live.Place()
eq(place(), UNDER, "  just enough room under")
at(ReadyCheckFrame, 450, high + 7)
Live.Place()
eq(place(), ABOVE, "    not enough for the gap")
at(ReadyCheckFrame, 450, high + 9)
ReadyCheckFrame._escale = 0.5
Live.Place()
eq(place(), ABOVE, "  the game's window at half scale: it isn't")
ReadyCheckFrame._escale = nil
finish()
at(ReadyCheckFrame, nil, nil)
ready()
eq(place(), UNDER, "  no edge to read: the usual place")
finish()
local game = ReadyCheckFrame
ReadyCheckFrame = nil
ready()
local point, rel = panel():GetPoint()
check(up() and point == "TOP" and rel == UIParent, "  no game window at all: near the middle")
finish()
ReadyCheckFrame = game

-- ===================== The look, the options, the demo =====================
ready()
check(panel().native:IsShown() and not panel().glass:IsShown(), "look: the game's dress")
S.SetTheme("glass")
WoW.advance(1)
check(panel().glass:IsShown() and not panel().native:IsShown(), "  the glass, chosen while it's up")
S.SetTheme("auto")
S.SetLanguage("en")
WoW.advance(1)
eq(panel().title:GetText() .. ": " .. text(), "Your buffs: Fortitude / 1  G2 Bastien", "  in English, changed while it's up")
S.SetLanguage("fr")
-- Moved and hidden (the owner, 2026-12-22).
do
    local Row, KEY = ns.ConsumablesRow, "raidMyBuffsPos"
    local f, alt, altWas, starts, stops = panel(), false, rawget(_G, "IsAltKeyDown"), 0, 0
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
    Live.Place()
    eq(where(), "TOP screen BOTTOMLEFT 1 2", "    a redraw meanwhile leaves it in the hand")
    alt = false
    release("RightButton")
    check(f:IsShown() and f.moving, "    a right click meanwhile: nothing")
    release("LeftButton")
    eq(stops, 1, "  dropped")
    eq(PP.db[KEY].x .. " " .. PP.db[KEY].y, "300 500", "    its place saved")
    eq(where(), "TOP screen BOTTOMLEFT 300 500", "    and kept")
    f._escale = 0.5
    Live.Place()
    eq(where(), "TOP screen BOTTOMLEFT 600 1000", "    whatever its scale")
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
    -- The consumables' moved: this one no longer goes around it.
    local on = PP.ConsumablesOwn.On()
    S.SetRaidConsumables(true)
    WoW.fire("READY_CHECK", "x", 35)
    PP.db[KEY] = nil
    local conso = C._test.row()
    check(conso:IsShown(), "  (the consumables' is up)")
    PP.db.raidConsoPos = { x = 100, y = 200 }
    conso._top, conso._bottom = 200, 20
    at(ReadyCheckFrame, 450, 350)
    Live.Place()
    check(select(1, f:GetPoint()) == "TOP" and select(2, f:GetPoint()) == ReadyCheckFrame, "  the consumables' panel moved: not followed")
    PP.db.raidConsoPos = nil
    S.SetRaidConsumables(on)
    PP.db[KEY] = nil
    f.StartMoving, f.StopMovingOrSizing, f.GetCenter, f.GetTop = nil, nil, nil, topWas
    IsAltKeyDown = altWas or function() return false end
end
S.SetRaidMyBuffs(false)
check(not up() and not Live._test.ready:IsEventRegistered("READY_CHECK"), "switch: off, gone at once, no check heard")
for _, e in ipairs(Live.WATCH) do check(not Live._test.watcher:IsEventRegistered(e), "  nor " .. e) end
eq(rawget(ParsePartoutDB, "raidMyBuffs"), nil, "  back to the default: nothing saved")

PP.Options.Open("OPTIONS_RAID")
PP.Options._test.panel:Show()
local box = PP.Options._test.raidMyBuffs
check(box:IsEnabled() and box.tip():find("Buffy", 1, true) and box.note:GetText() == "", "options: a priest may tick it; Buffy and the others named")
WoW.class = "ROGUE"
PP.Options.Refresh()
check(not box:IsEnabled() and box.note:GetText():find("votre classe", 1, true), "  a rogue can't, and is told why")
WoW.class = "PRIEST"
S.SetRaidHelpers(false)
check(not box:IsEnabled(), "  nor with the module off")
S.SetRaidHelpers(true)

SlashCmdList.PARSEPARTOUT("demo buffs")
local Demo = ns.MyBuffsDemo
local frame, shown = Demo._test.frame()
check(Demo.Running() and shown:IsShown(), "demo: open")
for _, b in ipairs(frame.classes) do
    b:GetScript("OnClick")(b)
    for i, scene in ipairs(Demo.SCENES) do
        frame.scenes[i]:GetScript("OnClick")(frame.scenes[i])
        local r = Demo.Read()
        eq(r.fine, scene == "fine", "  " .. Demo.state.class .. ", " .. scene)
        if scene ~= "fine" then
            check(#r[1].missing > 0 and #r[1].soon > 0 and #r[1].unknown > 0, "    every state")
            eq(r[1].missing[1].group ~= nil, scene == "raid", "    subgroups in a raid only")
        end
    end
end
PP.db.raidMyBuffsPos = { x = 40, y = 60 }
Demo.Refresh()
eq(select(4, shown:GetPoint()), 40, "  at the player's own place")
PP.db.raidMyBuffsPos = nil
Demo.Refresh()
eq(select(2, shown:GetPoint()), frame, "  else under its window")
shown:GetScript("OnMouseUp")(shown, "RightButton")
check(not Demo.Running(), "  a right click closes it")
SlashCmdList.PARSEPARTOUT("demo buffs")
frame.glass:GetScript("OnClick")(frame.glass)
check(shown.glass:IsShown(), "  in glass")
WoW.fire("READY_CHECK", "x", 35)
check(not Demo.Running() and PP.Theme.Now() == "forever", "  a real check closes it, the look back")
SlashCmdList.PARSEPARTOUT("demo buffs")
SlashCmdList.PARSEPARTOUT("demo buffs")
check(not Demo.Running(), "  the command again closes it")
WoW.combat = true
newChat()
SlashCmdList.PARSEPARTOUT("demo buffs")
check(not Demo.Running() and chatHas("La démo des buffs"), "  refused in combat, and said")
WoW.combat = false
eq(next(PP.failures), nil, "nothing failed")
done("test_raid_mybuffs")
