-- Options.lua: Esc > Options > AddOns > Parse Partout, built with the porting
-- guide's measured recipe ("An Options page with sub-pages and an About page"):
-- plain Frames with .name, hidden at creation (or the first visit is blank),
-- registered once at PLAYER_LOGIN from ParsePartout.lua, the sub-pages right
-- after the main page, in order. Every value AND every text is re-read on every
-- show (the language can change).
--
-- One page ran past the bottom of the Settings panel (#67): the main page holds
-- what belongs to the whole addon, and the feature modules have theirs, one or
-- several to a page (#285, docs/OPTIONS.md): Guilde, Alts et discussion, Groupes,
-- Invitations de raid, Raid et donjons, Barre d'outils de raid, Préparation au
-- combat, Artisans et objets, Banques. A new module adds its panel to one, or a
-- page to PAGES. Every control of every page is built on the first show of any
-- of them. The list's names are read in the language at login: a category's
-- name is Blizzard's field, never written after registration, so a language
-- change renames them at the next /reload (the pages' own texts change at
-- once).
--
-- The pages are moving to OptionsKit.lua's panels (#285, docs/OPTIONS.md), which
-- place their own rows. Barre d'outils de raid and Préparation au combat still use
-- the helpers below, which anchor each control to the one above and go with them.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local L = function(...) return PP.L(...) end
local Options = {}
PP.Options = Options
local Kit = PP.OptionsKit

local panel = CreateFrame("Frame")
panel.name = "Parse Partout"
panel:Hide()

local category
local refreshers = Kit.refreshers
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
        local rb, fs = Kit.RadioButton(parent)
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
local function ticked(key) return function() return PP.db[key] == true end end
-- A dropdown's choices: each value, and the locale key it's named by.
local function choices(values, prefix)
    local out = {}
    for i, v in ipairs(values) do out[i] = { v, prefix .. v } end
    return out
end

-- The pages: the main one first, then each module's, in the list's order.
-- key: the locale key of its name and title. listed(), when given, says at login whether the page is registered at all.
local PAGES = {}

local function page(key, build, listed)
    local frame = key and CreateFrame("Frame") or panel
    frame:Hide()
    PAGES[#PAGES + 1] = { frame = frame, key = key, build = build, listed = listed }
end

-- A module page's title, in the current language.
local function title(p)
    local fs = p.frame:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    fs:SetPoint("TOPLEFT", p.frame, "TOPLEFT", 16, -16)
    refreshers[#refreshers + 1] = function() fs:SetText(L(p.key)) end
    return fs
end

page(nil, function(f)
    local S = PP.Settings
    local body = Kit.Page(f, nil, function() return L("OPTIONS_VERSION", PP.VersionText()) end)
    Kit.Buttons(body, {
        { name = "open", text = "OPTIONS_OPEN", click = function() PP.Window.Show() end },
        { name = "whatsNewOpen", text = "OPTIONS_WHATSNEW_OPEN", click = function() PP.WhatsNew.Open() end } })

    local general = Kit.Panel(body, "OPTIONS_GENERAL")
    Kit.Check(general, { name = "minimap", text = "OPTIONS_MINIMAP",
        get = function() return PP.MinimapButton.Shown() end, set = S.SetMinimapButton })
    Kit.Dropdown(general, { name = "language", text = "OPTIONS_LANGUAGE", choices = choices(PP.Locale.LANGUAGES, "LANGUAGE_"),
        get = function() return PP.db.language end, set = function(v)
            S.SetLanguage(v)
            Options.Refresh()   -- the pages themselves change language
        end })
    -- The guild's communications (What's new and the rest), French by default (#45).
    Kit.Dropdown(general, { name = "commLanguage", text = "OPTIONS_COMM_LANGUAGE", note = "OPTIONS_COMM_LANGUAGE_NOTE",
        tip = "OPTIONS_COMM_LANGUAGE_HINT", choices = choices(PP.Locale.COMM_LANGUAGES, "LANGUAGE_"),
        get = PP.Locale.Communications, set = S.SetCommLanguage })
    -- The look (Theme.lua), and the one in use.
    Kit.Dropdown(general, { name = "theme", text = "OPTIONS_THEME", note = PP.Theme.Text,
        choices = choices(PP.Theme.CHOICES, "THEME_"), get = function() return PP.db.theme end, set = S.SetTheme })
    -- The What's new window after an update (#45).
    Kit.Check(general, { name = "whatsNew", text = "OPTIONS_WHATSNEW", tip = "OPTIONS_WHATSNEW_HINT",
        get = on("whatsNew"), set = S.SetWhatsNew })

    -- The plugins, all opt-in (#291): the same switches as on their own pages.
    local modules = Kit.Panel(body, "OPTIONS_MODULES")
    Kit.Check(modules, { name = "moduleCoreInvite", text = "OPTIONS_CORELEAD", note = "OPTIONS_MODULE_CORELEAD_NOTE",
        tip = "OPTIONS_COREINV_HINT", get = on("coreInvite"), set = S.SetCoreInvite })
    Kit.Check(modules, { name = "moduleRaidHelpers", text = "OPTIONS_RAID_HEAD", tip = "OPTIONS_RAID_HINT",
        get = on("raidHelpers"), set = S.SetRaidHelpers,
        -- Turned off in a fight: what still answers, as on its page.
        note = function()
            if PP.RaidGate.ToolsPending() then return "|cffff8040" .. L("OPTIONS_RAID_PENDING") .. "|r" end
            return L("OPTIONS_MODULE_RAID_NOTE")
        end })
    Kit.Check(modules, { name = "moduleItemNames", text = "OPTIONS_ITEMNAMES", note = "OPTIONS_MODULE_ITEMNAMES_NOTE",
        tip = "OPTIONS_ITEMNAMES_HINT", get = ticked("itemNames"), set = S.SetItemNames })

    -- The hello (#3): its switch, then under it the out-of-date notice.
    local versions = Kit.Panel(body, "OPTIONS_VERSIONS")
    Kit.Check(versions, { name = "hello", text = "OPTIONS_HELLO", note = "OPTIONS_HELLO_NOTE", tip = "OPTIONS_HELLO_HINT",
        get = on("hello"), set = S.SetHello })
    Kit.Check(versions, { name = "updateNotice", text = "OPTIONS_UPDATE_NOTICE", tip = "OPTIONS_UPDATE_NOTICE_HINT",
        get = on("updateNotice"), set = S.SetUpdateNotice, enabled = on("hello"), indent = Kit.INDENT })

    Kit.Text(body, "OPTIONS_HINT")
end)

-- What shows the guild: the directory, the Armory pack (#36) and its sheet
-- (#134), the world map (#173), the level cap (#19). Each module's switch is
-- first in its own panel.
page("OPTIONS_GUILD", function(f)
    local S = PP.Settings
    local body = Kit.Page(f, "OPTIONS_GUILD", "OPTIONS_GUILD_SUB")

    local directory = Kit.Panel(body, "OPTIONS_ANNUAIRE")
    Kit.Check(directory, { name = "showMains", text = "FILTER_MAINS", tip = "OPTIONS_MAINS_HINT",
        get = on("showMains"), set = S.SetShowMains })
    Kit.Check(directory, { name = "openOnDirectory", text = "OPTIONS_OPEN_DIRECTORY", tip = "OPTIONS_OPEN_DIRECTORY_HINT",
        get = ticked("openOnDirectory"), set = S.SetOpenOnDirectory })

    local armory = Kit.Panel(body, "OPTIONS_ARMORY_HEAD")
    Kit.Check(armory, { name = "armory", text = "OPTIONS_ARMORY", tip = "OPTIONS_ARMORY_HINT",
        get = on("armory"), set = S.SetArmory })
    Kit.Check(armory, { name = "armorySheet", text = "OPTIONS_ARMORY_SHEET", tip = "OPTIONS_ARMORY_SHEET_HINT",
        get = on("armorySheet"), set = S.SetArmorySheet, enabled = on("armory"), indent = Kit.INDENT })

    local map = Kit.Panel(body, "OPTIONS_MAP")
    Kit.Check(map, { name = "guildMap", text = "OPTIONS_MAP_ON", tip = "OPTIONS_MAP_HINT",
        get = on("guildMap"), set = S.SetGuildMap })
    -- The tick the map's own filter menu shares.
    Kit.Check(map, { name = "guildMapShown", text = "OPTIONS_MAP_SHOWN", tip = "OPTIONS_MAP_SHOWN_HINT",
        get = on("guildMapShown"), set = S.SetGuildMapShown, enabled = on("guildMap"), indent = Kit.INDENT })

    local function capped(key) return function() return L(key, API.LevelCap()) end end
    local levels = Kit.Panel(body, capped("OPTIONS_LEVELS"))
    Kit.Check(levels, { name = "capChat", text = capped("OPTIONS_CAP_CHAT"), get = on("capChat"), set = S.SetCapChat })
    Kit.Check(levels, { name = "capSound", text = capped("OPTIONS_CAP_SOUND"), get = on("capSound"), set = S.SetCapSound })
    Kit.Text(levels, "OPTIONS_CAP_HINT", { shown = function() return API.AddOnLoaded("GuildSpy") end })
end)

-- The alts (#5, docs/ALTS.md section 5) and the mains in chat (#63,
-- docs/MAINS-IN-CHAT.md), two modules that don't depend on each other: the
-- sharing's switch; the chat's, opt-in, with a preview of an invented guild
-- line; then the player's characters in the guild (AltsLive.Characters), each
-- with its source and state, the main's round button and « Pas à moi »
-- (Annuler once excluded), « Automatique » first. The list is last: a player
-- may have many.
Options.PREVIEW_ALT = { name = "Ombrelune Vaillefer", classToken = "MAGE" }      -- invented
Options.PREVIEW_MAIN = { name = "Garance Brisefer", classToken = "WARRIOR" }
page("OPTIONS_ALTS_CHAT", function(f)
    local S = PP.Settings
    local body = Kit.Page(f, "OPTIONS_ALTS_CHAT", "OPTIONS_ALTS_CHAT_SUB")

    local share = Kit.Panel(body, "OPTIONS_ALTS")
    Kit.Check(share, { name = "alts", text = "OPTIONS_ALTS_ON", tip = "OPTIONS_ALTS_HINT", note = "OPTIONS_ALTS_NOTE",
        get = on("alts"), set = S.SetAlts })

    local chat = Kit.Panel(body, "OPTIONS_CHAT")
    local chatOn = ticked("chatMains")
    Kit.Check(chat, { name = "chatMains", text = "OPTIONS_CHAT_ON", tip = "OPTIONS_CHAT_HINT", get = chatOn, set = S.SetChatMains })
    Kit.Dropdown(chat, { name = "chatMainsWhere", text = "OPTIONS_CHAT_WHERE", tip = "OPTIONS_CHAT_WHERE_HINT",
        choices = choices({ "all", "guild" }, "OPTIONS_CHAT_WHERE_"), width = 220,
        get = function() return PP.db.chatMainsWhere end, set = S.SetChatMainsWhere, enabled = chatOn, indent = Kit.INDENT })
    Kit.Check(chat, { name = "chatMainsPresence", text = "OPTIONS_CHAT_PRESENCE", get = on("chatMainsPresence"),
        set = S.SetChatMainsPresence, enabled = chatOn, indent = Kit.INDENT })
    Kit.Dropdown(chat, { name = "chatMainsFormat", text = "OPTIONS_CHAT_FORMAT",
        choices = choices(PP.ChatMains.FORMATS, "OPTIONS_CHAT_FORMAT_"), width = 220,
        get = function() return PP.db.chatMainsFormat end, set = S.SetChatMainsFormat, enabled = chatOn, indent = Kit.INDENT })
    Kit.Text(chat, "OPTIONS_CHAT_PREVIEW", { indent = Kit.INDENT })
    Options._test.chatMainsPreview = Kit.Text(chat, function()
        local alt, main = Options.PREVIEW_ALT, Options.PREVIEW_MAIN
        local colors = rawget(_G, "RAID_CLASS_COLORS")
        local cc = type(colors) == "table" and colors[alt.classToken]
        local name = cc and type(cc.colorStr) == "string" and ("|c" .. cc.colorStr .. alt.name .. "|r") or alt.name
        name = PP.ChatMains.Decorate(name, alt, main, PP.db.chatMainsFormat, colors)
        return "|cff40ff40" .. L("OPTIONS_CHAT_PREVIEW_LINE", name, L("OPTIONS_CHAT_PREVIEW_TEXT")) .. "|r"
    end, { font = "ChatFontNormal", indent = Kit.INDENT, line = false })

    local chars = Kit.Panel(body, "OPTIONS_ALTS_CHARS")
    local list, main
    refreshers[#refreshers + 1] = function() list, main = PP.AltsLive.Characters() end
    local function state()
        if not PP.AltsLive.On() then return "OPTIONS_ALTS_OFF" end
        if not list then return "OPTIONS_ALTS_WAITING" end
        return #list <= 1 and "OPTIONS_ALTS_NONE" or nil
    end
    Options._test.altsStatus = Kit.Text(chars, function() return state() and L(state()) or "" end,
        { font = "GameFontHighlight", shown = function() return state() ~= nil end })
    Kit.Text(chars, "OPTIONS_ALTS_CHARS_HINT", { shown = function() return list ~= nil end })

    local rows = {}
    Options._test.altsRows = rows
    local function text(r, font)
        local fs = r:CreateFontString(nil, "ARTWORK", font)
        fs:SetJustifyH("LEFT")
        return fs
    end
    -- Its columns: the round button, the name, the source, « Pas à moi ». Each
    -- wraps in its own width, and the row takes the taller.
    local function place(r, w)
        local buttonWidth = 0
        if r.button:IsShown() then
            buttonWidth = math.max(90, math.ceil(r.button:GetTextWidth() or 0) + 24)
            r.button:SetSize(buttonWidth, 20)
        end
        local room = w - 22 - (buttonWidth > 0 and buttonWidth + 10 or 0)
        local info = (r.info:GetText() or "") ~= ""
        local nameWidth = info and math.floor((room - 10) * 0.45) or room
        r.name:SetWidth(nameWidth)
        r.info:SetWidth(math.max(1, room - nameWidth - 10))
        local nameHeight = math.ceil(r.name:GetStringHeight() or 0)
        local infoHeight = info and math.ceil(r.info:GetStringHeight() or 0) or 0
        local h = math.max(28, math.max(nameHeight, infoHeight) + 8)
        local function put(region, x, height)
            region:ClearAllPoints()
            region:SetPoint("TOPLEFT", r, "TOPLEFT", x, -math.floor((h - height) / 2))
        end
        put(r.radio, 0, 16)
        put(r.name, 22, nameHeight)
        put(r.info, 22 + nameWidth + 10, infoHeight)
        put(r.button, w - buttonWidth, 20)
        local past = -math.floor((h - 16) / 2)
        r.radio:SetHitRectInsets(0, -(6 + nameWidth), past, past)     -- the name picks it too
        return h
    end
    local function row(i)
        if rows[i] then return rows[i] end
        local r = CreateFrame("Frame", nil, chars.frame)
        -- The name is the row's own, not the radio's label: an excluded
        -- character's radio hides, its name stays (Codex on #183; the
        -- template's label is a child of the button).
        r.radio = Kit.RadioButton(r)
        r.radio:SetSize(16, 16)
        r.radio:SetScript("OnClick", function(self)
            if self.guid then PP.AltsLive.SetMain(self.guid) end
            Options.Refresh()
        end)
        r.name, r.info = text(r, "GameFontHighlight"), text(r, "GameFontHighlightSmall")
        r.button = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        r.button:SetScript("OnClick", function(self)
            if self.excluded then PP.AltsLive.Include(self.guid) else PP.AltsLive.Exclude(self.guid) end
            Options.Refresh()
        end)
        rows[i] = r
        chars:Add(r, function(w) return place(r, w) end, { shown = function() return list ~= nil and i <= #list + 1 end })
        return r
    end
    local function source(e)
        if e.state == "self" then return L("ALTS_SRC_SELF") end
        if e.src == "via" then return L("ALTS_SRC_via", e.from or "?") end
        if e.src then return L("ALTS_SRC_" .. e.src) end
        return L("ALTS_SRC_unknown")
    end
    refreshers[#refreshers + 1] = function()
        if not list then return end
        local auto = row(1)
        auto.radio.guid = "-"
        auto.radio:SetChecked(main == "-")
        auto.name:SetText(L("OPTIONS_ALTS_AUTO"))
        auto.info:SetText("")
        auto.button:Hide()
        for i, e in ipairs(list) do
            local r = row(i + 1)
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
        end
    end
end)

-- The group board (#6): its switch first; its finer settings under it, greyed
-- out while it is off.
page("OPTIONS_GROUPS", function(f)
    local S, N = PP.Settings, PP.GroupesNotify
    local body = Kit.Page(f, "OPTIONS_GROUPS", "OPTIONS_GROUPS_SUB")

    local board = Kit.Panel(body, "OPTIONS_GROUP_HEAD")
    Kit.Check(board, { name = "groupBoard", text = "OPTIONS_GROUP_BOARD", tip = "OPTIONS_GROUP_BOARD_HINT",
        get = on("groupBoard"), set = S.SetGroupBoard })

    local boardOn = on("groupBoard")
    local alerts = Kit.Panel(body, "OPTIONS_GROUP_ALERTS")
    Kit.Check(alerts, { name = "groupChat", text = "OPTIONS_GROUP_CHAT", tip = "OPTIONS_GROUP_ALERTS_HINT",
        get = on("groupChat"), set = S.SetGroupChat, enabled = boardOn })
    Kit.Check(alerts, { name = "groupSound", text = "OPTIONS_GROUP_SOUND", tip = "OPTIONS_GROUP_ALERTS_HINT",
        get = on("groupSound"), set = S.SetGroupSound, enabled = boardOn })

    -- A group listed (#75): a chat line and a toast, opt-in; under them the
    -- combat hold and the ranks, greyed out while both are off.
    local function listedOn() return boardOn() and N.On() end
    local listed = Kit.Panel(body, "OPTIONS_GROUP_LISTED")
    Kit.Text(listed, "OPTIONS_GROUP_LISTED_HINT")
    Kit.Check(listed, { name = "groupListedChat", text = "OPTIONS_GROUP_LISTED_CHAT",
        get = N.ChatOn, set = S.SetGroupListedChat, enabled = boardOn })
    Kit.Check(listed, { name = "groupListedToast", text = "OPTIONS_GROUP_LISTED_TOAST", tip = "OPTIONS_GROUP_LISTED_TOAST_HINT",
        get = N.ToastOn, set = S.SetGroupListedToast, enabled = boardOn })
    Kit.Check(listed, { name = "groupListedCombat", text = "OPTIONS_GROUP_LISTED_COMBAT",
        get = N.CombatHold, set = S.SetGroupListedCombat, enabled = listedOn, indent = Kit.INDENT })
    -- One tick per rank, by the client's names, in two columns; the ranks read
    -- once a refresh, before the ticks that show them.
    local ranks, why
    refreshers[#refreshers + 1] = function() ranks, why = N.Ranks() end
    Kit.Text(listed, "OPTIONS_GROUP_LISTED_RANKS", { font = "GameFontHighlight", indent = Kit.INDENT })
    local specs = {}
    for i = 1, N.RANK_BOXES do
        local function rank() return ranks and ranks[i] end
        specs[i] = { text = function() return rank() and PP.Annuaire.Esc(rank().name) end,
            shown = function() return rank() ~= nil end,
            get = function() return rank() and not N.RankMuted(rank().key) end,
            set = function(v) if rank() then S.SetRankMuted(rank().key, not v) end end,
            enabled = listedOn }
    end
    local cells = Kit.Grid(listed, specs, { columns = 2, indent = Kit.INDENT, line = false })
    Options._test.rankBoxes = {}
    for i, cell in ipairs(cells) do Options._test.rankBoxes[i] = cell.box end
    Options._test.ranksNote = Kit.Text(listed, function() return L(why or "OPTIONS_GROUP_LISTED_RANKS_HINT") end,
        { indent = Kit.INDENT, line = false })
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
page("OPTIONS_CORELEAD", function(f)
    local S = PP.Settings
    local function isLead() return PP.CoreLeadGate.Mode() == "lead" end
    local function enabled() return PP.db.coreInvite ~= false and isLead() end
    local body = Kit.Page(f, "OPTIONS_CORELEAD", "OPTIONS_COREINV_SUB")

    local general = Kit.Panel(body, "OPTIONS_GENERAL")
    Kit.Check(general, { name = "coreInvite", text = "OPTIONS_COREINV_ON", tip = "OPTIONS_COREINV_HINT",
        get = on("coreInvite"), set = S.SetCoreInvite })
    Options._test.coreInviteMember = Kit.Text(general, "OPTIONS_COREINV_MEMBER", { shown = function() return not isLead() end })

    local before = Kit.Panel(body, "OPTIONS_COREINV_BEFORE", { shown = isLead })
    Kit.Text(before, "OPTIONS_COREINV_BEFORE_HINT")
    Kit.Check(before, { name = "coreInviteGuild", text = "OPTIONS_COREINV_GUILD",
        get = on("coreInviteGuild"), set = S.SetCoreInviteGuild, enabled = enabled })
    Kit.Check(before, { name = "coreInviteWhisper", text = "OPTIONS_COREINV_WHISPER",
        get = on("coreInviteWhisper"), set = S.SetCoreInviteWhisper, enabled = enabled })
    Kit.Dropdown(before, { name = "coreInviteDelay", text = "OPTIONS_COREINV_DELAY",
        choices = choices(S.CORE_INVITE_DELAYS, "OPTIONS_COREINV_DELAY_"),
        get = function() return PP.db.coreInviteDelay end, set = S.SetCoreInviteDelay, enabled = enabled })

    local alts = Kit.Panel(body, "OPTIONS_COREINV_ALTS", { shown = isLead })
    Kit.Check(alts, { name = "coreInviteSwap", text = "OPTIONS_COREINV_SWAP", tip = "OPTIONS_COREINV_SWAP_HINT",
        get = on("coreInviteSwap"), set = S.SetCoreInviteSwap, enabled = enabled })
end, function() return PP.CoreLeadGate.Available() end)

-- The raid and dungeon helpers (#194, docs/RAID-HELPERS.md section 3.4), on the
-- kit since #285: the module's switch, then a panel for each moment they serve.
-- What happens at a ready check is here again (#205); the leader's panel has its
-- own box, so its six ticks can't be read as the public report's.
page("OPTIONS_RAID", function(f)
    local S = PP.Settings
    local raidOn = on("raidHelpers")
    local body = Kit.Page(f, "OPTIONS_RAID", "OPTIONS_RAID_SUB")

    local module = Kit.Panel(body, "OPTIONS_RAID_HEAD")
    Kit.Check(module, { name = "raidHelpers", text = "OPTIONS_RAID_ON", tip = "OPTIONS_RAID_HINT",
        get = raidOn, set = S.SetRaidHelpers,
        -- The module off in a fight: the bar's secure side waits for its end
        -- (Codex on #232), said here too, where the switch was used.
        note = function()
            return PP.RaidGate.ToolsPending() and "|cffff8040" .. L("OPTIONS_RAID_PENDING") .. "|r" or ""
        end })

    local enter = Kit.Panel(body, "OPTIONS_RAID_ENTER")
    Kit.Check(enter, { name = "raidRepair", text = "OPTIONS_RAID_REPAIR", tip = "OPTIONS_RAID_REPAIR_HINT",
        get = on("raidRepair"), set = S.SetRaidRepair, enabled = raidOn })
    Kit.Dropdown(enter, { name = "raidThreshold", text = "OPTIONS_RAID_THRESHOLD", tip = "OPTIONS_RAID_REPAIR_HINT",
        choices = choices(S.RAID_REPAIR_THRESHOLDS, "OPTIONS_RAID_T"), get = function() return PP.db.raidRepairThreshold end, set = S.SetRaidRepairThreshold,
        enabled = function() return raidOn() and PP.db.raidRepair ~= false end, indent = Kit.INDENT })

    local dungeons = Kit.Panel(body, "OPTIONS_RAID_DUNGEONS")
    Kit.Check(dungeons, { name = "raidReal", text = "OPTIONS_RAID_REAL", tip = "OPTIONS_RAID_REAL_HINT",
        get = ticked("raidReal"), set = S.SetRaidReal, enabled = raidOn })

    local ready = Kit.Panel(body, "OPTIONS_RAID_CHECK")
    Kit.Check(ready, { name = "raidReadyReport", text = "OPTIONS_RAID_REPORT", tip = "OPTIONS_RAID_REPORT_HINT",
        note = "OPTIONS_RAID_REPORT_NOTE", get = ticked("raidReadyReport"), set = S.SetRaidReadyReport, enabled = raidOn })
    -- Greyed out for a class with no group buff, and why.
    local canBuff = PP.RaidGate.CanBuff
    Kit.Check(ready, { name = "raidMyBuffs", text = "OPTIONS_RAID_MYBUFFS", tip = "OPTIONS_RAID_MYBUFFS_HINT",
        note = function() return canBuff() and "" or L("OPTIONS_RAID_MYBUFFS_NONE") end,
        get = ticked("raidMyBuffs"), set = S.SetRaidMyBuffs,
        enabled = function() return raidOn() and canBuff() end })

    local lead = Kit.Panel(body, "OPTIONS_RAID_LEAD_HEAD")
    Kit.Check(lead, { name = "raidLeadPanel", text = "OPTIONS_RAID_LEAD", tip = "OPTIONS_RAID_LEAD_HINT",
        note = "OPTIONS_RAID_LEAD_NOTE", get = ticked("raidLeadPanel"), set = S.SetRaidLeadPanel, enabled = raidOn })
    -- What it shows besides the answers (#282).
    Kit.Text(lead, "OPTIONS_RAID_LEAD_SHOWS", { indent = Kit.INDENT })
    local shows = {}
    for i, s in ipairs(S.RAID_LEAD_SHOWS) do
        shows[i] = { name = s.setting, text = s.name, get = on(s.setting),
            set = function(v) S.SetRaidLeadShow(s.setting, v) end,
            enabled = function() return raidOn() and PP.db.raidLeadPanel == true end }
    end
    Kit.Grid(lead, shows, { columns = 3, indent = Kit.INDENT, line = false })

    Kit.Text(body, "OPTIONS_RAID_ELSEWHERE")
end)

-- The raid tools bar (#206), its own page since #233: its switch first (under
-- the module's), where it shows (#229), its sections, the lock and the
-- pull's seconds; beside them its layout, Apotheca's four settings.
-- Why it and the preparation are greyed out while the module is off (#291).
local function raidOff()
    return PP.RaidGate.Enabled() and "" or "|cffff8040" .. L("OPTIONS_MODULE_RAID_OFF") .. "|r\n"
end
page("OPTIONS_RAID_TOOLS", function(f, p)
    local head = title(p)
    local tools = check(f, head, -4, -16, "raidTools", "OPTIONS_RAID_TOOLS_ON",
        function() return PP.db.raidTools == true end, PP.Settings.SetRaidTools, on("raidHelpers"))
    local toolsHint = hint(f, tools, "OPTIONS_RAID_TOOLS_HINT")
    -- Turned off in a fight: what still answers until its end (Codex on #232).
    refreshers[#refreshers + 1] = function()
        local text = raidOff() .. L("OPTIONS_RAID_TOOLS_HINT")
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
        switchHint:SetText(raidOff() .. L("OPTIONS_CONSO_HINT", API.PlayerFullName() or "?"))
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
            local rb, fs = Kit.RadioButton(t)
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

-- The guild crafters (#8): their switch, then under it Masquer hors ligne,
-- the recipes' description and Requiert line (#112), and answering the
-- guild's "!pp craft" (#90). Then the item names (#151), off by default.
page("OPTIONS_CRAFTERS_ITEMS", function(f)
    local S = PP.Settings
    local body = Kit.Page(f, "OPTIONS_CRAFTERS_ITEMS", "OPTIONS_CRAFTERS_ITEMS_SUB")
    local craftersOn = on("crafters")

    local crafters = Kit.Panel(body, "OPTIONS_CRAFTERS")
    Kit.Check(crafters, { name = "crafters", text = "OPTIONS_CRAFTERS_ON", tip = "OPTIONS_CRAFTERS_HINT",
        get = craftersOn, set = S.SetCrafters })
    Kit.Check(crafters, { name = "craftersHideOffline", text = "OPTIONS_CRAFTERS_HIDE_OFFLINE",
        tip = "OPTIONS_CRAFTERS_HIDE_OFFLINE_HINT", get = ticked("craftersHideOffline"), set = S.SetCraftersHideOffline,
        enabled = craftersOn, indent = Kit.INDENT })
    Kit.Check(crafters, { name = "craftersNeeds", text = "OPTIONS_CRAFTERS_NEEDS", tip = "OPTIONS_CRAFTERS_NEEDS_HINT",
        get = on("craftersNeeds"), set = S.SetCraftersNeeds, enabled = craftersOn, indent = Kit.INDENT })
    Kit.Check(crafters, { name = "craftersAnswer", text = "OPTIONS_CRAFTERS_ANSWER", tip = "OPTIONS_CRAFTERS_ANSWER_HINT",
        get = on("craftersAnswer"), set = S.SetCraftersAnswer, enabled = craftersOn, indent = Kit.INDENT })

    local names = Kit.Panel(body, "OPTIONS_ITEMNAMES")
    Kit.Check(names, { name = "itemNames", text = "OPTIONS_ITEMNAMES_ON", tip = "OPTIONS_ITEMNAMES_HINT",
        get = ticked("itemNames"), set = S.SetItemNames })
end)

-- The banks (#189, docs/CORE-BANK.md section 8): the switch, with who sees the
-- records and the guild bank's rank rule (section 3); a core lead's bank guild
-- (section 4: filled with the current one, Enter or Enregistrer saves, emptied
-- is « aucune », Nom par défaut puts the core's name back), or a line saying
-- only a lead chooses; the bank alts' consents, one box each.
Options.BANK_CONSENT_ROWS = 8
page("OPTIONS_BANK", function(f)
    local Rec, Bank = PP.BankRecord, PP.Bank
    local body = Kit.Page(f, "OPTIONS_BANK", "OPTIONS_BANK_SUB")

    local records = Kit.Panel(body, "OPTIONS_BANK_RECORDS")
    Kit.Check(records, { name = "bank", text = "OPTIONS_BANK_ON", tip = "OPTIONS_BANK_HINT", note = "OPTIONS_BANK_NOTE",
        get = on("bank"), set = PP.Settings.SetBank })
    Kit.Text(records, "OPTIONS_BANK_RIGHTS")

    -- `team`: the core whose field is shown. `draft`: what the player is typing,
    -- { team, text }. It belongs to the core it was typed for (#285): dropped
    -- once a complete roster says they don't lead it, kept while the roster is
    -- only incomplete, when the field stays and nothing can be saved.
    local lead = Kit.Panel(body, "OPTIONS_BANK_LEAD_HEAD")
    local team, draft, err, list
    local loaded           -- the core whose name is in the field
    local box = CreateFrame("EditBox", nil, lead.frame, "InputBoxTemplate")
    local function waiting() return PP.Roster.Home() and PP.Roster.CompleteRows() == nil end
    refreshers[#refreshers + 1] = function()
        local onNow = Rec.On()
        team = onNow and Rec.LeadTeam() or nil
        if draft and draft.team ~= team then
            if onNow and waiting() then
                team = draft.team
            else
                draft = nil
                box:ClearFocus()
            end
        end
        list = Rec.Consents()
        if not team then return end
        -- Another core's name never stays in the field, the cursor in it or not (Codex on #290).
        if loaded ~= team then box:ClearFocus() end
        loaded = team
        if draft then
            if box:GetText() ~= draft.text then box:SetText(draft.text) end
        elseif not box:HasFocus() then
            local ch, t = Rec.Choice(team), Rec.Team(team)
            local name = Bank.DEFAULT_GUILD[team]
            if ch then name = ch.name or "" elseif t then name = t.name or "" end
            box:SetText(name)
        end
    end
    local function leads() return team ~= nil end

    Options._test.bankLead = Kit.Text(lead, function()
        if team then return L("OPTIONS_BANK_LEAD", L("TEAM_" .. team)) end
        return L(Rec.On() and "OPTIONS_BANK_LEAD_NONE" or "OPTIONS_BANK_OFF")
    end, { font = "GameFontHighlight" })
    box:SetSize(220, 20)
    box:SetAutoFocus(false)
    box:SetMaxLetters(Bank.NAME_MAX)
    local function submit(text)
        local core = draft and draft.team or team
        -- A read is queued: the rows held may still call a demoted lead one (Codex on #290).
        if waiting() or PP.Roster.Pending() then
            err = "wait"
            draft = { team = core, text = text }          -- kept, to save once it's read
        else
            local ok, why = Rec.SetChoice(core, text)
            err = not ok and why or nil
            draft = nil
            box:ClearFocus()
        end
        Options.Refresh()
        err = nil                            -- a refusal, until the next refresh
    end
    box:SetScript("OnTextChanged", function(self, typed)
        if typed and team then draft = { team = team, text = self:GetText() } end
    end)
    box:SetScript("OnEnterPressed", function(self) submit(self:GetText()) end)
    box:SetScript("OnEscapePressed", function(self) draft = nil; self:ClearFocus(); Options.Refresh() end)
    box:SetScript("OnHide", function() draft = nil end)
    Kit.Buttons(lead, {
        { name = "bankSave", text = "OPTIONS_BANK_SAVE", click = function() submit(box:GetText()) end },
        { name = "bankDefault", text = "OPTIONS_BANK_DEFAULT", click = function()
            if team then submit(Bank.DEFAULT_GUILD[team]) end
        end },
    }, { before = box, pad = 6, shown = leads, line = false })
    Options._test.bankBox = box
    local status
    status = Kit.Text(lead, function()
        if not team then return "" end
        if err then return L("BANK_ERR_" .. err) end
        local t = Rec.Team(team)
        if not t then return "" end
        if t.refused then return L("OPTIONS_BANK_REFUSED_" .. t.refused, t.name) end
        if t.name == false then return L("OPTIONS_BANK_CURRENT", L("BANK_NONE")) end
        return L("OPTIONS_BANK_CURRENT", t.by and t.name or L("BANK_DEFAULT", t.name))
    end, { line = false, shown = function() return (status:GetText() or "") ~= "" end })
    Options._test.bankStatus = status
    Kit.Text(lead, "OPTIONS_BANK_LEAD_HINT", { shown = leads })

    local consents = Kit.Panel(body, "OPTIONS_BANK_CONSENTS")
    Kit.Text(consents, "OPTIONS_BANK_CONSENTS_NONE", { shown = function() return #list == 0 end })
    local rows = {}
    for i = 1, Options.BANK_CONSENT_ROWS do
        rows[i] = Kit.Check(consents, { tip = "OPTIONS_BANK_CONSENTS_HINT", enabled = Rec.On,
            text = function()
                local e = list[i]
                return e and L("OPTIONS_BANK_CONSENT_ROW", e.guild, L("TEAM_" .. e.team)) or ""
            end,
            get = function() return list[i] ~= nil and list[i].allowed end,
            set = function(v) if list[i] then Rec.SetConsent(list[i].guild, list[i].team, v) end end,
            shown = function() return list[i] ~= nil end })
    end
    Options._test.bankConsents = rows
end)

local function buildAll()
    for _, p in ipairs(PAGES) do p.build(p.frame, p) end
    Options.ready = true
end

for _, p in ipairs(PAGES) do
    p.frame:SetScript("OnShow", function()
        if not Options.built then
            Options.built = true
            buildAll()
        end
        Options.Refresh()
        -- Again once the canvas has its size: not yet on its first show (measured
        -- by Buffy). By then the player may have left the page.
        if p.frame.Relayout then C_Timer.After(0, function() Options.Relayout(p) end) end
    end)
    p.frame:SetScript("OnSizeChanged", function() Options.Relayout(p) end)
end

function Options.Refresh()
    if not Options.built then return end
    for _, refresh in ipairs(refreshers) do refresh() end
    for _, p in ipairs(PAGES) do Options.Relayout(p) end
end

-- Places a kit page's rows again, while the player sees it (a page can stay
-- shown inside a closed Settings window) and once every page is built: a
-- texture can resize a canvas halfway through (measured by Buffy).
function Options.Relayout(p)
    if Options.ready and p.frame.Relayout and p.frame:IsVisible() then p.frame.Relayout() end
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
            p.frame.name = L(p.key)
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
Kit.controls = Options._test
