-- Hello.lua (#3): the guild hello, the out-of-date notice and the one
-- answerer, as several protocol cores on one simulated guild (test_versions'
-- pattern); then the core on the real client (Comm.lua), the setting and the
-- officers' version list.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local P = loadPure("Wire.lua", "Version.lua", "Hello.lua")
local Hello, Wire = P.Hello, P.Wire

eq(Wire.Encode("HI", "1.2.0", ""), "PP1\tHI\t1.2.0\t", "HI: version and empty flags")
local k, f = Wire.Decode("PP1\tHI\t1.2.0\tda")
check(k == "HI" and f[1] == "1.2.0" and f[2] == "da", "  decoded with its flags")
k, f = Wire.Decode("PP1\tHI\t1.2.0\t")
check(k == "HI" and f[2] == "", "  empty flags decode as empty")

--------------------------------------------------------------------------------
-- The simulated guild
--------------------------------------------------------------------------------

local clock, timers, clients, sent
local function after(s, fn) timers[#timers + 1] = { at = clock + s, fn = fn } end
local function advance(s)
    local target = clock + s
    while true do
        local best, bi
        for i, t in ipairs(timers) do if t.at <= target and (not best or t.at < best.at) then best, bi = t, i end end
        if not best then break end
        table.remove(timers, bi)
        clock = math.max(clock, best.at)
        best.fn()
    end
    clock = target
end
local function reset() clock, timers, clients, sent = 0, {}, {}, {} end

-- A client: its version, dev flag, delays (hello: c.delay; answer: c.wait),
-- busy / home / result switches; what it printed and recorded.
local function client(name, version, opts)
    opts = opts or {}
    local c = { name = name, version = version, dev = opts.dev == true, delay = opts.delay or 10,
                wait = opts.wait or 2, busy = false, home = true, result = true, allow = true,
                enabled = true, queue = false, held = {}, calls = 0, notices = {}, records = {} }
    -- What the transport does with one message: still() asked as it leaves
    -- (now, or when a queued one is flushed), then the result, then delivery.
    local function leave(m)
        if m.still and not m.still() then
            if m.done then m.done(false, "stale") end
            return
        end
        sent[#sent + 1] = { from = name, text = m.text, channel = m.channel, ok = c.result }
        if m.done then m.done(c.result) end
        if c.result then
            local kind, fields = Wire.Decode(m.text)
            for other, o in pairs(clients) do
                if other ~= name then o.core.OnMessage(kind, fields, m.channel, name) end
            end
        end
    end
    c.flush = function()
        local held = c.held
        c.held = {}
        for _, m in ipairs(held) do leave(m) end
    end
    c.core = Hello.NewCore({
        send = function(text, channel, target, done, still)
            c.calls = c.calls + 1
            local m = { text = text, channel = channel, done = done, still = still }
            if c.queue then c.held[#c.held + 1] = m else leave(m) end
        end,
        enabled = function() return c.enabled end,
        now = function() return clock end,
        after = after,
        random = function(lo, hi) return lo == Hello.DELAY_MIN and c.delay or c.wait end,
        home = function() return c.home end,
        lookup = function(n) return clients[n] and { guid = "G-" .. n, name = n } or nil end,
        version = function() return c.version end,
        dev = function() return c.dev end,
        busy = function() return c.busy end,
        record = function(row, v) c.records[#c.records + 1] = row.name .. "=" .. v end,
        notify = function(heard, mine)
            if not c.allow then return false end
            c.notices[#c.notices + 1] = heard .. "<" .. mine
            return true
        end,
    })
    clients[name] = c
    return c
end
local function hellos(from, flags)
    local n = 0
    for _, s in ipairs(sent) do
        local kind, fields = Wire.Decode(s.text)
        if kind == "HI" and (not from or s.from == from) and (flags == nil or fields[2] == flags) and s.ok then n = n + 1 end
    end
    return n
end
local function answers() return hellos(nil, "a") end
-- Someone else's hello reaching `c`.
local function hear(c, from, version, flags, channel)
    c.core.OnMessage("HI", { version, flags or "" }, channel or "GUILD", from)
end

--------------------------------------------------------------------------------
-- The login hello
--------------------------------------------------------------------------------

reset()
local a = client("Aline Dubois", "1.2.0")
a.core.Entered()
advance(9)
eq(hellos(), 0, "the hello waits its delay")
advance(1)
eq(hellos("Aline Dubois", ""), 1, "  then says its version on GUILD")
eq(sent[1].channel, "GUILD", "  on GUILD")
advance(300)
a.core.Wake()
eq(hellos(), 1, "  once a session")

reset()
a = client("Aline Dubois", "1.2.0")
a.busy = true
a.core.Entered()
advance(10)
eq(hellos(), 0, "in combat or lockdown: it waits")
advance(Hello.POLL)
eq(hellos(), 0, "  still busy at the poll")
eq(a.calls, 0, "  not even handed to the transport")
a.busy = false
advance(Hello.POLL)
eq(hellos(), 1, "  the poll sends it once free")
reset()
a = client("Aline Dubois", "1.2.0")
a.busy = true
a.core.Entered()
advance(10)
a.busy = false
a.core.Wake()
eq(hellos(), 1, "  or the end of combat")

reset()
a = client("Aline Dubois", "1.2.0")
a.home = false
a.core.Entered()
advance(100)
eq(hellos(), 0, "outside Parse Partout: nothing")
a.home = true
a.core.GuildChanged()
eq(hellos(), 1, "  joining it: the hello")
a.core.GuildChanged()
eq(hellos(), 2, "  a guild change owes another")

reset()
a = client("Aline Dubois", "1.2.0")
a.core.Entered()
advance(5)
a.core.Left()
advance(10)
eq(hellos(), 0, "a loading screen drops the wait")
a.core.Entered()
advance(9)
eq(hellos(), 0, "  which starts again with the new world")
advance(1)
eq(hellos(), 1, "  then the hello")

reset()
a = client("Aline Dubois", "1.2.0")
a.result = false
a.core.Entered()
advance(10)
eq(#sent, 1, "a failed send")
advance(Hello.RETRY)
eq(#sent, 2, "  is retried once")
advance(Hello.RETRY * 3)
eq(#sent, 2, "  then given up for the session")

reset()
a = client("Aline Dubois", "1.2.0", { dev = true })
a.core.Entered()
advance(10)
eq(hellos("Aline Dubois", "d"), 1, "a dev build marks its hello")

-- The guild learnt during the wait after the loading screen (Codex, #54).
reset()
a = client("Aline Dubois", "1.2.0")
a.home = false
a.core.Entered()
advance(3)
a.home = true
a.core.GuildChanged()
eq(hellos(), 0, "the guild learnt during the wait: not yet")
advance(7)
eq(hellos(), 1, "  the wait goes on and ends in the hello")

-- A failed send's retry waits its full minute, whatever wakes it (Codex, #54).
reset()
a = client("Aline Dubois", "1.2.0")
a.result = false
a.core.Entered()
advance(10)
advance(5)
a.core.Wake()
advance(Hello.POLL)
eq(#sent, 1, "after a failure, a wakeup or a poll doesn't use the retry early")
a.result = true
advance(Hello.RETRY)
eq(hellos(), 1, "  the retry, a minute on")

-- A queued hello is asked again when it would really leave (Codex, #54).
reset()
a = client("Aline Dubois", "1.2.0")
a.queue = true
a.core.Entered()
advance(10)
eq(#a.held, 1, "the hello waits in the transport's queue")
a.busy = true
a.flush()
eq(#sent, 0, "  combat by the time it would leave: it doesn't")
a.busy = false
advance(Hello.POLL)
a.flush()
eq(hellos(), 1, "  sent at a later poll, out of combat")
eq(#a.held, 0, "  once")
reset()
a = client("Aline Dubois", "1.2.0")
a.queue = true
a.core.Entered()
advance(10)
a.core.Left()
a.flush()
eq(#sent, 0, "a loading screen in between: the queued hello doesn't leave")
a.core.Entered()
advance(10)
a.flush()
eq(hellos(), 1, "  the new world's wait sends it, once")
reset()
client("Olga Vieux", "1.0.0")
n1 = client("Nina Un", "1.2.0", { wait = 2 })
n1.queue = true
hear(n1, "Olga Vieux", "1.0.0")
advance(3)
n1.busy = true
n1.flush()
eq(answers(), 0, "a queued answer in combat by then: it doesn't leave")
do
    reset()
    client("Olga Vieux", "1.0.0")
    local n2 = client("Nina Un", "1.2.0", { wait = 2 })
    n2.queue = true
    hear(n2, "Olga Vieux", "1.0.0")
    advance(3)
    eq(#n2.held, 1, "an answer queued")
    n2.core.Left()
    n2.core.Entered()
    n2.flush()
    eq(answers(), 0, "  a loading screen before it leaves: it doesn't")
end
reset()
client("Olga Vieux", "1.0.0")
n1 = client("Nina Un", "1.2.0", { wait = 2 })
n1.queue = true
hear(n1, "Olga Vieux", "1.0.0")
advance(3)
n1.busy = true
n1.flush()
n1.busy, n1.queue = false, false
advance(5)
hear(n1, "Olga Vieux", "1.0.1")
advance(3)
eq(answers(), 1, "  and doesn't count against the minute: the next asker gets one")
reset()
client("Olga Vieux", "1.0.0"); client("Oscar Vieux", "1.0.0")
n1 = client("Nina Un", "1.2.0", { wait = 2 })
hear(n1, "Olga Vieux", "1.0.0")
advance(1)
n1.busy = true
advance(2)
n1.busy = false
eq(answers(), 0, "busy when the answer is due: none")
eq(n1.calls, 0, "  not even handed to the transport")
advance(5)
hear(n1, "Oscar Vieux", "1.0.0")
advance(3)
eq(answers(), 1, "  nor does that count against the minute")

-- The module's switch (CLAUDE.md: every feature module has one).
reset()
a = client("Aline Dubois", "1.1.0")
client("Carl Martin", "1.2.0"); client("Olga Vieux", "1.0.0")
a.enabled = false
a.core.Entered()
advance(60)
hear(a, "Carl Martin", "1.2.0")
hear(a, "Olga Vieux", "1.0.0")
advance(20)
check(#sent == 0 and #a.records == 0 and #a.notices == 0, "off: nothing sent, recorded or shown")
eq(a.calls, 0, "  nor even tried")
a.enabled = true
a.core.Toggled()
eq(hellos("Aline Dubois", ""), 1, "on again: the hello")
a.enabled = false
a.core.Toggled()
a.enabled = true
a.core.Toggled()
eq(hellos("Aline Dubois", ""), 2, "  off and on after it left: a new one is owed")
reset()
client("Olga Vieux", "1.0.0")
n1 = client("Nina Un", "1.2.0", { wait = 5 })
hear(n1, "Olga Vieux", "1.0.0")
n1.enabled = false
n1.core.Toggled()
n1.enabled = true
advance(10)
eq(answers(), 0, "turned off with an answer waiting: it ends")

--------------------------------------------------------------------------------
-- The notice
--------------------------------------------------------------------------------

reset()
a = client("Aline Dubois", "1.1.0")
client("Carl Martin", "1.2.0"); client("Dora Pin", "1.3.0")
hear(a, "Carl Martin", "1.2.0")
eq(table.concat(a.notices, ","), "1.2.0<1.1.0", "a newer release: the notice")
hear(a, "Dora Pin", "1.3.0")
eq(#a.notices, 1, "  once a session")

local function notices(version, heard, flags, opts)
    reset()
    local c = client("Aline Dubois", version, opts)
    client("Carl Martin", "x")
    hear(c, "Carl Martin", heard, flags)
    return table.concat(c.notices, ",")
end
eq(notices("1.2.0", "1.2.0"), "", "the same version: nothing")
eq(notices("1.2.0", "1.1.0"), "", "an older one: nothing")
eq(notices("1.2.0", "1.3.0-beta1"), "", "a pre-release: nothing")
eq(notices("1.2.0", "1.3.0", "d"), "", "a dev build's number: nothing")
eq(notices("1.2.0", "dev"), "", "dev: nothing")
eq(notices("dev", "1.3.0"), "", "our own plain dev build: never told")
eq(notices("1.2.0-beta1", "1.2.0"), "1.2.0<1.2.0-beta1", "a pre-release is told of its release")
eq(notices("1.1.0", "1.2.0", "", { dev = true }), "1.2.0<1.1.0", "a numbered dev build is told of a newer release")
eq(notices("1.1.0", "1.2.0", "a"), "1.2.0<1.1.0", "an answer tells too")
reset()
a = client("Aline Dubois", "1.1.0")
client("Carl Martin", "1.2.0"); client("Dora Pin", "1.3.0")
a.allow = false
hear(a, "Carl Martin", "1.2.0")
eq(#a.notices, 0, "the setting off: nothing printed")
a.allow = true
hear(a, "Dora Pin", "1.3.0")
eq(table.concat(a.notices, ","), "1.3.0<1.1.0", "  a line not printed doesn't use up the session's")

--------------------------------------------------------------------------------
-- What's heard: the officers' list, and what's ignored
--------------------------------------------------------------------------------

reset()
a = client("Aline Dubois", "1.2.0")
client("Carl Martin", "x")
hear(a, "Carl Martin", "1.1.0")
hear(a, "Carl Martin", "1.1.0")
eq(table.concat(a.records, ","), "Carl Martin=1.1.0", "recorded; the same hello again is heard once")
hear(a, "Carl Martin", "1.2.0")
eq(#a.records, 2, "  a changed version at once")
advance(Hello.DUPLICATE)
hear(a, "Carl Martin", "1.2.0")
eq(#a.records, 3, "  the same one after a while")
hear(a, "Carl Martin", "1.4.0", "d")
eq(a.records[4], "Carl Martin=dev", "  a dev build's shows as dev")
hear(a, "Nobody Here", "1.9.0")
hear(a, "Carl Martin", "1.9.0", "", "WHISPER")
hear(a, "Carl Martin", "1.9;0")
eq(#a.records, 4, "an unknown sender, another channel, a bad version: ignored")
a.home = false
hear(a, "Carl Martin", "1.9.0")
eq(#a.records + #a.notices, 4, "  outside the live home guild: ignored")

--------------------------------------------------------------------------------
-- One answerer
--------------------------------------------------------------------------------


reset()
local old = client("Olga Vieux", "1.0.0")
client("Nina Un", "1.2.0", { wait = 2 }); client("Noe Deux", "1.2.0", { wait = 4 }); client("Nils Trois", "1.2.0", { wait = 6 })
old.core.Entered()
advance(10)
eq(hellos("Olga Vieux", ""), 1, "an old client says hello")
advance(10)
eq(answers(), 1, "  exactly one newer client answers")
eq(hellos("Nina Un", "a"), 1, "  the first to fire")
eq(table.concat(old.notices, ","), "1.2.0<1.0.0", "  and the old one gets its notice")

reset()
old = client("Olga Vieux", "1.0.0")
client("Nina Un", "1.1.0", { wait = 2 }); client("Noe Deux", "1.2.0", { wait = 4 })
hear(clients["Nina Un"], "Olga Vieux", "1.0.0"); hear(clients["Noe Deux"], "Olga Vieux", "1.0.0")
advance(10)
eq(answers(), 1, "a lower version's answer still holds a higher one back: it informs the asker")
eq(hellos("Nina Un", "a"), 1, "  Nina's, and the answer starts no round of its own")

reset()
old = client("Olga Vieux", "1.0.0")
local n1 = client("Nina Un", "1.2.0", { wait = 5 })
client("Noe Deux", "1.2.0")
hear(n1, "Olga Vieux", "1.0.0")
advance(2)
hear(n1, "Noe Deux", "1.2.0")
advance(10)
eq(answers(), 0, "a newer login hello heard meanwhile settles the asker")

reset()
client("Olga Vieux", "1.0.0")
n1 = client("Nina Un", "1.2.0", { wait = 5 })
client("Noe Deux", "1.2.0")
hear(n1, "Noe Deux", "1.2.0")
advance(1)
hear(n1, "Olga Vieux", "1.0.0")
advance(1)
hear(n1, "Noe Deux", "1.2.0")   -- the same hello again (a /reload): a duplicate, still settles
advance(10)
eq(answers(), 0, "  a duplicate hello settles too")
eq(#n1.records, 2, "  but isn't recorded twice")

reset()
client("Olga Vieux", "1.0.0")
n1 = client("Nina Un", "1.2.0", { wait = 15, delay = 10 })
hear(n1, "Olga Vieux", "1.0.0")
n1.core.Entered()
advance(10)
eq(hellos("Nina Un", ""), 1, "our own login hello")
advance(10)
eq(answers(), 0, "  settles the asker: no answer")

reset()
client("Olga Vieux", "1.0.0"); client("Olaf Vieux", "1.1.0"); client("Oscar Vieux", "1.0.0")
n1 = client("Nina Un", "1.2.0", { wait = 3 })
hear(n1, "Olga Vieux", "1.0.0")
advance(1)
hear(n1, "Olaf Vieux", "1.1.0")
advance(5)
eq(answers(), 1, "a burst of old hellos: one answer covers them")
-- The answer went at t = 3. Oscar, at t = 36, waits out the minute: his
-- answer comes at 3 + 60 + wait, not never (Codex, #54).
advance(30)
hear(n1, "Oscar Vieux", "1.0.0")
advance(5)
eq(answers(), 1, "  at most one answer a minute")
check(n1.core._test.waiting()["G-Oscar Vieux"] ~= nil, "  an asker within it stays waiting")
advance(65 - clock)
eq(answers(), 1, "  until the minute is over")
advance(2)
eq(answers(), 2, "  then gets one answer")

reset()
client("Olga Vieux", "1.0.0"); client("Oscar Vieux", "1.0.0")
n1 = client("Nina Un", "1.2.0", { wait = 5 })
hear(n1, "Olga Vieux", "1.0.0")
advance(1)
hear(n1, "Oscar Vieux", "1.0.0", "a")   -- an answer: queues nobody
advance(10)
eq(answers(), 1, "a hello at the asker's own version settles nothing")

reset()
client("Olga Vieux", "1.0.0"); client("Oscar Vieux", "1.0.0")
n1 = client("Nina Un", "1.2.0", { wait = 5 })
hear(n1, "Olga Vieux", "1.0.0")
advance(1)
n1.core.GuildChanged()
advance(1)
hear(n1, "Oscar Vieux", "1.0.0")
advance(4)
eq(answers(), 0, "after a guild change, the old wait's timer doesn't answer the new asker early")
advance(2)
eq(answers(), 1, "  the new wait does")

local function answersFrom(version, opts, flags, setup)
    reset()
    client("Olga Vieux", "1.0.0")
    local n = client("Nina Un", version, opts)
    if setup then setup(n) end
    hear(n, "Olga Vieux", "1.0.0", flags)
    if setup then setup(n, true) end
    advance(10)
    return answers()
end
eq(answersFrom("1.2.0-beta1"), 0, "a pre-release never answers")
eq(answersFrom("1.2.0", { dev = true }), 0, "nor a dev build")
eq(answersFrom("1.2.0", nil, "a"), 0, "nobody answers an answer")
eq(answersFrom("1.2.0", nil, "d"), 0, "nor a dev build's hello")
eq(answersFrom("1.2.0", nil, nil, function(n, heard) if heard then n.busy = true end end), 0,
   "busy when it would answer: dropped")
eq(answersFrom("1.2.0", nil, nil, function(n, heard) if heard then n.core.GuildChanged() end end), 0,
   "a guild change clears what waits")
eq(answersFrom("1.2.0"), 1, "  (the same, undisturbed: one answer)")

--------------------------------------------------------------------------------
-- On the real client
--------------------------------------------------------------------------------

WoW.addonVersion = "1.1.0"
local PP = loadAddon()
PP.Roster.Update()
WoW.advance(31)
local function guildHellos()
    local n = 0
    for _, s in ipairs(WoW.addonSent) do
        local kind = Wire.Decode(s.message)
        if kind == "HI" and s.chatType == "GUILD" then n = n + 1 end
    end
    return n
end
eq(guildHellos(), 1, "the client says hello once after login")
local function receive(version, flags, sender)
    WoW.fire("CHAT_MSG_ADDON", "ParsePartout", Wire.Encode("HI", version, flags or ""), "GUILD",
             sender or "Carl Martin", sender or "Carl Martin", 0, 0, "", 0)
end
newChat()
receive("1.2.0")
check(chatHas("Une version plus récente de Parse Partout est sortie : 1.2.0 %(vous avez la 1.1.0%)"),
      "the notice, in French (the communications' language)")
local store = PP.Comm._test.store("Parse Partout")
local carl = PP.Roster.Lookup("Carl Martin")
eq(store.reports[carl.guid] and store.reports[carl.guid].v, "1.2.0", "the officers' list hears it")

-- The setting: on the options page, read when the line would print.
PP.Options._test.panel:Show()
local box = PP.Options._test.updateNotice
eq(box.label:GetText(), "Prévenir quand une version plus récente de l'addon est sortie", "the option")
check(box:GetChecked(), "  on by default")
box:SetChecked(false)
box._scripts.OnClick(box, "LeftButton")
eq(rawget(ParsePartoutDB, "updateNotice"), false, "  unticked: saved off")
PP.Options.Refresh()
check(not box:GetChecked(), "  and shown off")
PP.Comm._test.reset()
PP.Comm.Hello()
newChat()
receive("1.3.0")
eq(#newChat(), 0, "  off: no line")
box:SetChecked(true)
box._scripts.OnClick(box, "LeftButton")
eq(rawget(ParsePartoutDB, "updateNotice"), nil, "  ticked again: the default isn't saved")
PP.Settings.SetLanguage("en")
receive("1.4.0")
check(chatHas("Une version plus récente de Parse Partout est sortie : 1.4.0"),
      "  on again: the line, in French even with the addon in English")
PP.Settings.SetLanguage("auto")

-- The live guild is checked, not only the roster's (which may lag behind).
WoW.guild.name = "Une autre guilde"
receive("1.9.0")
check(store.reports[carl.guid].v ~= "1.9.0", "a hello once the client is in another guild: ignored")
WoW.guild.name = "Parse Partout"

-- The switch on the options page: off, a hello is neither recorded nor told.
PP.Comm.Hello().Entered()
WoW.advance(31)                                 -- this session's hello has left
WoW.addonSent = {}
local helloBox = PP.Options._test.hello
eq(helloBox.label:GetText(), "Partager la version de l'addon avec la guilde", "the module's switch")
check(helloBox:GetChecked(), "  on by default")
helloBox:SetChecked(false)
helloBox._scripts.OnClick(helloBox, "LeftButton")
eq(rawget(ParsePartoutDB, "hello"), false, "  unticked: saved off")
check(not box:IsEnabled(), "  the notice's box greys out under it")
newChat()
receive("1.8.0")
check(#newChat() == 0 and store.reports[carl.guid].v ~= "1.8.0", "  off: no line, nothing recorded")
helloBox:SetChecked(true)
helloBox._scripts.OnClick(helloBox, "LeftButton")
eq(rawget(ParsePartoutDB, "hello"), nil, "  on again: the default isn't saved")
eq(guildHellos(), 1, "  and a new hello goes out")

-- In combat the officers' list isn't rebuilt; once it ends, it is.
local calls = 0
PP.Comm.OnVersionsChanged(function() calls = calls + 1 end)
WoW.combat = true
receive("1.5.0")
eq(calls, 0, "a hello in combat: the list waits")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
eq(calls, 1, "  and is rebuilt once the fight ends")

done("test_hello")
