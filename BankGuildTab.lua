-- The banks' side tab on the game's guild bank (#189, docs/CORE-BANK.md 7.7,
-- PR D2): one more tab under the vault's own, drawn as they are, that opens
-- our window on the bank of the guild whose vault this is, docked beside it.
--   - Blizzard_GuildBankUI loads on demand: built at its ADDON_LOADED, or at
--     once when it is already loaded. Parented to GuildBankFrame, outside its
--     BankTabs and Tabs arrays.
--   - Placed under the lowest shown GuildBankTab<n> (one to eight, enabled or
--     not: the money log disables them without hiding them), or at the first
--     tab's place when none shows (V8). Blizzard shows and hides them from
--     many paths, so the tab's own OnUpdate (every WATCH s) places it again
--     when the lowest one changes. No Blizzard method hooked, no field of its
--     frame written (GuildTab's rule): HookScript only.
--   - Shown only on Parse Partout's vault or a core's bank guild's
--     (bankSources), with the switch on, out of combat. A hidden tab runs no
--     OnUpdate, so its showing is decided apart: the vault's OnShow, the end
--     of combat, the switch, a change of the saved banks.
--   - The vault closing closes our window when it is docked there.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local L = PP.L

local Tab = {}
PP.BankGuildTab = Tab

Tab.ADDON = "Blizzard_GuildBankUI"
Tab.FRAME = "GuildBankFrame"
Tab.ICON = "Interface\\AddOns\\ParsePartout\\Media\\Logo"
Tab.TABS = 8              -- MAX_GUILDBANK_TABS
Tab.WATCH = 0.25          -- s between two looks at the vault's tabs

local vault, tab, under, acc, key

local function db() return PP.db end

-- The bank of the guild whose vault this is (V8), as BankRecord's vault
-- decides it: Parse Partout's, the guild's bank at the player's rank (nil
-- while the roster isn't read); a core's bank guild, that core's bank.
-- Returns the key (or nil) and whether the tab belongs on this vault.
function Tab.Key()
    local guild = API.GuildKey()
    if not guild then return nil, false end
    if guild == PP.Directory.GUILD_NAME then
        local list = PP.BankLive.Banks()
        if list and not list.outside then
            for _, b in ipairs(list) do
                if type(b.key) == "string" and b.key:match("^guild#") then return b.key, true end
            end
        end
        return nil, true
    end
    local sources = db().bankSources
    local src = type(sources) == "table" and sources[PP.Bank.NameKey(guild)] or nil
    local key = type(src) == "table" and PP.Bank.CoreBank(tostring(src.team)) or nil
    if key and PP.Bank.TeamOf(key) then return key, true end
    return nil, false
end

-- The lowest of the vault's side tabs on screen, or nil.
local function lowest()
    local low
    for i = 1, Tab.TABS do
        local t = rawget(_G, "GuildBankTab" .. i)
        if type(t) == "table" and t.IsShown and t:IsShown() then low = t end
    end
    return low
end

local function place()
    local low = lowest()
    under = low or false
    tab:ClearAllPoints()
    if low then
        tab:SetPoint("TOPLEFT", low, "BOTTOMLEFT", 0, 0)
    else
        tab:SetPoint("TOPLEFT", vault, "TOPRIGHT", -1, -17)
    end
end

-- Checked while our window shows this vault's bank.
local function mark()
    tab.button:SetChecked(key ~= nil and PP.BankPanel.ShownKey() == key)
end

-- The watcher's checks, cheap: the vault open, the switch on, no combat.
-- Which guild the vault is, the events decide (Update).
local function open()
    return vault ~= nil and vault:IsShown() and PP.BankPanel.On() and not API.InCombat()
end

-- Shown or hidden, and placed when shown.
function Tab.Update()
    if not tab then return end
    local here
    if open() then key, here = Tab.Key() else key, here = nil, false end
    if not here then
        tab:Hide()
        return
    end
    place()
    mark()
    tab:Show()
end

local function click()
    key = Tab.Key()
    if not key then API.Print(L("BANK_LIST_NOROSTER")); return end
    -- Opened by this tab on this bank, docked or not (Codex on #225): closed.
    if PP.BankPanel.Pinned() == key and PP.BankPanel.ShownKey() == key then
        PP.BankPanel.Close()
    elseif PP.BankPanel.Open(key, true) then
        PP.BankPanel.DockBeside(vault)
    end
    mark()
end

-- The vault's own side tab, as Blizzard draws it (GuildBankTabTemplate).
local function build()
    local t = CreateFrame("Frame", nil, vault)
    t:SetSize(42, 50)
    local art = t:CreateTexture(nil, "BACKGROUND")
    art:SetTexture("Interface\\GuildBankFrame\\UI-GuildBankFrame-Tab")
    art:SetSize(64, 64)
    art:SetPoint("TOPLEFT", t, "TOPLEFT", 0, 0)
    local b = CreateFrame("CheckButton", nil, t)
    b:SetSize(36, 34)
    b:SetPoint("TOPLEFT", t, "TOPLEFT", 2, -8)
    b.icon = b:CreateTexture(nil, "BORDER")
    b.icon:SetAllPoints(b)
    b.icon:SetTexture(Tab.ICON)
    b:SetNormalTexture("Interface\\Buttons\\UI-Quickslot2")
    local n = b:GetNormalTexture()
    if n then
        n:ClearAllPoints()
        n:SetSize(60, 60)
        n:SetPoint("CENTER", b, "CENTER", 0, -1)
    end
    b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetCheckedTexture("Interface\\Buttons\\CheckButtonHilight")
    local ct = b:GetCheckedTexture()
    if ct then ct:SetBlendMode("ADD") end
    b:SetScript("OnClick", click)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L("BANK_VAULT_TAB_TOOLTIP"), 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
    t.button = b
    t:Hide()
    -- The watcher: only while shown. The vault's tabs moved, the switch went
    -- off, combat began between two events: placed again or hidden.
    t:SetScript("OnUpdate", function(_, elapsed)
        acc = (acc or 0) + (elapsed or 0)
        if acc < Tab.WATCH then return end
        acc = 0
        if not open() then t:Hide() return end
        if (lowest() or false) ~= under then place() end
        mark()
    end)
    return t
end

-- Builds the tab on the vault, once; hooks the vault once.
function Tab.Attach()
    if tab then return true end
    local f = rawget(_G, Tab.FRAME)
    if type(f) ~= "table" or not f.HookScript then return false end
    vault = f
    tab = build()
    f:HookScript("OnShow", Tab.Update)
    f:HookScript("OnHide", function()
        tab:Hide()
        if PP.BankPanel.Docked() then PP.BankPanel.Close() end
    end)
    Tab.Update()
    return true
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" then
        if name == Tab.ADDON then Tab.Attach() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if tab then tab:Hide() end
    else
        Tab.Update()
    end
end)
API.RegisterEvents(events, { "ADDON_LOADED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" })
if API.AddOnLoaded(Tab.ADDON) then Tab.Attach() end
PP.BankRecord.OnChange(function() Tab.Update() end)
PP.Roster.OnChange(function(what) if what == "rows" or what == "guild" then Tab.Update() end end)

Tab._test = {
    tab = function() return tab end,
    under = function() return under end,
}
