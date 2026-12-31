-- QuickJoinToast.lua: a friend or a guildmate just got listed in the game's
-- group finder (#171, docs/QUICK-JOIN.md section 6): a toast, only after the
-- player's « Activer » (the page asks once) or the option. What is new, and what
-- stays silent, is the core's (QJ.Step); here, when it may show: 5 s after it
-- was first seen, held in combat and loading screens, one a minute, never in
-- a group, in an instance or while the page is open.
--   - Retail's own, over the chat box (QuickJoinToast.xml: its art, its
--     light, its sound): a bar sliding out of Blizzard's social button there,
--     whose own toast is silent with its Quick Join off. The bar is a frame of
--     ours, only anchored to that button (a chat addon may move or skin it).
--     Without the button, ours comes with it, on Blizzard's chat alerts.
--   - Hover it for the group's tooltip; a click opens the page on that group.
--     It leaves by itself after SHOWN s, not under the pointer, or when the
--     group leaves the finder.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local QJ, Live = PP.QuickJoin, PP.QuickJoinLive
local L = function(...) return PP.L(...) end
local Toast = {}
PP.QuickJoinToast = Toast

Toast.GAP = 60              -- s between two toasts
Toast.SHOWN, Toast.IN, Toast.OUT = 10, 0.3, 0.6      -- s: on screen, of which fading in and out
Toast.BUTTON, Toast.W, Toast.H, Toast.TUCK = 32, 301, 32, 13      -- Blizzard's sizes; the bar slides under the button
Toast.X, Toast.Y = 32, 250  -- from UIParent's bottom left, without Blizzard's chat alerts
Toast.SOUND = 79739         -- SOUNDKIT.UI_71_SOCIAL_QUEUEING_TOAST
Toast.ICON = "quickjoin-button-group-up"

local frame
local shown                 -- the group's GUID, nil when no toast
local watch, since          -- QJ.NewWatch while the toast is on; when it was turned on
local lastShown

function Toast.Sound()
    local play = rawget(_G, "PlaySound")
    if type(play) == "function" then pcall(play, Toast.SOUND, "SFX") end
end

local function place()
    local f, bnet, alerts = frame, rawget(_G, "BNToastFrame"), rawget(_G, "ChatAlertFrame")
    local social = rawget(_G, "QuickJoinToastButton")
    if not (type(social) == "table" and social:IsVisible() and social:GetLeft()) then social = nil end
    local right = social ~= nil and social.isOnRight == true       -- the chat's buttons on its right: mirrored
    local side, other, way = right and "RIGHT" or "LEFT", right and "LEFT" or "RIGHT", right and -1 or 1
    f:SetWidth(social and Toast.W or Toast.BUTTON + Toast.W - Toast.TUCK)
    f.bar:ClearAllPoints()
    f.bar:SetPoint(side, f, side, social and 0 or Toast.BUTTON - Toast.TUCK, -1)
    f.bar:SetTexCoord(right and 1 or 0, right and 0 or 1, 0, 1)
    f.text:ClearAllPoints()
    f.text:SetPoint(side, f.bar, side, 18 * way, 2)
    f.button:SetShown(social == nil)
    f:SetFrameStrata(social and social:GetFrameStrata() or "MEDIUM")
    if social then f:SetFrameLevel(math.max(0, social:GetFrameLevel() - 1)) end       -- its end goes under the button
    f:ClearAllPoints()
    if social then
        f:SetPoint(side, social, other, -Toast.TUCK * way, 0)
    elseif type(bnet) == "table" and bnet:IsShown() then
        f:SetPoint("BOTTOMLEFT", bnet, "TOPLEFT", 0, 4)
    elseif type(alerts) == "table" and alerts:GetLeft() then
        f:SetPoint("BOTTOMLEFT", alerts, "BOTTOMLEFT", 0, 0)
    else
        f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", Toast.X, Toast.Y)
    end
end

-- An added light: up, then down; `wide`, it also opens from its middle.
local function flash(tex, peak, up, down, wide)
    tex:SetAlpha(0)
    local g = tex:CreateAnimationGroup()
    local function alpha(from, to, delay, s)
        local a = g:CreateAnimation("Alpha")
        a:SetFromAlpha(from)
        a:SetToAlpha(to)
        a:SetStartDelay(delay)
        a:SetDuration(s)
    end
    alpha(0, peak, 0, up)
    alpha(peak, 0, up, down)
    if wide then
        local a = g:CreateAnimation("Scale")
        a:SetScaleFrom(0, 1)
        a:SetScaleTo(1, 1)
        a:SetDuration(0.6)
    end
    return g
end

local function build()
    if frame then return frame end
    local P = PP.QuickJoinPanel
    local f = CreateFrame("Button", "ParsePartoutQuickJoinToast", UIParent)
    f:SetHeight(Toast.H)
    f:SetClampedToScreen(true)
    f:Hide()
    f.bar = f:CreateTexture(nil, "BACKGROUND")
    f.bar:SetSize(Toast.W, Toast.H)
    if not P.SetAtlas(f.bar, "quickjoin-toast-background") then f.bar:SetColorTexture(0, 0, 0, 0.7) end
    f.text = f:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall2")
    f.text:SetSize(272, 14)
    f.text:SetJustifyH("LEFT")
    f.text:SetWordWrap(false)
    f.text:SetTextColor(0.8, 0.8, 0.8)
    f.line = f:CreateTexture(nil, "OVERLAY")
    f.line:SetSize(287, 23)
    f.line:SetPoint("CENTER", f.bar, "CENTER", 0, 2)
    f.line:SetShown(P.SetAtlas(f.line, "quickjoin-toast-lines"))
    f.button = CreateFrame("Frame", nil, f)        -- ours, when Blizzard's isn't there
    f.button:SetSize(Toast.BUTTON, Toast.BUTTON)
    f.button:SetPoint("LEFT", f, "LEFT", 0, 0)
    f.icon = f.button:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints(f.button)
    if not P.SetAtlas(f.icon, Toast.ICON) then f.icon:SetTexture(P.ICON) end
    f.count = f.button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.count:SetPoint("BOTTOM", f.icon, "BOTTOM", 0, 4)
    f.glow = f.button:CreateTexture(nil, "OVERLAY")
    f.glow:SetAllPoints(f.icon)
    f.glow:SetBlendMode("ADD")
    f.glow:SetShown(P.SetAtlas(f.glow, Toast.ICON))
    f.lights = { flash(f.line, 0.5, 0.4, 0.4, true), flash(f.glow, 1, 0.4, 0.7) }

    f:SetScript("OnClick", function() Toast.Click() end)
    f:SetScript("OnEnter", function(self) P.Tooltip(self) end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:SetScript("OnUpdate", function(self, dt)
        self.age = self.age + dt
        if self:IsMouseOver() then self.age = math.min(self.age, Toast.SHOWN - Toast.OUT) end
        if self.age >= Toast.SHOWN then return Toast.Hide() end
        self:SetAlpha(math.min(1, self.age / Toast.IN, (Toast.SHOWN - self.age) / Toast.OUT))
    end)
    frame = f
    return f
end

-- A group's row, and how many more were waiting with it. Our button's number
-- is every group on the page, as Retail's.
function Toast.Show(row, others)
    local f, P = build(), PP.QuickJoinPanel
    shown, f.row, f.age = row.guid, row, 0
    local parts = { P.Person(QJ.Through(row) or row.known[1]), P.Activity(row) }     -- the others we know: the tooltip
    if P.More(row) ~= "" then parts[2] = parts[2] .. " " .. P.More(row) end
    if others == 1 then parts[3] = P.Grey(L("GROUPS_TOAST_MORE1")) end
    if others > 1 then parts[3] = P.Grey(L("GROUPS_TOAST_MORE", others)) end
    f.text:SetText(table.concat(parts, " · "))
    f.count:SetText(tostring(Live.Count()))
    place()
    f:SetAlpha(0)
    f:Show()
    for _, g in ipairs(f.lights) do
        g:Stop()
        g:Play()
    end
end

function Toast.Hide()
    shown = nil
    if not frame then return end
    if GameTooltip:GetOwner() == frame then GameTooltip:Hide() end
    frame:Hide()
end
function Toast.Shown() return shown ~= nil and frame:IsShown() end

function Toast.Click()
    if shown and PP.QuickJoinPanel.Open(shown) then Toast.Hide() end
end

-- The group still there to join, and the player still alone.
local function check()
    if not shown then return end
    local demo = Live.IsDemo()
    local row = (demo or Live.ToastOn() and not Live.Grouped()) and QJ.Find(Live.Model(), shown)
    if not row then return Toast.Hide() end
    frame.row = row
    frame.count:SetText(tostring(Live.Count()))
end

local function away()
    return Live.Grouped() or IsInInstance() == true or PP.QuickJoinPanel.IsShown()
end

-- After each real read.
local function consider(m)
    if not Live.ToastOn() then return end
    local now = GetTime()
    if not watch then watch, since = QJ.NewWatch(not Live.FromLogin()), now end
    if m.why or m.secret > 0 then return end
    QJ.Step(watch, m, now, math.max(since, Live.Entered()), away())
    if Live.Loading() or PP.API.InCombat() then return end      -- the end of either reads again
    local wait = lastShown and lastShown + Toast.GAP - now or 0
    if wait <= 0 then
        local rows = QJ.Ready(watch, m, now)
        if rows[1] then
            lastShown, wait = now, Toast.GAP
            Toast.Show(rows[1], #rows - 1)
            if PP.db.quickJoinSound then Toast.Sound() end
        end
    end
    local at = QJ.NextDue(watch)
    if at then Live.Wake(math.max(at - now, wait, 0.1)) end
end

Live.OnRead(consider)
Live.OnChange(function()
    if not Live.ToastOn() then watch = nil end      -- on again: what is there then is no news
    check()
end)

Toast._test = { frame = function() return frame end }
