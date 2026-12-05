# The guild group board (#6): rules, protocol, in-game checklist

The board fills a group inside the guild before anyone asks in public chat. A leader lists a
group (kind, instance, roles still needed, minimum level, note); guildmates apply with one role
and a short note; the leader invites with the game's own invite, from their own click. Players
without a group can make themselves available. It lives as a **Guilde** side tab in Blizzard's
vanilla-style group finder (`LFGParentFrame`), with a "Groupes" button in the Annuaire's header.
GUILD only, listings in memory, instances by id with the client's own names: it complements the
game's finder, it doesn't replace it.

**Status: PR A, B and C merged, PR D in review** (the applicant's line, [Voir] and sound, the
count on the tab and the minimap button, the minimap's clicks). The plan was agreed with Codex (14 rounds for sections 1-8, 3 for the V3
changes, 3 for the kill switch, 2026-12-03) and is posted on #6. The HTML mockups (V3, frames
1-17) are the approved visual and functional baseline. Delivery (`Part of #6` until the last):
- **PR A**: this document and the probe's procedures for the board (`docs/FOREVER-PROBE.md`).
- **PR B**: the protocol core (the kill switch's drain included), inert in game.
- **PR C**: the finder tab, the board, the instance data, the kill switch.
- **PR D**: alerts, counts, the minimap clicks, the [Voir] link.
- **PR E**: matching notifications.
- **PR F**: release prep, v1.2.0, `Closes #6`.

A probe result that contradicts a rule here wins: the rule changes in the same PR, and the plan
goes back to Codex. The player-facing description will be the README.

## Where the code is

The core's client dependencies are injected (`NewCore(d, carry)`, as `Versions.lua`): `send`
(Comm.Send's five arguments), `now`, `after`, `random`, `guild`, `lookup`, `byGuid`, `self`,
`group()` → `{inGroup, isLeader, size, guids}`, `myLevel`, `myRoles`, `lockdown`,
`activity(id)` → `{kind, max}` (the kind from the activity's category, `max` its
`maxNumPlayers`), `invite(name)` → `ok, err`, `serial()` (GroupesLive saves the last one in
`ParsePartoutDB.groupSerial`), `alert`, `changed`. `carry` is what `core.Disable()` returns: the
query timing a new core takes over.

| File | PR | What |
|---|---|---|
| `Wire.lua` | B | `Wire.EncodeFit`: like `Encode`, the last field cut to fit 255 bytes, never inside a UTF-8 character |
| `Comm.lua` | #3 | `Comm.Send`'s optional fifth argument `still()`, checked before an immediate send and when a queued message leaves (`"stale"`); a line reported timed out never leaves afterwards. The hello (#3) added it; PR B uses it |
| `Groupes.lua` | B, D, #75 | pure: codecs per kind, `CleanNote`, `NextSerial`, `Capacity`, `Eligible`, `NewCore(d, carry)` (B); the core's `Unseen` / `Seen` (D); the observed watermark and `d.alert("listing")` (#75) |
| `Roster.lua` | B | rows gain `offline`: true only when the flag reads a plain `false` |
| `GroupesLive.lua` | C, D | builds the core: `Comm.On` for the eight kinds, group events, the 15 s tick, the invite `pcall`, the whisper, the switch's drain; `Source()`, what the panel draws (the live board, or the demo's) (C); the applicant's line, its [Voir] link and the sound, the links' map, the count (`Recount`, `OnCount`), `OpenNew` (D) |
| `GroupesData.lua` | C | generated, pure, committed: activity id → `{ en, fr, art }`, the art a loading screen's file id |
| `Tools/groupes_data.py` | C | the generator, from the shared client tables of named builds |
| `FinderTab.lua` | C, D | the side tab, the page and its band on `LFGParentFrame`, the hooks, `Open()` (C); the tab's count, `Open(target)` (D) |
| `GroupesPanel.lua` | C, D | the board's content: the band's filters, the list and its rows, the footer (C); what the viewport shows marked seen, a click's target revealed and scrolled to, the count's filter (D) |
| `GroupesForm.lua` | C | Publier une annonce (and Modifier, Republier) and Me rendre disponible; `Letters` |
| `GroupesDemo.lua` | C | `/pp demo`, dev builds: a real core fed invented guildmates, nothing sent (below) |
| `GroupesNotify.lua` | #75 | "a group was listed": the queue, the holds, the pacing, the chat line, the ranks (below) |
| `GroupesToast.lua` | #75 | its toast: LibGlass's Pearl tinted by team, the Armory portrait (`Armory.PortraitFile`) or the emblem, its clicks |
| `Annuaire.lua` | C | the "Groupes" header button (no count) |
| `Options.lua` | C, D, E, #75 | the Groupes page (#67): the kill switch, then the alert settings under it; "Quand un groupe est publié" and its rank boxes (#75) |
| `Minimap.lua` | D | the count, its tooltip line, the clicks |
| `ParsePartout.lua` | C, D | defaults, `PP.Settings`, `/pp groupes` (`groups`), `/pp demo` on dev builds |
| `Locale.lua` | every PR | every string, French then English |

Load order: `… Versions.lua → Groupes.lua → GroupesData.lua → Hello.lua → Roster.lua → … →
Comm.lua → GroupesLive.lua → Annuaire.lua → … → GuildTab.lua → FinderTab.lua → GroupesPanel.lua →
GroupesForm.lua → GroupesDemo.lua → GroupesNotify.lua → GroupesToast.lua → Options.lua → Minimap.lua →
ParsePartout.lua`
(`GroupesData.lua` before its first consumer).

## Settings

- **The kill switch, `groupBoard`** (on by default; first on Options' Groupes page). The rule
  for every feature module (the owner, 2026-12-03): a player can opt out.
  It is read at load, before any board handler or timer starts.
  - **Off, at once**: the board's page and band close, the finder tab hides (Blizzard's tabs
    checked as before), the Annuaire's Groupes button hides, the count and its tooltip line
    clear, a pending open is cancelled. The shared opener (the button, `/pp groupes`, the minimap
    clicks, a [Voir] link) and its deferred completion check the setting; `/pp groupes` says the
    board is off and where to turn it on. The board's `Comm.On` handler returns before the core
    (the version check keeps the transport). No alerts.
  - **Live state ends through the normal paths**: the listing taken down (`GX x`), the
    availability lowered (`LX`), each open application withdrawn (`GW`, keeping its leader,
    listing `id` and `op`).
  - **Drain, then reset**: the old core keeps ticking **only its pending removals** (those just
    made and any already pending): `GX` / `LX` until sent or 7 min, a `GW` once more at the next
    clear tick; under a chat lockdown they wait for it to end. Every queued copy is checked by
    `still()` when it actually leaves: ordinary traffic only from the enabled core (no `GR`, `GL`,
    `LF` or `GQ` answer after off), a removal only while its guild generation is current and its
    record within its retry limit and deadline. When nothing is pending the old core resets.
  - **What the others see**: the entries end as usual. A removal that never leaves (lockdown past
    the deadline, a `/reload` while draining): a listing or availability expires within 7 min; a
    leader may keep an applicant row until 30 min after its `GA`, or the listing's end.
  - **Switching on** starts a fresh core at once, apart from an old one still draining. The query
    timing carries over: a `GQ` still in flight at switch-off counts as possibly sent (its timeout
    plus 60 s), so a quick off-on never sends a second `GQ` inside the gap.
  - **A guild change** drops that guild's pending removals at once, on or off.
- **Under it**, greyed out while it is off: `groupChat` (the applicant line) and `groupSound`
  (its sound), both on by default (PR D); `groupMatchChat`, the matching lines (on by default,
  PR E); a group listed (#75): `groupListedChat` and `groupListedToast`, off by default (opt-in),
  `groupListedCombat` (on by default) and the muted ranks, `ParsePartoutDB.groups.muteRanks`
  (by `Directory.RankKey`; only the muted are saved, so a rank the guild adds later is on).
- **The view**, in `ParsePartoutDB.groups`, saved only when the player sets it: the activity
  filter, the role toggles, Groupes compatibles, the sort (`sort`).
- **The role preference**, `ParsePartoutDB.groups.roles[guid]`: one of the class's roles, set
  by an explicit single choice (the role applied as, one's own chip in the form, ticking one role
  toggle); unticking or clearing leaves it. It preselects the application's role, the
  availability's roles and one's chip, where it is valid.
- **`ParsePartoutDB.groupSerial`**: the last serial this character allocated (a number, never a
  listing). Listings, availabilities and applications are never saved.

## The rules

- **Parse Partout only** (`Roster.Home()`), like the Annuaire. Outside it, no tab and nothing
  sent or answered. A guild change resets everything (`core.Reset`).
- **Posting**: solo or as group leader (`UnitIsGroupLeader`); posting lowers one's availability.
  Every rank may post and apply; no assistants. In a group and not its leader, the form is
  disabled: "Seul le chef de groupe, Hugo Sapin, peut publier ou modifier l'annonce."
- **Capacity**: the activity's `maxNumPlayers` when positive; otherwise 5 for a dungeon, 40 for a
  raid, none for "Autre" (filled only by need). One function (`Groupes.Capacity`) for posting,
  eligibility, applying and filling.
- **Counts at publishing**: size plus roles sought never passes the capacity on Publier and
  Mettre à jour. A live listing can pass it after a join from outside the board (the need is
  kept): the leader's card shows the conflict and asks to adjust.
- **Eligibility**, one function (`Groupes.Eligible(listing, me)`) for Groupes compatibles, the
  Apply action and the check at the source: not one's own listing; no live listing of one's own
  (a leader recruits, never applies); not in a group; level ≥ the
  minimum; a needed role the class can take (`UnitGetAvailableRoles`; unknown or secret → every
  role); not full; the owner not hidden as offline. At the source too: at most 5 open
  applications, 10 s since the last one to that leader.
- **Lifetime** (owner side): 60 min, **Prolonger** in the last 10 min. At the end, `GX e`.
- **Changes** (need, note, size, instance) take a new `rev`, sent at most once every 10 s.
  **Refresh** every 3 min.
- **Expiry on the receivers**: 7 min after the last message heard, checked on a 15 s tick and
  before a redraw. **Expiry is not a removal**: a later message of the same `id` brings the entry
  back. Only an explicit `GX` / `LX` retires an `id`.
- **Logoff**: an entry whose owner's row reads `offline` in a roster read **newer than the
  entry's last message** is hidden and can't be applied to; a newer message shows it again;
  expiry drops it. A missing row or a secret flag proves nothing. Every read counts, one that
  changed no row too (Roster's `same`, #89): the owner may have logged in, posted and logged off
  between two reads that both read them offline. Such a read redraws the board only when it
  hid something. One's own application to a
  hidden listing is kept, its actions disabled, and comes back with it. (P8: a logoff read offline 17 s after the last message, GuildSpy loaded.)
- **Filled**: the size reaches the capacity, or the need reaches `0/0/0` → `GX f`. A join from
  outside the board changes the size only.
- **Lost lead** (`PARTY_LEADER_CHANGED`, `GROUP_ROSTER_UPDATE`) → `GX l`, and the panel says why.
- **A `/reload` leaves a ghost** for up to 7 min: an application to an `id` the leader doesn't know
  gets `GR c` (once per applicant per 60 s), and the applicant drops the ghost: its application
  closes and that listing `id` is retired, as by a `GX` (a newer `id` of that leader stays).
- **Republier**: on the owner's own end transition to filled or expired (not when its `GX`
  leaves), the owner keeps a draft in memory: kind, activity, minimum level, note. The card offers
  "Republier l'annonce" after an expiry, and after a fill when the listing has no capacity or the
  group is below it, only when posting is allowed. It opens the form pre-filled, roles recomputed
  from the group; opening or cancelling sends nothing. Posting makes a new `id` and a fresh
  register, and clears the draft (so does `core.Reset`). A take-down (`GX x`) or a lost lead
  (`GX l`) offers nothing. Nothing is republished automatically.
- **Availability** ("Me rendre disponible"; `LF` / `LX`): one per player, refreshed, expired and
  hidden like a listing. Lowered by itself on joining any group, on posting, and after 60 min
  (unless Prolonger); a player with a listing can't raise one. Its kind `a` means any activity,
  its instance 0 any instance of that kind. Clicking a player: Chuchoter; a leader with a live
  listing also gets Inviter (a plain invite: no role tracked, the need unchanged), only for the
  availability the row showed, still current and not hidden (`core.InviteFlag(guid, id)`).
- **Chat lockdown** (`C_ChatInfo.InChatMessagingLockdown()`, or a send result 11): the owner's
  entry stays dirty and its removals pending; the next clear tick sends them. An application in
  lockdown fails at once with the reason ("Le jeu bloque les messages ici"). **A send result 3**
  is the client's throttle, not a lockdown (ChatThrottleLib normally queues before it): the same
  retry for entries and removals, and an application refused with it gives its own reason ("Trop
  de messages envoyés : réessayez dans un moment"). P6
  measured no lockdown inside a 5-player dungeon, at zone-in or in combat with trash: messages
  leave and arrive there as outside. The handling stays for a lockdown elsewhere (a boss
  encounter wasn't measured); a leader under one can't update, the listing expires on the others
  after 7 min and comes back after it ends.
- **Nothing stale leaves the queue**: a `GL` / `LF` leaves only while its `id` and `rev` are the
  entry's current ones and it isn't removed; a `GA` only while its `op` is the current
  application and still `sent` (not withdrawn, ended or joined); a `GW` while its listing is
  current; a `GQ` only while its token is current. A timeout means "not sent": `Comm.Send` never
  sends a line after reporting its timeout, so the entry stays due, a removal is retried and an
  application fails. Callbacks carry their
  operation and the guild generation, and an older one does nothing.

## Protocol

On the `ParsePartout` prefix, through `Comm.lua` (ChatThrottleLib, the live-guild check, secret
checks, our own echo dropped), in `PP1` lines (`Wire.lua`). Free kinds were chosen around the
version check's (`VQ`, `VR`) and #9's reserved ones.

| Kind | Meaning | Channel | Fields |
|---|---|---|---|
| `GL` | a listing, new or updated | GUILD; WHISPER answering `GQ` | `id`, `rev`, `kind`, `activity`, `need`, `size`, `minLevel`, `age`, `note` |
| `GX` | listing taken down | GUILD | `id`, `reason` |
| `GQ` | "send me your entries" | GUILD | none |
| `GA` | an application | WHISPER to the leader | `id`, `op`, `role`, `note` |
| `GW` | application withdrawn | WHISPER to the leader | `id`, `op` |
| `GR` | the leader's answer | WHISPER to the applicant | `id`, `op`, `code` |
| `LF` | an availability | GUILD; WHISPER answering `GQ` | `id`, `rev`, `kind`, `activity`, `roles`, `age`, `note` |
| `LX` | availability lowered | GUILD | `id` |

**Only identity and counts travel.** Level, class, main and online state come from the roster on
the receiving side; nothing names a group's members. Cadence is a constant (refresh 3 min, expiry
7 min), not a field. A later field goes in a new kind; the note stays last.

### Fields

Checked after `Wire.Decode`; a message with a bad field is dropped; extra trailing fields are
ignored. The owner checks the same bounds on posting and on every edit, so nothing is sent that
the others would drop.
- **Serials** (`id`, `rev`, `op`): 1-12 digits, from `Groupes.NextSerial`: `max(time() * 100, last +
  1)`, `last` saved in `ParsePartoutDB.groupSerial` on each allocation. They strictly increase
  across a `/reload` and a crash, and are only compared between messages of the **same sender**.
  `id` is the serial when the entry was posted (`rev = id` then); `rev` the serial of its last
  content change; `op` one application. A clock set back by hand is the documented limit.
- `kind`: `d` dungeon, `r` raid, `a` other (in an `LF`: any activity).
- `activity`: 0-999999, a `GroupFinderActivityInfo` id, checked per kind of message. **In a
  `GL`**: 0 = no instance, only with `a`, and then a note is required. **In an `LF`**: 0 = any
  instance, with any kind, no note required; a known id of another kind reads 0; an id the
  client can't resolve is kept (matched exactly, named "Autre"). Named with the client's own
  `LFGUtil_GetActivityInfoName`.
- `need`: `t/h/d`, each 0-40. `size` 1-40. `minLevel` 0-99 (0 = none). `age`: minutes since
  posting, 0-1440.
- `role`: `t`, `h` or `d`; `roles`: `^t?h?d?$`, not empty.
- `reason`: `x` taken down, `f` filled, `e` lifetime over, `l` no longer leader, `r` replaced;
  anything else reads `x`. `code`: `i` invite attempted, `d` declined, `f` refused (full, role no
  longer needed, level), `c` no such listing.
- `note`, always last: `Groupes.CleanNote` on both sides (control characters and every `|`
  removed, spaces collapsed, trimmed). Typed limits: listing 80 letters, application 40,
  availability 60. Sent with `Wire.EncodeFit`, which cuts it to fit, never inside a character
  (`%` counts 3).

### Receiving and ownership

- The sender resolves to **exactly one** roster row; the channel must be the table's (`GA` on
  GUILD, `GX` by WHISPER… are ignored).
- **A budget per sender**: 20 board messages per 60 s, by GUID; past it, ignored.
- **Entries are keyed by sender GUID and type** (one listing and one availability per
  character). An `id` is unique only per sender: the UI keys everything by (sender GUID, type,
  `id`). For each key the receiver keeps the highest `id` heard, its `rev`, and whether it was
  removed:
  - a higher `id`: a new entry, replacing the old (its applications close);
  - the same `id`: an update when `rev` is higher, a refresh when equal, ignored when lower;
  - a lower `id`, or a removed `id`: ignored;
  - `GX` / `LX` with an `id` at least the highest: removed, that `id` kept as the highest.

  Records are dropped 10 min after the entry ends or expires. Caps: 50 listings, 100
  availabilities (the oldest heard goes first, never a listing with an open application or a
  withdrawal still to send).

### Catching up: one query

A `GQ` on GUILD when our page is shown and the last one went out over 5 min ago (60 s after
leaving an instance); at most one per 60 s per session. One query token: a known failure keeps it
pending and retries; a timeout invalidates the token (a queued copy can't leave) and a new attempt
waits 60 s. **Only owners answer, with their own entries**, by WHISPER: the quota is reserved
first (one per asker per 60 s, 20 answers a minute), then a wait of 0.5-3 s, then the guild, the
asker and the entry are checked again and the answer is built from the entry as it is then.

### Applying: the contract

**An application is one `op`, never edited.** To change its role or note, the player withdraws
and applies again (a new `op`).

**The leader keeps one register per GUID seen on the current listing**: `{op, outcome, role,
note, since, invitedRole, everJoined}`, plus `alerted` and `declined` for the listing's life.
Outcomes: `pending` and `invited` (a row), `joined` (a row), `refused`, `declined`, `withdrawn`,
`expired` (no row). A group member seen in the group or a player invited from their availability
gets a register with no `op` and never a row. **A row needs the role and note of the `GA` for the
register's current `op`.** Before acting on a GUID (rules 4-7, an availability's Inviter), the
leader reads the group live: a GUID already in it goes through rule 8, and the action stops.
1. A `GA` / `GW` with an `op` lower than the register's: ignored.
2. An `everJoined` GUID is never credited twice and never gets a new row.
3. `GW` with `op ≥` the register's: `withdrawn`, its role and note cleared, the row goes; a
   withdrawal wins a tie (a `GA` of the same `op` after it is ignored). Credit already applied,
   `invitedRole` and `everJoined` stay.
4. `GA` with the same `op`: a duplicate; `GR f` or `GR d` is sent again for `refused` or
   `declined`, nothing otherwise.
5. `GA` with a higher `op`: for an `id` that isn't the current listing, `GR c`. Otherwise the
   register takes the `op` first, then in order: in the group now → rule 8, no answer;
   `everJoined` → `refused`, `GR f`; in `declined` → `GR d`; the listing's checks fail (a needed
   role, the level, not full, fewer than 30 waiting rows) → `refused`, `GR f`; else `pending`. A
   new row alerts only a GUID not in `alerted`.
6. **Inviter** acts on a `pending` row only (`core.Invite` refuses any other). In the group now →
   rule 8. In a group and not its leader → refused; solo, the invite makes the group (no
   assistants). Else `C_PartyInfo.InviteUnit` in a `pcall`
   with the roster's spelling, then `invited` and `GR i` (an invite attempted, not a success).
   `invitedRole` takes the row's role, or becomes `ambiguous` after two different roles. After
   120 s the row is `pending` again ("Réinviter").
7. **Refuser**: in the group now → rule 8; else `declined`, the GUID into `declined`, `GR d`.
8. **Joining, by membership** (`GROUP_ROSTER_UPDATE`, debounced 1 s; each unit to a GUID by
   `UnitGUID`, or its name through `Roster.Lookup`): any register in the group becomes `joined`,
   whatever its outcome. On the GUID's first membership, a single `invitedRole` drops that role's
   need by one (clamped at 0) and the listing is re-sent; none or `ambiguous` changes the size
   only. `everJoined` is then set. Membership always wins over the timer and any earlier answer.
9. A `pending` / `invited` row older than 30 min becomes `expired`, silently.

**The applicant keeps one current application per listing**: `{leader, id, op, role, note,
state, since}`.
- Apply: a new `op`, `GA` by WHISPER, state `sent`. A client failure or a timeout makes it
  `failed` (a timeout as the throttle: ChatThrottleLib's queue was full); a `GA` still queued
  leaves only while its application is `sent`.
- Retirer: cleared at once; the `GW` gets its own record, sent until it leaves or the listing ends.
- **A `GR` counts only for the current application's leader, `id` and `op`.** `GR i` → `invited`,
  its first receipt only (a 120 s timer, then back to `sent`); `GR d` → declined; `GR f` →
  refused; `GR c` → closed. A refusal frees the application's slot at once and leaves a
  dismissible result line. Terminal states stay terminal.
- A `GX` or a replacing listing closes it; its own 30 min expire it. The listing's local expiry
  is not an end: it is kept, disabled, and comes back with the listing. An ended application stays
  identifiable for 60 s, so a group update showing the leader still turns it `joined`. Joining any
  group withdraws one's other open applications. A `/reload` forgets them.

### Traffic

With 5 listings and 15 availabilities open: about 7 GUILD messages a minute for the whole guild,
plus at most one `GQ` per player per minute (normally per 5 min) and its answers. Matching
notifications add nothing.

## The UI (V3)

The approved mockups (V3, frames 1-17) are the reference; their sources are in `docs/mockups/`
(its README says how to read them). A refinement pass after the first in-game look (2026-12-03,
a design critique of the shipped board) changed the rows, the application's state, the headings,
the empty state and the forms; this section describes the result, which wins over V3 where they
differ. Every measurement is a constant at the top of `GroupesPanel.lua` (`STYLE`, `H`, `COLS`)
or `GroupesForm.lua` (`LAYOUT`): no global scaling. The page covers Blizzard's active page, never hides it; its top band is its own
frame at HIGH strata, shaped around the eye (P2 decides the arrangement; it is the gate before the
panel is coded). Our tab is our own `LargeSideTabButtonTemplate`, under the lowest side tab; every
native selection goes through `PanelTemplates_SetTab`, which our post-hook watches. No field of
Blizzard's frame is ever written.

- **Sections**: primary ones are the Annuaire's `CollapsibleHeader` bar, with +/- only where a
  section folds; secondary headers are gold text over a hairline. Browsing: **Recrutement**,
  **Joueurs disponibles**. Leading: **Mon groupe** (gold tint and edge, no toggle: the listing as
  the others see it, a hairline, then its expiry and Prolonger, Modifier, Retirer on one line),
  **Candidatures**, **Joueurs disponibles**, **Autres groupes** (folded by default); no footer.
  One's applications show on their rows, not in a section of their own.
- **Counters** right of the band's title: "11 groupes · 6 joueurs" ("11 Groups · 6 Players"),
  gold links that turn white under the pointer (no band behind them), with a native tooltip
  ("Groupes / Cliquez pour afficher les groupes en recrutement.", "Joueurs / Cliquez pour afficher
  les joueurs disponibles."); a click unfolds that section and scrolls to its header. Hidden while publishing and
  on the empty board. The demo's tag ("DÉMO") sits after the title, clear of them.
- **The empty board** is one centred welcome instead of two empty sections: "Trouvez un groupe
  dans votre guilde", what's missing, and what to do. Our scroll bar shows only when the rows
  overflow (`ScrollBar:SetHideIfUnscrollable`). When filters hide every group: "Aucun groupe ne
  correspond à vos filtres.", why, and **Réinitialiser les filtres** (every activity, no role
  narrowing, Groupes compatibles' hidden ones shown for the visit, as Tout afficher). An activity
  chosen after applies at once: the visit's override lifts Groupes compatibles only. When the
  only reason is being in a group (Groupes compatibles alone hides them all): "Vous êtes déjà
  dans un groupe." / "Vous pouvez consulter les autres groupes de la guilde." and **Tout
  afficher**, which shows them for the visit and leaves every saved filter as it is (applying
  stays refused, the tooltip says why). Each empty state keeps its own words: no group at all,
  the Activité filter, Groupes compatibles' reasons, the group. A section's column headings
  show only over rows (a folded or empty section keeps its title, count and +/-).
- **Rows** (46 px, about 7 in view): the thumbnail (54×34), then two lines, each with its own
  width (the first build bound both to the instance's, and cut most names).
  - **Line 1**: the instance name, white, 15 pt, a step smaller (14, 13) while too long, then cut;
    the columns **Taille**, **Min.** and **Rôles** on its middle, Rôles ending at the row's right
    edge. The name has everything up to Taille. Rôles has **three fixed slots**, tank, healer,
    damage, each an icon (19 px) and its count, as wide as an icon and a two-digit count: a role
    not needed leaves its slot empty (no zero, no grey icon), so each role reads down one column
    from row to row. The same slots in Mon groupe, the form's preview and the available players'
    rows (without counts).
  - **Line 2**, from the text's start to **Depuis** at the row's right end (under Rôles): the
    leader in class colour · the level (neutral) · the note (soft), "·" muted between them. The
    name and the level are whole: the name takes its own width (never a measured one, which the
    client's rendering can exceed by a pixel) and is cut only when the line can't hold it with
    its level. The note takes what is left, cut by the client with an ellipsis, and goes under
    30 px. The leader's main and the full note are in the tooltip.
  - The header: Taille and Min. centred over their columns; Rôles centred over the three slots;
    Depuis right-aligned at the row's end over the right-aligned ages, its arrow's room kept after
    it, so it never moves with the sort. Where the two labels can't both sit so (Rôles and
    Depuis in French, Needed and Age in English), Rôles moves left, never before the slots, until
    a heading's gap (`STYLE.headGap`, 12) separates them: widening the column would take the
    instance name's room. Min. shows a subdued "—" when there is no minimum level (the tooltip:
    "aucun niveau minimum"); Taille without a maximum (Autre) is the members so far, the tooltip
    saying so ("Groupe de 2, sans taille maximale"). Each column is as wide as its label (with the
    sort arrow's room) and its widest value, measured in their own fonts once per language:
    38/40, 60+, three slots, the longest age; Rôles also holds its label and Depuis'. Nothing
    overlaps, and no font is made smaller to fit.
  - Colours: the instance white, the leader in class colour, the level neutral grey, the note a
    soft warm grey (0.85, 0.81, 0.69: readable on the pending rows' amber too), the age dimmer
    than the note. Alternate rows a faint
  stripe over a dark backing, a hairline between rows. Native font objects (`GameFontNormalMed2`
  sections, `GameFontHighlightMed2` instances, `GameFontHighlight` names and numbers,
  `GameFontHighlightSmall2` supporting text); a size between two objects is the object's own face
  at that height. Role icons `groupfinder-icon-role-large-*`, class icons as the Annuaire's.
- **Joueurs disponibles' rows** follow the same principle, their columns in
  `GroupesPanel.PlayerColumns` (`PLAYER` holds their measures):
  - **Line 1**: the class icon, the name in class colour and its level, whole in their column
    (cut only past it), the three fixed role slots (an icon each, no count: a mage's damage is
    always third, a priest's healing second), what they look for (the client's instance name,
    or "Tout donjon"...), cut by the client, and the age at the row's right end.
  - **Line 2, only with a note**: the note under the name, from there to the row's end, in the
    listings' note font and colour, cut with an ellipsis only past that (the tooltip has it
    whole). A row without a note is one line (28), with one two (42); the list stacks each at
    its own height, and a reused row keeps nothing of its last player.
  - The headings sit in the section's own bar, no row of their own: **Rôles** centred over the
    slots, **Activité** where what they look for starts, **Depuis** right-aligned over the ages.
    The slots' place is measured once per language so that Rôles stays clear of the title and a
    two-digit count (in French the title is longer: the slots move right, never the name's
    column narrower).
  - Actions: a click whispers, a right-click opens the player menu (its own invite included),
    and the tooltip says so. A leader with a listing gets **Inviter** under the pointer only, in
    the age's place at line 1's end (the age hidden meanwhile; moving onto it keeps it); what
    they look for always stops before that place, so nothing moves on hover. It is the core's
    `InviteFlag` (1.7), never automatic; the tooltip adds "Inviter, à droite : l'invitation du
    jeu".
- **Sorting** on Taille, Niv. and Depuis: an arrow on the active column, a second click
  reverses; newest first by default; ties by age, then the entry key. Saved in
  `ParsePartoutDB.groups.sort`.
- **Rows never move under the pointer**: while it is over the list, arrivals, removals and
  re-sorts wait; existing rows update in place, and an ended row's actions are disabled at once.
  "N nouvelles annonces · Afficher" sits in a fixed strip outside the scrolling rows. On leaving,
  on Afficher, and on an explicit sort or filter change, the list is rebuilt once from the current
  model, keeping the first visible entry and its offset when it survives.
- **"Mis à jour il y a N min"** (#76), small and grey under the list's right edge, wherever the
  list shows (never over the publish form). It gives the later of two times: the last board
  message the core accepted (`GL`, `LF`, `GX`, `LX`, a refresh included, an ignored older copy
  not), and the last `GQ` this core knew sent (never one carried from a core switched off). It is
  hidden before either. Its tooltip says the list is live (each entry sent again every 3 min, the
  page's query every 5, or 60 s after a loading screen; Codex on #77) and what the time is. A guildmate asked for a refresh button like Blizzard's. There is none:
  the board is pushed, so a button could only send the `GQ` again.
- **Entry identity**: expansion, selection, held rows, pinned applications and link targets are
  keyed by (sender GUID, type, `id`); an applicant by that key plus its GUID and `op`.
- **Filters**: Activité (Toutes, Donjons, Raids, Autres) and the class's role toggles (a class
  with one role shows it lit and fixed: there is nothing to narrow).
  **Groupes compatibles** (ticked by default) is `Groupes.Eligible` with the ticked roles; none
  ticked = every role of the class. Its tooltip says exactly that, and that **a group one applied
  to is never hidden by any filter**: it stays, disabled while the listing is expired locally; a
  `GX` or a replacement frees the slot and leaves the result line, even once the row is gone.
- **Applying** opens inline under the row, one at a time: the role preselected, only needed
  roles the class can take (a class with one role sees it, with nothing to tick), a 40-letter
  note with a placeholder. A refusal at the source (10 s since the last application to that
  leader, five open, the listing changed) is red on its own line under the roles, the row's
  width, two lines at most, the row grown for it; a form held under the pointer can't grow yet
  (its listing changed: nothing left to choose), so there it takes the roles' line. Then the row
  itself grows a third line: an hourglass, the state in
  gold ("En attente · Soigneur"; "Pending · Healer") and Retirer at the right (a secondary
  button: the dark silver `UIMenuButtonStretchTemplate` the finder's own Delist uses, gold text,
  its native highlight; the footer's actions stay red), over a warm gold
  background and a gold edge. Invited: a green tick, "Invitation reçue", a green tint. Ended:
  grey, "Groupe complet · Candidature fermée" (a `GX f`), "Annonce retirée · Candidature
  fermée", "Candidature refusée", ..., with OK to dismiss it. When it was sent and what to do are
  in the tooltip. The states: normal, hover, open (its form under it), pending, invited, ended.
- **Publishing** (Publier une annonce), every block's height and gap in `GroupesForm.LAYOUT`,
  stacked by `GroupesForm.Y(rows)` (it fits the finder's 410 units with room above the footer's
  buttons, the members on one line or two; a five-member dungeon group without scrolling). The
  blocks from Votre groupe down are pinned to their `Y()` key and set again when the members
  take two lines: the second line's 24 units come from four section gaps (5 to 2), never from
  the grid.
  - **The activity it starts on** (a new listing; editing keeps its own): a raid group (more than
    5, `IsInRaid`) starts on Raid with no raid chosen ("Choisir un raid", the menu's own
    placeholder, `SetDefaultText`): several raids fit any raid group, so the player picks one.
    Otherwise Donjon, on the first dungeon of Blizzard's level-filtered list with room for one
    more member, else the first. Changing the kind does the same for that kind. Nothing switches
    by itself afterwards: a party becoming a raid keeps its dungeon, explained (below).
  - **Activité**: type, instance with its thumbnail, a typed minimum level, prefilled with the
    instance's `minLevelSuggestion` (`minLevel` is 0 for every activity, P9). Beside the box, the
    finder's own square refresh button (its Browse page's, smaller): greyed at the instance's
    minimum, back to it on a click; its tooltip, also while greyed, "Niveau minimum de
    l'instance : 40" (and "Cliquez pour rétablir le niveau minimum par défaut." when it can), or
    "Aucun niveau minimum pour cette activité".
  - **Votre groupe**: one element per member read from the party's units, as wide as its
    content: the class icon, the name in class colour, the role icon right after it, on a faint
    ground (`GroupesForm.ChipRows`). Up to 3 members on one line; 4 or 5 may take two. In order:
    the full names on one line, then on two (as many on the first as it holds); then the first
    names the same way ("First Surname"; two alike keep their surname's initial, "Hugo É.",
    whole characters; still alike, their full names: `GroupesForm.FirstNames`); then the first
    names cut to equal shares of each line (the client's ellipsis). A shortened name is whole,
    first, in its tooltip. The header on the right: the size against the activity's
    ("3/5 · 2 places libres"), the size alone with no activity chosen or no capacity ("1 joueur",
    "24 joueurs"), or for too many "6 membres · 5 au maximum" in amber, never "6/5". **The size
    is the client's** (`GetNumGroupMembers`, what the core checks), never the elements shown: a
    member whose name can't be read (secret, not known yet) has no element but takes a spot,
    counted as an unknown role (Codex on 7851673). The role icon is the control: faint =
    estimated from the class ("Rôle estimé / Ce rôle a été estimé selon la classe du personnage.
    / Cliquez sur l'icône du rôle pour le modifier."), solid = confirmed, no highlight and no
    click for a class with one role; a member whose class can't be read shows the finder's own
    gold "?" (`UI-LFG-PendingMark`, at the class icon's size, muted; the question-mark icon
    greyed on a client without it) and no role until one is set ("Rôle inconnu"). **More than 5
    members**: one line instead, where the members start: each role's icon and count (a small
    amber "?" when part of it is estimated), then the unknown members' "?" (hidden at 0), each
    with its tooltip; the size is in the header only. The unknown's tooltip names them (the
    first 10, then "et 2 autres").
  - **Rôles recherchés**: a grid under its title and, on the right, the spots allocated against
    the open ones ("4/4 attribuées", "4/4 allocated"; its tooltip: "4 des 4 places libres sont
    attribuées aux rôles recherchés."), or the group's state when there is nothing to recruit
    ("Groupe complet", "Trop de membres", amber; none before an activity is chosen): **Rôle**
    (icon and word), **Dans le groupe** (what the group has: "—" subdued for none, a white count,
    with a small amber "?" when some are only estimated from the class; its tooltip "Rôles
    estimés", what that means, then the role's count, how many confirmed and how many estimated;
    roles the leader set count, unknown classes don't), **Recherchés** (- n +,
    capped at the free spots, centred under its heading; a gold dot on a value the leader set;
    an activity without a capacity, Autre, has no free-spot limit, only the protocol's 40 a role:
    Codex on 7851673). "Présents" would be gendered: "Dans le groupe". The suggestion is the
    activity's template (`GroupesForm.Template`: dungeon 1/1/3 for 5, raid 4/8/28 for 40, scaled
    to another capacity, tanks and healers rounded, at least one each: Upper Blackrock Spire's
    10 is 2/2/6, Zul'Gurub's 20 is 2/4/14) minus the members' roles, trimmed damage first, then
    healer, then tank. **Never more than the free spots**: past them (a join, a smaller
    activity) the suggested values give way first, then the leader's (damage, healer, tank); the
    leader's stay set and come back with the room, also while the roles are locked (they read 0
    and come back with a free spot). There is no "too many roles" state. Under the grid, on one line: the one message
    (`GroupesForm.Validate`, below), else the unknown roles, on the left; on the right, its place
    kept so nothing moves, **Rétablir les rôles suggérés** (the finder's refresh icon, gold,
    white under the pointer) only while the roles wanted differ from the suggestion and can
    change; without it the message takes the line's whole width. Its tooltip says the
    suggestion comes from the activity and the group. It resets the roles wanted only: not the
    members' roles, the instance, the minimum level nor the note.
  - **What stops Publier**: one result (`GroupesForm.Validate`) for the button, the roles'
    controls, the message, the counters and the preview, checked again by Submit before the core
    (which refuses `full` and `over` itself). The first that applies, in this order:
    1. in a group and not its leader: "Seul le chef de groupe, Hugo Érable, peut publier une
       annonce." (amber: a permission, not a mistake; "Seul le chef de groupe peut publier une
       annonce." when the leader can't be named). **The draft is read-only**, kept as it is:
       type, instance, minimum level and its reset, note, the members' roles (no highlight, no
       click hint in any tooltip) and the roles wanted are off; Annuler stays. The lead back: everything editable again, nothing lost. The board itself offers no
       Publier to a member: its footer gives way to the same sentence (its "ou modifier" form);
    2. no activity chosen: no message; the preview's frame says "Choisissez un raid dans la
       liste…", roles locked, no counter;
    3. Autre with no instance and no note: "Une activité sans instance demande une note." (amber);
    4. **more members than the activity holds**: the preview's heading becomes "Le groupe dépasse
       la capacité de l'activité" (gold) and its frame, wrapped over as many lines as it needs
       (never cut), "Cette instance peut accueillir jusqu'à 5 joueurs. / Choisissez une activité
       plus grande ou réduisez votre groupe." ("Mortemines supports up to 5 players. / Select a
       larger activity or reduce your group size.": the French leaves the client's name out, an
       article would have to agree; `%.0s` takes it); roles locked at 0;
    5. **a full group**: no sentence: the header ("5/5 · 0 places libres") and the counter
       ("Groupe complet", amber) say it; roles locked at 0, the preview kept;
    6. a minimum level above the game's cap: "Le niveau minimum dépasse le niveau maximum du jeu
       (60)." (red);
    7. no role: "Indiquez au moins un rôle recherché." (red).
    Red is for input to fix, amber for a state. **Publier's tooltip, while it is off, says why**
    (the line's text; for a full group "Groupe complet / Votre groupe est complet. Aucune place
    n'est disponible pour cette activité."; too many, the preview's heading and text; no
    activity, what to do). The activity stays changeable in every state but the first; an
    activity without a capacity (Autre) is never full. A group that changes while the form is
    open (a join, a leave, a party becoming a raid, the lead passed or taken back, a role
    confirmed) redraws it at once: nothing typed or set is lost, and nothing is posted or
    invited. **Editing a listing that ends meanwhile** (the lead passed, which ends it; its hour
    over; taken down): the form becomes the draft of a new listing, its values kept, under
    "Réglages repris de votre annonce précédente", with Publier in place of Mettre à jour; a
    Mettre à jour clicked before the redraw posts nothing and shows that state (Codex on
    6c11c35).
  - **Note**: its heading and its letters (0/80) on one line, the box under it at full width,
    with its placeholder.
  - **Aperçu de l'annonce**: a gold heading, the browsing row's own code in a warm frame.
  - Annuler (and Retirer l'annonce when editing) are secondary buttons, as the rows' Retirer;
    Publier / Mettre à jour stays the red one. "Visible par la guilde uniquement" is a label, not
    a choice.
- **Availability**: a panel above the footer (activity, optional instance, the class's roles,
  note with a placeholder; a class with one role sees it, nothing to tick). The footer's buttons:
  **Publier une annonce** and **Me rendre disponible** (en: Post a listing, List myself), the
  same height, and the list stops above them. Once active, a footer status line (its tooltip: it lasts 1 h and ends on joining
  a group or posting) with Prolonger in its last 10 min, Modifier and Retirer; one's own row in
  gold with "(vous)".
- **The leader's view**: a subtle gold ring on the role icon of applicants and available players
  who fill a role still missing; a filled role dims, "rôle pourvu". An invited row shows its
  countdown and no Inviter. When a role already has as many current invites as open spots,
  Inviter on another pending applicant for it turns secondary with a warning: allowed, not
  blocked. A join shows "A rejoint le groupe" for 2 s, then the row goes.
- **Full and expired**: the confirmation stays; Joueurs disponibles and Autres groupes fold;
  the card offers Republier when the rules above allow it.
- **Tooltips** hold everything a row truncates: the full instance name and its name in the other
  language, kind and minimum level, the leader (class, level, main), the full note, size and roles
  sought, age, one's application state, why a group isn't compatible, the click hints.
- **Instance art**: each instance's own loading screen, which the client already shows at
  zone-in: activity `MapID` → `Map.LoadingScreenID` → `LoadingScreens.NarrowScreenFileDataID`.
  The tables resolve 47 of the 56 dungeon and raid activities (Deadmines 131833, Zul'Farrak
  131885, Molten Core 131851, …), but P9 showed 7 of them as the missing-texture green: their
  files (ids over 6,000,000, all Forever's own instances, Demon Fall Canyon and Krol'dok
  Stronghold among them) aren't in the client. The client table `ManifestInterfaceData` lists
  the interface files the client ships and matches P9 exactly, so the generator keeps a loading
  screen only when it is there: 40 have art. Drawn with `SetTexture(fileID)` and `SetTexCoord`
  to a 54×34 thumbnail: one shared crop, centred, at the thumbnail's aspect, y 0.20-0.80 (under
  the game's logo at the top of every loading screen; no per-instance override, P9).
- **Without art, an icon, never an empty frame**, in this order (`GroupesPanel.ArtFor`,
  `GroupesData`): the icon of the instance's zone or of a related instance (Forever's own: Demon
  Fall Canyon Ashenvale's, Storm Cliffs Azshara's, The Tainted Scar Blasted Lands', The Crystal
  Vale Silithus', Scarlet Enclave Eastern Plaguelands', Nightmare Grove the Emerald Dream's LFG
  icon, Karazhan Crypts Karazhan's); else its category's (Blizzard's own LFG icons: dungeon,
  raid, quest, battleground); an activity with no instance (Autre) the map; nothing known the
  question mark. Each is checked in the manifest by the generator, which stops on a missing one.
  An icon is square (34×34, its own edge trimmed), centred, never stretched nor cropped as a
  loading screen; behind it, the same icon cropped to the thumbnail's aspect and darkened to 30 %,
  so the frame has no empty margins and its colours match. The client has no landscape art for
  Demon Fall Canyon or Krol'dok Stronghold (checked in the manifest: their zone icons, the
  generic LFG backgrounds, nothing of their own). Krol'dok Stronghold's place isn't known: the
  dungeons' icon. (The first build cropped the category banner, an empty dark strip in the
  middle: the empty frames.) Every draw sets the size, file, coordinates and tint, so a pooled
  row keeps nothing of its last use. Full brightness, a one-pixel bronze border, the same
  component in the list, the card, the form and its preview. Nothing is shipped:
  the client draws its own art. The Encounter Journal doesn't load on Forever (game type
  `camelot`).
- **Names in both languages**: the shown name is the client's own; `GroupesData.lua` adds the
  other language for the tooltip (chosen from the client's locale, `GetLocale()`, not the addon's
  language setting). It records its source builds (Map 70888, GroupFinderActivity and
  LoadingScreens 71139). No entry: no second name.
- **French first**: every string in `Locale.lua`, French then English, the same specifiers.
  Role words are the client's (`TANK`, `HEALER`, `DAMAGER`: Tank, Soigneur, Dégâts). Sentences
  avoid gendered forms ("peut soigner", never "soigneuse"): the roster has no gender.

## Alerts and counts

- **Posting** (Publier, Mettre à jour) and **listing oneself** (Me rendre disponible, its
  update) play the sound the game's finder plays for its own listing (`SOUNDKIT.PVP_ENTER_QUEUE`,
  8458 in 71139, `Blizzard_LFGVanilla_Listing.lua`), only once the core took it (the owner,
  2026-12-04). The player's own click's feedback, so no setting: the game's sound settings.
- **A new applicant** (the leader): one chat line, "Théo Mousse postule comme Soigneur pour
  Zul'Farrak. [Voir]", and a soft sound (8960, the ready check: P10), at most one sound per 15 s; once per GUID
  per listing (`alerted`), across withdraw and reapply. Settings `groupChat` and `groupSound`.
  No instance (Autre, or an id the client doesn't name): "pour votre groupe".
- **The count** (`core.Unseen(wanted)`): new applicants to one's listing (pending, not hidden,
  not in the group yet), answers to one's applications (an invite, then an end: refused,
  declined, closed), and new listings one can join; availabilities never count. A listing counts
  when the board would list it as joinable: `Groupes.Eligible` with the role toggles, under the
  Activité filter, whether Groupes compatibles is ticked or not (`GroupesPanel.CountFilter`).
  Each is new until seen, by token, the panel's own row keys: a listing by entry key and `id`
  (an edit stays seen, a new `id` is new), an applicant by GUID and `op`, an answer by listing,
  `op` and what it said. Applying marks the listing seen. A guild change forgets it all.
- **Seen**: what the list's viewport shows while our page is visible (`GroupesPanel.Visible`):
  rows held under the pointer, folded away or scrolled off aren't. An answer sits on its own
  line, the listing row's third: it is seen only when that line is drawn (a row held under the
  pointer keeps its height, so a line that came meanwhile isn't) and whole in the viewport. An
  answer on a row of its own (its listing gone) is that whole row: seen only whole in the
  viewport. The live count only: the demo's rows count for nothing.
- **Where**: a number at the corner of our tab and of the minimap button (font strings of ours;
  none at 0, "99+" past 99), and one tooltip line on the button, "Groupes de la guilde :
  2 nouveautés". The count is recomputed after each redraw of the board (at most twice a
  second, a tick every 15 s) and each redraw of the page; the switch clears it at once.
- **Minimap clicks**: left-click opens what the count announces while it shows (applicants first,
  then answers, then listings; applicants and answers oldest first, listings newest first),
  otherwise the Annuaire; Shift-left-click opens Groupes de la guilde; right-click the options.
  The tooltip names each. The target rides with the open (`FinderTab.Open(target)`, through its
  deferred show) and is applied before rows are marked seen: its section unfolded, a listing
  pinned through every filter for the visit (as one applied to), the list scrolled to its row
  once. A stale one opens the board. On the publish form (editing the listing, or a new one),
  the click shows the list; the draft is set aside and Modifier or Publier une annonce opens it
  as it was left, while the page stays shown and the listing is the same one.
- **The [Voir] link**: `|Haddon:ParsePartout:g:<n>|h[Voir]|h` (in the brand's gold), handled
  through `EventRegistry:RegisterCallback("SetItemRef", ...)` (measured: porting guide; either
  mouse button). `<n>` is a session counter mapped to a target (the applicant's token), never a
  name or a GUID; the map is cleared on a guild change and when the switch turns, and the counter
  keeps increasing, so an old link never selects a new entry. An unknown key opens the board; the
  board off, it opens nothing and says why.
- **Opening the finder** (the Groupes button, `/pp groupes`, the minimap, [Voir]): the finder
  already open, our page, in combat too (nothing to open: our page is a frame of ours). Hidden
  and in combat: refused with a line (`ShowUIPanel` refuses an addon's call then). The finder
  unusable → the reason. Hidden: opened from
  our code (P3: cold, warm, from a slash command and from [Voir], Blizzard's own actions intact
  after), finished a frame later only if no native selection came in between. The pending open
  (the player presses the finder's key, the page shown at its next open) stays for a refusal.
- **Matching notifications** (PR E, `groupMatchChat`): for a player with an active availability
  (told about groups) and a leader with a live listing (told about players).
  - **Match**: kind (an availability's `a` matches any), instance (0 matches any), level ≥ the
    minimum, a role sought among the player's roles; never one's own entries, a player already in
    the leader's group, or a hidden owner.
  - **Trigger**: the first GUILD message this client observes for an entry key, or an accepted
    higher `rev` that turns it into a match. An equal `rev` is silent. One's own role, level or
    group changes never alert.
  - **Silent baseline**: entries learned by WHISPER (catch-up), and entries already known when
    the availability or the listing starts.
  - **Once per session**: per (sender GUID, type), the highest `id` observed and the highest
    alerted, kept across record expiry, cleared by `core.Reset`.
  - **Delivery**: queued as entry keys; the panel redraws first, and a row it marks seen leaves
    the queue. At emission each is checked again (current, matching, not drawn in the viewport,
    not delivered, the setting on, the local entry active). At most one line a minute; a merged
    line counts only what survives ("et 2 autres"). Dropped when the local entry ends, the
    setting goes off, or a reset. No sound. Nothing is applied, invited or whispered.
  - Lines: "Hugo Sapin recherche un soigneur pour Zul'Farrak. [Voir]", "Kira Orage est
    disponible pour Zul'Farrak et peut soigner. [Voir]".

## A group was listed (#75)

When a guildmate posts a listing the player could join: a chat line with [Voir] and a toast, each
opt-in, from the ranks the player didn't mute. Quiet by design (the owner: "the key here is
non-intrusive"): no sound, at most one emission a minute, nothing during a loading screen,
nothing in combat unless asked, never what the board already shows. The plan was agreed with
Codex (four rounds) and the look picked by the owner on mockups (2026-12-04): the glass toast,
above the chat, a box per rank, the addon's emblem when there is no portrait.

- **The trigger (the core)**: a listing id never accepted from its sender. Per sender GUID, the
  highest listing `id` accepted from a `GL` or a `GX`, by any channel, kept past the entry's
  expiry, its record's drop and its eviction at the cap, cleared by `core.Reset`. A higher one
  calls `d.alert("listing", { key, guid, id, age, channel })`. Availabilities never do.
- **Fresh only**: the live side keeps it only when it came on GUILD and its wire `age` is 0 or 1
  (built in its first 120 s). So a catch-up answer (WHISPER) and the first refresh a reloaded
  client hears stay silent. Known approximations, tested: a `/reload` then an edit built at
  75 s tells again; a catch-up answer that arrives before the GUILD copy silences it; a sender
  the roster can't resolve yet is dropped (the core drops its message).
- **Queued** only if the player could join it as first heard (the count's filter on that copy):
  a later edit of the same `id` that makes it joinable is not a new post, also while delivery
  is held (#66's case). Queued as its exact token (sender, type, `id`), never the entry key a
  newer `id` takes over. The queue is dropped by a reset (the board off, a guild change), by
  both outputs turned off, and by a redraw while the demo owns the board (dev builds; the toast
  closes then too, and a click on it in between opens nothing); nothing heard while the demo owns
  it is queued (closing the finder ends the demo before that redraw). One output off leaves the
  other.
- **Told after the board's redraw** (`GroupesLive.AfterDraw`): the panel has marked what its
  viewport shows seen and the count is current. A token is told only while the count holds it
  (`Groupes.Eligible` under the board's filters, not seen, not expired, not hidden: never in a
  group) and its poster's rank isn't muted (the roster row's rank name, by `Directory.RankKey`;
  no row or no rank: allowed).
- **Pacing**: the first at once, then at most one emission a minute (`GAP`, 60 s, also across a
  reset). One emission names the newest (the count's order) and counts the others still valid:
  "Et 2 autres groupes." Four arrivals in a minute: one line at once, one merged a minute later.
- **Holds**: combat while `groupListedCombat` is on (the default); a loading screen, from load to
  the first `PLAYER_ENTERING_WORLD` and from each `PLAYER_LEAVING_WORLD`. Released by
  `PLAYER_REGEN_ENABLED`, `PLAYER_ENTERING_WORLD` or the hold turned off; held while either holds.
- **The line**: "Hugo Sapin recrute pour Zul'Farrak : Tank, Soigneur. Niv. 44+. Et 2 autres
  groupes. [Voir]"; no instance the client names: "Hugo Sapin recrute (sortie à Strangleronce) :
  Dégâts. [Voir]". [Voir] opens the finder at that listing (as the applicant's).
- **The toast** (`GroupesToast.lua`): our own frame on UIParent, BOTTOMLEFT (32, 250), above the
  default chat, DIALOG strata, never anchored to a chat frame. LibGlass's Pearl
  (`Glass.Apply(f, "large")`, the content on `g.top`), tinted with the poster's raid team
  (`Glass.SetSurfaceTint`, the team's colour at 0.30; a leader's team led, an alt its main's;
  none: Pearl's own). The poster's Armory portrait, round (`Armory.PortraitFile`, the pack loaded
  on the first show out of combat, as the Annuaire's), else the addon's emblem. The instance's
  name and thumbnail, the poster in class colour with their level and "Niv. N+", the roles
  sought with their counts, "Cliquez pour voir" or "+2 autres groupes". No timer, no sound.
  - A click on it checks it again (two messages can land between redraws), then opens the finder
    at that listing and closes; refused (combat, the finder closed), it stays and the reason is
    said.
  - A click anywhere else closes it: `GLOBAL_MOUSE_DOWN`, registered only while it shows, and
    `DoesAncestryIncludeAny(toast, GetMouseFoci())` false (Blizzard's colour picker,
    `ColorPickerFrame.lua`). A window over it is "elsewhere".
  - It closes when its listing stops being one the player would be told about (after each
    redraw and each change of the count: ended, seen on the board, its rank muted), when the
    player joins a group (at `GROUP_ROSTER_UPDATE`, before the board's debounce), the board off,
    a guild change, or the toast's setting off.
- **Options** (Groupes page, under the board's switch): "Quand un groupe est publié", Une ligne
  dans la discussion, Une petite fenêtre, Attendre la fin du combat (greyed while both are off),
  then a box per guild rank in two columns, named by the client (`GuildControlGetRankName`,
  1-based, secret-checked), refreshed with the roster while a page shows; "Hors de la guilde
  Parse Partout." or "Les rangs de la guilde ne sont pas encore lus." instead.

## The demo

`/pp demo [groupe|quatre|plein|raid [6-40] [inconnus]|membre|vide|un]` (English names too: `group`,
`four`, `full`, `unknown`, `member`, `empty`, `one`), and while it runs `/pp demo +` (a guildmate joins), `/pp demo -`
(the last one leaves) and `/pp demo chef` (`lead`: the lead passed to a member, or taken back),
on dev builds only (the deployed TOC's `X-Dev: 1`, or `dev`), with the board on.
`GroupesDemo.lua` builds a real core (`Groupes.NewCore`) whose dependencies are invented: 50
guildmates (names, GUIDs and notes wholly invented, three with long names), a guild of its own, the
player at the character's own level (58 only when the client can't say), so Groupes compatibles
filters as it does live. Their listings and availabilities reach it
through its own `OnMessage`, as lines built and decoded as the wire would carry them, and are
heard again every 3 minutes. Its sends go nowhere and its invites invite nobody; a few answers
are played back so every state can be seen:
- **solo** (the default): 14 listings (raids at 60 read "niveau trop bas", an unknown id, long
  notes) and 8 availabilities (with and without notes, one role to three, a long name with a
  60-letter note, long instance names); the player has applied to up to four groups (those its level
  allows): the first is invited after 4 s, the third refused after 7 s, the others wait.
- **vide**: nothing at all, the empty board.
- **un**: a single listing, no availability.
- **groupe**: the player leads a party of 3 (a druid's role guessed from the class); publishing
  brings 3 applicants; an invited applicant joins 3 s later.
- **quatre**: a party of 4 with long names and two "Hugo" (the members on two lines).
- **plein**: the player leads a full party of 5, one with a long name (two lines; the full state).
- **raid**: the player leads a raid of 24 (`raid 6` to `raid 40` for another size), two members'
  classes unreadable (six with `inconnus`, in either order: `raid 40 inconnus`); publishing
  brings 5 applicants. More than 5 members is a raid, also after `+`. Where Blizzard's level
  filter leaves a category empty (below 60, the raids: P9), the demo's instance menu lists
  every activity of it the client describes, so a raid of 10, 20 or 40 can be tried on
  Zul'Gurub or Molten Core at 47. The other categories keep the filter, so the demo opens where
  a real group would: `plein` at 47 starts on a dungeon of five (full), not Upper Blackrock
  Spire (10, from 55).
- **membre**: the player is in a party whose leader has a listing.

It goes through the real opener (`FinderTab.Open`), and the panel draws `GroupesLive.Source()`:
the demo's while it runs, so showing the page asks the guild nothing. It ends when our page hides,
and nothing of it is saved (its serials included). Its rows have no member menu and no whisper.
The band's title is followed by "DÉMO".

## What the rules wait on

The probe's four procedures (`/fp steps partout finder`, `onglet`, `groupes` and `instance`;
`docs/FOREVER-PROBE.md`) measure, on one client or the owner's two:

| Question | Rules it settles |
|---|---|
| P1 the finder at login, at level 60 and low | when the tab attaches; "the finder is unusable" |
| P2 the tab, the page and the HIGH band over each Blizzard page | the cover's arrangement (a gate before PR C's panel) |
| P3 opening the finder from addon code, cold and warm, and from a link | the Groupes button, `/pp groupes`, the minimap clicks, [Voir] |
| P4 `C_PartyInfo.InviteUnit` from a click | Inviter (measured: works; no copy box) |
| P5 `ChatFrameUtil.SendTell` from a click | Chuchoter (measured: works; no copy box) |
| P6 addon messages in an instance, by direction and channel | chat lockdown |
| P7 reading the group (units, GUIDs, events) | rule 8, the form's members, lost lead |
| P8 how fast a logoff shows in the roster | the logoff hiding rule |
| P9 activities: picker, capacity, names, art | `Capacity`, the instance list, `GroupesData.lua`, the crops |
| P10 the alert sound | `groupSound` |
| P11 `UnitGetAvailableRoles`, secret or not | eligibility, role preselection |

Measured so far (2026-12-03, `docs/FOREVER-PROBE.md`): P1; P2 over Parcourir, the Who page and
Lister, the last on the shipped board (no click under our page reached a Blizzard control, and
every native selection, `/who` included, hides it); P3; P4; P5; P6 in a 5-player dungeon (no lockdown); P7 but a promotion; P8 with
GuildSpy loaded; P9 (the French names from the client table, `wago.py --locale frFR`); P10; P11.
On a group member's client, the leader listing the group natively selects
Parcourir there, so our page hides (a native selection, as designed).

## What the tests will cover

`pwsh tests\run.ps1`, every new test mutation-checked:
- `test_groupes.lua` (pure, on `test_versions.lua`'s fake network with delayed and lost
  deliveries): every kind's round trip, bad fields, `EncodeFit` on multi-byte characters;
  serials across a `/reload` and a crash; expiry vs removal; ownership and order (equal `id`s from
  two leaders, a removal before its announcement, a repost after a `/reload`); the queue's
  `still()`; the application contract (every delivery order of two applications and two
  withdrawals, the invite and join traces, the stale click, roles credited only for a board
  invite; a solo owner inviting the first applicant, a grouped owner who lost the lead before the
  click refused, `d.invite` not called); lifecycle, logoff hiding, capacity, filling, lost lead; the query; the invite count
  and Republier; the kill switch (off sends and answers nothing; off with live state sends exactly
  its removals, then nothing; a quick off-on sends one `GQ`); matching notifications on a fake clock.
- `test_comm.lua`, `test_ctl.lua`: `Comm.Send`'s `still()`, immediate and queued, on the vendored
  ChatThrottleLib v32.
- `test_roster.lua`: `offline` only for a plain `false`.
- `test_finder.lua`: the tab on a fake `LFGParentFrame` that fails on any field write; every
  native selection hides ours; the opener's deferred finish and its cancellations.
- `test_groupes_live.lua`: the core on the client (group by GUID, the class's roles, the
  activity's kind, the invite, the saved serial), the catch-up on showing the page, the switch
  and its drain.
- `test_groupes_data.lua`: `GroupesData.lua` loads alone, valid UTF-8, ids and art in range, an
  icon only where there is no art, the fallback icons.
- `test_groupes_ui.lua`: rows from a live core fed as Comm feeds it (the client's names, "Autre",
  the other language), the welcome on an empty board, the counters (and their section revealed),
  the two lines' own widths (the columns on the first, the age on the second, names whole, the
  note in what is left; a name longer than its line cut, its level kept), the three role
  slots (each role in its own, empty slots empty, a reused row cleared, a two-digit count's room,
  Rôles centred over them and a heading's gap from Depuis, Depuis right-aligned; Min.'s dash and
  its colour on a reused row, the tooltip without a minimum or a maximum size), the available
  players' rows (one line, two with a note, the note's place, width, font and colour, the fixed
  role slots without counts, what they look for in one column, the rows stacked at their own
  heights, a reused or held row keeping no note, a long name cut at its column; the headings in
  the section's bar, clear of the title with a one-, two- or three-digit count, over the slots,
  hidden over nothing and when folded; Inviter only under a leader's pointer, in the age's
  place, kept when moving onto it, one game invite on its click, none on hover; a click still
  whispers), the grouped empty state (its words, Tout afficher keeping the saved filters,
  applying still refused, the Activité filter's and the mixed case's own messages, the empty
  section's), the form's "4/4 attribuées" and its tooltip, the available players'
  and applicants' names whole, the counters' tooltips and hover, the thumbnails (a loading screen at the thumbnail's aspect, a
  square icon on its darkened copy for Forever's own instances and Autre, a pooled texture reset, never an empty one
  for any activity or kind), Postuler and the third line (its height, the hourglass, the tooltip's sent
  time), Retirer, a group filled (`GX f`) as its own state, one role shown not offered (the
  application, the band, the availability), Groupes compatibles and the hidden line, the filtered
  state and its reset, the leader's section order, the demo at the character's level, the filters saved, a group one applied to never hidden, the sort, held rows, two leaders
  with one id, the suggestion and the leader's values, the conflict, letters with accents, the
  preview, Publier, Inviter (and a raising invite), the join shown 2 s, Refuser, a held form or
  applicant row acting only on the entry it shows (the listing's `id`, the application's `op`), a
  note kept to its own listing, the availability and its Prolonger, the sort arrow after its label,
  the whisper and the member menu, `/pp langue en`; the publishing form (the grid's headings and
  columns, "—", known counts and estimated ones with their "?" and tooltip, roles set by the leader counted, an
  unknown class apart then set; Rétablir les rôles suggérés only when the roles differ, its place
  kept, keeping the members' roles, the instance, the minimum level and the note; the minimum
  level's reset, greyed at the default, its tooltip with or without a minimum; the members'
  elements as wide as their names on one line or two, then first names (a shared one with its
  initial), then cut, everything under them moved down and clear of the footer; the note under its heading;
  the gold preview heading; the secondary Annuler and Retirer l'annonce; the layout's height;
  `Validate`'s order and its one message, the full and too-many states (counters, locked roles,
  colours, the explanation in the preview wrapped, Publier off with its tooltip, Submit refusing
  before the core), the raid placeholder and the activity a new listing starts on (a live raid,
  a party, a full party, a member without a readable name), the template per capacity and the
  trims, Autre past 10 and its 40 a role, the raid's summary line with icons, its "?", the
  unknown's names and their tooltips, the read-only draft (amber, named, every control off, no
  hint, the draft kept), raids of 10/19/20 on Zul'Gurub and 39/40 on Molten Core, a live group
  changing under an open form (`+`, `-`, `chef`, a class read late: values kept, nothing
  posted), the demo's menu at any level and its options, English),
  the demo (release builds refuse it; nothing
  sent, nothing invited, no member menu; it ends with the page). Counts and alerts: PR D.
- `test_groupes_notify.lua` (#75): off by default and the same traffic either way; fresh,
  compatible, in a group, a catch-up, an equal or older copy; one per listing; the merge; a
  queued `id` replaced by a silent one; expired while held; seen first on an open board, held
  under the pointer; the combat and loading holds in both orders; outputs, the board and a
  reset (a held listing's refresh after it); the demo; ranks; [Voir] and the toast's clicks and
  closes; its portrait and tint; English; the rank boxes. `test_groupes.lua`: the watermark.
- `test_methods.lua`, `test_toc.lua`, `test_locale.lua`: the widget methods, the load order, both
  languages.

## In-game checklist

Deploy with `pwsh Tools\deploy.ps1` (add `-Probe` for the probe), then `/console scriptErrors 1`
and `/reload`. Bugsy catches the errors: read `!Bugsy.lua` after a `/reload`.

**One client, `/pp demo`** (dev builds; invented data, nothing sent)
- [ ] The Guilde tab under Blizzard's three; clicking it shows the board over each Blizzard page
  (Lister, Parcourir, Qui); any Blizzard tab, `/who`, a search and a delist bring Blizzard's page
  back. Esc and the close button work; the eye still takes its clicks (it animates only with an
  active listing). Nothing blocked in Bugsy.
- [x] Over Lister: click all over the board where Lister's controls sit (its buttons, the bottom
  row, the edges): none of them reacts (the lister procedure, 2026-12-03: 12 clicks on the board,
  none on Lister's).
- [ ] Blizzard's own finder still lists, searches and delists after our page was shown.
- [ ] The opener (P3 on the shipped code): after a `/reload`, the **first** finder open of the
  session comes from the Groupes button (and, after another `/reload`, from `/pp groupes`). Then
  Parcourir, a search, a result's menu, Lister, a listing and its delist all take effect, with no
  `ADDON_ACTION_BLOCKED`, no `ADDON_ACTION_FORBIDDEN` and no Lua error in Bugsy. In combat the
  button gives its line; after combat, the finder's key opens the finder on our page.
- [ ] The band: "DÉMO" after the title; the counters (a click reveals its section); the filters
  (a mage's one role lit and fixed); Groupes compatibles and its tooltip.
- [ ] "Mis à jour" (#76): under the list's right edge, clear of the last row and of the footer's
  buttons (also while available, and while leading with no footer); "à l'instant", then the
  minutes; its tooltip; gone over the publish form.
- [ ] Rows: about 7 in view; thumbnails (recognisable, bordered; Demon Fall Canyon shows
  Ashenvale's icon, Autre the map, square on a darkened copy of itself, no empty margins); in
  English
  Scarlet Graveyard, Demon Fall Canyon, Krol'dok Stronghold, Blackrock Depths, Gnomeregan and
  Zul'Farrak whole on line 1; the leaders' names whole on line 2 (the long one too), then the
  level and the note cut with "…"; the age at line 2's right; nothing overlapping between the
  lines or with a column (a raid's 38/40, three roles); the sort on each column and back;
  scrolling down and up (pooled rows redrawn right); hovering the list while a demo arrival comes
  in: nothing moves until the pointer leaves.
- [ ] Retirer: dark silver with gold text, lit under the pointer; Publier une annonce and Me
  rendre disponible stay red.
- [ ] Rôles: tank, healer and damage each in its own column down the list (Scarlet Graveyard
  - 1 2, Deadmines 1 1 1, Autre - - 2), a raid's two-digit count inside its slot; Rôles centred
  over them, Depuis right-aligned, in both languages. The notes readable on the amber rows. The
  counters: white under the pointer, their tooltips.
- [ ] A level under 55: no group for 55, 56 or 58 among Groupes compatibles.
- [ ] Joueurs disponibles (`/pp demo`): rows without a note on one line, with one on two (the
  note under the name, to the row's end, the 60-letter one cut with "…" only there); the role
  slots in columns (the druid's three, the shaman's second and third, a single role in
  its own); Rôles, Activité and Depuis in the section's bar over their columns, clear of the
  title, in French and English; scrolling through mixed heights. As a leader (Publier, then
  hover a player): Inviter appears in the age's place and nothing moves; it invites; leaving
  hides it. In a group (`/pp demo membre`, Groupes compatibles ticked): "Vous êtes déjà dans un
  groupe." and Tout afficher; Needed and Age apart in English; "—" under Min. for Autre.
- [ ] Applying inline, the third line (hourglass, gold, Retirer), the invited row (green), the
  refused one (grey, OK); availability (the panel, the footer line, "(vous)").
- [ ] Publishing, solo (`/pp demo`), in a party (`groupe`), four long names (`quatre`), full
  (`plein`) and in raids (`raid`, `raid 10`, `raid 19`, `raid 20`, `raid 39`, `raid 40`,
  `raid 40 inconnus`): the members' elements whole on one line or two, then first names, the
  role right after each name, lit only where a click changes it; the raid's line (the role icons
  and two-digit counts where the members start, the "?" and the gold unknown mark with their
  tooltips, the unknown's names); the grid's three columns aligned (Rôle, Dans le groupe,
  Recherchés), "—" for none, the amber "?" with its tooltip, two-digit values inside their
  slots. Raids: Zul'Gurub with 10 (10/20, 2/4/14 minus the group), 19 (one spot), 20 (full) and
  24 (too many); Molten Core with 24, 39 and 40. The full state (`plein`): "Groupe complet",
  no sentence, roles locked, Publier off with its tooltip; `+` twice: "6 membres · 5 au
  maximum", the gold heading and the two wrapped lines in the preview's place, nothing cut,
  also with a long name in English; `-` back to four: everything as it was. `chef` passes the
  lead (the amber sentence with the leader's name, every control off but Annuler, the draft
  kept) and takes it back. Autre: 11 or more of a role with a note, Publier on. Raid:
  "Choisir un raid", then a raid's preview. Rétablir les rôles
  suggérés after a - or a +, nothing moving when it comes or goes, the members' roles kept; the
  minimum level's reset greyed at the default, its tooltip; the note under its heading, full
  width; the gold preview heading and room above the footer; Annuler dark silver, Publier red;
  editing (Modifier on Mon groupe) the same. Nothing overlapping or cut in French and English, at
  UI scales 0.75, 0.85 and 1.0.
- [ ] `/pp demo vide`: the welcome, no scroll bar. Activité: Raids at a low level: "Aucun groupe
  ne correspond à vos filtres." and Réinitialiser les filtres.
- [ ] At UI scales 0.75, 0.85 and 1.0 (Esc > Options > Graphics, UI Scale).
- [ ] `/pp langue en` and back: every text follows.
- [ ] The kill switch off: no tab, no Groupes button, no count; `/pp groupes` says why. On: back.

**Two clients** (the owner's two accounts; the acceptance run, PR D)
- [ ] A posts: B sees it (level, class and main from B's roster). B applies: A's line, sound and
  count. B applies twice: one row, one alert.
- [ ] The count (PR D): on A, the number on our tab and the minimap button, the button's
  tooltip line; [Voir] (left and right button) and the button's left-click open A's finder on
  B's row, from a closed finder too; once it shows, the count goes. In combat, the finder
  closed: refused, with the line; open: our page at the row. Shift-left-click: the board. On B: A's listing counts until B's board shows it; A's
  Inviter counts on B as an answer. The kill switch off: no number anywhere.
- [ ] Inviter: B gets the game's invite, joins; the need drops; A's row "A rejoint le groupe",
  then gone. Refuser on another application. An invited row has no Inviter; a second invite for
  the last spot is warned.
- [ ] A logs off: hidden on B at the first newer roster read that reports A plainly offline
  (17 s with GuildSpy loaded, P8; not a guarantee), gone after 7 min. A `/reload` on B: the
  board refilled by the query.
- [ ] B makes itself available: seen on A, whispered, lowered on joining a group.
- [ ] Inside a dungeon: A's listing is still refreshed and reaches B (P6: no lockdown there).
- [ ] Filled and expired: the cards, Republier pre-filled, sending nothing until Publier.
- [ ] The kill switch off on A with a live listing: B sees it end; nothing more from A.
- [ ] PR E: B available for Zul'Farrak, A posts it: one line on B with [Voir]; a refresh: none;
  B's `/reload`: none for the caught-up listing.

**A group was listed (#75)** (two clients; B ticks both outputs)
- [ ] A posts a group B can join: one line on B with [Voir], and the toast above the chat (the
  team's tint, A's portrait or the emblem, the instance and its thumbnail, the roles). No sound.
- [ ] A click on the toast opens B's finder at A's row and closes it; a click elsewhere (the
  world, the chat, a window) closes it; [Voir] opens the row too.
- [ ] B in combat: nothing until it ends. B `/reload`s with the finder closed, then A's refresh:
  silent. A posts a second group within the minute: one merged line a minute after the first.
- [ ] B in a group: nothing. A's rank unticked on B: nothing. Blizzard's finder unaffected.
- [ ] The options page: the rank boxes named as the guild's ranks, greyed while both outputs are
  off, in French and English; nothing cut at UI scale 0.64.

**The V3 comparison** (PR C): frames 1, 2, 9, 10, 11, 15 and 17, on a French and an English
client, at UI scales 0.64, 0.8 and 1.0, screenshots beside the frames in the PR. Thumbnails
recognisable at 0.64; truncated names and notes complete in the tooltips.

Results go to `docs/FOREVER-PROBE.md`.
