-- Options.lua: Esc > Options > AddOns > Parse Partout, built with the porting
-- guide's measured recipe ("An Options page with sub-pages and an About page"):
-- plain Frames with .name, hidden at creation (or the first visit is blank),
-- registered once at PLAYER_LOGIN from ParsePartout.lua, the sub-pages right
-- after the main page, in order. Every value AND every text is re-read on every
-- show (the language can change).
--
-- One page ran past the bottom of the Settings panel (#67), so the main page
-- holds what belongs to the whole addon (the window, What's new, the minimap
-- button, the languages) and each feature module has a page of its own, as
-- GlassChat does: Annuaire, Alts, Discussion, Groupes, Meneurs, Raid et donjons, Appel, Barre d'outils de raid, Consommables, Artisans, Banques, Carte du monde, Noms d'objets, Versions, Niveau 60. A new module adds its
-- page to PAGES. Every control of every page is built on the first show of any
-- of them. The list's names are read in the language at login: a category's
-- name is Blizzard's field, never written after registration, so a language
-- change renames them at the next /reload (the pages' own texts change at
-- once).
--
-- Choices are radio groups, not dropdowns (the porting guide's measured
-- recipe; the helpers are GlassMail's).

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local L = function(...) return PP.L(...) end
local Options = {}
PP.Options = Options

local RADIO_ART = "Interface\\Buttons\\UI-RadioButton"   -- 4 cells: normal, checked, highlight, pushed

local panel = CreateFrame("Frame")
panel.name = "Parse Partout"
panel:Hide()

local category
local refreshers = {}
local notes = {}   -- every grey line, for the tests

-- A grey line's width: it wraps inside the page, whatever the language (the
-- French runs longer). GlassChat's measured 560, inside the canvas (about 690
-- wide) from either indent.
Options.NOTE_WIDTH = 560

-- A label whose text is a locale key (re-read on every show) or a literal.
local function label(parent, key, font, literal)
    local fs = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlight")
    if literal then
        fs:SetText(key)
    else
        refreshers[#refreshers + 1] = function() fs:SetText(L(key)) end
    end
    return fs
end

-- A labelled radio button: UIRadioButtonTemplate when the client has it (its
-- own label, rb.text, takes the text), else the client's own radio art and a
-- label of ours. Returns the button and its label.
local function radioButton(parent)
    local rb, templated = API.SafeFrame("CheckButton", parent, "UIRadioButtonTemplate", "text")
    if templated then
        rb.text:SetFontObject("GameFontHighlight")
        return rb, rb.text
    end
    rb:SetSize(16, 16)
    rb:SetNormalTexture(RADIO_ART)
    rb:GetNormalTexture():SetTexCoord(0, 0.25, 0, 1)
    rb:SetCheckedTexture(RADIO_ART)
    rb:GetCheckedTexture():SetTexCoord(0.25, 0.5, 0, 1)
    rb:SetHighlightTexture(RADIO_ART)
    rb:GetHighlightTexture():SetTexCoord(0.5, 0.75, 0, 1)
    rb:GetHighlightTexture():SetBlendMode("ADD")   -- as the template's (CheckButtonTemplates.xml:18)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("LEFT", rb, "RIGHT", 4, 0)
    return rb, fs
end

-- Mutually exclusive choices, stacked under `anchor`: { {value, localeKey}, ... }.
-- Returns the last button, to anchor what follows. The whole group re-syncs
-- after a click, so a refused choice snaps back.
local function radios(parent, anchor, options, get, set)
    local group = {}
    local function sync()
        local current = get()
        for _, rb in ipairs(group) do
            rb:SetChecked(rb.value == current)
            rb.label:SetText(L(rb.key))
        end
    end
    local prev = anchor
    for _, o in ipairs(options) do
        local rb, fs = radioButton(parent)
        rb.value, rb.key, rb.label = o[1], o[2], fs
        rb:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, prev == anchor and -8 or -4)
        rb:SetScript("OnClick", function() set(o[1]); sync() end)
        group[#group + 1] = rb
        prev = rb
    end
    refreshers[#refreshers + 1] = sync
    return prev, group
end

-- A check button at (x, y) from `anchor`'s BOTTOMLEFT: its label the locale
-- key `text` (formatted with arg() when given), its state get(), set(v) on a
-- click, greyed out while enabled() is false. Kept in _test under `name`.
local function check(parent, anchor, x, y, name, text, get, set, enabled, arg)
    local box = API.SafeFrame("CheckButton", parent, "UICheckButtonTemplate", "text")
    box:SetSize(24, 24)
    box:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, y)
    box:SetScript("OnClick", function(self) set(self:GetChecked() == true) end)
    local boxLabel = box.text or label(parent, "", "GameFontHighlight", true)
    if not box.text then boxLabel:SetPoint("LEFT", box, "RIGHT", 4, 0) end
    refreshers[#refreshers + 1] = function()
        box:SetChecked(get() == true)
        if enabled then
            if enabled() then box:Enable() else box:Disable() end
        end
        boxLabel:SetText(arg and L(text, arg()) or L(text))
    end
    Options._test[name] = box
    return box
end

-- A grey line of the locale key, wrapping at NOTE_WIDTH.
local function note(parent, key)
    local fs = label(parent, key, "GameFontDisableSmall")
    fs:SetWidth(Options.NOTE_WIDTH)
    fs:SetJustifyH("LEFT")
    notes[#notes + 1] = fs
    return fs
end

-- A grey line under a check button, indented to its label.
local function hint(parent, box, key)
    local fs = note(parent, key)
    fs:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 28, 0)
    return fs
end

-- A slider (#233, Apotheca's): its title above, its range's ends under it
-- (UISliderTemplateWithLabels' Low and High), its value at its right in
-- `fmt` (tostring by default). A move rounds to the step, then set(v); the
-- refresh puts it back on get() without calling set. Greyed out while
-- enabled() is false. Kept in _test under `name`; returns the slider.
local sliders = 0
local function slider(parent, anchor, x, y, name, text, range, get, set, enabled, fmt)
    fmt = fmt or tostring
    local head = label(parent, text, "GameFontHighlight")
    head:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, y)
    sliders = sliders + 1
    local s, templated = API.SafeFrame("Slider", parent, "UISliderTemplateWithLabels", "Low",
        "ParsePartoutOptionsSlider" .. sliders)
    if not templated then
        s:SetOrientation("HORIZONTAL")
        s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    end
    s:SetSize(200, 17)
    s:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 2, -6)
    s:SetMinMaxValues(range.min, range.max)
    s:SetValueStep(range.step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    if s.Text then s.Text:SetText("") end
    local value = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    value:SetPoint("LEFT", s, "RIGHT", 10, 0)
    local syncing = false
    s:SetScript("OnValueChanged", function(_, v)
        if syncing or type(v) ~= "number" then return end
        set(range.min + math.floor((v - range.min) / range.step + 0.5) * range.step)
    end)
    refreshers[#refreshers + 1] = function()
        syncing = true
        s:SetValue(get())
        syncing = false
        value:SetText(fmt(get()))
        if s.Low then s.Low:SetText(fmt(range.min)) end
        if s.High then s.High:SetText(fmt(range.max)) end
        local on = enabled()
        if on then s:Enable() else s:Disable() end
        head:SetFontObject(on and "GameFontHighlight" or "GameFontDisable")
        value:SetFontObject(on and "GameFontNormal" or "GameFontDisable")
    end
    s.head, s.value = head, value
    Options._test[name] = s
    return s
end

local function on(key) return function() return PP.db[key] ~= false end end
local function boardOn() return PP.db.groupBoard ~= false end
local function levelCap() return API.LevelCap() end

-- The pages: the main one first, then each module's, in the list's order.
-- key: the locale key of its name and title (arg() its argument). listed(),
-- when given, says at login whether the page is registered at all.
local PAGES = {}

local function page(key, build, arg, listed)
    local frame = key and CreateFrame("Frame") or panel
    frame:Hide()
    PAGES[#PAGES + 1] = { frame = frame, key = key, arg = arg, build = build, listed = listed }
end

local function pageName(p) return p.arg and L(p.key, p.arg()) or L(p.key) end

-- A module page's title, in the current language.
local function title(p)
    local fs = p.frame:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    fs:SetPoint("TOPLEFT", p.frame, "TOPLEFT", 16, -16)
    refreshers[#refreshers + 1] = function() fs:SetText(pageName(p)) end
    return fs
end

page(nil, function(f)
    local head = label(f, "|cffe8b03aParse|r Partout", "GameFontNormalHuge", true)
    head:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -16)
    local version = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    version:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -6)
    refreshers[#refreshers + 1] = function() version:SetText(L("OPTIONS_VERSION", PP.VersionText())) end

    local open = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    open:SetSize(180, 22)
    open:SetPoint("TOPLEFT", version, "BOTTOMLEFT", 0, -16)
    open:SetScript("OnClick", function() PP.Window.Show() end)
    refreshers[#refreshers + 1] = function() open:SetText(L("OPTIONS_OPEN")) end
    Options._test.open = open

    local news = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    news:SetSize(140, 22)
    news:SetPoint("LEFT", open, "RIGHT", 8, 0)
    news:SetScript("OnClick", function() PP.WhatsNew.Open() end)
    refreshers[#refreshers + 1] = function() news:SetText(L("OPTIONS_WHATSNEW_OPEN")) end
    Options._test.whatsNewOpen = news

    local minimap = check(f, open, -4, -10, "minimap", "OPTIONS_MINIMAP",
        function() return PP.MinimapButton.Shown() end, PP.Settings.SetMinimapButton)

    local language = label(f, "OPTIONS_LANGUAGE", "GameFontNormal")
    language:SetPoint("TOPLEFT", minimap, "BOTTOMLEFT", 4, -12)
    local choices = {}
    for _, v in ipairs(PP.Locale.LANGUAGES) do choices[#choices + 1] = { v, "LANGUAGE_" .. v } end
    local last, group = radios(f, language, choices, function() return PP.db.language end,
        function(v)
            PP.Settings.SetLanguage(v)
            Options.Refresh()   -- the pages themselves change language
        end)
    Options._test.languageRadios = group

    -- The look (Theme.lua), beside the language: the page is long enough.
    local theme = label(f, "OPTIONS_THEME", "GameFontNormal")
    theme:SetPoint("TOPLEFT", language, "TOPLEFT", 300, 0)
    local themes = {}
    for _, v in ipairs(PP.Theme.CHOICES) do themes[#themes + 1] = { v, "THEME_" .. v } end
    local themeLast, themeGroup = radios(f, theme, themes, function() return PP.db.theme end, PP.Settings.SetTheme)
    Options._test.themeRadios = themeGroup
    local themeNow = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    themeNow:SetPoint("TOPLEFT", themeLast, "BOTTOMLEFT", 0, -4)
    refreshers[#refreshers + 1] = function() themeNow:SetText(PP.Theme.Text()) end
    Options._test.themeNow = themeNow

    -- The guild's communications (What's new), French by default (#45).
    local comm = label(f, "OPTIONS_COMM_LANGUAGE", "GameFontNormal")
    comm:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -12)
    local commHint = note(f, "OPTIONS_COMM_LANGUAGE_HINT")
    commHint:SetPoint("TOPLEFT", comm, "BOTTOMLEFT", 0, -2)
    local commChoices = {}
    for _, v in ipairs(PP.Locale.COMM_LANGUAGES) do commChoices[#commChoices + 1] = { v, "LANGUAGE_" .. v } end
    local commGroup
    last, commGroup = radios(f, commHint, commChoices, function() return PP.Locale.Communications() end,
        function(v) PP.Settings.SetCommLanguage(v) end)
    Options._test.commRadios = commGroup

    -- The What's new window after an update (#45).
    local newsBox = check(f, last, -4, -12, "whatsNew", "OPTIONS_WHATSNEW", on("whatsNew"), PP.Settings.SetWhatsNew)
    local newsHint = hint(f, newsBox, "OPTIONS_WHATSNEW_HINT")

    local help = note(f, "OPTIONS_HINT")
    help:SetPoint("TOPLEFT", newsHint, "BOTTOMLEFT", -24, -16)
end)

page("OPTIONS_ANNUAIRE", function(f, p)
    local head = title(p)
    local mains = check(f, head, -4, -16, "showMains", "FILTER_MAINS", on("showMains"), PP.Settings.SetShowMains)
    local mainsHint = hint(f, mains, "OPTIONS_MAINS_HINT")
    local openBox = check(f, mainsHint, -28, -8, "openOnDirectory", "OPTIONS_OPEN_DIRECTORY",
        function() return PP.db.openOnDirectory == true end, PP.Settings.SetOpenOnDirectory)
    local openHint = hint(f, openBox, "OPTIONS_OPEN_DIRECTORY_HINT")
    -- The Armory pack (#36): its switch.
    local armory = check(f, openHint, -28, -8, "armory", "OPTIONS_ARMORY", on("armory"), PP.Settings.SetArmory)
    local armoryHint = hint(f, armory, "OPTIONS_ARMORY_HINT")
    -- ...and under it, the Armory sheet (#134).
    local sheet = check(f, armoryHint, -4, -4, "armorySheet", "OPTIONS_ARMORY_SHEET", on("armorySheet"),
        PP.Settings.SetArmorySheet, on("armory"))
    hint(f, sheet, "OPTIONS_ARMORY_SHEET_HINT")
end)

-- The alts (#5, docs/ALTS.md section 5): the switch first, then the player's
-- characters in the guild (AltsLive.Characters), each with its source and
-- state, the main's round button and « Pas à moi » (Annuler once excluded);
-- « Automatique » first. In a scroll frame: a player may have many.
Options.ALTS_ROW = 22
page("OPTIONS_ALTS", function(f, p)
    local head = title(p)
    local switch = check(f, head, -4, -16, "alts", "OPTIONS_ALTS_ON", on("alts"), PP.Settings.SetAlts)
    local switchHint = hint(f, switch, "OPTIONS_ALTS_HINT")
    local chars = label(f, "OPTIONS_ALTS_CHARS", "GameFontNormalLarge")
    chars:SetPoint("TOPLEFT", switchHint, "BOTTOMLEFT", -24, -16)
    local charsHint = note(f, "OPTIONS_ALTS_CHARS_HINT")
    charsHint:SetPoint("TOPLEFT", chars, "BOTTOMLEFT", 0, -4)
    local status = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    status:SetPoint("TOPLEFT", charsHint, "BOTTOMLEFT", 0, -8)
    status:SetWidth(Options.NOTE_WIDTH)
    status:SetJustifyH("LEFT")
    Options._test.altsStatus = status

    local scroll = CreateFrame("ScrollFrame", nil, f, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -6)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -30, 10)
    -- The bar only when the list runs past the page (#185).
    if scroll.ScrollBar and scroll.ScrollBar.SetHideIfUnscrollable then scroll.ScrollBar:SetHideIfUnscrollable(true) end
    Options._test.altsScroll = scroll
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(Options.NOTE_WIDTH, 1)
    scroll:SetScrollChild(content)

    local rows = {}
    Options._test.altsRows = rows
    local function row(i)
        if rows[i] then return rows[i] end
        local r = CreateFrame("Frame", nil, content)
        r:SetSize(Options.NOTE_WIDTH, Options.ALTS_ROW)
        r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * Options.ALTS_ROW)
        -- The name is the row's own, not the radio's label: an excluded
        -- character's radio hides, its name stays (Codex on #183; the
        -- template's label is a child of the button).
        r.radio = radioButton(r)
        r.radio:SetPoint("LEFT", r, "LEFT", 0, 0)
        r.name = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        r.name:SetPoint("LEFT", r, "LEFT", 22, 0)
        r.radio:SetScript("OnClick", function(self)
            if self.guid then PP.AltsLive.SetMain(self.guid) end
            Options.Refresh()
        end)
        r.info = r:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        r.info:SetPoint("LEFT", r, "LEFT", 230, 0)
        r.button = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        r.button:SetSize(110, 20)
        r.button:SetPoint("RIGHT", r, "RIGHT", 0, 0)
        r.button:SetScript("OnClick", function(self)
            if self.excluded then PP.AltsLive.Include(self.guid) else PP.AltsLive.Exclude(self.guid) end
            Options.Refresh()
        end)
        rows[i] = r
        return r
    end

    local function source(e)
        if e.state == "self" then return L("ALTS_SRC_SELF") end
        if e.src == "via" then return L("ALTS_SRC_via", e.from or "?") end
        if e.src then return L("ALTS_SRC_" .. e.src) end
        return L("ALTS_SRC_unknown")
    end

    refreshers[#refreshers + 1] = function()
        local live = PP.AltsLive
        local list, main = live.Characters()
        local n = 0
        if not live.On() then status:SetText(L("OPTIONS_ALTS_OFF"))
        elseif not list then status:SetText(L("OPTIONS_ALTS_WAITING"))
        elseif #list <= 1 then status:SetText(L("OPTIONS_ALTS_NONE"))
        else status:SetText("") end
        if list then
            n = 1
            local auto = row(1)
            auto.radio.guid = "-"
            auto.radio:SetChecked(main == "-")
            auto.radio:Show()
            auto.name:SetText(L("OPTIONS_ALTS_AUTO"))
            auto.info:SetText("")
            auto.button:Hide()
            auto:Show()
            for _, e in ipairs(list) do
                n = n + 1
                local r = row(n)
                local excluded = e.state == "excluded"
                r.radio.guid = not excluded and e.guid or nil
                r.radio:SetShown(not excluded)
                r.radio:SetChecked(main == e.guid)
                r.name:SetText(excluded and ("|cff808080" .. PP.Annuaire.Esc(e.name) .. "|r")
                    or PP.Annuaire.Name(e, true))
                r.info:SetText(e.state == "self" and source(e) or (source(e) .. " · " .. L("ALTS_STATE_" .. e.state)))
                r.button.guid, r.button.excluded = e.guid, excluded
                r.button:SetText(L(excluded and "ALTS_UNDO" or "ALTS_NOT_MINE"))
                r.button:SetShown(e.state ~= "self")
                r:Show()
            end
        end
        for i = n + 1, #rows do rows[i]:Hide() end
        content:SetHeight(math.max(1, n * Options.ALTS_ROW))
    end
end)

-- Mains in chat (#63, docs/MAINS-IN-CHAT.md): the switch, opt-in, then under
-- it where, the presence lines and the format, greyed out while it is off;
-- under the format, a preview of an invented guild line, redrawn on each
-- choice.
Options.PREVIEW_ALT = { name = "Ombrelune Vaillefer", classToken = "MAGE" }      -- invented
Options.PREVIEW_MAIN = { name = "Garance Brisefer", classToken = "WARRIOR" }
page("OPTIONS_CHAT", function(f, p)
    local head = title(p)
    local enabled = function() return PP.db.chatMains == true end
    local switch = check(f, head, -4, -16, "chatMains", "OPTIONS_CHAT_ON", enabled, PP.Settings.SetChatMains)
    local switchHint = hint(f, switch, "OPTIONS_CHAT_HINT")
    local where = label(f, "OPTIONS_CHAT_WHERE", "GameFontNormal")
    where:SetPoint("TOPLEFT", switchHint, "BOTTOMLEFT", 0, -12)
    local lastWhere, whereGroup = radios(f, where,
        { { "all", "OPTIONS_CHAT_WHERE_all" }, { "guild", "OPTIONS_CHAT_WHERE_guild" } },
        function() return PP.db.chatMainsWhere end, PP.Settings.SetChatMainsWhere)
    Options._test.chatMainsWhere = whereGroup
    local presence = check(f, lastWhere, -4, -8, "chatMainsPresence", "OPTIONS_CHAT_PRESENCE",
        on("chatMainsPresence"), PP.Settings.SetChatMainsPresence, enabled)
    local format = label(f, "OPTIONS_CHAT_FORMAT", "GameFontNormal")
    format:SetPoint("TOPLEFT", presence, "BOTTOMLEFT", 4, -12)
    local choices = {}
    for _, v in ipairs(PP.ChatMains.FORMATS) do choices[#choices + 1] = { v, "OPTIONS_CHAT_FORMAT_" .. v } end
    local lastFormat, formatGroup = radios(f, format, choices, function() return PP.db.chatMainsFormat end,
        PP.Settings.SetChatMainsFormat)
    Options._test.chatMainsFormat = formatGroup
    local previewLabel = label(f, "OPTIONS_CHAT_PREVIEW", "GameFontNormalSmall")
    previewLabel:SetPoint("TOPLEFT", lastFormat, "BOTTOMLEFT", 0, -12)
    local preview = f:CreateFontString(nil, "ARTWORK", "ChatFontNormal")
    preview:SetPoint("TOPLEFT", previewLabel, "BOTTOMLEFT", 0, -4)
    preview:SetWidth(Options.NOTE_WIDTH)
    preview:SetJustifyH("LEFT")
    Options._test.chatMainsPreview = preview
    refreshers[#refreshers + 1] = function()
        local alt, main = Options.PREVIEW_ALT, Options.PREVIEW_MAIN
        local colors = rawget(_G, "RAID_CLASS_COLORS")
        local cc = type(colors) == "table" and colors[alt.classToken]
        local name = cc and type(cc.colorStr) == "string" and ("|c" .. cc.colorStr .. alt.name .. "|r") or alt.name
        name = PP.ChatMains.Decorate(name, alt, main, PP.db.chatMainsFormat, colors)
        preview:SetText("|cff40ff40" .. L("OPTIONS_CHAT_PREVIEW_LINE", name, L("OPTIONS_CHAT_PREVIEW_TEXT")) .. "|r")
        local isOn = enabled()
        for _, group in ipairs({ whereGroup, formatGroup }) do
            for _, rb in ipairs(group) do if isOn then rb:Enable() else rb:Disable() end end
        end
    end
end)

-- The group board (#6): its switch first; its finer settings under it, greyed
-- out while it is off.
page("OPTIONS_GROUPS", function(f, p)
    local head = title(p)
    local board = check(f, head, -4, -16, "groupBoard", "OPTIONS_GROUP_BOARD", on("groupBoard"), PP.Settings.SetGroupBoard)
    local boardHint = hint(f, board, "OPTIONS_GROUP_BOARD_HINT")
    local chat = check(f, boardHint, -4, -4, "groupChat", "OPTIONS_GROUP_CHAT", on("groupChat"),
        PP.Settings.SetGroupChat, boardOn)
    local sound = check(f, chat, 0, -4, "groupSound", "OPTIONS_GROUP_SOUND", on("groupSound"),
        PP.Settings.SetGroupSound, boardOn)
    local alertsHint = hint(f, sound, "OPTIONS_GROUP_ALERTS_HINT")

    -- A group listed (#75): a chat line and a toast, opt-in; under them the
    -- combat hold and the ranks, greyed out while both are off.
    local N = PP.GroupesNotify
    local function listedOn() return boardOn() and N.On() end
    local listedHead = label(f, "OPTIONS_GROUP_LISTED", "GameFontNormal")
    listedHead:SetPoint("TOPLEFT", alertsHint, "BOTTOMLEFT", -24, -14)
    local listedChat = check(f, listedHead, -4, -6, "groupListedChat", "OPTIONS_GROUP_LISTED_CHAT", N.ChatOn,
        PP.Settings.SetGroupListedChat, boardOn)
    local listedToast = check(f, listedChat, 0, -4, "groupListedToast", "OPTIONS_GROUP_LISTED_TOAST", N.ToastOn,
        PP.Settings.SetGroupListedToast, boardOn)
    local toastHint = hint(f, listedToast, "OPTIONS_GROUP_LISTED_TOAST_HINT")
    local combat = check(f, toastHint, -28, -4, "groupListedCombat", "OPTIONS_GROUP_LISTED_COMBAT", N.CombatHold,
        PP.Settings.SetGroupListedCombat, listedOn)
    local listedHint = hint(f, combat, "OPTIONS_GROUP_LISTED_HINT")
    local ranksHead = label(f, "OPTIONS_GROUP_LISTED_RANKS", "GameFontHighlight")
    ranksHead:SetPoint("TOPLEFT", listedHint, "BOTTOMLEFT", -24, -8)
    local ranksWhy = note(f, "OPTIONS_GROUP_RANKS_WAIT")
    ranksWhy:SetPoint("TOPLEFT", ranksHead, "BOTTOMLEFT", 0, -4)
    -- One box per rank, by the client's names, two columns (the game's 10
    -- ranks at most); relabelled with their keys and states on every refresh.
    local boxes = {}
    for i = 1, N.RANK_BOXES do
        local box = API.SafeFrame("CheckButton", f, "UICheckButtonTemplate", "text")
        box:SetSize(24, 24)
        box:SetPoint("TOPLEFT", ranksHead, "BOTTOMLEFT", -4 + ((i - 1) % 2) * 220, -2 - math.floor((i - 1) / 2) * 24)
        if not box.text then
            box.text = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            box.text:SetPoint("LEFT", box, "RIGHT", 4, 0)
        end
        box:SetScript("OnClick", function(self)
            if self.rankKey then PP.Settings.SetRankMuted(self.rankKey, self:GetChecked() ~= true) end
        end)
        boxes[i] = box
    end
    Options._test.rankBoxes = boxes
    local ranksHint = note(f, "OPTIONS_GROUP_LISTED_RANKS_HINT")
    ranksHint:SetPoint("TOPLEFT", boxes[N.RANK_BOXES - 1], "BOTTOMLEFT", 4, -2)
    refreshers[#refreshers + 1] = function()
        local ranks, why = N.Ranks()
        local enabled = listedOn()
        for i, box in ipairs(boxes) do
            local r = ranks and ranks[i]
            box.rankKey = r and r.key or nil
            if r then
                box.text:SetText(PP.Annuaire.Esc(r.name))
                box:SetChecked(not N.RankMuted(r.key))
                if enabled then box:Enable() else box:Disable() end
                box:Show()
            else
                box:Hide()
            end
        end
        ranksWhy:SetText(why and L(why) or "")
        ranksWhy:SetShown(why ~= nil)
    end
end)

-- The guild's ranks change with the roster, the alts with their claims: the
-- boxes follow while a page shows.
local function refreshShown()
    if not Options.built then return end
    for _, p in ipairs(PAGES) do
        if p.frame:IsShown() then return Options.Refresh() end
    end
end
PP.Roster.OnChange(refreshShown)
PP.AltsLive.OnChange(refreshShown)

-- The raid invites (#107, docs/CORE-INVITE.md section 3; the UX pass's three
-- sections, section 15): Général (the switch), Avant les invitations and
-- Personnages secondaires, a lead's settings, greyed out while the switch is
-- off. Only a leadership rank sees them (CoreLeadGate.Mode); anyone else, a
-- line saying so. Listed only where the plugin may load
-- (CoreLeadGate.Available).
page("OPTIONS_CORELEAD", function(f, p)
    local head = title(p)
    local general = label(f, "OPTIONS_COREINV_GENERAL", "GameFontNormalLarge")
    general:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -16)
    local switch = check(f, general, -4, -8, "coreInvite", "OPTIONS_COREINV_ON", on("coreInvite"),
        PP.Settings.SetCoreInvite)
    local switchHint = hint(f, switch, "OPTIONS_COREINV_HINT")
    local member = note(f, "OPTIONS_COREINV_MEMBER")
    member:SetPoint("TOPLEFT", switchHint, "BOTTOMLEFT", -24, -12)
    Options._test.coreInviteMember = member
    local lead = {}
    local enabled = on("coreInvite")

    local before = label(f, "OPTIONS_COREINV_BEFORE", "GameFontNormalLarge")
    before:SetPoint("TOPLEFT", switchHint, "BOTTOMLEFT", -24, -20)
    local beforeHint = note(f, "OPTIONS_COREINV_BEFORE_HINT")
    beforeHint:SetPoint("TOPLEFT", before, "BOTTOMLEFT", 0, -4)
    local guild = check(f, beforeHint, -4, -8, "coreInviteGuild", "OPTIONS_COREINV_GUILD", on("coreInviteGuild"),
        PP.Settings.SetCoreInviteGuild, enabled)
    local whisper = check(f, guild, 0, -4, "coreInviteWhisper", "OPTIONS_COREINV_WHISPER", on("coreInviteWhisper"),
        PP.Settings.SetCoreInviteWhisper, enabled)
    local delay = label(f, "OPTIONS_COREINV_DELAY", "GameFontHighlight")
    delay:SetPoint("TOPLEFT", whisper, "BOTTOMLEFT", 4, -10)
    -- The delay: a dropdown (the UX pass), radios where the client has none.
    local choices = {}
    for _, v in ipairs(PP.Settings.CORE_INVITE_DELAYS) do choices[#choices + 1] = { v, "OPTIONS_COREINV_DELAY_" .. v } end
    local tpl = PP.Annuaire.Template("WowStyle1DropdownTemplate", nil)
    local dd, group, last
    if tpl then
        dd = CreateFrame("DropdownButton", nil, f, tpl)
        dd:SetSize(160, 22)
        dd:SetPoint("LEFT", delay, "RIGHT", 10, 0)
        dd:SetupMenu(function(_, root)
            for _, c in ipairs(choices) do
                root:CreateRadio(L(c[2]), function() return PP.db.coreInviteDelay == c[1] end,
                                 function() PP.Settings.SetCoreInviteDelay(c[1]) end)
            end
        end)
        Options._test.coreInviteDelay = dd
        last = delay
        lead[#lead + 1] = dd
        refreshers[#refreshers + 1] = function()
            dd:SetEnabled(enabled())
            if dd.GenerateMenu then dd:GenerateMenu() end
        end
    else
        last, group = radios(f, delay, choices, function() return PP.db.coreInviteDelay end,
            PP.Settings.SetCoreInviteDelay)
        Options._test.coreInviteDelayRadios = group
        for _, rb in ipairs(group) do lead[#lead + 1] = rb; lead[#lead + 1] = rb.label end
        refreshers[#refreshers + 1] = function()
            for _, rb in ipairs(group) do if enabled() then rb:Enable() else rb:Disable() end end
        end
    end

    local alts = label(f, "OPTIONS_COREINV_ALTS", "GameFontNormalLarge")
    alts:SetPoint("TOPLEFT", last, "BOTTOMLEFT", -4, -20)
    local swap = check(f, alts, -4, -8, "coreInviteSwap", "OPTIONS_COREINV_SWAP", on("coreInviteSwap"),
        PP.Settings.SetCoreInviteSwap, enabled)
    local swapHint = hint(f, swap, "OPTIONS_COREINV_SWAP_HINT")
    for _, w in ipairs({ before, beforeHint, guild, whisper, delay, alts, swap, swapHint }) do lead[#lead + 1] = w end
    refreshers[#refreshers + 1] = function()
        local isLead = PP.CoreLeadGate.Mode() == "lead"
        for _, w in ipairs(lead) do w:SetShown(isLead) end
        member:SetShown(not isLead)
    end
end, nil, function() return PP.CoreLeadGate.Available() end)

-- The guild crafters (#8): their switch, then under it Masquer hors ligne,
-- the recipes' description and Requiert line (#112), and answering the
-- guild's "!pp craft" (#90).
-- The raid and dungeon helpers (#194, docs/RAID-HELPERS.md section 3.4): the
-- module's switch, then each built feature's, where it runs said in its hint,
-- its finer settings under it.
page("OPTIONS_RAID", function(f, p)
    local head = title(p)
    local raid = check(f, head, -4, -16, "raidHelpers", "OPTIONS_RAID_ON", on("raidHelpers"), PP.Settings.SetRaidHelpers)
    local raidHint = hint(f, raid, "OPTIONS_RAID_HINT")
    -- The module off in a fight: the bar's secure side waits for its end
    -- (Codex on #232), said here too, where the switch was used.
    refreshers[#refreshers + 1] = function()
        local text = L("OPTIONS_RAID_HINT")
        if PP.RaidGate.ToolsPending() then
            text = text .. "\n|cffff8040" .. L("OPTIONS_RAID_PENDING") .. "|r"
        end
        raidHint:SetText(text)
    end
    Options._test.raidHint = raidHint
    local repair = check(f, raidHint, -4, -8, "raidRepair", "OPTIONS_RAID_REPAIR", on("raidRepair"),
        PP.Settings.SetRaidRepair, on("raidHelpers"))
    local repairHint = hint(f, repair, "OPTIONS_RAID_REPAIR_HINT")
    local threshold = label(f, "OPTIONS_RAID_THRESHOLD", "GameFontNormal")
    threshold:SetPoint("TOPLEFT", repairHint, "BOTTOMLEFT", 0, -12)
    local choices = {}
    for _, t in ipairs(PP.Settings.RAID_REPAIR_THRESHOLDS) do choices[#choices + 1] = { t, "OPTIONS_RAID_T" .. t } end
    local lastThreshold, group = radios(f, threshold, choices, function() return PP.db.raidRepairThreshold end,
        PP.Settings.SetRaidRepairThreshold)
    Options._test.raidThreshold = group

    -- The Real left on a dungeon boss (#201), off by default: lined up with the
    -- repair warning's switch (the radios sit 24 px in from its hint).
    local real = check(f, lastThreshold, -52, -12, "raidReal", "OPTIONS_RAID_REAL",
        function() return PP.db.raidReal == true end, PP.Settings.SetRaidReal, on("raidHelpers"))
    local realHint = hint(f, real, "OPTIONS_RAID_REAL_HINT")

    -- The ready check (#205) and the raid tools bar (#233) have their own pages, just below.
    local elsewhere = note(f, "OPTIONS_RAID_TOOLS_ELSEWHERE")
    elsewhere:SetPoint("TOPLEFT", realHint, "BOTTOMLEFT", 0, -18)
    refreshers[#refreshers + 1] = function()
        local live = PP.db.raidHelpers ~= false and PP.db.raidRepair ~= false
        for _, rb in ipairs(group) do if live then rb:Enable() else rb:Disable() end end
    end
end)

-- What the raid helpers show and say at a ready check, a page of its own since
-- #205 (the module's was full), under the module's switch.
page("OPTIONS_CHECK", function(f, p)
    local head = title(p)
    -- The missing buffs report (#205), off by default.
    local report = check(f, head, -4, -16, "raidReadyReport", "OPTIONS_RAID_REPORT",
        function() return PP.db.raidReadyReport == true end, PP.Settings.SetRaidReadyReport, on("raidHelpers"))
    local reportHint = hint(f, report, "OPTIONS_RAID_REPORT_HINT")

    -- Who is missing the player's buffs (#198), off by default; greyed out for
    -- a class that has none.
    local mine = check(f, reportHint, -28, -8, "raidMyBuffs", "OPTIONS_RAID_MYBUFFS",
        function() return PP.db.raidMyBuffs == true end, PP.Settings.SetRaidMyBuffs,
        function() return PP.db.raidHelpers ~= false and PP.RaidGate.CanBuff() end)
    local mineHint = hint(f, mine, "OPTIONS_RAID_MYBUFFS_HINT")
    refreshers[#refreshers + 1] = function()
        mineHint:SetText(L(PP.RaidGate.CanBuff() and "OPTIONS_RAID_MYBUFFS_HINT" or "OPTIONS_RAID_MYBUFFS_NONE"))
    end
    Options._test.raidMyBuffsHint = mineHint

    -- Who isn't ready and why (#205), for the leader and assistants, off by default.
    local lead = check(f, mineHint, -28, -8, "raidLeadPanel", "OPTIONS_RAID_LEAD",
        function() return PP.db.raidLeadPanel == true end, PP.Settings.SetRaidLeadPanel, on("raidHelpers"))
    local leadHint = hint(f, lead, "OPTIONS_RAID_LEAD_HINT")
    local module = note(f, "OPTIONS_CHECK_MODULE")
    -- What it shows besides the answers (#282): three ticks a line.
    local shows = label(f, "OPTIONS_RAID_LEAD_SHOWS", "GameFontNormal")
    shows:SetPoint("TOPLEFT", leadHint, "BOTTOMLEFT", 0, -10)
    local first, prev
    for i, s in ipairs(PP.Settings.RAID_LEAD_SHOWS) do
        local box = check(f, shows, 0, 0, s.setting, s.name, on(s.setting),
            function(v) PP.Settings.SetRaidLeadShow(s.setting, v) end,
            function() return PP.db.raidHelpers ~= false and PP.db.raidLeadPanel == true end)
        box:ClearAllPoints()
        if i % 3 == 1 then
            box:SetPoint("TOPLEFT", first or shows, "BOTTOMLEFT", first and 0 or -4, first and -2 or -4)
            first = box
        else
            box:SetPoint("LEFT", prev, "RIGHT", 14, 0)
        end
        prev = box.text or box
    end
    module:SetPoint("TOPLEFT", first, "BOTTOMLEFT", 4, -14)
end)

-- The raid tools bar (#206), its own page since #233: its switch first (under
-- the module's), where it shows (#229), its sections, the lock and the
-- pull's seconds; beside them its layout, Apotheca's four settings.
page("OPTIONS_RAID_TOOLS", function(f, p)
    local head = title(p)
    local tools = check(f, head, -4, -16, "raidTools", "OPTIONS_RAID_TOOLS_ON",
        function() return PP.db.raidTools == true end, PP.Settings.SetRaidTools, on("raidHelpers"))
    local toolsHint = hint(f, tools, "OPTIONS_RAID_TOOLS_HINT")
    -- Turned off in a fight: what still answers until its end (Codex on #232).
    refreshers[#refreshers + 1] = function()
        local text = L("OPTIONS_RAID_TOOLS_HINT")
        if PP.RaidGate.ToolsPending() then
            text = text .. "\n|cffff8040" .. L("OPTIONS_RAID_TOOLS_PENDING") .. "|r"
        end
        toolsHint:SetText(text)
    end
    Options._test.raidToolsHint = toolsHint
    local function toolsOn() return PP.db.raidHelpers ~= false and PP.db.raidTools == true end
    local where = label(f, "OPTIONS_RAID_TOOLS_WHERE", "GameFontNormal")
    where:SetPoint("TOPLEFT", toolsHint, "BOTTOMLEFT", 0, -10)
    local prev = where
    for _, w in ipairs({ { "raidToolsRaid", "OPTIONS_RAID_TOOLS_IN_RAID", PP.Settings.SetRaidToolsRaid },
        { "raidToolsDungeon", "OPTIONS_RAID_TOOLS_IN_DUNGEON", PP.Settings.SetRaidToolsDungeon },
        { "raidToolsWorld", "OPTIONS_RAID_TOOLS_IN_WORLD", PP.Settings.SetRaidToolsWorld } }) do
        local box = check(f, where, 0, 0, w[1], w[2], function() return PP.db[w[1]] == true end, w[3], toolsOn)
        box:ClearAllPoints()
        box:SetPoint("LEFT", prev, "RIGHT", prev == where and 6 or 14, 0)
        prev = box.text or box
    end
    local marks = check(f, where, -4, -12, "raidToolsMarks", "OPTIONS_RAID_TOOLS_MARKS", on("raidToolsMarks"),
        PP.Settings.SetRaidToolsMarks, toolsOn)
    local function marksOn() return toolsOn() and PP.db.raidToolsMarks ~= false end
    local ground = check(f, marks, 16, -2, "raidToolsGround", "OPTIONS_RAID_TOOLS_GROUND", on("raidToolsGround"),
        PP.Settings.SetRaidToolsGround, marksOn)
    local pull = check(f, ground, -16, -2, "raidToolsPull", "OPTIONS_RAID_TOOLS_PULL", on("raidToolsPull"),
        PP.Settings.SetRaidToolsPull, toolsOn)
    local pings = check(f, pull, 0, -2, "raidToolsPings", "OPTIONS_RAID_TOOLS_PINGS",
        function() return PP.db.raidToolsPings == true end, PP.Settings.SetRaidToolsPings, toolsOn)
    local keybinds = check(f, pings, 0, -2, "raidToolsKeybinds", "OPTIONS_RAID_TOOLS_KEYBINDS",
        on("raidToolsKeybinds"), PP.Settings.SetRaidToolsKeybinds, toolsOn)
    local lock = check(f, keybinds, 0, -2, "raidToolsLock", "OPTIONS_RAID_TOOLS_LOCK",
        function() return PP.db.raidToolsLock == true end, PP.Settings.SetRaidToolsLock, toolsOn)
    local seconds = label(f, "OPTIONS_RAID_TOOLS_SECONDS", "GameFontNormal")
    seconds:SetPoint("TOPLEFT", lock, "BOTTOMLEFT", 4, -10)
    local pulls = {}
    for _, s in ipairs(PP.Settings.RAID_TOOLS_SECONDS) do pulls[#pulls + 1] = { s, "OPTIONS_RAID_TOOLS_S" .. s } end
    local _, pullGroup = radios(f, seconds, pulls, function() return PP.db.raidToolsPullSeconds end,
        PP.Settings.SetRaidToolsPullSeconds)
    Options._test.raidToolsSeconds = pullGroup

    -- Its layout, in the right column: the direction, then three sliders.
    local layoutHead = label(f, "OPTIONS_RAID_TOOLS_LAYOUT", "GameFontNormal")
    layoutHead:SetPoint("TOPLEFT", marks, "TOPLEFT", 300, 0)
    local lastOrient, orientGroup = radios(f, layoutHead, {
        { "HORIZONTAL", "OPTIONS_RAID_TOOLS_HORIZONTAL" }, { "VERTICAL", "OPTIONS_RAID_TOOLS_VERTICAL" } },
        function() return PP.db.raidToolsOrientation end, PP.Settings.SetRaidToolsOrientation)
    Options._test.raidToolsOrientation = orientGroup
    local S = PP.Settings
    local function px(v) return L("OPTIONS_RAID_TOOLS_PX", v) end
    local rows = slider(f, lastOrient, 0, -14, "raidToolsRows", "OPTIONS_RAID_TOOLS_ROWS", S.RAID_TOOLS_ROWS,
        function() return S.RaidToolsValue("raidToolsRows") end, S.SetRaidToolsRows, toolsOn)
    local size = slider(f, rows, -2, -22, "raidToolsIconSize", "OPTIONS_RAID_TOOLS_ICON_SIZE", S.RAID_TOOLS_ICON_SIZE,
        function() return S.RaidToolsValue("raidToolsIconSize") end, S.SetRaidToolsIconSize, toolsOn, px)
    local padding = slider(f, size, -2, -22, "raidToolsIconPadding", "OPTIONS_RAID_TOOLS_PADDING", S.RAID_TOOLS_PADDING,
        function() return S.RaidToolsValue("raidToolsIconPadding") end, S.SetRaidToolsIconPadding, toolsOn)
    -- The pings (#240, #236), under the layout: the modifier that pings the
    -- target, the swap, then the target click with no target.
    local modLabel = label(f, "OPTIONS_RAID_TOOLS_PING_MODIFIER", "GameFontNormal")
    modLabel:SetPoint("TOPLEFT", padding, "BOTTOMLEFT", -2, -30)
    local lastMod, modGroup = radios(f, modLabel, {
        { "SHIFT", "RAID_TOOLS_CLICK_SHIFT" }, { "CTRL", "RAID_TOOLS_CLICK_CTRL" },
        { "ALT", "RAID_TOOLS_CLICK_ALT" } },
        function() return S.RaidToolsPingModifier() end, S.SetRaidToolsPingModifier)
    Options._test.raidToolsPingModifier = modGroup
    local function pingsOn() return toolsOn() and PP.db.raidToolsPings == true end
    local invert = check(f, lastMod, -4, -4, "raidToolsPingInvert", "OPTIONS_RAID_TOOLS_PING_INVERT",
        function() return PP.db.raidToolsPingInvert == true end, S.SetRaidToolsPingInvert, pingsOn)
    local noTarget = label(f, "OPTIONS_RAID_TOOLS_PING_NO_TARGET", "GameFontNormal")
    noTarget:SetPoint("TOPLEFT", invert, "BOTTOMLEFT", 4, -10)
    local _, pingGroup = radios(f, noTarget, {
        { "CLICK", "OPTIONS_RAID_TOOLS_PING_CLICK" }, { "SELF", "OPTIONS_RAID_TOOLS_PING_SELF" },
        { "NONE", "OPTIONS_RAID_TOOLS_PING_NONE" } },
        function() return S.RaidToolsPingNoTarget() end, S.SetRaidToolsPingNoTarget)
    Options._test.raidToolsPingNoTarget = pingGroup
    refreshers[#refreshers + 1] = function()
        local pingsLive = toolsOn() and PP.db.raidToolsPings == true
        for _, rb in ipairs(pingGroup) do if pingsLive then rb:Enable() else rb:Disable() end end
        for _, rb in ipairs(modGroup) do if pingsLive then rb:Enable() else rb:Disable() end end
        local pullLive = toolsOn() and PP.db.raidToolsPull ~= false
        for _, rb in ipairs(pullGroup) do if pullLive then rb:Enable() else rb:Disable() end end
        for _, rb in ipairs(orientGroup) do if toolsOn() then rb:Enable() else rb:Disable() end end
    end
end)

-- The player's own consumables at the ready check (#197, docs/RAID-HELPERS.md
-- 10.6): the switch, the dungeons, then each spec's list, one tick a need,
-- the active spec's first; its extras under their own heading. All of it is
-- the logged-in character's. In a scroll frame: two lists are long.
Options.CONSO_ROW = 24
page("OPTIONS_CONSO", function(f, p)
    local Own, C = PP.ConsumablesOwn, PP.Consumables
    local head = title(p)
    local switch = check(f, head, -4, -16, "raidConsumables", "OPTIONS_CONSO_ON", Own.On, PP.Settings.SetRaidConsumables,
        on("raidHelpers"))
    local switchHint = hint(f, switch, "OPTIONS_CONSO_HINT")
    refreshers[#refreshers + 1] = function()
        switchHint:SetText(L("OPTIONS_CONSO_HINT", API.PlayerFullName() or "?"))
    end
    Options._test.consoHint = switchHint
    local function live() return Own.Demo() ~= nil or (PP.db.raidHelpers ~= false and Own.On()) end
    local dungeon = check(f, switchHint, -28, -4, "raidConsumablesDungeon", "OPTIONS_CONSO_DUNGEON", Own.Dungeon,
        PP.Settings.SetRaidConsumablesDungeon, function() return PP.db.raidHelpers ~= false and Own.On() end)
    local source = note(f, "OPTIONS_CONSO_SOURCE")
    source:SetPoint("TOPLEFT", dungeon, "BOTTOMLEFT", 4, -6)
    refreshers[#refreshers + 1] = function()
        local text = L("OPTIONS_CONSO_SOURCE", PP.ConsumablesData.READ)
        if Own.Demo() then text = "|cffffd100" .. L("OPTIONS_CONSO_DEMO") .. "|r\n" .. text end
        source:SetText(text)
    end

    local scroll = CreateFrame("ScrollFrame", nil, f, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", source, "BOTTOMLEFT", 0, -8)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -30, 10)
    if scroll.ScrollBar and scroll.ScrollBar.SetHideIfUnscrollable then scroll.ScrollBar:SetHideIfUnscrollable(true) end
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(Options.NOTE_WIDTH + 40, 1)
    scroll:SetScrollChild(content)

    local y
    local heads, subs, rows, tanks = {}, {}, {}, {}
    -- The equipment's checks (10.9), above the lists.
    local gear = content:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    local lists = content:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    local boxes = {}
    for i, c in ipairs(Own.CHECKS) do
        local r = CreateFrame("Frame", nil, content)
        r:SetSize(Options.NOTE_WIDTH + 30, Options.CONSO_ROW)
        r.box = API.SafeFrame("CheckButton", r, "UICheckButtonTemplate", "text")
        r.box:SetSize(22, 22)
        r.box:SetPoint("LEFT")
        r.box:SetScript("OnClick", function(self) PP.Settings.SetRaidConsumablesCheck(c.key, self:GetChecked() == true) end)
        r.text = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        r.text:SetPoint("LEFT", r, "LEFT", 28, 0)
        r.key = c.key
        boxes[i] = r
    end
    Options._test.conso = { heads = heads, subs = subs, rows = rows, tanks = tanks, content = content, boxes = boxes }
    local function place(w, x, height)
        w:ClearAllPoints()
        w:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
        w:Show()
        y = y + height
    end
    local function headRow(i)
        if heads[i] then return heads[i] end
        local h = CreateFrame("Frame", nil, content)
        h:SetSize(Options.NOTE_WIDTH + 30, 26)
        h.icon = h:CreateTexture(nil, "ARTWORK")
        h.icon:SetSize(22, 22)
        h.icon:SetPoint("LEFT")
        h.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        h.name = h:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        h.reset = CreateFrame("Button", nil, h, "UIPanelButtonTemplate")
        h.reset:SetSize(210, 20)
        h.reset:SetPoint("RIGHT")
        h.reset:SetScript("OnClick", function(self) PP.Settings.ResetRaidConsumables(self.list) end)
        heads[i] = h
        return h
    end
    local function subRow(i)
        if not subs[i] then
            subs[i] = content:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
            subs[i]:SetWidth(Options.NOTE_WIDTH)
            subs[i]:SetJustifyH("LEFT")
        end
        return subs[i]
    end
    -- Feral's two guides (10.2): « Farouche : Dégâts / Tank », one pair of
    -- round buttons for each spec group on the tree.
    local function tankRow(i)
        if tanks[i] then return tanks[i] end
        local t = CreateFrame("Frame", nil, content)
        t:SetSize(Options.NOTE_WIDTH, 22)
        t.label = t:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        t.label:SetPoint("LEFT")
        local prev = t.label
        for n, tank in ipairs({ false, true }) do
            local rb, fs = radioButton(t)
            rb:SetPoint("LEFT", prev, "RIGHT", 14, 0)
            rb.tank, rb.label = tank, fs
            rb:SetScript("OnClick", function()
                PP.Settings.SetRaidConsumablesFeralTank(t.group, tank)
                Options.Refresh()
            end)
            t[n] = rb
            prev = fs
        end
        tanks[i] = t
        return t
    end
    local function itemText(id)
        local name, _, quality = Own.Item(id)
        if not name then return L("CONSO_ITEM_LOADING") end
        local ok, r, g, b = pcall(C_Item.GetItemQualityColor, quality or 1)
        if ok and type(r) == "number" and type(b) == "number" then
            return ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, name)
        end
        return name
    end
    Options.CONSO_TIP = 10          -- the items a line's tooltip names
    local function lineTip(self)
        local line = self.line
        if not line then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(Own.NeedName(line.key), 1, 0.82, 0)
        GameTooltip:AddLine(L("CONSO_TIP_ANY_OF"), 0.8, 0.8, 0.8, true)
        for i, id in ipairs(line.items) do
            if i > Options.CONSO_TIP then
                GameTooltip:AddLine(L("CONSO_TIP_MORE", #line.items - Options.CONSO_TIP), 0.6, 0.6, 0.6)
                break
            end
            GameTooltip:AddLine(itemText(id))
        end
        if line.key == "intellect" or line.key == "spirit" then
            GameTooltip:AddLine(L("CONSO_USELESS_" .. line.key), 0.6, 0.6, 0.6, true)
        elseif line.key == "healthstone" then
            GameTooltip:AddLine(L("CONSO_TIP_WARLOCK"), 0.6, 0.6, 0.6, true)
        end
        GameTooltip:Show()
    end
    local function lineRow(i)
        if rows[i] then return rows[i] end
        local r = CreateFrame("Frame", nil, content)
        r:SetSize(Options.NOTE_WIDTH + 30, Options.CONSO_ROW)
        r.box = API.SafeFrame("CheckButton", r, "UICheckButtonTemplate", "text")
        r.box:SetSize(22, 22)
        r.box:SetPoint("LEFT")
        r.box:SetScript("OnClick", function(self)
            PP.Settings.SetRaidConsumablesTick(r.list, r.line.key, self:GetChecked() == true)
        end)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT", r, "LEFT", 28, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.text = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        r.text:SetPoint("LEFT", r, "LEFT", 54, 0)
        r.text:SetWidth(Options.NOTE_WIDTH - 24)
        r.text:SetJustifyH("LEFT")
        r.text:SetWordWrap(false)
        r:EnableMouse(true)
        r:SetScript("OnEnter", lineTip)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rows[i] = r
        return r
    end

    refreshers[#refreshers + 1] = function()
        y = 0
        local nh, ns, nr, nt = 0, 0, 0, 0
        local okL, level = pcall(UnitLevel, "player")
        if not okL or API.IsSecret(level) or Own.Demo() then level = nil end
        local editable = live()
        gear:SetText(L("OPTIONS_CONSO_GEAR"))
        place(gear, 0, 22)
        for _, r in ipairs(boxes) do
            r.text:SetText(L("OPTIONS_CONSO_CHECK_" .. r.key))
            r.box:SetChecked(Own.Check(r.key))
            if editable then r.box:Enable() else r.box:Disable() end
            place(r, 0, Options.CONSO_ROW)
        end
        y = y + 12
        lists:SetText(L("OPTIONS_CONSO_LISTS"))
        place(lists, 0, 24)
        for i, s in ipairs(Own.Sections()) do
            if i > 1 then y = y + 14 end
            nh = nh + 1
            local h = headRow(nh)
            h.icon:SetShown(s.icon ~= nil)
            if s.icon then h.icon:SetTexture(s.icon) end
            h.name:ClearAllPoints()
            h.name:SetPoint("LEFT", h, "LEFT", s.icon and 28 or 0, 0)
            local name = s.name or L(s.active and "CONSO_SPEC_NONE" or "CONSO_SPEC_SECOND")
            local which = #s.groups == 2 and "CONSO_SPEC_BOTH" or s.active and s.list and "CONSO_SPEC_ACTIVE"
            if which then name = name .. " |cff40d040(" .. L(which) .. ")|r" end
            h.name:SetText(name)
            h.reset.list = s.list
            h.reset:SetText(L("OPTIONS_CONSO_RESET"))
            h.reset:SetShown(not s.empty and Own.Changed(s.list))
            place(h, 0, 30)
            if s.why then
                ns = ns + 1
                local sub = subRow(ns)
                sub:SetText(L("CONSO_WHY_" .. s.why))
                place(sub, 0, 18)
            end
            if s.list == "DRUID.feral" or s.list == "DRUID.feraltank" then
                for _, g in ipairs(s.groups) do
                    nt = nt + 1
                    local t = tankRow(nt)
                    t.group = g
                    t.label:SetText(#s.groups == 2 and L("CONSO_FERAL_GROUP", g) or L("CONSO_FERAL"))
                    for _, rb in ipairs({ t[1], t[2] }) do
                        rb:SetChecked(rb.tank == Own.FeralTank(g))
                        rb.label:SetText(L(rb.tank and "CONSO_FERAL_TANK" or "CONSO_FERAL_DPS"))
                        if editable then rb:Enable() else rb:Disable() end
                    end
                    place(t, 0, 26)
                end
            end
            local extras = false
            for _, line in ipairs(s.empty and {} or C.Lines(s.list)) do
                if not line.on and not extras then
                    extras = true
                    ns = ns + 1
                    local sub = subRow(ns)
                    sub:SetText(L("OPTIONS_CONSO_EXTRAS"))
                    y = y + 6
                    place(sub, 0, 18)
                end
                nr = nr + 1
                local r = lineRow(nr)
                r.list, r.line = s.list, line
                r.box:SetChecked(Own.Ticked(s.list, line))
                if editable then r.box:Enable() else r.box:Disable() end
                local best = C.Best(line, level)
                local _, icon = Own.Item(best)
                r.icon:SetTexture(icon or 134400)
                r.text:SetText("|cffffd100" .. Own.NeedName(line.key) .. "|r  " .. itemText(best)
                    .. (#line.items > 1 and " |cff808080" .. L("OPTIONS_CONSO_OR") .. "|r" or ""))
                place(r, 0, Options.CONSO_ROW)
            end
        end
        for list, n in pairs({ [heads] = nh, [subs] = ns, [rows] = nr, [tanks] = nt }) do
            for i = n + 1, #list do list[i]:Hide() end
        end
        content:SetHeight(math.max(1, y))
    end
    Own.OnItems(function() if f:IsVisible() then Options.Refresh() end end)
end)

page("OPTIONS_CRAFTERS", function(f, p)
    local head = title(p)
    local crafters = check(f, head, -4, -16, "crafters", "OPTIONS_CRAFTERS_ON", on("crafters"), PP.Settings.SetCrafters)
    local craftersHint = hint(f, crafters, "OPTIONS_CRAFTERS_HINT")
    local offline = check(f, craftersHint, -4, -4, "craftersHideOffline", "OPTIONS_CRAFTERS_HIDE_OFFLINE",
        function() return PP.db.craftersHideOffline == true end, PP.Settings.SetCraftersHideOffline, on("crafters"))
    local offlineHint = hint(f, offline, "OPTIONS_CRAFTERS_HIDE_OFFLINE_HINT")
    local needs = check(f, offlineHint, -28, -4, "craftersNeeds", "OPTIONS_CRAFTERS_NEEDS", on("craftersNeeds"),
        PP.Settings.SetCraftersNeeds, on("crafters"))
    local needsHint = hint(f, needs, "OPTIONS_CRAFTERS_NEEDS_HINT")
    local answer = check(f, needsHint, -28, -4, "craftersAnswer", "OPTIONS_CRAFTERS_ANSWER", on("craftersAnswer"),
        PP.Settings.SetCraftersAnswer, on("crafters"))
    hint(f, answer, "OPTIONS_CRAFTERS_ANSWER_HINT")
end)

-- The banks (#189, docs/CORE-BANK.md section 8), PR B's minimal page: the
-- switch; a core lead's bank guild (section 4: filled with the current one,
-- Enter or Enregistrer saves, emptied is « aucune », Nom par défaut puts the
-- core's name back), or a line saying only a lead chooses; the bank alts'
-- consents, one box each; the guild bank's rank rule (section 3).
Options.BANK_CONSENT_ROWS = 8
page("OPTIONS_BANK", function(f, p)
    local Rec, Bank = PP.BankRecord, PP.Bank
    local head = title(p)
    local switch = check(f, head, -4, -16, "bank", "OPTIONS_BANK_ON", on("bank"), PP.Settings.SetBank)
    local switchHint = hint(f, switch, "OPTIONS_BANK_HINT")

    local leadHead = label(f, "OPTIONS_BANK_LEAD_HEAD", "GameFontNormalLarge")
    leadHead:SetPoint("TOPLEFT", switchHint, "BOTTOMLEFT", -24, -16)
    local leadText = label(f, "", "GameFontHighlight", true)
    leadText:SetPoint("TOPLEFT", leadHead, "BOTTOMLEFT", 0, -8)
    leadText:SetWidth(Options.NOTE_WIDTH)
    leadText:SetJustifyH("LEFT")
    local box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    box:SetSize(220, 20)
    box:SetAutoFocus(false)
    box:SetMaxLetters(Bank.NAME_MAX)
    box:SetPoint("TOPLEFT", leadText, "BOTTOMLEFT", 6, -6)
    local save = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    save:SetSize(120, 22)
    save:SetPoint("LEFT", box, "RIGHT", 8, 0)
    local default = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    default:SetSize(140, 22)
    default:SetPoint("LEFT", save, "RIGHT", 6, 0)
    local status = note(f, "")
    local leadHint = note(f, "OPTIONS_BANK_LEAD_HINT")
    leadHint:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -4)
    Options._test.bankBox, Options._test.bankSave, Options._test.bankDefault = box, save, default
    Options._test.bankLead, Options._test.bankStatus = leadText, status

    local err   -- the last refused save's reason, until the next refresh of a good one
    local function submit(text)
        local team = Rec.LeadTeam()
        local ok, why = Rec.SetChoice(team, text)
        err = not ok and why or nil
        box:ClearFocus()
        Options.Refresh()
    end
    box:SetScript("OnEnterPressed", function(self) submit(self:GetText()) end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); Options.Refresh() end)
    save:SetScript("OnClick", function() submit(box:GetText()) end)
    default:SetScript("OnClick", function()
        local team = Rec.LeadTeam()
        if team then submit(Bank.DEFAULT_GUILD[team]) end
    end)

    local consentHead = label(f, "OPTIONS_BANK_CONSENTS", "GameFontNormalLarge")
    consentHead:SetPoint("TOPLEFT", leadHint, "BOTTOMLEFT", 0, -16)
    local consentHint = note(f, "OPTIONS_BANK_CONSENTS_HINT")
    consentHint:SetPoint("TOPLEFT", consentHead, "BOTTOMLEFT", 0, -4)
    local none = note(f, "OPTIONS_BANK_CONSENTS_NONE")
    none:SetPoint("TOPLEFT", consentHint, "BOTTOMLEFT", 0, -6)
    local rows, prev = {}, consentHint
    for i = 1, Options.BANK_CONSENT_ROWS do
        local b = API.SafeFrame("CheckButton", f, "UICheckButtonTemplate", "text")
        b:SetSize(24, 24)
        b:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", i == 1 and -4 or 0, i == 1 and -4 or 0)
        b.label = b.text or label(f, "", "GameFontHighlight", true)
        if not b.text then b.label:SetPoint("LEFT", b, "RIGHT", 4, 0) end
        b:SetScript("OnClick", function(self)
            if self.guild then Rec.SetConsent(self.guild, self.team, self:GetChecked() == true) end
        end)
        rows[i], prev = b, b
    end
    Options._test.bankConsents = rows
    local rights = note(f, "OPTIONS_BANK_RIGHTS")
    rights:SetPoint("TOPLEFT", rows[#rows], "BOTTOMLEFT", 4, -12)

    refreshers[#refreshers + 1] = function()
        local onNow = Rec.On()
        local team = onNow and Rec.LeadTeam() or nil
        save:SetText(L("OPTIONS_BANK_SAVE"))
        default:SetText(L("OPTIONS_BANK_DEFAULT"))
        box:SetShown(team ~= nil)
        save:SetShown(team ~= nil)
        default:SetShown(team ~= nil)
        leadHint:SetShown(team ~= nil)
        status:ClearAllPoints()
        if team then
            leadText:SetText(L("OPTIONS_BANK_LEAD", L("TEAM_" .. team)))
            status:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, -6)
            local t = Rec.Team(team)
            if not box:HasFocus() then
                local ch = Rec.Choice(team)
                local name
                if ch then name = ch.name or "" elseif t then name = t.name or "" else name = Bank.DEFAULT_GUILD[team] end
                box:SetText(name)
            end
            if err then
                status:SetText(L("BANK_ERR_" .. err))
            elseif not t then
                status:SetText("")
            elseif t.refused then
                status:SetText(L("OPTIONS_BANK_REFUSED_" .. t.refused, t.name))
            elseif t.name == false then
                status:SetText(L("OPTIONS_BANK_CURRENT", L("BANK_NONE")))
            elseif not t.by then
                status:SetText(L("OPTIONS_BANK_CURRENT", L("BANK_DEFAULT", t.name)))
            else
                status:SetText(L("OPTIONS_BANK_CURRENT", t.name))
            end
        else
            leadText:SetText(L(onNow and "OPTIONS_BANK_LEAD_NONE" or "OPTIONS_BANK_OFF"))
            status:SetPoint("TOPLEFT", leadText, "BOTTOMLEFT", 0, 0)
            status:SetText("")
        end
        err = nil
        local list = Rec.Consents()
        none:SetShown(#list == 0)
        for i, b in ipairs(rows) do
            local e = list[i]
            b.guild, b.team = e and e.guild or nil, e and e.team or nil
            if e then
                b.label:SetText(L("OPTIONS_BANK_CONSENT_ROW", e.guild, L("TEAM_" .. e.team)))
                b:SetChecked(e.allowed)
                if onNow then b:Enable() else b:Disable() end
                b:Show()
            else
                b:Hide()
            end
        end
    end
end)

-- The guild on the world map (#173): its switch, then under it the tick the
-- map's own filter menu shares.
page("OPTIONS_MAP", function(f, p)
    local head = title(p)
    local map = check(f, head, -4, -16, "guildMap", "OPTIONS_MAP_ON", on("guildMap"), PP.Settings.SetGuildMap)
    local mapHint = hint(f, map, "OPTIONS_MAP_HINT")
    local shown = check(f, mapHint, -4, -4, "guildMapShown", "OPTIONS_MAP_SHOWN", on("guildMapShown"),
        PP.Settings.SetGuildMapShown, on("guildMap"))
    hint(f, shown, "OPTIONS_MAP_SHOWN_HINT")
end)

-- The item names (#151): their switch, off by default.
page("OPTIONS_ITEMNAMES", function(f, p)
    local head = title(p)
    local names = check(f, head, -4, -16, "itemNames", "OPTIONS_ITEMNAMES_ON",
        function() return PP.db.itemNames == true end, PP.Settings.SetItemNames)
    hint(f, names, "OPTIONS_ITEMNAMES_HINT")
end)

-- The hello (#3): its switch, then under it the out-of-date notice.
page("OPTIONS_VERSIONS", function(f, p)
    local head = title(p)
    local hello = check(f, head, -4, -16, "hello", "OPTIONS_HELLO", on("hello"), PP.Settings.SetHello)
    local helloHint = hint(f, hello, "OPTIONS_HELLO_HINT")
    local notice = check(f, helloHint, -4, -4, "updateNotice", "OPTIONS_UPDATE_NOTICE", on("updateNotice"),
        PP.Settings.SetUpdateNotice, on("hello"))
    hint(f, notice, "OPTIONS_UPDATE_NOTICE_HINT")
end)

-- The level cap (#19): the line and the fanfare.
page("OPTIONS_LEVELS", function(f, p)
    local head = title(p)
    local chat = check(f, head, -4, -16, "capChat", "OPTIONS_CAP_CHAT", on("capChat"), PP.Settings.SetCapChat,
        nil, levelCap)
    local sound = check(f, chat, 0, -4, "capSound", "OPTIONS_CAP_SOUND", on("capSound"), PP.Settings.SetCapSound,
        nil, levelCap)
    hint(f, sound, "OPTIONS_CAP_HINT")
end, levelCap)

local function buildAll()
    for _, p in ipairs(PAGES) do p.build(p.frame, p) end
end

for _, p in ipairs(PAGES) do
    p.frame:SetScript("OnShow", function()
        if not Options.built then
            Options.built = true
            buildAll()
        end
        Options.Refresh()
    end)
end

function Options.Refresh()
    if not Options.built then return end
    for _, refresh in ipairs(refreshers) do refresh() end
end

-- Called once at PLAYER_LOGIN by ParsePartout.lua: the main page, then the
-- modules' right after it, in order (the porting guide's measured recipe).
function Options.Register()
    if category or not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
    Settings.RegisterAddOnCategory(category)
    if not Settings.RegisterCanvasLayoutSubcategory then
        API.Fail("options pages", API.Text("OPTIONS_PAGES_MISSING"))
        return
    end
    for i = 2, #PAGES do
        local p = PAGES[i]
        if not p.listed or p.listed() then
            p.frame.name = pageName(p)
            local ok, sub = pcall(Settings.RegisterCanvasLayoutSubcategory, category, p.frame, p.frame.name)
            if ok then p.category = sub else API.Fail("options pages", sub) end
        end
    end
end

-- Open the main page, or a module's by its title's key (OPTIONS_CORELEAD);
-- false when the Settings framework can't.
function Options.Open(key)
    if not (category and Settings and Settings.OpenToCategory) then return false end
    local target = category
    for _, p in ipairs(PAGES) do
        if key and p.key == key and type(p.category) == "table" and p.category.GetID then target = p.category end
    end
    return pcall(Settings.OpenToCategory, target:GetID()) and true or false
end

Options._test = { panel = panel, refreshers = refreshers, pages = PAGES, notes = notes }
