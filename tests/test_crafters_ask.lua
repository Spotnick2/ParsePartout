-- CraftersAsk.lua and AskLive.lua (#90, docs/CRAFTERS-CHAT.md section 4):
-- the links "!pp craft" reads, then the command on the stub client: a
-- guildmate's question in guild chat, our claim over the addon channel and
-- its echo, the whisper with who can make it; nothing in guild chat; the
-- switch, combat and an instance; the transport keeping only PA's echo.
-- Every name and id is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")
local function has(text, part, what) check(text:find(part, 1, true) ~= nil, what .. ": " .. text) end

--------------------------------------------------------------------------------
-- The key: the first complete link
--------------------------------------------------------------------------------

local pure = loadPure("Directory.lua", "CraftersAsk.lua", "CraftersNames.lua")
local CA = pure.CraftersAsk
local ITEM = "|cffffffff|Hitem:7001::::::::60:::::|h[Potion de vigueur]|h|r"
eq(CA.Key(ITEM), "i7001", "an item link: its id")
eq(CA.Key("|cff71d5ff|Hspell:5003:0|h[Enchantement]|h|r"), "e5003", "a spell link: an enchantment's key")
eq(CA.Key("|cffffd000|Henchant:20023|h[Enchanter des bottes]|h|r"), "e20023", "an enchant link (a profession's)")
eq(CA.Key("pour mon alt " .. ITEM .. " merci"), "i7001", "text around the link")
eq(CA.Key("|Hquest:123:60|h[Une quête]|h puis " .. ITEM), "i7001", "a link of another kind skipped")
eq(CA.Key("Potion de vigueur"), nil, "a name without its link: no link")
eq(CA.Key(""), nil, "nothing after the word")
eq(CA.Key(nil), nil, "  nor nil")
eq(CA.Key("||Hitem:7001|h[Faux]|h"), nil, "a typed | (doubled): not a link")
eq(CA.Key("|||Hitem:7001|h[Vrai]|h"), "i7001", "  a typed | then a real link")
eq(CA.Key("|Hitem:7001|h[Pas fermé]"), nil, "a link without its closing |h: nothing")
eq(CA.Key("|Hitem:007001:0|h[Zéros]|h"), "i7001", "the id normalized")

-- A typed name (section 4.3).
eq(CA.Typed("Ironwood blade"), "nironwoodblade", "a typed name, folded")
eq(CA.Typed("  [IRONWOOD   Blade] "), "nironwoodblade", "  capitals, brackets and spaces aside")
eq(CA.Typed("Épée d’Éloïse"), "nepeedeloise", "  accents and the curly apostrophe")
eq(CA.Typed("Épée d'Éloïse"), CA.Typed("epee d eloise"), "  as the plain one")
eq(CA.Typed("Épée dÉloïse"), CA.Typed("Épée d'Éloïse"), "  or with the apostrophe left out (Codex on #305)")
eq(CA.Typed("Enchant Boots Speed"), CA.Typed("Enchant Boots - Speed"), "  a dash left out")
eq(CA.Typed("Enchevetrement"), "nenchevetrement", "a word that only starts as « Ench. » does")
eq(CA.Typed("Ench. de bottes (Esprit)"), CA.Typed("enchantement de bottes esprit"), "the client's short « Ench. » and the whole word")
eq(CA.Typed("[Ench. de bottes (Esprit)]"), CA.Typed("enchantement de bottes esprit"), "  in brackets too")
eq(CA.Typed(""), nil, "nothing typed")
eq(CA.Typed(" ?! "), nil, "  nor only signs")
eq(CA.Typed(nil), nil, "  nor nil")
eq(CA.Typed("|Hquest:1|h[Une quête]|h"), nil, "a link we don't read: not a name")
eq(CA.Typed(("a"):rep(CA.MAX_NAME)), "n" .. ("a"):rep(CA.MAX_NAME), "up to 80 bytes")
eq(CA.Typed(("a"):rep(CA.MAX_NAME + 1)), nil, "  longer: a sentence")
local ix = CA.Index({ i1 = "Radiant Gloves|Gants", i2 = "Radiant gloves|Autres gants", e1 = "Same" })
eq(ix.radiantgloves, false, "a name two items share")
eq(tostring(ix.gants) .. tostring(ix.autresgants) .. tostring(ix.same), "i1i2e1", "  their other names, and a single one")
eq(CA.Index({ i1 = "Same", i2 = "Same", i3 = "same" }).same, false, "  or three")
eq(CA.Index({ i1 = "Épée|Epee" }).epee, "i1", "one item's two names alike: its own")
ix = CA.Index(pure.CraftersNames)
eq(ix.ironwoodblade, "i279259", "the shipped names: English")
eq(ix.lameenboisdefer, "i279259", "  French")
eq(ix[CA.Typed("Elixir dagilite mineure"):sub(2)], "i2457", "  French, its apostrophe left out")
eq(ix[CA.Fold("Enchant Boots - Speed")], "e1328948", "  an enchantment")
local long = 0
for name in pairs(ix) do if #name > CA.MAX_NAME then long = long + 1 end end
eq(long, 0, "  none too long to be asked")

--------------------------------------------------------------------------------
-- On the client
--------------------------------------------------------------------------------

local function guidOf(id) return string.format("Player-4395-%08X", id) end
local function member(name, id, extra)
    local m = { name = name, rank = 4, level = 60, class = "MAGE", className = "Mage", zone = "Orgrimmar",
                note = "", online = false, guid = guidOf(id) }
    for k, v in pairs(extra or {}) do m[k] = v end
    return m
end
WoW.playerName, WoW.playerSurname = "Élodie", "Marchand"
WoW.guild = {
    name = "Parse Partout", myRank = 5,
    ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member", "Initiate" },
    members = {
        member("Élodie Marchand", 910001, { online = true }),
        member("Fabien Roux", 910002, { online = true }),
        member("Zoé Martin", 910009, { online = true }),
    },
}
local RECIPES = {
    [5001] = { spell = 5001, line = 171, makes = 7001, level = 20, reagents = { 7101, 2 } },
}
WoW.items = { [7001] = { name = "Potion de vigueur", class = 0, sub = 1, quality = 1 },
              [7002] = { name = "Bâton tordu", class = 2, sub = 10, quality = 1 } }
WoW.pack = { format = 1, built = WoW.epoch - 86400, guild = 212003, chars = {
    [910001] = { p = { { 171, 300, 300, { 5001 } } } },
    [910002] = { p = { { 171, 280, 300, { 5001 } } } },
} }

local PP = loadAddon()
local lib = LibStub:NewLibrary("LibForeverRecipes-Ask", 1)
function lib:Revision() return 1 end
function lib:Recipe(spell) return RECIPES[spell] end
function lib:Recipes()
    local k
    return function()
        local r
        k, r = next(RECIPES, k)
        return k, r
    end
end
PP.CraftersLive.LIB = "LibForeverRecipes-Ask"
local Ask = PP.Ask
local core = PP.AskLive.Core()
check(core ~= nil, "the core starts at login")
WoW.fire("GUILD_ROSTER_UPDATE")
WoW.advance(1)
check(PP.Roster.Home(), "  in Parse Partout")

-- A question puts no item in a category, the page's work (docs/MEMORY-AUDIT.md).
local placed, realPlace = 0, PP.CraftersData.Place
PP.CraftersData.Place = function(...) placed = placed + 1 return realPlace(...) end
local ZOE = guidOf(910009)
-- A line of guild chat, as the client gives it: the 12th argument the GUID.
local function guildSays(text, name, guid)
    WoW.fire("CHAT_MSG_GUILD", text, name or "Zoé Martin", "", "", name or "Zoé Martin", "", 0, 0, "", 0, 1, guid or ZOE)
end
local function claims()
    local n = 0
    for _, m in ipairs(WoW.addonSent) do if m.message:find("\tPA\t", 1, true) then n = n + 1 end end
    return n
end
local function whispers()
    local out = {}
    for _, m in ipairs(WoW.sentChat) do if m.chatType == "WHISPER" then out[#out + 1] = m end end
    return out
end
local function guildLines()
    local n = 0
    for _, m in ipairs(WoW.sentChat) do if m.chatType == "GUILD" then n = n + 1 end end
    return n
end

-- The session's holdoff: no claim in the first 62 s.
guildSays("!pp craft " .. ITEM)
WoW.advance(10)
eq(claims(), 0, "the first 62 s after login: no claim")
WoW.advance(Ask.HOLDOFF)

guildSays("!pp craft " .. ITEM)
WoW.advance(Ask.DELAY_MIN + Ask.DELAY_STEP * Ask.DELAY_STEPS + 0.1)
eq(claims(), 1, "a question: one claim on the addon channel")
eq(WoW.addonSent[#WoW.addonSent].chatType, "GUILD", "  on GUILD")
eq(#whispers(), 0, "  no answer before the window closes")
WoW.advance(Ask.WINDOW + 1)
local w = whispers()
eq(#w, 1, "the window closed: one whisper")
eq(w[1].target, "Zoé Martin", "  to the asker")
eq(w[1].text, "|cffffffff|Hitem:7001|h[Potion de vigueur]|h|r : 2 en ligne : Élodie Marchand (300), Fabien Roux (280). 2 dans la guilde. (Parse Partout)",
   "  who can make it, then (Parse Partout)")
eq(guildLines(), 0, "nothing written to guild chat")

-- The same question again: settled.
guildSays("!pp artisan " .. ITEM)
WoW.advance(10)
eq(#whispers(), 1, "the same question within 60 s: no second answer")

-- An item the catalogue doesn't have.
guildSays("!pp craft |cffffffff|Hitem:7002|h[Bâton tordu]|h|r")
WoW.advance(10)
w = whispers()
eq(w[#w].text, "|cffffffff|Hitem:7002|h[Bâton tordu]|h|r ne figure pas dans le catalogue des recettes. (Parse Partout)",
   "not in the catalogue: said so")

-- A typed name, in either language: the same answer as the link's.
PP.CraftersNames = { i7001 = "Potion of Vigor|Potion de vigueur", i7002 = "Twin|Jumeau", i7004 = "Twin|Autre" }
local before0, claims0 = #whispers(), claims()
WoW.advance(Ask.SETTLED)
local loaded = {}
local realName = PP.CraftersLive.Name
PP.CraftersLive.Name = function(r, ...) loaded[#loaded + 1] = r.key; return realName(r, ...) end
guildSays("!pp craft potion OF vigor")
eq(loaded[1], "i7001", "a typed name: its item loaded at once, before the answer")
PP.CraftersLive.Name = realName
guildSays("!pp craft Potion of Vigor")
WoW.advance(10)
eq(#whispers(), before0 + 1, "a typed name, twice with other capitals: one whisper")
eq(claims(), claims0 + 1, "  one claim")
has(WoW.addonSent[#WoW.addonSent].message, ":craft:npotionofvigor", "  the name asked, not the item found")
w = whispers()
has(w[#w].text, "Hitem:7001|h[Potion de vigueur]|h|r : 2 en ligne", "  the item's link and who can make it")
guildSays("!pp artisan POTION DE VIGUEUR")
WoW.advance(10)
w = whispers()
has(w[#w].text, "Hitem:7001|h[Potion de vigueur]|h|r : 2 en ligne", "  in French too")
guildSays("!pp craft Potion")
WoW.advance(10)
w = whispers()
eq(w[#w].text, "Je ne trouve aucune recette à ce nom. Écrivez le nom complet, en français ou en anglais, ou mettez le lien de l'objet. (Parse Partout)",
   "a name nobody makes, or a part of one: said so")
guildSays("!pp craft twin")
WoW.advance(10)
w = whispers()
eq(w[#w].text, "Plusieurs objets portent ce nom. Mettez plutôt le lien de l'objet voulu. (Parse Partout)", "one two items share: the link asked for")
WoW.advance(Ask.SETTLED)

-- An item the client doesn't have yet, a spell of the same id: never the
-- spell's link (Codex on #157).
WoW.items[7003] = { name = "Objet froid", class = 0, sub = 1, quality = 1, cold = true }
WoW.spells[7003] = { name = "Sort sans rapport" }
local n = #whispers()
guildSays("!pp craft |cffffffff|Hitem:7003|h[Objet froid]|h|r")
WoW.advance(10)
eq(#whispers(), n, "an item not loaded: no answer, not the spell of its number")
WoW.items[7003].cold = nil
WoW.advance(Ask.SETTLED)
guildSays("!pp craft |cffffffff|Hitem:7003|h[Objet froid]|h|r")
WoW.advance(10)
w = whispers()
check(#w == n + 1 and w[#w].text:find("[Objet froid]", 1, true), "  loaded: the item's own link")

-- In the guild's communications language.
PP.Settings.SetCommLanguage("en")
WoW.advance(Ask.SETTLED)
guildSays("!pp craft " .. ITEM)
WoW.advance(10)
w = whispers()
eq(w[#w].text, "|cffffffff|Hitem:7001|h[Potion de vigueur]|h|r: 2 online: Élodie Marchand (300), Fabien Roux (280). 2 in the guild. (Parse Partout)",
   "in the communications language, English here")
PP.Settings.SetCommLanguage("fr")

-- Busy: combat, an instance.
local before = #whispers()
WoW.advance(Ask.SETTLED)
WoW.inInstance = true
guildSays("!pp craft " .. ITEM)
WoW.advance(10)
eq(#whispers(), before, "in an instance: no answer")
WoW.inInstance = nil
WoW.advance(Ask.SETTLED)
WoW.combat = true
guildSays("!pp craft " .. ITEM)
WoW.advance(10)
eq(#whispers(), before, "in combat: no answer")
WoW.combat = nil

-- A guildmate not in the roster, a GUID that isn't theirs, our own question.
WoW.advance(Ask.SETTLED)
guildSays("!pp craft " .. ITEM, "Inconnu Total", guidOf(999999))
guildSays("!pp craft " .. ITEM, "Zoé Martin", "")
WoW.advance(10)
eq(#whispers(), before, "an asker not in the roster, or without a GUID: nothing")

-- The asker is us: the line in our own chat, no whisper.
newChat()
guildSays("!pp craft " .. ITEM, "Élodie Marchand", guidOf(910001))
WoW.advance(10)
eq(#whispers(), before, "our own question: no whisper")
check(chatHas("Potion de vigueur%]|h|r : 2 en ligne"), "  the line in our own chat")

-- The switch off: guild chat isn't even read.
-- "!pp info" (#168) listens too: off for these, so the craft switch alone counts.
PP.Settings.SetInfoAnswer(false)
eq(rawget(PP.db, "infoAnswer"), false, "!pp info's switch off is saved")
PP.Settings.SetCraftersAnswer(false)
eq(rawget(PP.db, "craftersAnswer"), false, "the switch off is saved")
check(not PP.AskLive._frame:IsEventRegistered("CHAT_MSG_GUILD"), "  guild chat no longer read")
WoW.advance(Ask.SETTLED)
local sent = claims()
guildSays("!pp craft " .. ITEM)
WoW.advance(10)
eq(claims(), sent, "  no claim")
PP.Settings.SetCraftersAnswer(true)
eq(rawget(PP.db, "craftersAnswer"), nil, "on again: the default, nothing saved")
check(PP.AskLive._frame:IsEventRegistered("CHAT_MSG_GUILD"), "  read again")
guildSays("!pp craft " .. ITEM)
WoW.advance(10)
eq(claims(), sent, "  but holding off 62 s: its claims heard so far are missing")
PP.Settings.SetCrafters(false)
check(not PP.AskLive._frame:IsEventRegistered("CHAT_MSG_GUILD"), "the crafters off: guild chat not read either")
PP.Settings.SetCrafters(true)

-- "!pp info" (#168): the addon's pages in one whisper, without the crafters.
PP.Settings.SetCrafters(false)
PP.Settings.SetInfoAnswer(true)
eq(rawget(PP.db, "infoAnswer"), nil, "!pp info on again: the default, nothing saved")
check(PP.AskLive._frame:IsEventRegistered("CHAT_MSG_GUILD"), "  guild chat read for it alone")
WoW.advance(Ask.HOLDOFF + 1)
for _, lang in ipairs({ "fr", "en" }) do
    PP.Settings.SetCommLanguage(lang)
    local n = #whispers()
    guildSays("!pp info s'il vous plaît")
    guildSays("!pp Infos")
    guildSays("!pp Infos", "Fabien Roux", guidOf(910002))
    WoW.advance(10)
    eq(#whispers(), n + 2, "!pp info (" .. lang .. "): one whisper an asker, both spellings one question")
    local w = whispers()[n + 1]
    local text = w and (w.text or w.msg or w[1]) or ""
    check(text:find("https://www.curseforge.com/wow/addons/parse-partout ", 1, true), "  the addon's page")
    check(text:find("https://www.curseforge.com/wow/addons/parse-partout-armurerie ", 1, true), "  the Armory pack's")
    check(#text <= 255, "  in one chat line: " .. #text)
    WoW.advance(Ask.SETTLED)
end
PP.Settings.SetCommLanguage("fr")
local quiet = claims()
guildSays("!pp craft " .. ITEM)
WoW.advance(10)
eq(claims(), quiet, "  the crafters off: !pp craft still unanswered")
PP.Settings.SetCrafters(true)

-- The transport: our own PA echo reaches its handler; HI's is still dropped.
local heard = {}
PP.Comm.On({ "ZZ" }, function() heard[#heard + 1] = "ZZ" end)
PP.Comm.OnAddonMessage("ParsePartout", PP.Wire.Encode("ZZ", "x"), "GUILD", "Élodie Marchand")
eq(#heard, 0, "our own echo of another kind: dropped")
PP.Comm.KEEP_ECHO.ZZ = true
PP.Comm.OnAddonMessage("ParsePartout", PP.Wire.Encode("ZZ", "x"), "GUILD", "Élodie Marchand")
eq(#heard, 1, "  a kind in KEEP_ECHO: handed over")
PP.Comm.KEEP_ECHO.ZZ = nil
eq(PP.Comm.KEEP_ECHO.PA, true, "  PA is one")
eq(PP.Comm.KEEP_ECHO.HI, nil, "  the hello isn't")

-- Every question above, and not one placement; the page's first use does it, once.
local before = placed
PP.CraftersLive._test.reset()
local cmd = PP.CraftersAsk.Command()
for _, key in ipairs({ "i7001", "i7002", "nironwoodblade", "nnothinglikeit" }) do
    cmd.prepare(key)
    cmd.enabled()
    cmd.answer(key, 255)
end
eq(placed, 0, "linked, typed or unknown: no item placed by a question")
eq(before, 0, "  nor in all of the above")
check(PP.CraftersLive.Tree() ~= nil and placed > 0, "the page then places them")
before = placed
PP.CraftersLive.Tree()
cmd.prepare("i7001")
eq(placed, before, "  once")

done("test_crafters_ask")
