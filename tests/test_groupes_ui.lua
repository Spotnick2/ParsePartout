-- The group board's panel and forms (#6, GroupesPanel.lua, GroupesForm.lua,
-- GroupesDemo.lua; docs/GROUPES.md, V3), drawn from the live core as Comm
-- feeds it: the rows (the client's instance names, "Autre" for an unknown
-- id, the other language in the tooltip), applying inline and the state on
-- the row, Groupes compatibles and the filters (saved; a group one applied
-- to never hidden), the sort, rows that never move under the pointer, two
-- leaders with the same id, the publish form (the suggestion, a value set by
-- hand, the conflict, letters counted with accents, the preview, Publier),
-- the leader's applicants (Inviter, a raising invite, Refuser), the
-- availability, the whisper and the member menu, the language, and the demo
-- through the real opener (nothing sent, nothing invited, no member menu).
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

CLASS_ICON_TCOORDS = { WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 },
                       PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, DRUID = { 0.7421875, 0.98828125, 0, 0.25 } }
RAID_CLASS_COLORS = { WARRIOR = { colorStr = "ffc69b6d" }, MAGE = { colorStr = "ff3fc7eb" },
                      PRIEST = { colorStr = "ffffffff" }, DRUID = { colorStr = "ffff7c0a" } }

-- Activities as the French client reads them (P9): a short name or only a
-- full one, the category, the capacity, the suggested level.
local ACTIVITIES = {
    [799] = { fullName = "Les Mortemines", shortName = "Mortemines", categoryID = 2, maxNumPlayers = 5,
              minLevel = 0, minLevelSuggestion = 15, orderIndex = 1 },
    [808] = { fullName = "Zul’Farrak", shortName = "", categoryID = 2, maxNumPlayers = 5,
              minLevel = 0, minLevelSuggestion = 44, orderIndex = 2 },
    [839] = { fullName = "Cœur du Magma", shortName = "", categoryID = 114, maxNumPlayers = 40,
              minLevel = 0, minLevelSuggestion = 60, orderIndex = 1 },
    [813] = { fullName = "Haches-Tripes (est)", shortName = "", categoryID = 2, maxNumPlayers = 5,
              minLevel = 0, minLevelSuggestion = 55, orderIndex = 3 },
}
local DENISE, EMILE = "Player-1-0000D0E1", "Player-1-0000E111"

local finder, fx, PP, page
local function fresh(opts)
    opts = opts or {}
    WoW.reset({ releaseNames = true })
    WoW.newGameTooltip()
    WoW.locale = opts.locale or "frFR"
    WoW.roles = { false, false, true }          -- a mage: damage only
    WoW.class = "MAGE"
    for id, a in pairs(ACTIVITIES) do WoW.activities[id] = a end
    table.insert(WoW.guild.members, { name = "Denise Roy", rank = 3, level = 38, class = "PRIEST", online = true, guid = DENISE })
    table.insert(WoW.guild.members, { name = "Émile Côté", rank = 3, level = 45, class = "DRUID", online = true, guid = EMILE })
    if opts.dev then WoW.addonMeta["X-Dev"] = "1" else WoW.addonVersion = "1.2.0" end
    ParsePartout, ParsePartoutDB = nil, nil
    finder, fx = newLFGParentFrame()
    PP = loadAddon({ db = opts.db })
    WoW.advance(2)                               -- the roster read
    finder:Show()
    WoW.tabUp(PP.FinderTab._test.tab(), "LeftButton", true)
    WoW.advance(1)
    page = PP.FinderTab.Page()
    return PP
end

-- A board message from a guildmate, on GUILD unless said.
local function from(name, kind, m, channel)
    local line = ParsePartout.Groupes.Line(kind, m)
    WoW.fire("CHAT_MSG_ADDON", "ParsePartout", line, channel or "GUILD", name, name, 0, 0, "", 0)
    WoW.advance(1)
end
local function sent(kind)
    local out = {}
    for _, m in ipairs(WoW.addonSent) do
        local k, fields = ParsePartout.Wire.Decode(m.message)
        if k == kind then out[#out + 1] = { fields = fields, chatType = m.chatType, target = m.target } end
    end
    return out
end
local function boardSent()
    local n = 0
    for _, kind in ipairs(ParsePartout.Groupes.KINDS) do n = n + #sent(kind) end
    return n
end
local function T() return PP.GroupesPanel._test end
local function row(key) return T().rows()[key] end
-- The shown rows' keys, by kind: "listing,listing".
local function kinds()
    local out = {}
    for _, k in ipairs(T().shown()) do out[#out + 1] = T().rows()[k].el.kind end
    return table.concat(out, ",")
end
local function keyOf(kind, pred)
    for _, k in ipairs(T().shown()) do
        local r = T().rows()[k]
        if r.el.kind == kind and (not pred or pred(r.el)) then return k end
    end
end
local function listingKey(activity) return keyOf("listing", function(el) return el.l.activity == activity end) end
-- What a player types: the text, then OnTextChanged with userInput.
local function typeInto(box, text)
    box:SetText(text)
    box._scripts.OnTextChanged(box, true)
end
local function tipText()
    local lines = {}
    for _, l in ipairs(GameTooltip._lines or {}) do lines[#lines + 1] = tostring(l) end
    return table.concat(lines, "\n")
end
local function footer() return T().panel().foot end

local GL = function(id, activity, kind, need, size, minLevel, note)
    return { id = id, rev = id, kind = kind, activity = activity, need = need, size = size, minLevel = minLevel,
             age = 0, note = note or "" }
end

--------------------------------------------------------------------------------
-- Browsing: the rows
--------------------------------------------------------------------------------

fresh()
check(page:IsShown(), "the page shows")
check(T().panel() ~= nil, "  the panel is built on it")
eq(kinds(), "welcome", "an empty board: one welcome, no empty sections")
eq(row("W:board").heading:GetText(), "Trouvez un groupe dans votre guilde", "  its heading, in French")
eq(row("W:board").hint:GetText(), "Publiez une annonce ou indiquez votre disponibilité.", "  and what to do")
check(not T().panel().counters:IsShown(), "  no counters over an empty board")

from("Carl Martin", "GL", GL(100, 799, "d", { t = 1, h = 1, d = 1 }, 2, 15, "Élites à Orgrimmar, ça part"))
local k = listingKey(799)
check(k ~= nil, "a guildmate's listing is a row")
local r = row(k)
eq(r.name:GetText(), "Mortemines", "  the instance first, the client's short name")
check(r.leader:GetText():find("Carl Martin", 1, true) ~= nil, "  then the leader")
check(r.leader:GetText():find("|cffc69b6d", 1, true) ~= nil, "  in class colour")
eq(r.note:GetText(), "Élites à Orgrimmar, ça part", "  the note, accents intact")
eq(r.size:GetText(), "2/5", "  the size against the capacity")
eq(r.min:GetText(), "15+", "  the minimum level")
eq(r.thumb:GetTexture(), 131833, "  the instance's loading screen as its thumbnail")
eq(row("H:groups").count:GetText(), "(1)", "  the section counts it")
eq(row("H:groups").title:GetText(), "Recrutement", "  under Recrutement")
check(T().panel().counters:IsShown(), "the band's counters show")
eq(T().panel().counters.groups.text:GetText(), "1 groupe", "  1 groupe")
eq(T().panel().counters.players.text:GetText(), "0 joueur", "  0 joueur")
do
    local c = T().panel().counters
    WoW.leave(c.groups)
    check(select(3, c.groups.text:GetTextColor()) == 0, "the counters gold")
    WoW.enter(c.groups)
    eq(tipText(), "Groupes\nCliquez pour afficher les groupes en recrutement.", "the counters' tooltips: groups")
    eq(select(1, c.groups.text:GetTextColor()) .. "," .. select(3, c.groups.text:GetTextColor()), "1,1", "  white under the pointer")
    WoW.leave(c.groups)
    eq(select(3, c.groups.text:GetTextColor()), 0, "  gold again after")
    WoW.enter(c.players)
    eq(tipText(), "Joueurs\nCliquez pour afficher les joueurs disponibles.", "  players")
    WoW.leave(c.players)
end
do
    local P = PP.GroupesPanel
    local cols, C, S = P.Columns(r:GetWidth()), P.COLS, P.STYLE
    local m = T().panel().measure
    local function w(key, text) P.SetStyle(m, key); m:SetText(text); return m:GetUnboundedStringWidth() end
    check(C.size.w >= w("number", "38/40") and C.min.w >= w("number", "60+"), "the columns hold 38/40 and 60+")
    check(C.need.w >= 3 * (S.role + 1 + w("count", "10")), "  three roles with two-digit counts")
    check(C.size.w >= w("col", "Taille") + P.ARROW_ROOM, "  a sortable label and its arrow")
    local W = r:GetWidth()
    check(cols.size + C.size.w <= cols.min and cols.min + C.min.w <= cols.need and cols.need + C.need.w <= W,
          "  Taille, Min. and Rôles side by side on the first line, inside the row")
    check(cols.age >= cols.need and cols.age + C.age.w <= W, "  Depuis at the second line's right end, under Rôles")
    eq(cols.need + C.need.w, cols.right, "  Rôles to the row's right end: no column of its own for Depuis on the first line")
    check(C.need.w >= w("col", "Rôles") + S.colGap + C.age.w, "  Rôles and Depuis share the header over the roles")
    check(P.TEXT_X + cols.textW <= cols.size - S.colGap, "  the instance stops before Taille")
    check(r.name:GetWidth() <= cols.textW, "  the instance's name inside its line")
    check(P.TEXT_X + cols.lineW <= cols.age - S.colGap and P.TEXT_X + cols.lineW > cols.need,
          "  the second line its own: under the columns, up to Depuis")
    check(P.LINE1.mid - S.role / 2 >= P.LINE2.top, "  the role icons clear the second line")
    local _, _, _, _, ageY = r.age:GetPoint(1)
    eq(ageY, P.LINE2.mid, "  the age on the second line")
    local _, _, _, _, sizeY = r.size:GetPoint(1)
    eq(sizeY, P.LINE1.mid, "  the size on the first")
    eq(r.leader:GetWidth(), 0, "  the leader's name its own width, not cut")
    check(r.dot1:IsShown() and r.level:IsShown() and r.dot:IsShown() and r.note:IsShown(), "  name · level · note")
    local sep = r.dot1:GetUnboundedStringWidth() + 2 * S.sepGap
    local used = r.leader:GetUnboundedStringWidth() + sep + r.level:GetUnboundedStringWidth() + sep + r.note:GetWidth()
    check(math.abs(used - cols.lineW) <= 1 and r.note:GetWidth() >= S.minNote,
          "  the note in what the line leaves, cut there by the client")
    -- The names the first build cut, on demo-length lines.
    local long = "Marie-Évangéline Bouleau-Tremblay"
    P.FitPerson(r, long, 47, "on part d'Orgrimmar, vocal pas obligatoire", P.TEXT_X, P.LINE2.top, cols.lineW)
    eq(r.leader:GetWidth(), 0, "a long name: whole")
    check(r.level:IsShown(), "  its level shown")
    local longer = long .. " " .. long
    P.FitPerson(r, longer, 47, "", P.TEXT_X, P.LINE2.top, cols.lineW)
    local lw = sep + r.level:GetUnboundedStringWidth()
    eq(r.leader:GetWidth(), cols.lineW - lw, "a name longer than its whole line: cut there, its level kept")
    check(r.level:IsShown() and not r.note:IsShown(), "  no note")
    local note = string.rep("Élites, vocal ", 6)
    local rest = P.FitPerson(r, "Carl Martin", 38, note, P.TEXT_X, P.LINE2.top, cols.lineW)
    check(r.note:IsShown() and rest == r.note:GetWidth() and rest >= S.minNote, "a note at its longest: in what is left")
    P.FitPerson(r, "Carl Martin", nil, "", P.TEXT_X, P.LINE2.top, cols.lineW)
    check(not r.dot1:IsShown() and not r.level:IsShown() and not r.dot:IsShown(), "no level, no note: no separator")
    P.Redraw(true)
end
WoW.enter(r)
local tip = tipText()
check(tip:find("Deadmines", 1, true) ~= nil, "  its tooltip names it in the other language (GroupesData)")
WoW.leave(r)

from("Denise Roy", "GL", GL(300, 4242, "d", { t = 0, h = 0, d = 1 }, 3, 0, "première fois"))
local unknown = listingKey(4242)
check(unknown ~= nil and row(unknown).name:GetText() == "Autre", "an id the client doesn't know reads Autre")
from("Émile Côté", "GL", GL(400, 808, "d", { t = 0, h = 1, d = 2 }, 3, 0))
eq(row(listingKey(808)).name:GetText(), "Zul’Farrak", "no short name: the full name")
do
    -- Three fixed role slots: tank, healer, damage; an unneeded role's slot
    -- stays empty, nothing moves left.
    local P = PP.GroupesPanel
    local C, S = P.COLS, P.STYLE
    local function slots(r)
        local out = {}
        for i = 1, 3 do
            local c = r.chips[i]
            if c.icon:IsShown() then
                local _, _, _, x = c.icon:GetPoint(1)
                out[#out + 1] = i .. "@" .. (x - P.Columns(r:GetWidth()).need) .. "=" .. c.count:GetText()
            else
                check(not c.count:IsShown(), "  an empty slot has no count either")
            end
        end
        return table.concat(out, " ")
    end
    local sl = C.need.slot
    eq(slots(row(k)), "1@0=1 2@" .. sl .. "=1 3@" .. 2 * sl .. "=1", "tank, healer and damage in their slots")
    eq(slots(row(listingKey(808))), "2@" .. sl .. "=1 3@" .. 2 * sl .. "=2", "no tank: its slot empty, healer and damage in place")
    eq(slots(row(unknown)), "3@" .. 2 * sl .. "=1", "damage only: in its own slot")
    local m = T().panel().measure
    P.SetStyle(m, "count"); m:SetText("10")
    check(sl >= S.role + 1 + m:GetUnboundedStringWidth(), "  a slot holds an icon and a two-digit count")
    m:SetText("")
    check(C.need.trio <= C.need.w, "  the three slots inside Rôles")
    -- A pooled row drawn for another listing keeps nothing of the last one.
    local pooled = row(k)
    P.DrawRow(pooled, row(unknown).el)
    eq(slots(pooled), "3@" .. 2 * sl .. "=1", "a reused row hides the slots it no longer needs")
    P.Redraw(true)
    -- Rôles centred over the three slots, unless Depuis needs the room.
    local h = row("H:groups")
    local cols = P.Columns(h:GetWidth())
    local need, age = h.cols.need, h.cols.age
    local _, _, _, cx = need.text:GetPoint(1)
    local _, _, _, ax = age:GetPoint(1)
    local tw = need.text:GetUnboundedStringWidth()
    eq(cx, math.max(tw / 2, math.min(C.need.trio / 2, ax - S.headGap - cols.need - tw / 2)), "Rôles centred over the slots, clear of Depuis")
    check(cols.need + cx + tw / 2 <= ax - S.headGap, "  a heading's gap before Depuis: never read as one")
    check(cx - tw / 2 >= 0, "  never before the slots")
    check(S.headGap >= 10, "  a gap that reads: " .. S.headGap)
end
do
    local P, D = PP.GroupesPanel, PP.GroupesData
    local S = P.STYLE
    local want, t = S.thumb.w / S.thumb.h, P.ICON_TRIM
    local function square(tx)
        local c = tx._texCoord
        return c[1] == t and c[2] == 1 - t and c[3] == t and c[4] == 1 - t
            and tx:GetWidth() == S.thumb.h and tx:GetHeight() == S.thumb.h
    end
    local function screen(tx)
        local c = tx._texCoord
        return math.abs((c[2] - c[1]) * P.LOADING_ASPECT / (c[4] - c[3]) - want) < 0.01
            and tx:GetWidth() == S.thumb.w and tx:GetHeight() == S.thumb.h
    end
    local ic = row(unknown).thumb
    eq(ic:GetTexture(), D.ICONS[2], "an id the client doesn't know: the dungeons' icon")
    check(square(ic), "  square, its own edge trimmed, never stretched nor cropped as a loading screen")
    local g = ic.ground
    eq(g:GetTexture(), D.ICONS[2], "  behind it, the same icon")
    local gc = g._texCoord
    check(math.abs((gc[2] - gc[1]) / (gc[4] - gc[3]) - want) < 0.01 and gc[1] >= t and gc[2] <= 1 - t,
          "  cropped to the thumbnail's aspect inside the icon, so no empty margins and nothing stretched")
    check(g._vertex[1] <= 0.4, "  darkened")
    check(screen(row(k).thumb), "a loading screen: cropped at the thumbnail's aspect, the whole thumbnail")
    -- Forever's own instances (no loading screen in the client), Autre, and
    -- one texture reused for each in turn (a pooled row).
    WoW.activities[1607] = { fullName = "Canyon de la Malechute", shortName = "", categoryID = 2, maxNumPlayers = 5,
                             minLevel = 0, minLevelSuggestion = 20, orderIndex = 9 }
    local tx = row(k).thumb
    eq(P.SetArt(tx, 1607, "d"), "icon", "Demon Fall Canyon: an icon")
    eq(tx:GetTexture(), D.ACTIVITIES[1607].icon, "  its zone's (GroupesData)")
    check(square(tx), "  square")
    eq(P.SetArt(tx, 0, "a"), "icon", "Autre, no instance: an icon")
    eq(tx:GetTexture(), D.OTHER, "  the map")
    tx:SetVertexColor(0.2, 0.2, 0.2)
    eq(P.SetArt(tx, 799, "d"), "art", "the same texture back to a loading screen")
    check(screen(tx) and tx:GetTexture() == 131833, "  its size and crop reset")
    eq(table.concat(tx._vertex, ","), "1,1,1", "  its tint reset")
    check(tx.ground:GetTexture() == nil and tx.ground._color ~= nil and table.concat(tx.ground._vertex, ",") == "1,1,1",
          "  its ground plain again")
    WoW.activities[1607] = nil
    -- Never an empty thumbnail: every activity, every kind, nothing known.
    local empty = {}
    for id in pairs(D.ACTIVITIES) do
        for _, kind in ipairs({ "d", "r", "a" }) do
            if type(P.ArtFor(id, kind)) ~= "number" then empty[#empty + 1] = id .. kind end
        end
    end
    for _, kind in ipairs({ "d", "r", "a", "x" }) do
        for _, id in ipairs({ 0, 4242 }) do
            if type(P.ArtFor(id, kind)) ~= "number" then empty[#empty + 1] = id .. kind end
        end
    end
    eq(table.concat(empty, ","), "", "every activity and kind has a thumbnail")
    P.Redraw(true)
end

--------------------------------------------------------------------------------
-- Applying inline, the state on the row
--------------------------------------------------------------------------------

WoW.addonSent = {}
WoW.click(row(k), "LeftButton")
local applyKey = k .. ":a"
check(row(applyKey) ~= nil, "a click opens the application under the row")
local a = row(applyKey)
local shownRoles = {}
for _, cb in ipairs(a.radios) do if cb:IsShown() then shownRoles[#shownRoles + 1] = cb.role end end
eq(table.concat(shownRoles), "", "  a class with one role has nothing to choose: no radio")
check(a.only:IsShown(), "  its role shown instead")
eq(a.onlyWord:GetText(), "Dégâts", "  damage, for a mage")
typeInto(a.note, "dispo 1 h, vocal ok")
eq(a.count:GetText(), "19/40", "  the note's letters counted")
WoW.click(a.go)
local ga = sent("GA")
eq(#ga, 1, "Postuler sends one application")
eq(ga[1] and ga[1].chatType, "WHISPER", "  by whisper")
eq(ga[1] and ga[1].target, "Carl Martin", "  to the leader")
eq(ga[1] and ga[1].fields[3], "d", "  as damage")
eq(ga[1] and ga[1].fields[4], "dispo 1 h, vocal ok", "  with the note")
check(row(applyKey) == nil, "  the form closes")
local status = row(k)
check(status.st:IsShown(), "  a third line on the row")
eq(status.st:GetText(), "En attente · Dégâts", "  pending, the role")
eq(status.el.h, PP.GroupesPanel.H.listing + PP.GroupesPanel.H.appLine, "  the row grows by that line")
check(status.stIcon:IsShown(), "  an hourglass")
eq(status.withdraw:GetText(), "Retirer", "  with Retirer")
WoW.enter(status)
check(tipText():find("Envoyée à l'instant", 1, true) ~= nil, "  when it was sent, in the tooltip")
WoW.leave(status)
eq(ParsePartoutDB.groups.roles[PP.Roster.Self().guid], "d", "the role applied as is the character's preference")
do
    local shownToggles, single = {}, nil
    for _, b in ipairs(T().panel().filters.roles) do
        if b:IsShown() then shownToggles[#shownToggles + 1] = b.role; single = b end
    end
    eq(table.concat(shownToggles), "d", "the band: a mage's one role")
    check(single.single and single:GetChecked(), "  lit and fixed")
    WoW.click(single)
    check(single:GetChecked(), "  a click doesn't turn it off")
    eq(next(PP.GroupesPanel.Toggles(PP.Roster.Self().guid)), nil, "  nor narrows anything")
end

-- A group one applied to is never hidden: the Raids filter keeps it.
PP.GroupesPanel.SetActFilter("r")
check(listingKey(799) ~= nil, "the Raids filter keeps the group one applied to")
check(listingKey(808) == nil, "  and hides the other dungeons")
eq(ParsePartoutDB.groups.act, "r", "  the filter is saved")
PP.GroupesPanel.SetActFilter("all")

WoW.addonSent = {}
WoW.click(row(k).withdraw)
eq(#sent("GW"), 1, "Retirer sends the withdrawal")
check(not row(k).st:IsShown(), "  the state line goes")
eq(row(k).el.h, PP.GroupesPanel.H.listing, "  and the row shrinks back")

--------------------------------------------------------------------------------
-- Groupes compatibles: what it hides, and says
--------------------------------------------------------------------------------

-- Denise's raid replaces her listing (one per guildmate).
from("Denise Roy", "GL", GL(301, 839, "r", { t = 2, h = 4, d = 9 }, 25, 60, "MC"))
check(listingKey(4242) == nil, "a guildmate's new listing replaces their last")
check(listingKey(839) == nil, "Groupes compatibles hides a raid at 60 for a level 40")
local hid = row("X:groups")
check(hid ~= nil, "  a line says what it hides")
eq(hid and hid.text:GetText(), "1 groupe masqué : niveau trop bas.", "  and why")
WoW.click(hid.all)
check(listingKey(839) ~= nil, "Tout afficher shows it")
PP.GroupesPanel.Redraw(true)
T().view.showAll = false
WoW.click(T().panel().filters.compat)
eq(ParsePartoutDB.groups.compat, false, "unticking Groupes compatibles is saved")
check(listingKey(839) ~= nil, "  and shows every group")
WoW.click(T().panel().filters.compat)
check(listingKey(839) == nil, "ticked again: hidden again")
PP.GroupesPanel.SetActFilter("r")
local fr = row("X:groups")
eq(fr and fr.el.kind, "filtered", "Raids only, the raid too high: nothing matches, said")
eq(fr.text:GetText(), "Aucun groupe ne correspond à vos filtres.", "  in French")
check(fr.why:GetText():find("niveau trop bas", 1, true) ~= nil, "  with why")
WoW.click(fr.reset)
eq(ParsePartoutDB.groups.act, nil, "Réinitialiser les filtres: every activity again")
check(listingKey(839) ~= nil and listingKey(799) ~= nil, "  and every group shown")
PP.GroupesPanel.SetActFilter("d")
check(listingKey(839) == nil and listingKey(799) ~= nil, "  Donjons chosen after: the raid hidden at once (Codex, #56)")
PP.GroupesPanel.SetActFilter("all")
T().view.showAll = false
PP.GroupesPanel.Redraw(true)

--------------------------------------------------------------------------------
-- The sort, and rows that don't move under the pointer
--------------------------------------------------------------------------------

local function listingOrder()
    local out = {}
    for _, key in ipairs(T().shown()) do
        local el = T().rows()[key].el
        if el.kind == "listing" then out[#out + 1] = el.l.activity end
    end
    return table.concat(out, ",")
end
eq(listingOrder(), "808,799", "newest first by default")
WoW.click(row("H:groups").cols.size)
eq(ParsePartoutDB.groups.sort.by, "size", "a click on Taille sorts by size, saved")
local bySize = listingOrder()
WoW.click(row("H:groups").cols.size)
check(listingOrder() ~= bySize, "  a second click reverses it")
WoW.click(row("H:groups").cols.age)
WoW.click(row("H:groups").cols.age)
local before = listingOrder()
do
    local col = row("H:groups").cols.age
    local _, rel, rp, ax = col.arrow:GetPoint(1)
    local _, _, _, tx = col.text:GetPoint(1)
    local tw = col.text:GetUnboundedStringWidth()
    check(col.arrow:IsShown() and rel == col and rp == "LEFT" and ax >= tx + tw + 1,
          "the sort arrow sits after its label, never on it")
    check(ax + 8 <= col:GetWidth(), "  inside its column")
    local _, _, _, bx = col:GetPoint(1)
    eq(bx + col:GetWidth(), PP.GroupesPanel.Columns(row("H:groups"):GetWidth()).right,
       "  Depuis right-aligned at the row's end, over the ages")
end

T().panel().scroll._mouseOver = true
from("Émile Côté", "GL", GL(401, 799, "d", { t = 1, h = 0, d = 1 }, 4, 0))   -- replaces Émile's listing
WoW.advance(1)
eq(listingOrder(), before, "under the pointer, the rows stay where they are")
check(T().panel().held:IsShown(), "  the new listing waits in the strip")
eq(T().panel().held.text:GetText(), "1 nouvelle annonce", "  counted")
T().panel().scroll._mouseOver = false
WoW.step(1.1)
check(not T().panel().held:IsShown(), "the pointer leaves: the list is rebuilt")
check(listingOrder() ~= before, "  with the new listing in its place")

-- Two leaders with the same id are two rows (an id is unique per sender).
from("Denise Roy", "GL", GL(401, 799, "d", { t = 0, h = 0, d = 2 }, 2, 0))
local twins = {}
for _, key in ipairs(T().shown()) do
    local el = T().rows()[key].el
    if el.kind == "listing" and el.l.id == 401 then twins[#twins + 1] = key end
end
eq(#twins, 2, "Denise and Émile both using id 401: two rows")
check(twins[1] ~= twins[2], "  under two keys")

-- A note belongs to the listing it was written for (Codex, #56).
local dk = keyOf("listing", function(el) return el.l.guid == DENISE end)
WoW.click(row(k), "LeftButton")
typeInto(row(k .. ":a").note, "pour Carl seulement")
WoW.click(row(dk), "LeftButton")
check(row(k .. ":a") == nil and row(dk .. ":a") ~= nil, "another group's row opens its own form")
eq(row(dk .. ":a").note:GetText(), "", "  without the note written for the first")
typeInto(row(dk .. ":a").note, "brouillon")
WoW.click(row(dk .. ":a").cancel)
WoW.click(row(dk), "LeftButton")
eq(row(dk .. ":a").note:GetText(), "", "  Annuler leaves no note behind")

-- That form held under the pointer while Denise replaces her listing: the
-- old draft never reaches the new one (Codex, #56).
local form = row(dk .. ":a")
typeInto(form.note, "pour la 401")
T().panel().scroll._mouseOver = true
from("Denise Roy", "GL", GL(402, 799, "d", { t = 0, h = 0, d = 3 }, 2, 0))
check(row(dk .. ":a") == form and form:IsShown(), "a form held while its listing is replaced")
check(not form.go:IsEnabled(), "  can't be sent")
WoW.addonSent = {}
T().current().ended[dk .. ":a"] = nil      -- the moment before the redraw marks it
form.note._scripts.OnEnterPressed(form.note)
eq(#sent("GA"), 0, "  not even with Enter before the redraw: nothing goes to the new listing")
eq(form.error:GetText(), "Cette annonce a changé ou pris fin : rouvrez-la pour postuler.", "  it says why")
T().panel().scroll._mouseOver = false
WoW.step(1.1)

--------------------------------------------------------------------------------
-- Letters, as the client counts them
--------------------------------------------------------------------------------

local Letters = PP.GroupesForm.Letters
eq(Letters("Cœur"), 4, "Letters: œ is one")
eq(Letters("Zul’Farrak"), 10, "  a typographic apostrophe is one")
eq(Letters("Élites à Québec"), 15, "  accented capitals and small letters, one each")
eq(Letters("😀"), 1, "  a 4-byte character is one")
eq(Letters(""), 0, "  nothing is 0")

--------------------------------------------------------------------------------
-- The roles wanted: the suggestion and the leader's values
--------------------------------------------------------------------------------

local function needText(n) return n.t .. "/" .. n.h .. "/" .. n.d end
local Suggest, Need = PP.GroupesForm.Suggest, PP.GroupesForm.Need
eq(needText(Suggest("d", { t = 0, h = 1, d = 0 }, 4)), "1/0/3", "a dungeon's 1/1/3 minus the group's healer")
eq(needText(Suggest("r", { t = 1, h = 2, d = 10 }, 26)), "3/6/17", "a raid's 4/8/28 minus the group, damage trimmed to the free spots")
eq(needText(Suggest("d", {}, 1)), "1/0/0", "  trimmed damage first, then healer")
eq(needText(Suggest("a", {}, 10)), "0/0/0", "Autre: nothing suggested")
local n1 = Need("d", { d = 1 }, 4, { d = 3 })
eq(needText(n1.need), "1/0/3", "a value set by hand stays; the suggestion is trimmed around it")
check(n1.manual.d and not n1.manual.t, "  only it is marked")
local n2 = Need("d", {}, 4, { t = 3, h = 3 })
eq(needText(n2.need), "3/3/0", "the hand's values over the free spots: kept")
eq(n2.over, 2, "  the conflict counted")

--------------------------------------------------------------------------------
-- Publishing: the form, the suggestion, the preview
--------------------------------------------------------------------------------

fresh()
WoW.level = 60                                -- Blizzard's filter lists the raids from their level
WoW.click(footer().left)
eq(PP.GroupesPanel.Mode(), "publish", "Publier une annonce opens the form")
local form = PP.GroupesForm._test.ui().publish
check(form:IsShown(), "  it replaces the list")
check(not T().panel().scroll:IsShown(), "  the list hidden")
eq(page.title:GetText(), "Publier une annonce", "  the title says so")
eq(PP.GroupesForm._test.form().activity, 799, "  a dungeon, the first by the finder's order")
eq(form.min:GetText(), "15", "  the minimum level: the instance's suggestion")
local function steps()
    local out = {}
    for _, s in ipairs(form.steppers) do out[#out + 1] = s.value:GetText() end
    return table.concat(out, "/")
end
eq(steps(), "1/1/2", "the roles wanted: a dungeon's 1/1/3 minus the player's damage")
eq(form.secNeed.right:GetText(), "4/4 attribuées", "  against the free spots: allocated")
WoW.enter(form.needHit)
eq(tipText(), "Places attribuées\n4 des 4 places libres sont attribuées aux rôles recherchés.", "  its tooltip says what it counts")
WoW.leave(form.needHit)
check(not form.steppers[3].inc:IsEnabled(), "  no more than the free spots: + disabled")
check(not form.reset:IsShown(), "Rétablir les rôles suggérés: not offered at the suggestion")
do
    local _, rel = form.problem:GetPoint(2)
    local _, rel2 = form.status:GetPoint(2)
    check(rel == form.reset and rel2 == form.reset, "  its place kept: the line's texts end where it starts")
end
WoW.click(form.steppers[3].dec)
eq(steps(), "1/1/1", "a value set by hand")
check(form.steppers[3].mark:IsShown(), "  marked")
check(form.reset:IsShown(), "  Rétablir les rôles suggérés offered")
eq(form.reset.text:GetText(), "Rétablir les rôles suggérés", "  so named")
eq(form.reset.icon:GetTexture(), PP.GroupesForm.REFRESH, "  after the finder's refresh icon")
WoW.leave(form.reset)
eq(select(3, form.reset.text:GetTextColor()), 0, "  gold")
WoW.enter(form.reset)
check(tipText():find("Calculés d'après l'activité choisie et la composition actuelle du groupe.", 1, true) ~= nil,
      "  its tooltip: where the suggestion comes from")
eq(select(3, form.reset.text:GetTextColor()), 1, "  white under the pointer")
WoW.leave(form.reset)
eq(select(3, form.reset.text:GetTextColor()), 0, "  gold again after")
WoW.click(form.steppers[3].inc)
check(not form.reset:IsShown() and form.steppers[3].mark:IsShown(), "  the suggestion's value set by hand: marked, nothing to reset")
WoW.click(form.steppers[3].dec)
-- The minimum level's reset, beside its box.
local mr = form.minReset
check(not mr:IsEnabled() and mr.icon._desaturated, "the minimum level at the instance's: its reset greyed")
WoW.enter(mr)
eq(tipText(), "Niveau minimum de l'instance : 15", "  its tooltip names the instance's minimum")
WoW.leave(mr)
typeInto(form.min, "20")
check(mr:IsEnabled() and not mr.icon._desaturated, "  another value: the reset offered")
WoW.enter(mr)
eq(tipText(), "Niveau minimum de l'instance : 15\nCliquez pour rétablir le niveau minimum par défaut.", "  saying what it does")
WoW.leave(mr)
typeInto(form.note, "vocal")
WoW.click(form.reset)
eq(steps(), "1/1/2", "Rétablir: the suggestion again")
check(not form.steppers[3].mark:IsShown(), "  unmarked")
check(form.min:GetText() == "20" and PP.GroupesForm._test.form().note == "vocal" and PP.GroupesForm._test.form().activity == 799,
      "  the minimum level, the note and the instance kept")
WoW.click(mr)
eq(form.min:GetText(), "15", "the minimum level's reset: the instance's again")
check(not mr:IsEnabled(), "  greyed again")
typeInto(form.note, "")

-- A raid: the template minus the player, capped at the free spots.
WoW.click(form.kinds[2])
eq(PP.GroupesForm._test.form().activity, 839, "Raid: its first instance")
eq(steps(), "4/8/27", "  4/8/28 minus the player's damage")
-- The conflict: the hand's values over the free spots block Publier.
local f0 = PP.GroupesForm._test.form()
f0.manual = { t = 10, h = 10, d = 30 }
PP.GroupesForm.Draw()
eq(form.problem:GetText(), "Trop de rôles : 50 pour 39 places.", "too many roles: said")
check(not form.foot.go:IsEnabled(), "  and Publier disabled")
f0.manual = {}
-- An activity without a minimum level: none, said in the reset's tooltip.
WoW.click(form.kinds[3])
eq(form.min:GetText(), "", "Autre: no minimum level")
WoW.enter(form.minReset)
eq(tipText(), "Aucun niveau minimum pour cette activité", "  the reset's tooltip says so")
WoW.leave(form.minReset)
WoW.click(form.kinds[1])
do
    -- Rôles recherchés: a grid, Rôle · Dans le groupe · Recherchés.
    local LYt = PP.GroupesForm.LAYOUT
    eq(form.head.role:GetText() .. "|" .. form.head.have:GetText() .. "|" .. form.head.need:GetText(),
       "Rôle|Dans le groupe|Recherchés", "the roles' grid: its three headings")
    local out = {}
    for _, st in ipairs(form.steppers) do out[#out + 1] = st.have:GetText() end
    eq(table.concat(out, " "), "— — 1", "  Dans le groupe: a dash for none, the mage's damage")
    eq(select(1, form.steppers[1].have:GetTextColor()), PP.GroupesPanel.STYLE.font.sep[3][1], "  the dash subdued")
    local r, g, b = form.steppers[3].have:GetTextColor()
    eq(r .. "," .. g .. "," .. b, "1,1,1", "  a known count white")
    local _, _, hp, hx = form.head.have:GetPoint(1)
    local _, _, vp, vx = form.steppers[2].have:GetPoint(1)
    check(hp == "TOPLEFT" and vp == "LEFT" and hx == vx and hx == LYt.haveX, "  each count centred under Dans le groupe")
    local _, _, np, nx = form.head.need:GetPoint(1)
    local _, _, sp, sx = form.steppers[2].value:GetPoint(1)
    check(np == "TOPRIGHT" and sp == "RIGHT" and nx == sx, "  each value centred under Recherchés")
    local _, rel1, rp1, dx = form.steppers[2].dec:GetPoint(1)
    local _, rel2, rp2, ix = form.steppers[2].inc:GetPoint(1)
    check(rel1 == form.steppers[2].value and rp1 == "LEFT" and rel2 == form.steppers[2].value and rp2 == "RIGHT" and dx == -ix,
          "  - and + either side of it")
    local _, _, _, s0 = form.steppers[2]:GetPoint(1)
    local _, _, rp3, s1 = form.steppers[2]:GetPoint(2)
    check(s0 == 0 and rp3 == "RIGHT" and s1 == 0, "  a role's line spans the form, as its headings")
    -- Votre groupe: the solo leader's element, as wide as its content.
    local chip = form.chips[1]
    check(chip:IsShown() and not form.chips[2]:IsShown(), "Votre groupe: the solo leader's element")
    check(chip.name:GetText():find(PP.Roster.Self().name, 1, true) ~= nil, "  the whole name")
    eq(chip:GetWidth(), PP.GroupesForm.CHIP_FIXED + chip.name:GetWidth(), "  as wide as its content")
    local _, rel, rp = chip.mark:GetPoint(1)
    check(rel == chip.name and rp == "RIGHT", "  the role right after the name")
    check(chip.class:IsShown() and chip.class:GetTexture() == PP.Annuaire.ART.classes, "  the class icon first")
    eq(chip.hl:GetAlpha(), 0, "  a mage's one role: no highlight")
    -- Note: its heading, the letters on its line, the box under it.
    local Y = PP.GroupesForm.Y()
    eq(form.secNote.title:GetText(), "Note", "the note: a section heading")
    local _, _, crp, _, cy = form.note.count:GetPoint(1)
    check(crp == "TOPRIGHT" and cy == Y.note - 2, "  its letters at the right of the heading's line")
    local _, _, _, bx, by = form.note:GetPoint(1)
    local _, _, brp, brx = form.note:GetPoint(2)
    check(bx == LYt.boxX and by == Y.noteBox and brp == "RIGHT" and brx == -4, "  the box under it, the form's full width")
    eq(form.secPreview.title:GetFontObject(), PP.GroupesPanel.STYLE.font.section[1], "the preview's heading: gold, as the others")
    check(form.foot.cancel.secondary and not form.foot.go.secondary, "Annuler secondary, Publier the red button")
    check(form.foot.remove.secondary, "  Retirer l'annonce secondary too")
    eq(PP.GroupesForm.HEIGHT, 512 - (PP.GroupesPanel.LIST_TOP + 2) - (PP.GroupesForm.FOOTER_H + 6),
       "the form's height: the finder's content less the band and the footer")
    check(-Y.bottom + LYt.footGap <= PP.GroupesForm.HEIGHT, "  everything fits above the footer, with room: " .. -Y.bottom)
    local _, _, _, _, pby = form.previewBox:GetPoint(1)
    eq(pby, Y.previewBox, "  the preview where the layout puts it")
end

-- The note: letters, accents, the preview drawn by the browsing row's code.
typeInto(form.note, "Élites à Zul’Farrak, ça part")
eq(form.note.count:GetText(), "28/80", "the note's letters counted, accents as one")
eq(form.preview.name:GetText(), "Mortemines", "the preview: the browsing row's instance")
eq(form.preview.note:GetText(), "Élites à Zul’Farrak, ça part", "  the note")
eq(form.preview.size:GetText(), "1/5", "  the size")

WoW.addonSent = {}
WoW.click(form.foot.go)
local gl = sent("GL")
eq(#gl, 1, "Publier posts the listing")
eq(gl[1] and gl[1].chatType, "GUILD", "  on GUILD")
eq(gl[1] and gl[1].fields[4], "799", "  the instance")
eq(gl[1] and gl[1].fields[5], "1/1/2", "  the roles wanted")
eq(gl[1] and gl[1].fields[7], "15", "  the minimum level")
eq(gl[1] and gl[1].fields[9], "Élites à Zul’Farrak, ça part", "  the note")
eq(PP.GroupesPanel.Mode(), "browse", "  the form closes")
check(keyOf("mine") ~= nil, "Mon groupe: the leader's card")
do
    local at = {}
    for i, key in ipairs(T().shown()) do at[key] = i end
    check(at[keyOf("mine")] < at["H:players"] and at["H:players"] < at["H:others"],
          "  leading: Mon groupe, Joueurs disponibles, then Autres groupes")
end
check(not footer():IsShown(), "  no footer while leading")
eq(page.title:GetText(), "Groupes de la guilde", "  the title back")

--------------------------------------------------------------------------------
-- The leader's applicants
--------------------------------------------------------------------------------

local mine = PP.GroupesLive.Core().Model().mine
from("Carl Martin", "GA", { id = mine.id, op = 500, role = "t", note = "j'ai la clé" }, "WHISPER")
local ak = keyOf("applicant", function(el) return el.a.guid == PP.Roster.Lookup("Carl Martin").guid end)
check(ak ~= nil, "an application is a row under Candidatures")
local ar = row(ak)
eq(ar.role:GetText(), "Tank", "  its role")
check(ar.note:GetText():find("j'ai la clé", 1, true) ~= nil, "  its note")
check(ar.ring:IsShown(), "  a role still missing: the gold mark")
eq(ar.name:GetWidth(), 0, "  the applicant's name its own width, not cut")
WoW.addonSent = {}
WoW.click(ar.invite)
eq(WoW.partyInvites[1], "Carl Martin", "Inviter: the game's invite, by \"First Surname\"")
local gr = sent("GR")
eq(gr[1] and gr[1].fields[3], "i", "  the applicant told an invite was attempted")
ar = row(ak)
check(not ar.invite:IsShown(), "  an invited row has no Inviter")
check(ar.state:GetText():find("Invitation envoyée", 1, true) ~= nil, "  its countdown instead")

-- Carl accepts: "A rejoint le groupe" for 2 s, then the row goes.
WoW.group = { leader = true, units = { { guid = PP.Roster.Lookup("Carl Martin").guid, name = "Carl Martin", class = "WARRIOR" } } }
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.step(1.1)
check(row(ak) ~= nil and row(ak).state:GetText():find("A rejoint le groupe", 1, true) ~= nil, "a join: A rejoint le groupe")
WoW.step(1.1)
WoW.step(1.1)
check(row(ak) == nil, "  two seconds later the row goes")
check(PP.GroupesLive.Core().Model().mine ~= nil, "  the listing stays")

from("Denise Roy", "GA", { id = mine.id, op = 501, role = "h", note = "" }, "WHISPER")
local dk = keyOf("applicant", function(el) return el.a.guid == DENISE end)
WoW.inviteThrows = "invite refused"
local okClick = pcall(WoW.click, row(dk).invite)
check(okClick, "a raising invite never breaks the click")
eq(#WoW.partyInvites, 1, "  nothing more invited")
check(row(dk).invite:IsShown(), "  the row still offers Inviter")
WoW.inviteThrows = nil
WoW.addonSent = {}
WoW.click(row(dk).decline)
local gd = sent("GR")
eq(gd[1] and gd[1].fields[3], "d", "Refuser: the applicant told")
eq(gd[1] and gd[1].target, "Denise Roy", "  by whisper to them")

-- Émile withdraws and applies again while the leader's pointer holds the old
-- row: its buttons act on nothing (Codex, #56).
from("Émile Côté", "GA", { id = mine.id, op = 510, role = "h", note = "" }, "WHISPER")
local ek1 = keyOf("applicant", function(el) return el.a.guid == EMILE end)
check(ek1 ~= nil, "Émile's application is a row")
local oldEl = row(ek1).el
T().panel().scroll._mouseOver = true
from("Émile Côté", "GW", { id = mine.id, op = 510 }, "WHISPER")
from("Émile Côté", "GA", { id = mine.id, op = 511, role = "h", note = "autre essai" }, "WHISPER")
T().current().ended[ek1] = nil              -- the moment before the redraw marks it
WoW.addonSent = {}
local invited = #WoW.partyInvites
PP.GroupesPanel.Invite(oldEl)
eq(#WoW.partyInvites, invited, "Inviter on a replaced application invites nobody")
PP.GroupesPanel.Decline(oldEl)
eq(#sent("GR"), 0, "  neither it nor Refuser answers the new one")
T().panel().scroll._mouseOver = false
WoW.step(1.1)
local ek2 = keyOf("applicant", function(el) return el.a.guid == EMILE end)
check(ek2 ~= nil and ek2 ~= ek1, "the new application is its own row")
WoW.click(row(ek2).invite)
eq(WoW.partyInvites[#WoW.partyInvites], "Émile Côté", "  where Inviter invites")

--------------------------------------------------------------------------------
-- The availability, the whisper, the member menu
--------------------------------------------------------------------------------

fresh()
WoW.click(footer().right)
eq(PP.GroupesPanel.Mode(), "avail", "Me rendre disponible opens its panel")
local av = PP.GroupesForm._test.ui().avail
check(av:IsShown(), "  above the footer")
check(T().panel().scroll:IsShown(), "  the list stays")
local can = {}
for _, cb in ipairs(av.roles) do if cb:IsShown() then can[#can + 1] = cb.role end end
eq(table.concat(can), "", "  a class with one role: nothing to tick")
check(av.only:IsShown() and av.onlyWord:GetText() == "Dégâts", "  its role shown")
typeInto(av.note, "Gnomeregan ou Mortemines")
WoW.addonSent = {}
WoW.click(av.foot.go)
local lf = sent("LF")
eq(#lf, 1, "the availability is posted")
eq(lf[1] and lf[1].fields[5], "d", "  with the role")
eq(lf[1] and lf[1].fields[7], "Gnomeregan ou Mortemines", "  and the note")
eq(PP.GroupesPanel.Mode(), "browse", "  the panel closes")
local own = keyOf("player", function(el) return el.me end)
check(own ~= nil and row(own).name:GetText():find("(vous)", 1, true) ~= nil, "one's own row, (vous)")
check(footer().status.text:GetText():find("Vous êtes disponible", 1, true) ~= nil, "  the footer says so")
check(not footer().status.extend:IsShown(), "no Prolonger before the last ten minutes")
WoW.advance(51 * 60)
PP.GroupesPanel.Redraw()
check(footer().status.extend:IsShown(), "in the last ten minutes: Prolonger (Codex, #56)")
WoW.click(footer().status.extend)
local flag = PP.GroupesLive.Core().Model().myFlag
check(flag and flag.endsAt - GetTime() > 50 * 60, "  it extends the availability by its lifetime")
check(not footer().status.extend:IsShown(), "  and goes until its next last ten minutes")

from("Émile Côté", "LF", { id = 600, rev = 600, kind = "d", activity = 0, roles = "th", age = 0, note = "" })
eq(T().panel().counters.players.text:GetText(), "2 joueurs", "the band counts the available players")
WoW.click(row("H:players"))
check(row("H:players").el.folded, "Joueurs disponibles folded")
WoW.click(T().panel().counters.players)
check(not row("H:players").el.folded, "  a click on 2 joueurs unfolds it")
local ek = keyOf("player", function(el) return not el.me end)
do
    -- An available player's row: line 1 the name and level whole in their
    -- column, the role slots after it, what they look for, the age; no
    -- note, no second line.
    local P, pr = PP.GroupesPanel, row(ek)
    local S, PL = P.STYLE, P.PLAYER
    local pc = P.PlayerColumns(pr:GetWidth())
    eq(pr.el.h, P.H.player, "an available player without a note: one line")
    check(not pr.note:IsShown(), "  no note line")
    eq(pr.name:GetWidth(), 0, "  the name its own width, not cut")
    local _, _, _, nx, ny = pr.name:GetPoint(1)
    eq(nx .. "," .. ny, PL.x .. "," .. PL.mid1, "  on line 1")
    local function slotX(r, i)
        if not r.roles[i].icon:IsShown() then return "-" end
        local _, _, _, x, y = r.roles[i].icon:GetPoint(1)
        check(y == PL.mid1, "  each role on line 1")
        return tostring(x - pc.roles)
    end
    local sl = P.ROLE_SLOT
    eq(slotX(pr, 1) .. "|" .. slotX(pr, 2) .. "|" .. slotX(pr, 3), "0|" .. sl .. "|-",
       "  tank and healer in their own slots, damage's left empty")
    check(not pr.roles[1].count:IsShown() and not pr.roles[2].count:IsShown(), "  no counts")
    check(pc.roles >= PL.x + S.playerName + PL.nameGap, "  the slots after the name's column")
    local _, _, _, wx, wy = pr.what:GetPoint(1)
    eq(wx, pc.roles + P.ROLE_TRIO + PL.whatGap, "  what they look for after the third slot, wherever it is filled")
    check(wy == PL.mid1 and wx + pr.what:GetWidth() <= pc.age - S.colGap, "  before the age")
    local _, _, ap, ax, ay = pr.age:GetPoint(1)
    check(ap == "TOPLEFT" and ax == pc.right and ay == PL.mid1 and pr.age:IsShown(), "  the age at the right end")
    check(not pr.invite:IsShown(), "  browsing: no Inviter")
    -- Joueurs disponibles' headings in its own bar, over their columns.
    local h = row("H:players")
    eq(h.pcols.roles:GetText() .. "|" .. h.pcols.what:GetText() .. "|" .. h.pcols.age:GetText(),
       "Rôles|Activité|Depuis", "the players' headings, in the section's bar")
    eq(h.el.h, P.H.header, "  no row of their own")
    local _, _, _, rcx = h.pcols.roles:GetPoint(1)
    local titleEnd = P.HEAD_X.fold + h.title:GetUnboundedStringWidth() + P.HEAD_X.count + h.count:GetUnboundedStringWidth()
    local rw = h.pcols.roles:GetUnboundedStringWidth()
    check(rcx - rw / 2 >= titleEnd + S.headGap, "  Rôles clear of the title and its count")
    check(rcx - rw / 2 >= pc.roles and rcx + rw / 2 <= pc.roles + P.ROLE_TRIO, "  and over the role slots")
    local _, _, _, whx = h.pcols.what:GetPoint(1)
    eq(whx, pc.what, "  Activité where what they look for starts")
    local _, _, agp, agx = h.pcols.age:GetPoint(1)
    check(agp == "LEFT" and agx == pc.right, "  Depuis right-aligned over the ages")
end
local menus = {}
local realMenu = PP.API.MemberMenu
PP.API.MemberMenu = function(name) menus[#menus + 1] = name; return true end
WoW.click(row(ek), "LeftButton")
eq(WoW.tells[1], "Émile Côté", "a click on an available player: the whisper box")
WoW.click(row(ek), "RightButton")
eq(menus[1], "Émile Côté", "  a right-click: the member menu")
PP.API.MemberMenu = realMenu

--------------------------------------------------------------------------------
-- The language
--------------------------------------------------------------------------------

from("Carl Martin", "GL", GL(100, 799, "d", { t = 1, h = 1, d = 1 }, 2, 15))
SlashCmdList.PARSEPARTOUT("langue en")
WoW.advance(1)
eq(page.title:GetText(), "Guild groups", "/pp langue en: the title in English")
eq(row("H:groups").title:GetText(), "Recruiting", "  the sections")
eq(T().panel().counters.groups.text:GetText(), "1 Group", "  the counters")
eq(row(listingKey(799)).name:GetText(), "Mortemines", "  the instance stays the client's")
SlashCmdList.PARSEPARTOUT("langue fr")
WoW.advance(1)

--------------------------------------------------------------------------------
-- The demo, through the real opener
--------------------------------------------------------------------------------

fresh()
WoW.addonSent = {}
SlashCmdList.PARSEPARTOUT("demo")
check(not PP.GroupesDemo.Active(), "/pp demo on a release build: no demo")

fresh({ dev = true })
HideUIPanel(finder)
WoW.addonSent = {}
WoW.partyInvites = {}
SlashCmdList.PARSEPARTOUT("demo")
WoW.advance(1)
check(PP.GroupesDemo.Active(), "/pp demo on a dev build: the demo")
check(finder:IsShown() and page:IsShown(), "  opened through the real opener, on our page")
eq(T().panel().demo:GetText(), "DÉMO", "  the band says so")
check(listingKey(799) ~= nil, "  invented listings, by the client's names")
WoW.advance(10)
eq(boardSent(), 0, "  nothing of the board sent (no query, no application)")
local menus2 = 0
PP.API.MemberMenu = function() menus2 = menus2 + 1; return true end
WoW.click(row(listingKey(799)), "RightButton")
eq(menus2, 0, "  its rows have no member menu")
PP.API.MemberMenu = realMenu

fresh({ dev = true })
WoW.addonSent = {}                            -- the live page's own query, before the demo
SlashCmdList.PARSEPARTOUT("demo groupe")
WoW.advance(1)
WoW.click(footer().left)
local dform = PP.GroupesForm._test.ui().publish
local chips = 0
for _, c in ipairs(dform.chips) do if c:IsShown() then chips = chips + 1 end end
eq(chips, 3, "the group scenario: three members as chips")
WoW.click(dform.foot.go)
WoW.advance(10)
local apk = keyOf("applicant")
check(apk ~= nil, "  invented applicants arrive")
WoW.click(row(apk).invite)
eq(#WoW.partyInvites, 0, "  Inviter invites nobody")
WoW.advance(4)
eq(boardSent(), 0, "  and nothing leaves")
HideUIPanel(finder)
check(not PP.GroupesDemo.Active(), "the page hides: the demo ends")
check(PP.GroupesLive.Source().live, "  the live board is the source again")

fresh({ dev = true })
WoW.level = 47
SlashCmdList.PARSEPARTOUT("demo")
WoW.advance(1)
check(listingKey(808) ~= nil, "the demo at the character's level: a group for 44 shows to a 47")
check(listingKey(813) == nil, "  a group for 55 doesn't")
SlashCmdList.PARSEPARTOUT("demo vide")
WoW.advance(1)
eq(kinds(), "welcome", "/pp demo vide: the empty board")

fresh({ dev = true })
SlashCmdList.PARSEPARTOUT("demo plein")
WoW.advance(1)
WoW.click(footer().left)
do
    local pform = PP.GroupesForm._test.ui().publish
    local count, right = 0, 0
    for _, c in ipairs(pform.chips) do
        if c:IsShown() then
            count = count + 1
            local _, _, _, x = c:GetPoint(1)
            right = x + c:GetWidth()
        end
    end
    eq(count, 5, "/pp demo plein: five members")
    check(right <= PP.GroupesForm.WIDTH - 4, "  side by side within the form")
    eq(pform.problem:GetText(), "Indiquez au moins un rôle recherché.", "  no free spot: said")
end
fresh({ dev = true })
SlashCmdList.PARSEPARTOUT("demo raid")
WoW.advance(1)
WoW.click(footer().left)
do
    local rform = PP.GroupesForm._test.ui().publish
    check(not rform.chips[1]:IsShown() and rform.bigText:GetText():find("24 membres", 1, true) ~= nil,
          "a raid: its members counted on one line, no elements")
    local est = false
    for _, st in ipairs(rform.steppers) do est = est or st.have:GetText():find("^~%d%d?$") ~= nil end
    check(est, "  its counts estimated from the classes: ~n")
end

--------------------------------------------------------------------------------
-- Votre groupe: elements as wide as their names; roles estimated, set,
-- unknown
--------------------------------------------------------------------------------

do
    local G, m = PP.GroupesForm, PP.GroupesForm._test.ui().publish.measure
    local w = 430
    local room = function(n) return w - (n - 1) * G.LAYOUT.chipGap - n * G.CHIP_FIXED end
    local shown = G.ChipNames({ "Aline Dubois", "Kira Orage" }, w, m)
    eq(shown[1] .. "|" .. shown[2], "Aline Dubois|Kira Orage", "ChipNames: whole names when they fit")
    -- (the stub's 7 px a byte: the first names take 123, the full ones 305)
    shown = G.ChipNames({ "Aline Dubois", "Kira Orage", "Hugo Sapin", "Léa Frêne" }, 4 * G.CHIP_FIXED + 3 * 4 + 130, m)
    eq(table.concat(shown, "|"), "Aline|Kira|Hugo|Léa", "  else first names")
    check(not (shown.cut[1] or shown.cut[2] or shown.cut[3] or shown.cut[4]), "  whole")
    local long = { "Marie-Évangéline Bouleau-Tremblay", "Jean-Sébastien Létourneau-Gagnon", "Aline Dubois", "Kira Orage" }
    local ws
    shown, ws = G.ChipNames(long, w, m)
    local sum = 0
    for _, x in ipairs(ws) do sum = sum + x end
    check(sum <= room(4), "  else cut to fit: " .. sum .. " <= " .. room(4))
    check(shown[3] == "Aline" and not shown.cut[3] and not shown.cut[4], "  the short ones whole")
    m:SetText("Aline")
    eq(ws[3], math.ceil(m:GetUnboundedStringWidth()) + 1, "  at their own width")
    m:SetText("")
    check(ws[1] > math.floor(room(4) / 4), "  the long ones sharing what they leave")
    check(shown.cut[1] and shown.cut[2], "  the long ones sharing the rest")
end

fresh()
WoW.group = { leader = true, units = {
    { guid = PP.Roster.Lookup("Carl Martin").guid, name = "Carl Martin", class = "WARRIOR" },
    { guid = DENISE, name = "Denise Roy" } } }          -- a member whose class can't be read
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.step(1.1)
WoW.click(footer().left)
do
    local pf = PP.GroupesForm._test.ui().publish
    local function haves()
        local out = {}
        for _, st in ipairs(pf.steppers) do out[#out + 1] = st.have:GetText() end
        return table.concat(out, " ")
    end
    eq(haves(), "~1 — 1", "a warrior's tank estimated: ~1; the unreadable member apart")
    WoW.enter(pf.steppers[1].haveHit)
    eq(tipText(), "Rôles estimés\nEstimés d'après la classe : 1\nCliquez sur un membre pour confirmer son rôle.",
       "  its tooltip says how many are estimated")
    WoW.leave(pf.steppers[1].haveHit)
    eq(pf.status:GetText(), "1 rôle inconnu", "  the role nobody knows, said apart")
    local carl, denise = pf.chips[2], pf.chips[3]
    check(carl.hl:GetAlpha() > 0, "  a warrior's element lit under the pointer: two roles")
    check(not denise.role:IsShown(), "  no role guessed for an unreadable class")
    eq(denise.class:GetTexture(), PP.GroupesForm.UNKNOWN_ICON, "  a question mark for its class")
    WoW.click(carl)
    eq(haves(), "— — 2", "Carl set to damage: counted, known")
    WoW.click(denise)
    eq(haves(), "1 — 2", "the unreadable member set to tank: counted")
    local r, g, b = pf.steppers[1].have:GetTextColor()
    eq(r .. "," .. g .. "," .. b, "1,1,1", "  in white, now known")
    eq(pf.status:GetText(), "", "  nothing unknown left")
    check(denise.role:IsShown(), "  its role shown")
    WoW.click(pf.steppers[2].dec)
    check(pf.reset:IsShown(), "the roles wanted changed by hand")
    WoW.click(pf.reset)
    eq(haves(), "1 — 2", "Rétablir les rôles suggérés keeps the members' roles")
end
PP.GroupesForm.Close()
WoW.group = nil
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.step(1.1)

--------------------------------------------------------------------------------
-- An application closed by a full group
--------------------------------------------------------------------------------

fresh()
from("Carl Martin", "GL", GL(100, 799, "d", { t = 1, h = 1, d = 1 }, 2, 15))
WoW.click(row(listingKey(799)), "LeftButton")
WoW.click(row(listingKey(799) .. ":a").go)
from("Carl Martin", "GX", { id = 100, reason = "f" })
local rk = keyOf("result")
check(rk ~= nil, "the group filled: a result line")
eq(rk and row(rk).text:GetText(), "Groupe complet · Candidature fermée", "  that says so")

-- A leader's next listing carries nothing of the one applied to (Codex, #56).
fresh()
from("Carl Martin", "GL", GL(100, 799, "d", { t = 1, h = 1, d = 1 }, 2, 15))
WoW.click(row(listingKey(799)), "LeftButton")
WoW.click(row(listingKey(799) .. ":a").go)
from("Carl Martin", "GX", { id = 100, reason = "x" })
from("Carl Martin", "GL", GL(200, 839, "r", { t = 2, h = 4, d = 9 }, 25, 0))
local rk2 = keyOf("result")
check(rk2 ~= nil, "a take-down, then the leader's raid: the answer on a line of its own")
eq(rk2 and row(rk2).name:GetText(), "Groupe de Carl Martin", "  named from its leader, never from the raid")
local raidRow = row(listingKey(839))
check(raidRow ~= nil and not raidRow.el.withApp and raidRow.el.l.app == nil, "  the raid's row carries no application")
PP.GroupesPanel.SetActFilter("d")
check(listingKey(839) == nil, "  and the filters apply to it")
PP.GroupesPanel.SetActFilter("all")

-- A failed application: OK clears it (Codex, #56).
fresh()
from("Carl Martin", "GL", GL(100, 799, "d", { t = 1, h = 1, d = 1 }, 2, 15))
WoW.click(row(listingKey(799)), "LeftButton")
WoW.lockdown = true
WoW.click(row(listingKey(799) .. ":a").go)
WoW.lockdown = false
local fk = listingKey(799)
check(row(fk).el.l.app ~= nil and row(fk).el.l.app.state == "failed", "an application the game blocked: failed")
eq(row(fk).withdraw:GetText(), "OK", "  its line offers OK")
WoW.click(row(fk).withdraw)
check(row(listingKey(799)).el.l.app == nil, "  OK clears it")
check(not row(listingKey(799)).st:IsShown(), "  and its line")

--------------------------------------------------------------------------------
-- Joueurs disponibles: a note on a second line, fixed role slots, the
-- headings in the bar, Inviter under a leader's pointer
--------------------------------------------------------------------------------

fresh()
do
    local P = PP.GroupesPanel
    local PL, S = P.PLAYER, P.STYLE
    local CARL = PP.Roster.Lookup("Carl Martin").guid
    from("Carl Martin", "GL", GL(301, 799, "d", { t = 1, h = 1, d = 1 }, 2, 15))
    check(not row("H:players").pcols.roles:IsShown(), "nobody available: no headings over nothing")
    check(row("H:players").title:IsShown(), "  the bar itself kept")
    local NOTE = "soins ou dégâts, dispo jusqu'à minuit, vocal ok"
    from("Denise Roy", "LF", { id = 700, rev = 700, kind = "d", activity = 813, roles = "hd", age = 0, note = NOTE })
    from("Émile Côté", "LF", { id = 701, rev = 701, kind = "a", activity = 0, roles = "thd", age = 0, note = "" })
    from("Carl Martin", "LF", { id = 702, rev = 702, kind = "d", activity = 0, roles = "d", age = 0, note = "" })
    local function prow(guid) return row(keyOf("player", function(el) return el.f.guid == guid end)) end
    local function slots(r)
        local pc = P.PlayerColumns(r:GetWidth())
        local out = {}
        for i = 1, 3 do
            local ic = r.roles[i].icon
            if ic:IsShown() then
                local _, _, _, x = ic:GetPoint(1)
                out[i] = tostring((x - pc.roles) / P.ROLE_SLOT + 1)
            else
                out[i] = "-"
            end
        end
        return table.concat(out)
    end
    local dr, er, cr = prow(DENISE), prow(EMILE), prow(CARL)
    eq(slots(dr) .. " " .. slots(er) .. " " .. slots(cr), "-23 123 --3",
       "the role slots fixed: healing second, damage third, a role not offered left empty")
    eq(dr.el.h, P.H.playerNote, "a note: the row two lines high")
    eq(er.el.h .. "," .. cr.el.h, P.H.player .. "," .. P.H.player, "  none: one line")
    check(dr.note:IsShown() and dr.note:GetText() == NOTE, "  the note on line 2, whole")
    local pc = P.PlayerColumns(dr:GetWidth())
    local _, _, _, nx, ny = dr.note:GetPoint(1)
    check(nx == PL.x and ny == PL.mid2, "  under the name, after the class icon")
    eq(dr.note:GetWidth(), pc.noteW, "  to the row's end, so the client cuts it only past there")
    eq(dr.note:GetFontObject(), S.font.note[1], "  in the recruiting notes' font")
    local r1, g1, b1 = dr.note:GetTextColor()
    eq(r1 .. "," .. g1 .. "," .. b1, table.concat(S.font.note[3], ","), "  and colour")
    local _, _, _, wx = dr.what:GetPoint(1)
    local _, _, _, wx2 = cr.what:GetPoint(1)
    eq(wx, wx2, "what they look for in one column, whatever the roles")
    eq(dr.what:GetText(), "Haches-Tripes (est)", "  the client's name for the instance")
    local players = {}
    for _, k in ipairs(T().shown()) do if row(k).el.kind == "player" then players[#players + 1] = row(k) end end
    eq(#players, 3, "three available players")
    for i = 2, #players do
        eq(players[i].top, players[i - 1].top + players[i - 1].el.h + S.rowGap, "  row " .. i .. " where the last ends")
    end
    WoW.enter(dr)
    check(tipText():find(NOTE, 1, true) ~= nil, "the tooltip has the note whole")
    check(tipText():find("Clic : chuchoter", 1, true) ~= nil and tipText():find("Inviter", 1, true) == nil,
          "  browsing: the whisper and the menu, no Inviter")
    check(not dr.invite:IsShown() and dr.age:IsShown(), "  nothing appears under the pointer")
    WoW.leave(dr)
    -- A pooled row drawn for another player keeps nothing of the last one.
    P.DrawRow(er, dr.el)
    check(er.note:IsShown() and er.note:GetText() == NOTE and slots(er) == "-23", "a one-line row drawn for a noted player")
    P.DrawRow(er, cr.el)
    check(not er.note:IsShown() and slots(er) == "--3", "  and back: no note, its slots cleared")
    local heldEl = {}
    for k, v in pairs(dr.el) do heldEl[k] = v end
    heldEl.h = P.H.player
    P.DrawRow(er, heldEl)
    check(not er.note:IsShown(), "  a row held one line high when a note arrives: no note over the next row")
    P.Redraw(true)
    -- The headings in Joueurs disponibles' own bar, over their columns.
    local h = row("H:players")
    eq(h.pcols.roles:GetText() .. "|" .. h.pcols.what:GetText() .. "|" .. h.pcols.age:GetText(),
       "Rôles|Activité|Depuis", "the players' headings in the section's bar")
    check(h.pcols.roles:IsShown() and h.pcols.what:IsShown() and h.pcols.age:IsShown(), "  shown over rows")
    eq(h:GetHeight(), P.H.header, "  the bar keeps its height: no row of their own")
    local _, _, _, rcx = h.pcols.roles:GetPoint(1)
    local titleEnd = P.HEAD_X.fold + h.title:GetUnboundedStringWidth() + P.HEAD_X.count + h.count:GetUnboundedStringWidth()
    local rw = h.pcols.roles:GetUnboundedStringWidth()
    check(rcx - rw / 2 >= titleEnd + S.headGap, "  Rôles clear of the title and its count")
    check(rcx - rw / 2 >= pc.roles and rcx + rw / 2 <= pc.roles + P.ROLE_TRIO, "  and over the role slots")
    local _, _, _, whx = h.pcols.what:GetPoint(1)
    eq(whx, pc.what, "  Activité where what they look for starts")
    local _, _, agp, agx = h.pcols.age:GetPoint(1)
    check(agp == "LEFT" and agx == pc.right, "  Depuis right-aligned over the ages")
    -- With a two-digit count too (the slots' place is measured for it).
    local el99 = {}
    for k, v in pairs(h.el) do el99[k] = v end
    el99.count = 99
    P.DrawRow(h, el99)
    titleEnd = P.HEAD_X.fold + h.title:GetUnboundedStringWidth() + P.HEAD_X.count + h.count:GetUnboundedStringWidth()
    _, _, _, rcx = h.pcols.roles:GetPoint(1)
    check(rcx - rw / 2 >= titleEnd + S.headGap and rcx + rw / 2 <= pc.roles + P.ROLE_TRIO,
          "  (99): Rôles still clear of the title, still over the slots")
    el99.count = 999
    P.DrawRow(h, el99)
    titleEnd = P.HEAD_X.fold + h.title:GetUnboundedStringWidth() + P.HEAD_X.count + h.count:GetUnboundedStringWidth()
    _, _, _, rcx = h.pcols.roles:GetPoint(1)
    check(rcx - rw / 2 >= titleEnd + S.headGap, "  (999): moved right, never on the title")
    P.Redraw(true)
    -- A name longer than its column: cut there, the slots where they are.
    local long = { guid = "Player-1-00000LNG", name = "Marie-Évangéline Bouleau-Tremblay", kind = "d", activity = 0,
                   roles = "d", note = "", start = GetTime() }
    P.DrawRow(cr, { kind = "player", key = "F:long", f = long, h = P.H.player })
    check(cr.name:GetWidth() > 0 and cr.name:GetWidth() <= pc.nameW, "a long name cut at its column")
    eq(slots(cr), "--3", "  its role in its slot")
    P.Redraw(true)
    WoW.click(h)
    check(row("H:players").el.folded and not row("H:players").pcols.roles:IsShown(), "  folded: the bar alone")
    WoW.click(row("H:players"))

    -- A group without a minimum level or a maximum size.
    from("Denise Roy", "GL", GL(300, 0, "a", { t = 0, h = 0, d = 2 }, 2, 0, "quêtes élites"))
    local ar, mr = row(listingKey(0)), row(listingKey(799))
    eq(ar.min:GetText(), "—", "no minimum level: a dash, not a blank")
    eq(select(1, ar.min:GetTextColor()), S.font.sep[3][1], "  subdued")
    eq(mr.min:GetText() .. ":" .. select(1, mr.min:GetTextColor()), "15+:1", "a minimum level: in white")
    P.DrawRow(mr, ar.el)
    eq(select(1, mr.min:GetTextColor()), S.font.sep[3][1], "  a pooled row: the dash's colour")
    P.DrawRow(mr, row(listingKey(799)).el)
    eq(select(1, mr.min:GetTextColor()), 1, "  and white again")
    P.Redraw(true)
    eq(ar.size:GetText(), "2", "no maximum size: the members so far")
    WoW.enter(ar)
    local tip = tipText()
    check(tip:find("Autre · aucun niveau minimum", 1, true) ~= nil, "  the tooltip: no minimum level")
    check(tip:find("Groupe de 2, sans taille maximale · recherche 2 Dégâts", 1, true) ~= nil, "  and what the size means")
    WoW.leave(ar)
    check(row("H:groups").cols.size:IsShown(), "groups recruiting: their headings")

    -- A leader: Inviter under the pointer only, in the age's place.
    eq(#WoW.partyInvites, 0, "nobody invited by itself")
    WoW.click(footer().left)
    WoW.click(PP.GroupesForm._test.ui().publish.foot.go)
    check(PP.GroupesLive.Core().Model().mine ~= nil, "a listing posted: leading")
    dr = prow(DENISE)
    check(dr.el.leading, "  Denise's row under a leader")
    check(not dr.invite:IsShown() and dr.age:IsShown(), "  Inviter hidden until the pointer comes")
    local pcI = P.PlayerColumns(dr:GetWidth(), true)
    check(pcI.whatW < pc.whatW and dr.what:GetWidth() <= pcI.whatW,
          "  what they look for stops before Inviter's place, under the pointer or not")
    WoW.enter(dr)
    check(dr.invite:IsShown() and not dr.age:IsShown(), "  under the pointer: Inviter in the age's place")
    local _, _, ip, ix, iy = dr.invite:GetPoint(1)
    check(ip == "TOPLEFT" and ix == pcI.right and iy == PL.mid1, "  at line 1's right end")
    eq(dr.invite:GetText(), "Inviter", "  so named")
    tip = tipText()
    check(tip:find("Inviter, à droite : l'invitation du jeu", 1, true) ~= nil and tip:find("Clic : chuchoter", 1, true) ~= nil,
          "  the tooltip names both actions")
    dr._mouseOver = true
    WoW.leave(dr)
    check(dr.invite:IsShown(), "  moving onto Inviter keeps it")
    WoW.enter(dr.invite)
    check(tipText():find("Inviter, à droite", 1, true) ~= nil, "  its tooltip the row's")
    dr._mouseOver = false
    WoW.leave(dr.invite)
    check(not dr.invite:IsShown() and dr.age:IsShown(), "  leaving the row: gone, the age back")
    eq(#WoW.partyInvites, 0, "  hovering invites nobody")
    WoW.enter(dr)
    WoW.click(dr.invite)
    eq(#WoW.partyInvites, 1, "Inviter: one game invite")
    eq(WoW.partyInvites[1], "Denise Roy", "  to that player")
    WoW.leave(prow(DENISE))
    WoW.click(prow(EMILE), "LeftButton")
    eq(WoW.tells[#WoW.tells], "Émile Côté", "  a click on the row still whispers")
    eq(#WoW.partyInvites, 1, "  and invites nobody")
end

-- In a group, Groupes compatibles hides every group: said plainly, with a way
-- to look anyway; applying stays refused. The other empty states stay theirs.
fresh()
do
    from("Carl Martin", "GL", GL(100, 799, "d", { t = 1, h = 1, d = 1 }, 2, 15))
    from("Denise Roy", "LF", { id = 700, rev = 700, kind = "d", activity = 0, roles = "h", age = 0, note = "" })
    PP.GroupesPanel.SetActFilter("d")
    WoW.group = { leader = false, units = { { guid = EMILE, name = "Émile Côté", class = "DRUID" } } }
    WoW.fire("GROUP_ROSTER_UPDATE")
    WoW.step(1.1)
    local x = row("X:groups")
    check(x ~= nil and x.el.grouped, "in a group, every group hidden: the grouped state")
    eq(x.text:GetText(), "Vous êtes déjà dans un groupe.", "  said plainly")
    eq(x.why:GetText(), "Vous pouvez consulter les autres groupes de la guilde.", "  with what one can do")
    eq(x.reset.text:GetText(), "Tout afficher", "  and its action")
    local gh = row("H:groups")
    check(not gh.cols.size:IsShown() and not gh.cols.need:IsShown() and not gh.cols.age:IsShown(),
          "  no column headings over no row")
    eq(gh.title:GetText() .. " " .. gh.count:GetText(), "Recrutement (0)", "  the title and its count kept")
    check(gh.toggle:IsShown(), "  and its +/-")
    WoW.click(x.reset)
    local lk = listingKey(799)
    check(lk ~= nil, "Tout afficher: the guild's groups shown")
    check(ParsePartoutDB.groups.compat ~= false and ParsePartoutDB.groups.act == "d",
          "  Groupes compatibles and the activity left as saved")
    check(row("H:groups").cols.size:IsShown(), "  the headings back over the rows")
    WoW.click(row(lk), "LeftButton")
    check(row(lk .. ":a") == nil, "  applying still refused in a group")
    WoW.enter(row(lk))
    check(tipText():find("Vous êtes déjà dans un groupe.", 1, true) ~= nil, "  the tooltip says why")
    WoW.leave(row(lk))
    T().view.showAll = false
    PP.GroupesPanel.SetActFilter("r")
    x = row("X:groups")
    check(x ~= nil and not x.el.grouped, "the Activity filter too: not the grouped state")
    eq(x.why:GetText(), "Le filtre Activité masque les autres groupes.", "  its own message")
    eq(x.reset.text:GetText(), "Réinitialiser les filtres", "  and its own action")
    from("Denise Roy", "GL", GL(301, 839, "r", { t = 2, h = 4, d = 9 }, 25, 30))
    x = row("X:groups")
    check(x ~= nil and not x.el.grouped, "both filters hiding: not the grouped state either")
    eq(x.why:GetText(), "Masqués par Groupes compatibles : vous êtes déjà dans un groupe.", "  the reasons, with Réinitialiser")
    PP.GroupesPanel.SetActFilter("all")
    WoW.group = nil
    WoW.fire("GROUP_ROSTER_UPDATE")
    WoW.step(1.1)
    check(listingKey(799) ~= nil and row("X:groups") == nil, "out of the group: the group shown again")
    from("Carl Martin", "GX", { id = 100, reason = "x" })
    from("Denise Roy", "GX", { id = 301, reason = "x" })
    local e = row("E:groups")
    eq(e and e.text:GetText(), "Aucun groupe de la guilde ne recrute pour l'instant.", "no group at all: said so")
    check(not row("H:groups").cols.size:IsShown(), "  no headings")
    check(row("H:players").pcols.roles:IsShown(), "  the players' still over their row")
end

done("test_groupes_ui")
