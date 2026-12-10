-- PartoutProbe, Fiche.lua: what the Armory sheet (#134, a guildmate's gear and
-- talents in a drawer) needs from the client, measured before the drawer is
-- written. One client, out of combat. Nothing is sent anywhere: no chat, no
-- whisper, no invite; the chat box is never touched.
--
--   /fp steps partout fiche
--     F1  every class's talent tree from any character: the three display
--         groups (C_Traits.GetGroupDisplayInfoByTreeID) and node counts
--         against the client's tables at 71346 (automatic)
--     F2  another class's talent spells: C_Spell name and icon (automatic)
--     F3  a talent's tooltip per rank (C_TooltipInfo.GetTraitEntry), for every
--         class: does rank 1's description differ from the last rank's?
--         (automatic; its text is saved to compare with Battle.net's)
--     F4  the owner's own equipped items, rebuilt from the fields Battle.net
--         gives (item, enchantment, bonus list) in the measured item-string
--         layout: same name, same tooltip? (automatic)
--     F5  the Classic talent textures: the 27 trees' backgrounds, branches,
--         arrows, rank border (a look and a screenshot)
--     F6  a rebuilt item's tooltip beside the equipped one's, and the
--         dressing room (Ctrl-click's preview) on the rebuilt link
--     F7  a 330 px panel beyond the guild window's side tabs, and beside
--         Parse Partout's own window: where it lands, whether it fits
--
-- What is saved: game text (talent and item tooltips) and the player's own
-- equipped items' fields, in PartoutProbeDB.fiche, to compare offline with the
-- same character's Battle.net answer. No other player's anything.

local ADDON, NS = ...
local Probe = ForeverProbe:Module("PartoutProbe", { api = 1, cmd = "partout" })
local show = Probe.Show
local function say(msg) Probe:Say("fiche: " .. msg) end

-- From Forever's Trait tables at 1.60.1.71346 (wago.tools; #134, step 0):
-- each class tree's display groups and their SkillLines, in display order,
-- its node count, and two talents with several ranks.
local TREES = {
    [1082] = { class = "SHAMAN", nodes = 50, groups = { 11326, 11363, 11362 }, skills = { 375, 373, 374 },
        samples = { { node = 104725, entry = 129385, spell = 16178, max = 5, name = "Purification" }, { node = 104727, entry = 129387, spell = 29206, max = 3, name = "Healing Way" } } },
    [1089] = { class = "DRUID", nodes = 52, groups = { 11328, 11347, 11340 }, skills = { 574, 134, 573 },
        samples = { { node = 104913, entry = 129573, spell = 17074, max = 5, name = "Improved Regrowth" }, { node = 104911, entry = 129571, spell = 1309631, max = 3, name = "Living Spirit" } } },
    [1091] = { class = "HUNTER", nodes = 50, groups = { 11372, 11371, 11370 }, skills = { 50, 163, 51 },
        samples = { { node = 104960, entry = 129621, spell = 19552, max = 5, name = "Deadly Aspects" }, { node = 104974, entry = 129635, spell = 19549, max = 3, name = "Improved Aspect of the Monkey" } } },
    [1100] = { class = "PALADIN", nodes = 51, groups = { 11486, 11541, 11559 }, skills = { 594, 267, 184 },
        samples = { { node = 105321, entry = 130015, spell = 5923, max = 5, name = "Holy Power" }, { node = 105333, entry = 130027, spell = 20237, max = 3, name = "Healing Light" } } },
    [1111] = { class = "ROGUE", nodes = 54, groups = { 11580, 11573, 11572 }, skills = { 253, 38, 39 },
        samples = { { node = 105713, entry = 130442, spell = 14113, max = 5, name = "Improved Poisons" }, { node = 105708, entry = 130437, spell = 14162, max = 3, name = "Coup de Grace" } } },
    [1112] = { class = "MAGE", nodes = 53, groups = { 11582, 11594, 11601 }, skills = { 237, 8, 6 },
        samples = { { node = 105763, entry = 130492, spell = 11180, max = 5, name = "Winter's Chill" }, { node = 105765, entry = 130494, spell = 11190, max = 3, name = "Improved Cone of Cold" } } },
    [1114] = { class = "PRIEST", nodes = 52, groups = { 11608, 11615, 11622 }, skills = { 613, 56, 78 },
        samples = { { node = 105818, entry = 130547, spell = 15259, max = 5, name = "Darkness" }, { node = 105821, entry = 130550, spell = 15257, max = 3, name = "Shadow Weaving" },
                    { node = 105850, entry = 130579, spell = 14524, max = 2, name = "Wand Specialization" } } },
    [1116] = { class = "WARLOCK", nodes = 52, groups = { 11629, 11636, 11637 }, skills = { 355, 354, 593 },
        samples = { { node = 105875, entry = 130605, spell = 426316, max = 5, name = "Shadow and Flame" }, { node = 105877, entry = 130607, spell = 412751, max = 3, name = "Fire and Brimstone" } } },
    [1117] = { class = "WARRIOR", nodes = 53, groups = { 11650, 11657, 11670 }, skills = { 26, 256, 257 },
        samples = { { node = 105931, entry = 130661, spell = 12317, max = 5, name = "Enrage" }, { node = 105928, entry = 130658, spell = 12319, max = 3, name = "Flurry" } } },
}
local ORDER = { 1117, 1100, 1091, 1111, 1114, 1082, 1112, 1116, 1089 }   -- class order

-- The Classic background of each tree, by SkillLine (the manifest's names:
-- Affliction is "WarlockCurses", Demonology "WarlockSummoning", Retribution
-- "PaladinCombat").
local BACKGROUNDS = {
    [26] = "WarriorArms", [256] = "WarriorFury", [257] = "WarriorProtection",
    [594] = "PaladinHoly", [267] = "PaladinProtection", [184] = "PaladinCombat",
    [50] = "HunterBeastMastery", [163] = "HunterMarksmanship", [51] = "HunterSurvival",
    [253] = "RogueAssassination", [38] = "RogueCombat", [39] = "RogueSubtlety",
    [613] = "PriestDiscipline", [56] = "PriestHoly", [78] = "PriestShadow",
    [375] = "ShamanElementalCombat", [373] = "ShamanEnhancement", [374] = "ShamanRestoration",
    [237] = "MageArcane", [8] = "MageFire", [6] = "MageFrost",
    [355] = "WarlockCurses", [354] = "WarlockSummoning", [593] = "WarlockDestruction",
    [574] = "DruidBalance", [134] = "DruidFeralCombat", [573] = "DruidRestoration",
}
local TF = "Interface\\TalentFrame\\"

-- The gear slots Battle.net lists and the sheet shows: the shirt (4) and the
-- tabard (19) are left out (the owner's spec).
local SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }

local F = { win = nil, tips = nil, dock = nil, pick = nil }

local function memo()
    PartoutProbeDB.fiche = type(PartoutProbeDB.fiche) == "table" and PartoutProbeDB.fiche or {}
    return PartoutProbeDB.fiche
end

local function secret(v)
    return type(issecretvalue) == "function" and issecretvalue(v)
end

--------------------------------------------------------------------------------
-- Pure helpers (NS._test.fiche)
--------------------------------------------------------------------------------

-- An item string's fields, empties kept: "item:1:2::4" -> { "1", "2", "", "4" }.
local function fields(link)
    if type(link) ~= "string" then return nil end
    local body = link:match("|H(item:[^|]+)|h") or link:match("^(item:[^|]+)$")
    if not body then return nil end
    local out = {}
    for f in (body:sub(6) .. ":"):gmatch("([^:]*):") do out[#out + 1] = f end
    return out
end

-- The fields Battle.net gives, read from a link in Forever's layout (AltStable
-- measured it, Scanner.lua: id, enchant, 4 gems, suffix, unique, linkLevel,
-- spec, modifiersMask, context, then the bonus count and the bonuses).
local function parseItem(link)
    local f = fields(link)
    if not f or not tonumber(f[1]) then return nil end
    local item = { id = tonumber(f[1]), enchant = tonumber(f[2]) or 0, bonus = {} }
    local n = tonumber(f[13]) or 0
    for i = 1, n do item.bonus[#item.bonus + 1] = tonumber(f[13 + i]) end
    return item
end

-- The item string the sheet will build from Battle.net's fields: nothing but
-- the id, the enchant and the bonuses; trailing empty fields trimmed.
local function rebuild(id, enchant, bonus)
    local f = { tostring(id), (enchant and enchant > 0) and tostring(enchant) or "" }
    for _ = 3, 12 do f[#f + 1] = "" end
    if bonus and #bonus > 0 then
        f[#f + 1] = tostring(#bonus)
        for _, b in ipairs(bonus) do f[#f + 1] = tostring(b) end
    end
    while #f > 1 and f[#f] == "" do f[#f] = nil end
    return "item:" .. table.concat(f, ":")
end

-- A TooltipData's lines as text ({ "left\tright", ... }).
local function lines(data)
    local out = {}
    if type(data) ~= "table" or type(data.lines) ~= "table" then return out end
    for _, l in ipairs(data.lines) do
        local left = l.leftText
        local right = l.rightText
        if secret(left) then left = "<secret>" end
        if secret(right) then right = "<secret>" end
        local s = type(left) == "string" and left or ""
        if type(right) == "string" and right ~= "" then s = s .. "\t" .. right end
        out[#out + 1] = s
    end
    return out
end

-- A talent's description: its longest line. The "Rank 1/5" line differs at
-- every rank, so it would prove nothing.
local function description(ls)
    local best = ""
    for _, s in ipairs(ls) do
        if #s > #best then best = s end
    end
    return best
end

-- A tooltip with a description: a line longer than its name's blank and
-- "Passive". The first run (#134) got only those two lines for 14 of 19
-- talents, the text not loaded yet; the loaded ones were Battle.net's words.
local function described(ls)
    return #description(ls) > 20
end

-- F1: the trees against the tables. `display(tree)` and `nodes(tree)` are
-- C_Traits' calls (or a test's fakes).
local function checkTrees(display, nodes)
    local pass, out, names = true, {}, {}
    for _, tree in ipairs(ORDER) do
        local want = TREES[tree]
        local ok, infos = pcall(display, tree)
        local got, skills, ns = {}, {}, {}
        if ok and type(infos) == "table" then
            table.sort(infos, function(a, b) return (a.orderIndex or 0) < (b.orderIndex or 0) end)
            for _, d in ipairs(infos) do
                got[#got + 1] = d.groupID
                skills[#skills + 1] = d.skillLineID
                ns[#ns + 1] = secret(d.displayName) and "<secret>" or tostring(d.displayName)
            end
        end
        local okN, list = pcall(nodes, tree)
        local count = (okN and type(list) == "table") and #list or -1
        local same = #got == 3 and count == want.nodes
        for i = 1, 3 do
            if got[i] ~= want.groups[i] or skills[i] ~= want.skills[i] then same = false end
        end
        pass = pass and same
        names[tree] = ns
        out[#out + 1] = string.format("%s tree %d: groups %s skills %s (%s), %d nodes (tables %d): %s",
            want.class, tree, table.concat(got, "/"), table.concat(skills, "/"), table.concat(ns, ", "),
            count, want.nodes, same and "as the tables" or "DIFFERENT")
    end
    return pass, out, names
end

-- F3: one sample's ranks. `get(entry, rank)` is C_TooltipInfo.GetTraitEntry.
local function checkRanks(get, s)
    local text, n = {}, {}
    for _, r in ipairs({ 1, s.max }) do
        local ok, data = pcall(get, s.entry, r)
        local ls = ok and lines(data) or {}
        text[r], n[r] = ls, #ls
    end
    local d1, dm = description(text[1]), description(text[s.max])
    local differs = d1 ~= "" and dm ~= "" and d1 ~= dm
    return differs, text, string.format("%s (entry %d, max %d): %d and %d lines; rank 1 and %d %s",
        s.name, s.entry, s.max, n[1], n[s.max], s.max,
        differs and "differ" or ((d1 == "" or dm == "") and "NO TEXT" or "THE SAME"))
end

-- F4: an equipped item against its rebuild. `info(link)` gives the name,
-- `tip(link)` the tooltip's lines. Returns same name?, same tooltip?, detail.
local function compareItem(link, info, tip)
    local it = parseItem(link)
    if not it then return false, false, "no item string" end
    local built = rebuild(it.id, it.enchant, it.bonus)
    local n1, n2 = info(link), info(built)
    local t1, t2 = tip(link), tip(built)
    local seen, only1, only2 = {}, {}, {}
    for _, s in ipairs(t2) do seen[s] = (seen[s] or 0) + 1 end
    for _, s in ipairs(t1) do
        if seen[s] and seen[s] > 0 then seen[s] = seen[s] - 1 else only1[#only1 + 1] = s end
    end
    for s, c in pairs(seen) do
        for _ = 1, c do only2[#only2 + 1] = s end
    end
    table.sort(only2)
    local sameName = n1 ~= nil and n1 == n2
    local sameTip = #t1 > 0 and #only1 == 0 and #only2 == 0
    return sameName, sameTip, string.format("%s: enchant %d, %d bonus; name %s; tooltip %d/%d lines%s%s",
        built, it.enchant, #it.bonus, sameName and "same" or "DIFFERENT", #t1, #t2,
        #only1 > 0 and ("; only equipped: " .. table.concat(only1, " | ")) or "",
        #only2 > 0 and ("; only rebuilt: " .. table.concat(only2, " | ")) or ""), it, built
end

--------------------------------------------------------------------------------
-- The client calls
--------------------------------------------------------------------------------

local function display(tree) return C_Traits.GetGroupDisplayInfoByTreeID(tree) end
local function treeNodes(tree) return C_Traits.GetTreeNodes(tree) end
local function traitEntry(entry, rank) return C_TooltipInfo.GetTraitEntry(entry, rank) end
local function itemName(link) return (C_Item.GetItemInfo(link)) end
local function itemTip(link)
    local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
    return ok and lines(data) or {}
end

local function allSamples()
    local out = {}
    for _, tree in ipairs(ORDER) do
        for _, s in ipairs(TREES[tree].samples) do out[#out + 1] = s end
    end
    return out
end

-- F1, and the spell loads F2 reads.
local function runTrees()
    for _, s in ipairs(allSamples()) do pcall(C_Spell.RequestLoadSpellData, s.spell) end
    local pass, out, names = checkTrees(display, treeNodes)
    for _, l in ipairs(out) do say("F1 " .. l) end
    memo().trees = names
    memo().locale = GetLocale()
    return pass, pass and "the 9 trees are the tables'" or "a tree differs (see the log)"
end

local function checkSpells()
    local missing = 0
    for _, s in ipairs(allSamples()) do
        local name = C_Spell.GetSpellName(s.spell)
        local icon = C_Spell.GetSpellTexture(s.spell)
        if not name or not icon then missing = missing + 1 end
        say(string.format("F2 spell %d (%s): name %s, icon %s", s.spell, s.name, show(name), show(icon)))
    end
    return missing == 0, string.format("%d of %d spells without a name or an icon", missing, #allSamples())
end

local function runRanks(key, tag)
    local differ, total, saved = 0, 0, {}
    for _, s in ipairs(allSamples()) do
        total = total + 1
        local ok, text, line = checkRanks(traitEntry, s)
        if ok then differ = differ + 1 end
        say((tag or "F3") .. " " .. line)
        saved[s.entry] = { name = s.name, max = s.max, [1] = text[1], [s.max] = text[s.max] }
    end
    memo()[key or "ranks"] = saved
    return differ == total, string.format("%d of %d talents: rank 1's description differs from the last rank's",
        differ, total)
end

local function runItems()
    local items, names, tips, n = {}, 0, 0, 0
    for _, slot in ipairs(SLOTS) do
        local link = GetInventoryItemLink("player", slot)
        if link then
            n = n + 1
            local sameName, sameTip, detail, it, built = compareItem(link, itemName, itemTip)
            if sameName then names = names + 1 end
            if sameTip then tips = tips + 1 end
            say(string.format("F4 slot %d %s", slot, detail))
            if it then
                items[#items + 1] = { slot = slot, id = it.id, enchant = it.enchant, bonus = it.bonus, built = built,
                                      sameName = sameName, sameTip = sameTip }
            end
        end
    end
    local m = memo()
    m.items = items
    m.who = UnitName("player")    -- the player's own character: to fetch its Battle.net answer offline
    m.whoClass = select(2, UnitClass("player"))
    local pass = n > 0 and names == n
    return pass, string.format("%d equipped: %d same name, %d same tooltip", n, names, tips)
end

--------------------------------------------------------------------------------
-- F5: the textures
--------------------------------------------------------------------------------

local function closeWindow()
    if F.win then F.win:Hide() end
end

local function texture(parent, path, w, h)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(w, h)
    local ok = t:SetTexture(path)
    return t, ok
end

local function textures()
    if F.win then F.win:Show(); return true end
    local CELL_W, CELL_H = 80, 112
    local w = CreateFrame("Frame", nil, UIParent)
    w:SetSize(9 * (CELL_W + 4) + 16, 3 * (CELL_H + 4) + 150)
    w:SetPoint("TOP", 0, -60)
    w:SetFrameStrata("DIALOG")
    local bg = w:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.06, 0.97)
    local title = w:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 8, -6)
    title:SetText("PartoutProbe: the Classic talent textures (#134)")
    local refused = {}
    for c, tree in ipairs(ORDER) do
        for r, skill in ipairs(TREES[tree].skills) do
            local base = TF .. BACKGROUNDS[skill]
            local x, y = 8 + (c - 1) * (CELL_W + 4), -24 - (r - 1) * (CELL_H + 4)
            -- Classic's layout: TopLeft 256x256, TopRight 64x256, BottomLeft
            -- 256x128, BottomRight 64x128, here at a quarter.
            local parts = { { "-TopLeft", 64, 64, 0, 0 }, { "-TopRight", 16, 64, 64, 0 },
                            { "-BottomLeft", 64, 32, 0, -64 }, { "-BottomRight", 16, 32, 64, -64 } }
            for _, p in ipairs(parts) do
                local t, ok = texture(w, base .. p[1], p[2], p[3])
                t:SetPoint("TOPLEFT", x + p[4], y + p[5])
                if not ok then refused[#refused + 1] = BACKGROUNDS[skill] .. p[1] end
            end
            local label = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            label:SetPoint("TOPLEFT", x, y - 98)
            label:SetWidth(CELL_W)
            label:SetText(BACKGROUNDS[skill])
        end
    end
    local y0 = -24 - 3 * (CELL_H + 4) - 4
    local branches, okB = texture(w, TF .. "UI-TalentBranches", 256, 128)
    branches:SetPoint("TOPLEFT", 8, y0)
    local arrows, okA = texture(w, TF .. "UI-TalentArrows", 64, 64)
    arrows:SetPoint("TOPLEFT", 272, y0)
    -- A talent button as Classic draws it: the icon, the rank border, the rank.
    local icon = w:CreateTexture(nil, "ARTWORK")
    icon:SetSize(37, 37)
    icon:SetPoint("TOPLEFT", 350, y0 - 10)
    icon:SetTexture(C_Spell.GetSpellTexture(14524) or 134400)
    local border, okR = texture(w, TF .. "TalentFrame-RankBorder", 32, 32)
    border:SetDrawLayer("OVERLAY")
    border:SetPoint("CENTER", icon, "BOTTOMRIGHT", 0, 0)
    local rank = w:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rank:SetPoint("CENTER", border, "CENTER", 0, 0)
    rank:SetText("2")
    local grey = w:CreateTexture(nil, "ARTWORK")
    grey:SetSize(37, 37)
    grey:SetPoint("LEFT", icon, "RIGHT", 20, 0)
    grey:SetTexture(C_Spell.GetSpellTexture(14524) or 134400)
    grey:SetDesaturated(true)
    say(string.format("F5 SetTexture refused %d of 108 background quarters%s; branches %s, arrows %s, rank border %s",
        #refused, #refused > 0 and (" (" .. table.concat(refused, ", ") .. ")") or "", show(okB), show(okA), show(okR)))
    F.win = w
    return true
end

--------------------------------------------------------------------------------
-- F6: a rebuilt item's tooltip and preview
--------------------------------------------------------------------------------

local function pickItem()
    local best
    for _, slot in ipairs(SLOTS) do
        local it = parseItem(GetInventoryItemLink("player", slot))
        if it then
            local score = (#it.bonus > 0 and 2 or 0) + (it.enchant > 0 and 1 or 0)
            if not best or score > best.score then best = { slot = slot, it = it, score = score } end
        end
    end
    return best
end

local function closeTips()
    if F.tips then F.tips[1]:Hide(); F.tips[2]:Hide() end
    if DressUpFrame and DressUpFrame:IsShown() and HideUIPanel then HideUIPanel(DressUpFrame) end
end

local function showItem()
    local p = pickItem()
    if not p then return false, "nothing equipped" end
    local built = rebuild(p.it.id, p.it.enchant, p.it.bonus)
    local _, link = C_Item.GetItemInfo(built)
    if not F.tips then
        F.tips = { CreateFrame("GameTooltip", "PartoutProbeFicheTipA", UIParent, "GameTooltipTemplate"),
                   CreateFrame("GameTooltip", "PartoutProbeFicheTipB", UIParent, "GameTooltipTemplate") }
    end
    local a, b = F.tips[1], F.tips[2]
    a:SetOwner(UIParent, "ANCHOR_NONE")
    a:ClearAllPoints()
    a:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 60, -160)
    a:SetHyperlink(built)
    a:Show()
    b:SetOwner(UIParent, "ANCHOR_NONE")
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", a, "TOPRIGHT", 12, 0)
    b:SetInventoryItem("player", p.slot)
    b:Show()
    local linkOk = type(link) == "string" and link:find("|Hitem:", 1, true) ~= nil and link:find("|h%[.-%]|h") ~= nil
    say(string.format("F6 slot %d, %s: the client's link %s", p.slot, built,
        linkOk and "is a whole item link" or ("is " .. show(link))))
    memo().link = { slot = p.slot, built = built, linkOk = linkOk }
    if link and DressUpItemLink then pcall(DressUpItemLink, link) end
    return true
end

--------------------------------------------------------------------------------
-- F7: a panel beyond the side tabs
--------------------------------------------------------------------------------

local function hideDock()
    if F.dock then F.dock:Hide() end
end

-- The outer edge of the side tabs hanging off a frame's right edge: the
-- rightmost right of its shown children whose left is at or past its right.
local function tabsEdge(frame)
    local right, edge, count = frame:GetRight(), nil, 0
    if not right then return nil, 0 end
    for _, child in ipairs({ frame:GetChildren() }) do
        local l, r = child:GetLeft(), child:GetRight()
        if child:IsShown() and l and r and l >= right - 4 then
            count = count + 1
            if not edge or r > edge then edge = r end
        end
    end
    return edge, count
end

local function placeDock(host, label)
    if not host or not host:IsShown() then return false, label .. " is not open" end
    if not F.dock then
        local d = CreateFrame("Frame", nil, UIParent)
        local bg = d:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.35, 0.35, 0.38, 0.85)
        local t = d:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        t:SetPoint("TOP", 0, -10)
        d.text = t
        F.dock = d
    end
    local d = F.dock
    local edge, count = tabsEdge(host)
    local gap = edge and (edge - host:GetRight()) or 0
    d:SetParent(host)
    d:SetFrameStrata(host:GetFrameStrata())
    d:ClearAllPoints()
    d:SetPoint("TOPLEFT", host, "TOPRIGHT", gap + 2, 0)
    d:SetPoint("BOTTOMLEFT", host, "BOTTOMRIGHT", gap + 2, 0)
    d:SetWidth(330)
    d.text:SetText("PartoutProbe: 330 px")
    d:Show()
    -- In screen pixels: the host and UIParent may not share a scale.
    local hs, us = host:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local screen = (UIParent:GetRight() or 0) * us
    local right = ((host:GetRight() or 0) + gap + 2 + 330) * hs
    local fits = right <= screen
    say(string.format("F7 %s: %d side tabs, their edge %.0f px past the frame; the panel's right %.0f of %.0f screen px: %s",
        label, count, gap, right, screen, fits and "fits" or "DOESN'T FIT on the right"))
    local m = memo()
    m.dock = m.dock or {}
    m.dock[label] = { tabs = count, gap = gap, fits = fits, scale = host:GetEffectiveScale() }
    return true
end

local function leaveAll(outcome)
    if outcome == "stopped" then closeWindow(); closeTips(); hideDock() end
end

Probe:Steps("fiche", {
    title = "The Armory sheet: talent trees, tooltips, item links, textures, docking (#134)",
    rev = 1,
    { text = "Out of combat. Reading every class's talent tree from the client (automatic).",
      auto = true,
      run = function() return true end,
      check = runTrees },
    { text = "Reading another class's talent spells (automatic).",
      auto = true,
      run = function() return true end,
      check = checkSpells },
    { text = "Reading talent tooltips, rank by rank (automatic).",
      auto = true,
      run = function() return true end,
      check = function() return runRanks("ranks", "F3") end },
    { text = "Rebuilding your equipped items from Battle.net's fields (automatic).",
      auto = true,
      run = function() return true end,
      check = runItems },
    { text = "A window shows the 27 Classic talent backgrounds, then the branches, the arrows and a talent button (in colour, then grey).\nDoes every picture show (no black or green square, no blank cell)?",
      when = textures,
      ask = true,
      screenshot = "textures",
      leave = function() closeWindow() end },
    { text = "Two tooltips: on the left, an item rebuilt from Battle.net's fields; on the right, the same item equipped. The dressing room shows the rebuilt one.\nSame name (suffix included), same enchantment line, same stats?",
      when = showItem,
      ask = true,
      screenshot = "item",
      leave = function() closeTips() end },
    { text = "Open the guild window (J) on Parse Partout's tab, the guild directory. Then press Next.",
      leave = leaveAll },
    { text = "A grey 330 px panel stands beside the guild window. Is it right of every side tab, as tall as the window, every side tab still visible and clickable?",
      when = function() return placeDock(CommunitiesFrame, "guild window") end,
      ask = true,
      screenshot = "dock guild",
      leave = function() hideDock() end },
    { text = "Close the guild window, then type /pp to open Parse Partout's own window. Then press Next.",
      leave = leaveAll },
    { text = "The grey panel stands beside Parse Partout's window. Is it right of the window, as tall as it?",
      when = function() return placeDock(ParsePartoutWindow, "Parse Partout window") end,
      ask = true,
      screenshot = "dock window",
      leave = function() hideDock() end },
    { text = "Type /reload to save the results.", reload = true },
})

-- fiche2: F3 again, once the text has loaded. Every sample's spell is asked
-- for, then the step waits until each one's rank 1 and last rank have a
-- description (30 s at most), and compares them.
local function pendingText()
    local waiting = 0
    for _, s in ipairs(allSamples()) do
        for _, r in ipairs({ 1, s.max }) do
            local ok, data = pcall(traitEntry, s.entry, r)
            if not (ok and described(lines(data))) then waiting = waiting + 1 end
        end
    end
    return waiting
end

Probe:Steps("fiche2", {
    title = "The Armory sheet: talent tooltips once their text has loaded (#134)",
    rev = 1,
    { text = "Asking the client for every sample talent's text (automatic).",
      auto = true,
      run = function()
          for _, s in ipairs(allSamples()) do pcall(C_Spell.RequestLoadSpellData, s.spell) end
          return true
      end },
    { text = "Waiting for the talents' text (30 s at most), then comparing rank 1 with the last rank.",
      wait = function()
          local waiting = pendingText()
          return waiting == 0, string.format("%d tooltips without their text", waiting)
      end,
      timeout = 30,
      check = function() return runRanks("ranks2", "F3b") end },
    { text = "Type /reload to save the results.", reload = true },
})

NS._test = NS._test or {}
NS._test.fiche = { described = described, pendingText = pendingText, TREES = TREES, ORDER = ORDER, BACKGROUNDS = BACKGROUNDS, SLOTS = SLOTS,
                   fields = fields, parseItem = parseItem, rebuild = rebuild, lines = lines,
                   description = description, checkTrees = checkTrees, checkRanks = checkRanks,
                   compareItem = compareItem, tabsEdge = tabsEdge }
