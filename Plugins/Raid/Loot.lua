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
-- What someone received, as the client's chat says it, counts too (#324): the
-- corpse may be empty before anyone here opens it. By item, for the whole kill;
-- the larger of that count and the sources' holds.
--
-- Clients can disagree on whose a source is (a chest opened after the next
-- kill). Each says since when it has its claim, the kill's server time, and the
-- earliest kill's holds everywhere (section 14.2).
--
-- Wire: BL <protocol> <encounter>[@<kill time>] <source GUID> <item>*<count> ...
--       BP, the same: these copies are posted in chat.

local _, ns = ...
if not ns.ok then return end

local Loot = {}
ns.Loot = Loot

Loot.PROTOCOL = "1"
Loot.QUALITY = 3        -- rare: the least an item must be
Loot.OPEN = 300         -- s after a kill during which a chest or an add's corpse is its loot
Loot.SAME = 15               -- seconds between two clients' times of one kill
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

-- What the client writes before a looted item's link, from its own formats
-- ("%s receives loot: %s."; "You receive loot: %s"): never an item made or given.
-- A stack's are the same words in English and French, the addon's languages.
function Loot.Markers(other, own)
    local out = {}
    out[1] = type(other) == "string" and other:match("^%%s(.-)%%s") or nil
    out[#out + 1] = type(own) == "string" and own:match("^(.-)%%s") or nil
    for i = #out, 1, -1 do
        if out[i] == "" then table.remove(out, i) end
    end
    return out
end

-- The link and the count of a line that says someone received loot, or nil.
function Loot.Received(text, markers)
    for _, m in ipairs(markers) do
        local _, e = text:find(m, 1, true)
        if e then
            local link, after = text:match("(|c[^|]*|Hitem:[^|]+|h.-|h|r)()", e + 1)
            if link then return link, tonumber(text:match("^ ?x(%d+)", after)) or 1 end
        end
    end
end

-- d: bosses (ns.BossData), dungeonBoss(npc) (a dungeon's, for the test mode),
--   isSecret(v), now(), time() (the server's), itemKey(link) (Bank.ItemKey), encode(kind, ...) (Wire.Encode),
--   changed(list, fresh) (fresh: its first items, a reason to open the window),
--   quality(link) (nil until the client has the item), markers (Loot.Markers),
--   loot = { count(), type(slot), link(slot), info(slot), sources(slot) }.
function Loot.New(d)
    local C = {}
    local lists = {}                  -- the oldest first; one dropped is `gone`
    local home, before = {}, {}       -- [encounter]: homeOf; the kill before it, once over
    local latest                      -- the last kill's homeOf, past the pull too
    local names, killed = {}, {}      -- [encounter]: its name as the client gave it; its kill { enc, at, time, wait, home }
    local owner = {}                  -- [source GUID]: whose it is, { enc, time, list }
    local current                     -- the last kill, until the next pull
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

    -- Where what's new of an encounter goes: made at its kill, or before it by a
    -- member's message. The next pull of that boss ends it, but for what a
    -- message late by a pull dates from that kill (`time`, 0 when it says none).
    local function homeOf(enc, time)
        local last, h = before[enc], home[enc]
        local off = last and time and math.abs(time - last.time) or math.huge
        if off <= Loot.SAME and not (h and h.time and math.abs(time - h.time) <= off) then return last end
        home[enc] = home[enc] or { enc = enc, chat = {}, got = {} }
        return home[enc]
    end

    local function over(enc)
        if home[enc] and home[enc].time then before[enc] = home[enc] end
        home[enc] = nil
    end

    -- A pull: the kill before it is over, what wasn't sent of it never will be,
    -- and what others still say of it opens nothing (section 14.3).
    function C.Pull(enc)
        current, pulled = nil, true
        enc = plain(enc, "number")
        if enc then over(enc) end
        for _, list in ipairs(lists) do
            for _, s in pairs(list.sources) do
                for item, n in pairs(s.mine) do s.heard[item] = math.max(s.heard[item] or 0, n) end
                s.again = nil
            end
        end
    end
    function C.Kill(enc, name, success)
        enc, success = plain(enc, "number"), plain(success, "number")
        if not enc or success ~= 1 then return end
        if home[enc] and home[enc].time then over(enc) end
        local h = homeOf(enc)
        h.time, latest = d.time(), h
        current, pulled = { enc = enc, at = d.now(), time = d.time(), wait = {}, home = h }, false
        killed[enc], names[enc] = current, plain(name, "string")
        if h.list and #h.list.items > 0 then d.changed(h.list, true) end          -- a member told of it first
    end
    function C.Clear()
        lists, home, before, killed, owner, current, latest, pulled = {}, {}, {}, {}, {}, nil, nil, false
    end

    -- Whose loot a source is: its encounter and since when, or nil (section
    -- 14.2). A time of 0, the strongest: a boss of that encounter alone.
    function C.Encounter(guid)
        local kind, _, id = Loot.Source(guid)
        if not kind then return nil end
        if owner[guid] then return owner[guid].enc, owner[guid].time end
        if current and d.now() - current.at <= Loot.OPEN then
            local npcs = d.bosses[current.enc]
            if kind == "GameObject" or npcs and npcs[id] ~= nil or d.dungeonBoss(id) then return current.enc, current.time end
        end
        if kind == "GameObject" or not homes[id] then return nil end
        if #homes[id] == 1 then return homes[id][1], 0 end
        local one
        for _, enc in ipairs(homes[id]) do
            if killed[enc] then
                if one then return nil end
                one = enc
            end
        end
        return one, one and killed[one].time
    end

    -- A home's list; from a corpse, the one of its `zone`. A list begun by the
    -- chat has no zone until its first corpse. Another zone is another
    -- instance's copy: a list apart, without what was received here.
    local function listOf(h, zone)
        if h.list and h.list.gone then h.list, h.chat, h.got = nil, {}, {} end          -- forgotten: what it knew too
        local list = h.list
        if list and (not zone or not list.zone or list.zone == zone) then
            list.zone = list.zone or zone
            return list
        end
        local apart = list ~= nil
        for i = apart and #lists or 0, 1, -1 do
            if lists[i].enc == h.enc and lists[i].zone == zone then return lists[i] end
        end
        list = { enc = h.enc, zone = zone, sources = {}, size = 0, items = {}, said = {},
            chat = apart and {} or h.chat, got = apart and {} or h.got }
        if not apart then h.list = list end
        -- An earlier kill's, heard of only now: behind the last kill's, and never opened over it (merge).
        list.late = h.time and h ~= latest or false
        local at = #lists + 1
        for i = list.late and #lists or 0, 1, -1 do
            if lists[i] == latest.list then at = i end
        end
        table.insert(lists, at, list)
        if #lists > Loot.LISTS then table.remove(lists, 1).gone = true end
        return list
    end

    -- An item's copies in a list: each source's larger count, added up; or what
    -- was received since the kill, when that's more.
    local function total(list, item)
        local n = 0
        for _, s in pairs(list.sources) do n = n + math.max(s.mine[item] or 0, s.heard[item] or 0) end
        return math.min(math.max(n, list.got[item] or 0), Loot.TOTAL)
    end
    C.Total = total

    -- A source in its list, made or moved there: the earliest kill's claim holds,
    -- then the lowest encounter, whatever order the clients learn them in. Also
    -- the list it left, if any, and whether its list was empty. Nil when the list is full.
    local function place(enc, time, guid)
        local _, zone = Loot.Source(guid)
        local own = owner[guid]
        if own and (own.time < time or own.time == time and own.enc < enc) then enc, time = own.enc, own.time end
        local from = own and not own.list.gone and own.list or nil
        local list = from and own.enc == enc and from or listOf(homeOf(enc, time), zone)
        local s, old, fresh = list.sources[guid], nil, #list.items == 0
        if not s then
            if list.size >= Loot.SOURCES then return nil end
            old = from
            s = old and old.sources[guid]
            if s then
                local was, now = old.items, {}
                old.sources[guid], old.size = nil, old.size - 1
                for _, item in ipairs(was) do
                    if total(old, item) > 0 then now[#now + 1] = item end
                    if (s.mine[item] or s.heard[item]) and total(list, item) == 0 then list.items[#list.items + 1] = item end
                end
                old.items = now
            else
                s, old = { mine = {}, heard = {}, posted = {} }, nil
            end
            list.sources[guid], list.size = s, list.size + 1
        end
        owner[guid] = { enc = enc, time = time, list = list }
        return list, s, old, fresh
    end

    -- Merges counts into one side of a source: "mine", "heard", or "posted",
    -- heard too. True when a list shows something new.
    local function merge(enc, time, guid, side, items)
        local list, s, old, fresh = place(enc, time, guid)
        if not list then return false end
        local changed = old ~= nil
        local loot = side == "posted" and "heard" or side
        for _, it in ipairs(items) do
            if it.count > (s[loot][it.item] or 0) then
                local before = total(list, it.item)
                s[loot][it.item] = it.count
                if before == 0 then list.items[#list.items + 1] = it.item end
                if total(list, it.item) > before then changed = true end
            end
            if side == "posted" and it.count > (s.posted[it.item] or 0) then
                s.posted[it.item], changed = it.count, true
            end
        end
        if old then d.changed(old, false) end
        local behind = list.late and latest.list and #latest.list.items > 0
        if changed then d.changed(list, fresh and (side == "mine" or not pulled and not behind)) end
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
        for _, guid in ipairs(guids) do
            local enc, time = C.Encounter(guid)
            merge(enc, time, guid, "mine", found[guid])
        end
        return waiting
    end

    -- What was received and waited for its quality: added to the kill's list.
    function C.Settle()
        local kill = current
        if not kill or #kill.wait == 0 then return end
        local wait, list, fresh = kill.wait, nil, false
        kill.wait = {}
        for _, it in ipairs(wait) do
            local quality = plain(d.quality(it.link), "number")
            if not quality then
                kill.wait[#kill.wait + 1] = it
            elseif quality >= Loot.QUALITY then
                if not list then
                    list = listOf(kill.home)
                    fresh = #list.items == 0
                end
                if total(list, it.item) == 0 then list.items[#list.items + 1] = it.item end
                list.got[it.item] = math.min((list.got[it.item] or 0) + it.count, Loot.TOTAL)
            end
        end
        if list then d.changed(list, fresh) end
    end

    -- A line of the client's own about loot: what anyone received from the kill
    -- until the next pull, Loot.OPEN at most. Nothing says from which corpse.
    function C.Received(text)
        text = plain(text, "string")
        if not text or not current or d.now() - current.at > Loot.OPEN then return end
        local link, count = Loot.Received(text, d.markers)
        local item = link and d.itemKey(link)
        if not item then return end
        table.insert(current.wait, { item = item, link = link, count = count })
        C.Settle()
    end

    -- Messages of `kind` for `items`, as many as fit in each: { text, items }.
    local function pack(kind, guid, items)
        local out, held = {}, {}
        local claim = owner[guid].enc .. (owner[guid].time > 0 and "@" .. owner[guid].time or "")
        local function text(list)
            local fields = {}
            for i, it in ipairs(list) do fields[i] = it.item .. "*" .. it.count end
            return d.encode(kind, Loot.PROTOCOL, claim, guid, unpack(fields))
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

    -- What this client saw and no message said, and what it must say again to one
    -- who had a source elsewhere: { text, sent() }, sent() once it left.
    function C.Outgoing()
        local out = {}
        local function add(kind, guid, s, items)
            for _, m in ipairs(pack(kind, guid, items)) do
                out[#out + 1] = { text = m.text, sent = function()
                    for _, it in ipairs(m.items) do
                        if kind == "BL" then s.heard[it.item] = math.max(s.heard[it.item] or 0, it.count) end
                        if s.again then s.again[kind][it.item] = nil end
                    end
                end }
            end
        end
        for _, list in ipairs(lists) do
            for guid, s in pairs(list.sources) do
                local loot, posted = {}, {}
                for _, item in ipairs(list.items) do
                    local mine, heard = s.mine[item] or 0, s.heard[item] or 0
                    if mine > heard or s.again and s.again.BL[item] then
                        loot[#loot + 1] = { item = item, count = math.max(mine, heard) }
                    end
                    if s.again and s.again.BP[item] then posted[#posted + 1] = { item = item, count = s.posted[item] } end
                end
                add("BL", guid, s, loot)
                add("BP", guid, s, posted)
            end
        end
        return out
    end

    -- A message's items, or nil when one isn't what we write.
    local function parse(fields)
        local items = {}
        if #fields < 4 or #fields - 3 > Loot.ITEMS then return nil end
        for i = 4, #fields do
            local item, count = fields[i]:match("^(%d[%d:%-]*)%*(%d%d?)$")
            count = tonumber(count)
            if not item or #item > 40 or not (item:match("^%d+$") or item:match("^%d+:%-?%d+$"))
                or count < 1 then return nil end
            items[#items + 1] = { item = item, count = count }
        end
        return items
    end

    -- BL and BP, from a member of the group (LootLive checks who). When the sender
    -- has the source elsewhere, wrongly, Outgoing says it again, or the sender
    -- would never learn: "now" from who opened it, "later" from who only heard
    -- of it, unless another says it first.
    function C.Receive(kind, fields)
        if fields[1] ~= Loot.PROTOCOL then return end
        local claim, guid, items = tostring(fields[2]), fields[3], parse(fields)
        local enc, time = claim:match("^(%d+)@(%d+)$")
        enc, time = enc or claim:match("^%d+$"), time or "0"
        if not enc or #enc > 6 or #time > 10 or not items or not Loot.Source(guid) then return end
        enc = tonumber(enc)
        merge(enc, tonumber(time), guid, kind == "BP" and "posted" or "heard", items)
        local own = owner[guid]
        local list = own and own.list
        local s = list and list.sources[guid]
        if not s then return end
        if own.enc == enc then
            for _, it in ipairs(s.again and items or {}) do
                if it.count >= math.max(s.mine[it.item] or 0, s.heard[it.item] or 0) then s.again.BL[it.item] = nil end
                if kind == "BP" and it.count >= (s.posted[it.item] or 0) then s.again.BP[it.item] = nil end
            end
            return
        end
        s.again = { BL = {}, BP = {} }
        for _, side in ipairs({ s.mine, s.heard }) do
            for item in pairs(side) do s.again.BL[item] = true end
        end
        for item in pairs(s.posted) do s.again.BP[item] = true end
        return next(s.mine) and "now" or "later"
    end

    -- `items` ({ item }) of a list were posted, every copy known of each: kept by
    -- source, so it follows one that changes list. The messages that say so.
    function C.Post(list, items)
        local out = {}
        for guid, s in pairs(list.sources) do
            local all = {}
            for _, it in ipairs(items) do
                local n = math.max(s.mine[it.item] or 0, s.heard[it.item] or 0)
                if n > 0 then
                    s.posted[it.item] = n
                    all[#all + 1] = { item = it.item, count = n }
                end
            end
            for _, m in ipairs(pack("BP", guid, all)) do out[#out + 1] = m.text end
        end
        -- Copies no source has: the others read them in the chat.
        for _, it in ipairs(items) do list.said[it.item] = list.got[it.item] end
        d.changed(list, false)
        return out
    end
    -- A line of the group's chat, whoever wrote it, another addon included: each
    -- item it links is a copy the group was shown (« x2 » after it: two). Counted
    -- from the kill on, as a line can come before the loot's list (section 14.4).
    function C.Chat(text)
        text = plain(text, "string")
        local list = C.Newest()
        local chat = current and current.home.chat or list and list.chat
        if current then list = current.home.list end          -- not always the newest: a member can tell of another since
        if not text or not chat then return end
        local any = false
        for link, after in text:gmatch("(|Hitem:[^|]+|h).-|h|?r?()") do
            local item = d.itemKey(link)
            if item then
                local n = tonumber(text:match("^ x(%d+)", after)) or 1
                chat[item], any = math.min((chat[item] or 0) + n, Loot.TOTAL), true
            end
        end
        if any and list and list.chat == chat then d.changed(list, false) end
    end
    -- What isn't posted yet: { item, count (still to post) }.
    function C.Unposted(list)
        local out = {}
        for _, item in ipairs(list.items) do
            local n = total(list, item)
            local posted = 0
            for _, s in pairs(list.sources) do posted = posted + (s.posted[item] or 0) end
            local left = n - math.max(posted, list.chat[item] or 0, list.said[item] or 0)
            if left > 0 then out[#out + 1] = { item = item, count = left } end
        end
        return out
    end
    -- The newest list with something in it, or nil.
    function C.Newest()
        for i = #lists, 1, -1 do
            if #lists[i].items > 0 then return lists[i] end
        end
        return nil
    end
    function C.Name(enc) return names[enc] end

    return C
end

-- The chat's lines: `head`, then the links, split between two of them. `items`:
-- { item, count, link }. Each line: { text, items }.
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
