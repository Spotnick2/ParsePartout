-- The raid tools bar (#206, docs/RAID-HELPERS.md section 8): its pure core
-- (Tools.lua: the order, permission, the layout, the countdown's state) and
-- the bar on the client (ToolsLive.lua): opt-in, each button's secure
-- attributes, the [@raid1,exists] and [@party1,exists] driver, the content
-- it shows in (#229), « Suivante » advancing once per
-- eligible release, « Appel » and « Pull » from the permission, the
-- countdown's « Annuler » until a cancel or its end, nothing protected
-- touched in combat (Disable, Apply and a drag's stop wait for its end), the
-- place saved, the language, 123's glass look (#231). Off, nothing loads or
-- runs.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

-- The plugin, loaded as the client would (test_raid's loader).
local PLUGIN, DIR = "ParsePartout_Raid", "Plugins/Raid/"
local loads = 0
local stubLoad = C_AddOns.LoadAddOn
C_AddOns.LoadAddOn = function(name)
    if name ~= PLUGIN then return stubLoad(name) end
    loads = loads + 1
    local ns = {}
    for line in io.open(DIR .. PLUGIN .. ".toc"):lines() do
        line = line:gsub("%s+$", "")
        if line:match("%.lua$") and not line:match("^#") then assert(loadfile(DIR .. line))(PLUGIN, ns) end
    end
    ParsePartout._raidNs = ns
    return true, nil
end

-- The target, and the party calls the bar makes.
local TARGET = true
local MOUSEOVER = false
local GROUND = {}                      -- the ground markers down, by number
function IsRaidMarkerActive(i) return GROUND[i] or false end
function UnitExists(unit)
    if unit == "target" then return TARGET end
    if unit == "mouseover" then return MOUSEOVER end
    return false
end
local calls = {}
C_PartyInfo.DoReadyCheck = function() calls[#calls + 1] = "ready" end
C_PartyInfo.DoCountdown = function(n) calls[#calls + 1] = "countdown " .. tostring(n); return true end
-- The leader's ping restriction (Enum.RestrictPingsTo) and the player's role.
local RESTRICT, ROLE = 0, "DAMAGER"
C_PartyInfo.GetRestrictPings = function() return RESTRICT end
function UnitGroupRolesAssigned(unit) return ROLE end
RAID_TARGET_8, RAID_TARGET_7 = "Crâne", "Croix"
-- The game's key bindings (#238): an action's key, and its short text.
local KEYS = {}
-- The modifiers held (#240), read by the ping's snippet and the kit.
local SHIFT, CTRL, ALT = false, false, false
function IsShiftKeyDown() return SHIFT end
function IsControlKeyDown() return CTRL end
function IsAltKeyDown() return ALT end
-- A tooltip line holding a text (the ping's body has two lines).
local function tipHas(b, text)
    WoW.enter(b)
    local found = false
    for _, l in ipairs(GameTooltip._lines) do
        if tostring(l):find(text, 1, true) then found = true end
    end
    WoW.leave(b)
    return found
end
function GetBindingKey(action) return KEYS[action] end
function GetBindingText(key, abbrev) return abbrev == 1 and ("s:" .. key) or key end

local function enter(kind, id)
    WoW.inInstance = kind
    WoW.instanceID = id
    WoW.fire("PLAYER_ENTERING_WORLD", false, false)
end
local function fight()
    WoW.combat = true
    WoW.fire("PLAYER_REGEN_DISABLED")
    WoW.step(0.2)
end
local function regen()
    WoW.combat, WoW.unitCombat = false, nil
    WoW.fire("PLAYER_REGEN_ENABLED")
    WoW.step(0.2)
end
local function roster(group)
    WoW.group = group
    WoW.fire("GROUP_ROSTER_UPDATE")
    WoW.step(0.2)
end
local function blocked() return #WoW.blocked end

-- ===================== The core, pure =====================
do
    local ns = { ok = true }
    assert(loadfile(DIR .. "Tools.lua"))(PLUGIN, ns)
    local T = ns.Tools
    local S = {}
    -- A secret keeps its type on the client: 7.5 is a secret number here.
    local function isSecret(v) return v == S or v == 7.5 end
    eq(T.Advance(1), 2, "core: the order advances")
    eq(T.Advance(#T.ORDER), #T.ORDER, "  and stays on its last mark")
    eq(T.ORDER[1] .. T.ORDER[2] .. T.ORDER[3] .. T.ORDER[4], "8756", "  skull, cross, moon, square")
    local base = { combat = false, on = true, allowed = "yes", target = true }
    eq(T.Advances(base), true, "core: out of combat, on, allowed, a target: advances")
    for k, v in pairs({ combat = true, on = false, allowed = "no", target = false }) do
        local t = {}
        for a, b in pairs(base) do t[a] = b end
        t[k] = v
        eq(T.Advances(t), false, "  not with " .. k .. " " .. tostring(v))
    end
    eq(T.Advances({ combat = false, on = true, allowed = "unknown", target = true }), false, "  not while unknown")
    eq(T.Permission(true, false, isSecret), "yes", "core: the leader may")
    eq(T.Permission(false, true, isSecret), "yes", "  an assistant may")
    eq(T.Permission(false, false, isSecret), "no", "  a plain member may not")
    eq(T.Permission(S, false, isSecret), "unknown", "  a secret read: unknown")
    eq(T.Permission(S, true, isSecret), "yes", "  a readable true settles it")
    eq(T.Permission(nil, false, isSecret), "unknown", "  a missing read: unknown")
    eq(T.MarkPermission(false, false, false, isSecret), "yes", "core: in a party anyone marks (#229)")
    eq(T.MarkPermission(true, false, false, isSecret), "no", "  in a raid a plain member may not")
    eq(T.MarkPermission(true, false, true, isSecret), "yes", "  an assistant may")
    eq(T.MarkPermission(S, true, true, isSecret), "unknown", "  a secret raid read: unknown")
    eq(T.MarkPermission(nil, true, true, isSecret), "unknown", "  a missing raid read: unknown")
    -- The leader's ping restriction: 0 None, 1 Lead, 2 Assist, 3 TankHealer.
    eq(T.PingPermission(0, false, false, "NONE", isSecret), "yes", "core: pings unrestricted, anyone's")
    eq(T.PingPermission(nil, false, false, "NONE", isSecret), "yes", "  no reading: anyone's, the client decides")
    eq(T.PingPermission(S, true, true, "TANK", isSecret), "unknown", "  a secret restriction: unknown")
    eq(T.PingPermission(1, false, true, "TANK", isSecret), "no", "  the leader only: an assistant refused")
    eq(T.PingPermission(1, true, false, "NONE", isSecret), "yes", "  the leader")
    eq(T.PingPermission(2, false, true, "NONE", isSecret), "yes", "  assistants: an assistant")
    eq(T.PingPermission(2, false, false, "TANK", isSecret), "no", "  assistants: a tank refused")
    eq(T.PingPermission(3, false, false, "HEALER", isSecret), "yes", "  tanks and healers: a healer")
    eq(T.PingPermission(3, false, false, "DAMAGER", isSecret), "no", "  a damage dealer refused")
    eq(T.PingPermission(3, false, true, "DAMAGER", isSecret), "yes", "  an assistant still")
    eq(T.PingPermission(3, false, false, "TANK", function(v) return v == "TANK" end), "no",
        "  a role read secret: not counted")
    eq(#T.Layout(true, true), 12, "core: both sections: eight marks, Effacer, Suivante, Appel, Pull")
    eq(T.Layout(true, true)[1], "mark8", "  skull first")
    eq(T.Layout(true, false)[10], "next", "  marks alone end on Suivante")
    eq(T.Layout(false, true)[1], "ready", "  pull alone: Appel then Pull")
    eq(#T.Layout(false, false), 0, "  neither: nothing")
    eq(#T.Layout(true, true, true), 16, "core: the pings too (#234): four more")
    eq(T.Layout(true, true, true)[11], "pingAttack", "  after Suivante")
    eq(T.Layout(true, true, true)[15], "ready", "  before Appel")
    eq(T.Layout(false, false, true)[4], "pingOnMyWay", "  alone: Attaquer to J'arrive")
    local own, game = T.Binding("mark8")
    eq(own, "PARSEPARTOUT_RAID_MARK8", "core: the skull's own key first (#241)")
    eq(game, "RAIDTARGET8", "  then the game's (#238)")
    eq(T.GROUND[8], 8, "core: the skull's ground marker is the skull's (#242)")
    eq(T.GROUND[6], 1, "  the square's is 1 (WORLD_MARKER1, UI-RaidTargetingIcon_6)")
    eq(T.GROUND[1], 5, "  the star's is 5")
    local seen = {}
    for m = 1, 8 do seen[T.GROUND[m]] = true end
    for g = 1, 8 do check(seen[g], "  ground marker " .. g .. " has its mark") end
    eq(T.Binding("clear"), "RAIDTARGETNONE", "  Effacer's")
    eq(T.Binding("pingOnMyWay"), "PINGONMYWAY", "  J'arrive's")
    eq(T.Binding("next"), "PARSEPARTOUT_RAID_NEXT", "  Suivante: Parse Partout's own (#239)")
    eq(T.Binding("ready"), "PARSEPARTOUT_RAID_READY", "  Appel's")
    eq(T.Binding("pull"), "PARSEPARTOUT_RAID_PULL", "  Pull's")
    eq(T.PullSeconds(15), 15, "core: 15 s is a pull")
    eq(T.PullSeconds(7), 10, "  7 isn't: the default")
    eq(T.Started(100, 5, isSecret), 105, "core: a countdown runs for its time left")
    eq(T.Started(100, S, isSecret), 100 + T.UNKNOWN_COUNTDOWN, "  a secret time left: the fixed length")
    eq(T.Started(100, 7.5, isSecret), 100 + T.UNKNOWN_COUNTDOWN, "  a secret number: never compared, the fixed length")
    eq(T.Started(100, nil, isSecret), 100 + T.UNKNOWN_COUNTDOWN, "  none: the fixed length")
    eq(T.Running(105, 104.9), true, "  running before its end")
    eq(T.Running(105, 105), false, "  over at its end (a natural end fires nothing)")
    eq(T.Running(nil, 0), false, "  none: not running")
    local function sec(k) return k:sub(1, 1) end
    local cells, divs, w, h = T.Grid({ "a1", "a2", "b1", "c1" }, 1, false, 10, 2, 3, sec)
    eq(#divs, 2, "core: one line of three sections: two dividers")
    eq(cells[3].x, 29, "  b1 after a divider (10 + 2 + 10 + 2 + 3 + 2)")
    eq(divs[1].x, 24, "  the divider between a2 and b1")
    eq(w .. "x" .. h, "56x10", "  the line's size")
    cells, divs, w, h = T.Grid({ "a1", "a2", "b1", "c1" }, 1, true, 10, 2, 3, sec)
    eq(cells[3].y .. "," .. cells[3].x, "29,0", "  vertical: the same, downward")
    eq(divs[2].y .. "," .. divs[2].x, "41,0", "  its dividers too")
    eq(w .. "x" .. h, "10x56", "  the column's size")
    local twelve = {}
    for i = 1, 12 do twelve[i] = "k" .. i end
    cells, divs, w, h = T.Grid(twelve, 2, false, 10, 2, 3, sec)
    eq(#divs, 0, "core: one section in a grid: no divider")
    eq(cells[7].x .. "," .. cells[7].y, "0,12", "  two rows of six: the seventh starts the second row")
    eq(w .. "x" .. h, "70x22", "  its size")
    cells, divs, w, h = T.Grid(twelve, 3, true, 10, 2, 3, sec)
    eq(cells[5].x .. "," .. cells[5].y, "12,0", "  three columns of four: the fifth tops the second column")
    eq(w .. "x" .. h, "34x46", "  its size")
    cells, divs, w, h = T.Grid({ "k1", "k2", "k3", "k4" }, 3, false, 10, 2, 3, sec)
    eq(w .. "x" .. h, "22x22", "  four buttons in three rows: two rows of two")
    -- Sections in a grid (#245): a divider inside a row, each row centred.
    local eight = { "a1", "a2", "a3", "a4", "b1", "b2", "c1", "c2" }
    cells, divs, w, h = T.Grid(eight, 2, false, 10, 2, 3, sec)
    eq(#divs, 1, "core: two rows, one section change inside the second: one divider")
    eq(divs[1].x .. "," .. divs[1].y, "24,12", "  between b2 and c1, on the second row")
    eq(cells[7].x .. "," .. cells[7].y, "29,12", "  c1 after it")
    eq(w .. "x" .. h, "51x22", "  the longest row sets the width")
    eq(cells[1].x .. "," .. cells[1].y, "3,0", "  the shorter first row centred: (51 - 46) / 2, rounded")
    eq(cells[5].x, 0, "  the longest row from the edge")
    cells, divs, w, h = T.Grid({ "a1", "a2", "b1", "b2" }, 2, false, 10, 2, 3, sec)
    eq(#divs, 0, "  a section change at the row break: no divider, the break separates")
    eq(w .. "x" .. h, "22x22", "  and a plain grid")
    cells, divs, w, h = T.Grid({ "a1", "b1", "b2", "b3" }, 2, false, 10, 2, 3, sec)
    eq(w, 27, "  the first row the longest (10 + 2 + 3 + 2 + 10): it sets the width")
    eq(cells[3].x .. "," .. cells[3].y, "3,12", "  the second row centred under it")
    cells, divs, w, h = T.Grid(eight, 2, true, 10, 2, 3, sec)
    eq(divs[1].x .. "," .. divs[1].y, "12,24", "  vertical: the divider down the second column")
    eq(cells[1].x .. "," .. cells[1].y, "0,3", "  the first column centred")
    eq(w .. "x" .. h, "22x51", "  its size")
    cells, divs, w, h = T.Grid({}, 2, false, 10, 2, 3, sec)
    eq(#cells .. w .. h, "000", "  nothing: an empty grid")
    cells, divs, w, h = T.Fit(twelve, 1, true, 10, 2, 3, sec, 1000, 5)
    eq(w .. "x" .. h, "10x142", "core: Fit, room enough: the player's one line")
    cells, divs, w, h = T.Fit(twelve, 1, true, 10, 2, 3, sec, 100, 5)
    eq(w .. "x" .. h, "22x70", "  too long for 100: two columns of six (70 + 5)")
    cells, divs, w, h = T.Fit(twelve, 1, true, 10, 2, 3, sec, 142, 5)
    eq(w .. "x" .. h, "22x70", "  the handle counts: 142 + 5 doesn't fit in 142")
    cells, divs, w, h = T.Fit(twelve, 1, false, 10, 2, 3, sec, 40, 5)
    eq(w .. "x" .. h, "34x46", "  horizontal in 40: four rows of three (34 + 5)")
    cells, divs, w, h = T.Fit(twelve, 1, false, 10, 2, 3, sec, 5, 5)
    eq(w .. "x" .. h, "10x142", "  no room at all: one button a row, as far as it goes")
end

-- ===================== Opt-in: off, nothing loads =====================
WoW.inInstance = false
local PP = loadAddon({ plugins = true })
WoW.CONDITIONS.exists = function(_, unit)
    local g = WoW.group
    if unit == "raid1" then return g ~= nil and g.raid == true end
    if unit == "party1" then return g ~= nil and g.raid ~= true and #g.units > 0 end
    return false
end
local Gate = PP.RaidGate
PP.Settings.SetRaidRepair(false)
PP.Settings.SetRaidReal(false)
PP.Settings.SetRaidLoot(false)
WoW.group = { raid = true, leader = true, units = { { guid = "Player-1-0000000A", name = "Brisa Ventclair" } } }
enter("raid", 409)
eq(loads, 0, "the bar is off by default: with the repair warning off, a raid loads nothing")
eq(Gate.Runs("tools", "raid"), false, "  Runs says no")
eq(rawget(ParsePartoutDB, "raidTools"), nil, "  nothing saved")
enter("party", 33)
PP.Settings.SetRaidTools(true)
eq(loads, 0, "on in a dungeon: not there by default, nothing loads (#229)")
PP.Settings.SetRaidToolsDungeon(true)
eq(loads, 1, "  Donjons ticked: the plugin loads there")
PP.Settings.SetRaidToolsDungeon(false)
PP.Settings.SetRaidTools(false)
enter("raid", 409)

-- ===================== On in a raid: the bar =====================
PP.Settings.SetRaidTools(true)
eq(rawget(ParsePartoutDB, "raidTools"), true, "turned on: saved")
eq(loads, 1, "  inside a raid: loaded")
eq(Gate.StateText(), PP.L("RAID_STATE_ACTIVE", PP.L("RAID_FEATURE_tools")), "  /pp erreurs: active, the bar")
eq(Gate.Runs("tools", "party"), false, "  not in a dungeon by default")
eq(Gate.Runs("tools", "none"), false, "  nor in the world")
eq(Gate.Runs("tools", "pvp"), false, "  never in a battleground")
local Live = PP._raidNs.ToolsLive
local bar, B = Live._test.bar(), Live._test.buttons()
-- A button's name: its tooltip's title (the bar shows icons, #231).
local function title(b)
    WoW.enter(b)
    local t = GameTooltip._lines[1]
    WoW.leave(b)
    return t
end
local function count() return tostring(B.pull.count:GetText()) end
local function dividers()
    local n = 0
    for _, d in ipairs(Live._test.dividers()) do if d:IsShown() then n = n + 1 end end
    return n
end
check(bar ~= nil, "  the bar is built")
bar._left, bar._bottom = 900, 300     -- its place on screen (the stub lays nothing out)
eq(WoW.stateDrivers[bar]["state-visibility"], "[@raid1,exists] show; [@party1,exists] show; hide",
    "  its driver: unit tests, never [group:raid]")
check(bar:IsShown(), "  shown in a raid group")
eq(bar:GetAlpha(), 1, "  the leader: not dimmed")
check(B.ready:IsEnabled() and B.pull:IsEnabled(), "  Appel and Pull enabled")
check(bar.glass ~= nil and bar.bg == nil, "  a glass plate (LibGlass, #231)")
local tint = bar.glass.tint and bar.glass.tint._color
check(tint and math.abs(tint[1] - Live.GOLD[1] * Live.TINT) < 0.001 and math.abs(tint[3] - Live.GOLD[3] * Live.TINT) < 0.001,
    "  tinted with the brand gold")
check(B.ready:GetFrameLevel() > bar.glass.top:GetFrameLevel(), "  the buttons above the glass's top")
check(B.mark8:GetFrameLevel() > bar.glass.top:GetFrameLevel(), "  the marks too")
eq(B.ready.icon:GetTexture(), "Interface\\RaidFrame\\ReadyCheck-Ready", "  « Appel »: the ready-check icon")
eq(B.pull.icon:GetTexture(), "Interface\\Icons\\INV_Misc_PocketWatch_01", "  « Pull »: the stopwatch")
eq(count(), "10", "  its seconds on it")
eq(dividers(), 2, "  two dividers between the three sections")
-- 7 + 28 handle + 6, twelve 32 px buttons 6 apart, two 9 px dividers, 7.
eq(bar:GetWidth(), 528, "  as wide as what it holds")
eq(Live._test.handle().icon:GetTexture(), "Interface\\AddOns\\ParsePartout\\Media\\BankCrest",
    "  the handle: the transparent crest, not the opaque logo")
for _, t in ipairs({ B.mark8.frame, B.mark8.rim, Live._test.dividers()[1], Live._test.handle().icon }) do
    local file = t:GetTexture():match("^Interface\\AddOns\\ParsePartout\\(Media\\.+)$")
    check(file and io.open(file:gsub("\\", "/") .. ".tga", "rb") ~= nil, "  123's " .. tostring(file) .. " ships")
end
eq(title(B.ready), "Appel", "  « Appel »")
eq(title(B.pull), "Pull 10", "  « Pull 10 »")

-- Each button's attributes (section 8.2): each names its mouse button.
local skull = B.mark8
eq(skull:GetAttribute("*type1"), "raidtarget", "the skull: raidtarget on the left button")
eq(skull:GetAttribute("*action1"), "toggle", "  toggled: a second click takes it off (#242's rework)")
eq(skull:GetAttribute("shift-action1"), nil, "  no Shift click of its own")
eq(skull:GetAttribute("*marker1"), 8, "  marker 8")
eq(skull:GetAttribute("*type2"), "worldmarker", "  right: the game's ground marker action (#242)")
eq(skull:GetAttribute("*action2"), "toggle", "  placed, or taken up when down")
eq(skull:GetAttribute("*marker2"), 8, "  the skull's own")
eq(B.mark6:GetAttribute("*marker2"), 1, "  the square's is marker 1")
eq(skull:GetAttribute("useOnKeyDown"), false, "  acts on the release")
eq(skull:GetAttribute("type"), nil, "  no bare type")
eq(B.mark1:GetAttribute("*marker1"), 1, "the star: marker 1")
eq(B.mark1:GetAttribute("*marker2"), 5, "  its ground marker 5")
eq(B.clear:GetAttribute("type1") .. " " .. B.clear:GetAttribute("action1"), "raidtarget clear", "Effacer: left clears")
eq(B.clear:GetAttribute("shift-type1") .. " " .. B.clear:GetAttribute("shift-action1"), "raidtarget clear-all", "  Shift-left clears every mark")
eq(B.clear:GetAttribute("type2") .. " " .. B.clear:GetAttribute("action2"), "worldmarker clear", "  right, every ground marker")
eq(B.clear:GetAttribute("marker2"), nil, "  every one: no number")
eq(B.next:GetAttribute("*type1") .. " " .. B.next:GetAttribute("*action1"), "raidtarget set", "Suivante: left sets, modified or not")
eq(B.next:GetAttribute("type2"), nil, "  no type2: a right click marks nothing")
eq(B.next:GetAttribute("marker"), 8, "  starts on the skull")
local n = #WoW.secureActions
WoW.click(skull, "LeftButton", true)
eq(#WoW.secureActions, n, "a press does nothing")
WoW.click(skull, "LeftButton", false)
eq(WoW.secureActions[#WoW.secureActions].type, "raidtarget", "  the release marks")

-- « Suivante »: once per eligible left release.
local function next(mouse, down) WoW.click(B.next, mouse or "LeftButton", down or false) end
local ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
next("LeftButton", true)
eq(Live._test.cursor(), 1, "Suivante: a press doesn't advance")
next()
eq(Live._test.cursor(), 2, "  a release with a target advances")
next("MiddleButton")
eq(Live._test.cursor(), 2, "  a middle release: nothing")
SHIFT = true
n = #WoW.secureActions
next()
SHIFT = false
eq(#WoW.secureActions, n + 1, "  a Shift-left release marks too")
eq(Live._test.cursor(), 3, "  and advances with its mark")
next("RightButton")
next()
eq(Live._test.cursor(), 2, "  (back on the cross)")
eq(B.next:GetAttribute("marker"), 7, "  the cross next")
eq(B.next.icon:GetTexture(), ICON .. 7, "  its icon with it")
TARGET = false
next()
eq(Live._test.cursor(), 2, "  no target: no advance")
TARGET = WoW.Secret("target")
next()
eq(Live._test.cursor(), 2, "  a secret target read: no advance")
TARGET = true
next()
next()
next()
eq(Live._test.cursor(), 4, "  past the square it stays there")
eq(B.next:GetAttribute("marker"), 6, "  on the square")
next("RightButton")
eq(Live._test.cursor(), 1, "  a right release starts again")
eq(B.next:GetAttribute("marker"), 8, "  at the skull")

-- Permission: dimmed, Appel and Pull disabled; the events refresh it.
roster({ raid = true, units = WoW.group.units })
eq(bar:GetAlpha(), Live.DIM, "a plain member: the bar dimmed")
check(not B.ready:IsEnabled() and not B.pull:IsEnabled(), "  Appel and Pull disabled")
check(B.ready.icon._desaturated and B.pull.icon._desaturated, "  their icons grey")
WoW.click(B.ready)
WoW.click(B.pull)
eq(#calls, 0, "  their clicks do nothing")
B.ready._scripts.OnClick(B.ready, "LeftButton")
B.pull._scripts.OnClick(B.pull, "LeftButton")
eq(#calls, 0, "  nor their handlers, should a click reach one")
next()
eq(Live._test.cursor(), 1, "  Suivante doesn't advance")
WoW.enter(skull)
check(skull.hover:IsShown(), "  the rim lights on hover")
local function has(lines, text) for _, l in ipairs(lines) do if l == text then return true end end return false end
check(has(GameTooltip._lines, PP.L("RAID_TOOLS_DENIED")), "  a tooltip says why")
WoW.leave(skull)
check(not skull.hover:IsShown(), "  and goes out")
roster({ raid = true, assistant = true, units = WoW.group.units })
eq(bar:GetAlpha(), 1, "an assistant: lit")
check(not B.ready.icon._desaturated and not B.pull.icon._desaturated, "  their icons in colour")
check(B.ready:IsEnabled(), "  Appel enabled")
local secretLead = WoW.Secret("leader")
local plainLeader, plainAssistant = UnitIsGroupLeader, UnitIsGroupAssistant
UnitIsGroupLeader = function() return secretLead end
UnitIsGroupAssistant = function() return false end
WoW.fire("PARTY_LEADER_CHANGED")
eq(bar:GetAlpha(), Live.DIM, "a secret read: dimmed until a readable one")
check(not B.pull:IsEnabled(), "  Pull disabled")
UnitIsGroupLeader, UnitIsGroupAssistant = plainLeader, plainAssistant
WoW.fire("PARTY_LEADER_CHANGED")
check(B.pull:IsEnabled(), "  readable again: enabled")

-- Appel, Pull, and « Annuler » until a cancel or the countdown's end.
WoW.click(B.ready)
eq(calls[#calls], "ready", "Appel: the game's ready check")
WoW.click(B.pull)
eq(calls[#calls], "countdown 10", "Pull: the game's countdown, 10 s")
WoW.fire("START_PLAYER_COUNTDOWN", "Player-1-0000000A", 10, 10, true, "Brisa Ventclair")
eq(title(B.pull), "Annuler", "  a countdown runs: « Annuler »")
WoW.click(B.pull)
eq(calls[#calls], "countdown 0", "  a click cancels it")
WoW.fire("CANCEL_PLAYER_COUNTDOWN", "Player-1-0000000A")
eq(title(B.pull), "Pull 10", "  the cancel: « Pull 10 » again")
WoW.fire("START_PLAYER_COUNTDOWN", "Player-1-0000000A", 5, 5, true)
WoW.advance(4.9)
eq(title(B.pull), "Annuler", "a 5 s countdown: « Annuler » at 4.9 s")
WoW.advance(0.3)
eq(title(B.pull), "Pull 10", "  over at its end, with no event (M13)")
WoW.fire("START_PLAYER_COUNTDOWN", "Player-1-0000000A", 5, 5, true)
WoW.advance(3)
WoW.fire("START_PLAYER_COUNTDOWN", "Player-1-0000000A", 10, 10, true)
WoW.advance(2.5)
eq(title(B.pull), "Annuler", "a new start replaces the first one's end")
WoW.step(0.1)
eq(count(), "8", "  the stopwatch counts down: 8 s left")
eq(B.pull.rim._vertex[1], 1, "  its rim hot")
check(B.pull:GetScript("OnUpdate") ~= nil, "  ticking")
WoW.advance(8)
eq(title(B.pull), "Pull 10", "  and ends at its own")
eq(count(), "10", "  its seconds back")
eq(B.pull.rim:GetAlpha(), Live.RIM, "  the rim at rest")
eq(B.pull.rim._vertex[1], Live.GOLD[1], "  gold again")
check(B.pull:GetScript("OnUpdate") == nil, "  no tick")
WoW.fire("START_PLAYER_COUNTDOWN", "Player-1-0000000A", WoW.Secret("remaining"), 10, true)
WoW.advance(14.5)
eq(title(B.pull), "Annuler", "a secret time left: « Annuler » for the fixed length")
WoW.advance(1)
eq(title(B.pull), "Pull 10", "  then over")
eq(PP.Settings.SetRaidToolsPullSeconds(7), false, "7 s isn't a pull")
eq(PP.Settings.SetRaidToolsPullSeconds(15), true, "15 s is")
eq(rawget(ParsePartoutDB, "raidToolsPullSeconds"), 15, "  saved")
eq(title(B.pull), "Pull 15", "  the button says so")
eq(count(), "15", "  and its stopwatch")
WoW.click(B.pull)
eq(calls[#calls], "countdown 15", "  and starts 15 s")
PP.Settings.SetRaidToolsPullSeconds(10)
eq(rawget(ParsePartoutDB, "raidToolsPullSeconds"), nil, "  10, the default: not saved")

-- ===================== Combat: nothing protected touched =====================
next()
eq(Live._test.cursor(), 2, "before the pull: Suivante on the cross")
fight()
check(bar:IsShown(), "in combat: the bar stays (the driver, never [group:raid])")
eq(bar:GetAlpha(), 1, "  not dimmed: the marks work in combat (M13)")
next()
eq(Live._test.cursor(), 2, "  Suivante holds its mark in combat")
eq(B.next:GetAttribute("marker"), 7, "  its attribute unchanged")
next("RightButton")
eq(Live._test.cursor(), 2, "  a right click doesn't reset in combat")
eq(blocked(), 0, "  nothing refused")
WoW.combat, WoW.unitCombat = false, true
WoW.fire("PLAYER_REGEN_ENABLED")
eq(Live._test.cursor(), 1, "the end of combat: Suivante back on the skull (the pack is dead)")
eq(B.next:GetAttribute("marker"), 8, "  its attribute, even with UnitAffectingCombat still true")
WoW.unitCombat = nil
eq(B.next:GetAttribute("marker"), 8, "  its attribute too")

-- The group: hidden out of a raid, in combat too; back with the raid.
fight()
roster(nil)
check(not bar:IsShown(), "removed from the raid in combat: hidden by the driver")
regen()
roster({ raid = false, leader = true, units = {} })
check(not bar:IsShown(), "  alone: still hidden")
roster({ raid = false, leader = true, units = { { guid = "Player-1-0000000B", name = "Odile Brumefer" } } })
check(bar:IsShown(), "  a party: shown (#229)")
roster({ raid = true, leader = true, units = { { guid = "Player-1-0000000A", name = "Brisa Ventclair" } } })
check(bar:IsShown(), "  a raid again: shown")

-- A setting while it runs: at once out of combat, at the end of combat in one.
PP.Settings.SetRaidToolsMarks(false)
check(not skull:IsShown() and B.ready:IsShown(), "the marks off: only Appel and Pull")
eq(dividers(), 0, "  one section: no divider")
PP.Settings.SetRaidToolsMarks(true)
check(skull:IsShown(), "  back on: the marks again")
local wide = bar:GetWidth()
next()
fight()
PP.Settings.SetRaidToolsPull(false)
check(B.pull:IsShown(), "the pull off in combat: the layout waits")
eq(Live._test.cursor(), 2, "  Suivante keeps its place, as its mark does")
eq(blocked(), 0, "  nothing refused")
WoW.combat, WoW.unitCombat = false, true
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.unitCombat = nil
check(not B.pull:IsShown() and not B.ready:IsShown(), "  the end of combat: Appel and Pull gone")
eq(dividers(), 1, "  two sections: one divider")
eq(Live._test.cursor(), 1, "  and Suivante back on the skull")
check(bar:GetWidth() < wide, "  the bar narrower")
PP.Settings.SetRaidToolsMarks(false)
eq(Live._test.driver(), false, "both sections off: no driver")
check(not bar:IsShown(), "  the bar hidden")
PP.Settings.SetRaidToolsMarks(true)
PP.Settings.SetRaidToolsPull(true)
check(bar:IsShown() and Live._test.driver(), "  back on: shown")

-- The language: the texts follow.
PP.Settings.SetLanguage("en")
eq(title(B.ready), "Ready", "in English: « Ready »")
eq(title(B.pull), "Pull 10", "  « Pull 10 »")
PP.Settings.SetLanguage("fr")
eq(title(B.ready), "Appel", "  back in French")

-- ===================== Where it shows (#229) =====================
local party = { raid = false, units = { { guid = "Player-1-0000000B", name = "Odile Brumefer" } } }
enter("party", 33)
eq(Live._test.driver(), false, "a dungeon, by default: no driver")
check(not bar:IsShown(), "  no bar")
PP.Settings.SetRaidToolsDungeon(true)
eq(rawget(ParsePartoutDB, "raidToolsDungeon"), true, "Donjons ticked: saved")
eq(Gate.Runs("tools", "party"), true, "  Runs says yes there")
check(bar:IsShown() and Live._test.driver(), "  the bar shows, in the raid group")
roster(party)
check(bar:IsShown(), "  and in a party")
eq(bar:GetAlpha(), 1, "  a party member may mark: lit")
check(not B.ready:IsEnabled() and not B.pull:IsEnabled(), "  Appel and Pull: the leader's alone")
eq(Live._test.cursor(), 1, "  Suivante on the skull")
next()
eq(Live._test.cursor(), 2, "  and it advances for a party member")
WoW.enter(skull)
check(not has(GameTooltip._lines, PP.L("RAID_TOOLS_DENIED")), "  a mark's tooltip doesn't warn")
WoW.leave(skull)
WoW.enter(B.ready)
check(has(GameTooltip._lines, PP.L("RAID_TOOLS_DENIED")), "  Appel's does")
WoW.leave(B.ready)
WoW.enter(Live._test.handle())
check(not has(GameTooltip._lines, PP.L("RAID_TOOLS_DENIED")), "  nor the handle's")
WoW.leave(Live._test.handle())
PP.Settings.SetRaidToolsMarks(false)
eq(bar:GetAlpha(), Live.DIM, "  the marks hidden: Appel and Pull alone, dimmed")
WoW.enter(Live._test.handle())
check(has(GameTooltip._lines, PP.L("RAID_TOOLS_DENIED")), "  and the handle warns")
WoW.leave(Live._test.handle())
PP.Settings.SetRaidToolsMarks(true)
local plainRaid = IsInRaid
local secretRaid = WoW.Secret("raid")
IsInRaid = function() return secretRaid end
WoW.fire("PARTY_LEADER_CHANGED")
eq(bar:GetAlpha(), Live.DIM, "  a secret raid read: dimmed")
local at = Live._test.cursor()
next()
eq(Live._test.cursor(), at, "  and Suivante doesn't advance")
IsInRaid = plainRaid
roster({ raid = false, leader = true, units = party.units })
check(B.ready:IsEnabled() and B.pull:IsEnabled(), "the party's leader: Appel and Pull")
WoW.click(B.ready)
eq(calls[#calls], "ready", "  « Appel » asks the game")
roster(nil)
check(not bar:IsShown(), "  no group: hidden")
roster(party)
PP.Settings.SetRaidToolsDungeon(false)
eq(rawget(ParsePartoutDB, "raidToolsDungeon"), nil, "Donjons off, the default: not saved")
eq(Live._test.driver(), false, "  no bar in the dungeon")
check(not bar:IsShown(), "  hidden")

enter("none", 0)
check(not bar:IsShown(), "the world, by default: no bar")
PP.Settings.SetRaidToolsWorld(true)
eq(rawget(ParsePartoutDB, "raidToolsWorld"), true, "Monde extérieur ticked: saved")
check(bar:IsShown(), "  the bar in the world")
PP.Settings.SetRaidToolsWorld(false)
check(not bar:IsShown(), "  off: hidden")

roster({ raid = true, leader = true, units = { { guid = "Player-1-0000000A", name = "Brisa Ventclair" } } })
enter("raid", 409)
check(bar:IsShown(), "back in a raid: shown")
PP.Settings.SetRaidToolsRaid(false)
eq(rawget(ParsePartoutDB, "raidToolsRaid"), false, "Raids off: saved")
eq(Gate.Runs("tools", "raid"), false, "  Runs says no")
check(not bar:IsShown(), "  hidden")
PP.Settings.SetRaidToolsRaid(true)
eq(rawget(ParsePartoutDB, "raidToolsRaid"), nil, "  on, the default: not saved")
check(bar:IsShown(), "  shown again")

-- ===================== The pings (#234) =====================
check(not B.pingAttack:IsShown(), "the pings: off by default")
PP.Settings.SetRaidToolsPings(true)
eq(rawget(ParsePartoutDB, "raidToolsPings"), true, "  on: saved")
check(B.pingAttack:IsShown() and B.pingOnMyWay:IsShown(), "  shown")
eq(B.pingAttack:GetAttribute("*type1") .. " " .. B.pingAttack:GetAttribute("*macrotext1"),
    "macro /ping [@target,exists] 1",
    "  Attaquer: a macro on the target, /ping 1 (the client's number, every language)")
eq(B.pingAssist:GetAttribute("*macrotext1"), "/ping [@target,exists] 4", "  Aider: 4")
eq(B.pingWarning:GetAttribute("*macrotext1"), "/ping [@target,exists] 2", "  Avertissement: 2")
eq(B.pingOnMyWay:GetAttribute("*macrotext1"), "/ping [@target,exists] 3", "  J'arrive: 3")
eq(B.pingAttack:GetAttribute("useOnKeyDown"), false, "  acts on the release")
eq(B.pingWarning.icon._atlas, "Ping_Wheel_Icon_Warning", "  the ping wheel's icon")
eq(dividers(), 3, "  a divider between each of the four sections")
eq(bar:GetWidth(), 695, "  four buttons and a divider wider (528 + 4 x 38 + 9 + 6)")
check(select(4, B.pingAttack:GetPoint(1)) > select(4, B.next:GetPoint(1))
    and select(4, B.pingOnMyWay:GetPoint(1)) < select(4, B.ready:GetPoint(1)), "  between Suivante and Appel")
eq(title(B.pingOnMyWay), "J'arrive", "  its name: ours, without the client's")
PING_TYPE_ON_MY_WAY = "En route"
eq(title(B.pingOnMyWay), "En route", "  the client's when it has one")
PING_TYPE_ON_MY_WAY = nil
roster({ raid = true, units = WoW.group.units })
eq(bar:GetAlpha(), 1, "  a plain raider: the bar lit, the pings are theirs")
WoW.enter(B.pingAttack)
check(not has(GameTooltip._lines, PP.L("RAID_TOOLS_DENIED")), "  a ping's tooltip doesn't warn")
WoW.leave(B.pingAttack)
WoW.enter(B.mark8)
check(has(GameTooltip._lines, PP.L("RAID_TOOLS_DENIED")), "  a mark's still does")
WoW.leave(B.mark8)
-- The leader's « Restreindre les signaux » (C_PartyInfo.GetRestrictPings).
local function pingTip()
    WoW.enter(B.pingAttack)
    local denied = has(GameTooltip._lines, PP.L("RAID_TOOLS_PING_DENIED"))
    WoW.leave(B.pingAttack)
    return denied
end
local function greyPings() return B.pingAttack.icon._desaturated and B.pingOnMyWay.icon._desaturated end
check(not pingTip() and not greyPings(), "no restriction: a raider's pings bright, no warning")
RESTRICT = 1
roster({ raid = true, units = WoW.group.units })
check(pingTip() and greyPings(), "restricted to the leader: a raider's pings greyed, the tooltip says why")
check(not B.mark8.icon._desaturated, "  the marks untouched")
eq(bar:GetAlpha(), Live.DIM, "  nothing left for them: the bar dimmed")
RESTRICT = 2
roster({ raid = true, assistant = true, units = WoW.group.units })
check(not pingTip() and not greyPings(), "restricted to assistants: an assistant's pings bright")
RESTRICT = 1
roster({ raid = true, assistant = true, units = WoW.group.units })
check(pingTip(), "  restricted to the leader: an assistant's refused")
RESTRICT = 3
roster({ raid = true, units = WoW.group.units })
check(pingTip(), "tanks and healers: a damage dealer's refused")
ROLE = "HEALER"
roster({ raid = true, units = WoW.group.units })
check(not pingTip() and not greyPings(), "  a healer's allowed")
ROLE = "DAMAGER"
WoW.fire("PLAYER_ROLES_ASSIGNED")
check(greyPings(), "  the role taken away (PLAYER_ROLES_ASSIGNED): greyed again")
ROLE = WoW.Secret("TANK")
roster({ raid = true, units = WoW.group.units })
check(pingTip(), "  a secret role: refused (the leader and assistants alone are sure)")
ROLE = "DAMAGER"
RESTRICT = WoW.Secret(1)
roster({ raid = true, units = WoW.group.units })
check(not pingTip() and not greyPings(), "  a secret restriction: not refused (unknown), the client decides")
RESTRICT = 1
roster({ raid = true, leader = true, units = WoW.group.units })
check(not pingTip() and not greyPings(), "the leader: always theirs")
RESTRICT = 0
roster({ raid = true, leader = true, units = WoW.group.units })

-- A ping without a target (#236, M14): « cliquer l'endroit », the default.
local layer = Live._test.layer()
local function lastAction() return WoW.secureActions[#WoW.secureActions] end
eq(B.pingAttack:GetAttribute("pingmode"), "CLICK", "no target: the click layer by default")
eq(B.pingAttack:GetAttribute("pinglayer"), "/ping [@cursor] 1", "  the layer's ping: the cursor's, Attaquer")
eq(layer:GetFrameStrata(), "FULLSCREEN_DIALOG", "  the layer above the UI")
eq(layer:GetAttribute("useOnKeyDown"), false, "  acting on the release, the only edge it takes")
check(not layer:IsShown(), "  hidden")
eq(B.pingAttack:GetAttribute("pingmod"), "SHIFT", "the target's modifier: Shift by default (#240)")
WoW.secureActions = {}
TARGET = true
WoW.click(B.pingWarning, "LeftButton", false)
check(layer:IsShown(), "a plain click, even with a target: the layer (#240)")
eq(#WoW.secureActions, 0, "  nothing sent yet")
WoW.click(layer, "RightButton", false)
SHIFT = true
WoW.click(B.pingWarning, "LeftButton", false)
SHIFT = false
eq(#WoW.secureActions, 1, "Maj-clic with a target: the button's own ping")
eq(lastAction().macrotext, "/ping [@target,exists] 2", "  on the target")
check(not layer:IsShown(), "  no layer")
CTRL = true
WoW.click(B.pingWarning, "LeftButton", false)
CTRL = false
check(layer:IsShown(), "  Ctrl isn't the modifier: the layer")
WoW.click(layer, "RightButton", false)
TARGET = false
SHIFT = true
WoW.click(B.pingWarning, "LeftButton", false)
SHIFT = false
check(layer:IsShown(), "Maj-clic without a target, « cliquer » (the default): the layer")
WoW.click(layer, "RightButton", false)
eq(#WoW.secureActions, 1, "  nothing sent")
WoW.click(B.pingWarning, "LeftButton", true)
check(not layer:IsShown(), "no target: the press shows nothing")
WoW.click(B.pingWarning, "RightButton", false)
check(not layer:IsShown(), "  nor a right click")
WoW.click(B.pingWarning, "LeftButton", false)
check(layer:IsShown(), "  the left release shows the layer")
eq(#WoW.secureActions, 1, "  instead of the button's ping")
eq(layer.text:GetText(), PP.L("RAID_TOOLS_PING_LAYER"), "  saying what to do")
WoW.click(layer, "LeftButton", false)
eq(#WoW.secureActions, 2, "the layer's left click: one ping")
eq(lastAction().macrotext, "/ping [@cursor] 2", "  Avertissement at the cursor")
check(not layer:IsShown(), "  then the layer hides")
WoW.click(B.pingOnMyWay, "LeftButton", false)
eq(layer:GetAttribute("*macrotext1"), "/ping [@cursor] 3", "another ping: the layer takes its number")
WoW.click(layer, "RightButton", false)
check(not layer:IsShown(), "  a right click cancels")
eq(#WoW.secureActions, 2, "  without a ping")
fight()
WoW.click(B.pingAttack, "LeftButton", false)
check(layer:IsShown(), "in combat: the layer shows")
WoW.click(layer, "LeftButton", false)
eq(lastAction().macrotext, "/ping [@cursor] 1", "  and pings")
check(not layer:IsShown(), "  then hides")
eq(blocked(), 0, "  nothing blocked")
regen()
roster({ raid = true, units = WoW.group.units })
WoW.click(B.pingAttack, "LeftButton", false)
check(layer:IsShown(), "a plain raider: the same, pings are everyone's")
WoW.click(layer, "RightButton", false)
roster({ raid = true, leader = true, units = WoW.group.units })
WoW.enter(B.pingAttack)
WoW.leave(B.pingAttack)
check(tipHas(B.pingAttack, PP.L("RAID_TOOLS_PING_TIP_SPOT", "Clic")), "  its tooltip: a click, the spot")
check(tipHas(B.pingAttack, PP.L("RAID_TOOLS_PING_TIP_TARGET_CLICK", "Maj-clic")), "  Maj-clic, the target")

eq(PP.Settings.SetRaidToolsPingNoTarget("FLOOR"), false, "an unknown choice is refused")
eq(PP.Settings.SetRaidToolsPingNoTarget("SELF"), true, "« sur vous »")
eq(rawget(ParsePartoutDB, "raidToolsPingNoTarget"), "SELF", "  saved")
eq(B.pingOnMyWay:GetAttribute("*macrotext1"), "/ping [@target,exists][@player] 3", "  the target, else the player")
WoW.secureActions = {}
SHIFT = true
WoW.click(B.pingOnMyWay, "LeftButton", false)
SHIFT = false
check(not layer:IsShown(), "  Maj-clic without a target: no layer")
eq(lastAction().macrotext, "/ping [@target,exists][@player] 3", "  the button's own ping")
check(tipHas(B.pingOnMyWay, PP.L("RAID_TOOLS_PING_TIP_TARGET_SELF", "Maj-clic")), "  its tooltip says so")
WoW.click(B.pingOnMyWay, "LeftButton", false)
check(layer:IsShown(), "  a plain click: still the spot")
WoW.click(layer, "RightButton", false)
PP.Settings.SetRaidToolsPingNoTarget("NONE")
eq(B.pingOnMyWay:GetAttribute("*macrotext1"), "/ping [@target,exists] 3", "« rien »: the target only")
SHIFT = true
WoW.click(B.pingOnMyWay, "LeftButton", false)
SHIFT = false
check(not layer:IsShown(), "  Maj-clic: no layer")
check(tipHas(B.pingOnMyWay, PP.L("RAID_TOOLS_PING_TIP_TARGET_NONE", "Maj-clic")), "  its tooltip: nothing without a target")
PP.Settings.SetRaidToolsPingNoTarget("CLICK")
-- The modifier and the swap (#240).
eq(PP.Settings.SetRaidToolsPingModifier("META"), false, "an unknown modifier is refused")
eq(PP.Settings.SetRaidToolsPingModifier("ALT"), true, "Alt chosen")
eq(rawget(ParsePartoutDB, "raidToolsPingModifier"), "ALT", "  saved")
TARGET = true
WoW.secureActions = {}
SHIFT = true
WoW.click(B.pingAttack, "LeftButton", false)
SHIFT = false
check(layer:IsShown(), "  Maj no longer: the layer")
WoW.click(layer, "RightButton", false)
ALT = true
WoW.click(B.pingAttack, "LeftButton", false)
ALT = false
eq(#WoW.secureActions, 1, "  Alt-clic: one ping")
eq(lastAction().macrotext, "/ping [@target,exists] 1", "  on the target")
check(tipHas(B.pingAttack, PP.L("RAID_TOOLS_PING_TIP_TARGET_CLICK", "Alt-clic")), "  the tooltip names Alt-clic")
PP.Settings.SetRaidToolsPingInvert(true)
eq(rawget(ParsePartoutDB, "raidToolsPingInvert"), true, "the swap: saved")
WoW.click(B.pingAttack, "LeftButton", false)
eq(#WoW.secureActions, 2, "  a plain click: the target")
check(not layer:IsShown(), "  no layer")
ALT = true
WoW.click(B.pingAttack, "LeftButton", false)
ALT = false
check(layer:IsShown(), "  Alt-clic: the spot")
WoW.click(layer, "RightButton", false)
check(tipHas(B.pingAttack, PP.L("RAID_TOOLS_PING_TIP_SPOT", "Alt-clic")), "  the tooltip: Alt-clic, the spot")
check(tipHas(B.pingAttack, PP.L("RAID_TOOLS_PING_TIP_TARGET_CLICK", "Clic")), "  a click, the target")
fight()
PP.Settings.SetRaidToolsPingInvert(false)
WoW.click(B.pingAttack, "LeftButton", false)
eq(#WoW.secureActions, 3, "  turned back in a fight: the target until its end")
regen()
WoW.click(B.pingAttack, "LeftButton", false)
check(layer:IsShown(), "  after it: a plain click, the spot")
WoW.click(layer, "RightButton", false)
eq(rawget(ParsePartoutDB, "raidToolsPingInvert"), nil, "  off, the default: not saved")
PP.Settings.SetRaidToolsPingModifier("SHIFT")
eq(rawget(ParsePartoutDB, "raidToolsPingModifier"), nil, "Shift again, the default: not saved")
ParsePartoutDB.raidToolsPingModifier = "META"
eq(PP.Settings.RaidToolsPingModifier(), "SHIFT", "  a hand-edited value reads as the default")
ParsePartoutDB.raidToolsPingModifier = nil
TARGET = false
eq(rawget(ParsePartoutDB, "raidToolsPingNoTarget"), nil, "back to the default: not saved")
ParsePartoutDB.raidToolsPingNoTarget = "FLOOR"
eq(PP.Settings.RaidToolsPingNoTarget(), "CLICK", "  a hand-edited value reads as the default")
ParsePartoutDB.raidToolsPingNoTarget = nil
WoW.click(B.pingAttack, "LeftButton", false)
check(layer:IsShown(), "a layer left open...")
PP.Settings.SetRaidToolsPings(false)
check(not layer:IsShown(), "  goes with the pings' section")
PP.Settings.SetRaidToolsPings(true)
TARGET = true
PP.Settings.SetRaidToolsPings(false)
eq(rawget(ParsePartoutDB, "raidToolsPings"), nil, "  off, the default: not saved")
check(not B.pingAttack:IsShown(), "  hidden")
eq(bar:GetWidth(), 528, "  the bar as it was")

-- ===================== The game's keys (#238) =====================
check(not B.mark8.hotkey:IsShown(), "no binding: no key shown")
check(not B.next.hotkey:IsShown(), "Suivante, unbound: nothing either")
KEYS.RAIDTARGET8, KEYS.RAIDTARGETNONE = "SHIFT-1", "SHIFT-0"
WoW.fire("UPDATE_BINDINGS")
check(B.mark8.hotkey:IsShown(), "a binding made: the skull shows it")
eq(B.mark8.hotkey:GetText(), "s:SHIFT-1", "  in its short form")
eq(B.clear.hotkey:GetText(), "s:SHIFT-0", "  Effacer too")
check(not B.mark7.hotkey:IsShown(), "  the cross, unbound: nothing")
fight()
KEYS.RAIDTARGET7 = "SHIFT-2"
WoW.fire("UPDATE_BINDINGS")
eq(B.mark7.hotkey:GetText(), "s:SHIFT-2", "  in combat too")
regen()
PP.Settings.SetRaidToolsKeybinds(false)
eq(rawget(ParsePartoutDB, "raidToolsKeybinds"), false, "turned off: saved")
check(not B.mark8.hotkey:IsShown(), "  the keys hidden")
WoW.fire("UPDATE_BINDINGS")
check(not B.mark8.hotkey:IsShown(), "  and stay hidden at a binding change")
PP.Settings.SetRaidToolsKeybinds(true)
eq(rawget(ParsePartoutDB, "raidToolsKeybinds"), nil, "back on, the default: not saved")
check(B.mark8.hotkey:IsShown(), "  shown again")
KEYS.RAIDTARGET8, KEYS.RAIDTARGETNONE, KEYS.RAIDTARGET7 = nil, nil, nil
WoW.fire("UPDATE_BINDINGS")
check(not B.mark8.hotkey:IsShown(), "a binding removed: gone")

-- ===================== Parse Partout's own keys (#239) =====================
check(BINDING_HEADER_PARSEPARTOUT == "Parse Partout", "Key Bindings: our header")
eq(BINDING_NAME_PARSEPARTOUT_RAID_NEXT, PP.L("RAID_TOOLS_KEY_NEXT"), "  Suivante's name, in French")
eq(BINDING_NAME_PARSEPARTOUT_RAID_PULL, "Barre de raid : le pull (compte à rebours)", "  Pull's")
PP.Settings.SetLanguage("en")
eq(BINDING_NAME_PARSEPARTOUT_RAID_PULL, "Raid bar: the pull (countdown)", "  a language change: English")
PP.Settings.SetLanguage("auto")
local xml = io.open("Bindings.xml"):read("*a")
for _, name in ipairs({ "NEXT", "READY", "PULL" }) do
    check(xml:find('<Binding name="PARSEPARTOUT_RAID_' .. name .. '" category="BINDING_HEADER_PARSEPARTOUT">', 1, true),
        "  Bindings.xml declares " .. name)
end
check(xml:find('ParsePartout.RaidKey("ready")', 1, true), "  Appel's body calls PP.RaidKey")
-- Suivante: the player's key becomes an override that clicks its hidden
-- button by name, a /tm on the unit under the mouse, else the target (#241).
local NK = Live._test.nextKey()
eq(NK:GetName(), Live.NEXT_KEY, "Suivante's key has its own button")
check(not NK:IsShown(), "  hidden")
KEYS.PARSEPARTOUT_RAID_NEXT = "F5"
WoW.fire("UPDATE_BINDINGS")
local o = WoW.overrideBindings.F5
check(o and o.name == Live.NEXT_KEY and o.button == "LeftButton", "a key bound: F5 clicks it")
eq(B.next.hotkey:GetText(), "s:F5", "  its label on Suivante")
local at = Live._test.cursor()
local ORDER = { 8, 7, 5, 6 }                    -- Tools.ORDER, checked above
local mark = ORDER[at]
WoW.secureActions = {}
WoW.pressKey("F5", true)
WoW.pressKey("F5", false)
eq(#WoW.secureActions, 1, "  a press: one action, on the release")
eq(WoW.secureActions[1].macrotext, "/tm [@mouseover,exists][] " .. mark, "  the mark under the mouse, else the target")
eq(Live._test.cursor(), math.min(at + 1, #ORDER), "  then advances, as a click")
eq(NK:GetAttribute("*macrotext1"), "/tm [@mouseover,exists][] " .. ORDER[math.min(at + 1, #ORDER)], "  its macro follows")
TARGET, MOUSEOVER = false, true
at = Live._test.cursor()
WoW.pressKey("F5", true)
WoW.pressKey("F5", false)
eq(Live._test.cursor(), math.min(at + 1, #ORDER), "  no target, a unit under the mouse: advances")
TARGET, MOUSEOVER = false, false
at = Live._test.cursor()
WoW.pressKey("F5", true)
WoW.pressKey("F5", false)
eq(Live._test.cursor(), at, "  neither: no mark, no advance")
TARGET = true
fight()
KEYS.PARSEPARTOUT_RAID_NEXT = "F6"
WoW.fire("UPDATE_BINDINGS")
check(WoW.overrideBindings.F5 and not WoW.overrideBindings.F6, "  rebound in combat: waits")
newChat()
PP.RaidKey("next")
check(newChat()[1] and chatHas(PP.L("RAID_TOOLS_KEY_WAIT"), 1, true), "  the binding's body meanwhile: ready after combat")
regen()
check(WoW.overrideBindings.F6 and not WoW.overrideBindings.F5, "  combat's end: F6 now")
PP.Settings.SetRaidToolsMarks(false)
check(not WoW.overrideBindings.F6, "  the marks off: released")
PP.Settings.SetRaidToolsMarks(true)
check(WoW.overrideBindings.F6, "  back on: set again")
-- Appel and Pull: the key runs the button's click.
calls = {}
PP.RaidKey("ready")
eq(calls[#calls], "ready", "Appel's key: the ready check")
PP.RaidKey("pull")
eq(calls[#calls], "countdown 10", "Pull's key: the countdown")
WoW.fire("START_PLAYER_COUNTDOWN", "Player-1-0000000A", 10, 10, true)
PP.RaidKey("pull")
eq(calls[#calls], "countdown 0", "  again while it runs: cancels")
WoW.fire("CANCEL_PLAYER_COUNTDOWN", "Player-1-0000000A")
PP.Settings.SetRaidToolsPull(false)
local n = #calls
newChat()
PP.RaidKey("pull")
eq(#calls, n, "  its section off: nothing")
check(chatHas(PP.L("RAID_TOOLS_KEY_OFF"), 1, true), "  and a line says so")
PP.Settings.SetRaidToolsPull(true)
KEYS.PARSEPARTOUT_RAID_NEXT = nil
WoW.fire("UPDATE_BINDINGS")
check(not WoW.overrideBindings.F6, "the key unbound: no override left")

-- ===================== Ground markers on a mark's right click (#242) =====================
do
    local skull, clear = B.mark8, B.clear
    local function act() return WoW.secureActions[#WoW.secureActions] end
    TARGET = true
    WoW.secureActions = {}
    WoW.click(skull, "LeftButton", false)
    eq(act().type, "raidtarget", "a left click: the mark")
    WoW.click(skull, "RightButton", false)
    eq(act().type, "worldmarker", "a right click: the ground marker action, no layer")
    check(not layer:IsShown(), "  the client's own placement: our layer stays hidden")
    check(tipHas(skull, PP.L("RAID_TOOLS_GROUND_PLACE")), "  its tooltip: place it")
    check(not skull.placed:IsShown(), "  no gold line: not down")
    GROUND[8] = true
    WoW.fire("RAID_TARGET_UPDATE")
    check(skull.placed:IsShown(), "down (RAID_TARGET_UPDATE): the gold line")
    check(not B.mark6.placed:IsShown(), "  only under its own mark")
    check(tipHas(skull, PP.L("RAID_TOOLS_GROUND_REMOVE")), "  its tooltip: take it up")
    GROUND[8] = WoW.Secret(true)
    WoW.fire("RAID_TARGET_UPDATE")
    check(not skull.placed:IsShown(), "  a secret reads as not down")
    GROUND[8] = true
    fight()
    WoW.fire("RAID_TARGET_UPDATE")
    check(skull.placed:IsShown(), "  in a fight too (a texture)")
    WoW.click(skull, "RightButton", false)
    eq(act().type, "worldmarker", "  the right click works in a fight")
    eq(blocked(), 0, "  nothing blocked")
    regen()
    check(tipHas(clear, PP.L("RAID_TOOLS_CLEAR_RIGHT_GROUND")), "« Effacer »: its right click named")
    WoW.click(clear, "RightButton", false)
    eq(act().type, "worldmarker", "  right: the ground marker action (its clear-all: the attributes above)")
    SHIFT = true
    WoW.click(clear, "LeftButton", false)
    SHIFT = false
    eq(act().type, "raidtarget", "  Shift-left: the mark action (clear-all: the attributes above)")
    -- Off: no right click on a mark, « Effacer »'s right clears marks again.
    PP.Settings.SetRaidToolsGround(false)
    eq(skull:GetAttribute("*type2"), nil, "the ground markers off: no right click on a mark")
    eq(clear:GetAttribute("type2") .. " " .. clear:GetAttribute("action2"), "raidtarget clear-all", "  « Effacer »'s right: every mark, as before")
    check(not skull.placed:IsShown(), "  no gold line")
    check(not tipHas(skull, PP.L("RAID_TOOLS_GROUND_REMOVE")) and not tipHas(skull, PP.L("RAID_TOOLS_GROUND_PLACE")),
        "  the tooltip without it")
    check(tipHas(clear, PP.L("RAID_TOOLS_CLEAR_RIGHT_MARKS")), "  « Effacer »'s tooltip says so")
    n = #WoW.secureActions
    WoW.click(skull, "RightButton", false)
    eq(#WoW.secureActions, n, "  a right click on a mark: nothing")
    PP.Settings.SetRaidToolsGround(true)
    check(skull.placed:IsShown() and skull:GetAttribute("*type2") == "worldmarker", "on again: back")
    GROUND = {}
    WoW.fire("RAID_TARGET_UPDATE")
end

-- ===================== Each mark's own key (#241, M15) =====================
do
    local MK = Live._test.markKeys()
    eq(MK[8]:GetName(), Live.MARK_KEY .. 8, "the skull's key has its own button")
    eq(MK[8]:GetAttribute("*macrotext1"), "/wm [mod:shift,@cursor] 8\n/tm [nomod:shift,@mouseover,exists][nomod:shift] 8",
        "  on the unit under the mouse, else the target; Shift: its ground marker under the mouse (M15c)")
    eq(MK[1]:GetAttribute("*macrotext1"), "/wm [mod:shift,@cursor] 5\n/tm [nomod:shift,@mouseover,exists][nomod:shift] 1",
        "  the star's: its own ground marker, 5")
    PP.Settings.SetRaidToolsGround(false)
    eq(MK[3]:GetAttribute("*macrotext1"), "/tm [@mouseover,exists][] 3", "  the ground markers off: the mark alone")
    PP.Settings.SetRaidToolsGround(true)
    eq(MK[3]:GetAttribute("*macrotext1"), "/wm [mod:shift,@cursor] 3\n/tm [nomod:shift,@mouseover,exists][nomod:shift] 3",
        "  on again: Shift back")
    KEYS.RAIDTARGET8 = "CTRL-8"
    WoW.fire("UPDATE_BINDINGS")
    eq(B.mark8.hotkey:GetText(), "s:CTRL-8", "no key of ours: the game's on the skull")
    KEYS.PARSEPARTOUT_RAID_MARK8 = "F8"
    WoW.fire("UPDATE_BINDINGS")
    eq(B.mark8.hotkey:GetText(), "s:F8", "  ours bound: ours shown")
    local o = WoW.overrideBindings.F8
    check(o and o.name == Live.MARK_KEY .. 8, "  F8 clicks the skull's key")
    WoW.secureActions = {}
    MOUSEOVER = true
    WoW.pressKey("F8", true)
    WoW.pressKey("F8", false)
    MOUSEOVER = false
    eq(#WoW.secureActions, 1, "  a press: one action, on the release")
    eq(WoW.secureActions[1].macrotext, MK[8]:GetAttribute("*macrotext1"), "  its macro")
    eq(WoW.overrideBindings.F8.button, "LeftButton", "  a key without Shift: the left button")
    -- A key the player bound with Shift (Codex on #244): the mark, never the ground.
    KEYS.PARSEPARTOUT_RAID_MARK3 = "SHIFT-F6"
    WoW.fire("UPDATE_BINDINGS")
    eq(WoW.overrideBindings["SHIFT-F6"].button, Live.PLAIN, "Shift-F6 bound to the diamond: its plain button")
    WoW.secureActions = {}
    SHIFT = true
    WoW.pressKey("SHIFT-F6", true)
    WoW.pressKey("SHIFT-F6", false)
    SHIFT = false
    eq(WoW.secureActions[1] and WoW.secureActions[1].macrotext, "/tm [@mouseover,exists][] 3",
        "  pressed (Shift held): the mark alone, no ground marker")
    KEYS.PARSEPARTOUT_RAID_MARK3 = nil
    WoW.fire("UPDATE_BINDINGS")
    check(not WoW.overrideBindings["SHIFT-F6"], "  unbound: released")
    PP.Settings.SetRaidToolsMarks(false)
    check(not WoW.overrideBindings.F8, "  the marks off: released")
    newChat()
    PP.RaidKey("mark8")
    local said = newChat()
    check(#said == 1 and said[1]:find(PP.L("RAID_TOOLS_KEY_OFF"), 1, true), "  the binding's body: off here")
    PP.Settings.SetRaidToolsMarks(true)
    check(WoW.overrideBindings.F8, "  on again: set")
    check(not WoW.overrideBindings.F7 and not WoW.overrideBindings.F5, "  Suivante unbound: a mark's key alone")
    newChat()
    fight()
    PP.Settings.SetRaidTools(false)
    eq(PP.RaidGate.ToolsPending(), true, "  off in a fight with a mark's key: pending")
    local told = newChat()
    check(#told == 1 and told[1]:find(PP.L("RAID_TOOLS_OFF_FIGHT"), 1, true), "  the chat line said (Codex on #244)")
    check(PP.L("RAID_TOOLS_OFF_FIGHT"):find("marques", 1, true), "  it names the marks' keys")
    check(tipHas(Live._test.cover(), PP.L("RAID_TOOLS_OFF_PENDING")), "  the cover's tooltip too")
    regen()
    check(not WoW.overrideBindings.F8, "  released at its end")
    PP.Settings.SetRaidTools(true)
    KEYS.RAIDTARGET8, KEYS.PARSEPARTOUT_RAID_MARK8 = nil, nil
    WoW.fire("UPDATE_BINDINGS")
    check(not WoW.overrideBindings.F8, "  unbound: gone")
    -- Bindings.xml and the names.
    local f = io.open("Bindings.xml", "rb")
    local xml = f:read("*a")
    f:close()
    for m = 1, 8 do
        check(xml:find('name="PARSEPARTOUT_RAID_MARK' .. m .. '"', 1, true)
            and xml:find('ParsePartout.RaidKey("mark' .. m .. '")', 1, true), "Bindings.xml: mark " .. m)
    end
    RAID_TARGET_8 = "Crâne"
    PP.RaidGate.BindingNames()
    eq(BINDING_NAME_PARSEPARTOUT_RAID_MARK8, PP.L("RAID_TOOLS_KEY_MARK", "Crâne"), "  its name, the client's mark name")
    RAID_TARGET_8 = nil
end

-- The bar going away in a fight (Codex on #232): its layer, Suivante's key.
PP.Settings.SetRaidToolsPings(true)
TARGET = false
local group = WoW.group
fight()
WoW.click(B.pingAttack, "LeftButton", false)
check(layer:IsShown(), "a layer armed in a fight...")
roster(nil)
check(not bar:IsShown(), "  the group gone: the bar hides (its driver)")
check(not layer:IsShown(), "  its layer with it, at once")
eq(blocked(), 0, "  nothing blocked")
roster(group)
regen()
KEYS.PARSEPARTOUT_RAID_NEXT = "F7"
WoW.fire("UPDATE_BINDINGS")
fight()
WoW.click(B.pingAttack, "LeftButton", false)
eq(PP.RaidGate.ToolsPending(), false, "on in a fight: nothing pending")
newChat()
PP.Settings.SetRaidTools(false)
check(WoW.overrideBindings.F7 ~= nil, "the bar off in a fight: its key held until the end (protected)")
check(layer:IsShown(), "  an armed layer too")
eq(blocked(), 0, "  nothing tried, nothing blocked")
eq(PP.RaidGate.ToolsPending(), true, "  pending, and the gate says so (Codex on #232)")
local offSaid = false
for _, line in ipairs(WoW.chat) do if line:find(PP.L("RAID_TOOLS_OFF_FIGHT"), 1, true) then offSaid = true end end
check(offSaid, "  a line says what still answers")
local cover0 = Live._test.cover()
check(cover0:IsShown(), "  the bar covered")
check(tipHas(cover0, PP.L("RAID_TOOLS_OFF_PENDING")), "  its tooltip says what still answers")
check(not PP.L("RAID_TOOLS_OFF_PENDING"):find("ne répond plus et", 1, true), "  never 'it no longer responds' alone")
newChat()
Live._test.reconcile()
eq(#newChat(), 0, "  said once, not at every change in the fight")
regen()
check(not WoW.overrideBindings.F7, "  the fight's end: the key released")
check(not layer:IsShown(), "  the layer hidden")
eq(PP.RaidGate.ToolsPending(), false, "  nothing pending any more")
PP.Settings.SetRaidTools(true)
check(WoW.overrideBindings.F7 ~= nil, "  on again: the key back")
KEYS.PARSEPARTOUT_RAID_NEXT = nil
WoW.fire("UPDATE_BINDINGS")
PP.Settings.SetRaidToolsPings(false)
PP.Settings.SetRaidTools(true)
KEYS.PARSEPARTOUT_RAID_NEXT = nil
WoW.fire("UPDATE_BINDINGS")
fight()
PP.Settings.SetRaidTools(false)
eq(PP.RaidGate.ToolsPending(), true, "  no key, no layer: the bar shown alone is pending")
regen()
PP.Settings.SetRaidTools(true)
KEYS.PARSEPARTOUT_RAID_NEXT = "F7"
WoW.fire("UPDATE_BINDINGS")
fight()
roster(nil)
check(not bar:IsShown(), "  the group gone in a fight: the bar hidden")
PP.Settings.SetRaidTools(false)
eq(PP.RaidGate.ToolsPending(), true, "  its key alone still answers: pending")
roster(group)
regen()
eq(PP.RaidGate.ToolsPending(), false, "  the fight's end: nothing")
KEYS.PARSEPARTOUT_RAID_NEXT = nil
WoW.fire("UPDATE_BINDINGS")
PP.Settings.SetRaidTools(true)

-- ===================== Its layout (#233, Apotheca's settings) =====================
local wide0, tall0 = bar:GetWidth(), bar:GetHeight()
eq(tall0, 46, "one row: 46 px tall (7 + 32 + 7)")
eq(PP.Settings.SetRaidToolsOrientation("DIAGONAL"), false, "an unknown direction is refused")
eq(PP.Settings.SetRaidToolsRows(5), false, "  5 rows too")
eq(PP.Settings.SetRaidToolsIconSize(33), false, "  an odd size too (its step is 2)")
eq(PP.Settings.SetRaidToolsIconPadding(-1), false, "  a negative padding too")
check(rawget(ParsePartoutDB, "raidToolsRows") == nil and rawget(ParsePartoutDB, "raidToolsIconSize") == nil,
    "  nothing saved")
eq(PP.Settings.SetRaidToolsOrientation("VERTICAL"), true, "vertical")
eq(rawget(ParsePartoutDB, "raidToolsOrientation"), "VERTICAL", "  saved")
eq(bar:GetWidth(), tall0, "  the bar turned: as wide as it was tall")
eq(bar:GetHeight(), wide0, "  and as tall as it was wide")
eq((Live._test.handle():GetPoint(1)), "TOP", "  the handle on top")
local d1 = Live._test.dividers()[1]
eq(d1:GetWidth() .. "x" .. d1:GetHeight(), "32x9", "  its dividers lie sideways")
eq(select(5, B.mark7:GetPoint(1)), -79, "  the cross under the skull (7 + 28 + 6 + 32 + 6)")
PP.Settings.SetRaidToolsRows(3)
eq(dividers(), 1, "  three columns: the third's one, between Suivante and Appel (#245)")
eq(bar:GetWidth(), 122, "  three icons wide (7 + 3 x 32 + 2 x 6 + 7)")
eq(select(4, B.mark4:GetPoint(1)) - select(4, B.mark8:GetPoint(1)), 38, "  the fifth tops the second column")
PP.Settings.SetRaidToolsOrientation("HORIZONTAL")
eq(rawget(ParsePartoutDB, "raidToolsOrientation"), nil, "horizontal, the default: not saved")
eq((Live._test.handle():GetPoint(1)), "LEFT", "  the handle on the left")
PP.Settings.SetRaidToolsRows(2)
eq(rawget(ParsePartoutDB, "raidToolsRows"), 2, "two rows: saved")
eq(bar:GetWidth() .. "x" .. bar:GetHeight(), "300x84", "  six icons wide, two tall, the second row's two dividers (2 x (9 + 6), #245)")
PP.Settings.SetRaidToolsIconSize(40)
eq(B.mark8:GetWidth(), 40, "size 40: the icons")
eq(B.mark8.frame:GetWidth(), 44, "  their frame with them")
eq(select(4, B.mark8.icon:GetPoint(1)), 4, "  the mark's inset too (3 at 32 px, 4 at 40)")
eq(Live._test.handle():GetWidth(), 35, "  the handle too")
PP.Settings.SetRaidToolsIconPadding(0)
eq(bar:GetWidth(), 313, "padding 0: the icons touch (7 + 35 + 6 + 6 x 40 + 2 x 9 + 7)")
fight()
PP.Settings.SetRaidToolsIconSize(20)
eq(B.mark8:GetWidth(), 40, "in combat: a new size waits")
eq(blocked(), 0, "  nothing refused")
regen()
eq(B.mark8:GetWidth(), 20, "  and comes at the end of combat")
PP.Settings.SetRaidToolsRows(1)
PP.Settings.SetRaidToolsIconSize(32)
PP.Settings.SetRaidToolsIconPadding(6)
eq(bar:GetWidth() .. "x" .. bar:GetHeight(), wide0 .. "x" .. tall0, "back to the defaults: the bar as it was")
check(rawget(ParsePartoutDB, "raidToolsRows") == nil and rawget(ParsePartoutDB, "raidToolsIconSize") == nil
    and rawget(ParsePartoutDB, "raidToolsIconPadding") == nil, "  nothing saved")
ParsePartoutDB.raidToolsIconSize = 33
PP.Settings.SetRaidToolsLock(false)
eq(B.mark8:GetWidth(), 32, "a hand-edited 33: read as the default")
ParsePartoutDB.raidToolsIconSize = nil
eq(PP.Settings.RaidToolsValue("raidToolsIconSize"), 32, "  the accessor: the default unset")
ParsePartoutDB.raidToolsIconSize = 34
eq(PP.Settings.RaidToolsValue("raidToolsIconSize"), 34, "  a size on the step: kept")
ParsePartoutDB.raidToolsIconSize = 62
eq(PP.Settings.RaidToolsValue("raidToolsIconSize"), 32, "  out of range: the default")
ParsePartoutDB.raidToolsIconSize = "big"
eq(PP.Settings.RaidToolsValue("raidToolsIconSize"), 32, "  a string: the default")
ParsePartoutDB.raidToolsRows = {}
eq(PP.Settings.RaidToolsValue("raidToolsRows"), 1, "  a table: the default")
ParsePartoutDB.raidToolsIconSize, ParsePartoutDB.raidToolsRows = nil, nil

-- Never off the screen (Codex on #232): the biggest bar, one column.
local W0, H0 = UIParent:GetWidth(), UIParent:GetHeight()
UIParent:SetSize(1024, 768)
PP.Settings.SetRaidToolsPings(true)
PP.Settings.SetRaidToolsOrientation("VERTICAL")
PP.Settings.SetRaidToolsIconSize(60)
PP.Settings.SetRaidToolsIconPadding(10)
check(bar:GetHeight() <= 768, "the biggest vertical bar fits a 768 screen: " .. bar:GetHeight())
check(select(4, B.mark8:GetPoint(1)) ~= select(4, B.pull:GetPoint(1)), "  in more than one column")
UIParent:SetSize(1024, 2000)
WoW.fire("UI_SCALE_CHANGED")
eq(select(4, B.mark8:GetPoint(1)), select(4, B.pull:GetPoint(1)), "  a taller screen: one column again")
UIParent:SetSize(1024, 768)
WoW.fire("DISPLAY_SIZE_CHANGED")
check(bar:GetHeight() <= 768, "  a smaller display: it fits again")
PP.Settings.SetRaidToolsOrientation("HORIZONTAL")
check(bar:GetWidth() <= 1024, "  horizontal, it fits the width: " .. bar:GetWidth())
PP.Settings.SetRaidToolsPings(false)
PP.Settings.SetRaidToolsIconSize(32)
PP.Settings.SetRaidToolsIconPadding(6)
UIParent:SetSize(W0, H0)

-- ===================== Off: Disable =====================
PP.Settings.SetRaidTools(false)
eq(Live._test.driver(), false, "turned off out of combat: the driver gone")
check(not bar:IsShown(), "  hidden at once")
eq(rawget(ParsePartoutDB, "raidTools"), nil, "  off, the default: not saved")
WoW.fire("START_PLAYER_COUNTDOWN", "Player-1-0000000A", 10, 10, true)
eq(title(B.pull), "Pull 10", "  inert: a countdown isn't followed")
PP.Settings.SetRaidTools(true)
check(bar:IsShown(), "back on: shown")

local cover = Live._test.cover()
check(not cover:IsShown(), "no cover while the bar runs")
fight()
PP.Settings.SetRaidTools(false)
check(bar:IsShown(), "turned off in combat: the bar can't hide yet")
check(cover:IsShown(), "  a cover of ours over it takes its clicks (Codex on #228)")
check(not cover:IsProtected(), "  never protected: shown in combat")
eq(cover:GetFrameStrata(), "HIGH", "  above the bar")
check(cover:IsMouseEnabled(), "  takes the mouse")
local cp, crel, _, cx, cy = cover:GetPoint(1)
eq(table.concat({ cp, cx, cy }, " "), "BOTTOMLEFT 900 300", "  on the bar's place")
eq(cover:GetWidth() .. "x" .. cover:GetHeight(), bar:GetWidth() .. "x" .. bar:GetHeight(), "  its size")
roster(nil)
check(not bar:IsShown() and not cover:IsShown(), "  removed from the raid in that fight: the driver hides the bar, the cover goes too")
roster({ raid = true, leader = true, units = { { guid = "Player-1-0000000A", name = "Brisa Ventclair" } } })
check(bar:IsShown() and cover:IsShown(), "  invited back in it: shown again, covered again")
eq(bar:GetAlpha(), Live.DIM, "  dimmed meanwhile")
check(not B.ready:IsEnabled() and not B.pull:IsEnabled(), "  Appel and Pull disabled at once")
eq(blocked(), 0, "  nothing refused")
regen()
check(not bar:IsShown(), "  the end of combat: hidden")
eq(Live._test.driver(), false, "  its driver gone")
check(not cover:IsShown(), "  the cover gone with it")

PP.Settings.SetRaidTools(true)
fight()
PP.Settings.SetRaidTools(false)
check(cover:IsShown(), "off in one fight: covered")
PP.Settings.SetRaidTools(true)
check(not cover:IsShown(), "  on again in it: uncovered, it answers again")
eq(blocked(), 0, "off then on in one fight: nothing refused")
regen()
check(bar:IsShown() and Live._test.driver(), "  the end of combat: the bar stays, its driver too")
eq(bar:GetAlpha(), 1, "  lit")

fight()
roster(nil)
PP.Settings.SetRaidTools(false)
check(not cover:IsShown(), "off in a fight while the driver hides the bar: no cover over nothing")
roster({ raid = true, leader = true, units = { { guid = "Player-1-0000000A", name = "Brisa Ventclair" } } })
check(bar:IsShown(), "  back in the raid in the same fight: the driver shows it")
check(cover:IsShown(), "  covered at once (Codex on #228)")
roster(nil)
check(not bar:IsShown() and not cover:IsShown(), "  out of the raid again: the bar and its cover hidden")
regen()
roster({ raid = true, leader = true, units = { { guid = "Player-1-0000000A", name = "Brisa Ventclair" } } })
PP.Settings.SetRaidTools(true)

fight()
enter("none", nil)
eq(blocked(), 0, "the raid left in a fight: nothing refused")
regen()
check(not bar:IsShown(), "  the end of combat: hidden")
eq(#PP.Raid.Active(), 0, "  nothing active")
enter("raid", 409)
check(bar:IsShown(), "a raid again: shown")

-- A countdown already running when the bar turns on: read from Blizzard's
-- TimerTracker (Timer.lua), whose START came before our events.
Enum.StartTimerType = Enum.StartTimerType or { PvPBeginTimer = 0, ChallengeModeCountdown = 1, PlayerCountdown = 3 }
local PC = Enum.StartTimerType.PlayerCountdown
PP.Settings.SetRaidTools(false)
WoW.fire("START_PLAYER_COUNTDOWN", "Player-1-0000000B", 10, 10, true)
TimerTracker = { timerList = {
    { type = 0, isFree = false, endTime = GetTime() + 30 },
    { type = PC, isFree = true, endTime = GetTime() + 9 },
    { type = PC, isFree = false, endTime = GetTime() + 6 },
} }
PP.Settings.SetRaidTools(true)
eq(title(B.pull), "Annuler", "on while another's countdown runs: « Annuler »")
WoW.click(B.pull)
eq(calls[#calls], "countdown 0", "  a click cancels it")
WoW.advance(6.1)
eq(title(B.pull), "Pull 10", "  over at its end")
PP.Settings.SetRaidTools(false)
TimerTracker.timerList[3].endTime = GetTime() - 1
TimerTracker.timerList[1].type = WoW.Secret("type")
PP.Settings.SetRaidTools(true)
eq(title(B.pull), "Pull 10", "  an ended, a free, another kind or a secret timer: none")
TimerTracker = nil
PP.Settings.SetRaidTools(false)
PP.Settings.SetRaidTools(true)
eq(title(B.pull), "Pull 10", "  no tracker: none")

-- ===================== Moving it =====================
local handle = Live._test.handle()
handle._scripts.OnDragStart(handle)
check(bar._moving, "the handle drags the bar out of combat")
handle._scripts.OnDragStop(handle)
check(not bar._moving, "  and stops it")
local pos = PP.db.raidToolsPos
check(type(pos) == "table" and pos.point == "CENTER" and pos.y == -200, "  its place saved")
handle._scripts.OnDragStart(handle)
fight()
handle._scripts.OnDragStop(handle)
eq(blocked(), 0, "a drag ending in combat: nothing refused")
check(bar._moving, "  still moving until the end of combat")
regen()
check(not bar._moving, "  stopped at the end of combat")
PP.db.raidToolsPos = nil
handle._scripts.OnDragStart(handle)
WoW.fire("PLAYER_REGEN_DISABLED")     -- its handlers run before the lockdown
WoW.combat = true
check(not bar._moving, "a fight starting mid-drag: the drag stopped before the lockdown")
check(PP.db.raidToolsPos ~= nil, "  its place saved")
eq(blocked(), 0, "  nothing refused")
regen()
PP.Settings.SetRaidToolsLock(true)
handle._scripts.OnDragStart(handle)
check(not bar._moving, "locked: the handle doesn't drag")
PP.Settings.SetRaidToolsLock(false)
fight()
handle._scripts.OnDragStart(handle)
check(not bar._moving, "in combat: no drag")
eq(blocked(), 0, "  not even tried")
regen()

-- ===================== The Options page =====================
local page
for _, p in ipairs(PP.Options._test.pages) do if p.key == "OPTIONS_RAID_TOOLS" then page = p end end
page.frame:Show()
local T = PP.Options._test
-- A dropdown's choices, the chosen one starred; pick() takes one.
local function chosen(dd)
    dd:OpenMenu()
    local out = {}
    for i, it in ipairs(dd._items) do out[i] = (it.selected() and "*" or "") .. it.text end
    dd:CloseMenu()
    WoW.advance(0)
    return table.concat(out, ", ")
end
local function pick(dd, i) dd:OpenMenu(); WoW.pickMenu(dd, i) end
check(T.raidTools:IsVisible(), "the bar's switch on its own page (#233)")
check(T.raidToolsRows:IsVisible() and T.raidToolsIconPadding:IsVisible(), "  its layout too")
eq(chosen(T.raidToolsOrientation), "*Horizontale, Verticale", "  two directions, horizontal by default")
eq(T.raidToolsIconSize.Slider:GetValue(), 32, "  the size slider on 32")
eq(T.raidToolsIconSize.value:GetText(), "32 px", "  its value in px")
T.raidToolsRows.Slider:SetValue(2.4)
eq(rawget(ParsePartoutDB, "raidToolsRows"), 2, "  a slider moved: its step's value saved")
eq(T.raidToolsRows.value:GetText(), "2", "  and shown")
-- The ground markers (#242): their switch under the marks.
check(T.raidToolsGround:IsVisible() and T.raidToolsGround:GetChecked(), "the ground markers: on by default")
T.raidToolsGround:Click()
eq(rawget(ParsePartoutDB, "raidToolsGround"), false, "  unticked: saved off")
eq(B.mark8:GetAttribute("*type2"), nil, "  the bar follows")
T.raidToolsGround:Click()
PP.Settings.SetRaidToolsMarks(false)
check(not T.raidToolsGround:IsEnabled(), "  greyed out with the marks off")
PP.Settings.SetRaidToolsMarks(true)
check(T.raidToolsGround:IsEnabled(), "  back")
-- Off in a fight (Codex on #232): the page says what still answers, until its end.
local pend = PP.L("OPTIONS_RAID_TOOLS_PENDING")
check(not T.raidTools.note:GetText():find(pend, 1, true), "the switch's hint: no pending line")
KEYS.PARSEPARTOUT_RAID_NEXT = "F7"
WoW.fire("UPDATE_BINDINGS")
fight()
PP.Settings.SetRaidTools(false)
check(T.raidTools.note:GetText():find(pend, 1, true), "  off in a fight: the pending line")
regen()
check(not T.raidTools.note:GetText():find(pend, 1, true), "  the fight's end: gone, without a click")
PP.Settings.SetRaidTools(true)
-- The module's own switch, Raid et donjons (Codex on #232): the same.
local pendRaid = PP.L("OPTIONS_RAID_PENDING")
check(not T.raidHelpers.note:GetText():find(pendRaid, 1, true), "the module's hint: no pending line")
newChat()
fight()
PP.Settings.SetRaidHelpers(false)
check(WoW.overrideBindings.F7 ~= nil, "the module off in a fight: Suivante's key still set")
check(T.raidHelpers.note:GetText():find(pendRaid, 1, true), "  its page says so")
local said = false
for _, line in ipairs(newChat()) do if line:find(PP.L("RAID_TOOLS_OFF_FIGHT"), 1, true) then said = true end end
check(said, "  and a chat line")
regen()
check(WoW.overrideBindings.F7 == nil, "  the fight's end: the key released")
check(not T.raidHelpers.note:GetText():find(pendRaid, 1, true), "  the line gone")
PP.Settings.SetRaidHelpers(true)
check(bar:IsShown(), "  on again: the bar back")
KEYS.PARSEPARTOUT_RAID_NEXT = nil
WoW.fire("UPDATE_BINDINGS")
eq(dividers(), 2, "  the bar in two rows: the second row's two dividers (#245)")
T.raidToolsRows.Slider:SetValue(1)
eq(rawget(ParsePartoutDB, "raidToolsRows"), nil, "  back on one, the default: not saved")
ParsePartoutDB.raidToolsIconSize = 33
PP.Options.Refresh()
eq(rawget(ParsePartoutDB, "raidToolsIconSize"), 33, "  a refresh puts a slider back, never writes the setting")
eq(T.raidToolsIconSize.value:GetText(), "32 px", "  and shows what the bar uses (Codex on #232)")
eq(T.raidToolsIconSize.Slider:GetValue(), 32, "  the slider on it too")
ParsePartoutDB.raidToolsIconSize = { 40 }
PP.Options.Refresh()
eq(T.raidToolsIconSize.value:GetText(), "32 px", "  a table: the default, no error")
ParsePartoutDB.raidToolsIconSize = nil
PP.Options.Refresh()
pick(T.raidToolsOrientation, 2)
eq(rawget(ParsePartoutDB, "raidToolsOrientation"), "VERTICAL", "  Verticale clicked: saved")
pick(T.raidToolsOrientation, 1)
check(not T.raidToolsPingNoTarget:IsEnabled(), "  a ping without a target: greyed while the pings are off")
PP.Settings.SetRaidToolsPings(true)
check(T.raidToolsPingNoTarget:IsEnabled(), "  live with them on")
eq(chosen(T.raidToolsPingNoTarget), "*Cliquer l'endroit à signaler, Se place sur vous, Rien", "  three choices, the click layer by default")
pick(T.raidToolsPingNoTarget, 2)
eq(rawget(ParsePartoutDB, "raidToolsPingNoTarget"), "SELF", "  « Se place sur vous » clicked: saved")
pick(T.raidToolsPingNoTarget, 1)
check(T.raidToolsPingModifier:IsEnabled() and chosen(T.raidToolsPingModifier):find("^%*Maj"), "  the target's modifier (#240): Maj-clic by default, live")
pick(T.raidToolsPingModifier, 2)
eq(rawget(ParsePartoutDB, "raidToolsPingModifier"), "CTRL", "  Ctrl-clic clicked: saved")
pick(T.raidToolsPingModifier, 1)
check(T.raidToolsPingInvert:IsEnabled(), "  the swap live")
PP.Settings.SetRaidToolsPings(false)
check(not T.raidToolsPingModifier:IsEnabled() and not T.raidToolsPingInvert:IsEnabled(),
    "  both greyed with the pings off")
check(T.raidTools:GetChecked(), "  checked")
check(T.raidToolsRaid:GetChecked() and not T.raidToolsDungeon:GetChecked() and not T.raidToolsWorld:GetChecked(),
    "  where: raids only, by default")
T.raidToolsWorld:SetChecked(true)
T.raidToolsWorld._scripts.OnClick(T.raidToolsWorld)
eq(rawget(ParsePartoutDB, "raidToolsWorld"), true, "  Monde extérieur ticked: saved")
T.raidToolsWorld:SetChecked(false)
T.raidToolsWorld._scripts.OnClick(T.raidToolsWorld)
eq(rawget(ParsePartoutDB, "raidToolsWorld"), nil, "  unticked: not saved")
eq(chosen(T.raidToolsSeconds), "5 secondes, *10 secondes, 15 secondes", "  three pulls")
PP.Settings.SetRaidTools(false)
check(not T.raidToolsMarks:IsEnabled() and not T.raidToolsLock:IsEnabled(), "  off: its settings greyed")
check(not T.raidToolsRaid:IsEnabled() and not T.raidToolsWorld:IsEnabled(), "  and where it shows")
check(not T.raidToolsSeconds:IsEnabled(), "  and the pulls")
check(not T.raidToolsRows:IsEnabled() and not T.raidToolsOrientation:IsEnabled(), "  and its layout")
check(not T.raidToolsPingNoTarget:IsEnabled(), "  and a ping without a target")
PP.Settings.SetRaidTools(true)
check(T.raidToolsMarks:IsEnabled() and T.raidToolsSeconds:IsEnabled(), "  on: live")
PP.Settings.SetRaidToolsPull(false)
check(not T.raidToolsSeconds:IsEnabled(), "  the pull off: its seconds greyed")
PP.Settings.SetRaidToolsPull(true)
PP.Settings.SetRaidHelpers(false)
check(not T.raidTools:IsEnabled(), "  the module off: the bar's switch greyed")
check(not bar:IsShown(), "  and the bar gone")
PP.Settings.SetRaidHelpers(true)
page.frame:Hide()

-- Apply reaches only a feature that is on.
local applied = 0
PP._raidNs.Feature({ key = "idle", Enable = function() end, Disable = function() end,
    Apply = function() applied = applied + 1 end })
PP.Settings.SetLanguage("en")
PP.Settings.SetLanguage("fr")
eq(applied, 0, "a language change: Apply never reaches a feature that is off")

eq(loads, 1, "all along: loaded once")
done("test_raid_tools")
