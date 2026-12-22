-- MyBuffs.lua: who is missing a buff the player can cast, the core, pure
-- (#198, docs/RAID-HELPERS.md section 12). MyBuffsLive.lua feeds it the
-- members Report.Read gives and what the character has learned.
--
-- Missing, running out and unknown are never mixed: a member whose auras (or
-- name) can't be read is counted as unknown, never as missing.

local _, ns = ...
if not ns.ok then return end

local MyBuffs = {}
ns.MyBuffs = MyBuffs

-- The buffs only the mana classes are given.
local MANA_ONLY = { intellect = true, spirit = true }

-- The buffs of `class` the character has learned a rank of: `known(id)` is
-- true for a learned spell. Each { key, ids, spell }, `spell` its highest
-- learned id, for the icon.
function MyBuffs.Mine(class, known, data)
    local out = {}
    for _, list in ipairs({ data.BUFFS, data.MINE }) do
        for _, b in ipairs(list) do
            if b.class == class then
                local spell
                for id in pairs(b.ids) do
                    if (not spell or id > spell) and known(id) then spell = id end
                end
                if spell then out[#out + 1] = { key = b.key, ids = b.ids, spell = spell } end
            end
        end
    end
    return out
end

-- When a member's buff ends: the longest of the auras that count, true when
-- one of them has no end to read, nil without any.
local function ends(auras, ids)
    local best
    for id, left in pairs(auras) do
        if ids[id] then
            if left == true then return true end
            if not best or left > best then best = left end
        end
    end
    return best
end

-- By subgroup, the one missing the most first (a group cast is then an easy
-- call), each by name.
local function sort(people)
    local size = {}
    for _, m in ipairs(people) do size[m.group or 0] = (size[m.group or 0] or 0) + 1 end
    table.sort(people, function(a, b)
        local x, y = a.group or 0, b.group or 0
        if x ~= y then
            if size[x] ~= size[y] then return size[x] > size[y] end
            return x < y
        end
        return (a.full or "") < (b.full or "")
    end)
    return people
end

-- What to show: { fine = bool, { key, spell, missing, soon, unknown } ... },
-- each a list of members, one entry per buff somebody could have; or nil when
-- there is nothing to say. The dead aren't recipients (Report.Read leaves out
-- the offline). `fine`: everyone has everything, somebody besides the player
-- having been checked.
function MyBuffs.Read(members, buffs, now, soon)
    local out, checked, wrong = {}, 0, false
    for _, b in ipairs(buffs) do
        local line = { key = b.key, spell = b.spell, missing = {}, soon = {}, unknown = {} }
        local read = 0
        for _, m in ipairs(members) do
            if not m.dead and (not MANA_ONLY[b.key] or ns.Report.MANA[m.class]) then
                if not m.auras or not m.name then
                    line.unknown[#line.unknown + 1] = m
                else
                    read = read + 1
                    local at = ends(m.auras, b.ids)
                    if at == nil then line.missing[#line.missing + 1] = m
                    elseif at ~= true and at - now < soon then line.soon[#line.soon + 1] = m end
                end
            end
        end
        for _, k in ipairs({ "missing", "soon", "unknown" }) do
            sort(line[k])
            if #line[k] > 0 then wrong = true end
        end
        checked = math.max(checked, read)
        if read + #line.unknown > 0 then out[#out + 1] = line end
    end
    if not wrong and checked < 2 then return nil end
    out.fine = not wrong
    return out
end

-- The names on one line: « G2 Garance, Odile · G5 Lucien, +1 », at most
-- `most` of them, the rest counted: Report.Read's labels, a surname only when
-- two members share a first name. No subgroup in a party.
function MyBuffs.Names(people, most, L)
    local text, group = "", nil
    for i, m in ipairs(people) do
        if i > most then return text .. ", +" .. (#people - most) end
        if i == 1 or m.group ~= group then
            text = text .. (i > 1 and " · " or "") .. (m.group and L("MYBUFFS_GROUP", m.group) .. " " or "") .. m.label
        else
            text = text .. ", " .. m.label
        end
        group = m.group
    end
    return text
end
