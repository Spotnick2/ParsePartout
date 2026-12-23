-- PartoutProbe, Soir.lua: the raid night (#194, docs/RAID-HELPERS.md
-- section 5, raidsoir): only what no sibling measured.
--
-- Passive: nothing to run during the night. Zoning into a RAID instance
-- (never a dungeon) unarmed opens the one-step procedure raidsoir: press
-- Arm (Skip: not tonight). Both clients ask. The night's truth (kills,
-- wipes, deaths, battle resurrections, who healed) comes afterwards from its
-- Warcraft Logs report, never from a question here.
--
--   /fp steps partout raidsoir   the same prompt, by hand (arms only in a raid)
--   /fp partout soir on | off    arm or disarm this client's watcher; a
--                                /reload disarms, a dungeon or battleground
--                                too (a trip out to repair doesn't)
--   /fp partout soir healer      a healer you target, read whole (optional)
--   /fp partout soir             what this client recorded
--
-- Armed, the watcher records the ready checks, the encounters (a snapshot 5 s
-- in, then every 30 s until the end), the deaths and resurrections, the loot
-- window and the restriction states, reads the raid's members by token
-- (raidN, never a name or a GUID: shapes, classes and counts only), and at
-- 10 s into each encounter sends ONE test message on RAID (the test prefix),
-- and one more 5 s after its end (a kill or a wipe: does it get through
-- between pulls?), which the other armed client records. Never GUILD or a channel, never chat,
-- never a link saved. Each encounter's end also keeps its list of boss units
-- (#256): their NPC ids, names and health left, when they read plainly.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local show = Probe.Show
local function say(msg) Probe:Say("soir: " .. msg) end

local PREFIX = "ParsePartoutT"
local KEEP = 300
local SNAPS = 80              -- a night: ready checks, then each boss every 30 s
local EVERY = 30              -- seconds between an encounter's snapshots
local AURAS = 40
local ENDS = 40               -- encounter ends kept, apart from the log (it rolls over in a night)
local AFTER = 5               -- seconds after an encounter's end for its message
local SENDS = 80              -- sends kept, apart from the log too (and twice as many receipts: echoes)
local CHECKS = 80             -- ready checks' starts and ends kept, apart from the log too
local UNITS = 10              -- boss units read at an encounter's end
-- Judgement of Wisdom, every id the client's SpellName names so at 71542.
local JOW = { [20186] = true, [20268] = true, [20352] = true, [20353] = true,
              [20354] = true, [20355] = true, [25757] = true, [25758] = true }
local SUCCESS = (Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.Success) or 0

local function secret(v) return type(issecretvalue) == "function" and issecretvalue(v) or false end
local function shapeOf(ok, v)
    if not ok then return "raised" end
    if secret(v) then return "secret" end
    if v == nil then return "nil" end
    return type(v)
end

local function db()
    PartoutProbeDB.soir = PartoutProbeDB.soir or {}
    local d = PartoutProbeDB.soir
    d.log = d.log or {}
    d.snaps = d.snaps or {}
    d.received = d.received or {}
    d.healers = d.healers or {}
    d.ends = d.ends or {}
    d.sends = d.sends or {}
    d.checks = d.checks or {}
    return d
end

local seq
local function current()
    if not seq then local l = db().log; seq = l[#l] and l[#l].n or 0 end
    return seq
end
local function log(kind, detail, extra)
    seq = current() + 1
    local e = { n = seq, at = time(), kind = kind, detail = detail }
    if extra then for k, v in pairs(extra) do e[k] = v end end
    local l = db().log
    l[#l + 1] = e
    while #l > KEEP do table.remove(l, 1) end
    say(kind .. " " .. (detail or ""))
    return e
end

local function inCombat()
    return InCombatLockdown() and true or false
end

-- A ready check's start or end (M2b): what cut a check short, and in which
-- order a second check's events come. `at` is GetTime(), for the order's gaps.
local function check(what, v)
    local l = db().checks
    l[#l + 1] = { what = what, at = GetTime(), value = secret(v) and "secret" or show(v), combat = inCombat() }
    while #l > CHECKS do table.remove(l, 1) end
end

local function call(name, ...)
    local fn = rawget(_G, name)
    return Probe:Try(name, fn, ...)
end
-- A namespace the client may not have: read raw, so a missing one is Try's
-- "missing function", never a strict-global error.
local function lib(ns, name)
    local t = rawget(_G, ns)
    return type(t) == "table" and t[name] or nil
end
-- Where this client is: "raid", "party", ..., or "world" (outside, or unread).
local function zoneKind()
    local ok, inside, kind = call("IsInInstance")
    if not ok or secret(inside) or secret(kind) or not inside then return "world" end
    return type(kind) == "string" and kind or "world"
end

--------------------------------------------------------------------------------
-- The raid's members, by token
--------------------------------------------------------------------------------

local function members()
    local out = {}
    local _, n = call("GetNumGroupMembers")
    if secret(n) or type(n) ~= "number" then return out end
    for i = 1, math.min(n, 40) do
        local unit = "raid" .. i
        local ok, exists = call("UnitExists", unit)
        if ok and exists and not secret(exists) then out[#out + 1] = unit end
    end
    return out
end
local function other()
    for _, unit in ipairs(members()) do
        local ok, me = call("UnitIsUnit", unit, "player")
        if ok and not secret(me) and not me then return unit end
    end
    return nil
end

local function bump(t, k) t[k] = (t[k] or 0) + 1 end
-- A read as a count key: raised, secret, or the plain value as text.
local function val(ok, v)
    if not ok then return "raised" end
    if secret(v) then return "secret" end
    return tostring(v)
end

-- M5: the porting guide's alpha path (70009, GlassUnitFrames on its own
-- units): a colour curve, alpha 0 at fraction 0 and 1 just above, into
-- UnitPowerPercent; the result's GetRGBA alpha handed straight to SetAlpha
-- on a texture of ours. Never compared: only its shape and whether it took.
local curve
local function colorCurve()
    if curve ~= nil then return curve or nil end
    local make, color = lib("C_CurveUtil", "CreateColorCurve"), rawget(_G, "CreateColor")
    local ok, c = Probe:Try("CreateColorCurve", make)
    if ok and c and color then
        Probe:Try("AddPoint 0", c.AddPoint, c, 0, color(1, 1, 1, 0))
        Probe:Try("AddPoint 0.01", c.AddPoint, c, 0.01, color(1, 1, 1, 1))
        curve = c
    else
        curve = false
    end
    return curve or nil
end
local sink = CreateFrame("Frame"):CreateTexture()
-- One unit through the path: the colour's shape, the alpha's, and SetAlpha's.
local function alphaPath(unit)
    local c = colorCurve()
    if not c then return { color = "no curve", alpha = "no curve", set = "no curve" } end
    local okP, col = call("UnitPowerPercent", unit, nil, false, c)
    local r = { color = shapeOf(okP, col) }
    -- Secrecy first: a secret result is never compared or indexed (either
    -- would throw, and a caught touch still lands in the client's taint log).
    if not okP then r.alpha, r.set = "none", "none"; return r end
    if secret(col) then r.alpha, r.set = "colour secret", "none"; return r end
    if col == nil then r.alpha, r.set = "none", "none"; return r end
    local okA, _, _, _, a = Probe:Try("GetRGBA", function() return col:GetRGBA() end)
    r.alpha = shapeOf(okA, a)
    if not okA then r.set = "none"; return r end
    local okS = Probe:Try("SetAlpha", sink.SetAlpha, sink, a)
    r.set = okS and "took" or "raised"
    r.after = shapeOf(Probe:Try("GetAlpha", sink.GetAlpha, sink))
    return r
end
local function readMembers(snap)
    local roles, ptype, pmax, alpha, set, ready, byClass = {}, {}, {}, {}, {}, {}, {}
    for _, unit in ipairs(members()) do
        bump(roles, val(call("UnitGroupRolesAssigned", unit)))
        local pt = val(call("UnitPowerType", unit))
        bump(ptype, pt)
        bump(pmax, shapeOf(call("UnitPowerMax", unit)))
        local p = alphaPath(unit)
        bump(alpha, p.alpha)
        bump(set, p.set)
        bump(ready, val(call("GetReadyCheckStatus", unit)))
        -- The class (its file token), the power type and the path together:
        -- the night's log then says which of the mana classes healed.
        local okC, _, class = call("UnitClass", unit)
        bump(byClass, string.format("%s power %s alpha %s set %s", val(okC, class), pt, p.alpha, p.set))
    end
    snap.roles, snap.powerType, snap.powerMax, snap.alpha, snap.setAlpha, snap.ready = roles, ptype, pmax, alpha, set, ready
    snap.byClass = byClass
end

-- M5's other half: a healer the owner picked (their target), read whole, so
-- one known healer's role, class, power and alpha path stay together. The
-- unit is "target": no name, no GUID, no raid index saved.
local function healer(label)
    local h = { label = label, combat = inCombat(), at = time() }
    local okE, exists = call("UnitExists", "target")
    if not okE or secret(exists) or not exists then
        log("HEALER", label .. ": no target")
        return false, "no target"
    end
    local okR, inRaid = call("UnitInRaid", "target")
    h.inRaid = (not okR) and "raised" or (secret(inRaid) and "secret" or tostring(inRaid ~= nil))
    h.role = val(call("UnitGroupRolesAssigned", "target"))
    local okC, _, class = call("UnitClass", "target")
    h.class = val(okC, class)
    h.powerType = val(call("UnitPowerType", "target"))
    h.powerMax = shapeOf(call("UnitPowerMax", "target"))
    local p = alphaPath("target")
    h.color, h.alpha, h.set, h.after = p.color, p.alpha, p.set, p.after
    local list = db().healers
    list[#list + 1] = h
    while #list > 10 do table.remove(list, 1) end
    local d = string.format("%s: in raid %s, role %s, class %s, power %s, max %s; curve colour %s, alpha %s, SetAlpha %s, then %s, combat %s",
        label, h.inRaid, h.role, h.class, h.powerType, h.powerMax, h.color, h.alpha, h.set, tostring(h.after), tostring(h.combat))
    log("HEALER", d)
    return true, d
end

-- M3, M11: one unit's auras by index. JoW: identified, or why not.
local function walk(unit, filter)
    local get = lib("C_UnitAuras", "GetAuraDataByIndex")
    local w = { unit = unit, filter = filter, plain = 0, secret = 0, raised = false, jow = false, jowSecret = 0 }
    for i = 1, AURAS do
        local ok, a = Probe:Try("GetAuraDataByIndex " .. unit, get, unit, i, filter)
        if not ok then w.raised = true; break end
        if a == nil then break end
        if secret(a) then
            w.secret = w.secret + 1
        else
            w.plain = w.plain + 1
            local id = a.spellId
            if secret(id) then
                w.jowSecret = w.jowSecret + 1
            elseif JOW[id] then
                w.jow = true
            end
        end
    end
    return w
end
local function describeWalk(w)
    return string.format("%s %s: %d plain, %d secret%s%s%s", w.unit, w.filter, w.plain, w.secret,
        w.raised and ", raised" or "", w.jow and ", JoW identified" or "",
        w.jowSecret > 0 and (", " .. w.jowSecret .. " with a secret id") or "")
end

local function snapshot(label)
    local s = { label = label, at = time(), combat = inCombat() }
    local okS, flag = Probe:Try("ShouldAurasBeSecret", lib("C_Secrets", "ShouldAurasBeSecret"))
    s.aurasSecret = shapeOf(okS, flag)
    if okS and type(flag) == "boolean" and not secret(flag) then s.aurasSecretValue = flag end
    readMembers(s)
    s.walks = { walk("player", "HELPFUL") }
    local o = other()
    if o then s.walks[#s.walks + 1] = walk(o, "HELPFUL") end
    for _, unit in ipairs({ "boss1", "target" }) do
        local ok, exists = call("UnitExists", unit)
        if ok and exists and not secret(exists) then s.walks[#s.walks + 1] = walk(unit, "HARMFUL") end
    end
    -- M4 again: the main hand's temporary enchant.
    s.enchant = shapeOf(Probe:Try("GetTemporaryEnchantmentInfo", lib("C_PaperDollInfo", "GetTemporaryEnchantmentInfo"), 16))
    local list = db().snaps
    list[#list + 1] = s
    while #list > SNAPS do table.remove(list, 1) end
    local parts = {}
    for _, w in ipairs(s.walks) do parts[#parts + 1] = describeWalk(w) end
    log("SNAP", string.format("%s: combat %s, auras secret %s; %s", label, tostring(s.combat),
        s.aurasSecretValue == nil and s.aurasSecret or tostring(s.aurasSecretValue), table.concat(parts, "; ")))
    return s
end

--------------------------------------------------------------------------------
-- #256: ENCOUNTER_END's sixth argument, encounterUnitStatus. The 71542
-- documentation: the encounter's boss units, each a creatureID, a
-- creatureName and a remainingHealthPercent. Every step is guarded and its
-- shape kept (absent, nil, secret, raised, the type), a value only when plain.
--------------------------------------------------------------------------------

local FIELDS = { "creatureID", "creatureName", "remainingHealthPercent" }

-- The keys a table really has, when the documented ones aren't there.
local function keysOf(t)
    local out = {}
    local ok = Probe:Try("encounterUnitStatus keys", function()
        for k in pairs(t) do
            out[#out + 1] = secret(k) and "secret" or tostring(k)
            if #out >= UNITS then break end
        end
    end)
    if not ok then out[#out + 1] = "raised" end
    table.sort(out)
    return table.concat(out, " ")
end

local function readUnit(list, i)
    local ok, e = Probe:Try("encounterUnitStatus[" .. i .. "]", function() return list[i] end)
    local u = { shape = shapeOf(ok, e) }
    if u.shape ~= "table" then return u end
    u.shapes = {}
    local found = false
    for _, f in ipairs(FIELDS) do
        local okF, v = Probe:Try("encounterUnitStatus[" .. i .. "]." .. f, function() return e[f] end)
        local s = shapeOf(okF, v)
        u.shapes[f] = s
        if s ~= "nil" then found = true end
        if s == "number" or s == "string" then u[f] = v end
    end
    if not found then u.keys = keysOf(e) end
    return u
end

local function readStatus(argc, list)
    local r = { argc = argc, shape = argc < 6 and "absent" or shapeOf(true, list) }
    if r.shape ~= "table" then return r end
    r.holdsSecret = val(call("issecrettable", list))
    r.count = val(Probe:Try("#encounterUnitStatus", function() return #list end))
    r.units = {}
    for i = 1, UNITS do
        local u = readUnit(list, i)
        if u.shape == "nil" then break end
        r.units[i] = u
        if u.shape == "raised" then break end
    end
    if #r.units == 0 then r.keys = keysOf(list) end
    return r
end

local function describeEnd(r)
    local parts = {}
    for _, u in ipairs(r.units or {}) do
        local f = {}
        for _, k in ipairs(FIELDS) do
            f[#f + 1] = k .. " " .. (u[k] ~= nil and tostring(u[k]) or (u.shapes and u.shapes[k] or u.shape))
        end
        parts[#parts + 1] = table.concat(f, ", ") .. (u.keys and (", keys " .. u.keys) or "")
    end
    return string.format("%s, success %s, combat %s: %d arguments, the units %s%s%s%s", r.encounter, r.success, tostring(r.combat),
        r.argc, r.shape, r.count and (", " .. r.count .. " listed, holds a secret " .. r.holdsSecret) or "",
        r.keys and (", keys " .. r.keys) or "", #parts > 0 and ("; " .. table.concat(parts, "; ")) or "")
end

local function encounterUnits(...)
    local id, _, _, _, success, list = ...
    local r = readStatus(select("#", ...), list)
    r.encounter, r.success, r.combat, r.at = val(true, id), val(true, success), inCombat(), time()
    local ends = db().ends
    ends[#ends + 1] = r
    while #ends > ENDS do table.remove(ends, 1) end
    log("UNITS", describeEnd(r))
end

--------------------------------------------------------------------------------
-- The watcher
--------------------------------------------------------------------------------

local armed = false
local sent = 0
local encounter = 0           -- the current encounter's activation number
local fightAt, lastSnapAt     -- GetTime() at the encounter's start, at its last snapshot
local deadWas = {}            -- [unit] = dead, for the transitions (M9)

-- RAID echoes to its sender (NodeRadar, 70790), and both clients send: each
-- message carries this session's random tag, so a receipt is told "self" or
-- "peer" here and only that word is saved, never the tag or a sender.
local TAG = tostring(math.random(100000, 999999))
-- `when`: boss (10 s in), kill or wipe (AFTER s after the end), or end (a
-- result that is neither). The lockdown is read just before, never obeyed:
-- what the send answers is the question. `where`: the watcher stays armed in
-- the open world, and a player can release and zone out before the send or the
-- receipt, so only "raid" on both sides answers M8b (Codex on #257).
local function sendRaid(when, id)
    sent = sent + 1
    local text = string.format("RS %s %s %d %s", when, show(id), sent, TAG)
    local lock = val(Probe:Try("InChatMessagingLockdown", lib("C_ChatInfo", "InChatMessagingLockdown")))
    local ok, res = Probe:Try("SendAddonMessage RAID", lib("C_ChatInfo", "SendAddonMessage"), PREFIX, text, "RAID")
    local sends = db().sends
    sends[#sends + 1] = { when = when, id = show(id), n = sent, result = val(ok, res), lockdown = lock, where = zoneKind(), combat = inCombat(), at = time() }
    while #sends > SENDS do table.remove(sends, 1) end
    log("SENT", string.format("RS %s %s %d, in %s, combat %s, lockdown %s, ok %s, result %s", when, show(id), sent, zoneKind(), tostring(inCombat()), lock,
        tostring(ok), show(res)), { sentOK = ok and not secret(res) and res == SUCCESS })
end

local function pollDead()
    for _, unit in ipairs(members()) do
        local ok, dead = call("UnitIsDeadOrGhost", unit)
        local now = (not ok) and "raised" or (secret(dead) and "secret" or (dead and "dead" or "alive"))
        if deadWas[unit] and deadWas[unit] ~= now then
            log("DEATH", string.format("a member %s -> %s, combat %s", deadWas[unit], now, tostring(inCombat())))
        end
        deadWas[unit] = now
    end
end

local EVENTS = { "READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED", "ENCOUNTER_START", "ENCOUNTER_END",
                 "BOSS_KILL", "UNIT_DIED", "INCOMING_RESURRECT_CHANGED", "RESURRECT_REQUEST",
                 "ADDON_RESTRICTION_STATE_CHANGED", "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED", "CHAT_MSG_ADDON",
                 "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }
local ev = CreateFrame("Frame")
Probe:RegisterEvents(ev, EVENTS)

local function loot(label)
    local _, n = call("GetNumLootItems")
    local slots = {}
    if not secret(n) and type(n) == "number" then
        for i = 1, math.min(n, 20) do
            local link = shapeOf(call("GetLootSlotLink", i))
            local okS, guid = call("GetLootSourceInfo", i)
            local src = shapeOf(okS, guid)
            if okS and type(guid) == "string" and not secret(guid) then src = guid:match("^(%a+)%-") or "string" end
            slots[#slots + 1] = "link " .. link .. "/source " .. src
        end
    end
    local okM, method = Probe:Try("GetLootMethod", lib("C_PartyInfo", "GetLootMethod"))
    log(label, string.format("%s items, loot method %s: %s", secret(n) and "secret" or show(n),
        okM and (secret(method) and "secret" or show(method)) or "raised", table.concat(slots, "; ")))
end

ev:SetScript("OnEvent", function(_, name, ...)
    if not armed then return end
    if name == "READY_CHECK" then
        local who, timeLeft = ...                        -- the initiator's name is never kept, its shape is
        check("start", timeLeft)
        check("initiator", shapeOf(true, who))
        log(name, "timeLeft " .. show(timeLeft) .. ", combat " .. tostring(inCombat()))
        snapshot("ready check")
    elseif name == "READY_CHECK_CONFIRM" then
        local unit, isReady = ...
        log(name, string.format("unit %s, ready %s", secret(unit) and "secret" or (type(unit) == "string" and unit:match("^%a+") or show(unit)),
            secret(isReady) and "secret" or show(isReady)))
    elseif name == "READY_CHECK_FINISHED" then
        local preempted = ...
        check("end", preempted)
        log(name, "preempted " .. (secret(preempted) and "secret" or show(preempted)))
        snapshot("ready check finished")
    elseif name == "ENCOUNTER_START" then
        local id, bossName, difficulty, size = ...
        encounter = encounter + 1
        local mine = encounter
        log(name, string.format("%s %s, difficulty %s, size %s, combat %s", show(id), show(bossName), show(difficulty),
            show(size), tostring(inCombat())), { encounterID = id })
        fightAt, lastSnapAt = GetTime(), GetTime()
        C_Timer.After(5, function() if armed and encounter == mine then snapshot("encounter +5 s") end end)
        C_Timer.After(10, function() if armed and encounter == mine then sendRaid("boss", id) end end)
    elseif name == "ENCOUNTER_END" then
        local id, bossName, difficulty, size, success = ...
        encounter = encounter + 1
        local mine = encounter
        fightAt, lastSnapAt = nil, nil
        log(name, string.format("%s %s, success %s, combat %s", show(id), show(bossName), show(success), tostring(inCombat())))
        encounterUnits(...)
        local when = "end"
        if not secret(success) then when = success == 1 and "kill" or success == 0 and "wipe" or "end" end
        -- A new pull or a disarm within AFTER s cancels it.
        C_Timer.After(AFTER, function() if armed and encounter == mine then sendRaid(when, id) end end)
    elseif name == "UNIT_DIED" then
        local guid = ...
        local kind = secret(guid) and "secret" or (type(guid) == "string" and guid:match("^(%a+)%-") or show(guid))
        if kind ~= "Creature" and kind ~= "Vehicle" then log(name, "a " .. kind .. " GUID") end
    elseif name == "INCOMING_RESURRECT_CHANGED" then
        local unit = ...
        local okH, has = call("UnitHasIncomingResurrection", unit)
        log(name, string.format("unit %s, incoming %s", secret(unit) and "secret" or show(unit),
            okH and (secret(has) and "secret" or show(has)) or "raised"))
    elseif name == "RESURRECT_REQUEST" then
        log(name, "from a " .. (secret((...)) and "secret" or "plain") .. " name")
    elseif name == "ADDON_RESTRICTION_STATE_CHANGED" then
        local kind, state = ...
        log(name, string.format("type %s, state %s, combat %s", show(kind), show(state), tostring(inCombat())))
    elseif name == "LOOT_READY" or name == "LOOT_OPENED" then
        loot(name)
    elseif name == "CHAT_MSG_ADDON" then
        local prefix, text, channel = ...
        if secret(prefix) or prefix ~= PREFIX then return end
        if secret(text) or type(text) ~= "string" then
            log("RECEIVED", "a secret text on " .. show(channel))
            return
        end
        local when, id, n, tag = text:match("^RS (%a+) (%S+) (%d+) (%d+)$")
        if id then
            local r = { when = when, id = id, n = tonumber(n), channel = show(channel), where = zoneKind(), combat = inCombat(), at = time(),
                        from = tag == TAG and "self" or "peer" }
            local list = db().received
            list[#list + 1] = r
            while #list > 2 * SENDS do table.remove(list, 1) end
            log("RECEIVED", string.format("%s %s #%s from %s on %s, in %s, combat %s", when, id, n, r.from, r.channel, r.where, tostring(r.combat)))
        end
    else
        log(name, nil)
    end
end)

-- Once a second while armed: M9's poll in combat, and an encounter's
-- snapshot every EVERY seconds until its end (the Read the night needs,
-- without anyone pressing it).
local poll = CreateFrame("Frame")
local acc = 0
poll:SetScript("OnUpdate", function(_, elapsed)
    if not armed then return end
    acc = acc + elapsed
    if acc < 1 then return end
    acc = 0
    if inCombat() then pollDead() else for k in pairs(deadWas) do deadWas[k] = nil end end
    if fightAt and GetTime() - lastSnapAt >= EVERY then
        lastSnapAt = GetTime()
        snapshot(string.format("encounter +%d s", math.floor(GetTime() - fightAt + 0.5)))
    end
end)

local function arm(on)
    armed = on and true or false
    -- A disarm ends the encounter it was in: its END may pass unseen, so
    -- neither its timers (the activation number) nor its 30 s snapshots
    -- carry over to a later arm.
    if not armed then encounter = encounter + 1; fightAt, lastSnapAt = nil, nil end
    log("ARMED", tostring(armed))
    return true, "watcher " .. (armed and "armed" or "disarmed")
end

local function report()
    local d = db()
    say(string.format("%d records, %d snapshots, %d messages received, %d healer reads, %d encounter ends, %d sends", #d.log, #d.snaps, #d.received, #d.healers, #d.ends, #d.sends))
    for _, e in ipairs(d.log) do say(string.format("#%d %s %s", e.n, e.kind, e.detail or "")) end
    for _, c in ipairs(d.checks) do say(string.format("check %s %s at %.1f, combat %s", c.what, c.value, c.at, tostring(c.combat))) end
    for _, r in ipairs(d.ends) do say("end " .. describeEnd(r)) end
    for _, s in ipairs(d.sends) do
        say(string.format("sent %s %s #%d: result %s, in %s, lockdown %s, combat %s", s.when, s.id, s.n, s.result, s.where, s.lockdown, tostring(s.combat)))
    end
    for _, r in ipairs(d.received) do
        say(string.format("received %s %s #%d from %s, in %s, combat %s", r.when or "boss", r.id, r.n, r.from, r.where or "?", tostring(r.combat)))
    end
end
Probe:Command("soir", function(args)
    args = type(args) == "string" and args:lower() or ""
    if args == "on" then arm(true)
    elseif args == "off" then arm(false)
    elseif args == "healer" then healer("command, combat " .. tostring(inCombat()))
    else report() end
end, "the raid night (#194): on, off, healer (your target), or what this client recorded")

--------------------------------------------------------------------------------
-- The prompt: a raid instance entered unarmed asks, once per entry. A
-- dungeon or a battleground disarms (the open world doesn't: a trip out to
-- repair keeps the night's watcher).
--------------------------------------------------------------------------------

-- Another procedure running (outils in town, say) is never interrupted:
-- ForeverProbe's saved state, read only.
local function otherProcedure()
    local fp = rawget(_G, "ForeverProbeDB")
    local active = type(fp) == "table" and type(fp.steps) == "table" and fp.steps.active
    return active and active ~= "PartoutProbe/raidsoir"
end
local entry = 0
local function entered()
    entry = entry + 1
    local mine = entry
    local kind = zoneKind()
    if kind ~= "raid" then
        if armed and kind ~= "world" then arm(false) end
        return
    end
    -- After the loading screen: asked only if this is still the newest entry,
    -- still in the raid, unarmed, and the panel is free.
    C_Timer.After(3, function()
        if entry ~= mine or armed or zoneKind() ~= "raid" then return end
        if otherProcedure() then
            say("a raid instance: /fp partout soir on to arm (another procedure is running)")
            return
        end
        Probe:StartSteps("raidsoir")
    end)
end
local zone = CreateFrame("Frame")
Probe:RegisterEvents(zone, { "PLAYER_ENTERING_WORLD" })
zone:SetScript("OnEvent", function() entered() end)

Probe:Steps("raidsoir", {
    title = "Raid helpers (#194): the raid night's watcher (M2, M3, M5, M8 to M12, #256)",
    rev = 6,
    { text = "A raid instance. Arm the raid night's watcher? It records the ready checks, the bosses, deaths and the loot by shape, by itself, until a /reload.\n\nYour other client asks too: arm it there as well. Skip: not tonight.\n\nAt the end of the night: /reload both clients.",
      button = "Arm", run = function()
          -- Pressed after leaving the raid (a dungeon since the prompt opened):
          -- never armed there.
          if zoneKind() ~= "raid" then return false, "not in a raid instance: not armed" end
          return arm(true)
      end },
})

NS._test = NS._test or {}
NS._test.soir = { db = db, arm = arm, current = current, snapshot = snapshot, zoneKind = zoneKind, walk = walk, members = members, other = other,
                  report = report, pollDead = pollDead, events = ev, poll = poll, JOW = JOW,
                  healer = healer, alphaPath = alphaPath, tag = function() return TAG end,
                  armed = function() return armed end }
