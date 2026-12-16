-- CraftersAsk.lua: "!pp craft [item]" / "!pp artisan [item]" (#90,
-- docs/CRAFTERS-CHAT.md section 4.2), the first of Ask.lua's commands: a
-- guildmate links an item in guild chat, one Parse Partout client whispers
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
-- link. nil without one: a name typed without its link is ignored.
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

-- The command Ask's core runs (AskLive registers it).
function CA.Command()
    local Live, API = PP.CraftersLive, PP.API
    local function row(key)
        local cat = Live.Catalogue()
        return cat and cat.byKey[key] or nil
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
            local r = row(key)
            if r then
                Live.Name(r)
                Live.Link(r)
            end
        end,
        enabled = function() return Live.Index() ~= nil and Live.Catalogue() ~= nil end,
        key = CA.Key,
        answer = function(key, maxBytes)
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
