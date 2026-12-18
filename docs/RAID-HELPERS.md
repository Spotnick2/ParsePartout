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
  for a raid member it's unmeasured (M5), so never compare it either. Lua can't compare, sort or
  threshold them. The client takes
  them straight into widgets (`StatusBar:SetValue`, `SetFormattedText`), and a colour curve through
  `UnitPowerPercent(unit, nil, false, curve)` gives a colour or an alpha a region can use, without
  Lua ever reading the value.
- **`SetRaidTarget` is protected**: a secure button's macro (`/tm <n>`) places a mark on a click.
- **Addon messages**: PARTY and RAID delivery, echo, sender and throttling were measured in
  open-world combat (70790); GUILD and WHISPER in a dungeon, trash combat included (71139).
  **In a boss encounter it's unmeasured** (M8).
- **Chat, from Guildy's notes (GPL-3.0, behaviour only; not yet measured by us):** an addon can
  post in guild chat only inside a key press or a click (from a timer or an event it's
  `ADDON_ACTION_BLOCKED`), and in instances and encounters chat texts and senders can be secret.
  So any public post (#213's raid chat option, #210's reminder) rides on the player's own click,
  and nothing is ever read from chat in an instance without a secret check.
- **`ENCOUNTER_START` and `ENCOUNTER_END` are plain**, but a summoned dungeon boss sent no
  `ENCOUNTER_END`, and the Encounter and Chat restrictions stayed on until the instance was left
  (GlassPearls, 71346). A missing end must never leave one attempt's state running into the next.

What still works is the guild addon's own strength: **each player's client knows what its player
did, and tells the others** by addon message. A player without Parse Partout is then unknown,
never "fine".

## 2. The roadmap

Two tracks. The plugin's features load only in instances; two related features don't belong in
it, because they're used in town.

### Track 1: the plugin (in raids and dungeons)

| Step | Issues | Why here |
|---|---|---|
| 1. The plugin and the repair warning | #194, #195 | The foundation, proved end to end by the smallest feature: one read of the player's own gear, on by default. Needs M0 and M1. |
| 2. The repair bot | #196 | On by default. **Seen, not announced** (the owner, 2026-12-17: Stakeout's way, its Questie integration): each client spots the bot itself, by its NPC id read from a plain creature GUID on a nameplate, the target or the mouseover; nothing sent, and no engineer needs Parse Partout. Needs M6c, in a raid. If M6c shows the GUIDs or the plates aren't there in raids, it falls back to the engineer's own announcement on the group (section 3.5, M6b). |
| 3. The raid tools bar | #206 | Native marks, ready check and countdown: they work for raiders without the addon too. Needs M6 (measured). Marking and targeting start from Stakeout's measurements (its `docs/FOREVER-PROBE.md`, sections 1, 5 and 9, and `range`): `SetRaidTarget` is protected and `TargetUnit` forbidden, so a mark is a secure `/tm` macro on the player's click; `/tm N` toggles and `/tm !N` keeps; a marked unit's index reads back secret. |
| 4. The ready check | #205 (responses), #197, #198 | One hook on the ready check, three views. #205's responses need only M2 and can ship alone if M3 or M4 fail. #197 and #198 need M3 and M4; #198 embeds LibGroupBuffs. #205's preparation details come after #197 and #198. |
| 5. Dungeon and gear | #201, #200 | Independent and local; #201 follows GlassPearls' measured behaviour, #200 needs its generator. Either can move forward whenever a raid step waits for a measurement. |
| 6. Cooldowns and recovery | #199, then #212, #202 | One mechanism: the caster's client announces (M7, measured). Needs M8 and M9; #212 also M10. |
| 7. Healer mana | #204 | Display only (section 1): bars, and a colour or alpha curve for the threshold. Needs M5, which must also show that healers can be told apart. |
| 8. Plans and loot | #209, #210, #211, #213 | The largest: saved plans, revisions over the wire, timed prompts, one loot announcer. Needs M10; #210 also M3; #213 its own loot measurement (M12). |
| 9. Judgement of Wisdom | #203 | Measure only (M11, during the first raid probe). Closing it as not possible is an acceptable outcome. |

### Track 2: outside the plugin

- **#208, raid lockouts before invitations**: in the core invites plugin and the Annuaire, used in
  town before anyone zones in. A real saved raid's identifiers, reset and availability are
  measured in its own issue first.
- **#214, the guild's loot history**: in the guild window; Guild News is measured first.

### Where this differs from the roadmap Codex suggested

- **Healer mana (#204) is not a quick win.** Mana is secret for every unit, in and out of combat:
  no Lua code can find "the healer at 15%", sort the healers or hide the panel when all are full.
  What's left is drawing: bars, and a client-side curve that colours or fades a row below a
  threshold. Blizzard's raid frames already show mana bars. It waits for M5.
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
  plugins share (1, defined once in Parse Partout, bumped only for an incompatible change of the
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

`where` holds `IsInInstance()`'s instance types the feature runs in (`raid`, `party`). It lives
here only: the plugin reads it from the gate, so the two can't disagree.

The gate loads the plugin when, all at once:
1. the module's switch, `raidHelpers` (**on by default**), is on;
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
through `PP.Settings` and calls `Gate.Toggled()`. Radio groups for choices (the project's rule).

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

**`raidsoir`: a raid night, the second account in the raid.**
- **M2** `READY_CHECK`, `READY_CHECK_CONFIRM`, `READY_CHECK_FINISHED` and
  `GetReadyCheckStatus(unit)`: plain or secret, in town and in front of a boss (#205).
- **M3** At that ready check: `ShouldAurasBeSecret()`, the player's own aura read, one group
  member's index walk, `ADDON_RESTRICTION_STATE_CHANGED`'s states, and M4 again (#197, #198,
  #210). A blocked read is unknown; a by-name nil never proves an absence.
- **M5** For each raid member: `UnitGroupRolesAssigned` (GlassRaidFrames saw `DAMAGER` on a
  priest: check it on the raid's known healers), `UnitPowerType`, `UnitPowerMax` (plain or
  secret), and the measured curve technique on raid tokens, out of combat and in combat (#204).
- **M8** An addon message on RAID from the second account, in combat at a boss: delivered or not,
  and its payload readable (#199, #212).
- **M9** A raid member's real death and return in combat: which transitions are seen (`UNIT_DIED`
  and `UnitIsDeadOrGhost` are known to work in a two-person raid, GlassRaidFrames) (#202, #212).
- **M10** `ENCOUNTER_START` and `ENCOUNTER_END` on Forever's raid bosses: fired, their payload, a
  wipe's, and whether one ever goes missing as in GlassPearls' dungeon (#211, #212, #213).
- **M11** The actual Judgement of Wisdom on `boss1` or `target` in combat: identified while
  present, or not. A throwing read or an unusable identity ends it (#203).
- **M12** The loot window after a boss: `LOOT_READY`, `LOOT_OPENED`, the slots' links and
  `GetLootSourceInfo`, on two clients, under the guild's loot mode (#213).

Results with the build go in `docs/FOREVER-PROBE.md`, addon-agnostic ones in the porting guide.

## 6. The PRs

- **PR A**: this plan and the probe's `Raid.lua` (no addon code).
- **PR B**: the plugin, its gate and Options page, and the repair warning (#195), after M0 and M1.
- **PR C**: the repair bot (#196), after M6c: seen by each client, nothing sent. `Comm.Send`'s
  group channels (section 3.5) come with the first feature that needs them: #196 only if M6c
  sends it to its fallback, else #199.
- Then one PR per step of the roadmap, each planned in its own issue once its measurements are in.

## 7. Decided in the review (Codex, round 1)

1. The gate's triggers: `PLAYER_ENTERING_WORLD`, the switches and the combat wait. No polling, no
   zone events, no roster gate; no second read (M0 found the first right).
2. One `PLUGIN_API` for both plugins, each with its own `ns.ok`.
3. The order holds; #205's responses may ship on M2 alone.
