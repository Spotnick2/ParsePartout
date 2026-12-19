-- PartoutProbe, Signaux.lua: M14, a ping without a target (#236), what the
-- raid tools bar's pings (#234) need before « Sans cible : cliquer un
-- endroit » is built.
--
--   /fp steps partout signaux   in a group with your other character, near a
--                               hostile mob: the probe's « Ping here » arms a
--                               full-screen secure layer whose next click runs
--                               /ping [@cursor] (Blizzard: "pass through all
--                               UI ... only targetting the environment"), a
--                               right click cancels; the same with a mouseover
--                               first; « On me », /ping on the player; all of
--                               it in combat; the client's cooldown
--   /fp partout signaux         what this client recorded
--
-- The layer and its buttons are the probe's own (never the addon's), shown
-- only while the procedure runs. Never saved or logged: a name, a GUID or a
-- link. Nothing is said in chat: every ping is the owner's own click.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local show = Probe.Show
local function say(msg) Probe:Say("signaux: " .. msg) end

local KEEP = 150
-- The overlay's two macros: the spot under the cursor, or the unit under it
-- first. 1 is Attack in the client's own numbering (pingNameToTypeTable).
local CURSOR = "/ping [@cursor] 1"
local MOUSEOVER = "/ping [@mouseover,exists] 1; [@cursor] 1"
local SELF = "/ping [@target,exists][@player] 3"

local function secret(v) return type(issecretvalue) == "function" and issecretvalue(v) or false end
local function combat() return InCombatLockdown() and true or false end

local function db()
    PartoutProbeDB.signaux = PartoutProbeDB.signaux or {}
    local d = PartoutProbeDB.signaux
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

local function read(name, ...)
    local fn = rawget(_G, name)
    if type(fn) ~= "function" then return "absent" end
    local ok, v = Probe:Try(name, fn, ...)
    if not ok then return "raised" end
    return secret(v) and "secret" or show(v)
end
-- The ping cooldown, read once per sample (Codex on #237): the table
-- (PingCooldownInfo), or "absent" / "raised".
local function cooldownRead()
    local f = C_Ping and C_Ping.GetCooldownInfo
    if type(f) ~= "function" then return "absent" end
    local ok, info = Probe:Try("C_Ping.GetCooldownInfo", f)
    if not ok then return "raised" end
    return info
end
-- Each field shown.
local function cooldownText(info)
    if info == "absent" or info == "raised" then return info end
    if type(info) ~= "table" then return show(info) end
    local parts = {}
    for k, v in pairs(info) do parts[#parts + 1] = tostring(k) .. "=" .. (secret(v) and "secret" or show(v)) end
    table.sort(parts)
    return "{" .. table.concat(parts, ", ") .. "}"
end
local function cooldown() return cooldownText(cooldownRead()) end
-- The cooldown's window in ms, when one is open (endTimeMs > startTimeMs,
-- both plain numbers), else nil (Codex on #237: run #873 had one).
local function window(info)
    if type(info) ~= "table" then return nil end
    local s, e = info.startTimeMs, info.endTimeMs
    if secret(s) or secret(e) or type(s) ~= "number" or type(e) ~= "number" or e <= s then return nil end
    return e - s
end
local function enabled()
    local f = C_Ping and C_Ping.IsPingSystemEnabled
    if type(f) ~= "function" then return "absent" end
    local ok, v = Probe:Try("C_Ping.IsPingSystemEnabled", f)
    return ok and show(v) or "raised"
end

--------------------------------------------------------------------------------
-- The layer: a full-screen secure action button, hidden, shown by « Ping
-- here »'s wrapped click (a restricted snippet: in combat too), hidden by
-- its own wrapped click after the action, or instead of it on a right click.
--------------------------------------------------------------------------------

local header = CreateFrame("Frame", "PartoutProbeSignauxHeader", UIParent, "SecureHandlerBaseTemplate")

local overlay = CreateFrame("Button", "PartoutProbeSignauxLayer", UIParent, "SecureActionButtonTemplate")
overlay:SetAllPoints(UIParent)
overlay:SetFrameStrata("FULLSCREEN_DIALOG")
overlay:RegisterForClicks("LeftButtonUp", "RightButtonUp")
-- On the release: the only edge registered (the client acts on the press by
-- default, ActionButtonUseKeyDown, and would never fire here).
overlay:SetAttribute("useOnKeyDown", false)
overlay:SetAttribute("*type1", "macro")
overlay:SetAttribute("*macrotext1", CURSOR)
overlay.tint = overlay:CreateTexture(nil, "BACKGROUND")
overlay.tint:SetAllPoints()
overlay.tint:SetColorTexture(0.91, 0.69, 0.23, 0.08)
overlay.text = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
overlay.text:SetPoint("TOP", 0, -120)
overlay.text:SetText("Click where to ping. Right-click: cancel.")
overlay:Hide()
SecureHandlerWrapScript(overlay, "OnClick", header,
    -- The post-body runs only when the pre-body returns a message
    -- (SecureHandlers.lua, Wrapped_Click): "hide".
    [[ if button == "RightButton" then self:Hide() return false end return nil, "hide" ]],
    [[ self:Hide() ]])
-- What the click finds, read before the secure action (an insecure script
-- on the protected frame: it only reads).
-- The left click being made: its LAYER record's sequence, for its sample.
local attempt
overlay:SetScript("PreClick", function(_, which)
    log("LAYER", string.format("%s: mouseover %s, target %s, combat %s, macro %s", show(which),
        read("UnitExists", "mouseover"), read("UnitExists", "target"), tostring(combat()),
        show(overlay:GetAttribute("*macrotext1"))),
        { which = which, mouseover = read("UnitExists", "mouseover"), target = read("UnitExists", "target"),
          combat = combat() })
    attempt = which == "LeftButton" and current() or nil
end)
-- One sample per left click (a right click cancels: no ping), tied to its
-- attempt, so a late one is never another's (Codex on #237).
overlay:SetScript("PostClick", function(_, which)
    local origin = attempt
    attempt = nil
    if which ~= "LeftButton" or not origin then return end
    C_Timer.After(0.2, function()
        local info = cooldownRead()
        log("COOLDOWN", cooldownText(info), { origin = origin, window = window(info) })
    end)
end)
overlay:HookScript("OnShow", function() log("SHOWN", "layer, combat " .. tostring(combat()), { combat = combat() }) end)
overlay:HookScript("OnHide", function() log("HIDDEN", "layer, combat " .. tostring(combat())) end)

local panel = CreateFrame("Frame", "PartoutProbeSignauxPanel", UIParent)
panel:SetSize(2 * 112 + 10, 52)
panel:SetPoint("CENTER", 0, -170)
panel.bg = panel:CreateTexture(nil, "BACKGROUND")
panel.bg:SetAllPoints()
panel.bg:SetColorTexture(0, 0, 0, 0.7)
panel:Hide()

local function button(i, label)
    local b = CreateFrame("Button", nil, panel, "SecureActionButtonTemplate")
    b:SetSize(108, 44)
    b:SetPoint("LEFT", 6 + (i - 1) * 112, 0)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("useOnKeyDown", false)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.text:SetPoint("CENTER")
    b.text:SetText(label)
    b:SetScript("PostClick", function(_, which, down)
        if down then return end
        log("CLICK", string.format("%s %s, combat %s", label, show(which), tostring(combat())),
            { button = label, combat = combat() })
    end)
    return b
end

-- « Ping here »: no action of its own, its wrapped click shows the layer.
local here = button(1, "Ping here")
SecureHandlerSetFrameRef(here, "layer", overlay)
SecureHandlerWrapScript(here, "OnClick", header, [[
    if down or button ~= "LeftButton" then return false end
    self:GetFrameRef("layer"):Show()
]])

-- « On me »: the target, else the player.
local me = button(2, "On me")
me:SetAttribute("*type1", "macro")
me:SetAttribute("*macrotext1", SELF)

local function setMacro(text)
    if combat() then return false, "in combat" end
    overlay:SetAttribute("*macrotext1", text)
    local got = overlay:GetAttribute("*macrotext1")
    log("MACRO", show(got), { macro = got })
    return got == text, "layer macro " .. show(got)
end

local armed = false
local function arm()
    if combat() then return false, "in combat" end
    panel:Show()
    armed = true
    log("START", string.format("ping system enabled %s, in group %s, in raid %s, cooldown %s", enabled(),
        read("IsInGroup"), read("IsInRaid"), cooldown()))
    return setMacro(CURSOR)
end
local function disarm()
    if combat() then say("in combat: the panel stays until /reload"); return false end
    overlay:Hide()
    panel:Hide()
    armed = false
    return true
end

local blocked = 0
NS.lib.onBlocked(function(ev, addon, func)
    blocked = blocked + 1
    log("BLOCKED", ev .. " " .. show(addon) .. " " .. show(func))
end)

local ev = CreateFrame("Frame")
Probe:RegisterEvents(ev, { "UI_ERROR_MESSAGE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" })
ev:SetScript("OnEvent", function(_, name, ...)
    if not armed then return end
    if name == "UI_ERROR_MESSAGE" then
        local kind, text = ...
        log(name, string.format("%s %s", show(kind), show(text)))
    else
        log(name, nil)
    end
end)

--------------------------------------------------------------------------------
-- The procedure
--------------------------------------------------------------------------------

local t0 = 0
local function start() t0 = current(); return true end
-- A layer click since the step started: `which`, and the layer hidden after.
local function layered(which, extra)
    return function()
        local n = since(t0, "LAYER", "which", which)
        local e = lastOf(t0, "LAYER")
        local err = lastOf(t0, "UI_ERROR_MESSAGE")
        local ok = n >= 1 and not overlay:IsShown() and since(t0, "BLOCKED") == 0
        return ok, string.format("%d %s clicks on the layer, layer hidden %s, blocked %d, last %s, client message %s%s",
            n, which, tostring(not overlay:IsShown()), since(t0, "BLOCKED"), e and e.detail or "none",
            err and err.detail or "none", extra and extra() or "")
    end
end

local steps = {
    title = "Raid tools bar (#236): a ping without a target, through a click layer (M14)",
    rev = 2,
    { text = "You need: your OTHER client in a GROUP with this character (a party is enough), both nearby, just outside a town, near a hostile mob that can hit you, out of combat. Keep the other client's screen in view: some steps ask what it saw.\n\nPress Next when you're grouped." },
    { text = "Showing the probe's panel (Ping here, On me) below the middle of the screen.", auto = true, run = arm },
    { text = "Is the panel showing (Ping here, On me)?", ask = true },
    { when = start, text = "Clear your target (Esc). Click « Ping here »: a faint golden layer covers the screen. Then LEFT-click on open GROUND, away from any NPC. Press Next.",
      check = layered("LeftButton") },
    { text = "Did an Attack ping appear on the ground where you clicked? Answer for THIS client.", ask = true },
    { text = "And on your OTHER client: did it see the same ping?", ask = true },
    { when = start, text = "Click « Ping here », then RIGHT-click anywhere (it should cancel). Press Next.",
      check = layered("RightButton") },
    { text = "No ping that time, and the layer gone?", ask = true },
    { when = start, text = "No target (Esc). Click « Ping here », then LEFT-click ON an NPC or the mob (its body). Press Next.",
      check = layered("LeftButton") },
    { text = "Did the ping go ON the NPC (a marker over its head), or on the ground under it?", ask = true },
    { text = "Switching the layer to try the unit under the mouse first.", auto = true,
      run = function() return setMacro(MOUSEOVER) end },
    { when = start, text = "No target (Esc). Click « Ping here », then LEFT-click ON the same NPC again. Press Next.",
      check = layered("LeftButton") },
    { text = "This time: on the NPC, or on the ground?", ask = true },
    { when = start, text = "No target (Esc). Click « On me ». Press Next.",
      check = function()
          local n = since(t0, "CLICK", "button", "On me")
          return n >= 1, string.format("%d clicks, blocked %d", n, since(t0, "BLOCKED"))
      end },
    { text = "Did an On My Way ping appear on YOUR character (on both clients)?", ask = true },
    { when = start, text = "Pull the mob, /stopattack, and let it hit you. IN COMBAT, no target (Esc): click « Ping here », then LEFT-click the ground. Press Next while still in combat.",
      check = function()
          local shown = lastOf(t0, "SHOWN")
          -- The button, the combat and the target from the same left click
          -- (Codex on #237: run #873's had a target).
          local click
          for _, e in ipairs(db().log) do
              if e.n > t0 and e.kind == "LAYER" and e.which == "LeftButton" then click = e end
          end
          local ok, d = layered("LeftButton")()
          local free = click ~= nil and click.combat == true and click.target == "false"
          return ok and combat() and shown ~= nil and shown.combat and free,
              string.format("in combat %s, layer shown in combat %s, target at the click %s; %s",
                  tostring(combat()), tostring(shown and shown.combat), tostring(click and click.target), d)
      end },
    { text = "In combat: did the ping appear?", ask = true },
    { text = "Kill the mob (or run from it) and wait for combat to end. This step ends by itself.",
      wait = function() return not combat(), "still in combat" end, timeout = 120 },
    { when = start, text = "The cooldown: as fast as you can, five times: « Ping here », then the ground. Press Next.",
      check = function()
          local n = since(t0, "LAYER", "which", "LeftButton")
          -- Every sample, not the last, each by the attempt that made it
          -- (Codex on #237): which attempts left a window open.
          local index, k = {}, 0
          for _, e in ipairs(db().log) do
              if e.n > t0 and e.kind == "LAYER" and e.which == "LeftButton" then
                  k = k + 1
                  index[e.n] = k
              end
          end
          local open, longest, at = 0, 0, {}
          for _, e in ipairs(db().log) do
              local i = e.kind == "COOLDOWN" and e.origin and index[e.origin]
              if i and e.window then
                  open = open + 1
                  at[#at + 1] = tostring(i)
                  if e.window > longest then longest = e.window end
              end
          end
          return n >= 5, string.format("%d pings tried, %d client messages, last %s; cooldown open after %d (attempts %s), longest %d ms",
              n, since(t0, "UI_ERROR_MESSAGE"), (lastOf(t0, "UI_ERROR_MESSAGE") or {}).detail or "none",
              open, #at > 0 and table.concat(at, ",") or "none", longest)
      end },
    { text = "Did EVERY one of those pings appear on the ground? Answer No if even one was missing.", ask = true },
    { when = start, text = "Once more, to count them: wait 5 seconds, then « Ping here » and the ground FOUR times, as fast as you can, while watching where each lands. Press Next.",
      check = function()
          local n = since(t0, "LAYER", "which", "LeftButton")
          return n >= 4, string.format("%d pings tried", n)
      end },
    { text = "Did all four of those pings appear? If not, write in the Note box how many did.", ask = true },
    { text = "Done. /reload to save (the panel goes with it).", reload = true,
      leave = function(outcome) if outcome ~= "back" then disarm() end end },
}
Probe:Steps("signaux", steps)

local function report()
    local d = db()
    say(string.format("%d records", #d.log))
    for _, e in ipairs(d.log) do say(string.format("#%d %s %s", e.n, e.kind, e.detail or "")) end
end
Probe:Command("signaux", function() report() end, "what this client recorded for a ping without a target (#236)")

NS._test = NS._test or {}
NS._test.signaux = { db = db, overlay = overlay, panel = panel, here = here, me = me, header = header,
                     arm = arm, disarm = disarm, setMacro = setMacro, report = report,
                     CURSOR = CURSOR, MOUSEOVER = MOUSEOVER, SELF = SELF }
