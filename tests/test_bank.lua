-- Bank.lua (#189, docs/CORE-BANK.md, PR B): the banks' pure core. Loaded
-- pure: every global forbidden, so a stray client call fails here. Every
-- name is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PP = loadPure("Directory.lua", "Bank.lua")
local D, Bank = PP.Directory, PP.Bank

local RANKS = { [0] = "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member" }
local n = 0
local function row(name, rankIndex, note)
    n = n + 1
    return { name = name, guid = "Player-1-" .. string.format("%08X", n), rank = RANKS[rankIndex],
             rankIndex = rankIndex, level = 60, class = "Guerrier", classToken = "WARRIOR", zone = "Orgrimmar",
             note = note or "", online = true }
end
local function links(list) return { list = list, isolated = {} } end
local function H(main, ...)
    local m = {}
    for _, c in ipairs({ ... }) do m[#m + 1] = c.guid end
    table.sort(m)
    return { main = main.guid, members = m }
end

-- The defaults: each core's own name.
for _, t in ipairs(D.TEAMS) do
    check(type(Bank.DEFAULT_GUILD[t.key]) == "string", "a default bank guild for " .. t.key)
end
eq(Bank.DEFAULT_GUILD.orange, "Parse Orange", "Orange's: Parse Orange (the owner)")
eq(Bank.TeamOf("core:orange"), "orange", "TeamOf: a core bank's team")
eq(Bank.TeamOf("core:rouge"), nil, "  a retired team: none")
eq(Bank.TeamOf("guild"), nil, "  the guild's bank: none")

-- Names on the wire.
eq(Bank.EncodeName("Parse Orange"), "Parse%20Orange", "a space is encoded")
eq(Bank.EncodeName("A@B%C"), "A%40B%25C", "  and @ and %")
eq(Bank.DecodeName(Bank.EncodeName("Coffre de l'Érable")), "Coffre de l'Érable", "  round trip, accents kept")
eq(Bank.DecodeName("Bad%2"), nil, "a % without two hex digits: refused")
eq(Bank.DecodeName("Bad%zz"), nil, "  nor a non-hex one")
eq(Bank.CleanName("  Banque   Agrume "), "Banque Agrume", "CleanName trims and collapses")
eq(Bank.CleanName(string.rep("a", 24)), string.rep("a", 24), "  24 characters pass")
eq(select(2, Bank.CleanName(string.rep("a", 25))), "long", "  25 don't")
eq(Bank.CleanName(string.rep("é", 24)), string.rep("é", 24), "  counted as characters, not bytes")
eq(select(2, Bank.CleanName("   ")), "empty", "  blank: empty")
eq(select(2, Bank.CleanName("a\1b")), "invalid", "  a control character: refused")
eq(Bank.CleanName("a\tb"), "a b", "  a tab is a space")

-- The BG record.
local T = 1797000000
local tok = Bank.ChoiceTokens("orange", "Banque Agrume", T)
eq(table.concat(tok, " "), "orange Banque%20Agrume@" .. T, "a choice's tokens")
local ch = Bank.ParseChoice(tok, T)
eq(ch and ch.team, "orange", "  parsed: its team")
eq(ch and ch.name, "Banque Agrume", "  its name")
eq(ch and ch.at, T, "  its stamp")
local clear = Bank.ParseChoice(Bank.ChoiceTokens("bleu", false, T), T)
eq(clear and clear.name, false, "an explicit clear: name false")
eq(Bank.ParseChoice({ "rouge", "X@1" }, T), nil, "a retired team: refused")
eq(Bank.ParseChoice({ "orange", "X@" .. (T + 301) }, T), nil, "a stamp more than 5 min ahead: refused")
check(Bank.ParseChoice({ "orange", "X@" .. (T + 300) }, T) ~= nil, "  5 min ahead: accepted")
eq(Bank.ParseChoice({ "orange", "X" }, T), nil, "no stamp: refused")
eq(Bank.ParseChoice({ "orange", "X@1", "extra" }, T), nil, "a third token: refused")
eq(Bank.ParseChoice({ "orange", string.rep("a", 25) .. "@1" }, T), nil, "a name past 24: refused")
eq(Bank.ParseChoice({ "orange", "Bad%2@1" }, T), nil, "a malformed name: refused")

-- Who may name it (F14).
local notesLead = row("Lina Cerise", 3, "Parse Orange")
local linked = row("Lino Cerise", 5, "Main: Lina Cerise")
local leaderAlt = row("Lise Cerise", 2, "Main: Lina Cerise")
local officer = row("Odon Pivoine", 2, "")
local raider = row("Rita Prune", 4, "Parse Orange")
local hOff = row("Hugo Tilleul", 2, "")
local hLead = row("Hector Tilleul", 3, "Parse Bleu")
local hRaid = row("Hana Tilleul", 4, "Parse Mauve")
local hOff2 = row("Hubert Tilleul", 2, "Parse Mauve")
local rows = { notesLead, linked, leaderAlt, officer, raider, hOff, hLead, hRaid, hOff2 }
local model = D.Build(rows, links({ H(hOff, hOff, hLead, hRaid, hOff2) }))
eq(Bank.AuthorOf(model, notesLead.guid), "orange", "a notes-only lead names its team's bank")
eq(Bank.AuthorOf(model, linked.guid), nil, "  a Member linked to it by note doesn't (F14)")
eq(model.personOf[linked.guid].leads, "orange", "  (though it shares the person's p.leads)")
eq(Bank.AuthorOf(model, leaderAlt.guid), nil, "  nor a leader-ranked alt of it by note: not the main")
eq(Bank.AuthorOf(model, officer.guid), nil, "an officer with no team: none")
eq(Bank.AuthorOf(model, raider.guid), nil, "a raider: none")
eq(Bank.AuthorOf(model, hLead.guid), "bleu", "a household: its Core Lead character, its own note's team")
eq(Bank.AuthorOf(model, hOff.guid), nil, "  its officer with no team: none, even as the display main")
eq(Bank.AuthorOf(model, hRaid.guid), nil, "  its raider: none")
eq(Bank.AuthorOf(model, hOff2.guid), "mauve", "  an officer character whose own note names Mauve: Mauve")
eq(Bank.AuthorOf(model, "Player-1-0000DEAD"), nil, "an unknown GUID: none")
eq(Bank.AuthorOf(nil, notesLead.guid), nil, "no model: none")

-- Resolution (F5): the default with no record.
local teams, sources = Bank.Resolve(model, {})
eq(teams.orange.name, "Parse Orange", "no record: the default")
eq(teams.orange.by, nil, "  by no one")
eq(sources[Bank.NameKey("Parse Orange")] and sources[Bank.NameKey("Parse Orange")].team, "orange", "  the bank alt's table names it")
eq(sources[Bank.NameKey("Parse Orange")].at, 0, "  at 0")
eq(sources["parse orange"] and sources["parse orange"].name, "Parse Orange", "  keyed by its folded name, its spelling kept")
-- NameKey: the client's spelling and a lead's in another case are one guild
-- (Codex on #192); the French capitals folded, × left alone.
eq(Bank.NameKey("Coffre AZUR"), Bank.NameKey("coffre azur"), "NameKey: case folded")
eq(Bank.NameKey("ÉLAN ÀÉÎ"), "élan àéî", "  the French capitals too")
eq(Bank.NameKey("A×B"), "a×b", "  × untouched")
local count = 0
for _ in pairs(sources) do count = count + 1 end
eq(count, #D.TEAMS, "  one source per team")

-- A lead's choice wins over the default; a clear leaves none.
teams, sources = Bank.Resolve(model, { [notesLead.guid] = { team = "orange", name = "Banque Agrume", at = T } })
eq(teams.orange.name, "Banque Agrume", "a lead's choice")
eq(teams.orange.by, notesLead.guid, "  by the lead")
eq(sources[Bank.NameKey("Banque Agrume")] and sources[Bank.NameKey("Banque Agrume")].team, "orange", "  in the bank alt's table")
eq(sources[Bank.NameKey("Parse Orange")], nil, "  the default no longer")
teams, sources = Bank.Resolve(model, { [notesLead.guid] = { team = "orange", name = false, at = T } })
eq(teams.orange.name, false, "a clear: none")
eq(sources[Bank.NameKey("Parse Orange")], nil, "  no source for Orange")

-- Not an author: counts for nothing.
teams = Bank.Resolve(model, { [linked.guid] = { team = "orange", name = "Banque Volée", at = T } })
eq(teams.orange.name, "Parse Orange", "a linked Member's record counts for nothing")
teams = Bank.Resolve(model, { [hLead.guid] = { team = "orange", name = "Banque Volée", at = T } })
eq(teams.orange.name, "Parse Orange", "a lead's record for another team's bank: nothing")
eq(teams.bleu.name, "Parse Bleu", "  nor for its own")

-- The newest wins; equal stamps, the lower GUID.
local lead2 = row("Lucie Cerise", 3, "Parse Orange")
local model2 = D.Build({ notesLead, lead2 })
teams = Bank.Resolve(model2, { [notesLead.guid] = { team = "orange", name = "Ancienne", at = T },
                               [lead2.guid] = { team = "orange", name = "Nouvelle", at = T + 5 } })
eq(teams.orange.name, "Nouvelle", "two leads: the newest stamp wins")
teams = Bank.Resolve(model2, { [notesLead.guid] = { team = "orange", name = "Ancienne", at = T },
                               [lead2.guid] = { team = "orange", name = "Nouvelle", at = T } })
local lower = notesLead.guid < lead2.guid and "Ancienne" or "Nouvelle"
eq(teams.orange.name, lower, "  equal stamps: the lower GUID's")

-- A former lead counts for nothing.
local demoted = row("Lina Cerise", 4, "Parse Orange")
demoted.guid = notesLead.guid
teams = Bank.Resolve(D.Build({ demoted }), { [notesLead.guid] = { team = "orange", name = "Banque Agrume", at = T } })
eq(teams.orange.name, "Parse Orange", "a former lead's record: nothing, the default")

-- Refused (F2): Parse Partout, and a guild two teams name.
teams, sources = Bank.Resolve(model, { [notesLead.guid] = { team = "orange", name = "parse partout", at = T } })
eq(teams.orange.refused, "home", "Parse Partout, in any case: refused")
eq(sources[Bank.NameKey("parse partout")], nil, "  never a source")
teams, sources = Bank.Resolve(model, { [notesLead.guid] = { team = "orange", name = "Parse Bleu", at = T } })
eq(teams.orange.refused, "twice", "two teams name one guild: Orange refused")
eq(teams.bleu.refused, "twice", "  and Bleu (its default) too")
eq(sources[Bank.NameKey("Parse Bleu")], nil, "  neither a source")
check(sources[Bank.NameKey("Parse Mauve")] ~= nil, "  the other teams unaffected")
teams = Bank.Resolve(model, { [notesLead.guid] = { team = "orange", name = "parse bleu", at = T } })
eq(teams.orange.refused, "twice", "  compared without case")

-- Snapshots.
local LINK = "|cff1eff00|Hitem:%d:0:0:0:0:0:%d:0:30:0:0:0:0|h[Invented]|h|r"
eq(Bank.ItemKey(LINK:format(2589, 0)), "2589", "ItemKey: the item's ID")
eq(Bank.ItemKey(LINK:format(6266, 1203)), "6266:1203", "  with its random suffix")
eq(Bank.ItemKey("item:2589"), "2589", "  an item string")
eq(Bank.ItemKey("|Hspell:133|h[x]|h"), nil, "  not an item: nil")
eq(Bank.ItemKey(nil), nil, "  nil: nil")
eq(Bank.StoreKey({ bank = "guild", rank = 3 }), "guild#3", "the guild's bank: one per rank")
eq(Bank.StoreKey({ bank = "core:orange", rank = 2 }), "core:orange", "a core's: one")
local full = { at = T, items = { ["2589"] = 27 } }
local empty = { at = T + 10, items = {} }
check(Bank.Replaces(nil, empty), "Replaces: anything over nothing")
check(not Bank.Replaces(full, empty), "  never an empty read over one with items")
check(Bank.Replaces({ at = T, items = {} }, empty), "  an empty one over an empty one")
check(Bank.Replaces(full, { at = T + 1, items = { ["2589"] = 1 } }), "  a newer one")
check(not Bank.Replaces(full, { at = T - 1, items = { ["2589"] = 1 } }), "  never an older one")
local keys, total = Bank.Count({ items = { ["2589"] = 27, ["6266:1203"] = 1 } })
eq(keys, 2, "Count: distinct items")
eq(total, 28, "  and their total")

done("test_bank")
