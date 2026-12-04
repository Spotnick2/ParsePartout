-- Roster.lua (#18): the roster read into rows, the complete-roster gate, the
-- last complete read kept for its guild only, and "which ONE member is this".
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local function member(name, rank, guid, extra)
    local m = { name = name, rank = rank, level = 60, class = "WARRIOR", className = "Guerrier",
                zone = "Orgrimmar", note = "", online = true, guid = guid }
    for k, v in pairs(extra or {}) do m[k] = v end
    return m
end
local function guild()
    return {
        name = "Parse Partout", myRank = 5,
        ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member" },
        members = {
            member("Aline Dubois", 5, "Player-1-0000A11E", { level = 40, class = "MAGE", className = "Mage" }),
            member("Leia Lead", 2, "Player-1-00000002", { note = "Parse Orange" }),
            member("Kira Orage", 4, "Player-1-00000003", { note = "Parse Orange", online = false }),
            member("Kira Bouclier", 5, "Player-1-00000004", { note = "Main: Kira Orage" }),
        },
    }
end
WoW.guild = guild()

local requests = 0
local realRoster = C_GuildInfo.GuildRoster
C_GuildInfo.GuildRoster = function() requests = requests + 1 end

local PP = loadAddon()
local Roster = PP.Roster
local seen = {}
Roster.OnChange(function(what) seen[#seen + 1] = what end)

-- The read at login: complete, the model built from it.
local model, reason = Roster.Model()
check(model ~= nil, "a complete roster gives a model")
eq(reason, nil, "  current")
eq(#model.sections.orange, 1, "Kira Orage is under Parse Orange")
eq(#model.sections.orange[1].alts, 1, "  with his alt")
eq(Roster.Guild(), "Parse Partout", "the guild is known")
eq(requests, 1, "a fresh roster was asked for at login")
eq(Roster.ByGuid("Player-1-00000003").class, "Guerrier", "the class name is the client's")
eq(Roster.ByGuid("Player-1-00000003").classToken, "WARRIOR", "  and its token kept for colours")

-- Lookups: exactly one member, any case; never a guess.
eq(Roster.Lookup("leia lead").guid, "Player-1-00000002", "a name, any case")
eq(Roster.Lookup("Leia"), nil, "a partial name is no one")
eq(Roster.Lookup(WoW.Secret("Leia Lead")), nil, "a secret name is no one")
eq(Roster.Self().name, "Aline Dubois", "the player's own row, from UnitName's two parts")
check(Roster.IsLeader(Roster.Lookup("Leia Lead")), "an Officier leads")
check(not Roster.IsLeader(Roster.Self()), "a Member doesn't")
eq(Roster.Online()["Player-1-00000003"], nil, "an offline member isn't online")
eq(Roster.Names()["Player-1-00000003"], "Kira Orage", "every name by GUID")
-- offline (#6): proof of a logoff only from a plain false; a secret flag
-- reads neither online nor offline.
eq(Roster.ByGuid("Player-1-00000003").offline, true, "a plain false reads offline")
eq(Roster.ByGuid("Player-1-00000002").offline, false, "  an online member doesn't")
WoW.guild.members[3].online = WoW.Secret(false)
Roster.Update()
eq(Roster.ByGuid("Player-1-00000003").offline, false, "  a secret flag isn't offline")
eq(Roster.ByGuid("Player-1-00000003").online, false, "  nor online")
WoW.guild.members[3].online = false
Roster.Update()

-- Roster events come in bursts: one read a second at most.
local reads = #seen
for _ = 1, 5 do WoW.fire("GUILD_ROSTER_UPDATE", false) end
eq(#seen, reads, "nothing read during the burst")
WoW.advance(1)
eq(#seen, reads + 1, "one read after it")

-- At most one request every 30 s.
check(not Roster.Request(), "no second request within 30 s")
WoW.advance(31)
check(Roster.Request(), "one after")
eq(requests, 2, "two requests in all")

-- The legacy flag off and offline rows missing: incomplete. The last complete
-- read stays, labelled.
local before = Roster.Model()
WoW.guild.hideOffline = true
Roster.Update()
local stale, why = Roster.Model()
eq(stale, before, "the last complete read is still shown")
eq(why, "offline", "  and why the new one isn't")
-- The rows decide, never a setting (Codex, #21): every row present with the
-- legacy flag off, or with Blizzard's own checkbox off, is complete.
for _, m in ipairs(WoW.guild.members) do m.wasOnline, m.online = m.online, true end
Roster.Update()
eq(select(2, Roster.Model()), nil, "the legacy flag off, every row there: complete")
for _, m in ipairs(WoW.guild.members) do m.online, m.wasOnline = m.wasOnline, nil end
WoW.guild.hideOffline = nil
WoW.cvars.communitiesShowOffline = "0"
Roster.Update()
eq(select(2, Roster.Model()), nil, "Blizzard's checkbox off (its CVar): still complete")
WoW.cvars.communitiesShowOffline = "1"

-- A row the client hasn't filled yet, a duplicated GUID, a secret: incomplete.
WoW.guild.members[2].guid = nil
Roster.Update()
eq(select(2, Roster.Model()), "rows", "a row without a GUID")
eq(Roster.Lookup("Kira Orage").guid, "Player-1-00000003", "lookups still use the valid rows")
WoW.guild.members[2].guid = ""
Roster.Update()
eq(select(2, Roster.Model()), "rows", "a GUID that isn't a player's")
WoW.guild.members[2].guid = "Player-1-00000003"
Roster.Update()
eq(select(2, Roster.Model()), "rows", "a duplicated GUID")
WoW.guild.members[2].guid = "Player-1-00000002"
WoW.guild.members[2].name = WoW.Secret("Leia Lead")
Roster.Update()
eq(select(2, Roster.Model()), "rows", "a secret name")
WoW.guild.members[2].name = "Leia Lead"
Roster.Update()
local fresh, ok = Roster.Model()
check(fresh ~= before and ok == nil, "complete again: a new model")

-- Professions: the guild club's, by GUID, on each row. A secret, the same
-- one twice or no club leaves them out; the roster still reads.
WoW.guild.members[3].prof1 = { 171, "Alchimie" }
WoW.guild.members[3].prof2 = { 182, "Herboristerie" }
WoW.guild.members[4].prof1 = { 202, "Ingénierie" }
WoW.guild.members[4].prof2 = { 202, "Ingénierie" }
WoW.guild.members[2].prof1 = { 171, WoW.MarkSecret("Alchimie (secret)") }   -- still a string, like the client's
Roster.Update()
local kp = Roster.Lookup("Kira Orage").profs
eq(kp and #kp, 2, "a member's two professions, from the guild club")
eq(kp and (kp[1].name .. "/" .. kp[2].id), "Alchimie/182", "  in the club's order, names and skill lines")
eq(#Roster.Lookup("Kira Bouclier").profs, 1, "  the same one twice: once")
eq(Roster.Lookup("Leia Lead").profs, nil, "  a secret name: left out")
eq(select(2, Roster.Model()), nil, "  the roster still complete")
WoW.noClub = true
Roster.Update()
eq(Roster.Lookup("Kira Orage").profs, nil, "no guild club: no professions")
WoW.noClub = nil
-- In combat in an instance the club's member list is a secret table (#46,
-- Bugsy on 71139): no error, the last read's professions kept until the club
-- reads again. Kira's would now read as Couture.
Roster.Update()
WoW.guild.members[3].prof1, WoW.guild.members[3].prof2 = { 197, "Couture" }, nil
WoW.clubSecret = "list"
Roster.Update()
kp = Roster.Lookup("Kira Orage").profs
eq(kp and kp[1].name, "Alchimie", "a secret member list: the last read's professions kept")
eq(select(2, Roster.Model()), nil, "  the roster still complete")
WoW.clubSecret = "member"
Roster.Update()
kp = Roster.Lookup("Kira Orage").profs
eq(kp and kp[1].name, "Alchimie", "a secret member's info: kept too")
-- Readable again, nothing reads by itself: a roster request may fire no
-- event, and with GuildSpy loaded there is no poll. A restriction lifting,
-- or the end of combat, reads again (Codex, #47).
local R, S = Enum.AddOnRestrictionType, Enum.AddOnRestrictionState
local function kiraProf()
    local p = Roster.Lookup("Kira Orage").profs
    return p and p[1].name
end
WoW.loadedAddOns.GuildSpy = true
WoW.clubSecret = nil
WoW.advance(61)
eq(kiraProf(), "Alchimie", "  readable again, no event: still the last read's")
WoW.fire("ADDON_RESTRICTION_STATE_CHANGED", R.Chat, S.Active)
WoW.advance(1)
eq(kiraProf(), "Alchimie", "  a restriction becoming active: no read")
WoW.fire("ADDON_RESTRICTION_STATE_CHANGED", R.Encounter, S.Inactive)
WoW.advance(1)
eq(kiraProf(), "Couture", "  a restriction lifting: read again, the new ones")
WoW.guild.members[3].prof1 = { 164, "Forge" }
WoW.clubSecret = "list"
Roster.Update()
WoW.clubSecret = nil
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.advance(1)
eq(kiraProf(), "Forge", "  the end of combat: read again")
WoW.guild.members[3].prof1 = { 165, "Travail du cuir" }
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.fire("ADDON_RESTRICTION_STATE_CHANGED", R.Chat, S.Inactive)
WoW.advance(1)
eq(kiraProf(), "Forge", "  without a secret read before: neither reads")
WoW.loadedAddOns.GuildSpy = nil
WoW.guild.members[3].prof1 = { 197, "Couture" }
Roster.Update()
-- Races (#73): the club's race id, named by the client, on each row, kept
-- like the professions while the club is secret; an id the client doesn't
-- know, or none, leaves it out.
WoW.guild.members[3].race = 1
WoW.guild.members[4].race = 99
Roster.Update()
eq(Roster.Lookup("Kira Orage").race, "Humain", "a member's race, from the guild club, named by the client")
eq(Roster.Lookup("Kira Bouclier").race, nil, "  an id the client doesn't know: none")
eq(Roster.Lookup("Leia Lead").race, nil, "  no race in the club: none")
local calls = WoW.raceCalls
Roster.Update()
eq(WoW.raceCalls, calls, "  a name read once: the next reads ask for nothing")
-- A secret race on a readable member (Codex on #74): the race left out of the
-- read, the member's professions still read. MarkSecret keys on the value,
-- so 4242 is secret wherever it appears: no other fixture uses it.
WoW.guild.members[4].race = WoW.MarkSecret(4242, "race")
local readProfs, readRaces = PP.API.ClubProfessions()
local bouclier = Roster.Lookup("Kira Bouclier").guid
eq(readRaces and readRaces[bouclier], nil, "  a secret race id: left out of the read")
eq(readProfs and readProfs[bouclier] and readProfs[bouclier][1].name, "Ingénierie", "  its professions still read")
eq(readRaces and readRaces[Roster.Lookup("Kira Orage").guid], 1, "  the others' races still read")
Roster.Update()
eq(Roster.Lookup("Kira Bouclier").race, nil, "  no race on its row")
WoW.guild.members[4].race = nil
WoW.guild.members[3].race = 3
WoW.clubSecret = "member"
Roster.Update()
eq(Roster.Lookup("Kira Orage").race, "Humain", "  a secret member's info: the last read's race kept")
WoW.clubSecret = nil
Roster.Update()
eq(Roster.Lookup("Kira Orage").race, "Nain", "  readable again: the new one")
WoW.guild.members[4].race = nil

-- Another guild's: never kept across a guild change.
local home = WoW.guild.name
WoW.guild.name = "Autre Guilde"
Roster.Update()
WoW.guild.name = home
WoW.clubSecret = "list"
Roster.Update()
eq(Roster.Lookup("Kira Orage").profs, nil, "  after a guild change, nothing kept from before it")
eq(Roster.Lookup("Kira Orage").race, nil, "  nor a race")
WoW.guild.members[3].race = nil
WoW.clubSecret = nil
for i = 2, 4 do WoW.guild.members[i].prof1, WoW.guild.members[i].prof2 = nil, nil end
Roster.Update()

-- Two members whose names only differ in case: neither is looked up.
table.insert(WoW.guild.members, member("leia lead", 5, "Player-1-00000005"))
Roster.Update()
eq(Roster.Lookup("Leia Lead"), nil, "an ambiguous name is no one")
table.remove(WoW.guild.members)

check(Roster.Home(), "Parse Partout is the guild the addon is for")

-- Another guild: nothing of the old one is shown, and nothing of it is read
-- or asked for. Only Parse Partout.
seen = {}
WoW.guild = guild()
WoW.guild.name = "Autre Guilde"
WoW.advance(31)
local asked = requests
Roster.Update()
eq(seen[1], "guild", "the listeners hear the guild change first")
eq(Roster.Model(), nil, "the old guild's list is gone")
check(not Roster.Home(), "another guild isn't ours")
eq(select(2, Roster.Model()), "notours", "  and says so")
eq(Roster.Guild(), nil, "  it has no key for the version check")
eq(Roster.Lookup("Leia Lead"), nil, "  its members aren't looked up")
eq(Roster.Online()["Player-1-00000002"], nil, "  nor listed")
check(not Roster.Request(), "  no roster asked for it")
eq(requests, asked, "  none at all")
-- No guild at all.
WoW.guild = nil
Roster.Update()
local none, noguild = Roster.Model()
eq(none, nil, "no guild, no list")
eq(noguild, "noguild", "  and why")
eq(Roster.Lookup("Leia Lead"), nil, "  nor anyone to look up")
-- The guild's name learned after login: the roster is asked for then.
WoW.guild = guild()
WoW.guild.name = nil
Roster.Update()
check(not Roster.Home(), "a guild without a name yet isn't ours yet")
eq(requests, asked, "  nothing asked")
WoW.guild.name = "Parse Partout"
Roster.Update()
check(Roster.Home(), "its name known: ours")
eq(requests, asked + 1, "  and a fresh roster is asked for")
check(Roster.Model() ~= nil, "  and read")

C_GuildInfo.GuildRoster = realRoster
done("test_roster")
