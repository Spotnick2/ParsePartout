-- The language: French first, English supported. "auto" follows the client
-- (frFR -> French, anything else -> English); "fr" / "en" force one, from
-- /partout langue or the options page, and every open text follows at once.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PP = loadAddon()
local S = PP.Locale.STRINGS

-- Every key exists in both languages, as a non-empty string, taking the
-- same arguments in the same order (the conversions; "%.0s" takes a name
-- one language leaves out).
local function specs(s)
    local out = {}
    for spec in s:gmatch("%%[%-%d%.]*(%a)") do out[#out + 1] = spec end
    return table.concat(out, " ")
end
for _, pair in ipairs({ { "fr", "en" }, { "en", "fr" } }) do
    local a, b = pair[1], pair[2]
    for key, text in pairs(S[a]) do
        check(type(S[b][key]) == "string" and S[b][key] ~= "", key .. " exists in " .. b)
        if S[b][key] then eq(specs(S[b][key]), specs(text), key .. ": the same format specifiers") end
    end
end
-- No stray "|" in any string: the client reads it as an escape.
for lang, t in pairs(S) do
    for key, text in pairs(t) do
        check(not text:find("|", 1, true), lang .. "." .. key .. " has no stray |")
    end
end

-- auto: the client's locale.
eq(PP.db.language, "auto", "auto by default")
WoW.locale = "frFR"
eq(PP.Locale.Current(), "fr", "a French client gets French")
WoW.locale = "enUS"
eq(PP.Locale.Current(), "en", "an English client gets English")
WoW.locale = "deDE"
eq(PP.Locale.Current(), "en", "any other client gets English")
WoW.locale = "frFR"

-- A missing key falls back to French, then to the key.
S.en.ONLY_FR, S.fr.ONLY_FR = nil, "seulement en français"
SlashCmdList.PARSEPARTOUT("language en")
eq(PP.L("ONLY_FR"), "seulement en français", "a key missing in English falls back to French")
eq(PP.L("NO_SUCH_KEY"), "NO_SUCH_KEY", "an unknown key shows itself")
S.fr.ONLY_FR = nil

-- /partout langue: forces a language, open texts follow, the choice is saved.
newChat()
SlashCmdList.PARSEPARTOUT("")
local w = PP.Window._test.frame()
local panel = PP.Annuaire.Panel()
eq(w._title, "Guild directory", "forced English on a French client")
eq(panel.teams:GetText(), "Teams", "  the directory too")
eq(rawget(ParsePartoutDB, "language"), "en", "the choice is saved")
SlashCmdList.PARSEPARTOUT("langue fr")
eq(w._title, "Annuaire de guilde", "the open window turns French at once")
eq(panel.teams:GetText(), "Équipes", "  and the directory")
local lines = newChat()
check(lines[#lines]:find("langue : Français", 1, true), "/pp langue fr says so, in French")
SlashCmdList.PARSEPARTOUT("langue klingon")
lines = newChat()
check(lines[1]:find("/pp langue auto/fr/en", 1, true), "a bad choice shows the usage")
eq(PP.db.language, "fr", "  and changes nothing")
SlashCmdList.PARSEPARTOUT("langue auto")
eq(rawget(ParsePartoutDB, "language"), "auto", "auto set by hand is kept this session")

-- The options page's dropdown: the page itself changes language.
PP.Options._test.panel:Show()
local dd = PP.Options._test.language
dd:OpenMenu()
eq(#dd._items, 3, "three language choices")
eq(dd._items[1].text, "Celle du jeu", "  named in the page's language")
WoW.pickMenu(dd, 3)
eq(PP.db.language, "en", "the third choice sets English")
WoW.advance(0)
dd:OpenMenu()
check(dd._items[3].selected() and not dd._items[1].selected(), "  only it is marked")
eq(dd._items[1].text, "The game's", "  the choices in English too")
dd:CloseMenu()
eq(PP.Options._test.open:GetText(), "Open the directory", "the page turned English")
eq(w._title, "Guild directory", "  and so did the window")

-- Everything has its French (#40), diagnostics included: a refused event,
-- the fallback before Locale.lua is there, the missing prefix API.
PP.Settings.SetLanguage("fr")
local refusing = { RegisterEvent = function() return false end }
local throwing = { RegisterEvent = function() error("unknown event", 0) end }
newChat()
PP.API.RegisterEvents(refusing, { "SOME_EVENT" })
lines = newChat()
check(lines[1] and lines[1]:find("impossible d'enregistrer|r SOME_EVENT (refusé)", 1, true),
      "a refused event is reported in French")
PP.Settings.SetLanguage("en")
PP.API.RegisterEvents(refusing, { "SOME_EVENT" })
lines = newChat()
check(lines[1] and lines[1]:find("could not register|r SOME_EVENT (refused)", 1, true), "  in English when chosen")
local realL = PP.L
PP.L = nil
PP.API.RegisterEvents(throwing, { "EARLY_EVENT" })
PP.API.RegisterEvents(refusing, { "EARLY_EVENT" })
PP.L = realL
lines = newChat()
check(lines[1] and lines[1]:find("impossible d'enregistrer|r EARLY_EVENT (unknown event)", 1, true),
      "before Locale.lua, the fallback is French")
check(lines[2] and lines[2]:find("(refusé)", 1, true), "  and so is a refusal's")

-- Failures recorded while the addon loads, before its saved language is read
-- (Codex, #41): an English client, French chosen, CHAT_MSG_ADDON refused and
-- no prefix API. /pp erreurs reads them in the language chosen when it runs.
local realInfo = C_ChatInfo
WoW.locale = "enUS"
WoW.REFUSED_EVENTS.CHAT_MSG_ADDON = true
C_ChatInfo = {}
PP.Window.Hide()
ParsePartout = nil
PP = loadAddon({ db = { language = "fr" } })
WoW.REFUSED_EVENTS.CHAT_MSG_ADDON = nil
C_ChatInfo = realInfo
local function listed(cmd)
    newChat()
    SlashCmdList.PARSEPARTOUT(cmd)
    return table.concat(newChat(), "\n")
end
-- Errors are kept as tostring(err), whatever they are (Codex, #41): only
-- API.Text is translated. A table raised with error({...}), one that looks
-- like a key, one with its own __tostring, nil, a number.
local raised = { message = "roster failed" }
local keyLike = { key = "REGISTER_REFUSED" }
local named = setmetatable({}, { __tostring = function() return "named error" end })
PP.API.Fail("raised", raised)
PP.API.Fail("keylike", keyLike)
PP.API.Fail("named", named)
PP.API.Fail("nothing", nil)
PP.API.Fail("code", 3)
-- Tables with __index: one answering every key with a table, one with the
-- Locale key and its own text, one refusing any key that isn't a string.
local anyKey = setmetatable({}, { __index = function() return {} end })
local fakeKey = setmetatable({}, { __index = function() return "REGISTER_REFUSED" end,
                                   __tostring = function() return "original error" end })
local strict = setmetatable({}, { __index = function(_, k)
    if type(k) ~= "string" then error("bad key", 2) end
end })
-- And a __tostring that changes: the text is the one at record time.
local calls = 0
local counting = setmetatable({}, { __tostring = function() calls = calls + 1; return "error #" .. calls end })
check(pcall(PP.API.Fail, "anykey", anyKey), "Fail takes a table with __index")
PP.API.Fail("fakekey", fakeKey)
check(pcall(PP.API.Fail, "strict", strict), "  and one whose __index refuses a table key")
PP.API.Fail("counting", counting)
eq(calls, 1, "  its text taken once, when recorded")
-- A __tostring that gives no string, or raises: Lua 5.1 passes either
-- through. One gives itself, one an API.Text record, one raises.
local selfish = setmetatable({}, {})
getmetatable(selfish).__tostring = function() return selfish end
local posing = setmetatable({}, { __tostring = function() return PP.API.Text("REGISTER_REFUSED") end })
local broken = setmetatable({}, { __tostring = function() error("no text", 0) end })
check(pcall(PP.API.Fail, "selfish", selfish), "Fail takes a table whose __tostring gives itself")
PP.API.Fail("posing", posing)
check(pcall(PP.API.Fail, "broken", broken), "  and one whose __tostring raises")
check(pcall(PP.API.RegisterEvents, { RegisterEvent = function() error(selfish, 0) end }, { "SELFISH_EVENT" }),
      "a registration throwing such a table doesn't raise")
eq(type(PP.eventFailures[#PP.eventFailures].why), "string", "  its error kept as text when recorded")
-- A registration that throws, listed after the reload too.
PP.API.RegisterEvents({ RegisterEvent = function() error("unknown event", 0) end }, { "THROWN_EVENT" })
local okList, fr = pcall(listed, "erreurs")
check(okList, "/pp erreurs never raises, whatever was recorded")
fr = okList and fr or ""
check(fr:find("événement CHAT_MSG_ADDON : refusé", 1, true), "a refusal at load, listed in French by /pp erreurs")
check(fr:find("prefix: C_ChatInfo.RegisterAddonMessagePrefix est absent", 1, true), "  and the missing prefix API")
check(fr:find("raised: " .. tostring(raised), 1, true), "  beside a table raised as an error, as tostring gives it")
check(fr:find("keylike: " .. tostring(keyLike), 1, true), "  one that looks like a key: not translated")
check(fr:find("named: named error", 1, true), "  one with __tostring")
check(fr:find("nothing: nil", 1, true) and fr:find("code: 3", 1, true), "  nil and a number")
check(fr:find("anykey: " .. tostring(anyKey), 1, true), "  a table with __index: its tostring")
check(fr:find("fakekey: original error", 1, true), "  one whose __index answers the marker: its own text, not refused")
check(fr:find("strict: " .. tostring(strict), 1, true), "  one whose __index refuses table keys")
check(fr:find("counting: error #1", 1, true), "  a changing __tostring: the text at record time")
check(fr:find("selfish: (table)", 1, true), "  a __tostring giving no string: its type")
check(fr:find("posing: (table)", 1, true), "  one giving an API.Text record: its type, never translated")
check(fr:find("broken: (table)", 1, true), "  one that raises: its type")
check(fr:find("événement SELFISH_EVENT : (table)", 1, true), "  and the registration that threw one")
check(fr:find("événement THROWN_EVENT : unknown event", 1, true), "  a thrown registration, listed with its error")
SlashCmdList.PARSEPARTOUT("language en")
local en = listed("failures")
check(en:find("event CHAT_MSG_ADDON: refused", 1, true), "  in English once English is chosen")
check(en:find("prefix: C_ChatInfo.RegisterAddonMessagePrefix is missing", 1, true), "  both of them")
check(en:find("raised: " .. tostring(raised), 1, true), "  the raised table unchanged")
eq(type(PP.failures.raised), "string", "an error is kept as a string when recorded")
eq(calls, 1, "  the changing __tostring still read once, after two listings")
eq(PP.API.Reason(raised), tostring(raised), "Reason: a raw table is its tostring, never a key")
eq(PP.API.Reason(keyLike), tostring(keyLike), "  even one with a key field")
eq(PP.API.Reason(nil), "nil", "  nil too")
eq(PP.API.Reason(PP.API.Text("REGISTER_REFUSED")), "refused", "  and API.Text is translated")
-- The prefix API throwing such a table, or answering a failure code: the
-- same conversion, never a translated record, never a raise.
local function prefixFails(reg)
    C_ChatInfo = { RegisterAddonMessagePrefix = reg }
    PP.failures.prefix = nil
    PP.Comm._test.reset()
    local ok, registered = pcall(PP.Comm.Register)
    C_ChatInfo = realInfo
    return ok and registered == false and PP.failures.prefix
end
eq(prefixFails(function() error(posing, 0) end), "(table)", "the prefix API throwing a record-giving table: its type")
eq(prefixFails(function() error(broken, 0) end), "(table)", "  one whose __tostring raises: recorded, no raise")
eq(prefixFails(function() return 2 end), "2", "  a failure code: the code")
PP.failures.prefix = nil
PP.Comm._test.reset()
check(PP.Comm.Register(), "  and the real API registers again")
WoW.locale = "frFR"

done("test_locale")
