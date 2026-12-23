-- The ready check's report of missing buffs (#205, docs/RAID-HELPERS.md
-- section 9): its pure core (Report.lua: the members read, who is missing
-- what, the lines), its generated data (BuffsData.lua), and the client side
-- (ReportLive.lua): READY_CHECK on our own check only, the bar's « Buffs »,
-- every check before reading, the lockdown before each line, RAID or PARTY,
-- French and English by the addon's language (the client's by default). Off, inert.
-- Every name is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PLUGIN, DIR = "ParsePartout_Raid", "Plugins/Raid/"

-- ===================== The data =====================
local D
do
    local ns = { ok = true }
    assert(loadfile(DIR .. "BuffsData.lua"))(PLUGIN, ns)
    D = ns.BuffsData
    check(D ~= nil, "BuffsData.lua loads")
    local keys = {}
    for _, b in ipairs(D.BUFFS) do keys[#keys + 1] = b.key .. "/" .. b.class end
    eq(table.concat(keys, " "), "fortitude/PRIEST wild/DRUID intellect/MAGE blessing/PALADIN",
        "data: the class buffs, in the report's order")
    local function has(key, id)
        for _, b in ipairs(D.BUFFS) do if b.key == key then return b.ids[id] == true end end
    end
    check(has("fortitude", 21564), "  Prayer of Fortitude (M16's 21564)")
    check(has("fortitude", 10938), "  Power Word: Fortitude's top rank")
    check(has("blessing", 20217), "  Blessing of Kings")
    check(not has("blessing", 26650), "  no Blessing of Light (a dummy aura no player has)")
    check(D.FOOD[1249519], "data: a combat Well Fed")
    check(not D.FOOD[1249521], "  not the fishing and experience one (M16's 1249521)")
    check(D.FOOD[25661], "  Chimaerok Chops' Increased Stamina (a food's trigger)")
    check(D.FOOD[18191], "  Windblossom Berries' (an item that eats, subclass 8)")
    check(D.FOOD[18192], "  Grilled Squid's (the hand list)")
    check(not D.FOOD[19707], "  19707, between two Well Fed ids, isn't one")
    check(not D.FOOD[1248688], "  nor the Westfall-only speed food")
end

-- ===================== The core, pure =====================
local S = {}
local function isSecret(v) return v == S end
local R
do
    local ns = { ok = true }
    assert(loadfile(DIR .. "Report.lua"))(PLUGIN, ns)
    R = ns.Report
end

eq(table.concat(R.Units(true, 3), ","), "raid1,raid2,raid3", "units: a raid, raidN alone (the player is one)")
eq(table.concat(R.Units(false, 3), ","), "player,party1,party2", "  a party: the player and partyN")
eq(#R.Units(true, 60), 40, "  at most 40")

-- A group of invented people. Each: class, auras (ids), dead, connected,
-- visible, name, group; `raise` / `secret` make its walk fail.
local FORT, MARK, INT, KINGS, FED = 21564, 9885, 10157, 20217, 1249519
local G = {}
local function reads()
    local function m(u) return G[u] end
    return {
        exists = function(u) return m(u) ~= nil end,
        connected = function(u) local x = m(u); if x.connected == nil then return true end; return x.connected end,
        dead = function(u) return m(u).dead or false end,
        class = function(u) return m(u).class end,
        visible = function(u) local x = m(u); if x.visible == nil then return true end; return x.visible end,
        name = function(u) return m(u).name end,
        group = function(u) return m(u).group end,
        aura = function(u, i)
            local x = m(u)
            if x.raise and i == x.raise then error("Auras cannot be accessed") end
            if x.secretAt == i then return S end
            local id = x.auras[i]
            if id == nil then return nil end
            if x.secretId == i then return { spellId = S } end
            return { spellId = id }
        end,
    }
end
local function lines(inRaid, lang)
    local units = {}
    for u in pairs(G) do units[#units + 1] = u end
    table.sort(units)
    local members = R.Read(units, reads(), isSecret)
    local result = R.Missing(members, D.BUFFS, D.FOOD)
    local L = function(key, ...)
        local s = (lang == "en" and STRINGS_EN or STRINGS_FR)[key]
        return select("#", ...) > 0 and string.format(s, ...) or s
    end
    return R.Lines(result, L, inRaid), result
end
-- The two languages' strings, read from Locale.lua.
loadAddon({ plugins = true })
STRINGS_FR, STRINGS_EN = ParsePartout.Locale.STRINGS.fr, ParsePartout.Locale.STRINGS.en

-- A priest and a warrior, both fed, the warrior without Fortitude.
G = {
    raid1 = { class = "PRIEST", name = "Odile Brumefer", group = 1, auras = { FORT, FED } },
    raid2 = { class = "WARRIOR", name = "Garance Vaillefer", group = 2, auras = { FED } },
}
local l, res = lines(true)
eq(l[1], "PP :: Buffs manquants : 1", "core: one member missing something")
eq(l[2], "Robustesse : Garance(2)", "  Fortitude: the first name, the subgroup")
eq(#l, 2, "  no other line: no druid, mage or paladin; both fed")
eq(res.unknown, 0, "  nobody unread")
l = lines(false)
eq(l[2], "Robustesse : Garance", "  in a party: no subgroup")
l = lines(true, "en")
eq(l[1] .. " | " .. l[2], "PP :: Missing buffs: 1 | Fortitude: Garance(2)", "  in English")

-- Intellect only on the mana classes; a mage brings it.
G.raid3 = { class = "MAGE", name = "Théo Pierrecreuse", group = 1, auras = { FORT, INT, FED } }
l = lines(true)
for _, line in ipairs(l) do
    check(not (line:find("^Intelligence") and line:find("Garance")), "core: the warrior isn't owed Intellect: " .. line)
end
G.raid1.auras = { FORT, FED }
l = lines(true)
local found
for _, line in ipairs(l) do if line:find("^Intelligence") then found = line end end
eq(found, "Intelligence : Odile(1)", "  the priest is (a mana class)")
G.raid1.auras = { FORT, INT, FED }

-- A provider offline isn't there; dead but connected, it counts.
G.raid4 = { class = "DRUID", name = "Ysaline Corbecendre", group = 2, auras = { FORT, INT, FED, MARK }, connected = false }
l = lines(true)
for _, line in ipairs(l) do check(not line:find("^Marque"), "core: an offline druid brings no Mark: " .. line) end
G.raid4.connected, G.raid4.dead = true, true
l = lines(true)
found = nil
for _, line in ipairs(l) do if line:find("^Marque") then found = line end end
eq(found, "Marque du fauve : Odile(1), Théo(1), Garance(2)", "  a dead druid, connected, still counts; by subgroup, then name")
check(not found:find("Ysaline"), "  the dead recipient isn't named")
G.raid4 = nil
G.raid5 = { class = "ROGUE", name = "Quentin Fauchelame", group = 3, auras = {}, dead = true }
l = lines(true)
for _, line in ipairs(l) do check(not line:find("Quentin"), "core: a dead member lacking everything isn't named: " .. line) end
G.raid5.dead = S
l = lines(true)
for _, line in ipairs(l) do check(not line:find("Quentin"), "  nor one whose death reads secret: " .. line) end
G.raid5 = nil

-- Any listed blessing counts; Freedom (1044) doesn't.
G.raid4 = { class = "PALADIN", name = "Ysaline Corbecendre", group = 2, auras = { FORT, INT, FED, KINGS } }
G.raid1.auras = { FORT, INT, FED, 25291 }      -- Blessing of Might, its top rank
G.raid3.auras = { FORT, INT, FED, 1044 }       -- Blessing of Freedom
l = lines(true)
found = nil
for _, line in ipairs(l) do if line:find("^Bénédiction") then found = line end end
eq(found, "Bénédiction : Théo(1), Garance(2)", "core: any listed blessing counts, Freedom doesn't")
G.raid4 = nil
G.raid1.auras, G.raid3.auras = { FORT, INT, FED }, { FORT, INT, FED }

-- Food: each kind of id.
G.raid2.auras = { FORT, 25661 }
l = lines(true)
eq(l[1], "PP :: Aucun buff manquant.", "core: Chimaerok Chops' Increased Stamina is food")
G.raid2.auras = { FORT, 18191 }
eq(lines(true)[1], "PP :: Aucun buff manquant.", "  Windblossom Berries' too")
G.raid2.auras = { FORT, 18192 }
eq(lines(true)[1], "PP :: Aucun buff manquant.", "  Grilled Squid's too")
G.raid2.auras = { FORT, 1249521 }
l = lines(true)
eq(l[2], "Nourriture : Garance(2)", "  the fishing and experience food isn't")
G.raid2.auras = { FORT, FED }

-- The player is one raidN: listed once, the header counting one.
G.raid1.auras = { INT, FED }
G.raid2.auras = { FORT, FED }
G.raid3.auras = { FORT, INT, FED }
l = lines(true)
eq(l[1] .. " | " .. l[2], "PP :: Buffs manquants : 1 | Robustesse : Odile(1)", "core: the reporter alone missing: once")
G.raid1.auras = { FORT, INT, FED }

-- Unknown: never named, counted in the header.
G.raid2.raise = 1
l, res = lines(true)
eq(l[1], "PP :: Aucun buff manquant. (illisibles : 1)", "core: a raising walk: unknown, counted, never named")
G.raid2.raise = nil
G.raid2.auras = { FED, FORT }
G.raid2.raise = 2                                -- a walk failing partway: its first aura dropped
l = lines(true)
eq(l[1], "PP :: Aucun buff manquant. (illisibles : 1)", "  failing partway: the partial read dropped")
G.raid2.raise = nil
G.raid2.secretAt = 1
eq(lines(true)[1], "PP :: Aucun buff manquant. (illisibles : 1)", "  a secret aura: unknown")
G.raid2.secretAt, G.raid2.secretId = nil, 1
eq(lines(true)[1], "PP :: Aucun buff manquant. (illisibles : 1)", "  a secret spell id: unknown")
G.raid2.secretId = nil
G.raid2.auras, G.raid2.visible = {}, false
eq(lines(true)[1], "PP :: Aucun buff manquant. (illisibles : 1)", "  not visible and no aura read: unknown (M16b)")
G.raid2.auras = { FED }
l = lines(true)
eq(l[2], "Robustesse : Garance(2)", "  not visible with auras read: counted (M16)")
G.raid2.visible, G.raid2.auras = nil, {}
l = lines(true)
eq(l[1], "PP :: Buffs manquants : 1", "  visible, no aura at all: missing everything")
G.raid2.auras = { FORT, FED }
G.raid2.class = S
l = lines(true)
eq(l[1], "PP :: Aucun buff manquant.", "  a secret class: not a member at all")
G.raid2.class = "WARRIOR"
G.raid2.name = S
eq(lines(true)[1], "PP :: Aucun buff manquant. (illisibles : 1)", "  a secret name: unknown, never named")
G.raid2.name = "Garance Vaillefer"

-- The cut: 255 bytes, a list ending " +N"; at most six lines.
G = {}
for i = 1, 40 do
    G["raid" .. i] = { class = i == 1 and "PRIEST" or "WARRIOR", name = "Membreaunomtreslong" .. i .. " X",
        group = math.ceil(i / 5), auras = i == 1 and { FORT } or {} }
end
l = lines(true)
for i, line in ipairs(l) do check(#line <= 255, "cut: line " .. i .. " within 255 bytes (" .. #line .. ")") end
check(l[2]:find(" %+%d+$") ~= nil, "  a long list ends with +N")
local shown = select(2, l[2]:gsub("%(%d+%)", ""))
local rest = tonumber(l[2]:match("%+(%d+)$"))
eq(shown + rest, 39, "  shown plus the rest: every warrior")
G.raid2.class = "DRUID"
G.raid3.class = "MAGE"
G.raid4.class = "PALADIN"
l = lines(true)
eq(#l, 6, "  every buff missing: the header and five lines, no more")
check(#l <= R.MAX_LINES, "  within MAX_LINES")

-- ===================== The client =====================
-- The plugin, loaded as the client would (test_raid's loader).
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

-- The group's reads on the client.
local NUM = 0
function GetNumGroupMembers() return NUM end
function UnitExists(u) return G[u] ~= nil end
function UnitIsConnected(u) return G[u] ~= nil end
function UnitIsDeadOrGhost(u) return false end
function UnitIsVisible(u) return true end
function UnitClass(u) local m = G[u]; if m then return "x", m.class, 1 end end
function UnitName(u)
    if u == "player" then return WoW.playerName, WoW.playerSurname end
    local m = G[u]
    return m and m.name
end
function GetRaidRosterInfo(i) local m = G["raid" .. i]; if m then return m.name, 0, m.group end end
C_UnitAuras = rawget(_G, "C_UnitAuras") or {}
C_UnitAuras.GetAuraDataByIndex = function(u, i, filter)
    assert(filter == "HELPFUL")
    local m = G[u]
    local id = m and m.auras[i]
    return id and { spellId = id } or nil
end
local INITIATOR_ME = true
function UnitIsUnit(a, b)
    -- A secret passed in would compare as ours: the guard must stop it first.
    if a == "player" and issecretvalue(b) then return true end
    if a == "player" and b == "Odile Brumefer" then return INITIATOR_ME end
    return a == b
end
local AURAS_SECRET = false
C_Secrets = rawget(_G, "C_Secrets") or {}
C_Secrets.ShouldAurasBeSecret = function() return AURAS_SECRET end

local function enter(kind)
    WoW.inInstance = kind
    WoW.fire("PLAYER_ENTERING_WORLD", false, false)
end
local function raid()
    G = {
        raid1 = { class = "PRIEST", name = "Odile Brumefer", group = 1, auras = { FORT, FED } },
        raid2 = { class = "WARRIOR", name = "Garance Vaillefer", group = 2, auras = { FED } },
    }
    NUM = 2
    WoW.group = { raid = true, leader = true, units = { { guid = "Player-1-2", name = "Garance Vaillefer" } } }
end
raid()
local PP = ParsePartout
newChat()
local function sentTexts()
    local t = {}
    for _, m in ipairs(WoW.sentChat) do t[#t + 1] = m.chatType .. " " .. m.text end
    return table.concat(t, " | ")
end
local function ready(initiator)
    WoW.sentChat = {}
    WoW.fire("READY_CHECK", initiator or "Odile Brumefer", 35)
    return sentTexts()
end

-- Off by default: nothing loads for it, a ready check sends nothing.
eq(PP.db.raidReadyReport, false, "client: off by default")
enter("none")
eq(ready(), "", "  off: a ready check sends nothing")

PP.Settings.SetRaidReadyReport(true)
local ns = PP._raidNs
check(ns ~= nil and ns.ReportLive ~= nil, "client: on, the plugin loads in the world (a group forming in town)")
check(ns.ReportLive.Active(), "  the report active")
eq(ready(), "RAID PP :: Buffs manquants : 1 | RAID Robustesse : Garance(2)", "  our ready check: the lines on RAID")
eq(ready("Garance Vaillefer"), "", "  someone else's check: nothing from us")
INITIATOR_ME = WoW.Secret and WoW.Secret(true) or true
eq(ready(), "", "  an identity test read secret: nothing")
INITIATOR_ME = true
eq(ready(WoW.Secret("Odile Brumefer")), "", "  a secret initiator: nothing")
WoW.lockdown = true
newChat()
eq(ready(), "", "  the chat locked: the event's payload isn't touched")
eq(#newChat(), 0, "  and nothing said: someone else's check may be locked too")
check(PP.failures["raid report check"] ~= nil, "  but kept for /pp erreurs (M16b's raid night sees it)")
eq(PP.API.Reason(PP.failures["raid report check"]), PP.L("RAID_REPORT_SKIPPED_lockdown"), "  in the player's language")
WoW.lockdown = false

-- The addon's language, the client's by default (the owner, 2026-12-19), not
-- the guild communications'.
PP.db.language = "en"
eq(ready(), "RAID PP :: Missing buffs: 1 | RAID Fortitude: Garance(2)", "client: in the addon's language")
PP.db.language = nil
PP.db.commLanguage = "en"
eq(ready(), "RAID PP :: Buffs manquants : 1 | RAID Robustesse : Garance(2)", "  the communications' language doesn't change it")
PP.db.commLanguage = nil
WoW.locale = "enUS"
eq(ready(), "RAID PP :: Missing buffs: 1 | RAID Fortitude: Garance(2)", "  an English client, the language on auto: English")
WoW.locale = "frFR"

-- A party: PARTY, the player and party1.
G = {
    player = { class = "PRIEST", name = "Odile", auras = { FORT, FED } },
    party1 = { class = "WARRIOR", name = "Garance Vaillefer", auras = { FORT } },
}
NUM = 2
WoW.group = { raid = false, leader = true, units = { { guid = "Player-1-2", name = "Garance Vaillefer" } } }
eq(ready(), "PARTY PP :: Buffs manquants : 1 | PARTY Nourriture : Garance", "client: a party, on PARTY")
raid()

-- The checks before reading.
local function refusedWith(key)
    local before = #WoW.chat
    WoW.sentChat = {}
    local ok, why = ns.ReportLive.Post("manual")
    local said = false
    for i = before + 1, #WoW.chat do if WoW.chat[i]:find(PP.L(key), 1, true) then said = true end end
    return not ok and #WoW.sentChat == 0 and said, why
end
WoW.combat = true
check(refusedWith("RAID_REPORT_REFUSED_combat"), "client: in combat, refused and said")
WoW.combat = false
WoW.unitCombat = true
check(refusedWith("RAID_REPORT_REFUSED_combat"), "  in a fight by UnitAffectingCombat too")
WoW.unitCombat = nil
WoW.group.leader = false
check(refusedWith("RAID_REPORT_REFUSED_permission"), "  a plain member: refused")
WoW.group.assistant = true
eq((ns.ReportLive.Post("manual")), true, "  an assistant may")
WoW.group.assistant, WoW.group.leader = nil, true
AURAS_SECRET = true
check(refusedWith("RAID_REPORT_REFUSED_secret"), "  auras secret: refused")
AURAS_SECRET = WoW.Secret(false)
check(refusedWith("RAID_REPORT_REFUSED_secret"), "  the flag itself secret: refused")
AURAS_SECRET = false
local home = IsInGroup
IsInGroup = function(category) return category ~= 1 and false or false end
check(refusedWith("RAID_REPORT_REFUSED_group"), "  not in a home group (an instance group only): refused")
IsInGroup = home

-- The lockdown before each line: set after the first, the rest stop.
local send = C_ChatInfo.SendChatMessage
C_ChatInfo.SendChatMessage = function(text, chatType)
    send(text, chatType)
    WoW.lockdown = true
end
WoW.sentChat = {}
local ok, why = ns.ReportLive.Post("manual")
eq(#WoW.sentChat, 1, "client: the lockdown read before each line: one went, the rest stopped")
eq(why, "lockdown", "  said why")
C_ChatInfo.SendChatMessage = send
WoW.lockdown = false
-- A send raising once: the lines stop there, the rest never tried.
local tries = 0
C_ChatInfo.SendChatMessage = function(text, chatType)
    tries = tries + 1
    if tries == 1 then error("nope") end
    send(text, chatType)
end
WoW.sentChat = {}
ok, why = ns.ReportLive.Post("manual")
eq(why, "raised", "client: a raising send stops the lines")
eq(#WoW.sentChat, 0, "  nothing after it")
C_ChatInfo.SendChatMessage = send
-- The lockdown read secret: locked.
local lockRead = C_ChatInfo.InChatMessagingLockdown
C_ChatInfo.InChatMessagingLockdown = function() return WoW.Secret(false) end
WoW.sentChat = {}
ok, why = ns.ReportLive.Post("manual")
eq(why, "lockdown", "client: a secret lockdown read is a lockdown")
eq(#WoW.sentChat, 0, "  nothing sent")
C_ChatInfo.InChatMessagingLockdown = lockRead

-- ===================== The bar's « Buffs » =====================
PP.Settings.SetRaidTools(true)
PP.Settings.SetRaidToolsWhere = PP.Settings.SetRaidToolsWhere
PP.db.raidToolsWorld = true
PP.RaidGate.Apply("tools")
enter("none")
local Tools = ns.ToolsLive
local buttons = Tools._test.buttons()
check(buttons.buffs ~= nil and buttons.buffs:IsShown(), "bar: « Buffs » shown while the report is on")
local keys = ns.Tools.Layout(true, true, false, true)
eq(keys[#keys - 1], "buffs", "  between Appel and Pull")
eq(#ns.Tools.Layout(true, true, false, false), 12, "  not there with the report off")
WoW.sentChat = {}
WoW.click(buttons.buffs, "LeftButton")
eq(#WoW.sentChat, 2, "  its click posts the same lines")
WoW.group.leader = false
WoW.fire("PARTY_LEADER_CHANGED")
check(not buttons.buffs:IsEnabled(), "  greyed for a plain member, as Appel")
WoW.group.leader = true
WoW.fire("PARTY_LEADER_CHANGED")
check(buttons.buffs:IsEnabled(), "  lit again for the leader")
PP.Settings.SetRaidReadyReport(false)
check(not ns.ReportLive.Active(), "bar: the report off")
check(not ns.ReportLive._test.events:IsEventRegistered("READY_CHECK"), "  READY_CHECK no longer listened to")
check(refusedWith("RAID_REPORT_REFUSED_off"), "  a direct post: refused, said")
check(not buttons.buffs:IsShown(), "  « Buffs » gone")
WoW.sentChat = {}
eq(ready(), "", "  a ready check sends nothing")
-- A click that reached it anyway (a relayout held by a fight): refused at once.
newChat()
buttons.buffs:GetScript("OnClick")(buttons.buffs, "LeftButton")
eq(#WoW.sentChat, 0, "  a held click posts nothing")
check(chatHas(PP.L("RAID_REPORT_REFUSED_off"):gsub("%p", "%%%0")), "  and says the report is off")

done("test_raid_report")
