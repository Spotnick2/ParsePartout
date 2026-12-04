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
GroupesForm.ROLE_MAX = 40        -- one role's limit, as the protocol takes it (Groupes, "need")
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

-- The demo's (dev builds), for a category Blizzard's level filter leaves
-- empty: every activity of it the client can describe. Below 60 the client
-- offers no raid at all (P9), and the demo's raids need one to pick; the
-- other categories keep the filter, so the demo opens where a real group
-- would (a full party of 47 on a dungeon of five, not a 10-player one).
local function demoIds(cat)
    local out = {}
    local lfg = rawget(_G, "C_LFGList")
    if type(lfg) ~= "table" or type(lfg.GetActivityInfoTable) ~= "function" then return out end
    for id in pairs(PP.GroupesData.ACTIVITIES) do
        local ok, info = pcall(lfg.GetActivityInfoTable, id)
        if ok and type(info) == "table" and info.categoryID == cat then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end

-- A kind's activities, as Blizzard's Listing page lists them (its level
-- filter when it has one), by the finder's order then name.
function GroupesForm.Activities(kind)
    local out, seen = {}, {}
    local lfg = rawget(_G, "C_LFGList")
    local filtered = rawget(_G, "LFGUtil_GetFilteredActivities")
    local demo = PP.GroupesDemo and PP.GroupesDemo.Active()
    for _, cat in ipairs(GroupesForm.CATEGORIES[kind] or {}) do
        local ok, list = false, nil
        if type(filtered) == "function" then ok, list = pcall(filtered, cat) end
        if (not ok or type(list) ~= "table") and type(lfg) == "table" and type(lfg.GetAvailableActivities) == "function" then
            ok, list = pcall(lfg.GetAvailableActivities, cat)
        end
        if demo and (not ok or type(list) ~= "table" or #list == 0) then ok, list = true, demoIds(cat) end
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

-- The activity a new listing starts on, for a group of `size`: the first of
-- the kind (Blizzard's level-filtered list, in its order) with room for one
-- more, else the first. Never a raid: several fit any raid group, so the
-- player picks one ("Choisir un raid"). Autre with nothing listed: none (0).
function GroupesForm.DefaultActivity(kind, size)
    if kind == "r" then return nil end
    local list = GroupesForm.Activities(kind)
    for _, a in ipairs(list) do
        local info = P().Activity(a.id)
        local cap = Groupes.Capacity(kind, info and info.max)
        if not cap or cap > size then return a.id end
    end
    if list[1] then return list[1].id end
    return kind == "a" and 0 or nil
end

--------------------------------------------------------------------------------
-- The roles wanted: a suggestion, and what the leader set
--------------------------------------------------------------------------------

local function total(n) return (n.t or 0) + (n.h or 0) + (n.d or 0) end

-- The template for an activity of `cap` players: the kind's own (a
-- dungeon's for 5, a raid's for 40) scaled to it, tanks and healers rounded,
-- the rest damage (Upper Blackrock Spire's 10: 2/2/6; Zul'Gurub's 20: 2/4/14).
function GroupesForm.Template(kind, cap)
    local tpl = GroupesForm.TEMPLATE[kind] or GroupesForm.TEMPLATE.a
    local base = total(tpl)
    if not cap or base == 0 or cap == base then return tpl end
    local t = math.max(1, math.floor(tpl.t * cap / base + 0.5))
    local h = math.max(1, math.floor(tpl.h * cap / base + 0.5))
    return { t = t, h = h, d = math.max(0, cap - t - h) }
end

-- The template for the activity minus the members' roles, trimmed (damage,
-- then healer, then tank) to the free spots. free nil: an activity without a
-- capacity (Autre), nothing trimmed.
function GroupesForm.Suggest(kind, have, free, cap)
    local tpl = GroupesForm.Template(kind, cap)
    local need = {}
    for _, r in ipairs({ "t", "h", "d" }) do need[r] = math.max(0, tpl[r] - (have[r] or 0)) end
    local n = total(need)
    for _, r in ipairs({ "d", "h", "t" }) do
        while free and n > free and need[r] > 0 do need[r] = need[r] - 1; n = n - 1 end
    end
    return need
end

-- The roles wanted: the leader's values kept, the suggestion's trimmed
-- around them; never more than the free spots when the activity has a
-- capacity. { need, manual = { [r] = true }, total, free }.
function GroupesForm.Need(kind, have, free, manual, cap)
    local sug = GroupesForm.Suggest(kind, have, free, cap)
    local need, isMan = {}, {}
    for _, r in ipairs({ "t", "h", "d" }) do
        isMan[r] = manual and manual[r] ~= nil or false
        need[r] = isMan[r] and manual[r] or sug[r]
    end
    -- Past the free spots (a join, a smaller activity): the suggested
    -- values go first, then the leader's (damage, healer, tank). Theirs stay
    -- in form.manual and come back with the room.
    local n = total(need)
    for _, man in ipairs({ false, true }) do
        for _, r in ipairs({ "d", "h", "t" }) do
            while free and n > free and isMan[r] == man and need[r] > 0 do need[r] = need[r] - 1; n = n - 1 end
        end
    end
    -- differs: what Rétablir les rôles suggérés would change.
    local differs = need.t ~= sug.t or need.h ~= sug.h or need.d ~= sug.d
    return { need = need, manual = isMan, total = n, free = free,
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

-- The group's size: the client's count (a member whose name can't be read
-- has no record but takes a spot), never under the records shown.
local function sizeOf(src, me)
    me = me or src.me()
    return math.max(me and me.size or 1, #src.members(), 1)
end

-- Opens the publish form: a new listing, the live one (edit), or the ended
-- one's draft (Republier).
function GroupesForm.OpenPublish(editing, draft)
    local src = PP.GroupesLive.Source()
    local c = src.core()
    if not c then return end
    local m = c.Model()
    -- A draft a click's target set aside (Park), opened the same way again:
    -- as it was left.
    local parked = form.parked
    form.parked = nil
    if parked and not draft and (form.editing and true or false) == (editing and true or false)
        and (not editing or (m.mine and not m.mine.ended and form.editId == m.mine.id)) then
        P().SetMode("publish")
        return
    end
    form = { editing = editing, manual = {}, error = nil }
    if editing and m.mine and not m.mine.ended then
        local mine = m.mine
        form.kind, form.activity, form.minLevel, form.note = mine.kind, mine.activity, mine.minLevel, mine.note or ""
        form.manual = { t = mine.need.t, h = mine.need.h, d = mine.need.d }
        form.editId = mine.id
    elseif draft then
        form.kind, form.activity, form.minLevel, form.note = draft.kind, draft.activity, draft.minLevel, draft.note or ""
        form.restored = true
    else
        -- A new listing: a raid group's kind is Raid, else Dungeon.
        local me = src.me()
        form.kind, form.note = me.raid and "r" or "d", ""
        form.activity = GroupesForm.DefaultActivity(form.kind, sizeOf(src, me))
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

-- A click's target (the count's, a [Voir] link) took the page to the list:
-- the draft waits for the form's next opening, until the page hides.
function GroupesForm.Park() form.parked = true end
function GroupesForm.Unpark() form.parked = nil end

--------------------------------------------------------------------------------
-- Frames
--------------------------------------------------------------------------------

local function font(parent, object, justify) return P().Font(parent, object, justify) end
local function styled(parent, key, justify) return P().Styled(parent, key, justify) end
local function button(parent, w, h, fn) return P().Button(parent, w, h, fn) end

-- The small amber "?" beside a count partly estimated from the classes.
local function estMark(parent)
    local m = font(parent, "GameFontNormalSmall", "LEFT")
    m:SetText("?")
    m:SetTextColor(unpack(GroupesForm.AMBER))
    m:Hide()
    return m
end

-- A member whose class can't be read: the finder's own muted gold "?" at a
-- role icon's size, else the question-mark icon greyed.
local function setUnknown(t)
    local get = C_Texture and C_Texture.GetAtlasInfo
    if get and get(GroupesForm.UNKNOWN_ATLAS) then
        t:SetAtlas(GroupesForm.UNKNOWN_ATLAS)
        t:SetDesaturated(false)
    else
        t:SetTexture(GroupesForm.UNKNOWN_ICON)
        t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        t:SetDesaturated(true)
    end
    t:SetAlpha(GroupesForm.UNKNOWN_ALPHA)
end

local function groupSize()
    return sizeOf(PP.GroupesLive.Source())
end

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
    chipRowGap = 2,              -- between the members' two lines (4 or 5 long names)
    tightGap = 2,                -- the gaps between sections when the members take two lines
    sumRoleGap = 10, sumCountGap = 3,   -- a raid's line: between roles; icon to count
    needHitW = 110,              -- the "4/4 attribuées" counter's tooltip area, from its right
    gridHeadH = 14, stepperH = 22, stepperGap = 2, statusH = 14,
    haveX = 214,                 -- the Dans le groupe column's centre
    stepper = { button = 26, value = 28, gap = 2 },
    markW = 12,                  -- right of the steppers: the gold dot of a value set by hand
    linkIcon = 12,               -- the reset link's icon
    noteH = 22,
    availGap = 12,               -- the availability panel: its widest label to its fields
    availRight = 8,              -- the instance's menu, from the panel's right edge
    previewHeadH = 18, preview = 4,  -- the preview's heading; its frame, around its row
    explainTop = 6,              -- in the preview's frame, why there is no listing to show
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
GroupesForm.UNKNOWN_ATLAS = "UI-LFG-PendingMark"   -- the finder's own gold "?" (its ready check's; 71139's atlas table)
GroupesForm.UNKNOWN_ALPHA = 0.85     -- muted beside the role icons
GroupesForm.UNKNOWN_NAMES = 10       -- names listed in the unknown roles' tooltip
GroupesForm.AMBER = { 1, 0.74, 0.28 }  -- a state to know (full, estimated), not a mistake
GroupesForm.RED = { 1, 0.13, 0.13 }    -- a mistake to fix (GameFontRedSmall's)

-- Where each block of the publish form starts (its top, from the form's),
-- one under the other. rows: the members' elements on one line (the
-- default) or two (4 or 5 members whose names need it); the second line's
-- room comes from the gaps between sections, never from the roles' grid.
function GroupesForm.Y(rows)
    local two = (rows or 1) > 1
    local gap = two and LY.tightGap or LY.secGap
    local y, at = 0, {}
    local function block(key, h, g) at[key] = y; y = y - h - (g or 0) end
    local stack = 3 * LY.stepperH + 2 * LY.stepperGap
    block("activity", LY.secH)
    block("kind", LY.kindH, LY.lineGap)
    block("inst", P().STYLE.thumb.h, LY.lineGap)
    block("min", LY.minH, gap)
    block("group", LY.secH)
    block("chips", two and 2 * LY.chipH + LY.chipRowGap or LY.chipH, gap)
    block("need", LY.secH)
    block("gridHead", LY.gridHeadH)
    block("grid", stack, LY.lineGap)
    block("status", LY.statusH, gap)
    block("note", LY.secH)
    block("noteBox", LY.noteH, gap)
    block("preview", LY.previewHeadH)
    block("previewBox", P().H.listing + 2 * LY.preview)
    at.bottom = y
    return at
end

-- The publish form's anchors from Votre groupe down move when the members
-- take two lines: each is kept with the block it hangs from (a Y() key, or
-- none for an anchor on another region) and set again, in its order.
local function pin(f, region, ...)
    f.pins[#f.pins + 1] = { region = region, points = { ... } }
end
local function placePins(f, Y)
    for _, p in ipairs(f.pins) do
        p.region:ClearAllPoints()
        for _, pt in ipairs(p.points) do
            p.region:SetPoint(pt[1], pt[2], pt[3], pt[4], (pt[5] and Y[pt[5]] or 0) + (pt[6] or 0))
        end
    end
end

local function section(f, key)
    local t = styled(f, "section", "LEFT")
    pin(f, t, { "TOPLEFT", f, "TOPLEFT", 4, key })
    local line = f:CreateTexture(nil, "BORDER")
    line:SetColorTexture(0.79, 0.64, 0.29, 0.35)
    line:SetHeight(1)
    pin(f, line, { "TOPLEFT", f, "TOPLEFT", 2, key, -LY.secLine }, { "TOPRIGHT", f, "TOPRIGHT", -2, key, -LY.secLine })
    local right = styled(f, "text", "RIGHT")
    pin(f, right, { "TOPRIGHT", f, "TOPRIGHT", -4, key, -2 })
    return { title = t, right = right, line = line, key = key }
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
        local text = dd.defaultText or ""
        for _, it in ipairs(dd.items()) do if dd.isSelected(it.value) then text = it.text end end
        dd:SetText(text)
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
-- Places a note's box on a line: its label at x, the box from the fields'
-- column (`col`, the form's unless given) to the right edge less its counter.
local function placeNote(parent, box, label, y, col)
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", LY.labelX, y - 4)
    box.count:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, y - 5)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", (col or LY.fieldX) + 4, y)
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
    f.pins = {}
    local Y = GroupesForm.Y()
    f.measure = styled(f, "who", "LEFT"); f.measure:Hide()
    -- Activité: the kind, the instance with its thumbnail, the minimum level.
    f.secActivity = section(f, "activity")
    f.restored = f.secActivity.right
    f.kindLabel = styled(f, "status", "LEFT"); f.kindLabel:SetPoint("LEFT", f, "TOPLEFT", LY.labelX, Y.kind - LY.kindH / 2)
    f.kinds = {}
    for i, k in ipairs({ "d", "r", "a" }) do
        local rb = radio(f, "", function()
            if form.editing then return end
            form.kind, form.manual = k, {}
            form.activity = GroupesForm.DefaultActivity(k, groupSize())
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
    -- Votre groupe: one element per member, as wide as its name (11.3.3), on
    -- one line or, for 4 or 5 members whose names need it, two.
    f.secGroup = section(f, "group")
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
        chip:SetMotionScriptsWhileDisabled(true)
        chip:SetScript("OnEnter", function(self)
            if self.tip then P().TipLines(self, self.tip) end
        end)
        chip:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.chips[i] = chip
    end
    -- More than 5: each role's icon and count and the members whose role is
    -- unknown, each with its tooltip (the size is in Votre groupe's header).
    f.sum = {}
    for i, r in ipairs({ "t", "h", "d", "u" }) do
        local g = CreateFrame("Frame", nil, f)
        g:SetSize(LY.chipRole, LY.chipH)
        g.icon = g:CreateTexture(nil, "ARTWORK"); g.icon:SetSize(LY.chipRole, LY.chipRole)
        g.icon:SetPoint("LEFT", g, "LEFT", 0, 0)
        g.count = styled(g, "text", "LEFT"); g.count:SetPoint("LEFT", g.icon, "RIGHT", LY.sumCountGap, 0)
        g.est = estMark(g); g.est:SetPoint("LEFT", g.count, "RIGHT", 1, 0)
        g:SetScript("OnEnter", function(self) if self.tip then P().TipLines(self, self.tip) end end)
        g:SetScript("OnLeave", function() GameTooltip:Hide() end)
        g.role = r
        g:Hide()
        if i == 1 then pin(f, g, { "LEFT", f, "TOPLEFT", LY.labelX, "chips", -LY.chipH / 2 })
        else g:SetPoint("LEFT", f.sum[i - 1], "RIGHT", LY.sumRoleGap, 0) end
        f.sum[i] = g
    end
    -- Rôles recherchés: a grid, Rôle · Dans le groupe · Recherchés, one line
    -- per role: its icon and word, what the group has, then - n +.
    f.secNeed = section(f, "need")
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
        pin(f, h, { spec[1], f, spec[2], spec[3], "gridHead", -LY.gridHeadH / 2 })
        f.head[key] = h
    end
    f.steppers = {}
    for i, r in ipairs({ "t", "h", "d" }) do
        local s = CreateFrame("Frame", nil, f)
        s:SetHeight(LY.stepperH)
        pin(f, s, { "TOPLEFT", f, "TOPLEFT", 0, "grid", -(i - 1) * (LY.stepperH + LY.stepperGap) }, { "RIGHT", f, "RIGHT", 0 })
        s.icon = s:CreateTexture(nil, "ARTWORK"); s.icon:SetSize(18, 18); s.icon:SetPoint("LEFT", s, "LEFT", LY.labelX, 0)
        s.word = styled(s, "text", "LEFT"); s.word:SetPoint("LEFT", s.icon, "RIGHT", 6, 0)
        s.have = styled(s, "number", "CENTER"); s.have:SetPoint("CENTER", s, "LEFT", LY.haveX, 0)
        s.est = estMark(s); s.est:SetPoint("LEFT", s.have, "RIGHT", 1, 0)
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
    pin(f, f.reset, { "RIGHT", f, "TOPRIGHT", -4, "status", -LY.statusH / 2 })
    f.status = styled(f, "hint", "LEFT")
    pin(f, f.status, { "LEFT", f, "TOPLEFT", LY.labelX, "status", -LY.statusH / 2 }, { "RIGHT", f.reset, "LEFT", -8 })
    -- The one message (GroupesForm.Validate): red for a mistake, amber for
    -- a state; the line's whole width when Rétablir isn't beside it.
    f.problem = font(f, "GameFontRedSmall", "LEFT")
    pin(f, f.problem, { "LEFT", f, "TOPLEFT", LY.labelX, "status", -LY.statusH / 2 }, { "RIGHT", f.reset, "LEFT", -8 })
    -- Note: its heading and letters on one line, the box under it, full width.
    f.secNote = section(f, "note")
    f.note = noteBox(f, Groupes.NOTE_LISTING, "GROUPS_NOTE_PH_LISTING", function(text) form.note = text; GroupesForm.Draw() end)
    pin(f, f.note.count, { "TOPRIGHT", f, "TOPRIGHT", -4, "note", -2 })
    pin(f, f.note, { "TOPLEFT", f, "TOPLEFT", LY.boxX, "noteBox" }, { "RIGHT", f, "RIGHT", -4 })
    -- Aperçu: the browsing row's own code, in a warm frame.
    f.secPreview = { title = styled(f, "section", "LEFT") }
    pin(f, f.secPreview.title, { "TOPLEFT", f, "TOPLEFT", 4, "preview" })
    local box = CreateFrame("Frame", nil, f)
    pin(f, box, { "TOPLEFT", f, "TOPLEFT", 0, "previewBox" }, { "RIGHT", f, "RIGHT", 0 })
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
    -- In its place when there is no listing to show: why, and what to do.
    f.explain = font(box, "GameFontHighlightSmall", "LEFT")
    f.explain:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -LY.explainTop)
    f.explain:SetPoint("TOPRIGHT", box, "TOPRIGHT", -10, -LY.explainTop)
    f.explain:SetJustifyV("TOP")
    f.explain:SetWordWrap(true)
    f.explain:SetHeight(P().H.listing + 2 * LY.preview - 2 * LY.explainTop)
    f.explain:Hide()
    f.error = font(f, "GameFontRedSmall", "RIGHT")
    pin(f, f.error, { "TOPRIGHT", f, "TOPRIGHT", -4, "preview", -2 })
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
    foot.go:SetMotionScriptsWhileDisabled(true)
    foot.go:SetScript("OnEnter", function(self) if self.tip and not self:IsEnabled() then P().TipLines(self, self.tip) end end)
    foot.go:SetScript("OnLeave", function() GameTooltip:Hide() end)
    foot.remove = P().SecondaryButton(foot, 140, S.button, function()
        local c = cur and cur.src.core()
        if c then c.TakeDown() end
        GroupesForm.Close()
    end)
    foot.remove:SetPoint("RIGHT", foot.go, "LEFT", -6, 0)
    foot:Hide()
    f.foot = foot
    placePins(f, Y)
    f.rows = 1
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
    f.instLabel = styled(f, "status", "LEFT"); f.instLabel:SetPoint("LEFT", f.kind, "RIGHT", 12, 0)
    f.inst = dropdown(f, 150, function()
        local out = { { value = 0, text = L("GROUPS_ANY_INSTANCE") } }
        for _, a in ipairs(GroupesForm.Activities(avail.kind)) do out[#out + 1] = { value = a.id, text = a.name } end
        return out
    end, function(v) return avail.activity == v end, function(v)
        avail.activity = v
        GroupesForm.Draw()
    end)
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
    f.onlyWord = styled(f, "text", "LEFT"); f.onlyWord:SetPoint("LEFT", f.only, "RIGHT", 4, 0)
    f.noteLabel = styled(f, "status", "LEFT")
    f.note = noteBox(f, Groupes.NOTE_FLAG, "GROUPS_NOTE_PH_AVAIL", function(text) avail.note = text end)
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
    local members, leaderName = src.members()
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
    return out, have, unknown, est, leaderName
end
GroupesForm.GroupInfo = groupInfo

-- The form's numbers: capacity, free spots (nil: no capacity), the roles
-- wanted. The size is the client's (what the core checks); the records give
-- names and roles, and a member without one counts as an unknown role.
function GroupesForm.Numbers(src, me)
    local list, have, unknown, est, leaderName = groupInfo(src, me)
    local a = P().Activity(form.activity)
    local cap = Groupes.Capacity(form.kind, a and a.max)
    local size = math.max(me and me.size or 1, #list, 1)
    unknown = unknown + (size - math.max(#list, 1))
    local free = cap and math.max(0, cap - size) or nil
    return { list = list, have = have, est = est, unknown = unknown, cap = cap, size = size, free = free,
             full = cap ~= nil and size == cap, over = cap ~= nil and size > cap, leaderName = leaderName,
             need = GroupesForm.Need(form.kind, have, free, form.manual, cap), activity = a }
end

-- An activity is chosen: a dungeon's or a raid's instance, or Autre's (none
-- is one of Autre's choices, with a note).
function GroupesForm.Picked()
    return form.activity ~= nil and (form.activity ~= 0 or form.kind == "a")
end

-- Too many members for the activity: its capacity, and what to do.
function GroupesForm.OverText(n)
    return L("GROUPS_OVER_BODY", n.activity and n.activity.name or P().KindText(form.kind), n.cap or 0)
end

-- What stops Publier, the most relevant first, and how the form shows it:
-- one result for the button (and its tooltip), the controls, the line under
-- the grid, the counters, the preview and Submit. { key, text (the line's;
-- none for a state the counters and the preview already show), level
-- ("error": input to fix, red; "info": a state, amber), locked (the roles'
-- controls off), readonly (the whole draft: not the leader), preview
-- ("listing", "over", "pick"), tip (Publier's tooltip) }; no key: ready.
-- me: the player as MeFor gives it (leading or not).
function GroupesForm.Validate(n, me)
    local v = { preview = "listing", locked = false }
    local function stop(key, text, level, locked, preview, tip)
        v.key, v.text, v.level, v.locked, v.preview = key, text, level, locked == true, preview or "listing"
        v.tip = tip or (text and { { text } })
        return v
    end
    if me and me.inGroup and not me.isLeader then
        v.readonly = true
        local name = n.leaderName
        return stop("leader", name and L("GROUPS_LEADER_POST", esc(name)) or L("GROUPS_LIST_ERR_leader"), "info", true)
    end
    if not GroupesForm.Picked() then
        return stop("activity", nil, "info", true, "pick", { { L(form.kind == "r" and "GROUPS_PICK_BODY_r" or "GROUPS_PICK_BODY_d") } })
    end
    if form.kind == "a" and form.activity == 0 and Groupes.CleanNote(form.note or "", Groupes.NOTE_LISTING) == "" then
        return stop("note", L("GROUPS_LIST_ERR_note"), "info")
    end
    if n.over then
        return stop("over", nil, "info", true, "over", { { L("GROUPS_OVER_TITLE") }, { GroupesForm.OverText(n), 1, 1, 1 } })
    end
    if n.full then return stop("full", nil, "info", true, nil, { { L("GROUPS_NEED_FULL") }, { L("GROUPS_FULL"), 1, 1, 1 } }) end
    local top = PP.API.LevelCap()
    if top and (form.minLevel or 0) > top then return stop("level", L("GROUPS_MIN_OVER", top), "error") end
    if n.need.total == 0 then return stop("need", L("GROUPS_NO_NEED"), "error") end
    return v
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
    if v < 0 or (delta > 0 and (n.cap and n.need.total >= n.free or v > GroupesForm.ROLE_MAX)) then return end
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

-- First names for the elements ("First Surname"): two members with the same
-- first name keep their surname's initial ("Hugo É."), and two still alike
-- their whole names.
function GroupesForm.FirstNames(full)
    local first, count = {}, {}
    for i, s in ipairs(full) do
        first[i] = s:match("^(%S+)") or s
        count[first[i]] = (count[first[i]] or 0) + 1
    end
    local out, alike = {}, {}
    for i, s in ipairs(full) do
        local initial = count[first[i]] > 1 and s:match("^%S+%s+([%z\1-\127\194-\244][\128-\191]*)")
        out[i] = count[first[i]] == 1 and first[i] or (initial and (first[i] .. " " .. initial .. ".") or s)
        alike[out[i]] = (alike[out[i]] or 0) + 1
    end
    for i in ipairs(out) do if alike[out[i]] > 1 then out[i] = full[i] end end
    return out
end

-- How the members' elements sit, each as wide as its name, in w: on one
-- line, or for 4 or 5 members on two (as many on the first as it holds).
-- The whole names first (one line, then two), then the first names (the
-- same), then those cut to equal shares of each line (the client's ellipsis,
-- never inside a character). { names, widths, cut, row = { [i] = 1 or 2 },
-- rows }.
function GroupesForm.ChipRows(full, w, measure)
    local n = #full
    local res = { names = {}, widths = {}, cut = {}, row = {}, rows = 1 }
    if n == 0 then return res end
    local two = n >= 4
    local function widthsOf(list)
        local ws = {}
        for i, s in ipairs(list) do
            measure:SetText(s)
            ws[i] = math.ceil(measure:GetUnboundedStringWidth() or 0) + 1
        end
        return ws
    end
    local function lineW(ws, a, b)
        local sum = (b - a) * LY.chipGap
        for i = a, b do sum = sum + ws[i] + GroupesForm.CHIP_FIXED end
        return sum
    end
    -- The last on the first line, or nil when they don't fit.
    local function split(ws)
        if lineW(ws, 1, n) <= w then return n end
        if not two then return nil end
        local k = 0
        while k < n and lineW(ws, 1, k + 1) <= w do k = k + 1 end
        if k > 0 and lineW(ws, k + 1, n) <= w then return k end
        return nil
    end
    local firsts = GroupesForm.FirstNames(full)
    for _, list in ipairs({ full, firsts }) do
        local ws = widthsOf(list)
        local k = split(ws)
        if k then
            for i = 1, n do res.names[i], res.widths[i], res.cut[i], res.row[i] = list[i], ws[i], false, i <= k and 1 or 2 end
            res.rows = k < n and 2 or 1
            measure:SetText("")
            return res
        end
    end
    -- Cut: the first names, half on each line when two; on each, the
    -- shortest keep their width while under an equal share of what is left.
    local ws = widthsOf(firsts)
    local k = two and math.ceil(n / 2) or n
    for r, span in ipairs(two and { { 1, k }, { k + 1, n } } or { { 1, n } }) do
        local a, b = span[1], span[2]
        local m = b - a + 1
        local left = w - (m - 1) * LY.chipGap - m * GroupesForm.CHIP_FIXED
        local order = {}
        for i = a, b do order[#order + 1] = i end
        table.sort(order, function(x, y) if ws[x] ~= ws[y] then return ws[x] < ws[y] end return x < y end)
        for j, i in ipairs(order) do
            local share = math.floor(left / (m - j + 1))
            res.widths[i] = math.max(10, math.min(ws[i], share))
            res.names[i], res.cut[i], res.row[i] = firsts[i], ws[i] > res.widths[i], r
            left = left - res.widths[i]
        end
    end
    res.rows = two and 2 or 1
    measure:SetText("")
    return res
end

-- A role's count partly estimated: what that means, then the count, how
-- many are confirmed and how many estimated.
function GroupesForm.EstTip(r, have, est, click)
    local tip = { { L("GROUPS_EST_TITLE") }, { L("GROUPS_EST"), 0.8, 0.8, 0.8 },
                  { L("GROUPS_SUM_ROLE", P().RoleWord(r), have), 1, 0.82, 0 },
                  { L("GROUPS_EST_CONFIRMED", have - est), 1, 1, 1 }, { L("GROUPS_EST_GUESSED", est), 1, 1, 1 } }
    if click then tip[#tip + 1] = { L("GROUPS_EST_CLICK"), 0.2, 0.9, 0.2 } end
    return tip
end

-- The members whose class can't be read: how many, why their role isn't
-- counted, then their names (the first UNKNOWN_NAMES, then how many more).
function GroupesForm.UnknownTip(list, count)
    local tip = { { GroupesForm.UnknownText(count) }, { L("GROUPS_SUM_UNKNOWN_TIP"), 1, 1, 1 } }
    local seen = 0
    for _, it in ipairs(list) do
        if it.unknown then
            seen = seen + 1
            if seen <= GroupesForm.UNKNOWN_NAMES then tip[#tip + 1] = { esc(it.mem.name or "?"), 0.8, 0.8, 0.8 } end
        end
    end
    local shown = math.min(seen, GroupesForm.UNKNOWN_NAMES)
    local more = count - shown
    if more > 0 and shown > 0 then tip[#tip + 1] = { more == 1 and L("GROUPS_TIP_MORE1") or L("GROUPS_TIP_MORE", more), 0.8, 0.8, 0.8 } end
    return tip
end

-- More than 5 members: each role's icon and count (a "?" when part of it is
-- estimated), then the members whose role is unknown (none: not shown),
-- each with its tooltip. The size is in Votre groupe's header.
function GroupesForm.DrawSummary(f, n)
    for _, g in ipairs(f.sum) do
        local r = g.role
        local count = r == "u" and n.unknown or (n.have[r] or 0)
        local est = r == "u" and 0 or (n.est[r] or 0)
        g:SetShown(r ~= "u" or count > 0)
        if r == "u" then
            setUnknown(g.icon)
            g.tip = GroupesForm.UnknownTip(n.list, count)
        else
            P().SetRole(g.icon, r)
            g.tip = est > 0 and GroupesForm.EstTip(r, count, est, false) or { { L("GROUPS_SUM_ROLE", P().RoleWord(r), count) } }
        end
        g.count:SetText(tostring(count))
        g.est:SetShown(est > 0)
        local w = LY.chipRole + LY.sumCountGap + math.ceil(g.count:GetUnboundedStringWidth() or 0)
        if est > 0 then w = w + 1 + math.ceil(g.est:GetUnboundedStringWidth() or 0) end
        g:SetWidth(w)
    end
end

-- Dans le groupe, for one role: "—" for none; else the count, white, with a
-- small amber "?" when part of it is only estimated from a class with
-- several roles (its tooltip says what that means, and how many).
function GroupesForm.HaveCell(s, have, est, click)
    s.haveHit.tip = nil
    s.est:Hide()
    if have == 0 then
        s.have:SetText("—")
        s.have:SetTextColor(unpack(P().STYLE.font.sep[3]))
        return
    end
    s.have:SetText(tostring(have))
    s.have:SetTextColor(1, 1, 1)
    if est > 0 then
        s.est:Show()
        s.haveHit.tip = GroupesForm.EstTip(s.role, have, est, click)
    end
end

-- Editing a listing that has ended since (the lead passed, its hour over,
-- taken down): the draft stays, as a new listing's, under "Réglages repris
-- de votre annonce précédente"; Publier posts it (Codex on 6c11c35). True
-- when it switched.
local function syncEditing(m)
    if not form.editing then return false end
    local mine = m and m.mine
    if mine and not mine.ended and mine.id == form.editId then return false end
    form.editing, form.editId, form.restored = false, nil, true
    return true
end

local function drawPublish(src, m, me)
    syncEditing(m)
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
    end
    f.instLabel:SetText(L("GROUPS_INSTANCE"))
    P().SetArt(f.thumb, form.activity, form.kind)
    -- Nothing chosen (a raid group's start): the menu's own placeholder.
    f.inst.defaultText = L(form.kind == "r" and "GROUPS_PICK_r" or "GROUPS_PICK_d")
    if f.inst.SetDefaultText then f.inst:SetDefaultText(f.inst.defaultText) end
    ddText(f.inst)
    f.minLabel:SetText(L("GROUPS_MIN_LEVEL"))
    local sug = n.activity and n.activity.minLevel or 0
    if form.minLevel == nil then form.minLevel = sug end
    local minText = form.minLevel > 0 and tostring(form.minLevel) or ""
    if f.min:GetText() ~= minText and not f.min:HasFocus() then f.min:SetText(minText) end
    -- What stops Publier, if anything: one result for everything below.
    local v = GroupesForm.Validate(n, me)
    -- Not the leader: the draft kept as it is, nothing to change until the
    -- lead comes back (Annuler only).
    local ro = v.readonly == true
    for _, rb in ipairs(f.kinds) do rb:SetEnabled(not form.editing and not ro) end
    f.inst:SetEnabled(not ro)
    for _, box in ipairs({ f.min, f.note }) do
        if ro then box:ClearFocus(); box:Disable() else box:Enable() end
    end
    -- The reset: greyed at the instance's minimum; its tooltip names it.
    local atDefault = form.minLevel == sug
    resetEnabled(f.minReset, not atDefault and not ro)
    f.minReset.tip = { { sug > 0 and L("GROUPS_MIN_TIP", sug) or L("GROUPS_MIN_TIP_NONE") } }
    if not atDefault and not ro then f.minReset.tip[2] = { L("GROUPS_MIN_RESET"), 1, 1, 1 } end
    local picked = GroupesForm.Picked()
    -- Nothing to recruit for (yet): the roles wanted read 0, set values kept.
    local idle = v.key == "over" or v.key == "full" or v.key == "activity"
    -- Votre groupe: its size against the activity's, or the size alone.
    f.secGroup.title:SetText(L("GROUPS_SEC_GROUP"))
    local groupText
    if not picked or not n.cap then groupText = n.size == 1 and L("GROUPS_FREE_ANY1") or L("GROUPS_FREE_ANY", n.size)
    elseif n.over then groupText = L("GROUPS_SIZE_OVER", n.size, n.cap)
    else
        local sizeText = P().SizeText(n.size, n.cap)
        groupText = n.free == 1 and L("GROUPS_FREE1", sizeText) or L("GROUPS_FREEN", sizeText, n.free)
    end
    f.secGroup.right:SetText(groupText)
    if picked and n.over then f.secGroup.right:SetTextColor(unpack(GroupesForm.AMBER)) else f.secGroup.right:SetTextColor(1, 1, 1) end
    local small = n.size <= 5
    local W = f:GetWidth()
    if not W or W <= 0 then W = GroupesForm.WIDTH end
    local lay = { names = {}, widths = {}, cut = {}, row = {}, rows = 1 }
    if small then
        local plain = {}
        for i, it in ipairs(n.list) do plain[i] = it.mem.name or "?" end
        lay = GroupesForm.ChipRows(plain, W - 8, f.measure)
    end
    -- Two lines of members: everything under them moves down.
    if f.rows ~= lay.rows then
        f.rows = lay.rows
        placePins(f, GroupesForm.Y(lay.rows))
    end
    local Y = GroupesForm.Y(lay.rows)
    local x = { 4, 4 }
    for i, chip in ipairs(f.chips) do
        local it = small and n.list[i]
        chip:SetShown(it ~= nil and it ~= false)
        if it then
            local nw, line = lay.widths[i], lay.row[i]
            chip:ClearAllPoints()
            chip:SetPoint("TOPLEFT", f, "TOPLEFT", x[line], Y.chips - (line - 1) * (LY.chipH + LY.chipRowGap))
            chip.name:SetWidth(nw)
            chip:SetWidth(GroupesForm.CHIP_FIXED + nw)
            x[line] = x[line] + GroupesForm.CHIP_FIXED + nw + LY.chipGap
            chip.mem = it.mem
            chip:SetEnabled(not ro)
            local token = it.mem.classToken
            chip.class:SetDesaturated(false)
            chip.class:SetAlpha(1)
            chip.class:SetTexture(PP.Annuaire.ART.classes)
            PP.Annuaire.ClassIcon(chip.class, token)
            if not chip.class:IsShown() then
                setUnknown(chip.class)
                chip.class:Show()
            end
            local colors = rawget(_G, "RAID_CLASS_COLORS")
            local cc = token and type(colors) == "table" and colors[token]
            local shownName = esc(lay.names[i])
            chip.name:SetText(cc and cc.colorStr and ("|c" .. cc.colorStr .. shownName .. "|r") or shownName)
            -- The role right after the name: solid once set, faint while
            -- only guessed from the class, none while the class is unknown.
            local multi = it.multi
            chip.role:SetShown(not it.unknown)
            if not it.unknown then P().SetRole(chip.role, it.role) end
            chip.mark:SetColorTexture(1, 0.82, 0, multi > 1 and (it.set and 0.45 or 0.15) or 0)
            chip.role:SetAlpha(multi > 1 and not it.set and 0.7 or 1)
            -- Lit under the pointer only when a click changes something.
            chip.hl:SetAlpha(multi > 1 and not ro and 0.5 or 0)
            local word = P().RoleWord(it.role)
            local click = not ro and { L("GROUPS_TIP_CLICK"), 0.2, 0.9, 0.2 } or nil
            if it.unknown then
                chip.tip = { { L("GROUPS_TIP_UNKNOWN") }, { L("GROUPS_TIP_UNKNOWN_BODY"), 1, 1, 1 }, click }
            elseif multi < 2 then
                chip.tip = { { word }, { L("GROUPS_TIP_ONLY", token and (rawget(_G, "LOCALIZED_CLASS_NAMES_MALE") or {})[token] or "?"), 1, 1, 1 } }
            elseif it.mem.me then
                chip.tip = { { L("GROUPS_TIP_ME") }, { L("GROUPS_TIP_ME_BODY"), 1, 1, 1 }, click }
            elseif it.set then
                chip.tip = { { L("GROUPS_TIP_SET") }, { L("GROUPS_TIP_SET_BODY"), 1, 1, 1 }, click }
            else
                chip.tip = { { L("GROUPS_TIP_GUESS") }, { L("GROUPS_TIP_GUESS_BODY"), 1, 1, 1 },
                             not ro and { L("GROUPS_TIP_GUESS_CLICK"), 0.2, 0.9, 0.2 } or nil }
            end
            -- A name shortened on its element: whole in its tooltip, first.
            if lay.names[i] ~= (it.mem.name or "?") or lay.cut[i] then
                table.insert(chip.tip, 1, { cc and cc.colorStr and ("|c" .. cc.colorStr .. esc(it.mem.name) .. "|r") or esc(it.mem.name) })
            end
        end
    end
    if small then
        for _, g in ipairs(f.sum) do g:Hide() end
    else
        GroupesForm.DrawSummary(f, n)
    end
    -- Rôles recherchés: Rôle · Dans le groupe · Recherchés. Its counter: the
    -- spots allocated, or the group's state when there is none to recruit.
    local need = n.need
    f.secNeed.title:SetText(L("GROUPS_SEC_NEED"))
    local counter, counterTip, colour = "", nil, { 0.89, 0.83, 0.66 }
    if v.key == "full" then counter, colour = L("GROUPS_NEED_FULL"), GroupesForm.AMBER
    elseif v.key == "over" then counter, colour = L("GROUPS_NEED_OVER"), GroupesForm.AMBER
    elseif picked and n.cap then
        counter = L("GROUPS_NEED_OF", need.total, n.free)
        counterTip = { { L("GROUPS_NEED_TIP_TITLE") }, { L("GROUPS_NEED_TIP", need.total, n.free), 1, 1, 1 } }
    end
    f.secNeed.right:SetText(counter)
    f.secNeed.right:SetTextColor(unpack(colour))
    f.needHit.tip = counterTip
    f.head.role:SetText(L("GROUPS_GRID_ROLE"))
    f.head.have:SetText(L("GROUPS_GRID_HAVE"))
    f.head.need:SetText(L("GROUPS_GRID_NEED"))
    for _, s in ipairs(f.steppers) do
        local r = s.role
        P().SetRole(s.icon, r)
        s.word:SetText(P().RoleWord(r))
        GroupesForm.HaveCell(s, n.have[r] or 0, n.est[r] or 0, small and not ro)
        s.value:SetText(idle and 0 or need.need[r])
        s.dec:SetEnabled(not v.locked and need.need[r] > 0)
        s.inc:SetEnabled(not v.locked and (n.cap and need.total < n.free or not n.cap and need.need[r] < GroupesForm.ROLE_MAX))
        s.mark:SetShown(not idle and need.manual[r] == true)
    end
    -- Under the grid: the one message (red, a mistake; amber, a state), else
    -- the members whose role nobody knows (a raid's are on its line). On the
    -- right, Rétablir les rôles suggérés when it would change something and
    -- the roles can be changed; its place kept, so nothing moves.
    local resetShown = need.differs == true and not v.locked
    f.reset:SetShown(resetShown)
    iconLinkText(f.reset, L("GROUPS_RESET_SUGGEST"))
    f.reset.tip = { { L("GROUPS_RESET_TIP_TITLE") }, { L("GROUPS_RESET_TIP"), 1, 1, 1 } }
    if need.anyManual then f.reset.tip[3] = { L("GROUPS_MANUAL_HINT"), 0.8, 0.8, 0.8 } end
    f.problem:SetText(v.text or "")
    f.problem:SetTextColor(unpack(v.level == "info" and GroupesForm.AMBER or GroupesForm.RED))
    if resetShown then f.problem:SetPoint("RIGHT", f.reset, "LEFT", -8, 0)
    else f.problem:SetPoint("RIGHT", f, "TOPRIGHT", -4, Y.status - LY.statusH / 2) end
    f.status:SetText(not v.text and small and n.unknown > 0 and GroupesForm.UnknownText(n.unknown) or "")
    -- Note
    f.secNote.title:SetText(L("GROUPS_SEC_NOTE"))
    setBox(f.note, form.note or "", Groupes.NOTE_LISTING)
    -- Aperçu: the browsing row's own code, on a listing made of the form;
    -- none for a group the activity can't hold, or before one is chosen:
    -- why, and what to do, in its place.
    f.secPreview.title:SetText(L(v.preview == "over" and "GROUPS_OVER_TITLE" or "GROUPS_SEC_PREVIEW"))
    f.preview:SetShown(v.preview == "listing")
    f.explain:SetShown(v.preview ~= "listing")
    if v.preview == "over" then
        f.explain:SetText(GroupesForm.OverText(n))
    elseif v.preview == "pick" then
        f.explain:SetText(L(form.kind == "r" and "GROUPS_PICK_BODY_r" or "GROUPS_PICK_BODY_d"))
    else
        f.explain:SetText("")
        local pw = f.previewBox:GetWidth()
        if pw and pw > 0 then f.preview:SetWidth(pw) end
        P().DrawRow(f.preview, { kind = "listing", key = "preview", l = {
            guid = me.guid, name = me.guid and src.byGuid(me.guid) and src.byGuid(me.guid).name or "", kind = form.kind,
            activity = form.activity, need = need.need, size = n.size, capacity = n.cap, minLevel = form.minLevel,
            note = Groupes.CleanNote(form.note or "", Groupes.NOTE_LISTING), start = GetTime() }, h = P().H.listing })
    end
    f.error:SetText(form.error or "")
    -- Footer: Publier only when nothing stops it.
    f.foot.cancel:SetText(L("GROUPS_CANCEL"))
    f.foot.go:SetText(L(form.editing and "GROUPS_UPDATE" or "GROUPS_PUBLISH_BTN"))
    f.foot.go:SetEnabled(v.key == nil)
    f.foot.go.tip = v.tip
    f.foot.remove:SetShown(form.editing == true)
    f.foot.remove:SetText(L("GROUPS_REMOVE_LISTING"))
end

-- The game's finder plays the queue sound when the player posts or updates
-- their own listing (Blizzard_LFGVanilla_Listing.lua, LFG_LIST_ACTIVE_ENTRY_UPDATE);
-- the board plays the same on posting, updating and listing oneself (the owner,
-- 2026-12-04). Its own click's feedback, so no setting: the game's sound settings.
GroupesForm.SOUND_POSTED = 8458   -- SOUNDKIT.PVP_ENTER_QUEUE, build 71139
local function postedSound()
    local play = rawget(_G, "PlaySound")
    local kits = rawget(_G, "SOUNDKIT")
    local kit = type(kits) == "table" and kits.PVP_ENTER_QUEUE or GroupesForm.SOUND_POSTED
    if type(play) == "function" then pcall(play, kit) end
end

function GroupesForm.Submit()
    if not cur then return end
    local c = cur.src.core()
    if not c then return end
    -- Checked again now, from the group as it is: a form drawn before a
    -- change never posts what it no longer allows (the core checks too).
    local m = c.Model()
    -- Mettre à jour clicked on a listing that ended before the form was
    -- redrawn: shown as the new listing it now is, never posted from that
    -- click.
    if syncEditing(m) then
        form.error = nil
        GroupesForm.Draw()
        return
    end
    local me = P().MeFor(cur.src, m)
    local n = GroupesForm.Numbers(cur.src, me)
    if GroupesForm.Validate(n, me).key then
        form.error = nil
        GroupesForm.Draw()
        return
    end
    local spec = { kind = form.kind, activity = form.activity or 0, need = n.need.need, minLevel = form.minLevel or 0,
                   note = form.note or "" }
    local ok, why
    if form.editing then ok, why = c.Edit(spec) else ok, why = c.List(spec) end
    if ok then
        postedSound()
        GroupesForm.Close()
    else
        form.error = P().Reason("GROUPS_LIST_ERR_", why)
        GroupesForm.Draw()
    end
end

--------------------------------------------------------------------------------
-- The availability panel, drawn
--------------------------------------------------------------------------------

-- The panel's own column: its labels are short (Activité, Rôles, Note), so
-- its fields start after the widest of them, not at the publish form's
-- column, and the instance's menu takes what is left of its line, its right
-- end inside the panel (at the form's column it ran past the finder).
local function layoutAvail(f)
    local col = LY.labelX + LY.availGap + math.max(f.actLabel:GetStringWidth() or 0,
        f.rolesLabel:GetStringWidth() or 0, f.noteLabel:GetStringWidth() or 0)
    f.kind:SetPoint("TOPLEFT", f, "TOPLEFT", col, -35)
    f.inst:ClearAllPoints()
    f.inst:SetPoint("TOPLEFT", f.kind, "TOPRIGHT", 12 + (f.instLabel:GetStringWidth() or 0) + 6, 0)
    f.inst:SetPoint("TOPRIGHT", f, "TOPRIGHT", -LY.availRight, -35)
    f.only:SetPoint("TOPLEFT", f, "TOPLEFT", col + 4, -67)
    placeNote(f, f.note, f.noteLabel, -96, col)
    return col
end

local function drawAvail(src, m, me)
    local f = ui.avail
    ui.publish:Hide(); ui.publish.foot:Hide(); ui.guildOnly:Hide()
    f:Show(); f.foot:Show()
    f.title:SetText(L("GROUPS_AVAIL_TITLE"))
    f.sub:SetText(L("GROUPS_AVAIL_FOR"))
    f.actLabel:SetText(L("GROUPS_ACTIVITY"))
    f.instLabel:SetText(L("GROUPS_INSTANCE"))
    f.rolesLabel:SetText(L("GROUPS_ROLES"))
    f.noteLabel:SetText(L("GROUPS_SEC_NOTE"))
    local col = layoutAvail(f)
    ddText(f.kind)
    local showInst = avail.kind == "d" or avail.kind == "r"
    f.instLabel:SetShown(showInst); f.inst:SetShown(showInst)
    if showInst then ddText(f.inst) end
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
            cb:SetPoint("TOPLEFT", f, "TOPLEFT", col + x, -66)
            cb:SetChecked(avail.roles[cb.role] == true)
            P().SetRole(cb.icon, cb.role)
            cb.word:SetText(P().RoleWord(cb.role))
            x = x + 100
        end
    end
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
        postedSound()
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
