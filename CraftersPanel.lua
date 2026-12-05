-- CraftersPanel.lua: what the guild crafters' page and drawer show (#8,
-- docs/CRAFTERS.md section 4), laid out on the owner's mockup
-- (docs/images/crafters-mockup.jpg) in the game's own art:
--   - the page: "Artisans de la guilde" and Parse Partout over a search box,
--     the profession dropdown and the Filters menu; the categories on the
--     left in the auction house's navigation buttons (its atlases, three
--     levels); the items on the right, Objet / Niveau / En ligne / Artisans,
--     sortable, in the auction house's striped rows;
--   - the drawer, "Détails de la recette": the item, its materials (Sacs /
--     Requis), the guild's crafters (online, on an alt, unknown, offline),
--     Chuchoter on the ones playing, Masquer hors ligne.
-- CraftersLive answers every question; this file only draws.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local L = function(...) return PP.L(...) end
local Live = PP.CraftersLive
local Panel = {}
PP.CraftersPanel = Panel

Panel.ROW_H = 24           -- an item row
Panel.NODE_H = 24          -- a category
Panel.ICON = 20
Panel.CATS_W = 172         -- the categories' inset
Panel.TOP = 80             -- the insets' top, under the header and the bar
Panel.COLS = { level = 52, online = 60, crafters = 64 }   -- from the right; the item takes the rest
Panel.NO_VALUE = "—"
Panel.GREEN = "|cff1eff00"
Panel.RED = "|cffff2020"
Panel.ORANGE = "|cffff9933"
Panel.GREY = "|cff808080"
-- The categories' art (Blizzard_AuctionHouseCategoriesList.lua, AuctionHouseFilterButton_SetUp).
Panel.NAV = {
    { normal = "auctionhouse-nav-button", select = "auctionhouse-nav-button-select",
      highlight = "auctionhouse-nav-button-highlight", text = 8, font = "GameFontNormalSmall" },
    { normal = "auctionhouse-nav-button-secondary", select = "auctionhouse-nav-button-secondary-select",
      highlight = "auctionhouse-nav-button-secondary-highlight", text = 18, font = "GameFontHighlightSmall" },
    { lines = "auctionhouse-nav-button-tertiary-filterline", select = "auctionhouse-ui-row-select",
      highlight = "auctionhouse-ui-row-highlight", text = 26, font = "GameFontHighlightSmall" },
}
Panel.ARROW = "Interface\\ChatFrame\\ChatFrameExpandArrow"
Panel.DOTS = { online = "Interface\\COMMON\\Indicator-Green", alt = "Interface\\COMMON\\Indicator-Yellow",
               unknown = "Interface\\COMMON\\Indicator-Gray", offline = "Interface\\COMMON\\Indicator-Gray" }
-- The first click on a column sorts it this way: the item A to Z, numbers highest first.
Panel.FIRST_DESC = { name = false, level = false, online = true, crafters = true }

-- What the player picked, for the session.
local view = { node = "all", open = {}, text = "", line = nil, known = false, online = false, reagents = false,
               by = "name", desc = false, selected = nil }
Panel._view = view

local ui                    -- the page's widgets
local du                    -- the drawer's widgets
local pools = {}            -- the drawer's elements by kind: { free frames }
local used = {}

local function font(parent, object, justify)
    local fs = parent:CreateFontString(nil, "ARTWORK", object)
    if justify then fs:SetJustifyH(justify) end
    return fs
end

local function atlas(tex, name)
    local ct = rawget(_G, "C_Texture")
    local info = type(ct) == "table" and ct.GetAtlasInfo and ct.GetAtlasInfo(name)
    if info then tex:SetAtlas(name) return true end
    return false
end

local function hideTip() GameTooltip:Hide() end

-- An item's quality colour, or white.
local function qualityColor(item)
    local ci = rawget(_G, "C_Item")
    if not (item and type(ci) == "table" and ci.GetItemQualityByID and ci.GetItemQualityColor) then return 1, 1, 1 end
    local okQ, q = pcall(ci.GetItemQualityByID, item)
    if not okQ or API.IsSecret(q) or type(q) ~= "number" then return 1, 1, 1 end
    local okC, r, g, b = pcall(ci.GetItemQualityColor, q)
    if not okC or type(r) ~= "number" then return 1, 1, 1 end
    return r, g, b
end

local function spellIcon(spell)
    local cs = rawget(_G, "C_Spell")
    if type(cs) ~= "table" or not cs.GetSpellTexture then return nil end
    local ok, icon = pcall(cs.GetSpellTexture, spell)
    return ok and not API.IsSecret(icon) and icon or nil
end

local function spellName(spell)
    local cs = rawget(_G, "C_Spell")
    if type(cs) ~= "table" or not cs.GetSpellName then return nil end
    local ok, n = pcall(cs.GetSpellName, spell)
    return ok and not API.IsSecret(n) and type(n) == "string" and n ~= "" and n or nil
end

local function itemIcon(item)
    local ci = rawget(_G, "C_Item")
    if type(ci) ~= "table" or not ci.GetItemIconByID then return nil end
    local ok, icon = pcall(ci.GetItemIconByID, item)
    return ok and not API.IsSecret(icon) and icon or nil
end

local function iconOf(row)
    if row.item then return row.icon or itemIcon(row.item) end
    return spellIcon(row.enchant)
end

local function itemName(item)
    local ci = rawget(_G, "C_Item")
    if type(ci) ~= "table" or not ci.GetItemNameByID then return nil end
    local ok, n = pcall(ci.GetItemNameByID, item)
    return ok and not API.IsSecret(n) and type(n) == "string" and n or nil
end

local function classColored(c)
    local colors = rawget(_G, "RAID_CLASS_COLORS")
    local col = type(colors) == "table" and c.classToken and colors[c.classToken]
    local name = PP.Annuaire.Esc(c.name or "?")
    if col and col.colorStr then return "|c" .. col.colorStr .. name .. "|r" end
    return name
end

--------------------------------------------------------------------------------
-- The categories
--------------------------------------------------------------------------------

-- A node's name, from the client (section 4): an AUCTION_* global, a
-- subclass's name, a slot's.
function Panel.NodeLabel(node)
    local lb = node.label
    if lb.global then return rawget(_G, lb.global) or lb.global end
    local names = lb.names or {}
    if lb.slot then
        local equip = PP.CraftersData.SLOT_GLOBAL[names[3] or ""]
        return equip and rawget(_G, equip) or tostring(names[3])
    end
    local f = node.filters[1]
    local class, sub = lb.class or (f and f[1]), lb.s or (f and f[2])
    local ci = rawget(_G, "C_Item")
    if type(ci) == "table" and ci.GetItemSubClassInfo and class and sub then
        local ok, n = pcall(ci.GetItemSubClassInfo, class, sub)
        if ok and not API.IsSecret(n) and type(n) == "string" and n ~= "" then return n end
    end
    return tostring(names[2] or sub)
end

-- The categories as list elements: Tous les objets, Favoris, the tree's
-- non-empty nodes (a folded node hides its own), then Enchantements.
function Panel.Nodes()
    local out = {
        { id = "all", depth = 1, label = L("CRAFTERS_ALL") },
        { id = "fav", depth = 1, label = L("CRAFTERS_FAVORITES"), star = true },
    }
    local tree = Live.Tree()
    local function walk(list)
        for _, n in ipairs(list) do
            if n.count > 0 then
                local kids = 0
                for _, k in ipairs(n.kids) do if k.count > 0 then kids = kids + 1 end end
                out[#out + 1] = { id = n.id, depth = math.min(n.depth, 3), label = Panel.NodeLabel(n),
                                  fold = kids > 0, open = view.open[n.id] == true }
                if kids > 0 and view.open[n.id] then walk(n.kids) end
            end
        end
    end
    if tree then walk(tree.roots) end
    out[#out + 1] = { id = "ench", depth = 1, label = L("CRAFTERS_ENCHANTS") }
    return out
end

function Panel.SelectNode(id)
    if view.node == id and view.open[id] then
        view.open[id] = nil            -- the selected one again folds it
    else
        view.open[id] = true
    end
    view.node = id
    Panel.Redraw()
end

local function initNode(b, el)
    b.el = el
    if not b.built then
        b.built = true
        b.normal = b:CreateTexture(nil, "BACKGROUND")
        b.lines = b:CreateTexture(nil, "BACKGROUND")
        b.hl = b:CreateTexture(nil, "BORDER")
        b.hl:Hide()
        b.sel = b:CreateTexture(nil, "ARTWORK")
        b.sel:SetBlendMode("ADD")
        b.label = font(b, "GameFontNormalSmall", "LEFT")
        b.arrow = b:CreateTexture(nil, "OVERLAY")
        b.arrow:SetSize(10, 10)
        b.star = b:CreateTexture(nil, "OVERLAY")
        b.star:SetSize(16, 16)
        b.star:SetPoint("RIGHT", b, "RIGHT", -8, 0)
        b:SetScript("OnEnter", function(self) self.hl:Show() end)
        b:SetScript("OnLeave", function(self) self.hl:Hide() end)
        b:SetScript("OnClick", function(self) Panel.SelectNode(self.el.id) end)
    end
    local art = Panel.NAV[el.depth] or Panel.NAV[3]
    local w = (b:GetWidth() or 0) > 0 and b:GetWidth() or (Panel.CATS_W - 30)
    b.normal:ClearAllPoints()
    b.normal:SetPoint("TOPLEFT", b, "TOPLEFT", el.depth == 2 and 1 or -2, 0)
    b.normal:SetSize(w + 4, Panel.NODE_H + 8)
    b.normal:SetShown(art.normal ~= nil and atlas(b.normal, art.normal))
    b.lines:ClearAllPoints()
    b.lines:SetPoint("LEFT", b, "LEFT", 18, 3)
    b.lines:SetShown(art.lines ~= nil and atlas(b.lines, art.lines))
    local inset = el.depth == 1 and 0 or 10
    for _, t in ipairs({ b.hl, b.sel }) do
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", b, "TOPLEFT", inset, 0)
        t:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 2)
    end
    atlas(b.hl, art.highlight)
    atlas(b.sel, art.select)
    b.sel:SetShown(view.node == el.id)
    b.label:SetFontObject(art.font)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", b, "LEFT", art.text + (el.fold and 12 or 0), 1)
    b.label:SetPoint("RIGHT", b, "RIGHT", el.star and -26 or -6, 1)
    b.label:SetText(el.label)
    b.arrow:SetShown(el.fold == true)
    if el.fold then
        b.arrow:ClearAllPoints()
        b.arrow:SetPoint("LEFT", b, "LEFT", art.text - 2, 1)
        b.arrow:SetTexture(Panel.ARROW)
        b.arrow:SetRotation(el.open and -math.pi / 2 or 0)
    end
    b.star:SetShown(el.star == true)
    if el.star then atlas(b.star, "auctionhouse-icon-favorite") end
end
Panel.InitNode = initNode

--------------------------------------------------------------------------------
-- The items
--------------------------------------------------------------------------------

-- A count as the list shows it: "—" without the pack, green when someone is.
local function countText(n, green)
    if n == nil then return Panel.NO_VALUE end
    if green and n > 0 then return Panel.GREEN .. n .. "|r" end
    return tostring(n)
end

local function rowTip(b)
    local row = b.el.row
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    if row.item then GameTooltip:SetItemByID(row.item) else GameTooltip:SetSpellByID(row.enchant) end
    local c = Live.Counts(row)
    if c then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L("CRAFTERS_TIP_COUNTS", c.online, c.total), 1, 0.82, 0)
        local names = Live.OnlineNames(row)
        if #names > 0 then GameTooltip:AddLine(table.concat(names, ", "), 0.12, 1, 0) end
    end
    GameTooltip:AddLine(L(Live.Favorite(row.key) and "CRAFTERS_TIP_UNFAV" or "CRAFTERS_TIP_FAV"), 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

function Panel.Select(row)
    view.selected = row and row.key or nil
    Panel.Redraw()
    if row then PP.CraftersTab.OpenDrawer() end
end

local function initRow(b, el)
    b.el = el
    if not b.built then
        b.built = true
        b.stripe = b:CreateTexture(nil, "BACKGROUND")
        b.stripe:SetAllPoints(b)
        b.hl = b:CreateTexture(nil, "BORDER")
        b.hl:SetAllPoints(b)
        b.hl:SetBlendMode("ADD")
        b.hl:Hide()
        atlas(b.hl, "auctionhouse-ui-row-highlight")
        b.sel = b:CreateTexture(nil, "ARTWORK")
        b.sel:SetAllPoints(b)
        b.sel:SetBlendMode("ADD")
        atlas(b.sel, "auctionhouse-ui-row-select")
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(Panel.ICON, Panel.ICON)
        b.icon:SetPoint("LEFT", b, "LEFT", 4, 0)
        b.name = font(b, "GameFontHighlight", "LEFT")
        b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
        b.name:SetWordWrap(false)
        b.level = font(b, "GameFontHighlight", "CENTER")
        b.online = font(b, "GameFontHighlight", "CENTER")
        b.crafters = font(b, "GameFontHighlight", "CENTER")
        local C = Panel.COLS
        b.crafters:SetPoint("RIGHT", b, "RIGHT", -4, 0)
        b.crafters:SetWidth(C.crafters)
        b.online:SetPoint("RIGHT", b.crafters, "LEFT", 0, 0)
        b.online:SetWidth(C.online)
        b.level:SetPoint("RIGHT", b.online, "LEFT", 0, 0)
        b.level:SetWidth(C.level)
        b.name:SetPoint("RIGHT", b.level, "LEFT", -4, 0)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnEnter", function(self) self.hl:Show(); rowTip(self) end)
        b:SetScript("OnLeave", function(self) self.hl:Hide(); hideTip() end)
        b:SetScript("OnClick", function(self, button)
            if button == "RightButton" then
                PP.Settings.ToggleCraftersFavorite(self.el.row.key)
            else
                Panel.Select(self.el.row)
            end
        end)
    end
    local row = el.row
    atlas(b.stripe, el.odd and "auctionhouse-rowstripe-1" or "auctionhouse-rowstripe-2")
    b.sel:SetShown(view.selected == row.key)
    b.icon:SetTexture(iconOf(row) or 134400)
    b.name:SetText(Live.Label(row))
    b.name:SetTextColor(qualityColor(row.item))
    b.level:SetText(row.level and tostring(row.level) or "")
    local c = Live.Counts(row)
    b.online:SetText(countText(c and c.online, true))
    b.crafters:SetText(countText(c and c.total, false))
end
Panel.InitRow = initRow

local function setItems(box, items)
    local constants = rawget(_G, "ScrollBoxConstants")
    box:SetDataProvider(CreateDataProvider(items), constants and constants.RetainScrollPosition)
end

local function scrollList(parent, extent, init)
    local box = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
    local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 4, 0)
    bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 4, 0)
    local v = CreateScrollBoxListLinearView()
    v:SetElementExtent(extent)
    v:SetElementInitializer("Button", init)
    ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, v)
    return box, bar
end

-- A column header: its text gold, the sort arrow on the column sorted by.
local function header(parent, by, justify)
    local h = CreateFrame("Button", nil, parent)
    h:SetHeight(20)
    h.text = font(h, "GameFontNormal", justify)
    h.text:SetAllPoints(h)
    h.arrow = h:CreateTexture(nil, "OVERLAY")
    h.arrow:SetSize(10, 6)
    atlas(h.arrow, "auctionhouse-ui-sortarrow")
    h.by = by
    h:SetScript("OnClick", function(self) Panel.SortBy(self.by) end)
    return h
end

function Panel.SortBy(by)
    if view.by == by then view.desc = not view.desc else view.by, view.desc = by, Panel.FIRST_DESC[by] end
    Panel.Redraw()
end

--------------------------------------------------------------------------------
-- The top bar
--------------------------------------------------------------------------------

local function professionMenu(parent)
    local tpl = PP.Annuaire.Template("WowStyle1DropdownTemplate", "UIPanelButtonTemplate")
    local dd = CreateFrame(tpl == "UIPanelButtonTemplate" and "Button" or "DropdownButton", nil, parent, tpl)
    dd:SetSize(180, 22)
    if tpl == "WowStyle1DropdownTemplate" then
        dd:SetupMenu(function(_, root)
            root:CreateRadio(L("CRAFTERS_ALL_PROFS"), function() return view.line == nil end,
                             function() view.line = nil; Panel.Redraw() end)
            for _, line in ipairs(Live.Lines()) do
                root:CreateRadio(line.name, function() return view.line == line.id end,
                                 function() view.line = line.id; Panel.Redraw() end)
            end
        end)
    else
        dd:SetScript("OnClick", function()
            local lines, nextLine = Live.Lines(), nil
            for i, line in ipairs(lines) do
                if view.line == nil then nextLine = lines[1] and lines[1].id; break end
                if line.id == view.line then nextLine = lines[i + 1] and lines[i + 1].id; break end
            end
            view.line = nextLine
            Panel.Redraw()
        end)
    end
    return dd
end

Panel.FILTERS = { "known", "online", "reagents" }
local FILTER_KEYS = { known = "CRAFTERS_FILTER_KNOWN", online = "CRAFTERS_FILTER_ONLINE", reagents = "CRAFTERS_FILTER_REAGENTS" }

local function filterMenu(parent)
    local tpl = PP.Annuaire.Template("WowStyle1FilterDropdownTemplate", "UIPanelButtonTemplate")
    local dd = CreateFrame(tpl == "UIPanelButtonTemplate" and "Button" or "DropdownButton", nil, parent, tpl)
    dd:SetSize(110, 22)
    if tpl == "WowStyle1FilterDropdownTemplate" then
        dd:SetupMenu(function(_, root)
            for _, k in ipairs(Panel.FILTERS) do
                root:CreateCheckbox(L(FILTER_KEYS[k]), function() return view[k] == true end,
                                    function() view[k] = not view[k]; Panel.Redraw() end)
            end
        end)
    else
        -- Without the menu: each click turns "Connu dans la guilde" on or off.
        dd:SetScript("OnClick", function() view.known = not view.known; Panel.Redraw() end)
    end
    return dd
end

--------------------------------------------------------------------------------
-- Building the page
--------------------------------------------------------------------------------

local function inset(parent)
    local f, templated = API.SafeFrame("Frame", parent, "InsetFrameTemplate", "NineSlice")
    if not templated then
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(f)
        bg:SetColorTexture(0, 0, 0, 0.35)
    end
    return f
end

local function build(page)
    -- Everything goes on the page's content, above the rank bars' covers
    -- (CraftersTab's coverLevels).
    page = page.content or page
    ui = {}
    -- Right of the window's portrait (62 px from its corner, 7 px above it:
    -- PortraitFrameTemplate, SharedUIPanelTemplates.xml:581).
    ui.title = font(page, "GameFontNormalHuge", "LEFT")
    ui.title:SetPoint("TOPLEFT", page, "TOPLEFT", 62, -10)
    ui.brand = font(page, "GameFontNormalLarge", "RIGHT")
    ui.brand:SetPoint("TOPRIGHT", page, "TOPRIGHT", -18, -16)
    ui.brand:SetText("Parse Partout")
    ui.pack = font(page, "GameFontDisableSmall", "RIGHT")
    ui.pack:SetPoint("TOPRIGHT", ui.brand, "BOTTOMRIGHT", 0, -3)
    ui.pack:SetWidth(300)
    ui.pack:SetWordWrap(false)

    local search = API.SafeFrame("EditBox", page, "SearchBoxTemplate", "Instructions")
    search:SetSize(250, 20)
    search:SetPoint("TOPLEFT", page, "TOPLEFT", 24, -50)
    search:SetAutoFocus(false)
    search:HookScript("OnTextChanged", function(self)
        view.text = self:GetText() or ""
        Panel.Redraw()
    end)
    ui.search = search
    ui.prof = professionMenu(page)
    ui.prof:SetPoint("LEFT", search, "RIGHT", 16, 0)
    ui.filters = filterMenu(page)
    ui.filters:SetPoint("TOPRIGHT", page, "TOPRIGHT", -14, -48)

    -- The categories.
    local cats = inset(page)
    cats:SetPoint("TOPLEFT", page, "TOPLEFT", 8, -Panel.TOP)
    cats:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 8, 8)
    cats:SetWidth(Panel.CATS_W)
    ui.cats = cats
    ui.catsTitle = font(cats, "GameFontNormalLarge", "LEFT")
    ui.catsTitle:SetPoint("TOPLEFT", cats, "TOPLEFT", 10, -9)
    ui.nodes = scrollList(cats, Panel.NODE_H, initNode)
    ui.nodes:SetPoint("TOPLEFT", cats, "TOPLEFT", 4, -32)
    ui.nodes:SetPoint("BOTTOMRIGHT", cats, "BOTTOMRIGHT", -18, 4)

    -- The items.
    local items = inset(page)
    items:SetPoint("TOPLEFT", cats, "TOPRIGHT", 6, 0)
    items:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -8, 8)
    ui.items = items
    local bar = CreateFrame("Frame", nil, items)
    bar:SetPoint("TOPLEFT", items, "TOPLEFT", 4, -6)
    bar:SetPoint("TOPRIGHT", items, "TOPRIGHT", -22, -6)
    bar:SetHeight(20)
    ui.cols = {
        name = header(bar, "name", "LEFT"), level = header(bar, "level", "CENTER"),
        online = header(bar, "online", "CENTER"), crafters = header(bar, "crafters", "CENTER"),
    }
    local C = Panel.COLS
    ui.cols.crafters:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -4, 0)
    ui.cols.crafters:SetWidth(C.crafters)
    ui.cols.online:SetPoint("TOPRIGHT", ui.cols.crafters, "TOPLEFT", 0, 0)
    ui.cols.online:SetWidth(C.online)
    ui.cols.level:SetPoint("TOPRIGHT", ui.cols.online, "TOPLEFT", 0, 0)
    ui.cols.level:SetWidth(C.level)
    ui.cols.name:SetPoint("TOPLEFT", bar, "TOPLEFT", 30, 0)
    ui.cols.name:SetPoint("TOPRIGHT", ui.cols.level, "TOPLEFT", -4, 0)
    local line = bar:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -1)
    line:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, -1)
    line:SetHeight(1)
    line:SetColorTexture(0.6, 0.5, 0.25, 0.6)
    ui.list = scrollList(items, Panel.ROW_H, initRow)
    ui.list:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -4)
    ui.list:SetPoint("BOTTOMRIGHT", items, "BOTTOMRIGHT", -22, 18)
    ui.empty = font(items, "GameFontDisable", "CENTER")
    ui.empty:SetPoint("LEFT", items, "LEFT", 20, 0)
    ui.empty:SetPoint("RIGHT", items, "RIGHT", -20, 0)
    ui.waiting = font(items, "GameFontDisableSmall", "RIGHT")
    ui.waiting:SetPoint("BOTTOMRIGHT", items, "BOTTOMRIGHT", -24, 4)
end

--------------------------------------------------------------------------------
-- The drawer: Détails de la recette
--------------------------------------------------------------------------------

Panel.H = { section = 26, recipe = 20, reagent = 22, summary = 26, person = 24, alt = 36, offline = 20, note = 48 }

local BUILD = {}
function BUILD.section(f)
    f.text = font(f, "GameFontNormal", "LEFT")
    f.text:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 6)
    f.right = font(f, "GameFontNormal", "RIGHT")
    f.right:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 6)
    f.line = f:CreateTexture(nil, "ARTWORK")
    f.line:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 2)
    f.line:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 2)
    f.line:SetHeight(1)
    f.line:SetColorTexture(0.85, 0.7, 0.2, 0.7)
end
function BUILD.recipe(f)
    f.text = font(f, "GameFontHighlight", "LEFT")
    f.text:SetPoint("LEFT", f, "LEFT", 0, 0)
    f.text:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    f.text:SetWordWrap(false)
end
function BUILD.reagent(f)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(18, 18)
    f.icon:SetPoint("LEFT", f, "LEFT", 2, 0)
    f.count = font(f, "GameFontHighlight", "RIGHT")
    f.count:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    f.text = font(f, "GameFontHighlight", "LEFT")
    f.text:SetPoint("LEFT", f.icon, "RIGHT", 8, 0)
    f.text:SetPoint("RIGHT", f.count, "LEFT", -6, 0)
    f.text:SetWordWrap(false)
end
function BUILD.summary(f)
    f.text = font(f, "GameFontHighlightSmall", "LEFT")
    f.text:SetPoint("LEFT", f, "LEFT", 0, 0)
    local box = API.SafeFrame("CheckButton", f, "UICheckButtonTemplate", "text")
    box:SetSize(22, 22)
    box:SetPoint("RIGHT", f, "RIGHT", -84, 0)
    box:SetScript("OnClick", function(self) PP.Settings.SetCraftersHideOffline(self:GetChecked() == true) end)
    f.box = box
    f.boxLabel = box.text or font(f, "GameFontHighlightSmall", "LEFT")
    f.boxLabel:ClearAllPoints()
    f.boxLabel:SetPoint("LEFT", box, "RIGHT", 2, 0)
end
local function person(f)
    f.dot = f:CreateTexture(nil, "ARTWORK")
    f.dot:SetSize(12, 12)
    f.dot:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -6)
    f.name = font(f, "GameFontHighlight", "LEFT")
    f.name:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -5)
    f.name:SetWordWrap(false)
    f.sub = font(f, "GameFontNormalSmall", "LEFT")
    f.sub:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -2)
    f.sub:SetWordWrap(false)
    f.whisper = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.whisper:SetSize(78, 20)
    f.whisper:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -2)
    f.whisper:SetScript("OnClick", function(self) Panel.Whisper(self.target) end)
    f.name:SetPoint("RIGHT", f.whisper, "LEFT", -4, 0)
end
BUILD.person, BUILD.alt = person, person
function BUILD.offline(f)
    f.dot = f:CreateTexture(nil, "ARTWORK")
    f.dot:SetSize(12, 12)
    f.dot:SetPoint("LEFT", f, "LEFT", 2, 0)
    f.name = font(f, "GameFontDisable", "LEFT")
    f.name:SetPoint("LEFT", f, "LEFT", 20, 0)
    f.name:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    f.name:SetWordWrap(false)
end
function BUILD.note(f)
    f.text = font(f, "GameFontDisableSmall", "LEFT")
    f.text:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -4)
    f.text:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -4)
    f.text:SetJustifyV("TOP")
end

local function take(kind)
    local list = pools[kind]
    local f = list and table.remove(list)
    if not f then
        f = CreateFrame("Frame", nil, du.content)
        f.kind = kind
        BUILD[kind](f)
    end
    used[#used + 1] = f
    f:Show()
    return f
end

local function releaseAll()
    for _, f in ipairs(used) do
        f:Hide()
        pools[f.kind] = pools[f.kind] or {}
        table.insert(pools[f.kind], f)
    end
    used = {}
end

-- Opens the chat box on /w name: nothing is sent by itself.
function Panel.Whisper(name)
    if type(name) ~= "string" or name == "" then return end
    local u = rawget(_G, "ChatFrameUtil")
    if type(u) == "table" and u.SendTell then
        local ok, err = pcall(u.SendTell, name)
        if not ok then API.Fail("crafters whisper", err) end
    end
end

local function buildDrawer(drawer)
    du = {}
    -- The title in the panel's own title bar (DefaultPanelBaseTemplate's
    -- TitleContainer.TitleText, SharedUIPanelTemplates.xml), else ours.
    local tc = drawer.TitleContainer
    du.title = type(tc) == "table" and type(tc.TitleText) == "table" and tc.TitleText or nil
    if not du.title then
        du.title = font(drawer, "GameFontNormal", "CENTER")
        du.title:SetPoint("TOP", drawer, "TOP", 0, -6)
    end
    du.icon = drawer:CreateTexture(nil, "ARTWORK")
    du.icon:SetSize(40, 40)
    du.icon:SetPoint("TOPLEFT", drawer, "TOPLEFT", 16, -32)
    local rule = drawer:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", drawer, "TOPLEFT", 14, -80)
    rule:SetPoint("TOPRIGHT", drawer, "TOPRIGHT", -14, -80)
    rule:SetHeight(1)
    rule:SetColorTexture(0.6, 0.5, 0.25, 0.6)
    du.iconButton = CreateFrame("Frame", nil, drawer)
    du.iconButton:SetAllPoints(du.icon)
    du.iconButton:SetScript("OnEnter", function(self)
        local row = Panel.SelectedRow()
        if not row then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if row.item then GameTooltip:SetItemByID(row.item) else GameTooltip:SetSpellByID(row.enchant) end
        GameTooltip:Show()
    end)
    du.iconButton:SetScript("OnLeave", hideTip)
    du.name = font(drawer, "GameFontHighlightLarge", "LEFT")
    du.name:SetPoint("TOPLEFT", du.icon, "TOPRIGHT", 10, -2)
    du.name:SetPoint("RIGHT", drawer, "RIGHT", -14, 0)
    du.name:SetWordWrap(false)
    du.prof = font(drawer, "GameFontNormal", "LEFT")
    du.prof:SetPoint("TOPLEFT", du.name, "BOTTOMLEFT", 0, -4)
    du.prof:SetPoint("RIGHT", drawer, "RIGHT", -14, 0)
    du.prof:SetWordWrap(false)
    du.pick = font(drawer, "GameFontDisable", "CENTER")
    du.pick:SetPoint("LEFT", drawer, "LEFT", 20, 0)
    du.pick:SetPoint("RIGHT", drawer, "RIGHT", -20, 0)
    local scroll = CreateFrame("ScrollFrame", nil, drawer, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", drawer, "TOPLEFT", 14, -86)
    scroll:SetPoint("BOTTOMRIGHT", drawer, "BOTTOMRIGHT", -28, 10)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(PP.CraftersTab.DRAWER_W - 42, 1)
    scroll:SetScrollChild(content)
    if scroll.ScrollBar and scroll.ScrollBar.SetHideIfUnscrollable then scroll.ScrollBar:SetHideIfUnscrollable(true) end
    du.scroll, du.content = scroll, content
end

function Panel.SelectedRow()
    if not view.selected then return nil end
    local cat = Live.Catalogue()
    return cat and cat.byKey[view.selected] or nil
end

-- Why the pack isn't shown: its switch off, else what became of it (past 30
-- days, refused, not installed).
function Panel.PackWhy()
    if not PP.Armory.Enabled() then return L("CRAFTERS_ARMORY_OFF") end
    return PP.Armory.StateText() or L("ARMORY_MISSING")
end

-- The elements of a row's detail, top to bottom (each { kind, h, ... }).
function Panel.DetailElements(row, detail)
    local out = {}
    local function add(e) out[#out + 1] = e end
    local many = #detail.recipes > 1
    -- An incomplete roster read: presence may be wrong (section 5).
    local _, reason, at = PP.Roster.Model()
    local stale = reason and (at and L("NOTICE_STALE", PP.Annuaire.Why(reason), PP.Annuaire.Ago(at))
                              or PP.Annuaire.Why(reason))
    for _, r in ipairs(detail.recipes) do
        if many then
            local prof = r.line and API.SkillLineName(r.line) or ""
            add({ kind = "recipe", text = L("CRAFTERS_RECIPE", (spellName(r.spell) or "#" .. r.spell) .. " — " .. prof) })
        end
        add({ kind = "section", text = L("CRAFTERS_MATERIALS"), right = L("CRAFTERS_BAGS_NEED") })
        for _, rg in ipairs(r.reagents) do
            local enough = rg.have >= rg.need
            add({ kind = "reagent", item = rg.item, count = (enough and Panel.GREEN or Panel.RED) .. rg.have .. "/" .. rg.need .. "|r" })
        end
        if not detail.pack then
            add({ kind = "section", text = L("CRAFTERS_GUILD_NONE") })
            add({ kind = "note", text = L("CRAFTERS_NO_PACK", Panel.PackWhy()) })
        else
            add({ kind = "section", text = L("CRAFTERS_GUILD", r.counts.total) })
            add({ kind = "summary", text = L("CRAFTERS_SUMMARY", r.counts.online - r.alt, r.alt) })
            if stale then add({ kind = "note", text = Panel.ORANGE .. stale .. "|r" }) end
            if r.counts.total == 0 then add({ kind = "note", text = L("CRAFTERS_NONE") }) end
            local offline = {}
            for _, e in ipairs(r.people) do
                if e.state == "online" then
                    add({ kind = "person", e = e })
                elseif e.state == "alt" then
                    add({ kind = "alt", e = e })
                elseif e.state == "unknown" then
                    add({ kind = "person", e = e })
                else
                    offline[#offline + 1] = e
                end
            end
            if #offline > 0 then
                add({ kind = "section", text = L("CRAFTERS_OFFLINE", #offline) })
                if not Live.HideOffline() then
                    for _, e in ipairs(offline) do add({ kind = "offline", e = e }) end
                end
            end
        end
    end
    return out
end

-- The skill of the character a row names (Codex on #82): the person's
-- best, e.skill, only when the core has none for it.
local function skillText(e, c)
    local s = c and e.skills and e.skills[c.guid] or e.skill
    return Panel.GREY .. " (" .. tostring(s) .. ")|r"
end

local function drawElement(f, el)
    if el.kind == "section" then
        f.text:SetText(el.text)
        f.right:SetText(el.right or "")
    elseif el.kind == "recipe" or el.kind == "note" then
        f.text:SetText(el.text)
    elseif el.kind == "reagent" then
        f.icon:SetTexture(itemIcon(el.item) or 134400)
        f.text:SetText(itemName(el.item) or ("#" .. el.item))
        f.count:SetText(el.count)
    elseif el.kind == "summary" then
        f.text:SetText(el.text)
        f.box:SetChecked(Live.HideOffline())
        f.boxLabel:SetText(L("CRAFTERS_HIDE_OFFLINE"))
    elseif el.kind == "person" or el.kind == "alt" then
        local e = el.e
        f.dot:SetTexture(Panel.DOTS[e.state])
        -- Online: the crafter character playing, the one Chuchoter whispers,
        -- not the first by name (Codex, #82).
        local shown = e.chars[1]
        if e.state == "online" and e.target then
            for _, c in ipairs(e.chars) do
                if c.guid == e.target.guid then shown = c end
            end
        end
        f.name:SetText(classColored(shown) .. skillText(e, shown))
        if e.state == "alt" then
            local key = e.guess and "CRAFTERS_ON_ALT_GUESS" or "CRAFTERS_ON_ALT"
            f.sub:SetText(Panel.ORANGE .. L(key, PP.Annuaire.Esc(e.target.name)) .. "|r")
            f.sub:Show()
        elseif e.state == "unknown" then
            f.sub:SetText(Panel.GREY .. L("CRAFTERS_UNKNOWN") .. "|r")
            f.sub:Show()
        else
            f.sub:Hide()
        end
        f.whisper.target = e.target and e.target.name or nil
        f.whisper:SetText(L("CRAFTERS_WHISPER"))
        f.whisper:SetShown(e.target ~= nil)
    elseif el.kind == "offline" then
        f.dot:SetTexture(Panel.DOTS.offline)
        f.name:SetText(PP.Annuaire.Esc(el.e.chars[1].name) .. skillText(el.e, el.e.chars[1]))
    end
end

function Panel.DrawDrawer()
    local drawer = PP.CraftersTab.Drawer()
    if not (drawer and PP.CraftersTab.DrawerShown()) then return end
    if not du then buildDrawer(drawer) end
    du.title:SetText(L("CRAFTERS_DETAILS"))
    releaseAll()
    local row = Panel.SelectedRow()
    du.icon:SetShown(row ~= nil)
    du.name:SetShown(row ~= nil)
    du.prof:SetShown(row ~= nil)
    du.pick:SetShown(row == nil)
    if not row then
        du.pick:SetText(L("CRAFTERS_PICK"))
        du.content:SetHeight(1)
        return
    end
    du.icon:SetTexture(iconOf(row) or 134400)
    du.name:SetText(Live.Label(row))
    du.name:SetTextColor(qualityColor(row.item))
    local profs, seen = {}, {}
    for _, spell in ipairs(row.spells) do
        local line = Live.LineOf(spell)
        if line and not seen[line] then
            seen[line] = true
            profs[#profs + 1] = API.SkillLineName(line) or tostring(line)
        end
    end
    du.prof:SetText(table.concat(profs, " / "))
    local y = 0
    for _, el in ipairs(Panel.DetailElements(row, Live.Detail(row))) do
        local f = take(el.kind)
        local h = Panel.H[el.kind] or 20
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", du.content, "TOPLEFT", 0, -y)
        f:SetPoint("TOPRIGHT", du.content, "TOPRIGHT", 0, -y)
        f:SetHeight(h)
        f.el = el
        drawElement(f, el)
        y = y + h
    end
    du.content:SetHeight(math.max(1, y))
end

--------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------

local function packText()
    local d = PP.Armory.Data()
    if d then return L("CRAFTERS_PACK", PP.Armory.DateText(d.built)) end
    return L("CRAFTERS_PACK_NONE", Panel.PackWhy())
end

-- The page's texts (the language can change) and lists, as `view` says.
function Panel.Redraw()
    local page = PP.CraftersTab.Page()
    if not (page and page:IsVisible()) then return end
    if not ui then build(page) end
    ui.title:SetText(L("CRAFTERS_TITLE"))
    ui.pack:SetText(packText())
    ui.catsTitle:SetText(L("CRAFTERS_CATEGORIES"))
    if ui.search.Instructions then ui.search.Instructions:SetText(L("CRAFTERS_SEARCH")) end
    if ui.filters.SetDefaultText then ui.filters:SetDefaultText(L("CRAFTERS_FILTERS")) end
    if ui.filters.Text and not ui.filters.SetupMenu then ui.filters.Text:SetText(L("CRAFTERS_FILTERS")) end
    if ui.prof.SetDefaultText then ui.prof:SetDefaultText(L("CRAFTERS_ALL_PROFS")) end
    if ui.prof.GenerateMenu then ui.prof:GenerateMenu() end
    ui.cols.name.text:SetText(L("CRAFTERS_COL_ITEM"))
    ui.cols.level.text:SetText(L("CRAFTERS_COL_LEVEL"))
    ui.cols.online.text:SetText(L("CRAFTERS_COL_ONLINE"))
    ui.cols.crafters.text:SetText(L("CRAFTERS_COL_CRAFTERS"))
    for by, h in pairs(ui.cols) do
        h.arrow:ClearAllPoints()
        h.arrow:SetShown(view.by == by)
        if view.by == by then
            h.arrow:SetPoint("LEFT", h, "LEFT", by == "name" and ((h.text:GetUnboundedStringWidth() or 0) + 4)
                                                or ((h:GetWidth() or 0) / 2 + (h.text:GetUnboundedStringWidth() or 0) / 2 + 2), 0)
            h.arrow:SetTexCoord(0, 1, view.desc and 0 or 1, view.desc and 1 or 0)
        end
    end

    setItems(ui.nodes, Panel.Nodes())
    local rows = Live.Rows(view)
    local items = {}
    for i, row in ipairs(rows) do items[i] = { row = row, odd = i % 2 == 1 } end
    setItems(ui.list, items)
    ui.empty:SetText(#rows == 0 and L("CRAFTERS_EMPTY") or "")
    local waiting = Live.Waiting()
    ui.waiting:SetText(waiting > 0 and L("CRAFTERS_WAITING", waiting) or "")
    Panel.DrawDrawer()
end

Panel._ui = function() return ui end
Panel._du = function() return du end
Panel._used = function() return used end

PP.CraftersTab.OnChange(function(what)
    if what == "shown" or what == "language" then
        Panel.Redraw()
    elseif what == "drawer" then
        Panel.DrawDrawer()
    elseif what == "hidden" then
        -- The drawer comes with a pick: the next show starts with none.
        view.selected = nil
        hideTip()
    end
end)

Live.OnChange(function(what)
    if what == "toggle" then
        if not Live.On() then view.selected = nil end
        return
    end
    Panel.Redraw()
end)

Panel._test = {
    reset = function()
        ui, du, pools, used = nil, nil, {}, {}
        view.node, view.open, view.text, view.line = "all", {}, "", nil
        view.known, view.online, view.reagents, view.by, view.desc, view.selected = false, false, false, "name", false, nil
    end,
}
