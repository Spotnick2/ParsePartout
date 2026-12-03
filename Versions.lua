-- Versions.lua: the officers' version check (#18), as a protocol core with
-- every client call injected (GuildSpy's GuildSync pattern), so several
-- cores can be tested on one simulated guild. Pure: loaded with every global
-- forbidden in its tests. Comm.lua builds the real one.
--
-- A leader's "Vérifier" sends VQ <nonce> on GUILD. Every client running the
-- addon, any rank, answers only a sender whose CURRENT roster rank is a
-- leader rank, after a random wait, by WHISPER to that sender: VR <nonce>
-- <version>. The asker collects answers until a deadline. Silence only means
-- "no answer": never "not installed" (lockdown, an instance, a whisper that
-- didn't arrive, an older addon).
--
-- Trust: a guild member could forge a message. The transport sender is
-- authenticated against the roster (exactly one member by that name) and
-- rate-limited; a version is as stated (guild-trust model, docs/PLAN.md).

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Versions = {}
PP.Versions = Versions

Versions.ASK_COOLDOWN = 30      -- s between two checks from one asker
Versions.DEADLINE = 15          -- s from a check leaving to its end
Versions.ANSWER_GAP = 30        -- s: one answer per asker in that time
Versions.ANSWERS_PER_MIN = 8    -- answers per minute, all askers together
Versions.JITTER_MIN, Versions.JITTER_MAX = 0.5, 8
Versions.KEEP_DAYS = 60
Versions.MAX_REPORTS = 1000

-- deps (all functions):
--   send(text, channel, target, done)  done(ok, code) once the message left or failed (may be nil)
--   now()      session seconds (waits, cooldowns)      time()  epoch seconds (report dates)
--   after(s, fn)   random(lo, hi)
--   guild()    the guild's key, or nil
--   lookup(name)   the ONE roster row with that name ({guid, name, rank, rankIndex, online}), or nil
--   self()     the player's roster row, or nil
--   isLeader(row)  online()  {[guid] = true}     version()  this client's version text
--   mayAsk()   whether this client may run a check (leader, or a dev build)
--   store(guildKey)  the saved table for that guild: { reports = {}, target = nil }
--   changed()  something the list shows changed
function Versions.NewCore(d)
    local Version, Wire = PP.Version, PP.Wire
    local core = { check = nil, sending = nil, failed = nil, targetState = nil }
    local lastAsk
    local answered, lastAnswer, answerTimes = {}, {}, {}

    local function changed() if d.changed then d.changed() end end

    local function record(g, row, version)
        local s = d.store(g)
        s.reports = s.reports or {}
        s.reports[row.guid] = { n = row.name, v = version, t = d.time() }
        -- The cap holds as reports come in, not only at the next prune (Codex, #21).
        local n = 0
        for _ in pairs(s.reports) do n = n + 1 end
        if n > Versions.MAX_REPORTS then core.Prune(g) end
    end

    -- A version heard outside a check (a hello, Hello.lua): the cache only.
    -- A check keeps its own answers and their times (check.replyAt).
    function core.Record(row, version)
        local g = d.guild()
        if not g or type(row) ~= "table" or type(version) ~= "string" then return end
        record(g, row, version)
        changed()
    end

    -- A check in progress ends without a result.
    function core.Drop()
        if core.check or core.sending then
            core.check, core.sending = nil, nil
            changed()
        end
    end

    -- The guild changed (or we left it): nothing held is about it any more.
    function core.Reset()
        core.check, core.sending, core.failed, core.targetState = nil, nil, nil, nil
        answered, lastAnswer, answerTimes = {}, {}, {}
        changed()
    end

    -- Called on every roster update: a check whose asker lost the right ends.
    function core.RosterChanged()
        if (core.check or core.sending) and not d.mayAsk() then core.Drop() end
    end

    -- Seconds before another check may start (0: now).
    function core.Cooldown()
        if not lastAsk then return 0 end
        return math.max(0, Versions.ASK_COOLDOWN - (d.now() - lastAsk))
    end

    -- The leader's click. true, or false and why.
    function core.Ask()
        local g = d.guild()
        if not g then return false, "noguild" end
        if not d.mayAsk() then return false, "rank" end
        local me = d.self()
        if not me then return false, "roster" end
        if core.Cooldown() > 0 then return false, "cooldown" end
        local myVersion = Version.Safe(d.version())
        lastAsk = d.now()
        local nonce = string.format("%x%x", math.floor(d.now() * 1000) % 1048576, math.floor(d.random(0, 1048575)))
        local text = Wire.Encode("VQ", nonce)
        local sending = { nonce = nonce, guild = g }
        -- A new attempt supersedes the previous check, even if it fails.
        core.sending, core.failed, core.check = sending, nil, nil
        changed()
        d.send(text, "GUILD", nil, function(ok, code)
            if core.sending ~= sending then return end      -- dropped or superseded meanwhile
            core.sending = nil
            if not ok then
                core.failed = { code = code }
                changed()
                return
            end
            if d.guild() ~= g or not d.mayAsk() then changed(); return end
            -- The check starts now that it left: who is online now is who was asked.
            local c = { nonce = nonce, guild = g, snapshot = d.online(), replies = {}, replyAt = {}, over = false,
                        deadline = d.now() + Versions.DEADLINE }
            c.snapshot[me.guid] = true
            if myVersion then
                c.replies[me.guid], c.replyAt[me.guid] = myVersion, d.time()
                record(g, me, myVersion)
            end
            core.check = c
            d.after(Versions.DEADLINE, function()
                if core.check == c then
                    c.over = true
                    changed()
                end
            end)
            changed()
        end)
        return true
    end

    local function answerAllowed(req, nonce)
        local t = d.now()
        if answered[req.guid .. ":" .. nonce] then return false end
        if lastAnswer[req.guid] and t - lastAnswer[req.guid] < Versions.ANSWER_GAP then return false end
        local recent = {}
        for _, at in ipairs(answerTimes) do if t - at < 60 then recent[#recent + 1] = at end end
        answerTimes = recent
        if #answerTimes >= Versions.ANSWERS_PER_MIN then return false end
        answered[req.guid .. ":" .. nonce] = true
        lastAnswer[req.guid] = t
        answerTimes[#answerTimes + 1] = t
        return true
    end

    -- A decoded message from another client (Comm has checked secrets, the
    -- prefix and our own echo).
    function core.OnMessage(kind, fields, channel, sender)
        if kind == "VQ" then
            if channel ~= "GUILD" then return end
            local nonce = fields[1]
            if type(nonce) ~= "string" or #nonce > 16 or not nonce:find("^%x+$") then return end
            local g = d.guild()
            local req = g and d.lookup(sender)
            if not req or not d.isLeader(req) then return end
            if not answerAllowed(req, nonce) then return end
            d.after(d.random(Versions.JITTER_MIN, Versions.JITTER_MAX), function()
                -- Still the same guild, the same leader, still online?
                if d.guild() ~= g then return end
                local again = d.lookup(sender)
                if not again or again.guid ~= req.guid or not d.isLeader(again) or not again.online then return end
                local v = Version.Safe(d.version())
                local text = v and Wire.Encode("VR", nonce, v)
                if text then d.send(text, "WHISPER", sender, nil) end
            end)
        elseif kind == "VR" then
            if channel ~= "WHISPER" then return end
            local c = core.check
            if not c or c.over or fields[1] ~= c.nonce then return end
            if d.guild() ~= c.guild then return end
            if not d.mayAsk() then core.Drop(); return end
            local from = d.lookup(sender)
            if not from or c.replies[from.guid] then return end
            local v = Version.Safe(fields[2])
            if not v then return end
            c.replies[from.guid], c.replyAt[from.guid] = v, d.time()
            record(c.guild, from, v)
            changed()
        end
    end

    -- The target, read from the Guild Information text inside the leader's
    -- click: read(): ok, text. Read OK with a marker: verified; read OK
    -- without one: cleared ("Cible non définie"); unreadable: the last one
    -- read stays, shown with its date, unverified.
    function core.ReadTarget(read)
        local g = d.guild()
        if not g then return end
        local s = d.store(g)
        local ok, text = read()
        if ok then
            local v = Version.Marker(text)
            s.target = v and { v = v, at = d.time() } or nil
            core.targetState = v and "verified" or "none"
        else
            core.targetState = s.target and "unverified" or "unreadable"
        end
        changed()
    end

    -- { v, at, verified } or nil, and the state: "verified", "unverified",
    -- "none" (read, no marker), "unreadable" (never read), nil (not read yet).
    function core.Target()
        local g = d.guild()
        local s = g and d.store(g)
        local t = s and s.target
        if not t then return nil, core.targetState end
        return { v = t.v, at = t.at, verified = core.targetState == "verified" }, core.targetState
    end

    -- The list: Version.Rows over this guild's reports and the check.
    function core.Rows(names, online)
        local g = d.guild()
        local s = g and d.store(g)
        return Version.Rows({ target = core.Target(), check = core.check and core.check.guild == g and core.check or nil,
                              reports = s and s.reports or {}, online = online, names = names })
    end

    -- Old reports go: older than KEEP_DAYS, then the oldest past MAX_REPORTS.
    function core.Prune(g)
        local s = d.store(g)
        local reports = s.reports or {}
        local cutoff = d.time() - Versions.KEEP_DAYS * 86400
        local list = {}
        for guid, r in pairs(reports) do
            if type(r) ~= "table" or type(r.t) ~= "number" or r.t < cutoff then reports[guid] = nil
            else list[#list + 1] = guid end
        end
        if #list > Versions.MAX_REPORTS then
            table.sort(list, function(a, b) return reports[a].t > reports[b].t end)
            for i = Versions.MAX_REPORTS + 1, #list do reports[list[i]] = nil end
        end
        s.reports = reports
    end

    return core
end

return Versions
