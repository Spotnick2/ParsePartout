-- PartoutProbe, Banque.lua: what #189's core banks (docs/CORE-BANK.md,
-- section 9) need to know about Forever's guild bank before anything depends
-- on it. AltStable measured only the window's open (its #512): the interaction
-- manager's GuildBanker, no GUILDBANKFRAME_OPENED, and no viewable tab.
--
--   /fp steps partout banque      at a guild vault, Parse Partout's or a core's
--                                 bank guild: the open, every viewable tab
--                                 asked for (cold, then warm), interference
--                                 with the window, a read after it closes, a
--                                 quick close and reopen, what a read costs
--   /fp partout banque [label]    one read now (the tabs already loaded)
--   /fp partout cible <Name>      your character on your OTHER client
--   /fp steps partout murmure     a 40-line addon whisper to it, through
--                                 ChatThrottleLib at BULK, then through a raw
--                                 pacer (one line per 0.5 s); the other client
--                                 counts what arrives (/fp partout recu)
--
-- Never saved or logged: a guild name (only "Parse Partout" or "another
-- guild"), a tab name (only whether it has one), a character name (the whisper
-- target is the owner's own, typed by the owner, and saved only on the sender), an item
-- link. Item IDs and counts only, as a fingerprint per tab. Addon messages go
-- only by WHISPER between the owner's own characters, on the test prefix:
-- never GUILD or a channel.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local show = Probe.Show
local function say(msg) Probe:Say("banque: " .. msg) end

local PREFIX = "ParsePartoutT"
local SLOTS = 98            -- MAX_GUILDBANK_SLOTS_PER_TAB, local in Blizzard_GuildBankUI
local TAB_TIMEOUT = 3       -- s for a queried tab's GUILDBANKBAGSLOTS_CHANGED
local PACE = 0.3            -- s between two tabs of a sweep (the interference sweep is slower)
local KEEP_EVENTS = 300
local LINES, LINE_BYTES = 40, 250
local PACER_GAP = 0.5       -- s: Comm's pacer (Comm.PACE)
local HOME = "Parse Partout"

local EVENTS = { "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE",
    "GUILDBANKFRAME_OPENED", "GUILDBANKFRAME_CLOSED", "GUILDBANKBAGSLOTS_CHANGED", "GUILDBANK_UPDATE_TABS",
    "GUILDBANK_UPDATE_MONEY", "GUILDBANK_ITEM_LOCK_CHANGED", "GUILDBANKLOG_UPDATE", "GUILDBANK_UPDATE_TEXT" }

local function isSecret(v) return issecretvalue ~= nil and issecretvalue(v) == true end
local function api(name) return rawget(_G, name) end
local function db()
    PartoutProbeDB.banque = PartoutProbeDB.banque or {}
    local d = PartoutProbeDB.banque
    d.events = d.events or {}       -- the bank's events, in order, the last KEEP_EVENTS
    d.runs = d.runs or {}           -- [vault run] = { where, reads, sweeps, cost }: one per run of
                                    -- the procedure, so a second vault's run keeps the first's (rev 2)
    d.recu = d.recu or {}           -- [run .. " " .. mode] = what arrived of a whisper run
    d.sent = d.sent or {}           -- [run .. " " .. mode] = how a whisper run left
    return d
end

-- The current vault run's record ("by hand" outside the procedure).
local function vault()
    local d = db()
    local id = d.vaultRun or "by hand"
    d.runs[id] = d.runs[id] or { reads = {}, sweeps = {} }
    return d.runs[id], id
end
local function newVault()
    local d = db()
    local id = time()
    while d.runs[id] do id = id + 1 end
    d.vaultRun = id
    return vault()
end

local M = { open = nil, openAt = nil, opens = 0 }

-- Where the character is: "Parse Partout", "another guild" or "no guild",
-- and its rank index by GetGuildInfo and by its own roster row (F10).
local function where()
    local ok, name, _, rankIndex = pcall(GetGuildInfo, "player")
    if not ok or isSecret(name) or type(name) ~= "string" or name == "" then return { guild = "no guild" } end
    local w = { guild = name == HOME and HOME or "another guild", infoRank = isSecret(rankIndex) and "<secret>" or rankIndex }
    local me = UnitGUID("player")
    local total = GetNumGuildMembers()
    if type(total) == "number" and not isSecret(total) then
        for i = 1, total do
            local _, _, ri, _, _, _, _, _, _, _, _, _, _, _, _, _, guid = GetGuildRosterInfo(i)
            if guid == me and not isSecret(guid) then
                w.rosterRank = isSecret(ri) and "<secret>" or ri
                break
            end
        end
    end
    w.rankSame = w.rosterRank ~= nil and w.rosterRank == w.infoRank
    return w
end

local function call(fn, ...)
    if type(fn) ~= "function" then return false, "absent" end
    return pcall(fn, ...)
end
local function numTabs()
    local ok, n = call(api("GetNumGuildBankTabs"))
    if not ok then return "error" end
    if isSecret(n) then return "<secret>" end
    return n
end
local function currentTab()
    local ok, n = call(api("GetCurrentGuildBankTab"))
    if not ok then return "error" end
    if isSecret(n) then return "<secret>" end
    return n
end

-- A tab's flags: { hasName, hasIcon, viewable, canDeposit, withdrawals } (no name kept).
local function tabInfo(tab)
    local ok, name, icon, viewable, canDeposit, numWithdrawals = call(api("GetGuildBankTabInfo"), tab)
    if not ok then return { error = true } end
    local function flag(v) if isSecret(v) then return "<secret>" end return v end
    return { hasName = type(name) == "string" and not isSecret(name) and name ~= "",
             hasIcon = icon ~= nil, viewable = flag(viewable), canDeposit = flag(canDeposit),
             withdrawals = flag(numWithdrawals) }
end

-- An item string's numbers: item:<id>:<enchant>:<gem1..4>:<suffix>:...
local function linkParts(link)
    local s = link:match("|Hitem:([%-%d:]+)|h") or link:match("item:([%-%d:]+)")
    if not s then return nil end
    local f = {}
    for n in (s .. ":"):gmatch("([%-%d]*):") do f[#f + 1] = tonumber(n) or 0 end
    return f[1], ((f[13] or 0) >= 1 and f[14]) or 0   -- the suffix is a bonus ID (CORE-BANK.md 7.1)
end

-- A djb2 hash of a text, kept within 2^31.
local function hash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
    return h
end

-- One tab's 98 slots, as the client holds them now: counts, secrets, a
-- fingerprint of its sorted "id:count" entries.
local function readTab(tab)
    local r = { occupied = 0, linked = 0, linkMissing = 0, countUnreadable = 0, secrets = 0, suffixed = 0,
                items = 0, ids = 0 }
    local getInfo, getLink = api("GetGuildBankItemInfo"), api("GetGuildBankItemLink")
    local entries, seen = {}, {}
    for slot = 1, SLOTS do
        local ok, texture, count = call(getInfo, tab, slot)
        if ok and (isSecret(texture) or isSecret(count)) then
            r.secrets = r.secrets + 1
        elseif ok and texture ~= nil then
            r.occupied = r.occupied + 1
            local okL, link = call(getLink, tab, slot)
            if okL and isSecret(link) then
                r.secrets = r.secrets + 1
            elseif okL and type(link) == "string" and link ~= "" then
                r.linked = r.linked + 1
                local id, suffix = linkParts(link)
                if id then
                    if suffix ~= 0 then r.suffixed = r.suffixed + 1 end
                    local n = type(count) == "number" and count or 0
                    if type(count) ~= "number" then r.countUnreadable = r.countUnreadable + 1 end
                    r.items = r.items + n
                    entries[#entries + 1] = id .. ":" .. n
                    if not seen[id] then seen[id] = true; r.ids = r.ids + 1 end
                end
            else
                r.linkMissing = r.linkMissing + 1
            end
        elseif not ok then
            r.error = true
        end
    end
    table.sort(entries)
    r.fingerprint = hash(table.concat(entries, ","))
    return r
end

local function money()
    local ok, m = call(api("GetGuildBankMoney"))
    if not ok then return "error" end
    if isSecret(m) then return "<secret>" end
    return type(m) == "number" and "readable" or show(m)
end

local function tabsSummary(tabs)
    local parts = {}
    for i, t in ipairs(tabs) do
        if t.slots then
            parts[#parts + 1] = string.format("%d: view=%s occ %d linked %d missing %d secret %d suffix %d ids %d fp %d",
                i, show(t.info.viewable), t.slots.occupied, t.slots.linked, t.slots.linkMissing, t.slots.secrets,
                t.slots.suffixed, t.slots.ids, t.slots.fingerprint)
        else
            parts[#parts + 1] = string.format("%d: view=%s", i, show(t.info.viewable))
        end
    end
    return table.concat(parts, "; ")
end

-- A read of every tab the client holds now, without asking the server.
local function read(label)
    local w = where()
    local n = numTabs()
    local r = { label = label, at = time(), uptime = GetTime(), where = w, tabs = {}, numTabs = n,
                current = currentTab(), money = money(), open = M.open == true }
    if type(n) == "number" then
        for i = 1, n do
            local info = tabInfo(i)
            r.tabs[i] = { info = info, slots = info.viewable == true and readTab(i) or nil }
        end
    end
    vault().reads[label] = r
    local line = string.format("%s: %s, rank info %s roster %s; window %s; tabs %s, shown %s; money %s | %s",
        label, w.guild, show(w.infoRank), show(w.rosterRank), r.open and "open" or "closed", show(n),
        show(r.current), r.money, tabsSummary(r.tabs))
    say(line)
    return r, line
end

-- The events, logged in order with the tab count and the shown tab.
local frame = CreateFrame("Frame")
Probe:RegisterEvents(frame, EVENTS)
local function guildBanker(kind)
    local E = rawget(_G, "Enum")
    local T = E and E.PlayerInteractionType
    return T ~= nil and not isSecret(kind) and kind == T.GuildBanker
end
local sweepOnSlots, sweepOnInteraction   -- set below
frame:SetScript("OnEvent", function(_, event, a1)
    if not PartoutProbeDB then return end
    local interaction = event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" or event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE"
    if interaction then
        if not guildBanker(a1) then return end
        if event:find("SHOW$") then M.open, M.openAt, M.opens = true, GetTime(), M.opens + 1 else M.open = false end
    end
    local ev = db().events
    ev[#ev + 1] = { e = event, t = M.openAt and (GetTime() - M.openAt) or -1, open = M.opens, run = db().vaultRun,
                    tabs = numTabs(), shown = currentTab(), combat = InCombatLockdown() and true or nil }
    while #ev > KEEP_EVENTS do table.remove(ev, 1) end
    if interaction and sweepOnInteraction then sweepOnInteraction() end
    if event == "GUILDBANKBAGSLOTS_CHANGED" and sweepOnSlots then sweepOnSlots() end
end)

-- The events since the window's last open: "SHOW 0.00 (tabs 0, shown 1), ...".
local function eventsOfLastOpen()
    local parts = {}
    for _, e in ipairs(db().events) do
        if e.open == M.opens then
            parts[#parts + 1] = string.format("%s %.2f (tabs %s, shown %s)", e.e:gsub("^PLAYER_INTERACTION_MANAGER_", ""),
                e.t, show(e.tabs), show(e.shown))
        end
    end
    return #parts > 0 and table.concat(parts, ", ") or "no event"
end

-- A sweep: QueryGuildBankTab for each viewable tab, one at a time; the shown
-- tab before, during and after. Never SetCurrentGuildBankTab, never a click.
--
-- GUILDBANKBAGSLOTS_CHANGED carries no tab, and the client sends it without a
-- query too, so an event is never taken as the queried tab's answer (Codex on
-- #191). A tab counts as loaded only when its own contents change after its
-- query (`changed`, the time to that change); an event that changes nothing
-- of it is only counted (`events`, `nextEvent`), and the sweep waits on to
-- TAB_TIMEOUT: an unchanged tab (`unchanged`) is ambiguous, already loaded or
-- never loaded. A sweep belongs to the open that started it: the window
-- closing or another open ends it at once (`window closed`), so it never runs
-- on into a new window's events.
local S   -- the sweep running, or nil
local function finishSweep(why)
    if not S or S.done then return end
    S.done, S.why = true, why
    S.waiting = nil
    S.shownAfter = currentTab()
    local this = S
    C_Timer.After(2, function() this.shownSettled = currentTab() end)
end
local function live()
    return S ~= nil and not S.done and M.open == true and M.opens == S.open
end
local function nextTab()
    if not S or S.done then return end
    if not live() then finishSweep("window closed") return end
    if InCombatLockdown() then finishSweep("combat") return end
    S.i = S.i + 1
    local tab = S.tabs[S.i]
    if not tab then finishSweep("complete") return end
    local before = readTab(tab)
    S.results[tab] = { before = before.fingerprint, beforeOccupied = before.occupied, events = 0 }
    S.waiting, S.t0 = tab, GetTime()
    local token = {}
    S.token = token
    local ok = call(api("QueryGuildBankTab"), tab)
    S.results[tab].queried, S.results[tab].shownAt = ok, currentTab()
    S.queries = (S.queries or 0) + 1
    C_Timer.After(TAB_TIMEOUT, function()
        if S and not S.done and S.token == token and S.waiting == tab then
            local res = S.results[tab]
            res.unchanged = true
            res.slots = readTab(tab)
            S.waiting = nil
            C_Timer.After(S.pace, nextTab)
        end
    end)
end
sweepOnSlots = function()
    if not S or S.done then return end
    if not live() then finishSweep("window closed") return end
    if not S.waiting then S.stray = (S.stray or 0) + 1 return end
    local tab = S.waiting
    local res = S.results[tab]
    res.events = res.events + 1
    res.nextEvent = res.nextEvent or (GetTime() - S.t0)
    local now = readTab(tab)
    if now.fingerprint == res.before and now.occupied == res.beforeOccupied then return end
    S.waiting = nil
    res.changed = GetTime() - S.t0
    res.slots = now
    res.shownAt = currentTab()
    C_Timer.After(S.pace, nextTab)
end
sweepOnInteraction = function()
    if S and not S.done and not live() then finishSweep("window closed") end
end
local function startSweep(label, pace, acting)
    if InCombatLockdown() then return false, "in combat" end
    if not M.open then return false, "the guild bank isn't open" end
    local n = numTabs()
    if type(n) ~= "number" or n < 1 then return false, "no tab (" .. show(n) .. ")" end
    local tabs = {}
    for i = 1, n do if tabInfo(i).viewable == true then tabs[#tabs + 1] = i end end
    S = { label = label, tabs = tabs, i = 0, results = {}, shownBefore = currentTab(), started = GetTime(),
          pace = pace or PACE, open = M.opens, acting = acting or nil }
    nextTab()
    return true
end
local function sweepReport()
    if not S then return "no sweep" end
    local parts = {}
    for _, tab in ipairs(S.tabs) do
        local r = S.results[tab]
        if r then
            local how
            if r.changed then how = string.format("changed at %.2f s", r.changed)
            elseif r.unchanged then
                how = r.nextEvent and string.format("UNCHANGED (next event %.2f s, %d event(s))", r.nextEvent, r.events)
                    or "UNCHANGED (no event)"
            else how = "pending" end
            parts[#parts + 1] = string.format("%d: %s%s shown %s, occ %s -> %s missing %s fp %s", tab, how,
                r.queried and "" or " (query failed)", show(r.shownAt), r.beforeOccupied or "?",
                r.slots and r.slots.occupied or "?", r.slots and r.slots.linkMissing or "?",
                r.slots and r.slots.fingerprint or "?")
        end
    end
    local line = string.format("%s: %s%s, %d viewable tab(s), %d queried, shown before %s after %s settled %s, stray events %d, %.1f s | %s",
        S.label, S.why or "running", S.acting and " (the tester acting: a change isn't evidence of a load)" or "",
        #S.tabs, S.queries or 0, show(S.shownBefore), show(S.shownAfter), show(S.shownSettled),
        S.stray or 0, GetTime() - S.started, table.concat(parts, "; "))
    vault().sweeps[S.label] = { why = S.why, acting = S.acting, tabs = S.tabs, results = S.results,
                                queries = S.queries, shownBefore = S.shownBefore, shownAfter = S.shownAfter,
                                shownSettled = S.shownSettled, stray = S.stray, line = line }
    say(line)
    return line
end
-- opts: pace, acting (the tester acts during it), expect (the end it should
-- have, "complete" by default), reopen (also wait for the window open again).
local function sweepStep(label, text, opts)
    opts = opts or {}
    local started = false
    return {
        text = text,
        when = function() started = false; return true end,
        wait = function()
            if not started then
                local ok, why = startSweep(label, opts.pace, opts.acting)
                if not ok then return false, why end
                started = true
            end
            if not (S and S.done and S.shownSettled ~= nil) then return false, S and S.done and "settling" or "sweeping" end
            if opts.reopen and not (M.open and M.opens > S.open) then return false, "waiting for the bank to open again" end
            return true, sweepReport()
        end,
        timeout = 90,
        check = function()
            if not S or not S.done then return false, "the sweep didn't finish" end
            local line = sweepReport()
            if opts.reopen then line = line .. " | after the reopen: " .. eventsOfLastOpen() end
            return S.why == (opts.expect or "complete"), line
        end,
    }
end

-- What a whole read costs: every viewable tab's 98 slots, five times.
local function cost()
    if InCombatLockdown() then return nil, "in combat" end
    local n = numTabs()
    if type(n) ~= "number" or n < 1 then return nil, "no tab" end
    local worst, total = 0, 0
    local kb0 = collectgarbage("count")
    for _ = 1, 5 do
        local t = debugprofilestop()
        for i = 1, n do if tabInfo(i).viewable == true then readTab(i) end end
        local ms = debugprofilestop() - t
        worst, total = math.max(worst, ms), total + ms
    end
    local kb = math.max(0, collectgarbage("count") - kb0)
    local out = { tabs = n, avgMs = total / 5, worstMs = worst, kb = kb / 5 }
    vault().cost = out
    local line = string.format("a whole read: %d tab(s), %.2f ms average, %.2f worst, %.0f KB each", n, out.avgMs, worst, out.kb)
    say(line)
    return out, line
end

Probe:Command("banque", function(args)
    read(args and args:find("%S") and args or "by hand")
end, "one read of the guild bank now (the tabs already loaded)")

Probe:Steps("banque", {
    title = "Core banks (#189): Forever's guild bank",
    -- rev 2 (Codex on #191): a tab is loaded only when its own contents
    -- change after its query; a sweep ends with the open that started it; each
    -- run of the procedure keeps its own results.
    rev = 2,
    { text = "Go to a guild vault: Parse Partout's on a Parse Partout character, or the Parse Orange guild's on your bank alt. Out of combat. For the timing, every tab should hold at least one item, and you shouldn't have opened this bank since logging in. Don't open the bank yet.\n\nPress Next when you stand at the vault." ,
      when = function() newVault(); return true end,
      check = function()
          local w = where()
          vault().where = { guild = w.guild, rankSame = w.rankSame }
          return w.guild ~= "no guild", string.format("%s, rank info %s roster %s (same %s)", w.guild, show(w.infoRank), show(w.rosterRank), tostring(w.rankSame))
      end },
    { text = "Open the guild bank (click the vault). Don't click any tab. This step goes on by itself once the bank is open and its tabs are known.",
      when = function() M.mark = M.opens; return true end,
      wait = function()
          if not M.open or M.opens == M.mark then return false, "waiting for the bank to open" end
          local n = numTabs()
          if type(n) == "number" and n > 0 and GetTime() - M.openAt > 2 then return true end
          if GetTime() - M.openAt > 10 then return true, "no tab after 10 s" end
          return false, "tabs " .. show(n)
      end, timeout = 120,
      check = function() return true, eventsOfLastOpen() end },
    { text = "Reading what the client already holds, before asking for any tab.", auto = true,
      run = function() local r, line = read("open, nothing asked"); return r ~= nil, line end },
    sweepStep("cold", "Asking the server for each tab you can view, one at a time (cold). Don't touch the bank window. This step ends by itself."),
    sweepStep("warm", "The same again, now that the tabs are loaded (warm: each tab waits 3 s, as nothing should change). This step ends by itself."),
    { text = "Look at the bank window: is it still on the tab it showed when you opened it, with nothing flickering or redrawn while the probe asked for the other tabs?", ask = true },
    sweepStep("interference", "A slow sweep (1.5 s between tabs). As soon as it starts: click another tab in the bank window, then Log, then Info, then back to the Guild Bank tab. The step ends by itself.",
        { pace = 1.5, acting = true }),
    { text = "Did anything in the bank window go wrong while you clicked (a wrong tab shown, an empty grid, the log or info not opening)?", ask = true },
    sweepStep("moved", "Only if you can withdraw from two tabs: as this slow sweep starts, drag one item from one tab to another. Otherwise press Skip.",
        { pace = 1.5, acting = true }),
    sweepStep("reopen", "A sweep starts with a tab asked for: at once, close the vault and open it again, quickly. Leave it open. The step ends by itself once the bank is open again.",
        { pace = 1.5, acting = true, expect = "window closed", reopen = true }),
    { text = "What a whole read costs (a second at most).", auto = true,
      run = function() local out, line = cost(); return out ~= nil, line end },
    { text = "Close the bank window, then press Next.",
      check = function() local r, line = read("after close"); return r ~= nil, line end },
    { text = "Done here. If you have another vault to measure (Parse Partout's, or Parse Orange's on your bank alt), run this procedure again there: each run keeps its own results. Then /reload to save.", reload = true },
})

--------------------------------------------------------------------------------
-- The long whisper (F9): 40 lines of 250 bytes to the owner's other client.
--------------------------------------------------------------------------------

local W   -- the run being sent
local function line(run, mode, i)
    local head = string.format("BW %d %s %d/%d ", run, mode, i, LINES)
    return head .. string.rep("x", LINE_BYTES - #head)
end
local function sendCTL(run)
    local CTL = rawget(_G, "ChatThrottleLib")
    if type(CTL) ~= "table" or type(CTL.SendAddonMessage) ~= "function" then return false, "ChatThrottleLib absent" end
    local target = db().target
    if not target then return false, "no target on this client: /fp partout cible <Name>" end
    local rec = { at = time(), mode = "ctl", version = show(CTL.version), lines = {}, start = GetTime() }
    db().sent[run .. " ctl"] = rec
    for i = 1, LINES do
        CTL:SendAddonMessage("BULK", PREFIX, line(run, "ctl", i), "WHISPER", target, "PartoutProbe", function(_, didSend)
            rec.lines[i] = { t = GetTime() - rec.start, sent = didSend }
        end)
    end
    return true
end
local function sendRaw(run)
    local target = db().target
    if not target then return false, "no target on this client: /fp partout cible <Name>" end
    local rec = { at = time(), mode = "raw", lines = {}, start = GetTime() }
    db().sent[run .. " raw"] = rec
    local i = 0
    local function one()
        i = i + 1
        if i > LINES then return end
        local ok, res = call(C_ChatInfo and C_ChatInfo.SendAddonMessage, PREFIX, line(run, "raw", i), "WHISPER", target)
        rec.lines[i] = { t = GetTime() - rec.start, res = ok and show(res) or "error" }
        C_Timer.After(PACER_GAP, one)
    end
    one()
    return true
end
local function sentReport(key)
    local rec = db().sent[key]
    if not rec then return key .. ": not sent" end
    local n, okN, last = 0, 0, 0
    local results = {}
    for i = 1, LINES do
        local l = rec.lines[i]
        if l then
            n = n + 1
            if l.sent == true or l.res == "0" or l.res == "true" then okN = okN + 1 end
            last = math.max(last, l.t)
            if l.res then results[l.res] = (results[l.res] or 0) + 1 end
        end
    end
    local r = {}
    for k, v in pairs(results) do r[#r + 1] = k .. " x" .. v end
    return string.format("%s: %d/%d handed over, %d said sent, last at %.1f s%s", key, n, LINES, okN, last,
        #r > 0 and (" (results " .. table.concat(r, ", ") .. ")") or "")
end

-- The receiver: counts per run and mode, never the sender.
local recv = CreateFrame("Frame")
Probe:RegisterEvents(recv, { "CHAT_MSG_ADDON" })
recv:SetScript("OnEvent", function(_, _, prefix, text, channel)
    if not PartoutProbeDB or isSecret(prefix) or prefix ~= PREFIX or isSecret(text) or type(text) ~= "string" then return end
    local run, mode, i, n = text:match("^BW (%d+) (%a+) (%d+)/(%d+) ")
    if not run then return end
    i, n = tonumber(i), tonumber(n)
    local key = run .. " " .. mode
    local d = db().recu
    local r = d[key]
    if not r then
        r = { n = n, got = 0, dup = 0, outOfOrder = 0, short = 0, first = GetTime(), last = GetTime(), seen = {},
              maxIndex = 0, channel = isSecret(channel) and "<secret>" or channel }
        d[key] = r
    end
    if r.seen[i] then r.dup = r.dup + 1 else r.seen[i] = true; r.got = r.got + 1 end
    if i < r.maxIndex then r.outOfOrder = r.outOfOrder + 1 end   -- after a higher one
    r.maxIndex = math.max(r.maxIndex, i)
    if #text ~= LINE_BYTES then r.short = r.short + 1 end
    r.last = GetTime()
end)
local function recuReport()
    local lines = {}
    for key, r in pairs(db().recu) do
        lines[#lines + 1] = string.format("%s: %d/%d arrived on %s, %d duplicate, %d out of order, %d not %d bytes, over %.1f s",
            key, r.got, r.n, tostring(r.channel), r.dup, r.outOfOrder, r.short, LINE_BYTES, r.last - r.first)
    end
    table.sort(lines)
    for _, l in ipairs(lines) do say(l) end
    return #lines > 0 and table.concat(lines, " | ") or "nothing arrived"
end

Probe:Command("cible", function(args)
    if args and args:find("%S") then db().target = (args:gsub("^%s+", ""):gsub("%s+$", "")) end
    say("whisper target: " .. (db().target and "set" or "none (/fp partout cible <Name>)"))
end, "<Name>: your character on your OTHER client, for the long whisper")
Probe:Command("recu", function() recuReport() end, "what arrived of the long whispers")

local function waitSent(key, n)
    return function()
        local rec = db().sent[key]
        if not rec then return false, "not sent" end
        local got = 0
        for i = 1, LINES do if rec.lines[i] then got = got + 1 end end
        if got >= LINES then return true, sentReport(key) end
        return false, string.format("%d/%d", got, n or LINES)
    end
end
Probe:Steps("murmure", {
    title = "Core banks (#189): a 40-line addon whisper",
    rev = 2,
    { text = "Two clients, both with PartoutProbe: THIS one sends, your OTHER client receives (just logged in, out of combat, nothing to do there).\n\nHere, type /fp partout cible <Name> with the name of your character on the OTHER client, then press Next.",
      -- Waits for the name, typed on THIS client: the first run went on
      -- without one, the name typed on the other client (2026-12-17).
      wait = function() return db().target ~= nil, "no target on this client yet: /fp partout cible <Name>" end, timeout = 300,
      check = function() return db().target ~= nil, db().target and "target set" or "no target: /fp partout cible <Name>" end },
    -- Each send is its own auto step (Back doesn't send again, a resume after
    -- a /reload neither), then a wait step for it to leave.
    { text = "Sending 40 lines through ChatThrottleLib at BULK.", auto = true,
      run = function() db().run = time(); return sendCTL(db().run) end },
    { text = "Waiting for ChatThrottleLib to hand over the 40 lines. This step ends by itself.",
      wait = function() return waitSent(db().run and (db().run .. " ctl") or "none")() end, timeout = 90 },
    { text = "Sending 40 lines through a raw pacer, one every 0.5 s.", auto = true,
      run = function() if not db().run then return false, "no run: go Back to the first send" end return sendRaw(db().run) end },
    { text = "Waiting for the pacer's 40 lines (about 20 s). This step ends by itself.",
      wait = function() return waitSent(db().run and (db().run .. " raw") or "none")() end, timeout = 90 },
    { text = "On your OTHER client, type /fp partout recu and press Next here. Then /reload BOTH clients to save.", reload = true },
})

NS._test = NS._test or {}
NS._test.banque = { read = read, readTab = readTab, linkParts = linkParts, where = where, cost = cost,
                    startSweep = startSweep, sweepReport = sweepReport, sweep = function() return S end,
                    vault = vault, newVault = newVault,
                    M = M, db = db, line = line, recuReport = recuReport, sentReport = sentReport,
                    sendCTL = sendCTL, sendRaw = sendRaw }
