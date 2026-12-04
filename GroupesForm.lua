-- GroupesForm.lua: the group board's two forms (#6; docs/GROUPES.md, V3):
--   - Publier une annonce (and Modifier, Republier): the activity, the
--     group's members with their roles (guessed from the class, dotted, until
--     the leader confirms one), the roles wanted (a suggestion from the
--     instance and the group, capped at the free spots; a value the leader
--     set is kept and marked), the note, and a preview drawn by the browsing
--     row's own code. It replaces the list while open.
--   - Me rendre disponible: a compact panel above the footer (activity,
--     optional instance, the class's roles, a note); the list stays.
-- Both act through the core (List, Edit, RaiseFlag) and say why it refused.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Groupes = PP.Groupes
local L = PP.L
local GroupesForm = {}
PP.GroupesForm = GroupesForm

GroupesForm.TEMPLATE = { d = { t = 1, h = 1, d = 3 }, r = { t = 4, h = 8, d = 28 }, a = { t = 0, h = 0, d = 0 } }
GroupesForm.ANY_FREE = 10        -- the free spots assumed for an activity without capacity
GroupesForm.CATEGORIES = { d = { 2 }, r = { 114 }, a = { 116, 118, 120 } }
GroupesForm.FOOTER_H = 34
GroupesForm.AVAIL_H = 160         -- the availability panel and its footer

local P = function() return PP.GroupesPanel end
local esc = function(s) return PP.Annuaire.Esc(s) end

-- Characters, as the client counts them (EditBox:SetMaxLetters): the bytes
-- that start one. Never cut inside a character, whatever the accents.
function GroupesForm.Letters(s)
    if type(s) ~= "string" then return 0 end
    local n = 0
    for i = 1, #s do
        local b = s:byte(i)
        if b < 0x80 or b >= 0xC0 then n = n + 1 end
    end
    return n
end
function GroupesForm.LimitLetters(box, max) box:SetMaxLetters(max) end

--------------------------------------------------------------------------------
-- Activities to choose from
--------------------------------------------------------------------------------

-- A kind's activities, as Blizzard's Listing page lists them (its level
-- filter when it has one), by the finder's order then name.
function GroupesForm.Activities(kind)
    local out, seen = {}, {}
    local lfg = rawget(_G, "C_LFGList")
    local filtered = rawget(_G, "LFGUtil_GetFilteredActivities")
    for _, cat in ipairs(GroupesForm.CATEGORIES[kind] or {}) do
        local ok, list = false, nil
        if type(filtered) == "function" then ok, list = pcall(filtered, cat) end
        if (not ok or type(list) ~= "table") and type(lfg) == "table" and type(lfg.GetAvailableActivities) == "function" then
            ok, list = pcall(lfg.GetAvailableActivities, cat)
        end
        if ok and type(list) == "table" then
            for _, id in ipairs(list) do
                local a = not seen[id] and P().Activity(id)
                if a then
                    seen[id] = true
                    local okI, info = pcall(lfg.GetActivityInfoTable, id)
                    out[#out + 1] = { id = id, name = a.name, order = okI and type(info) == "table" and info.orderIndex or 0 }
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.name < b.name
    end)
    return out
end

--------------------------------------------------------------------------------
-- The roles wanted: a suggestion, and what the leader set
--------------------------------------------------------------------------------

local function total(n) return (n.t or 0) + (n.h or 0) + (n.d or 0) end

-- The template for the kind minus the members' roles, trimmed (damage, then
-- healer, then tank) to the free spots.
function GroupesForm.Suggest(kind, have, free)
    local tpl = GroupesForm.TEMPLATE[kind] or GroupesForm.TEMPLATE.a
    local need = {}
    for _, r in ipairs({ "t", "h", "d" }) do need[r] = math.max(0, tpl[r] - (have[r] or 0)) end
    local n = total(need)
    for _, r in ipairs({ "d", "h", "t" }) do
        while n > free and need[r] > 0 do need[r] = need[r] - 1; n = n - 1 end
    end
    return need
end

-- The roles wanted: the leader's values kept, the suggestion's trimmed
-- around them. { need, manual = { [r] = true }, total, free, over }.
function GroupesForm.Need(kind, have, free, manual)
    local sug = GroupesForm.Suggest(kind, have, free)
    local need, isMan = {}, {}
    for _, r in ipairs({ "t", "h", "d" }) do
        isMan[r] = manual and manual[r] ~= nil or false
        need[r] = isMan[r] and manual[r] or sug[r]
    end
    local n = total(need)
    for _, r in ipairs({ "d", "h", "t" }) do
        while n > free and not isMan[r] and need[r] > 0 do need[r] = need[r] - 1; n = n - 1 end
    end
    -- differs: what Rétablir les rôles suggérés would change.
    local differs = need.t ~= sug.t or need.h ~= sug.h or need.d ~= sug.d
    return { need = need, manual = isMan, total = n, free = free, over = math.max(0, n - free),
             anyManual = isMan.t or isMan.h or isMan.d, differs = differs }
end

--------------------------------------------------------------------------------
-- State
--------------------------------------------------------------------------------

local form = {}          -- the publish form's
local avail = {}         -- the availability panel's
local memberRoles = {}   -- [guid] = role the leader confirmed, for the session
local ui                 -- the frames
local cur                -- { src, m, me } of the last draw

local function classRoles(token) return P().ClassRoles(token) end
local function firstRole(set)
    for _, r in ipairs({ "t", "h", "d" }) do if set[r] then return r end end
    return "d"
end

-- Each member's role: the player's (their preference, else their class's
-- first), a role the leader confirmed, else a guess from the class.
function GroupesForm.MemberRole(mem, me)
    local roles = mem.me and me.classRoles or classRoles(mem.classToken)
    if mem.me then
        local pref = P().Preference(me.guid)
        if pref and roles[pref] then return pref, true, roles end
        return firstRole(roles), true, roles
    end
    local set = mem.guid and memberRoles[mem.guid]
    if set and roles[set] then return set, true, roles end
    return firstRole(roles), false, roles
end

-- Opens the publish form: a new listing, the live one (edit), or the ended
-- one's draft (Republier).
function GroupesForm.OpenPublish(editing, draft)
    local src = PP.GroupesLive.Source()
    local c = src.core()
    if not c then return end
    local m = c.Model()
    form = { editing = editing, manual = {}, error = nil }
    if editing and m.mine and not m.mine.ended then
        local mine = m.mine
        form.kind, form.activity, form.minLevel, form.note = mine.kind, mine.activity, mine.minLevel, mine.note or ""
        form.manual = { t = mine.need.t, h = mine.need.h, d = mine.need.d }
    elseif draft then
        form.kind, form.activity, form.minLevel, form.note = draft.kind, draft.activity, draft.minLevel, draft.note or ""
        form.restored = true
    else
        form.kind, form.note = "d", ""
    end
    if form.activity == nil then
        local list = GroupesForm.Activities(form.kind)
        form.activity = list[1] and list[1].id or 0
    end
    P().SetMode("publish")
end

function GroupesForm.OpenAvail(editing)
    local src = PP.GroupesLive.Source()
    local c = src.core()
    if not c then return end
    local m = c.Model()
    local me = P().MeFor(src, m)
    avail = { editing = editing, error = nil }
    local f = editing and m.myFlag and not m.myFlag.ended and m.myFlag or nil
    if f then
        avail.kind, avail.activity, avail.note = f.kind, f.activity or 0, f.note or ""
        avail.roles = {}
        for r in (f.roles or ""):gmatch("[thd]") do avail.roles[r] = true end
    else
        avail.kind, avail.activity, avail.note = "d", 0, ""
        avail.roles = {}
        local pref = P().Preference(me.guid)
        if pref and me.classRoles[pref] then avail.roles[pref] = true
        else for r in pairs(me.classRoles) do avail.roles[r] = true end end
    end
    P().SetMode("avail")
end

function GroupesForm.Close()
    form, avail = {}, {}
    P().SetMode("browse")
end

--------------------------------------------------------------------------------
-- Frames
--------------------------------------------------------------------------------

local function font(parent, object, justify) return P().Font(parent, object, justify) end
local function styled(parent, key, justify) return P().Styled(parent, key, justify) end
local function button(parent, w, h, fn) return P().Button(parent, w, h, fn) end

-- The form's measurements, beside the panel's STYLE: every block's height
-- and the gaps between them, from which Y() stacks the form.
GroupesForm.LAYOUT = {
    labelX = 6, fieldX = 132,    -- a field's label, and where its control starts
    boxX = 9,                    -- a full-width edit box (its own border reaches 5 left of it)
    secH = 21,                   -- a section's title and its line, down to its content
    secLine = 17,                -- the line, under its title
    secGap = 5,                  -- between a section's last line and the next title
    lineGap = 3,                 -- between two lines of one section
    kindH = 16, minH = 22,       -- (the instance's line: the thumbnail's height)
    reset = 26, resetIcon = 13,  -- the minimum level's reset: the finder's refresh button, smaller
    chipH = 22, chipGap = 4, chipPad = 3, chipNameGap = 2,
    chipIcon = 14, chipRole = 16, chipMark = 18,   -- class icon; role icon on its mark
    needHitW = 110,              -- the "4/4 attribuées" counter's tooltip area, from its right
    gridHeadH = 14, stepperH = 22, stepperGap = 2, statusH = 14,
    haveX = 214,                 -- the Dans le groupe column's centre
    stepper = { button = 26, value = 28, gap = 2 },
    markW = 12,                  -- right of the steppers: the gold dot of a value set by hand
    linkIcon = 12,               -- the reset link's icon
    noteH = 22,
    previewHeadH = 18, preview = 4,  -- the preview's heading; its frame, around its row
    footGap = 8,                 -- at least this between the preview and the footer's buttons
}
local LY = GroupesForm.LAYOUT
GroupesForm.WIDTH = 438          -- the form's, before the client has laid it out
GroupesForm.HEIGHT = 410         -- the finder's content (512) less the band and the footer
GroupesForm.REFRESH = "Interface\\Buttons\\UI-RefreshButton"   -- the finder's own refresh icon
GroupesForm.SQUARE = { up = "Interface\\Buttons\\UI-SquareButton-Up", down = "Interface\\Buttons\\UI-SquareButton-Down",
                       disabled = "Interface\\Buttons\\UI-SquareButton-Disabled",
                       highlight = "Interface\\Buttons\\UI-Common-MouseHilight" }
GroupesForm.UNKNOWN_ICON = 134400   -- INV_Misc_QuestionMark: a member whose class can't be read

-- Where each block of the publish form starts (its top, from the form's),
-- one under the other.
function GroupesForm.Y()
    local y, at = 0, {}
    local function block(key, h, gap) at[key] = y; y = y - h - (gap or 0) end
    local stack = 3 * LY.stepperH + 2 * LY.stepperGap
    block("activity", LY.secH)
    block("kind", LY.kindH, LY.lineGap)
    block("inst", P().STYLE.thumb.h, LY.lineGap)
    block("min", LY.minH, LY.secGap)
    block("group", LY.secH)
    block("chips", LY.chipH, LY.secGap)
    block("need", LY.secH)
    block("gridHead", LY.gridHeadH)
    block("grid", stack, LY.lineGap)
    block("status", LY.statusH, LY.secGap)
    block("note", LY.secH)
    block("noteBox", LY.noteH, LY.secGap)
    block("preview", LY.previewHeadH)
    block("previewBox", P().H.listing + 2 * LY.preview)
    at.bottom = y
    return at
end

local function section(parent, y, key)
    local t = styled(parent, "section", "LEFT")
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, y)
    local line = parent:CreateTexture(nil, "BORDER")
    line:SetColorTexture(0.79, 0.64, 0.29, 0.35)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", 2, y - LY.secLine)
    line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -2, y - LY.secLine)
    local right = styled(parent, "text", "RIGHT")
    right:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, y - 2)
    return { title = t, right = right, key = key }
end

local function dropdown(parent, w, items, isSelected, select)
    local tpl = PP.Annuaire.Template("WowStyle1DropdownTemplate", "UIPanelButtonTemplate")
    local dd = CreateFrame(tpl == "UIPanelButtonTemplate" and "Button" or "DropdownButton", nil, parent, tpl)
    dd:SetSize(w, 22)
    if tpl == "WowStyle1DropdownTemplate" then
        dd:SetupMenu(function(_, root)
            for _, it in ipairs(items()) do
                root:CreateRadio(it.text, function() return isSelected(it.value) end, function() select(it.value) end)
            end
        end)
    else
        dd.cycles = true
        dd:SetScript("OnClick", function()
            local list = items()
            for i, it in ipairs(list) do
                if isSelected(it.value) then select(list[i % #list + 1].value); return end
            end
            if list[1] then select(list[1].value) end
        end)
    end
    dd.items, dd.isSelected = items, isSelected
    return dd
end
local function ddText(dd)
    if dd.cycles then
        for _, it in ipairs(dd.items()) do if dd.isSelected(it.value) then dd:SetText(it.text) end end
    elseif dd.GenerateMenu then
        dd:GenerateMenu()
    end
end

local function radio(parent, text, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UIRadioButtonTemplate")
    cb:SetSize(16, 16)
    cb.label = styled(cb, "text", "LEFT")
    cb.label:SetPoint("LEFT", cb, "RIGHT", 3, 0)
    cb:SetScript("OnClick", onClick)
    return cb
end

-- A note's box: as wide as it is given, its letters counted at its right
-- end, a placeholder while empty.
local function noteBox(parent, max, placeholder, onChange)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetHeight(LY.noteH)
    box:SetAutoFocus(false)
    GroupesForm.LimitLetters(box, max)
    box.count = styled(parent, "hint", "RIGHT")
    box.count:SetWidth(44)
    box:SetScript("OnTextChanged", function(self, user)
        if user then onChange(self:GetText()) end
        self.count:SetText(GroupesForm.Letters(self:GetText()) .. "/" .. max)
        P().UpdatePlaceholder(self)
    end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    P().Placeholder(box, placeholder)
    return box
end
-- Places a note's box on a line: its label at x, the box to the right edge
-- less its counter.
local function placeNote(parent, box, label, y)
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", LY.labelX, y - 4)
    box.count:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, y - 5)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", LY.fieldX + 4, y)
    box:SetPoint("RIGHT", box.count, "LEFT", -8, 0)
end

local function setBox(box, text, max)
    if box:GetText() ~= text then box:SetText(text) end
    box.count:SetText(GroupesForm.Letters(text) .. "/" .. max)
    P().UpdatePlaceholder(box)
end

-- A gold text link after a small icon, white under the pointer (no band),
-- with its tooltip (self.tip).
local function iconLink(parent, icon, onClick)
    local b = P().Link(parent, onClick, true)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(LY.linkIcon, LY.linkIcon)
    b.icon:SetTexture(icon)
    b.icon:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.text:ClearAllPoints()
    b.text:SetPoint("LEFT", b.icon, "RIGHT", 3, 0)
    b:SetScript("OnEnter", function(self)
        self.text:SetTextColor(1, 1, 1)
        if self.tip then P().TipLines(self, self.tip) end
    end)
    b:SetScript("OnLeave", function(self)
        self.text:SetTextColor(unpack(P().STYLE.statusGold))
        GameTooltip:Hide()
    end)
    return b
end
local function iconLinkText(b, text)
    b.text:SetText(text)
    b:SetWidth(LY.linkIcon + 3 + (b.text:GetUnboundedStringWidth() or 0) + 4)
end

-- The finder's own square refresh button (its Browse page's), smaller:
-- greyed while there is nothing to reset, its tooltip shown all the same.
local function resetButton(parent, onClick)
    local Q = GroupesForm.SQUARE
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(LY.reset, LY.reset)
    b:SetNormalTexture(Q.up)
    b:SetPushedTexture(Q.down)
    b:SetDisabledTexture(Q.disabled)
    b:SetHighlightTexture(Q.highlight, "ADD")
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetSize(LY.resetIcon, LY.resetIcon)
    b.icon:SetTexture(GroupesForm.REFRESH)
    b.icon:SetPoint("CENTER", b, "CENTER", -1, 0)
    b:SetMotionScriptsWhileDisabled(true)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self) if self.tip then P().TipLines(self, self.tip) end end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end
local function resetEnabled(b, on)
    b:SetEnabled(on)
    b.icon:SetDesaturated(not on)
    b.icon:SetAlpha(on and 1 or 0.45)
end

local function buildPublish(page)
    local f = CreateFrame("Frame", nil, page)
    f:SetPoint("TOPLEFT", page, "TOPLEFT", 8, -(P().LIST_TOP + 2))
    f:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -8, GroupesForm.FOOTER_H + 6)
    f:Hide()
    local Y = GroupesForm.Y()
    f.measure = styled(f, "who", "LEFT"); f.measure:Hide()
    -- Activité: the kind, the instance with its thumbnail, the minimum level.
    f.secActivity = section(f, Y.activity)
    f.restored = f.secActivity.right
    f.kindLabel = styled(f, "status", "LEFT"); f.kindLabel:SetPoint("LEFT", f, "TOPLEFT", LY.labelX, Y.kind - LY.kindH / 2)
    f.kinds = {}
    for i, k in ipairs({ "d", "r", "a" }) do
        local rb = radio(f, "", function()
            if form.editing then return end
            form.kind, form.manual = k, {}
            local list = GroupesForm.Activities(k)
            form.activity = list[1] and list[1].id or 0
            form.minLevel = nil
            GroupesForm.Draw()
        end)
        rb.kind = k
        rb:SetPoint("TOPLEFT", f, "TOPLEFT", LY.fieldX + (i - 1) * 96, Y.kind)
        f.kinds[i] = rb
    end
    local thumbH = P().STYLE.thumb.h
    f.instLabel = styled(f, "status", "LEFT"); f.instLabel:SetPoint("LEFT", f, "TOPLEFT", LY.labelX, Y.inst - thumbH / 2)
    f.thumbBorder, f.thumb = P().Thumb(f)
    f.thumbBorder:SetPoint("TOPLEFT", f, "TOPLEFT", LY.fieldX, Y.inst)
    f.inst = dropdown(f, 220, function()
        local out = {}
        for _, a in ipairs(GroupesForm.Activities(form.kind)) do out[#out + 1] = { value = a.id, text = a.name } end
        if form.kind == "a" then table.insert(out, 1, { value = 0, text = L("GROUPS_NO_INSTANCE") }) end
        return out
    end, function(v) return form.activity == v end, function(v)
        form.activity, form.minLevel = v, nil
        GroupesForm.Draw()
    end)
    f.inst:SetPoint("LEFT", f.thumbBorder, "RIGHT", 10, 0)
    f.minLabel = styled(f, "status", "LEFT"); f.minLabel:SetPoint("LEFT", f, "TOPLEFT", LY.labelX, Y.min - LY.minH / 2)
    f.min = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.min:SetSize(32, LY.minH)
    f.min:SetAutoFocus(false)
    f.min:SetNumeric(true)
    f.min:SetMaxLetters(2)
    f.min:SetPoint("TOPLEFT", f, "TOPLEFT", LY.fieldX + 6, Y.min)
    f.min:SetScript("OnTextChanged", function(self, user)
        if user then form.minLevel = tonumber(self:GetText()) or 0; GroupesForm.Draw() end
    end)
    f.min:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.min:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    -- Beside it, back to the instance's minimum (its tooltip says which).
    f.minReset = resetButton(f, function() GroupesForm.ResetMinLevel() end)
    f.minReset:SetPoint("LEFT", f.min, "RIGHT", 4, 0)
    -- Votre groupe: one element per member, as wide as its name (11.3.3).
    f.secGroup = section(f, Y.group)
    f.chips = {}
    for i = 1, 5 do
        local chip = CreateFrame("Button", nil, f)
        chip:SetSize(84, LY.chipH)
        chip.bg = chip:CreateTexture(nil, "BACKGROUND"); chip.bg:SetAllPoints(chip); chip.bg:SetColorTexture(1, 1, 1, 0.06)
        chip.hl = chip:CreateTexture(nil, "HIGHLIGHT"); chip.hl:SetAllPoints(chip)
        chip.hl:SetTexture(PP.Annuaire.ART.highlight); chip.hl:SetBlendMode("ADD")
        chip.class = chip:CreateTexture(nil, "ARTWORK"); chip.class:SetSize(LY.chipIcon, LY.chipIcon)
        chip.class:SetPoint("LEFT", chip, "LEFT", LY.chipPad, 0)
        chip.name = styled(chip, "who", "LEFT")
        chip.name:SetPoint("LEFT", chip.class, "RIGHT", LY.chipNameGap, 0)
        chip.mark = chip:CreateTexture(nil, "BORDER"); chip.mark:SetSize(LY.chipMark, LY.chipMark)
        chip.mark:SetPoint("LEFT", chip.name, "RIGHT", LY.chipNameGap, 0)
        chip.role = chip:CreateTexture(nil, "ARTWORK"); chip.role:SetSize(LY.chipRole, LY.chipRole)
        chip.role:SetPoint("CENTER", chip.mark, "CENTER")
        chip:SetScript("OnClick", function(self) GroupesForm.CycleRole(self.mem) end)
        chip:SetScript("OnEnter", function(self)
            if self.tip then P().TipLines(self, self.tip) end
        end)
        chip:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.chips[i] = chip
    end
    f.bigText = styled(f, "text", "LEFT"); f.bigText:SetPoint("LEFT", f, "TOPLEFT", LY.labelX, Y.chips - LY.chipH / 2)
    -- Rôles recherchés: a grid, Rôle · Dans le groupe · Recherchés, one line
    -- per role: its icon and word, what the group has, then - n +.
    f.secNeed = section(f, Y.need)
    -- Its counter's tooltip: what "4/4 attribuées" counts.
    f.needHit = CreateFrame("Frame", nil, f)
    f.needHit:SetSize(LY.needHitW, LY.secH); f.needHit:SetPoint("RIGHT", f.secNeed.right, "RIGHT", 0, 0)
    f.needHit:SetScript("OnEnter", function(self) if self.tip then P().TipLines(self, self.tip) end end)
    f.needHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local st = LY.stepper
    local needC = LY.markW + 4 + st.button + st.gap + st.value / 2   -- the steppers' centre, from the right
    f.head = {}
    for key, spec in pairs({ role = { "LEFT", "TOPLEFT", LY.labelX }, have = { "CENTER", "TOPLEFT", LY.haveX },
                             need = { "CENTER", "TOPRIGHT", -needC } }) do
        local h = styled(f, "col", spec[1])
        h:SetPoint(spec[1], f, spec[2], spec[3], Y.gridHead - LY.gridHeadH / 2)
        f.head[key] = h
    end
    f.steppers = {}
    for i, r in ipairs({ "t", "h", "d" }) do
        local s = CreateFrame("Frame", nil, f)
        s:SetHeight(LY.stepperH)
        s:SetPoint("TOPLEFT", f, "TOPLEFT", 0, Y.grid - (i - 1) * (LY.stepperH + LY.stepperGap))
        s:SetPoint("RIGHT", f, "RIGHT", 0, 0)
        s.icon = s:CreateTexture(nil, "ARTWORK"); s.icon:SetSize(18, 18); s.icon:SetPoint("LEFT", s, "LEFT", LY.labelX, 0)
        s.word = styled(s, "text", "LEFT"); s.word:SetPoint("LEFT", s.icon, "RIGHT", 6, 0)
        s.have = styled(s, "number", "CENTER"); s.have:SetPoint("CENTER", s, "LEFT", LY.haveX, 0)
        -- What the count holds, under the pointer (estimated roles).
        s.haveHit = CreateFrame("Frame", nil, s)
        s.haveHit:SetSize(44, LY.stepperH); s.haveHit:SetPoint("CENTER", s.have, "CENTER")
        s.haveHit:SetScript("OnEnter", function(self) if self.tip then P().TipLines(self, self.tip) end end)
        s.haveHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
        s.value = styled(s, "number", "CENTER"); s.value:SetWidth(st.value)
        s.value:SetPoint("CENTER", s, "RIGHT", -needC, 0)
        s.dec = button(s, st.button, LY.stepperH, function() GroupesForm.Step(r, -1) end)
        s.dec:SetText("-")
        s.dec:SetPoint("RIGHT", s.value, "LEFT", -st.gap, 0)
        s.inc = button(s, st.button, LY.stepperH, function() GroupesForm.Step(r, 1) end)
        s.inc:SetText("+")
        s.inc:SetPoint("LEFT", s.value, "RIGHT", st.gap, 0)
        s.mark = s:CreateTexture(nil, "OVERLAY"); s.mark:SetSize(6, 6); s.mark:SetPoint("LEFT", s.inc, "RIGHT", 4, 0)
        s.mark:SetColorTexture(1, 0.82, 0, 1)
        s.role = r
        f.steppers[i] = s
    end
    -- Under the grid: a problem or the unknown roles on the left; on the
    -- right, its place kept, Rétablir les rôles suggérés when they differ.
    f.reset = iconLink(f, GroupesForm.REFRESH, function() GroupesForm.ResetRoles() end)
    f.reset:SetPoint("RIGHT", f, "TOPRIGHT", -4, Y.status - LY.statusH / 2)
    f.status = styled(f, "hint", "LEFT")
    f.status:SetPoint("LEFT", f, "TOPLEFT", LY.labelX, Y.status - LY.statusH / 2)
    f.status:SetPoint("RIGHT", f.reset, "LEFT", -8, 0)
    f.problem = font(f, "GameFontRedSmall", "LEFT")
    f.problem:SetPoint("LEFT", f, "TOPLEFT", LY.labelX, Y.status - LY.statusH / 2)
    f.problem:SetPoint("RIGHT", f.reset, "LEFT", -8, 0)
    -- Note: its heading and letters on one line, the box under it, full width.
    f.secNote = section(f, Y.note)
    f.note = noteBox(f, Groupes.NOTE_LISTING, "GROUPS_NOTE_PH_LISTING", function(text) form.note = text; GroupesForm.Draw() end)
    f.note.count:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, Y.note - 2)
    f.note:SetPoint("TOPLEFT", f, "TOPLEFT", LY.boxX, Y.noteBox)
    f.note:SetPoint("RIGHT", f, "RIGHT", -4, 0)
    -- Aperçu: the browsing row's own code, in a warm frame.
    f.secPreview = { title = styled(f, "section", "LEFT") }
    f.secPreview.title:SetPoint("TOPLEFT", f, "TOPLEFT", 4, Y.preview)
    local box = CreateFrame("Frame", nil, f)
    box:SetPoint("TOPLEFT", f, "TOPLEFT", 0, Y.previewBox)
    box:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    box:SetHeight(P().H.listing + 2 * LY.preview)
    box.bg = box:CreateTexture(nil, "BACKGROUND"); box.bg:SetAllPoints(box); box.bg:SetColorTexture(0.91, 0.69, 0.23, 0.07)
    box.edges = {}
    for i, pts in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" } }) do
        local e = box:CreateTexture(nil, "BORDER"); e:SetColorTexture(0.79, 0.64, 0.29, 0.55); e:SetHeight(1)
        e:SetPoint(pts[1], box, pts[1], 0, 0); e:SetPoint(pts[2], box, pts[2], 0, 0)
        box.edges[i] = e
    end
    for i, pts in ipairs({ { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local e = box:CreateTexture(nil, "BORDER"); e:SetColorTexture(0.79, 0.64, 0.29, 0.55); e:SetWidth(1)
        e:SetPoint(pts[1], box, pts[1], 0, 0); e:SetPoint(pts[2], box, pts[2], 0, 0)
        box.edges[2 + i] = e
    end
    f.previewBox = box
    f.preview = P().MakeRow("listing", box)
    f.preview:SetPoint("TOPLEFT", box, "TOPLEFT", 0, -LY.preview)
    f.preview:SetSize(P().WIDTH, P().H.listing)
    f.preview:EnableMouse(false)
    f.error = font(f, "GameFontRedSmall", "RIGHT")
    f.error:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, Y.preview - 2)
    -- Footer: Annuler and Retirer l'annonce (editing) secondary, as the
    -- browsing rows' Retirer; Publier / Mettre à jour the red one.
    local S = P().STYLE
    local foot = CreateFrame("Frame", nil, page)
    foot:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 6, 4)
    foot:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -6, 4)
    foot:SetHeight(GroupesForm.FOOTER_H)
    foot.cancel = P().SecondaryButton(foot, 96, S.button, GroupesForm.Close)
    foot.cancel:SetPoint("BOTTOMLEFT", foot, "BOTTOMLEFT", 2, 3)
    foot.go = button(foot, 130, S.button, function() GroupesForm.Submit() end)
    foot.go:SetPoint("BOTTOMRIGHT", foot, "BOTTOMRIGHT", -2, 3)
    foot.remove = P().SecondaryButton(foot, 140, S.button, function()
        local c = cur and cur.src.core()
        if c then c.TakeDown() end
        GroupesForm.Close()
    end)
    foot.remove:SetPoint("RIGHT", foot.go, "LEFT", -6, 0)
    foot:Hide()
    f.foot = foot
    return f
end

local function buildAvail(page)
    local S = P().STYLE
    local f = CreateFrame("Frame", nil, page)
    f:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 6, GroupesForm.FOOTER_H + 4)
    f:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -6, GroupesForm.FOOTER_H + 4)
    f:SetHeight(GroupesForm.AVAIL_H - GroupesForm.FOOTER_H)
    f.bg = f:CreateTexture(nil, "BACKGROUND"); f.bg:SetAllPoints(f); f.bg:SetColorTexture(0.12, 0.10, 0.06, 0.96)
    f.edge = f:CreateTexture(nil, "BORDER"); f.edge:SetColorTexture(0.79, 0.64, 0.29, 0.6); f.edge:SetHeight(1)
    f.edge:SetPoint("TOPLEFT", f, "TOPLEFT"); f.edge:SetPoint("TOPRIGHT", f, "TOPRIGHT")
    f.title = styled(f, "section", "LEFT"); f.title:SetPoint("TOPLEFT", f, "TOPLEFT", LY.labelX, -8)
    f.sub = styled(f, "hint", "RIGHT"); f.sub:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -10)
    f.actLabel = styled(f, "status", "LEFT"); f.actLabel:SetPoint("TOPLEFT", f, "TOPLEFT", LY.labelX, -40)
    f.kind = dropdown(f, 120, function()
        return { { value = "a", text = L("GROUPS_ANY_a") }, { value = "d", text = L("GROUPS_KIND_d") },
                 { value = "r", text = L("GROUPS_KIND_r") } }
    end, function(v) return avail.kind == v end, function(v)
        avail.kind, avail.activity = v, 0
        GroupesForm.Draw()
    end)
    f.kind:SetPoint("TOPLEFT", f, "TOPLEFT", LY.fieldX, -35)
    f.instLabel = styled(f, "status", "LEFT"); f.instLabel:SetPoint("LEFT", f.kind, "RIGHT", 12, 0)
    f.inst = dropdown(f, 150, function()
        local out = { { value = 0, text = L("GROUPS_ANY_INSTANCE") } }
        for _, a in ipairs(GroupesForm.Activities(avail.kind)) do out[#out + 1] = { value = a.id, text = a.name } end
        return out
    end, function(v) return avail.activity == v end, function(v)
        avail.activity = v
        GroupesForm.Draw()
    end)
    f.inst:SetPoint("LEFT", f.instLabel, "RIGHT", 6, 0)
    f.rolesLabel = styled(f, "status", "LEFT"); f.rolesLabel:SetPoint("TOPLEFT", f, "TOPLEFT", LY.labelX, -70)
    f.roles = {}
    for i, r in ipairs({ "t", "h", "d" }) do
        local cb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
        cb:SetSize(22, 22)
        cb.role = r
        cb.icon = cb:CreateTexture(nil, "ARTWORK"); cb.icon:SetSize(18, 18); cb.icon:SetPoint("LEFT", cb, "RIGHT", 1, 0)
        cb.word = styled(cb, "text", "LEFT"); cb.word:SetPoint("LEFT", cb.icon, "RIGHT", 3, 0)
        cb:SetScript("OnClick", function(self)
            avail.roles[self.role] = self:GetChecked() == true or nil
            GroupesForm.Draw()
        end)
        f.roles[i] = cb
    end
    -- A class with one role: that role, shown, nothing to tick.
    f.only = f:CreateTexture(nil, "ARTWORK"); f.only:SetSize(18, 18)
    f.only:SetPoint("TOPLEFT", f, "TOPLEFT", LY.fieldX + 4, -67)
    f.onlyWord = styled(f, "text", "LEFT"); f.onlyWord:SetPoint("LEFT", f.only, "RIGHT", 4, 0)
    f.noteLabel = styled(f, "status", "LEFT")
    f.note = noteBox(f, Groupes.NOTE_FLAG, "GROUPS_NOTE_PH_AVAIL", function(text) avail.note = text end)
    placeNote(f, f.note, f.noteLabel, -96)
    f.error = font(f, "GameFontRedSmall", "RIGHT"); f.error:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -70)
    f:Hide()
    local foot = CreateFrame("Frame", nil, page)
    foot:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 6, 4)
    foot:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -6, 4)
    foot:SetHeight(GroupesForm.FOOTER_H)
    foot.cancel = button(foot, 96, S.button, GroupesForm.Close)
    foot.cancel:SetPoint("BOTTOMLEFT", foot, "BOTTOMLEFT", 2, 3)
    foot.go = button(foot, 160, S.button, function() GroupesForm.SubmitAvail() end)
    foot.go:SetPoint("BOTTOMRIGHT", foot, "BOTTOMRIGHT", -2, 3)
    foot:Hide()
    f.foot = foot
    return f
end

function GroupesForm.Build(page, band)
    ui = { publish = buildPublish(page), avail = buildAvail(page), band = band }
    -- "Visible par la guilde uniquement", in the band while publishing.
    ui.guildOnly = styled(band, "hint", "LEFT")
    ui.guildOnly:SetPoint("TOPLEFT", page, "TOPLEFT", 64, -38)
    ui.guildOnly:Hide()
end
function GroupesForm.FooterHeight() return GroupesForm.FOOTER_H end
function GroupesForm.AvailHeight() return GroupesForm.AVAIL_H end

function GroupesForm.Hide()
    if not ui then return end
    ui.publish:Hide(); ui.publish.foot:Hide()
    ui.avail:Hide(); ui.avail.foot:Hide()
    ui.guildOnly:Hide()
    local page = PP.FinderTab.Page()
    if page and page.title then page.title:SetText(L("GROUPS_TITLE")) end
end

--------------------------------------------------------------------------------
-- The publish form, drawn
--------------------------------------------------------------------------------

-- The group as the form counts it: each member's role (the leader's choice,
-- else the class's), how many of each role are only estimated from a class
-- with several, and the members whose class can't be read and whose role
-- nobody set (counted apart, never guessed).
local function groupInfo(src, me)
    local members = src.members()
    local have, est, unknown = { t = 0, h = 0, d = 0 }, { t = 0, h = 0, d = 0 }, 0
    local out = {}
    for _, mem in ipairs(members) do
        local role, set, roles = GroupesForm.MemberRole(mem, me)
        local multi = 0
        for _ in pairs(roles) do multi = multi + 1 end
        local known = mem.me or mem.classToken ~= nil
        if known or set then
            have[role] = have[role] + 1
            if multi > 1 and not set then est[role] = est[role] + 1 end
        else
            unknown = unknown + 1
        end
        out[#out + 1] = { mem = mem, role = role, set = set, roles = roles, multi = multi,
                          unknown = not known and not set }
    end
    return out, have, unknown, est
end
GroupesForm.GroupInfo = groupInfo

-- The form's numbers: capacity, free spots, the roles wanted.
function GroupesForm.Numbers(src, me)
    local list, have, unknown, est = groupInfo(src, me)
    local a = P().Activity(form.activity)
    local cap = Groupes.Capacity(form.kind, a and a.max)
    local size = math.max(#list, 1)
    local free = cap and math.max(0, cap - size) or GroupesForm.ANY_FREE
    return { list = list, have = have, est = est, unknown = unknown, cap = cap, size = size, free = free,
             need = GroupesForm.Need(form.kind, have, free, form.manual), activity = a }
end

-- Rétablir les rôles suggérés: the roles wanted only; the members' roles,
-- the instance, the minimum level and the note stay.
function GroupesForm.ResetRoles()
    form.manual = {}
    GroupesForm.Draw()
end

-- The instance's minimum level again (none for an activity without one).
function GroupesForm.ResetMinLevel()
    if not ui then return end
    ui.publish.min:ClearFocus()
    local a = P().Activity(form.activity)
    form.minLevel = a and a.minLevel or 0
    GroupesForm.Draw()
end

function GroupesForm.Step(role, delta)
    if not cur then return end
    local n = GroupesForm.Numbers(cur.src, cur.me)
    local v = n.need.need[role] + delta
    if v < 0 or (delta > 0 and n.cap and n.need.total >= n.free) then return end
    form.manual[role] = v
    GroupesForm.Draw()
end

function GroupesForm.CycleRole(mem)
    if not mem or not cur then return end
    local role, set, roles = GroupesForm.MemberRole(mem, cur.me)
    local order = {}
    for _, r in ipairs({ "t", "h", "d" }) do if roles[r] then order[#order + 1] = r end end
    if #order < 2 then return end
    local nextRole = order[1]
    -- A member whose class can't be read shows no role until one is set:
    -- the first click sets the first.
    local unknown = not mem.me and mem.classToken == nil and not set
    if not unknown then
        for i, r in ipairs(order) do if r == role then nextRole = order[i % #order + 1] end end
    end
    if mem.me then P().SetPreference(cur.me.guid, nextRole)
    elseif mem.guid then memberRoles[mem.guid] = nextRole end
    GroupesForm.Draw()
end

function GroupesForm.UnknownText(n) return n == 1 and L("GROUPS_UNKNOWN1") or L("GROUPS_UNKNOWN", n) end

-- A member's element around its name: padding, class icon, gaps, role.
GroupesForm.CHIP_FIXED = 2 * LY.chipPad + LY.chipIcon + 2 * LY.chipNameGap + LY.chipMark

-- The members' elements on one line, each as wide as its name: the full
-- names when they all fit in w, else the first names ("First Surname"),
-- else those cut to equal shares. Returns the names shown (with .cut[i]
-- for a name cut to its share) and each name's width.
function GroupesForm.ChipNames(full, w, measure)
    local n = #full
    local shown, widths = { cut = {} }, {}
    if n == 0 then return shown, widths end
    local room = w - (n - 1) * LY.chipGap - n * GroupesForm.CHIP_FIXED
    local function fit(list)
        local ws, sum = {}, 0
        for i, s in ipairs(list) do
            measure:SetText(s)
            ws[i] = math.ceil(measure:GetUnboundedStringWidth() or 0) + 1
            sum = sum + ws[i]
        end
        return sum <= room, ws
    end
    local ok, ws = fit(full)
    local names = full
    if not ok then
        names = {}
        for i, s in ipairs(full) do names[i] = s:match("^(%S+)") or s end
        ok, ws = fit(names)
    end
    for i, s in ipairs(names) do shown[i], widths[i], shown.cut[i] = s, ws[i], false end
    if not ok then
        -- Shortest first, each its own width while under an equal share of
        -- what is left; the longer ones share the rest.
        local order = {}
        for i = 1, n do order[i] = i end
        table.sort(order, function(a, b) if ws[a] ~= ws[b] then return ws[a] < ws[b] end return a < b end)
        local left = room
        for k, i in ipairs(order) do
            local share = math.floor(left / (n - k + 1))
            widths[i] = math.max(10, math.min(ws[i], share))
            shown.cut[i] = ws[i] > widths[i]
            left = left - widths[i]
        end
    end
    measure:SetText("")
    return shown, widths
end

-- Dans le groupe, for one role: "—" for none; a white count when every
-- member's role is known; "~n", grey, when some are only estimated from a
-- class with several roles (the tooltip says how many).
function GroupesForm.HaveCell(s, have, est, small)
    s.haveHit.tip = nil
    if have == 0 then
        s.have:SetText("—")
        s.have:SetTextColor(unpack(P().STYLE.font.sep[3]))
    elseif est > 0 then
        s.have:SetText("~" .. have)
        s.have:SetTextColor(unpack(P().STYLE.font.hint[3]))
        s.haveHit.tip = { { L("GROUPS_EST_TITLE") }, { L("GROUPS_EST", est), 1, 1, 1 } }
        if small then s.haveHit.tip[3] = { L("GROUPS_EST_CLICK"), 0.2, 0.9, 0.2 } end
    else
        s.have:SetText(tostring(have))
        s.have:SetTextColor(1, 1, 1)
    end
end

local function drawPublish(src, m, me)
    local f = ui.publish
    f:Show(); f.foot:Show()
    ui.avail:Hide(); ui.avail.foot:Hide()
    local page = PP.FinderTab.Page()
    if page and page.title then page.title:SetText(L(form.editing and "GROUPS_EDIT_TITLE" or "GROUPS_PUBLISH_TITLE")) end
    ui.guildOnly:SetText(L("GROUPS_GUILD_ONLY")); ui.guildOnly:Show()
    local n = GroupesForm.Numbers(src, me)
    f.secActivity.title:SetText(L("GROUPS_SEC_ACTIVITY"))
    f.restored:SetText(form.restored and L("GROUPS_RESTORED") or "")
    f.kindLabel:SetText(L("GROUPS_KIND_LABEL"))
    for _, rb in ipairs(f.kinds) do
        rb.label:SetText(P().KindText(rb.kind))
        rb:SetChecked(form.kind == rb.kind)
        rb:SetEnabled(not form.editing)
    end
    f.instLabel:SetText(L("GROUPS_INSTANCE"))
    P().SetArt(f.thumb, form.activity, form.kind)
    ddText(f.inst)
    f.minLabel:SetText(L("GROUPS_MIN_LEVEL"))
    local sug = n.activity and n.activity.minLevel or 0
    if form.minLevel == nil then form.minLevel = sug end
    local minText = form.minLevel > 0 and tostring(form.minLevel) or ""
    if f.min:GetText() ~= minText and not f.min:HasFocus() then f.min:SetText(minText) end
    -- The reset: greyed at the instance's minimum; its tooltip names it.
    local atDefault = form.minLevel == sug
    resetEnabled(f.minReset, not atDefault)
    f.minReset.tip = { { sug > 0 and L("GROUPS_MIN_TIP", sug) or L("GROUPS_MIN_TIP_NONE") } }
    if not atDefault then f.minReset.tip[2] = { L("GROUPS_MIN_RESET"), 1, 1, 1 } end
    -- Votre groupe
    f.secGroup.title:SetText(L("GROUPS_SEC_GROUP"))
    local sizeText = P().SizeText(n.size, n.cap)
    f.secGroup.right:SetText(not n.cap and L("GROUPS_FREE_ANY", n.size)
        or (n.free == 1 and L("GROUPS_FREE1", sizeText)) or L("GROUPS_FREEN", sizeText, n.free))
    local small = #n.list <= 5
    local W = f:GetWidth()
    if not W or W <= 0 then W = GroupesForm.WIDTH end
    local names, widths = {}, {}
    if small then
        local plain = {}
        for i, it in ipairs(n.list) do plain[i] = it.mem.name or "?" end
        names, widths = GroupesForm.ChipNames(plain, W - 8, f.measure)
    end
    local Y = GroupesForm.Y()
    local x = 4
    for i, chip in ipairs(f.chips) do
        local it = small and n.list[i]
        chip:SetShown(it ~= nil and it ~= false)
        if it then
            local nw = widths[i]
            chip:ClearAllPoints()
            chip:SetPoint("TOPLEFT", f, "TOPLEFT", x, Y.chips)
            chip.name:SetWidth(nw)
            chip:SetWidth(GroupesForm.CHIP_FIXED + nw)
            x = x + GroupesForm.CHIP_FIXED + nw + LY.chipGap
            chip.mem = it.mem
            local token = it.mem.classToken
            chip.class:SetTexture(PP.Annuaire.ART.classes)
            PP.Annuaire.ClassIcon(chip.class, token)
            if not chip.class:IsShown() then
                chip.class:SetTexture(GroupesForm.UNKNOWN_ICON)
                chip.class:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                chip.class:Show()
            end
            local colors = rawget(_G, "RAID_CLASS_COLORS")
            local cc = token and type(colors) == "table" and colors[token]
            local shownName = esc(names[i])
            chip.name:SetText(cc and cc.colorStr and ("|c" .. cc.colorStr .. shownName .. "|r") or shownName)
            -- The role right after the name: solid once set, faint while
            -- only guessed from the class, none while the class is unknown.
            local multi = it.multi
            chip.role:SetShown(not it.unknown)
            if not it.unknown then P().SetRole(chip.role, it.role) end
            chip.mark:SetColorTexture(1, 0.82, 0, multi > 1 and (it.set and 0.45 or 0.15) or 0)
            chip.role:SetAlpha(multi > 1 and not it.set and 0.7 or 1)
            -- Lit under the pointer only when a click changes something.
            chip.hl:SetAlpha(multi > 1 and 0.5 or 0)
            local word = P().RoleWord(it.role)
            local click = { L("GROUPS_TIP_CLICK"), 0.2, 0.9, 0.2 }
            if it.unknown then
                chip.tip = { { L("GROUPS_TIP_UNKNOWN") }, { L("GROUPS_TIP_UNKNOWN_BODY"), 1, 1, 1 }, click }
            elseif multi < 2 then
                chip.tip = { { word }, { L("GROUPS_TIP_ONLY", token and (rawget(_G, "LOCALIZED_CLASS_NAMES_MALE") or {})[token] or "?"), 1, 1, 1 } }
            elseif it.mem.me then
                chip.tip = { { L("GROUPS_TIP_ME") }, { L("GROUPS_TIP_ME_BODY"), 1, 1, 1 }, click }
            elseif it.set then
                chip.tip = { { L("GROUPS_TIP_SET") }, { L("GROUPS_TIP_SET_BODY"), 1, 1, 1 }, click }
            else
                chip.tip = { { L("GROUPS_TIP_GUESS") }, { L("GROUPS_TIP_GUESS_BODY"), 1, 1, 1 }, click }
            end
            -- A name shortened on its element: whole in its tooltip, first.
            if names[i] ~= (it.mem.name or "?") or names.cut[i] then
                table.insert(chip.tip, 1, { cc and cc.colorStr and ("|c" .. cc.colorStr .. esc(it.mem.name) .. "|r") or esc(it.mem.name) })
            end
        end
    end
    if small then
        f.bigText:SetText("")
    else
        local parts = {}
        for _, r in ipairs({ "t", "h", "d" }) do parts[#parts + 1] = n.have[r] .. " " .. P().RoleWord(r) end
        local unknownText = n.unknown > 0 and (" · " .. GroupesForm.UnknownText(n.unknown)) or ""
        f.bigText:SetText(L("GROUPS_BIG_TEXT", #n.list) .. " " .. table.concat(parts, ", ") .. unknownText)
    end
    -- Rôles recherchés: Rôle · Dans le groupe · Recherchés.
    local need = n.need
    f.secNeed.title:SetText(L("GROUPS_SEC_NEED"))
    f.secNeed.right:SetText(n.cap and L("GROUPS_NEED_OF", need.total, n.free) or "")
    f.needHit.tip = n.cap and { { L("GROUPS_NEED_TIP_TITLE") }, { L("GROUPS_NEED_TIP", need.total, n.free), 1, 1, 1 } } or nil
    if need.over > 0 then f.secNeed.right:SetTextColor(1, 0.42, 0.31) else f.secNeed.right:SetTextColor(0.89, 0.83, 0.66) end
    f.head.role:SetText(L("GROUPS_GRID_ROLE"))
    f.head.have:SetText(L("GROUPS_GRID_HAVE"))
    f.head.need:SetText(L("GROUPS_GRID_NEED"))
    for _, s in ipairs(f.steppers) do
        local r = s.role
        P().SetRole(s.icon, r)
        s.word:SetText(P().RoleWord(r))
        GroupesForm.HaveCell(s, n.have[r] or 0, n.est[r] or 0, small)
        s.value:SetText(need.need[r])
        s.dec:SetEnabled(need.need[r] > 0)
        s.inc:SetEnabled(not (n.cap and need.total >= n.free))
        s.mark:SetShown(need.manual[r] == true)
    end
    local problem
    if need.over > 0 then problem = L("GROUPS_CONFLICT", need.total, n.free)
    elseif need.total == 0 then problem = L("GROUPS_NO_NEED") end
    f.problem:SetText(problem or "")
    -- Else the members whose role nobody knows (a raid's are on its line).
    f.status:SetText(not problem and small and n.unknown > 0 and GroupesForm.UnknownText(n.unknown) or "")
    -- Rétablir les rôles suggérés, only when it would change something; its
    -- place kept either way, so nothing moves.
    f.reset:SetShown(need.differs == true)
    iconLinkText(f.reset, L("GROUPS_RESET_SUGGEST"))
    f.reset.tip = { { L("GROUPS_RESET_TIP_TITLE") }, { L("GROUPS_RESET_TIP"), 1, 1, 1 } }
    if need.anyManual then f.reset.tip[3] = { L("GROUPS_MANUAL_HINT"), 0.8, 0.8, 0.8 } end
    -- Note
    f.secNote.title:SetText(L("GROUPS_SEC_NOTE"))
    setBox(f.note, form.note or "", Groupes.NOTE_LISTING)
    -- Aperçu: the browsing row's own code, on a listing made of the form.
    f.secPreview.title:SetText(L("GROUPS_SEC_PREVIEW"))
    local pw = f.previewBox:GetWidth()
    if pw and pw > 0 then f.preview:SetWidth(pw) end
    P().DrawRow(f.preview, { kind = "listing", key = "preview", l = {
        guid = me.guid, name = me.guid and src.byGuid(me.guid) and src.byGuid(me.guid).name or "", kind = form.kind,
        activity = form.activity, need = need.need, size = n.size, capacity = n.cap, minLevel = form.minLevel,
        note = Groupes.CleanNote(form.note or "", Groupes.NOTE_LISTING), start = GetTime() }, h = P().H.listing })
    f.error:SetText(form.error or "")
    -- Footer
    f.foot.cancel:SetText(L("GROUPS_CANCEL"))
    f.foot.go:SetText(L(form.editing and "GROUPS_UPDATE" or "GROUPS_PUBLISH_BTN"))
    local noteMissing = form.kind == "a" and (form.activity or 0) == 0 and Groupes.CleanNote(form.note or "", Groupes.NOTE_LISTING) == ""
    f.foot.go:SetEnabled(problem == nil and not noteMissing)
    f.foot.remove:SetShown(form.editing == true)
    f.foot.remove:SetText(L("GROUPS_REMOVE_LISTING"))
end

function GroupesForm.Submit()
    if not cur then return end
    local c = cur.src.core()
    if not c then return end
    local n = GroupesForm.Numbers(cur.src, cur.me)
    local spec = { kind = form.kind, activity = form.activity or 0, need = n.need.need, minLevel = form.minLevel or 0,
                   note = form.note or "" }
    local ok, why
    if form.editing then ok, why = c.Edit(spec) else ok, why = c.List(spec) end
    if ok then
        GroupesForm.Close()
    else
        form.error = P().Reason("GROUPS_LIST_ERR_", why)
        GroupesForm.Draw()
    end
end

--------------------------------------------------------------------------------
-- The availability panel, drawn
--------------------------------------------------------------------------------

local function drawAvail(src, m, me)
    local f = ui.avail
    ui.publish:Hide(); ui.publish.foot:Hide(); ui.guildOnly:Hide()
    f:Show(); f.foot:Show()
    f.title:SetText(L("GROUPS_AVAIL_TITLE"))
    f.sub:SetText(L("GROUPS_AVAIL_FOR"))
    f.actLabel:SetText(L("GROUPS_ACTIVITY"))
    ddText(f.kind)
    local showInst = avail.kind == "d" or avail.kind == "r"
    f.instLabel:SetShown(showInst); f.inst:SetShown(showInst)
    f.instLabel:SetText(L("GROUPS_INSTANCE"))
    if showInst then ddText(f.inst) end
    f.rolesLabel:SetText(L("GROUPS_ROLES"))
    local classRoles = {}
    for _, r in ipairs({ "t", "h", "d" }) do if me.classRoles[r] then classRoles[#classRoles + 1] = r end end
    local single = #classRoles == 1
    f.only:SetShown(single); f.onlyWord:SetShown(single)
    if single then
        avail.roles = { [classRoles[1]] = true }
        P().SetRole(f.only, classRoles[1])
        f.onlyWord:SetText(P().RoleWord(classRoles[1]))
    end
    local x = 0
    for _, cb in ipairs(f.roles) do
        local can = me.classRoles[cb.role] == true and not single
        cb:SetShown(can)
        if can then
            cb:ClearAllPoints()
            cb:SetPoint("TOPLEFT", f, "TOPLEFT", LY.fieldX + x, -66)
            cb:SetChecked(avail.roles[cb.role] == true)
            P().SetRole(cb.icon, cb.role)
            cb.word:SetText(P().RoleWord(cb.role))
            x = x + 100
        end
    end
    f.noteLabel:SetText(L("GROUPS_SEC_NOTE"))
    setBox(f.note, avail.note or "", Groupes.NOTE_FLAG)
    f.error:SetText(avail.error or "")
    f.foot.cancel:SetText(L("GROUPS_CANCEL"))
    f.foot.go:SetText(L(avail.editing and "GROUPS_UPDATE" or "GROUPS_AVAIL"))
    local any = false
    for r in pairs(avail.roles) do if me.classRoles[r] then any = true end end
    f.foot.go:SetEnabled(any)
end

function GroupesForm.SubmitAvail()
    if not cur then return end
    local c = cur.src.core()
    if not c then return end
    local roles = ""
    for _, r in ipairs({ "t", "h", "d" }) do
        if avail.roles[r] and cur.me.classRoles[r] then roles = roles .. r end
    end
    local ok, why = c.RaiseFlag({ kind = avail.kind, activity = avail.activity or 0, roles = roles, note = avail.note or "" })
    if ok then
        if #roles == 1 then P().SetPreference(cur.me.guid, roles) end
        GroupesForm.Close()
    else
        avail.error = P().Reason("GROUPS_AVAIL_ERR_", why)
        GroupesForm.Draw()
    end
end

-- Draws the open form (from GroupesPanel.Redraw, or after a change in it).
function GroupesForm.Draw(src, m, me)
    if not ui then return end
    if not src then
        if not cur then return end
        src = cur.src
        local c = src.core()
        if not c then return end
        m = c.Model()
        me = P().MeFor(src, m)
    end
    cur = { src = src, m = m, me = me }
    local mode = P().Mode()
    if mode == "publish" then drawPublish(src, m, me)
    elseif mode == "avail" then drawAvail(src, m, me)
    else GroupesForm.Hide() end
end

GroupesForm._test = {
    ui = function() return ui end,
    form = function() return form end,
    avail = function() return avail end,
    reset = function() form, avail, memberRoles, ui, cur = {}, {}, {}, nil, nil end,
}
