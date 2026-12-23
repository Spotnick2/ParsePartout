-- "A group was listed" (#75; docs/GROUPES.md, "A group was listed"): when a
-- guildmate posts a listing the player could join, a chat line with [Voir]
-- and a toast, each opt-in, from the ranks not muted. At most one emission a
-- minute (later ones merged, the newest named); held in combat (a setting)
-- and during a loading screen; never what the board already shows, never in
-- a group, never a catch-up answer or a refresh. The toast's clicks, what
-- closes it, its portrait and its tint; the rank boxes in Options.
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
-- Denise raids with Parse Bleu (a raider, her note); Gaëlle is an officer
-- who leads Parse Gris; Émile and Félix are members.
local RANKS = { "Maître de guilde", "Officier", "Raider", "Membre" }
local MEMBERS = { { "Denise Roy", 38, "PRIEST", DENISE, 2, "Parse Bleu" }, { "Émile Côté", 45, "DRUID", EMILE, 3 },
                  { "Félix Gagnon", 50, "WARRIOR", FELIX, 3 }, { "Gaëlle Roy", 30, "WARRIOR", GAELLE, 1, "Parse Gris" } }
local sounds = {}
PlaySound = function(kit, channel) sounds[#sounds + 1] = tostring(kit) end

local DAY = 86400
local function pack(chars) return { format = 1, built = WoW.epoch - 3 * DAY, guild = 212003, chars = chars } end

local finder, fx, PP, opened, tints
-- opts.db: the saved settings (default: both outputs on); opts.atLogin: run
-- at PLAYER_LOGIN, before the addon's own handlers; opts.pack: the Armory pack.
local function fresh(opts)
    opts = opts or {}
    WoW.reset({ releaseNames = true })
    WoW.newGameTooltip()
    WoW.locale = "frFR"
    WoW.roles = { false, false, true }          -- a mage: damage only
    WoW.class = "MAGE"
    for id, a in pairs(ACTIVITIES) do WoW.activities[id] = a end
    WoW.guild.ranks = { unpack(RANKS) }
    for _, m in ipairs(MEMBERS) do
        table.insert(WoW.guild.members, { name = m[1], rank = m[5], level = m[2], class = m[3], online = true, guid = m[4],
                                          note = m[6] })
    end
    if opts.dev then WoW.addonMeta["X-Dev"] = "1" else WoW.addonVersion = "1.2.0" end
    ParsePartout, ParsePartoutDB = nil, nil
    WoW.ldb, WoW.ldbi = nil, nil
    WoW.pack = opts.pack
    sounds = {}
    finder, fx = newLFGParentFrame()
    if opts.atLogin then
        local f = CreateFrame("Frame")
        f:RegisterEvent("PLAYER_LOGIN")
        f:SetScript("OnEvent", opts.atLogin)
    end
    local db = opts.db
    if db == nil then db = { groupListedChat = true, groupListedToast = true } end
    PP = loadAddon({ db = db })
    WoW.advance(2)                               -- the roster read
    newChat()
    opened, tints = {}, {}
    local open = PP.FinderTab.Open
    PP.FinderTab.Open = function(target)
        opened[#opened + 1] = target and target.token or "board"
        return open(target)
    end
    local setTint = PP.Glass.SetSurfaceTint
    PP.Glass.SetSurfaceTint = function(g, r, gg, b, a)
        tints[#tints + 1] = r and string.format("%.2f %.2f %.2f %.2f", r, gg, b, a) or "pearl"
        return setTint(g, r, gg, b, a)
    end
    return PP
end
local function hear(name, kind, m, channel)
    WoW.fire("CHAT_MSG_ADDON", "ParsePartout", ParsePartout.Groupes.Line(kind, m), channel or "GUILD", name, name, 0, 0, "", 0)
end
local function from(name, kind, m, channel)
    hear(name, kind, m, channel)
    WoW.advance(1)
end
local function gl(id, activity, extra)
    local m = { id = id, rev = id, kind = "d", activity = activity, need = { t = 0, h = 1, d = 2 }, size = 2,
                minLevel = 0, age = 0, note = "" }
    for k, v in pairs(extra or {}) do m[k] = v end
    return m
end
local function tok(guid, id) return "L:" .. guid .. "/L:" .. id end
local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1")) end
-- The chat lines since the last call, plain.
local function said()
    local out = {}
    for i, l in ipairs(newChat()) do out[i] = plain(l) end
    return out
end
local function has(lines, text)
    for _, l in ipairs(lines) do if l:find(text, 1, true) then return true end end
    return false
end
local function toast() return PP.GroupesToast._test.frame() end
local function shown() return PP.GroupesToast.Shown() end
local function T() return PP.GroupesPanel._test end
local N = function() return PP.GroupesNotify end

--------------------------------------------------------------------------------
-- Off by default: nothing, and the board's messages the same either way
--------------------------------------------------------------------------------

local function traffic(db)
    fresh({ db = db })
    from("Denise Roy", "GL", gl(100, 799))
    WoW.advance(70)
    from("Émile Côté", "GL", gl(200, 808))
    WoW.advance(200)
    local out = {}
    for _, s in ipairs(WoW.addonSent) do out[#out + 1] = tostring(s.channel) .. ">" .. tostring(s.text) end
    return table.concat(out, " ~ "), said()
end
local offTraffic, offLines = traffic({})
check(not N().ChatOn() and not N().ToastOn(), "both outputs off by default")
check(N().CombatHold(), "  the combat hold on by default")
check(not has(offLines, "recrute"), "  nothing said")
eq(toast(), nil, "  no toast built")
local onTraffic, onLines = traffic(nil)
check(has(onLines, "recrute"), "both on: said")
check(onTraffic ~= "" and onTraffic == offTraffic, "  the board sends the same messages either way")
eq(#sounds, 0, "  never a sound")

--------------------------------------------------------------------------------
-- A fresh listing the player can join: one line, one toast
--------------------------------------------------------------------------------

fresh()
from("Denise Roy", "GL", gl(100, 799))
local lines = said()
eq(#lines, 1, "a fresh listing: one line")
check(has(lines, "Denise Roy recrute pour Mortemines : Soigneur, Dégâts. [Voir]"), "  who, the instance, the roles, [Voir]")
check(shown(), "  and the toast")
eq(toast().title:GetText(), "Mortemines", "  titled with the instance")
eq(plain(toast().who:GetText()), "Denise Roy 38", "  who and their level")
eq(toast().hint:GetText(), "Cliquez pour voir", "  the click hint")
check(toast():IsShown() and toast():GetFrameStrata() == "DIALOG", "  DIALOG strata")
local p1, rel, p2, x, y = toast():GetPoint(1)
check(p1 == "BOTTOMLEFT" and rel == UIParent and x == 32 and y == 250, "  on UIParent, above the default chat")
from("Denise Roy", "GL", gl(100, 799, { rev = 101, need = { t = 1, h = 1, d = 1 } }))
from("Denise Roy", "GL", gl(100, 799, { rev = 101, age = 3 }))
eq(#said(), 0, "  its update and its refresh: nothing more")
eq(#sounds, 0, "  no sound")

-- The level and the roles, no instance: the note names it.
fresh()
from("Émile Côté", "GL", gl(300, 0, { kind = "a", minLevel = 30, note = "sortie à Strangleronce", need = { t = 0, h = 0, d = 1 } }))
check(has(said(), "Émile Côté recrute (sortie à Strangleronce) : Dégâts. Niv. 30+. [Voir]"), "no instance: the note, the level")
eq(plain(toast().who:GetText()), "Émile Côté 45 · Niv. 30+", "  the toast says the level too")
eq(toast().title:GetText(), "sortie à Strangleronce", "  titled with the note")

-- Too old to be new: its age 2 (built over 120 s ago).
fresh()
from("Denise Roy", "GL", gl(100, 799, { age = 2 }))
eq(#said(), 0, "age 2: nothing (a refresh a reloaded client hears first)")
check(not shown(), "  no toast")

-- Not compatible: above the player's level, or only a role the class can't
-- take; an edit making it compatible later says nothing (#66's case).
fresh()
from("Gaëlle Roy", "GL", gl(50, 799, { minLevel = 50 }))
from("Félix Gagnon", "GL", gl(60, 808, { need = { t = 0, h = 2, d = 0 } }))
eq(#said(), 0, "listings the player can't join: nothing")
from("Félix Gagnon", "GL", gl(60, 808, { rev = 61, need = { t = 0, h = 1, d = 1 } }))
eq(PP.GroupesLive.Count().listings, 1, "  an edit makes one compatible: counted")
eq(#said(), 0, "  but not announced: it isn't new")
check(not shown(), "  no toast")
-- The same while delivery is held (Codex on 4d1a132): combat, then the
-- one-a-minute wait. The first copy decides, not the copy at delivery.
fresh()
WoW.combat = true
from("Félix Gagnon", "GL", gl(60, 808, { need = { t = 0, h = 2, d = 0 } }))
from("Félix Gagnon", "GL", gl(60, 808, { rev = 61, need = { t = 0, h = 1, d = 1 } }))
WoW.combat = nil
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.advance(1)
eq(PP.GroupesLive.Count().listings, 1, "held in combat, an edit makes it compatible: counted")
eq(#said(), 0, "  but not announced after combat")
fresh()
from("Denise Roy", "GL", gl(100, 799))
said()
from("Félix Gagnon", "GL", gl(60, 808, { need = { t = 0, h = 2, d = 0 } }))
from("Félix Gagnon", "GL", gl(60, 808, { rev = 61, need = { t = 0, h = 1, d = 1 } }))
WoW.advance(60)
eq(#said(), 0, "  nor after the minute's wait")

-- In a group: never.
fresh()
WoW.group = { leader = false, units = { { guid = FELIX, name = "Félix Gagnon" } } }
WoW.fire("GROUP_ROSTER_UPDATE")
WoW.advance(2)
from("Denise Roy", "GL", gl(100, 799))
eq(#said(), 0, "in a group: nothing")
check(not shown(), "  no toast")

-- By WHISPER (the catch-up answer): nothing; its refresh on GUILD then: nothing.
fresh()
from("Denise Roy", "GL", gl(100, 799), "WHISPER")
from("Denise Roy", "GL", gl(100, 799))
eq(#said(), 0, "a catch-up answer, then its refresh: nothing")

-- Heard while off, turned on before the next redraw: silent.
fresh({ db = {} })
hear("Denise Roy", "GL", gl(100, 799))
PP.Settings.SetGroupListedChat(true)
WoW.advance(1)
eq(#said(), 0, "heard while off, turned on at once: silent")
-- Turned on with listings already there: those stay silent.
fresh({ db = {} })
from("Denise Roy", "GL", gl(100, 799))
PP.Settings.SetGroupListedChat(true)
WoW.advance(1)
from("Denise Roy", "GL", gl(100, 799))
eq(#said(), 0, "turned on later: what was already there stays silent")
from("Émile Côté", "GL", gl(200, 808))
check(has(said(), "Émile Côté recrute pour Zul’Farrak"), "  a new one is said")
check(not shown(), "  the toast left off")

-- One per listing; a new id from the same leader: one more.
fresh()
from("Denise Roy", "GL", gl(100, 799))
eq(#said(), 1, "a listing: one line")
WoW.advance(60)
from("Denise Roy", "GL", gl(102, 808))
check(has(said(), "Denise Roy recrute pour Zul’Farrak"), "  a new listing from the same leader: one more")

--------------------------------------------------------------------------------
-- Pacing: at most one a minute, merged
--------------------------------------------------------------------------------

fresh()
from("Denise Roy", "GL", gl(100, 799))
eq(#said(), 1, "the first: at once")
from("Émile Côté", "GL", gl(200, 808))
from("Félix Gagnon", "GL", gl(300, 799))
from("Gaëlle Roy", "GL", gl(400, 808))
WoW.advance(30)
eq(#said(), 0, "  three more within the minute: nothing yet")
eq(toast().title:GetText(), "Mortemines", "  the toast still shows the first")
WoW.advance(30)
lines = said()
eq(#lines, 1, "  a minute after the first: one line")
check(has(lines, "Gaëlle Roy recrute pour Zul’Farrak : Soigneur, Dégâts. Et 2 autres groupes. [Voir]"),
    "  naming the newest, counting the others")
eq(toast().hint:GetText(), "+2 autres groupes", "  the toast too")
eq(plain(toast().who:GetText()), "Gaëlle Roy 30", "  showing the newest")
from("Émile Côté", "GL", gl(200, 808, { rev = 201 }))
WoW.advance(70)
eq(#said(), 0, "  an update of a merged one later: nothing")
-- One merged: "Et 1 autre groupe".
fresh()
from("Denise Roy", "GL", gl(100, 799))
from("Émile Côté", "GL", gl(200, 808))
from("Félix Gagnon", "GL", gl(300, 799))
said()
WoW.advance(60)
check(has(said(), "Félix Gagnon recrute pour Mortemines : Soigneur, Dégâts. Et 1 autre groupe. [Voir]"), "one more: singular")
eq(toast().hint:GetText(), "+1 autre groupe", "  on the toast too")

-- A queued listing replaced by a newer id heard only by WHISPER: nothing.
fresh()
WoW.combat = true
from("Denise Roy", "GL", gl(10, 799))
from("Denise Roy", "GL", gl(11, 799), "WHISPER")
WoW.combat = nil
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.advance(1)
eq(#said(), 0, "a queued id replaced by a silent newer one: nothing")
check(PP.GroupesLive.Count().listings == 1, "  though the newer one counts")

-- One that expired while held (an application keeps it in the model): not told.
fresh()
WoW.combat = true
from("Denise Roy", "GL", gl(100, 799))
check(PP.GroupesLive.Core().Apply(DENISE .. "/L", "d", ""), "the player applies")
WoW.advance(430)
WoW.combat = nil
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.advance(1)
eq(#said(), 0, "expired while held: nothing")
check(not shown(), "  no toast")

--------------------------------------------------------------------------------
-- What the board shows is never told
--------------------------------------------------------------------------------

fresh()
PP.FinderTab.Open()
WoW.advance(1)
T().panel().scroll:SetHeight(400)
PP.GroupesPanel.Redraw(false)
from("Denise Roy", "GL", gl(100, 799))
eq(#said(), 0, "the board open with room: the listing drawn and seen first, nothing told")
check(not shown(), "  no toast")
T().panel().scroll._mouseOver = true
from("Émile Côté", "GL", gl(200, 808))
check(has(said(), "Émile Côté recrute"), "a row held under the pointer: not seen, told")
T().panel().scroll._mouseOver = false
finder:Hide()

--------------------------------------------------------------------------------
-- Holds: combat, loading screens
--------------------------------------------------------------------------------

fresh()
WoW.combat = true
from("Denise Roy", "GL", gl(100, 799))
eq(#said(), 0, "in combat: held")
check(not shown(), "  no toast")
WoW.combat = nil
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.advance(1)
check(has(said(), "Denise Roy recrute"), "  told once combat ends")
check(shown(), "  the toast too")
-- The hold off: at once.
fresh({ db = { groupListedChat = true, groupListedCombat = false } })
WoW.combat = true
from("Denise Roy", "GL", gl(100, 799))
check(has(said(), "Denise Roy recrute"), "the combat hold off: told in combat")
WoW.combat = nil
-- Turned off while held: told at the next redraw.
fresh()
WoW.combat = true
from("Denise Roy", "GL", gl(100, 799))
eq(#said(), 0, "held in combat")
PP.Settings.SetGroupListedCombat(false)
WoW.advance(1)
check(has(said(), "Denise Roy recrute"), "  the hold turned off: told")
WoW.combat = nil

-- At login: held until the first PLAYER_ENTERING_WORLD.
local atLogin
fresh({ atLogin = function() atLogin = ParsePartout.GroupesNotify.Holding() end })
eq(atLogin, true, "at login, before the first loading screen ends: held")
check(not N().Holding(), "  after it: not")
-- A loading screen.
fresh()
WoW.fire("PLAYER_LEAVING_WORLD")
from("Denise Roy", "GL", gl(100, 799))
eq(#said(), 0, "during a loading screen: held")
WoW.fire("PLAYER_ENTERING_WORLD", false, true)
WoW.advance(1)
check(has(said(), "Denise Roy recrute"), "  told once it ends")
-- A loading screen inside combat: combat ends first, then the loading screen.
fresh()
WoW.combat = true
WoW.fire("PLAYER_LEAVING_WORLD")
from("Denise Roy", "GL", gl(100, 799))
WoW.combat = nil
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.advance(1)
eq(#said(), 0, "combat over, the loading screen not: held")
WoW.fire("PLAYER_ENTERING_WORLD", false, true)
WoW.advance(1)
eq(#said(), 1, "  both over: told once")
-- The reverse: the loading screen ends first, then combat.
fresh()
WoW.fire("PLAYER_LEAVING_WORLD")
WoW.combat = true
from("Denise Roy", "GL", gl(100, 799))
WoW.fire("PLAYER_ENTERING_WORLD", false, true)
WoW.advance(1)
eq(#said(), 0, "the loading screen over, combat not: held")
WoW.combat = nil
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.advance(1)
eq(#said(), 1, "  both over: told once")

--------------------------------------------------------------------------------
-- What drops it: an output off, the board off, a reset
--------------------------------------------------------------------------------

-- One output off while held: the other delivers.
fresh()
WoW.combat = true
from("Denise Roy", "GL", gl(100, 799))
PP.Settings.SetGroupListedChat(false)
WoW.combat = nil
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.advance(1)
eq(#said(), 0, "the line turned off while held: no line")
check(shown(), "  the toast still comes")
-- Both off while held: nothing, and nothing when one comes back.
fresh()
WoW.combat = true
from("Denise Roy", "GL", gl(100, 799))
PP.Settings.SetGroupListedChat(false)
PP.Settings.SetGroupListedToast(false)
PP.Settings.SetGroupListedChat(true)
WoW.combat = nil
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.advance(1)
eq(#said(), 0, "both turned off while held: dropped")
-- The board off while held: nothing.
fresh()
WoW.combat = true
from("Denise Roy", "GL", gl(100, 799))
PP.Settings.SetGroupBoard(false)
PP.Settings.SetGroupBoard(true)
WoW.combat = nil
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.advance(1)
eq(#said(), 0, "the board off while held: dropped")
-- A reset (the board off and on) with the pacing's wake outstanding: what
-- waited is dropped; the pacing still counts from the last line.
fresh()
from("Denise Roy", "GL", gl(100, 799))
from("Émile Côté", "GL", gl(200, 808))
said()
PP.Settings.SetGroupBoard(false)
check(not shown(), "the board off: the toast closed at once")
PP.Settings.SetGroupBoard(true)
WoW.advance(5)
from("Félix Gagnon", "GL", gl(300, 799))
eq(#said(), 0, "  back on, a new listing within the minute: it waits")
WoW.advance(60)
lines = said()
eq(#lines, 1, "  then one line")
check(has(lines, "Félix Gagnon recrute pour Mortemines : Soigneur, Dégâts. [Voir]"), "  for it alone: what waited went with the reset")
-- A listing held before a reset, then its refresh heard by the new board: not told.
fresh()
WoW.combat = true
from("Denise Roy", "GL", gl(100, 799))
PP.Settings.SetGroupBoard(false)
PP.Settings.SetGroupBoard(true)
from("Denise Roy", "GL", gl(100, 799, { age = 3 }))
eq(PP.GroupesLive.Count().listings, 1, "after a reset, a held listing's refresh: on the board again")
WoW.combat = nil
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.advance(1)
eq(#said(), 0, "  but not told: it isn't new")
-- The same across a guild change and back.
fresh()
WoW.combat = true
from("Denise Roy", "GL", gl(100, 799))
WoW.guild.name = "Autre Guilde"
PP.Roster.Update()
WoW.advance(2)
WoW.guild.name = "Parse Partout"
PP.Roster.Update()
WoW.advance(2)
from("Denise Roy", "GL", gl(100, 799, { age = 3 }))
eq(PP.GroupesLive.Count().listings, 1, "back in the guild, a held listing's refresh: on the board")
WoW.combat = nil
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.advance(1)
eq(#said(), 0, "  but not told")

-- The demo: nothing.
fresh({ dev = true })
SlashCmdList.PARSEPARTOUT("demo")
WoW.advance(1)
check(PP.GroupesDemo.Active(), "the demo")
said()
from("Denise Roy", "GL", gl(100, 799))
WoW.advance(30)
eq(#said(), 0, "  a real listing during the demo: nothing")
check(not shown(), "  no toast")
-- One told, one waiting for the minute, then the demo starts (Codex on
-- 4d1a132): the toast's click opens nothing, it closes, the other is never told.
fresh({ dev = true })
from("Denise Roy", "GL", gl(100, 799))
from("Émile Côté", "GL", gl(200, 808))
said()
check(shown(), "a toast, another listing waiting")
SlashCmdList.PARSEPARTOUT("demo")
local before = #opened
toast():GetScript("OnClick")(toast(), "LeftButton")
eq(#opened, before, "  the demo started: a click on the live toast opens nothing")
check(not shown(), "  it closes")
fresh({ dev = true })
from("Denise Roy", "GL", gl(100, 799))
from("Émile Côté", "GL", gl(200, 808))
said()
SlashCmdList.PARSEPARTOUT("demo")
WoW.advance(1)
check(not shown(), "the demo's first redraw closes the live toast")
WoW.advance(70)
eq(#said(), 0, "  the waiting one is never told during the demo")
PP.GroupesDemo.Stop()
WoW.advance(70)
eq(#said(), 0, "  nor after it")
-- Heard during the demo, the demo closed before the next redraw (Codex on
-- 9580204): never told.
fresh({ dev = true })
SlashCmdList.PARSEPARTOUT("demo")
WoW.advance(1)
said()
hear("Denise Roy", "GL", gl(100, 799))
PP.GroupesDemo.Stop()
WoW.advance(5)
eq(PP.GroupesLive.Count().listings, 1, "heard during the demo, the demo closed at once: on the live board")
eq(#said(), 0, "  but never told")
check(not shown(), "  no toast")

--------------------------------------------------------------------------------
-- Ranks
--------------------------------------------------------------------------------

fresh()
PP.Settings.SetRankMuted("membre", true)
eq(ParsePartoutDB.groups.muteRanks.membre, true, "a rank muted: saved by its key")
from("Émile Côté", "GL", gl(200, 808))
eq(#said(), 0, "  a listing from that rank: nothing")
from("Gaëlle Roy", "GL", gl(400, 808))
check(has(said(), "Gaëlle Roy recrute"), "  another rank: told")
PP.Settings.SetRankMuted("membre", false)
eq(rawget(ParsePartoutDB.groups, "muteRanks"), nil, "  unmuted: nothing saved")
check(N().RankAllowed("Player-1-0BADF00D"), "a sender with no roster row: allowed")
-- A muted rank closes the toast at the next redraw.
fresh()
from("Denise Roy", "GL", gl(100, 799))
check(shown(), "a toast")
PP.Settings.SetRankMuted("raider", true)
WoW.advance(1)
check(not shown(), "  its poster's rank muted: closed")

--------------------------------------------------------------------------------
-- [Voir] and the toast's clicks
--------------------------------------------------------------------------------

fresh()
from("Denise Roy", "GL", gl(100, 799))
local link = (newChat()[1] or ""):match("|H(addon:ParsePartout:g:%d+)|h")
check(link ~= nil, "the line carries a [Voir] link")
WoW.clickLink(link)
WoW.advance(1)
check(finder:IsShown() and PP.FinderTab.IsShown(), "  [Voir]: the finder on our page")
eq(opened[#opened], tok(DENISE, 100), "  at that listing")
finder:Hide()

-- A click on the toast: the finder at that listing, the toast closed.
fresh()
from("Denise Roy", "GL", gl(100, 799))
toast():GetScript("OnClick")(toast(), "LeftButton")
WoW.advance(1)
eq(opened[#opened], tok(DENISE, 100), "a click on the toast: the finder at its listing")
check(finder:IsShown() and PP.FinderTab.IsShown(), "  on our page")
check(not shown(), "  the toast closed")
finder:Hide()
-- Refused (combat, the finder closed): it stays, the reason said.
fresh()
from("Denise Roy", "GL", gl(100, 799))
said()
WoW.combat = true
toast():GetScript("OnClick")(toast(), "LeftButton")
WoW.advance(1)
check(not finder:IsShown(), "in combat: the finder stays closed")
check(shown(), "  the toast stays")
check(has(said(), "combat"), "  the reason said")
WoW.combat = nil
-- A click after its listing ended, before the next redraw: closed, nothing
-- opened; also when another listing arrived meanwhile (the count the same).
fresh()
from("Denise Roy", "GL", gl(100, 799))
hear("Denise Roy", "GX", { id = 100, reason = "x" })
toast():GetScript("OnClick")(toast(), "LeftButton")
eq(#opened, 0, "a click after its listing ended: nothing opened")
check(not shown(), "  closed")
fresh()
from("Denise Roy", "GL", gl(100, 799))
hear("Denise Roy", "GX", { id = 100, reason = "x" })
hear("Émile Côté", "GL", gl(200, 808))
toast():GetScript("OnClick")(toast(), "LeftButton")
eq(#opened, 0, "  another arriving in the same moment: nothing opened")
check(not shown(), "  closed")

-- A click anywhere else closes it; one on it (or inside it) doesn't.
fresh()
from("Denise Roy", "GL", gl(100, 799))
WoW.mouseFoci = { toast().glass.top }
WoW.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
check(shown(), "a mouse down inside it: kept")
WoW.mouseFoci = { toast() }
WoW.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
check(shown(), "  on it: kept")
WoW.mouseFoci = { CreateFrame("Frame", nil, UIParent) }
WoW.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
check(not shown(), "  on another frame (a window over it): closed")
fresh()
from("Denise Roy", "GL", gl(100, 799))
WoW.mouseFoci = {}
WoW.fire("GLOBAL_MOUSE_DOWN", "RightButton")
check(not shown(), "  on the world: closed")
check(not toast():IsEventRegistered("GLOBAL_MOUSE_DOWN"), "  and it stops listening")

-- What else closes it.
fresh()
from("Denise Roy", "GL", gl(100, 799))
from("Denise Roy", "GX", { id = 100, reason = "f" })
check(not shown(), "its listing ended: closed")
fresh()
from("Denise Roy", "GL", gl(100, 799))
WoW.group = { leader = false, units = { { guid = FELIX, name = "Félix Gagnon" } } }
WoW.fire("GROUP_ROSTER_UPDATE")
check(not shown(), "the player joins a group: closed at once, before the board's debounce")
fresh()
from("Denise Roy", "GL", gl(100, 799))
PP.Settings.SetGroupBoard(false)
check(not shown(), "the board off: closed")
fresh()
from("Denise Roy", "GL", gl(100, 799))
PP.Settings.SetGroupListedToast(false)
check(not shown(), "the toast turned off: closed at once")
fresh()
from("Denise Roy", "GL", gl(100, 799))
WoW.guild.name = "Autre Guilde"
PP.Roster.Update()
check(not shown(), "a guild change: closed at once")
-- Seen on the board: closed.
fresh()
from("Denise Roy", "GL", gl(100, 799))
PP.FinderTab.Open()
WoW.advance(1)
T().panel().scroll:SetHeight(400)
PP.GroupesPanel.Redraw(false)
WoW.advance(1)
check(not shown(), "its row seen on the board: closed")
finder:Hide()

--------------------------------------------------------------------------------
-- The toast's portrait and tint
--------------------------------------------------------------------------------

local function idOf(guid) return tonumber(guid:match("%-(%x+)$"), 16) end
fresh({ pack = pack({ [idOf(DENISE)] = { a = 1 } }) })
from("Denise Roy", "GL", gl(100, 799))
check(toast().portrait:IsShown() and not toast().emblem:IsShown(), "the poster's Armory portrait")
check(toast().portrait:GetTexture():find(tostring(idOf(DENISE)) .. ".tga", 1, true) ~= nil, "  its file")
eq(tints[#tints], "0.00 0.44 1.00 0.30", "  the glass tinted with Parse Bleu")
WoW.advance(60)
from("Émile Côté", "GL", gl(200, 808))
check(toast().emblem:IsShown() and not toast().portrait:IsShown(), "none in the pack: the addon's emblem")
eq(toast().emblem:GetTexture(), PP.GroupesToast.EMBLEM, "  the emblem")
eq(tints[#tints], "pearl", "  no team: Pearl's own glass")
fresh({ pack = pack({ [idOf(DENISE)] = { a = 1 } }), db = { groupListedToast = true, armory = false } })
from("Denise Roy", "GL", gl(100, 799))
check(toast().emblem:IsShown() and not toast().portrait:IsShown(), "the Armory switched off: the emblem")
check(PP.GroupesToast.TeamOf(DENISE) == PP.Directory.TEAM.bleu, "the team from the directory")
check(PP.GroupesToast.TeamOf(GAELLE) == PP.Directory.TEAM.gris, "  a leader: the team led")
eq(PP.GroupesToast.TeamOf(EMILE), nil, "  none without a team")

--------------------------------------------------------------------------------
-- In English
--------------------------------------------------------------------------------

fresh()
PP.Settings.SetLanguage("en")
from("Denise Roy", "GL", gl(100, 799, { minLevel = 20 }))
check(has(said(), "Denise Roy is recruiting for Mortemines: Healer, Damage. Level 20+. [View]"), "in English")
eq(toast().hint:GetText(), "Click to view", "  the toast too")
eq(plain(toast().who:GetText()), "Denise Roy 38 · Level 20+", "  its level")

--------------------------------------------------------------------------------
-- Options: the outputs, the hold and the rank boxes
--------------------------------------------------------------------------------

fresh({ db = {} })
local function groupsPage()
    for _, p in ipairs(PP.Options._test.pages) do if p.key == "OPTIONS_GROUPS" then return p.frame end end
end
groupsPage():Show()
local O = PP.Options._test
local boxes = O.rankBoxes
check(not O.groupListedChat:GetChecked() and not O.groupListedToast:GetChecked(), "the outputs unticked by default")
check(O.groupListedCombat:GetChecked(), "  the hold ticked")
check(not O.groupListedCombat:IsEnabled(), "  greyed while both outputs are off")
local labels = {}
for i, b in ipairs(boxes) do if b:IsShown() then labels[#labels + 1] = b.label:GetText() end end
eq(table.concat(labels, ", "), "Maître de guilde, Officier, Raider, Membre", "a box per rank, the client's names, highest first")
check(boxes[1]:GetChecked() and boxes[4]:GetChecked(), "  all ticked")
check(not boxes[1]:IsEnabled(), "  greyed while both outputs are off")
O.groupListedChat:SetChecked(true)
O.groupListedChat:GetScript("OnClick")(O.groupListedChat)
check(N().ChatOn(), "the line ticked: on")
eq(ParsePartoutDB.groupListedChat, true, "  saved")
check(boxes[1]:IsEnabled() and O.groupListedCombat:IsEnabled(), "  the hold and the ranks enabled")
boxes[4]:SetChecked(false)
boxes[4]:GetScript("OnClick")(boxes[4])
eq(ParsePartoutDB.groups.muteRanks.membre, true, "unticking Membre mutes it, by its key")
check(not boxes[4]:GetChecked(), "  still unticked after the refresh")
boxes[4]:SetChecked(true)
boxes[4]:GetScript("OnClick")(boxes[4])
eq(rawget(ParsePartoutDB.groups, "muteRanks"), nil, "  ticked again: nothing saved")
-- Accents and spaces: the client's name and the key agree.
boxes[1]:SetChecked(false)
boxes[1]:GetScript("OnClick")(boxes[1])
check(N().RankMuted(PP.Directory.RankKey("Maître  de   Guilde")), "a rank with accents and spaces: muted by its key")
fresh({ db = {} })
-- A rank the guild adds later: a box, ticked.
groupsPage():Show()
boxes = PP.Options._test.rankBoxes
table.insert(WoW.guild.ranks, "Recrue")
PP.Roster.Update()
WoW.advance(2)
check(boxes[5]:IsShown() and boxes[5].label:GetText() == "Recrue", "a rank added: its box, while the page shows")
check(boxes[5]:GetChecked(), "  ticked")
-- Not readable yet, a secret name, outside the guild.
local realName = GuildControlGetRankName
GuildControlGetRankName = function() return WoW.Secret("rank") end
local ranks, why = N().Ranks()
check(ranks == nil and why == "OPTIONS_GROUP_RANKS_WAIT", "a secret rank name: not read")
PP.Options.Refresh()
check(not boxes[1]:IsShown() and not boxes[1].label:IsShown(), "  no box, nor its label")
check(PP.Options._test.ranksNote:GetText():find("pas encore lus", 1, true), "  and the page says why")
GuildControlGetRankName = realName
local realCount = GuildControlGetNumRanks
GuildControlGetNumRanks = function() return 0 end
ranks, why = N().Ranks()
check(ranks == nil and why == "OPTIONS_GROUP_RANKS_WAIT", "no ranks yet: not read")
GuildControlGetNumRanks = realCount
WoW.guild.name = "Autre Guilde"
PP.Roster.Update()
WoW.advance(2)
ranks, why = N().Ranks()
check(ranks == nil and why == "OPTIONS_GROUP_RANKS_NONE", "outside Parse Partout: no ranks")
check(not boxes[1]:IsShown(), "  no box")

done("test_groupes_notify")
