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
    local P = PP.GroupesPanel
    local cols, C, S = P.Columns(r:GetWidth()), P.COLS, P.STYLE
    local m = T().panel().measure
    local function w(key, text) P.SetStyle(m, key); m:SetText(text); return m:GetUnboundedStringWidth() end
    check(C.size.w >= w("number", "38/40") and C.min.w >= w("number", "60+"), "the columns hold 38/40 and 60+")
    check(C.need.w >= 3 * (S.role + 1 + w("count", "10")), "  three roles with two-digit counts")
    check(C.size.w >= w("col", "Taille") + P.ARROW_ROOM, "  a sortable label and its arrow")
    check(cols.size + C.size.w <= cols.min and cols.min + C.min.w <= cols.need and cols.need + C.need.w <= cols.age
          and cols.age + C.age.w <= r:GetWidth(), "  side by side, inside the row")
    check(P.TEXT_X + cols.textW <= cols.size - S.colGap, "  the text stops before the first column")
    check(r.name:GetWidth() <= cols.textW, "  the instance's name inside it")
    check(r.leader:GetWidth() + r.note:GetWidth() <= cols.textW, "  the leader's line too")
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
    local S = PP.GroupesPanel.STYLE
    local want = S.thumb.w / S.thumb.h
    local info = WoW.atlases["groupfinder-button-dungeons"]
    local c = row(unknown).thumb._texCoord
    check(c[1] >= info.leftTexCoord and c[2] <= info.rightTexCoord and c[3] >= info.topTexCoord
          and c[4] <= info.bottomTexCoord, "no loading screen: the kind's banner, cropped inside its atlas")
    local aw = (c[2] - c[1]) / (info.rightTexCoord - info.leftTexCoord) * info.width
    local ah = (c[4] - c[3]) / (info.bottomTexCoord - info.topTexCoord) * info.height
    check(math.abs(aw / ah - want) < 0.01, "  at the thumbnail's aspect")
    local l = row(k).thumb._texCoord
    check(math.abs((l[2] - l[1]) * PP.GroupesPanel.LOADING_ASPECT / (l[4] - l[3]) - want) < 0.01,
          "a loading screen: cropped at the thumbnail's aspect")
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
    local w, tw = PP.GroupesPanel.COLS.age.w, col.text:GetUnboundedStringWidth()
    check(col.arrow:IsShown() and rel == col and rp == "LEFT" and ax >= w / 2 + tx + tw / 2 + 1,
          "the sort arrow sits after its label, never on it")
    check(ax + 8 <= w, "  inside its column")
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
eq(form.secNeed.right:GetText(), "4 / 4 places", "  against the free spots")
check(not form.steppers[3].inc:IsEnabled(), "  no more than the free spots: + disabled")
WoW.click(form.steppers[3].dec)
eq(steps(), "1/1/1", "a value set by hand")
check(form.steppers[3].mark:IsShown(), "  marked")
check(form.reset:IsShown(), "  Rétablir la suggestion offered")
WoW.click(form.reset)
eq(steps(), "1/1/2", "Rétablir: the suggestion again")
check(not form.steppers[3].mark:IsShown(), "  unmarked")

-- A raid: the template minus the player, capped at the free spots.
WoW.click(form.kinds[2])
eq(PP.GroupesForm._test.form().activity, 839, "Raid: its first instance")
eq(steps(), "4/8/27", "  4/8/28 minus the player's damage")
-- The conflict: the hand's values over the free spots block Publier.
local f0 = PP.GroupesForm._test.form()
f0.manual = { t = 10, h = 10, d = 30 }
PP.GroupesForm.Draw()
check(form.problem:GetText():find("Trop de rôles recherchés", 1, true) ~= nil, "too many roles: said")
check(not form.foot.go:IsEnabled(), "  and Publier disabled")
f0.manual = {}
WoW.click(form.kinds[1])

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

done("test_groupes_ui")
