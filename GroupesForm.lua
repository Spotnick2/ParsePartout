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
GroupesForm.FOOTER_H = 32
GroupesForm.AVAIL_H = 120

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
    return { need = need, manual = isMan, total = n, free = free, over = math.max(0, n - free),
             anyManual = isMan.t or isMan.h or isMan.d }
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
local function button(parent, w, h, fn) return P().Button(parent, w, h, fn) end

local function section(parent, y, key)
    local t = font(parent, "GameFontNormalMed1", "LEFT")
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, y)
    local line = parent:CreateTexture(nil, "BORDER")
    line:SetColorTexture(0.79, 0.64, 0.29, 0.35)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", 2, y - 16)
    line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -2, y - 16)
    local right = font(parent, "GameFontHighlightSmall", "RIGHT")
    right:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, y - 2)
    return { title = t, right = right, key = key }
end

local function dropdown(parent, w, items, isSelected, select)
    local tpl = PP.Annuaire.Template("WowStyle1DropdownTemplate", "UIPanelButtonTemplate")
    local dd = CreateFrame(tpl == "UIPanelButtonTemplate" and "Button" or "DropdownButton", nil, parent, tpl)
    dd:SetSize(w, 20)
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
    cb.label = font(cb, "GameFontHighlight", "LEFT")
    cb.label:SetPoint("LEFT", cb, "RIGHT", 3, 0)
    cb:SetScript("OnClick", onClick)
    return cb
end

local function noteBox(parent, w, max, onChange)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(w, 20)
    box:SetAutoFocus(false)
    GroupesForm.LimitLetters(box, max)
    box.count = font(parent, "GameFontDisableSmall", "LEFT")
    box.count:SetPoint("LEFT", box, "RIGHT", 6, 0)
    box:SetScript("OnTextChanged", function(self, user)
        if user then onChange(self:GetText()) end
        self.count:SetText(GroupesForm.Letters(self:GetText()) .. "/" .. max)
    end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return box
end

local function setBox(box, text, max)
    if box:GetText() ~= text then box:SetText(text) end
    box.count:SetText(GroupesForm.Letters(text) .. "/" .. max)
end

local function buildPublish(page)
    local f = CreateFrame("Frame", nil, page)
    f:SetPoint("TOPLEFT", page, "TOPLEFT", 8, -(P().LIST_TOP + 2))
    f:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -8, GroupesForm.FOOTER_H + 6)
    f:Hide()
    -- Activité
    f.secActivity = section(f, 0)
    f.restored = f.secActivity.right
    f.kindLabel = font(f, "GameFontNormal", "LEFT"); f.kindLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -24)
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
        rb:SetPoint("TOPLEFT", f, "TOPLEFT", 120 + (i - 1) * 90, -22)
        f.kinds[i] = rb
    end
    f.instLabel = font(f, "GameFontNormal", "LEFT"); f.instLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -50)
    f.thumbBorder = f:CreateTexture(nil, "BORDER")
    f.thumbBorder:SetColorTexture(unpack(P().BORDER))
    f.thumbBorder:SetSize(50, 30)
    f.thumbBorder:SetPoint("TOPLEFT", f, "TOPLEFT", 118, -44)
    f.thumb = f:CreateTexture(nil, "ARTWORK")
    f.thumb:SetSize(48, 28)
    f.thumb:SetPoint("CENTER", f.thumbBorder, "CENTER")
    f.inst = dropdown(f, 200, function()
        local out = {}
        for _, a in ipairs(GroupesForm.Activities(form.kind)) do out[#out + 1] = { value = a.id, text = a.name } end
        if form.kind == "a" then table.insert(out, 1, { value = 0, text = L("GROUPS_NO_INSTANCE") }) end
        return out
    end, function(v) return form.activity == v end, function(v)
        form.activity, form.minLevel = v, nil
        GroupesForm.Draw()
    end)
    f.inst:SetPoint("LEFT", f.thumbBorder, "RIGHT", 8, 0)
    f.minLabel = font(f, "GameFontNormal", "LEFT"); f.minLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -82)
    f.min = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.min:SetSize(30, 20)
    f.min:SetAutoFocus(false)
    f.min:SetNumeric(true)
    f.min:SetMaxLetters(2)
    f.min:SetPoint("TOPLEFT", f, "TOPLEFT", 124, -78)
    f.min:SetScript("OnTextChanged", function(self, user)
        if user then form.minLevel = tonumber(self:GetText()) or 0; GroupesForm.Draw() end
    end)
    f.min:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.min:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    f.minHint = font(f, "GameFontDisableSmall", "LEFT"); f.minHint:SetPoint("LEFT", f.min, "RIGHT", 8, 0)
    -- Votre groupe
    f.secGroup = section(f, -104)
    f.chips = {}
    for i = 1, 5 do
        local chip = CreateFrame("Button", nil, f)
        chip:SetSize(84, 22)
        chip:SetPoint("TOPLEFT", f, "TOPLEFT", 4 + (i - 1) * 88, -126)
        chip.bg = chip:CreateTexture(nil, "BACKGROUND"); chip.bg:SetAllPoints(chip); chip.bg:SetColorTexture(1, 1, 1, 0.05)
        chip.name = font(chip, "GameFontHighlightSmall", "LEFT")
        chip.name:SetPoint("LEFT", chip, "LEFT", 3, 0); chip.name:SetPoint("RIGHT", chip, "RIGHT", -20, 0)
        chip.mark = chip:CreateTexture(nil, "BORDER"); chip.mark:SetSize(18, 18)
        chip.mark:SetPoint("RIGHT", chip, "RIGHT", -1, 0)
        chip.role = chip:CreateTexture(nil, "ARTWORK"); chip.role:SetSize(14, 14)
        chip.role:SetPoint("CENTER", chip.mark, "CENTER")
        chip:SetScript("OnClick", function(self) GroupesForm.CycleRole(self.mem) end)
        chip:SetScript("OnEnter", function(self)
            if self.tip then P().TipLines(self, self.tip) end
        end)
        chip:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.chips[i] = chip
    end
    f.bigText = font(f, "GameFontHighlight", "LEFT"); f.bigText:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -130)
    f.guess = font(f, "GameFontDisableSmall", "LEFT"); f.guess:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -152)
    -- Rôles recherchés
    f.secNeed = section(f, -170)
    f.steppers = {}
    for i, r in ipairs({ "t", "h", "d" }) do
        local s = CreateFrame("Frame", nil, f)
        s:SetSize(136, 22)
        s:SetPoint("TOPLEFT", f, "TOPLEFT", 4 + (i - 1) * 140, -192)
        s.icon = s:CreateTexture(nil, "ARTWORK"); s.icon:SetSize(14, 14); s.icon:SetPoint("LEFT", s, "LEFT", 0, 0)
        s.word = font(s, "GameFontHighlightSmall", "LEFT"); s.word:SetPoint("LEFT", s.icon, "RIGHT", 3, 0)
        s.dec = button(s, 22, 20, function() GroupesForm.Step(r, -1) end)
        s.dec:SetText("-")
        s.dec:SetPoint("LEFT", s, "LEFT", 62, 0)
        s.value = font(s, "GameFontHighlight", "CENTER"); s.value:SetWidth(18); s.value:SetPoint("LEFT", s.dec, "RIGHT", 1, 0)
        s.inc = button(s, 22, 20, function() GroupesForm.Step(r, 1) end)
        s.inc:SetText("+")
        s.inc:SetPoint("LEFT", s.value, "RIGHT", 1, 0)
        s.mark = s:CreateTexture(nil, "OVERLAY"); s.mark:SetSize(6, 6); s.mark:SetPoint("LEFT", s.inc, "RIGHT", 3, 0)
        s.mark:SetColorTexture(1, 0.82, 0, 1)
        s.role = r
        f.steppers[i] = s
    end
    f.status = font(f, "GameFontDisableSmall", "LEFT"); f.status:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -218)
    f.reset = CreateFrame("Button", nil, f)
    f.reset:SetSize(140, 14)
    f.reset.text = font(f.reset, "GameFontNormalSmall", "LEFT"); f.reset.text:SetAllPoints(f.reset)
    f.reset:SetPoint("LEFT", f.status, "RIGHT", 8, 0)
    f.reset:SetScript("OnClick", function() form.manual = {}; GroupesForm.Draw() end)
    f.problem = font(f, "GameFontRedSmall", "LEFT"); f.problem:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -234)
    -- Note
    f.secNote = section(f, -250)
    f.note = noteBox(f, 360, Groupes.NOTE_LISTING, function(text) form.note = text; GroupesForm.Draw() end)
    f.note:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -272)
    -- Aperçu
    f.secPreview = section(f, -298)
    f.preview = P().MakeRow("listing", f)
    f.preview:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -318)
    f.preview:SetSize(P().WIDTH, P().H.listing)
    f.preview:EnableMouse(false)
    f.error = font(f, "GameFontRedSmall", "LEFT")
    f.error:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 4, 2)
    -- Footer: Annuler, Retirer l'annonce (editing), Publier / Mettre à jour.
    local foot = CreateFrame("Frame", nil, page)
    foot:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 6, 4)
    foot:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -6, 4)
    foot:SetHeight(GroupesForm.FOOTER_H)
    foot.cancel = button(foot, 90, 22, GroupesForm.Close)
    foot.cancel:SetPoint("BOTTOMLEFT", foot, "BOTTOMLEFT", 2, 2)
    foot.go = button(foot, 120, 22, function() GroupesForm.Submit() end)
    foot.go:SetPoint("BOTTOMRIGHT", foot, "BOTTOMRIGHT", -2, 2)
    foot.remove = button(foot, 130, 22, function()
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
    local f = CreateFrame("Frame", nil, page)
    f:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 6, GroupesForm.FOOTER_H + 4)
    f:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -6, GroupesForm.FOOTER_H + 4)
    f:SetHeight(GroupesForm.AVAIL_H - GroupesForm.FOOTER_H)
    f.bg = f:CreateTexture(nil, "BACKGROUND"); f.bg:SetAllPoints(f); f.bg:SetColorTexture(0.12, 0.10, 0.06, 0.95)
    f.edge = f:CreateTexture(nil, "BORDER"); f.edge:SetColorTexture(0.79, 0.64, 0.29, 0.6); f.edge:SetHeight(1)
    f.edge:SetPoint("TOPLEFT", f, "TOPLEFT"); f.edge:SetPoint("TOPRIGHT", f, "TOPRIGHT")
    f.title = font(f, "GameFontNormalMed1", "LEFT"); f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -6)
    f.sub = font(f, "GameFontHighlightSmall", "RIGHT"); f.sub:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -8)
    f.actLabel = font(f, "GameFontNormal", "LEFT"); f.actLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -28)
    f.kind = dropdown(f, 110, function()
        return { { value = "a", text = L("GROUPS_ANY_a") }, { value = "d", text = L("GROUPS_KIND_d") },
                 { value = "r", text = L("GROUPS_KIND_r") } }
    end, function(v) return avail.kind == v end, function(v)
        avail.kind, avail.activity = v, 0
        GroupesForm.Draw()
    end)
    f.kind:SetPoint("LEFT", f.actLabel, "RIGHT", 6, 0)
    f.instLabel = font(f, "GameFontNormal", "LEFT"); f.instLabel:SetPoint("LEFT", f.kind, "RIGHT", 10, 0)
    f.inst = dropdown(f, 140, function()
        local out = { { value = 0, text = L("GROUPS_ANY_INSTANCE") } }
        for _, a in ipairs(GroupesForm.Activities(avail.kind)) do out[#out + 1] = { value = a.id, text = a.name } end
        return out
    end, function(v) return avail.activity == v end, function(v)
        avail.activity = v
        GroupesForm.Draw()
    end)
    f.inst:SetPoint("LEFT", f.instLabel, "RIGHT", 6, 0)
    f.rolesLabel = font(f, "GameFontNormal", "LEFT"); f.rolesLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -52)
    f.roles = {}
    for i, r in ipairs({ "t", "h", "d" }) do
        local cb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
        cb:SetSize(20, 20)
        cb.role = r
        cb.icon = cb:CreateTexture(nil, "ARTWORK"); cb.icon:SetSize(14, 14); cb.icon:SetPoint("LEFT", cb, "RIGHT", 1, 0)
        cb.word = font(cb, "GameFontHighlightSmall", "LEFT"); cb.word:SetPoint("LEFT", cb.icon, "RIGHT", 2, 0)
        cb:SetScript("OnClick", function(self)
            avail.roles[self.role] = self:GetChecked() == true or nil
            GroupesForm.Draw()
        end)
        f.roles[i] = cb
    end
    f.note = noteBox(f, 330, Groupes.NOTE_FLAG, function(text) avail.note = text end)
    f.note:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 4)
    f.error = font(f, "GameFontRedSmall", "RIGHT"); f.error:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -52)
    f:Hide()
    local foot = CreateFrame("Frame", nil, page)
    foot:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 6, 4)
    foot:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -6, 4)
    foot:SetHeight(GroupesForm.FOOTER_H)
    foot.cancel = button(foot, 90, 22, GroupesForm.Close)
    foot.cancel:SetPoint("BOTTOMLEFT", foot, "BOTTOMLEFT", 2, 2)
    foot.go = button(foot, 150, 22, function() GroupesForm.SubmitAvail() end)
    foot.go:SetPoint("BOTTOMRIGHT", foot, "BOTTOMRIGHT", -2, 2)
    foot:Hide()
    f.foot = foot
    return f
end

function GroupesForm.Build(page, band)
    ui = { publish = buildPublish(page), avail = buildAvail(page), band = band }
    -- "Visible par la guilde uniquement", in the band while publishing.
    ui.guildOnly = font(band, "GameFontHighlightSmall", "LEFT")
    ui.guildOnly:SetPoint("TOPLEFT", page, "TOPLEFT", 64, -36)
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

-- The group as the form counts it, and the roles it has.
local function groupInfo(src, me)
    local members = src.members()
    local have, unknown = { t = 0, h = 0, d = 0 }, 0
    local out = {}
    for _, mem in ipairs(members) do
        local role, set, roles = GroupesForm.MemberRole(mem, me)
        if mem.classToken or mem.me then have[role] = have[role] + 1 else unknown = unknown + 1 end
        out[#out + 1] = { mem = mem, role = role, set = set, roles = roles }
    end
    return out, have, unknown
end
GroupesForm.GroupInfo = groupInfo

-- The form's numbers: capacity, free spots, the roles wanted.
function GroupesForm.Numbers(src, me)
    local list, have, unknown = groupInfo(src, me)
    local a = P().Activity(form.activity)
    local cap = Groupes.Capacity(form.kind, a and a.max)
    local size = math.max(#list, 1)
    local free = cap and math.max(0, cap - size) or GroupesForm.ANY_FREE
    return { list = list, have = have, unknown = unknown, cap = cap, size = size, free = free,
             need = GroupesForm.Need(form.kind, have, free, form.manual), activity = a }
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
    local role, _, roles = GroupesForm.MemberRole(mem, cur.me)
    local order = {}
    for _, r in ipairs({ "t", "h", "d" }) do if roles[r] then order[#order + 1] = r end end
    if #order < 2 then return end
    local nextRole = order[1]
    for i, r in ipairs(order) do if r == role then nextRole = order[i % #order + 1] end end
    if mem.me then P().SetPreference(cur.me.guid, nextRole)
    elseif mem.guid then memberRoles[mem.guid] = nextRole end
    GroupesForm.Draw()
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
    f.minHint:SetText(sug > 0 and L("GROUPS_INST_MIN", sug) or "")
    -- Votre groupe
    f.secGroup.title:SetText(L("GROUPS_SEC_GROUP"))
    local sizeText = P().SizeText(n.size, n.cap)
    f.secGroup.right:SetText(not n.cap and L("GROUPS_FREE_ANY", n.size)
        or (n.free == 1 and L("GROUPS_FREE1", sizeText)) or L("GROUPS_FREEN", sizeText, n.free))
    local small = #n.list <= 5
    local guessed = false
    for i, chip in ipairs(f.chips) do
        local it = small and n.list[i]
        chip:SetShown(it ~= nil and it ~= false)
        if it then
            local multi = 0
            for _ in pairs(it.roles) do multi = multi + 1 end
            chip.mem = it.mem
            local colors = rawget(_G, "RAID_CLASS_COLORS")
            local cc = it.mem.classToken and type(colors) == "table" and colors[it.mem.classToken]
            chip.name:SetText(cc and cc.colorStr and ("|c" .. cc.colorStr .. esc(it.mem.name) .. "|r") or esc(it.mem.name))
            P().SetRole(chip.role, it.role)
            chip.mark:SetColorTexture(1, 0.82, 0, multi > 1 and (it.set and 0.45 or 0.15) or 0)
            chip.role:SetAlpha(multi > 1 and not it.set and 0.7 or 1)
            if multi > 1 and not it.set then guessed = true end
            local word = P().RoleWord(it.role)
            if multi < 2 then
                chip.tip = { { word }, { L("GROUPS_TIP_ONLY", it.mem.classToken and (rawget(_G, "LOCALIZED_CLASS_NAMES_MALE") or {})[it.mem.classToken] or "?"), 1, 1, 1 } }
            elseif it.mem.me then
                chip.tip = { { L("GROUPS_TIP_ME") }, { L("GROUPS_TIP_ME_BODY"), 1, 1, 1 }, { L("GROUPS_TIP_CLICK"), 0.2, 0.9, 0.2 } }
            elseif it.set then
                chip.tip = { { L("GROUPS_TIP_SET") }, { L("GROUPS_TIP_SET_BODY"), 1, 1, 1 }, { L("GROUPS_TIP_CLICK"), 0.2, 0.9, 0.2 } }
            else
                chip.tip = { { L("GROUPS_TIP_GUESS") }, { L("GROUPS_TIP_GUESS_BODY"), 1, 1, 1 }, { L("GROUPS_TIP_CLICK"), 0.2, 0.9, 0.2 } }
            end
        end
    end
    if small then
        f.bigText:SetText("")
        f.guess:SetText(guessed and L("GROUPS_GUESS_HINT") or "")
    else
        local parts = {}
        for _, r in ipairs({ "t", "h", "d" }) do parts[#parts + 1] = n.have[r] .. " " .. P().RoleWord(r) end
        local unknownText = n.unknown > 0 and (" · " .. L("GROUPS_UNKNOWN", n.unknown)) or ""
        f.bigText:SetText(L("GROUPS_BIG_TEXT", #n.list) .. " " .. table.concat(parts, ", ") .. unknownText)
        f.guess:SetText(L("GROUPS_BIG_HINT"))
    end
    -- Rôles recherchés
    local need = n.need
    f.secNeed.title:SetText(L("GROUPS_SEC_NEED"))
    f.secNeed.right:SetText(n.cap and L("GROUPS_NEED_OF", need.total, n.free) or "")
    if need.over > 0 then f.secNeed.right:SetTextColor(1, 0.42, 0.31) else f.secNeed.right:SetTextColor(0.89, 0.83, 0.66) end
    for _, s in ipairs(f.steppers) do
        local r = s.role
        P().SetRole(s.icon, r)
        s.word:SetText(P().RoleWord(r))
        s.value:SetText(need.need[r])
        s.dec:SetEnabled(need.need[r] > 0)
        s.inc:SetEnabled(not (n.cap and need.total >= n.free))
        s.mark:SetShown(need.manual[r] == true)
    end
    f.status:SetText(L(need.anyManual and "GROUPS_MANUAL_HINT" or "GROUPS_AUTO_HINT"))
    f.reset:SetShown(need.anyManual == true)
    f.reset.text:SetText(L("GROUPS_RESET_SUGGEST"))
    local problem
    if need.over > 0 then problem = L("GROUPS_CONFLICT", need.total, n.free, need.over)
    elseif need.total == 0 then problem = L("GROUPS_NO_NEED") end
    f.problem:SetText(problem or "")
    -- Note
    f.secNote.title:SetText(L("GROUPS_SEC_NOTE"))
    setBox(f.note, form.note or "", Groupes.NOTE_LISTING)
    -- Aperçu: the browsing row's own code, on a listing made of the form.
    f.secPreview.title:SetText(L("GROUPS_SEC_PREVIEW"))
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
    local x = 0
    for _, cb in ipairs(f.roles) do
        local can = me.classRoles[cb.role] == true
        cb:SetShown(can)
        if can then
            cb:ClearAllPoints()
            cb:SetPoint("LEFT", f.rolesLabel, "RIGHT", 6 + x, 0)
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
