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
-- demo ends with the procedure, its form closed first, so the probe's draft
-- never reaches the live board. Each scenario picks its activity itself,
-- among those the instance menu offers (Blizzard's level filter): the demo's
-- default depends on the character's level.
--
-- Every action, queued or not, and the one Submit act only on the demo this
-- run started (its source, by identity): a demo ended or replaced since, or a
-- live form opened meanwhile, gets nothing. Starting a setup drops what an
-- earlier one still had queued; Stop ends the run's demo, and a demo never
-- comes back as the same one, so nothing queued acts after it. A wait step passes only on a fresh snapshot of the
-- demo's form (Codex on bc75daf).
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
local DM, ZG, MC = 799, 836, 839 -- Deadmines (5, when the menu offers it), Zul'Gurub (20), Molten Core (40)
local NOTE80 = "Sortie de guilde aux Hinterlands : quêtes élites, puis Zul’Farrak à 21 h ; vocal"
local SCALES = { 0.8, 1.0 }      -- effective scales tried (the owner plays at 0.64)

-- Per run, in memory; cleared at the first step. src: the demo's source this
-- run started; gen: bumped by each setup that starts a demo, so a queued
-- action of an earlier one does nothing; obs[label]: each wait step's own
-- snapshot, cleared as it is left.
local G = { readyAt = nil, scale = nil, src = nil, gen = 0, obs = {} }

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

-- The demo now running, by its source table (a new one for each demo).
local function demoSource()
    local P = pp()
    local D = P and P.GroupesDemo
    return D and D.Active() and D.Source() or nil
end
-- Whether the form draws from the demo this run started (GroupesLive's
-- source is the demo's whenever one runs).
local function onDemo() return G.src ~= nil and demoSource() == G.src end
local NOT_ON_DEMO = "not done: the probe's demo isn't running (Back to a step that starts one, or Stop)"

-- Runs fn after t seconds, only if no setup or Stop came since and the demo
-- is still the run's; an error is logged, never thrown into a timer.
local function after(t, fn)
    local gen = G.gen
    C_Timer.After(t, function()
        if gen ~= G.gen then return end
        if not onDemo() then say("skipped a queued action: " .. NOT_ON_DEMO); return end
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

-- Back to how the procedure found it: nothing queued, the language (unset
-- stays unset), the finder's scale, the tooltip; the run's demo with its form
-- closed first (a demo stopped under an open form would hand its draft to the
-- live board).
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
    if P and onDemo() then
        P.GroupesForm.Close()
        P.GroupesDemo.Stop()
    end
    return "restored"
end

-- A demo scenario, then Publier une annonce on it, then more.
local function start(args, more)
    G.gen = G.gen + 1
    GameTooltip:Hide()
    slash("demo " .. args)
    G.src = demoSource()
    if not G.src then return "not done: the demo didn't start (dev build, board on, Parse Partout, out of combat?)" end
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
-- A dungeon of five the instance menu offers: the Deadmines when it does.
local function dungeonOfFive()
    local P = pp()
    local first
    for _, a in ipairs(P.GroupesForm.Activities("d")) do
        local info = P.GroupesPanel.Activity(a.id)
        if info and info.max == 5 then
            if a.id == DM then return DM end
            first = first or a.id
        end
    end
    return first
end
local function plein(more) return start("plein", function() pick(dungeonOfFive()); if more then more() end end) end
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
    local menu = rawget(f.inst, "Text") or f.inst      -- WowStyle1's text, or the plain button's
    return string.format("scale %.2f | title %s | activity %s | menu %s | group %s | roles %s | need %s | wanted %s | note %s"
        .. " | problem %s | status %s | preview %s | explain %s | restored %s | go %s (%s) | tooltip %s",
        lf and lf:GetEffectiveScale() or 0, t(page and page.title), tostring(fm.activity), t(menu), t(f.secGroup.right),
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
            if not onDemo() then return false, NOT_ON_DEMO end
            local f = ui()
            if not (f and f:IsShown()) then return false, "the demo's form isn't shown" end
            G.readyAt = nil
            local s = snapshot()
            G.obs[label] = s
            say(label .. ": " .. s)
            return true, s
        end,
        -- Done by hand passes only on what this visit observed.
        check = function()
            local s = G.obs[label]
            return s ~= nil, s or "nothing observed: the demo's form wasn't shown"
        end,
        timeout = 20,
        screenshot = "publier " .. label,
        leave = function(outcome)
            G.obs[label] = nil
            GameTooltip:Hide()
            if outcome == "stopped" then restore() end
        end,
    }
end
-- A setup acts only on the run's demo, unless it starts one (starts): the
-- post step's Submit included.
local function setup(text, fn, starts)
    return {
        text = text,
        run = function()
            if not starts and not onDemo() then return NOT_ON_DEMO end
            return fn()
        end,
        leave = function(outcome) if outcome == "stopped" then restore() end end,
    }
end

local function preflight()
    G.readyAt, G.scale, G.src, G.obs = nil, nil, nil, {}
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
    rev = 2,
    { text = "Out of combat, in Parse Partout, a dev build (deploy -Probe). Each step sets up a state on its button; the next one waits for the redraws and takes a screenshot. Type in the Note box anything that looks wrong.\nThe language and the finder's scale are put back at the end, or on Stop.",
      auto = true, run = preflight, check = preflight },
    setup("Press Run: French, /pp demo plein, Publier une annonce, a dungeon of five the menu offers. Expected: \"5/5\", Groupe complet, no sentence.",
          function() setLanguage("fr"); return plein() end, true),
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
              P.GroupesForm.Submit()                                -- setup's guard: never the live board's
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
          function() return raid("raid 10", ZG) end, true),
    settle("raid 10 zg"),
    setup("Press Run: /pp demo raid 19 on Zul'Gurub. Expected: one spot.",
          function() return raid("raid 19", ZG) end, true),
    settle("raid 19 zg"),
    setup("Press Run: /pp demo raid 20 on Zul'Gurub. Expected: full.",
          function() return raid("raid 20", ZG) end, true),
    settle("raid 20 zg"),
    setup("Press Run: /pp demo raid (24) on Zul'Gurub. Expected: too many (24 · 20 au maximum).",
          function() return raid("raid", ZG) end, true),
    settle("raid 24 zg"),
    setup("Press Run: /pp demo raid (24) on Molten Core. Expected: 24/40, two-digit counts in their slots.",
          function() return raid("raid", MC) end, true),
    settle("raid 24 mc"),
    setup("Press Run: /pp demo raid 39 on Molten Core. Expected: one spot.",
          function() return raid("raid 39", MC) end, true),
    settle("raid 39 mc"),
    setup("Press Run: /pp demo raid 40 on Molten Core. Expected: full.",
          function() return raid("raid 40", MC) end, true),
    settle("raid 40 mc"),
    setup("Press Run: /pp demo raid 40 inconnus on Molten Core, the unknown mark under the pointer. Expected: six, the gold \"?\", their names in the tooltip.",
          function()
              local s = raid("raid 40 inconnus", MC)
              after(OPEN_DELAY + SETTLE - 0.5, function() hover(ui().sum[4]) end)
              return s
          end, true),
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
          end, true),
    settle("autre 11"),
    setup("Press Run: an 80-letter note. Expected: 80/80, the preview whole or cut with \"…\" only at its end.",
          function() typeInto(ui().note, NOTE80); ready(0.5); return "80" end),
    settle("note 80"),
    setup("Press Run: /pp demo plein on a dungeon of five, two join, the finder at an effective scale of 0.8.",
          function() return plein(function() change("+", 2); setScale(SCALES[1]) end) end, true),
    settle("too many 0.8"),
    setup("Press Run: the same at 1.0.",
          function() local s = setScale(SCALES[2]); ready(0.5); return s end),
    settle("too many 1.0"),
    setup("Press Run: /pp demo raid 40 inconnus on Molten Core, at 1.0.",
          function() return raid("raid 40 inconnus", MC) end, true),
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
    restore = restore, preflight = preflight, G = G, DM = DM, dungeonOfFive = dungeonOfFive, onDemo = onDemo }
