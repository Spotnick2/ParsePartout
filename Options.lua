-- Options.lua: the page in Esc > Options > AddOns, built with the porting
-- guide's measured recipe ("An Options page with sub-pages and an About page"):
-- a plain Frame with .name, hidden at creation (or the first visit is blank),
-- controls built on the first OnShow, every value AND every text re-read on
-- every OnShow (the language can change), registered once at PLAYER_LOGIN
-- from ParsePartout.lua.
--
-- The version, the language, buttons to the window and to What's new; each feature adds its own
-- controls here as it lands. Choices are radio groups, not dropdowns (the
-- porting guide's measured recipe; the helpers are GlassMail's).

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

local function build()
    local title = label(panel, "|cffe8b03aParse|r Partout", "GameFontNormalHuge", true)
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)
    local version = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    version:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    refreshers[#refreshers + 1] = function() version:SetText(L("OPTIONS_VERSION", PP.VersionText())) end

    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetSize(180, 22)
    open:SetPoint("TOPLEFT", version, "BOTTOMLEFT", 0, -16)
    open:SetScript("OnClick", function() PP.Window.Show() end)
    refreshers[#refreshers + 1] = function() open:SetText(L("OPTIONS_OPEN")) end
    Options._test.open = open

    local news = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    news:SetSize(140, 22)
    news:SetPoint("LEFT", open, "RIGHT", 8, 0)
    news:SetScript("OnClick", function() PP.WhatsNew.Open() end)
    refreshers[#refreshers + 1] = function() news:SetText(L("OPTIONS_WHATSNEW_OPEN")) end
    Options._test.whatsNewOpen = news

    local minimap = API.SafeFrame("CheckButton", panel, "UICheckButtonTemplate", "text")
    minimap:SetSize(24, 24)
    minimap:SetPoint("TOPLEFT", open, "BOTTOMLEFT", -4, -10)
    minimap:SetScript("OnClick", function(self) PP.Settings.SetMinimapButton(self:GetChecked() == true) end)
    local minimapLabel = minimap.text or label(panel, "", "GameFontHighlight", true)
    if not minimap.text then minimapLabel:SetPoint("LEFT", minimap, "RIGHT", 4, 0) end
    refreshers[#refreshers + 1] = function()
        minimap:SetChecked(PP.MinimapButton.Shown())
        minimapLabel:SetText(L("OPTIONS_MINIMAP"))
    end
    Options._test.minimap = minimap

    -- A guildmate reaching the level cap (#19): the chat line, the fanfare.
    local above = minimap
    for _, cap in ipairs({ { "capChat", "OPTIONS_CAP_CHAT", PP.Settings.SetCapChat },
                           { "capSound", "OPTIONS_CAP_SOUND", PP.Settings.SetCapSound } }) do
        local key, text, set = cap[1], cap[2], cap[3]
        local box = API.SafeFrame("CheckButton", panel, "UICheckButtonTemplate", "text")
        box:SetSize(24, 24)
        box:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -4)
        box:SetScript("OnClick", function(self) set(self:GetChecked() == true) end)
        local boxLabel = box.text or label(panel, "", "GameFontHighlight", true)
        if not box.text then boxLabel:SetPoint("LEFT", box, "RIGHT", 4, 0) end
        refreshers[#refreshers + 1] = function()
            box:SetChecked(PP.db[key] ~= false)
            boxLabel:SetText(L(text, API.LevelCap()))
        end
        Options._test[key] = box
        above = box
    end
    local capHint = label(panel, "OPTIONS_CAP_HINT", "GameFontDisableSmall")
    capHint:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 28, 0)

    -- The hello (#3): its switch, then under it the out-of-date notice.
    local hello = API.SafeFrame("CheckButton", panel, "UICheckButtonTemplate", "text")
    hello:SetSize(24, 24)
    hello:SetPoint("TOPLEFT", capHint, "BOTTOMLEFT", -28, -8)
    hello:SetScript("OnClick", function(self) PP.Settings.SetHello(self:GetChecked() == true) end)
    local helloLabel = hello.text or label(panel, "", "GameFontHighlight", true)
    if not hello.text then helloLabel:SetPoint("LEFT", hello, "RIGHT", 4, 0) end
    refreshers[#refreshers + 1] = function()
        hello:SetChecked(PP.db.hello ~= false)
        helloLabel:SetText(L("OPTIONS_HELLO"))
    end
    Options._test.hello = hello
    local helloHint = label(panel, "OPTIONS_HELLO_HINT", "GameFontDisableSmall")
    helloHint:SetPoint("TOPLEFT", hello, "BOTTOMLEFT", 28, 0)

    local notice = API.SafeFrame("CheckButton", panel, "UICheckButtonTemplate", "text")
    notice:SetSize(24, 24)
    notice:SetPoint("TOPLEFT", helloHint, "BOTTOMLEFT", -4, -4)
    notice:SetScript("OnClick", function(self) PP.Settings.SetUpdateNotice(self:GetChecked() == true) end)
    local noticeLabel = notice.text or label(panel, "", "GameFontHighlight", true)
    if not notice.text then noticeLabel:SetPoint("LEFT", notice, "RIGHT", 4, 0) end
    refreshers[#refreshers + 1] = function()
        notice:SetChecked(PP.db.updateNotice ~= false)
        if PP.db.hello == false then notice:Disable() else notice:Enable() end
        noticeLabel:SetText(L("OPTIONS_UPDATE_NOTICE"))
    end
    Options._test.updateNotice = notice
    local noticeHint = label(panel, "OPTIONS_UPDATE_NOTICE_HINT", "GameFontDisableSmall")
    noticeHint:SetPoint("TOPLEFT", notice, "BOTTOMLEFT", 28, 0)

    local language = label(panel, "OPTIONS_LANGUAGE", "GameFontNormal")
    language:SetPoint("TOPLEFT", noticeHint, "BOTTOMLEFT", -24, -12)
    local choices = {}
    for _, v in ipairs(PP.Locale.LANGUAGES) do choices[#choices + 1] = { v, "LANGUAGE_" .. v } end
    local last, group = radios(panel, language, choices, function() return PP.db.language end,
        function(v)
            PP.Settings.SetLanguage(v)
            Options.Refresh()   -- the page itself changes language
        end)
    Options._test.languageRadios = group

    -- The guild's communications (What's new), French by default (#45).
    local comm = label(panel, "OPTIONS_COMM_LANGUAGE", "GameFontNormal")
    comm:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -12)
    local commHint = label(panel, "OPTIONS_COMM_LANGUAGE_HINT", "GameFontDisableSmall")
    commHint:SetPoint("TOPLEFT", comm, "BOTTOMLEFT", 0, -2)
    local commChoices = {}
    for _, v in ipairs(PP.Locale.COMM_LANGUAGES) do commChoices[#commChoices + 1] = { v, "LANGUAGE_" .. v } end
    local commGroup
    last, commGroup = radios(panel, commHint, commChoices, function() return PP.Locale.Communications() end,
        function(v) PP.Settings.SetCommLanguage(v) end)
    Options._test.commRadios = commGroup

    local annuaire = label(panel, "OPTIONS_ANNUAIRE", "GameFontNormal")
    annuaire:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -16)
    local alt = API.SafeFrame("CheckButton", panel, "UICheckButtonTemplate", "text")
    alt:SetSize(24, 24)
    alt:SetPoint("TOPLEFT", annuaire, "BOTTOMLEFT", -4, -6)
    alt:SetScript("OnClick", function(self) PP.Settings.SetShowMains(self:GetChecked() == true) end)
    local altLabel = alt.text or label(panel, "", "GameFontHighlight", true)
    if not alt.text then altLabel:SetPoint("LEFT", alt, "RIGHT", 4, 0) end
    refreshers[#refreshers + 1] = function()
        alt:SetChecked(PP.db.showMains ~= false)
        altLabel:SetText(L("FILTER_MAINS"))
    end
    Options._test.showMains = alt
    local altHint = label(panel, "OPTIONS_MAINS_HINT", "GameFontDisableSmall")
    altHint:SetPoint("TOPLEFT", alt, "BOTTOMLEFT", 28, 0)

    local openBox = API.SafeFrame("CheckButton", panel, "UICheckButtonTemplate", "text")
    openBox:SetSize(24, 24)
    openBox:SetPoint("TOPLEFT", altHint, "BOTTOMLEFT", -28, -8)
    openBox:SetScript("OnClick", function(self) PP.Settings.SetOpenOnDirectory(self:GetChecked() == true) end)
    local openLabel = openBox.text or label(panel, "", "GameFontHighlight", true)
    if not openBox.text then openLabel:SetPoint("LEFT", openBox, "RIGHT", 4, 0) end
    refreshers[#refreshers + 1] = function()
        openBox:SetChecked(PP.db.openOnDirectory == true)
        openLabel:SetText(L("OPTIONS_OPEN_DIRECTORY"))
    end
    Options._test.openOnDirectory = openBox
    local openHint = label(panel, "OPTIONS_OPEN_DIRECTORY_HINT", "GameFontDisableSmall")
    openHint:SetPoint("TOPLEFT", openBox, "BOTTOMLEFT", 28, 0)

    -- The Armory pack (#36): its switch.
    local armory = API.SafeFrame("CheckButton", panel, "UICheckButtonTemplate", "text")
    armory:SetSize(24, 24)
    armory:SetPoint("TOPLEFT", openHint, "BOTTOMLEFT", -28, -8)
    armory:SetScript("OnClick", function(self) PP.Settings.SetArmory(self:GetChecked() == true) end)
    local armoryLabel = armory.text or label(panel, "", "GameFontHighlight", true)
    if not armory.text then armoryLabel:SetPoint("LEFT", armory, "RIGHT", 4, 0) end
    refreshers[#refreshers + 1] = function()
        armory:SetChecked(PP.db.armory ~= false)
        armoryLabel:SetText(L("OPTIONS_ARMORY"))
    end
    Options._test.armory = armory
    local armoryHint = label(panel, "OPTIONS_ARMORY_HINT", "GameFontDisableSmall")
    armoryHint:SetPoint("TOPLEFT", armory, "BOTTOMLEFT", 28, 0)

    -- The group board (#6): its switch first; its finer settings go under it.
    local groups = label(panel, "OPTIONS_GROUPS", "GameFontNormal")
    groups:SetPoint("TOPLEFT", armoryHint, "BOTTOMLEFT", -24, -16)
    local board = API.SafeFrame("CheckButton", panel, "UICheckButtonTemplate", "text")
    board:SetSize(24, 24)
    board:SetPoint("TOPLEFT", groups, "BOTTOMLEFT", -4, -6)
    board:SetScript("OnClick", function(self) PP.Settings.SetGroupBoard(self:GetChecked() == true) end)
    local boardLabel = board.text or label(panel, "", "GameFontHighlight", true)
    if not board.text then boardLabel:SetPoint("LEFT", board, "RIGHT", 4, 0) end
    refreshers[#refreshers + 1] = function()
        board:SetChecked(PP.db.groupBoard ~= false)
        boardLabel:SetText(L("OPTIONS_GROUP_BOARD"))
    end
    Options._test.groupBoard = board
    local boardHint = label(panel, "OPTIONS_GROUP_BOARD_HINT", "GameFontDisableSmall")
    boardHint:SetPoint("TOPLEFT", board, "BOTTOMLEFT", 28, 0)

    -- Under it, greyed out while it is off: a new applicant's line and sound.
    above = boardHint
    for i, alert in ipairs({ { "groupChat", "OPTIONS_GROUP_CHAT", PP.Settings.SetGroupChat },
                             { "groupSound", "OPTIONS_GROUP_SOUND", PP.Settings.SetGroupSound } }) do
        local key, text, set = alert[1], alert[2], alert[3]
        local box = API.SafeFrame("CheckButton", panel, "UICheckButtonTemplate", "text")
        box:SetSize(24, 24)
        box:SetPoint("TOPLEFT", above, "BOTTOMLEFT", i == 1 and -4 or 0, -4)
        box:SetScript("OnClick", function(self) set(self:GetChecked() == true) end)
        local boxLabel = box.text or label(panel, "", "GameFontHighlight", true)
        if not box.text then boxLabel:SetPoint("LEFT", box, "RIGHT", 4, 0) end
        refreshers[#refreshers + 1] = function()
            box:SetChecked(PP.db[key] ~= false)
            if PP.db.groupBoard == false then box:Disable() else box:Enable() end
            boxLabel:SetText(L(text))
        end
        Options._test[key] = box
        above = box
    end
    local alertHint = label(panel, "OPTIONS_GROUP_ALERTS_HINT", "GameFontDisableSmall")
    alertHint:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 28, 0)

    -- The What's new window after an update (#45).
    local newsBox = API.SafeFrame("CheckButton", panel, "UICheckButtonTemplate", "text")
    newsBox:SetSize(24, 24)
    newsBox:SetPoint("TOPLEFT", alertHint, "BOTTOMLEFT", -28, -12)
    newsBox:SetScript("OnClick", function(self) PP.Settings.SetWhatsNew(self:GetChecked() == true) end)
    local newsLabel = newsBox.text or label(panel, "", "GameFontHighlight", true)
    if not newsBox.text then newsLabel:SetPoint("LEFT", newsBox, "RIGHT", 4, 0) end
    refreshers[#refreshers + 1] = function()
        newsBox:SetChecked(PP.db.whatsNew ~= false)
        newsLabel:SetText(L("OPTIONS_WHATSNEW"))
    end
    Options._test.whatsNew = newsBox
    local newsHint = label(panel, "OPTIONS_WHATSNEW_HINT", "GameFontDisableSmall")
    newsHint:SetPoint("TOPLEFT", newsBox, "BOTTOMLEFT", 28, 0)

    local hint = label(panel, "OPTIONS_HINT", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", newsHint, "BOTTOMLEFT", -24, -16)
end

function Options.Refresh()
    if not Options.built then return end
    for _, refresh in ipairs(refreshers) do refresh() end
end

panel:SetScript("OnShow", function()
    if not Options.built then
        Options.built = true
        build()
    end
    Options.Refresh()
end)

-- Called once at PLAYER_LOGIN by ParsePartout.lua.
function Options.Register()
    if category or not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
    Settings.RegisterAddOnCategory(category)
end

-- Open the page; false when the Settings framework can't.
function Options.Open()
    if not (category and Settings and Settings.OpenToCategory) then return false end
    return pcall(Settings.OpenToCategory, category:GetID()) and true or false
end

Options._test = { panel = panel, refreshers = refreshers }
