-- The settings pages' kit (OptionsKit.lua, #285, docs/OPTIONS.md section 6), on
-- the pages that use it: where everything lands, measured on the widgets and not
-- on the kit's own sums, one click target per tick, the tooltips, the languages,
-- and a dropdown's menu, never rebuilt under the player's choice.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")
ParsePartoutDB = nil
WoW.class = "PRIEST"
local PP = loadAddon()
local Kit, S, T = PP.OptionsKit, PP.Settings, PP.Options._test
local pages = {}
for _, p in ipairs(T.pages) do pages[p.key or "main"] = p end
local raid = pages.OPTIONS_RAID.frame

local function click(w) w:SetChecked(not w:GetChecked()); w:GetScript("OnClick")(w) end
local function frames() WoW.advance(0) end

raid._width, raid._height = 690, 560
raid:Show()
frames()
eq(raid.title:GetText(), "Parse Partout – Raid et donjons", "the page's title")
check((raid.sub:GetText() or "") ~= "", "  and its sentence")

-- ===================== Where everything lands =====================
-- A widget's rectangle in the page's body, from its own anchor and size.
local function rect(w)
    if w == raid.content then return 0, 0, w:GetWidth(), w:GetHeight() end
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
local ticks = { "raidHelpers", "raidRepair", "raidReal", "raidReadyReport", "raidMyBuffs", "raidLeadPanel" }
for _, s in ipairs(S.RAID_LEAD_SHOWS) do ticks[#ticks + 1] = s.setting end
for _, lang in ipairs({ "fr", "en" }) do
    S.SetLanguage(lang)
    for _, width in ipairs({ 690, 560, 380 }) do
        raid._width = width
        raid:GetScript("OnSizeChanged")(raid)
        local at = lang .. " " .. width .. ": "
        local W, H = raid.content:GetWidth(), raid.content:GetHeight()
        eq(W, width - 52, at .. "the body takes the page's width")
        local areas, fits, own = {}, true, true
        for _, name in ipairs(ticks) do
            local box = T[name]
            local a = { hit(box) }
            areas[#areas + 1] = a
            fits = fits and inside(a[1], a[2], a[3], a[4], 0, 0, W, H)
            for _, fs in ipairs({ box.label, box.note }) do
                if (fs:GetText() or "") ~= "" then
                    local x, y, w, h = rect(fs)
                    own = own and h > 0 and inside(x, y, w, h, a[1], a[2], a[3], a[4])
                end
            end
        end
        local d = T.raidThreshold
        local dx, dy, dw, dh = rect(d)
        local lx, ly, lw, lh = rect(d.label)
        areas[#areas + 1] = { dx, dy, dw, dh }
        areas[#areas + 1] = { lx, ly, lw, lh }
        fits = fits and inside(dx, dy, dw, dh, 0, 0, W, H) and inside(lx, ly, lw, lh, 0, 0, W, H)
        check(fits, at .. "nothing runs past the page")
        check(own, at .. "a label and its note are inside their own click area")
        local clear = true
        for i = 1, #areas do for j = i + 1, #areas do clear = clear and apart(areas[i], areas[j]) end end
        check(clear, at .. "no two rows overlap")
        -- Every panel holds its rows, and each comes under the one before.
        local below, packed = 0, true
        for _, item in ipairs(raid.body.items) do
            local x, y, w, h = rect(item.region)
            packed = packed and y >= below - 0.5 and inside(x, y, w, h, 0, 0, W, H)
            below = y + h
        end
        check(packed, at .. "the panels follow each other")
        check(H >= below, at .. "the page's height takes in the last row")
    end
end
S.SetLanguage("fr")
raid._width = 690
PP.Options.Refresh()
local _, y1 = rect(T.raidLeadFortitude)
local _, y3 = rect(T.raidLeadIntellect)
local _, y4 = rect(T.raidLeadBlessing)
check(y1 == y3 and y4 > y1, "the leader's ticks: three a line")
raid._width = 380
PP.Options.Refresh()
check(select(2, rect(T.raidLeadIntellect)) > select(2, rect(T.raidLeadFortitude)), "  fewer on a narrow page")
local ddx, ddy = rect(T.raidThreshold)
local tx, ty, _, th = rect(T.raidThreshold.label)
check(ddx == tx and ddy >= ty + th, "  and the dropdown goes under its label")
raid._width = 690
PP.Options.Refresh()
check(select(1, rect(T.raidThreshold)) > tx, "  beside it on a wide one")

-- Each module's switch first in its own panel.
local first
for _, item in ipairs(raid.body.items) do
    if not first and item.region:GetHeight() > 30 and T.raidHelpers:GetParent():GetParent():GetParent() == item.region then first = item end
end
check(first == raid.body.items[2], "the module's switch is in the first panel, first")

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
for _, name in ipairs(ticks) do
    local box = T[name]
    check(box.text == nil or (box.text:GetText() or "") == "", name .. ": one label")
    check(box._hoverDisabled, "  its hover kept while greyed out")
end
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
    for _, name in ipairs({ "raidHelpers", "raidRepair", "raidThreshold", "raidReal", "raidReadyReport", "raidMyBuffs", "raidLeadPanel" }) do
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

done("test_options")
