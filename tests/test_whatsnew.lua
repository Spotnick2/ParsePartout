-- The What's new window (#45): the notes generated from CHANGELOG.md, when
-- the window opens by itself, the quiet moment, "Ne plus afficher" and its
-- setting, the slash commands, both languages.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local R = dofile("Tools/releases.lua")
local B, GOLD, CODE = R.BULLET, R.GOLD, R.CODE

local function same(a, b, path)
    path = path or "value"
    if type(a) ~= "table" or type(b) ~= "table" then
        if a ~= b then return false, path .. ": " .. tostring(a) .. " vs " .. tostring(b) end
        return true
    end
    for k, v in pairs(a) do
        local ok, why = same(v, b[k], path .. "." .. tostring(k))
        if not ok then return false, why end
    end
    for k in pairs(b) do
        if a[k] == nil then return false, path .. "." .. tostring(k) .. ": missing" end
    end
    return true
end

--------------------------------------------------------------------------------
-- The generator
--------------------------------------------------------------------------------

local fixture = table.concat({
    "# Changelog", "", "Les notes de version.", "",
    "## Unreleased", "", "- pas encore", "",
    "## v2.0.0 - 2026-12-01", "",
    "Un paragraphe", "sur deux lignes.", "",
    "- **Gras", "  sur deux** lignes, `/pp aide`, une | barre", "- second", "",
    "---", "",
    "- **Bold**", "",
    "## v1.9.0-beta1", "", "- seul", "",
}, "\r\n")
local parsed = R.parse(fixture)
eq(#parsed, 2, "parse: the versioned sections only (Unreleased and the title skipped)")
eq(parsed[1].version, "2.0.0", "  the heading's version, without its v or its date")
eq(parsed[1].fr[1], "Un paragraphe sur deux lignes.", "  a paragraph of prose, its lines joined, no bullet")
eq(parsed[1].fr[2], B .. GOLD .. "Gras sur deux|r lignes, " .. CODE .. "/pp aide|r, une || barre",
   "  a bullet: wrapped lines joined, bold across two lines, code, a literal bar doubled")
eq(parsed[1].fr[3], B .. "second", "  the next bullet")
eq(#parsed[1].fr, 3, "  three French notes")
check(same(parsed[1].en, { B .. GOLD .. "Bold|r" }), "  after ---, the English")
eq(parsed[2].version, "1.9.0-beta1", "  a pre-release heading")
check(same(parsed[2].fr, { B .. "seul" }) and parsed[2].en == nil, "  a section without --- has no English")
eq(R.headingVersion("## v1.2.0 (2026-10-11)"), "1.2.0", "a date in brackets")
eq(R.headingVersion("## v1.2.0"), "1.2.0", "a plain heading")
eq(R.headingVersion("## Unreleased"), nil, "Unreleased isn't a release")

-- Releases.lua is the generator's output on CHANGELOG.md: run
-- `lua Tools\releases.lua` after a change to the changelog.
local f = assert(io.open("CHANGELOG.md", "rb"))
local fromChangelog = R.parse(f:read("*a"))
f:close()

WoW.addonVersion = "1.1.0"
local PP = loadAddon()   -- no ParsePartoutDB: a fresh install

local ok, why = same(PP.RELEASES, fromChangelog)
check(ok, "Releases.lua matches CHANGELOG.md (run lua Tools\\releases.lua): " .. tostring(why))
check(#PP.RELEASES >= 3, "every release so far")
-- Every release has its notes in both languages: the window shows either one.
for _, r in ipairs(PP.RELEASES) do
    check(type(r.fr) == "table" and #r.fr > 0 and r.fr[1] ~= "", r.version .. " has French notes")
    check(type(r.en) == "table" and #r.en > 0 and r.en[1] ~= "", r.version .. " has English notes")
end
local first
for _, r in ipairs(PP.RELEASES) do if r.version == "1.0.0" then first = r end end
eq(first and first.fr[1], "La première version de Parse Partout.", "v1.0.0's French introduction survives")
eq(first and first.en[1], "The first release of Parse Partout.", "  and its English one")
local function anyHas(list, s)
    for _, n in ipairs(list or {}) do if n:find(s, 1, true) then return true end end
    return false
end
check(anyHas(first and first.fr, GOLD .. "À relancer|r"), "  a bold label over two lines, in French")
check(anyHas(first and first.en, GOLD .. "To follow up|r"), "  and in English")

--------------------------------------------------------------------------------
-- The rule: which releases, and what notesSeen becomes
--------------------------------------------------------------------------------

local W = PP.WhatsNew
local REL = { { version = "1.3.0" }, { version = "1.2.0" }, { version = "1.1.0" }, { version = "1.0.0" } }
local function versions(list)
    local out = {}
    for _, r in ipairs(list) do out[#out + 1] = r.version end
    return table.concat(out, ",")
end
local function pending(seen, cur, hadDB, list)
    local shown, mark = W.Pending(seen, cur, list or REL, hadDB ~= false)
    return versions(shown), mark
end
local s, m = pending(nil, "dev")
check(s == "" and m == nil, "dev: nothing, nothing written")
s, m = pending("1.0.0", "1.x")
check(s == "" and m == nil, "an unreadable running version: nothing, nothing written")
s, m = pending(nil, "1.2.0", false)
check(s == "" and m == "1.2.0", "a fresh install: nothing shown, the version taken as seen")
s, m = pending(nil, "1.2.0")
check(s == "1.2.0" and m == "1.2.0", "an install from before the window: the running release's notes")
s, m = pending(nil, "v1.2.0")
check(s == "1.2.0" and m == "v1.2.0", "  a tagged version finds its release")
s, m = pending("n'importe", "1.2.0")
check(s == "1.2.0" and m == "1.2.0", "  an unreadable notesSeen likewise")
s, m = pending(nil, "1.2.5")
check(s == "" and m == "1.2.5", "  a version without notes: nothing shown, taken as seen")
s, m = pending("1.2.0", "1.2.0")
check(s == "" and m == nil, "the same version: nothing, nothing written")
s, m = pending("1.3.0", "1.2.0")
check(s == "" and m == nil, "a downgrade: nothing, notesSeen kept")
s, m = pending("1.1.0", "1.2.0")
check(s == "1.2.0" and m == "1.2.0", "one update")
s, m = pending("1.0.0", "1.2.0")
check(s == "1.2.0,1.1.0" and m == "1.2.0", "two updates skipped: both, newest first, none newer than the running one")
s, m = pending("1.1.0", "1.2.0-beta1")
check(s == "" and m == "1.2.0-beta1", "a pre-release: not its release's notes")
s, m = pending("1.2.0-beta1", "1.2.0")
check(s == "1.2.0" and m == "1.2.0", "  which come with the release")
eq(versions(W.Latest("1.2.0", REL)), "1.2.0,1.1.0,1.0.0", "by hand: the three newest up to the running one")
eq(versions(W.Latest("dev", REL)), "1.3.0,1.2.0,1.1.0", "  in a dev build, the three newest")

--------------------------------------------------------------------------------
-- In the client
--------------------------------------------------------------------------------

local T = W._test
eq(PP.db.notesSeen, "1.1.0", "a fresh install: the running version is seen")
check(T.pending() == nil, "  nothing waits")
WoW.advance(W.DELAY + 1)
check(not W.IsShown(), "  and nothing opens")

-- An install from before the window (v1.0.1's saved table): the running
-- release's notes, after the delay.
WoW.reset()
WoW.locale = "frFR"
ParsePartout = nil
PP = loadAddon({ db = { minimap = {} } })
W, T = PP.WhatsNew, PP.WhatsNew._test
eq(versions(T.pending() and T.pending().list or {}), "1.1.0", "an update: v1.1.0's notes wait")
WoW.advance(W.DELAY - 1)
check(not W.IsShown(), "  not before the delay")
eq(rawget(ParsePartoutDB, "notesSeen"), nil, "  nor written")
WoW.advance(1)
check(W.IsShown(), "  then they open")
eq(ParsePartoutDB.notesSeen, "1.1.0", "  and count as seen")
local win = T.frame()
check(win.body:GetText():find("Version 1.1.0", 1, true), "  the heading")
check(win.body:GetText():find("Trier l'annuaire", 1, true), "  the French notes")
local listed = false
for _, name in ipairs(UISpecialFrames) do listed = listed or name == T.FRAME_NAME end
check(listed, "  Esc closes it (UISpecialFrames)")
eq(win.dontShowLabel:GetText(), "Ne plus afficher", "  the tick box, in French")
eq(win.close:GetText(), "Fermer", "  the button")

-- The communications' language, not the addon's: French by default.
local function click(w) w._scripts.OnClick(w, "LeftButton") end
PP.Settings.SetLanguage("en")
win:Hide(); win:Show()
check(win.body:GetText():find("Trier l'annuaire", 1, true), "the addon in English: the notes stay French")
eq(win.dontShowLabel:GetText(), "Ne plus afficher", "  the whole window")
WoW.locale = "enUS"
PP.Settings.SetLanguage("auto")
win:Hide(); win:Show()
check(win.body:GetText():find("Trier l'annuaire", 1, true), "  an English client too")
WoW.locale = "frFR"
eq(PP.Settings.SetCommLanguage("de"), false, "the communications' language: fr or en only")
eq(rawget(ParsePartoutDB, "commLanguage"), nil, "  nothing saved")
eq(PP.Settings.SetCommLanguage("en"), true, "English chosen")
eq(rawget(ParsePartoutDB, "commLanguage"), "en", "  saved")
check(win.body:GetText():find("Sort the directory", 1, true), "  the open window turns English at once")
eq(win.dontShowLabel:GetText(), "Don't show this again", "  the whole window")

PP.Options._test.panel:Show()
local comm = PP.Options._test.commLanguage
comm:OpenMenu()
eq(#comm._items, 2, "the options page: two choices")
check(comm._items[2].selected() and not comm._items[1].selected(), "  English marked")
eq(comm._items[1].text, "Français", "  Français, in the addon's language")
WoW.pickMenu(comm, 1)
eq(rawget(ParsePartoutDB, "commLanguage"), nil, "  French again: the default isn't saved")
check(win.body:GetText():find("Trier l'annuaire", 1, true), "  the window follows")
check(comm._items[1].selected() and not comm._items[2].selected(), "  and the choice")
ParsePartoutDB.commLanguage = "klingon"
eq(PP.Locale.Communications(), "fr", "an unknown saved value reads as French")
eq(PP._test.ensureDefaults().commLanguage, "fr", "  and is dropped at load")
eq(rawget(ParsePartoutDB, "commLanguage"), nil, "  from the saved table")
PP.db = ParsePartoutDB

-- "Ne plus afficher" and the options page: one setting.
check(not win.dontShow:GetChecked(), "the tick box starts unticked")
win.dontShow:SetChecked(true)
click(win.dontShow)
eq(rawget(ParsePartoutDB, "whatsNew"), false, "  ticked: the setting is off")
PP.Options._test.panel:Show()
local box = PP.Options._test.whatsNew
eq(box.label:GetText(), "Afficher les nouveautés après une mise à jour", "the options page's box")
check(not box:GetChecked(), "  unticked there")
box:SetChecked(true)
click(box)
eq(rawget(ParsePartoutDB, "whatsNew"), nil, "  ticked again: the default isn't saved")
check(not win.dontShow:GetChecked(), "  the window follows")
box:SetChecked(false)
click(box)
eq(rawget(ParsePartoutDB, "whatsNew"), false, "  unticked there: off")
check(win.dontShow:GetChecked(), "  the window's box ticks")
box:SetChecked(true)
click(box)
win:Hide()

-- The next sessions: the notes from 1.0.1 to 1.1.0 again, by hand.
local function again(seen, version)
    T.reset()
    ParsePartoutDB.notesSeen = seen
    WoW.addonVersion = version or "1.1.0"
    W.Start(true)
end

-- In combat: they wait for its end.
again("1.0.1")
WoW.combat = true
WoW.fire("PLAYER_ENTERING_WORLD", false, true)
WoW.advance(W.DELAY)
check(not W.IsShown(), "in combat: the notes wait")
eq(ParsePartoutDB.notesSeen, "1.0.1", "  not taken as seen")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
check(W.IsShown(), "  out of combat, they open")
eq(ParsePartoutDB.notesSeen, "1.1.0", "  and are seen")
eq(versions(T.showing()), "1.1.0", "  v1.1.0's, not v1.0.1's")

-- A loading screen restarts the wait.
again("1.0.1")
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
WoW.advance(W.DELAY - 2)
WoW.fire("PLAYER_LEAVING_WORLD")
WoW.advance(3)
check(not W.IsShown(), "a loading screen: the earlier wait is dropped")
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
WoW.advance(W.DELAY - 1)
check(not W.IsShown(), "  the wait starts again with the new world")
WoW.advance(1)
check(W.IsShown(), "  then they open")

-- Outside Parse Partout: nothing until the guild is ours.
again("1.0.1")
WoW.guild.name = "Une autre guilde"
PP.Roster.Update()
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
WoW.advance(W.DELAY)
check(not W.IsShown(), "in another guild: nothing")
eq(ParsePartoutDB.notesSeen, "1.0.1", "  not taken as seen")
WoW.guild.name = "Parse Partout"
PP.Roster.Update()
check(W.IsShown(), "  back in Parse Partout: they open")

-- The setting off while the notes wait: taken as seen, nothing opens.
again("1.0.1")
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
PP.Settings.SetWhatsNew(false)
eq(ParsePartoutDB.notesSeen, "1.1.0", "turned off while they wait: taken as seen")
WoW.advance(W.DELAY)
check(not W.IsShown(), "  nothing opens")
-- Off at login: the same, at once.
again("1.0.1")
check(T.pending() == nil and ParsePartoutDB.notesSeen == "1.1.0", "off at login: taken as seen, nothing waits")
PP.Settings.SetWhatsNew(true)

-- A dev build with a version (deploy.ps1 -Version): the window opens, but
-- nothing is written, so the release still finds its notes unseen.
WoW.addonMeta["X-Dev"] = "1"
again("1.0.1")
WoW.fire("PLAYER_ENTERING_WORLD", false, false)
WoW.advance(W.DELAY)
check(W.IsShown(), "a numbered dev build: the notes open")
eq(ParsePartoutDB.notesSeen, "1.0.1", "  notesSeen untouched")
-- From the newest release's notes to a later version: none in between, at
-- every release (a fixed pair stops holding once a release falls between).
local newest = PP.RELEASES[1].version
local later = newest:gsub("(%d+)$", function(d) return tostring(tonumber(d) + 5) end)
again(newest, later)
check(T.pending() == nil, "  (no notes between " .. newest .. " and " .. later .. ")")
eq(ParsePartoutDB.notesSeen, newest, "  nor moved when there are no notes")
PP.Settings.SetWhatsNew(false)
again("1.0.1")
eq(ParsePartoutDB.notesSeen, "1.0.1", "  nor with the setting off")
PP.Settings.SetWhatsNew(true)
WoW.addonMeta["X-Dev"] = nil

-- An unversioned build changes nothing.
again("1.0.1", "dev")
check(T.pending() == nil and ParsePartoutDB.notesSeen == "1.0.1", "a dev build: nothing waits, nothing written")

-- By hand, in both names, anywhere.
for _, cmd in ipairs({ "nouveautes", "nouveautés", "whatsnew", "WhatsNew" }) do
    again("1.1.0")
    SlashCmdList.PARSEPARTOUT(cmd)
    check(W.IsShown(), "/pp " .. cmd .. " opens it")
    eq(versions(T.showing()), "1.1.0,1.0.1,1.0.0", "  the latest releases")
    eq(ParsePartoutDB.notesSeen, "1.1.0", "  writing nothing")
end
again("1.0.1")
WoW.guild.name = "Une autre guilde"
PP.Roster.Update()
SlashCmdList.PARSEPARTOUT("nouveautes")
check(W.IsShown(), "by hand outside the guild: it opens")
eq(versions(T.showing()), "1.1.0", "  on the notes that wait")
eq(ParsePartoutDB.notesSeen, "1.1.0", "  which are then seen")
check(T.pending() == nil, "  and no longer wait")
WoW.guild.name = "Parse Partout"
PP.Roster.Update()

T.reset()
click(PP.Options._test.whatsNewOpen)
check(W.IsShown(), "the options page's button opens it")
eq(PP.Options._test.whatsNewOpen:GetText(), "Nouveautés", "  its label")

local saved = PP.RELEASES
PP.RELEASES = {}
T.reset()
newChat()
SlashCmdList.PARSEPARTOUT("nouveautes")
check(not W.IsShown() and chatHas("Aucune note de version"), "no notes at all: said, nothing opens")
PP.RELEASES = saved

local help = table.concat(PP.HelpLines(), "\n")
check(help:find("/pp nouveautes", 1, true), "the help names it")

done("test_whatsnew")
