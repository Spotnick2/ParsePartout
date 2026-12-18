-- PartoutProbe's banque and murmure procedures (Tools/PartoutProbe/Banque.lua,
-- #189, PR A): a guild bank read and its sweep over a fake bank, nothing of
-- the guild's saved but counts and fingerprints; the 40-line whisper's sends
-- and the receiver's counts. Runs locally only (ForeverProbe is private; CI
-- skips it).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

rawset(_G, "debugprofilestop", function() return os.clock() * 1000 end)
Enum.PlayerInteractionType = Enum.PlayerInteractionType or { GuildBanker = 10, Merchant = 5 }

-- The fake bank: three tabs, the second not viewable. Tab 1 holds two stacks
-- of one item and a suffixed one, a slot whose link is missing and one whose
-- count is secret; tab 3 one stack. A tab not `loaded` reads empty (the
-- client's unfilled cache). A query loads its tab 0.1 s later and fires
-- GUILDBANKBAGSLOTS_CHANGED (no tab argument), except for a tab in `silent`.
-- Forever's item string: a suffix is a bonus ID after field 13 (CORE-BANK.md 7.1).
local LINK = "|cff1eff00|Hitem:%d::::::::30:1482:::%s|h[Invented]|h|r"
local function link(id, bonus) return LINK:format(id, (bonus and bonus ~= 0) and ("1:" .. bonus .. ":1:28:2") or "") end
local BANK = {
    tabs = {
        { viewable = true, slots = { [1] = { 2589, 20 }, [2] = { 2589, 7 }, [5] = { 6266, 1, 1203 },
                                     [9] = { 4306, 3, nil, "nolink" }, [10] = { 4306, "secret" } } },
        { viewable = false, slots = { [1] = { 9999, 1 } } },
        { viewable = true, slots = { [98] = { 14047, 12 } } },
    },
    shown = 1, silent = {}, queried = {}, money = 5800000, loaded = { true, true, true },
}
GetNumGuildBankTabs = function() return #BANK.tabs end
GetCurrentGuildBankTab = function() return BANK.shown end
GetGuildBankMoney = function() return BANK.money end
GetGuildBankTabInfo = function(tab)
    local t = BANK.tabs[tab]
    return "Invented tab " .. tab, 133784, t.viewable, true, 0
end
GetGuildBankItemInfo = function(tab, slot)
    local s = BANK.tabs[tab].slots[slot]
    if not s or not BANK.loaded[tab] then return nil end
    if s[2] == "secret" then return 134400, WoW.MarkSecret(5, "count") end
    return 134400, s[2]
end
GetGuildBankItemLink = function(tab, slot)
    local s = BANK.tabs[tab].slots[slot]
    if not s or s[4] == "nolink" or not BANK.loaded[tab] then return nil end
    return link(s[1], s[3])
end
QueryGuildBankTab = function(tab)
    BANK.queried[#BANK.queried + 1] = tab
    if not BANK.silent[tab] then
        C_Timer.After(0.1, function() BANK.loaded[tab] = true; WoW.fire("GUILDBANKBAGSLOTS_CHANGED") end)
    end
end
local function unload() BANK.loaded = {} end
SetCurrentGuildBankTab = function() error("the probe must never select a tab") end

-- A table's keys and values as one text, to search what is saved.
local function dump(v, seen)
    seen = seen or {}
    if type(v) ~= "table" then return tostring(v) end
    if seen[v] then return "" end
    seen[v] = true
    local out = {}
    for k, x in pairs(v) do out[#out + 1] = tostring(k) .. "=" .. dump(x, seen) end
    return table.concat(out, ",")
end

loadAddon()
loadForeverProbe()
local P = loadPartoutProbe()
newChat()
local B = P.banque
check(B ~= nil, "Banque.lua loads with the probe (its TOC line)")

-- The item string's id and suffix.
local id, suffix = B.linkParts(link(6266, 1203))
eq(id, 6266, "linkParts: the item id")
eq(suffix, 1203, "  and the random suffix (a bonus ID)")
eq(select(2, B.linkParts(link(2589))), 0, "  none is 0")

-- A read, window closed.
local r = B.read("closed")
eq(r.where.guild, "Parse Partout", "the home guild is named")
eq(r.numTabs, 3, "three tabs")
eq(r.money, "readable", "money: only whether it reads")
eq(r.tabs[2].slots, nil, "a tab not viewable isn't read")
local t1 = r.tabs[1].slots
eq(t1.occupied, 4, "tab 1: four slots with a readable texture")
eq(t1.secrets, 1, "  one secret")
eq(t1.linkMissing, 1, "  one without a link")
eq(t1.linked, 3, "  three linked")
eq(t1.suffixed, 1, "  one with a random suffix")
eq(t1.items, 28, "  their counts summed")
eq(t1.ids, 2, "  two distinct ids")
eq(r.tabs[3].slots.occupied, 1, "tab 3's slot 98 is read (98 slots)")
local fp = t1.fingerprint
BANK.tabs[1].slots[1], BANK.tabs[1].slots[2] = BANK.tabs[1].slots[2], BANK.tabs[1].slots[1]
eq(B.read("moved").tabs[1].slots.fingerprint, fp, "the fingerprint ignores where a stack sits")
BANK.tabs[1].slots[1][2] = 21
check(B.read("changed").tabs[1].slots.fingerprint ~= fp, "  and changes with a count")
BANK.tabs[1].slots[1][2] = 7

-- Another guild is never named, nor a tab, nor an item link.
local home = WoW.guild.name
WoW.guild.name = "Invented Bank Guild"
eq(B.read("elsewhere").where.guild, "another guild", "another guild isn't named")
WoW.guild.name = home
local saved = dump(PartoutProbeDB.banque)
check(not saved:find("Invented Bank Guild", 1, true), "  nor saved")
check(not saved:find("Invented tab", 1, true), "no tab name saved")
check(not saved:find("|Hitem", 1, true) and not saved:find("Invented]", 1, true), "no item link saved")

-- The window: the interaction manager's GuildBanker only.
WoW.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.Merchant)
check(not B.M.open, "a merchant's window isn't the bank")
WoW.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.GuildBanker)
check(B.M.open, "the GuildBanker interaction opens it")
local last = PartoutProbeDB.banque.events[#PartoutProbeDB.banque.events]
eq(last.e, "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "  the event logged")
eq(last.tabs, 3, "  with the tab count")

-- A cold sweep: each viewable tab queried in turn, loaded when its own
-- contents change; the shown tab never touched.
unload()
check(B.startSweep("cold"), "a sweep starts with the bank open")
WoW.advance(5)
local S = B.sweep()
eq(S.why, "complete", "  and completes")
eq(table.concat(BANK.queried, ","), "1,3", "  querying the viewable tabs only, one at a time")
eq(S.results[1].beforeOccupied, 0, "  tab 1 read empty before its query (not loaded)")
check(S.results[1].changed and S.results[1].changed < 1, "  loaded: its contents changed after its query")
eq(S.results[1].slots.occupied, 4, "  and read then")
eq(S.results[3].slots.occupied, 1, "  tab 3 read")
eq(S.shownBefore, 1, "  the shown tab before")
eq(S.shownAfter, 1, "  and after")
eq(S.shownSettled, 1, "  and 2 s later")
check(B.sweepReport():find("cold: complete", 1, true), "the report says it completed")
check(B.sweepReport():find("1: changed at 0.10 s", 1, true), "  and when each tab changed")

-- Warm: an event that changes nothing is no answer; the tab waits to the
-- timeout and is "unchanged", never "changed".
BANK.queried = {}
B.startSweep("warm")
WoW.advance(1)
eq(B.sweep().waiting, 1, "warm: tab 1 still waited on after its event (nothing changed)")
WoW.advance(10)
S = B.sweep()
eq(S.why, "complete", "  the sweep completes")
check(S.results[1].unchanged and not S.results[1].changed, "  tab 1 unchanged, not counted as loaded")
eq(S.results[1].events, 1, "  its event counted")
check(S.results[1].nextEvent and S.results[1].nextEvent < 1, "  the time to it kept as an observation")
check(B.sweepReport():find("UNCHANGED (next event 0.10 s", 1, true), "  reported as unchanged")

-- A stray event while a silent tab is pending doesn't make it answered: an
-- unfilled cache isn't read as an empty tab that loaded.
unload()
BANK.loaded[1], BANK.silent[3], BANK.queried = true, true, {}
B.startSweep("stray")
WoW.advance(3.5)     -- tab 1 times out unchanged (loaded already), tab 3 queried
eq(B.sweep().waiting, 3, "tab 3 pending")
WoW.fire("GUILDBANKBAGSLOTS_CHANGED")
eq(B.sweep().waiting, 3, "  an event of no query leaves it pending")
WoW.advance(5)
S = B.sweep()
check(S.results[3].unchanged and not S.results[3].changed, "  it ends unchanged, never loaded")
eq(S.results[3].slots.occupied, 0, "  (it reads empty: the cache never filled)")
BANK.silent[3] = nil

-- A slow sweep's pace is its own: the next sweep keeps the normal one.
B.startSweep("slow", 1.5)
WoW.advance(15)
unload()
local t0 = GetTime()
B.startSweep("after slow")
WoW.advance(1.2)
eq(B.sweep().why, "complete", "after a slow sweep, the next one keeps the normal pace (two tabs in 1.2 s, not 3)")
check(GetTime() - t0 < 2, "  (the clock)")

-- The window closing mid-sweep ends it at once.
BANK.silent[1] = true
B.startSweep("closing")
WoW.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.GuildBanker)
eq(B.sweep().why, "window closed", "the window closing ends the sweep at once")
WoW.advance(10)
eq(B.sweep().why, "window closed", "  and it stays ended")
BANK.silent[1] = nil
check(not B.startSweep("closed"), "no sweep with the bank closed")

-- A quick close and reopen with a query pending: the old sweep ends, asks
-- nothing more and never takes the new window's events.
WoW.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.GuildBanker)
unload()
BANK.silent[1], BANK.queried = true, {}
B.startSweep("reopen", 1.5, true)
local old = B.sweep()
WoW.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.GuildBanker)
WoW.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.GuildBanker)
BANK.silent[1] = nil
BANK.loaded[1] = true
WoW.fire("GUILDBANKBAGSLOTS_CHANGED")   -- the new window's own update
WoW.advance(10)
eq(old.why, "window closed", "reopen: the old sweep ended with its window")
eq(old.results[1].changed, nil, "  the new window's update isn't its answer")
eq(table.concat(BANK.queried, ","), "1", "  and it asked for nothing after the close")
eq(old.results[1].unchanged, nil, "  its pending tab's timeout records nothing after its end")
check(B.sweepReport():find("the tester acting", 1, true), "  its report says the tester was acting")

-- Another open with no close seen in between ends the sweep too.
BANK.silent[1], BANK.queried = true, {}
B.startSweep("second open")
WoW.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.GuildBanker)
eq(B.sweep().why, "window closed", "a second open ends the first open's sweep")
BANK.silent[1] = nil

-- Each run of the procedure keeps its own results (two vaults on one account).
local _, run1 = B.newVault()
B.read("after close")
B.cost()
local _, run2 = B.newVault()
check(run2 ~= run1, "a second run gets its own id")
B.read("after close")
check(PartoutProbeDB.banque.runs[run1].reads["after close"] ~= nil, "  the first run's read is kept")
check(PartoutProbeDB.banque.runs[run1].cost ~= nil, "  and its cost")
check(PartoutProbeDB.banque.runs[run2].reads["after close"] ~= nil, "  beside the second's")

-- In combat: none.
WoW.combat = true
check(not B.startSweep("combat"), "no sweep in combat")
check(B.cost() == nil, "no cost measured in combat")
WoW.combat = false
local cost = B.cost()
eq(cost.tabs, 3, "the cost reads every tab")

-- The long whisper: 40 lines of 250 bytes, by WHISPER, on the test prefix.
WoW.addonSent = {}
check(not B.sendCTL(6), "no send without a target on this client (ChatThrottleLib)")
check(not B.sendRaw(6), "  nor through the pacer")
eq(#WoW.addonSent, 0, "  nothing sent")
SlashCmdList.FOREVERPROBE("partout cible Hugo Vertpré")
eq(PartoutProbeDB.banque.target, "Hugo Vertpré", "cible saves the target")
B.sendCTL(7)
eq(#WoW.addonSent, 40, "ChatThrottleLib: 40 lines")
local okAll = true
for _, m in ipairs(WoW.addonSent) do
    if m.prefix ~= "ParsePartoutT" or m.chatType ~= "WHISPER" or m.target ~= "Hugo Vertpré" or #m.message ~= 250 then okAll = false end
end
check(okAll, "  each 250 bytes, WHISPER to the target, on the test prefix")
check(B.sentReport("7 ctl"):find("40/40 handed over, 40 said sent", 1, true), "  each one's callback recorded")

-- (Parse Partout, loaded too, may send its own on GUILD meanwhile: only the
-- probe's whispers are counted.)
local function whispers()
    local n = 0
    for _, m in ipairs(WoW.addonSent) do if m.prefix == "ParsePartoutT" and m.chatType == "WHISPER" then n = n + 1 end end
    return n
end
WoW.addonSent = {}
B.sendRaw(7)
eq(whispers(), 1, "the raw pacer: the first line at once")
WoW.advance(0.4)
eq(whispers(), 1, "  the next not before 0.5 s")
WoW.advance(25)
eq(whispers(), 40, "  all 40 in about 20 s")
check(B.sentReport("7 raw"):find("40/40", 1, true), "  recorded")

-- The receiver counts what arrives, duplicates and order.
local function arrive(i, mode)
    WoW.fire("CHAT_MSG_ADDON", "ParsePartoutT", B.line(9, mode, i), "WHISPER", "Hugo Vertpré", "Hugo Vertpré", 0, 0, "", 0)
end
for i = 1, 40 do if i ~= 20 then arrive(i, "ctl") end end
arrive(5, "ctl")
arrive(20, "ctl")
local rr = PartoutProbeDB.banque.recu["9 ctl"]
eq(rr.got, 40, "the receiver: 40 distinct lines")
eq(rr.dup, 1, "  one duplicate")
eq(rr.outOfOrder, 2, "  two out of order (each after a higher one)")
eq(rr.short, 0, "  every line 250 bytes")
eq(rr.channel, "WHISPER", "  on WHISPER")
check(B.recuReport():find("9 ctl: 40/40 arrived", 1, true), "  reported")
check(not dump(PartoutProbeDB.banque.recu):find("Hugo", 1, true), "  the sender never saved")
WoW.fire("CHAT_MSG_ADDON", "ParsePartout", B.line(9, "raw", 1), "WHISPER", "Hugo Vertpré", "Hugo Vertpré", 0, 0, "", 0)
eq(PartoutProbeDB.banque.recu["9 raw"], nil, "the addon's own prefix isn't counted")

done("test_probe_banque")
