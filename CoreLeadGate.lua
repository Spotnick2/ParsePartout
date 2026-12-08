-- CoreLeadGate.lua: Parse Partout's side of the core leads' plugin (#107,
-- docs/CORE-INVITE.md sections 2 and 3). The plugin, ParsePartout_CoreLead, is
-- load-on-demand: this file decides when to load it and tells it when its
-- inputs change. It never loads for a member without a core.
--
-- The start gate: the switch (`coreInvite`) on, Parse Partout's guild
-- (`Roster.Home()`), the newest roster read complete, and the logged-in
-- character's own row in it eligible for a mode: a leader rank ("lead"), or
-- the raider rank with a team ("raider", the person's team). Out of combat,
-- else at PLAYER_REGEN_ENABLED, where the whole gate is read again. Checked at
-- every roster notification and when the switch changes.
--
-- A refused load (disabled, missing) or one that raised is recorded once in
-- /pp erreurs and not tried again this session. Once loaded, every roster
-- notification and switch change calls PP.CoreLead.Refresh(), in either
-- direction: the plugin reads the gate itself and stays inert when it fails.
--
-- Until the plugin does something (#107's PR D), it loads, and its options
-- page shows, only in a dev build: Gate.LIVE turns that off.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local Gate = {}
PP.CoreLeadGate = Gate

-- The contract's version (section 2, "The contract"): one integer, bumped only
-- when what Parse Partout and the plugin call on each other changes.
PP.PLUGIN_API = 1

Gate.ADDON = "ParsePartout_CoreLead"
Gate.LIVE = false

-- "idle", "waiting" (for the end of combat), "loaded" or "refused".
local status = "idle"
local waiter

function Gate.Enabled() return PP.db ~= nil and PP.db.coreInvite ~= false end
function Gate.Available() return Gate.LIVE or PP.IsDev() end
function Gate.Status() return status end

local function plain(v)
    if API.IsSecret(v) or type(v) ~= "string" or v == "" then return nil end
    return v
end

-- The logged-in character's mode, from the newest read when it is complete and
-- Parse Partout's: "lead", "raider" and the team's key, or nil. Its own row's
-- rank decides (not its main's); a raider's team is its person's.
function Gate.Mode()
    if not PP.Roster.Home() or not PP.Roster.CompleteRows() then return nil end
    local guid = plain(UnitGUID("player"))
    local row = guid and PP.Roster.ByGuid(guid)
    if not row then return nil end
    local role = PP.Directory.RoleOf(row.rank, row.rankIndex)
    if role == "leader" then return "lead" end
    if role ~= "raider" then return nil end
    local model = PP.Roster.Model()
    local person = model and model.personOf[guid]
    if person and person.team then return "raider", person.team end
    return nil
end

-- The plugin's Refresh, when it installed one (a PLUGIN_API mismatch installs nothing).
local function refresh()
    local CoreLead = rawget(PP, "CoreLead")
    if type(CoreLead) ~= "table" or type(CoreLead.Refresh) ~= "function" then return end
    local ok, err = pcall(CoreLead.Refresh)
    if not ok then API.Fail("corelead refresh", err) end
end

local function load()
    local loaded, reason = API.LoadAddOn(Gate.ADDON)
    if loaded then
        status = "loaded"
        refresh()
    else
        -- nil: the call raised; false: the client's refusal (MISSING, DISABLED...).
        status = "refused"
        API.Fail("corelead", reason or "?")
    end
end

local function stopWaiting()
    if waiter then waiter:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    if status == "waiting" then status = "idle" end
end

-- Loads the plugin when the gate holds, or tells it what changed.
function Gate.Check()
    if status == "loaded" then return refresh() end
    if status == "refused" then return end
    if not (Gate.Available() and Gate.Enabled() and Gate.Mode()) then return stopWaiting() end
    if API.InCombat() then
        if status == "waiting" then return end
        status = "waiting"
        if not waiter then
            waiter = CreateFrame("Frame")
            waiter:SetScript("OnEvent", function()
                stopWaiting()
                Gate.Check()
            end)
        end
        API.RegisterEvents(waiter, { "PLAYER_REGEN_ENABLED" })
        return
    end
    stopWaiting()
    load()
end

-- The switch changed (Settings.SetCoreInvite): on, the gate is read; off, a
-- loaded plugin goes inert in its Refresh, and a combat wait is dropped.
function Gate.Toggled() Gate.Check() end

PP.Roster.OnChange(function() Gate.Check() end)

Gate._test = {
    reset = function()
        stopWaiting()
        status = "idle"
    end,
}
