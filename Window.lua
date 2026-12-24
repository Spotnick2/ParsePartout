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

-- A tab under a window (PanelTabButtonTemplate), sized to its text: its width.
-- The bank window's are these too.
function Window.TabWidth(btn)
    local resize = rawget(_G, "PanelTemplates_TabResize")
    if type(resize) == "function" and btn.Text then pcall(resize, btn, 0) end
    local w = btn:GetWidth()
    if type(w) ~= "number" or w < 40 then
        local fs = btn:GetFontString()
        w = (fs and fs:GetStringWidth() or 100) + 40
        btn:SetWidth(w)
    end
    return w
end

function Window.SelectTab(btn, on)
    local fn = rawget(_G, on and "PanelTemplates_SelectTab" or "PanelTemplates_DeselectTab")
    if type(fn) == "function" and btn.LeftActive and pcall(fn, btn) then return end
    if on then btn:LockHighlight() else btn:UnlockHighlight() end
end

-- The directory's views (#294, #165): this window's tabs, following its own
-- Annuaire.View; none while there is only the list.
Window.TABS_H = 32          -- below the frame, kept on screen
local function placeTabs()
    local on, x = #PP.Annuaire.Views() > 1, 11
    for i, v in ipairs(PP.Annuaire.VIEWS) do
        local tab, there = frame.tabs[i], on and v.on()
        tab:SetShown(there)
        if there then
            tab:SetText(v.label())
            tab:ClearAllPoints()
            tab:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", x, -30)
            x = x + Window.TabWidth(tab) + 1
            Window.SelectTab(tab, PP.Annuaire.View("window") == v.key)
        end
    end
    frame:SetClampRectInsets(0, 0, 0, on and -Window.TABS_H or 0)
end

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
    f.tabs = {}
    for i, v in ipairs(PP.Annuaire.VIEWS) do
        local tab = CreateFrame("Button", FRAME_NAME .. "Tab" .. i, f, "PanelTabButtonTemplate")
        tab:SetScript("OnClick", function() PP.Annuaire.ShowView(v.key) end)
        if v.tip then
            tab:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(PP.L(v.tip), 1, 1, 1, 1, true)
                GameTooltip:Show()
            end)
            tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        f.tabs[i] = tab
    end
    -- Every text re-read on every show: the language can change meanwhile.
    f:SetScript("OnShow", Window.Refresh)
    return f
end

-- The title and the tabs in the current language; the language setting and a
-- change of view call it too.
function Window.Refresh()
    if not frame then return end
    local title = PP.L("ANNUAIRE_TITLE")
    if frame.native and frame.SetTitle then frame:SetTitle(title)
    elseif frame.fallbackTitle then frame.fallbackTitle:SetText(title) end
    placeTabs()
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
