-- What a raid boss dropped, shown to the raid (#213, docs/RAID-HELPERS.md
-- section 14): whose loot a corpse is, the merge between several simulated
-- clients, what's posted; then on the client the events, the window, the
-- button, the group's messages, the demo. Off, nothing loads or listens.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")
LOOT_ITEM, LOOT_ITEM_SELF = "%s reçoit le butin : %s.", "Vous recevez le butin : %s"        -- the frFR client's, 71542

local PLUGIN, DIR = "ParsePartout_Raid", "Plugins/Raid/"
local SECRET = 77777
local function guid(npc, n, zone, kind)
    return (kind or "Creature") .. "-0-1-3001-" .. (zone or 7) .. "-" .. npc .. "-00000000" .. (n or "AA")
end
local function link(id, bonus)
    return "|cffa335ee|Hitem:" .. id .. (bonus and string.rep(":", 12) .. "1:" .. bonus or "::::::::20:257::::::") .. "|h[Objet " .. id .. "]|h|r"
end
local function row(id, from, quality, l) return { kind = 1, link = l or link(id), quality = quality or 4, from = from } end

-- ===================== The core =====================
local pure = { ok = true }
assert(loadfile("Wire.lua"))()
assert(loadfile("Bank.lua"))()
assert(loadfile(DIR .. "BossData.lua"))(PLUGIN, pure)
assert(loadfile(DIR .. "Loot.lua"))(PLUGIN, pure)
local Loot, Wire, Bank = pure.Loot, ParsePartout.Wire, ParsePartout.Bank

do
    local kind, zone, id = Loot.Source("Creature-0-3112-3001-42-249790-0000ABCDEF")
    eq(tostring(kind) .. " " .. tostring(zone) .. " " .. tostring(id), "Creature 42 249790", "a corpse's GUID")
    eq(Loot.Source(guid(5, "AA", 7, "GameObject")), "GameObject", "a chest's")
    for _, bad in ipairs({ "Player-1-00000001", "Item-0-1-3001-7-5-00", "Creature-0-1", "", 5 }) do
        eq(Loot.Source(bad), nil, "not a source: " .. tostring(bad))
    end
end

local clock = 1000
local function client()
    local c = { loot = {}, changes = {}, dungeon = {}, quality = {}, known = 4 }
    local function at(slot) return c.loot[slot] end
    c.core = Loot.New({
        bosses = pure.BossData, dungeonBoss = function(npc) return c.dungeon[npc] == true end,
        isSecret = function(v) return v == SECRET end, now = function() return clock end, time = function() return 5000 + clock + (c.skew or 0) end,
        itemKey = Bank.ItemKey, encode = Wire.Encode,
        quality = function(l) return c.quality[tonumber(l:match("item:(%d+)"))] or c.known end, markers = Loot.Markers(LOOT_ITEM, LOOT_ITEM_SELF),
        changed = function(list, fresh) c.changes[#c.changes + 1] = { list = list, fresh = fresh } end,
        loot = {
            count = function() return #c.loot end,
            type = function(s) return at(s).kind end,
            link = function(s) return at(s).link end,
            info = function(s) return 1, "x", 1, nil, at(s).quality end,
            sources = function(s) return unpack(at(s).from) end,
        },
    })
    return c
end
local function show(c, list)
    list = list or c.core.Newest()
    if not list then return "" end
    local t = {}
    for _, item in ipairs(list.items) do t[#t + 1] = item .. "x" .. c.core.Total(list, item) end
    table.sort(t)
    return list.enc .. "/" .. (list.zone or "?") .. " " .. table.concat(t, " ")
end
local function hand(from, ...)       -- from's messages, to each other client; how many
    local out = from.core.Outgoing()
    for _, m in ipairs(out) do
        check(#m.text <= 255, "a message fits: " .. #m.text)
        local kind, fields = Wire.Decode(m.text)
        for _, to in ipairs({ ... }) do to.core.Receive(kind, fields) end
        m.sent()
    end
    return #out
end
-- Two bosses with one encounter each, from the generated list.
local BOSS, ENC, ADD, BOSS2, ENC2
do
    local homes = {}
    for _, npcs in pairs(pure.BossData) do for npc, b in pairs(npcs) do if b then homes[npc] = (homes[npc] or 0) + 1 end end end
    local encs = {}
    for enc in pairs(pure.BossData) do encs[#encs + 1] = enc end
    table.sort(encs)
    for _, enc in ipairs(encs) do
        local boss, add
        for npc, b in pairs(pure.BossData[enc]) do
            if b and homes[npc] == 1 then boss = boss or npc elseif not b then add = add or npc end
        end
        if boss and add and not ENC then BOSS, ENC, ADD = boss, enc, add
        elseif boss and not ENC2 and ENC then BOSS2, ENC2 = boss, enc end
    end
end
check(ENC and ENC2, "the list has two such bosses")

do  -- whose loot
    local c = client()
    eq((c.core.Encounter(guid(BOSS))), ENC, "a boss's corpse, its kill missed: its encounter's")
    eq(c.core.Encounter(guid(ADD)), nil, "  an add's: nobody's")
    eq(c.core.Encounter(guid(5, "AA", 7, "GameObject")), nil, "  a chest: nobody's")
    eq(c.core.Encounter(guid(999)), nil, "  ordinary trash: nobody's")
    c.core.Kill(ENC, "B", 0)
    eq(c.core.Encounter(guid(ADD)), nil, "a wipe: no kill")
    c.core.Kill(ENC, "B", 1)
    eq(c.core.Encounter(guid(ADD)), ENC, "after the kill: an add's")
    eq(c.core.Encounter(guid(5, "AA", 7, "GameObject")), ENC, "  a chest")
    eq(c.core.Encounter(guid(999)), nil, "  never ordinary trash")
    eq(c.core.Encounter(guid(BOSS2)), ENC2, "  another boss's stays its own")
    clock = clock + Loot.OPEN
    eq(c.core.Encounter(guid(ADD)), ENC, "5 min later: still")
    clock = clock + 1
    eq(c.core.Encounter(guid(ADD)), nil, "  past them: no more")
    c.core.Kill(ENC, "B", 1)
    c.core.Pull()
    eq(c.core.Encounter(guid(ADD)), nil, "the next pull: no more")
    c.core.Kill(SECRET, "B", 1); c.core.Kill(ENC, "B", SECRET)
    eq(c.core.Encounter(guid(ADD)), nil, "a secret encounter or result: no kill")
end
do  -- the council, in two encounters
    local c = client()
    eq(c.core.Encounter(guid(250082)), nil, "a boss of two encounters, no kill seen: nobody's")
    c.core.Kill(3347, "Conseil", 1); c.core.Pull()
    eq(c.core.Encounter(guid(250082)), 3347, "  the one seen killed")
    c.core.Kill(3337, "Bandalar", 1); c.core.Pull()
    eq(c.core.Encounter(guid(250082)), nil, "  both seen: nobody's")
end
do  -- the read
    local c = client()
    c.core.Kill(ENC, "B", 1)
    c.loot = { row(100, { guid(BOSS), 1 }), row(101, { guid(BOSS), 1 }, 2), { kind = 3, link = link(9), quality = 4, from = { guid(BOSS), 1 } },
        row(100, { guid(BOSS), 1 }), row(102, { guid(BOSS), 1, guid(999), 1 }, 3), row(103, { guid(999), 1 }) }
    eq(c.core.Read(), false, "read whole")
    eq(show(c), ENC .. "/7 100x2 102x1", "two copies count two; no green, currency or trash's; a shared row gives each source its own")
    check(c.changes[1].fresh and #c.changes == 1, "  one change, a list begun")
    c.core.Read()
    eq(#c.changes, 1, "  the same corpse again: nothing new")
    c.loot = { row(100, { guid(BOSS), 1 }) }
    c.core.Read()
    eq(show(c), ENC .. "/7 100x2 102x1", "  half taken: nothing lost")
    c.loot = { row(100, { guid(ADD, "BB"), 1 }), row(104, { guid(ADD, "BB"), 1 }, 4, link(104, 12745)) }
    c.core.Read()
    eq(show(c), ENC .. "/7 100x3 102x1 104:12745x1", "another corpse of the kill adds up, a suffix kept")
    check(not c.changes[2].fresh, "  the same list")
    c.loot = { { kind = 1, quality = 4, from = { guid(BOSS), 1 } }, row(105, { guid(BOSS), 1 }) }
    eq(c.core.Read(), true, "a link not there yet: to read again")
    check(show(c):find("105x1", 1, true), "  the rest is in")
    c.loot = { row(106, { guid(BOSS), 1 }, SECRET), row(107, { SECRET, 1 }), { kind = SECRET } }
    eq(c.core.Read(), true, "a secret quality: to read again")
    check(not show(c):find("10[67]"), "  a secret source: not read")
    c.core.Pull()
    c.loot = { row(108, { guid(ADD, "BB"), 1 }) }
    c.core.Read()
    check(show(c):find("108x1", 1, true), "a corpse already listed stays its kill's after a pull")
    c.core.Clear()
    eq(c.core.Newest(), nil, "cleared: nothing")
    eq(c.core.Encounter(guid(ADD, "BB")), nil, "  not whose a corpse was either")
end
do  -- several clients
    local a, b, z = client(), client(), client()
    for _, c in ipairs({ a, b, z }) do c.core.Kill(ENC, "B", 1) end
    a.loot = { row(100, { guid(BOSS), 1 }), row(101, { guid(BOSS), 1 }) }
    b.loot = { row(101, { guid(BOSS), 1 }) }
    a.core.Read(); b.core.Read()
    eq(hand(a, b, z), 1, "the opener tells the others, once")
    eq(hand(a, b, z), 0, "  and no more")
    eq(hand(b, a, z), 0, "  a second one who saw no more: nothing to say")
    eq(show(z), ENC .. "/7 100x1 101x1", "a client that opened nothing has the list")
    eq(show(b), show(a), "  the same everywhere")
    b.loot = { row(101, { guid(BOSS), 1 }), row(101, { guid(BOSS), 1 }) }
    b.core.Read()
    eq(hand(b, a, z), 1, "one who sees a second copy says so")
    eq(show(z), ENC .. "/7 100x1 101x2", "  the larger count, not the sum")
    -- another copy of the instance
    a.loot = { row(100, { guid(BOSS, "AA", 8), 1 }) }
    a.core.Read(); hand(a, z)
    eq(show(z), ENC .. "/8 100x1", "another instance's kill: another list")
end
do  -- a long list, in any order, a part lost
    local a, b = client(), client()
    a.core.Kill(ENC, "B", 1)
    for i = 1, 30 do a.loot[i] = row(200000 + i, { guid(BOSS), 1 }, 4, link(200000 + i, 12345)) end
    a.core.Read()
    local out = a.core.Outgoing()
    check(#out > 1, "a long list: several messages, " .. #out)
    for i = #out, 1, -1 do
        check(#out[i].text <= 255, "  each fits")
        local k, f = Wire.Decode(out[i].text)
        if i ~= 1 then b.core.Receive(k, f) end
    end
    local held = #b.core.Newest().items
    check(held > 0 and held < 30, "  one lost: a shorter list, " .. held)
    eq(#a.core.Outgoing(), #out, "  nothing sent yet: all still to say")
    b.core.Receive(Wire.Decode(out[1].text))
    eq(#b.core.Newest().items, 30, "  it comes: all of it")
end
do  -- a pull
    local a, z = client(), client()
    a.core.Kill(ENC, "B", 1); z.core.Kill(ENC, "B", 1)
    a.loot = { row(100, { guid(BOSS), 1 }) }
    a.core.Read()
    local out = a.core.Outgoing()
    a.core.Pull()
    eq(#a.core.Outgoing(), 0, "a pull: what wasn't sent never is")
    z.core.Pull()
    z.core.Receive(Wire.Decode(out[1].text))
    eq(show(z), ENC .. "/7 100x1", "heard after a pull: listed")
    eq(z.changes[1].fresh, false, "  but no reason to open")
    z.core.Kill(ENC2, "C", 1)
    z.core.Receive(Wire.Decode(Wire.Encode("BL", "1", ENC2, guid(BOSS2), "100*1")))
    eq(z.changes[2].fresh, true, "  the next kill's is")
    z.core.Pull()
    z.loot = { row(100, { guid(BOSS, "AA", 9), 1 }) }
    z.core.Read()
    eq(z.changes[3].fresh, true, "  what the player opens is, a pull or not")
    z.core.Receive(Wire.Decode(Wire.Encode("BL", "1", ENC2 .. "@9000", guid(BOSS, "AA", 9), "101*1")))
    eq(show(z, z.changes[3].list), ENC .. "/9 100x1 101x1", "a corpse is one encounter's, whatever a message says")
end
do  -- one chest, two kills: the same list everywhere, in any order
    local CHEST = guid(5, "AA", 7, "GameObject")
    local function left(c, list)
        local t = {}
        for _, it in ipairs(c.core.Unposted(list or c.core.Newest())) do t[#t + 1] = it.item .. "x" .. it.count end
        return table.concat(t, " ")
    end
    for _, k in ipairs({ { ENC, ENC2 }, { ENC2, ENC } }) do     -- whichever encounter has the lower id
        for _, early in ipairs({ true, false }) do
            local a, b, z = client(), client(), client()
            for _, c in ipairs({ a, b, z }) do c.core.Kill(k[1], "A", 1) end
            a.loot = { row(100, { CHEST, 1 }), row(101, { CHEST, 1 }) }
            a.core.Read()
            local first = a.core.Outgoing()
            clock = clock + 60
            for _, c in ipairs({ a, b, z }) do c.core.Pull(); c.core.Kill(k[2], "B", 1) end
            b.loot = a.loot
            b.core.Read()
            eq(show(b), k[2] .. "/7 100x1 101x1", "opened after the next kill: that one's, as far as it knows")
            local wrong = b.core.Outgoing()
            if early then b.core.Receive(Wire.Decode(first[1].text)) end
            eq(#a.core.Outgoing(), 0, "  the first opener: nothing to say")
            eq(a.core.Receive(Wire.Decode(wrong[1].text)), "now", "  it hears the wrong boss: it says so again")
            eq(z.core.Receive(Wire.Decode(wrong[1].text)), nil, "  who opened nothing doesn't")
            eq(show(z), k[2] .. "/7 100x1 101x1", "    and believes it, for now")
            n = #b.changes
            eq(hand(a, b, z), 1, "  one message")
            eq(#a.core.Outgoing(), 0, "    no more")
            for i, c in ipairs({ a, b, z }) do
                eq(show(c), k[1] .. "/7 100x1 101x1", "  the first kill's, for client " .. i)
                eq(c.core.Encounter(CHEST), k[1], "    from now on")
            end
            if not early then
                eq(#b.changes[n + 1].list.items, 0, "  the wrong list is empty")
                eq(b.changes[n + 2].fresh, true, "  and the right one opens")
            end
            eq(hand(b, a, z), 0, "  the second opener has nothing to add")
            for _, t in ipairs(b.core.Post(b.core.Newest(), b.core.Unposted(b.core.Newest()))) do
                a.core.Receive(Wire.Decode(t)); z.core.Receive(Wire.Decode(t))
            end
            for _, c in ipairs({ a, b, z }) do eq(left(c), "", "  posted by one, posted for all") end
        end
    end
    -- posted under the wrong boss, before it knows
    local a, b = client(), client()
    for _, c in ipairs({ a, b }) do c.core.Kill(ENC, "A", 1) end
    a.loot = { row(100, { CHEST, 1 }) }
    a.core.Read(); a.core.Pull()
    clock = clock + 60
    b.core.Kill(ENC2, "B", 1)
    b.loot = { row(100, { CHEST, 1 }), row(100, { guid(BOSS2), 1 }), row(102, { guid(BOSS2), 1 }) }
    b.core.Read()
    local wrong = b.core.Newest()
    for _, t in ipairs(b.core.Post(wrong, { { item = "100" } })) do a.core.Receive(Wire.Decode(t)) end
    eq(hand(a, b), 2, "posted under the wrong boss: the loot and the post said again")
    eq(left(a), "", "  posted, for who had it right")
    eq(show(b, wrong), ENC2 .. "/7 100x1 102x1", "the other corpse stays where it was")
    eq(left(b, wrong), "102x1", "  its own copy posted, the rest to post")
    eq(left(b, b.changes[#b.changes].list), "", "  the chest's too, in its new list")
    a.core.Receive(Wire.Decode(Wire.Encode("BL", "1", ENC2 .. "@9999999", CHEST, "100*1")))
    a.core.Pull()
    eq(#a.core.Outgoing(), 0, "a pull: nothing said again")
    -- the first opener gone: who heard of it from them tells the newcomer
    local gone, c, e, new = client(), client(), client(), client()
    for _, k in ipairs({ gone, c, e }) do k.core.Kill(ENC, "A", 1) end
    gone.loot = { row(100, { CHEST, 1 }), row(101, { CHEST, 1 }) }
    gone.core.Read(); hand(gone, c, e)
    for _, t in ipairs(gone.core.Post(gone.core.Newest(), { { item = "101" } })) do
        c.core.Receive(Wire.Decode(t)); e.core.Receive(Wire.Decode(t))
    end
    clock = clock + 60
    for _, k in ipairs({ c, e, new }) do k.core.Pull(); k.core.Kill(ENC2, "B", 1) end
    new.loot = { row(100, { CHEST, 1 }) }
    new.core.Read()
    local claim = new.core.Outgoing()[1].text
    eq(c.core.Receive(Wire.Decode(claim)), "later", "the opener gone: one who heard of it will say so")
    eq(e.core.Receive(Wire.Decode(claim)), "later", "  and another")
    local texts = c.core.Outgoing()
    eq(#texts, 2, "  the loot and what was posted")
    eq(#e.core.Outgoing(), 2, "  the other as well,")
    for _, m in ipairs(texts) do
        new.core.Receive(Wire.Decode(m.text)); e.core.Receive(Wire.Decode(m.text))
        m.sent()
    end
    eq(#e.core.Outgoing(), 0, "    till it hears it said")
    eq(#c.core.Outgoing(), 0, "  said once")
    eq(show(new), show(c), "  the newcomer has the same list")
    eq(show(new), ENC .. "/7 100x1 101x1", "    the first kill's")
    eq(left(new), "100x1", "    and what's posted")
    c.core.Receive(Wire.Decode(claim))
    c.core.Receive("BL", { "1", ENC .. "@1", CHEST, "100*1" })
    eq(#c.core.Outgoing(), 2, "a part said by another: the rest still to say")
    c.core.Receive("BL", { "1", ENC .. "@1", CHEST, "101*1" })
    eq(#c.core.Outgoing(), 1, "  the loot said: the post still to say")
    c.core.Receive(Wire.Decode(claim))
    c.core.Receive("BL", { "1", ENC .. "@1", CHEST, "100*1" })
    c.core.Receive("BP", { "1", ENC .. "@1", CHEST, "101*1" })
    eq(#c.core.Outgoing(), 0, "  a post says the loot too")
    -- a kill seen a second apart is the same claim
    a, b = client(), client()
    b.skew = 1
    for _, c in ipairs({ a, b }) do
        c.core.Kill(ENC, "A", 1)
        c.loot = { row(100, { CHEST, 1 }) }
        c.core.Read()
    end
    eq(a.core.Receive(Wire.Decode(b.core.Outgoing()[1].text)), nil, "the same kill, a second later: nothing to say again")
    -- the same time, two bosses: the lowest encounter, in both orders
    local low, high = math.min(ENC, ENC2), math.max(ENC, ENC2)
    local one, two = Wire.Encode("BL", "1", low .. "@7", CHEST, "100*1"), Wire.Encode("BL", "1", high .. "@7", CHEST, "100*1")
    a, b = client(), client()
    a.core.Receive(Wire.Decode(one)); a.core.Receive(Wire.Decode(two))
    b.core.Receive(Wire.Decode(two)); b.core.Receive(Wire.Decode(one))
    eq((a.core.Encounter(CHEST)), low, "two claims of one time: the lowest encounter")
    eq((b.core.Encounter(CHEST)), low, "  in the other order too")
    eq(a.core.Receive(Wire.Decode(two)), "later", "  who only heard of it says it too, later")
    -- moved to a list that has that item already
    a = client()
    a.core.Receive("BL", { "1", tostring(ENC), guid(BOSS), "100*1" })
    a.core.Receive("BL", { "1", ENC2 .. "@7", CHEST, "100*1", "101*1" })
    a.core.Receive("BL", { "1", ENC .. "@6", CHEST, "100*1" })
    eq(show(a), ENC .. "/7 100x2 101x1", "moved beside its twin: one row, two copies")
    -- a chest another client can't move into a full list
    a = client()
    a.core.Kill(ENC2, "B", 1)
    a.loot = { row(100, { CHEST, 1 }) }
    a.core.Read()
    for i = 1, Loot.SOURCES do a.core.Receive("BL", { "1", tostring(ENC), guid(BOSS, string.format("%02X", i)), "5*1" }) end
    a.core.Receive("BL", { "1", tostring(ENC), CHEST, "100*1" })
    eq(a.core.Encounter(CHEST), ENC2, "a full list: the chest stays where it is")
end
do  -- not what we write
    local c = client()
    local G = guid(BOSS)
    for _, f in ipairs({ { "2", ENC, G, "5*1" }, { "1", "x", G, "5*1" }, { "1", ENC, "Player-1-01", "5*1" }, { "1", ENC, G },
        { "1", ENC, G, "5*0" }, { "1", ENC, G, "5*100" }, { "1", ENC, G, "5" }, { "1", ENC, G, "a*1" }, { "1", ENC, G, "5:*1" },
        { "1", ENC, G, "5*1", "5:1:2*1" }, { "1", ENC, G, "5*-1" }, { "1", ENC .. "@", G, "5*1" }, { "1", ENC .. "@x", G, "5*1" },
        { "1", ENC .. "@12345678901", G, "5*1" }, { "1", "1234567", G, "5*1" }, {}, { "1" }, { "1", ENC } }) do
        for i = 1, #f do f[i] = tostring(f[i]) end
        c.core.Receive("BL", f)
    end
    c.core.Receive("BP", { "1", tostring(ENC), "x", "5*1" })
    eq(#c.changes, 0, "a message we don't write changes nothing")
    eq(c.core.Newest(), nil, "  no list")
    for i = 1, 45 do c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS, "AA", i), "5*1" }) end
    eq(show(c), ENC .. "/45 5x1", "many lists: the newest")
    c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS, "BB", 1), "6*1" })
    eq(show(c), ENC .. "/1 6x1", "  the oldest forgotten")
    c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS, "AA", 45), "7*1" })
    for i = 100, 130 do c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS, "AA", i), "5*0" }) end
    check(c.core.Newest() ~= nil, "  a count of 0 is refused: it pushes no list out")
    c = client()
    for i = 1, 45 do c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS, string.format("%02X", i), 45), "5*1" }) end
    eq(show(c), ENC .. "/45 5x" .. Loot.SOURCES, "  its sources bounded")
end
do  -- posted
    local a, b = client(), client()
    a.core.Kill(ENC, "B", 1)
    local function list(c) return c.core.Newest() end
    local function left(c)
        local t = {}
        for _, it in ipairs(c.core.Unposted(list(c))) do t[#t + 1] = it.item .. "x" .. it.count end
        return table.concat(t, " ")
    end
    a.loot = { row(100, { guid(BOSS), 1 }) }
    a.core.Read(); hand(a, b)
    b.loot = { row(100, { guid(ADD, "BB"), 1 }), row(101, { guid(ADD, "BB"), 1 }) }
    b.core.Kill(ENC, "B", 1)
    b.core.Read()
    local function post(c, ...)
        local texts = c.core.Post(list(c), c.core.Unposted(list(c)))
        for _, t in ipairs(texts) do for _, to in ipairs({ ... }) do to.core.Receive(Wire.Decode(t)) end end
    end
    post(a, b)
    eq(left(a), "", "posted: nothing left")
    eq(left(b), "100x1 101x1", "  who knew more still has it to post")
    post(b, a)
    eq(left(a), "", "the second copy posted, said before the loot itself: nothing left")
    eq(show(a), ENC .. "/7 100x2 101x1", "  what's posted was found")
    hand(b, a)
    eq(left(a), "", "  the loot itself: nothing more")
    eq(show(a), ENC .. "/7 100x2 101x1", "  though it has both")
end
do  -- links another addon, or anyone, wrote in the group's chat
    local c = client()
    local function left()
        local t = {}
        for _, it in ipairs(c.core.Unposted(c.core.Newest())) do t[#t + 1] = it.item .. "x" .. it.count end
        return table.concat(t, " ")
    end
    c.core.Chat(link(100))
    c.core.Kill(ENC, "B", 1)
    c.core.Chat(SECRET); c.core.Chat("rien ici"); c.core.Chat("|Hspell:5|h[Sort]|h")
    c.core.Chat("{rt3} Gargul : " .. link(100))
    c.core.Chat(link(102, 7))
    eq(#c.changes, 0, "a link before the list: remembered, nothing drawn")
    c.loot = { row(100, { guid(BOSS), 1 }), row(100, { guid(ADD), 1 }), row(101, { guid(BOSS), 1 }), row(102, { guid(BOSS), 1 }),
        row(102, { guid(BOSS), 1 }, 4, link(102, 7)) }
    c.core.Read()
    eq(left(), "100x1 101x1 102x1", "  then posted: one copy, its suffix alone; not what was said before the kill")
    local n = #c.changes
    c.core.Chat("bravo")
    eq(#c.changes, n, "  a line with no link: nothing drawn")
    c.core.Chat("Reste " .. link(101) .. " " .. link(100) .. " et " .. link(102))
    eq(left(), "", "three links in a line: all posted")
    eq(#c.changes, n + 1, "  drawn once")
    eq(c.changes[#c.changes].fresh, false, "  and it opens nothing")
    c.loot = { row(103, { guid(BOSS, "CC"), 1 }), row(103, { guid(BOSS, "CD"), 1 }) }
    c.core.Read()
    c.core.Chat("Butin (B) : " .. link(103) .. " x2")
    eq(left(), "", "« x2 » after a link: two copies")
    c.core.Post(c.core.Newest(), { { item = "103" } })
    c.loot = { row(103, { guid(BOSS, "CE"), 1 }) }
    c.core.Read()
    eq(left(), "103x1", "the same post, read in chat and told by the addon: counted once")
    c.core.Kill(ENC2, "C", 1)
    c.loot = { row(103, { guid(BOSS2), 1 }) }
    c.core.Read()
    eq(left(), "103x1", "the next kill: its links start over")
    c.core.Kill(ENC, "B", 1)
    n = #c.changes
    c.core.Chat(link(103))
    eq(left(), "103x1", "  a new kill's links aren't the list before's")
    eq(#c.changes, n, "    nor redraw it")
    c.loot = { row(103, { guid(BOSS2, "AB", 9), 1 }) }
    c.core.Read()
    eq(left(), "103x1", "  nor another boss's, its corpse opened late")

    c = client()                         -- a /reload after the kill: no kill seen
    c.core.Chat(link(100))
    c.loot = { row(100, { guid(BOSS), 1 }) }
    c.core.Read()
    eq(left(), "100x1", "no kill seen, no list: a link says nothing")
    c.core.Chat(link(100))
    eq(left(), "", "  with a list: the newest one's")
end
do  -- what someone received, in the client's own words (#324)
    local en = Loot.Markers("%s receives loot: %s.", "You receive loot: %s")
    local function got(text, m)
        local l, n = Loot.Received(text, m or en)
        return l and Bank.ItemKey(l) .. "x" .. n or ""
    end
    eq(got("Bastien Roy receives loot: " .. link(100) .. "."), "100x1", "someone's loot")
    eq(got("Bastien Roy receives loot: " .. link(100) .. "x3."), "100x3", "  three")
    eq(got("You receive loot: " .. link(100, 7) .. "x2"), "100:7x2", "one's own, its suffix kept")
    eq(got("Bastien Roy receives loot: |TIcon:13|t|cnIQ4:|Hitem:100::::::::20:257::::::|h[A]|h|r"), "100x1", "  an icon before it, a named colour")
    eq(got("Bastien Roy receives item: " .. link(100) .. "."), "", "an item given: not loot")
    eq(got("You create: " .. link(100) .. "."), "", "  nor one made")
    eq(got(link(100) .. " receives loot: rien"), "", "  nor a link before the words")
    local fr = Loot.Markers(LOOT_ITEM, LOOT_ITEM_SELF)
    eq(got("Bastien Roy reçoit le butin : " .. link(100) .. ".", fr) .. got("Vous recevez le butin : " .. link(101) .. " x2", fr),
        "100x1101x2", "in French")
    eq(got("Bastien Roy reçoit l’objet : " .. link(100) .. ".", fr), "", "  an item given")
    eq(#Loot.Markers(nil, "%s"), 0, "formats that say nothing: no marker, not one that is everywhere")

    local function took(c, id, n) c.core.Received("Bastien Roy reçoit le butin : " .. link(id) .. (n and "x" .. n or "") .. ".") end
    local function left(c)
        local t = {}
        for _, it in ipairs(c.core.Unposted(c.core.Newest())) do t[#t + 1] = it.item .. "x" .. it.count end
        return table.concat(t, " ")
    end
    local c = client()
    took(c, 100)
    eq(show(c), "", "before a kill: nothing")
    c.core.Kill(ENC, "B", 1)
    c.core.Received(SECRET)
    c.quality[102] = 2
    took(c, 102)
    eq(#c.changes, 0, "a common item, a secret text: nothing")
    took(c, 100)
    eq(show(c), ENC .. "/? 100x1", "taken before anyone looked: listed")
    eq(#c.changes, 1, "  drawn once")
    eq(c.changes[1].fresh, true, "  and it opens the window")
    eq(#c.core.Outgoing(), 0, "  nothing to say of a corpse nobody saw")
    c.loot = { row(100, { guid(BOSS), 1 }), row(101, { guid(BOSS), 1 }) }
    c.core.Read()
    eq(show(c), ENC .. "/7 100x1 101x1", "then the corpse: one list, the item once")
    eq(c.changes[#c.changes].fresh, false, "  which opens nothing more")
    took(c, 101)
    eq(show(c), ENC .. "/7 100x1 101x1", "seen, then received: once")
    took(c, 101)
    eq(show(c), ENC .. "/7 100x1 101x2", "  received twice: two copies")
    eq(left(c), "100x1 101x2", "  to post, both")
    c.core.Post(c.core.Newest(), { { item = "101" } })
    eq(left(c), "100x1", "  posted, those no corpse showed too")
    took(c, 101)
    eq(left(c), "100x1 101x1", "    a third: that one alone")
    c.core.Chat(link(100))
    eq(left(c), "101x1", "  linked by another addon: posted")

    c.known = nil                        -- the client hasn't the item yet
    took(c, 104)
    check(not show(c):find("104", 1, true), "its quality unknown: waits")
    c.quality[104] = 3
    c.core.Settle()
    check(show(c):find("104x1", 1, true), "  known: listed")
    c.core.Settle()
    check(show(c):find("104x1", 1, true), "  once")
    took(c, 105)
    c.core.Pull()
    c.known = 4
    c.core.Settle()
    took(c, 106)
    check(not show(c):find("105", 1, true) and not show(c):find("106", 1, true), "the next pull: over")
    c.core.Kill(ENC2, "C", 1)
    took(c, 107)
    eq(show(c), ENC2 .. "/? 107x1", "the next kill: its own list")
    clock = clock + Loot.OPEN + 1
    took(c, 108)
    eq(show(c), ENC2 .. "/? 107x1", "too long after: not its loot")
    clock = clock - Loot.OPEN - 1

    c.core.Kill(ENC2, "C", 1)
    took(c, 109)
    eq(show(c), ENC2 .. "/? 109x1", "the same boss again, its first corpse never seen: a new list")
    c.core.Receive("BL", { "1", tostring(ENC2), guid(BOSS2, "AA", 8), "110*1" })
    eq(show(c), ENC2 .. "/8 109x1 110x1", "  which its corpse joins")

    -- the same boss twice in the same instance, the first kill's corpse known
    c = client()
    c.core.Kill(ENC, "B", 1)
    c.loot = { row(100, { guid(BOSS), 1 }) }
    c.core.Read()
    local first = c.core.Newest()
    c.core.Pull()
    c.core.Kill(ENC, "B", 1)
    took(c, 101)
    c.loot = { row(102, { guid(BOSS, "BC"), 1 }) }
    c.core.Read()
    eq(show(c), ENC .. "/7 101x1 102x1", "killed again: what was received and its corpse, one list")
    eq(show(c, first), ENC .. "/7 100x1", "  the first kill's as it was")
    c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS), "100*2" })
    eq(show(c, first), ENC .. "/7 100x2", "  its corpse still its own")
    eq(show(c), ENC .. "/7 101x1 102x1", "    not the second's")
    c.core.Kill(ENC, "B", 1)
    c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS, "BD"), "103*1" })
    took(c, 104)
    eq(show(c), ENC .. "/7 103x1 104x1", "a third time, the corpse first: one list too")
    local third = c.core.Newest()
    took(c, 104)
    c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS, "BE", 9), "104*1" })
    eq(show(c), ENC .. "/9 104x1", "  another instance's copy: its own list, without what was received here")
    took(c, 105)
    eq(show(c, third), ENC .. "/7 103x1 104x2 105x1", "    where what comes next still goes")

    c = client()
    c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS), "100*1" })
    c.core.Kill(ENC, "B", 1)
    c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS, "BF"), "101*1" })
    took(c, 102)
    eq(show(c), ENC .. "/7 100x1 101x1 102x1", "a corpse told before this client saw the kill: still one list")

    -- told by a member before this client saw the kill: every order, the first kill and the next
    for _, order in ipairs({ "BKG", "BKGB", "KGB", "KBG", "BKNG", "BKGN" }) do
        c = client()
        local before
        for round = 1, 2 do
            c.core.Pull(ENC)
            local src = guid(BOSS, "A" .. round)
            for step in order:gmatch(".") do
                if step == "K" then c.core.Kill(ENC, "B", 1)
                elseif step == "G" then took(c, 101)
                else c.core.Receive("BL", { "1", tostring(ENC), step == "B" and src or guid(ADD, "B" .. round), (step == "B" and 100 or 102) .. "*1" }) end
            end
            eq(show(c), ENC .. "/7 100x1 101x1" .. (order:find("N") and " 102x1" or ""), order .. ", kill " .. round .. ": one list, whole")
            if round == 1 then before = c.core.Newest() end
        end
        check(before ~= c.core.Newest(), "  a list a kill")
        c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS, "A1"), "100*2" })
        check(show(c, before):find("100x2", 1, true) and show(c):find("100x1", 1, true), "  an old corpse told again: its own list")
    end
    c = client()
    c.core.Pull(ENC)
    c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS), "100*1" })
    eq(c.changes[#c.changes].fresh, false, "told in the fight: opens nothing")
    c.core.Chat(link(100))
    c.core.Kill(ENC, "B", 1)
    eq(c.changes[#c.changes].fresh, true, "  the kill does")
    eq(left(c), "", "  what was linked meanwhile stays posted")
    c.core.Pull(ENC2)
    c.core.Receive("BL", { "1", tostring(ENC), guid(ADD), "101*1" })
    eq(show(c), ENC .. "/7 100x1 101x1", "another boss pulled: a corpse opened late joins its kill")

    -- another boss's old corpse, first heard of between the early report and the kill
    c = client()
    c.core.Pull(ENC)
    c.core.Receive("BL", { "1", tostring(ENC), guid(BOSS), "100*1" })
    local early = c.core.Newest()
    c.core.Receive("BL", { "1", tostring(ENC2), guid(BOSS2), "101*1" })
    c.core.Kill(ENC, "B", 1)
    local n = #c.changes
    c.core.Chat(link(100))
    eq(#c.core.Unposted(early), 0, "a link after the kill: the kill's list, though not the newest")
    check(#c.changes == n + 1 and c.changes[n + 1].list == early, "  the one drawn again")

    -- two bosses in another instance, their first corpses in this one
    c = client()
    for _, b in ipairs({ { ENC, BOSS }, { ENC2, BOSS2 } }) do
        c.core.Receive("BL", { "1", tostring(b[1]), guid(b[2]), "100*1" })
        c.core.Receive("BL", { "1", tostring(b[1]), guid(b[2], "B1", 9), "101*1" })
        c.core.Receive("BL", { "1", tostring(b[1]), guid(b[2], "B2", 9), "102*1" })
        eq(show(c), b[1] .. "/9 101x1 102x1", "another instance's corpses: together, by boss")
    end

    -- a list pushed out while its kill still takes loot
    c = client()
    c.core.Kill(ENC, "B", 1)
    took(c, 100)
    c.core.Chat(link(101))
    for i = 1, Loot.LISTS do c.core.Receive("BL", { "1", tostring(200000 + i), guid(BOSS2, "D" .. string.format("%02X", i)), "5*1" }) end
    took(c, 101)
    eq(show(c), ENC .. "/? 101x1", "its list forgotten: a new one")
    eq(left(c), "101x1", "  with nothing of the old one's")

    -- a chest's message late by a pull, or by a kill: dated, it goes to the kill it says
    for _, known in ipairs({ true, false }) do
        c = client()
        c.core.Kill(ENC, "B", 1)
        local a = 5000 + clock
        if known then took(c, 100) end
        c.core.Pull(ENC)
        c.core.Pull(ENC)                 -- a wipe between
        c.core.Receive("BP", { "1", ENC .. "@" .. a + 2, guid(5, "C3", 7, "GameObject"), "105*1" })
        local old = c.core.Newest()
        eq(show(c, old), ENC .. "/7 " .. (known and "100x1 " or "") .. "105x1", "dated from the last kill: its list" .. (known and "" or ", begun by it"))
        clock = clock + 300
        c.core.Kill(ENC, "B", 1)
        took(c, 105)
        eq(show(c), ENC .. "/? 105x1", "  the next kill's own")
        eq(left(c), "105x1", "  not posted by the old one")
        c.core.Receive("BL", { "1", ENC .. "@" .. a, guid(6, "C4", 7, "GameObject"), "106*1" })
        check(show(c, old):find("106x1", 1, true), "  late by a whole kill: still the old one's")
        c.core.Receive("BL", { "1", ENC .. "@" .. 5001 + clock, guid(6, "C5", 7, "GameObject"), "107*1" })
        eq(show(c, c.core.Newest()), ENC .. "/7 105x1 107x1", "  dated from this one: this one's")
        clock = clock - 300
    end

    -- the first word of an earlier kill, once the next one's loot is listed: the same boss, or another
    for _, enc in ipairs({ ENC, ENC2 }) do
        c = client()
        c.core.Kill(enc, "A", 1)
        local a = 5000 + clock
        c.core.Pull(ENC)
        clock = clock + 300
        c.core.Kill(ENC, "B", 1)
        took(c, 105)
        local said = #c.changes
        c.core.Receive("BP", { "1", enc .. "@" .. a, guid(5, "C6", 7, "GameObject"), "105*1" })
        eq(#c.changes, said + 1, "an earlier kill's first word, late: listed")
        check(not c.changes[said + 1].fresh, "  opens nothing")
        eq(show(c) .. " " .. left(c), ENC .. "/? 105x1 105x1", "  the last kill's still the newest, its loot not posted")
        clock = clock - 300
    end

    c = client()                         -- never a corpse
    for i = 1, Loot.LISTS + 2 do c.core.Kill(ENC, "B", 1); took(c, 100 + i) end
    eq(#c.core.Outgoing(), 0, "one boss killed over and over, no corpse seen: nothing to say, no error")
    eq(show(c), ENC .. "/? " .. (102 + Loot.LISTS) .. "x1", "  the last kill's own list")

    c = client()
    for i = 1, Loot.LISTS + 2 do c.core.Kill(100000 + i, "X", 1); took(c, 100) end
    c.core.Receive("BL", { "1", tostring(100000 + Loot.LISTS + 2), guid(BOSS), "101*1" })
    eq(show(c), (100000 + Loot.LISTS + 2) .. "/7 100x1 101x1", "many kills: the last one's corpse joins its list")
end
do  -- the chat's lines
    local items = {}
    for i = 1, 6 do items[i] = { item = tostring(i), count = i == 2 and 3 or 1, link = link(200000 + i) } end
    local lines = Loot.Lines("Butin (X) : ", items, 255)
    check(#lines > 1, "several lines")
    local all, n = "", 0
    for _, l in ipairs(lines) do
        check(#l.text <= 255 and l.text:sub(1, 12) == "Butin (X) : ", "  each fits, with its head")
        all, n = all .. l.text, n + #l.items
    end
    eq(n, 6, "  every item")
    for i = 1, 6 do check(all:find(link(200000 + i), 1, true), "  its link whole") end
    check(all:find(link(200002) .. " x3", 1, true), "  a count")
end

-- ===================== The client =====================
WoW.level = 60
WoW.guild = { name = "Parse Partout", myRank = 1, ranks = { "GM", "Member" }, members = {
    { name = "Aline Dubois", rank = 1, level = 60, class = "WARRIOR", className = "Guerrier", note = "", online = true, guid = "Player-1-0000A11E" } } }
local plugin, loads = nil, 0
local stubLoad = C_AddOns.LoadAddOn
C_AddOns.LoadAddOn = function(name)
    if name ~= PLUGIN then return stubLoad(name) end
    loads = loads + 1
    plugin = {}
    for line in io.open(DIR .. PLUGIN .. ".toc"):lines() do
        line = line:gsub("%s+$", "")
        if line:match("%.lua$") and not line:match("^#") then assert(loadfile(DIR .. line))(PLUGIN, plugin) end
    end
    return true
end
IsAltKeyDown = function() return false end
local loot = {}
GetNumLootItems = function() return #loot end
GetLootSlotType = function(i) return loot[i].kind end
GetLootSlotLink = function(i) return loot[i].link end
GetLootSlotInfo = function(i) return 1, "x", 1, nil, loot[i].quality end
GetLootSourceInfo = function(i) return unpack(loot[i].from) end
local function enter(kind)
    WoW.inInstance, WoW.instanceID = kind, 3001
    WoW.fire("PLAYER_ENTERING_WORLD", false, false)
end
for i = 100, 110 do WoW.items[i] = { name = "Objet " .. i, icon = 1000 + i, quality = 4 } end
WoW.items[200] = { name = "Lent", icon = 1200, quality = 4, cold = true }
local function party(raid) WoW.group = { raid = raid, units = { { guid = "Player-1-00000002", name = "Bastien Roy" } } } end

local PP = loadAddon({ plugins = true })
local S, T = PP.Settings, PP.Theme
eq(PP.db.raidLoot, true, "on by default")
for _, set in ipairs({ "SetRaidRepair", "SetRaidReal", "SetRaidLoot" }) do S[set](false) end
eq(rawget(ParsePartoutDB, "raidLoot"), false, "  turned off: saved")
party(true)
enter("raid")
eq(loads, 0, "off: a raid loads nothing")
S.SetRaidLoot(true)
eq(loads, 1, "turned on inside: loaded")
eq(rawget(ParsePartoutDB, "raidLoot"), nil, "  the default again: nothing saved")
local Live = plugin.LootLive
local events = Live._test.events
local function panel() return Live._test.panel() end
local function up() return panel() ~= nil and panel():IsShown() end
local function rows()
    local t = {}
    for _, c in ipairs(panel().cards) do
        if c:IsShown() then t[#t + 1] = c.name:GetText() .. (c.count:GetText() ~= "" and " " .. c.count:GetText() or "") end
    end
    return table.concat(t, " | ")
end
local function sent(kind)
    local out = {}
    for _, m in ipairs(WoW.addonSent) do
        local k = Wire.Decode(m.message)
        if m.prefix == "ParsePartout" and k == kind then out[#out + 1] = m end
    end
    return out
end
local function receive(text, channel, sender) WoW.fire("CHAT_MSG_ADDON", "ParsePartout", text, channel, sender, sender, 0, 0, "", 0) end
Wire = PP.Wire
local function bl(enc, src, ...) return Wire.Encode("BL", "1", enc, src, ...) end

for _, e in ipairs(Live.EVENTS) do check(events:IsEventRegistered(e), "listens: " .. e) end
eq(PP.Raid.LootToggle(), false, "nothing yet: /pp butin has nothing")
WoW.combat = true
WoW.fire("ENCOUNTER_START", ENC, "Boss", 1, 20)
WoW.fire("ENCOUNTER_END", ENC, "Boss", 1, 20, 1)
WoW.lockdown = true
loot = { row(100, { guid(BOSS), 1 }), row(101, { guid(BOSS), 1 }), row(100, { guid(BOSS), 1 }) }
WoW.fire("LOOT_READY"); WoW.fire("LOOT_OPENED")
check(not up(), "still in combat: not opened")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
check(up(), "  at its end: opened")
eq(rows(), "|cffffffff|Hitem:100|hObjet 100|h|r ×2 | |cffffffff|Hitem:101|hObjet 101|h|r", "  its lines, the count")
eq(panel().sub:GetText(), PP.L("LOOT_SO_FAR"), "  seen so far")
eq(panel().button:GetText(), PP.L("LOOT_PUBLISH_RAID"), "  the button")
check(panel().title:GetText():find("Boss", 1, true) or panel().title:GetText() ~= "", "  the boss's name")
eq(#sent("BL"), 0, "the chat locked down: nothing sent")
WoW.lockdown = false
WoW.advance(1)
eq(#sent("BL"), 1, "  a second after it lifts: sent")
eq(sent("BL")[1].chatType, "RAID", "    to the raid")
eq(#WoW.sentChat, 0, "nothing in chat by itself")
WoW.fire("LOOT_READY")
eq(#sent("BL"), 1, "the same corpse again: nothing more")

-- the group's messages
receive(bl(ENC, guid(ADD, "BB"), "102*1"), "RAID", "Inconnu Total")
receive(bl(ENC, guid(ADD, "BB"), "102*1"), "GUILD", "Bastien Roy")
receive(bl(ENC, guid(ADD, "BB"), "102*1"), "PARTY", "Bastien Roy")
check(not rows():find("102"), "from outside the raid, or another channel: ignored")
receive(bl(ENC, guid(ADD, "BB"), "102*1"), "RAID", "Bastien Roy")
check(rows():find("Objet 102", 1, true), "from a raid member: added")
receive(bl(ENC, guid(ADD, "BB"), "200*1"), "RAID", "Bastien Roy")
check(rows():find(PP.L("LOOT_LOADING"), 1, true), "an item the client hasn't loaded: loading")
check(not panel().button:IsEnabled(), "  no post without its link")
WoW.answerItems()
WoW.advance(0.1)
check(rows():find("Lent", 1, true) and panel().button:IsEnabled(), "  loaded: there")

-- a line's tooltip and clicks
do
    local c = panel().cards[1]
    c:GetScript("OnEnter")(c)
    eq(GameTooltip._item, 100, "a line's tooltip: the item")
    c:GetScript("OnMouseUp")(c, "LeftButton")
    check(WoW.modifiedClicks[#WoW.modifiedClicks]:find("item:100", 1, true), "a click: the client's modified click")
    c:GetScript("OnMouseUp")(c, "RightButton")
    check(not up(), "a right click on it: hidden")
    receive(bl(ENC, guid(ADD, "CC"), "103*1"), "RAID", "Bastien Roy")
    check(not up(), "  more of the same kill doesn't bring it back")
    eq(PP.Raid.LootToggle(), true, "/pp butin does")
    check(up() and rows():find("103", 1, true), "  with it")
    SlashCmdList.PARSEPARTOUT("butin")
    check(not up(), "  and hides it")
    SlashCmdList.PARSEPARTOUT("loot")
    check(up(), "  its English name too")
end

-- the button
local function press() panel().button:GetScript("OnClick")(panel().button) end
WoW.lockdown = true
press()
eq(#WoW.sentChat, 0, "the chat locked: nothing posted")
eq(#sent("BP"), 0, "  nor said posted")
check(panel().button:IsEnabled(), "  still to post")
WoW.lockdown = false
press()
check(#WoW.sentChat > 0, "a click posts")
for _, m in ipairs(WoW.sentChat) do
    eq(m.chatType, "RAID", "  to the raid")
    check(#m.text <= 255 and m.text:find("Butin", 1, true) == 1, "  a line that fits, in the guild's language")
end
eq(#sent("BP"), 3, "  and tells the others, a message a corpse")
eq(panel().button:GetText(), PP.L("LOOT_PUBLISHED"), "  then « Publié »")
check(not panel().button:IsEnabled(), "    greyed")
local posts = #WoW.sentChat
press()
eq(#WoW.sentChat, posts, "  a click more: nothing")
receive(bl(ENC, guid(ADD, "DD"), "100*1"), "RAID", "Bastien Roy")
check(panel().button:IsEnabled(), "a third copy found: to post")
press()
eq(#WoW.sentChat, posts + 1, "  one line")
check(not WoW.sentChat[#WoW.sentChat].text:find(" x", 1, true), "  that copy alone")
do
    local told = 0
    for i = 1, #sent("BP") do
        if sent("BP")[i].message:find(guid(ADD, "DD"), 1, true) then told = told + 1 end
    end
    eq(told, 1, "  the others told whose copy")
end

-- another addon's lines, in the group's chat
do
    local n = 0
    local function found()
        n = n + 1
        receive(bl(ENC, guid(ADD, "E" .. n), "100*1"), "RAID", "Bastien Roy")
        check(panel().button:IsEnabled(), "one more copy: to post")
    end
    local function say(event, text) WoW.fire(event, text, "Bastien Roy") end
    for _ = 1, 3 do say("CHAT_MSG_RAID", link(100)) end          -- the three posted above
    for _, event in ipairs({ "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING" }) do
        found()
        for _, other in ipairs({ "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER" }) do say(other, link(100)) end
        check(panel().button:IsEnabled(), "  a subgroup's chat isn't the raid's")
        say(event, "{rt3} Gargul : " .. link(100))
        check(not panel().button:IsEnabled(), "  linked by another addon: greyed, " .. event)
        eq(panel().button:GetText(), PP.L("LOOT_PUBLISHED"), "    « Publié »")
    end
    party(false)
    for _, event in ipairs({ "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER" }) do
        n = n + 1
        receive(bl(ENC, guid(ADD, "E" .. n), "100*1"), "PARTY", "Bastien Roy")
        check(panel().button:IsEnabled(), "in a party, one more copy")
        say("CHAT_MSG_RAID", link(100))
        check(panel().button:IsEnabled(), "  no raid: its chat says nothing")
        say(event, link(100))
        check(not panel().button:IsEnabled(), "  linked: greyed, " .. event)
    end
    party(true)
end

-- the next pull
WoW.combat = true
WoW.fire("ENCOUNTER_START", ENC2, "Deux", 1, 20)
check(not up(), "the next pull: closed")
WoW.combat = false
receive(bl(ENC, guid(ADD, "EE", 9), "104*1"), "RAID", "Bastien Roy")
check(not up(), "  late news of the last one opens nothing")
WoW.fire("ENCOUNTER_END", ENC2, "Deux", 1, 20, 1)
receive(bl(ENC2, guid(BOSS2), "105*1"), "RAID", "Bastien Roy")
check(up(), "the next kill, from a member: opened")
eq(rows(), "|cffffffff|Hitem:105|hObjet 105|h|r", "  its loot alone")
do
    local n = #sent("BL")
    loot = { row(108, { guid(next(plugin.RealData.npc), "FA"), 1 }) }
    WoW.fire("LOOT_READY")
    eq(#sent("BL"), n, "a dungeon boss's id in a raid: nobody's")
    WoW.addonResult = 3
    loot = { row(109, { guid(BOSS2, "FB"), 1 }) }
    WoW.fire("LOOT_READY")
    WoW.addonResult = nil
    WoW.advance(Live.RETRY + 0.1)
    eq(#sent("BL"), n + 1, "refused, then tried again")
    WoW.addonResult = 3
    loot = { row(110, { guid(BOSS2, "FC"), 1 }) }
    WoW.fire("LOOT_READY")
    WoW.advance(Live.RETRY * Live.TRIES + 1)
    WoW.addonResult = nil
    WoW.advance(60)
    eq(#sent("BL"), n + 1, "  refused three times: no more")
end

-- a refused message, and a link that comes late
do
    local n = #sent("BL")
    WoW.addonResult = 3
    loot = { row(106, { guid(BOSS2), 1 }), { kind = 1, quality = 4, from = { guid(BOSS2), 1 } } }
    WoW.fire("LOOT_READY")
    eq(#sent("BL"), n, "refused: not sent")
    WoW.addonResult = nil
    loot[2].link = link(107)
    WoW.advance(0.6)
    check(rows():find("107", 1, true), "a link that comes late: read half a second later")
    WoW.advance(3)
    local text = ""
    for i = n + 1, #sent("BL") do text = text .. sent("BL")[i].message end
    check(text:find("106*1", 1, true) and text:find("107*1", 1, true), "  both sent in the end")
end

-- off, another group, leaving
do  -- held in the throttle until the next pull
    WoW.advance(5)
    WoW.fire("ENCOUNTER_END", ENC2, "Deux", 1, 20, 1)
    local n, m = #sent("BL"), #sent("BP")
    WoW.ctlHold = true
    loot = { row(108, { guid(BOSS2, "FE"), 1 }) }
    WoW.fire("LOOT_READY")
    press()
    WoW.fire("ENCOUNTER_START", ENC, "Un", 1, 20)
    WoW.ctlHold = false
    check(WoW.ctlDeliver() > 0, "a list held in the throttle")
    check(#sent("BP") > m, "  a boss pulled since: what's posted is still told")
    WoW.advance(Live.RETRY * Live.TRIES + 1)
    eq(#sent("BL"), n, "    the loot never is")
    WoW.fire("ENCOUNTER_END", ENC2, "Deux", 1, 20, 1)
end
do  -- a chest this client had first, told as the next boss's
    local CHEST = guid(5, "C1", 7, "GameObject")
    loot = { row(109, { CHEST, 1 }) }
    WoW.fire("LOOT_READY")
    WoW.advance(5)
    local n = #sent("BL")
    receive(bl(ENC .. "@" .. (GetServerTime() + 60), CHEST, "109*1"), "RAID", "Bastien Roy")
    eq(#sent("BL"), n + 1, "a wrong boss heard: the right one said again")
    WoW.fire("ENCOUNTER_END", ENC, "Un", 1, 20, 1)
    CHEST = guid(5, "C2", 7, "GameObject")
    loot = { row(110, { CHEST, 1 }) }
    WoW.fire("GROUP_JOINED")
    WoW.fire("ENCOUNTER_END", ENC, "Un", 1, 20, 1)
    WoW.fire("LOOT_READY")
    check(up() and rows():find("110", 1, true), "a chest listed, alone")
    receive(bl(ENC2 .. "@1", CHEST, "110*1"), "RAID", "Bastien Roy")
    eq(panel().title:GetText(), PP.L("LOOT_BOSS", Live.Boss(ENC2)), "an earlier boss's: the window follows")
    WoW.fire("ENCOUNTER_START", ENC, "Un", 1, 20)
    CHEST = guid(5, "C3", 7, "GameObject")
    WoW.fire("ENCOUNTER_END", ENC, "Un", 1, 20, 1)
    loot = { row(110, { CHEST, 1 }) }
    WoW.fire("LOOT_READY")
    check(up(), "another chest")
    receive(bl(ENC2 .. "@1", CHEST, "110*1"), "RAID", "Bastien Roy")
    check(not up(), "  moved to a list seen already: its own window closes")
    -- heard from a member, then claimed for the next boss by another
    CHEST = guid(5, "C4", 7, "GameObject")
    local right, wrong = bl(ENC2 .. "@1", CHEST, "104*1"), bl(ENC .. "@9999999999", CHEST, "104*1")
    receive(right, "RAID", "Bastien Roy")
    n = #sent("BL")
    receive(wrong, "RAID", "Bastien Roy"); receive(wrong, "RAID", "Bastien Roy")
    eq(#sent("BL"), n, "only heard of: not said at once")
    WoW.advance(0.9)
    eq(#sent("BL"), n, "  nor in the first second")
    WoW.advance(Live.RELAY)
    eq(#sent("BL"), n + 1, "  then once")
    receive(wrong, "RAID", "Bastien Roy"); receive(right, "RAID", "Bastien Roy")
    WoW.advance(Live.RELAY + 1)
    eq(#sent("BL"), n + 1, "  not when another said it first")
    receive(wrong, "RAID", "Bastien Roy")
    WoW.advance(Live.RELAY + 1)
    eq(#sent("BL"), n + 2, "  claimed once more: said once more")
    receive(wrong, "RAID", "Bastien Roy")
    WoW.fire("ENCOUNTER_START", ENC, "Un", 1, 20)
    WoW.fire("ENCOUNTER_END", ENC, "Un", 1, 20, 1)
    WoW.advance(Live.RELAY + 1)
    eq(#sent("BL"), n + 2, "  nor after a pull")
end
do  -- held in the throttle while the group changes
    WoW.advance(5)
    local n = #sent("BL")
    WoW.ctlHold = true
    loot = { row(108, { guid(BOSS2, "FD"), 1 }) }
    WoW.fire("LOOT_READY")
    WoW.fire("GROUP_LEFT"); WoW.fire("GROUP_JOINED")
    WoW.ctlHold = false
    check(WoW.ctlDeliver() > 0, "a message held")
    eq(#sent("BL"), n, "queued for one raid, another by then: never sent")
end
WoW.fire("GROUP_JOINED")
check(not up() and PP.Raid.LootToggle() == false, "another group: forgotten")
WoW.fire("ENCOUNTER_END", ENC, "Boss", 1, 20, 1)
loot = { row(100, { guid(BOSS), 1 }) }
WoW.lockdown = true
WoW.fire("LOOT_READY")
check(up(), "a kill: opened")
local n = #sent("BL")
WoW.fire("GROUP_LEFT")
WoW.lockdown = false
WoW.advance(5)
eq(#sent("BL"), n, "a group left before it's sent: never sent")
WoW.fire("ENCOUNTER_END", ENC, "Boss", 1, 20, 1)
WoW.fire("LOOT_READY")
check(up(), "again")
-- GlassPearls' faster loot: read before it takes a row, the hook only once
S.SetRaidLoot(false)
GlassPearls = { Reals = { BeforeLoot = function() end } }
S.SetRaidLoot(true); S.SetRaidLoot(false); S.SetRaidLoot(true)
do
    local reads, count = 0, GetNumLootItems
    GetNumLootItems = function() reads = reads + 1 return count() end
    WoW.fire("ENCOUNTER_END", ENC, "Boss", 1, 20, 1)
    GlassPearls.Reals.BeforeLoot()
    eq(reads, 1, "GlassPearls about to take the loot: read first, once")
    check(up(), "  and shown")
    S.SetRaidLoot(false)
    GlassPearls.Reals.BeforeLoot()
    eq(reads, 1, "  off: not read")
    S.SetRaidLoot(true)
    WoW.fire("ENCOUNTER_END", ENC, "Boss", 1, 20, 1)
    WoW.fire("LOOT_READY")
    check(up(), "  on again: from the start")
    GetNumLootItems = count
end
S.SetRaidLoot(false)
check(not up(), "off: hidden")
for _, e in ipairs(Live.EVENTS) do check(not events:IsEventRegistered(e), "  deaf: " .. e) end
receive(bl(ENC, guid(BOSS), "100*1"), "RAID", "Bastien Roy")
eq(PP.Raid.LootToggle(), false, "  a member's message: ignored")
S.SetRaidLoot(true)

-- received, the corpse never seen (#324)
do
    WoW.fire("ENCOUNTER_START", ENC, "Un", 1, 20)
    WoW.fire("ENCOUNTER_END", ENC, "Un", 1, 20, 1)
    WoW.advance(5)
    WoW.items[111] = { name = "Commun", icon = 1, quality = 2 }
    WoW.items[112] = { name = "Tardif", icon = 1, quality = 4, cold = true }
    WoW.fire("CHAT_MSG_LOOT", "Bastien Roy reçoit le butin : " .. link(111) .. ".", "Bastien Roy")
    check(not up(), "a common item received: nothing")
    WoW.fire("CHAT_MSG_LOOT", "Bastien Roy reçoit le butin : " .. link(103) .. ".", "Bastien Roy")
    check(up(), "a rare one: opened")
    eq(rows(), "|cffffffff|Hitem:103|hObjet 103|h|r", "  its line")
    WoW.fire("CHAT_MSG_LOOT", "Vous recevez le butin : " .. link(112), "Aline Dubois")
    check(not rows():find("Tardif", 1, true), "one the client hasn't loaded: waits")
    WoW.answerItems()
    WoW.advance(0.1)
    check(rows():find("Tardif", 1, true), "  then there")
    -- the same boss again, a member's message before this client sees the kill
    WoW.fire("ENCOUNTER_START", ENC, "Un", 1, 20)
    receive(bl(ENC, guid(BOSS, "F1"), "104*1"), "RAID", "Bastien Roy")
    check(not up(), "told in the next fight: not opened")
    WoW.fire("ENCOUNTER_END", ENC, "Un", 1, 20, 1)
    eq(rows(), "|cffffffff|Hitem:104|hObjet 104|h|r", "  the kill opens it, its loot alone")
    local killedAt = GetServerTime()
    WoW.advance(300)
    WoW.fire("ENCOUNTER_START", ENC, "Un", 1, 20)
    WoW.fire("ENCOUNTER_END", ENC, "Un", 1, 20, 1)
    WoW.fire("CHAT_MSG_LOOT", "Bastien Roy reçoit le butin : " .. link(103) .. ".", "Bastien Roy")
    WoW.fire("CHAT_MSG_LOOT", "Vous recevez le butin : " .. link(112), "Aline Dubois")
    -- the first word of the kill before, dated, with the same item: the window stays on this one
    local before = rows()
    receive(Wire.Encode("BP", "1", ENC .. "@" .. killedAt, guid(5, "C7", 7, "GameObject"), "103*1"), "RAID", "Bastien Roy")
    eq(rows(), before, "the kill before, heard of late: the window stays")
    SlashCmdList.PARSEPARTOUT("butin")
    SlashCmdList.PARSEPARTOUT("butin")
    eq(rows(), before, "  closed and opened again: the same")
    check(panel().button:IsEnabled(), "  still to post")
    local n, bp = #WoW.sentChat, #sent("BP")
    press()
    eq(#WoW.sentChat, n + 1, "posted")
    check(WoW.sentChat[n + 1].text:find("item:103", 1, true) and WoW.sentChat[n + 1].text:find("item:112", 1, true), "  both")
    eq(#sent("BP"), bp, "  no corpse to tell of: the others read the chat")
    check(not panel().button:IsEnabled(), "  greyed")
    WoW.fire("CHAT_MSG_LOOT", "Bastien Roy reçoit le butin : |cnIQ4:" .. link(999):sub(11) .. ".", "Bastien Roy")
    check(rows():find(PP.L("LOOT_LOADING"), 1, true), "  a link in its quality's named colour: listed before the client has it")
end

-- dungeons, the test mode
enter("none")
WoW.addonVersion = "dev"
party(false)
enter("party")
check(not events:IsEventRegistered("LOOT_READY"), "a dungeon: not there")
if PP.IsDev() then
    SlashCmdList.PARSEPARTOUT("butin partout")
    check(events:IsEventRegistered("LOOT_READY"), "  in the test mode: there")
    local npc = next(plugin.RealData.npc)
    WoW.fire("ENCOUNTER_END", 267, "Omokk", 1, 5, 1)
    loot = { row(100, { guid(npc), 1 }, 3) }
    WoW.fire("LOOT_READY")
    check(up(), "  a dungeon boss's loot")
    eq(panel().title:GetText(), PP.L("LOOT_BOSS", "Omokk"), "  the name the client gave")
    eq(panel().button:GetText(), PP.L("LOOT_PUBLISH_PARTY"), "  to the party")
    eq(sent("BL")[#sent("BL")].chatType, "PARTY", "  and sent there")
    SlashCmdList.PARSEPARTOUT("butin partout")
    check(not events:IsEventRegistered("LOOT_READY") and not up(), "  back: gone")
    PP.RaidGate.SetLootAnywhere(true)
    WoW.addonVersion = "v1.16.0"
    eq(PP.RaidGate.LootAnywhere(), false, "  never in a release")
    WoW.addonVersion = "dev"
    PP.RaidGate.SetLootAnywhere(false)
else
    check(false, "the test client is a dev build")
end

-- the demo
SlashCmdList.PARSEPARTOUT("demo butin")
local demo = plugin.LootDemo._test.panel()
check(demo and demo:IsShown(), "the demo shows")
for _, lang in ipairs({ "en", "fr" }) do
    local file = assert(io.open("Plugins/ItemNames/" .. lang .. ".lua", "rb"))
    local names = file:read("*a")
    file:close()
    for _, it in ipairs(plugin.LootDemo.ITEMS) do
        check(names:find("[" .. it[1] .. "]=", 1, true), "  Forever has its item " .. it[1] .. ", " .. lang)
    end
end
local before, chat = #WoW.addonSent, #WoW.sentChat
demo.button:GetScript("OnClick")(demo.button)
check(#WoW.addonSent == before and #WoW.sentChat == chat, "  its button sends nothing")
eq(demo.button:GetText(), PP.L("LOOT_PUBLISHED"), "  but shows it done")
WoW.fire("PLAYER_REGEN_DISABLED")
check(not demo:IsShown(), "  a fight closes it")

done("test_raid_loot")
