-- ArmoryDrawer.lua: the Armory sheet (#134, docs/ARMORY-SHEET.md): a
-- guildmate's equipment and talents in a drawer beside the Annuaire, from the
-- Armory pack (ArmorySheet.lua's models). A click on a character's row opens
-- it; the same row closes it, another switches it.
--   - the window: it slides out of the window's right edge, or its left when
--     the right would leave the screen;
--   - the guild window: out of its right edge, its side tabs riding the
--     drawer's outer edge (the crafters' docking, Dock.Carry), back when it
--     shuts.
-- One drawer at a time with Équipes and Versions (Drawers.lua). Its switch is
-- `armorySheet`, under the Armory's: off, no drawer and the row click folds as
-- before. Read only: no click acts on anything but a tooltip and the item
-- link (Shift, Ctrl), as on any item.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local L = function(...) return PP.L(...) end
local Drawer = {}
PP.ArmoryDrawer = Drawer

Drawer.WIDTH = 320
Drawer.ROW_H = 20
Drawer.SECTION_H = 22
Drawer.SLOT_W = 66                    -- the slot's name, beside each item
Drawer.CHECK = 130751                 -- the client's UI-CheckBox-Check: the active group's mark
Drawer.GOLD = { 1, 0.82, 0 }          -- the group and the tree shown
Drawer.BG = { 0.07, 0.06, 0.05, 1 }
Drawer.INSET = { left = 2, top = -21, right = -2, bottom = 2 }
Drawer.FULL = { 1, 0.82, 0 }          -- a talent fully learned: gold
Drawer.PARTIAL = { 0.1, 1, 0.1 }      -- partly: green
Drawer.TWO_HAND = "INVTYPE_2HWEAPON"

local dock, host                      -- the dock; { kind, panel, edge } it hangs on
local side = "right"
local selected                        -- { key, guid, char, el } the sheet shows
local model                           -- ArmorySheet.Model of the selected character
local group                           -- the talent group shown (1 or 2)
local view, treeIndex = "gear", nil   -- what the body shows: the equipment, or a tree (#134, PR E)
local talentView                      -- ArmoryTalentTree's view
local tip                             -- { owner, node } a talent's tooltip waiting for its text
local rows, sections, treeButtons = {}, {}, {}
local pendingItems, pendingSpells = {}, {}
local redrawQueued, token = false, 0
local expiryAt          -- the pack's deadline a timer is waiting for
local events = CreateFrame("Frame")

-- Whether a pack carries the sheet: its trees, or a character's equipment
-- or talents (the daily pack carries none while its `sheet` is off,
-- docs/ARMORY.md). Read once per pack: a list draw asks for every row.
local carries = setmetatable({}, { __mode = "k" })
function Drawer.HasSheet(d)
    if type(d) ~= "table" then return false end
    if carries[d] == nil then
        local found = type(d.talents) == "table"
        if not found and type(d.chars) == "table" then
            for _, e in pairs(d.chars) do
                if type(e) == "table" and (e.g ~= nil or e.t ~= nil) then
                    found = true
                    break
                end
            end
        end
        carries[d] = found
    end
    return carries[d]
end

-- On: its switch, and a pack that carries the sheet. Without one a row's
-- click folds, as before: an empty drawer would only take the fold away.
function Drawer.On()
    return PP.db ~= nil and PP.db.armorySheet ~= false and Drawer.HasSheet(PP.Armory.Data())
end
function Drawer.IsShown() return dock ~= nil and dock.clip:IsShown() end
function Drawer.Selected() return selected end

-- A row's character: the one it shows (a person's row, its main; an alt's,
-- that alt), never the online alt the right-click acts on.
function Drawer.CharOf(el)
    if not el or el.kind == "header" then return nil end
    if el.kind == "person" then return el.person.main end
    return el.char
end
local function keyOf(el)
    local c = Drawer.CharOf(el)
    return c and (el.kind .. ":" .. tostring(c.guid)) or nil
end
-- A row shows the selection only for its own key and character: a recycled
-- row never marks the wrong person.
function Drawer.IsSelected(el)
    local k = keyOf(el)
    return Drawer.IsShown() and selected ~= nil and k ~= nil and k == selected.key
        and Drawer.CharOf(el).guid == selected.guid
end

--------------------------------------------------------------------------------
-- The frame
--------------------------------------------------------------------------------

local function font(parent, object, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", object)
    if justify then fs:SetJustifyH(justify) end
    return fs
end

local function plain(v)
    if API.IsSecret(v) then return nil end
    return v
end

-- A dark tile with a thin edge, gold when it is the one shown (Astra's
-- review: no red button, no green text).
local function tile(b)
    b.edge = b:CreateTexture(nil, "BACKGROUND", nil, 0)
    b.edge:SetAllPoints(b)
    b.fill = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.fill:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    b.fill:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
    b.fill:SetColorTexture(0.12, 0.11, 0.10, 1)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", b.fill, "TOPLEFT", 0, 0)
    hl:SetPoint("BOTTOMRIGHT", b.fill, "BOTTOMRIGHT", 0, 0)
    hl:SetColorTexture(1, 1, 1, 0.08)
end
local function mark(b, on)
    b.marked = on
    local c = Drawer.GOLD
    if on then b.edge:SetColorTexture(c[1], c[2], c[3], 1) else b.edge:SetColorTexture(1, 1, 1, 0.15) end
end

local function build()
    dock = PP.Dock.New(UIParent, { width = Drawer.WIDTH, bg = Drawer.BG, inset = Drawer.INSET,
                                   onClose = function() Drawer.Hide(true) end })
    local p = dock.panel
    -- The title in the panel's own title bar, else ours (CraftersPanel's).
    local tc = p.TitleContainer
    p.title = type(tc) == "table" and type(tc.TitleText) == "table" and tc.TitleText or nil
    if not p.title then
        p.title = font(p, "GameFontNormal", "CENTER")
        p.title:SetPoint("TOP", p, "TOP", 0, -6)
    end
    p.portrait = p:CreateTexture(nil, "ARTWORK")
    p.portrait:SetSize(48, 48)
    p.portrait:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -30)
    -- Three lines beside it (Astra's review): the name; the level, race and
    -- class, which may wrap once (a long race name); the rank and
    -- the team. What is under them moves down with them (Drawer.Layout).
    local textW = Drawer.WIDTH - 14 - 48 - 10 - 12
    p.name = font(p, "GameFontNormalLarge", "LEFT")
    p.name:SetPoint("TOPLEFT", p.portrait, "TOPRIGHT", 10, -2)
    p.name:SetWidth(textW)
    p.name:SetWordWrap(false)
    p.info = font(p, "GameFontHighlight", "LEFT")
    p.info:SetPoint("TOPLEFT", p.name, "BOTTOMLEFT", 0, -3)
    p.info:SetWidth(textW)
    p.info:SetWordWrap(true)
    p.info:SetMaxLines(2)
    p.guild = font(p, "GameFontHighlight", "LEFT")
    p.guild:SetPoint("TOPLEFT", p.info, "BOTTOMLEFT", 0, -2)
    p.guild:SetWidth(textW)
    p.guild:SetWordWrap(false)
    -- A right-click on the header: the game's player menu, on whom the row's
    -- would act (a main playing an alt: that alt). Never on the demo's.
    p.head = CreateFrame("Button", nil, p)
    p.head:SetPoint("TOPLEFT", p.portrait, "TOPLEFT", 0, 0)
    p.head:SetSize(Drawer.WIDTH - 14 - 12, 48)     -- its height: Drawer.Layout
    p.head:RegisterForClicks("RightButtonUp")
    p.head:SetScript("OnClick", function(self, button)
        if button ~= "RightButton" or not selected or selected.demo then return end
        local el = selected.el
        PP.Annuaire.Menu(el.kind == "person" and PP.Directory.ActiveAlt(el.person) or selected.char, self)
    end)
    -- The talent groups ("1 · Givre", "2 · Feu"), the one shown edged in
    -- gold, the active one checked; then the three trees.
    p.groups = {}
    local half = (Drawer.WIDTH - 28 - 6) / 2
    for i = 1, 2 do
        local b = CreateFrame("Button", nil, p)
        b:SetSize(half, 22)
        tile(b)
        b.label = font(b, "GameFontHighlight", "CENTER")
        b.label:SetPoint("LEFT", b, "LEFT", 6, 0)
        b.label:SetPoint("RIGHT", b, "RIGHT", -20, 0)
        b.label:SetWordWrap(false)
        b.check = b:CreateTexture(nil, "OVERLAY")
        b.check:SetTexture(Drawer.CHECK)
        b.check:SetSize(16, 16)
        b.check:SetPoint("RIGHT", b, "RIGHT", -3, 0)
        b:SetScript("OnClick", function() Drawer.ShowGroup(i) end)
        b:SetScript("OnEnter", function(self)
            if not self.active then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L("ARMORY_SHEET_GROUP_ACTIVE_TIP"))
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        p.groups[i] = b
    end
    -- Where the groups go when there is no choice: why (no talents, the
    -- points only).
    p.talentNote = font(p, "GameFontDisableSmall", "LEFT")
    p.talentNote:SetWidth(Drawer.WIDTH - 28)
    p.talentNote:SetWordWrap(false)
    for i = 1, 3 do
        local b = CreateFrame("Button", nil, p)
        b:SetHeight(36)
        tile(b)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(28, 28)
        b.icon:SetPoint("LEFT", b, "LEFT", 4, 0)
        b.name = font(b, "GameFontHighlightSmall", "LEFT")
        b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 4, -1)
        b.name:SetPoint("RIGHT", b, "RIGHT", 0, 0)
        b.name:SetWordWrap(false)
        b.points = font(b, "GameFontNormal", "LEFT")
        b.points:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMRIGHT", 4, 1)
        b:SetScript("OnEnter", function(self) Drawer.TreeTooltip(self, self.index) end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self) Drawer.ShowTree(self.index) end)
        b.index = i
        treeButtons[i] = b
    end
    -- The equipment: a list with the game's slim scroll bar, shown when the
    -- list runs past the drawer (the owner: scrolled, but no bar to see).
    local scroll = CreateFrame("ScrollFrame", nil, p, "ScrollFrameTemplate")
    scroll:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -26, 30)
    if scroll.ScrollBar and scroll.ScrollBar.SetHideIfUnscrollable then scroll.ScrollBar:SetHideIfUnscrollable(true) end
    local list = CreateFrame("Frame", nil, scroll)
    list:SetSize(Drawer.WIDTH - 36, 10)
    scroll:SetScrollChild(list)
    p.scroll, p.list = scroll, list
    p.empty = font(p, "GameFontDisable", "CENTER")
    p.empty:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, -20)
    p.empty:SetPoint("RIGHT", scroll, "RIGHT", 0, 0)
    -- The tree view (PR E): the same body, a tree in place of the list.
    p.treeArea = CreateFrame("Frame", nil, p)
    p.treeArea:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -10, 30)
    p.treeArea:SetClipsChildren(true)
    p.treeArea:Hide()
    talentView = PP.ArmoryTalentTree.New(p.treeArea)
    p.back = API.SafeFrame("Button", p, "UIPanelButtonTemplate")
    p.back:SetSize(110, 20)
    p.back:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 10, 5)
    p.back:SetScript("OnClick", function() Drawer.ShowEquipment() end)
    p.back:Hide()
    -- How old the data is, once when both snapshots say the same; each on
    -- hover.
    p.dates = CreateFrame("Frame", nil, p)
    p.dates:SetHeight(18)
    p.dates:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 6)
    p.date = font(p.dates, "GameFontDisableSmall", "RIGHT")
    p.date:SetAllPoints(p.dates)
    p.date:SetWordWrap(false)
    p.dates:SetScript("OnEnter", function(self) Drawer.DatesTooltip(self) end)
    p.dates:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function sectionHeader(i)
    local s = sections[i]
    if s then return s end
    local list = dock.panel.list
    s = font(list, "GameFontNormal", "LEFT")
    sections[i] = s
    return s
end

local function itemRow(i)
    local r = rows[i]
    if r then return r end
    local list = dock.panel.list
    r = CreateFrame("Button", nil, list)
    r:SetHeight(Drawer.ROW_H)
    r.slot = font(r, "GameFontDisableSmall", "LEFT")
    r.slot:SetPoint("LEFT", r, "LEFT", 4, 0)
    r.slot:SetWidth(Drawer.SLOT_W)
    r.slot:SetWordWrap(false)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT", r, "LEFT", Drawer.SLOT_W + 8, 0)
    r.name = font(r, "GameFontHighlight", "LEFT")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
    r.name:SetPoint("RIGHT", r, "RIGHT", -16, 0)
    r.name:SetWordWrap(false)
    r.enchant = font(r, "GameFontGreen", "RIGHT")
    r.enchant:SetPoint("RIGHT", r, "RIGHT", -2, 0)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(r)
    hl:SetColorTexture(1, 1, 1, 0.08)
    r:RegisterForClicks("LeftButtonUp")
    r:SetScript("OnEnter", function(self)
        if not self.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.link)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self) Drawer.ItemClick(self.link) end)
    rows[i] = r
    return r
end

--------------------------------------------------------------------------------
-- Items and spells the client hasn't loaded (CraftersLive's measured pattern)
--------------------------------------------------------------------------------

-- A tree button's summary under the pointer is written again: a talent's name
-- that has loaded replaces its "Chargement…" (Codex on #139).
local function retip()
    local owner = GameTooltip:GetOwner()
    for _, b in ipairs(treeButtons) do
        if b == owner then Drawer.TreeTooltip(b, b.index) end
    end
end

local function redrawSoon()
    if redrawQueued then return end
    redrawQueued = true
    local t = token
    C_Timer.After(0, function()
        if t ~= token then return end
        redrawQueued = false
        if Drawer.IsShown() then
            Drawer.Draw()
            retip()
        end
    end)
end

-- The item's name and full link once loaded, else nil (asked for, once: the
-- answer redraws the selection on the next frame, never inside the request).
local function itemInfo(item, link)
    local ok, name, full, quality = pcall(C_Item.GetItemInfo, link)
    name, full, quality = plain(name), plain(full), plain(quality)
    if ok and type(name) == "string" and name ~= "" then return name, full, quality end
    if pendingItems[item] == nil then
        pendingItems[item] = true                  -- before the request: it can answer at once
        if not pcall(C_Item.RequestLoadItemDataByID, item) then pendingItems[item] = false end
    end
    return nil
end

local function spellName(spell)
    local ok, n = pcall(C_Spell.GetSpellName, spell)
    n = ok and plain(n) or nil
    if type(n) == "string" and n ~= "" then return n end
    if pendingSpells[spell] == nil then
        pendingSpells[spell] = true
        if not pcall(C_Spell.RequestLoadSpellData, spell) then pendingSpells[spell] = false end
    end
    return nil
end

events:SetScript("OnEvent", function(_, event, id, ok)
    if API.IsSecret(id) then return end
    if event == "ITEM_DATA_LOAD_RESULT" and pendingItems[id] then
        pendingItems[id] = false                   -- settled: never asked again at once
        redrawSoon()
    elseif event == "SPELL_DATA_LOAD_RESULT" and pendingSpells[id] then
        pendingSpells[id] = false
        redrawSoon()
    end
    if (event == "SPELL_DATA_LOAD_RESULT" or event == "SPELL_TEXT_UPDATE") and tip and tip.node.spell == id then
        Drawer.TipSoon()
    end
end)

--------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------

local function equipLoc(item)
    local ok, _, _, _, loc = pcall(C_Item.GetItemInfoInstant, item)
    return ok and plain(loc) or nil
end

local function itemIcon(item)
    local ok, _, _, _, _, icon = pcall(C_Item.GetItemInfoInstant, item)
    return ok and plain(icon) or nil
end

local function qualityColor(q)
    if type(q) ~= "number" then return 1, 1, 1 end
    local ok, r, g, b = pcall(C_Item.GetItemQualityColor, q)
    if ok and type(r) == "number" then return r, g, b end
    return 1, 1, 1
end

local function drawGear(p)
    local gear = model and model.gear
    for _, r in ipairs(rows) do r:Hide() end
    for _, s in ipairs(sections) do s:Hide() end
    p.empty:SetShown(gear == nil)
    p.empty:SetText(L("ARMORY_SHEET_NO_GEAR"))
    if not gear then
        p.list:SetHeight(10)
        return
    end
    local mainLoc
    for _, row in ipairs(gear) do
        if row.slot == "MAIN_HAND" and row.item then mainLoc = equipLoc(row.item) end
    end
    local y, n, ns = 0, 0, 0
    for _, key in ipairs(PP.ArmorySheet.SECTIONS) do
        ns = ns + 1
        local s = sectionHeader(ns)
        s:ClearAllPoints()
        s:SetPoint("TOPLEFT", p.list, "TOPLEFT", 2, -y - 4)
        s:SetText(L("ARMORY_SHEET_" .. key:upper()))
        s:Show()
        y = y + Drawer.SECTION_H
        for _, row in ipairs(gear) do
            if row.section == key then
                n = n + 1
                local r = itemRow(n)
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", p.list, "TOPLEFT", 0, -y)
                r:SetPoint("RIGHT", p.list, "RIGHT", 0, 0)
                r.slot:SetText(L("ARMORY_SLOT_" .. row.slot))
                r.link, r.item = row.link, row.item
                if row.item then
                    local name, full, quality = itemInfo(row.item, row.link)
                    r.full = full
                    r.icon:SetTexture(itemIcon(row.item) or 134400)
                    r.icon:Show()
                    r.name:SetText(name or L("ARMORY_SHEET_LOADING"))
                    r.name:SetTextColor(qualityColor(quality))
                    r.enchant:SetText((row.enchant or 0) > 0 and "+" or "")
                else
                    r.full = nil
                    r.icon:Hide()
                    local held = row.slot == "OFF_HAND" and mainLoc == Drawer.TWO_HAND
                    r.name:SetText(L(held and "ARMORY_SHEET_TWO_HAND" or "ARMORY_SHEET_EMPTY"))
                    r.name:SetTextColor(0.5, 0.5, 0.5)
                    r.enchant:SetText("")
                end
                r:Show()
                y = y + Drawer.ROW_H
            end
        end
    end
    p.list:SetHeight(math.max(y, 10))
end

local function talentWhy()
    if not model then return "ARMORY_SHEET_NO_TALENTS" end
    if model.why == "rev" then return "ARMORY_SHEET_TALENTS_REV" end
    return "ARMORY_SHEET_NO_TALENTS"
end

local function drawTalents(p)
    local t = model and model.talents
    local g = t and t.groups[group]
    local both = t ~= nil and t.groups[1] ~= nil and t.groups[2] ~= nil
    for i = 1, 2 do
        local b = p.groups[i]
        b:SetShown(both)
        b.active = i == (t and t.active)
        b.label:SetText(Drawer.GroupLabel(t and t.groups[i], i))
        b.check:SetShown(b.active)
        mark(b, i == group)
    end
    p.talentNote:SetShown(not both)
    if not g then
        p.talentNote:SetText(L(talentWhy()))
        for _, b in ipairs(treeButtons) do b:Hide() end
        return
    end
    p.talentNote:SetText(g.placed and "" or L("ARMORY_SHEET_TOTALS_ONLY"))
    for i, b in ipairs(treeButtons) do
        local tree = g.trees[i]
        b.icon:SetTexture(tree.icon)
        b.name:SetText(tree.name)
        b.points:SetText(tostring(tree.spent))
        b.icon:SetDesaturated(tree.spent == 0)
        mark(b, view == "tree" and treeIndex == i)
        b:Show()
    end
end

function Drawer.Draw()
    if not dock then return end
    local p = dock.panel
    local c = selected and selected.char
    if not c then return end
    local file = PP.Armory.PortraitFile(c.guid)
    if file then
        p.portrait:SetTexture(file)
        p.portrait:SetTexCoord(0, 1, 0, 1)
    else
        p.portrait:SetTexture(PP.Annuaire.ART.classes)
        PP.Annuaire.ClassIcon(p.portrait, c.classToken)
    end
    p.title:SetText(L("ARMORY_SHEET_TITLE"))
    p.name:SetText(PP.Annuaire.Name(c, true))
    p.info:SetText(Drawer.InfoLine(c))
    p.guild:SetText(Drawer.GuildLine(c, selected.el))
    if view == "tree" and not Drawer.TreeOf(treeIndex) then view = "gear" end
    p.scroll:SetShown(view == "gear")
    p.treeArea:SetShown(view == "tree")
    p.back:SetShown(view == "tree")
    p.back:SetText(L("ARMORY_SHEET_BACK"))
    -- The dates: right of the back button in a tree, else the whole width.
    p.dates:ClearAllPoints()
    p.dates:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 6)
    if view == "tree" then
        p.empty:Hide()
        p.dates:SetPoint("LEFT", p.back, "RIGHT", 8, 0)
        local tree = Drawer.TreeOf(treeIndex)
        talentView:Draw(tree, { tooltip = Drawer.NodeTooltip })
    else
        p.dates:SetPoint("LEFT", p, "LEFT", 14, 0)
        drawGear(p)
    end
    drawTalents(p)
    Drawer.Layout(p)
    p.date:SetText(Drawer.DateLine())
end

-- The header's second line: "Niveau 30 Troll Voleur", the level, the
-- client's race and class names (the race once the roster has it, #73).
function Drawer.InfoLine(c)
    local out = {}
    if c.level then out[#out + 1] = L("ARMORY_SHEET_LEVEL", c.level) end
    for _, k in ipairs({ "race", "class" }) do
        if type(c[k]) == "string" and c[k] ~= "" then out[#out + 1] = PP.Annuaire.Esc(c[k]) end
    end
    return table.concat(out, " ")
end

-- Its third: "Membre · Orange", the rank muted and the person's team in its
-- colour (the one they lead, else the one they raid in), as the directory
-- colours it; not the directory's section.
Drawer.MUTED = "|cffa0a0a0"
function Drawer.GuildLine(c, el)
    local out = {}
    if c.rank and c.rank ~= "" then out[#out + 1] = Drawer.MUTED .. PP.Annuaire.Esc(c.rank) .. "|r" end
    local person = el and el.person
    local team = person and (person.leads or person.team)
    if team then out[#out + 1] = PP.Annuaire.TeamText(team) end
    return table.concat(out, " · ")
end

-- The tree buttons share their row by what they say: each its icon and its
-- name's width, the room left shared out, or each cut alike when it runs
-- short ("Assassinat" beside "Combat": Astra's review).
local function layTrees(p, y)
    local gap = 4
    local room = Drawer.WIDTH - 28 - 2 * gap
    local need, sum = {}, 0
    for i, b in ipairs(treeButtons) do
        local w = b.name:GetUnboundedStringWidth()
        need[i] = 4 + 28 + 4 + w + 6
        sum = sum + need[i]
    end
    local x = 14
    for i, b in ipairs(treeButtons) do
        local w = sum <= room and need[i] + (room - sum) / #treeButtons or need[i] * room / sum
        b:SetWidth(w)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", p, "TOPLEFT", x, -y)
        x = x + w + gap
    end
end

-- Everything under the header placed from its height: the groups' row only
-- with two groups, the note only when it says something, the trees, then the
-- body. No gap is left for a row that isn't there (Astra's review).
Drawer.TOP = 30
function Drawer.Layout(p)
    local lines = p.name:GetStringHeight() + 3 + p.info:GetStringHeight()
    if (p.guild:GetText() or "") ~= "" then lines = lines + 2 + p.guild:GetStringHeight() end
    local head = math.max(48, 2 + lines)
    p.head:SetHeight(head)
    local y = Drawer.TOP + head + 8
    if p.groups[1]:IsShown() then
        local w = p.groups[1]:GetWidth()
        for i, b in ipairs(p.groups) do
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + (i - 1) * (w + 6), -y)
        end
        y = y + 22 + 6
    end
    if p.talentNote:IsShown() and (p.talentNote:GetText() or "") ~= "" then
        p.talentNote:ClearAllPoints()
        p.talentNote:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -y)
        y = y + 16
    end
    if treeButtons[1]:IsShown() then
        layTrees(p, y)
        y = y + 36 + 6
    end
    for _, f in ipairs({ p.scroll, p.treeArea }) do
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", p, "TOPLEFT", 10, -y)
        f:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", f == p.scroll and -26 or -10, 30)
    end
    p.bodyTop = y
end

-- A group's button: "1 · Givre" after its primary tree, or "Spé 1" when
-- none leads (a tie, no points, the points only).
function Drawer.GroupLabel(g, i)
    local tree = g and g.primary and g.trees and g.trees[g.primary]
    if tree and tree.name and tree.name ~= "" then return L("ARMORY_SHEET_GROUP_NAMED", i, tree.name) end
    return L("ARMORY_SHEET_GROUP", i)
end

-- The snapshots' ages: each one shown (gear; talents when there are some).
local function ages()
    local out = {}
    if model and model.gearDate then out[#out + 1] = { "ARMORY_SHEET_GEAR_DATE", PP.Annuaire.Ago(model.gearDate) } end
    if model and model.talentDate and model.talents then
        out[#out + 1] = { "ARMORY_SHEET_TALENT_DATE", PP.Annuaire.Ago(model.talentDate) }
    end
    return out
end

-- The footer: "Mis à jour il y a 14 h" once when every snapshot says the
-- same, else each.
function Drawer.DateLine()
    local a = ages()
    if #a == 0 then return "" end
    local same = true
    for _, x in ipairs(a) do if x[2] ~= a[1][2] then same = false end end
    if same then return L("ARMORY_SHEET_UPDATED", a[1][2]) end
    local out = {}
    for _, x in ipairs(a) do out[#out + 1] = L(x[1], x[2]) end
    return table.concat(out, " · ")
end

-- Its hover: each snapshot's age.
function Drawer.DatesTooltip(owner)
    local a = ages()
    if #a == 0 then return end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    for i, x in ipairs(a) do
        if i == 1 then GameTooltip:SetText(L(x[1], x[2]), 1, 1, 1) else GameTooltip:AddLine(L(x[1], x[2]), 1, 1, 1) end
    end
    GameTooltip:Show()
end

-- A tree button's summary: its learned talents in tier then column order,
-- gold when full, green when partial.
function Drawer.TreeTooltip(owner, i)
    local g = model and model.talents and model.talents.groups[group]
    local tree = g and g.trees[i]
    if not tree then return end
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:SetText(tree.name)
    GameTooltip:AddLine(L("ARMORY_SHEET_POINTS", tree.spent), 1, 1, 1)
    if not g.placed then
        GameTooltip:AddLine(L("ARMORY_SHEET_TOTALS_ONLY"), 0.6, 0.6, 0.6, true)
    else
        local learned = PP.ArmorySheet.Learned(tree)
        if #learned == 0 then GameTooltip:AddLine(L("ARMORY_SHEET_NONE_LEARNED"), 0.6, 0.6, 0.6) end
        for _, n in ipairs(learned) do
            local c = n.state == "full" and Drawer.FULL or Drawer.PARTIAL
            GameTooltip:AddDoubleLine(spellName(n.spell) or L("ARMORY_SHEET_LOADING"),
                n.rank .. "/" .. n.max, c[1], c[2], c[3], c[1], c[2], c[3])
        end
        if not (view == "tree" and treeIndex == i) then
            GameTooltip:AddLine(L("ARMORY_SHEET_CLICK_TREE"), 0.1, 1, 0.1)
        end
    end
    GameTooltip:Show()
end

-- The shown group's tree i, when it can be drawn (placed node by node).
function Drawer.TreeOf(i)
    local g = model and model.talents and model.talents.groups[group]
    return g and g.placed and i and g.trees[i] or nil
end

-- A talent's tooltip lines from the client, at a rank (an unlearned one at
-- rank 1, as Blizzard's frame does), or nil while its text hasn't loaded:
-- the measured text is a line longer than the name's blank and "Passive"
-- (docs/FOREVER-PROBE.md, F3).
function Drawer.TraitLines(entry, rank)
    local cti = rawget(_G, "C_TooltipInfo")
    if type(cti) ~= "table" or type(cti.GetTraitEntry) ~= "function" then return nil end
    local ok, data = pcall(cti.GetTraitEntry, entry, rank)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    local out, described = {}, false
    for i, l in ipairs(data.lines) do
        local text = type(l) == "table" and plain(l.leftText) or nil
        if i > 1 and type(text) == "string" and text ~= "" then
            local c = type(l.leftColor) == "table" and l.leftColor or nil
            out[#out + 1] = { text = text, r = c and tonumber(c.r) or 1, g = c and tonumber(c.g) or 1,
                              b = c and tonumber(c.b) or 1 }
            if #text > 20 then described = true end
        end
    end
    return described and out or nil
end

-- A talent's tooltip: its name in its state's colour, its rank, then the
-- client's text at that rank; the name and rank alone until the text comes.
function Drawer.NodeTooltip(owner, node)
    local c = node.state == "full" and Drawer.FULL or node.state == "partial" and Drawer.PARTIAL or { 1, 1, 1 }
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(spellName(node.spell) or L("ARMORY_SHEET_LOADING"), c[1], c[2], c[3])
    GameTooltip:AddLine(L("ARMORY_SHEET_RANK", node.rank, node.max), 1, 1, 1)
    local lines = Drawer.TraitLines(node.entry, math.max(node.rank, 1))
    if lines then
        tip = nil
        for _, l in ipairs(lines) do GameTooltip:AddLine(l.text, l.r, l.g, l.b, true) end
    else
        tip = { owner = owner, node = node }
        if pendingSpells[node.spell] == nil then
            pendingSpells[node.spell] = true
            if not pcall(C_Spell.RequestLoadSpellData, node.spell) then pendingSpells[node.spell] = false end
        end
    end
    GameTooltip:Show()
end

-- The waited text came: the tooltip again on the next frame, if it is still
-- that talent's.
function Drawer.TipSoon()
    local t, waited = token, tip
    C_Timer.After(0, function()
        if t ~= token or tip ~= waited or not waited then return end
        if GameTooltip:GetOwner() == waited.owner and waited.owner.node == waited.node then
            Drawer.NodeTooltip(waited.owner, waited.node)
        end
    end)
end

-- A tree in the body, from a tree button; Draw keeps the equipment when the
-- group can't be drawn (the points only).
function Drawer.ShowTree(i)
    view, treeIndex = "tree", i
    Drawer.Draw()
end

function Drawer.ShowEquipment()
    view = "gear"
    Drawer.Draw()
end
function Drawer.View() return view, view == "tree" and treeIndex or nil end

-- An item row's click: Shift links it, Ctrl previews it, as any item. Its
-- full link (name and colour) once the client has it.
function Drawer.ItemClick(link)
    if not link then return end
    local ok, _, full = pcall(C_Item.GetItemInfo, link)
    full = ok and plain(full) or nil
    if type(full) == "string" and type(HandleModifiedItemClick) == "function" then
        HandleModifiedItemClick(full)
    end
end

--------------------------------------------------------------------------------
-- Docking
--------------------------------------------------------------------------------

-- The guild window's side tabs, while they ride the drawer (Dock.Carry), and
-- how far past the window's edge they reach (kept from before the carry).
local carried, tabsWide = nil, 0

local function giveBack()
    if not carried then return end
    PP.Dock.GiveBack(carried, dock.panel)
    carried = nil
end

-- Where it hangs: the window's right edge, whatever hangs beside that edge
-- (the guild window's side tabs) carried onto the drawer's outer edge (the crafters' docking: the window,
-- the drawer, the tabs); the left edge when the right would leave the
-- screen, the tabs then left where they are.
local function anchor()
    local clip, edge = dock.clip, host.edge
    clip:SetParent(edge)
    clip:SetFrameStrata(host.panel:GetFrameStrata())
    clip:SetFrameLevel(host.panel:GetFrameLevel() + 20)
    clip:ClearAllPoints()
    clip:SetWidth(Drawer.WIDTH)
    local right = edge:GetRight()
    if host.kind == "guild" and not carried then
        local t = PP.GuildTab.TabsRight and PP.GuildTab.TabsRight()
        tabsWide = (type(t) == "number" and type(right) == "number" and t > right) and (t - right) or 0
    elseif host.kind ~= "guild" then
        tabsWide = 0
    end
    local screen = UIParent:GetRight()
    side = (type(right) == "number" and type(screen) == "number"
            and right + Drawer.WIDTH + tabsWide > screen) and "left" or "right"
    if side == "right" then
        clip:SetPoint("TOPLEFT", edge, "TOPRIGHT", 0, 0)
        clip:SetPoint("BOTTOMLEFT", edge, "BOTTOMRIGHT", 0, 0)
        if not carried then
            carried = PP.Dock.Carry(edge, dock.panel, { [clip] = true })
        end
    else
        giveBack()
        clip:SetPoint("TOPRIGHT", edge, "TOPLEFT", 0, 0)
        clip:SetPoint("BOTTOMRIGHT", edge, "BOTTOMLEFT", 0, 0)
    end
end
function Drawer.Side() return side end
Drawer.WATCH = 0.25           -- s: how often an open drawer checks its window's place

-- Open, it follows its window: a move or a resize (dragged, maximized, pushed
-- by another panel) that changes which side fits turns it to that side
-- (Codex on #139). Anchored to the window, it moves with it by itself; the
-- check runs only while the clip is shown.
local function watch()
    local since, lastRight, lastScreen = 0, host.edge:GetRight(), UIParent:GetRight()
    dock.clip:SetScript("OnUpdate", function(_, dt)
        since = since + (tonumber(dt) or 0)
        if since < Drawer.WATCH then return end
        since = 0
        local r, s = host.edge:GetRight(), UIParent:GetRight()
        if r == lastRight and s == lastScreen then return end
        lastRight, lastScreen = r, s
        anchor()
    end)
end

local function hidden() return side == "right" and -Drawer.WIDTH or Drawer.WIDTH end

local function listen(on)
    if on then
        API.RegisterEvents(events, { "ITEM_DATA_LOAD_RESULT", "SPELL_DATA_LOAD_RESULT", "SPELL_TEXT_UPDATE" })
    else
        events:UnregisterAllEvents()
    end
end

-- The Annuaire's panel moved to a host (Annuaire.Mount): closed at once.
function Drawer.Attach(panel, kind, edge)
    Drawer.Hide()
    host = { panel = panel, kind = kind, edge = edge }
end

local function markRows() if PP.Annuaire.MarkSelection then PP.Annuaire.MarkSelection() end end

-- The selected character's pack entry: the demo's own, else the pack's.
local function entryOf(sel)
    if sel.demo then return sel.demo end
    return PP.Armory.ForGuid(sel.guid)
end

-- Opens on a row's character, or switches to it. `demo`: an invented
-- character's entry (ArmoryDemo.lua), shown whatever the pack.
function Drawer.ShowCharacter(el, demo)
    local c = Drawer.CharOf(el)
    if not (c and host and (demo or Drawer.On())) then return false end
    if not dock then build() end
    PP.Drawers.Close(true)          -- one drawer at a time, at once, a sliding one too
    local was = Drawer.IsShown()
    local sameClass = selected ~= nil and selected.char.classToken == c.classToken
    selected = { key = keyOf(el), guid = c.guid, char = c, el = el, demo = demo }
    model = PP.ArmorySheet.Model(entryOf(selected), PP.Armory.Definitions(), c.classToken,
                                 PP.Locale.Current() == "fr")
    group = model and model.talents and model.talents.active or 1
    -- What the body shows (the owner's rules): reopened, the equipment (Hide
    -- resets it); the equipment stays the equipment; a tree stays the same
    -- tree for the same class, else goes to the group's primary tree (the
    -- first on a tie), or to the equipment without one to draw (Draw).
    tip = nil
    if view == "tree" and not sameClass then
        local g = model and model.talents and model.talents.groups[group]
        treeIndex = g and g.primary or 1
    end
    token = token + 1
    redrawQueued = false
    listen(true)
    -- The pack expiring while it is open closes it (30 days, Armory.TTL). A
    -- timer can't be taken back: one per deadline, not one per character shown.
    local d = PP.Armory.Data()
    local at = d and type(d.built) == "number" and d.built + PP.Armory.TTL + 1 or nil
    if at and at ~= expiryAt then
        expiryAt = at
        C_Timer.After(math.max(1, at - time()), function()
            if expiryAt ~= at then return end
            expiryAt = nil
            Drawer.Refresh()                    -- nothing when it is shut
        end)
    end
    anchor()
    if not was then dock.SetX(hidden()) end
    dock.clip:Show()
    watch()
    dock.Slide(0)
    Drawer.Draw()
    markRows()
    return true
end

-- A row's click: its character's sheet, or closed when it is already shown.
function Drawer.Toggle(el)
    if Drawer.IsSelected(el) then
        Drawer.Hide(true)
        return true
    end
    return Drawer.ShowCharacter(el)
end

local function isFrench() return PP.Locale.Current() == "fr" end

-- The language changed: the trees' names and every text again, on the same
-- group.
function Drawer.Relocalize()
    if not (Drawer.IsShown() and selected) then return end
    model = PP.ArmorySheet.Model(entryOf(selected), PP.Armory.Definitions(),
                                 selected.char.classToken, isFrench())
    if not (model and model.talents and model.talents.groups[group]) then
        group = model and model.talents and model.talents.active or 1
    end
    Drawer.Draw()
end

function Drawer.ShowGroup(i)
    if not (model and model.talents and model.talents.groups[i]) then return end
    group = i
    Drawer.Draw()
end
function Drawer.Group() return group end

-- The tooltip is one of the drawer's: an item's or a tree's.
function Drawer.OwnsTooltip()
    local owner = GameTooltip:GetOwner()
    if owner == nil then return false end
    for _, r in ipairs(rows) do if r == owner then return true end end
    for _, b in ipairs(treeButtons) do if b == owner then return true end end
    if talentView then
        for _, b in ipairs(talentView.buttons) do if b == owner then return true end end
    end
    return false
end

-- Closed: sliding (its close button, the same row) or at once. The selection,
-- the tooltip and the pending redraws go with it.
function Drawer.Hide(animated)
    if not dock then return end
    token = token + 1
    redrawQueued = false
    local was = dock.clip:IsShown()
    selected, model, tip = nil, nil, nil
    view = "gear"
    pendingItems, pendingSpells = {}, {}
    listen(false)
    if was and Drawer.OwnsTooltip() then GameTooltip:Hide() end
    local function finish()
        dock.StopSlide()
        dock.clip:Hide()
        dock.Forget()
        giveBack()
    end
    if animated and was then dock.Slide(hidden(), finish) else finish() end
    if was then markRows() end
end

-- The roster or the pack changed: the inspected member gone, or the pack no
-- longer shown, closes it; else it is drawn again.
function Drawer.Refresh()
    if not Drawer.IsShown() or not selected or selected.demo then return end
    if not Drawer.On() then return Drawer.Hide() end
    local m = PP.Roster.Model()
    local p = m and m.personOf and m.personOf[selected.guid]
    if not p then return Drawer.Hide() end
    -- A read rebuilds the records: the header reads this one's, so a race,
    -- level, rank or team learned since shows at once, the view kept (Codex
    -- on #140).
    local c
    if p.main.guid == selected.guid then c = p.main end
    for _, a in ipairs(p.alts) do if a.guid == selected.guid then c = a end end
    -- The row the directory now shows it on, so the same row still closes it
    -- and keeps its gold (Codex on #140): a search's "char" stays one; in
    -- the tree, a main is its person's row, an alt its "alt" row.
    local kind = selected.el.kind == "char" and "char" or (c == p.main and "person" or "alt")
    local el = kind == "person" and { kind = "person", person = p } or { kind = kind, char = c, person = p }
    local key = keyOf(el)
    local moved = key ~= selected.key
    selected.char, selected.el, selected.key = c, el, key
    -- The list redrew before us (its listener runs first): its rows were
    -- marked for the old key, so a new one marks them again (Codex on #140).
    if moved then markRows() end
    Drawer.Draw()
end

-- The switch (Options): off ends it at once.
function Drawer.Toggled()
    if not Drawer.On() and not (selected and selected.demo) then Drawer.Hide() end
    if PP.Annuaire.Panel() then PP.Annuaire.Refresh() end
end

PP.Roster.OnChange(function() Drawer.Refresh() end)

Drawer._test = {
    dock = function() return dock end,
    rows = function() return rows end,
    trees = function() return treeButtons end,
    model = function() return model end,
    view = function() return talentView end,
    pendingItems = function() return pendingItems end,
    reset = function()
        dock, host, selected, model, group = nil, nil, nil, nil, nil
        view, treeIndex, talentView, tip = "gear", nil, nil, nil
        carried, tabsWide = nil, 0
        rows, sections, treeButtons, pendingItems, pendingSpells = {}, {}, {}, {}, {}
        redrawQueued, token, expiryAt = false, 0, nil
        events:UnregisterAllEvents()
    end,
}
