-- BankPanel.lua: the bank window (#189, docs/CORE-BANK.md section 7). A native
-- portrait frame (Window.lua's pattern), built on first show: the bank's name,
-- its guild, its gold and its age; Single and Combined, the search; the grid
-- of item cells (AltStable's Warband Bank look); the tabs' rail; the bottom
-- switch, one button per bank the player may see. Read only.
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

Panel.WIDTH, Panel.HEIGHT = 800, 580
local FRAME_NAME = "ParsePartoutBank"
local PAD, ICON, STRIDE = 12, 34, 40
local HEAD_H = 92          -- the header and the controls row, from the content's top
local TITLE_H = 26         -- a tab's title above its grid
local FOOT_H = 40          -- the bottom switch and the footer
local RAIL_W, RAIL_BTN = 52, 38
local SCROLL_W = 22
local COL_GAP = 16
local ARROW_W = 24
Panel.STALE = 7 * 86400    -- past this, the age is drawn in orange (AltStable's BANK_STALE)
local STALE_COLOR = "|cffff9933"
local GOLD = { 0.91, 0.69, 0.23 }
-- The square frame Blizzard's own square item icons wear (the Black Market,
-- the mount journal), tinted by quality. The item buttons' atlas,
-- auctionhouse-itemicon-border-white, draws a circle on Forever (the owner's
-- screenshots, 2026-12-17).
local SQUARE_EDGE = "Interface\\Common\\WhiteIconFrame"

local frame, content, scroll, child, emptyFS, newerFS, footerFS, searchBox
local nameFS, srcFS, goldFS, ageBtn, singleBtn, combinedBtn, prevBtn, nextBtn
local cells, heads, railBtns, bankBtns = {}, {}, {}, {}
local redrawQueued = false
local pending = {}         -- item id -> true while asked, false once answered
local cols, window, shownKey, shownBank = {}, nil, nil, nil
local swPrev, swNext, swFirst, swShown = nil, nil, 1, nil   -- the bank switch's arrows, its first button, the bank it last brought into view
Panel.SWITCH_W = Panel.WIDTH - 6 - 2 * PAD - 120   -- the row's room, the footer's text kept clear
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

local function view() return db().bankView == "combined" and "combined" or "single" end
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

local function getCell(i)
    local c = cells[i]
    if c then return c end
    c = CreateFrame("Button", nil, child)
    c:SetSize(ICON, ICON)
    c.bg = c:CreateTexture(nil, "BACKGROUND")
    c.bg:SetPoint("TOPLEFT", -2, 2)
    c.bg:SetPoint("BOTTOMRIGHT", 2, -2)
    c.bg:SetAtlas("bags-item-slot64")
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

-- One cell, an item or (nil) an empty slot. A cell that changes item, or
-- empties, loses the tooltip it had (V10).
local function fill(c, e)
    if c.tipFor and (not e or tostring(shownKey) .. "|" .. e.key ~= c.tipFor) then cellLeave(c) end
    c.entry = e
    if e then
        c.icon:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        c.icon:Show()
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
    else
        c.icon:Hide()
        c.border:Hide()
        c.count:SetText("")
        c:SetAlpha(1)
    end
end

local function getHead(i)
    local h = heads[i]
    if h then return h end
    h = CreateFrame("Frame", nil, content)
    h:SetHeight(TITLE_H)
    h.icon = h:CreateTexture(nil, "ARTWORK")
    h.icon:SetSize(20, 20)
    h.name = h:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    heads[i] = h
    return h
end

local function getRail(i)
    local b = railBtns[i]
    if b then return b end
    b = CreateFrame("Button", nil, content)
    b:SetSize(RAIL_BTN, RAIL_BTN)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints(b)
    b.edge = b:CreateTexture(nil, "OVERLAY")
    b.edge:SetPoint("TOPLEFT", -2, 2)
    b.edge:SetPoint("BOTTOMRIGHT", 2, -2)
    b.edge:SetTexture(SQUARE_EDGE)
    b.edge:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
    b:SetScript("OnClick", function(self)
        db().bankTabSel = self.key
        Panel.Draw()
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(self.tip or "", 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
    railBtns[i] = b
    return b
end

local function getBankBtn(i)
    local b = bankBtns[i]
    if b then return b end
    b = button(content, 180, 24, function(self)
        db().bankShown = self.key
        Panel.Draw()
        if not demo then PP.BankLive.Want(self.key) end
    end)
    bankBtns[i] = b
    return b
end

local function build()
    local f, native = API.SafeFrame("Frame", UIParent, "PortraitFrameTemplate", "PortraitContainer", FRAME_NAME)
    f:SetSize(Panel.WIDTH, Panel.HEIGHT)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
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
    if native and f.SetPortraitToAsset then
        f:SetPortraitToAsset(PP.Window.PORTRAIT)
    else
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
    frame = f

    content = CreateFrame("Frame", nil, f)
    content:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -22)
    content:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)
    content:SetFrameLevel(f:GetFrameLevel() + 2)

    -- The header: the bank and its guild, the gold, the age.
    nameFS = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
    nameFS:SetPoint("TOPLEFT", content, "TOPLEFT", 60, -10)
    srcFS = content:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    srcFS:SetPoint("LEFT", nameFS, "RIGHT", 8, 0)
    goldFS = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    goldFS:SetPoint("TOPRIGHT", content, "TOPRIGHT", -PAD, -12)
    ageBtn = CreateFrame("Button", nil, content)
    ageBtn:SetSize(260, 16)
    ageBtn:SetPoint("TOPLEFT", nameFS, "BOTTOMLEFT", 0, -4)
    ageBtn.text = ageBtn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    ageBtn.text:SetPoint("LEFT", ageBtn, "LEFT", 0, 0)
    ageBtn:SetScript("OnEnter", function(self)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        for i, line in ipairs(self.tip) do
            if i == 1 then GameTooltip:SetText(line, 1, 1, 1) else GameTooltip:AddLine(line, 0.8, 0.8, 0.8, true) end
        end
        GameTooltip:Show()
    end)
    ageBtn:SetScript("OnLeave", function(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
    newerFS = content:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    newerFS:SetPoint("TOPRIGHT", goldFS, "BOTTOMRIGHT", 0, -6)
    newerFS:SetTextColor(GOLD[1], GOLD[2], GOLD[3])

    -- The controls row: Single, Combined, the search.
    singleBtn = button(content, 110, 22, function() db().bankView = "single"; Panel.Draw() end)
    singleBtn:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -56)
    combinedBtn = button(content, 110, 22, function() db().bankView = "combined"; Panel.Draw() end)
    combinedBtn:SetPoint("LEFT", singleBtn, "RIGHT", 6, 0)
    searchBox = API.SafeFrame("EditBox", content, "SearchBoxTemplate", "Instructions")
    searchBox:SetSize(220, 20)
    searchBox:SetAutoFocus(false)
    searchBox:SetPoint("TOPRIGHT", content, "TOPRIGHT", -PAD - 4, -57)
    searchBox:HookScript("OnTextChanged", function(self)     -- the template keeps its own (CraftersPanel's way)
        query = self:GetText() or ""
        Panel.Dim()
    end)

    -- Combined's paging arrows.
    prevBtn = button(content, ARROW_W, 22, function() Panel.Step(-1) end)
    prevBtn:SetText("<")
    nextBtn = button(content, ARROW_W, 22, function() Panel.Step(1) end)
    nextBtn:SetText(">")

    -- The bank switch's arrows, shown only when its buttons don't fit.
    swPrev = button(content, ARROW_W, 22, function() swFirst = math.max(1, swFirst - 1); Panel.Draw() end)
    swPrev:SetText("<")
    swPrev:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", PAD, 9)
    swNext = button(content, ARROW_W, 22, function() swFirst = swFirst + 1; Panel.Draw() end)   -- clamped by the next draw
    swNext:SetText(">")

    -- The grid: a scroll frame, its child holding every row.
    scroll = CreateFrame("ScrollFrame", nil, content, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -(HEAD_H + TITLE_H))
    scroll:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -(RAIL_W + SCROLL_W), FOOT_H)
    if scroll.ScrollBar and scroll.ScrollBar.SetHideIfUnscrollable then scroll.ScrollBar:SetHideIfUnscrollable(true) end
    child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)

    emptyFS = content:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    emptyFS:SetPoint("CENTER", scroll, "CENTER", 0, 0)
    emptyFS:SetWidth(460)

    footerFS = content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    footerFS:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -PAD, 12)

    f:SetScript("OnShow", function() Panel.Draw() end)
    f:SetScript("OnHide", function()
        demo = nil
        if GameTooltip:GetOwner() and (GameTooltip:GetOwner():GetParent() == child
            or GameTooltip:GetOwner() == ageBtn) then GameTooltip:Hide() end
    end)
    return f
end

--------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------

local function title()
    local t = L("BANK_WINDOW_TITLE")
    if frame.native and frame.SetTitle then frame:SetTitle(t)
    elseif frame.fallbackTitle then frame.fallbackTitle:SetText(t) end
end

local function hideFrom(pool, from)
    for i = from, #pool do pool[i]:Hide() end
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

local function header(b, outside)
    nameFS:SetText(PP.BankLive.BankName(b.key, outside))
    local src = guildOf(b)
    srcFS:SetText(src and ("(" .. src .. ")") or "")
    local snap = b.snap
    if snap then
        local money = type(snap.money) == "number" and C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString
        local okG, coin = false, nil
        if money then okG, coin = pcall(C_CurrencyInfo.GetCoinTextureString, snap.money) end
        goldFS:SetText(okG and type(coin) == "string" and coin or PP.BankLive.Gold(snap.money))
        local st = GetServerTime()
        local age = L("BANK_WINDOW_AGE", PP.Annuaire.Ago(snap.at, st))
        if st - snap.at > Panel.STALE then age = STALE_COLOR .. age .. "|r" end
        ageBtn.text:SetText(age)
        ageBtn.tip = { L("BANK_WINDOW_RECORDER", PP.BankLive.Recorder(snap)),
                       L("BANK_WINDOW_FINGERPRINT", b.id and b.id.hash or "-") }
        ageBtn:Show()
    else
        goldFS:SetText("")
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

-- The bottom switch: one button per bank. When they don't all fit in the
-- row (a bank alt holding several ranks' snapshots, Codex on #220), arrows
-- page it, and the bank shown is always on screen.
local function switch(list, current)
    local n, widths, total, at = #list, {}, 0, 1
    for i, b in ipairs(list) do
        local btn = getBankBtn(i)
        btn.key = b.key
        btn:SetText(PP.BankLive.BankName(b.key, list.outside))
        local fs = btn:GetFontString()
        widths[i] = math.max(140, (fs and fs:GetStringWidth() or 120) + 28)
        btn:SetWidth(widths[i])
        total = total + widths[i] + (i > 1 and 6 or 0)
        if b.key == current then at = i end
    end
    local first, last = 1, n
    local paged = total > Panel.SWITCH_W
    if paged then
        local room = Panel.SWITCH_W - 2 * (ARROW_W + 6)
        local function lastFrom(f)
            local used, l = 0, f
            for i = f, n do
                used = used + widths[i] + (i > f and 6 or 0)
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
    local x = PAD + (paged and ARROW_W + 6 or 0)
    for i, b in ipairs(list) do
        local btn = bankBtns[i]
        if i >= first and i <= last then
            btn:ClearAllPoints()
            btn:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", x, 8)
            x = x + widths[i] + 6
            if b.key == current then btn:LockHighlight() else btn:UnlockHighlight() end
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
        swNext:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", x, 9)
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
        b.edge:SetShown(shown[key] == true)
        b:ClearAllPoints()
        b:SetPoint("TOPRIGHT", content, "TOPRIGHT", -(RAIL_W - RAIL_BTN) / 2, -(HEAD_H + (i - 1) * (RAIL_BTN + 8)))
        b:Show()
    end
    hideFrom(railBtns, #pages + 1)
end

-- The columns into the scroll child: every row, at least enough to fill the
-- view, so a tab reads as a bank with empty slots.
local function grid()
    local width = (scroll:GetWidth() or 0)
    if width < STRIDE then width = Panel.WIDTH - 2 * PAD - RAIL_W - SCROLL_W end
    local paging = window and #window.pages > PP.BankTabs.COMBINED
    local left = paging and ARROW_W or 0
    local usable = width - (paging and 2 * ARROW_W or 0)
    local n = math.max(1, #cols)
    local colW = (usable - (n - 1) * COL_GAP) / n
    local perRow = math.max(1, math.floor((colW + (STRIDE - ICON)) / STRIDE))
    local visible = math.max(1, math.floor(((scroll:GetHeight() or 0) + (STRIDE - ICON)) / STRIDE))
    local rows = visible
    for _, col in ipairs(cols) do rows = math.max(rows, math.ceil(#col.entries / perRow)) end
    child:SetSize(width, rows * STRIDE - (STRIDE - ICON))   -- no trailing gap: a full view never scrolls
    local ci = 0
    for c, col in ipairs(cols) do
        local x0 = left + (c - 1) * (colW + COL_GAP)
        local gridW = perRow * STRIDE - (STRIDE - ICON)
        local gx = x0 + math.floor((colW - gridW) / 2)
        local h = getHead(c)
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", scroll, "TOPLEFT", x0, TITLE_H)
        h:SetWidth(colW)
        h.name:SetText(col.title)
        h.icon:SetTexture(col.icon)
        h.icon:ClearAllPoints()
        h.name:ClearAllPoints()
        if n > 1 then
            h.icon:SetPoint("LEFT", h, "LEFT", 0, 0)
            h.icon:Show()
            h.name:SetPoint("LEFT", h.icon, "RIGHT", 6, 0)
        else
            h.icon:Hide()
            h.name:SetPoint("CENTER", h, "CENTER", 0, 0)
        end
        h:Show()
        for r = 0, rows - 1 do
            for k = 1, perRow do
                ci = ci + 1
                local cell = getCell(ci)
                cell:ClearAllPoints()
                cell:SetPoint("TOPLEFT", child, "TOPLEFT", gx + (k - 1) * STRIDE, -(r * STRIDE))
                fill(cell, col.entries[r * perRow + k])
                cell:Show()
            end
        end
    end
    hideFrom(cells, ci + 1)
    hideFrom(heads, #cols + 1)
    if paging then
        prevBtn:ClearAllPoints()
        prevBtn:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, TITLE_H - 2)
        nextBtn:ClearAllPoints()
        nextBtn:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 0, TITLE_H - 2)
    end
end

local function clearGrid()
    cols, window = {}, nil
    for _, c in ipairs(cells) do if c.tipFor then cellLeave(c) end end
    hideFrom(cells, 1)
    hideFrom(heads, 1)
    hideFrom(railBtns, 1)
    prevBtn:Hide()
    nextBtn:Hide()
end

function Panel.Draw()
    if not frame or not frame:IsShown() then return end
    title()
    singleBtn:SetText(L("BANK_WINDOW_SINGLE"))
    combinedBtn:SetText(L("BANK_WINDOW_COMBINED"))
    if searchBox.Instructions then searchBox.Instructions:SetText(L("BANK_WINDOW_SEARCH")) end
    if view() == "combined" then combinedBtn:LockHighlight(); singleBtn:UnlockHighlight()
    else singleBtn:LockHighlight(); combinedBtn:UnlockHighlight() end

    local list, why = demo, nil
    if not list then list, why = PP.BankLive.Banks() end
    local b
    if list then
        for _, x in ipairs(list) do if x.key == db().bankShown then b = x end end
        b = b or list[1]
    end
    shownKey, shownBank = b and b.key or nil, b
    switch(list or {}, shownKey)
    footerFS:SetText(L("BANK_WINDOW_READONLY") .. ((b and b.pulling) and ("  ·  " .. L("BANK_WINDOW_PULLING")) or ""))
    if not b then
        header({ key = "guild#0" }, false)
        nameFS:SetText(L("BANK_WINDOW_TITLE"))
        srcFS:SetText("")
        clearGrid()
        emptyFS:SetText(not list and L(why == "off" and "BANK_LIST_OFF" or "BANK_LIST_NOROSTER")
            or L(list.outside and "BANK_LIST_OUTSIDE_NONE" or "BANK_LIST_NOBANK"))
        emptyFS:Show()
        return
    end
    header(b, list.outside)
    if not b.snap then
        clearGrid()
        emptyFS:SetText(L(b.newest and "BANK_WINDOW_ANNOUNCED" or "BANK_WINDOW_NONE"))
        emptyFS:Show()
        return
    end
    local entries = PP.BankTabs.Entries(b.snap, itemInfo)
    if #entries == 0 then
        -- A record with no items: no tab bought, none the recorder could
        -- see, or an empty one; the snapshot can't say which (Astra on #220).
        clearGrid()
        emptyFS:SetText(L("BANK_WINDOW_NO_ITEMS"))
        emptyFS:Show()
        return
    end
    emptyFS:Hide()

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
    end
    local paging = window and #pages > PP.BankTabs.COMBINED
    prevBtn:SetShown(paging and true or false)
    nextBtn:SetShown(paging and true or false)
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
    grid()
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

-- Opens the window, on `key` when given (else the last bank shown).
function Panel.Open(key)
    if not Panel.On() then API.Print(L("BANK_LIST_OFF")); return false end
    if blocked() then API.Print(L("BANK_WINDOW_COMBAT")); return false end
    if not frame then build(); place() end
    if key then db().bankShown = key end
    if frame:IsShown() then Panel.Draw() else frame:Show() end
    if shownKey and not demo then PP.BankLive.Want(shownKey) end
    return true
end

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
-- over the player's place (V9). Too wide for the screen: the usual place.
function Panel.DockBeside(other)
    if not frame or not other then return end
    local right, sw = other:GetRight(), UIParent:GetWidth()
    if not right or not sw or right + 40 + Panel.WIDTH > sw then return place() end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", other, "TOPRIGHT", 40, 0)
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
    rail = function() return railBtns end,
    banks = function() return bankBtns end,
    shown = function() return shownKey end,
    search = function() return searchBox end,
    texts = function() return { name = nameFS, src = srcFS, gold = goldFS, age = ageBtn, newer = newerFS,
                               empty = emptyFS, footer = footerFS } end,
    buttons = function() return { single = singleBtn, combined = combinedBtn, prev = prevBtn, next = nextBtn,
                                  swPrev = swPrev, swNext = swNext } end,
    pending = function() return pending end,
}
