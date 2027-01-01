-- CraftersPanel.lua: what the guild crafters' page and drawer show (#8,
-- docs/CRAFTERS.md section 4), laid out on the owner's mockup
-- (docs/images/crafters-mockup.jpg) in the game's own art:
--   - the page: "Artisans de la guilde" and Parse Partout over a search box,
--     the profession dropdown and the Filters menu; the categories on the
--     left in the auction house's navigation buttons (its atlases, three
--     levels); the items on the right, Objet / Niveau / En ligne / Artisans,
--     sortable, in the auction house's striped rows;
--   - the drawer, "Détails de la recette": the item (its name on two lines
--     at most), its profession and where the recipe is learned, its
--     materials (Possédé / Requis), the guild's crafters (online, on an alt,
--     unknown, offline) with their skill, Chuchoter on the ones playing,
--     Masquer hors ligne.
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
Panel.COLS = { level = 52, skill = 80, online = 76, crafters = 64 }   -- from the right; the item takes the rest
Panel.MUTED = { 0.78, 0.78, 0.78 }      -- secondary text (the date, the count, a recipe's details)
Panel.GUESS = "|cffffd100?|r"           -- a character link the Annuaire guessed
Panel.levelCol = "level"                -- the list's third column: level, skill or none (Panel.LevelColumn)
Panel.NO_VALUE = "—"
Panel.GREEN = "|cff1eff00"
Panel.RED = "|cffff2020"
Panel.ORANGE = "|cffff9933"
Panel.GREY = "|cff808080"
-- A material's count: enough, some, none (muted: bright red is the game's error).
Panel.HAVE = { enough = "|cff1eff00", some = "|cffffb833", none = "|cffc85a50" }
Panel.OFFLINE = { 0.62, 0.62, 0.62 }   -- offline names: dimmer than white, brighter than disabled
Panel.DIM = 0.9                         -- an offline name's class colour, dimmed
Panel.STAR = "auctionhouse-icon-favorite"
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
Panel.FIRST_DESC = { name = false, level = false, skill = false, online = true, crafters = true }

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
    return Live.ItemName(item)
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
    -- Enchantements, and under it the slots its enchantments go on (#82's
    -- third review; CraftersSlots.lua, from the client's SpellEquippedItems).
    local slots = Live.Slots()
    local fold = next(slots) ~= nil
    out[#out + 1] = { id = "ench", depth = 1, label = L("CRAFTERS_ENCHANTS"), fold = fold,
                      open = view.open.ench == true }
    if fold and view.open.ench then
        for _, s in ipairs(Panel.SLOTS) do
            if slots[s] then out[#out + 1] = { id = "ench:" .. s, depth = 2, label = L("CRAFTERS_SLOT_" .. s) } end
        end
    end
    return out
end

-- The slots in the tree's order: the weapons, then the armour from the neck
-- down; "other" last (an enchantment the client's table doesn't place).
Panel.SLOTS = { "weapon2h", "weapon", "shield", "offhand", "neck", "cloak", "chest", "bracers", "gloves",
                "boots", "ring", "other" }

-- A row's label in the list. Under Enchantements an enchantment loses the
-- "Enchant" its slot already says: its slot and what it does ("Bottes -
-- Agilité"), and under its slot only what it does ("Agilité"), cut at the
-- name's first " - " (#82's third review). A name without one stays whole.
-- The full name stays in the drawer, the tooltip and the search.
function Panel.RowLabel(row)
    local node = view.node or "all"
    local under = row.enchant and (node == "ench" or node:sub(1, 5) == "ench:")
    local name = under and Live.Name(row)
    if not name then return Live.Label(row) end
    local what = name:match("^.- %- (.+)$")
    local slot = Live.SlotOf(row)
    if not what or slot == "other" then return name end
    if node == "ench" then return L("CRAFTERS_SLOT_" .. slot) .. " - " .. what end
    return what
end

function Panel.SelectNode(id)
    if view.node == id and view.open[id] then
        view.open[id] = nil            -- the selected one again folds it
    else
        view.open[id] = true
    end
    view.node = id
    Panel.Redraw()
    -- Opened: its sub-categories brought into view, then the node itself
    -- (#82's third review: Enchantements opened at the tree's bottom edge,
    -- its slots under it out of sight).
    if view.open[id] and ui and ui.nodes.ScrollToNearest then
        local list, at, last = Panel.Nodes(), nil, nil
        for i, n in ipairs(list) do
            if n.id == id then at = i
            elseif at and n.depth > list[at].depth then last = i
            elseif at then break end
        end
        if last then
            pcall(ui.nodes.ScrollToNearest, ui.nodes, last)
            pcall(ui.nodes.ScrollToNearest, ui.nodes, at)
        end
    end
end

local made = setmetatable({}, { __mode = "k" })     -- the two lists' buttons
local function initNode(b, el)
    b.el = el
    if not b.built then
        b.built, made[b] = true, true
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

-- A count as the list shows it: "—" without the pack, zero dimmed, the
-- online one green when someone is, the crafters' neutral.
local function countText(n, green)
    if n == nil then return Panel.NO_VALUE end
    if n == 0 then return Panel.GREY .. "0|r" end
    if green then return Panel.GREEN .. n .. "|r" end
    return tostring(n)
end
Panel.CountText = countText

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

-- Shift and Ctrl on a row or the drawer's icon (#136, docs/CRAFTERS-CHAT.md
-- section 3): Shift puts the link where the client's Shift-click does,
-- Ctrl shows an item in the dressing room. Either is consumed even when
-- nothing happens (the link not loaded yet, an enchantment's look), so it
-- never selects a row or makes a favourite (Codex F9). Not through
-- HandleModifiedItemClick: its EXPANDITEM can open another profession.
function Panel.Modified(row)
    if not row then return false end
    if API.ModifiedClick("CHATLINK") then
        local link = Live.Link(row)
        if link then API.InsertLink(link) end
        return true
    end
    if API.ModifiedClick("DRESSUP") then
        local link = row.item and Live.Link(row)
        if link then API.DressUpLink(link) end
        return true
    end
    return false
end

-- A pick changes no row but its highlight, and opening the drawer draws it:
-- the list isn't built again (Annuaire.MarkSelection).
function Panel.Select(row)
    view.selected = row and row.key or nil
    for b in pairs(made) do
        if b.el and b.el.row then b.sel:SetShown(b.el.row.key == view.selected) end
    end
    if row then PP.CraftersTab.OpenDrawer() else Panel.DrawDrawer() end
end

local function initRow(b, el)
    b.el = el
    if not b.built then
        b.built, made[b] = true, true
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
        b.star = b:CreateTexture(nil, "OVERLAY")
        b.star:SetSize(12, 12)
        b.star:SetPoint("CENTER", b.icon, "TOPLEFT", 1, -1)
        atlas(b.star, Panel.STAR)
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
            if Panel.Modified(self.el.row) then return end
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
    b.star:SetShown(Live.Favorite(row.key))
    b.name:SetText(Panel.RowLabel(row))
    b.name:SetTextColor(qualityColor(row.item))
    local mode = Panel.levelCol
    local v = mode == "level" and row.level or mode == "skill" and row.learn or nil
    b.level:SetText(v and tostring(v) or "")
    b.level:SetWidth(mode and Panel.COLS[mode] or 1)
    b.level:SetShown(mode ~= nil)
    local c = Live.Counts(row)
    b.online:SetText(countText(c and c.online, true))
    b.crafters:SetText(countText(c and c.total, false))
end
Panel.InitRow = initRow

-- The same list redrawn keeps its scroll; discard starts it at the top.
local function setItems(box, items, discard)
    local constants = rawget(_G, "ScrollBoxConstants")
    box:SetDataProvider(CreateDataProvider(items), not discard and constants and constants.RetainScrollPosition or false)
end

-- What the list shows: a new one starts at the top (#97: from Tous les
-- objets scrolled down, Enchantements opened at its bottom), the same one
-- redrawn (a roster read, a name come in, a favourite) keeps its place.
-- Niveau and Compétence are one column, which the redraw switches by itself
-- as the rows change: one name here, so that switch keeps the place too
-- (#99); its direction stays, so a click on its header still starts at the top.
function Panel.ListQuery()
    local by = (view.by == "level" or view.by == "skill") and "third" or tostring(view.by)
    return table.concat({ tostring(view.node), view.text or "", tostring(view.line), tostring(view.known),
        tostring(view.online), tostring(view.reagents), by, tostring(view.desc) }, "\001")
end

-- A list's box keeps a whole number of rows: the wheel moves it a row at a
-- time (the view's pan extent), so at either end no row shows cut in half.
-- top and bottom: the box's margins in its container.
function Panel.Snap(box, container, top, bottom, extent)
    local function apply()
        local h = container:GetHeight() or 0
        local rows = math.floor((h - top - bottom) / extent)
        if rows > 0 then box:SetHeight(rows * extent) end
    end
    container:HookScript("OnSizeChanged", apply)
    apply()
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

Panel.COL_TIPS = { name = "CRAFTERS_COL_ITEM_TIP", level = "CRAFTERS_COL_LEVEL_TIP", skill = "CRAFTERS_COL_SKILL_TIP",
                   online = "CRAFTERS_COL_ONLINE_TIP", crafters = "CRAFTERS_COL_CRAFTERS_TIP" }

-- A column header: its text gold, the sort arrow on the column sorted by,
-- what the column holds and how to sort in its tooltip.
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
    h:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.text:GetText() or "", 1, 0.82, 0)
        GameTooltip:AddLine(L(Panel.COL_TIPS[self.by]), 1, 1, 1, true)
        GameTooltip:AddLine(L("SORT_HINT"), 0.5, 0.5, 0.5, true)
        GameTooltip:Show()
    end)
    h:SetScript("OnLeave", hideTip)
    return h
end

function Panel.SortBy(by)
    if view.by == by then view.desc = not view.desc else view.by, view.desc = by, Panel.FIRST_DESC[by] end
    Panel.Redraw()
end

--------------------------------------------------------------------------------
-- The top bar
--------------------------------------------------------------------------------

-- A profession's icon (the guild roster's own call,
-- CommunitiesMemberList.lua), or nil.
function Panel.LineIcon(line)
    local ts = rawget(_G, "C_TradeSkillUI")
    if type(ts) ~= "table" or type(ts.GetTradeSkillTexture) ~= "function" then return nil end
    local ok, icon = pcall(ts.GetTradeSkillTexture, line)
    if not ok or API.IsSecret(icon) or (type(icon) ~= "number" and type(icon) ~= "string") or icon == 0 or icon == "" then
        return nil
    end
    return icon
end

-- A profession's name with its icon in front, for the menu and its button.
function Panel.LineLabel(line)
    local icon = Panel.LineIcon(line.id)
    return icon and ("|T" .. icon .. ":16:16:0:0|t " .. line.name) or line.name
end

local function professionMenu(parent)
    local tpl = PP.Annuaire.Template("WowStyle1DropdownTemplate", "UIPanelButtonTemplate")
    local dd = CreateFrame(tpl == "UIPanelButtonTemplate" and "Button" or "DropdownButton", nil, parent, tpl)
    dd:SetSize(180, 22)
    if tpl == "WowStyle1DropdownTemplate" then
        dd:SetupMenu(function(_, root)
            root:CreateRadio(L("CRAFTERS_ALL_PROFS"), function() return view.line == nil end,
                             function() view.line = nil; Panel.Redraw() end)
            for _, line in ipairs(Live.Lines()) do
                root:CreateRadio(Panel.LineLabel(line), function() return view.line == line.id end,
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
-- The menu's groups: the guild's side, then the player's.
Panel.FILTER_GROUPS = { { title = "CRAFTERS_FILTER_GUILD", "known", "online" },
                        { title = "CRAFTERS_FILTER_ME", "reagents" } }

-- How many filters are on.
function Panel.FilterCount()
    local n = 0
    for _, k in ipairs(Panel.FILTERS) do if view[k] then n = n + 1 end end
    return n
end

function Panel.ResetFilters()
    for _, k in ipairs(Panel.FILTERS) do view[k] = false end
    Panel.Redraw()
end

local function filterMenu(parent)
    local tpl = PP.Annuaire.Template("WowStyle1FilterDropdownTemplate", "UIPanelButtonTemplate")
    local dd = CreateFrame(tpl == "UIPanelButtonTemplate" and "Button" or "DropdownButton", nil, parent, tpl)
    dd:SetSize(110, 22)
    if tpl == "WowStyle1FilterDropdownTemplate" then
        dd:SetupMenu(function(_, root)
            for i, group in ipairs(Panel.FILTER_GROUPS) do
                if i > 1 and root.CreateDivider then root:CreateDivider() end
                if root.CreateTitle then root:CreateTitle(L(group.title)) end
                for _, k in ipairs(group) do
                    root:CreateCheckbox(L(FILTER_KEYS[k]), function() return view[k] == true end,
                                        function() view[k] = not view[k]; Panel.Redraw() end)
                end
            end
        end)
        -- Blizzard's reset button on its corner while a filter is on
        -- (WowDropdownFilterBehaviorMixin, Blizzard_Menu/MenuTemplates.lua).
        if dd.SetDefaultCallback and dd.SetIsDefaultCallback then
            dd:SetDefaultCallback(Panel.ResetFilters)
            dd:SetIsDefaultCallback(function() return Panel.FilterCount() == 0 end)
        end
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
    ui.pack = font(page, "GameFontHighlight", "RIGHT")
    ui.pack:SetTextColor(unpack(Panel.MUTED))
    ui.pack:SetPoint("TOPRIGHT", ui.brand, "BOTTOMRIGHT", 0, -3)
    ui.pack:SetWidth(300)
    ui.pack:SetWordWrap(false)
    -- The date's tooltip: where the data comes from and what it can't know.
    ui.packTip = CreateFrame("Frame", nil, page)
    ui.packTip:SetPoint("TOPRIGHT", ui.pack, "TOPRIGHT", 0, 2)
    ui.packTip:SetSize(1, 16)
    ui.packTip:EnableMouse(true)
    ui.packTip:SetScript("OnEnter", function(self) Panel.PackTip(self) end)
    ui.packTip:SetScript("OnLeave", hideTip)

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
    ui.nodes:SetPoint("TOPRIGHT", cats, "TOPRIGHT", -18, -32)
    Panel.Snap(ui.nodes, cats, 32, 4, Panel.NODE_H)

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
    ui.list:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, -4)
    Panel.Snap(ui.list, items, 30, 18, Panel.ROW_H)
    ui.empty = font(items, "GameFontDisable", "CENTER")
    ui.empty:SetPoint("LEFT", items, "LEFT", 20, 0)
    ui.empty:SetPoint("RIGHT", items, "RIGHT", -20, 0)
    ui.waiting = font(items, "GameFontDisableSmall", "RIGHT")
    ui.waiting:SetPoint("BOTTOMRIGHT", items, "BOTTOMRIGHT", -24, 4)
    ui.count = font(items, "GameFontHighlight", "LEFT")
    ui.count:SetTextColor(unpack(Panel.MUTED))
    ui.count:SetPoint("BOTTOMLEFT", items, "BOTTOMLEFT", 10, 4)
end

--------------------------------------------------------------------------------
-- The drawer: Détails de la recette
--------------------------------------------------------------------------------

Panel.H = { section = 26, recipe = 20, info = 18, reagent = 22, summary = 26, person = 24, alt = 38, mine = 26,
            offline = 20, note = 48, desc = 20, needs = 20 }
-- The kinds whose text wraps: their height is their text's, at least Panel.H's
-- (#112: a description, the Requiert line).
Panel.WRAPS = { desc = true, needs = true }
Panel.LABEL = "|cffffd100"     -- the Requiert line's label, the game's gold
Panel.WHISPER_W = 74       -- Chuchoter, right of each crafter playing
Panel.SKILL_W = 32         -- the skill column, left of it
Panel.SKILL_X = Panel.WHISPER_W + 6

local BUILD = {}
-- A tooltip of text alone (a section's), from the element's tip key.
local function textTip(f)
    if not (f.el and f.el.tip) then return end
    GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
    GameTooltip:SetText(L(f.el.tip), 1, 1, 1, 1, true)     -- r, g, b, alpha, then wrap
    GameTooltip:Show()
end

function BUILD.section(f)
    f.text = font(f, "GameFontNormal", "LEFT")
    f.text:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 6)
    f.right = font(f, "GameFontNormal", "RIGHT")
    f:SetScript("OnEnter", textTip)
    f:SetScript("OnLeave", hideTip)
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
function BUILD.info(f)
    f.text = font(f, "GameFontHighlight", "LEFT")
    f.text:SetTextColor(unpack(Panel.MUTED))
    f.text:SetPoint("LEFT", f, "LEFT", 0, 0)
    f.text:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    f.text:SetWordWrap(false)
end
-- A wrapping line (#112): its text from the top, at the content's width
-- (Panel.WrapHeight).
local function wrapping(f, object)
    f.text = font(f, object, "LEFT")
    f.text:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -3)
    f.text:SetWordWrap(true)
end
-- The recipe spell's description, in the game's tooltip gold.
function BUILD.desc(f) wrapping(f, "GameFontNormal") end
-- Requiert : the station and the tools.
function BUILD.needs(f) wrapping(f, "GameFontHighlight") end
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
    -- The material's own tooltip.
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
        if not self.el then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.el.item)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", hideTip)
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
-- A right-click on a guildmate's row: the game's player menu. Released off the
-- row, nothing (Codex on #312).
local function personClick(f, button, upInside)
    if button == "RightButton" and upInside then Panel.PersonMenu(f) end
end
local function person(f)
    f.dot = f:CreateTexture(nil, "ARTWORK")
    f.dot:SetSize(12, 12)
    f.dot:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -6)
    -- Chuchoter: the Groupes board's secondary button, dark with gold text.
    f.whisper = PP.GroupesPanel.SecondaryButton(f, Panel.WHISPER_W, 20, function(self) Panel.Whisper(self.target) end)
    f.whisper:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -2)
    f.skill = font(f, "GameFontHighlight", "RIGHT")
    f.skill:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Panel.SKILL_X, -5)
    f.skill:SetWidth(Panel.SKILL_W)
    f.name = font(f, "GameFontHighlight", "LEFT")
    f.name:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -5)
    f.name:SetPoint("RIGHT", f.skill, "LEFT", -4, 0)
    f.name:SetWordWrap(false)
    f.sub = font(f, "GameFontNormal", "LEFT")
    f.sub:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -2)
    f.sub:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    f.sub:SetWordWrap(false)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self) Panel.PersonTip(self) end)
    f:SetScript("OnLeave", hideTip)
    f:SetScript("OnMouseUp", personClick)
end
BUILD.person, BUILD.alt = person, person
-- One of the player's own crafter characters, on one highlighted line (the
-- owner's mockup): its name, its skill, and which of theirs it is where
-- Chuchoter would be; no dot, no button.
function BUILD.mine(f)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -1)
    f.bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 1)
    f.bg:SetBlendMode("ADD")
    atlas(f.bg, "auctionhouse-ui-row-select")
    f.label = font(f, "GameFontNormal", "CENTER")
    f.label:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    f.label:SetWidth(Panel.WHISPER_W)
    f.skill = font(f, "GameFontHighlight", "RIGHT")
    f.skill:SetPoint("RIGHT", f, "RIGHT", -Panel.SKILL_X, 0)
    f.skill:SetWidth(Panel.SKILL_W)
    f.name = font(f, "GameFontHighlight", "LEFT")
    f.name:SetPoint("LEFT", f, "LEFT", 20, 0)
    f.name:SetPoint("RIGHT", f.skill, "LEFT", -4, 0)
    f.name:SetWordWrap(false)
    -- Its skill per character, and for a guessed link what the "?" means.
    f:SetScript("OnEnter", function(self) Panel.PersonTip(self) end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
function BUILD.offline(f)
    f.dot = f:CreateTexture(nil, "ARTWORK")
    f.dot:SetSize(12, 12)
    f.dot:SetPoint("LEFT", f, "LEFT", 2, 0)
    f.skill = font(f, "GameFontHighlight", "RIGHT")
    f.skill:SetPoint("RIGHT", f, "RIGHT", -Panel.SKILL_X, 0)
    f.skill:SetWidth(Panel.SKILL_W)
    f.skill:SetTextColor(unpack(Panel.OFFLINE))
    f.name = font(f, "GameFontHighlight", "LEFT")
    f.name:SetTextColor(unpack(Panel.OFFLINE))
    f.name:SetPoint("LEFT", f, "LEFT", 20, 0)
    f.name:SetPoint("RIGHT", f.skill, "LEFT", -4, 0)
    f.name:SetWordWrap(false)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self) Panel.PersonTip(self) end)
    f:SetScript("OnLeave", hideTip)
    f:SetScript("OnMouseUp", personClick)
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

-- Back to the pools, holding nobody: a pooled row keeps no person, no name.
local function releaseAll()
    for _, f in ipairs(used) do
        f:Hide()
        f.el = nil
        if f.whisper then f.whisper.target = nil end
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

Panel.SHARE_W = 84
Panel.SHARE_H = 18
-- Partager: the line (#136) into the chat box; the player picks the channel
-- and presses Enter. A draft it wouldn't fit beside is left alone, and said.
function Panel.Share()
    local row = Panel.SelectedRow()
    local line = row and Live.ShareLine(row, PP.Crafters.LINE_BYTES)
    if not line then return end
    if API.ShareToChat(line, PP.Crafters.LINE_BYTES) == "full" then API.Print(L("CRAFTERS_SHARE_FULL")) end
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
    du.iconButton = CreateFrame("Button", nil, drawer)
    du.iconButton:SetAllPoints(du.icon)
    du.iconButton:SetScript("OnClick", function() Panel.Modified(Panel.SelectedRow()) end)
    du.iconButton:SetScript("OnEnter", function(self)
        local row = Panel.SelectedRow()
        if not row then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if row.item then GameTooltip:SetItemByID(row.item) else GameTooltip:SetSpellByID(row.enchant) end
        GameTooltip:Show()
    end)
    du.iconButton:SetScript("OnLeave", hideTip)
    -- The name on two lines at most, the profession and the recipe's
    -- details under it, wherever the name ends (Panel.LayoutHeader).
    du.name = font(drawer, "GameFontHighlightLarge", "LEFT")
    du.name:SetPoint("TOPLEFT", du.icon, "TOPRIGHT", 10, -2)
    du.name:SetPoint("RIGHT", drawer, "RIGHT", -14, 0)
    du.name:SetWordWrap(true)
    du.name:SetMaxLines(Panel.NAME_LINES)
    -- Partager (#136): once per item, at the right of the profession line,
    -- never in a recipe's section (an item can have several: Codex S2).
    du.share = PP.GroupesPanel.SecondaryButton(drawer, Panel.SHARE_W, Panel.SHARE_H, function() Panel.Share() end)
    du.share:SetPoint("TOPRIGHT", du.name, "BOTTOMRIGHT", 0, -1)
    du.share:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L("CRAFTERS_SHARE_TIP"), 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    du.share:SetScript("OnLeave", hideTip)
    du.share:Hide()
    du.prof = font(drawer, "GameFontNormal", "LEFT")
    du.prof:SetPoint("TOPLEFT", du.name, "BOTTOMLEFT", 0, -4)
    du.prof:SetPoint("RIGHT", drawer, "RIGHT", -14, 0)
    du.prof:SetWordWrap(false)
    du.info = font(drawer, "GameFontHighlight", "LEFT")
    du.info:SetTextColor(unpack(Panel.MUTED))
    du.info:SetPoint("TOPLEFT", du.prof, "BOTTOMLEFT", 0, -3)
    du.info:SetPoint("RIGHT", drawer, "RIGHT", -14, 0)
    du.info:SetWordWrap(false)
    du.pick = font(drawer, "GameFontDisable", "CENTER")
    du.pick:SetPoint("LEFT", drawer, "LEFT", 20, 0)
    du.pick:SetPoint("RIGHT", drawer, "RIGHT", -20, 0)
    -- The details in the browser's own inset.
    du.inset = inset(drawer)
    local scroll = CreateFrame("ScrollFrame", nil, du.inset, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", du.inset, "TOPLEFT", 8, -4)
    scroll:SetPoint("BOTTOMRIGHT", du.inset, "BOTTOMRIGHT", -26, 6)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(PP.CraftersTab.DRAWER_W - 16 - 34, 1)
    scroll:SetScrollChild(content)
    if scroll.ScrollBar and scroll.ScrollBar.SetHideIfUnscrollable then scroll.ScrollBar:SetHideIfUnscrollable(true) end
    -- Scrolled by the wheel or the bar, it stops on a row's top: a crafter's
    -- two lines never part (#82's third review). The template's own handler
    -- runs first and moves the bar; ours moves both to the stop. The thumb
    -- held, the bar sets the cursor's offset again every frame, the same one
    -- while it rests: by direction it would flip between two rows each frame
    -- (#97), so held, it goes to the nearest top.
    scroll:HookScript("OnVerticalScroll", function(self, offset)
        if du.snapping then return end
        local bar = self.ScrollBar
        local held = bar and bar.IsThumbMouseDown and bar:IsThumbMouseDown()
        local to = held and Panel.NearestTop(du.tops or {}, offset)
                   or Panel.SnapOffset(du.tops or {}, offset, du.offset or 0)
        du.offset = to
        if math.abs(to - offset) > 0.5 then
            du.snapping = true
            self:SetVerticalScroll(to)
            du.snapping = false
        end
        Panel.ClipDrawer()
    end)
    du.scroll, du.content = scroll, content
    du.drawer = drawer
    Panel.LayoutHeader()
end

Panel.NAME_LINES = 2
Panel.HEADER_MIN = 72      -- the icon's bottom (32 down, 40 tall)

-- The inset starts under the header's lowest line: the icon, or the name
-- (one or two lines), the profession and the recipe's details.
function Panel.LayoutHeader()
    local h = 0
    if du.name:IsShown() then
        h = 34 + (du.name:GetStringHeight() or 0) + 4 + (du.prof:GetStringHeight() or 0)
        if du.info:IsShown() then h = h + 3 + (du.info:GetStringHeight() or 0) end
    end
    local top = math.max(Panel.HEADER_MIN, h) + 8
    du.inset:ClearAllPoints()
    du.inset:SetPoint("TOPLEFT", du.drawer, "TOPLEFT", 8, -top)
    du.inset:SetPoint("BOTTOMRIGHT", du.drawer, "BOTTOMRIGHT", -8, 8)
    return top
end

-- A recipe's details from the library: the skill it's learned at and
-- where (trainer, vendor...), or nil.
Panel.SOURCES = { "t", "v", "d", "q", "f", "p", "c" }
function Panel.RecipeInfo(spell)
    local r = Live.Recipe(spell)
    if type(r) ~= "table" then return nil end
    local parts = {}
    if type(r.learn) == "number" then parts[#parts + 1] = L("CRAFTERS_LEARN", r.learn) end
    local src = {}
    if type(r.src) == "string" then
        for _, k in ipairs(Panel.SOURCES) do
            if r.src:find(k, 1, true) then src[#src + 1] = L("CRAFTERS_SRC_" .. k) end
        end
    end
    if #src > 0 then parts[#parts + 1] = table.concat(src, ", ") end
    return #parts > 0 and table.concat(parts, " · ") or nil
end

-- The crafters' summary without its zeros: "2 en ligne · 1 sur un autre perso".
function Panel.SummaryText(online, alt, unknown)
    local parts = {}
    if online > 0 then parts[#parts + 1] = L("CRAFTERS_SUMMARY_ONLINE", online) end
    if alt > 0 then parts[#parts + 1] = L("CRAFTERS_SUMMARY_ALT", alt) end
    -- Nobody reachable: said, so the crafters and no Chuchoter explain
    -- themselves (#82's fourth review); "confirmé" while someone's presence
    -- is unknown (Codex on #82).
    if #parts == 0 then
        return L((unknown or 0) > 0 and "CRAFTERS_SUMMARY_NOBODY_SURE" or "CRAFTERS_SUMMARY_NOBODY")
    end
    return table.concat(parts, " · ")
end

-- A material's count: what the bags hold, coloured (enough, some, none),
-- over the need, neutral.
function Panel.HaveText(have, need)
    local c = have >= need and Panel.HAVE.enough or have > 0 and Panel.HAVE.some or Panel.HAVE.none
    return c .. have .. "|r / " .. need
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
    local me = API.PlayerGuid()
    -- An incomplete roster read: presence may be wrong (section 5).
    local _, reason, at = PP.Roster.Model()
    local stale = reason and (at and L("NOTICE_STALE", PP.Annuaire.Why(reason), PP.Annuaire.Ago(at))
                              or PP.Annuaire.Why(reason))
    for _, r in ipairs(detail.recipes) do
        if many then
            local prof = r.line and API.SkillLineName(r.line) or ""
            add({ kind = "recipe", text = L("CRAFTERS_RECIPE", (spellName(r.spell) or "#" .. r.spell) .. " — " .. prof) })
            local info = Panel.RecipeInfo(r.spell)
            if info then add({ kind = "info", text = info }) end
        end
        -- What the recipe does and needs besides its materials (#112): its
        -- description when the game has one, then Requiert.
        local desc = Live.Description(r.spell)
        if desc then add({ kind = "desc", text = desc }) end
        local needs = Live.Needs(r.spell)
        if #needs > 0 then
            add({ kind = "needs", text = Panel.LABEL .. L("CRAFTERS_NEEDS") .. "|r " .. table.concat(needs, ", ") })
        end
        add({ kind = "section", text = L("CRAFTERS_MATERIALS"), right = L("CRAFTERS_BAGS_NEED"), tip = "CRAFTERS_HAVE_TIP" })
        for _, rg in ipairs(r.reagents) do
            add({ kind = "reagent", item = rg.item, count = Panel.HaveText(rg.have, rg.need) })
        end
        if not detail.pack then
            add({ kind = "section", text = L("CRAFTERS_GUILD_NONE") })
            add({ kind = "note", text = L("CRAFTERS_NO_PACK", Panel.PackWhy()) })
        else
            -- The player's own crafters first, never whispered: can I make
            -- it myself, on another character?
            local mine, others = {}, {}
            local guessed = {}
            for _, e in ipairs(r.people) do
                local m, g = Panel.Mine(e, me)
                if m then mine[#mine + 1] = e; guessed[e] = g else others[#others + 1] = e end
            end
            if #mine > 0 then
                add({ kind = "section", text = L("CRAFTERS_MINE"), right = L("CRAFTERS_SKILL"), rightX = Panel.SKILL_X })
                for _, e in ipairs(mine) do
                    for _, c in ipairs(e.chars) do
                        add({ kind = "mine", e = e, char = c, here = c.guid == me, guess = guessed[e], me = me })
                    end
                end
            end
            local online, alt, unknown = 0, 0, 0
            for _, e in ipairs(others) do
                if e.state == "online" then online = online + 1
                elseif e.state == "alt" then alt = alt + 1
                elseif e.state == "unknown" then unknown = unknown + 1 end
            end
            local some = #others > 0
            add({ kind = "section", text = L(#mine > 0 and "CRAFTERS_GUILD_OTHERS" or "CRAFTERS_GUILD", #others),
                  right = some and L("CRAFTERS_SKILL") or nil, rightX = Panel.SKILL_X })
            if some then add({ kind = "summary", text = Panel.SummaryText(online, alt, unknown) }) end
            if stale then add({ kind = "note", text = Panel.ORANGE .. stale .. "|r" }) end
            if not some then add({ kind = "note", text = L(#mine > 0 and "CRAFTERS_NONE_OTHER" or "CRAFTERS_NONE") }) end
            local offline = {}
            for _, e in ipairs(others) do
                if e.state == "online" or e.state == "unknown" then
                    add({ kind = "person", e = e, me = me })
                elseif e.state == "alt" then
                    add({ kind = "alt", e = e, me = me })
                else
                    offline[#offline + 1] = e
                end
            end
            -- Hidden, the offline are a muted line, not an empty section
            -- (#82's third review): the filter says it's working.
            if #offline > 0 and Live.HideOffline() then
                add({ kind = "info", text = #offline == 1 and L("CRAFTERS_OFFLINE_HIDDEN_ONE")
                                                     or L("CRAFTERS_OFFLINE_HIDDEN", #offline) })
            elseif #offline > 0 then
                add({ kind = "section", text = L("CRAFTERS_OFFLINE", #offline) })
                for _, e in ipairs(offline) do add({ kind = "offline", e = e }) end
            end
        end
    end
    return out
end

-- Whether a crafter is the player's, and whether only by a guess. Theirs for
-- sure: one of its characters is the one playing, one this account has
-- played (Live.Own: the page opened on it), or one AltStable says is theirs
-- (its provenance, their other accounts included); or the Annuaire links the
-- player to it for sure. A guessed link counts only when Chuchoter would
-- reach the player (its character online is the one playing), and it says
-- so: "Votre alt ?" (#82's third review). Otherwise it stays in the guild's
-- list, Chuchoter there.
function Panel.Mine(e, me)
    if not me then return false end
    if e.mine then return true end   -- the core's own entry: each character proven
    for _, c in ipairs(e.chars) do
        if c.guid == me or Live.Own(c.guid) then return true end
    end
    local p = e.person
    if p then
        local mineChar = p.main and p.main.guid == me and p.main or nil
        for _, a in ipairs(p.alts or {}) do
            if a.guid == me then mineChar = a end
        end
        local guessed = not mineChar or mineChar.linkGuess == true
        for _, c in ipairs(e.chars) do
            if c.linkGuess then guessed = true end
        end
        if not guessed then return true end
    end
    if e.target and e.target.guid == me then return true, true end
    return false
end

-- Whom Chuchoter reaches: the target, never the player.
local function whisperTarget(e, me)
    if not e.target or (me and e.target.guid == me) then return nil end
    return e.target
end

-- The skill of the character a row names (Codex on #82): the person's
-- best, e.skill, only when the core has none for it.
local function skillOf(e, c)
    return c and e.skills and e.skills[c.guid] or e.skill
end

-- A crafter's name in their class colour; offline, the colour dimmed.
local function crafterName(c, dim)
    local colors = rawget(_G, "RAID_CLASS_COLORS")
    local col = type(colors) == "table" and c.classToken and colors[c.classToken]
    local name = PP.Annuaire.Esc(c.name or "?")
    if not col then return name end
    if not dim and col.colorStr then return "|c" .. col.colorStr .. name .. "|r" end
    if type(col.r) ~= "number" then return name end
    local k = dim and Panel.DIM or 1
    return string.format("|cff%02x%02x%02x%s|r", math.floor(col.r * k * 255 + 0.5),
                         math.floor(col.g * k * 255 + 0.5), math.floor(col.b * k * 255 + 0.5), name)
end

-- The character a crafter row shows: online, the crafter character playing,
-- the one Chuchoter whispers, not the first by name (Codex, #82).
local function shownChar(e)
    if e.state == "online" and e.target then
        for _, c in ipairs(e.chars) do
            if c.guid == e.target.guid then return c end
        end
    end
    return e.chars[1]
end

-- The game's player menu on a crafter's row: on the one Chuchoter reaches,
-- else the character the row shows.
function Panel.PersonMenu(f)
    local e = f.el and f.el.e
    if not e then return end
    local to = whisperTarget(e, f.el.me)
    local c = to or shownChar(e)
    PP.Annuaire.Menu({ name = c.name, guid = c.guid, online = to ~= nil }, f)
end

-- A crafter's tooltip: each of the person's crafter characters with its
-- skill, where they play now, who Chuchoter reaches.
function Panel.PersonTip(f)
    local e = f.el and f.el.e
    if not e then return end
    GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
    local shown = shownChar(e)
    GameTooltip:SetText(crafterName(shown))
    for _, c in ipairs(e.chars) do
        if #e.chars > 1 then
            GameTooltip:AddDoubleLine(crafterName(c), L("CRAFTERS_TIP_SKILL", skillOf(e, c)), 1, 1, 1, 1, 1, 1)
        else
            GameTooltip:AddLine(L("CRAFTERS_TIP_SKILL", skillOf(e, c)), 1, 1, 1)
        end
    end
    if e.state == "alt" and e.target then
        GameTooltip:AddLine(L("CRAFTERS_ON_ALT", PP.Annuaire.Esc(e.target.name)), 1, 0.6, 0.2)
        if e.guess then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L("CRAFTERS_TIP_GUESS_TITLE"), 1, 0.72, 0.2)
            GameTooltip:AddLine(L("CRAFTERS_TIP_GUESS"), 0.78, 0.78, 0.78, true)
        end
    elseif e.state == "unknown" then
        GameTooltip:AddLine(L("CRAFTERS_UNKNOWN"), 0.5, 0.5, 0.5)
    end
    local to = whisperTarget(e, f.el.me)
    if to then
        -- Where the one Chuchoter reaches is (#154): not to whisper someone in a
        -- raid. The newest roster read's zone, as the client names it.
        if type(to.zone) == "string" and to.zone ~= "" then
            GameTooltip:AddLine(L("CRAFTERS_TIP_ZONE", PP.Annuaire.Esc(to.zone)), 1, 1, 1)
        end
        GameTooltip:AddLine(L("CRAFTERS_TIP_WHISPER", PP.Annuaire.Esc(to.name)), 0.5, 0.5, 0.5, true)
    end
    GameTooltip:Show()
end
Panel.CrafterName = crafterName

local function drawElement(f, el)
    if el.kind == "section" then
        f.text:SetText(el.text)
        f.right:SetText(el.right or "")
        f.right:ClearAllPoints()
        f.right:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -(el.rightX or 0), 6)
        f:EnableMouse(el.tip ~= nil)
    elseif el.kind == "recipe" or el.kind == "note" or el.kind == "info" or el.kind == "desc" or el.kind == "needs" then
        f.text:SetText(el.text)
    elseif el.kind == "reagent" then
        f.icon:SetTexture(itemIcon(el.item) or 134400)
        f.text:SetText(itemName(el.item))
        f.count:SetText(el.count)
    elseif el.kind == "summary" then
        f.text:SetText(el.text)
        f.box:SetChecked(Live.HideOffline())
        f.boxLabel:SetText(L("CRAFTERS_HIDE_OFFLINE"))
    elseif el.kind == "person" or el.kind == "alt" then
        local e = el.e
        f.dot:SetTexture(Panel.DOTS[e.state])
        local shown = shownChar(e)
        f.name:SetText(crafterName(shown))
        f.skill:SetText(tostring(skillOf(e, shown)))
        if e.state == "alt" then
            -- A guessed link: an amber "?", the tooltip says why.
            f.sub:SetText(Panel.ORANGE .. L("CRAFTERS_ON_ALT", PP.Annuaire.Esc(e.target.name)) .. "|r"
                          .. (e.guess and " " .. Panel.GUESS or ""))
            f.sub:Show()
        elseif e.state == "unknown" then
            f.sub:SetText(Panel.GREY .. L("CRAFTERS_UNKNOWN") .. "|r")
            f.sub:Show()
        else
            f.sub:Hide()
        end
        local to = whisperTarget(e, el.me)
        f.whisper.target = to and to.name or nil
        f.whisper:SetText(L("CRAFTERS_WHISPER"))
        f.whisper:SetShown(to ~= nil)
    elseif el.kind == "offline" then
        f.dot:SetTexture(Panel.DOTS.offline)
        f.name:SetText(crafterName(el.e.chars[1], true))
        f.skill:SetText(tostring(skillOf(el.e, el.e.chars[1])))
    elseif el.kind == "mine" then
        f.name:SetText(crafterName(el.char))
        f.skill:SetText(tostring(skillOf(el.e, el.char)))
        f.label:SetText(el.here and L("CRAFTERS_MINE_HERE")
                        or L("CRAFTERS_MINE_ALT") .. (el.guess and " " .. Panel.GUESS or ""))
    end
end

-- A wrapping line's height (#112): its text's at the content's width, with
-- its margins, never less than its kind's.
function Panel.WrapHeight(f, min)
    f.text:SetWidth(du.content:GetWidth() or 0)
    return math.max(min, math.ceil((f.text:GetStringHeight() or 0) + 6))
end

function Panel.DrawDrawer()
    local drawer = PP.CraftersTab.Drawer()
    if not (drawer and PP.CraftersTab.DrawerShown()) then
        -- Shut: its rows released. Still sliding in, they're on screen.
        if du and not drawer:IsVisible() then
            releaseAll()
            du.frames = {}
        end
        return
    end
    if not du then buildDrawer(drawer) end
    du.title:SetText(L("CRAFTERS_DETAILS"))
    releaseAll()
    local row = Panel.SelectedRow()
    du.icon:SetShown(row ~= nil)
    du.name:SetShown(row ~= nil)
    du.prof:SetShown(row ~= nil)
    du.info:SetShown(false)
    du.inset:SetShown(row ~= nil)
    du.pick:SetShown(row == nil)
    -- Partager: with the pack, when someone in the guild (or one of mine) has it.
    local detail, share = row and Live.Detail(row), false
    if detail and detail.pack then
        for _, r in ipairs(detail.recipes) do share = share or r.counts.total > 0 end
    end
    du.share:SetShown(share)
    du.share:SetText(L("CRAFTERS_SHARE"))
    if share then du.prof:SetPoint("RIGHT", du.share, "LEFT", -6, 0)
    else du.prof:SetPoint("RIGHT", drawer, "RIGHT", -14, 0) end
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
            profs[#profs + 1] = Panel.LineLabel({ id = line, name = API.SkillLineName(line) or tostring(line) })
        end
    end
    du.prof:SetText(table.concat(profs, " / "))
    -- One recipe: its details in the header; several: under each one's title.
    local info = #row.spells == 1 and Panel.RecipeInfo(row.spells[1]) or nil
    du.info:SetText(info or "")
    du.info:SetShown(info ~= nil)
    Panel.LayoutHeader()
    local y = 0
    -- The same recipe redrawn (a roster read, a name, the bags): the reader
    -- stays where they were; a new pick starts at the top (Codex on #82).
    local keep = du.key == row.key and du.scroll:GetVerticalScroll() or 0
    du.key = row.key
    du.tops, du.offset, du.heights, du.kinds, du.frames = {}, 0, {}, {}, {}
    for _, el in ipairs(Panel.DetailElements(row, detail)) do
        local f = take(el.kind)
        local h = Panel.H[el.kind] or 20
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", du.content, "TOPLEFT", 0, -y)
        f:SetPoint("TOPRIGHT", du.content, "TOPRIGHT", 0, -y)
        f:SetHeight(h)
        f.el = el
        drawElement(f, el)
        if Panel.WRAPS[el.kind] then
            h = Panel.WrapHeight(f, h)
            f:SetHeight(h)
        end
        du.tops[#du.tops + 1] = y
        du.heights[#du.heights + 1], du.kinds[#du.kinds + 1], du.frames[#du.frames + 1] = h, el.kind, f
        y = y + h
    end
    local view = du.scroll:GetHeight() or 0
    local height = Panel.PadContent(du.tops, y, view)
    du.content:SetHeight(height)
    local to = keep > 0 and Panel.SnapOffset(du.tops, math.min(keep, math.max(0, height - view)), 0) or 0
    if to > 0 and view > 0 and to > height - view then to = Panel.SnapOffset(du.tops, height - view, height) end
    du.offset = to
    du.scroll:SetVerticalScroll(to)
    Panel.ClipDrawer()
end

-- What the drawer shows whole: a row its bottom edge would cut waits for the
-- scroll, and so does a heading with no row fitting under it (#82's fourth
-- review: "Hors ligne (32)" cut in half at the bottom). Read from the end, a
-- section or summary shows only when what follows it does. `out`, the table to
-- fill: the thumb held asks every frame.
Panel.HEADINGS = { section = true, summary = true }
function Panel.WholeRows(tops, heights, kinds, offset, view, out)
    local shown, n = out or {}, #tops
    for i = n, 1, -1 do
        local fits = view <= 0 or tops[i] + heights[i] <= offset + view + 0.5
        if fits and Panel.HEADINGS[kinds[i]] and i < n and not shown[i + 1] then fits = false end
        shown[i] = fits
    end
    return shown
end

local whole = {}
function Panel.ClipDrawer()
    if not (du and du.frames and du.scroll) then return end
    local shown = Panel.WholeRows(du.tops, du.heights, du.kinds,
        du.scroll:GetVerticalScroll() or 0, du.scroll:GetHeight() or 0, whole)
    for i, f in ipairs(du.frames) do f:SetShown(shown[i]) end
end

-- Where the drawer's scroll stops: on a row's top. Going down, the next top
-- at or past the offset; going up, the last top at or before it.
function Panel.SnapOffset(tops, offset, prev)
    if offset <= 0 or #tops == 0 then return 0 end
    if offset >= prev then
        for _, t in ipairs(tops) do
            if t >= offset - 0.5 then return t end
        end
        return tops[#tops]
    end
    for i = #tops, 1, -1 do
        if tops[i] <= offset + 0.5 then return tops[i] end
    end
    return 0
end

-- The thumb held: the nearest row's top, the same for the same offset (#97).
function Panel.NearestTop(tops, offset)
    if offset <= 0 or #tops == 0 then return 0 end
    local best, gap = 0, math.huge
    for _, t in ipairs(tops) do
        local d = math.abs(t - offset)
        if d < gap then best, gap = t, d end
    end
    return best
end

-- The content's height: its rows', padded so that its end, scrolled to, is a
-- stop too (the last scroll then shows its rows whole, blank under them).
function Panel.PadContent(tops, height, view)
    if view <= 0 or height <= view then return math.max(1, height) end
    for _, t in ipairs(tops) do
        if t >= height - view then return t + view end
    end
    return height
end

--------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------

-- The list's third column for these rows: "level" while one has a level,
-- else "skill" while one has the skill it's learned at, else nil.
function Panel.LevelColumn(rows)
    local skill = false
    for _, row in ipairs(rows) do
        if row.level then return "level" end
        if row.learn then skill = true end
    end
    return skill and "skill" or nil
end

local function packText()
    local d = PP.Armory.Data()
    if d then return L("CRAFTERS_PACK", PP.Armory.DateText(d.built)) end
    return L("CRAFTERS_PACK_NONE", Panel.PackWhy())
end

-- The date's tooltip: the pack's source and date, presence read live, and
-- what the data can't know.
function Panel.PackTip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMLEFT")
    GameTooltip:SetText(L("CRAFTERS_PACK_TIP_TITLE"), 1, 0.82, 0)
    GameTooltip:AddLine(packText(), 1, 1, 1, true)
    GameTooltip:AddLine(L("CRAFTERS_PACK_TIP_SOURCE"), 1, 1, 1, true)
    GameTooltip:AddLine(L("CRAFTERS_PACK_TIP_LIVE"), 1, 1, 1, true)
    GameTooltip:AddLine(L("CRAFTERS_PACK_TIP_LIMITS"), 0.5, 0.5, 0.5, true)
    GameTooltip:Show()
end

-- The page's texts (the language can change) and lists, as `view` says.
function Panel.Redraw()
    local page = PP.CraftersTab.Page()
    if not (page and page:IsVisible()) then return end
    if not ui then build(page) end
    ui.title:SetText(L("CRAFTERS_TITLE"))
    ui.pack:SetText(packText())
    ui.packTip:SetWidth(math.min(300, (ui.pack:GetUnboundedStringWidth() or 0) + 4))
    ui.catsTitle:SetText(L("CRAFTERS_CATEGORIES"))
    if ui.search.Instructions then ui.search.Instructions:SetText(L("CRAFTERS_SEARCH")) end
    local nf = Panel.FilterCount()
    local ftext = nf > 0 and L("CRAFTERS_FILTERS_N", nf) or L("CRAFTERS_FILTERS")
    if ui.filters.SetText then ui.filters:SetText(ftext)
    elseif ui.filters.Text then ui.filters.Text:SetText(ftext) end
    if ui.filters.ValidateResetState then ui.filters:ValidateResetState() end
    if ui.prof.SetDefaultText then ui.prof:SetDefaultText(L("CRAFTERS_ALL_PROFS")) end
    if ui.prof.GenerateMenu then ui.prof:GenerateMenu() end
    setItems(ui.nodes, Panel.Nodes())
    local rows = Live.Rows(view)
    -- The third column: Niveau while a row has a level; else Compétence (the
    -- enchantments: the skill each is learned at); else none, the names
    -- taking its room. A sort by the one gone moves to the one shown.
    local mode = Panel.LevelColumn(rows)
    local swap = (view.by == "level" or view.by == "skill") and view.by ~= mode and mode
    if swap then
        view.by = swap
        rows = Live.Rows(view)
    end
    Panel.levelCol = mode
    local lh = ui.cols.level
    lh.by = mode or "level"
    lh:SetWidth(mode and Panel.COLS[mode] or 1)
    lh:SetShown(mode ~= nil)
    ui.cols.name.text:SetText(L("CRAFTERS_COL_ITEM"))
    lh.text:SetText(L(mode == "skill" and "CRAFTERS_COL_SKILL" or "CRAFTERS_COL_LEVEL"))
    ui.cols.online.text:SetText(L("CRAFTERS_COL_ONLINE"))
    ui.cols.crafters.text:SetText(L("CRAFTERS_COL_CRAFTERS"))
    for _, h in pairs(ui.cols) do
        local by = h.by
        h.arrow:ClearAllPoints()
        h.arrow:SetShown(view.by == by)
        if view.by == by then
            h.arrow:SetPoint("LEFT", h, "LEFT", by == "name" and ((h.text:GetUnboundedStringWidth() or 0) + 4)
                                                or ((h:GetWidth() or 0) / 2 + (h.text:GetUnboundedStringWidth() or 0) / 2 + 2), 0)
            h.arrow:SetTexCoord(0, 1, view.desc and 0 or 1, view.desc and 1 or 0)
        end
    end
    local items = {}
    for i, row in ipairs(rows) do items[i] = { row = row, odd = i % 2 == 1 } end
    local query = Panel.ListQuery()
    setItems(ui.list, items, query ~= ui.listQuery)
    ui.listQuery = query
    ui.empty:SetText(#rows == 0 and L("CRAFTERS_EMPTY") or "")
    ui.count:SetText(#rows == 0 and "" or #rows == 1 and L("CRAFTERS_COUNT_ONE") or L("CRAFTERS_COUNT", #rows))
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
        if not Live.On() then
            view.selected = nil
            Panel.DrawDrawer()                  -- shut by now: its rows released
            -- The lists hold the catalogue's rows: emptied, the switch frees them.
            if ui then
                setItems(ui.list, {}, true)
                setItems(ui.nodes, {}, true)
                ui.listQuery = nil
            end
            for b in pairs(made) do b.el = nil end
        end
        return
    end
    -- A recipe's description came (#112): the drawer alone.
    if what == "text" then
        local page = PP.CraftersTab.Page()
        if page and page:IsVisible() and ui then Panel.DrawDrawer() end
        return
    end
    -- The bags change the materials' counts: the drawer alone, unless the
    -- list is filtered by them.
    if what == "bags" and not view.reagents then
        local page = PP.CraftersTab.Page()
        if page and page:IsVisible() and ui then Panel.DrawDrawer() end
        return
    end
    -- A roster read that changed nothing (#89) leaves the counts, the
    -- people and the list as they were. Only the drawer's notice of an
    -- incomplete read moves with time (its age): the drawer alone, and only
    -- while the read is incomplete (#92).
    if what == "read" then
        local page = PP.CraftersTab.Page()
        if select(2, PP.Roster.Model()) and page and page:IsVisible() and ui then Panel.DrawDrawer() end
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
