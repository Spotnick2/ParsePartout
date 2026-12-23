-- OptionsKit.lua: the settings pages' widgets (#285, docs/OPTIONS.md section 3):
-- a page's header and scrolling body, titled panels, and the rows in them. What
-- a page holds stays in Options.lua.
--
-- Adapted from Buffy's Family/Settings.lua (github.com/Spotnick2/Buffy, commit
-- a2b27c9), MIT, Copyright (c) 2026 Spotnick2: its look, and its columns, which
-- place every row from the heights measured, so nothing is offset by hand. Ours
-- on top: every text is a locale key read again on each refresh (the language
-- changes while a page is open), and a row greys out while enabled() is false.
--
-- A text is a locale key, or a function returning the text itself (one with an
-- argument, one that depends on the state). A row's spec holds only what it uses:
--   name     its place in Kit.controls (the tests' handle)
--   text     its label;  note: a line under it, always visible, none when ""
--   tip      the explanation, in a tooltip, greyed out or not
--   get, set the setting, through PP.Settings;  enabled(), shown()
--   indent   under the setting it depends on
--   icon()   a picture before the label;  hover(owner): a tooltip of its own (a tick)

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local Kit = {}
PP.OptionsKit = Kit

Kit.refreshers = {}     -- run in order by Options.Refresh
Kit.controls = {}       -- Options puts its _test table here
Kit.INDENT = 28         -- a tick's label, and what hangs under it

local GOLD = { 1, 0.82, 0 }            -- Blizzard's section gold (NORMAL_FONT_COLOR)
local BRONZE = { 0.62, 0.49, 0.28 }    -- a panel's border and its row lines
local BOX = 24
local ROW = 34                         -- a row's least height
local PAD = 6                          -- above and under a row's text
local LABEL_ROOM = 160                 -- a label's least width beside its control
local RADIO_ART = "Interface\\Buttons\\UI-RadioButton"   -- 4 cells: normal, checked, highlight, pushed

local function read(text)
    if type(text) == "function" then return text() or "" end
    return text and PP.L(text) or ""
end
local function onRefresh(fn) Kit.refreshers[#Kit.refreshers + 1] = fn end
local function usable(spec) return not spec.enabled or spec.enabled() == true end
local function keep(spec, w) if spec.name then Kit.controls[spec.name] = w end end

-- The height a font string needs at a width; 0 with no text.
local function height(fs, width)
    fs:SetWidth(math.max(1, width))
    if (fs:GetText() or "") == "" then return 0 end
    return math.ceil(fs:GetStringHeight() or 0)
end

local function fontString(parent, font)
    local fs = parent:CreateFontString(nil, "ARTWORK", font)
    fs:SetJustifyH("LEFT")
    return fs
end

-- The tooltip over `owner`: the row's label, then its explanation. Hooked,
-- never set: a template's own hover stays. A dropdown whose choice is cut
-- shows it whole in this same tooltip, which ours replaces: `choice` is its
-- font string, and the whole choice comes first. A button keeps its hover while
-- greyed out only when its maker says so (SetMotionScriptsWhileDisabled).
local function tooltip(owner, spec, choice)
    if spec.hover then
        owner:HookScript("OnEnter", spec.hover)
        owner:HookScript("OnLeave", function() GameTooltip:Hide() end)
        return
    end
    if not spec.tip then return end
    owner:HookScript("OnEnter", function(self)
        local tip = read(spec.tip)
        if tip == "" then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(read(spec.text), 1, 0.82, 0, 1, true)
        if choice and choice:IsTruncated() then GameTooltip:AddLine(choice:GetText(), 1, 1, 1, true) end
        GameTooltip:AddLine(tip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    owner:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

--------------------------------------------------------------------------------
-- Columns and panels
--------------------------------------------------------------------------------

-- A column: rows stacked top-down, placed again for a width. Each is
-- { region, height = number or function(width), gap, indent, shown }.
local Column = {}
Column.__index = Column

function Column:Add(region, h, opts)
    opts = opts or {}
    self.items[#self.items + 1] = { region = region, height = h, gap = opts.gap or 6,
        indent = opts.indent or 0, shown = opts.shown }
    return region
end

-- Places the shown rows, hides the others, returns the height used.
function Column:Layout(width)
    local y, last = 0, nil
    for _, item in ipairs(self.items) do
        local r = item.region
        item.placed = not item.shown or item.shown() == true
        if item.placed then
            local w = width - item.indent
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", self.frame, "TOPLEFT", item.indent, -y)
            r:SetWidth(w)
            r:Show()
            local h = item.height
            if type(h) == "function" then h = h(w) end
            r:SetHeight(math.max(1, h))
            item.top, item.bottom = y, y + h
            y = y + h + item.gap
            last = item
        else
            r:Hide()
        end
    end
    -- It ends at its last row: the gap after it would only bring a scroll bar.
    if last then y = last.bottom end
    self.frame:SetSize(width, math.max(1, y))
    return y
end

local function column(parent, meta)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(1, 1)
    return setmetatable({ frame = frame, items = {} }, meta or Column)
end

-- A panel's column: no gap between its rows (each has its own spacing), a faint
-- line between two.
local Panel = setmetatable({}, { __index = Column })
Panel.__index = Panel
function Panel:Add(region, h, opts)
    opts = opts or {}
    Column.Add(self, region, h, { gap = 0, indent = opts.indent, shown = opts.shown })
    local line = self.frame:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetColorTexture(BRONZE[1], BRONZE[2], BRONZE[3], 0.22)
    line:Hide()
    self.items[#self.items].line = opts.line ~= false and line or nil
    return region
end

local function border(box)
    local fill = box:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints(box)
    fill:SetColorTexture(0, 0, 0, 0.35)
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = box:CreateTexture(nil, "BORDER")
        t:SetColorTexture(BRONZE[1], BRONZE[2], BRONZE[3], 0.55)
        local flat = side == "TOP" or side == "BOTTOM"
        if flat then t:SetHeight(1) else t:SetWidth(1) end
        local from = flat and side .. "LEFT" or "TOP" .. side
        local to = flat and side .. "RIGHT" or "BOTTOM" .. side
        t:SetPoint(from, box, from, 0, 0)
        t:SetPoint(to, box, to, 0, 0)
    end
end

local PANEL_X, PANEL_Y = 12, 4
-- A titled panel in `col`: a section title with a gold line to the edge, then a
-- dark box edged in bronze. Returns the box's column. opts: shown; icon(), a
-- picture before the title; button, { text, click, shown }, at the title's right,
-- under it when they don't both fit.
function Kit.Panel(col, title, opts)
    opts = opts or {}
    local head = CreateFrame("Frame", nil, col.frame)
    local text = fontString(head, "GameFontNormalLarge")
    text:SetPoint("TOPLEFT", head, "TOPLEFT", 0, -4)
    local rule = head:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.6)
    rule:SetHeight(1)
    onRefresh(function() text:SetText(read(title)) end)
    local icon, button = nil, opts.button and CreateFrame("Button", nil, head, "UIPanelButtonTemplate")
    if opts.icon then
        icon = head:CreateTexture(nil, "ARTWORK")
        icon:SetSize(20, 20)
        icon:SetPoint("TOPLEFT", head, "TOPLEFT", 0, 0)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        onRefresh(function()
            icon:SetTexture(opts.icon())
            icon:SetShown(opts.icon() ~= nil)
        end)
    end
    if button then
        button:SetScript("OnClick", opts.button.click)
        onRefresh(function()
            button:SetText(read(opts.button.text))
            button:SetShown(opts.button.shown() == true)
        end)
    end
    col:Add(head, function(w)
        text:SetWidth(0)
        local natural = math.ceil(text:GetUnboundedStringWidth() or 0)
        local x = icon and icon:IsShown() and 26 or 0
        text:SetPoint("TOPLEFT", head, "TOPLEFT", x, -4)
        local wide, under = 0, false
        if button and button:IsShown() then
            wide = math.min(w, math.ceil(button:GetTextWidth() or 0) + 32)
            under = x + natural + 10 + wide > w
        end
        local room = w - x - natural - 10 - (wide > 0 and not under and wide + 10 or 0)
        rule:SetShown(room > 20)
        rule:ClearAllPoints()
        rule:SetPoint("LEFT", head, "TOPLEFT", x + natural + 10, -12)
        rule:SetWidth(math.max(1, room))
        local h = height(text, math.min(w - x, natural + 2)) + 8
        if wide == 0 then return h end
        button:SetSize(wide, 22)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", head, "TOPLEFT", under and 0 or w - wide, under and -h or 0)
        return under and h + 24 or math.max(h, 24)
    end, { gap = 4, shown = opts.shown })

    local box = CreateFrame("Frame", nil, col.frame)
    border(box)
    local inner = column(box, Panel)
    inner.frame:SetPoint("TOPLEFT", box, "TOPLEFT", PANEL_X, -PANEL_Y)
    inner.title, inner.box, inner.button = text, box, button
    col:Add(box, function(w)
        local h = Column.Layout(inner, w - 2 * PANEL_X)
        local above = false
        for _, item in ipairs(inner.items) do
            if item.line then
                item.line:SetShown(item.placed and above)
                item.line:ClearAllPoints()
                item.line:SetPoint("TOPLEFT", inner.frame, "TOPLEFT", 0, -(item.top or 0))
                item.line:SetWidth(math.max(1, w - 2 * PANEL_X))
            end
            above = above or item.placed
        end
        return h + 2 * PANEL_Y
    end, { gap = 14, shown = opts.shown })
    return inner
end

-- Two columns side by side in `col` once it is `least` wide, else the second under
-- the first.
function Kit.Split(col, least)
    local holder = CreateFrame("Frame", nil, col.frame)
    local left, right = column(holder), column(holder)
    left.frame:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    col:Add(holder, function(w)
        local beside = w >= least
        local each = beside and math.floor((w - 16) / 2) or w
        local a, b = left:Layout(each), right:Layout(each)
        right.frame:ClearAllPoints()
        right.frame:SetPoint("TOPLEFT", holder, "TOPLEFT", beside and each + 16 or 0, beside and 0 or -(a + 14))
        return beside and math.max(a, b) or a + 14 + b
    end, { gap = 14 })
    return left, right
end

--------------------------------------------------------------------------------
-- Rows
--------------------------------------------------------------------------------

-- A visible text, wrapped. opts: font, indent, shown, line (false: no line above).
function Kit.Text(col, text, opts)
    opts = opts or {}
    local holder = CreateFrame("Frame", nil, col.frame)
    local fs = fontString(holder, opts.font or "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -PAD)
    onRefresh(function() fs:SetText(read(text)) end)
    col:Add(holder, function(w)
        local h = height(fs, w)
        return h > 0 and h + 2 * PAD or 0
    end, opts)
    return fs
end

-- A label and its note, whose fonts follow whether the row is usable.
local function words(holder, spec)
    local label = fontString(holder, "GameFontHighlight")
    local note = fontString(holder, "GameFontHighlightSmall")
    local function sync(on)
        label:SetFontObject(on and "GameFontHighlight" or "GameFontDisable")
        label:SetText(read(spec.text))
        note:SetText(read(spec.note))
    end
    -- At (x, top) in `width`: the height used, and the label's first line.
    local function measure(width)
        local h, n = height(label, width), height(note, width)
        return h + (n > 0 and n + 3 or 0), math.min(h, 14), h
    end
    local function place(x, top, labelHeight)
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", holder, "TOPLEFT", x, -top)
        note:ClearAllPoints()
        note:SetPoint("TOPLEFT", holder, "TOPLEFT", x, -(top + labelHeight + 3))
        note:SetShown((note:GetText() or "") ~= "")
    end
    return label, note, sync, measure, place
end

-- A tick in `parent`, which is its whole click target: the box's own hit area
-- is stretched over the space it is given, so the label, the note and the box
-- are one button, with one tooltip.
local function tick(parent, spec, inGrid)
    local box = API.SafeFrame("CheckButton", parent, "UICheckButtonTemplate", "text")
    if box.text then box.text:SetText("") end
    box:SetSize(BOX, BOX)
    box:SetMotionScriptsWhileDisabled(true)
    box:SetScript("OnClick", function(self) spec.set(self:GetChecked() == true) end)
    tooltip(box, spec)
    local label, note, sync, measure, place = words(parent, spec)
    box.label, box.note, box.tip = label, note, function() return read(spec.tip) end
    onRefresh(function()
        local on = usable(spec)
        box:SetChecked(spec.get() == true)
        box:SetEnabled(on)
        sync(on)
    end)
    -- In a grid, a cell comes and goes with its spec's shown() (a row's is the
    -- column's to place).
    if inGrid and spec.shown then
        onRefresh(function()
            local there = spec.shown() == true
            box:SetShown(there)
            label:SetShown(there)
        end)
    end
    local lead, icon = Kit.INDENT, nil
    if spec.icon then
        lead = lead + 24
        icon = parent:CreateTexture(nil, "ARTWORK")
        icon:SetSize(18, 18)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        box.icon = icon
        onRefresh(function() icon:SetTexture(spec.icon()) end)
    end
    keep(spec, box)
    local t = { box = box }
    function t.Height(w)
        t.used, t.line, t.labelHeight = measure(w - lead)
        return math.max(ROW, t.used + 2 * PAD)
    end
    -- At (x, y) in the parent, w wide and h high, after Height(w).
    function t.Place(x, y, w, h)
        local top = y + math.floor((h - t.used) / 2)
        place(x + lead, top, t.labelHeight)
        if icon then
            icon:ClearAllPoints()
            icon:SetPoint("TOPLEFT", parent, "TOPLEFT", x + Kit.INDENT, -math.max(y, top + math.floor(t.line / 2) - 9))
        end
        local boxTop = math.max(y, top + math.floor(t.line / 2) - BOX / 2)
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -boxTop)
        box:SetHitRectInsets(0, -(w - BOX), -(boxTop - y), -(y + h - boxTop - BOX))
    end
    function t.Width()
        return lead + math.ceil(label:GetUnboundedStringWidth() or 0)
    end
    return t
end

-- A tick's row. Returns the check button, with its label, its note and tip().
function Kit.Check(col, spec)
    local holder = CreateFrame("Frame", nil, col.frame)
    local t = tick(holder, spec)
    col:Add(holder, function(w)
        local h = t.Height(w)
        t.Place(0, 0, w, h)
        return h
    end, spec)
    return t.box
end

-- Ticks side by side: opts.columns at most, fewer when a label wouldn't fit. One
-- whose shown() is false leaves its place to the next.
function Kit.Grid(col, specs, opts)
    local holder = CreateFrame("Frame", nil, col.frame)
    local cells = {}
    for i, spec in ipairs(specs) do cells[i] = tick(holder, spec, true) end
    col:Add(holder, function(w)
        local there = {}
        for _, t in ipairs(cells) do if t.box:IsShown() then there[#there + 1] = t end end
        local widest = 1
        for _, t in ipairs(there) do widest = math.max(widest, t.Width() + 8) end
        local columns = math.max(1, math.min(opts.columns, math.floor(w / widest)))
        local cell = math.floor(w / columns)
        local y = 0
        for first = 1, #there, columns do
            local last, h = math.min(first + columns - 1, #there), 0
            for i = first, last do h = math.max(h, there[i].Height(cell)) end
            for i = first, last do there[i].Place((i - first) * cell, y, cell, h) end
            y = y + h
        end
        return y
    end, opts)
    return cells
end

-- Buttons side by side, each as wide as its text wants; one that doesn't fit goes
-- to the next line. Specs: name, text, click. opts.before: a widget with its own
-- size, placed before them (a field); opts.pad: room above and under.
function Kit.Buttons(col, specs, opts)
    local holder = CreateFrame("Frame", nil, col.frame)
    local list = {}
    for i, spec in ipairs(specs) do
        local b = CreateFrame("Button", nil, holder, "UIPanelButtonTemplate")
        b:SetScript("OnClick", spec.click)
        onRefresh(function() b:SetText(read(spec.text)) end)
        keep(spec, b)
        list[i] = b
    end
    opts = opts or { gap = 12 }
    local pad = opts.pad or 0
    if opts.before then opts.before:SetParent(holder) end
    col:Add(holder, function(w)
        local x, y = 0, pad
        if opts.before then
            opts.before:ClearAllPoints()
            opts.before:SetPoint("TOPLEFT", holder, "TOPLEFT", 6, -(y + 1))    -- InputBoxTemplate's left end sticks out
            x = 6 + opts.before:GetWidth() + 8
        end
        for _, b in ipairs(list) do
            local wide = math.min(w, math.max(120, math.ceil(b:GetTextWidth() or 0) + 32))
            if x > 0 and x + wide > w then x, y = 0, y + 28 end
            b:SetSize(wide, 22)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", holder, "TOPLEFT", x, -y)
            x = x + wide + 8
        end
        return y + 22 + pad
    end, opts)
    return list
end

-- Whether a control goes beside its label: what is left of `w` holds the label on
-- one line, or enough of it to wrap.
local function fitsBeside(label, w, control)
    return w - control - 12 >= math.min(LABEL_ROOM, math.ceil(label:GetUnboundedStringWidth() or 0))
end

-- A labelled round button: UIRadioButtonTemplate when the client has it (its
-- own label, rb.text, takes the text), else the client's own radio art and a
-- label of ours. Returns the button and its label.
function Kit.RadioButton(parent)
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

-- Without the client's dropdown: the label, then a round button a choice.
local function radios(col, spec)
    local holder = CreateFrame("Frame", nil, col.frame)
    local _, _, sync, measure, place = words(holder, spec)
    local group = {}
    for i, c in ipairs(spec.choices) do
        local rb, fs = Kit.RadioButton(holder)
        rb.value, rb.label = c[1], fs
        rb:SetScript("OnClick", function()
            if usable(spec) then spec.set(c[1]) end
            PP.Options.Refresh()      -- a refused choice snaps back
        end)
        rb:SetMotionScriptsWhileDisabled(true)
        tooltip(rb, spec)
        group[i] = rb
    end
    onRefresh(function()
        local on, now = usable(spec), spec.get()
        sync(on)
        for i, rb in ipairs(group) do
            rb:SetChecked(rb.value == now)
            rb:SetEnabled(on)
            rb.label:SetText(read(spec.choices[i][2]))
        end
    end)
    keep(spec, group)
    col:Add(holder, function(w)
        local used, _, labelHeight = measure(w)
        place(0, PAD, labelHeight)
        for i, rb in ipairs(group) do
            rb:ClearAllPoints()
            rb:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -(PAD + used + 4 + (i - 1) * 20))
        end
        return used + 2 * PAD + 4 + #group * 20
    end, spec)
    return group
end

-- A number: the game's slider with an arrow at each end, its value at its right.
-- spec.range: min, max, step; spec.format(v): the value's text. Only the player's
-- own move writes: a refresh puts it back on get(), greyed out or not.
function Kit.Slider(col, spec)
    local holder = CreateFrame("Frame", nil, col.frame)
    local label, _, sync, measure, place = words(holder, spec)
    local value = fontString(holder, "GameFontHighlight")
    local range, format = spec.range, spec.format or tostring
    local s = CreateFrame("Frame", nil, holder, "MinimalSliderWithSteppersTemplate")
    s.label, s.value = label, value
    -- Its fourth argument is how many steps there are, not how long one is.
    s:Init(spec.get(), range.min, range.max, (range.max - range.min) / range.step)
    local quiet = false
    s:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, v)
        if quiet or not usable(spec) then return end
        spec.set(range.min + math.floor((v - range.min) / range.step + 0.5) * range.step)
    end, holder)
    onRefresh(function()
        local on = usable(spec)
        quiet = true
        s:SetValue(spec.get())
        quiet = false
        s:SetEnabled(on)
        sync(on)
        value:SetText(format(spec.get()))
        value:SetFontObject(on and "GameFontHighlight" or "GameFontDisable")
    end)
    keep(spec, s)
    col:Add(holder, function(w)
        local number = 44
        local wide = math.min(150, w - number)
        local beside = fitsBeside(label, w, wide + number)
        local used, _, labelHeight = measure(beside and w - wide - number - 12 or w)
        s:SetSize(wide, 20)
        s:ClearAllPoints()
        value:ClearAllPoints()
        local x, y, h = 0, PAD + used + 2, used + 2 * PAD + 22
        if beside then
            h = math.max(ROW, used + 2 * PAD)
            x, y = w - wide - number, math.floor((h - 20) / 2)
            place(0, math.floor((h - used) / 2), labelHeight)
        else
            place(0, PAD, labelHeight)
        end
        s:SetPoint("TOPLEFT", holder, "TOPLEFT", x, -y)
        value:SetPoint("TOPLEFT", holder, "TOPLEFT", x + wide + 4, -(y + 3))
        return h
    end, spec)
    return s
end

-- A dropdown of spec.choices, { value, text } each, its label on the left, under
-- it when the panel is too narrow. spec.width: 160 by default.
--
-- Its menu is never rebuilt while it is open: nearly every setter refreshes the
-- pages at once, from inside the menu's own click, and a roster read can while
-- the player is choosing. The rebuild waits for the menu to close, then a frame.
function Kit.Dropdown(col, spec)
    if not PP.Annuaire.Template("WowStyle1DropdownTemplate", nil) then return radios(col, spec) end
    local holder = CreateFrame("Frame", nil, col.frame)
    local label, note, sync, measure, place = words(holder, spec)
    local dd = CreateFrame("DropdownButton", nil, holder, "WowStyle1DropdownTemplate")
    dd.label, dd.note, dd.tip = label, note, function() return read(spec.tip) end
    dd:SetupMenu(function(_, root)
        for _, c in ipairs(spec.choices) do
            -- Nothing returned: the menu reads a truthy answer as an instruction
            -- and stays open, and many setters return true.
            root:CreateRadio(read(c[2]), function() return spec.get() == c[1] end, function()
                if usable(spec) then spec.set(c[1]) end
            end)
        end
    end)
    local stale = false
    dd:RegisterCallback("OnMenuClose", function()
        C_Timer.After(0, function()
            if not stale or dd:IsMenuOpen() then return end
            stale = false
            dd:GenerateMenu()
        end)
    end, holder)
    onRefresh(function()
        local on = usable(spec)
        sync(on)
        dd:SetEnabled(on)
        if not dd:IsMenuOpen() then return dd:GenerateMenu() end
        stale = true
        if not on or spec.shown and spec.shown() ~= true then dd:CloseMenu() end
    end)
    -- The label takes the mouse for the same tooltip.
    holder:EnableMouse(true)
    tooltip(holder, spec)
    dd:SetMotionScriptsWhileDisabled(true)
    tooltip(dd, spec, dd.Text)
    keep(spec, dd)
    col:Add(holder, function(w)
        local wide = math.min(spec.width or 160, w)
        local beside = fitsBeside(label, w, wide)
        local used, _, labelHeight = measure(beside and w - wide - 12 or w)
        dd:SetSize(wide, 25)
        dd:ClearAllPoints()
        if beside then
            local h = math.max(ROW + 4, used + 2 * PAD)
            place(0, math.floor((h - used) / 2), labelHeight)
            dd:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
            return h
        end
        place(0, PAD, labelHeight)
        dd:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -(PAD + used + 4))
        return used + 2 * PAD + 4 + 25
    end, spec)
    return dd
end

--------------------------------------------------------------------------------
-- A page
--------------------------------------------------------------------------------

Kit.LOGO = "Interface\\AddOns\\ParsePartout\\Media\\BankCrest"   -- the emblem, transparent
local SIDE, BAR, FOOT = 16, 36, 12
local WIDTH = 640           -- until the canvas has its size

-- Dresses `frame`, a Settings canvas: the emblem, the title (nil on the main
-- page: the addon's name alone) and a sentence, then
-- a body that scrolls, its bar there only when it runs past the page. Returns
-- the body's column. frame.Relayout() places everything again: Options calls it
-- on each show and refresh.
function Kit.Page(frame, title, sub)
    -- Darker, so the world behind the Settings window doesn't show through the text.
    local backing = frame:CreateTexture(nil, "BACKGROUND")
    backing:SetAllPoints(frame)
    backing:SetColorTexture(0, 0, 0, 0.45)
    local logo = frame:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(Kit.LOGO)
    logo:SetSize(48, 48)
    logo:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -8)
    local name = fontString(frame, "GameFontNormalHuge")
    name:SetPoint("TOPLEFT", frame, "TOPLEFT", 72, -12)
    local line = fontString(frame, "GameFontHighlight")
    onRefresh(function()
        name:SetText(title and "Parse Partout \226\128\147 " .. read(title) or "Parse Partout")
        line:SetText(read(sub))
    end)

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll.scrollBarHideable = true     -- ScrollFrame_OnScrollRangeChanged hides it at a zero range
    scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -BAR, FOOT)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    local body = column(content)
    body.frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    frame.scroll, frame.content, frame.body, frame.title, frame.sub = scroll, content, body, name, line

    function frame.Relayout()
        local w = frame:GetWidth()
        if type(w) ~= "number" or w < 100 then w = WIDTH end
        local top = 12 + height(name, w - 72 - SIDE) + 4
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", frame, "TOPLEFT", 72, -top)
        top = math.max(64, top + height(line, w - 72 - SIDE) + 8)
        scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", SIDE, -top)
        local inner = w - SIDE - BAR
        local h = body:Layout(inner) + 8
        content:SetSize(inner, h)
        -- The template shows its bar before scrollBarHideable is set, and a range
        -- that stays 0 never hides it: decided here too. A page that got shorter
        -- comes back within itself.
        local view = frame:GetHeight()
        if type(view) ~= "number" or view <= 0 then return end
        local past = math.max(0, h - (view - top - FOOT))
        if scroll.ScrollBar then scroll.ScrollBar:SetShown(past > 0) end
        if scroll:GetVerticalScroll() > past then scroll:SetVerticalScroll(past) end
    end
    return body
end
