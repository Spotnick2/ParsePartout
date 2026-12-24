-- The raid progress on screen (#165): the tab with the pack, a fight, the
-- switches and the age; three views in both windows; the cards, the table, the
-- tooltips, the address to copy; both languages, the sizes. Invented data.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")
WoW.guild = {
    name = "Parse Partout", myRank = 5,
    ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member", "Initiate" },
    members = { { name = "Aline Dubois", rank = 4, level = 60, class = "MAGE", className = "Mage", zone = "Orgrimmar", note = "Parse Orange",
                  online = true, guid = "Player-1-00000001" } },
}
WoW.members = nil
WoW.addonVersion = "0.2.0"
local DAY = 86400
local AT = WoW.epoch - 2 * DAY
local hyjal = { 3337, 3338, 3345, 3346, 3344, 3339, 3340, 3341, 3342, 3343, 3347, 3348, 3349 }
local function progress()
    local killed = {}
    for i = 1, 12 do killed[hyjal[i]] = true end
    local kills = {}
    for i = 1, 10 do kills[hyjal[i]] = { kill = AT - 5 * DAY } end
    kills[3349] = { pulls = 9, best = 21.03, last = AT - DAY }
    return { rev = 1, at = AT, guild = 835737,
        zones = {
            { id = 3001, bosses = { 251084 }, killed = {} },
            { id = 3002, bosses = hyjal, killed = killed, world = { 3039, "uncommon" }, region = { 1216, "legendary" }, server = { 437, "mystery" } },
            { id = 3003, bosses = { 3491, 3486 }, killed = { [3491] = true }, world = { 12, "rare" } },
        },
        teams = {
            orange = { id = 77, zones = { [3002] = { reports = 2, last = AT, bosses = kills } } },
            gris = { id = 78, zones = { [3003] = { reports = 1, last = AT - DAY, bosses = { [3486] = { pulls = 3, best = 0.2, last = AT - DAY } } } } },
        } }
end
local function pack(p, built)
    return { format = 1, built = built or AT, guild = 212003, chars = {}, progress = p }
end
local PP = loadAddon()
local A, W, G, D, Ar = PP.Annuaire, PP.Window, PP.ProgressPanel, PP.Drawers, PP.Armory
local function click(w) w._scripts.OnClick(w, "LeftButton") end
local function tipOf(w)
    w._scripts.OnEnter(w)
    local out = { tostring(GameTooltip._text or "") }
    for _, l in ipairs(GameTooltip._lines or {}) do out[#out + 1] = type(l) == "table" and (l.text or l[1]) or l end
    w._scripts.OnLeave(w)
    return table.concat(out, " ")
end
local function has(text, part, what) check(text:find(part, 1, true) ~= nil, what .. ": " .. text) end
local function parts() return G._test.parts() end
local function shownTabs()
    local out = {}
    for i, t in ipairs(W._test.frame().tabs) do if t:IsShown() then out[#out + 1] = i end end
    return table.concat(out, " ")
end
local function reload(p, built)
    Ar._test.reset()
    WoW.pack = p and pack(p, built) or nil
    A.Refresh()
end

--------------------------------------------------------------------------------
-- The tab comes with the pack
--------------------------------------------------------------------------------
WoW.pack = pack(progress())
WoW.combat = true
W.Show()
local tabs = W._test.frame().tabs
eq(shownTabs(), "1 2", "opened in a fight: the pack waits, no third tab")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
eq(shownTabs(), "1 2 3", "the fight over: the tab comes with the pack")
W.Hide()
Ar._test.reset()
W.Show()
eq(shownTabs(), "1 2 3", "loaded by the opening itself: there at once")
has(tabs[3]:GetText(), "Progression", "  its name")
has(tabs[3]:GetText(), "Media\\WarcraftLogs:16:16|t", "  with the emblem, whole and untinted")
has(tipOf(tabs[3]), "Warcraft Logs", "  its source in its tooltip")
for what, spoil in pairs({
    ["a pack from before the progress"] = function() reload(nil); Ar._test.reset(); WoW.pack = pack(nil); A.Refresh() end,
    ["a shape it doesn't know"] = function() local p = progress(); p.rev = 2; reload(p) end,
    ["read over 30 days ago, in a fresh pack"] = function() local p = progress(); p.at = WoW.epoch - 31 * DAY; reload(p, WoW.epoch) end,
    ["no pack"] = function() reload(nil) end,
}) do
    spoil()
    eq(shownTabs(), "1 2", "no tab: " .. what)
end
local checks, realCheck = 0, PP.Progress.Check
PP.Progress.Check = function(...) checks = checks + 1; return realCheck(...) end
reload(progress())
A.Refresh()
A.Refresh()
eq(checks, 1, "the shape is checked once a pack")
eq(shownTabs(), "1 2 3", "back with a good pack")

--------------------------------------------------------------------------------
-- The view
--------------------------------------------------------------------------------
local panel = A.Panel()
check(G._test.frame() == nil, "nothing built before the first visit")
D.Open("teams")
click(tabs[3])
eq(A.View(), "progress", "the third tab")
check(tabs[3]._locked and not tabs[1]._locked and not tabs[2]._locked, "  selected")
check(G._test.frame():IsShown() and not panel.body:IsShown() and not panel.search:IsShown() and not panel.online:IsShown(), "  in the list's place")
eq(D.Current(), "teams", "  the outside drawer stays")
D.Close(true)
local c = parts().cards
eq(c[2].name:GetText() .. " " .. c[2].count:GetText(), "Sommet d’Hyjal 12/13", "a card: the raid, the kills")
eq(c[2].world:GetText(), "Monde : |cff1eff003039|r", "  the world rank, in Warcraft Logs' colour")
eq(c[2].under:GetText(), "Région : |cffff80001216|r    Serveur : 437", "  the others under it, plain when the colour is unknown")
eq(c[1].world:GetText() .. c[1].under:GetText(), "", "  no rank: nothing said")
check(not c[1].bar:IsShown() and c[2].bar:IsShown(), "  no kill: no bar")
local r = parts().rows
eq(r[1].name.text:GetText() .. " " .. r[1].count:GetText(), "|cffe8b83aGuilde|r 12/13", "the raid of the newest log: the guild first")
has(r[2].name.text:GetText(), "Orange", "  then the team that logged it")
eq(r[2].count:GetText(), "10/13", "  its own kills")
eq(r[2].trying.text:GetText(), "Le roi sauvage · 21 % · essais : 9", "  the last boss tried")
eq(r[3].none:GetText() .. r[3].count:GetText(), "Aucun log", "a team with no log: said, never 0/13")
eq(#r[3].squares, 0, "  and no square")
eq(r[1].trying.text:GetText(), "", "the guild has no boss in progress")
has(tipOf(r[2].squares[1]), "Bandalar, gardien du sommet Tué le ", "a square: the boss, its date")
has(tipOf(r[1].squares[1]), "gardien du sommet Tué", "  the guild's")
check(not tipOf(r[1].squares[1]):find("Tué le", 1, true), "  which has no date")
has(tipOf(r[2].squares[13]), "Meilleur essai : 21 % de vie restante. Essais : 9", "  one tried")
has(tipOf(r[2].squares[13]), "estimation", "  an estimate, said so")
has(tipOf(r[2].squares[11]), "Aucun kill connu au " .. Ar.DateText(AT), "  one with no kill known, as of the read")
has(tipOf(r[2].trying), "Le roi sauvage", "  the last boss tried's too")
has(tipOf(parts().head.name), "sous son nom", "why a team can show less than the guild")
eq(parts().source:GetText(), "Source : Warcraft Logs, lu le " .. Ar.DateText(AT), "the source and its date")
click(c[3])
eq(r[2].name.label:match("Gris") or "", "Gris", "another card: that raid's table")
eq(r[2].trying.text:GetText(), "Ancien Griffe-nouée · 1 % · essais : 3", "  a sliver left is 1 %, never 0")
check(not r[2].squares[3]:IsShown(), "  the squares of the longer raid gone")
A.Refresh()
check(r[2].name.label:find("Gris", 1, true), "  kept through a redraw")

-- The address to copy.
local marked
local function copy()
    local c = parts().copy
    c.box.HighlightText = function(self) marked = self:GetText() end
    return c
end
eq(parts().copy, nil, "no copy box before the first click")
click(parts().link)
copy()
click(parts().link)
check(copy():IsShown() and copy().text:GetText() == PP.L("PROGRESS_COPY"), "the button: the address to copy")
eq(marked, "https://forever.warcraftlogs.com/guild/id/835737", "  the guild's, selected")
click(r[2].name)
eq(marked, "https://forever.warcraftlogs.com/guild/progress/78?zone=3003", "a team's name: its page on this raid")
eq(#WoW.popups, 0, "  never in Blizzard's shared popups: their taint breaks Quit")
check(r[3].name:IsEnabled() and r[3].none:GetText() == "Aucun log", "a team known by another raid's log: its page too")
check(not r[4].name:IsEnabled() and not r[1].name:IsEnabled(), "one the pack doesn't know, and the guild's row: not clickable")
for _, key in ipairs({ "OnEscapePressed", "OnEnterPressed" }) do
    copy().box._scripts[key](copy().box)
    check(not copy():IsShown(), "  " .. key .. " closes it")
    click(r[2].name)
    check(copy():IsShown(), "  a click: back")
end
click(copy().close)
check(not copy():IsShown(), "  its button too")
click(r[2].name)
click(tabs[1])
check(not copy():IsShown() and not G._test.frame():IsShown() and panel.body:IsShown(), "the view left: closed with it")
click(tabs[3])
r[2].squares[1]._scripts.OnEnter(r[2].squares[1])
A.Refresh()
check(GameTooltip:IsShown() and GameTooltip:GetOwner() == r[2].squares[1], "hovered through a redraw: the tooltip stays")
click(tabs[1])
check(not GameTooltip:IsShown(), "  gone with the view")

-- Old data.
click(tabs[3])
local p = progress()
p.at = WoW.epoch - 16 * DAY
reload(p, WoW.epoch)
click(tabs[3])                               -- the pack read again closed the view
has(parts().source:GetText(), "|cffff9933", "past 15 days: the date in orange")

--------------------------------------------------------------------------------
-- What takes the view away, shown or not
--------------------------------------------------------------------------------
reload(progress())
eq(A.View(), "list", "the pack read again: a view gone doesn't come back by itself")
for what, off in pairs({
    ["its switch"] = { function() PP.Settings.SetProgress(false) end, function() PP.Settings.SetProgress(true) end },
    ["the Armory's"] = { function() PP.Settings.SetArmory(false) end, function() PP.Settings.SetArmory(true) end },
    ["its age"] = { function() ParsePartoutArmoryData.progress.at = WoW.epoch - 31 * DAY; A.Refresh() end,
                    function() ParsePartoutArmoryData.progress.at = AT; A.Refresh() end },
}) do
    for _, hidden in ipairs({ false, true }) do
        local name = what .. (hidden and ", the window closed" or "")
        W.Show()
        click(tabs[3])
        if hidden then W.Hide() end
        off[1]()
        eq(A.View("window"), "list", name .. ": the list")
        check(not tabs[3]:IsShown(), "  no tab")
        if not hidden then check(panel.body:IsShown() and not G._test.frame():IsShown(), "  drawn at once") end
        A.ShowView("progress")
        eq(A.View(), "list", "  nothing opens it")
        off[2]()
        W.Show()
        eq(A.View() .. " " .. shownTabs(), "list 1 2 3", "  back: the tab, on the list")
    end
end
click(tabs[3])
ParsePartoutArmoryData.progress.at = WoW.epoch - 31 * DAY
eq(A.View(), "list", "too old since the last redraw: already the list to whoever asks")
ParsePartoutArmoryData.progress.at = AT
eq(rawget(ParsePartoutDB, "progress"), nil, "on is the default, not saved")
click(tabs[3])
PP.Settings.SetOverview(false)
eq(A.View() .. " " .. shownTabs(), "progress 1 3", "the Aperçu off: this view stays")
PP.Settings.SetProgress(false)
eq(shownTabs(), "", "both off: no tabs")
PP.Settings.SetProgress(true)
PP.Settings.SetOverview(true)
A.ShowWho({ class = "MAGE" })
check(A.ViewState().who ~= nil, "who a count is")
click(tabs[3])
check(A.ViewState().who == nil and not panel.whoText:IsShown(), "  ended by this view")

--------------------------------------------------------------------------------
-- The guild window's menu
--------------------------------------------------------------------------------
W.Hide()
local cf = newCommunitiesFrame()
WoW.fire("ADDON_LOADED", "Blizzard_Communities")
cf:UpdateCommunitiesTabs()
WoW.advance(0)
PP.GuildTab.Show()
local menu = panel.viewsButton
eq(A.View() .. "/" .. A.View("window"), "list/progress", "its own view")
menu:OpenMenu()
eq(#menu._items, 3, "three entries")
has(menu._items[3].text, "WarcraftLogs:16:16|t Progression", "  the emblem on this one")
GameTooltip:ClearLines()
menu._items[3].tooltip(GameTooltip, menu._items[3])
has(tostring(GameTooltip._lines[1]), PP.L("PROGRESS_TAB_TIP"), "  its source on hover")
menu._items[3].pick()
menu:CloseMenu()
eq(A.View(), "progress", "picked")
D.Open("teams")
eq(A.View() .. " " .. tostring(D.Current()), "list teams", "an inside drawer: the list, then the drawer")
menu:OpenMenu()
menu._items[3].pick()
eq(D.Current(), nil, "  and back: the drawer gone")
menu._items[2].pick()
PP.Settings.SetProgress(false)
menu._items[3].pick()
eq(A.View(), "overview", "an entry gone since the menu opened: nothing")
menu:CloseMenu()
PP.Settings.SetProgress(true)
A.ShowView("progress")
local used = 48 + 10
for _, b in ipairs({ panel.versions, panel.teams, panel.groups, panel.bank, menu }) do used = used + b:GetWidth() + 6 end
check(used <= 634, "the row of buttons fits the guild window: " .. used)
-- No dropdown on this client: a button that goes round the views.
PP.GuildTab.Hide()

--------------------------------------------------------------------------------
-- The languages, the sizes
--------------------------------------------------------------------------------
W.Show()
click(tabs[3])
click(parts().cards[2])
local f = G._test.frame()
local function box(b)
    local q = b._points[1]
    return q[4], -q[5], q[4] + b:GetWidth(), -q[5] + b:GetHeight()
end
for _, lang in ipairs({ "fr", "en" }) do
    PP.Settings.SetLanguage(lang)
    has(tabs[3]:GetText(), lang == "fr" and "Progression" or "Progress", lang .. ": the tab")
    has(r[2].trying.text:GetText(), lang == "fr" and "Le roi sauvage" or "The Wild King", lang .. ": the bosses")
    for _, size in ipairs({ { 626, 333 }, { 626, 468 }, { 866, 608 } }) do
        f._width, f._height = size[1], size[2]
        A.Refresh()
        local name = lang .. " " .. size[1] .. "x" .. size[2]
        local all, bad, bottom = {}, 0, 0
        for _, card in ipairs(parts().cards) do all[#all + 1] = card end
        for _, row in ipairs(parts().rows) do
            for _, b in ipairs({ row.name, row.count, row.trying }) do all[#all + 1] = b end
            for _, b in ipairs(row.squares) do if b:IsShown() then all[#all + 1] = b end end
        end
        for i, b in ipairs(all) do
            local l, t, ri, bt = box(b)
            if l < 0 or t < 0 or ri > size[1] or bt > size[2] - G.FOOT_H then bad = bad + 1 end
            bottom = math.max(bottom, bt)
            for j = 1, i - 1 do
                local l2, t2, r2, b2 = box(all[j])
                if l < r2 and l2 < ri and t < b2 and t2 < bt then bad = bad + 1 end
            end
        end
        eq(bad, 0, name .. ": every piece inside, above the source line, none over another")
        -- The stub counts 7 px a character; the small font is 5.3 at most.
        for _, card in ipairs(parts().cards) do
            check((card.name:GetUnboundedStringWidth() + card.count:GetUnboundedStringWidth()) * 5.3 / 7 + 22 <= card:GetWidth(),
                name .. ": " .. card.name:GetText() .. " fits its card")
            check(card.under:GetUnboundedStringWidth() * 5.3 / 7 + 16 <= card:GetWidth(), name .. ":   its ranks too")
        end
    end
end
f._width, f._height = nil, nil
eq(G.Sizes(626, 333, 13).row, 27, "the guild window's rows")
eq(G.Sizes(626, 333, 26).square, 8, "26 bosses: narrow squares")
eq(G.Sizes(626, 333, 27).square, nil, "27: none, the count alone")
local many = progress()
for i = 14, 30 do many.zones[2].bosses[i] = 9000 + i end
reload(many)
click(tabs[3])
click(parts().cards[2])
check(not r[1].squares[1]:IsShown() and r[1].count:GetText() == "12/30", "  drawn so")
eq((PP.Progress.BossName(9014, "fr")), nil, "a boss this version doesn't know")
many = progress()
many.zones[3].id = 3004
many.zones[3].bosses[2] = 9001
many.teams.gris.zones = { [3004] = { reports = 1, last = AT, bosses = { [9001] = { pulls = 1, best = 50, last = AT } } } }
reload(many)
click(tabs[3])
click(parts().cards[3])
eq(parts().cards[3].name:GetText() .. ", " .. r[2].trying.text:GetText(), "Raid 3004, Boss 9001 · 50% · pulls: 1", "  is called by its number")

done("test_progress_ui")
