-- Levels.lua (#19): a guildmate reaching the level cap, said in the player's
-- own chat, the way GuildSpy says it (its Log.lua: "X reached level 60, the
-- level cap!").
--
-- Only what this session saw: each complete read of Parse Partout's roster is
-- compared with the previous complete one. The session's first read, and the
-- first after a guild change, only records the levels: a cap reached while
-- the player was away is never announced as news (never back-dated). An
-- incomplete read is skipped (a member missing from it hasn't left), so a
-- level gained meanwhile is said at the next complete read. Nothing is saved.
--
-- A level gained fires no roster event (GuildSpy measured it, hence its
-- Scanner.POLL), and a roster request may fire none either (Compat.lua), so
-- every POLL seconds the roster is asked for, then read SETTLE seconds later
-- (Codex, #26). Also with both announcements off: the levels stay current, so
-- turning one back on never says an old level-up.
--
-- With it, GuildSpy's fanfare (its Scanner.CAP_SOUND), once per read, under
-- its own setting: a muted chat line doesn't mute it (GuildSpy's rule). The
-- player turns either off (PP.Settings.SetCapChat, SetCapSound); the levels
-- are still followed meanwhile.
--
-- Never twice: with GuildSpy loaded (checked when it would speak), GuildSpy
-- says it and plays its own, and this stays silent.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local Levels = {}
PP.Levels = Levels

local seen   -- [guid] = level, from the last complete read; nil: none yet
local muted  -- both announcements were off since the last complete read

-- GuildSpy's: the game's level-up fanfare, picked by ear in game there.
-- PlaySound(kit, "SFX") follows the game's sound settings.
Levels.SOUND = 888
function Levels.Sound()
    local play = rawget(_G, "PlaySound")
    if type(play) == "function" then pcall(play, Levels.SOUND, "SFX") end
end

-- Pure: the rows that reached the cap since `before` ([guid] = level, or nil
-- for no earlier read), sorted by name, and the levels to compare the next
-- read with. A level the client hides (a secret) keeps the earlier one and is
-- never announced; a member not in `before` (just joined) isn't either.
function Levels.Reached(before, rows, cap)
    local now, out = {}, {}
    for _, r in ipairs(rows) do
        local was = before and before[r.guid]
        if type(r.level) == "number" then
            now[r.guid] = r.level
            if was and was < cap and r.level >= cap then out[#out + 1] = r end
        else
            now[r.guid] = was
        end
    end
    local Key = PP.Directory.Key
    table.sort(out, function(a, b) return Key(a.name) < Key(b.name) end)
    return out, now
end

local function onRoster(what)
    if what == "guild" then
        seen = nil
        return
    end
    local rows = PP.Roster.CompleteRows()
    if not rows then return end
    -- The first read after both were off (at a read, or turned off since:
    -- Levels.Muted) only records: a level gained while muted isn't news,
    -- turned back on before any read too (Codex, #26).
    local wasMuted = muted
    muted = PP.db.capChat == false and PP.db.capSound == false
    -- A read that changed nothing reaches no level, but it is a read: the
    -- mute above ends with it (#89).
    if what == "same" and seen then return end
    local reached
    reached, seen = Levels.Reached(seen, rows, API.LevelCap())
    if #reached == 0 or wasMuted or API.AddOnLoaded("GuildSpy") then return end
    if PP.db.capSound ~= false then Levels.Sound() end
    if PP.db.capChat == false then return end
    for _, r in ipairs(reached) do
        API.Print(PP.L("LEVEL_CAP", PP.Annuaire.Name(r, true), r.level))
    end
end
PP.Roster.OnChange(onRoster)

-- The poll. GuildSpy loaded asks for its own (and says the level itself);
-- Roster.Request keeps it to Parse Partout and to its own gap, and
-- Roster.Changed shares a read with an event's.
Levels.POLL = 60
Levels.SETTLE = 5
local function poll()
    if not API.AddOnLoaded("GuildSpy") then
        PP.Roster.Request()
        C_Timer.After(Levels.SETTLE, PP.Roster.Changed)
    end
    C_Timer.After(Levels.POLL, poll)
end
C_Timer.After(Levels.POLL, poll)

-- Both announcements just turned off (PP.Settings): the next read only records.
function Levels.Muted() muted = true end

Levels._test = { reset = function() seen, muted = nil, nil end }
