-- PartoutProbe, Publier.lua: the group board's publishing form (#6, PR C's
-- final pass), every state set up from a button through the addon's own
-- paths (/pp demo, the form's open, the instance menu's selection, the
-- steppers, the note box), then logged and screenshotted. One client, a dev
-- build (pwsh Tools/deploy.ps1 -Probe), out of combat, in Parse Partout.
-- Nothing is sent or invited: the demo's core sends nowhere.
--   /fp steps partout publier
--
-- What it changes, and puts back at the end or on Stop: the addon's language
-- (French, then English for a few steps; the one found is kept in
-- PartoutProbeDB.publier, so a /reload on the way loses nothing) and the
-- finder's own scale (two effective UI scales; a /reload resets it). The
-- demo ends with the procedure. Each scenario picks its activity itself: the
-- demo's default depends on the character's level.
--
-- The log holds our own strings and the demo's invented guildmates, never
-- the player's characters: the members' elements aren't read.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local L = NS.lib
local get = L.get
local function say(msg) Probe:Say("publier: " .. msg) end

local SETTLE = 2                 -- s: the demo's group change (1 s debounce) and the deferred redraws (0.5 s)
local SETTLE_LEAD = 3            -- s: the lead passed also ends a listing, after the debounce
local OPEN_DELAY = 0.5           -- s: the demo opens the finder; the page shows a frame later
local DM, ZG, MC = 799, 836, 839 -- Deadmines (5), Zul'Gurub (20), Molten Core (40)
local NOTE80 = "Sortie de guilde aux Hinterlands : quêtes élites, puis Zul’Farrak à 21 h ; vocal"
local SCALES = { 0.8, 1.0 }      -- effective scales tried (the owner plays at 0.64)

-- Per run, in memory; cleared at the first step.
local G = { readyAt = nil, scale = nil }

local function pp() return get("ParsePartout") end
local function form()
    local P = pp()
    return P and P.GroupesForm and P.GroupesForm._test and P.GroupesForm._test.form()
end
local function ui()
    local P = pp()
    local u = P and P.GroupesForm and P.GroupesForm._test and P.GroupesForm._test.ui()
    return u and u.publish
end
local function slash(args) SlashCmdList.PARSEPARTOUT(args) end
local function draw() pp().GroupesForm.Draw() end

-- Runs fn after t seconds; an error is logged, never thrown into a timer.
local function after(t, fn)
    C_Timer.After(t, function()
        local ok, err = pcall(fn)
        if not ok then say("error: " .. tostring(err)) end
    end)
end
local function ready(t) G.readyAt = GetTime() + t end

-- What the instance menu's choice does (GroupesForm's f.inst select).
local function pick(id)
    local f = form()
    f.activity, f.minLevel = id, nil
    draw()
end

-- Typed as the player types: the box's text, then its handler as for a key.
local function typeInto(box, text)
    box:SetText(text)
    local fn = box:GetScript("OnTextChanged")
    if fn then fn(box, true) end
end

-- Under the pointer, as the client would call it.
local function hover(frame)
    local fn = frame and frame:GetScript("OnEnter")
    if fn then fn(frame, true) end
end

local function setLanguage(choice)
    pp().Settings.SetLanguage(choice)
    draw()
end

local function setScale(target)
    local lf = get("LFGParentFrame")
    if not lf then return "no finder" end
    G.scale = G.scale or lf:GetScale()
    lf:SetScale(target / UIParent:GetEffectiveScale())
    return string.format("effective %.2f", lf:GetEffectiveScale())
end

-- Back to how the procedure found it: the language (unset stays unset), the
-- finder's scale, the tooltip, no demo.
local function restore()
    GameTooltip:Hide()
    local P = pp()
    local found = PartoutProbeDB.publier
    if found and P then
        P.Settings.SetLanguage(found.lang or "auto")
        if not found.lang then rawset(P.db, "language", nil) end
    end
    PartoutProbeDB.publier = nil
    local lf = get("LFGParentFrame")
    if G.scale and lf then lf:SetScale(G.scale) end
    G.scale = nil
    if P and P.GroupesDemo and P.GroupesDemo.Active() then P.GroupesDemo.Stop() end
    return "restored"
end

-- A demo scenario, then Publier une annonce on it, then more.
local function start(args, more)
    GameTooltip:Hide()
    slash("demo " .. args)
    after(OPEN_DELAY, function()
        pp().GroupesForm.OpenPublish(false)
        if more then more() end
    end)
    ready(OPEN_DELAY + SETTLE)
    return "/pp demo " .. args
end
local function change(what, n)
    GameTooltip:Hide()
    for i = 1, n or 1 do after((i - 1) * 0.3, function() slash("demo " .. what) end) end
    ready((n or 1) * 0.3 + SETTLE)
    return "/pp demo " .. what .. " x" .. (n or 1)
end
local function plein(more) return start("plein", function() pick(DM); if more then more() end end) end
local function raid(args, id, more)
    return start(args, function() pick(id); if more then more() end end)
end

-- The longest 5-player dungeon name the menu offers (the client's language).
local function longestDungeon()
    local P = pp()
    local best, bestLen
    for _, a in ipairs(P.GroupesForm.Activities("d")) do
        local info = P.GroupesPanel.Activity(a.id)
        if info and info.max == 5 and (not bestLen or #a.name > bestLen) then best, bestLen = a.id, #a.name end
    end
    return best
end

-- The form as drawn: our own strings only.
local function snapshot()
    local f, fm = ui(), form()
    if not f or not f:IsShown() or not fm then return "the form isn't shown" end
    local function t(fs)
        local s = fs and fs:GetText()
        s = s ~= nil and tostring(s) or ""
        return s ~= "" and (s:gsub("\n", " / ")) or "-"
    end
    local steps = {}
    for _, st in ipairs(f.steppers) do steps[#steps + 1] = tostring(st.value:GetText()) end
    local sums = {}
    for _, g in ipairs(f.sum) do
        if g:IsShown() then sums[#sums + 1] = g.role .. "=" .. tostring(g.count:GetText()) .. (g.est:IsShown() and "?" or "") end
    end
    local page = pp().FinderTab.Page()
    local lf = get("LFGParentFrame")
    return string.format("scale %.2f | title %s | activity %s | group %s | roles %s | need %s | wanted %s | note %s"
        .. " | problem %s | status %s | preview %s | explain %s | restored %s | go %s (%s) | tooltip %s",
        lf and lf:GetEffectiveScale() or 0, t(page and page.title), tostring(fm.activity), t(f.secGroup.right),
        #sums > 0 and table.concat(sums, " ") or "-", t(f.secNeed.right), table.concat(steps, "/"), t(f.note.count),
        t(f.problem), t(f.status), t(f.secPreview.title), t(f.explain),
        t(f.restored), t(f.foot.go), f.foot.go:IsEnabled() and "on" or "off",
        GameTooltip:IsShown() and t(get("GameTooltipTextLeft1")) or "-")
end

-- The step after a setup: waits for the redraws, logs the form, shoots.
local function settle(label)
    return {
        text = "Settling, then a screenshot (" .. label .. ").",
        wait = function()
            if not G.readyAt then return false, "not set up: press Back, then Run" end
            if GetTime() < G.readyAt then return false, "settling" end
            G.readyAt = nil
            local s = snapshot()
            say(label .. ": " .. s)
            return true, s
        end,
        timeout = 20,
        screenshot = "publier " .. label,
        leave = function(outcome)
            GameTooltip:Hide()
            if outcome == "stopped" then restore() end
        end,
    }
end
local function setup(text, fn)
    return { text = text, run = fn, leave = function(outcome) if outcome == "stopped" then restore() end end }
end

local function preflight()
    G.readyAt, G.scale = nil, nil
    local P = pp()
    if not P then return false, "Parse Partout isn't loaded" end
    local db = get("ParsePartoutDB")
    -- A run left unfinished keeps the language it found, not this one's.
    PartoutProbeDB.publier = PartoutProbeDB.publier or { lang = db and rawget(db, "language") or false }   -- the saved value, not the default
    return P.IsDev() == true and P.GroupesDemo ~= nil and not InCombatLockdown(),
        "dev " .. tostring(P.IsDev()) .. ", board " .. tostring(not db or db.groupBoard ~= false)
        .. ", language " .. tostring(PartoutProbeDB.publier.lang or "unset") .. ", combat " .. tostring(InCombatLockdown())
end

local steps = {
    title = "Group board (#6): the publishing form's states, set up and screenshotted",
    rev = 1,
    { text = "Out of combat, in Parse Partout, a dev build (deploy -Probe). Each step sets up a state on its button; the next one waits for the redraws and takes a screenshot. Type in the Note box anything that looks wrong.\nThe language and the finder's scale are put back at the end, or on Stop.",
      auto = true, run = preflight, check = preflight },
    setup("Press Run: French, /pp demo plein, Publier une annonce, the Deadmines. Expected: \"5/5\", Groupe complet, no sentence.",
          function() setLanguage("fr"); return plein() end),
    settle("full"),
    setup("Press Run: Publier under the pointer (its tooltip says why it's off).",
          function() hover(ui().foot.go); ready(0.5); return "hover" end),
    settle("full tooltip"),
    setup("Press Run: a member leaves (/pp demo -). Expected: a spot open, the roles back.",
          function() return change("-") end),
    settle("spot open"),
    setup("Press Run: two join (/pp demo + twice). Expected: 6 for a dungeon of five, the heading and two wrapped lines in the preview's place.",
          function() return change("+", 2) end),
    settle("too many fr"),
    setup("Press Run: English, the longest dungeon of five. Expected: its name in the explanation, wrapped, nothing cut.",
          function() setLanguage("en"); pick(longestDungeon()); ready(SETTLE); return "en, " .. tostring(longestDungeon()) end),
    settle("too many en long"),
    setup("Press Run: Post under the pointer (in English).",
          function() hover(ui().foot.go); ready(0.5); return "hover" end),
    settle("too many en tooltip"),
    setup("Press Run: French again, back to four (- twice), then the lead passed (/pp demo chef). Expected: amber, the leader named, every control off but Annuler.",
          function()
              setLanguage("fr")
              change("-", 2)
              after(1, function() slash("demo chef") end)
              ready(1 + SETTLE_LEAD)
              return "chef"
          end),
    settle("not leader"),
    setup("Press Run: the lead taken back (/pp demo chef). Expected: everything as it was.",
          function() return change("chef") end),
    settle("leader again"),
    setup("Press Run: post the listing, open Modifier, change the note, pass the lead. Expected: \"Réglages repris de votre annonce précédente\", Publier (not Mettre à jour).",
          function()
              local P = pp()
              typeInto(ui().note, "première note")
              P.GroupesForm.Submit()
              after(0.5, function() P.GroupesForm.OpenPublish(true) end)
              after(1.0, function() typeInto(ui().note, "note modifiée") end)
              after(1.5, function() slash("demo chef") end)
              ready(1.5 + SETTLE_LEAD)
              return "posted, editing, chef"
          end),
    settle("edited listing ended"),
    setup("Press Run: the lead taken back. Expected: Publier on, the edited note kept.",
          function() return change("chef") end),
    settle("draft as new listing"),
    setup("Press Run: /pp demo raid 10 on Zul'Gurub. Expected: 10/20, the roles from a raid of 20 (2/4/14 minus the group).",
          function() return raid("raid 10", ZG) end),
    settle("raid 10 zg"),
    setup("Press Run: /pp demo raid 19 on Zul'Gurub. Expected: one spot.",
          function() return raid("raid 19", ZG) end),
    settle("raid 19 zg"),
    setup("Press Run: /pp demo raid 20 on Zul'Gurub. Expected: full.",
          function() return raid("raid 20", ZG) end),
    settle("raid 20 zg"),
    setup("Press Run: /pp demo raid (24) on Zul'Gurub. Expected: too many (24 · 20 au maximum).",
          function() return raid("raid", ZG) end),
    settle("raid 24 zg"),
    setup("Press Run: /pp demo raid (24) on Molten Core. Expected: 24/40, two-digit counts in their slots.",
          function() return raid("raid", MC) end),
    settle("raid 24 mc"),
    setup("Press Run: /pp demo raid 39 on Molten Core. Expected: one spot.",
          function() return raid("raid 39", MC) end),
    settle("raid 39 mc"),
    setup("Press Run: /pp demo raid 40 on Molten Core. Expected: full.",
          function() return raid("raid 40", MC) end),
    settle("raid 40 mc"),
    setup("Press Run: /pp demo raid 40 inconnus on Molten Core, the unknown mark under the pointer. Expected: six, the gold \"?\", their names in the tooltip.",
          function()
              local s = raid("raid 40 inconnus", MC)
              after(OPEN_DELAY + SETTLE - 0.5, function() hover(ui().sum[4]) end)
              return s
          end),
    settle("raid 40 unknown tooltip"),
    setup("Press Run: an estimated count under the pointer. Expected: \"Rôles estimés\", no click line.",
          function()
              for _, g in ipairs(ui().sum) do
                  if g:IsShown() and g.est:IsShown() then hover(g); break end
              end
              ready(0.5)
              return "hover"
          end),
    settle("estimated tooltip"),
    setup("Press Run: /pp demo (solo), Autre without an instance, a note, 11 damage. Expected: Publier on, no counter.",
          function()
              return start("", function()
                  ui().kinds[3]:Click()
                  pick(0)
                  typeInto(ui().note, "sortie de guilde")
                  for _ = 1, 11 do pp().GroupesForm.Step("d", 1) end
              end)
          end),
    settle("autre 11"),
    setup("Press Run: an 80-letter note. Expected: 80/80, the preview whole or cut with \"…\" only at its end.",
          function() typeInto(ui().note, NOTE80); ready(0.5); return "80" end),
    settle("note 80"),
    setup("Press Run: /pp demo plein on the Deadmines, two join, the finder at an effective scale of 0.8.",
          function() return plein(function() change("+", 2); setScale(SCALES[1]) end) end),
    settle("too many 0.8"),
    setup("Press Run: the same at 1.0.",
          function() local s = setScale(SCALES[2]); ready(0.5); return s end),
    settle("too many 1.0"),
    setup("Press Run: /pp demo raid 40 inconnus on Molten Core, at 1.0.",
          function() return raid("raid 40 inconnus", MC) end),
    settle("raid 40 1.0"),
    setup("Press Run: the same at 0.8.",
          function() local s = setScale(SCALES[1]); ready(0.5); return s end),
    settle("raid 40 0.8"),
    { text = "Press Run: the language and the finder's scale put back, the demo ended.", run = restore },
    { text = "In the screenshots' states, did anything overlap, get cut or look out of place? (the Note box for which)", ask = true },
    { text = "Type /reload to save the results.", reload = true },
}
Probe:Steps("publier", steps)

NS._test.publier = { NOTE80 = NOTE80, steps = steps, snapshot = snapshot, longestDungeon = longestDungeon,
    restore = restore, preflight = preflight, G = G, DM = DM }
