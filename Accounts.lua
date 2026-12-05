-- Accounts.lua (#27): the guild's account count. Only the server's reply to
-- /guildinfo carries it: "Guild: Parse Partout", then "Guild created
-- 11-4-2026, 426 players, 320 accounts" (GUILD_INFO_TEMPLATE). The footer
-- then reads mains = accounts and alts = players - accounts (Annuaire.lua).
--
-- Asked quietly (GuildInfo()) each time the directory shows, at most every
-- GAP seconds, and again while it's shown when the numbers no longer count
-- the roster (a join, a /gquit, a kick, also one leaving as another joins):
-- their players must equal the roster's characters, and no member may have
-- come or gone since, or the footer shows the linked alts alone (Codex, #28).
-- Our own ask's reply is hidden from chat by a CHAT_MSG_SYSTEM message
-- filter: its two lines, once each, within WINDOW seconds of the ask
-- (AltStable hides its echoes so; Guild Roster Manager does this very ask so
-- on Forever). A /guildinfo the player types is read too, and stays in chat,
-- also while our reply is still to come, and when ours follows it within
-- WINDOW seconds (then ours shows too). Only in Parse Partout; nothing is
-- saved.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local Accounts = {}
PP.Accounts = Accounts

Accounts.GAP = 10      -- s between two asks
Accounts.WINDOW = 3    -- s after our ask during which its reply's lines are hidden

local current          -- { players, accounts, old }: the last reply, in this guild
local lastAsk, askedAt, retrying
local asking           -- our own GuildInfo() is running (the hook below)
local typedAt          -- when another GuildInfo() last ran: the player's /guildinfo
local members          -- the last complete read's members ([guid] = name)
local hiding           -- our ask's reply lines not hidden yet: { name = true, stats = true }
local hiddenAt = {}    -- [line] = the frame time it was hidden at (see the filter)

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

-- The last reply's numbers while they count the roster as it is: their
-- players equal `chars`, the roster's characters, and nobody came or went
-- since. nil before a reply, and while a join or a leave isn't in one yet
-- (Codex, #28). A guild change clears them.
function Accounts.Current(chars)
    if current and not current.old and current.players == chars then return current end
end

-- The numbers don't count the last complete read (or there's none yet).
local function stale()
    local model = PP.Roster.Model()
    return Accounts.Current(model and PP.Directory.Stats(model).chars) == nil
end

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
    lastAsk, askedAt, hiddenAt = now, now, {}
    -- The player asked just before: their reply may still be to come, and
    -- ours may never come, so nothing is hidden (Codex, #28).
    hiding = not (typedAt and now - typedAt <= Accounts.WINDOW) and { name = true, stats = true } or nil
    asking = true
    local ok, err = pcall(ask)
    asking = false
    if not ok then API.Fail("accounts", err) end
    return ok
end

-- The directory shows: asked each time. Held back by the gap, the ask is
-- made when the gap ends if the numbers are out of date (Codex, #28).
function Accounts.Shown() return Accounts.Ask(stale()) end

-- Our ask's reply, hidden from chat: its name line and its numbers' line,
-- once each, within WINDOW seconds of the ask, so a /guildinfo the player
-- types after it stays (Codex, #28). The client runs the filter once per
-- chat frame that shows the line: one hidden in a frame is hidden in the
-- others too, at the same frame time (GetTime() holds for the whole frame).
local function filter(_, _, msg)
    if API.IsSecret(msg) or type(msg) ~= "string" then return false end
    local now = GetTime()
    if hiddenAt[msg] == now then return true end
    if not hiding or now - askedAt > Accounts.WINDOW then return false end
    local kind = Accounts.Parse(msg, rawget(_G, "GUILD_INFO_TEMPLATE")) and "stats" or nameLine(msg) and "name"
    if not (kind and hiding[kind]) then return false end
    hiding[kind], hiddenAt[msg] = nil, now
    return true
end
Accounts._test = {
    filter = filter,
    reset = function()
        current, lastAsk, askedAt, retrying, hiding, hiddenAt, asking, members = nil, nil, nil, nil, nil, {}, nil, nil
        typedAt = nil
    end,
}

-- The player's own /guildinfo (the slash command calls the global), or
-- another addon's ask: while our reply is still to come, nothing more is
-- hidden, so theirs shows, and ours with it; and an ask of ours within
-- WINDOW seconds hides nothing (Accounts.Ask) (Codex, #28).
if type(rawget(_G, "GuildInfo")) == "function" then
    hooksecurefunc("GuildInfo", function()
        if not asking then hiding, typedAt = nil, GetTime() end
    end)
end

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

-- Whether two member sets hold the same GUIDs.
local function same(a, b)
    local n = 0
    for guid in pairs(a) do
        if b[guid] == nil then return false end
        n = n + 1
    end
    for _ in pairs(b) do n = n - 1 end
    return n == 0
end

-- Someone joined or left while the directory is shown (the numbers no
-- longer count the roster): asked again, or when the gap ends. Each complete
-- read's members are compared with the last one's, so one leaving as another
-- joins (the same count) is seen too. An incomplete read compares nothing,
-- and gives the last complete model (Roster.Model). Another guild: nothing
-- of this one kept. A read that changed nothing has the same members, but
-- it still retries an ask the numbers are waiting for (#89).
PP.Roster.OnChange(function(what)
    if what == "guild" then
        current = nil
        return
    end
    local model, why = PP.Roster.Model()
    if what == "rows" and model and not why then
        local now = PP.Roster.Names()
        if current and members and not same(members, now) then current.old = true end
        members = now
    end
    local panel = PP.Annuaire.Panel()
    if panel and panel:IsVisible() and stale() then Accounts.Ask(true) end
end)
