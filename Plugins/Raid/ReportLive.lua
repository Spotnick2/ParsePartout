-- ReportLive.lua: the ready check's report of missing buffs on the client
-- (#205, docs/RAID-HELPERS.md section 9). Two triggers, one entry point:
--   - READY_CHECK on the client that started it (the bar's « Appel », its
--     key, the raid frame, /readycheck): M16 measured group lines sent from
--     the event arriving, out of an instance; in one, M16b is its first raid
--     night.
--   - the bar's « Buffs » button (ToolsLive), at any time.
-- Before reading anything: the feature active, out of combat, leader or
-- assistant, a home group, auras not secret. Then one read of the group and
-- the lines sent at once on RAID (a raid) or PARTY (a party), the chat
-- lockdown read before each, the first refusal ending them. No queue, timer
-- or retry: nothing is delayed, so nothing goes stale. Never GUILD, a channel
-- or a whisper. Nothing saved.

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local API = PP.API
local Gate = PP.RaidGate
local Report = ns.Report
local Data = ns.BuffsData
local KEY = "report"

local Live = {}
ns.ReportLive = Live

local active = false

function Live.Active() return active end

local function isTrue(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn, ...)
    return ok and not API.IsSecret(v) and v == true
end

local function home()
    return rawget(_G, "LE_PARTY_CATEGORY_HOME") or 1
end

-- Whether the client keeps the auras secret now (in a fight, at a boss).
function Live.AurasSecret()
    local secrets = rawget(_G, "C_Secrets")
    local should = type(secrets) == "table" and secrets.ShouldAurasBeSecret
    if type(should) ~= "function" then return false end
    local ok, v = pcall(should)
    return not ok or API.IsSecret(v) or v == true
end

-- Why a report can't go now, or nil.
local function refusal()
    if not active then return "off" end
    if Gate.InCombat() then return "combat" end
    if not (isTrue(UnitIsGroupLeader, "player") or isTrue(UnitIsGroupAssistant, "player")) then
        return "permission"
    end
    if not isTrue(IsInGroup, home()) then return "group" end
    if Live.AurasSecret() then return "secret" end
    return nil
end

-- The client's reads, for Report.Read (MyBuffsLive.lua's too, #198).
local function group(unit)
    local i = unit:match("^raid(%d+)$")
    if not i then return nil end
    local _, _, sub = GetRaidRosterInfo(tonumber(i))
    return sub
end
local READS = {
    exists = function(u) return UnitExists(u) end,
    connected = function(u) return UnitIsConnected(u) end,
    dead = function(u) return UnitIsDeadOrGhost(u) end,
    feign = function(u) return UnitIsFeignDeath(u) end,
    class = function(u) local _, token = UnitClass(u); return token end,
    visible = function(u) return UnitIsVisible(u) end,
    name = function(u) return (UnitName(u)) end,
    full = function(u) return GetUnitName(u, false) end,
    group = group,
    aura = function(u, i) return C_UnitAuras.GetAuraDataByIndex(u, i, "HELPFUL") end,
}

Live.READS = READS

-- The same reads, with no aura asked for while the client keeps them secret:
-- everyone unknown then.
function Live.Reads()
    if not Live.AurasSecret() then return READS end
    return setmetatable({ aura = function() error("secret") end }, { __index = READS })
end

-- The lines for the group now (tests read them; Post sends them).
function Live.Lines()
    local inRaid = isTrue(IsInRaid, home())
    local okN, count = pcall(GetNumGroupMembers, home())
    if not okN or API.IsSecret(count) or type(count) ~= "number" then count = 0 end
    local members = Report.Read(Report.Units(inRaid, count), READS, API.IsSecret)
    local result = Report.Missing(members, Data.BUFFS, Data.FOOD)
    -- The addon's language, the client's by default (the owner, 2026-12-19).
    return Report.Lines(result, PP.L, inRaid), inRaid and "RAID" or "PARTY"
end

-- The entry point of both triggers ("auto", "manual"). True when every line
-- went out; else false and why, said once in the player's chat.
function Live.Post(trigger)
    local why = refusal()
    local lines, channel
    if not why then
        lines, channel = Live.Lines()
        for _, text in ipairs(lines) do
            local ok, reason = API.GroupChat(text, channel)
            if not ok then why = reason break end
        end
    end
    if why then
        -- The chat refused in a group (M16b's question): kept for /pp erreurs.
        -- A raise is recorded by API.GroupChat itself.
        if why == "lockdown" then API.Fail("raid report", API.Text("RAID_REPORT_REFUSED_lockdown")) end
        API.Print(PP.L("RAID_REPORT_REFUSED_" .. why))
        return false, why
    end
    return true
end

-- READY_CHECK: the lockdown first (the event's payload is secret then), a
-- plain initiator, and the player started it (Blizzard's own test). A check
-- under the lockdown is kept for /pp erreurs (Codex on #249: M16b's raid
-- night must see it), the initiator never read: nothing said in chat, as it
-- may be someone else's.
local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, _, initiator)
    if not active then return end
    if API.ChatLockdown() then
        API.Fail("raid report check", API.Text("RAID_REPORT_SKIPPED_lockdown"))
        return
    end
    if API.IsSecret(initiator) or type(initiator) ~= "string" then return end
    if not isTrue(UnitIsUnit, "player", initiator) then return end
    Live.Post("auto")
end)

-- The bar's « Buffs » shows while the report is active: its layout follows.
local function barChanged()
    local tools = ns.ToolsLive
    if tools and tools.ReportChanged then tools.ReportChanged() end
end

ns.Feature({
    key = KEY,
    Enable = function()
        active = true
        API.RegisterEvents(events, { "READY_CHECK" })
        barChanged()
    end,
    Disable = function()
        active = false
        events:UnregisterEvent("READY_CHECK")
        barChanged()
    end,
})

Live._test = { events = events, refusal = refusal }
