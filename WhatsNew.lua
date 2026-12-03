-- WhatsNew.lua: the Nouveautés / What's new window (#45). The notes are
-- Releases.lua's (ParsePartout.RELEASES, generated from CHANGELOG.md by
-- Tools/releases.lua). It is one of the guild's communications, so the whole
-- window is in their language (PP.LComm: French unless the player chose
-- English), whatever the addon's.
--
-- It opens by itself once after an update, at a quiet moment: the first
-- login with a newer version, never on a fresh install, a downgrade or an
-- unversioned build ("dev"); a dev build with a version (deploy.ps1
-- -Version) opens it but writes nothing. ParsePartoutDB.notesSeen is the newest version
-- whose notes this account has had; an account from before this window
-- (no notesSeen) gets the running release's notes only. Every release past
-- notesSeen, up to the running one, is shown, newest first.
--
-- A quiet moment: WhatsNew.DELAY seconds after the last loading screen ended
-- (a PLAYER_LEAVING_WORLD cancels the wait, the next PLAYER_ENTERING_WORLD
-- starts it again), out of combat, in Parse Partout (the addon stays quiet in
-- any other guild). Until then the notes wait, the whole session if need be;
-- notesSeen is written only when the window opens, so a session without one
-- tries again at the next login. With "Ne plus afficher" (the setting
-- whatsNew off), the update is taken as seen and nothing opens.
--
-- Opened by hand (/pp nouveautes, the options page) it shows the notes still
-- waiting, else the WhatsNew.BY_HAND newest releases up to the running one,
-- anywhere, in or out of the guild.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local Version = PP.Version
local WhatsNew = {}
PP.WhatsNew = WhatsNew

WhatsNew.DELAY = 5
WhatsNew.BY_HAND = 3
WhatsNew.WIDTH, WhatsNew.HEIGHT = 520, 440
local FRAME_NAME = "ParsePartoutWhatsNew"

local function releases() return type(PP.RELEASES) == "table" and PP.RELEASES or {} end

-- The update's notes, decided once at login. `seen` is notesSeen, `cur` the
-- running version, `hadDB` whether ParsePartoutDB existed before this load.
-- Returns the releases to show (newest first) and the notesSeen to write once
-- they're shown; a nil mark writes nothing.
function WhatsNew.Pending(seen, cur, list, hadDB)
    local shown = {}
    if not Version.Parse(cur) then return shown, nil end   -- "dev", an unreadable version
    if not hadDB then return shown, cur end                 -- a fresh install
    if type(seen) ~= "string" or not Version.Parse(seen) then
        for _, r in ipairs(list) do
            if Version.Compare(r.version, cur) == 0 then shown[#shown + 1] = r end
        end
        return shown, cur
    end
    if Version.Compare(seen, cur) ~= -1 then return shown, nil end   -- the same, or a downgrade
    for _, r in ipairs(list) do
        local upTo = Version.Compare(r.version, cur)
        if (upTo == -1 or upTo == 0) and Version.Compare(seen, r.version) == -1 then shown[#shown + 1] = r end
    end
    return shown, cur
end

-- By hand: the BY_HAND newest releases up to the running version (all of
-- them in an unversioned build).
function WhatsNew.Latest(cur, list)
    local out, parsed = {}, Version.Parse(cur)
    for _, r in ipairs(list) do
        if #out >= WhatsNew.BY_HAND then break end
        local upTo = parsed and Version.Compare(r.version, cur)
        if not parsed or upTo == -1 or upTo == 0 then out[#out + 1] = r end
    end
    return out
end

-- The window's text for these releases, in the communications' language.
function WhatsNew.Text(list)
    local lang = PP.Locale.Communications()
    local blocks = {}
    for _, r in ipairs(list) do
        local parts = { "|cffe8b03a" .. PP.LComm("WHATSNEW_VERSION", r.version) .. "|r" }
        for _, note in ipairs(r[lang] or r.fr or {}) do parts[#parts + 1] = note end
        blocks[#blocks + 1] = table.concat(parts, "\n\n")
    end
    return table.concat(blocks, "\n\n\n")
end

--------------------------------------------------------------------------------
-- The window
--------------------------------------------------------------------------------

local frame
local showing = {}   -- the releases the window shows

local function build()
    local f, native = API.SafeFrame("Frame", UIParent, "PortraitFrameTemplate", "PortraitContainer", FRAME_NAME)
    f:SetSize(WhatsNew.WIDTH, WhatsNew.HEIGHT)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:Hide()
    table.insert(UISpecialFrames, FRAME_NAME)

    if native and f.SetPortraitToAsset then
        f:SetPortraitToAsset(PP.Window.PORTRAIT)
    else
        -- No portrait frame on this client: a plain dark frame, a title, a close button (Window.lua's).
        f.bg = f:CreateTexture(nil, "BACKGROUND")
        f.bg:SetAllPoints(f)
        f.bg:SetColorTexture(0.05, 0.05, 0.06, 0.95)
        f.fallbackTitle = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        f.fallbackTitle:SetPoint("TOP", f, "TOP", 0, -6)
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    end
    f.native = native

    -- Beside the portrait, a line; under it, the notes, scrolling.
    f.intro = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    f.intro:SetPoint("TOPLEFT", f, "TOPLEFT", 70, -36)
    f.intro:SetPoint("RIGHT", f, "RIGHT", -16, 0)
    f.intro:SetJustifyH("LEFT")

    local scroll = CreateFrame("ScrollFrame", FRAME_NAME .. "Scroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -70)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -34, 44)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(WhatsNew.WIDTH - 60, 1)
    scroll:SetScrollChild(child)
    f.scroll, f.child = scroll, child
    f.body = child:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    f.body:SetPoint("TOPLEFT", child, "TOPLEFT", 0, 0)
    f.body:SetWidth(WhatsNew.WIDTH - 60)
    f.body:SetJustifyH("LEFT")
    f.body:SetJustifyV("TOP")

    -- The footer: "Ne plus afficher" (the setting whatsNew, the other way
    -- round) and Fermer.
    local box = API.SafeFrame("CheckButton", f, "UICheckButtonTemplate", "text")
    box:SetSize(24, 24)
    box:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 10)
    box:SetScript("OnClick", function(self) PP.Settings.SetWhatsNew(self:GetChecked() ~= true) end)
    f.dontShow = box
    f.dontShowLabel = box.text
    if not box.text then
        f.dontShowLabel = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        f.dontShowLabel:SetPoint("LEFT", box, "RIGHT", 4, 0)
    end

    local close = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    close:SetSize(110, 22)
    close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 12)
    close:SetScript("OnClick", function() f:Hide() end)
    f.close = close

    -- The tick re-read on every show: the setting can change meanwhile.
    f:SetScript("OnShow", WhatsNew.Refresh)
    return f
end

-- The texts and the tick; the setting calls it too.
function WhatsNew.Refresh()
    if not frame then return end
    local title = PP.LComm("WHATSNEW_TITLE")
    if frame.native and frame.SetTitle then frame:SetTitle(title)
    elseif frame.fallbackTitle then frame.fallbackTitle:SetText(title) end
    frame.intro:SetText(PP.LComm("WHATSNEW_INTRO"))
    frame.body:SetText(WhatsNew.Text(showing))
    frame.child:SetHeight(math.max(1, frame.body:GetStringHeight() or 1))
    frame.dontShow:SetChecked(PP.db.whatsNew == false)
    frame.dontShowLabel:SetText(PP.LComm("WHATSNEW_DONT_SHOW"))
    frame.close:SetText(PP.LComm("WHATSNEW_CLOSE"))
end

-- Shows these releases' notes, from the top.
function WhatsNew.Show(list)
    if not frame then frame = build() end
    showing = list
    if frame:IsShown() then WhatsNew.Refresh() else frame:Show() end
    frame.scroll:SetVerticalScroll(0)
end

function WhatsNew.IsShown() return frame ~= nil and frame:IsShown() end

function WhatsNew.Hide() if frame then frame:Hide() end end

--------------------------------------------------------------------------------
-- After an update
--------------------------------------------------------------------------------

local pending        -- { list, mark }: notes waiting for a quiet moment
local wait = 0       -- bumped by each loading screen: an older timer does nothing
local settled = false   -- this world entry's delay has passed

local function consume()
    local p = pending
    pending = nil
    if p.mark then PP.db.notesSeen = p.mark end
    return p
end

-- Every way in (the timer, the end of combat, the guild arriving, the
-- setting) comes through here.
local function attempt()
    if not pending then return end
    if PP.db.whatsNew == false then consume(); return end
    if not settled or InCombatLockdown() or not PP.Roster.Home() then return end
    WhatsNew.Show(consume().list)
end

-- At PLAYER_LOGIN (ParsePartout.lua), once.
function WhatsNew.Start(hadDB)
    local list, mark = WhatsNew.Pending(PP.db.notesSeen, PP.VersionText(), releases(), hadDB)
    if not mark then return end
    -- A dev build with a version (deploy.ps1 -Version 1.2.0 stamps X-Dev: 1)
    -- opens the notes as the release would, to test them, but never writes
    -- notesSeen: the release itself must still find its notes unseen.
    if PP.IsDev() then mark = false end
    if #list == 0 then
        if mark then PP.db.notesSeen = mark end
        return
    end
    pending = { list = list, mark = mark }
    attempt()
end

-- By hand: the notes still waiting if any (they then count as seen), else
-- the latest releases. Writes nothing else.
function WhatsNew.Open()
    if pending then return WhatsNew.Show(consume().list) end
    local list = WhatsNew.Latest(PP.VersionText(), releases())
    if #list == 0 then return API.Print(PP.LComm("WHATSNEW_NONE")) end
    WhatsNew.Show(list)
end

-- The setting changed (PP.Settings.SetWhatsNew): turned off, the notes
-- waiting are taken as seen.
function WhatsNew.SettingChanged()
    attempt()
    WhatsNew.Refresh()
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then
        wait, settled = wait + 1, false
        local mine = wait
        C_Timer.After(WhatsNew.DELAY, function()
            if mine ~= wait then return end
            settled = true
            attempt()
        end)
    elseif event == "PLAYER_LEAVING_WORLD" then
        wait, settled = wait + 1, false
    else   -- PLAYER_REGEN_ENABLED
        attempt()
    end
end)
API.RegisterEvents(events, { "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_REGEN_ENABLED" })

PP.Roster.OnChange(function(what)
    if what == "guild" then attempt() end
end)

WhatsNew._test = {
    FRAME_NAME = FRAME_NAME,
    frame = function() return frame end,
    pending = function() return pending end,
    showing = function() return showing end,
    reset = function()
        pending, settled, showing = nil, false, {}
        if frame then frame:Hide() end
    end,
}
