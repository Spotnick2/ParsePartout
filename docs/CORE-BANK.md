# Core banks and the guild bank, viewable anywhere (#189)

**Status:** plan, v3.1 (2026-12-17). Codex (gpt-6.3-astra, high) reached consensus in 3 rounds:
14 findings (F1 to F14), all folded in, each change naming its finding. v3 also takes the owner's
naming default (section 4); v3.1 the owner's order, the data before the view (section 11), with
Codex's G1 to G3 (a second consult, consensus in one round). PR A, the probe, merged (#191,
2026-12-17); PR B, the recording (#192, 2026-12-17); PR C, the sharing (#215, 2026-12-17), tried
on two accounts; PR D, the view, is next (section 7, reviewed to consensus 2026-12-18).

Some cores keep their bank alts in a guild of their own. Orange's is a guild named "Parse Orange",
like the core itself: its guild bank
holds the core's consumables and materials. Today a raider sees it only by logging a bank alt to a
vault. This feature shows that bank to the core inside Parse Partout, from anywhere. It also shows
Parse Partout's own guild bank from anywhere, to the whole guild.

## 1. The owner's decisions (2026-12-17)

1. A bank alt may be on any of a player's WoW accounts, not the one they usually play.
2. A core's bank is shown to that core's **raiders and core lead** only, by the directory. An
   officer sees it only if they raid in, or lead, that core.
3. Each core's bank guild is **named by its core lead**, in their own addon. Other cores will
   have their own bank guilds. **By default it is the core's own name** ("Parse Orange" for
   Orange), and a core lead overrides it only when theirs differs (the owner, 2026-12-17).
4. Parse Partout's own guild bank is viewable from anywhere too.
5. Gold is shown. The bank's own tab names aren't: the view is AltStable's Warband Bank layout
   (category tabs, one at a time or three side by side).
6. **The data first, the view later:** recording and sharing ship and run in the guild for a
   while before the window is built (section 11).

Standing rules: nothing in combat or a loading screen; a kill switch; French first; guild data
never goes into the repo, an issue or a fixture.

## 2. What the client gives (facts and unknowns)

- The guild bank API is in the 71427 dump: `GetNumGuildBankTabs`, `GetGuildBankTabInfo`,
  `QueryGuildBankTab`, `GetGuildBankItemInfo`, `GetGuildBankItemLink`, `GetGuildBankMoney`, and
  the events `GUILDBANKBAGSLOTS_CHANGED` (no tab argument), `GUILDBANK_UPDATE_TABS`,
  `GUILDBANK_UPDATE_MONEY`.
- The window is Blizzard's Mainline `GuildBankFrame` (`Blizzard_GuildBankUI`, load-on-demand):
  8 tabs of 98 slots (14 × 7), its tab buttons down its right side. Its own code selects a tab
  with `SetCurrentGuildBankTab` apart from querying (`Blizzard_GuildBankUI.lua:622-647`), and
  queries on show.
- **Measured by AltStable** (`AltStable/docs/forever-api-notes.md`, "The guild bank", 71309):
  - the window opens through the interaction manager (`PLAYER_INTERACTION_MANAGER_FRAME_SHOW`
    with `Enum.PlayerInteractionType.GuildBanker`), and **`GUILDBANKFRAME_OPENED` doesn't fire**;
  - `GUILDBANKBAGSLOTS_CHANGED` fires 0.26 s after the open.
  - The guild measured had no tab that rank could view, so nothing about tabs, slots or
    `QueryGuildBankTab` is known.
- **Addon whispers** between two characters of the same realm are measured: delivered, a target
  with a space routes fine, 255 bytes at most (PORTING-TBC-TO-FOREVER.md, section 5). A long
  multipart whisper isn't measured (F9).
- **`ParsePartoutDB` is account-wide.** A snapshot a bank alt records is on every character of
  that WoW account, Parse Partout characters included, with nothing sent.
- **Outside Parse Partout nothing of the guild's is readable** (F1): the shared records' store has
  no guild key there (`ShareLive.lua:20-22`), and `Roster` drops the directory
  (`Roster.lua:157-168`). The bank alt reads only what a home session saved for it (section 4).
- The realm is hidden: a guild is known by its name only (`API.GuildKey`).

PR A's probe measures the rest (section 9).

## 3. The banks and who sees them

A **bank** is a guild bank Parse Partout knows:
- **`guild`**: Parse Partout's own. It is shown to every guildmate, under the rank rule below.
- **`core:<team>`**: a core's bank guild, by default the core's own name, overridden by its lead
  (section 4). It is shown to the
  people `Directory.Team(model, team)` lists as leaders or raiders, and only while the directory
  lists them there.
  - Officers count only as raiders or leads of that core.
  - A guessed note link (`c.linkGuess`) never makes anyone eligible (F6).

**The rank rule, for Parse Partout's own bank (F3).** The bank's tabs have per-rank view rights.
The guild control UI sets them rank by rank (`Blizzard_GuildControlUI.lua:145-209`), so they
needn't be nested: a rank-4 character may see a tab a rank-3 character can't.
- A snapshot is stamped with its recorder's rank index.
- **v1 shares it only with the same rank index.** That is safe whatever the rights.
- If the guild master confirms Parse Partout's rights are nested (every tab a rank sees, every
  higher rank sees too), it becomes "the recorder's rank or higher". This is a one-line rule
  change, the owner's call (section 12).
- A change of rights makes older snapshots wrong until the next recording. The Options page says
  so.
- The rank is the requesting **character's own** roster rank, never its household's highest (F6).

A core bank has no rank rule: a core's raiders and lead see everything its recorder saw.

These rules decide what a client **sends**, not only what it shows (section 6). Delivered data
can't be taken back from someone's SavedVariables: the guarantee covers future transfers and the
addon's own display. The display applies the same gate to cached data, on a character switch, a
team change, a demotion or a departure (F6).

## 4. Naming a core's bank guild

**The default (the owner, 2026-12-17).** A core's bank guild is a guild with the core's own name:
`Bank.DEFAULT_GUILD = { gris = "Parse Gris", orange = "Parse Orange", bleu = "Parse Bleu",
mauve = "Parse Mauve", noir = "Parse Noir", vert = "Parse Vert" }`. These are the guild's own
names, fixed, never the player's language. With no lead record heard, the default applies, so
most cores need no setting at all.

**Who may override it (F14).** A character may name its core's bank only when:
- **its own rank** is a leader rank (`Directory.RoleOf(c.rank, c.rankIndex) == "leader"`, as
  `CoreLeadGate.Mode` checks the logged-in row first);
- **and its team comes from its own note**: `c.leads` in an addon household; for a notes-only
  person, `p.leads` only when the character **is** the person's main (`p.main.guid == guid`).

A Member linked by a note to a lead shares that lead's `p.leads` (`Directory.lua:608-632`), and
must never gain the right through it. This is `Bank.AuthorOf(model, guid)`, stricter than
CoreInvite's team choice and kept apart from it. It is applied in three places:
- offering the field;
- publishing a choice;
- counting a received `BG` record.

**The choice.** On the page « Banques », such a lead gets « Guilde de banque du core : [_____] »,
filled with the default.
- Saving it stamps the choice with **its own time**, `at`, set only by an explicit edit (F5).
  Login, an answer to an ask, or another character republishing never refresh it.
- Putting the default back publishes the default. An emptied field is an **explicit clear**,
  `-@at`: « aucune », no bank for that core, whatever the default.

**The record.** A shared record, topic `BG`, first-hand: `BG 1 <rev> <team> <name>@<at>`.
- The name is percent-encoded (`%20` for a space, `Bank.EncodeName`, reversible, tested).
  `Wire` escapes no spaces and `Share` splits on them (F4).
- **Every character of a leader publishes nothing extra.** Only the character that is the lead
  publishes, its saved choice for its team.
- `<rev>` is the character's own publication counter, not `at` (Codex on #192): `Share` keeps one
  record per GUID, so a lead who named Orange's guild, moved to Bleu and named a newer one, then
  came back, must still go out newer than its Bleu record. It moves only when the record's text
  does (`ParsePartoutDB.bankPublished[guid] = { rev, text }`); `at` stays in the payload for the
  resolution.

**Resolution, per team (F5).**
- Among the `BG` records of the characters `Bank.AuthorOf` makes that team's authors, the newest
  `at` wins. Equal `at`: the lower author GUID, then the lower text.
- **No record heard: the default.**
- A record from someone no longer its leader counts for nothing. A former leader's old record
  counts again only if they lead again and their `at` is still the newest.
- The lead's own client counts its own record directly: it never hears its echo (F1). This is
  the alts' F9 rule.
- **Refused assignments (F2):**
  - Parse Partout itself;
  - a guild that two teams name (both fail closed until one changes).
- **Limit (F5):** a client learns an override only from its lead's own record. A newcomer uses the
  default until it hears the lead's record; with the default, that changes nothing.

**The ask (F4).** `Share` asks for a topic's records once a session only after sending its own
(`Share.lua:233`), and a member who leads nothing has no `BG` record. A topic gets a new spec
flag, `ask = true`: its session ask goes out after the first-send window even with no record of
its own. `BK` uses it too (section 6).

**For the bank alt (F1).** While at home with a complete directory, a client resolves the
assignments and saves them account-wide in `ParsePartoutDB.bankSources`:
`{ [Bank.NameKey(guild name)] = { team, at, name } }`. The bank alt reads only that table, by the
client's guild name folded the same way (Codex on #192: a lead may type « coffre azur » for
« Coffre Azur »; the name as the lead wrote it is kept for display).
- A snapshot carries the guild it was recorded in (F2).
- Back home, a snapshot is announced only if its guild is still its team's resolved assignment.

**Consent on the bank alt (F2, F13).** Neither a default nor a lead's free text alone exports a
guild's bank. The first time a bank alt opens a vault in a guild `bankSources` names, a box of
ours asks once per account: « Partager la banque de Parse Orange avec le core Orange ? Oui /
Non ».
- The answer is saved as `ParsePartoutDB.bankConsent[guild name] = { team, allowed }`, bound to
  **the guild and the core it was asked for**, and changed on the Options page.
- Only Oui and Non answer it. Escape closes it unanswered (`UISpecialFrames`), and so does turning
  the switch off, which hides it; a click that lands while the switch is off saves nothing
  (Codex on #192).
- Recording, and the first announcement of a snapshot recorded here, both need the saved team to
  be the guild's resolved team. A guild moved to another core asks again. A lead change within
  the same core doesn't.
- The question is a frame of ours (`Annuaire.Box`), never a `StaticPopup`: an addon's use of that
  shared pool breaks the player's Quit (#302).
- Parse Partout's own bank needs no consent: it is the guild's.

## 5. Recording a bank (`BankRecord.lua`, in the main addon)

The one thing Parse Partout does outside its guild.

**When:** the interaction manager shows the GuildBanker, out of combat, with the switch on, and
the character's guild is either:
- Parse Partout itself;
- or a guild `bankSources` names, with consent given for the core it is now assigned to (F13).

Anywhere else it does nothing.

**How (F10):**
- For each tab the character may view, `QueryGuildBankTab(i)`, one at a time, paced.
- Each tab's 98 slots are read once that tab is known to be loaded, then `GetGuildBankMoney()`.
  `GUILDBANKBAGSLOTS_CHANGED` carries no tab and also comes without a query, so the event alone
  never proves a tab loaded (Codex on #191); an unfilled cache reads as an empty tab. How to tell
  is B2's two-tab run (section 9). **Until it is measured, a bank with more than one viewable tab
  records nothing** (counted in `/pp erreurs`). A one-tab bank is the tab the window shows, read
  after the window's own update following the open (measured loaded then, section 9). It is
  read again after each later update while the window is open, `GUILDBANK_UPDATE_MONEY` included:
  a gold-only deposit or withdrawal comes with that event alone (Codex on #192). Once this open
  has saved a snapshot, the event also writes the new balance into it at once, under the same
  guards (the switch, combat, the guild, the rank), as the vault may close before the settle.
  The money event never starts the first read; only a slots update does.
- It never calls `SetCurrentGuildBankTab` and never clicks a tab. The probe checks the window's
  shown tab doesn't move.
- A slot gives an item key (its ID, plus its random suffix when it has one) and a count. Every
  value is checked for a secret first.
- An occupied slot without its link yet makes the read incomplete.

**The snapshot:**
`{ bank, src = <guild name>, at = GetServerTime(), by = <recorder GUID>, rank = <rank index>,
money, items = { [key] = count } }`.
- Items are summed across tabs.
- **Complete or nothing (F10):** every viewable tab read and known to be loaded (above), no
  slot left without its link. The
  window closing, combat, the guild changing or a second open drops an unfinished read.
- **A read with no viewable tab, or with every tab empty, never replaces** a snapshot that has
  items: an unfilled cache reads empty.

**Saved** account-wide in `ParsePartoutDB.banks`: the newest per bank, and per rank for `guild`.
Nothing is sent from the bank guild.

## 6. Sharing (`Bank.lua` pure, `BankLive.lua` on the client)

A worst-case bank (784 distinct keys) encodes to about 6 to 7 KB (F9). That is far beyond a shared
record (765 bytes). So the stamp is announced, and the contents are pulled.

**A snapshot's identity (F7):** `bank`, `src`, `rank`, `at`, `by` and a hash of its canonical
encoding (the hash covers `src`, F2). Two snapshots are the same only when all six match.
- Newest `at` wins.
- Equal `at`: the lower `by`, then the lower hash.
- Checked again when an assembled snapshot is committed.

**On the wire (as built in PR C, `Bank.lua`).** A snapshot's contents are a payload of
space-separated tokens, canonical, numbers in base 36 (F9): `s<guild name, EncodeName'd>`,
`m<copper>` (or `m-`), then one token per item key, sorted: `<id>[.<suffix>][*<count>]`, the
count left out when it is 1. A worst-case bank (784 suffixed items) takes 35 `BD` lines. The
hash (32 bits, base 36) covers the store key and the payload, so the guild and the rank. An
identity, as `BK` carries it: `g<rank>.<at>.<by>.<hash>` for Parse Partout's bank,
`<team>.<at>.<by>.<hash>.<srctag>` for a core's, `srctag` the hash of the guild's `NameKey`, so
a client can tell a remapped bank before pulling it; `by` is the GUID without `Player-`. A
`BK` record's rev is the character's own counter, as `BG`'s.

**Announce.** Each client publishes one shared record, topic `BK`, listing the identities it
holds, compactly. At most 14 entries (6 cores and 8 ranks), split over the record's 3 lines.
- A client republishes only when its holdings change, never because it heard a `BK` (F7).
- It never announces a snapshot it couldn't send in full (the byte cap below, F9).
- Everyone keeps each guildmate's newest announcement. `BK` sets `ask = true` (section 4).

**What starts a pull.** Until the view exists (section 11, the trial), a client pulls in the
background (below); once it exists, the window showing a bank starts it, as here.

**Background pull, the trial (the owner, 2026-12-17).** A client that may see a bank (section 3)
and hears an eligible identity newer than its own copy pulls it unasked:
- once a random 60 to 300 s has passed since it heard it, so a new snapshot doesn't bring every
  client to its recorder at once;
- one bank at a time, and at most one pull started every 10 min per client;
- only out of combat and loading screens, and not while a raid instance or a battleground is
  entered (`IsInInstance()`'s `raid` and `pvp`);
- by the same request, holder order and assembly as below; a holder's caps don't change.
Each client that completes a pull announces it, so later clients find more holders.
- **Pending pulls are looked at again** (G1) when a restriction lifts (combat, a loading screen,
  the instance) and when the cooldown ends, from the `BK` records already held: a record heard
  again changes nothing in `Share`, so waiting for one could leave a client stale. A repeated
  announcement of the same identity doesn't restart its delay. Eligibility, the assignment,
  freshness and an online holder are checked again as the request starts; the switch going off
  drops every pending pull.
- **As built (Codex on #215):**
  - a pull starts with the newest identity whose own delay is over, then falls back to the older
    ones in order: a newer identity announced since keeps its own delay;
  - a holder counts as tried only once our `BQ` has left; a request the guards held back
    (combat, a raid) ends the pull, its holder still a candidate after the cooldown; a send
    that failed on its way (a timeout, the client's refusal) goes on to the next holder;
  - our own copy counts for freshness only while its guild is the team's assignment, so a core
    switched back to its old guild takes that guild's snapshot over a newer one of the other.

**Pull, of the bank the viewer shows (F8).**
- When the window shows a bank, its client takes the newest eligible identity an online holder
  announces. If it is newer than its own copy, it whispers one request to one holder:
  `BQ <identity>`.
- Holders are tried in turn, each one only once. When the newest identity's holders are
  exhausted, the next newest identity that is still newer than its own copy comes next (F8).
- Requests to one holder go one at a time. A newer announcement while the window is open starts
  over.
- The background pull stays with the view built (the trial showed it works, 7.6 supersedes
  the earlier "nothing is pulled while the window is closed", V5).

**Answer (F6, F9).** A holder answers a `BQ` only if all of these hold:
- it came on `WHISPER`, in the live home guild;
- the sender resolves to exactly one roster row whose **full name matches exactly**: no accent
  folding, as `Roster.Lookup` does;
- the newest read is complete (`Roster.CompleteRows()`, `not Roster.Pending()`);
- by its **own** directory the asker may see that bank (section 3);
- it still holds that exact identity.

It then whispers `BD <id> <part>/<n> <payload>` lines, **one at a time**: each line is handed to
`Comm.Send` when the previous one's completion callback comes back. So no line waits out Comm's
10 s callback timeout behind the others (`Comm.lua:25-26`).
- Each line's `still()` checks the asker's eligibility, the assignment and the identity again,
  against a settled roster: a complete read with none queued (Codex on #215: a demotion's roster
  event coalesces for a second, and the model meanwhile shows the old rank). A line held back
  only for that is sent again once the read lands, checked afresh, within the asker's 60 s;
  any other no ends the answer.
- Rate: one answer per asker per minute, four a minute in total, and **at most two answers being
  sent at once** (G2): four full answers through Comm's pacer (2 lines/s) take 80 s, past the
  asker's 60 s. A request over a cap is dropped, as the others are.

**Assemble.**
- Only lines from the holder asked, for the identity asked.
- The byte cap (40 lines, about 9.6 KB) is checked before anything is allocated. A duplicate part
  that differs from the first rejects the whole snapshot.
- 20 s for the first line, then 60 s for the whole.
- The hash is checked, then newest-wins again, then it is saved and announced in turn.

**Trust.** A snapshot passes from hand to hand once its recorder's account has shared it. Its
contents aren't signed: a forged one could show a wrong bank.
- This is accepted for a display (section 12). Its structure, sizes, counts, stamp and hash are
  checked, and the recorder's name is shown as unverified.
- A stamp more than 5 min ahead of the receiver's clock is refused.
- Forgery tolerance never weakens who a snapshot is sent to.

**Guards** (the shared records' rules): nothing sent, answered or recorded in combat or a loading
screen; requests heard then are dropped, not queued.

**A bank alt on an account with no Parse Partout character.** Its snapshots never leave that
account. That is accepted for v1.

## 7. The view (PR D)

The owner's calls (2026-12-18):
- AltStable's Warband Bank layout, in a native window with Forever's look (then dressed as the
  game's guild bank, 7.2).
- Single and Combined kept.
- AltStable's bottom switch (Personal Bank / Warband) becomes **Banque de la guilde / Banque du
  core**.
- No separate trial release: B, C and D ship together.
- `/pp banque` opens the window; the text list stays as `/pp banque texte`.

The trial (two of the owner's accounts, 2026-12-17) showed the background pull works, so it stays:
a bank is usually already there when the window opens. A guildmate who logs in after an
announcement can wait up to about 15 minutes for one (Share's answer cooldown, then the pull
delay). The window shortens that (7.6).

Reviewed with Codex (gpt-6.3-astra, high), consensus in 3 rounds (2026-12-18): findings V1 to
V11, all accepted, each change below naming its own; V8 with our own watcher instead of a hook.
V1 and V3 were bugs in the merged PRs B and C; D1 fixes them first, in their own commits.

### 7.1 Files

- **`BankTabs.lua`, pure.** It takes from AltStable's `Plugins/Warband/WarbandTabs.lua` (MIT, the
  same author, credited in the file and in LICENSE) only:
  - `CategoryOf(classID)`;
  - the default tabs;
  - `Distribute`, `Pages`, `RepairSelection`, `CombinedWindow`.

  It leaves out rulesets, factions, the tab editor and its `AltStable.RULESETS` read. It adds:
  - `Entries(snap, info)`: one entry per item key, with its count. `info(key)` is injected and
    returns `icon, classID, name, quality`.
  - The sort: class, then quality descending, then name, then id, then key, as AltStable's.
  - `Match(entry, query)`: a plain, case-insensitive find on the name.
  - `ItemString(key)`: `item:<id>` for a plain key, and for a suffixed one the measured form,
    `item:<id>` then eleven empty fields (the enchantment's included), then `1:<bonus>`:
    `item:14094::::::::::::1:12745`, `ArmorySheet.ItemString`'s layout and
    `test_armory_sheet.lua`'s value, the test's expected literal.
  - **V1, in `Bank.lua` (a fix to PR B):** Forever's random suffix is a **bonus ID**, not the
    item string's 7th field, which is always empty (porting guide, the AH bonus IDs; AltStable's
    `item:14094::::::::10:1482:::1:12745`). `Bank.ItemKey` reads field 13, the bonus count, and
    keys an item with one or more bonus IDs `<id>:<first bonus>`. Over 82 143 measured links the
    count was never more than 1. The wire format doesn't change. A snapshot recorded before the
    fix has its suffixed copies summed under the plain id, and the next visit replaces it. The
    fixtures in `test_bank.lua`, `test_bank_record.lua` and `wow_stubs.lua` take real-format links.
  - Tests: `tests/test_bank_tabs.lua`.
- **`BankPanel.lua`:** the window, built on first show.
- **`BankDemo.lua`** (dev builds): `/pp demo banque` shows the window on an invented snapshot of
  real client items. It is never stored, never sent and never announced.
- **`BankGuildTab.lua`:** the side tab on `GuildBankFrame` (PR D2, 7.7).

### 7.2 The window

**Dressed as the game's own guild bank** (the owner, 2026-12-17, on Astra's mockups for #220;
`Blizzard_GuildBankUI.xml`, Mainline, build 71542: its textures, sizes and anchors). The first
D1 window was AltStable's Warband look in a portrait frame; the owner chose this one before #220
merged. The layout's logic stays: the tabs, Single and Combined, the paging and the states.

`ParsePartoutBank` is a `BasicFrameTemplate` (the vault's own), through `API.SafeFrame` with a
plain fallback. It is movable, its place saved (`bankWindowPoint`), and closed by Esc
(`UISpecialFrames`) and its close button. 750 × 451: the vault's 428 and the tabs' names row
Combined needs, the same in every view so nothing at the bottom moves on a switch; Single's
columns sit centred, 11 px of black above and below (the owner and Astra, 2026-12-17). From the
top:

1. **The crest** above the frame: the vault's ornament (`UI-GuildBankFrame-EmblemBorder`) around
   a tabard in four quarters.
   - The bank of the player's own guild (its `src` is `API.GuildKey()`) wears the live tabard,
     `GetGuildTabardFiles()`.
   - Any other bank, or a guild without an emblem, wears Parse Partout's crest: our emblem
     (`Media/BankCrest.tga`, 40 × 40, Astra's transparent redraw of the logo; `Logo.tga` is an
     opaque square) on Parse Partout's own cloth and border. The window reads them from the
     guild's tabard whenever it draws at home and keeps them for the account (`bankTabard`,
     display only; never another guild's, never the plain white of a guild without an emblem),
     so a core bank in another guild wears the guild's real colours with our sack in place of its
     emblem (Astra on #220). An account never home since wears the client's royal blue cloth and
     gold border (tier 0 pieces: `GuildTabardBackground` colour 31, 180123 and 180122;
     `GuildTabardBorder` style 0 colour 16, 180195 and 180194; build 71542). The colour tables'
     columns are Red, Blue, Green, as their header says: read as R, G, B, colours 22 and 12 drew
     green and purple in game. Our emblem is never drawn over a live tabard.
   - Every quarter is set on each draw, so nothing of the bank shown before stays.
2. **The frame:** the red marble (`GuildVaultBG`), the metal border's outer and inner rings
   (`Corners`, `VertTile`, `HorizTile`), and the black between them.
3. **The title plate** (`UI-TabNameBorder`): the tab shown, « Matériaux (lecture seule) », or
   « Côte à côte (lecture seule) », or, in a state without a grid, the bank's name; « (lecture
   seule) » in a muted amber, apart from the name. The search
   (`SearchBoxTemplate`) sits at the top right, where the vault has its own.
4. **The grid:** the vault's slot columns (`UI-GuildBankFrame-Slots`, 100 × 311, two slots across
   and seven down), the items in its slots, 37 px, a square quality border
   (`Interface\Common\WhiteIconFrame`) and the count at the bottom right (`1.2k` past 999).
   - Single shows one tab in the vault's seven columns, 98 slots. A longer tab stacks more bands
     of columns below and scrolls, six columns across so the scroll bar has the seventh's room.
   - Combined shows three tabs side by side, two columns each, the tab's icon and name above, with
     « < » and « > » when there are more than three.
5. **The rail**, outside the right edge: the vault's side tabs (`UI-GuildBankFrame-Tab`, the
   quick-slot ring), the tabs on screen checked, their names in the tooltip. « Autre » appears
   only while it has items.
6. **Under the black:** the bank's name and, greyed, the guild it is read from; Un onglet and
   Côte à côte on the right, where the vault has Retirer and Déposer, the chosen one edged in gold.
7. **The money bar** (`ThinGoldEdgeTemplate`): « Relevé il y a 3 h » on the left (`Annuaire.Ago`;
   its tooltip names the recorder as `/pp banque` does: « (ce compte) », « (non vérifié) » or
   « un personnage hors de la guilde », and the fingerprint), « Mise à jour en cours… » while a
   pull of the bank shown runs (V7), a newer record announced in gold, and the gold on the right
   as the vault shows it, zeros included (« 580 0 0 », the client's `GOLD_AMOUNT_TEXTURE` and its
   siblings, `GetMoneyString`'s; else `C_CurrencyInfo.GetCoinTextureString`, V2; « or inconnu »
   when `m-`). In English the banks are « Guild Bank » and « Orange Core Bank » (Astra on #220).
8. **The bank tabs** under the frame, the client's own bottom tabs (`PanelTabButtonTemplate`):
   « Banque de la guilde », then one per core bank the player may see, « Banque du core Orange »;
   the bank shown is the selected tab. A player who may see one bank still sees its tab, so the
   window always says which bank it shows. Outside Parse Partout, where an account may hold
   several ranks' guild banks, each guild bank's tab says its rank: « Banque de la guilde (rang 3) »
   (V6). When they don't all fit, arrows page them, and a bank newly shown comes into view.

A state without a grid (nothing known, announced, no items, no bank) shows its line in the black,
with no columns, rail, search or views.

**The tabs, fixed in v1.** Each has its French and English name in `Locale.lua`:
- « Matériaux » (trade goods and reagents);
- « Consommables »;
- « Équipement »;
- « Recettes »;
- « Autre », for what no tab claims.

They are AltStable's defaults: there is no tab editor and no gear. The selection
(`bankTabSel`), the view (`bankView`) and the last bank shown (`bankShown`) are saved for the
account. A player who never chose a view gets Combined (the owner, #220: a raider sees materials
and consumables at once).

### 7.3 The cells

- **The entry's details:**
  - `C_Item.GetItemInfoInstant` (V2) gives the icon and the class at once.
  - `C_Item.GetItemInfo` gives the name, the quality and the full link, or nothing until the
    client has it.
  - For a suffixed key, the item string is asked first, then the plain id for a temporary name
    only (AltStable's `BuildEntries`).
  - An item not cached is asked once, through ArmoryDrawer's pair:
    `C_Item.RequestLoadItemDataByID` and `ITEM_DATA_LOAD_RESULT`, redrawn on the next frame
    with a token, coalesced. A token is dropped when the window hides, switches bank or turns
    off (V4, V10).
- **Its tooltip:** `GameTooltip:SetHyperlink(itemString)`, then a grey line « Dans la banque :
  12 ». The tooltip is set again on the redraw after an item's data arrives (the client rebuilds
  a cold tooltip and drops our line, AltStable's measure), and hidden when its cell changes item
  or empties (V10).
- **Its clicks:** Shift links it into the chat box and Ctrl dresses it up, through
  `CraftersPanel.Modified`'s calls (`API.InsertLink`, `API.DressUpLink`), with the client's full
  link for the exact item string. Without one yet, the click asks for it and does nothing; a
  suffixed item is never linked by its plain id (V10). A plain click does nothing.
- **The search** dims what doesn't match, in every column on screen, through `Directory.Lower`
  (accents, V11). It never hides or reorders anything (AltStable's `ApplySearchDim`).

### 7.4 Which banks, and their states

**One list, two readers (V6).** `Live.Banks()` returns the banks the player may see now, each
`{ key, snap, id, newest, holders, pulling }`, and both the window and `/pp banque`'s text read
it. At home: `guild#<the player's rank>`, then each core bank `MaySee` allows **whose guild is
still assigned**: a core whose assignment was cleared or refused gets no button. The window
re-reads it on every redraw, and `bankShown` is only a preference: a bank no longer in the list
(a demotion, a team change, a remap) clears the grid, the header and the tooltip at once, and the
window falls back to the first bank listed.

Each bank shows the stored snapshot, or one of these states (V7: an announcement may come from
an offline holder, so nothing promises a transfer):
- **Nothing known:** « Aucun relevé de cette banque pour l'instant. »
- **Announced, not received:** « Un relevé est annoncé, pas encore reçu. »
- **A newer one announced** over the shown snapshot: a gold line under the header, « Un relevé
  plus récent est annoncé. »
- **Old:** past 7 days, « Relevé il y a 9 j » is drawn in orange (AltStable's `BANK_STALE`).

Outside Parse Partout (a bank alt, #217), the window shows what `/pp banque` shows there: the
account's banks, a core's only while `bankSources` still gives its guild to that core. There are
no holders and no pulls. In a guild whose name can't be read yet, the window waits like
`/pp banque` (#218).

The window redraws on `BankRecord.OnChange` ("saved", "resolved"), on BankLive's new
`Live.OnChange` (a snapshot taken from the wire, an announcement heard, a pull started or ended),
and on the roster's "rows" and "guild" notifications (V6: outside Parse Partout a guild change
can be followed by "same"). It reads everything through `Live.Banks()`, so it keeps no copy of
its own.

### 7.5 Entry points

- `/pp banque` (`/pp bank`) opens or closes the window. `/pp banque texte` (`/pp bank text`) is
  today's list. The help lines name both.
- **A « Banque » button in the Annuaire's header**, left of « Groupes », or of « Équipes » when
  « Groupes » is hidden (V11), shown while `bank` is on and the player may see at least one bank.
  `Settings.SetBank` refreshes it, and `Settings.SetLanguage` the window (V11).
- **The minimap button:** none in v1, as decided. Shift-left-click stays the board's.
- **The side tab on `GuildBankFrame`:** PR D2 (7.7).

### 7.6 The window starts pulls

`Live.Want(key)`, called when the window shows a bank, when the player switches to it, and when
an announcement arrives for the bank shown (V7), starts a pull at once for that bank, through the
same `candidates()`, `start()`, assembly and answer paths as a background pull (V5), when all of
these hold:
- an online, untried holder announces an identity newer than our copy;
- no pull is running;
- `busy()` says nothing (combat, a loading screen, chat lockdown, a raid, a battleground);
- **no pull of any kind started in the last 60 s** (the existing `lastStart`, V5). One holder
  may announce two banks, and its per-asker cap would refuse the second within its minute.

It skips the 60-300 s delay and the 10-minute cooldown, which only space the background pulls
of a guild where everyone hears the same announcement. A window is one player's click, and its
pull counts in the background's cooldown like any other.

**V3, in `BankLive.lua` (a fix to PR C):** a pull's timers check the pull they belong to, not
only its generation. Each new pull restarted its generation at 1, so the first-line timer of a
pull just finished could advance the next one. `ask()` captures the pull table and its callbacks
require `P == pull and P.gen == gen`. The background's 10-minute cooldown hid it.

It changes nothing on the answering side: the asker's limits (one answer per asker a minute,
four a minute, two at once) still bound what a holder sends, and the order is the same: newest
identity first, holders by name, then the next identity.

Not done: an `AQ BK` at window open. Records persist across sessions (`bankAnnounces`), so a
player usually already knows the holders. A newcomer's first session can still wait out Share's
answer cooldown.

### 7.7 PR D2: the side tab on `GuildBankFrame`

- `Blizzard_GuildBankUI` loads on demand. The tab is built at its `ADDON_LOADED`, or at once if
  it is already loaded. It is our own frame, parented to `GuildBankFrame`, outside Blizzard's
  `BankTabs` and `Tabs` arrays, shown with the frame (`HookScript("OnShow")`) and placed at once
  when the frame is already shown.
- **Drawn as the vault's own tabs** (PR D2): the 42 × 50 `UI-GuildBankFrame-Tab` frame and its
  check button with the quick-slot ring, as `GuildBankTabTemplate` draws them and as our window's
  rail already does. This plan first named `RightSideTabTemplate`, before the window took the
  vault's look (#220); the spellbook's tab art would stand out under the vault's own tabs.
- **Its place (V8):** under the lowest **shown** `GuildBankTab<n>` (one to eight, enabled or
  not: the money log disables them without hiding them), or at the first tab's place when none
  shows. Blizzard's `UpdateTabs` shows and hides them from many paths (a purchase, the leader's
  purchase tab, a mode change), so our tab watches: its own `OnUpdate`, throttled to 0.25 s,
  re-anchors it when the lowest shown tab changes. No Blizzard method is hooked and no field of
  its frame written (GuildTab's and GuildMapLive's rule).
- Its icon is Parse Partout's logo, and its tooltip « Banques Parse Partout ». A click opens our
  window on the bank of the guild whose vault this is, decided as `BankRecord`'s vault does
  (`API.GuildKey()`, then `bankSources[Bank.NameKey(guild)]`, V8):
  - Parse Partout's own vault: the guild's bank at the player's rank (while the roster isn't
    read, the rank is unknown: nothing opens, one line says why);
  - a core's bank guild: that core's bank, its empty state when no snapshot is held yet. Never
    another bank: `Panel.Open(key, true)` pins the bank until the window closes, and the window
    keeps it among its bank tabs meanwhile, whichever is selected, so the player can switch
    away and back (Codex on #225).
  - The tab is checked while the window shows that bank; a second click closes the window it
    opened, docked or not (Codex on #225). A window `/pp banque` opened on that bank is docked,
    never closed, by the click.
- **Docking (V9):** our window is placed with its own `SetPoint` beside the vault's right edge,
  `Panel.DOCK_GAP` (44) from it, clear of the vault's side tabs and ours (42 wide from the edge,
  -1), or in its usual place when it wouldn't fit on screen, our rail included. The docked place
  is never saved over the player's `bankWindowPoint`. `Dock.lua` isn't used. A drag undocks it
  and saves the new place; hiding undocks it, so `/pp banque` next opens it at the player's
  place. **The vault closing closes a docked window** (it would stay hung on a hidden frame); an
  undocked one stays.
- The tab is not shown on a vault whose guild is neither Parse Partout nor a core's bank guild.
- A hidden tab gets no `OnUpdate`, so its showing is decided apart from its placing: the frame's
  `OnShow`, the end of combat and the switch turned on show it again while the vault stays open;
  once shown, its watcher keeps it placed.

### 7.8 The switch, combat, saved data

- **`bank` off:** the window closes and can't open, the Annuaire button and the side tab hide,
  and `/pp banque` says it is off. Nothing is sent or pulled.
- **Combat and loading screens (V4, the standing rule):** the window doesn't open then (one line
  in chat says why), and an open one closes at `PLAYER_REGEN_DISABLED` or a loading screen, its
  tooltip and its queued redraw dropped. The side tab hides in combat. Background pulls keep
  their own guards. It isn't drawn while hidden.
- **Saved data:** only the display choices, `bankWindowPoint`, `bankView`, `bankTabSel` and
  `bankShown`, and the crest's `bankTabard` (Parse Partout's cloth and border file ids), all
  account-wide. Nothing about another player.

### 7.9 Tests

- **`test_bank_tabs.lua`, pure:**
  - categories and the distribution, with « Autre » only when needed;
  - the pages, a repaired selection, Combined's sticky window and paging;
  - the sort, the search match (accents), the item strings.
- **`test_bank.lua`, V1:** two real-format links of one id with different bonus IDs, recorded,
  carried in the payload and rebuilt as two item strings; a plain link; a link with a modifier
  after its bonus list.
- **`test_bank_panel.lua`, on the stub client:**
  - the window opens and closes, and its place is saved;
  - the header: name, guild, gold, age, recorder;
  - the grid: counts, the vault's slot columns, a long tab's second band;
  - Single and Combined;
  - the rail and « Autre »;
  - the bank tabs, for one bank, two cores and too many to fit;
  - the crest: the own guild's tabard, our emblem elsewhere, nothing left from the bank before;
  - the four states;
  - the search dims;
  - a tooltip's line;
  - Shift and Ctrl clicks;
  - an item's details arriving late, and the redraw;
  - `Want`: starts at once, not in combat, not within 60 s of any pull, not while a pull runs;
    again on an announcement for the bank shown; an offline-only announcement starts nothing
    until a holder comes online (V7);
  - V3: pull A completes, pull B starts, A's first-line timer fires: B is untouched;
  - V5: one holder announcing two banks, the second asked within its minute;
  - V6: an authorized snapshot shown, then a demotion, a team removed, the guild cleared or
    remapped, while a cell is hovered: the grid and the tooltip clear; a saved `bankShown` on a
    character of another rank; an unreadable guild name;
  - V4, V10: a redraw queued, then a bank switch, a close, the switch off or combat before it
    fires; a cold tooltip set again;
  - outside Parse Partout;
  - the switch off;
  - `/pp banque` and `/pp banque texte`;
  - the Annuaire button.
- **`test_bank_guildtab.lua` (D2):** a stub `GuildBankFrame`; the tab's place under the lowest
  shown bank tab, with none shown, with the leader's purchase tab, after a purchase while open,
  in each of the four modes; the docking; which bank it opens, and the empty state; hidden in
  combat and on another guild's vault.
- **`test_methods`** exercises the window and the side tab explicitly, since it checks only the
  methods its own paths call.

### 7.10 Delivery

- **D1:** first the V1 and V3 fixes, each its own commit; then `BankTabs.lua`, `BankPanel.lua`,
  `BankDemo.lua`, `Live.Banks`, `Live.Want` and `Live.OnChange`, `/pp banque` and its `texte`,
  the Annuaire button, the Locale keys, and the plan's in-game checklist.
- **D2:** the side tab on `GuildBankFrame`.

Then the release prep for v1.10.0: the README, the CurseForge page and the changelog, French
first.

## 8. Settings, packaging

- **The kill switch** `bank`, on by default, first on its own Options page « Banques ».
  - It ships with the recorder, in PR B (F12).
  - Off is inert: no recording, no announcement, no ask, no answer, no request, no window; a
    pending read or transfer is dropped.
  - The page also holds the lead's bank guild field, the bank alt's consents, and the rights
    note (section 3).
- **No load-on-demand plugin.** CoreLead is one because few players use it. Here every client
  holds and answers snapshots, so `Bank.lua`, `BankTabs.lua` (pure), `BankRecord.lua`,
  `BankLive.lua` and `BankPanel.lua` are in the main addon. The window's frames are built on
  first show.
- Strings in `Locale.lua`, French first. The README, CurseForge page and CHANGELOG follow.

## 9. To measure first (PR A, PartoutProbe `Banque.lua`)

On the owner's bank alt in the Parse Orange guild, and on a Parse Partout character at the guild's vault:
1. **The open:** the interaction manager's GuildBanker show, `GUILDBANKFRAME_OPENED` (expected not
   to fire), `GetNumGuildBankTabs()` and when it becomes non-zero.
2. **Per tab:** `GetGuildBankTabInfo` (viewable, its flags), whether `QueryGuildBankTab(i)` fills a
   tab the window isn't showing, and how long it takes.
3. **Completion (F10):** two distinguishable populated tabs and an empty one, a repeated query; a
   cold and a warm read; occupied slots whose link isn't there yet.
4. **Interference (F10):**
   - `GetCurrentGuildBankTab()` before and after the off-screen queries, after events settle;
   - the owner changing tabs during the scan, and opening the log or the tab-info mode;
   - an item moved between tabs during the scan;
   - closing and reopening the vault quickly.
5. **The slots:** link, count and secrets, a random-suffix item, an empty slot; whether the slots
   read the same once the window closes.
6. **Money:** `GetGuildBankMoney()`, when it is readable, and whether it is secret.
7. **Names and ranks:** `GetGuildInfo`'s guild name in the Parse Orange guild; its rank index against the
   roster's for the same character (F10).
8. **A whole read:** its time and allocations for 8 tabs.
9. **A long whisper (F9):** a 40-line multipart addon whisper between two of the owner's own
   characters, at BULK through ChatThrottleLib and through Comm's pacer: what arrives, in what
   order, how long it takes.

**Measured (2026-12-17, docs/FOREVER-PROBE.md):** points 1, 3, 5 to 9 on a one-tab bank. On it,
the next `GUILDBANKBAGSLOTS_CHANGED` came 0.10 s and 0.27 s after a query, but the tab was
already loaded at the open, so that is only the time to the next event, not a reply. Points 2
and 4 on a tab the window isn't showing are deferred until a guild has a second tab. Meanwhile
the plan follows EllesmereUIBags_Alts and Blizzard's window (one query at a time, the shown tab
only redrawn), and a bank with more than one viewable tab records nothing (section 5).

**Before PR B's recorder reads more than one tab:** PR B's in-game checklist runs the banque
procedure again, at **rev 2 or later**, on a bank with two viewable tabs, each holding an item,
not opened since login. Rev 2 counts a tab loaded only when its own contents change after its
query, and ends a sweep with the open that started it (rev 1 could do neither, so its runs aren't
evidence for this). The result says how the recorder tells a tab loaded; only then is the
multi-tab gate lifted, in its own change.

The probe records item IDs and counts only: no guild or tab name, no character name. It whispers
only between the owner's own characters, never on GUILD or a channel.

## 10. Tests

- **`test_bank.lua`** (the pure core):
  - the snapshot encoding, round trip and **a worst-case 784-key bank** within the cap (F9);
  - the identity, its tie-break, and the hash covering `src`;
  - newest-wins, and the per-rank store;
  - the same-rank rule;
  - core eligibility from a model: a raider, a lead (household and notes-only), an officer outside
    the core, a lead of another core, a guessed link;
  - the name encoding;
  - the `BG` resolution: the default with no record, equal `at`, a former lead, a clear, Parse
    Partout refused, a guild two teams name;
  - **who may name it (F14):** a notes-only lead may; a Member linked by note to that lead may not,
    neither by the field, a publication, nor a received record; a leader-ranked alt whose team
    isn't its own note may not;
  - a stamp from the future refused.
- **`test_bank_live.lua`** (on the stub client, with a guild bank stub in `wow_stubs.lua`):
  - **recording:** a lead names the guild, switches to their bank alt, records, and switches back
    (F1); nothing recorded in another guild, in combat, or without consent; a zero-tab or
    all-empty read keeps the old snapshot; a bank with two viewable tabs records nothing;
  - **consent bound to its core (F13):** consent to A for Orange, Orange clears, Bleu names A, the
    bank alt visits A: nothing recorded for Bleu until its own consent;
  - **the remapped bank:** a team moved to guild B; an announced snapshot of guild A is refused
    (F2);
  - **first login:** a receiving-only client asks and learns `BG` and `BK` (F4);
  - **transfers:** announce, request and answer between simulated clients; no answer to an
    ineligible asker, nor through an inexact name;
  - **a demotion mid-answer** stops the remaining lines (F6);
  - **holders:** a stale one and the fallback to the next identity (F8);
  - **a maximum-size transfer** through Comm's pacer (F9);
  - **the switch off** is inert.
- **The view:** the window, the bank choice, Single and Combined, search, the side tab; the
  display gate after a team change.
- Mutation-checked, as always.

## 11. Pull requests (`Part of #189`)

- **A:** the probe and its results in `docs/FOREVER-PROBE.md`; then this plan is cut to what
  the probe shows.
- **B:**
  - `Bank.lua`, `BankRecord.lua`;
  - the `BG` topic, `Share`'s `ask` flag;
  - `Bank.DEFAULT_GUILD`, `Bank.AuthorOf`, the lead's field, the consent, the kill switch and a
    minimal Options page;
  - recording only.

  Its in-game checklist:
  - at Parse Partout's vault (one viewable tab): `/reload`, then `ParsePartoutDB.banks` holds
    `guild#<rank>` with the right items and gold, and nothing shows in Bugsy;
  - a lead names its core's bank guild on « Banques »; another client's `bankSources` follows;
  - the bank alt at that guild's vault: the question once, Oui, the snapshot `core:<team>`; then Quit and its Cancel still working;
  - a vault with two viewable tabs records nothing, and `/pp erreurs` says so;
  - **once a guild has two tabs**, the banque procedure at rev 2 or later (section 9) before the
    multi-tab gate is lifted, in its own change.

  The snapshot's encoding, identity and hash (section 6, `test_bank.lua`'s first items) come with
  the transfer, in C.
- **C:** `BankLive.lua`: announce, background pull and answer.
  - `/pp banque` (`/pp bank`) as text: the banks the player may see, each one's age, gold,
    distinct items and total quantity (a snapshot aggregates by item key, so slots can't be
    counted, G3), its recorder, how many holders announce it, its short hash (two clients
    compared at a glance), and whether a newer eligible identity is known.
  - `/pp erreurs`: the session's counters, in memory only (G3): pulls started, completed and timed
    out; answers started and refused by a cap; `BD` lines sent and received; why a pull waits now
    (cooldown, combat, instance).
  - Tests (G1, G2): a pull held by a raid and started after it with no new `BK`; two banks and
    one cooldown; eligibility lost during the delay; four requests to one holder through the
    pacer.

  `/pp banque` outside Parse Partout (a bank alt, #217) lists the banks the account holds, a
  core's only while the saved `bankSources` still give its guild to that core, with no holders'
  count. A snapshot recorded on this account keeps its recorder's name (`byName`, never sent),
  shown as « (ce compte) »; any other recorder is « (non vérifié) ».

  Its in-game checklist (two of the owner's clients, both in Parse Partout):
  - the recorder's client: `/pp erreurs` shows « Partage des banques », its `BK` goes out (the
    other client's `ParsePartoutDB.bankAnnounces` holds it after a `/reload`);
  - the other client, allowed to see that bank: within about 5 min, `/pp banque` shows it, the
    same fingerprint on both; `ParsePartoutDB.banks` holds it;
  - a character not allowed to see it never receives it; Bugsy shows nothing on either;
  - a new deposit, recorded again: the other client picks it up after the 10 min cooldown.
- **The trial** ran on the owner's two accounts (2026-12-17, #189): recording, announcing and
  the pull worked, the same fingerprint on both. The owner then chose to ship B, C and D in one
  release (section 1).
- **D1 (the window, section 7):** `BankTabs.lua`, `BankPanel.lua`, `BankDemo.lua`;
  `Live.Banks`, `Live.Want`, `Live.OnChange`; `/pp banque` opens the window, `/pp banque texte`
  keeps the text; the Annuaire's « Banque » button. The background pull stays.

  Its in-game checklist (`/pp demo banque` on a dev build first, then the owner's two clients):
  - `/pp demo banque`: the window's look (the vault's frame, crest, slot columns, side tabs and
    bottom tabs, against the vault itself), Un onglet and Côte à côte, the rail with « Autre », the
    arrows in Côte à côte, the search dimming, the tooltips with « Dans la banque : N », Maj-clic
    and Ctrl-clic on a cloak with a suffix, the window moved and its place kept after `/reload`;
  - the Annuaire's « Banque » button left of Groupes (or of Équipes when Groupes is hidden);
  - the real banks: the guild's and a core's, the header (guild, gold, age, the recorder in the
    tooltip), the bank tabs, the live tabard on the guild's own bank;
  - opening on a bank whose newer record is announced: « Mise à jour en cours… », then the new
    snapshot without reopening;
  - combat or a loading screen: the window closes and won't open, one line says why;
  - on the bank alt outside Parse Partout: the account's banks, the guild bank with its rank;
  - Bugsy shows nothing.
- **D2 (section 7.7):** the side tab on `GuildBankFrame`:
  - at Parse Partout's vault: the tab under the last bought tab, the logo, its tooltip; a click
    opens the guild's bank at your rank, docked to the right of the vault, the tab checked; a
    second click closes it;
  - the leader's purchase tab, the logs and the money log (tabs disabled, not hidden): the tab
    stays under the lowest one shown;
  - the vault closed: the docked window closes; `/pp banque` then opens it at its own place;
    a dragged window keeps its new place;
  - a smaller screen (or a higher UI scale): no room to the right, the window at its own place;
  - on a bank character at a core's bank guild's vault: the tab opens that core's bank, its
    empty state before any record; another guild's vault: no tab;
  - combat at the vault: the tab hides, and comes back after;
  - Bugsy shows nothing.

## 12. Settled with Codex, and the owner's open call

- **Forged snapshots:** accepted for a display, with structure, size, stamp and hash checks; who a
  snapshot is sent to never depends on trusting one.
- **The guild bank's store:** one snapshot per recorder rank, one transferred: the newest the asker
  may see.
- **Category tabs:** fixed defaults in v1; Single, Combined, search and Other kept.
- **For the owner:** are Parse Partout's guild bank rights nested by rank (every tab a rank can
  see, every higher rank can see)? If the guild master confirms, the rank rule becomes "the
  recorder's rank or higher"; otherwise it stays "the same rank".
