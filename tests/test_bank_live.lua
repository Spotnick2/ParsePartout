-- BankLive.lua (#189, docs/CORE-BANK.md section 6, PR C) on the stub client:
-- the BK announcements, the answer to a whispered BQ (who may ask, the caps,
-- a demotion mid-answer, the pacer), the background pull (its delay, the
-- holders in turn, the next identity, a tampered snapshot, a raid, the
-- cooldown, eligibility lost, a remapped bank), /pp banque, /pp erreurs and
-- the switch. The other clients are lines heard. Every name is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local ALINE, CARL = "Player-1-0000A11E", "Player-1-0000CA41"
local BRUNO, DORA, EMILE = "Player-1-0000B240", "Player-1-0000D07A", "Player-1-0000E111"
local FANNY, GASPARD, HUGO = "Player-1-0000F411", "Player-1-00006A50", "Player-1-00004060"
local BANKALT = "Player-1-0000BA4C"
WoW.guild.ranks = { "Guild Master", "Officier", "Core Lead", "Raider", "Member" }
WoW.guild.members[1].rank, WoW.guild.members[1].note, WoW.guild.myRank = 3, "Parse Orange", 3  -- Aline: Orange raider
local function member(name, rank, guid, note)
    table.insert(WoW.guild.members, { name = name, rank = rank, level = 60, class = "PRIEST", online = true,
                                      guid = guid, note = note })
end
member("Bruno Lefort", 2, BRUNO, "Parse Orange")      -- Orange's lead
member("Dora Faure", 3, DORA, "Parse Orange")         -- an Orange raider
member("Emile Rocher", 3, EMILE, "Parse Bleu")        -- Bleu raiders, all rank 3
member("Fanny Morel", 3, FANNY, "Parse Bleu")
member("Gaspard Roy", 3, GASPARD, "Parse Bleu")
member("Hugo Petit", 3, HUGO, "Parse Bleu")
local HOME = WoW.guild

local PP = loadAddon()
local Live, Rec, Bank, Wire = PP.BankLive, PP.BankRecord, PP.Bank, PP.Wire
PP.Roster.Update()
WoW.advance(Rec.COALESCE + 0.1)
local T = GetServerTime()

local function banks() return rawget(ParsePartoutDB, "banks") or {} end
local function hear(kind, sender, channel, ...)
    WoW.fire("CHAT_MSG_ADDON", "ParsePartout", Wire.Encode(kind, ...), channel, sender, sender, 0, 0, "", 0)
end
local revs = {}
local function announce(sender, ...)
    revs[sender] = (revs[sender] or T) + 1
    hear("BK", sender, "GUILD", "1", tostring(revs[sender]), "1/1", table.concat({ ... }, " "))
end
-- The lines sent since the last call, decoded: { kind, f, channel, target }.
local function sent(kind, target)
    local out = {}
    for _, m in ipairs(WoW.addonSent) do
        local k, f = Wire.Decode(m.message)
        if k == kind and (not target or m.target == target) then out[#out + 1] = { f = f, channel = m.chatType, target = m.target } end
    end
    return out
end
local function clear() WoW.addonSent = {} end
local function snapOf(bank, src, at, by, rank, items, money)
    return { v = 1, bank = bank, src = src, at = at, by = by, rank = rank, money = money or 50000, items = items }
end
local function answer(sender, snap, tamper)
    local id = Bank.Identity(snap)
    local ch = Bank.Chunks(id.hash, id.payload)
    for i, c in ipairs(ch) do
        if tamper and i == 1 then c = c:gsub("m%w+", "m1") end
        hear("BD", sender, "WHISPER", id.hash, i .. "/" .. #ch, c)
    end
    return #ch
end
local function joined(lines)
    local parts = {}
    for _, l in ipairs(lines) do parts[#parts + 1] = l.f[3] end
    return table.concat(parts, " ")
end
local function fresh()
    Live._test.reset()
    clear()
end
-- Advances a second at a time until a BQ goes out (an answer must follow
-- within FIRST s), at most `limit` s.
local function untilAsked(limit)
    for _ = 1, limit do
        if #sent("BQ") > 0 then return true end
        WoW.advance(1)
    end
    return #sent("BQ") > 0
end
local function bq(target)
    local q = sent("BQ", target)
    return q[#q] and q[#q].f[1], #q
end

eq(Rec.Team("orange") and Rec.Team("orange").name, "Parse Orange", "Orange's bank guild resolved: its default")

--------------------------------------------------------------------------------
-- The announcement (BK)
--------------------------------------------------------------------------------

-- Nothing held: no BK, but the session's AQ BK (F4: a receiving-only client).
WoW.advance(PP.Share.FIRST_MAX + 1)
local asks = 0
for _, a in ipairs(sent("AQ")) do if a.f[1] == "BK" then asks = asks + 1 end end
eq(asks, 1, "nothing held: the session's AQ BK still goes out (ask)")
eq(#sent("BK"), 0, "  no BK record")

-- Recorded at the vault: announced.
clear()
WoW.guildBank = { tabs = { { viewable = true, slots = { [1] = { 2589, 20 }, [2] = { 4306, 5 } } } },
                  money = 123456, loaded = {} }
WoW.openBank()
WoW.advance(1.5)
WoW.closeBank()
local G3 = banks()["guild#3"]
check(G3 ~= nil, "Aline records the guild's bank (rank 3)")
local core = snapOf("core:orange", "Parse Orange", T - 50, BANKALT, 3, { ["2589"] = 40 })
local stale = snapOf("core:bleu", "Ancienne Banque", T - 40, BANKALT, 3, { ["2589"] = 1 })
ParsePartoutDB.banks["core:orange"], ParsePartoutDB.banks["core:bleu"] = core, stale
Live._test.handle().Changed()
WoW.advance(PP.Share.DEBOUNCE + 1)
local bk = sent("BK")
eq(#bk, 1, "a BK record goes out")
local payload = bk[1] and bk[1].f[4] or ""
check(payload:find(Bank.Identity(G3).text, 1, true) ~= nil, "  the guild's bank's identity")
check(payload:find(Bank.Identity(core).text, 1, true) ~= nil, "  Orange's, its guild still Orange's assignment")
check(payload:find(Bank.Identity(stale).text, 1, true) == nil, "  never Bleu's from a guild no longer Bleu's (F2)")
eq(bk[1] and bk[1].channel, "GUILD", "  on GUILD")

--------------------------------------------------------------------------------
-- The answer
--------------------------------------------------------------------------------

local gid = Bank.Identity(G3)
local gChunks = #Bank.Chunks(gid.hash, gid.payload)
clear()
hear("BQ", "Dora Faure", "WHISPER", gid.text)
local bd = sent("BD", "Dora Faure")
eq(#bd, gChunks, "Dora (rank 3) asks for the guild's bank of rank 3: every line, whispered")
eq(bd[1] and bd[1].channel, "WHISPER", "  on WHISPER")
eq(joined(bd), gid.payload, "  the payload, whole")
eq(bd[1] and bd[1].f[2], "1/" .. gChunks, "  numbered")
clear()
hear("BQ", "Dora Faure", "WHISPER", gid.text)
eq(#sent("BD"), 0, "Dora again within the minute: refused (one per asker)")
eq(Live._test.stats().refused, 1, "  counted")
WoW.advance(61)
clear()
hear("BQ", "Carl Martin", "WHISPER", gid.text)
eq(#sent("BD"), 0, "Carl, an officer (rank 1), asks for rank 3's: nothing")
hear("BQ", "Emile Rocher", "WHISPER", Bank.Identity(core).text)
eq(#sent("BD"), 0, "Emile, a Bleu raider, asks for Orange's: nothing")
hear("BQ", "dora faure", "WHISPER", gid.text)
eq(#sent("BD"), 0, "a name that isn't exact: nothing")
eq(Live._test.stats().answered, 1, "  none of these even started an answer (only Dora's first)")
hear("BQ", "Dora Faure", "GUILD", gid.text)
eq(#sent("BD"), 0, "a BQ on GUILD: nothing")
hear("BQ", "Dora Faure", "WHISPER", (gid.text:gsub("%.[0-9a-z]+$", ".zzz")))
eq(#sent("BD"), 0, "an identity not held: nothing")
WoW.combat = true
hear("BQ", "Dora Faure", "WHISPER", gid.text)
WoW.combat = false
eq(#sent("BD"), 0, "in combat: dropped")
WoW.fire("PLAYER_LEAVING_WORLD")
hear("BQ", "Dora Faure", "WHISPER", gid.text)
WoW.fire("PLAYER_ENTERING_WORLD")
eq(#sent("BD"), 0, "in a loading screen: dropped")
WoW.inInstance = "raid"
hear("BQ", "Dora Faure", "WHISPER", gid.text)
WoW.inInstance = nil
eq(#sent("BD"), 0, "in a raid: dropped")

-- Four answers a minute in all (G2).
fresh()
for _, who in ipairs({ "Dora Faure", "Emile Rocher", "Fanny Morel", "Gaspard Roy", "Hugo Petit" }) do
    hear("BQ", who, "WHISPER", gid.text)
end
eq(#sent("BD", "Gaspard Roy"), gChunks, "four askers in a minute: the fourth answered")
eq(#sent("BD", "Hugo Petit"), 0, "  the fifth refused")
eq(Live._test.stats().answered, 4, "  four answers")

-- Two being sent at once at most (G2).
fresh()
WoW.advance(61)
WoW.ctlHold = true
hear("BQ", "Dora Faure", "WHISPER", gid.text)
hear("BQ", "Emile Rocher", "WHISPER", gid.text)
hear("BQ", "Fanny Morel", "WHISPER", gid.text)
eq(Live._test.stats().answered, 2, "two answers under way")
eq(Live._test.stats().refused, 1, "  a third refused")
WoW.ctlDeliver()
WoW.ctlHold = false

-- A demotion mid-answer stops the remaining lines (F6).
fresh()
WoW.advance(61)
local bigItems = {}
for i = 1, 120 do bigItems[tostring(10000 + i)] = i end
local G3big = snapOf("guild", "Parse Partout", T + 5, ALINE, 3, bigItems, 999)
ParsePartoutDB.banks["guild#3"] = G3big
local bigId = Bank.Identity(G3big)
local bigN = #Bank.Chunks(bigId.hash, bigId.payload)
check(bigN >= 3, "a bank of several lines (" .. bigN .. ")")
WoW.ctlHold = true
hear("BQ", "Dora Faure", "WHISPER", bigId.text)
WoW.ctlDeliver(1)
eq(#sent("BD", "Dora Faure"), 1, "the first line left")
HOME.members[4].rank = 4                                   -- Dora: Member
WoW.fire("GUILD_ROSTER_UPDATE")                            -- its read queued, not landed
check(PP.Roster.Pending(), "(the roster's read is queued)")
WoW.ctlDeliver()
eq(#sent("BD", "Dora Faure"), 1, "Dora demoted, the roster not read yet: no further line leaves (Codex on #215)")
WoW.advance(2)
WoW.ctlDeliver()
WoW.ctlHold = false
eq(#sent("BD", "Dora Faure"), 1, "  nor once it is read")
HOME.members[4].rank = 3
PP.Roster.Update()

-- A routine roster read during an answer: the held line goes once it lands
-- (Codex on #215).
fresh()
WoW.advance(61)
WoW.ctlHold = true
hear("BQ", "Dora Faure", "WHISPER", bigId.text)
WoW.ctlDeliver(1)
WoW.fire("GUILD_ROSTER_UPDATE")                            -- nothing changed
WoW.ctlDeliver()
eq(#sent("BD", "Dora Faure"), 1, "a roster read queued: the next line waits")
WoW.advance(3)
WoW.ctlDeliver()
WoW.ctlHold = false
eq(#sent("BD", "Dora Faure"), bigN, "  the read in, nothing changed: the answer completes")
eq(joined(sent("BD", "Dora Faure")), bigId.payload, "  whole")

-- A worst-case bank through Comm's own pacer (F9: another ChatThrottleLib).
fresh()
WoW.advance(61)
local worst = { v = 1, bank = "guild", src = "Parse Partout", at = T + 6, by = ALINE, rank = 3, money = 1, items = {} }
for i = 1, Bank.MAX_KEYS do worst.items[(250000 + i) .. ":" .. -(9000 + i)] = 1 end
ParsePartoutDB.banks["guild#3"] = worst
local wid = Bank.Identity(worst)
local wN = #Bank.Chunks(wid.hash, wid.payload)
ChatThrottleLib.version = 31
hear("BQ", "Dora Faure", "WHISPER", wid.text)
WoW.advance(wN * PP.Comm.PACE + 5)
ChatThrottleLib.version = 32
local wl = sent("BD", "Dora Faure")
eq(#wl, wN, "a worst-case bank: all " .. wN .. " lines through the pacer")
eq(joined(wl), wid.payload, "  whole")
ParsePartoutDB.banks["guild#3"] = G3

--------------------------------------------------------------------------------
-- The pull
--------------------------------------------------------------------------------

fresh()
ParsePartoutDB.banks["core:orange"] = nil
local S1 = snapOf("core:orange", "Parse Orange", T + 10, BANKALT, 3, { ["2589"] = 60, ["6266:1203"] = 1 }, 7777)
local s1 = Bank.Identity(S1)
announce("Bruno Lefort", s1.text)
WoW.advance(50)
eq(bq("Bruno Lefort"), nil, "an announced bank: not pulled before its delay")
check(untilAsked(Live.DELAY_MAX + Live.TICK), "then asked")
eq(bq("Bruno Lefort"), s1.text, "  of its holder, by whisper")
eq(sent("BQ")[1] and sent("BQ")[1].channel, "WHISPER", "  on WHISPER")
answer("Dora Faure", S1)
eq(banks()["core:orange"], nil, "lines from someone not asked: ignored")
WoW.combat = true
answer("Bruno Lefort", S1)
WoW.combat = false
eq(banks()["core:orange"], nil, "Bruno's lines heard in combat: dropped")
answer("Bruno Lefort", S1)
local got = banks()["core:orange"]
check(got ~= nil, "Bruno's lines: saved")
eq(got and got.src, "Parse Orange", "  its guild")
eq(got and got.items["2589"], 60, "  its items")
eq(got and got.money, 7777, "  its gold")
eq(got and got.by, BANKALT, "  its recorder")
eq(Bank.Identity(got).text, s1.text, "  the same identity")
eq(Live._test.stats().completed, 1, "  counted")
clear()
WoW.advance(PP.Share.DEBOUNCE + 1)
check(sent("BK")[1] and sent("BK")[1].f[4]:find(s1.text, 1, true) ~= nil, "  and announced in turn")

-- /pp banque.
newChat()
SlashCmdList.PARSEPARTOUT("banque texte")
check(chatHas("Banque du core Orange %(Parse Orange%) : relevée"), "/pp banque: Orange's bank")
check(chatHas("annoncée par 1 ; empreinte " .. s1.hash), "  its holders and its fingerprint")
check(chatHas("Banque de la guilde %(Parse Partout%)"), "  the guild's bank")
check(chatHas("par Aline [^;]*%(ce compte%) ; annoncée"), "  recorded here: by this account's character (#217)")
check(chatHas("Banque du core Orange %(Parse Orange%) : relevée [^;]*par un personnage hors de la guilde %(non vérifié%)"),
      "  received, by a character outside the guild: unverified")
local mine = banks()["guild#3"]
local theirs = {}
for k, v in pairs(mine) do theirs[k] = v end
theirs.byName, theirs.by = nil, HOME.members[4].guid
ParsePartoutDB.banks["guild#3"] = theirs
newChat()
SlashCmdList.PARSEPARTOUT("banque texte")
check(chatHas("Banque de la guilde %(Parse Partout%) : relevée [^;]*par Dora Faure %(non vérifié%)"),
      "  received from a guildmate: named, unverified")
ParsePartoutDB.banks["guild#3"] = mine
check(chatHas("7777") == false and chatHas("0 po"), "  its gold in gold pieces")
SlashCmdList.PARSEPARTOUT("bank text")
check(chatHas("Banque du core Orange"), "/pp bank: the same")
local homeName = WoW.guild.name
WoW.guild.name = ""                                        -- in a guild, its name unreadable
newChat()
SlashCmdList.PARSEPARTOUT("banque texte")
check(chatHas("pas encore lue"), "the guild's name unreadable: waits for the roster (Codex on #218)")
check(not chatHas("Hors de Parse Partout"), "  never the account's view")
WoW.guild.name = homeName
newChat()
SlashCmdList.PARSEPARTOUT("erreurs")
check(chatHas("Partage des banques : 1 demande%(s%) commencée%(s%), 1 reçue%(s%)"), "/pp erreurs: the counters")

-- The holders in turn, then the next identity still newer (F8).
fresh()
local S2 = snapOf("core:orange", "Parse Orange", T + 30, BANKALT, 3, { ["2589"] = 61 })
local S3 = snapOf("core:orange", "Parse Orange", T + 20, BANKALT, 3, { ["2589"] = 62 })
local s2, s3 = Bank.Identity(S2), Bank.Identity(S3)
local dmin0, dmax0 = Live.DELAY_MIN, Live.DELAY_MAX
Live.DELAY_MIN, Live.DELAY_MAX = 60, 60                    -- both due at once: the newest first
announce("Bruno Lefort", s2.text)
announce("Dora Faure", s2.text, s3.text)
untilAsked(Live.DELAY_MAX + Live.TICK)
Live.DELAY_MIN, Live.DELAY_MAX = dmin0, dmax0
eq(bq("Bruno Lefort"), s2.text, "the newest identity, its first holder by name")
eq(bq("Dora Faure"), nil, "  one holder at a time")
WoW.advance(Live.FIRST + 0.5)
eq(bq("Dora Faure"), s2.text, "no line within 20 s: the next holder")
clear()
WoW.advance(Live.FIRST + 0.5)
eq(bq("Dora Faure"), s3.text, "  the holders done: the next identity still newer than ours")
clear()
WoW.advance(Live.FIRST + 0.5)
eq(select(2, bq()), 0, "  then nothing more")
eq(Live._test.stats().timedout, 1, "  a pull that timed out")
eq(Live._test.pull(), nil, "  over")

-- A tampered snapshot (its hash): refused, never saved.
fresh()
local S4 = snapOf("core:orange", "Parse Orange", T + 40, BANKALT, 3, { ["2589"] = 63 })
announce("Bruno Lefort", Bank.Identity(S4).text)
announce("Dora Faure", Bank.Identity(S4).text)            -- her older ones no longer held
untilAsked(Live.DELAY_MAX + Live.TICK)
check(bq("Bruno Lefort") ~= nil, "a fourth asked")
answer("Bruno Lefort", S4, true)
eq(Live._test.stats().rejected, 1, "  its gold changed on the way: refused")
eq(banks()["core:orange"].items["2589"], 60, "  never saved")

-- A BQ that fails on its way (not our guards): the next holder at once
-- (Codex on #215).
fresh()
local dmin1, dmax1 = Live.DELAY_MIN, Live.DELAY_MAX
Live.DELAY_MIN, Live.DELAY_MAX = 60, 60
local S4b = snapOf("core:orange", "Parse Orange", T + 45, BANKALT, 3, { ["2589"] = 68 })
announce("Bruno Lefort", Bank.Identity(S4b).text)
announce("Dora Faure", Bank.Identity(S4b).text)
WoW.addonFailTo = { ["Bruno Lefort"] = 9 }
untilAsked(Live.DELAY_MAX + Live.TICK)
WoW.addonFailTo = nil
Live.DELAY_MIN, Live.DELAY_MAX = dmin1, dmax1
eq(bq("Dora Faure"), Bank.Identity(S4b).text, "Bruno's BQ refused by the client: Dora asked at once")
eq(Live._test.stats().timedout, 0, "  no timeout")
answer("Dora Faure", S4b)
eq(banks()["core:orange"].items["2589"], 68, "  hers saved")

-- A raid holds the pull; it starts after, with no new BK (G1). Two banks,
-- one cooldown.
fresh()
local S5 = snapOf("core:orange", "Parse Orange", T + 50, BANKALT, 3, { ["2589"] = 64 })
local G3b = snapOf("guild", "Parse Partout", GetServerTime(), DORA, 3, { ["2589"] = 99 })
announce("Bruno Lefort", Bank.Identity(S5).text)
announce("Dora Faure", Bank.Identity(G3b).text)
WoW.inInstance = "raid"
WoW.advance(Live.DELAY_MAX + Live.TICK)
eq(select(2, bq()), 0, "in a raid: nothing asked")
check(Live.StateText():find("raid", 1, true) ~= nil, "  /pp erreurs says why")
WoW.inInstance = nil
untilAsked(Live.TICK + 1)
eq(bq("Bruno Lefort"), Bank.Identity(S5).text, "out of the raid: asked, with no new announcement")
answer("Bruno Lefort", S5)
eq(banks()["core:orange"].items["2589"], 64, "  saved")
clear()
WoW.advance(Live.TICK * 3)
eq(select(2, bq()), 0, "the second bank waits: one pull every 10 min")
check(Live.StateText():find("10 min", 1, true) ~= nil, "  /pp erreurs says so")
untilAsked(Live.COOLDOWN)
eq(bq("Dora Faure"), Bank.Identity(G3b).text, "the cooldown over: the guild's bank, with no new announcement")
answer("Dora Faure", G3b)
eq(banks()["guild#3"].items["2589"], 99, "  saved")

-- Eligibility lost during the delay.
fresh()
local S6 = snapOf("core:orange", "Parse Orange", T + 60, BANKALT, 3, { ["2589"] = 65 })
announce("Bruno Lefort", Bank.Identity(S6).text)
WoW.advance(30)
HOME.members[1].note = "Parse Bleu"
PP.Roster.Update()
WoW.advance(Live.DELAY_MAX + Live.TICK)
eq(select(2, bq()), 0, "Aline moved to Bleu during the delay: Orange's never asked")
HOME.members[1].note = "Parse Orange"
PP.Roster.Update()

-- A bank of a guild that isn't the team's (F2), and an offline holder.
fresh()
local S7 = snapOf("core:orange", "Autre Coffre", T + 70, BANKALT, 3, { ["2589"] = 66 })
announce("Bruno Lefort", Bank.Identity(S7).text)
WoW.advance(Live.DELAY_MAX + Live.TICK)
eq(select(2, bq()), 0, "a snapshot of another guild than Orange's: never asked")
fresh()
HOME.members[3].online = false                 -- Bruno
PP.Roster.Update()
announce("Bruno Lefort", Bank.Identity(S6).text)
WoW.advance(Live.DELAY_MAX + Live.TICK)
eq(select(2, bq()), 0, "a holder offline: never asked")
HOME.members[3].online = true
PP.Roster.Update()

-- Our copy of a guild no longer the team's counts as none (Codex on #215):
-- Orange back on Parse Orange, an older Parse Orange snapshot is taken.
fresh()
ParsePartoutDB.banks["core:orange"] = snapOf("core:orange", "Autre Coffre", GetServerTime(), BANKALT, 3, { ["2589"] = 70 })
local S8 = snapOf("core:orange", "Parse Orange", T + 90, BANKALT, 3, { ["2589"] = 71 })
announce("Bruno Lefort", Bank.Identity(S8).text)
check(untilAsked(Live.DELAY_MAX + Live.TICK), "a newer snapshot of a guild no longer Orange's: Parse Orange's older one still asked")
answer("Bruno Lefort", S8)
eq(banks()["core:orange"].items["2589"], 71, "  and saved over it")

-- A BQ the guards held back (combat) ends the pull; its holder stays a
-- candidate, asked after the cooldown (Codex on #215).
fresh()
local S9 = snapOf("core:orange", "Parse Orange", T + 100, BANKALT, 3, { ["2589"] = 72 })
announce("Bruno Lefort", Bank.Identity(S9).text)
WoW.ctlHold = true
for _ = 1, Live.DELAY_MAX + Live.TICK do
    if Live._test.pull() then break end
    WoW.advance(1)
end
check(Live._test.pull() ~= nil, "a pull started, its BQ queued")
WoW.combat = true
WoW.ctlDeliver()
WoW.ctlHold = false
eq(#sent("BQ"), 0, "  combat before it left: never sent")
eq(Live._test.pull(), nil, "  the pull ended")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
check(untilAsked(Live.COOLDOWN + Live.TICK * 2), "after the cooldown, Bruno asked again")
eq(bq("Bruno Lefort"), Bank.Identity(S9).text, "  for the same snapshot")
answer("Bruno Lefort", S9)
eq(banks()["core:orange"].items["2589"], 72, "  saved")

-- A newer identity announced later keeps its own delay (Codex on #215): the
-- older one's delay starts the pull, with the older one.
fresh()
local dmin, dmax = Live.DELAY_MIN, Live.DELAY_MAX
Live.DELAY_MIN, Live.DELAY_MAX = 60, 60
local older = snapOf("core:orange", "Parse Orange", T + 110, BANKALT, 3, { ["2589"] = 73 })
local newer = snapOf("core:orange", "Parse Orange", T + 120, BANKALT, 3, { ["2589"] = 74 })
announce("Dora Faure", Bank.Identity(older).text)
WoW.advance(55)
announce("Bruno Lefort", Bank.Identity(newer).text)
check(untilAsked(Live.TICK * 2), "the older one's delay over: a pull")
eq(bq("Dora Faure"), Bank.Identity(older).text, "  for the older snapshot, from its holder")
eq(bq("Bruno Lefort"), nil, "  the newer one not asked before its own delay")
Live.DELAY_MIN, Live.DELAY_MAX = dmin, dmax
answer("Dora Faure", older)

-- A finished pull's timers never move the next one on (V3): pull A answered
-- at once, pull B started before A's first-line timer fires.
fresh()
local cool, dmin2, dmax2 = Live.COOLDOWN, Live.DELAY_MIN, Live.DELAY_MAX
Live.COOLDOWN, Live.DELAY_MIN, Live.DELAY_MAX = 0, 5, 5
local A = snapOf("core:orange", "Parse Orange", T + 130, BANKALT, 3, { ["2589"] = 75 })
local B = snapOf("core:orange", "Parse Orange", T + 140, BANKALT, 3, { ["2589"] = 76 })
announce("Bruno Lefort", Bank.Identity(A).text)
untilAsked(Live.TICK * 2)
local askedA = GetTime()
answer("Bruno Lefort", A)
eq(banks()["core:orange"].items["2589"], 75, "V3: pull A answered at once")
clear()
announce("Gaspard Roy", Bank.Identity(B).text)
announce("Hugo Petit", Bank.Identity(B).text)
untilAsked(Live.TICK * 2)
eq(bq("Gaspard Roy"), Bank.Identity(B).text, "  pull B: Gaspard asked first")
local askedB = GetTime()
check(askedB - askedA < Live.FIRST, "  (before A's first-line timer)")
WoW.advance(askedA + Live.FIRST + 0.5 - GetTime())
eq(bq("Hugo Petit"), nil, "  A's timer fired: Hugo not asked, B keeps Gaspard")
WoW.advance(askedB + Live.FIRST + 0.5 - GetTime())
eq(bq("Hugo Petit"), Bank.Identity(B).text, "  Gaspard's own first-line timer: Hugo next")
answer("Hugo Petit", B)
Live.COOLDOWN, Live.DELAY_MIN, Live.DELAY_MAX = cool, dmin2, dmax2

-- Whether a bank can be sent whole is worked out once per snapshot, a refusal too.
do
    local chunked, realChunks = 0, Bank.Chunks
    Bank.Chunks = function(...) chunked = chunked + 1 return realChunks(...) end
    local small = snapOf("core:orange", "Parse Orange", T + 1, BANKALT, 3, { ["2589"] = 1 })
    check(Bank.Fits(Bank.Identity(small)) and Bank.Fits(Bank.Identity(small)), "a small bank fits")
    eq(chunked, 1, "  worked out once")
    Bank.Chunks = function() chunked = chunked + 1 return nil end
    small.at = T + 2
    check(not Bank.Fits(Bank.Identity(small)) and not Bank.Fits(Bank.Identity(small)), "a new stamp: asked again, one that doesn't fit")
    eq(chunked, 2, "  once too")
    Bank.Chunks = realChunks
end

-- The switch off: inert.
fresh()
PP.Settings.SetBank(false)
hear("BQ", "Dora Faure", "WHISPER", Bank.Identity(banks()["guild#3"]).text)
eq(#sent("BD"), 0, "the switch off: no answer")
announce("Bruno Lefort", Bank.Identity(snapOf("core:orange", "Parse Orange", T + 80, BANKALT, 3, { ["2589"] = 67 })).text)
WoW.advance(Live.DELAY_MAX + Live.TICK)
eq(select(2, bq()), 0, "  no pull")
WoW.advance(PP.Share.FIRST_MAX + PP.Share.DEBOUNCE + 1)
eq(#sent("BK"), 0, "  no announcement")
eq(Live.StateText(), nil, "  /pp erreurs: no sharing line")
newChat()
SlashCmdList.PARSEPARTOUT("banque texte")
check(chatHas("désactivées"), "  /pp banque says it is off")
PP.Settings.SetBank(true)

done("test_bank_live")
