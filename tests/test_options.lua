-- The settings pages' kit (OptionsKit.lua, #285, docs/OPTIONS.md section 6), on
-- the pages that use it: where everything lands, measured on the widgets and not
-- on the kit's own sums, one click target per tick, the tooltips, the languages,
-- and a dropdown's menu, never rebuilt under the player's choice.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")
ParsePartoutDB = nil
WoW.class = "PRIEST"
local PP = loadAddon({ plugins = true })
local Kit, S, T = PP.OptionsKit, PP.Settings, PP.Options._test
local pages = {}
for _, p in ipairs(T.pages) do pages[p.key or "main"] = p end
local raid = pages.OPTIONS_RAID.frame

local function click(w) w:SetChecked(not w:GetChecked()); w:GetScript("OnClick")(w) end
local function frames() WoW.advance(0) end

-- The longest each page gets: a lead, ten ranks, GuildSpy; every visible text kept.
local texts, addText = {}, Kit.Text
Kit.Text = function(...) local fs = addText(...); texts[#texts + 1] = fs; return fs end
local mode, ranks, why = "lead", {}, nil
PP.CoreLeadGate.Mode = function() return mode end
PP.GroupesNotify.Ranks = function() return ranks, why end
-- Two feral lists, both changed: the most a character's own consumables show.
local Own, C = PP.ConsumablesOwn, PP.Consumables
local specs = { { list = "DRUID.feral", name = "Combat farouche", icon = 1, groups = { 1 }, active = true },
    { list = "DRUID.feraltank", name = "Combat farouche", icon = 1, groups = { 2 } } }
local changed, demo = true, "DRUID.feral"
Own.Sections = function() return specs end
Own.Changed = function() return changed end
Own.Demo = function() return demo end
local itemCame
Own.OnItems = function(fn) itemCame = fn end
local consoTicks = 2 + #Own.CHECKS + #C.Lines("DRUID.feral") + #C.Lines("DRUID.feraltank")
for i = 1, 10 do ranks[i] = { name = "Rang inventé " .. ("x"):rep(i), key = "rang" .. i } end
WoW.loadedAddOns.GuildSpy = true
-- The player's characters: this one, a guildmate's name as long as they come,
-- one excluded; a core lead with two bank guilds.
local LONG = "Personnageinventé Aunomdefamilletrèslong"
local mine = { { guid = "g1", name = "Aline Dubois", state = "self" },
    { guid = "g2", name = LONG, state = "confirmed", src = "via", from = LONG },
    { guid = "g3", name = "Dora Faure", state = "excluded", src = "bnet" } }
local mainOf = "-"
PP.AltsLive.Characters = function() return mine, mainOf end
local Rec = PP.BankRecord
local ledCore, home, complete, saves = "orange", true, true, {}
local pending = false
PP.Roster.Pending = function() return pending end
Rec.LeadTeam = function() return complete and ledCore or nil end
PP.Roster.Home = function() return home end
PP.Roster.CompleteRows = function() return complete and {} or nil end
Rec.Team = function(t) return t == "orange" and { name = "Banque Agrume", by = "g1" } or nil end
Rec.Choice = function() return nil end
Rec.SetChoice = function(t, text)
    if t ~= Rec.LeadTeam() then return false, "notlead" end
    saves[#saves + 1] = t .. "=" .. text
    return true
end
local consents = { { guild = "Banque Agrume", team = "orange", allowed = true }, { guild = LONG:sub(1, 24), team = "bleu", allowed = false } }
Rec.Consents = function() return consents end

raid._width, raid._height = 690, 560
raid:Show()
frames()
eq(raid.title:GetText(), "Parse Partout – Raid et donjons", "the page's title")
check((raid.sub:GetText() or "") ~= "", "  and its sentence")

-- ===================== Where everything lands =====================
-- A widget's rectangle in its page's body, from its own anchor and size.
local content = raid.content
local function rect(w)
    if w == content then return 0, 0, w:GetWidth(), w:GetHeight() end
    local point, rel, relPoint, dx, dy = w:GetPoint()
    local x, y, rw, rh = rect(rel)
    local ww, wh = w:GetWidth() or 0, w:GetHeight() or 0
    if w._type == "FontString" then wh = w:GetStringHeight() end
    if relPoint == "RIGHT" then x, y = x + rw, y + rh / 2 elseif relPoint == "LEFT" then y = y + rh / 2
    else eq(relPoint, "TOPLEFT", "a known anchor") end
    if point == "RIGHT" then x, y = x - ww, y - wh / 2 elseif point == "LEFT" then y = y - wh / 2 end
    return x + dx, y - dy, ww, wh
end
local function hit(box)
    local x, y, w, h = rect(box)
    local i = box._insets
    return x + i[1], y + i[3], w - i[1] - i[2], h - i[3] - i[4]
end
local function inside(x, y, w, h, X, Y, W, H)
    return x >= X - 0.5 and y >= Y - 0.5 and x + w <= X + W + 0.5 and y + h <= Y + H + 0.5
end
local function apart(a, b)
    return a[1] + a[3] <= b[1] + 0.5 or b[1] + b[3] <= a[1] + 0.5 or a[2] + a[4] <= b[2] + 0.5 or b[2] + b[4] <= a[2] + 0.5
end
-- The kit's controls on a page the player would see: ticks, dropdowns, buttons,
-- and the texts between them.
local function on(w, frame)
    if type(w) ~= "table" or not w._type or not w:IsVisible() then return false end
    while w and w ~= frame do w = w:GetParent() end
    return w ~= nil
end
local function controls(frame)
    local out, had = { CheckButton = {}, DropdownButton = {}, Button = {}, FontString = {}, EditBox = {}, Slider = {} }, {}
    local function add(w)
        if had[w] or not on(w, frame) then return end
        had[w] = true
        local kind = w._menu and "DropdownButton" or w._type      -- the stub makes both a Button
        if out[kind] then table.insert(out[kind], w) end
    end
    for _, w in pairs(T) do add(w) end
    for _, list in ipairs({ T.rankBoxes, T.bankConsents }) do for _, w in ipairs(list) do add(w) end end
    for _, r in ipairs(T.altsRows) do
        r.radio._insets = r.radio._insets or { 0, 0, 0, 0 }
        for _, w in ipairs({ r.radio, r.info, r.button }) do add(w) end
    end
    add(T.bankBox)
    for _, p in ipairs(T.conso) do
        for _, w in ipairs(p.rows) do add(w) end
        for _, w in ipairs(p.tanks) do add(w) end
        add(p.reset)
        add(p.title)
    end
    for _, name in ipairs({ "raidToolsRows", "raidToolsIconSize", "raidToolsIconPadding" }) do
        if on(T[name], frame) then out.Slider[#out.Slider + 1] = T[name] end
    end
    for _, fs in ipairs(texts) do if (fs:GetText() or "") ~= "" then add(fs) end end
    return out
end
raid:Hide()
-- What each page shows, so that none is measured half empty.
local PAGES = { main = { 8, 3, 2 }, OPTIONS_GUILD = { 10, 0, 0 }, OPTIONS_GROUPS = { 19, 0, 0 }, OPTIONS_CORELEAD = { 4, 1, 0 },
    OPTIONS_RAID = { 13, 1, 0 }, OPTIONS_CRAFTERS_ITEMS = { 5, 0, 0 },
    OPTIONS_ALTS_CHAT = { 6, 2, 2 }, OPTIONS_BANK = { 3, 0, 2 },
    OPTIONS_CONSO = { consoTicks, 2, 2 }, OPTIONS_RAID_TOOLS = { 11, 4, 0 } }
for key, p in pairs(pages) do
    check(p.frame.body ~= nil and PAGES[key] ~= nil, key .. ": on the kit, and measured below (#285)")
end
for key, counts in pairs(PAGES) do
    local frame = pages[key].frame
    content = frame.content
    frame._width, frame._height = 690, 560
    frame:Show()
    for _, lang in ipairs({ "fr", "en" }) do
        S.SetLanguage(lang)
        for _, width in ipairs({ 690, 560, 380 }) do
            frame._width = width
            frame:GetScript("OnSizeChanged")(frame)
            local at = key .. " " .. lang .. " " .. width .. ": "
            local W, H = content:GetWidth(), content:GetHeight()
            eq(W, width - 52, at .. "the body takes the page's width")
            local seen = controls(frame)
            eq(#seen.CheckButton .. " " .. #seen.DropdownButton .. " " .. #seen.Button, table.concat(counts, " "),
                at .. "its ticks, dropdowns and buttons")
            local areas, own = {}, true
            for _, box in ipairs(seen.CheckButton) do
                local a = { hit(box) }
                areas[#areas + 1] = a
                for _, fs in ipairs({ box.label or box:GetParent().name, box.note }) do
                    if (fs:GetText() or "") ~= "" then
                        local x, y, w, h = rect(fs)
                        own = own and h > 0 and inside(x, y, w, h, a[1], a[2], a[3], a[4])
                    end
                end
            end
            for _, dd in ipairs(seen.DropdownButton) do
                areas[#areas + 1] = { rect(dd) }
                areas[#areas + 1] = { rect(dd.label) }
                if dd.note:GetText() ~= "" then areas[#areas + 1] = { rect(dd.note) } end
            end
            for _, s in ipairs(seen.Slider) do
                for _, w in ipairs({ s, s.label }) do areas[#areas + 1] = { rect(w) } end
                local x, y, _, h = rect(s.value)
                areas[#areas + 1] = { x, y, s.value:GetUnboundedStringWidth(), h }
            end
            eq(#seen.Slider, key == "OPTIONS_RAID_TOOLS" and 3 or 0, at .. "its sliders")
            for _, kind in ipairs({ "Button", "FontString", "EditBox" }) do
                for _, w in ipairs(seen[kind]) do areas[#areas + 1] = { rect(w) } end
            end
            check(own, at .. "a label and its note are inside their own click area")
            local fits, clear = true, true
            for i, a in ipairs(areas) do
                fits = fits and inside(a[1], a[2], a[3], a[4], 0, 0, W, H)
                for j = i + 1, #areas do clear = clear and apart(a, areas[j]) end
            end
            check(fits, at .. "nothing runs past the page")
            check(clear, at .. "no two rows overlap")
            -- Every panel holds its rows, and each comes under the one before.
            local below, packed = 0, true
            for _, item in ipairs(frame.body.items) do
                if item.region:IsShown() then
                    local x, y, w, h = rect(item.region)
                    packed = packed and y >= below - 0.5 and inside(x, y, w, h, 0, 0, W, H)
                    below = y + h
                end
            end
            check(packed, at .. "the panels follow each other")
            check(H >= below, at .. "the page's height takes in the last row")
        end
    end
    frame:Hide()
end

-- The module's switch comes first in its panel.
for key, names in pairs({ main = { "moduleCoreInvite", "hello" }, OPTIONS_GUILD = { "armory", "guildMap" }, OPTIONS_GROUPS = { "groupBoard" },
    OPTIONS_CORELEAD = { "coreInvite" }, OPTIONS_RAID = { "raidHelpers" }, OPTIONS_CRAFTERS_ITEMS = { "crafters", "itemNames" },
    OPTIONS_ALTS_CHAT = { "alts", "chatMains" }, OPTIONS_BANK = { "bank" },
    OPTIONS_CONSO = { "raidConsumables" }, OPTIONS_RAID_TOOLS = { "raidTools", "raidToolsMarks", "raidToolsPings" } }) do
    for _, name in ipairs(names) do
        local _, _, _, _, dy = T[name]:GetParent():GetPoint()
        check(on(T[name], pages[key].frame) or not pages[key].frame:IsShown(), name .. " is on its page")
        eq(dy, 0, "  first in its panel")
    end
end

-- Each finer setting greys out with the switch it's under, and only then.
for name, set in pairs({ updateNotice = S.SetHello, armorySheet = S.SetArmory, guildMapShown = S.SetGuildMap,
    groupChat = S.SetGroupBoard, groupSound = S.SetGroupBoard, coreInviteGuild = S.SetCoreInvite, coreInviteDelay = S.SetCoreInvite,
    coreInviteSwap = S.SetCoreInvite, craftersHideOffline = S.SetCrafters, craftersNeeds = S.SetCrafters,
    craftersAnswer = S.SetCrafters }) do
    PP.Options.Refresh()
    check(T[name]:IsEnabled(), name .. ": live by default")
    set(false)
    PP.Options.Refresh()
    check(not T[name]:IsEnabled(), "  greyed out with its switch off")
    set(true)
end
PP.Options.Refresh()

-- Buttons that don't fit side by side go one under the other.
local front = pages.main.frame
content = front.content
front._width = 260
front:Show()
local ox, oy = rect(T.open)
local nx, ny, _, nh = rect(T.whatsNewOpen)
check(nx == ox and ny > oy, "a very narrow page: the second button goes under the first")
local _, py = rect(front.body.items[2].region)
check(py >= ny + nh, "  and the panels come after it")
front._width = 690
front:Hide()

-- What comes and goes with the state.
S.SetLanguage("fr")
local core = pages.OPTIONS_CORELEAD.frame
core:Show()
content = core.content
local tall = content:GetHeight()
T.coreInviteDelay:OpenMenu()
mode = "raider"
PP.Options.Refresh()
check(not T.coreInviteDelay:IsMenuOpen(), "a lead no longer: the delay's menu closes")
local seen = controls(core)
eq(#seen.CheckButton, 1, "  the switch alone is left")
check(T.coreInviteMember:IsVisible(), "  with the line saying who sees the rest")
check(content:GetHeight() < tall / 2, "  and the page is shorter")
mode = "lead"
core:Hide()

local groups = pages.OPTIONS_GROUPS.frame
groups._width = 690
groups:Show()
content = groups.content
local r = T.rankBoxes
local ax, ay = rect(r[1]); local bx, by = rect(r[2]); local cx, cy = rect(r[3])
check(ay == by and bx > ax and cx == ax and cy > ay, "the ranks: two columns")
tall = content:GetHeight()
ranks = { ranks[1], ranks[2], ranks[3] }
PP.Options.Refresh()
check(r[3]:IsShown() and not r[4]:IsShown() and not r[4].label:IsShown(), "fewer ranks: the other ticks go, labels too")
check(content:GetHeight() < tall, "  and leave no hole")
S.SetGroupListedChat(true)
click(r[2])
eq(ParsePartoutDB.groups.muteRanks.rang2, true, "a rank unticked is muted by its key")
click(r[2])
S.SetGroupListedChat(false)
ranks, why = nil, "OPTIONS_GROUP_RANKS_NONE"
PP.Options.Refresh()
check(not r[1]:IsShown() and T.ranksNote:GetText():find("Hors de la guilde", 1, true), "no ranks: none shown, and why")
groups:Hide()

local guild = pages.OPTIONS_GUILD.frame
guild:Show()
local spy
for _, fs in ipairs(texts) do if (fs:GetText() or ""):find("GuildSpy", 1, true) then spy = fs end end
check(spy:IsVisible(), "GuildSpy loaded: the page says it announces the levels")
WoW.loadedAddOns.GuildSpy = nil
PP.Options.Refresh()
check(not spy:IsVisible(), "  without it: no line")
guild:Hide()

-- The characters: a list that grows, then shrinks while scrolled to its end.
local altsPage = pages.OPTIONS_ALTS_CHAT.frame
altsPage:Show()
content = altsPage.content
local short = content:GetHeight()
for i = 4, 40 do mine[i] = { guid = "g" .. i, name = "Alt Inventé" .. i, state = "detected", src = "account" } end
PP.Options.Refresh()
check(content:GetHeight() > short + 36 * 28 and altsPage.scroll.ScrollBar:IsShown(), "many characters: the page grows and scrolls")
eq(select(2, T.altsRows[41].name:GetText():gsub("Alt Inventé40", "")), 1, "  the last one listed")
altsPage.scroll:SetVerticalScroll(content:GetHeight() - 300)
for i = 4, 40 do mine[i] = nil end
PP.Options.Refresh()
eq(content:GetHeight(), short, "fewer: no hole left")
check(altsPage.scroll:GetVerticalScroll() < short and not T.altsRows[5]:IsShown(), "  the scroll back within the page")
check(not T.altsStatus:IsVisible(), "characters found: no status")
mine = { mine[1] }
PP.Options.Refresh()
check(T.altsStatus:IsVisible() and T.altsRows[2]:IsVisible(), "one alone: said so, with the list")
mine = nil
PP.Options.Refresh()
eq(T.altsStatus:GetText(), PP.L("OPTIONS_ALTS_WAITING"), "no roster yet: waiting")
check(not T.altsRows[1]:IsShown(), "  no list")
S.SetAlts(false)
eq(T.altsStatus:GetText(), PP.L("OPTIONS_ALTS_OFF"), "sharing off: said")
S.SetChatMains(true)
check(T.chatMainsWhere:IsEnabled() and T.chatMainsFormat:IsEnabled(), "  the mains in chat don't depend on it")
S.SetChatMains(false)
check(not T.chatMainsWhere:IsEnabled() and T.chatMainsPreview:IsVisible(), "  off: greyed out, the preview still there")
S.SetAlts(true)
check(T.alts.note:GetText():find("autre compte WoW", 1, true), "what unticking does is on the page")
altsPage:Hide()

-- The bar: two columns on a wide page, one on a narrow one.
local bar = pages.OPTIONS_RAID_TOOLS.frame
S.SetRaidTools(true)
S.SetRaidToolsPings(true)
bar._width = 690
bar:Show()
content = bar.content
local mx, my = rect(T.raidToolsMarks)
local px, py2 = rect(T.raidToolsPings)
local ox2, oy2 = rect(T.raidToolsOrientation.label)
check(ox2 > mx + 250 and px > mx + 250 and py2 > oy2 and math.abs(oy2 - my) < 20, "the bar, wide: the layout and the pings beside the buttons")
bar._width = 500
PP.Options.Refresh()
mx, my = rect(T.raidToolsKeybinds)
ox2, oy2 = rect(T.raidToolsOrientation.label)
check(ox2 < mx + 50 and oy2 > my, "  narrow: under them")
bar._width = 690
-- The sliders: a step is a step, and only the player writes.
local size = T.raidToolsIconSize
size.Forward:GetScript("OnClick")()
eq(PP.db.raidToolsIconSize, 34, "a slider's arrow: one step of two pixels")
eq(size.value:GetText(), "34 px", "  shown beside it")
size.Back:GetScript("OnClick")()
eq(rawget(ParsePartoutDB, "raidToolsIconSize"), nil, "  and back to the default")
S.SetRaidToolsIconSize(40)
ParsePartoutDB.raidToolsIconSize = 33          -- by hand, between two steps
PP.Options.Refresh()
eq(rawget(ParsePartoutDB, "raidToolsIconSize") .. " " .. size.Slider:GetValue(), "33 32", "  a refresh moves the slider, and writes nothing")
ParsePartoutDB.raidToolsIconSize = nil
T.raidToolsRows.Slider:SetValue(99)
T.raidToolsIconPadding.Forward:GetScript("OnClick")()
eq(PP.db.raidToolsIconPadding, 7, "  the padding: by one")
S.SetRaidToolsIconPadding(6)
S.SetRaidToolsRows(1)
local lo, hi = size.Slider:GetMinMaxValues()
eq(lo .. " " .. hi, "20 60", "  between its two ends")
S.SetRaidTools(false)
check(not size:IsEnabled(), "the bar off: greyed out")
size.Slider:SetValue(50)
eq(PP.db.raidToolsIconSize, 32, "  a move then writes nothing")
PP.Options.Refresh()
eq(size.Slider:GetValue(), 32, "  and is put back")
check(T.raidTools.note:GetText():find("tout le groupe", 1, true), "the group sees marks, checks and pulls: said")
S.SetRaidHelpers(false)
check(T.raidTools.note:GetText():find(PP.L("OPTIONS_MODULE_RAID_OFF"), 1, true) and not T.raidTools:IsEnabled(), "the module off: said, with where to turn it on (#291)")
S.SetRaidHelpers(true)
S.SetRaidToolsPings(false)
bar:Hide()

-- The preparation: its lists, their titles, their own tooltips.
local prep = pages.OPTIONS_CONSO.frame
prep._width = 690
prep:Show()
content = prep.content
local first, second = T.conso[1], T.conso[2]
local bx1, by1, bw1 = rect(first.reset)
local tx1, ty1, tw1 = rect(first.title)
check(bx1 >= tx1 + first.title:GetUnboundedStringWidth() and math.abs(by1 - ty1) < 12 and math.abs(bx1 + bw1 - content:GetWidth()) < 1,
    "the preparation: Wowhead's list at the right of the title")
eq(tx1, 26, "  the title after its icon")
prep._width = 300
PP.Options.Refresh()
check(select(2, rect(first.reset)) > select(2, rect(first.title)), "  under it on a narrow page")
prep._width = 690
check(T.consoDemo:IsVisible() and select(2, rect(T.consoDemo)) > select(2, rect(T.raidConsumablesDungeon))
    and select(2, rect(T.consoDemo)) < select(2, rect(T.consoCheck_broken)), "the demo's line: under the two switches, above what it covers")
local line = first.rows[1]
local item = C.Lines("DRUID.feral")[1]
local ix, _, iw = rect(line.icon)
check(ix >= select(1, rect(line)) + line:GetWidth() and select(1, rect(line.label)) >= ix + iw, "an item's row: the box, its icon, its name")
line:GetScript("OnEnter")(line)
check(GameTooltip._shown and GameTooltip._lines[1] == Own.NeedName(item.key) and #GameTooltip._lines > 2, "an item's row: its own tooltip, the equivalents")
line:GetScript("OnLeave")(line)
check(not GameTooltip._shown, "  gone with the pointer")
check(select(2, rect(first.extras)) > select(2, rect(line)), "  the extras after the list")
S.SetRaidConsumables(false)
PP.Options.Refresh()
check(line:IsEnabled() and T.consoCheck_broken:IsEnabled(), "the check off during the demo: its lists still live")
demo = nil
PP.Options.Refresh()
check(not line:IsEnabled() and not T.consoCheck_broken:IsEnabled() and not first.tanks[1]:IsEnabled(), "the check off: its lists greyed out")
check(first.reset:IsVisible() and first.reset:IsEnabled(), "  Wowhead's list still offered back")
check(not T.consoDemo:IsVisible(), "  no demo: no line")
S.SetRaidConsumables(true)
changed = false
local allOfThem = content:GetHeight()
specs = { { why = "unread", groups = {}, active = true } }
PP.Options.Refresh()
check(first.why:IsVisible() and first.why:GetText() == PP.L("CONSO_WHY_unread"), "no spec read: why")
check(not second.title:IsVisible() and not first.reset:IsVisible() and not first.tanks[1]:IsVisible(), "  one panel, nothing to put back")
check(content:GetHeight() < allOfThem, "  and a shorter page")
-- An item name that comes late: the open page follows, a hidden one waits.
local named, late = Own.Item, nil
Own.Item = function(id) return late, 1, 1 end
PP.Options.Refresh()
check(first.rows[1].label:GetText():find(PP.L("CONSO_ITEM_LOADING"), 1, true), "an item not named yet: loading")
late = "Un objet inventé au nom assez long pour passer à la ligne dans une page étroite, vraiment très long"
local before = content:GetHeight()
itemCame()
check(first.rows[1].label:GetText():find("inventé", 1, true) and content:GetHeight() > before, "  its name comes: the row and the page grow")
prep:Hide()
late = "Un autre"
itemCame()
check(first.rows[1].label:GetText():find("inventé", 1, true), "  a hidden page isn't redrawn")
Own.Item = named

-- The bank guild's field: what is being typed belongs to the core it is for.
local bank = pages.OPTIONS_BANK.frame
bank:Show()
local box = T.bankBox
local function typing(text)           -- the player's keys: the client says so
    box:SetFocus()
    box._text = text
    box:GetScript("OnTextChanged")(box, true)
end
eq(box:GetText(), "Banque Agrume", "the field: the core's bank guild")
typing("Coffre Ag")
PP.Options.Refresh()
eq(box:GetText(), "Coffre Ag", "a refresh leaves what is being typed")
box:ClearFocus()
PP.Options.Refresh()
eq(box:GetText(), "Coffre Ag", "  a lost focus too")
complete = false
PP.Options.Refresh()
check(box:IsVisible() and box:GetText() == "Coffre Ag", "an incomplete roster: the field and the text stay")
T.bankSave:GetScript("OnClick")()
eq(#saves, 0, "  nothing saved meanwhile")
eq(T.bankStatus:GetText(), PP.L("BANK_ERR_wait"), "  and why")
eq(box:GetText(), "Coffre Ag", "  the text kept")
PP.Options.Refresh()
eq(T.bankStatus:GetText(), "Actuellement : Banque Agrume", "  the reason goes with the next refresh")
complete = true
PP.Options.Refresh()
box:GetScript("OnEnterPressed")(box)
eq(table.concat(saves, ","), "orange=Coffre Ag", "complete again: saved for its core")
typing("Coffre Orange")
ledCore = "bleu"
PP.Options.Refresh()
eq(box:GetText(), PP.Bank.DEFAULT_GUILD.bleu, "another core: the text is dropped, never offered for it")
check(not box:HasFocus(), "  the focus too")
ledCore = "orange"
PP.Options.Refresh()
typing("Coffre Orange")
ledCore = "bleu"                         -- the page hasn't heard yet
T.bankSave:GetScript("OnClick")()
eq(#saves, 1, "  nor saved for it by a click before the refresh")
ledCore = "orange"
PP.Options.Refresh()
box:SetFocus()                        -- the cursor in it, nothing typed
ledCore = "bleu"
PP.Options.Refresh()
eq(box:GetText(), PP.Bank.DEFAULT_GUILD.bleu, "another core, the field only focused: its own name, not the last core's")
check(not box:HasFocus(), "  the focus gone")
ledCore = "orange"
PP.Options.Refresh()
typing("Coffre Orange")
pending = true
box:GetScript("OnEnterPressed")(box)
eq(#saves, 1, "a roster read queued: nothing saved on the old one")
eq(T.bankStatus:GetText(), PP.L("BANK_ERR_wait"), "  and why")
eq(box:GetText(), "Coffre Orange", "  the text kept")
box:GetScript("OnEscapePressed")(box)
T.bankDefault:GetScript("OnClick")()
eq(#saves .. " " .. box:GetText(), "1 " .. PP.Bank.DEFAULT_GUILD.orange, "  Nom par défaut waits too, its name kept")
pending = false
T.bankSave:GetScript("OnClick")()
eq(saves[2], "orange=" .. PP.Bank.DEFAULT_GUILD.orange, "  the read done: saved")
typing("Coffre Orange")
box:GetScript("OnEscapePressed")(box)
eq(box:GetText(), "Banque Agrume", "Escape: the saved name back")
typing("Coffre Orange")
home, complete = false, false
PP.Options.Refresh()
check(not box:IsVisible() and T.bankLead:GetText():find("Seul le meneur", 1, true), "out of the guild: no field, only a lead chooses")
home, complete = true, true
PP.Options.Refresh()
eq(box:GetText(), "Banque Agrume", "  back: the text is gone")
typing("Coffre Orange")
box:GetScript("OnHide")(box)
box:ClearFocus()
PP.Options.Refresh()
eq(box:GetText(), "Banque Agrume", "the page left: the text is dropped")
S.SetBank(false)
check(T.bankConsents[1]:IsVisible() and not T.bankConsents[1]:IsEnabled(), "the banks off: a consent greyed out")
S.SetBank(true)
consents = {}
PP.Options.Refresh()
check(not T.bankConsents[1]:IsVisible(), "no consent: no row")
S.SetBank(false)
check(not box:IsVisible() and T.bankLead:GetText() == PP.L("OPTIONS_BANK_OFF"), "the banks off: said, no field")
S.SetBank(true)
bank:Hide()

-- The main page: the look in use, what the communications' language covers.
local main = pages.main.frame
main:Show()
eq(main.title:GetText(), "Parse Partout", "the main page: the addon's name alone")
check(main.sub:GetText():find("Spotnick", 1, true), "  its version and author")
S.SetTheme("glass")
eq(T.theme.note:GetText(), PP.L("THEME_NOW_GLASS"), "  the look in use follows")
S.SetTheme("auto")
check(T.commLanguage.note:GetText():find("artisans", 1, true) and T.hello.note:GetText():find("direction", 1, true),
    "  what the guild's language covers, and what the version still answers")
main:Hide()

content = raid.content
raid:Show()
S.SetLanguage("fr")
raid._width = 690
PP.Options.Refresh()
local _, y1 = rect(T.raidLeadFortitude)
local _, y3 = rect(T.raidLeadIntellect)
local _, y4 = rect(T.raidLeadBlessing)
check(y1 == y3 and y4 > y1, "the leader's ticks: three a line")
raid._width = 300
PP.Options.Refresh()
check(select(2, rect(T.raidLeadIntellect)) > select(2, rect(T.raidLeadFortitude)), "  fewer on a narrow page")
local ddx, ddy = rect(T.raidThreshold)
local tx, ty, _, th = rect(T.raidThreshold.label)
check(ddx == tx and ddy >= ty + th, "  and the dropdown goes under its label")
raid._width = 690
PP.Options.Refresh()
check(select(1, rect(T.raidThreshold)) > tx, "  beside it on a wide one")


-- The scroll bar only when it runs past, and the scroll kept within the page.
raid._height = 300
PP.Options.Refresh()
check(raid.scroll.ScrollBar:IsShown(), "a short window: a scroll bar")
raid.scroll:SetVerticalScroll(5000)
PP.Options.Refresh()
local past = raid.scroll:GetVerticalScroll()
check(past > 0 and past < 5000, "  past the end: brought back, still scrolled")
raid._height = 3000
PP.Options.Refresh()
check(not raid.scroll.ScrollBar:IsShown() and raid.scroll:GetVerticalScroll() == 0, "a tall one: none, at the top")
raid._height = 560
PP.Options.Refresh()

-- ===================== A tick =====================
for name, box in pairs(T) do if type(box) == "table" and box._type == "CheckButton" and box.tip then
    check(box.text == nil or (box.text:GetText() or "") == "", name .. ": one label")
    check(box._hoverDisabled, "  its hover kept while greyed out")
end end
click(T.raidReal)
eq(PP.db.raidReal, false, "a click unticks the Real")
click(T.raidReal)
eq(PP.db.raidReal, true, "  and ticks it again")

-- ===================== Tooltips and languages =====================
local lines
GameTooltip.SetText = function(_, t) lines = { t } end
GameTooltip.AddLine = function(_, t) lines[#lines + 1] = t end
local function hover(w) lines = nil; w:GetScript("OnEnter")(w); w:GetScript("OnLeave")(w); return lines end
for _, lang in ipairs({ "fr", "en" }) do
    S.SetLanguage(lang)
    for _, name in ipairs({ "raidHelpers", "raidRepair", "raidThreshold", "raidReal", "raidLoot", "raidReadyReport", "raidMyBuffs", "raidLeadPanel" }) do
        local l = hover(T[name])
        check(l and l[1] == T[name].label:GetText() and #l == 2 and #l[2] > 20, lang .. ": " .. name .. " is explained")
    end
end
eq(T.raidRepair.label:GetText(), "Warn me to repair", "an open page follows the language")
eq(raid.title:GetText(), "Parse Partout – Raids and dungeons", "  its title too")
S.SetLanguage("fr")
eq(T.raidRepair.label:GetText(), "Avertir de réparer", "  and back")
local dd = T.raidThreshold
eq(hover(dd:GetParent())[1], "Seuil d'usure", "the dropdown's label explains it too")
dd.Text:SetText("sous 50 %")
dd.Text._truncated = true
eq(hover(dd)[2], "sous 50 %", "a choice cut short is whole in the tooltip")
check(#lines == 3, "  above the explanation")
dd.Text._truncated = nil

-- What stays visible.
check(T.raidReadyReport.note:GetText():find("discussion du raid", 1, true), "the public report says where it writes")
check(T.raidLeadPanel.note:GetText():find("Vous seul", 1, true), "the leader's panel, that it's private")
eq(T.raidMyBuffs.note:GetText(), "", "nothing to say to a class with buffs")
WoW.class = "ROGUE"
PP.Options.Refresh()
check(T.raidMyBuffs.note:IsShown() and not T.raidMyBuffs:IsEnabled(), "a class without any: greyed out, and why")
eq(T.raidMyBuffs.label._fontObject or T.raidMyBuffs.label._font, "GameFontDisable", "  in grey")
WoW.class = "PRIEST"

-- ===================== A dropdown =====================
S.SetRaidRepairThreshold(50)
frames()
eq(S.SetRaidRepairThreshold(50), true, "the setter returns true")
local replaced = dd._replaced or 0
dd:OpenMenu()
check(dd._items[2].selected(), "the saved choice is marked")
WoW.pickMenu(dd, 1)
eq(PP.db.raidRepairThreshold, 25, "a choice is saved")
check(not dd:IsMenuOpen(), "  and closes the menu, whatever the setter returns")
eq(dd._replaced or 0, replaced, "  its own refresh doesn't rebuild the menu under the click")
local made = dd._generated
frames()
eq(dd._generated, made + 1, "  rebuilt once, a frame after it closed")

dd:OpenMenu()
PP.Options.Refresh()
PP.Options.Refresh()
eq(dd._replaced or 0, replaced, "a refresh while choosing: the menu left alone")
S.SetRaidReal(false)
check(not T.raidReal:GetChecked(), "  the rest of the page still follows")
S.SetRaidReal(true)
dd:CloseMenu()
dd:OpenMenu()
frames()
eq(dd._replaced or 0, replaced, "  closed and opened again at once: still left alone")
dd:CloseMenu()
frames()

dd:OpenMenu()
local stale = dd._items[3].pick
S.SetRaidRepair(false)
check(not dd:IsMenuOpen() and not dd:IsEnabled(), "its condition lost while choosing: closed and greyed out")
stale()
eq(PP.db.raidRepairThreshold, 25, "  a late choice writes nothing")
S.SetRaidRepair(true)
frames()

dd:OpenMenu()
PP.Options.Refresh()
dd:CloseMenu()
raid:Hide()
frames()
check(true, "the page left before the delayed rebuild: no error")
S.SetRaidRepairThreshold(50)

-- ===================== A page nobody sees =====================
local laid, relayout = 0, raid.Relayout
raid.Relayout = function() laid = laid + 1; relayout() end
PP.Options.Refresh()
eq(laid, 0, "a hidden page isn't laid out")
raid:Show()
eq(laid, 1, "  it is as it shows")
frames()
eq(laid, 2, "  and once more a frame later")
raid:Hide()
raid:Show()
raid:Hide()
laid = 0
frames()
eq(laid, 0, "  but not when it was left meanwhile")
raid.Relayout = relayout

-- ===================== Without the client's dropdown =====================
WoW.missingTemplates.WowStyle1DropdownTemplate = true
DoesTemplateExist = function(name) return not WoW.missingTemplates[name] end
raid:Show()
local value = 2
local group = Kit.Dropdown(Kit.Panel(raid.body, "OPTIONS_RAID"), { text = "OPTIONS_RAID_THRESHOLD",
    choices = { { 1, "OPTIONS_RAID_T25" }, { 2, "OPTIONS_RAID_T50" } },
    get = function() return value end, set = function(v) value = v end })
PP.Options.Refresh()
check(#group == 2 and group[2]:GetChecked() and not group[1]:GetChecked(), "round buttons instead, the saved one marked")
group[1]:GetScript("OnClick")(group[1])
check(value == 1 and group[1]:GetChecked() and not group[2]:GetChecked(), "  a click picks one")
eq(group[1].label:GetText(), "sous 25 %", "  each with its label")

-- A roster read refreshes a page the player sees, not one left shown inside a
-- closed Settings window; its next show reads everything.
do
    local seenRefresh, realRefresh = 0, PP.Options.Refresh
    PP.Options.Refresh = function(...) seenRefresh = seenRefresh + 1 return realRefresh(...) end
    local host = CreateFrame("Frame")
    for _, p in ipairs(T.pages) do p.frame:SetParent(host) p.frame:Hide() end
    raid:Show()
    seenRefresh = 0
    PP.Options.RefreshShown()
    eq(seenRefresh, 1, "a page on screen: refreshed in the background")
    host:Hide()
    check(raid:IsShown() and not raid:IsVisible(), "the window closed on it: shown, not visible")
    PP.Options.RefreshShown()
    eq(seenRefresh, 1, "  left alone")
    PP.Options.Refresh = realRefresh
end

done("test_options")
