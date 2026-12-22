-- RealLive.lua: the Tarnished Undermine Real reminder on the client (#201,
-- docs/RAID-HELPERS.md section 11). In a listed dungeon, a boss killed whose
-- Real isn't taken today: from the end of the fight and until it's looted, the
-- currency's icon at the top of the screen in the game's own proc glow, the
-- message under it (the owner, 2026-12-22). It leaves for each fight and comes
-- back after it; a right click hides it, Alt and a left drag move it. Once per boss, WAIT s after the kill,
-- a chat line and a sound. It loots, clicks and sends nothing.
--
-- GlassPearls has the same reminder as text. When its own is on, ours is the
-- icon alone: the chat line and the sound are left to it.

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local API = PP.API
local Gate = PP.RaidGate
local Real = ns.Real
local KEY = "real"

local Live = {}
ns.RealLive = Live

Live.SIZE = 168           -- the owner, 2026-12-22: three times the first, four was too much
Live.TOP = -150            -- under the zone's name and the error lines
Live.GLOW = 1.4            -- the ring's size, times the icon's (the action bars')
Live.INSET = 0.08          -- the icon drawn in by this much a side: the ring's round corners cover its square ones
Live.GAP = 14              -- from the icon to its message,
Live.LEAD = 4              -- ...and from that to the boss
Live.SOUND = 8959          -- SOUNDKIT.RAID_WARNING
Live.ICON = 133799         -- the currency's own (CurrencyTypes), while it can't be read
Live.EVENTS = { "ENCOUNTER_END", "LOOT_READY", "LOOT_OPENED", "LOOT_SLOT_CLEARED", "LOOT_CLOSED",
    "CURRENCY_DISPLAY_UPDATE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }

local fighting, demo = false, false

local function info()
    local ok, i = pcall(C_CurrencyInfo.GetCurrencyInfo, Real.CURRENCY)
    return ok and type(i) == "table" and i or {}
end
local function readable(v, kind) return not API.IsSecret(v) and type(v) == kind and v or nil end

-- The currency's name in the client's language.
local function realName()
    local name = readable(info().name, "string")
    return name and name ~= "" and name or PP.L("RAID_REAL_NAME")
end

-- The character's saved bosses: { done = { [key] = the reset's server time },
-- pending = the ones waiting, for a /reload }.
local function store()
    local all, guid = rawget(PP.db, "raidReals"), API.PlayerGuid() or "?"
    local s = all[guid]
    if type(s) ~= "table" then
        s = {}
        all[guid] = s
    end
    if type(s.done) ~= "table" then s.done = {} end
    if type(s.pending) ~= "table" then s.pending = {} end
    return s
end

-- GlassPearls' own reminder is on (its Pearls/Reals.lua).
function Live.Shared()
    local gp = rawget(_G, "GlassPearls")
    local r = type(gp) == "table" and rawget(gp, "Reals")
    return type(r) == "table" and r.enabled == true
end

local core
core = Real.New({
    data = ns.RealData,
    isSecret = API.IsSecret,
    now = function() return GetTime() end,
    server = function() return GetServerTime() end,
    resetIn = function() return C_DateAndTime.GetSecondsUntilDailyReset() end,
    currency = function() local i = info() return i.quantity, i.maxQuantity end,
    level = function() return UnitLevel("player") end,
    after = function(s, fn) C_Timer.After(s, fn) end,
    store = store,
    changed = function() Live.Draw() end,
    loot = {
        count = function() return GetNumLootItems() end,
        type = function(slot) return GetLootSlotType(slot) end,
        info = function(slot) return GetLootSlotInfo(slot) end,
        sources = function(slot) return GetLootSourceInfo(slot) end,
    },
})
Live.core = core

--------------------------------------------------------------------------------
-- The icon

local frame

local function tooltip()
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")      -- beside it: the message is under it
    GameTooltip:SetText(realName())
    GameTooltip:AddLine(PP.L("RAID_REAL_TIP"), 1, 1, 1, true)
    GameTooltip:AddLine(PP.L("RAID_REAL_HIDE"), 0.6, 0.6, 0.6, true)
    GameTooltip:AddLine(PP.L("RAID_REAL_MOVE"), 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

-- The end of a drag: its place saved, the account's.
local function drop()
    if not frame.moving then return end
    frame.moving = false
    frame:StopMovingOrSizing()
    local x, y = frame:GetLeft(), frame:GetTop()
    if x and y then PP.db.raidRealPos = { x = x, y = y } end
end

local function ensureFrame()
    if frame then return end
    frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(Live.SIZE, Live.SIZE)
    local pos = PP.db.raidRealPos
    if type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number" then
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
    else
        frame:SetPoint("TOP", UIParent, "TOP", 0, Live.TOP)
    end
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:SetFrameStrata("HIGH")
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetAllPoints()
    frame.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    -- The ring the action bars put on a proc: drawn by the game's template,
    -- its loop played by us. Without the template, the icon alone.
    local glow, made = API.SafeFrame("Frame", frame, "ActionButtonSpellAlertTemplate", "ProcLoop")
    if made then
        glow:SetSize(Live.SIZE * Live.GLOW, Live.SIZE * Live.GLOW)
        glow:SetPoint("CENTER")
        glow.ProcStartFlipbook:Hide()
        glow:EnableMouse(false)
        frame.glow = glow
        local inset = Live.SIZE * Live.INSET
        frame.icon:ClearAllPoints()
        frame.icon:SetPoint("TOPLEFT", inset, -inset)
        frame.icon:SetPoint("BOTTOMRIGHT", -inset, inset)
    end
    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    frame.title:SetPoint("TOP", frame, "BOTTOM", 0, -Live.GAP)
    frame.where = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    frame.where:SetPoint("TOP", frame.title, "BOTTOM", 0, -Live.LEAD)
    frame:EnableMouse(true)
    frame:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" or not IsAltKeyDown() then return end
        self.moving = true
        self:StartMoving()
    end)
    frame:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then drop() end
        if button ~= "RightButton" then return end
        demo = false
        core.Dismiss()
    end)
    frame:SetScript("OnEnter", tooltip)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame:SetScript("OnHide", function()
        drop()                                   -- a fight started in the middle of a drag
        if GameTooltip:GetOwner() == frame then GameTooltip:Hide() end
    end)
    frame:Hide()
end

-- The two lines stay on the screen too, wherever the icon is dragged or was
-- saved (Codex on #271): the clamped rectangle holds them.
local function clamp()
    local wide = math.max(frame.title:GetStringWidth(), frame.where:GetStringWidth())
    local side = math.max(0, (wide - Live.SIZE) / 2)
    local under = Live.GAP + frame.title:GetStringHeight() + Live.LEAD + frame.where:GetStringHeight()
    frame:SetClampRectInsets(-side, side, 0, -under)
end

-- The bosses' names, as the client gave them; one restored after a /reload
-- has none.
local function names(list)
    local out, unnamed = {}, 0
    for _, e in ipairs(list) do
        if e.name then out[#out + 1] = e.name else unnamed = unnamed + 1 end
    end
    if unnamed == 1 then out[#out + 1] = PP.L("RAID_REAL_ONE")
    elseif unnamed > 1 then out[#out + 1] = PP.L("RAID_REAL_SOME", unnamed) end
    return table.concat(out, ", ")
end

function Live.Draw()
    local list = demo and { { name = PP.L("RAID_REAL_DEMO") } } or core.Waiting()
    if #list == 0 or fighting then
        if frame and frame:IsShown() then
            if frame.glow then
                frame.glow.ProcLoop:Stop()
                frame.glow:Hide()
            end
            frame:Hide()
        end
        return
    end
    ensureFrame()
    frame.icon:SetTexture(readable(info().iconFileID, "number") or Live.ICON)
    frame.title:SetText(PP.L("RAID_REAL_BIG", realName()))
    frame.where:SetText(PP.L("RAID_REAL_WHERE", names(list)))
    clamp()
    if frame:IsShown() then return end
    frame:Show()
    if frame.glow then
        frame.glow:Show()
        frame.glow.ProcLoop:Play()
    end
end

local function sound()
    local play = rawget(_G, "PlaySound")
    if type(play) == "function" then pcall(play, Live.SOUND, "Master") end
end

-- The chat line and the sound, once per boss, out of combat.
local function tell()
    if fighting then return end
    local list = core.Tell()
    if #list == 0 or Live.Shared() then return end
    API.Print(PP.L("RAID_REAL_CHAT", realName(), names(list)))
    sound()
end

--------------------------------------------------------------------------------
-- The events, only in a listed dungeon

-- GlassPearls' Faster loot can take a row before our handler reads it. It calls
-- its own Reals.BeforeLoot just before its first LootSlot, whatever that
-- pearl's switch: our read follows it there (Codex on #265). A hook stays for
-- the session; outside a listed dungeon the core reads nothing.
local hooked = false
local function hookFasterLoot()
    local gp = rawget(_G, "GlassPearls")
    local r = type(gp) == "table" and rawget(gp, "Reals")
    if hooked or type(r) ~= "table" or type(r.BeforeLoot) ~= "function" then return end
    hooked = true
    hooksecurefunc(r, "BeforeLoot", function() core.Loot() end)
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_REGEN_DISABLED" then
        fighting = true
        Live.Draw()
    elseif event == "PLAYER_REGEN_ENABLED" then
        fighting = false
        Live.Draw()
        tell()
    elseif event == "ENCOUNTER_END" then
        local id, name, _, _, success = ...
        core.Kill(id, name, success)
        C_Timer.After(Real.WAIT + 0.1, tell)     -- off or gone by then, nothing waits
    elseif event == "LOOT_READY" or event == "LOOT_OPENED" then core.Loot()
    elseif event == "LOOT_SLOT_CLEARED" then core.Cleared(...)
    elseif event == "LOOT_CLOSED" then core.Closed()
    elseif event == "CURRENCY_DISPLAY_UPDATE" then core.Gain(...)
    end
end)

ns.Feature({
    key = KEY,
    Enable = function(ctx)
        demo, fighting = false, Gate.InCombat()
        if not core.Enter(ctx.id) then return end
        hookFasterLoot()
        API.RegisterEvents(events, Live.EVENTS)
        tell()
    end,
    Disable = function()
        events:UnregisterAllEvents()
        demo, fighting = false, false
        -- A ghost released after a wipe runs back in: its bosses wait. Out for
        -- good, a last line; turned off, nothing.
        local ok, dead = pcall(UnitIsDeadOrGhost, "player")
        local ghost = ok and not API.IsSecret(dead) and dead == true
        local list = core.Waiting()
        if not ghost and #list > 0 and Gate.Runs(KEY, "party") and not Live.Shared() then
            API.Print(PP.L("RAID_REAL_LEFT", realName(), names(list)))
        end
        core.Leave(ghost)
    end,
    Apply = function() Live.Draw() end,
})

-- /pp demo real (dev builds): the icon on an invented boss, wherever the
-- player is, with its sound at once; again, or a right click, hides it.
PP.Raid.RealDemo = function()
    if fighting or Gate.InCombat() then return false end
    demo = not demo
    Live.Draw()
    if demo then sound() end
    return true
end

Live._test = { frame = function() return frame end, events = events }
