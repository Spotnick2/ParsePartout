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
local function queued(text, channel, target, between, still)
    WoW.addonSent = {}
    local got
    CTL.bQueueing = true                       -- busy: the message waits in our pipe
    Comm.Send(text, channel, target, function(ok, code) got = { ok, code } end, still)
    local prio = CTL.Prio[Comm.PRIORITY]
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

done("test_ctl")
