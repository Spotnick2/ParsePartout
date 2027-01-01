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

-- A failure's reason (Codex, #41):
--   - API.Text(key): one the addon writes, a Locale key translated each time
--     it is shown. Failures are mostly recorded while the addon loads, before
--     the saved language is read, so /pp erreurs reads them in the player's
--     language then. Its marker is private, and read raw: no error object
--     carries it, and an error's __index never answers for it (Codex, #41).
--   - anything else: an error, kept as text when recorded (errorText: its
--     tostring, a table raised with error({...}) included).
-- API.Reason gives the text of either and never raises. Before Locale.lua
-- loads, the text is French: everything has its French (#40).
local FALLBACK = { COULD_NOT_REGISTER = "impossible d'enregistrer", REGISTER_REFUSED = "refusé" }
local function text(key)
    return PP.L and PP.L(key) or FALLBACK[key] or key
end
local TEXT = {}
function API.Text(key) return { [TEXT] = key } end
local function isText(v) return type(v) == "table" and rawget(v, TEXT) ~= nil end
-- An error as a string, always: Lua 5.1's tostring passes a __tostring's
-- result through, whatever it is, and lets it raise (Codex, #41).
local function errorText(v)
    local ok, s = pcall(tostring, v)
    if ok and type(s) == "string" then return s end
    return "(" .. type(v) .. ")"
end
function API.Reason(why)
    if isText(why) then return text(rawget(why, TEXT)) end
    return errorText(why)
end

local function report(name, why)
    table.insert(PP.eventFailures, { event = name, why = why })
    API.Print("|cffff6060" .. text("COULD_NOT_REGISTER") .. "|r " .. name .. " (" .. API.Reason(why) .. ")")
end

function API.RegisterEvents(frame, events)
    for _, name in ipairs(events) do
        -- One the frame already has is no refusal: the client answers false
        -- when it's registered again (#82: "could not register
        -- ITEM_DATA_LOAD_RESULT (refused)" on the crafters page's second show).
        local okR, already = pcall(frame.IsEventRegistered, frame, name)
        local ok, registered = true, true
        if not (okR and already) then ok, registered = pcall(frame.RegisterEvent, frame, name) end
        if not ok then report(name, errorText(registered))
        elseif registered == false then report(name, API.Text("REGISTER_REFUSED")) end
    end
end

-- The one place failures are recorded (first error per key), read by
-- /partout failures and the tests. `err`: an error, or API.Text(key) (above).
PP.failures = PP.failures or {}
function API.Fail(key, err)
    if PP.failures[key] == nil then PP.failures[key] = isText(err) and err or errorText(err) end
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

-- Whether another addon is loaded right now; false when the client can't say.
function API.AddOnLoaded(addon)
    local ns = rawget(_G, "C_AddOns")
    local fn = type(ns) == "table" and ns.IsAddOnLoaded or rawget(_G, "IsAddOnLoaded")
    if type(fn) ~= "function" then return false end
    local ok, loaded = pcall(fn, addon)
    return ok and not API.IsSecret(loaded) and loaded == true
end

-- Loads a load-on-demand addon: loaded (true/false) and the client's reason
-- ("MISSING", "DISABLED", ...: measured, docs/ARMORY.md); nil and the error
-- when the call itself raised. "NO_API" when the client has no LoadAddOn.
function API.LoadAddOn(addon)
    local ns = rawget(_G, "C_AddOns")
    local fn = type(ns) == "table" and ns.LoadAddOn or rawget(_G, "LoadAddOn")
    if type(fn) ~= "function" then return false, "NO_API" end
    local ok, loaded, reason = pcall(fn, addon)
    if not ok then return nil, errorText(loaded) end
    if API.IsSecret(loaded) or API.IsSecret(reason) then return false, "SECRET" end
    return loaded == true, type(reason) == "string" and reason or nil
end

-- A profession's name in the client's language, by its SkillLine id, known
-- to the player or not (measured on 71139, all 12: FOREVER-PROBE.md A4); nil
-- when the client can't say.
function API.SkillLineName(id)
    local ns = rawget(_G, "C_TradeSkillUI")
    local fn = type(ns) == "table" and ns.GetTradeSkillDisplayName
    if type(fn) ~= "function" then return nil end
    local ok, name = pcall(fn, id)
    if not ok or API.IsSecret(name) or type(name) ~= "string" or name == "" then return nil end
    return name
end

function API.InCombat()
    local fn = rawget(_G, "InCombatLockdown")
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn)
    return ok and not API.IsSecret(v) and v == true
end

-- The player's full name, "First Surname". GuildSpy's API.PlayerFullName
-- (from AltStable, measured on 70009+): the surname is UnitName's SECOND
-- return, the slot documented as the realm; a first return that already has
-- a space is a whole name.
-- The player's GUID, or nil (absent or secret).
function API.PlayerGuid()
    local fn = rawget(_G, "UnitGUID")
    if type(fn) ~= "function" then return nil end
    local ok, g = pcall(fn, "player")
    if not ok or API.IsSecret(g) or type(g) ~= "string" or g == "" then return nil end
    return g
end

-- AltStable's word on a character (its public API, version 1 with the
-- provenance feature; AltStable's docs/PUBLIC-API.md): "self" (scanned on
-- this WoW account), "own-account" (the player's other WoW account, proven
-- by LibAccountSync, held while that character is offline), or nil when it
-- says neither, isn't there, is another version or can't say. Never a
-- dependency. The two kinds differ for the alts (#5, docs/ALTS.md section 1:
-- `altstable` and `altown`; Codex on #178).
function API.AltStableKind(guid)
    local as = rawget(_G, "AltStable")
    if type(as) ~= "table" or as.PUBLIC_API_VERSION ~= 1 then return nil end
    local features = as.PUBLIC_API_FEATURES
    if type(features) ~= "table" or not features.provenance then return nil end
    if type(as.GetCharacterProvenance) ~= "function" then return nil end
    local ok, kind = pcall(as.GetCharacterProvenance, guid)
    if ok and (kind == "self" or kind == "own-account") then return kind end
    return nil
end

-- Whether AltStable says a character is the player's own, either kind.
function API.AltStableOwns(guid)
    return API.AltStableKind(guid) ~= nil
end

-- The player's BattleTag (BNGetInfo's second return), or nil: absent, secret
-- or empty. Compared, never sent or saved (#5).
function API.BattleTag()
    local fn = rawget(_G, "BNGetInfo")
    if type(fn) ~= "function" then return nil end
    local ok, _, tag = pcall(fn)
    if not ok or API.IsSecret(tag) or type(tag) ~= "string" or tag == "" then return nil end
    return tag
end

-- Whether Battle.net says an online character is on the player's own
-- Battle.net account (#5, docs/ALTS.md section 1, measured in PR A, 71427):
-- "match" (its BattleTag is ours), "other" (both readable and different),
-- or nil (unknown: an answer absent, secret or empty, or one whose playerGuid
-- names another character). It answers only while the character is online.
function API.BnetMatch(guid)
    local mine = API.BattleTag()
    local bn = rawget(_G, "C_BattleNet")
    local fn = type(bn) == "table" and bn.GetAccountInfoByGUID
    if not mine or type(fn) ~= "function" or type(guid) ~= "string" then return nil end
    local ok, info = pcall(fn, guid)
    if not ok or API.IsSecret(info) or type(info) ~= "table" then return nil end
    local tag = info.battleTag
    if API.IsSecret(tag) or type(tag) ~= "string" or tag == "" then return nil end
    local game = info.gameAccountInfo
    if type(game) == "table" and not API.IsSecret(game) then
        local pg = game.playerGuid
        if API.IsSecret(pg) then return nil end
        if pg ~= nil and pg ~= guid then return nil end
    end
    if tag == mine then return "match" end
    return "other"
end

-- fn on AltStable's `event` (its RegisterCallback), when its public API is
-- version 1 with `feature`; true once registered. Never a dependency.
function API.AltStableOn(event, feature, fn)
    local as = rawget(_G, "AltStable")
    if type(as) ~= "table" or as.PUBLIC_API_VERSION ~= 1 then return false end
    local features = as.PUBLIC_API_FEATURES
    if type(features) ~= "table" or not features[feature] then return false end
    if type(as.RegisterCallback) ~= "function" then return false end
    return (pcall(as.RegisterCallback, event, fn))
end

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
-- Chat messaging lockdown (an encounter, a restricted instance): nothing
-- leaves. True when the client says so or can't say (secret, error).
function API.ChatLockdown()
    local ci = rawget(_G, "C_ChatInfo")
    local fn = type(ci) == "table" and ci.InChatMessagingLockdown
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn)
    if not ok or API.IsSecret(v) then return true end
    return v == true
end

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

-- The guild club's member with this GUID, as Blizzard's roster builds its
-- right-click menu's data (Blizzard_Communities/CommunitiesMemberList.lua:
-- 723-756): nil when the club or the member can't be read, a secret among
-- them too (in combat in an instance, #46).
local function clubMemberData(guid, owner)
    local club = rawget(_G, "C_Club")
    if type(club) ~= "table" or not club.GetGuildClubId then return nil end
    local clubId = club.GetGuildClubId()
    if API.IsSecret(clubId) or clubId == nil then return nil end
    local info = club.GetClubInfo(clubId)
    if API.IsSecret(info) or type(info) ~= "table" then return nil end
    local ids = club.GetClubMembers(clubId)
    if API.IsSecret(ids) or type(ids) ~= "table" then return nil end
    for _, memberId in ipairs(ids) do
        local m = club.GetMemberInfo(clubId, memberId)
        if API.IsSecret(m) then return nil end
        if type(m) == "table" and not API.IsSecret(m.guid) and m.guid == guid
            and not API.IsSecret(m.name) and type(m.name) == "string" then
            local enum = rawget(_G, "Enum")
            local presence = enum and enum.ClubMemberPresence
            return {
                name = m.name, clubMemberInfo = m, clubInfo = info,
                clubPrivileges = club.GetClubPrivileges(clubId),
                clubAssignableRoles = club.GetAssignableRoles(clubId, memberId),
                isSelf = m.isSelf, guid = m.guid,
                isMobile = presence ~= nil and not API.IsSecret(m.presence) and m.presence == presence.OnlineMobile,
                isGuildMember = true, ownerFrame = owner,
            }
        end
    end
    return nil
end

-- Each guild member's professions, by GUID: { { id, name }, ... } (one or
-- two, in the club's order), from the guild club's member info
-- (profession1ID/Name, profession2ID/Name: measured by GuildSpy on 70338 for
-- every member, offline ones too, its docs/FOREVER-PROBE.md 9 and 13-17).
-- The names are the client's own (its language). No skill: C_Club says 1 for
-- everyone, and the server has nothing better. {} when the club can't be read.
-- nil while its data is secret: in combat in an instance, the member list is
-- a secret table (Bugsy, 71139, #46), a secret keeping its type. The caller
-- keeps what it had. A secret profession only drops that profession.
-- Second return: each member's race id, by GUID (`race`, #73), read the same
-- way; a secret or missing one is left out.
-- Third return: the GUIDs read with nothing secret left out, { [guid] = true };
-- fourth, true when a secret was left out of someone.
function API.ClubProfessions()
    local out, races = {}, {}
    local club = rawget(_G, "C_Club")
    if type(club) ~= "table" or type(club.GetGuildClubId) ~= "function" then return out, races end
    local ok, clubId = pcall(club.GetGuildClubId)
    if not ok or API.IsSecret(clubId) or clubId == nil then return out, races end
    local okIds, ids = pcall(club.GetClubMembers, clubId)
    if okIds and API.IsSecret(ids) then return nil end
    if not okIds or type(ids) ~= "table" then return out, races end
    local members, hidden = {}, false
    for _, memberId in ipairs(ids) do
        local okInfo, m = pcall(club.GetMemberInfo, clubId, memberId)
        if okInfo and API.IsSecret(m) then return nil end
        local guid   -- never truth-tested before IsSecret: a secret throws on a test
        if okInfo and type(m) == "table" then guid = m.guid end
        if API.IsSecret(guid) then return nil end
        if type(guid) == "string" then
            local list, seen, clear = {}, {}, true
            for slot = 1, 2 do
                local id, name = m["profession" .. slot .. "ID"], m["profession" .. slot .. "Name"]
                if API.IsSecret(id) or API.IsSecret(name) then
                    clear = false
                elseif type(id) == "number"
                    and type(name) == "string" and name ~= "" and not seen[id] then
                    seen[id] = true
                    list[#list + 1] = { id = id, name = name }
                end
            end
            if #list > 0 then out[guid] = list end
            local race = m.race
            if API.IsSecret(race) then clear = false elseif type(race) == "number" then races[guid] = race end
            if clear then members[guid] = true else hidden = true end
        end
    end
    return out, races, members, hidden
end

-- A race id's name in the client's language (C_CreatureInfo.GetRaceInfo's
-- raceName), or nil. Kept once asked, a miss too (false): the client's race
-- table doesn't change in a session. A raise or a secret isn't kept.
local raceNames = {}
function API.RaceName(id)
    if type(id) ~= "number" then return nil end
    if raceNames[id] ~= nil then return raceNames[id] or nil end
    local ci = rawget(_G, "C_CreatureInfo")
    if type(ci) ~= "table" or type(ci.GetRaceInfo) ~= "function" then return nil end
    local ok, info = pcall(ci.GetRaceInfo, id)
    if not ok or API.IsSecret(info) then return nil end
    local name = type(info) == "table" and info.raceName
    if API.IsSecret(name) then return nil end
    raceNames[id] = type(name) == "string" and name ~= "" and name or false
    return raceNames[id] or nil
end

-- Blizzard's own right-click menu for a guild member: the roster's
-- (COMMUNITIES_GUILD_MEMBER) with the club's data, else the chat name's
-- (FRIEND, FRIEND_OFFLINE). Whisper, invite, ignore, copy the name: the
-- client's own buttons. False when no menu opened (reported to /pp erreurs).
function API.MemberMenu(name, guid, online, owner)
    local open = rawget(_G, "UnitPopup_OpenMenu")
    if type(open) ~= "function" or type(name) ~= "string" then return false end
    local okData, data = pcall(clubMemberData, guid, owner)
    local which = "COMMUNITIES_GUILD_MEMBER"
    if not (okData and data) then
        which, data = online and "FRIEND" or "FRIEND_OFFLINE", { name = name, guid = guid }
    end
    local ok, err = pcall(open, which, data)
    if not ok then API.Fail("member menu", err) end
    return ok
end

--------------------------------------------------------------------------------
-- Links and the chat box (#136, docs/CRAFTERS-CHAT.md section 3)
--------------------------------------------------------------------------------

-- A plain string the client gave, or nil (absent, secret, empty).
local function plainText(v)
    if API.IsSecret(v) or type(v) ~= "string" or v == "" then return nil end
    return v
end

-- Whether the click's modifiers are the player's binding for an action
-- ("CHATLINK", "DRESSUP"): false when the client can't say.
function API.ModifiedClick(action)
    local fn = rawget(_G, "IsModifiedClick")
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn, action)
    return ok and not API.IsSecret(v) and v == true
end

-- An item's link, or nil while the client doesn't hold the item (a name on
-- screen doesn't prove the link is ready: Codex F10).
function API.ItemLink(id)
    local ci = rawget(_G, "C_Item")
    local fn = type(ci) == "table" and ci.GetItemInfo
    if type(fn) ~= "function" or type(id) ~= "number" then return nil end
    local ok, _, link = pcall(fn, "item:" .. id)
    return ok and plainText(link) or nil
end

-- A spell's link (an enchantment's), or nil.
function API.SpellLink(id)
    local cs = rawget(_G, "C_Spell")
    local fn = type(cs) == "table" and cs.GetSpellLink
    if type(fn) ~= "function" or type(id) ~= "number" then return nil end
    local ok, link = pcall(fn, id)
    return ok and plainText(link) or nil
end

-- A link where a Shift-click puts it: the client's own destinations (the
-- chat box, a focused recipe search). True when it went somewhere.
function API.InsertLink(link)
    local u = rawget(_G, "ChatFrameUtil")
    local fn = type(u) == "table" and u.InsertLink
    if type(fn) ~= "function" or not plainText(link) then return false end
    local ok, v = pcall(fn, link)
    if not ok then API.Fail("chat link", v) end
    return ok and v == true
end

-- In a dungeon, a raid, a battleground or an arena: a "!pp" question isn't
-- answered there (#90). True when the client can't say (secret, error).
function API.InInstance()
    local fn = rawget(_G, "IsInInstance")
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn)
    if not ok or API.IsSecret(v) then return true end
    return v == true
end

-- A whisper (#90's answer), never through ChatThrottleLib: the caller paces
-- them (M3). True when the client took it.
function API.Whisper(text, name)
    local ci = rawget(_G, "C_ChatInfo")
    local fn = type(ci) == "table" and ci.SendChatMessage or rawget(_G, "SendChatMessage")
    if type(fn) ~= "function" or type(text) ~= "string" or type(name) ~= "string" then return false end
    local ok, err = pcall(fn, text, "WHISPER", nil, name)
    if not ok then API.Fail("ask whisper", err) end
    return ok
end

-- The chat's messaging lockdown (C_ChatInfo.InChatMessagingLockdown): true
-- unless it reads a plain false. Absent (an older client): false.
function API.ChatLockdown()
    local ci = rawget(_G, "C_ChatInfo")
    local fn = type(ci) == "table" and ci.InChatMessagingLockdown
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn)
    return not (ok and not API.IsSecret(v) and v == false)
end

-- Whether the player is in a group of that kind now: "RAID", or "PARTY" for a
-- party that isn't a raid (#213). Unreadable: no.
function API.InGroupOf(channel)
    local okR, raid = pcall(IsInRaid)
    if not okR or API.IsSecret(raid) then return false end
    if channel == "RAID" then return raid == true end
    local okG, group = pcall(IsInGroup)
    return channel == "PARTY" and raid ~= true and okG and not API.IsSecret(group) and group == true
end

-- One line to the player's group (#205, the ready check's report): RAID or
-- PARTY only, never GUILD, a channel or a whisper. The lockdown read first.
-- True, or false and why: "channel", "lockdown", "raised" (recorded).
function API.GroupChat(text, channel)
    if channel ~= "RAID" and channel ~= "PARTY" then return false, "channel" end
    if type(text) ~= "string" or text == "" then return false, "channel" end
    if API.ChatLockdown() then return false, "lockdown" end
    local ci = rawget(_G, "C_ChatInfo")
    local fn = type(ci) == "table" and ci.SendChatMessage or rawget(_G, "SendChatMessage")
    if type(fn) ~= "function" then return false, "raised" end
    local ok, err = pcall(fn, text, channel)
    if not ok then
        API.Fail("group chat", err)
        return false, "raised"
    end
    return true
end

-- An item's look in the dressing room (a Ctrl-click).
function API.DressUpLink(link)
    local fn = rawget(_G, "DressUpLink")
    if type(fn) ~= "function" or not plainText(link) then return false end
    local ok, v = pcall(fn, link)
    if not ok then API.Fail("dress up", v) end
    return ok and v ~= false
end

-- A line into the chat box, never anywhere else (Codex F8: InsertLink could
-- fill the macro editor or a search box). An active box gets it at the end of
-- its draft, after a space, never at the caret (Insert would split a draft
-- the caret is inside: Codex on #156), and only if both fit in maxBytes; with
-- none, the main chat frame's box opens with it (an explicit frame:
-- CHAT_FOCUS_OVERRIDE left alone). Nothing is sent. Returns "inserted",
-- "opened", "full", or nil when the client can't.
function API.ShareToChat(text, maxBytes)
    local u = rawget(_G, "ChatFrameUtil")
    if type(u) ~= "table" or type(text) ~= "string" then return nil end
    local box
    if type(u.GetActiveWindow) == "function" then
        local ok, b = pcall(u.GetActiveWindow)
        if ok and not API.IsSecret(b) and type(b) == "table" then box = b end
    end
    if box then
        local okText, draft = pcall(box.GetText, box)
        if not okText or API.IsSecret(draft) then return nil end
        draft = type(draft) == "string" and draft or ""
        local sep = (draft ~= "" and not draft:find("%s$")) and " " or ""
        local whole = draft .. sep .. text
        if #whole > maxBytes then return "full" end
        local ok, err = pcall(box.SetText, box, whole)
        if ok then ok, err = pcall(box.SetCursorPosition, box, #whole) end
        if not ok then API.Fail("chat share", err); return nil end
        return "inserted"
    end
    local frame = rawget(_G, "DEFAULT_CHAT_FRAME")
    if type(u.OpenChat) ~= "function" or type(frame) ~= "table" then return nil end
    local ok, err = pcall(u.OpenChat, text, frame)
    if not ok then API.Fail("chat share", err); return nil end
    return "opened"
end
