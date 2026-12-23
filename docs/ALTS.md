# Alts detected by the addon and shared with the guild (#5)

The plan for #5, agreed with Codex over four rounds (2026-12-16, gpt-6.3-astra at xhigh, every
source read: this repo, LibAccountSync, AltStable's sync docs, the reference addons, the 71427
API dump, the porting guide, Blizzard's UI source). F1 to F17 name its findings where a rule
answers one. Delivery is four PRs, `Part of #5` (section 6). PR A, the probe (#174), came first.
Its run on the owner's two accounts (2026-12-17, build 71427; `docs/FOREVER-PROBE.md`, "Alts
(#5): the comptes procedure") cut the detection sources to two: the account's own record and
Battle.net while both characters are online (section 1).

## Context

Today the Annuaire links alts only from public notes: `Directory.LinkOf` and `Directory.Build`,
the "wing it" fuzzy rules in docs/ANNUAIRE.md under "Alt links". Notes are missing, stale or
ambiguous. Issue #5 asked for manual offer/confirm links. The owner now wants them **detected
automatically**:
- the characters of the same WoW account;
- the characters on the player's other WoW accounts of the same Battle.net account (the owner has
  several).

Rules:
- Each player controls their own set: they pick the main and drop a character that isn't theirs.
- The default main is the character with the highest guild rank.
- The links are **shared with every guildmate running the addon**: guild characters only, and no
  officer override.
- Notes stay the fallback for players without the addon.
- **Nothing syncs in combat**: nothing may slow the game.
- The transport is meant to be reused by later guild features (raid cores #4, announcements), so it
  is built generic and small.

Owner decisions (2026-12-16):
- Sharing is **on by default**, with a kill switch.
- The probe may call the account API on the whole roster. For characters that aren't the owner's,
  it records only a count of "true".
- Raid invites use the addon's links, with notes as the backup (section 3).

Owner decision (2026-12-17, after the probe): a player whose two accounts' characters are never
online at the same time gets **no automatic link** between those accounts; notes stay their
fallback. The owner expects this to be rare: playing both accounts at once is the point of having
two.

Owner decision (2026-12-17, on #181): AltStable stays an optional source, **as long as the addon
detects on its own and never relies on it**. Without AltStable every other source works, and the
tests form a household with it absent.

## Facts the design rests on

- **`ParsePartoutDB` is account-wide** (`## SavedVariables`). It already holds `craftersOwn`
  (`ParsePartout.lua:67`), the account's own characters, which `CraftersLive.Live.Own` reads.
  GRM detects same-account alts the same way (`GRM_AltManagement.lua:906-965`). Nothing in it
  works across accounts.
- **Battle.net across accounts (measured, PR A, 71427).** With both characters online,
  `C_BattleNet.GetAccountInfoByGUID` on the other account's character gives the player's own
  BattleTag and `bnetAccountID`, and `gameAccountInfo.playerGuid` is the GUID asked, in both
  directions.
  - **Only while it is online:** within 30 s of a logout, and for the character switched away
    from, the answer is nil. Nothing stale, and no old GUID is tied to the new character.
  - It answers right after login, before the roster arrives. Our own `GetAccountInfoByGUID` may
    still be nil then, but `BNGetInfo()`'s BattleTag is readable: compare with that.
  - About 3 other guildmates answer at any time (Battle.net friends); none ever shared the
    owner's BattleTag.
  - The events: `BN_FRIEND_INFO_CHANGED` 6 to 25 times per logout or switch,
    `BN_FRIEND_ACCOUNT_ONLINE` once on a switch, `BN_INFO_CHANGED`; the club's
    `CLUB_MEMBER_PRESENCE_UPDATED` never fired.
  - Earlier: AltStable `docs/SYNC-DISCOVERY.md:267-279` (70124), the same with both online; one
    side's presence stayed blank for 16+ min there (`:29-46`), not seen in PR A's run. Game-account
    ids are client-local.
- **AltStable's provenance** (`AltStable.GetCharacterProvenance`, its `docs/PUBLIC-API.md`),
  an optional source with no dependency. Its two owned kinds differ:
  - `self`: a character of the WoW account logged in here, scanned by this client;
  - `own-account`: a character of the player's **other** WoW account, which LibAccountSync proved
    theirs over Battle.net and which said so first-hand. AltStable keeps it, so it holds offline.
  - Today's `API.AltStableOwns(guid)` (`Compat.lua:165-178`) folds both into one boolean. PR C
    replaces it with an adapter that returns the kind (Codex on #178).
- **`C_AccountInfo.IsGUIDRelatedToLocalAccount(guid)` is "this is me" only (measured, PR A,
  71427):** true for the logged-in character from the first second, false for every other
  character of the same WoW account, of the other account, and of everyone else. Not a source.
- **The guild club knows nothing more (measured, PR A):** `ClubMemberInfo.isSelf` is true only for
  the logged-in character, and `bnetAccountId` is nil for everyone, the player's own characters
  included.
- **Nothing on the client knows an offline character of another account**, nor one of the same
  account that this account never logged in with the addon, unless AltStable proved it
  (`altown`). Otherwise those arrive only through a claim (section 2) or the account's own record
  (Codex on #178).
- **The cost is negligible (PR A):** 100 calls of either API take about 0.07 ms.
- **The Armory can't help.** The Battle.net web API groups characters by account only through
  `/profile/user/wow`, which needs each player's own OAuth.
- **GUILD addon messages:** 255 bytes; the sender is "First Surname"; `Comm` resolves the sender
  to exactly one roster row and drops its own GUILD echo (`Comm.lua:115-117`).
- **ChatThrottleLib v32:** 800 B/s shared, a 4,000 B burst. `Comm.Send` and its queue guard are
  hardwired to NORMAL (`Comm.lua:20-21, 62-100`).
- **Lessons** (AltStable AUDIT/RUNBOOK, LibAccountSync PLAN, GRM's changelog, the reference
  addons):
  - key by GUID;
  - revisions only grow, and older loses strictly;
  - never prune on an uncertain read;
  - keep unknown fields, and treat a newer store as read-only;
  - a link counts only when both sides say it;
  - the player's own household comes from local evidence only;
  - keep claims long;
  - never send the BattleTag.

## Design

### 1. Mine: the household, decided on each account (local evidence only)

`ParsePartoutDB.altsMine` (schema `v = 1`; the switch is the separate setting `alts`, F13). It
holds:
- `chars[guid] = { name, src, seen, from? }`;
- `excluded[guid] = at`;
- `main = { guid | "-", at }`;
- `rev`.

**Direct** sources (`src`):
- `account`: the logged-in character, written once a complete roster read has its GUID (it also
  seeds from `craftersOwn`);
- `bnet`: an online guildmate whose `GetAccountInfoByGUID(guid).battleTag` equals ours
  (`BNGetInfo()`, both non-empty, not secret), and whose `gameAccountInfo.playerGuid` is that GUID
  (an absent `playerGuid` is accepted, a different one refuses; PR A measured it present and
  matching);
- `altstable`: AltStable says `self` (this WoW account);
- `altown`: AltStable says `own-account` (another WoW account, proven by LibAccountSync; it holds
  while that character is offline).

**Imported** (`src = "via"`, `from = <direct char>`): a member that a first-hand claim (section 2)
of a **directly proven** character marks as **direct on its own account**. Rules for imported
members:
- never imported from another import;
- dropped when their `from` is excluded or revoked, or when `from` publishes a newer claim that no
  longer lists them as `d` (an `i` there withdraws the endorsement);
- never a source of preferences;
- **still a candidate for direct proof** (F8). A Battle.net proof upgrades it to `bnet`, an
  AltStable `own-account` one to `altown`, either ending its dependency on `from`.

PR A measured that `IsGUIDRelatedToLocalAccount` knows only the logged-in character (the `local`
source planned here is cut), and that Battle.net sees only online characters. So, unless
AltStable proved them (`altown`), the other account's offline characters arrive only as `via`
imports.

**Battle.net checks** (F8). Candidates are the online roster members that are not excluded and
are not already direct. Each is checked:
- when its claim arrives;
- on `BN_FRIEND_INFO_CHANGED` and `BN_FRIEND_ACCOUNT_ONLINE`, coalesced to one pass a second
  (PR A: they fire as the other account's character logs in, out or switches);
- on a complete roster read where a candidate came online;
- at 1, 3, 10 and 20 min after login.

A pass costs well under 0.1 ms for the whole online roster (PR A), so it needs no pacing; it never
runs in combat. When a proof arrives, the latest claim
already held from that GUID is applied.

**Revalidation** (F3). A `bnet`, `altown` or `via` character's claim may bring new members or a
main preference. Before it is used, that character is checked again when it is online.
- A **positively different** BattleTag (both readable, not secret) revokes it: `revoked[guid] = at`.
  Its imports go, and a revoked GUID is ineligible for publication, ownership, preference adoption
  and the local household until a new positive Battle.net match proves it again.
- `revoked` is kept apart from `chars`, so pruning never clears it.
- A revocation changes the published content, so `rev` advances (F3). Test: a confirmed A–B pair;
  B's ownership is contradicted while B keeps listing A; the pair breaks.
- AltStable's sticky provenance can't undo a revocation. Only a new positive Battle.net match
  can.
- A blank, missing or secret answer is unknown and changes nothing.

**Exclusion wins** (F2):
- An excluded GUID is never rediscovered by any source, never a source itself, and not
  reinstated at login. Options has an undo.
- Excluding the selected main sets the main back to automatic with a new `at`.
- **An excluded character, when it is the one logged in, publishes only a withdrawal** (section 2,
  "Withdrawal"): never the household.
- On the player's own client, an excluded character is never joined to the player's person by a
  note, and `CraftersLive.MineChar` says no for it. Other guildmates keep their ordinary note
  fallback: a claim's silence can't veto a note elsewhere.

**Nothing is removed on unknowns.**
- A character is published only while it is in the latest complete roster.
- `chars` entries leave only by exclusion, or after 180 days in no complete roster.

### 2. The claim: what each logged-in character says

`AL 1 <rev> <main>@<mainAt> <member>...`
- Each member is `d<guid>`, direct on the sender's **own WoW account** (`account`, `altstable`),
  or `i<guid>`, on another account (`bnet`, `altown`, `via`). Only a `d` can be imported (section
  1), so an AltStable proof of another account is never passed on as first-hand (Codex on #178).
  GUIDs are compact (`serverId-hex`).
- The members are this household's characters in the current complete roster that are neither
  excluded nor revoked, the sender included.
- A member list too long for one line is split over at most 3 lines, through the transport's
  multipart (section 4).

**Time**
- `rev` uses the server clock, `GetServerTime()`: `rev = max(stored rev + 1, now)`. It is
  persisted, and bumped on every change of the published content.
- `mainAt` follows its own monotonic rule: a choice, automatic included (`-@T`), is stamped once
  when the player makes it.
- An account adopts a newer `main@mainAt` from a first-hand claim of a **direct** character
  (bnet, altstable, altown), keeping that timestamp.
- Equal `mainAt`: the lower canonical value wins (`-`, then the GUID text), so every account and
  client converges (F4).
- Timestamps more than 5 min ahead of the receiver's `GetServerTime()` are refused.

**Withdrawal** (F13, F15): `AL 1 <rev> -@0 d<self>`.
- It lists the sender alone. The reserved `-@0` means "no preference supplied", so it never
  discloses or overwrites a main.
- Its `rev` is strictly newer and persisted. The household, the exclusions and the main choice
  are kept untouched.
- It is sent:
  - when the player turns sharing off;
  - when an excluded character is the one logged in;
  - **while sharing is off, by each character of the account at its next login**, once, if its
    last published claim (`altsMine.published[guid] = { rev, withdrawn }`) isn't already a
    withdrawal. This ends the live state character by character; it is bounded to one line per
    character, ever.
  - The precise rule (Codex, round 4):
    - A character that never published has nothing to withdraw.
    - A character already withdrawn stays silent.
    - Only a **successful** send marks `withdrawn`.
    - Ordinary participation stays off throughout.
- The disabled generation's departure guard lets **only that one message** through. It is
  cancelled on a guild change or when sharing is turned back on.
- The next ordinary claim takes a higher `rev`.

The Options hint: turning sharing off withdraws this character's claim now, and each other
character's of this WoW account when it next logs in. The switch is saved per WoW account, so the
player unticks it on each one (Codex on #190). Guildmates who were offline keep the old links until a newer
claim reaches them.

### 3. Resolution on every client (pure `Alts.lua`)

**Inputs**
- the newest **first-hand** claim per claimant;
- the local character's own current claim, fed in directly since its echo is dropped (F9);
- this account's other characters' claims as they last went out, kept with their text in
  `altsMine.published` (#187): for the same reason no client ever hears them, and without them
  a player's own household would never be confirmed on their own client. Not a withdrawal,
  not a character the player excluded since, and not one a complete read saw leave (marked
  `left`, F10) until that character's next claim goes out;
- vertices restricted to the **current complete roster** (F10).

**Departures** (F10)
- A departure seen on a complete read retires the claimant's claim. Its rev floor is kept, and
  its buffered lines and unfinished assemblies are discarded.
- A character who rejoins needs a fresh claim. A first-hand claim heard during the new membership
  whose `rev` **equals** the floor reactivates it; an older one is refused.

**Claim precedence.** Newest `rev` wins. On equal `rev` with different content, the
lexicographically lower canonical text wins.

**Households: pairwise mutual cliques, built greedily and deterministically** (F2):
- A and B agree when A's claim lists B and B's claim lists A.
- Seeds are taken in order of claim `rev` (newest first), then GUID.
- A seed takes, in the same order, each claimant that agrees with **every** member already
  admitted.
- The cap is 24 characters, applied in that same order.
- Admitted characters leave the pool.
- A household of one is no household: the character falls back to notes.

**The main**
- The newest `main@mainAt` among the household's **direct** claims, when that main is in the
  household and on the roster.
- Otherwise the automatic main: the lowest rank index, then the highest level, then the name, then
  the GUID.
- A selected main that is absent for now gives the automatic main for display; the saved
  preference stays.

**Merging into `Directory.Build`** (F5). Households are fixed first, and their members are
**locked**: no note pass may give a locked character a `mainOf`, nor make one the target of a
reversed loose link.
- A note link (explicit or loose) from an unlocked character to a locked one resolves to the
  household's main.
- A loose note whose reversal would make a locked character an alt links nothing.
- `asName` and `NoteTeam` are still computed for every note, so team words keep their meaning.
- Unlocked characters follow today's rules unchanged.
- `c.linkSource = "addon"` drives the tooltip line "Lien confirmé par l'addon".

**Role, team and raid invites** (F11; the owner, 2026-12-16: raid invites use the addon's links,
with notes as the backup). There are two kinds of person, by where their links come from.

**A person built from notes only** follows exactly today's rules: role and team from the main's
rank and note, the main being the note main. No regression is possible for players without the
addon.

**A person built from an addon household:**
- Each character keeps its own role (`RoleOf` its rank) and its own `noteTeam`.
- `p.lead` is the highest-ranked character, in the automatic main's order. `p.lead`'s role gives
  the person's section, and its rank fills the row's "Rang · Équipe" and drives the rank sort. The
  chosen display main (`p.main`) never moves a section or a role.
- `p.teamChar[t]` is the person's highest-ranked character whose own role is leader or raider and
  whose own note names team t.
  - The person is listed in `model.teams[t].leaders/raiders` for every t it carries, by that
    character's role. This is "a player in two cores", #5's goal.
  - **Leadership comes only from leader characters** (F11): `p.leads` is the team of `p.lead`'s
    own note when `p.lead` is a leader, else nil. A raider's team never implies leadership.
  - `p.team` (the raider section and the row) is `p.lead`'s own team when it is a raider, else
    the first raider `teamChar` by rank.
  - Each character's own leadership is `c.leads = c.noteTeam` for a leader character.

**`CoreLeadGate.Mode`**, for an addon household only (a notes person keeps today's rules). The
logged-in row's own rank decides the role, as today.
- A raider's team is its own note's team when it has one, else its person's `p.team`. So an
  officer's Bleu raider alt keeps raider mode for Bleu.
- A leader's assigned team (`CoreInviteTab`'s `person.leads` read, `:154-162`, and `CoreLead`'s
  `TeamFor`, `:24-43`) is **the logged-in character's own `c.leads`**. Without one, the existing
  picker shows.
- So:
  - an officer without a team never "leads" its raider alt's Bleu;
  - of two core leads in one household, each logs in to its own team.
- Tests extend `test_core_invite_ui.lua:659-674, 769-827`.

**`CoreInvite.People` for team t:**
- The entry's anchor is `p.teamChar[t]` (for a notes person, `p.main`, as today). Every other
  character of the person is kept in the frozen entry, the display main included, as its alts.
- `where` is `"main"` when the anchor is online, else the online alt (`ActiveAlt` over the
  others), else offline.
- So a raider online on its raid character is never an unticked "alt" because of the display
  main, and an offline bank alt is never the invite target.
- **The entry's key** (F16):
  - For a notes person it is `p.guid`, as today.
  - For a household it is **independent of the display main and the team anchor**: the lowest
    confirmed member GUID.
  - Pending-invite protection also matches the entry's **GUID set** against the pending GUIDs,
    so a key change (a member joining, a main changed, another team's anchor) can never send a
    second invite.
  - The tab's untick choices are kept per GUID (unticking marks each GUID of the entry). An entry
    is unticked when any of its GUIDs is, so a relink never silently re-ticks a person.
  - Tests extend `test_core_invite.lua:596-606` (a display-main change and a cross-team restart
    while an invite is pending) and `test_core_invite_ui.lua:560-577`.
- **The Équipes drawer** (`Drawers.lua:238-258`) shows each team's entry on the same anchor
  (`p.teamChar[t]`, its online alt).

**`CraftersLive.MineChar`.** Addon links count as non-guessed. A character the player excluded is
never "mine", whatever the notes say (F2).

**Tests.** Every consumer test (`test_core_invite*.lua`, `test_core_invite_ui.lua`,
`test_crafters*.lua`) gets a notes-only fixture asserting today's output unchanged. Household
fixtures cover:
- an officer with a Bleu raider;
- a raider with a Member bank alt as display main;
- two teams in one household.

**Rebuilds** (F12)
- `Roster.Relink()` rebuilds the model from the held complete rows, only when the **effective**
  households or mains change: never for a duplicate or a refresh.
- It notifies `"rows"` once, out of combat, after world entry, coalesced to at most one per
  second.

### 4. The transport: `Share.lua` (pure core) and `ShareLive.lua` (client)

A small shared transport. Each feature (topic) defines its own authority and merge rules.

**Records**
- A line counts only on GUILD, from exactly one roster member, and only in the live home guild.
- For AL, the claimant is the sender: **first-hand only, no relaying, no digests, no election**
  (F1, F7).
- Accepted limitation: a newcomer learns a household only from its characters' own claims.
- The store is kept per topic:
  - `ParsePartoutDB.altsClaims[guild][guid] = { rev, text, heard }`, schema-versioned;
  - a newer version's store is read-only, and unknown fields are kept.

**Sending**
- Its own claim goes out once a session, at a random 20-60 s after the last loading screen, and
  10 s after a change (debounced).
- **The ask** (F7): once a session, after its own claim, `AQ <topic>`, unless an `AQ` was heard in
  the last 10 min.
- **The obligation** (F7): an `AQ` heard creates **one** pending answer per topic, unless one is
  already pending (later asks coalesce into it).
  - It is reserved before its jitter is scheduled.
  - It is paid by the client's own current claim after a jitter of 2-30 s. If a cooldown is
    running (its claim sent less than 10 min ago), it is paid when the cooldown ends.
  - Any ordinary claim this client sends after the ask pays it too.
  - An answer never answers an answer; an `AQ` is never answered by another `AQ`.
- All of it goes on GUILD (everyone benefits), at BULK priority. With 60 clients online that is at
  most one claim each per cooldown.

**Multipart** (F14)
- Lines are keyed by topic, sender GUID, rev and part count.
- At most 3 parts and 765 bytes, checked before any allocation.
- Conflicting duplicates are rejected.
- At most 8 open assemblies, timed out after 30 s.
- Only a complete, validated record is committed.
- Members are split on whole GUIDs, and `Wire.Encode` does the final byte check.

**Lifecycle guards** (F6)
- `Comm.Send` takes the priority, and `guardQueued` finds the message in that priority's pipe.
- At departure it rechecks:
  - combat (`InCombatLockdown`);
  - chat lockdown;
  - the live guild;
  - the topic's switch;
  - the loading generation.
- **Only the current claim leaves** (F17):
  - Each claim's sends capture its published `rev` in their `still()`. Every multipart line and
    every raw-pacer line is covered.
  - The moment the effective published content changes (an exclusion, a revocation, a departure
    on a complete read, a main change), the current `rev` is invalidated, **before** the
    debounced new claim is built.
  - So a queued older claim never leaves, as `Groupes.lua:370-371` does for listings.
- **Checked before submitting, never after** (F6): a guarded send goes through ChatThrottleLib only
  when the loaded copy's queue is the shape the guard knows (v32's `Prio[prio].ByName[queue]`
  with `msg.f`), checked before the call.
  - Otherwise the transport's own pacer sends raw (`C_ChatInfo.SendAddonMessage`, one line per
    0.5 s), each line checked at the moment it leaves.
  - So no line can leave unguarded.
- `test_ctl.lua` covers BULK, a throttled retry, and a fake library whose queue can't be inspected:
  nothing goes to it, and the pacer's lines are checked as they leave.

**Combat and loading screens** (the owner's rule):
- Nothing is sent, asked, answered, scanned or rebuilt.
- Lines heard meanwhile are kept raw, at most 200, the oldest dropped.
- They are processed a few per frame after `PLAYER_REGEN_ENABLED`, and after world entry when a
  loading screen ended without one.
- A switch or guild change discards them.

**Prune.** A retired claim keeps only its rev floor. Floors older than 180 days are dropped. The
cap is 2,000 per guild.

### 5. Settings and UI

- **The kill switch** `alts`, « Partager mes personnages avec la guilde », on by default. It is the
  first setting on a new Options page, **Alts** (#67).
  - Off: one withdrawal (section 2) ends the live state. After that nothing is sent, received or
    recorded, and the Annuaire immediately reads notes only.
  - The data tables are never cleared by the switch; only the withdrawal's `rev` is persisted.
- **Under it**, the player's characters in the guild, each with:
  - its source: « même compte » (`account`, `altstable`), « autre compte Battle.net » (`bnet`,
    `altown`, `via`), with « (AltStable) » when AltStable proved it;
  - its state: « détecté » (this account's evidence), or « confirmé » once its own claim lists this one back (F9);
  - « Pas à moi », with an undo.
- **The main:** a radio group, « Automatique (rang le plus élevé) » plus each character.
- The Annuaire's tooltip has its new line, and `/pp erreurs` reports the module's state.
- French first, Québec French where it differs.

### 6. Delivery (`Part of #5`)

The plan doc is `docs/ALTS.md`, written from this plan and shipped with PR A.

**A. Probe.** Done: #174, run on the owner's two accounts 2026-12-17 (71427); results in
`docs/FOREVER-PROBE.md`, and sections 1 and Facts follow them.
`Tools/PartoutProbe/Comptes.lua`, `/fp steps partout comptes`, on the owner's
characters on two accounts. Never log BattleTags or account ids: labels, equalities, availability
and secret status only. It measures:
- `IsGUIDRelatedToLocalAccount` on his characters: same account and other account, online and
  offline, including ones not played in this client session. Sampled at cold start, after a
  `/reload` and after a character switch, right away and after the roster settles.
- The count of trues over the rest of the roster.
- `GetAccountInfoByGUID` on his other account's character, in both directions, and as the other
  logs out or switches characters: the BattleTag's equality and `gameAccountInfo.playerGuid`.
- Which presence events fire.
- `ClubMemberInfo.isSelf` and `bnetAccountId` on his characters.
- Elapsed time and allocations of a roster scan for each predicate, at several batch sizes.

- For step E (#63), listening only from load: what a chat line's sender GUID is (secret, empty,
  plain) by chat type and context, and what the online and offline lines carry. Counts only.

Results go to `docs/FOREVER-PROBE.md`. Then the plan is cut down to the sources that work.

**B. Transport.** `Share.lua`, `ShareLive.lua`, the `Comm.Send` priority and its guard,
`tests/test_share.lua` (several clients on a simulated GUILD) and `test_ctl.lua`. No feature uses
it yet.

**C. Alts core**, in two PRs, so each is small enough to review:
- **C1:** `Alts.lua` (the household, the claim, the resolution) and `AltsLive.lua` (the sources:
  `account`, `bnet`, `altstable`, `altown`, and `via` imports; the checks, the switch and its
  withdrawal). `API.AltStableKind` keeps AltStable's two kinds apart, and `API.BnetMatch`
  compares BattleTags. The setting `alts`, with no Options page yet (D). Claims are exchanged and
  households resolved, but nothing uses them yet. Tests: `tests/test_alts_core.lua`.
- **C2:** the `Directory.Build` merge and `Roster.Relink`, the persons' roles and teams, raid
  invites, the Équipes drawer and `CraftersLive.MineChar`, and the tooltip's « Lien confirmé par
  l'addon ». Every notes-only test stays as it was (no change to today's output); the household
  fixtures (an officer with a Bleu raider, a raider with a Member bank alt as display main, two
  teams and two core leads in one household, locked and isolated characters, a relink while an
  invite is out) are in `test_directory.lua`, `test_core_invite.lua`, `test_core_invite_ui.lua`,
  and end to end (claims to the directory, combat, « Pas à moi ») in `test_alts_core.lua`.
  - As built: `AltsLive.Links()` gives `Directory.Build` the households, the player's excluded
    characters (`isolated`) and a signature; `Roster.Relink()` rebuilds the held model only when
    the signature changed, out of combat (else at `PLAYER_REGEN_ENABLED`), and notifies `"rows"`
    once (AltsLive's `OnChange` already coalesces to 1 s). A household with fewer than two
    characters on the roster, or whose main isn't there, is ignored. A locked character's note
    links nothing, and a note naming one links through the chains to its household's main; the
    households' own links are applied after the notes, so no loose reversal can move them.

**D. UI.** The Options page, the tooltip, `Locale.lua` (French, then English), the README, the
CHANGELOG, and `Releases.lua` regenerated. As built (the page is « Alts et discussion » since #285): the page **Alts** follows the Annuaire's: the switch and
its hint, then « Vos personnages dans la guilde », a scrolling list (`AltsLive.Characters()`:
this character first, then by name; the excluded ones too, never a revoked one), each row the
main's round button (« Automatique » on top), the name, its source and state, and « Pas à moi »
or « Annuler ». It follows `AltsLive.OnChange` while shown. The tooltip line shipped in C2.
`/pp erreurs` says « Alts : … » (`Live.StateText()`). Tests: `test_alts_core.lua`.

**E. Mains in chat** (#63, its own plan and PR, `Closes #63`; the owner, 2026-12-16, hand-off on #5):
a guildmate's main shown when they speak on an alt, from C's links and D's chosen main, its own
switch, off by default. The probe's A6 and A7 measure what chat lines carry, so E needs no second
run.

## Verification

- `pwsh tests\run.ps1` is green, and every new test is mutation-checked.
- **Simulated guild tests:**
  - a one-sided claim links nothing;
  - forged claims (X lists A) link nothing;
  - F2's three-claim table leaves C out;
  - two accounts choosing mains in the same second converge;
  - the first discovery, the second character's login and the first character's return;
  - leaving and rejoining needs a fresh claim;
  - a loose note can't take over a household (F5);
  - nothing leaves in combat, at BULK or NORMAL;
  - the kill switch off restores notes and sends one withdrawal, `-@0`, newer rev, the main kept;
  - multipart limits hold;
  - an excluded character logged in sends only a withdrawal, and its old `Main:` note doesn't
    rejoin it on the owner's client;
  - a positive BattleTag contradiction revokes a source and its imports, while a blank one doesn't;
  - a `via` character proven directly survives its source's exclusion;
  - an `AQ` during the cooldown still gets one answer, and many asks still get one;
  - an equal-rev claim after a rejoin reactivates, and a pre-departure buffered line doesn't;
  - raid invites: the notes-only fixtures are unchanged, and the household fixtures (officer +
    Bleu raider, raider + bank-alt display main, two teams) match section 3.
- **In game**, on the owner's two accounts:
  - Options lists both accounts' characters;
  - the other client shows them as one person with « Lien confirmé par l'addon »;
  - nothing shows in Bugsy;
  - the probe log shows nothing sent in combat.
