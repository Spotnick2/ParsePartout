-- ChatMains.lua: a guildmate's main after their name when they speak on an
-- alt (#63, step E of #5, docs/MAINS-IN-CHAT.md). The core, pure: which
-- main a sender shows (section 2), the name with it, the presence lines'
-- patterns and their rewrite (section 3). ChatMainsLive.lua puts it in chat.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local ChatMains = {}
PP.ChatMains = ChatMains

-- The formats (section 2), the first the default.
ChatMains.FORMATS = { "first", "full", "short" }
local FORMAT = { first = true, full = true, short = true }
function ChatMains.Format(v) return FORMAT[v] and v or "first" end

-- The chat lines with a sender the filter decorates (section 3). Emotes have
-- no brackets, a Battle.net line names an account: never.
ChatMains.EVENTS = {
    CHAT_MSG_GUILD = true, CHAT_MSG_OFFICER = true, CHAT_MSG_WHISPER = true, CHAT_MSG_WHISPER_INFORM = true,
    CHAT_MSG_PARTY = true, CHAT_MSG_PARTY_LEADER = true, CHAT_MSG_RAID = true, CHAT_MSG_RAID_LEADER = true,
    CHAT_MSG_RAID_WARNING = true, CHAT_MSG_INSTANCE_CHAT = true, CHAT_MSG_INSTANCE_CHAT_LEADER = true,
    CHAT_MSG_SAY = true, CHAT_MSG_YELL = true, CHAT_MSG_CHANNEL = true,
}
-- ...and with the scope « Guilde et officiers seulement ».
ChatMains.GUILD_EVENTS = { CHAT_MSG_GUILD = true, CHAT_MSG_OFFICER = true }

-- The main a sender shows, or nil (section 2): only an alt on a sure link
-- (an addon household or an explicit note), never a guess, never a person
-- whose root is itself unlinked, never the player.
function ChatMains.MainOf(model, guid, selfGuid)
    if type(model) ~= "table" or type(guid) ~= "string" or guid == selfGuid then return nil end
    local c = model.charOf and model.charOf[guid]
    local p = model.personOf and model.personOf[guid]
    if not c or not p or c == p.main or c.linkGuess or p.unlinked then return nil end
    return p.main
end

-- The first word of a name as the client wrote it (never Directory's folded
-- `first`: "Éloïse" stays "Éloïse").
local function firstName(name) return name:match("^(%S+)") or name end
local function esc(s) return (s:gsub("|", "||")) end

-- " (Garance)": the main, in its class colour (`colors`, RAID_CLASS_COLORS).
function ChatMains.Suffix(main, format, colors)
    local text = esc(ChatMains.Format(format) == "full" and main.name or firstName(main.name))
    local cc = main.classToken and type(colors) == "table" and colors[main.classToken]
    if cc and type(cc.colorStr) == "string" then text = "|c" .. cc.colorStr .. text .. "|r" end
    return " (" .. text .. ")"
end

-- The decorated name with the main after it. `short` writes the alt's first
-- name where its whole name is plain text in `name` (another filter's
-- colours and prefixes kept around it); else the main is only appended.
function ChatMains.Decorate(name, alt, main, format, colors)
    local out = name
    if ChatMains.Format(format) == "short" then
        local s, e = name:find(alt.name, 1, true)
        if s then out = name:sub(1, s - 1) .. firstName(alt.name) .. name:sub(e + 1) end
    end
    return out .. ChatMains.Suffix(main, format, colors)
end

-- A presence format's pattern (section 3): the client's own format string,
-- each name a capture, anchored; after the last name, a position capture
-- where the main goes: after the link's closing "|h" when the name is a
-- link's text ("|Hplayer:%s|h[%s]|h ..."), else right after the name.
local MAGIC = "^[%^%$%(%)%%%.%[%]%*%+%-%?]"
local function literal(s)
    local out = {}
    for i = 1, #s do
        local c = s:sub(i, i)
        out[#out + 1] = c:find(MAGIC) and "%" .. c or c
    end
    return table.concat(out)
end
function ChatMains.PresencePattern(fmt)
    if type(fmt) ~= "string" then return nil end
    local pieces, i, last = {}, 1, nil
    while i <= #fmt do
        local s, e = fmt:find("^%%%d%$s", i)
        if not s then s, e = fmt:find("^%%s", i) end
        if s then
            pieces[#pieces + 1] = false
            last = #pieces
            i = e + 1
        else
            local j = fmt:find("%", i + 1, true) or (#fmt + 1)
            pieces[#pieces + 1] = fmt:sub(i, j - 1)
            i = j
        end
    end
    if not last then return nil end
    local out = { "^" }
    for k = 1, last do out[#out + 1] = pieces[k] and literal(pieces[k]) or "(.+)" end
    local tail = table.concat(pieces, "", last + 1)
    local skip = tail:match("^%]?|h") or ""
    out[#out + 1] = literal(skip) .. "()" .. literal(tail:sub(#skip + 1)) .. "$"
    return table.concat(out)
end

-- A presence line with the main put in, or nil: `suffixFor(name)` gives the
-- text for the name the line shows (its last name), or nil.
function ChatMains.Presence(text, patterns, suffixFor)
    if type(text) ~= "string" then return nil end
    for _, pat in ipairs(patterns) do
        local caps = { text:match(pat) }
        if #caps >= 2 then
            local name, pos = caps[#caps - 1], caps[#caps]
            local suffix = suffixFor(name)
            if not suffix then return nil end
            return text:sub(1, pos - 1) .. suffix .. text:sub(pos)
        end
    end
    return nil
end
