-- QuickJoinToast.lua: a friend or a guildmate just got listed in the game's
-- group finder, or joined a group listed there that has room (#171, docs/QUICK-JOIN.md section 6): a toast, only after the
-- player's « Activer » (the page asks once) or the option. What is new, and what
-- stays silent, is the core's (QJ.Step); here, when it may show: 5 s after it
-- was first seen, held in combat and loading screens, one a minute, never in
-- a group, in an instance or while the page is open.
--   - Retail's own, over the chat box (QuickJoinToast.xml: its art, its
--     light, its sound): the social button there turns into a group button
--     with the number of groups, a bar beside it, then turns back. Blizzard's
--     own does it no more, its Quick Join off: ours is a frame laid over it
--     while the toast shows, only anchored to it (a chat addon may move or
--     skin it). Without that button, it sits on Blizzard's chat alerts.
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
Toast.SHOWN, Toast.IN, Toast.OUT = 10, 0.4, 0.4      -- s: on screen, of which fading in and out
Toast.BUTTON, Toast.W, Toast.H, Toast.TUCK = 32, 301, 32, 13      -- Blizzard's sizes; the bar's end is under the button
Toast.TEXT = 272
Toast.COVER = 34            -- the button over Blizzard's: a hair larger, so a skin's edge doesn't show
Toast.ABOVE = 20            -- levels over it, a skin's own frames included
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

-- Blizzard's social button when it shows, and Battle.net's toast when it does.
local function around()
    local social, bnet = rawget(_G, "QuickJoinToastButton"), rawget(_G, "BNToastFrame")
    if not (type(social) == "table" and social:IsVisible() and social:GetLeft()) then social = nil end
    if social or not (type(bnet) == "table" and bnet:IsShown()) then bnet = nil end
    return social, bnet
end

local function place()
    local f, alerts = frame, rawget(_G, "ChatAlertFrame")
    local social, bnet = around()
    f.social, f.bnet = social, bnet
    local right = social ~= nil and social.isOnRight == true       -- the chat's buttons on its right: mirrored
    local side, way = right and "RIGHT" or "LEFT", right and -1 or 1
    f.button:SetSize(social and Toast.COVER or Toast.BUTTON, social and Toast.COVER or Toast.BUTTON)
    f.button:ClearAllPoints()
    f.button:SetPoint("CENTER", f, side, Toast.BUTTON / 2 * way, 0)
    f.bar:ClearAllPoints()
    f.bar:SetPoint(side, f, side, (Toast.BUTTON - Toast.TUCK) * way, -1)
    f.bar:SetTexCoord(right and 1 or 0, right and 0 or 1, 0, 1)
    f.text:ClearAllPoints()
    f.text:SetPoint(side, f.bar, side, 18 * way, 2)
    f:SetFrameStrata(social and social:GetFrameStrata() or "MEDIUM")
    if social then f:SetFrameLevel(social:GetFrameLevel() + Toast.ABOVE) end
    f:ClearAllPoints()
    if social then
        f:SetPoint(side, social, "CENTER", -Toast.BUTTON / 2 * way, 0)
    elseif bnet then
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
    f:SetSize(Toast.BUTTON + Toast.W - Toast.TUCK, Toast.H)
    f:SetClampedToScreen(true)
    f.hint = "QUICKJOIN_CLICK"
    f:Hide()
    f.bar = f:CreateTexture(nil, "BACKGROUND")
    f.bar:SetSize(Toast.W, Toast.H)
    if not P.SetAtlas(f.bar, "quickjoin-toast-background") then f.bar:SetColorTexture(0, 0, 0, 0.7) end
    f.text = f:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall2")
    f.text:SetSize(Toast.TEXT, 14)
    f.text:SetJustifyH("LEFT")
    f.text:SetWordWrap(false)
    f.text:SetTextColor(0.8, 0.8, 0.8)
    f.line = f:CreateTexture(nil, "OVERLAY")
    f.line:SetSize(287, 23)
    f.line:SetPoint("CENTER", f.bar, "CENTER", 0, 2)
    f.line:SetShown(P.SetAtlas(f.line, "quickjoin-toast-lines"))
    f.button = CreateFrame("Frame", nil, f)        -- drawn over the bar's end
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
        local social, bnet = around()
        if social ~= self.social or bnet ~= self.bnet then place() end
        local binding = rawget(_G, "KeybindFrames_InQuickKeybindMode")      -- the social button takes its key by the pointer
        self:EnableMouse(not (type(binding) == "function" and binding()))
        P.Tick(self, dt)
        self.age = self.age + dt
        if self:IsMouseOver() then self.age = math.min(self.age, Toast.SHOWN - Toast.OUT) end
        if self.age >= Toast.SHOWN then return Toast.Hide() end
        self:SetAlpha(math.min(1, self.age / Toast.IN, (Toast.SHOWN - self.age) / Toast.OUT))
    end)
    frame = f
    return f
end

local KEYS = { listed = "QUICKJOIN_TOAST", joined = "QUICKJOIN_TOAST_JOINED", ["in"] = "QUICKJOIN_TOAST_IN" }

-- A group's row, and how many more were waiting with it. The button's number
-- is every group on the page, as Retail's. `what`: QJ.Ready's, nil for a group
-- just listed. Only its leader lists it: anyone else named « is in » it.
function Toast.Show(row, others, what)
    local f, P = build(), PP.QuickJoinPanel
    shown, f.row, f.age = row.guid, row, 0
    local kind = what and what.kind or "listed"
    local p = kind == "joined" and QJ.Person(row, what.who) or QJ.Face(row)     -- the others we know: the tooltip
    if kind == "listed" and p.guid ~= row.leaderGuid then kind = "in" end
    local who = P.Person(p)
    local tail = others == 1 and P.Grey(L("GROUPS_TOAST_MORE1")) or others > 1 and P.Grey(L("GROUPS_TOAST_MORE", others)) or P.More(row)
    local key = KEYS[kind]
    local text = row.names[1] and L(key, who, "|cffffffff" .. P.Activity(row) .. "|r") or L(key .. "_BARE", who)
    f.text:SetText(tail ~= "" and text .. " " .. tail or text)
    if (f.text:GetUnboundedStringWidth() or 0) > Toast.TEXT then f.text:SetText(text) end     -- no room: the name and the activity first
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
        local rows, what = QJ.Ready(watch, m, now)
        if rows[1] then
            lastShown, wait = now, Toast.GAP
            Toast.Show(rows[1], #rows - 1, what[rows[1].guid])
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
