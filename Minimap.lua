-- Minimap.lua: the minimap button and the addon compartment's entry.
-- Left-click opens what the group board's count announces while there is
-- some (applicants first, then answers, then listings: GroupesLive), else
-- opens or closes the directory's window; Shift-left-click opens Groupes de
-- la guilde; right-click the options page. The count is a number on the
-- button (a font string of ours on LibDBIcon's button) and a tooltip line.
-- GuildSpy's recipe (..\GuildSpy\Minimap.lua): a LibDataBroker launcher shown
-- by LibDBIcon (vendored in Libs\), which gives dragging around the ring,
-- round and square minimaps, and button collectors.
--
-- Its place and whether it shows are LibDBIcon's own table,
-- ParsePartoutDB.minimap ({ hide, minimapPos, ... }): made once by
-- ensureDefaults (ParsePartout.lua) and never replaced, as LibDBIcon keeps a
-- reference to it. Showing or hiding it is a setting:
-- PP.Settings.SetMinimapButton.
--
-- The addon compartment: the TOC's AddonCompartmentFunc* name globals that
-- click and show the tooltip the same way (Blizzard_Minimap's
-- AddonCompartment.lua calls them by name, the addon's name first).
--
-- The launcher's label is the TOC's title without its colour code: a button
-- collector that lists both the minimap button and the compartment entry
-- merges them by that title (Glass MiniMap Bar's Compartment.lua), so the
-- addon shows once.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local L = function(...) return PP.L(...) end
local Button = {}            -- not "Minimap": that is the client's minimap frame
PP.MinimapButton = Button

local NAME = "ParsePartout"
Button.LABEL = "Parse Partout"
Button.ICON = "Interface\\AddOns\\ParsePartout\\Media\\Logo"   -- the TOC's IconTexture
Button.COUNT_FONT = "NumberFontNormal"
local registered = false
local countText              -- the count on the button, ours

local function saved() return PP.db and rawget(PP.db, "minimap") end

function Button.Shown()
    local db = saved()
    return not (db and db.hide)
end

-- Whether there is a button at all (no libraries, or a name already taken: none).
function Button.Available() return registered end

-- Show or hide it to match the setting.
function Button.Apply()
    if not registered then return end
    local icon = LibStub("LibDBIcon-1.0")
    if Button.Shown() then icon:Show(NAME) else icon:Hide(NAME) end
end

-- One click, from the button or the compartment: (the button or the addon's
-- name, then the mouse button).
function Button.Click(_, mouse)
    if mouse == "RightButton" then
        if not PP.Options.Open() then PP.API.Print(L("OPTIONS_PATH")) end
    elseif IsShiftKeyDown() then
        PP.FinderTab.Open()
    elseif not PP.GroupesLive.OpenNew() then
        PP.Window.Toggle()
    end
end

-- The board's count on the button; none at 0 (the board off, outside the
-- guild, nothing new).
function Button.DrawCount()
    if not countText then return end
    local n = PP.GroupesLive.Count().n
    countText:SetText(n > 99 and "99+" or tostring(n))
    countText:SetShown(n > 0)
end
PP.GroupesLive.OnCount(function() Button.DrawCount() end)

-- The title, the guild in numbers (players online, then the directory's
-- footer line) while in Parse Partout (outside it the roster holds no list),
-- and what the clicks do. LibDataBroker displays (bars) show this tooltip too.
-- A newer read that came back incomplete leaves the last complete list (the
-- directory labels it the same way): no online count then, only its numbers
-- and when it was read (Codex, #23).
local HINT = { 0.75, 0.78, 0.85 }
local function tooltip(tip, drag)
    tip:AddLine("|cffe8b03aParse|r Partout")
    local model, stale, at = PP.Roster.Model()
    if model then
        local s = PP.Directory.Stats(model)
        if stale then
            tip:AddLine(L("TIP_STALE", PP.Annuaire.Ago(at)), 1, 0.5, 0.375)
        else
            tip:AddLine(s.online == 1 and L("COUNT_PLAYERS_ONE") or L("COUNT_PLAYERS", s.online), 1, 1, 1)
        end
        tip:AddLine(PP.Annuaire.StatsText(s), 0.8, 0.8, 0.8)
    end
    local n = PP.GroupesLive.Recount().n
    if n > 0 then tip:AddLine(n == 1 and L("TIP_GROUPS_NEW1") or L("TIP_GROUPS_NEWN", n), 1, 0.82, 0) end
    tip:AddLine(L(n > 0 and "TIP_CLICK_LEFT_NEW" or "TIP_CLICK_LEFT"), HINT[1], HINT[2], HINT[3])
    if PP.GroupesLive.On() then tip:AddLine(L("TIP_CLICK_SHIFT"), HINT[1], HINT[2], HINT[3]) end
    tip:AddLine(L("TIP_CLICK_RIGHT"), HINT[1], HINT[2], HINT[3])
    if drag then tip:AddLine(L("TIP_DRAG"), HINT[1], HINT[2], HINT[3]) end
end

-- The TOC's AddonCompartmentFunc*: globals, as the compartment looks them up by name.
ParsePartout_OnAddonCompartmentClick = Button.Click
function ParsePartout_OnAddonCompartmentEnter(_, row)
    GameTooltip:SetOwner(row, "ANCHOR_LEFT")
    tooltip(GameTooltip, false)
    GameTooltip:Show()
end
function ParsePartout_OnAddonCompartmentLeave() GameTooltip:Hide() end

local launcher = {
    type = "launcher",
    label = Button.LABEL,
    icon = Button.ICON,
    OnClick = Button.Click,
    OnTooltipShow = function(tip) tooltip(tip, true) end,
}

-- Called once at PLAYER_LOGIN by ParsePartout.lua, once the saved table exists.
-- LibStub raises an error for a library it hasn't got: no libraries, no
-- button, nothing else breaks.
function Button.Register()
    local ok, ldb = pcall(LibStub, "LibDataBroker-1.1")
    local ok2, icon = pcall(LibStub, "LibDBIcon-1.0")
    if not (ok and ok2) then return end
    -- NewDataObject answers nil for a name already taken (by another addon,
    -- or by this one: a second call registers nothing). No button then.
    local obj = ldb:NewDataObject(NAME, launcher)
    if not obj then return end
    local okReg, err = pcall(icon.Register, icon, NAME, obj, saved())
    registered = okReg
    if not okReg then PP.API.Fail("minimap", err) end
    local okB, button = pcall(icon.GetMinimapButton, icon, NAME)
    if registered and okB and type(button) == "table" and button.CreateFontString then
        countText = button:CreateFontString(nil, "OVERLAY", rawget(_G, Button.COUNT_FONT) and Button.COUNT_FONT or "GameFontHighlight")
        countText:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
        Button.DrawCount()
    end
end

Button._test = { launcher = launcher, tooltip = tooltip, countText = function() return countText end,
                 reset = function() registered, countText = false, nil end }
