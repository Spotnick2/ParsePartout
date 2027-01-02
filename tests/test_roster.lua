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
-- one twice or no club leaves them out; the roster still reads. The club is
-- scanned at each read here; how often it really is: #93, below.
local CLUB_GAP = Roster.CLUB_GAP
Roster.CLUB_GAP = 0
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
WoW.guild.members[2].prof1 = nil            -- its secret name
Roster.Update()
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

-- #93: how often the guild club is scanned: not at every read, but at once
-- for someone new, after a scan that was secret or couldn't read everyone,
-- and in another guild.
do
    Roster.CLUB_GAP = CLUB_GAP
    WoW.loadedAddOns.GuildSpy = true             -- no poll of ours: only the reads below
    local scans, ids = 0, C_Club.GetClubMembers
    C_Club.GetClubMembers = function(...) scans = scans + 1 return ids(...) end
    local function reads(n) scans = 0 for _ = 1, n do Roster.Update() end return scans end
    local members = WoW.guild.members
    local function prof(name) local r = Roster.Lookup(name) return r and r.profs and r.profs[1].name end
    WoW.advance(CLUB_GAP + 1)
    members[3].prof1 = { 171, "Alchimie" }
    eq(reads(5), 1, "five reads in a row: one scan of the club")
    eq(prof("Kira Orage"), "Alchimie", "  the professions on the rows")
    local kept = Roster.Lookup("Kira Orage").profs
    members[3].prof1 = { 164, "Forge" }
    eq(reads(3), 0, "  none before the gap")
    eq(prof("Kira Orage"), "Alchimie", "  the last ones kept")
    members[3].level = 59
    Roster.Update()
    check(Roster.Lookup("Kira Orage").profs == kept, "  on a row that changed too")
    WoW.advance(CLUB_GAP + 1)
    eq(reads(2), 1, "  one after it")
    eq(prof("Kira Orage"), "Forge", "  and the new profession shows")
    members[3].prof1 = nil
    WoW.advance(CLUB_GAP + 1)
    Roster.Update()
    eq(prof("Kira Orage"), nil, "  dropped: none")

    -- Someone joins as someone leaves: as many members, scanned at once.
    local gone = members[4]
    members[4] = member("Nils Corbeau", 5, "Player-1-00000077")
    members[4].prof1 = { 197, "Couture" }
    eq(reads(3), 1, "a member replaced by another, the count the same: one scan at once")
    eq(prof("Nils Corbeau"), "Couture", "  with the new one's professions")
    members[4] = gone
    eq(reads(3), 1, "  and one for someone who comes back")
    members[1], members[4] = members[4], members[1]
    eq(reads(2), 0, "  none for another order")
    members[1], members[4] = members[4], members[1]

    -- A login before the club is there, or a member it can't read yet.
    WoW.noClub = true
    WoW.advance(CLUB_GAP + 1)
    Roster.Update()
    WoW.noClub = nil
    eq(reads(3), 1, "no club at the last scan: scanned at the next read, then the gap")
    local info, hole = C_Club.GetMemberInfo, true
    C_Club.GetMemberInfo = function(id, i) if not (hole and i == 2) then return info(id, i) end end
    WoW.advance(CLUB_GAP + 1)
    eq(reads(3), 3, "a member the club can't read: scanned at each read")
    hole = false
    eq(reads(3), 1, "  until everyone is read")
    C_Club.GetMemberInfo = info
    -- The club shorter than the roster: still filling, or a join it lists late.
    local short = true
    local counted = C_Club.GetClubMembers
    C_Club.GetClubMembers = function(...)
        local list = counted(...)
        if short then table.remove(list) end
        return list
    end
    WoW.advance(CLUB_GAP + 1)
    eq(reads(3), 3, "a member the club doesn't list: scanned at each read")
    -- The roster itself is read once a member, a scan or not (Codex on #328).
    local function infos()
        local n, real = 0, GetGuildRosterInfo
        GetGuildRosterInfo = function(...) n = n + 1 return real(...) end
        Roster.Update()
        GetGuildRosterInfo = real
        return n
    end
    eq(infos(), (GetNumGuildMembers()), "  each member read once, a scan with it")
    short = false
    eq(reads(3), 1, "  until it does")
    eq(infos(), (GetNumGuildMembers()), "  and once without a scan")
    -- A scan that changes only a profession: a new row, never the old one written.
    do
        local old = Roster.Lookup("Kira Orage")
        local had = members[3].prof1
        members[3].prof1 = { 164, "Forge" }
        WoW.advance(CLUB_GAP + 1)
        Roster.Update()
        eq(prof("Kira Orage"), "Forge", "a profession alone: shown")
        check(Roster.Lookup("Kira Orage") ~= old and (old.profs == nil or old.profs[1].name ~= "Forge"),
            "  in a new row, the old one untouched")
        members[3].prof1 = had
        WoW.advance(CLUB_GAP + 1)
        Roster.Update()
    end
    C_Club.GetClubMembers = counted
    -- One secret field: that profession is missing, so the scan isn't whole.
    members[3].prof1 = { 171, WoW.MarkSecret("Alchimie (cachée)") }
    WoW.advance(CLUB_GAP + 1)
    eq(reads(3), 3, "a secret profession: scanned at each read")
    members[3].prof1 = { 171, "Alchimie" }
    eq(reads(3), 1, "  until it reads")
    eq(prof("Kira Orage"), "Alchimie", "  and shows at once")
    -- Nothing else reads with GuildSpy loaded: the end of combat does (Astra's F1).
    members[3].prof1 = { 171, WoW.MarkSecret("Alchimie (encore cachée)") }
    WoW.advance(CLUB_GAP + 1)
    Roster.Update()
    eq(prof("Kira Orage"), nil, "a secret profession in a fight")
    members[3].prof1 = { 171, "Alchimie" }
    WoW.fire("PLAYER_REGEN_ENABLED")
    WoW.advance(1)
    eq(prof("Kira Orage"), "Alchimie", "  read again as it ends, with no roster event")
    members[3].race = WoW.MarkSecret(4343, "race")
    WoW.advance(CLUB_GAP + 1)
    eq(reads(2), 2, "  a secret race too")
    members[3].race, members[3].prof1 = nil, nil
    Roster.Update()
    WoW.advance(CLUB_GAP + 1)
    WoW.clubSecret = "list"
    eq(reads(3), 3, "secret: tried at each read")
    WoW.clubSecret = nil
    eq(reads(3), 1, "  until it isn't")

    local home = WoW.guild.name
    WoW.guild.name = "Autre Guilde"
    eq(reads(2), 0, "another guild: never")
    WoW.guild.name = home
    eq(reads(2), 1, "  back: at once")
    C_Club.GetClubMembers, members[3].level = ids, 60
    Roster.CLUB_GAP = 0
    WoW.loadedAddOns.GuildSpy = nil
    Roster.Update()
end

-- #89: a read that changed nothing says "same": the rows (their very tables)
-- and the model are the last read's, and its time moves on. In a big guild
-- the roster event comes every few seconds, mostly with nothing new.
local function notices(fn)
    seen = {}
    fn()
    return table.concat(seen, ",")
end
local m = WoW.guild.members
m[2].prof1 = { 182, "Herboristerie" }
Roster.Update()
local model89, _, at89 = Roster.Model()
local leia = Roster.ByGuid("Player-1-00000002")
WoW.epoch = WoW.epoch + 120
eq(notices(Roster.Update), "same", "a read that changed nothing: \"same\"")
check(Roster.Model() == model89, "  the same model")
check(Roster.ByGuid("Player-1-00000002") == leia, "  the same row, its professions read again but equal")
eq(select(3, Roster.Model()), at89 + 120, "  the read's time moves on (the footer's age)")
m[1], m[4] = m[4], m[1]
eq(notices(Roster.Update), "same", "the client's order changed, nothing else: \"same\"")
check(Roster.Model() == model89, "  the same model")
m[1], m[4] = m[4], m[1]
Roster.Update()
-- Presence (online, zone): "rows", the model patched, not rebuilt.
local kira = Roster.ByGuid("Player-1-00000003")
m[3].online = true
eq(notices(Roster.Update), "rows", "a member logs in: \"rows\"")
check(Roster.Model() == model89, "  the model kept")
check(model89.personOf["Player-1-00000003"].main.online, "  online in it")
check(Roster.ByGuid("Player-1-00000003") ~= kira and Roster.ByGuid("Player-1-00000003").online,
    "  a new row, online (a row is never changed in place)")
check(Roster.ByGuid("Player-1-00000002") == leia, "  the others' rows kept")
m[4].zone = "Tanaris"
Roster.Update()
local alt89 = model89.personOf["Player-1-00000004"].alts[1]
eq(alt89.guid .. " " .. alt89.zone, "Player-1-00000004 Tanaris", "an alt changes zone: in the model too")
check(Roster.Model() == model89, "  the same model")
m[3].online, m[4].zone = false, "Orgrimmar"
Roster.Update()
check(not model89.personOf["Player-1-00000003"].main.online, "  logged off again: offline in it")
local leiaProfs = Roster.ByGuid("Player-1-00000002").profs
m[2].zone = "Darnassus"
Roster.Update()
check(leiaProfs ~= nil and Roster.ByGuid("Player-1-00000002").profs == leiaProfs, "  a new row keeps the equal professions list")
m[2].zone = "Orgrimmar"
Roster.Update()
-- Anything else: a new model.
local function rebuilt(label, change, undo)
    local before = Roster.Model()
    change()
    local said = notices(Roster.Update)
    check(said == "rows" and Roster.Model() ~= before, label)
    undo()
    Roster.Update()
end
rebuilt("a level: a new model", function() m[2].level = 59 end, function() m[2].level = 60 end)
rebuilt("  a note", function() m[2].note = "Parse Bleu" end, function() m[2].note = "Parse Orange" end)
rebuilt("  a rank", function() m[2].rank = 3 end, function() m[2].rank = 2 end)
rebuilt("  a class", function() m[2].class, m[2].className = "MAGE", "Mage" end,
    function() m[2].class, m[2].className = "WARRIOR", "Guerrier" end)
rebuilt("  a name", function() m[2].name = "Leia Meneuse" end, function() m[2].name = "Leia Lead" end)
rebuilt("  a profession", function() m[2].prof1 = { 186, "Minage" } end, function() m[2].prof1 = { 182, "Herboristerie" } end)
rebuilt("  a profession more", function() m[2].prof2 = { 186, "Minage" } end, function() m[2].prof2 = nil end)
rebuilt("  a race", function() m[2].race = 1 end, function() m[2].race = nil end)
rebuilt("  a join", function() table.insert(m, member("Noé Carde", 5, "Player-1-00000006")) end,
    function() table.remove(m) end)
local gone
rebuilt("  a leave", function() gone = table.remove(m) end, function() table.insert(m, gone) end)
rebuilt("  one leaves as another joins", function() gone = m[4]; m[4] = member("Noé Carde", 5, "Player-1-00000006") end,
    function() m[4] = gone end)
-- Why a read isn't complete: a change when it changes, "same" while it holds.
model89, _, at89 = Roster.Model()
m[2].guid = nil
eq(notices(Roster.Update), "rows", "a read incomplete: \"rows\"")
WoW.epoch = WoW.epoch + 60
eq(notices(Roster.Update), "same", "  incomplete again, nothing new: \"same\"")
eq(select(3, Roster.Model()), at89, "  the last complete read's time kept")
m[2].guid = "Player-1-00000002"
eq(notices(Roster.Update), "rows", "  complete again: \"rows\"")
-- The same valid rows, complete now (the unfilled row was someone leaving).
m[2].guid = nil
Roster.Update()
local leaving = table.remove(m, 2)
eq(notices(Roster.Update), "rows", "the same valid rows, complete now: \"rows\"")
eq(Roster.Model().personOf["Player-1-00000002"], nil, "  the model without the one who left")
leaving.guid = "Player-1-00000002"
table.insert(m, 2, leaving)
Roster.Update()
-- Another guild: told once.
WoW.guild.name = "Autre Guilde"
eq(notices(Roster.Update), "guild,rows", "another guild: told once")
eq(notices(Roster.Update), "same", "  then \"same\"")
WoW.guild.name = "Parse Partout"
eq(notices(Roster.Update), "guild,rows", "back: told")

-- #5 (Codex on #182): a roster rebuild in combat keeps the households the
-- directory shows; newer ones wait for the end of combat, also when they
-- reached the rebuild before any Relink did.
do
    local LEIA, ALINE = "Player-1-00000002", "Player-1-0000A11E"
    local function hh(main) return { list = { { main = main, members = { LEIA, ALINE } } }, isolated = {}, sig = main } end
    local realAlts, cur = PP.AltsLive, hh(LEIA)
    PP.AltsLive = { Links = function() return cur end }
    Roster.Relink()
    eq(Roster.Model().personOf[ALINE].main.guid, LEIA, "households: Leia's, out of combat at once")
    WoW.combat = true
    cur = hh(ALINE)
    m[2].level = 59
    Roster.Update()
    eq(Roster.Model().personOf[ALINE].main.guid, LEIA, "  a roster change in combat: still the households shown")
    WoW.combat = false
    WoW.fire("PLAYER_REGEN_ENABLED")
    eq(Roster.Model().personOf[ALINE].main.guid, ALINE, "  combat over: the new ones")
    m[2].level = 60
    PP.AltsLive, cur = realAlts, nil
    Roster.Update()
    Roster.Relink()
end

-- #89's measure in the stub client: a guild of 443, its model built as the
-- Annuaire does. Without the guild club, a read that changed nothing, or
-- only presence, allocates a fraction of one that changed a note (the model
-- built again). The club's own tables, one per member and read (as in game),
-- are another matter: reported with it, not checked.
local big = guild()
big.members = {}
for i = 1, 443 do
    big.members[i] = member(("Perso%d Essai"):format(i), i % 6, ("Player-1-%08X"):format(0x10000 + i),
        { online = i % 3 == 0, note = i % 5 == 0 and ("Main: Perso%d Essai"):format(i - 1) or "",
          prof1 = { 171, "Alchimie" } })
end
WoW.guild = big
Roster.Update()
Roster.Model()
local function cost(change)
    if change then change() end
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    Roster.Update()
    Roster.Model()
    local kb = collectgarbage("count") - before
    collectgarbage("restart")
    return kb
end
local function note7() big.members[7].note = big.members[7].note == "" and "Parse Bleu" or "" end
local function online9() big.members[9].online = not big.members[9].online end
local function measure()
    cost(); cost(note7); cost(online9)                        -- each path once, warm
    return cost(), cost(online9), cost(note7)
end
local function report(label, idle, presence, changed)
    io.write(("  (443 members, %s: nothing changed %.0f KB, a login %.0f KB, a note %.0f KB)\n")
        :format(label, idle, presence, changed))
end
report("the club read", measure())
WoW.noClub = true
local idle, presence, changed = measure()
report("no club", idle, presence, changed)
check(idle * 5 < changed, "a read that changed nothing allocates a fraction of one that rebuilds")
check(presence * 5 < changed, "  a login too (the model patched)")
WoW.noClub = nil

C_GuildInfo.GuildRoster = realRoster
done("test_roster")
