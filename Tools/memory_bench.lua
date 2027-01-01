-- Desktop Lua 5.1 only, from the repo root. No client, SavedVariables or writes.
--   lua Tools\memory_bench.lua [path to the optional Armory pack's Data.lua]
-- See docs/MEMORY-AUDIT.md for the workload and limits of these measurements.
local function sample(label, run)
    collectgarbage("collect")
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    local n = run()
    local gross = collectgarbage("count") - before
    collectgarbage("restart")
    collectgarbage("collect")
    collectgarbage("collect")
    local delta = collectgarbage("count") - before
    print(string.format("%-28s %10.1f %10.1f  %s", label, gross, delta, n or ""))
end

strmatch, time = string.match, os.time
C_Timer = { After = function() end }
dofile("Libs/LibStub/LibStub.lua")
dofile((os.getenv("LIBFOREVERRECIPES") or "../LibForeverRecipes") .. "/LibForeverRecipes.lua")
local lib = LibStub:GetLibrary("LibForeverRecipes-1.0")
dofile("Directory.lua")
dofile("Crafters.lua")
dofile("CraftersData.lua")
local PP = ParsePartout

-- Stable numbers for the tree's symbolic names. All items take the same
-- three-node path. No attempt to model the client's item cache or frames.
Enum = setmetatable({}, { __index = function(t, k)
    local nextId = 100
    t[k] = setmetatable({}, { __index = function(list, name)
        nextId = nextId + 1
        list[name] = nextId
        return nextId
    end })
    return t[k]
end })
local class, sub = Enum.ItemClass.Armor, Enum.ItemArmorSubclass.Cloth
local function name(i) return "Item " .. i end
local function noop() end
C_Item = { GetItemInfoInstant = function(i) return i, "", "", "INVTYPE_ROBE", 1, class, sub end,
           GetItemNameByID = name, GetItemCount = function() return 0 end }
C_Spell = { GetSpellName = name }
function CreateFrame() return { SetScript = noop, UnregisterAllEvents = noop } end

local data, model, rows = { chars = {}, built = os.time() }, { personOf = {} }, {}
PP.db = {}
PP.API = { IsSecret = noop, RegisterEvents = noop, PlayerGuid = noop, Fail = error,
           InCombat = noop, ItemLink = noop }
PP.Armory = { TTL = 30 * 86400, Data = function() if PP.db.armory ~= false then return data end end,
              IdOf = function(i) return i end, Drop = noop, Shown = noop }
PP.Roster = { Model = function() return model end, ByGuid = function(i) return rows[i] end, OnChange = noop }
PP.CraftersTab = { IsShown = noop, Toggled = noop }
dofile("CraftersLive.lua")
local live = PP.CraftersLive
print(_VERSION, "LibForeverRecipes r" .. lib:Revision(), arg[1] and "pack recipes" or "synthetic recipes")
print(string.format("%-28s %10s %10s  %s", "Workload", "Gross KiB", "Delta KiB", "Result"))
sample("Cold UI catalogue + tree", function() return #live.Tree().cat.rows end)
sample("Warm UI catalogue + tree", function() return #live.Tree().cat.rows end)

local pairsN = 0
local function add(p)
    local i = #rows + 1
    for _, prof in ipairs(p) do pairsN = pairsN + #prof[4] end
    data.chars[i] = { p = p }
    rows[i] = { name = "Person " .. i, guid = i, online = i % 5 == 0, offline = i % 5 ~= 0 }
    model.personOf[i] = { main = rows[i], alts = {} }
end
if arg[1] then
    -- Only the numeric professions from Tools/armory_pack.py:data_lua.
    -- Never execute the pack, copy character IDs, or print character information.
    for line in io.lines(arg[1]) do
        if line:match("^%s*%[%d+%] = { p = {") then
            local p = {}
            for id, skill, cap, spells in line:gmatch("{ (%d+), (%d+), (%d+), { ([%d, ]*)}") do
                local list = {}
                for spell in spells:gmatch("%d+") do list[#list + 1] = tonumber(spell) end
                p[#p + 1] = { tonumber(id), tonumber(skill), tonumber(cap), list }
            end
            add(p)
        end
    end
    assert(pairsN > 0, "No recipes found. Check the pack format and Data.lua path.")
else
    local cat = live.Catalogue()
    for i = 1, 532 do
        local list = {}
        for j = 1, 88 do list[j] = cat.rows[((i - 1) * 88 + j - 1) % #cat.rows + 1].spells[1] end
        add({ { 164, 300, 300, list } })
    end
end
print(string.format("%d simulated people, %d character/recipe pairs", #rows, pairsN))
sample("Build index", function() live.Index() end)
sample("All items, load names", function() return #live.Rows({}) end)
sample("All items, names cached", function() return #live.Rows({}) end)
local function known() return #live.Rows({ known = true }) end
sample("Known, cold counts", known)
sample("Known, warm counts", known)
for i = 1, 4 do
    sample("Known after change " .. i, function()
        live.Changed("roster")
        return known()
    end)
end
sample("Armory off, check index", function()
    PP.db.armory = false
    live.Changed("pack")
    return live.Index() and "available" or "unavailable"
end)
sample("Crafters off, no widgets", function()
    PP.db.crafters = false
    live.Toggled()
end)

-- Start again from a released catalogue. Only call the command's local
-- preparation step. The simulated client cannot send or receive messages.
PP.db.crafters, PP.db.armory = true, true
dofile("CraftersAsk.lua")
local cmd = PP.CraftersAsk.Command()
local place, calls = PP.CraftersData.Place, 0
PP.CraftersData.Place = function(...)
    calls = calls + 1
    return place(...)
end
sample("Craft chat, cold prepare", function()
    cmd.prepare("i118")
    return calls .. " placements"
end)
