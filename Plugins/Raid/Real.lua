-- Real.lua: the Tarnished Undermine Real reminder's core, pure (#201,
-- docs/RAID-HELPERS.md section 11). Each listed dungeon boss (RealData.lua)
-- gives every character a Real (currency 3469) once a day, a row on its corpse.
-- This keeps the bosses killed whose Real hasn't been taken: nothing is drawn,
-- said, looted or sent here, and every client call is injected.
--
-- The client's behaviour is GlassPearls' measure (its docs/FOREVER-PROBE.md,
-- LootBossProbe, 71346): ENCOUNTER_END is plain and fires in combat; the Real
-- is a Currency row readable at LOOT_READY, its source the boss's plain
-- Creature GUID; taking it fires CURRENCY_DISPLAY_UPDATE, then LOOT_SLOT_CLEARED
-- twice for the slot; a cleared row reads type 0.
--
-- A boss waits from its kill until:
--   - its Real is taken: a cleared Real row paired with a gain (done today);
--   - its own corpse is read whole without one (a boss with one corpse only);
--   - a gain no row explains, while it alone waits: another addon's loot was
--     quicker than our read (no longer waiting, not marked done);
--   - the player hides the reminder, leaves, or is at the currency's cap.

local _, ns = ...
if not ns.ok then return end

local Real = {}
ns.Real = Real

Real.CURRENCY = 3469
Real.MIN_LEVEL = 52
Real.WAIT = 8            -- s after a kill before the chat line and the sound
Real.CLEARED_KEEP = 15   -- s a cleared Real row waits for its gain
Real.GAIN_KEEP = 2       -- s a gain waits for its cleared row
Real.RECENT = 60         -- s a boss just credited can't start to wait (its kill event came late)
Real.RESTORE = 1800      -- s a waiting boss outlives a /reload or a ghost's run back
Real.DAY = 86400
Real.LOOT_CURRENCY = 3   -- Enum.LootSlotType.Currency

-- `d`: data, isSecret(v), now(), server(), resetIn(), currency() -> quantity,
-- maximum; level(); after(s, fn); store() -> { done, pending }, the
-- character's saved table; changed(), told after every change of the list;
-- loot = { count(), type(slot), info(slot), sources(slot) }.
function Real.New(d)
    local D = d.data
    local C = {}
    local map                 -- the listed dungeon we're in, or nil: nothing is kept
    local waiting = {}        -- in order of the kills: { key, name, at, server, told }
    local recent, cleared, gains = {}, {}, {}
    local window, closed

    local function plain(v, kind)
        if d.isSecret(v) or type(v) ~= kind then return nil end
        return v
    end
    local function ask(kind, fn, ...)
        local ok, v = pcall(fn, ...)
        if not ok then return nil end
        return plain(v, kind)
    end
    local function find(key)
        for i, e in ipairs(waiting) do if e.key == key then return i end end
        return nil
    end
    local function server() return ask("number", d.server) end

    local function save()
        local list = {}
        for i, e in ipairs(waiting) do list[i] = { key = e.key, server = e.server, told = e.told or nil } end
        d.store().pending = list
    end
    local function changed()
        save()
        d.changed()
    end
    local function settle(key)
        local i = find(key)
        if not i then return end
        table.remove(waiting, i)
        changed()
    end

    local function atCap()
        local ok, q, max = pcall(d.currency)
        if not ok then return false end
        q, max = plain(q, "number"), plain(max, "number")
        return q ~= nil and max ~= nil and max > 0 and q >= max
    end

    function C.Done(key)
        local at, t = d.store().done[key], server()
        return type(at) == "number" and t ~= nil and at > t and at <= t + Real.DAY
    end

    local function credit(key)
        local t, left = server(), ask("number", d.resetIn)
        if t and left and left > 0 and left <= Real.DAY then d.store().done[key] = t + left end
        recent[key] = d.now()
        settle(key)
    end

    -- Into a listed dungeon: what was saved there comes back (a /reload, a ghost
    -- running in). Any other instance, or none: nothing is kept.
    function C.Enter(id)
        map = D.dungeon[id] and id or nil
        waiting, recent, cleared, gains, window, closed = {}, {}, {}, {}, nil, nil
        local s, t = d.store(), server()
        for key, at in pairs(s.done) do
            if type(at) ~= "number" or not D.map[key] or (t and (at <= t or at > t + Real.DAY)) then s.done[key] = nil end
        end
        for _, e in ipairs(map and t and s.pending or {}) do
            if type(e) == "table" and D.map[e.key] == map and type(e.server) == "number"
                and t >= e.server and t - e.server < Real.RESTORE and not C.Done(e.key) and not find(e.key) then
                waiting[#waiting + 1] = { key = e.key, at = d.now() - Real.WAIT, server = e.server, told = e.told == true }
            end
        end
        changed()
        return map ~= nil
    end

    -- Out of it, or turned off. `keep`: the player is a ghost, and comes back.
    function C.Leave(keep)
        if not keep then
            waiting = {}
            save()
        end
        map, waiting, window, closed = nil, {}, nil, nil
        cleared, gains = {}, {}
        d.changed()
    end

    function C.Kill(id, name, success)
        id = plain(id, "number")
        local key = id and D.encounter[id]
        if not map or not key or D.map[key] ~= map or plain(success, "number") ~= 1 then return end
        local level = ask("number", d.level)
        if not level or level < Real.MIN_LEVEL then return end
        if find(key) or C.Done(key) or atCap() then return end
        if recent[key] and d.now() - recent[key] < Real.RECENT then return end
        name = plain(name, "string")
        waiting[#waiting + 1] = { key = key, name = name ~= "" and name or nil, at = d.now(), server = server() or 0 }
        changed()
    end

    -- The bosses waiting, oldest first; none at the cap.
    function C.Waiting()
        if #waiting > 0 and atCap() then
            waiting = {}
            save()
        end
        return waiting
    end

    -- The ones killed WAIT s ago or more and never said yet: said from now on.
    function C.Tell()
        local out = {}
        for _, e in ipairs(C.Waiting()) do
            if not e.told and d.now() - e.at >= Real.WAIT then
                e.told = true
                out[#out + 1] = e
            end
        end
        if #out > 0 then save() end
        return out
    end

    -- The player hid the reminder: nothing waits, and nothing is marked done.
    function C.Dismiss()
        waiting = {}
        changed()
    end

    ----------------------------------------------------------------------------
    -- A Real taken: a cleared row and a gain, in either order

    local function pair()
        local t = d.now()
        while cleared[1] and t - cleared[1].at > Real.CLEARED_KEEP do table.remove(cleared, 1) end
        while cleared[1] and gains[1] do
            table.remove(gains, 1)
            local key = table.remove(cleared, 1).key
            if key then credit(key) end
        end
    end

    function C.Gain(currency, _, change)
        if not map or plain(currency, "number") ~= Real.CURRENCY then return end
        change = plain(change, "number")
        if not change or change <= 0 then return end
        local gain = {}
        gains[#gains + 1] = gain
        pair()
        d.after(Real.GAIN_KEEP, function()
            for i, g in ipairs(gains) do
                if g == gain then
                    table.remove(gains, i)
                    if #waiting == 1 then settle(waiting[1].key) end
                    return
                end
            end
        end)
    end

    ----------------------------------------------------------------------------
    -- The loot window's rows

    -- An NPC's id from a plain Creature or Vehicle GUID.
    local function npcOf(guid)
        local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
        return (kind == "Creature" or kind == "Vehicle") and tonumber(id) or nil
    end

    -- A row's corpses: { guids, keys (the listed bosses), only (the one boss
    -- they all are), foreign (all readable, none a listed boss) }.
    local function sources(slot)
        local out = { guids = {}, keys = {} }
        local r = { pcall(d.loot.sources, slot) }
        if not r[1] then return out end
        local bosses, others, unread = 0, 0, 0
        for i = 2, #r, 2 do
            local guid = plain(r[i], "string")
            local npc = guid and npcOf(guid)
            local key = npc and D.npc[npc]
            if guid then out.guids[guid] = true end
            if not guid then unread = unread + 1
            elseif not key then others = others + 1
            elseif not out.keys[key] then
                out.keys[key] = true
                bosses = bosses + 1
                out.only = key
            end
        end
        if bosses ~= 1 or others > 0 or unread > 0 then out.only = nil end
        out.foreign = bosses == 0 and others > 0 and unread == 0
        return out
    end
    local function overlap(a, b)
        for g in pairs(a) do if b[g] then return true end end
        return false
    end

    -- LOOT_READY and LOOT_OPENED: each read adds to what this window showed.
    function C.Loot()
        if not map then return end
        window = window or { rows = {}, keys = {}, whole = true }
        local w = window
        local n = ask("number", d.loot.count)
        if not n or n <= 0 then
            if not n then w.whole = false end
            return
        end
        for slot = 1, n do
            local row = w.rows[slot] or {}
            local kind = ask("number", d.loot.type, slot)
            if not kind or (kind == 0 and not row.seen) then
                w.whole = false              -- unreadable, or taken before we looked
            elseif kind ~= 0 then
                local s = sources(slot)
                if row.guids and next(s.guids) and next(row.guids) and not overlap(row.guids, s.guids) then
                    window = nil             -- another corpse: the last window's close never came
                    return C.Loot()
                end
                row.seen, row.guids = true, row.guids or s.guids
                for key in pairs(s.keys) do w.keys[key] = true end
                if kind == Real.LOOT_CURRENCY then
                    local ok, _, _, _, currency = pcall(d.loot.info, slot)
                    currency = ok and plain(currency, "number")
                    if not currency then
                        w.whole = false
                    elseif currency == Real.CURRENCY then
                        w.real, row.real = true, true
                        row.key = s.only         -- nil: an unlisted corpse's, no boss to credit
                        row.known = s.only ~= nil or s.foreign
                    end
                end
            end
            w.rows[slot] = row
        end
        if w.whole and not w.real then
            for key in pairs(w.keys) do
                if not D.shared[key] then settle(key) end
            end
        end
    end

    function C.Cleared(slot)
        slot = plain(slot, "number")
        local w = window or (closed and d.now() - closed.at <= Real.GAIN_KEEP and closed.window)
        local row = slot and w and w.rows[slot]
        if not row or not row.real or not row.known or row.taken then return end
        row.taken = true                     -- the client clears a row twice
        cleared[#cleared + 1] = { key = row.key, at = d.now() }
        pair()
    end

    function C.Closed()
        if window then closed = { window = window, at = d.now() } end
        window = nil
    end

    return C
end
