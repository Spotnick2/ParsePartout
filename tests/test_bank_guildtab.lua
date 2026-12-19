-- BankGuildTab.lua (#189, docs/CORE-BANK.md 7.7, PR D2) on the stub client:
-- the banks' side tab on a stub GuildBankFrame: built when the vault's addon
-- is already loaded (and once only), its place under the lowest shown vault
-- tab as they come and go, the docking, which bank it opens (the guild's at
-- the player's rank, a core's, its empty state, never another bank), the
-- vault closing, combat, the switch, another guild's vault. Every name is
-- invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local ALINE = "Player-1-0000A11E"
WoW.guild.ranks = { "Guild Master", "Officier", "Core Lead", "Raider", "Member" }
WoW.guild.members[1].rank, WoW.guild.members[1].note, WoW.guild.myRank = 3, "Parse Orange", 3
WoW.guild.members[1].guid = ALINE

-- The vault, as Blizzard_GuildBankUI makes it: loaded before us, hidden.
UIParent:SetSize(2400, 1350)
local vault = CreateFrame("Frame", "GuildBankFrame", UIParent)
vault:SetSize(750, 428)
vault._left, vault._right, vault._top, vault._bottom = 16, 766, 1200, 772
local vtabs = {}
for i = 1, 8 do
    vtabs[i] = CreateFrame("Frame", "GuildBankTab" .. i, vault)
    vtabs[i]:SetSize(42, 50)
    if i == 1 then vtabs[i]:SetPoint("TOPLEFT", vault, "TOPRIGHT", -1, -17)
    else vtabs[i]:SetPoint("TOPLEFT", vtabs[i - 1], "BOTTOMLEFT", 0, 0) end
    if i > 3 then vtabs[i]:Hide() end          -- three tabs bought
end
vault:Hide()
WoW.loadedAddOns.Blizzard_GuildBankUI = true

local PP = loadAddon()
local Tab, Panel, Bank, Rec = PP.BankGuildTab, PP.BankPanel, PP.Bank, PP.BankRecord
local T_, P_ = Tab._test, Panel._test
PP.Roster.Update()
WoW.advance(Rec.COALESCE + 0.1)

local function click(w) w._scripts.OnClick(w, "LeftButton") end
local function anchor(w)
    local p, rel, rp, x, y = w:GetPoint(1)
    return p, rel, rp, x, y
end

--------------------------------------------------------------------------------
-- Built on the vault, once; shown with it
--------------------------------------------------------------------------------

local tab = T_.tab()
check(tab ~= nil, "the vault's addon already loaded: the tab built at once")
check(tab:GetParent() == vault, "  on GuildBankFrame")
check(not tab:IsShown(), "  hidden while the vault is")
WoW.fire("ADDON_LOADED", "Blizzard_GuildBankUI")
check(T_.tab() == tab, "  its ADDON_LOADED builds nothing more")

vault:Show()
check(tab:IsShown(), "the vault opens at home: the tab")
local p, rel, rp, x, y = anchor(tab)
check(p == "TOPLEFT" and rel == vtabs[3] and rp == "BOTTOMLEFT" and x == 0 and y == 0, "  under the lowest shown tab, the third")
eq(tab.button.icon:GetTexture(), "Interface\\AddOns\\ParsePartout\\Media\\Logo", "  Parse Partout's logo")
tab.button._scripts.OnEnter(tab.button)
check(GameTooltip:IsShown() and GameTooltip:GetOwner() == tab.button, "  a tooltip")
tab.button._scripts.OnLeave(tab.button)

-- The vault's tabs come and go (a purchase, the leader's purchase tab, a
-- mode change): the watcher follows within WATCH.
vtabs[4]:Show()
WoW.tick(Tab.WATCH + 0.01)
check(select(2, anchor(tab)) == vtabs[4], "a tab bought while open: under the fourth")
vtabs[4]:Hide(); vtabs[3]:Hide()
WoW.tick(0.1)
check(select(2, anchor(tab)) == vtabs[4], "  not before WATCH")
WoW.tick(Tab.WATCH)
check(select(2, anchor(tab)) == vtabs[2], "  then under the second")
vtabs[1]:Hide(); vtabs[2]:Hide()
WoW.tick(Tab.WATCH + 0.01)
p, rel, rp, x, y = anchor(tab)
check(rel == vault and rp == "TOPRIGHT" and x == -1 and y == -17, "none shown: the first tab's place")
for i = 1, 3 do vtabs[i]:Show() end
WoW.tick(Tab.WATCH + 0.01)
check(select(2, anchor(tab)) == vtabs[3], "back under the third")

--------------------------------------------------------------------------------
-- The click: the guild's bank at the player's rank, docked
--------------------------------------------------------------------------------

ParsePartoutDB.bankShown = "core:orange"
click(tab.button)
local frame = P_.frame()
check(frame:IsShown(), "the click opens the window")
eq(Panel.ShownKey(), "guild#3", "  on the guild's bank at the player's rank, whatever was shown before")
p, rel, rp, x, y = anchor(frame)
check(p == "TOPLEFT" and rel == vault and rp == "TOPRIGHT" and x == Panel.DOCK_GAP and y == 0, "  docked beside the vault")
check(Panel.Docked(), "  docked")
check(Panel.DOCK_GAP > 41, "  clear of the side tabs (42 wide from the edge, -1)")
check(ParsePartoutDB.bankWindowPoint == nil, "  the docked place never saved")
check(tab.button:GetChecked(), "  the tab checked")
eq(P_.texts().empty:GetText(), PP.L("BANK_WINDOW_NONE"), "  no record yet: its empty state")
click(tab.button)
check(not frame:IsShown(), "a second click closes it")
WoW.tick(Tab.WATCH + 0.01)
check(not tab.button:GetChecked(), "  unchecked")

-- The vault closing closes the docked window; the next opening is at the
-- player's own place.
click(tab.button)
vault:Hide()
check(not frame:IsShown(), "the vault closes: the docked window with it")
check(not tab:IsShown(), "  the tab hides")
Panel.Open()
p, rel = anchor(frame)
check(rel == UIParent and not Panel.Docked(), "/pp banque next: its own place")
vault:Show()
vault:Hide()
check(frame:IsShown(), "  an undocked window stays when the vault closes")
Panel.Close()

-- Dragged off the dock: its own place again, saved.
vault:Show()
click(tab.button)
frame._left, frame._top = 900, 1000
frame:ClearAllPoints()                          -- the client re-anchors a moved frame on UIParent
frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 900, 1000)
frame._scripts.OnDragStop(frame)
check(not Panel.Docked(), "dragged: undocked")
check(ParsePartoutDB.bankWindowPoint and ParsePartoutDB.bankWindowPoint.x == 900, "  its place saved")
Panel.Close()

-- Too narrow a screen: the usual place.
UIParent:SetSize(1500, 1000)
click(tab.button)
check(frame:IsShown() and not Panel.Docked(), "no room beside the vault: its usual place")
p, rel = anchor(frame)
check(rel == UIParent, "  on UIParent")
check(tab.button:GetChecked(), "  the tab checked")
click(tab.button)
check(not frame:IsShown(), "  a second click closes it, undocked (Codex on #225)")
Panel.Open()
click(tab.button)
check(frame:IsShown() and Panel.ShownKey() == "guild#3", "opened by /pp banque on that bank: the tab docks it, never closes it")
Panel.Close()
UIParent:SetSize(2400, 1350)

-- At home with the roster not read yet: the rank unknown, nothing opened.
local realBanks = PP.BankLive.Banks
PP.BankLive.Banks = function() return nil, "noroster" end
newChat()
click(tab.button)
check(not frame:IsShown(), "the rank not read yet: nothing opens")
check(chatHas("pas encore lue"), "  one line says why")
PP.BankLive.Banks = realBanks

--------------------------------------------------------------------------------
-- Combat, the switch
--------------------------------------------------------------------------------

WoW.combat = true
WoW.fire("PLAYER_REGEN_DISABLED")
check(not tab:IsShown(), "combat: the tab hides")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
check(tab:IsShown(), "  back when it ends, the vault still open")
WoW.combat = true
WoW.tick(Tab.WATCH + 0.01)
check(not tab:IsShown(), "  combat between two events: the watcher hides it")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")

PP.Settings.SetBank(false)
check(not tab:IsShown(), "the switch off: no tab")
vault:Hide(); vault:Show()
check(not tab:IsShown(), "  not on the vault's next showing either")
PP.Settings.SetBank(true)
check(tab:IsShown(), "the switch on: the tab again")

--------------------------------------------------------------------------------
-- Other guilds' vaults
--------------------------------------------------------------------------------

-- An account's guild bank snapshot, so a fallback to it would show.
ParsePartoutDB.banks = ParsePartoutDB.banks or {}
ParsePartoutDB.banks["guild#3"] = { v = 1, bank = Bank.GUILD, src = PP.Directory.GUILD_NAME, at = GetServerTime() - 60,
    by = ALINE, byName = "Aline", rank = 3, money = 10000, items = { ["2589"] = 5 } }
local sources = ParsePartoutDB.bankSources
check(type(sources) == "table" and type(sources[Bank.NameKey("Parse Orange")]) == "table", "at home: the cores' bank guilds saved")

vault:Hide()
WoW.guild.name = "Parse Orange"
PP.Roster.Update()
WoW.advance(Rec.COALESCE + 0.1)
vault:Show()
check(tab:IsShown(), "a core's bank guild's vault: the tab")
click(tab.button)
eq(Panel.ShownKey(), "core:orange", "  that core's bank")
eq(P_.texts().empty:GetText(), PP.L("BANK_WINDOW_NONE"), "  no snapshot held: its empty state, never another bank")
check(Panel.Docked(), "  docked")
local function bankTabs()
    local out = {}
    for _, b in ipairs(P_.banks()) do if b:IsShown() then out[#out + 1] = b end end
    return out
end
local bt = bankTabs()
eq(#bt, 2, "  among the bank tabs, beside the guild's bank")
local back
for _, b in ipairs(bt) do if b.key == "guild#3" then click(b) elseif b.key == "core:orange" then back = b end end
eq(Panel.ShownKey(), "guild#3", "  switched to the guild's bank")
eq(#bankTabs(), 2, "  the core's tab still there (Codex on #225)")
for _, b in ipairs(bankTabs()) do if b.key == "core:orange" then back = b end end
click(back)
eq(Panel.ShownKey(), "core:orange", "  and back to it")
WoW.tick(Tab.WATCH + 0.01)
check(tab.button:GetChecked(), "  the vault's tab checked again")
click(tab.button)
check(not frame:IsShown(), "  the tab closes it")
Panel.Open()
eq(#bankTabs(), 1, "reopened by /pp banque: no pin, the account's banks only")
Panel.Close()
click(tab.button)
Panel.Close()
check(Panel.ShowDemo({ { key = "guild#1", holders = 0 } }), "the demo after a pinned window closed")
eq(#bankTabs(), 1, "  its own banks only: the pin ended with the window")
Panel.Close()

vault:Hide()
WoW.guild.name = "Les Inventés"
PP.Roster.Update()
WoW.advance(Rec.COALESCE + 0.1)
vault:Show()
check(not tab:IsShown(), "another guild's vault: no tab")
vault:Hide()

done("test_bank_guildtab")
