-- A main and its alt, end to end: the roster read, the directory's rules, the
-- filters, the search and the rows the panel's own initializer draws, from
-- /pp (#18). The fixture is the owner's two characters, as asked: Karuzo
-- Macphisto (the main, offline) and Drakuza Memphisto (online, its public
-- note "Main: Karuzo Macphisto"). Nothing here is specific to them: any
-- linked pair takes the same path.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

-- Class art and colours, as the client has them (SharedConstants.lua).
CLASS_ICON_TCOORDS = { MAGE = { 0.25, 0.49609375, 0, 0.25 }, PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 } }
RAID_CLASS_COLORS = { MAGE = { colorStr = "ff3fc7eb" }, PRIEST = { colorStr = "ffffffff" } }
local DRAKUZA_NAME = "|cff3fc7ebDrakuza Memphisto|r"

local KARUZO, DRAKUZA = "Player-1-0000C001", "Player-1-0000C002"
local function fixture()
    WoW.playerName, WoW.playerSurname = "Drakuza", "Memphisto"     -- logged in on the alt
    WoW.guild = {
        name = "Parse Partout", myRank = 5,
        ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member", "Initiate" },
        members = {
            { name = "Karuzo Macphisto", rank = 5, level = 46, class = "PRIEST", className = "Prêtre",
              zone = "", note = "", online = false, guid = KARUZO },
            { name = "Drakuza Memphisto", rank = 5, level = 46, class = "MAGE", className = "Mage",
              zone = "Orgrimmar", note = "Main: Karuzo Macphisto", online = true, guid = DRAKUZA },
        },
    }
end
fixture()

local PP = loadAddon()
local A = PP.Annuaire
local function click(w, button) w._scripts.OnClick(w, button or "LeftButton") end
local function search(text)
    A.Panel().search:SetText(text)
    A.Panel().search._scripts.OnTextChanged(A.Panel().search)
end
local function setFilter(box, on)
    box:SetChecked(on)
    click(box)
end
-- The rows as drawn, and a readable summary: "#friends+" a header (+ open),
-- "Name" a person or a character, "  Name" an alt.
local function rows()
    local _, list = WoW.drawList(A.Panel().box, A.Panel())
    return list or {}
end
local function shape()
    local out = {}
    for _, r in ipairs(rows()) do
        local el = r.el
        if el.kind == "header" then out[#out + 1] = "#" .. el.key .. (el.open and "+" or "")
        elseif el.kind == "person" then out[#out + 1] = el.person.main.name
        elseif el.kind == "char" then out[#out + 1] = el.char.name
        else out[#out + 1] = "  " .. el.char.name end
    end
    return table.concat(out, "|")
end
local function row(name)
    for _, r in ipairs(rows()) do
        local c = r.el.char or (r.el.person and r.el.person.main)
        if c and c.name == name then return r end
        if r.el.kind == "header" and r.el.key == name then return r end
    end
end
local function refresh()
    PP.Roster.Update()
    WoW.advance(2)
end

SlashCmdList.PARSEPARTOUT("")                 -- /pp
check(PP.Window.IsShown(), "/pp opens the directory")
local panel = A.Panel()
eq(shape(), "#direction|#gris|#orange|#bleu|#mauve|#noir|#rouge|#vert|#friends",
    "first open: every section closed, the friends too (this player's main has no team)")
check(panel.mains:GetChecked(), "'Afficher les mains' ticked by default")

-- 1. "Joueurs en ligne" on, the friends opened: Karuzo's row, online
-- through Drakuza (the green dot, her colour), and Drakuza in her nest with
-- her level, her icon and Orgrimmar, Karuzo folded.
setFilter(panel.online, true)
click(row("friends"))
eq(shape(), "#direction|#gris|#orange|#bleu|#mauve|#noir|#rouge|#vert|#friends+|Karuzo Macphisto|  Drakuza Memphisto",
    "online only, friends open: Karuzo, Drakuza nested under her")
local k = row("Karuzo Macphisto")
check(k.dot:IsShown(), "  Karuzo's online dot")
eq(k.name:GetText(), "|cffffffffKaruzo Macphisto|r", "  Karuzo shown online, in the Priest's colour")
eq(k.zone:GetText(), "", "  no zone of her own: Drakuza's row has it")
eq(k.info:GetText(), "", "  a friend of the guild: nothing in the rank column")
check(not k.chevron:IsShown() and k.el.open == false, "  folded, no chevron: her only alt is the one she plays")
local d = row("Drakuza Memphisto")
eq(d.el.kind, "alt", "  Drakuza: an alt's row, never a person's")
eq(d.name._points[1][4], A.NAME_X + A.ALT_SHIFT, "  indented")
check(d.treeV:IsShown() and d.treeH:IsShown(), "  under a '└'")
eq(d.name:GetText(), DRAKUZA_NAME, "  her whole name, in the Mage's colour")
eq(d.level:GetText(), "46", "  level 46")
check(d.icon:IsShown() and d.iconDot:IsShown() and not d.dot:IsShown(), "  the class icon, the online dot on it")
eq(d.zone:GetText(), "Orgrimmar", "  in Orgrimmar")
eq(row("friends").hCount:GetText(), "1 joueur en ligne", "  the header: one player online")

-- 2. Drakuza exactly once; clicking Karuzo (no other alt) changes nothing.
click(k)
eq(shape(), "#direction|#gris|#orange|#bleu|#mauve|#noir|#rouge|#vert|#friends+|Karuzo Macphisto|  Drakuza Memphisto",
    "Karuzo clicked: nothing more to unfold, Drakuza once")
eq(ParsePartoutDB.annuaire.people[KARUZO], nil, "  nothing saved")
setFilter(panel.online, false)
eq(row("friends").hCount:GetText(), "1/1 en ligne", "two characters, one player: 1/1 without the online filter")
setFilter(panel.online, true)

-- Another alt, offline: the online filter keeps Karuzo's chevron, and
-- unfolding shows that alt, grey, after Drakuza.
table.insert(WoW.guild.members, { name = "Nalia Brume", rank = 5, level = 20, class = "MAGE", className = "Mage",
                                  zone = "Durotar", note = "Main: Karuzo Macphisto", online = false,
                                  guid = "Player-1-0000C003" })
refresh()
k = row("Karuzo Macphisto")
check(k.chevron:IsShown() and k.el.open == false, "an offline alt: Karuzo's chevron, even with 'Joueurs en ligne'")
eq(shape(), "#direction|#gris|#orange|#bleu|#mauve|#noir|#rouge|#vert|#friends+|Karuzo Macphisto|  Drakuza Memphisto",
    "  folded: Drakuza in the nest only")
click(k)
eq(shape(), "#direction|#gris|#orange|#bleu|#mauve|#noir|#rouge|#vert|#friends+|Karuzo Macphisto|  Drakuza Memphisto|  Nalia Brume",
    "  unfolded: Nalia under Drakuza")
check(row("Nalia Brume").name:GetText():find("|cff808080", 1, true), "  grey: offline")
click(row("Karuzo Macphisto"))
table.remove(WoW.guild.members)
refresh()

-- 3. Everything folded, then a search for Drakuza: the whole path shows,
-- and clearing it puts back what the player had.
click(row("friends"))
eq(shape(), "#direction|#gris|#orange|#bleu|#mauve|#noir|#rouge|#vert|#friends", "folded again")
search("Drakuza")
eq(shape(), "#friends+|Karuzo Macphisto|  Drakuza Memphisto", "a search for Drakuza: friends > Karuzo > Drakuza")
search("Karuzo")
eq(shape(), "#friends+|Karuzo Macphisto|  Drakuza Memphisto",
    "a search for Karuzo, offline, under 'Joueurs en ligne': her row, shown through Drakuza")
search("")
eq(shape(), "#direction|#gris|#orange|#bleu|#mauve|#noir|#rouge|#vert|#friends", "the search cleared: folded as before")
eq(ParsePartoutDB.annuaire.expanded.friends, false, "  the saved state untouched by the search")

-- 4. The filter off and on keeps the link; Drakuza logging off takes the
-- family out of the online list; the filter off shows Karuzo, Drakuza
-- behind her chevron.
click(row("friends"))
local family = "#direction|#gris|#orange|#bleu|#mauve|#noir|#rouge|#vert|#friends+|Karuzo Macphisto|  Drakuza Memphisto"
setFilter(panel.online, false)
eq(shape(), family, "the filter off: the same family")
setFilter(panel.online, true)
eq(shape(), family, "  and on again")
WoW.guild.members[2].online = false
refresh()
eq(shape(), "#direction|#gris|#orange|#bleu|#mauve|#noir|#rouge|#vert|#friends+", "Drakuza offline: the family leaves the online list")
eq(row("friends").hCount:GetText(), "", "  nobody online: no count")
setFilter(panel.online, false)
eq(shape(), "#direction|#gris|#orange|#bleu|#mauve|#noir|#rouge|#vert|#friends+|Karuzo Macphisto",
    "the filter off: Karuzo, Drakuza folded away")
eq(row("friends").hCount:GetText(), "0/1 en ligne", "  0/1 online")
check(row("Karuzo Macphisto").chevron:IsShown(), "  Karuzo's chevron: an offline alt to show")
check(row("Karuzo Macphisto").name:GetText():find("|cff808080", 1, true), "  Karuzo grey")
click(row("Karuzo Macphisto"))
eq(shape(), family, "  unfolded: Drakuza under her")
eq(ParsePartoutDB.annuaire.people[KARUZO], true, "  Karuzo's open state is saved")

-- Two accounts at once: the main and the alt both online.
WoW.guild.members[1].online, WoW.guild.members[2].online = true, true
refresh()
eq(shape(), family, "both online: Drakuza still in the nest")
check(row("Drakuza Memphisto").iconDot:IsShown(), "  online")
WoW.guild.members[1].online = false
refresh()

-- The right-click menu: Karuzo's row shown online through Drakuza acts on
-- Drakuza (whisper, invite...).
WoW.menus = {}
click(row("Karuzo Macphisto"), "RightButton")
eq(WoW.menus[1] and WoW.menus[1].data.name, "Drakuza Memphisto", "right-click Karuzo: Drakuza's menu")
click(row("Drakuza Memphisto"), "RightButton")
eq(WoW.menus[2] and WoW.menus[2].data.name, "Drakuza Memphisto", "Drakuza's own row: hers")

-- "Afficher les mains" unticked: one row per character. Online only:
-- Drakuza's row alone.
setFilter(panel.mains, false)
setFilter(panel.online, true)
eq(shape(), "#direction|#gris|#orange|#bleu|#mauve|#noir|#rouge|#vert|#friends+|Drakuza Memphisto",
    "mains unticked, online only: Drakuza's own row")
check(not row("Drakuza Memphisto").treeV:IsShown(), "  no tree: a row of its own")
setFilter(panel.online, false)
eq(shape(), "#direction|#gris|#orange|#bleu|#mauve|#noir|#rouge|#vert|#friends+|Drakuza Memphisto|Karuzo Macphisto",
    "  the filter off: both, by name")
local kr = row("Karuzo Macphisto")
check(kr.name:GetText():find("|cff808080", 1, true) and not kr.dot:IsShown(), "  Karuzo as she is: offline")
click(kr, "RightButton")
eq(WoW.menus[3] and WoW.menus[3].data.name, "Karuzo Macphisto", "  her own menu")
search("Drakuza")
eq(shape(), "#friends+|Drakuza Memphisto", "  a search finds the character itself")
search("")
setFilter(panel.mains, true)

-- The note as it really is: just "Karuzo". Still Karuzo's alt, as a guess
-- the tooltip owns up to.
WoW.guild.members[2].note = "Karuzo"
refresh()
eq(shape(), "#direction|#gris|#orange|#bleu|#mauve|#noir|#rouge|#vert|#friends+|Karuzo Macphisto|  Drakuza Memphisto",
    "Drakuza's note just 'Karuzo': still under Karuzo")
local dr = row("Drakuza Memphisto")
dr._scripts.OnEnter(dr)
local said = {}
for _, l in ipairs(GameTooltip._lines or {}) do said[#said + 1] = type(l) == "table" and (l.text or l[1]) or l end
dr._scripts.OnLeave(dr)
check(table.concat(said, " | "):find("Lien deviné", 1, true), "  her tooltip says the link is a guess")
WoW.guild.members[2].note = "Main: Karuzo Macphisto"
refresh()

-- The player's team opens by default, through the main: Karuzo a raider of
-- Parse Orange, Drakuza logged in.
WoW.guild.members[1].rank, WoW.guild.members[1].note = 4, "Parse Orange"
refresh()
eq(row("orange").el.open, true, "the player's team (the main's) opens on its own")
click(row("orange"))
eq(row("orange").el.open, false, "  the player closes it")
refresh()
eq(row("orange").el.open, false, "  a roster refresh keeps that")

-- A new session: what the player chose comes back.
local saved = ParsePartoutDB
fixture()
WoW.guild.members[1].rank, WoW.guild.members[1].note = 4, "Parse Orange"
PP.Window.Hide()
ParsePartout = nil
PP = loadAddon({ db = saved })
A = PP.Annuaire
SlashCmdList.PARSEPARTOUT("")
eq(row("orange").el.open, false, "after a reload: Parse Orange still closed, as the player left it")
eq(row("friends").el.open, true, "  the friends still open")
click(row("orange"))
check(row("Drakuza Memphisto") ~= nil, "  Karuzo (now in Parse Orange) still open, Drakuza under her")

-- #146: Parse Vert is a team again, the seventh. A choice saved under its key
-- is its own (#37's move of `vert` to `orange` is gone), and a "Parse Vert"
-- note puts Karuzo in it.
saved = ParsePartoutDB
saved.annuaire.expanded = { vert = false }
fixture()
WoW.guild.members[1].rank, WoW.guild.members[1].note = 4, "Parse Vert"
PP.Window.Hide()
ParsePartout = nil
PP = loadAddon({ db = saved })
A = PP.Annuaire
SlashCmdList.PARSEPARTOUT("")
eq(row("vert").el.open, false, "a choice saved for Parse Vert (closed) stays Parse Vert's")
eq(ParsePartoutDB.annuaire.expanded.vert, false, "  under its own key")
eq(ParsePartoutDB.annuaire.expanded.orange, nil, "  nothing moved to Parse Orange")
click(row("vert"))
check(row("Drakuza Memphisto") ~= nil, "  Karuzo (now in Parse Vert) still open, Drakuza under her")

done("test_alts")
