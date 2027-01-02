-- CraftersAsk.lua: "!pp craft [item]" / "!pp artisan [item]" (#90,
-- docs/CRAFTERS-CHAT.md section 4.2), the first of Ask.lua's commands: a
-- guildmate links an item in guild chat, or types its full name in French or
-- English (section 4.3), one Parse Partout client whispers
-- back who can make it (Crafters.Line, the line Partager puts in the chat
-- box, #136). Its switch, craftersAnswer, sits under the crafters'.
--
-- Key is pure (its tests load it alone); the command reads the client
-- through CraftersLive and Compat when Ask's core asks it.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local CA = {}
PP.CraftersAsk = CA

-- What a link asks about, by the catalogue's key: "i<item>" for an item,
-- "e<spell>" for an enchantment or a spell. The first complete link of a
-- kind we know, its closing delimiters required; "||H" is a typed "|", not a
-- link. nil without one; CA.Typed then reads a name.
CA.KINDS = { item = "i", enchant = "e", spell = "e" }
function CA.Key(rest)
    if type(rest) ~= "string" then return nil end
    local from = 1
    while true do
        local s, e, kind, id = rest:find("|H(%a+):(%d+)[^|]*|h%[.-%]|h", from)
        if not s then return nil end
        -- The pipes running up to this one: an even number is a typed "|".
        local run = 0
        local i = s
        while i >= 1 and rest:sub(i, i) == "|" do run, i = run + 1, i - 1 end
        local n = tonumber(id)
        if run % 2 == 1 and CA.KINDS[kind] and n then return CA.KINDS[kind] .. string.format("%d", n) end
        from = e + 1
    end
end

-- A typed name as it is compared: its letters and digits alone, no case, no
-- accents, no signs, no spaces, so "d'agilité", "d agilite" and "dagilite" are
-- one (Codex on #305); the client shortens some French enchantments' first word.
function CA.Fold(s)
    s = PP.Directory.Fold(s):gsub("[^a-z0-9]+", " "):gsub("^ ", "")
    return (s:gsub("^ench ", "enchantement"):gsub(" ", ""))
end

-- A question without a link: "n" and the folded name, or nil for none, a
-- broken link or a whole sentence. The name itself is the question, not what a
-- client finds for it: two clients with different lists still settle on one
-- answer.
CA.MAX_NAME = 80
function CA.Typed(rest)
    if type(rest) ~= "string" or rest:find("|", 1, true) then return nil end
    local name = CA.Fold(rest)
    if name == "" or #name > CA.MAX_NAME then return nil end
    return "n" .. name
end

-- CraftersNames.lua by folded name: the catalogue key, or false for a name two
-- of them share.
function CA.Index(names)
    local out = {}
    for key, both in pairs(names) do
        for name in both:gmatch("[^|]+") do
            local f = CA.Fold(name)
            local had = out[f]
            if had == nil then out[f] = key elseif had ~= key then out[f] = false end
        end
    end
    return out
end

-- The command Ask's core runs (AskLive registers it).
function CA.Command()
    local Live, API = PP.CraftersLive, PP.API
    -- The catalogue without its categories: placing its items is the page's
    -- work, and this runs on every client that hears a question.
    local function row(key)
        local cat = Live.Unplaced()
        return cat and cat.byKey[key] or nil
    end
    -- The catalogue key a question is about: a typed name's, looked up (the
    -- index built at the session's first one); nil unknown, false shared.
    local index
    local function resolve(key)
        if key:sub(1, 1) ~= "n" then return key end
        index = index or CA.Index(PP.CraftersNames)
        return index[key:sub(2)]
    end
    -- A key's link, by its own kind: an item's never a spell's of the same id
    -- (Codex on #157).
    local function link(key)
        local id = tonumber(key:sub(2))
        if key:sub(1, 1) == "i" then return API.ItemLink(id) end
        return API.SpellLink(id)
    end
    return {
        id = "craft",
        words = { "craft", "artisan" },
        -- Listening: the switches; the pack and combat are only for answering.
        listening = function()
            return PP.db ~= nil and Live.On() and PP.db.craftersAnswer ~= false
        end,
        -- Before answering: the pack loaded (out of combat: Armory.Shown, as
        -- the crafters' page does), the item's name and link asked for, so
        -- they're there when the window closes 3 s later.
        prepare = function(key)
            if not API.InCombat() then PP.Armory.Shown(Live._surface) end
            key = resolve(key)
            local r = key and row(key)
            if r then
                Live.Name(r)
                Live.Link(r)
            end
        end,
        enabled = function() return Live.Index() ~= nil and Live.Unplaced() ~= nil end,
        key = function(rest) return CA.Key(rest) or CA.Typed(rest) end,
        answer = function(asked, maxBytes)
            local key = resolve(asked)
            if not key then
                local line = PP.LComm(key == false and "CRAFTERS_ASK_SHARED" or "CRAFTERS_ASK_NAME")
                return #line <= maxBytes and line or nil
            end
            local r = row(key)
            if r then return Live.ShareLine(r, maxBytes) end
            -- Not in the catalogue, which leaves some recipes out: said so,
            -- never "can't be made" (Codex S3).
            local l = link(key)
            if not l then return nil end
            local line = PP.LComm("CRAFTERS_ASK_UNKNOWN", l)
            return #line <= maxBytes and line or nil
        end,
    }
end
