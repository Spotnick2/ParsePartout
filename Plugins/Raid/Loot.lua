-- Loot.lua: what a raid boss dropped, as the raid's clients saw it (#213,
-- docs/RAID-HELPERS.md section 14). Pure: every client call is injected, and
-- nothing is drawn or sent here.
--
-- A list is a kill: the encounter and the instance's own copy (a GUID's zone
-- UID). It holds sources (corpses, a chest) by GUID, each a count per item. It's
-- a merge: per source and item, the largest count seen or heard. So nobody has
-- to be elected to announce it, and any order, repeat or loss is harmless.
-- Nobody can tell that a list is complete, so nothing here says so.
--
-- Wire: BL <protocol> <encounter> <source GUID> <item>*<count> ...
--       BP <protocol> <encounter> <zone UID> <item>*<total> ...   (posted in chat, the list's
--       cumulative total, so a second copy posted later says 2)

local _, ns = ...
if not ns.ok then return end

local Loot = {}
ns.Loot = Loot

Loot.PROTOCOL = "1"
Loot.QUALITY = 3        -- rare: the least an item must be
Loot.OPEN = 300         -- s after a kill during which a chest or an add's corpse is its loot
Loot.ITEMS = 40         -- different items on a source, at most (a message's are bounded)
Loot.COUNT = 99         -- copies of one on a source, at most
Loot.TOTAL = 999        -- ...and in a list
Loot.SOURCES = 20       -- sources in a list, at most
Loot.LISTS = 20         -- lists kept, the oldest dropped
Loot.SLOT_ITEM = 1      -- Enum.LootSlotType.Item

-- A source's kind, zone UID and NPC (or object) id, from its GUID; nil for
-- anything but a corpse or a chest.
function Loot.Source(guid)
    if type(guid) ~= "string" or #guid > 80 then return nil end
    local kind, zone, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-(%d+)%-(%d+)%-%x+$")
    if kind ~= "Creature" and kind ~= "Vehicle" and kind ~= "GameObject" then return nil end
    return kind, zone, tonumber(id)
end

-- d: bosses (ns.BossData), dungeonBoss(npc) (a dungeon's, for the test mode),
--   isSecret(v), now(), itemKey(link) (Bank.ItemKey), encode(kind, ...) (Wire.Encode),
--   changed(list, fresh) (fresh: its first items, a reason to open the window),
--   loot = { count(), type(slot), link(slot), info(slot), sources(slot) }.
function Loot.New(d)
    local C = {}
    local lists, order = {}, {}       -- [key] = list; the keys, oldest first
    local names, killed = {}, {}      -- [encounter]: its name as the client gave it; seen killed
    local owner = {}                  -- [source GUID]: the encounter it was first listed under
    local current                     -- the last kill, until the next pull: { enc, at, chat }
    local pulled = false              -- a boss pulled since, and not killed

    -- The encounters each boss NPC fights in.
    local homes = {}
    for enc, npcs in pairs(d.bosses) do
        for npc, boss in pairs(npcs) do
            if boss then
                homes[npc] = homes[npc] or {}
                table.insert(homes[npc], enc)
            end
        end
    end

    local function plain(v, kind)
        if d.isSecret(v) or type(v) ~= kind then return nil end
        return v
    end

    -- A pull: the kill before it is over, what wasn't sent of it never will be,
    -- and what others still say of it opens nothing (section 14.3).
    function C.Pull()
        current, pulled = nil, true
        for _, list in pairs(lists) do
            for _, s in pairs(list.sources) do
                for item, n in pairs(s.mine) do s.heard[item] = math.max(s.heard[item] or 0, n) end
            end
        end
    end
    function C.Kill(enc, name, success)
        enc, success = plain(enc, "number"), plain(success, "number")
        if not enc or success ~= 1 then return end
        current, pulled = { enc = enc, at = d.now(), chat = {} }, false
        killed[enc], names[enc] = true, plain(name, "string")
    end
    function C.Clear()
        lists, order, killed, owner, current, pulled = {}, {}, {}, {}, nil, false
    end

    -- Whose loot a source is: its encounter, or nil (section 14.2).
    function C.Encounter(guid)
        local kind, _, id = Loot.Source(guid)
        if not kind then return nil end
        if owner[guid] then return owner[guid] end
        if current and d.now() - current.at <= Loot.OPEN then
            local npcs = d.bosses[current.enc]
            if kind == "GameObject" or npcs and npcs[id] ~= nil or d.dungeonBoss(id) then return current.enc end
        end
        if kind == "GameObject" or not homes[id] then return nil end
        if #homes[id] == 1 then return homes[id][1] end
        local one
        for _, enc in ipairs(homes[id]) do
            if killed[enc] then
                if one then return nil end
                one = enc
            end
        end
        return one
    end

    local function listOf(enc, zone, make)
        local key = enc .. ":" .. zone
        local list = lists[key]
        if not list and make then
            list = { key = key, enc = enc, zone = zone, sources = {}, size = 0, items = {}, posted = {},
                chat = current and current.enc == enc and current.chat or {} }
            lists[key] = list
            order[#order + 1] = key
            if #order > Loot.LISTS then lists[table.remove(order, 1)] = nil end
        end
        return list
    end

    -- An item's copies in a list: each source's larger count, added up.
    local function total(list, item)
        local n = 0
        for _, s in pairs(list.sources) do n = n + math.max(s.mine[item] or 0, s.heard[item] or 0) end
        return math.min(n, Loot.TOTAL)
    end
    C.Total = total

    -- Merges counts into one side of a source ("mine" or "heard"). True when
    -- the list shows something new.
    local function merge(enc, guid, side, items)
        local _, zone = Loot.Source(guid)
        enc = owner[guid] or enc               -- one source, one list, whoever says otherwise
        local list = listOf(enc, zone, true)
        local s = list.sources[guid]
        if not s then
            if list.size >= Loot.SOURCES then return false end
            s = { mine = {}, heard = {} }
            list.sources[guid], list.size, owner[guid] = s, list.size + 1, enc
        end
        local fresh, changed = #list.items == 0, false
        for _, it in ipairs(items) do
            if it.count > (s[side][it.item] or 0) then
                local before = total(list, it.item)
                s[side][it.item] = it.count
                if before == 0 then list.items[#list.items + 1] = it.item end
                if total(list, it.item) > before then changed = true end
            end
        end
        if changed then d.changed(list, fresh and (side == "mine" or not pulled)) end
        return changed
    end

    -- The loot window, read whole each time. True when a link wasn't there yet.
    function C.Read()
        local ok, n = pcall(d.loot.count)
        n = ok and plain(n, "number") or 0
        local found, guids, waiting = {}, {}, false
        for slot = 1, n do
            local okT, kind = pcall(d.loot.type, slot)
            if okT and plain(kind, "number") == Loot.SLOT_ITEM then
                local info = { pcall(d.loot.info, slot) }
                local quality = info[1] and plain(info[6], "number")
                local okL, link = pcall(d.loot.link, slot)
                local item = okL and d.itemKey(plain(link, "string"))
                if not item or not quality then
                    waiting = true
                elseif quality >= Loot.QUALITY then
                    local from = { pcall(d.loot.sources, slot) }
                    for i = 2, from[1] and #from or 0, 2 do
                        local guid, count = plain(from[i], "string"), plain(from[i + 1], "number") or 1
                        if guid and C.Encounter(guid) then
                            if not found[guid] then
                                found[guid] = {}
                                guids[#guids + 1] = guid
                            end
                            local has = found[guid][item]
                            if not has then
                                has = { item = item, count = 0 }
                                found[guid][item] = has
                                table.insert(found[guid], has)
                            end
                            has.count = math.min(has.count + math.max(1, math.floor(count)), Loot.COUNT)
                        end
                    end
                end
            end
        end
        for _, guid in ipairs(guids) do merge(C.Encounter(guid), guid, "mine", found[guid]) end
        return waiting
    end

    -- Messages of `kind` for `items`, as many as fit in each: { text, items }.
    local function pack(kind, enc, where, items)
        local out, held = {}, {}
        local function text(list)
            local fields = {}
            for i, it in ipairs(list) do fields[i] = it.item .. "*" .. it.count end
            return d.encode(kind, Loot.PROTOCOL, enc, where, unpack(fields))
        end
        for _, it in ipairs(items) do
            held[#held + 1] = it
            if not text(held) then                       -- one too many: it starts the next
                held[#held] = nil
                if #held > 0 then out[#out + 1] = { text = text(held), items = held } end
                held = text({ it }) and { it } or {}     -- alone too long: never, a key is short
            end
        end
        if #held > 0 then out[#out + 1] = { text = text(held), items = held } end
        return out
    end

    -- What this client saw and no message said: { text, sent() }, sent() once it left.
    function C.Outgoing()
        local out = {}
        for _, key in ipairs(order) do
            local list = lists[key]
            for guid, s in pairs(list.sources) do
                local items = {}
                for _, item in ipairs(list.items) do
                    if (s.mine[item] or 0) > (s.heard[item] or 0) then
                        items[#items + 1] = { item = item, count = s.mine[item] }
                    end
                end
                for _, m in ipairs(pack("BL", list.enc, guid, items)) do
                    out[#out + 1] = { text = m.text, sent = function()
                        for _, it in ipairs(m.items) do s.heard[it.item] = math.max(s.heard[it.item] or 0, it.count) end
                    end }
                end
            end
        end
        return out
    end

    -- A message's items, or nil when one isn't what we write.
    local function parse(fields, most)
        local items = {}
        if #fields < 4 or #fields - 3 > Loot.ITEMS then return nil end
        for i = 4, #fields do
            local item, count = fields[i]:match("^(%d[%d:%-]*)%*(%d%d?%d?)$")
            count = tonumber(count)
            if not item or #item > 40 or not (item:match("^%d+$") or item:match("^%d+:%-?%d+$"))
                or count < 1 or count > most then return nil end
            items[#items + 1] = { item = item, count = count }
        end
        return items
    end

    -- BL and BP, from a member of the group (LootLive checks who).
    function C.Receive(kind, fields)
        if fields[1] ~= Loot.PROTOCOL then return end
        local enc, items = tostring(fields[2]):match("^%d%d?%d?%d?%d?%d?$"), parse(fields, kind == "BL" and Loot.COUNT or Loot.TOTAL)
        if not enc or not items then return end
        enc = tonumber(enc)
        if kind == "BL" then
            if Loot.Source(fields[3]) then merge(enc, fields[3], "heard", items) end
        elseif fields[3]:match("^%d+$") and #fields[3] <= 12 then
            C.Posted(listOf(enc, fields[3], true), items)
        end
    end

    -- Posted in the raid's chat: the counts there, the larger one kept.
    function C.Posted(list, items)
        for _, it in ipairs(items) do list.posted[it.item] = math.max(list.posted[it.item] or 0, it.count) end
        if #list.items > 0 then d.changed(list, false) end
    end
    -- A line of the group's chat, whoever wrote it, another addon included: each
    -- item it links is a copy the group was shown (« x2 » after it: two). Counted
    -- from the kill on, as a line can come before the loot's list (section 14.4).
    function C.Chat(text)
        text = plain(text, "string")
        local newest = C.Newest()
        local chat = current and current.chat or newest and newest.chat
        if not text or not chat then return end
        local any = false
        for link, after in text:gmatch("(|Hitem:[^|]+|h).-|h|?r?()") do
            local item = d.itemKey(link)
            if item then
                local n = tonumber(text:match("^ x(%d+)", after)) or 1
                chat[item], any = math.min((chat[item] or 0) + n, Loot.TOTAL), true
            end
        end
        if any and newest and newest.chat == chat then d.changed(newest, false) end
    end
    -- What isn't posted yet: { item, count (still to post), total }.
    function C.Unposted(list)
        local out = {}
        for _, item in ipairs(list.items) do
            local n = total(list, item)
            local left = n - math.max(list.posted[item] or 0, list.chat[item] or 0)
            if left > 0 then out[#out + 1] = { item = item, count = left, total = n } end
        end
        return out
    end
    -- The messages that tell the group so, `items` with their totals.
    function C.PostedMessages(list, items)
        local all = {}
        for i, it in ipairs(items) do all[i] = { item = it.item, count = it.total } end
        local out = {}
        for i, m in ipairs(pack("BP", list.enc, list.zone, all)) do out[i] = m.text end
        return out, all
    end

    -- The newest list with something in it, or nil.
    function C.Newest()
        for i = #order, 1, -1 do
            if #lists[order[i]].items > 0 then return lists[order[i]] end
        end
        return nil
    end
    function C.Name(enc) return names[enc] end

    return C
end

-- The chat's lines: `head`, then the links, split between two of them. `items`:
-- { item, count, total, link }. Each line: { text, items }.
function Loot.Lines(head, items, most)
    local out, line = {}, nil
    for _, it in ipairs(items) do
        local part = it.link .. (it.count > 1 and " x" .. it.count or "")
        if line and #line.text + 1 + #part > most then line = nil end
        if not line then
            line = { text = head .. part, items = {} }
            out[#out + 1] = line
        else
            line.text = line.text .. " " .. part
        end
        line.items[#line.items + 1] = it
    end
    return out
end
