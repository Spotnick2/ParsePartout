-- Wire.lua: ParsePartout's addon messages as text. Pure: no client call,
-- loaded with every global forbidden in its tests.
--
-- One message = one line: PP1 <TAB> KIND <TAB> field <TAB> field ...
-- Fields escape "%", tab, newline, carriage return and "|" as %XX, so any
-- text crosses intact and nothing received can open a chat escape. The whole
-- line is counted in BYTES against the 255-byte limit: a 256-byte send
-- succeeds and arrives cut (porting guide, measured on 70790), so a message
-- that doesn't fit is never sent.
--
-- The prefix and this format are the guild transport every later feature
-- shares (docs/PLAN.md, "Protocol"; #3, #4).

ParsePartout = ParsePartout or {}
local Wire = {}
ParsePartout.Wire = Wire

Wire.PREFIX = "ParsePartout"
Wire.MAGIC = "PP1"
Wire.MAX_BYTES = 255

local function esc(s)
    return (s:gsub("[%%\t\n\r|]", function(c) return string.format("%%%02X", c:byte()) end))
end
local function unesc(s)
    return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end
Wire.Esc, Wire.Unesc = esc, unesc

local function encodeList(kind, list, n)
    if type(kind) ~= "string" or not kind:find("^%u%u?%u?%u?$") then return nil, "kind" end
    local parts = { Wire.MAGIC, kind }
    for i = 1, n do
        local v = list[i]
        local t = type(v)
        if t ~= "string" and t ~= "number" then return nil, "field " .. i end
        parts[#parts + 1] = esc(tostring(v))
    end
    local line = table.concat(parts, "\t")
    if #line > Wire.MAX_BYTES then return nil, "too long" end
    return line
end

-- The line for a message, or nil and why. `kind` is one to four capitals.
function Wire.Encode(kind, ...)
    return encodeList(kind, { ... }, select("#", ...))
end

-- The text's characters, each with the combining accents that follow it
-- (U+0300-U+036F: CC 80 to CD AF), so a cut never leaves an "e" without the
-- accent it was typed with. Explicit byte ranges, never %a or %s: their
-- meaning follows the C locale, and under a Latin-1 one %s matches 0xA0,
-- the second byte of "à" (C3 A0).
local CHAR = "[%z\1-\127\192-\247][\128-\191]*"
local function isCombining(ch)
    local b1, b2 = ch:byte(1, 2)
    return #ch == 2 and ((b1 == 0xCC and b2 >= 0x80) or (b1 == 0xCD and b2 <= 0xAF))
end
function Wire.Graphemes(s)
    local out = {}
    for ch in s:gmatch(CHAR) do
        if isCombining(ch) and #out > 0 then out[#out] = out[#out] .. ch else out[#out + 1] = ch end
    end
    return out
end

-- Like Encode, but the LAST field is cut to what fits in MAX_BYTES once
-- escaped ("%" and "|" count 3), never inside a character nor between a
-- letter and its accent. nil, "too long" when the other fields alone don't fit.
function Wire.EncodeFit(kind, ...)
    local n = select("#", ...)
    if n == 0 then return encodeList(kind, {}, 0) end
    local args = { ... }
    local last = args[n]
    if type(last) ~= "string" and type(last) ~= "number" then return nil, "field " .. n end
    args[n] = ""
    local head, why = encodeList(kind, args, n)
    if not head then return nil, why end
    local room = Wire.MAX_BYTES - #head
    local kept = {}
    for _, g in ipairs(Wire.Graphemes(tostring(last))) do
        local e = esc(g)
        if #e > room then break end
        room = room - #e
        kept[#kept + 1] = g
    end
    args[n] = table.concat(kept)
    return encodeList(kind, args, n)
end

-- Its kind and fields (unescaped strings); nil when it isn't one of ours.
function Wire.Decode(text)
    if type(text) ~= "string" or #text > Wire.MAX_BYTES then return nil end
    local fields = {}
    for f in (text .. "\t"):gmatch("([^\t]*)\t") do fields[#fields + 1] = f end
    if fields[1] ~= Wire.MAGIC or not (fields[2] or ""):find("^%u%u?%u?%u?$") then return nil end
    local out = {}
    for i = 3, #fields do out[#out + 1] = unesc(fields[i]) end
    return fields[2], out
end

return Wire
