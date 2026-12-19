-- PartoutProbe, Marqueurs.lua: M15, a mark on the unit under the mouse by a
-- key (#241) and the ground markers by two clicks (#242), before either is
-- built on the raid tools bar.
--
--   /fp steps partout marqueurs   in a group with your other character, the
--                                 leader, near NPCs and a hostile mob: a key
--                                 borrowed while the procedure runs (KEY)
--                                 clicks the probe's secure button, a /tm
--                                 macro on the mouseover else the target, then
--                                 its "!" form, then the raidtarget action on
--                                 the mouseover; in combat too. « Sol » arms a
--                                 full-screen layer whose click runs
--                                 /wm [@cursor] <n> (markers 1, 8, then 9);
--                                 « Effacer », /cwm all.
--   /fp partout marqueurs         what this client recorded
--
-- The panel, the layer and the key are the probe's own (never the addon's),
-- there only while the procedure runs. Never saved or logged: a name, a
-- GUID or a link. Nothing said in chat.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local show = Probe.Show
local function say(msg) Probe:Say("marqueurs: " .. msg) end

local KEEP = 150
local KEY = "F9"
local function slash(name, fallback)
    local s = rawget(_G, name)
    if type(s) ~= "string" or s == "" then return fallback end
    return s
end
local TM = slash("SLASH_TARGET_MARKER1", "/tm")
local WM = slash("SLASH_WORLD_MARKER1", "/wm")
local CWM = slash("SLASH_CLEAR_WORLD_MARKER1", "/cwm")
-- The key's three ways to mark: 8 is the skull, 6 the square.
local MODES = {
    TM = { type = "macro", macrotext = TM .. " [@mouseover,exists][] 8" },
    TMBANG = { type = "macro", macrotext = TM .. " [@mouseover,exists][] !8" },
    RT = { type = "raidtarget", unit = "mouseover", marker = 6, action = "set" },
    -- M15c: Shift + the key, the skull's ground marker at the cursor; the key
    -- alone, the mark (does Shift-F9 reach F9's binding?).
    SHIFTWM = { type = "macro", macrotext = WM .. " [mod:shift,@cursor] 8\n" .. TM
        .. " [nomod:shift,@mouseover,exists][nomod:shift] 8" },
}

local function secret(v) return type(issecretvalue) == "function" and issecretvalue(v) or false end
local function combat() return InCombatLockdown() and true or false end

local function db()
    PartoutProbeDB.marqueurs = PartoutProbeDB.marqueurs or {}
    local d = PartoutProbeDB.marqueurs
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
local function lastOf(from, kind, field, value)
    local l = db().log
    for i = #l, 1, -1 do
        if l[i].n <= from then break end
        if l[i].kind == kind and (field == nil or l[i][field] == value) then return l[i] end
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
-- The ground markers active, 1 to 10 ("absent" without the function): the
-- list, "none", or a reading's failure in it ("3:secret").
local function markers()
    local fn = rawget(_G, "IsRaidMarkerActive")
    if type(fn) ~= "function" then return "absent" end
    local on = {}
    for i = 1, 10 do
        local ok, v = Probe:Try("IsRaidMarkerActive", fn, i)
        if not ok then on[#on + 1] = i .. ":raised"
        elseif secret(v) then on[#on + 1] = i .. ":secret"
        elseif v then on[#on + 1] = tostring(i) end
    end
    return #on > 0 and table.concat(on, ",") or "none"
end
local function sample(why)
    C_Timer.After(0.5, function()
        local m = markers()
        log("MARKERS", why .. ": " .. m, { active = m })
    end)
end
local function has(list, i)
    for x in tostring(list):gmatch("[^,]+") do if x == tostring(i) then return true end end
    return false
end

local header = CreateFrame("Frame", "PartoutProbeMarqueursHeader", UIParent, "SecureHandlerBaseTemplate")

--------------------------------------------------------------------------------
-- The key's button: hidden, clicked by an override binding on KEY.
--------------------------------------------------------------------------------

local key = CreateFrame("Button", "PartoutProbeMarqueKey", UIParent, "SecureActionButtonTemplate")
key:RegisterForClicks("AnyUp", "AnyDown")
key:SetAttribute("useOnKeyDown", false)
key:Hide()
local mode = "TM"
-- What the press finds, read before the secure action, on the release only.
key:SetScript("PreClick", function(_, which, down)
    if down then return end
    local mo, tg = read("UnitExists", "mouseover"), read("UnitExists", "target")
    local shift = IsShiftKeyDown() and true or false
    log("KEY", string.format("%s: mouseover %s, target %s, shift %s, combat %s", mode, mo, tg, tostring(shift),
        tostring(combat())), { mode = mode, mouseover = mo, target = tg, shift = shift, combat = combat() })
end)

local function setMode(m)
    if combat() then return false, "in combat" end
    local spec = MODES[m]
    for _, attr in ipairs({ "type", "macrotext", "unit", "marker", "action" }) do
        key:SetAttribute("*" .. attr .. "1", spec[attr])
    end
    mode = m
    log("MODE", m, { mode = m })
    return key:GetAttribute("*type1") == spec.type, "key " .. m .. ", type " .. show(key:GetAttribute("*type1"))
end

--------------------------------------------------------------------------------
-- The ground: a full-screen layer, as signaux's, its click /wm [@cursor] n.
--------------------------------------------------------------------------------

local overlay = CreateFrame("Button", "PartoutProbeMarqueursLayer", UIParent, "SecureActionButtonTemplate")
overlay:SetAllPoints(UIParent)
overlay:SetFrameStrata("FULLSCREEN_DIALOG")
overlay:RegisterForClicks("LeftButtonUp", "RightButtonUp")
overlay:SetAttribute("useOnKeyDown", false)
overlay:SetAttribute("*type1", "macro")
overlay.tint = overlay:CreateTexture(nil, "BACKGROUND")
overlay.tint:SetAllPoints()
overlay.tint:SetColorTexture(0.91, 0.69, 0.23, 0.08)
overlay.text = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
overlay.text:SetPoint("TOP", 0, -120)
overlay.text:SetText("Click the ground for the marker. Right-click: cancel.")
overlay:Hide()
SecureHandlerWrapScript(overlay, "OnClick", header,
    [[ if button == "RightButton" then self:Hide() return false end return nil, "hide" ]],
    [[ self:Hide() ]])
overlay:SetScript("PreClick", function(_, which)
    log("LAYER", string.format("%s: combat %s, macro %s", show(which), tostring(combat()),
        show(overlay:GetAttribute("*macrotext1"))), { which = which, combat = combat() })
end)
overlay:SetScript("PostClick", function(_, which)
    if which == "LeftButton" then sample("after the ground click") end
end)

local ground = 1
local function setGround(n)
    if combat() then return false, "in combat" end
    local text = WM .. " [@cursor] " .. n
    overlay:SetAttribute("*macrotext1", text)
    ground = n
    log("GROUND", text, { marker = n })
    return overlay:GetAttribute("*macrotext1") == text, "layer " .. show(overlay:GetAttribute("*macrotext1"))
end

local panel = CreateFrame("Frame", "PartoutProbeMarqueursPanel", UIParent)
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

-- « Sol »: no action of its own, its wrapped click shows the layer.
local sol = button(1, "Sol")
SecureHandlerSetFrameRef(sol, "layer", overlay)
SecureHandlerWrapScript(sol, "OnClick", header, [[
    if down or button ~= "LeftButton" then return false end
    self:GetFrameRef("layer"):Show()
]])
-- « Effacer »: /cwm all, then what's left.
local clear = button(2, "Effacer")
clear:SetAttribute("*type1", "macro")
clear:SetAttribute("*macrotext1", CWM .. " all")
clear:HookScript("PostClick", function(_, _, down) if not down then sample("after Effacer") end end)

-- The key and the panel, out of combat: the key only while armed.
local owner = CreateFrame("Frame")
local armed = false
-- M15c: the game's own actions, as two Forever addons use them. « Crâne »:
-- left, raidtarget toggle on the target; right, worldmarker toggle (the
-- client's own placement, PlaceRaidMarker). « Effacer »: left, the target's
-- mark; Shift-left, every mark; right, every ground marker.
local panel2 = CreateFrame("Frame", "PartoutProbeMarqueursClic", UIParent)
panel2:SetSize(2 * 112 + 10, 52)
panel2:SetPoint("CENTER", 0, -170)
panel2.bg = panel2:CreateTexture(nil, "BACKGROUND")
panel2.bg:SetAllPoints()
panel2.bg:SetColorTexture(0, 0, 0, 0.7)
panel2:Hide()
local function button2(i, label)
    local b = CreateFrame("Button", nil, panel2, "SecureActionButtonTemplate")
    b:SetSize(108, 44)
    b:SetPoint("LEFT", 6 + (i - 1) * 112, 0)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("useOnKeyDown", false)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.text:SetPoint("CENTER")
    b.text:SetText(label)
    b:SetScript("PostClick", function(_, which, down)
        if down then return end
        local shift = IsShiftKeyDown() and true or false
        log("CLICK", string.format("%s %s, shift %s, combat %s, target %s", label, show(which), tostring(shift),
            tostring(combat()), read("UnitExists", "target")),
            { button = label, which = which, shift = shift, combat = combat() })
    end)
    return b
end
local skull = button2(1, "Crâne")
skull:SetAttribute("*type1", "raidtarget")
skull:SetAttribute("*action1", "toggle")
skull:SetAttribute("*marker1", 8)
skull:SetAttribute("*type2", "worldmarker")
skull:SetAttribute("*action2", "toggle")
skull:SetAttribute("*marker2", 8)
local clear2 = button2(2, "Effacer")
clear2:SetAttribute("*type1", "raidtarget")
clear2:SetAttribute("*action1", "clear")
clear2:SetAttribute("shift-action1", "clear-all")
clear2:SetAttribute("*type2", "worldmarker")
clear2:SetAttribute("*action2", "clear")

local function arm()
    if combat() then return false, "in combat" end
    panel:Show()
    armed = true
    ClearOverrideBindings(owner)
    SetOverrideBindingClick(owner, true, KEY, "PartoutProbeMarqueKey", "LeftButton")
    log("START", string.format("%s %s %s, in group %s, in raid %s, leader %s, markers %s", TM, WM, CWM,
        read("IsInGroup"), read("IsInRaid"), read("UnitIsGroupLeader", "player"), markers()))
    local okMode = setMode("TM")
    local okGround = setGround(1)
    return okMode and okGround, "key " .. KEY .. " on the probe's button"
end
local function disarm()
    if combat() then say("in combat: the panel and the key stay until /reload"); return false end
    overlay:Hide()
    panel:Hide()
    panel2:Hide()
    ClearOverrideBindings(owner)
    armed = false
    return true
end

-- Stopped early (Stop, another procedure started, Codex on #243): the panel
-- and the key go now, or at the fight's end when the client is locked down.
local releaseLater = false
local function release()
    if combat() then
        releaseLater = true
        say("in combat: the panel and the key go when the fight ends")
        return false
    end
    releaseLater = false
    return disarm()
end
local function stopped(def)
    for _, step in ipairs(def) do
        local own = step.leave
        step.leave = function(outcome)
            if own then own(outcome) end
            if outcome == "stopped" and not releaseLater and (armed or panel:IsShown() or panel2:IsShown()) then
                release()
            end
        end
    end
    return def
end

NS.lib.onBlocked(function(ev, addon, func)
    if not armed then return end
    log("BLOCKED", ev .. " " .. show(addon) .. " " .. show(func))
end)

local ev = CreateFrame("Frame")
Probe:RegisterEvents(ev, { "UI_ERROR_MESSAGE", "RAID_TARGET_UPDATE", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED" })
ev:SetScript("OnEvent", function(_, name, ...)
    if name == "PLAYER_REGEN_ENABLED" and releaseLater then release() end
    if not armed then return end
    if name == "UI_ERROR_MESSAGE" then
        local kind, text = ...
        log(name, string.format("%s %s", show(kind), show(text)))
    else
        log(name, nil)
        -- What is down now: a ground marker placed by the client's own
        -- placement lands after the click (M15c).
        if name == "RAID_TARGET_UPDATE" then
            local m = markers()
            log("MARKERS", "on the update: " .. m, { active = m })
        end
    end
end)

--------------------------------------------------------------------------------
-- The procedure
--------------------------------------------------------------------------------

local t0 = 0
local function start() t0 = current(); return true end
local function errors()
    local err = lastOf(t0, "UI_ERROR_MESSAGE")
    return string.format("blocked %d, client message %s", since(t0, "BLOCKED"), err and err.detail or "none")
end
-- The last key press since the step started, as wanted: mouseover and
-- target "true"/"false", in combat or not (nil: either).
local function keyed(mouseover, target, inCombat, presses)
    return function()
        local n = since(t0, "KEY")
        local k = lastOf(t0, "KEY")
        local ok = n >= (presses or 1) and k ~= nil and k.mouseover == mouseover and k.target == target
            and (inCombat == nil or k.combat == inCombat) and since(t0, "BLOCKED") == 0
        return ok, string.format("%d presses, last %s, %d mark updates; %s", n, k and k.detail or "none",
            since(t0, "RAID_TARGET_UPDATE"), errors())
    end
end
-- A ground click since the step started, and the marker it asked for active
-- in the sample after it.
local function grounded(marker, inCombat)
    return function()
        local c = lastOf(t0, "LAYER", "which", "LeftButton")
        local m = lastOf(t0, "MARKERS")
        local ok = c ~= nil and (inCombat == nil or c.combat == inCombat) and not overlay:IsShown()
            and m ~= nil and has(m.active, marker) and since(t0, "BLOCKED") == 0
        return ok, string.format("ground click %s, markers %s; %s", c and c.detail or "none",
            m and m.active or "not read", errors())
    end
end

-- The target fallback's setup, in words that can't be read as "hover it".
local SELECT = "LEFT-CLICK an NPC to SELECT it: its portrait appears at the top of the screen, beside yours. Then move the mouse AWAY from every creature, onto empty ground or the sky, so NOTHING is under the mouse."
local HOLD = "Keep that NPC SELECTED (its portrait still at the top) and the mouse on empty ground, nothing under it: "

local steps = {
    title = "Raid tools bar (#241, #242): a mark under the mouse by key, ground markers (M15)",
    rev = 2,
    { text = "You need: your OTHER client in a GROUP with this character (a party is enough), THIS character the leader, both nearby, outside a town, near a few NPCs and a hostile mob, out of combat. Keep the other client's screen in view.\n\nWhile this runs, the probe borrows the key " .. KEY .. " (given back at the end).\n\nPress Next when you're grouped." },
    { text = "Showing the probe's panel (Sol, Effacer) and taking the key " .. KEY .. ".", auto = true, run = arm },
    { text = "Is the panel showing (Sol, Effacer)?", ask = true },
    { when = start, text = "Clear your target (Esc). Put the mouse ON an NPC (its body), keep it there, and press " .. KEY .. ". Press Next.",
      check = keyed("true", "false") },
    { text = "Did a SKULL appear on that NPC? Answer for THIS client; say in the Note box if the other client saw it too.", ask = true },
    { when = start, text = SELECT .. " Press " .. KEY .. ", then Next.",
      check = keyed("false", "true") },
    { text = "Did the skull go to the NPC you SELECTED (not the one under the mouse earlier)?", ask = true },
    { when = start, text = HOLD .. "press " .. KEY .. " once more, then Next.",
      check = keyed("false", "true") },
    { text = "Did the skull come OFF the selected NPC (a second press toggles it)?", ask = true },
    { text = "Switching the key to the never-toggle form (!8).", auto = true,
      run = function() return setMode("TMBANG") end },
    { when = start, text = HOLD .. "press " .. KEY .. " TWICE, then Next.",
      check = keyed("false", "true", nil, 2) },
    { text = "Is the skull ON the selected NPC after the two presses (it should stay, not toggle)?", ask = true },
    { text = "Switching the key to the game's raidtarget action on the mouseover (a square).", auto = true,
      run = function() return setMode("RT") end },
    { when = start, text = "Clear your target (Esc). Mouse ON an NPC, press " .. KEY .. ". Press Next.",
      check = keyed("true", "false") },
    { text = "Did a SQUARE appear on that NPC?", ask = true },
    { text = "Back to the skull on the mouseover.", auto = true, run = function() return setMode("TM") end },
    { when = start, text = "Pull the mob, /stopattack and let it hit you. IN COMBAT, no target (Esc): mouse ON the mob, press " .. KEY .. ". Press Next while still in combat.",
      check = keyed("true", "false", true) },
    { text = "In combat: did the skull appear on the mob?", ask = true },
    { text = "Kill the mob (or run from it) and wait for combat to end. This step ends by itself.",
      wait = function() return not combat(), "still in combat" end, timeout = 120 },
    { when = start, text = "Ground markers. Click « Sol »: a faint golden layer covers the screen. LEFT-click open ground. Press Next.",
      check = grounded(1) },
    { text = "Did a GROUND marker (a coloured flare on the floor) appear where you clicked? Note whether the other client saw it.", ask = true },
    { text = "Switching « Sol » to marker 8.", auto = true, run = function() return setGround(8) end },
    { when = start, text = "Click « Sol », then LEFT-click open ground somewhere else. Press Next.",
      check = grounded(8) },
    { text = "Did a SECOND ground marker appear, of a different look? Describe it in the Note box.", ask = true },
    { text = "Switching « Sol » to marker 9 (is there a ninth?).", auto = true, run = function() return setGround(9) end },
    { when = start, text = "Click « Sol », then LEFT-click open ground. Press Next.",
      check = function()
          local c = lastOf(t0, "LAYER", "which", "LeftButton")
          local m = lastOf(t0, "MARKERS")
          return c ~= nil and m ~= nil, string.format("ground click %s, markers %s; %s",
              c and c.detail or "none", m and m.active or "not read", errors())
      end },
    { text = "Did a THIRD ground marker appear?", ask = true },
    { text = "Switching « Sol » to marker 2.", auto = true, run = function() return setGround(2) end },
    { when = start, text = "Pull a mob and let it hit you. IN COMBAT: click « Sol », then LEFT-click open ground. Press Next while still in combat.",
      check = grounded(2, true) },
    { text = "In combat: did that ground marker appear?", ask = true },
    { text = "Kill the mob (or run from it) and wait for combat to end. This step ends by itself.",
      wait = function() return not combat(), "still in combat" end, timeout = 120 },
    { when = start, text = "Click « Effacer » (clears every ground marker). Press Next.",
      check = function()
          local c = lastOf(t0, "CLICK", "button", "Effacer")
          local m = lastOf(t0, "MARKERS")
          return c ~= nil and m ~= nil and m.active == "none" and since(t0, "BLOCKED") == 0,
              string.format("Effacer %s, markers %s; %s", c and c.detail or "not clicked",
                  m and m.active or "not read", errors())
      end },
    { text = "Are all the ground markers gone, on both clients?", ask = true },
    { text = "Done. /reload to save (the panel and the key go with it).", reload = true,
      leave = function(outcome) if outcome ~= "back" then release() end end },
}
Probe:Steps("marqueurs", stopped(steps))

-- Only the target fallback, the toggle and the ! form: run #879's presses
-- there had no NPC selected.
Probe:Steps("marqueurscible", stopped({
    title = "Raid tools bar (#241): the key's mark on the SELECTED NPC when nothing is under the mouse (M15b)",
    rev = 1,
    { text = "You need: your other client in a GROUP with this character, THIS character the leader, near a few NPCs, out of combat.\n\nWhile this runs, the probe borrows the key " .. KEY .. " (given back at the end).\n\nPress Next when you're grouped." },
    { text = "Showing the probe's panel and taking the key " .. KEY .. ".", auto = true, run = arm },
    { when = start, text = SELECT .. " Press " .. KEY .. ", then Next.", check = keyed("false", "true") },
    { text = "Did a SKULL appear on the NPC you SELECTED?", ask = true },
    { when = start, text = HOLD .. "press " .. KEY .. " once more, then Next.", check = keyed("false", "true") },
    { text = "Did the skull come OFF the selected NPC (a second press toggles it)?", ask = true },
    { text = "Switching the key to the never-toggle form (!8).", auto = true,
      run = function() return setMode("TMBANG") end },
    { when = start, text = HOLD .. "press " .. KEY .. " TWICE, then Next.", check = keyed("false", "true", nil, 2) },
    { text = "Is the skull ON the selected NPC after the two presses (it should stay, not toggle)?", ask = true },
    { text = "Done. /reload to save (the panel and the key go with it).", reload = true,
      leave = function(outcome) if outcome ~= "back" then release() end end },
}))

local function report()
    local d = db()
    say(string.format("%d records", #d.log))
    for _, e in ipairs(d.log) do say(string.format("#%d %s %s", e.n, e.kind, e.detail or "")) end
end
Probe:Command("marqueurs", function() report() end, "what this client recorded for marks by key and ground markers (#241, #242)")

-- M15c's procedure: the game's own actions on two buttons, and Shift + key.
local function armClic()
    local ok, why = arm()
    if not ok then return ok, why end
    panel:Hide()
    panel2:Show()
    return setMode("SHIFTWM")
end
local function clicked(label, which, inCombat)
    local c
    local l = db().log
    for i = #l, 1, -1 do
        local e = l[i]
        if e.n <= t0 then break end
        if e.kind == "CLICK" and e.button == label and e.which == which
            and (inCombat == nil or e.combat == inCombat) then c = e; break end
    end
    return c
end
-- A click on a button since the step started, and what's down now.
local function after(label, which, want, inCombat)
    return function()
        local c = clicked(label, which, inCombat)
        local m = markers()
        local ok = c ~= nil and want(m) and since(t0, "BLOCKED") == 0
        return ok, string.format("click %s, %d mark updates, ground markers %s; %s", c and c.detail or "none",
            since(t0, "RAID_TARGET_UPDATE"), m, errors())
    end
end
local function updated(m) return true end
local function skullDown(m) return has(m, 8) end
local function skullUp(m) return not has(m, 8) end
local function noneDown(m) return m == "none" end
local function markUpdated(label, which, inCombat)
    local f = after(label, which, updated, inCombat)
    return function()
        local ok, detail = f()
        return ok and since(t0, "RAID_TARGET_UPDATE") > 0, detail
    end
end

Probe:Steps("marqueursclic", stopped({
    title = "Raid tools bar (#242 rework): the game's own mark and ground marker actions, Shift + key (M15c)",
    rev = 1,
    { text = "You need: your other client in a GROUP with this character, THIS character the leader, near a few NPCs and a hostile mob, out of combat, no ground marker down.\n\nWhile this runs, the probe borrows the key " .. KEY .. " (given back at the end).\n\nPress Next when you're grouped." },
    { text = "Showing the probe's panel (Crâne, Effacer) and taking the key " .. KEY .. ".", auto = true, run = armClic },
    { text = "Is the panel showing (Crâne, Effacer)?", ask = true },
    { when = start, text = "LEFT-CLICK an NPC to SELECT it. Then LEFT-click « Crâne ». Press Next.",
      check = markUpdated("Crâne", "LeftButton") },
    { text = "Did a SKULL appear on the selected NPC?", ask = true },
    { when = start, text = "Same NPC selected: LEFT-click « Crâne » AGAIN. Press Next.",
      check = markUpdated("Crâne", "LeftButton") },
    { text = "Did the skull come OFF (the second click toggles it)?", ask = true },
    { when = start, text = "RIGHT-click « Crâne ». Watch your mouse: does the game's ground-targeting circle appear? Then LEFT-click open ground. Press Next.",
      check = after("Crâne", "RightButton", skullDown) },
    { text = "Did the game's targeting circle appear, and the SKULL ground marker land where you clicked? Say in the Note box if the other client saw it.", ask = true },
    { when = start, text = "RIGHT-click « Crâne » again. Press Next.",
      check = after("Crâne", "RightButton", skullUp) },
    { text = "Did the skull ground marker go away (no circle this time)?", ask = true },
    { when = start, text = "RIGHT-click « Crâne », then press ESC instead of clicking the ground. Press Next.",
      check = after("Crâne", "RightButton", skullUp) },
    { text = "Did Esc cancel it: the circle gone and nothing placed?", ask = true },
    { when = start, text = "Mouse on open ground (nothing under it). HOLD SHIFT and press " .. KEY .. ". Press Next.",
      check = function()
          local k = lastOf(t0, "KEY")
          local m = markers()
          return k ~= nil and k.shift == true and has(m, 8) and since(t0, "BLOCKED") == 0,
              string.format("key %s, ground markers %s; %s", k and k.detail or "none (Shift-" .. KEY .. " never reached it)", m, errors())
      end },
    { text = "Did the skull ground marker appear under your mouse, with no targeting circle?", ask = true },
    { when = start, text = "RIGHT-click « Effacer » (every ground marker). Press Next.",
      check = after("Effacer", "RightButton", noneDown) },
    { text = "Are all the ground markers gone?", ask = true },
    { when = start, text = "Pull the mob and let it hit you. IN COMBAT, the mob SELECTED: LEFT-click « Crâne », then RIGHT-click « Crâne » and click open ground. Press Next while still in combat.",
      check = function()
          local l, r = clicked("Crâne", "LeftButton", true), clicked("Crâne", "RightButton", true)
          local m = markers()
          return l ~= nil and r ~= nil and has(m, 8) and since(t0, "BLOCKED") == 0,
              string.format("left %s, right %s, %d mark updates, ground markers %s; %s", l and l.detail or "none",
                  r and r.detail or "none", since(t0, "RAID_TARGET_UPDATE"), m, errors())
      end },
    { text = "In combat: the skull on the mob, and the skull ground marker where you clicked?", ask = true },
    { text = "Kill the mob (or run from it) and wait for combat to end. This step ends by itself.",
      wait = function() return not combat(), "still in combat" end, timeout = 120 },
    { when = start, text = "Mark something with « Crâne » if nothing is marked. Then SHIFT + LEFT-click « Effacer », then RIGHT-click it. Press Next.",
      check = function()
          local s, r = clicked("Effacer", "LeftButton"), clicked("Effacer", "RightButton")
          local m = markers()
          return s ~= nil and s.shift == true and r ~= nil and m == "none" and since(t0, "BLOCKED") == 0,
              string.format("Shift-left %s, right %s, ground markers %s; %s", s and s.detail or "none",
                  r and r.detail or "none", m, errors())
      end },
    { text = "Are every mark and every ground marker gone?", ask = true },
    { text = "Done. /reload to save (the panel and the key go with it).", reload = true,
      leave = function(outcome) if outcome ~= "back" then release() end end },
}))

NS._test = NS._test or {}
NS._test.marqueurs = { db = db, key = key, overlay = overlay, panel = panel, sol = sol, clear = clear,
                       owner = owner, arm = arm, disarm = disarm, setMode = setMode, setGround = setGround,
                       markers = markers, KEY = KEY, MODES = MODES, panel2 = panel2, skull = skull,
                       clear2 = clear2 }
