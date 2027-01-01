-- PartoutProbe's memoire procedure (Tools/PartoutProbe/Memoire.lua, PR #82):
-- Parse Partout's module functions wrapped in place, each call's allocation
-- summed, the wrapped functions still answering as before and still raising
-- what they raise. Runs locally only (ForeverProbe is private; CI skips it).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

-- The client's memory functions, which the stubs don't have.
rawset(_G, "UpdateAddOnMemoryUsage", function() end)
rawset(_G, "GetAddOnMemoryUsage", function() return 1024 end)
rawset(_G, "GetNumAddOns", function() return 1 end)
rawset(_G, "debugprofilestop", function() return os.clock() * 1000 end)

WoW.reset({ releaseNames = true })
ParsePartout, ParsePartoutDB = nil, nil
loadAddon()
loadForeverProbe()
local P = loadPartoutProbe()
newChat()
local Me = P.memoire
check(Me ~= nil, "Memoire.lua loads with the probe (its TOC line)")

local PP = ParsePartout
local realDirectoryName = PP.Directory.MainName
PP.Levels.Boom = function() error("boom", 0) end   -- a function that raises, wrapped like the rest
PP.Levels.Getter = function() return 42, "x" end    -- one that allocates nothing
local n = Me.wrap()
check(n > 50, "Parse Partout's module functions wrapped: " .. n)
eq(Me.wrap(), n, "  a second wrap wraps nothing again")
check(PP.Directory.MainName ~= realDirectoryName, "  a module function replaced in place")

-- A wrapped function answers as before, and its allocation is counted.
Me.resetStats()
local big = PP.Directory.Words("Main: Alpha Beta Gamma Delta")
check(type(big) == "table", "a wrapped function still answers")
local a1, a2 = PP.Levels.Getter()
eq(tostring(a1) .. tostring(a2), "42x", "  every value it returns")
local s = Me.stats()["Directory.Words"]
eq(s.calls, 1, "  its call counted")
check(s.kb > 0, "  and what it allocated (" .. s.kb .. " KB)")
check(Me.topText():find("Directory.Words", 1, true) ~= nil, "  named in the readout")
-- A getter that allocates nothing is counted as nothing (Codex on #82).
PP.Levels.Getter()
Me.resetStats()
for _ = 1, 200 do PP.Levels.Getter() end
local g = Me.stats()["Levels.Getter"]
eq(g.calls, 200, "a getter's calls counted")
check(g.kb < 0.5, "  and nothing allocated: the wrapper's own isn't counted (" .. g.kb .. " KB)")

-- The counts asked for in every phase (docs/MEMORY-AUDIT.md), and of Compat
-- the club's scan alone.
Me.resetStats()
PP.API.ClubProfessions()
check(Me.topText():find("API.ClubProfessions 1,", 1, true) ~= nil, "the club's scans counted: " .. Me.topText())
check(Me.topText():find("CraftersData.Place 0,", 1, true) ~= nil, "  and the items placed, none yet")
check(Me.stats()["API.IsSecret"] == nil, "  the secret checks not wrapped")

check(Me.clubText():find("^club: %d+ in the club, 0 unread; %d+ in the roster, 0 of them not in the club$") ~= nil,
    "the club against the roster, numbers only: " .. Me.clubText())

-- A raise still raises.
local ok, err = pcall(PP.Levels.Boom)
check(not ok and err == "boom", "a raise still raises, its message kept: " .. tostring(err))
eq(Me.M.depth, 0, "  the nesting back to 0")

done("test_probe_memoire")
