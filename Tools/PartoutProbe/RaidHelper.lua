-- PartoutProbe, RaidHelper.lua: what the Raid-Helper import (#111, the
-- plan's section 9) needs from the client, measured before the parser is
-- written. One client, out of combat. Nothing is sent anywhere.
--
--   /fp steps partout raidhelper
--     R1  C_EncodingUtil.DeserializeJSON on made-up JSON: types, null, empty
--         tables, escapes, quoted and bare 18-digit ids, malformed text, and a
--         60 KB made-up export, timed (automatic)
--     R2  a long text in a multi-line EditBox (SetMaxLetters(0)): SetText's
--         ceiling (automatic), then a 60 KB paste through the clipboard, the
--         longest of the paste's own frames, and what a pasted | and accents become
--     R3  the owner's own Raid-Helper export pasted, decoded by the client,
--         read by shape only
--
-- NOTHING PASTED IS LOGGED OR SAVED: lengths, types, counts, timings and
-- comparisons only, never a name or an id. The made-up export's people are
-- invented ("Essai 001"). The boxes are emptied when the procedure leaves them.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local show = Probe.Show
local function say(msg) Probe:Say("raidhelper: " .. msg) end

local PIPE = "|"
local AE = "\195\164"                 -- a with a diaeresis, U+00E4
local WHEEL = "\226\153\191"          -- U+267F, a symbol a Discord name had
local EMOJI = "\240\159\152\128"      -- U+1F600
local BS = "\92"                      -- a backslash
local TARGET = 60 * 1024              -- bytes: the made-up export
local LIMITS = { 60 * 1024, 256 * 1024, 1024 * 1024 }
local EXCLUDED = { Absence = true, Bench = true, Late = true, Tentative = true }

local PASTE_FRAMES = 2                -- frames sampled after a change in the bottom box

local R = { win = nil, a = nil, b = nil, watch = false, maxGap = 0, changes = 0, after = 0, src = nil }

--------------------------------------------------------------------------------
-- Pure helpers (NS._test.raidhelper)
--------------------------------------------------------------------------------

local function hex(s)
    return (s:gsub(".", function(c) return string.format("%02x", c:byte()) end))
end

-- An EditBox stores a typed | as || (the porting guide, "Pipes in text").
local function escapePipes(s) return (s:gsub("|", "||")) end
local function unescapePipes(s) return (s:gsub("||", "|")) end

-- A made-up export in Raid-Helper's shape (read 2026-12-09), at least
-- `target` bytes. Invented people only; ids are 18 and 19 digits, quoted, as
-- the real one's are. The first three names carry an accent, a symbol and a
-- pipe. Returns the text and its signups ({ name, id }) in order.
local SPECS = {
    { "Shaman", "Restoration1", "Healers" }, { "Tank", "Protection", "Tanks" }, { "Mage", "Frost", "Ranged" },
    { "Tank", "Protection1", "Tanks" }, { "Rogue", "Combat", "Melee" }, { "Priest", "Holy", "Healers" },
    { "Tank", "Guardian", "Tanks" }, { "Paladin", "Holy1", "Healers" }, { "Hunter", "Beastmastery", "Ranged" },
}
local function makeExport(target)
    local head = { '{"id":"1100000000000000001","title":"Essai","displayTitle":"Essai",',
                   '"startTime":1765300000,"leaderId":"110000000000000002","advancedSettings":{' }
    for i = 1, 100 do
        head[#head + 1] = string.format('%s"setting_%03d":"%s"', i > 1 and "," or "", i, i % 2 == 0 and "true" or "none")
    end
    head[#head + 1] = '},"signUps":['
    local text = table.concat(head)
    local parts, signups, size = { text }, {}, #text
    local i = 0
    while size < target do
        i = i + 1
        local name = string.format("Essai %03d", i)
        if i == 1 then name = name .. " " .. AE end
        if i == 2 then name = name .. " " .. WHEEL end
        if i == 3 then name = name .. PIPE .. "Test" end
        -- 19 digits on odd rows, 18 on even ones, all distinct.
        local id = (i % 2 == 1) and string.format("1100000000000%06d", i) or string.format("110000000000%06d", i)
        local spec = SPECS[(i - 1) % #SPECS + 1]
        local cls = (i % 40 == 0) and "Absence" or spec[1]
        local row = string.format('%s{"name":"%s","userId":"%s","className":"%s","specName":"%s","roleName":"%s",'
            .. '"status":"primary","position":%d,"entryTime":%d,"id":%d,"classEmoteId":"%s","specEmoteId":"%s"}',
            i > 1 and "," or "", name, id, cls, spec[2], spec[3], i, 1765200000 + i, 300000000 + i,
            string.format("120000000000000%04d", i), string.format("13000000000000%04d", i))
        parts[#parts + 1] = row
        signups[#signups + 1] = { name = name, id = id }
        size = size + #row
    end
    parts[#parts + 1] = "]}"
    return table.concat(parts), signups
end

-- The ids written in the text, as quoted strings, and how many are bare numbers.
local function rawIds(text)
    local ids = {}
    for id in text:gmatch('"userId"%s*:%s*"(%d+)"') do ids[#ids + 1] = id end
    local bare = 0
    for _ in text:gmatch('"userId"%s*:%s*%d') do bare = bare + 1 end
    return ids, bare
end

local function decoder()
    return type(C_EncodingUtil) == "table" and C_EncodingUtil.DeserializeJSON or nil
end

-- Decode with `decode` (the client's, or a test's fake): { ok, value or error,
-- n = returns }, and the milliseconds it took.
local function decodeWith(decode, text)
    if type(decode) ~= "function" then return { false, "MISSING", n = 2 }, 0 end
    local t0 = debugprofilestop()
    local r = Probe.Pack(pcall(decode, text))
    return r, debugprofilestop() - t0
end

local function refused(r)
    if not r[1] then return true, "raised " .. show(r[2]) end
    if r.n < 2 or r[2] == nil then return true, "returned nil" end
    return false, "returned a " .. type(r[2])
end

-- A decoded export, by shape only: lines with key names, types and counts,
-- never a name or an id. `text` is the decoded text, for the id comparison.
local function analyze(text, v)
    local lines, pass = {}, true
    if type(v) ~= "table" then return false, { "not a table: " .. type(v) } end
    local top = {}
    for k, x in pairs(v) do top[#top + 1] = tostring(k) .. ":" .. type(x) end
    table.sort(top)
    lines[#lines + 1] = "top level " .. table.concat(top, " ")
    lines[#lines + 1] = "title " .. Probe.Shape(v.title)
    local su = v.signUps
    if type(su) ~= "table" then return false, lines end
    local fields, classes, specs, statuses = {}, {}, {}, {}
    local nonAscii, withPipe, excluded, n = 0, 0, 0, #su
    local decodedIds = {}
    for _, s in ipairs(su) do
        if type(s) == "table" then
            for k, x in pairs(s) do
                local key = tostring(k)
                fields[key] = fields[key] or {}
                local kind = type(x)
                if kind == "string" and x:match("^%d+$") then kind = "digits" .. #x end
                if kind == "number" then kind = "number" .. #string.format("%.0f", x) end
                fields[key][kind] = true
            end
            local cls = type(s.className) == "string" and s.className or "?"
            classes[cls] = (classes[cls] or 0) + 1
            if EXCLUDED[cls] then excluded = excluded + 1 end
            local spec = type(s.specName) == "string" and s.specName or "none"
            specs[spec] = (specs[spec] or 0) + 1
            local st = type(s.status) == "string" and s.status or "none"
            statuses[st] = (statuses[st] or 0) + 1
            if type(s.name) == "string" then
                if s.name:find("[\128-\255]") then nonAscii = nonAscii + 1 end
                if s.name:find("|", 1, true) then withPipe = withPipe + 1 end
            end
            decodedIds[#decodedIds + 1] = s.userId
        end
    end
    local function list(t)
        local out = {}
        for k, x in pairs(t) do
            if type(x) == "table" then
                local kinds = {}
                for kind in pairs(x) do kinds[#kinds + 1] = kind end
                table.sort(kinds)
                out[#out + 1] = k .. ":" .. table.concat(kinds, "/")
            else
                out[#out + 1] = k .. "=" .. x
            end
        end
        table.sort(out)
        return table.concat(out, " ")
    end
    lines[#lines + 1] = string.format("signUps %d (%d excluded by className); names: %d non-ASCII, %d with a pipe",
        n, excluded, nonAscii, withPipe)
    lines[#lines + 1] = "signup fields " .. list(fields)
    lines[#lines + 1] = "className " .. list(classes)
    lines[#lines + 1] = "specName " .. list(specs)
    lines[#lines + 1] = "status " .. list(statuses)
    -- Lossless ids: the decoded userIds are the text's quoted ones, digit for digit.
    local raw, bare = rawIds(text)
    local same = (#raw == #decodedIds)
    for i = 1, #raw do
        if decodedIds[i] ~= raw[i] then same = false end
    end
    lines[#lines + 1] = string.format("userId: %d quoted in the text, %d bare; decoded %d, %s", #raw, bare,
        #decodedIds, same and "every one equal, as a string" or "NOT the same")
    pass = pass and same and bare == 0
    return pass, lines
end

--------------------------------------------------------------------------------
-- R1: the decoder on made-up JSON
--------------------------------------------------------------------------------

-- Each case: name, JSON, and fn(value) -> as expected?, detail. A case with
-- `bad = true` must be refused (a raise or nil), never half read.
local CASES = {
    { "object", [[{"s":"x","n":1,"f":1.5,"t":true,"z":false,"arr":[10,20,30],"o":{"k":"v"},"nul":null}]],
      function(v)
          local ok = v.s == "x" and v.n == 1 and v.f == 1.5 and v.t == true and v.z == false
              and type(v.arr) == "table" and #v.arr == 3 and v.arr[1] == 10 and v.arr[3] == 30
              and type(v.o) == "table" and v.o.k == "v"
          return ok, "null -> " .. type(v.nul) .. (v.nul ~= nil and (" " .. show(v.nul)) or "")
              .. ", key kept " .. show(rawget(v, "nul") ~= nil) .. ", arrays 1-based " .. show(v.arr[1] == 10)
      end },
    { "array", [=[[1,"a",null,3]]=],
      function(v)
          return type(v) == "table" and v[1] == 1 and v[2] == "a",
              "#v " .. show(#v) .. ", [3] " .. type(v[3]) .. ", [4] " .. show(v[4])
      end },
    { "empty", [[{"a":[],"b":{}}]],
      function(v)
          return type(v.a) == "table" and type(v.b) == "table",
              "[] " .. type(v.a) .. " empty " .. show(type(v.a) == "table" and next(v.a) == nil)
              .. ", {} " .. type(v.b) .. ", metatables " .. show(getmetatable(v.a) ~= nil) .. "/" .. show(getmetatable(v.b) ~= nil)
      end },
    -- The \u escapes are built from BS so no editor turns them into the
    -- characters themselves (one did, Codex on #130).
    { "escapes", [[{"q":"a\"b","bs":"a\\b","sl":"a\/b","nl":"a\nb","tab":"a\tb","u":"]] .. BS .. [[u00e4","em":"]]
        .. BS .. [[ud83d]] .. BS .. [[ude00"}]],
      function(v)
          local want = { q = 'a"b', bs = "a\\b", sl = "a/b", nl = "a\nb", tab = "a\tb", u = AE, em = EMOJI }
          local all, out = true, {}
          for _, k in ipairs({ "q", "bs", "sl", "nl", "tab", "u", "em" }) do
              local good = v[k] == want[k]
              all = all and good
              out[#out + 1] = k .. (good and " ok" or (" got " .. (type(v[k]) == "string" and hex(v[k]) or type(v[k]))))
          end
          return all, table.concat(out, ", ")
      end },
    { "lone surrogate", [[{"x":"]] .. BS .. [[ud83d"}]],
      function(v) return true, "x " .. (type(v.x) == "string" and hex(v.x) or type(v.x)) end },
    { "raw UTF-8 and a pipe", '{"x":"' .. AE .. WHEEL .. PIPE .. '"}',
      function(v) return v.x == AE .. WHEEL .. PIPE, "x " .. (type(v.x) == "string" and hex(v.x) or type(v.x)) end },
    { "quoted ids", [[{"a":"123456789012345678","b":"123456789012345679"}]],
      function(v)
          return v.a == "123456789012345678" and v.b == "123456789012345679",
              "types " .. type(v.a) .. "/" .. type(v.b) .. ", equal to each other " .. show(v.a == v.b)
      end },
    { "bare ids", [[{"a":123456789012345678,"b":123456789012345679}]],
      function(v)
          local f = function(x) return type(x) == "number" and string.format("%.0f", x) or show(x) end
          return true, "types " .. type(v.a) .. "/" .. type(v.b) .. ", equal to each other " .. show(v.a == v.b)
              .. ", read back " .. f(v.a) .. " / " .. f(v.b)
      end },
    { "9 digits", [[{"id":123456789}]],
      function(v) return v.id == 123456789, "id " .. type(v.id) .. " " .. show(v.id) end },
    { "duplicate keys", [[{"a":1,"a":2}]],
      function(v) return true, "a " .. show(v.a) end },
    { "deep", string.rep("[", 200) .. string.rep("]", 200),
      function(v) return type(v) == "table", "200 levels: " .. type(v) end },
    { "cut short", [[{"a":]], bad = true },
    { "trailing text", [[{"a":1} x]], bad = true },
    { "trailing comma", [[{"a":1,}]], bad = true },
    { "single quotes", [[{'a':1}]], bad = true },
    { "plain names", "Essai Un\nEssai Deux", bad = true },
    { "empty text", "", bad = true },
}

local function runCase(decode, c)
    local r, ms = decodeWith(decode, c[2])
    if c.bad then
        local good, how = refused(r)
        return good, string.format("%s: %s%s", c[1], how, good and "" or " (EXPECTED A REFUSAL)")
    end
    if not r[1] then return false, c[1] .. ": RAISED " .. show(r[2]) end
    if r[2] == nil then return false, c[1] .. ": returned nil" end
    local ok, good, detail = pcall(c[3], r[2])
    if not ok then return false, c[1] .. ": the case's check failed: " .. show(good) end
    return good, string.format("%s: %s; %s (%.1f ms)", c[1], good and "as expected" or "NOT AS EXPECTED", detail, ms)
end

local function runDecoder(decode)
    local results, expected, failedMust = {}, 0, {}
    for _, c in ipairs(CASES) do
        local good, line = runCase(decode, c)
        say("R1 " .. line)
        results[#results + 1] = line
        if good then expected = expected + 1 end
        if not good and (c.bad or c[1] == "quoted ids" or c[1] == "object" or c[1] == "escapes") then
            failedMust[#failedMust + 1] = c[1]
        end
    end
    -- The made-up export: timed, and its ids and names kept.
    local text, signups = makeExport(TARGET)
    local r, ms = decodeWith(decode, text)
    local bigOk = false
    if r[1] and type(r[2]) == "table" and type(r[2].signUps) == "table" then
        local su = r[2].signUps
        local idsSame, namesSame = #su == #signups, #su == #signups
        for i, s in ipairs(signups) do
            if not su[i] or su[i].userId ~= s.id then idsSame = false end
            if not su[i] or su[i].name ~= s.name then namesSame = false end
        end
        bigOk = idsSame and namesSame
        say(string.format("R1 made-up export: %d bytes, %d signups decoded in %.1f ms; ids %s, names %s", #text,
            #su, ms, idsSame and "all equal" or "NOT equal", namesSame and "all equal" or "NOT equal"))
    else
        say(string.format("R1 made-up export: %d bytes NOT decoded (%s, %.1f ms)", #text,
            r[1] and type(r[2]) or ("raised " .. show(r[2])), ms))
        failedMust[#failedMust + 1] = "export"
    end
    return #failedMust == 0 and bigOk, string.format("%d of %d cases as expected%s; the 60 KB export %s",
        expected, #CASES, #failedMust > 0 and (", must-pass failed: " .. table.concat(failedMust, ", ")) or "",
        bigOk and "decoded losslessly" or "NOT decoded losslessly")
end

--------------------------------------------------------------------------------
-- R2, R3: the window and its two boxes
--------------------------------------------------------------------------------

local function box(parent, y)
    local sf = CreateFrame("ScrollFrame", nil, parent)
    sf:SetPoint("TOPLEFT", 12, y)
    sf:SetSize(556, 130)
    local bg = sf:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.6)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetFontObject(ChatFontNormal)
    eb:SetWidth(540)
    eb:SetHeight(130)
    eb:SetMaxLetters(0)
    eb:SetScript("OnEscapePressed", eb.ClearFocus)
    sf:SetScrollChild(eb)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
        local v = self:GetVerticalScroll() - delta * 40
        self:SetVerticalScroll(math.max(0, math.min(v, self:GetVerticalScrollRange())))
    end)
    sf:EnableMouse(true)
    sf:SetScript("OnMouseDown", function() eb:SetFocus() end)
    return eb
end

local function window()
    if R.win then R.win:Show(); return R.win end
    local w = CreateFrame("Frame", nil, UIParent)
    w:SetSize(580, 330)
    w:SetPoint("TOP", 0, -80)
    w:SetFrameStrata("DIALOG")
    w:SetMovable(true)
    w:EnableMouse(true)
    w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart", w.StartMoving)
    w:SetScript("OnDragStop", w.StopMovingOrSizing)
    local bg = w:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.08, 0.08, 0.1, 0.95)
    local title = w:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -8)
    title:SetText("PartoutProbe: Raid-Helper paste (top: copy from; bottom: paste into)")
    R.a = box(w, -30)
    R.b = box(w, -180)
    -- The paste's frames only (Codex on #130): a typed or pasted change arms
    -- the next PASTE_FRAMES frames, whose intervals include its handling and
    -- the new text's first draw. A stall while the owner copies or waits
    -- isn't counted.
    R.b:SetScript("OnTextChanged", function(_, userInput)
        if R.watch and userInput then
            R.changes = R.changes + 1
            R.after = PASTE_FRAMES
        end
    end)
    w:SetScript("OnUpdate", function(_, elapsed)
        if R.after > 0 then
            R.after = R.after - 1
            if elapsed > R.maxGap then R.maxGap = elapsed end
        end
    end)
    R.win = w
    return w
end

local function closeWindow()
    R.watch = false
    if R.win then
        R.a:SetText("")
        R.b:SetText("")
        R.a:ClearFocus()
        R.b:ClearFocus()
        R.win:Hide()
    end
    R.src = nil
end

local function watch()
    R.watch, R.maxGap, R.changes, R.after = true, 0, 0, 0
end

-- R2a: SetText's ceiling, no owner action.
local function measureLimits()
    window()
    local fresh = CreateFrame("EditBox", nil, R.win)
    say("R2 a new EditBox's GetMaxLetters " .. show(fresh:GetMaxLetters()) .. ", GetMaxBytes " .. show(fresh:GetMaxBytes())
        .. "; ours after SetMaxLetters(0): " .. show(R.a:GetMaxLetters()))
    fresh:Hide()
    local all = true
    for _, n in ipairs(LIMITS) do
        local s = string.rep("abcdefghi\n", math.floor(n / 10))
        local t0 = debugprofilestop()
        R.a:SetText(s)
        local t1 = debugprofilestop()
        local back = R.a:GetText()
        local t2 = debugprofilestop()
        local kept = back == s
        all = all and kept
        say(string.format("R2 SetText %d bytes: %.1f ms; GetText %.1f ms, %d bytes back, letters %s, %s", #s, t1 - t0,
            t2 - t1, #back, show(R.a:GetNumLetters()), kept and "all kept" or "NOT all kept"))
    end
    R.a:SetText("")
    return all, all and "every size kept whole" or "a size was cut (see the log)"
end

-- R2b: the 60 KB made-up export, ready to copy from the top box.
local function preparePaste()
    window()
    R.src = (makeExport(TARGET))
    local escaped = escapePipes(R.src)
    R.a:SetText(escaped)
    R.b:SetText("")
    say(string.format("R2 the top box holds the made-up export, %d bytes (%d with its pipe doubled), read back %s",
        #R.src, #escaped, R.a:GetText() == escaped and "as set" or "CHANGED"))
    R.a:SetFocus()
    R.a:HighlightText()
    watch()
    return true
end

local function pasteResult()
    R.watch = false
    local t0 = debugprofilestop()
    local got = R.b:GetText()
    local ms = debugprofilestop() - t0
    local src = R.src or ""
    local how = got == src and "the source as is"
        or got == escapePipes(src) and "the source with its pipe doubled"
        or unescapePipes(got) == src and "the source once || is read as |"
        or "NEITHER"
    local r, dms = decodeWith(decoder(), unescapePipes(got))
    local decoded = r[1] and type(r[2]) == "table" and type(r[2].signUps) == "table"
    local line = string.format("R2 pasted %d bytes (source %d): %s; GetText %.1f ms; %d typing events; longest of the paste's frames %.0f ms; decoded %s (%.1f ms)",
        #got, #src, how, ms, R.changes, R.maxGap * 1000, decoded and "yes" or "NO", dms)
    say(line)
    return #got > 0 and how ~= "NEITHER" and decoded, line
end

-- R2c: a pipe and an accent copied from outside the game. Only the expected
-- sample is named; anything else (an export still on the clipboard, say) is
-- logged as counts, never its text (Codex on #130).
local OUTSIDE = "a|b " .. AE
local function classifyOutside(got)
    local s = got:match("^%s*(.-)%s*$")
    if s == OUTSIDE then return true, "the sample as is: a pasted | stays one |" end
    if s == escapePipes(OUTSIDE) then return true, "the sample with its | doubled: a pasted | is stored as ||, as a typed one" end
    local pipes, doubled = 0, 0
    for _ in s:gmatch("|") do pipes = pipes + 1 end
    for _ in s:gmatch("||") do doubled = doubled + 1 end
    return false, string.format("NOT the sample: %d bytes, %d pipes, %d \"||\"", #s, pipes, doubled)
end
local function outsideResult()
    local ok, how = classifyOutside(R.b:GetText())
    local line = "R2 from outside: " .. how
    say(line)
    return ok, line
end

-- R3: the owner's export, by shape only.
local function exportResult()
    R.watch = false
    local t0 = debugprofilestop()
    local got = R.b:GetText()
    local ms = debugprofilestop() - t0
    local doubled = 0
    for _ in got:gmatch("||") do doubled = doubled + 1 end
    local text = unescapePipes(got)
    say(string.format("R3 pasted %d bytes, %d \"||\"; GetText %.1f ms; %d typing events; longest of the paste's frames %.0f ms",
        #got, doubled, ms, R.changes, R.maxGap * 1000))
    local r, dms = decodeWith(decoder(), text)
    if not r[1] or type(r[2]) ~= "table" then
        -- Never the decoder's message: it may quote the pasted text (Codex on #130).
        local line = "R3 NOT decoded: " .. (r[1] and ("returned " .. type(r[2])) or "it raised")
            .. string.format(" (%.1f ms)", dms)
        say(line)
        return false, line
    end
    say(string.format("R3 decoded in %.1f ms", dms))
    local pass, lines = analyze(text, r[2])
    for _, l in ipairs(lines) do say("R3 " .. l) end
    return pass, lines[#lines]
end

local function leaveClosing(outcome)
    if outcome == "stopped" then closeWindow() end
end

Probe:Steps("raidhelper", {
    title = "The Raid-Helper paste and the client's JSON reader (#111)",
    rev = 2,
    { text = "Out of combat. Testing the client's JSON reader on made-up text (a moment's freeze is possible).",
      auto = true,
      run = function() return true end,
      check = function() return runDecoder(decoder()) end },
    { text = "Testing how much text a box keeps (up to 1 MB; a short freeze is possible).",
      auto = true,
      run = function() return true end,
      check = measureLimits,
      leave = leaveClosing },
    { text = "A window opened with two boxes. The top box's text is selected (60 KB, made up).\n1. Press Ctrl+C.\n2. Click in the bottom box and press Ctrl+V.\n3. Wait until the game answers again, then press Next.",
      when = preparePaste,
      check = pasteResult,
      leave = function(outcome)
          R.watch = false
          if outcome == "stopped" then closeWindow() elseif R.win then R.a:SetText(""); R.b:SetText("") end
      end },
    { text = "Outside the game (Notepad, say), type  a|b " .. AE .. "  and copy it.\nBack in the game, click in the bottom box (now empty) and press Ctrl+V. Then press Next.",
      when = function() window(); R.b:SetText(""); return true end,
      check = outsideResult,
      leave = function(outcome)
          if outcome == "stopped" then closeWindow() elseif R.win then R.b:SetText("") end
      end },
    { text = "Copy a Raid-Helper export: the event page's JSON in your browser, or the saved file opened in Notepad (Ctrl+A, then Ctrl+C).\nClick in the bottom box and press Ctrl+V. Wait until the game answers again, then press Next.\nOnly its shape is recorded: no name, no id.",
      when = function() window(); R.b:SetText(""); watch(); return true end,
      check = exportResult,
      leave = function() closeWindow() end },
    { text = "Type /reload to save the results.", reload = true },
})

NS._test = NS._test or {}
NS._test.raidhelper = { makeExport = makeExport, rawIds = rawIds, analyze = analyze, runDecoder = runDecoder,
                        escapePipes = escapePipes, unescapePipes = unescapePipes, refused = refused,
                        decodeWith = decodeWith, R = R, TARGET = TARGET, CASES = CASES,
                        classifyOutside = classifyOutside, exportResult = exportResult, window = window }
