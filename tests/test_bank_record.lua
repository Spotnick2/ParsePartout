-- BankRecord.lua (#189, docs/CORE-BANK.md sections 4, 5 and 8, PR B) on the
-- stub client: the bank guilds' BG records and their resolution into
-- bankSources, the consent, the recorder (one viewable tab, complete or
-- nothing, an empty read never over one with items), the switch. Every name
-- is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local ALINE, CARL = "Player-1-0000A11E", "Player-1-0000CA41"
local BRUNO, DORA = "Player-1-0000B240", "Player-1-0000D07A"
local BANKALT = "Player-1-0000BA4C"
WoW.guild.ranks = { "Guild Master", "Officier", "Core Lead", "Raider", "Member" }
WoW.guild.members[1].rank, WoW.guild.myRank = 4, 4     -- Aline: Member
table.insert(WoW.guild.members, { name = "Bruno Lefort", rank = 2, level = 60, class = "PRIEST", online = true,
                                  guid = BRUNO, note = "Parse Bleu" })
table.insert(WoW.guild.members, { name = "Dora Faure", rank = 4, level = 20, class = "ROGUE", online = true,
                                  guid = DORA, note = "Main: Bruno Lefort" })
local HOME = WoW.guild

local PP = loadAddon()
local Rec, Bank, Wire = PP.BankRecord, PP.Bank, PP.Wire
PP.Roster.Update()
WoW.advance(Rec.COALESCE + 0.1)

-- bankSources is keyed by Bank.NameKey (Codex on #192): looked up the way the
-- vault does, whatever the case.
local function sources()
    local t = rawget(ParsePartoutDB, "bankSources") or {}
    return setmetatable({}, { __index = function(_, name) return t[Bank.NameKey(name)] end })
end
local function setSource(name, team, at)
    ParsePartoutDB.bankSources[Bank.NameKey(name)] = { team = team, at = at, name = name }
end
local function banks() return rawget(ParsePartoutDB, "banks") or {} end
local function sent(kind)
    local out = {}
    for _, m in ipairs(WoW.addonSent) do
        local k, f = Wire.Decode(m.message)
        if k == kind then out[#out + 1] = { f = f, channel = m.chatType } end
    end
    return out
end
local function hear(sender, rev, payload)
    WoW.fire("CHAT_MSG_ADDON", "ParsePartout", Wire.Encode("BG", "1", tostring(rev), "1/1", payload),
             "GUILD", sender, sender, 0, 0, "", 0)
end
local function dump(v, seen)
    seen = seen or {}
    if type(v) ~= "table" then return tostring(v) end
    if seen[v] then return "" end
    seen[v] = true
    local out = {}
    for k, x in pairs(v) do out[#out + 1] = tostring(k) .. "=" .. dump(x, seen) end
    return table.concat(out, ",")
end

--------------------------------------------------------------------------------
-- The bank guilds (section 4)
--------------------------------------------------------------------------------

eq(sources()["Parse Orange"] and sources()["Parse Orange"].team, "orange",
   "at home, a complete directory: the defaults saved for the bank alt")
eq(Rec.LeadTeam(), nil, "Aline, a Member, leads nothing")
eq(select(2, Rec.SetChoice("orange", "Banque Agrume")), "notlead", "  and may name no bank guild")

-- The session's ask (F4): Aline has no BG record of her own, yet asks once.
WoW.addonSent = {}
WoW.advance(PP.Share.FIRST_MAX + 1)
local asks = 0
for _, a in ipairs(sent("AQ")) do if a.f[1] == "BG" then asks = asks + 1 end end
eq(asks, 1, "no record of its own: the session's AQ BG still goes out (ask)")
eq(#sent("BG"), 0, "  and no BG record")
WoW.advance(PP.Share.FIRST_MAX + 1)
asks = 0
for _, a in ipairs(sent("AQ")) do if a.f[1] == "BG" then asks = asks + 1 end end
eq(asks, 1, "  once a session")

-- A lead's record, heard: Bruno leads Bleu by his own note.
local T = GetServerTime()
hear("Bruno Lefort", T, "bleu coffre%20azur@" .. T)
WoW.advance(Rec.COALESCE + 0.1)
eq(sources()["Coffre Azur"] and sources()["Coffre Azur"].team, "bleu", "Bruno's choice: Coffre Azur for Bleu")
eq(sources()["Coffre Azur"] and sources()["Coffre Azur"].name, "coffre azur", "  typed in lower case: kept as he wrote it")
check(rawget(ParsePartoutDB.bankSources, "coffre azur") ~= nil, "  keyed by its folded name")
eq(Bank.NameKey("Élan ÀÉÎ ×"), "élan àéî ×", "NameKey folds the French capitals, never ×")
eq(sources()["Parse Bleu"], nil, "  Bleu's default no longer")
eq(Rec.Team("bleu").by, BRUNO, "  by Bruno")
-- Dora, a Member linked to Bruno by note, never names it (F14).
hear("Dora Faure", T + 5, "bleu Banque%20Vol%C3%A9e@" .. (T + 5))
WoW.advance(Rec.COALESCE + 0.1)
eq(sources()["Banque Volée"], nil, "Dora, linked to Bruno by note: her record counts for nothing")
eq(sources()["Coffre Azur"] and sources()["Coffre Azur"].team, "bleu", "  Bruno's stands")

-- Aline becomes Orange's lead: she names its bank guild.
HOME.members[1].rank, HOME.members[1].note, HOME.myRank = 2, "Parse Orange", 2
PP.Roster.Update()
eq(Rec.LeadTeam(), "orange", "Aline, Core Lead with Parse Orange in her note: Orange's lead")
WoW.addonSent = {}
check(Rec.SetChoice("orange", "  Banque   Agrume "), "she names Banque Agrume")
eq(sources()["Banque Agrume"] and sources()["Banque Agrume"].team, "orange", "  saved for the bank alt at once")
eq(sources()["Parse Orange"], nil, "  Parse Orange no longer")
local at = Rec.Choice("orange").at
WoW.advance(PP.Share.DEBOUNCE + 1)
local bg = sent("BG")
eq(#bg, 1, "  her BG record goes out")
eq(bg[1] and bg[1].f[4], "orange Banque%20Agrume@" .. at, "  the name encoded, its own stamp")
eq(bg[1] and bg[1].channel, "GUILD", "  on GUILD")
eq(select(2, Rec.SetChoice("orange", "Parse Partout")), "home", "Parse Partout itself: refused")
eq(select(2, Rec.SetChoice("orange", string.rep("a", 25))), "long", "a name past 24: refused")
eq(Rec.Choice("orange").name, "Banque Agrume", "  the choice unchanged")
-- A second edit in the same second still stamps newer.
check(Rec.SetChoice("orange", "Banque Agrume"), "the same name saved again")
check(Rec.Choice("orange").at > at, "  stamped newer (F5)")

-- The rev is the lead's own counter (Codex on #192): Orange, then Bleu with a
-- newer choice, then Orange again must still go out newer than Bleu's.
local function lastRev()
    WoW.addonSent = {}
    WoW.advance(PP.Share.DEBOUNCE + 1)
    local b = sent("BG")
    return b[#b] and tonumber(b[#b].f[2]), b[#b] and b[#b].f[4]
end
local revOrange = lastRev()
HOME.members[1].note = "Parse Bleu"
PP.Roster.Update()
eq(Rec.LeadTeam(), "bleu", "Aline moves to Bleu")
WoW.advance(5)
check(Rec.SetChoice("bleu", "Coffre Lagune"), "  names Bleu's bank guild")
local revBleu, payload = lastRev()
check(revBleu and revOrange and revBleu > revOrange, "  her Bleu record newer")
check(payload and payload:find("^bleu "), "  Bleu's")
HOME.members[1].note = "Parse Orange"
PP.Roster.Update()
local revBack
revBack, payload = lastRev()
check(revBack and revBack > revBleu, "back to Orange: her record still newer than her Bleu one")
eq(payload, "orange Banque%20Agrume@" .. Rec.Choice("orange").at, "  Orange's choice, its own stamp kept")
eq(select(2, lastRev()), nil, "  nothing again while it stands")

-- The Options page « Banques »: the lead's field.
local O = PP.Options._test
local optionsPage
for _, p in ipairs(O.pages) do if p.key == "OPTIONS_BANK" then optionsPage = p.frame end end
WoW.advance(PP.Roster.COALESCE)      -- the queued roster read lands: a save waits for it (Codex on #290)
check(not PP.Roster.Pending(), "no roster read left queued")
optionsPage:Show()
check(O.bank:GetChecked(), "options: the switch ticked (on by default)")
eq(O.bankLead:GetText(), "Votre core, Orange, garde sa banque dans la guilde :", "  the lead's line")
check(O.bankBox:IsShown(), "  her field shown")
eq(O.bankBox:GetText(), "Banque Agrume", "  filled with her choice")
eq(O.bankStatus:GetText(), "Actuellement : Banque Agrume", "  the current one")
O.bankBox:SetText("")
O.bankBox:GetScript("OnEnterPressed")(O.bankBox)
eq(Rec.Choice("orange").name, false, "emptied, then Enter: an explicit clear")
eq(O.bankStatus:GetText(), "Actuellement : aucune", "  « aucune »")
eq(sources()["Banque Agrume"], nil, "  no source for Orange any more")
O.bankDefault:GetScript("OnClick")()
eq(Rec.Choice("orange").name, "Parse Orange", "Nom par défaut: the core's name, saved as her choice")
O.bankBox:SetText("Parse Partout")
O.bankSave:GetScript("OnClick")()
eq(O.bankStatus:GetText(), "Parse Partout ne peut pas être la guilde de banque d'un core.", "a refused name: why")
eq(Rec.Choice("orange").name, "Parse Orange", "  nothing saved")
O.bankBox:SetText("Banque Agrume")
O.bankSave:GetScript("OnClick")()
eq(Rec.Choice("orange").name, "Banque Agrume", "Enregistrer saves the field")
eq(O.bankStatus:GetText(), "Actuellement : Banque Agrume", "  shown")
eq(O.bankConsents[1]:IsVisible(), false, "no consent yet: no row")
optionsPage:Hide()

--------------------------------------------------------------------------------
-- The recorder at home (section 5)
--------------------------------------------------------------------------------

WoW.guildBank = {
    tabs = { { viewable = true, slots = { [1] = { 2589, 20 }, [2] = { 2589, 7 }, [5] = { 6266, 1, 1203 } } },
             { viewable = false, slots = { [1] = { 9999, 1 } } } },
    money = 123456, loaded = {},
}
WoW.openBank()
WoW.advance(0.5)
eq(banks()["guild#2"], nil, "the vault open: not read before the window's updates settle")
WoW.advance(1)
local s = banks()["guild#2"]
check(s ~= nil, "then recorded, under the recorder's rank (guild#2)")
eq(s and s.bank, "guild", "  Parse Partout's bank")
eq(s and s.src, "Parse Partout", "  its guild")
eq(s and s.rank, 2, "  the rank index")
eq(s and s.by, ALINE, "  by Aline")
eq(s and s.money, 123456, "  the gold")
eq(s and s.items["2589"], 27, "  two stacks summed")
eq(s and s.items["6266:1203"], 1, "  a random suffix kept apart")
eq(s and s.items["9999"], nil, "  a tab not viewable never read")
eq(#WoW.guildBankQueries, 0, "  nothing asked of the server, no tab selected")
local saved = dump(rawget(ParsePartoutDB, "banks"))
check(not saved:find("|Hitem", 1, true) and not saved:find("Invented", 1, true), "  no link, no tab name saved")

-- A deposit while open: recorded again.
WoW.guildBank.tabs[1].slots[9] = { 4306, 5 }
WoW.fire("GUILDBANKBAGSLOTS_CHANGED")
WoW.advance(1.5)
eq(banks()["guild#2"].items["4306"], 5, "a deposit while the vault is open: recorded again")
WoW.guildBank.money = 200000
WoW.fire("GUILDBANK_UPDATE_MONEY")
WoW.advance(1.5)
eq(banks()["guild#2"].money, 200000, "gold alone deposited (the money event only): recorded again")
-- Gold withdrawn, then the vault closed before the settle (Codex on #192):
-- the balance already saved.
WoW.guildBank.money = 150000
WoW.fire("GUILDBANK_UPDATE_MONEY")
eq(banks()["guild#2"].money, 150000, "gold withdrawn: the balance saved at once, before any close")
WoW.closeBank()
WoW.advance(2)
eq(banks()["guild#2"].money, 150000, "  closed right after: it stands")
eq(banks()["guild#2"].items["4306"], 5, "  the items untouched")
WoW.guildBank.money = 200000
WoW.openBank()
WoW.advance(1.5)
WoW.combat = true
WoW.guildBank.money = 1
WoW.fire("GUILDBANK_UPDATE_MONEY")
eq(banks()["guild#2"].money, 200000, "in combat: the gold not saved")
WoW.combat = false
WoW.guildBank.money = 200000
WoW.closeBank()
WoW.guildBank.tabs[1].slots[9] = nil
WoW.fire("GUILDBANKBAGSLOTS_CHANGED")
WoW.advance(2)
eq(banks()["guild#2"].items["4306"], 5, "closed: nothing read")

-- The money event at the open, before any slots: never starts the read.
WoW.guildBank.money = 300000
WoW.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.GuildBanker)
WoW.fire("GUILDBANK_UPDATE_MONEY")
WoW.advance(2)
eq(banks()["guild#2"].money, 200000, "the money event before the slots: nothing read")
WoW.closeBank()
WoW.guildBank.money = 200000

-- Two viewable tabs: nothing (FOREVER-PROBE.md, B2).
local before = banks()["guild#2"]
WoW.guildBank.tabs[2].viewable = true
WoW.openBank()
WoW.advance(2)
eq(banks()["guild#2"], before, "two viewable tabs: nothing recorded")
eq(Rec._test.stats().multitab, 1, "  counted")
check(Rec.StateText():find("plus d'un onglet", 1, true) ~= nil, "  /pp erreurs says so")
WoW.closeBank()
WoW.guildBank.tabs[2].viewable = false

-- An unfilled cache reads empty: never over a snapshot with items.
WoW.guildBank.loaded = {}
WoW.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.GuildBanker)
WoW.fire("GUILDBANKBAGSLOTS_CHANGED")
WoW.advance(2)
eq(banks()["guild#2"], before, "an empty read: the snapshot with items kept")
eq(Rec._test.stats().kept, 1, "  counted")
WoW.closeBank()

-- A slot without its link yet: incomplete, tried again.
WoW.guildBank.tabs[1].slots[1][4] = true
WoW.openBank()
WoW.advance(1.2)
eq(banks()["guild#2"], before, "a slot without its link: nothing recorded")
eq(Rec._test.stats().incomplete, 1, "  an incomplete read")
WoW.guildBank.tabs[1].slots[1][4] = nil
WoW.advance(Rec.RETRY + 0.1)
check(banks()["guild#2"] ~= before, "  tried again: recorded once the link is there")
WoW.closeBank()

-- Combat: nothing at an open in combat; a read due in combat waits for its end.
before = banks()["guild#2"]
WoW.combat = true
WoW.openBank()
WoW.advance(2)
eq(banks()["guild#2"], before, "opened in combat: nothing")
WoW.combat = false
WoW.closeBank()
WoW.openBank()
WoW.combat = true
WoW.advance(2)
eq(banks()["guild#2"], before, "combat before the read: nothing yet")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.advance(1.5)
check(banks()["guild#2"] ~= before, "  read once combat ends, the vault still open")
WoW.closeBank()

-- The switch off: inert.
before = banks()["guild#2"]
PP.Settings.SetBank(false)
WoW.addonSent = {}
WoW.openBank()
WoW.advance(2)
eq(banks()["guild#2"], before, "the switch off: nothing recorded")
check(Rec.StateText():find("désactivées", 1, true) ~= nil, "  /pp erreurs says off")
check(not Rec.SetChoice("orange", "Autre Banque"), "  no choice saved")
hear("Bruno Lefort", T + 10, "bleu Autre%20Coffre@" .. (T + 10))
WoW.advance(PP.Share.FIRST_MAX + PP.Share.DEBOUNCE + 2)
eq(sources()["Autre Coffre"], nil, "  no record received")
eq(#sent("BG"), 0, "  nor sent")
WoW.closeBank()
PP.Settings.SetBank(true)

--------------------------------------------------------------------------------
-- On the bank alt, in the bank guild (F1, F2, F13)
--------------------------------------------------------------------------------

local function bankAlt(guildName)
    WoW.playerName, WoW.playerSurname = "Basile", "Coffre"
    WoW.guild = { name = guildName, realm = "Doomhowl", myRank = 2, ranks = { "Chef", "Adjoint", "Banquier" },
                  members = { { name = "Basile Coffre", rank = 2, level = 1, class = "MAGE", online = true, guid = BANKALT } } }
    PP.Roster.Update()
end
bankAlt("Banque Agrume")
eq(sources()["Banque Agrume"] and sources()["Banque Agrume"].team, "orange", "the bank alt reads the saved table")
-- The question (a frame of ours, #302): shown or not, its answers.
local function box() return rawget(_G, Rec.FRAME) end
local function asked() local q = box(); return q ~= nil and q:IsShown() end
local function click(yes) local b = yes and box().yes or box().no; b._scripts.OnClick(b, "LeftButton") end
local function dismiss() if box() then box():Hide() end end
eq(box(), nil, "no question built before it is needed")
WoW.guildBank = { tabs = { { viewable = true, slots = { [3] = { 13444, 12 } } } }, money = 900, loaded = {} }
WoW.openBank()
WoW.advance(2)
eq(banks()["core:orange"], nil, "first visit: nothing recorded before consent")
check(asked(), "  the question shows")
eq(box().text:GetText(), "Partager la banque de Banque Agrume avec le core Orange ?", "  naming the guild and the core")
eq(box().yes:GetText() .. "/" .. box().no:GetText(), YES .. "/" .. NO, "  Oui, Non")
local function listed()
    local n = 0
    for _, name in ipairs(UISpecialFrames) do if name == Rec.FRAME then n = n + 1 end end
    return n
end
eq(listed(), 1, "  Escape closes it (UISpecialFrames)")
click(true)
check(not asked(), "  answered: closed")
WoW.advance(1.5)
s = banks()["core:orange"]
check(s ~= nil, "Oui: recorded at once")
eq(s and s.src, "Banque Agrume", "  its guild")
eq(s and s.by, BANKALT, "  by the bank alt")
eq(s and s.items["13444"], 12, "  its items")
WoW.closeBank()
eq(ParsePartoutDB.bankConsent["Banque Agrume"].team, "orange", "the consent saved, bound to Orange")
dismiss()
WoW.openBank()
WoW.advance(1.5)
check(not asked(), "  asked once: no question again")
check(banks()["core:orange"].at >= s.at, "  recorded again")
WoW.closeBank()
eq(banks()["core:orange"].byName, "Basile Coffre", "the recorder's name kept with it (#217)")

-- /pp banque on the bank alt, outside Parse Partout (#217): the account's
-- banks, Orange's named by its recorder; a stale one of another guild left out.
ParsePartoutDB.banks["core:bleu"] = { v = Bank.SNAPSHOT, bank = "core:bleu", src = "Vieux Coffre", at = T - 10,
                                      by = BANKALT, rank = 2, money = 5, items = { ["2589"] = 1 } }
newChat()
SlashCmdList.PARSEPARTOUT("banque texte")
check(chatHas("Hors de Parse Partout : les banques que ce compte a relevées ou reçues"), "/pp banque outside Parse Partout: the account's banks")
check(chatHas("Banque du core Orange %(Banque Agrume%) : relevée"), "  Orange's, its guild still Orange's")
check(chatHas("par Basile Coffre %(ce compte%) ; empreinte " .. Bank.Identity(banks()["core:orange"]).hash),
      "  by this account's character, with its fingerprint")
check(not chatHas("Vieux Coffre"), "  not Bleu's from a guild no longer Bleu's")
check(not chatHas("pas encore lue"), "  never the roster's wait")
local held = ParsePartoutDB.banks
ParsePartoutDB.banks = {}
newChat()
SlashCmdList.PARSEPARTOUT("banque texte")
check(chatHas("aucun relevé de banque à jour sur ce compte"), "  nothing held: says so")
ParsePartoutDB.banks = { ["core:bleu"] = held["core:bleu"] }
newChat()
SlashCmdList.PARSEPARTOUT("banque texte")
check(chatHas("aucun relevé de banque à jour sur ce compte"), "  only a bank of a guild no longer its core's: none current (Codex on #218)")
check(not chatHas("Vieux Coffre"), "  and not listed")
ParsePartoutDB.banks = held
held["core:bleu"] = nil

-- The guild moved to another core (F13): asked again, nothing recorded meanwhile.
setSource("Banque Agrume", "bleu", T)
before = banks()["core:orange"]
dismiss()
WoW.openBank()
WoW.advance(2)
eq(banks()["core:bleu"], nil, "a guild now Bleu's: nothing recorded on Orange's consent")
check(asked(), "  asked again, for Bleu")
eq(listed(), 1, "  the same box")
click(false)
WoW.advance(2)
eq(banks()["core:bleu"], nil, "Non: nothing recorded")
WoW.closeBank()
eq(ParsePartoutDB.bankConsent["Banque Agrume"].allowed, false, "  the refusal saved")
dismiss()
WoW.openBank()
WoW.advance(2)
check(not asked(), "  and not asked again")
eq(banks()["core:bleu"], nil, "  nor recorded")
WoW.closeBank()
eq(banks()["core:orange"], before, "Orange's snapshot untouched")

-- The Options page on the bank alt: no field, the consent listed and changed there.
optionsPage:Show()
eq(O.bankBox:IsVisible(), false, "options on the bank alt: no field")
check(O.bankLead:GetText():find("Seul le meneur", 1, true) ~= nil, "  a line saying only a lead chooses")
eq(O.bankConsents[1].label:GetText(), "Banque Agrume, pour le core Bleu", "  the consent listed")
eq(O.bankConsents[1]:GetChecked(), false, "  unticked (Non)")
O.bankConsents[1]:SetChecked(true)
O.bankConsents[1]:GetScript("OnClick")(O.bankConsents[1])
eq(Rec.Consent("Banque Agrume", "bleu"), true, "  ticked: allowed")
WoW.openBank()
WoW.advance(1.5)
optionsPage:Hide()
check(banks()["core:bleu"] ~= nil, "  and the next open records it")
WoW.closeBank()

-- A guild no core names: nothing, no question.
bankAlt("Guilde Sans Core")
dismiss()
WoW.openBank()
WoW.advance(2)
check(not asked(), "a guild bankSources doesn't name: no question")
local count = 0
for _ in pairs(banks()) do count = count + 1 end
eq(count, 3, "  nothing recorded (still guild#2, core:orange and core:bleu)")
WoW.closeBank()

-- The question answered after the vault closed: the consent saved, nothing read.
bankAlt("Coffre Tardif")
setSource("Coffre Tardif", "mauve", T)
dismiss()
WoW.openBank()
WoW.closeBank()
click(true)
WoW.advance(2)
eq(banks()["core:mauve"], nil, "Oui after the vault closed: nothing read")
eq(Rec.Consent("Coffre Tardif", "mauve"), true, "  the consent saved")

-- The switch off: no question at a bank guild's vault.
bankAlt("Coffre Muet")
setSource("Coffre Muet", "gris", T)
dismiss()
WoW.openBank()
WoW.closeBank()
check(asked(), "asked")
PP.Settings.SetBank(false)
check(not asked(), "the switch off: the question still open is hidden (Codex on #192)")
click(true)
eq(Rec.Consent("Coffre Muet", "gris"), nil, "  a Oui landing anyway saves nothing")
click(false)
eq(Rec.Consent("Coffre Muet", "gris"), nil, "  nor a Non")
dismiss()
WoW.openBank()
WoW.advance(2)
check(not asked(), "the switch off: no question at a bank guild's vault")
WoW.closeBank()
PP.Settings.SetBank(true)
WoW.openBank()
check(asked(), "  on again: asked, as nothing was saved")
WoW.closeBank()

-- Escape closes the question without an answer (Codex on #192: UISpecialFrames
-- hides it): asked again at the next open.
dismiss()
eq(Rec.Consent("Coffre Muet", "gris"), nil, "Escape: no refusal saved")
dismiss()
WoW.openBank()
check(asked(), "  asked again at the next open")
WoW.closeBank()
ParsePartoutDB.bankSources[Bank.NameKey("Coffre Tardif")], ParsePartoutDB.bankSources[Bank.NameKey("Coffre Muet")] = nil, nil

-- A guild a lead wrote in another case (Codex on #192): Bruno's "coffre
-- azur" is the client's "Coffre Azur".
bankAlt("Coffre Azur")
dismiss()
WoW.openBank()
WoW.advance(2)
check(asked(), "Bruno's « coffre azur »: the vault of « Coffre Azur » asks")
check(box().text:GetText():find("Bleu", 1, true), "  for Bleu")
click(true)
WoW.advance(1.5)
eq(banks()["core:bleu"] and banks()["core:bleu"].src, "Coffre Azur", "  recorded, under the client's name")
WoW.closeBank()

-- Outside Parse Partout nothing of the guild's is read: bankSources stands.
eq(sources()["Banque Agrume"] and sources()["Banque Agrume"].team, "bleu", "away from home, the table isn't rewritten")

-- A resolution refreshes the settings only where the player sees them.
do
    local O, all, seen = PP.Options, 0, 0
    local refresh, shown, resolve = O.Refresh, O.RefreshShown, Rec.Resolve
    O.Refresh, O.RefreshShown = function() all = all + 1 end, function() seen = seen + 1 end
    Rec.Resolve = function() end
    WoW.guild.name = "Parse Partout"
    PP.Roster.Update()
    all, seen = 0, 0
    WoW.guild.members[1].level = 59
    PP.Roster.Update()
    WoW.advance(Rec.COALESCE + 0.1)
    check(seen > 0 and all == 0, "a resolution asks for a refresh of what is on screen alone (" .. seen .. "/" .. all .. ")")
    O.Refresh, O.RefreshShown, Rec.Resolve = refresh, shown, resolve
end

done("test_bank_record")
