-- Ask.lua (#90, docs/CRAFTERS-CHAT.md sections 4 and 5): the "!pp" commands'
-- core, several clients on one simulated guild whose messages arrive in the
-- order and at the times each test picks; the one-answer rule against every
-- timeline the plan's review found (Codex F1, F3, F4, F5, F13, F14). Every
-- name and GUID is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local P = loadPure("Wire.lua", "Ask.lua")
local Ask, Wire = P.Ask, P.Wire

--------------------------------------------------------------------------------
-- The parser and the delay
--------------------------------------------------------------------------------

local function parsed(s)
    local w, r = Ask.Parse(s)
    return w and (w .. "|" .. r) or "nil"
end
eq(parsed("!pp craft |Hitem:7001|h[X]|h"), "craft||Hitem:7001|h[X]|h", "!pp, a word, the rest")
eq(parsed("!PP Artisan   x"), "artisan|x", "  any case, the word lowercased, spaces trimmed")
eq(parsed("!pp\tcraft"), "craft|", "  a tab, no rest")
eq(parsed("!ppcraft x"), "nil", "  no space after !pp: not a command")
eq(parsed("!pp "), "nil", "  no word")
eq(parsed(" !pp craft x"), "nil", "  not at the start")
eq(parsed("qui fait !pp craft"), "nil", "  inside a sentence")
eq(parsed("!craft x"), "nil", "  !craft alone isn't ours")
eq(parsed(nil), "nil", "  nothing")
local d1 = Ask.Delay("Player-1-00000009:craft:i7001", "Player-1-00000001")
eq(d1, Ask.Delay("Player-1-00000009:craft:i7001", "Player-1-00000001"), "a client's delay: the same every time")
local spread, steps = {}, true
for i = 1, 200 do
    local v = Ask.Delay("Player-1-00000009:craft:i" .. i, "Player-1-00000001")
    if v < 0.3 - 1e-9 or v > 3.0 + 1e-9 then steps = false end
    local k = (v - 0.3) / 0.03
    if math.abs(k - math.floor(k + 0.5)) > 1e-6 then steps = false end
    spread[math.floor(v)] = true
end
check(steps, "  between 0.3 and 3.0 s, in 30 ms steps")
check(spread[0] and spread[1] and spread[2], "  spread over the range")
eq(#Wire.Encode("PA", "1", "Player-4395-0ABCDEF0:craft:e123456"), 43, "PA: a claim is a short line")

--------------------------------------------------------------------------------
-- The simulated guild
--------------------------------------------------------------------------------

local clock, timers, clients, outputs, roster
local function after(s, fn) timers[#timers + 1] = { at = clock + s, fn = fn, n = #timers } end
-- A client hitch: s seconds pass at once, then every timer due runs at the
-- late clock (Codex on #157).
local function hitch(s)
    clock = clock + s
    while true do
        local best, bi
        for i, t in ipairs(timers) do
            if t.at <= clock + 1e-9 and (not best or t.at < best.at - 1e-9) then best, bi = t, i end
        end
        if not best then break end
        table.remove(timers, bi)
        best.fn()
    end
end
local function advance(s)
    local target = clock + s
    while true do
        local best, bi
        for i, t in ipairs(timers) do
            if t.at <= target + 1e-9 and (not best or t.at < best.at - 1e-9) then best, bi = t, i end
        end
        if not best then break end
        table.remove(timers, bi)
        clock = math.max(clock, best.at)
        best.fn()
    end
    clock = target
end

-- The guild: names to GUIDs. Z is the asker, often without the addon.
local GUID = { A = "Player-1-00000001", B = "Player-1-00000002", C = "Player-1-00000003",
               Z = "Player-1-00000009" }
local NAME = { A = "Aline Dubois", B = "Bastien Roy", C = "Chloé Morin", Z = "Zoé Martin" }

-- transit[from][to]: seconds a claim takes; false: lost. Default 0.05.
local transit
local function reset()
    clock, timers, clients, outputs, transit = 0, {}, {}, {}, {}
    roster = {}
    for k, g in pairs(GUID) do roster[NAME[k]] = { guid = g, name = NAME[k] } end
    Ask.Delay = Ask._delay
end
Ask._delay = Ask.Delay
local function delays(t) Ask.Delay = function(q, guid) for k, g in pairs(GUID) do if g == guid then return t[k] end end end end

local function hop(from, to)
    local t = transit[from] and transit[from][to]
    if t == nil then return 0.05 end
    return t
end

-- A client: listening (the switch), able (the pack), busy, home; queue holds
-- its sends until flush; result false fails them. lookup can be narrowed.
local function client(k, opts)
    opts = opts or {}
    local c = { k = k, listening = true, able = true, busy = false, home = true, queue = false, result = true,
                held = {}, claims = 0, listened = {} }
    local function leave(m)
        if m.still and not m.still() then m.done(false, "stale"); return end
        if not c.result then m.done(false, 1); return end
        c.claims = c.claims + 1
        local _, fields = Wire.Decode(m.text)
        for other, o in pairs(clients) do
            local t = hop(k, other)
            if t then after(t, function() o.core.OnClaim(fields, NAME[k]) end) end
        end
        m.done(true)
    end
    c.flush = function()
        local held = c.held
        c.held = {}
        for _, m in ipairs(held) do leave(m) end
    end
    c.cmd = { id = "craft", words = { "craft", "artisan" },
              listening = function() return c.listening end,
              enabled = function() return c.able end,
              key = function(rest) return rest:match("^(%w+)") end,
              answer = function(key, max) c.max = max; return c.answerText or ("réponse " .. key) end,
              prepare = function() if c.prepare then c.prepare() end end }
    c.core = Ask.NewCore({
        now = function() return clock end,
        after = after,
        isSecret = function(v) return v == "SECRET" end,
        send = function(text, done, still)
            local m = { text = text, done = done, still = still }
            if not (m.still == nil or m.still()) then return done(false, "stale") end
            if c.queue then c.held[#c.held + 1] = m else leave(m) end
        end,
        whisper = function(text, name) outputs[#outputs + 1] = { from = k, kind = "whisper", text = text, to = name, at = clock } end,
        print = function(text) outputs[#outputs + 1] = { from = k, kind = "print", text = text, at = clock } end,
        home = function() return c.home end,
        lookup = function(name)
            if c.unknown and c.unknown[name] then return nil end
            return roster[name]
        end,
        byGuid = function(g) for _, r in pairs(roster) do if r.guid == g then return r end end end,
        self = function() return GUID[k] end,
        busy = function() return c.busy end,
        suffix = function() return " (Parse Partout)" end,
        listen = function(on) c.listened[#c.listened + 1] = on end,
    })
    c.core.Add(c.cmd)
    clients[k] = c
    return c
end

-- Z says a line in guild chat; at[k]: when client k sees it (default 0).
local function say(text, at, who)
    who = who or "Z"
    for k, c in pairs(clients) do
        local t = at and at[k] or 0
        after(t, function() c.core.OnGuildChat(text, NAME[who], GUID[who]) end)
    end
end
local function ready() advance(Ask.HOLDOFF + 1) end   -- past the session's holdoff
local function summary()
    local out = {}
    for _, o in ipairs(outputs) do out[#out + 1] = o.from .. ":" .. o.kind end
    return table.concat(out, ",")
end

--------------------------------------------------------------------------------
-- One question, one answer
--------------------------------------------------------------------------------

reset()
local a, b, c3 = client("A"), client("B"), client("C")
ready()
delays({ A = 0.3, B = 1.0, C = 2.0 })
say("!pp craft potion")
advance(10)
eq(#outputs, 1, "three clients able: one answer")
eq(outputs[1].kind, "whisper", "  a whisper")
eq(outputs[1].to, "Zoé Martin", "  to the asker, by the roster's name")
eq(outputs[1].text, "réponse potion (Parse Partout)", "  the command's answer, then the suffix")
eq(a.claims + b.claims + c3.claims, 1, "  one claim: the others heard it before their own delay")
eq(a.max, 255 - #" (Parse Partout)", "  the answer's budget leaves room for the suffix")

-- Everyone able, as for "!pp info" (#168): 40 clients, the real hashed delays,
-- a claim taking 0.4 s to arrive. Several may claim; one answers.
reset()
for i = 1, 40 do
    local k = "N" .. i
    GUID[k], NAME[k] = string.format("Player-1-%08X", 4096 + i * 7919), "Membre Numero" .. i
    roster[NAME[k]] = { guid = GUID[k], name = NAME[k] }
    transit[k] = setmetatable({}, { __index = function() return 0.4 end })
    client(k)
end
ready()
for i = 1, 20 do
    outputs = {}
    say("!pp craft potion" .. i)
    advance(12)
    eq(#outputs, 1, "40 clients able, question " .. i .. ": one answer")
end
for i = 1, 40 do GUID["N" .. i], NAME["N" .. i] = nil, nil end

-- Two claims in flight: both cross, the lowest GUID answers, whatever the order.
reset()
a, b = client("A"), client("B")
ready()
delays({ A = 0.31, B = 0.30 })
transit = { A = { B = 0.5 }, B = { A = 0.5 } }
say("!pp craft potion")
advance(10)
eq(a.claims + b.claims, 2, "two claims crossing on the wire")
eq(summary(), "A:whisper", "  one answer, from the lowest GUID (A), though B claimed first")

-- Codex F1's timeline: A at 0.30, its claim reaching B at 0.64; B claims at
-- 0.60, reaching A at 0.90. A 0.5 s window would give two answers.
reset()
a, b = client("A"), client("B")
ready()
local t0 = clock
delays({ A = 0.30, B = 0.60 })
transit = { A = { A = 0.04, B = 0.34 }, B = { B = 0.08, A = 0.30 } }
say("!pp craft potion")
advance(10)
eq(a.claims + b.claims, 2, "Codex F1: both claimed")
eq(summary(), "A:whisper", "  one answer: the 3.1 s window holds both claims")

-- Codex F3: B's claim queued in ChatThrottleLib; A's heard first drops it.
reset()
a, b = client("A"), client("B")
b.queue = true
ready()
delays({ A = 0.30, B = 0.25 })   -- B (the higher GUID here? no: B is higher) claims first, queued
say("!pp craft potion")
advance(0.5)
eq(#b.held, 1, "Codex F3: B's claim waits in the queue")
b.flush()
eq(b.claims, 0, "  A's claim heard first: the queued one never leaves")
advance(10)
eq(summary(), "A:whisper", "  one answer")

-- A claim received before the question: no attempt of one's own.
reset()
a, b = client("A"), client("B")
ready()
delays({ A = 0.3, B = 0.3 })
say("!pp craft potion", { B = 1.5 })
advance(10)
eq(b.claims, 0, "a claim heard before the question: B never claims")
eq(summary(), "A:whisper", "  one answer")

-- No echo of one's own claim: that client never answers.
reset()
a, b = client("A"), client("B")
ready()
delays({ A = 0.3, B = 2.5 })
transit = { A = { A = false } }
say("!pp craft potion")
advance(10)
eq(#outputs, 0, "A's echo lost: A stays silent, and B, having heard A, too (zero beats two)")

--------------------------------------------------------------------------------
-- The asker with the addon (Codex F4)
--------------------------------------------------------------------------------

reset()
a, b = client("A"), client("B")
local z = client("Z")
ready()
say("!pp craft potion")
advance(10)
eq(summary(), "Z:print", "the asker able to answer: the line in their own chat, no whisper")
eq(outputs[1].text, "réponse potion", "  without the suffix")
eq(outputs[1].at - clock + 10 >= Ask.WINDOW - 1e-6, true, "  only once the window has closed")

-- The asker's claim slow to reach the others: they claim too, the asker still wins.
reset()
a, b, z = client("A"), client("B"), client("Z")
ready()
delays({ A = 0.3, B = 0.32 })
transit = { Z = { A = 1.0, B = 1.0 }, A = { B = 0.5 }, B = { A = 0.5 } }
say("!pp craft potion")
advance(10)
eq(a.claims + b.claims + z.claims, 3, "the asker's claim slow: everyone claims")
eq(summary(), "Z:print", "  the asker wins every window: one output")

-- The asker's claim failed: no local line; one whisper instead.
reset()
a, b, z = client("A"), client("B"), client("Z")
z.result = false
ready()
delays({ A = 0.3, B = 0.4 })
say("!pp craft potion")
advance(10)
eq(summary(), "A:whisper", "the asker's claim failed: no local line, one whisper")

-- The asker can't answer (no pack): the others whisper them.
reset()
a, z = client("A"), client("Z")
z.able = false
ready()
say("!pp craft potion")
advance(10)
eq(summary(), "A:whisper", "the asker without the pack: a whisper")

--------------------------------------------------------------------------------
-- The lifecycle (Codex F5)
--------------------------------------------------------------------------------

-- A loading screen during the window: that client is silent, never resumed.
reset()
a, b = client("A"), client("B")
ready()
delays({ A = 0.3, B = 2.0 })
say("!pp craft potion")
advance(1)
a.core.Left()
advance(1)
a.core.Entered()
advance(10)
eq(#outputs, 0, "A in a loading screen in its window: silent; B yields to A's claim (zero beats two)")

-- The switch off with a claim queued: it never leaves.
reset()
a, b = client("A"), client("B")
a.queue = true
ready()
delays({ A = 0.3, B = 2.0 })
say("!pp craft potion")
advance(0.5)
a.listening = false
a.core.Toggled()
a.flush()
eq(a.claims, 0, "the switch off with a claim queued: it never leaves")
a.listening = true
a.core.Toggled()
advance(10)
eq(summary(), "B:whisper", "  B answers; A, back on, doesn't resume")
eq(a.listened[#a.listened], true, "  the shell told the command listens again")

-- The session's holdoff: no claim for 62 s, the claims heard still recorded.
reset()
a, b = client("A"), client("B")
advance(10)
say("!pp craft potion")
advance(10)
eq(a.claims + b.claims, 0, "after login: 62 s without claiming")
advance(Ask.HOLDOFF)
say("!pp craft elixir")
advance(10)
eq(summary(), "A:whisper", "  then answering")

-- A client still holding off records a claim; a repeat it then hears is settled.
reset()
a = client("A")
ready()
b = client("B")       -- B just logged in: holding off
say("!pp craft potion")
advance(10)
eq(summary(), "A:whisper", "B logged in late: A answers")
advance(52.1)         -- 62.1 s after the question: B's holdoff over, A's claim still held
say("!pp craft potion")
advance(10)
eq(summary(), "A:whisper", "  the repeat within 62 s: settled for both, no second answer")

-- A loading screen's end holds off too.
reset()
a = client("A")
ready()
a.core.Entered()
say("!pp craft potion")
advance(10)
eq(a.claims, 0, "after a loading screen: no claim for 62 s")

-- Codex F5's timeline: B off while A answers, B on, the same question again.
reset()
a, b = client("A"), client("B")
ready()
b.listening = false
b.core.Toggled()
say("!pp craft potion")
advance(10)
b.listening = true
b.core.Toggled()
advance(5)
say("!pp craft potion")
advance(10)
eq(summary(), "A:whisper", "Codex F5: B turned on after A answered; the repeat gets no second answer")
eq(b.claims, 0, "  B holds off after the switch")

-- Listening but not able (the pack not loaded yet): claims recorded.
reset()
a, b = client("A"), client("B")
b.able = false
ready()
say("!pp craft potion")
advance(10)
b.able = true
advance(5)
say("!pp craft potion")
advance(10)
eq(summary(), "A:whisper", "B's pack loaded after A's claim: the repeat stays settled")
eq(b.claims, 0, "  B never claims it")

-- Codex F14: B turned on 0.5 s after the question; the repeat at 59.9 s
-- reaches B at 60.8 s.
reset()
a, b = client("A"), client("B")
ready()
b.listening = false
b.core.Toggled()
local s0 = clock
say("!pp craft potion")
advance(0.5)
b.listening = true
b.core.Toggled()
advance(59.4)
say("!pp craft potion", { A = 0.05, B = 0.9 })
advance(10)
eq(summary(), "A:whisper", "Codex F14: the repeat near the 60 s boundary: no second answer")

-- The same question after 62 s: answered again.
reset()
a = client("A")
ready()
say("!pp craft potion")
advance(10)
say("!pp craft potion")
advance(10)
eq(#outputs, 1, "the same question within 60 s: nothing more")
advance(Ask.SETTLED)
say("!pp craft potion")
advance(10)
eq(#outputs, 2, "  after 62 s: answered again")

--------------------------------------------------------------------------------
-- Disagreeing clients: they yield (Codex F13, the protocol)
--------------------------------------------------------------------------------

reset()
a, b = client("A"), client("B")
b.unknown = { [NAME.A] = true }    -- B's roster read lacks A
ready()
delays({ A = 0.30, B = 0.33 })
transit = { A = { B = 0.5 }, B = { A = 0.5 } }
say("!pp craft potion")
advance(10)
check(#outputs <= 1, "Codex F13: B can't resolve A's claim: at most one answer")
eq(summary(), "A:whisper", "  A, seeing both, wins; B yields")

reset()
a, b = client("A"), client("B")
a.unknown = { [NAME.B] = true }    -- now A, the lowest, can't resolve B
ready()
delays({ A = 0.30, B = 0.33 })
transit = { A = { B = 0.5 }, B = { A = 0.5 } }
say("!pp craft potion")
advance(10)
eq(#outputs, 0, "  the lowest yields, the other defers to it: zero, never two")

-- A claim of an unknown protocol: yield, even when we'd win.
reset()
a = client("A")
ready()
delays({ A = 0.3 })
say("!pp craft potion")
advance(0.5)
eq(a.claims, 1, "A claimed")
a.core.OnClaim({ "2", GUID.Z .. ":craft:potion" }, NAME.C)
advance(10)
eq(#outputs, 0, "a claim of a protocol we don't know in the window: A yields, though its GUID is the lowest")
reset()
a = client("A")
ready()
delays({ A = 1.0 })
say("!pp craft potion")
advance(0.5)
a.core.OnClaim({ "2", GUID.Z .. ":craft:potion" }, NAME.B)
advance(10)
eq(a.claims, 0, "  heard before our own delay: we never claim")

-- Switched off and on again inside its window: the attempt ends for good.
reset()
a, b = client("A"), client("B")
ready()
delays({ A = 0.3, B = 2.0 })
say("!pp craft potion")
advance(1)
eq(a.claims, 1, "A claimed")
a.listening = false
a.core.Toggled()
a.listening = true
a.core.Toggled()
advance(10)
eq(#outputs, 0, "A off then on in its window: it never answers; B defers to A's claim (zero beats two)")

--------------------------------------------------------------------------------
-- Who may answer
--------------------------------------------------------------------------------

reset()
a = client("A")
ready()
a.busy = true
say("!pp craft potion")
advance(10)
eq(#outputs, 0, "busy (combat, an instance, chat lockdown): no answer")
a.busy = false
advance(Ask.SETTLED)

say("!pp craft")                -- no key
say("!pp inconnu potion")       -- an unknown word
say("bonjour !pp craft potion") -- not at the start
advance(10)
eq(a.claims, 0, "no key, an unknown word, not at the start: nothing")
a.core.OnGuildChat("SECRET", NAME.Z, GUID.Z)
a.core.OnGuildChat("!pp craft potion", "SECRET", GUID.Z)
a.core.OnGuildChat("!pp craft potion", NAME.Z, "SECRET")
a.core.OnGuildChat("!pp craft potion", NAME.Z, "")
a.core.OnGuildChat("!pp craft potion", "Inconnu Total", "Player-1-0000FFFF")
advance(10)
eq(a.claims, 0, "a secret text, sender or GUID, no GUID, an asker not in the roster: nothing")
a.home = false
say("!pp craft potion")
advance(10)
eq(a.claims, 0, "outside Parse Partout: nothing")
a.home = true
say("!pp artisan potion")
advance(10)
eq(summary(), "A:whisper", "!pp artisan: the same command")
eq(a.core._entries()[GUID.Z .. ":craft:potion"] ~= nil, true, "  one question id for both words")

-- Asked while able, then busy at the window's end: no answer.
reset()
a = client("A")
ready()
say("!pp craft potion")
advance(1)
a.busy = true
advance(10)
eq(#outputs, 0, "busy when the window closes: no answer")

-- Two commands (#168): turning one off never ends the other's answer, whose
-- claim the other clients have heard (Codex on #314).
reset()
a = client("A")
local infoOn = true
local info = { id = "info", words = { "info" }, listening = function() return infoOn end, enabled = function() return true end,
               key = function() return "1" end, answer = function() return "liens" end }
a.core.Add(info)
ready()
say("!pp craft potion")
say("!pp info")
advance(3.2)
infoOn = false
a.core.Toggled()
advance(12)
eq(#outputs, 1, "info turned off while both answers wait: one leaves")
eq(outputs[1] and outputs[1].text, "réponse potion (Parse Partout)", "  the craft's")
infoOn = true
a.core.Toggled()
advance(Ask.HOLDOFF + 1)
outputs = {}
say("!pp info")
advance(3.2)
a.listening = false
a.core.Toggled()
advance(12)
eq(outputs[1] and outputs[1].text, "liens (Parse Partout)", "  and the reverse: craft off, info's answer leaves")

-- Every command off: the shell stops listening.
reset()
a = client("A")
a.listening = false
a.core.Toggled()
eq(a.listened[#a.listened], false, "every command off: the shell stops listening")
eq(a.core.Listening(), false, "  Listening says so")

--------------------------------------------------------------------------------
-- The limits: 6 a minute, paced whispers, the bytes
--------------------------------------------------------------------------------

reset()
a = client("A")
ready()
for i = 1, 7 do say("!pp craft item" .. i) end
advance(10)
eq(#outputs, 6, "seven questions at once: six answers")
local paced = true
for i = 2, #outputs do if outputs[i].at - outputs[i - 1].at < Ask.PACE - 1e-9 then paced = false end end
check(paced, "  the whispers 0.2 s apart (M3)")
advance(Ask.RATE_SPAN)
say("!pp craft item8")
advance(10)
eq(#outputs, 7, "  a minute later: answering again")

-- A hitch over the queued whispers: still 0.2 s apart (Codex on #157).
reset()
a = client("A")
ready()
for i = 1, 3 do say("!pp craft item" .. i) end
while #outputs == 0 do advance(0.05) end
hitch(1)
advance(5)
eq(#outputs, 3, "three answers, a hitch after the first")
paced = true
for i = 2, #outputs do if outputs[i].at - outputs[i - 1].at < Ask.PACE - 1e-9 then paced = false end end
check(paced, "  each timed from the one before it went, never a burst")

-- Busy after winning: the queued whispers aren't sent (Codex on #157).
reset()
a = client("A")
ready()
for i = 1, 3 do say("!pp craft item" .. i) end
while #outputs == 0 do advance(0.05) end
a.busy = true
advance(5)
eq(#outputs, 1, "in combat after the first whisper: the queued ones dropped")
a.busy = false
advance(Ask.SETTLED)
say("!pp craft item9")
advance(10)
eq(#outputs, 2, "  out of it: answering again")

-- A loading screen after the first whisper: the queued ones end with it.
reset()
a = client("A")
ready()
for i = 1, 3 do say("!pp craft item" .. i) end
while #outputs == 0 do advance(0.05) end
a.core.Left()
advance(5)
eq(#outputs, 1, "a loading screen after the first whisper: the queued ones dropped")

-- Two commands share the limit.
reset()
a = client("A")
local info = { id = "info", words = { "info" }, listening = function() return true end,
               enabled = function() return true end, key = function() return "-" end,
               answer = function() return "liens" end }
a.core.Add(info)
ready()
for i = 1, 4 do say("!pp craft item" .. i) end
for _, who in ipairs({ "A", "B", "C" }) do
    after(0, function() a.core.OnGuildChat("!pp info", NAME[who], GUID[who]) end)
end
advance(10)
eq(#outputs, 6, "two commands: six answers a minute between them")

-- The answer and its suffix fit in 255 bytes; a longer one isn't sent.
reset()
a = client("A")
ready()
a.answerText = string.rep("é", 119)            -- 238 bytes + 16
say("!pp craft potion")
advance(10)
eq(#outputs[1].text, 254, "an answer within its budget: sent with the suffix")
a.answerText = string.rep("x", 240)            -- 240 + 16 = 256
say("!pp craft elixir")
advance(10)
eq(#outputs, 1, "  one past it: nothing sent")

done("test_ask")
