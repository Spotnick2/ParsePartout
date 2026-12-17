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
-- every roster notification and when the switch changes; never while a
-- roster event's read is queued (its notification reads the gate again).
--
-- A refused load (disabled, missing) or one that raised is recorded once in
-- /pp erreurs and not tried again this session. Once loaded, every roster
-- notification and switch change calls PP.CoreLead.Refresh(), in either
-- direction: the plugin reads the gate itself and stays inert when it fails.
--
-- Gate.LIVE: the plugin is offered in a release (PR D, #107). Off, it loads,
-- and its options page shows, only in a dev build.
--
-- /pp meneur opens its page (the Social window's tab) when it has a mode;
-- otherwise it, and /pp erreurs, say where it stands (Gate.StateText): loaded
-- and in which mode, or the first reason it isn't.
--
-- A dev build has a test mode (/pp meneur essai meneur | raider <équipe> |
-- non): the logged-in character counts as that mode whatever its rank, for
-- the session only (never saved), so the owner can see the plugin from any
-- character. Parse Partout and a complete read are still required.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local Gate = {}
PP.CoreLeadGate = Gate

-- The contract's version (section 2, "The contract"): one integer, bumped only
-- when what Parse Partout and the plugin call on each other changes.
PP.PLUGIN_API = 1

Gate.ADDON = "ParsePartout_CoreLead"
Gate.LIVE = true

-- "idle", "waiting" (for the end of combat), "loaded" or "refused" (and the
-- client's reason, or the error).
local status = "idle"
local refusal
local waiter
local trial   -- the test mode: { mode, team }, dev builds only, this session

function Gate.Enabled() return PP.db ~= nil and PP.db.coreInvite ~= false end
function Gate.Available() return Gate.LIVE or PP.IsDev() end
function Gate.Status() return status end

local function plain(v)
    if API.IsSecret(v) or type(v) ~= "string" or v == "" then return nil end
    return v
end

-- The logged-in character's mode, from the newest read when it is complete and
-- Parse Partout's: "lead", "raider" and the team's key, or nil. Its own row's
-- rank decides (not its main's); a raider's team is its person's. In an
-- addon household (#5, F11), a raider's team is its own note's when it names
-- one, else its person's.
function Gate.Mode()
    if not PP.Roster.Home() or not PP.Roster.CompleteRows() then return nil end
    if trial and PP.IsDev() then return trial[1], trial[2] end
    local guid = plain(UnitGUID("player"))
    local row = guid and PP.Roster.ByGuid(guid)
    if not row then return nil end
    local role = PP.Directory.RoleOf(row.rank, row.rankIndex)
    if role == "leader" then return "lead" end
    if role ~= "raider" then return nil end
    local model = PP.Roster.Model()
    local person = model and model.personOf[guid]
    if person and person.household then
        local c = model.charOf and model.charOf[guid]
        local team = c and c.noteTeam or person.team
        if team then return "raider", team end
        return nil
    end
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
        refusal = reason or "?"
        API.Fail("corelead", refusal)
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
    -- A roster event's read is queued (Roster.Changed's second): the newest
    -- read may be out of date (a demotion, a note edited), so the plugin waits
    -- for it, and its notification reads the gate again (Codex, #119).
    if PP.Roster.Pending() then return stopWaiting() end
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

-- Why the gate doesn't hold, the first reason found: a locale key and its
-- argument; nil when it holds.
local function why()
    if not Gate.Enabled() then return "COREINV_WHY_OFF" end
    if not PP.Roster.Home() then return "COREINV_WHY_GUILD" end
    if not PP.Roster.CompleteRows() then return "COREINV_WHY_READ" end
    local guid = plain(UnitGUID("player"))
    local row = guid and PP.Roster.ByGuid(guid)
    if not row then return "COREINV_WHY_ROW" end
    local role = PP.Directory.RoleOf(row.rank, row.rankIndex)
    if role == "raider" and not Gate.Mode() then return "COREINV_WHY_TEAM" end
    if not Gate.Mode() then return "COREINV_WHY_RANK", PP.Annuaire.Esc(row.rank) end
    return nil
end

-- One line for /pp erreurs, in the addon's language; nil where the plugin
-- isn't offered (a release before Gate.LIVE).
function Gate.StateText()
    if not Gate.Available() then return nil end
    if status == "loaded" then
        local CoreLead = rawget(PP, "CoreLead")
        if type(CoreLead) ~= "table" or type(CoreLead.Mode) ~= "function" then return PP.L("COREINV_STATE_MISMATCH") end
        local mode, team = CoreLead.Mode()
        local suffix = (trial and PP.IsDev() and mode) and PP.L("COREINV_TEST_SUFFIX") or ""
        if mode == "lead" then return PP.L("COREINV_STATE_LEAD") .. suffix end
        if mode == "raider" then return PP.L("COREINV_STATE_RAIDER", PP.L("TEAM_" .. tostring(team))) .. suffix end
        return PP.L("COREINV_STATE_INERT")
    end
    if status == "waiting" then return PP.L("COREINV_STATE_WAITING") end
    if status == "refused" then return PP.L("COREINV_STATE_REFUSED", API.Reason(refusal)) end
    local key, arg = why()
    if key then return PP.L(key, arg) end
    return PP.L("COREINV_STATE_PENDING")
end

-- A team's key from what the player typed: its key or its name in either
-- language, any case.
local function teamKey(word)
    for _, t in ipairs(PP.Directory.TEAMS) do
        if word == t.key then return t.key end
        for _, lang in ipairs({ "fr", "en" }) do
            local name = PP.Locale.STRINGS[lang]["TEAM_" .. t.key]
            if name and word == name:lower() then return t.key end
        end
    end
    return nil
end

local TRIAL_WORDS = { essai = true, test = true }
local LEAD_WORDS = { meneur = "lead", lead = "lead", raider = "raider", non = "off", off = "off" }

-- /pp meneur (or lead), arg lowercased: the lines to print. Alone, it opens
-- the page when the plugin has a mode, else says where it stands; the test
-- mode in a dev build.
function Gate.Command(arg)
    local word, what, team = (arg or ""):match("^(%S*)%s*(%S*)%s*(.-)$")
    if word == "" then
        local CoreLead = status == "loaded" and rawget(PP, "CoreLead")
        if type(CoreLead) == "table" and type(CoreLead.Open) == "function" and Gate.Mode() and CoreLead.Mode() then
            local ok, err = pcall(CoreLead.Open)     -- it prints why it can't open
            if ok then return {} end
            API.Fail("corelead open", err)
        end
        return { PP.L("COREINV_STATE", Gate.StateText()) }
    end
    if not (TRIAL_WORDS[word] and PP.IsDev()) then return { PP.L("COREINV_USAGE") } end
    local mode = LEAD_WORDS[what]
    local key = mode == "raider" and teamKey(team) or nil
    if mode == "off" then
        trial = nil
    elseif mode == "lead" then
        trial = { "lead" }
    elseif key then
        trial = { "raider", key }
    else
        return { PP.L("COREINV_USAGE") }
    end
    Gate.Check()
    PP.Options.Refresh()
    local line
    if not trial then
        line = PP.L("COREINV_TEST_OFF")
    elseif trial[1] == "lead" then
        line = PP.L("COREINV_TEST_ON", PP.L("COREINV_TEST_LEAD"))
    else
        line = PP.L("COREINV_TEST_ON", PP.L("COREINV_TEST_RAIDER", PP.L("TEAM_" .. trial[2])))
    end
    return { line, PP.L("COREINV_STATE", Gate.StateText()) }
end

Gate._test = {
    reset = function()
        stopWaiting()
        status, refusal, trial = "idle", nil, nil
    end,
}
