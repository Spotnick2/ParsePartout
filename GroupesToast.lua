-- GroupesToast.lua: the toast of "a group was listed" (#75; GroupesNotify.lua
-- decides when). LibGlass's Pearl (the owner's pick on the mockups, 2026-12-04),
-- tinted with the poster's raid team (an alt has its main's); the poster's
-- Armory portrait, round, else the addon's emblem; the instance's thumbnail
-- beside its name; who, their level, the minimum level, the roles sought.
--   - A click on it opens the board at that group (the [Voir] target) and
--     closes it once the finder took the request; refused (combat with the
--     finder closed), the reason is printed and it stays.
--   - A click anywhere else closes it: GLOBAL_MOUSE_DOWN while it shows, and
--     the frame that receives the click (GetMouseFoci) not ours, exactly
--     Blizzard's colour picker (ColorPickerFrame.lua); a window covering it
--     is "elsewhere" too.
--   - No timer. It closes when its listing is no longer one the player would
--     be told about (checked after each redraw and on a click), when the
--     player joins a group, on a reset, or with its setting.
-- Our own frame on UIParent, never anchored to a chat frame (players move
-- them), DIALOG strata; no Blizzard frame written.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local L = function(...) return PP.L(...) end
local Toast = {}
PP.GroupesToast = Toast

Toast.W, Toast.H = 300, 64
Toast.PAD = 10
Toast.FACE = 44                  -- the portrait or the emblem
Toast.THUMB_W, Toast.THUMB_H = 40, 23
Toast.ROLE = 14
Toast.ROLE_SLOT = 34             -- an icon, a two-digit count, a gap
-- From UIParent's bottom left: above the default chat (ChatFrame1 at 32, 95,
-- 120 high, its tabs over it), where Battle.net's toast sits.
Toast.X, Toast.Y = 32, 250
Toast.TINT = 0.30                -- the team's colour on the glass
Toast.EMBLEM = "Interface\\AddOns\\ParsePartout\\Media\\Logo"

local frame
local shown                      -- { token, target } of what it shows, or nil

-- The poster's raid team (Directory.TEAM), from the directory: a main's
-- note, or the team a leader leads; an alt has its main's. Nil without one.
function Toast.TeamOf(guid)
    local model = PP.Roster.Model()
    local p = model and model.personOf and model.personOf[guid]
    local key = p and (p.team or p.leads)
    return key and PP.Directory.TEAM[key] or nil
end

-- The click went to the toast or something inside it.
function Toast.Inside()
    if not frame then return false end
    local foci, includes = rawget(_G, "GetMouseFoci"), rawget(_G, "DoesAncestryIncludeAny")
    if type(foci) ~= "function" or type(includes) ~= "function" then return frame:IsMouseOver() == true end
    local ok, inside = pcall(function() return includes(frame, foci()) end)
    return ok and inside == true
end

local function build()
    if frame then return frame end
    local f = CreateFrame("Button", "ParsePartoutGroupToast", UIParent)
    f:SetSize(Toast.W, Toast.H)
    f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", Toast.X, Toast.Y)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:Hide()
    local g = PP.Glass.Apply(f, "large")
    f.glass = g
    local top = g.top                -- above the rim: LibGlass's frame for content

    local portrait = top:CreateTexture(nil, "ARTWORK")
    portrait:SetSize(Toast.FACE, Toast.FACE)
    portrait:SetPoint("LEFT", f, "LEFT", Toast.PAD, 0)
    pcall(portrait.SetMask, portrait, PP.Armory.MASK)    -- round, as the game's portraits
    f.portrait = portrait
    local emblem = top:CreateTexture(nil, "ARTWORK")
    emblem:SetSize(Toast.FACE, Toast.FACE)
    emblem:SetPoint("LEFT", f, "LEFT", Toast.PAD, 0)
    emblem:SetTexture(Toast.EMBLEM)
    f.emblem = emblem

    local border, art = PP.GroupesPanel.Thumb(top, Toast.THUMB_W, Toast.THUMB_H)
    border:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Toast.PAD, -(Toast.PAD - 1))
    f.thumb = art

    local title = top:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", portrait, "TOPRIGHT", 10, -1)
    title:SetPoint("RIGHT", border, "LEFT", -6, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    f.title = title
    local who = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    who:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
    who:SetPoint("RIGHT", f, "RIGHT", -Toast.PAD, 0)
    who:SetJustifyH("LEFT")
    who:SetWordWrap(false)
    f.who = who
    f.roles = {}
    for i = 1, 3 do
        local icon = top:CreateTexture(nil, "OVERLAY")
        icon:SetSize(Toast.ROLE, Toast.ROLE)
        local count = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        count:SetPoint("LEFT", icon, "RIGHT", 1, 0)
        f.roles[i] = { icon = icon, count = count }
    end
    local hint = top:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -Toast.PAD, Toast.PAD - 1)
    hint:SetJustifyH("RIGHT")
    f.hint = hint

    f:SetScript("OnClick", function() Toast.Click() end)
    f:SetScript("OnEvent", function(self, event)
        if event == "GLOBAL_MOUSE_DOWN" and self:IsShown() and not Toast.Inside() then Toast.Hide() end
    end)
    frame = f
    return f
end

-- Shows listing l (target: its count target, what [Voir] opens); others:
-- how many more were merged into it. Replaces what it showed.
function Toast.Show(l, target, others)
    local f = build()
    local P = PP.GroupesPanel
    shown = { token = target.token, target = target }

    local team = Toast.TeamOf(l.guid)
    if team then
        PP.Glass.SetSurfaceTint(f.glass, team.color[1], team.color[2], team.color[3], Toast.TINT)
    else
        PP.Glass.SetSurfaceTint(f.glass)                  -- Pearl's own
    end

    PP.Armory.Shown()            -- the pack, loaded once out of combat (the Annuaire's path)
    local file = PP.Armory.PortraitFile(l.guid)
    if file then
        f.portrait:SetTexture(file)
        f.portrait:Show()
        f.emblem:Hide()
    else
        f.portrait:Hide()
        f.emblem:Show()
    end

    local a = P.Activity(l.activity)
    f.title:SetText(a and a.name or (type(l.note) == "string" and l.note ~= "" and l.note) or P.KindText(l.kind))
    P.SetArt(f.thumb, l.activity, l.kind, Toast.THUMB_W, Toast.THUMB_H)

    local who = P.Person(PP.GroupesLive.LiveSource, l.guid, l.name)
    local text = who.name
    if who.level then text = text .. " " .. tostring(who.level) end
    if (l.minLevel or 0) > 0 then text = text .. " · " .. L("GROUPS_TOAST_LEVEL", l.minLevel) end
    f.who:SetText(text)

    local x = 0
    for i, r in ipairs(P.ROLES) do
        local slot, n = f.roles[i], l.need and l.need[r] or 0
        if n > 0 then
            P.SetRole(slot.icon, r)
            slot.icon:ClearAllPoints()
            slot.icon:SetPoint("TOPLEFT", f.who, "BOTTOMLEFT", x, -4)
            slot.count:SetText(tostring(n))
            slot.icon:Show()
            slot.count:Show()
            x = x + Toast.ROLE_SLOT
        else
            slot.icon:Hide()
            slot.count:Hide()
        end
    end
    if others == 1 then f.hint:SetText(L("GROUPS_TOAST_MORE1"))
    elseif (others or 0) > 1 then f.hint:SetText(L("GROUPS_TOAST_MORE", others))
    else f.hint:SetText(L("GROUPS_TOAST_CLICK")) end

    f:Show()
    API.RegisterEvents(f, { "GLOBAL_MOUSE_DOWN" })
end

function Toast.Hide()
    shown = nil
    if frame then
        frame:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        frame:Hide()
    end
end

function Toast.Shown() return shown ~= nil and frame ~= nil and frame:IsShown() end

-- Still a listing the player would be told about, on the live board (not
-- the demo's). The board off or another guild empties the count; the
-- toast's own setting closes it at once.
local function valid(count)
    return shown ~= nil and PP.GroupesLive.Source().live and PP.GroupesNotify.Valid(shown.token, count) ~= nil
end

-- After each redraw (GroupesNotify.Flush) and each change of the count.
function Toast.Check()
    if shown and not valid() then Toast.Hide() end
end

-- A click on it: checked again first (a GX can land between two redraws;
-- the recount itself may close it), then the finder at that group; closed
-- once the finder took the request.
function Toast.Click()
    local count = PP.GroupesLive.Recount()
    if not valid(count) then return Toast.Hide() end
    if PP.FinderTab.Open(shown.target) then Toast.Hide() end
end

Toast._test = {
    frame = function() return frame end,
    shown = function() return shown end,
}
