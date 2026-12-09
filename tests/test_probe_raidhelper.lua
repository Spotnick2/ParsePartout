-- PartoutProbe's raidhelper procedure (Tools/PartoutProbe/RaidHelper.lua,
-- #111): the made-up export, the decoder cases' verdicts with a fake decoder,
-- and the shape reader, which must never log a name or an id. Runs locally
-- only (ForeverProbe is private; CI skips it).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

rawset(_G, "debugprofilestop", function() return os.clock() * 1000 end)
rawset(_G, "ChatFontNormal", rawget(_G, "ChatFontNormal") or {})   -- a font object of the client's Fonts.xml

WoW.reset({ releaseNames = true })
ParsePartout, ParsePartoutDB = nil, nil
loadAddon()
loadForeverProbe()
local P = loadPartoutProbe()
newChat()
local RH = P.raidhelper
check(RH ~= nil, "RaidHelper.lua loads with the probe (its TOC line)")

-- The made-up export: 60 KB, Raid-Helper's shape, quoted ids of 18 and 19 digits.
local text, signups = RH.makeExport(RH.TARGET)
check(#text >= RH.TARGET, "the made-up export is at least 60 KB (" .. #text .. ")")
local ids, bare = RH.rawIds(text)
eq(#ids, #signups, "  every signup's id is quoted in the text")
eq(bare, 0, "  none is bare")
local distinct, lens, nd = {}, {}, 0
for i, id in ipairs(ids) do
    if not distinct[id] then nd = nd + 1 end
    distinct[id] = true
    lens[#id] = true
    if id ~= signups[i].id then check(false, "  the text's ids are the signups' ids, in order") end
end
eq(nd, #ids, "  all distinct")
check(lens[18] and lens[19], "  of 18 and 19 digits")
check(text:find("|", 1, true) and text:find("\195\164", 1, true) and text:find("\226\153\191", 1, true),
    "  its names carry a pipe, an accent and a symbol")
eq(#(RH.rawIds('{"userId":123456789012345678}')), 0, "a bare id isn't read as a quoted one")
eq(select(2, RH.rawIds('{"userId":123456789012345678}')), 1, "  and is counted as bare")

-- An EditBox's || is one pipe.
eq(RH.unescapePipes("a||b"), "a|b", "a box's || reads as one pipe")
eq(RH.unescapePipes(RH.escapePipes("a|b||c")), "a|b||c", "  doubling then reading gives the text back")

-- The decoder's cases: a malformed text must be refused, never half read.
local okNone, sumNone = RH.runDecoder(nil)
check(not okNone, "no decoder fails R1: " .. sumNone)
local okRaise, sumRaise = RH.runDecoder(function() error("refused", 0) end)
check(not okRaise, "a decoder that raises on everything fails R1")
check(sumRaise:find("^6 of 17 cases"), "  only its six refusals are as expected: " .. sumRaise)
local okHalf, sumHalf = RH.runDecoder(function() return {} end)
check(not okHalf, "a decoder that returns a table for malformed text fails R1")
check(sumHalf:find("cut short") and sumHalf:find("plain names"), "  and names the cases it half read: " .. sumHalf)
local good, how = RH.refused({ true, nil, n = 2 })
check(good and how == "returned nil", "a nil return is a refusal")

-- The shape reader, on a decode of the made-up export (the tests have no JSON
-- decoder: the table is built from the signups).
local function decoded()
    local v = { title = "Essai", signUps = {} }
    for i, s in ipairs(signups) do
        v.signUps[i] = { name = s.name, userId = s.id, className = (i == 2) and "Absence" or "Tank",
                         specName = "Protection1", status = "primary", position = i }
    end
    return v
end
local okA, lines = RH.analyze(text, decoded())
check(okA, "a lossless decode passes the shape reader")
local all = table.concat(lines, "\n")
check(not all:find("Essai 0", 1, true), "  its lines hold no name")
for _, s in ipairs(signups) do
    if all:find(s.id, 1, true) then check(false, "  its lines hold no id") break end
end
check(all:find("1 excluded by className", 1, true), "  it counts the excluded by className")
check(all:find("names: 2 non-ASCII, 1 with a pipe", 1, true), "  and the names' accents and pipes, as counts")
check(all:find("userId:digits18/digits19", 1, true), "  the ids' kind, by digit count")
check(all:find("every one equal, as a string", 1, true), "  the ids compared with the text's, digit for digit")

local v = decoded()
v.signUps[5].userId = "1"
check(not RH.analyze(text, v), "an id that changed in the decode fails it")
v = decoded()
v.signUps[5].userId = tonumber(signups[5].id)
check(not RH.analyze(text, v), "  so does an id decoded as a number")
check(not RH.analyze((text:gsub('"userId":"(%d+)"', '"userId":%1', 1)), decoded()), "  and a bare id in the text")
-- A bare id fails it even when every quoted one matches (the first signup's
-- id bare, and the decode without it).
v = decoded()
table.remove(v.signUps, 1)
local bareText = text:gsub('"userId":"(%d+)"', '"userId":%1', 1)
check(not RH.analyze(bareText, v), "  even when every quoted id matches")
check(not RH.analyze(text, "x"), "a decode that isn't a table fails it")

-- The escapes case feeds the decoder JSON escapes, not the characters (Codex on #130).
local esc
for _, c in ipairs(RH.CASES) do if c[1] == "escapes" then esc = c[2] end end
check(esc:find("\\u00e4", 1, true) and esc:find("\\ud83d\\ude00", 1, true), "the escapes case holds \\u00e4 and a surrogate pair")
check(not esc:find("[\128-\255]"), "  and no character beyond ASCII")

-- R2c names only the expected sample; anything else is counts (Codex on #130).
local okS, howS = RH.classifyOutside("a|b \195\164\r\n")
check(okS and howS:find("as is", 1, true), "the sample pasted as is is named so")
local okD, howD = RH.classifyOutside("a||b \195\164")
check(okD and howD:find("doubled", 1, true), "  with its pipe doubled, too")
local okX, howX = RH.classifyOutside(text)
check(not okX, "an export still on the clipboard fails the step")
check(not howX:find("Essai", 1, true) and not howX:find(signups[1].id, 1, true), "  and its line holds no name and no id")

-- R3 never logs the decoder's message, which may quote the paste (Codex on #130).
local secret = "Essai 077 " .. signups[7].id
local savedEU = rawget(_G, "C_EncodingUtil")
rawset(_G, "C_EncodingUtil", { DeserializeJSON = function() error("bad JSON near " .. secret, 0) end })
RH.R.b = { GetText = function() return '{"name":"' .. secret .. '"' end }
local okR, lineR = RH.exportResult()
check(not okR and lineR:find("it raised", 1, true), "an export the decoder refuses fails R3")
local logged = table.concat(PartoutProbeDB.log, "\n")
check(not logged:find(secret, 1, true), "  and neither the log nor the step holds the decoder's message")
check(not lineR:find(secret, 1, true), "  (the step's line)")
rawset(_G, "C_EncodingUtil", savedEU)

-- The paste's frames: only the frames right after a change in the bottom box count.
RH.R.b = nil
local okW, w = pcall(RH.window)
check(okW, "the window builds: " .. tostring(w))
if okW then
    local onUpdate, onChanged = w:GetScript("OnUpdate"), RH.R.b:GetScript("OnTextChanged")
    RH.R.watch, RH.R.maxGap, RH.R.changes, RH.R.after = true, 0, 0, 0
    onUpdate(w, 3.0)                            -- the owner waiting: not the paste
    eq(RH.R.maxGap, 0, "a long frame before the paste isn't counted")
    onChanged(RH.R.b, true)
    onUpdate(w, 0.4)
    onUpdate(w, 0.2)
    onUpdate(w, 2.5)                            -- after the paste's frames
    eq(RH.R.maxGap, 0.4, "  the longest of the two frames after the paste is")
    eq(RH.R.changes, 1, "  one typing event")
    onChanged(RH.R.b, false)
    onUpdate(w, 0.9)
    eq(RH.R.maxGap, 0.4, "  a change from code arms nothing")
end

eq(#newChat(), 0, "nothing in chat")
done("test_probe_raidhelper")
