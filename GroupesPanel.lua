-- GroupesPanel.lua: the group board's content (#6; docs/GROUPES.md, V3), on
-- FinderTab's page and its band. It draws the core's Model() (GroupesLive,
-- or the demo's) and acts through the core:
--   - the band: the title, the Activité filter, the class's role toggles,
--     "Groupes compatibles";
--   - the list: Groupes en recrutement, Joueurs disponibles; leading: Mon
--     groupe, Candidatures, Joueurs disponibles, Autres groupes (folded);
--   - the footer: Publier une annonce, Me rendre disponible, or one's
--     availability; the forms are GroupesForm.lua's.
-- Rows are laid out by hand in a scroll frame, one frame per entry key, so a
-- row keeps its frame (and an inline form its focus) across redraws. Rows
-- never move under the pointer: while it is over the list, a change that
-- would add, remove or reorder rows waits (a notice counts the new listings)
-- and the rows there update in place.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API, Groupes = PP.API, PP.Groupes
local L = PP.L
local GroupesPanel = {}
PP.GroupesPanel = GroupesPanel

GroupesPanel.ROLES = { "t", "h", "d" }
GroupesPanel.ROLE_ATLAS = { t = "groupfinder-icon-role-large-tank", h = "groupfinder-icon-role-large-heal",
                            d = "groupfinder-icon-role-large-dps" }
-- The roles each class can take (a guildmate's guess, the player's own when
-- the client can't say).
GroupesPanel.CLASS_ROLES = { WARRIOR = "td", PALADIN = "thd", HUNTER = "d", ROGUE = "d", PRIEST = "hd",
                             SHAMAN = "hd", MAGE = "d", WARLOCK = "d", DRUID = "thd" }
-- The finder's own category art (LFGVanilla_Constants.lua), for an activity
-- without a loading screen.
GroupesPanel.KIND_CATEGORY = { d = 2, r = 114, a = 116 }
GroupesPanel.KIND_ATLAS = { d = "groupfinder-button-dungeons", r = "groupfinder-button-raids-warlords",
                            a = "groupfinder-button-questing" }
GroupesPanel.CROP = { 0.10, 0.90, 0.20, 0.80 }   -- one shared crop of a loading screen (P9)
GroupesPanel.BORDER = { 0.60, 0.48, 0.26 }        -- the thumbnails' bronze

-- Heights of each kind of row, and the list's columns from the row's right.
GroupesPanel.H = { header = 22, sub = 20, listing = 36, status = 22, apply = 50, player = 24, applicant = 34,
                   mine = 60, notice = 16, result = 30, empty = 36, hidden = 20 }
GroupesPanel.COLS = { age = { w = 40 }, need = { w = 70 }, min = { w = 30 }, size = { w = 36 } }
GroupesPanel.TEXT_X = 58
GroupesPanel.ARROW_ROOM = 10   -- a sorted column's arrow and its gap
GroupesPanel.LIST_TOP = 60      -- the band's height on the page
GroupesPanel.FOOTER_H = 32
GroupesPanel.STATUS_H = 18
GroupesPanel.WIDTH = 424        -- the rows', before the client has laid the list out

--------------------------------------------------------------------------------
-- Activities and people
--------------------------------------------------------------------------------

local function plain(v) if not API.IsSecret(v) then return v end end
local esc = function(s) return PP.Annuaire.Esc(s) end

-- An activity as the panel shows it: the client's name (LFGUtil_GetActivityInfoName:
-- the short name, else the full one), the other language's from GroupesData
-- (chosen by the client's locale), its kind, capacity and suggested level,
-- its loading screen. Nil for 0 or an id the client doesn't know.
local activityCache = {}
function GroupesPanel.Activity(id)
    if type(id) ~= "number" or id == 0 then return nil end
    local a = activityCache[id]
    if a then return a end
    local lfg = rawget(_G, "C_LFGList")
    local fn = type(lfg) == "table" and lfg.GetActivityInfoTable
    local ok, info = false, nil
    if type(fn) == "function" then ok, info = pcall(fn, id) end
    if not ok or type(info) ~= "table" then return nil end
    local short, full = plain(info.shortName), plain(info.fullName)
    local name = type(short) == "string" and short ~= "" and short or (type(full) == "string" and full or nil)
    if not name then return nil end
    local data = PP.GroupesData and PP.GroupesData.ACTIVITIES[id]
    local other = data and (GetLocale() == "frFR" and data.en or data.fr) or nil
    if other == name then other = nil end
    local cat = plain(info.categoryID)
    local max, sug = plain(info.maxNumPlayers), plain(info.minLevelSuggestion)
    a = { id = id, name = name, full = type(full) == "string" and full or name, other = other,
          kind = PP.GroupesLive.CATEGORY_KIND[cat] or "a", category = cat,
          max = type(max) == "number" and max or 0, minLevel = type(sug) == "number" and sug or 0,
          art = data and data.art or nil }
    activityCache[id] = a
    return a
end
GroupesPanel._clearActivities = function() activityCache = {} end

-- A kind's word ("Donjon"), an activity's name or the kind's "any" text.
function GroupesPanel.KindText(kind) return L("GROUPS_KIND_" .. (kind or "a")) end
function GroupesPanel.ActivityName(id, kind, any)
    local a = GroupesPanel.Activity(id)
    if a then return a.name end
    if id and id ~= 0 then return L("GROUPS_OTHER") end
    return any and L("GROUPS_ANY_" .. (kind or "a")) or GroupesPanel.KindText(kind)
end

-- The thumbnail: the instance's loading screen cropped to a band, else the
-- finder's art for its kind, else a flat colour.
function GroupesPanel.SetArt(tex, activity, kind)
    local a = GroupesPanel.Activity(activity)
    if a and a.art then
        tex:SetTexture(a.art)
        tex:SetTexCoord(unpack(GroupesPanel.CROP))
        return
    end
    tex:SetTexCoord(0, 1, 0, 1)
    local k = a and a.kind or kind or "a"
    local textures = rawget(_G, "LFGLISTING_CATEGORY_TEXTURES")
    local atlas = (type(textures) == "table" and textures[GroupesPanel.KIND_CATEGORY[k]]) or GroupesPanel.KIND_ATLAS[k]
    local get = C_Texture and C_Texture.GetAtlasInfo
    if atlas and get and get(atlas) then
        tex:SetAtlas(atlas)
        tex:SetTexCoord(0.10, 0.90, 0.25, 0.75)
    else
        tex:SetColorTexture(0.18, 0.15, 0.11, 1)
    end
end

-- A role's icon (the finder's own).
function GroupesPanel.SetRole(tex, role)
    local atlas = GroupesPanel.ROLE_ATLAS[role]
    local get = C_Texture and C_Texture.GetAtlasInfo
    if atlas and get and get(atlas) then tex:SetAtlas(atlas) else tex:SetColorTexture(0.5, 0.5, 0.5, 1) end
end

function GroupesPanel.RoleWord(role) return L("GROUPS_ROLE_" .. role) end

-- A refusal's sentence: its own when Locale has one, else the generic one
-- naming the reason.
function GroupesPanel.Reason(prefix, why)
    local key = prefix .. tostring(why)
    if PP.Locale.STRINGS.fr[key] then return L(key) end
    return L(prefix .. "other", tostring(why))
end

-- A guildmate as the roster has them: the name in class colour (grey when
-- offline), the level, the main's name.
function GroupesPanel.Person(src, guid, fallbackName)
    local row = guid and src.byGuid(guid)
    local c = row or { name = fallbackName or "?", online = true }
    local online = not (row and row.offline)
    return { name = PP.Annuaire.Name(c, online), plain = c.name, level = row and row.level, classToken = row and row.classToken,
             main = guid and src.mainName(guid) or nil, row = row }
end

-- The roles a class can take, as a set; the player's from the client when
-- it can tell (GroupesLive.MyRoles).
function GroupesPanel.ClassRoles(token, known)
    if known then return known end
    local s = GroupesPanel.CLASS_ROLES[token or ""] or "thd"
    local out = {}
    for r in s:gmatch(".") do out[r] = true end
    return out
end

-- "{n} min", "à l'instant": an age in the board's clock.
function GroupesPanel.Age(start, t)
    if type(start) ~= "number" then return "" end
    local d = math.max(0, (t or GetTime()) - start)
    if d < 60 then return L("GROUPS_NOW") end
    return L("GROUPS_MIN", math.floor(d / 60))
end
local function mmss(s)
    s = math.max(0, math.floor(s))
    return string.format("%d:%02d", math.floor(s / 60), s % 60)
end
GroupesPanel.MMSS = mmss

function GroupesPanel.SizeText(size, capacity)
    if capacity and capacity > 0 then return size .. "/" .. capacity end
    return tostring(size or 1)
end

--------------------------------------------------------------------------------
-- The view's state: what the player chose, saved in ParsePartoutDB.groups
-- only when set; the rest lives for the session.
--------------------------------------------------------------------------------

local view = { folded = {}, open = nil, applyRole = nil, applyNote = "", applyError = nil, showAll = false,
               closedMine = nil, mode = "browse", joinedAt = {} }
GroupesPanel.JOINED_SHOWN = 2    -- "A rejoint le groupe" stays this long, then the row goes (V3)
GroupesPanel._view = view

local function saved()
    local db = ParsePartoutDB
    if type(db) ~= "table" then return { roles = {}, toggles = {} } end
    if type(db.groups) ~= "table" then db.groups = {} end
    local s = db.groups
    if type(s.roles) ~= "table" then s.roles = {} end
    if type(s.toggles) ~= "table" then s.toggles = {} end
    return s
end
GroupesPanel.Saved = saved

GroupesPanel.ACT_FILTERS = { "all", "d", "r", "a" }
function GroupesPanel.ActFilter()
    local v = saved().act
    for _, k in ipairs(GroupesPanel.ACT_FILTERS) do if v == k then return v end end
    return "all"
end
function GroupesPanel.SetActFilter(k)
    saved().act = k ~= "all" and k or nil
    GroupesPanel.Redraw(true)
end
function GroupesPanel.Compat() return saved().compat ~= false end
function GroupesPanel.SetCompat(on)
    if on then saved().compat = nil else saved().compat = false end
    GroupesPanel.Redraw(true)
end

-- The sort of Groupes en recrutement: a column and its direction (default:
-- newest first).
GroupesPanel.SORTS = { size = { desc = true }, lvl = { desc = false }, age = { desc = false } }
function GroupesPanel.Sort()
    local s = saved()
    if type(s.sort) == "table" and GroupesPanel.SORTS[s.sort.by] then return { by = s.sort.by, desc = s.sort.desc == true } end
    return { by = "age", desc = false }
end
function GroupesPanel.SortBy(by)
    if not GroupesPanel.SORTS[by] then return end
    local cur, desc = GroupesPanel.Sort(), GroupesPanel.SORTS[by].desc
    if cur.by == by then desc = not cur.desc end
    local s = saved()
    if by == "age" and desc == false then s.sort = nil else s.sort = { by = by, desc = desc } end
    GroupesPanel.Redraw(true)
end

-- The role preference of a character (9.2.4): one of its class's roles.
function GroupesPanel.Preference(guid)
    local r = guid and saved().roles[guid]
    return (r == "t" or r == "h" or r == "d") and r or nil
end
function GroupesPanel.SetPreference(guid, role)
    if guid and (role == "t" or role == "h" or role == "d") then saved().roles[guid] = role end
end

-- The role toggles narrow Groupes compatibles: the ticked roles, or every
-- role of the class when none is.
function GroupesPanel.Toggles(guid)
    local s = guid and saved().toggles[guid]
    local out = {}
    if type(s) == "string" then for r in s:gmatch("[thd]") do out[r] = true end end
    return out
end
function GroupesPanel.Toggle(guid, role)
    if not guid then return end
    local t = GroupesPanel.Toggles(guid)
    t[role] = not t[role] or nil
    local s = ""
    for _, r in ipairs(GroupesPanel.ROLES) do if t[r] then s = s .. r end end
    saved().toggles[guid] = s ~= "" and s or nil
    if t[role] and s == role then GroupesPanel.SetPreference(guid, role) end   -- one role ticked: an explicit choice
    GroupesPanel.Redraw(true)
end

--------------------------------------------------------------------------------
-- From the model to the rows
--------------------------------------------------------------------------------

local function openApp(app) return app ~= nil and (app.state == "sent" or app.state == "invited") end
local function keyOf(l) return "L:" .. tostring(l.key) .. ":" .. tostring(l.id) end
local function flagKey(f) return "F:" .. tostring(f.key) .. ":" .. tostring(f.id) end

-- The player as Groupes.Eligible reads them, with the role toggles applied.
function GroupesPanel.MeFor(src, m)
    local me = src.me()
    local class = GroupesPanel.ClassRoles(me.classToken, me.roles)
    local toggles = GroupesPanel.Toggles(me.guid)
    local roles = {}
    local any = false
    for _, r in ipairs(GroupesPanel.ROLES) do
        if class[r] and toggles[r] then roles[r] = true; any = true end
    end
    me.classRoles = class
    me.roles = any and roles or class
    me.leading = m.mine ~= nil and not m.mine.ended
    return me
end

local function kindPasses(kind, act)
    return act == "all" or kind == act
end

local function sortListings(list, sort)
    local key = { size = function(l) return l.size or 0 end, lvl = function(l) return l.minLevel or 0 end,
                  age = function(l) return -(l.start or 0) end }
    local f = key[sort.by]
    table.sort(list, function(a, b)
        local x, y = f(a), f(b)
        if x ~= y then
            if sort.desc then return x > y end
            return x < y
        end
        if (a.start or 0) ~= (b.start or 0) then return (a.start or 0) > (b.start or 0) end
        return keyOf(a) < keyOf(b)
    end)
end

-- Hidden by Groupes compatibles: why, in the order the notice names them.
local WHY = { level = "level", role = "role", group = "group", full = "full", leading = "group" }

-- The rows, top to bottom: { kind, key, h, ... }.
function GroupesPanel.Elements(src, m, t)
    local me = GroupesPanel.MeFor(src, m)
    local els = {}
    local function add(el) els[#els + 1] = el; return el end
    local act, compat = GroupesPanel.ActFilter(), GroupesPanel.Compat()
    local mine = m.mine
    local leading = mine ~= nil and not mine.ended
    local H = GroupesPanel.H

    -- Mon groupe, while leading, or its end (filled, expired) with the offer
    -- to post it again.
    local showCard = mine and (leading or ((mine.ended == "f" or mine.ended == "e" or mine.ended == "l")
                                         and view.closedMine ~= mine.id))
    if showCard then
        add({ kind = "header", key = "H:mine", section = "mine", title = L("GROUPS_SEC_MINE"), gold = true })
        local card = add({ kind = "mine", key = "M:" .. tostring(mine.id), mine = mine, republish = m.republish })
        card.notice = (mine.ended == "f" and "GROUPS_FULL_NOTICE")
            or (mine.ended == "e" and "GROUPS_EXPIRED_NOTICE") or (mine.ended == "l" and "GROUPS_LOST_LEAD") or nil
        card.h = H.mine + (card.notice and H.notice or 0)
        if leading then
            local apps = {}
            for _, a in ipairs(mine.applicants or {}) do apps[#apps + 1] = a end
            table.sort(apps, function(a, b)
                if (a.since or 0) ~= (b.since or 0) then return (a.since or 0) < (b.since or 0) end
                return a.guid < b.guid
            end)
            local pending = 0
            for _, n in pairs(mine.invites or {}) do pending = pending + n end
            -- A joined applicant shows "A rejoint le groupe" for 2 s, then goes
            -- (view only: the core keeps its register until the listing ends).
            local shownApps = {}
            for _, a in ipairs(apps) do
                local key = "A:" .. a.guid .. ":" .. tostring(a.op)
                local joined = a.member or a.outcome == "joined"
                if joined then view.joinedAt[key] = view.joinedAt[key] or t end
                if not joined or t - view.joinedAt[key] < GroupesPanel.JOINED_SHOWN then
                    shownApps[#shownApps + 1] = { key = key, a = a }
                end
            end
            add({ kind = "sub", key = "S:apps", title = L("GROUPS_SEC_APPS"), count = #shownApps,
                  right = pending == 1 and L("GROUPS_PENDING_INV1") or pending > 1 and L("GROUPS_PENDING_INVN", pending) or "" })
            for _, it in ipairs(shownApps) do add({ kind = "applicant", key = it.key, a = it.a, mine = mine }) end
            if #shownApps == 0 then add({ kind = "empty", key = "E:apps", text = L("GROUPS_NO_APPS") }) end
        end
    end

    -- Groupes en recrutement (browsing) or Autres groupes (leading, folded by default).
    local listings, hidden, why = {}, 0, {}
    for _, l in ipairs(m.listings) do
        local mineApp = openApp(l.app) or (l.app and l.app.state == "failed")
        if l.guid ~= me.guid and (not l.hidden or mineApp) then
            local ok, reason = Groupes.Eligible(l, me)
            l.eligible, l.why = ok, not ok and reason or nil
            if mineApp or view.showAll then
                listings[#listings + 1] = l
            elseif not kindPasses(l.kind, act) then
                -- filtered by the activity: not counted as hidden
            elseif compat and not ok and not leading then
                hidden = hidden + 1
                local w = WHY[reason]
                if w and not why[w] then why[w] = true; why[#why + 1] = w end
            else
                listings[#listings + 1] = l
            end
        end
    end
    sortListings(listings, GroupesPanel.Sort())
    local results = {}
    for _, app in ipairs(m.apps) do if app.result then results[#results + 1] = app end end
    table.sort(results, function(a, b) return tostring(a.key) < tostring(b.key) end)

    local secKey = leading and "others" or "groups"
    local folded = view.folded[secKey]
    if folded == nil then folded = leading or (mine and mine.ended == "f" and showCard) or false end
    add({ kind = "header", key = "H:" .. secKey, section = secKey, title = L(leading and "GROUPS_SEC_OTHERS" or "GROUPS_SEC_GROUPS"),
          count = #listings, cols = not folded, foldable = true, folded = folded })
    if not folded then
        for _, r in ipairs(results) do add({ kind = "result", key = "R:" .. tostring(r.key), app = r, h = H.result }) end
        for _, l in ipairs(listings) do
            local k = keyOf(l)
            add({ kind = "listing", key = k, l = l, leading = leading })
            if l.app and (openApp(l.app) or l.app.state == "failed") then add({ kind = "status", key = k .. ":s", l = l }) end
            if view.open == k and not openApp(l.app) then add({ kind = "apply", key = k .. ":a", l = l }) end
        end
        if #listings == 0 and hidden == 0 and not leading then
            add({ kind = "empty", key = "E:groups", text = L("GROUPS_EMPTY"), hint = L("GROUPS_EMPTY_HINT") })
        end
        if hidden > 0 then
            local words = {}
            for _, w in ipairs(why) do words[#words + 1] = L("GROUPS_WHY_" .. w) end
            add({ kind = "hidden", key = "X:groups", count = hidden,
                  text = L(hidden == 1 and "GROUPS_HIDDEN1" or "GROUPS_HIDDENN", hidden, table.concat(words, ", ")) })
        end
    end

    -- Joueurs disponibles: the others' availabilities, then one's own in gold.
    local flags = {}
    for _, f in ipairs(m.flags) do
        if not f.hidden and (f.kind == "a" or kindPasses(f.kind, act)) then flags[#flags + 1] = f end
    end
    table.sort(flags, function(a, b)
        if (a.start or 0) ~= (b.start or 0) then return (a.start or 0) > (b.start or 0) end
        return flagKey(a) < flagKey(b)
    end)
    local mf = m.myFlag and not m.myFlag.ended and m.myFlag or nil
    local pfolded = view.folded.players
    if pfolded == nil then pfolded = (mine and mine.ended == "f" and showCard) or false end
    add({ kind = "header", key = "H:players", section = "players", title = L("GROUPS_SEC_PLAYERS"),
          count = #flags + (mf and 1 or 0), foldable = true, folded = pfolded })
    if not pfolded then
        if mf then add({ kind = "player", key = "F:me", f = mf, me = true }) end
        for _, f in ipairs(flags) do add({ kind = "player", key = flagKey(f), f = f, leading = leading }) end
        if #flags == 0 and not mf then add({ kind = "empty", key = "E:players", text = L("GROUPS_EMPTY_PLAYERS") }) end
    end

    for _, el in ipairs(els) do el.h = el.h or H[el.kind] end
    return els, me
end

--------------------------------------------------------------------------------
-- Frames
--------------------------------------------------------------------------------

local panel             -- { scroll, content, footer, held, ... }
local rows = {}         -- [key] = frame
local pools = {}        -- [kind] = { free frames }
local shown = {}        -- the keys drawn, in order
local current           -- { els, me, m, src }
local heldCount = 0

local function font(parent, object, justify)
    local fs = parent:CreateFontString(nil, "ARTWORK", object)
    if justify then fs:SetJustifyH(justify) end
    fs:SetWordWrap(false)
    return fs
end
GroupesPanel.Font = font

local function tex(parent, layer)
    return parent:CreateTexture(nil, layer or "ARTWORK")
end

-- A native red button.
function GroupesPanel.Button(parent, w, h, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h or 22)
    b:SetScript("OnClick", onClick)
    return b
end
local button = GroupesPanel.Button

-- Blizzard's sort arrow, as the Annuaire's column headers draw it.
local function arrowOn(t, desc)
    local A = PP.Annuaire.ART
    t:SetTexture(A.sortArrow)
    t:SetTexCoord(unpack(desc and A.sortDown or A.sortUp))
end

local function tipLines(owner, lines)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    for i, ln in ipairs(lines) do
        if i == 1 then GameTooltip:SetText(ln[1], 1, 0.82, 0)
        else GameTooltip:AddLine(ln[1], ln[2] or 1, ln[3] or 1, ln[4] or 1, true) end
    end
    GameTooltip:Show()
end
GroupesPanel.TipLines = tipLines
local function hideTip() GameTooltip:Hide() end

local function needIcons(row, prefix, n)
    row[prefix] = {}
    for i = 1, n do
        local icon = tex(row)
        icon:SetSize(13, 13)
        local count = font(row, "GameFontHighlightSmall", "LEFT")
        row[prefix][i] = { icon = icon, count = count }
    end
end
-- Role icons with counts, from x leftwards to right: "need" chips.
local function drawNeed(chips, need, x, anchor, y)
    local i = 0
    for _, r in ipairs(GroupesPanel.ROLES) do
        local n = need and need[r] or 0
        if n > 0 then
            i = i + 1
            local c = chips[i]
            if not c then break end
            GroupesPanel.SetRole(c.icon, r)
            c.icon:ClearAllPoints()
            c.icon:SetPoint("LEFT", anchor, "LEFT", x, y or 0)
            c.count:ClearAllPoints()
            c.count:SetPoint("LEFT", c.icon, "RIGHT", 1, 0)
            c.count:SetText(n)
            c.icon:Show(); c.count:Show()
            x = x + 24
        end
    end
    for j = i + 1, #chips do chips[j].icon:Hide(); chips[j].count:Hide() end
end
local function drawRoles(icons, roles, x, anchor)
    local i = 0
    for _, r in ipairs(GroupesPanel.ROLES) do
        if roles and roles:find(r, 1, true) then
            i = i + 1
            local t = icons[i].icon
            GroupesPanel.SetRole(t, r)
            t:ClearAllPoints()
            t:SetPoint("LEFT", anchor, "LEFT", x + (i - 1) * 15, 0)
            t:Show()
            icons[i].count:Hide()
        end
    end
    for j = i + 1, #icons do icons[j].icon:Hide(); icons[j].count:Hide() end
end

-- The columns' x, from the row's left, for a row `w` wide.
function GroupesPanel.Columns(w)
    local C = GroupesPanel.COLS
    local right = (w or GroupesPanel.WIDTH) - 4
    local age = right - C.age.w
    local need = age - 4 - C.need.w
    local min = need - 4 - C.min.w
    local size = min - 4 - C.size.w
    return { age = age, need = need, min = min, size = size, textW = size - 4 - GroupesPanel.TEXT_X, right = right }
end

local BUILD = {}

-- A section header: the Annuaire's collapsible-header bar, with the columns
-- (sortable ones underlined on hover) on Groupes en recrutement.
function BUILD.header(row)
    local A = PP.Annuaire.ART
    row.hLeft = tex(row, "BORDER"); row.hLeft:SetTexture(A.header); row.hLeft:SetTexCoord(unpack(A.left))
    row.hLeft:SetSize(76, 18); row.hLeft:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.hRight = tex(row, "BORDER"); row.hRight:SetTexture(A.header); row.hRight:SetTexCoord(unpack(A.right))
    row.hRight:SetSize(76, 18); row.hRight:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    row.hMiddle = tex(row, "BACKGROUND"); row.hMiddle:SetTexture(A.header); row.hMiddle:SetTexCoord(unpack(A.middle))
    row.hMiddle:SetHeight(18)
    row.hMiddle:SetPoint("LEFT", row.hLeft, "RIGHT", -20, 0); row.hMiddle:SetPoint("RIGHT", row.hRight, "LEFT", 20, 0)
    row.toggle = tex(row); row.toggle:SetSize(12, 12); row.toggle:SetPoint("LEFT", row, "LEFT", 7, 0)
    row.title = font(row, "GameFontNormalMed1", "LEFT")
    row.count = font(row, "GameFontHighlightSmall", "LEFT")
    row.count:SetTextColor(0.78, 0.73, 0.54)
    row.cols = {}
    for _, k in ipairs({ "size", "min", "need", "age" }) do
        local b = CreateFrame("Button", nil, row)
        b:SetHeight(18)
        b.text = font(b, "GameFontNormalSmall", "CENTER")
        b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
        b.arrow = tex(b, "OVERLAY"); b.arrow:SetSize(8, 6)
        b.key = k
        local sortKey = k == "min" and "lvl" or k
        if GroupesPanel.SORTS[sortKey] then
            b:SetScript("OnClick", function() GroupesPanel.SortBy(sortKey) end)
            b:SetScript("OnEnter", function(self) tipLines(self, { { L("GROUPS_SORT_TIP") } }) end)
            b:SetScript("OnLeave", hideTip)
        end
        row.cols[k] = b
    end
    row:SetScript("OnClick", function(self)
        local el = self.el
        if el and el.foldable then
            view.folded[el.section] = not el.folded
            GroupesPanel.Redraw(true)
        end
    end)
end
function BUILD.sub(row)
    row.title = font(row, "GameFontNormal", "LEFT")
    row.title:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 4, 3)
    row.count = font(row, "GameFontHighlightSmall", "LEFT")
    row.count:SetTextColor(0.78, 0.73, 0.54)
    row.count:SetPoint("LEFT", row.title, "RIGHT", 6, 0)
    row.right = font(row, "GameFontDisableSmall", "RIGHT")
    row.right:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 3)
    row.line = tex(row, "BORDER")
    row.line:SetColorTexture(0.79, 0.64, 0.29, 0.35)
    row.line:SetHeight(1)
    row.line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2, 0); row.line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, 0)
end

local function stripe(row)
    row.bg = tex(row, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bg:SetColorTexture(1, 1, 1, 0.03)
    local hl = tex(row, "HIGHLIGHT")
    hl:SetAllPoints(row)
    hl:SetTexture(PP.Annuaire.ART.highlight)
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.35)
end

-- A thumbnail with its one-pixel bronze border.
local function thumb(row, w, h)
    local border = tex(row, "BORDER")
    border:SetColorTexture(unpack(GroupesPanel.BORDER))
    border:SetSize(w + 2, h + 2)
    local art = tex(row, "ARTWORK")
    art:SetSize(w, h)
    art:SetPoint("CENTER", border, "CENTER", 0, 0)
    if PixelUtil and PixelUtil.SetSize then PixelUtil.SetSize(border, w + 2, h + 2) end
    return border, art
end

function BUILD.listing(row)
    stripe(row)
    row.thumbBorder, row.thumb = thumb(row, 48, 28)
    row.thumbBorder:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.name = font(row, "GameFontHighlightMed2", "LEFT")
    row.leader = font(row, "GameFontHighlightSmall", "LEFT")
    row.note = font(row, "GameFontDisableSmall", "LEFT")
    row.size = font(row, "GameFontHighlight", "CENTER")
    row.min = font(row, "GameFontHighlightSmall", "CENTER")
    row.age = font(row, "GameFontDisableSmall", "RIGHT")
    needIcons(row, "chips", 3)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, b) GroupesPanel.ClickListing(self, b) end)
    row:SetScript("OnEnter", function(self) GroupesPanel.ListingTip(self) end)
    row:SetScript("OnLeave", hideTip)
end

function BUILD.status(row)
    row.text = font(row, "GameFontHighlightSmall", "LEFT")
    row.text:SetPoint("LEFT", row, "LEFT", GroupesPanel.TEXT_X, 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", -84, 0)
    row.withdraw = button(row, 76, 20, function(self) GroupesPanel.Withdraw(self:GetParent().el) end)
    row.withdraw:SetPoint("RIGHT", row, "RIGHT", -4, 0)
end

-- The inline application form: the role (only needed roles the class can
-- take), a note (40 letters), Annuler, Postuler.
function BUILD.apply(row)
    row.bg = tex(row, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bg:SetColorTexture(0.79, 0.64, 0.29, 0.08)
    row.as = font(row, "GameFontNormal", "LEFT")
    row.as:SetPoint("TOPLEFT", row, "TOPLEFT", GroupesPanel.TEXT_X, -6)
    row.radios = {}
    for i, r in ipairs(GroupesPanel.ROLES) do
        local cb = CreateFrame("CheckButton", nil, row, "UIRadioButtonTemplate")
        cb:SetSize(16, 16)
        cb.role = r
        cb.icon = tex(cb); cb.icon:SetSize(14, 14); cb.icon:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        cb.word = font(cb, "GameFontHighlightSmall", "LEFT"); cb.word:SetPoint("LEFT", cb.icon, "RIGHT", 2, 0)
        cb:SetScript("OnClick", function(self)
            view.applyRole = self.role
            GroupesPanel.Redraw()
        end)
        row.radios[i] = cb
    end
    row.note = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    row.note:SetSize(170, 20)
    row.note:SetAutoFocus(false)
    row.note:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", GroupesPanel.TEXT_X + 6, 5)
    row.note:SetScript("OnTextChanged", function(self, user)
        if user then view.applyNote = self:GetText() end
        local n = PP.GroupesForm.Letters(self:GetText())
        self:GetParent().count:SetText(n .. "/" .. Groupes.NOTE_APPLY)
    end)
    row.note:SetScript("OnEnterPressed", function(self) GroupesPanel.Apply(self:GetParent().el) end)
    row.note:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    PP.GroupesForm.LimitLetters(row.note, Groupes.NOTE_APPLY)
    row.count = font(row, "GameFontDisableSmall", "LEFT")
    row.count:SetPoint("LEFT", row.note, "RIGHT", 4, 0)
    row.go = button(row, 80, 22, function(self) GroupesPanel.Apply(self:GetParent().el) end)
    row.go:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 4)
    row.cancel = button(row, 70, 22, function()
        view.open, view.applyNote, view.applyError = nil, "", nil
        GroupesPanel.Redraw(true)
    end)
    row.cancel:SetPoint("RIGHT", row.go, "LEFT", -4, 0)
    row.error = font(row, "GameFontRedSmall", "RIGHT")
    row.error:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -7)
end

function BUILD.player(row)
    stripe(row)
    row.icon = tex(row); row.icon:SetTexture(PP.Annuaire.ART.classes); row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.name = font(row, "GameFontHighlight", "LEFT")
    row.name:SetPoint("LEFT", row, "LEFT", 26, 0)
    row.name:SetWidth(108)
    row.level = font(row, "GameFontDisableSmall", "LEFT")
    row.level:SetPoint("LEFT", row, "LEFT", 136, 0)
    needIcons(row, "roles", 3)
    row.what = font(row, "GameFontHighlightSmall", "LEFT")
    row.what:SetPoint("LEFT", row, "LEFT", 206, 0)
    row.what:SetWidth(96)
    row.note = font(row, "GameFontDisableSmall", "LEFT")
    row.age = font(row, "GameFontDisableSmall", "RIGHT")
    row.invite = button(row, 64, 20, function(self) GroupesPanel.InviteFlag(self:GetParent().el) end)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, b) GroupesPanel.ClickPlayer(self, b) end)
    row:SetScript("OnEnter", function(self) GroupesPanel.PlayerTip(self) end)
    row:SetScript("OnLeave", hideTip)
end

function BUILD.applicant(row)
    stripe(row)
    row.icon = tex(row); row.icon:SetTexture(PP.Annuaire.ART.classes); row.icon:SetSize(16, 16)
    row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -3)
    row.name = font(row, "GameFontHighlight", "LEFT")
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 26, -4)
    row.level = font(row, "GameFontDisableSmall", "LEFT")
    row.level:SetPoint("LEFT", row.name, "RIGHT", 5, 0)
    row.roleIcon = tex(row); row.roleIcon:SetSize(14, 14)
    row.roleIcon:SetPoint("LEFT", row.level, "RIGHT", 6, 0)
    -- A role still missing: a soft gold mark behind its icon.
    row.ring = tex(row, "BORDER")
    row.ring:SetColorTexture(1, 0.82, 0, 0.35)
    row.ring:SetPoint("TOPLEFT", row.roleIcon, "TOPLEFT", -2, 2); row.ring:SetPoint("BOTTOMRIGHT", row.roleIcon, "BOTTOMRIGHT", 2, -2)
    row.role = font(row, "GameFontNormalSmall", "LEFT")
    row.role:SetPoint("LEFT", row.roleIcon, "RIGHT", 3, 0)
    row.filled = font(row, "GameFontDisableSmall", "LEFT")
    row.filled:SetPoint("LEFT", row.role, "RIGHT", 4, 0)
    row.note = font(row, "GameFontDisableSmall", "LEFT")
    row.note:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 26, 4)
    row.state = font(row, "GameFontHighlightSmall", "RIGHT")
    row.invite = button(row, 64, 20, function(self) GroupesPanel.Invite(self:GetParent().el) end)
    row.invite:SetPoint("RIGHT", row, "RIGHT", -72, 0)
    row.decline = button(row, 64, 20, function(self) GroupesPanel.Decline(self:GetParent().el) end)
    row.decline:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.state:SetPoint("RIGHT", row.invite, "LEFT", -6, 0)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, b) GroupesPanel.ClickApplicant(self, b) end)
    row:SetScript("OnEnter", function(self) GroupesPanel.ApplicantTip(self) end)
    row:SetScript("OnLeave", hideTip)
end

function BUILD.mine(row)
    row.bg = tex(row, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bg:SetColorTexture(0.91, 0.69, 0.23, 0.07)
    row.edge = tex(row, "BORDER")
    row.edge:SetColorTexture(0.91, 0.69, 0.23, 0.6)
    row.edge:SetWidth(2)
    row.edge:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0); row.edge:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.thumbBorder, row.thumb = thumb(row, 48, 28)
    row.thumbBorder:SetPoint("TOPLEFT", row, "TOPLEFT", 5, -4)
    row.name = font(row, "GameFontHighlightMed2", "LEFT")
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", GroupesPanel.TEXT_X, -4)
    row.line2 = font(row, "GameFontDisableSmall", "LEFT")
    row.line2:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
    row.size = font(row, "GameFontHighlight", "CENTER")
    row.min = font(row, "GameFontHighlightSmall", "CENTER")
    needIcons(row, "chips", 3)
    row.notice = font(row, "GameFontNormalSmall", "LEFT")
    row.notice:SetWordWrap(true)
    row.exp = font(row, "GameFontHighlightSmall", "LEFT")
    row.exp:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", GroupesPanel.TEXT_X, 8)
    row.b1 = button(row, 76, 20)
    row.b2 = button(row, 76, 20)
    row.b3 = button(row, 90, 20)
    row.b3:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 4)
    row.b2:SetPoint("RIGHT", row.b3, "LEFT", -4, 0)
    row.b1:SetPoint("RIGHT", row.b2, "LEFT", -4, 0)
end

function BUILD.result(row)
    row.name = font(row, "GameFontDisable", "LEFT")
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", GroupesPanel.TEXT_X, -3)
    row.text = font(row, "GameFontRedSmall", "LEFT")
    row.text:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", GroupesPanel.TEXT_X, 4)
    row.text:SetPoint("RIGHT", row, "RIGHT", -60, 0)
    row.ok = button(row, 48, 20, function(self) GroupesPanel.Dismiss(self:GetParent().el) end)
    row.ok:SetPoint("RIGHT", row, "RIGHT", -4, 0)
end

function BUILD.empty(row)
    row.text = font(row, "GameFontHighlightSmall", "LEFT")
    row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -6)
    row.hint = font(row, "GameFontDisableSmall", "LEFT")
    row.hint:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, -3)
end

function BUILD.hidden(row)
    row.text = font(row, "GameFontDisableSmall", "LEFT")
    row.text:SetPoint("LEFT", row, "LEFT", 8, 0)
    row.all = CreateFrame("Button", nil, row)
    row.all:SetHeight(16)
    row.all.text = font(row.all, "GameFontNormalSmall", "LEFT")
    row.all.text:SetAllPoints(row.all)
    row.all:SetPoint("LEFT", row.text, "RIGHT", 6, 0)
    row.all:SetScript("OnClick", function()
        view.showAll = true
        GroupesPanel.Redraw(true)
    end)
end

--------------------------------------------------------------------------------
-- Drawing each kind of row
--------------------------------------------------------------------------------

local INIT = {}

function INIT.header(row, el)
    local A = PP.Annuaire.ART
    row.toggle:SetShown(el.foldable == true)
    if el.foldable then row.toggle:SetTexture(el.folded and A.plus or A.minus) end
    row.title:ClearAllPoints()
    row.title:SetPoint("LEFT", row, "LEFT", el.foldable and 24 or 8, 0)
    row.title:SetText(el.title)
    row.count:ClearAllPoints()
    row.count:SetPoint("LEFT", row.title, "RIGHT", 6, 0)
    row.count:SetText(el.count and ("(" .. el.count .. ")") or "")
    local cols = GroupesPanel.Columns(row:GetWidth())
    local sort = GroupesPanel.Sort()
    for k, b in pairs(row.cols) do
        b:SetShown(el.cols == true)
        if el.cols then
            b:ClearAllPoints()
            b:SetPoint("LEFT", row, "LEFT", cols[k], 0)
            b:SetWidth(GroupesPanel.COLS[k].w)
            b.text:SetText(L("GROUPS_COL_" .. k))
            local sortKey = k == "min" and "lvl" or k
            local on = sort.by == sortKey
            b.arrow:SetShown(on)
            -- The arrow after its centred label, never on it: a label too
            -- wide for both moves left by what the arrow needs.
            local w, tw = GroupesPanel.COLS[k].w, on and (b.text:GetUnboundedStringWidth() or 0) or 0
            local shift = on and math.max(0, w / 2 + tw / 2 + GroupesPanel.ARROW_ROOM - w) or 0
            b.text:SetPoint("CENTER", b, "CENTER", -shift, 0)
            if on then
                arrowOn(b.arrow, sort.desc)
                b.arrow:ClearAllPoints()
                b.arrow:SetPoint("LEFT", b, "LEFT", w / 2 + tw / 2 + 2 - shift, 0)
            end
        end
    end
end

function INIT.sub(row, el)
    row.title:SetText(el.title)
    row.count:SetText(el.count and ("(" .. el.count .. ")") or "")
    row.right:SetText(el.right or "")
end

-- A listing row's own text: the instance first, then the leader (class
-- colour, level, main) and the note.
local function listingTexts(src, l, t)
    local who = GroupesPanel.Person(src, l.guid, l.name)
    local leader = who.name .. (who.level and ("  |cffa8a8a8" .. who.level .. "|r") or "")
    if who.main then leader = leader .. " |cffa8a8a8(" .. L("GROUPS_MAIN_OF", esc(who.main)) .. ")|r" end
    return GroupesPanel.ActivityName(l.activity, l.kind), leader, esc(l.note or ""), who
end

function INIT.listing(row, el)
    local l, src, t = el.l, current.src, GetTime()
    local cols = GroupesPanel.Columns(row:GetWidth())
    GroupesPanel.SetArt(row.thumb, l.activity, l.kind)
    local name, leader, note = listingTexts(src, l, t)
    row.name:ClearAllPoints()
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", GroupesPanel.TEXT_X, -4)
    row.name:SetWidth(cols.textW)
    row.name:SetText(name)
    row.leader:ClearAllPoints()
    row.leader:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", GroupesPanel.TEXT_X, 5)
    row.leader:SetText(leader)
    row.note:ClearAllPoints()
    row.note:SetPoint("LEFT", row.leader, "RIGHT", 6, 0)
    row.note:SetPoint("RIGHT", row, "LEFT", cols.size - 2, 0)
    row.note:SetText(note)
    row.size:ClearAllPoints(); row.size:SetPoint("LEFT", row, "LEFT", cols.size, 0); row.size:SetWidth(GroupesPanel.COLS.size.w)
    row.size:SetText(GroupesPanel.SizeText(l.size, l.capacity))
    row.min:ClearAllPoints(); row.min:SetPoint("LEFT", row, "LEFT", cols.min, 0); row.min:SetWidth(GroupesPanel.COLS.min.w)
    row.min:SetText((l.minLevel or 0) > 0 and L("GROUPS_LVL_SHORT", l.minLevel) or "")
    drawNeed(row.chips, l.need, cols.need, row)
    row.age:ClearAllPoints(); row.age:SetPoint("RIGHT", row, "LEFT", cols.right, 0)
    row.age:SetText(GroupesPanel.Age(l.start, t))
    local dim = l.expired or l.hidden
    row:SetAlpha(dim and 0.55 or 1)
    row.bg:SetColorTexture(1, 1, 1, view.open == el.key and 0.08 or 0.03)
end

-- An application's state on its row: a short line, the reason in the tooltip.
function GroupesPanel.AppText(app, t)
    if not app then return "" end
    local role = app.role and GroupesPanel.RoleWord(app.role) or ""
    if app.state == "invited" then return "|cff33e633" .. L("GROUPS_APP_INVITED") .. "|r" end
    if app.state == "failed" then return "|cffff6a50" .. GroupesPanel.Reason("GROUPS_APPLY_ERR_", app.reason or "lockdown") .. "|r" end
    local d = app.since and (t - app.since) or 0
    if d < 60 then return L("GROUPS_APP_PENDING_NOW", role) end
    return L("GROUPS_APP_PENDING", role, math.floor(d / 60))
end

function INIT.status(row, el)
    local app = el.l.app
    row.text:SetText(GroupesPanel.AppText(app, GetTime()))
    row.withdraw:SetText(app.state == "failed" and L("GROUPS_OK") or L("GROUPS_WITHDRAW"))
    row.withdraw:SetEnabled(not current.ended[el.key:gsub(":s$", "")])
end

-- The roles one may apply as on this listing, the preference first chosen.
function GroupesPanel.ApplyRoles(l, me)
    local out = {}
    for _, r in ipairs(GroupesPanel.ROLES) do
        if (l.need[r] or 0) > 0 and me.classRoles[r] then out[#out + 1] = r end
    end
    return out
end

function INIT.apply(row, el)
    local me = current.me
    local choices = GroupesPanel.ApplyRoles(el.l, me)
    local chosen = view.applyRole
    local valid = false
    for _, r in ipairs(choices) do if r == chosen then valid = true end end
    if not valid then
        local pref = GroupesPanel.Preference(me.guid)
        chosen = choices[1]
        for _, r in ipairs(choices) do if r == pref then chosen = r end end
        view.applyRole = chosen
    end
    row.as:SetText(L("GROUPS_APPLY_AS"))
    local x = 0
    for _, cb in ipairs(row.radios) do
        local can = false
        for _, r in ipairs(choices) do if r == cb.role then can = true end end
        cb:SetShown(can)
        if can then
            cb:ClearAllPoints()
            cb:SetPoint("LEFT", row.as, "RIGHT", 10 + x, 0)
            cb:SetChecked(cb.role == chosen)
            GroupesPanel.SetRole(cb.icon, cb.role)
            cb.word:SetText(GroupesPanel.RoleWord(cb.role))
            x = x + 92
        end
    end
    if row.note:GetText() ~= view.applyNote then row.note:SetText(view.applyNote) end
    row.count:SetText(PP.GroupesForm.Letters(view.applyNote) .. "/" .. Groupes.NOTE_APPLY)
    row.go:SetText(L("GROUPS_APPLY"))
    row.cancel:SetText(L("GROUPS_CANCEL"))
    row.go:SetEnabled(chosen ~= nil and not current.ended[el.key])
    row.error:SetText(view.applyError or "")
end

local function playerWhat(f)
    local what = f.activity and f.activity ~= 0 and GroupesPanel.ActivityName(f.activity, f.kind)
                 or L("GROUPS_ANY_" .. (f.kind or "a"))
    return what
end
GroupesPanel.PlayerWhat = playerWhat

function INIT.player(row, el)
    local f, src, t = el.f, current.src, GetTime()
    local me = current.me
    local who = el.me and GroupesPanel.Person(src, me.guid) or GroupesPanel.Person(src, f.guid, f.name)
    PP.Annuaire.ClassIcon(row.icon, who.classToken or (el.me and me.classToken))
    local name = who.name
    if el.me then name = "|cffffd100" .. esc(who.plain) .. " " .. L("GROUPS_YOU") .. "|r" end
    row.name:SetText(name)
    local level = el.me and me.level or who.level
    row.level:SetText(level and tostring(level) or "")
    drawRoles(row.roles, f.roles, 160, row)
    row.what:SetText(playerWhat(f))
    local canInvite = el.leading and not el.me
    row.invite:SetShown(canInvite)
    if canInvite then
        row.invite:ClearAllPoints()
        row.invite:SetPoint("RIGHT", row, "RIGHT", -46, 0)
        row.invite:SetText(L("GROUPS_INVITE"))
        row.invite:SetEnabled(not current.ended[el.key])
    end
    row.age:ClearAllPoints(); row.age:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.age:SetText(el.me and "" or GroupesPanel.Age(f.start, t))
    row.note:ClearAllPoints()
    row.note:SetPoint("LEFT", row.what, "RIGHT", 4, 0)
    row.note:SetPoint("RIGHT", canInvite and row.invite or row.age, "LEFT", -4, 0)
    row.note:SetText(esc(f.note or ""))
    row.bg:SetColorTexture(el.me and 0.91 or 1, el.me and 0.69 or 1, el.me and 0.23 or 1, el.me and 0.08 or 0.03)
end

function INIT.applicant(row, el)
    local a, mine, src, t = el.a, el.mine, current.src, GetTime()
    local who = GroupesPanel.Person(src, a.guid, a.name)
    PP.Annuaire.ClassIcon(row.icon, who.classToken)
    row.name:SetText(who.name)
    row.level:SetText(who.level and tostring(who.level) or "")
    GroupesPanel.SetRole(row.roleIcon, a.role)
    row.role:SetText(GroupesPanel.RoleWord(a.role))
    local stillNeeded = (mine.need[a.role] or 0) > 0
    row.ring:SetShown(stillNeeded and a.outcome == "pending")
    row.filled:SetText(stillNeeded and "" or L("GROUPS_ROLE_FILLED"))
    row.role:SetAlpha(stillNeeded and 1 or 0.5)
    local note = a.note and a.note ~= "" and ("|cff9a9a9a" .. esc(a.note) .. "|r") or ""
    local warn = ""
    local waiting = mine.invites and mine.invites[a.role] or 0
    if a.outcome == "pending" and waiting > 0 and waiting >= (mine.need[a.role] or 0) then
        warn = "|cffffa25a" .. L("GROUPS_OUTSTANDING", GroupesPanel.RoleWord(a.role)) .. "|r"
    end
    row.note:SetText(note .. (note ~= "" and warn ~= "" and "  " or "") .. warn)
    local gone = current.ended[el.key]
    if a.member or a.outcome == "joined" then
        row.state:SetText("|cff33e633" .. L("GROUPS_JOINED") .. "|r")
        row.invite:Hide(); row.decline:Hide()
    elseif a.outcome == "invited" then
        local left = (a.invitedAt or t) + Groupes.INVITE_WAIT - t
        row.state:SetText(L("GROUPS_INVITE_SENT", mmss(left)))
        row.invite:Hide()
        row.decline:Show(); row.decline:SetText(L("GROUPS_DECLINE")); row.decline:SetEnabled(not gone)
    else
        local lapsed = a.invitedAt ~= nil
        row.state:SetText(lapsed and ("|cffa8a8a8" .. L("GROUPS_LAPSED") .. "|r") or "")
        row.invite:Show(); row.invite:SetText(L(lapsed and "GROUPS_REINVITE" or "GROUPS_INVITE"))
        row.invite:SetEnabled(not gone and not a.hidden)
        row.decline:Show(); row.decline:SetText(L("GROUPS_DECLINE")); row.decline:SetEnabled(not gone)
    end
    row:SetAlpha(a.hidden and 0.55 or 1)
end

function INIT.mine(row, el)
    local mine, t = el.mine, GetTime()
    local cols = GroupesPanel.Columns(row:GetWidth())
    GroupesPanel.SetArt(row.thumb, mine.activity, mine.kind)
    row.name:SetWidth(cols.textW)
    row.name:SetText(GroupesPanel.ActivityName(mine.activity, mine.kind))
    local ago = mine.postedAt and (t - mine.postedAt) or 0
    local posted = ago < 60 and L("GROUPS_POSTED_NOW") or L("GROUPS_POSTED", math.floor(ago / 60))
    local note = mine.note and mine.note ~= "" and (esc(mine.note) .. " · ") or ""
    row.line2:SetWidth(cols.textW)
    row.line2:SetText(note .. posted)
    row.size:ClearAllPoints(); row.size:SetPoint("TOPLEFT", row, "TOPLEFT", cols.size, -8); row.size:SetWidth(GroupesPanel.COLS.size.w)
    row.size:SetText(GroupesPanel.SizeText(mine.size, mine.capacity))
    row.min:ClearAllPoints(); row.min:SetPoint("TOPLEFT", row, "TOPLEFT", cols.min, -9); row.min:SetWidth(GroupesPanel.COLS.min.w)
    row.min:SetText((mine.minLevel or 0) > 0 and L("GROUPS_LVL_SHORT", mine.minLevel) or "")
    drawNeed(row.chips, mine.need, cols.need, row, el.h / 2 - 15)
    row.notice:ClearAllPoints()
    row.notice:SetPoint("TOPLEFT", row.line2, "BOTTOMLEFT", 0, -5)
    row.notice:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.notice:SetText(el.notice and L(el.notice) or "")
    local b1, b2, b3 = row.b1, row.b2, row.b3
    b1:SetScript("OnClick", nil); b2:SetScript("OnClick", nil); b3:SetScript("OnClick", nil)
    if not mine.ended then
        local left = (mine.endsAt or t) - t
        row.exp:SetText(L("GROUPS_EXPIRES_IN", math.max(0, math.ceil(left / 60))))
        row.exp:SetTextColor(left <= Groupes.EXTEND_WINDOW and 1 or 0.85, left <= Groupes.EXTEND_WINDOW and 0.64 or 0.85,
                             left <= Groupes.EXTEND_WINDOW and 0.35 or 0.85)
        b1:SetShown(left <= Groupes.EXTEND_WINDOW)
        b1:SetText(L("GROUPS_EXTEND")); b1:SetScript("OnClick", function() GroupesPanel.Act("Extend", "L") end)
        b2:Show(); b2:SetText(L("GROUPS_EDIT")); b2:SetScript("OnClick", function() PP.GroupesForm.OpenPublish(true) end)
        b3:Show(); b3:SetText(L("GROUPS_REMOVE")); b3:SetScript("OnClick", function() GroupesPanel.Act("TakeDown") end)
    else
        row.exp:SetText("")
        b1:Hide()
        b2:SetShown(el.republish ~= nil)
        b2:SetText(L("GROUPS_REPUBLISH")); b2:SetScript("OnClick", function() PP.GroupesForm.OpenPublish(false, el.republish) end)
        b2:SetWidth(140)
        b3:Show(); b3:SetText(L("GROUPS_CLOSE_CARD"))
        b3:SetScript("OnClick", function()
            view.closedMine = mine.id
            GroupesPanel.Redraw(true)
        end)
    end
    if not mine.ended then b2:SetWidth(76) end
end

function INIT.result(row, el)
    local app = el.app
    local l
    for _, x in ipairs(current.m.listings) do if x.key == app.key then l = x end end
    row.name:SetText(l and GroupesPanel.ActivityName(l.activity, l.kind) or L("GROUPS_GROUP_OF", esc(app.leaderName or "?")))
    row.text:SetText(GroupesPanel.Reason("GROUPS_RESULT_", app.state or "closed"))
    row.ok:SetText(L("GROUPS_OK"))
end

function INIT.empty(row, el)
    row.text:SetText(el.text or "")
    row.hint:SetText(el.hint or "")
end

function INIT.hidden(row, el)
    row.text:SetText(el.text)
    row.all.text:SetText(L("GROUPS_SHOW_ALL"))
    row.all:SetWidth(math.max(40, (row.all.text:GetStringWidth() or 60) + 4))
end

-- A row of one kind outside the list (the publish form's preview).
function GroupesPanel.MakeRow(kind, parent)
    local row = CreateFrame("Button", nil, parent)
    row.kind = kind
    BUILD[kind](row)
    return row
end
function GroupesPanel.DrawRow(row, el) INIT[row.kind](row, el) end

--------------------------------------------------------------------------------
-- Actions
--------------------------------------------------------------------------------

local function core() return current and current.src.core() end

-- A core action, then a redraw; its refusal as a line in the panel.
function GroupesPanel.Act(name, ...)
    local c = core()
    if not c or not c[name] then return false end
    local ok, why = c[name](...)
    GroupesPanel.Redraw(true)
    return ok, why
end

function GroupesPanel.ClickListing(row, b)
    local el = row.el
    if not el then return end
    if b == "RightButton" then
        if current.src.live then
            local who = current.src.byGuid(el.l.guid)
            if who then hideTip(); API.MemberMenu(who.name, who.guid, not who.offline, row) end
        end
        return
    end
    if current.ended[el.key] or el.leading or openApp(el.l.app) or not el.l.eligible then return end
    -- A note belongs to the listing it was written for: opening another
    -- group's form, or closing this one, starts it empty (Codex, #56).
    if view.open == el.key then view.open = nil else view.open = el.key end
    view.applyNote, view.applyError, view.applyRole = "", nil, nil
    GroupesPanel.Redraw(true)
end

-- The listing as the core has it now, only while it is the one shown: a
-- leader's replacement keeps their key with a new id (Codex, #56). Checked
-- at the click, so a redraw still to come can't let an old form through.
local function stillListing(c, l)
    for _, v in ipairs(c.Model().listings) do
        if v.key == l.key and v.id == l.id then return v end
    end
end
-- The applicant as the core has it now, only while it is the application
-- shown: the same listing, the same op (a reapplication has a new one).
local function stillApplicant(c, el)
    local m = c.Model().mine
    if not (m and el.mine and m.id == el.mine.id and not m.ended) then return nil end
    for _, a in ipairs(m.applicants) do
        if a.guid == el.a.guid and a.op == el.a.op then return a end
    end
end

function GroupesPanel.Apply(el)
    if not el or not view.applyRole then return end
    local c = core()
    if not c then return end
    if current.ended[el.key] or not stillListing(c, el.l) then
        view.applyError = L("GROUPS_APPLY_ERR_changed")
        return GroupesPanel.Redraw()
    end
    local ok, why = c.Apply(el.l.key, view.applyRole, view.applyNote)
    if ok then
        GroupesPanel.SetPreference(current.me.guid, view.applyRole)
        view.open, view.applyNote, view.applyError = nil, "", nil
    else
        view.applyError = GroupesPanel.Reason("GROUPS_APPLY_ERR_", why)
    end
    GroupesPanel.Redraw(true)
end

function GroupesPanel.Withdraw(el)
    if not el then return end
    local app = el.l.app
    if app and app.state == "failed" then return GroupesPanel.Act("Dismiss", el.l.key) end
    return GroupesPanel.Act("Withdraw", el.l.key)
end
function GroupesPanel.Dismiss(el) if el then GroupesPanel.Act("Dismiss", el.app.key) end end
local function onApplicant(action, el)
    if not el then return end
    local c = core()
    if not c then return end
    if current.ended[el.key] or not stillApplicant(c, el) then return GroupesPanel.Redraw() end
    GroupesPanel.Act(action, el.a.guid)
end
function GroupesPanel.Invite(el) onApplicant("Invite", el) end
function GroupesPanel.Decline(el) onApplicant("Decline", el) end
function GroupesPanel.InviteFlag(el) if el then GroupesPanel.Act("InviteFlag", el.f.guid, el.f.id) end end

-- A click on a guildmate's name: whisper; right-click: the player menu.
local function whisperOrMenu(row, b, guid, name)
    local src = current.src
    if b == "RightButton" then
        local who = src.live and src.byGuid(guid)
        if who then hideTip(); API.MemberMenu(who.name, who.guid, not who.offline, row) end
        return
    end
    if src.live then src.whisper(name) end
end
function GroupesPanel.ClickPlayer(row, b)
    local el = row.el
    if el and not el.me then whisperOrMenu(row, b, el.f.guid, el.f.name) end
end
function GroupesPanel.ClickApplicant(row, b)
    local el = row.el
    if el then whisperOrMenu(row, b, el.a.guid, el.a.name) end
end

--------------------------------------------------------------------------------
-- Tooltips: everything a row truncates
--------------------------------------------------------------------------------

function GroupesPanel.ListingTip(row)
    local el = row.el
    if not el then return end
    local l, t = el.l, GetTime()
    local a = GroupesPanel.Activity(l.activity)
    local lines = { { a and a.full or GroupesPanel.ActivityName(l.activity, l.kind) } }
    if a and a.other then lines[#lines + 1] = { L("GROUPS_OTHER_LANG", a.other), 0.7, 0.7, 0.7 } end
    lines[#lines + 1] = { L("GROUPS_TIP_LEVEL", GroupesPanel.KindText(l.kind), (l.minLevel or 0) > 0 and l.minLevel or "-"), 1, 1, 1 }
    local who = GroupesPanel.Person(current.src, l.guid, l.name)
    local whoLine = who.name .. (who.level and (" " .. who.level) or "")
    if who.main then whoLine = whoLine .. " · " .. L("GROUPS_MAIN_OF", esc(who.main)) end
    lines[#lines + 1] = { whoLine }
    if l.note and l.note ~= "" then lines[#lines + 1] = { L("GROUPS_QUOTE", esc(l.note)), 1, 1, 1 } end
    local needs = {}
    for _, r in ipairs(GroupesPanel.ROLES) do
        if (l.need[r] or 0) > 0 then needs[#needs + 1] = l.need[r] .. " " .. GroupesPanel.RoleWord(r) end
    end
    lines[#lines + 1] = { #needs > 0 and L("GROUPS_TIP_GROUP", GroupesPanel.SizeText(l.size, l.capacity), table.concat(needs, ", "))
                          or L("GROUPS_TIP_NO_NEED", GroupesPanel.SizeText(l.size, l.capacity)), 0.8, 0.8, 0.8 }
    lines[#lines + 1] = { (t - (l.start or t)) < 60 and L("GROUPS_TIP_POSTED_NOW") or L("GROUPS_TIP_POSTED", math.floor((t - l.start) / 60)), 0.6, 0.6, 0.6 }
    if l.app then lines[#lines + 1] = { L("GROUPS_TIP_APPLIED", GroupesPanel.AppText(l.app, t)), 1, 0.82, 0 } end
    if not l.eligible and l.why and l.why ~= "own" then
        lines[#lines + 1] = { GroupesPanel.Reason("GROUPS_APPLY_ERR_", l.why), 1, 0.42, 0.31 }
    elseif l.eligible and not el.leading and not openApp(l.app) then
        lines[#lines + 1] = { L("GROUPS_TIP_APPLY"), 0.2, 0.9, 0.2 }
    end
    tipLines(row, lines)
end

function GroupesPanel.PlayerTip(row)
    local el = row.el
    if not el then return end
    local f, t = el.f, GetTime()
    local who = el.me and GroupesPanel.Person(current.src, current.me.guid) or GroupesPanel.Person(current.src, f.guid, f.name)
    local lines = { { who.name .. (who.level and (" " .. who.level) or "") } }
    if who.main then lines[#lines + 1] = { L("GROUPS_MAIN_OF", esc(who.main)), 0.7, 0.7, 0.7 } end
    lines[#lines + 1] = { L("GROUPS_TIP_AVAIL", playerWhat(f)), 1, 1, 1 }
    local roles = {}
    for r in (f.roles or ""):gmatch("[thd]") do roles[#roles + 1] = GroupesPanel.RoleWord(r) end
    lines[#lines + 1] = { L("GROUPS_TIP_ROLES", table.concat(roles, ", ")), 0.8, 0.8, 0.8 }
    if f.note and f.note ~= "" then lines[#lines + 1] = { L("GROUPS_QUOTE", esc(f.note)), 1, 1, 1 } end
    if not el.me then
        lines[#lines + 1] = { (t - (f.start or t)) < 60 and L("GROUPS_TIP_SINCE_NOW") or L("GROUPS_TIP_SINCE", math.floor((t - f.start) / 60)), 0.6, 0.6, 0.6 }
        lines[#lines + 1] = { L(el.leading and "GROUPS_TIP_INVITE" or "GROUPS_TIP_WHISPER"), 0.2, 0.9, 0.2 }
    end
    tipLines(row, lines)
end

function GroupesPanel.ApplicantTip(row)
    local el = row.el
    if not el then return end
    local a = el.a
    local who = GroupesPanel.Person(current.src, a.guid, a.name)
    local lines = { { who.name .. (who.level and (" " .. who.level) or "") } }
    if who.main then lines[#lines + 1] = { L("GROUPS_MAIN_OF", esc(who.main)), 0.7, 0.7, 0.7 } end
    lines[#lines + 1] = { GroupesPanel.RoleWord(a.role), 1, 1, 1 }
    if a.note and a.note ~= "" then lines[#lines + 1] = { L("GROUPS_QUOTE", esc(a.note)), 1, 1, 1 } end
    if a.outcome == "pending" and (el.mine.invites and (el.mine.invites[a.role] or 0) > 0) then
        lines[#lines + 1] = { L("GROUPS_OUTSTANDING_TIP"), 1, 0.64, 0.35 }
    end
    lines[#lines + 1] = { L("GROUPS_TIP_WHISPER"), 0.2, 0.9, 0.2 }
    tipLines(row, lines)
end

--------------------------------------------------------------------------------
-- The frame: band controls, list, held notice, footer
--------------------------------------------------------------------------------

local function newRow(kind)
    local pool = pools[kind]
    local row = pool and table.remove(pool)
    if row then return row end
    row = CreateFrame("Button", nil, panel.content)
    row.kind = kind
    BUILD[kind](row)
    return row
end
local function releaseRow(row)
    row:Hide()
    row.el = nil
    pools[row.kind] = pools[row.kind] or {}
    table.insert(pools[row.kind], row)
end

local function filterDropdown(parent)
    local tpl = PP.Annuaire.Template("WowStyle1DropdownTemplate", "UIPanelButtonTemplate")
    local dd = CreateFrame(tpl == "UIPanelButtonTemplate" and "Button" or "DropdownButton", nil, parent, tpl)
    dd:SetSize(96, 20)
    if tpl == "WowStyle1DropdownTemplate" then
        dd:SetupMenu(function(_, root)
            for _, k in ipairs(GroupesPanel.ACT_FILTERS) do
                root:CreateRadio(L("GROUPS_ACT_" .. k), function() return GroupesPanel.ActFilter() == k end,
                                 function() GroupesPanel.SetActFilter(k) end)
            end
        end)
    else
        dd.cycles = true
        dd:SetScript("OnClick", function()
            local cur = GroupesPanel.ActFilter()
            for i, k in ipairs(GroupesPanel.ACT_FILTERS) do
                if k == cur then GroupesPanel.SetActFilter(GroupesPanel.ACT_FILTERS[i % #GroupesPanel.ACT_FILTERS + 1]); return end
            end
        end)
    end
    return dd
end

local function build()
    local page, top = PP.FinderTab.Page(), PP.FinderTab.Band()
    if not page or not top then return nil end
    panel = {}
    -- The band: the filters, under the eye's edge (FinderTab.BAND).
    local f = CreateFrame("Frame", nil, top)
    f:SetSize(440, 22)
    f:SetPoint("TOPLEFT", page, "TOPLEFT", 8, -34)
    f:SetFrameLevel(top:GetFrameLevel() + 2)
    panel.filters = f
    f.actLabel = font(f, "GameFontNormal", "LEFT")
    f.actLabel:SetPoint("LEFT", f, "LEFT", 0, 0)
    f.act = filterDropdown(f)
    f.act:SetPoint("LEFT", f.actLabel, "RIGHT", 6, 0)
    f.rolesLabel = font(f, "GameFontNormal", "LEFT")
    f.rolesLabel:SetPoint("LEFT", f.act, "RIGHT", 10, 0)
    f.roles = {}
    for i, r in ipairs(GroupesPanel.ROLES) do
        local b = CreateFrame("CheckButton", nil, f)
        b:SetSize(20, 20)
        b.icon = tex(b); b.icon:SetAllPoints(b)
        b.role = r
        b:SetScript("OnClick", function(self) GroupesPanel.Toggle(current and current.me.guid, self.role) end)
        b:SetScript("OnEnter", function(self) tipLines(self, { { GroupesPanel.RoleWord(self.role) } }) end)
        b:SetScript("OnLeave", hideTip)
        f.roles[i] = b
    end
    f.compat = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    f.compat:SetSize(22, 22)
    f.compat:SetPoint("RIGHT", f, "RIGHT", -120, 0)
    f.compat:SetScript("OnClick", function(self) GroupesPanel.SetCompat(self:GetChecked() == true) end)
    f.compat:SetScript("OnEnter", function(self) tipLines(self, { { L("GROUPS_COMPAT") }, { L("GROUPS_COMPAT_TIP"), 1, 1, 1 } }) end)
    f.compat:SetScript("OnLeave", hideTip)
    -- The demo's warning, in the band.
    panel.demo = font(top, "GameFontRedSmall", "RIGHT")
    panel.demo:SetPoint("TOPRIGHT", top, "TOPRIGHT", -30, -11)

    -- The list.
    local scroll = CreateFrame("ScrollFrame", nil, page, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", page, "TOPLEFT", 6, -(GroupesPanel.LIST_TOP + 2))
    scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -24, GroupesPanel.FOOTER_H + 6)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(GroupesPanel.WIDTH, 10)
    scroll:SetScrollChild(content)
    panel.scroll, panel.content = scroll, content
    -- New listings held while the pointer is over the list: a fixed strip
    -- over the list's top edge, so nothing under it moves.
    local held = CreateFrame("Button", nil, page)
    held:SetHeight(18)
    held:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, 0)
    held:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 0, 0)
    held:SetFrameLevel(scroll:GetFrameLevel() + 20)
    held.bg = tex(held, "BACKGROUND")
    held.bg:SetAllPoints(held)
    held.bg:SetColorTexture(0.10, 0.08, 0.04, 0.95)
    held.text = font(held, "GameFontNormalSmall", "LEFT")
    held.text:SetPoint("LEFT", held, "LEFT", 4, 0)
    held.show = CreateFrame("Button", nil, held)
    held.show:SetSize(60, 16)
    held.show.text = font(held.show, "GameFontHighlightSmall", "LEFT")
    held.show.text:SetAllPoints(held.show)
    held.show:SetPoint("LEFT", held.text, "RIGHT", 6, 0)
    held.show:SetScript("OnClick", function() GroupesPanel.Redraw(true, true) end)
    held:SetScript("OnEnter", function(self) tipLines(self, { { L("GROUPS_HELD_TIP"), 1, 1, 1 } }) end)
    held:SetScript("OnLeave", hideTip)
    held:Hide()
    panel.held = held
    -- A notice instead of the list's actions (a member who isn't the leader).
    panel.notice = font(page, "GameFontNormalSmall", "LEFT")
    panel.notice:SetWordWrap(true)
    panel.notice:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 12, 10)
    panel.notice:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -12, 10)
    -- The footer.
    local foot = CreateFrame("Frame", nil, page)
    foot:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 6, 4)
    foot:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -6, 4)
    foot:SetHeight(GroupesPanel.FOOTER_H)
    foot.left = button(foot, 150, 22)
    foot.left:SetPoint("BOTTOMLEFT", foot, "BOTTOMLEFT", 2, 2)
    foot.right = button(foot, 150, 22)
    foot.right:SetPoint("BOTTOMRIGHT", foot, "BOTTOMRIGHT", -2, 2)
    foot.right2 = button(foot, 80, 22)
    foot.right2:SetPoint("RIGHT", foot.right, "LEFT", -4, 0)
    foot.status = CreateFrame("Frame", nil, foot)
    foot.status:SetHeight(GroupesPanel.STATUS_H)
    foot.status:SetPoint("BOTTOMLEFT", foot, "BOTTOMLEFT", 2, 26)
    foot.status:SetPoint("BOTTOMRIGHT", foot, "BOTTOMRIGHT", -2, 26)
    foot.status.dot = tex(foot.status); foot.status.dot:SetSize(8, 8)
    foot.status.dot:SetColorTexture(0.2, 0.9, 0.2, 1)
    foot.status.dot:SetPoint("LEFT", foot.status, "LEFT", 2, 0)
    foot.status.text = font(foot.status, "GameFontHighlightSmall", "LEFT")
    foot.status.text:SetPoint("LEFT", foot.status.dot, "RIGHT", 5, 0)
    foot.status.text:SetPoint("RIGHT", foot.status, "RIGHT", 0, 0)
    foot.status.extend = button(foot.status, 80, 18)
    foot.status.extend:SetPoint("RIGHT", foot.status, "RIGHT", 0, 0)
    foot.status:SetScript("OnEnter", function(self) if self.tip then tipLines(self, { { self.tip, 1, 1, 1 } }) end end)
    foot.status:SetScript("OnLeave", hideTip)
    foot.status:EnableMouse(true)
    panel.foot = foot
    -- The forms (publish, availability) are GroupesForm's.
    PP.GroupesForm.Build(page, top)
    return panel
end

-- The footer, by situation.
local function drawFooter(m, me)
    local foot = panel.foot
    local mf = m.myFlag and not m.myFlag.ended and m.myFlag or nil
    local leading = m.mine ~= nil and not m.mine.ended
    local memberOnly = me.inGroup and not me.isLeader
    foot.left:SetScript("OnClick", nil); foot.right:SetScript("OnClick", nil); foot.right2:SetScript("OnClick", nil)
    foot.right2:Hide()
    foot.status:Hide()
    panel.notice:Hide()
    local footH = GroupesPanel.FOOTER_H
    if view.mode == "publish" then
        foot:Hide()
        return PP.GroupesForm.FooterHeight()
    elseif view.mode == "avail" then
        foot:Hide()
        return PP.GroupesForm.AvailHeight()
    end
    if leading then
        foot:Hide()
        return 0
    end
    if memberOnly then
        foot:Hide()
        local leaderName = current.leaderName
        local listed
        for _, l in ipairs(m.listings) do if leaderName and l.name == leaderName then listed = true end end
        panel.notice:SetText(leaderName and L(listed and "GROUPS_MANAGED_BY" or "GROUPS_LEADER_ONLY", esc(leaderName)) or "")
        panel.notice:Show()
        return 30
    end
    foot:Show()
    foot.left:SetText(L("GROUPS_PUBLISH"))
    foot.left:SetScript("OnClick", function() PP.GroupesForm.OpenPublish(false) end)
    foot.left:Show()
    if mf then
        local t = GetTime()
        local left = math.max(0, math.ceil(((mf.endsAt or t) - t) / 60))
        foot.status.text:SetText(L("GROUPS_AVAIL_STATUS", playerWhat(mf), left))
        foot.status.tip = L("GROUPS_AVAIL_TIP", left)
        -- Prolonger in its last EXTEND_WINDOW, as the listing's (Codex, #56).
        local ext = foot.status.extend
        ext:SetShown((mf.endsAt or t) - t <= Groupes.EXTEND_WINDOW)
        ext:SetText(L("GROUPS_EXTEND"))
        ext:SetScript("OnClick", function() GroupesPanel.Act("Extend", "F") end)
        foot.status.text:SetPoint("RIGHT", foot.status, "RIGHT", ext:IsShown() and -84 or 0, 0)
        foot.status:Show()
        foot.right:SetText(L("GROUPS_REMOVE"))
        foot.right:SetWidth(80)
        foot.right:SetScript("OnClick", function() GroupesPanel.Act("LowerFlag") end)
        foot.right2:SetText(L("GROUPS_EDIT"))
        foot.right2:SetScript("OnClick", function() PP.GroupesForm.OpenAvail(true) end)
        foot.right2:Show()
        footH = footH + GroupesPanel.STATUS_H + 4
    else
        foot.right:SetText(L("GROUPS_AVAIL"))
        foot.right:SetWidth(150)
        foot.right:SetScript("OnClick", function() PP.GroupesForm.OpenAvail(false) end)
        foot.right:SetEnabled(not me.inGroup)
    end
    foot:SetHeight(footH)
    return footH
end

local function drawBand(me)
    local f = panel.filters
    local browse = view.mode ~= "publish"
    f:SetShown(browse)
    if not browse then return end
    f.actLabel:SetText(L("GROUPS_ACTIVITY"))
    if f.act.cycles then f.act:SetText(L("GROUPS_ACT_" .. GroupesPanel.ActFilter()))
    elseif f.act.GenerateMenu then f.act:GenerateMenu() end
    f.rolesLabel:SetText(L("GROUPS_ROLES"))
    local toggles = GroupesPanel.Toggles(me.guid)
    local x = 0
    for _, b in ipairs(f.roles) do
        local can = me.classRoles[b.role] == true
        b:SetShown(can)
        if can then
            b:ClearAllPoints()
            b:SetPoint("LEFT", f.rolesLabel, "RIGHT", 6 + x, 0)
            GroupesPanel.SetRole(b.icon, b.role)
            b.icon:SetAlpha(toggles[b.role] and 1 or 0.4)
            b:SetChecked(toggles[b.role] == true)
            x = x + 22
        end
    end
    f.compat:SetChecked(GroupesPanel.Compat())
    if f.compat.text then f.compat.text:SetText(L("GROUPS_COMPAT")) end
end

-- Lays the rows out from the top; keeps the first visible entry where it was.
local function layout(els)
    local scroll, content = panel.scroll, panel.content
    local width = scroll:GetWidth()
    if not width or width <= 0 then width = GroupesPanel.WIDTH end
    content:SetWidth(width)
    -- The first visible row and its offset, to keep it in place.
    local offset = scroll:GetVerticalScroll() or 0
    local anchorKey, anchorDelta
    local y = 0
    for _, key in ipairs(shown) do
        local r = rows[key]
        if r and r.el then
            if r.top + r.el.h > offset then anchorKey, anchorDelta = key, offset - r.top; break end
        end
    end
    local keep = {}
    for _, el in ipairs(els) do keep[el.key] = true end
    for key, r in pairs(rows) do
        if not keep[key] then releaseRow(r); rows[key] = nil end
    end
    shown = {}
    local newOffset
    for _, el in ipairs(els) do
        local r = rows[el.key]
        if r and r.kind ~= el.kind then releaseRow(r); r = nil end
        if not r then r = newRow(el.kind); rows[el.key] = r end
        r.el, r.top = el, y
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        r:SetSize(width, el.h)
        r:Show()
        INIT[el.kind](r, el)
        if el.key == anchorKey then newOffset = y + anchorDelta end
        shown[#shown + 1] = el.key
        y = y + el.h + 1
    end
    content:SetHeight(math.max(y, 1))
    if newOffset and newOffset ~= offset then scroll:SetVerticalScroll(math.max(0, newOffset)) end
end

-- The same rows, their cells redrawn from the new model (nothing moves).
local function inPlace(byKey)
    for _, key in ipairs(shown) do
        local r = rows[key]
        local el = byKey[key]
        if r and el and el.kind == r.kind then
            el.h = r.el.h
            r.el = el
            INIT[el.kind](r, el)
        elseif r and r.el then
            current.ended[key] = true      -- gone: its actions disabled until the rebuild
            INIT[r.kind](r, r.el)
        end
    end
end

local function sameOrder(els)
    if #els ~= #shown then return false end
    for i, el in ipairs(els) do
        if shown[i] ~= el.key then return false end
        local r = rows[el.key]
        if not r or r.kind ~= el.kind then return false end
    end
    return true
end

function GroupesPanel.IsShown() return panel ~= nil and PP.FinderTab.IsShown() end

-- Redraws from the current model. structural: the player asked for it (a
-- filter, a sort, a fold), so it rebuilds even under the pointer. force: the
-- held notice's Afficher.
function GroupesPanel.Redraw(structural, force)
    if not PP.FinderTab.IsShown() then return end
    if not panel and not build() then return end
    local src = PP.GroupesLive.Source()
    local c = src.core()
    if not c then return end
    local m = c.Model()
    local els, me = GroupesPanel.Elements(src, m, GetTime())
    local _, leaderName = src.members()
    current = { src = src, m = m, me = me, els = els, ended = current and current.ended or {}, leaderName = leaderName }
    panel.demo:SetText(src.live and "" or L("GROUPS_DEMO"))
    drawBand(me)
    local footH = drawFooter(m, me)
    panel.scroll:ClearAllPoints()
    local top = GroupesPanel.LIST_TOP + 2
    panel.scroll:SetPoint("TOPLEFT", PP.FinderTab.Page(), "TOPLEFT", 6, -top)
    panel.scroll:SetPoint("BOTTOMRIGHT", PP.FinderTab.Page(), "BOTTOMRIGHT", -24, footH + 6)
    if view.mode == "publish" then
        panel.scroll:Hide(); panel.held:Hide()
        PP.GroupesForm.Draw(src, m, me)
        return
    elseif view.mode == "avail" then
        PP.GroupesForm.Draw(src, m, me)
    else
        PP.GroupesForm.Hide()
    end
    panel.scroll:Show()
    local byKey, newListings = {}, 0
    for _, el in ipairs(els) do byKey[el.key] = el end
    if sameOrder(els) then
        current.ended = {}
        inPlace(byKey)
        heldCount = 0
    elseif not structural and not force and panel.scroll:IsMouseOver() then
        -- Hold: what's shown updates in place; the new listings are counted.
        local drawn = {}
        for _, k in ipairs(shown) do drawn[k] = true end
        for _, el in ipairs(els) do if el.kind == "listing" and not drawn[el.key] then newListings = newListings + 1 end end
        inPlace(byKey)
        heldCount = newListings
        panel.pending = true
    else
        current.ended = {}
        layout(els)
        heldCount, panel.pending = 0, false
    end
    panel.held:SetShown(heldCount > 0)
    if heldCount > 0 then
        panel.held.text:SetText(L(heldCount == 1 and "GROUPS_HELD1" or "GROUPS_HELDN", heldCount))
        panel.held.show.text:SetText(L("GROUPS_HELD_SHOW"))
    end
end

-- A held rebuild happens once the pointer leaves the list.
local watcher = CreateFrame("Frame")
local since = 0
watcher:SetScript("OnUpdate", function(_, elapsed)
    if not panel or not PP.FinderTab.IsShown() then return end
    since = since + elapsed
    if since < 1 then return end
    since = 0
    if panel.pending and not panel.scroll:IsMouseOver() then
        GroupesPanel.Redraw(false, true)
    else
        GroupesPanel.Redraw(false)       -- ages and countdowns, in place
    end
end)

function GroupesPanel.SetMode(mode)
    view.mode = mode
    if mode == "browse" then PP.GroupesForm.Hide() end
    GroupesPanel.Redraw(true)
end
function GroupesPanel.Mode() return view.mode end

function GroupesPanel.Refresh()
    if panel then GroupesPanel.Redraw(true) end
end

PP.FinderTab.OnChange(function(what)
    if what == "shown" then
        GroupesPanel.Redraw(true)
    else
        view.open, view.applyNote, view.applyError, view.showAll = nil, "", nil, false
        if view.mode ~= "browse" then view.mode = "browse"; PP.GroupesForm.Hide() end
        hideTip()
    end
end)
PP.GroupesLive.OnChange(function() GroupesPanel.Redraw(false) end)

GroupesPanel._test = {
    panel = function() return panel end,
    rows = function() return rows end,
    shown = function() return shown end,
    current = function() return current end,
    view = view,
    reset = function()
        panel, rows, pools, shown, current, heldCount = nil, {}, {}, {}, nil, 0
        view.folded, view.open, view.applyRole, view.applyNote, view.applyError = {}, nil, nil, "", nil
        view.showAll, view.closedMine, view.mode, view.joinedAt = false, nil, "browse", {}
        activityCache = {}
    end,
}
