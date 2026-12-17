-- Alts.lua and AltsLive.lua (#5, docs/ALTS.md sections 1 to 3): this
-- account's household, its claim, and the guild's households resolved from
-- everyone's claims; then the same on the stub client, its Battle.net and
-- AltStable evidence, the AL record on the shared transport and the switch.
-- Every name, GUID and BattleTag is invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local P = loadPure("Directory.lua", "Alts.lua")
local Alts = P.Alts

local T = 1797000000
local A, B, C, D, E = "Player-1-0000AA01", "Player-1-0000BB02", "Player-1-0000CC03", "Player-1-0000DD04",
                      "Player-1-0000EE05"
local function cp(g) return Alts.Compact(g) end
local function everyone() return true end

--------------------------------------------------------------------------------
-- GUIDs
--------------------------------------------------------------------------------

eq(cp(A), "1-0000AA01", "a GUID's compact form")
eq(Alts.Full("1-0000AA01"), A, "  and back")
eq(Alts.Compact("Creature-0-1-2"), nil, "only a player's GUID")
eq(Alts.Full("1-0000AA01 x"), nil, "a compact GUID is digits, a dash, hex")

--------------------------------------------------------------------------------
-- Mine: sources, exclusion, revocation
--------------------------------------------------------------------------------

local m = Alts.Normalize(nil)
eq(m.v, 1, "a new altsMine: schema 1")
eq(m.main.guid, "-", "  its main automatic")
local newer, isNewer = Alts.Normalize({ v = 2, chars = "kept" })
check(isNewer and newer.chars == "kept", "a newer schema's altsMine is left alone")
local odd = Alts.Normalize({ v = 1, chars = {}, extra = { 1 } })
eq(odd.extra[1], 1, "unknown fields are kept")

check(Alts.Prove(m, A, "account", "Aube Ferrand", T), "the logged-in character: account")
check(Alts.Prove(m, B, "via", "Bastien Lory", T, A), "an import: via")
check(not Alts.Prove(m, B, "via", nil, T, C), "  a second import of it changes nothing")
eq(m.chars[B].from, A, "  it keeps its first source")
check(Alts.Prove(m, B, "bnet", nil, T), "Battle.net proves the import: bnet")
eq(m.chars[B].from, nil, "  no longer depends on its source")
check(not Alts.Prove(m, B, "altown", nil, T), "a weaker proof never replaces a stronger one")
eq(m.chars[B].src, "bnet", "  still bnet")
check(not Alts.Prove(m, A, "bnet", nil, T), "nor does Battle.net replace account")

-- Imports go with their source.
check(Alts.Prove(m, C, "altown", "Céline Varo", T), "AltStable own-account: altown")
check(Alts.Prove(m, D, "via", "Denis Morel", T, C), "an import from it")
check(Alts.Revoke(m, C, T + 1), "Battle.net contradicts the altown character: revoked")
eq(m.chars[C], nil, "  gone")
eq(m.chars[D], nil, "  its import gone with it")
eq(m.revoked[C], T + 1, "  remembered as revoked")
check(not Alts.Prove(m, C, "altown", nil, T + 2), "AltStable's sticky word can't bring it back")
check(not Alts.Prove(m, C, "via", nil, T + 2, A), "nor an import")
check(Alts.Prove(m, C, "bnet", nil, T + 3), "a new positive Battle.net match does")
eq(m.revoked[C], nil, "  no longer revoked")
check(not Alts.Revoke(m, A, T), "a character of this account is never revoked")

-- Exclusion wins (F2).
check(Alts.Prove(m, D, "via", nil, T, C), "an import from C again")
check(Alts.SetMain(m, C, T + 10), "C chosen as main")
check(Alts.Exclude(m, C, T + 11), "C excluded")
eq(m.main.guid, "-", "  excluding the main sets it back to automatic")
check(m.main.at > T + 10, "  with a newer stamp")
eq(m.chars[D], nil, "  its imports gone")
check(not Alts.Prove(m, C, "bnet", nil, T + 12), "an excluded character is never rediscovered, even by Battle.net")
check(not Alts.Counts(m, C), "  and doesn't count")
check(not Alts.SetMain(m, C, T + 12), "  nor can it be the main")
check(Alts.Exclude(m, E, T + 13), "a character never seen, excluded")
check(not Alts.Prove(m, E, "account", nil, T + 14), "  never discovered afterwards, by any source")
eq(m.chars[E], nil, "  not here")
check(Alts.Include(m, C), "the undo")
check(Alts.Counts(m, C), "  it counts again")

-- Seen and pruned.
local pm = Alts.Normalize(nil)
Alts.Prove(pm, A, "account", nil, T)
Alts.Prove(pm, B, "bnet", nil, T)
Alts.Seen(pm, function(g) return g == A end, T + Alts.CHAR_TTL + 1, A)
check(pm.chars[A] ~= nil and pm.chars[B] == nil, "a character in no complete roster for 180 days leaves")
Alts.Seen(pm, function() return false end, T + 3 * Alts.CHAR_TTL, A)
check(pm.chars[A] ~= nil, "  never the logged-in one")

--------------------------------------------------------------------------------
-- The claim
--------------------------------------------------------------------------------

local cm = Alts.Normalize(nil)
Alts.Prove(cm, A, "account", nil, T)
Alts.Prove(cm, E, "altstable", nil, T)
Alts.Prove(cm, B, "bnet", nil, T)
Alts.Prove(cm, D, "via", nil, T, B)
Alts.Prove(cm, C, "altown", nil, T)
local tokens, wd = Alts.Tokens(cm, A, everyone)
eq(table.concat(tokens, " "), "-@0 d" .. cp(A) .. " i" .. cp(B) .. " i" .. cp(C) .. " i" .. cp(D) .. " d" .. cp(E),
   "the claim: the main, itself first, then each member, d on this account, i on another (altown too)")
Alts.Exclude(cm, C, T)
check(not wd, "  not a withdrawal")
local onlyA = function(g) return g ~= D end
tokens = Alts.Tokens(cm, A, onlyA)
check(not table.concat(tokens, " "):find(cp(D), 1, true), "a member off the roster isn't published")
local rev1 = Alts.Stamp(cm, tokens, T)
eq(rev1, T, "the first rev is the server clock")
eq(Alts.Stamp(cm, tokens, T + 50), T, "  unchanged while the text is")
tokens = Alts.Tokens(cm, A, everyone)
eq(Alts.Stamp(cm, tokens, T + 50), T + 50, "a change: the clock")
eq(Alts.Stamp(cm, Alts.Tokens(cm, A, onlyA), T + 50), T + 51, "  and always newer than the last")
local lone = Alts.Normalize(nil)
local loneTokens = { "-@0", "d" .. cp(A) }
local r0 = Alts.Stamp(lone, loneTokens, T)
local r1 = Alts.Stamp(lone, loneTokens, T, true)
check(r1 > r0, "a lone character's claim, then the same text as a withdrawal: a newer rev")
check(lone.wd, "  recorded as a withdrawal")
eq(Alts.Stamp(lone, loneTokens, T, true), r1, "  and stable")
check(Alts.Stamp(lone, loneTokens, T) > r1, "  back to a claim: newer again")
Alts.Exclude(cm, A, T + 60)
tokens, wd = Alts.Tokens(cm, A, everyone)
eq(table.concat(tokens, " "), "-@0 d" .. cp(A), "the logged-in character excluded: only a withdrawal")
check(wd, "  flagged")
Alts.Include(cm, A)
tokens, wd = Alts.Tokens(cm, A, function(g) return g ~= A end)
check(wd, "the logged-in character off the roster: a withdrawal")
-- Cap.
local big = Alts.Normalize(nil)
Alts.Prove(big, A, "account", nil, T)
for i = 1, 30 do Alts.Prove(big, string.format("Player-1-0000F%03d", i), "bnet", nil, T) end
eq(#Alts.Tokens(big, A, everyone), Alts.CAP + 1, "at most 24 members, the main's token beside them")

--------------------------------------------------------------------------------
-- Parse
--------------------------------------------------------------------------------

local function parse(text, sender, now)
    local t = {}
    for tok in text:gmatch("%S+") do t[#t + 1] = tok end
    return Alts.Parse(t, sender, now or T)
end
local p = parse(cp(B) .. "@" .. T .. " d" .. cp(A) .. " i" .. cp(B), A)
check(p ~= nil, "a valid claim parses")
eq(p.main, B, "  its main")
eq(p.mainAt, T, "  its stamp")
eq(p.members[A], "d", "  a d member")
eq(p.members[B], "i", "  an i member")
eq(parse("-@0 d" .. cp(B), A), nil, "the sender must be among its members")
eq(parse("-@0 d" .. cp(A) .. " i" .. cp(A), A), nil, "a member twice: refused")
eq(parse("-@" .. (T + Alts.FUTURE + 1) .. " d" .. cp(A), A), nil, "a mainAt far in the future: refused")
eq(parse("x@0 d" .. cp(A), A), nil, "a main that isn't a GUID: refused")
eq(parse("-@0 z" .. cp(A), A), nil, "a member that is neither d nor i: refused")
local many = { "-@0", "d" .. cp(A) }
for i = 1, Alts.CAP do many[#many + 1] = string.format("i1-0000F%03d", i) end
eq(Alts.Parse(many, A, T), nil, "more than 24 members: refused")

--------------------------------------------------------------------------------
-- Absorb: imports and the main from a first-hand claim
--------------------------------------------------------------------------------

local am = Alts.Normalize(nil)
Alts.Prove(am, A, "account", nil, T)
Alts.Prove(am, B, "bnet", nil, T)
check(Alts.Absorb(am, B, parse("-@0 d" .. cp(B) .. " d" .. cp(C) .. " i" .. cp(A), B), T),
      "B's claim (B is bnet) is absorbed")
eq(am.chars[C] and am.chars[C].src, "via", "  its d member comes in as via")
eq(am.chars[C].from, B, "  from B")
check(Alts.Absorb(am, B, parse("-@0 d" .. cp(B) .. " d" .. cp(C) .. " d" .. cp(D), B), T), "a second claim")
check(am.chars[D] ~= nil, "  a new d member too")
check(Alts.Absorb(am, B, parse("-@0 d" .. cp(B) .. " i" .. cp(C), B), T), "B's newer claim lists C as i")
eq(am.chars[C], nil, "  C goes: an i withdraws the endorsement")
eq(am.chars[D], nil, "  D goes: no longer listed")
check(not Alts.Absorb(am, B, parse("-@0 d" .. cp(B) .. " i" .. cp(E), B), T), "an i member is never imported")
eq(am.chars[E], nil, "  E not here")
Alts.Prove(am, D, "via", nil, T, B)
check(not Alts.Absorb(am, D, parse("-@0 d" .. cp(D) .. " d" .. cp(E), D), T), "nothing from a via character")
eq(am.chars[E], nil, "  never imported from an import")
-- A member Battle.net contradicts is revoked, not imported.
check(Alts.Absorb(am, B, parse("-@0 d" .. cp(B) .. " d" .. cp(E), B), T, nil, function(g) return g == E end),
      "a d member Battle.net names someone else's")
eq(am.chars[E], nil, "  not imported")
eq(am.revoked[E], T, "  revoked")
-- A via proven directly survives its source's exclusion.
Alts.Absorb(am, B, parse("-@0 d" .. cp(B) .. " d" .. cp(C), B), T)
Alts.Prove(am, C, "bnet", nil, T)
Alts.Exclude(am, B, T + 1)
check(am.chars[C] ~= nil and am.chars[C].src == "bnet", "a via character proven by Battle.net survives its source's exclusion")
Alts.Include(am, B)

-- The main, adopted from a direct character's claim.
check(Alts.Absorb(am, B, parse(cp(C) .. "@" .. (T + 5) .. " d" .. cp(B) .. " d" .. cp(C), B), T),
      "B's claim chooses C as main")
eq(am.main.guid, C, "  adopted")
eq(am.main.at, T + 5, "  with its stamp")
Alts.Absorb(am, B, parse(cp(A) .. "@" .. (T + 4) .. " d" .. cp(B) .. " d" .. cp(C), B), T)
eq(am.main.guid, C, "an older choice isn't adopted")
Alts.Absorb(am, B, parse("-@" .. (T + 5) .. " d" .. cp(B) .. " d" .. cp(C), B), T)
eq(am.main.guid, "-", "the same stamp: the lower value wins (- before a GUID)")
Alts.Absorb(am, B, parse("-@0 d" .. cp(B), B), T)
eq(am.main.guid, "-", "a withdrawal never overwrites the main")
eq(am.main.at, T + 5, "  nor its stamp")
check(am.chars[C] == nil or am.chars[C].src == "bnet", "  and its imports go (C stays: bnet)")
Alts.Prove(am, E, "via", nil, T, B)
Alts.Absorb(am, B, parse(cp(D) .. "@" .. (T + 9) .. " d" .. cp(B), B), T)
eq(am.main.guid, "-", "a main that isn't one of ours isn't adopted")

--------------------------------------------------------------------------------
-- Resolution
--------------------------------------------------------------------------------

local rows = {
    [A] = { guid = A, name = "Aube Ferrand", rankIndex = 4, level = 60 },
    [B] = { guid = B, name = "Bastien Lory", rankIndex = 2, level = 30 },
    [C] = { guid = C, name = "Céline Varo", rankIndex = 4, level = 60 },
    [D] = { guid = D, name = "Denis Morel", rankIndex = 4, level = 52 },
    [E] = { guid = E, name = "Élise Roux", rankIndex = 4, level = 60 },
}
local function claims(list)
    local out = {}
    for _, c in ipairs(list) do
        local who, rev, text = c[1], c[2], c[3]
        out[who] = { rev = rev, claim = parse(text, who, T + 1000) }
        assert(out[who].claim, text)
    end
    return out
end
local function cl(...)
    local s = {}
    for _, g in ipairs({ ... }) do s[#s + 1] = "i" .. cp(g) end
    return table.concat(s, " ")
end

local r = Alts.Resolve(claims({ { A, T, "-@0 " .. cl(A, B) } }), rows)
eq(#r.list, 0, "a one-sided claim links nothing")
r = Alts.Resolve(claims({ { A, T, "-@0 " .. cl(A, B) }, { B, T, "-@0 " .. cl(B) } }), rows)
eq(#r.list, 0, "  nor with the other's claim silent about it")
r = Alts.Resolve(claims({ { A, T, "-@0 " .. cl(A, B) }, { B, T, "-@0 " .. cl(B, A) } }), rows)
eq(#r.list, 1, "both say it: a household")
eq(r.of[A], r.of[B], "  the same one")
eq(r.of[A].main, B, "  the automatic main: the higher rank")
check(not r.of[A].chosen, "  not chosen")
-- Forged: X lists A, A doesn't list X.
r = Alts.Resolve(claims({ { A, T, "-@0 " .. cl(A, B) }, { B, T, "-@0 " .. cl(B, A) }, { C, T + 9, "-@0 " .. cl(C, A, B) } }), rows)
eq(r.of[C], nil, "a forged claim (C lists A and B) links nothing")
eq(#r.of[A].members, 2, "  A and B stay two")
-- F2: A lists B and C, B lists A, C lists A: the newest pair, C left out.
r = Alts.Resolve(claims({ { A, T + 2, "-@0 " .. cl(A, B, C) }, { B, T + 1, "-@0 " .. cl(B, A) }, { C, T, "-@0 " .. cl(C, A) } }), rows)
eq(#r.list, 1, "F2's three claims: one household")
check(r.of[A] and r.of[A].set[B] and not r.of[A].set[C], "  A and B, the newer; C left out (B and C don't agree)")
eq(r.of[C], nil, "  C in none")
-- Three that all agree.
r = Alts.Resolve(claims({ { A, T, "-@0 " .. cl(A, B, C) }, { B, T, "-@0 " .. cl(B, A, C) }, { C, T, "-@0 " .. cl(C, A, B) } }), rows)
eq(#r.of[A].members, 3, "three that all agree: one household of three")
-- The main.
r = Alts.Resolve(claims({ { A, T, cp(C) .. "@" .. (T + 1) .. " " .. cl(A, B, C) }, { B, T, "-@0 " .. cl(B, A, C) },
                          { C, T, "-@0 " .. cl(C, A, B) } }), rows)
eq(r.of[A].main, C, "a chosen main")
check(r.of[A].chosen, "  flagged chosen")
-- Two accounts choosing in the same second converge on the lower value.
local same = { { A, T, cp(C) .. "@" .. (T + 7) .. " " .. cl(A, B, C) }, { B, T, cp(B) .. "@" .. (T + 7) .. " " .. cl(B, A, C) },
               { C, T, "-@0 " .. cl(C, A, B) } }
eq(Alts.Resolve(claims(same), rows).of[A].main, B, "two mains chosen in the same second: the lower GUID, B")
local reordered = { same[3], same[2], same[1] }
eq(Alts.Resolve(claims(reordered), rows).of[A].main, B, "  whatever the order")
r = Alts.Resolve(claims({ { A, T, "-@" .. (T + 9) .. " " .. cl(A, B) }, { B, T, cp(A) .. "@" .. (T + 8) .. " " .. cl(B, A) } }), rows)
eq(r.of[A].main, B, "a newer automatic choice beats an older pick")
r = Alts.Resolve(claims({ { A, T, cp(D) .. "@" .. (T + 9) .. " " .. cl(A, B) }, { B, T, "-@0 " .. cl(B, A) } }), rows)
eq(r.of[A].main, B, "a main outside the household: the automatic one")
-- The automatic order.
rows[B].rankIndex = 4
r = Alts.Resolve(claims({ { A, T, "-@0 " .. cl(A, B, D) }, { B, T, "-@0 " .. cl(B, A, D) }, { D, T, "-@0 " .. cl(D, A, B) } }), rows)
eq(r.of[A].main, A, "same rank: the highest level, then the name (Aube before Bastien)")
rows[B].rankIndex = 2
-- Off the roster.
local short = { [A] = rows[A] }
r = Alts.Resolve(claims({ { A, T, "-@0 " .. cl(A, B) }, { B, T, "-@0 " .. cl(B, A) } }), short)
eq(#r.list, 0, "a claimant off the roster: no household")
-- The cap.
local capRows, capClaims = {}, {}
local guids = {}
for i = 1, 30 do
    local g = string.format("Player-1-0000F%03d", i)
    guids[i] = g
    capRows[g] = { guid = g, name = "Perso " .. i, rankIndex = 4, level = 10 }
end
for i = 1, 30 do
    local members = { "-@0", "i" .. cp(guids[i]) }
    local n = 0
    for j = 1, 30 do
        if j ~= i and n < Alts.CAP - 1 then members[#members + 1] = "i" .. cp(guids[j]); n = n + 1 end
    end
    capClaims[guids[i]] = { rev = T, claim = Alts.Parse(members, guids[i], T) }
end
r = Alts.Resolve(capClaims, capRows)
for _, h in ipairs(r.list) do check(#h.members <= Alts.CAP, "a household never past 24") end

--------------------------------------------------------------------------------
-- On the stub client
--------------------------------------------------------------------------------

local ALINE, CARL = "Player-1-0000A11E", "Player-1-0000CA41"
local BRUNO, DORA = "Player-1-0000B240", "Player-1-0000D07A"
table.insert(WoW.guild.members, { name = "Bruno Lefort", rank = 2, level = 55, class = "PRIEST", online = true, guid = BRUNO })
table.insert(WoW.guild.members, { name = "Dora Faure", rank = 3, level = 20, class = "ROGUE", online = false, guid = DORA })
local EVA = "Player-1-0000E7A0"
table.insert(WoW.guild.members, { name = "Eva Brun", rank = 3, level = 33, class = "MAGE", online = true, guid = EVA })
WoW.bnTag = "Moi#1111"
WoW.bnAccounts[BRUNO] = { battleTag = "Moi#1111", playerGuid = BRUNO }
WoW.bnAccounts[CARL] = { battleTag = "Autre#2222", playerGuid = CARL }
WoW.bnAccounts[EVA] = { battleTag = "Autre#4444", playerGuid = EVA }

local PP = loadAddon()
local Live, Wire = PP.AltsLive, PP.Wire
-- The addon detects on its own (the owner, 2026-12-17): everything up to the
-- AltStable section runs without it.
eq(rawget(_G, "AltStable"), nil, "live: no AltStable loaded")
PP.Roster.Update()
local lm = Live.Mine()
eq(lm.chars[ALINE] and lm.chars[ALINE].src, "account", "live: the logged-in character is the account's")
eq(lm.chars[BRUNO] and lm.chars[BRUNO].src, "bnet", "  Bruno, online with our BattleTag: bnet")
eq(lm.chars[CARL], nil, "  Carl, another BattleTag: not ours")
eq(lm.chars[DORA], nil, "  Dora, offline: unknown")
eq(rawget(ParsePartoutDB, "altsMine"), lm, "  saved in altsMine")

local function sentAL()
    local out = {}
    for _, m in ipairs(WoW.addonSent) do
        local kind, f = Wire.Decode(m.message)
        if kind == "AL" then out[#out + 1] = { rev = tonumber(f[2]), part = f[3], payload = f[4], channel = m.chatType } end
    end
    return out
end
WoW.addonSent = {}
WoW.advance(PP.Share.DEBOUNCE + 1)
eq(#sentAL(), 0, "live: the roster complete, the first claim still waits for its random delay")
WoW.advance(PP.Share.FIRST_MAX)
local al = sentAL()
eq(#al, 1, "live: our claim is sent once its delay is over")
eq(al[1] and al[1].payload, "-@0 d" .. cp(ALINE) .. " i" .. cp(BRUNO), "  Aline's household: herself (d) and Bruno (i)")
eq(al[1] and al[1].channel, "GUILD", "  on GUILD")
eq(lm.published[ALINE] and lm.published[ALINE].rev, al[1] and al[1].rev, "  recorded as published")
check(lm.published[ALINE] and not lm.published[ALINE].withdrawn, "  not a withdrawal")
eq(lm.published[ALINE] and lm.published[ALINE].text, al[1] and al[1].payload, "  with its text (#187)")

local function hear(sender, rev, payload)
    WoW.fire("CHAT_MSG_ADDON", "ParsePartout", Wire.Encode("AL", "1", tostring(rev), "1/1", payload),
             "GUILD", sender, sender, 0, 0, "", 0)
end
eq(Live.Households().of[ALINE], nil, "live: Bruno silent: no household")
local now = GetServerTime()
hear("Bruno Lefort", now, "-@0 d" .. cp(BRUNO) .. " d" .. cp(DORA) .. " i" .. cp(ALINE))
local h = Live.Households()
check(h.of[ALINE] and h.of[ALINE] == h.of[BRUNO], "live: Bruno's claim lists Aline back: one household, without AltStable")
eq(h.of[ALINE] and h.of[ALINE].main, BRUNO, "  its main, the higher rank")
eq(lm.chars[DORA] and lm.chars[DORA].src, "via", "  Dora, d on Bruno's account: imported")
eq(lm.chars[DORA] and lm.chars[DORA].from, BRUNO, "  from Bruno")
local resolvedRev = lm.rev
WoW.addonSent = {}
WoW.advance(PP.Share.DEBOUNCE + 1)
al = sentAL()
eq(al[#al] and al[#al].rev, resolvedRev, "  the households were resolved with the rev our claim then goes out with")
eq(al[#al] and al[#al].payload, "-@0 d" .. cp(ALINE) .. " i" .. cp(BRUNO) .. " i" .. cp(DORA), "  our claim, sent again, lists Dora as i")
check(al[#al] and al[#al].rev > lm.published[ALINE].rev - 1, "  with a newer rev")

-- Bruno's claim lists Eva as his account's: Battle.net says she's someone
-- else's, so she is revoked, never imported or published.
hear("Bruno Lefort", GetServerTime(), "-@0 d" .. cp(BRUNO) .. " d" .. cp(DORA) .. " d" .. cp(EVA) .. " i" .. cp(ALINE))
eq(lm.chars[EVA], nil, "live: an import Battle.net contradicts isn't imported")
check(lm.revoked[EVA] ~= nil, "  revoked")
WoW.addonSent = {}
WoW.advance(PP.Share.DEBOUNCE + 1)
for _, x in ipairs(sentAL()) do check(not x.payload:find(cp(EVA), 1, true), "  never published") end

-- Bruno picks a main: adopted, and the household's main.
now = GetServerTime()
hear("Bruno Lefort", now + 1, cp(ALINE) .. "@" .. now .. " d" .. cp(BRUNO) .. " d" .. cp(DORA) .. " i" .. cp(ALINE))
eq(lm.main.guid, ALINE, "live: Bruno's choice of main is adopted here")
eq(Live.Households().of[ALINE].main, ALINE, "  and the household's main")
check(Live.Households().of[ALINE].chosen, "  chosen")

-- The Options page « Alts » (PR D, section 5): the characters, their source
-- and state, the main's round button, « Pas à moi » and its undo.
local O = PP.Options._test
O.pages[1].frame:Show()
local function altsRow(name)
    for _, r in ipairs(O.altsRows) do
        if r:IsShown() and (r.name:GetText() or ""):find(name, 1, true) then return r end
    end
end
local function shownRows()
    local out = {}
    for _, r in ipairs(O.altsRows) do
        if r:IsShown() then out[#out + 1] = (r.name:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
    end
    return table.concat(out, ", ")
end
check(O.alts:GetChecked(), "options: the switch ticked (on by default)")
eq(O.altsStatus:GetText(), "", "  characters found: no status line")
eq(shownRows(), "Automatique (le rang le plus élevé), Aline Dubois, Bruno Lefort, Dora Faure",
   "  « Automatique », this character, then by name")
eq(altsRow("Aline").info:GetText(), "ce personnage", "  this character")
check(not altsRow("Aline").button:IsShown(), "  never « Pas à moi »")
eq(altsRow("Bruno").info:GetText(), "autre compte (Battle.net) · confirmé", "  Bruno: Battle.net, his claim lists Aline back")
eq(altsRow("Dora").info:GetText(), "autre compte, par Bruno Lefort · détecté", "  Dora: through Bruno, no claim of her own")
eq(altsRow("Dora").button:GetText(), "Pas à moi", "  « Pas à moi »")
check(altsRow("Aline").radio:GetChecked() and not altsRow("Bruno").radio:GetChecked(), "  the main adopted from Bruno, Aline, checked")
local bRadio = altsRow("Bruno").radio
bRadio:GetScript("OnClick")(bRadio)
eq(lm.main.guid, BRUNO, "options: Bruno's round button: the main")
check(altsRow("Bruno").radio:GetChecked() and not altsRow("Aline").radio:GetChecked(), "  checked alone")
local aRadio = altsRow("Automatique").radio
aRadio:GetScript("OnClick")(aRadio)
eq(lm.main.guid, "-", "  « Automatique »: automatic")
local dButton = altsRow("Dora").button
dButton:GetScript("OnClick")(dButton)
check(lm.excluded[DORA] ~= nil, "options: « Pas à moi » excludes Dora")
eq(altsRow("Dora").info:GetText(), "autre compte, par Bruno Lefort · pas à moi", "  still listed, as not mine")
check(not altsRow("Dora").radio:IsShown(), "  no round button")
eq(PP.Options._test.altsScroll.ScrollBar._hideIfUnscrollable, true, "options: the list's scroll bar only when it runs past (#185)")
local function under(region, frame)
    local p = region:GetParent()
    while p do
        if p == frame then return true end
        p = p:GetParent()
    end
    return false
end
check(under(altsRow("Dora").name, altsRow("Dora")) and not under(altsRow("Dora").name, altsRow("Dora").radio),
    "  her name the row's, not the hidden button's: still shown")
eq(altsRow("Dora").button:GetText(), "Annuler", "  its undo")
local doraEntry = lm.chars[DORA]
lm.chars[DORA] = nil
PP.Options.Refresh()
eq(altsRow("Dora") and altsRow("Dora").button:GetText(), "Annuler", "  her entry gone (a prune): still listed, for the undo")
lm.chars[DORA] = doraEntry
PP.Options.Refresh()
dButton = altsRow("Dora").button
dButton:GetScript("OnClick")(dButton)
eq(lm.excluded[DORA], nil, "  Annuler: hers again")
check(altsRow("Dora").radio:IsShown(), "  her round button back")
-- A change from elsewhere while the page shows: it follows (AltsLive.OnChange),
-- in combat too, when the directory's rebuild waits.
WoW.combat = true
Live.Exclude(DORA)
WoW.advance(Live.COALESCE + 1)
eq(altsRow("Dora").button:GetText(), "Annuler", "options: a change elsewhere, in combat: the page follows")
Live.Include(DORA)
WoW.advance(Live.COALESCE + 1)
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
-- This character first, whatever its name.
local renamed
for _, mbr in ipairs(WoW.guild.members) do if mbr.guid == BRUNO then renamed = mbr end end
renamed.name = "Abel Lefort"
PP.Roster.Update()
local firstTwo = Live.Characters()
eq(firstTwo[1].guid .. " " .. firstTwo[2].guid, ALINE .. " " .. BRUNO,
   "options: this character first, even before a name that sorts ahead of it")
renamed.name = "Bruno Lefort"
PP.Roster.Update()
Live.SetMain(ALINE)
O.pages[1].frame:Hide()
newChat()
SlashCmdList.PARSEPARTOUT("erreurs")
check(chatHas("Alts : vos personnages : 3, confirmés : 1, foyers dans la guilde : 1"), "/pp erreurs: what the alts know")

-- The directory follows (C2, section 3): one person, under the chosen main.
WoW.advance(Live.COALESCE + 1)
local model = PP.Roster.Model()
eq(model.personOf[ALINE], model.personOf[BRUNO], "directory: Aline and Bruno one person")
eq(model.personOf[BRUNO].main.guid, ALINE, "  under the main Bruno chose")
eq(model.charOf[BRUNO].linkSource, "addon", "  linked by the addon")
GameTooltip._lines = {}
PP.Annuaire.Tooltip(UIParent, model.charOf[BRUNO], model.personOf[BRUNO])
local said = {}
for _, l in ipairs(GameTooltip._lines or {}) do said[#said + 1] = type(l) == "table" and (l.text or l[1]) or l end
check(table.concat(said, " | "):find("Lien confirmé par l'addon", 1, true), "  the alt's tooltip says the addon confirmed it")
check(PP.CraftersLive.MineChar(BRUNO, model), "  Bruno is the player's own for the crafters")
-- Nothing changed: no rebuild, no "rows".
local rowsHeard = 0
PP.Roster.OnChange(function(what) if what == "rows" then rowsHeard = rowsHeard + 1 end end)
PP.Roster.Relink()
WoW.advance(Live.COALESCE + 1)
eq(rowsHeard, 0, "directory: the same households: no rebuild")
-- In combat, the rebuild waits.
WoW.combat = true
Live.SetMain(BRUNO)
WoW.advance(Live.COALESCE + 1)
eq(PP.Roster.Model().personOf[BRUNO].main.guid, ALINE, "directory: a new main in combat: the directory waits")
eq(rowsHeard, 0, "  nothing heard")
-- A roster change in combat (a level) rebuilds the model: still the old main.
local evaRow
for _, mbr in ipairs(WoW.guild.members) do if mbr.guid == EVA then evaRow = mbr end end
evaRow.level = evaRow.level + 1
PP.Roster.Update()
eq(PP.Roster.Model().personOf[BRUNO].main.guid, ALINE, "  a roster change in combat: still the households shown")
rowsHeard = 0
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
eq(PP.Roster.Model().personOf[BRUNO].main.guid, BRUNO, "  combat over: rebuilt with Bruno as main")
eq(rowsHeard, 1, "  one \"rows\"")
-- The roster changes first in combat, then the main:
-- the rebuild in combat keeps Bruno, and Aline comes once combat ends.
WoW.combat = true
evaRow.level = evaRow.level + 1
PP.Roster.Update()
Live.SetMain(ALINE)
WoW.advance(Live.COALESCE + 1)
eq(PP.Roster.Model().personOf[BRUNO].main.guid, BRUNO, "directory: the main changed after a roster change in combat: it waits")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
eq(PP.Roster.Model().personOf[BRUNO].main.guid, ALINE, "  combat over: Aline the main again")
-- "Pas à moi": apart at once, and never the player's for the crafters.
Live.Exclude(BRUNO)
WoW.advance(Live.COALESCE + 1)
model = PP.Roster.Model()
check(model.personOf[BRUNO] ~= model.personOf[ALINE], "directory: Bruno excluded: apart")
check(not PP.CraftersLive.MineChar(BRUNO, model), "  never the player's for the crafters")
PP.db.craftersOwn = PP.db.craftersOwn or {}
PP.db.craftersOwn[BRUNO] = true
check(not PP.CraftersLive.MineChar(BRUNO, model), "  not even when craftersOwn says so")
PP.db.craftersOwn[BRUNO] = nil
local brunoRow
for _, mbr in ipairs(WoW.guild.members) do if mbr.guid == BRUNO then brunoRow = mbr end end
brunoRow.note = "Main: Aline Dubois"
PP.Roster.Update()
model = PP.Roster.Model()
check(model.personOf[BRUNO] ~= model.personOf[ALINE], "  its \"Main:\" note doesn't rejoin it on this client")
brunoRow.note = ""
PP.Roster.Update()
Live.Include(BRUNO)
WoW.advance(Live.COALESCE + 1)
WoW.addonSent = {}
WoW.advance(PP.Share.DEBOUNCE + 1)
eq(PP.Roster.Model().personOf[BRUNO], PP.Roster.Model().personOf[ALINE], "  the undo: one person again")

-- Combat: no pass until it ends.
WoW.combat = true
WoW.bnAccounts[BRUNO].battleTag = "Autre#3333"
WoW.fire("BN_FRIEND_INFO_CHANGED")
WoW.advance(Live.COALESCE + 1)
eq(lm.chars[BRUNO] and lm.chars[BRUNO].src, "bnet", "live: in combat the Battle.net pass waits")
WoW.combat = false
WoW.fire("PLAYER_REGEN_ENABLED")
-- A positive contradiction revokes Bruno and his imports.
eq(lm.chars[BRUNO], nil, "live: combat over, Battle.net names another BattleTag: Bruno revoked")
check(lm.revoked[BRUNO] ~= nil, "  remembered")
eq(lm.chars[DORA], nil, "  Dora, his import, gone")
eq(Live.Households().of[ALINE], nil, "  no household any more")
-- A blank answer changes nothing.
WoW.bnAccounts[BRUNO] = { battleTag = "Moi#1111", playerGuid = BRUNO }
WoW.fire("BN_FRIEND_INFO_CHANGED")
WoW.advance(Live.COALESCE + 1)
eq(lm.chars[BRUNO] and lm.chars[BRUNO].src, "bnet", "live: a new positive match proves him again")
WoW.bnAccounts[BRUNO] = nil
WoW.fire("BN_FRIEND_INFO_CHANGED")
WoW.advance(Live.COALESCE + 1)
eq(lm.chars[BRUNO] and lm.chars[BRUNO].src, "bnet", "  no answer later: unknown, nothing changes")
WoW.bnAccounts[BRUNO] = { battleTag = "Moi#1111", playerGuid = DORA }
WoW.fire("BN_FRIEND_INFO_CHANGED")
WoW.advance(Live.COALESCE + 1)
eq(lm.chars[BRUNO] and lm.chars[BRUNO].src, "bnet", "  an answer whose playerGuid is another character: unknown")
WoW.bnAccounts[BRUNO] = { battleTag = "Moi#1111", playerGuid = BRUNO }
WoW.bnAccounts[CARL] = { battleTag = "Moi#1111", playerGuid = DORA }
WoW.fire("BN_FRIEND_INFO_CHANGED")
WoW.advance(Live.COALESCE + 1)
eq(lm.chars[CARL], nil, "live: our BattleTag but a playerGuid naming another character: not proven")
WoW.bnAccounts[CARL] = { battleTag = "Autre#2222", playerGuid = CARL }

-- AltStable: self and own-account.
AltStable = { PUBLIC_API_VERSION = 1, PUBLIC_API_FEATURES = { provenance = true },
              GetCharacterProvenance = function(g)
                  if g == DORA then return "own-account" end
                  if g == CARL then return "third-party" end
              end }
WoW.fire("BN_FRIEND_INFO_CHANGED")
WoW.advance(Live.COALESCE + 1)
eq(lm.chars[DORA] and lm.chars[DORA].src, "altown", "live: AltStable's own-account: altown, offline")
eq(lm.chars[CARL], nil, "  third-party: nothing")
check(not PP.API.AltStableOwns(CARL), "  and not the player's for the crafters either")
check(PP.API.AltStableOwns(DORA), "  own-account is")
AltStable = nil

-- The switch off: one withdrawal, then silence.
WoW.addonSent = {}
WoW.advance(PP.Share.DEBOUNCE + 1)
PP.Settings.SetAlts(false)
eq(Live.Households(), nil, "live: the switch off: no households (notes alone)")
WoW.addonSent = {}
WoW.advance(PP.Share.DEBOUNCE + 1)
al = sentAL()
eq(#al, 1, "  one withdrawal sent")
eq(al[1] and al[1].payload, "-@0 d" .. cp(ALINE), "  -@0 and Aline alone")
check(lm.published[ALINE].withdrawn, "  recorded as withdrawn")
eq(lm.main.guid, ALINE, "  the main choice kept")
hear("Bruno Lefort", GetServerTime() + 2, "-@0 d" .. cp(BRUNO) .. " i" .. cp(ALINE))
eq(PP.AltsLive._test.handle().Record(BRUNO).rev, now + 1, "  a guildmate's claim isn't recorded")
WoW.addonSent = {}
PP.AltsLive._test.handle().Changed()
WoW.advance(PP.Share.DEBOUNCE + 1)
eq(#sentAL(), 0, "  already withdrawn: nothing more")
-- Another character of the account that never published: nothing to withdraw.
lm.published[ALINE] = nil
PP.AltsLive._test.handle().Changed()
WoW.advance(PP.Share.DEBOUNCE + 1)
eq(#sentAL(), 0, "a character that never published sends no withdrawal")
-- Back on.
PP.Settings.SetAlts(true)
WoW.addonSent = {}
WoW.advance(PP.Share.DEBOUNCE + 1)
al = sentAL()
eq(al[#al] and al[#al].payload:sub(1, #cp(ALINE)), cp(ALINE), "live: back on, the claim again (Aline chosen as main)")
check(al[#al] and al[#al].payload:find("i" .. cp(BRUNO), 1, true), "  with Bruno")

-- Excluded while logged in: only a withdrawal.
WoW.addonSent = {}
check(Live.Exclude(ALINE), "live: Aline excluded while logged in")
WoW.advance(PP.Share.DEBOUNCE + 1)
al = sentAL()
eq(al[#al] and al[#al].payload, "-@0 d" .. cp(ALINE), "  her claim is only a withdrawal")
check(Live.Include(ALINE), "  undone")

-- A newer schema's altsMine is never written.
PP.AltsLive._test.reset()
ParsePartoutDB.altsMine = { v = 9, chars = {}, future = "x" }
local copyM = Live.Mine()
copyM.rev = 42
eq(ParsePartoutDB.altsMine.rev, nil, "live: a newer altsMine is read only: the session works on a copy")
eq(ParsePartoutDB.altsMine.v, 9, "  left as it was")
eq(copyM.main and copyM.main.guid, "-", "  the copy made whole")

-- A lone character: its claim and its withdrawal are the same text, yet
-- the withdrawal is a newer rev, recorded as one (Codex on #181).
PP.AltsLive._test.reset()
ParsePartoutDB.altsMine, ParsePartoutDB.alts = nil, nil
WoW.bnAccounts = {}
-- The roster incomplete when the transport's first send comes: nothing to
-- say then; once complete, its own random delay, never at once.
local ghost = { name = "Fantôme Gris", rank = 3, level = 1, class = "MAGE", online = false, guid = "" }
table.insert(WoW.guild.members, ghost)
PP.Roster._test.reset()
PP.Roster.Update()
WoW.addonSent = {}
WoW.advance(PP.Share.FIRST_MAX + 1)
eq(#sentAL(), 0, "live: the roster incomplete at the first send: nothing sent")
table.remove(WoW.guild.members)
PP.Roster.Update()
WoW.advance(PP.Share.DEBOUNCE + 1)
eq(#sentAL(), 0, "  complete later: not at once")
WoW.advance(PP.Share.FIRST_MAX)
al = sentAL()
eq(#al, 1, "  but after a random delay")
local lmine = Live.Mine()
eq(al[#al] and al[#al].payload, "-@0 d" .. cp(ALINE), "live: a lone character's claim")
local loneRev = al[#al] and al[#al].rev
check(lmine.published[ALINE] and not lmine.published[ALINE].withdrawn, "  published, not a withdrawal")
PP.Settings.SetAlts(false)
WoW.addonSent = {}
WoW.advance(PP.Share.DEBOUNCE + 1)
al = sentAL()
eq(#al, 1, "  the switch off: one withdrawal")
check(al[1] and loneRev and al[1].rev > loneRev, "  with a newer rev")
check(lmine.published[ALINE] and lmine.published[ALINE].withdrawn, "  recorded as withdrawn")
WoW.addonSent = {}
PP.AltsLive._test.handle().Changed()
WoW.advance(PP.Share.DEBOUNCE + 1)
eq(#sentAL(), 0, "  the next login, still off: nothing")
PP.Settings.SetAlts(true)
WoW.advance(PP.Share.DEBOUNCE + 1)
local returning = lmine.text
check(lmine.published[ALINE] and not lmine.published[ALINE].withdrawn, "back on: the claim published again")

-- A returning character whose claim is unchanged, the roster incomplete at
-- the first send: it is still sent once the roster completes (Codex on #181).
local function relog(offline)
    PP.AltsLive._test.reset()
    if offline then ParsePartoutDB.alts = false end
    table.insert(WoW.guild.members, ghost)
    PP.Roster._test.reset()
    PP.Roster.Update()
    WoW.addonSent = {}
    WoW.advance(PP.Share.FIRST_MAX + 1)
    eq(#sentAL(), 0, "  the roster incomplete at the first send: nothing")
    table.remove(WoW.guild.members)
    PP.Roster.Update()
    WoW.advance(PP.Share.FIRST_MAX + PP.Share.DEBOUNCE + 1)
    return sentAL()
end
al = relog(false)
eq(#al, 1, "live: a returning character, its claim unchanged: sent once the roster completes")
eq(al[1] and al[1].payload, returning, "  the same claim")
al = relog(true)
eq(#al, 1, "live: a returning character with the switch off and a withdrawal owed: sent once the roster completes")
eq(al[1] and al[1].payload, "-@0 d" .. cp(ALINE), "  the withdrawal")
check(Live.Mine().published[ALINE].withdrawn, "  recorded")
ParsePartoutDB.alts = nil

-- #187: this account's other characters' claims, as they went out in their
-- own sessions, count here too: the client never hears its own lines.
do
    local FLORE = "Player-1-0000F10E"
    table.insert(WoW.guild.members, { name = "Flore Vallée", rank = 3, level = 12, class = "DRUID", online = false, guid = FLORE })
    PP.db.craftersOwn[FLORE] = true
    PP.Roster.Update()
    WoW.advance(Live.COALESCE + 1)
    local m = Live.Mine()
    eq(m.chars[FLORE] and m.chars[FLORE].src, "account", "own claims: Flore, the account's (craftersOwn)")
    check(Live.Households().of[FLORE] == nil, "  never logged in with the addon: no claim, no household")
    local function together() local h = Live.Households() return h.of[FLORE] ~= nil and h.of[FLORE] == h.of[ALINE] end
    local function relist()
        WoW.guild.members[#WoW.guild.members].level = WoW.guild.members[#WoW.guild.members].level + 1
        PP.Roster.Update()                 -- a roster change: the households worked out again
        WoW.advance(Live.COALESCE + 1)
    end
    local floreText = "-@0 d" .. cp(FLORE) .. " d" .. cp(ALINE)
    m.published[FLORE] = { rev = GetServerTime() - 60, withdrawn = false, text = floreText }
    relist()
    check(together(), "  her claim as it went out, listing Aline: one household with Aline")
    local entry
    for _, e in ipairs(Live.Characters()) do if e.guid == FLORE then entry = e end end
    eq(entry and entry.state, "confirmed", "  « confirmé » on the page")
    m.published[FLORE].withdrawn = true
    relist()
    check(not together(), "  withdrawn: not counted")
    m.published[FLORE].withdrawn = false
    Live.Exclude(FLORE)
    relist()
    check(not together(), "  « Pas à moi »: not counted")
    -- Another of the account's characters, Gaël, whose claim went out before
    -- Aline was known: it lists Flore, not Aline. Flore excluded, her old
    -- claim must not pair her with Gaël on this client.
    local GAEL = "Player-1-0000FA31"
    table.insert(WoW.guild.members, 1, { name = "Gaël Rivière", rank = 3, level = 9, class = "HUNTER", online = false, guid = GAEL })
    m.published[GAEL] = { rev = GetServerTime() - 120, withdrawn = false, text = "-@0 d" .. cp(GAEL) .. " d" .. cp(FLORE) }
    m.published[FLORE].text = "-@0 d" .. cp(FLORE) .. " d" .. cp(GAEL) .. " d" .. cp(ALINE)
    relist()
    local h = Live.Households()
    check(h.of[FLORE] == nil and h.of[GAEL] == nil, "  nor paired with another of the account's by an older claim")
    table.remove(WoW.guild.members, 1)
    m.published[GAEL] = nil
    m.published[FLORE].text = floreText
    Live.Include(FLORE)
    m.published[FLORE] = { rev = GetServerTime() - 60, withdrawn = false }
    relist()
    check(not together(), "  saved before #187 (no text): not counted")
    -- Flore leaves on a complete read, then rejoins before any new claim of
    -- hers went out: her old claim stays retired (Codex on #188).
    m.published[FLORE] = { rev = GetServerTime() - 60, withdrawn = false, text = floreText }
    relist()
    check(together(), "  (her claim counted again)")
    local floreRow = table.remove(WoW.guild.members)
    PP.Roster.Update()
    WoW.advance(Live.COALESCE + 1)
    check(m.published[FLORE].left, "  she leaves: her saved claim retired")
    eq(m.published[FLORE].withdrawn, false, "  the rest kept (whether a withdrawal is owed)")
    table.insert(WoW.guild.members, floreRow)
    relist()
    check(not together(), "  back in the guild without a new claim: not counted")
    m.published[FLORE] = { rev = GetServerTime(), withdrawn = false, text = floreText }   -- her next send
    relist()
    check(together(), "  her next claim sent: counted again")
    -- Sharing off: a departure records nothing (Codex on #188).
    PP.Settings.SetAlts(false)
    floreRow = table.remove(WoW.guild.members)
    PP.Roster.Update()
    WoW.advance(Live.COALESCE + 1)
    eq(m.published[FLORE].left, nil, "  sharing off: her departure not recorded")
    table.insert(WoW.guild.members, floreRow)
    PP.Roster.Update()
    PP.Settings.SetAlts(true)
    WoW.advance(Live.COALESCE + 1)
    m.published[FLORE] = nil
    PP.db.craftersOwn[FLORE] = nil
    table.remove(WoW.guild.members)
    PP.Roster.Update()
    WoW.advance(Live.COALESCE + 1)
end

-- The page with the switch off: one line, no list; /pp erreurs says so.
O.pages[1].frame:Show()
local box = O.alts
box:SetChecked(false)
box:GetScript("OnClick")(box)
eq(PP.db.alts, false, "options: unticking turns sharing off")
eq(O.altsStatus:GetText(), "Le partage est désactivé : l'Annuaire suit seulement les notes.", "  the page says so")
eq(shownRows(), "", "  no list")
newChat()
SlashCmdList.PARSEPARTOUT("erreurs")
check(chatHas("Alts : désactivés %(Options > Alts%)"), "  /pp erreurs: off")
box:SetChecked(true)
box:GetScript("OnClick")(box)
O.pages[1].frame:Hide()

done("test_alts_core")
