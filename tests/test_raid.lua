-- The raid and dungeon helpers (#194, docs/RAID-HELPERS.md sections 3 and 4):
-- the gate (RaidGate.lua) loads ParsePartout_Raid only in an instance where a
-- feature runs, out of combat (the lockdown or UnitAffectingCombat), once,
-- never after a refusal; the plugin's contract, its framework (Enable and
-- Disable on every context change, the activation number), and the repair
-- warning (#195): its pure scan and threshold, then the alert on a raid
-- entry, waiting for combat's end. Off, nothing loads or runs.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local sounds = {}
PlaySound = function(kit, channel) sounds[#sounds + 1] = tostring(kit) .. " " .. tostring(channel) end
HEADSLOT, LEGSSLOT = "Tête", "Jambes"

-- The plugin, loaded as the client would: its TOC's files in order, in one
-- namespace. `refuse` and `raise` are the client's.
local PLUGIN, DIR = "ParsePartout_Raid", "Plugins/Raid/"
local loads, refuse, raise = 0, nil, nil
local stubLoad = C_AddOns.LoadAddOn
C_AddOns.LoadAddOn = function(name)
    if name ~= PLUGIN then return stubLoad(name) end
    loads = loads + 1
    if raise then error(raise) end
    if refuse then return false, refuse end
    local ns = {}
    for line in io.open(DIR .. PLUGIN .. ".toc"):lines() do
        line = line:gsub("%s+$", "")
        if line:match("%.lua$") and not line:match("^#") then assert(loadfile(DIR .. line))(PLUGIN, ns) end
    end
    ParsePartout._raidNs = ns
    return true, nil
end

local function enter(kind, id)
    WoW.inInstance = kind
    WoW.instanceID = id
    WoW.fire("PLAYER_ENTERING_WORLD", false, false)
end
local function regen()
    WoW.combat, WoW.unitCombat = false, nil
    WoW.fire("PLAYER_REGEN_ENABLED")
end
local function worn(cur) WoW.durability = { [1] = { 100, 100 }, [7] = { cur, 100 } } end

-- ===================== The repair core, pure =====================
do
    local ns = { ok = true }
    assert(loadfile(DIR .. "Repair.lua"))(PLUGIN, ns)
    local R = ns.Repair
    -- Secret numbers: a secret keeps its type, so only the check rejects it.
    local function isSecret(v) return v == 1.5 or v == 1000.5 end
    local function reader(t) return function(slot) local d = t[slot]; if d then return d[1], d[2] end end end
    eq(R.Scan(reader({}), isSecret), nil, "core: nothing equipped, nothing readable: no scan")
    eq(R.Warns(nil, 50), false, "  and no warning")
    local s = R.Scan(reader({ [1] = { 80, 100 }, [5] = { 30, 60 }, [7] = { 45, 90 } }), isSecret)
    eq(s.slot, 5, "core: the lowest item, the lowest slot on a tie")
    eq(s.fraction, 0.5, "  its fraction")
    eq(s.readable, 3, "  three readable")
    s = R.Scan(reader({ [1] = { 1.5, 100 }, [2] = { 10, 1000.5 }, [3] = { 0, 0 }, [4] = { 70, 100 } }), isSecret)
    eq(s.slot, 4, "core: a secret value or a zero maximum is skipped, never broken")
    eq(s.readable, 1, "  one readable")
    s = R.Scan(reader({ [1] = { 1.5, 100 }, [2] = { 0, 50 } }), isSecret)
    eq(s.slot, 2, "core: a secret slot beside a broken one: the broken one")
    eq(s.readable, 1, "  the secret one not counted")
    s = R.Scan(reader({ [9] = { 0, 50 }, [4] = { 70, 100 } }), isSecret)
    eq(s.slot, 9, "core: a broken item is 0%")
    eq(R.Percent(s), 0, "  shown 0")
    s = R.Scan(function(slot) if slot == 2 then error("boom") end; if slot == 3 then return 60, 100 end end, isSecret)
    eq(s.slot, 3, "core: a read that raises is skipped")
    eq(R.Warns({ fraction = 0.5 }, 50), false, "core: exactly at the threshold: no warning")
    eq(R.Warns({ fraction = 0.496 }, 50), true, "  just below: a warning")
    eq(R.Percent({ fraction = 0.496 }), 49, "  shown 49, never the threshold")
    eq(R.Warns({ fraction = 0.74 }, 75), true, "  below 75")
    eq(R.Warns({ fraction = 0.74 }, 25), false, "  not below 25")
    eq(R.Threshold(25), 25, "core: 25 is a threshold")
    eq(R.Threshold(40), 50, "  40 isn't: the default")
    eq(R.Threshold(nil), 50, "  none: the default")
end

-- ===================== Outside: nothing loads =====================
WoW.inInstance = false
local PP = loadAddon()
local Gate = PP.RaidGate
eq(loads, 0, "outside: the plugin isn't loaded")
eq(Gate.Runs("real", "party"), true, "the Real reminder, on by default, runs in dungeons (#201)")
eq(Gate.Runs("real", "raid"), false, "  never in raids")
PP.Settings.SetRaidReal(false)      -- off for the rest: this file is the gate and the repair warning
eq(Gate.Status(), "idle", "  idle")
check(PP.L("RAID_STATE_IDLE") == Gate.StateText(), "  /pp erreurs says so")
enter("party", 389)
eq(loads, 0, "a dungeon: the repair warning runs only in raids, nothing loads")
eq(Gate.Runs("repair", "party"), false, "  Runs says no")
eq(Gate.Runs("repair", "raid"), true, "  and yes in a raid")
eq(Gate.Runs("ready", "raid"), false, "  an unknown feature never runs")

-- ===================== Off: inert =====================
PP.Settings.SetRaidHelpers(false)
enter("raid", 409)
eq(loads, 0, "the module off: a raid loads nothing")
eq(Gate.StateText(), PP.L("RAID_STATE_OFF"), "  /pp erreurs says off")
eq(Gate.Runs("repair", "raid"), false, "  nothing runs")
eq(rawget(ParsePartoutDB, "raidHelpers"), false, "  saved off")
enter("none", nil)
PP.Settings.SetRaidHelpers(true)
eq(rawget(ParsePartoutDB, "raidHelpers"), nil, "  back on: the default, not saved")
PP.Settings.SetRaidRepair(false)
enter("raid", 409)
eq(loads, 0, "the repair warning off, the only feature: a raid loads nothing")

-- ===================== Combat at the entry: waits =====================
-- After a /reload in combat the lockdown reads false at the world entry while
-- UnitAffectingCombat is true (run #816): either one waits.
worn(40)
WoW.combat, WoW.unitCombat = false, true
PP.Settings.SetRaidRepair(true)
eq(loads, 0, "turned on inside a raid, UnitAffectingCombat alone: not loaded")
eq(Gate.Status(), "waiting", "  waiting for the end of combat")
eq(Gate.StateText(), PP.L("RAID_STATE_WAITING"), "  /pp erreurs says so")
enter("none", nil)
eq(Gate.Status(), "idle", "left before the end of combat: no longer waiting")
regen()
eq(loads, 0, "  so the end of combat loads nothing")
WoW.combat, WoW.unitCombat = true, false
enter("raid", 409)
eq(Gate.Status(), "waiting", "the lockdown alone at a raid entry: waiting")
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
eq(loads, 0, "  another entry still in combat: still nothing")
regen()
eq(loads, 1, "the end of combat: loaded, once")
eq(Gate.Status(), "loaded", "  loaded")
check(PP.Raid ~= nil, "  PP.Raid installed")

-- ===================== The repair warning =====================
local Live = PP._raidNs.RepairLive
local frame, text = Live._test.frame()
check(frame and frame:IsShown(), "loaded in a raid at 40%: the large line shows")
eq(text:GetText(), PP.L("RAID_REPAIR_BIG", 40), "  its text")
check(frame:GetParent() ~= rawget(_G, "RaidWarningFrame"), "  our own frame")
eq(sounds[#sounds], "8959 Master", "  the raid warning's sound")
local chat = newChat()
local function has(lines, plain)
    for _, l in ipairs(lines) do if l:find(plain, 1, true) then return true end end
    return false
end
check(has(chat, PP.L("RAID_REPAIR_CHAT", 40, "Jambes")), "  a chat line naming the slot (no link)")
WoW.advance(Live.SHOW_SECONDS + 1)
check(not frame:IsShown(), "  the large line goes after its seconds")

local n = #sounds
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
eq(#sounds, n, "another world entry in the same raid: no second alert")
WoW.equipLinks = { [7] = "|cffa335ee|Hitem:19437::::::::60:::::|h[Jambières inventées]|h|r" }
enter("raid", 249)
eq(#sounds, n + 1, "raid A to raid B, no outside seen: a new entry, a new alert")
check(has(newChat(), "[Jambières inventées]"), "  the chat line names the item's link")
check(frame:IsShown(), "  shown")
enter("none", nil)
check(not frame:IsShown(), "leaving: the feature off, the line hidden")
eq(#PP.Raid.Active(), 0, "  nothing active")
eq(Gate.StateText(), PP.L("RAID_STATE_INERT"), "  /pp erreurs: loaded, nothing active")

-- The threshold: strictly below, 25/50/75.
worn(60)
enter("raid", 409)
eq(#sounds, n + 1, "60% at 50: no alert")
eq(Gate.StateText(), PP.L("RAID_STATE_ACTIVE", PP.L("RAID_FEATURE_repair")), "  /pp erreurs: active, the repair warning")
eq(PP.Settings.SetRaidRepairThreshold(40), false, "40 isn't a threshold")
eq(PP.db.raidRepairThreshold, 50, "  still 50")
eq(PP.Settings.SetRaidRepairThreshold(75), true, "75 is")
eq(rawget(ParsePartoutDB, "raidRepairThreshold"), 75, "  saved")
enter("none", nil)
enter("raid", 409)
eq(#sounds, n + 2, "60% at 75: an alert")
PP.Settings.SetRaidRepairThreshold(50)
eq(rawget(ParsePartoutDB, "raidRepairThreshold"), nil, "50, the default: not saved")

-- A raid entered in combat: the alert waits for its end; leaving first, or
-- the switch turned off, cancels it; raid A then B in one fight: one alert.
worn(40)
enter("none", nil)
WoW.combat = true
enter("raid", 409)
eq(#sounds, n + 2, "a raid entered in combat: no alert yet")
regen()
eq(#sounds, n + 3, "  the end of combat: the alert")
enter("none", nil)
WoW.combat = true
enter("raid", 409)
enter("none", nil)
regen()
eq(#sounds, n + 3, "left before the end of combat: no alert")
WoW.combat = true
enter("raid", 409)
enter("raid", 249)
regen()
eq(#sounds, n + 4, "raid A then B in one fight: one alert")
enter("none", nil)
WoW.combat = true
enter("raid", 409)
PP.Settings.SetRaidRepair(false)
regen()
eq(#sounds, n + 4, "turned off before the end of combat: no alert")
PP.Settings.SetRaidRepair(true)
eq(#sounds, n + 5, "turned back on inside, out of combat: an entry, an alert")
WoW.combat = true
PP.Settings.SetRaidRepair(false)
PP.Settings.SetRaidRepair(true)
eq(#sounds, n + 5, "off and on again in combat: waiting")
regen()
eq(#sounds, n + 6, "  the end of combat: one alert")
n = n + 1
check(frame:IsShown(), "  shown")
PP.Settings.SetRaidHelpers(false)
check(not frame:IsShown(), "the module off: the line hidden at once")
eq(#PP.Raid.Active(), 0, "  nothing active")
PP.Settings.SetRaidHelpers(true)
eq(#sounds, n + 6, "  back on inside: an entry again")
eq(loads, 1, "all along: loaded once")

-- The activation number: what a feature started before an off, a leave or
-- a new entry is no longer current.
local ns = PP._raidNs
local act = ns.Activation("repair")
check(ns.Current("repair", act), "the activation: current while on")
enter("raid", 249)
check(not ns.Current("repair", act), "  a new entry: no longer current")
act = ns.Activation("repair")
enter("none", nil)
check(not ns.Current("repair", act), "  a leave: no longer current")
eq(ns.Current("repair", ns.Activation("repair")), false, "  off: nothing is current")
enter("raid", 409)
n = #sounds

-- A feature whose Enable raises is recorded, the others go on.
table.insert(Gate.FEATURES, { key = "boom", setting = "raidBoom", where = { raid = true } })
ns.Feature({ key = "boom", Enable = function() error("kaboom") end, Disable = function() end })
enter("raid", 250)
check(tostring(PP.failures["raid boom"]):find("kaboom", 1, true), "a feature that raises: recorded")
eq(#sounds, n + 1, "  the repair warning still ran")
table.remove(Gate.FEATURES)

-- /pp erreurs has the line.
newChat()
SlashCmdList.PARSEPARTOUT("erreurs")
check(has(newChat(), PP.L("RAID_STATE", PP.L("RAID_STATE_ACTIVE", PP.L("RAID_FEATURE_repair")))), "/pp erreurs: the raid helpers' line")

-- The Options page: the switch first, the repair warning under it, greyed
-- with the module off; the threshold's choices greyed with either off.
local page
for _, p in ipairs(PP.Options._test.pages) do if p.key == "OPTIONS_RAID" then page = p end end
check(page ~= nil, "the Options page « Raid et donjons »")
page.frame:Show()
local T = PP.Options._test
check(T.raidHelpers:GetParent() == page.frame and T.raidRepair:GetParent() == page.frame, "  its two switches")
eq(#T.raidThreshold, 3, "  three thresholds")
PP.Settings.SetRaidHelpers(false)
check(not T.raidRepair:IsEnabled(), "  module off: the repair switch greyed")
check(not T.raidThreshold[1]:IsEnabled(), "  and the thresholds")
PP.Settings.SetRaidHelpers(true)
check(T.raidRepair:IsEnabled() and T.raidThreshold[1]:IsEnabled(), "  on: live")
PP.Settings.SetRaidRepair(false)
check(not T.raidThreshold[2]:IsEnabled(), "  repair off: the thresholds greyed")
PP.Settings.SetRaidRepair(true)
T.raidThreshold[3]._scripts.OnClick(T.raidThreshold[3])
eq(PP.db.raidRepairThreshold, 75, "  a click picks 75")
check(T.raidThreshold[3]:GetChecked() and not T.raidThreshold[2]:GetChecked(), "  and checks it alone")
PP.Settings.SetRaidRepairThreshold(50)
page.frame:Hide()

-- ===================== Refusals, recorded once =====================
enter("none", nil)
Gate._test.reset()
refuse = "DISABLED"
enter("raid", 409)
eq(loads, 2, "a refused load: tried")
eq(Gate.Status(), "refused", "  refused")
eq(PP.failures["raid"], "DISABLED", "  the client's reason recorded")
check(Gate.StateText():find("DISABLED", 1, true), "  /pp erreurs says why")
enter("raid", 249)
PP.Settings.SetRaidRepair(true)
eq(loads, 2, "  never tried again this session")
refuse = nil
Gate._test.reset()
raise = "boom"
enter("raid", 409)
eq(loads, 3, "a load that raises: tried")
eq(Gate.Status(), "refused", "  refused")
enter("raid", 249)
eq(loads, 3, "  never tried again")
raise = nil

-- ===================== The contract =====================
Gate._test.reset()
PP.Raid = nil
PP.PLUGIN_API = PP.PLUGIN_API + 1
enter("raid", 409)
eq(loads, 4, "another PLUGIN_API: loaded")
eq(PP.Raid, nil, "  but it installs nothing")
check(PP.failures["raid api"] ~= nil, "  recorded")
eq(Gate.StateText(), PP.L("RAID_STATE_MISMATCH"), "  /pp erreurs says so")
PP.PLUGIN_API = PP.PLUGIN_API - 1

done("test_raid")
