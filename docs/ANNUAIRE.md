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
  kept): `Guild Master`, `Conclave`, `Officier`, `Core Lead` lead; `Raider` raids; `Member` is a
  friend of the guild. Rank index 0 always leads, whatever its name. Any other rank goes to
  **Rangs non reconnus**, never mapped silently.
- **Teams**: a note names a team when exactly one distinct team word (`gris`, `vert`, `bleu`,
  `mauve`, `noir`) is among its words. Punctuation, UTF-8 dashes and quotes split words; accented
  capitals are lowered. `Vertigo`, `Noirâtre` and `Parse Vert/Bleu` name none.
- **Alt links** come first: a note `Main: <name>` (case-insensitive) names a main. The name must be
  exactly one roster row, not the alt itself, not an alt in turn. Anything else (missing,
  partial, ambiguous, self, chain) puts the alt in **Alts à relier**.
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
- **Filters**: a character passes when it meets every ticked filter (online; level = the client's
  cap). A person shows when one of its characters passes. Header counts are online persons over
  all persons, after the level filter but not the online one. Search is literal, on names, main
  or alt; it only matches characters that pass the filters. An alt match shows its main with that
  alt open, without changing the saved expansion.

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
- **Collecting**: a `VR` counts only by WHISPER, for the current nonce, once per GUID, until 15 s
  after the query left. Reports are saved by guild and GUID (`ParsePartoutDB.versions`), pruned
  after 60 days, 1000 at most.
- **Statuses**: an answer is **À jour** or **À mettre à jour** against a verified target, else
  **Version déclarée**. An online character from the snapshot that didn't answer is **Sans
  réponse**. Others show their **Dernière version connue**. **À relancer**: online and outdated or
  unanswered. "Not installed" is never claimed.
- **Dev builds**: `Tools\deploy.ps1` writes `## X-Dev: 1` into its copy of the TOC, and
  `-Version 0.2.0` stamps a test version. A dev build shows Versions to any rank. Other clients
  still answer only a leader rank, so a Member's dev check gets no answers.

## What the tests cover

`pwsh tests\run.ps1`, every new test mutation-checked:
- `test_directory.lua`: ranks, team words, alt links, sections, `Flatten` (search, filters, counts).
- `test_version.lua`, `test_versions.lua`: parsing, the marker, statuses, the wire format; the protocol on a fake
  GUILD/WHISPER network (ranks, nonces, throttles, floods, late and duplicate answers, a guild change).
- `test_roster.lua`: the complete-roster gate, the last complete read, lookups, another guild.
- `test_comm.lua`: ChatThrottleLib's callback and timeout, the raw fallback, refused sends,
  secrets, the prefix, our own echo, the target read, a check end to end on the stub client.
- `test_ui.lua`: the tab on a fake `CommunitiesFrame` that fails on any field write; with GuildSpy's
  tabs; hidden on mode change, window hide and club switch; the list, search, filters, the
  incomplete-roster notice; both drawers inside and outside (left fallback); the window.
- `test_methods.lua`: every widget method the panel, drawers, tab and window call exists on the
  pinned build (mixin methods allowed with their source).

## In-game checklist

Deploy with `pwsh Tools\deploy.ps1` (add `-Probe` for the probe, `-Version 0.2.0` for a test
version), then `/console scriptErrors 1` and `/reload`, which loads the new texture
(`Media\Portrait.tga`) too. Bugsy catches the errors: read `!Bugsy.lua` after a `/reload`.

**One client**
- [ ] The **Annuaire** tab shows under Blizzard's guild tabs (and under GuildSpy's, when loaded),
  only while the guild is selected; it hides on a community.
- [ ] Clicking it shows the directory over the content; Blizzard's tab unchecks. Any Blizzard tab,
  and GuildSpy's tabs, hide it. Closing the window hides it.
- [ ] With the tab open: sort the roster, edit a note, change a rank (if allowed): nothing blocked,
  no taint error.
- [ ] `/pp` opens the window with the emblem as its portrait; Esc closes it; it moves and keeps
  its place.
- [ ] Sections, counts, colours, class names in the client's language; "Sur *alt*" on an offline
  main.
- [ ] Search an alt: its main opens with it. Filters: online, level 60, both.
- [ ] Équipes: slides out on the right; with the window near the right edge, on the left. Inside
  the guild tab, it slides in and the list narrows. Closing keeps search and expansion.
- [ ] Blizzard's "Show offline members" unticked: the directory still lists everyone (the box
  only filters Blizzard's list). If it doesn't, that's the probe's census to read.
- [ ] Versions (dev build): the target from the Guild Information text, "Vérifier", the countdown,
  the end; the own version listed.
- [ ] In combat: the panel opens and scrolls; no error.
- [ ] `/pp langue en` / `fr`: every open text follows.
- [ ] On a character outside Parse Partout (another guild or none): no tab, and `/pp` prints
  "L'annuaire est réservé aux membres de la guilde Parse Partout." instead of opening.

**Two clients** (the owner's two accounts, Member rank): `/fp steps partout annuaire` first (the
GUILD query → delayed WHISPER reply must be **seen delivered**, and the own-note test). Then the
owner's dev-build "Vérifier": the other client must **not** answer a Member. That proves the rank
check only once the delivery above was seen.

**Needs an officer**: a real leader's "Vérifier" answered by members (**À jour**, **À mettre à
jour**, **Sans réponse**), and the marker read from a leader's click.

Results go to `docs/FOREVER-PROBE.md`.
