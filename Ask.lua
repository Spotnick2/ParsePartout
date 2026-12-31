-- Ask.lua: the guild's "!pp <word>" commands (#90, docs/CRAFTERS-CHAT.md
-- sections 4 and 5): a guildmate types "!pp craft [item]" in guild chat, and
-- ONE Parse Partout client answers, by a whisper. A protocol core with every
-- client call injected (Hello.lua's pattern), so several clients can be
-- tested on one simulated guild. Pure: loaded with every global forbidden in
-- its tests. AskLive.lua builds the real one; CraftersAsk.lua is the first
-- command.
--
-- One answer: each client able to answer waits a delay hashed from the
-- question and its own GUID, then claims it (PA, on GUILD) unless a claim
-- was heard. The first claim a client receives, its own echo included, opens
-- a WINDOW; when it closes, the asker wins if they claimed, else the lowest
-- GUID among the claimants, and only the winner answers. Every client sees
-- the same claimants, so they agree, provided a claim reaches every client
-- within WINDOW / 2 (1.5 s; section 5.4). A claimant a client can't resolve,
-- or a protocol it doesn't know, makes it yield: zero answers beats two.
--
-- Wire: PA <protocol> <q>, q = <asker GUID>:<command id>:<key>.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Ask = {}
PP.Ask = Ask

Ask.KIND = "PA"
Ask.PROTOCOL = "1"
Ask.DELAY_MIN, Ask.DELAY_STEP, Ask.DELAY_STEPS = 0.3, 0.03, 90   -- 0.3 to 3.0 s
Ask.WINDOW = 3.1        -- s: more than twice the 1.5 s a claim may take (section 5.4)
Ask.SETTLED = 62        -- s a question stays claimed: 60, and 2 for a late guild line (Codex F14)
Ask.HOLDOFF = 62        -- s without claiming after the claims heard may be incomplete
Ask.RATE, Ask.RATE_SPAN = 6, 60    -- answers a minute, every command together
Ask.PACE = 0.2          -- s between two whispers (M3: a burst lost half)
Ask.MAX_BYTES = 255

-- "!pp <word> <rest>": the word lowercased, and the rest; nil for anything
-- else. ASCII letters only: the words are ours.
function Ask.Parse(text)
    if type(text) ~= "string" then return nil end
    local word, rest = text:match("^![Pp][Pp][ \t]+([A-Za-z]+)(.*)$")
    if not word then return nil end
    return word:lower(), (rest:gsub("^[ \t]+", ""))
end

-- A question's delay for one client, the same every time it's computed:
-- DELAY_MIN plus a step from a hash of the question and the client's GUID.
function Ask.Delay(q, guid)
    local h = 5381
    local s = q .. "|" .. tostring(guid)
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
    return Ask.DELAY_MIN + (h % (Ask.DELAY_STEPS + 1)) * Ask.DELAY_STEP
end

-- deps (all functions):
--   now()   after(s, fn)   isSecret(v)
--   send(text, done, still)   a GUILD addon message (Comm.Send's contract:
--               done(ok, code) once; still() asked again as a queued
--               message leaves, false and it never does)
--   whisper(text, name)   print(text)   the answer, to the asker or to us
--   home()      the LIVE guild is Parse Partout and is the roster's
--   lookup(name)  the ONE roster row with that name, or nil
--   byGuid(guid)  the roster row with that GUID, or nil
--   self()      our GUID
--   busy()      combat, an instance or chat lockdown: no claim, no answer
--   suffix()    " (Parse Partout)", in the guild's language
--   listen()    optional: told when the commands listening change
-- A command (core.Add): { id, words = { ... }, listening(), enabled(),
--   key(rest) -> key or nil, answer(key, maxBytes) -> text or nil,
--   prepare(key) optional, before enabled() is asked (load its data) }.
function Ask.NewCore(d)
    local core = {}
    local commands, byId, byWord = {}, {}, {}
    local entries = {}          -- q -> { expires, asker, name, cmd, key, attempt, window }
    local gen = 0               -- a loading screen, a guild change: every attempt ends
    local answers = {}          -- the times of our answers, the last RATE_SPAN
    local outbox, draining = {}, false

    local function listening(cmd) return cmd.listening() and d.home() end

    local function prune(now)
        for q, e in pairs(entries) do
            if e.expires <= now and not (e.window and not e.window.closed) then entries[q] = nil end
        end
    end

    -- What an attempt and a queued whisper are made under: the session's
    -- generation and the command's own, so one command's switch never ends
    -- another's answer, whose claim the others already heard (Codex on #314).
    local function stamp(cmd) return gen .. ":" .. (cmd.gen or 0) end

    local function holdoff(cmd, now) cmd.holdUntil = now + Ask.HOLDOFF end

    -- Able to answer now: listening, the command's data, not busy, the live guild.
    local function able(cmd)
        return listening(cmd) and not d.busy() and cmd.enabled() == true
    end

    -- Within RATE answers in RATE_SPAN, reserved now (at the win, Codex F6).
    local function reserve(now)
        local kept = {}
        for _, t in ipairs(answers) do if now - t < Ask.RATE_SPAN then kept[#kept + 1] = t end end
        answers = kept
        if #answers >= Ask.RATE then return false end
        answers[#answers + 1] = now
        return true
    end

    -- The whispers, one at a time: each is checked again as it leaves (combat,
    -- an instance, the lockdown, the switch, the guild: Codex on #157), and
    -- the next is timed from when this one went, so a hitch that makes several
    -- timers due at once never turns them into a burst (M3: a burst lost half).
    local function drain()
        local job = table.remove(outbox, 1)
        if not job then draining = false; return end
        if job.gen ~= stamp(job.cmd) or not able(job.cmd) then return drain() end
        d.whisper(job.text, job.name)
        d.after(Ask.PACE, drain)
    end

    local function output(e, myGen)
        local now = d.now()
        if myGen ~= stamp(e.cmd) or not able(e.cmd) then return end
        local suffix = d.suffix() or ""
        local text = e.cmd.answer(e.key, Ask.MAX_BYTES - #suffix)
        if type(text) ~= "string" or text == "" or #text + #suffix > Ask.MAX_BYTES then return end
        if not reserve(now) then return end
        if e.asker == d.self() then
            d.print(text)
            return
        end
        outbox[#outbox + 1] = { gen = myGen, cmd = e.cmd, text = text .. suffix, name = e.name }
        if draining then return end
        draining = true
        -- Draining stops only PACE after its last whisper, so a new one can go now.
        d.after(0, drain)
    end

    local function close(e)
        local w = e.window
        w.closed = true
        local a = e.attempt
        -- We are among the claimants only through our own echo (Comm's KEEP_ECHO):
        -- a claim of ours that never came back can't win (Codex F2).
        if not a or a.gen ~= stamp(e.cmd) or a.dead or w.yield then return end
        local winner
        if w.claimants[e.asker] then
            winner = e.asker
        else
            for g in pairs(w.claimants) do if not winner or g < winner then winner = g end end
        end
        if winner ~= d.self() then return end
        output(e, a.gen)
    end

    -- The delay is over: the claim, unless still() says no as it leaves (a claim
    -- heard, the attempt ended, no longer able), now or from the queue (Codex F3).
    local function fire(e, a)
        local function still()
            return a.gen == stamp(e.cmd) and not a.dead and not e.claimed and able(e.cmd)
        end
        local text = PP.Wire.Encode(Ask.KIND, Ask.PROTOCOL, e.q)
        if not text then a.dead = true; return end
        d.send(text, function(ok)
            if not ok then a.dead = true end
        end, still)
    end

    -- A line of guild chat: (text, sender, GUID), as CHAT_MSG_GUILD gives them.
    function core.OnGuildChat(text, sender, guid)
        if d.isSecret(text) or d.isSecret(sender) or d.isSecret(guid) then return end
        if type(guid) ~= "string" or guid == "" or type(sender) ~= "string" then return end
        local word, rest = Ask.Parse(text)
        local cmd = word and byWord[word]
        if not cmd or not listening(cmd) then return end
        local key = cmd.key(rest)
        if type(key) ~= "string" or key == "" then return end
        -- The asker is a roster member, by the GUID the server gave (the
        -- name only addresses the whisper: the roster's, Chuchoter's).
        local row = d.byGuid(guid)
        if not row or row.guid ~= guid then return end
        local now = d.now()
        prune(now)
        local q = guid .. ":" .. cmd.id .. ":" .. key
        if entries[q] then return end      -- asked again, or already claimed: settled
        local e = { q = q, expires = now + Ask.SETTLED, asker = guid, name = row.name, cmd = cmd, key = key }
        entries[q] = e
        if cmd.holdUntil and now < cmd.holdUntil then return end
        if cmd.prepare then cmd.prepare(key) end
        if not able(cmd) then return end
        local me = d.self()
        if not me then return end
        local a = { gen = stamp(cmd) }
        e.attempt = a
        d.after(guid == me and 0 or Ask.Delay(q, me), function() fire(e, a) end)
    end

    -- A claim: PA's fields and the addon message's sender (our own echo too).
    function core.OnClaim(fields, sender)
        if d.isSecret(sender) or type(sender) ~= "string" then return end
        local proto, q = fields[1], fields[2]
        if type(q) ~= "string" then return end
        local asker, id = q:match("^([^:]+):([^:]+):.+$")
        local cmd = id and byId[id]
        if not cmd or not listening(cmd) then return end
        local now = d.now()
        prune(now)
        local e = entries[q]
        if not e then
            e = { q = q, asker = asker, cmd = cmd }
            entries[q] = e
        end
        e.claimed = true
        e.expires = math.max(e.expires or 0, now + Ask.SETTLED)
        local w = e.window
        if w and w.closed then return end   -- settled: a late claim reopens nothing
        if not w then
            w = { claimants = {} }
            e.window = w
            d.after(Ask.WINDOW, function() close(e) end)
        end
        if proto ~= Ask.PROTOCOL then w.yield = true; return end
        local row = d.lookup(sender)
        if not row or type(row.guid) ~= "string" then w.yield = true; return end   -- Codex F13
        w.claimants[row.guid] = true
    end

    local function endAll()
        gen = gen + 1
    end

    -- Which commands listen, after a switch, the pack or the guild changed: one
    -- that stopped forgets its questions and ends its attempts; one that
    -- started holds off, its claims heard so far missing (Codex F5).
    function core.Toggled()
        local now = d.now()
        for _, cmd in ipairs(commands) do
            local on = listening(cmd)
            if on and not cmd.wasListening then holdoff(cmd, now) end
            if not on and cmd.wasListening then
                cmd.gen = (cmd.gen or 0) + 1
                for q, e in pairs(entries) do if e.cmd == cmd then entries[q] = nil end end
            end
            cmd.wasListening = on
        end
        if d.listen then d.listen(core.Listening()) end
    end

    -- A loading screen starts: every attempt ends (Codex F5).
    function core.Left() endAll() end
    -- One ends: claims were missed during it.
    function core.Entered()
        local now = d.now()
        for _, cmd in ipairs(commands) do holdoff(cmd, now) end
    end
    -- Another guild, or none: nothing heard before counts.
    function core.GuildChanged()
        endAll()
        entries = {}
        core.Toggled()
        core.Entered()
    end

    function core.Listening()
        for _, cmd in ipairs(commands) do if listening(cmd) then return true end end
        return false
    end

    function core.Add(cmd)
        commands[#commands + 1] = cmd
        byId[cmd.id] = cmd
        for _, w in ipairs(cmd.words) do byWord[w] = cmd end
        holdoff(cmd, d.now())   -- the session's start: nothing heard yet
        cmd.wasListening = listening(cmd)
        if d.listen then d.listen(core.Listening()) end
    end

    core._entries = function() return entries end
    return core
end
