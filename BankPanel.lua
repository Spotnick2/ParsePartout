-- BankPanel.lua: the bank window (#189, docs/CORE-BANK.md section 7). Dressed
-- as the client's own guild bank (Blizzard_GuildBankUI, Mainline: its
-- textures, its layout, its numbers), on Astra's mockups for #220: the crest
-- above (the live tabard for the player's own guild, else our emblem), the
-- red marble and metal border, a title plate, the slot columns, the side
-- tabs, the bank's name with Un onglet / Côte à côte, a money bar with the
-- age and the gold, and one bottom tab per bank. Built on first show. Read
-- only.
--
-- What it shows comes from BankLive.Banks() on every redraw (V6): it keeps no
-- copy, and a bank the player may no longer see leaves at once. It never opens
-- in combat or a loading screen and closes when either starts (V4).

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local L = function(...) return PP.L(...) end
local Panel = {}
PP.BankPanel = Panel

-- The guild bank's measures (Blizzard_GuildBankUI.xml): a 100 x 311 column
-- holds two slots across and seven down, 37 px buttons 7 px apart, the second
-- 12 px right of the first; columns 3 px apart, the first at 18, -59.
-- The vault's 428 px and the names' row Côte à côte needs (HEAD_H): one
-- height for both views, so nothing at the bottom moves on a switch; one tab
-- sits centred in the room (the owner and Astra, #220).
Panel.WIDTH, Panel.HEIGHT = 750, 428 + 23
local FRAME_NAME = "ParsePartoutBank"
local ICON = 37
local COL_W, COL_H, COL_GAP = 100, 311, 3
local SLOT_X, SLOT_Y, SLOT_DX, SLOT_DY = 7, 3, 49, 44
local ROWS = 7                     -- slots down one column texture
local GRID_X, GRID_Y = 18, 59      -- the first column, from the frame's top left
local HEAD_H = 23                  -- Côte à côte: each tab's name above its columns
local SINGLE_DROP = 11             -- Un onglet: half that row above its columns, half below
local PANEL_GAP = 22               -- Côte à côte: between two tabs' columns
local ARROW_W = 24
Panel.GRID_W = 7 * (COL_W + COL_GAP) - COL_GAP   -- the guild bank's seven columns
local GUILDBANK = "Interface\\GuildBankFrame\\"
Panel.STALE = 7 * 86400            -- past this, the age is drawn in orange (AltStable's BANK_STALE)
local STALE_COLOR = "|cffff9933"
local GOLD = { 0.91, 0.69, 0.23 }
-- The square frame Blizzard's own square item icons wear (the Black Market,
-- the mount journal), tinted by quality. The item buttons' atlas,
-- auctionhouse-itemicon-border-white, draws a circle on Forever (the owner's
-- screenshots, 2026-12-17).
local SQUARE_EDGE = "Interface\\Common\\WhiteIconFrame"
-- The crest's cloth and border before the account has read Parse Partout's
-- own tabard (crest(), below): the client's tier 0 tabard pieces
-- (GuildTabardBackground, GuildTabardBorder, build 71542), royal blue
-- (colour 31, RGB 44,106,174) and border style 0 in gold (colour 16,
-- 249,204,48). The colour tables' columns are Red, Blue, Green, as their
-- header says: read as R,G,B, 22 and 12 drew green and purple in game
-- (#220). Our emblem goes on it (Media/BankCrest.tga, Astra's transparent
-- redraw of the logo), never over a live tabard.
Panel.CREST_FILES = { 180123, 180122, nil, nil, 180195, 180194 }
local EMBLEM = "Interface\\AddOns\\ParsePartout\\Media\\BankCrest"
local AMBER = "|cffc8963c"         -- « (lecture seule) », apart from the tab's name

local frame, scroll, child, emptyFS, newerFS, footerFS, searchBox, plate
local nameFS, srcFS, goldFS, ageBtn, singleBtn, combinedBtn, prevBtn, nextBtn
local cells, heads, railBtns, bankBtns, columns = {}, {}, {}, {}, {}
local redrawQueued = false
local pending = {}         -- item id -> true while asked, false once answered
local cols, window, shownKey, shownBank = {}, nil, nil, nil
local swPrev, swNext, swFirst, swShown = nil, nil, 1, nil   -- the bank tabs' arrows, the first tab shown, the bank last brought into view
Panel.SWITCH_W = Panel.WIDTH - 14  -- the bottom tabs' room under the frame
local query = ""
local demo                 -- BankDemo's list while it shows, else nil

local function db() return type(PP.db) == "table" and PP.db or {} end
function Panel.On() return PP.BankRecord.On() end

--------------------------------------------------------------------------------
-- Item details
--------------------------------------------------------------------------------

local function plain(v) if API.IsSecret(v) then return nil end return v end

-- icon, classID, name, quality for an item key (V2: C_Item's names). A name
-- not loaded yet is asked once (ArmoryDrawer's pair); its answer redraws.
local function itemInfo(key, id)
    local icon, classID
    local ok, _, _, _, _, ic, cls = pcall(C_Item.GetItemInfoInstant, id)
    if ok then icon, classID = plain(ic), plain(cls) end
    local str = PP.BankTabs.ItemString(key)
    local okI, name, _, quality = pcall(C_Item.GetItemInfo, str)
    name, quality = okI and plain(name) or nil, okI and plain(quality) or nil
    if type(name) ~= "string" or name == "" then
        name = nil
        if pending[id] == nil then
            pending[id] = true                 -- before the request: it can answer at once
            if not pcall(C_Item.RequestLoadItemDataByID, id) then pending[id] = false end
        end
        if str ~= "item:" .. id then           -- a suffix: the plain name, for the search only
            local okP, pname = pcall(C_Item.GetItemInfo, id)
            if okP and type(plain(pname)) == "string" then name = pname end
        end
    end
    return icon, classID, name, quality
end

-- The client's full link for the exact item string, or nil (asked for).
-- A suffixed item is never linked by its plain id (V10).
local function fullLink(e)
    local ok, _, link = pcall(C_Item.GetItemInfo, e.itemString)
    link = ok and plain(link) or nil
    if type(link) == "string" and link:find("|Hitem:", 1, true) then return link end
    if pending[e.id] == nil then
        pending[e.id] = true
        if not pcall(C_Item.RequestLoadItemDataByID, e.id) then pending[e.id] = false end
    end
    return nil
end

--------------------------------------------------------------------------------
-- Saved choices (account-wide, display only)
--------------------------------------------------------------------------------

-- Côte à côte unless the player chose Un onglet (the owner, #220: raiders
-- see materials and consumables at once).
local function view() return db().bankView == "single" and "single" or "combined" end
-- The bank the vault's side tab asked for (D2, 7.7): shown even when this
-- account holds no snapshot of it (its empty state), never another bank.
-- Until the window closes.
local pinned
local function savePoint()
    local left, top = frame:GetLeft(), frame:GetTop()
    if left and top and not frame.docked then db().bankWindowPoint = { x = left, y = top } end
end
local function place()
    frame:ClearAllPoints()
    frame.docked = nil
    local p = db().bankWindowPoint
    if type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" then
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p.x, p.y)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end
end

--------------------------------------------------------------------------------
-- Building
--------------------------------------------------------------------------------

local function button(parent, w, h, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h)
    b:SetScript("OnClick", onClick)
    return b
end

local function cellEnter(self)
    local e = self.entry
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(e.itemString)
    GameTooltip:AddLine(L("BANK_IN_BANK", e.count), 0.7, 0.7, 0.7)
    GameTooltip:Show()
    self.tipFor = tostring(shownKey) .. "|" .. e.key       -- the bank and the item (V6)
end
local function cellLeave(self)
    if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    self.tipFor = nil
end
local function cellClick(self)
    local e = self.entry
    if not e then return end
    if API.ModifiedClick("CHATLINK") then
        local link = fullLink(e)
        if link then API.InsertLink(link) end
    elseif API.ModifiedClick("DRESSUP") then
        local link = fullLink(e)
        if link then API.DressUpLink(link) end
    end
end

-- An item's cell, over a slot of the column art.
local function getCell(i)
    local c = cells[i]
    if c then return c end
    c = CreateFrame("Button", nil, child)
    c:SetSize(ICON, ICON)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetAllPoints(c)
    c.border = c:CreateTexture(nil, "OVERLAY")
    c.border:SetAllPoints(c)
    c.border:SetTexture(SQUARE_EDGE)
    c.count = c:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    c.count:SetPoint("BOTTOMRIGHT", -2, 2)
    c:RegisterForClicks("LeftButtonUp")
    c:SetScript("OnEnter", cellEnter)
    c:SetScript("OnLeave", cellLeave)
    c:SetScript("OnClick", cellClick)
    cells[i] = c
    return c
end

-- One cell's item. A cell that changes item loses the tooltip it had (V10).
local function fill(c, e)
    if c.tipFor and tostring(shownKey) .. "|" .. e.key ~= c.tipFor then cellLeave(c) end
    c.entry = e
    c.icon:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    c.count:SetText(PP.BankTabs.CountText(e.count))
    local ok, r, g, bl = false, nil, nil, nil
    if type(e.quality) == "number" and e.quality >= 2 then ok, r, g, bl = pcall(C_Item.GetItemQualityColor, e.quality) end
    if ok and type(r) == "number" then
        c.border:SetVertexColor(r, g, bl)
        c.border:Show()
    else
        c.border:Hide()
    end
    local match = PP.BankTabs.Match(e, query)
    c.icon:SetDesaturated(not match)
    c:SetAlpha(match and 1 or 0.3)
end

-- A column of the guild bank's slot art: two slots across, seven down.
local function getColumn(i)
    local t = columns[i]
    if t then return t end
    t = child:CreateTexture(nil, "BACKGROUND")
    t:SetTexture(GUILDBANK .. "UI-GuildBankFrame-Slots")
    t:SetTexCoord(0, 0.78125, 0, 0.607421875)
    t:SetSize(COL_W, COL_H)
    columns[i] = t
    return t
end

-- Côte à côte: a tab's icon and name above its columns.
local function getHead(i)
    local h = heads[i]
    if h then return h end
    h = CreateFrame("Frame", nil, frame)
    h:SetHeight(HEAD_H - 3)
    h.name = h:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    h.name:SetPoint("CENTER", h, "CENTER", 10, 0)
    h.icon = h:CreateTexture(nil, "ARTWORK")
    h.icon:SetSize(18, 18)
    h.icon:SetPoint("RIGHT", h.name, "LEFT", -5, 0)
    heads[i] = h
    return h
end

-- A tab of the rail, the guild bank's own side tab (GuildBankTabTemplate):
-- its frame art, a check button with the quick-slot ring, checked while its
-- tab is on screen.
local function getRail(i)
    local b = railBtns[i]
    if b then return b end
    local t = CreateFrame("Frame", nil, frame)
    t:SetSize(42, 50)
    t:SetPoint("TOPLEFT", frame, "TOPRIGHT", -1, -17 - (i - 1) * 50)
    local art = t:CreateTexture(nil, "BACKGROUND")
    art:SetTexture(GUILDBANK .. "UI-GuildBankFrame-Tab")
    art:SetSize(64, 64)
    art:SetPoint("TOPLEFT", t, "TOPLEFT", 0, 0)
    b = CreateFrame("CheckButton", nil, t)
    b.tab = t
    b:SetSize(36, 34)
    b:SetPoint("TOPLEFT", t, "TOPLEFT", 2, -8)
    b.icon = b:CreateTexture(nil, "BORDER")
    b.icon:SetAllPoints(b)
    b:SetNormalTexture("Interface\\Buttons\\UI-Quickslot2")
    local n = b:GetNormalTexture()
    if n then
        n:ClearAllPoints()
        n:SetSize(60, 60)
        n:SetPoint("CENTER", b, "CENTER", 0, -1)
    end
    b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetCheckedTexture("Interface\\Buttons\\CheckButtonHilight")
    local ct = b:GetCheckedTexture()
    if ct then ct:SetBlendMode("ADD") end
    b:SetScript("OnClick", function(self)
        db().bankTabSel = self.key
        Panel.Draw()
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.tip or "", 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
    railBtns[i] = b
    return b
end

-- A bank's tab under the frame, the client's own bottom tab.
local function getBankBtn(i)
    local b = bankBtns[i]
    if b then return b end
    b = CreateFrame("Button", FRAME_NAME .. "Tab" .. i, frame, "PanelTabButtonTemplate")
    b:SetScript("OnClick", function(self)
        db().bankShown = self.key
        Panel.Draw()
        if not demo then PP.BankLive.Want(self.key) end
    end)
    bankBtns[i] = b
    return b
end

-- A thin gold edge around the view button chosen (Astra's mockups).
local function edge(b)
    b.edges = {}
    local function line(p1, p2, w, h)
        local t = b:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        t:SetPoint(p1, b, p1, 0, 0)
        t:SetPoint(p2, b, p2, 0, 0)
        if w then t:SetWidth(w) else t:SetHeight(h) end
        b.edges[#b.edges + 1] = t
    end
    line("TOPLEFT", "TOPRIGHT", nil, 2)
    line("BOTTOMLEFT", "BOTTOMRIGHT", nil, 2)
    line("TOPLEFT", "BOTTOMLEFT", 2, nil)
    line("TOPRIGHT", "BOTTOMRIGHT", 2, nil)
end
local function chosen(b, on)
    for _, t in ipairs(b.edges) do t:SetShown(on) end
    if on then b:LockHighlight() else b:UnlockHighlight() end
end

-- The guild bank's metal frame (Blizzard_GuildBankUI.xml, GuildBankFrame's
-- BORDER layer): outer and inner corners, the tiles between them.
local CORNER = {
    BOTTOMLEFT = { 0.015625, 0.515625, 0.00390625, 0.12890625 },
    BOTTOMRIGHT = { 0.015625, 0.515625, 0.13671875, 0.26171875 },
    TOPRIGHT = { 0.015625, 0.515625, 0.26953125, 0.39453125 },
    TOPLEFT = { 0.015625, 0.515625, 0.40234375, 0.52734375 },
}
local function metal(f)
    local function corner(point, rel, x, y)
        local t = f:CreateTexture(nil, "BORDER")
        t:SetTexture(GUILDBANK .. "Corners")
        t:SetSize(32, 32)
        t:SetPoint(point, rel or f, point, x, y)
        t:SetTexCoord(unpack(CORNER[point]))
        return t
    end
    local function tile(file, a1, r1, p1, x1, y1, a2, r2, p2, x2, y2, horiz)
        local t = f:CreateTexture(nil, "BORDER")
        t:SetTexture(GUILDBANK .. file, "REPEAT", "REPEAT")
        if horiz then t:SetHorizTile(true) else t:SetVertTile(true) end
        t:SetPoint(a1, r1, p1, x1, y1)
        t:SetPoint(a2, r2, p2, x2, y2)
        return t
    end
    local function ring(bl, br, tr, tl)
        tile("VertTile", "TOPLEFT", tl, "BOTTOMLEFT", -3, 0, "BOTTOMLEFT", bl, "TOPLEFT", -3, 0)
        tile("VertTile", "TOPRIGHT", tr, "BOTTOMRIGHT", 4, 0, "BOTTOMRIGHT", br, "TOPRIGHT", 4, 0)
        tile("HorizTile", "TOPLEFT", tl, "TOPRIGHT", 0, 3, "TOPRIGHT", tr, "TOPLEFT", 0, 3, true)
        tile("HorizTile", "BOTTOMLEFT", bl, "BOTTOMRIGHT", 0, -5, "BOTTOMRIGHT", br, "BOTTOMLEFT", 0, -5, true)
    end
    local bl, br = corner("BOTTOMLEFT", nil, -2, 21), corner("BOTTOMRIGHT", nil, 0, 21)
    local tr, tl = corner("TOPRIGHT", nil, 0, -18), corner("TOPLEFT", nil, -2, -18)
    ring(bl, br, tr, tl)
    local ibl, ibr = corner("BOTTOMLEFT", bl, 14, 32), corner("BOTTOMRIGHT", br, -9, 32)
    local itr, itl = corner("TOPRIGHT", tr, -9, -35), corner("TOPLEFT", tl, 14, -35)
    ring(ibl, ibr, itr, itl)
    local marble = f:CreateTexture(nil, "BACKGROUND")
    marble:SetTexture(GUILDBANK .. "GuildVaultBG", "REPEAT", "REPEAT")
    marble:SetHorizTile(true)
    marble:SetVertTile(true)
    marble:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -20)
    marble:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 20)
    local black = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    black:SetColorTexture(0, 0, 0, 1)
    black:SetPoint("TOPLEFT", itl, "TOPLEFT", 4, -4)
    black:SetPoint("BOTTOMRIGHT", ibr, "BOTTOMRIGHT", -4, 3)
end

-- The crest above the frame (GuildBankFrame's Emblem): the metal ornament,
-- the tabard's cloth, emblem and border in four quarters, and our emblem.
local function emblem(f)
    local e = CreateFrame("Frame", nil, f)
    e:SetSize(700, 80)
    e:SetPoint("TOP", f, "TOP", -70, 59)
    local left = e:CreateTexture(nil, "ARTWORK")
    left:SetTexture(GUILDBANK .. "UI-GuildBankFrame-EmblemBorder")
    left:SetSize(512, 80)
    left:SetPoint("TOPLEFT", e, "TOPLEFT", 0, 0)
    left:SetTexCoord(0, 1, 0, 0.3125)
    local right = e:CreateTexture(nil, "ARTWORK")
    right:SetTexture(GUILDBANK .. "UI-GuildBankFrame-EmblemBorder")
    right:SetSize(512, 79)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, -1)
    right:SetTexCoord(0, 1, 0.31640625, 0.625)
    local function quarters(layer)
        local ul = e:CreateTexture(nil, layer)
        ul:SetSize(40, 40)
        ul:SetTexCoord(0.5, 1, 0, 1)
        local ur = e:CreateTexture(nil, layer)
        ur:SetSize(40, 40)
        ur:SetTexCoord(1, 0.5, 0, 1)
        local bl = e:CreateTexture(nil, layer)
        bl:SetSize(40, 20)
        bl:SetTexCoord(0.5, 1, 0, 1)
        local br = e:CreateTexture(nil, layer)
        br:SetSize(40, 20)
        br:SetTexCoord(1, 0.5, 0, 1)
        return { ul, ur, bl, br }
    end
    e.cloth, e.border, e.mark = quarters("BACKGROUND"), quarters("BORDER"), quarters("BORDER")
    local ul = e.cloth[1]
    ul:SetPoint("TOP", e, "TOP", 56, -19)
    for _, q in ipairs({ e.cloth, e.border, e.mark }) do
        if q ~= e.cloth then q[1]:SetPoint("TOPLEFT", ul, "TOPLEFT", 0, 0) end
        q[2]:SetPoint("LEFT", q[1], "RIGHT", 0, 0)
        q[3]:SetPoint("TOP", q[1], "BOTTOM", 0, 0)
        q[4]:SetPoint("LEFT", q[3], "RIGHT", 0, 0)
    end
    e.crest = e:CreateTexture(nil, "BORDER", nil, 7)
    e.crest:SetTexture(EMBLEM)
    e.crest:SetSize(40, 40)
    e.crest:SetPoint("CENTER", ul, "BOTTOMRIGHT", 0, 8)
    return e
end

local function build()
    local f, native = API.SafeFrame("Frame", UIParent, "BasicFrameTemplate", "CloseButton", FRAME_NAME)
    f:SetSize(Panel.WIDTH, Panel.HEIGHT)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetClampRectInsets(0, 41, 59, -32)   -- the crest above, the rail right, the tabs below stay on screen
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self.docked = nil
        savePoint()
    end)
    f:Hide()
    table.insert(UISpecialFrames, FRAME_NAME)
    if not native then
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
        f.CloseButton = close
    end
    frame = f
    metal(f)
    f.emblem = emblem(f)

    -- The title plate (TabTitleBG): the tab, or the bank, and « lecture seule ».
    plate = { }
    plate.mid = f:CreateTexture(nil, "OVERLAY")
    plate.mid:SetTexture(GUILDBANK .. "UI-TabNameBorder")
    plate.mid:SetTexCoord(0.0625, 0.546875, 0, 0.5625)
    plate.mid:SetSize(10, 18)
    plate.mid:SetPoint("TOP", f, "TOP", 0, -30)
    plate.left = f:CreateTexture(nil, "OVERLAY")
    plate.left:SetTexture(GUILDBANK .. "UI-TabNameBorder")
    plate.left:SetTexCoord(0, 0.0625, 0, 0.5625)
    plate.left:SetSize(8, 18)
    plate.left:SetPoint("RIGHT", plate.mid, "LEFT", 0, 0)
    plate.right = f:CreateTexture(nil, "OVERLAY")
    plate.right:SetTexture(GUILDBANK .. "UI-TabNameBorder")
    plate.right:SetTexCoord(0.546875, 0.609375, 0, 0.5625)
    plate.right:SetSize(8, 18)
    plate.right:SetPoint("LEFT", plate.mid, "RIGHT", 0, 0)
    plate.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    plate.text:SetPoint("CENTER", plate.mid, "CENTER", 0, 1)

    searchBox = API.SafeFrame("EditBox", f, "SearchBoxTemplate", "Instructions")
    searchBox:SetSize(150, 20)
    searchBox:SetAutoFocus(false)
    searchBox:SetPoint("TOPRIGHT", f, "TOPRIGHT", -15, -32)
    searchBox:HookScript("OnTextChanged", function(self)     -- the template keeps its own (CraftersPanel's way)
        query = self:GetText() or ""
        Panel.Dim()
    end)

    -- The grid: a scroll frame over the columns, its child holding them all.
    scroll = CreateFrame("ScrollFrame", nil, f, "ScrollFrameTemplate")
    if scroll.ScrollBar and scroll.ScrollBar.SetHideIfUnscrollable then scroll.ScrollBar:SetHideIfUnscrollable(true) end
    child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)

    -- Côte à côte's arrows, in the tabs' names row.
    prevBtn = button(f, ARROW_W, 20, function() Panel.Step(-1) end)
    prevBtn:SetText("<")
    prevBtn:SetPoint("TOPLEFT", f, "TOPLEFT", GRID_X, -GRID_Y)
    nextBtn = button(f, ARROW_W, 20, function() Panel.Step(1) end)
    nextBtn:SetText(">")
    nextBtn:SetPoint("TOPRIGHT", f, "TOPLEFT", GRID_X + Panel.GRID_W, -GRID_Y)

    emptyFS = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    emptyFS:SetPoint("CENTER", f, "CENTER", 0, 0)
    emptyFS:SetWidth(560)

    -- Under the black: the bank and its guild, Un onglet and Côte à côte
    -- (where the guild bank has Retirer and Déposer).
    nameFS = f:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    nameFS:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 33)
    srcFS = f:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    srcFS:SetPoint("LEFT", nameFS, "RIGHT", 8, 0)
    combinedBtn = button(f, 110, 21, function() db().bankView = "combined"; Panel.Draw() end)
    combinedBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 30)     -- the vault's Déposer
    edge(combinedBtn)
    singleBtn = button(f, 110, 21, function() db().bankView = "single"; Panel.Draw() end)
    singleBtn:SetPoint("RIGHT", combinedBtn, "LEFT", -6, 0)
    edge(singleBtn)

    -- The money bar (MoneyFrameBG): the record's age, an update under way, a
    -- newer record announced, the gold.
    local bar = CreateFrame("Frame", nil, f, "ThinGoldEdgeTemplate")
    bar:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 1, 25)
    bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 2)
    ageBtn = CreateFrame("Button", nil, f)
    ageBtn:SetSize(220, 16)
    ageBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 8, 6)
    ageBtn:SetFrameLevel(bar:GetFrameLevel() + 2)
    ageBtn.text = ageBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    ageBtn.text:SetPoint("LEFT", ageBtn, "LEFT", 0, 0)
    ageBtn:SetScript("OnEnter", function(self)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        for i, line in ipairs(self.tip) do
            if i == 1 then GameTooltip:SetText(line, 1, 1, 1) else GameTooltip:AddLine(line, 0.8, 0.8, 0.8, true) end
        end
        GameTooltip:Show()
    end)
    ageBtn:SetScript("OnLeave", function(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
    footerFS = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    footerFS:SetPoint("LEFT", ageBtn.text, "RIGHT", 10, 0)
    newerFS = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    newerFS:SetPoint("BOTTOM", f, "BOTTOM", 0, 7)
    newerFS:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    goldFS = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    goldFS:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 6)

    -- The bank tabs' arrows, shown only when the tabs don't all fit.
    swPrev = button(f, ARROW_W, 22, function() swFirst = math.max(1, swFirst - 1); Panel.Draw() end)
    swPrev:SetText("<")
    swPrev:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 7, -2)
    swNext = button(f, ARROW_W, 22, function() swFirst = swFirst + 1; Panel.Draw() end)   -- clamped by the next draw
    swNext:SetText(">")

    f:SetScript("OnShow", function() Panel.Draw() end)
    f:SetScript("OnHide", function()
        demo, pinned = nil, nil
        if f.docked then place() end           -- next time, the player's own place
        if GameTooltip:GetOwner() and (GameTooltip:GetOwner():GetParent() == child
            or GameTooltip:GetOwner() == ageBtn) then GameTooltip:Hide() end
    end)
    return f
end

--------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------

local function hideFrom(pool, from)
    for i = from, #pool do pool[i]:Hide() end
end

local function setPlate(text)
    plate.text:SetText(text .. " " .. AMBER .. L("BANK_WINDOW_READONLY") .. "|r")
    plate.mid:SetWidth((plate.text:GetStringWidth() or 0) + 20)
end

local function guildOf(b)
    if b.snap then return b.snap.src end
    local team = PP.Bank.TeamOf(b.key)
    if team then
        local t = PP.BankRecord.Team(team)
        return t and type(t.name) == "string" and t.name or nil
    end
    return PP.Directory.GUILD_NAME
end

-- The crest: the live tabard when the bank's guild is the player's own
-- (GetGuildTabardFiles takes no guild), else our emblem on Parse Partout's
-- cloth and border, never over a live tabard's mark (Astra on #220). Every
-- quarter is set each time, so nothing of the bank shown before stays.
--
-- Parse Partout's cloth and border come from its own tabard: read whenever
-- the window draws at home, kept for the account (`bankTabard`, display
-- only), so a core bank in another guild wears the guild's real colours.
-- An account never home since wears CREST_FILES' royal blue and gold.
local function tabardFiles()
    local fn = rawget(_G, "GetGuildTabardFiles")
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn) }
    if not r[1] then return nil end
    for i = 2, 7 do if API.IsSecret(r[i]) then return nil end end
    if not r[4] then return nil end            -- no emblem: the vault's white, not a tabard
    return { r[2], r[3], r[4], r[5], r[6], r[7] }
end
local function savedCloth()
    local t = db().bankTabard
    if type(t) ~= "table" then return nil end
    for i = 1, 4 do if type(t[i]) ~= "number" then return nil end end
    return { t[1], t[2], nil, nil, t[3], t[4] }
end
local function crest(src)
    local e = frame.emblem
    local here = API.GuildKey()
    local files
    local own = here and tabardFiles()
    if own then
        if src == here then files = own end
        if here == PP.Directory.GUILD_NAME and type(own[1]) == "number" and type(own[2]) == "number"
            and type(own[5]) == "number" and type(own[6]) == "number" then
            db().bankTabard = { own[1], own[2], own[5], own[6] }
        end
    end
    local live = files ~= nil
    files = files or savedCloth() or Panel.CREST_FILES
    local sets = { { e.cloth, files[1], files[2] }, { e.mark, files[3], files[4] }, { e.border, files[5], files[6] } }
    for _, s in ipairs(sets) do
        s[1][1]:SetTexture(s[2])
        s[1][2]:SetTexture(s[2])
        s[1][3]:SetTexture(s[3])
        s[1][4]:SetTexture(s[3])
    end
    e.crest:SetShown(not live)
    e.live = live
end

-- The gold as the vault shows it: gold, silver and copper, zeros included
-- (« 580 0 0 »), in the client's own coin strings (GetMoneyString's
-- GOLD_AMOUNT_TEXTURE and its two siblings). Without them, the client's
-- GetCoinTextureString, which leaves zeros out; « or inconnu » for `m-`.
function Panel.Coins(money)
    if type(money) ~= "number" then return PP.BankLive.Gold(money) end
    local g, sv, c = rawget(_G, "GOLD_AMOUNT_TEXTURE"), rawget(_G, "SILVER_AMOUNT_TEXTURE"), rawget(_G, "COPPER_AMOUNT_TEXTURE")
    if type(g) == "string" and type(sv) == "string" and type(c) == "string" then
        local ok, text = pcall(function()
            return g:format(math.floor(money / 10000), 0, 0) .. " " .. sv:format(math.floor(money / 100) % 100, 0, 0)
                .. " " .. c:format(money % 100, 0, 0)
        end)
        if ok then return text end
    end
    local okG, coin = false, nil
    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
        okG, coin = pcall(C_CurrencyInfo.GetCoinTextureString, money)
    end
    return okG and type(coin) == "string" and coin or PP.BankLive.Gold(money)
end

local function header(b, outside)
    nameFS:SetText(PP.BankLive.BankName(b.key, outside))
    local src = guildOf(b)
    srcFS:SetText(src and ("(" .. src .. ")") or "")
    crest(src)
    local snap = b.snap
    if snap then
        goldFS:SetText(Panel.Coins(snap.money))
        local st = GetServerTime()
        local age = L("BANK_WINDOW_AGE", PP.Annuaire.Ago(snap.at, st))
        if st - snap.at > Panel.STALE then age = STALE_COLOR .. age .. "|r" end
        ageBtn.text:SetText(age)
        ageBtn.tip = { L("BANK_WINDOW_RECORDER", PP.BankLive.Recorder(snap)),
                       L("BANK_WINDOW_FINGERPRINT", b.id and b.id.hash or "-") }
        ageBtn:Show()
    else
        goldFS:SetText("")
        ageBtn.text:SetText("")
        ageBtn.tip = nil
        ageBtn:Hide()
    end
    -- Hovered while the snapshot changed (a fresher one, another bank):
    -- the tooltip follows, or goes with the age (Codex on #220).
    if GameTooltip:GetOwner() == ageBtn then
        if ageBtn.tip then ageBtn:GetScript("OnEnter")(ageBtn) else GameTooltip:Hide() end
    end
    newerFS:SetText(b.newer and b.snap and L("BANK_WINDOW_NEWER") or "")
end

local function tabWidth(btn)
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

local function selectTab(btn, on)
    local fn = rawget(_G, on and "PanelTemplates_SelectTab" or "PanelTemplates_DeselectTab")
    if type(fn) == "function" and btn.LeftActive and pcall(fn, btn) then return end
    if on then btn:LockHighlight() else btn:UnlockHighlight() end
end

-- The bank tabs under the frame, one per bank. When they don't all fit
-- (a bank alt holding several ranks' snapshots, Codex on #220), arrows page
-- them, and a bank newly shown is brought into view.
local function switch(list, current)
    local n, widths, total, at = #list, {}, 0, 1
    for i, b in ipairs(list) do
        local btn = getBankBtn(i)
        btn.key = b.key
        btn:SetText(PP.BankLive.BankName(b.key, list.outside))
        widths[i] = tabWidth(btn)
        total = total + widths[i] + (i > 1 and 1 or 0)
        if b.key == current then at = i end
    end
    local first, last = 1, n
    local paged = total > Panel.SWITCH_W
    if paged then
        local room = Panel.SWITCH_W - 2 * (ARROW_W + 4)
        local function lastFrom(f)
            local used, l = 0, f
            for i = f, n do
                used = used + widths[i] + (i > f and 1 or 0)
                if used > room and i > f then break end
                l = i
            end
            return l
        end
        first = math.max(1, math.min(swFirst, n))
        while first > 1 and lastFrom(first - 1) >= n do first = first - 1 end   -- no room left empty at the end
        if current ~= swShown then             -- a bank newly shown comes into view; paging leaves it
            if at < first then first = at end
            while lastFrom(first) < at do first = first + 1 end
        end
        last = lastFrom(first)
    end
    swFirst, swShown = first, current
    local x = 7 + (paged and ARROW_W + 4 or 0)
    for i, b in ipairs(list) do
        local btn = bankBtns[i]
        if i >= first and i <= last then
            btn:ClearAllPoints()
            btn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", x, -30)
            x = x + widths[i] + 1
            selectTab(btn, b.key == current)
            btn:Show()
        else
            btn:Hide()
        end
    end
    hideFrom(bankBtns, n + 1)
    swPrev:SetShown(paged)
    swNext:SetShown(paged)
    if paged then
        swNext:ClearAllPoints()
        swNext:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", x + 3, -2)
        swPrev:SetEnabled(first > 1)
        swNext:SetEnabled(last < n)
    end
end

local function rail(pages, shown)
    for i, key in ipairs(pages) do
        local b = getRail(i)
        local meta = PP.BankTabs.Meta(key)
        b.key, b.tip = key, L(meta.label)
        b.icon:SetTexture(meta.icon)
        b:SetChecked(shown[key] == true)
        b.tab:Show()
        b:Show()
    end
    for i = #pages + 1, #railBtns do railBtns[i].tab:Hide(); railBtns[i]:Hide() end
end

-- The columns and the items. Un onglet: the guild bank's seven columns, its
-- fourteen slots across (six when it must scroll: the bar takes the
-- seventh's room). Côte à côte: two columns a tab, each tab's name above. A
-- tab longer than seven rows stacks another column art below, and the
-- scroll frame scrolls, its bar right of the columns; a full view never does.
Panel.SINGLE_SLOTS = 7 * 2 * ROWS
local function grid(paging)
    local n = math.max(1, #cols)
    local per = 2
    if n == 1 then per = #cols[1].entries > Panel.SINGLE_SLOTS and 6 or 7 end
    local panelW = per * (COL_W + COL_GAP) - COL_GAP
    local across = per * 2
    local blocks = 1
    for _, col in ipairs(cols) do blocks = math.max(blocks, math.ceil(math.ceil(#col.entries / across) / ROWS)) end
    local total = n * panelW + (n - 1) * PANEL_GAP
    local x0 = math.floor((Panel.GRID_W - total) / 2)
    scroll:Show()
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", GRID_X + x0, -(GRID_Y + (n > 1 and HEAD_H or SINGLE_DROP)))
    scroll:SetSize(total, COL_H)
    child:SetSize(total, blocks * COL_H)
    local ti, ci = 0, 0
    for p, col in ipairs(cols) do
        local px = (p - 1) * (panelW + PANEL_GAP)
        for blk = 0, blocks - 1 do
            for c = 0, per - 1 do
                ti = ti + 1
                local t = getColumn(ti)
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", child, "TOPLEFT", px + c * (COL_W + COL_GAP), -blk * COL_H)
                t:Show()
            end
        end
        if n > 1 then
            local h = getHead(p)
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", frame, "TOPLEFT", GRID_X + x0 + px, -GRID_Y)
            h:SetWidth(panelW)
            h.name:SetText(col.title)
            h.icon:SetTexture(col.icon)
            h:Show()
        end
        for k, e in ipairs(col.entries) do
            local i = k - 1
            local row, inRow = math.floor(i / across), i % across
            local c, sub = math.floor(inRow / 2), inRow % 2
            local blk, r = math.floor(row / ROWS), row % ROWS
            ci = ci + 1
            local cell = getCell(ci)
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", child, "TOPLEFT", px + c * (COL_W + COL_GAP) + SLOT_X + sub * SLOT_DX,
                          -(blk * COL_H + SLOT_Y + r * SLOT_DY))
            fill(cell, e)
            cell:Show()
        end
    end
    for i = ci + 1, #cells do
        if cells[i].tipFor then cellLeave(cells[i]) end
        cells[i].entry = nil
        cells[i]:Hide()
    end
    hideFrom(columns, ti + 1)
    hideFrom(heads, n > 1 and #cols + 1 or 1)
    prevBtn:SetShown(paging and true or false)
    nextBtn:SetShown(paging and true or false)
end

-- Nothing to lay out: a state's line in the black, no grid, no tools.
local function clearGrid()
    cols, window = {}, nil
    scroll:Hide()                              -- its bar goes with the grid (Codex on #220)
    for _, c in ipairs(cells) do
        if c.tipFor then cellLeave(c) end
        c.entry = nil
        c:Hide()
    end
    hideFrom(columns, 1)
    hideFrom(heads, 1)
    for _, b in ipairs(railBtns) do b.tab:Hide(); b:Hide() end
    prevBtn:Hide()
    nextBtn:Hide()
    searchBox:Hide()
    singleBtn:Hide()
    combinedBtn:Hide()
end

function Panel.Draw()
    if not frame or not frame:IsShown() then return end
    singleBtn:SetText(L("BANK_WINDOW_SINGLE"))
    combinedBtn:SetText(L("BANK_WINDOW_COMBINED"))
    if searchBox.Instructions then searchBox.Instructions:SetText(L("BANK_WINDOW_SEARCH")) end
    chosen(singleBtn, view() == "single")
    chosen(combinedBtn, view() == "combined")

    local list, why = demo, nil
    if not list then list, why = PP.BankLive.Banks() end
    local b
    if list then
        -- The pinned bank stays among the bank tabs until the window closes,
        -- whichever is selected (Codex on #225): the player can come back.
        local has = false
        for _, x in ipairs(list) do if x.key == pinned then has = true end end
        if pinned and not has then
            local copy = { outside = list.outside }
            for i, x in ipairs(list) do copy[i] = x end
            copy[#copy + 1] = { key = pinned, holders = 0 }
            list = copy
        end
        for _, x in ipairs(list) do if x.key == db().bankShown then b = x end end
        b = b or list[1]
    end
    shownKey, shownBank = b and b.key or nil, b
    switch(list or {}, shownKey)
    footerFS:SetText((b and b.pulling) and L("BANK_WINDOW_PULLING") or "")
    if not b then
        header({ key = "guild#0" }, false)
        nameFS:SetText("")
        srcFS:SetText("")
        setPlate(L("BANK_WINDOW_TITLE"))
        clearGrid()
        emptyFS:SetText(not list and L(why == "off" and "BANK_LIST_OFF" or "BANK_LIST_NOROSTER")
            or L(list.outside and "BANK_LIST_OUTSIDE_NONE" or "BANK_LIST_NOBANK"))
        emptyFS:Show()
        return
    end
    header(b, list.outside)
    if not b.snap then
        setPlate(PP.BankLive.BankName(b.key, list.outside))
        clearGrid()
        emptyFS:SetText(L(b.newest and "BANK_WINDOW_ANNOUNCED" or "BANK_WINDOW_NONE"))
        emptyFS:Show()
        return
    end
    local entries = PP.BankTabs.Entries(b.snap, itemInfo)
    if #entries == 0 then
        -- A record with no items: no tab bought, none the recorder could
        -- see, or an empty one; the snapshot can't say which (Astra on #220).
        setPlate(PP.BankLive.BankName(b.key, list.outside))
        clearGrid()
        emptyFS:SetText(L("BANK_WINDOW_NO_ITEMS"))
        emptyFS:Show()
        return
    end
    emptyFS:Hide()
    searchBox:Show()
    singleBtn:Show()
    combinedBtn:Show()

    local perTab, other = PP.BankTabs.Distribute(entries)
    local pages = PP.BankTabs.Pages(#PP.BankTabs.TABS, #other > 0)
    local sel = PP.BankTabs.RepairSelection(db().bankTabSel or 1, pages)
    db().bankTabSel = sel
    local keys = { sel }
    window = nil
    if view() == "combined" then
        local first, width = PP.BankTabs.CombinedWindow(pages, sel, Panel._first)
        Panel._first = first
        keys = {}
        for i = first, first + width - 1 do keys[#keys + 1] = pages[i] end
        window = { first = first, width = width, pages = pages }
        setPlate(L("BANK_WINDOW_COMBINED"))
    else
        setPlate(L(PP.BankTabs.Meta(sel).label))
    end
    local paging = window and #pages > PP.BankTabs.COMBINED
    if paging then
        prevBtn:SetEnabled(window.first > 1)
        nextBtn:SetEnabled(window.first + window.width - 1 < #pages)
    end
    cols = {}
    local shown = {}
    for _, key in ipairs(keys) do
        local meta = PP.BankTabs.Meta(key)
        cols[#cols + 1] = { key = key, title = L(meta.label), icon = meta.icon,
                            entries = key == "other" and other or perTab[key] or {} }
        shown[key] = true
    end
    rail(pages, shown)
    grid(paging)
    -- A tooltip still over the same item of the same bank: set again, its
    -- count current.
    local owner = GameTooltip:GetOwner()
    for _, c in ipairs(cells) do
        if c == owner and c.tipFor and c:IsShown() and c.entry then cellEnter(c) end
    end
end


-- The search dims what doesn't match, in every column on screen; it never
-- hides or reorders anything.
function Panel.Dim()
    for _, c in ipairs(cells) do
        if c:IsShown() and c.entry then
            local match = PP.BankTabs.Match(c.entry, query)
            c.icon:SetDesaturated(not match)
            c:SetAlpha(match and 1 or 0.3)
        end
    end
end

-- Combined's arrows: the window moves by one page, the selection with it.
function Panel.Step(delta)
    if not window then return end
    local i = window.first + (delta > 0 and window.width or -1)
    local key = window.pages[i]
    if not key then return end
    db().bankTabSel = key
    Panel.Draw()
end

-- An item's data arrived: one redraw on the next frame, with the tooltip set
-- again over its cell (the client rebuilds a cold tooltip and drops our line,
-- V10). Closed by then (a close, combat, the switch off: V4), nothing runs.
local function redrawSoon()
    if redrawQueued then return end
    redrawQueued = true
    C_Timer.After(0, function()
        redrawQueued = false
        if Panel.IsShown() then Panel.Draw() end      -- sets a hovered cell's tooltip again
    end)
end

--------------------------------------------------------------------------------
-- Opening and closing
--------------------------------------------------------------------------------

function Panel.IsShown() return frame ~= nil and frame:IsShown() end

local function blocked()
    return API.InCombat() or PP.BankLive.Loading()
end

-- Opens the window, on `key` when given (else the last bank shown). `exact`
-- (the vault's side tab): that bank or its empty state, never another.
function Panel.Open(key, exact)
    if not Panel.On() then API.Print(L("BANK_LIST_OFF")); return false end
    if blocked() then API.Print(L("BANK_WINDOW_COMBAT")); return false end
    if not frame then build(); place() end
    if key then db().bankShown = key end
    pinned = exact and key or nil
    if frame:IsShown() then Panel.Draw() else frame:Show() end
    if shownKey and not demo then PP.BankLive.Want(shownKey) end
    return true
end

-- The bank on screen, and whether the window is docked beside the vault.
function Panel.ShownKey() return Panel.IsShown() and shownKey or nil end
function Panel.Docked() return Panel.IsShown() and frame.docked == true end
-- The bank the vault's side tab opened the window on, while it is open.
function Panel.Pinned() return Panel.IsShown() and pinned or nil end

function Panel.Close()
    if frame and frame:IsShown() then frame:Hide() end
end

-- BankDemo (dev builds): the window on an invented list, until it closes.
-- Nothing of it is stored, sent or announced.
function Panel.ShowDemo(list)
    if not Panel.On() or blocked() then return false end
    if not frame then build(); place() end
    demo = list
    db().bankShown = list[1] and list[1].key
    if frame:IsShown() then Panel.Draw() else frame:Show() end
    return true
end

function Panel.Toggle()
    if Panel.IsShown() then Panel.Close() else Panel.Open() end
end

-- The language changed: every text again.
function Panel.Refresh()
    if Panel.IsShown() then Panel.Draw() end
end

-- Docked beside another frame (the vault, D2): our own SetPoint, never saved
-- over the player's place (V9), clear of the vault's side tabs and ours (42
-- wide from its right edge, -1). Too wide for the screen, our rail
-- included: the usual place. Undocked when the window hides or is dragged.
Panel.DOCK_GAP = 44
Panel.RAIL_W = 41
function Panel.DockBeside(other)
    if not frame or not other then return end
    local right, sw = other:GetRight(), UIParent:GetWidth()
    if not right or not sw or right + Panel.DOCK_GAP + Panel.WIDTH + Panel.RAIL_W > sw then
        if frame.docked then place() end
        return
    end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", other, "TOPRIGHT", Panel.DOCK_GAP, 0)
    frame.docked = true
end

--------------------------------------------------------------------------------
-- Wiring
--------------------------------------------------------------------------------

local function changed()
    if Panel.IsShown() then Panel.Draw() end
end
PP.BankRecord.OnChange(changed)
PP.BankLive.OnChange(function(what)
    changed()
    if what == "heard" and Panel.IsShown() and shownKey and not demo then PP.BankLive.Want(shownKey) end
end)
PP.Roster.OnChange(function(what)
    if what == "rows" or what == "guild" then changed() end
end)

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, id, ok)
    if event == "ITEM_DATA_LOAD_RESULT" then
        if API.IsSecret(id) or pending[id] == nil then return end
        pending[id] = false                    -- settled: never asked again at once
        if Panel.IsShown() then redrawSoon() end
    elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_LEAVING_WORLD" then
        Panel.Close()                          -- nothing in combat or a loading screen (V4)
    end
end)
API.RegisterEvents(events, { "ITEM_DATA_LOAD_RESULT", "PLAYER_REGEN_DISABLED", "PLAYER_LEAVING_WORLD" })

-- The switch (Settings.SetBank): off closes the window.
function Panel.Toggled()
    if not Panel.On() then Panel.Close() end
end

Panel._test = {
    frame = function() return frame end,
    cells = function() return cells end,
    heads = function() return heads end,
    columns = function() return columns end,
    scroll = function() return scroll end,
    emblem = function() return frame and frame.emblem end,
    rail = function() return railBtns end,
    banks = function() return bankBtns end,
    shown = function() return shownKey end,
    search = function() return searchBox end,
    texts = function() return { name = nameFS, src = srcFS, gold = goldFS, age = ageBtn, newer = newerFS,
                               empty = emptyFS, footer = footerFS, plate = plate and plate.text } end,
    buttons = function() return { single = singleBtn, combined = combinedBtn, prev = prevBtn, next = nextBtn,
                                  swPrev = swPrev, swNext = swNext } end,
    pending = function() return pending end,
}
