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
                notices = {}, records = {} }
    c.core = Hello.NewCore({
        send = function(text, channel, target, done)
            sent[#sent + 1] = { from = name, text = text, channel = channel, ok = c.result }
            if done then done(c.result) end
            if c.result then
                local kind, fields = Wire.Decode(text)
                for other, o in pairs(clients) do
                    if other ~= name then o.core.OnMessage(kind, fields, channel, name) end
                end
            end
        end,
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

local function answers() return hellos(nil, "a") end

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
advance(30)
hear(n1, "Oscar Vieux", "1.0.0")
advance(5)
eq(answers(), 1, "  at most one answer a minute")
advance(30)
hear(n1, "Olga Vieux", "1.0.0", "")
hear(n1, "Oscar Vieux", "1.0.1")
advance(5)
eq(answers(), 2, "  then again")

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
eq(box.text:GetText(), "Prévenir quand une version plus récente de l'addon est sortie", "the option")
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
