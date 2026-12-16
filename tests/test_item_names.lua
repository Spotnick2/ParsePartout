-- The item names (#151, docs/ITEM-NAMES.md sections 4 and 6): an item's name in
-- the other language, a line in its tooltip. The names are a load-on-demand
-- plugin, ParsePartout_ItemNames, loaded at login when the switch is on and
-- when it is turned on, once a session: a refusal (the client's, unusable
-- data, no TooltipDataProcessor) is recorded and never retried. The post-call
-- is installed once, whatever the switch does after; off, it adds nothing.
-- Item names are the client's (ItemSparse); the plugin's TOC and packaging:
-- test_toc.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

-- TooltipDataProcessor, as the client has it: the post-calls by data type.
local ITEM = 0
Enum.TooltipDataType = { Item = ITEM, Spell = 1 }
local postCalls = {}
TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn)
    postCalls[#postCalls + 1] = { kind = kind, fn = fn }
end }

-- The plugin, loaded as the client would: its TOC's files in order. `data`
-- replaces what its files publish (false: nothing); `refuse` and `raise` are the client's.
local PLUGIN, DIR = "ParsePartout_ItemNames", "Plugins/ItemNames/"
local function pluginFiles()
    local files = {}
    for line in io.open(DIR .. PLUGIN .. ".toc"):lines() do
        line = line:gsub("%s+$", "")
        if line:match("%.lua$") and not line:match("^#") then files[#files + 1] = line end
    end
    return files
end
local loads, refuse, raise, data = 0, nil, nil, nil
local stubLoad = C_AddOns.LoadAddOn
C_AddOns.LoadAddOn = function(name)
    if name ~= PLUGIN then return stubLoad(name) end
    loads = loads + 1
    if raise then error(raise) end
    if refuse then return false, refuse end
    ParsePartout.ItemNamesData = nil
    if data ~= nil then
        ParsePartout.ItemNamesData = data or nil   -- false: the files published nothing
    else
        for _, f in ipairs(pluginFiles()) do assert(loadfile(DIR .. f))(PLUGIN, {}) end
    end
    return true, nil
end

-- A tooltip: its lines, forbidden or not, an AddLine that raises on demand.
local function tooltip(opts)
    opts = opts or {}
    local t = { lines = {} }
    function t:IsForbidden() return opts.forbidden == true end
    function t:AddLine(text, r, g, b)
        if opts.raise then error("AddLine refused") end
        self.lines[#self.lines + 1] = { text = text, r = r, g = g, b = b }
    end
    return t
end
-- The tooltip an Item post-call leaves for this data.
local function shown(tooltipData, opts)
    local t = tooltip(opts)
    for _, c in ipairs(postCalls) do
        if c.kind == ITEM then c.fn(t, tooltipData) end
    end
    return t
end

-- Login with the switch on: loaded at PLAYER_LOGIN, the post-call installed once.
local PP = loadAddon({ db = { itemNames = true } })
local Names, S = PP.ItemNames, PP.Settings
eq(loads, 1, "the switch on, the plugin loads at login")
eq(Names.Status(), "loaded", "  and is loaded")
eq(#postCalls, 1, "  one post-call")
eq(postCalls[1].kind, ITEM, "  on Item data")

-- A frFR client: the English names.
local name, lang = Names.Other(14136)
eq(name, "Robe of Winter Night", "a French client gets the English name")
eq(lang, "en", "  and its language")
eq(Names.Other(999999999), nil, "no name for an item with none")
eq(Names.Other(9846), "Conjurer's Bracers", "  an item only the server sends (a hotfix): its English name (Codex on #153)")
eq(Names.Other("14136"), nil, "a string isn't an item id")
eq(Names.Other(nil), nil, "nor nil")

local t = shown({ id = 14136 })
eq(#t.lines, 1, "the tooltip gets one line")
eq(t.lines[1].text, "En anglais : Robe of Winter Night", "  « En anglais » in French")
eq(t.lines[1].r, 0.7, "  grey")
eq(t.lines[1].b, 0.7, "  grey")
S.SetLanguage("en")
eq(shown({ id = 14136 }).lines[1].text, "In English: Robe of Winter Night", "  « In English » in English")
S.SetLanguage("auto")
eq(#shown({ id = 999999999 }).lines, 0, "an item with no other name: no line")
-- The files keep names that are the same in both languages: the line is skipped
-- when the other name is the one the client shows (Codex on #153).
eq(Names.Other(774), "Malachite", "a name the same in English and French is shipped")
WoW.items[774] = { name = "Malachite" }
eq(#shown({ id = 774 }).lines, 0, "  no line when the client shows that very name")
WoW.items[774] = nil
eq(#shown({ id = 774 }).lines, 1, "  the client not knowing its name: the line")
eq(#shown({ id = 14136 }, { forbidden = true }).lines, 0, "a forbidden tooltip: no line")
eq(#shown(WoW.MarkSecret({ id = 14136 }, "tooltip data")).lines, 0, "secret data: no line")
eq(#shown(nil).lines, 0, "no data: no line")

-- An error in the line never reaches the tooltip: recorded once.
local ok = pcall(function() shown({ id = 14136 }, { raise = true }) end)
check(ok, "an error in the line doesn't raise")
check(PP.failures["itemnames tooltip"] ~= nil, "  and is recorded")
PP.failures["itemnames tooltip"] = nil

-- /pp erreurs says what became of them.
newChat()
SlashCmdList.PARSEPARTOUT("erreurs")
local out = table.concat(newChat(), "\n")
check(out:find("Noms d'objets : %d+ noms en anglais, build 1%.60%.1%.%d+") ~= nil, "/pp erreurs: loaded, the count, the language, the build")

-- Off is inert: no line, no name; nothing loads again; the post-call stays one.
S.SetItemNames(false)
eq(rawget(PP.db, "itemNames"), nil, "off is the default: nothing saved")
eq(Names.Other(14136), nil, "off, no name")
eq(#shown({ id = 14136 }).lines, 0, "off, no line")
newChat()
SlashCmdList.PARSEPARTOUT("erreurs")
check(table.concat(newChat(), "\n"):find("Noms d'objets : désactivés", 1, true) ~= nil, "/pp erreurs: off")
S.SetItemNames(true)
eq(rawget(PP.db, "itemNames"), true, "on is saved")
eq(#shown({ id = 14136 }).lines, 1, "on again, the line")
S.SetItemNames(false)
S.SetItemNames(true)
eq(loads, 1, "an off-on-off-on cycle never loads it again")
eq(#postCalls, 1, "  nor adds a post-call")

-- Off by default (opt-in).
eq(PP.DEFAULTS.itemNames, false, "the switch is off by default")
Names._test.reset()
S.SetItemNames(false)
Names.Check()
eq(loads, 1, "off, Check loads nothing")
eq(Names.Status(), "idle", "  and stays idle")
eq(Names.Other(14136), nil, "  no name")

-- Turning it on loads it.
S.SetItemNames(true)
eq(loads, 2, "turning it on loads the plugin")
eq(Names.Status(), "loaded", "  loaded")

-- The data files' guards: on a client other than frFR, the French names.
local function fresh()
    Names._test.reset()
    PP.ItemNamesData = nil
    PP.failures.itemnames = nil
    loads, refuse, raise, data = 0, nil, nil, nil
end
WoW.locale = "enUS"
fresh()
Names.Check()
eq(Names.Status(), "loaded", "an English client loads the French names")
name, lang = Names.Other(14136)
eq(name, "Robe de la nuit hivernale", "  the French name")
eq(lang, "fr", "  and its language")
eq(shown({ id = 14136 }).lines[1].text, "In French: Robe de la nuit hivernale", "  « In French » on an English client")
-- Items only the server sends: their French names from a French client's cache (#162).
eq(Names.Other(9846), "Brassards d'invocateur", "  an item only the server sends: its French name too (#162)")
eq(Names.Other(12545), "Oeil d'Orgrimmar", "  the Eye of Orgrimmar")
S.SetLanguage("fr")
eq(shown({ id = 14136 }).lines[1].text, "En français : Robe de la nuit hivernale", "  « En français » with the addon in French")
S.SetLanguage("auto")
-- Each file publishes only on its own client.
for _, case in ipairs({ { "frFR", "fr.lua" }, { "enUS", "en.lua" } }) do
    WoW.locale = case[1]
    PP.ItemNamesData = nil
    assert(loadfile(DIR .. case[2]))(PLUGIN, {})
    eq(PP.ItemNamesData, nil, case[2] .. " publishes nothing on a " .. case[1] .. " client")
end
-- A German client gets the French names, the same-as-English ones included.
WoW.locale = "deDE"
fresh()
Names.Check()
WoW.items[774] = { name = "Malachit" }
eq(shown({ id = 774 }).lines[1] and shown({ id = 774 }).lines[1].text, "In French: Malachite",
    "a German client: « Malachite » in French, though English says the same")
WoW.items[774] = nil
WoW.locale = "frFR"

-- Refusals: recorded once, never retried.
fresh()
refuse = "MISSING"
Names.Check()
eq(Names.Status(), "refused", "the client's refusal")
eq(PP.failures.itemnames, "MISSING", "  recorded in /pp erreurs")
check(Names.StateText():find("non chargés : MISSING", 1, true) ~= nil, "  and says why")
Names.Check()
S.SetItemNames(false)
S.SetItemNames(true)
eq(loads, 1, "  never tried again")

fresh()
raise = "boom"
Names.Check()
eq(Names.Status(), "refused", "a raise in LoadAddOn is a refusal")

local function bad(label, d)
    fresh()
    data = d
    Names.Check()
    eq(Names.Status(), "refused", label)
    check(Names.StateText():find("illisibles ou d'un autre format", 1, true) ~= nil, "  says the data is unusable")
    eq(Names.Other(14136), nil, "  no name")
end
bad("another format", { FORMAT = 2, BUILD = "x", LANG = "en", NAMES = { [14136] = "Robe" } })
bad("the wrong language for this client", { FORMAT = 1, BUILD = "x", LANG = "fr", NAMES = { [14136] = "Robe" } })
bad("no names table", { FORMAT = 1, BUILD = "x", LANG = "en", NAMES = "Robe" })
bad("nothing published", false)

-- A secret id: no name, whatever the table holds.
fresh()
Names.Check()
eq(Names.Other(WoW.MarkSecret(14136, "item id")), nil, "a secret id: no name")

-- The Options page « Noms d'objets »: the switch, its box the setting.
fresh()
S.SetItemNames(false)
local pages = PP.Options._test.pages
pages[1].frame:Show()
local box = PP.Options._test.itemNames
check(not box:GetChecked(), "Options: the box unticked while off")
box:SetChecked(true)
box:GetScript("OnClick")(box)
eq(rawget(PP.db, "itemNames"), true, "  ticking it turns the switch on")
eq(Names.Status(), "loaded", "  and loads the names")
check(box:GetChecked(), "  still ticked after the refresh")
box:SetChecked(false)
box:GetScript("OnClick")(box)
eq(rawget(PP.db, "itemNames"), nil, "  unticking it turns it off")
eq(Names.Other(25), nil, "  and no name")
pages[1].frame:Hide()

-- However many loads, one post-call: the client can't remove one.
eq(#postCalls, 1, "one post-call for the whole session")

-- No TooltipDataProcessor (a client that never had the hook): refused, and no
-- name either, as nothing could show it.
fresh()
Names._test.reset(true)
local proc = TooltipDataProcessor
TooltipDataProcessor = nil
S.SetItemNames(true)
TooltipDataProcessor = proc
eq(Names.Status(), "refused", "no TooltipDataProcessor: refused")
check(Names.StateText():find("TooltipDataProcessor", 1, true) ~= nil, "  and says so")
eq(Names.Other(25), nil, "  no name (Worn Shortsword has one)")

done("test_item_names")
