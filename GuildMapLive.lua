-- GuildMapLive.lua: the guild on the world map (#173, docs/GUILD-MAP.md): a
-- round gold count on each zone with guildmates online, a badge in the map's
-- corner whose click hides and shows them (#176), and a tick in the map's own
-- filter menu. The counting is GuildMap.lua's.
--
-- Nothing of Blizzard's is written, hooked or pooled. Our frames hang on the
-- map's canvas, and a watcher of ours, a child of WorldMapFrame, sees the map
-- change, resize and zoom, and the gamepad taken up or put down, from its
-- OnUpdate, which runs only while the map shows. The bubbles take no mouse:
-- the zone's highlight, its name, the coordinates and both clicks work through
-- them, and the watcher shows their tooltip (Codex, F3).

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API, Core = PP.API, PP.GuildMap
local L = function(...) return PP.L(...) end
local Live = {}
PP.GuildMapLive = Live

Live.MENU = "MENU_WORLD_MAP_TRACKING"      -- Blizzard_WorldMapTemplates.lua:229
Live.LEVEL = "PIN_FRAME_LEVEL_MAP_HIGHLIGHT"
-- A bubble's size: a share of the map area's width. The closest zones' centres
-- (Mulgore and Thunder Bluff) are 2.27 % of it apart.
Live.SHARE, Live.MIN, Live.MAX = 0.023, 16, 24
-- Above the quest log's toggle (32 px, 1 px up), never beside it: RestedXP
-- Guides puts its orphaned quests button there, and ours covered it (#176).
Live.CORNER_X, Live.CORNER_Y = -4, 37
Live.GOLD = { 0.91, 0.69, 0.23 }           -- the addon's, e8b03a
Live.DARK = { 0.10, 0.07, 0.03 }
Live.GREY = { 0.5, 0.5, 0.5 }              -- the corner's edge and text while hidden
local DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local watcher, corner
local bubbles, used = {}, 0      -- the frames made, and how many are on the map
local isBubble = {}
local zoneMap                    -- the client's zone text -> map id, once a session
local parents = {}
local last = {}                  -- what the watcher last saw of the map
local hovered = nil              -- the bubble whose tooltip is up; false: look again
local menuAdded = false

--------------------------------------------------------------------------------
-- The switches
--------------------------------------------------------------------------------

-- The module's switch, in Parse Partout: the map's menu has its entry.
function Live.On() return PP.db ~= nil and PP.db.guildMap ~= false and PP.Roster.Home() end
-- The menu's tick, under it.
function Live.Ticked() return PP.db ~= nil and PP.db.guildMapShown ~= false end

-- The gamepad map has its own cursor and focus: left alone. Not the
-- GamePadEnable CVar, on for keyboard players too (porting guide).
local function gamepad()
    local iu = rawget(_G, "InputUtil")
    return type(iu) == "table" and type(iu.IsGamepadUIEnabled) == "function" and iu.IsGamepadUIEnabled() == true
end

--------------------------------------------------------------------------------
-- The client's maps
--------------------------------------------------------------------------------

local function mapInfo(id)
    local info = C_Map.GetMapInfo(id)
    return type(info) == "table" and info or nil
end

local function parentOf(id)
    if parents[id] == nil then
        local info = mapInfo(id)
        parents[id] = info and info.parentMapID or 0
    end
    return parents[id]
end

local function isZone(id) return PP.GuildMapData.AREA[id] ~= nil end

-- A zone's text in the roster is its area's name in the client's language,
-- which isn't always the map's (11 differ in French). Both are keys; the
-- area's wins.
local function mapOf(text)
    if not zoneMap then
        zoneMap = {}
        for id, area in pairs(PP.GuildMapData.AREA) do
            local name = C_Map.GetAreaInfo(area)
            if type(name) == "string" and name ~= "" then zoneMap[name] = id end
        end
        for id in pairs(PP.GuildMapData.AREA) do
            local info = mapInfo(id)
            if info and type(info.name) == "string" and zoneMap[info.name] == nil then zoneMap[info.name] = id end
        end
    end
    return zoneMap[text]
end

--------------------------------------------------------------------------------
-- The tooltips
--------------------------------------------------------------------------------

local function esc(s) return PP.Annuaire.Esc(s) end

-- "60 Garance" and, on the right, her team: her person's in the directory.
local function addPeople(people)
    local model = PP.Roster.Model()
    local list, more = Core.Cut(people, Core.MAX_NAMES)
    for _, r in ipairs(list) do
        local p = model and model.personOf[r.guid]
        local team = p and (p.team or p.leads)
        GameTooltip:AddDoubleLine((r.level and (r.level .. " ") or "") .. PP.Annuaire.Name(r),
            team and PP.Annuaire.TeamText(team) or " ", 1, 1, 1, 1, 1, 1)
    end
    if more > 0 then GameTooltip:AddLine(L("MAP_MORE", more), 0.6, 0.6, 0.6) end
end

local function addPlaces(places)
    local list, more = Core.Cut(places, Core.MAX_PLACES)
    for _, p in ipairs(list) do GameTooltip:AddDoubleLine(esc(p.text), p.count, 1, 1, 1, 1, 1, 1) end
    if more > 0 then GameTooltip:AddLine(L("MAP_MORE", more), 0.6, 0.6, 0.6) end
end

local function bubbleTip(b)
    local info = mapInfo(b.data.map)
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:SetText(esc(info and info.name or ""))
    if isZone(b.data.map) then addPeople(b.data.places[1].people) else addPlaces(b.data.places) end
    GameTooltip:Show()
end

-- The corner's. Without data, the counts are hidden, or the roster can't be
-- read for now.
local function cornerTip()
    local c = corner.data
    GameTooltip:SetOwner(corner, "ANCHOR_LEFT")
    GameTooltip:SetText(L("MAP_TITLE"))
    if not Live.Ticked() then
        GameTooltip:AddLine(L("MAP_CLICK_SHOW"), 0.1, 1, 0.1)
        return GameTooltip:Show()
    end
    if not c then
        GameTooltip:AddLine(L("MAP_WAITING"), 0.6, 0.6, 0.6)
    elseif c.here then
        addPeople(c.people)
    else
        addPlaces(c.zones)
        if #c.elsewhere > 0 then
            GameTooltip:AddLine(L("MAP_ELSEWHERE"), 1, 0.82, 0)
            addPlaces(c.elsewhere)
        end
        if c.unknown > 0 then GameTooltip:AddDoubleLine(L("MAP_UNKNOWN"), c.unknown, 0.6, 0.6, 0.6, 1, 1, 1) end
    end
    GameTooltip:AddLine(L("MAP_CLICK_HIDE"), 0.1, 1, 0.1)
    GameTooltip:Show()
end

local function tipOwner() return GameTooltip:IsShown() and GameTooltip:GetOwner() or nil end

-- The bubble under the mouse, while the map itself has it: a pin of Blizzard's
-- or of another addon over the bubble keeps its own tooltip.
local function hover()
    local under
    if used > 0 and WorldMapFrame:IsCanvasMouseFocus() then
        for i = 1, used do
            if bubbles[i]:IsMouseOver() then under = bubbles[i] break end
        end
    end
    if under == hovered then return end
    local owner = tipOwner()
    if under then
        if owner and not isBubble[owner] then return end    -- another's tooltip: not taken, looked at again
        bubbleTip(under)
    elseif owner and isBubble[owner] then
        GameTooltip:Hide()
    end
    hovered = under
end

--------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------

local function disc(parent, layer, inset, colour)
    local t = parent:CreateTexture(nil, layer)
    t:SetTexture(DISC)
    t:SetVertexColor(colour[1], colour[2], colour[3], 1)
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", inset, -inset)
    t:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -inset, inset)
    return t
end

local function bubble(i)
    local b = bubbles[i]
    if b then return b end
    b = CreateFrame("Frame", nil, WorldMapFrame:GetCanvas())
    b:EnableMouse(false)
    disc(b, "BACKGROUND", 0, Live.GOLD)
    disc(b, "BORDER", 1.5, Live.DARK)
    b.text = PP.Annuaire.Font(b, "GameFontHighlightSmall", "CENTER")
    b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
    b:Hide()
    bubbles[i], isBubble[b] = b, true
    return b
end

local function buildCorner()
    corner = CreateFrame("Button", nil, WorldMapFrame)
    corner:SetFrameStrata("HIGH")              -- as the map's own buttons over the canvas
    corner:SetPoint("BOTTOMRIGHT", WorldMapFrame:GetCanvasContainer(), "BOTTOMRIGHT", Live.CORNER_X, Live.CORNER_Y)
    corner:SetHeight(22)
    corner.edge = corner:CreateTexture(nil, "BACKGROUND")
    corner.edge:SetAllPoints(corner)
    corner.bg = corner:CreateTexture(nil, "BORDER")
    corner.bg:SetPoint("TOPLEFT", corner, "TOPLEFT", 1, -1)
    corner.bg:SetPoint("BOTTOMRIGHT", corner, "BOTTOMRIGHT", -1, 1)
    corner.bg:SetColorTexture(Live.DARK[1], Live.DARK[2], Live.DARK[3], 1)
    corner.text = PP.Annuaire.Font(corner, "GameFontHighlightSmall", "CENTER")
    corner.text:SetPoint("CENTER", corner, "CENTER", 0, 0)
    local hl = corner:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(corner.bg)
    hl:SetColorTexture(1, 1, 1, 0.12)
    corner:RegisterForClicks("LeftButtonUp")
    corner:SetScript("OnClick", function() PP.Settings.SetGuildMapShown(not Live.Ticked()) end)
    corner:SetScript("OnEnter", cornerTip)
    corner:SetScript("OnLeave", function() if tipOwner() == corner then GameTooltip:Hide() end end)
    corner:Hide()
end

-- Each bubble at its centre on the canvas, at its size on screen whatever the
-- zoom: as Blizzard's ApplyPinPosition, the offsets are in the bubble's own
-- scale, so a new canvas scale sets both again (Codex, F1).
local function place()
    if used == 0 then return end
    local canvas = WorldMapFrame:GetCanvas()
    local s = 1 / WorldMapFrame:GetCanvasScale()
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    for i = 1, used do
        local b = bubbles[i]
        b:SetScale(s)
        b:SetPoint("CENTER", canvas, "TOPLEFT", w * b.x / s, -h * b.y / s)
    end
end

-- The middle of a map on the one shown, or nil: the function may answer
-- nothing, and Zephras Isle on Azeroth isn't measured.
local function centre(map, shown)
    local left, right, top, bottom = C_Map.GetMapRectOnMap(map, shown)
    if not (left and right and top and bottom) or right <= left or bottom <= top then return nil end
    return (left + right) / 2, (top + bottom) / 2
end

-- Every bubble made, not only the `used` ones: an error halfway through a draw
-- leaves some shown and not counted yet (Codex on #175).
local function clearBubbles()
    for _, b in ipairs(bubbles) do b:Hide() end
    used = 0
    local owner = tipOwner()
    if owner and isBubble[owner] then GameTooltip:Hide() end
    hovered = nil
end

local function clear()
    clearBubbles()
    if not corner then return end
    corner.data = nil
    corner:Hide()
    if tipOwner() == corner then GameTooltip:Hide() end
end

local function diameter()
    local w = WorldMapFrame:GetCanvasContainer():GetWidth() or 0
    return math.max(Live.MIN, math.min(Live.MAX, w * Live.SHARE))
end

local function look()
    local canvas = WorldMapFrame:GetCanvas()
    return WorldMapFrame:GetMapID(), WorldMapFrame:GetCanvasScale(), canvas:GetWidth(), canvas:GetHeight(),
        WorldMapFrame:GetCanvasContainer():GetWidth()
end

-- The corner badge: its count `c`; without one, the title, greyed out while
-- the counts are hidden, gold while the roster can't be read. It is the
-- switch, so it stays in both (Codex on #177). Its tooltip, if it's up, follows.
local function badge(c)
    if not corner then buildCorner() end
    corner.data = c
    local on = Live.Ticked()
    local edge = on and Live.GOLD or Live.GREY
    corner.edge:SetColorTexture(edge[1], edge[2], edge[3], 1)
    if c then
        corner.text:SetText(L(c.here and "MAP_HERE" or "MAP_ONLINE", c.count))
    else
        corner.text:SetText(L("MAP_TITLE"))
    end
    local ink = on and 1 or Live.GREY[1]
    corner.text:SetTextColor(ink, ink, ink)
    corner:SetWidth(math.ceil(corner.text:GetStringWidth() or 0) + 16)
    corner:Show()
    if tipOwner() == corner then cornerTip() end
end

local function draw()
    local shown
    shown, last.scale, last.w, last.h, last.room = look()
    last.map = shown
    if not Live.On() or gamepad() then return clear() end
    local rows = Live.Ticked() and PP.Roster.CompleteRows()
    local places = rows and shown and Core.Places(rows, API.PlayerGuid(), mapOf)
    if not places then
        clearBubbles()
        return badge(nil)
    end

    local list, size, n = Core.Bubbles(places, shown, parentOf), diameter(), 0
    local level = WorldMapFrame:GetPinFrameLevelsManager():GetFrameLevelStart(Live.LEVEL) + 1
    for _, data in ipairs(list) do
        local x, y = centre(data.map, shown)
        if x then
            n = n + 1
            local b = bubble(n)
            b.data, b.x, b.y = data, x, y
            b:SetSize(size, size)
            b:SetFrameLevel(level)
            b.text:SetText(data.count)
            b:Show()
        end
    end
    for i = n + 1, used do bubbles[i]:Hide() end
    used = n
    place()

    badge(Core.Corner(places, shown, isZone))
    hovered = false        -- a bubble's tooltip: looked at again, its frame may hold another zone now
end

local function guarded(fn)
    return function()
        local ok, err = pcall(fn)
        if not ok then
            API.Fail("guildmap", err)
            pcall(clear)
        end
    end
end
local drawSafely = guarded(draw)

-- The map opened, or the input style or a setting changed with it open: the
-- roster asked for (not with the gamepad nor while hidden, where nothing is
-- counted), and what it says now.
local function open()
    last.pad = gamepad()
    if not last.pad and Live.Ticked() then PP.Roster.Request() end
    draw()
end
local openSafely = guarded(open)

local onUpdate = guarded(function()
    local map, scale, w, h, room = look()
    if gamepad() ~= last.pad then
        open()
    elseif map ~= last.map or w ~= last.w or h ~= last.h or room ~= last.room then
        draw()
    elseif scale ~= last.scale then
        last.scale = scale
        place()
    end
    hover()
end)

--------------------------------------------------------------------------------
-- The map's menu, the life of the module
--------------------------------------------------------------------------------

-- The map's filter menu: a divider and our tick, added each time it opens.
local function addMenu(_, root)
    if not Live.On() or gamepad() then return end
    root:CreateDivider()
    root:CreateCheckbox(L("MAP_MENU"), Live.Ticked, function() PP.Settings.SetGuildMapShown(not Live.Ticked()) end)
end

local function build()
    watcher = CreateFrame("Frame", nil, WorldMapFrame)
    watcher:Hide()
    watcher:SetScript("OnShow", openSafely)
    watcher:SetScript("OnHide", guarded(clear))
    watcher:SetScript("OnUpdate", onUpdate)
end

-- What the switches, the guild and the language say now, the map open or not.
function Live.Refresh()
    if not rawget(_G, "WorldMapFrame") then return end
    if Live.On() and not menuAdded then
        local menu = rawget(_G, "Menu")
        if type(menu) == "table" and type(menu.ModifyMenu) == "function" then
            menuAdded = true       -- once a session: addMenu adds nothing while off
            local ok, err = pcall(menu.ModifyMenu, Live.MENU, addMenu)
            if not ok then API.Fail("guildmap menu", err) end
        end
    end
    if not Live.On() then
        if watcher then watcher:Hide() end      -- its OnHide clears; with the map closed, it already has
        return
    end
    if not watcher then build() end
    if watcher:IsShown() then
        if watcher:IsVisible() then openSafely() end
    else
        watcher:Show()             -- with the map open, its OnShow draws
    end
end

function Live.Start()
    PP.Roster.OnChange(function(what)
        if what == "same" then return end
        if what == "guild" then
            if watcher then guarded(clear)() end
            return Live.Refresh()
        end
        if watcher and watcher:IsVisible() then drawSafely() end
    end)
    Live.Refresh()
end

Live._test = {
    bubbles = function()
        local out = {}
        for i = 1, used do out[i] = bubbles[i] end
        return out
    end,
    all = function() return bubbles end,
    corner = function() return corner end,
    watcher = function() return watcher end,
}
