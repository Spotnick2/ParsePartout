-- Share.lua: the guild's shared records (#5, docs/ALTS.md section 4), a small
-- transport later features reuse: each client publishes its own record per
-- topic, and keeps every guildmate's newest one. Pure, every client call
-- injected (Hello.lua's pattern), so several clients can be tested on one
-- simulated guild (tests/test_share.lua). ShareLive.lua builds the real one.
--
-- A topic is a two-letter wire kind ("AL", the alts) whose rules stay the
-- feature's: what its record says, what is valid, what a change means. The
-- transport only carries, orders and keeps records:
--   - FIRST-HAND ONLY: a record is its sender's own, keyed by the sender's
--     GUID; nothing is relayed, digested or elected (F1, F7). A newcomer
--     learns a record only from its owner.
--   - A line counts only on GUILD, from exactly one roster member, in the
--     live home guild.
--   - Newest rev wins; equal revs with different text: the lower text wins,
--     so every client converges. A rev more than FUTURE s ahead of the
--     server clock is refused.
--   - A departure (a complete roster read without the GUID) retires the
--     record, keeping its rev as a floor: a rejoined member's record counts
--     again from a claim at that rev or newer, heard while a member (F10).
--
-- Wire, on GUILD at BULK priority:
--   <topic> 1 <rev> <i>/<n> <payload>     one part of a record: the payload's
--       space-separated tokens, split on whole tokens over n <= 3 lines,
--       765 bytes of payload at most (F14)
--   AQ <topic>                            "send me your records": each client
--       owes one answer, its own record, however many asks it hears (F7)
--
-- Sending (the owner's rule: nothing in combat, nothing in a loading screen):
--   - a topic's record once a session, FIRST_MIN..MAX s after the last
--     loading screen; DEBOUNCE s after it changes (Changed);
--   - then, once a session, an AQ, unless one was heard in ASK_QUIET s;
--   - an AQ heard makes one pending answer per topic (later asks coalesce),
--     paid ANSWER_MIN..MAX s later, or when COOLDOWN s have passed since our
--     last record; any record we send pays it;
--   - each line is checked again as it leaves (Comm.Send's still): the same
--     loading generation, home, out of combat and chat lockdown, and the
--     topic's record still at the rev being sent, so a record that changed
--     meanwhile never leaves (F17).
-- Receiving: in combat or a loading screen, lines are kept raw (BUFFER at
-- most, the oldest dropped) and handled DRAIN per frame afterwards.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Share = {}
PP.Share = Share

Share.VERSION = "1"            -- the line format; another one is ignored
Share.SCHEMA = 1               -- the saved store's; a newer one is read-only
Share.PRIORITY = "BULK"
Share.FIRST_MIN, Share.FIRST_MAX = 20, 60
Share.DEBOUNCE = 10
Share.COOLDOWN = 600
Share.ASK_QUIET = 600
Share.ANSWER_MIN, Share.ANSWER_MAX = 2, 30
Share.POLL = 30                -- s between tries while a send is owed but can't leave
Share.RETRY = 60               -- s before the one retry of a failed send
Share.MAX_PARTS = 3
Share.MAX_BYTES = 765          -- a record's payload, all parts together
Share.MAX_OPEN = 8             -- records being assembled at once
Share.ASSEMBLY_TTL = 30
Share.BUFFER = 200
Share.DRAIN = 10
Share.FUTURE = 300
Share.FLOOR_TTL = 180 * 86400
Share.CAP = 2000               -- records and floors per topic and guild

local MAX_REV = 1e13           -- digits a rev may have: a server time, plus changes

-- deps (all functions):
--   send(text, channel, target, done, still, prio)   Comm.Send
--   now()  serverTime()  after(s, fn)  random(lo, hi)
--   home()        the LIVE guild is Parse Partout and is the roster's guild
--   guild()       its key, or nil
--   lookup(name)  the ONE roster row with that name ({ guid, ... }), or nil
--   combat()      in combat: nothing is sent or handled
--   lockdown()    chat lockdown: nothing is sent
--   store(code, guild)   the saved table for that topic and guild, made if
--                 absent, or nil (no saved data yet: kept for the session)
--   fail(key, err)       the failure recorder
function Share.NewCore(d)
    local Wire = PP.Wire
    local core = {}
    local topics, order = {}, {}
    local loading, worldGen = true, 0      -- the client starts in a loading screen
    local assemblies, open = {}, 0
    local buffer, draining = {}, false
    local presentPending, applyPresent     -- departures read in combat or a loading screen: guid -> true
    local memory = {}                      -- session stores: no saved data, or a newer schema's

    local function canSend() return not loading and d.home() and not d.combat() and not d.lockdown() end
    local function canHandle() return not loading and not d.combat() end

    ----------------------------------------------------------------------------
    -- The store: { v, records = { [guid] = { rev, text, heard } },
    --              floors = { [guid] = { rev, at } } }; unknown fields kept.
    ----------------------------------------------------------------------------
    local function storeOf(t)
        local g = d.guild()
        if not g then return nil end
        local s = d.store(t.code, g)
        if type(s) ~= "table" or (type(s.v) == "number" and s.v > Share.SCHEMA) or (s.v ~= nil and type(s.v) ~= "number") then
            local k = t.code .. "\0" .. g
            memory[k] = memory[k] or { v = Share.SCHEMA, records = {}, floors = {} }
            return memory[k]
        end
        s.v = s.v or Share.SCHEMA
        if type(s.records) ~= "table" then s.records = {} end
        if type(s.floors) ~= "table" then s.floors = {} end
        return s
    end

    ----------------------------------------------------------------------------
    -- Sending
    ----------------------------------------------------------------------------

    -- The record's lines: tokens split on whole tokens, each line checked by
    -- Wire; nil and why when it can't be sent whole.
    local function lines(code, rev, tokens)
        local parts, cur, bytes = {}, {}, 0
        local function fits(list)
            return Wire.Encode(code, Share.VERSION, rev, "1/1", table.concat(list, " ")) ~= nil
        end
        for _, tok in ipairs(tokens) do
            if type(tok) ~= "string" or tok == "" or tok:find(" ", 1, true) then return nil, "token" end
            bytes = bytes + #tok + 1
            cur[#cur + 1] = tok
            if not fits(cur) then
                cur[#cur] = nil
                if #cur == 0 then return nil, "token too long" end
                parts[#parts + 1] = table.concat(cur, " ")
                cur = { tok }
                if not fits(cur) then return nil, "token too long" end
            end
        end
        parts[#parts + 1] = table.concat(cur, " ")
        if #parts > Share.MAX_PARTS or bytes - 1 > Share.MAX_BYTES then return nil, "too long" end
        local out = {}
        for i, p in ipairs(parts) do
            out[i] = Wire.Encode(code, Share.VERSION, rev, i .. "/" .. #parts, p)
            if not out[i] then return nil, "too long" end
        end
        return out
    end

    local sendRecord, tryAsk
    local function poll(t)
        if t.polling then return end
        t.polling = true
        d.after(Share.POLL, function()
            t.polling = false
            if t.owed then sendRecord(t) end
            tryAsk(t)
        end)
    end

    -- The session's ask (t.askOwed, once its first record left) is owed
    -- until it LEAVES: a line held back by combat or a loading screen, or a
    -- failure, is tried again; an ask heard within ASK_QUIET settles it
    -- (Codex on #180).
    function tryAsk(t)
        if not t.askOwed or t.asking then return end
        if (t.heardAsk and d.now() - t.heardAsk < Share.ASK_QUIET) or not t.spec.receiving() then
            t.askOwed = false
            return
        end
        if not canSend() then
            if not loading and d.home() then poll(t) end
            return
        end
        t.asking = true
        t.askGen = (t.askGen or 0) + 1
        local mine, gen = t.askGen, worldGen
        d.send(Wire.Encode("AQ", t.code), "GUILD", nil, function(ok, code)
            if mine ~= t.askGen then return end
            t.asking = false
            if ok then
                t.askOwed, t.askFailures = false, 0
            elseif code == "stale" then
                tryAsk(t)                      -- held back: again when it can
            else
                t.askFailures = (t.askFailures or 0) + 1
                if t.askFailures < 2 then d.after(Share.RETRY, function() tryAsk(t) end)
                else t.askOwed, t.askFailures = false, 0 end
            end
        end, function()
            if t.heardAsk and d.now() - t.heardAsk < Share.ASK_QUIET then return false end   -- (Codex on #180)
            return mine == t.askGen and gen == worldGen and canSend() and t.spec.receiving()
        end, Share.PRIORITY)
    end

    -- Sends the topic's current record, now if it can leave, else as soon as
    -- it can (t.owed). A record that changes while it is being sent is sent
    -- again once this one is done.
    function sendRecord(t)
        t.owed = true
        if t.sending then t.again = true; return end
        if not canSend() then
            if not loading and d.home() then poll(t) end
            return
        end
        local rec = t.spec.claim()
        if type(rec) ~= "table" or type(rec.rev) ~= "number" or type(rec.tokens) ~= "table" then
            t.owed, t.pending = false, false
            -- Nothing of ours to say: a topic with `ask` still asks for the
            -- guild's records once a session (CORE-BANK.md section 4, F4).
            if t.spec.ask and not t.askedSession then
                t.askedSession, t.askOwed = true, true
                tryAsk(t)
            end
            return
        end
        local out, why = lines(t.code, rec.rev, rec.tokens)
        if not out then
            t.owed, t.pending = false, false
            d.fail("share:" .. t.code, why)
            return
        end
        t.sending, t.again = true, false
        t.sendGen = (t.sendGen or 0) + 1
        local mine, gen, rev = t.sendGen, worldGen, rec.rev
        local function still()
            if mine ~= t.sendGen or gen ~= worldGen or not canSend() then return false end
            local now = t.spec.claim()
            return type(now) == "table" and now.rev == rev
        end
        local left, failed, stale, reported = 0, false, false, 0
        for _, text in ipairs(out) do
            d.send(text, "GUILD", nil, function(ok, code)
                if mine ~= t.sendGen then return end
                reported = reported + 1
                if ok then left = left + 1 elseif code == "stale" then stale = true else failed = true end
                if reported < #out then return end
                t.sending = false
                if left == #out then
                    t.owed, t.pending, t.failures = false, false, 0
                    t.lastSent, t.firstDone = d.now(), true
                    if t.spec.sent then t.spec.sent(rev) end
                    if not t.askedSession then t.askedSession, t.askOwed = true, true end
                    tryAsk(t)
                    if t.again then t.again = false; sendRecord(t) end
                elseif stale or t.again then
                    t.again = false
                    sendRecord(t)              -- held back, or changed: the current one, when it can
                elseif failed then
                    t.failures = (t.failures or 0) + 1
                    if t.failures < 2 then
                        d.after(Share.RETRY, function() if t.owed then sendRecord(t) end end)
                    else
                        t.owed, t.pending, t.failures = false, false, 0   -- the next ask may try again
                    end
                end
            end, still, Share.PRIORITY)
        end
    end

    -- The session's first record, FIRST_MIN..MAX s after a loading screen.
    local function arm(t)
        if t.firstDone then return end
        local gen = worldGen
        d.after(d.random(Share.FIRST_MIN, Share.FIRST_MAX), function()
            if gen == worldGen and not t.firstDone then sendRecord(t) end
        end)
    end

    -- An AQ's answer: our record, unless one left within COOLDOWN s.
    local function pay(t)
        if not t.pending then return end
        if t.lastSent and d.now() - t.lastSent < Share.COOLDOWN then
            d.after(Share.COOLDOWN - (d.now() - t.lastSent), function() pay(t) end)
            return
        end
        sendRecord(t)
    end

    ----------------------------------------------------------------------------
    -- Receiving
    ----------------------------------------------------------------------------

    local function dropAssembly(key)
        if assemblies[key] then assemblies[key], open = nil, open - 1 end
    end
    local function sweep()
        local now = d.now()
        for key, a in pairs(assemblies) do
            if now - a.at > Share.ASSEMBLY_TTL then dropAssembly(key) end
        end
    end

    -- Past CAP entries (records and floors): the oldest floors go first, then
    -- the records heard longest ago. Run at Prune and whenever a new GUID's
    -- record is added (Codex on #180).
    local function enforceCap(t, s)
        local all = {}
        for guid, f in pairs(s.floors) do all[#all + 1] = { guid = guid, floor = true, at = type(f) == "table" and tonumber(f.at) or 0 } end
        for guid, r in pairs(s.records) do
            all[#all + 1] = { guid = guid, at = type(r) == "table" and tonumber(r.heard) or 0 }
        end
        if #all <= Share.CAP then return end
        table.sort(all, function(a, b)
            if (a.floor and true or false) ~= (b.floor and true or false) then return a.floor == true end
            if a.at ~= b.at then return a.at < b.at end
            return a.guid < b.guid
        end)
        for i = 1, #all - Share.CAP do
            local e = all[i]
            if e.floor then s.floors[e.guid] = nil
            else
                s.records[e.guid] = nil
                if t.spec.changed then t.spec.changed(e.guid) end
            end
        end
    end

    local function commit(t, guid, rev, text)
        local s = storeOf(t)
        if not s then return end
        local tokens = {}
        for tok in text:gmatch("%S+") do tokens[#tokens + 1] = tok end
        if not t.spec.accept(guid, rev, tokens) then return end   -- (Comm's handler catches a throw)
        local r = s.records[guid]
        if type(r) == "table" and type(r.rev) == "number" then
            if rev < r.rev then return end
            if rev == r.rev then
                if text == r.text then r.heard = d.serverTime() return end
                if type(r.text) == "string" and text > r.text then return end
            end
            r.rev, r.text, r.heard = rev, text, d.serverTime()   -- in place: unknown fields kept
        else
            local new = s.floors[guid] == nil
            s.records[guid] = { rev = rev, text = text, heard = d.serverTime() }
            s.floors[guid] = nil
            if new then enforceCap(t, s) end
            if t.spec.changed then t.spec.changed(guid) end
            return
        end
        s.floors[guid] = nil
        if t.spec.changed then t.spec.changed(guid) end
    end

    -- One record line from a resolved member, out of combat and loading.
    local function handleRecord(t, guid, fields)
        if fields[1] ~= Share.VERSION then return end
        local revText, part, payload = fields[2], fields[3], fields[4]
        if type(revText) ~= "string" or not revText:find("^%d+$") or #revText > 13 then return end
        local rev = tonumber(revText)
        if not rev or rev >= MAX_REV or rev > d.serverTime() + Share.FUTURE then return end
        local i, n = (type(part) == "string" and part or ""):match("^(%d)/(%d)$")
        i, n = tonumber(i), tonumber(n)
        if not i or i < 1 or n > Share.MAX_PARTS or i > n then return end
        if type(payload) ~= "string" or #payload > Share.MAX_BYTES then return end
        local s = storeOf(t)
        if not s then return end
        local r, f = s.records[guid], s.floors[guid]
        if type(r) == "table" and type(r.rev) == "number" and rev < r.rev then return end
        if type(f) == "table" and type(f.rev) == "number" and rev < f.rev then return end
        if n == 1 then return commit(t, guid, rev, payload) end
        sweep()
        local key = t.code .. "\0" .. guid .. "\0" .. revText .. "\0" .. n
        local a = assemblies[key]
        if not a then
            if open >= Share.MAX_OPEN then return end
            a = { parts = {}, got = 0, bytes = 0, at = d.now(), guid = guid, code = t.code }
            assemblies[key], open = a, open + 1
        end
        if a.parts[i] ~= nil then
            if a.parts[i] ~= payload then dropAssembly(key) end     -- conflicting duplicates: none of it
            return
        end
        if a.bytes + #payload > Share.MAX_BYTES then dropAssembly(key) return end
        a.parts[i], a.got, a.bytes = payload, a.got + 1, a.bytes + #payload
        if a.got < n then return end
        dropAssembly(key)
        commit(t, guid, rev, table.concat(a.parts, " ", 1, n))
    end

    local function handle(item)
        local t = topics[item.code]
        if not t or not t.spec.receiving() then return end
        if item.kind == "AQ" then
            t.heardAsk = d.now()
            if not t.pending then
                t.pending = true
                d.after(d.random(Share.ANSWER_MIN, Share.ANSWER_MAX), function() pay(t) end)
            end
            return
        end
        handleRecord(t, item.guid, item.fields)
    end

    -- Retires each GUID in gone that has a record, its rev kept as a floor.
    function applyPresent(gone)
        presentPending = nil
        for _, t in ipairs(order) do
            local st = storeOf(t)
            if st then
                local out = {}
                for guid in pairs(gone) do
                    if st.records[guid] ~= nil then out[#out + 1] = guid end
                end
                table.sort(out)
                for _, guid in ipairs(out) do
                    local r = st.records[guid]
                    st.records[guid] = nil
                    st.floors[guid] = { rev = type(r) == "table" and tonumber(r.rev) or 0, at = d.serverTime() }
                    if t.spec.changed then t.spec.changed(guid) end
                end
            end
        end
    end

    local function drain()
        if presentPending and canHandle() then applyPresent(presentPending) end
        if draining then return end
        draining = true
        local function step()
            if not canHandle() or not d.home() then draining = false return end
            for _ = 1, Share.DRAIN do
                local item = table.remove(buffer, 1)
                if not item then draining = false return end
                handle(item)
            end
            if #buffer == 0 then draining = false return end
            d.after(0, step)
        end
        step()
    end

    -- A decoded message (Comm has checked secrets, the prefix and our echo).
    function core.OnMessage(kind, fields, channel, sender)
        if channel ~= "GUILD" or type(fields) ~= "table" then return end
        local code = kind == "AQ" and fields[1] or kind
        local t = type(code) == "string" and topics[code]
        if not t or not t.spec.receiving() or not d.home() then return end
        local row = d.lookup(sender)
        if not row or type(row.guid) ~= "string" then return end
        local item = { kind = kind, code = code, guid = row.guid, fields = fields }
        if not canHandle() or #buffer > 0 then
            buffer[#buffer + 1] = item
            if #buffer > Share.BUFFER then table.remove(buffer, 1) end
            if canHandle() then drain() end
            return
        end
        handle(item)
    end

    ----------------------------------------------------------------------------
    -- The client's moments
    ----------------------------------------------------------------------------

    -- A loading screen ended: lines held meanwhile are handled, and the
    -- session's first records wait their delay from now.
    function core.Entered()
        loading, worldGen = false, worldGen + 1
        drain()
        for _, t in ipairs(order) do
            if not t.firstDone then arm(t) elseif t.owed then sendRecord(t) end
            tryAsk(t)
        end
    end

    -- A loading screen starts: sends in flight are dropped (still says no,
    -- and their reports are ignored); a record being sent is owed again.
    function core.Left()
        loading, worldGen = true, worldGen + 1
        for _, t in ipairs(order) do
            if t.sending then t.owed = true end
            t.sendGen, t.sending = (t.sendGen or 0) + 1, false
            t.askGen, t.asking = (t.askGen or 0) + 1, false     -- an ask in flight stays owed
        end
    end

    -- Combat ended: held lines are handled, owed records tried.
    function core.Wake()
        drain()
        for _, t in ipairs(order) do
            if t.owed and not t.sending then sendRecord(t) end
            tryAsk(t)
        end
    end

    local function forget(code)
        for i = #buffer, 1, -1 do
            if not code or buffer[i].code == code then table.remove(buffer, i) end
        end
        for key, a in pairs(assemblies) do
            if not code or a.code == code then dropAssembly(key) end
        end
    end

    -- The guild changed: nothing held or pending is kept; records are owed
    -- to the new guild.
    function core.GuildChanged()
        forget(nil)
        presentPending = nil
        for _, t in ipairs(order) do
            t.sendGen = (t.sendGen or 0) + 1
            t.sending, t.owed, t.pending, t.again, t.firstDone = false, false, false, false, false
            t.askGen, t.asking, t.askOwed, t.askedSession = (t.askGen or 0) + 1, false, false, false
            t.lastSent, t.heardAsk, t.failures = nil, nil, 0
            if not loading then arm(t) end
        end
    end

    -- A complete roster read: every record whose GUID isn't on it is retired,
    -- its rev kept as a floor. Held lines and assemblies of former members go
    -- at once; the stores and the topics' changed() wait, in combat or a
    -- loading screen, for the drain (Codex on #180).
    function core.Present(guids)
        for i = #buffer, 1, -1 do
            if not guids[buffer[i].guid] then table.remove(buffer, i) end
        end
        for key, a in pairs(assemblies) do
            if not guids[a.guid] then dropAssembly(key) end
        end
        -- Every absence seen counts, even if a later read has them back
        -- before the drain: a rejoin needs a fresh claim (Codex on #180).
        local gone = presentPending or {}
        for _, t in ipairs(order) do
            local st = storeOf(t)
            if st then
                for guid in pairs(st.records) do
                    if not guids[guid] then gone[guid] = true end
                end
            end
        end
        if canHandle() then applyPresent(gone) else presentPending = gone end
    end

    -- Floors older than FLOOR_TTL go; past CAP, the oldest floors, then the
    -- records heard longest ago.
    function core.Prune()
        local now = d.serverTime()
        for _, t in ipairs(order) do
            local s = storeOf(t)
            if s then
                for guid, f in pairs(s.floors) do
                    if type(f) ~= "table" or type(f.at) ~= "number" or now - f.at > Share.FLOOR_TTL then s.floors[guid] = nil end
                end
                enforceCap(t, s)
            end
        end
    end

    ----------------------------------------------------------------------------
    -- Topics
    ----------------------------------------------------------------------------

    -- spec:
    --   code          two capitals, the wire kind (not "AQ")
    --   receiving()   the topic's switch: on, it asks, answers and records
    --   claim()       this client's record now, { rev = number, tokens = { ... } },
    --                 or nil (nothing to say). Called when sending and again as
    --                 each line leaves (keep it cheap): a different rev and the
    --                 line doesn't.
    --                 It may be a withdrawal while receiving() is off.
    --   accept(guid, rev, tokens)   whether a guildmate's record is valid
    --   changed(guid)   optional: that guildmate's record changed or went
    --   sent(rev)       optional: our record at rev left whole
    --   ask             optional: the session's AQ goes out even when claim()
    --                   has nothing to say (a member who leads no core has no
    --                   BG record, yet needs the leads'; CORE-BANK.md, F4)
    -- Returns a handle: Changed() (our record changed: sent DEBOUNCE s later),
    -- Toggled() (receiving() changed), Records() (the guild's records by GUID,
    -- read only), Record(guid).
    function core.Topic(spec)
        assert(type(spec.code) == "string" and spec.code:find("^%u%u$") and spec.code ~= "AQ", "Share: a topic is two capitals")
        assert(not topics[spec.code], "Share: topic " .. spec.code .. " twice")
        local t = { code = spec.code, spec = spec }
        topics[spec.code], order[#order + 1] = t, t
        if not loading then arm(t) end
        local h = {}
        function h.Changed()
            t.debounce = (t.debounce or 0) + 1
            local mine = t.debounce
            d.after(Share.DEBOUNCE, function() if mine == t.debounce then sendRecord(t) end end)
        end
        function h.Toggled()
            forget(t.code)
            t.pending = false
            t.askGen, t.asking, t.askOwed, t.askedSession = (t.askGen or 0) + 1, false, false, false
            if spec.receiving() then t.firstDone = false end
            h.Changed()
        end
        function h.Records()
            local s = storeOf(t)
            return s and s.records or {}
        end
        function h.Record(guid)
            local s = storeOf(t)
            return s and s.records[guid] or nil
        end
        return h
    end

    core._test = {
        buffer = function() return buffer end,
        open = function() return open end,
        topic = function(code) return topics[code] end,
        lines = lines,
    }
    return core
end

return Share
