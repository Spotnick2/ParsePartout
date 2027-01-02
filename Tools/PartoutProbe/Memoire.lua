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
                  "FinderTab", "GuildTab", "Window", "Minimap", "WhatsNew", "Options",
                  "Crafters", "CraftersData", "CraftersAsk", "Bank", "BankLive", "QuickJoinLive" }
-- Of Compat's functions, these alone: wrapping every secret check would
-- measure the wrapper.
local API_ONLY = { ClubProfessions = true }
local TOP = 12
-- Counted in every phase whatever they weigh (docs/MEMORY-AUDIT.md): the
-- club's scans against the roster's reads, the items placed, the people built.
local WATCH = { "Roster.ReadClient", "API.ClubProfessions", "Directory.Build", "Directory.Flatten", "CraftersData.Place",
                "Crafters.People", "CraftersLive.Counts", "CraftersPanel.Redraw", "CraftersPanel.DrawDrawer",
                "Bank.Chunks", "Options.Refresh", "QuickJoinLive.Read" }
-- Our other addons, each with its own figure; one that isn't loaded is said so.
local SIBLINGS = { "ParsePartout_Armory", "ParsePartout_ItemNames", "ParsePartout_CoreLead", "ParsePartout_Raid" }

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
    local names = { "API" }
    for _, modName in ipairs(MODULES) do names[#names + 1] = modName end
    for _, modName in ipairs(names) do
        local mod = PP and PP[modName]
        if type(mod) == "table" then
            for fnName, fn in pairs(mod) do
                if type(fn) == "function" and type(fnName) == "string" and fnName:sub(1, 1) ~= "_"
                    and (modName ~= "API" or API_ONLY[fnName]) then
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
    local watched = {}
    for _, key in ipairs(WATCH) do
        local s = M.stats[key]
        watched[#watched + 1] = key .. " " .. (s and s.calls or "absent")
    end
    return string.format("%.0f s; ", GetTime() - (M.since or GetTime())) .. (#parts > 0 and table.concat(parts, ", ") or "no call")
        .. "; calls: " .. table.concat(watched, ", ")
end

-- "ParsePartout_Armory 4.1 MB, ParsePartout_Raid not loaded".
local function siblingsText()
    local out = {}
    for _, name in ipairs(SIBLINGS) do
        out[#out + 1] = name .. " " .. (C_AddOns.IsAddOnLoaded(name) and mb(GetAddOnMemoryUsage(name) or 0) or "not loaded")
    end
    return table.concat(out, ", ")
end

-- The club's answer against the roster, in numbers: Roster.lua scans it again at
-- each read while it is shorter or a member can't be read.
local function clubText()
    local ok, text = pcall(function()
        local id = C_Club.GetGuildClubId()
        if issecretvalue(id) then return "secret" end
        local ids, unread, read = C_Club.GetClubMembers(id), 0, {}
        if issecretvalue(ids) then return "secret" end
        for _, m in ipairs(ids) do
            local info, guid = nil, nil
            if not issecretvalue(m) then info = C_Club.GetMemberInfo(id, m) end
            if not issecretvalue(info) and info then guid = info.guid end
            if issecretvalue(guid) or not guid then unread = unread + 1 else read[guid] = true end
        end
        local total, absent = GetNumGuildMembers(), 0
        for i = 1, total do
            local guid = select(17, GetGuildRosterInfo(i))
            if issecretvalue(guid) or not guid or not read[guid] then absent = absent + 1 end
        end
        return string.format("%d in the club, %d unread; %d in the roster, %d of them not in the club", #ids, unread, total, absent)
    end)
    return "club: " .. (ok and text or "not read")
end

-- The client's figure now, then after a full collection: kept and garbage.
local function snapshot(label)
    local raw, all = ppKB(), totalKB()
    local t = debugprofilestop()
    collectgarbage("collect")
    local ms = debugprofilestop() - t
    local kept, allKept = ppKB(), totalKB()
    local line = string.format("%s: Parse Partout %s, after a full collection %s (garbage %s); all addons %s -> %s; the collection took %.0f ms; %s",
        label, mb(raw), mb(kept), mb(raw - kept), mb(all), mb(allKept), ms, siblingsText())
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
    rev = 3,
    { text = "Deployed: Parse Partout (crafters-ui). Wrapping its functions, then a first reading.\nA full collection can freeze the game for a moment.",
      auto = true,
      run = function() local n = wrap(); resetStats(); return n end,
      check = function() return M.wrapped and M.count > 50, M.count .. " functions wrapped; " .. clubText() .. "; " .. snapshot("start") end },
    { text = "Close every window and leave the game alone for 2 minutes (no fight, no window, no chat).",
      when = function() resetStats(); return true end,
      wait = function()
          local left = 120 - (GetTime() - M.since)
          if left > 0 then return false, string.format("%.0f s left", left) end
          return true
      end, timeout = 300,
      check = function() return true, phase("idle 2 min") .. " | " .. snapshot("idle 2 min") end },
    { text = "A question in guild chat, its local part alone: nothing is sent, no one is asked.",
      auto = true,
      run = function()
          resetStats()
          local PP = ParsePartout
          PP.CraftersAsk.Command().prepare("i118")
          return true
      end,
      check = function() return true, phase("chat question, before the page") .. " | " .. snapshot("chat question") end },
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
    { text = "On the same page: in Filters, tick Known in the guild, then Available now, and leave both on. Sort by Crafters, then leave the game alone for 1 minute and press Next.",
      when = function() resetStats(); return true end,
      check = function() return true, phase("filtered") .. " | " .. snapshot("filtered") end },
    { text = "Untick both filters. Pick one recipe, then another, 10 times in all. Close the profession window, open it again on our tab. Then press Next.",
      when = function() resetStats(); return true end,
      check = function() return true, phase("first cycle") .. " | " .. snapshot("first cycle") end },
    { text = "The same once more: 10 picks between the same two recipes, close the window, open it again on our tab. Then press Next.",
      when = function() resetStats(); return true end,
      check = function() return true, phase("second cycle") .. " | " .. snapshot("second cycle") end },
    { text = "Close the profession window. Type /pp to open the Annuaire, scroll it, hover a few people, close it. Then press Next.",
      when = function() resetStats(); return true end,
      check = function() return true, phase("annuaire used") .. " | " .. snapshot("annuaire used") end },
    { text = "Type /reload to save the results.", reload = true },
})

NS._test = NS._test or {}
NS._test.memoire = { wrap = wrap, stats = function() return M.stats end, topText = topText, clubText = clubText, resetStats = resetStats,
                     M = M }
