-- Repair.lua: the repair warning's core, pure (#195, docs/RAID-HELPERS.md
-- section 4). Every client call is injected: `read(slot)` returns
-- GetInventoryItemDurability's two values, `isSecret(v)` the client's check.
--
-- One scan of the equipped slots 1 to 19. Each value is checked for a secret
-- before any use; only a readable pair of numbers with a positive maximum
-- counts, a broken item (current 0) being 0%. An item with no durability, a
-- secret or a missing value is skipped, never taken as broken or as fine.
-- Measured plain on 71427, in combat too (FOREVER-PROBE.md, raidseul M1).

local _, ns = ...
if not ns.ok then return end

local Repair = {}
ns.Repair = Repair

Repair.SLOTS = 19
Repair.THRESHOLDS = { 25, 50, 75 }   -- percent, the setting's choices
Repair.DEFAULT = 50

-- The scan: { readable = n, slot = s, fraction = f } for the lowest readable
-- item (the lowest slot number on a tie), or nil when nothing is readable.
function Repair.Scan(read, isSecret)
    local best, readable = nil, 0
    for slot = 1, Repair.SLOTS do
        local ok, cur, max = pcall(read, slot)
        if ok and not isSecret(cur) and not isSecret(max)
            and type(cur) == "number" and type(max) == "number" and max > 0 and cur >= 0 then
            readable = readable + 1
            local fraction = cur / max
            if not best or fraction < best.fraction then
                best = { slot = slot, fraction = fraction }
            end
        end
    end
    if not best then return nil end
    best.readable = readable
    return best
end

-- Every readable item, the most worn first (the lower slot on a tie): a list of
-- { slot, fraction }, with `unread`, how many have a durability that can't be
-- read (the panel of #197).
function Repair.Worn(read, isSecret)
    local out = { unread = 0 }
    for slot = 1, Repair.SLOTS do
        local ok, cur, max = pcall(read, slot)
        if not ok or isSecret(cur) or isSecret(max) then out.unread = out.unread + 1
        elseif type(cur) == "number" and type(max) == "number" and max > 0 and cur >= 0 then
            out[#out + 1] = { slot = slot, fraction = cur / max }
        end
    end
    table.sort(out, function(a, b)
        if a.fraction ~= b.fraction then return a.fraction < b.fraction end
        return a.slot < b.slot
    end)
    return out
end

-- Whether a scan warns at a threshold in percent: strictly below it, the
-- fraction compared before any rounding (exactly at the threshold doesn't).
function Repair.Warns(scan, threshold)
    if not scan then return false end
    return scan.fraction * 100 < threshold
end

-- The percent shown, rounded down, so a warning never shows the threshold
-- itself (49.6% at a threshold of 50 shows 49).
function Repair.Percent(scan)
    return math.floor(scan.fraction * 100)
end

-- A valid threshold, else the default.
function Repair.Threshold(v)
    for _, t in ipairs(Repair.THRESHOLDS) do
        if v == t then return v end
    end
    return Repair.DEFAULT
end
