-- CoreInvite.lua: the core invites' run (#107, docs/CORE-INVITE.md sections 4
-- and 6), an injected core (Groupes.lua's pattern): pure, every client call a
-- dependency, so a whole run is tested offline. CoreInviteLive (PR D) feeds it
-- from the client.
--
-- What the measurements settled (docs/FOREVER-PROBE.md, 2026-12-08): an invite
-- from a timer or an event and the convert from an event reach the target
-- with no click (M1, M2, M6), so the countdown and every later batch go by
-- themselves, and an `inv` is weighed at once; the warnings leave from a
-- timer, 0.2 s apart (M3: a burst from one click lost half). A decline and an
-- expiry give the same line (M4). The auto-accept of suggestions (6.9) isn't
-- here: M7 wasn't run.

local _, ns = ...
if not ns.ok then return end

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local CoreInvite = {}
PP.CoreInvite = CoreInvite

CoreInvite.PACE = 0.2             -- s between two warnings (M3)
CoreInvite.RUN_LIMIT = 180        -- s a run lives at most...
CoreInvite.RUN_LIMIT_SWAP = 300   -- ...or with swap notices out (6.8)
CoreInvite.AFTER_INVITE = 120     -- s a run lives after its last invite
CoreInvite.CONVERT_WAIT = 5       -- s for the raid after a convert, then Passer en raid
CoreInvite.PENDING_EXPIRY = 75    -- s a pending invite is kept without news (M4: ~60 s)
CoreInvite.HOLD = 90              -- s after an invite a new run waits across a /reload
CoreInvite.RAID, CoreInvite.PARTY = 40, 5

-- A row's states: waiting -> invited -> joined | failed (a reason), or
-- waiting -> notwarned; at the end waiting, notwarned -> notinvited and
-- invited -> noanswer.
local SETTLED = { joined = true, failed = true, notwarned = true }

-- The role rule (section 13, the one source): solo, the group's leader, or an
-- assistant in a raid may invite.
function CoreInvite.CanInvite(g)
    return not g.inGroup or g.isLeader == true or (g.isRaid == true and g.isAssistant == true)
end

local function snap(c)
    return { guid = c.guid, name = c.name, class = c.class, classToken = c.classToken, level = c.level,
             online = c.online == true }
end

-- A Lua pattern for a client format string: each %s or %N$s captures a name.
function CoreInvite.LinePattern(fmt)
    local out, i = {}, 1
    while i <= #fmt do
        local s, e = fmt:find("^%%%d%$s", i)
        if not s then s, e = fmt:find("^%%s", i) end
        if s then
            out[#out + 1] = "(.+)"
            i = e + 1
        else
            local c = fmt:sub(i, i)
            out[#out + 1] = c:find("^[%^%$%(%)%%%.%[%]%*%+%-%?]") and "%" .. c or c
            i = i + 1
        end
    end
    return "^" .. table.concat(out) .. "$"
end

-- A system line against the run's formats ({ kind, fmt } in order): the
-- kind and the name it gives; for a format naming nobody, the line itself as
-- the kind (shown as the client wrote it). nil for any other line.
function CoreInvite.ParseLine(text, formats)
    if type(text) ~= "string" then return nil end
    for _, f in ipairs(formats) do
        if type(f.fmt) == "string" then
            if f.kind then
                local name = text:match(CoreInvite.LinePattern(f.fmt))
                if name then return f.kind, name end
            elseif text == f.fmt then
                return text
            end
        end
    end
    return nil
end

-- The team's people, frozen (section 4, 6.8): its leaders and raiders but the
-- player's own person, each once, with the character the row shows (the main
-- online; else an online alt; else the main, offline) and every GUID of theirs.
-- An addon household (#5, docs/ALTS.md section 3, F16): the entry's "main" is
-- the character that names this team (`p.teamChar`), never the display main,
-- every other one its alts; its key is the household's lowest GUID, whatever
-- the main or the team.
local function householdEntry(p, teamKey)
    local anchor = p.teamChar and p.teamChar[teamKey] or p.main
    local e = { key = p.householdKey or p.guid, main = snap(anchor), alts = {}, guids = { [anchor.guid] = true } }
    local others = {}
    if p.main ~= anchor then others[#others + 1] = p.main end
    for _, a in ipairs(p.alts) do if a ~= anchor then others[#others + 1] = a end end
    table.sort(others, function(a, b)
        if a.key ~= b.key then return (a.key or "") < (b.key or "") end
        return a.guid < b.guid
    end)
    local active
    for _, c in ipairs(others) do
        local s = snap(c)
        e.alts[#e.alts + 1] = s
        e.guids[c.guid] = true
        if not active and s.online then active = s end
    end
    if e.main.online then
        e.shown, e.where = e.main, "main"
    elseif active then
        e.shown, e.where = active, "alt"
    else
        e.shown, e.where = e.main, "offline"
    end
    return e
end

function CoreInvite.People(model, teamKey, meGuid)
    local out = {}
    local team = model and model.teams and model.teams[teamKey]
    if not team then return out end
    local me = meGuid and model.personOf[meGuid]
    local seen = {}
    for _, list in ipairs({ team.leaders, team.raiders }) do
        for _, p in ipairs(list) do
            if p ~= me and not seen[p] and p.household then
                seen[p] = true
                out[#out + 1] = householdEntry(p, teamKey)
            elseif p ~= me and not seen[p] then
                seen[p] = true
                local e = { key = p.guid, main = snap(p.main), alts = {}, guids = { [p.main.guid] = true } }
                for _, a in ipairs(p.alts) do
                    local s = snap(a)
                    e.alts[#e.alts + 1] = s
                    e.guids[a.guid] = true
                end
                local alt = PP.Directory.ActiveAlt(p)
                if e.main.online then
                    e.shown, e.where = e.main, "main"
                elseif alt then
                    for _, s in ipairs(e.alts) do if s.guid == alt.guid then e.shown = s end end
                    e.where = "alt"
                else
                    e.shown, e.where = e.main, "offline"
                end
                out[#out + 1] = e
            end
        end
    end
    return out
end

-- deps (all functions):
--   now()            session seconds            clock()   time(), for the hold
--   after(s, fn)     a timer
--   group()          { inGroup, isRaid, isLeader, isAssistant, size (the player
--                    included: 1 solo), guids = { [guid] = true } (the others) }
--   inCombat()       lockdown()  the chat refuses addon-sent lines now
--   settings()       { delay, whisper, guild, swap }, read at a start
--   text(key, ...)   the guild's communications' language (PP.LComm)
--   guildLine(text)  whisper(name, text)  invite(name)  convert()   raise on failure
--   hold()           setHold(t)   coreInviteHoldUntil
--   fail(key, err)   /pp erreurs          changed()   the page redraws
function CoreInvite.New(d)
    local C = CoreInvite
    local core = {}
    local ids = 0
    local current        -- the live run (ordinary or a retry), or nil
    local shown          -- the last ordinary run: its rows stay shown until the next one
    -- Pending invites outlive runs (6, Codex F6): [guid] = { name, key, at }.
    local pending = {}
    -- The hold across a /reload: the value saved when this session began (6).
    local heldUntil = d.hold() or 0

    local function now() return d.now() end
    local function changed() if d.changed then d.changed() end end
    local function live(run) return run ~= nil and run.phase ~= "ended" end
    local function group()
        local g = d.group() or {}
        g.guids = g.guids or {}
        g.size = g.size or 1
        return g
    end
    local function key(name) return PP.Directory.Key(name or "") end

    local function pendingOut(g)
        local n = 0
        for guid in pairs(pending) do if not g.guids[guid] then n = n + 1 end end
        return n
    end
    -- An invite still out for this person: by its key, or by any of its
    -- GUIDs (#5, F16: a relink may change a household's key, never its
    -- characters' GUIDs).
    local function personPending(k, guids)
        for guid, e in pairs(pending) do
            if e.key == k or (guids and guids[guid]) then return true end
        end
        return false
    end
    local function personInGroup(guids, g)
        for guid in pairs(guids or {}) do if g.guids[guid] then return true end end
        return false
    end

    local weigh   -- forward

    ----------------------------------------------------------------------------
    -- The end
    ----------------------------------------------------------------------------

    local function finish(run, why)
        if not live(run) then return end
        run.phase, run.why = "ended", why
        for _, r in ipairs(run.rows) do
            if r.state == "waiting" or r.state == "notwarned" then
                r.state = "notinvited"
            elseif r.state == "invited" then
                r.state = "noanswer"
            end
        end
        if current == run then current = nil end
        changed()
    end

    -- Once the warnings are out, a run whose rows are all settled ends, unless
    -- swap notices went out: it then lives to its time limit (6.8).
    local function checkEnd(run)
        if not live(run) or run.phase == "warning" or run.notices > 0 then return end
        for _, r in ipairs(run.rows) do
            if not SETTLED[r.state] then return end
        end
        finish(run, "done")
    end

    local function armDeadline(run)
        d.after(math.max(0, run.deadline - now()), function()
            if live(run) and now() >= run.deadline then finish(run, "time") end
        end)
    end

    ----------------------------------------------------------------------------
    -- Pending invites
    ----------------------------------------------------------------------------

    local function leave(guid)
        if pending[guid] then
            pending[guid] = nil
            return true
        end
        return false
    end

    local function invite(run, row)
        local ok, err = pcall(d.invite, row.name)
        if not ok then
            row.state, row.reason = "failed", "error"
            d.fail("corelead invite", err)
            return
        end
        row.state = "invited"
        local e = { name = row.name, key = row.key, at = now() }
        pending[row.guid] = e
        d.setHold(math.max(d.hold() or 0, d.clock() + C.HOLD))
        if now() + C.AFTER_INVITE > run.deadline then
            run.deadline = now() + C.AFTER_INVITE
            armDeadline(run)
        end
        d.after(C.PENDING_EXPIRY, function()
            if pending[row.guid] == e then
                pending[row.guid] = nil
                weigh()
                changed()
            end
        end)
    end

    ----------------------------------------------------------------------------
    -- The batches (6.4)
    ----------------------------------------------------------------------------

    local function askConvert(run)
        run.convertAsked = true
        local ok, err = pcall(d.convert)
        if not ok then d.fail("corelead convert", err) end
        d.after(C.CONVERT_WAIT, function()
            if live(run) and not group().isRaid then
                run.convertClick = true
                changed()
            end
        end)
    end

    -- The run's rows against the group read now: joined from its GUIDs; the
    -- waiting rows invited up to the room, a party converted once when more
    -- wait. Only once the run may invite: its warnings out, its countdown
    -- over, out of combat, no Passer en raid waiting. A raid seen while it
    -- waits (a late convert, or one through Blizzard's UI) ends the wait
    -- (Codex on #120).
    weigh = function()
        local run = current
        if not live(run) or run.phase ~= "inviting" or d.inCombat() then return end
        local g = group()
        if run.convertClick then
            if not g.isRaid then return end
            run.convertClick = false
        end
        for _, r in ipairs(run.rows) do
            if g.guids[r.guid] then r.state = "joined" end
        end
        if not C.CanInvite(g) then return finish(run, "rights") end
        local waiting = {}
        for _, r in ipairs(run.rows) do
            -- A waiting row's target is never pending: the start, inv and
            -- Réinviter all refuse one that is.
            if r.state == "waiting" then waiting[#waiting + 1] = r end
        end
        if #waiting > 0 then
            local out = pendingOut(g)
            local room
            if g.isRaid then
                room = C.RAID - g.size - out
            else
                room = C.PARTY - g.size - out
            end
            for i = 1, math.min(math.max(room, 0), #waiting) do invite(run, waiting[i]) end
            if not g.isRaid and #waiting > math.max(room, 0) and g.size >= 2 and not run.convertAsked then
                askConvert(run)
            end
        end
        checkEnd(run)
        changed()
    end

    ----------------------------------------------------------------------------
    -- The warnings and the countdown (6.2, 6.3)
    ----------------------------------------------------------------------------

    local function warnFailed(run, row)
        row.warnFailed = true
        if row.state == "waiting" and not run.guildOut then row.state = "notwarned" end
    end

    local function startCountdown(run)
        run.phase = "countdown"
        run.inviteAt = now() + run.delay
        checkEnd(run)                -- everyone joined during the warnings
        if not live(run) then return end
        changed()
        d.after(run.delay, function()
            if run.phase == "countdown" then
                run.phase = "inviting"
                weigh()
                checkEnd(run)
            end
        end)
    end

    local function sendNext(run)
        if not live(run) or run.phase ~= "warning" then return end
        if d.inCombat() then run.paused = true return end
        local item = table.remove(run.queue, 1)
        if not item then return startCountdown(run) end
        local ok, err = pcall(d.whisper, item.name, item.text)
        run.warned = run.warned + 1
        if not ok then
            d.fail("corelead whisper", err)
            if item.row then warnFailed(run, item.row) end
        elseif item.row then
            item.row.whispered = true    -- a whisper-failure line may now name it
        end
        changed()                        -- the footer's count (the UX pass)
        d.after(C.PACE, function() sendNext(run) end)
    end

    ----------------------------------------------------------------------------
    -- The start (6.1)
    ----------------------------------------------------------------------------

    local function newRun(fields)
        ids = ids + 1
        local run = { id = ids, rows = {}, claimed = {}, personOf = {}, notices = 0, queue = {}, lines = {},
                      warned = 0, warnTotal = 0 }
        for k, v in pairs(fields) do run[k] = v end
        run.deadline = now() + (run.notices > 0 and C.RUN_LIMIT_SWAP or C.RUN_LIMIT)
        return run
    end

    -- Seconds left before a start is allowed after a /reload, or 0.
    function core.HoldLeft()
        local left = heldUntil - d.clock()
        return left > 0 and left or 0
    end

    -- Room for invites now: the raid's, the pending ones counted (section 4).
    function core.Room(g)
        g = g or group()
        return C.RAID - g.size - pendingOut(g)
    end

    -- An entry of People as the page lists it now: "group", "pending", or its
    -- presence ("main", "alt", "offline").
    function core.Status(e, g)
        g = g or group()
        if personInGroup(e.guids, g) then return "group" end
        if personPending(e.key, e.guids) then return "pending" end
        return e.where
    end

    -- Ticked by default: a person whose main is online, not in the group or pending.
    function core.TickedByDefault(e, g) return core.Status(e, g) == "main" end

    -- The click: people from People (frozen now), ticked = { [shown guid] = true }.
    -- true, or false and why ("running", "combat", "hold" and the seconds left,
    -- "rights", "empty", "room" and the room, "lockdown"). quiet: a raider's
    -- Tout inviter (the UX pass): the same run with no guild line, no whisper,
    -- no notice to an alt and no delay, whatever the lead's settings.
    function core.Start(teamKey, people, ticked, quiet)
        if live(current) then return false, "running" end
        if d.inCombat() then return false, "combat" end
        local left = core.HoldLeft()
        if left > 0 then return false, "hold", math.ceil(left) end
        local g = group()
        if not C.CanInvite(g) then return false, "rights" end
        local s = quiet and { delay = 0 } or d.settings()
        local rows, notices, personOf, claimed = {}, {}, {}, {}
        for _, e in ipairs(people) do
            for guid in pairs(e.guids) do personOf[guid] = e.key end
            local status = core.Status(e, g)
            if status == "main" or status == "alt" then
                if ticked[e.shown.guid] then
                    rows[#rows + 1] = { guid = e.shown.guid, name = e.shown.name, key = e.key, state = "waiting" }
                    claimed[e.key] = true
                elseif status == "alt" and s.swap then
                    notices[#notices + 1] = e.shown
                end
            end
        end
        if #rows == 0 and #notices == 0 then return false, "empty" end
        local room = core.Room(g)
        if #rows > room then return false, "room", room end
        local sends = (s.guild and 1 or 0) + (s.whisper and #rows or 0) + #notices
        if sends > 0 and d.lockdown() then return false, "lockdown" end

        local team = d.text("SECTION_" .. teamKey)
        local run = newRun({ team = teamKey, delay = s.delay or 0, swap = s.swap == true, phase = "warning",
                             rows = rows, claimed = claimed, personOf = personOf, notices = #notices,
                             quiet = quiet == true })
        current, shown = run, run
        armDeadline(run)
        -- The guild line first, inside the click (6.2), isolated.
        if s.guild then
            local text = run.delay > 0 and d.text("COREINV_MSG_GUILD", team, run.delay) or d.text("COREINV_MSG_GUILD_NOW", team)
            local ok, err = pcall(d.guildLine, text)
            run.guildOut = ok
            if not ok then
                d.fail("corelead guild", err)
                run.guildFailed = true
                -- It was the ticked rows' only warning: none is invited; swap
                -- notices still go to the people on an alt (Codex on #120).
                if not s.whisper then
                    for _, r in ipairs(rows) do r.state = "notwarned" end
                    if #notices == 0 then
                        finish(run, "guild")
                        return false, "guild"
                    end
                end
            end
        end
        if s.whisper then
            local text = run.delay > 0 and d.text("COREINV_MSG_WHISPER", team, run.delay) or d.text("COREINV_MSG_WHISPER_NOW", team)
            for _, r in ipairs(rows) do run.queue[#run.queue + 1] = { name = r.name, text = text, row = r } end
        end
        local notice = d.text("COREINV_MSG_SWAP", team)
        for _, c in ipairs(notices) do run.queue[#run.queue + 1] = { name = c.name, text = notice } end
        run.warnTotal = #run.queue      -- the footer's "2/4" (the UX pass)
        changed()
        d.after(0, function() sendNext(run) end)
        return true
    end

    ----------------------------------------------------------------------------
    -- What the client tells (CoreInviteLive)
    ----------------------------------------------------------------------------

    -- GROUP_ROSTER_UPDATE: rows joined (a seen GUID beats any line), pending
    -- entries in the group gone, and a batch weighed.
    function core.GroupChanged()
        local g = group()
        for guid in pairs(g.guids) do leave(guid) end
        for _, run in ipairs({ shown, current }) do
            for _, r in ipairs(run and run.rows or {}) do
                if g.guids[r.guid] then r.state = "joined" end
            end
        end
        weigh()
        if current then checkEnd(current) end
        changed()
    end

    -- A system line, already parsed by shape (5): kind "declined" (a decline or
    -- an expiry, ERR_DECLINE_GROUP_S): the invite ended, its seat freed;
    -- "grouped" (ERR_ALREADY_IN_GROUP_S): the row failed, but the seat stays
    -- reserved until a join, a decline or the expiry, since a second invite to
    -- a target still pending gives the same line (M4; Codex on #120);
    -- "notfound" (the whisper-failure format, an offline or unknown name): the
    -- failure of a warning whisper this run sent, before that target's
    -- invite, else nobody's; with no name, a line shown once on the page.
    function core.SystemLine(kind, name)
        if type(name) ~= "string" or name == "" then
            local run = current or shown
            if run then run.lines[#run.lines + 1] = kind end
            changed()
            return
        end
        local k = key(name)
        local rows = {}
        for _, run in ipairs({ shown, current }) do
            for _, r in ipairs(run and run.rows or {}) do
                if key(r.name) == k then rows[#rows + 1] = { run = run, row = r } end
            end
        end
        if kind == "declined" or kind == "grouped" then
            local freed = false
            if kind == "declined" then
                for guid, e in pairs(pending) do
                    if key(e.name) == k then freed = leave(guid) or freed end
                end
            end
            for _, x in ipairs(rows) do
                if x.row.state == "invited" then x.row.state, x.row.reason = "failed", kind end
            end
            if freed then weigh() end
            if current then checkEnd(current) end
        elseif kind == "notfound" then
            local run = current
            for _, x in ipairs(rows) do
                if x.run == run and live(run) and x.row.state == "waiting" and x.row.whispered then
                    warnFailed(run, x.row)
                end
            end
            if run then checkEnd(run) end
        end
        changed()
    end

    -- A whisper (6.8): `inv` from a character of the run's people adds that
    -- character as a waiting row, once per person. Secret values come as nil.
    function core.Whisper(text, guid, name)
        local run = current
        -- A Réinviter retry never listens (F2): its run has no swap.
        if not live(run) or not run.swap then return false end
        if type(text) ~= "string" or type(guid) ~= "string" or type(name) ~= "string" or name == "" then return false end
        local word = text:lower():gsub("^[ \t\r\n]+", ""):gsub("[ \t\r\n]+$", "")
        if word ~= "inv" then return false end
        local k = run.personOf[guid]
        if not k or run.claimed[k] then return false end
        local guids = {}
        for g2, k2 in pairs(run.personOf) do if k2 == k then guids[g2] = true end end
        if personPending(k, guids) then return false end
        if personInGroup(guids, group()) then return false end
        run.claimed[k] = true
        run.rows[#run.rows + 1] = { guid = guid, name = name, key = k, state = "waiting", inv = true }
        weigh()
        changed()
        return true
    end

    function core.CombatEnded()
        local run = current
        if not live(run) then return end
        if run.paused then
            run.paused = false
            sendNext(run)
        end
        weigh()
    end

    -- Passer en raid's click.
    function core.ConvertClick()
        local run = current
        if not (live(run) and run.convertClick) or d.inCombat() then return false end
        run.convertClick = false
        askConvert(run)
        changed()
        return true
    end

    function core.Cancel() if live(current) then finish(current, "cancel") end end
    function core.LoadingScreen() if live(current) then finish(current, "loading") end end
    function core.AuthorityLost() if live(current) then finish(current, "authority") end end

    -- Réinviter (6.7): a row an invite was sent to, failed, or no answer once
    -- its pending invite is gone; a new run of that one row, no warning.
    function core.CanRetry(row)
        if live(current) then return false end
        return (row.state == "failed" or row.state == "noanswer") and pending[row.guid] == nil
    end
    function core.Retry(row)
        if not core.CanRetry(row) or d.inCombat() then return false end
        if not C.CanInvite(group()) then return false, "rights" end
        row.state, row.reason = "waiting", nil
        current = newRun({ team = shown and shown.team, delay = 0, phase = "inviting", retry = true, rows = { row } })
        armDeadline(current)
        weigh()
        return true
    end

    -- Inviter les restants (6.7): the shown run's never-invited rows, to tick
    -- for an ordinary start.
    function core.Remaining()
        local out = {}
        if shown and not live(shown) then
            for _, r in ipairs(shown.rows) do if r.state == "notinvited" then out[r.guid] = true end end
        end
        return out
    end

    function core.Current() return current end
    function core.Shown() return shown end
    function core.Pending(guid) return pending[guid] ~= nil end
    core._test = { pending = pending }
    return core
end
