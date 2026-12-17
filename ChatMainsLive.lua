-- ChatMainsLive.lua: the mains in chat on the client (#63, step E of #5,
-- docs/MAINS-IN-CHAT.md). Two filters of Blizzard's (ChatFrameFilters.lua):
-- a sender-name filter for the lines with a sender, a message filter for the
-- presence lines on CHAT_MSG_SYSTEM. Both are registered while the switch
-- `chatMains` is on and removed when it turns off: off is inert. Every value
-- read is checked for secrecy first; nothing is saved.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local ChatMains = PP.ChatMains
local Live = {}
PP.ChatMainsLive = Live

local function plain(v) return not API.IsSecret(v) end
function Live.On() return PP.db ~= nil and PP.db.chatMains == true end
local function colors() return rawget(_G, "RAID_CLASS_COLORS") end

-- The directory's model: Roster keeps one only in Parse Partout, and drops
-- it on a guild change.
local function model() return PP.Roster.Model() end

-- The sender-name filter (section 3): called as (event, decoratedName,
-- arg1..arg14, discordInfo), arg12 the sender's GUID; a nil keeps the name.
-- Registered only while the switch is on. Only on a current model, as the
-- presence lines: an alt who left before an incomplete read would still show
-- the old household's main (Codex on #184).
function Live.SenderFilter(event, name, ...)
    if not plain(event) or type(event) ~= "string" then return nil end
    local events = PP.db.chatMainsWhere == "guild" and ChatMains.GUILD_EVENTS or ChatMains.EVENTS
    if not events[event] then return nil end
    if not plain(name) or type(name) ~= "string" or name == "" then return nil end
    local guid = select(12, ...)
    if not plain(guid) or type(guid) ~= "string" then return nil end   -- A6: secret in raid combat
    local m, why = model()
    if not m or why then return nil end
    local main = ChatMains.MainOf(m, guid, API.PlayerGuid())
    if not main then return nil end
    return ChatMains.Decorate(name, m.charOf[guid], main, PP.db.chatMainsFormat, colors())
end

-- The presence lines' patterns, from the client's own strings, once.
local patterns
local function presencePatterns()
    if not patterns then
        patterns = {}
        for _, key in ipairs({ "ERR_FRIEND_ONLINE_SS", "ERR_FRIEND_OFFLINE_S" }) do
            local pat = ChatMains.PresencePattern(rawget(_G, key))
            if pat then patterns[#patterns + 1] = pat end
        end
    end
    return patterns
end

-- The message filter (section 3): `false` alone leaves the line, `false`
-- and every argument with the new text changes it (F4). Never in a
-- dedicated whisper window, which takes a system line only when its text
-- is exactly the original (F1); only on a current model, the name the
-- line shows being exactly one guildmate's own name (F2).
function Live.PresenceFilter(frame, event, text, ...)
    if not Live.On() or PP.db.chatMainsPresence == false then return false end
    if not plain(text) or type(text) ~= "string" then return false end
    if type(frame) == "table" then
        local private = frame.privateMessageList
        if not plain(private) or private then return false end
    end
    local m, why = model()
    if not m or why then return false end
    local me = API.PlayerGuid()
    local out = ChatMains.Presence(text, presencePatterns(), function(shown)
        local row = PP.Roster.Lookup(shown)
        if not row or PP.Directory.Lower(row.name) ~= PP.Directory.Lower(shown) then return nil end
        local main = ChatMains.MainOf(m, row.guid, me)
        return main and ChatMains.Suffix(main, PP.db.chatMainsFormat, colors()) or nil
    end)
    if out then return false, out, ... end
    return false
end

-- Both filters to match the switch: added when it is on, removed when off.
local registered, missing = false, false
function Live.Sync()
    local util = rawget(_G, "ChatFrameUtil")
    local ok = type(util) == "table" and type(util.AddSenderNameFilter) == "function"
        and type(util.RemoveSenderNameFilter) == "function" and type(util.AddMessageEventFilter) == "function"
        and type(util.RemoveMessageEventFilter) == "function"
    if not ok then
        if Live.On() and not missing then
            missing = true
            API.Fail("chat mains", API.Text("CHATMAINS_MISSING"))
        end
        return
    end
    local want = Live.On()   -- the registries find a filter by its function: a second add or remove does nothing
    if want then
        util.AddSenderNameFilter(Live.SenderFilter)
        util.AddMessageEventFilter("CHAT_MSG_SYSTEM", Live.PresenceFilter)
    else
        util.RemoveSenderNameFilter(Live.SenderFilter)
        util.RemoveMessageEventFilter("CHAT_MSG_SYSTEM", Live.PresenceFilter)
    end
    registered = want
end
function Live.Registered() return registered end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function() Live.Sync() end)
API.RegisterEvents(frame, { "PLAYER_LOGIN" })

Live._test = { reset = function() registered, missing, patterns = false, false, nil end }
