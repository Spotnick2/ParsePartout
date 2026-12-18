-- PartoutProbe's raidseul procedure (Tools/PartoutProbe/Raid.lua, #194, PR
-- A): durability and weapon enchants read secret-safe, each world entry's
-- three readings, the group and countdown events logged by shape, the PARTY
-- test messages sent and received, the repair cast announced once. Runs
-- locally only (ForeverProbe is private; CI skips it).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

-- The client's side: slot 1 broken, slot 5 at half, slot 6 secret, the rest
-- without durability; an oil on the main hand.
local DUR = { [1] = { 0, 60 }, [5] = { 40, 80 }, [6] = "secret" }
GetInventoryItemDurability = function(slot)
    local d = DUR[slot]
    if d == "secret" then return WoW.MarkSecret(10, "cur"), 100 end
    if d then return d[1], d[2] end
    return nil, nil
end
C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function(slot)
    if slot == 16 then return { enchantID = 2629, remainingTimeMs = 1700000, chargesRemaining = 0, hasExpirationTime = true } end
    return nil
end }
GetWeaponEnchantInfo = function() return true, 1700000, 0, 2629, false end
local INSTANCE = { inside = false, kind = "none", id = 0 }
IsInInstance = function() return INSTANCE.inside, INSTANCE.kind end
GetInstanceInfo = function() return "Invented Halls", INSTANCE.kind, 1, "Normal", 5, 0, false, INSTANCE.id end
UnitAffectingCombat = function() return false end
GetRaidTargetIndex = function() return 8 end
local SENT = {}
C_ChatInfo.SendAddonMessage = function(prefix, text, channel) SENT[#SENT + 1] = { prefix, text, channel }; return 0 end

loadAddon()
local FP = loadForeverProbe()
local P = loadPartoutProbe()
newChat()
local R = P.raid
check(R ~= nil, "Raid.lua loads with the probe (its TOC line)")

-- M1: durability.
local out = R.durability("test")
eq(out.readable, 2, "durability: the two readable items")
eq(out.secret, 1, "  the secret one counted apart")
eq(out.slots[1].pct, 0, "  a broken item is 0%")
eq(out.slots[5].pct, 50, "  half")
check(out.slots[6].curSecret and out.slots[6].cur == "<secret>", "  a secret shown as <secret>, never read")
check(PartoutProbeDB.raid.reads["durability test"] ~= nil, "  saved under its label")

-- M4: both enchant APIs.
local en = R.enchants("test")
eq(en.hands[16].enchantID, "2629", "the main hand's enchant")
eq(en.hands[17].type, "nil", "  none on the off hand")
eq(en.legacy[4], "2629", "  the legacy API's id too")

-- M0: a world entry, its three readings.
INSTANCE.inside, INSTANCE.kind, INSTANCE.id = true, "party", 229
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
WoW.fire("LOADING_SCREEN_DISABLED")
WoW.advance(0.1)
local e = PartoutProbeDB.raid.entries[#PartoutProbeDB.raid.entries]
eq(#e.points, 3, "an entry: PLAYER_ENTERING_WORLD, LOADING_SCREEN_DISABLED and the next frame")
eq(e.points[1].kind, '"party"', "  the instance type")
eq(e.points[1].instanceID, "229", "  and its id, GetInstanceInfo's 8th")
eq(e.points[1].durReadable, 2, "  durability read at that moment")
check(select(1, R.lastEntry()), "  lastEntry reports it")

-- Group and countdown events: names and GUIDs by shape only.
WoW.fire("GROUP_LEFT", 1, "Party-0-ABCDEF")
WoW.fire("GROUP_JOINED", 1, "Party-0-ABCDF0")
WoW.fire("START_PLAYER_COUNTDOWN", "Player-1-00000001", 10, 10, true, "Invented Name")
local log = table.concat(PartoutProbeDB.log, "\n")
check(not log:find("ABCDEF", 1, true) and not log:find("Invented Name", 1, true), "no GUID or name logged")
check(log:find("START_PLAYER_COUNTDOWN", 1, true), "  the countdown logged")

-- A PARTY test message: sent on the test prefix, received with its channel.
R.sendParty("inside")
eq(SENT[#SENT][1], "ParsePartoutT", "a PARTY message on the test prefix")
eq(SENT[#SENT][3], "PARTY", "  on PARTY")
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "RP inside 7", "PARTY", "Invented Name")
local got = PartoutProbeDB.raid.received[#PartoutProbeDB.raid.received]
eq(got.kind, "inside", "received: the parsed kind")
eq(got.n, 7, "  its number")
eq(got.text, nil, "  never the text itself")
check(not tostring(got.sender):find("Invented", 1, true), "  its sender by shape only")
local ignored = PartoutProbeDB.raid.ignored or 0
WoW.fire("CHAT_MSG_ADDON", "OtherPrefix", "RP inside 1", "PARTY", "Someone")
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "RP inside 8", "RAID", "Someone")
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "RP inside 9 Invented Name", "PARTY", "Someone")
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "RP bot 22700", "PARTY", "Someone")
eq(PartoutProbeDB.raid.received[#PartoutProbeDB.raid.received], got, "another prefix, channel or form isn't kept")
eq(PartoutProbeDB.raid.ignored, ignored + 3, "  the test prefix's others counted")
check(not table.concat(PartoutProbeDB.log, "\n"):find("Invented Name", 1, true), "  and nothing of them logged")
WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", "RP bot 22700 4", "PARTY", "Someone")
got = PartoutProbeDB.raid.received[#PartoutProbeDB.raid.received]
check(got.kind == "bot" and got.spell == 22700 and got.n == 4, "the bot's form: its spell and number")

-- A send's result: only Success counts.
C_ChatInfo.SendAddonMessage = function(prefix, text, channel) SENT[#SENT + 1] = { prefix, text, channel }; return 3 end
eq(R.sendParty("inside"), false, "a refused send isn't a success")
C_ChatInfo.SendAddonMessage = function(prefix, text, channel) SENT[#SENT + 1] = { prefix, text, channel }; return 0 end
eq(R.sendParty("inside"), true, "  a Success is")

-- M6b: a repair bot's successful cast is announced once, from the event.
C_Item = C_Item or {}
C_Item.GetItemSpell = function(item) if item == 287961 then return "Portable Repair Bot", 1299999 end end
check(R.isBot(22700) and R.isBot(1307385) and R.isBot(1324661), "the bot summons")
check(not R.isBot(22704) and not R.isBot(1263034), "  never the crafts: a craft deploys nothing")
check(R.isBot(1299999), "  and a bot item's own use spell, asked of the client")
check(not R.isBot(133), "  not any other spell")
local before = #SENT
R.setRepair(true)
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-0000", 133)
eq(#SENT, before, "another spell's cast isn't announced")
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-0000", 22700)
eq(#SENT, before + 1, "the bot's cast announced on PARTY")
check(SENT[#SENT][2]:find("^RP bot 22700 %d+$"), "  in the bot's form")
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-0001", 22700)
eq(#SENT, before + 1, "  once only")
R.setRepair(false)

-- M6c: a repair bot seen nearby, by its NPC id from a plain GUID.
do
    local UNITS = {
        nameplate1 = { guid = "Creature-0-4615-0-389-14337-0000B4265F", name = "Field Repair Bot 74A" },
        nameplate2 = { guid = "Creature-0-4615-0-389-1553-0000342808", name = "Greater Duskbat" },
        nameplate3 = { guid = "Player-1-00000001", name = "Invented Name", player = true },
        nameplate4 = { guid = "secret", name = "Invented Bot" },
    }
    local saved = {}
    for _, k in ipairs({ "UnitExists", "UnitGUID", "UnitName", "UnitIsPlayer", "UnitPlayerControlled" }) do saved[k] = rawget(_G, k) end
    rawset(_G, "UnitExists", function(u) return UNITS[u] ~= nil end)
    rawset(_G, "UnitGUID", function(u)
        local x = UNITS[u]
        if x and x.guid == "secret" then return WoW.MarkSecret("Creature-0-1-0-1-277849-1", "guid") end
        return x and x.guid
    end)
    rawset(_G, "UnitName", function(u) return UNITS[u] and UNITS[u].name end)
    rawset(_G, "UnitIsPlayer", function(u) return UNITS[u] ~= nil and UNITS[u].player == true end)
    rawset(_G, "UnitPlayerControlled", function() return false end)
    eq(R.npcOf("Creature-0-4615-0-389-14337-0000B4265F"), 14337, "npcOf: a creature GUID's NPC id")
    eq(R.npcOf("Player-1-00000001"), nil, "  none for a player")
    INSTANCE.inside, INSTANCE.kind = true, "raid"
    for _, u in ipairs({ "nameplate2", "nameplate3", "nameplate4", "nameplate1" }) do WoW.fire("NAME_PLATE_UNIT_ADDED", u) end
    local bots = PartoutProbeDB.raid.bots
    eq(#bots, 1, "M6c: the bot is saved, and only it")
    eq(bots[1].npc, 14337, "  its NPC id")
    eq(bots[1].source, "nameplate", "  where it was seen")
    eq(bots[1].inside, "raid", "  in what")
    local c = PartoutProbeDB.raid.units.raid
    eq(c.seen, 3, "  creatures counted")
    eq(c.secretGuid, 1, "  a secret GUID counted")
    eq(c.npc, 2, "  NPC ids read")
    eq(c.player, 1, "  a player counted apart")
    WoW.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    eq(#PartoutProbeDB.raid.bots, 1, "  one sighting a minute per source")
    WoW.advance(61)
    WoW.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    eq(#PartoutProbeDB.raid.bots, 2, "  then another")
    local saved_ = table.concat(PartoutProbeDB.log, "\n")
    for _, b in ipairs(PartoutProbeDB.raid.bots) do for k, v in pairs(b) do saved_ = saved_ .. tostring(v) end end
    check(not saved_:find("Invented", 1, true) and not saved_:find("0000B4265F", 1, true), "  no name or GUID saved or logged")
    -- A group member's bot cast: the deployment, without its GUID (Codex on #219).
    WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "raid6", "Cast-0", 22704)     -- crafting the item
    WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "raid3", "Cast-1", 22700)     -- the summon
    WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "raid4", "Cast-2", WoW.MarkSecret(424242, "spell"))
    WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "raid5", "Cast-3", 133)
    WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "nameplate2", "Cast-4", 22700)
    local deploys = PartoutProbeDB.raid.deploys
    eq(#deploys, 1, "a group member's bot summon: recorded, only it (a craft isn't)")
    eq(deploys[1].spell, 22700, "  its spell")
    eq(deploys[1].group, "raid", "  from the raid, no unit or name")
    eq(c.groupCasts, 4, "  group casts counted, a nameplate's not")
    eq(c.groupCastSecret, 1, "  a secret spell id counted apart")
    WoW.advance(61)
    WoW.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    local last = PartoutProbeDB.raid.bots[#PartoutProbeDB.raid.bots]
    eq(last.sinceCast, 61, "  a sighting after it says how long after")

    -- The witness procedure: Seen, then each source read on purpose.
    local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
    local Driver = dofile(root .. "/testing/StepsDriver.lua")
    local d = Driver.new({ advance = WoW.advance })
    d:Start(ForeverProbe.modules.PartoutProbe, "bot")
    d:Press("Next")
    UNITS.mouseover = UNITS.nameplate2                       -- another NPC, before the step
    WoW.fire("UPDATE_MOUSEOVER_UNIT")
    d:Press("Seen")
    local w = PartoutProbeDB.raid.witnesses[1]
    check(w ~= nil and w.inside == '"raid"', "bot: Seen opens a witness, in the raid")
    eq(#w.attempts, 0, "  passing over another NPC records nothing")
    d:Press("Next")
    eq(d:Result(3).check, "FAIL", "  the mouseover step without the command fails")
    check(tostring(d:Result(3).checkDetail):find("no /fp partout bot", 1, true), "  saying so")
    d:Press("Back")
    SlashCmdList.FOREVERPROBE("partout bot")
    check(tostring(w.attempts[#w.attempts].shape) == "npc", "  the command on another NPC: inconclusive")
    UNITS.mouseover = UNITS.nameplate1                       -- the bot
    SlashCmdList.FOREVERPROBE("partout bot")
    d:Press("Next")
    eq(d:Result(3).check, "PASS", "  the command on the bot: passes")
    d:Press("Back")
    d:Advance(1)
    d:Press("Next")
    eq(d:Result(3).check, "FAIL", "  back again, no new command: the earlier read doesn't count")
    UNITS.target = UNITS.nameplate4                          -- the bot, its GUID secret
    d:Press("Read")
    eq(d:Result(4).check, "FAIL", "  a secret GUID on the target: fails")
    check(tostring(d:Result(4).checkDetail):find("target: secret", 1, true), "  conclusive, said")
    d:Press("Read")
    eq(d:Result(5).check, "PASS", "  the bot's plate, there before Seen: found by the scan")
    eq(w.attempts[#w.attempts].plates, 1, "  the scan counts the creature plates before it")
    d:Press("Back")
    local bot = UNITS.nameplate1
    UNITS.nameplate1 = nil
    d:Press("Read")
    eq(d:Result(5).check, "FAIL", "  no bot plate, a secret one: fails")
    check(tostring(d:Result(5).checkDetail):find("inconclusive (hidden)", 1, true), "  inconclusive")
    UNITS.nameplate1 = bot
    local saved_w = ""
    for _, u in ipairs(w.attempts) do for _, v in pairs(u) do saved_w = saved_w .. tostring(v) end end
    check(not saved_w:find("Invented", 1, true) and not saved_w:find("0000B4265F", 1, true), "  no name or GUID in the witness")
    -- An earlier revision's records: the report goes on (Codex on #219).
    table.insert(PartoutProbeDB.raid.witnesses, 1, { gt = 0, at = 0, inside = '"raid"', units = { { source = "mouseover", shape = "npc" } } })
    table.insert(PartoutProbeDB.raid.deploys, 1, { at = 0, spell = 22704, group = "raid", inside = "raid" })
    newChat()
    SlashCmdList.FOREVERPROBE("partout raid")
    local rep = table.concat(PartoutProbeDB.log, "\n")
    check(rep:find("an earlier revision's, inconclusive", 1, true), "  an old witness: reported inconclusive")
    check(rep:find("craft 22704), ignored", 1, true), "  an old craft row: not a deployment")
    check(rep:find("bot summon 22700 by raid", 1, true), "  the summon still reported")
    check(rep:find("witness in \"raid\": mouseover:", 1, true), "  and the new witness after them")
    for _, k in ipairs({ "UnitExists", "UnitGUID", "UnitName", "UnitIsPlayer", "UnitPlayerControlled" }) do rawset(_G, k, saved[k]) end
    INSTANCE.inside, INSTANCE.kind = true, "party"
end

-- The procedure through its panel.
local RC = {}
C_PartyInfo.DoReadyCheck = function() RC[#RC + 1] = "ready"; C_Timer.After(0.5, function() WoW.fire("READY_CHECK", "Invented Name", 30) end) end
C_PartyInfo.DoCountdown = function(n) RC[#RC + 1] = n; return true end
do
    local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
    local Driver = dofile(root .. "/testing/StepsDriver.lua")
    local d = Driver.new({ advance = WoW.advance })
    local Module = ForeverProbe.modules.PartoutProbe
    d:Start(Module, "raidseul")
    d:Press("Next")
    eq(d:Result(2).status, "done", "raidseul: durability read on arrival")
    d:Press("Next")
    -- The ready check: the event comes after the click's handler returned.
    eq(d:At(), 4, "the ready check's click")
    d:Press("Ready check")
    eq(RC[1], "ready", "  DoReadyCheck called from the click")
    eq(d:At(), 5, "  then a step waits for its event")
    d:Advance(1)
    eq(d:Result(5).check, "PASS", "  READY_CHECK a moment later passes")
    WoW.fire("READY_CHECK_FINISHED", false)
    d:Advance(1)
    eq(d:At(), 7, "  the finish ends the next")
    d:Press("Countdown 10")
    check(tostring(d:Result(7).detail):find("returned true", 1, true), "the countdown's own return is recorded")
    WoW.fire("START_PLAYER_COUNTDOWN", "Player-1-00000001", 10, 10, true, "Invented Name")
    d:Advance(1)
    eq(d:Result(8).check, "PASS", "  its START seen after the click")
    d:Press("Cancel")
    d:Advance(11)
    eq(d:Result(10).status, "timeout", "a cancel with no CANCEL event times out")
    -- The leave and rejoin counts only what happened during its step.
    WoW.advance(1)
    while d:At() < 17 do d:Press("Skip") end
    d:Press("Next")
    eq(d:Result(17).check, "FAIL", "the rejoin check ignores a leave and a join from before its step")
    d:Press("Back")
    WoW.fire("GROUP_LEFT", 1, "Party-0-1")
    WoW.fire("GROUP_JOINED", 1, "Party-0-2")
    d:Press("Next")
    eq(d:Result(17).check, "PASS", "  and passes on a leave and a join during it")
    -- A reload skipped: its reading is passed over.
    while d:At() < 19 do d:Press("Skip") end
    d:Press("Skip")
    eq(d:Result(20).status, "skipped", "a skipped reload: its reading passed over")
    eq(d:Result(20).skippedBy, "when", "  by its when")
    -- A real reload in combat: the reading waits for this session's entry.
    eq(d:At(), 21, "the combat reload")
    -- A complete reload entry saved by the session before: never this reload's.
    WoW.fire("PLAYER_ENTERING_WORLD", false, true)
    WoW.advance(0.1)
    WoW.fire("LOADING_SCREEN_DISABLED")
    WoW.advance(1)
    WoW.combat = true
    d:Reload(function()
        WoW.frames = {}
        loadForeverProbe()
        loadPartoutProbe()
    end)
    eq(d:At(), 22, "  resumes on its reading")
    d:Advance(2)
    eq(d:At(), 22, "  which waits: no entry in this session yet (the saved one doesn't count)")
    WoW.fire("PLAYER_ENTERING_WORLD", false, false)
    WoW.advance(0.1)
    WoW.fire("LOADING_SCREEN_DISABLED")
    d:Advance(2)
    eq(d:At(), 22, "  nor an entry that isn't a reload")
    WoW.fire("PLAYER_ENTERING_WORLD", false, true)
    WoW.advance(0.1)
    WoW.fire("LOADING_SCREEN_DISABLED")
    d:Advance(1)
    eq(d:Result(22).status, "done", "  done once the entry's readings are in")
    eq(d:Result(22).check, "PASS", "  and the entry was in combat")
    WoW.combat = false
    SlashCmdList.FOREVERPROBE("steps stop")
end

-- The procedure is listed.
SlashCmdList.FOREVERPROBE("steps")
local listed = false
-- ForeverProbe: the host loaded at the reload above.
for _, l in ipairs(ForeverProbe.lines) do if l.text:find("partout raidseul", 1, true) then listed = true end end
check(listed, "the raidseul procedure is listed")

eq(#newChat(), 0, "nothing in chat")
done("test_probe_raid")
