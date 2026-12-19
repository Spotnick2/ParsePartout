-- Tools.lua: the raid tools bar's core, pure (#206, docs/RAID-HELPERS.md
-- section 8). Every client read is handed in: ToolsLive.lua feeds it.
--
-- The order « Suivante » walks, who may use the bar, which buttons it shows,
-- and the countdown button's state. Measured by the probe's outils (M13, run
-- #844, 71542): `set` keeps a mark already there, a plain member's clicks
-- are refused silently, UnitIsGroupAssistant already reads true under
-- « tout le monde est assistant », and a countdown that runs out fires no
-- CANCEL_PLAYER_COUNTDOWN.

local _, ns = ...
if not ns.ok then return end

local Tools = {}
ns.Tools = Tools

-- The marks, skull first (the client's indices: 8 skull ... 1 star).
Tools.MARKS = { 8, 7, 6, 5, 4, 3, 2, 1 }
-- « Suivante »'s order: skull, cross, moon, square (the issue's). Past its
-- last mark it stays on the last.
Tools.ORDER = { 8, 7, 5, 6 }
-- Each mark's ground marker (#242, M15): the client's WORLD_MARKERn strings
-- carry the symbol they show (WORLD_MARKER1 is UI-RaidTargetingIcon_6, the
-- square), so mark m places ground marker GROUND[m]. Eight: a ninth is none.
Tools.GROUND = { [1] = 5, [2] = 6, [3] = 3, [4] = 2, [5] = 7, [6] = 1, [7] = 4, [8] = 8 }
Tools.PULL_SECONDS = { 5, 10, 15 }
Tools.DEFAULT_PULL = 10
-- A countdown whose time left can't be read shows « Annuler » this long.
Tools.UNKNOWN_COUNTDOWN = 15

-- Where each button and divider goes (#233, Apotheca's grid). Horizontal:
-- the buttons flow left to right, in `lines` rows; vertical: top to bottom,
-- in `lines` columns, the same count in each but the last. Inside a line, a
-- divider stands where the section changes (`sectionOf(key)`); none at a
-- line's start, the break itself separating. A line with dividers is
-- longer, so each is centred on the longest (#245, the owner's choice),
-- rounded to a whole pixel. Returns the cells { key, x, y } and the
-- dividers { x, y }, from the grid's top left (y grows downward), then the
-- grid's width and height.
function Tools.Grid(keys, lines, vertical, size, gap, divider, sectionOf)
    local cells, dividers = {}, {}
    local n = #keys
    if n == 0 then return cells, dividers, 0, 0 end
    local per = lines <= 1 and n or math.ceil(n / lines)   -- buttons per line
    local used = math.ceil(n / per)                         -- lines actually used
    -- Each line along its own length: its cells and dividers, from its start.
    local runs, longest = {}, 0
    for line = 1, used do
        local run, along, last = { cells = {}, divs = {} }, 0, nil
        for i = (line - 1) * per + 1, math.min(n, line * per) do
            local key = keys[i]
            local s = sectionOf(key)
            if last and s ~= last then
                run.divs[#run.divs + 1] = along
                along = along + divider + gap
            end
            last = s
            run.cells[#run.cells + 1] = { key = key, at = along }
            along = along + size + gap
        end
        run.length = along - gap
        if run.length > longest then longest = run.length end
        runs[line] = run
    end
    for line, run in ipairs(runs) do
        local shift = math.floor((longest - run.length) / 2 + 0.5)
        local across = (line - 1) * (size + gap)
        local function at(along)
            if vertical then return across, shift + along end
            return shift + along, across
        end
        for _, c in ipairs(run.cells) do
            local x, y = at(c.at)
            cells[#cells + 1] = { key = c.key, x = x, y = y }
        end
        for _, along in ipairs(run.divs) do
            local x, y = at(along)
            dividers[#dividers + 1] = { x = x, y = y }
        end
    end
    local thick = used * (size + gap) - gap
    if vertical then return cells, dividers, thick, longest end
    return cells, dividers, longest, thick
end

-- The grid that fits the screen (Codex on #232): the player's lines, or
-- more, until the bar's length (the grid's plus `extra`: the handle and the
-- padding) fits in `room`; never more lines than buttons.
function Tools.Fit(keys, lines, vertical, size, gap, divider, sectionOf, room, extra)
    local cells, divs, w, h
    for l = lines, math.max(lines, #keys) do
        cells, divs, w, h = Tools.Grid(keys, l, vertical, size, gap, divider, sectionOf)
        if (vertical and h or w) + extra <= room then break end
    end
    return cells, divs, w, h
end

-- The next cursor after an eligible click, never past the order's end.
function Tools.Advance(cursor)
    return math.min((cursor or 1) + 1, #Tools.ORDER)
end

-- Whether a left release on « Suivante » advances the order: out of
-- combat (an attribute can't change in combat), the feature on, the player
-- allowed, and a target. A mark can't be read back (secret): each eligible
-- click counts.
function Tools.Advances(t)
    return t.combat ~= true and t.on == true and t.allowed == "yes" and t.target == true
end

-- Who may use the bar: "yes" (leader or assistant, which « tout le monde
-- est assistant » already makes true), "no", or "unknown" when a read is
-- secret or missing. A readable true settles it whatever the other says.
function Tools.Permission(leader, assistant, isSecret)
    local unknown = false
    local reads = { leader, assistant }
    for i = 1, 2 do
        local v = reads[i]
        if isSecret(v) or type(v) ~= "boolean" then
            unknown = true
        elseif v then
            return "yes"
        end
    end
    return unknown and "unknown" or "no"
end

-- Who may mark (#229): in a raid, as Permission; in a party, anyone (the
-- game's rule, as its raid manager has it; RAID-HELPERS.md 8.6 checks it on
-- Forever). A secret or missing raid read: unknown.
-- The pings: the group leader's « Restreindre les signaux » (the client's
-- C_PartyInfo.GetRestrictPings, Enum.RestrictPingsTo: 0 None, 1 Lead,
-- 2 Assist, 3 TankHealer), in a party as in a raid. No reading (an older
-- client, a raise): everyone, the client enforcing it. Tanks and healers:
-- the role assigned, the leader and assistants too (unmeasured, 8.6).
function Tools.PingPermission(restrict, leader, assistant, role, isSecret)
    if isSecret(restrict) then return "unknown" end
    if type(restrict) ~= "number" or restrict == 0 then return "yes" end
    if restrict == 1 then return Tools.Permission(leader, false, isSecret) end
    if restrict == 3 and not isSecret(role) and (role == "TANK" or role == "HEALER") then return "yes" end
    return Tools.Permission(leader, assistant, isSecret)
end

function Tools.MarkPermission(inRaid, leader, assistant, isSecret)
    if isSecret(inRaid) or type(inRaid) ~= "boolean" then return "unknown" end
    if not inRaid then return "yes" end
    return Tools.Permission(leader, assistant, isSecret)
end

-- The buttons shown, left to right, from the two sections' switches.
-- The game's pings (#234), as the ping wheel shows them: each one's key,
-- its /ping number (the client's own, the same in every language:
-- SlashCommandsOverrides' pingNameToTypeTable) and its texture kit.
Tools.PINGS = {
    { key = "pingAttack", n = 1, kit = "Attack" },
    { key = "pingAssist", n = 4, kit = "Assist" },
    { key = "pingWarning", n = 2, kit = "Warning" },
    { key = "pingOnMyWay", n = 3, kit = "OnMyWay" },
}

-- The key binding a button does the same as (#238): the game's for the
-- marks (RAIDTARGET<n>), Effacer (RAIDTARGETNONE) and the pings (PING<KIT>,
-- Blizzard_PingUI's Bindings.xml); Parse Partout's own for the rest (#239).
-- A button's key: the action whose key it shows, then the one shown when
-- that has none. A mark's own Parse Partout key (#241: the unit under the
-- mouse, else the target) comes before the game's (the target only).
function Tools.Binding(key)
    local m = key:match("^mark(%d)$")
    if m then return "PARSEPARTOUT_RAID_MARK" .. m, "RAIDTARGET" .. m end
    if key == "clear" then return "RAIDTARGETNONE" end
    -- The game has none for these: Parse Partout's own (#239, Bindings.xml).
    if key == "next" then return "PARSEPARTOUT_RAID_NEXT" end
    if key == "ready" then return "PARSEPARTOUT_RAID_READY" end
    if key == "pull" then return "PARSEPARTOUT_RAID_PULL" end
    for _, p in ipairs(Tools.PINGS) do
        if p.key == key then return "PING" .. p.kit:upper() end
    end
    return nil
end

-- `buffs`: the missing buffs report active (#205), « Buffs » after « Appel ».
function Tools.Layout(marks, pull, pings, buffs)
    local keys = {}
    if marks then
        for _, m in ipairs(Tools.MARKS) do keys[#keys + 1] = "mark" .. m end
        keys[#keys + 1] = "clear"
        keys[#keys + 1] = "next"
    end
    if pings then
        for _, p in ipairs(Tools.PINGS) do keys[#keys + 1] = p.key end
    end
    if pull then
        keys[#keys + 1] = "ready"
        if buffs then keys[#keys + 1] = "buffs" end
        keys[#keys + 1] = "pull"
    end
    return keys
end

-- The pull's seconds: one of PULL_SECONDS, else the default.
function Tools.PullSeconds(n)
    for _, s in ipairs(Tools.PULL_SECONDS) do
        if n == s then return s end
    end
    return Tools.DEFAULT_PULL
end

-- The countdown button's state: until when it reads « Annuler ». A start
-- sets it from the time left (a secret or unreadable one: UNKNOWN_COUNTDOWN),
-- a new start replaces it, a cancel clears it, and it runs out by itself (a
-- natural end fires nothing).
function Tools.Started(now, remaining, isSecret)
    if isSecret(remaining) or type(remaining) ~= "number" or remaining <= 0 then
        return now + Tools.UNKNOWN_COUNTDOWN
    end
    return now + remaining
end

function Tools.Running(untilTime, now)
    return untilTime ~= nil and now < untilTime
end
