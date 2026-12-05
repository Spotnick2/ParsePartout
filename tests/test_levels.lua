-- A guildmate reaching the level cap (#19): said in the player's own chat
-- for what this session saw (never the session's first read), in French or
-- English, the name in its class colour, with a fanfare once per read; the
-- line and the sound each turned off on their own; never with GuildSpy
-- loaded; an incomplete read waits for the next complete one; nothing of
-- another guild.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

RAID_CLASS_COLORS = { WARRIOR = { colorStr = "ffc69b6d" }, MAGE = { colorStr = "ff3fc7eb" } }

-- Invented members.
local n = 0
local function member(name, level, class, online)
    n = n + 1
    return { name = name, rank = 3, level = level, class = class, online = online,
             guid = string.format("Player-1-%08X", 0xB00 + n) }
end
WoW.guild.members = {
    member("Aline Dubois", 40, "MAGE", true),
    member("Bram Tilleul", 59, "WARRIOR", true),
    member("Cora Vallon", 58, "MAGE", false),
    member("Dino Pré", 60, "WARRIOR", false),
    member("Fay Lunel", 59, "MAGE", true),
}
local function m(name)
    for _, x in ipairs(WoW.guild.members) do if x.name == name then return x end end
end
local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local sounds = {}
PlaySound = function(kit, channel) sounds[#sounds + 1] = tostring(kit) .. " " .. tostring(channel) end

local PP = loadAddon()
local L = PP.Levels
local function read()
    sounds = {}
    PP.Roster.Update()
    local out = {}
    for _, line in ipairs(newChat()) do out[#out + 1] = plain(line) end
    return out
end

-- The pure part.
local r = { { guid = "g1", name = "Une", level = 70 }, { guid = "g2", name = "Deux", level = 70 } }
local reached, now = L.Reached({ g1 = 69, g2 = 70 }, r, 70)
eq(#reached == 1 and reached[1].name, "Une", "Reached: from under the cap to the cap, against the cap given")
eq(now.g1, 70, "  the levels kept for the next read")
eq(#L.Reached(nil, r, 70), 0, "  no earlier read: nothing")

-- The session's first read only records: Dino, already 60, isn't news.
newChat()
L._test.reset()
eq(#read(), 0, "the session's first read: nothing said")
eq(#sounds, 0, "  no sound")

-- Bram reaches 60: one line, his name in his class colour.
m("Bram Tilleul").level = 60
sounds = {}
PP.Roster.Update()
local raw = newChat()
eq(raw[1] and plain(raw[1]), "Parse Partout Bram Tilleul a atteint le niveau 60, le niveau maximum !",
   "a guildmate reaching the cap is said, in French")
check(raw[1] and raw[1]:find("|cffc69b6dBram Tilleul|r", 1, true), "  the name in its class colour")
eq(#raw, 1, "  once")
eq(table.concat(sounds, "|"), "888 SFX", "  with GuildSpy's fanfare, through the game's sound effects")
eq(#read(), 0, "the next read: not again")

-- A level under the cap is no news; a member who joins at the cap isn't either.
m("Cora Vallon").level = 59
eq(#read(), 0, "a level under the cap: nothing")
m("Cora Vallon").level = 60
table.insert(WoW.guild.members, member("Eli Sorbier", 60, "MAGE", true))
local lines = read()
eq(table.concat(lines, "|"), "Parse Partout Cora Vallon a atteint le niveau 60, le niveau maximum !",
   "Cora said; Eli, who joined at the cap, not")

-- Two in one read: by name.
table.insert(WoW.guild.members, member("Kim Abrial", 59, "MAGE", true))
table.insert(WoW.guild.members, member("Kai Zelle", 59, "WARRIOR", true))
read()
m("Kim Abrial").level, m("Kai Zelle").level = 60, 60
eq(table.concat(read(), "|"), "Parse Partout Kai Zelle a atteint le niveau 60, le niveau maximum !"
   .. "|Parse Partout Kim Abrial a atteint le niveau 60, le niveau maximum !", "two in one read: by name")
eq(#sounds, 1, "  one fanfare")

-- An incomplete read waits: the level is said at the next complete one.
WoW.guild.hideOffline = true
m("Aline Dubois").level = 60
check(PP.Roster.CompleteRows() ~= nil, "(the last read was complete)")
eq(#read(), 0, "an incomplete read: nothing")
check(PP.Roster.CompleteRows() == nil, "  (it is incomplete)")
WoW.guild.hideOffline = nil
eq(table.concat(read(), "|"), "Parse Partout Aline Dubois a atteint le niveau 60, le niveau maximum !",
   "  the next complete read says it")

-- A level the client hides keeps the earlier one.
m("Fay Lunel").level = WoW.Secret("level")
eq(#read(), 0, "a secret level: nothing, no error")
m("Fay Lunel").level = 60
eq(table.concat(read(), "|"), "Parse Partout Fay Lunel a atteint le niveau 60, le niveau maximum !",
   "  then 59 to 60 is still seen")

-- With GuildSpy loaded, GuildSpy says it: silent, and not said later either.
table.insert(WoW.guild.members, member("Gus Ombrage", 59, "WARRIOR", true))
read()
WoW.loadedAddOns.GuildSpy = true
m("Gus Ombrage").level = 60
eq(#read(), 0, "GuildSpy loaded: silent")
eq(#sounds, 0, "  no sound either")
WoW.loadedAddOns.GuildSpy = nil
eq(#read(), 0, "  and not said once it's gone")

-- In English.
table.insert(WoW.guild.members, member("Hal Brisé", 59, "MAGE", true))
read()
PP.Settings.SetLanguage("en")
m("Hal Brisé").level = 60
eq(table.concat(read(), "|"), "Parse Partout Hal Brisé reached level 60, the level cap!", "in English")
PP.Settings.SetLanguage("fr")

-- The chat line off: the fanfare still plays, the levels still followed;
-- back on, nothing old is said.
table.insert(WoW.guild.members, member("Lia Morvan", 59, "MAGE", true))
read()
PP.Settings.SetCapChat(false)
eq(rawget(ParsePartoutDB, "capChat"), false, "the chat line off: saved")
m("Lia Morvan").level = 60
eq(#read(), 0, "  a level-up: no line")
eq(#sounds, 1, "  the fanfare still plays")
PP.Settings.SetCapChat(true)
eq(rawget(ParsePartoutDB, "capChat"), nil, "  back on: nothing saved (the default)")
eq(#read(), 0, "  the level-up seen while off isn't said")

-- The sound off: the line, no fanfare. Turning it back on plays it once.
table.insert(WoW.guild.members, member("Max Orrin", 59, "WARRIOR", true))
read()
PP.Settings.SetCapSound(false)
eq(rawget(ParsePartoutDB, "capSound"), false, "the sound off: saved")
m("Max Orrin").level = 60
eq(#read(), 1, "  a level-up: the line")
eq(#sounds, 0, "  no fanfare")
sounds = {}
PP.Settings.SetCapSound(true)
eq(rawget(ParsePartoutDB, "capSound"), nil, "  back on: nothing saved (the default)")
eq(table.concat(sounds, "|"), "888 SFX", "  turning it on plays it, to hear it")

-- The two boxes on the options page, the cap in their labels.
PP.Options._test.panel:Show()
for _, case in ipairs({ { "capChat", "Annoncer dans la discussion qui atteint le niveau 60" },
                        { "capSound", "Jouer un son quand un membre atteint le niveau 60" } }) do
    local key, text = case[1], case[2]
    local box = PP.Options._test[key]
    check(box:GetChecked() == true, key .. "'s box: ticked by default")
    eq(type(box.text) == "table" and box.text:GetText(), text, "  the cap in its label")
    box:SetChecked(false)
    box:GetScript("OnClick")(box)
    eq(rawget(ParsePartoutDB, key), false, "  unticking it turns it off")
    check(not box:GetChecked(), "  and the box stays unticked")
    box:SetChecked(true)
    box:GetScript("OnClick")(box)
    eq(rawget(ParsePartoutDB, key), nil, "  ticking it turns it back on")
end
PP.Options._test.panel:Hide()

-- A quiet session (Codex, #26): a level gained fires no roster event, and
-- the request may fire none either (here, none ever does). So every POLL
-- seconds the roster is asked for and read SETTLE seconds later, and the read
-- says the level. Not with GuildSpy loaded (it asks for its own). With both
-- announcements off it still polls: turned back on, no old level-up is said.
local requests = 0
local realRoster = C_GuildInfo.GuildRoster
C_GuildInfo.GuildRoster = function() requests = requests + 1 end
local function poll()
    requests = 0
    WoW.advance(L.POLL)
    local asked = requests
    WoW.advance(L.SETTLE)              -- the kit runs a timer at the advance's end:
    WoW.advance(PP.Roster.COALESCE)    -- one advance per step
    local out = {}
    for _, line in ipairs(newChat()) do out[#out + 1] = plain(line) end
    return asked, out
end
table.insert(WoW.guild.members, member("Hugo Brun", 59, "MAGE", true))
table.insert(WoW.guild.members, member("Iris Vidal", 59, "WARRIOR", true))
read()
m("Hugo Brun").level = 60
local asked, said = poll()
eq(asked, 1, "a quiet session: the roster asked for within " .. L.POLL .. " s")
check(#said == 1 and said[1]:find("Hugo Brun a atteint le niveau 60", 1, true) ~= nil,
      "  read with no roster event: the level said")
eq((poll()), 1, "  asked again " .. L.POLL .. " s later")
WoW.loadedAddOns.GuildSpy = true
eq((poll()), 0, "GuildSpy loaded: not asked (it asks for its own)")
WoW.loadedAddOns.GuildSpy = nil
PP.Settings.SetCapChat(false)
PP.Settings.SetCapSound(false)
m("Iris Vidal").level = 60
asked, said = poll()
eq(asked, 1, "both announcements off: still asked (the levels kept current)")
eq(#said, 0, "  nothing said")
PP.Settings.SetCapChat(true)
PP.Settings.SetCapSound(true)
asked, said = poll()
eq(#said, 0, "  turned back on: the level gained meanwhile isn't said")
-- Turned back on before any read (Codex, #26): the first read after only
-- records; the next level-up is said. With a read while muted, and with none.
table.insert(WoW.guild.members, member("Jules Pradel", 59, "MAGE", true))
table.insert(WoW.guild.members, member("Kim Aubert", 59, "WARRIOR", true))
table.insert(WoW.guild.members, member("Noa Fabre", 59, "MAGE", true))
read()
PP.Settings.SetCapChat(false)
PP.Settings.SetCapSound(false)
read()
m("Jules Pradel").level = 60
PP.Settings.SetCapChat(true)
PP.Settings.SetCapSound(true)
eq(#read(), 0, "turned back on before any read: the level gained while muted isn't said")
m("Kim Aubert").level = 60
eq(#read(), 1, "  the next level-up is")
PP.Settings.SetCapChat(false)
PP.Settings.SetCapSound(false)
m("Noa Fabre").level = 60
PP.Settings.SetCapChat(true)
eq(#read(), 0, "  no read at all while muted, the chat line on again: not said either")
PP.Settings.SetCapSound(true)
-- One of the two off alone isn't muted: a level gained then is said at the
-- next read, the other turned back on or not.
table.insert(WoW.guild.members, member("Lou Garnier", 59, "MAGE", true))
table.insert(WoW.guild.members, member("Mia Roche", 59, "WARRIOR", true))
read()
PP.Settings.SetCapChat(false)
read()
m("Lou Garnier").level = 60
PP.Settings.SetCapChat(true)
eq(#read(), 1, "the chat line alone off, then on again: the level-up said")
PP.Settings.SetCapSound(false)
read()
m("Mia Roche").level = 60
PP.Settings.SetCapSound(true)
eq(#read(), 1, "the sound alone off, then on again: the level-up said")
-- A read that changed nothing (#89) is still a read: it ends a mute, so the
-- next level-up is said (Codex on #89's plan).
table.insert(WoW.guild.members, member("R\195\169mi Sorel", 59, "MAGE", true))
read()
PP.Settings.SetCapChat(false)
PP.Settings.SetCapSound(false)
read()
PP.Settings.SetCapChat(true)
read()
m("R\195\169mi Sorel").level = 60
eq(#read(), 1, "a read that changed nothing ends a mute: the next level-up said")
PP.Settings.SetCapSound(true)
C_GuildInfo.GuildRoster = realRoster

-- Another guild: nothing; back in Parse Partout, its first read only records.
table.insert(WoW.guild.members, member("Ivo Rance", 59, "WARRIOR", true))
read()
WoW.guild.name = "Autre Guilde"
m("Ivo Rance").level = 60
eq(#read(), 0, "another guild: nothing")
WoW.guild.name = "Parse Partout"
eq(#read(), 0, "back in Parse Partout: its first read only records")
table.insert(WoW.guild.members, member("Jo Ferrand", 59, "MAGE", true))
read()
m("Jo Ferrand").level = 60
eq(#read(), 1, "  then a level-up is said again")

done("test_levels")
