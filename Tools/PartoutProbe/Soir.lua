-- PartoutProbe, Soir.lua: the raid night (#194, docs/RAID-HELPERS.md
-- section 5, raidsoir): only what no sibling measured.
--
--   /fp steps partout raidsoir   a raid night, your other account in the
--                                raid: a ready check (M2, M3, M5), a boss
--                                (M5 and M11 in combat, M8, M9, M10), its
--                                loot (M12)
--   /fp partout soir on | off    arm or disarm this client's watcher (the
--                                OTHER client types "on"; the procedure arms
--                                this one); a /reload disarms
--   /fp partout soir             what this client recorded
--
-- Armed, the watcher records the ready checks, the encounters, the deaths
-- and resurrections, the loot window and the restriction states, reads the
-- raid's members by token (raidN, never a name or a GUID: shapes and
-- counts only), and at 10 s into each encounter sends ONE test message on
-- RAID (the test prefix), which the other armed client records. Never
-- GUILD or a channel, never chat, never a link saved.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local show = Probe.Show
local function say(msg) Probe:Say("soir: " .. msg) end

local PREFIX = "ParsePartoutT"
local KEEP = 200
local AURAS = 40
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
local function since(from, kind)
    for _, e in ipairs(db().log) do
        if e.n > from and e.kind == kind then return e end
    end
    return nil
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
local function inCombat()
    return InCombatLockdown() and true or false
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
    local roles, ptype, pmax, alpha, set, ready = {}, {}, {}, {}, {}, {}
    for _, unit in ipairs(members()) do
        bump(roles, val(call("UnitGroupRolesAssigned", unit)))
        bump(ptype, val(call("UnitPowerType", unit)))
        bump(pmax, shapeOf(call("UnitPowerMax", unit)))
        local p = alphaPath(unit)
        bump(alpha, p.alpha)
        bump(set, p.set)
        bump(ready, val(call("GetReadyCheckStatus", unit)))
    end
    snap.roles, snap.powerType, snap.powerMax, snap.alpha, snap.setAlpha, snap.ready = roles, ptype, pmax, alpha, set, ready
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
    while #list > 30 do table.remove(list, 1) end
    local parts = {}
    for _, w in ipairs(s.walks) do parts[#parts + 1] = describeWalk(w) end
    log("SNAP", string.format("%s: combat %s, auras secret %s; %s", label, tostring(s.combat),
        s.aurasSecretValue == nil and s.aurasSecret or tostring(s.aurasSecretValue), table.concat(parts, "; ")))
    return s
end

--------------------------------------------------------------------------------
-- The watcher
--------------------------------------------------------------------------------

local armed = false
local sent = 0
local encounter = 0           -- the current encounter's activation number
local deadWas = {}            -- [unit] = dead, for the transitions (M9)

-- RAID echoes to its sender (NodeRadar, 70790), and both clients send: each
-- message carries this session's random tag, so a receipt is told "self" or
-- "peer" here and only that word is saved, never the tag or a sender.
local TAG = tostring(math.random(100000, 999999))
local function sendRaid(id)
    sent = sent + 1
    local text = string.format("RS boss %s %d %s", show(id), sent, TAG)
    local ok, res = Probe:Try("SendAddonMessage RAID", lib("C_ChatInfo", "SendAddonMessage"), PREFIX, text, "RAID")
    log("SENT", string.format("RS boss %s %d, combat %s, ok %s, result %s", show(id), sent, tostring(inCombat()), tostring(ok), show(res)),
        { sentOK = ok and not secret(res) and res == SUCCESS })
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
        local _, timeLeft = ...                          -- the initiator's name is never kept
        log(name, "timeLeft " .. show(timeLeft) .. ", combat " .. tostring(inCombat()))
        snapshot("ready check")
    elseif name == "READY_CHECK_CONFIRM" then
        local unit, isReady = ...
        log(name, string.format("unit %s, ready %s", secret(unit) and "secret" or (type(unit) == "string" and unit:match("^%a+") or show(unit)),
            secret(isReady) and "secret" or show(isReady)))
    elseif name == "READY_CHECK_FINISHED" then
        log(name, nil)
        snapshot("ready check finished")
    elseif name == "ENCOUNTER_START" then
        local id, bossName, difficulty, size = ...
        encounter = encounter + 1
        local mine = encounter
        log(name, string.format("%s %s, difficulty %s, size %s, combat %s", show(id), show(bossName), show(difficulty),
            show(size), tostring(inCombat())), { encounterID = id })
        C_Timer.After(5, function() if armed and encounter == mine then snapshot("encounter +5 s") end end)
        C_Timer.After(10, function() if armed and encounter == mine then sendRaid(id) end end)
    elseif name == "ENCOUNTER_END" then
        local id, bossName, difficulty, size, success = ...
        encounter = encounter + 1
        log(name, string.format("%s %s, success %s, combat %s", show(id), show(bossName), show(success), tostring(inCombat())))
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
        local id, n, tag = text:match("^RS boss (%S+) (%d+) (%d+)$")
        if id then
            local r = { id = id, n = tonumber(n), channel = show(channel), combat = inCombat(), at = time(),
                        from = tag == TAG and "self" or "peer" }
            local list = db().received
            list[#list + 1] = r
            while #list > 50 do table.remove(list, 1) end
            log("RECEIVED", string.format("boss %s #%s from %s on %s, combat %s", id, n, r.from, r.channel, tostring(r.combat)))
        end
    else
        log(name, nil)
    end
end)

-- M9's poll: once a second while armed and in combat.
local poll = CreateFrame("Frame")
local acc = 0
poll:SetScript("OnUpdate", function(_, elapsed)
    if not armed then return end
    acc = acc + elapsed
    if acc < 1 then return end
    acc = 0
    if inCombat() then pollDead() else for k in pairs(deadWas) do deadWas[k] = nil end end
end)

local function arm(on)
    armed = on and true or false
    log("ARMED", tostring(armed))
    return true, "watcher " .. (armed and "armed" or "disarmed")
end

local function report()
    local d = db()
    say(string.format("%d records, %d snapshots, %d messages received, %d healer reads", #d.log, #d.snaps, #d.received, #d.healers))
    for _, e in ipairs(d.log) do say(string.format("#%d %s %s", e.n, e.kind, e.detail or "")) end
end
Probe:Command("soir", function(args)
    args = type(args) == "string" and args:lower() or ""
    if args == "on" then arm(true)
    elseif args == "off" then arm(false)
    else report() end
end, "the raid night (#194): on, off, or what this client recorded")

--------------------------------------------------------------------------------
-- The procedure: each step waits for a raid moment.
--------------------------------------------------------------------------------

local n0 = 0
local function start() n0 = current(); if not armed then arm(true) end; return true end
-- The pull's own record: the end's wait counts from it, so an end during
-- the Read steps isn't lost and an earlier fight's never counts. Armed again
-- after a /reload without moving that baseline.
local pullN
local function rearm() if not armed then arm(true) end; return true end
local function waitFor(kind, missing)
    return function()
        local e = since(n0, kind)
        if e then return true, e.detail end
        return false, missing
    end
end

Probe:Steps("raidsoir", {
    title = "Raid helpers (#194): a raid night (M2, M3, M5, M8 to M12)",
    rev = 3,
    { when = start, text = "For a raid night. Your OTHER account in the raid with PartoutProbe: on it type /fp partout soir on (after any /reload too). This client's watcher is armed.\n\nPress Next." },
    { text = "Out of combat: target one of the raid's HEALERS (a raider you know heals tonight) and press Read healer (M5: a known healer's role, class, power and the curve's alpha path).",
      button = "Read healer", run = function() return healer("out of combat") end },
    { when = start, text = "Before a boss, out of combat: a ready check (yours, or the raid lead's). This step ends when it finishes (M2, M3, M5).",
      wait = waitFor("READY_CHECK_FINISHED", "no ready check finished yet"), timeout = 3600 },
    { when = start, text = "Pull the boss. This step ends when the encounter starts (M10).",
      wait = function()
          local e = since(n0, "ENCOUNTER_START")
          if e then pullN = e.n; return true, e.detail end
          return false, "no ENCOUNTER_START yet"
      end, timeout = 3600 },
    { text = "In the fight: target the boss and press Read (M5 and M11 in combat; a paladin's Judgement of Wisdom on it, if your raid has one).",
      button = "Read", run = function()
          local s = snapshot("read in combat")
          return true, string.format("combat %s, %d auras walks", tostring(s.combat), #s.walks)
      end },
    { text = "Still in the fight: target the same healer and press Read healer (M5 in combat).",
      button = "Read healer", run = function() return healer("in combat") end },
    { when = rearm, text = "This step ends when the encounter ends, a kill or a wipe (M10).",
      wait = function()
          local e = since(pullN or n0, "ENCOUNTER_END")
          if e then return true, e.detail end
          return false, "no ENCOUNTER_END yet"
      end, timeout = 3600 },
    { when = start, text = "If you can: open the boss's loot (or press Skip). This step ends when the loot window opens (M12).",
      wait = waitFor("LOOT_OPENED", "no loot opened yet"), timeout = 600 },
    { text = "In that fight, did a raid member die and get a battle resurrection?", ask = true },
    { text = "Done. The watcher stays armed for the night: every ready check, boss and loot is recorded. At the end type /fp partout soir on BOTH clients to see what each recorded, then /reload both to save.", reload = true },
})

NS._test = NS._test or {}
NS._test.soir = { db = db, arm = arm, since = since, current = current, snapshot = snapshot, walk = walk, members = members, other = other,
                  report = report, pollDead = pollDead, events = ev, poll = poll, JOW = JOW,
                  healer = healer, alphaPath = alphaPath, tag = function() return TAG end,
                  armed = function() return armed end }
