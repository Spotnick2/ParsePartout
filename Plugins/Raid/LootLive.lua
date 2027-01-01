-- LootLive.lua: what a raid boss dropped, on the client (#213,
-- docs/RAID-HELPERS.md section 14). Loot.lua holds the lists; here are the loot
-- window's events, the group's messages, the window and the button that posts.
--
-- Nothing is written in chat but by that button's click. Nothing is looted,
-- rolled or given here.

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local API = PP.API
local Gate = PP.RaidGate
local Loot, Row = ns.Loot, ns.ConsumablesRow
local L = function(...) return PP.L(...) end
local KEY = "loot"

local Live = {}
ns.LootLive = Live

Live.EVENTS = { "ENCOUNTER_START", "ENCOUNTER_END", "LOOT_READY", "LOOT_OPENED", "CHAT_MSG_LOOT", "GROUP_LEFT",
    "GROUP_JOINED", "PLAYER_REGEN_ENABLED", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING", "CHAT_MSG_PARTY",
    "CHAT_MSG_PARTY_LEADER" }
Live.AGAIN = 0.5       -- s before a link that wasn't there is asked again
Live.WAIT = 30         -- s the chat lockdown is waited for, at most, looked at each second
Live.RETRY = 2         -- s before a refused message goes again,
Live.TRIES = 3         -- ...and how many times it goes at most
Live.RELAY = 5         -- s: who only heard whose a corpse is says it again 1 s to this much later
Live.MAX_BYTES = 255   -- a chat line

-- The chat the whole group reads: in a raid, not a subgroup's.
local CHAT = { CHAT_MSG_RAID = "RAID", CHAT_MSG_RAID_LEADER = "RAID", CHAT_MSG_RAID_WARNING = "RAID",
    CHAT_MSG_PARTY = "PARTY", CHAT_MSG_PARTY_LEADER = "PARTY" }

local core, panel
local shown            -- the list the window is on
local waiting          -- a list to open at the end of the fight
local group = 0        -- raised at each group left or joined (section 3.5)
local pulls = 0        -- ...and at each pull, which drops the loot not told yet
local flushing = false
local relaying = false
local flight = {}      -- [text] = true, handed to Comm and not answered yet

-- The group's channel, or nil alone.
local function channel()
    return API.InGroupOf("RAID") and "RAID" or API.InGroupOf("PARTY") and "PARTY" or nil
end

--------------------------------------------------------------------------------
-- The window
--------------------------------------------------------------------------------

-- A boss's name for the player, or in the guild's language for the chat; else as
-- the client gave it at the kill, else « un boss ».
function Live.Boss(enc, chat)
    local lang, id = chat and PP.Locale.Communications() or PP.Locale.Current(), enc
    for logs, client in pairs(PP.ProgressData.CLIENT) do
        if client == enc then id = logs end
    end
    local b = PP.ProgressData.BOSSES[id]
    return b and b[lang] or core.Name(enc) or (chat and PP.LComm or PP.L)("LOOT_A_BOSS")
end

-- An item as the client has it: its string, icon, and its link once loaded
-- (asked for once: ConsumablesOwn's loader tells when it comes).
function Live.Item(key)
    local str, id = PP.BankTabs.ItemString(key), PP.BankTabs.KeyParts(key)
    local _, icon = PP.ConsumablesOwn.Item(id)
    local ok, _, link = pcall(C_Item.GetItemInfo, str)
    if not ok or API.IsSecret(link) or type(link) ~= "string" then link = nil end
    return { string = str, icon = icon, link = link }
end

local function data(list)
    local rows, left, ready = {}, core.Unposted(list), true
    for i, item in ipairs(list.items) do
        rows[i] = Live.Item(item)
        rows[i].count = core.Total(list, item)
    end
    for _, it in ipairs(left) do
        if not Live.Item(it.item).link then ready = false end
    end
    local on = channel()
    return { title = L("LOOT_BOSS", Live.Boss(list.enc)), rows = rows,
        button = on and L(#left == 0 and "LOOT_PUBLISHED" or "LOOT_PUBLISH_" .. on) or nil,
        live = #left > 0 and ready }
end

local function hide()
    shown, waiting = nil, nil
    if panel then panel:Hide() end
end

function Live.Place(f)
    if Row.PlaceMoved(f) then return end
    f:ClearAllPoints()
    f:SetPoint("TOP", UIParent, "CENTER", 330, 160)
end

local function draw()
    if not shown then return end
    if not panel then
        panel = ns.LootPanel.New(UIParent, function() Live.Publish() end)
        Row.Handle(panel, "raidLootPos", function() Live.Place(panel) end, hide, "LOOT_HIDE")
    end
    panel:Draw(data(shown))
    Live.Place(panel)
    panel:Show()
end

local function open(list)
    if Gate.InCombat() then waiting = list return end
    shown, waiting = list, nil
    draw()
end

-- A list changed: one just begun opens the window, the one it's on is drawn again.
local function changed(list, fresh)
    if #list.items == 0 then                     -- its last corpse was another boss's
        if shown == list or waiting == list then hide() end
    elseif fresh then open(list) elseif shown == list then draw() end
end

PP.ConsumablesOwn.OnItems(function()
    core.Settle()
    draw()
end)

--------------------------------------------------------------------------------
-- The group's messages
--------------------------------------------------------------------------------

local function send(text, act, mine, tries, sent)
    local on = channel()
    if not on or flight[text] then return end
    local pull = pulls
    local function still()
        return ns.Current(KEY, act) and group == mine and (not sent or pulls == pull) and not API.ChatLockdown()
    end
    flight[text] = true
    PP.Comm.Send(text, on, nil, function(ok)
        flight[text] = nil
        if ok then return sent and sent() end
        if tries >= Live.TRIES then return end
        C_Timer.After(Live.RETRY, function()
            if not ns.Current(KEY, act) or group ~= mine then return end
            -- What was heard or pulled since needn't go: the lists say what's left.
            if sent then Live.Flush(tries + 1) else send(text, act, mine, tries + 1) end
        end)
    end, still)
end

-- Sends what this client saw and no message said, once the lockdown is off.
-- Another group or the switch off forgets the lists: nothing is left to send.
function Live.Flush(tries)
    if flushing then return end
    local left = Live.WAIT
    local function go()
        flushing = false
        local out = core.Outgoing()
        if #out == 0 then return end
        if API.ChatLockdown() then
            if left <= 0 then return end
            left, flushing = left - 1, true
            C_Timer.After(1, go)
            return
        end
        for _, m in ipairs(out) do send(m.text, ns.Activation(KEY), group, tries or 1, m.sent) end
    end
    go()
end

local function member(sender)
    local ok, count = pcall(GetNumGroupMembers)
    if not ok or API.IsSecret(count) or type(count) ~= "number" then return false end
    for _, unit in ipairs(ns.Report.Units(API.InGroupOf("RAID"), count)) do
        local okN, name = pcall(GetUnitName, unit, false)
        if okN and not API.IsSecret(name) and name == sender then return true end
    end
    return false
end

PP.Comm.On({ "BL", "BP" }, function(kind, fields, on, sender)
    if not ns.Current(KEY, ns.Activation(KEY)) or on ~= channel() or not member(sender) then return end
    local again = core.Receive(kind, fields)
    if again == "now" then
        Live.Flush()
    elseif again and not relaying then
        relaying = true
        local act, mine = ns.Activation(KEY), group
        C_Timer.After(1 + math.random() * (Live.RELAY - 1), function()
            relaying = false
            if ns.Current(KEY, act) and group == mine then Live.Flush() end
        end)
    end
end)

--------------------------------------------------------------------------------
-- The raid's chat: the button's click, and only it
--------------------------------------------------------------------------------

function Live.Publish()
    local list, on = shown, channel()
    if not list or not on then return end
    local items = core.Unposted(list)
    for _, it in ipairs(items) do
        it.link = Live.Item(it.item).link
        if not it.link then return end
    end
    local gone = {}
    for _, line in ipairs(Loot.Lines(PP.LComm("LOOT_CHAT", Live.Boss(list.enc, true)), items, Live.MAX_BYTES)) do
        if not API.GroupChat(line.text, on) then
            API.Print(L("LOOT_REFUSED"))
            break
        end
        for _, it in ipairs(line.items) do gone[#gone + 1] = it end
    end
    if #gone == 0 then return end
    for _, text in ipairs(core.Post(list, gone)) do send(text, ns.Activation(KEY), group, 1) end
end

--------------------------------------------------------------------------------
-- The events, only while it runs
--------------------------------------------------------------------------------

core = Loot.New({
    bosses = ns.BossData,
    dungeonBoss = function(npc) return Gate.LootAnywhere() and ns.RealData.npc[npc] ~= nil end,
    isSecret = API.IsSecret,
    now = function() return GetTime() end,
    time = function() return GetServerTime() end,
    itemKey = PP.Bank.ItemKey,
    encode = PP.Wire.Encode,
    changed = changed,
    -- In the link's colour, or as the client has the item (asked for once).
    quality = function(link)
        local _, _, quality = PP.ConsumablesOwn.Item(tonumber(link:match("|Hitem:(%d+)")))
        return tonumber(link:match("^|cnIQ(%d)")) or quality
    end,
    markers = Loot.Markers(rawget(_G, "LOOT_ITEM"), rawget(_G, "LOOT_ITEM_SELF")),
    loot = {
        count = function() return GetNumLootItems() end,
        type = function(slot) return GetLootSlotType(slot) end,
        link = function(slot) return GetLootSlotLink(slot) end,
        info = function(slot) return GetLootSlotInfo(slot) end,
        sources = function(slot) return GetLootSourceInfo(slot) end,
    },
})
Live.core = core

local again = false
local function read()
    if core.Read() and not again then
        again = true
        local act = ns.Activation(KEY)
        C_Timer.After(Live.AGAIN, function()
            again = false
            if not ns.Current(KEY, act) then return end
            core.Read()
            Live.Flush()
        end)
    end
    Live.Flush()
end

-- GlassPearls' faster loot calls Reals.BeforeLoot just before it takes its first
-- row: read there too, as RealLive.lua does. The hook stays for the session.
local hooked = false
local function hookFasterLoot()
    local gp = rawget(_G, "GlassPearls")
    local r = type(gp) == "table" and rawget(gp, "Reals")
    if hooked or type(r) ~= "table" or type(r.BeforeLoot) ~= "function" then return end
    hooked = true
    hooksecurefunc(r, "BeforeLoot", function() if ns.Current(KEY, ns.Activation(KEY)) then read() end end)
end

local function forget()
    group = group + 1
    core.Clear()
    hide()
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "ENCOUNTER_START" then
        pulls = pulls + 1
        core.Pull((...))
        hide()
    elseif event == "ENCOUNTER_END" then
        local id, name, _, _, success = ...
        core.Kill(id, name, success)
    elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
        read()
    elseif event == "CHAT_MSG_LOOT" then
        core.Received((...))
    elseif event == "PLAYER_REGEN_ENABLED" then
        if waiting then open(waiting) end
    elseif CHAT[event] then
        if CHAT[event] == channel() then core.Chat((...)) end
    else                                         -- another group, or none
        forget()
    end
end)

ns.Feature({
    key = KEY,
    Enable = function()
        hookFasterLoot()
        API.RegisterEvents(events, Live.EVENTS)
    end,
    Disable = function()
        events:UnregisterAllEvents()
        forget()
    end,
    Apply = draw,
})

-- /pp butin: the newest list again, or hides it. False with none.
PP.Raid.LootToggle = function()
    if shown then hide() return true end
    local list = core.Newest()
    if not list then return false end
    shown, waiting = list, nil
    draw()
    return true
end

Live._test = { panel = function() return panel end, events = events, group = function() return group end }
