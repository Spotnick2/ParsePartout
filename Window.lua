-- Window.lua: ParsePartout's own window, opened with /pp (also /partout and
-- /parsepartout): a native portrait frame (PortraitFrameTemplate) holding the
-- Annuaire's panel, its drawers sliding out past its edge.
--
-- Built on first open, never at load. Movable, its position saved; closed
-- with Esc (UISpecialFrames, which needs a named frame) or its close button.
-- While the panel is in the guild window's tab, it stays there (GuildSpy's way).

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local Window = {}
PP.Window = Window

Window.WIDTH, Window.HEIGHT = 640, 560
Window.MAX_WIDTH, Window.MAX_HEIGHT = 880, 700    -- maximized, within the screen
local FRAME_NAME = "ParsePartoutWindow"
-- The round portrait: a tight square crop of the emblem (Media\Portrait.tga).
Window.PORTRAIT = "Interface\\AddOns\\ParsePartout\\Media\\Portrait"

local frame

local function savedWindow()
    if type(ParsePartoutDB) ~= "table" then return {} end
    if type(ParsePartoutDB.window) ~= "table" then ParsePartoutDB.window = {} end
    return ParsePartoutDB.window
end

local function savePosition()
    local left, top = frame:GetLeft(), frame:GetTop()
    if left and top then
        local w = savedWindow()
        w.x, w.y = left, top
    end
end

-- The window's size, maximized or not (saved). The list's columns follow
-- its width (Annuaire.Columns).
function Window.SetMaximized(on)
    savedWindow().max = on and true or nil
    if not frame then return end
    local w, h = Window.WIDTH, Window.HEIGHT
    if on then
        local sw, sh = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
        w = math.max(Window.WIDTH, math.min(Window.MAX_WIDTH, sw > 0 and sw - 40 or Window.MAX_WIDTH))
        h = math.max(Window.HEIGHT, math.min(Window.MAX_HEIGHT, sh > 0 and sh - 40 or Window.MAX_HEIGHT))
    end
    frame:SetSize(w, h)
end

function Window.IsMaximized() return savedWindow().max == true end

local function build()
    local f, native = API.SafeFrame("Frame", UIParent, "PortraitFrameTemplate", "PortraitContainer", FRAME_NAME)
    f:SetSize(Window.WIDTH, Window.HEIGHT)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePosition() end)
    local pos = type(ParsePartoutDB) == "table" and ParsePartoutDB.window
    if type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number" then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end
    f:Hide()
    table.insert(UISpecialFrames, FRAME_NAME)

    if native and f.SetPortraitToAsset then
        f:SetPortraitToAsset(Window.PORTRAIT)
    else
        -- No portrait frame on this client: a plain dark frame, a title, a close button.
        f.bg = f:CreateTexture(nil, "BACKGROUND")
        f.bg:SetAllPoints(f)
        f.bg:SetColorTexture(0.05, 0.05, 0.06, 0.95)
        f.fallbackTitle = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        f.fallbackTitle:SetPoint("TOP", f, "TOP", 0, -6)
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
        f.CloseButton = close
    end
    f.native = native

    -- Maximize / restore: Blizzard's own button pair, as on the guild window
    -- (Blizzard_Communities/CommunitiesFrame.xml:354), left of the close button.
    local maxMin, templated = API.SafeFrame("Frame", f, "MaximizeMinimizeButtonFrameTemplate", "MaximizeButton")
    if templated and f.CloseButton then
        maxMin:SetPoint("RIGHT", f.CloseButton, "LEFT", 0, 0)
        maxMin:SetOnMaximizedCallback(function() Window.SetMaximized(true) end)
        maxMin:SetOnMinimizedCallback(function() Window.SetMaximized(false) end)
        if Window.IsMaximized() then maxMin:Maximize(true, true) else maxMin:Minimize(true, true) end
        f.MaxMin = maxMin
    else
        maxMin:Hide()
    end

    -- The panel's place: under the title bar, the portrait over its corner.
    local content = CreateFrame("Frame", nil, f)
    content:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -22)
    content:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)
    content:SetFrameLevel(f:GetFrameLevel() + 2)
    f.content = content
    -- Every text re-read on every show: the language can change meanwhile.
    f:SetScript("OnShow", Window.Refresh)
    return f
end

-- The title in the current language; the language setting calls it too.
function Window.Refresh()
    if not frame then return end
    local title = PP.L("ANNUAIRE_TITLE")
    if frame.native and frame.SetTitle then frame:SetTitle(title)
    elseif frame.fallbackTitle then frame.fallbackTitle:SetText(title) end
end

function Window.Get()
    if not frame then
        frame = build()
        Window.SetMaximized(Window.IsMaximized())
    end
    return frame
end

function Window.IsShown()
    return frame ~= nil and frame:IsShown()
end

function Window.Show()
    if PP.GuildTab.IsShown() then return end     -- the panel stays in the guild window's tab
    -- Only in the guild the addon is for. The client may learn the guild
    -- after login: read it again before saying no.
    if not PP.Roster.Home() then PP.Roster.Update() end
    if not PP.Roster.Home() then
        API.Print(PP.L("NOTICE_NOTOURS", PP.Directory.GUILD_NAME))
        return
    end
    local f = Window.Get()
    f:Show()
    PP.Annuaire.Mount(f.content, f.content:GetFrameLevel(), "window", f)
end

function Window.Hide()
    if frame then frame:Hide() end
end

function Window.Toggle()
    if Window.IsShown() then Window.Hide() else Window.Show() end
end

-- Leaving the guild (or joining another) closes the directory.
PP.Roster.OnChange(function(what)
    if what == "guild" and not PP.Roster.Home() then Window.Hide() end
end)

Window._test = { FRAME_NAME = FRAME_NAME, frame = function() return frame end, reset = function() frame = nil end }
