-- PartoutProbe, Tableau.lua: the group board beside the V3 mockups (#6, the
-- comparison carried from PR C to PR D's in-game run): frame 1 browsing, 2
-- applying, 9 publishing, 10 the leader, 11 a raid, 15 a long board, 17 long
-- texts, the quatre demo (four long names) and the availability panel (its
-- instance's menu measured inside the panel), each set up through
-- /pp demo and the board's own paths, then logged and screenshotted, in
-- French and English, at effective scales 0.64, 0.8 and 1.0. Hands-free:
-- each setup runs on arriving at its step, the next one waits for the
-- redraws and shoots. One client, a dev build (pwsh Tools/deploy.ps1
-- -Probe), out of combat, in Parse Partout. Nothing is sent or invited:
-- the demo's core sends nowhere.
--   /fp steps partout tableau
--
-- The language is the addon's (/pp langue): on an English client the
-- instance and class names stay English, as the client gives them.
--
-- What it changes, and puts back at the end or on Stop: the addon's
-- language (the one found is kept in PartoutProbeDB.tableau, so a /reload
-- on the way loses nothing) and the finder's own scale (a /reload resets
-- it). The demo ends with the procedure, its form closed first. Every queued
-- action acts only on the demo the current setup started (Publier.lua's
-- rule): a setup drops what an earlier one still had queued.
--
-- The log holds our own strings and the demo's invented guildmates, never
-- the player's characters.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local L = NS.lib
local get = L.get
local function say(msg) Probe:Say("tableau: " .. msg) end

local SETTLE = 2                 -- s: the demo's group change (1 s debounce) and the deferred redraws (0.5 s)
local OPEN_DELAY = 0.5           -- s: the demo opens the finder; the page shows a frame later
local ARRIVALS = 9               -- s: publishing brings the demo's three applicants (the last 7.5 s after)
local ARRIVALS_RAID = 13         -- s: a raid's five (the last 11.5 s after)
local MC = 839                   -- Molten Core: the demo's raid menu lists every raid at any level
local SCALES = { 0.64, 0.8, 1.0 }
local LANGS = { "fr", "en" }

local G = { readyAt = nil, scale = nil, src = nil, gen = 0, obs = {} }

local function pp() return get("ParsePartout") end
local function slash(args) SlashCmdList.PARSEPARTOUT(args) end
local function demoSource()
    local P = pp()
    local D = P and P.GroupesDemo
    return D and D.Active() and D.Source() or nil
end
local function onDemo() return G.src ~= nil and demoSource() == G.src end
local NOT_ON_DEMO = "not done: the probe's demo isn't running (Back to its setup, or Stop)"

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

local function setScale(target)
    local lf = get("LFGParentFrame")
    if not lf then return "no finder" end
    G.scale = G.scale or lf:GetScale()
    lf:SetScale(target / UIParent:GetEffectiveScale())
    return string.format("effective %.2f", lf:GetEffectiveScale())
end

local function panelT() return pp().GroupesPanel._test end

-- The board as drawn: our own strings and the demo's invented names only.
local function snapshot()
    local P = pp()
    local T = panelT()
    local lf = get("LFGParentFrame")
    local kinds = {}
    for _, key in ipairs(T.shown()) do
        local r = T.rows()[key]
        if r and r.el then kinds[r.el.kind] = (kinds[r.el.kind] or 0) + 1 end
    end
    local parts = {}
    for k, n in pairs(kinds) do parts[#parts + 1] = k .. "=" .. n end
    table.sort(parts)
    local panel = T.panel()
    local tip1 = get("GameTooltipTextLeft1")
    return string.format("scale %.2f | language %s | mode %s | rows %s | scroll %.0f | tooltip %s",
        lf and lf:GetEffectiveScale() or 0, tostring(P.Locale.Current()), tostring(P.GroupesPanel.Mode()),
        table.concat(parts, " "), panel and panel.scroll:GetVerticalScroll() or 0,
        GameTooltip:IsShown() and tip1 and tostring(tip1:GetText()) or "-")
end

-- Back to how the procedure found it: nothing queued, the language (unset
-- stays unset), the finder's scale, the tooltip; the run's demo, its form
-- closed first.
local function restore()
    G.gen = G.gen + 1
    GameTooltip:Hide()
    local P = pp()
    local found = PartoutProbeDB.tableau
    if found and P then
        P.Settings.SetLanguage(found.lang or "auto")
        if not found.lang then rawset(P.db, "language", nil) end
    end
    PartoutProbeDB.tableau = nil
    local lf = get("LFGParentFrame")
    if G.scale and lf then lf:SetScale(G.scale) end
    G.scale = nil
    if P and onDemo() then
        P.GroupesForm.Close()
        P.GroupesDemo.Stop()
    end
    return "restored"
end

-- A demo scenario in a language at a scale, then `more` once the page shows.
-- The page may stay shown from one demo to the next: what the last state
-- left open (a form, an application, the scroll) is closed first.
local function start(args, lang, scale, more, wait)
    G.gen = G.gen + 1
    GameTooltip:Hide()
    local P = pp()
    if onDemo() then P.GroupesForm.Close() end
    local v = P.GroupesPanel._view
    v.open, v.applyNote, v.applyError, v.applyRole = nil, "", nil, nil
    P.Settings.SetLanguage(lang)
    slash("demo " .. args)
    G.src = demoSource()
    if not G.src then return "not done: the demo didn't start (dev build, board on, Parse Partout, out of combat?)" end
    setScale(scale)
    after(OPEN_DELAY, function()
        local panel = panelT().panel()
        if panel then panel.scroll:SetVerticalScroll(0) end
        if more then more() end
    end)
    ready(OPEN_DELAY + (wait or SETTLE))
    return string.format("/pp demo %s, %s, %.2f", args, lang, scale)
end

-- The first listing the player can apply to, as drawn.
local function joinableRow()
    local T = panelT()
    for _, key in ipairs(T.shown()) do
        local r = T.rows()[key]
        local el = r and r.el
        if el and el.kind == "listing" and not el.leading and not el.l.app and el.l.eligible then return r end
    end
end
-- The listing row with the longest note: its tooltip holds the whole text.
local function longestNoteRow()
    local T = panelT()
    local best, bestLen
    for _, key in ipairs(T.shown()) do
        local r = T.rows()[key]
        local el = r and r.el
        local n = el and el.kind == "listing" and #(el.l.note or "") or 0
        if n > 0 and (not bestLen or n > bestLen) then best, bestLen = r, n end
    end
    return best
end
local function hover(frame)
    local fn = frame and frame:GetScript("OnEnter")
    if fn then fn(frame, true) end
end
-- minLevel: nil keeps the activity's suggestion (60 for a raid, which few
-- invented guildmates reach), 0 asks none.
local function publish(activity, submit, minLevel)
    local P = pp()
    P.GroupesForm.OpenPublish(false)
    if activity then
        local f = P.GroupesForm._test.form()
        f.activity, f.minLevel = activity, minLevel
        P.GroupesForm.Draw()
    end
    if submit then after(0.5, function() P.GroupesForm.Submit() end) end
end

-- The availability panel's instance menu, as the client laid it out: its
-- right end inside the panel (it once ran past the finder).
local function fitAvail()
    local f = pp().GroupesForm._test.ui().avail
    local l, r, pr = f.inst:GetLeft(), f.inst:GetRight(), f:GetRight()
    if not (f.inst:IsShown() and l and r and pr) then return true, "the instance's menu not laid out" end
    return r <= pr + 0.5, string.format("the instance's menu %.0f wide, its right end %.0f inside the panel", r - l, pr - r)
end

-- The states, each a V3 frame (or the quatre demo, or the availability).
local STATES = {
    { label = "1 browsing", args = "" },
    { label = "2 applying", args = "", more = function()
          local r = joinableRow()
          if r then pp().GroupesPanel.ClickListing(r, "LeftButton") else say("no listing to apply to") end
      end },
    { label = "15 long board", args = "", more = function()
          local panel = panelT().panel()
          local range = math.max(0, (panel.content:GetHeight() or 0) - (panel.scroll:GetHeight() or 0))
          panel.scroll:SetVerticalScroll(range)
      end },
    { label = "17 long texts", args = "", more = function() hover(longestNoteRow()) end },
    { label = "9 publishing", args = "groupe", more = function() publish() end },
    { label = "quatre", args = "quatre", more = function() publish() end },
    { label = "10 leader", args = "groupe", more = function() publish(nil, true) end, wait = ARRIVALS },
    { label = "11 raid", args = "raid", more = function() publish(MC, true, 0) end, wait = ARRIVALS_RAID },
    { label = "available", args = "", more = function() pp().GroupesForm.OpenAvail(false) end, fit = function() return fitAvail() end },
}

local function setup(st, lang, scale)
    return {
        text = string.format("Setting up %s (%s, %.2f).", st.label, lang, scale),
        auto = true,
        run = function() return start(st.args, lang, scale, st.more, st.wait) end,
        leave = function(outcome) if outcome == "stopped" then restore() end end,
    }
end
local function settle(st, lang, scale)
    local label = string.format("%s %s %.2f", st.label, lang, scale)
    return {
        text = "Settling, then a screenshot (" .. label .. ").",
        wait = function()
            if not G.readyAt then return false, "not set up: press Back, then Run" end
            if GetTime() < G.readyAt then return false, "settling" end
            if not onDemo() then return false, NOT_ON_DEMO end
            if not pp().FinderTab.IsShown() then return false, "the board isn't shown" end
            G.readyAt = nil
            local s = snapshot()
            if st.fit then
                local ok, d = st.fit()
                s = s .. " | fit " .. (ok and "ok" or "OUT") .. ": " .. d
            end
            G.obs[label] = s
            say(label .. ": " .. s)
            return true, s
        end,
        check = function()
            local s = G.obs[label]
            return s ~= nil and not s:find("| fit OUT", 1, true), s or "nothing observed: the board wasn't shown"
        end,
        timeout = 25,
        screenshot = "tableau " .. label,
        leave = function(outcome)
            G.obs[label] = nil
            GameTooltip:Hide()
            if outcome == "stopped" then restore() end
        end,
    }
end

local function preflight()
    G.readyAt, G.scale, G.src, G.obs = nil, nil, nil, {}
    local P = pp()
    if not P then return false, "Parse Partout isn't loaded" end
    local db = get("ParsePartoutDB")
    PartoutProbeDB.tableau = PartoutProbeDB.tableau or { lang = db and rawget(db, "language") or false }
    local home = P.Roster.Home()
    return P.IsDev() == true and P.GroupesDemo ~= nil and P.GroupesLive.On() and home == true and not InCombatLockdown(),
        "dev " .. tostring(P.IsDev()) .. ", board " .. tostring(P.GroupesLive.On()) .. ", Parse Partout " .. tostring(home)
        .. ", language " .. tostring(PartoutProbeDB.tableau.lang or "unset") .. ", combat " .. tostring(InCombatLockdown())
end

local steps = {
    title = "Group board (#6): the board beside the V3 frames, in two languages at three scales",
    rev = 1,
    { text = "Out of combat, in Parse Partout, a dev build (deploy -Probe). Press Next and watch: each state is set up, then screenshotted, about 5 s each (48 in all). Type in the Note box anything that looks wrong; Stop puts everything back.\nThe language is the addon's: on an English client the instance names stay English.",
      auto = true, run = preflight, check = preflight },
}
for _, scale in ipairs(SCALES) do
    for _, lang in ipairs(LANGS) do
        for _, st in ipairs(STATES) do
            steps[#steps + 1] = setup(st, lang, scale)
            steps[#steps + 1] = settle(st, lang, scale)
        end
    end
end
steps[#steps + 1] = { text = "Putting the language and the finder's scale back, ending the demo.", auto = true, run = restore }
steps[#steps + 1] = { text = "In the screenshots, did anything overlap, get cut or look out of place? (the Note box for which)", ask = true }
steps[#steps + 1] = { text = "Type /reload to save the results.", reload = true }
Probe:Steps("tableau", steps)

NS._test.tableau = { steps = steps, preflight = preflight, restore = restore, snapshot = snapshot, G = G,
    STATES = STATES, fitAvail = fitAvail, onDemo = onDemo, joinableRow = joinableRow, longestNoteRow = longestNoteRow }
