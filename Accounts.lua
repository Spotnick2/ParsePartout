-- Accounts.lua (#27): the guild's account count. Only the server's reply to
-- /guildinfo carries it: "Guild: Parse Partout", then "Guild created
-- 11-4-2026, 426 players, 320 accounts" (GUILD_INFO_TEMPLATE). The footer
-- then reads mains = accounts and alts = players - accounts (Annuaire.lua).
--
-- Asked quietly (GuildInfo()) each time the directory shows, at most every
-- GAP seconds, and again when the roster's size changes while it's shown (a
-- join, a /gquit, a kick). The reply to our own ask is hidden from chat: a
-- CHAT_MSG_SYSTEM message filter drops its two lines for WINDOW seconds
-- after the ask (AltStable hides its echoes so; Guild Roster Manager does
-- this very ask so on Forever). A /guildinfo the player types is read too,
-- and stays in chat. Only in Parse Partout; nothing is saved.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local Accounts = {}
PP.Accounts = Accounts

Accounts.GAP = 10      -- s between two asks
Accounts.WINDOW = 3    -- s after our ask during which its reply's lines are hidden

local current          -- { players, accounts }: the last reply, in this guild
local lastAsk, askedAt, retrying, lastCount

-- Pure: a Lua pattern for a client format string (%d, or the positional
-- %N$d), and the argument number of each capture, in the text's order.
local patterns = {}
function Accounts.Pattern(template)
    if patterns[template] then return patterns[template][1], patterns[template][2] end
    local out, order, i = {}, {}, 1
    while i <= #template do
        local s, e, pos = template:find("^%%(%d)%$d", i)
        if not s then s, e = template:find("^%%d", i) end
        if s then
            order[#order + 1] = tonumber(pos) or #order + 1
            out[#out + 1] = "(%d+)"
            i = e + 1
        else
            local c = template:sub(i, i)
            out[#out + 1] = c:find("^[%^%$%(%)%%%.%[%]%*%+%-%?]") and "%" .. c or c
            i = i + 1
        end
    end
    patterns[template] = { "^" .. table.concat(out) .. "$", order }
    return patterns[template][1], order
end

-- Pure: the players and accounts of the reply's second line; nil for any
-- other line (the 4th and 5th arguments of the template, whatever its order).
function Accounts.Parse(msg, template)
    if type(msg) ~= "string" or type(template) ~= "string" then return nil end
    local pattern, order = Accounts.Pattern(template)
    local caps = { msg:match(pattern) }
    local v = {}
    for k, arg in ipairs(order) do v[arg] = tonumber(caps[k]) end
    if v[4] and v[5] then return v[4], v[5] end
end

-- The reply's first line: the guild-chat label, then the guild's name.
local function nameLine(msg)
    local label = rawget(_G, "CHAT_GUILD_SEND")
    if type(label) ~= "string" then return false end
    label = label:gsub("%s+$", "")
    return label ~= "" and msg:sub(1, #label) == label and msg:find(PP.Directory.GUILD_NAME, #label + 1, true) ~= nil
end

-- The last reply's numbers, in Parse Partout only (a guild change clears
-- them); nil before one.
function Accounts.Current() return current end

-- Asks the server, at most every GAP seconds. `retry`: an ask the gap holds
-- back is made when it ends (a membership change must be counted).
function Accounts.Ask(retry)
    if not PP.Roster.Home() then return false end
    local now = GetTime()
    if lastAsk and now - lastAsk < Accounts.GAP then
        if retry and not retrying then
            retrying = true
            C_Timer.After(Accounts.GAP - (now - lastAsk), function()
                retrying = false
                Accounts.Ask()
            end)
        end
        return false
    end
    local ask = rawget(_G, "GuildInfo")
    if type(ask) ~= "function" then return false end
    lastAsk, askedAt = now, now
    local ok, err = pcall(ask)
    if not ok then API.Fail("accounts", err) end
    return ok
end

-- Our ask's reply: hidden from every chat frame, for WINDOW seconds.
local function filter(_, _, msg)
    if API.IsSecret(msg) or type(msg) ~= "string" then return false end
    if not askedAt or GetTime() - askedAt > Accounts.WINDOW then return false end
    return Accounts.Parse(msg, rawget(_G, "GUILD_INFO_TEMPLATE")) ~= nil or nameLine(msg)
end
Accounts._test = { filter = filter, reset = function() current, lastAsk, askedAt, retrying, lastCount = nil end }

-- Any reply, ours or the player's /guildinfo.
local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, _, msg)
    if API.IsSecret(msg) or not PP.Roster.Home() then return end
    local players, accounts = Accounts.Parse(msg, rawget(_G, "GUILD_INFO_TEMPLATE"))
    if not players then return end
    current = { players = players, accounts = accounts }
    PP.Annuaire.Refresh()
end)
API.RegisterEvents(frame, { "CHAT_MSG_SYSTEM" })
local addFilter = rawget(_G, "ChatFrameUtil") and ChatFrameUtil.AddMessageEventFilter
    or rawget(_G, "ChatFrame_AddMessageEventFilter")
if type(addFilter) == "function" then addFilter("CHAT_MSG_SYSTEM", filter) end

-- Someone joined or left (the complete roster's size changed) while the
-- directory is shown: asked again (the first read too: the gap limits it).
-- An incomplete read gives the last complete model (Roster.Model), so its
-- missing rows ask nothing. Another guild: nothing of this one kept.
PP.Roster.OnChange(function(what)
    if what == "guild" then
        current, lastCount = nil, nil
        return
    end
    local model = PP.Roster.Model()
    if not model then return end
    local count = PP.Directory.Stats(model).chars
    local changed = count ~= lastCount
    lastCount = count
    local panel = PP.Annuaire.Panel()
    if changed and panel and panel:IsVisible() then Accounts.Ask(true) end
end)
