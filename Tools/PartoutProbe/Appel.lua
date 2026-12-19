-- PartoutProbe, Appel.lua: M16, what the ready check's report in raid chat
-- (#205) needs measured before it's planned.
--
--   /fp steps partout appel   in a party with your other character, this one
--                             the leader: the probe's « Appel » reads every
--                             member's auras, posts three test lines in PARTY
--                             (RAID once converted) inside the click, one more
--                             a second later, one from READY_CHECK (a check
--                             started elsewhere would post from there) and one
--                             at the check's end, then starts a ready check;
--                             near, then far, then in a raid
--   /fp partout appel         what this client recorded
--
-- Its chat lines are the probe's test text in the owner's own group, never
-- GUILD or a channel. Never saved or logged: a name, a GUID or a message's
-- text; a member is "player" or "other", an aura its spell id and icon.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local show = Probe.Show
local function say(msg) Probe:Say("appel: " .. msg) end

local KEEP = 150
local AURAS = 40
local TAG = "[PartoutProbe] appel"
-- The food icons Method Raid Tools looks for (behaviour only): the Well Fed
-- buff's, and two others it lists. Which one Forever uses is measured here.
local FOOD_ICONS = { [136000] = true, [132805] = true, [133950] = true }

local function secret(v) return type(issecretvalue) == "function" and issecretvalue(v) or false end
local function combat() return InCombatLockdown() and true or false end
local function lib(ns, name) local t = rawget(_G, ns); return type(t) == "table" and t[name] or nil end

local function db()
    PartoutProbeDB.appel = PartoutProbeDB.appel or {}
    local d = PartoutProbeDB.appel
    d.log = d.log or {}
    return d
end

local seq
local function current()
    if not seq then local l = db().log; seq = l[#l] and l[#l].n or 0 end
    return seq
end
local function log(kind, detail, extra)
    seq = current() + 1
    local e = { n = seq, t = GetTime(), kind = kind, detail = detail }
    if extra then for k, v in pairs(extra) do e[k] = v end end
    local l = db().log
    l[#l + 1] = e
    while #l > KEEP do table.remove(l, 1) end
    say(kind .. " " .. (detail or ""))
    return e
end
local function since(from, kind, field, value)
    local n = 0
    for _, e in ipairs(db().log) do
        if e.n > from and e.kind == kind and (field == nil or e[field] == value) then n = n + 1 end
    end
    return n
end
local function lastOf(from, kind)
    local l = db().log
    for i = #l, 1, -1 do
        if l[i].n <= from then break end
        if l[i].kind == kind then return l[i] end
    end
    return nil
end

-- A read's shape: "absent", "raised", "secret", or the value shown.
local function read(fn, label, ...)
    if type(fn) ~= "function" then return "absent" end
    local ok, v = Probe:Try(label, fn, ...)
    if not ok then return "raised" end
    return secret(v) and "secret" or show(v)
end
local function global(name, ...) return read(rawget(_G, name), name, ...) end

--------------------------------------------------------------------------------
-- The readings at the click
--------------------------------------------------------------------------------

-- The other member's unit: party1, or in a raid the raidN that isn't us.
local function other()
    local okR, inRaid = pcall(IsInRaid)
    if okR and inRaid == true then
        for i = 1, 40 do
            local unit = "raid" .. i
            local ok, isMe = pcall(UnitIsUnit, unit, "player")
            local okE, exists = pcall(UnitExists, unit)
            if ok and okE and exists == true and isMe == false then return unit end
        end
        return nil
    end
    local ok, exists = pcall(UnitExists, "party1")
    return (ok and exists == true) and "party1" or nil
end

-- One unit's helpful auras by index: counts, and each plain one's spell id
-- and icon (ids only). Food: an aura with a food icon.
local function walk(unit)
    local get = lib("C_UnitAuras", "GetAuraDataByIndex")
    local w = { plain = 0, secret = 0, raised = false, ids = {}, food = nil, secretId = 0 }
    if type(get) ~= "function" then w.raised = true; return w end
    for i = 1, AURAS do
        local ok, a = Probe:Try("GetAuraDataByIndex " .. unit, get, unit, i, "HELPFUL")
        if not ok then w.raised = true; break end
        if a == nil then break end
        if secret(a) then
            w.secret = w.secret + 1
        else
            w.plain = w.plain + 1
            local id, icon = a.spellId, a.icon
            if secret(id) then
                w.secretId = w.secretId + 1
            else
                local entry = tostring(id) .. ":" .. (secret(icon) and "secret" or tostring(icon))
                w.ids[#w.ids + 1] = entry
                if not secret(icon) and FOOD_ICONS[icon] then w.food = entry end
            end
        end
    end
    return w
end

-- What the report needs of a member, by shape: its name, class, subgroup,
-- whether it's visible, in range and online; then its auras.
local function member(unit, who)
    local m = { who = who, unit = unit }
    m.name = read(UnitName, "UnitName", unit) ~= "secret" and "plain" or "secret"
    m.class = read(function(u) local _, c = UnitClass(u); return c end, "UnitClass", unit)
    m.visible = global("UnitIsVisible", unit)
    m.connected = global("UnitIsConnected", unit)
    m.inRange = read(function(u) return (UnitInRange(u)) end, "UnitInRange", unit)
    local w = walk(unit)
    m.plain, m.secret, m.raised, m.secretId, m.food = w.plain, w.secret, w.raised, w.secretId, w.food
    m.ids = table.concat(w.ids, " ")
    return m
end
local function describe(m)
    return string.format("%s %s: name %s, class %s, visible %s, connected %s, in range %s; auras %d plain, %d secret%s%s, food %s",
        m.who, m.unit, m.name, m.class, m.visible, m.connected, m.inRange, m.plain, m.secret,
        m.raised and ", raised" or "", m.secretId > 0 and (", " .. m.secretId .. " secret ids") or "",
        m.food or "none")
end

--------------------------------------------------------------------------------
-- The chat lines: inside the click, a second later, at the check's end
--------------------------------------------------------------------------------

local function channel()
    local ok, inRaid = pcall(IsInRaid)
    return (ok and inRaid == true) and "RAID" or "PARTY"
end
local sendChat = lib("C_ChatInfo", "SendChatMessage") or rawget(_G, "SendChatMessage")
local function post(label, how)
    local ch = channel()
    local lock = read(lib("C_ChatInfo", "InChatMessagingLockdown"), "InChatMessagingLockdown")
    local ok, err = pcall(sendChat, TAG .. " " .. label, ch)
    log("SENT", string.format("%s (%s) on %s: %s, lockdown %s", label, how, ch, ok and "no error" or show(err), lock),
        { label = label, how = how, channel = ch, ok = ok, lockdown = lock })
    return ok
end

local pendingEnd, pendingStart = false, false
local ab = CreateFrame("Button", "PartoutProbeAppelButton", UIParent, "UIPanelButtonTemplate")
local panel = CreateFrame("Frame", "PartoutProbeAppelPanel", UIParent)
panel:SetSize(140, 52)
panel:SetPoint("CENTER", 0, -170)
panel.bg = panel:CreateTexture(nil, "BACKGROUND")
panel.bg:SetAllPoints()
panel.bg:SetColorTexture(0, 0, 0, 0.7)
panel:Hide()
ab:SetParent(panel)
ab:SetSize(120, 32)
ab:SetPoint("CENTER")
ab:SetText("Appel")

local function click()
    local s = { combat = combat(), inRaid = global("IsInRaid"), channel = channel(),
                aurasSecret = read(lib("C_Secrets", "ShouldAurasBeSecret"), "ShouldAurasBeSecret"),
                lockdown = read(lib("C_ChatInfo", "InChatMessagingLockdown"), "InChatMessagingLockdown") }
    log("CLICK", string.format("combat %s, in raid %s, auras secret %s, chat lockdown %s", tostring(s.combat),
        s.inRaid, s.aurasSecret, s.lockdown), s)
    local o = other()
    for _, m in ipairs({ member("player", "player"), o and member(o, "other") or nil }) do
        log("MEMBER", describe(m), m)
    end
    if not o then log("MEMBER", "other: none in the group", { who = "other", missing = true }) end
    -- Three lines inside the click, the report's own path.
    for i = 1, 3 do post(i .. "/3", "click") end
    -- One a second later, from a timer: the queued lines' path.
    C_Timer.After(1, function() post("late", "timer") end)
    -- One at the ready check's end, from its event: the event path.
    pendingEnd, pendingStart = true, true
    local okR = pcall(C_PartyInfo.DoReadyCheck)
    log("READY", "DoReadyCheck " .. (okR and "called" or "raised"))
end
ab:SetScript("OnClick", click)

-- What arrives: our own lines echo to us on the channel. The text may be
-- secret in an instance: counted, never read then.
local heard = CreateFrame("Frame")
local CHAT = { "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER" }
local armed = false
heard:SetScript("OnEvent", function(_, ev, text)
    if not armed then return end
    if secret(text) then log("HEARD", ev .. ": a secret text", { event = ev, secretText = true }) return end
    if type(text) ~= "string" or not text:find(TAG, 1, true) then return end
    local label = text:sub(#TAG + 2)
    log("HEARD", ev .. " " .. label, { event = ev, label = label })
end)

local ev = CreateFrame("Frame")
Probe:RegisterEvents(ev, { "READY_CHECK", "READY_CHECK_FINISHED", "UI_ERROR_MESSAGE" })
ev:SetScript("OnEvent", function(_, name, ...)
    if not armed then return end
    if name == "READY_CHECK" then
        local initiator, timeout = ...
        local mine = read(UnitIsUnit, "UnitIsUnit", "player", initiator or "")
        log(name, string.format("initiator %s, is me %s, timeout %s", secret(initiator) and "secret" or
            (type(initiator) == "string" and "a name" or show(initiator)), mine, show(timeout)), { mine = mine })
        if pendingStart then
            pendingStart = false
            post("start", "event")
        end
    elseif name == "READY_CHECK_FINISHED" then
        log(name, nil)
        if pendingEnd then
            pendingEnd = false
            post("end", "event")
        end
    else
        local kind, text = ...
        log(name, string.format("%s %s", show(kind), show(text)))
    end
end)

local blocked = 0
NS.lib.onBlocked(function(e, addon, func)
    if not armed then return end
    blocked = blocked + 1
    log("BLOCKED", e .. " " .. show(addon) .. " " .. show(func))
end)

local function arm()
    if combat() then return false, "in combat" end
    panel:Show()
    armed = true
    Probe:RegisterEvents(heard, CHAT)
    log("START", string.format("in group %s, in raid %s, leader %s, chat API %s", global("IsInGroup"),
        global("IsInRaid"), global("UnitIsGroupLeader", "player"),
        lib("C_ChatInfo", "SendChatMessage") and "C_ChatInfo" or "global"))
    return true, "the panel shown"
end
local function disarm()
    panel:Hide()
    armed = false
    pendingEnd, pendingStart = false, false
    for _, e in ipairs(CHAT) do heard:UnregisterEvent(e) end
    return true
end

--------------------------------------------------------------------------------
-- The procedure
--------------------------------------------------------------------------------

local t0 = 0
local function start() t0 = current(); return true end
-- Since the step started: the click's lines sent and heard back, the late
-- and end lines, and the other member's reading.
local function tally()
    local sent, heard3 = 0, 0
    for _, e in ipairs(db().log) do
        if e.n > t0 and e.kind == "SENT" and e.how == "click" and e.ok then sent = sent + 1 end
        if e.n > t0 and e.kind == "HEARD" and e.label and e.label:find("/3$") then heard3 = heard3 + 1 end
    end
    local function heardOf(label)
        for _, e in ipairs(db().log) do if e.n > t0 and e.kind == "HEARD" and e.label == label then return true end end
        return false
    end
    local o
    for _, e in ipairs(db().log) do if e.n > t0 and e.kind == "MEMBER" and e.who == "other" then o = e end end
    return { sent = sent, heard = heard3, late = heardOf("late"), started = heardOf("start"), finished = heardOf("end"), other = o,
             secretTexts = since(t0, "HEARD", "secretText", true), blocked = since(t0, "BLOCKED"),
             click = lastOf(t0, "CLICK") }
end
local function summary(t)
    return string.format("click lines sent %d, heard %d; late heard %s, start heard %s, end heard %s; secret texts %d, blocked %d; other: %s",
        t.sent, t.heard, tostring(t.late), tostring(t.started), tostring(t.finished), t.secretTexts, t.blocked,
        t.other and (t.other.missing and "none" or describe(t.other)) or "none")
end
-- A click since the step started, and what the step needs of it.
local function clicked(need)
    return function()
        local t = tally()
        local ok = t.click ~= nil and (need == nil or need(t))
        return ok, summary(t)
    end
end

local steps = {
    title = "Ready-check report (#205): chat lines from a click, auras near and far (M16)",
    rev = 1,
    { text = "You need: your OTHER client in a PARTY with this character, THIS one the leader, both side by side, out of an instance, out of combat. The other client should NOT be Well Fed for now. Keep its chat in view: some steps ask what it saw.\n\nThe probe posts short test lines in PARTY (later RAID), starting \"[PartoutProbe] appel\".\n\nPress Next when you're grouped." },
    { text = "Showing the probe's « Appel » button below the middle of the screen.", auto = true, run = arm },
    { text = "Is the « Appel » button showing?", ask = true },
    { when = start, text = "Click « Appel ». A ready check starts: on the OTHER client click Ready. Wait until the check is over (both answered), then press Next.",
      check = clicked(function(t) return t.sent == 3 end) },
    { text = "On the OTHER client's chat: how many \"[PartoutProbe] appel\" lines came? Yes if you saw all six (1/3, 2/3, 3/3, start, late, end); otherwise No, and write which ones in the Note box.", ask = true },
    { text = "Now on the OTHER client: eat any food until it's Well Fed. If this character has a group buff (Fortitude, Intellect, Mark of the Wild...), cast it on the other one too. Press Next when it's done." },
    { when = start, text = "Click « Appel » again, Ready on the other client, wait for the end. Press Next.",
      check = clicked(function(t) return t.other ~= nil and not t.other.missing end) },
    { text = "Was the other client Well Fed at that click (its buff bar shows it)?", ask = true },
    { text = "Move the OTHER client far away: at least 200 yards, or into the next zone (keep it in the party). Press Next when it's there." },
    { when = start, text = "Click « Appel » again, Ready on the other client, wait for the end. Press Next.",
      check = clicked(function(t) return t.other ~= nil and not t.other.missing end) },
    { text = "Convert the party to a RAID (the party frame's menu, or /raid via Convert to Raid). Bring the other client back if you like. Press Next when it's a raid." },
    { when = start, text = "Click « Appel » again, Ready on the other client, wait for the end. Press Next.",
      check = clicked(function(t) return t.sent == 3 and t.click.channel == "RAID" end) },
    { text = "On the OTHER client: did the RAID lines come (1/3, 2/3, 3/3, start, late, end)? Write any missing in the Note box.", ask = true },
    { text = "Done. You can convert back to a party. /reload to save (the button goes with it).", reload = true,
      leave = function(outcome) if outcome ~= "back" then disarm() end end },
}
-- Stopped early (Stop, another procedure): the button goes.
for _, step in ipairs(steps) do
    local own = step.leave
    step.leave = function(outcome)
        if own then own(outcome) end
        if outcome == "stopped" and armed then disarm() end
    end
end
Probe:Steps("appel", steps)

local function report()
    local d = db()
    say(string.format("%d records", #d.log))
    for _, e in ipairs(d.log) do say(string.format("#%d %s %s", e.n, e.kind, e.detail or "")) end
end
Probe:Command("appel", function() report() end, "what this client recorded for the ready-check report (#205)")

NS._test = NS._test or {}
NS._test.appel = { db = db, panel = panel, button = ab, arm = arm, disarm = disarm, click = click,
                   walk = walk, member = member, report = report, TAG = TAG }
