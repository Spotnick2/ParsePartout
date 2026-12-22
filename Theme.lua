-- Theme.lua: the addon's look, one choice for every feature that offers two
-- (the owner, 2026-12-21): the game's own (WoW Forever), or the glass.
--
-- ParsePartoutDB.theme: "auto" (the default: the glass when Glass UI itself is
-- loaded and has us follow, else the game's), "forever" or "glass". Parse
-- Partout embeds LibGlass, so the library's presence says nothing: only Glass
-- UI's own table does (GlassUI docs/SUITE.md). Following it, its tint and its
-- accent are used, and followed as they change; otherwise our gold Pearl.
--
-- The raid tools bar and the group board's toast are glass whatever the choice.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local Theme = {}
PP.Theme = Theme

Theme.CHOICES = { "auto", "forever", "glass" }
Theme.GOLD = { 0.91, 0.69, 0.23 }            -- the brand, #e8b03a
Theme.TINT = 0.3                             -- its share of the glass's body
Theme.SMOKE = { 0.04, 0.04, 0.05, 0.75 }     -- behind the glass: read over bright ground
Theme.DEEPER = 0.15                          -- added to Glass UI's own backing, for small text over a bright zone
local MEMBER = "ParsePartout"

function Theme.IsValid(v) return v == "auto" or v == "forever" or v == "glass" end

-- Glass UI's contract, at the one version we know; nil for anything else.
local function suite()
    local g = rawget(_G, "GlassUI")
    local s = type(g) == "table" and rawget(g, "Suite")
    if type(s) ~= "table" or rawget(s, "API") ~= 1 then return nil end
    return s
end
local function ask(s, name, ...)
    local fn = rawget(s, name)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok then return nil end
    return a, b
end

-- Whether Glass UI is there for us: it answers a theme, or it's ready and
-- doesn't list us (yet). A player who turned following off there keeps the game's.
function Theme.Following()
    local s = suite()
    if not s then return false end
    local theme, why = ask(s, "Theme", MEMBER)
    if type(theme) == "table" then return true end
    return why == "unknown" and ask(s, "Ready") == true
end

local preview                 -- the demo's own choice, never saved
function Theme.Preview(choice) preview = choice end

-- "glass" or "forever", and whether the glass is Glass UI's.
function Theme.Now()
    local choice = preview or (PP.db and PP.db.theme) or "auto"
    if choice == "forever" then return "forever", false end
    local follows = Theme.Following()
    if choice == "glass" or follows then return "glass", follows end
    return "forever", false
end

local function color(c, n)
    if type(c) ~= "table" then return nil end
    for i = 1, n do if type(c[i]) ~= "number" then return nil end end
    return c
end

-- The glass's body: its tint and what goes behind it, { r, g, b, a } each.
function Theme.Body()
    local _, follows = Theme.Now()
    local b = follows and ask(suite(), "Body")
    if type(b) == "table" then
        local tint = color(b.tint, 4)
        if not tint and type(b.classShade) == "number" then
            local ok, _, class = pcall(UnitClass, "player")
            local all = rawget(_G, "RAID_CLASS_COLORS")
            local c = ok and not API.IsSecret(class) and type(all) == "table" and all[class]
            if c then tint = { c.r * b.classShade, c.g * b.classShade, c.b * b.classShade, 0.35 } end
        end
        local back = color(b.backing, 4)
        if back then back = { back[1], back[2], back[3], math.min(1, back[4] + Theme.DEEPER) } end
        if tint then return tint, back or Theme.SMOKE end
    end
    local g, t = Theme.GOLD, Theme.TINT
    return { g[1] * t, g[2] * t, g[3] * t, 0.5 }, Theme.SMOKE
end

-- The colour of a rule or a highlight.
function Theme.Accent()
    local _, follows = Theme.Now()
    return follows and color((ask(suite(), "Accent")), 3) or Theme.GOLD
end

-- What the options page says is in use.
function Theme.Text()
    local look, follows = Theme.Now()
    if look == "forever" then return PP.L("THEME_NOW_FOREVER") end
    return PP.L(follows and "THEME_NOW_SUITE" or "THEME_NOW_GLASS")
end

-- The choice, or Glass UI's look, changed: what's up is drawn again.
function Theme.Changed()
    PP.RaidGate.Apply("consumables")
    PP.RaidGate.Apply("mybuffs")
    PP.RaidGate.Apply("lead")
    PP.ConsumablesOwn.Tell()
    PP.Options.Refresh()
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function()
    events:UnregisterEvent("PLAYER_LOGIN")
    local registry = rawget(_G, "EventRegistry")
    if suite() and type(registry) == "table" and type(registry.RegisterCallback) == "function" then
        pcall(registry.RegisterCallback, registry, "GlassUI.Suite.LookChanged", function() Theme.Changed() end, Theme)
    end
end)
API.RegisterEvents(events, { "PLAYER_LOGIN" })
