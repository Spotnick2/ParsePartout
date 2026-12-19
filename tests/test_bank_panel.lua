-- BankPanel.lua (#189, docs/CORE-BANK.md section 7, PR D1) on the stub client:
-- the bank window (its place, header, grid, views, rail, switch, states,
-- search, tooltip, clicks, late item data), Live.Banks and Live.Want, the
-- combat and loading-screen rules, outside Parse Partout, the switch,
-- /pp banque and its text, the Annuaire's button. Every name is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local ALINE, BRUNO, DORA = "Player-1-0000A11E", "Player-1-0000B240", "Player-1-0000D07A"
local BANKALT = "Player-1-0000BA4C"
WoW.guild.ranks = { "Guild Master", "Officier", "Core Lead", "Raider", "Member" }
WoW.guild.members[1].rank, WoW.guild.members[1].note, WoW.guild.myRank = 3, "Parse Orange", 3  -- Aline: Orange raider
WoW.guild.members[1].guid = ALINE
local function member(name, rank, guid, note)
    table.insert(WoW.guild.members, { name = name, rank = rank, level = 60, class = "PRIEST", online = true,
                                      guid = guid, note = note })
end
member("Bruno Lefort", 2, BRUNO, "Parse Orange")      -- Orange's lead
member("Dora Faure", 3, DORA, "Parse Orange")         -- an Orange raider

-- Items: two cloths, a potion, a cloak with two suffixes, a quest item (Autre).
WoW.items[2589] = { name = "Étoffe de lin", icon = 132889, class = 7, sub = 5, quality = 1 }
WoW.items[4306] = { name = "Étoffe de soie", icon = 132905, class = 7, sub = 5, quality = 1 }
WoW.items[929] = { name = "Potion de soins", icon = 134830, class = 0, sub = 1, quality = 1 }
WoW.items[14094] = { name = "Cape de rôdeur", icon = 133762, class = 4, sub = 1, quality = 2, equip = "INVTYPE_CLOAK" }
WoW.items[5060] = { name = "Clé inventée", icon = 134237, class = 12, sub = 0, quality = 1, cold = true }

local PP = loadAddon()
local Live, Rec, Bank, Wire, Panel = PP.BankLive, PP.BankRecord, PP.Bank, PP.Wire, PP.BankPanel
local T_ = Panel._test
PP.Roster.Update()
WoW.advance(Rec.COALESCE + 0.1)
local T = GetServerTime()

local function hear(kind, sender, channel, ...)
    WoW.fire("CHAT_MSG_ADDON", "ParsePartout", Wire.Encode(kind, ...), channel, sender, sender, 0, 0, "", 0)
end
local revs = {}
local function announce(sender, ...)
    revs[sender] = (revs[sender] or T) + 1
    hear("BK", sender, "GUILD", "1", tostring(revs[sender]), "1/1", table.concat({ ... }, " "))
end
local function sentBQ()
    local n = 0
    for _, m in ipairs(WoW.addonSent) do
        if Wire.Decode(m.message) == "BQ" then n = n + 1 end
    end
    return n
end
local function snapOf(bank, src, at, items, money)
    return { v = 1, bank = bank, src = src, at = at, by = BANKALT, byName = "Banque Orange", rank = 3,
             money = money or 50000, items = items }
end
local function answer(sender, snap)
    local id = Bank.Identity(snap)
    local ch = Bank.Chunks(id.hash, id.payload)
    for i, c in ipairs(ch) do hear("BD", sender, "WHISPER", id.hash, i .. "/" .. #ch, c) end
end
local function fresh()
    Panel.Close()
    Live._test.reset()
    WoW.addonSent = {}
    WoW.advance(Live.WANT_GAP + 1)
end
local function click(w, button) w._scripts.OnClick(w, button or "LeftButton") end
local function shownCells()
    local out = {}
    for _, c in ipairs(T_.cells()) do if c:IsShown() then out[#out + 1] = c end end
    return out
end
local function filled()
    local out = {}
    for _, c in ipairs(shownCells()) do if c.entry then out[#out + 1] = c end end
    return out
end
local function cellOf(key)
    for _, c in ipairs(filled()) do if c.entry.key == key then return c end end
end
local function text(name) return T_.texts()[name]:GetText() end
local function bankButtons()
    local out = {}
    for _, b in ipairs(T_.banks()) do if b:IsShown() then out[#out + 1] = b:GetText() end end
    return table.concat(out, "|")
end

-- The snapshots: Orange's core bank, held; the guild's bank (rank 3), held.
local orange = snapOf("core:orange", "Parse Orange", T - 3 * 3600,
    { ["2589"] = 1234, ["4306"] = 5, ["929"] = 3, ["14094:12745"] = 1, ["14094:12746"] = 1 }, 5812345)
local guild = snapOf(Bank.GUILD, "Parse Partout", T - 9 * 86400, { ["2589"] = 40, ["5060"] = 1 }, 1234)
ParsePartoutDB.banks["core:orange"], ParsePartoutDB.banks["guild#3"] = orange, guild

--------------------------------------------------------------------------------
-- Live.Banks: the one list
--------------------------------------------------------------------------------

local list = Live.Banks()
eq(#list, 2, "Live.Banks: the guild's bank and Orange's")
eq(list[1].key, "guild#3", "  the guild's bank first, at the player's rank")
eq(list[2].key, "core:orange", "  then Orange's core bank")
check(list[2].snap == orange, "  each with its snapshot")
eq(list[2].id.hash, Bank.Identity(orange).hash, "  and its identity")

--------------------------------------------------------------------------------
-- Opening, closing, the place
--------------------------------------------------------------------------------

SlashCmdList.PARSEPARTOUT("banque")
local f = T_.frame()
check(f ~= nil and f:IsShown(), "/pp banque opens the window")
local found = false
for _, n in ipairs(UISpecialFrames) do if n == "ParsePartoutBank" then found = true end end
check(found, "  Esc closes it (UISpecialFrames)")
eq(T_.shown(), "guild#3", "  on the first bank listed")
SlashCmdList.PARSEPARTOUT("banque")
check(not f:IsShown(), "/pp banque again closes it")
WoW.inserted = {}
newChat()
SlashCmdList.PARSEPARTOUT("banque texte")
check(not f:IsShown(), "/pp banque texte: no window")
check(chatHas("Banque de la guilde"), "  the text list, as before")
newChat()
SlashCmdList.PARSEPARTOUT("bank text")
check(chatHas("Parse Orange"), "/pp bank text: the same in English words")

Panel.Open()
f._left, f._top = 300, 700
f._scripts.OnDragStop(f)
eq(ParsePartoutDB.bankWindowPoint and ParsePartoutDB.bankWindowPoint.x, 300, "a move saves the window's place")
Panel.DockBeside(nil)
check(ParsePartoutDB.bankWindowPoint.y == 700, "  docking saves nothing")

--------------------------------------------------------------------------------
-- The header, the grid, the views, the rail
--------------------------------------------------------------------------------

Panel.Open("core:orange")
eq(T_.shown(), "core:orange", "Open(key): that bank")
eq(text("name"), "Banque du core Orange", "header: the core bank's name")
eq(text("src"), "(Parse Orange)", "  its guild, greyed")
eq(text("gold"), "581g 23s 45c", "  its gold, with the client's coins")
eq(T_.texts().age.text:GetText(), "Relevé il y a 3 h", "  its age")
check(T_.texts().age.tip[1]:find("Relevé par Banque Orange", 1, true) == 1, "  the recorder in the age's tooltip")
eq(text("newer"), "", "  no newer record announced")
eq(text("footer"), "", "the money bar: no update under way")

-- Single: the selected tab (Matériaux by default after the repair: tab 1).
ParsePartoutDB.bankView, ParsePartoutDB.bankTabSel = "single", 1
Panel.Draw()
local items = filled()
eq(#items, 2, "Single, Matériaux: the two cloths")
local linen = cellOf("2589")
check(not linen.border:IsShown(), "a common item: no border")
eq(linen.count:GetText(), "1.2k", "  a count past 999: 1.2k")
eq(cellOf("4306").count:GetText(), "5", "  a count")
eq(text("plate"), "Matériaux |cffc8963c(lecture seule)|r", "  the title plate: the tab, « lecture seule » in amber")
local function columnsShown()
    local n = 0
    for _, c in ipairs(T_.columns()) do if c:IsShown() then n = n + 1 end end
    return n
end
eq(columnsShown(), 7, "  the guild bank's seven slot columns")
eq(T_.frame():GetHeight(), 451, "  one height for both views")
local _, _, _, _, sy = T_.scroll():GetPoint(1)
eq(sy, -(59 + 11), "  one tab centred: half the names' row above its columns, half below")
eq(T_.columns()[1]:GetTexture(), "Interface\\GuildBankFrame\\UI-GuildBankFrame-Slots", "  its own slot art")
local heads = 0
for _, h in ipairs(T_.heads()) do if h:IsShown() then heads = heads + 1 end end
eq(heads, 0, "  no head over one tab: its name is on the plate")

-- The rail: four tabs, no « Autre » (every item claimed), the shown one edged.
local rail = {}
for _, b in ipairs(T_.rail()) do if b:IsShown() then rail[#rail + 1] = b end end
eq(#rail, 4, "the rail: the four fixed tabs, no Autre")
check(rail[1]:GetChecked() and not rail[2]:GetChecked(), "  the shown tab checked")
click(rail[3])
eq(ParsePartoutDB.bankTabSel, 3, "a rail click selects its tab")
eq(#filled(), 2, "  Équipement: the cloak's two suffixes apart")
local cl = cellOf("14094:12745")
check(cl.border:IsShown(), "  an uncommon item: its quality border")
eq(cl.border:GetTexture(), "Interface\\Common\\WhiteIconFrame", "  square, never the item buttons' round atlas")
check(rail[3]:GetChecked() and not rail[1]:GetChecked(), "  the tab clicked checked, the other not")

-- Combined: three tabs side by side (a window not paged yet).
Panel._first = nil
click(T_.buttons().combined)
eq(ParsePartoutDB.bankView, "combined", "Combined saved")
heads = 0
for _, h in ipairs(T_.heads()) do if h:IsShown() then heads = heads + 1 end end
eq(heads, 3, "  three tabs' titles")
eq(columnsShown(), 6, "  two slot columns a tab")
eq(T_.frame():GetHeight(), 451, "  the same height: nothing at the bottom moves")
_, _, _, _, sy = T_.scroll():GetPoint(1)
eq(sy, -(59 + 23), "  the columns under the names' row")
eq(text("plate"), "Côte à côte |cffc8963c(lecture seule)|r", "  the plate says the view")
eq(#filled(), 3, "  the three tabs ending on the one selected: Consommables, Équipement, Recettes")
check(T_.buttons().prev:IsShown() and T_.buttons().next:IsShown(), "  four pages: the arrows")
check(T_.buttons().prev:IsEnabled() and not T_.buttons().next:IsEnabled(), "  at the end: only back")
click(T_.buttons().prev)
eq(ParsePartoutDB.bankTabSel, 1, "  back: the page before the window, selected")
eq(#filled(), 5, "  Matériaux, Consommables, Équipement: two cloths, the potion, two cloaks")
click(T_.buttons().single)
eq(ParsePartoutDB.bankView, "single", "Single saved")

-- The guild's bank: « Autre » (a key) and an old record.
click(T_.banks()[1])
eq(ParsePartoutDB.bankShown, "guild#3", "the bottom switch: the guild's bank")
eq(text("name"), "Banque de la guilde", "  its name")
eq(text("src"), "(Parse Partout)", "  its guild")
check(T_.texts().age.text:GetText():find("|cffff9933", 1, true) ~= nil, "  past 7 days: the age in orange")
rail = {}
for _, b in ipairs(T_.rail()) do if b:IsShown() then rail[#rail + 1] = b end end
eq(#rail, 5, "  the rail: Autre after the tabs, while it has items")
eq(rail[5].key, "other", "  Autre last")
eq(bankButtons(), "Banque de la guilde|Banque du core Orange", "the switch: one button per bank")

-- The crest: the guild's own tabard on its bank, our emblem on another's,
-- nothing of the bank before left behind (Astra on #220).
local E = T_.emblem()
check(E.crest:IsShown(), "the crest: no tabard to read, our emblem")
eq(E.crest:GetTexture(), "Interface\\AddOns\\ParsePartout\\Media\\BankCrest", "  the transparent crest, never Logo.tga's square")
check(E.cloth[1]:GetTexture() == 180123 and E.cloth[3]:GetTexture() == 180122, "  never home with a tabard: the royal blue cloth")
check(E.border[2]:GetTexture() == 180195 and E.border[4]:GetTexture() == 180194, "  with the gold border")
check(ParsePartoutDB.bankTabard == nil, "  nothing kept")
GetGuildTabardFiles = function() return 180159, 180158, nil, nil, nil, nil end
Panel.Draw()
check(E.crest:IsShown() and E.cloth[1]:GetTexture() == 180123, "  a guild without an emblem: our crest on the blue")
check(ParsePartoutDB.bankTabard == nil, "  and the vault's plain white never kept")
local tga = io.open("Media/BankCrest.tga", "rb")
local head = tga and tga:read(18)
if tga then tga:close() end
check(head ~= nil and head:byte(3) == 2 and head:byte(13) + 256 * head:byte(14) == 256
      and head:byte(15) + 256 * head:byte(16) == 256 and head:byte(17) == 32,
      "  Media/BankCrest.tga: an uncompressed 256 x 256 TGA with its alpha")
GetGuildTabardFiles = function() return 1001, 1002, 1003, 1004, 1005, 1006 end
Panel.Draw()
check(not E.crest:IsShown(), "  the player's own guild's bank: its live tabard, our emblem never over it")
check(E.cloth[1]:GetTexture() == 1001 and E.cloth[3]:GetTexture() == 1002, "  its cloth")
check(E.mark[2]:GetTexture() == 1003 and E.mark[4]:GetTexture() == 1004, "  its emblem")
check(E.border[1]:GetTexture() == 1005 and E.border[3]:GetTexture() == 1006, "  its border")
local kept = ParsePartoutDB.bankTabard
check(kept and kept[1] == 1001 and kept[2] == 1002 and kept[3] == 1005 and kept[4] == 1006,
      "  at home: Parse Partout's cloth and border kept for the account")
click(T_.banks()[2])
check(E.crest:IsShown(), "  a core's bank in another guild: our emblem")
check(E.cloth[2]:GetTexture() == 1001 and E.cloth[4]:GetTexture() == 1002, "  on Parse Partout's own cloth")
check(E.border[1]:GetTexture() == 1005 and E.border[4]:GetTexture() == 1006, "  and border")
check(E.mark[1]:GetTexture() == nil and E.mark[4]:GetTexture() == nil, "  its emblem never: ours instead, nothing of it left")
GetGuildTabardFiles = nil
click(T_.banks()[1])

--------------------------------------------------------------------------------
-- Late item data, the tooltip, the clicks
--------------------------------------------------------------------------------

click(rail[5])
local key = cellOf("5060")
check(key ~= nil and key.entry.name == nil, "an item not loaded yet: shown, its name asked for")
local asked = false
for _, id in ipairs(WoW.itemRequests) do if id == 5060 then asked = true end end
check(asked, "  RequestLoadItemDataByID")
key._scripts.OnEnter(key)
check(GameTooltip._link == "item:5060", "a cell's tooltip: its item string")
eq(GameTooltip._lines[#GameTooltip._lines], "Dans la banque : 1", "  and how many are in the bank")
WoW.answerItems()
WoW.advance(0.01)
local warm = cellOf("5060")
eq(warm.entry.name, "Clé inventée", "the item's data arrived: the grid drawn again")
eq(GameTooltip._lines[1], "Clé inventée", "  the cold tooltip set again, with its name (V10)")
eq(GameTooltip._lines[#GameTooltip._lines], "Dans la banque : 1", "  and our line")
warm._scripts.OnLeave(warm)

Panel.Open("core:orange")
ParsePartoutDB.bankTabSel = 3
Panel.Draw()
local cloak = cellOf("14094:12746")
WoW.modifiers.CHATLINK = true
WoW.inserted = {}
click(cloak)
WoW.modifiers.CHATLINK = nil
check(WoW.inserted[1] and WoW.inserted[1]:find("item:14094::::::::::::1:12746", 1, true) ~= nil,
      "Shift-click: the client's full link with its suffix (V10)")
WoW.modifiers.DRESSUP = true
WoW.dressed = {}
click(cloak)
WoW.modifiers.DRESSUP = nil
check(WoW.dressed[1] and WoW.dressed[1]:find("1:12746", 1, true) ~= nil, "Ctrl-click: dressed up with its suffix")
WoW.items[14094].cold = true
WoW.inserted = {}
WoW.modifiers.CHATLINK = true
click(cloak)
WoW.modifiers.CHATLINK = nil
eq(#WoW.inserted, 0, "  no full link yet: nothing linked, never the plain id")
WoW.items[14094].cold = nil

--------------------------------------------------------------------------------
-- The search
--------------------------------------------------------------------------------

ParsePartoutDB.bankTabSel = 1
Panel.Draw()
local box = T_.search()
box:SetText("SOIE")
check(cellOf("4306"):GetAlpha() == 1, "the search: a match stays bright (accents, case)")
check(cellOf("2589"):GetAlpha() < 1 and cellOf("2589").icon._desaturated, "  the rest dimmed, never hidden")
box:SetText("")
check(cellOf("2589"):GetAlpha() == 1, "  cleared: all bright")

--------------------------------------------------------------------------------
-- The states
--------------------------------------------------------------------------------

ParsePartoutDB.banks["core:orange"] = nil
Panel.Draw()
eq(text("empty"), "Aucun relevé de cette banque pour l'instant.", "nothing known: its line")
eq(#filled(), 0, "  an empty grid")
local s2 = snapOf("core:orange", "Parse Orange", T - 60, { ["929"] = 9 })
Live._test.reset()
announce("Bruno Lefort", Bank.Identity(s2).text)
eq(text("empty"), "Un relevé est annoncé, pas encore reçu.", "announced, not received: its line")
ParsePartoutDB.banks["core:orange"] = orange
Panel.Draw()
eq(text("newer"), "Un relevé plus récent est annoncé.", "a newer one announced over the shown one: the gold line")
ParsePartoutDB.banks["core:orange"] = snapOf("core:orange", "Parse Orange", T - 30, {}, 0)
Panel.Draw()
eq(text("empty"), "Aucun objet enregistré pour cette banque.", "a record with no items: the neutral line, never a reason guessed")
check(text("empty") and T_.texts().empty:IsShown() and #filled() == 0, "  no grid")
check(columnsShown() == 0 and not T_.search():IsShown(), "  no slot columns, no search")
eq(T_.frame():GetHeight(), 451, "  the same height")
check(not T_.buttons().single:IsShown() and not T_.buttons().combined:IsShown(), "  no views")
eq(text("plate"), "Banque du core Orange |cffc8963c(lecture seule)|r", "  the plate names the bank")
eq(text("gold"), "0g 0s 0c", "  its gold still shown")
local railShown = 0
for _, b in ipairs(T_.rail()) do if b:IsShown() then railShown = railShown + 1 end end
eq(railShown, 0, "  no rail")
ParsePartoutDB.banks["core:orange"] = orange
fresh()

--------------------------------------------------------------------------------
-- Want: the window's pull
--------------------------------------------------------------------------------

ParsePartoutDB.banks["core:orange"] = orange
Live._test.reset()
WoW.addonSent = {}
announce("Bruno Lefort", Bank.Identity(s2).text)
WoW.advance(Live.WANT_GAP + 1)
Live._test.reset()
WoW.addonSent = {}
Panel.Open("core:orange")
eq(sentBQ(), 1, "Want: opening on a bank with a newer record asks a holder at once")
check(Live._test.pull() ~= nil, "  a pull runs")
eq(text("footer"), "Mise à jour en cours…", "  the money bar says it updates")
check(not Live.Want("core:orange"), "  never a second while one runs")
answer("Bruno Lefort", s2)
check(Live._test.pull() == nil, "  the pull completes")
ParsePartoutDB.bankTabSel = 2
Panel.Draw()
eq(cellOf("929") and cellOf("929").entry.count, 9, "  the window shows the new snapshot")
eq(text("footer"), "", "  and no longer once done")

-- V5: one holder announcing two banks: the second not asked within its minute.
local g2 = snapOf(Bank.GUILD, "Parse Partout", T - 30, { ["2589"] = 41 })
announce("Bruno Lefort", Bank.Identity(s2).text, Bank.Identity(g2).text)
WoW.addonSent = {}
click(T_.banks()[1])
eq(sentBQ(), 0, "V5: a switch within 60 s of the last pull asks nothing")
WoW.advance(Live.WANT_GAP)
check(Live.Want("guild#3"), "  past it, the second bank's pull starts")
eq(sentBQ(), 1, "  one BQ")
fresh()

-- Not in combat; an announcement for the bank shown starts one.
Panel.Open("core:orange")
WoW.combat = true
check(not Live.Want("core:orange"), "Want: never in combat")
WoW.combat = false
Panel.Close()

-- V7: an announcement from an offline holder starts nothing until it is online.
local s3 = snapOf("core:orange", "Parse Orange", T - 10, { ["929"] = 10 })
Live._test.reset()
WoW.advance(Live.WANT_GAP + 1)
local function row(guid) for _, m in ipairs(WoW.guild.members) do if m.guid == guid then return m end end end
row(DORA).online = false
PP.Roster.Update()
WoW.advance(Rec.COALESCE + 0.1)
Panel.Open("core:orange")
WoW.addonSent = {}
announce("Dora Faure", Bank.Identity(s3).text)
eq(sentBQ(), 0, "V7: announced by an offline holder: nothing asked")
check(Live._test.pull() == nil, "  no pull")
row(DORA).online = true
PP.Roster.Update()
WoW.advance(Rec.COALESCE + 0.1)
announce("Dora Faure", Bank.Identity(s3).text)
eq(sentBQ(), 1, "  heard again from it online: asked at once (the bank shown)")
fresh()

--------------------------------------------------------------------------------
-- V6: what the player may see, re-read on every redraw
--------------------------------------------------------------------------------

ParsePartoutDB.banks["core:orange"] = orange
Panel.Open("core:orange")
ParsePartoutDB.bankTabSel = 1
Panel.Draw()
local hovered = cellOf("2589")
hovered._scripts.OnEnter(hovered)
check(GameTooltip:GetOwner() == hovered, "a cell hovered")
WoW.guild.members[1].note = ""                 -- Aline leaves Orange
PP.Roster.Update()
WoW.advance(Rec.COALESCE + 0.1)
check(T_.shown() ~= "core:orange", "V6: no longer Orange's: its bank leaves the window")
eq(T_.shown(), "guild#3", "  back on the first bank listed")
check(GameTooltip:GetOwner() ~= hovered or not GameTooltip:IsShown(), "  the hovered cell's tooltip gone")
eq(bankButtons(), "Banque de la guilde", "  one button left")
WoW.guild.members[1].note = "Parse Orange"
PP.Roster.Update()
WoW.advance(Rec.COALESCE + 0.1)
eq(bankButtons(), "Banque de la guilde|Banque du core Orange", "  back in Orange: its button again")

-- The age's tooltip hovered while the snapshot changes (Codex on #220).
Panel.Open("core:orange")
local age = T_.texts().age
age._scripts.OnEnter(age)
check(GameTooltip._lines[1]:find("Banque Orange", 1, true) ~= nil, "the age hovered: the recorder")
local fresher = snapOf("core:orange", "Parse Orange", T - 5, { ["929"] = 4 })
fresher.byName = "Garde Coffre"
ParsePartoutDB.banks["core:orange"] = fresher
Panel.Draw()
check(GameTooltip:GetOwner() == age and GameTooltip._lines[1]:find("Garde Coffre", 1, true) ~= nil,
      "  a fresher snapshot shown: the tooltip names its recorder")
eq(GameTooltip._lines[2], "Empreinte " .. Bank.Identity(fresher).hash, "  and its fingerprint")
WoW.guild.members[1].note = ""                 -- out of Orange: back on the guild's bank
PP.Roster.Update()
WoW.advance(Rec.COALESCE + 0.1)
eq(GameTooltip._lines[2], "Empreinte " .. Bank.Identity(guild).hash, "  another bank shown: the tooltip follows it")
ParsePartoutDB.banks["guild#3"] = nil
Panel.Draw()
check(GameTooltip:GetOwner() ~= age, "  a bank with no snapshot: the tooltip goes")
ParsePartoutDB.banks["guild#3"], ParsePartoutDB.banks["core:orange"] = guild, orange
WoW.guild.members[1].note = "Parse Orange"
PP.Roster.Update()
WoW.advance(Rec.COALESCE + 0.1)

-- A demotion: the guild's bank at another rank.
ParsePartoutDB.bankShown = "guild#3"
WoW.guild.members[1].rank = 4
PP.Roster.Update()
WoW.advance(Rec.COALESCE + 0.1)
check(T_.shown() ~= "guild#3", "  a rank change: the old rank's guild bank leaves")
WoW.guild.members[1].rank = 3
PP.Roster.Update()
WoW.advance(Rec.COALESCE + 0.1)

-- Orange's assignment cleared: no button.
Live._test.reset()
local realTeam = Rec.Team
Rec.Team = function(t) if t == "orange" then return nil end return realTeam(t) end
Panel.Draw()
eq(bankButtons(), "Banque de la guilde", "  a core's assignment cleared: its button gone")
Rec.Team = realTeam
Panel.Draw()

-- An unreadable guild name: the window waits, as /pp banque does.
local name = WoW.guild.name
WoW.guild.name = nil
Panel.Draw()
eq(text("empty"), PP.L("BANK_LIST_NOROSTER"), "  the guild's name unread: the window waits")
WoW.guild.name = name
Panel.Draw()
Panel.Close()

--------------------------------------------------------------------------------
-- V4: combat and loading screens; a queued redraw dropped
--------------------------------------------------------------------------------

WoW.combat = true
newChat()
check(not Panel.Open(), "never opened in combat")
check(chatHas("pas en combat"), "  one line says why")
WoW.combat = false
Panel.Open()
WoW.fire("PLAYER_REGEN_DISABLED")
check(not T_.frame():IsShown(), "combat starting closes it")
Panel.Open()
WoW.fire("PLAYER_LEAVING_WORLD")
check(not T_.frame():IsShown(), "a loading screen closes it")
check(not Panel.Open(), "  and it can't open during one")
WoW.fire("PLAYER_ENTERING_WORLD")
check(Panel.Open(), "  open again after")

-- A redraw queued, then the window closed: it never runs.
WoW.items[5060].cold = true
T_.pending()[5060] = nil
ParsePartoutDB.bankShown, ParsePartoutDB.bankTabSel = "guild#3", "other"
Panel.Draw()
local draws = 0
local realDraw = Panel.Draw
Panel.Draw = function() draws = draws + 1; return realDraw() end
WoW.answerItems()
Panel.Close()
WoW.advance(0.01)
eq(draws, 0, "a redraw queued, the window closed before it: dropped")
Panel.Draw = realDraw

--------------------------------------------------------------------------------
-- The switch, outside Parse Partout, the Annuaire's button
--------------------------------------------------------------------------------

Panel.Open()
PP.Settings.SetBank(false)
check(not T_.frame():IsShown(), "the switch off closes the window")
newChat()
check(not Panel.Open(), "  and it won't open")
check(chatHas("désactivé"), "  one line says so")
local ann = PP.Annuaire
SlashCmdList.PARSEPARTOUT("")
local apanel = ann.Panel()
check(not apanel.bank:IsShown(), "  the Annuaire's Banque button hidden")
PP.Settings.SetBank(true)
check(apanel.bank:IsShown(), "the switch on: the Annuaire's Banque button")
eq(apanel.bank:GetText(), "Banque", "  its label")
click(apanel.bank)
check(T_.frame():IsShown(), "  it opens the window")
Panel.Close()
SlashCmdList.PARSEPARTOUT("")

-- Outside Parse Partout: the account's banks, the rank in the guild bank's name.
WoW.guild.name = "Parse Orange"
PP.Roster.Update()
WoW.advance(Rec.COALESCE + 0.1)
local out = Live.Banks()
check(out and out.outside, "outside Parse Partout: the account's view")
Panel.Open()
eq(bankButtons(), "Banque du core Orange|Banque de la guilde (rang 4)", "  its banks listed by key, the guild bank with its rank")
eq(T_.shown(), "guild#3", "  the bank shown last kept")
GetGuildTabardFiles = function() return 2001, 2002, 2003, 2004, 2005, 2006 end
Panel.Draw()
check(E.crest:IsShown() and E.cloth[1]:GetTexture() == 1001 and E.border[3]:GetTexture() == 1006,
      "  Parse Partout's bank: its kept cloth and border, our emblem")
eq(ParsePartoutDB.bankTabard[1], 1001, "  another guild's tabard never kept as Parse Partout's")
ParsePartoutDB.bankShown = "core:orange"
Panel.Draw()
check(not E.crest:IsShown() and E.cloth[1]:GetTexture() == 2001 and E.mark[1]:GetTexture() == 2003,
      "  the bank of the guild the alt is in: its live tabard")
GetGuildTabardFiles = nil
Panel.Close()

--------------------------------------------------------------------------------
-- Many banks: the switch pages, every bank reachable (Codex on #220)
--------------------------------------------------------------------------------

local many = { outside = true }
for r = 0, 4 do many[#many + 1] = { key = "guild#" .. r, holders = 0 } end
for _, t in ipairs({ "orange", "bleu", "vert" }) do many[#many + 1] = { key = "core:" .. t, holders = 0 } end
check(Panel.ShowDemo(many), "eight banks in the window")
local B = T_.buttons()
local function visible()
    local out = {}
    for i, btn in ipairs(T_.banks()) do
        if btn:IsShown() then
            local _, _, _, x = btn:GetPoint(1)
            check(x + btn:GetWidth() <= 7 + Panel.SWITCH_W + 0.5, "  tab " .. i .. " inside the row")
            out[#out + 1] = btn.key
        end
    end
    return out
end
local seen = visible()
check(#seen < 8 and seen[1] == "guild#0", "  not all fit: the first ones, the shown bank among them")
check(B.swPrev:IsShown() and B.swNext:IsShown(), "  the switch's arrows")
check(not B.swPrev:IsEnabled() and B.swNext:IsEnabled(), "  at the start: only forward")
local guard = 0
while B.swNext:IsEnabled() and guard < 10 do click(B.swNext); guard = guard + 1 end
seen = visible()
eq(seen[#seen], "core:vert", "  forward to the end: the last bank reachable")
check(B.swPrev:IsEnabled() and not B.swNext:IsEnabled(), "  at the end: only back")
eq(T_.shown(), "guild#0", "  paging never changes the bank shown")
for _, btn in ipairs(T_.banks()) do if btn:IsShown() and btn.key == "core:vert" then click(btn) end end
eq(T_.shown(), "core:vert", "  the last bank shown")
check(visible()[#visible()] == "core:vert", "  and still on screen")
while B.swPrev:IsEnabled() do click(B.swPrev) end
eq(visible()[1], "guild#0", "  back to the start")
ParsePartoutDB.bankShown = "core:bleu"
Panel.Draw()
local hasBleu = false
for _, k in ipairs(visible()) do if k == "core:bleu" then hasBleu = true end end
check(hasBleu, "  a bank newly shown comes into view")
Panel.Close()
check(Panel.ShowDemo({ { key = "guild#0", holders = 0 }, { key = "core:orange", holders = 0 } }), "two banks")
check(not B.swPrev:IsShown() and not B.swNext:IsShown(), "  they fit: no arrows")
Panel.Close()

--------------------------------------------------------------------------------
-- A long tab: the columns stack, six across to leave the bar its room
--------------------------------------------------------------------------------

local function big(n)
    local its = {}
    for i = 1, n do its["2589:" .. (1000 + i)] = 1 end
    return { { key = "guild#0", holders = 0, snap = snapOf(Bank.GUILD, "Parse Partout", T - 60, its) } }
end
ParsePartoutDB.bankView, ParsePartoutDB.bankTabSel = "single", 1
check(Panel.ShowDemo(big(Panel.SINGLE_SLOTS)), "a tab of 98 items")
eq(#filled(), 98, "  every item drawn")
eq(columnsShown(), 7, "  the seven columns hold them: nothing to scroll")
Panel.Close()
check(Panel.ShowDemo(big(Panel.SINGLE_SLOTS + 1)), "99 items")
eq(#filled(), 99, "  every item drawn")
eq(columnsShown(), 12, "  six columns across, a second band below")
local _, _, _, cx, cy = cellOf("2589:1085"):GetPoint(1)
eq(cy, -(311 + 3), "  the 85th item: the second band's first row (12 a row)")
eq(cx, 7, "  in its first slot")
check(T_.scroll():IsShown(), "  the grid's scroll frame shown")
local longBank = big(Panel.SINGLE_SLOTS + 1)[1]
local twoBanks = { longBank, { key = "core:orange", holders = 0 } }
Panel.Close()
check(Panel.ShowDemo(twoBanks), "a long tab, then a bank with no record (Codex on #220)")
ParsePartoutDB.bankShown = "core:orange"
Panel.Draw()
check(not T_.scroll():IsShown(), "  the empty state: no scroll frame, so no bar left from the bank before")
ParsePartoutDB.bankShown = "guild#0"
Panel.Draw()
check(T_.scroll():IsShown() and #filled() == 99, "  back on the long tab: the scroll frame again")
Panel.Close()

--------------------------------------------------------------------------------
-- The default view, the coins
--------------------------------------------------------------------------------

ParsePartoutDB.bankView = nil
check(Panel.ShowDemo({ { key = "guild#0", holders = 0, snap = guild } }), "a player who never chose a view")
local hs = 0
for _, h in ipairs(T_.heads()) do if h:IsShown() then hs = hs + 1 end end
check(hs > 1, "  opens on Côte à côte (the owner, #220)")
Panel.Close()
ParsePartoutDB.bankView = "single"

GOLD_AMOUNT_TEXTURE, SILVER_AMOUNT_TEXTURE, COPPER_AMOUNT_TEXTURE = "%dG", "%dS", "%dC"
eq(Panel.Coins(5800000), "580G 0S 0C", "the gold as the vault shows it: zeros included")
eq(Panel.Coins(5812345), "581G 23S 45C", "  each coin")
GOLD_AMOUNT_TEXTURE, SILVER_AMOUNT_TEXTURE, COPPER_AMOUNT_TEXTURE = nil, nil, nil
eq(Panel.Coins(5812345), "581g 23s 45c", "  without the client's strings: GetCoinTextureString")
check(Panel.Coins(nil) == PP.BankLive.Gold(nil), "  unknown gold: its words")

done("test_bank_panel")
