-- PartoutProbe, Groupes.lua: what the guild group board (#6, docs/GROUPES.md)
-- needs to know about the live client, measured rather than assumed. The
-- questions are P1-P11 of the plan; docs/FOREVER-PROBE.md says what each one
-- gates. Four procedures:
--   finder    one client: the group finder at login (P1), class roles (P11),
--             the activities and their names (P9), the loading-screen
--             thumbnails at three UI scales (P9), the alert sounds (P10).
--   onglet    one client: the probe's side tab, page and HIGH band over each
--             Blizzard page (P2), then opening the finder from our code (P3).
--   groupes   the owner's two clients, A runs the panel and B only needs the
--             probe: the group invite from a click (P4), reading the group
--             (P7), the whisper box from a click (P5), B's page while A edits
--             the native listing (P2), how fast a logoff shows (P8).
--   instance  addon messages inside a dungeon, each way and each channel, in
--             and out of combat, and when the lockdown ends (P6, P11).
--
-- PartoutProbe.lua's rules hold: lines go to /fp and the saved log, never to
-- chat (the one chat line is the [Voir] link the owner clicks); the other
-- client's name stays in memory and is logged as a label and a shape. Frame
-- names, client strings (activity names) and our own test values are logged
-- as they are.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local L = NS.lib
local get, secret, plainString, nameShape = L.get, L.secret, L.plainString, L.nameShape
local show = Probe.Show
local function say(msg) Probe:Say("groupes: " .. msg) end

local FINDER = "Blizzard_GroupFinder_VanillaStyle"
local ICON_PP = "Interface\\AddOns\\ParsePartout\\Media\\Logo"
local ICON_ANY = 134400                  -- the question mark, when Parse Partout isn't loaded
local BRONZE = { 0.55, 0.42, 0.24 }      -- V3's thumbnail border
local SCALES = { 1.0, 0.8, 0.64 }        -- the effective UI scales of V3's acceptance
local PER_PAGE = 12                      -- thumbnails a page (V3's visible rows)
local SOUNDS = { 47615, 8960, 888 }      -- group finder application, ready check, GuildSpy's fanfare
local RAID_ID = 839                      -- Molten Core: GetActivityInfoTable on a low character
local LOG_SECRET = 20                    -- secret addon messages logged one by one, then counted

-- The crops tried on the loading screens (texture coordinates, then a 48x28
-- band). P9's screenshots pick one; a per-id override only where one is poor.
local CROPS = {
    { name = "default", l = 0.10, r = 0.90, t = 0.20, b = 0.80 },
    { name = "full width", l = 0, r = 1, t = 0.11, b = 0.89 },
    { name = "tight", l = 0.22, r = 0.78, t = 0.28, b = 0.72 },
}

-- Dungeon (2) and raid (114) activities and their loading screen, from the
-- client tables: GroupFinderActivity.MapID -> Map.LoadingScreenID ->
-- LoadingScreens.NarrowScreenFileDataID (GroupFinderActivity and LoadingScreens
-- 1.60.1.71139, Map 1.60.1.70888). nil: no loading screen (Forever's own
-- instances). { activity id, category, file id }, in the finder's order.
local ART = {
    { 796, 2, 131882 },     -- Wailing Caverns
    { 797, 2, 131868 },     -- Scholomance
    { 798, 2, 131862 },     -- Ragefire Chasm
    { 799, 2, 131833 },     -- Deadmines
    { 800, 2, 131869 },     -- Shadowfang Keep
    { 801, 2, 131823 },     -- Blackfathom Deeps
    { 802, 2, 131870 },     -- Stormwind Stockades
    { 803, 2, 131841 },     -- Gnomeregan
    { 804, 2, 131865 },     -- Razorfen Kraul
    { 805, 2, 131852 },     -- Scarlet Monastery - Graveyard
    { 806, 2, 131864 },     -- Razorfen Downs
    { 807, 2, 131876 },     -- Uldaman
    { 808, 2, 131885 },     -- Zul'Farrak
    { 809, 2, 131850 },     -- Maraudon
    { 810, 2, 131872 },     -- Sunken Temple
    { 811, 2, 131824 },     -- Blackrock Depths
    { 812, 2, 131825 },     -- Lower Blackrock Spire
    { 813, 2, 131835 },     -- Dire Maul (East)
    { 814, 2, 131835 },     -- Dire Maul (West)
    { 815, 2, 131835 },     -- Dire Maul (North)
    { 816, 2, 131871 },     -- Stratholme (Main Gate)
    { 827, 2, 131852 },     -- Scarlet Monastery - Armory
    { 828, 2, 131852 },     -- Scarlet Monastery - Cathedral
    { 829, 2, 131852 },     -- Scarlet Monastery - Library
    { 837, 2, 131825 },     -- Upper Blackrock Spire
    { 1603, 2, 131871 },    -- Stratholme (Service Gate)
    { 1607, 2, 6213069 },   -- Demon Fall Canyon
    { 1693, 2, 6514589 },   -- Karazhan Crypts
    { 1978, 2, nil },       -- The Shaper's Terrace
    { 1979, 2, nil },       -- Blackmaw Hold
    { 1980, 2, nil },       -- Alcaz Prison
    { 1981, 2, nil },       -- Excavation Site: Wetlands
    { 1982, 2, nil },       -- Ruins of Lordaeron
    { 1983, 2, nil },       -- City of Dalaran
    { 1984, 2, nil },       -- Hall of Thanes
    { 1985, 2, nil },       -- The Drowned City
    { 1986, 2, nil },       -- Krol'dok Stronghold
    { 839, 114, 131851 },   -- Molten Core
    { 1604, 114, 131823 },  -- Blackfathom Deeps
    { 1605, 114, 131841 },  -- Gnomeregan
    { 1606, 114, 131872 },  -- Sunken Temple
    { 838, 114, 131863 },   -- Onyxia's Lair
    { 1608, 114, 6213070 }, -- Storm Cliffs
    { 1609, 114, 6213071 }, -- The Tainted Scar
    { 1612, 114, 131863 },  -- Onyxia's Lair
    { 1613, 114, 131851 },  -- Molten Core
    { 836, 114, 131886 },   -- Zul'Gurub
    { 840, 114, 131827 },   -- Blackwing Lair
    { 1611, 114, 6650900 }, -- The Crystal Vale
    { 842, 114, 131818 },   -- Ahn'Qiraj Ruins
    { 843, 114, 131819 },   -- Ahn'Qiraj Temple
    { 1610, 114, 6730949 }, -- Nightmare Grove
    { 1614, 114, 131819 },  -- Ahn'Qiraj Temple
    { 1615, 114, 131818 },  -- Ahn'Qiraj Ruins
    { 841, 114, 131854 },   -- Naxxramas
    { 1710, 114, 6422642 }, -- Scarlet Enclave
}

-- Every GroupFinderActivity id of the client table (1.60.1.71139): their names
-- in this client's language go to PartoutProbeDB.groupes.activities[locale],
-- for the board's data generator (the shared tools have no French names).
local ACTIVITY_IDS = { 796, 797, 798, 799, 800, 801, 802, 803, 804, 805, 806, 807, 808, 809, 810, 811,
    812, 813, 814, 815, 816, 827, 828, 829, 836, 837, 838, 839, 840, 841, 842, 843, 853, 854, 855, 856,
    857, 858, 859, 860, 861, 862, 863, 864, 865, 866, 867, 868, 869, 870, 871, 872, 873, 874, 875, 876,
    877, 878, 879, 880, 881, 882, 883, 884, 885, 886, 887, 888, 889, 890, 919, 920, 921, 922, 923, 924,
    926, 927, 928, 929, 930, 932, 1064, 1603, 1604, 1605, 1606, 1607, 1608, 1609, 1610, 1611, 1612,
    1613, 1614, 1615, 1693, 1710, 1978, 1979, 1980, 1981, 1982, 1983, 1984, 1985, 1986, 1989, 1990,
    1991, 1992, 1995, 1996, 1997 }

-- In-memory state; never saved (the peer's name).
local G = {
    boot = nil,          -- P1: how the finder was found at load
    sel = 0,             -- PanelTemplates_SetTab(LFGParentFrame, n) calls seen
    tabN = nil,          -- the last native selection's tab
    hideWhy = nil,       -- why our page last hid
    focusCleared = 0,    -- covered edit boxes whose focus our page cleared
    whoFocus = 0,        -- Who's search box took the focus while our page showed
    band = {},           -- our band's controls that reacted: edit, enter, check, button, menu
    wheel = 0,
    blocked = 0,         -- ADDON_ACTION_BLOCKED / _FORBIDDEN seen
    openN = 0,           -- opens from our code
    links = 0,           -- clicks on our [Voir] link
    opened = nil,        -- how our page was last shown
    combatOpen = nil,    -- the open attempted in combat: { shown }
    pending = nil,       -- a pending open: { n }
    peer = nil,          -- the other client's name, from its pong (memory only)
    grp = { n = 0 },     -- GROUP_ROSTER_UPDATE since the invite: n, first, last (s after it)
    leader = 0,          -- PARTY_LEADER_CHANGED seen
    invites = 0,         -- PARTY_INVITE_REQUEST seen (client B)
    entry = 0,           -- LFG_LIST_ACTIVE_ENTRY_UPDATE seen
    advert = nil,        -- P8: { at, guid, reads, offlineAt, ppOfflineAt }
    pings = 0,           -- PINGs heard on the test prefix (P6)
    secretAddon = 0,     -- addon messages with a secret value (P6)
    heard = nil,         -- P6, B's pings since the step began: { GUILD, WHISPER, secret }
    pew = nil,           -- the last PLAYER_ENTERING_WORLD (GetTime)
    lockEnded = nil,     -- seconds after it that the chat lockdown ended
    showN = 0,           -- our page shown, hidden, /who results: counters (couverture)
    hideN = 0,
    whoN = 0,
    realShowN = 0,       -- the shipped board's page shown (lister)
    base = {},           -- those counters when a step began
    tally = nil,         -- the clicks of the current step (couverture)
    informN = 0,         -- whispers this client sent (CHAT_MSG_WHISPER_INFORM), counted only
}

local function finder() return get("LFGParentFrame") end
local function baseName(name) return plainString(name) and (name:match("^(.-)%-") or name) or nil end
local function now() return GetTime() end

local function saved()
    local db = rawget(_G, "PartoutProbeDB")
    if type(db) ~= "table" then return nil end
    if type(db.groupes) ~= "table" then db.groupes = {} end
    if type(db.groupes.activities) ~= "table" then db.groupes.activities = {} end
    return db.groupes
end

--------------------------------------------------------------------------------
-- Frames: names, rectangles, what is under the cursor
--------------------------------------------------------------------------------

local mine = setmetatable({}, { __mode = "k" })   -- our test frames -> a label

local function regionName(r)
    if mine[r] then return "ours:" .. mine[r] end
    for _, m in ipairs({ "GetDebugName", "GetName" }) do
        local ok, n = pcall(function() return r[m](r) end)
        if ok and plainString(n) and n ~= "" then return n end
    end
    return "<anonymous>"
end

local function describe(r)
    local s, l = "-", "-"
    pcall(function() s = r:GetFrameStrata() end)
    pcall(function() l = r:GetFrameLevel() end)
    return regionName(r) .. " [" .. tostring(s) .. " " .. tostring(l) .. "]"
end

-- A region's rectangle in the finder's coordinates (its TOPLEFT is 0,0; y
-- goes negative downwards), or nil.
local function rect(r)
    local f = finder()
    if not (f and r) then return nil end
    local ok, q = pcall(function()
        local k = r:GetEffectiveScale() / f:GetEffectiveScale()
        local fl, ft = f:GetLeft(), f:GetTop()
        return { x1 = r:GetLeft() * k - fl, y1 = r:GetTop() * k - ft, x2 = r:GetRight() * k - fl, y2 = r:GetBottom() * k - ft }
    end)
    return ok and q or nil
end

local function rectText(q)
    return q and string.format("x %.0f..%.0f, y %.0f..%.0f", q.x1, q.x2, q.y1, q.y2) or "no rect"
end

local function underCursor(label)
    local ok, list = Probe:Try("GetMouseFoci", get("GetMouseFoci"))
    local parts = {}
    if ok and type(list) == "table" then
        for _, r in ipairs(list) do parts[#parts + 1] = describe(r) end
    end
    local f, pos = finder(), ""
    local cur = get("GetCursorPosition")
    if f and cur then
        local okP, x, y = pcall(cur)
        local okS, s = pcall(function() return f:GetEffectiveScale() end)
        if okP and okS and x then
            pos = string.format(" at finder x %.0f, y %.0f", x / s - f:GetLeft(), y / s - f:GetTop())
        end
    end
    say("under the cursor (" .. label .. ")" .. pos .. ": " .. (#parts > 0 and table.concat(parts, " | ") or "nothing"))
    return #parts
end

-- The windows go away, and what is under the pointer is read a few seconds
-- later: the owner moves the pointer there meanwhile.
local function underLater(label, seconds)
    seconds = seconds or 4
    Probe:HideWindows()
    C_Timer.After(seconds, function()
        local ok, err = pcall(underCursor, label)
        if not ok then say("under the cursor failed: " .. show(err)) end
        Probe:ShowWindows()
    end)
    return "reading in " .. seconds .. " s"
end

--------------------------------------------------------------------------------
-- P1, P11: the finder at login, class roles
--------------------------------------------------------------------------------

local function finderState()
    say("the finder now:")
    Probe:Call("C_AddOns.IsAddOnLoaded(" .. FINDER .. ")", get("C_AddOns.IsAddOnLoaded"), FINDER)
    say("LFGParentFrame " .. (finder() and "present" or "absent") .. "; at load: " .. (G.boot or "not seen"))
    Probe:Call("DoesTemplateExist(LargeSideTabButtonTemplate)", get("DoesTemplateExist"), "LargeSideTabButtonTemplate")
    Probe:Call("DoesTemplateExist(WowStyle1DropdownTemplate)", get("DoesTemplateExist"), "WowStyle1DropdownTemplate")
    Probe:Call("C_LFGList.GetPremadeGroupFinderStyle", get("C_LFGList.GetPremadeGroupFinderStyle"))
    local enum = get("Enum.PremadeGroupFinderStyle")
    if type(enum) == "table" then
        say("Enum.PremadeGroupFinderStyle: Vanilla = " .. show(enum.Vanilla) .. ", Disabled = " .. show(enum.Disabled))
    end
    Probe:Call("C_LFGInfo.CanPlayerUsePremadeGroup", get("C_LFGInfo.CanPlayerUsePremadeGroup"))
    Probe:Call("UnitLevel(player)", get("UnitLevel"), "player")
    Probe:Call("GetBindingKey(TOGGLEGROUPFINDER)", get("GetBindingKey"), "TOGGLEGROUPFINDER")
    return finder() ~= nil
end

local function readRoles(where)
    Probe:Call("UnitClass(player)", get("UnitClass"), "player")
    local r = Probe.Pack(Probe:Try("UnitGetAvailableRoles(player)", get("UnitGetAvailableRoles"), "player"))
    if not r[1] then return false, "UnitGetAvailableRoles failed" end
    local v = {}
    for i = 2, 4 do v[#v + 1] = secret(r[i]) and "<secret>" or show(r[i]) end
    say("roles" .. (where and (" " .. where) or "") .. ": tank " .. v[1] .. ", healer " .. v[2] .. ", dps " .. v[3])
    return true, table.concat(v, " ")
end

--------------------------------------------------------------------------------
-- P9: activities, their names, the loading-screen thumbnails
--------------------------------------------------------------------------------

local function activityName(info)
    if plainString(info.shortName) and info.shortName ~= "" then return info.shortName end
    return plainString(info.fullName) and info.fullName or "?"
end

local function readActivities()
    local _, locale = Probe:Try("GetLocale", get("GetLocale"))
    local _, level = Probe:Try("UnitLevel", get("UnitLevel"), "player")
    say("activities, locale " .. show(locale) .. ", level " .. show(level))
    local info = get("C_LFGList.GetActivityInfoTable")
    local okC, cats = Probe:Try("C_LFGList.GetAvailableCategories", get("C_LFGList.GetAvailableCategories"))
    if okC and type(cats) == "table" then
        local ids = {}
        for _, c in ipairs(cats) do ids[#ids + 1] = show(c) end
        say("categories: " .. table.concat(ids, ", "))
        local catInfo = get("C_LFGList.GetCategoryInfo")
        if catInfo then
            for _, c in ipairs(cats) do Probe:Call("C_LFGList.GetCategoryInfo(" .. show(c) .. ")", catInfo, c) end
        else
            say("C_LFGList.GetCategoryInfo is absent")
        end
    end
    for _, cat in ipairs({ 2, 114 }) do
        local okF, picked = Probe:Try("LFGUtil_GetFilteredActivities(" .. cat .. ")", get("LFGUtil_GetFilteredActivities"), cat)
        local okA, all = Probe:Try("C_LFGList.GetAvailableActivities(" .. cat .. ")", get("C_LFGList.GetAvailableActivities"), cat)
        say(string.format("category %d: %s in the filtered picker, %s available", cat,
            okF and type(picked) == "table" and #picked or "?", okA and type(all) == "table" and #all or "?"))
        for _, id in ipairs(okA and type(all) == "table" and all or {}) do
            local ok, i = pcall(info, id)
            if ok and type(i) == "table" then
                say(string.format("  %s %s: maxNumPlayers %s, minLevel %s, suggested %s-%s", show(id), activityName(i),
                    show(i.maxNumPlayers), show(i.minLevel), show(i.minLevelSuggestion), show(i.maxLevelSuggestion)))
            else
                say("  " .. show(id) .. ": " .. show(i))
            end
        end
    end
    local okR, raid = pcall(info, RAID_ID)
    say("activity " .. RAID_ID .. " at level " .. show(level) .. ": "
        .. (okR and type(raid) == "table" and ("filled, minLevel " .. show(raid.minLevel)) or show(raid)))
    -- The names of every activity of the client table, saved for the generator.
    local db = saved()
    local names, got, missing = {}, 0, 0
    for _, id in ipairs(ACTIVITY_IDS) do
        local ok, i = pcall(info, id)
        if ok and type(i) == "table" and plainString(i.fullName) then
            names[id] = { full = i.fullName, short = plainString(i.shortName) and i.shortName or nil,
                cat = i.categoryID, max = i.maxNumPlayers, minLevel = i.minLevel }
            got = got + 1
        else
            missing = missing + 1
        end
    end
    if db then db.activities[plainString(locale) and locale or "unknown"] = names end
    say(string.format("names of %d activities saved for %s, %d without a name", got, show(locale), missing))
    return got > 0, got .. " named"
end

-- The thumbnails: a frame of the probe's own, 12 rows a page.
local art = { page = 1, scale = 1, crop = 1, frame = nil, rows = {}, watch = nil }

local function artPages() return math.ceil(#ART / PER_PAGE) end

local function artEntries(page)
    local out = {}
    for i = (page - 1) * PER_PAGE + 1, math.min(page * PER_PAGE, #ART) do out[#out + 1] = ART[i] end
    return out
end

-- The frame scale that gives an effective scale, under a parent's.
local function scaleFor(target, parentEffective) return target / parentEffective end

local function onePixel(tex, horizontal)
    local px = get("PixelUtil")
    local set = horizontal and "SetHeight" or "SetWidth"
    if px and px[set] then px[set](tex, 1) else tex[set](tex, 1) end
end

local function newArtRow(parent, i)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(330, 32)
    row:SetPoint("TOPLEFT", 10, -30 - (i - 1) * 34)
    row.thumb = row:CreateTexture(nil, "ARTWORK")
    row.thumb:SetSize(48, 28)
    row.thumb:SetPoint("LEFT", 0, 0)
    for k, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
                         { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local line = row:CreateTexture(nil, "OVERLAY")
        line:SetColorTexture(BRONZE[1], BRONZE[2], BRONZE[3], 1)
        line:SetPoint(p[1], row.thumb, p[1])
        line:SetPoint(p[2], row.thumb, p[2])
        onePixel(line, k <= 2)
    end
    row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", row.thumb, "RIGHT", 8, 0)
    row.text:SetJustifyH("LEFT")
    return row
end

local function artButton(parent, label, x, fn)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(70, 22)
    b:SetPoint("BOTTOMLEFT", x, 8)
    b:SetText(label)
    b:SetScript("OnClick", fn)
    return b
end

local showArtPage

local function buildArt()
    if art.frame then return art.frame end
    local f = CreateFrame("Frame", nil, UIParent)
    mine[f] = "thumbnails"
    f:SetSize(350, 30 + PER_PAGE * 34 + 40)
    f:SetPoint("CENTER", -200, 0)
    f:SetFrameStrata("DIALOG")
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.06, 0.08, 0.95)
    f.title = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 10, -8)
    for i = 1, PER_PAGE do art.rows[i] = newArtRow(f, i) end
    artButton(f, "<", 10, function() showArtPage(art.page - 1) end)
    artButton(f, ">", 85, function() showArtPage(art.page + 1) end)
    artButton(f, "Échelle", 160, function()
        local i = 1
        for k, s in ipairs(SCALES) do if s == art.scale then i = k end end
        art.scale = SCALES[i % #SCALES + 1]
        showArtPage(art.page)
    end)
    artButton(f, "Cadrage", 235, function() art.crop = art.crop % #CROPS + 1; showArtPage(art.page) end)
    -- The longest frame in the second after a page is drawn (a first-show hitch).
    f:SetScript("OnUpdate", function(_, elapsed)
        local w = art.watch
        if not w then return end
        w.longest = math.max(w.longest, elapsed)
        w.left = w.left - elapsed
        if w.left <= 0 then
            art.watch = nil
            local fps = get("GetFramerate")
            say(string.format("art page %d: longest frame in the next second %.1f ms, framerate %s", w.page,
                w.longest * 1000, fps and string.format("%.0f", fps()) or "?"))
        end
    end)
    art.frame = f
    return f
end

showArtPage = function(page)
    local f = buildArt()
    art.page = (page - 1) % artPages() + 1
    local ui = UIParent:GetEffectiveScale()
    f:SetScale(scaleFor(art.scale, ui))
    local clock = get("debugprofilestop")
    local t0 = clock and clock()
    local c = CROPS[art.crop]
    local info = get("C_LFGList.GetActivityInfoTable")
    local entries, withArt = artEntries(art.page), 0
    for i = 1, PER_PAGE do
        local row, e = art.rows[i], entries[i]
        if e then
            local ok, a = pcall(info, e[1])
            local name = ok and type(a) == "table" and activityName(a) or "?"
            if e[3] then
                row.thumb:SetTexture(e[3])
                row.thumb:SetTexCoord(c.l, c.r, c.t, c.b)
                withArt = withArt + 1
            else
                -- A row going back to no art resets its coordinates.
                row.thumb:SetColorTexture(0.3, 0.3, 0.3, 1)
                row.thumb:SetTexCoord(0, 1, 0, 1)
            end
            row.text:SetText(e[1] .. "  " .. name .. "  (" .. (e[3] and tostring(e[3]) or "pas d'écran") .. ")")
            row:Show()
        else
            row:Hide()
        end
    end
    local ms = t0 and (clock() - t0)
    f.title:SetText(string.format("Écrans de chargement %d/%d, échelle %.2f, cadrage %s", art.page, artPages(), art.scale, c.name))
    f:Show()
    art.watch = { page = art.page, left = 1, longest = 0 }
    say(string.format("art page %d/%d: effective scale %.2f (UIParent %.2f), crop %s, %d with a loading screen, set in %s ms",
        art.page, artPages(), art.scale, ui, c.name, withArt, ms and string.format("%.1f", ms) or "?"))
    return true, "page " .. art.page
end

local function artAt(page, scale, crop)
    art.scale = scale or art.scale
    art.crop = crop or art.crop
    return showArtPage(page)
end

local function hideArt() if art.frame then art.frame:Hide() end end

--------------------------------------------------------------------------------
-- P10: the alert sound
--------------------------------------------------------------------------------

local function playSound(id)
    Probe:Call("PlaySound(" .. id .. ", SFX)", get("PlaySound"), id, "SFX")
    return true
end

--------------------------------------------------------------------------------
-- P2: the probe's side tab, its page, and the band at HIGH strata
--------------------------------------------------------------------------------

local ui                                 -- { tab, page, band = { pieces }, controls }

-- The band's pieces around the eye, in the finder's coordinates: right of the
-- eye, and the strip below it (Who's search box starts under the eye's edge).
-- eye: the eye's measured rectangle, or nil (the plan's reading of the XML).
local function bandPiecesFor(width, eye, who)
    local ex, ey = 57, -54
    if eye then ex, ey = math.ceil(eye.x2), math.floor(eye.y2) end
    local left = ex + 1
    if who then left = math.min(left, math.floor(who.x1)) end   -- 2 px of Who's box showed (onglet run)
    local pieces = { { x1 = left, y1 = -21, x2 = width - 2, y2 = -80 } }
    if ey > -80 then pieces[2] = { x1 = 2, y1 = ey - 1, x2 = ex + 1, y2 = -80 } end
    return pieces
end

-- Blizzard's three side tabs, and any other near the finder's right edge
-- (another addon's), each with its rectangle.
local function sideTabs()
    local f = finder()
    if not f then return 0 end
    local fr = rect(f)
    local n = 0
    for _, c in ipairs({ f:GetChildren() }) do
        local q = rect(c)
        if q and fr and math.abs(q.x1 - fr.x2) <= 8 and c:IsShown() then
            n = n + 1
            say("side tab " .. describe(c) .. ": " .. rectText(q))
        end
    end
    return n
end

-- The highest frame level under Blizzard's three pages.
local function topLevel()
    local best, seen = 0, 0
    local function walk(fr, depth)
        seen = seen + 1
        local ok, lvl = pcall(function() return fr:GetFrameLevel() end)
        if ok and type(lvl) == "number" and lvl > best then best = lvl end
        if depth < 8 then for _, c in ipairs({ fr:GetChildren() }) do walk(c, depth + 1) end end
    end
    for _, k in ipairs({ "LFGListingFrame", "LFGBrowseFrame", "LFGWhoListFrame" }) do
        local p = get(k)
        if p then walk(p, 0) end
    end
    return best, seen
end

local function isInside(r, f)
    local p = r
    for _ = 1, 30 do
        if p == nil then return false end
        if p == f then return true end
        local ok, parent = pcall(function() return p:GetParent() end)
        p = ok and parent or nil
    end
    return false
end

local function menuOpen()
    local m = get("Menu.GetManager")
    if not m then return "no menu manager" end
    local ok, open = pcall(function() return m():GetOpenMenu() end)
    if not ok then return "unknown" end
    return open and "a menu is open" or "no menu open"
end

local function checkNative(on)
    local f = finder()
    for _, k in ipairs({ "ListingTab", "BrowsingTab", "WhoListingTab" }) do
        local t = f and f[k]
        if t and t.SetChecked then Probe:Try("SetChecked " .. k, t.SetChecked, t, on) end
    end
end

local function hidePage(why)
    if not (ui and ui.page:IsShown()) then return end
    ui.page:Hide()
    G.hideWhy, G.hideN = why, G.hideN + 1
    if ui.tab and ui.tab.SetChecked then ui.tab:SetChecked(false) end
    say("our page hidden: " .. why)
end

local buildUI

local function showPage(how)
    if not ui then buildUI() end
    if not ui then return false, "no finder to build on" end
    local f = finder()
    if not (f and f:IsShown()) then return false, "the finder isn't shown" end
    local top, seen = topLevel()
    ui.page:SetFrameStrata(f:GetFrameStrata())
    ui.page:SetFrameLevel(math.min(top + 1, 9000))
    for _, piece in ipairs(ui.band) do piece:SetFrameLevel(ui.page:GetFrameLevel() + 2) end
    ui.page:Show()
    G.opened, G.hideWhy, G.showN = how, nil, G.showN + 1
    checkNative(false)
    if ui.tab and ui.tab.SetChecked then ui.tab:SetChecked(true) end
    local focus = get("GetCurrentKeyBoardFocus")
    local okF, fo = pcall(focus or error)
    if okF and fo and not mine[fo] and isInside(fo, f) then
        fo:ClearFocus()
        G.focusCleared = G.focusCleared + 1
        say("cleared the focus of a covered edit box: " .. describe(fo))
    end
    say(string.format("our page shown (%s) over tab %s: level %d (highest under the pages %d, %d frames), %s",
        how, show(G.tabN), ui.page:GetFrameLevel(), top, seen, menuOpen()))
    return true, how
end

local function control(kind)
    G.band[kind] = (G.band[kind] or 0) + 1
    say("our band's " .. kind)
end

local function bandControls(piece, pieceX, pieceY)
    -- Coordinates in the finder's, turned into the piece's.
    local function at(w, x, y) w:SetPoint("TOPLEFT", piece, "TOPLEFT", x - pieceX, y - pieceY) end
    local edit = CreateFrame("EditBox", nil, piece, "InputBoxTemplate")
    mine[edit] = "band edit box"
    edit:SetSize(140, 20)
    at(edit, 66, -36)
    edit:SetAutoFocus(false)
    edit:SetScript("OnTextChanged", function(_, user) if user then control("edit") end end)
    edit:SetScript("OnEnterPressed", function(self) control("enter"); self:ClearFocus() end)
    edit:SetScript("OnEscapePressed", function(self) control("escape"); self:ClearFocus() end)
    local button = CreateFrame("Button", nil, piece, "UIPanelButtonTemplate")
    mine[button] = "band button"
    button:SetSize(80, 22)
    at(button, 214, -35)
    button:SetText("Test")
    button:SetScript("OnClick", function() control("button") end)
    local check = CreateFrame("CheckButton", nil, piece, "UICheckButtonTemplate")
    mine[check] = "band check box"
    check:SetSize(24, 24)
    at(check, 300, -34)
    check:SetScript("OnClick", function() control("check") end)
    local exists = get("DoesTemplateExist")
    local okT, has = pcall(exists or error, "WowStyle1DropdownTemplate")
    if okT and has then
        local okD, dd = Probe:Try("CreateFrame WowStyle1DropdownTemplate", CreateFrame, "DropdownButton", nil, piece,
            "WowStyle1DropdownTemplate")
        if okD and dd then
            mine[dd] = "band dropdown"
            dd:SetWidth(120)
            at(dd, 66, -58)
            Probe:Try("SetDefaultText", dd.SetDefaultText, dd, "Type")
            Probe:Try("SetupMenu", dd.SetupMenu, dd, function(_, root)
                for _, t in ipairs({ "Tous", "Donjons", "Raids" }) do
                    root:CreateButton(t, function() control("menu") end)
                end
            end)
        end
    else
        say("WowStyle1DropdownTemplate: none, no dropdown in the band")
    end
end

buildUI = function()
    if ui then return true, "built" end
    local f = finder()
    if not f then return false, "no LFGParentFrame: open the group finder once" end
    ui = { controls = {} }
    -- The tab: our own LargeSideTabButtonTemplate, our click handler.
    local okT, tab = Probe:Try("CreateFrame LargeSideTabButtonTemplate", CreateFrame, "Frame", nil, f,
        "LargeSideTabButtonTemplate")
    if okT and tab then
        mine[tab] = "tab"
        local loaded = get("C_AddOns.IsAddOnLoaded")
        tab.Icon:SetTexture((loaded and loaded("ParsePartout")) and ICON_PP or ICON_ANY)
        tab.Icon:SetSize(30, 30)
        tab.Icon:SetTexCoord(0.03125, 0.96875, 0.03125, 0.96875)
        tab:EnableMouse(true)
        local who = f.WhoListingTab
        if who then tab:SetPoint("TOPLEFT", who, "BOTTOMLEFT", 0, -2) else tab:SetPoint("TOPLEFT", f, "TOPRIGHT", 0, -200) end
        Probe:Try("SetCustomOnMouseUpHandler", tab.SetCustomOnMouseUpHandler, tab, function(_, button, upInside)
            if button == "LeftButton" and upInside then showPage("our tab") end
        end)
        ui.tab = tab
    end
    -- The page: covers Blizzard's active page, never hides it.
    local page = CreateFrame("Frame", nil, f)
    mine[page] = "page"
    page:SetPoint("TOPLEFT", 2, -21)
    page:SetPoint("BOTTOMRIGHT", -2, 2)
    page:EnableMouse(true)
    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel", function() G.wheel = G.wheel + 1; say("wheel over our page") end)
    local bg = page:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.12, 0.2, 0.97)
    local label = page:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    label:SetPoint("CENTER")
    label:SetText("PartoutProbe : page de test")
    page:Hide()
    ui.page = page
    -- The band: its own frames at HIGH strata, shaped around the eye.
    local eye = rect(get("LFGParentFramePortrait"))
    ui.band = {}
    for i, q in ipairs(bandPiecesFor(f:GetWidth(), eye, rect(get("WhoFrameEditBox")))) do
        local piece = CreateFrame("Frame", nil, page)
        mine[piece] = "band " .. i
        piece:SetFrameStrata("HIGH")
        piece:SetPoint("TOPLEFT", f, "TOPLEFT", q.x1, q.y1)
        piece:SetSize(q.x2 - q.x1, q.y1 - q.y2)
        piece:EnableMouse(true)
        local t = piece:CreateTexture(nil, "BACKGROUND")
        t:SetAllPoints()
        t:SetColorTexture(0.25, 0.1 * i, 0.3, 0.97)
        ui.band[i] = piece
        say("band piece " .. i .. ": " .. rectText(q))
        if i == 1 then bandControls(piece, q.x1, q.y1) end
    end
    -- What sits where, measured.
    say("finder " .. string.format("%.0f x %.0f", f:GetWidth(), f:GetHeight()) .. ", strata " .. show(f:GetFrameStrata())
        .. ", level " .. show(f:GetFrameLevel()))
    say("eye: " .. rectText(eye) .. ", " .. (get("LFGParentFramePortrait") and describe(get("LFGParentFramePortrait")) or "absent"))
    for _, path in ipairs({ "WhoFrameEditBox", "LFGWhoListFrame.WhoSearch", "LFGParentFrame.CloseButton",
                            "LFGParentFrameCloseButton" }) do
        local r = get(path)
        if r then say(path .. ": " .. rectText(rect(r)) .. ", " .. describe(r)) end
    end
    -- Who's search box taking the focus, or its button a click, while ours shows.
    local whoBox = get("WhoFrameEditBox")
    if whoBox and whoBox.HookScript then
        whoBox:HookScript("OnEditFocusGained", function()
            if ui.page:IsShown() then G.whoFocus = G.whoFocus + 1; say("Who's search box took the focus under our page") end
        end)
    end
    local whoButton = get("LFGWhoListFrame.WhoSearch")
    if whoButton and whoButton.HookScript then
        whoButton:HookScript("OnClick", function()
            if ui.page:IsShown() then say("Who's search button got a click under our page") end
        end)
    end
    local tabs = sideTabs()
    return ui.tab ~= nil, tabs .. " side tabs"
end

local function pageOver(n)
    return function()
        if ui and ui.page:IsShown() and G.tabN == n then return true, "our page over tab " .. n end
        return false, "click Blizzard's tab, then the probe's tab"
    end
end

local function hiddenBy(why)
    return function()
        if ui and not ui.page:IsShown() and G.hideWhy == why then return true, "hidden: " .. why end
        return false, "our page still shows"
    end
end

-- The shipped board (#6, PR C): Parse Partout's own page, its band inside it.
-- The lister step measures it rather than the probe's stand-in page.
local function realPage()
    local fn = get("ParsePartout.FinderTab.Page")
    local ok, p = pcall(fn or error)
    return ok and type(p) == "table" and p or nil
end
local function isOurs(focus)
    if mine[focus] then return true end
    local rp = realPage()
    return rp ~= nil and isInside(focus, rp)
end
local function coverShown()
    if ui and ui.page:IsShown() then return true end
    local rp = realPage()
    return rp ~= nil and rp:IsVisible() == true
end
local realHooked = false
local function hookReal()
    if realHooked then return true end
    local on = get("ParsePartout.FinderTab.OnChange")
    if type(on) ~= "function" then return false, "Parse Partout's board isn't loaded" end
    realHooked = true
    on(function(what) if what == "shown" then G.realShowN = G.realShowN + 1 end end)
    return true
end

-- couverture: every wait counts from the step's start, never from an earlier step's state.
local function mark()
    G.base = { show = G.showN, hide = G.hideN, who = G.whoN, wheel = G.wheel, real = G.realShowN }
    return true
end
-- The shipped board shown over Blizzard's tab n since the step began.
local function realOver(n)
    return function()
        local rp = realPage()
        if not rp then return false, "Parse Partout's board isn't loaded: deploy it, then /reload" end
        if rp:IsVisible() and G.realShowN > (G.base.real or 0) and G.tabN == n then
            return true, "the board over tab " .. show(G.tabN)
        end
        return false, "click Blizzard's tab " .. n .. ", then the Guilde tab"
    end
end
local function shownOver(n)
    return function()
        if ui and ui.page:IsShown() and G.showN > (G.base.show or 0) and (n == nil or G.tabN == n) then
            return true, "our page over tab " .. show(G.tabN)
        end
        return false, n and ("click Blizzard's tab " .. n .. ", then the probe's tab") or "waiting for our page"
    end
end
local function hiddenSince(why)
    return function()
        if ui and not ui.page:IsShown() and G.hideN > (G.base.hide or 0) and (why == nil or G.hideWhy == why) then
            return true, "hidden: " .. show(G.hideWhy)
        end
        return false, "our page still shows"
    end
end

-- One click while our page shows, by where it fell (finder coordinates) and
-- which frame took it. Inside the page's area, anything but ours or the eye is
-- a Blizzard control reached through the cover.
local function newTally() return { ours = 0, eye = 0, blizz = 0, outside = 0, keys = 0, names = {} } end
local function tallyClick(t, x, y, w, h, focus)
    if not (x and y and x >= 2 and x <= w - 2 and y <= -21 and y >= 2 - h) then
        t.outside = t.outside + 1
        return "outside"
    end
    if focus and isOurs(focus) then t.ours = t.ours + 1; return "ours" end
    if focus and focus == get("LFGParentFramePortrait") then t.eye = t.eye + 1; return "the eye" end
    t.blizz = t.blizz + 1
    t.names[#t.names + 1] = focus and describe(focus) or "nothing"
    return "Blizzard's"
end
local function coverResult(t)
    if not t then return false, "no clicks recorded" end
    local text = string.format("%d clicks on ours, %d on the eye, %d on Blizzard's%s, %d outside; keyboard focus to Blizzard's %d; wheel %d",
        t.ours, t.eye, t.blizz, #t.names > 0 and (" (" .. table.concat(t.names, ", ") .. ")") or "", t.outside, t.keys,
        G.wheel - (G.base.wheel or G.wheel))
    return t.blizz == 0 and t.keys == 0 and t.ours >= 5, text
end
local function startTally() mark(); G.tally = newTally(); return true end

local function cursorInFinder()
    local f, cur = finder(), get("GetCursorPosition")
    if not (f and cur) then return nil end
    local okP, x, y = pcall(cur)
    local okS, sc = pcall(function() return f:GetEffectiveScale() end)
    if not (okP and okS and x and f:GetLeft()) then return nil end
    return x / sc - f:GetLeft(), y / sc - f:GetTop(), f
end

local watcher
local function recordClick(button)
    local t = G.tally
    if not t then return end
    local x, y, f = cursorInFinder()
    local okF, list = pcall(get("GetMouseFoci") or error)
    local focus = okF and type(list) == "table" and list[1] or nil
    local where = tallyClick(t, x, y, f and f:GetWidth() or 0, f and f:GetHeight() or 0, focus)
    say(string.format("click (%s) at finder x %s, y %s: %s, %s", button, x and string.format("%.0f", x) or "?",
        y and string.format("%.0f", y) or "?", where, focus and describe(focus) or "nothing"))
    C_Timer.After(0.1, function()
        local okK, fo = pcall(get("GetCurrentKeyBoardFocus") or error)
        if okK and fo and not isOurs(fo) and f and isInside(fo, f) then
            t.keys = t.keys + 1
            say("keyboard focus after the click: " .. describe(fo))
        end
    end)
end
local function watchClicks()
    if watcher then return end
    local down = {}
    watcher = CreateFrame("Frame")
    watcher:SetScript("OnUpdate", function()
        local isDown = get("IsMouseButtonDown")
        if not (isDown and coverShown()) then down = {}; return end
        for _, b in ipairs({ "LeftButton", "RightButton" }) do
            local ok, d = pcall(isDown, b)
            d = ok and d == true
            if d and not down[b] then
                local okR, err = pcall(recordClick, b)
                if not okR then say("click watch failed: " .. show(err)) end
            end
            down[b] = d
        end
    end)
end

local function pagesShown()
    local parts = {}
    for _, name in ipairs({ "LFGListingFrame", "LFGBrowseFrame", "LFGWhoListFrame" }) do
        local fr = get(name)
        parts[#parts + 1] = name .. " " .. (fr and show(fr:IsShown()) or "absent")
    end
    local f = finder()
    local text = table.concat(parts, ", ") .. ", selectedTab " .. show(f and f.selectedTab) .. ", ours "
        .. show(ui and ui.page:IsShown())
    say("pages: " .. text)
    C_Timer.After(1, function() say("a second later:"); pcall(function()
        local again = {}
        for _, name in ipairs({ "LFGListingFrame", "LFGBrowseFrame", "LFGWhoListFrame" }) do
            local fr = get(name)
            again[#again + 1] = name .. " " .. (fr and show(fr:IsShown()) or "absent")
        end
        say("pages: " .. table.concat(again, ", "))
    end) end)
    return true, text
end
local function browseState()
    local parts = {}
    for _, path in ipairs({ "LFGBrowseFrame.CategoryDropdown", "LFGBrowseFrame.ActivityDropdown" }) do
        local d = get(path)
        parts[#parts + 1] = path .. (d and (" shown " .. show(d:IsVisible()) .. " " .. rectText(rect(d))) or " absent")
    end
    say("Browse: " .. table.concat(parts, "; "))
    return true, #parts .. " dropdowns read"
end

--------------------------------------------------------------------------------
-- P3: opening the finder from our code
--------------------------------------------------------------------------------

local function inCombat()
    local f = get("InCombatLockdown")
    local ok, v = pcall(f or error)
    return ok and v == true
end

-- What ToggleGroupFinderFrame checks, then ShowUIPanel, then our page a frame
-- later only if the finder shows and no native selection came in between.
local function openFinder(how)
    local f = finder()
    if not f then return false, "no LFGParentFrame" end
    buildUI()   -- the tab is there before the open, as the board's will be after a /reload
    if f:IsShown() then return showPage(how .. ", already open") end
    G.openN = G.openN + 1
    local n, combat = G.openN, inCombat()
    say("open #" .. n .. " (" .. how .. "), in combat " .. show(combat))
    Probe:Call("GetPremadeGroupFinderStyle", get("C_LFGList.GetPremadeGroupFinderStyle"))
    Probe:Call("CanPlayerUsePremadeGroup", get("C_LFGInfo.CanPlayerUsePremadeGroup"))
    local ok, err = Probe:Try("ShowUIPanel(LFGParentFrame)", get("ShowUIPanel"), f)
    local after = G.sel
    say("open #" .. n .. ": ShowUIPanel " .. (ok and "returned" or ("threw " .. show(err))) .. ", finder shown "
        .. show(f:IsShown()) .. ", selections " .. after)
    if combat then G.combatOpen = { shown = f:IsShown() } end
    C_Timer.After(0, function()
        if n ~= G.openN then return say("open #" .. n .. ": superseded") end
        if not f:IsShown() then return say("open #" .. n .. ": the finder isn't shown a frame later") end
        if G.sel ~= after then return say("open #" .. n .. ": a selection since, ours stays hidden") end
        showPage(how)
    end)
    return ok
end

-- The fallback: the owner opens the finder by its key; our page follows the
-- native open's two selections, through a post-hook on LFGVanilla_ShowFrame.
local function pendingOpen()
    buildUI()
    G.openN = G.openN + 1
    G.pending = { n = G.openN }
    local key = get("GetBindingKey")
    local okK, k = pcall(key or error, "TOGGLEGROUPFINDER")
    say("pending open #" .. G.openN .. ": open the finder (key " .. show(okK and k) .. ")")
    return true
end

local function onShowFrame()
    local req = G.pending
    if not req then return end
    G.pending = nil
    local s, f = G.sel, finder()
    C_Timer.After(0, function()
        if req.n ~= G.openN then return say("pending open #" .. req.n .. ": superseded") end
        if not (f and f:IsShown()) then return say("pending open #" .. req.n .. ": the finder isn't shown") end
        if G.sel ~= s then return say("pending open #" .. req.n .. ": a selection since, ours stays hidden") end
        showPage("pending open")
    end)
end

local function printLink()
    L.stimulus("cliquez : |cffe8b03a|Haddon:partoutprobe:groupes|h[Voir]|h|r (test du probe)")
    return "printed"
end

local function setTaintLog(on)
    local db = saved()
    local getC, setC = get("C_CVar.GetCVar"), get("C_CVar.SetCVar")
    if on then
        local okG, prev = pcall(getC or error, "taintLog")
        if db and db.taintPrev == nil then db.taintPrev = okG and prev or "0" end
        return Probe:Try("SetCVar taintLog 1", setC, "taintLog", "1")
    end
    local prev = db and db.taintPrev or "0"
    if db then db.taintPrev = nil end
    return Probe:Try("SetCVar taintLog " .. tostring(prev), setC, "taintLog", prev)
end

--------------------------------------------------------------------------------
-- P4, P5, P7: the group, from client A
--------------------------------------------------------------------------------

local function peerFromPong()
    for _, p in ipairs(L.state.pongs) do
        if p.channel == "GUILD" and p.n == L.state.pingN and plainString(p.from) then
            G.peer = p.from
            return true, "the peer [" .. nameShape(p.from) .. "]"
        end
    end
    return false, "waiting for the other client's pong"
end

local function peerName()
    local row = G.peer and L.rosterRow(baseName(G.peer))
    return row and row.name or baseName(G.peer)
end

local function invitePeer()
    local name = peerName()
    if not name then return false, "no peer: ping first" end
    G.grp = { n = 0, since = now() }
    local ok, err = Probe:Try("C_PartyInfo.InviteUnit(the peer)", get("C_PartyInfo.InviteUnit"), name)
    say("InviteUnit from a click: " .. (ok and "no error" or ("error " .. show(err))))
    return ok
end

local function whisperBox()
    local name = peerName()
    if not name then return false, "no peer: ping first" end
    local ok, err = Probe:Try("ChatFrameUtil.SendTell(the peer)", get("ChatFrameUtil.SendTell"), name)
    say("SendTell from a click: " .. (ok and "no error" or ("error " .. show(err))))
    return ok
end

local function unitCheck(unit)
    local _, guid = Probe:Try("UnitGUID(" .. unit .. ")", get("UnitGUID"), unit)
    local _, name = Probe:Try("GetUnitName(" .. unit .. ", false)", get("GetUnitName"), unit, false)
    local gs = secret(guid) and "<secret>" or (plainString(guid) and "readable" or show(guid))
    local ns = secret(name) and "<secret>" or (plainString(name) and nameShape(name) or show(name))
    local row = plainString(name) and L.rosterRow(name) or nil
    local same = row ~= nil and plainString(guid) and row.guid == guid
    local isPeer = plainString(name) and G.peer ~= nil and baseName(name) == baseName(G.peer)
    say(unit .. ": guid " .. gs .. ", name " .. ns .. (isPeer and " (the peer)" or "") .. ", roster row "
        .. (row and "found" or "none") .. ", same GUID as the roster " .. show(same))
    return same
end

local function groupRead(kind)
    local _, n = Probe:Try("GetNumGroupMembers", get("GetNumGroupMembers"))
    Probe:Call("IsInGroup", get("IsInGroup"))
    Probe:Call("IsInRaid", get("IsInRaid"))
    Probe:Call("UnitIsGroupLeader(player)", get("UnitIsGroupLeader"), "player")
    local g = G.grp
    say(string.format("GROUP_ROSTER_UPDATE: %d since the invite, first %s s, last %s s after it", g.n,
        g.first and string.format("%.1f", g.first) or "-", g.last and string.format("%.1f", g.last) or "-"))
    local same = false
    n = type(n) == "number" and not secret(n) and n or 0
    if kind == "raid" then
        for i = 1, math.min(n, 5) do same = unitCheck("raid" .. i) or same end
    else
        for i = 1, math.max(n - 1, 0) do same = unitCheck("party" .. i) or same end
    end
    return same, n .. " members"
end

local function grouped(want)
    return function()
        local f = get("GetNumGroupMembers")
        local ok, n = pcall(f or error)
        if ok and type(n) == "number" and not secret(n) and n >= want then return true, n .. " in the group" end
        return false, "waiting for the group"
    end
end

--------------------------------------------------------------------------------
-- P2 on client B: the native listing changed by the party leader
--------------------------------------------------------------------------------

local function onEntryUpdate()
    G.entry = G.entry + 1
    local shown = ui and ui.page:IsShown()
    local s = G.sel
    say("LFG_LIST_ACTIVE_ENTRY_UPDATE #" .. G.entry .. ", our page " .. (shown and "shown" or "hidden") .. ", selection #" .. s)
    if not shown then return end
    C_Timer.After(0, function()
        local f, marks = finder(), {}
        for _, k in ipairs({ "ListingTab", "BrowsingTab", "WhoListingTab" }) do
            local t = f and f[k]
            local sel = t and t.SelectedTexture
            local ok, on = pcall(function() return sel:IsShown() end)
            marks[#marks + 1] = k .. " " .. (ok and show(on) or "?")
        end
        say("a frame later: selections " .. (G.sel - s) .. " more, our page " .. (ui.page:IsShown() and "shown" or "hidden")
            .. ", Blizzard's marks: " .. table.concat(marks, ", "))
    end)
end

--------------------------------------------------------------------------------
-- P8: how fast a logoff shows (A); the advert (B)
--------------------------------------------------------------------------------

local function sendAdvert()
    local clock = get("time")
    local t = clock and clock() or 0
    L.sendAddon("AD " .. t, "GUILD")
    say("advert sent; log this character out now")
    return true
end

local function peerOnline(guid)
    local okN, n = Probe:Try("GetNumGuildMembers", get("GetNumGuildMembers"))
    if not okN or type(n) ~= "number" or secret(n) then return "no count" end
    for i = 1, n do
        local r = Probe.Pack(pcall(get("GetGuildRosterInfo"), i))
        if r[1] and plainString(r[18]) and r[18] == guid then
            if secret(r[10]) then return "secret" end
            return r[10] == false and "offline" or (r[10] == true and "online" or show(r[10]))
        end
    end
    return "no row"
end

local function advertHeard(sender)
    local row = L.rosterRow(baseName(sender))
    if not row or not plainString(row.guid) then return say("advert from a sender with no roster row") end
    local spy = get("C_AddOns.IsAddOnLoaded")
    G.advert = { at = now(), guid = row.guid, reads = 0 }
    say("advert from the peer [" .. nameShape(sender) .. "], GuildSpy loaded " .. show(spy and spy("GuildSpy")))
end

local function onRosterRead()
    local a = G.advert
    if not a or a.offlineAt then return end
    a.reads = a.reads + 1
    local state = peerOnline(a.guid)
    say(string.format("roster read %d, %.1f s after the advert: the peer %s", a.reads, now() - a.at, state))
    if state == "offline" then a.offlineAt = now() - a.at end
end

-- Parse Partout's own roster listener, stamped as the board will (#6, 1.4).
local function listenPP()
    local roster = get("ParsePartout.Roster")
    if not (roster and roster.OnChange and roster.ByGuid) then return say("Parse Partout's roster isn't here") end
    roster.OnChange(function(what)
        local a = G.advert
        if what ~= "rows" or not a or a.ppOfflineAt then return end
        local row = roster.ByGuid(a.guid)
        local online = row and row.online
        say(string.format("Parse Partout read, %.1f s after the advert: row %s, online %s", now() - a.at,
            row and "present" or "missing", secret(online) and "<secret>" or show(online)))
        if row and online == false then a.ppOfflineAt = now() - a.at end
    end)
end

--------------------------------------------------------------------------------
-- P6: inside a dungeon
--------------------------------------------------------------------------------

local function lockdown()
    local f = get("C_ChatInfo.InChatMessagingLockdown")
    local ok, v = pcall(f or error)
    if not ok then return nil end
    if secret(v) then return "secret" end
    return v
end

local function lockState()
    say("chat lockdown " .. show(lockdown()) .. ", in combat " .. show(inCombat()))
    Probe:Call("IsInInstance", get("IsInInstance"))
    readRoles("here")
    return true
end

local function pongOn(channel)
    return function()
        for _, p in ipairs(L.state.pongs) do
            if p.channel == channel and p.n == L.state.pingN then return true, "pong on " .. channel end
        end
        return false, "waiting for a pong on " .. channel
    end
end

-- B's two pings, counted from the step's start (its `when` takes the baseline).
-- B's pings since the step began (its `when` starts the record): a readable
-- probe PING from the peer on each channel. Traffic that can't be told apart
-- (a secret value) is counted on its own, as inconclusive, never as B's.
local function heardBase() G.heard = { GUILD = false, WHISPER = false, secret = 0 }; return true end
local function heard()
    local h = G.heard
    if not h then return false, "not started" end
    local detail = "from B: GUILD " .. (h.GUILD and "yes" or "no") .. ", WHISPER " .. (h.WHISPER and "yes" or "no")
        .. "; unidentifiable (secret) " .. h.secret
    return h.GUILD and h.WHISPER, detail
end

local function lockEnd()
    local v = lockdown()
    if v == false then
        G.lockEnded = G.lockEnded or (G.pew and (now() - G.pew))
        return true, "lockdown over" .. (G.lockEnded and string.format(", %.1f s after entering the world", G.lockEnded) or "")
    end
    return false, "lockdown " .. show(v)
end

--------------------------------------------------------------------------------
-- Events and hooks
--------------------------------------------------------------------------------

local function attach()
    if G.hooked or not finder() then return end
    if type(get("PanelTemplates_SetTab")) ~= "function" then return say("no PanelTemplates_SetTab to hook") end
    G.hooked = true
    -- Every native selection; never a method of Blizzard's frames.
    hooksecurefunc("PanelTemplates_SetTab", function(frame, n)
        if frame ~= finder() then return end
        G.sel, G.tabN = G.sel + 1, n
        if ui and ui.page:IsShown() then hidePage("native selection " .. show(n)) end
    end)
    if type(get("LFGVanilla_ShowFrame")) == "function" then hooksecurefunc("LFGVanilla_ShowFrame", onShowFrame) end
    local f = finder()
    f:HookScript("OnHide", function() hidePage("finder hidden") end)
    f:HookScript("OnShow", function()
        local req = G.pending
        if req then
            -- An open that doesn't go through LFGVanilla_ShowFrame (/who) drops it.
            C_Timer.After(0, function()
                if G.pending == req then G.pending = nil; say("pending open dropped: no LFGVanilla_ShowFrame") end
            end)
        end
    end)
    say("hooked the finder (" .. (G.boot or "?") .. ")")
end

local function onAddonMessage(prefix, text, channel, sender)
    if secret(prefix) or secret(text) or secret(channel) or secret(sender) then
        G.secretAddon = G.secretAddon + 1
        if G.heard then G.heard.secret = G.heard.secret + 1 end
        if G.secretAddon <= LOG_SECRET then
            say("ADDON with a secret value: prefix " .. Probe.Shape(prefix) .. ", text " .. Probe.Shape(text)
                .. ", channel " .. Probe.Shape(channel) .. ", sender " .. Probe.Shape(sender))
        end
        return
    end
    if prefix ~= L.PREFIX or not plainString(text) then return end
    if text:match("^PING %d+$") then
        G.pings = G.pings + 1
        local fromPeer = G.peer ~= nil and plainString(sender) and baseName(sender) == baseName(G.peer)
        if G.heard and fromPeer and (channel == "GUILD" or channel == "WHISPER") then G.heard[channel] = true end
    end
    if text:match("^AD %d+$") and plainString(sender) and baseName(sender) ~= baseName(L.playerName()) then
        advertHeard(sender)
    end
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... == FINDER then
            G.boot = "ADDON_LOADED at " .. string.format("%.1f", now())
            attach()
        end
    elseif event == "PLAYER_LOGIN" then
        local loaded = get("C_AddOns.IsAddOnLoaded")
        if not G.boot then
            G.boot = (loaded and loaded(FINDER)) and "already loaded at PLAYER_LOGIN" or "not loaded at PLAYER_LOGIN"
        end
        attach()
        listenPP()
    elseif event == "GROUP_ROSTER_UPDATE" then
        local g = G.grp
        if g.since then
            g.n = g.n + 1
            g.first = g.first or (now() - g.since)
            g.last = now() - g.since
        end
    elseif event == "PARTY_LEADER_CHANGED" then
        G.leader = G.leader + 1
        say("PARTY_LEADER_CHANGED #" .. G.leader)
    elseif event == "PARTY_INVITE_REQUEST" then
        G.invites = G.invites + 1
        say("PARTY_INVITE_REQUEST #" .. G.invites .. ", from " .. Probe.Shape((...)))
    elseif event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" then
        onEntryUpdate()
    elseif event == "GUILD_ROSTER_UPDATE" then
        onRosterRead()
    elseif event == "PLAYER_ENTERING_WORLD" then
        G.pew, G.lockEnded = now(), nil
        say("PLAYER_ENTERING_WORLD, chat lockdown " .. show(lockdown()))
    elseif event == "CHAT_MSG_ADDON" then
        onAddonMessage(...)
    elseif event == "CHAT_MSG_WHISPER_INFORM" then
        G.informN = G.informN + 1   -- counted only: never the text or the name
        say("a whisper left this client (CHAT_MSG_WHISPER_INFORM #" .. G.informN .. ")")
    elseif event == "WHO_LIST_UPDATE" then
        G.whoN = G.whoN + 1
        say("WHO_LIST_UPDATE #" .. G.whoN .. ", our page " .. show(ui ~= nil and ui.page:IsShown()))
    end
end)
Probe:RegisterEvents(events, { "ADDON_LOADED", "PLAYER_LOGIN", "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED",
    "PARTY_INVITE_REQUEST", "LFG_LIST_ACTIVE_ENTRY_UPDATE", "GUILD_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD",
    "CHAT_MSG_ADDON", "WHO_LIST_UPDATE", "CHAT_MSG_WHISPER_INFORM" })

Probe:OnBlocked(function(event, addon, func)
    G.blocked = G.blocked + 1
    say(show(event) .. " #" .. G.blocked .. ": " .. show(addon) .. " " .. show(func))
end)

-- The [Voir] link's click opens the finder on our page (its own owner: the
-- whisper link's callback stays registered).
local registry = get("EventRegistry")
if registry and registry.RegisterCallback then
    Probe:Try("EventRegistry SetItemRef (groupes)", registry.RegisterCallback, registry, "SetItemRef", function(_, link)
        if type(link) ~= "string" or secret(link) or link ~= "addon:partoutprobe:groupes" then return end
        G.links = G.links + 1
        openFinder("link")
    end, G)
end

--------------------------------------------------------------------------------
-- Commands and procedures
--------------------------------------------------------------------------------

Probe:Command("finder", function() finderState() end, "the group finder now: loaded, style, usable (#6 P1)")
Probe:Command("page", function()
    local built, why = buildUI()
    if not built and not ui then return say("page: " .. show(why)) end
    local ok, how = showPage("slash")
    if not ok then say("page: " .. show(how)) end
end, "build (once) and show the probe's tab and page on the open finder (#6 P2)")
Probe:Command("open", function() openFinder("slash") end, "open the finder on the probe's page from a slash command (#6 P3)")
Probe:Command("art", function(args)
    local n = tonumber((args or ""):match("%d+")) or art.page
    artAt(n)
end, "[page]: the loading-screen thumbnails (#6 P9)")
Probe:Command("advert", function() sendAdvert() end, "client B: a timestamped GUILD advert, then log out (#6 P8)")
Probe:Command("lockdown", function() lockState() end, "chat lockdown, combat, instance, class roles (#6 P6)")
Probe:Command("taint", function(args)
    setTaintLog((args or ""):match("on") ~= nil)
end, "on|off: the taint log for the onglet procedure (#6 P3)")

local function playStep(id)
    return { text = "Press Play: sound " .. id .. ".",
        button = "Play", run = function() return playSound(id) end }
end

Probe:Steps("finder", {
    title = "Group board (#6): the finder, roles, activities, thumbnails, sounds",
    rev = 1,
    { text = "Log in a character of Parse Partout (any level: a low one sees Blizzard's level filter).\nThe group finder at login and now.",
      auto = true, run = finderState, check = function() return finder() ~= nil, "LFGParentFrame" end },
    { text = "Your class's roles (UnitGetAvailableRoles).", auto = true, run = function() return readRoles() end },
    { text = "The activities: the filtered picker's, each one's size and levels, and every name in this client's language (saved for the data generator).",
      auto = true, run = readActivities },
    { text = "Press Show: the loading-screen thumbnails, page 1, at UI scale 1.0, default crop.", button = "Show",
      run = function() return artAt(1, 1.0, 1) end, screenshot = "groupes art p1 1.0" },
    { text = "Press Next: page 2.", button = "Next page", run = function() return artAt(2) end, screenshot = "groupes art p2 1.0" },
    { text = "Press Next: page 3.", button = "Next page", run = function() return artAt(3) end, screenshot = "groupes art p3 1.0" },
    { text = "Press Next: page 4.", button = "Next page", run = function() return artAt(4) end, screenshot = "groupes art p4 1.0" },
    { text = "Press Next: page 5.", button = "Next page", run = function() return artAt(5) end, screenshot = "groupes art p5 1.0" },
    { text = "Press Run: page 1 at UI scale 0.8.", button = "0.8", run = function() return artAt(1, 0.8) end,
      screenshot = "groupes art p1 0.8" },
    { text = "Press Run: page 1 at UI scale 0.64.", button = "0.64", run = function() return artAt(1, 0.64) end,
      screenshot = "groupes art p1 0.64" },
    { text = "Press Run: page 1 at 1.0, the full-width crop.", button = "Crop 2", run = function() return artAt(1, 1.0, 2) end,
      screenshot = "groupes art p1 crop full" },
    { text = "Press Run: page 1 at 1.0, the tight crop.", button = "Crop 3", run = function() return artAt(1, 1.0, 3) end,
      screenshot = "groupes art p1 crop tight", leave = hideArt },
    { text = "At 0.64, could you still tell the instances apart by their picture?", ask = true },
    playStep(SOUNDS[1]),
    { text = "Sound " .. SOUNDS[1] .. ": would it suit a new applicant (soft, not alarming)?", ask = true },
    playStep(SOUNDS[2]),
    { text = "Sound " .. SOUNDS[2] .. ": would it suit a new applicant (soft, not alarming)?", ask = true },
    playStep(SOUNDS[3]),
    { text = "Sound " .. SOUNDS[3] .. ": would it suit a new applicant (soft, not alarming)?", ask = true },
    { text = "Type /reload to save the results.", reload = true },
})

Probe:Steps("onglet", {
    title = "Group board (#6): the probe's tab and page over the finder, opening it from code",
    rev = 1,
    { text = "Open the group finder (its key or the micro button), then press Build: the probe's tab appears under Blizzard's three, and the layout is measured.",
      button = "Build", run = buildUI, check = function() return ui ~= nil and ui.tab ~= nil, "our tab" end },
    { text = "Click Blizzard's Lister tab (Lister un groupe), then the probe's tab.", wait = pageOver(1), timeout = 120,
      screenshot = "groupes page over Lister" },
    { text = "Over Lister: click, scroll and type where Blizzard's controls sit under our page.\nDid any of Blizzard's controls react?", ask = true },
    { text = "Click Blizzard's Parcourir tab, then the probe's tab.", wait = pageOver(2), timeout = 120,
      screenshot = "groupes page over Parcourir" },
    { text = "Over Parcourir: click, scroll and type where Blizzard's controls sit.\nDid any of Blizzard's controls react?", ask = true },
    { text = "Click Blizzard's Qui tab, then the probe's tab.", wait = pageOver(3), timeout = 120,
      screenshot = "groupes page over Qui" },
    { text = "Press Under, then within 4 s hold the pointer on the band's edit box (where Who's search box sits).",
      button = "Under", run = function() return underLater("the band's edit box") end },
    { text = "Press Under, then within 4 s hold the pointer on the band's left edge, just under the eye.",
      button = "Under", run = function() return underLater("under the eye") end },
    { text = "Press Under, then within 4 s hold the pointer on the eye's lower right edge.",
      button = "Under", run = function() return underLater("the eye's edge") end },
    { text = "In the band: type in the edit box and press Enter, tick the check box, press Test, open the dropdown and pick an entry.",
      wait = function()
          local need, missing = { "edit", "enter", "check", "button", "menu" }, {}
          for _, k in ipairs(need) do if not G.band[k] then missing[#missing + 1] = k end end
          if #missing == 0 then return true, "all five reacted" end
          return false, "waiting for: " .. table.concat(missing, ", ")
      end, timeout = 180 },
    { text = "Click the band's left edge just under the eye, then press Next.",
      check = function() return G.whoFocus == 0, G.whoFocus .. " focus taken by Who's search box" end },
    { text = "Scroll the mouse wheel over our page.", wait = function() return G.wheel > 0, "waiting for the wheel" end, timeout = 60 },
    { text = "Click the eye (it should animate), then hover the close button (it should light up).\nDid both work?", ask = true },
    { text = "Press Esc once.", wait = function()
          local f = finder()
          return f ~= nil and not f:IsShown(), "waiting for the finder to close"
      end, timeout = 60, check = function() return ui and not ui.page:IsShown(), "our page hidden with it" end },
    { text = "Open the finder, click Blizzard's Qui tab, click in Who's search box (the caret shows), then click the probe's tab.",
      when = function() G.focusBase = G.focusCleared; return true end,
      wait = function() return G.focusCleared > (G.focusBase or 0), "waiting for our page to clear the focus" end, timeout = 120 },
    { text = "Click Parcourir, open one of its dropdowns and leave it open, then type /fp partout page.",
      wait = function() return ui and ui.page:IsShown() and G.opened == "slash", "waiting for /fp partout page" end, timeout = 120 },
    { text = "Can you still pick an entry in Blizzard's open dropdown?", ask = true },
    { text = "Close any dropdown. Now click Blizzard's Parcourir tab: the one selected under our page.",
      wait = hiddenBy("native selection 2"), timeout = 120 },
    { text = "Show our page again (the probe's tab), then type /who 60 (any /who).",
      wait = function()
          if ui and not ui.page:IsShown() and G.hideWhy and G.hideWhy:find("native selection") and G.opened == "our tab" then
              return true, G.hideWhy
          end
          return false, "waiting for the /who"
      end, timeout = 120 },
    { text = "Which Blizzard page shows now: is it Qui (the Who list)?", ask = true },
    { text = "Other side tabs (another addon's) near the finder's edge.", auto = true, run = function() return true, sideTabs() end },
    { text = "Optional (Skip if you have no listing): list a group in Lister, show our page, then delist from the minimap's group-finder eye menu.",
      wait = hiddenBy("native selection 1"), timeout = 180 },
    { text = "Press Taint on: the taint log stays on for the rest of this procedure (Finish turns it off; /fp partout taint off if you stop early).",
      button = "Taint on", run = function() return setTaintLog(true) end },
    { text = "Close the finder, then reload. Don't open the finder before the next step.", reload = true },
    { text = "Press Open: our code opens the finder from this click (a cold first open), then our page.",
      button = "Open", run = function() return openFinder("button, cold") end },
    { text = "Waiting for our page.", wait = function() return ui and ui.page:IsShown(), "waiting" end, timeout = 10 },
    { text = "Now use Blizzard's finder: Parcourir and search, right-click a result, then Lister: list a group and delist it.\nDid any error or \"blocked\" message appear?",
      ask = true, check = function() return G.blocked == 0, G.blocked .. " blocked" end },
    { text = "Close the finder, then press Open again (a warm open).", button = "Open",
      run = function() return openFinder("button, warm") end },
    { text = "Close the finder, then reload.", reload = true },
    { text = "Type /fp partout open (a cold open from a slash command).",
      wait = function() return ui and ui.page:IsShown(), "waiting for /fp partout open" end, timeout = 120 },
    { text = "Use Blizzard's finder again (search, list, delist). Does it all still work?", ask = true,
      check = function() return G.blocked == 0, G.blocked .. " blocked" end },
    { text = "Close the finder. Start a fight (a monster or a training dummy) and, in combat, type /fp partout open.",
      wait = function() return G.combatOpen ~= nil, "waiting for an open in combat" end, timeout = 300,
      check = function() return G.combatOpen and not G.combatOpen.shown, "shown in combat: " .. show(G.combatOpen and G.combatOpen.shown) end },
    { text = "Out of combat, close the finder. Press Pending, then open the finder with its key or the micro button.",
      button = "Pending", run = pendingOpen },
    { text = "Waiting for our page.", wait = function() return ui and ui.page:IsShown() and G.opened == "pending open", "waiting" end, timeout = 120 },
    { text = "Press Link: a [Voir] link is printed in chat. Close the finder, then click [Voir].", button = "Link", run = printLink },
    { text = "Waiting for our page.", wait = function() return ui and ui.page:IsShown() and G.opened == "link", "waiting" end, timeout = 120 },
    { text = "Press Taint off: the taint log goes back as it was.", button = "Taint off", run = function() return setTaintLog(false) end },
    { text = "Type /reload to save the results.", reload = true },
})

-- P2 again, measured click by click: the onglet run asked whether Blizzard's
-- controls reacted, and two of its waits passed on an earlier step's state.
Probe:Steps("couverture", {
    title = "Group board (#6): what our page covers, click by click",
    rev = 1,
    { text = "Open the group finder, click Blizzard's Lister tab, then the probe's tab.",
      when = function() buildUI(); watchClicks(); return mark() end, wait = shownOver(1), timeout = 180 },
    { text = "Click all over our page where Lister's controls sit (its buttons, the bottom row, the edges, the strip under the eye), and scroll. At least five clicks, then press Done.",
      when = startTally, check = function() return coverResult(G.tally) end },
    { text = "Click Blizzard's Parcourir tab, then the probe's tab.", when = mark, wait = shownOver(2), timeout = 180,
      check = browseState },
    { text = "Click all over our page where Parcourir's controls sit (the dropdowns at its top, the list, the buttons at the bottom), and scroll. Then press Done.",
      when = startTally, check = function() return coverResult(G.tally) end },
    { text = "Click Blizzard's Qui tab, then the probe's tab.", when = mark, wait = shownOver(3), timeout = 180 },
    { text = "Click all over our page where the Who page's controls sit: the band where its search box is, just left of the band's edit box, the strip under the eye, the list. Scroll too, then press Done.",
      when = startTally, check = function() return coverResult(G.tally) end },
    { text = "Hover the close button (the X at the top right). Does it light up?", ask = true },
    { text = "Click Blizzard's Parcourir tab, then the probe's tab.", when = mark, wait = shownOver(2), timeout = 180 },
    { text = "Now click Blizzard's Parcourir tab again: the tab already selected under our page.",
      when = mark, wait = hiddenSince("native selection 2"), timeout = 120 },
    { text = "Click the probe's tab again.", when = mark, wait = shownOver(nil), timeout = 120 },
    { text = "Type /who 50 in chat.", when = mark,
      wait = function()
          if G.whoN > (G.base.who or 0) or G.hideN > (G.base.hide or 0) then return true, "who " .. (G.whoN - (G.base.who or 0)) .. ", hidden " .. show(G.hideWhy) end
          return false, "waiting for the /who"
      end, timeout = 120, check = pagesShown, screenshot = "groupes after /who" },
    { text = "Click Parcourir. If a dropdown shows at its top, open it, leave it open and type /fp partout page. Skip if there is none.",
      when = function() mark(); browseState(); return true end, wait = shownOver(nil), timeout = 180,
      check = function() return true, menuOpen() end },
    { text = "Can you still pick an entry in Blizzard's open dropdown? (Skip if you skipped the last step.)", ask = true },
    { text = "Type /reload to save the results.", reload = true },
})

-- P2 over Lister, the gate before the board's panel (#6, PR C): couverture's
-- first step ran over Parcourir (pressed Done by hand), so Lister was never
-- under our page. Since rev 2 it measures the shipped board (PR C), not the
-- probe's stand-in page, and builds no tab of its own: the wait accepts only
-- Parse Partout's page shown over tab 1.
Probe:Steps("lister", {
    title = "Group board (#6): the board over Lister, click by click",
    rev = 2,
    { text = "Open the group finder and click Blizzard's top side tab (List a group). Pick a category there (Dungeons), so its list, its comment box and its buttons show. Then click the Guilde tab (Parse Partout's, under Blizzard's three).\nThis step ends by itself once the board shows over Lister: don't press Done.",
      when = function() watchClicks(); hookReal(); return mark() end, wait = realOver(1), timeout = 300,
      screenshot = "the board over Lister" },
    { text = "Click all over the board where Lister's controls sit: its list, the comment box, the role menu, the buttons at the bottom, the strip under the eye, the edges. Not the board's own buttons (Post a listing, Make myself available). Scroll too. At least eight clicks, then press Done.",
      when = startTally, check = function() return coverResult(G.tally) end },
    { text = "Did any of Lister's controls react under the board (a menu, a check box, a highlight, the comment box taking the keyboard)?", ask = true },
})

Probe:Steps("groupes", {
    title = "Group board (#6): invite, the group, the whisper box, the listing on B, a logoff",
    rev = 1,
    { text = "Both accounts: deploy with -Probe, log in a guild character on each, not in a group, and /reload both.\nThis panel runs on client A; client B only needs the probe. Press Ping.",
      button = "Ping", run = function() return L.ping(nil) end },
    { text = "Waiting for client B's pong.", wait = peerFromPong, timeout = 60 },
    { text = "Press Invite: C_PartyInfo.InviteUnit(B) from this click.", button = "Invite", run = invitePeer },
    { text = "On B: did the game's group invite appear? Accept it.", ask = true },
    { text = "Waiting for the group.", wait = grouped(2), timeout = 120 },
    { text = "Reading the group.", auto = true, run = function() return groupRead("party") end,
      check = function() return G.grp.n > 0, G.grp.n .. " GROUP_ROSTER_UPDATE" end },
    { text = "Press Whisper: ChatFrameUtil.SendTell(B) from this click. Type \"test\" in the box that opens and press Enter.",
      button = "Whisper", run = whisperBox },
    { text = "Did B get the whisper?", ask = true },
    { text = "Now type a whisper to B by hand, and a line in /p (party).\nWere both sent?", ask = true },
    { text = "On B: open the group finder and type /fp partout page (the probe's page shows there).\nOn A: list the group in Lister, then change its comment and update it. Then press Next." },
    { text = "On B: did the probe's page stay up while A changed the listing?", ask = true },
    { text = "On A: delist the group. Then promote B to leader (right-click B's portrait).",
      when = function() G.leaderBase = G.leader; return true end,
      wait = function() return G.leader > (G.leaderBase or 0), "waiting for PARTY_LEADER_CHANGED" end, timeout = 120,
      check = function()
          local ok, v = pcall(get("UnitIsGroupLeader") or error, "player")
          return ok and v == false, "A leader " .. show(ok and v)
      end },
    { text = "On B: promote A back. Then on A: convert the group to a raid (right-click your portrait).",
      wait = function()
          local ok, v = pcall(get("IsInRaid") or error)
          return ok and v == true, "waiting for the raid"
      end, timeout = 180 },
    { text = "Reading the raid.", auto = true, run = function() return groupRead("raid") end },
    { text = "Leave the group.", wait = function()
          local ok, v = pcall(get("IsInGroup") or error)
          return ok and v == false, "waiting"
      end, timeout = 120 },
    { text = "On B: type /fp partout advert, then log B out at once (or exit the game).\nA waits for B's character to read offline in the roster (up to 10 min).",
      wait = function()
          local a = G.advert
          if a and a.offlineAt then return true, string.format("offline %.0f s after the advert", a.offlineAt) end
          return false, a and string.format("advert heard %.0f s ago, %d roster reads", now() - a.at, a.reads) or "waiting for B's advert"
      end, timeout = 660 },
    { text = "Type /reload to save the results (and on B, once logged back in).", reload = true },
})

local function informBase() G.informBase = G.informN; return true end
local function informed()
    if G.informN > (G.informBase or 0) then return true, "a whisper left (CHAT_MSG_WHISPER_INFORM)" end
    return false, "waiting for the whisper to leave"
end

Probe:Steps("instance", {
    title = "Group board (#6): addon messages and the whisper box inside a dungeon",
    rev = 3,
    { text = "Both accounts with the probe, outside. Press Ping: client B is found by its pong.", button = "Ping",
      run = function() return L.ping(nil) end },
    { text = "Waiting for client B's pong.", wait = peerFromPong, timeout = 60 },
    { text = "Press Whisper: the game's chat box opens with a whisper to B (ChatFrameUtil.SendTell). Type test in it and press Enter.",
      button = "Whisper", when = informBase, run = whisperBox },
    { text = "Waiting for the whisper to leave.", wait = informed, timeout = 90 },
    { text = "On A: enter a 5-player dungeon (alone is fine); B stays outside. Then press Read.", button = "Read", run = lockState },
    { text = "Inside: press Whisper, type test in the box and press Enter.", button = "Whisper", when = informBase,
      run = whisperBox },
    { text = "Waiting for the whisper to leave.", wait = informed, timeout = 90 },
    { text = "Press Ping: GUILD, from inside.", button = "Ping guild", run = function() return L.ping(nil) end },
    { text = "Waiting for B's pong (outside to inside).", wait = pongOn("GUILD"), timeout = 20 },
    { text = "Press Ping: WHISPER to B, from inside.", button = "Ping B", run = function() return L.ping(peerName()) end },
    { text = "Waiting for B's pong.", wait = pongOn("WHISPER"), timeout = 20 },
    { text = "On B: type /fp partout ping, then /fp partout ping followed by A's name.", when = heardBase, wait = heard, timeout = 120 },
    { text = "Start a fight inside, and while in combat press Ping.", button = "Ping guild",
      run = function() lockState(); return L.ping(nil) end },
    { text = "Waiting for B's pong.", wait = pongOn("GUILD"), timeout = 20 },
    { text = "Leave the dungeon. This step ends when the chat lockdown ends.", wait = lockEnd, timeout = 300 },
    { text = "Type /reload to save the results (and on B).", reload = true },
})

NS._test.groupes = { G = G, ART = ART, ACTIVITY_IDS = ACTIVITY_IDS, CROPS = CROPS, artEntries = artEntries,
    artPages = artPages, scaleFor = scaleFor, bandPiecesFor = bandPiecesFor, finderState = finderState,
    readRoles = readRoles, readActivities = readActivities, attach = attach, buildUI = buildUI,
    showPage = showPage, openFinder = openFinder, pendingOpen = pendingOpen, peerFromPong = peerFromPong,
    unitCheck = unitCheck, onAddonMessage = onAddonMessage, onRosterRead = onRosterRead,
    setTaintLog = setTaintLog, lockEnd = lockEnd, artAt = artAt, heardBase = heardBase, heard = heard,
    newTally = newTally, tallyClick = tallyClick, coverResult = coverResult, mark = mark, shownOver = shownOver,
    hiddenSince = hiddenSince, mine = mine, hookReal = hookReal, realOver = realOver, coverShown = coverShown }
