-- The addon's look (Theme.lua, #197's UX pass): automatic, the game's or the
-- glass; Glass UI followed only when it is really there; its tint, its accent
-- and their changes. Glass UI here is a stand-in for its Suite (docs/SUITE.md).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local ANSWER, WHY, READY, LOOK = nil, "unknown", true, "clear"
local function suite()
    return { API = 1,
        Theme = function(who)
            assert(who == "ParsePartout")
            if ANSWER then return ANSWER end
            return nil, WHY
        end,
        Ready = function() return READY end,
        Body = function()
            if LOOK == "class" then return { classShade = 0.5, backing = { 0, 0, 0, 0.35 } } end
            return { tint = { 0.1, 0.2, 0.3, 0.4 }, backing = { 0.5, 0.6, 0.7, 0.8 } }
        end,
        Accent = function() return { 0.65, 0.8, 0.9 } end,
    }
end

GlassUI = { Suite = suite() }
local callbacks = {}
local registry = rawget(_G, "EventRegistry") or {}
EventRegistry = registry
local was = registry.RegisterCallback
registry.RegisterCallback = function(self, event, fn, owner, ...)
    if event == "GlassUI.Suite.LookChanged" then callbacks[#callbacks + 1] = fn return end
    if was then return was(self, event, fn, owner, ...) end
end

local PP = loadAddon()
local T, S = PP.Theme, PP.Settings
local function now() local a, b = T.Now(); return a .. " " .. tostring(b) end

eq(PP.db.theme, "auto", "automatic by default")
eq(rawget(PP.db, "theme"), nil, "  and not saved")
eq(#callbacks, 1, "Glass UI's changes are followed, once")
eq(now(), "glass true", "auto: Glass UI is there and doesn't list us yet: the glass")
READY = false
eq(now(), "forever false", "  not ready: the game's")
READY, WHY = true, "not-following"
eq(now(), "forever false", "  the player turned following off there: the game's")
ANSWER = { name = "pearl", preset = "pearl" }
eq(now(), "glass true", "  it lists us and we follow")
eq(T.Text(), "En ce moment : le verre de Glass UI", "  and the options page says so")

local tint, smoke = T.Body()
eq(table.concat(tint, " ") .. " / " .. table.concat(smoke, " "), "0.1 0.2 0.3 0.4 / 0.5 0.6 0.7 0.95", "body: Glass UI's tint and backing, a little deeper")
eq(T.Accent()[1], 0.65, "  and its accent")
LOOK = "class"
RAID_CLASS_COLORS = rawget(_G, "RAID_CLASS_COLORS") or {}
local _, class = UnitClass("player")
RAID_CLASS_COLORS[class] = { r = 0.2, g = 0.4, b = 0.6 }
eq(T.Body()[2], 0.2, "  its class tint: the player's class, shaded")
LOOK = "clear"

eq(S.SetTheme("forever"), true, "WoW Forever: always the game's")
eq(now(), "forever false", "  even with Glass UI")
eq(T.Accent(), T.GOLD, "  its accent our gold")
eq(S.SetTheme("rose"), false, "an unknown choice is refused")
eq(PP.db.theme, "forever", "  and changes nothing")
S.SetTheme("glass")
eq(now(), "glass true", "glass: Glass UI's when we follow it")
GlassUI = nil
eq(now(), "glass false", "  our own without it")
eq(T.Text(), "En ce moment : le verre de Parse Partout", "  and said")
eq(select(2, T.Body()), T.SMOKE, "  over our smoke")
check(T.Body()[1] > T.Body()[3], "  in gold")
S.SetTheme("auto")
eq(rawget(PP.db, "theme"), nil, "back to automatic: nothing saved")
eq(now(), "forever false", "  LibGlass alone never turns the glass on")

for name, bad in pairs({ ["another API"] = { Suite = { API = 2, Theme = function() return {} end } }, ["no Suite"] = {},
    ["no table"] = 7, ["a Theme that raises"] = { Suite = { API = 1, Theme = function() error("x") end, Ready = function() return true end } } }) do
    GlassUI = bad
    eq(now(), "forever false", "auto: " .. name .. " counts as absent")
end
GlassUI = { Suite = suite() }

-- The demo's own choice.
T.Preview("forever")
eq(now(), "forever false", "preview: over the setting")
T.Preview(nil)
eq(now(), "glass true", "  and gone with it")

-- A change of Glass UI's look redraws what's up; the options page follows.
local redraws, apply = 0, PP.RaidGate.Apply
PP.RaidGate.Apply = function(key) if key == "consumables" then redraws = redraws + 1 end return apply(key) end
callbacks[1]()
eq(redraws, 1, "Glass UI's look changed: drawn again")
S.SetTheme("glass")
eq(redraws, 2, "  as when the player chooses")
PP.Options._test.panel:Show()
local radios = PP.Options._test.themeRadios
eq(#radios, 3, "options: three round buttons")
radios[2]:GetScript("OnClick")(radios[2])
eq(PP.db.theme, "forever", "  a click chooses")
eq(PP.Options._test.themeNow:GetText(), "En ce moment : WoW Forever", "  and the line under them follows")
ParsePartoutDB.theme = "rose"
setmetatable(ParsePartoutDB, nil)
PP._test.ensureDefaults()
eq(rawget(ParsePartoutDB, "theme"), nil, "a saved look this version doesn't know is dropped")

done("test_theme")
