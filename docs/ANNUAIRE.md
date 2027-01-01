# The Annuaire (#18): rules, protocol, in-game checklist

The guild directory answers three questions: who is this character's main, which raid team
they're on, who needs to update the addon. The player-facing description is the README; this is
the reference for the rules the code applies and how to check them in game. #18 summarises the
plan, which Codex reviewed to consensus (2026-12-02).

## Where the code is

| File | What |
|---|---|
| `Directory.lua` | pure: ranks, teams, note parsing, alt links, the model, `Flatten` (search, filters, counts) |
| `Version.lua` | pure: version parsing and comparison, the Guild Information marker, statuses, "À relancer" |
| `Wire.lua` | pure: the `PP1` message format (tab-separated, `%XX`-escaped, ≤ 255 bytes) |
| `Versions.lua` | pure protocol core of the version check, every client dependency injected |
| `Roster.lua` | reads the roster into rows, the complete-roster gate, lookups by name and GUID |
| `Comm.lua` | the prefix, ChatThrottleLib, receiving, the live version check and its saved reports |
| `Annuaire.lua` | the panel, shared by both hosts |
| `Drawers.lua` | Équipes and Versions, sliding outside the window or inside the guild tab |
| `GuildTab.lua` | the side tab in Blizzard's Guild & Communities window (GuildSpy's pattern) |
| `Window.lua` | the standalone window (`/pp`), a native `PortraitFrameTemplate` |

## Directory rules

- **Parse Partout only** (`Directory.GUILD_NAME`; `Roster.Home()`). In any other guild, or before
  the client knows the guild's name, the roster is neither requested nor read, the tab stays
  hidden, `/pp` prints why instead of opening, and no message resolves a sender, so nothing is
  answered or recorded. Leaving the guild closes the directory. Once the name is known to be
  Parse Partout, a fresh roster is requested.
- **Ranks**, by the roster's rank name (trimmed, spaces collapsed, case-insensitive, accents
  kept, `Directory.Lower`): `Guild Master`, `Conclave`, `Officier`, `Core Lead` lead; `Raider`
  raids; `Member` is a friend of the guild. Rank index 0 always leads, whatever its name. Any
  other rank goes to **Rangs non reconnus**, never mapped silently: a leader rank authorizes the
  version check, so `Côre Lead` is not `Core Lead` (only search and alt notes fold accents).
- **Teams**: a note names a team when exactly one distinct team word (`gris`, `orange`, `bleu`,
  `mauve`, `noir`, `vert`) is among its words. **Parse Rouge** (#114, 2026-12-08) merged into
  Parse Vert (#159, 2026-12-16): `rouge` is a **retired** team word (`RETIRED_TEAMS`). It names
  no team, so a note still saying Rouge leaves its raider without one until an officer changes
  the note to Vert (the owner's call), never Vert. For the links it still reads as a new word
  (Codex on #160): a "Parse Rouge" label is no link, and a note with it links only by a whole
  name, so "Rouge - Tank" is never a guess at a Rex Rouge. A raid lead's saved pick of `rouge`
  falls back to the picker. A note of team words alone with two teams names none, a new word among them or not
  ("Orange/Bleu", "Orange - Bleu"; Codex on #115), unless it is read as a member's name. Punctuation, UTF-8 dashes and quotes split words; case and
  accents are dropped (`Directory.Fold`). `Orangeade`, `Noirâtre` and `Parse Orange/Bleu` name
  none. **Parse Vert** (#146, 2026-12-15), the last team, after Parse Noir, in the parse
  green #1eff00. `vert` was a v1.0.0 team word (Parse Orange's name until #37), so it reads as
  `bleu` does, not as the new words: "Rex Vert" is the team even beside a Rex Vert. From #37
  (2026-12-02) to #146 `vert` named Parse Orange, and a choice saved for `vert` moved to
  `orange` (`Directory.OLD_TEAMS`, gone with #146: the officers had changed every note to Orange).
- **A renamed team's new word** (`orange`) was an ordinary word in v1.0.0, maybe part of a
  member's name. The contract (Codex, #38, agreed over two plan rounds): every word but `orange`
  reads exactly as v1.0.0 read it (`vert` naming Parse Vert since #146). `orange` is a team word only in
  two places:
  - a `Parse Orange` label: `parse` right before it, also across punctuation (`Parse—Orange`), but
    not across a word (`Parse de Orange`);
  - a loose note with none of v1.0.0's team words whose first two words aren't a member's whole
    name (`Orange`, `Orange - Tank`, `Rex Orange` beside only a Rex Oak).

  Everywhere else, `orange` is a name word, as in v1.0.0. That covers explicit links (`Main: Mila
  Orange`, `Alt de Orange T`), a loose note that is a whole name (`Rex Orange heal`, which gives
  no team), and a note with one of v1.0.0's team words (`Mila Orange Bleu` is Parse Bleu).
  `Directory.NoteTeam` settles each character's team once (`c.noteTeam`). Grouping and the pair
  tiebreak both read it.

  Two changes from v1.0.0 are accepted: a loose Orange note links only on a whole name (`Rex
  Orange` beside only a Rex Oak is Parse Orange), and a loose note with the label links nothing
  (`Rex — Parse Orange`). A differential check against v1.0.0's parser found no difference on
  60,000 random rosters whose notes lack `orange` (scratch script, not kept).
- **The addon's households** (#5, `docs/ALTS.md` section 3) come before any note: their
  characters are locked, a note naming one links to its household's main, and the tooltip says
  « Lien confirmé par l'addon ». The rules below are for everyone else, unchanged.
- **Alt links** come first, read from notes as members write them (the owner, 2026-12-02: "wing
  it" until officers have tools; this replaces the plan's "never a guess"). `Directory.LinkOf`:
  - `Main: X` (a colon) and `Alt de X`, `Alt of X`, `Alt d'X`, `Reroll de X`: explicit; the
    character is X's alt. X naming no one, two or more, or the character itself puts it in
    **Alts à relier** (`missing`, `ambiguous`, `self`).
  - `Alt X`, `Alt: X`, or a note that is only words (not a team note): loose. It links only
    when it names exactly one character, the higher rank being the main (a Raider's note naming
    an Initiate makes the Initiate the alt); otherwise it stays a plain note, never flagged
    (`Dorvin`, a name from another game).
  - X is the note's first word after the keyword, without articles, link words and v1.0.0's team
    words, and maybe the next: in order, a whole name, the character's own included (beside a Mila
    Saugeline, `Main: Mila Sauge` is Mila Sauge, and a self-link when she wrote it: Codex, #21);
    a first name plus the start of its surname (`Lucinda S`); a whole first name or surname
    (`Karuzo`, `Ventebrune`); after an explicit
    keyword only, the start of either, 4 letters or more (`Alt de Orval`). The name must lead:
    `Ami de Karuzo` links nothing.
  - A link to an alt goes on to that alt's main; two characters naming each other: the higher
    rank, then the higher level, then a team note, then the name is the main.
  - Every link but a whole name after `Main:` or `Alt de` is a guess (`c.linkGuess`); the alt's
    tooltip says "Lien deviné d'après les notes".
- A **person** is a main and its linked alts. Only the main's rank and note count. A leader goes
  to **Direction** (by rank index, then name); its team note makes it that team's
  **Encadrement** in the drawer, not a raider. A raider with a team goes to the team, one without
  to **Raideurs sans équipe**. A friend goes to **Amis de la guilde**, even with a team note.
- **Complete roster only**: a positive member count, that many rows, each with a name, a rank name
  and a `Player-` GUID, all distinct. The rows decide, never a setting: Blizzard's "Show offline
  members" box writes the `communitiesShowOffline` CVar and only filters Blizzard's own list
  (`CommunitiesMemberList.lua:574-582`); the legacy `GetGuildRosterShowOffline()` flag only names
  the cause when rows are missing. Otherwise the panel keeps the last complete list of this
  session for the same guild, labelled with why and when, or a notice. A guild change discards it.
- **"Afficher les mains"** (`showMains`, on by default; the filters' row and the options page
  are the same setting): a person's main, then its alts under a "└" with their online dot on the
  class icon. The alts being played stay in that nest, folded or not: they say where the person
  is (the owner's mockup, #21). The chevron folds all the others, whatever the filters: they pick
  persons, and unfolding one shows its whole family, offline alts in grey. A main whose alt is
  online shows online (its dot, its class colour), with no zone of its own: the alt's row has it. Off: one row per character (`kind = "char"`), by name,
  in its person's section; the filters and the search then pick characters.
- **Rows**, one line each, under column headers (Niv., Personnage, Rang · Équipe, Zone, Métiers,
  the roster's `WhoFrame-ColumnTabs` art): the level, the class icon, the name in its class colour
  (no written class: the tooltip spells it), then, for a person's main only, a leader's rank and
  short team name (a dark team's in a lighter colour, `Directory.TEAMS` `text`), an unmapped
  rank, or why an alt isn't linked; the zone; the two professions. All at the same x on every row
  (an alt's indent only shortens its name, `Annuaire.Columns`). A narrow list (the inside drawer
  open) drops the rank and profession columns: the tooltip has both. Each row's tooltip is its
  own character's: the main's on a person's row (its alts, where it plays), an alt's on the alt's
  (its main, whether the link is a guess), professions on both. Its level line is the level, the
  race and the class, the client's names in its order ("60 Humain Paladin", #73): the race is the
  guild club's `race` id named by `C_CreatureInfo.GetRaceInfo`, read with the professions and kept
  like them while the club is secret; none read, the line is "60 Paladin". Under the online filter, a header
  counts the players online ("N joueurs en ligne", nothing for none).
- **Sorting** (#43): Niv., Personnage, Rang · Équipe and Zone are buttons (the roster's header
  highlight); Métiers isn't (two professions have no one order). A click sorts every section but
  the Direction by that column, in its first order (`Directory.SORTS`: level and rank highest
  first, name and zone A to Z); a click on the column already sorted reverses it. The realm
  list's `UI-SortArrow` after the header's text shows it: as drawn for a descending order,
  flipped for an ascending one. Without a choice the list is by name, A to Z, and the arrow is
  on Personnage. The **Direction keeps its rank order** whatever the sort (the owner, #43); with
  the mains unticked its characters stay by name. A person sorts by what its row shows: its
  main's level, name and rank, and for the zone the one its rows show: the main's, or, when it
  plays an alt (`Directory.ActiveAlt`; its own row then has no zone), the first alt online in
  its nest, which the filters let through; none there (the level filter drops it), no zone (Codex,
  #44). Its alts stay under it, each group (the ones played now, then the others)
  sorted by the same column, except under a rank sort (an alt shows no rank: by name). With the
  mains unticked, each character by its own value. Zones compare folded (accents, case), and a
  character without one comes last either way. Ties go by name, A to Z, then GUID, so the order
  holds from one read to the next. Saved in `ParsePartoutDB.annuaire` (`sort`, `desc`) only when
  it isn't the default; an unknown saved column reads as the default. The header's tooltip says
  what a click does and the Direction's own order: by rank, or by name with the mains unticked.
- **Professions** come from the guild club's member info (`API.ClubProfessions`:
  `profession1ID/Name`, `profession2ID/Name`), read with the roster, for every member, offline
  ones too; GuildSpy measured it (its `docs/FOREVER-PROBE.md` 9 and 13-17). No skill level
  (`C_Club` says 1 for everyone) and no recipes. The names are the client's; the icons are the
  classic ones by skill line (GuildSpy's table). The club lists them as they were learned;
  `Directory.Build` puts crafting first and gathering (Herbalism, Mining, Skinning) second, then
  by name, so each column mostly reads one way. Two cells at the end of the grid: icons only,
  and their names too from `Annuaire.PROF_WIDE` (760, the maximized window).
  **In combat in an instance the club is secret** (Bugsy on 71139, #46): `GetClubMembers`
  returns a secret table, which keeps its type, so a `type()` check lets it through and `ipairs`
  throws. `API.ClubProfessions` tests `API.IsSecret` on the list and each member's info and
  returns nil (unreadable now, not "no club"); `Roster.ReadClient` then keeps the last read's
  professions, forgotten on a guild change. Nothing else would read them again (a roster request
  may fire no event; with GuildSpy loaded, no poll), so after such a read the end of combat
  (`PLAYER_REGEN_ENABLED`) or any restriction going `Inactive` (`ADDON_RESTRICTION_STATE_CHANGED`;
  which type hides the club isn't measured) queues one read (Codex, #47). The right-click menu's club data
  (`clubMemberData`) is nil there too: the chat name's menu opens instead.
  **The club is scanned about once a minute, not at every roster read** (#93: a whole read threw
  away ~1.2 MB in a guild of 443, every ~7 s, the club's table per member in it; its own share isn't measured): `Roster.CLUB_GAP` s after the last one, at once for a
  member the last scan didn't have (a join, or the club listing fewer than the roster), and at the
  next read after a scan that was secret, in part too, or didn't read everyone (a login). Between two
  scans the last professions and races stand, so a profession learned or dropped shows at the first
  roster read after the gap: usually about a minute, as reads come every few seconds in a big guild;
  up to two with no roster event, and longer with GuildSpy loaded and none (its poll replaces ours).
  A secret field counts as a secret scan: the end of combat reads it again.
- **Open sections** are saved as the player leaves them, open or closed
  (`ParsePartoutDB.annuaire.expanded`), and win over the first-open default: only the player's own
  team open (their main's when they play an alt, a leader's team note too). Persons opened are
  saved by the main's GUID (`.people`), forgotten when they leave the guild (on a complete read).
  A search never writes either.
- **Right-click** opens Blizzard's own member menu, as the roster does (`COMMUNITIES_GUILD_MEMBER`
  with the guild club's data, `CommunitiesMemberList.lua:723-756`; the chat name's `FRIEND` menu
  when the club can't be read), on the row's character; for a main shown online through its
  alt, that alt's. `Annuaire.Menu` opens it wherever else a guildmate is listed: the Équipes and
  Versions drawers, the Armory sheet's header, the crafters' drawer, the raid invites. The raid
  panels keep their right-click to hide.
- **Filters**: a character passes when it meets every ticked filter (online; level = the client's
  cap). A person shows when one of its characters passes. Header counts are online persons over
  all persons, after the level filter but not the online one. Search is literal, on names (main
  or alt) and profession names, both folded (accents and case ignored); it matches characters
  that pass the filters, and the main of a person listed through an alt (its row is shown: an
  offline main found under "Joueurs en ligne", seen in game). An alt the filters drop never
  reveals itself. An alt match shows its main with that alt open, without changing the saved
  expansion.
  - **"Mon niveau ±5"** (#170, `.near`): characters **online now** within `Annuaire.NEAR` levels of the
    one played, up to the cap (`NearRange`), the alt played and not its main. It implies online without
    ticking that box, works the same at the cap, and follows a level gained (`PLAYER_LEVEL_UP`). In the
    header counts it is a level filter. With four boxes, the level filter's label gives up its last word
    (`FILTER_CAP_SHORT`) when the search box would go under `SEARCH_MIN`.

The second view, the Aperçu (#294), has its own rules and checklist: `docs/APERCU.md`. The third, the raid
progress (#165): `docs/PROGRESS-TAB.md`.

## Version check

- **The target**: the first `Annuaire=x.y.z` or `ParsePartout=x.y.z` in the Guild Information
  text. `C_GuildInfo.GetInfoText` is restricted, so it is read only inside a click (opening
  Versions, "Vérifier"). A read with no marker clears the target. A blocked, secret or failing
  read keeps the last target, marked unverified, and nothing is judged until a read succeeds.
- **Asking** (leader ranks, or anyone on a dev build): `VQ <nonce>` on GUILD, at most every 30 s.
  The check starts only once the send succeeds (ChatThrottleLib's callback, or the raw result 0),
  with a snapshot of who is online. A new attempt replaces the previous check, even if it fails.
- **Answering** (every client): a `VQ` counts only on GUILD, from a sender who is exactly one
  roster member of a leader rank. Each client answers once per nonce, at most once per 30 s per
  asker and 8 a minute. It waits 0.5–8 s, rechecks the guild, the asker's rank and presence, then
  whispers `VR <nonce> <version>` to the sender's name as received.
- **Sending**: through ChatThrottleLib in our own queue (`Comm.QUEUE`). A message it queues
  leaves only if the player is still in the same guild then, else it is reported unsent (Codex,
  #21; `test_ctl.lua` runs the vendored v32, whose queued-message table this relies on).
- **Collecting**: a `VR` counts only by WHISPER, for the current nonce, once per GUID, until 15 s
  after the query left. Reports are saved by guild and GUID (`ParsePartoutDB.versions`), pruned
  after 60 days, 1000 at most.
- **Statuses**: an answer is **À jour** or **À mettre à jour** against a verified target, else
  **Version déclarée**. An online character from the snapshot that didn't answer is **Sans
  réponse**. Others show their **Dernière version connue**. **À relancer**: online and outdated or
  unanswered. "Not installed" is never claimed.
- **The hello** (#3, `Hello.lua`): every client says `HI <version> <flags>` on GUILD once a
  session (a `/reload` is a new one), a random 10-30 s after a loading screen, in Parse Partout,
  out of combat and chat lockdown; a loading screen restarts the wait (a guild learnt during it
  doesn't), a failed send is retried once a full minute later, a guild change owes another. A
  hello or answer ChatThrottleLib queued is asked again as it leaves (`Comm.Send`'s `still`):
  in combat, after a loading screen or with the switch off by then, it never does. Nor does any
  queued message once `Comm.Send` has reported it (its 10 s timeout): its sender may retry. Flags: `d` a dev build (`-Version` stamps a
  real number on one), `a` an answer. A hello counts only on GUILD, in the live home guild, from
  exactly one roster member; the same hello from the same sender within 60 s is heard once. It
  updates that member's report (the drawer's **Dernière version connue**; a dev build's shows as
  `dev`), never a check's answers, which keep their own time.
- **The notice**: once a session, when a hello names a stable release (no pre-release, not `d`)
  newer than ours, ours parsing (a plain `dev` build is never told). The setting `updateNotice`
  (on by default) is read when the line would print, in the communications' language.
- **One answerer**: a client on a stable release hearing an older login hello (not `a`, not `d`)
  waits 1-10 s for every older hello heard meanwhile. Any stable hello newer than an asker's
  version, ours included once sent, settles that asker; what is left gets one `HI ... a`, at most
  one a minute (an asker heard within it waits for its end), nothing in combat or lockdown. Best
  effort: two answers can cross.
- **The switch** (`hello`, "Partager la version de l'addon avec la guilde", on by default):
  off, no hello is sent, received, recorded or shown, and a pending hello or answer ends; on again,
  a hello is owed. The notice's own setting sits under it. The leadership's **Vérifier** isn't
  the hello's: a member with the switch off still answers it (`VQ` / `VR`, the version check,
  which predates the kill-switch rule; Codex on #70). The READMEs and the options' hint say so.
- **Dev builds**: `Tools\deploy.ps1` writes `## X-Dev: 1` into its copy of the TOC, and
  `-Version 0.2.0` stamps a test version. A dev build shows Versions to any rank. Other clients
  still answer only a leader rank, so a Member's dev check gets no answers.

## What the tests cover

`pwsh tests\run.ps1`, every new test mutation-checked:
- `test_directory.lua`: ranks, team words, alt links (the notes members write: `Alt de`, first
  names, surnames, starts, accents, loose notes, direction, chains, pairs), sections, `Flatten`
  (the nest of alts being played, search by name and profession, filters, counts, one row per
  character, the sort by each column and direction: ties, alts under their main, the zone of the
  alt played now, the Direction's rank order).
- `test_version.lua`, `test_versions.lua`: parsing, the marker, statuses, the wire format; the protocol on a fake
  GUILD/WHISPER network (ranks, nonces, throttles, floods, late and duplicate answers, a guild change).
- `test_alts.lua`: a main and its alt end to end, from `/pp` to the drawn rows (the owner's
  Karuzo Macphisto and Drakuza Memphisto): the online filter, Drakuza in Karuzo's nest folded or
  not, a search and back, the alt logging off (then behind the chevron), the menu's target, the
  mains off (Drakuza's own row), the own team open by default, choices kept across a reload.
- `test_ctl.lua`: a queued message and a guild change, on the vendored ChatThrottleLib.
- `test_roster.lua`: the complete-roster gate, the last complete read, lookups, another guild,
  the guild club's professions (order, duplicates, secrets, no club).
- `test_comm.lua`: ChatThrottleLib's callback and timeout, the raw fallback, refused sends,
  secrets, the prefix, our own echo, the target read, a check end to end on the stub client.
- `test_ui.lua`: the tab on a fake `CommunitiesFrame` that fails on any field write; with GuildSpy's
  tabs; hidden on mode change, window hide and club switch; the list, search, filters, the
  incomplete-roster notice; the sort (a header's click, a second reverses, the arrow, saved
  only when not the default, read back, its tooltip); both drawers inside and outside (left
  fallback); the window.
- `test_methods.lua`: every widget method the panel, drawers, tab and window call exists on the
  pinned build (mixin methods allowed with their source).

## In-game checklist

Deploy with `pwsh Tools\deploy.ps1` (add `-Probe` for the probe, `-Version 0.2.0` for a test
version), then `/console scriptErrors 1` and `/reload`, which loads the new texture
(`Media\Portrait.tga`) too. Bugsy catches the errors: read `!Bugsy.lua` after a `/reload`.

**One client**
- [ ] The **Annuaire** tab shows second, right under the Chat tab (#29): the Roster tab and every
  tab under it (GuildSpy's too) one slot down, nothing overlapping; only while the guild is
  selected; on a community it hides and the Roster tab goes back under Chat.
- [ ] With **EllesmereUI** and with **ElvUI** (their guild-window skins): ours second, at the same
  gap as their tabs, nothing overlapping; on a community, their layout as it was (#32).
- [ ] Clicking it shows the directory over the content; Blizzard's tab unchecks. Any Blizzard tab,
  and GuildSpy's tabs, hide it. Closing the window hides it.
- [ ] With the tab open: sort the roster, edit a note, change a rank (if allowed): nothing blocked,
  no taint error.
- [ ] `/pp` opens the window with the emblem as its portrait; Esc closes it; it moves and keeps
  its place.
- [ ] Sections, counts ("N joueurs en ligne" under the online filter), colours; the column
  headers over their columns.
- [ ] The sort (#43): the arrow on Personnage first. Click **Niv.**: each team by level, highest
  first, the arrow on Niv. **pointing down** (the arrow's art as drawn; if it points up, swap
  `ART.sortDown` and `ART.sortUp`); again: lowest first, pointing up. The Direction stays by
  rank. The headers light on hover (the highlight fits the 19 px bar), Métiers doesn't; the
  tooltip in French. Rang · Équipe and Zone, both ways; `/reload`: the sort kept; in the guild
  tab and the window alike. With the inside drawer open (narrow list): the arrow fits in Niv.
- [ ] Search an alt: its main opens with it. With "Joueurs en ligne", search an offline main
  playing an alt: found. Search a profession ("alchimie", "ingenierie"):
  the characters that have it. The search box's hint reads "Nom ou métier". Filters: online,
  level 60, both.
- [ ] Rows, one line each: no written class; long names whole in the guild tab, the window and
  the maximized window; a leader's rank and team in "Rang · Équipe" (Parse Noir readable); zones
  lined up, the drawer open and closed; with Équipes open inside the guild tab, no rank and no
  profession column.
- [ ] Professions: icons under "Métiers" in the guild tab and the window, crafting in the first
  column and gathering in the second, the names too in the
  maximized window; the right ones for a few members you know (Blizzard's roster has no column
  for them on Forever: ask, or check GuildSpy's Professions tab); greyed for offline rows; the
  tooltip names them.
- [ ] First open: only your team open. Open and close sections and persons, `/reload`: as you
  left them (a full client exit for the persistence test).
- [ ] Right-click a member: the game's menu; Whisper and Copy Character Name work, nothing in
  Bugsy (blocked or error). An officer: the rank and note entries too.
- [ ] "Afficher les mains" unticked: one row per character, no nest; the options page shows it
  unticked too; ticked again, the families come back.
- [ ] The window's maximize button: bigger, and back; kept after `/reload`.
- [ ] **Karuzo logged out, Drakuza logged in** (Drakuza's public note `Main: Karuzo Macphisto`):
  "Joueurs en ligne" ticked, Amis de la guilde opened: Karuzo with the green dot and no zone,
  Drakuza under her in the nest (level, Mage icon with its dot, Orgrimmar); Karuzo's arrow
  unfolds her other alts, grey, after Drakuza;
  hovering Karuzo: Karuzo's card, hovering Drakuza: hers ("Main : Karuzo Macphisto");
  right-click Karuzo or Drakuza: Drakuza's menu; search "Drakuza" with everything folded: the
  path opens, and folds back when cleared; "Afficher les mains" unticked: Drakuza's own row.
- [ ] Équipes: slides out on the right; with the window near the right edge, on the left. Inside
  the guild tab, it slides in and the list narrows. Closing keeps search and expansion.
- [ ] Blizzard's "Show offline members" unticked: the directory still lists everyone (the box
  only filters Blizzard's list). If it doesn't, that's the probe's census to read.
- [ ] Versions (dev build): the target from the Guild Information text, "Vérifier", the countdown,
  the end; the own version listed.
- [ ] In combat: the panel opens and scrolls; no error.
- [ ] A dungeon fight longer than a minute (the level poll reads the roster), the directory open
  or not (#46): nothing from ParsePartout in Bugsy after the `/reload`; the profession icons stay
  through the fight; a right-click in combat opens the chat name's menu.
- [ ] `/pp langue en` / `fr`: every open text follows.
- [ ] On a character outside Parse Partout (another guild or none): no tab, and `/pp` prints
  "L'annuaire est réservé aux membres de la guilde Parse Partout." instead of opening.
- [ ] The footer: "Personnages : N · Mains : N · Alts : N (N reliés)" (and "À relier : N" when
  there are any), "Liste lue …" on the right. Mains and Personnages match `/guildinfo`'s
  accounts and players (#27). Opening the directory writes nothing in chat: neither "Guild:
  Parse Partout" nor "Guild created …", in any chat tab that shows system messages. A
  `/guildinfo` typed by hand still shows its two lines, also right after opening the directory
  (typed before our reply came, ours shows too), and right before opening it (both show). After a join or a leave, the footer shows
  "Alts reliés" alone until the next reply.
  The French client too (its own `GUILD_INFO_TEMPLATE`, `CHAT_GUILD_SEND`).
- [ ] The minimap button (#22): the emblem on the ring; left-click opens and closes the window,
  right-click the options page; dragging moves it, kept after `/reload`. Its tooltip: players
  online and the footer's line. "Bouton de la minicarte" unticked hides it, kept after
  `/reload`. In the minimap's addon list: the same click and tooltip. In Glass MiniMap Bar, one
  entry, not two.
- [ ] "Ouvrir la fenêtre de guilde sur l'annuaire" (#24), off by default: the window opens on
  Blizzard's view (Chat), our tab second all the same. Ticked: close and open the window (the
  guild key, the micro button): it opens on the directory, our tab checked; the session's first
  open too (after `/reload`). A Blizzard tab goes back to its view. A community: Blizzard's view.
  Unticked again: Blizzard's view, the tabs unchanged. Sort the roster, edit a note, nothing
  blocked.
- [ ] The session's first open, right after logging in (no club loaded yet): the window may show
  Chat for a moment, then the directory once the guild's club arrives. A Blizzard tab clicked
  before that keeps Blizzard's view.
- [ ] The level cap (#19), on the options page: "Jouer un son…" unticked then ticked plays the
  fanfare once, at the game's sound-effects volume. When a guildmate reaches 60 with GuildSpy
  disabled: one line, the name in its class colour, one fanfare, within about a minute even with
  no window open (the roster poll); with GuildSpy loaded, only GuildSpy's.

**Two clients** (the owner's two accounts, Member rank): `/fp steps partout annuaire` first (the
GUILD query → delayed WHISPER reply must be **seen delivered**, and the own-note test). Then the
owner's dev-build "Vérifier": the other client must **not** answer a Member. That proves the rank
check only once the delivery above was seen.

**Needs an officer**: a real leader's "Vérifier" answered by members (**À jour**, **À mettre à
jour**, **Sans réponse**), and the marker read from a leader's click.

Results go to `docs/FOREVER-PROBE.md`.
