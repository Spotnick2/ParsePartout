-- The language: French first, English supported. "auto" follows the client
-- (frFR -> French, anything else -> English); "fr" / "en" force one, from
-- /partout langue or the options page, and every open text follows at once.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PP = loadAddon()
local S = PP.Locale.STRINGS

-- Every key exists in both languages, as a non-empty string, with the same
-- format specifiers in the same order.
local function specs(s)
    local out = {}
    for spec in s:gmatch("%%[%-%d%.]*%a") do out[#out + 1] = spec end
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

-- The options page's radios: the page itself changes language.
PP.Options._test.panel:Show()
local radios = PP.Options._test.languageRadios
eq(#radios, 3, "three language choices")
for _, rb in ipairs(radios) do
    if rb.value == "en" then rb:GetScript("OnClick")(rb) end
end
eq(PP.db.language, "en", "the English radio sets English")
for _, rb in ipairs(radios) do
    eq(rb:GetChecked(), rb.value == "en", "  only it is checked (" .. rb.value .. ")")
end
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
local fr = listed("erreurs")
check(fr:find("événement CHAT_MSG_ADDON : refusé", 1, true), "a refusal at load, listed in French by /pp erreurs")
check(fr:find("prefix: C_ChatInfo.RegisterAddonMessagePrefix est absent", 1, true), "  and the missing prefix API")
SlashCmdList.PARSEPARTOUT("language en")
local en = listed("failures")
check(en:find("event CHAT_MSG_ADDON: refused", 1, true), "  in English once English is chosen")
check(en:find("prefix: C_ChatInfo.RegisterAddonMessagePrefix is missing", 1, true), "  both of them")
WoW.locale = "frFR"

done("test_locale")
