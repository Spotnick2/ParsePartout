-- PartoutProbe's appel procedure (Tools/PartoutProbe/Appel.lua, #205, M16):
-- « Appel » reads each member's auras by shape (food by its icon, a secret
-- aura counted, a raise said), posts three lines inside the click, one from
-- a timer, one from READY_CHECK and one from READY_CHECK_FINISHED, in PARTY
-- or RAID, counts its own lines heard back, and the steps pass on what was
-- recorded. Nothing by name is saved. Runs locally only (ForeverProbe is
-- private; CI skips it).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local G = { inRaid = false, other = true, auras = {}, raise = false, aurasSecret = false }
IsInGroup = function() return true end
IsInRaid = function() return G.inRaid end
UnitIsGroupLeader = function() return true end
UnitAffectingCombat = function() return false end
UnitExists = function(unit)
    if unit == "player" then return true end
    if unit == "party1" or unit == "raid2" then return G.other end
    if unit == "raid1" then return G.inRaid end
    return false
end
UnitIsUnit = function(a, b)
    if a == b then return true end
    if (a == "raid1" and b == "player") or (a == "player" and b == "raid1") then return true end
    if a == "player" and b == "Odile Brumefer" then return true end
    return false
end
UnitName = function(unit) return unit == "player" and "Odile" or "Garance" end
UnitClass = function(unit) return "Prêtre", unit == "player" and "PRIEST" or "WARRIOR", 5 end
UnitIsVisible = function() return true end
UnitIsConnected = function() return true end
UnitInRange = function() return true, true end
C_UnitAuras = rawget(_G, "C_UnitAuras") or {}
C_UnitAuras.GetAuraDataByIndex = function(unit, i)
    if G.raise then error("Auras cannot be accessed when secret") end
    local list = G.auras[unit] or {}
    return list[i]
end
C_Secrets = rawget(_G, "C_Secrets") or {}
C_Secrets.ShouldAurasBeSecret = function() return G.aurasSecret end
local checks = 0
C_PartyInfo = rawget(_G, "C_PartyInfo") or {}
C_PartyInfo.DoReadyCheck = function() checks = checks + 1 end

loadAddon()
local FP = loadForeverProbe()
local P = loadPartoutProbe()
newChat()
local S = P.appel
check(S ~= nil, "Appel.lua loads with the probe (its TOC line)")
check(not S.panel:IsShown(), "the panel hidden until armed")

local function logOf(kind)
    local out = {}
    for _, e in ipairs(S.db().log) do if e.kind == kind then out[#out + 1] = e end end
    return out
end
local function lastOf(kind) local l = logOf(kind); return l[#l] end
-- Our lines echo back on the channel, as the client does.
local function echoAll(from)
    for i = from, #WoW.sentChat do
        local m = WoW.sentChat[i]
        WoW.fire(m.chatType == "RAID" and "CHAT_MSG_RAID_LEADER" or "CHAT_MSG_PARTY_LEADER", m.text)
    end
end

-- Armed: the button shows, and the chat events are listened to.
local ok = S.arm()
check(ok and S.panel:IsShown(), "armed: the panel shows")

-- The click, near: three lines inside it, the auras by shape.
G.auras.player = { { spellId = 10938, icon = 135987 } }
G.auras.party1 = { { spellId = 24869, icon = 136000 }, WoW.Secret({}), { spellId = WoW.Secret(1), icon = 1 } }
WoW.sentChat = {}
S.button:Click()
eq(#WoW.sentChat, 3, "« Appel »: three lines inside the click")
eq(WoW.sentChat[1].text, S.TAG .. " 1/3", "  the probe's tag, then the line")
eq(WoW.sentChat[1].chatType, "PARTY", "  in PARTY")
eq(checks, 1, "  then the ready check")
local other = nil
for _, e in ipairs(logOf("MEMBER")) do if e.who == "other" then other = e end end
check(other ~= nil, "  the other member read")
eq(other.unit, "party1", "  party1 in a party")
eq(other.plain .. "/" .. other.secret, "2/1", "  two plain auras, one secret")
eq(other.secretId, 1, "  one with a secret spell id")
eq(other.food, "24869:136000", "  the food found by its icon, its id and icon kept")
eq(other.name, "plain", "  its name by shape only")
eq(other.class, "\"WARRIOR\"", "  its class token (shown)")
local click = lastOf("CLICK")
eq(click.aurasSecret, "false", "  ShouldAurasBeSecret read")
eq(click.lockdown, "false", "  the chat lockdown read")
-- READY_CHECK, then a second, then the end: one line each.
WoW.fire("READY_CHECK", "Odile Brumefer", 35)
eq(#WoW.sentChat, 4, "READY_CHECK: one line from the event")
eq(WoW.sentChat[4].text, S.TAG .. " start", "  « start »")
eq(lastOf("READY_CHECK").mine, "true", "  the initiator is this client")
WoW.advance(1.1)
eq(#WoW.sentChat, 5, "a second later: one line from a timer")
eq(WoW.sentChat[5].text, S.TAG .. " late", "  « late »")
WoW.fire("READY_CHECK_FINISHED")
eq(#WoW.sentChat, 6, "the check's end: one line from the event")
WoW.fire("READY_CHECK_FINISHED")
eq(#WoW.sentChat, 6, "  only once a click")
WoW.fire("READY_CHECK", "Odile Brumefer", 35)
eq(#WoW.sentChat, 6, "  a check without our click posts nothing")
echoAll(1)
eq(#logOf("HEARD"), 6, "all six heard back")
WoW.fire("CHAT_MSG_PARTY", "something else")
eq(#logOf("HEARD"), 6, "  another line isn't ours")
WoW.fire("CHAT_MSG_PARTY", WoW.Secret("x"))
eq(lastOf("HEARD").secretText, true, "  a secret text counted, never read")

-- A send that raises, the auras that raise.
WoW.chatSendThrows = "blocked"
G.raise = true
S.click()
local sent = logOf("SENT")
eq(sent[#sent].ok, false, "a raising send: recorded as failed")
other = nil
for _, e in ipairs(logOf("MEMBER")) do if e.who == "other" then other = e end end
eq(other.raised, true, "  the aura walk's raise recorded")
WoW.chatSendThrows, G.raise = nil, false

-- A raid: RAID, and the other member found among raidN.
G.inRaid = true
WoW.sentChat = {}
S.click()
eq(WoW.sentChat[1].chatType, "RAID", "in a raid: RAID")
other = nil
for _, e in ipairs(logOf("MEMBER")) do if e.who == "other" then other = e end end
eq(other.unit, "raid2", "  the other member: the raidN that isn't us")
G.inRaid = false
WoW.fire("READY_CHECK_FINISHED")

-- Alone: said, nothing raised.
G.other = false
S.click()
eq(lastOf("MEMBER").missing, true, "no other member: said")
G.other = true
WoW.fire("READY_CHECK_FINISHED")

-- Nothing by name in the log.
for _, e in ipairs(S.db().log) do
    for k, v in pairs(e) do
        if type(v) == "string" then
            check(not v:find("Odile") and not v:find("Garance") and not v:find("Brumefer"),
                "no name in the log: " .. tostring(k))
        end
    end
end

-- Disarmed: hidden, and a check or a line no longer recorded.
S.disarm()
check(not S.panel:IsShown(), "disarmed: hidden")
local n = #S.db().log
WoW.fire("READY_CHECK_FINISHED")
WoW.fire("CHAT_MSG_PARTY", S.TAG .. " 1/3")
eq(#S.db().log, n, "  nothing recorded")

-- The procedure, end to end.
do
    local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
    local Driver = dofile(root .. "/testing/StepsDriver.lua")
    local d = Driver.new({ advance = WoW.advance })
    local function round()
        local from = #WoW.sentChat + 1
        S.button:Click()
        WoW.fire("READY_CHECK", "Odile Brumefer", 35)
        WoW.advance(1.1)
        WoW.fire("READY_CHECK_FINISHED")
        echoAll(from)
    end
    d:Start(ForeverProbe.modules.PartoutProbe, "appel")
    d:Press("Next")
    eq(d:Result(2).status, "done", "appel: armed on arrival")
    d:Press("Yes")
    d:Press("Next")
    eq(d:Result(4).check, "FAIL", "  no click yet: fails")
    d:Press("Back")
    round()
    d:Press("Next")
    eq(d:Result(4).check, "PASS", "  a click, its three lines: passes")
    check(tostring(d:Result(4).checkDetail):find("heard 3") ~= nil, "  its detail counts the lines heard")
    d:Press("Yes")
    d:Press("Next")
    round()
    d:Press("Next")
    eq(d:Result(7).check, "PASS", "  the other member read")
    d:Press("Yes")
    d:Press("Next")
    round()
    d:Press("Next")
    eq(d:Result(10).check, "PASS", "  far")
    d:Press("Next")
    G.inRaid = true
    round()
    d:Press("Next")
    eq(d:Result(12).check, "PASS", "  in a raid, RAID")
    d:Press("Yes")
    eq(d:At(), 14, "the last step")
    d:Press("Skip")
    check(not S.panel:IsShown(), "leaving: the button hidden")
    G.inRaid = false
end

-- Stopped early: the button goes.
do
    local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
    local Driver = dofile(root .. "/testing/StepsDriver.lua")
    local d = Driver.new({ advance = WoW.advance })
    d:Start(ForeverProbe.modules.PartoutProbe, "appel")
    d:Press("Next")
    check(S.panel:IsShown(), "started again: shown")
    d:Press("Stop")
    check(not S.panel:IsShown(), "  Stop: hidden")
end

done("test_probe_appel")
