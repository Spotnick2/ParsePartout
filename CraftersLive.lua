-- CraftersLive.lua: the guild crafters' core on the client (#8,
-- docs/CRAFTERS.md sections 4, 5 and 7), as GroupesLive is the board's: the
-- library, the Armory pack and the roster fed to Crafters.lua's pure core,
-- the item names, the categories, the kill switch. CraftersTab.lua and
-- CraftersPanel.lua draw what it answers.
--
-- Every read of the pack goes through Armory.Data (Codex F7): the switch off,
-- the pack refused or past 30 days, and the index goes with it. Presence
-- comes from the newest roster read, the alt links from the model (Codex F8).

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local C, CD = PP.Crafters, PP.CraftersData
local Live = {}
PP.CraftersLive = Live

Live.LIB = "LibForeverRecipes-1.0"
Live.MAX_PENDING = 20       -- names asked of the server at once (Codex F10)
Live.NAME_TIMEOUT = 10      -- s: a name not answered by then is given up for the session
Live.TIP_NAMES = 3          -- the online crafters a row's tooltip names

local cache = C.NewCache()
local listeners = {}
local placed                -- the catalogue's categories: { cat, roots, nodes }
local names, retired = {}, {}
local pending, queue, queued, nPending = {}, {}, {}, 0
-- Read again once the roster or the pack changed (dropCounts):
local counts, countsFor = {}, nil           -- a row's counts, by the row; the index they're from
local counter, isOnline     -- Crafters.Counter for that index, its two functions
local people                -- the core's people dependencies
local redrawToken, redrawQueued = 0, false
local expiryAt              -- the deadline a timer is waiting for
local armExpiry             -- set with Live.Shown
local described = {}        -- spell -> true: its data asked for, for its description (#112)
local textToken, textQueued = 0, false
local events = CreateFrame("Frame")

local function plain(v) if not API.IsSecret(v) then return v end end
local function dropCounts() people, counts, countsFor, counter, isOnline = nil, {}, nil, nil, nil end

function Live.On() return PP.db ~= nil and PP.db.crafters ~= false end
function Live.HideOffline() return PP.db ~= nil and PP.db.craftersHideOffline == true end
-- The drawer's description and Requiert line (#112): on unless turned off,
-- and only with the module on.
function Live.NeedsOn() return Live.On() and PP.db.craftersNeeds ~= false end
-- A character of the player's own: this account opened the page on it
-- (craftersOwn, recorded by Live.Shown), or AltStable says so.
function Live.Own(guid)
    if type(guid) ~= "string" then return false end
    local own = PP.db and rawget(PP.db, "craftersOwn")
    if type(own) == "table" and own[guid] == true then return true end
    return API.AltStableOwns(guid)
end

-- The slot an enchantment goes on (CraftersSlots.lua), "other" when the
-- client's table doesn't place it; nil for an item.
function Live.SlotOf(row)
    if not row.enchant then return nil end
    local t = PP.CraftersSlots and PP.CraftersSlots.SPELL
    return t and t[row.enchant] or "other"
end

-- How many of the catalogue's enchantments go on each slot.
function Live.Slots()
    local cat = Live.Catalogue()
    local out = {}
    if not cat then return out end
    for _, row in ipairs(cat.rows) do
        local s = Live.SlotOf(row)
        if s then out[s] = (out[s] or 0) + 1 end
    end
    return out
end

function Live.Favorite(key)
    local favs = PP.db and rawget(PP.db, "craftersFavorites")
    return type(favs) == "table" and favs[key] == true
end

-- fn(what): "roster", "pack", "names", "favorites", "setting", "toggle", "bags",
-- "text" (a recipe's description came, #112).
function Live.OnChange(fn) listeners[#listeners + 1] = fn end
local function notify(what)
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn, what)
        if not ok then API.Fail("crafters " .. what, err) end
    end
end

-- Something the lists depend on changed: the roster, the pack and which
-- characters are the player's own ("own", AltStable's word) invalidate the
-- counts and the people, dropped at once, the page hidden too; so is the
-- index of a pack that may no longer be shown.
function Live.Changed(what)
    if what == "roster" or what == "pack" or what == "own" then dropCounts() end
    if what == "pack" and PP.Armory.Data() == nil then cache.index(nil) end
    -- The Armory switch turned on with the page open: the pack is read now
    -- (or after combat), as on the page's show.
    if what == "pack" and Live.On() and PP.CraftersTab.IsShown() then
        PP.Armory.Shown(Live._surface)
        armExpiry()
    end
    notify(what)
end

--------------------------------------------------------------------------------
-- The library and the catalogue
--------------------------------------------------------------------------------

function Live.Lib()
    local stub = rawget(_G, "LibStub")
    if type(stub) ~= "table" or type(stub.GetLibrary) ~= "function" then return nil end
    local ok, lib = pcall(stub.GetLibrary, stub, Live.LIB, true)
    return ok and lib or nil
end

local function recipe(spell)
    local lib = Live.Lib()
    if not lib then return nil end
    local ok, r = pcall(lib.Recipe, lib, spell)
    return ok and r or nil
end

-- An item's class, subclass, slot (equip location) and icon, or nil.
local function itemInfo(id)
    local ci = rawget(_G, "C_Item")
    if type(ci) ~= "table" or type(ci.GetItemInfoInstant) ~= "function" then return nil end
    local ok, _, _, _, equip, icon, class, sub = pcall(ci.GetItemInfoInstant, id)
    if not ok then return nil end
    class, sub, equip, icon = plain(class), plain(sub), plain(equip), plain(icon)
    if type(class) ~= "number" then return nil end
    return class, sub, equip, icon
end

-- The categories: the auction house's tree (CraftersData), each item placed
-- once per catalogue build, the empty nodes kept out by their counts. An item
-- the tree can't place goes to Miscellaneous (section 4).
local function place(cat)
    local enum = rawget(_G, "Enum")
    local roots, missing = nil, nil
    if type(enum) == "table" then roots, missing = CD.Resolve(enum) end
    if not roots then
        API.Fail("crafters tree", tostring(missing or "Enum"))
        roots = {}
    end
    local nodes = {}
    local function number(list, prefix, depth, parent)
        for i, n in ipairs(list) do
            n.id, n.depth, n.parent, n.count = prefix .. i, depth, parent, 0
            nodes[n.id] = n
            number(n.kids, n.id .. ".", depth + 1, n)
        end
    end
    number(roots, "n", 1, nil)
    local misc
    for _, n in ipairs(roots) do
        if n.label.global == "AUCTION_CATEGORY_MISCELLANEOUS" then misc = n end
    end
    local inv = type(enum) == "table" and enum.InventoryType or {}
    for _, row in ipairs(cat.rows) do
        row.nodes = {}
        if row.item then
            local class, sub, equip, icon = itemInfo(row.item)
            row.icon = icon
            local slot = equip and CD.EQUIP[equip] and inv[CD.EQUIP[equip]]
            local node, path
            if class then node, path = CD.Place(roots, class, sub, slot) end
            if not node then path = misc and { misc } or {} end
            for _, n in ipairs(path) do
                row.nodes[n.id] = true
                n.count = n.count + 1
            end
        end
    end
    return { cat = cat, roots = roots, nodes = nodes }
end

-- The catalogue of the library's active revision, or nil without the library
-- or with the switch off. Its rows are in no category yet: enough for a
-- question in guild chat, which every client hears (CraftersAsk.lua).
function Live.Unplaced()
    if not Live.On() then return nil end
    local lib = Live.Lib()
    if not lib then return nil end
    local ok, cat = pcall(cache.catalogue, lib)
    if not ok then
        API.Fail("crafters catalogue", cat)
        return nil
    end
    return cat
end

-- The same one, its rows placed: what the page shows.
function Live.Catalogue()
    local cat = Live.Unplaced()
    if cat and (not placed or placed.cat ~= cat) then placed = place(cat) end
    return cat
end

-- The categories of the catalogue: { roots, nodes }, or nil.
function Live.Tree()
    if not Live.Catalogue() then return nil end
    return placed
end

-- The skill lines the catalogue's recipes are of, by the client's name.
function Live.Lines()
    local cat = Live.Catalogue()
    local seen, out = {}, {}
    for _, row in ipairs(cat and cat.rows or {}) do
        for line in pairs(row.lines) do
            if not seen[line] then
                seen[line] = true
                out[#out + 1] = { id = line, name = API.SkillLineName(line) or tostring(line) }
            end
        end
    end
    table.sort(out, function(a, b) return PP.Directory.Fold(a.name) < PP.Directory.Fold(b.name) end)
    return out
end

--------------------------------------------------------------------------------
-- Names: there at once, mostly (run #645); the rest asked for (Codex F10)
--------------------------------------------------------------------------------

local function nameNow(row)
    local ok, n
    if row.item then
        local ci = rawget(_G, "C_Item")
        if type(ci) ~= "table" or type(ci.GetItemNameByID) ~= "function" then return nil end
        ok, n = pcall(ci.GetItemNameByID, row.item)
    else
        local cs = rawget(_G, "C_Spell")
        if type(cs) ~= "table" or type(cs.GetSpellName) ~= "function" then return nil end
        ok, n = pcall(cs.GetSpellName, row.enchant)
    end
    n = ok and plain(n) or nil
    return type(n) == "string" and n ~= "" and n or nil
end

local function redrawSoon()
    if redrawQueued then return end
    redrawQueued = true
    local token = redrawToken
    C_Timer.After(0, function()
        if token ~= redrawToken then return end
        redrawQueued = false
        notify("names")
    end)
end

-- A description came (#112): the drawer is drawn again on the next frame,
-- once for any number of them. Never at once: the client can answer the
-- load inside the request (ITEM_DATA_LOAD_RESULT did, 2026-12-05), and the
-- request is made while the drawer draws (Live.Description), so a draw at
-- once would nest in it (Codex on #113).
local function textSoon()
    if textQueued then return end
    textQueued = true
    local token = textToken
    C_Timer.After(0, function()
        if token ~= textToken then return end
        textQueued = false
        if Live.NeedsOn() then notify("text") end
    end)
end

local start
-- The queue is drained by one loop at a time: the client can answer a request
-- inside the call (ITEM_DATA_LOAD_RESULT fired before RequestLoadItemDataByID
-- returns), and an answer starting the next request from inside it nested one
-- call per queued name, a C stack overflow on the real library (in game,
-- 2026-12-05). An answer arriving inside the loop leaves it to the loop.
local draining = false
local function drain()
    if draining then return end
    draining = true
    while nPending < Live.MAX_PENDING and #queue > 0 do
        local nextRow = table.remove(queue, 1)
        queued[nextRow.key] = nil
        start(nextRow)
    end
    draining = false
end

local function finish(key, ok)
    local entry = pending[key]
    if not entry then return end
    pending[key], nPending = nil, nPending - 1
    local n = ok and nameNow(entry.row) or nil
    if n then names[key] = n else retired[key] = true end
    drain()
    redrawSoon()
end

-- Marked pending BEFORE it is asked for: the answer can come at once.
start = function(row)
    local key = row.key
    local entry = { row = row }
    pending[key], nPending = entry, nPending + 1
    local ok
    if row.item then
        ok = pcall(C_Item.RequestLoadItemDataByID, row.item)
    else
        ok = pcall(C_Spell.RequestLoadSpellData, row.enchant)
    end
    if not ok then return finish(key, false) end
    C_Timer.After(Live.NAME_TIMEOUT, function()
        if pending[key] == entry then finish(key, false) end
    end)
end

local function request(row)
    local key = row.key
    if pending[key] or retired[key] or queued[key] then return end
    queue[#queue + 1], queued[key] = row, true
    drain()
end

-- A row's name, or nil while it loads (or after it failed): such a row matches
-- no search and sorts last.
function Live.Name(row)
    local n = names[row.key]
    if n then return n end
    if retired[row.key] or not Live.On() then return nil end
    n = nameNow(row)
    if n then
        names[row.key] = n
        return n
    end
    request(row)
    return nil
end

-- A material's name, asked for like a row's when the client doesn't hold it
-- yet: the names' redraw shows it (#82: "#4361" in the drawer).
function Live.ItemName(item)
    return Live.Label({ key = "i" .. tostring(item), item = item })
end

-- What a row shows: its name; "Chargement…" while it's asked for; its id
-- only once the client gave up on it (#82's third review).
function Live.Label(row)
    local n = Live.Name(row)
    if n then return n end
    if pending[row.key] or queued[row.key] then return PP.L("CRAFTERS_LOADING") end
    return "#" .. tostring(row.item or row.enchant)
end

-- The names still being asked for.
function Live.Waiting() return nPending + #queue end

events:SetScript("OnEvent", function(_, event, id, ok)
    if event == "BAG_UPDATE_DELAYED" then
        if Live.On() then notify("bags") end
        return
    end
    if API.IsSecret(id) then return end
    -- A description asked for (#112) came: the drawer is drawn again.
    if event == "SPELL_TEXT_UPDATE" then
        if described[id] and Live.NeedsOn() then textSoon() end
        return
    end
    if event == "ITEM_DATA_LOAD_RESULT" then
        finish("i" .. tostring(id), not API.IsSecret(ok) and ok == true)
    elseif event == "SPELL_DATA_LOAD_RESULT" then
        finish("e" .. tostring(id), not API.IsSecret(ok) and ok == true)
        if described[id] and Live.NeedsOn() then textSoon() end
    end
end)

--------------------------------------------------------------------------------
-- The pack, the roster, the people
--------------------------------------------------------------------------------

local surface = { on = Live.On, refresh = function() Live.Changed("pack") end }
Live._surface = surface

-- The index of the pack that may be shown now, or nil (section 5).
function Live.Index()
    if not Live.On() then return nil end
    local index, n = cache.index(PP.Armory.Data())
    if index then
        -- A question in chat can read it with the page never opened: its timer too.
        if not expiryAt then armExpiry() end
    elseif people or countsFor then
        dropCounts()
    end
    return index, n
end

-- The core's people dependencies, built once per roster or pack change: a character by
-- Armory id from the last complete model (never added: a pack character not
-- in it isn't shown), its person, the newest roster row for presence.
local function peopleDeps()
    if people then return people end
    local model = PP.Roster.Model()
    local byId = {}
    if model then
        for guid, p in pairs(model.personOf) do
            local c = p.main.guid == guid and p.main or nil
            if not c then
                for _, a in ipairs(p.alts) do if a.guid == guid then c = a end end
            end
            local id = PP.Armory.IdOf(guid)
            if id and c then byId[id] = c end
        end
    end
    people = {
        rowOf = function(id) return byId[id] end,
        personOf = function(guid) return model and model.personOf[guid] or nil end,
        latest = function(guid) return PP.Roster.ByGuid(guid) end,
        key = PP.Directory.Key,
        mine = function(guid) return Live.MineChar(guid, model) end,
        self = API.PlayerGuid,
    }
    return people
end

-- Whether a character is proven the player's own, on its own evidence
-- (#82's review): the one playing, recorded here or by AltStable, or linked
-- to the player's person with neither link a guess.
function Live.MineChar(guid, model)
    local me = API.PlayerGuid()
    if not me then return false end
    -- "Pas à moi" (#5, F2): never the player's, whatever else says so.
    local alts = rawget(PP, "AltsLive")
    local mine = alts and alts.On() and alts.Mine()
    if guid ~= me and mine and mine.excluded[guid] ~= nil then return false end
    if guid == me or Live.Own(guid) then return true end
    local person = model and model.personOf[guid]
    if not person or person ~= model.personOf[me] then return false end
    local function linkOf(g)
        if person.main.guid == g then return person.main end
        for _, a in ipairs(person.alts or {}) do if a.guid == g then return a end end
    end
    local mineC, c = linkOf(me), linkOf(guid)
    return mineC ~= nil and c ~= nil and not mineC.linkGuess and not c.linkGuess
end

-- A row's crafters in numbers, { online (one on an alt counts), total }, or
-- nil without the pack. Kept by the row itself: another library revision
-- makes new rows, whose recipes may differ.
function Live.Counts(row)
    local index = Live.Index()
    if not index then return nil end
    if countsFor ~= index then
        counts, countsFor = {}, index
        counter, isOnline = C.Counter(index, peopleDeps())
    end
    local c = counts[row]
    if not c then
        c = counter(row)
        counts[row] = c
    end
    return c
end

-- A row's crafters as people and their counts, merged across every recipe
-- that makes it (Crafters.People); nil without the pack.
function Live.People(row)
    local index = Live.Index()
    if not index then return nil end
    return C.People(C.CraftersOf(row, index), peopleDeps())
end

-- The client's link for a row (#136): an item's once the client holds it,
-- an enchantment's spell; nil otherwise.
function Live.Link(row)
    if row.item then return API.ItemLink(row.item) end
    return API.SpellLink(row.enchant)
end

-- The line for the chat (#136, docs/CRAFTERS-CHAT.md section 2), in the
-- guild's communications language, at most maxBytes; nil without the pack,
-- or when nothing fits.
function Live.ShareLine(row, maxBytes)
    local list, n = Live.People(row)
    if not list then return nil end
    local head = { link = Live.Link(row), name = Live.Name(row) }
    return C.Line(head, list, n, PP.LComm, maxBytes)
end

-- The first few crafters online for a row's tooltip, by name. Only they are
-- built: scrolling drags the pointer over every row, 31 KB of people each.
function Live.OnlineNames(row)
    local out, c = {}, Live.Counts(row)
    if not c or c.online == 0 then return out end
    local list = C.People(C.CraftersOf(row, countsFor, isOnline), peopleDeps())
    for _, e in ipairs(list) do
        if (e.state == "online" or e.state == "alt") and #out < Live.TIP_NAMES then
            out[#out + 1] = e.target and e.target.name or e.chars[1].name
        end
    end
    return out
end

-- The reagents of a recipe, { { item, need, have } }, the bags only.
local function bagCount(item)
    local ci = rawget(_G, "C_Item")
    if type(ci) ~= "table" or type(ci.GetItemCount) ~= "function" then return 0 end
    local ok, n = pcall(ci.GetItemCount, item)
    n = ok and plain(n) or nil
    return type(n) == "number" and n or 0
end
function Live.Reagents(spell)
    local r = recipe(spell)
    local out = {}
    local list = r and r.reagents or {}
    for i = 1, #list, 2 do
        local item, need = list[i], list[i + 1] or 1
        out[#out + 1] = { item = item, need = need, have = bagCount(item) }
    end
    return out
end

local function canMake(spell)
    local list = Live.Reagents(spell)
    if #list == 0 then return false end
    for _, rg in ipairs(list) do
        if rg.have < rg.need then return false end
    end
    return true
end

local function lineOf(spell)
    local r = recipe(spell)
    return r and r.line
end
Live.LineOf = lineOf
Live.Recipe = recipe

-- A station's or a tool's name (#112): the client's own, from
-- CraftersNeeds.lua, in the addon's language; else "Poste nº N" / "Outil nº N".
function Live.NeedName(kind, id)
    local d = PP.CraftersNeeds
    local t = d and d[kind == "station" and "STATIONS" or "TOOLS"]
    local e = t and t[id]
    if e then return e[PP.Locale.Current()] or e.fr end
    return PP.L(kind == "station" and "CRAFTERS_STATION_N" or "CRAFTERS_TOOL_N", id)
end

-- What a recipe needs besides its materials (#112), as names: its station,
-- its tools in the library's order, then its tool items (Flint and Tinder) by
-- their item names. Empty when it needs none, or with the setting off.
function Live.Needs(spell)
    local out = {}
    if not Live.NeedsOn() then return out end
    local r = recipe(spell)
    if type(r) ~= "table" then return out end
    if type(r.station) == "number" then out[#out + 1] = Live.NeedName("station", r.station) end
    for _, c in ipairs(type(r.tools) == "table" and r.tools or {}) do out[#out + 1] = Live.NeedName("tool", c) end
    for _, i in ipairs(type(r.toolitems) == "table" and r.toolitems or {}) do out[#out + 1] = Live.ItemName(i) end
    return out
end

-- The recipe spell's own description (#112), in the client's language, or
-- nil: most recipes that make an item have none. It is "" while the spell's
-- data isn't loaded, even with its name known (the API's documentation;
-- AltStable #643's review): then the load is asked for once, and the drawer
-- is drawn again when it comes (SPELL_TEXT_UPDATE, SPELL_DATA_LOAD_RESULT).
-- Nothing shows meanwhile: no blank row, no "Chargement…".
function Live.Description(spell)
    if not Live.NeedsOn() then return nil end
    local cs = rawget(_G, "C_Spell")
    if type(cs) ~= "table" or type(cs.GetSpellDescription) ~= "function" then return nil end
    local ok, text = pcall(cs.GetSpellDescription, spell)
    text = ok and plain(text) or nil
    if type(text) == "string" and text ~= "" then return text end
    if described[spell] or type(cs.IsSpellDataCached) ~= "function" then return nil end
    local okc, cached = pcall(cs.IsSpellDataCached, spell)
    if okc and plain(cached) == false then
        described[spell] = true
        if type(cs.RequestLoadSpellData) == "function" then pcall(cs.RequestLoadSpellData, spell) end
    end
    return nil
end

-- A row's detail, for the drawer: each recipe with its profession, its
-- reagents and its crafters as people (Codex F5, F8):
-- { pack = whether the pack may be shown, recipes = { { spell, line,
--   reagents, people, counts, alt } } }.
function Live.Detail(row)
    local index = Live.Index()
    local d = index and peopleDeps()
    local out = { pack = index ~= nil, recipes = {} }
    for _, spell in ipairs(row.spells) do
        local list, n = {}, { online = 0, total = 0 }
        if index then list, n = C.People(C.CraftersOf({ spells = { spell } }, index), d) end
        local alt = 0
        for _, e in ipairs(list) do if e.state == "alt" then alt = alt + 1 end end
        out.recipes[#out.recipes + 1] = { spell = spell, line = lineOf(spell), reagents = Live.Reagents(spell),
                                          people = list, counts = n, alt = alt }
    end
    return out
end

-- The rows a node, a search, a profession and the filters keep, sorted.
-- opts: node ("all", "fav", "ench", "ench:<slot>" or a node id), text (as typed), line,
-- known, online, reagents, by, desc.
function Live.Rows(opts)
    local cat = Live.Catalogue()
    if not cat then return {} end
    local node = opts.node or "all"
    local sub = { rows = {} }
    for _, row in ipairs(cat.rows) do
        local keep
        if node == "all" then keep = true
        elseif node == "fav" then keep = Live.Favorite(row.key)
        elseif node == "ench" then keep = row.enchant ~= nil
        elseif node:sub(1, 5) == "ench:" then keep = Live.SlotOf(row) == node:sub(6)
        else keep = row.nodes and row.nodes[node] == true end
        if keep then sub.rows[#sub.rows + 1] = row end
    end
    local text = opts.text and PP.Directory.Fold(opts.text) or nil
    return C.List(sub, { text = text, line = opts.line, known = opts.known, online = opts.online,
                         reagents = opts.reagents, by = opts.by, desc = opts.desc }, {
        name = Live.Name, fold = PP.Directory.Fold, counts = Live.Counts, canMake = canMake, lineOf = lineOf,
    })
end

--------------------------------------------------------------------------------
-- Showing, the 30-day limit, the switch
--------------------------------------------------------------------------------

-- The tab showing: the pack loaded (or waited for, after combat), the names
-- asked for, and a timer that redraws at the pack's first refused second
-- (Armory.Data accepts built + TTL, so built + TTL + 1: section 5).
-- Armed again on every pack change while the page shows (Codex, #82): a pack
-- loaded after the show (after combat, the Armory switch turned on) gets its
-- timer too. A timer can't be taken back, so there is one per deadline,
-- however often the page shows; it fires with the page hidden too, and the
-- pack's index is freed.
armExpiry = function()
    local d = PP.Armory.Data()
    local at = d and d.built + PP.Armory.TTL + 1
    if not at or at == expiryAt then return end
    expiryAt = at
    C_Timer.After(math.max(1, at - time()), function()
        if expiryAt ~= at then return end
        expiryAt = nil
        if Live.On() then Live.Changed("pack") end
    end)
end

function Live.Shown()
    if not Live.On() then return end
    -- This character is the account's own, for its other characters' pages.
    local me, own = API.PlayerGuid(), rawget(PP.db, "craftersOwn")
    if me and type(own) == "table" then own[me] = true end
    -- BAG_UPDATE_DELAYED: the drawer's Sacs / Requis and the reagents filter
    -- follow the bags while the page shows (Codex, #82).
    -- SPELL_TEXT_UPDATE: a recipe's description came (#112).
    API.RegisterEvents(events, { "ITEM_DATA_LOAD_RESULT", "SPELL_DATA_LOAD_RESULT", "BAG_UPDATE_DELAYED",
                                 "SPELL_TEXT_UPDATE" })
    PP.Armory.Shown(surface)
    armExpiry()
end

-- The tab hidden: the bags and the descriptions no longer followed.
function Live.Hidden()
    events:UnregisterEvent("BAG_UPDATE_DELAYED")
    events:UnregisterEvent("SPELL_TEXT_UPDATE")
end

-- The switch turned. Off is inert: the tab, page and drawer go (CraftersTab),
-- the events are unregistered, a wait for the pack dropped, the names and
-- any queued redraw stopped, the index and the catalogue released.
function Live.Toggled()
    dropCounts()
    if not Live.On() then
        events:UnregisterAllEvents()
        PP.Armory.Drop(surface)
        cache.release()
        placed = nil
        names, retired, pending, queue, queued, nPending, draining = {}, {}, {}, {}, {}, 0, false
        described, textToken, textQueued = {}, textToken + 1, false
        redrawToken, redrawQueued = redrawToken + 1, false
    end
    PP.CraftersTab.Toggled()
    notify("toggle")
end

-- A roster read that changed something redraws the counts and the drawer
-- (presence is live). One that changed nothing keeps the counts and tells
-- the page, whose drawer shows an incomplete read's age (#89, #92).
PP.Roster.OnChange(function(what)
    if not Live.On() then return end
    if what == "same" then notify("read") else Live.Changed("roster") end
end)

-- AltStable learning that a character is the player's (a scan, a sync from
-- another of their accounts) changes which crafters are "mine": the counts
-- are read again. Roster reads used to do it every few seconds (#89).
local function watchAltStable()
    API.AltStableOn("ProvenanceChanged", "provenance", function()
        if Live.On() then Live.Changed("own") end
    end)
end
local login = CreateFrame("Frame")
login:SetScript("OnEvent", watchAltStable)
API.RegisterEvents(login, { "PLAYER_LOGIN" })

Live._test = {
    reset = function()
        events:UnregisterAllEvents()
        cache.release()
        dropCounts()
        placed, expiryAt = nil, nil
        names, retired, pending, queue, queued, nPending, draining = {}, {}, {}, {}, {}, 0, false
        described, textToken, textQueued = {}, textToken + 1, false
        redrawToken, redrawQueued = redrawToken + 1, false
    end,
    pending = function() return pending end,
    queue = function() return queue end,
    retired = function() return retired end,
    described = function() return described end,
    events = events,
    canMake = canMake,
    watchAltStable = watchAltStable,
}
