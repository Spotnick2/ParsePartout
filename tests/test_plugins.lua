-- The plugins, opt-in since v1.15.0 (#291): off by default, turned on from the
-- main options page's Modules panel or their own, and kept on once per account
-- for whoever visibly used one before the update. Off stays off.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")
ParsePartoutDB = nil
local PP = loadAddon()
local S, T = PP.Settings, PP.Options._test

eq(PP.RaidGate.Enabled(), false, "a fresh install: the raid helpers are off")
eq(PP.CoreLeadGate.Enabled(), false, "  the raid invites too")
eq(PP.ItemNames.Enabled(), false, "  and the item names")

-- An update: `db` as an older version saved it, read by this one.
local function update(db)
    ParsePartoutDB = setmetatable(db, nil)      -- the saved file holds no fallback to the defaults
    local out = PP._test.ensureDefaults()
    return out.raidHelpers, out.coreInvite, out
end
local function kept(db, raid, core, msg)
    local r, c = update(db)
    eq(tostring(r) .. " " .. tostring(c), tostring(raid) .. " " .. tostring(core), msg)
end
kept({}, false, false, "an update, nothing chosen: both off")
for _, key in ipairs({ "raidTools", "raidReadyReport", "raidMyBuffs", "raidLeadPanel" }) do
    kept({ [key] = true }, true, false, key .. " on: the raid helpers kept")
end
kept({ raidRepairThreshold = 75 }, true, false, "the repair threshold changed: kept")
kept({ raidRepairThreshold = 50 }, false, false, "  equal to the default: not a use")
for _, key in ipairs({ "raidToolsPos", "raidLeadPos", "raidMyBuffsPos", "raidConsoPos", "raidRealPos" }) do
    kept({ [key] = { x = 1, y = 2 } }, true, false, key .. ", a panel dragged: kept")
end
kept({ raidLeadFlasks = false }, true, false, "a finer setting unticked, its helper off: kept (Codex on #292)")
kept({ raidRepair = false, raidReal = false }, false, false, "a helper turned off isn't a use")
kept({ raidConsumables = { g1 = { on = true } } }, true, false, "a character's consumables turned on: kept")
kept({ raidConsumables = { g1 = { ticks = { x = { y = false } } } } }, true, false, "  a list of its own: kept")
kept({ raidConsumables = { g1 = { on = false } } }, false, false, "  only turned off: not a use")
local _, _, off = update({ raidConsumables = { g1 = { on = false, dungeon = true } } })
eq(off.raidHelpers, true, "  turned off, its dungeons chosen: the module kept (Codex on #292)")
eq(off.raidConsumables.g1.on, false, "  and that character's panel still off")
kept({ raidHelpers = false, raidConsumables = { g1 = { dungeon = true } } }, false, false, "  the module turned off: it stays off")
kept({ raidConsumables = {}, coreInviteTeam = {}, raidReals = {} }, false, false, "the empty tables every version made: not a use")
kept({ coreInviteTeam = { g1 = "orange" } }, false, true, "a lead's team picked: the raid invites kept")
kept({ coreInviteHoldUntil = 5 }, false, true, "invites sent: kept")
kept({ coreInviteWhisper = false }, false, true, "a setting changed: kept")
kept({ coreInviteWhisper = true, coreInviteDelay = 5 }, false, false, "  equal to the default: not a use")
kept({ raidHelpers = false, raidTools = true, coreInvite = false, coreInviteHoldUntil = 5 }, false, false,
    "turned off before the update: they stay off")

-- Once only: turned off after the update, the next login leaves it off.
local _, _, db = update({ raidTools = true, coreInviteHoldUntil = 5 })
PP.db = db
S.SetRaidHelpers(false)
S.SetCoreInvite(false)
kept(db, false, false, "turned off later, with the bar still ticked: off at the next login")
S.SetRaidHelpers(true)
S.SetCoreInvite(true)
kept(db, true, true, "  turned on: on at the next login")
S.SetRaidHelpers(false)
S.SetCoreInvite(false)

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
