-- Comm.lua (#18): the guild transport and the live version check, on the
-- stub client: the prefix, ChatThrottleLib's callback (and the raw call
-- without it), every received argument checked, our own echo dropped, and the
-- version check wired to the roster and the saved data.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local function member(name, rank, guid, extra)
    local m = { name = name, rank = rank, level = 60, class = "WARRIOR", className = "Guerrier",
                note = "", online = true, guid = guid }
    for k, v in pairs(extra or {}) do m[k] = v end
    return m
end
WoW.guild = {
    name = "Parse Partout", myRank = 5,
    ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member" },
    members = {
        member("Aline Dubois", 5, "Player-1-0000A11E"),
        member("Leia Lead", 2, "Player-1-00000002"),
        member("Mona Member", 5, "Player-1-00000003"),
    },
}
WoW.addonVersion = "v0.2.0"
-- Reports saved by an earlier session: one past the 60 days, one recent.
ParsePartoutDB = { versions = { ["Parse Partout"] = { reports = {
    ["Player-1-0000DEAD"] = { n = "Old Timer", v = "0.0.1", t = WoW.epoch - 61 * 86400 },
    ["Player-1-00000003"] = { n = "Mona Member", v = "0.0.9", t = WoW.epoch - 86400 },
} } } }

local PP = loadAddon()
-- The roster may announce the guild at login before the check exists: the
-- old reports are pruned anyway (Codex, #21).
local loaded = ParsePartoutDB.versions["Parse Partout"].reports
eq(loaded["Player-1-0000DEAD"], nil, "a report past 60 days is pruned at login")
eq(loaded["Player-1-00000003"] and loaded["Player-1-00000003"].v, "0.0.9", "  a recent one kept")
local Comm, Wire = PP.Comm, PP.Wire

check(WoW.prefixes.ParsePartout, "the prefix is registered at load")

local function sentOf(kind)
    local out = {}
    for _, s in ipairs(WoW.addonSent) do
        if s.prefix == "ParsePartout" and Wire.Decode(s.message) == kind then out[#out + 1] = s end
    end
    return out
end
local function receive(text, channel, sender) WoW.fire("CHAT_MSG_ADDON", "ParsePartout", text, channel, sender, sender, 0, 0, "", 0) end

--------------------------------------------------------------------------------
-- Sending
--------------------------------------------------------------------------------
local got
Comm.Send(Wire.Encode("ZZ", "x"), "GUILD", nil, function(ok, code) got = { ok, code } end)
eq(got and got[1], true, "ChatThrottleLib's callback: sent")
eq(#WoW.addonSent, 1, "  through the client")

-- ChatThrottleLib holds it and never calls back: a failure after 10 s.
WoW.ctlHold, WoW.ctlNoCallback = true, true
got = nil
Comm.Send(Wire.Encode("ZZ", "y"), "GUILD", nil, function(ok, code) got = { ok, code } end)
eq(got, nil, "nothing yet while it's held")
WoW.advance(Comm.SEND_TIMEOUT)
eq(got and got[2], "timeout", "a callback that never came is a failure")
WoW.ctlDeliver()
WoW.ctlHold, WoW.ctlNoCallback = false, false

-- The client refuses (lockdown): the callback says so.
WoW.addonResult = 11
got = nil
Comm.Send(Wire.Encode("ZZ", "z"), "GUILD", nil, function(ok, code) got = { ok, code } end)
eq(got and got[1], false, "a refused send is a failure")
eq(got and got[2], 11, "  with the client's result")
WoW.addonResult = nil

-- Without ChatThrottleLib: the client's own call and its result.
local ctl = ChatThrottleLib
ChatThrottleLib = nil
WoW.addonResult = 3
got = nil
Comm.Send(Wire.Encode("ZZ", "w"), "GUILD", nil, function(ok, code) got = { ok, code } end)
eq(got and got[1], false, "the raw call failed")
eq(got and got[2], 3, "  with its result")
WoW.addonResult = nil
ChatThrottleLib = ctl

-- still() (#6): asked right before the line leaves. False: not sent,
-- reported "stale"; true or none: sent as before. Both send paths.
local asked = 0
WoW.addonSent = {}
got = nil
Comm.Send(Wire.Encode("ZZ", "s1"), "GUILD", nil, function(ok, code) got = { ok, code } end,
    function() asked = asked + 1; return false end)
eq(asked, 1, "still() is asked before an immediate send")
eq(#WoW.addonSent, 0, "  false: nothing leaves")
eq(got and tostring(got[1]) .. "/" .. tostring(got[2]), "false/stale", "  reported stale")
got = nil
Comm.Send(Wire.Encode("ZZ", "s2"), "GUILD", nil, function(ok, code) got = { ok, code } end, function() return true end)
eq(#WoW.addonSent, 1, "  true: it leaves")
eq(got and got[1], true, "  reported sent")
ChatThrottleLib = nil
WoW.addonSent = {}
got = nil
Comm.Send(Wire.Encode("ZZ", "s3"), "GUILD", nil, function(ok, code) got = { ok, code } end, function() return false end)
eq(#WoW.addonSent, 0, "without ChatThrottleLib too: false, nothing leaves")
eq(got and got[2], "stale", "  reported stale")
Comm.Send(Wire.Encode("ZZ", "s4"), "GUILD", nil, nil, function() return true end)
eq(#WoW.addonSent, 1, "  true: it leaves")
ChatThrottleLib = ctl
WoW.addonSent = {}

--------------------------------------------------------------------------------
-- Receiving: a member answers a leader's query by whisper
--------------------------------------------------------------------------------
WoW.addonSent = {}
receive(Wire.Encode("VQ", "ab12"), "GUILD", "Leia Lead")
eq(#sentOf("VR"), 0, "no answer before the random wait")
WoW.advance(8)
local vr = sentOf("VR")
eq(#vr, 1, "one answer to an Officier's query")
eq(vr[1] and vr[1].chatType, "WHISPER", "  by whisper")
eq(vr[1] and vr[1].target, "Leia Lead", "  to the asker's name as it came")
local _, fields = Wire.Decode(vr[1].message)
eq(fields[1], "ab12", "  with the query's nonce")
eq(fields[2], "v0.2.0", "  and this client's version")

-- The hello's switch doesn't cover the leadership's check: a member who turned
-- it off still answers (the READMEs and the options' hint say so; Codex on #70).
PP.db.hello = false
WoW.advance(31)
WoW.addonSent = {}
receive(Wire.Encode("VQ", "ab13"), "GUILD", "Leia Lead")
WoW.advance(8)
eq(#sentOf("VR"), 1, "the hello off: a leader's check is still answered")
PP.db.hello = nil

-- A Member's query, an unknown sender, a secret, another prefix: no answer.
-- Each past the 30 s an asker waits between two answers, so none hides another.
local function unanswered(what, fn)
    WoW.advance(31)
    WoW.addonSent = {}
    fn()
    WoW.advance(10)
    eq(#sentOf("VR"), 0, "no answer to " .. what)
end
unanswered("a Member", function() receive(Wire.Encode("VQ", "cd34"), "GUILD", "Mona Member") end)
unanswered("a stranger", function() receive(Wire.Encode("VQ", "ef56"), "GUILD", "Nobody Known") end)
-- A secret string is still a string: only issecretvalue tells.
unanswered("a secret text", function() receive(WoW.MarkSecret("PP1\tVQ\t9999"), "GUILD", "Leia Lead") end)
unanswered("another prefix", function()
    WoW.fire("CHAT_MSG_ADDON", "OtherAddon", Wire.Encode("VQ", "7777"), "GUILD", "Leia Lead", "Leia Lead", 0, 0, "", 0)
end)
WoW.advance(31)
WoW.addonSent = {}
receive(Wire.Encode("VQ", "8888"), "GUILD", "Leia Lead")
WoW.advance(10)
eq(#sentOf("VR"), 1, "  while the same leader, 30 s on, is answered")

--------------------------------------------------------------------------------
-- The player's own check (a dev build, so a Member may run it)
--------------------------------------------------------------------------------
WoW.addonMeta["X-Dev"] = "1"
check(PP.MayCheckVersions(), "a dev build may check")
local check0 = Comm.Check()
WoW.addonSent = {}
check(check0.Ask(), "the check leaves")
local vq = sentOf("VQ")
eq(#vq, 1, "one query")
eq(vq[1].chatType, "GUILD", "  on GUILD")
check(check0.check ~= nil, "the check started on ChatThrottleLib's callback")
-- Our own echo is dropped: the player doesn't answer itself.
WoW.advance(10)
eq(#sentOf("VR"), 0, "our own query's echo isn't answered")
-- Answers by whisper, from guild members.
WoW.epoch = WoW.epoch + 60
receive(Wire.Encode("VR", check0.check.nonce, "0.1.0"), "WHISPER", "Mona Member")
receive(Wire.Encode("VR", check0.check.nonce, "0.2.0"), "WHISPER", "Leia Lead")
local db = ParsePartoutDB.versions["Parse Partout"]
eq(db.reports["Player-1-00000003"].v, "0.1.0", "an answer is saved, by GUID")
eq(db.reports["Player-1-00000003"].n, "Mona Member", "  with the name")
eq(db.reports["Player-1-0000A11E"].v, "v0.2.0", "the asker's own version too")
-- The cap holds as answers come in: over it, the oldest go at once.
local cap = PP.Versions.MAX_REPORTS
PP.Versions.MAX_REPORTS = 2
WoW.epoch = WoW.epoch + 1
receive(Wire.Encode("VR", check0.check.nonce, "0.2.0"), "WHISPER", "Leia Lead")   -- a repeat: ignored
local kept = 0
for _ in pairs(db.reports) do kept = kept + 1 end
eq(kept, 3, "a repeated answer adds nothing")
check0.check.replies["Player-1-00000003"] = nil                                     -- let Mona answer again, later
receive(Wire.Encode("VR", check0.check.nonce, "0.1.1"), "WHISPER", "Mona Member")
kept = 0
for _ in pairs(db.reports) do kept = kept + 1 end
eq(kept, 2, "over the cap, the oldest report goes at once")
eq(db.reports["Player-1-0000A11E"], nil, "  the asker's, recorded first")
eq(db.reports["Player-1-00000003"].v, "0.1.1", "  the newest stays")
PP.Versions.MAX_REPORTS = cap
db.reports["Player-1-0000A11E"] = { n = "Aline Dubois", v = "v0.2.0", t = WoW.epoch }

-- The target, read only from a click: here the stub's text, with a marker.
WoW.guild.info = "Bienvenue\nAnnuaire=0.2.0"
check0.ReadTarget(PP.API.GuildInfoTextFromClick)
local t, state = check0.Target()
eq(t and t.v, "0.2.0", "the guild's target")
eq(state, "verified", "  read now")
local status = {}
for _, r in ipairs(check0.Rows(PP.Roster.Names(), PP.Roster.Online())) do status[r.name] = r.status end
eq(status["Mona Member"], "outdated", "0.1.0 needs updating")
eq(status["Leia Lead"], "current", "0.2.0 is up to date")
eq(status["Aline Dubois"], "current", "v0.2.0 is up to date")
-- A secret or a failing read leaves the last target, unverified.
local realInfo = C_GuildInfo.GetInfoText
C_GuildInfo.GetInfoText = function() return WoW.Secret("Annuaire=9.9.9") end
check0.ReadTarget(PP.API.GuildInfoTextFromClick)
eq(select(2, check0.Target()), "unverified", "a secret text: the last target, unverified")
C_GuildInfo.GetInfoText = function() error("blocked") end
check0.ReadTarget(PP.API.GuildInfoTextFromClick)
eq(select(2, check0.Target()), "unverified", "a blocked read: the same")
C_GuildInfo.GetInfoText = realInfo

-- A failed send: no check, and why.
WoW.advance(31)
WoW.addonResult = 11
check0.Ask()
eq(check0.check, nil, "a refused query starts no check")
eq(check0.failed and check0.failed.code, 11, "  and keeps why")
WoW.addonResult = nil

-- An Officier's own query comes back as an echo, which it never answers.
WoW.guild.members[1].rank = 2
PP.Roster.Update()
WoW.addonMeta["X-Dev"] = nil
WoW.advance(31)
WoW.addonSent = {}
check(check0.Ask(), "an Officier checks")
WoW.advance(10)
eq(#sentOf("VR"), 0, "  and doesn't answer its own query's echo")
WoW.guild.members[1].rank = 5
PP.Roster.Update()
WoW.addonMeta["X-Dev"] = "1"

-- Without the dev flag, a Member may not check; the guild changing drops a check.
WoW.addonMeta["X-Dev"] = nil
WoW.addonVersion = "0.2.0"
check(not PP.MayCheckVersions(), "a Member's packaged build may not check")
local ok, why = check0.Ask()
check(not ok and why == "rank", "  and a check is refused")
WoW.addonMeta["X-Dev"] = "1"
WoW.advance(31)
check0.Ask()
check(check0.check ~= nil, "a check runs")
WoW.guild.name = "Autre Guilde"
PP.Roster.Update()
eq(check0.check, nil, "another guild: the check is dropped")
-- Another guild, even with the same members: no answer, no check, nothing sent.
WoW.advance(31)
WoW.addonSent = {}
receive(Wire.Encode("VQ", "9abc"), "GUILD", "Leia Lead")
WoW.advance(10)
eq(#sentOf("VR"), 0, "another guild: a leader's query isn't answered")
check(not check0.Ask(), "  no check leaves")
eq(#WoW.addonSent, 0, "  nothing sent at all")
-- Back in Parse Partout, a leader's query answered after its delay: leaving
-- the guild in that delay, before the roster is read again, sends nothing.
-- The live guild is checked on every send (Codex, #21).
WoW.guild.name = "Parse Partout"
PP.Roster.Update()
WoW.advance(31)
WoW.addonSent = {}
receive(Wire.Encode("VQ", "9abd"), "GUILD", "Leia Lead")
WoW.guild.name = "Autre Guilde"                    -- the roster not read again yet
check(PP.Roster.Home(), "  the roster still says Parse Partout")
WoW.advance(10)
eq(#WoW.addonSent, 0, "left during the reply's delay: nothing sent")
local refused
Comm.Send(Wire.Encode("VR", "x", "1"), "WHISPER", "Leia Lead", function(ok, code) refused = { ok, code } end)
eq(refused and tostring(refused[1]) .. "/" .. tostring(refused[2]), "false/guild", "  a send refused, and why")
WoW.guild.name = "Parse Partout"
PP.Roster.Update()
WoW.addonMeta["X-Dev"] = nil

done("test_comm")
