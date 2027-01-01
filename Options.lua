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
-- Invitations de raid, Raid et donjons, Préparation au combat, Barre
-- d'outils de raid, Artisans et objets, Banques. A new module adds its panel to one, or a
-- page to PAGES. Every control of every page is built on the first show of any
-- of them. The list's names are read in the language at login: a category's
-- name is Blizzard's field, never written after registration, so a language
-- change renames them at the next /reload (the pages' own texts change at
-- once).
-- Their widgets are OptionsKit.lua's, which places every row from its measured
-- height: a page here says only what it holds.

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
    -- "!pp info" (#168): its own switch, apart from the crafters'.
    Kit.Check(versions, { name = "infoAnswer", text = "OPTIONS_INFO_ANSWER", tip = "OPTIONS_INFO_ANSWER_HINT",
        get = on("infoAnswer"), set = S.SetInfoAnswer })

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
    Kit.Check(directory, { name = "overview", text = "OPTIONS_OVERVIEW", tip = "OPTIONS_OVERVIEW_HINT",
        get = on("overview"), set = S.SetOverview })
    Kit.Check(directory, { name = "openOnDirectory", text = "OPTIONS_OPEN_DIRECTORY", tip = "OPTIONS_OPEN_DIRECTORY_HINT",
        get = ticked("openOnDirectory"), set = S.SetOpenOnDirectory })

    local armory = Kit.Panel(body, "OPTIONS_ARMORY_HEAD")
    Kit.Check(armory, { name = "armory", text = "OPTIONS_ARMORY", tip = "OPTIONS_ARMORY_HINT",
        get = on("armory"), set = S.SetArmory })
    Kit.Check(armory, { name = "armorySheet", text = "OPTIONS_ARMORY_SHEET", tip = "OPTIONS_ARMORY_SHEET_HINT",
        get = on("armorySheet"), set = S.SetArmorySheet, enabled = on("armory"), indent = Kit.INDENT })
    Kit.Check(armory, { name = "progress", text = "OPTIONS_PROGRESS", tip = "OPTIONS_PROGRESS_HINT",
        get = on("progress"), set = S.SetProgress, enabled = on("armory"), indent = Kit.INDENT })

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

    -- Quick Join (#171): the game's own finder, apart from the guild's board.
    local join = Kit.Panel(body, "QUICKJOIN_TITLE")
    Kit.Check(join, { name = "quickJoin", text = "OPTIONS_QUICKJOIN", tip = "OPTIONS_QUICKJOIN_HINT",
        get = on("quickJoin"), set = S.SetQuickJoin })
    Kit.Check(join, { name = "quickJoinToast", text = "OPTIONS_QUICKJOIN_TOAST", tip = "OPTIONS_QUICKJOIN_TOAST_HINT",
        get = function() return PP.db.quickJoinToast == true end, set = S.SetQuickJoinToast, enabled = on("quickJoin") })
    Kit.Check(join, { name = "quickJoinSound", text = "OPTIONS_QUICKJOIN_SOUND",
        get = on("quickJoinSound"), set = S.SetQuickJoinSound, enabled = PP.QuickJoinLive.ToastOn, indent = Kit.INDENT })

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
-- boxes follow while the player sees a page (one can stay shown inside a closed
-- Settings window: Relayout). Any page reads everything again on its show.
function Options.RefreshShown()
    if not Options.built then return end
    for _, p in ipairs(PAGES) do
        if p.frame:IsVisible() then return Options.Refresh() end
    end
end
PP.Roster.OnChange(Options.RefreshShown)
PP.AltsLive.OnChange(Options.RefreshShown)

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

    local boss = Kit.Panel(body, "OPTIONS_RAID_BOSS")
    Kit.Check(boss, { name = "raidLoot", text = "OPTIONS_RAID_LOOT", tip = "OPTIONS_RAID_LOOT_HINT",
        note = "OPTIONS_RAID_LOOT_NOTE", get = on("raidLoot"), set = S.SetRaidLoot, enabled = raidOn })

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

-- Why the preparation and the bar are greyed out while the module is off (#291).
local function raidOff()
    return PP.RaidGate.Enabled() and "" or "|cffff8040" .. L("OPTIONS_MODULE_RAID_OFF") .. "|r\n"
end

-- The player's own consumables at the ready check (#197, docs/RAID-HELPERS.md
-- 10.6): the switch, the dungeons; the equipment's checks (10.9); then a panel
-- for each spec's list, the active one's first, one tick a need, its extras
-- under their own heading. All of it is the logged-in character's.
Options.CONSO_TIP = 10          -- the items a line's tooltip names
page("OPTIONS_CONSO", function(f)
    local S, Own, C = PP.Settings, PP.ConsumablesOwn, PP.Consumables
    local body = Kit.Page(f, "OPTIONS_CONSO", "OPTIONS_CONSO_SUB")
    local raidOn = on("raidHelpers")
    local function live() return Own.Demo() ~= nil or (raidOn() and Own.On()) end

    local check = Kit.Panel(body, "OPTIONS_RAID_CHECK")
    Kit.Check(check, { name = "raidConsumables", text = "OPTIONS_CONSO_ON", tip = "OPTIONS_CONSO_HINT",
        note = function() return raidOff() .. L("OPTIONS_CONSO_WHOSE", API.PlayerFullName() or "?") end,
        get = Own.On, set = S.SetRaidConsumables, enabled = raidOn })
    Kit.Check(check, { name = "raidConsumablesDungeon", text = "OPTIONS_CONSO_DUNGEON", get = Own.Dungeon,
        set = S.SetRaidConsumablesDungeon, enabled = function() return raidOn() and Own.On() end, indent = Kit.INDENT })

    -- Right above what it covers: the two switches still save during the demo.
    Options._test.consoDemo = Kit.Text(body, function() return "|cffffd100" .. L("OPTIONS_CONSO_DEMO") .. "|r" end,
        { shown = function() return Own.Demo() ~= nil end })
    local gear = Kit.Panel(body, "OPTIONS_CONSO_GEAR")
    for _, c in ipairs(Own.CHECKS) do
        Kit.Check(gear, { name = "consoCheck_" .. c.key, text = "OPTIONS_CONSO_CHECK_" .. c.key,
            get = function() return Own.Check(c.key) end, set = function(v) S.SetRaidConsumablesCheck(c.key, v) end, enabled = live })
    end
    Kit.Text(body, function() return L("OPTIONS_CONSO_SOURCE", PP.ConsumablesData.READ) end)

    local function itemText(id)
        local name, _, quality = Own.Item(id)
        if not name then return L("CONSO_ITEM_LOADING") end
        local ok, r, g, b = pcall(C_Item.GetItemQualityColor, quality or 1)
        if ok and type(r) == "number" and type(b) == "number" then
            return ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, name)
        end
        return name
    end
    local function lineTip(owner, line)
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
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

    -- A list's lines, the extras apart: they start at the first one not ticked
    -- by default. The panels hold as many rows as the longest list.
    local function split(list)
        local main, extras = {}, {}
        for _, line in ipairs(C.Lines(list)) do
            local to = (#extras > 0 or not line.on) and extras or main
            to[#to + 1] = line
        end
        return main, extras
    end
    local mainRows, extraRows = 0, 0
    local function longest(list)
        local main, extras = split(list)
        mainRows, extraRows = math.max(mainRows, #main), math.max(extraRows, #extras)
    end
    longest(nil)
    for list in pairs(PP.ConsumablesData.LISTS) do longest(list) end

    -- One panel or two (Own.Sections): the active spec, and the second one's.
    local sections, level = {}, nil
    refreshers[#refreshers + 1] = function()
        local ok, l = pcall(UnitLevel, "player")
        level = ok and not API.IsSecret(l) and not Own.Demo() and l or nil
        sections = Own.Sections()
        for _, s in ipairs(sections) do
            s.main, s.extras = {}, {}
            if not s.empty then s.main, s.extras = split(s.list) end
        end
    end
    local panels = {}
    Options._test.conso = panels
    for i = 1, 2 do
        local function here() return sections[i] ~= nil end
        local spec = Kit.Panel(body, function()
            local s = sections[i]
            if not s then return "" end
            local name = s.name or L(s.active and "CONSO_SPEC_NONE" or "CONSO_SPEC_SECOND")
            local which = #s.groups == 2 and "CONSO_SPEC_BOTH" or s.active and s.list and "CONSO_SPEC_ACTIVE"
            return which and name .. " |cff40d040(" .. L(which) .. ")|r" or name
        end, { shown = here, icon = function() return here() and sections[i].icon or nil end,
            button = { text = "OPTIONS_CONSO_RESET", click = function() S.ResetRaidConsumables(sections[i].list) end,
                shown = function() return here() and not sections[i].empty and Own.Changed(sections[i].list) end } })
        local out = { title = spec.title, reset = spec.button, tanks = {}, rows = {} }
        panels[i] = out
        out.why = Kit.Text(spec, function() return here() and sections[i].why and L("CONSO_WHY_" .. sections[i].why) or "" end,
            { shown = function() return here() and sections[i].why ~= nil end })
        -- Feral's two guides (10.2): « Farouche : Dégâts / Tank », for each spec
        -- group on the tree.
        for n = 1, 2 do
            local function group()
                local s = sections[i]
                return s and (s.list == "DRUID.feral" or s.list == "DRUID.feraltank") and s.groups[n] or nil
            end
            out.tanks[n] = Kit.Dropdown(spec, {
                text = function()
                    if not group() then return "" end
                    return #sections[i].groups == 2 and L("CONSO_FERAL_GROUP", group()) or L("CONSO_FERAL")
                end,
                choices = { { false, "CONSO_FERAL_DPS" }, { true, "CONSO_FERAL_TANK" } },
                get = function() return group() ~= nil and Own.FeralTank(group()) end,
                set = function(tank) if group() then S.SetRaidConsumablesFeralTank(group(), tank) end end,
                enabled = live, shown = function() return group() ~= nil end })
        end
        local function row(kind, n)
            local function line() return here() and sections[i][kind][n] or nil end
            out.rows[#out.rows + 1] = Kit.Check(spec, {
                text = function()
                    local l = line()
                    if not l then return "" end
                    return "|cffffd100" .. Own.NeedName(l.key) .. "|r  " .. itemText(C.Best(l, level))
                        .. (#l.items > 1 and " |cff808080" .. L("OPTIONS_CONSO_OR") .. "|r" or "")
                end,
                icon = function() return line() and select(2, Own.Item(C.Best(line(), level))) or 134400 end,
                hover = function(owner) if line() then lineTip(owner, line()) end end,
                get = function() return line() ~= nil and Own.Ticked(sections[i].list, line()) end,
                set = function(v) S.SetRaidConsumablesTick(sections[i].list, line().key, v) end,
                enabled = live, shown = function() return line() ~= nil end })
        end
        for n = 1, mainRows do row("main", n) end
        out.extras = Kit.Text(spec, "OPTIONS_CONSO_EXTRAS", { font = "GameFontNormalSmall",
            shown = function() return here() and #sections[i].extras > 0 end })
        for n = 1, extraRows do row("extras", n) end
    end
    Own.OnItems(function() if f:IsVisible() then Options.Refresh() end end)
end)

-- The raid tools bar (#206), its own page since #233: its switch first (under
-- the module's) and where it shows (#229); then its buttons on the left, and
-- on the right its layout (Apotheca's four settings, and the lock) and the
-- pings (#234, #236, #240), one under the other on a narrow page.
page("OPTIONS_RAID_TOOLS", function(f)
    local S = PP.Settings
    local body = Kit.Page(f, "OPTIONS_RAID_TOOLS", "OPTIONS_RAID_TOOLS_SUB")
    local function toolsOn() return PP.db.raidHelpers ~= false and PP.db.raidTools == true end
    local function with(key) return function() return toolsOn() and PP.db[key] == true end end

    local bar = Kit.Panel(body, "OPTIONS_RAID_TOOLS")
    Kit.Check(bar, { name = "raidTools", text = "OPTIONS_RAID_TOOLS_ON", tip = "OPTIONS_RAID_TOOLS_HINT",
        get = ticked("raidTools"), set = S.SetRaidTools, enabled = on("raidHelpers"),
        -- Turned off in a fight: what still answers until its end (Codex on #232).
        note = function()
            local pending = PP.RaidGate.ToolsPending() and "\n|cffff8040" .. L("OPTIONS_RAID_TOOLS_PENDING") .. "|r" or ""
            return raidOff() .. L("OPTIONS_RAID_TOOLS_NOTE") .. pending
        end })
    Kit.Text(bar, "OPTIONS_RAID_TOOLS_WHERE", { indent = Kit.INDENT })
    Kit.Grid(bar, {
        { name = "raidToolsRaid", text = "OPTIONS_RAID_TOOLS_IN_RAID", get = ticked("raidToolsRaid"), set = S.SetRaidToolsRaid, enabled = toolsOn },
        { name = "raidToolsDungeon", text = "OPTIONS_RAID_TOOLS_IN_DUNGEON", get = ticked("raidToolsDungeon"), set = S.SetRaidToolsDungeon, enabled = toolsOn },
        { name = "raidToolsWorld", text = "OPTIONS_RAID_TOOLS_IN_WORLD", get = ticked("raidToolsWorld"), set = S.SetRaidToolsWorld, enabled = toolsOn },
    }, { columns = 3, indent = Kit.INDENT, line = false })

    local left, right = Kit.Split(body, 600)
    local buttons = Kit.Panel(left, "OPTIONS_RAID_TOOLS_BUTTONS")
    Kit.Check(buttons, { name = "raidToolsMarks", text = "OPTIONS_RAID_TOOLS_MARKS", get = on("raidToolsMarks"),
        set = S.SetRaidToolsMarks, enabled = toolsOn })
    Kit.Check(buttons, { name = "raidToolsGround", text = "OPTIONS_RAID_TOOLS_GROUND", get = on("raidToolsGround"),
        set = S.SetRaidToolsGround, enabled = function() return toolsOn() and PP.db.raidToolsMarks ~= false end, indent = Kit.INDENT })
    Kit.Check(buttons, { name = "raidToolsPull", text = "OPTIONS_RAID_TOOLS_PULL", get = on("raidToolsPull"),
        set = S.SetRaidToolsPull, enabled = toolsOn })
    Kit.Dropdown(buttons, { name = "raidToolsSeconds", text = "OPTIONS_RAID_TOOLS_SECONDS", width = 130,
        choices = choices(S.RAID_TOOLS_SECONDS, "OPTIONS_RAID_TOOLS_S"), get = function() return PP.db.raidToolsPullSeconds end,
        set = S.SetRaidToolsPullSeconds, enabled = function() return toolsOn() and PP.db.raidToolsPull ~= false end, indent = Kit.INDENT })
    Kit.Check(buttons, { name = "raidToolsKeybinds", text = "OPTIONS_RAID_TOOLS_KEYBINDS", get = on("raidToolsKeybinds"),
        set = S.SetRaidToolsKeybinds, enabled = toolsOn })

    local layout = Kit.Panel(right, "OPTIONS_RAID_TOOLS_LAYOUT")
    Kit.Dropdown(layout, { name = "raidToolsOrientation", text = "OPTIONS_RAID_TOOLS_ORIENTATION", width = 130,
        choices = { { "HORIZONTAL", "OPTIONS_RAID_TOOLS_HORIZONTAL" }, { "VERTICAL", "OPTIONS_RAID_TOOLS_VERTICAL" } },
        get = function() return PP.db.raidToolsOrientation end, set = S.SetRaidToolsOrientation, enabled = toolsOn })
    local function size(key, text, range, set, format)
        Kit.Slider(layout, { name = key, text = text, range = range, format = format,
            get = function() return S.RaidToolsValue(key) end, set = set, enabled = toolsOn })
    end
    size("raidToolsRows", "OPTIONS_RAID_TOOLS_ROWS", S.RAID_TOOLS_ROWS, S.SetRaidToolsRows)
    size("raidToolsIconSize", "OPTIONS_RAID_TOOLS_ICON_SIZE", S.RAID_TOOLS_ICON_SIZE, S.SetRaidToolsIconSize,
        function(v) return L("OPTIONS_RAID_TOOLS_PX", v) end)
    size("raidToolsIconPadding", "OPTIONS_RAID_TOOLS_PADDING", S.RAID_TOOLS_PADDING, S.SetRaidToolsIconPadding)
    Kit.Check(layout, { name = "raidToolsLock", text = "OPTIONS_RAID_TOOLS_LOCK", get = ticked("raidToolsLock"),
        set = S.SetRaidToolsLock, enabled = toolsOn })

    -- The modifier that pings the target, the swap, then that click with no target.
    local pings = Kit.Panel(right, "OPTIONS_RAID_TOOLS_SIGNALS")
    local pingsOn = with("raidToolsPings")
    Kit.Check(pings, { name = "raidToolsPings", text = "OPTIONS_RAID_TOOLS_PINGS", get = ticked("raidToolsPings"),
        set = S.SetRaidToolsPings, enabled = toolsOn })
    Kit.Dropdown(pings, { name = "raidToolsPingModifier", text = "OPTIONS_RAID_TOOLS_PING_MODIFIER", width = 130,
        choices = { { "SHIFT", "RAID_TOOLS_CLICK_SHIFT" }, { "CTRL", "RAID_TOOLS_CLICK_CTRL" }, { "ALT", "RAID_TOOLS_CLICK_ALT" } },
        get = S.RaidToolsPingModifier, set = S.SetRaidToolsPingModifier, enabled = pingsOn, indent = Kit.INDENT })
    Kit.Check(pings, { name = "raidToolsPingInvert", text = "OPTIONS_RAID_TOOLS_PING_INVERT", get = ticked("raidToolsPingInvert"),
        set = S.SetRaidToolsPingInvert, enabled = pingsOn, indent = Kit.INDENT })
    Kit.Dropdown(pings, { name = "raidToolsPingNoTarget", text = "OPTIONS_RAID_TOOLS_PING_NO_TARGET", width = 200,
        choices = { { "CLICK", "OPTIONS_RAID_TOOLS_PING_CLICK" }, { "SELF", "OPTIONS_RAID_TOOLS_PING_SELF" }, { "NONE", "OPTIONS_RAID_TOOLS_PING_NONE" } },
        get = S.RaidToolsPingNoTarget, set = S.SetRaidToolsPingNoTarget, enabled = pingsOn, indent = Kit.INDENT })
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
    for _, p in ipairs(PAGES) do p.build(p.frame) end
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

Options._test = { panel = panel, refreshers = refreshers, pages = PAGES }
Kit.controls = Options._test
