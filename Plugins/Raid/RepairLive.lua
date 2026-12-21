-- RepairLive.lua: the repair warning on the client (#195, docs/RAID-HELPERS.md
-- section 4). The framework enables it once per raid entry (a loading screen
-- into a raid, raid A to raid B, a /reload inside, the switch turned on
-- inside): one scan, no listener, no polling, nothing saved or sent.
--
-- Below the threshold (`raidRepairThreshold`, 25/50/75 %, strictly below): a
-- large line in the middle of the screen in our own frame (never Blizzard's
-- RaidWarningFrame), a chat line naming the lowest readable item, and the
-- raid warning's sound. In combat at the entry, the alert waits for the end
-- of combat, then the scan runs once; the instance left or the switch turned
-- off before that cancels it (Disable), and raid A then raid B in one fight
-- leaves one wait (Disable then Enable).

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local API = PP.API
local Gate = PP.RaidGate
local Repair = ns.Repair
local KEY = "repair"

local Live = {}
ns.RepairLive = Live

Live.SHOW_SECONDS = 8
Live.SOUND = 8959          -- SOUNDKIT.RAID_WARNING
Live.SLOT_NAMES = { "HEADSLOT", "NECKSLOT", "SHOULDERSLOT", "SHIRTSLOT", "CHESTSLOT", "WAISTSLOT",
    "LEGSSLOT", "FEETSLOT", "WRISTSLOT", "HANDSSLOT", "FINGER0SLOT", "FINGER1SLOT", "TRINKET0SLOT",
    "TRINKET1SLOT", "BACKSLOT", "MAINHANDSLOT", "SECONDARYHANDSLOT", "RANGEDSLOT", "TABARDSLOT" }

local function read(slot) return GetInventoryItemDurability(slot) end

-- What the chat line names: the item's link when the client has it, else the
-- slot's name in the client's language, else its number.
local function itemText(slot)
    local ok, link = pcall(GetInventoryItemLink, "player", slot)
    if ok and not API.IsSecret(link) and type(link) == "string" and link ~= "" then return link end
    return Live.SlotText(slot)
end
Live.ItemText = itemText

-- The slot's name in the client's language, else its number.
function Live.SlotText(slot)
    local name = rawget(_G, Live.SLOT_NAMES[slot] or "")
    if type(name) == "string" and name ~= "" then return name end
    return tostring(slot)
end

-- The big line: a frame of ours, centred above the middle of the screen.
local frame, text, shownAt
local function ensureFrame()
    if frame then return end
    frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(800, 60)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 220)
    frame:SetFrameStrata("HIGH")
    text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    text:SetPoint("CENTER")
    text:SetTextColor(1, 0.3, 0.2)
    frame:Hide()
end

local function hide()
    if frame then frame:Hide() end
    shownAt = nil
end

local function alert(scan)
    local pct = Repair.Percent(scan)
    ensureFrame()
    text:SetText(PP.L("RAID_REPAIR_BIG", pct))
    frame:Show()
    local token = {}
    shownAt = token
    C_Timer.After(Live.SHOW_SECONDS, function()
        if shownAt == token then hide() end
    end)
    API.Print(PP.L("RAID_REPAIR_CHAT", pct, itemText(scan.slot)))
    local play = rawget(_G, "PlaySound")
    if type(play) == "function" then pcall(play, Live.SOUND, "Master") end
end

-- The scan, and the alert when it warns. Returns the scan (tests).
function Live.Run()
    local scan = Repair.Scan(read, API.IsSecret)
    if Repair.Warns(scan, Repair.Threshold(PP.db.raidRepairThreshold)) then alert(scan) end
    return scan
end

local waiter = CreateFrame("Frame")
-- An entry's alert waiting for the end of combat: registered only while it
-- waits, unregistered by Disable, so the event itself is the state.
waiter:SetScript("OnEvent", function()
    waiter:UnregisterEvent("PLAYER_REGEN_ENABLED")
    Live.Run()
end)

ns.Feature({
    key = KEY,
    Enable = function()
        if Gate.InCombat() then
            API.RegisterEvents(waiter, { "PLAYER_REGEN_ENABLED" })
            return
        end
        Live.Run()
    end,
    Disable = function()
        waiter:UnregisterEvent("PLAYER_REGEN_ENABLED")
        hide()
    end,
})

Live._test = { frame = function() return frame, text end }
