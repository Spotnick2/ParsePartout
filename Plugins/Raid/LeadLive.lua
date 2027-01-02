-- LeadLive.lua: the leader's ready check panel on the client (#205,
-- docs/RAID-HELPERS.md 13.2). In a raid instance, at any READY_CHECK, for
-- whoever may start one. Nothing is sent, no check started or answered.
--
-- The check: its answers swept from GetReadyCheckStatus at READY_CHECK and at
-- each READY_CHECK_CONFIRM (no confirm's payload is read), the members' buffs
-- by one throttled refresh. Its end: READY_CHECK_FINISHED once everyone asked
-- is known to have answered, or its time is up; else its own deadline. A finish
-- that fits neither is another check's (`preempted` isn't read: true was never seen, M2b).
-- Then it's a result, frozen, for this instance and this group: a new check, a
-- group left or joined, the right lost or the feature off drops it.

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local API = PP.API
local Gate = PP.RaidGate
local Report, Lead = ns.Report, ns.Lead
local KEY = "lead"

local Live = {}
ns.LeadLive = Live

Live.EVERY = 0.5       -- seconds between two reads of the buffs, at least
Live.TIME = 35         -- a check's length when the client's can't be read (M6)
Live.GRACE = 2         -- how long before its time a check's end may come
Live.LATE = 10         -- our own deadline, past its time: an end came 3.5 s late (M2b)
local CHECK = { "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED", "UNIT_AURA", "UNIT_CONNECTION", "UNIT_FLAGS",
    "ADDON_RESTRICTION_STATE_CHANGED", "PLAYER_LEAVING_WORLD" }
local KEPT = { "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "GROUP_LEFT", "GROUP_JOINED", "PLAYER_REGEN_DISABLED" }
Live.CHECK, Live.KEPT = CHECK, KEPT

local run              -- the check that runs: { core, at, ends, timed, pending }
local result           -- the last one's data, frozen
local again            -- reads it anew from the same frozen members
local open = false     -- whether the panel may show: closed, it stays so until a new check or /pp appel
local panel
local watcher = CreateFrame("Frame")

local function read(fn, kind, ...)
    local ok, v = pcall(fn, ...)
    if ok and not API.IsSecret(v) and type(v) == kind then return v end
    return nil
end

local function inRaid() return read(IsInRaid, "boolean") == true end

-- Whether the player may start a check: a raid's leader or assistant, a party's leader.
local function may()
    if read(UnitIsGroupLeader, "boolean", "player") then return true end
    return inRaid() and read(UnitIsGroupAssistant, "boolean", "player") == true
end

local function units() return Report.Units(inRaid(), read(GetNumGroupMembers, "number") or 0) end

local function sweep()
    local list = {}
    for i, unit in ipairs(units()) do
        list[i] = { guid = read(UnitGUID, "string", unit), status = read(GetReadyCheckStatus, "string", unit) }
    end
    Lead.Sweep(run.core, list)
end

-- Everyone in the group: Report.Read's members, then who it leaves out, the
-- offline and those it can't read. They're added here alone, so no other
-- reader counts them (Codex, F5).
function Live.Members()
    local all = units()
    local reads = ns.ReportLive.Reads()
    local members, seen = Report.Read(all, reads, API.IsSecret), {}
    for _, m in ipairs(members) do seen[m.unit] = true end
    for _, unit in ipairs(all) do
        if not seen[unit] and read(reads.exists, "boolean", unit) ~= false then
            local full = read(reads.full, "string", unit)
            members[#members + 1] = { unit = unit, full = full, label = full, class = read(reads.class, "string", unit),
                group = read(reads.group, "number", unit), offline = read(reads.connected, "boolean", unit) == false }
        end
    end
    for _, m in ipairs(members) do m.guid = read(UnitGUID, "string", m.unit) end
    return members
end

-- Whether the leader wants a check shown (the options, all by default).
function Live.Wants(key)
    for _, s in ipairs(PP.Settings.RAID_LEAD_SHOWS) do
        if s.key == key then return PP.db[s.setting] ~= false end
    end
    return true
end
local function data(over, mine, members)
    return Lead.Read(mine.core, members, ns.BuffsData.BUFFS, ns.BuffsData.FOOD, over, mine.timed,
        PP.ConsumablesData.FLASKS, Live.Wants)
end

local function show(d)
    if not open then return end
    if not panel then panel = ns.LeadPanel.New(function() open = false end) end
    panel:Draw(d)
    panel:Show()
end

local function listen(list, on)
    if on then API.RegisterEvents(watcher, list) return end
    for _, e in ipairs(list) do pcall(watcher.UnregisterEvent, watcher, e) end
end

local function drop()
    run, result, again, open = nil, nil, nil, false
    listen(CHECK, false)
    listen(KEPT, false)
    if panel then panel:Hide() end
end

local function refresh(mine)
    if run ~= mine then return end
    mine.pending, mine.at = false, GetTime()
    if open then show(data(false, mine, Live.Members())) end     -- closed: nobody's buffs read until it opens
end

local function ask()
    local mine = run
    if not mine or mine.pending then return end
    mine.pending = true
    C_Timer.After(math.max(0, mine.at + Live.EVERY - GetTime()), function() refresh(mine) end)
end

-- One last read of the buffs, then the rows and the counts stay as they are.
local function finish(mine)
    if run ~= mine then return end
    local members = Live.Members()
    -- The same frozen reads, for the checks wanted now (LeadChanged).
    again = function()
        result = data(true, mine, members)
        result.at = mine.hour
    end
    again()
    run = nil
    listen(CHECK, false)
    show(result)
end

local function start(left)
    local timed = not API.IsSecret(left) and type(left) == "number" and left > 0
    if not timed then left = Live.TIME end
    local mine = { core = Lead.New(), ends = GetTime() + left, timed = timed, hour = date("%H:%M") }
    run, open = mine, true
    listen(CHECK, true)
    listen(KEPT, true)
    sweep()
    refresh(mine)
    C_Timer.After(left + Live.LATE, function() finish(mine) end)
end

-- Another unit's news (a target, a nameplate, a pet) changes nothing here.
local function ours(unit)
    if API.IsSecret(unit) or type(unit) ~= "string" then return true end
    return unit == "player" or unit:find("^raid%d") ~= nil or unit:find("^party%d") ~= nil
end

local ON = {}
function ON.READY_CHECK_CONFIRM() sweep(); ask() end
function ON.READY_CHECK_FINISHED()
    local gone = {}
    for _, unit in ipairs(units()) do
        if read(UnitIsConnected, "boolean", unit) == false then gone[read(UnitGUID, "string", unit) or ""] = true end
    end
    if Lead.Answered(run.core, gone) or GetTime() >= run.ends - Live.GRACE then finish(run) end
end
function ON.GROUP_ROSTER_UPDATE()
    if not may() then return drop() end
    if run then sweep(); ask() end
end
ON.PARTY_LEADER_CHANGED = function() if not may() then drop() end end
ON.GROUP_LEFT, ON.GROUP_JOINED, ON.PLAYER_LEAVING_WORLD = drop, drop, drop
function ON.PLAYER_REGEN_DISABLED()
    if run then return drop() end
    open = false
    if panel then panel:Hide() end
end
watcher:SetScript("OnEvent", function(_, event, unit)
    if ON[event] then ON[event]() elseif ours(unit) then ask() end
end)

-- A new check drops the last one, in a fight too, where nothing starts.
local ready = CreateFrame("Frame")
ready:SetScript("OnEvent", function(_, _, _, left)
    drop()
    if not Gate.InCombat() and may() then start(left) end
end)

ns.Feature({
    key = KEY,
    Enable = function() API.RegisterEvents(ready, { "READY_CHECK" }) end,
    Disable = function()
        ready:UnregisterEvent("READY_CHECK")
        drop()
    end,
    Apply = function()                           -- the look or the language: the same data
        if panel and panel:IsShown() then panel:Draw(panel.data) end
    end,
})

-- What the leader wants to see changed (the options): the check that runs, a
-- result from its own reads, or the demo.
PP.Raid.LeadChanged = function()
    if run then refresh(run) elseif again then
        again()
        show(result)
    end
    ns.LeadDemo.Refresh()
end

-- /pp appel: shows the check that runs or the last result, or closes it. False
-- with nothing to show, or in a fight.
PP.Raid.LeadToggle = function()
    if panel and panel:IsShown() then
        open = false
        panel:Hide()
        return true
    end
    if not (run or result) or Gate.InCombat() then return false end
    open = true
    if run then refresh(run) else show(result) end
    return true
end

Live._test = { panel = function() return panel end, watcher = watcher, ready = ready }
