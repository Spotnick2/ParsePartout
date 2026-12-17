-- BankRecord.lua: the banks' recording, PR B of #189 (docs/CORE-BANK.md
-- sections 4, 5 and 8). Nothing is shared yet but the bank guilds' names:
--   - the BG topic (a shared record, `ask` on): a core lead's choice of its
--     core's bank guild, by default the core's own name (Bank.DEFAULT_GUILD);
--     resolved on every client at home with a complete directory, and saved
--     account-wide as ParsePartoutDB.bankSources, the only thing a bank alt
--     in another guild reads (F1);
--   - the consent (F2, F13): the first time a bank alt opens a vault in a
--     guild bankSources names, a popup asks once per account, bound to the
--     guild and the core it was asked for (bankConsent);
--   - the recorder (section 5): at Parse Partout's vault, or a consented bank
--     guild's, out of combat, the switch on. One viewable tab only: a bank
--     with more records nothing until PR A's two-tab run shows how to tell a
--     tab loaded (FOREVER-PROBE.md, B2). The tab is read once the window's
--     own updates after the open settle; a slot without its link makes the
--     read incomplete (tried again); an empty read never replaces a snapshot
--     with items. Saved in ParsePartoutDB.banks, nothing sent.
-- Its switch, `bank` (on by default): off, nothing recorded, asked, sent or
-- received, a read in progress dropped.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local Bank = PP.Bank
local Rec = {}
PP.BankRecord = Rec

Rec.SETTLE = 1.0          -- s after the window's last slots update before a read
Rec.RETRY = 1.5           -- s before an incomplete read is tried again
Rec.TRIES = 5             -- reads of one open, at most, while incomplete
Rec.COALESCE = 1          -- s: a burst of BG records or roster reads is one resolution
Rec.POPUP = "PARSEPARTOUT_BANK_CONSENT"

local handle              -- the BG topic's handle
local opens, open = 0, false
local R                   -- the current open's read: { gen, guild, bank, tries }, or nil
local slotsSeen = 0       -- slots updates since the last open
local resolveQueued = false
local teams               -- the last resolution's teams, or nil
local stats = { recorded = 0, kept = 0, multitab = 0, incomplete = 0 }

function Rec.On() return PP.db ~= nil and PP.db.bank ~= false end

local function now() return GetServerTime() end
local function secret(v) return API.IsSecret(v) end

-- ParsePartoutDB's tables, made when absent.
local function dbTable(key)
    local db = PP.db
    if type(db) ~= "table" then return nil end
    local t = rawget(db, key)
    if type(t) ~= "table" then
        t = {}
        rawset(db, key, t)
    end
    return t
end

local function model()
    if not PP.Roster.Home() then return nil end
    local m, why = PP.Roster.Model()
    if why then return nil end
    return m
end

--------------------------------------------------------------------------------
-- The bank guild a core uses (section 4)
--------------------------------------------------------------------------------

-- The team the logged-in character may name the bank guild of, or nil.
function Rec.LeadTeam()
    return Bank.AuthorOf(model(), API.PlayerGuid())
end

-- This character's record: its saved choice for the team it leads. Only the
-- lead publishes, never another character of the account.
-- Its rev is the character's own publication counter (Codex on #192), not the
-- choice's `at`: a lead who names Orange's guild, moves to Bleu and names a
-- newer one, then comes back to Orange, must still win over its own Bleu
-- record. The counter moves only when the text does, saved account-wide per
-- character (`bankPublished[guid] = { rev, text }`); the `at` stays in the
-- payload for the team's resolution.
local function claim()
    if not Rec.On() then return nil end
    local guid, team = API.PlayerGuid(), Rec.LeadTeam()
    local ch = team and dbTable("bankChoice")[team]
    if not guid or type(ch) ~= "table" or type(ch.at) ~= "number" then return nil end
    local tokens = Bank.ChoiceTokens(team, ch.name, ch.at)
    local text = table.concat(tokens, " ")
    local pub = dbTable("bankPublished")
    local p = pub[guid]
    if type(p) ~= "table" or type(p.rev) ~= "number" or p.text ~= text then
        local old = type(p) == "table" and tonumber(p.rev) or 0
        p = { rev = math.max(old + 1, now(), ch.at), text = text }
        pub[guid] = p
    end
    return { rev = p.rev, tokens = tokens }
end

-- The choices heard (first-hand) and ours, fed directly: our echo never
-- comes back (the alts' F9 rule).
local function choices()
    local out, t = {}, now()
    for guid, r in pairs(handle and handle.Records() or {}) do
        if type(r) == "table" and type(r.text) == "string" then
            local tokens = {}
            for tok in r.text:gmatch("%S+") do tokens[#tokens + 1] = tok end
            out[guid] = Bank.ParseChoice(tokens, t)
        end
    end
    local self, mine = API.PlayerGuid(), claim()
    if self and mine then out[self] = Bank.ParseChoice(mine.tokens, t) end
    return out
end

-- Resolves every team's bank guild and saves the bank alt's table. Only at
-- home with a complete directory and the switch on; elsewhere the saved
-- table stands.
-- Who hears that the banks changed: a resolution, a snapshot saved (PR C,
-- BankLive announces from both).
local listeners = {}
function Rec.OnChange(fn) listeners[#listeners + 1] = fn end
local function notify(what)
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn, what)
        if not ok then API.Fail("bank listener", err) end
    end
end

function Rec.Resolve()
    local m = model()
    if not m or not Rec.On() then return nil end
    local sources
    teams, sources = Bank.Resolve(m, choices())
    PP.db.bankSources = sources
    notify("resolved")
    return teams
end

local function resolveSoon()
    if resolveQueued then return end
    resolveQueued = true
    C_Timer.After(Rec.COALESCE, function()
        resolveQueued = false
        Rec.Resolve()
        if PP.Options then PP.Options.Refresh() end
    end)
end

-- A team's bank guild as last resolved: { name (or false), at, by, refused },
-- or nil before a resolution.
function Rec.Team(team)
    return teams and teams[team] or nil
end

-- The lead's own saved choice for its team: { name (or false), at }, or nil.
function Rec.Choice(team)
    local c = dbTable("bankChoice")
    return c and c[team] or nil
end

-- The lead's field (section 4, F5): a name, or "" for an explicit clear.
-- Stamped with its own time; true, or false and why (not the lead, a bad
-- name, Parse Partout itself).
function Rec.SetChoice(team, text)
    if not Rec.On() then return false, "off" end
    if not team or Rec.LeadTeam() ~= team then return false, "notlead" end
    local name, why = false, nil
    if type(text) == "string" and text:find("%S") then
        name, why = Bank.CleanName(text)
        if not name then return false, why end
        if name:lower() == PP.Directory.GUILD_NAME:lower() then return false, "home" end
    end
    local all = dbTable("bankChoice")
    local old = all[team]
    local at = now()
    if type(old) == "table" and type(old.at) == "number" and old.at >= at then at = old.at + 1 end
    all[team] = { name = name, at = at }
    if handle then handle.Changed() end
    Rec.Resolve()
    return true
end

--------------------------------------------------------------------------------
-- Consent (F2, F13): per guild, bound to the core it was asked for.
--------------------------------------------------------------------------------

-- { allowed } for that guild and team, or nil when never asked for that team.
function Rec.Consent(guild, team)
    local c = dbTable("bankConsent")
    local e = c and c[guild]
    if type(e) == "table" and e.team == team then return e.allowed == true end
    return nil
end

function Rec.SetConsent(guild, team, allowed)
    local c = dbTable("bankConsent")
    if not c or type(guild) ~= "string" or not team then return end
    c[guild] = { team = team, allowed = allowed == true }
    if PP.Options then PP.Options.Refresh() end
end

-- The Options page's list: { guild, team, allowed }, by name.
function Rec.Consents()
    local out = {}
    for guild, e in pairs(dbTable("bankConsent") or {}) do
        if type(e) == "table" and type(e.team) == "string" then
            out[#out + 1] = { guild = guild, team = e.team, allowed = e.allowed == true }
        end
    end
    table.sort(out, function(a, b) return a.guild < b.guild end)
    return out
end

--------------------------------------------------------------------------------
-- The recorder (section 5)
--------------------------------------------------------------------------------

local function guildBanker(kind)
    local E = rawget(_G, "Enum")
    local T = E and E.PlayerInteractionType
    return T ~= nil and not secret(kind) and kind == T.GuildBanker
end

local function call(name, ...)
    local fn = rawget(_G, name)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

local read   -- below

local function schedule(delay)
    if not R or API.InCombat() then return end
    R.token = (R.token or 0) + 1
    local mine, which = R.token, R
    C_Timer.After(delay, function()
        if R == which and R.token == mine then read() end
    end)
end

-- The read of this open, once its bank is known and allowed.
local function begin(gen, guild, bank)
    if gen ~= opens or not open then return end
    R = { gen = gen, guild = guild, bank = bank, tries = 0 }
    if slotsSeen > 0 then schedule(Rec.SETTLE) end
end

local function popupText(guild, team)
    return PP.L("BANK_CONSENT", guild, PP.L("TEAM_" .. team))
end

local function ask(gen, guild, team)
    local dialogs = rawget(_G, "StaticPopupDialogs")
    if type(dialogs) ~= "table" or type(rawget(_G, "StaticPopup_Show")) ~= "function" then return end
    dialogs[Rec.POPUP] = dialogs[Rec.POPUP] or {
        text = "%s",
        button1 = YES or "Oui", button2 = NO or "Non",
        -- An answer counts only while the switch is on (Codex on #192): the
        -- switch turned off hides the popup, and a click that still lands
        -- saves nothing.
        OnAccept = function(_, data)
            if type(data) ~= "table" or not Rec.On() then return end
            Rec.SetConsent(data.guild, data.team, true)
            if Rec.On() and API.GuildKey() == data.guild then begin(data.gen, data.guild, Bank.CoreBank(data.team)) end
        end,
        -- Only the No button saves a refusal: a popup that couldn't show, or
        -- was closed another way, asks again at the next open. Escape calls
        -- OnCancel with "clicked" too unless noCancelOnEscape is set
        -- (StaticPopup_CallEscapeHandler, 71427; Codex on #192).
        OnCancel = function(dialog, data, reason)
            if dialog and reason == "clicked" and type(data) == "table" and Rec.On() then
                Rec.SetConsent(data.guild, data.team, false)
            end
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, noCancelOnEscape = true,
    }
    StaticPopup_Show(Rec.POPUP, popupText(guild, team), nil, { gen = gen, guild = guild, team = team })
end

-- The vault opened: which bank, and whether it may be recorded.
local function opened()
    opens, open, slotsSeen, R = opens + 1, true, 0, nil
    if not Rec.On() or API.InCombat() then return end
    local guild = API.GuildKey()
    if not guild then return end
    if guild == PP.Directory.GUILD_NAME then
        return begin(opens, guild, Bank.GUILD)
    end
    local src = type(PP.db.bankSources) == "table" and PP.db.bankSources[Bank.NameKey(guild)] or nil
    if type(src) ~= "table" or not Bank.TeamOf(Bank.CoreBank(tostring(src.team))) then return end
    local consent = Rec.Consent(guild, src.team)
    if consent == true then return begin(opens, guild, Bank.CoreBank(src.team)) end
    if consent == nil then ask(opens, guild, src.team) end
end

-- The one viewable tab's items, or nil and why (incomplete).
local function readTab(tab)
    local items = {}
    for slot = 1, Bank.SLOTS do
        local ok, texture, count = call("GetGuildBankItemInfo", tab, slot)
        if not ok or secret(texture) or secret(count) then return nil, "slot" end
        if texture ~= nil then
            local okL, link = call("GetGuildBankItemLink", tab, slot)
            if not okL or secret(link) then return nil, "link" end
            local key = Bank.ItemKey(link)
            if not key or type(count) ~= "number" or count < 1 then return nil, "link" end
            items[key] = (items[key] or 0) + count
        end
    end
    return items
end

function read()
    if not R or R.gen ~= opens or not open or not Rec.On() or API.InCombat() then return end
    if API.GuildKey() ~= R.guild then R = nil return end
    local okN, n = call("GetNumGuildBankTabs")
    if not okN or secret(n) or type(n) ~= "number" then return end
    local viewable = {}
    for i = 1, n do
        local ok, _, _, isViewable = call("GetGuildBankTabInfo", i)
        if ok and not secret(isViewable) and isViewable == true then viewable[#viewable + 1] = i end
    end
    if #viewable > 1 then
        -- Not yet (FOREVER-PROBE.md, B2): nothing tells a tab not shown
        -- from one not loaded.
        stats.multitab, stats.last = stats.multitab + 1, "multitab"
        R = nil
        return
    end
    local items = {}
    if #viewable == 1 then
        local why
        items, why = readTab(viewable[1])
        if not items then
            stats.incomplete, stats.last = stats.incomplete + 1, why
            R.tries = R.tries + 1
            if R.tries < Rec.TRIES then schedule(Rec.RETRY) end
            return
        end
    end
    local okR, _, _, rank = call("GetGuildInfo", "player")
    if not okR or secret(rank) or type(rank) ~= "number" then return end
    local okM, money = call("GetGuildBankMoney")
    if not okM or secret(money) or type(money) ~= "number" then money = nil end
    local snap = { v = Bank.SNAPSHOT, bank = R.bank, src = R.guild, at = now(), by = API.PlayerGuid(),
                   rank = rank, money = money, items = items }
    -- The recorder's name, kept only with a snapshot recorded here, never
    -- sent (#217): /pp banque names this account's character.
    local me = API.PlayerFullName()
    if type(me) == "string" and me ~= "" then snap.byName = me end
    local banks = dbTable("banks")
    local key = Bank.StoreKey(snap)
    if Bank.Replaces(banks[key], snap) then
        banks[key] = snap
        R.key, R.snap = key, snap
        stats.recorded, stats.last = stats.recorded + 1, nil
        notify("saved")
    else
        stats.kept, stats.last = stats.kept + 1, "empty"
    end
end

-- The gold changed while a vault this open already recorded is still open
-- (Codex on #192): its balance is saved at once, as the vault may close
-- before the settle's read. Only into the snapshot this open saved, still the
-- stored one, under the same guards (the switch, combat, the guild, the
-- rank); the items wait for the read.
local function moneyNow()
    if not R or not R.snap or R.gen ~= opens or not open or not Rec.On() or API.InCombat() then return end
    if API.GuildKey() ~= R.guild or dbTable("banks")[R.key] ~= R.snap then return end
    local okR, _, _, rank = call("GetGuildInfo", "player")
    if not okR or secret(rank) or rank ~= R.snap.rank then return end
    local okM, money = call("GetGuildBankMoney")
    if not okM or secret(money) or type(money) ~= "number" then return end
    if R.snap.money == money then return end
    R.snap.money, R.snap.at = money, math.max(now(), R.snap.at)
    notify("saved")
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, a1)
    if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        if guildBanker(a1) then opened() end
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        if guildBanker(a1) then open, R = false, nil end
    elseif event == "GUILDBANKBAGSLOTS_CHANGED" then
        if open then
            slotsSeen = slotsSeen + 1
            schedule(Rec.SETTLE)
        end
    elseif event == "GUILDBANK_UPDATE_MONEY" then
        -- A gold-only deposit or withdrawal comes with the money event alone
        -- (Codex on #192): read again, the same settle and guards. Only once
        -- the slots have come: the money alone never starts the first read.
        moneyNow()
        if R and slotsSeen > 0 then schedule(Rec.SETTLE) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if R and slotsSeen > 0 then schedule(Rec.SETTLE) end
    elseif event == "PLAYER_GUILD_UPDATE" then
        if R and API.GuildKey() ~= R.guild then R = nil end
    end
end)
API.RegisterEvents(frame, { "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE",
                            "GUILDBANKBAGSLOTS_CHANGED", "GUILDBANK_UPDATE_MONEY", "PLAYER_REGEN_ENABLED",
                            "PLAYER_GUILD_UPDATE" })

--------------------------------------------------------------------------------
-- The BG topic, the switch, the state
--------------------------------------------------------------------------------

local sentText            -- our record's text as it last went out this session
local function claimText()
    local c = claim()
    return c and (c.rev .. " " .. table.concat(c.tokens, " ")) or nil
end

handle = PP.ShareLive.Topic({
    code = "BG", saved = "bankGuildClaims", ask = true,
    receiving = Rec.On,
    claim = claim,
    accept = function(_, _, tokens) return Bank.ParseChoice(tokens, now()) ~= nil end,
    changed = function() resolveSoon() end,
    sent = function() sentText = claimText() end,
})

PP.Roster.OnChange(function(what)
    if what == "guild" then
        teams, sentText = nil, nil
    elseif what == "rows" then
        if not Rec.On() then return end
        resolveSoon()
        -- Our record may have become sayable (a complete directory, a new
        -- lead): sent once it differs from what went out.
        local text = claimText()
        if text and text ~= sentText then handle.Changed() end
    end
end)

-- The switch (Settings.SetBank): off drops a read in progress; on resolves.
function Rec.Toggled()
    R = nil
    if not Rec.On() and type(rawget(_G, "StaticPopup_Hide")) == "function" then StaticPopup_Hide(Rec.POPUP) end
    handle.Toggled()
    if Rec.On() then resolveSoon() end
end

-- /pp erreurs: off, or what this session recorded and refused.
function Rec.StateText()
    if not Rec.On() then return PP.L("BANK_STATE_OFF") end
    local parts = { PP.L("BANK_STATE_ON", stats.recorded) }
    if stats.multitab > 0 then parts[#parts + 1] = PP.L("BANK_STATE_MULTITAB", stats.multitab) end
    if stats.incomplete > 0 then parts[#parts + 1] = PP.L("BANK_STATE_INCOMPLETE", stats.incomplete) end
    if stats.kept > 0 then parts[#parts + 1] = PP.L("BANK_STATE_KEPT", stats.kept) end
    return table.concat(parts, "; ")
end

Rec._test = {
    reset = function()
        opens, open, R, slotsSeen, teams, sentText = 0, false, nil, 0, nil, nil
        stats = { recorded = 0, kept = 0, multitab = 0, incomplete = 0 }
    end,
    handle = function() return handle end,
    stats = function() return stats end,
    read = function() return R end,
}
