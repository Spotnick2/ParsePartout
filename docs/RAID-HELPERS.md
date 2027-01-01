# Raid and dungeon helpers (#194): the plugin, its roadmap, what to measure

**Status: plan, before code.** It gets an adversarial review first (CLAUDE.md, "Plans").

Small helpers raiders used to get from WeakAuras or MRT, in a load-on-demand plugin,
`ParsePartout_Raid`. Nothing disruptive: every feature has its own switch, most are opt-in. The
issues are #195 to #214; this document orders them, designs the plugin they share, and lists
what the client must be measured on before each is planned in detail.

## 1. What the client allows

Measured (porting guide; the sibling repos' probes):

- **No combat log.** Registering `COMBAT_LOG_EVENT_UNFILTERED` is a forbidden action.
- **Another player's cast hides its spell.** `UNIT_SPELLCAST_SUCCEEDED` fires for a group
  member, but its spell id is secret (Buffy's probe, 70959).
- **Auras are secret for the whole group in combat**, the player's own included, and an index
  read throws. `C_Secrets.ShouldAurasBeSecret()` was seen turning true **out of combat at a
  boss**, before the pull (`ADDON_RESTRICTION_STATE_CHANGED`: Encounter and Chat, GlassActionBars
  on 71037). A ready check in front of a boss may fall in that window.
- **Health and power are secret for every unit, in and out of combat** (the player's own mana
  included). `UnitPowerMax` read plain for the player and the pet but secret for a hostile NPC:
  for a raid member it's secret too (M5), so never compare it either. Lua can't compare, sort or
  threshold them. The client takes
  them straight into widgets (`StatusBar:SetValue`, `SetFormattedText`), and a colour curve through
  `UnitPowerPercent(unit, nil, false, curve)` gives a colour or an alpha a region can use, without
  Lua ever reading the value.
- **`SetRaidTarget` is protected**: a secure button's macro (`/tm <n>`) places a mark on a click.
- **Addon messages**: PARTY and RAID delivery, echo, sender and throttling were measured in
  open-world combat (70790); GUILD and WHISPER in a dungeon, trash combat included (71139).
  **At a raid boss, RAID is refused** (M8, 2026-12-20): result 11, 10 s into each of six pulls;
  the other channels weren't tried. The Chat restriction runs from `ENCOUNTER_START` to
  `ENCOUNTER_END`. No message was sent between the pulls, so **a send after a boss waits for the
  Chat restriction to clear**, not for `ENCOUNTER_END` (which can be missing, below), and its
  delivery is checked in game by the first feature that needs it.
- **A creature's GUID read secret in raids and dungeons** (M6c: every read, 3,976 of them), so no
  NPC seen there could be known by its id.
- **Chat, from Guildy's notes (GPL-3.0, behaviour only; not yet measured by us):** an addon can
  post in guild chat only inside a key press or a click (from a timer or an event it's
  `ADDON_ACTION_BLOCKED`), and in instances and encounters chat texts and senders can be secret.
  So any public post (#213's raid chat option, #210's reminder) rides on the player's own click,
  and nothing is ever read from chat in an instance without a secret check.
- **`ENCOUNTER_START` and `ENCOUNTER_END` are plain**, but a summoned dungeon boss sent no
  `ENCOUNTER_END`, and the Encounter and Chat restrictions stayed on until the instance was left
  (GlassPearls, 71346). A missing end must never leave one attempt's state running into the next.

What still works is the guild addon's own strength: **each player's client knows what its player
did, and tells the others** by addon message, outside a boss encounter. A player without Parse Partout is then unknown,
never "fine".

## 2. The roadmap

Two tracks. The plugin's features load only in instances; two related features don't belong in
it, because they're used in town.

### Track 1: the plugin (in raids and dungeons)

| Step | Issues | Why here |
|---|---|---|
| 1. The plugin and the repair warning | #194, #195 | The foundation, proved end to end by the smallest feature: one read of the player's own gear, on by default. Needs M0 and M1. |
| 2. The repair bot | #196 | On by default. **Announced by the engineer's own client** (the owner, 2026-12-20): it knows its own summon cast (22700, 1307385 or 1324661; the player's own spell id stays plain, M7) and tells the group by addon message (section 3.5, M6b), out of combat, once the Chat restriction is off; its delivery in a raid instance is part of #196's in-game check. A bot from a player without Parse Partout goes unseen. Seeing it (the owner's first choice, 2026-12-17, Stakeout's way) needs its NPC id, and every creature GUID read secret in raids and dungeons (M6c, 2026-12-20). The engineer's cast itself is unmeasured: the owner has no bot. |
| 3. The raid tools bar | #206 | Native marks, ready check and countdown: they work for raiders without the addon too. Needs M6 (measured). Marking and targeting start from Stakeout's measurements (its `docs/FOREVER-PROBE.md`, sections 1, 5 and 9, and `range`): `SetRaidTarget` is protected and `TargetUnit` forbidden, so a mark is a secure `/tm` macro on the player's click; `/tm N` toggles and `/tm !N` keeps; a marked unit's index reads back secret. |
| 4. The ready check | #205 (responses), #197, #198 | One hook on the ready check, three views. **4a (section 9): the missing buffs in raid chat, #205's first piece (the owner, 2026-12-19).** #205's responses need only M2 and can ship alone if M3 or M4 fail. #197 and #198 need M3 and M4; #198 embeds LibGroupBuffs. #205's preparation details come after #197 and #198. **4b (section 10): #197's plan.** |
| 5. Dungeon and gear | #201, #200 | Independent and local; #201 follows GlassPearls' measured behaviour (section 11), #200 needs its generator. Either can move forward whenever a raid step waits for a measurement. |
| 6. Cooldowns and recovery | #199, then #212, #202 | M8 closed the caster's announcement (M7) **during a boss** (2026-12-20), so #199 needs another design. #202 can stay local: each client sees a member come back to life by its own poll (M9) and sends nothing. #212 opens after the wipe (M10): it sends once the Chat restriction clears, and **delivery then is unmeasured** (M8), its first in-game check. |
| 7. Healer mana | #204 | Display only (section 1): bars, and a colour or alpha curve for the threshold. M5 (2026-12-20): the assigned role is plain on `raidN`, and the alpha path takes on every member. |
| 8. Plans and loot | #209, #210, #211, #213 | The largest: saved plans, revisions over the wire, timed prompts, one loot announcer. M10, M3 and M12 are measured (2026-12-20) and hold: plans go out before the pull, #213's list after the kill, once the Chat restriction clears. **Sends are accepted 5 s after a kill** (M8b, 19 of 19, 2026-12-20); another client's receipt is each one's first in-game check. #213 needs no announcer: section 14. |
| 9. Judgement of Wisdom | #203 | **Not possible** (M11, 2026-12-20): the target's debuffs can't be read at a boss, and the paladin's own client can't announce its cast on RAID there either (M8). Closed as not planned. |

### Track 2: outside the plugin

- **#208, raid lockouts before invitations**: in the core invites plugin and the Annuaire, used in
  town before anyone zones in. A real saved raid's identifiers, reset and availability are
  measured in its own issue first.
- **#214, the guild's loot history**: in the guild window; Guild News is measured first.

### Where this differs from the roadmap Codex suggested

- **Healer mana (#204) is not a quick win.** Mana is secret for every unit, in and out of combat:
  no Lua code can find "the healer at 15%", sort the healers or hide the panel when all are full.
  What's left is drawing: bars, and a client-side curve that colours or fades a row below a
  threshold. Blizzard's raid frames already show mana bars. M5 is measured: it can be drawn.
- **The plugin and the two agreed defaults (#195, #196) come first**, and the toolbar (#206) right
  after: it is the one P1 that is native and works for everybody.
- **The ready check's responses (#205's first pass)** join #197 and #198 in one step, once M2 to
  M4 say what a ready check at a boss can still read.

## 3. The plugin

### 3.1 Its shape

A load-on-demand addon in Parse Partout's zip, as `ParsePartout_CoreLead` (#107,
docs/CORE-INVITE.md section 2):

- `Plugins/Raid/`, moved to `ParsePartout_Raid` by `.pkgmeta`'s `move-folders`; its own TOC
  (`## Dependencies: ParsePartout`, `## LoadOnDemand: 1`, `Notes` and `Notes-frFR`); the deploy
  copies it as one more folder, and CI's package check lists its files and its TOC's version.
- **The contract**: its first file, `Contract.lua`, checks `PP.PLUGIN_API`, the one integer both
  plugins share (3 since #171, defined once in Parse Partout, bumped only for an incompatible change of the
  shared contract), and sets its own `ns.ok` only when it matches; every other file starts `if not ns.ok then return end`.
  A mismatch records one `/pp erreurs` reason and installs nothing.
- **Its settings and strings are Parse Partout's**: `PP.Settings`, `Locale.lua` (French first),
  the Options page. A player turns a feature on without loading anything; the plugin holds the
  code and the data.

### 3.2 When it loads: `RaidGate.lua` (in Parse Partout)

The catalogue of built features, one row each:

```lua
Gate.FEATURES = {
    { key = "repair", setting = "raidRepair", where = { raid = true } },
    -- one row per feature as it's built
}
```

`where` holds `IsInInstance()`'s instance types the feature runs in (`raid`, `party`, and
`none` for the world outside instances). A type's value is `true`, or the name of the setting
that chooses it: the raid tools bar's content is the player's (#229, section 8.3). It lives
here only: the plugin reads it from the gate, so the two can't disagree.

The gate loads the plugin when, all at once:
1. the module's switch, `raidHelpers` (**off by default since v1.15.0**, #291: docs/OPTIONS.md
   section 2, "Modules à activer"), is on;
2. at least one feature in the catalogue is on **and** runs in the current instance type;
3. out of combat, read as `InCombatLockdown() or UnitAffectingCombat("player")`: after a `/reload`
   in combat the lockdown still reads false at `PLAYER_ENTERING_WORLD` while
   `UnitAffectingCombat` is already true (M0, run #816); else at `PLAYER_REGEN_ENABLED`, where the
   whole gate is read again.

It's read at `PLAYER_ENTERING_WORLD` (an instance is only entered or left through a loading
screen) and on every switch change. M0 measured `IsInInstance()` and `GetInstanceInfo()` already
right at that event, entering, leaving and after a `/reload` inside (71427), so there is no
second, delayed read. **No guild condition and no
group condition**: a feature that reads only the player works for anyone running Parse Partout,
alone in the raid too; one that needs guild data or a group says so itself.

A refused load (missing, disabled) or one that raised is recorded once in `/pp erreurs` and not
tried again this session, CoreLeadGate's rule. With every feature off, it never loads.

**The client can't unload an addon.** Once loaded, the gate calls `PP.Raid.Refresh()` on every
`PLAYER_ENTERING_WORLD` and switch change, and the plugin turns each feature on or off from the
context. Leaving the instance, or turning a feature off, makes it inert: events unregistered,
frames hidden, nothing sent or received. The memory is freed at the next `/reload`.

`/pp erreurs` gets one line from `Gate.StateText()`: loaded, waiting for the end of combat,
refused (and why), or the first reason it isn't loaded.

### 3.3 Inside the plugin

- **`Raid.lua`**, the framework: `ns.Feature(spec)` with `key`, `Enable(ctx)` and `Disable()`
  (its `where` is the gate's). The **context** is the instance type and `GetInstanceInfo()`'s
  instance id. `PP.Raid.Refresh()` reads it and the switches: a feature that should run gets
  `Enable(ctx)`; one that shouldn't gets `Disable()`; one that runs **and whose context changed**
  (raid A to raid B with no "outside" seen between) gets `Disable()` then `Enable(newCtx)`, so
  every entry is an entry. `Enable` is never called twice in a row, nor `Disable`.
- **An activation number per feature**, raised at each `Enable` and `Disable`. Every delayed
  thing a feature starts (a timer, an alert waiting for combat's end, a queued message) carries
  the number it was started with and does nothing if it has changed: an off and on again never
  revives the previous activation's work.
- **Each feature is its own pair of files**, the project's idiom: a pure core with every client
  call injected, tested on its own, and a live file that feeds it.
- **Secure frames** (the toolbar, #206) are the exception to "off hides at once": in combat a
  secure button and its parents can't be shown, hidden or changed (porting guide). Off stops
  everything else at once, and the protected change waits for `PLAYER_REGEN_ENABLED`, which reads
  the switches and context again. Until then the button may stay visible and usable: documented
  on its Options line.

### 3.5 Group messages (from #196 on)

- **`Comm.Send` learns the group channels.** Today every send, PARTY and RAID included, is refused
  outside Parse Partout's guild, at the call and again when ChatThrottleLib or the pacer lets it
  leave (`Comm.lua`, the `guild` checks). For `PARTY` and `RAID` that check becomes a live group
  check (in a raid for RAID, in a group for PARTY), at the call and in both delayed paths; GUILD
  and WHISPER keep the guild check exactly as today, which regression tests pin. A guest from
  another guild running Parse Partout can then announce their repair bot.
- **A group number**, raised at every `GROUP_LEFT` and `GROUP_JOINED` (both in the 71427 dump;
  M6b confirms they fire on a leave and a join inside an instance). An ordinary member joining or
  leaving the player's group doesn't change it.
- **Every group send carries a `still()`**: the feature's activation number unchanged, the same
  instance, still in a group of that kind, **and the group number unchanged**. A message queued
  before the feature went off, the instance was left, or the player left their group (even to
  join another of the same kind in the same instance) never leaves (Comm's existing `still`,
  reported "stale"). A regression test queues a PARTY announcement, leaves and joins another
  party in the same instance before it leaves, through both delayed paths.
- **Receiving**: the plugin registers its kinds with `Comm.On` once, when it loads (a message
  before that is lost, fine for announcements). Each handler returns at once unless its feature
  is active, the channel is `PARTY` or `RAID`, and the sender is in the current group (matched by
  `GetUnitName(unit, false)` over the group's units, the porting guide's name form) and isn't the
  player. Accepted from any group member running Parse Partout, guests included: it's the raid,
  not the guild.
- Sent on `RAID` in a raid group, `PARTY` in a party: the group decides, not the instance type.
  A feature holding group state listens to `GROUP_ROSTER_UPDATE` while active and drops what no
  longer applies.

### 3.4 Options: the page « Raid et donjons »

The module's switch first, then one switch per built feature, each saying where it runs
(« dans les raids », « dans les donjons »), its finer settings under it. Every switch goes
through `PP.Settings` and calls `Gate.Toggled()`. Since #285 (docs/OPTIONS.md) the page is made of
titled panels, the explanations in tooltips: the module, « En entrant dans un raid », « Dans les
donjons », « À l'appel » (the chat report, the player's buffs) and « Panneau du chef de raid et des
assistants ». The page « Appel » (#205) is gone.

The raid tools bar has had its own page, « Barre d'outils de raid », since #233 (the owner): its
settings and its layout didn't fit on this one. That page has the bar's switch first (greyed while
the module is off), then where it shows, its sections, the lock and the pull's seconds. In a right
column, « Disposition » holds Apotheca's four settings (section 8.1). « Raid et donjons » keeps a
line pointing to it.

## 4. Step 1: the repair warning (#195)

- **When**: at each `Enable` in a raid, which the framework makes once per entry (section 3.3):
  a loading screen into a raid, raid A to raid B, a `/reload` inside, and the switch turned on
  while inside. One scan, no listener, no polling, nothing saved.
- **What**: the equipped items' durability, slots 1 to 19 (`GetInventoryItemDurability`, M1). Its
  two returns are each checked for a secret before any use. Only a readable pair of numbers with
  a positive maximum counts; a broken item (current 0) is 0%. An item with no durability, a
  secret or a missing value is skipped, never taken as broken or as fine.
- **Below the threshold** (`raidRepairThreshold`: 25, 50 or 75 %, default 50; the fraction is
  compared before rounding, and exactly at the threshold doesn't warn): a large message in the
  middle of the screen in our own frame (never Blizzard's `RaidWarningFrame`), a chat line naming
  the lowest readable item (its slot's name when the item's name isn't loaded), and a sound.
  Nothing is sent.
- **In combat at the entry**: the alert waits for the end of combat, then the scan runs once.
  Its one delayed thing is that `PLAYER_REGEN_ENABLED` registration, which `Disable` removes, so
  a leave, an off or a new entry cancels it without the activation number (built, `ns.Current`,
  for the features whose delayed work outlives an event). Durability itself stays readable in combat (M0, run #816), so the wait
  is only for the alert.
- **Unreadable**: if nothing is readable, nothing is shown; it never claims the gear is fine.
- **On by default**, its own switch; raids only for now (dungeons could be an option later).
- Tests: the pure core (the lowest item, exactly at the threshold, broken, zero-maximum and
  missing items, one slot secret beside a broken one, nothing readable), the framework (raid A to
  raid B, on inside a raid, an off and on while an alert waits for combat), the gate (loads only in a raid with the feature on, waits for combat, a refusal recorded
  once, never with everything off), the plugin's contract, and inert when off.

### In game (PR B)

Deploy, `/reload`, then:
1. Outside, `/pp erreurs`: « Raid et donjons : pas chargés ».
2. Your gear below 50 %, enter a raid: the large line, the chat line naming the item, the sound;
   `/pp erreurs`: « chargés, actif : l'avertissement de réparation ».
3. A `/reload` inside: the alert again. Leave: « chargés, rien d'actif ici ».
4. Enter a raid in combat (or `/reload` in a fight inside): nothing until the fight ends, then
   the alert, once.
5. Options > Raid et donjons: off then into a raid, nothing; 75 %, the alert at a lower wear.
6. A dungeon: nothing loads (raids only).

## 5. What to measure

A PartoutProbe file, `Raid.lua`, with guided procedures (`/fp steps partout <name>`). Each
measurement names the issues it unblocks. Nothing goes to chat; a ready check and a countdown are
the stimulus, started by the owner's own click.

**`raidseul`: alone or in a party, a dungeon entered and left.**
- **M0** At `PLAYER_ENTERING_WORLD`, the next frame and `LOADING_SCREEN_DISABLED`:
  `IsInInstance()`, `GetInstanceInfo()`'s type and id, `InCombatLockdown()`,
  `UnitAffectingCombat("player")` (secret or not) and whether durability reads. On entering, on
  leaving, on a `/reload` inside, and a `/reload` in combat when practical (the gate, #195).
- **M1** `GetInventoryItemDurability`, every slot: plain or secret, and the values (#195).
- **M4** `C_PaperDollInfo.GetTemporaryEnchantmentInfo(slot)` (the dump's; the global
  `GetWeaponEnchantInfo` is a deprecated wrapper around it), with an oil or stone on each hand:
  plain or secret (#197). Read again at M3's ready check.
- **M6** A button's click calling `C_PartyInfo.DoReadyCheck()` and `C_PartyInfo.DoCountdown(n)`,
  and the countdown's cancel: done, blocked or `ADDON_ACTION_FORBIDDEN`, and
  `START_PLAYER_COUNTDOWN`'s payload on the second client; a secure button's `/tm` macro, both
  mouse edges registered, placing a mark, out of combat (#206). Needs a party as leader.
- **M6b** A PARTY message reaching the second client inside a dungeon, and `GROUP_LEFT` /
  `GROUP_JOINED` on leaving and joining a party inside it (measured, run #814). The engineer's own
  cast is the fallback route only, and the owner has no bot to cast: its pieces are measured
  apart (M7, and a message sent from code, not a click).
- **M6c** A repair bot seen nearby, passively, in a raid (Stakeout's way): `NAME_PLATE_UNIT_ADDED`,
  the target and the mouseover; for each unit, its GUID plain or secret and its NPC id (14337
  Field Repair Bot 74A, 254695 Repair Bot, 277849 Portable Repair Bot, from Wowhead Forever),
  `UnitPlayerControlled` (Stakeout skips player-controlled units: a summoned bot might be one),
  combat, and the friendly nameplates CVar; per instance type, how many creature GUIDs were
  secret. Always on in the probe; the owner only plays (#196).
  **Zero sightings decide nothing alone** (Codex on #219): they can't tell "no bot" from "a bot
  the client can't read". Two witnesses that don't depend on the bot's GUID: a group member's
  bot summon (`UNIT_SPELLCAST_SUCCEEDED` on `raidN`/`partyN` with 22700, 1307385 or 1324661, the
  client's summon spells for NPCs 14337, 254695 and 277849; never 22704 or 1263034, which craft
  the item; per instance type, how many group casts read secret), and the guided
  `/fp steps partout bot`: the owner presses Seen at a bot, then reads each source on that bot on
  purpose: the mouseover by typing `/fp partout bot` with the cursor still on it, the target and
  every nameplate shown (a plate up before Seen included) by a Read press. A read of the bot
  passes, a secret GUID fails (the answer); another NPC, a player or nothing is inconclusive and
  says to go Back and try again. The fallback is chosen only from a witnessed deployment: a `bot`
  run with a conclusive result, or a sighting-free raid with a recorded summon.
- **M7, already measured**: the player's own `UNIT_SPELLCAST_SENT/START/SUCCEEDED/FAILED` keep a
  plain spell id and cast GUID in combat, and `C_Spell.GetSpellCooldown`'s start and duration turn
  secret (ForeverCombatAssistant's `docs/FOREVER-PROBE.md`). So a caster announces its cast, and
  the countdown comes from the spell's known cooldown, never from reading it (#196, #199).
  Forever re-ids some spells (Buffy's note): #199 confirms its own spells' ids.

**Measured on 2026-12-20 (docs/FOREVER-PROBE.md, « The raid night »).**
**`raidsoir`: a raid night, the second account in the raid; passive (each client asks to arm on entering a raid instance, the night's Warcraft Logs report is the ground truth).** Only what no sibling measured
(a sweep of the sibling repos' probe docs and the porting guide, 2026-12-18); each item cites
what is already known, so the probe reads only the gap.
- **M2** The ready check, at a raid in front of a boss: `READY_CHECK`, `READY_CHECK_CONFIRM`,
  `READY_CHECK_FINISHED` and `GetReadyCheckStatus(raidN)` for every member, plain or secret
  (#205). Known: `GetReadyCheckStatus("player")` waiting/ready/nil in a party out of combat
  (LibShowcase, 70959); the raid tokens and a boss are the gap.
- **M3** At that ready check, out of combat in the raid: `ShouldAurasBeSecret()` and
  `ADDON_RESTRICTION_STATE_CHANGED`'s states, then the player's own aura walk and one raid
  member's, and M4 again (#197, #198, #210). Known: at a dungeon boss the Encounter and Chat
  restrictions go active **before the pull** and auras turn secret out of combat
  (GlassActionBars, 71037); aura reads are plain out of combat in the open world and throw in
  combat (Priestly, GlassRaidFrames). The gap is a raid's ready check, between pulls. A blocked
  read is unknown; a by-name nil never proves an absence.
- **M5** For each raid member: `UnitGroupRolesAssigned`, `UnitPowerType`, `UnitPowerMax` (plain
  or secret) on `raidN`, and the alpha curve into `UnitPowerPercent` on those tokens, out of
  combat and in combat (#204). Known: roles plain but a priest reads `DAMAGER` (one spec per
  class, GlassRaidFrames 70009), so healers can't be told by role; current power secret for every
  unit, the max plain only for your own (GlassUnitFrames); the curve works with a secret max on
  your own units (the porting guide, 70009). The gap is `raidN`, and how a healer is told apart.
  The probe runs the guide's whole path (the colour curve, `GetRGBA`'s alpha into `SetAlpha`) on
  each `raidN`, counted with each member's class and power type, so the night's log (who healed)
  ties the results to the healers; `/fp partout soir healer` reads one the owner targets whole.
- **M8** An addon message on RAID from the second account at a boss, in combat: its result and
  whether it arrives (#199, #212). Known: PARTY and RAID deliver in combat in the open world, 0
  is success, 3 a throttle, 5 not grouped (NodeRadar, 70790); the Chat restriction goes active at
  a boss (GlassActionBars), so the boss is the gap. RAID echoes to its sender (NodeRadar), so
  each message carries the session's random tag and a receipt is saved as `self` or `peer`.
  Refused on 2026-12-20. **M8b**, 5 s after a kill or a wipe, for the sends between pulls (#196,
  #212, #213): accepted, 19 of 19, on 2026-12-22.
- **M9** A raid member's real death and return in combat: `UNIT_DIED` for a player, then
  `UnitIsDeadOrGhost`, `INCOMING_RESURRECT_CHANGED`, `UnitHasIncomingResurrection` and the return
  (#202, #212). Known: the combat log is forbidden (Stakeout); `UNIT_DIED` carries a GUID for
  nearby NPC deaths, in combat too (Stakeout, ForeverCombatAssistant); `UnitIsDeadOrGhost` plain
  in combat for a party member (GlassRaidFrames); a party member's `UNIT_SPELLCAST_SUCCEEDED`
  spell id is secret (Magely, 70959), so a battle rez can't be seen from its cast.
- **M10** `ENCOUNTER_START` and `ENCOUNTER_END` at Forever's raid bosses: a kill's and a wipe's
  (#211, #212, #213). Known in a dungeon: both plain, DungeonEncounter ids, the end while still
  in combat, no `BOSS_KILL`, and a summoned boss's end missing (GlassPearls, 71346). The gap is
  raids, and a wipe. Measured on 2026-12-20, but for `ENCOUNTER_END`'s `encounterUnitStatus`, the
  boss units' NPC ids and health left (M10b, #256): an empty table at all 19 ends of 2026-12-22.
- **M11** The actual Judgement of Wisdom on `boss1` or `target` in combat: identified while
  present, or not (#203). Known: an aura index read throws in combat (Priestly); Blizzard's own
  aura container shows a player's debuffs on an enemy (GlassActionBars), addon code doesn't read
  them. A throwing read or an unusable identity ends it.
- **M12** The loot window after a raid boss: `LOOT_READY`, `LOOT_OPENED`, `GetLootSlotLink` and
  `GetLootSourceInfo`, on two clients, under the guild's loot mode (#213). Known in a dungeon:
  rows readable at `LOOT_READY`, `GetLootSourceInfo` plain creature GUIDs, a second
  `LOOT_READY` after `LOOT_OPENED`, nothing secret (GlassPearls). The gap is a raid's loot mode
  and the link read.

**`outils`: in town, the two characters in one raid group (#206).** No raid night: a raid
group of two, this client leader first, a hostile mob to hold them in combat (Forever has no training dummy) and any NPC to mark. Each button below
is built exactly as section 8.2 binds it.
- **M13** (measured: run #844, 71542, docs/FOREVER-PROBE.md) The bar's secure buttons (`SecureActionButtonTemplate`, Blizzard's
  `SECURE_ACTIONS.raidtarget`):
  - a mark button (`*type1` `raidtarget`, `action` `set`, `shift-action1` `clear`): left click on
    an unmarked target, on one already wearing that mark, on one wearing another mark;
    Shift-left on a target wearing another mark. `set` compares `GetRaidTargetIndex(unit)`, which
    reads secret on a marked unit (Stakeout): does the compare work in secure code, or raise?
    Out of combat and in combat (a hostile mob let hit you). `clear` and `clear-all` compare nothing;
  - « Effacer » (`type1`/`action1` `clear`, `type2`/`action2` `clear-all`);
  - « Suivante » (`type1` `raidtarget`, `action1` `set`, `useOnKeyDown` false, both edges
    registered): one mark per click, on the release; `PostClick`'s calls per click and their
    `down`; `SetAttribute("marker", n)` from `PostClick` out of combat; a right click places
    nothing (no `type2`) and its ordinary handler resets the order, on an unmarked target too;
  - `SetAlpha` on the bar in combat (the porting guide measured it on 70959: checked on these
    buttons);
  - the visibility driver `[@raid1,exists] show; hide` (the porting guide: `[group:raid]` reads
    false in combat): the bar **stays shown when combat starts**, hides when this character is
    removed from the raid in combat, shows again when invited back;
  - permission, the other character leader: this character a plain member, promoted to
    assistant, demoted, then « tout le monde est assistant » on and off. At each step: a mark,
    `clear-all`, `DoReadyCheck`, `DoCountdown(10)`, each refused or not and the client's message,
    `ADDON_ACTION_BLOCKED`/`FORBIDDEN`; `UnitIsGroupLeader("player")`,
    `UnitIsGroupAssistant("player")` and `IsEveryoneAssistant()` (plain or secret: does the third
    change the second?); which of `GROUP_ROSTER_UPDATE`, `PARTY_LEADER_CHANGED` and
    `PARTY_LEADER_CHANGED`'s neighbours fire; a demotion in combat: the buttons harmless;
  - the countdown: one left to finish on its own (which events fire, and when), and one started
    by the other client, cancelled from this one as assistant; `START_PLAYER_COUNTDOWN`'s
    `timeRemaining` plain or secret.

Results with the build go in `docs/FOREVER-PROBE.md`, addon-agnostic ones in the porting guide.

## 6. The PRs

- **PR A**: this plan and the probe's `Raid.lua` (no addon code).
- **PR B**: the plugin, its gate and Options page, and the repair warning (#195), after M0 and M1.
- **PR C**: the repair bot (#196), announced by the engineer's client (M6c closed the other way),
  with `Comm.Send`'s group channels (section 3.5), which it is the first to need.
- **PR D**: the raid tools bar's plan (section 8) and the probe's `outils` (M13) and `raidsoir`
  (M2 to M12) procedures; no addon code.
- **PR E**: the raid tools bar (#206), after M13.
- Then one PR per step of the roadmap, each planned in its own issue once its measurements are in.

## 7. Decided in the review (Codex, round 1)

1. The gate's triggers: `PLAYER_ENTERING_WORLD`, the switches and the combat wait. No polling, no
   zone events, no roster gate; no second read (M0 found the first right).
2. One `PLUGIN_API` for both plugins, each with its own `ns.ok`.
3. The order holds; #205's responses may ship on M2 alone.

## 8. Step 3: the raid tools bar (#206)

A small movable bar, « Outils de raid », for a raid's leader and assistants: marks for a trash
pack, a ready check and a pull countdown, all the game's own, so raiders without Parse Partout
see them. A feature of the plugin, **off by default** (the issue: opt-in), in raids, and in
dungeons or the world when the player ticks them (#229).

### 8.1 What it shows

Two sections, each with its own switch so a player who has these in another addon hides them
(the issue), and since #234 a third, the pings, off by default (see after the list):
1. **Marks**: the eight marks, skull first (a left click puts that mark on the target, a
   second takes it off; since #242, a right click places its ground marker); **« Effacer »** (a
   left click clears the target's mark, Shift-left every mark, a right click every ground
   marker); **« Suivante »**, the next mark of the order: the
   player targets a mob and clicks, then the next, and so on, its icon showing the mark it will
   place. A right click on it starts the order again; the end of combat does too (the pack is
   dead).
2. **Ready check and pull**: **« Appel »** (`C_PartyInfo.DoReadyCheck()`; its results are
   #205's) and **« Pull 10 »** (`C_PartyInfo.DoCountdown(n)`, the seconds from the setting: 5, 10
   or 15). While a countdown runs, whoever started it, the same button reads « Annuler » and
   cancels it (`DoCountdown(0)`). Nothing is written to chat or announced: the game's own
   countdown is what raiders see (the issue: never echo another addon's).

The order is fixed for now: skull, cross, moon, square (8, 7, 5, 6, the issue's); past its last
mark it stays on the last. An order of the player's own is a follow-up if the guild asks. World
markers are not in this step (the issue: a follow-up). No auto-marking, ever: every mark is one
click of the player's on their own target.

**Its look (#231, the owner, 2026-12-18): 123's compact bar** (the owner's warlock addon, MIT).
- A LibGlass pill (`PP.Glass`, Pearl), tinted with the brand gold `#e8b03a` at 123's share of
  60%. Without LibGlass it falls back to a plain dark plate.
- Every button is a 32 px icon in a dark well, framed by 123's metal frame (`Bar_Frame_64`) and
  its gold rim light (`Bar_RimLight_64`), which glows on hover.
- The buttons sit a frame level above the glass's top frame, which draws over the host's children.
- A divider (`Bar_Divider_8x64`) stands between the sections: the marks, « Effacer » and
  « Suivante », « Appel » and « Pull ».
- « Appel » is the ready-check icon. « Pull » is a stopwatch (`INV_Misc_PocketWatch_01`) with
  its seconds written on it.
  - While a countdown runs it shows the seconds left, an `OnUpdate` only then, and its rim turns
    hot and pulses. Its tooltip says « Annuler ».
  - Without the right to use them, both icons go grey (`SetDesaturated`).
- The emblem stays the handle. Names are in the tooltips only (123's labels are off by default
  too).

**The game's keys (#238, the owner, 2026-12-19):** each button the game has a binding for shows
its key in its top right, the way action bars do (`ActionBarActionButtonMixin:UpdateHotkeys`:
`GetBindingKey`, then `GetBindingText(key, 1)`, `NumberFontNormalSmallGray`).
- **Which buttons:** the marks, « Effacer » (`RAIDTARGETNONE`) and the pings (`PING<KIT>`).
  `Tools.Binding` maps them. A mark shows its own Parse Partout key when the player set one
  (#241), else the game's (`RAIDTARGET<n>`).
- **When:** at each layout and at `UPDATE_BINDINGS`. These are font strings, so it works in
  combat too.
- **Switch:** `raidToolsKeybinds`, on by default.
- **Parse Partout's own keys (#239, GlassPearls' pattern):** the game has no binding for
  « Suivante », « Appel » or « Pull », so the root `Bindings.xml` declares three under
  « Parse Partout »: `PARSEPARTOUT_RAID_NEXT`, `_READY`, `_PULL`.
  - It is the main addon's, since the plugin is load-on-demand. It isn't in the TOC: the client
    reads it by name. The deploy copies it, and CI's package check expects it.
  - `RaidGate.BindingNames` sets their names from `Locale.lua`, at login and on a language
    change.
  - Each body calls `PP.RaidKey(which)`. That runs the plugin's `Live.Key` once the plugin is
    loaded, and otherwise prints that the bar isn't active here.
  - **« Appel » and « Pull »:** the key runs the button's click, the same checks included,
    since `DoReadyCheck` and `DoCountdown` aren't protected. A refused key prints why.
  - **« Suivante »** marks through secure code, so the player's key(s) for it become an
    override binding (`SetOverrideBindingClick`). It clicks a hidden button of its own,
    `ParsePartoutRaidToolsNextKey`: since #241, a `/tm [@mouseover,exists][] <n>` macro, the
    unit under the mouse, else the target. Its mark follows the order (`setCursor`), and a
    press with either advances it, as a click does. The bindings are set while the bar is
    active with its marks and cleared otherwise, out of combat only. A change in a fight
    waits for its end, and the binding's own body then says so. As with a click, the order
    advances only out of combat (8.2).
  - **Each mark's own key (#241, M15):** eight more bindings, `PARSEPARTOUT_RAID_MARK<n>`,
    named from the client's mark names (`RAID_TARGET_<n>`). Each clicks its hidden button,
    `ParsePartoutRaidToolsMarkKey<n>`, `/tm [@mouseover,exists][] <n>`, by the same
    override. Measured on Forever (M15, M15b): the mark goes on the unit under the mouse, in
    combat too, else on the target; a second press sets it again, never toggles (`/tm`
    calls `SetRaidTarget`). Taking a mark off stays « Effacer »'s, or Maj-clic on a mark.
    The game's own mark keys (`RAIDTARGET<n>`) mark only the target.
- **Ground markers (#242, M15, reworked on a review's proposal):** a mark's right click runs
  Blizzard's secure `worldmarker` action, `toggle`, with that mark's ground marker. Not down, it
  calls `PlaceRaidMarker(n)` with no position: the client's own placement, its targeting circle,
  the next click on the ground placing it, Esc cancelling. Down, `ClearRaidMarker(n)` takes it
  up. No layer of ours, no modifier, in combat too (a secure action). Two Forever addons ship
  it (Call the Shots, QuickMark); M15c measures it here.
  - **Which marker:** the client's `WORLD_MARKER<n>` strings carry the symbol each one shows
    (`WORLD_MARKER1` is `UI-RaidTargetingIcon_6`, the square), so `Tools.GROUND` maps each
    mark to its own. There are eight; a ninth places nothing (M15).
  - **Which are down:** a gold line under the mark whose ground marker is down, from
    `IsRaidMarkerActive` (plain, M15; a secret reads as not down), redrawn at each
    `RAID_TARGET_UPDATE`, which fires for ground markers too (M15). The tooltip says « place »
    or « take up » accordingly.
  - **« Effacer »:** its right click is `worldmarker` `clear` with no number, every ground
    marker; Shift-left clears every mark (its right click did before).
  - **Switch:** `raidToolsGround`, on by default, under the marks: off, no right click on a
    mark, no gold line, and « Effacer »'s right click clears every mark as before.
  - **Shift + a mark's key** (#241's keys): its ground marker under the mouse, no circle,
    `/wm [mod:shift,@cursor] <n>` then `/tm [nomod:shift,@mouseover,exists][nomod:shift] <m>`.
    M15c measured that Shift + the key reaches the key's override (when the player bound
    nothing to Shift + that key: the client's own rule). With the ground markers off, the key's
    macro is the mark alone. A key the player bound with Shift in it (Shift-F8) clicks the
    key's button as `plain` (`Live.PLAIN`, `*macrotext-plain`), the mark alone: Shift is
    already theirs, never a ground marker (Codex on #244).
  - **Off in a fight:** the mark keys stay set until its end, as Suivante's; the pending
    messages name both, and their Shift's ground marker (Codex on #244).
  - **Measured (M15c, run #888):** the toggles, the client's placement and Esc, in combat
    too, on the bar's own skull.
  - **The bar turned off in a fight** (Codex on #232): the cover stops the mouse at once, but
    Suivante's key keeps marking until the fight ends. An override binding can't be cleared
    in combat, and secure code can't read the cover there (an unprotected frame:
    `RestrictedFrames.lua`'s `GetHandleFrame` refuses it in combat). An armed ping layer stays
    up the same way, until its click or a right click. Both go at the fight's end.
    Until then the off is shown as pending, never as done (Codex's follow-up on #232):
    - **A chat line, once:** what still answers, when the player turned off the bar's switch
      or the module's, Raid et donjons (Codex on #232; not on leaving the instance).
    - **The cover's tooltip:** the same.
    - **The Options pages:** a line under the bar's switch and under the module's
      (`Gate.ToolsPending()`, from the plugin's `Live.PendingOff()`: off, and the bar shown,
      the key set or a layer open), whatever turned it off. It goes by itself when the fight
      ends.
  - **The group gone in a fight:** the bar's driver hides it, and the bar's wrapped `OnHide`
    hides the layer with it, in secure code (Codex on #232).

**Its layout (#233, the owner, 2026-12-18): Apotheca's four settings**, on the bar's own page.
- **Orientation** (radios): horizontal or vertical.
- **Rows** (1 to 4): columns when the bar is vertical.
- **Icon size** (20 to 60 px, step 2) and **icon padding** (0 to 10): sliders.
- **Defaults:** the bar as #231 built it (horizontal, 1 row, 32 px, 6). A value off its range or
  step is refused by `PP.Settings` and read as its default by the bar (`Tools.Pick`), so a
  hand-edited file can't break the layout.
- **`Tools.Grid`** (pure) places the cells. It follows Apotheca's `GridLayout`:
  - horizontal, the buttons flow left to right in `rows` rows;
  - vertical, top to bottom in `rows` columns.
- **Dividers and handle:** a divider stands inside a line wherever the section changes, turned
  sideways in a column; none at a line's start, the break itself separating. In a grid of two
  lines or more (#245, the owner), a line with dividers is longer, so each line is centred on
  the longest, which sets the bar's length; the lines keep the same count of buttons, and the
  three textures suffice (there are only three section changes). The handle sits on the left of a horizontal bar and on top of a
  vertical one, 28 px beside 32 px icons. The frame and rim scale with the icon.
- **Never off the screen** (Codex on #232): when the bar's length (the grid, the handle and the
  padding) would pass the screen's (UIParent's height, or width), `Tools.Fit` adds lines until
  it fits. The settings stay the player's: a bigger screen or UI scale lays it out again
  (`UI_SCALE_CHANGED`, `DISPLAY_SIZE_CHANGED`). The Options page reads the same validated
  values as the bar (`PP.Settings.RaidToolsValue`).
- **Like every layout change, out of combat:** a setting changed in a fight waits for its end
  (`reconcile`). A slider refreshed by the page never writes the setting.

**The pings (#234, the owner, 2026-12-18):** the game's ping wheel as a section of the bar,
between the marks' order and Appel, its switch `raidToolsPings` **off by default**:
« Attaquer », « Aider », « Avertissement », « J'arrive », each with the wheel's own icon
(`Ping_Wheel_Icon_<kit>`, in 71139's UiTextureAtlasMember) and the client's name for it
(`PING_TYPE_*`, ours as a fallback).
- **No code path:** `C_Ping.SendMacroPing` has `HasRestrictions` and `/ping` is a secure slash
  command (`SlashCommandsOverrides.lua`). Each button is a secure action button running the
  macro `/ping [@target,exists] <n>`, with the client's locale-independent numbers (1 Attack,
  2 Warning, 3 On My Way, 4 Assist), so it works in combat like the marks. The unit matters:
  a `/ping` without one pings what the cursor is on (`PingManager:SendMacroPing`), our own bar
  (Codex on #232).
- **The spot by default, the target with a modifier (#240, the owner, 2026-12-19):** pinging
  your own target is of little use, so a plain click shows the click layer, even with a target.
  A click with the modifier (`raidToolsPingModifier`: `SHIFT` by default, `CTRL` or `ALT`) runs
  the macro, on the target. `raidToolsPingInvert` swaps the two.
  - The button's wrapped `OnClick` decides. It is a restricted snippet, so it also runs in
    combat, and it reads the modifier (`IsShiftKeyDown` and the others) and `UnitExists("target")`.
  - Its attributes `pingmod` and `pinginvert` are set at the layout, out of combat. A change
    in a fight comes at its end.
  - **The unit under the mouse can't be pinged by a click.** At the click the mouse is on the
    button, and through the layer the world's mouseover is empty (M14). The game's own ping
    keys reach it, and #238 shows them on the buttons.
- **The target click without a target (#236, measured: FOREVER-PROBE.md M14):** the setting
  `raidToolsPingNoTarget`, « Sur la cible, quand il n'y en a pas : », offers three choices.
  - **`CLICK`, the default:** the snippet shows the click layer, as for the spot.
  - **The click layer:** a full-screen secure button at `FULLSCREEN_DIALOG` with `useOnKeyDown`
    false. Its left release runs `/ping [@cursor] <n>` at the ground under the mouse, then
    hides it. A right click cancels.
  - **What the layer can't do:** a unit under it can't be pinged, since the world's mouseover is
    empty there (M14). A unit is pinged by targeting it.
  - **`SELF`:** `[@target,exists][@player]`.
  - **`NONE`:** `[@target,exists]` alone.
  - The tooltips say which one applies. A layer left open goes away with the pings' section.
- **Who:** anyone in the group, unless its leader restricted them (« Restreindre les signaux »
  in the raid manager, `C_PartyInfo.GetRestrictPings`, `Enum.RestrictPingsTo`: 0 None, 1 Lead,
  2 Assist, 3 TankHealer; read in a party as in a raid). The client enforces it, with its own
  error; the bar only says so (`Tools.PingPermission`): a ping the player surely can't send has
  its icon greyed and its tooltip names the restriction (`RAID_TOOLS_PING_DENIED`). Lead: the
  leader alone; Assist: the leader and assistants; TankHealer: the role assigned
  (`UnitGroupRolesAssigned`, a secret role not counted), the leader and assistants too
  (assumed, 8.6). A secret restriction reads as unknown and stays bright; no reading at all,
  everyone's. Redrawn at `GROUP_ROSTER_UPDATE` and `PARTY_LEADER_CHANGED` (the events
  Blizzard's own dropdown refreshes on) and `PLAYER_ROLES_ASSIGNED`. The bar is lit when the
  player may use one section it shows: with the pings open to a plain raider, it's lit (the
  marks' tooltips still say why they can't); restricted, with nothing else theirs, dimmed.
- **Later (the owner):** a preview of the bar to order its buttons and show or hide each one,
  from AltStable's and Glass House's notes.

### 8.2 How it marks

Blizzard's own secure action (`SecureTemplates.lua`, `SECURE_ACTIONS.raidtarget`) calls the
protected `SetRaidTarget`; no macro text. Each attribute names its mouse button (a bare `type`
would act on every button):

| Button | Attributes |
|---|---|
| A mark | `*type1` `raidtarget`, `*action1` `toggle`, `*marker1` its index; `*type2` `worldmarker`, `*action2` `toggle`, `*marker2` its ground marker (#242) |
| « Effacer » | `type1` `raidtarget`, `action1` `clear`; `shift-type1` `raidtarget`, `shift-action1` `clear-all`; `type2` `worldmarker`, `action2` `clear` with no marker (every ground marker; `raidtarget` `clear-all` with the ground markers off) |
| « Suivante » | `*type1` `raidtarget`, `*action1` `set` (a modified left click marks too, so no advance goes without its mark), `marker` the order's current mark; no `type2` |

- A mark's left click toggles (#242's rework, as Forever's marking addons do): a second click
  on a target wearing that mark takes it off. Blizzard's `toggle` compares the secret
  `GetRaidTargetIndex` in secure code, as `set` does, which M13 measured working, in and out of
  combat (run #844); M15c checks `toggle` itself. « Suivante » keeps `set`: its click must never
  take a mark off.
- **« Suivante »** registers both mouse edges with `useOnKeyDown` false, so its action runs on
  the release (for a real mouse click Blizzard's code acts on the release anyway). Its
  `PostClick` (our code) advances the order **once per left-button release**, out of combat,
  while the feature is on, with permission and a target; it then sets the next `marker` and the
  icon together. In combat an attribute can't change, so the button keeps its mark until the
  end of combat (its tooltip says so). A right click has no secure action: its handler resets
  the order, out of combat only. Advancing counts eligible clicks: a mark can't be confirmed by
  reading it back (secret).
- No restricted snippet (`SecureHandlerWrapScript`): an in-combat advance is a follow-up, only
  if asked.

### 8.3 Who may use it, and when it shows

- **Where it shows** (#229, the owner, 2026-12-18): the content is the player's, three checks
  under the switch, « Afficher dans : Raids, Donjons, Monde extérieur ». Raids on by default (the
  bar as #206 built it), the other two off. Each is an instance type of `IsInInstance()`: `raid`,
  `party`, `none`. The bar's row in `Gate.FEATURES` names the setting of each type, so a change
  loads the plugin there or turns the bar on or off where the player is (`Gate.Toggled`).
  Battlegrounds and arenas aren't offered.
- **Shown in a group, raid or party**, through a state driver, **`[@raid1,exists] show;
  [@party1,exists] show; hide`**: the client runs it securely, in combat too. `[group:raid]`
  can't be used: it reads false in combat, in a state driver as well (the porting guide, 70450),
  so the bar would vanish at each pull. A party shows it too since #229: a dungeon is a party's
  content. Alone, it stays hidden.
- **Permission**: in a raid, marks, the ready check and the countdown are the leader's and the
  assistants' (or everyone's with « tout le monde est assistant »). Read from
  `UnitIsGroupLeader("player")` and `UnitIsGroupAssistant("player")`, secret-checked: M13 found
  the second already true under « tout le monde est assistant », so `IsEveryoneAssistant()` isn't
  read. Read again on `GROUP_ROSTER_UPDATE` (M13: it fires at every promotion, demotion and that
  toggle, in combat too) and `PARTY_LEADER_CHANGED`, and at Enable. Without permission the bar
  is dimmed (`SetAlpha`, allowed in combat), its tooltips say why, and « Appel » and « Pull »
  (ordinary buttons) are disabled: the client refuses a plain member's clicks **silently** (M13:
  no message, no blocked action; only `DoCountdown` returns false), so the bar has to say it. An
  unreadable permission does the same until a readable one returns. **Never dimmed for combat**:
  the marks work in a fight, and the owner read M13's dimmed bar as switched off.
- **In a party** (#229): the ready check and the countdown are the leader's alone (a party has
  no assistants), and **anyone marks**, as the game's own raid manager has it
  (`Blizzard_CompactRaidFrameManager.lua`, its buttons' `IsShown`). So the marks follow
  `Tools.MarkPermission`: in a raid the permission above, out of one « yes », an unreadable
  `IsInRaid()` « unknown ». « Suivante » advances and the marks' tooltips don't warn for a party
  member; the bar is lit when its marks show, and only « Appel » and « Pull » are greyed.
  Unmeasured on Forever: 8.6 checks it.
- **Moving it**: dragged by its handle, out of combat only (a secure frame can't move in
  combat), its place saved (`raidToolsPos`), with a « Verrouiller » setting.

### 8.4 In the plugin

- A row in `Gate.FEATURES`: `{ key = "tools", setting = "raidTools", where = { raid =
  "raidToolsRaid", party = "raidToolsDungeon", none = "raidToolsWorld" } }` (#229), `raidTools`
  **off** by default. Turning it on loads the plugin in the content ticked, like any feature.
- **One reconcile for the protected side** (built): the bar's building, layout, place, «
  Suivante »'s mark and its driver are changed by one function that makes them match the
  feature's state **as it is when it runs**. Out of combat it runs at once; in combat it waits
  for `PLAYER_REGEN_ENABLED`. So an off then on in one fight, a raid left in a fight, or raid A to
  raid B leave the right bar at the end of combat with no activation number to compare.
- `Enable`: its events registered, then the reconcile: the bar built once (the plugin loads out
  of combat), laid out, its driver registered.
- **`Disable` is immediate for everything but the protected frame** (the kill switch, section
  3.3): the events unregistered, « Appel » and « Pull » disabled, the order's advance and reset
  stopped, the countdown's label timer dropped. Out of combat the driver is unregistered and
  the bar hidden at once; in combat that waits for the reconcile, and the bar's mark buttons,
  which can't be hidden or stop taking clicks, are dimmed and **covered** meanwhile: a frame of
  ours, never protected (so shown in combat), placed over the bar in the HIGH strata, takes the
  mouse, so no mark or clear goes out while the feature is off (Codex on #228). It follows the
  bar's own `OnShow` and `OnHide`, since the driver may still show or hide it in that fight (a
  removal from the raid, an invite back): never over nothing, never missing. It goes at the end
  of combat, or when the bar is turned on again in the same fight.
- **A drag and combat**: `StopMovingOrSizing` is refused on a frame parenting secure buttons in
  the lockdown, so a fight starting mid-drag stops the drag at `PLAYER_REGEN_DISABLED`, whose
  handlers run before the lockdown (unmeasured here: checklist item 7); a drag still running in
  the lockdown is stopped, and its place saved, by the reconcile at the end of combat.
- **Settings while it runs**: `Raid.Refresh()` calls nothing for a feature that stays on in the
  same context, so the feature has its own `Apply()`, called by its setters and on a language
  change (`PP.Raid.Apply(key)` when the plugin is loaded): the sections' layout, the pull's
  seconds, the lock, the texts. The texts change at once; the layout goes through the
  reconcile (at the end of combat in a fight); the order's cursor resets with it.
  `PP.RaidGate.Apply(key)` calls it when the plugin is loaded, and does nothing otherwise.
- **The countdown button**: « Annuler » from `START_PLAYER_COUNTDOWN` to
  `CANCEL_PLAYER_COUNTDOWN`, or until its `timeRemaining` runs out: M13 found a natural end fires
  nothing, and `timeRemaining` plain (a new start replaces the previous expiry). Both events are
  `SecretInChatMessagingLockdown` in the client's documentation: a secret `timeRemaining`
  means « Annuler » until a cancel or a fixed 15 s. A click on « Annuler » cancels any
  countdown, another player's too (M13). A countdown already running when the bar turns on
  (its start came before our events) is read from Blizzard's own `TimerTracker.timerList`
  (`Timer.lua`: a player countdown's `type`, `isFree`, `endTime`), read only, each field
  checked (Codex on #228; checklist item 4).
- Settings: `raidTools` (off), `raidToolsMarks`, `raidToolsPull` (on), `raidToolsPullSeconds`
  (10), `raidToolsLock` (off), all on the « Raid et donjons » page under the feature's switch.
- Files: `Plugins/Raid/Tools.lua` (pure: the order, its advance and reset, permission from the
  reads, the layout from the switches, the countdown button's state) and
  `Plugins/Raid/ToolsLive.lua` (the frames, the attributes, the events).

### 8.5 Tests

The pure core (the order: advance once per eligible release, reset on a right click, at the end
of combat and on a settings change; permission with secrets and unreadable reads; the layout;
the countdown's state with a natural end and a secret `timeRemaining`), and the live file through
the stub's secure buttons: each button's attributes as the table says, the driver's condition,
nothing protected changed in combat until its end, Disable immediate for the ordinary buttons
and deferred for the frame (off then end of combat, off then on before it, leaving the instance
in a fight), `Apply` on a setting and a language change, inert when off.

### 8.6 In game (its PR)

By default the bar loads only in a raid instance, so the two characters, in a raid group, walk
into any raid's entrance (no boss needed), then a real raid. Options > Raid et donjons > « Barre
d'outils de raid » first (off by default).
1. The bar below the middle of the screen, lit as leader; each button's tooltip.
2. The marks on mobs: a mark, the same again (kept), another (replaced), Shift-click, «
   Effacer »'s left and right clicks.
3. « Suivante » through skull, cross, moon, square, then held on the square; its right click;
   in a fight it keeps its mark, and after the fight it is back on the skull.
4. « Appel » (the other client gets the popup) and « Pull 10 », which turns « Annuler »; a
   click cancels it on both; left to run out, « Pull 10 » comes back by itself. Bar off, the
   other client starts a countdown, bar on before it ends: « Annuler » at once.
5. **Still open from M13:** as a plain member out of combat (demoted, not after a handover,
   which leaves the old leader assistant), the bar dimmed, « Appel » and « Pull » greyed, their
   tooltips saying why. As assistant **in combat**, « Appel » and « Pull » (unmeasured).
6. Removed from the raid (in combat too) it hides; **invited back and converted to a raid, it
   shows again** (M13 read it too early, still a party).
7. Dragged by the emblem, it stays there after a `/reload`; « Verrouiller la barre » stops the
   drag. A pull in the middle of a drag: the bar stops there, never following the cursor
   through the fight. The marks or the pull section off: the bar narrower; both off: gone.
8. Turned off in a fight: Appel and Pull greyed, the bar dimmed, and no button answers (a
   right click on « Effacer » clears nothing); gone at the end of the fight.
9. **Where it shows (#229):** « Donjons » ticked, in a dungeon: the bar shows in a party and in a
   raid group; unticked there, it goes. « Monde extérieur » the same outside instances, « Raids »
   off in a raid. As a **party member**: the bar lit, a mark placed (the game allows it: the
   party sees it), « Suivante » advancing, « Appel » and « Pull » greyed with their reason. As the
   party's leader: « Appel » and « Pull » work.
10. **The look (#231):** the gold glass and the icons' frames at the owner's UI scale. A hover
    lights a rim. The stopwatch counts the seconds down and pulses during a countdown, and goes
    back to its seconds after. Appel and Pull go grey for a plain member. The bar's width, and
    the dividers with a section turned off.
11. **The layout (#233):** the bar's own page.
    - Vertical: the handle on top, the dividers lying sideways.
    - Two rows, then three columns: a divider inside a row where the section changes, each row
      centred (#245).
    - The size at 20 and at 60, the padding at 0.
    - The sliders' ends and values, greyed with the bar off.
    - A change in a fight comes at its end.
    - The saved place still holds after a resize.
12. **The pings (#234, #236, #240):** a plain click pings the spot clicked next, even with a
    target. Maj-clic pings the target, then each choice without one, as a plain raider too.
    Ctrl and Alt as the modifier, and the swap.
    - **The layer:** its text, a click on the ground, a right click, and in combat.
    - **« Se place sur vous »** and **« Rien »**.
    - The client's cooldown. Seen by a party member and by a raider.
    - **The restriction:** the leader sets « Restreindre les signaux » to Meneur: the plain
      raider's pings grey at once (does `GROUP_ROSTER_UPDATE` fire?), their tooltip says why,
      and a click shows the client's error. Assistant, then Tanks/Healers with the raider a
      healer, then a damage dealer: does a TankHealer restriction let the leader and the
      assistants ping? Back to None: bright again.
13. **The keys (#238, #239):**
    - A mark and a ping bound in Key Bindings show their key's short form. The key changes
      live, and the labels hide with the switch.
    - « Parse Partout » in Key Bindings, its three keys named in the addon's language.
    - Suivante's key: one mark per press. Out of combat the order advances; in a fight each
      press places the same mark, as a click does (8.2). A rebind in a fight takes effect at
      its end.
    - Appel's and Pull's keys as leader. As a plain member they only print the refusal.
14. **The ground markers (#242):** right-click the skull: the game's targeting circle, then a
    click on the ground places the skull's marker, seen by the other client, and a gold line
    under the skull. Right-click again takes it up; Esc cancels a placement. Each symbol its
    own. Left-click twice on a target: on, then off. « Effacer »: right, every ground marker;
    Shift-left, every mark. In combat too. The switch off: no right click on a mark.
15. **The marks' keys (#241):** bind the skull's key in Key Bindings (« Parse Partout »): its
    label replaces the game's on the skull. A press over an NPC marks it, else your target, in
    combat too. Suivante's key the same, advancing out of combat.

## 9. Step 4a: the missing buffs in raid chat (#205)

**Built** (its PR, 2026-12-19): `Tools/raid_buffs.py` and `Plugins/Raid/BuffsData.lua`,
`Report.lua`, `ReportLive.lua`, `API.GroupChat` and `API.ChatLockdown` (Compat), « Buffs » on
the bar; tests `tests/test_raid_report.lua` and `Tools/tests/test_raid_buffs.py`. It works
in a raid (the owner, 2026-12-20); a member in another zone, and the automatic post from a native
ready check there, are still unseen (M16b).

The owner's scope (2026-12-19, on #205): when the leader or an assistant starts a ready check,
their client posts who is missing a class buff or Well Fed to the group, in RaidBuffStatus's
format (behaviour only, All Rights Reserved), and a button on the bar posts the same list on
demand. Measured: M16 (FOREVER-PROBE.md). #205's private panel and #197/#198 (flasks, elixirs,
the buffs a player can cast) come later and reuse this section's rules.

### 9.1 What it reports

- **The members:** in a raid, each `raidN` (the player is one of them); in a party, `player`
  and each `partyN`. Those tokens hold no pets. A member counts when it exists, is connected,
  isn't dead or a ghost, and its class token reads plainly. A member whose auras can't be read
  (a raise, a secret aura or spell id, the walk failing partway: its partial result dropped) is
  **unknown**, never missing, and isn't named. **A member not visible (`UnitIsVisible` false)
  whose walk finds no aura at all is unknown too**: M16 read a far, invisible member's auras
  plainly, but not yet an empty read across a zone (M16b). Range is never read
  (`UnitInRange` is secret, M16).
- **The secrecy is checked first:** the aura, then its spell id, before any comparison.
- **The buffs** (first version), each counted only when a connected member of the class that
  casts it is in the group, and only on members it applies to:

  | Buff (label) | Cast by | Applies to | Ids (generated) |
  |---|---|---|---|
  | Robustesse / Fortitude | Priest | everyone | Power Word: Fortitude, Prayer of Fortitude |
  | Marque du fauve / Mark of the Wild | Druid | everyone | Mark of the Wild, Gift of the Wild |
  | Intelligence / Intellect | Mage | mana classes (`UnitPowerType` isn't read: by class token, MAGE PRIEST WARLOCK DRUID PALADIN SHAMAN HUNTER) | Arcane Intellect, Arcane Brilliance |
  | Bénédiction / Blessing | Paladin | everyone: **any one** of the listed upkeep blessings counts (Freedom, Protection, Sacrifice don't) | Blessing of Might, Wisdom, Kings; Greater Blessing of Might, Wisdom, Kings (71542 has no Salvation or Sanctuary; its one Blessing of Light, 26650, is a dummy aura no player has, so it's left out) |
  | Bien nourri / Well Fed | (none) | everyone | the **combat** food buffs only, Well Fed or not (below) |

  Left out: Divine Spirit (a talent), Shadow Protection (situational), Battle Shout (two
  minutes, recast in the fight). A provider counts when **connected, dead or alive** (a dead
  priest is rezzed and buffs); a dead **recipient** isn't counted. A druid or priest in a form
  is still a provider and a recipient. Which blessing each class should get is a paladin's assignment,
  not a rule: the first version only names someone with none.
- **The ids are generated**, `Plugins/Raid/BuffsData.lua`, by `Tools/raid_buffs.py [--check]`
  from the SpellName table at the pinned build, by **exact** English names (19707, between two
  Well Fed ids, is « Hate to 50% ») (every rank and
  Forever's own ids come with them). A name match that isn't the buff can only make a member
  look buffed, never missing. A listed name with no id fails the generator (a rename to look at).
  Never edited by hand.
- **Food is a combat food (the owner, 2026-12-19).** 71542 has 30 « Well Fed » spells, and some
  are no use in a raid: 1249521, the one M16 measured, gives Fishing +8 and 5% more experience.
  And some food buffs have another name (Codex on #248): Dirge's Kickin' Chimaerok Chops (item
  21023) eats spell 25660, which triggers 25661, « Increased Stamina », +25 Stamina. So the
  generator gathers the candidates from three sources, then filters them:
  - every exact « Well Fed » spell;
  - every spell a food's spell triggers (through ItemXItemEffect and ItemEffect, then
    SpellEffect's `EffectTriggerSpell`, followed three levels deep). A **food** is an item of
    the Food & Drink subclass (class 0, subclass 5) **or any item whose spell eats or drinks**
    (an aura 84 or 85), whatever its subclass: Windblossom Berries (item 11950) is class 0,
    subclass 8, and its spell 26030 eats, then triggers 18191, « Increased Stamina », +10 Stamina
    (Codex on #248). At 71542 this finds 25661, 18191, 18125, 18141, Alterac Spring Water's 23697
    and Forever's 470361 (spell damage) and 470367 (healing). An item that eats but isn't
    meant as food can only make someone look fed, never missing;
  - a short list of ids in its configuration, for foods whose buff the server applies with no
    link in the tables: 18192 (Grilled Squid, Agility), 18194 (Nightfin Soup, mana per 5), 22730
    (Runn Tum Tuber Surprise, Intellect). `--check`
    fails when one of them no longer exists or no longer has a combat aura.

  **The filter:** a candidate stays only when one of its SpellEffect auras is a combat stat with
  a value above 0. The combat stats are a stat (29), mana per 5 (24), spell damage (13), healing
  (135), attack power (99), ranged attack power (124) and crit (290). This drops eating and
  drinking themselves (84, 85), alcohol and the « Well Fed » spells with no combat effect: Fishing,
  another skill (1249907), the Westfall-only speed foods (1248688, 1294007), a dummy (1283082),
  1319310 (aura 674) and a stat worth 0 (1302064). At 71542, 23 of the 30 « Well Fed » spells
  stay. `--check` also fails on a « Well Fed » id or a triggered buff whose auras it doesn't
  classify, so a new build's food is looked at, not guessed. Someone on fishing or experience
  food is reported as missing food.

### 9.2 The lines

In the addon's language (`PP.L`: the client's by default; the owner, 2026-12-19, over the guild
communications' first planned), each line 255 bytes at most:
- the header, `PP :: Buffs manquants : 4` / `PP :: Missing buffs: 4` (the number of members
  missing at least one), or, when nobody is, `PP :: Aucun buff manquant.` / `PP :: No buffs
  missing.`, plus `(2 illisibles)` / `(2 unreadable)` when some members couldn't be read;
- then one line per buff with somebody missing it, in the table's order: `Robustesse :
  Garance(2), Odile(5)`, the first word of each name and its subgroup (in a raid; none in a
  party), sorted by subgroup then name. A line that would pass 255 bytes ends with `+N`.
- At most **6 lines** in all (the header and five buffs): one ready check, one short block.

### 9.3 When it's sent

- **Automatic: `READY_CHECK` is the only trigger**, on the client that started it, whether
  the check came from the bar's « Appel », its key, the raid frame or `/readycheck` (a click that
  fails to start a check posts nothing). The event is `SecretInChatMessagingLockdown`: the
  lockdown is read first, the initiator must not be a secret, and `UnitIsUnit("player",
  initiator)` must read a plain true (Blizzard's own test). M16 measured group lines sent from
  the event getting through, out of an instance.
- **By hand:** « Buffs », a button in the bar's `raidToolsPull` section (beside « Appel » and «
  Pull »), shown while the report is active (the bar's layout reconcile), greyed for a plain
  member like « Appel ». Its click goes through the same entry point, no ready check started,
  and is refused at once when the report isn't active (a relayout held by combat included).
  No key of its own in this pass. Two posts for one check can't happen: the event and the
  click are separate triggers, and each posts once.
- **One entry point for both triggers checks, before reading anything:** the feature active,
  out of combat (`Gate.InCombat()`, the lockdown or `UnitAffectingCombat("player")`), leader or
  assistant (the bar's own permission read, a plain true), a home group
  (`IsInGroup(LE_PARTY_CATEGORY_HOME)`: RAID and PARTY reach the home group, so a group that is
  only an instance group gets no report), and `C_Secrets.ShouldAurasBeSecret()` not true. That
  group decides both the roster and the channel. Then one aura walk per member, the lines
  built, and sent at once in one loop: `C_ChatInfo.InChatMessagingLockdown()` read before
  **each** line, the first refusal ending the loop. A refusal says why in the player's chat
  (`PP.L`) once. No queue, timer, retry or cache: nothing is delayed, so nothing goes stale.
- **On RAID in a raid group, PARTY in a party**, the group deciding (3.5). Never GUILD, a
  channel or a whisper. The lines go out at once through `C_ChatInfo.SendChatMessage`, through
  one helper, `API.GroupChat(text, channel)`, which reads the lockdown and pcalls the send.
- **Inside a raid instance** the owner saw the report posted (2026-12-20), without noting whether
  the click or `READY_CHECK` posted it. Between pulls the Chat restriction is off and auras are
  readable (M3, M8). **Still to see there (M16b):** the automatic post, from a check started on
  the raid frame or with `/readycheck` (9.6, step 6), and a buffed member across a zone line, read
  or unknown. A line
  refused there (the lockdown, a raise) goes to `/pp erreurs`. If the event path fails there,
  that is reported back to the owner, not worked around.

### 9.4 In the plugin

- **A feature of the framework**, `report`, in `Gate.FEATURES` with its switch `raidReadyReport`,
  **off by default** (`raidReadyReport = false` in the defaults: `Gate.Runs` reads an absent
  setting as on), under `raidHelpers`; its setter calls `Gate.Toggled()` and `Gate.Apply("tools")`
  (`Raid.Refresh()` leaves a running bar alone in the same context); where it runs: raids, dungeons and the world (a group
  forming in town checks too).
- **`Plugins/Raid/Report.lua`**, pure: `Report.Read(units, read)` (each member: known, the buffs
  it has, unknown), `Report.Missing(members, rules)`, `Report.Lines(missing, L, inRaid)`. Every
  client call injected.
- **`Plugins/Raid/ReportLive.lua`**: `READY_CHECK` while enabled, the checks, the sends; the bar's
  button calls `ReportLive.Post("manual")`. Its Enable and Disable call the bar's
  `ToolsLive.ReportChanged()`, which lays the bar out again (at the fight's end in one), so «
  Buffs » follows the report whatever turned it on or off. The plugin's TOC loads `BuffsData.lua`, `Report.lua`
  and `ReportLive.lua` before the bar's files.
- **Options**, « Raid et donjons »: the switch « Annoncer les buffs manquants à l'appel » and its
  grey line on what is sent and where; the bar's page gets nothing (the button follows the
  switch).

### 9.5 Tests

`tests/test_raid_report.lua`: each rule (a class missing, a provider offline (not counted) or
dead but connected (counted), a dead recipient, a warrior without Intellect, any listed blessing
counts and Freedom doesn't, Well Fed by each id, 25661, 18191 and 18192 counted as food, 1249521 not), the player listed once in a raid (the sole
missing member: header 1), an invisible member with an empty walk unknown and with auras read,
a walk failing partway dropped, unknown members never named, a secret initiator, an instance-only
group, the header's counts, subgroups, the 255-byte cut and `+N`, the 6-line cap, French and
English by the addon's language (the client's on « auto », `commLanguage` with no effect); the sends: only on our own ready check, only leader or assistant,
none in combat, the lockdown before each line (a lockdown set after the first stops the rest),
RAID or PARTY, the switch off is inert; the bar's button and its greying. Mutation-tested.

### 9.6 In game (its PR)

Two characters grouped, then a raid group, in the open world, then in a raid instance (M16b):
1. The switch on; an « Appel » from the bar: the lines on both clients, with a buff missing and
   then given (Fortitude, a **combat** food), and the fishing food (1249521) still reported as
   missing food.
2. A check from the raid frame and from `/readycheck`: the lines too.
3. The other client starts a check as assistant: only it posts.
4. As a plain member: the bar's « Buffs » greyed, nothing posted.
5. In a raid instance: the lines, or `/pp erreurs` saying why not: a line refused (« la
   discussion est bloquée ici »), or a ready check that came while the chat was locked (« Un
   appel a eu lieu pendant que la discussion était bloquée »), recorded without reading who
   started it.
6. In a raid instance, between pulls (M16b, still open): a check from the raid frame, then from
   `/readycheck`, never « Appel » or « Buffs »: the lines post by themselves.

## 10. Step 4b: the player's own consumables at the ready check (#197)

*The panel's look is section 10.9's since the UX pass (2026-12-21): a header, the equipment's
warnings, a short name on each tile, a mark only on what asks for something, one line when
everything is ready.*

**Built (#197), not yet seen in a raid** (10.8). A row of icons above the game's ready check window says what the
player has running and what they forgot. It's private: nothing is sent or said in chat.

The owner's design (2026-12-21): **a list of consumables the player ticks on or off in the
settings, whose defaults are Wowhead's best consumables for their spec**, looked at again from
time to time. The item data and its rules come from **Apotheca** (the owner's consumables addon),
which answers "what do I click"; this row answers "am I ready", for a guildmate who may not have it.

### 10.1 The list: needs

A line of the list is a **need**, not an item: « Agilité : Élixir de la Mangouste », met by that
elixir or by a weaker one of the same kind. One need is one line in the settings and one tile in
the row (the weapon need has a tile per hand). A need is a key and its items, best first: the
guide's own, then the weaker ones of the same stat from Apotheca's data, so a character below 60 is
judged on what they can use.

- **Ticked by default:** flask, food, weapon, the elixirs (spell power and its schools, healing,
  crit, agility, strength, attack power, mana per 5, health, intellect, spirit; the guides count
  Juju with them).
- **Listed, not ticked:** what a guide gives as an extra: Blasted Lands items, drinks, Dragonbreath
  Chili, Gift of Arthas, Elixir of Minor Force, health per 5, armour, and what isn't a buff before the pull: potions, runes, mana gems, Thistle Tea.
  **The Healthstone too** (the owner, 2026-12-22): a warlock makes them one at a time, so missing one
  isn't the player's to fix, and it kept « Tout est prêt » from showing.
  A guide's file can also name a need as an extra for its spec alone (`extras`: spell and fire
  power on the arms and protection warriors' lists).
- **The Healthstone is on every list**, whether the guide names it or not.
- **Only the ticks that differ from the default are saved**, per character and list (`ticks[list][need] =
  true | false` in the character's own settings, 10.6, read with a nil check): a new version's
  list reaches everyone who left a line alone. A click back to the default's value clears the
  entry; nothing else does, so an update whose default comes to match a saved choice keeps it.

How each kind of need is met:

| Need | Met by | In the bags |
|---|---|---|
| Flask | any flask's aura (`ALL_FLASK_SPELLS`, Chromatic Resistance included), Petrification excepted | the need's items |
| Food | any combat food buff (`BuffsData.lua`'s FOOD, section 9.1) | the need's items |
| An elixir, Juju, Blasted Lands item, drink | the aura of any item of the need, by spell id | the need's items |
| Weapon, one tile per hand | any temporary enchant on that hand (a shaman's imbue, a mage's scroll, a spellstone) | the need's items that fit the weapon (stones by its kind, a mage's scroll on a staff) |
| Healthstone, only with a connected warlock in the group; potion, rune, gem, tea | at least one in the bags | the same |

- **Elixirs stack** with each other (the owner, 2026-12-21; the balance guide says so too), so each
  need stands alone. One elixir can meet two needs (Phalanx: health, armour).
- **A need a class buff already covers has no tile** (the owner, 2026-12-21): an elixir's intellect
  doesn't stack with Arcane Intellect, nor its spirit with Divine Spirit.
  - The **intellect** need goes while Arcane Intellect or Arcane Brilliance is **on the player**, the
    **spirit** need while Divine Spirit or Prayer of Spirit is. A mage or priest in the group isn't
    enough: they may never cast it. The row follows the buff as it lands.
  - Only those two needs. An elixir with a second effect stays useful for it: the Owl's crit
    counts for a mage's **crit** need whatever its intellect does.
  - The settings line and the tile's tooltip say it: « inutile avec Intelligence des Arcanes », so nobody drinks one
    a moment before the mage buffs.
- **A hand has a tile** when it holds a weapon a coating goes on: item class 2, not one of
  Apotheca's excluded subclasses. A shield, a held item, a fishing pole or an empty hand has none. A stone must fit
  the weapon (sharp; blunt, a fist weapon included; Elemental for either), by the client's SpellEquippedItems. The off hand has a tile
  only for a rogue, a warrior and an enhancement shaman.
- **An item the character can't use yet** (its required level) never counts, a Healthstone
  included. A need with nothing usable at that level and nothing running has no tile.
- **Left out:** scrolls of stats (they clash with the class buffs of section 9), ammunition,
  explosives, resistance potions, Soulstone (#210) and the combat logging reminder (nothing says
  who the designated logger is; its own issue if it's wanted).

### 10.2 The spec

**Read from the talents**, no role to pick: each class has one trait tree whose three classic trees
are node groups, with the points spent in each. `C_Traits.GetGroupDisplayInfoByTreeID` gives them
in the game's order, with their names and icons **in the client's language** and a `skillLineID`, and
`C_Traits.GetGroupCurrencyInfo` their points (measured, AltStable's docs/forever-api-notes.md; its
Roster plugin reads them this way). The spec is the active group's tree with the most points; a tie
takes the first in the game's order. **The skill line picks the list**, never the order or the
name: `armory_talents.py` already has all 27 ids. A tree missing from the points has none spent.

- Read at the ready check and when the settings page shows: switching specs needs no event.
- **With dual spec, the settings page shows both specs' lists** (the owner, 2026-12-21), the active
  one first and marked; the row uses the active one. Each spec group has its own configuration
  (`GetNumSpecGroups`, `C_SpecializationInfo.GetCombatConfigIDForSpecGroup(1 | 2)`). Two groups on the
  same list show it once, under both groups' names. A second group with no points, or unreadable, shows nothing and says why.
  **The second group is unmeasured** (AltStable's notes): the first in-game check (10.8).
- **Feral has two guides**, one tree: a choice shown on a feral list, « Farouche : Dégâts / Tank »,
  damage by default, saved per character and spec group (`feralTank[group]`): one can be the tank, the other the damage.
  Each feral group has its own choice on the page, even while both use the damage list and it shows
  once: setting the inactive group to Tank then brings up the second list.
- No points spent, no active configuration, or an unreadable tree: no spec, so the row shows food
  only (and the Healthstone when ticked),
  and the settings page says why. That food tile is met by any combat food buff, and its bag items
  are **`ANY_FOOD`**, a generated set: the food of every list, weaker ones included, less the
  excluded, filtered by level as always. So it says « En sac » too; its icon and name are generic.
- Apotheca's role, the group finder's and the assigned one aren't used.

### 10.3 The guides, and keeping them fresh

**`Tools/consumable_guides.json`** holds what the 28 guides list (read 2026-12-21), by hand: per spec, its
page, the page's own « Updated » date, and each need's items, with their names for the reader. The pages are
`https://www.wowhead.com/forever/guide/classes/<class>/<spec>/enchants-consumables-pve-<dps|healer|tank>`:
27 specs and feral's second page (rogue's second spec is `combat`, not `outlaw`). The authors write
them each their own way (by stat, by item, by level), so a person or Claude reads them; nothing parses them.
Only item ids and our own grouping are kept, no text.

**The routine** is a project skill, `.claude/skills/consumable-guides`: in Claude in Chrome, one page
at a time (the root CLAUDE.md's guides rule), compare each page's « Updated » date with the file,
read again only those that moved, edit the file, run the generator, and show the owner what changed
before the PR. Pages that moved and pages with no date (`null`) are read again; the file's `read` date
moves only once all 28 were checked. The skill comes with the build. It's run when the owner asks, and in a release's prep when the last read is over a
month old. (23 dates weren't kept on the first read, `null` in the file: the first run fills them.)

**A guide isn't proof.** Some list items the in-game scan didn't find (Lesser Wizard Oil, Lesser
Mana Oil, Dark Rune, Demonic Rune), though the client's tables have
them. A ticked need always has other items (the weaker ones), so such an item can't cause a false
cross; runes, with none, aren't ticked.

### 10.4 The data: `ConsumablesData.lua`

Generated by **`Tools/raid_consumables.py [--check]`**, never edited by hand, from:
- the guides' file, for each spec's needs and their order;
- **Apotheca's `ApothecaItems.lua`**, at a commit pinned in the script (`git show`, loaded with Lua
  5.1, never by regex), for the weaker items of each need, the flask spells, stones, poisons and Healthstones;
- the client tables at `BuffsData.lua`'s build, as `raid_buffs.py` reads them: each item's
  existence, required level (ItemSparse), use spell, and that spell's aura; and the ids of Divine
  Spirit and Prayer of Spirit, by exact name. FOOD and Arcane Intellect's ids stay in the plugin's
  `BuffsData.lua`: only the row needs them, and it hands them to the core.

It **stops** when an item is gone or no longer has the name in the guides' file, when
`BuffsData.lua` was built from another build, or when an item doesn't do what its need asks:
- an elixir, Juju, Blasted Lands item or drink: its use spell applies an aura;
- a food: a buff it triggers is in FOOD;
- a weapon item: its use spell enchants the weapon (effect 54 or 360);
- one that's only counted (potion, rune, gem, tea, Healthstone): its existence and level.

A guide's item that fails its need for good is named in the file's `excluded`, with the reason:
Festival Dumplings and Alterac Manna Biscuit, which only restore health and mana. The lists keep
them, as the guides give them; the generator drops them. `--check` compares text, not bytes (line
endings).

**FOOD gains two buffs**, a correction to section 9's report too: 1319310, Plated Armorfish's Well
Fed (150 armour; `raid_buffs.py` filed aura 674 under « Forever's own », but it's armour, as on the
defence elixirs, its amount set by the server), and 29040, Fizzy Energy Drink's mana per 5. Today
someone who ate either is reported as missing food. Both go in HAND, whose check accepts an armour
aura with no amount.

### 10.5 The states

| State | Shown | When |
|---|---|---|
| Running | check mark, minutes left (none when it doesn't expire) | the effect reads present |
| Runs out soon | check mark, minutes in orange | less than 10 minutes left |
| In the bags | red cross, « En sac » | the effect reads absent, a usable item is in the bags |
| None left | red cross, icon greyed, « Aucun » | the effect reads absent, every usable item's count reads 0 |
| Unknown | « Inconnu » in blue, its own blue mark and edge, the icon dimmed but in colour (never greyed like what's missing) | the effect can't be read, or it's absent and no count says yes while one can't be read |

- **Unknown always beats missing.** `C_Secrets.ShouldAurasBeSecret()` true, a raise, a secret aura,
  id or expiry, or a walk that doesn't reach its end makes every aura tile « Inconnu », even with an
  empty bag. Between pulls auras are plain (M3, 71542); at a dungeon boss they can go secret before the pull.
- Several auras for one need: the one that lasts longest.
- A need met from the bags (Healthstone, potion) shows its count, or « Aucun ».
- The hover tooltip has the state in words, what's running with its time, and the best usable item
  with its count. The state never depends on colour alone. The icon is the running aura's, else
  the best usable item's.

### 10.6 In the addon

- **In Parse Partout**, since the settings page needs them with the plugin unloaded:
  `ConsumablesData.lua`; **`Consumables.lua`**, pure, every client call injected: `Lines(list)`,
  `Specs(reads)`, `Tiles(list, class, ticked, reads)`; and **`ConsumablesOwn.lua`**, the character's side: its
  settings, the switch by rank, the talents' reads, the items' names and icons. It has its own short walk of the
  player's auras to the first empty index, ids with their expiry; the group report's walk
  (`Report.Walk`) stays as it is.
- **In the plugin**, `Plugins/Raid/ConsumablesRow.lua`, the drawing alone, and `ConsumablesLive.lua`, the row: a feature of the framework,
  `consumables`, in `Gate.FEATURES` with its switch, for the character played (below), in raids, and in dungeons when chosen.
  - `READY_CHECK` shows the row, whoever started the check, the player included, and its payload is
    never read. A second check while the row is up starts it afresh. One that comes in combat
    (`Gate.InCombat()`) shows nothing.
  - While the row is up, and only then, these ask for one redraw on the next frame, however many
    arrive: `UNIT_AURA` (player), `WEAPON_ENCHANT_CHANGED`, `BAG_UPDATE_DELAYED`,
    `PLAYER_EQUIPMENT_CHANGED`, `GROUP_ROSTER_UPDATE`, `UNIT_CONNECTION`,
    `ADDON_RESTRICTION_STATE_CHANGED` (a boss can turn auras secret before the fight), and a ticker every 5 seconds
    for the minutes. Each carries the activation number (section 3.3).
  - It hides at `READY_CHECK_FINISHED` and `GROUP_LEFT` (the game's window hides on the same two),
    `PLAYER_REGEN_DISABLED`, `PLAYER_LEAVING_WORLD` and Disable, and doesn't come back for that check.
  - Clicking « Prêt » hides the game's window but not the row: there's still time to eat.
  - The row is a plain frame of ours, its bottom anchored to `ReadyCheckFrame`'s top, whether that
    window shows or not; a missing `ReadyCheckFrame` falls back to the screen's centre. No field of
    Blizzard's frame is written, nothing is hooked. It takes the mouse's hover, never its clicks.
    When the screen's top has no room for it (many warnings on a short screen), it goes under the
    game's window instead, never over its buttons (`Live.Place`, Codex on #261). When neither side has
    room (`Live.Room`, the larger side), the panel shrinks to it: first one line per reason, then fewer
    lines, the most serious kept and the rest counted on a last line (« Et 3 autres avertissements sur
    votre équipement »). The tiles always show; the clamp to the screen is the last resort.
    The tiles' lines (`Row.Rows`): as many as 90 % of the screen's width holds (UIParent's, through both
    effective scales, `Row.Room`: the demo's narrow window lays out as a ready check does), twelve at most and
    four at least, spread evenly in order: 11 on one line, 14 as 7 and 7, never a lone tile on a
    line of its own (the live audit, 2026-12-21). 6 px between two lines, for their captions.
  - The weapon enchant comes from `C_PaperDollInfo.GetTemporaryEnchantmentInfo(slot)`
    (`remainingTimeMs`, `hasExpirationTime`; M3 and M4: plain on the main hand at a raid's ready check), counts
    from `C_Item.GetItemCount(id)`, bags only.
  - **The switch and « Aussi dans les donjons » go through `Gate.Toggled()`**, which loads, enables or
    disables the feature at once, inside an instance too. The ticks, the feral choice and the language
    only redraw a running row: `Gate.Apply("consumables")`.
- **Its settings are the character's** (the owner, 2026-12-21): everything is in
  `ParsePartoutDB.raidConsumables[guid] = { on, dungeon, feralTank, ticks, checks }`, holding only what differs
  from the defaults, and the settings page shows only the character logged in.
- **On by default for a raider and above, off for the others** (the owner, 2026-12-21), who can turn it on:
  - `on` absent means by rank: `Directory.RoleOf` of the character's **own** roster row (never its
    main's) is `raider` or `leader`, from a complete read, in Parse Partout. Until such a read,
    outside the guild or for any other rank, it's off. The last rank read is kept for the session, so an incomplete read changes nothing.
  - `on` set, `true` or `false`, wins everywhere, outside the guild too. A click back to the
    rank's default clears it, as for the ticks.
  - In `RaidGate.lua`, a feature's `setting` and a `where` value may be a **function** (today a name):
    this feature's two read the character's settings. `ConsumablesOwn.lua` listens to `Roster.OnChange`, since the roster
    can arrive after `PLAYER_ENTERING_WORLD`: the gate checks again only when this answer changed. The
    other features' rules don't move.
- **No item is used from the row**: that needs secure buttons, which is what Apotheca is for. With
  Apotheca loaded the row works the same; nothing is read from it.
- **Options**, its own page, « Préparation au combat » since the UX pass (the bar's page is the precedent, #233): the switch « Vérifier ma préparation à l'appel » with a grey line,
  « Activé d'office pour les raiders et les rangs au-dessus. Ces réglages sont ceux de <personnage>. », « Aussi dans les donjons » (off), « Équipement » and its four checks (10.9), then « Consommables »: each spec's name and icon (both with dual spec) and its
  list, a tick per need: the best item's icon and name from the client (loaded as
  the crafters' list loads its names), « ou équivalent » when others count, the needs' items in its tooltip. The
  extras come under their own heading, and « Revenir à la liste de Wowhead » clears that list's
  ticks. A feral list gets « Farouche : Dégâts / Tank ». The page says where the list comes from and when it was read.

### 10.7 Tests

`tests/test_raid_consumables.lua` (the data and the core), `tests/test_raid_consumables_live.lua` (the client's
side, the page, the demo) and `Tools/tests/test_raid_consumables.py`, mutation-tested:
- **States:** each one per kind of need; unknown with an empty bag; an aura secret, raising or cut
  off halfway, a secret expiry; the 10 minute edge; an effect that doesn't expire; an unreadable
  count beside a positive one.
- **Needs:** each default kind, a list's own extra; a tick added and removed, a saved « off » read back as off, kept per spec and character; a new default
  reaching an untouched line only; Chromatic Resistance counts and Petrification doesn't; fishing
  food isn't food, 1319310 and 29040 are; a weaker elixir counts; a level 19 rogue has no poison tile; a level too low
  for the Healthstone carried; the warlock offline, leaving, or the player.
- **Covered needs:** intellect and spirit with the buff on, and with only a mage or a priest
  in the group; crit untouched by both; auras unreadable.
- **Hands:** a shield, a held item, an empty hand, a fishing pole, a sharp stone and a mace.
- **Spec:** each tree, a tie, no points, a missing group entry, two spec groups (two lists, the same list once, the second empty or
  unreadable, the active one second), feral damage and feral tank side by side, two feral groups on damage and the inactive one set to Tank,
  an unreadable spec with a usable food, a food too high in level and no food in the bags, an absent API, feral's two lists.
- **The switch:** each rank's default; no complete read yet, then one; another guild; a rank gained and lost;
  `true` and `false` set over each rank, then cleared; a second character on the account keeps its own
  settings; the switch and the dungeon choice turned on and off inside an instance take effect at once; an unchanged roster read checks nothing again.
- **Life:** a check in combat, a fight during the check, a second check, finished, group left, leaving
  the instance, switch off with the row up; no event but `READY_CHECK` registered while the row is
  down; ten events, one redraw; a secret initiator never touched.
- **The generator** on invented data: each reason to stop, order and levels, all 28 lists present.

### 10.8 In game (its PR)

**A real check anywhere: `/pp conso partout`** (`anywhere`; dev builds only, the owner, 2026-12-21): for the
session, never saved, the panel also shows at a ready check outside an instance, so a real check in town tests
it, the initiator's included. Typed again, or a release build, raids only.

**The demo first: `/pp demo conso`** (dev builds, anywhere out of combat; the owner, 2026-12-21: nothing
is used up to test this). `Plugins/Raid/ConsumablesDemo.lua`: a stand-in for the game's ready check
window, where the real one shows, with the real row above it, its rules and tooltips too; only the
reads are invented. Under it, buttons:
- **the nine classes and every spec**, feral's two lists;
- **what the character has**: a bit of each, all in the bags, all ready, empty bags, unreadable;
- a mage's and a priest's buffs on, a warlock in the group, level 40, dual spec;
- a broken weapon and an empty neck, a carrot left on, another raid's biome, the glass;
- **Voir ses réglages**: the settings page, which is the invented character's while the demo runs:
  a tick changes the row at once, and nothing is saved. The switch and the dungeons stay the player's own.

A fight or a real ready check closes it, and a real row never reads its settings. What it can't show is what the client itself answers, below.

First, on a raider and on a member: on for one, off for the other, and each character with its own ticks. The settings page on several classes and specs: the right spec and list, names in the client's language.
Then in a dungeon group with both clients, « Aussi dans les donjons » on:
1. Nothing running, food in the bags: « En sac », then eat: the tile turns green by itself.
2. An elixir, then an oil, a stone or a poison on each hand: the same. **The off hand and a poison
   are the two reads M4 didn't see.** A shield: no tile.
3. The starter of the check sees the row; so does the other client, above the game's window, at the
   owner's scale.
4. A second check while the row is up; a warlock joins, gives a Healthstone, leaves.
5. Pull while the row is up: it goes, and no error is recorded.
6. A check at a dungeon boss before the pull: « Inconnu », never a cross.
7. An intellect elixir's tile, then a mage's buff: it goes by itself.
8. Dual spec: both lists on the settings page; switch, then a check: the row uses the other one.
9. The Carrot on a Stick or a fishing pole equipped: its card; taken off, it goes by itself.
10. The biome in the header against a trinket's own buff in that instance (10.9: the data hasn't been
    compared with the server).

### 10.9 The panel: the header, the equipment, the look (the UX pass, 2026-12-21)

From Astra's review and the owner's choices. The panel is the game's own look by default.

- **The header**, always there: the active spec, the instance's biomes, the lowest durability. Each has its
  tooltip: where the list comes from, which worn items use the biome, every worn-down item.
  `ConsumablesHead.lua`, pure: every read injected, a secret or a raise is unknown (« ? »).
  - **The biome** has no API. `BiomeData.lua` is generated by `Tools/biome_data.py [--check]` from the client's
    tables: an item's bonus names an area group, whose areas give each instance its biomes. The instance map
    id finds them, in any language. Hyjal Summit and the Barrow Deeps also have wings with biomes of
    their own, the only two raids that do: matched by the client's own area name, and followed as the player moves
    (`ZONE_CHANGED`). The tooltip names the other wings' biomes. A wing's biomes are added to the raid's; whether
    the raid's still counts in a wing whose own list leaves it out (Blackmaw Den: no Cavern) isn't measured. Built from 1.60.1.71427, the newest build with all six
    tables saved. **Not compared in game with the server's own answer.** Where the player stands can't
    be read (the subzone, or a wing's name, blank included): that wing's biomes are unknown, never idle, so no line, and
    « impossible à savoir dans cette aile » in the tooltip; the raid's own still count (Codex on #261).
    **Outside an instance** (`GetInstanceInfo`'s type `none`) the header names no biome at all (#262): the
    data has only the instances', so the open world's would be a wrong « Aucun biome ». The spec and the
    durability keep their places; it only shows there with the dev switch `/pp conso partout`.
  - **The durability** is red under the repair warning's threshold (#195), which stays its one setting,
    larger, in a lighter red on a red patch then, the detail left to the warnings' lines.
  - **No mana**: the client hides the player's mana from addons, in and out of combat (the porting guide).
- **The equipment's warnings** (`Head.Warnings`), one line each, only when there is one: a
  triangle (red or amber), the icon, the item's name in its quality's colour, lightened so an epic reads over red, then its slot and the reason in one column (Astra's second
  review). The most serious first; past three for one reason, one line for them all:

  | Check | Level | What |
  |---|---|---|
  | `broken` | red, first, with a red stripe and a stronger patch, its reason in a lighter red on it: « Cassé », and « il ne donne plus rien » on top of its item's tooltip | an item at 0 %; one whose item can't be read shows its slot (Codex on #261) |
  | `empty` | red | an empty slot, at the level cap only; never the shirt, the tabard or the ranged slot, the off hand only beside a one-handed weapon |
  | `utility` | amber | an item worn for something else: `Head.UTILITY`, by id (Carrot on a Stick, Hook of the Master Angler, the fishing hats and boots, Herbalist's Gloves, Goblin Mining Helmet), and any fishing pole in the main hand |
  | `biome` | amber | a biome bonus that does nothing where the player stands (#200): « dans cette aile » when another wing has that biome, else « dans ce raid » |

  - The first three are on; `biome` is off, since most of that gear is for one raid's biome and a player may
    have nothing better for the others. The header's tooltip says it either way.
  - The list is short on purpose: only items worn for that alone. Adding one's own items waits for a request.
  - A line is information: it blocks nothing and is said to nobody. It goes as soon as the gear changes.
- **A mark only on what asks for something**: a clock (runs out soon), a bag (in the bags), a cross
  (missing), a blue mark and « Inconnu » (can't be read, never missing: its tooltip says why). What
  runs is its time in green, its icon outlined in green; what runs out soon, its minutes in orange
  beside the clock on its icon. With everything ready, « Vos 7 consommables sont
  prêts » replaces the tiles, the detail on hover; the header and the warnings stay.
- **The header's biome and durability icons are ours** (`Media/Biome_<key>.tga`, `Media/Durability.tga`,
  Astra's set, the owner, 2026-12-21), in both looks; the compass (`Biome_COMPASS`) where there's no biome or it can't
  be read. The spec, the consumables and the equipment keep the game's icons. GlassPanel could share the set, which
  also has Volcanic and Strongholds.
- **The tooltips are the client's own** (the owner, 2026-12-21), over the panel: the item to use for what's missing or in
  the bags, the running spell for what's active (the elixir drunk may not be the best one), a warning's item, left
  whole, another addon's lines in it included. **Our lines are in a tooltip of their own on top of it**
  (`ParsePartoutConsumablesTip`, the live audit: the readiness first): the need, its state after its mark, with
  a verb (« prenez-en un dans vos sacs », « à renouveler »), the item and its count, why an unknown is
  unknown. Beside the game's tooltip when the screen's top has no room, on the side that has. It goes
  with the game's tooltip, or as soon as another owner takes it. A tile with nothing of the game's to show
  (a running weapon coating) has our lines alone in the game's tooltip.
- **One weapon's tile says what goes on it**: « Huile d'arme », « Pierre d'arme », « Poison », « Parchemin »
  (`Consumables.Coating`); two weapons are named by their hands.
- **The look** is one setting for the whole addon, « Apparence » on the main options page
  (`ParsePartoutDB.theme`, **`Theme.lua`**; the owner, 2026-12-21), and the page says what is in use:
  - `auto`, the default: the game's, or the glass when **Glass UI itself** is loaded and has us follow.
    LibGlass is embedded here, so its presence says nothing. `GlassUI.Suite` (API 1) is asked: `Theme`
    answers, or it's ready and doesn't list us (its answer today). Turned off there: the game's.
  - `forever`: always the game's. `glass`: always the glass, LibGlass's Pearl in our gold without Glass UI.
  - Following Glass UI, its body tint and its accent are used, its backing 15 points more opaque
    (small text over a bright zone), and its `LookChanged` redraws the panel. Its
    button feedback isn't: the panel has no button.
  - In the glass, a darker band (`Row.SHADE`) behind the header's texts and under each warning, for
    bright or moving scenery; none on the game's dark dialog. The backing of all three ready
    check panels is 95 % opaque at least (`Row.OPAQUE`, the owner, 2026-12-22: whatever is behind
    must not read through); the game's dialog is unchanged.
  - The raid tools bar and the group board's toast are glass whatever the choice, as before.
  - The glass of the game's own ready check window is Glass UI's work (GlassUI #144).

## 11. Step 5a: the Real left on a dungeon boss (#201)

Each boss of eight dungeons gives every character a Tarnished Undermine Real (currency 3469) once a
day, as a row on its corpse. GlassPearls reminds of it in text; the owner asked for a visual too
(2026-12-22): **the currency's icon, glowing, at the top centre of the screen with the message, from
the end of the fight until it's looted**.

### 11.1 What it does

- **Where**: the listed dungeons, from level 52, nothing at the currency's cap. The list is
  GlassPearls' (`Tools/reals/bosses.csv`, checked there against DungeonEncounter), at the commit
  `Tools/real_bosses.py` pins. Its `forms` column is another id of the same single corpse:
  Balnazzar's keeps Dathrohan's, 10812 (measured 2026-12-22: without it, his taken Real was never seen).
  King Op (3504) isn't listed: no Real seen from him yet.
- **A boss waits** from its `ENCOUNTER_END` (success) unless its Real was taken since the last daily
  reset. It stops waiting when:
  - its Real is taken: a cleared Real row paired with a gain, in either order, marked done until the
    reset;
  - its own corpse is read whole with no Real on it (not for a Real that one of two corpses holds);
  - a gain has no row to explain it for 2 s and one boss alone waits: another addon's fast loot took
    it before our read. Not marked done. With several waiting it can't say which, so they stay;
  - the player right-clicks the icon, turns it off (dead or a ghost too), or leaves the dungeon (a
    last chat line says so).
- **GlassPearls' Faster loot** can take the rows before our handler: our read is hooked after its
  `Reals.BeforeLoot`, which it calls just before its first pick (Codex on #265).
- **The icon** (168 px, 150 under the top; the owner, 2026-12-22: three times the first; a right
  click hides it, Alt and a left drag move it, its place in `raidRealPos`, its
  two lines kept on the screen with it) shows whenever a boss waits and the player isn't in a fight,
  so at the fight's end, and comes back after each later one. Its glow is the action bars' own proc
  ring (`ActionButtonSpellAlertTemplate`, its loop played by us); without the template, the icon alone.
- **The chat line and the raid warning's sound** come once per boss, 8 s after the kill and out of
  combat: time to loot first.
- **GlassPearls**: while its own reminder is on (`GlassPearls.Reals.enabled`), ours is the icon alone.
- **A /reload, or a ghost running back in**, keeps the bosses waiting for 30 min. Their names aren't
  saved (a display string): « un boss ».
- Nothing is looted, clicked or sent. On by default (the owner, 2026-12-22), its switch `raidReal`.

The events and the loot rows are GlassPearls' measure (LootBossProbe, 71346, Lower Blackrock Spire).
A summoned boss (Mor Grayhoof) sends no `ENCOUNTER_END`; none is in the list.

### 11.2 In game (its PR)

1. `/pp demo real`, anywhere: the icon, its glow, the two lines; its sound. The tooltip;
   a right click hides it; Alt and a left drag move it, at the
   bottom edge its two lines stay on the screen, and its place survives a full client restart.
2. The option on, a listed dungeon: kill a boss, wait: the icon at the fight's end, then the line and
   the sound. Pull a pack: it leaves, then comes back. Loot the Real: it goes at once.
3. With auto loot, and with GlassPearls' faster loot: it goes too.
4. A `/reload` while one waits: it comes back. Leave the dungeon with one waiting: the last line.
5. GlassPearls' reminder on: our icon, no second line nor sound.

## 12. Step 4c: the buffs you can cast, and who is missing them (#198)

At a ready check, a small private panel: for each group buff **the player can cast**, who lacks it.
A priest sees Fortitude, a mage Intellect. Nothing is sent, said or cast. Opt-in.

### 12.1 What it shows

- **The player's own buffs**, by class, each only when the character has learned a rank of it
  (`C_SpellBook.IsSpellKnown(id, Player)` on the buff's ids, true for one of them):

  | Class | Buff | Counts as having it | For |
  |---|---|---|---|
  | Priest | Fortitude | Power Word or Prayer, any rank | everyone |
  | Priest | Divine Spirit | Divine Spirit or Prayer of Spirit, any rank | mana classes |
  | Druid | Mark of the Wild | Mark or Gift, any rank | everyone |
  | Mage | Arcane Intellect | Intellect or Brilliance, any rank | mana classes |
  | Paladin | a Blessing | any one of the report's (9.1) | everyone |

  Left out, as in 9.1: Shadow Protection, Battle Shout. The other classes have nothing to show:
  the feature registers no event for them, and its option says so, greyed.
- **One line per buff**: its icon, its name, the count, then the names by subgroup, most missing
  first, so a group cast is an easy call: « Robustesse : 5 · G2 Garance, Odile, Pierrette · G5 Lucien, +1 ».
  In a party, no subgroup. First names, the surname added only for members who share one (first names
  aren't unique, Codex on #266); the full names on hover. The chat report does the same. A line keeps to one row: past its room, « +N », every name on hover.
- **Four states, never mixed**:
  - missing: named, the count in red;
  - **expiring**: has it for less than `Consumables.SOON` (10 min; every one of these buffs lasts 60,
    SpellDuration 71542): « 2 à renouveler », in orange, after the
    missing, named on hover. The longest of the auras that count decides (two blessings, 2 and 40
    min left: fine), and one whose expiry is secret, absent or 0 is a buff that runs. The secrecy is
    read before any comparison. Orange shows on its own too, with nobody missing;
  - **unknown**: a member whose auras can't be read (9.1's rule): « illisibles : 1 », in blue, never
    named as missing, never remembered from an earlier read;
  - dead, a ghost or offline: left out. A hunter feigning death (`UnitIsFeignDeath`) is alive.
  Who a buff applies to comes first: an unreadable warrior isn't an unknown of Intellect's.
- **All fine**: one green line, « Tout le monde a vos buffs », only when at least one learned buff was
  checked on another member and nobody is missing, expiring or unknown. With unknowns and nobody
  missing, the line says the unknowns.
- **It says who lacks the buff, not that a cast will land**: a stronger one can refuse it.

### 12.2 The panel

- **Its own small frame on the free side of the game's ready check window**: under it when the
  consumables panel is above (10.6), which is the usual case, or when that panel is off. It hides while
  it has nothing to say (nobody else can have the buff). The two
  features stay independent, neither hosts the other, and the ready buttons stay clear.
- **One placement, in one function** (`MyBuffsLive.Place()`), called whenever either panel has drawn or
  hidden, so the order of the two features' handlers never matters (Codex, F1). The consumables panel
  is placed first, by its own rule. Then ours goes under the two of them, or above when the
  consumables' went under, or on the other side when that one has no room, measured on the screen,
  whatever each frame's scale. With neither, ours
  hides for that layout: it's never clamped over the buttons or the other panel.
- Both are children of `UIParent`, anchored to `ReadyCheckFrame`, which the game hides when the
  player answers, before the check ends.
- The addon's look (`Theme`), as the consumables panel's: its skin is shared, not copied.
- Its lines take the hover for their tooltips, never a click. Casting from it needs secure buttons:
  that is Buffy's work.
- **Moved and hidden (the owner, 2026-12-22)**, as the consumables' panel, by one function
  (`ConsumablesRow.Handle`): Alt and a left drag move it, a right click hides it until the next check,
  Alt and a right click give it back its own place. The panel's tooltip, off its lines, says so.
  The places are the account's, `raidConsoPos` and `raidMyBuffsPos`: the top's middle, in
  `UIParent`'s units, so the title stays put whatever the panel holds. A moved panel is never placed
  around the game's window, and the other one no longer goes around it. The demos (`/pp demo conso`,
  `/pp demo buffs`) show and set the same places. A click on a panel no longer goes through to the
  world under it.

### 12.3 When

- `READY_CHECK`, whoever started it, out of combat, its payload never read; a second check starts
  afresh. It goes at `READY_CHECK_FINISHED`, `GROUP_LEFT`, `PLAYER_REGEN_DISABLED`,
  `PLAYER_LEAVING_WORLD` and Disable: the consumables panel's ends.
- While it's up, and only then, **one refresh path**: `UNIT_AURA`, `GROUP_ROSTER_UPDATE`,
  `UNIT_CONNECTION`, `UNIT_FLAGS`, `ADDON_RESTRICTION_STATE_CHANGED` and a 5 s ticker each ask for the
  same one pending refresh, at most one every 0.5 s. Each is a full fresh read, the learned spells
  included: no cache to go stale. The pending refresh and the ticker carry the check's own token, so
  one from check A never lands in check B (F6).
- **The group is the current one** (`GetNumGroupMembers()`, `IsInRaid()`), an instance group too: only
  the chat report is tied to the home group, where it writes (F2). Alone: no panel.
- `C_Secrets.ShouldAurasBeSecret()` true: everyone is unknown, nothing is walked.
- Raids and dungeons, not the world; `/pp conso partout` opens it there too in dev builds.

### 12.4 In the plugin

- **LibGroupBuffs isn't embedded**, though the issue asked for it. Since then #205 brought what
  this needs: `Report.Read` (the members, unknown apart from missing) and the generated ids. The
  library is 7,800 lines, a window and addon messages, for a walk we have.
- `Report.Walk` keeps each aura's expiry as the value (`ids[id] = expirationTime`, or true when it
  can't be used; the longest when an id comes twice); `Report.Missing` reads only the keys.
  It walks to the first empty index, 100 at most, instead of 40: a walk that never finds the end is
  unknown, for the chat report too (F4). The feign death rule is `Report.Read`'s, so the chat report
  gets it as well.
- `Tools/raid_buffs.py` adds Divine Spirit to `BuffsData`, in its own list `MINE`: the chat report
  keeps its five lines.
- `Plugins/Raid/MyBuffs.lua`, pure: `Mine(class, known, data)`, `Read(members, buffs, now, soon)`,
  `Names(people, most, L)`. `MyBuffsPanel.lua`: the drawing. `MyBuffsLive.lua`: the event, the reads
  (`ReportLive`'s, shared), the placement. `MyBuffsDemo.lua`: the demo.
- `Gate.CanBuff()`: the plugin doesn't load, and the option is greyed, for a class with none of them.
- The feature `mybuffs`, its switch `raidMyBuffs`, off by default, on « Raid et donjons », under the
  chat report's.
- **With Buffy, Priestly, Magely or Wildly loaded** it still shows: it's opt-in, so whoever ticks it
  wants it. The option's grey line says those addons show the same all the time.
- `/pp demo buffs` (dev builds): each class; an invented raid with every state, a party, all buffed.

### 12.5 Tests

The pure core: each class and an unlearned buff; a warrior never listed for Intellect or Spirit; the
group version counts; missing, expiring, unknown, dead and offline apart; the issue's example (20
players, three missing over two subgroups, one unreadable: three and one); the groups' order; all
fine only with no unknown. The client: shown and ended by each event, a second check fresh, a buff
cast updates it, the throttle, a refresh left from an earlier check, secrets, the placement in both orders
of the two features with the consumables panel above, under, moving, or off, nothing registered for a warrior or when off. Mutation-tested. The report's tests unchanged.

### 12.6 In game (its PR)

1. `/pp demo buffs`: the look, in both themes.
2. On a priest, mage, druid or paladin in a dungeon: a check with a buff missing; cast it: the line
   goes, then « Tout le monde a vos buffs ».
3. The consumables panel on, then off.
4. In a raid: the subgroups, a member far away or dead. Another member's expiry (M3 read the auras
   plain; the expiry itself is unseen on others).

## 13. Step 4d: the leader's panel, who isn't ready and why (#205)

At a ready check, a private panel for the raid's leader and assistants: each member's answer beside
what they lack. A raider who clicked ready without a food buff shows as both. Nothing is sent. Opt-in,
and **in raid instances only** (the owner, 2026-12-22), its demo aside.

### 13.1 What it shows

The owner's mockup (2026-12-22): two questions apart, who holds the raid up and what's missing.

- **The header**: « Appel », « 32/40 ont répondu prêt », a thin bar, then a count of each other answer. It
  counts answers and says so: a dead member who clicked ready is in it, and still « À surveiller ».
  Everyone answered ready: no bar and no counts.
- **« À surveiller »**, whoever isn't ready, one row each: the mark, the name in its class's colour (12.1's
  labels: a surname when two share a first name), the subgroup, the answer in words. Not ready first, then
  dead, offline, waiting, joined since, unreadable.
- **The answers**, never mixed: ready; not ready; waiting, which becomes « sans réponse » at the
  check's end; « arrivé après », who is known to have joined after the check began; « réponse illisible »,
  an answer that can't be read or is in doubt. **A dead member needs attention whatever they clicked**:
  a skull and « Mort », never a green mark, the answer on hover. The offline likewise.
- **« Buffs et préparation »**, beside it: each member with something missing, its icons (a buff
  always in the same column), then those whose
  buffs can't be read, « buffs inconnus », never missing. Someone waiting and unbuffed is in both. The
  checks are the chat report's (9.1): the class buffs whose class is in the group and a combat food.
- **« Manquants par buff »**, under it: each buff's icon and how many lack it, their names on hover. The hover also lights their rows
  above; a member's hover lights their row in both sections.
- **Nothing in either**: a compact panel, one green line, « Les 40 joueurs sont prêts ». Someone dead,
  offline, late or unknown keeps it from appearing (F7).
- **« Tous les joueurs (40) »** shows everyone by subgroup, with marks and icons, and
  « Problèmes seulement » goes back; the choice lasts the session.
- **The flask is one more check** (#282, the raid leader's ask, 2026-12-22), after the food: any
  flask's aura (`ConsumablesData.FLASKS`), an icon on the rows and in « Manquants par buff » like the others
  (the owner, over a line of its own at the foot). So a member without one is listed, and the green
  line waits for everyone's: a leader who doesn't expect flasks unticks it. Any flask counts, as the
  right one depends on the spec; a member's hover shows theirs, its own icon and its item's
  name (two auras share a spell name: Natural Accuracy and Natural Swiftness), for the leader to judge.
- **What it shows is the leader's choice** (#282, the owner, 2026-12-22): a tick for each class buff, food and
  flasks on the « Raid et donjons » page, all on by default (`Settings.RAID_LEAD_SHOWS`). One unticked is as if it
  weren't looked for: no icon, no count, no issue. The answers always show. A change redraws the check
  that runs, a result from its own frozen reads, or the demo. The chat report keeps all its checks.
- **Left out of this version**: elixirs (which one is right depends on the member's spec,
  which we can't read), durability, weapon
  oils and Healthstones (only the member's own client knows them), and sharing any of it.

### 13.2 Its life

- `READY_CHECK`, whoever started it, out of combat, when the player may start one themself: leader or
  assistant in a raid group, leader in a party (a small group in a raid instance). Its payload isn't read but for the time left, when plain.
- **The answers are the status's, never an event's.** `GetReadyCheckStatus(unit)` is read for every
  member at `READY_CHECK`, which fixes who was asked, and again for all of them at each
  `READY_CHECK_CONFIRM`, whose payload isn't read (Blizzard's raid frames and Glass Raid Frames read it
  there too). Kept by the GUID the unit has at that moment, so a slot that changed hands, a confirm heard
  twice or an unreadable one can't give an answer to the wrong member (F3). It's nil already at
  `READY_CHECK_FINISHED` (M2): never read there. A status that isn't plain is « ? ».
- **The end, one rule, `preempted` never read (F1).** `READY_CHECK_FINISHED` ends the check when every
  member asked is known to have answered (an unreadable status isn't an answer; the offline aren't waited for), or when its time is up
  (from 2 s before it). Any other is a check cut short by another, or the
  end of an earlier one: ignored. A new `READY_CHECK` replaces the one that runs, which never becomes a
  result. With no end heard, the check's own tokened deadline ends it: its time left when plain, else
  35 s, plus 10 s (one real end came 3.5 s past its time, M2b). Whoever is still waiting then is « sans réponse », or « ? » when the time left couldn't be
  read. A check cut short in its last 2 s shows as a result only until the check that cut it begins.
- **Then it's a result**: one last read of the buffs, so one landed just before the end counts, then the
  rows and the counts frozen together (F4). Titled « Résultats de l'appel · 21:04 ». Never refreshed, so
  it never passes for the present. It stays up until closed or a fight starts; `/pp appel` shows it again.
- **It's kept for this instance and this group only (F4, F6)**: any change of context (the feature's
  Disable), `GROUP_LEFT`, `GROUP_JOINED`, the right to start a check lost (read again at
  `GROUP_ROSTER_UPDATE` and `PARTY_LEADER_CHANGED`), the switch off or a new check, one in a fight
  included, drops it. Dropping one too many costs a new check; keeping one too many misleads. A fight that
  starts during a check drops that check. Never saved.
- While the check runs, the buffs are read as in 12.3: one throttled refresh, the check's own token.
- The group is the current one, an instance group too, for the members and the right alike.

### 13.3 The panel

- **Its own place**, dragged and saved (`raidLeadPos`), as the raid tools bar's: it stays after the
  game's window goes, so it isn't tied to it, and the consumables' and the player's buffs' panels keep
  theirs. By default at the right of the screen's middle, clear of the ready check window.
- One column a section up to 15 rows, then two of the same height; past 30, « et N de plus ». Everyone: ten
  rows a column, up to four columns. **A panel wider or taller than the screen shrinks to fit** (again when the screen or
  the UI scale changes), so no row is
  out of reach (Codex on #269).
- Buttons: the view's, and close (a right click closes it too). The addon's look (`Theme`). **No button to start a
  check**, though the issue asked for one: with the chat report on, it would post to the group from a
  panel that says it sends nothing (F2). The bar's « Appel » does it.
- No automatic answer, report or pull. The chat report keeps its own button on the bar.

### 13.4 In the plugin

- `Lead.lua`, pure: `New()`, `Sweep(check, list)`, `Answered(check, gone)`, `Read(check, members, …)`,
  `Roster(data)`. The checks come from `Report.Missing`'s rules, split out as `Report.Checks` and
  `Report.Lacks` and used by both, so the two can't disagree.
- `Report.Read` still leaves out the offline: `LeadLive.lua` adds them
  to its own rows, so they never count as a buff's caster, a shared first name or an unreadable member
  elsewhere (F5).
- `LeadPanel.lua` the drawing, `LeadLive.lua` the events, `LeadDemo.lua` (`/pp demo appel`: 10, 20 and
  40 invented members, a running check, a result, all ready, a mess).
- The feature `lead`, its switch `raidLeadPanel`, off by default, `where = { raid = true }`.
- **Options**: « Raid et donjons » is full. The ready check's switches (the chat report, the player's
  buffs, this one) move to a page of their own, « Appel », after it.

### 13.5 Tests

Mixed answers, a timeout, a second check with the first one's end before and after it, a
second check in a fight, a buff just before the end, an instance group, a zone change, a group left or joined, a roster swap in the
same slot, a confirm heard twice, losing assist, an unreadable answer or aura, offline and dead, 10, 20
and 40 members, the result never refreshed, off inert. Mutation-tested. The report's lines unchanged.

### 13.6 In game (its PR)

1. `/pp demo appel`: the look, dragging, both views.
2. The owner's two clients in a raid group inside a raid's entrance: ready, not ready, no answer until
   the timeout; nothing in a dungeon.
3. A second check started while the first runs: the panel starts again and ends with the second.
4. A raid night: ten or twenty members, an assistant, a check at a boss.

## 14. Step 8a: the boss's loot, shown to the raid (#213)

The owner's decisions (2026-12-26): on by default inside the module (itself opt-in, #291); nothing posted by
itself, a button for the raid chat; the next raid is the first real test, so everything else is testable before it.

### 14.1 What it shows

« Butin du boss »: the boss's name, then a line per item, its icon, its link in its quality's colour and « ×2 »
for identical copies. A hover shows the item, Shift and Ctrl link it or try it on. The panel is dressed, moved and hidden
as the ready check's (`Row.Handle`: Alt and a drag, a right click, Alt and a right click). « Publier dans le raid »
at its foot. `/pp butin` (`/pp loot`) shows the session's newest list again, or hides it.

- **Items only**, of quality rare or better (`Loot.QUALITY`): no money, no currency, no ordinary trash.
- **It opens** when a kill's first item is known, outside combat (else at its end), and fills in as other corpses
  are opened. Hidden by the player, more items of the same kill don't bring it back. It closes on the next pull.
- **« Vu jusqu'ici »**, under the title, always: nobody can tell what was taken before the first look, or that
  every corpse was opened (Codex F3), so no list ever says it's complete.

### 14.2 Whose loot it is

Measured on two raid nights (M12): the windows opened 3 to 50 s after a kill; one kill (3485) had **three corpses
with an item each**. Creature GUIDs are plain in the loot window, though secret on units (M6c).

- **A kill** is the encounter's id and the GUID's zone UID (its fifth field: the instance's own copy), so a kill in
  another raid group's instance, or next week's, is another list. A list holds its **sources**, by GUID. That field
  is an assumption until the raid (14.6).
- **After `ENCOUNTER_END` with success 1**, and until the next `ENCOUNTER_START` or `Loot.OPEN` (5 min), a source is
  this kill's when it's a chest (a `GameObject`), or an NPC seen in that encounter's fights (`BossData.lua`, bosses and adds).
- **Otherwise** (the kill missed, or looted later) only an encounter's *boss* counts. Four of Hyjal's council (3347) also
  fight in 3337: such a one is the encounter's this client saw killed, if it saw only one of them, else nobody's.
- **Accepted (Codex F2):** a chest left behind, opened within 5 min of the *next* boss's kill, is listed under that one: nothing
  says whose a chest is. A wrong name on a real drop, against no list at all from a boss whose loot is in a chest. An add's
  corpse counts for the same reason: which corpse holds a fight's loot isn't known for every boss (3342 is healed, not killed).
- **Two clients can disagree** (Codex on #306): one opened the chest after its own kill, the other first opened it after the next.
  So each claim carries its kill's server time (0 for a boss of one encounter only), and **the earliest kill's holds**, then the
  lowest encounter id: the same answer everywhere, in any order. A source whose claim changes moves to the other list with its copies and
  what was posted of it. Who hears a later claim says the earlier one again, or the other would never learn:
  who opened it at once, who only heard of it (the opener may have left) 1 to 5 s later, unless another said it first.
- **`BossData.lua`** is generated by `Tools/boss_npcs.py` from public logs through the shared `wcl.py`: NPC ids alone, no player,
  no report code. An add counts when most kills had it.

### 14.3 Shared, with no election

The issue proposed one claimed announcer. The window doesn't need one: a list is a **merge**, so two senders do no harm.

- Whoever reads a source sends what they saw of it on the group's channel, `RAID` or `PARTY`, unless messages already
  said all of it. So a second opener, or the same one again, sends nothing.
- **The merge** is per source and item: the larger of the two counts. Two copies in one corpse stay two; the same
  corpse read twice stays one. Any order, any repeat, any loss gives the same list or a shorter one.
- **Wire:** `BL <protocol> <encounter>[@<kill time>] <source GUID> <item>*<count> ...`. A long list is several messages, each complete in
  itself, packed against `Wire.Encode`'s real 255 bytes. An item is the banks' key (`Bank.ItemKey`: its id, `:` and its suffix), never its text: each client names it in its
  own language. A row with several sources gives each its own count.
- **A link not there yet** is asked again at the client's second `LOOT_READY`, at `LOOT_OPENED` and once 0.5 s later.
  GlassPearls' faster loot is read before it takes a row (`RealLive.lua`'s hook).
- **Sent once the chat lockdown is off** (looked at each second, 30 s at most), and tried again twice when refused. `still()` asks again as
  a message leaves: the activation, the group number, the pull, the lockdown. **A pull drops what wasn't sent**, what the throttle holds included.
- `Comm.Send` learns the group channels, as section 3.5 has it, with a group number in `still()`.
- **Received** only on RAID or PARTY, from a member of the group by name, the GUID's and items' shapes and the counts checked
  and bounded before anything changes. After a pull it still merges, for `/pp butin`, and opens nothing.
- **Leaving or joining a group, leaving the raid, the switch off:** every list forgotten.

**What someone received counts too** (#324, the first real raid, 2026-12-30). A master looter who empties the corpse before anyone with the
plugin opens it leaves nothing to read. So from the kill until the next pull, `Loot.OPEN` at most, each client also reads the game's « X reçoit
le butin : [objet] » (`CHAT_MSG_LOOT`, `LOOT_ITEM` and `LOOT_ITEM_SELF` up to the link, a stack's words too in English and French: never an item made or given), rare or better.
- **By item, for the whole kill:** the line names no corpse. The larger of that count and the corpses' sum holds, so an item seen, then received, is one.
- **Not sent:** each client reads its own chat. Posted copies no corpse showed are told by the chat line alone, which the others read (14.4).
- **A list begun this way** has no zone UID yet (`?`); the first corpse of that kill gives it. A list is
  a kill's: the pull of the same boss ends it, and an old corpse stays with its own. What a member tells between that pull and
  this client's own kill event begins the new list, which the kill then takes, and opens. A message late by a pull goes to
  the kill it dates itself from (a chest's or a shared add's carries the time), within 15 s;
  a list it begins there is put behind the last kill's and opens nothing.
- **Accepted:** a rare from trash looted in that time is listed under the boss; so is an item left on an earlier
  boss's corpse and taken after the next kill, which stays in its own list too. A boss's own corpse
  carries no time: first heard of after the next pull of that same boss, it joins the new list.
- **`/loot` (`C_LootHistory`) isn't used:** MRT, which saves it and `ENCOUNTER_LOOT_RECEIVED`, has nothing from three master-loot raid
  nights (2026-12-20, 12-22, 12-30), and group loot's drops in dungeons.
- **Unmeasured:** that every member gets those lines, how far away, and that they are plain after a kill.

### 14.4 The raid chat

Only a click on the button posts, by any member, in the guild's language (`PP.LComm`): the boss, then the links,
split between two links at 255 bytes. Then `BP`, written as `BL` is, a message a source, tells the others what is
in the chat: for each item in the lines that left, every copy known of it on that source (Codex F5, F8), merged like the rest, in any order. The button is live while a copy known isn't
posted, and posts those alone; else it's greyed, « Publié ». Any member may post, not only the first opener (the owner's button). Two
clicks in the same instant can post twice: accepted. Nothing is ever posted by itself.

**What another addon posted counts too** (the owner, 2026-12-26). A master looter's Gargul writes each epic's link in the raid's chat,
one line a copy, as they open the corpse. So every client reads the group's chat (`RAID`, its leader and warnings; `PARTY` only in a
party) from the kill on, and each item linked there is a copy posted, « x2 » after it two: the button posts what's left (the rares), or is greyed. By the link,
never the addon's name, so any addon or a link by hand counts. A line often comes before the list: the kill keeps its links. The larger of
the chat's count and the `BP` counts' sum holds, as our own lines are read there too.
- **Accepted:** « need [item]? » counts as posted, and a copy linked twice hides a second one. A line stays with the kill it was read after, even if the chest it names moves to an earlier one's list. A post before the master looter's look is
  repeated by Gargul. After a `/reload`, the links before the list are lost.
- The chat's text is secret under the chat lockdown (a boss fight), and skipped. Read in a raid after a kill: unmeasured.

### 14.5 In the plugin

**`BossData.lua`** (generated), **`Loot.lua`** (pure, every client call injected), **`LootPanel.lua`** (the drawing),
**`LootLive.lua`** (events, transport, the chat), **`LootDemo.lua`** (`/pp demo butin`, dev builds, invented). Raids only;
`/pp butin partout` (dev builds, the session only) adds dungeons, whose bosses are RealData's, for the owner's two clients. Its
switch `raidLoot`, on by default. Off: no event, no message handled or sent, no window. Nothing is saved: a `/reload` forgets.

### 14.6 In game (its PR)

Before a raid: 1. `/pp demo butin`: the look, both languages, the move and the hide. 2. Both clients, `/pp butin partout`,
a dungeon boss under group loot: each opens the corpse, one list, no doubled item, on both. 3. The button there: one post, the
other client's greyed. 4. The switch off: nothing.
At a raid: 5. A member's window beside the master looter's: the same items (**unmeasured**: every read so far is one
client's). 6. A kill with a chest, and one with several corpses. 7. The button in a raid instance. 8. A master looter with Gargul: once it
has posted, the button offers only what it left out. 9. (#324) Under master loot, one client empties the corpse, the other never opens it (first a dungeon, `/pp butin partout` on both): the
other's window lists every rare or better, once.
