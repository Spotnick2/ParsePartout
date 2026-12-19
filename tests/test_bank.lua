-- Bank.lua (#189, docs/CORE-BANK.md, PR B): the banks' pure core. Loaded
-- pure: every global forbidden, so a stray client call fails here. Every
-- name is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PP = loadPure("Wire.lua", "Directory.lua", "Bank.lua")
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
-- Forever's real item strings (V1): the suffix is a bonus ID after field 13.
local LINK = "|cff1eff00|Hitem:%d::::::::30:1482:::%s|h[Invented]|h|r"
local function link(id, bonus) return LINK:format(id, bonus and ("1:" .. bonus .. ":1:28:2") or "") end
eq(Bank.ItemKey(link(2589)), "2589", "ItemKey: the item's ID")
eq(Bank.ItemKey(link(14094, 12745)), "14094:12745", "  with its random suffix, a bonus ID (V1)")
eq(Bank.ItemKey(link(14094, 12746)), "14094:12746", "  another suffix of the same item: its own key")
eq(Bank.ItemKey("|cff1eff00|Hitem:14094::::::::10:1482:::1:12745|h[x]|h|r"), "14094:12745", "  the measured link")
eq(Bank.ItemKey("item:14094:0:0:0:0:0:999:0"), "14094", "  a 7th field is never a suffix")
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

--------------------------------------------------------------------------------
-- PR C: the snapshot on the wire (section 6)
--------------------------------------------------------------------------------

eq(Bank.B36(0), "0", "B36: zero")
eq(Bank.B36(35), "z", "  35: z")
eq(Bank.B36(36), "10", "  36: 10")
for _, v in ipairs({ 1, 1203, -1203, 123456, 2147483647, -2147483648 }) do
    eq(Bank.UnB36(Bank.B36(v)), v, "  round trip " .. v)
end
eq(Bank.UnB36("A"), nil, "UnB36: a capital refused")
eq(Bank.UnB36(""), nil, "  empty refused")
eq(Bank.UnB36("12345678901"), nil, "  past 10 digits refused")

local BY = "Player-1-0000ABCD"
local snap = { v = 1, bank = "guild", src = "Parse Partout", at = T, by = BY, rank = 3, money = 123456,
               items = { ["2589"] = 27, ["6266:1203"] = 1, ["4306"] = 5 } }
local payload = Bank.Payload(snap)
check(payload:find("^sParse%%20Partout m" .. Bank.B36(123456) .. " ") ~= nil, "Payload: its guild, then its gold")
check(payload:find(" " .. Bank.B36(2589) .. "%*" .. Bank.B36(27)) ~= nil, "  a stack: id*count")
check(payload:find(" " .. Bank.B36(6266) .. "%." .. Bank.B36(1203) .. "[ $]") ~= nil or
      payload:find(" " .. Bank.B36(6266) .. "%." .. Bank.B36(1203) .. "$") ~= nil, "  a suffix: id.suffix, a count of 1 left out")
local back = Bank.ParsePayload(payload)
eq(back and back.src, "Parse Partout", "ParsePayload: its guild")
eq(back and back.money, 123456, "  its gold")
eq(back and back.items["2589"], 27, "  a stack")
eq(back and back.items["6266:1203"], 1, "  a suffixed item")
eq(back and back.items["4306"], 5, "  another")
local same = { bank = "guild", src = "Parse Partout", money = 123456, items = {} }
for _, k in ipairs({ "4306", "6266:1203", "2589" }) do same.items[k] = snap.items[k] end
eq(Bank.Payload(same), payload, "canonical: the same contents give the same text")
local noGold = Bank.ParsePayload(Bank.Payload({ src = "Parse Partout", items = {} }))
eq(noGold and noGold.money, nil, "gold unknown: m-, read back as nil")
eq(Bank.Payload({ src = "Parse Partout", items = { ["x"] = 1 } }), nil, "an item key it can't carry: no payload")
eq(Bank.Payload({ src = "Parse Partout", items = { ["2589"] = 0 } }), nil, "  nor a count of 0")
local function refused(text, why) eq(Bank.ParsePayload(text), nil, "ParsePayload refuses " .. why) end
refused("sParse%20Partout m0 2 1", "an unsorted list")
refused("sParse%20Partout m0 1 1", "a repeated item")
refused("sParse%20Partout m0 1*1", "a count of 1 written out")
refused("sParse%20Partout m0 0", "item 0")
refused("sParse%20Partout m0 1.0", "a suffix of 0")
refused("sParse%20Partout 1", "no gold")
refused("sParse%20%20Partout m0", "a guild name not clean")
refused("Parse m0", "no guild")
refused("sParse%20Partout m0 1*" .. Bank.B36(Bank.MAX_COUNT + 1), "a count out of range")

-- The worst case (F9): 784 different suffixed items, every slot of 8 tabs.
local worst = { bank = "guild", src = "Parse Partout", at = T, by = BY, rank = 0, money = 2147483647, items = {} }
for i = 1, Bank.MAX_KEYS do worst.items[(250000 + i) .. ":" .. -(9000 + i)] = 1 end
local wid = Bank.Identity(worst)
check(wid ~= nil, "a worst-case bank: an identity")
local chunks = wid and Bank.Chunks(wid.hash, wid.payload)
check(chunks ~= nil and #chunks <= Bank.MAX_LINES, "  sent whole within " .. Bank.MAX_LINES .. " lines (" .. (chunks and #chunks or "none") .. ")")
local okLines = chunks ~= nil
for i, c in ipairs(chunks or {}) do
    okLines = okLines and PP.Wire.Encode("BD", wid.hash, i .. "/" .. #chunks, c) ~= nil
end
check(okLines, "  every line fits")
eq(chunks and table.concat(chunks, " "), wid and wid.payload, "  the chunks are the payload, cut on whole tokens")
local big = { bank = "guild", src = "Parse Partout", at = T, by = BY, rank = 0, items = {} }
for i = 1, Bank.MAX_KEYS + 1 do big.items[tostring(250000 + i)] = 1 end
eq(Bank.Identity(big), nil, "785 keys: no identity, never announced")
local heavy = { bank = "guild", src = "Parse Partout", at = T, by = BY, rank = 0, items = {} }
for i = 1, Bank.MAX_KEYS do heavy.items[(250000 + i) .. ":" .. -(9000 + i)] = 9000000 end
local hid = Bank.Identity(heavy)
eq(hid and Bank.Chunks(hid.hash, hid.payload), nil, "a payload past " .. Bank.MAX_LINES .. " lines: no chunks, never sent")

-- The identity.
local id = Bank.Identity(snap)
eq(id and id.text, "g3." .. Bank.B36(T) .. ".1-0000ABCD." .. id.hash, "Identity: g<rank>.<at>.<by>.<hash>")
eq(id and id.key, "guild#3", "  its store key")
local e = Bank.ParseEntry(id.text, T)
eq(e and e.key, "guild#3", "ParseEntry: the key")
eq(e and e.rank, 3, "  the rank")
eq(e and e.at, T, "  the stamp")
eq(e and e.by, BY, "  the recorder's full GUID")
eq(e and e.hash, id.hash, "  the hash")
local core = { v = 1, bank = "core:orange", src = "Banque Agrume", at = T, by = BY, rank = 4, money = 5,
               items = { ["2589"] = 1 } }
local cid = Bank.Identity(core)
eq(cid and cid.tag, Bank.SourceTag("Banque Agrume"), "a core's identity carries its guild's tag")
eq(Bank.SourceTag("banque agrume"), Bank.SourceTag("Banque Agrume"), "  the tag ignores case")
check(cid and cid.text:find("^orange%.") ~= nil, "  begins with its team")
local ce = Bank.ParseEntry(cid.text, T)
eq(ce and ce.key, "core:orange", "  parsed: the core's key")
eq(ce and ce.tag, cid.tag, "  its tag")
local other = { v = 1, bank = "core:orange", src = "Banque Lagune", at = T, by = BY, rank = 4, money = 5,
                items = { ["2589"] = 1 } }
check(Bank.Identity(other).hash ~= cid.hash, "the hash covers the guild (F2)")
local rank2 = { v = 1, bank = "guild", src = "Parse Partout", at = T, by = BY, rank = 2, money = 123456, items = snap.items }
check(Bank.Identity(rank2).hash ~= id.hash, "  and the rank")
snap.money = 1
check(Bank.Identity(snap).hash ~= id.hash, "gold changed in place: a new identity")
snap.money = 123456
eq(Bank.ParseEntry("g3." .. Bank.B36(T) .. ".1-0000ABCD.abc.tag", T), nil, "ParseEntry: the guild's with a tag refused")
eq(Bank.ParseEntry("orange." .. Bank.B36(T) .. ".1-0000ABCD.abc", T), nil, "  a core's without one refused")
eq(Bank.ParseEntry("rouge." .. Bank.B36(T) .. ".1-0000ABCD.abc.tag", T), nil, "  a retired team refused")
eq(Bank.ParseEntry("g3." .. Bank.B36(T + 301) .. ".1-0000ABCD.abc", T), nil, "  a stamp more than 5 min ahead refused")
eq(Bank.ParseEntry("g3." .. Bank.B36(T) .. ".Bob.abc", T), nil, "  a recorder that isn't a GUID refused")

-- Newest wins (F7).
local function E(at, by, hash) return { at = at, by = by, hash = hash } end
check(Bank.Newer(E(T + 1, "Player-1-2", "a"), E(T, "Player-1-1", "a")), "Newer: the later stamp")
check(Bank.Newer(E(T, "Player-1-1", "z"), E(T, "Player-1-2", "a")), "  equal stamps: the lower recorder")
check(Bank.Newer(E(T, "Player-1-1", "a"), E(T, "Player-1-1", "b")), "  then the lower hash")
check(not Bank.Newer(E(T, "Player-1-1", "a"), E(T, "Player-1-1", "a")), "  never over itself")
check(Bank.Newer(E(T, "Player-1-1", "a"), nil), "  anything over nothing")
check(not Bank.Newer(nil, E(T, "Player-1-1", "a")), "  nothing over anything")

-- Who may see a bank (section 3).
local guess = row("Luc Cerisier", 4, "Lina")
local mRows = { notesLead, linked, raider, officer, hOff, hLead, hRaid, hOff2, guess }
local m2 = D.Build(mRows, links({ H(hOff, hOff, hLead, hRaid, hOff2) }))
check(Bank.MaySee(m2, notesLead.guid, "core:orange"), "MaySee: Orange's lead sees Orange's bank")
check(Bank.MaySee(m2, raider.guid, "core:orange"), "  its raider too")
check(Bank.MaySee(m2, linked.guid, "core:orange"), "  the lead's alt, by its explicit note")
check(not Bank.MaySee(m2, officer.guid, "core:orange"), "  an officer outside the core doesn't")
check(not Bank.MaySee(m2, hLead.guid, "core:orange"), "  nor Bleu's lead")
check(Bank.MaySee(m2, hLead.guid, "core:bleu"), "a household: Bleu's lead sees Bleu's")
check(Bank.MaySee(m2, hRaid.guid, "core:mauve"), "  its Mauve raider sees Mauve's")
check(Bank.MaySee(m2, hOff.guid, "core:bleu"), "  and its other characters, the same person")
eq(m2.charOf[guess.guid].linkGuess, true, "(a loose note: a guessed link)")
check(not Bank.MaySee(m2, guess.guid, "core:orange"), "  a guessed link never makes anyone eligible (F6)")
check(Bank.MaySee(m2, raider.guid, "guild#4"), "the guild's bank of rank 4: a rank-4 character")
check(not Bank.MaySee(m2, raider.guid, "guild#3"), "  not rank 3's")
check(not Bank.MaySee(m2, notesLead.guid, "guild#4"), "  nor a rank-3 character rank 4's (the same rank only)")
check(not Bank.MaySee(m2, "Player-1-0000DEAD", "guild#4"), "  an unknown GUID: never")
check(not Bank.MaySee(nil, raider.guid, "guild#4"), "  no model: never")
check(not Bank.MaySee(m2, raider.guid, "core:rouge"), "  a retired team: never")

done("test_bank")
