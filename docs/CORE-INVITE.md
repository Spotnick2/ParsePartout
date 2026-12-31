# Core invites (#107)

A core lead invites their core's online raiders in one go: the addon warns them first (a whisper
each, a line in guild chat), then invites them a few seconds later. A load-on-demand plugin of
Parse Partout, in the same zip, loaded only for the guild's leader ranks.

**Status:** plan, reviewed adversarially by Codex (gpt-6.2-astra, high), five rounds to
consensus on 2026-12-07 (F1-F13, every one taken; the one refusal: an incomplete roster read
doesn't end a run, section 3), then the owner's swap notice and `inv` (6.8) in a second consult,
three rounds to consensus (F1-F6, every one taken), then the owner's suggested invites (6.1, 6.9,
13) in a third, three rounds to consensus (F1-F6, every one taken: the bulk suggesting run
dropped). Measured (section 9, PR A #110), then coded: the plugin's frame (PR B #119), the core
(PR C #120), the tab, the page and the live wiring (PR D, `CoreLeadGate.LIVE` on). Next: the
in-game checklist (section 14) and the owner's UX pass.

## 1. Scope

**In v1:**
- One core at a time, from the Annuaire's teams (the notes: `Directory.TEAMS`, the model's
  `teams[key]`). #4's synced cores, when they land, become the source instead.
- Pick who to invite (online mains ticked), warn, a countdown, the invites with the convert to a
  raid, a result per person, re-invite.
- Its kill switch and its settings (the delay, the whisper, the guild line, the swap notice, the
  auto-accept of suggestions).
- **Suggested invites** (the owner, 2026-12-07; Forever has Retail's "suggest invite"): a raider
  of a core gets a **Suggérer** page (section 13), and so does a lead in a group they can't invite
  to (6.1); the group's leader may accept the core's suggestions automatically during a run (6.9,
  a setting, only if measured).

**Not in v1:** auto-accepting invites (#62), addon messages between Parse Partout users
(`Comm.lua`'s `ParsePartout` prefix is there when needed, the owner, 2026-12-07: a toast instead
of the whisper, a raider's request to the lead's client; v1 keeps to chat everyone gets, since
not every raider runs the addon), editable message texts, bench lists, roles, a raid schedule, promoting
assistants, the loot method, disbanding. Each can be its own issue once v1 is used.

## 2. The plugin

### Files and packaging
- `Plugins/CoreLead/ParsePartout_CoreLead.toc`: `## Interface: 16001`,
  `## Title: Parse Partout : Meneurs de core` (and a `Title-enUS`?, see 12), `## Notes` /
  `## Notes-frFR`, `## Dependencies: ParsePartout`, `## LoadOnDemand: 1`,
  `## Version: @project-version@`, `## IconTexture` = Parse Partout's logo. No SavedVariables: its
  settings are Parse Partout's (`PP.Settings`), so the switch works while the plugin is not loaded.
- Its Lua: `CoreInvite.lua` (the pure core, section 6), `CoreInviteLive.lua` (the core fed by the
  client), `CoreInviteTab.lua` (the tab and page on the Social window, section 5).
- `.pkgmeta`: `move-folders: ParsePartout/Plugins/CoreLead: ParsePartout_CoreLead` (AltStable's
  pattern; CurseForge's packager leaves an empty `ParsePartout/Plugins/`, which the client ignores,
  AltStable's AGENTS.md). One zip, two top-level folders.
- `Tools\deploy.ps1`: deploys `Plugins\CoreLead` as `AddOns\ParsePartout_CoreLead`, and leaves
  `Plugins\` out of `AddOns\ParsePartout`.
- `package-check.yml`: its exact-file step ("The package is exactly the addon and its libraries")
  lists the plugin folder's TOC and every Lua file it loads, and its version step ("The packaged
  TOC carries a real version") checks both TOCs (Codex F9). `test_toc` checks the second TOC.

### Strings
Every string is in Parse Partout's `Locale.lua` (`COREINV_*`), French first: `test_locale` checks
them like the rest, and the Options page needs them while the plugin is not loaded. If the plugin
becomes its own download, they move then.

### Loading
Parse Partout loads it (`API.LoadAddOn("ParsePartout_CoreLead")`, Armory.lua's precedent) when the
**start gate** (section 3) holds and out of combat (`API.InCombat()`; else at
`PLAYER_REGEN_ENABLED`, where the whole gate is read again). Checked at every roster notification
(`Roster.OnChange`, any kind) and when the switch turns on.

A refused load (disabled in the addon list, missing) is recorded once in `/pp erreurs` with the
client's reason, never as a chat line, and not tried again that session. A member without a
core never loads the plugin's code.

**Two modes**, from the **logged-in character's own row** (its own rank, not its main's) in the
same complete read: a leader rank gets the **lead** mode (sections 4 to 6); the raider rank with
a team (its person's `team`) gets the **raider** mode (section 13); anything else, neither. The
start gate (section 3) reads "a leader rank" as "eligible for a mode" everywhere. A change of mode
**or of the raider's team** (a promotion, a note edited) is an authority change (section 3): any
run ends, row feedback is cleared, and the page is rebuilt (Codex F4).

**Every** roster notification and switch change also calls `PP.CoreLead.Refresh()` when the plugin
is loaded, in either direction (Codex F3): the plugin decides what it means (section 3). When it
loads while the Social window is open, it attaches to it at once.

### The contract
One plugin, so no registry: it lives in the same namespace and reads Parse Partout directly
(`PP.Roster`, `PP.Directory`, `PP.API`, `PP.L`/`PP.LComm`, `PP.Settings`). What Parse Partout
calls on it, when loaded, is one table, `PP.CoreLead`:
- `PP.CoreLead.Refresh()`: the switch, the rank or the roster changed. The plugin re-reads the
  gate itself (section 3) and ends a run when it no longer holds.

Parse Partout publishes `PP.PLUGIN_API` (3 since #171: the plugin needs `SocialTab.lua`). The plugin's first file checks it before anything
else and sets `ns.ok` in the plugin's private addon table (`local _, ns = ...`) only when it
matches; **every** plugin file starts `if not ns.ok then return end` (Codex F10: a `return` ends
only its own file, the TOC still runs the others). A mismatch records one `/pp erreurs` reason and
installs nothing: no hook, no event, no `PP.CoreLead`. So an incompatible plugin folder left
beside a newer Parse Partout does nothing. One integer, bumped only when the contract changes; no
version matching.

A loaded plugin can't be unloaded before a `/reload`: off, or the rank lost, it stays inert: its
run ended and its timers dead (section 6), its tab and page hidden, `/pp meneur` answering that
the feature is off or not for this rank.

## 3. Settings and the gate

Options gets a sub-page **Meneurs** (Core leads), in `PAGES` after Groupes:
- `coreInvite` (**the kill switch**, off by default since v1.15.0, #291; only leader ranks ever load the plugin). Off
  is inert: no tab, no page, any run cancelled (section 6, "End"), nothing sent.
- under it, greyed when off: the delay, `coreInviteDelay`, a radio group 0 / 3 / **5** / 10 s; the
  whisper, `coreInviteWhisper` (on); the guild line, `coreInviteGuild` (on); the swap notice to
  people on an alt with the `inv` answer, `coreInviteSwap` (on; 6.8); accepting the core's
  suggestions during a run, `coreInviteAutoAccept` (off; 6.9; offered only if M7 measured it).
  The lead settings are shown to leader ranks, the raider page has none of its own.
- The page says the feature is for leader ranks; a member's page shows the switch and the note.

**The start gate** (loading the plugin, showing the tab, the page's button): the switch on,
`Roster.Home()`, the newest read complete (`Roster.CompleteRows()`, not `Roster.Model()`, which
keeps the last complete model), and the player's row in it a leader rank.

**Authority lost** (the plugin's `Refresh()`): the switch off, a `guild` notification or
`Roster.Home()` false, or a complete read where the player's row isn't a leader rank. Then the run
ends (section 6), its timers can no longer act, the page and tab hide; a chat line from the addon
(`PP.API.Print`) says why when a run was in progress, since the page is gone.

An **incomplete** read (`Roster.ReadClient`'s reasons: an empty roster, missing or invalid rows)
is neither: it blocks a new start, but a run in progress keeps its frozen list and goes on. The
run never reads the roster after its start; only authority depends on it.

## 4. Who

- **The core:** a leader whose note names a team (`person.leads`) gets that team. Otherwise
  (officers, the GM, a Core Lead with no team in their note) a picker of the five teams, the last
  choice kept per character (`coreInviteTeam`, saved only when picked).
- **The people:** the team's raiders and its other leaders (`model.teams[key].raiders` and
  `.leaders`), never the player's own person. Each person once (by person, `model.personOf`).
- **The target is a character, frozen at the click** (Codex F5): the row shows one character (the
  main, or the online alt); the run keeps that character's GUID **and** full name together.
  Membership is checked by that GUID. Nothing later (a roster read, a resume, a retry) swaps in
  another character of the person or adds a row to the run.
- **Who is ticked:** a person whose **main** is online is listed under the main and ticked. A
  person on an alt (`Directory.ActiveAlt`) is listed with the alt's name, unticked (the owner,
  2026-12-07), and gets the **swap notice** instead (6.8) when that setting is on. Offline:
  listed, greyed, no box. The player ticks or unticks anyone online.
- Already in my group (the group's GUIDs, `UnitGUID` of `party1-4` / `raid1-40`): listed as
  "dans le groupe", no box.
- Never more than the raid's room: 40 minus the group's members. Ticking past it is refused with a
  line saying so.

## 5. The tab and the page

*Since #171 the side tab, the page's place and level, and what closes it are **`SocialTab.lua`**, in the main addon, shared
with Quick Join's tab (docs/QUICK-JOIN.md section 3). The rules below are unchanged; `CoreInviteTab.lua` keeps the page's
content.*

On Blizzard's Social window, **`SocialUIFrame`** (`Blizzard_SocialUI`), where Raid is. Our tab
and page follow the repo's rule (GuildTab, FinderTab, CraftersTab): **no field of Blizzard's
frames written, no hook on their methods**; `HookScript`, events, and our own frames.

What Blizzard's code does (wow-ui-source `Blizzard_SocialUI/Mainline/SocialUI.lua`, 71309):
- The side tabs come from a pool (`socialTabPool`, `SocialUITabTemplate` on
  `LargeSideTabButtonTemplate`), rebuilt at every `Reset()`: on show, on
  `SOCIAL_UI_SYSTEM_STATUS_UPDATED`, on the `FeatureAvailabilityChanged` callback. The first hangs
  at the window's `TOPRIGHT` (0, -122), each next one 3 px under the previous.
- A tab's click calls `SelectTab(type)`, which returns early when that tab is already selected.
- Content frames are children of the window, from `BattleNetBar`'s bottom-left (0, 5) to the
  window's bottom-right (-2, 2). The title is the selected tab's name.

- Other paths reach it while it is shown (Codex F4): the `FeatureAvailabilityChanged` callback
  (triggered by the friends list, Quick Join, Raid and Recent Allies views) runs `Reset()`, which
  rebuilds the tabs; `SocialUIControl.OpenToTab` / `ToggleToTabAndSideWindow` trigger
  `OpenToTabRequested` / `OpenToTabAndSideWindowRequested`, which select a tab (Raid, Raid Info)
  with the window open. All three are events of the window's own callback registry
  (`SocialUIFrame:TriggerEvent`).

**After a rebuild** (the window's `OnShow` through `HookScript`, which runs after Blizzard's;
`SOCIAL_UI_SYSTEM_STATUS_UPDATED` on our own frame; `FeatureAvailabilityChanged` through
`SocialUIFrame:RegisterCallback`, the registry's public method, as we use `EventRegistry`): the
next frame (`C_Timer.After(0)`, so Blizzard's `Reset()` has run whatever the callbacks' order),
recount the pooled tabs (`EnumerateTabs()`, a read), re-anchor ours, and hook any pooled button
not yet hooked.

**Our tab:** our own `LargeSideTabButtonTemplate` button (not `SocialUITabTemplate`, whose mixin
expects tab data), a child of the window, anchored to the window's `TOPRIGHT` at the slot under
the last pooled tab (0, -122 minus n × (height + 3)). Shown only while the start gate holds. Its
tooltip: "Invitations de core".

**Our page:** our frame over the content area (the content frames' rect), one level above the
highest of Blizzard's content frames (FinderTab's level walk), mouse on. Our own title line over
the window's title while shown. It closes on:
- any pooled tab's click: a `HookScript("OnClick")` on each pooled button, added once per button
  object (a weak set). Blizzard sets the pooled buttons' `OnClick` once, on first acquire, and the
  pool's reset keeps it (SocialUITemplates.lua's `Reset`), so the hook stays; it is needed since
  `SelectTab` on the already-selected tab does nothing;
- `OpenToTabRequested` and `OpenToTabAndSideWindowRequested` (`RegisterCallback`);
- the window's hide; authority lost (section 3).

Opening: our tab's click, or `/pp meneur` / `/pp lead` (opens the Social window with
`ToggleSocialUI()` when shut, then our page). Out of combat only for the window's opening, as
FinderTab does.

**Layout** (the owner may send a mockup): the core (name in its colour, or the picker); the list
(box, name in class colour, level, presence or result); under it one line saying what the run
will do (the whisper, the guild line, the delay, from the settings) with an **Options** link to
the Meneurs page, where they are changed (one editor, Codex's simplification); the button
**Lancer les invitations**,
which becomes **Annuler** during a run; after a run, **Réinviter** on each failed row and
**Inviter les restants**.

## 6. The run: `CoreInvite.lua`, an injected core

Groupes.lua's pattern: pure, every client dependency injected (`now`, `after`, `whisper`,
`guildLine`, `invite`, `convert`, `group()` = the group's state, `gate()`), so the whole run is
tested offline.

**One run at a time**, with an id. Every timer and event handler the run arms carries that id and
does nothing unless it is still the current, live run (a cancel then a new run can't be acted on
by the old one's timers). A run is the ticked rows at the click, frozen (section 4): for each,
the target's GUID and full name, and a state.

**Row states:** `waiting` (not sent yet) → `invited` (`InviteUnit` raised no error: only that,
Codex F7) → `joined` (the target's GUID seen in the group) or `failed` (a reason); or `waiting` →
`not warned` (its whisper failed with no guild line out, 2; never invited by this run). At the
end, a `waiting` or `not warned` row becomes `not invited`, an `invited` one `no answer`.

**Pending invites outlive runs** (Codex F6): one table in the plugin, not in a run, of the targets
we invited (GUID → name, time sent). An entry leaves when its GUID is seen in the group, on an
attributable failure (5), or when it expires (the expiry M4 measures). Every room count subtracts
the pending entries not in the group, whatever run sent them; a target with a pending entry is
never invited again, and a new run lists it as "invitation en attente", unticked. A cancel, a new
run, the end of a run or a loading screen doesn't clear the table (Codex F6); only a `/reload`
(or a logout) does, since no name is saved. An entry's outcome is matched by GUID or name against
the table, not against a row, so a late decline still clears it after its row became `no answer`.

**Across a `/reload`** (M4, run #681: a pending invite survives it, and its target can still
join; Codex on #110): the table is gone, so a new run can't know those seats. One number is
saved instead, no name: `coreInviteHoldUntil`, a `time()` value, set at each invite to the later
of itself and the send time + **90 s** (the measured expiry, about 60 s, plus a margin). After a
load, while `time()` is before it, a new run's start is refused: the page says the earlier
invitations may still be accepted and counts the seconds left, then allows it. The hold never
outlasts the last invite by more than 90 s, and costs nothing when no run invited anyone.

**When a batch is weighed** (Codex F12): at the countdown's end, at every `GROUP_ROSTER_UPDATE`,
and whenever a pending entry leaves the table (its expiry, an attributable failure), so a slot
freed with no roster event is used: the run's `waiting` rows are weighed against the group read
then, by 4's rules. **Only once the run may invite** (Codex F13): its warnings have all left, its
countdown is over, it is out of combat, and any click 4 waits on (**Inviter**, **Inviter les
suivants**, **Passer en raid**) has been given. Before that, these triggers only update the group,
the rows' `joined` and the pending table; nothing is invited early.

1. **Start (the click).** The start gate; not in combat (the button is disabled in combat). **I
   can invite:** solo, or I lead the group, or I'm an assistant in a raid
   (`UnitIsGroupAssistant`). Otherwise (a group someone else leads, without assist) the run is
   refused before anything is sent, and the page shows section 13's per-row buttons instead, one
   suggestion per click (Codex F1: a bulk run of suggestions can't know what the leader accepted,
   and could suggest two people for one seat). The same check runs before each batch: invite
   rights lost during the countdown or between batches end the run. If the
   whispers or the guild line are on and the chat is locked (`API.ChatLockdown()`), refused with
   a line (the warning is the point of the delay). The run's deadline is set now: 3 minutes, so a
   run that never gets to invite (a long combat, a convert never seen) still ends.
2. **Warn**, without ChatThrottleLib (Codex F2: its queue can't be cancelled, and could deliver a
   warning after the invites or after the switch went off). Either way, decided by M3:
   - **The guild line always goes first, inside the click** (it ships unmeasured: the probe
     never writes in guild chat, section 9). Its call is isolated (`pcall`, Codex F5): an error is
     recorded (`API.Fail`) and shown on the page, and the whispers go on. If the guild line was
     the only warning and it raised, the run ends before inviting anyone.
   - **(a) sending works only in the click:** every whisper too, synchronously in the click,
     within the burst M3 measures; past it, the page refuses the start and says how many to
     untick.
   - **(b) sending works from a timer:** the whispers only, from our own list, one per tick at the
     measured pace, each send checking that the run is still current; the countdown starts when
     the last one has left.
   - **A whisper known to have failed** (Codex on #109): its call raised, or, before any invite
     went to that target, a system line in the whisper-failure format M3 and M4 measure (an
     offline or unknown name) names it. If the guild line didn't go out (off, or it raised), that
     row becomes `not warned`: never invited by this run, and at the end it counts as `not
     invited` (so **Inviter les restants** warns it again). If the guild line went out, the row
     stays `waiting`: the guild line warned it. A whisper-format line after the target's invite
     stays unattributed (5).
3. **Countdown:** `coreInviteDelay` seconds, shown on the page; **Annuler** stops it. The
   countdown ends on an **Inviter** button instead, **unless M1 confirmed on B** that an invite
   sent from a timer arrives: refused, inconclusive, or a call that returned with nothing
   delivered all mean the click (Codex on #109: `InviteUnit` returns nothing that proves
   delivery).
4. **Invite** (Codex F1). At the countdown's end, and before each later batch, read the group
   afresh: am I still the leader, is it a raid, who is in it (GUIDs), and the pending invites not
   in it. Rows whose target is already in the group become `joined` without an invite.
   - **A raid:** invite every `waiting` row, up to the raid's room (40 minus members minus
     pending).
   - **No group or a party:** the party's room is 5 minus its members (the leader counts, solo
     too) minus pending. Invite that many `waiting` rows. If more rows wait and the party has 2 or
     more members, ask to convert, **once**; if the party is full (5) the convert is asked at
     once, with no invite first.
   - Past the party's room, the rest are sent only once a **fresh** group read says it is a raid
     (`IsInRaid()`) (MRT waits for the raid the same way). Never a 5th party invite before it:
     `InviteUnit` would raise its own confirmation (`INVITE_TO_PARTY_CONFIRMATION`,
     `willConvertToRaid`). While it is still a party, each weighing invites up to the party's
     room as it stands then (pending invites that expired or failed free their slots).
   - If no raid is seen 5 s after the convert was asked (refused, or needs a click per M2), the
     page shows **Passer en raid**; its click converts, and the run goes on at the next
     `GROUP_ROSTER_UPDATE`.
   - If M1 says an invite from an event or a timer is refused, **or M1 is inconclusive** (the
     safe default), every batch after the first waits on an **Inviter les suivants** click
     instead (Codex F8).
   - Each batch skips a row whose target the group already holds or a pending invite covers.
5. **Results:** `joined` from the group's GUIDs only. A `failed` reason only when the evidence
   ties it to **our invite** (Codex F7): the row is `invited` (an invite was sent to that target),
   and the line matches a format or error id that M4 shows the client uses for an invite's
   outcome, naming that target. A format the client also uses for a whisper's failure (an offline
   or unknown name) can't be told apart from the warning's own failure: such a line leaves the row
   as it is. A line naming nobody (group full, say) is shown once on the page, attributed to no
   row. A seen GUID beats any line.
6. **End:** once the warnings have all left, every row `joined`, `failed` or `not warned` (a
   `not warned` row has no work left: Codex on #109; a run with swap notices still waits as 8
   says); **Annuler**; authority lost (section 3); a loading
   screen; or the time limit: the deadline, pushed to 120 s after the last invite when that is
   later (a batch sent at 2:50 still gets its 120 s). Then `waiting` or `not warned` → `not invited` and
   `invited` → `no answer` (they may still accept; a later join still turns the row `joined` while
   the list is shown). The list stays until the next run or a `/reload`.
7. **Again** (Codex F11: nobody is invited without having been warned):
   - **Réinviter**, on a row an invite was actually sent to (`failed`, or `no answer` once its
     pending invite has expired; until then the button says "en attente"): invites at once, with
     no warning and no countdown, as a new run of that one row (a new id) that reads the group
     first.
   - **Inviter les restants**, for the `not invited` rows (never invited, and maybe never warned:
     a cancel during the warnings or the countdown): ticks them and starts an ordinary run, with
     its warnings and its countdown.
8. **People on an alt: the swap notice and `inv`** (the owner, 2026-12-07; setting
   `coreInviteSwap`, on):
   - **The run's people, frozen at the click** (Codex F3): besides the rows, an ordinary run keeps
     the selected team's people from the model as it was at the click (the player's own person
     left out): for each person, a key (the main's GUID) and the GUIDs of their main and alts. Every
     lookup in the run uses that set, never a later model: the whisperer, the group's GUIDs, the
     pending table (whose entries keep the person's key too, so an alt pending from an earlier run
     covers the person when their main whispers in this one).
   - **The recipients, built once at the click** (Codex F4): the ordinary warning to each ticked
     row; the notice to each person of the set shown on an alt and left unticked; nobody already
     in the group or pending. That list, plus the guild line, is what step 1's lockdown check and
     step 2's burst or pace count. A start whose only sends are notices is allowed (an all-alt
     core: zero ticked rows, Codex F5). If the notices alone pass the measured burst, the refusal
     names the setting that turns them off.
   - **The notice** text: `Invitations pour Parse Orange : connecte ton perso principal et
     chuchote-moi « inv » pour une invitation.` A person ticked on their alt gets the ordinary
     warning instead.
   - **The answer:** while an **ordinary** run is live (never a **Réinviter** retry, Codex F2), a
     `CHAT_MSG_WHISPER` whose whole text is `inv` (the text and the GUID checked with
     `API.IsSecret` before anything, then case and spaces folded) from a character whose GUID (the
     event's 12th argument) is in the run's people adds **that character** as a row (GUID and name
     frozen), `waiting`. This is the only way a row joins a run after the click: the person asked,
     so they were warned. A person is claimed once per run: a second character of theirs, a person
     already in the group, pending, or with a row (live or settled) is ignored.
   - **Admitting a row weighs** (Codex F1): it runs the batch weighing at once, under all its
     rules (the run's id, authority, out of combat, the countdown over, the room, any click
     needed); so an `inv` with no event after it still goes out. **Unless M6 confirms, on B, that
     an invite sent from the whisper handler arrives**, a weighing triggered by an `inv` waits on
     **Inviter les suivants** as in 4: refused, inconclusive, or a call that returned with nothing
     delivered all count as unconfirmed (Codex F1).
   - Anything else is left alone: other text, someone outside the run's people, a secret or
     missing GUID, a whisper after the run's end. No answer is sent back. Off (`coreInviteSwap`),
     neither the notice nor the listening exists.
   - **The end** (Codex F5): swapping takes a logout and a login. A run that has notices to send
     doesn't end because every row is settled, neither while its warnings are going out nor after;
     it lives to its time limit, whose deadline is then 5 minutes instead of 3 (and, as in 6, 120 s
     after the last invite when that is later: an invite at 4:50 moves the end to 6:50).
     **Annuler**, authority lost, the switch and a loading screen still end it at once.
   - The same `inv` word in French and English (the notice says it in `PP.LComm`'s language).
     #62's general keyword invite, if it lands, is separate; this one only lives inside a run.

9. **Accepting the core's suggestions** (the owner, 2026-12-07; `coreInviteAutoAccept`, off;
   offered only once M7 passes, else Blizzard's popup stays the only way). On
   `GROUP_INVITE_CONFIRMATION` (the event carries no invite id): read the queue's head once
   (`GetNextPendingInviteConfirmation`), and answer **that** handle, synchronously, at most once
   (Codex F3). Yes (`RespondToInviteConfirmation(invite, true)`) only when all hold (Codex F2):
   - the setting on; **my** ordinary run live, and it **may invite** now (its warnings out, its
     countdown over, out of combat, no click waiting: "When a batch is weighed"); I lead the group;
   - the handle, its type (suggest) and its target GUID (`GetInviteConfirmationInfo`; the GUID is
     the **target**, whoever suggested) all readable (`API.IsSecret`), the type suggest;
   - the target is the character of a **`waiting` row of this run** (ticked at the click, or
     admitted by `inv`: either way warned), not in the group, with no pending invite; a person
     without a row, or with a row for another character, is left to the popup (Codex F6: nobody
     invited without a warning);
   - room for one (6.4, pending counted).
   Then that row becomes `invited` and the pending table gets one entry, so the seat is reserved
   once and the row is never sent again. Anything else is left to Blizzard's popup, untouched.

## 7. Messages (Locale, `PP.LComm` for what the guild reads)

- Guild line: `Invitations pour Parse Orange dans 5 s : quittez vos groupes.` (0 s: `Invitations
  pour Parse Orange : quittez vos groupes.`)
- Whisper: `Invitation pour Parse Orange dans 5 s : quitte ton groupe.`
- Swap notice (6.8): `Invitations pour Parse Orange : connecte ton perso principal et
  chuchote-moi « inv » pour une invitation.` English: `Invites for Parse Orange: log on to your
  main and whisper me "inv" for an invite.`
- Both under 255 bytes, with the team's displayed name from `Locale` (`SECTION_<key>`).
- The page's strings, results and refusals in the addon's language (`PP.L`).

## 8. Secret values, restrictions

- Every client value read during a run goes through `API.IsSecret` first (system lines, names,
  GUIDs in the group). A secret one is skipped: the person stays `invited`.
- Nothing runs in combat: the start is refused; a run in progress pauses at
  `PLAYER_REGEN_DISABLED` (no warning, invite or convert sent) and resumes at
  `PLAYER_REGEN_ENABLED` with the same rows, sending only `waiting` ones, after a fresh group read
  and the leader check (Codex F6). The deadline keeps running.
- Nothing is saved but the settings, `coreInviteTeam` and `coreInviteHoldUntil` (a time): no
  names, no results.

## 9. To measure first (PartoutProbe, `Invitations.lua`)

One procedure per measurement, so each run is short: `invitations` (M1, M2, M4), `avertir` (M3),
`inv` (M6), `social` (M5), `suggestions` on A with `suggerer` on B (M7). `docs/FOREVER-PROBE.md`
says what each does.

**Closed (the owner, 2026-12-08: "we'll test it live").** M1, M2, M3, M5 and M6 measured, M4 but
for two cases; M7 not run. What stays unmeasured is checked live, in PR D's in-game checklist:
- a warning whisper to a target that isn't logged in, and its invite: what comes back, and that
  the row reads it as 5 says (else the row stays `no answer`, the safe side);
- a target already in another group (M4): the row stays `no answer` unless a line ties it;
- the raider page's label: section 13's **role rule** is the one source (solo, the group's
  leader, or a raid assistant: **Inviter**; otherwise **Suggérer**). The first live run also
  reads `C_PartyInfo.CanInvite()` (`/dump`) in a party, a raid and as assistant; a state where
  the two disagree is an issue fixed before the release, the role rule staying meanwhile (the
  click is right either way: the client makes it an invite or a suggestion). And Suggérer's click
  (the client's own suggestion; 6.9's auto-accept is not offered, M7 not run);
- a `/reload` with an invite pending, then **Démarrer**: refused until `coreInviteHoldUntil` (6,
  "Across a `/reload`"), then a run that doesn't invite that target twice or overfill the group.

The owner's two clients, A (the leader) and B; out of combat and instances. Each send is judged
on A (the call's error or return, `ADDON_ACTION_BLOCKED`/`_FORBIDDEN`, the events) and B (what
arrived).

**The probe never writes where the guild reads** (the owner, 2026-12-07): no GUILD or OFFICER
line, no channel, no SAY or YELL. It sends only whispers between A and B (or to the owner's own
offline character), A and B's own PARTY / RAID chat, and invites between them. Its sender
refuses any other chat type, and its test checks that.
- **M1** The invite paths without a click (P4 measured one from a click), B ungrouped each time:
  `C_PartyInfo.InviteUnit(B)` from a `C_Timer` 5 s after a click (the first batch's path); then B
  joins and leaves, and from A's first `GROUP_ROSTER_UPDATE` where B is gone, A invites B again
  from the handler (the later batches' path, an event; not after a decline, which may fire no
  event: P7 saw it on a join; Codex F8). B invited each time? The record says which path ran. A fresh
  third target after a real convert needs a third character: if none is at hand, this event path
  stands for the later batches, and the doc says so.
- **M2** `C_PartyInfo.ConvertToRaid()` (`HasRestrictions`) from `GROUP_ROSTER_UPDATE` with B in
  the party, no click: converted, and after how long does `IsInRaid()` say so? Then from a click,
  if not. Any `INVITE_TO_PARTY_CONFIRMATION` (with `willConvertToRaid`) during the procedure.
- **M3** The warnings (`HasRestrictions` on `SendChatMessage`; P5's whisper was typed by hand, so
  nothing automated is measured yet): with A and B in a party, from one click, a **PARTY** line
  (the stand-in for the guild line: same function, a chat type only A and B read) then **10**
  whispers to B in a row: how many reach B, any throttle line? Then the same from a timer, one
  every 0.2 s. Then 1 to the owner's own offline character (what comes back, and on which event,
  since it may land during the invites). #90's `question` procedure covers one whisper from a
  timer: run it first, and fold its result in (it answers a guild line with a whisper and
  sends nothing to GUILD itself). The result picks 6.2's (a) or (b), and the burst. **Measured
  (run #676, 2026-12-08): (b).** From one click only 5 of 10 whispers arrived, the rest dropped
  with no error or line; from a timer, 10 paced 0.2 s apart all arrived (FOREVER-PROBE.md). The
  offline whisper is still open. The GUILD line
  itself stays unmeasured: the feature always sends it first, inside the click, and the in-game
  checklist's first real run (a lead's, with the guild told) confirms it.
- **M4** The system lines (logged by shape only): invited, declined (B declines), not found (an
  invented name), offline (the owner's offline alt), already in a group, and an invite left
  unanswered: when does it expire, what does A see, what does inviting again while it is pending
  do, and does it survive A's loading screen and A's `/reload`. For each: the event (`CHAT_MSG_SYSTEM`, `UI_ERROR_MESSAGE`), the global or error id
  it matches, and whether it carries the target's full name. "Already in a group" needs B in
  **another** group: a consenting third character if one is at hand, else left unverified (and
  the row stays `no answer`). Joined and converted are not parsed (the group says them).
  **Measured (runs #677, #680, 2026-12-08, FOREVER-PROBE.md):** M1 both paths and M2 work without
  a click (a raid 0.2 s after the convert). A decline and an expiry give the **same** line,
  `ERR_DECLINE_GROUP_S`, the expiry about 60 s after the invite, so a `failed` reason says
  "declined or expired". A second invite to a target with one pending gives
  `ERR_ALREADY_IN_GROUP_S` (the pending table already prevents it). A pending invite survives A's
  `/reload`: the target can still join, so a new run waits out `coreInviteHoldUntil` (6, "Across a
  `/reload`"). Unknown name: `ERR_BAD_PLAYER_NAME_S`. Still open: the offline alt, and a target
  in another group (no third character).
- **M6** B whispers `inv` to A from an alt in the guild, then from its main: `CHAT_MSG_WHISPER`'s
  text, sender and 12th argument (the GUID): each present, secret or not; whether A could match
  the whole word and resolve the GUID to the expected roster character (Codex F6). Then A invites
  B from that handler (an event path, as M1's), and B confirms the invite arrived. Logged by shape
  only (yes/no, never the words). The open row "A whisper's payload" in this file's owner
  procedure is the same question. **Measured (run #682, 2026-12-08):** from an alt and from a
  main, the text, sender and GUID were all plain; the whole word matched, the GUID resolved to
  the sender's roster row, and the invite from the handler reached B (FOREVER-PROBE.md).
- **M7** Suggestions: B in A's party, A leading. B's `C_PartyInfo.CanInvite()` and
  `UnitIsGroupAssistant` (party, then raid with and without assist). A suggestion needs a third
  online character, not in the group: a consenting guildmate asked by whisper (never in guild
  chat), or the owner's own third account if any. With one: B invites C from a click: does A get
  `GROUP_INVITE_CONFIRMATION` (`GetInviteConfirmationInfo`'s type and GUID, secret or not) and C
  nothing until A answers? Then the same from a timer. A answers with `RespondToInviteConfirmation(invite,
  true)` from the event, no click, on the queue's head read once. **M7 passes** only if C is
  invited, Blizzard's popup for the answered invite closes (or never shows), and a second pending
  confirmation queued behind it still gets its own popup for A to decide (Codex F3); else 6.9's
  setting is not offered. **The owner has no third character** (2026-12-08: two accounts, a relog
  is the only other character): the procedures pass over the steps that need C (Skip on the
  third's step) and still read B's rights. **Without a third character, M7 isn't run:** the raider page's **Suggérer** (a click, the
  client's own behaviour) ships checked by the in-game checklist with a guildmate, and 6.9's
  setting is not offered.
- **Not measurable with two clients:** whether pending invites count against the party's 5 (6.4
  counts them, the safe side), and a full party's boundary. Written down as such.
- **M5** The Social window: our tab under the pooled ones before and after a rebuild (the window
  reopened; a feature-only rebuild, `FeatureAvailabilityChanged`, if one can be caused, e.g.
  Quick Join's list changing), our page over each native page and its level, a pooled tab's click
  (including the selected one) closing it, a native open request while ours shows (Raid Info's
  button path, `/raidinfo` or the keybind that opens Raid), Esc, the `O` key, and the taint log
  after using Blizzard's Raid page under ours. Screenshots.

Findings go in `docs/FOREVER-PROBE.md`, addon-agnostic ones in the porting guide.

## 10. Tests

- `test_core_invite.lua`: the injected core with fake time and group: the convert rule (solo: 4
  then convert then the rest only once a raid is seen; a full party: convert first; a party with
  members and outstanding invites; already a raid; the convert never seen → **Passer en raid**),
  every result reason, a line naming nobody, a line about someone not in the run, a frozen alt
  target joining, cancel then a new run with the old timers firing, authority lost mid-run and an
  incomplete read (goes on), leadership passed during the countdown, combat pause and resume,
  the deadline, the room cap, the end's `not invited` / `no answer`, re-invite and late joins.
- `test_core_invite_ui.lua`: the tab's anchor slot against 0 to 6 pooled tabs and a rebuild (on
  show, on the status event, on `FeatureAvailabilityChanged`), a new pooled button hooked, the
  page closing on a pooled tab's click (selected or not) and on a native open request, the ticks
  (main, alt, offline, in group), the picker.
- The load gate in Parse Partout (`test_boot` or its own): a member without a core never loads, a
  raider with a team loads in raider mode, a leader loads
  out of combat, a combat-deferred load reads the gate again, the switch off never loads, a
  refused load tried once, `Refresh()` on every notification, `PLUGIN_API` mismatch (nothing
  installed).
- `package-check.yml`'s exact-file and version steps (both TOCs), `test_toc`, the deploy.
- The `PLUGIN_API` mismatch runs **all three** plugin files and sees no hook, event or
  `PP.CoreLead` (Codex F10).
- The hold across a `/reload` (Codex on #110): an invite sets `coreInviteHoldUntil` to its time +
  90 s, a later one pushes it, an earlier one never pulls it back; after a load, the start refused
  before it (the page's seconds left) and allowed after; no name saved.
- The core: pending invites across a cancel and a new run (no slot reused, no target invited
  twice), a whisper-failure line during the invites leaving its row alone, a cancel during the
  warnings then **Inviter les restants** warning again (Codex F6, F7, F11); a loading screen
  ending the run and keeping the pending table; four pending invites expiring solo with no roster
  event, then the waiting run's target invited exactly once (Codex F12); a late decline clearing a
  `no answer` row's pending entry; an old pending invite expiring (and a roster event) during the
  warnings and during the countdown: no invite before the countdown's end, then exactly one after
  it and after any click required (Codex F13); the swap notice only to unticked people on an alt;
  `inv` from a core person's alt and main (one row, the whisperer), from outside the run's people,
  with a secret GUID or text, twice, after the end, from someone pending or in the group, during
  the countdown (sent only after it), and late with **no event after it** (sent at once when M6
  confirmed the handler's invite; else the **Inviter les suivants** button shown, Codex F1); `inv` during a **Réinviter** retry (ignored, F2); an alt pending from run A and the main
  whispering in run B with a roster rebuild between (ignored, F3); the recipients count with
  notices only, and the lockdown refusal (F4); an all-alt core: the start, a cancel before the
  first notice leaves, a late invite at 4:50 ending at 6:50 (F5).
- Invite rights: a lead in a group someone else leads is refused before any send and gets the
  per-row buttons; an assistant in a raid runs; rights lost during the countdown end the run.
- 6.9's auto-accept: yes only when every condition holds (the run may invite, I lead, the type,
  the target a `waiting` row's character, not grouped, not pending, room); a suggestion for an
  unticked person with no row (popup, Codex F6), one during the countdown, one for a target just invited, one for another
  character of a person with a row, and a secret handle, type or GUID are all left to the popup;
  a matching `waiting` row becomes `invited` once and is never sent again after the pending entry
  expires; the queue's head read and answered once.
- The raider page (section 13): the rows, **Inviter** for a raider who leads the group or is a
  raid assistant and **Suggérer** otherwise (by the group role, never the rank), the label
  following a lead or assist change, one call per click, the gate at the click (switch off, combat, a note moved to another team, the target
  grouped), the mode by the logged-in character's own rank, a rebuild on a promotion or a team
  change.
- The guild line raising: the whispers still go; the guild line alone raising ends the run with
  nobody invited.
- A mixed warning batch with the guild line off: one whisper fails (its call raises, or a
  whisper-failure line names it before its invite), the others succeed: that row is `not
  warned`, never invited even if its player is back online by the countdown's end, and
  **Inviter les restants** warns it again; the same failure with the guild line sent leaves the
  row `waiting`. With no swap notices, when the others have all joined, the run ends at once
  (the `not warned` row settled) and **Inviter les restants** shows; with swap notices out, it
  waits to its time limit.
- M1 inconclusive for the timer: the countdown ends on **Inviter** and nothing is invited before
  the click; M1 confirmed: the first batch goes by itself.
- The probe's sender refuses every chat type but WHISPER, PARTY and RAID.
- `test_locale`: the new keys in both languages.
- Mutation-test every new test.

## 11. Pull requests

1. **A: the measurements** (PartoutProbe `invitations`, section 9). Its results may change 6.
2. **B: the plugin's frame**: the folder, TOC, packaging, deploy, the load gate and the contract,
   the Options page and settings; the plugin loads and does nothing yet. A release between B and
   D would show an Options page for nothing, so until D only a dev build lists the page and loads
   the plugin (`CoreLeadGate.LIVE = false`; D sets it). The zip carries the inert plugin folder
   from B on. To see it from any character, a dev build's `/pp meneur essai meneur` (or
   `raider <équipe>`, `non`) sets the mode for the session whatever the rank; `/pp meneur` and
   `/pp erreurs` say where the plugin stands.
3. **C: the core and its tests** (`Plugins/CoreLead/CoreInvite.lua`, `tests/test_core_invite.lua`).
   What the measurements settled is built in: M1, M2 and M6 confirmed invites from a timer or
   an event and the convert from an event, so there is no **Inviter** or **Inviter les
   suivants** click (6.3, 6.4) and an `inv` is weighed at once (6.8); the warnings leave from a
   timer, 0.2 s apart (M3 (b)); a decline and an expiry are one reason (M4). 6.9 (accepting
   suggestions) isn't in it: M7 wasn't run. **Passer en raid** stays (a convert not seen after
   5 s). The pending table's own expiry is 75 s (M4's ~60 s and a margin; the decline line
   usually clears an entry first). The system lines reach the core already parsed by shape
   (`declined`, `grouped`, `notfound`, or a kind with no name); the parsing is D's. After Codex on
   #120: `grouped` fails its row but keeps the seat reserved (a duplicate invite to a pending
   target gives the same line, M4); `notfound` counts only against a row whose warning whisper
   went out; a guild line that fails with whispers off leaves the ticked rows `not warned` even
   when swap notices go on; a raid seen while **Passer en raid** waits ends the wait.
4. **D: the tab, the page and the live wiring**, then the in-game checklist (two clients,
   section 14). `CoreInviteLive.lua` feeds the core: the group read through `API.IsSecret`, the
   system lines by the client's globals (`ERR_DECLINE_GROUP_S` declined, `ERR_ALREADY_IN_GROUP_S`
   grouped, `ERR_CHAT_PLAYER_NOT_FOUND_S` and `ERR_BAD_PLAYER_NAME_S` not found, `ERR_GROUP_FULL`
   and `ERR_RAID_GROUP_FULL` naming nobody, a missing global skipped), `inv` from
   `CHAT_MSG_WHISPER`'s 12th argument, combat's end, loading screens; live in the lead mode only.
   `CoreInviteTab.lua` is the tab and the page (section 5's rules; `tests/test_core_invite_ui.lua`
   with a fake `SocialUIFrame`, `harness.lua`'s `newSocialUIFrame`). Decided while building:
   the lead's page in a group they can't invite to shows section 13's per-row buttons instead of
   the last run's results (its **Réinviter** needs rights the player no longer has); `/pp meneur`
   opens the page when the plugin has a mode, else says where it stands; the page's **Options**
   opens the Meneurs page itself (`Options.Open(key)`).

## 12. The owner's decisions (2026-12-07)

- The plugin: `ParsePartout_CoreLead`, "Parse Partout : Meneurs de core".
- The entry points: the Social window's tab and `/pp meneur` / `/pp lead`; no Annuaire button.
- The delay: 0 / 3 / 5 / 10 s, 5 by default.
- People on an alt: not ticked; the swap notice and `inv` instead (6.8), a setting.
- Suggested invites in v1: the raider page (13), also for a lead who can't invite (6.1), and the
  auto-accept of the core's suggestions (6.9) as a setting, only if measured, else Blizzard's
  popup.
- Addon messages between Parse Partout users: available later if needed; not in v1.
- Whoever leads the group or assists in the raid invites, whatever their guild rank: the raider
  page's button says **Inviter** for them (13).
- The probe writes nothing in guild chat or any channel (section 9).

## 14. The in-game checklist (PR D)

Two accounts (A a lead, B a raider of A's core; `/pp meneur essai ...` in a dev build when the
ranks don't fit), the guild told before the first real run. `/console scriptErrors 1`; Bugsy read
after each `/reload`.
1. **The tab:** in its slot under Blizzard's side tabs on `O`, after the window closes and opens
   again, and after Quick Join's list changes; its tooltip. **The page:** over each Blizzard page,
   closed by each side tab (the selected one too), the Raid key, Esc, the window's close; the
   taint log after Blizzard's Raid page is used under ours.
2. **The list (section 15):** the header (title, team, "N membres", "N sélectionné(s)" for a
   lead only); A's core, the player left out, En ligne then Hors ligne (each folded, saved across
   a `/reload`; the bars faded, not like a selected row); the class icons, greyed offline; the
   names in one column, offline ones too; with no scroll bar, the headers reach the footer's
   right margin; a lead's hover **Inviter** (one invite, no guild line or whisper, the boxes
   kept), gone when the pointer leaves the row;
   B online ticked; B on an alt listed under the alt with "Alt de <main>", unticked, "Avertir
   seulement"; a row's click ticks it; **Tout sélectionner**; offline greyed, compact, no box;
   "Dans le groupe" in green; ticking past the raid's room refused, the line in the footer.
   Long names and the French: nothing overlaps; a row's tooltip (the level).
3. **A run solo, delay 5:** the guild line in the click, B's whisper, "Avertissement des joueurs…
   n/m", the countdown in large gold, B's invite ("Invitations envoyées : 1/1"), B joins ("Dans
   le groupe"); **Annuler** during the warnings, then **Inviter les restants (N)**.
4. **Results:** B declines ("Refusé ou expiré", then **Réinviter**); B leaves the invite to expire
   (the same, after about 60 s); B already in another group or pending (`ERR_ALREADY_IN_GROUP_S`:
   "Déjà dans un groupe", the seat kept); a whisper and an invite to an offline alt (still open
   from M3, M4: what comes back, and the row's state).
5. **The convert:** A and B in a party with more ticked than its room: the convert, then the rest;
   **Passer en raid** if no raid is seen 5 s after.
6. **`inv`:** B on an alt, unticked, gets the swap notice; B logs on to the main and whispers `inv`:
   one row, invited at once; a second `inv` ignored. Then B declines and logs back on to the alt:
   the alt's name and box on the row, its second line "<main> · Refusé ou expiré", whole with a
   long name, and **Réinviter**'s tooltip naming the main (Codex on #123).
7. **Combat** during the warnings pauses them, its end resumes; a `/reload` after an invite holds
   the next start, the seconds counted.
8. **The raider page (B):** no Tout sélectionner and no count on the right; no sentence in the
   footer, **Tout inviter**'s tooltip says how; **Inviter** solo or leading, **Tout inviter (N)** (no guild line,
   no whisper; its invites paced as a lead's; the convert from a full party B leads; "Inviter
   les principaux" with someone on an alt), **Suggérer** in A's party with no batch button;
   `/dump C_PartyInfo.CanInvite()` in each state against the label (section 9, "Closed"); a
   suggestion reaches A's popup.
11. **The options page (section 15):** Invitations de raid in the list, its three sections, the
   delay's dropdown, everything greyed with the switch off; a raider sees the switch and the note.
9. **The switch** off with a run going: the run ends, the chat line says why, the tab goes.
10. **Both languages:** the page, the guild line and the whisper in `PP.LComm`'s language.

## 13. The raider page

A raider whose note names a team (section 2's raider mode) gets the same tab and page, simpler:
- the core is their own team (no picker); the list is its people, the player's own person left
  out, with presence (main, alt, offline) and "dans le groupe";
- one button per online row not in the group: **Inviter** when I can invite (solo, I lead the
  group, or I'm an assistant in a raid: `UnitIsGroupLeader`, `UnitIsGroupAssistant`), **whatever
  my guild rank** (the owner, 2026-12-07); **Suggérer** otherwise. The label follows the group
  role at every redraw (`GROUP_ROSTER_UPDATE`, `PARTY_LEADER_CHANGED`); this rule is the one
  source, and the live checklist compares it with `C_PartyInfo.CanInvite()` (section 9, "Closed"). Its click calls `InviteUnit` once for that row's character
  (P4: from a click, it works); the client itself makes it an invite or a suggestion to the
  group's leader, so a role changed between the redraw and the click still does the right thing.
  The row then says "invité" or "suggéré" until the group shows them, or for 120 s;
- **at the click**, the gate again (Codex F4): the switch on, `Roster.Home()`, a complete read,
  the same mode and team as the page was built for, the target still an online core character
  not in the group, out of combat; else nothing is sent and the page is rebuilt;
- nothing else: no warning, no guild line, no countdown, no `inv`, no settings but the module's
  switch. Never more than one call per click. **Since the UX pass (section 15)** a raider who can
  invite also has **Tout inviter**, a quiet run.

A lead who can't invite (6.1) gets these same buttons.

## 15. The UX pass (after PR D)

The owner's audit of PR D asked for an "Invite all" on the raider page; a spec and mockups followed
(the owner, 2026-12-09; its French labels aren't meant to be used, ours are in `Locale.lua`). What
changed, in `CoreInviteTab.lua` unless said:
- **Names:** the page and the options page are **Invitations de raid** (EN Raid invites, Raid
  invitations); `/pp erreurs`'s line too. The Locale keys keep their `COREINV_` names.
- **The header:** the title, the team on its right (a `WowStyle1DropdownTemplate` for a lead with
  no team in their note, disabled during a run; else the team's name in its colour), then
  "N en ligne sur M" and, on the right, "N sélectionné(s)" (a lead), "N à inviter" (a raider) or
  "Les suggestions vont au chef du groupe." (no invite rights). The explanatory sentence is gone.
- **The list:** as wide as the page; En ligne (N) then Hors ligne (N), the Annuaire's collapsible
  header art in gold; Hors ligne folds, saved (`coreInviteOffline`). No level (it's in the row's
  tooltip), no "En ligne" or "Hors ligne" on rows. Rows 24 high, 38 with a second line (an alt's
  "Alt de <main>", a result, a result about another character "<name> · <result>"), 20 offline.
  A row's state or its button on the right, the name taking the rest. While a run goes, its
  people stay under En ligne.
- **Selecting (a lead):** a row's click ticks it; **Tout sélectionner** in En ligne's header ticks
  every online character, alts included, or none, and refuses with a line past the raid's room.
  The client has no partial state for a check button: it's checked only when all are. An
  unticked alt says "Avertir seulement" when the notice is on, a ticked one "Inviter cet alt".
- **The footer:** a divider, a text that wraps, the buttons; it grows when the text needs it and
  the list gives way. A lead: the settings in two lines ("Guilde · Chuchotements · Rappel aux
  alts", "Délai avant les invitations : 5 s"), **Lancer les invitations (N)** and **Options**.
  During a run: "Avertissement des joueurs… n/m" (the core counts its warnings), the countdown in
  large gold, "Invitations envoyées : n/m", the pause; **Annuler** (and Options); **Passer en
  raid** with Annuler when the convert wasn't seen. After a run: its results in one line, the
  empty kinds left out. Refusals, combat and the hold replace the text.
- **Inviter les restants is a selection (my call):** when a run of this team ends, the boxes are
  set to its people never invited, and nobody else of it; the button reads **Inviter les
  restants (N)** until a box changes, then **Lancer les invitations (N)**. One button, and
  someone who declined isn't ticked again by default (Codex's first finding on #123).
- **The raider's Tout inviter (section 7 of the spec):** `core.Start(..., quiet)`, the same run
  with no guild line, whisper or notice and no delay, whatever the lead's settings: the same
  room, pacing, convert, results, hold and cancel, no second engine. Its targets are the online
  mains not in the group, not pending, no row button of theirs used in the last 120 s; with
  someone on an alt it reads **Inviter les principaux (N)** and says alts go one at a time. Each
  row keeps its own **Inviter**. The run's events are therefore live in both modes
  (`CoreLead.Refresh`: `SetActive(mode ~= nil)`), and a change of mode or team ends a run going,
  with its chat line (`Live.EndRun`).
- **Suggest mode (no invite rights, either mode):** a **Suggérer** per row, no batch, no
  Options, a footer line saying each suggestion goes to the leader separately.
- **Colours:** green in the group, gold invited or pending, orange declined, no answer or
  already grouped, red an invite error, grey offline and secondary text.
- **The options page:** three sections, Général, Avant les invitations (with a line saying
  these are a lead's), Personnages secondaires; the delay is a `WowStyle1DropdownTemplate`
  (radios where the client has none): **an exception to CLAUDE.md's "radio groups, not
  dropdowns"**, asked for by the spec. Everything under the switch greys out with it.
- **Not done:** an in-game preview of the spec's scenarios (40 people, nobody online, long
  names): the tests cover them, and `/pp demo`'s idiom could give the page one if wanted. The
  divider is a plain colour line, not an atlas.

### The polish pass (the owner's review of the UX pass, 2026-12-09)

Screenshots of the UX pass and a review with a mockup; again ours are the French words.
- **Each count said once:** the header's left says the core's size ("13 membres"); the online
  count is En ligne's header; what a start takes is on its button. The right says "N
  sélectionné(s)" for a lead and nothing else (the raider's "N à inviter" and the suggest
  mode's line are gone; the suggest footer still says where suggestions go).
- **A raider's "Tout sélectionner" label without its box was a bug** (the label wasn't hidden
  with the box after a mode change): both now hide together.
- **Headers:** the bar's textures at 55 % alpha, the gold text whole; **En ligne folds too**,
  saved (`coreInviteOnline`), Tout sélectionner staying on its header.
- **Alignment:** a lead's names all start after the boxes' column, offline ones too; the scroll
  frame keeps the scroll bar's 30 px gutter only when the list scrolls, else it ends at the
  footer's 12 px margin.
- **Class icons:** the Annuaire's (`Annuaire.ClassIcon`, the character-creation sheet), 16 px
  before the name; offline desaturated at half alpha. The names keep their class colour.
- **The footer** is as tall as what it holds: 8 px, the text, 8 px, the buttons, 8 px. The
  lead's second line is "Les invitations commencent après **5 secondes**", the duration in gold.
  The raider's sentence moved into **Tout inviter**'s tooltip (with "mains only" when someone is
  on an alt); the footer then shows only a line worth reading (combat, the hold, a refusal, a
  client line naming nobody).
- **A lead's hover Inviter (my call on the details):** on an online row not in the group, not
  pending and not just invited, while the pointer is on the row or the button, over its state;
  its click is the raider's row path (`Tab.Send`: the gate again, one `InviteUnit`, no warning),
  and the row then says "Invité" with no box, so the next start leaves that person out. Not
  during a run, and not where the row offers Réinviter.

### The final adjustments (the owner's review, 2026-12-09)

- **Tout sélectionner has three states:** empty, a gold dash on the empty box when some are
  ticked (the client's check button has no third state, so the dash is our texture), checked
  when all are. A click on the dash selects all.
- **"Avertir seulement" in a muted gold**, and the row's tooltip says what a start does: the alt
  gets a whisper to log on to its main and whisper `inv`; ticking it invites the alt instead.
- **The header's right says what a start does:** "3 sélectionné(s)", "3 sélectionné(s) · 1
  rappel" (the online alts left unticked, with the notice on: exactly the core's `notices`),
  "Aucun sélectionné".
- **Codex on #125:** the seed after a run is exclusive: every person of the team gets a box
  value, ticked only if the run never invited them, so a main the lead left out stays out of
  **Inviter les restants**. With nobody ticked and reminders due, the start is **Envoyer les
  rappels (N)** (the core accepts a reminder-only run, 6.8: a core all on alts), and the header
  says "Aucun sélectionné · 1 rappel". `CoreLead.Refresh` compares the lead's effective team
  (their note, else their pick) as it compares a raider's: a note naming another team mid-run
  ends the run, with its line.
- **Codex's follow-up on #125:** the boxes are keyed by the person (`e.key`), not the character
  shown, so someone left out on an alt who logs on to their main stays out, and a ticked alt
  never invited stays in the rest. After a run, until a box changes, nobody it didn't seed is
  ticked (a newcomer to the core included). The seed compares the run itself (run ids restart
  with a new core). A pick refreshes the plugin's tracked team at once, and a team change ends
  only a run whose team is no longer the player's.
- The owner's next UX pass, later: the countdown, the invitation progress, partial failures and
  the completed results.
