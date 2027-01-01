-- The leader's ready check panel (#205, docs/RAID-HELPERS.md section 13): the
-- pure core (Lead.lua), then the client side (LeadLive.lua): who sees it and
-- where, a check's answers and its end, the frozen result and what drops it, the
-- drawing, its place and its demo. Every name is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PLUGIN, DIR = "ParsePartout_Raid", "Plugins/Raid/"
local pure = { ok = true }
for _, file in ipairs({ "BuffsData.lua", "Report.lua", "Lead.lua" }) do assert(loadfile(DIR .. file))(PLUGIN, pure) end
local Lead, D = pure.Lead, pure.BuffsData
local FORT, INT, FOOD = 10938, 10157, 19705

-- ===================== The answers =====================
local function e(guid, status) return { guid = guid, status = status } end
local function m(guid, class, auras, more)
    local r = { unit = "u" .. tostring(guid), guid = guid, name = guid, full = guid, label = guid, class = class, group = 1, dead = false, auras = auras }
    for k, v in pairs(more or {}) do r[k] = v end
    return r
end
local OK = { [FORT] = true, [FOOD] = true }
local function kinds(c, members, over, timed)
    local by = {}
    for _, row in ipairs(Lead.Read(c, members, D.BUFFS, D.FOOD, over, timed).rows) do by[row.m.guid or "?"] = row.kind end
    local out = {}
    for i, one in ipairs(members) do out[i] = by[one.guid or "?"] end
    return table.concat(out, " ")
end
local A, B, C = m("A", "ROGUE", OK), m("B", "ROGUE", OK), m("C", "ROGUE", OK)
local c = Lead.New()
Lead.Sweep(c, { e("A", "ready"), e("B", "waiting"), e("C", "waiting") })
eq(kinds(c, { A, B, C }), "ready waiting waiting", "answers: as read")
eq(Lead.Answered(c, {}), false, "  not all in")
Lead.Sweep(c, { e("A", nil), e("B", "notready"), e("C", nil) })
eq(kinds(c, { A, B, C }), "ready notready unknown", "  an answer given survives a failed read; one awaited is unknown")
eq(Lead.Answered(c, {}), false, "  an unreadable one isn't an answer")
eq(Lead.Answered(c, { C = true }), true, "  but the offline aren't waited for")
Lead.Sweep(c, { e("A", "ready"), e("D", nil), e("C", "ready") })
eq(kinds(c, { A, m("D", "ROGUE", OK), C }), "ready late ready", "  a replacement in the slot: not asked, no answer inherited")
eq(Lead.Answered(c, {}), true, "  nor waited for; the one gone neither")
Lead.Sweep(c, { e("A", "ready"), e("C", "ready"), e(nil, "ready") })
eq(Lead.Answered(c, {}), false, "  a member with no GUID: never sure")
eq(Lead.Answered(Lead.New(), {}), false, "  nothing swept: no")

c = Lead.New()
Lead.Sweep(c, { e("A", "waiting"), e(nil, "waiting"), e("C", "odd") })
eq(kinds(c, { A, B, C }, true, true), "none unknown unknown", "  over: no answer; joined or unread at the start: in doubt")
eq(kinds(c, { A }, true, false), "unknown", "  over without a known time: in doubt")
eq(kinds(c, { m(nil, "ROGUE", OK) }), "unknown", "  no GUID: unknown")

c = Lead.New()
Lead.Sweep(c, { e("A", "ready"), e("B", "waiting") })
Lead.Sweep(c, { e("A", "ready") })
eq(Lead.Answered(c, {}), true, "  someone who left without answering isn't waited for")

-- ===================== What's missing, who comes first =====================
c = Lead.New()
local all = {}
for _, g in ipairs({ "A", "B", "C", "D", "E", "F", "G", "H" }) do all[#all + 1] = e(g, g == "B" and "notready" or g == "C" and "waiting" or "ready") end
Lead.Sweep(c, all)
local who = {
    m("A", "PRIEST", OK), m("B", "ROGUE", OK), m("C", "ROGUE", OK), m("D", "ROGUE", {}),
    m("E", "MAGE", nil, { offline = true }), m("F", "ROGUE", {}, { dead = true }), m("G", "ROGUE", nil), m("L", "ROGUE", OK),
}
local d = Lead.Read(c, who, D.BUFFS, D.FOOD, false, true)
local function list(rows)
    local out = {}
    for i, row in ipairs(rows) do
        out[i] = row.m.guid .. (#row.missing > 0 and "(" .. table.concat(row.missing, ",") .. ")" or "") .. (row.unread and "?" or "")
    end
    return table.concat(out, " ")
end
eq(list(d.attention), "B F E C L", "attention: who isn't ready, first who holds the raid up; the dead one said ready")
eq(list(d.prep), "D(fortitude,food) G?", "prep: who lacks something, then the unread; an offline mage brings no Intellect")
eq(d.counts.ready .. " " .. d.counts.notready .. " " .. d.counts.waiting .. " " .. d.counts.offline .. " " .. d.counts.late .. " " .. d.total,
    "4 1 1 1 1 8", "  the counts are the answers', the dead by theirs")
local function buffs(data)
    local out = {}
    for i, b in ipairs(data.buffs) do out[i] = b.key .. ":" .. list(b.rows):gsub("%b()", "") end
    return table.concat(out, " ")
end
eq(buffs(d), "fortitude:D food:D", "  by buff")
who[3].auras, who[4].group, who[1].group, who[2].group = { [FOOD] = true }, 2, 2, 3
d = Lead.Read(c, who, D.BUFFS, D.FOOD, false, true)
eq(list(d.attention), "B F E C(fortitude) L", "  waiting and unbuffed: in both")
eq(list(d.prep), "C(fortitude) D(fortitude,food) G?", "    by group, the unread last")
eq(buffs(d), "fortitude:C D food:D", "    each buff its own")
eq(list(Lead.Roster(d)), "F E C(fortitude) L G? A D(fortitude,food) B", "  everyone: by subgroup, the same order within")
eq(list(Lead.Read(c, { m("H", "WARRIOR", OK), m("A", "MAGE", OK) }, D.BUFFS, D.FOOD).rows), "A(intellect) H", "  Intellect: never a warrior")
eq(#Lead.Read(c, { m("H", nil, nil, { name = false, full = false }) }, D.BUFFS, D.FOOD).rows, 1, "  an unreadable class: still a row")
eq(#Lead.Read(c, { m("A", "ROGUE", OK, { dead = true }) }, D.BUFFS, D.FOOD).attention, 1, "  ready but dead: to see")

eq(Lead.Read(c, { m("A", "ROGUE", nil, { dead = true }) }, D.BUFFS, D.FOOD).rows[1].unread, nil, "    and not asked for their buffs")

-- The flask, one more check (#282), and what the leader wants.
local FLASK = 17628
local FL = { [FLASK] = true }
c = Lead.New()
Lead.Sweep(c, { e("A", "ready"), e("B", "ready"), e("D", "ready"), e("E", "ready"), e("F", "ready") })
who = { m("A", "ROGUE", { [FORT] = true, [FOOD] = true, [FLASK] = true }), m("B", "ROGUE", OK), m("D", "ROGUE", OK, { dead = true }),
    m("E", "ROGUE", nil, { offline = true }), m("F", "ROGUE", nil) }
d = Lead.Read(c, who, D.BUFFS, D.FOOD, false, true, FL)
eq(list(d.prep) .. " / " .. buffs(d), "B(flask) F? / flask:B", "flask: who has none, never the dead, the offline or the unread")
eq(list(Lead.Read(c, who, D.BUFFS, D.FOOD, false, true).prep), "F?", "  not asked for: not looked for")
local function flaskOf(d, name) for _, r in ipairs(d.rows) do if r.m.name == name then return r.flask end end end
eq(flaskOf(d, "A"), FLASK, "  which one they have")
eq(flaskOf(d, "B"), nil, "    none")
eq(flaskOf(Lead.Read(c, who, D.BUFFS, D.FOOD, false, true, FL, function(k) return k ~= "flask" end), "A"), nil, "    not wanted: not said")
local function wants(...)
    local set = {}
    for _, k in ipairs({ ... }) do set[k] = true end
    return function(k) return set[k] == true end
end
who = { m("A", "PRIEST", {}), m("F", "ROGUE", nil) }
eq(buffs(Lead.Read(c, who, D.BUFFS, D.FOOD, false, true, FL, wants("food"))), "food:A", "wants: food without Fortitude")
eq(buffs(Lead.Read(c, who, D.BUFFS, D.FOOD, false, true, FL, wants("fortitude"))), "fortitude:A", "  Fortitude without food")
eq(buffs(Lead.Read(c, who, D.BUFFS, D.FOOD, false, true, FL, wants("food", "flask"))), "food:A flask:A", "  the flask after the food")
eq(#Lead.Read(c, who, D.BUFFS, D.FOOD, false, true, FL, wants()).prep, 0, "  nothing wanted: nothing to prepare, the unread neither")
who = { m("A", "MAGE", { [INT] = true }), m("F", "WARRIOR", nil) }
eq(#Lead.Read(c, who, D.BUFFS, D.FOOD, false, true, FL, wants("intellect")).prep, 0, "  Intellect alone: an unread warrior isn't expected to have it")
who[2].class = "PRIEST"
eq(list(Lead.Read(c, who, D.BUFFS, D.FOOD, false, true, FL, wants("intellect")).prep), "F?", "    an unread priest is")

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
local G, HIDDEN, READS, NUM = {}, false, 0, 0
C_UnitAuras = rawget(_G, "C_UnitAuras") or {}
C_UnitAuras.GetAuraDataByIndex = function(unit, i)
    READS = READS + (i == 1 and unit == "raid1" and 1 or 0)
    local a = G[unit] and G[unit].auras[i]
    return a and { spellId = a } or nil
end
C_Secrets = rawget(_G, "C_Secrets") or {}
C_Secrets.ShouldAurasBeSecret = function() return HIDDEN end
local classWas, nameWas, guidWas = UnitClass, UnitName, UnitGUID
function UnitClass(u) if G[u] then return "x", G[u].class end return classWas(u) end
function UnitName(u) if G[u] then return G[u].name:match("^(%S+)%s*(.*)$") end return nameWas(u) end
function UnitGUID(u) if G[u] then return G[u].guid end return guidWas(u) end
function GetUnitName(u) return G[u] and G[u].name end
function UnitExists(u) return G[u] ~= nil or u == "player" end
function UnitIsConnected(u) return G[u] ~= nil and not G[u].offline end
function UnitIsDeadOrGhost(u) return G[u] ~= nil and G[u].dead == true end
function UnitIsFeignDeath() return false end
function UnitIsVisible() return true end
function GetRaidRosterInfo(i) return "x", 0, G["raid" .. i] and G["raid" .. i].group end
function GetNumGroupMembers() return NUM end
local NILLED = false
function GetReadyCheckStatus(u) if NILLED then return nil end return G[u] and G[u].status end
RAID_CLASS_COLORS = { ROGUE = { r = 1, g = 0.96, b = 0.41 } }
WoW.spells[FORT] = { name = "Robustesse", icon = 135987 }
WoW.spells[17628] = { name = "Pouvoir suprême", icon = 134821 }
WoW.spells[17626] = { name = "Flacon des Titans", icon = 134842 }
WoW.items[13510] = { name = "Flacon des Titans" }
WoW.spells[FOOD] = { name = "Bien nourri", icon = 136000 }
WoW.guild = { name = "Parse Partout", myRank = 4,
    ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member" },
    members = { { name = "Aline Dubois", rank = 4, level = 60, class = "PRIEST", online = true, note = "", guid = "Player-1-0000A11E" } } }
WoW.level, WoW.class = 60, "PRIEST"
WoW.addonMeta["X-Dev"] = "1"
local widthWas = WoW.Methods.GetStringWidth
WoW.Methods.GetStringWidth = function(fs)             -- the client doesn't measure the colour codes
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
S.SetRaidLeadShow("raidLeadFlasks", false)      -- its own part, below

local BUFFED = { FORT, FOOD }
local function raid()
    G = { raid1 = { guid = "g1", class = "PRIEST", name = "Aline Dubois", group = 1, auras = BUFFED, status = "ready" },
        raid2 = { guid = "g2", class = "ROGUE", name = "Bastien Roc", group = 2, auras = {}, status = "waiting" },
        raid3 = { guid = "g3", class = "MAGE", name = "Colombe Azur", group = 2, auras = { FORT, FOOD, INT }, status = "waiting" } }
    G.raid1.auras = { FORT, FOOD, INT }
    NUM, NILLED, HIDDEN = 3, false, false
    WoW.group = { raid = true, units = {}, leader = true }
end
raid()
WoW.now = 1000
local function enter(kind)
    WoW.inInstance = kind
    WoW.fire("PLAYER_ENTERING_WORLD", false, false)
end
local ns, Live
local POISON = setmetatable({}, { __tostring = function() error("read") end, __index = function() error("read") end })
local function start(left) WoW.fire("READY_CHECK", POISON, left or 35) end
local function answer(u, status) G[u].status = status; WoW.fire("READY_CHECK_CONFIRM", POISON, POISON) end
local function finish(pre) NILLED = true; WoW.fire("READY_CHECK_FINISHED", pre); NILLED = false end
local function panel() return Live._test.panel() end
local function up() return panel() ~= nil and panel():IsShown() end
local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
-- The rows by list: those with a mark, then the preparation's after " || ".
local function text(r)
    local icons = {}
    for _, t in ipairs(r.icons) do if t:IsShown() then icons[#icons + 1] = "<" .. t:GetTexture() .. ">" end end
    return (plain(r.name:GetText() .. " " .. r.group:GetText() .. " " .. r.text:GetText() .. " " .. table.concat(icons, " ")):gsub("%s+", " "):gsub(" $", ""))
end
local function rows()
    local a, b = {}, {}
    for _, r in ipairs(panel().cards) do
        if r:IsShown() then
            local to = r.mark:IsShown() and a or b
            to[#to + 1] = text(r)
        end
    end
    return table.concat(a, " | ") .. (#b > 0 and " || " .. table.concat(b, " | ") or "")
end
local function strip()
    local out = {}
    for _, x in ipairs(panel().buffs) do if x:IsShown() then out[#out + 1] = x.icon:GetTexture() .. x.text:GetText() end end
    return table.concat(out, " ")
end
local function counts() return panel().ready:GetText():match("^%d+/%d+") .. (panel().counts:IsShown() and " " .. plain(panel().counts:GetText()) or "") end
local function title() return panel().title:GetText() end

-- The switch and the gate.
eq(PP.db.raidLeadPanel, false, "switch: off by default")
eq(PP.db.raidLeadPos, nil, "  no place saved")
S.SetRaidReal(false)      -- on by default, it loads the plugin in a dungeon
enter("raid")
eq(PP.RaidGate.Status(), "idle", "  off: nothing loads, in a raid")
WoW.inInstance = "none"
S.SetRaidLeadPanel(true)
for _, kind in ipairs({ "party", "none", "pvp", "arena", "scenario" }) do
    enter(kind)
    eq(PP.RaidGate.Runs("lead", kind), false, "gate: not in " .. kind)
    eq(PP.RaidGate.Status(), "idle", "  nor does it load there")
end
enter("raid")
eq(PP.RaidGate.Status(), "loaded", "  in a raid: loaded")
ns = PP._raidNs
Live = ns.LeadLive
check(Live._test.ready:IsEventRegistered("READY_CHECK"), "  in a raid: a check is heard")
local function heard()
    local n = 0
    for _, l in ipairs({ Live.CHECK, Live.KEPT }) do
        for _, ev in ipairs(l) do if Live._test.watcher:IsEventRegistered(ev) then n = n + 1 end end
    end
    return n
end
eq(heard(), 0, "  and nothing else before one")

-- A check.
local said = #WoW.sentChat
start()
check(up(), "check: the panel, the initiator never read")
eq(title(), "Appel", "  its title")
eq(counts(), "1/3 2 en attente", "  the counts")
eq(panel().ready:GetText(), "1/3 ont répondu prêt", "    in words")
eq(select(2, panel().bar:GetMinMaxValues()) .. " " .. panel().bar:GetValue(), "3 1", "    and the bar")
eq(rows(), "Bastien G2 En attente | Colombe G2 En attente || Bastien G2 <135987> <136000>", "  who's awaited; beside, what's missing; nothing on the ready and buffed")
eq(strip(), "135987×1 136000×1", "  by buff")
eq(panel().attention:GetText() .. " / " .. panel().prep:GetText(), "À surveiller (2) / Buffs et préparation (1)", "  each section counted")
eq((select(2, panel().cards[1].name:GetTextColor())), 0.96, "  the class's colour")
answer("raid2", "ready")
WoW.advance(Live.EVERY)
eq(rows(), "Colombe G2 En attente || Bastien G2 <135987> <136000>", "  ready without buffs: only there")
answer("raid3", "notready")
WoW.advance(Live.EVERY)
eq(rows(), "Colombe G2 Pas prêt || Bastien G2 <135987> <136000>", "  not ready")
panel().view:GetScript("OnClick")()
eq(rows(), "Aline G1 | Colombe G2 | Bastien G2 <135987> <136000>", "  everyone: by group")
check(strip() == "" and not panel().prep:IsShown() and not panel().attention:IsShown() and not panel().split:IsShown(), "    no section left")
eq(panel().view:GetText(), "Problèmes seulement", "    its button the way back")
panel().view:GetScript("OnClick")()
eq(#WoW.sentChat, said, "  nothing said")
READS = 0
for _ = 1, 10 do WoW.fire("UNIT_AURA", "raid2") end
WoW.advance(Live.EVERY)
eq(READS, 1, "  one read for ten events")
WoW.fire("UNIT_AURA", "raid2")
WoW.advance(Live.EVERY - 0.1)
eq(READS, 1, "    none sooner than its time")
WoW.advance(1)
READS = 0
for _, u in ipairs({ "target", "nameplate2", "raidpet1" }) do WoW.fire("UNIT_AURA", u) end
WoW.advance(1)
eq(READS, 0, "  another unit's: none")
G.raid2.auras = { FORT, FOOD }                        -- just before the end, no refresh yet
WoW.now = 1010
finish(false)
eq(title(), "Résultats de l'appel · " .. date("%H:%M"), "result: everyone answered, its hour")
eq(rows(), "Colombe G2 Pas prêt", "  a buff landed just before counts")
G.raid2.auras, G.raid3.status = {}, "ready"
READS = 0
WoW.fire("UNIT_AURA", "raid2")
WoW.fire("READY_CHECK_CONFIRM", POISON, POISON)
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.advance(60)
eq(READS .. rows(), "0Colombe G2 Pas prêt", "  frozen: nothing read, nothing changed, its deadline passed too")
panel().view:GetScript("OnClick")()
eq(rows(), "Aline G1 | Colombe G2 | Bastien G2", "  everyone, on the frozen rows")
panel().view:GetScript("OnClick")()

-- Closed, opened again, a fight.
panel().close:GetScript("OnClick")()
check(not up(), "closed by its cross")
newChat()
SlashCmdList.PARSEPARTOUT("appel")
check(up(), "  /pp appel: again")
SlashCmdList.PARSEPARTOUT("check")
check(not up(), "  /pp check: closed")
SlashCmdList.PARSEPARTOUT("appel")
WoW.fire("PLAYER_REGEN_DISABLED")
check(not up(), "  a fight: hidden")
WoW.combat = true
SlashCmdList.PARSEPARTOUT("appel")
check(not up(), "    not opened in it")
eq(#newChat(), 1, "    said why")
WoW.combat = false
SlashCmdList.PARSEPARTOUT("appel")
check(up() and rows() == "Colombe G2 Pas prêt", "    there after it")
raid()
WoW.combat = true
start()
WoW.combat = false
check(not up() and not PP.Raid.LeadToggle(), "  a new check in a fight: the old result dropped, nothing kept")
eq(heard(), 0, "    nothing listened to")

-- Closed during a check: stays closed, its end too.
start()
panel().close:GetScript("OnClick")()
local buffsRead, realReads = 0, ns.ReportLive.Reads
ns.ReportLive.Reads = function(...) buffsRead = buffsRead + 1 return realReads(...) end
answer("raid2", "ready")
WoW.advance(1)
check(not up(), "closed during a check: a refresh doesn't open it")
eq(buffsRead, 0, "  nor reads anyone's buffs")
ns.ReportLive.Reads = realReads
answer("raid3", "ready")
finish(false)
check(not up(), "  nor its end")
check(PP.Raid.LeadToggle() and title():find("·", 1, true), "  /pp appel has the result")

-- The end.
raid()
start()
finish(true)
eq(title(), "Appel", "end: a finish with answers awaited is another check's")
finish(false)
eq(title(), "Appel", "  whatever preempted says")
WoW.advance(33.5)
finish(WoW.Secret(true))
check(title():find("·", 1, true), "  within two seconds of its time: the end")
eq(counts(), "1/3 2 sans réponse", "    the awaited never answered")
raid()
start()
WoW.advance(38)
answer("raid2", "ready")
WoW.advance(0.5)
finish(false)
eq(counts(), "2/3 1 sans réponse", "  an end 3.5 s late: the answers until then count")
raid()
start()
WoW.advance(44.9)
eq(title(), "Appel", "  no finish heard: still running")
WoW.advance(0.2)
eq(counts(), "1/3 2 sans réponse", "    then its own deadline")
raid()
start(WoW.Secret(35))
WoW.advance(30)
eq(title(), "Appel", "  a time that can't be read: the usual one")
WoW.advance(15.1)
eq(counts(), "1/3 2 réponses illisibles", "    its silences in doubt")
raid()
G.raid3.offline = true
start()
answer("raid2", "ready")
finish(false)
eq(counts(), "2/3 1 hors ligne", "  the offline aren't waited for")
raid()                                                -- a second check before the first one's end
start()
WoW.advance(20)
start()
finish(true)
eq(title(), "Appel", "second check: the first one's end after it, ignored")
WoW.advance(26)
eq(title(), "Appel", "  the first one's deadline too")
WoW.advance(19.1)
check(title():find("·", 1, true), "  its own ends it")
raid()
start()
finish(true)
start()
eq(counts(), "1/3 2 en attente", "  the first one's end before it: starts afresh")

-- The roster.
raid()
start()
answer("raid2", "ready")
G.raid3, NUM = nil, 2
WoW.fire("GROUP_ROSTER_UPDATE")
finish(false)
check(title():find("·", 1, true), "roster: the last one awaited left: the end is the end")
raid()
start()
panel().close:GetScript("OnClick")()
G.raid2.auras = { FORT }
SlashCmdList.PARSEPARTOUT("appel")
check(rows():find("|| Bastien G2 <136000>", 1, true), "  /pp appel during a check: read anew")
raid()
start()
answer("raid2", "ready")
G.raid2 = { guid = "g9", class = "ROGUE", name = "Doris Lame", group = 2, auras = { FORT, FOOD } }
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.advance(1)
eq(rows(), "Colombe G2 En attente | Doris G2 Arrivé après", "roster: a swap in the slot inherits nothing")
HIDDEN = true
WoW.fire("ADDON_RESTRICTION_STATE_CHANGED", 4, 1)
WoW.advance(1)
check(rows():find("Colombe G2 Buffs inconnus", 1, true) and strip() == "", "  the auras secret: unreadable, never missing")
HIDDEN = false
G.raid2.class = WoW.Secret("ROGUE")
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.advance(1)
eq(rows(), "Colombe G2 En attente | Doris Lame G2 Arrivé après || Doris Lame G2 Buffs inconnus", "  an unreadable class: a row still")

-- Who may, and what drops it.
local function dropped(what, fire)
    for _, over in ipairs({ false, true }) do
        raid()
        start()
        if over then
            answer("raid2", "ready")
            answer("raid3", "ready")
            finish(false)
        end
        check(up(), "drop: up")
        fire()
        check(not up() and not PP.Raid.LeadToggle(), "  " .. what .. (over and ", a result" or ", a check") .. ": gone")
        eq(heard(), 0, "    nothing listened to")
        WoW.advance(50)
        check(not up(), "    and no late result")
        raid()
        PP.RaidGate.Check()
    end
end
dropped("a group left", function() WoW.fire("GROUP_LEFT") end)
dropped("a group joined", function() WoW.fire("GROUP_JOINED") end)
dropped("assist lost", function() WoW.group.leader = false; WoW.fire("GROUP_ROSTER_UPDATE") end)
dropped("the lead given away", function() WoW.group.leader = false; WoW.fire("PARTY_LEADER_CHANGED") end)
dropped("out of the raid", function() enter("none"); enter("raid") end)
dropped("the switch off", function() S.SetRaidLeadPanel(false); S.SetRaidLeadPanel(true) end)
raid()
start()
WoW.fire("PLAYER_REGEN_DISABLED")
check(not up() and not PP.Raid.LeadToggle(), "a fight during a check: dropped")
start()
WoW.fire("PLAYER_LEAVING_WORLD")
check(not up(), "a loading screen during one: dropped")
WoW.group.leader = false
start()
check(not up() and heard() == 0, "may: a plain raider sees nothing")
WoW.group.assistant = true
start()
check(up(), "  an assistant does")
WoW.fire("PARTY_LEADER_CHANGED")
check(up(), "  and keeps it as the lead changes hands")
WoW.fire("GROUP_LEFT")
WoW.group.raid = false
start()
check(not up(), "  a party's assistant: no such thing")
S.SetRaidLeadPanel(false)
check(not Live._test.ready:IsEventRegistered("READY_CHECK"), "off: no check heard")
enter("party")
S.SetRaidLeadPanel(true)
raid()
start()
check(not up(), "a dungeon, the plugin loaded: nothing")
newChat()
SlashCmdList.PARSEPARTOUT("appel")
eq(#newChat(), 1, "  /pp appel says so")
enter("raid")

-- The drawing: all well, forty, its place, the tooltip, the look.
raid()
G.raid2.auras, G.raid2.status, G.raid3.status = { FORT, FOOD }, "ready", "ready"
start()
local fp = panel()
check(fp.fine:IsShown() and fp.mark:IsShown() and rows() == "" and strip() == "", "all well: one line")
eq(fp.fine:GetText(), "Les 3 joueurs sont prêts", "  in words")
check(fp.title:IsShown() and not fp.ready:IsShown() and not fp.bar:IsShown() and not fp.counts:IsShown(), "  the short header")
local compact = fp:GetHeight()
fp.view:GetScript("OnClick")()
check(not fp.fine:IsShown() and rows() == "Aline G1 | Bastien G2 | Colombe G2", "    everyone, on demand")
fp.view:GetScript("OnClick")()
check(fp.fine:IsShown(), "    and back")
G.raid2.dead = true
WoW.fire("UNIT_FLAGS", "raid2")
WoW.advance(1)
eq(rows(), "Bastien G2 Mort", "  one dead, ready: not all well")
check(not fp.fine:IsShown() and not fp.mark:IsShown() and not fp.bar:IsShown() and fp.ready:IsShown(), "    the short header still")
eq(fp.ready:GetText(), "3/3 ont répondu prêt", "    everyone answered: that's what it says")
check(tostring(fp.cards[1].mark:GetTexture()):find("RaidTargetingIcon_8", 1, true), "    a skull, never the green mark")
fp.cards[1]:GetScript("OnEnter")(fp.cards[1])
local function tipText()
    local t = {}
    for _, l in ipairs(GameTooltip._lines) do t[#t + 1] = type(l) == "table" and (l.text or l[1]) or l end
    return table.concat(t, " / ")
end
check(tipText():find("Mort", 1, true) and tipText():find("Sa réponse : prêt", 1, true), "    their answer on hover")
G.raid2.dead, G.raid2.auras, G.raid3.auras = false, { FORT }, { INT }
WoW.fire("UNIT_FLAGS", "raid2")
WoW.advance(1)
eq(rows(), " || Bastien G2 <136000> | Colombe G2 <135987> <136000>", "  all ready, two unprepared")
local function slot(r, i) local p = { fp.cards[r].icons[i]:GetPoint() } return fp.cards[r].icons[i]:IsShown() and p[2] end
check(slot(1, 2) and slot(1, 2) == slot(2, 2) and slot(2, 1) < slot(2, 2), "    a buff in the same column on every row")
check(not slot(1, 1), "    an empty place for the one had")
check(fp.cards[1]:GetWidth() >= slot(1, 2) + 16, "    the row wide enough for the last")
check(fp.cards[1]:GetWidth() >= #fp.data.buffs * ns.LeadPanel.CELL, "    and as wide as the strip under it")
G.raid3.auras = { FORT, FOOD, INT }
WoW.fire("UNIT_FLAGS", "raid3")
WoW.advance(1)
eq(rows(), " || Bastien G2 <136000>", "  all ready, one without food: that alone")
check(not fp.attention:IsShown() and not fp.split:IsShown() and fp.prep:IsShown(), "    in its one section")
raid()
for i = 4, 40 do G["raid" .. i] = { guid = "g" .. i, class = "ROGUE", name = ("Nom%02d Test"):format(i), group = math.ceil(i / 5), auras = {}, status = "waiting" } end
NUM = 40
local W, H, uw, uh = 1600, 900, UIParent.GetWidth, UIParent.GetHeight
UIParent.GetWidth, UIParent.GetHeight = function() return W end, function() return H end
start()
local LP = ns.LeadPanel
local function shownRows() local n = 0; for _, r in ipairs(fp.cards) do if r:IsShown() then n = n + 1 end end return n end
eq(shownRows(), 60, "forty: thirty of each section")
eq(fp.moreAttention:GetText() .. " / " .. fp.morePrep:GetText(), "et 9 de plus / et 8 de plus", "  the rest counted")
local function at(i) local p = { fp.cards[i]:GetPoint() } return p[4], p[5] end
check(fp.moreAttention:IsShown() and fp.morePrep:IsShown(), "    in sight")
local x1, y1 = at(1); local x16, y16 = at(16); local x31 = at(31)
check(x16 > x1 and y16 == y1 and x31 > x16, "  two columns, the second section past them")
LP.all = true
fp:Draw(fp.data)
eq(shownRows(), 40, "  everyone: a row each")
check(not fp.moreAttention:IsShown() and not fp.morePrep:IsShown(), "    none left out")
local ax, ay = at(1); local bx, by = at(11); local dx = at(31)
check(by == ay and bx > ax and dx > bx, "    ten rows a column")
eq(fp:GetScale(), 1, "  a wide screen: full size")
W = fp:GetWidth() - 100
PP.db.raidLeadPos = { x = 70, y = 400 }
fp:Draw(fp.data)
local sc = fp:GetScale()
check(sc < 1 and fp:GetWidth() * sc <= W - 2 * LP.EDGE + 0.01, "  a narrow one: shrunk to fit")
local pt = { fp:GetPoint() }
check(math.abs(pt[4] * sc - 70) < 0.01 and math.abs(pt[5] * sc - 400) < 0.01, "    at the same place")
W = 1600
WoW.fire("DISPLAY_SIZE_CHANGED")
eq(fp:GetScale(), 1, "    the window widened, nothing redrawn: full size again")
W = fp:GetWidth() - 200
WoW.fire("UI_SCALE_CHANGED")
check(fp:GetScale() < sc and fp:GetWidth() * fp:GetScale() <= W - 2 * LP.EDGE + 0.01, "    the UI's scale raised: refitted")
fp:Hide()
W = 1600
WoW.fire("DISPLAY_SIZE_CHANGED")
check(fp:GetScale() < 1, "    hidden: nothing heard")
fp:Show()
W, H = 1600, 200
fp:Draw(fp.data)
check(fp:GetScale() < 1 and fp:GetHeight() * fp:GetScale() <= H - 2 * LP.EDGE + 0.01, "    a low one too")
W, H, PP.db.raidLeadPos, LP.all = 1600, 900, nil, false
for i = 17, 40 do G["raid" .. i].status, G["raid" .. i].auras = "ready", { FORT, FOOD } end
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.advance(1)
local _, ya = at(8); local xb, yb = at(9)
eq(#fp.data.attention, 15, "  fifteen")
check(select(2, at(15)) < ya and (at(15)) == x1, "    one column")
check(fp:GetHeight() > compact, "    higher than all well")
G.raid17.status = "notready"
WoW.fire("READY_CHECK_CONFIRM", POISON, POISON)
WoW.advance(1)
check((at(9)) > x1 and select(2, at(9)) == y1 and (at(8)) == x1, "  sixteen: two columns of eight")
raid()
start()
check(shownRows() == 3, "  fewer after: none left over")
local cell = panel().cards[1]
cell:GetScript("OnEnter")(cell)
for _, want in ipairs({ "Bastien Roc", "En attente", "Il manque : Robustesse", "Il manque : Nourriture" }) do
    check(tipText():find(want, 1, true), "  on hover: " .. want .. " in " .. tipText())
end
local function lit()
    local out = {}
    for _, r in ipairs(fp.cards) do if r:IsShown() and r.glow:IsShown() then out[#out + 1] = r.list .. ":" .. r.name:GetText() end end
    return table.concat(out, " ")
end
eq(lit(), "attention:Bastien prep:Bastien", "    their row lit in both lists")
cell:GetScript("OnLeave")(cell)
eq(lit(), "", "    and out on leaving")
-- The flask, and the leader's choices (#282), redrawn at once.
S.SetRaidLeadShow("raidLeadFlasks", true)
eq(strip(), "135987×1 136000×1 134821×3", "flask: its own icon after the food's, who has none counted")
check(rows():find("Colombe G2 <134821>", 1, true) and rows():find("Bastien G2 <135987> <136000> <134821>", 1, true), "  and on the rows: " .. rows())
local bottle = fp.buffs[3]
bottle:GetScript("OnEnter")(bottle)
check(tipText():find("Flacon", 1, true) and tipText():find("Colombe Azur", 1, true), "  on hover: who has none")
G.raid1.auras, G.raid3.auras = { FORT, FOOD, INT, 17628 }, { FORT, FOOD, INT, 17628 }
WoW.fire("UNIT_AURA", "raid1")
WoW.advance(1)
eq(strip(), "135987×1 136000×1 134821×1", "  two drank one")
G.raid1.auras = { FORT, FOOD, INT, 17626 }
WoW.fire("UNIT_AURA", "raid1")
WoW.advance(1)
fp.view:GetScript("OnClick")()
local function hoverOf(name)
    for _, r in ipairs(fp.cards) do
        if r:IsShown() and r.name:GetText():find(name, 1, true) then r:GetScript("OnEnter")(r); return tipText() end
    end
end
check(hoverOf("Aline"):find("Flacon : |T134842:16|t Flacon des Titans", 1, true), "  a member's hover: theirs, its own icon and name: " .. tipText())
check(hoverOf("Bastien"):find("Il manque : Flacon", 1, true) and not tipText():find("|T", 1, true), "    without one: missing, none named")
-- The item names it: the client gives 1293743 (Natural Swiftness) and 1293740
-- the same spell name (Codex on #283).
local named = 0
for aura in pairs(PP.ConsumablesData.FLASKS) do
    local items = 0
    for _, it in pairs(PP.ConsumablesData.ITEMS) do if it[2] == aura then items = items + 1 end end
    if items == 1 and ns.LeadPanel.FLASK_ITEM[aura] then named = named + 1 end
end
eq(named, 8, "    each flask's aura has its one item")
WoW.spells[1293740] = { name = "Flacon de précision naturelle", icon = 463902 }
WoW.spells[1293743] = { name = "Flacon de précision naturelle", icon = 463901 }
WoW.items[274273] = { name = "Flacon de précision naturelle" }
WoW.items[274276] = { name = "Flacon de rapidité naturelle", cold = true }
G.raid1.auras, G.raid3.auras = { FORT, FOOD, INT, 1293740 }, { FORT, FOOD, INT, 1293743 }
WoW.fire("UNIT_AURA", "raid1")
WoW.advance(1)
check(hoverOf("Aline"):find("|T463902:16|t Flacon de précision naturelle", 1, true), "    Natural Accuracy")
local THIRD
for _, r in ipairs(fp.data.rows) do if r.m.unit == "raid3" then THIRD = r.m.name end end
check(hoverOf(THIRD):find("|T463901:16|t nom inconnu", 1, true), "    Natural Swiftness, its name not loaded: never the other's: " .. tipText())
WoW.answerItems()
WoW.advance(0.1)
check(tipText():find("|T463901:16|t Flacon de rapidité naturelle", 1, true), "    loaded: the tooltip still up follows: " .. tipText())
fp.view:GetScript("OnClick")()
S.SetRaidLeadShow("raidLeadFortitude", false)
eq(strip(), "136000×1 134821×1", "choices: Fortitude off")
eq(rawget(ParsePartoutDB, "raidLeadFortitude"), false, "  saved")
S.SetRaidLeadShow("raidLeadFood", false)
S.SetRaidLeadShow("raidLeadFlasks", false)
check(strip() == "" and not fp.prep:IsShown(), "  food and flask too: nothing to prepare")
answer("raid2", "ready")
answer("raid3", "ready")
finish(false)
check(fp.fine:IsShown(), "  the end: all well, with nothing else wanted")
G.raid2.auras = { FORT, FOOD, 17628 }
S.SetRaidLeadShow("raidLeadFood", true)
S.SetRaidLeadShow("raidLeadFlasks", true)
eq(strip(), "136000×1 134821×1", "  back on the result: from its frozen reads, not the raid now")
check(title():find("·", 1, true), "    its hour kept")
fp.close:GetScript("OnClick")()
S.SetRaidLeadShow("raidLeadFortitude", true)
check(not up(), "  closed: a choice doesn't open it")
eq(rawget(ParsePartoutDB, "raidLeadFortitude"), nil, "  back to the default: nothing saved")
eq(rawget(ParsePartoutDB, "raidLeadFlasks"), nil, "    the flask's is on")
S.SetRaidLeadShow("raidLeadFlasks", false)
raid()
start()
cell = fp.cards[1]
local food = fp.buffs[2]
food:GetScript("OnEnter")(food)
eq(lit(), "prep:Bastien", "  a buff's hover: those who lack it lit, in the preparation alone")
check(tipText():find("Nourriture", 1, true) and tipText():find("Bastien Roc", 1, true) and not tipText():find("Colombe", 1, true), "  a buff's hover: who lacks it")
G.raid3.auras = { FORT, INT }
WoW.fire("UNIT_AURA", "raid3")
WoW.advance(1)
check(tipText():find("Colombe Azur", 1, true), "    and follows")
eq(lit(), "prep:Bastien prep:Colombe", "    the lit rows too")
food:GetScript("OnLeave")(food)
eq(lit(), "", "    and out on leaving")
do      -- one short name lacking five buffs: the row as wide as the strip
    local row = { m = { unit = "raid1", label = "Zo", class = "ROGUE" }, kind = "ready", answer = "ready", missing = {} }
    local data = { rows = { row }, counts = { ready = 1 }, attention = {}, prep = { row }, buffs = {}, total = 1 }
    for i, key in ipairs({ "fortitude", "wild", "intellect", "blessing", "food" }) do
        row.missing[i], data.buffs[i] = key, { key = key, rows = { row } }
    end
    fp:Draw(data)
    eq(fp.cards[1]:GetWidth(), 5 * LP.CELL, "one short row: as wide as the strip")
    LP.all = true
    fp:Draw(data)
    local p = { fp.cards[1].icons[5]:GetPoint() }
    check(fp.cards[1]:GetWidth() >= p[2] + 16, "  everyone's: room for its five icons")
    LP.all = false
end
local f = panel()
f.GetLeft, f.GetTop = function() return 120 end, function() return 640 end
f:GetScript("OnDragStart")(f)
f:GetScript("OnDragStop")(f)
eq(PP.db.raidLeadPos.x .. " " .. PP.db.raidLeadPos.y, "120 640", "dragged: its place saved")
start()
local at = { f:GetPoint() }
eq(table.concat({ at[1], at[3], at[4], at[5] }, " "), "TOPLEFT BOTTOMLEFT 120 640", "  and kept at the next check")
f:GetScript("OnDragStart")(f)
f:SetScale(0.5)
f.GetLeft = function() return 400 end
WoW.fire("GROUP_LEFT")
eq(PP.db.raidLeadPos.x, 200, "  gone in the middle of a drag: dropped there, in the screen's units")
check(not f.moving, "    and not held")
start()
f:GetScript("OnMouseUp")(f, "LeftButton")
check(f:IsShown(), "a left click: nothing")
f:GetScript("OnMouseUp")(f, "RightButton")
check(not f:IsShown(), "a right click closes it")
WoW.fire("READY_CHECK_CONFIRM", "raid2", true)
WoW.advance(1)
check(not f:IsShown(), "  for this check")
start()
check(f:IsShown(), "  back at the next one")
S.SetLanguage("en")
eq(title(), "Ready check", "the language changed: redrawn")
S.SetLanguage("fr")
local skins, skinWas = 0, ns.ConsumablesRow.Skin
ns.ConsumablesRow.Skin = function(x) skins = skins + (x == f and 1 or 0); return skinWas(x) end
PP.Theme.Changed()
eq(skins, 1, "  the look too")
ns.ConsumablesRow.Skin = skinWas
WoW.fire("GROUP_LEFT")

start()
PP.Theme.Preview("glass")
f:Draw(f.data)
eq(f.glass.smoke._color[4], 0.95, "the glass: 95% opaque here too")
PP.Theme.Preview(nil)
WoW.fire("GROUP_LEFT")

-- The options and the demo.
PP.Options._test.pages[1].frame:Show()
local box = PP.Options._test.raidLeadPanel
check(box:GetChecked() and box:IsEnabled(), "options: ticked")
S.SetRaidHelpers(false)
check(not box:IsEnabled(), "  the helpers off: greyed")
S.SetRaidHelpers(true)
S.SetRaidLeadShow("raidLeadFlasks", true)
local flaskBox = PP.Options._test.raidLeadFlasks
check(flaskBox:GetChecked() and flaskBox:IsEnabled(), "  what it shows: ticked")
flaskBox:SetChecked(false)
flaskBox:GetScript("OnClick")(flaskBox)
eq(PP.db.raidLeadFlasks, false, "    a click unticks it")
S.SetRaidLeadShow("raidLeadFlasks", true)
S.SetRaidLeadPanel(false)
check(not flaskBox:IsEnabled(), "    the panel off: greyed")
S.SetRaidLeadPanel(true)
enter("none")
SlashCmdList.PARSEPARTOUT("demo appel")
local Demo = ns.LeadDemo
check(Demo.Running(), "demo: opens anywhere")
local _, shown = Demo._test.frame()
check(shown:IsShown(), "  with the real panel")
for _, size in ipairs(Demo.SIZES) do
    for _, scene in ipairs(Demo.SCENES) do
        Demo.state.size, Demo.state.scene = size, scene
        Demo.Refresh()
        eq(#shown.data.rows, size, "  " .. size .. " " .. scene)
        eq(shown.data.total, size, "    the whole raid")
        eq(shown.fine:IsShown(), scene == "fine", "    all well or not")
        eq(shown.data.at ~= nil, scene == "result" or scene == "fine", "    a result or not")
    end
end
local function bottles()
    for _, b in ipairs(shown.data.buffs) do if b.key == "flask" then return #b.rows end end
end
Demo.state.scene = "running"
Demo.Refresh()
check(bottles() and bottles() < 20, "  its flasks: some without")
S.SetRaidLeadShow("raidLeadFlasks", false)
eq(bottles(), nil, "    the leader's choices there too, at once")
S.SetRaidLeadShow("raidLeadFlasks", true)
Demo.state.size, Demo.state.scene = 40, "messy"
Demo.Refresh()
local mess, lacking = shown.data, 0
for _, x in ipairs(mess.prep) do if #x.missing > 0 then lacking = lacking + 1 end end
check(lacking >= 12 and #mess.attention >= 15 and mess.counts.offline == 5 and mess.counts.waiting >= 10 and mess.counts.notready, "  the mess is one: "
    .. lacking .. " unprepared, " .. #mess.attention .. " to see")
Demo.state.size, Demo.state.scene = 20, "running"
Demo.Refresh()
for _, kind in ipairs(ns.Lead.KINDS) do
    if kind ~= "none" and kind ~= "unknown" then check(shown.data.counts[kind], "  the running scene has: " .. kind) end
end
shown.close:GetScript("OnClick")()
check(not Demo.Running() and not shown:IsShown(), "  its cross closes both")
SlashCmdList.PARSEPARTOUT("demo check")
check(Demo.Running(), "  /pp demo check too")
WoW.fire("READY_CHECK", POISON, 35)
check(not Demo.Running() and not shown:IsShown(), "  a real check closes it")
WoW.combat = true
newChat()
SlashCmdList.PARSEPARTOUT("demo appel")
check(not Demo.Running() and #newChat() == 1, "  not in combat")
WoW.combat = false
eq(#WoW.sentChat, said, "nothing said, from start to end")
eq(next(PP.failures), nil, "nothing failed")
done("test_raid_lead")
