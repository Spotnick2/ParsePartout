-- PartoutProbe, Armory.lua: what the Armory data pack (#36, docs/ARMORY.md)
-- needs to know about the live client, measured rather than assumed. One
-- procedure, `armurerie`, on one client, with the dummy pack deployed
-- (Tools/PartoutProbe/dummy_pack.py, then deploy.ps1 -Pack):
--   - the pack's load on demand: its state before, a name that isn't there,
--     the pack disabled, then the load itself, timed and weighed;
--   - the portrait candidates the pack could ship (TGA 64, TGA 64 RLE, BLP 64,
--     TGA 128 padded, TGA 84) against a missing file, square and round;
--   - a portrait on the game's tooltip, inside it and beside it, and what
--     clears the tooltip (OnTooltipCleared on a new owner, ClearLines, Hide);
--   - profession names for any SkillLine id (C_TradeSkillUI);
--   - the player's OWN character: its Armory id (the GUID's last field), its
--     professions as the guild club gives them and as its skills say, to set
--     against the Armory's answer for the same character outside the game.
--
-- PartoutProbe.lua's rules hold: lines go to /fp and the saved log, never to
-- chat. Nothing of another player is read here: the club is read for the
-- player's own GUID only. The pack's data is invented.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local L = NS.lib
local get, secret = L.get, L.secret
local show = Probe.Show
local function say(msg) Probe:Say("armory: " .. msg) end

local PACK = "ParsePartout_Armory"
local MISSING = "ParsePartout_ArmoryZz"         -- a name no addon has
local DIR = "Interface\\AddOns\\" .. PACK .. "\\Portraits\\"
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"   -- Blizzard's round mask (wow-ui-source)
local SHOWN = 64                                 -- the board's cells, in UI units
local TIP = 40                                   -- the portrait's size on the tooltip

-- The candidates, left to right on the board. `used` is the part of the file
-- the picture fills (the 128 holds the 84 px picture in its top-left corner).
local CANDIDATES = {
    { key = "t64", file = "t64.tga", used = 1, what = "TGA 64x64 24-bit" },
    { key = "t64rle", file = "t64rle.tga", used = 1, what = "TGA 64x64 24-bit RLE" },
    { key = "t64blp", file = "b64.blp", used = 1, what = "BLP2 64x64 palettized" },  -- not t64.blp: the client ignores the extension (run #855)
    { key = "t128", file = "t128.tga", used = 84 / 128, what = "TGA 128x128, the 84 px padded" },
    { key = "t84", file = "t84.tga", used = 1, what = "TGA 84x84 (not a power of two)" },
    { key = "none", file = "missing.tga", used = 1, what = "a missing file (the control)" },
}

local obs = {}        -- each step's own observation, cleared at the start
local board, tipTex   -- the frames this procedure makes, made once

local function db()
    PartoutProbeDB.armory = type(PartoutProbeDB.armory) == "table" and PartoutProbeDB.armory or {}
    return PartoutProbeDB.armory
end

-- The Armory's character id: the GUID's last field, in hex (porting guide).
local function armoryId(guid)
    if type(guid) ~= "string" or secret(guid) then return nil end
    local hex = guid:match("^Player%-%d+%-(%x+)$")
    return hex and tonumber(hex, 16) or nil
end

local function addons() return get("C_AddOns") or {} end

--------------------------------------------------------------------------------
-- Load on demand
--------------------------------------------------------------------------------

local function packState(label)
    local A = addons()
    local r = { label = label }
    local ok, name, title, notes, loadable, reason = Probe:Try("GetAddOnInfo", A.GetAddOnInfo, PACK)
    if ok then r.found, r.loadable, r.reason = name ~= nil, loadable, reason end
    local okL, lod = Probe:Try("IsAddOnLoadOnDemand", A.IsAddOnLoadOnDemand, PACK)
    r.lod = okL and lod or nil
    local okD, loadedOrLoading, loaded = Probe:Try("IsAddOnLoaded", A.IsAddOnLoaded, PACK)
    r.loaded = okD and loaded or nil
    r.loading = okD and loadedOrLoading or nil
    local okE, enable = Probe:Try("GetAddOnEnableState", A.GetAddOnEnableState, PACK, UnitName("player"))
    r.enable = okE and enable or nil
    r.data = type(rawget(_G, "ParsePartoutArmoryData")) == "table"
    say(("%s: found %s, loadable %s, reason %s, LoD %s, loaded %s (loading %s), enable state %s, data %s"):format(
        label, show(r.found), show(r.loadable), show(r.reason), show(r.lod), show(r.loaded), show(r.loading),
        show(r.enable), show(r.data)))
    return r
end

local function before()
    obs.before = packState("before any load")
    local r = obs.before
    return r.found and r.lod and not r.loaded and not r.data, r
end

local function loadMissing()
    local ok, loaded, reason = Probe:Try("LoadAddOn(missing)", addons().LoadAddOn, MISSING)
    obs.missing = { ok = ok, loaded = loaded, reason = reason }
    say(("LoadAddOn(%q) -> loaded %s, reason %s"):format(MISSING, show(loaded), show(reason)))
    return ok and not loaded, loaded, reason
end

-- The pack disabled for this character, a load asked, then enabled again.
-- A refusal counts only when the calls themselves ran: the pack really was
-- disabled (state 0) before the load, and enabled again (state > 0) after it.
local function enableState(A, who)
    local ok, state = Probe:Try("GetAddOnEnableState", A.GetAddOnEnableState, PACK, who)
    return ok and type(state) == "number" and state or nil
end

-- The character is the GUID, as Blizzard's AddOn list passes it
-- (Blizzard_AddOnList/AddonList.lua:16): run #855 passed UnitName, the state
-- stayed 2 and the "refused" load loaded the pack. A load is asked only once
-- the state reads 0, so a failed disable never spends the next step's first load.
local function loadDisabled()
    local A, who = addons(), UnitGUID("player")
    local okOff = Probe:Try("DisableAddOn", A.DisableAddOn, PACK, who)
    local stateOff = enableState(A, who)
    local ok, loaded, reason = false, nil, nil
    if stateOff == 0 then
        ok, loaded, reason = Probe:Try("LoadAddOn(disabled)", A.LoadAddOn, PACK)
    else
        say(("not disabled (enable state %s): no load asked"):format(show(stateOff)))
    end
    local okOn = Probe:Try("EnableAddOn", A.EnableAddOn, PACK, who)
    local stateOn = enableState(A, who)
    local r = { ok = ok, loaded = loaded, reason = reason, off = stateOff, on = stateOn,
        data = type(rawget(_G, "ParsePartoutArmoryData")) == "table" }
    r.valid = okOff and okOn and ok and stateOff == 0 and (stateOn or 0) > 0
    obs.disabled = r
    say(("disabled (enable state %s): LoadAddOn -> loaded %s, reason %s, data %s; enabled again: state %s%s"):format(
        show(stateOff), show(loaded), show(reason), show(r.data), show(stateOn),
        r.valid and "" or " (NOT A MEASUREMENT: a call failed or the state didn't change)"))
    return r.valid and not loaded and not r.data, loaded, reason
end

local function countChars(d)
    local chars, recipes = 0, 0
    for _, c in pairs(d.chars or {}) do
        chars = chars + 1
        for _, p in ipairs(c.p or {}) do recipes = recipes + #(p[4] or {}) end
    end
    return chars, recipes
end

local function loadPack()
    if InCombatLockdown() then say("load: in combat, not tried"); return nil, "in combat" end
    local A = addons()
    local update, usage = get("UpdateAddOnMemoryUsage"), get("GetAddOnMemoryUsage")
    -- Run #855 timed a pack already loaded (0.2 ms): only a first load is a measurement.
    local okB, _, loadedBefore = Probe:Try("IsAddOnLoaded", A.IsAddOnLoaded, PACK)
    local fresh = okB and not loadedBefore and type(rawget(_G, "ParsePartoutArmoryData")) ~= "table"
    local t0 = debugprofilestop()
    local ok, loaded, reason = Probe:Try("LoadAddOn", A.LoadAddOn, PACK)
    local ms = debugprofilestop() - t0
    local kb, kbGC
    if update and usage then
        update(); kb = usage(PACK)
        -- What stays once the load's garbage is collected (run #855: 3576 KB before).
        if Probe:Try("collectgarbage", collectgarbage, "collect") then update(); kbGC = usage(PACK) end
    end
    local d = rawget(_G, "ParsePartoutArmoryData")
    local chars, recipes = 0, 0
    if type(d) == "table" then chars, recipes = countChars(d) end
    obs.load = { loaded = loaded, reason = reason, ms = ms, kb = kb, kbGC = kbGC, fresh = fresh,
        chars = chars, recipes = recipes, format = type(d) == "table" and d.format or nil }
    say(("LoadAddOn -> loaded %s, reason %s, %.1f ms%s, %s KB (%s KB after a collect); data: format %s, %d characters, %d recipes"):format(
        show(loaded), show(reason), ms, fresh and "" or " (NOT A FIRST LOAD)", show(kb and math.floor(kb)),
        show(kbGC and math.floor(kbGC)), show(obs.load.format), chars, recipes))
    local again = Probe.Pack(Probe:Try("LoadAddOn(again)", A.LoadAddOn, PACK))
    say("LoadAddOn again -> " .. show(again[2]) .. ", " .. show(again[3]))
    local after = packState("after the load")
    db().load = obs.load
    return fresh and ok and loaded == true and chars > 0 and after.loaded == true, obs.load
end

--------------------------------------------------------------------------------
-- Portraits
--------------------------------------------------------------------------------

local function cell(parent, c, x, y, round)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(SHOWN, SHOWN)
    t:SetPoint("TOPLEFT", x, y)
    local r = Probe.Pack(t:SetTexture(DIR .. c.file))
    t:SetTexCoord(0, c.used, 0, c.used)
    if round then
        local okM = Probe:Try("SetMask", t.SetMask, t, MASK)
        if not okM then say("SetMask failed on " .. c.key) end
    end
    return t, r
end

local function buildBoard()
    if board then return board end
    board = CreateFrame("Frame", nil, UIParent)
    board:SetSize(#CANDIDATES * (SHOWN + 16) + 16, 2 * SHOWN + 64)
    board:SetPoint("CENTER")
    board:SetFrameStrata("DIALOG")
    local bg = board:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.1, 0.1, 0.1, 0.95)
    board.cells = {}
    for i, c in ipairs(CANDIDATES) do
        local x = 16 + (i - 1) * (SHOWN + 16)
        local sq, ret = cell(board, c, x, -16, false)
        local rd = cell(board, c, x, -32 - SHOWN, true)
        local fs = board:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("TOP", sq, "BOTTOM", 0, -SHOWN - 20)
        fs:SetText(tostring(i))
        board.cells[i] = { square = sq, round = rd, set = ret }
    end
    return board
end

-- What the client says about each texture once it had a frame to load them.
local function readBoard()
    local out = {}
    for i, c in ipairs(CANDIDATES) do
        local t = board.cells[i].square
        local path = t.GetTextureFilePath and select(2, Probe:Try("GetTextureFilePath", t.GetTextureFilePath, t))
        local id = t.GetTextureFileID and select(2, Probe:Try("GetTextureFileID", t.GetTextureFileID, t))
        local loadedObj = t.IsObjectLoaded and select(2, Probe:Try("IsObjectLoaded", t.IsObjectLoaded, t))
        local set = board.cells[i].set
        out[c.key] = { set = set[1], path = path, id = id, loaded = loadedObj }
        say(("%d %s (%s): SetTexture -> %s; file path %s, file id %s, IsObjectLoaded %s"):format(
            i, c.key, c.what, show(set[1]), show(path), show(id), show(loadedObj)))
    end
    db().portraits = out
    obs.board = out
    return true, out
end

local function showBoard()
    obs.board = nil
    buildBoard():Show()
    C_Timer.After(1, readBoard)
    return true
end

local function hideBoard() if board then board:Hide() end end

--------------------------------------------------------------------------------
-- The tooltip
--------------------------------------------------------------------------------

local cleared = 0
local function tipTexture()
    if tipTex then return tipTex end
    tipTex = GameTooltip:CreateTexture(nil, "ARTWORK")
    tipTex:SetSize(TIP, TIP)
    tipTex:SetTexture(DIR .. "t64.tga")
    Probe:Try("SetMask", tipTex.SetMask, tipTex, MASK)
    tipTex:Hide()
    GameTooltip:HookScript("OnTooltipCleared", function()
        cleared = cleared + 1
        tipTex:Hide()
    end)
    return tipTex
end

-- The tooltip as the Annuaire would show it, invented lines, the portrait
-- inside (top right, the lines kept clear of it) or beside (off its left edge).
local function showTip(where)
    hideBoard()
    local t = tipTexture()
    GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
    GameTooltip:SetText("Aline Dubois")
    GameTooltip:AddLine("Officier", 1, 0.82, 0)
    GameTooltip:AddLine("Niveau 60 Mage", 1, 1, 1)
    GameTooltip:AddLine("Métiers : Alchimie 300/300, Herboristerie 300/300, Cuisine 225/300", 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine("69 recettes · Armurerie : 3 déc.", 0.5, 0.5, 0.5)
    t:ClearAllPoints()
    if where == "inside" then
        local okP = Probe:Try("SetPadding", GameTooltip.SetPadding, GameTooltip, TIP + 8, 0)
        if not okP then say("SetPadding: not available") end
        t:SetPoint("TOPRIGHT", GameTooltip, "TOPRIGHT", -8, -8)
    else
        Probe:Try("SetPadding", GameTooltip.SetPadding, GameTooltip, 0, 0)
        t:SetPoint("TOPRIGHT", GameTooltip, "TOPLEFT", -4, -4)
    end
    GameTooltip:Show()
    t:Show()
    local w, h = GameTooltip:GetSize()
    say(("tooltip %s: %dx%d, portrait shown %s"):format(where, w, h, show(t:IsShown())))
    return true
end

local function hideTip()
    if GameTooltip:GetOwner() == UIParent then GameTooltip:Hide() end
    Probe:Try("SetPadding", GameTooltip.SetPadding, GameTooltip, 0, 0)
    if tipTex then tipTex:Hide() end
end

-- What clears the tooltip: each action against OnTooltipCleared's count and
-- whether our portrait (hidden by that hook only) is still up.
local function clearedTest()
    local r = {}
    local function try(label, fn)
        showTip("inside")
        local n0 = cleared
        fn()
        r[label] = { fired = cleared - n0, portrait = tipTex:IsShown() }
        say(("%s: OnTooltipCleared x%d, portrait still shown %s"):format(label, cleared - n0, show(tipTex:IsShown())))
    end
    local other = CreateFrame("Frame", nil, UIParent)   -- an owner that isn't the tooltip's
    try("SetOwner (a new owner)", function() GameTooltip:SetOwner(other, "ANCHOR_CURSOR"); GameTooltip:SetText("x") end)
    try("ClearLines", function() GameTooltip:ClearLines() end)
    try("Hide", function() GameTooltip:Hide() end)
    if GameTooltip:GetOwner() == other then GameTooltip:Hide() end
    hideTip()
    obs.cleared = r
    db().cleared = r
    local owner = r["SetOwner (a new owner)"]
    return owner.fired > 0 and not owner.portrait, r
end

--------------------------------------------------------------------------------
-- Names, and the player's own character
--------------------------------------------------------------------------------

local SKILL_LINES = { 164, 165, 171, 182, 186, 197, 202, 333, 393, 185, 129, 356 }

local function readNames()
    local fn = get("C_TradeSkillUI.GetTradeSkillDisplayName")
    local names, missing = {}, 0
    for _, id in ipairs(SKILL_LINES) do
        local ok, name = Probe:Try("GetTradeSkillDisplayName(" .. id .. ")", fn, id)
        if ok and type(name) == "string" and not secret(name) and name ~= "" then names[id] = name
        else missing = missing + 1 end
        say(("skill line %d: %s"):format(id, show(ok and name or nil)))
    end
    db().names = { locale = GetLocale(), names = names }
    obs.names = missing
    return missing == 0, ("%d of %d named"):format(#SKILL_LINES - missing, #SKILL_LINES)
end

-- The guild club's row for the player's own GUID: its profession fields.
local function ownClubRow(guid)
    local club = get("C_Club")
    if not club or not club.GetGuildClubId then return nil, "no C_Club" end
    local ok, clubId = Probe:Try("GetGuildClubId", club.GetGuildClubId)
    if not ok or clubId == nil or secret(clubId) then return nil, "no guild club" end
    local okM, ids = Probe:Try("GetClubMembers", club.GetClubMembers, clubId)
    if not okM or type(ids) ~= "table" or secret(ids) then return nil, "no members" end
    for _, memberId in ipairs(ids) do
        local okI, m = Probe:Try("GetMemberInfo", club.GetMemberInfo, clubId, memberId)
        if okI and type(m) == "table" and not secret(m) and not secret(m.guid) and m.guid == guid then return m end
    end
    return nil, "own row not found"
end

local function readOwn()
    local guid = UnitGUID("player")
    local id = armoryId(guid)
    local r = { armoryId = id, club = {}, skills = {} }
    local m, why = ownClubRow(guid)
    if m then
        for slot = 1, 2 do
            local pid, name, rank = m["profession" .. slot .. "ID"], m["profession" .. slot .. "Name"], m["profession" .. slot .. "Rank"]
            r.club[slot] = { id = not secret(pid) and pid or nil, rank = not secret(rank) and rank or nil }
            say(("club profession %d: id %s, name %s, rank %s"):format(slot, show(pid), show(name), show(rank)))
        end
    else
        say("club row: " .. tostring(why))
    end
    local byId = get("C_SkillInfo.GetSkillLineInfoByID")
    for _, sid in ipairs(SKILL_LINES) do
        local ok, info = Probe:Try("GetSkillLineInfoByID(" .. sid .. ")", byId, sid)
        if ok and type(info) == "table" and not secret(info) and (info.rank or 0) > 0 then
            r.skills[#r.skills + 1] = { id = sid, rank = info.rank, max = info.maxRank }
            say(("own skill %d: %s/%s"):format(sid, show(info.rank), show(info.maxRank)))
        end
    end
    -- A5 compares these with the Armory's answer: an id alone is nothing to compare.
    r.profs = 0
    for slot = 1, 2 do if r.club[slot] and r.club[slot].id then r.profs = r.profs + 1 end end
    say(("own Armory id %s (from the GUID's last field); %d club professions, %d skills read%s"):format(
        show(id), r.profs, #r.skills, r.profs > 0 and "" or " (INCONCLUSIVE: no profession id in the club row)"))
    db().own = r
    obs.own = r
    return id ~= nil and r.profs > 0, r
end

--------------------------------------------------------------------------------
-- The procedure
--------------------------------------------------------------------------------

Probe:Command("pack", function() packState("now") end, "the Armory pack's state (#36): found, load on demand, loaded")
Probe:Command("portraits", function() showBoard() end, "show the Armory pack's portrait candidates (#36); /fp partout portraits again to hide")
Probe:Command("armoryid", function() readOwn() end, "your own character's Armory id and professions (#36)")

-- The load-on-demand steps (A1), shared by both procedures: def's array part
-- gets them first, then its own steps.
local function withLoadSteps(def)
    local steps = {
    { text = "Deployed with the dummy pack (deploy.ps1 -Pack). The pack's state before any load.",
      auto = true, run = function() obs = {}; return before() end,
      check = function() return obs.before ~= nil and obs.before.found and obs.before.lod and not obs.before.loaded, "found, LoD, not loaded" end },
    { text = "Asking to load an addon that isn't there.", auto = true, run = loadMissing,
      check = function() return obs.missing ~= nil and obs.missing.ok and not obs.missing.loaded, "the call ran, not loaded" end },
    { text = "Out of combat, press Run: the pack is disabled for this character, a load is asked, then it is enabled again.",
      run = loadDisabled,
      check = function()
          local r = obs.disabled
          return r ~= nil and r.valid and not r.loaded and not r.data, "disabled, refused, enabled again"
      end },
    { text = "Out of combat, press Load: the pack loads, timed and weighed.", button = "Load", run = loadPack,
      check = function()
          local r = obs.load
          return r ~= nil and r.fresh and r.loaded == true and r.chars > 0, "a first load, with data"
      end } }
    for i = 1, #def do steps[#steps + 1] = def[i]; def[i] = nil end
    for i, s in ipairs(steps) do def[i] = s end
    return def
end

-- Run #855 measured everything but the disabled case and a first load's time.
Probe:Steps("chargement", withLoadSteps({
    title = "Armory pack (#36): the disabled case and a first load, timed",
    rev = 1,
    { text = "Type /reload to save the results.", reload = true },
}))

Probe:Steps("armurerie", withLoadSteps({
    title = "Armory pack (#36): load on demand, portraits, tooltip, names",
    rev = 2,
    { text = "Press Show: six pictures, square on top, round below. 6 is a missing file (the control).\nThe right picture: a gold band on top, a red column on the left, PP in a white ring.",
      button = "Show", run = showBoard, screenshot = "armory portraits" },
    { text = "Waiting for the client's word on each texture.", wait = function() return obs.board ~= nil end, timeout = 10 },
    { text = "Is picture 1 (TGA 64) right: gold on top, red on the left, sharp?\nNote which of 2-5 look wrong.", ask = true,
      leave = hideBoard },
    { text = "Press Inside: an invented guildmate's tooltip, the portrait in its top-right corner.", button = "Inside",
      run = function() return showTip("inside") end, screenshot = "armory tooltip inside" },
    { text = "Press Beside: the same tooltip, the portrait off its left edge.", button = "Beside",
      run = function() return showTip("beside") end, screenshot = "armory tooltip beside", leave = function() hideTip() end },
    { text = "Was the portrait inside the tooltip clear of its text?", ask = true },
    { text = "What clears the tooltip: a new owner, ClearLines, Hide.", auto = true, run = clearedTest,
      check = function()
          local r = obs.cleared and obs.cleared["SetOwner (a new owner)"]
          return r ~= nil and r.fired > 0 and not r.portrait, "a new owner clears it"
      end },
    { text = "Profession names for every SkillLine id, in this client's language.", auto = true, run = readNames,
      check = function() return obs.names == 0, "all named" end },
    { text = "Log in a character with a profession first if this one has none.\nYour own character: its Armory id and professions (club and skills).",
      button = "Read", run = readOwn,
      check = function() return obs.own ~= nil and obs.own.armoryId ~= nil and obs.own.profs > 0, "an id and a club profession" end },
    { text = "Type /reload to save the results.", reload = true },
}))

-- The reader with the real pack (#59's in-game check, before v1.2.0): the
-- portrait tooltips' heights (each at least 56, PORTRAIT + 2 * INSET), the
-- padding gone on the next tooltip, the footer, the Options switch.
local reader = { tips = {}, n = 0 }

local function hookReader()
    if reader.hooked then return true end
    local A = ParsePartout and ParsePartout.Armory
    if not (A and A.Portrait) then return false end
    hooksecurefunc(A, "Portrait", function(c)
        local right, bottom = GameTooltip:GetPadding()
        if not (right and right >= 48) then return end      -- no portrait drawn
        reader.n = reader.n + 1
        reader.owner = GameTooltip:GetOwner()
        local t = { lines = GameTooltip:NumLines(), h = math.floor(GameTooltip:GetHeight() + 0.5),
                    right = right, bottom = bottom }
        reader.tips[#reader.tips + 1] = t
        if not reader.min or t.h < reader.min.h then reader.min = t end
    end)
    reader.hooked = true
    return true
end

local function tipText(t)
    return t and string.format("%d lines, %d px high, padding right %d bottom %d",
        t.lines, t.h, t.right, t.bottom) or "none"
end

Probe:Steps("lecteur", {
    title = "Armory reader (#59) with the real pack, before v1.2.0",
    rev = 2,
    { text = "Deployed: Parse Partout (main) and the real pack (deploy.ps1 -Pack). The pack's state.",
      auto = true, run = function() reader = { tips = {}, n = 0 }; return hookReader() end,
      check = function()
          local st = packState("lecteur")
          return reader.hooked and st.found and st.lod, "hooked; found " .. show(st.found) .. ", LoD " .. show(st.lod)
              .. ", loaded " .. show(st.loaded)
      end },
    { text = "Out of combat, type /pp to open the Annuaire. The pack loads with it.",
      wait = function()
          return packState("lecteur").loaded, "the pack not loaded yet"
      end, timeout = 120,
      check = function() return ParsePartout.Armory.Data() ~= nil, "the reader holds the pack's data" end },
    { text = "Hover guildmates in the Annuaire, level 10 and over (they have a portrait), until 6 have shown one.\nKeep the pointer on the last one: a screenshot is taken.",
      wait = function()
          return reader.n >= 6, string.format("%d of 6", reader.n)
      end, timeout = 300, screenshot = "reader tooltip",
      check = function()
          local ok = reader.min ~= nil and reader.min.h >= 56
          return ok, "the shortest: " .. tipText(reader.min) .. "; the last: " .. tipText(reader.tips[#reader.tips])
      end },
    { text = "Is the portrait round, sharp, in the tooltip's top right corner, clear of the text?", ask = true },
    { text = "Now hover something else: an item in your bags, or your own unit frame.",
      wait = function()
          if not (GameTooltip:IsShown() and reader.owner and GameTooltip:GetOwner() ~= reader.owner) then
              return false, "waiting for another tooltip"
          end
          local right, bottom = GameTooltip:GetPadding()
          return true, right, bottom
      end, timeout = 120, screenshot = "reader next tooltip",
      check = function()
          local right, bottom = GameTooltip:GetPadding()
          return right == 0 and bottom == 0, string.format("padding right %s bottom %s", tostring(right), tostring(bottom))
      end },
    { text = "Bring the Annuaire back to the front if it's hidden. Press Next: a screenshot of its footer.",
      screenshot = "reader footer",
      check = function()
          local A = ParsePartout.Armory
          local f = A.FooterText(time())
          return f ~= nil, "footer: " .. tostring(f) .. "; state: " .. tostring(A.StateText())
      end },
    { text = "Open Esc > Options > AddOns > Parse Partout. Press Next: a screenshot of the page.",
      screenshot = "reader options" },
    { text = "Is the switch \"Armory data\" (\"Données de l'Armurerie\" in French) there, on, with its hint?", ask = true },
    { text = "Profession names for every SkillLine id, in this client's language.", auto = true, run = readNames,
      check = function() return obs.names == 0, "all named" end },
    { text = "Type /reload to save the results.", reload = true },
})

NS._test.armory = { armoryId = armoryId, CANDIDATES = CANDIDATES, packState = packState, before = before,
    loadMissing = loadMissing, loadDisabled = loadDisabled, loadPack = loadPack, showBoard = showBoard,
    readBoard = readBoard, showTip = showTip, hideTip = hideTip, clearedTest = clearedTest,
    readNames = readNames, readOwn = readOwn, withLoadSteps = withLoadSteps, obs = function() return obs end }
