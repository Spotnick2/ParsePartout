-- The Tarnished Undermine Real reminder (#201, docs/RAID-HELPERS.md section
-- 11): the boss list, what makes a boss wait and what ends it, then on the
-- client the glowing icon (from the fight's end until the Real is looted), the
-- chat line and the sound, GlassPearls beside it, leaving, a /reload, the
-- demo. Off, nothing loads or listens.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PLUGIN, DIR = "ParsePartout_Raid", "Plugins/Raid/"
local SECRET = 77777
local function guid(npc, n) return "Creature-0-1-229-1-" .. npc .. "-00000000" .. (n or "AA") end
local REAL = 3469

-- ===================== The core =====================
local ns = { ok = true }
assert(loadfile(DIR .. "RealData.lua"))(PLUGIN, ns)
assert(loadfile(DIR .. "Real.lua"))(PLUGIN, ns)
local Real, D = ns.Real, ns.RealData

-- What the client showed on 2026-12-22, in GlassPearls' list since its #220.
eq(D.npc[10812], "balnazzar", "Balnazzar's corpse keeps Dathrohan's id")
eq(D.npc[10813], "balnazzar", "  or his own")
eq(D.shared.balnazzar, nil, "  one corpse all the same: read without a Real, he's done waiting")
for id, npc in pairs({ [3503] = 261974, [3597] = 262297, [3505] = 262081, [3600] = 272561 }) do
    check(D.encounter[id] ~= nil and D.encounter[id] == D.npc[npc] and D.map[D.encounter[id]] == 3001, "the Shaper's Terrace: " .. id)
end

do  -- the list holds together
    local bosses = 0
    for key, map in pairs(D.map) do
        bosses = bosses + 1
        check(D.dungeon[map], key .. ": its dungeon is listed")
    end
    check(bosses > 60, "the list: more than sixty bosses")
    for id, key in pairs(D.encounter) do check(D.map[key], "encounter " .. id .. " is a boss of the list") end
    for id, key in pairs(D.npc) do check(D.map[key], "npc " .. id .. " too") end
end

local w       -- the invented world
local function world()
    w = { t = 100, server = 5000, left = 3600, qty = 5, max = 0, level = 60, timers = {}, store = { done = {}, pending = {} },
        loot = {}, changes = 0 }
    w.core = Real.New({
        data = D, isSecret = function(v) return v == SECRET end,
        now = function() return w.t end, server = function() return w.server end,
        resetIn = function() return w.left end, currency = function() return w.qty, w.max end,
        level = function() return w.level end,
        after = function(s, fn) w.timers[#w.timers + 1] = { at = w.t + s, fn = fn } end,
        store = function() return w.store end, changed = function() w.changes = w.changes + 1 end,
        loot = {
            count = function() return #w.loot end,
            type = function(i) return w.loot[i].kind end,
            info = function(i) return 1, "x", 1, w.loot[i].currency end,
            sources = function(i) return unpack(w.loot[i].from or {}) end,
        },
    })
    w.core.Enter(229)
    return w.core
end
local function pass(s)
    w.t, w.server = w.t + s, w.server + s
    local due = w.timers
    w.timers = {}
    for _, t in ipairs(due) do if t.at <= w.t then t.fn() else w.timers[#w.timers + 1] = t end end
end
local function waits(c)
    local keys = {}
    for _, e in ipairs(c.Waiting()) do keys[#keys + 1] = e.key end
    return table.concat(keys, " ")
end
local function real(npc, n) return { kind = 3, currency = REAL, from = { guid(npc, n), 1 } } end
local function item(npc, n) return { kind = 1, from = { guid(npc, n), 1 } } end
-- The Real taken as measured: the gain, then its row cleared twice.
local function take(c, slot)
    c.Gain(REAL, w.qty + 1, 1)
    w.loot[slot] = { kind = 0 }
    c.Cleared(slot); c.Cleared(slot)
end

do  -- a kill
    local c = world()
    c.Kill(267, "Omokk", 1)
    eq(waits(c), "omokk", "a listed boss killed: it waits")
    eq(c.Waiting()[1].name, "Omokk", "  with the client's name")
    c.Kill(267, "Omokk", 1)
    eq(waits(c), "omokk", "  once")
    c.Kill(269, "Voone", 0)
    eq(waits(c), "omokk", "a wipe: nothing")
    c.Kill(232, "Incendius", 1)
    eq(waits(c), "omokk", "another dungeon's boss: nothing")
    c.Kill(272, "Zigris", 1)
    eq(waits(c), "omokk", "a boss with no Real: nothing")
    c.Kill(SECRET, "x", 1)
    c.Kill(268, "x", SECRET)
    eq(waits(c), "omokk", "a secret id or result: nothing")
    c.Kill(268, SECRET, 1)
    eq(waits(c), "omokk voshgajin", "a secret name: it waits")
    eq(c.Waiting()[2].name, nil, "  unnamed")
end
do
    local c = world()
    w.level = 51
    c.Kill(267, "Omokk", 1)
    eq(waits(c), "", "level 51: nothing")
    w.level = 52
    c.Kill(267, "Omokk", 1)
    eq(waits(c), "omokk", "level 52: it waits")
    w.max, w.qty = 10, 10
    eq(waits(c), "", "at the currency's cap: nothing waits")
    c.Kill(269, "Voone", 1)
    w.qty = 3
    eq(waits(c), "", "  nor starts to")
    c.Enter(389)
    c.Kill(267, "Omokk", 1)
    eq(waits(c), "", "a dungeon that isn't listed: nothing")
end

do  -- looted
    local c = world()
    c.Kill(267, "Omokk", 1); c.Kill(269, "Voone", 1)
    w.loot = { item(9237), real(9237) }
    c.Loot(); c.Loot()
    eq(waits(c), "omokk voone", "the corpse open: still waiting")
    take(c, 2)
    eq(waits(c), "omokk", "the Real taken: its boss alone no longer waits")
    check(c.Done("voone") and not c.Done("omokk"), "  done today")
    eq(w.store.done.voone, w.server + 3600, "  until the reset")
    pass(5)
    eq(waits(c), "omokk", "  and the gain is spent: the other still waits")
    c.Gain(REAL, 7, 1)
    pass(2)
    eq(waits(c), "", "  the row cleared twice counted once: it doesn't claim the next gain")
    c.Kill(267, "Omokk", 1)
    pass(61)
    c.Kill(269, "Voone", 1)
    eq(waits(c), "omokk", "killed again the same day: nothing")
    pass(3600)
    c.Kill(269, "Voone", 1)
    eq(waits(c), "omokk voone", "after the reset: it waits again")
end
do  -- the row cleared before the gain, and after the window closed
    local c = world()
    c.Kill(267, "Omokk", 1); c.Kill(269, "Voone", 1)
    w.loot = { real(9196) }
    c.Loot(); c.Closed(); c.Closed()
    c.Cleared(1)
    eq(waits(c), "omokk voone", "a row cleared, no gain yet: still waiting")
    c.Gain(REAL, 6, 1)
    eq(waits(c), "voone", "  the gain: taken")
end
do  -- looted before the kill event
    local c = world()
    w.left = nil
    w.loot = { real(9196) }
    c.Loot(); take(c, 1)
    c.Kill(267, "Omokk", 1)
    eq(waits(c), "", "a Real taken just before the kill event: nothing waits, even with no reset time")
    pass(61)
    c.Kill(267, "Omokk", 1)
    eq(waits(c), "omokk", "  a minute later it may")
end
do  -- the corpse read whole, no Real
    local c = world()
    c.Kill(267, "Omokk", 1); c.Kill(269, "Voone", 1)
    w.loot = { item(9196) }
    c.Loot()
    eq(waits(c), "voone", "its corpse open without a Real: no longer waiting")
    eq(c.Done("omokk"), false, "  not marked done")
    w.loot = { { kind = 0 }, item(9237) }
    c.Closed(); c.Loot()
    eq(waits(c), "voone", "a row taken before we looked: unsure, it waits")
    w.loot = { { kind = SECRET }, item(9237) }
    c.Closed(); c.Loot()
    eq(waits(c), "voone", "a secret row: it waits")
    w.loot = { { kind = 3, currency = SECRET, from = { guid(9237), 1 } } }
    c.Closed(); c.Loot()
    eq(waits(c), "voone", "a currency that can't be read: it waits")
end
do  -- two corpses, one Real
    local c = world()
    c.Enter(109)
    c.Kill(486, "Dreamscythe", 1)
    w.loot = { item(5720) }
    c.Loot()
    eq(waits(c), "dreamscythe", "a pair of bosses, one corpse without a Real: the other may hold it")
end
do  -- another corpse with no close between
    local c = world()
    c.Kill(267, "Omokk", 1); c.Kill(269, "Voone", 1)
    w.loot = { real(9196) }
    c.Loot()
    w.loot = { item(9237) }
    c.Loot()
    eq(waits(c), "omokk", "another corpse without a close: read on its own")
end
do  -- a gain no row explains
    local c = world()
    c.Kill(267, "Omokk", 1)
    c.Gain(REAL, 6, 1)
    eq(waits(c), "omokk", "a gain, no row seen: not yet")
    pass(2)
    eq(waits(c), "", "  2 s later, the only boss waiting: taken by a quicker addon")
    eq(c.Done("omokk"), false, "  not marked done")
    c.Kill(267, "Omokk", 1); c.Kill(269, "Voone", 1)
    c.Gain(REAL, 7, 1)
    pass(2)
    eq(waits(c), "omokk voone", "two waiting: it can't say which, both stay")
    c.Dismiss()
    eq(waits(c), "", "hidden by the player: none")
    eq(#w.store.pending, 0, "  nor saved")
end
do  -- gains that aren't a Real's
    local c = world()
    c.Kill(267, "Omokk", 1)
    c.Gain(1, 6, 1); c.Gain(REAL, 6, -1); c.Gain(REAL, 6, SECRET); c.Gain(SECRET, 6, 1)
    pass(3)
    eq(waits(c), "omokk", "another currency, a loss, a secret: it waits")
    w.loot = { real(16080) }
    c.Loot(); take(c, 1)
    pass(3)
    eq(waits(c), "omokk", "an unlisted boss's Real: it waits")
end

do  -- said once, WAIT s after the kill
    local c = world()
    c.Kill(267, "Omokk", 1)
    pass(7)
    eq(#c.Tell(), 0, "7 s after the kill: not said yet")
    pass(1)
    eq(#c.Tell(), 1, "8 s: said")
    eq(#c.Tell(), 0, "  once")
    c.Enter(229)
    eq(#c.Tell(), 0, "  not again after a /reload")
end
do  -- a /reload, a ghost, leaving
    local c = world()
    c.Kill(267, "Omokk", 1)
    pass(8); c.Tell()
    c.Kill(269, "Voone", 1)
    c.Enter(229)
    eq(waits(c), "omokk voone", "a /reload: they still wait")
    eq(#c.Tell(), 1, "  only the one never said is")
    c.Leave(true)
    eq(waits(c), "", "a ghost outside: nothing")
    pass(60)
    c.Enter(229)
    eq(waits(c), "omokk voone", "  back in: they wait")
    c.Leave(true); c.Enter(230)
    eq(waits(c), "", "into another dungeon: they don't")
    c.Enter(229)
    eq(waits(c), "", "  nor on coming back")
    c.Kill(267, "Omokk", 1)
    c.Leave(false); c.Enter(229)
    eq(waits(c), "", "left for good: nothing on coming back")
    c.Kill(267, "Omokk", 1)
    c.Leave(true); pass(1800); c.Enter(229)
    eq(waits(c), "", "half an hour later: nothing")
    w.store.pending = { "x", { server = w.server }, { key = "nobody", server = w.server } }
    w.store.done = { omokk = "x", nobody = w.server + 5, voone = w.server + 5, voshgajin = w.server - 1 }
    c.Enter(229)
    eq(waits(c), "", "a broken save: nothing")
    check(w.store.done.voone and not w.store.done.omokk and not w.store.done.nobody and not w.store.done.voshgajin,
        "  only the sound stamp is kept")
end

-- ===================== The client =====================
local sounds, loads = {}, 0
PlaySound = function(kit) sounds[#sounds + 1] = kit end
local currency = { name = "Réal de Terremine terni", iconFileID = 133799, quantity = 5, maxQuantity = 0 }
C_CurrencyInfo.GetCurrencyInfo = function(id) if id == REAL then return currency end end
C_DateAndTime = { GetSecondsUntilDailyReset = function() return 3600 end }
local loot = {}
GetNumLootItems = function() return #loot end
GetLootSlotType = function(i) return loot[i].kind end
GetLootSlotInfo = function(i) return 1, "x", 1, loot[i].currency end
GetLootSourceInfo = function(i) return unpack(loot[i].from or {}) end
local ghost = false
UnitIsDeadOrGhost = function() return ghost end
local plays = 0
local withGlow = true
WoW.templates.ActionButtonSpellAlertTemplate = function(f)
    if not withGlow then return end
    f.ProcStartFlipbook = WoW.newWidget("Texture", f)
    f.ProcLoop = { Play = function(a) a.on = true; plays = plays + 1 end, Stop = function(a) a.on = false end }
end

local stubLoad = C_AddOns.LoadAddOn
local plugin
C_AddOns.LoadAddOn = function(name)
    if name ~= PLUGIN then return stubLoad(name) end
    loads = loads + 1
    plugin = {}
    for line in io.open(DIR .. PLUGIN .. ".toc"):lines() do
        line = line:gsub("%s+$", "")
        if line:match("%.lua$") and not line:match("^#") then assert(loadfile(DIR .. line))(PLUGIN, plugin) end
    end
    return true
end
local function enter(kind, id)
    WoW.inInstance, WoW.instanceID = kind, id
    WoW.fire("PLAYER_ENTERING_WORLD", false, false)
end
local function fight() WoW.combat = true; WoW.fire("PLAYER_REGEN_DISABLED") end
local function peace() WoW.combat = false; WoW.fire("PLAYER_REGEN_ENABLED") end

WoW.inInstance, WoW.level = false, 60
local PP = loadAddon({ plugins = true })
eq(PP.db.raidReal, true, "on by default")
PP.Settings.SetRaidReal(false)
eq(rawget(ParsePartoutDB, "raidReal"), false, "  turned off: saved")
enter("party", 229)
eq(loads, 0, "off: a dungeon loads nothing")
PP.Settings.SetRaidReal(true)
eq(loads, 1, "turned on inside: loaded")
eq(rawget(ParsePartoutDB, "raidReal"), nil, "  the default again: nothing saved")
local Live = plugin.RealLive
-- Whether a line since the last hush() holds this text, plain.
local mark = 0
local function hush() mark = #WoW.chat end
local function said(text)
    for i = mark + 1, #WoW.chat do if WoW.chat[i]:find(text, 1, true) then return true end end
    return false
end
local function icon() return Live._test.frame() end
local function up() return icon() ~= nil and icon():IsShown() end
local function listens() return Live._test.events:IsEventRegistered("ENCOUNTER_END") end
check(listens() and not up(), "a listed dungeon: listening, nothing shown")

ParsePartoutDB.raidRealPos = { x = 70, y = 640 }
fight()
WoW.fire("ENCOUNTER_END", 267, "Généralissime Omokk", 1, 5, 1)
check(not up(), "the boss dead, the fight not over: nothing yet")
hush()
peace()
check(up(), "the fight over: the icon shows")
do
    local p = { icon():GetPoint() }
    eq(p[1] .. " " .. p[4] .. " " .. p[5], "TOPLEFT 70 640", "  at its saved place")
end
eq(icon().title:GetText(), PP.L("RAID_REAL_BIG", "Réal de Terremine terni"), "  the message, the client's name for it")
eq(icon().where:GetText(), PP.L("RAID_REAL_WHERE", "Généralissime Omokk"), "  the boss")
eq(icon().icon:GetTexture(), 133799, "  the currency's icon")
check(icon().glow:IsShown() and icon().glow.ProcLoop.on, "  glowing")
eq(#sounds, 0, "  no sound yet: time to loot")
WoW.advance(9)
eq(sounds[1], 8959, "still there 8 s after the kill: the sound")
check(said(PP.L("RAID_REAL_CHAT", "Réal de Terremine terni", "Généralissime Omokk")), "  and the chat line")
fight()
check(not up() and not icon().glow.ProcLoop.on, "the next fight: the icon leaves")
peace()
check(up() and icon().glow.ProcLoop.on, "  and comes back after it")
eq(#sounds, 1, "  said once")
local played = plays
Live.Draw()
eq(plays, played, "  a redraw doesn't start the glow again")

loot = { { kind = 3, currency = REAL, from = { guid(9196), 1 } } }
WoW.fire("LOOT_READY"); WoW.fire("LOOT_OPENED")
check(up(), "the corpse open: still there")
WoW.fire("CURRENCY_DISPLAY_UPDATE", REAL, 6, 1)
loot[1] = { kind = 0 }
WoW.fire("LOOT_SLOT_CLEARED", 1); WoW.fire("LOOT_SLOT_CLEARED", 1); WoW.fire("LOOT_CLOSED")
check(not up(), "looted: gone")
local ME = next(ParsePartoutDB.raidReals)
check(ParsePartoutDB.raidReals[ME].done.omokk ~= nil, "  done today, saved for this character")

-- A right click, the tooltip.
WoW.fire("ENCOUNTER_END", 269, "Voone", 1, 5, 1)
check(up(), "a boss dead with the player out of combat: at once")
icon()._scripts.OnEnter(icon())
eq(GameTooltip._lines[#GameTooltip._lines - 1], PP.L("RAID_REAL_HIDE"), "its tooltip says how to hide it")
eq(GameTooltip._lines[#GameTooltip._lines], PP.L("RAID_REAL_MOVE"), "  and to move it")
icon()._scripts.OnMouseUp(icon(), "LeftButton")
check(up(), "a left click: nothing")
do      -- the lines count in what stays on the screen
    local f, got = icon(), nil
    f.title.GetStringWidth, f.where.GetStringWidth = function() return 400 end, function() return 300 end
    f.title.GetStringHeight, f.where.GetStringHeight = function() return 20 end, function() return 15 end
    f.SetClampRectInsets = function(_, l, r, t, b) got = l .. " " .. r .. " " .. t .. " " .. b end
    Live.Draw()
    eq(got, "-116 116 0 -53", "the clamped rectangle: as wide as the longer line, down to the second")
    f.where.GetStringWidth = function() return 500 end
    Live.Draw()
    eq(got, "-166 166 0 -53", "  a longer boss line: wider")
    f.title.GetStringWidth, f.where.GetStringWidth = function() return 90 end, function() return 80 end
    Live.Draw()
    check(got:find("^%-?0 0 0 %-53$") ~= nil, "  both shorter than the icon: its own width, " .. got)
    f.SetClampRectInsets = nil
end
do      -- Alt and a left drag
    local f, alt, was = icon(), false, rawget(_G, "IsAltKeyDown")
    local starts, stops = 0, 0
    f.StartMoving = function() starts = starts + 1 end
    f.StopMovingOrSizing = function() stops = stops + 1 end
    f.GetLeft, f.GetTop = function() return 300 end, function() return 500 end
    IsAltKeyDown = function() return alt end
    f._scripts.OnMouseDown(f, "LeftButton"); f._scripts.OnMouseUp(f, "LeftButton")
    eq(starts + stops, 0, "a left drag without Alt: not moved")
    alt = true
    f._scripts.OnMouseDown(f, "RightButton")
    eq(starts, 0, "  nor with the right button")
    f._scripts.OnMouseDown(f, "LeftButton")
    eq(starts, 1, "  Alt and a left drag: moving")
    f._scripts.OnMouseUp(f, "LeftButton")
    eq(stops, 1, "  dropped")
    eq(ParsePartoutDB.raidRealPos.x .. " " .. ParsePartoutDB.raidRealPos.y, "300 500", "    its place saved")
    ParsePartoutDB.raidRealPos = nil
    f._scripts.OnMouseDown(f, "LeftButton")
    fight()
    check(stops == 2 and ParsePartoutDB.raidRealPos ~= nil, "  a fight in the middle: dropped there")
    peace()
    check(up(), "    and back after it")
    IsAltKeyDown = was
end
icon()._scripts.OnMouseUp(icon(), "RightButton")
check(not up(), "a right click hides it")
WoW.advance(9)
eq(#sounds, 1, "  and it's never said")

-- GlassPearls' own reminder on: the icon alone.
GlassPearls = { Reals = { enabled = true } }
hush()
WoW.fire("ENCOUNTER_END", 268, "Vosh'gajin", 1, 5, 1)
WoW.advance(9)
check(up(), "GlassPearls reminds too: our icon still shows")
eq(#sounds, 1, "  no sound of ours")
check(not said("Vosh'gajin"), "  nor chat line")
GlassPearls.Reals.enabled = false
WoW.fire("ENCOUNTER_END", 270, "Smolderweb", 1, 5, 1)
WoW.advance(9)
eq(#sounds, 2, "its reminder off: ours speaks")
eq(icon().where:GetText(), PP.L("RAID_REAL_WHERE", "Vosh'gajin, Smolderweb"), "two bosses: both named")
GlassPearls = nil

-- A ghost, then back; a language change; leaving.
hush()
ghost = true
enter("none", nil)
check(not up() and not listens(), "a ghost outside: nothing shown, nothing heard")
check(not said("Vosh'gajin"), "  nothing said")
ghost = false
enter("party", 229)
check(up(), "back in: the icon again")
eq(icon().where:GetText(), PP.L("RAID_REAL_WHERE", PP.L("RAID_REAL_SOME", 2)), "  their names weren't saved")
PP.Settings.SetLanguage("en")
eq(icon().where:GetText(), PP.L("RAID_REAL_WHERE", PP.L("RAID_REAL_SOME", 2)), "another language: redrawn")
PP.Settings.SetLanguage("auto")
hush()
enter("none", nil)
check(said(PP.L("RAID_REAL_LEFT", "Réal de Terremine terni", PP.L("RAID_REAL_SOME", 2))), "left for good: a last line")
enter("party", 229)
check(not up(), "  and nothing on coming back")

-- Turned off while dead inside, or a ghost outside: forgotten too (Codex on #265).
for _, set in ipairs({ PP.Settings.SetRaidReal, PP.Settings.SetRaidHelpers }) do
    for _, outside in ipairs({ false, true }) do
        WoW.fire("ENCOUNTER_END", 274, "Halycon", 1, 5, 1)
        check(up(), "a boss waits")
        ghost = true
        if outside then enter("none", nil) end
        set(false); set(true)
        ghost = false
        if outside then enter("party", 229) end
        check(listens() and not up(), "  turned off " .. (outside and "as a ghost outside" or "dead inside") .. ", then on: forgotten")
    end
end
check(ParsePartoutDB.raidReals[ME].done.omokk ~= nil, "  what was taken today stays known")

-- GlassPearls' Faster loot takes every row before our handler (Codex on #265):
-- two bosses waiting, the right one goes.
GlassPearls = { Reals = { enabled = false, BeforeLoot = function() end } }
enter("none", nil); enter("party", 229)
enter("none", nil); enter("party", 229)
WoW.fire("ENCOUNTER_END", 273, "Gizrul", 1, 5, 1)
WoW.fire("ENCOUNTER_END", 274, "Halycon", 1, 5, 1)
loot = { { kind = 1, from = { guid(10268), 1 } }, { kind = 3, currency = REAL, from = { guid(10268), 1 } } }
local reads, count = 0, GetNumLootItems
GetNumLootItems = function() reads = reads + 1 return count() end
GlassPearls.Reals.BeforeLoot()
eq(reads, 1, "Faster loot about to take: read once, however many entries")
GetNumLootItems = count
loot[1] = { kind = 0 }
WoW.fire("LOOT_SLOT_CLEARED", 1); WoW.fire("LOOT_SLOT_CLEARED", 1)
WoW.fire("CURRENCY_DISPLAY_UPDATE", REAL, 7, 1)
loot[2] = { kind = 0 }
WoW.fire("LOOT_SLOT_CLEARED", 2); WoW.fire("LOOT_SLOT_CLEARED", 2)
WoW.fire("LOOT_READY"); WoW.fire("LOOT_OPENED"); WoW.fire("LOOT_CLOSED")
WoW.advance(3)
eq(icon().where:GetText(), PP.L("RAID_REAL_WHERE", "Halycon"), "Faster loot first, two waiting: the looted one goes")
check(ParsePartoutDB.raidReals[ME].done.gizrul ~= nil, "  done today")
icon()._scripts.OnMouseUp(icon(), "RightButton")
GlassPearls = nil

-- A delayed line dies with its activation.
WoW.fire("ENCOUNTER_END", 271, "Urok", 1, 5, 1)
hush()
PP.Settings.SetRaidReal(false)
check(not up() and not listens(), "turned off: gone, nothing heard")
local before = #sounds
WoW.advance(9)
eq(#sounds, before, "  no sound later")
check(not said("Urok"), "  nothing said")
PP.Settings.SetRaidReal(true)
check(not up(), "  back on: forgotten")

-- Stratholme, 2026-12-22: Balnazzar's Real taken from a corpse with Dathrohan's id.
enter("party", 329)
WoW.fire("ENCOUNTER_END", 478, "Balnazzar", 1, 5, 1)
check(up(), "Balnazzar dead: the icon")
loot = { { kind = 3, currency = REAL, from = { guid(10812), 1 } } }
WoW.fire("LOOT_READY"); WoW.fire("LOOT_OPENED")
WoW.fire("CURRENCY_DISPLAY_UPDATE", REAL, 7, 1)
loot[1] = { kind = 0 }
WoW.fire("LOOT_SLOT_CLEARED", 1); WoW.fire("LOOT_CLOSED")
WoW.advance(9)
check(not up() and ParsePartoutDB.raidReals[ME].done.balnazzar ~= nil, "  taken from Dathrohan's corpse: gone, done today")

enter("party", 389)
check(not listens(), "a dungeon that isn't listed: nothing heard")
enter("raid", 409)
eq(PP.RaidGate.Runs("real", "raid"), false, "raids: never")

-- The demo, anywhere.
enter("none", nil)
local heard = #sounds
PP.RaidGate.RealDemo()
check(up(), "/pp demo real: the icon, outside too")
eq(#sounds, heard + 1, "  with its sound")
PP.RaidGate.RealDemo()
eq(#sounds, heard + 1, "  none on hiding it")
check(not up(), "  again: gone")
PP.RaidGate.RealDemo()
icon()._scripts.OnMouseUp(icon(), "RightButton")
check(not up(), "  a right click: gone")
WoW.combat = true
hush()
PP.RaidGate.RealDemo()
check(not up() and said(PP.L("RAID_REAL_DEMO_REFUSED")), "  in combat: refused")
WoW.combat = false

done("test_raid_real")
