-- Tools/memory_bench.lua still runs on the code as it is (docs/MEMORY-AUDIT.md):
-- its stand-ins are its own, so a new dependency breaks it and nothing else.
-- Its figures aren't judged here, but for what a question in chat must not do.
local base = {}
for k in pairs(_G) do base[k] = true end
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local lines, realPrint = {}, print
print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    lines[#lines + 1] = table.concat(parts, " ")
end
-- Run as from a shell: none of the stubs' globals, which would hide one missing there.
local stubs, strict, args = {}, getmetatable(_G), arg
for k, v in pairs(_G) do if not base[k] then stubs[k] = v end end
for k in pairs(stubs) do _G[k] = nil end
setmetatable(_G, nil)
arg = {}
local ok, err = pcall(dofile, "Tools/memory_bench.lua")
for k, v in pairs(stubs) do _G[k] = v end
setmetatable(_G, strict)
print, arg = realPrint, args
check(ok, "the benchmark runs to its end: " .. tostring(err))
check((lines[#lines] or ""):find("0 placements", 1, true) ~= nil, "  a question in chat places nothing: " .. tostring(lines[#lines]))

done("test_memory_bench")
