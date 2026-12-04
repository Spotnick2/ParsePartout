-- PartoutProbe, Alertes.lua: PR D's acceptance run on two clients (#6,
-- docs/GROUPES.md's "Two clients"): the live board, the owner's two
-- accounts, both in Parse Partout with the probe (deploy -Probe serves both:
-- they share the AddOns folder). Client A leads, client B applies; each runs
-- its own procedure, and each step waits on what its own client has, so
-- the two panels keep in step without talking to each other.
--   A: /fp steps partout chef        B: /fp steps partout candidat
--
-- What is measured on A: the applicant's line (the [Voir] links the board
-- made), the count on the minimap button and its tooltip line, [Voir] and
-- the button's clicks opening the board at B's row (the panel's pin) and
-- clearing the count, one line for an application made twice, the combat
-- refusal (optional), Refuser, an invited row without Inviter, the join
-- filling a one-spot listing, Republier sending nothing, the kill switch
-- clearing every count. On B: A's listing counted until B's board shows it,
-- the answers (a refusal, an invite) counted, the board refilled after a
-- /reload, the availability lowered on joining, A's listing ended by the
-- switch, hidden when A logs off and gone at its expiry.
-- Only the sound and the whisper are asked. The log holds our own strings,
-- GUIDs and the board's ids, never a name.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local L = NS.lib
local get = L.get
local function say(msg) Probe:Say("alertes: " .. msg) end

local G = { prints = {}, hooked = false }

local function pp() return get("ParsePartout") end
local function core() local P = pp(); return P and P.GroupesLive.Core() end
-- The board's model, or an empty one while the core isn't there yet (the
-- roster unread after a /reload).
local function model()
    local c = core()
    return c and c.Model() or { listings = {}, flags = {}, apps = {} }
end
local function count() return pp().GroupesLive.Count() end
local function T(s) return pp().L(s) end
local function boardShown() return pp().FinderTab.IsShown() == true end
local function pin() return pp().GroupesPanel._view.pin end
-- The [Voir] links the board made since the switch last turned: one per line.
local function lines()
    local n = 0
    for _ in pairs(pp().GroupesLive._test.links()) do n = n + 1 end
    return n
end
local function shownText(fs) return fs and fs:IsShown() and tostring(fs:GetText()) or "" end
local function mapCount() return shownText(pp().MinimapButton._test.countText()) end
local function tabCount()
    local tab = pp().FinderTab._test.tab()
    return shownText(tab and tab.count)
end
local function grouped()
    local ok, v = pcall(get("IsInGroup") or error)
    return ok and v == true
end
local function live(l) return l ~= nil and not l.ended end
-- A join lowers the availability after GroupesLive's group debounce (1 s),
-- and the leader hears its LX after that: a join's step waits for it, up to
-- 10 s, before its check judges (the first rerun checked the same instant).
local function flagSettled(gone)
    if gone() then G.joinAt = nil; return true end
    G.joinAt = G.joinAt or GetTime()
    if GetTime() - G.joinAt >= 10 then G.joinAt = nil; return true end
    return false
end
-- The switch: off, and every badge gone. The badges before the click are
-- recorded, so a step whose badges were already blank says it showed no
-- clearing (Codex on 1ebeeaa); the clearing itself is test_groupes_alerts'.
local function switchOff()
    G.badges = { mapCount(), tabCount() }
    pp().Settings.SetGroupBoard(false)
    return string.format("off; before: button %q, tab %q", G.badges[1], G.badges[2])
end
local function switchOffCheck()
    local c, b = count(), G.badges or { "", "" }
    local shown = b[1] ~= "" or b[2] ~= ""
    return not pp().GroupesLive.On() and c.n == 0 and mapCount() == "" and tabCount() == "",
        string.format("on %s, count %d, button %q, tab %q; before: button %q, tab %q%s", tostring(pp().GroupesLive.On()),
            c.n, mapCount(), tabCount(), b[1], b[2], shown and "" or " (nothing shown before: no clearing seen)")
end
local function flagOf(guid)
    for _, f in ipairs(model().flags) do
        if f.guid == guid then return f end
    end
end

-- Parse Partout's own lines (the combat refusal): API.Print, hooked once.
local function hookPrint()
    if G.hooked then return end
    G.hooked = true
    hooksecurefunc(pp().API, "Print", function(msg) G.prints[#G.prints + 1] = tostring(msg) end)
end
local function printedSince(mark, text)
    for i = mark + 1, #G.prints do
        if G.prints[i]:find(text, 1, true) then return true end
    end
    return false
end

local function common()
    local P = pp()
    if not P then return false, "Parse Partout isn't loaded" end
    hookPrint()
    local home, on = P.Roster.Home() == true, P.GroupesLive.On()
    return home and on and not InCombatLockdown() and not grouped(),
        "Parse Partout " .. tostring(home) .. ", board " .. tostring(on) .. ", combat " .. tostring(InCombatLockdown())
        .. ", in a group " .. tostring(grouped())
end

--------------------------------------------------------------------------------
-- A: the leader
--------------------------------------------------------------------------------

local function applicantOf(guid, listingId)
    local mine = model().mine
    if not (live(mine) and (not listingId or mine.id == listingId)) then return nil end
    for _, a in ipairs(mine.applicants) do
        if a.guid == guid then return a end
    end
end
local function pendingTarget()
    for _, t in ipairs(count().targets) do
        if t.what == "applicant" then return t end
    end
end

local function chefPreflight()
    local ok, why = common()
    local P = pp()
    local m = model()
    local chat, sound = P.db.groupChat ~= false, P.db.groupSound ~= false
    G.base = lines()
    ok = ok and chat and sound and not live(m and m.mine)
    return ok, why .. ", line " .. tostring(chat) .. ", sound " .. tostring(sound) .. ", listing " .. tostring(live(m and m.mine))
end

-- The minimap button's tooltip, shown as the pointer would (the
-- screenshot), its lines read from the data object the button shows.
local function buttonTip()
    local LibStub = get("LibStub")
    local icon = LibStub and LibStub("LibDBIcon-1.0", true)
    local button = icon and icon:GetMinimapButton("ParsePartout")
    local fn = button and button:GetScript("OnEnter")
    local obj = button and button.dataObject
    if not (fn and obj and obj.OnTooltipShow) then return "no minimap button" end
    fn(button)
    local out = {}
    obj.OnTooltipShow({ AddLine = function(_, text) out[#out + 1] = tostring(text) end })
    G.tip = table.concat(out, " | ")
    return G.tip
end

local chef = {
    title = "Group board (#6), client A: the leader's alerts and counts (PR D's acceptance run)",
    rev = 1,
    { text = "Both accounts in Parse Partout, solo, each with the probe (deploy -Probe once: they share the AddOns folder).\nThis is A, the leader: start /fp steps partout candidat on B now. Each panel says when to act on the other.\nThe line and the sound must be on (Options, Groupes).",
      auto = true, run = chefPreflight, check = chefPreflight },
    { text = "Post a listing: /pp groupes, Publier une annonce, a dungeon B can join (no minimum above B's level), at least one spot in a role B's class can take, then Publier.\nClose the finder.",
      wait = function()
          local m = model()
          if not live(m and m.mine) then return false, "no listing yet" end
          if boardShown() then return false, "close the finder" end
          G.id1 = m.mine.id
          return true, "listing " .. tostring(G.id1)
      end, timeout = 600 },
    { text = "Wait: B applies (B's panel).",
      wait = function()
          local t = pendingTarget()
          if not t then return false, "no applicant yet" end
          G.b, G.tok1 = t.guid, t.token
          return true, "applicant " .. tostring(G.b)
      end, timeout = 600,
      check = function()
          local n = count().n
          return lines() == G.base + 1 and mapCount() == tostring(n) and n >= 1,
              string.format("lines %d, button %q, count %d", lines() - G.base, mapCount(), n)
      end,
      screenshot = "chef applicant line" },
    { text = "Did the line \"... postule comme ... [Voir]\" come with the ready-check sound?", ask = true },
    { text = "The minimap button's tooltip, as the pointer shows it.", auto = true, run = buttonTip,
      check = function()
          local t = G.tip or ""
          return t:find(T("TIP_GROUPS_NEW1"), 1, true) ~= nil and t:find(T("TIP_CLICK_LEFT_NEW"), 1, true) ~= nil, t
      end,
      screenshot = "chef button tooltip",
      leave = function() GameTooltip:Hide() end },
    { text = "Click [Voir] in that chat line with the RIGHT mouse button.",
      wait = function()
          if not boardShown() then return false, "the board isn't shown" end
          if pin() ~= G.tok1 then return false, "not at B's row" end
          if count().n ~= 0 then return false, "count " .. count().n end
          return true, "at B's row, count 0"
      end, timeout = 300, screenshot = "chef voir" },
    { text = "Close the finder. On B: Retirer, then Postuler again (B's panel). Wait here.",
      wait = function()
          if boardShown() then return false, "close the finder" end
          local a = applicantOf(G.b)
          if not (a and a.outcome == "pending") then return false, "waiting for B's new application" end
          local tok = pp().Groupes.ApplicantToken(a)
          if tok == G.tok1 then return false, "waiting for B's new application" end
          G.tok2 = tok
          return true, "a new application"
      end, timeout = 600,
      check = function()
          local c = count()
          return lines() == G.base + 1 and c.applicants == 1 and mapCount() == "1",
              string.format("lines %d, applicants %d, button %q", lines() - G.base, c.applicants, mapCount())
      end },
    { text = "Left-click the minimap button.",
      wait = function()
          if not boardShown() then return false, "the board isn't shown" end
          if pin() ~= G.tok2 then return false, "not at B's row" end
          if count().n ~= 0 then return false, "count " .. count().n end
          return true, "at B's row, count 0"
      end, timeout = 300, screenshot = "chef button click" },
    { text = "Close the finder, then Shift + left-click the minimap button.",
      when = function() G.closed = false; return true end,
      wait = function()
          if not boardShown() then G.closed = true; return false, "waiting for the board" end
          if not G.closed then return false, "close the finder first" end
          return pin() == nil, "the board, no target"
      end, timeout = 300 },
    { text = "Close the finder, then left-click the minimap button: nothing is new, so the directory opens.",
      wait = function()
          local w = get("ParsePartoutWindow")
          return w ~= nil and w:IsShown() and not boardShown(), "waiting for the directory"
      end, timeout = 300,
      check = function() return count().n == 0, "count " .. count().n end },
    { text = "Optional (Skip if no enemy is near): close the directory, enter combat, then click [Voir] in the chat line.\nExpected: the finder stays closed, a line says it doesn't open in combat.",
      when = function() G.mark = #G.prints; return true end,
      wait = function()
          if printedSince(G.mark, T("GROUPS_COMBAT")) then return true, "refused with the line" end
          return false, InCombatLockdown() and "in combat: click [Voir]" or "enter combat"
      end, timeout = 600,
      check = function()
          local f = get("LFGParentFrame")
          return not (f and f:IsShown()), "finder shown " .. tostring(f and f:IsShown())
      end },
    { text = "Out of combat: open the board (/pp groupes) and click Refuser on B's row.",
      wait = function()
          local m = model()
          if not live(m and m.mine) then return false, "no listing" end
          local a = applicantOf(G.b)
          return a == nil, a and ("B's row: " .. tostring(a.outcome)) or "refused"
      end, timeout = 600 },
    { text = "Retirer l'annonce on Mon groupe. Then post a new listing seeking ONE spot only, in the role B will apply as (the other roles at 0), and close the finder.\nB's panel then reloads B and makes B available.",
      wait = function()
          local m = model()
          local mine = m and m.mine
          if not live(mine) or mine.id == G.id1 then return false, "waiting for the new listing" end
          local n = mine.need
          if (n.t or 0) + (n.h or 0) + (n.d or 0) ~= 1 then return false, "one spot only, please (Modifier)" end
          if boardShown() then return false, "close the finder" end
          G.id2 = mine.id
          return true, "listing " .. tostring(G.id2)
      end, timeout = 600 },
    { text = "Wait: B reloads, then makes itself available (B's panel).",
      wait = function()
          local m = model()
          for _, f in ipairs(m and m.flags or {}) do
              if f.guid == G.b and not f.hidden then return true, "B available" end
          end
          return false, "waiting for B's availability"
      end, timeout = 900, screenshot = "chef b available" },
    { text = "Open the board: in Joueurs disponibles, click B's row. The whisper box opens on B: type test, press Enter.",
      event = "CHAT_MSG_WHISPER_INFORM", shapeOnly = true },
    { text = "Close the finder. Wait: B applies to the new listing (B's panel).",
      wait = function()
          if boardShown() then return false, "close the finder" end
          local a = applicantOf(G.b, G.id2)
          if not (a and a.outcome == "pending") then return false, "waiting for B's application" end
          G.tok3 = pp().Groupes.ApplicantToken(a)
          return true, "B applied"
      end, timeout = 600,
      check = function()
          return lines() == G.base + 2 and mapCount() == "1", string.format("lines %d, button %q", lines() - G.base, mapCount())
      end,
      screenshot = "chef second applicant" },
    { text = "Open the board and click Inviter on B's row. Don't accept on B yet.",
      wait = function()
          local a = applicantOf(G.b, G.id2)
          if not (a and a.outcome == "invited") then return false, "waiting for the invite" end
          local r = pp().GroupesPanel._test.rows()[G.tok3]
          if not (r and r.invite) then return false, "B's row isn't drawn" end
          return true, "invited, Inviter shown " .. tostring(r.invite:IsShown())
      end, timeout = 600,
      check = function()
          local r = pp().GroupesPanel._test.rows()[G.tok3]
          return r ~= nil and not r.invite:IsShown(), "an invited row has no Inviter"
      end,
      screenshot = "chef invited" },
    { text = "On B: accept the game's invite. The one spot taken, the listing fills.",
      wait = function()
          local m = model()
          local mine = m and m.mine
          if not grouped() then return false, "waiting for the group" end
          if not (mine ~= nil and mine.ended == "f") then return false, "listing " .. tostring(mine and mine.ended or "live") end
          return flagSettled(function() return flagOf(G.b) == nil end), "filled: waiting for B's availability to lower"
      end, timeout = 600,
      check = function()
          for _, f in ipairs(model().flags) do
              if f.guid == G.b then return false, "B still available" end
          end
          return true, "B's availability lowered on joining"
      end,
      screenshot = "chef filled" },
    { text = "Click Republier l'annonce: the form opens filled in. Look at it, then click Annuler.",
      when = function() G.republished = false; return true end,
      wait = function()
          local P = pp()
          local f = P.GroupesForm._test.form()
          if P.GroupesPanel.Mode() == "publish" then
              if f and f.restored then G.republished = true end
              return false, "the form is open"
          end
          return G.republished, G.republished and "cancelled" or "waiting for the form"
      end, timeout = 600,
      check = function()
          local mine = model().mine
          return mine ~= nil and mine.id == G.id2 and mine.ended == "f", "nothing posted: listing " .. tostring(mine and mine.id)
      end },
    { text = "Post a listing again (any spots; you lead the group), then close the finder.",
      wait = function()
          local m = model()
          local mine = m and m.mine
          if not live(mine) or mine.id == G.id2 then return false, "waiting for the listing" end
          if boardShown() then return false, "close the finder" end
          G.id3 = mine.id
          return true, "listing " .. tostring(G.id3)
      end, timeout = 600 },
    { text = "Press Turn off: the board's switch off, with the listing live. Every count goes; B sees the listing end.",
      button = "Turn off", run = switchOff,
      screenshot = "chef switch off",
      check = switchOffCheck },
    { text = "When B's panel has seen the listing end, press Turn on.",
      button = "Turn on", run = function() pp().Settings.SetGroupBoard(true); return "on" end,
      check = function() return pp().GroupesLive.On(), "on" end },
    { text = "Leave the group.", wait = function() return not grouped(), "waiting" end, timeout = 300 },
    { text = "Post a listing once more, then close the finder.",
      wait = function()
          local m = model()
          local mine = m and m.mine
          if not live(mine) or mine.id == G.id3 then return false, "waiting for the listing" end
          return not boardShown(), "close the finder"
      end, timeout = 600 },
    { text = "Press Finish, then log this character out and stay out: B's panel waits for the listing to be hidden, then gone (about 7 min). Logging out saves the results." },
}

--------------------------------------------------------------------------------
-- B: the applicant
--------------------------------------------------------------------------------

-- What survives B's /reload (G doesn't).
local function memo() PartoutProbeDB.alertes = PartoutProbeDB.alertes or {}; return PartoutProbeDB.alertes end
local function leaderListing()
    local s = memo()
    for _, l in ipairs(model().listings) do
        if l.guid == s.leader then return l end
    end
end
local function myApp()
    local l = leaderListing()
    return l and l.app, l
end

local function candidatPreflight()
    PartoutProbeDB.alertes = {}
    local ok, why = common()
    local m = model()
    local open = 0
    for _, a in ipairs(m and m.apps or {}) do
        if a.state == "sent" or a.state == "invited" then open = open + 1 end
    end
    ok = ok and not live(m and m.mine) and not live(m and m.myFlag) and open == 0
    return ok, why .. ", listing " .. tostring(live(m and m.mine)) .. ", available " .. tostring(live(m and m.myFlag))
        .. ", open applications " .. open
end

local candidat = {
    title = "Group board (#6), client B: the applicant's counts (PR D's acceptance run)",
    rev = 1,
    { text = "This is B, the applicant: A runs /fp steps partout chef. B in Parse Partout, solo, no listing, not available.",
      auto = true, run = candidatPreflight, check = candidatPreflight },
    { text = "Keep the finder closed. Wait: A posts a listing (A's panel).",
      wait = function()
          for _, t in ipairs(count().targets) do
              if t.what == "listing" then
                  for _, l in ipairs(model().listings) do
                      if l.key == t.key then
                          local s = memo()
                          s.leader, s.id1 = l.guid, l.id
                          return true, "A's listing " .. tostring(l.id)
                      end
                  end
              end
          end
          return false, "no listing counted yet"
      end, timeout = 900,
      check = function() return mapCount() ~= "", "button " .. mapCount() end,
      screenshot = "candidat listing counted" },
    { text = "Open the board (Shift + left-click the minimap button): A's listing shows, the count goes.",
      wait = function()
          if not boardShown() then return false, "the board isn't shown" end
          return count().n == 0, "count " .. count().n
      end, timeout = 300 },
    { text = "Click A's listing: a role, a note, then Postuler.",
      wait = function()
          local app = myApp()
          if not (app and app.state == "sent") then return false, "waiting for the application" end
          memo().op1 = app.op
          return true, "applied"
      end, timeout = 600 },
    { text = "Wait until A's panel asks for it (after A's [Voir] click): Retirer on your application, then Postuler again.",
      wait = function()
          local app = myApp()
          return app ~= nil and app.state == "sent" and app.op ~= memo().op1, "waiting for the new application"
      end, timeout = 900 },
    { text = "Close the finder. Wait: A refuses (A's panel).",
      wait = function()
          if boardShown() then return false, "close the finder" end
          return count().answers >= 1, "waiting for A's answer"
      end, timeout = 900,
      check = function() return mapCount() ~= "", "button " .. mapCount() end,
      screenshot = "candidat refused counted" },
    { text = "Open the board: the answer shows on its row (Refusée). The count goes.",
      wait = function()
          if not boardShown() then return false, "the board isn't shown" end
          return count().n == 0, "count " .. count().n
      end, timeout = 300 },
    { text = "Close the finder. Wait: A posts a listing with one spot (A's panel).",
      wait = function()
          local l = leaderListing()
          if not (l and l.id ~= memo().id1) then return false, "waiting for A's new listing" end
          memo().id2 = l.id
          return true, "listing " .. tostring(l.id)
      end, timeout = 900 },
    { text = "Reload now: the board refills from the guild after a /reload.", reload = true },
    { text = "Wait: A's listing back on the board (the query after the /reload).",
      wait = function()
          local l = leaderListing()
          return l ~= nil and l.id == memo().id2, "waiting for A's listing"
      end, timeout = 300 },
    { text = "Open the board: Me rendre disponible, any activity, your roles, then confirm. Close the finder.",
      wait = function()
          local m = model()
          if not live(m.myFlag) then return false, "not available yet" end
          return not boardShown(), "close the finder"
      end, timeout = 600, screenshot = "candidat available" },
    { text = "Wait: A whispers you (A's panel). Did A's whisper arrive?", ask = true },
    { text = "Open the board, click A's listing and Postuler, as the role it seeks. Close the finder.",
      wait = function()
          local app = myApp()
          if not (app and app.state == "sent") then return false, "waiting for the application" end
          return not boardShown(), "close the finder"
      end, timeout = 600 },
    { text = "Wait: A invites (A's panel). Don't accept yet.",
      wait = function()
          local app = myApp()
          return app ~= nil and app.state == "invited" and count().answers >= 1, "waiting for the invite"
      end, timeout = 900,
      check = function() return mapCount() ~= "", "button " .. mapCount() end,
      screenshot = "candidat invited counted" },
    { text = "Accept the game's invite.",
      wait = function()
          if not grouped() then return false, "waiting for the group" end
          return flagSettled(function() return not live(model().myFlag) end), "in the group: waiting for the availability to lower"
      end, timeout = 300,
      check = function()
          local f = model().myFlag
          return not live(f), "availability lowered on joining: " .. tostring(not live(f))
      end },
    { text = "Wait: A posts again, then turns its board off (A's panel). The listing ends here.",
      when = function() G.sawId3 = nil; return true end,
      wait = function()
          local l = leaderListing()
          if l and l.id ~= memo().id2 then G.sawId3 = l.id; return false, "A's listing live: waiting for the switch" end
          if not G.sawId3 then return false, "waiting for A's listing" end
          return l == nil, "ended"
      end, timeout = 900, screenshot = "candidat switch ended" },
    { text = "Leave the group (or wait for A to). Wait: A posts once more, then logs out (A's panel). A's listing is hidden once A reads offline.",
      when = function() G.sawId4 = nil; return true end,
      wait = function()
          local l = leaderListing()
          if l and l.id ~= G.sawId3 then G.sawId4 = l.id end
          if not G.sawId4 then return false, "waiting for A's listing" end
          return l ~= nil and l.id == G.sawId4 and l.hidden == true, "waiting for A to read offline"
      end, timeout = 900 },
    { text = "Wait: A's listing gone at its expiry (7 min after A's last message).",
      wait = function()
          local l = leaderListing()
          return l == nil, "hidden, waiting for its expiry"
      end, timeout = 600 },
    { text = "Type /reload to save the results.", reload = true },
}

--------------------------------------------------------------------------------
-- The rerun (2026-12-04): only what the first run didn't see, on the same two
-- clients. A: /fp steps partout chef2     B: /fp steps partout candidat2
-- B's refusal counted with its finder closed; B's availability (its panel
-- measured, then raised and seen on A); A posting again while leading after a
-- filled listing; A's switch ending the listing on B; A's logoff hiding it.
-- An auto-accepted invite is fine: B joining at once is all the rerun needs.
-- Where the first run stalled with no trace, the step logs what stopped it.
--------------------------------------------------------------------------------

G.said = {}
-- A diagnostic, once per change: the log keeps it when a step is finished by hand.
local function sayChange(key, text)
    if G.said[key] ~= text then G.said[key] = text; say(text) end
end
local function needOf(mine)
    local n = mine and mine.need or {}
    return (n.t or 0) + (n.h or 0) + (n.d or 0)
end
local function firstPending(listingId)
    local mine = model().mine
    if not (live(mine) and mine.id == listingId) then return nil end
    for _, a in ipairs(mine.applicants) do
        if a.outcome == "pending" then return a end
    end
end
-- The publish form as drawn: what would stop Publier.
local function publishState()
    local P = pp()
    if P.GroupesPanel.Mode() ~= "publish" then return nil end
    local f = P.GroupesForm._test.ui().publish
    return string.format("form open: Publier %s, explain %q, error %q, tip %q",
        f.foot.go:IsEnabled() and "enabled" or "DISABLED", tostring(f.explain:GetText() or ""),
        tostring(f.error:GetText() or ""), tostring(f.foot.go.tip or ""))
end
-- The availability panel as drawn: its error line, and its instance menu
-- inside it (it once ran past the finder).
local function availPanel() return pp().GroupesForm._test.ui().avail end
local function availError()
    local f = availPanel()
    return f and f:IsShown() and tostring(f.error:GetText() or "") or ""
end
local function availFit()
    local f = availPanel()
    local l, r, pr = f.inst:GetLeft(), f.inst:GetRight(), f:GetRight()
    if not (f.inst:IsShown() and l and r and pr) then return true, "the instance's menu not laid out" end
    return r <= pr + 0.5, string.format("the instance's menu %.0f wide, its right end %.0f inside the panel", r - l, pr - r)
end

local function chef2Preflight()
    local ok, why = common()
    local live1 = live(model().mine)
    G.id1, G.id2, G.id3, G.b, G.said = nil, nil, nil, nil, {}
    return ok and not live1, why .. ", listing " .. tostring(live1)
end
-- A listing of one spot, posted and the finder closed: its id, else why not.
local function oneSpot(notId)
    local mine = model().mine
    if not live(mine) or (notId and mine.id == notId) then return nil, "waiting for the listing" end
    if needOf(mine) ~= 1 then return nil, "one spot only, please (Modifier)" end
    if boardShown() then return nil, "close the finder" end
    return mine.id
end

local chef2 = {
    title = "Group board (#6), client A: the rerun (what the first run didn't see)",
    rev = 1,
    { text = "This is A, the leader. Both accounts in Parse Partout, solo, no listing. Start /fp steps partout candidat2 on B now: each panel says when to act on the other.",
      auto = true, run = chef2Preflight, check = chef2Preflight },
    { text = "Post a listing seeking ONE spot, in the role B applies as, in a dungeon B can join (/pp groupes, Publier une annonce). Then close the finder.",
      wait = function()
          local id, why = oneSpot()
          if not id then return false, why end
          G.id1 = id
          return true, "listing " .. tostring(id)
      end, timeout = 600 },
    { text = "Wait: B applies (B's panel).",
      wait = function()
          local a = firstPending(G.id1)
          if not a then return false, "waiting for B's application" end
          G.b = a.guid
          return true, "applicant " .. tostring(a.guid)
      end, timeout = 600 },
    { text = "Look at B first: its finder CLOSED, its panel at \"Keep the finder closed. Wait: A refuses\". Then here: /pp groupes and Refuser on B's row.",
      wait = function()
          if not live(model().mine) then return false, "no listing" end
          local a = applicantOf(G.b)
          return a == nil, a and ("B's row: " .. tostring(a.outcome)) or "refused"
      end, timeout = 600 },
    { text = "Click Retirer l'annonce. Then wait: B makes itself available (B's panel).",
      wait = function()
          if live(model().mine) then return false, "Retirer l'annonce first" end
          for _, f in ipairs(model().flags) do
              if f.guid == G.b and not f.hidden then return true, "B available" end
          end
          return false, "waiting for B's availability"
      end, timeout = 900, screenshot = "chef2 b available" },
    { text = "Post a new listing seeking ONE spot, in the role B applies as. Then close the finder.",
      wait = function()
          local id, why = oneSpot(G.id1)
          if not id then return false, why end
          G.id2 = id
          return true, "listing " .. tostring(id)
      end, timeout = 600 },
    { text = "Wait: B applies (B's panel). Then /pp groupes and Inviter on B's row. B accepts (auto-accept is fine).",
      wait = function()
          local mine = model().mine
          if grouped() and mine and mine.id == G.id2 and mine.ended == "f" then
              return flagSettled(function() return flagOf(G.b) == nil end), "filled: waiting for B's availability to lower"
          end
          local a = applicantOf(G.b, G.id2)
          if a and a.outcome == "pending" then return false, "B applied: click Inviter" end
          if a and a.outcome == "invited" then return false, "invited: waiting for B to join" end
          return false, "waiting for B's application"
      end, timeout = 900,
      check = function()
          for _, f in ipairs(model().flags) do
              if f.guid == G.b then return false, "B still available" end
          end
          return true, "B's availability lowered on joining"
      end,
      screenshot = "chef2 filled" },
    { text = "Post a listing again, leading this group: Republier l'annonce (or Publier une annonce), then Publier. Close the finder.\nIf Publier won't post, leave the form open a few seconds (its state is logged), then press Done.",
      wait = function()
          local st = publishState()
          if st then sayChange("publish", "chef2 posting again: " .. st) end
          local mine = model().mine
          if not live(mine) or mine.id == G.id2 then return false, st or "waiting for the listing" end
          if boardShown() then return false, "close the finder" end
          G.id3 = mine.id
          return true, "listing " .. tostring(G.id3) .. ", in a group of " .. tostring(GetNumGroupMembers())
      end, timeout = 600, screenshot = "chef2 posted again" },
    { text = "When B's panel has your new listing (\"A can press Turn off now\"), press Turn off.",
      button = "Turn off", run = switchOff,
      check = switchOffCheck },
    { text = "When B's panel says the listing ended, press Turn on.",
      button = "Turn on", run = function() pp().Settings.SetGroupBoard(true); return "on" end,
      check = function() return pp().GroupesLive.On(), "on" end },
    { text = "Leave the group, then post a listing once more and close the finder.",
      wait = function()
          if grouped() then return false, "leave the group" end
          local mine = model().mine
          if not live(mine) or mine.id == G.id3 or mine.id == G.id2 then return false, "waiting for the listing" end
          return not boardShown(), "close the finder"
      end, timeout = 600 },
    { text = "When B's panel shows that listing (\"Log A out now\"), press Finish, then log this character out and stay out until B's panel is done." },
}

-- B's rerun memory (kept over an accidental /reload).
local function memo2() PartoutProbeDB.alertes2 = PartoutProbeDB.alertes2 or {}; return PartoutProbeDB.alertes2 end
local function listingOf(guid)
    if not guid then return nil end
    for _, l in ipairs(model().listings) do
        if l.guid == guid then return l end
    end
end
local function candidat2Preflight()
    local ok, why = candidatPreflight()
    PartoutProbeDB.alertes2 = {}
    G.said, G.sawOpen = {}, nil
    return ok, why
end

local candidat2 = {
    title = "Group board (#6), client B: the rerun (what the first run didn't see)",
    rev = 1,
    { text = "This is B, the applicant: A runs /fp steps partout chef2. B in Parse Partout, solo, no listing, not available.",
      auto = true, run = candidat2Preflight, check = candidat2Preflight },
    { text = "Keep the finder closed. Wait: A posts a listing (A's panel).",
      wait = function()
          for _, t in ipairs(count().targets) do
              if t.what == "listing" then
                  for _, l in ipairs(model().listings) do
                      if l.key == t.key then
                          local s = memo2()
                          s.leader, s.id1 = l.guid, l.id
                          return true, "A's listing " .. tostring(l.id)
                      end
                  end
              end
          end
          return false, "no listing counted yet"
      end, timeout = 900,
      check = function() return mapCount() ~= "", "button " .. mapCount() end },
    { text = "/pp groupes, click A's listing, Postuler. Then CLOSE the finder.",
      wait = function()
          local l = listingOf(memo2().leader)
          if not (l and l.app and l.app.state == "sent") then return false, "waiting for the application" end
          return not boardShown(), "close the finder"
      end, timeout = 600 },
    { text = "Keep the finder closed. Wait: A refuses (A's panel).",
      when = function() G.sawOpen = nil; return true end,
      wait = function()
          if boardShown() then G.sawOpen = true end
          local l = listingOf(memo2().leader)
          local app = l and l.app
          if not (app and app.result) then return false, boardShown() and "close the finder" or "waiting for A's answer" end
          return true, "answered: " .. tostring(app.state)
      end, timeout = 900,
      check = function()
          if G.sawOpen then return false, "the finder was open while waiting: the answer may have been seen there" end
          return count().answers >= 1 and mapCount() ~= "", string.format("answers %d, button %q", count().answers, mapCount())
      end,
      screenshot = "candidat2 refused counted" },
    { text = "/pp groupes: the answer shows on its row. The count goes.",
      wait = function()
          if not boardShown() then return false, "the board isn't shown" end
          return count().n == 0, "count " .. count().n
      end, timeout = 300 },
    { text = "Click Me rendre disponible (List myself): Donjon, any instance, your role. Don't confirm yet: the panel is measured.",
      wait = function()
          if pp().GroupesPanel.Mode() ~= "avail" then return false, "waiting for the availability panel" end
          local ok, d = availFit()
          G.fit = { ok, d }
          return true, d
      end, timeout = 300,
      check = function()
          local f = G.fit or {}
          return f[1] == true, f[2] or "not measured"
      end,
      screenshot = "candidat2 availability panel" },
    { text = "Now confirm (List myself), then close the finder.",
      wait = function()
          local err = availError()
          if err ~= "" then sayChange("avail", "candidat2 availability refused: " .. err) end
          if not live(model().myFlag) then return false, err ~= "" and ("refused: " .. err) or "not available yet" end
          return not boardShown(), "close the finder"
      end, timeout = 300 },
    { text = "Wait: A posts a new listing (A's panel). /pp groupes, click it, Postuler, close the finder. A invites you: accept (auto-accept is fine).",
      wait = function()
          local s = memo2()
          local l = listingOf(s.leader)
          if l and l.id ~= s.id1 then s.id2 = l.id end
          if grouped() then
              return flagSettled(function() return not live(model().myFlag) end), "in A's group: waiting for the availability to lower"
          end
          if not s.id2 then return false, "waiting for A's new listing" end
          if l and l.app and l.app.state == "sent" then return false, "applied: waiting for A's invite" end
          return false, "apply to A's new listing"
      end, timeout = 900,
      check = function()
          return not live(model().myFlag), "availability lowered on joining: " .. tostring(not live(model().myFlag))
      end },
    { text = "Wait: A posts again, leading the group (A's panel).",
      wait = function()
          local s = memo2()
          local l = listingOf(s.leader)
          if not (l and l.id ~= s.id1 and l.id ~= s.id2) then return false, "waiting for A's listing" end
          s.id3 = l.id
          return true, "A's listing " .. tostring(l.id)
      end, timeout = 900 },
    { text = "A can press Turn off now (A's panel). Wait: the listing ends here.",
      wait = function()
          local l = listingOf(memo2().leader)
          return not (l and l.id == memo2().id3), "A's listing live: waiting for the switch"
      end, timeout = 600, screenshot = "candidat2 switch ended" },
    { text = "Tell A: Turn on, leave the group, post once more (A's panel). Leave the group here too if A's leaving doesn't. Wait.",
      wait = function()
          local s = memo2()
          local l = listingOf(s.leader)
          if grouped() then return false, "in a group: waiting for it to end" end
          if not (l and l.id ~= s.id3 and l.id ~= s.id2 and l.id ~= s.id1) then return false, "waiting for A's listing" end
          s.id4 = l.id
          return true, "A's listing " .. tostring(l.id)
      end, timeout = 900 },
    { text = "Log A out now (A's panel: Finish, then log out). Wait: A's listing hidden once A reads offline.",
      wait = function()
          local s = memo2()
          local l = listingOf(s.leader)
          if l == nil then return true, "gone" end
          return l.id == s.id4 and l.hidden == true, "waiting for A to read offline"
      end, timeout = 300, screenshot = "candidat2 hidden" },
    { text = "Optional, about 7 min (Skip to stop here): A's listing gone at its expiry.",
      wait = function() return listingOf(memo2().leader) == nil, "hidden, waiting for its expiry" end, timeout = 600 },
    { text = "Type /reload to save the results.", reload = true },
}

Probe:Steps("chef", chef)
Probe:Steps("chef2", chef2)
Probe:Steps("candidat2", candidat2)
Probe:Steps("candidat", candidat)

NS._test.alertes = { chef = chef, candidat = candidat, chef2 = chef2, candidat2 = candidat2, G = G, lines = lines, mapCount = mapCount, tabCount = tabCount,
    chefPreflight = chefPreflight, candidatPreflight = candidatPreflight, buttonTip = buttonTip }
