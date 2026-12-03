-- Hello.lua: the guild hello and the out-of-date notice (#3), as a protocol
-- core with every client call injected (Versions.lua's pattern), so several
-- clients can be tested on one simulated guild. Pure: loaded with every
-- global forbidden in its tests. Comm.lua builds the real one.
--
-- Wire: HI <version> <flags>, on GUILD only. <version> is the client's
-- (PP.WireVersion: "dev" when unversioned); <flags> holds "d" for a dev build
-- (deploy.ps1 -Version stamps a real number on one) and "a" for an answer.
--
-- The hello: once per session (the addon's load: a /reload says it again),
-- a random 10-30 s after a loading screen ends, in Parse Partout, out of
-- combat and chat lockdown. A loading screen restarts the wait; a send that
-- fails is retried once a minute later; a guild change owes a new hello.
--
-- The notice: one line per session, when a guildmate's hello names a stable
-- release (no pre-release, not from a dev build) newer than ours; ours must
-- parse (a plain "dev" build is never told). The setting is read when the
-- line would print (the shell's notify), and only a printed line counts.
--
-- One answerer: a hello from an older client (not itself an answer, not a
-- dev build) is answered by one newer client, so the notice comes at login.
-- Each client holding a stable release waits a random ANSWER_MIN..MAX for all
-- the older hellos heard meanwhile; any stable hello heard newer than an
-- asker's version (a login hello, an answer, our own once sent) settles that
-- asker; what is left at the end gets ONE answer, at most one per
-- ANSWER_GAP (askers heard within it wait for its end). Best effort: two
-- answers can cross on the wire.
--
-- The setting (d.enabled, "Partager la version de l'addon avec la guilde")
-- is the module's switch: off, nothing is sent, received, recorded or shown,
-- and what was pending ends (Toggled).
--
-- Trust (Versions.lua's): the sender must be exactly one roster member, in
-- the live guild; a version is as stated.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Hello = {}
PP.Hello = Hello

Hello.DELAY_MIN, Hello.DELAY_MAX = 10, 30   -- s after a loading screen
Hello.POLL = 30            -- s between tries while a hello is owed but can't leave
Hello.RETRY = 60           -- s before the one retry of a failed send
Hello.ANSWER_MIN, Hello.ANSWER_MAX = 1, 10
Hello.ANSWER_GAP = 60      -- s: at most one answer in that time
Hello.DUPLICATE = 60       -- s: the same hello from the same sender is heard once

-- deps (all functions):
--   send(text, channel, target, done, still)   done(ok, code) once it left or
--               failed; still() is asked again when a queued message leaves:
--               false and it doesn't (done(false, "stale"))
--   enabled()   the setting: off, nothing is sent, received, recorded or shown
--   now()   after(s, fn)   random(lo, hi)
--   home()      the LIVE guild is Parse Partout and is the roster's guild
--   lookup(name)  the ONE roster row with that name ({guid, name, ...}), or nil
--   version()   this client's version text     dev()  a dev build
--   busy()      combat or chat lockdown: nothing leaves now
--   record(row, version)   the version reports' cache (Versions.lua)
--   notify(heard, mine)    print the notice if the setting allows; true if printed
function Hello.NewCore(d)
    local Version, Wire = PP.Version, PP.Wire
    local core = {}
    local owed, armed, sending, failures, retryAt = true, false, false, 0, nil
    local worldGen, sendGen, polling = 0, 0, false   -- the wait after a loading screen; the send in flight
    local waiting, answerGen, answerTimer, lastAnswer = {}, 0, false, nil
    local seen, noticed = {}, false

    -- Our version as a stable release (no pre-release, not a dev build), or nil.
    local function stable(v, dev)
        if dev then return nil end
        local p = Version.Parse(v)
        if not p or p.pre then return nil end
        return v
    end
    local function mine() return Version.Safe(d.version()) end
    local function myStable() local v = mine(); return v and stable(v, d.dev()) end

    local function encode(answer)
        local flags = (d.dev() and "d" or "") .. (answer and "a" or "")
        return Wire.Encode("HI", mine() or "dev", flags)
    end

    -- A stable hello at `v` settles every asker it would inform.
    local function settle(v)
        for guid, asked in pairs(waiting) do
            if Version.Compare(asked, v) == -1 then waiting[guid] = nil end
        end
    end

    local attempt
    local function poll()
        if polling then return end
        polling = true
        d.after(Hello.POLL, function()
            polling = false
            attempt()
        end)
    end

    function attempt()
        if not owed or not armed or sending or not d.enabled() then return end
        if retryAt and d.now() < retryAt then return end   -- the retry waits its full minute (its timer comes)
        if not d.home() or d.busy() then
            if d.home() then poll() end
            return
        end
        local text = encode(false)
        if not text then owed = false; return end
        sending = true
        local mineGen = sendGen
        -- Checked again when a queued message really leaves (ChatThrottleLib):
        -- still this attempt, still allowed, still free and home.
        local function still() return mineGen == sendGen and d.enabled() and d.home() and not d.busy() end
        d.send(text, "GUILD", nil, function(ok, code)
            if mineGen ~= sendGen then return end    -- a loading screen, a guild change, the setting since
            sending = false
            if ok then
                owed, retryAt = false, nil
                local s = myStable()
                if s then settle(s) end
            elseif code == "stale" then
                poll()                               -- held back when it would have left: not a failure
            else
                failures = failures + 1
                if failures < 2 then
                    retryAt = d.now() + Hello.RETRY
                    d.after(Hello.RETRY, attempt)
                else
                    owed = false
                end
            end
        end, still)
    end

    -- A loading screen ended: the hello waits its delay from now.
    function core.Entered()
        worldGen, armed = worldGen + 1, false
        local mineGen = worldGen
        d.after(d.random(Hello.DELAY_MIN, Hello.DELAY_MAX), function()
            if mineGen ~= worldGen then return end
            armed = true
            attempt()
        end)
    end

    -- A loading screen starts: the wait and any send in flight are dropped.
    function core.Left()
        worldGen, sendGen, armed, sending = worldGen + 1, sendGen + 1, false, false
    end

    -- Combat ended, the fallback poll: try again.
    function core.Wake() attempt() end

    -- Nothing pending holds: no send in flight, no answer waiting.
    local function drop()
        sendGen, sending, failures, retryAt = sendGen + 1, false, 0, nil
        waiting, answerGen, answerTimer = {}, answerGen + 1, false
        seen = {}
    end

    -- The guild changed: a hello is owed to the new one. The wait after the
    -- loading screen goes on (the guild is often learnt during it).
    function core.GuildChanged()
        drop()
        owed = true
        attempt()
    end

    -- The setting (d.enabled) changed. Off: everything pending ends; on: a
    -- hello is owed, as on joining.
    function core.Toggled()
        drop()
        owed = d.enabled()
        attempt()
    end

    local answer
    local function scheduleAnswer(delay)
        answerTimer = true
        local mineGen = answerGen
        d.after(delay, function() if mineGen == answerGen then answer() end end)
    end

    function answer()
        answerTimer = false
        if next(waiting) == nil or not d.enabled() then return end
        -- Within a minute of our last answer: the askers wait for the next one.
        if lastAnswer and d.now() - lastAnswer < Hello.ANSWER_GAP then
            return scheduleAnswer(lastAnswer + Hello.ANSWER_GAP - d.now() + d.random(Hello.ANSWER_MIN, Hello.ANSWER_MAX))
        end
        if not d.home() or d.busy() then waiting = {}; return end
        local text = encode(true)
        waiting = {}
        if not text then return end
        local before, at = lastAnswer, d.now()
        lastAnswer = at
        local mineGen, mineWorld = answerGen, worldGen
        local function still()
            return mineGen == answerGen and mineWorld == worldGen and d.enabled() and d.home() and not d.busy()
        end
        d.send(text, "GUILD", nil, function(ok, code)
            -- Held back as it would have left: it never did, so it doesn't count.
            if code == "stale" and lastAnswer == at then lastAnswer = before end
            local s = ok and myStable()
            if s then settle(s) end
        end, still)
    end

    -- A decoded HI from another client (Comm has checked secrets, the prefix
    -- and our own echo).
    function core.OnMessage(kind, fields, channel, sender)
        if kind ~= "HI" or channel ~= "GUILD" then return end
        if not d.enabled() or not d.home() then return end
        local row = d.lookup(sender)
        if not row then return end
        local v = Version.Safe(fields[1])
        if not v then return end
        local flags = type(fields[2]) == "string" and fields[2] or ""
        local dev, isAnswer = flags:find("d", 1, true) ~= nil, flags:find("a", 1, true) ~= nil
        local heard = stable(v, dev)
        -- 1. It settles the askers it would inform, duplicate or not.
        if heard then settle(heard) end
        -- 2. The same hello again within DUPLICATE: nothing more.
        local s = seen[row.guid]
        if s and s.v == v and s.f == flags and d.now() - s.at < Hello.DUPLICATE then return end
        seen[row.guid] = { v = v, f = flags, at = d.now() }
        -- 3. The officers' version list.
        d.record(row, dev and "dev" or v)
        local my = mine()
        -- 4. The notice, once.
        if heard and not noticed and my and Version.Compare(heard, my) == 1 then
            if d.notify(heard, my) then noticed = true end
        end
        -- 5. An older client's login hello: we may answer it.
        local myS = myStable()
        if not isAnswer and not dev and myS and Version.Compare(v, myS) == -1 then
            waiting[row.guid] = v
            if not answerTimer then scheduleAnswer(d.random(Hello.ANSWER_MIN, Hello.ANSWER_MAX)) end
        end
    end

    core._test = {
        owed = function() return owed end,
        waiting = function() return waiting end,
        noticed = function() return noticed end,
    }
    return core
end

return Hello
