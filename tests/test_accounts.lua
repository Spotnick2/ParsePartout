-- The guild's account count (#27), from the server's reply to GuildInfo():
-- asked quietly each time the directory shows (at most every GAP seconds),
-- again when someone joins or leaves while it's shown; our ask's two reply
-- lines hidden from every chat frame, once each, a /guildinfo the player
-- types read and left there. The footer: mains = accounts, alts = players -
-- accounts, the linked ones in brackets; before a reply, or while its players
-- aren't the roster's characters, the linked alts alone. The client is French.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

-- The chat frames' message filters, and the reply's two lines as the client
-- writes them (enUS; the French template is checked in game).
local filters = {}
ChatFrameUtil = { AddMessageEventFilter = function(event, fn) filters[#filters + 1] = { event, fn } end }
GUILD_INFO_TEMPLATE = "Guild created %1$d-%2$d-%3$d, %4$d players, %5$d accounts"
CHAT_GUILD_SEND = "Guild: "

-- Invented members: a main and its linked alt, two mains, an alt no note links.
local n = 0
local function member(name, rank, note)
    n = n + 1
    return { name = name, rank = rank, level = 60, class = "WARRIOR", note = note or "", online = true,
             guid = string.format("Player-1-%08X", 0x900 + n) }
end
WoW.guild.ranks = { "Guild Master", "Conclave", "Officier", "Core Lead", "Raider", "Member", "Initiate" }
WoW.guild.members = {
    member("Aline Dubois", 5),
    member("Bram Tilleul", 4, "Parse Bleu"),
    member("Bram Second", 5, "Main: Bram Tilleul"),
    member("Cora Vallon", 5),
    member("Dino Pré", 5),
}

-- The server: two system lines a moment after the ask (none when `silent`).
-- Two chat frames show system lines, and the client runs the filters once per
-- frame: `chat` is what the frames show (a line in both counts twice).
local FRAMES = 2
local asks, chat, server, typing = 0, {}, { players = 5, accounts = 3 }, nil
local function system(line)
    for _ = 1, FRAMES do
        local hidden = false
        for _, f in ipairs(filters) do
            if f[1] == "CHAT_MSG_SYSTEM" and f[2](nil, "CHAT_MSG_SYSTEM", line) then hidden = true end
        end
        if not hidden then chat[#chat + 1] = line end
    end
    WoW.fire("CHAT_MSG_SYSTEM", line)
end
local function reply()
    system("Guild: Parse Partout")
    system(("Guild created 11-4-2026, %d players, %d accounts"):format(server.players, server.accounts))
end
GuildInfo = function()
    if not typing then asks = asks + 1 end
    if not server.silent then C_Timer.After(0.3, reply) end
end
-- The player's /guildinfo: the slash command calls the global GuildInfo.
local function typed()
    typing = true
    GuildInfo()
    typing = nil
end

local PP = loadAddon()
local A = PP.Accounts
PP.Roster.Update()
WoW.advance(2)
local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function footer() return plain(PP.Annuaire.Panel().footer:GetText()) end
local function show() SlashCmdList.PARSEPARTOUT("") end

-- The pure part: the template's own order, whatever it is.
eq(select(2, A.Parse("Guild created 11-4-2026, 426 players, 320 accounts", GUILD_INFO_TEMPLATE)), 320,
   "Parse: the accounts, the template's 5th argument")
eq(A.Parse("Guild created 11-4-2026, 426 players, 320 accounts", GUILD_INFO_TEMPLATE), 426, "  the players, its 4th")
local players, accounts = A.Parse("Guilde (créée le 2026.11.4) : 320 comptes pour 426 joueurs",
                                  "Guilde (créée le %3$d.%2$d.%1$d) : %5$d comptes pour %4$d joueurs")
eq(tostring(players) .. "/" .. tostring(accounts), "426/320", "  another order, magic characters in the text")
eq(A.Parse("Guild created 11-4-2026, 426 players, 320 accounts", "Guild created %d-%d-%d, %d players, %d accounts"), 426,
   "  plain %d")
check(A.Parse("Guild: Parse Partout", GUILD_INFO_TEMPLATE) == nil, "  any other line: nil")
check(A.Parse("Guild created 11-4-2026, 426 players, 320 accounts and more", GUILD_INFO_TEMPLATE) == nil, "  the whole line only")

-- Nothing asked before the directory shows; the footer without a reply.
eq(asks, 0, "nothing asked before the directory shows")
show()
eq(asks, 1, "showing the directory asks the server")
eq(footer(), "Personnages : 5 · Alts reliés : 1", "  before the reply: the linked alts alone")
WoW.advance(0.3)
eq(#chat, 0, "  our ask's two lines: hidden from both chat frames")
eq(footer(), "Personnages : 5 · Mains : 3 · Alts : 2 (1 relié)", "  the reply: mains = accounts, alts = players - accounts")

-- The player's /guildinfo right after, within our window (Codex, #28): our
-- ask's reply is already hidden, so this one stays.
WoW.advance(0.5)
reply()
eq(#chat, 2 * FRAMES, "a /guildinfo typed within our window, after our reply: left in chat")
chat = {}

-- Shown again within the gap, the numbers right: not asked, nothing queued.
PP.Window.Hide()
WoW.advance(1)
show()
eq(asks, 1, "shown again within " .. A.GAP .. " s, the numbers right: not asked again")
PP.Window.Hide()
WoW.advance(A.GAP)
eq(asks, 1, "  nor when the gap ends")
show()
eq(asks, 2, "shown after the gap: asked again")
WoW.advance(0.3)
eq(#chat, 0, "  hidden again")

-- An ask the server doesn't answer: past our window, the player's own
-- /guildinfo is read, and left in chat.
PP.Window.Hide()
WoW.advance(A.GAP)
server.silent = true
show()
server.silent = nil
eq(asks, 3, "(an ask the server doesn't answer)")
WoW.advance(A.WINDOW + 1)
server.accounts = 4
reply()
eq(#chat, 2 * FRAMES, "past our window: a /guildinfo the player types is left in chat")
eq(footer(), "Personnages : 5 · Mains : 4 · Alts : 1 (1 relié)", "  and read")
chat = {}
server.accounts = 3

-- Someone joins while the directory is shown: asked again, once the gap allows.
table.insert(WoW.guild.members, member("Eli Sorbier", 5, "Main: Aline Dubois"))
server.players = 6
WoW.advance(A.GAP)
PP.Roster.Update()
eq(asks, 4, "a join while shown: asked again")
WoW.advance(0.3)
eq(footer(), "Personnages : 6 · Mains : 3 · Alts : 3 (2 reliés)", "  the new numbers")
-- And leaves right after: the gap holds the ask back, then makes it.
table.remove(WoW.guild.members)
server.players = 5
WoW.advance(1)
PP.Roster.Update()
eq(asks, 4, "a /gquit within the gap: held back")
WoW.advance(A.GAP)
eq(asks, 5, "  then asked when the gap ends")
WoW.advance(0.3)
eq(footer(), "Personnages : 5 · Mains : 3 · Alts : 2 (1 relié)", "  the numbers follow")
eq(#chat, 0, "  nothing in chat")

-- A read that changes nothing: no ask. An incomplete one (offline members
-- missing) says nothing of who left: no ask either, nor once it's complete.
WoW.advance(A.GAP)
PP.Roster.Update()
eq(asks, 5, "a read with the same members: no ask")
WoW.guild.members[4].online = false
WoW.guild.hideOffline = true
PP.Roster.Update()
WoW.advance(A.GAP)
eq(asks, 5, "an incomplete read: no ask")
WoW.guild.hideOffline = nil
WoW.guild.members[4].online = true
PP.Roster.Update()
WoW.advance(A.GAP)
eq(asks, 5, "  nor the complete one after it")
-- Hidden: a join waits for the next show.
PP.Window.Hide()
table.insert(WoW.guild.members, member("Fay Lunel", 5))
server.players = 6
PP.Roster.Update()
WoW.advance(A.GAP)
eq(asks, 5, "a join while hidden: no ask")
show()
eq(asks, 6, "  the next show asks")
WoW.advance(0.3)

-- A join while it's closed, and it opens again within the gap (Codex, #28):
-- the numbers no longer count the roster, so the footer shows the linked alts
-- alone, and the ask is made when the gap ends.
PP.Window.Hide()
table.insert(WoW.guild.members, member("Gil Morand", 5))
server.players = 7
PP.Roster.Update()
WoW.advance(1)
show()
eq(asks, 6, "a join while closed, shown again within the gap: held back")
eq(footer(), "Personnages : 7 · Alts reliés : 1", "  meanwhile the footer: the linked alts alone")
WoW.advance(A.GAP)
eq(asks, 7, "  asked when the gap ends")
WoW.advance(0.3)
eq(footer(), "Personnages : 7 · Mains : 3 · Alts : 4 (1 relié)", "  then the new numbers")
eq(#chat, 0, "  nothing in chat")
PP.Window.Hide()

-- The player's /guildinfo while our reply is still to come (Codex, #28):
-- nothing more is hidden, so theirs shows, and ours with it.
WoW.advance(A.GAP)
show()
typed()
WoW.advance(0.3)
eq(asks, 8, "(our ask, then the player's /guildinfo before its reply)")
eq(#chat, 2 * 2 * FRAMES, "typed while our reply is to come: both replies show")
chat = {}
PP.Window.Hide()
WoW.advance(A.GAP)
server.silent = true
show()
server.silent = nil
WoW.advance(1)
typed()
WoW.advance(0.3)
eq(asks, 9, "(an ask the server doesn't answer)")
eq(#chat, 2 * FRAMES, "  ours never answered, the player's within our window: it shows")
chat = {}
PP.Window.Hide()
-- Typed just before the directory shows (Codex, #28): the player's reply
-- may still be to come, and ours may never come, so nothing is hidden.
-- (Frames apart: a command typed, then a window opened.)
WoW.advance(A.GAP)
typed()
WoW.advance(0.1)
show()
WoW.advance(0.25)   -- the player's reply (the kit runs a timer at the advance's end)
WoW.advance(0.1)    -- then ours
eq(asks, 10, "(typed, then our ask)")
eq(#chat, 2 * 2 * FRAMES, "  typed just before the directory shows: nothing hidden, both replies show")
chat = {}
PP.Window.Hide()
WoW.advance(A.GAP)
typed()
WoW.advance(0.1)
server.silent = true
show()
server.silent = nil
WoW.advance(0.25)
WoW.advance(0.1)
eq(asks, 11, "(typed, then our ask, which the server doesn't answer)")
eq(#chat, 2 * FRAMES, "  the player's reply, their only one, shows")
chat = {}
PP.Window.Hide()
-- Typed longer than WINDOW before: its reply is in, ours is hidden again.
WoW.advance(A.GAP)
typed()
WoW.advance(A.WINDOW + 0.5)
show()
WoW.advance(0.3)
eq(asks, 12, "(typed, then our ask past the window)")
eq(#chat, 2 * FRAMES, "  typed past the window: the player's reply shows, ours is hidden")
chat = {}

-- One leaves as another joins between two reads, the count the same (Codex,
-- #28): the reply no longer counts the guild as it is.
table.remove(WoW.guild.members, 4)
table.insert(WoW.guild.members, member("Jade Morin", 5))
server.accounts = 2
WoW.advance(A.GAP)
PP.Roster.Update()
eq(asks, 13, "one leaves as another joins, the same count: asked again")
eq(footer(), "Personnages : 7 · Alts reliés : 1", "  meanwhile the footer: the linked alts alone")
WoW.advance(0.3)
eq(footer(), "Personnages : 7 · Mains : 2 · Alts : 5 (1 relié)", "  then the new numbers")
PP.Window.Hide()

-- In English.
PP.Settings.SetLanguage("en")
eq(plain(PP.Annuaire.StatsText({ chars = 7, mains = 6, alts = 22, unlinked = 3 })),
   "Characters: 7 · Mains: 2 · Alts: 5 (22 linked) · To link: 3", "in English, with a reply")
eq(plain(PP.Annuaire.StatsText({ chars = 426, mains = 404, alts = 22, unlinked = 3 })),
   "Characters: 426 · Linked alts: 22 · To link: 3", "  a reply that doesn't count these characters: the linked alts alone")
PP.Settings.SetLanguage("fr")

-- A secret line: neither read nor hidden, no error.
local secret = WoW.Secret("Guild created 11-4-2026, 7 players, 9 accounts")
check(not A._test.filter(nil, "CHAT_MSG_SYSTEM", secret), "a secret line: not hidden")
WoW.fire("CHAT_MSG_SYSTEM", secret)
eq(A.Current(7).accounts, 2, "  nor read")

-- A reply that still counts the roster before a join (#89): the numbers stay
-- out of date, and a read that changed nothing asks again once the gap
-- allows (Codex on #89's plan).
WoW.advance(A.GAP)
show()
WoW.advance(0.3)
local asked = asks
table.insert(WoW.guild.members, member("Lina Ferrand", 5))
WoW.advance(A.GAP)
PP.Roster.Update()
eq(asks, asked + 1, "a join while shown: asked")
WoW.advance(0.3)
eq(footer(), "Personnages : 8 · Alts reliés : 1", "  its reply still counting 7 players: the linked alts alone")
server.players = 8
WoW.advance(A.GAP)
PP.Roster.Update()
eq(asks, asked + 2, "  a read that changed nothing, the numbers out of date: asked again")
WoW.advance(0.3)
eq(footer(), "Personnages : 8 · Mains : 2 · Alts : 6 (1 relié)", "  then the right numbers")
PP.Window.Hide()

-- Another guild: nothing kept, nothing asked.
WoW.guild.name = "Autre Guilde"
PP.Roster.Update()
check(A.Current(7) == nil, "another guild: nothing kept")
WoW.advance(A.GAP)
check(not A.Ask(), "  nothing asked")
reply()
check(A.Current(7) == nil, "  a reply there isn't read")

done("test_accounts")
