-- The plugins, opt-in since v1.15.0 (#291): off by default, turned on from the
-- main options page's Modules panel or their own. The update turns them off for
-- everyone, what is under each switch kept.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")
ParsePartoutDB = nil
local PP = loadAddon()
local S, T = PP.Settings, PP.Options._test

eq(PP.RaidGate.Enabled(), false, "a fresh install: the raid helpers are off")
eq(PP.CoreLeadGate.Enabled(), false, "  the raid invites too")
eq(PP.ItemNames.Enabled(), false, "  and the item names")

-- An update: `db` as an older version saved it, read by this one.
local function read(db)
    ParsePartoutDB = setmetatable(db, nil)      -- the saved file holds no fallback to the defaults
    PP.db = PP._test.ensureDefaults()
    return tostring(PP.RaidGate.Enabled()) .. " " .. tostring(PP.CoreLeadGate.Enabled())
end
local db = { raidTools = true, raidRepairThreshold = 75, raidToolsPos = { x = 1, y = 2 },
    raidConsumables = { g1 = { on = true, dungeon = true } },
    coreInviteTeam = { g1 = "orange" }, coreInviteHoldUntil = 5, coreInviteWhisper = false }
eq(read(db), "false false", "an update: both off, even for who used them")
check(PP.db.raidTools == true and PP.db.raidRepairThreshold == 75 and PP.db.raidToolsPos.x == 1
    and PP.db.raidConsumables.g1.dungeon == true, "  the raid helpers' own settings kept")
check(PP.db.coreInviteTeam.g1 == "orange" and PP.db.coreInviteWhisper == false, "  the raid invites' too")
-- A Real waiting as the update turns the helpers off: nobody would see it
-- looted, so it is forgotten; what was taken today stays (Codex on #295).
local function reals() return { g1 = { done = { omokk = 5 }, pending = { { key = "gizrul", server = 1 } } } } end
read({ raidReals = reals() })
eq(PP.db.raidReals.g1.pending, nil, "a Real waiting: forgotten with the helpers off")
eq(PP.db.raidReals.g1.done.omokk, 5, "  the one taken today kept")
read({ raidHelpers = true, raidReals = reals() })
eq(#PP.db.raidReals.g1.pending, 1, "  with them on, it still waits after a /reload")
eq(read({ raidHelpers = false, coreInvite = false }), "false false", "turned off before the update: off")
S.SetRaidHelpers(true)
S.SetCoreInvite(true)
eq(read(PP.db), "true true", "turned on: still on at the next login")
S.SetRaidHelpers(false)
S.SetCoreInvite(false)
eq(read(PP.db), "false false", "  turned off: off")

-- The Modules panel: the same settings as the modules' own pages.
local pages = {}
for _, p in ipairs(T.pages) do pages[p.key or "main"] = p.frame end
pages.main:Show()
for name, own in pairs({ moduleRaidHelpers = "raidHelpers", moduleCoreInvite = "coreInvite", moduleItemNames = "itemNames" }) do
    local box = T[name]
    PP.Options.Refresh()
    check(not box:GetChecked(), name .. ": unticked by default")
    box:SetChecked(true)
    box:GetScript("OnClick")(box)
    eq(PP.db[own], true, "  a click turns the module on")
    check(T[own]:GetChecked(), "  and its own page follows")
    box:SetChecked(false)
    box:GetScript("OnClick")(box)
    eq(PP.db[own], false, "  another, off")
end

-- The two pages that depend on the raid helpers say why they're greyed out.
for _, name in ipairs({ "raidTools", "raidConsumables" }) do
    S.SetRaidHelpers(false)
    check(T[name].note:GetText():find(PP.L("OPTIONS_MODULE_RAID_OFF"), 1, true), name .. ": says the module is off")
    S.SetRaidHelpers(true)
    check(not T[name].note:GetText():find(PP.L("OPTIONS_MODULE_RAID_OFF"), 1, true), "  and nothing once it's on")
end

done("test_plugins")
