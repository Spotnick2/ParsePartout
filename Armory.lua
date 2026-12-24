-- Armory.lua: the Armory pack's reader (#36, docs/ARMORY.md section 6).
--
-- The pack, ParsePartout_Armory, is its own load-on-demand addon, built from
-- Battle.net's API on the owner's machine (Tools/armory_pack.py). It is loaded
-- the first time the Annuaire shows (after combat, if in combat), and only
-- with the setting `armory` on: its kill switch. It adds to the rows the
-- Annuaire already shows, joined by the Armory id (the GUID's last field, hex),
-- never by name, and never adds a character:
--   - the professions' real skill, the secondaries, a recipe count (tooltip);
--   - the portrait, inside the member's tooltip;
--   - the pack's date in the footer, orange past 15 days, refused past 30.
-- No pack is normal: Parse Partout works as without it.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local L = function(...) return PP.L(...) end
local Armory = {}
PP.Armory = Armory

Armory.PACK = "ParsePartout_Armory"
Armory.FORMAT = 1
Armory.GUILD = 212003            -- the Armory's id for Parse Partout: Tools/armory_pack.json
Armory.TTL = 30 * 86400          -- Blizzard's API terms (2.19): shown no longer than 30 days
Armory.STALE = 15 * 86400        -- a pack is renewed every 14 days at the latest
-- Cooking, First Aid, Fishing: the secondaries, after the primaries, in this order.
Armory.SECONDARIES = { 185, 129, 356 }
local PORTRAITS = "Interface\\AddOns\\ParsePartout_Armory\\Portraits\\64\\"
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
Armory.MASK = MASK               -- the game's round portrait mask (the group toast's too, #75)
-- The files are 64x64 (round, only 64 draws right: probe run #855, A2); in the
-- tooltip they are drawn at 40, the size the probe showed there (A3).
local PORTRAIT = 40
local INSET = 8                  -- from the tooltip's top right corner, and kept below it

local status = "idle"            -- idle, waiting (for the end of combat), loaded, refused
local data                       -- the pack's table, once accepted
local outcome                    -- why it isn't loaded: the client's reason or API.Text
local waiter
-- The surfaces waiting for the end of combat: the Annuaire (Armory.Shown()
-- with no argument, always on) and any other that passed itself, { on, refresh }
-- (the guild crafters, #8). A surface switched off drops out (Armory.Drop).
local waitingFor = {}
local ANNUAIRE = {}

function Armory.Enabled() return PP.db ~= nil and PP.db.armory ~= false end

-- The Armory id in a GUID: its last field, hex ("Player-4395-000A598A" is
-- 678282; measured, porting guide). Nil for anything else.
function Armory.IdOf(guid)
    if API.IsSecret(guid) or type(guid) ~= "string" then return nil end
    local hex = guid:match("^Player%-[^-]+%-(%x+)$")
    return hex and #hex <= 12 and tonumber(hex, 16) or nil
end

-- Why a loaded pack is refused, or nil: its format, its guild, its shape.
local function refusal(d)
    if type(d) ~= "table" or type(d.chars) ~= "table" or type(d.built) ~= "number" then return "ARMORY_NO_DATA" end
    if d.format ~= Armory.FORMAT then return "ARMORY_FORMAT" end
    if d.guild ~= Armory.GUILD then return "ARMORY_GUILD" end
    return nil
end

local function load()
    local loaded, reason = API.LoadAddOn(Armory.PACK)
    if loaded == nil then                   -- the call raised: a failure, unlike a refusal
        API.Fail("armory", reason)
        status, outcome = "refused", reason
    elseif not loaded then                  -- MISSING (not installed), DISABLED...: kept, not failures
        status, outcome = "refused", reason or "?"
    else
        local d = rawget(_G, "ParsePartoutArmoryData")
        local why = refusal(d)
        if why then
            status, outcome = "refused", API.Text(why)
        else
            status, data, outcome = "loaded", d, nil
        end
    end
end

local function stopWaiting()
    if waiter then waiter:UnregisterEvent("PLAYER_REGEN_ENABLED") end
end

-- In combat it waits for the end of it, then loads and redraws.
local function wait()
    status = "waiting"
    if not waiter then
        waiter = CreateFrame("Frame")
        -- Registered only while waiting: Toggled and the reset unregister it.
        waiter:SetScript("OnEvent", function()
            stopWaiting()
            status = "idle"
            local who = waitingFor
            waitingFor = {}
            -- Loaded only for a surface still on (Codex F11).
            local wanted = false
            for s in pairs(who) do
                if s == ANNUAIRE or s.on() then wanted = true end
            end
            if Armory.Enabled() and wanted then
                load()
                PP.Annuaire.Refresh()
                for s in pairs(who) do
                    if s ~= ANNUAIRE and s.on() then
                        local ok, err = pcall(s.refresh)
                        if not ok then API.Fail("armory refresh", err) end
                    end
                end
            end
        end)
    end
    API.RegisterEvents(waiter, { "PLAYER_REGEN_ENABLED" })
end

-- A surface is showing: the Annuaire's Refresh (no argument), or another
-- that passes itself, { on = its switch, refresh = its redraw } (#8). The
-- first time, with the setting on, the pack is loaded, or waited for (in
-- combat). Cheap every other time.
function Armory.Shown(surface)
    if not Armory.Enabled() then return end
    if status == "waiting" then waitingFor[surface or ANNUAIRE] = true; return end
    if status ~= "idle" then return end
    if API.InCombat() then
        waitingFor[surface or ANNUAIRE] = true
        return wait()
    end
    load()
end

-- A surface switched off: it no longer waits; the wait ends with the last one.
function Armory.Drop(surface)
    if not waitingFor[surface] then return end
    waitingFor[surface] = nil
    if status == "waiting" and next(waitingFor) == nil then
        status = "idle"
        stopWaiting()
    end
end

-- The pack's data while it may be shown: the setting on, the pack accepted,
-- and built no more than 30 days ago, checked on every read.
function Armory.Data(now)
    if not Armory.Enabled() or not data then return nil end
    if (now or time()) - data.built > Armory.TTL then return nil end
    return data
end

-- The pack's talent trees (its Talents.lua, #134), or nil: read through the
-- same checks as the characters.
function Armory.Definitions(now)
    local d = Armory.Data(now)
    return d and type(d.talents) == "table" and d.talents or nil
end

-- The guild's raid progress from Warcraft Logs (its Progress.lua, #165), or
-- nil: read through the same checks, and its own age, as a pack can carry an
-- older read (docs/PROGRESS.md). Its shape is checked once a pack.
local progressOf, progressOk
function Armory.Progress(now)
    local d = Armory.Data(now)
    local p = d and d.progress
    if not p then return nil end
    if progressOf ~= p then progressOf, progressOk = p, PP.Progress.Check(p) end
    if not progressOk or (now or time()) - p.at > Armory.TTL then return nil end
    return p
end

-- A character's entry in the pack, by its GUID, or nil.
function Armory.ForGuid(guid, now)
    local d = Armory.Data(now)
    local id = d and Armory.IdOf(guid)
    local e = id and d.chars[id]
    return type(e) == "table" and e or nil
end

local function count(list) return type(list) == "table" and #list or 0 end

-- A character's professions for its tooltip, or nil when the pack has none
-- for it: { { id, name, skill, max, recipes } }. The live list (c.profs, the
-- guild club's) says which primaries it has, the pack adds their skill; a
-- primary only in the pack isn't shown. The pack's secondaries follow, named
-- by the client.
function Armory.Professions(c, now)
    local e = c and Armory.ForGuid(c.guid, now)
    if not e or type(e.p) ~= "table" then return nil end
    local byId = {}
    for _, pr in ipairs(e.p) do
        if type(pr) == "table" and type(pr[1]) == "number" then byId[pr[1]] = pr end
    end
    local out = {}
    for _, live in ipairs(c.profs or {}) do
        local pr = byId[live.id]
        out[#out + 1] = { id = live.id, name = live.name, skill = pr and pr[2], max = pr and pr[3],
                          recipes = pr and count(pr[4]) or 0 }
    end
    for _, id in ipairs(Armory.SECONDARIES) do
        local pr, name = byId[id], API.SkillLineName(id)
        if pr and name then
            out[#out + 1] = { id = id, name = name, skill = pr[2], max = pr[3], recipes = count(pr[4]) }
        end
    end
    return out
end

--------------------------------------------------------------------------------
-- The portrait, inside the tooltip (measured: FOREVER-PROBE.md A2, A3)
--------------------------------------------------------------------------------

local tex, padded

-- OnTooltipCleared fires on SetOwner to a new owner, ClearLines and Hide
-- (measured, A3): the portrait goes with whatever the tooltip shows next, and
-- the padding we set with it (Blizzard resets it only on hide).
function Armory.ClearTip()
    if tex then tex:Hide() end
    if padded then
        padded = false
        pcall(GameTooltip.SetPadding, GameTooltip, 0, 0)
    end
end

local function texture()
    if tex then return tex end
    tex = GameTooltip:CreateTexture(nil, "ARTWORK")
    tex:SetSize(PORTRAIT, PORTRAIT)
    pcall(tex.SetMask, tex, MASK)          -- round, as the game's portraits
    tex:Hide()
    GameTooltip:HookScript("OnTooltipCleared", Armory.ClearTip)
    return tex
end

local function height()
    local ok, h = pcall(GameTooltip.GetHeight, GameTooltip)
    if ok and not API.IsSecret(h) and type(h) == "number" then return h end
end

-- A character's portrait file in the pack, by its GUID, or nil: no pack, the
-- switch off, past 30 days, or none listed (`a`). The group toast's too (#75).
function Armory.PortraitFile(guid, now)
    local e = Armory.ForGuid(guid, now)
    if not (e and e.a == 1) then return nil end
    return PORTRAITS .. Armory.IdOf(guid) .. ".tga"
end

-- Puts c's portrait in the shown tooltip, top right, when the pack lists one
-- (`a`: a missing file can't be told by SetTexture, measured). Its lines keep
-- clear of it (right padding), and a tooltip of a few lines grows to hold it
-- (bottom padding for what it lacks): each SetPadding is followed by a Show,
-- which sizes the tooltip again. Call after the tooltip's Show. True when shown.
function Armory.Portrait(c, now)
    local file = c and Armory.PortraitFile(c.guid, now)
    if not file then return false end
    local t = texture()
    t:SetTexture(file)
    t:ClearAllPoints()
    t:SetPoint("TOPRIGHT", GameTooltip, "TOPRIGHT", -INSET, -INSET)
    padded = pcall(GameTooltip.SetPadding, GameTooltip, PORTRAIT + INSET, 0)
    t:Show()
    GameTooltip:Show()
    local h, need = height(), PORTRAIT + 2 * INSET
    if padded and h and h < need then
        pcall(GameTooltip.SetPadding, GameTooltip, PORTRAIT + INSET, need - h)
        GameTooltip:Show()
    end
    return true
end

--------------------------------------------------------------------------------
-- The footer and /pp erreurs
--------------------------------------------------------------------------------

-- "3 déc." / "Dec 3", in the addon's language.
function Armory.DateText(t)
    local d = date("*t", t)
    return L("MONTH_" .. d.month, d.day)
end

-- The footer's text, or nil: the pack's date; orange past 15 days, refused
-- past 30 (checked on each redraw).
function Armory.FooterText(now)
    if not Armory.Enabled() or not data then return nil end
    local age = (now or time()) - data.built
    local days = math.floor(age / 86400)
    if age > Armory.TTL then return "|cffff6060" .. L("ARMORY_FOOTER_REFUSED", days) .. "|r" end
    if age > Armory.STALE then return "|cffff9933" .. L("ARMORY_FOOTER_OLD", days) .. "|r" end
    return L("ARMORY_FOOTER", Armory.DateText(data.built))
end

local REASONS = { MISSING = "ARMORY_MISSING", DISABLED = "ARMORY_DISABLED" }

-- What became of the pack this session, for /pp erreurs; nil before any try.
function Armory.StateText(now)
    if status == "loaded" then
        local age = (now or time()) - data.built
        if age > Armory.TTL then return L("ARMORY_EXPIRED", math.floor(age / 86400)) end
        return L("ARMORY_LOADED", Armory.DateText(data.built))
    end
    if status == "waiting" then return L("ARMORY_WAITING") end
    if status ~= "refused" then return nil end
    if type(outcome) == "string" and REASONS[outcome] then return L(REASONS[outcome]) end
    if type(outcome) == "string" then return L("ARMORY_NOT_LOADED", outcome) end
    return API.Reason(outcome)
end

-- The setting changed (PP.Settings.SetArmory). Off: a wait is ended, and the
-- redraw clears the footer and hides the Annuaire's tooltip, the only one
-- with a portrait (OnTooltipCleared takes it); nothing is read again. On: the
-- redraw loads the pack if the Annuaire is showing. A pack already loaded
-- stays in memory until /reload (no addon unloads).
function Armory.Toggled()
    if not Armory.Enabled() and status == "waiting" then
        status = "idle"
        waitingFor = {}
        stopWaiting()
    end
    PP.Annuaire.Refresh()
    -- The guild crafters read the pack too (#8): their page redraws.
    if PP.CraftersLive then PP.CraftersLive.Changed("pack") end
end

Armory._test = {
    status = function() return status end,
    reset = function()
        stopWaiting()
        status, data, outcome = "idle", nil, nil
        waitingFor = {}
        if tex then tex:Hide() end
        padded = false
    end,
    texture = function() return tex end,
    padded = function() return padded end,
}
