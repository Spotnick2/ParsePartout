-- The group board's alerts and counts (#6, PR D; docs/GROUPES.md, "Alerts
-- and counts"): a new applicant's chat line with its [Voir] link and the
-- sound (at most one in 15 s, each its own setting, greyed out under the
-- board's switch); the count of what is new on our finder tab and the
-- minimap button, with its tooltip line; what the list's viewport shows is
-- seen, nothing else; the minimap's clicks and a [Voir] click open the
-- finder at their target, revealed and scrolled to; an old link never names
-- a newer entry; the switch and a guild change clear it all.
-- Names are invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

CLASS_ICON_TCOORDS = { WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 },
                       PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, DRUID = { 0.7421875, 0.98828125, 0, 0.25 } }
RAID_CLASS_COLORS = { WARRIOR = { colorStr = "ffc69b6d" }, MAGE = { colorStr = "ff3fc7eb" },
                      PRIEST = { colorStr = "ffffffff" }, DRUID = { colorStr = "ffff7c0a" } }

local ACTIVITIES = {
    [799] = { fullName = "Les Mortemines", shortName = "Mortemines", categoryID = 2, maxNumPlayers = 5,
              minLevel = 0, minLevelSuggestion = 15, orderIndex = 1 },
    [808] = { fullName = "Zul’Farrak", shortName = "", categoryID = 2, maxNumPlayers = 5,
              minLevel = 0, minLevelSuggestion = 44, orderIndex = 2 },
    [839] = { fullName = "Cœur du Magma", shortName = "", categoryID = 114, maxNumPlayers = 40,
              minLevel = 0, minLevelSuggestion = 60, orderIndex = 1 },
}
local DENISE, EMILE, FELIX, GAELLE = "Player-1-0000D0E1", "Player-1-0000E111", "Player-1-0000F311", "Player-1-0000A311"
local sounds = {}
PlaySound = function(kit, channel) sounds[#sounds + 1] = tostring(kit) .. " " .. tostring(channel) end

local finder, fx, PP
local function fresh(opts)
    opts = opts or {}
    WoW.reset({ releaseNames = true })
    WoW.newGameTooltip()
    WoW.locale = "frFR"
    WoW.roles = { false, false, true }          -- a mage: damage only
    WoW.class = "MAGE"
    for id, a in pairs(ACTIVITIES) do WoW.activities[id] = a end
    for _, m in ipairs({ { "Denise Roy", 38, "PRIEST", DENISE }, { "Émile Côté", 45, "DRUID", EMILE },
                         { "Félix Gagnon", 50, "WARRIOR", FELIX }, { "Gaëlle Roy", 30, "WARRIOR", GAELLE } }) do
        table.insert(WoW.guild.members, { name = m[1], rank = 3, level = m[2], class = m[3], online = true, guid = m[4] })
    end
    WoW.addonVersion = "1.2.0"
    ParsePartout, ParsePartoutDB = nil, nil
    WoW.ldb, WoW.ldbi = nil, nil                 -- a fresh broker: the button's name free again
    sounds = {}
    finder, fx = newLFGParentFrame()
    PP = loadAddon({ db = opts.db })
    WoW.advance(2)                               -- the roster read
    newChat()
    return PP
end
local function from(name, kind, m, channel)
    WoW.fire("CHAT_MSG_ADDON", "ParsePartout", ParsePartout.Groupes.Line(kind, m), channel or "GUILD", name, name, 0, 0, "", 0)
    WoW.advance(1)
end
local function core() return PP.GroupesLive.Core() end
local function post()
    check(core().List({ kind = "d", activity = 808, need = { t = 1, h = 1, d = 2 }, minLevel = 0, note = "" }), "the player posts")
    WoW.advance(1)
    return core().Model().mine.id
end
local function apply(name, id, op, role) from(name, "GA", { id = id, op = op, role = role, note = "" }, "WHISPER") end
local function gl(id, activity, kind) return { id = id, rev = id, kind = kind or "d", activity = activity,
                                               need = { t = 0, h = 1, d = 2 }, size = 2, minLevel = 0, age = 0, note = "" } end
-- The count as the tab and the button have it; a filter changed from a test
-- (the band only exists on the shown page) is counted afresh.
local function count() return PP.GroupesLive.Recount().n end
local function tabCount()
    local fs = PP.FinderTab._test.tab().count
    return fs:IsShown() and fs:GetText() or ""
end
local function mapCount()
    local fs = PP.MinimapButton._test.countText()
    return fs:IsShown() and fs:GetText() or ""
end
local function T() return PP.GroupesPanel._test end
-- How often the live model is built by fn.
local function models(fn)
    local c, n = core(), 0
    local real = c.Model
    c.Model = function(...) n = n + 1 return real(...) end
    fn()
    c.Model = real
    return n
end
local function setHeight(h) T().panel().scroll:SetHeight(h) end
local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1")) end
local function tip()
    local t = { lines = {} }
    function t:AddLine(text) self.lines[#self.lines + 1] = plain(text) end
    PP.MinimapButton._test.launcher.OnTooltipShow(t)
    return table.concat(t.lines, "|")
end
local mapButton = function() return WoW.ldbi.buttons.ParsePartout end
local function mapClick(mouse) mapButton():GetScript("OnClick")(mapButton(), mouse or "LeftButton") end

--------------------------------------------------------------------------------
-- A new applicant: the line, its [Voir], the sound
--------------------------------------------------------------------------------

fresh()
local id = post()
apply("Denise Roy", id, 10, "h")
local lines = newChat()
eq(#lines, 1, "a new applicant: one chat line")
local line = lines[1] or ""
check(plain(line):find("Denise Roy postule comme Soigneur pour Zul’Farrak. [Voir]", 1, true) ~= nil,
      "  who, as what, for which instance, then [Voir] [" .. plain(line) .. "]")
local n1 = line:match("|Haddon:ParsePartout:g:(%d+)|h%[Voir%]|h")
check(n1 ~= nil, "  [Voir] is our addon link, a session number")
check(not line:find(DENISE, 1, true), "  never the GUID in the link")
eq(table.concat(sounds, ","), "8960 SFX", "  and the ready check's sound")
apply("Émile Côté", id, 11, "t")
eq(#newChat(), 1, "a second applicant: a line")
eq(#sounds, 1, "  no second sound within 15 s")
WoW.advance(15)
apply("Félix Gagnon", id, 12, "d")
eq(#newChat(), 1, "a third, 15 s later: a line")
eq(#sounds, 2, "  and the sound again")
apply("Denise Roy", id, 13, "d")
eq(#newChat(), 0, "the same applicant again (a new op): no second line (once per listing)")
-- An instance the client doesn't name: "pour votre groupe".
fresh()
check(core().List({ kind = "a", activity = 0, need = { t = 0, h = 0, d = 2 }, minLevel = 0, note = "sortie" }), "an Autre listing")
WoW.advance(1)
apply("Denise Roy", core().Model().mine.id, 10, "d")
check(plain(newChat()[1] or ""):find("Denise Roy postule comme Dégâts pour votre groupe. [Voir]", 1, true) ~= nil,
      "no instance: for your group")
-- English.
PP.Settings.SetLanguage("en")
apply("Émile Côté", core().Model().mine.id, 11, "d")
check(plain(newChat()[1] or ""):find("Émile Côté applies as Damage to your group. [View]", 1, true) ~= nil, "in English: [View]")

-- Each its own setting, under the board's switch.
fresh()
id = post()
PP.Settings.SetGroupChat(false)
eq(rawget(ParsePartoutDB, "groupChat"), false, "the line off: saved")
apply("Denise Roy", id, 10, "h")
eq(#newChat(), 0, "  no line")
eq(#sounds, 1, "  the sound still")
PP.Settings.SetGroupChat(true)
eq(rawget(ParsePartoutDB, "groupChat"), nil, "  on again: nothing saved")
PP.Settings.SetGroupSound(false)
WoW.advance(20)
apply("Émile Côté", id, 11, "t")
eq(#newChat(), 1, "the sound off: the line")
eq(#sounds, 1, "  no sound")
PP.Settings.SetGroupSound(true)
eq(#sounds, 2, "ticking the sound plays it")
PP.Options._test.panel:Show()
local chatBox, soundBox = PP.Options._test.groupChat, PP.Options._test.groupSound
check(chatBox:IsEnabled() and soundBox:IsEnabled(), "the two boxes under the switch, enabled")
eq(chatBox.label:GetText(), "Annoncer chaque nouvelle candidature dans la discussion", "  labelled in French")
soundBox:SetChecked(false)
soundBox:GetScript("OnClick")(soundBox)
eq(rawget(ParsePartoutDB, "groupSound"), false, "  unticking the sound saves it off")
PP.Settings.SetGroupBoard(false)
check(not chatBox:IsEnabled() and not soundBox:IsEnabled(), "the board off: both greyed out")
PP.Settings.SetGroupBoard(true)
check(chatBox:IsEnabled(), "  on: back")
PP.Options._test.panel:Hide()

--------------------------------------------------------------------------------
-- The count: the tab, the minimap button, the tooltip
--------------------------------------------------------------------------------

fresh()
id = post()
eq(count(), 0, "nothing new: no count")
eq(tabCount() .. "|" .. mapCount(), "|", "  none on the tab or the button")
check(not tip():find("nouveaut", 1, true), "  no tooltip line")
check(tip():find("|Clic gauche : ouvrir ou fermer l'annuaire|Maj + clic gauche : groupes de la guilde|Clic droit : options|", 1, true)
      ~= nil, "  the left-click opens the directory")
apply("Denise Roy", id, 10, "h")
eq(count(), 1, "a new applicant: counted")
eq(tabCount() .. "|" .. mapCount(), "1|1", "  on the tab and the button")
check(tip():find("|Groupes de la guilde : 1 nouveauté|Clic gauche : voir les nouveautés des groupes|", 1, true) ~= nil,
      "  the tooltip's line, and what the left-click does")
apply("Émile Côté", id, 11, "t")
eq(tabCount(), "2", "two")
check(tip():find("Groupes de la guilde : 2 nouveautés", 1, true) ~= nil, "  in the tooltip")

-- The minimap's left-click: the finder, at the first applicant; what the
-- viewport shows is seen.
mapClick()
WoW.advance(1)
check(finder:IsShown() and PP.FinderTab.IsShown(), "left-click with a count: the finder on our page")
eq(PP.GroupesPanel._view.pin, "A:" .. DENISE .. ":10", "  at the first applicant")
check(not PP.Window.IsShown(), "  not the directory")
eq(count(), 2, "  a list with no height shows nothing: nothing seen")
setHeight(400)
PP.GroupesPanel.Redraw(false)
eq(count(), 0, "  its rows in the viewport: seen")
eq(tabCount() .. "|" .. mapCount(), "|", "  the count gone from the tab and the button")
mapClick()
check(PP.Window.IsShown(), "nothing new: left-click is the directory again")
PP.Window.Toggle()

-- Shift-left-click: the board, whatever the count.
finder:Hide()
WoW.shift = true
mapClick()
WoW.advance(1)
WoW.shift = false
check(PP.FinderTab.IsShown(), "Shift-left-click: Groupes de la guilde")
-- A recount reads the board's model once; a redraw and its recount share one.
eq(models(function() PP.GroupesLive.Recount() end), 1, "a recount: one model")
eq(models(function() PP.GroupesPanel.Redraw(false) end), 1, "  a redraw with its recount: one too")
check(not PP.Window.IsShown(), "  not the directory")
finder:Hide()

--------------------------------------------------------------------------------
-- Seen: only what the viewport shows
--------------------------------------------------------------------------------

fresh()
local high = gl(50, 799)
high.minLevel = 50
from("Gaëlle Roy", "GL", high)
eq(count(), 0, "a listing above the player's level: not counted")
local healers = gl(60, 808)
healers.need = { t = 0, h = 2, d = 0 }
from("Félix Gagnon", "GL", healers)
eq(count(), 0, "  nor one seeking only a role the class can't take")
eq(rawget(ParsePartoutDB, "groups"), nil, "counting saves nothing of the board's view (the page never shown)")
from("Denise Roy", "GL", gl(100, 799))
WoW.advance(5)
from("Émile Côté", "GL", gl(200, 808))
WoW.advance(5)
from("Félix Gagnon", "GL", gl(300, 799))
eq(count(), 3, "three listings the player can join: counted")
eq(PP.GroupesLive.Count().listings, 3, "  as listings")
local first = PP.GroupesLive.Count().targets[1]
eq(first.key, FELIX .. "/L", "  the newest first")
finder:Show()
WoW.tabUp(PP.FinderTab._test.tab(), "LeftButton", true)
WoW.advance(1)
setHeight(60)              -- the header (0-24) and the first listing (26-72) only
PP.GroupesPanel.Redraw(false)
eq(count(), 2, "a viewport showing one listing: one seen")
T().panel().scroll:SetVerticalScroll(50)
PP.GroupesPanel.Redraw(false)
eq(count(), 1, "  scrolled: the next one too")
-- Folded away: not seen.
PP.GroupesPanel._view.folded.groups = true
setHeight(400)
T().panel().scroll:SetVerticalScroll(0)
PP.GroupesPanel.Redraw(true)
eq(count(), 1, "the section folded: its rows aren't seen")
PP.GroupesPanel._view.folded.groups = nil
PP.GroupesPanel.Redraw(true)
eq(count(), 0, "  unfolded: seen")
-- Held under the pointer: a new listing isn't drawn, so isn't seen.
T().panel().scroll._mouseOver = true
from("Gaëlle Roy", "GL", gl(400, 808))
PP.GroupesPanel.Redraw(false)
eq(count(), 1, "a listing held under the pointer: not seen")
T().panel().scroll._mouseOver = nil
PP.GroupesPanel.Redraw(false, true)
eq(count(), 0, "  shown once the pointer leaves: seen")
-- The page closed: nothing more is seen.
finder:Hide()
from("Denise Roy", "GL", gl(500, 839, "r"))
eq(count(), 1, "the page closed: a new listing counts")

--------------------------------------------------------------------------------
-- Targets: revealed through the filters, scrolled to
--------------------------------------------------------------------------------

-- A listing the Activité filter hides: the click pins it for the visit.
fresh()
from("Denise Roy", "GL", gl(100, 839, "r"))
eq(count(), 1, "a raid the player can join (no level asked)")
PP.GroupesPanel.SetActFilter("d")
eq(count(), 0, "  the Activité filter on dungeons: not counted")
PP.GroupesPanel.SetActFilter("all")
eq(count(), 1, "  all again: counted")
local raid = PP.GroupesLive.Count().targets[1]
PP.GroupesPanel.SetActFilter("d")
PP.FinderTab.Open(raid)                       -- a target the filter now hides
WoW.advance(1)
local key = "L:" .. DENISE .. "/L:100"
check(T().rows()[key] ~= nil, "a click's listing passes the filter for the visit")
finder:Hide()
WoW.advance(1)
PP.FinderTab.Open()
WoW.advance(1)
check(T().rows()[key] == nil, "  the next visit: the filter again")
finder:Hide()
PP.GroupesPanel.SetActFilter("all")

-- A target far down: scrolled to, then seen; one folded: unfolded.
fresh()
for i, who in ipairs({ { "Denise Roy", 100 }, { "Émile Côté", 200 }, { "Félix Gagnon", 300 }, { "Gaëlle Roy", 400 } }) do
    from(who[1], "GL", gl(who[2], 799))
    WoW.advance(5)
end
local targets = PP.GroupesLive.Count().targets
local oldest = targets[#targets]
eq(oldest.key, DENISE .. "/L", "the oldest listing last")
PP.GroupesPanel._view.folded.groups = true
PP.FinderTab.Open(oldest)
WoW.advance(1)
check(PP.GroupesPanel._view.folded.groups == false, "a folded target: its section unfolded")
setHeight(60)
local r = T().rows()["L:" .. DENISE .. "/L:100"]
check(r ~= nil, "  its row drawn")
finder:Hide()
PP.GroupesPanel._view.folded.groups = nil
PP.FinderTab.Open(oldest)
WoW.advance(1)
eq(T().panel().scroll:GetVerticalScroll(), math.min(r.top, T().panel().content:GetHeight() - 60), "  scrolled to it")
local left = {}
for _, t in ipairs(PP.GroupesLive.Count().targets) do left[t.key] = true end
check(not left[DENISE .. "/L"], "  then seen")
finder:Hide()

-- An answer: on its listing's row.
fresh()
from("Denise Roy", "GL", gl(100, 799))
check(core().Apply(DENISE .. "/L", "d", ""), "the player applies")
local app = core()._test.apps()[DENISE .. "/L"]
from("Denise Roy", "GR", { id = 100, op = app.op, code = "i" }, "WHISPER")
eq(PP.GroupesLive.Count().answers .. "/" .. count(), "1/1", "an invite: one answer counted, the listing applied to not")
mapClick()
WoW.advance(1)
setHeight(400)
PP.GroupesPanel.Redraw(false)
eq(count(), 0, "  opened by the minimap: its row seen, with the answer")
finder:Hide()

-- The answer has its own line, the row's third: seen only once that line is
-- whole in the viewport (Codex on b97ab92).
fresh()
from("Denise Roy", "GL", gl(100, 799))
check(core().Apply(DENISE .. "/L", "d", ""), "the player applies")
app = core()._test.apps()[DENISE .. "/L"]
from("Denise Roy", "GR", { id = 100, op = app.op, code = "i" }, "WHISPER")
PP.FinderTab.Open()
WoW.advance(1)
local H = PP.GroupesPanel.H
r = T().rows()["L:" .. DENISE .. "/L:100"]
check(r ~= nil and r.el.h == H.listing + H.appLine, "the listing's row, with its application line")
setHeight(r.top + H.listing + H.appLine - 4)
PP.GroupesPanel.Redraw(false)
eq(PP.GroupesLive.Count().answers, 1, "  its first two lines in view, the answer's cut: the answer still new")
setHeight(r.top + H.listing + H.appLine)
PP.GroupesPanel.Redraw(false)
eq(count(), 0, "  the answer's line whole: seen")
finder:Hide()
-- An answer on a row of its own (the listing taken down): the row is the
-- answer, seen only whole in view (Codex on 1ebeeaa).
fresh()
from("Denise Roy", "GL", gl(100, 799))
check(core().Apply(DENISE .. "/L", "d", ""), "the player applies")
from("Denise Roy", "GX", { id = 100, reason = "x" })
eq(PP.GroupesLive.Count().answers, 1, "the listing taken down: one answer counted")
PP.FinderTab.Open()
WoW.advance(1)
setHeight(400)
local rr
for _, row in pairs(T().rows()) do if row.el and row.el.kind == "result" and row:IsShown() then rr = row end end
check(rr ~= nil and rr.top ~= nil, "  its result on a row of its own")
setHeight(rr.top + rr.el.h - 4)
PP.GroupesPanel.Redraw(false)
eq(PP.GroupesLive.Count().answers, 1, "  its status cut at the viewport's edge: the answer still new")
T().panel().scroll:SetVerticalScroll(rr.top + 6)
setHeight(400)
PP.GroupesPanel.Redraw(false)
eq(PP.GroupesLive.Count().answers, 1, "  scrolled past its top: still new")
T().panel().scroll:SetVerticalScroll(0)
setHeight(rr.top + rr.el.h)
PP.GroupesPanel.Redraw(false)
eq(count(), 0, "  the row whole: seen")
setHeight(400)
finder:Hide()
-- A row held under the pointer keeps its height: an answer that came then
-- isn't drawn, so isn't seen.
fresh()
from("Denise Roy", "GL", gl(100, 799))
PP.FinderTab.Open()
WoW.advance(1)
setHeight(400)
PP.GroupesPanel.Redraw(false)
eq(count(), 0, "a listing in view: seen")
T().panel().scroll._mouseOver = true
check(core().Apply(DENISE .. "/L", "d", ""), "the player applies, the pointer over the list")
app = core()._test.apps()[DENISE .. "/L"]
from("Denise Roy", "GR", { id = 100, op = app.op, code = "i" }, "WHISPER")
PP.GroupesPanel.Redraw(false)
r = T().rows()["L:" .. DENISE .. "/L:100"]
eq(r.el.h, H.listing, "  the row held at its height")
eq(PP.GroupesLive.Count().answers, 1, "  its answer not drawn: still new")
T().panel().scroll._mouseOver = nil
PP.GroupesPanel.Redraw(false, true)
eq(count(), 0, "  the pointer gone, the row rebuilt with its line: seen")
finder:Hide()

--------------------------------------------------------------------------------
-- [Voir]
--------------------------------------------------------------------------------

fresh()
id = post()
apply("Denise Roy", id, 10, "h")
local link = newChat()[1]:match("|H(addon:ParsePartout:g:%d+)|h")
check(link ~= nil, "the line carries its link")
WoW.clickLink(link, "RightButton")
WoW.advance(1)
check(finder:IsShown() and PP.FinderTab.IsShown(), "a [Voir] click (either button): the finder on our page")
eq(PP.GroupesPanel._view.pin, "A:" .. DENISE .. ":10", "  at its applicant")
setHeight(400)
PP.GroupesPanel.Redraw(false)
check(T().rows()["A:" .. DENISE .. ":10"] ~= nil, "  the applicant's row")
eq(count(), 0, "  seen")
finder:Hide()
-- Another addon's link: not ours.
check(not PP.GroupesLive.OnLink("addon:AutreAddon:g:1"), "another addon's link: ignored")
check(not PP.GroupesLive.OnLink("item:6948"), "  an item link too")
-- In combat: refused with the reason, nothing opened later.
WoW.combat = true
WoW.clickLink(link)
WoW.advance(1)
WoW.combat = nil
check(not finder:IsShown(), "in combat: the finder stays closed")
check(chatHas("combat"), "  with the reason")
-- The finder already open (Blizzard's page): nothing to open, so combat
-- refuses nothing; our page shows at the target, as the Groupes button's.
fx.nativeOpen(2)
check(finder:IsShown() and not PP.FinderTab.IsShown(), "the finder open on Blizzard's page")
newChat()
WoW.combat = true
WoW.clickLink(link)
WoW.advance(1)
WoW.combat = nil
check(PP.FinderTab.IsShown(), "in combat, the finder already open: our page")
eq(PP.GroupesPanel._view.pin, "A:" .. DENISE .. ":10", "  at its applicant")
check(not table.concat(newChat(), " "):find("combat"), "  no refusal")
finder:Hide()

-- A click while the leader edits the listing: the list, at the applicant;
-- the draft waits for Modifier (Codex on b97ab92).
fresh()
id = post()
PP.FinderTab.Open()
WoW.advance(1)
PP.GroupesForm.OpenPublish(true)
local form = PP.GroupesForm._test.form
form().note = "brouillon en cours"
eq(PP.GroupesPanel.Mode(), "publish", "the leader edits the listing")
apply("Denise Roy", id, 10, "h")
local link3 = newChat()[1]:match("|H(addon:ParsePartout:g:%d+)|h")
WoW.clickLink(link3)
WoW.advance(1)
eq(PP.GroupesPanel.Mode(), "browse", "a [Voir] click: the list")
check(T().panel().scroll:IsShown(), "  shown")
eq(PP.GroupesPanel._view.pin, "A:" .. DENISE .. ":10", "  at its applicant")
check(T().rows()["A:" .. DENISE .. ":10"] ~= nil, "  its row")
setHeight(400)
PP.GroupesPanel.Redraw(false)
eq(count(), 0, "  seen")
PP.GroupesForm.OpenPublish(true)
eq(PP.GroupesPanel.Mode() .. "|" .. form().note, "publish|brouillon en cours", "Modifier: the draft as it was left")
PP.GroupesForm.OpenPublish(true)
form().note = "pour l'ancienne annonce"
apply("Gaëlle Roy", id, 12, "d")
WoW.clickLink(newChat()[1]:match("|H(addon:ParsePartout:g:%d+)|h"))
WoW.advance(1)
core().TakeDown()
WoW.advance(1)
local gone = core().Model().mine
check(gone == nil or gone.ended ~= nil, "  the listing taken down")
local id2 = post()
PP.GroupesForm.OpenPublish(true)
eq(form().note .. "|" .. tostring(form().editId == id2), "|true", "  another listing since: Modifier edits that one, not the old draft")
PP.GroupesForm.Close()
PP.GroupesForm.OpenPublish(true)
eq(form().note, "", "  closed, then Modifier: the listing's own")
id = id2
form().note = "un autre brouillon"
apply("Émile Côté", id, 11, "t")
WoW.clickLink(newChat()[1]:match("|H(addon:ParsePartout:g:%d+)|h"))
WoW.advance(1)
finder:Hide()
PP.FinderTab.Open()
WoW.advance(1)
PP.GroupesForm.OpenPublish(true)
eq(form().note, "", "  a draft set aside never outlives the page")
finder:Hide()

-- A hold that came to nothing (an applicant arrived under the pointer and
-- withdrew before the rebuild): an older applicant's [Voir] still scrolls
-- (Codex on b97ab92).
fresh()
id = post()
apply("Denise Roy", id, 10, "h")
local older = newChat()[1]:match("|H(addon:ParsePartout:g:%d+)|h")
PP.FinderTab.Open()
WoW.advance(1)
setHeight(30)
PP.GroupesPanel.Redraw(false)
T().panel().scroll._mouseOver = true
apply("Émile Côté", id, 11, "t")
PP.GroupesPanel.Redraw(false)
check(T().panel().pending == true, "an applicant under the pointer: held")
from("Émile Côté", "GW", { id = id, op = 11 }, "WHISPER")
PP.GroupesPanel.Redraw(false)
check(not T().panel().pending, "  withdrawn before the rebuild: nothing held")
T().panel().scroll:SetVerticalScroll(0)
WoW.clickLink(older)
WoW.advance(1)
r = T().rows()["A:" .. DENISE .. ":10"]
check(r ~= nil and r.top > 0, "the older applicant's row, below the top")
eq(T().panel().scroll:GetVerticalScroll(), math.min(r.top, T().panel().content:GetHeight() - 30), "  its [Voir]: scrolled to it")
T().panel().scroll._mouseOver = nil
finder:Hide()

-- An old link never names a newer entry: the map is forgotten with the
-- board, the counter keeps growing.
local n = tonumber(link:match("(%d+)$"))
apply("Félix Gagnon", id, 11, "d")
eq(tabCount(), "1", "a new applicant on the tab")
PP.Settings.SetGroupBoard(false)
eq(tabCount() .. "|" .. mapCount(), "|", "the board off: at once, no count on the tab or the button")
eq(count(), 0, "  none")
eq(next(PP.GroupesLive._test.links()), nil, "  the links forgotten")
newChat()
WoW.clickLink(link)
WoW.advance(1)
check(not finder:IsShown(), "  a [Voir] click opens nothing")
check(chatHas("désactivé"), "  and says why")
check(not tip():find("Maj + clic gauche", 1, true), "  no Shift-click in the tooltip")
newChat()
PP.Settings.SetGroupBoard(true)
id = post()
apply("Émile Côté", id, 20, "t")
local link2 = newChat()[1]:match("|H(addon:ParsePartout:g:%d+)|h")
check(tonumber(link2:match("(%d+)$")) > n, "on again: a new link takes a new number")
WoW.clickLink(link)
WoW.advance(1)
check(PP.FinderTab.IsShown(), "the old link opens the board")
check(PP.GroupesPanel._view.pin == nil and PP.GroupesPanel._view.target == nil, "  at no target")
finder:Hide()
-- A guild change forgets them too.
WoW.guild.name = "Autre Guilde"
PP.Roster.Update()
WoW.advance(2)
eq(next(PP.GroupesLive._test.links()), nil, "a guild change: the links forgotten")
eq(count(), 0, "  no count outside Parse Partout")

done("test_groupes_alerts")
