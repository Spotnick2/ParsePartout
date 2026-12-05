-- PartoutProbe's `memoire` procedure (PR #82): the owner's memory display
-- read 94.7 MB for Parse Partout, while its data measures about 4 MB
-- offline (the library, the pack's index and the catalogue). How much of the
-- client's figure is kept, and how much is garbage the collector hasn't freed
-- yet? And which of Parse Partout's functions allocate it, idle and while the
-- crafters' page is used?
--
-- Parse Partout's module functions are wrapped (each module table's own
-- functions, in place, for the session: a /reload removes them) to sum what
-- each call allocates, the collector stopped for the call so no step frees
-- memory in the middle of a count. A call made through a local reference
-- (a callback stored before the wrap) isn't counted: the figures are a lower
-- bound per function, inclusive of what the function calls.
--
-- Nothing another player wrote is logged: function names and numbers only.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local function say(msg) Probe:Say("memoire: " .. msg) end

local MODULES = { "Roster", "Directory", "Annuaire", "Accounts", "Levels", "Comm", "Armory",
                  "CraftersLive", "CraftersPanel", "CraftersTab", "GroupesLive", "GroupesPanel",
                  "FinderTab", "GuildTab", "Window", "Minimap", "WhatsNew", "Options" }
local TOP = 12

local M = { wrapped = false, stats = {}, depth = 0 }

local function ppKB()
    UpdateAddOnMemoryUsage()
    return GetAddOnMemoryUsage("ParsePartout") or 0
end
local function totalKB()
    UpdateAddOnMemoryUsage()
    local n, sum = C_AddOns and C_AddOns.GetNumAddOns and C_AddOns.GetNumAddOns() or GetNumAddOns(), 0
    for i = 1, n do sum = sum + (GetAddOnMemoryUsage(i) or 0) end
    return sum
end
local function mb(kb) return string.format("%.1f MB", kb / 1024) end

local function wrap()
    if M.wrapped then return M.count end
    local PP = ParsePartout
    local count = 0
    for _, modName in ipairs(MODULES) do
        local mod = PP and PP[modName]
        if type(mod) == "table" then
            for fnName, fn in pairs(mod) do
                if type(fn) == "function" and type(fnName) == "string" and fnName:sub(1, 1) ~= "_" then
                    local key = modName .. "." .. fnName
                    local s = { calls = 0, kb = 0 }
                    M.stats[key] = s
                    -- The heap is read again before anything of the
                    -- wrapper's own is made: the results pass through
                    -- finish's varargs, no table (Codex on #82).
                    local function finish(before, outer, ok, ...)
                        local used = collectgarbage("count") - before
                        M.depth = M.depth - 1
                        if outer then pcall(collectgarbage, "restart") end
                        s.calls, s.kb = s.calls + 1, s.kb + math.max(0, used)
                        if not ok then error((...), 0) end
                        return ...
                    end
                    mod[fnName] = function(...)
                        local outer = M.depth == 0
                        if outer then pcall(collectgarbage, "stop") end
                        M.depth = M.depth + 1
                        return finish(collectgarbage("count"), outer, pcall(fn, ...))
                    end
                    count = count + 1
                end
            end
        end
    end
    M.wrapped, M.count = true, count
    return count
end

local function resetStats()
    for _, s in pairs(M.stats) do s.calls, s.kb = 0, 0 end
    M.since = GetTime()
end

-- The heaviest functions since the last reset, inclusive: "Fn 12.3 MB/45".
local function topText()
    local list = {}
    for key, s in pairs(M.stats) do
        if s.calls > 0 then list[#list + 1] = { key = key, kb = s.kb, calls = s.calls } end
    end
    table.sort(list, function(a, b) return a.kb > b.kb end)
    local parts = {}
    for i = 1, math.min(TOP, #list) do
        parts[#parts + 1] = string.format("%s %s/%d", list[i].key, mb(list[i].kb), list[i].calls)
    end
    return string.format("%.0f s; ", GetTime() - (M.since or GetTime())) .. (#parts > 0 and table.concat(parts, ", ") or "no call")
end

-- The client's figure now, then after a full collection: kept and garbage.
local function snapshot(label)
    local raw, all = ppKB(), totalKB()
    local t = debugprofilestop()
    collectgarbage("collect")
    local ms = debugprofilestop() - t
    local kept, allKept = ppKB(), totalKB()
    local line = string.format("%s: Parse Partout %s, after a full collection %s (garbage %s); all addons %s -> %s; the collection took %.0f ms",
        label, mb(raw), mb(kept), mb(raw - kept), mb(all), mb(allKept), ms)
    say(line)
    return line
end

local function phase(label)
    local raw = ppKB()
    local line = string.format("%s: Parse Partout %s before collecting; allocated by the wrapped functions: %s",
        label, mb(raw), topText())
    say(line)
    return line
end

Probe:Steps("memoire", {
    title = "Parse Partout's memory: kept or garbage, and who allocates it (PR #82)",
    rev = 2,
    { text = "Deployed: Parse Partout (crafters-ui). Wrapping its functions, then a first reading.\nA full collection can freeze the game for a moment.",
      auto = true,
      run = function() local n = wrap(); resetStats(); return n end,
      check = function() return M.wrapped and M.count > 50, M.count .. " functions wrapped; " .. snapshot("start") end },
    { text = "Close every window and leave the game alone for 2 minutes (no fight, no window, no chat).",
      when = function() resetStats(); return true end,
      wait = function()
          local left = 120 - (GetTime() - M.since)
          if left > 0 then return false, string.format("%.0f s left", left) end
          return true
      end, timeout = 300,
      check = function() return true, phase("idle 2 min") .. " | " .. snapshot("idle 2 min") end },
    { text = "Open a profession window and our Guild tab. Click All items and scroll the list to the bottom; open Enchantements; click All items again; pick Anti-Venom, then Basic Campfire Kit, and scroll its crafters to the end. Then press Next.",
      when = function() resetStats(); return true end,
      check = function() return true, phase("crafters used") .. " | " .. snapshot("crafters used") end },
    { text = "Leave the crafters' page open and the game alone for 1 minute.",
      when = function() resetStats(); return true end,
      wait = function()
          local left = 60 - (GetTime() - M.since)
          if left > 0 then return false, string.format("%.0f s left", left) end
          return true
      end, timeout = 200,
      check = function() return true, phase("page open 1 min") .. " | " .. snapshot("page open 1 min") end },
    { text = "Close the profession window. Type /pp to open the Annuaire, scroll it, hover a few people, close it. Then press Next.",
      when = function() resetStats(); return true end,
      check = function() return true, phase("annuaire used") .. " | " .. snapshot("annuaire used") end },
    { text = "Type /reload to save the results.", reload = true },
})

NS._test = NS._test or {}
NS._test.memoire = { wrap = wrap, stats = function() return M.stats end, topText = topText, resetStats = resetStats,
                     M = M }
