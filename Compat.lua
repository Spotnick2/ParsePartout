-- Compat.lua: the one place this addon touches client APIs that moved, may be
-- absent, or behave differently on WoW: Forever. Everything else calls through
-- ParsePartout.API. Nothing is injected into _G.
--
-- A subset of GlassMail's Compat.lua (itself from GlassChat's, same measured
-- rules); lift more from there when needed rather than rewriting.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = {}
PP.API = API

-- The build this addon was last checked on in game. Bump only after checking
-- again; tests/test_toc.lua pins the same literal. Nothing measured yet: the
-- scaffold targets the newest API dump's build.
PP.MEASURED_ON_BUILD = "1.60.1.70790"

function API.Print(msg)
    print("|cffe8b03aParse Partout|r " .. msg)
end

-- True for a secret value. Such a value may be handed back to the client
-- (SetText) but never compared, concatenated, tostring'd, pattern-matched or
-- truth-tested in Lua.
function API.IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) == true
end

function API.ClientBuild()
    local version, build = GetBuildInfo()
    return tostring(version) .. "." .. tostring(build)
end

-- RegisterEvent throws on an unknown name and returns false on a refusal.
-- Both count as failure, and every failure is reported: a silently missing
-- handler is the bug this exists to prevent.
PP.eventFailures = {}

local function report(name, why)
    table.insert(PP.eventFailures, name .. ": " .. why)
    -- Locale.lua loads after this file; registrations happen once it has.
    local text = PP.L and PP.L("COULD_NOT_REGISTER") or "could not register"
    API.Print("|cffff6060" .. text .. "|r " .. name .. " (" .. why .. ")")
end

function API.RegisterEvents(frame, events)
    for _, name in ipairs(events) do
        local ok, registered = pcall(frame.RegisterEvent, frame, name)
        if not ok then report(name, tostring(registered))
        elseif registered == false then report(name, "refused") end
    end
end

-- The one place failures are recorded (first error per key), read by
-- /partout failures and the tests.
PP.failures = PP.failures or {}
function API.Fail(key, err)
    if PP.failures[key] == nil then PP.failures[key] = tostring(err) end
end

-- A frame from a template, and whether the template really applied: a missing
-- template doesn't throw, it returns a bare frame, so `proof` names a field
-- the template makes (GlassUnitFrames' API.SafeFrame, via GlassMail).
-- `name`, optional, names the frame (UISpecialFrames needs one). A template's
-- parentKey is a region or a frame, a table: never a method.
function API.SafeFrame(ftype, parent, template, proof, name)
    local ok, f = pcall(CreateFrame, ftype, name, parent, template)
    if ok and f then return f, (proof == nil) or type(f[proof]) == "table" end
    return CreateFrame(ftype, name, parent), false
end

-- A field of an addon's TOC, or nil (absent API, error, secret, not a string).
function API.AddOnMeta(addon, field)
    local get = C_AddOns and C_AddOns.GetAddOnMetadata
    if not get then return nil end
    local ok, v = pcall(get, addon, field)
    if not ok or API.IsSecret(v) or type(v) ~= "string" then return nil end
    return v
end

-- An addon's TOC Version, or nil.
function API.AddOnVersion(addon) return API.AddOnMeta(addon, "Version") end

-- The player's full name, "First Surname". GuildSpy's API.PlayerFullName
-- (from AltStable, measured on 70009+): the surname is UnitName's SECOND
-- return, the slot documented as the realm; a first return that already has
-- a space is a whole name.
function API.PlayerFullName()
    local name, second = UnitName("player")
    if type(name) ~= "string" or name == "" or API.IsSecret(name) then return nil end
    if name:find(" ") then return name end
    if type(second) == "string" and second ~= "" and not API.IsSecret(second) then
        return name .. " " .. second
    end
    return name
end

-- The client's level cap (the "Niveau 60 uniquement" filter): the first of
-- GetMaxLevelForPlayerExpansion and GetMaxPlayerLevel that answers a positive
-- number, else 60. GuildSpy's API.LevelCap.
local levelCap
function API.LevelCap()
    if levelCap then return levelCap end
    for _, name in ipairs({ "GetMaxLevelForPlayerExpansion", "GetMaxPlayerLevel" }) do
        local fn = rawget(_G, name)
        if type(fn) == "function" then
            local ok, v = pcall(fn)
            if ok and type(v) == "number" and v > 0 then levelCap = v; return v end
        end
    end
    return 60
end

-- The guild's key: its name. Guild names are unique region-wide and the realm
-- is hidden since the 2026-11-20 hotfix (porting guide; GuildSpy #104).
function API.GuildKey()
    if not IsInGuild() then return nil end
    local name = GetGuildInfo("player")
    if type(name) ~= "string" or name == "" or API.IsSecret(name) then return nil end
    return name
end

-- Asks the server for a fresh roster. The global GuildRoster is gone on
-- Forever; C_GuildInfo.GuildRoster replaces it. It may fire no event when the
-- roster is already loaded (porting guide, 70374): read what's there anyway.
function API.RequestRoster()
    if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end
end

-- The Guild Information text, ONLY from inside the player's click:
-- C_GuildInfo.GetInfoText has HasRestrictions (GetMOTD, the same flag, is
-- blocked from timers and events, GuildSpy). ok, text; ok false when absent,
-- an error or a secret.
function API.GuildInfoTextFromClick()
    local get = C_GuildInfo and C_GuildInfo.GetInfoText
    if not get then return false end
    local ok, text = pcall(get)
    if not ok or API.IsSecret(text) or type(text) ~= "string" then return false end
    return true, text
end
