-- PartoutProbe, Outils.lua: M13, what the raid tools bar (#206,
-- docs/RAID-HELPERS.md section 8) needs before its PR.
--
--   /fp steps partout outils   in town, your two characters in one raid
--                              group, a hostile mob near: the bar's
--                              secure mark buttons, built as section 8.2
--                              binds them, its visibility driver in and out
--                              of combat, the permission walk (member,
--                              assistant, everyone assistant, a demotion in
--                              combat) and the countdown's two ends
--   /fp partout outils         what this client recorded
--
-- The bar is a probe's own (never the addon's): Skull and Cross as the mark
-- buttons, Effacer, Suivante. It exists only while the procedure runs (its
-- driver registered at the start, removed at the end, both out of combat).
-- Never saved or logged: a name, a GUID or a link. Nothing is said in chat
-- or sent: every mark, ready check and countdown is the owner's own click.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local show = Probe.Show
local function say(msg) Probe:Say("outils: " .. msg) end

local KEEP = 150
local ORDER = { 8, 7, 5, 6 }        -- the plan's order: skull, cross, moon, square
local VISIBILITY = "[@raid1,exists] show; hide"

local function secret(v) return type(issecretvalue) == "function" and issecretvalue(v) or false end

local function db()
    PartoutProbeDB.outils = PartoutProbeDB.outils or {}
    local d = PartoutProbeDB.outils
    d.log = d.log or {}             -- events, clicks and reads, in order
    return d
end

-- Records are counted by their number, never their time: an event and the
-- next step can share a frame. The numbers go on across a /reload.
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

local function since(from, kind)
    local n = 0
    for _, e in ipairs(db().log) do
        if e.n > from and e.kind == kind then n = n + 1 end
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

-- The three permission reads, each plain or secret, never compared when secret.
local function call(name, ...)
    local ok, v = Probe:Try(name, rawget(_G, name), ...)
    if not ok then return "raised" end
    return secret(v) and "secret" or show(v)
end
local function perm(label)
    local p = { leader = call("UnitIsGroupLeader", "player"),
                assistant = call("UnitIsGroupAssistant", "player"),
                everyone = call("IsEveryoneAssistant"),
                raid = call("IsInRaid") }
    log("PERM", string.format("%s: leader %s, assistant %s, everyone %s, raid %s",
        label, p.leader, p.assistant, p.everyone, p.raid), { perm = p, label = label })
    return p
end

local function markShape()
    local ok, v = Probe:Try("GetRaidTargetIndex", rawget(_G, "GetRaidTargetIndex"), "target")
    if not ok then return "raised" end
    if secret(v) then return "secret" end
    return v == nil and "none" or show(v)
end

local function combat()
    return InCombatLockdown() and true or false
end

--------------------------------------------------------------------------------
-- The bar, section 8.2's bindings. Both edges, useOnKeyDown false.
--------------------------------------------------------------------------------

local bar = CreateFrame("Frame", "PartoutProbeOutilsBar", UIParent)
bar:SetSize(4 * 92 + 10, 52)
bar:SetPoint("CENTER", 0, -170)
bar.bg = bar:CreateTexture(nil, "BACKGROUND")
bar.bg:SetAllPoints()
bar.bg:SetColorTexture(0, 0, 0, 0.7)
bar:Hide()

local function button(i, label, icon)
    local b = CreateFrame("Button", nil, bar, "SecureActionButtonTemplate")
    b:SetSize(88, 44)
    b:SetPoint("LEFT", 6 + (i - 1) * 92, 0)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("useOnKeyDown", false)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(24, 24)
    b.icon:SetPoint("TOP", 0, -2)
    if icon then b.icon:SetTexture(icon) end
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.text:SetPoint("BOTTOM", 0, 3)
    b.text:SetText(label)
    b:SetScript("PostClick", function(self, which, down)
        log("CLICK", string.format("%s %s %s, combat %s", label, show(which), down and "down" or "up", tostring(combat())),
            { button = label, which = which, down = down and true or false, combat = combat() })
        if self.after then self.after(which, down) end
    end)
    return b
end

local ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local function markButton(i, label, marker)
    local b = button(i, label, ICON .. marker)
    b:SetAttribute("*type1", "raidtarget")
    b:SetAttribute("action", "set")
    b:SetAttribute("shift-action1", "clear")
    b:SetAttribute("marker", marker)
    return b
end
local skull = markButton(1, "Skull", 8)
local cross = markButton(2, "Cross", 7)

local clear = button(3, "Effacer", nil)
clear.icon:SetColorTexture(0.6, 0.1, 0.1, 0.8)
clear:SetAttribute("type1", "raidtarget")
clear:SetAttribute("action1", "clear")
clear:SetAttribute("type2", "raidtarget")
clear:SetAttribute("action2", "clear-all")

-- Suivante: no type2. Its PostClick advances on a left release out of
-- combat with a target, and a right release resets, out of combat.
local nextB = button(4, "Suivante", ICON .. ORDER[1])
nextB:SetAttribute("type1", "raidtarget")
nextB:SetAttribute("action1", "set")
nextB:SetAttribute("marker", ORDER[1])
local cursor = 1
local function setCursor(i, why)
    cursor = i
    nextB:SetAttribute("marker", ORDER[i])
    nextB.icon:SetTexture(ICON .. ORDER[i])
    local got = nextB:GetAttribute("marker")
    log("CURSOR", string.format("%s: %d, marker now %s", why, i, show(got)), { cursor = i, marker = got })
end
nextB.after = function(which, down)
    if down then return end
    if combat() then
        log("HELD", "in combat: no " .. (which == "RightButton" and "reset" or "advance"))
        return
    end
    if which == "RightButton" then
        setCursor(1, "reset")
    elseif which == "LeftButton" then
        local ok, has = Probe:Try("UnitExists", rawget(_G, "UnitExists"), "target")
        if ok and has and not secret(has) then
            setCursor(math.min(cursor + 1, #ORDER), "advance")
        else
            log("HELD", "no target: no advance")
        end
    end
end

local armed = false
local function arm()
    if combat() then say("in combat: the bar waits"); return false, "in combat" end
    if not armed then
        RegisterStateDriver(bar, "visibility", VISIBILITY)
        armed = true
    end
    setCursor(1, "start")
    return true, "bar armed, " .. VISIBILITY
end
local function disarm()
    if combat() then say("in combat: the bar stays until /reload"); return false end
    if armed then UnregisterStateDriver(bar, "visibility"); armed = false end
    bar:Hide()
    return true
end

--------------------------------------------------------------------------------
-- The events, and the bar's own state at combat's start and end.
--------------------------------------------------------------------------------

local blocked = 0
NS.lib.onBlocked(function(ev, addon, func)
    blocked = blocked + 1
    log("BLOCKED", ev .. " " .. show(addon) .. " " .. show(func))
end)

local function barState(label)
    local a = bar:GetAlpha()
    log("BAR", string.format("%s: shown %s, alpha %s, combat %s", label, tostring(bar:IsShown()),
        show(a), tostring(combat())), { shown = bar:IsShown() and true or false, label = label })
end

local ev = CreateFrame("Frame")
Probe:RegisterEvents(ev, { "RAID_TARGET_UPDATE", "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED",
    "START_PLAYER_COUNTDOWN", "CANCEL_PLAYER_COUNTDOWN", "READY_CHECK", "READY_CHECK_FINISHED",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "UI_ERROR_MESSAGE" })
ev:SetScript("OnEvent", function(_, name, ...)
    if not armed and name ~= "PLAYER_REGEN_ENABLED" then return end
    if name == "RAID_TARGET_UPDATE" then
        log(name, "target's mark " .. markShape())
    elseif name == "START_PLAYER_COUNTDOWN" then
        local _, remaining, total = ...           -- initiatedBy, timeRemaining, totalTime (71542)
        log(name, string.format("total %s, timeRemaining %s%s", show(total), show(remaining),
            secret(remaining) and " (secret)" or ""), { secret = secret(remaining) })
    elseif name == "UI_ERROR_MESSAGE" then
        local kind, text = ...
        log(name, string.format("%s %s", show(kind), show(text)))
    elseif name == "GROUP_ROSTER_UPDATE" or name == "PARTY_LEADER_CHANGED" then
        log(name, nil)
        perm(name)
        barState(name)
    elseif name == "PLAYER_REGEN_DISABLED" then
        log(name, nil)
        if not armed then return end
        -- SetAlpha on the protected bar in combat (section 8.3's dimming), then
        -- the bar read again half a second in: the driver kept it shown?
        local b0 = blocked
        bar:SetAlpha(0.5)
        log("ALPHA", string.format("SetAlpha 0.5 in combat: alpha %s, blocked %d", show(bar:GetAlpha()), blocked - b0),
            { took = bar:GetAlpha() == 0.5, blocked = blocked - b0 })
        C_Timer.After(0.5, function() barState("combat +0.5 s") end)
    elseif name == "PLAYER_REGEN_ENABLED" then
        if not armed then return end
        log(name, nil)
        bar:SetAlpha(1)
        barState("combat ended")
    else
        log(name, nil)
    end
end)

--------------------------------------------------------------------------------
-- The procedure
--------------------------------------------------------------------------------

local t0 = 0          -- the step's first record number
local function start() t0 = current(); return true end
-- A step's own record: what fired since it started, nothing blocked.
local function marks(want)
    return function()
        local n, b = since(t0, "RAID_TARGET_UPDATE"), since(t0, "BLOCKED")
        return n >= want and b == 0, string.format("%d mark updates (want %d), blocked %d, target's mark %s", n, want, b, markShape())
    end
end
local function none()
    local n, b = since(t0, "RAID_TARGET_UPDATE"), since(t0, "BLOCKED")
    return n == 0 and b == 0, string.format("%d mark updates (want 0), blocked %d", n, b)
end
local function tries(label)
    -- The permission walk: whatever happened is the answer, so the step
    -- passes; its detail says what the client did.
    return function()
        local e = lastOf(t0, "UI_ERROR_MESSAGE")
        return true, string.format("%s: %d mark updates, %d ready checks, %d countdowns, blocked %d, client message %s",
            label, since(t0, "RAID_TARGET_UPDATE"), since(t0, "READY_CHECK"), since(t0, "START_PLAYER_COUNTDOWN"),
            since(t0, "BLOCKED"), e and e.detail or "none")
    end
end
-- A Run step completes as its handler returns, before the server answers:
-- its click is the baseline (unless `keep`, the step's own start), and what
-- followed is read by the NEXT step's check, which has no `when`, so it
-- shares that baseline.
local ranAt = 0
local function clickRun(label, fn, arg, keep)
    return function()
        if not keep then t0 = current() end
        ranAt = GetTime()
        local f = C_PartyInfo and C_PartyInfo[fn]
        local ok, r = Probe:Try(label, f, arg)
        log("RUN", string.format("%s: %s, returned %s", label, ok and "ran" or "raised", show(r)))
        return ok, label .. " returned " .. show(r)
    end
end
-- A ready check and a countdown from this click, each with its question,
-- whose check reads what the click brought (`where`: "" or ", still in combat").
local function asks(who, where)
    return {
        { text = who .. where .. ": press Run, a ready check from this click.", button = "Ready check",
          run = clickRun("DoReadyCheck", "DoReadyCheck") },
        { text = who .. ": did a ready check appear (on either client)? Answer it on both clients first.", ask = true,
          check = tries(who .. ", ready check") },
        { text = who .. where .. ": press Run, a 10-second countdown from this click.", button = "Countdown 10",
          run = clickRun("DoCountdown 10", "DoCountdown", 10) },
        { text = who .. ": did a countdown start? (If it did, cancel it on the other client with /countdown 0 before answering.)",
          ask = true, check = tries(who .. ", countdown") },
    }
end
local function walk(who)
    local s = { { when = start, text = who .. ": target any NPC, LEFT-click Skull, then RIGHT-click Effacer (every mark), then press Next.",
                  check = tries(who .. ", marks") } }
    for _, a in ipairs(asks(who, "")) do s[#s + 1] = a end
    return s
end

local steps = {
    title = "Raid tools bar (#206): the secure buttons, permission, the countdown (M13)",
    rev = 4,
    { text = "You need: your OTHER client with PartoutProbe, both characters in ONE RAID group (invite, then convert to raid), THIS character the leader. Just outside a town, away from the guards, out of combat, near a hostile mob that can hit you (Forever has no training dummy): when a step says to, pull it, /stopattack and let it keep you in combat; kill it only when a step says combat can end.\n\nPress Next when you're in the raid." },
    { text = "Showing the probe's bar (Skull, Cross, Effacer, Suivante) below the middle of the screen.", auto = true,
      run = function()
          local ok, d = arm()
          perm("leader")
          return ok, d
      end },
    { text = "Is the bar showing (Skull, Cross, Effacer, Suivante)?", ask = true },
    -- The mark buttons, out of combat.
    { when = start, text = "Target an NPC with NO mark, then LEFT-click Skull. This step ends when a mark changes.",
      event = "RAID_TARGET_UPDATE", check = marks(1) },
    { when = start, text = "Same target, now wearing the skull: LEFT-click Skull again (it should keep it), then press Next.",
      check = none },
    { text = "Is the skull still on your target?", ask = true },
    { when = start, text = "Same target: LEFT-click Cross (another mark on a marked target). This step ends when a mark changes.",
      event = "RAID_TARGET_UPDATE", check = marks(1) },
    { when = start, text = "Same target, now wearing the cross: SHIFT-LEFT-click Skull (it should clear the cross). This step ends when a mark changes.",
      event = "RAID_TARGET_UPDATE", check = marks(1) },
    { text = "Is your target unmarked now?", ask = true },
    { when = start, text = "LEFT-click Skull (your target gets it), then LEFT-click Effacer (it should clear it). Press Next.",
      check = marks(2) },
    { when = start, text = "Mark TWO NPCs: target one, LEFT-click Skull; target another, LEFT-click Cross. Then RIGHT-click Effacer (every mark). Press Next.",
      check = marks(3) },
    { text = "Are both marks gone?", ask = true },
    -- Suivante.
    { when = function() start(); setCursor(1, "step"); return true end,
      text = "Suivante: target an NPC and LEFT-click Suivante; target another, click it again; a third, again. Press Next.",
      check = function()
          local ups, downs = 0, 0
          for _, e in ipairs(db().log) do
              if e.n > t0 and e.kind == "CLICK" and e.button == "Suivante" and e.which == "LeftButton" then
                  if e.down then downs = downs + 1 else ups = ups + 1 end
              end
          end
          local n = since(t0, "RAID_TARGET_UPDATE")
          return ups == 3 and cursor == 4 and n >= 3 and since(t0, "BLOCKED") == 0,
              string.format("PostClick: %d up, %d down; %d mark updates; cursor %d (want 4); marker attribute %s",
                  ups, downs, n, cursor, show(nextB:GetAttribute("marker")))
      end },
    { text = "Did they get skull, cross and moon, in that order? (Then RIGHT-click Effacer to clear them.)", ask = true },
    { when = start, text = "Target an NPC with NO mark and RIGHT-click Suivante (it should reset to skull, and mark nothing). Press Next.",
      check = function()
          local ok, d = none()
          return ok and cursor == 1, d .. ", cursor " .. cursor .. " (want 1)"
      end },
    -- In combat (a hostile mob hitting you).
    { when = start, text = "Pull the mob, /stopattack, and let it hit you. While in combat, with the mob targeted: LEFT-click Skull, then Cross, then Skull again, then LEFT-click Suivante. Watch the bar: it should stay. Press Next while still in combat.",
      check = function()
          local alpha = lastOf(t0, "ALPHA")
          local held = lastOf(t0, "HELD")
          local b = lastOf(t0, "BAR")
          return combat() and since(t0, "BLOCKED") == 0 and held ~= nil and b ~= nil and b.shown,
              string.format("in combat %s, %d mark updates, blocked %d, alpha %s, Suivante %s, bar %s",
                  tostring(combat()), since(t0, "RAID_TARGET_UPDATE"), since(t0, "BLOCKED"),
                  alpha and alpha.detail or "not set", held and held.detail or "advanced", b and b.detail or "not read")
      end },
    { text = "In combat: did the marks change each time (skull, cross, skull), and did Suivante put its skull?", ask = true },
    { text = "Kill the mob (or run from it) and wait for combat to end. This step ends by itself.",
      wait = function() return not combat(), "still in combat" end, timeout = 120 },
    { text = "RIGHT-click Effacer to clear every mark, then press Next." },
    -- The countdown's two ends, as leader.
    { text = "Press Run: a 5-second countdown. Let it FINISH (don't cancel).",
      button = "Countdown 5", run = clickRun("DoCountdown 5", "DoCountdown", 5) },
    -- The click's baseline kept (no `when`): the end is watched for 8 s after
    -- it, and no cancel means something only once a start was recorded.
    { text = "Watching the countdown to its end. This step ends by itself (8 s after the click, or at a cancel event).",
      wait = function()
          local c = since(t0, "CANCEL_PLAYER_COUNTDOWN")
          if c > 0 or GetTime() >= ranAt + 8 then return true, "cancels " .. c end
          return false, "counting down"
      end, timeout = 30,
      check = function()
          local s, c = since(t0, "START_PLAYER_COUNTDOWN"), since(t0, "CANCEL_PLAYER_COUNTDOWN")
          return s >= 1, string.format("starts %d (want 1), cancels %d (a natural end firing CANCEL_PLAYER_COUNTDOWN?)", s, c)
      end },
    -- The permission walk: the other character leads. Only the current
    -- leader can promote (Blizzard's UnitPopup), so this client hands it over.
    { when = start, text = "On THIS client: right-click your OTHER character (its portrait or raid frame), Promote to Leader (this one becomes a plain member). Press Next once it's done.",
      check = function()
          local p = perm("member")
          return p.leader == "false", string.format("leader %s, assistant %s; events: %d roster, %d leader changes",
              p.leader, p.assistant, since(t0, "GROUP_ROSTER_UPDATE"), since(t0, "PARTY_LEADER_CHANGED"))
      end },
}
for _, s in ipairs(walk("As a plain member")) do steps[#steps + 1] = s end
local more = {
    { when = start, text = "On your OTHER client: right-click this character's portrait, Promote to Assistant. Press Next once it's done.",
      check = function()
          local p = perm("assistant")
          return true, string.format("assistant %s; events: %d roster, %d leader changes",
              p.assistant, since(t0, "GROUP_ROSTER_UPDATE"), since(t0, "PARTY_LEADER_CHANGED"))
      end },
}
for _, s in ipairs(more) do steps[#steps + 1] = s end
for _, s in ipairs(walk("As assistant")) do steps[#steps + 1] = s end
local rest = {
    -- The step's start is the baseline (`keep`): the other client's start
    -- comes before this click.
    { when = start, text = "On your OTHER client: type /countdown 10. On THIS client, as soon as it shows, press Run (cancel it from here).",
      button = "Cancel", run = clickRun("DoCountdown 0", "DoCountdown", 0, true) },
    { text = "Did the other client's countdown stop?", ask = true,
      check = function()
          return true, string.format("starts %d, cancels %d, blocked %d", since(t0, "START_PLAYER_COUNTDOWN"),
              since(t0, "CANCEL_PLAYER_COUNTDOWN"), since(t0, "BLOCKED"))
      end },
    { when = start, text = "On your OTHER client: demote this character (portrait, Demote), then open the Raid tab and tick « Make Everyone Assistant » (Tout le monde est assistant). Press Next.",
      check = function()
          local p = perm("everyone")
          return true, string.format("assistant %s, everyone %s; events: %d roster, %d leader changes",
              p.assistant, p.everyone, since(t0, "GROUP_ROSTER_UPDATE"), since(t0, "PARTY_LEADER_CHANGED"))
      end },
}
for _, s in ipairs(rest) do steps[#steps + 1] = s end
for _, s in ipairs(walk("Everyone assistant")) do steps[#steps + 1] = s end
-- Demoted in combat: a mark set (SetRaidTarget) and clear-all
-- (RemoveRaidTargets, another protected call), each its own step, with a
-- known mark left on the mob so a refused clear-all shows.
local function rightClicks(button)
    local n = 0
    for _, e in ipairs(db().log) do
        if e.n > t0 and e.kind == "CLICK" and e.button == button and e.which == "RightButton" and not e.down then n = n + 1 end
    end
    return n
end
local demoted = {
    { when = start, text = "On your OTHER client: untick « Make Everyone Assistant », and promote this character to assistant again. On THIS client: target a hostile mob and LEFT-click Cross (leave the cross on it). Pull it (/stopattack, let it hit you) and, IN COMBAT, have the other client demote this character. Press Next once demoted, still in combat.",
      check = function()
          local p = perm("demoted in combat")
          return true, string.format("in combat %s, assistant %s, leader %s; target's mark %s",
              tostring(combat()), p.assistant, p.leader, markShape())
      end },
    { when = start, text = "Still in combat, demoted: target the mob and LEFT-click Skull. Press Next.",
      check = tries("demoted in combat, set") },
    { when = start, text = "Still in combat, demoted: RIGHT-click Effacer (clear every mark). Press Next.",
      check = function()
          local _, d = tries("demoted in combat, clear-all")()
          local n = rightClicks("Effacer")
          return n >= 1, string.format("%s; Effacer right releases %d (want 1), in combat %s, target's mark %s",
              d, n, tostring(combat()), markShape())
      end },
    { text = "Is a mark still on the mob (the clear-all refused)?", ask = true },
}
for _, s in ipairs(demoted) do steps[#steps + 1] = s end
for _, s in ipairs(asks("Demoted in combat", ", still in combat")) do steps[#steps + 1] = s end
local tail = {
    { text = "Kill the mob (or run from it) and wait for combat to end. This step ends by itself.",
      wait = function() return not combat(), "still in combat" end, timeout = 120 },
    -- The driver: removed from the raid in combat, then invited back.
    { when = start, text = "Pull a mob again (/stopattack, let it hit you). IN COMBAT, have your OTHER client remove this character from the raid (portrait, Remove from Group). Press Next while still in combat.",
      check = function()
          local b = lastOf(t0, "BAR")
          return combat() and not bar:IsShown(), string.format("in combat %s, bar shown %s (last read: %s)",
              tostring(combat()), tostring(bar:IsShown()), b and b.detail or "none")
      end },
    { text = "Kill the mob (or run from it) and wait for combat to end. This step ends by itself.",
      wait = function() return not combat(), "still in combat" end, timeout = 120 },
    { when = start, text = "Have your OTHER client invite this character back and convert the group to a raid. Press Next once you're in the raid.",
      check = function()
          return bar:IsShown(), "bar shown " .. tostring(bar:IsShown())
      end },
    -- Taken away as the panel leaves this step, never on a Back to the step
    -- before (an early Next there must not lose the bar); a /reload does too.
    { text = "Done. /reload to save (the probe's bar goes with it).", reload = true,
      leave = function(outcome) if outcome ~= "back" then disarm() end end },
}
for _, s in ipairs(tail) do steps[#steps + 1] = s end
Probe:Steps("outils", steps)

local function report()
    local d = db()
    say(string.format("%d records", #d.log))
    for _, e in ipairs(d.log) do
        if e.kind ~= "CLICK" then say(string.format("#%d %s %s", e.n, e.kind, e.detail or "")) end
    end
end
Probe:Command("outils", function() report() end, "what this client recorded for the raid tools bar (#206)")

NS._test = NS._test or {}
NS._test.outils = { db = db, bar = bar, skull = skull, cross = cross, clear = clear, nextB = nextB,
                    arm = arm, disarm = disarm, perm = perm, cursor = function() return cursor end,
                    report = report, events = ev, VISIBILITY = VISIBILITY }
