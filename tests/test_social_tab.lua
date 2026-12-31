-- The host of our side tabs on the Social window (SocialTab.lua, #171,
-- docs/QUICK-JOIN.md section 3): two tabs in the slots under Blizzard's, one
-- page of ours at a time, a tab added late. The raid
-- invites' own tab through it: test_core_invite_ui.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local social, sx = newSocialUIFrame()
local callbacks = 0
local register = social.RegisterCallback
rawset(social, "RegisterCallback", function(...) callbacks = callbacks + 1; return register(...) end)
local PP = loadAddon()
PP.Settings.SetQuickJoin(false)         -- Quick Join's own tab: test_quick_join_ui
local Social = PP.SocialTab

local function y(w) return select(5, w:GetPoint(1)) end
local want, drawn = { a = true, b = true }, {}
local function spec(key, order)
    return { key = key, order = order, icon = "Interface\\Icons\\INV_Misc_QuestionMark", tip = "COREINV_TAB_TIP",
             build = function(p) p.built = key end, shown = function() return want[key] end,
             draw = function() drawn[#drawn + 1] = key end }
end

ShowUIPanel(social)
WoW.advance(0)
eq(callbacks, 3, "the window's three callbacks, once")

-- The second tab first (the raid invites' plugin can load before): placed at
-- once in the open window, in the first slot; then the other takes that slot.
local b = Social.Add(spec("b", 2))
check(b.tab:IsShown(), "added with the window open: placed at once")
eq(b.page.built, "b", "  its page built by the feature")
eq(y(b.tab), Social.SlotY(4, 55), "  alone: the slot under Blizzard's 4")
local a = Social.Add(spec("a", 1))
eq(callbacks, 3, "more tabs: no second registration")
eq(y(a.tab), Social.SlotY(4, 55), "a lower order: the first slot")
eq(y(b.tab), Social.SlotY(5, 55), "  the other one moved a slot down")
sx.setCount(6)
sx.feature()
WoW.advance(0)
eq(y(a.tab) .. "/" .. y(b.tab), Social.SlotY(6, 55) .. "/" .. Social.SlotY(7, 55), "Blizzard's tabs rebuilt: both follow")

-- One page at a time.
WoW.tabUp(a.tab, "LeftButton", true)
check(a.page:IsShown() and a.tab.SelectedTexture:IsShown(), "a's click: its page, its tab checked")
eq(table.concat(drawn, " "), "a", "  drawn by its feature")
WoW.tabUp(b.tab, "LeftButton", true)
check(b.page:IsShown() and not a.page:IsShown(), "b's click: its page instead of a's")
check(b.tab.SelectedTexture:IsShown() and not a.tab.SelectedTexture:IsShown(), "  one tab checked")
sx.click(1)
check(not b.page:IsShown() and not b.tab.SelectedTexture:IsShown(), "one of Blizzard's tabs: closed")
WoW.tabUp(a.tab, "LeftButton", true)
a.tab._scripts.OnEnter(a.tab)
eq(GameTooltip._lines[1], PP.L("COREINV_TAB_TIP"), "the tab's tooltip: its own text")

-- A feature that no longer wants its tab: gone, its page too, no hole left;
-- the other's page untouched.
want.a = false
Social.Place()
check(not a.tab:IsShown() and not a.page:IsShown(), "a no longer wanted: its tab and page gone")
eq(y(b.tab), Social.SlotY(6, 55), "  b moves up")
check(not Social.Show(a) and not Social.Open(a), "  and it can't be shown or opened")
WoW.tabUp(b.tab, "LeftButton", true)
Social.Place()
check(b.page:IsShown(), "another placement leaves b's page open")
HideUIPanel(social)
check(not b.page:IsShown(), "the window's hide: closed")

-- Open, from a slash command.
want.a = true
check(Social.Open(a), "Open with the window shut: on its way")
WoW.advance(0)
check(social:IsShown() and a.page:IsShown(), "  the window, then the page")
check(Social.Open(b) and b.page:IsShown() and not a.page:IsShown(), "Open with the window shown: at once, a's page closed")
HideUIPanel(social)
WoW.combat = true
newChat()
check(not Social.Open(a) and not social:IsShown(), "Open in combat: the window stays shut")
check(chatHas("Pas pendant un combat"), "  and says why")
WoW.combat = false

-- What a feature may ask for: the client's atlas, a count, the window's life.
WoW.atlases["pp-test-atlas"] = { width = 30, height = 30 }
local lives = 0
local e = spec("e", 4)
e.atlas, e.counted, e.window, e.tip = "pp-test-atlas", true, function() lives = lives + 1 end, function() return "écrit" end
want.e = true
ShowUIPanel(social)
WoW.advance(0)
Social.Add(e)
eq(e.tab.activeAtlas, "pp-test-atlas", "an atlas the client has: the tab's icon")
check(e.count ~= nil and not e.count:IsShown(), "  a count, hidden until set")
e.tab._scripts.OnEnter(e.tab)
eq(GameTooltip._lines[1], "écrit", "  its tooltip from a function")
check(lives > 0, "  told at a placement")
lives = 0
HideUIPanel(social)
eq(lives, 1, "  and when the window hides")

-- One tab looks selected at a time, Blizzard's or ours.
local function lit()
    local n = 0
    for t in social:EnumerateTabs() do if t.SelectedTexture:IsShown() then n = n + 1 end end
    local ours = 0
    for _, o in ipairs({ e }) do if o.tab.SelectedTexture:IsShown() then ours = ours + 1 end end
    return n .. "/" .. ours
end
WoW.atlases["pp-test-atlas-inactive"] = { width = 33, height = 33 }
local g = spec("g", 5)
g.atlas, g.counted = "pp-test-atlas", true
want.g = true
ShowUIPanel(social)
WoW.advance(0)
Social.Add(g)
e = g
eq(lit(), "1/0", "a tab just built: only Blizzard's is selected")
eq(g.tab.Icon._atlas, "pp-test-atlas-inactive", "  ours with its inactive icon")
Social.Show(g)
eq(lit(), "0/1", "our page open: only ours")
eq(g.tab.Icon._atlas, "pp-test-atlas", "  with its active icon")
sx.feature()
WoW.advance(0)
eq(lit(), "0/1", "  still so after a rebuild")
Social.Hide()
eq(lit(), "1/0", "our page closed: Blizzard's selected one again")
Social.Show(g)
want.g = false
Social.Place()
eq(lit(), "1/0", "  also when its feature no longer wants its tab")
want.g = true
Social.Place()
Social.Count(g, 3)
check(g.count:IsShown() and g.count:GetText() == "3", "a count")
eq(select(2, g.tab:GetFinalIconAnchorOffsets()), Social.LIFT, "  lifts the icon over it")
Social.Count(g, 0)
check(not g.count:IsShown() and select(2, g.tab:GetFinalIconAnchorOffsets()) == 0, "  none at 0, the icon back")
HideUIPanel(social)

-- A client without the tab template: recorded once, never offered, the other
-- tabs unaffected.
local safe = PP.API.SafeFrame
local tries = 0
PP.API.SafeFrame = function(...) tries = tries + 1; return (safe(...)), false end
local c = Social.Add(spec("c", 3))
Social.Place()
eq(tries, 1, "no template: one try")
check(c.tab == nil and c.page == nil, "  no tab, no page")
newChat()
want.c = true
check(not Social.Open(c), "  Open refuses")
check(chatHas("n'est pas disponible"), "  and says so")
PP.API.SafeFrame = safe

-- The Social window loaded after us: the tab waits for it.
SocialUIFrame = nil
local PP2 = loadAddon()
local d = PP2.SocialTab.Add(spec("a", 1))
check(d.tab == nil, "no Social window yet: nothing built")
newSocialUIFrame()
WoW.fire("ADDON_LOADED", "Blizzard_SocialUI")
check(d.tab ~= nil and d.page ~= nil, "  its addon loaded: built")

done("test_social_tab")
