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
-- A kind's group finder category, for its icon when the activity says none.
GroupesPanel.KIND_CATEGORY = { d = 2, r = 114, a = 116 }
GroupesPanel.LOADING_ASPECT = 4 / 3              -- a loading screen's narrow (4:3) file
GroupesPanel.BORDER = { 0.60, 0.48, 0.26 }        -- the thumbnails' bronze
GroupesPanel.GROUND = { 0.07, 0.06, 0.05, 1 }     -- under a thumbnail, before its art
-- An application's icons, the client's own files (checked with
-- GetFileIDFromPath; none when missing).
GroupesPanel.ICON_PENDING = "Interface\\Common\\mini-hourglass"
GroupesPanel.ICON_INVITED = "Interface\\RaidFrame\\ReadyCheck-Ready"

-- The board's look, in one place to tune after testing in game.
--   font: a native font object, a height (that object's own raised: its face
--         and outline kept) and a colour, each optional but the object;
--   the rest: sizes and gaps in UI units.
GroupesPanel.STYLE = {
    font = {
        section  = { "GameFontNormalMed2" },                           -- section bars (14)
        sub      = { "GameFontNormalMed1" },                           -- secondary headers (13)
        col      = { "GameFontNormalSmall2" },                         -- column labels (11)
        instance = { "GameFontHighlightMed2", 15 },                    -- the instance, first (15, then 14, 13 when long)
        who      = { "GameFontHighlight" },                            -- a guildmate (12, class colour)
        level    = { "GameFontHighlight", nil, { 0.80, 0.80, 0.80 } },
        note     = { "GameFontHighlightSmall2", nil, { 0.85, 0.81, 0.69 } },   -- (11)
        sep      = { "GameFontHighlight", nil, { 0.50, 0.50, 0.50 } },         -- a line's "·"
        number   = { "GameFontHighlight", 13 },                        -- size, minimum level
        count    = { "GameFontHighlight" },                            -- a role's count (12)
        age      = { "GameFontHighlightSmall2", nil, { 0.66, 0.66, 0.66 } },
        status   = { "GameFontNormal" },                               -- an application's state (gold)
        link     = { "GameFontNormal" },                               -- the band's counters (gold)
        text     = { "GameFontHighlight" },                            -- plain lines (12)
        hint     = { "GameFontHighlightSmall2", nil, { 0.70, 0.70, 0.70 } },
        heading  = { "GameFontNormalLarge" },                          -- the empty board's heading (16)
    },
    instanceSizes = { 15, 14, 13 },
    thumb = { w = 54, h = 34, x = 6, top = 6, zoom = 0.71 },  -- zoom: y 0.20-0.80, under the logo (P9)
    role = 19,           -- role icons (16 before: +19 %)
    roleBand = 22,       -- the band's role toggles
    pairGap = 3,         -- between two role/count pairs
    sepGap = 4,          -- around a line's "·"
    textGap = 8,         -- between the thumbnail and the text
    colGap = 4,          -- between two columns
    headGap = 12,        -- between two headings on a section's bar (Rôles, Depuis)
    colPad = 4,          -- inside a column, around its widest value
    rightPad = 4,
    rowGap = 2,          -- between two rows
    minNote = 30,        -- a note narrower than this goes (the tooltip has it)
    playerName = 140,    -- an available player's name and level, before the roles
    button = 24,         -- the footer's buttons
    rowButton = 22,      -- a row's buttons
    -- Backgrounds: { r, g, b, a }.
    shade = { 0, 0, 0, 0.30 },              -- under every populated row, over Blizzard's art
    stripe = { 1, 1, 1, 0.035 },            -- every other listing
    separator = { 0.79, 0.64, 0.29, 0.16 },
    selected = { 0.91, 0.69, 0.23, 0.12 },  -- an open application form's row
    pending = { 0.91, 0.69, 0.23, 0.10 },
    accent = { 0.91, 0.69, 0.23, 0.70 },
    invited = { 0.30, 0.80, 0.30, 0.10 },
    invitedAccent = { 0.40, 0.85, 0.40, 0.70 },
    mine = { 0.91, 0.69, 0.23, 0.11 },
    statusGold = { 1, 0.82, 0 },
    statusGreen = { 0.45, 0.90, 0.45 },
    muted = 0.55,                            -- a closed or hidden row's alpha
}
local S = GroupesPanel.STYLE

-- Heights of each kind of row. A listing with an application has its state
-- on a third line (appLine more).
GroupesPanel.H = { header = 24, sub = 24, listing = 46, appLine = 22, apply = 64, applyErr = 13, player = 28, playerNote = 42,
                   applicant = 44, mine = 88, notice = 30, result = 34, empty = 40, hidden = 24, filtered = 52, welcome = 220 }
-- An available player's row: line 1 (the class icon, the name and level, the
-- three role slots, what they look for, the age; Inviter in the age's place
-- under a leader's pointer), and the note on line 2 only when there is one
-- (H.playerNote, else H.player). Its columns: GroupesPanel.PlayerColumns.
GroupesPanel.PLAYER = { iconX = 8, icon = 18, x = 32, nameGap = 6, whatGap = 8, mid1 = -14, mid2 = -30, inviteW = 64 }
-- A section bar's title: its x (after the +/- when it folds) and the gap
-- before its count.
GroupesPanel.HEAD_X = { fold = 26, plain = 8, count = 6 }
-- The list's columns, from the row's right; their widths are measured from
-- their texts (MeasureColumns), these are the floors.
GroupesPanel.COLS = { age = { w = 36 }, need = { w = 60 }, min = { w = 28 }, size = { w = 32 } }
GroupesPanel.TEXT_X = S.thumb.x + S.thumb.w + 2 + S.textGap
-- A listing's two lines, each with its own constraints: the instance (top)
-- and the columns centred on it (mid); the leader, the level and the note,
-- and the age at its right end.
GroupesPanel.LINE1 = { top = -6, mid = -14 }
GroupesPanel.LINE2 = { top = -27, mid = -33 }
GroupesPanel.ARROW_ROOM = 10   -- a sorted column's arrow and its gap
GroupesPanel.LIST_TOP = 60      -- the band's height on the page
GroupesPanel.FOOTER_H = 34
GroupesPanel.FOOT_GAP = 8       -- between the list's last row and the footer
GroupesPanel.STATUS_H = 20
GroupesPanel.UPDATED_H = 12     -- "Mis à jour", under the list (#76)
GroupesPanel.WIDTH = 424       -- the rows', before the client has laid the list out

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
    -- The other name's language follows the client's, never the addon's (#149).
    local otherLang = GetLocale() == "frFR" and "en" or "fr"
    local other = data and data[otherLang] or nil
    if other == name then other = nil end
    local cat = plain(info.categoryID)
    local max, sug = plain(info.maxNumPlayers), plain(info.minLevelSuggestion)
    a = { id = id, name = name, full = type(full) == "string" and full or name, other = other, otherLang = otherLang,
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

-- The centred window of a source (its texture coordinates l, r, t, b; its
-- size sw x sh) with the thumbnail's aspect w / h, never stretched; zoom < 1
-- keeps a smaller part of it.
function GroupesPanel.Crop(l, r, t, b, sw, sh, w, h, zoom)
    local fu, fv = 1, 1
    local src, want = sw / sh, w / h
    if src > want then fu = want / src else fv = src / want end
    fu, fv = fu * (zoom or 1), fv * (zoom or 1)
    local cu, cv, du, dv = (l + r) / 2, (t + b) / 2, (r - l) * fu / 2, (b - t) * fv / 2
    return cu - du, cu + du, cv - dv, cv + dv
end

-- The thumbnail, never empty: the instance's loading screen, cropped to the
-- thumbnail's aspect; else an icon (GroupesData: the instance's zone or a
-- related instance, else its category's, else a generic one), square,
-- centred on the thumbnail's dark ground, never stretched. Every call sets
-- the size, file, coordinates and colour, so a pooled texture keeps nothing
-- of its last use. Returns "art" or "icon".
GroupesPanel.ICON_TRIM = 0.07           -- an icon's own border, cut
GroupesPanel.ICON_GROUND = { zoom = 0.75, shade = 0.30 }   -- the icon's copy behind it
function GroupesPanel.ArtFor(activity, kind)
    local a = GroupesPanel.Activity(activity)
    local D = PP.GroupesData or {}
    if a and a.art then return a.art, "art" end
    local data = a and D.ACTIVITIES and D.ACTIVITIES[a.id]
    if data and data.icon then return data.icon, "icon" end
    local icons = D.ICONS or {}
    if a then return icons[a.category] or icons[GroupesPanel.KIND_CATEGORY[a.kind]] or D.GENERIC, "icon" end
    if (not activity or activity == 0) and (kind == "a" or kind == nil) and D.OTHER then return D.OTHER, "icon" end
    return icons[GroupesPanel.KIND_CATEGORY[kind or "a"]] or D.GENERIC, "icon"
end
function GroupesPanel.SetArt(tex, activity, kind, w, h)
    w, h = w or S.thumb.w, h or S.thumb.h
    local file, how = GroupesPanel.ArtFor(activity, kind)
    local ground = tex.ground
    tex:SetVertexColor(1, 1, 1)
    tex:SetAlpha(1)
    if how == "art" then
        tex:SetSize(w, h)
        tex:SetTexture(file)
        tex:SetTexCoord(GroupesPanel.Crop(0, 1, 0, 1, GroupesPanel.LOADING_ASPECT, 1, w, h, S.thumb.zoom))
        if ground then
            ground:SetVertexColor(1, 1, 1)
            ground:SetColorTexture(unpack(GroupesPanel.GROUND))
        end
    else
        local t = GroupesPanel.ICON_TRIM
        tex:SetSize(h, h)
        tex:SetTexture(file)
        tex:SetTexCoord(t, 1 - t, t, 1 - t)
        -- Behind it, the same icon cropped to the frame's aspect and
        -- darkened: its own colours, no empty margins, nothing stretched.
        if ground then
            ground:SetTexture(file)
            ground:SetTexCoord(GroupesPanel.Crop(t, 1 - t, t, 1 - t, 1, 1, w, h, GroupesPanel.ICON_GROUND.zoom))
            ground:SetVertexColor(GroupesPanel.ICON_GROUND.shade, GroupesPanel.ICON_GROUND.shade, GroupesPanel.ICON_GROUND.shade)
        end
    end
    tex:Show()
    return how
end

-- A client file's id, or nil when the client lacks it.
local function fileId(path)
    local get = rawget(_G, "GetFileIDFromPath")
    if type(get) ~= "function" then return nil end
    local ok, id = pcall(get, path)
    if ok and type(id) == "number" and id > 0 then return id end
end
GroupesPanel.FileId = fileId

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
    local className = row and type(row.class) == "string" and row.class ~= "" and row.class or nil
    return { name = PP.Annuaire.Name(c, online), plain = c.name, level = row and row.level, classToken = row and row.classToken,
             className = className, main = guid and src.mainName(guid) or nil, row = row }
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

-- "Mis à jour il y a {n} min" from the model's updatedAt (#76), or nil
-- before the board has heard or asked anything.
function GroupesPanel.UpdatedText(at, t)
    if type(at) ~= "number" then return nil end
    local d = math.max(0, (t or GetTime()) - at)
    if d < 60 then return L("GROUPS_UPDATED_NOW") end
    return L("GROUPS_UPDATED", math.floor(d / 60))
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
-- The minimum level's cell: "40+" in white, or a subdued dash when there is
-- none (a blank read as missing).
GroupesPanel.NO_VALUE = "—"
function GroupesPanel.SetMin(fs, minLevel)
    if (minLevel or 0) > 0 then
        fs:SetText(L("GROUPS_LVL_SHORT", minLevel))
        fs:SetTextColor(1, 1, 1)
    else
        fs:SetText(GroupesPanel.NO_VALUE)
        fs:SetTextColor(unpack(GroupesPanel.STYLE.font.sep[3]))
    end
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
-- The saved view as it is, nothing created: what the count reads for every
-- player, the page shown or not (only what the player set is saved).
local function peek()
    local db = ParsePartoutDB
    local s = type(db) == "table" and rawget(db, "groups")
    return type(s) == "table" and s or nil
end

GroupesPanel.ACT_FILTERS = { "all", "d", "r", "a" }
function GroupesPanel.ActFilter()
    local s = peek()
    local v = s and s.act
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
    local saved_ = peek()
    local s = guid and saved_ and type(saved_.toggles) == "table" and saved_.toggles[guid]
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

-- What the count (GroupesLive) takes as a new listing: one the board lists
-- as joinable (Groupes compatibles, with the role toggles) under the
-- Activité filter, whether or not the box is ticked.
function GroupesPanel.CountFilter(src, m)
    local me = GroupesPanel.MeFor(src, m)
    local act = GroupesPanel.ActFilter()
    return function(l) return kindPasses(l.kind, act) and (Groupes.Eligible(l, me)) == true end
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

    -- Groupes en recrutement (browsing) or Autres groupes (leading, folded by
    -- default). A group one applied to (or whose answer is still to be seen)
    -- passes every filter.
    local listings, hidden, actHidden, why, others = {}, 0, 0, {}, 0
    for _, l in ipairs(m.listings) do
        local mineApp = openApp(l.app) or (l.app and (l.app.state == "failed" or l.app.result))
        if l.guid ~= me.guid and (not l.hidden or mineApp) then
            others = others + 1
            local ok, reason = Groupes.Eligible(l, me)
            l.eligible, l.why = ok, not ok and reason or nil
            -- The listing a click opened (the count, [Voir]) passes every
            -- filter for the visit, as one applied to does.
            if mineApp or (view.pin ~= nil and view.pin == keyOf(l)) then
                listings[#listings + 1] = l
            elseif not kindPasses(l.kind, act) then
                actHidden = actHidden + 1
            elseif compat and not ok and not leading and not view.showAll then
                hidden = hidden + 1
                local w = WHY[reason]
                if w and not why[w] then why[w] = true; why[#why + 1] = w end
            else
                listings[#listings + 1] = l
            end
        end
    end
    sortListings(listings, GroupesPanel.Sort())
    -- An ended application's answer sits on its listing's row while the
    -- listing shows; else on a line of its own.
    local onRow = {}
    for _, l in ipairs(listings) do onRow[l.key] = l.app ~= nil end
    local results = {}
    for _, app in ipairs(m.apps) do if app.result and not onRow[app.key] then results[#results + 1] = app end end
    table.sort(results, function(a, b) return tostring(a.key) < tostring(b.key) end)

    -- Joueurs disponibles: the others' availabilities, then one's own in gold.
    local flags, anyFlag = {}, false
    for _, f in ipairs(m.flags) do
        anyFlag = anyFlag or not f.hidden
        if not f.hidden and (f.kind == "a" or kindPasses(f.kind, act)) then flags[#flags + 1] = f end
    end
    table.sort(flags, function(a, b)
        if (a.start or 0) ~= (b.start or 0) then return (a.start or 0) > (b.start or 0) end
        return flagKey(a) < flagKey(b)
    end)
    local mf = m.myFlag and not m.myFlag.ended and m.myFlag or nil
    local counts = { groups = #listings, players = #flags + (mf and 1 or 0) }

    -- Nobody recruiting, nobody available, nothing of one's own: the empty
    -- board's welcome instead of two empty sections.
    if not showCard and others == 0 and not anyFlag and not mf and #results == 0 then
        add({ kind = "welcome", key = "W:board" })
        for _, el in ipairs(els) do el.h = el.h or H[el.kind] end
        counts.empty = true
        return els, me, counts
    end

    local function groupsSection()
        local secKey = leading and "others" or "groups"
        if view.target and view.target.what ~= "applicant" then view.folded[secKey] = false end   -- revealed
        local folded = view.folded[secKey]
        if folded == nil then folded = leading or (mine and mine.ended == "f" and showCard) or false end
        -- The columns' headings only over rows to head.
        add({ kind = "header", key = "H:" .. secKey, section = secKey, title = L(leading and "GROUPS_SEC_OTHERS" or "GROUPS_SEC_GROUPS"),
              count = #listings, cols = not folded and #listings > 0, foldable = true, folded = folded })
        if folded then return end
        for _, r in ipairs(results) do add({ kind = "result", key = "R:" .. tostring(r.key), app = r }) end
        for i, l in ipairs(listings) do
            local k = keyOf(l)
            local withApp = l.app ~= nil and (openApp(l.app) or l.app.state == "failed" or l.app.result == true)
            add({ kind = "listing", key = k, l = l, leading = leading, alt = i % 2 == 0, withApp = withApp,
                  h = H.listing + (withApp and H.appLine or 0) })
            if view.open == k and not openApp(l.app) then
                add({ kind = "apply", key = k .. ":a", l = l, h = H.apply + GroupesPanel.ApplyErrorHeight() })
            end
        end
        if #listings == 0 and hidden > 0 and actHidden == 0 and #why == 1 and why[1] == "group" then
            -- Only Groupes compatibles, only for being in a group: said
            -- plainly, with the way to look anyway (applying stays refused).
            add({ kind = "filtered", key = "X:groups", count = hidden, grouped = true })
        elseif #listings == 0 and (hidden > 0 or actHidden > 0) then
            local words = {}
            for _, w in ipairs(why) do words[#words + 1] = L("GROUPS_WHY_" .. w) end
            add({ kind = "filtered", key = "X:groups", count = hidden + actHidden,
                  reasons = #words > 0 and table.concat(words, ", ") or nil })
        elseif #listings == 0 and not leading then
            add({ kind = "empty", key = "E:groups", text = L("GROUPS_EMPTY"), hint = L("GROUPS_EMPTY_HINT") })
        elseif hidden > 0 then
            local words = {}
            for _, w in ipairs(why) do words[#words + 1] = L("GROUPS_WHY_" .. w) end
            add({ kind = "hidden", key = "X:groups", count = hidden,
                  text = L(hidden == 1 and "GROUPS_HIDDEN1" or "GROUPS_HIDDENN", hidden, table.concat(words, ", ")) })
        end
    end
    local function playersSection()
        local pfolded = view.folded.players
        if pfolded == nil then pfolded = (mine and mine.ended == "f" and showCard) or false end
        add({ kind = "header", key = "H:players", section = "players", title = L("GROUPS_SEC_PLAYERS"),
              count = counts.players, foldable = true, folded = pfolded, pcols = not pfolded and counts.players > 0 })
        if pfolded then return end
        -- A note makes the row two lines high; none, one.
        local function playerH(f) return (f.note or "") ~= "" and H.playerNote or H.player end
        if mf then add({ kind = "player", key = "F:me", f = mf, me = true, h = playerH(mf) }) end
        for _, f in ipairs(flags) do add({ kind = "player", key = flagKey(f), f = f, leading = leading, h = playerH(f) }) end
        if #flags == 0 and not mf then add({ kind = "empty", key = "E:players", text = L("GROUPS_EMPTY_PLAYERS") }) end
    end
    -- Browsing: the groups, then the players. Leading: the players first, the
    -- other groups last and folded (V3).
    if leading then playersSection(); groupsSection() else groupsSection(); playersSection() end

    for _, el in ipairs(els) do el.h = el.h or H[el.kind] end
    return els, me, counts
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

-- A font string in one of STYLE's fonts: its object, then its height (the
-- object's own face and outline kept) and its colour.
local function setStyle(fs, key, size)
    local spec = S.font[key]
    fs:SetFontObject(spec[1])
    local h = size or spec[2]
    if h then
        local file, _, flags = fs:GetFont()
        if file then fs:SetFont(file, h, flags or "") end
    end
    if spec[3] then fs:SetTextColor(unpack(spec[3])) end
end
GroupesPanel.SetStyle = setStyle
local function styled(parent, key, justify)
    local fs = font(parent, S.font[key][1], justify)
    setStyle(fs, key)
    return fs
end
GroupesPanel.Styled = styled
local function width(fs) return fs:GetUnboundedStringWidth() or 0 end

local function tex(parent, layer, sub)
    return parent:CreateTexture(nil, layer or "ARTWORK", nil, sub)
end

-- A native red button.
function GroupesPanel.Button(parent, w, h, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h or S.rowButton)
    b:SetScript("OnClick", onClick)
    return b
end
local button = GroupesPanel.Button
-- A secondary action (Retirer on a row): the native dark silver button the
-- group finder's own Delist uses, gold text going white under the pointer,
-- its own highlight; the red one when the client lacks the template.
GroupesPanel.SECONDARY = "UIMenuButtonStretchTemplate"
function GroupesPanel.SecondaryButton(parent, w, h, onClick)
    local template = PP.Annuaire.Template(GroupesPanel.SECONDARY, "UIPanelButtonTemplate")
    local b = CreateFrame("Button", nil, parent, template)
    b:SetSize(w, h or S.rowButton)
    local gold, white, grey = rawget(_G, "GameFontNormal"), rawget(_G, "GameFontHighlight"), rawget(_G, "GameFontDisable")
    if template == GroupesPanel.SECONDARY and gold and white and grey then
        b:SetNormalFontObject(gold)
        b:SetHighlightFontObject(white)
        b:SetDisabledFontObject(grey)
    end
    b.secondary = template == GroupesPanel.SECONDARY
    b:SetScript("OnClick", onClick)
    return b
end

-- A gold text link with the rows' native highlight (textOnly: none, the
-- text lighting up instead, as the counters do).
local function link(parent, onClick, textOnly)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(18)
    b.text = styled(b, "link", "LEFT")
    b.text:SetPoint("LEFT", b, "LEFT", 0, 0)
    if not textOnly then
        local hl = tex(b, "HIGHLIGHT")
        hl:SetAllPoints(b)
        hl:SetTexture(PP.Annuaire.ART.highlight)
        hl:SetBlendMode("ADD")
        hl:SetAlpha(0.5)
    end
    b:SetScript("OnClick", onClick)
    return b
end
local function linkText(b, text)
    b.text:SetText(text)
    b:SetWidth(width(b.text) + 4)
end
GroupesPanel.Link, GroupesPanel.LinkText = link, linkText

-- An edit box's placeholder: shown while it is empty.
function GroupesPanel.Placeholder(box, key)
    local ph = styled(box, "hint", "LEFT")
    ph:SetPoint("LEFT", box, "LEFT", 1, 0)
    ph:SetPoint("RIGHT", box, "RIGHT", -6, 0)
    box.placeholder, box.placeholderKey = ph, key
end
function GroupesPanel.UpdatePlaceholder(box)
    local ph = box.placeholder
    if not ph then return end
    ph:SetText(L(box.placeholderKey))
    ph:SetShown((box:GetText() or "") == "")
end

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
        icon:SetSize(S.role, S.role)
        local count = styled(row, "count", "LEFT")
        row[prefix][i] = { icon = icon, count = count }
    end
end
-- Role icons with their counts in three fixed slots from x on (tank, healer,
-- damage; each as wide as an icon and a two-digit count), centred on y below
-- the anchor's top: the "need" chips. A role not needed leaves its slot
-- empty, so each role reads down one column from row to row.
local function drawNeed(chips, need, x, y, anchor)
    local slot = GroupesPanel.COLS.need.slot or (S.role + 1 + 14 + S.pairGap)
    for i, r in ipairs(GroupesPanel.ROLES) do
        local c, n = chips[i], need and need[r] or 0
        if c and n > 0 then
            GroupesPanel.SetRole(c.icon, r)
            c.icon:ClearAllPoints()
            c.icon:SetPoint("LEFT", anchor, "TOPLEFT", x + (i - 1) * slot, y)
            c.count:ClearAllPoints()
            c.count:SetPoint("LEFT", c.icon, "RIGHT", 1, 0)
            c.count:SetText(tostring(n))
            c.icon:Show(); c.count:Show()
        elseif c then
            c.icon:Hide(); c.count:Hide()
        end
    end
end
-- An available player's roles in the same three fixed slots (tank, healer,
-- damage) from x, centred on y below the anchor's top, the recruiting rows'
-- icons without counts: a role not offered leaves its slot empty, so a
-- mage's damage is always third and a priest's healing second.
GroupesPanel.ROLE_SLOT = S.role + S.pairGap
GroupesPanel.ROLE_TRIO = 3 * S.role + 2 * S.pairGap
local function drawRoleSlots(icons, roles, x, y, anchor)
    for i, r in ipairs(GroupesPanel.ROLES) do
        local c = icons[i]
        if roles and roles:find(r, 1, true) then
            GroupesPanel.SetRole(c.icon, r)
            c.icon:ClearAllPoints()
            c.icon:SetPoint("LEFT", anchor, "TOPLEFT", x + (i - 1) * GroupesPanel.ROLE_SLOT, y)
            c.icon:Show()
        else
            c.icon:Hide()
        end
        c.count:Hide()
    end
end

-- An available player's columns, for a row `w` wide: the name and its level
-- from `name` (nameW), the role slots at `roles`, what they look for at
-- `what` (whatW, up to the age, or up to Inviter for a leader), the age
-- right-aligned at `right`; the note under the name, to the right end. The
-- roles' x is measured (MeasureColumns): after the name's column, or later
-- when the section's title would reach the Rôles heading above them.
function GroupesPanel.PlayerColumns(w, invite)
    local P, C = GroupesPanel.PLAYER, GroupesPanel.COLS
    local right = (w or GroupesPanel.WIDTH) - S.rightPad
    local roles = P.rolesX or (P.x + S.playerName + P.nameGap)
    local what = roles + GroupesPanel.ROLE_TRIO + P.whatGap
    local age = right - C.age.w
    local stop = (invite and (right - P.inviteW) or age) - S.colGap
    return { name = P.x, nameW = roles - P.nameGap - P.x, roles = roles, what = what, whatW = math.max(1, stop - what),
             age = age, right = right, noteW = right - P.x }
end

-- The columns' x, from the row's left, for a row `w` wide. Taille, Min. and
-- Rôles are on the first line, the instance's: textW is the instance's room,
-- up to Taille. Depuis is on the second line, at its right end under Rôles:
-- lineW is that line's room (the leader, the level, the note), up to it.
function GroupesPanel.Columns(w)
    local C = GroupesPanel.COLS
    local right = (w or GroupesPanel.WIDTH) - S.rightPad
    local age = right - C.age.w
    local need = right - C.need.w
    local min = need - S.colGap - C.min.w
    local size = min - S.colGap - C.size.w
    return { age = age, need = need, min = min, size = size, right = right,
             textW = size - S.colGap - GroupesPanel.TEXT_X,
             lineW = age - S.colGap - GroupesPanel.TEXT_X }
end

-- Each column as wide as its label (with the sort arrow's room) and its
-- widest value, measured in their own fonts: 38/40 for a raid, 60+, three
-- roles with two-digit counts, the longest age. Once per language.
GroupesPanel.SORTABLE = { size = "size", min = "lvl", age = "age" }
GroupesPanel.COL_FLOOR = { age = 36, need = 60, min = 28, size = 32 }
local measuredFor
function GroupesPanel.MeasureColumns(fs, force)
    local lang = PP.Locale.Current()
    if measuredFor == lang and not force then return end
    local function w(key, text) setStyle(fs, key); fs:SetText(text); return width(fs) end
    local function head(k) return w("col", L("GROUPS_COL_" .. k)) + (GroupesPanel.SORTABLE[k] and GroupesPanel.ARROW_ROOM or 0) end
    local C, F, pad = GroupesPanel.COLS, GroupesPanel.COL_FLOOR, S.colPad
    local pair = S.role + 1 + w("count", "10")
    C.size.w = math.max(F.size, head("size"), w("number", "38/40") + pad)
    C.min.w = math.max(F.min, head("min"), w("number", "60+") + pad)
    C.age.w = math.max(F.age, head("age"), w("age", L("GROUPS_NOW")) + pad, w("age", L("GROUPS_MIN", 59)) + pad)
    -- Three fixed role slots; Rôles' label and Depuis' share the header
    -- over them (the age is on the second line), a heading's gap apart.
    C.need.slot = pair + S.pairGap
    C.need.trio = 3 * pair + 2 * S.pairGap
    C.need.w = math.max(F.need, head("need") + S.headGap + head("age"), C.need.trio)
    -- Joueurs disponibles: its Rôles heading centred over the role slots,
    -- clear of the title and a two-digit count; the slots move right only
    -- when the title needs it (never a name's column narrower).
    local P, X = GroupesPanel.PLAYER, GroupesPanel.HEAD_X
    local titleEnd = X.fold + w("section", L("GROUPS_SEC_PLAYERS")) + X.count + w("section", "(99)")
    local rolesHead = w("col", L("GROUPS_PCOL_roles"))
    P.rolesX = math.max(P.x + S.playerName + P.nameGap,
                        math.ceil(titleEnd + S.headGap + rolesHead / 2 - GroupesPanel.ROLE_TRIO / 2))
    fs:SetText("")
    measuredFor = lang
end
GroupesPanel._forgetMeasure = function() measuredFor = nil; GroupesPanel.PLAYER.rolesX = nil end

-- The instance's name in its font, a step smaller while too long, then cut.
function GroupesPanel.FitName(fs, text, w)
    fs:SetText(text)
    for _, size in ipairs(S.instanceSizes) do
        setStyle(fs, "instance", size)
        if width(fs) <= w then break end
    end
    fs:SetWidth(math.max(1, w))
end

-- A guildmate's line, `w` wide from x: the name (class colour), "·", the
-- level, "·", the note. Each font string has its own anchor and width. The
-- name takes its own width (never a measured one: the client's rendering can
-- run a pixel wider) and is cut only when the line can't hold it with its
-- level; the note takes what is left, cut by the client with an ellipsis,
-- and goes under minNote (the tooltip has it). Returns the note's width.
function GroupesPanel.FitPerson(row, name, level, note, x, y, w)
    local gap = S.sepGap
    row.leader:SetText(name)
    row.leader:ClearAllPoints()
    row.leader:SetPoint("TOPLEFT", row, "TOPLEFT", x, y)
    row.level:SetText(level and tostring(level) or "")
    local sepW = width(row.dot1) + 2 * gap
    local lw = level and (sepW + width(row.level)) or 0
    local nw = width(row.leader)
    if nw + lw > w then
        nw = math.max(1, w - lw)
        row.leader:SetWidth(nw)
    else
        row.leader:SetWidth(0)
    end
    row.dot1:SetShown(level ~= nil)
    row.level:SetShown(level ~= nil)
    local last = row.leader
    if level then
        row.dot1:ClearAllPoints()
        row.dot1:SetPoint("LEFT", row.leader, "RIGHT", gap, 0)
        row.level:ClearAllPoints()
        row.level:SetPoint("LEFT", row.dot1, "RIGHT", gap, 0)
        last = row.level
    end
    row.note:SetText(note or "")
    local rest = math.floor(w - nw - lw - sepW)
    local showNote = note ~= nil and note ~= "" and rest >= S.minNote
    row.dot:SetShown(showNote)
    row.note:SetShown(showNote)
    if not showNote then return 0 end
    row.dot:ClearAllPoints()
    row.dot:SetPoint("LEFT", last, "RIGHT", gap, 0)
    row.note:ClearAllPoints()
    row.note:SetPoint("LEFT", row.dot, "RIGHT", gap, 0)
    row.note:SetWidth(rest)
    return rest
end

local BUILD = {}

-- A section header: the Annuaire's collapsible-header bar, with the columns
-- (sortable ones underlined on hover) on Groupes en recrutement.
function BUILD.header(row)
    local A = PP.Annuaire.ART
    local h = GroupesPanel.H.header - 2
    row.hLeft = tex(row, "BORDER"); row.hLeft:SetTexture(A.header); row.hLeft:SetTexCoord(unpack(A.left))
    row.hLeft:SetSize(76, h); row.hLeft:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.hRight = tex(row, "BORDER"); row.hRight:SetTexture(A.header); row.hRight:SetTexCoord(unpack(A.right))
    row.hRight:SetSize(76, h); row.hRight:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    row.hMiddle = tex(row, "BACKGROUND"); row.hMiddle:SetTexture(A.header); row.hMiddle:SetTexCoord(unpack(A.middle))
    row.hMiddle:SetHeight(h)
    row.hMiddle:SetPoint("LEFT", row.hLeft, "RIGHT", -20, 0); row.hMiddle:SetPoint("RIGHT", row.hRight, "LEFT", 20, 0)
    row.toggle = tex(row); row.toggle:SetSize(14, 14); row.toggle:SetPoint("LEFT", row, "LEFT", 7, 0)
    row.title = styled(row, "section", "LEFT")
    row.count = styled(row, "section", "LEFT")
    row.count:SetTextColor(0.78, 0.73, 0.54)
    row.cols = {}
    for _, k in ipairs({ "size", "min", "need", "age" }) do
        local b = CreateFrame("Button", nil, row)
        b:SetHeight(h)
        b.text = styled(b, "col", "CENTER")
        b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
        b.arrow = tex(b, "OVERLAY"); b.arrow:SetSize(8, 6)
        b.key = k
        local sortKey = GroupesPanel.SORTABLE[k]
        if sortKey then
            b:SetScript("OnClick", function() GroupesPanel.SortBy(sortKey) end)
            b:SetScript("OnEnter", function(self) tipLines(self, { { L("GROUPS_SORT_TIP") } }) end)
            b:SetScript("OnLeave", hideTip)
        end
        row.cols[k] = b
    end
    -- Joueurs disponibles' headings: plain labels (no sort).
    row.pcols = {}
    for k, justify in pairs({ roles = "CENTER", what = "LEFT", age = "RIGHT" }) do
        row.pcols[k] = styled(row, "col", justify)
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
    row.title = styled(row, "sub", "LEFT")
    row.title:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 4, 4)
    row.count = styled(row, "sub", "LEFT")
    row.count:SetTextColor(0.78, 0.73, 0.54)
    row.count:SetPoint("LEFT", row.title, "RIGHT", 6, 0)
    row.right = styled(row, "hint", "RIGHT")
    row.right:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -S.rightPad, 4)
    row.line = tex(row, "BORDER")
    row.line:SetColorTexture(0.79, 0.64, 0.29, 0.35)
    row.line:SetHeight(1)
    row.line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2, 0); row.line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, 0)
end

-- A populated row's backing: a shade over Blizzard's art, its state's colour,
-- a hairline under it, an accent on its left edge, the native highlight.
local function backing(row)
    row.shade = tex(row, "BACKGROUND")
    row.shade:SetAllPoints(row)
    row.shade:SetColorTexture(unpack(S.shade))
    row.bg = tex(row, "BACKGROUND", 1)
    row.bg:SetAllPoints(row)
    row.bg:SetColorTexture(0, 0, 0, 0)
    row.sep = tex(row, "BORDER")
    row.sep:SetColorTexture(unpack(S.separator))
    row.sep:SetHeight(1)
    row.sep:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 4, 0)
    row.sep:SetPoint("TOPRIGHT", row, "BOTTOMRIGHT", -4, 0)
    row.accent = tex(row, "BORDER")
    row.accent:SetWidth(2)
    row.accent:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.accent:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.accent:Hide()
    local hl = tex(row, "HIGHLIGHT")
    hl:SetAllPoints(row)
    hl:SetTexture(PP.Annuaire.ART.highlight)
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.35)
end
local function paint(row, color, accent)
    if color then row.bg:SetColorTexture(unpack(color)) else row.bg:SetColorTexture(0, 0, 0, 0) end
    row.accent:SetShown(accent ~= nil)
    if accent then row.accent:SetColorTexture(unpack(accent)) end
end
GroupesPanel.Paint = paint

-- A thumbnail with its one-pixel bronze border: the same in the list, the
-- card, the publish form and its preview.
local function thumb(parent, w, h)
    w, h = w or S.thumb.w, h or S.thumb.h
    local border = tex(parent, "BORDER")
    border:SetColorTexture(unpack(GroupesPanel.BORDER))
    border:SetSize(w + 2, h + 2)
    -- The ground a square icon sits on, never the border's bronze.
    local ground = tex(parent, "BORDER", 1)
    ground:SetColorTexture(unpack(GroupesPanel.GROUND))
    ground:SetSize(w, h)
    ground:SetPoint("CENTER", border, "CENTER", 0, 0)
    local art = tex(parent, "ARTWORK")
    art:SetSize(w, h)
    art:SetPoint("CENTER", border, "CENTER", 0, 0)
    art.ground = ground
    if PixelUtil and PixelUtil.SetSize then PixelUtil.SetSize(border, w + 2, h + 2) end
    return border, art
end
GroupesPanel.Thumb = thumb

-- A guildmate's line's font strings: the name, "·", the level, "·", the note.
local function personLine(row)
    row.leader = styled(row, "who", "LEFT")
    row.dot1 = styled(row, "sep", "LEFT")
    row.dot1:SetText("·")
    row.level = styled(row, "level", "LEFT")
    row.dot = styled(row, "sep", "LEFT")
    row.dot:SetText("·")
    row.note = styled(row, "note", "LEFT")
end

function BUILD.listing(row)
    backing(row)
    row.thumbBorder, row.thumb = thumb(row)
    row.thumbBorder:SetPoint("TOPLEFT", row, "TOPLEFT", S.thumb.x - 1, -(S.thumb.top - 1))
    row.name = styled(row, "instance", "LEFT")
    personLine(row)
    row.size = styled(row, "number", "CENTER")
    row.min = styled(row, "number", "CENTER")
    row.age = styled(row, "age", "RIGHT")
    needIcons(row, "chips", 3)
    -- The application's line, under the leader's: its icon, its state,
    -- Retirer (or OK once it ended).
    row.stIcon = tex(row, "ARTWORK")
    row.stIcon:SetSize(14, 14)
    row.stIcon:SetPoint("LEFT", row, "TOPLEFT", GroupesPanel.TEXT_X, -(GroupesPanel.H.listing + GroupesPanel.H.appLine / 2 - 3))
    row.withdraw = GroupesPanel.SecondaryButton(row, 96, S.rowButton, function(self) GroupesPanel.Withdraw(self:GetParent().el) end)
    row.withdraw:SetPoint("RIGHT", row, "TOPRIGHT", -S.rightPad, -(GroupesPanel.H.listing + GroupesPanel.H.appLine / 2 - 3))
    row.st = styled(row, "status", "LEFT")
    row.st:SetPoint("LEFT", row.stIcon, "RIGHT", 4, 0)
    row.st:SetPoint("RIGHT", row.withdraw, "LEFT", -8, 0)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, b) GroupesPanel.ClickListing(self, b) end)
    row:SetScript("OnEnter", function(self) GroupesPanel.ListingTip(self) end)
    row:SetScript("OnLeave", hideTip)
end

-- The inline application form: the role (only needed roles the class can
-- take; a single one is shown, not offered), a note (40 letters), Annuler,
-- Postuler.
function BUILD.apply(row)
    row.bg = tex(row, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bg:SetColorTexture(unpack(S.selected))
    row.as = styled(row, "status", "LEFT")
    row.as:SetPoint("TOPLEFT", row, "TOPLEFT", GroupesPanel.TEXT_X, -8)
    row.radios = {}
    for i, r in ipairs(GroupesPanel.ROLES) do
        local cb = CreateFrame("CheckButton", nil, row, "UIRadioButtonTemplate")
        cb:SetSize(16, 16)
        cb.role = r
        cb.icon = tex(cb); cb.icon:SetSize(S.role, S.role); cb.icon:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        cb.word = styled(cb, "text", "LEFT"); cb.word:SetPoint("LEFT", cb.icon, "RIGHT", 3, 0)
        cb:SetScript("OnClick", function(self)
            view.applyRole = self.role
            GroupesPanel.Redraw()
        end)
        row.radios[i] = cb
    end
    -- The one role a class can take here: shown as chosen, nothing to tick.
    row.only = tex(row); row.only:SetSize(S.role, S.role)
    row.onlyWord = styled(row, "text", "LEFT"); row.onlyWord:SetPoint("LEFT", row.only, "RIGHT", 3, 0)
    row.go = button(row, 96, S.rowButton, function(self) GroupesPanel.Apply(self:GetParent().el) end)
    row.go:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -S.rightPad, 6)
    row.cancel = button(row, 80, S.rowButton, function()
        view.open, view.applyNote, view.applyError = nil, "", nil
        GroupesPanel.Redraw(true)
    end)
    row.cancel:SetPoint("RIGHT", row.go, "LEFT", -4, 0)
    row.note = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    row.note:SetHeight(22)
    row.note:SetAutoFocus(false)
    row.note:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", GroupesPanel.TEXT_X + 6, 7)
    row.note:SetPoint("RIGHT", row.cancel, "LEFT", -48, 0)
    row.note:SetScript("OnTextChanged", function(self, user)
        if user then view.applyNote = self:GetText() end
        local n = PP.GroupesForm.Letters(self:GetText())
        self:GetParent().count:SetText(n .. "/" .. Groupes.NOTE_APPLY)
        GroupesPanel.UpdatePlaceholder(self)
    end)
    row.note:SetScript("OnEnterPressed", function(self) GroupesPanel.Apply(self:GetParent().el) end)
    row.note:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    PP.GroupesForm.LimitLetters(row.note, Groupes.NOTE_APPLY)
    GroupesPanel.Placeholder(row.note, "GROUPS_NOTE_PH_APPLY")
    row.count = styled(row, "hint", "RIGHT")
    row.count:SetPoint("RIGHT", row.cancel, "LEFT", -6, 0)
    -- A refusal has its own line under the roles (the row grows for it), the
    -- row's width, two lines at most: hung from the corner, a long one ran
    -- across the roles (seen in game, 2026-12-04).
    row.error = font(row, "GameFontRedSmall", "LEFT")
    row.error:SetWordWrap(true)
    row.error:SetMaxLines(2)
end

-- The room the apply row's refusal takes: none, or one or two lines, from its
-- text's width against the row's.
function GroupesPanel.ApplyErrorHeight()
    if not view.applyError or view.applyError == "" then return 0 end
    local lines = 1
    if panel and panel.errMeasure then
        panel.errMeasure:SetText(view.applyError)
        local room = (panel.scroll:GetWidth() or 0) - GroupesPanel.TEXT_X - S.rightPad
        if width(panel.errMeasure) > room then lines = 2 end
    end
    return 4 + lines * GroupesPanel.H.applyErr
end

function BUILD.player(row)
    local P = GroupesPanel.PLAYER
    backing(row)
    row.icon = tex(row); row.icon:SetTexture(PP.Annuaire.ART.classes); row.icon:SetSize(P.icon, P.icon)
    row.icon:SetPoint("LEFT", row, "TOPLEFT", P.iconX, P.mid1)
    row.name = styled(row, "who", "LEFT")
    row.name:SetPoint("LEFT", row, "TOPLEFT", P.x, P.mid1)
    row.level = styled(row, "level", "LEFT")
    row.level:SetPoint("LEFT", row.name, "RIGHT", 4, 0)
    needIcons(row, "roles", 3)
    row.what = styled(row, "text", "LEFT")
    row.note = styled(row, "note", "LEFT")
    row.note:SetPoint("LEFT", row, "TOPLEFT", P.x, P.mid2)
    row.age = styled(row, "age", "RIGHT")
    -- Inviter: a leader's, under the pointer only, in the age's place.
    row.invite = button(row, P.inviteW, S.rowButton, function(self) GroupesPanel.InviteFlag(self:GetParent().el) end)
    row.invite:SetMotionScriptsWhileDisabled(true)
    row.invite:SetScript("OnEnter", function(self) GroupesPanel.PlayerTip(self:GetParent()) end)
    row.invite:SetScript("OnLeave", function(self) hideTip(); GroupesPanel.PlayerHover(self:GetParent()) end)
    row.invite:Hide()
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, b) GroupesPanel.ClickPlayer(self, b) end)
    row:SetScript("OnEnter", function(self) GroupesPanel.PlayerHover(self, true); GroupesPanel.PlayerTip(self) end)
    row:SetScript("OnLeave", function(self) hideTip(); GroupesPanel.PlayerHover(self) end)
end

function BUILD.applicant(row)
    backing(row)
    row.icon = tex(row); row.icon:SetTexture(PP.Annuaire.ART.classes); row.icon:SetSize(18, 18)
    row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -5)
    row.name = styled(row, "who", "LEFT")
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 32, -8)
    row.level = styled(row, "level", "LEFT")
    row.level:SetPoint("LEFT", row.name, "RIGHT", 5, 0)
    row.roleIcon = tex(row); row.roleIcon:SetSize(S.role, S.role)
    row.roleIcon:SetPoint("LEFT", row.level, "RIGHT", 8, 0)
    -- A role still missing: a soft gold mark behind its icon.
    row.ring = tex(row, "BORDER")
    row.ring:SetColorTexture(1, 0.82, 0, 0.35)
    row.ring:SetPoint("TOPLEFT", row.roleIcon, "TOPLEFT", -2, 2); row.ring:SetPoint("BOTTOMRIGHT", row.roleIcon, "BOTTOMRIGHT", 2, -2)
    row.role = styled(row, "status", "LEFT")
    row.role:SetPoint("LEFT", row.roleIcon, "RIGHT", 4, 0)
    row.filled = styled(row, "hint", "LEFT")
    row.filled:SetPoint("LEFT", row.role, "RIGHT", 5, 0)
    row.decline = button(row, 70, S.rowButton, function(self) GroupesPanel.Decline(self:GetParent().el) end)
    row.decline:SetPoint("RIGHT", row, "RIGHT", -S.rightPad, 0)
    row.invite = button(row, 70, S.rowButton, function(self) GroupesPanel.Invite(self:GetParent().el) end)
    row.invite:SetPoint("RIGHT", row.decline, "LEFT", -4, 0)
    row.state = styled(row, "text", "RIGHT")
    row.state:SetPoint("RIGHT", row.invite, "LEFT", -8, 0)
    row.note = styled(row, "note", "LEFT")
    row.note:SetPoint("TOPLEFT", row, "TOPLEFT", 32, -27)
    row.note:SetPoint("RIGHT", row.invite, "LEFT", -8, 0)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, b) GroupesPanel.ClickApplicant(self, b) end)
    row:SetScript("OnEnter", function(self) GroupesPanel.ApplicantTip(self) end)
    row:SetScript("OnLeave", hideTip)
end

-- Mon groupe: the listing as the others see it, a hairline, then its time
-- left and its actions on one line.
GroupesPanel.MINE_TOP = 52       -- the card's listing part, above the hairline
GroupesPanel.MINE_LINE1 = -16    -- its first line's middle (the instance at -8)
function BUILD.mine(row)
    row.bg = tex(row, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bg:SetColorTexture(unpack(S.mine))
    row.edge = tex(row, "BORDER")
    row.edge:SetColorTexture(unpack(S.accent))
    row.edge:SetWidth(2)
    row.edge:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0); row.edge:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.thumbBorder, row.thumb = thumb(row)
    row.thumbBorder:SetPoint("TOPLEFT", row, "TOPLEFT", S.thumb.x - 1, -(S.thumb.top + 1))
    row.name = styled(row, "instance", "LEFT")
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", GroupesPanel.TEXT_X, -8)
    row.line2 = styled(row, "note", "LEFT")
    row.line2:SetPoint("TOPLEFT", row, "TOPLEFT", GroupesPanel.TEXT_X, -29)
    row.size = styled(row, "number", "CENTER")
    row.min = styled(row, "number", "CENTER")
    needIcons(row, "chips", 3)
    row.rule = tex(row, "BORDER")
    row.rule:SetColorTexture(0.79, 0.64, 0.29, 0.30)
    row.rule:SetHeight(1)
    row.rule:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -GroupesPanel.MINE_TOP)
    row.rule:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -GroupesPanel.MINE_TOP)
    row.notice = styled(row, "status", "LEFT")
    row.notice:SetWordWrap(true)
    row.notice:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -(GroupesPanel.MINE_TOP + 5))
    row.notice:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.b3 = button(row, 90, S.rowButton)
    row.b3:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -S.rightPad, 7)
    row.b2 = button(row, 84, S.rowButton)
    row.b2:SetPoint("RIGHT", row.b3, "LEFT", -4, 0)
    row.b1 = button(row, 84, S.rowButton)
    row.b1:SetPoint("RIGHT", row.b2, "LEFT", -4, 0)
    row.exp = styled(row, "text", "LEFT")
    row.exp:SetPoint("LEFT", row, "BOTTOMLEFT", 10, 7 + S.rowButton / 2)
end

function BUILD.result(row)
    backing(row)
    row.name = styled(row, "text", "LEFT")
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", GroupesPanel.TEXT_X, -4)
    row.text = styled(row, "hint", "LEFT")
    row.text:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", GroupesPanel.TEXT_X, 5)
    row.text:SetPoint("RIGHT", row, "RIGHT", -70, 0)
    row.ok = button(row, 56, S.rowButton, function(self) GroupesPanel.Dismiss(self:GetParent().el) end)
    row.ok:SetPoint("RIGHT", row, "RIGHT", -S.rightPad, 0)
end

function BUILD.empty(row)
    row.text = styled(row, "text", "LEFT")
    row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -6)
    row.hint = styled(row, "hint", "LEFT")
    row.hint:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, -4)
end

function BUILD.hidden(row)
    row.text = styled(row, "hint", "LEFT")
    row.text:SetPoint("LEFT", row, "LEFT", 10, 0)
    row.all = link(row, function() GroupesPanel.ShowAll() end)
    row.all:SetPoint("LEFT", row.text, "RIGHT", 8, 0)
end

-- Every group filtered out: said, and a way back to all of them.
function BUILD.filtered(row)
    row.text = styled(row, "text", "LEFT")
    row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -8)
    row.why = styled(row, "hint", "LEFT")
    row.why:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, -5)
    row.why:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    row.reset = link(row, function(self)
        local el = self:GetParent().el
        if el and el.grouped then GroupesPanel.ShowAll() else GroupesPanel.ResetFilters() end
    end)
    row.reset:SetPoint("TOPRIGHT", row, "TOPRIGHT", -S.rightPad, -6)
end

-- The empty board: Blizzard's art, a heading and two lines, centred.
function BUILD.welcome(row)
    row.heading = styled(row, "heading", "CENTER")
    row.body = styled(row, "text", "CENTER")
    row.body:SetWordWrap(true)
    row.body:SetPoint("TOP", row.heading, "BOTTOM", 0, -12)
    row.body:SetWidth(330)
    row.hint = styled(row, "hint", "CENTER")
    row.hint:SetWordWrap(true)
    row.hint:SetPoint("TOP", row.body, "BOTTOM", 0, -10)
    row.hint:SetWidth(330)
end

--------------------------------------------------------------------------------
-- Drawing each kind of row
--------------------------------------------------------------------------------

local INIT = {}

function INIT.header(row, el)
    local A = PP.Annuaire.ART
    row.toggle:SetShown(el.foldable == true)
    if el.foldable then row.toggle:SetTexture(el.folded and A.plus or A.minus) end
    local X = GroupesPanel.HEAD_X
    local titleX = el.foldable and X.fold or X.plain
    row.title:ClearAllPoints()
    row.title:SetPoint("LEFT", row, "LEFT", titleX, 0)
    row.title:SetText(el.title)
    row.count:ClearAllPoints()
    row.count:SetPoint("LEFT", row.title, "RIGHT", X.count, 0)
    row.count:SetText(el.count and ("(" .. el.count .. ")") or "")
    -- Joueurs disponibles: Rôles centred over the role slots (never on the
    -- title), Activité over what they look for, Depuis over the ages.
    for _, fs in pairs(row.pcols) do fs:SetShown(el.pcols == true) end
    if el.pcols then
        local pc, pcs = GroupesPanel.PlayerColumns(row:GetWidth()), row.pcols
        pcs.roles:SetText(L("GROUPS_PCOL_roles"))
        pcs.what:SetText(L("GROUPS_PCOL_what"))
        pcs.age:SetText(L("GROUPS_COL_age"))
        local titleEnd = titleX + width(row.title) + X.count + width(row.count)
        local centre = math.max(pc.roles + GroupesPanel.ROLE_TRIO / 2, titleEnd + S.headGap + width(pcs.roles) / 2)
        pcs.roles:ClearAllPoints(); pcs.roles:SetPoint("CENTER", row, "LEFT", centre, 0)
        pcs.what:ClearAllPoints(); pcs.what:SetPoint("LEFT", row, "LEFT", pc.what, 0)
        pcs.age:ClearAllPoints(); pcs.age:SetPoint("RIGHT", row, "LEFT", pc.right, 0)
    end
    local cols, C = GroupesPanel.Columns(row:GetWidth()), GroupesPanel.COLS
    local sort = GroupesPanel.Sort()
    for k, b in pairs(row.cols) do
        b:SetShown(el.cols == true)
        b.text:SetText(L("GROUPS_COL_" .. k))
    end
    if not el.cols then return end
    -- Depuis right-aligned over the ages (right-aligned too), its arrow's
    -- room kept after it, so the label never moves with the sort.
    local age = row.cols.age
    local ageW = width(age.text) + GroupesPanel.ARROW_ROOM
    local ageLeft = cols.right - ageW
    for k, b in pairs(row.cols) do
        local on = sort.by == GroupesPanel.SORTABLE[k]
        local tw = width(b.text)
        b.arrow:SetShown(on)
        b:ClearAllPoints()
        b.text:ClearAllPoints()
        local w, ax
        if k == "age" then
            w = ageW
            b:SetPoint("LEFT", row, "LEFT", ageLeft, 0)
            b.text:SetPoint("LEFT", b, "LEFT", 0, 0)
            ax = tw + 2
        elseif k == "need" then
            -- Centred over the three role slots; moved left only as far as
            -- a heading's gap before Depuis needs, never before the slots.
            w = ageLeft - S.colGap - cols.need
            local centre = math.max(tw / 2, math.min((C.need.trio or w) / 2, ageLeft - S.headGap - cols.need - tw / 2))
            b:SetPoint("LEFT", row, "LEFT", cols.need, 0)
            b.text:SetPoint("CENTER", b, "LEFT", centre, 0)
        else
            -- The arrow after its centred label, never on it: a label too
            -- wide for both moves left by what the arrow needs.
            w = C[k].w
            local shift = on and math.max(0, w / 2 + tw / 2 + GroupesPanel.ARROW_ROOM - w) or 0
            b:SetPoint("LEFT", row, "LEFT", cols[k], 0)
            b.text:SetPoint("CENTER", b, "CENTER", -shift, 0)
            ax = w / 2 + tw / 2 + 2 - shift
        end
        b:SetWidth(w)
        if on and ax then
            arrowOn(b.arrow, sort.desc)
            b.arrow:ClearAllPoints()
            b.arrow:SetPoint("LEFT", b, "LEFT", ax, 0)
        end
    end
end

function INIT.sub(row, el)
    row.title:SetText(el.title)
    row.count:SetText(el.count and ("(" .. el.count .. ")") or "")
    row.right:SetText(el.right or "")
end

-- An application's state, short (the row's third line), and its kind:
-- pending, invited, failed or ended. The details are in the tooltip.
function GroupesPanel.AppText(app)
    if not app then return "", nil end
    if app.state == "invited" then return L("GROUPS_APP_INVITED"), "invited" end
    if app.state == "failed" then return GroupesPanel.Reason("GROUPS_APPLY_ERR_", app.reason or "lockdown"), "failed" end
    if app.result or not openApp(app) then
        local key = app.state == "closed" and app.why == "f" and "full" or (app.state or "closed")
        return GroupesPanel.Reason("GROUPS_STATE_", key), "ended"
    end
    return L("GROUPS_APP_PENDING", app.role and GroupesPanel.RoleWord(app.role) or ""), "pending"
end
-- When it was sent, for the tooltip.
function GroupesPanel.AppSent(app, t)
    if not app or not app.since then return nil end
    local d = (t or GetTime()) - app.since
    if d < 60 then return L("GROUPS_TIP_SENT_NOW") end
    return L("GROUPS_TIP_SENT", math.floor(d / 60))
end

local function drawAppLine(row, el, app)
    local text, kind = GroupesPanel.AppText(app)
    row.st:SetText(text)
    local icon = kind == "invited" and fileId(GroupesPanel.ICON_INVITED) or kind == "pending" and fileId(GroupesPanel.ICON_PENDING) or nil
    row.stIcon:SetShown(icon ~= nil)
    if icon then row.stIcon:SetTexture(icon) end
    row.st:ClearAllPoints()
    if icon then row.st:SetPoint("LEFT", row.stIcon, "RIGHT", 4, 0)
    else row.st:SetPoint("LEFT", row, "TOPLEFT", GroupesPanel.TEXT_X, -(GroupesPanel.H.listing + GroupesPanel.H.appLine / 2 - 3)) end
    row.st:SetPoint("RIGHT", row.withdraw, "LEFT", -8, 0)
    if kind == "invited" then row.st:SetTextColor(unpack(S.statusGreen))
    elseif kind == "failed" then row.st:SetTextColor(1, 0.42, 0.31)
    elseif kind == "ended" then row.st:SetTextColor(0.66, 0.66, 0.66)
    else row.st:SetTextColor(unpack(S.statusGold)) end
    row.withdraw:SetText((kind == "failed" or kind == "ended") and L("GROUPS_OK") or L("GROUPS_WITHDRAW"))
    row.withdraw:SetEnabled(not current.ended[el.key])
    return kind
end

function INIT.listing(row, el)
    local l, src, t = el.l, current.src, GetTime()
    local cols = GroupesPanel.Columns(row:GetWidth())
    local H = GroupesPanel.H
    GroupesPanel.SetArt(row.thumb, l.activity, l.kind)
    local who = GroupesPanel.Person(src, l.guid, l.name)
    local x, L1, L2 = GroupesPanel.TEXT_X, GroupesPanel.LINE1, GroupesPanel.LINE2
    -- Line 1: the instance, then the columns on its middle.
    row.name:ClearAllPoints()
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", x, L1.top)
    GroupesPanel.FitName(row.name, GroupesPanel.ActivityName(l.activity, l.kind), cols.textW)
    row.size:ClearAllPoints(); row.size:SetPoint("LEFT", row, "TOPLEFT", cols.size, L1.mid); row.size:SetWidth(GroupesPanel.COLS.size.w)
    row.size:SetText(GroupesPanel.SizeText(l.size, l.capacity))
    row.min:ClearAllPoints(); row.min:SetPoint("LEFT", row, "TOPLEFT", cols.min, L1.mid); row.min:SetWidth(GroupesPanel.COLS.min.w)
    GroupesPanel.SetMin(row.min, l.minLevel)
    drawNeed(row.chips, l.need, cols.need, L1.mid, row)
    -- Line 2, its own width: the leader, the level, the note, then the age
    -- at its right end.
    GroupesPanel.FitPerson(row, who.name, who.level, esc(l.note or ""), x, L2.top, cols.lineW)
    row.age:ClearAllPoints(); row.age:SetPoint("RIGHT", row, "TOPLEFT", cols.right, L2.mid)
    row.age:SetText(GroupesPanel.Age(l.start, t))
    -- The application's line, when the row has its room (a row held under
    -- the pointer keeps its height until the rebuild).
    local app = el.withApp and el.h >= H.listing + H.appLine and l.app or nil
    row.stIcon:SetShown(false)
    row.st:SetShown(app ~= nil)
    row.withdraw:SetShown(app ~= nil)
    local kind = app and drawAppLine(row, el, app) or nil
    -- Its state: the open form's row warm, a pending one gold, an invited
    -- one green; a closed or hidden one muted.
    if view.open == el.key then paint(row, S.selected, S.accent)
    elseif kind == "pending" then paint(row, S.pending, S.accent)
    elseif kind == "invited" then paint(row, S.invited, S.invitedAccent)
    elseif el.alt then paint(row, S.stripe)
    else paint(row, nil) end
    row:SetAlpha((l.expired or l.hidden) and S.muted or 1)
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
    local single = #choices == 1
    row.only:SetShown(single); row.onlyWord:SetShown(single)
    if single then
        row.only:ClearAllPoints()
        row.only:SetPoint("LEFT", row.as, "RIGHT", 10, 0)
        GroupesPanel.SetRole(row.only, choices[1])
        row.onlyWord:SetText(GroupesPanel.RoleWord(choices[1]))
    end
    local x = 0
    for _, cb in ipairs(row.radios) do
        local can = false
        for _, r in ipairs(choices) do if r == cb.role then can = true end end
        cb:SetShown(can and not single)
        if can then
            cb:ClearAllPoints()
            cb:SetPoint("LEFT", row.as, "RIGHT", 10 + x, 0)
            cb:SetChecked(cb.role == chosen)
            GroupesPanel.SetRole(cb.icon, cb.role)
            cb.word:SetText(GroupesPanel.RoleWord(cb.role))
            x = x + 104
        end
    end
    if row.note:GetText() ~= view.applyNote then row.note:SetText(view.applyNote) end
    GroupesPanel.UpdatePlaceholder(row.note)
    row.count:SetText(PP.GroupesForm.Letters(view.applyNote) .. "/" .. Groupes.NOTE_APPLY)
    row.go:SetText(L("GROUPS_APPLY"))
    row.cancel:SetText(L("GROUPS_CANCEL"))
    row.go:SetEnabled(chosen ~= nil and not current.ended[el.key])
    -- The refusal on its own line under the roles; a row held under the
    -- pointer can't grow yet (its listing changed: no role to choose any
    -- more), so there it takes the roles' line.
    local err = view.applyError or ""
    local grown = el.h > GroupesPanel.H.apply
    row.error:ClearAllPoints()
    row.error:SetPoint("TOPLEFT", row, "TOPLEFT", GroupesPanel.TEXT_X, (err ~= "" and not grown) and -8 or -28)
    row.error:SetPoint("RIGHT", row, "RIGHT", -S.rightPad, 0)
    if err ~= "" and not grown then
        row.as:SetText("")
        row.only:Hide(); row.onlyWord:Hide()
        for _, cb in ipairs(row.radios) do cb:Hide() end
    end
    row.error:SetText(err)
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
    -- Line 1. The name and its level whole in their column (the name its
    -- own width, cut only past it), so the role slots line up from row to
    -- row; then what they look for, cut by the client; the age at the end.
    local canInvite = el.leading and not el.me
    local pc, P = GroupesPanel.PlayerColumns(row:GetWidth(), canInvite), GroupesPanel.PLAYER
    row.name:SetText(name)
    local level = el.me and me.level or who.level
    row.level:SetText(level and tostring(level) or "")
    local lw = level and (width(row.level) + 4) or 0
    row.name:SetWidth(width(row.name) + lw > pc.nameW and math.max(1, pc.nameW - lw) or 0)
    drawRoleSlots(row.roles, f.roles, pc.roles, P.mid1, row)
    row.what:SetText(playerWhat(f))
    row.what:ClearAllPoints()
    row.what:SetPoint("LEFT", row, "TOPLEFT", pc.what, P.mid1)
    row.what:SetWidth(math.max(1, math.min(width(row.what), pc.whatW)))
    row.age:ClearAllPoints(); row.age:SetPoint("RIGHT", row, "TOPLEFT", pc.right, P.mid1)
    row.age:SetText(el.me and "" or GroupesPanel.Age(f.start, t))
    row.invite:ClearAllPoints(); row.invite:SetPoint("RIGHT", row, "TOPLEFT", pc.right, P.mid1)
    row.invite:SetText(L("GROUPS_INVITE"))
    row.invite:SetEnabled(not current.ended[el.key])
    GroupesPanel.PlayerHover(row)
    -- Line 2, only with a note: under the name, to the row's end, cut by
    -- the client (the tooltip has it whole). A row held under the pointer
    -- keeps its height until the rebuild.
    local note = f.note or ""
    row.note:SetText(esc(note))
    row.note:SetWidth(pc.noteW)
    row.note:SetShown(note ~= "" and el.h >= GroupesPanel.H.playerNote)
    if el.me then paint(row, S.pending, S.accent) else paint(row, nil) end
end

-- A leader's Inviter shows under the pointer only, over the age (hidden
-- meanwhile): nothing else on the row moves. `over`: the pointer is on the
-- row (else asked: leaving the row for its own Inviter keeps it).
function GroupesPanel.PlayerHover(row, over)
    local el = row.el
    if over == nil then
        local v = row:IsMouseOver()
        over = not API.IsSecret(v) and v == true
    end
    local on = el ~= nil and el.leading == true and not el.me and over == true
    row.invite:SetShown(on)
    row.age:SetShown(not on)
end

function INIT.applicant(row, el)
    local a, mine, src, t = el.a, el.mine, current.src, GetTime()
    local who = GroupesPanel.Person(src, a.guid, a.name)
    PP.Annuaire.ClassIcon(row.icon, who.classToken)
    row.name:SetText(who.name)
    row.name:SetWidth(width(row.name) > 130 and 130 or 0)
    row.level:SetText(who.level and tostring(who.level) or "")
    GroupesPanel.SetRole(row.roleIcon, a.role)
    row.role:SetText(GroupesPanel.RoleWord(a.role))
    local stillNeeded = (mine.need[a.role] or 0) > 0
    row.ring:SetShown(stillNeeded and a.outcome == "pending")
    row.filled:SetText(stillNeeded and "" or L("GROUPS_ROLE_FILLED"))
    row.role:SetAlpha(stillNeeded and 1 or 0.5)
    local note = a.note and a.note ~= "" and esc(a.note) or ""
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
        paint(row, S.invited, S.invitedAccent)
    elseif a.outcome == "invited" then
        local left = (a.invitedAt or t) + Groupes.INVITE_WAIT - t
        row.state:SetText(L("GROUPS_INVITE_SENT", mmss(left)))
        row.invite:Hide()
        row.decline:Show(); row.decline:SetText(L("GROUPS_DECLINE")); row.decline:SetEnabled(not gone)
        paint(row, S.invited)
    else
        local lapsed = a.invitedAt ~= nil
        row.state:SetText(lapsed and ("|cffa8a8a8" .. L("GROUPS_LAPSED") .. "|r") or "")
        row.invite:Show(); row.invite:SetText(L(lapsed and "GROUPS_REINVITE" or "GROUPS_INVITE"))
        row.invite:SetEnabled(not gone and not a.hidden)
        row.decline:Show(); row.decline:SetText(L("GROUPS_DECLINE")); row.decline:SetEnabled(not gone)
        paint(row, nil)
    end
    row:SetAlpha(a.hidden and S.muted or 1)
end

function INIT.mine(row, el)
    local mine, t = el.mine, GetTime()
    local cols = GroupesPanel.Columns(row:GetWidth())
    GroupesPanel.SetArt(row.thumb, mine.activity, mine.kind)
    GroupesPanel.FitName(row.name, GroupesPanel.ActivityName(mine.activity, mine.kind), cols.textW)
    local ago = mine.postedAt and (t - mine.postedAt) or 0
    local posted = ago < 60 and L("GROUPS_POSTED_NOW") or L("GROUPS_POSTED", math.floor(ago / 60))
    local note = mine.note and mine.note ~= "" and (esc(mine.note) .. " · ") or ""
    -- The second line has the whole width (the card has no age column).
    row.line2:SetWidth(cols.right - GroupesPanel.TEXT_X)
    row.line2:SetText(note .. posted)
    local cy = GroupesPanel.MINE_LINE1
    row.size:ClearAllPoints(); row.size:SetPoint("LEFT", row, "TOPLEFT", cols.size, cy); row.size:SetWidth(GroupesPanel.COLS.size.w)
    row.size:SetText(GroupesPanel.SizeText(mine.size, mine.capacity))
    row.min:ClearAllPoints(); row.min:SetPoint("LEFT", row, "TOPLEFT", cols.min, cy); row.min:SetWidth(GroupesPanel.COLS.min.w)
    GroupesPanel.SetMin(row.min, mine.minLevel)
    drawNeed(row.chips, mine.need, cols.need, cy, row)
    row.notice:SetText(el.notice and L(el.notice) or "")
    local b1, b2, b3 = row.b1, row.b2, row.b3
    b1:SetScript("OnClick", nil); b2:SetScript("OnClick", nil); b3:SetScript("OnClick", nil)
    if not mine.ended then
        local left = (mine.endsAt or t) - t
        local soon = left <= Groupes.EXTEND_WINDOW
        row.exp:SetText(L("GROUPS_EXPIRES_IN", math.max(0, math.ceil(left / 60))))
        row.exp:SetTextColor(soon and 1 or 0.88, soon and 0.64 or 0.88, soon and 0.35 or 0.88)
        b1:SetShown(soon)
        b1:SetText(L("GROUPS_EXTEND")); b1:SetScript("OnClick", function() GroupesPanel.Act("Extend", "L") end)
        b2:Show(); b2:SetText(L("GROUPS_EDIT")); b2:SetScript("OnClick", function() PP.GroupesForm.OpenPublish(true) end)
        b2:SetWidth(84)
        b3:Show(); b3:SetText(L("GROUPS_REMOVE")); b3:SetScript("OnClick", function() GroupesPanel.Act("TakeDown") end)
    else
        row.exp:SetText("")
        b1:Hide()
        b2:SetShown(el.republish ~= nil)
        b2:SetText(L("GROUPS_REPUBLISH")); b2:SetScript("OnClick", function() PP.GroupesForm.OpenPublish(false, el.republish) end)
        b2:SetWidth(150)
        b3:Show(); b3:SetText(L("GROUPS_CLOSE_CARD"))
        b3:SetScript("OnClick", function()
            view.closedMine = mine.id
            GroupesPanel.Redraw(true)
        end)
    end
end

function INIT.result(row, el)
    local app = el.app
    local l
    for _, x in ipairs(current.m.listings) do if x.key == app.key and x.id == app.id then l = x end end
    row.name:SetText(l and GroupesPanel.ActivityName(l.activity, l.kind) or L("GROUPS_GROUP_OF", esc(app.leaderName or "?")))
    row.text:SetText(GroupesPanel.AppText(app))
    row.ok:SetText(L("GROUPS_OK"))
    paint(row, nil)
    row:SetAlpha(0.8)
end

function INIT.empty(row, el)
    row.text:SetText(el.text or "")
    row.hint:SetText(el.hint or "")
end

function INIT.hidden(row, el)
    row.text:SetText(el.text)
    linkText(row.all, L("GROUPS_SHOW_ALL"))
end

function INIT.filtered(row, el)
    if el.grouped then
        row.text:SetText(L("GROUPS_GROUPED"))
        row.why:SetText(L("GROUPS_GROUPED_HINT"))
        linkText(row.reset, L("GROUPS_SHOW_ALL"))
        return
    end
    row.text:SetText(L("GROUPS_FILTERED"))
    row.why:SetText(el.reasons and L("GROUPS_FILTERED_WHY", el.reasons) or L("GROUPS_FILTERED_ACT"))
    linkText(row.reset, L("GROUPS_RESET_FILTERS"))
end

function INIT.welcome(row, el)
    row.heading:ClearAllPoints()
    row.heading:SetPoint("TOP", row, "TOP", 0, -math.floor(el.h * 0.28))
    row.heading:SetText(L("GROUPS_WELCOME_TITLE"))
    row.body:SetText(L("GROUPS_WELCOME_BODY"))
    row.hint:SetText(L("GROUPS_WELCOME_HINT"))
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
        return GroupesPanel.Redraw()           -- held under the pointer: the form stays to say why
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

-- The button on an application's line: Retirer while it is open, OK once it
-- failed or ended (the answer seen).
function GroupesPanel.Withdraw(el)
    if not el then return end
    local app = el.l.app
    if app and not openApp(app) then return GroupesPanel.Act("Dismiss", el.l.key) end
    return GroupesPanel.Act("Withdraw", el.l.key)
end

-- The band's counters: a section unfolded and scrolled to.
function GroupesPanel.Reveal(which)
    if not current or not panel then return end
    local leading = current.m.mine ~= nil and not current.m.mine.ended
    local key = which == "players" and "players" or (leading and "others" or "groups")
    view.folded[key] = false
    GroupesPanel.Redraw(true)
    local r = rows["H:" .. key]
    if r and r.top then
        local range = math.max(0, (panel.content:GetHeight() or 0) - (panel.scroll:GetHeight() or 0))
        panel.scroll:SetVerticalScroll(math.min(r.top, range))
    end
end

-- Tout afficher: what Groupes compatibles hides, shown for this visit; the
-- saved filters (the box, the activity, the roles) untouched, and applying
-- still refused where it was (Groupes.Eligible).
function GroupesPanel.ShowAll()
    view.showAll = true
    GroupesPanel.Redraw(true)
end

-- Every group back: all activities, no role narrowing, and those Groupes
-- compatibles hides shown for this visit (as Tout afficher).
function GroupesPanel.ResetFilters()
    local s = saved()
    s.act = nil
    local me = current and current.me
    if me and me.guid then s.toggles[me.guid] = nil end
    view.showAll = true
    GroupesPanel.Redraw(true)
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
    if a and a.other then
        -- Labelled by the name's language, in the addon's (#149).
        lines[#lines + 1] = { L(a.otherLang == "en" and "GROUPS_OTHER_EN" or "GROUPS_OTHER_FR", a.other), 0.7, 0.7, 0.7 }
    end
    lines[#lines + 1] = { (l.minLevel or 0) > 0 and L("GROUPS_TIP_LEVEL", GroupesPanel.KindText(l.kind), l.minLevel)
                          or L("GROUPS_TIP_NO_LEVEL", GroupesPanel.KindText(l.kind)), 1, 1, 1 }
    local who = GroupesPanel.Person(current.src, l.guid, l.name)
    local whoLine = who.name .. (who.className and (" · " .. who.className) or "") .. (who.level and (" " .. who.level) or "")
    lines[#lines + 1] = { whoLine }
    if who.main then lines[#lines + 1] = { L("GROUPS_MAIN_OF", esc(who.main)), 0.7, 0.7, 0.7 } end
    if l.note and l.note ~= "" then lines[#lines + 1] = { L("GROUPS_QUOTE", esc(l.note)), 1, 1, 1 } end
    local needs = {}
    for _, r in ipairs(GroupesPanel.ROLES) do
        if (l.need[r] or 0) > 0 then needs[#needs + 1] = l.need[r] .. " " .. GroupesPanel.RoleWord(r) end
    end
    -- An activity without a maximum size (Autre): the count is the group's
    -- members so far, said so.
    local size = (l.capacity and l.capacity > 0) and GroupesPanel.SizeText(l.size, l.capacity)
                 or L("GROUPS_TIP_NO_CAP", l.size or 1)
    lines[#lines + 1] = { #needs > 0 and L("GROUPS_TIP_GROUP", size, table.concat(needs, ", "))
                          or L("GROUPS_TIP_NO_NEED", size), 0.8, 0.8, 0.8 }
    lines[#lines + 1] = { (t - (l.start or t)) < 60 and L("GROUPS_TIP_POSTED_NOW") or L("GROUPS_TIP_POSTED", math.floor((t - l.start) / 60)), 0.6, 0.6, 0.6 }
    if l.app then
        local text, kind = GroupesPanel.AppText(l.app)
        lines[#lines + 1] = { L("GROUPS_TIP_APPLIED", text), 1, 0.82, 0 }
        if kind == "invited" then lines[#lines + 1] = { L("GROUPS_TIP_INVITED"), 0.45, 0.9, 0.45 }
        elseif kind == "ended" and l.app.state ~= "closed" then
            lines[#lines + 1] = { GroupesPanel.Reason("GROUPS_RESULT_", l.app.state), 0.8, 0.8, 0.8 }
        end
        local sentAt = GroupesPanel.AppSent(l.app, t)
        if sentAt and (kind == "pending" or kind == "invited") then lines[#lines + 1] = { sentAt, 0.6, 0.6, 0.6 } end
    end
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
        if el.leading then lines[#lines + 1] = { L("GROUPS_TIP_INVITE"), 0.2, 0.9, 0.2 } end
        lines[#lines + 1] = { L("GROUPS_TIP_WHISPER"), 0.2, 0.9, 0.2 }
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
        b:SetSize(S.roleBand, S.roleBand)
        b.icon = tex(b); b.icon:SetAllPoints(b)
        b.role = r
        -- A class with one role: that role, fixed (nothing to narrow).
        b:SetScript("OnClick", function(self)
            if self.single then self:SetChecked(true); return end
            GroupesPanel.Toggle(current and current.me.guid, self.role)
        end)
        b:SetScript("OnEnter", function(self)
            tipLines(self, { { GroupesPanel.RoleWord(self.role) }, { L(self.single and "GROUPS_ROLE_ONLY_TIP" or "GROUPS_ROLE_TOGGLE_TIP"), 1, 1, 1 } })
        end)
        b:SetScript("OnLeave", hideTip)
        f.roles[i] = b
    end
    f.compat = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    f.compat:SetSize(22, 22)
    f.compat:SetPoint("RIGHT", f, "RIGHT", -120, 0)
    f.compat:SetScript("OnClick", function(self) GroupesPanel.SetCompat(self:GetChecked() == true) end)
    f.compat:SetScript("OnEnter", function(self) tipLines(self, { { L("GROUPS_COMPAT") }, { L("GROUPS_COMPAT_TIP"), 1, 1, 1 } }) end)
    f.compat:SetScript("OnLeave", hideTip)
    -- The counters, right of the title: N groupes · N joueurs, each a link
    -- to its section.
    local counters = CreateFrame("Frame", nil, top)
    counters:SetSize(220, 20)
    counters:SetPoint("TOPRIGHT", top, "TOPRIGHT", -10, -8)
    counters:SetFrameLevel(top:GetFrameLevel() + 2)
    counters.players = link(counters, function() GroupesPanel.Reveal("players") end, true)
    counters.players:SetPoint("RIGHT", counters, "RIGHT", 0, 0)
    counters.dot = styled(counters, "link", "CENTER")
    counters.dot:SetText("·")
    counters.dot:SetPoint("RIGHT", counters.players, "LEFT", -5, 0)
    counters.groups = link(counters, function() GroupesPanel.Reveal("groups") end, true)
    counters.groups:SetPoint("RIGHT", counters.dot, "LEFT", -5, 0)
    counters.groups.tip, counters.players.tip = "G", "P"
    for _, b in ipairs({ counters.groups, counters.players }) do
        b:SetScript("OnEnter", function(self)
            self.text:SetTextColor(1, 1, 1)
            tipLines(self, { { L("GROUPS_COUNT_" .. self.tip .. "_TITLE") }, { L("GROUPS_COUNT_" .. self.tip .. "_TIP"), 1, 1, 1 } })
        end)
        b:SetScript("OnLeave", function(self)
            self.text:SetTextColor(unpack(S.statusGold))
            hideTip()
        end)
    end
    panel.counters = counters
    -- The demo's warning: a short tag after the title, clear of the counters.
    panel.demo = font(top, "GameFontRedSmall", "LEFT")
    local title = page.title
    if title then panel.demo:SetPoint("LEFT", title, "RIGHT", 8, 0) else panel.demo:SetPoint("TOPLEFT", top, "TOPLEFT", 11, -30) end
    -- Measures the columns' texts (MeasureColumns).
    panel.measure = font(page, "GameFontNormal", "LEFT")
    panel.errMeasure = font(page, "GameFontRedSmall", "LEFT")
    panel.errMeasure:Hide()
    panel.measure:Hide()

    -- The list.
    local scroll = CreateFrame("ScrollFrame", nil, page, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", page, "TOPLEFT", 6, -(GroupesPanel.LIST_TOP + 2))
    scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -24, GroupesPanel.FOOTER_H + 6)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(GroupesPanel.WIDTH, 10)
    scroll:SetScrollChild(content)
    -- Our own scroll bar shows only when the rows overflow.
    if scroll.ScrollBar and scroll.ScrollBar.SetHideIfUnscrollable then scroll.ScrollBar:SetHideIfUnscrollable(true) end
    panel.scroll, panel.content = scroll, content
    -- New listings held while the pointer is over the list: a fixed strip
    -- over the list's top edge, so nothing under it moves.
    local held = CreateFrame("Button", nil, page)
    held:SetHeight(20)
    held:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, 0)
    held:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 0, 0)
    held:SetFrameLevel(scroll:GetFrameLevel() + 20)
    held.bg = tex(held, "BACKGROUND")
    held.bg:SetAllPoints(held)
    held.bg:SetColorTexture(0.10, 0.08, 0.04, 0.95)
    held.text = styled(held, "status", "LEFT")
    held.text:SetPoint("LEFT", held, "LEFT", 6, 0)
    held.show = link(held, function() GroupesPanel.Redraw(true, true) end)
    held.show.text:SetTextColor(1, 1, 1)
    held.show:SetPoint("LEFT", held.text, "RIGHT", 8, 0)
    held:SetScript("OnEnter", function(self) tipLines(self, { { L("GROUPS_HELD_TIP"), 1, 1, 1 } }) end)
    held:SetScript("OnLeave", hideTip)
    held:Hide()
    panel.held = held
    -- When the board was last heard (#76), under the list's right edge: the
    -- list is live, and a player used to Blizzard's refresh button sees it.
    local updated = CreateFrame("Frame", nil, page)
    updated:SetSize(10, GroupesPanel.UPDATED_H)
    updated:SetPoint("TOPRIGHT", scroll, "BOTTOMRIGHT", -4, -1)
    updated.text = font(updated, "GameFontDisableSmall", "RIGHT")
    updated.text:SetPoint("RIGHT", updated, "RIGHT", 0, 0)
    updated:EnableMouse(true)
    updated:SetScript("OnEnter", function(self)
        tipLines(self, { { L("GROUPS_UPDATED_TITLE") },
                         { L("GROUPS_UPDATED_TIP", Groupes.REFRESH / 60, Groupes.QUERY_GAP / 60,
                             Groupes.QUERY_GAP_WORLD), 1, 1, 1 } })
    end)
    updated:SetScript("OnLeave", hideTip)
    updated:Hide()
    panel.updated = updated
    -- A notice instead of the list's actions (a member who isn't the leader).
    panel.notice = styled(page, "status", "LEFT")
    panel.notice:SetWordWrap(true)
    panel.notice:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 12, 10)
    panel.notice:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -12, 10)
    -- The footer.
    local foot = CreateFrame("Frame", nil, page)
    foot:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 6, 4)
    foot:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -6, 4)
    foot:SetHeight(GroupesPanel.FOOTER_H)
    foot.left = button(foot, 160, S.button)
    foot.left:SetPoint("BOTTOMLEFT", foot, "BOTTOMLEFT", 2, 3)
    foot.right = button(foot, 160, S.button)
    foot.right:SetPoint("BOTTOMRIGHT", foot, "BOTTOMRIGHT", -2, 3)
    foot.right2 = button(foot, 84, S.button)
    foot.right2:SetPoint("RIGHT", foot.right, "LEFT", -4, 0)
    foot.status = CreateFrame("Frame", nil, foot)
    foot.status:SetHeight(GroupesPanel.STATUS_H)
    foot.status:SetPoint("BOTTOMLEFT", foot, "BOTTOMLEFT", 2, S.button + 6)
    foot.status:SetPoint("BOTTOMRIGHT", foot, "BOTTOMRIGHT", -2, S.button + 6)
    foot.status.dot = tex(foot.status); foot.status.dot:SetSize(8, 8)
    foot.status.dot:SetColorTexture(0.2, 0.9, 0.2, 1)
    foot.status.dot:SetPoint("LEFT", foot.status, "LEFT", 2, 0)
    foot.status.text = styled(foot.status, "text", "LEFT")
    foot.status.text:SetPoint("LEFT", foot.status.dot, "RIGHT", 5, 0)
    foot.status.text:SetPoint("RIGHT", foot.status, "RIGHT", 0, 0)
    foot.status.extend = button(foot.status, 84, GroupesPanel.STATUS_H)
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
local drawCounters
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
        panel.notice:SetText(leaderName and L(listed and "GROUPS_MANAGED_BY" or "GROUPS_LEADER_ONLY", esc(leaderName))
                             or L("GROUPS_LIST_ERR_leader"))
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
        foot.status.text:SetPoint("RIGHT", foot.status, "RIGHT", ext:IsShown() and -90 or 0, 0)
        foot.status:Show()
        foot.right:SetText(L("GROUPS_REMOVE"))
        foot.right:SetWidth(84)
        foot.right:SetScript("OnClick", function() GroupesPanel.Act("LowerFlag") end)
        foot.right2:SetText(L("GROUPS_EDIT"))
        foot.right2:SetScript("OnClick", function() PP.GroupesForm.OpenAvail(true) end)
        foot.right2:Show()
        footH = footH + GroupesPanel.STATUS_H + 6
    else
        foot.right:SetText(L("GROUPS_AVAIL"))
        foot.right:SetWidth(160)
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
    -- Lit: the roles Groupes compatibles counts (the ticked ones, or all of
    -- the class's when none is). A class with one role shows it lit, fixed.
    local n, ticked = 0, false
    for _, b in ipairs(f.roles) do
        if me.classRoles[b.role] then
            n = n + 1
            ticked = ticked or toggles[b.role] == true
        end
    end
    local x = 0
    for _, b in ipairs(f.roles) do
        local can = me.classRoles[b.role] == true
        b:SetShown(can)
        if can then
            b.single = n == 1
            b:ClearAllPoints()
            b:SetPoint("LEFT", f.rolesLabel, "RIGHT", 6 + x, 0)
            GroupesPanel.SetRole(b.icon, b.role)
            local lit = b.single or not ticked or toggles[b.role] == true
            b.icon:SetAlpha(lit and 1 or 0.4)
            b:SetChecked(b.single or toggles[b.role] == true)
            x = x + S.roleBand + 3
        end
    end
    f.compat:SetChecked(GroupesPanel.Compat())
    if f.compat.text then f.compat.text:SetText(L("GROUPS_COMPAT")) end
end

-- The band's counters: the sections' counts, hidden while publishing and on
-- the empty board. French says "0 groupe", English "0 groups".
local function counted(base, n)
    if n == 1 then return L(base .. "1", n) end
    if n == 0 then return L(base .. "0", n) end
    return L(base .. "N", n)
end
GroupesPanel.Counted = counted
function drawCounters(counts)
    local c = panel.counters
    local show = view.mode ~= "publish" and counts ~= nil and not counts.empty
    c:SetShown(show)
    if not show then return end
    linkText(c.groups, counted("GROUPS_COUNT_G", counts.groups))
    linkText(c.players, counted("GROUPS_COUNT_P", counts.players))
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
        if el.kind == "welcome" then
            el.h = math.max(GroupesPanel.H.welcome, math.floor((scroll:GetHeight() or 0) - 4))
        end
        r.el, r.top = el, y
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        r:SetSize(width, el.h)
        r:Show()
        INIT[el.kind](r, el)
        if el.key == anchorKey then newOffset = y + anchorDelta end
        shown[#shown + 1] = el.key
        y = y + el.h + S.rowGap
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
        if el.kind ~= "welcome" and r.el and r.el.h ~= el.h then return false end   -- a row grew or shrank
    end
    return true
end

function GroupesPanel.IsShown() return panel ~= nil and PP.FinderTab.IsShown() end

-- A click's target (the count's, a [Voir] link): its row, where the list has
-- it. An answer sits on its listing's row, else on a result line.
local function targetRow(t)
    if t.what ~= "answer" then return rows[t.token] end
    for _, key in ipairs(shown) do
        local r = rows[key]
        local el = r and r.el
        if el and ((el.kind == "listing" and el.l.key == t.key) or (el.kind == "result" and el.app.key == t.key)) then
            return r
        end
    end
end
local function scrollTo(t)
    local r = targetRow(t)
    if not (r and r.top) then return false end   -- gone since: the board as it is
    local range = math.max(0, (panel.content:GetHeight() or 0) - (panel.scroll:GetHeight() or 0))
    panel.scroll:SetVerticalScroll(math.min(r.top, range))
    return true
end

-- What the list's viewport shows is seen (the count): a listing, its
-- application's answer, an applicant, a result line. Rows held under the
-- pointer, folded away or scrolled off aren't drawn there. answer: the
-- listings whose application line is drawn (the row has its room: a held
-- row keeps its height) and whole in the viewport, its answer seen with it.
function GroupesPanel.Visible()
    local out, answer = {}, {}
    local H = GroupesPanel.H
    local top = panel.scroll:GetVerticalScroll() or 0
    local h = panel.scroll:GetHeight() or 0
    for _, key in ipairs(shown) do
        local r = rows[key]
        local el = r and r.el
        if el and r.top and r.top < top + h and r.top + el.h > top and not current.ended[key] then
            out[#out + 1] = el
            if el.kind == "listing" and el.withApp and el.h >= H.listing + H.appLine then
                local lineTop = r.top + H.listing
                answer[el] = lineTop >= top and lineTop + H.appLine <= top + h
            elseif el.kind == "result" then
                -- A result row is its answer (its group's name, the status
                -- above its bottom edge): seen only whole in view, as an
                -- answer's line is (Codex on 1ebeeaa).
                answer[el] = r.top >= top and r.top + el.h <= top + h
            end
        end
    end
    return out, answer
end
local function markSeen(c)
    local toks = {}
    local function add(tok) if tok then toks[#toks + 1] = tok end end
    local els, answer = GroupesPanel.Visible()
    for _, el in ipairs(els) do
        if el.kind == "listing" then
            add(Groupes.ListingToken(el.l))
            if el.l.app and answer[el] then add(Groupes.AnswerToken(el.l.key, el.l.app)) end
        elseif el.kind == "applicant" then
            add(Groupes.ApplicantToken(el.a))
        elseif el.kind == "result" then
            if answer[el] then add(Groupes.AnswerToken(el.app.key, el.app)) end
        end
    end
    c.Seen(toks)
end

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
    GroupesPanel.MeasureColumns(panel.measure)
    local els, me, counts = GroupesPanel.Elements(src, m, GetTime())
    local _, leaderName = src.members()
    current = { src = src, m = m, me = me, els = els, ended = current and current.ended or {}, leaderName = leaderName,
                counts = counts }
    panel.demo:SetText(src.live and "" or L("GROUPS_DEMO"))
    drawBand(me)
    drawCounters(counts)
    local footH = drawFooter(m, me)
    -- Wherever the list shows, never over the publish form.
    local updated = view.mode ~= "publish" and GroupesPanel.UpdatedText(m.updatedAt, GetTime()) or nil
    panel.updated.text:SetText(updated or "")
    panel.updated:SetWidth(math.max(10, width(panel.updated.text) + 2))
    panel.updated:SetShown(updated ~= nil)
    panel.scroll:ClearAllPoints()
    local top = GroupesPanel.LIST_TOP + 2
    panel.scroll:SetPoint("TOPLEFT", PP.FinderTab.Page(), "TOPLEFT", 6, -top)
    panel.scroll:SetPoint("BOTTOMRIGHT", PP.FinderTab.Page(), "BOTTOMRIGHT", -24,
                          footH + GroupesPanel.FOOT_GAP + (updated and GroupesPanel.UPDATED_H or 0))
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
        heldCount, panel.pending = 0, false      -- the drawn order is current: nothing held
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
    -- A click's target: scrolled to once the list is laid out, before what
    -- shows is marked seen.
    if view.target and not panel.pending then
        scrollTo(view.target)
        view.target = nil
    end
    markSeen(c)
    if src.live then PP.GroupesLive.Recount() end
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

PP.FinderTab.OnChange(function(what, target)
    if what == "shown" then
        if target then
            view.target, view.pin = target, target.token
            -- On the publish form: the list, to show the target; the draft
            -- is kept for the form's next opening (GroupesForm.Park).
            if view.mode == "publish" then
                PP.GroupesForm.Park()
                view.mode = "browse"
                PP.GroupesForm.Hide()
            end
        end
        GroupesPanel.Redraw(true)
    else
        view.open, view.applyNote, view.applyError, view.showAll = nil, "", nil, false
        view.target, view.pin = nil, nil
        PP.GroupesForm.Unpark()                  -- a draft never outlives the page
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
        view.target, view.pin = nil, nil
        activityCache = {}
        GroupesPanel._forgetMeasure()
    end,
}
