-- MyBuffsLive.lua: who is missing a buff the player can cast, at a ready check,
-- on the client (#198, docs/RAID-HELPERS.md 12.2 and 12.3). READY_CHECK, whoever
-- started it, its payload never read. Nothing is sent, said or cast, no field of
-- Blizzard's frame is written.
--
-- While the check is up, and only then, what can change the answer asks for one
-- refresh, at most one every Live.EVERY s, each a full fresh read. A refresh and
-- the ticker belong to their check: one left from an earlier check does nothing.

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local API = PP.API
local Gate = PP.RaidGate
local Report = ns.Report
local MyBuffs = ns.MyBuffs
local KEY = "mybuffs"

local Live = {}
ns.MyBuffsLive = Live

Live.EVERY = 0.5       -- seconds between two reads, at least
Live.TICK = 5          -- and at most, for what runs out
Live.GAP = 8           -- between the panel and what it hangs from
Live.WATCH = { "UNIT_AURA", "GROUP_ROSTER_UPDATE", "UNIT_CONNECTION", "UNIT_FLAGS",
    "ADDON_RESTRICTION_STATE_CHANGED", "READY_CHECK_FINISHED", "GROUP_LEFT",
    "PLAYER_REGEN_DISABLED", "PLAYER_LEAVING_WORLD" }
local ENDS = { READY_CHECK_FINISHED = true, GROUP_LEFT = true, PLAYER_REGEN_DISABLED = true, PLAYER_LEAVING_WORLD = true }

-- A learned spell, any rank: a lower one stays known after a higher one.
local function known(id)
    local ok, v = pcall(C_SpellBook.IsSpellKnown, id)
    return ok and not API.IsSecret(v) and v == true
end

-- What to show now, or nil. The current group, an instance's too: nothing is
-- written to it, so it needn't be the home group (the chat report's rule).
function Live.Read()
    local okR, inRaid = pcall(IsInRaid)
    inRaid = okR and not API.IsSecret(inRaid) and inRaid == true
    local okN, count = pcall(GetNumGroupMembers)
    if not okN or API.IsSecret(count) or type(count) ~= "number" or count < 2 then return nil end
    local _, class = UnitClass("player")
    local buffs = MyBuffs.Mine(class, known, ns.BuffsData)
    if #buffs == 0 then return nil end
    local members = Report.Read(Report.Units(inRaid, count), ns.ReportLive.Reads(), API.IsSecret)
    return MyBuffs.Read(members, buffs, GetTime(), PP.Consumables.SOON)
end

local panel
local check            -- the check it's up for: { act, at, pending }; nil: none
local full = false     -- whether the panel has something to show
local watcher = CreateFrame("Frame")

local function hide()
    check, full = nil, false
    for _, e in ipairs(Live.WATCH) do pcall(watcher.UnregisterEvent, watcher, e) end
    if panel then panel:Hide() end
end

-- A frame's top and bottom on the screen, in one unit whatever its scale.
local function rect(f)
    if type(f) ~= "table" then return nil end
    local top, bottom, scale = f:GetTop(), f:GetBottom(), f:GetEffectiveScale()
    if not (top and bottom and scale) then return nil end
    return top * scale, bottom * scale
end

-- Its place, read again whenever this panel or the consumables' has drawn or
-- gone, so the order the two hear a check in never matters (Codex, F1): the
-- consumables' goes where its own rule says, then ours under the two of them,
-- or above. Under the game's window is the usual place; above it first when the
-- consumables went under. No room on either side: hidden for now, never over
-- the game's buttons or the other panel. Where the player moved it, it stays.
function Live.Place()
    if not (panel and full) then return end
    if ns.ConsumablesRow.PlaceMoved(panel) then panel:Show() return end
    local game, other = rawget(_G, "ReadyCheckFrame"), ns.ConsumablesLive.Shown()
    if other and ns.ConsumablesRow.Moved(other) then other = nil end     -- the player's own place: not followed
    local top, bottom = rect(game)
    panel:ClearAllPoints()
    if not top then                              -- nothing to measure: the usual place
        if type(game) == "table" then panel:SetPoint("TOP", game, "BOTTOM", 0, -Live.GAP)
        else panel:SetPoint("TOP", other or UIParent, other and "BOTTOM" or "CENTER", 0, -Live.GAP) end
        panel:Show()
        return
    end
    local high, low = game, game                 -- the highest and the lowest of the two
    local otherTop, otherBottom = rect(other)
    if otherTop and otherTop > top then high, top = other, otherTop end
    if otherBottom and otherBottom < bottom then low, bottom = other, otherBottom end
    local need = (panel:GetHeight() + Live.GAP) * panel:GetEffectiveScale()
    local screen = rect(UIParent)
    local under = bottom - need >= 0
    local above = not screen or top + need <= screen
    if under and (low == game or not above) then
        panel:SetPoint("TOP", low, "BOTTOM", 0, -Live.GAP)
    elseif above then
        panel:SetPoint("BOTTOM", high, "TOP", 0, Live.GAP)
    else
        panel:Hide()
        return
    end
    panel:Show()
end

local function draw()
    local data = Live.Read()
    full = data ~= nil
    if not data then
        if panel then panel:Hide() end
        return
    end
    if not panel then
        panel = ns.MyBuffsPanel.New(UIParent)
        ns.ConsumablesRow.Handle(panel, "raidMyBuffsPos", Live.Place, hide)
    end
    panel:Draw(data)
    Live.Place()
end

local function refresh(mine)
    if check ~= mine then return end
    if not ns.Current(KEY, mine.act) then return hide() end
    mine.pending, mine.at = false, GetTime()
    draw()
end

local function ask()
    local mine = check
    if not mine or mine.pending then return end
    mine.pending = true
    C_Timer.After(math.max(0, mine.at + Live.EVERY - GetTime()), function() refresh(mine) end)
end

local function show()
    local mine = { act = ns.Activation(KEY) }
    check = mine
    API.RegisterEvents(watcher, Live.WATCH)
    refresh(mine)
    local function tick()
        if check ~= mine then return end
        ask()
        C_Timer.After(Live.TICK, tick)
    end
    C_Timer.After(Live.TICK, tick)
end

-- Another unit's news (a target, a nameplate, a pet) changes nothing here.
local function ours(unit)
    if API.IsSecret(unit) or type(unit) ~= "string" then return true end
    return unit == "player" or unit:find("^raid%d") ~= nil or unit:find("^party%d") ~= nil
end

watcher:SetScript("OnEvent", function(_, event, unit)
    if ENDS[event] then hide() elseif ours(unit) then ask() end
end)

local ready = CreateFrame("Frame")
ready:SetScript("OnEvent", function()
    if Gate.InCombat() then return end
    show()
end)

ns.Feature({
    key = KEY,
    Enable = function() API.RegisterEvents(ready, { "READY_CHECK" }) end,
    Disable = function()
        ready:UnregisterEvent("READY_CHECK")
        hide()
    end,
    Apply = ask,
})

Live._test = { panel = function() return panel end, watcher = watcher, ready = ready }
