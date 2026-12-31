-- AskLive.lua: Ask.lua's core on the client (#90, docs/CRAFTERS-CHAT.md
-- section 5), as Comm.lua builds Hello's: guild chat read only while a
-- command listens (CHAT_MSG_GUILD, its 12th argument the GUID), claims over
-- the transport (PA, Comm.Send; Comm lets our own PA echo through), the
-- answer by a whisper (API.Whisper, paced by the core) or a line of our own
-- (API.Print). Nothing is ever written to guild chat.
--
-- Started at login once the saved settings are read (ParsePartout.lua's
-- start list); every switch that changes who listens calls Toggled.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local AskLive = {}
PP.AskLive = AskLive

local core
local frame = CreateFrame("Frame")
local registered = false

-- CHAT_MSG_GUILD only while a command listens: off is inert.
local function listen(on)
    if on and not registered then
        API.RegisterEvents(frame, { "CHAT_MSG_GUILD" })
        registered = true
    elseif not on and registered then
        frame:UnregisterEvent("CHAT_MSG_GUILD")
        registered = false
    end
end

function AskLive.Core() return core end
AskLive._frame = frame

-- "!pp info" (#168): the addon's pages, for who doesn't have it or can't find
-- them (CurseForge's search doesn't list the Armory pack, #84). Every client
-- can answer; the words after it don't matter, so it's always one question.
AskLive.URL = "https://www.curseforge.com/wow/addons/parse-partout"
AskLive.ARMORY_URL = "https://www.curseforge.com/wow/addons/parse-partout-armurerie"
function AskLive.InfoCommand()
    return {
        id = "info",
        words = { "info", "infos" },
        listening = function() return PP.db ~= nil and PP.db.infoAnswer ~= false end,
        enabled = function() return true end,
        key = function() return "1" end,
        answer = function(_, maxBytes)
            local line = PP.LComm("ASK_INFO", AskLive.URL, AskLive.ARMORY_URL)
            return #line <= maxBytes and line or nil
        end,
    }
end

function AskLive.Start()
    if core then return end
    local Roster = PP.Roster
    core = PP.Ask.NewCore({
        now = GetTime,
        after = function(s, fn) C_Timer.After(s, fn) end,
        isSecret = API.IsSecret,
        send = function(text, done, still) PP.Comm.Send(text, "GUILD", nil, done, still) end,
        whisper = API.Whisper,
        print = API.Print,
        home = function()
            local g = API.GuildKey()
            return g ~= nil and g == PP.Directory.GUILD_NAME and g == Roster.Guild()
        end,
        lookup = Roster.Lookup,
        byGuid = Roster.ByGuid,
        self = API.PlayerGuid,
        busy = function() return API.InCombat() or API.InInstance() or API.ChatLockdown() end,
        suffix = function() return PP.LComm("ASK_SUFFIX") end,
        listen = listen,
    })
    core.Add(PP.CraftersAsk.Command())
    core.Add(AskLive.InfoCommand())
end

-- A switch changed (craftersAnswer, crafters, infoAnswer).
function AskLive.Toggled()
    if core then core.Toggled() end
end

frame:SetScript("OnEvent", function(_, event, ...)
    if event == "CHAT_MSG_GUILD" then
        if not core then return end
        local text, sender = ...
        local guid = select(12, ...)
        core.OnGuildChat(text, sender, guid)
    elseif event == "PLAYER_ENTERING_WORLD" then
        if core then core.Entered() end
    elseif event == "PLAYER_LEAVING_WORLD" then
        if core then core.Left() end
    end
end)
API.RegisterEvents(frame, { "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD" })

PP.Comm.On({ PP.Ask.KIND }, function(_, fields, channel, sender)
    if core and channel == "GUILD" then core.OnClaim(fields, sender) end
end)

-- A guild change ends everything heard; the roster's first read in Parse
-- Partout is when the commands start listening.
PP.Roster.OnChange(function(what)
    if not core then return end
    if what == "guild" then core.GuildChanged() else core.Toggled() end
end)
