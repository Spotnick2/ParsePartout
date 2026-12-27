-- A message ChatThrottleLib queues leaves only if the player is still in the
-- same guild when it goes (Codex, #21): Comm.lua guards the queued message
-- itself, which needs ChatThrottleLib v32's internals. So this test runs the
-- vendored library (Libs\ChatThrottleLib), not wow_stubs' stand-in.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PP = loadAddon()
local Comm, Wire = PP.Comm, PP.Wire

-- The client calls the vendored library needs beyond the kit's.
securecallfunction = rawget(_G, "securecallfunction") or function(fn, ...) return fn(...) end
GetFramerate = rawget(_G, "GetFramerate") or function() return 60 end
table.wipe = table.wipe or function(t) for k in pairs(t) do t[k] = nil end return t end   -- WoW's, which the library takes
C_BattleNet = rawget(_G, "C_BattleNet") or { SendGameData = function() return 0 end }   -- in the API dump, not the kit
-- WoW's xpcall passes its extra arguments to the function (Lua 5.2's way);
-- plain Lua 5.1's drops them, and ChatThrottleLib's sends rely on them.
local xpcall51 = xpcall
xpcall = function(f, handler, ...)
    local n, args = select("#", ...), { ... }
    return xpcall51(function() return f(unpack(args, 1, n)) end, handler)
end
ChatThrottleLib = false                         -- a read of an unset global fails in the kit
dofile("Libs/ChatThrottleLib/ChatThrottleLib.lua")
local CTL = ChatThrottleLib
eq(CTL.version, 32, "the vendored ChatThrottleLib v32 is loaded")

-- Queue one message (ChatThrottleLib busy), let `between` happen, then let
-- the library send what it holds. Returns what reached the client and the
-- done() report.
local function queued(text, channel, target, between, still, prioName)
    WoW.addonSent = {}
    local got
    CTL.bQueueing = true                       -- busy: the message waits in our pipe
    Comm.Send(text, channel, target, function(ok, code) got = { ok, code } end, still, prioName)
    local prio = CTL.Prio[prioName or Comm.PRIORITY]
    check(prio.ByName[Comm.QUEUE] ~= nil, "  queued in our own pipe (" .. text .. ")")
    eq(#WoW.addonSent, 0, "  nothing sent yet")
    if between then between() end
    prio.avail = 100000                        -- bandwidth back
    CTL:Despool(prio)
    CTL.bQueueing = false
    return WoW.addonSent, got
end

local sent, got = queued(Wire.Encode("ZZ", "stay"), "GUILD")
eq(#sent, 1, "still in Parse Partout: the queued message leaves")
eq(got and got[1], true, "  reported sent")

sent, got = queued(Wire.Encode("VR", "n1", "0.2.0"), "WHISPER", "Carl Martin", function()
    WoW.guild.name = "Autre Guilde"
end)
eq(#sent, 0, "another guild by then: the queued whisper never leaves")
eq(got and got[1], false, "  reported unsent")
WoW.guild.name = "Parse Partout"

sent, got = queued(Wire.Encode("VQ", "n2"), "GUILD", nil, function()
    WoW.guild.wasName, WoW.guild.name = WoW.guild.name, nil
end)
eq(#sent, 0, "out of the guild by then: the queued GUILD query never leaves")
eq(got and got[1], false, "  reported unsent")
WoW.guild.name = WoW.guild.wasName

-- RAID and PARTY answer to the group, not the guild (#213): a guest of another
-- guild sends there, and a message queued leaves only while the group is that one.
local BL = Wire.Encode("BL", "1", "1", "x", "5*1")
local function group(raid) WoW.group = raid ~= nil and { raid = raid, units = { { guid = "Player-1-00000002", name = "B" } } } or nil end
local function direct1(channel)
    local r
    Comm.Send(BL, channel, nil, function(ok, code) r = tostring(ok) .. "/" .. tostring(code) end)
    return r
end
group(nil)
eq(direct1("RAID"), "false/group", "alone: nothing on RAID")
eq(direct1("PARTY"), "false/group", "  nor on PARTY")
group(false)
eq(direct1("RAID"), "false/group", "a party: nothing on RAID")
group(true)
eq(direct1("PARTY"), "false/group", "a raid: nothing on PARTY")
WoW.guild.wasName, WoW.guild.name = WoW.guild.name, "Autre Guilde"
sent, got = queued(BL, "RAID")
eq(#sent, 1, "a guest of another guild, in a raid: it leaves")
eq(sent[1] and sent[1].chatType, "RAID", "  on RAID")
eq(direct1("GUILD"), "false/guild", "  never on GUILD")
WoW.guild.name = WoW.guild.wasName
sent, got = queued(BL, "RAID", nil, function() group(nil) end)
eq(#sent, 0, "the raid left by then: the queued message never leaves")
eq(got and got[1], false, "  reported unsent")
group(true)
sent = queued(BL, "RAID", nil, function() group(false) end)
eq(#sent, 0, "  a party by then: nor")
group(nil)

-- The sender's own still() is asked again as the message leaves (#3: a hello
-- must not leave in combat or after a loading screen).
local allowed = true
sent, got = queued(Wire.Encode("HI", "1.2.0", ""), "GUILD", nil, function() allowed = false end,
                   function() return allowed end)
eq(#sent, 0, "still() says no by the time it leaves: the queued hello never does")
check(got and got[1] == false and got[2] == "stale", "  reported stale")
allowed = true
sent, got = queued(Wire.Encode("HI", "1.2.0", ""), "GUILD", nil, nil, function() return allowed end)
eq(#sent, 1, "still() says yes: it leaves")
-- A message reported timed out never leaves afterwards (#3: its sender may
-- already have sent it again).
-- (The addon's own login hello is due during the wait: only ours is counted.)
local late = Wire.Encode("HI", "1.2.0", "")
sent, got = queued(late, "GUILD", nil, function() WoW.advance(Comm.SEND_TIMEOUT + 1) end)
check(got and got[1] == false and got[2] == "timeout", "a queued message past its timeout: reported unsent")
local leftLate = false
for _, m in ipairs(sent) do if m.message == late then leftLate = true end end
check(not leftLate, "  and the queue, draining later, doesn't send it")
local direct
Comm.Send(Wire.Encode("HI", "1.2.0", ""), "GUILD", nil, function(ok, code) direct = { ok, code } end,
          function() return false end)
check(direct and direct[1] == false and direct[2] == "stale", "still() says no at once: nothing is sent")

-- BULK (#5, the shared records): queued in BULK's ring, guarded the same.
-- (The addon's own alts claim may be in that ring too: only ours is counted.)
local function ours(list, text)
    local n = 0
    for _, m in ipairs(list) do if m.message == text then n = n + 1 end end
    return n
end
allowed = true
local z5, z6 = Wire.Encode("ZZ", "1", "5", "1/1", "x"), Wire.Encode("ZZ", "1", "6", "1/1", "x")
sent, got = queued(z5, "GUILD", nil, function() allowed = false end, function() return allowed end, "BULK")
eq(ours(sent, z5), 0, "BULK: still() says no as it leaves: it doesn't")
check(got and got[2] == "stale", "  reported stale")
allowed = true
sent, got = queued(z6, "GUILD", nil, nil, function() return allowed end, "BULK")
eq(ours(sent, z6), 1, "BULK: it leaves when still() says yes")

-- A throttled send is tried again later by the library: the guard asks again.
WoW.addonSent = {}
got = nil
allowed = true
CTL.bQueueing = true
Comm.Send(Wire.Encode("ZZ", "1", "7", "1/1", "t"), "GUILD", nil, function(ok, code) got = { ok, code } end,
          function() return allowed end, "BULK")
local bulk = CTL.Prio.BULK
WoW.addonResult = 3                            -- AddonMessageThrottle
bulk.avail = 100000
CTL:Despool(bulk)
eq(#WoW.addonSent, 0, "throttled by the client: not sent")
eq(got, nil, "  not reported yet: the library keeps it")
WoW.addonResult = nil
allowed = false                                -- combat began meanwhile
CTL.BlockedQueuesDelay = 1
CTL.OnUpdateDelay = 1
ChatThrottleLib.OnUpdate(CTL.Frame, 0.1)       -- the blocked queue back in its ring
bulk.avail = 100000
CTL:Despool(bulk)
CTL.bQueueing = false
eq(#WoW.addonSent, 0, "  tried again with still() now no: it never leaves")
check(got and got[1] == false and got[2] == "stale", "  reported stale")

-- A library whose queue isn't v32's gets nothing: the pacer sends, one line
-- per PACE s, each checked as it leaves (#5, F6).
local handed = 0
ChatThrottleLib = { version = 99, SendAddonMessage = function() handed = handed + 1 end }
WoW.addonSent = {}
local reports, ok3 = {}, true
for i = 1, 3 do
    Comm.Send(Wire.Encode("ZZ", "1", tostring(i), "1/1", "p"), "GUILD", nil,
              function(ok, code) reports[i] = { ok, code } end, function() return ok3 end, "BULK")
end
eq(handed, 0, "a ChatThrottleLib whose queue isn't v32's is handed nothing")
eq(#WoW.addonSent, 1, "  the pacer sends the first line at once")
check(reports[1] and reports[1][1] == true, "  reported sent")
WoW.advance(Comm.PACE / 2)
eq(#WoW.addonSent, 1, "  the next one waits PACE s")
WoW.advance(Comm.PACE / 2)
eq(#WoW.addonSent, 2, "  then leaves")
ok3 = false
WoW.advance(Comm.PACE)
eq(#WoW.addonSent, 2, "  the third, still() now no as it would leave: it doesn't")
check(reports[3] and reports[3][1] == false and reports[3][2] == "stale", "  reported stale")
ok3 = true
WoW.advance(Comm.PACE)                         -- the pacer's queue runs dry
Comm.Send(Wire.Encode("ZZ", "1", "9", "1/1", "g"), "GUILD", nil, function(ok, code) reports[4] = { ok, code } end,
          nil, "BULK")
check(reports[4] and reports[4][1] == true, "  a line with nothing pending leaves at once")
Comm.Send(Wire.Encode("ZZ", "1", "10", "1/1", "g"), "GUILD", nil, function(ok, code) reports[5] = { ok, code } end,
          nil, "BULK")
Comm.Send(Wire.Encode("ZZ", "1", "11", "1/1", "g"), "GUILD", nil, function(ok, code) reports[6] = { ok, code } end,
          nil, "BULK")
WoW.guild.wasName, WoW.guild.name = WoW.guild.name, "Autre Guilde"
WoW.advance(Comm.PACE)
WoW.guild.name = WoW.guild.wasName
check(reports[5] and reports[5][1] == false and reports[5][2] == "guild", "  one whose guild changed before it left: never sent")
WoW.advance(Comm.PACE)
check(reports[6] and reports[6][1] == true, "  the next one, back home, leaves")
do  -- the pacer checks the group too (#213)
    local r = {}
    group(true)
    for i = 1, 3 do Comm.Send(BL, "RAID", nil, function(ok, code) r[i] = tostring(ok) .. "/" .. tostring(code) end) end
    WoW.advance(Comm.PACE)
    group(nil)
    WoW.advance(Comm.PACE * 3)
    eq(tostring(r[1]):sub(1, 4), "true", "the pacer, on RAID: sent")
    eq(r[3], "false/group", "  the group left before it goes: never sent")
end
-- Outer tables like v32's, another version or no Enqueue of its own: not
-- verified, so the pacer sends (Codex on #180).
for _, fake in ipairs({
    { version = 33, Enqueue = function() end, Prio = { BULK = { ByName = {}, Ring = {} } } },
    { version = 32, Prio = { BULK = { ByName = {}, Ring = {} } } },
}) do
    handed = 0
    fake.SendAddonMessage = function() handed = handed + 1 end
    ChatThrottleLib = fake
    WoW.advance(Comm.PACE * 2)
    WoW.addonSent = {}
    local r
    Comm.Send(Wire.Encode("ZZ", "1", "12", "1/1", "v"), "GUILD", nil, function(ok) r = ok end, nil, "BULK")
    eq(handed, 0, "a library with v32's outer tables but not v32 (version " .. fake.version .. ") gets nothing")
    eq(#WoW.addonSent, 1, "  the pacer sent it")
end
ChatThrottleLib = CTL

done("test_ctl")
