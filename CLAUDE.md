# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Parse Partout is the addon of the owner's guild, **Parse Partout**, for **World of Warcraft:
Forever 1.60.1** (Interface `16001`), written in **Lua 5.1**. It has a single owner (Spotnick)
and uses the same stack and conventions as the sibling Forever addons, above all `..\GlassMail`
(the template for this repo's tooling, tests and CI) and `..\GuildSpy` (guild roster work). When
this file doesn't cover something, check how those handle it before you invent a new idiom.

**Status: v1.18.1** (2027-01-01: what the master looter took first, in the boss's loot, #324, PR #325, not tried in a
raid before the release; the memory audit's fixes, `docs/MEMORY-AUDIT.md`, #327, and the guild club scanned only when due, #93, PR #328).
v1.18.0 (2026-12-31: Quick Join, the friends and guildmates in the game's group finder, its sign-up and its
toast, #171, PRs #318, #319, #320, #321; a real sign-up not tried before the release).
v1.17.0 (2026-12-30: the game's player menu on right-click wherever a guildmate is listed,
`Annuaire.Menu`, #311, PR #312; the directory's « Mon niveau ±5 » filter, #170, PR #313; `!pp info`, #168, PR #314).
v1.16.0 (2026-12-27: the guild's raid progress from Warcraft Logs, the directory's third view, #165, PRs
#298, #299, #301; what a raid boss dropped, shown to the raid, #213, PRs #306, #308; `!pp craft` with a typed name, #304,
PR #305; the bank question in a box of ours, #302, PR #303).
v1.15.0 (2026-12-23: the raid helpers and raid invites off for everyone, turned on in the
« Modules à activer » panel, #291, PRs #292, #295; the Aperçu, the guild and each team at a glance,
#294, PR #296; the settings on the new kit, sixteen pages to ten, #285, PRs #288, #289, #290, #293;
the Real's bosses from GlassPearls' list alone, #286, PR #287).
v1.14.0 (2026-12-22: the flasks on the leader's ready check panel and the leader's choice
of what it checks, #282, PR #283; the ready check panels moved and hidden, #276, PR #277; the
leader's panel waits for the check's real end, #278, PR #279; the Healthstone off by default, #280,
PR #281; an alt's main as they join or leave the guild, PR #275).
v1.13.0 (2026-12-22: the Real left on a dungeon boss, #201, #270, PRs #265, #271; who is
missing the player's buffs at a ready check, #198, PR #266; the leader's ready check panel, #205,
PR #269; the ready check panels' glass at least 95 % opaque).
v1.12.0 (2026-12-21: the player's own consumables at the ready check, #197, PRs
#258, #259; its UX pass, #260, #262, PRs #261, #263: the header, the equipment's warnings, the
look option `Theme.lua`, `/pp conso partout` in dev builds).
v1.11.0 (2026-12-19: the raid tools bar, #206, PRs #228, #230, #232, #244, #246:
marks, ground markers, Ready, Pull, pings and keys; the missing buffs at the ready check, #205,
PRs #249, #250; LibForeverRecipes-1.0 r11, #251, PR #252).
v1.10.0 (2026-12-19: the guild's banks, recorded, shared and shown from anywhere, #189,
PRs #191, #192, #215, #218, #220, #225; the raid and dungeon helpers' plugin and its repair
warning, #194, #195, PRs #216, #219).
v1.9.0 (2026-12-17: the alts recognised and shared, #5, PRs #180 to #183, #186, #188;
a guildmate's main in chat, #63, PR #184).
v1.8.0 (2026-12-17: the guild on the world map, #173, PR #175, its corner badge the
switch, #176, PR #177; the French names of the server-added items, #162, PR #163).
v1.7.1 (2026-12-16: Parse Rouge merged into Parse Vert, six teams, `rouge` a
retired team word, #159, PR #160). v1.7.0 (2026-12-15: `!pp craft` in guild chat, one whispered answer, #90, PR #157;
the crafters' Partager and Shift/Ctrl-click, #136, PR #156; the crafter's zone, #154, PR #155;
an item's name in the other language, the opt-in `ParsePartout_ItemNames` plugin, #151, PR #153).
v1.6.1 (2026-12-15: Parse Vert, the guild's seventh core, #146, PR #147;
LibForeverRecipes-1.0 r9, Blizzard's hotfixed reagents on 217 recipes and 71427's six new
ones, #144, PR #145; GroupesData.lua at 71427, #143, PR #148; the board tooltip's
other-language label, #149, PR #150). v1.6.0 (2026-12-11: the Armory sheet, #134, PRs #135, #137 to #141: a guildmate's
equipment and talents in a drawer beside the Annuaire, from the Armory pack, whose daily build
carries them since 2026-12-11). v1.5.2 (2026-12-10: the crafters' recipes Forever added after 2026-09-29, Enchant
Boots - Speed among them, LibForeverRecipes-1.0 r7, #131, PR #132). v1.5.1 (2026-12-09: a
finished run's "In the group" no longer stays on someone who left, #127, PR #128). v1.5.0 (2026-12-09: the raid invites, #107, a load-on-demand plugin in the same zip,
`ParsePartout_CoreLead`, and its UX pass, #124; Gris and Noir apart in the directory, #117).
v1.4.0 (2026-12-08: Parse Rouge, the guild's sixth core, #114, and the teams in Warcraft
Logs' parse colours, PR #115; the crafters' drawer says what a recipe does and requires (its
description, its station and tools), #112, PR #113; LibForeverRecipes-1.0 r4, #108).
v1.3.1 (2026-12-06: the crafters list's fixes, #92 (an open page no longer redraws
on an unchanged roster read, PR #96), #97 and #99 (a new query starts at the top, the drawer's
held thumb); the deploy ships the libraries at their pins, #101, #103).
v1.3.0 (2026-12-05: the guild crafters, #8, a tab in the profession window; the
Armory pack announced, #36; the race in the Annuaire's tooltip, #73; the board's "Mis à jour il y
a N min", #76, and its opt-in notice when a group is listed, #75; a roster read that changed
nothing no longer rebuilds the directory, #89; LibForeverRecipes-1.0 r2 embedded).
v1.2.0 (2026-12-04: the guild group board, #6, a tab in the game's group finder; the
What's new window, #45; the hello and its newer-version notice, #3; the options in one page per
module, #67; the Armory pack's reader, #36, shipped ahead of the pack and not announced).
v1.1.0 (2026-12-03: the Annuaire's column sort, #43; no error when the guild club is
secret in combat, #46). v1.0.1 (2026-12-02; #37 renamed Parse Vert to Parse Orange). v1.0.0 (#35), the first
release: the **Annuaire** (#18), the guild directory (teams, alts, an officer version check), in
Blizzard's guild window and in our own (`/pp`); the level-60 announcement (#19); mains from the
guild's account count (#27).
`docs/ANNUAIRE.md` holds its rules and in-game checklist. The guild group board (#6) shipped in
v1.2.0: `docs/GROUPES.md` (its probe: `docs/FOREVER-PROBE.md`). Its matching notifications (#66)
and its own button (#64) are on hold until the guild shows it uses the board (the owner,
2026-12-04).
The Armory data pack (#36: professions, recipes and portraits from Battle.net's API, as its own
CurseForge addon, project 1851901, rebuilt daily on the owner's machine) is live: CurseForge
approved it on 2026-12-05, the daily task "Parse Partout Armory" builds and uploads it, and
v1.3.0's notes and the README announce it. **It isn't public: CurseForge's search doesn't find
it**, so every player-facing mention gives its page,
`https://www.curseforge.com/wow/addons/parse-partout-armurerie` (#84). `docs/ARMORY.md` is the reference, and the
`armory-pack` skill the routine (status, removals, the files to delete by hand).
The guild crafters (#8: who in the guild can make an item, our own tab in the profession window,
the Armory pack's recipes) shipped in v1.3.0: `docs/CRAFTERS.md` (the plan, reviewed with Codex to
consensus, and its in-game checklist, section 11). Its recipe data is the shared library
**LibForeverRecipes-1.0** (`..\LibForeverRecipes`, public, r11: build 1.60.1.71542's data with Blizzard's server hotfixes, the 2026-12-19 recipe list, less seven spells that aren't recipes, #251; r9 was 71427's and the 2026-12-15 list, #144; earlier, #86, the
client's own skill levels, #108, each recipe's station and tools, #112, how many items it
makes, `yield`, #121: Parse Partout doesn't read it yet, but Glass House reads the copy we load.
r6 and r7 bring the recipes Forever added after 2026-09-29, such as Enchant Boots - Speed;
r8 and r9 the reagents a server hotfix changed on 217 recipes, 71427's six new recipes and 71
crafted items' required level; r10 four optional fields Parse Partout doesn't read yet (`items`,
`ilearn`, `favor`, `cd`); r11 drops seven spells no profession window lists, the old Basic
Campfire 818 among them).
Guild invite requests (#9) are shelved.
Core invites (#107: a core lead warns, then invites the core's online raiders; raiders invite
or suggest theirs) are a load-on-demand plugin, `ParsePartout_CoreLead`, in the same zip:
`docs/CORE-INVITE.md` (reviewed with Codex to consensus). Measured (PR A, #110), the plugin's
frame (PR B, #119), the core (PR C, #120: `Plugins\CoreLead\CoreInvite.lua`, pure, every client
call injected, `tests\test_core_invite.lua`), then PR D: the Social window's tab and page
(`CoreInviteTab.lua`) and the live wiring (`CoreInviteLive.lua`), `tests\test_core_invite_ui.lua`,
`CoreLeadGate.LIVE` on. Its in-game checklist is the plan's section 14. Then the UX pass (the
plan's section 15): the page and the options renamed Invitations de raid, sections and
variable-height rows, the raider's **Tout inviter** (a quiet run of the same core).
Other guild features come as issues, one at a time.

The name is a pun on *passe-partout* (a master key): the emblem (`docs/images/logo.png`) is a glass
sack tied with a gold ring, a gold key hanging from it. The brand colour is the key's gold,
`|cffe8b03a`.

## Language: French first

**French is the addon's main language; English is supported.** Every player-facing string lives
in `Locale.lua`, written in French first, then in English, under the same key, with the same
format specifiers (`test_locale` checks both). Never put a player-facing literal in another file.

**The rule (the owner, 2026-12-03): everything has its French.** Nothing a player or a guildmate
sees ships without it, and a feature without its French isn't done. That covers:
- in-game text, diagnostics and fallbacks included (#40: a fallback used before `Locale.lua`
  loads is French; a reason recorded while the addon loads is a Locale key, translated when
  `/pp erreurs` shows it);
- the TOC's `Notes-frFR`;
- `README.md` and `README.curseforge.md`;
- `CHANGELOG.md`, and so the GitHub Release notes;
- the issue templates;
- any new addon or page (the Armory data pack, #36).

Failure keys (`prefix`, `member menu`) are identifiers, and the client's own text (Lua errors,
class and zone names) stays as the client gives it.
- `PP.L(key, ...)` returns the current language's text (`string.format` with arguments). A key
  missing in English falls back to the French text, then to the key.
- The language is `ParsePartoutDB.language`: `auto` (the default: a `frFR` client gets French,
  every other locale English), `fr` or `en`. There is **no `frCA` client locale** (Blizzard's
  UI source lists none); players in Québec run `frFR`. The French is ours to write, so it is the
  guild's own: **Canadian (Québec) French wherever it differs from France's, international French
  otherwise** (the owner, 2026-12-03). The client's own text (class, zone, rank names) stays as
  the client gives it.
- **The guild's communications have their own language** (the owner, 2026-12-03, #45):
  `ParsePartoutDB.commLanguage`, `fr` (the default) or `en`, whatever the addon's language.
  `PP.LComm(key, ...)` reads it, as `PP.L` reads the addon's. Today that is the What's new window
  (its notes and its whole frame); a new communication to the guild uses `PP.LComm` too.
- Every slash command has a French and an English name (`aide`/`help`, `langue`/`language`,
  `erreurs`/`failures`), whatever the language. Help lines name the French one in French.
- Windows and the options page re-read their texts on every show and on a language change
  (`Window.Refresh`, `Options.Refresh`).
- The README, CHANGELOG and issue templates are French first, then English.
- Code, comments, commit messages, issues and PRs on GitHub stay in English (the owner's other
  repos do the same), unless the owner asks otherwise.

## Layout

TOC load order: `Libs\LibGlass-1.0\LibGlass-1.0.xml` → `Libs\ChatThrottleLib\ChatThrottleLib.lua`
→ `Libs\LibStub\LibStub.lua` → `Libs\CallbackHandler-1.0\CallbackHandler-1.0.lua` →
`Libs\LibDataBroker-1.1\LibDataBroker-1.1.lua` → `Libs\LibDBIcon-1.0\LibDBIcon-1.0.lua` →
`Libs\LibForeverRecipes-1.0\LibForeverRecipes-1.0.xml` → `Compat.lua` → `Locale.lua` → `Glass.lua` → `Theme.lua` → `Wire.lua` → `Version.lua` → `Directory.lua` →
`Versions.lua` → `Overview.lua` → `Groupes.lua` → `GroupesData.lua` → `ProgressData.lua` → `Progress.lua` → `Hello.lua` → `Ask.lua` → `Share.lua` → `Alts.lua` → `ChatMains.lua` → `Bank.lua` → `BankTabs.lua` → `CraftersData.lua` → `CraftersSlots.lua` → `CraftersNeeds.lua` → `CraftersNames.lua` → `Crafters.lua` → `Roster.lua` → `Armory.lua` → `ArmorySheet.lua` → `Levels.lua` → `CoreLeadGate.lua` → `RaidGate.lua` → `ConsumablesData.lua` → `Consumables.lua` → `ConsumablesOwn.lua` → `ItemNames.lua` → `Accounts.lua` → `Comm.lua` → `ShareLive.lua` → `AltsLive.lua` → `ChatMainsLive.lua` → `BankRecord.lua` → `BankLive.lua` →
`GroupesLive.lua` → `Annuaire.lua` → `OverviewPanel.lua` → `ProgressPanel.lua` → `GuildMapData.lua` → `GuildMap.lua` → `GuildMapLive.lua` → `Drawers.lua` → `Dock.lua` → `ArmoryTalentTree.lua` → `ArmoryDrawer.lua` → `ArmoryDemo.lua` → `Window.lua` → `BankPanel.lua` → `BankDemo.lua` → `BankGuildTab.lua` → `Releases.lua` → `WhatsNew.lua` → `GuildTab.lua` →
`FinderTab.lua` → `SocialTab.lua` → `QuickJoin.lua` → `QuickJoinLive.lua` → `QuickJoinPanel.lua` → `QuickJoinToast.lua` → `QuickJoinDemo.lua` → `GroupesPanel.lua` → `GroupesForm.lua` → `GroupesDemo.lua` → `GroupesNotify.lua` → `GroupesToast.lua` →
`CraftersLive.lua` → `CraftersAsk.lua` → `AskLive.lua` → `CraftersTab.lua` → `CraftersPanel.lua` → `OptionsKit.lua` → `Options.lua` → `Minimap.lua` → `ParsePartout.lua`.

- **`Compat.lua`**: `ParsePartout.API`, the only route to client APIs that moved or may be absent:
  `Print`, `IsSecret`, `ClientBuild`, `RegisterEvents` (reports failures; skips an event the frame already has: the client answers false to a second registration, #82), `Fail(key, err)` (the
  **one** failure recorder, read by `/pp erreurs`; a reason the addon writes is `Text(<Locale
  key>)`, translated when shown by `Reason`; any other error is kept as text when recorded), `SafeFrame`, `AddOnMeta`, `AddOnVersion`,
  `PlayerFullName`, `LevelCap`, `GuildKey`, `RequestRoster`, `LoadAddOn` (loaded and the client's reason, nil on a raise), `SkillLineName`, `RaceName` (#73), `InCombat`, `GuildInfoTextFromClick` (only from
  a click: `HasRestrictions`). A subset of GlassMail's and GuildSpy's.
- **`Locale.lua`**: the strings (`STRINGS.fr`, `STRINGS.en`), `Locale.Current()`, `PP.L`.
- **`Glass.lua`**: `ParsePartout.Glass = LibStub("LibGlass-1.0"):New({ preset = "pearl" })`
  (LibGlass r13's Pearl). Material changes are LibGlass PRs.
- **`Theme.lua`** (#197, `docs/RAID-HELPERS.md` 10.9): the addon's look, one setting (`theme`: `auto`,
  `forever`, `glass`) for every feature that offers two: the game's, or the glass when chosen or when
  Glass UI **itself** is loaded and has us follow (`GlassUI.Suite`, never LibGlass's presence), with its
  tint and accent. Today the ready check's panel; the raid bar and the board's toast are always glass.
- The Annuaire (#18), `docs/ANNUAIRE.md`:
  - pure, loadable alone in tests: **`Wire.lua`** (the `PP1` message format), **`Version.lua`**
    (versions, the Guild Information marker, statuses), **`Directory.lua`** (ranks, the six teams (Parse Rouge merged into Parse Vert, #159; a note's
    `vert` names Parse Vert since #146; v1.0.1 to v1.6.0 read it as Parse Orange), alt links, the model, `Flatten` and its sort by a column, #43; `GUILD_NAME`: the directory works only in Parse Partout,
    `Roster.Home()`), **`Versions.lua`** (the version check's protocol core, every
    client dependency injected), **`Hello.lua`** (#3: `HI <version> <flags>` on GUILD once a
    session, the out-of-date notice (setting `updateNotice`, in `PP.LComm`'s language) and the
    one-answerer rule, the same injected-core pattern; its kill switch is `hello`, and a hello
    queued in ChatThrottleLib is checked again as it leaves (`Comm.Send`'s `still`);
    `docs/ANNUAIRE.md`, "Versions"), **`Groupes.lua`** (#6: the group board's protocol core, the
    same injected-core pattern; `docs/GROUPES.md`), **`GroupesData.lua`** (generated by
    `Tools/groupes_data.py` from the shared client tables: activity id → its English and French
    names and its loading screen when the client ships it, else an icon (`ManifestInterfaceData`);
    never edit it by hand);
  - live: **`Roster.lua`** (the roster read, the complete-roster gate, lookups; #89: a read
    that changed nothing is `same` and keeps its rows and model, one where only presence moved
    patches the model, `Directory.Patch`),
    **`Accounts.lua`** (#27: the guild's account count from `GuildInfo()`'s reply, asked on each
    show and on a join or leave, our reply's two lines hidden by a `CHAT_MSG_SYSTEM` filter, once
    each; the footer's mains = accounts, only while the reply's players are the roster's characters), **`Comm.lua`**
    (the `ParsePartout` prefix through ChatThrottleLib, receiving, the live check, saved reports:
    the transport #3 and #4 will reuse), **`Annuaire.lua`** (the one panel), **`Drawers.lua`**
    (Équipes, Versions), **`GuildTab.lua`** (the side tab in `CommunitiesFrame`, GuildSpy's
    pattern: never write a field of Blizzard's frame. The one exception (#29): ours is always
    second, under the Chat tab (always first), and the Roster tab moves a slot down under ours,
    and back when our tab hides: each of its points keeps its shape and offsets, only the frame it
    hangs from changes (Chat, ours), so a skin's chain keeps its gaps (EllesmereUI, ElvUI); one a
    skin hung elsewhere is never moved, ours then under the lowest side tab (#32, AltStable #607).
    The option `openOnDirectory`
    (#24, off by default) makes the directory the default view: each opening of the window owes
    it, shown a frame after our tab is first there (also when the guild's club arrives after the
    window opened), unless a side tab is clicked first).
- The Aperçu (#294), `docs/APERCU.md`, the directory's second view: **`Overview.lua`** (pure: players by
  class, each team by class, professions by character; `Who`, the characters a count is, from the same
  loops, so a number and its list can't disagree), **`OverviewPanel.lua`** (the table, sized to fit both
  hosts without scrolling). `Annuaire.View`/`ShowView`/`ShowWho`: each window's own view for the session,
  switched by bottom tabs in ours and a menu in the guild window (#165); the list a click opens
  is `Flatten`'s `st.who`, and writes nothing saved. Its switch `overview`, on by default, a display
  option of the Annuaire. Tests: `tests\test_overview.lua`, `tests\test_overview_ui.lua`.
- The raid progress (#165), `docs/PROGRESS-TAB.md`, the directory's third view, from the Armory pack's Warcraft Logs
  data (`docs/PROGRESS.md`): **`Progress.lua`** (pure: `Check`, the shape, `Build`, the cards and rows),
  **`ProgressData.lua`** (the bosses' names, both languages, by Warcraft Logs' id), **`ProgressPanel.lua`** (the drawing; the
  address to copy, in a box of ours, never a `StaticPopup`: its shared pool's taint breaks Quit). `Armory.Progress()` checks its own 30 days. The views are one list,
  `Annuaire.VIEWS` (`{ key, on, label }`), read by `/pp`'s tabs and the guild window's menu; `syncViews`, first in
  `Annuaire.Refresh`, drops one that is gone. A new view is one more entry. `Media\WarcraftLogs.tga` is Warcraft Logs'
  emblem: never tint, crop or recolour it. Its switch `progress`, under `armory`, on by default. Tests: `tests\test_progress.lua`,
  `tests\test_progress_ui.lua`.
- The group board (#6), `docs/GROUPES.md`: **`GroupesLive.lua`** (builds the core on the client:
  its dependencies, the board's `Comm.On`, group events, the tick, the kill switch `groupBoard`
  and its drain; `Source()` is what the panel draws, the live board or the demo's; a new
  applicant's chat line with its `[Voir]` link (`EventRegistry`'s `SetItemRef`) and sound, under
  `groupChat` and `groupSound`; the count of what is new, `Recount` and `OnCount`, live only,
  marked seen by the panel only for rows its viewport shows),
  **`FinderTab.lua`** (our side tab, page and HIGH band on `LFGParentFrame`: GuildTab's rule, no
  field of Blizzard's frame written; every native selection, through the global
  `PanelTemplates_SetTab`, hides ours; `Open()` for the Annuaire's Groupes button and
  `/pp groupes`), **`GroupesPanel.lua`** (the board: filters, the list, rows that never move under
  the pointer, the footer), **`GroupesForm.lua`** (Publier une annonce, Me rendre disponible;
  `Letters` counts characters as the client does, never cutting inside one: the guild's French
  has accents everywhere), **`GroupesDemo.lua`** (`/pp demo`, dev builds: a real core fed
  invented guildmates, nothing sent or invited), **`GroupesNotify.lua`** (#75: "a group was
  listed", a chat line and a toast, each opt-in, from the core's observed `id` watermark: GUILD
  and fresh only, told after the board's redraw while the count holds it, the ranks not muted,
  one a minute merged, held in combat and loading screens), **`GroupesToast.lua`** (its toast:
  LibGlass's Pearl tinted by team, the Armory portrait or the emblem; a click opens the row, a
  click elsewhere closes it, `GLOBAL_MOUSE_DOWN` with `GetMouseFoci`).
- **`SocialTab.lua`** (#171, `docs/QUICK-JOIN.md` section 3): the host of our side tabs on `SocialUIFrame`, under Blizzard's
  pooled ones: `SocialTab.Add{ key, order, icon, tip, build, shown, draw }`, one page of ours at a time, FinderTab's rule.
  Quick Join's is order 1, the raid invites' 2. Tests: `tests\test_social_tab.lua`.
- **Quick Join (#171), `docs/QUICK-JOIN.md`:** the friends and guildmates listed in the game's group finder, from the client's
  own data (`C_SocialQueue`), no search and no message of ours, as Retail's. **`QuickJoin.lua`** (pure: the rows, what a secret
  does, whom a request goes through, the checks at a click), **`QuickJoinLive.lua`** (the reads and events, only while the
  Social window shows; « S'inscrire » is `RequestInviteFromUnit` on a name bound to its GUID, once a minute per group; steps
  aside if Blizzard turns its own on), **`QuickJoinPanel.lua`** (the page), **`QuickJoinDemo.lua`** (`/pp demo rejoindre`, dev
  builds). `/pp rejoindre`; its switch `quickJoin`, on by default, on the page « Groupes »; its state in `/pp erreurs`. **`QuickJoinToast.lua`** (someone
  just got listed: Retail's toast, laid over the game's social button (`QuickJoinToastButton`) above the chat while it shows; `QJ.Step` says what is new; with it on, the events are followed all the time):
  `quickJoinToast` has **no default**, nil is « not asked yet » and the page's band asks once; `quickJoinSound`. Tests: `tests\test_quick_join.lua`, `tests\test_quick_join_ui.lua`.
- The guild crafters (#8), `docs/CRAFTERS.md`: **`Crafters.lua`** (the core, pure, every client
  dependency injected: the index, flat lists spell → Armory id, skill; the catalogue, one row per
  item a recipe makes and one per enchantment; an item's crafters as people, with their presence:
  online, on an alt, unknown, offline; the list's search, filters and column sort; a cache rebuilt
  when the pack table or the library's revision changes), **`CraftersData.lua`** (the auction
  house's tree as data, in the source's Enum member names; `test_crafters_data` compares it with
  `Blizzard_AuctionData.lua` when the `wow-ui-source` clone is there), **`CraftersSlots.lua`** (generated by `Tools/crafters_slots.py` from the client's
  `SpellEquippedItems`: the slot each enchantment goes on, the Enchantements' sub-categories;
  never edit it by hand), **`CraftersNeeds.lua`** (#112, generated by `Tools/crafters_needs.py`
  from the client's `SpellFocusObject` and `TotemCategory` in enUS and frFR: the names of the
  stations and tools the recipes need, for the drawer's Requiert line; never edit it by hand). The recipes are the embedded
  **`Libs\LibForeverRecipes-1.0`** (gitignored, `.pkgmeta` `tag: r11`; tests read
  `$env:LIBFOREVERRECIPES`, else `..\LibForeverRecipes`; the deploy takes it at the pin, #101).
  On the client:
  **`CraftersLive.lua`** (the core fed: the library as `Live.LIB`, each item placed in the tree by
  `GetItemInfoInstant` and `CraftersData.EQUIP`, names asked for in batches of `MAX_PENDING`, a
  timeout retiring one; every pack read through `Armory.Data`, an expiry timer at built + TTL + 1;
  presence from `Roster.ByGuid`, links from the model; counts kept until the roster or the pack changes, by `Crafters.Counter`, never `People` for a list; the kill
  switch `crafters`, which releases everything), **`CraftersTab.lua`** (our side tab, page and
  drawer on `ProfessionsFrame`, FinderTab's rule: no field of Blizzard's frame written; the page
  one level above Blizzard's pages and another addon's (WhatsTraining's), under the
  `PortraitContainer`; WhatsTraining's page closed through its API, version 2, as ours shows,
  and ours closed by its `CraftingPageShown` (#193; the TOC's `OptionalDeps`); covers over the HIGH rank bars, the page's content a HIGH frame above them; every native path closes it; the drawer
  opens on a pick and slides out of the window's edge, the side tabs riding its outer edge
  (AltStable's Carry), unless another addon's drawer holds them; the background leaves the
  portrait's corner alone), **`CraftersPanel.lua`** (the page and the drawer, on the owner's mockup in
  the auction house's own atlases: categories, search, profession and filter menus, sortable
  columns, the drawer's materials and people with Chuchoter and Masquer hors ligne; favourites
  by right-click, `craftersFavorites`; #136: Partager puts `Crafters.Line`, who can make it, into the chat
  box (`API.ShareToChat`, never `InsertLink`), Shift and Ctrl link or dress up a row or the
  drawer's icon (`Panel.Modified`); `docs/CRAFTERS-CHAT.md`).
- **The `!pp` commands (#90), `docs/CRAFTERS-CHAT.md` sections 4, 5 and 7b:** a guildmate types
  `!pp craft [item]` (or `!pp artisan`) in guild chat and ONE Parse Partout client whispers who
  can make it. **`Ask.lua`** (pure, every client call injected: `Ask.Parse`, the hashed delay,
  the `PA` claim on GUILD, the 3.1 s window from the first claim, the asker or else the lowest
  GUID wins, an unresolved claimant or unknown protocol makes a client yield, 62 s of claims
  and holdoff, 6 answers a minute, whispers 0.2 s apart; `tests\test_ask.lua` simulates
  several clients), **`CraftersAsk.lua`** (the first command: `Key`, the link's catalogue key, else `Typed`, a
  full name in French or English, looked up in **`CraftersNames.lua`** (generated by `Tools/crafters_names.py [--check]`; never edit
  it by hand; `docs/CRAFTERS-CHAT.md` 4.3);
  its `prepare` loads the pack; the answer is `Crafters.Line`), **`AskLive.lua`** (the client:
  `CHAT_MSG_GUILD` registered only while a command listens, `Comm.KEEP_ECHO` lets `PA`'s echo
  through, `API.Whisper`). The guarantee is bounded: one answer as long as claims arrive
  within 1.5 s (the plan's 5.1). Nothing is ever written to guild chat. Its switch
  `craftersAnswer`, on by default, under `crafters`. `!pp info` (#168) is another command
  on the same core, its switch `infoAnswer`.
- **The shared records (#5, `docs/ALTS.md` section 4), the transport later guild features
  reuse:** **`Share.lua`** (pure, every client call injected, `tests\test_share.lua` simulates
  several clients): per topic (a two-capital wire kind; its rules stay the feature's), each
  client publishes its own record and keeps each guildmate's newest one, first-hand only, keyed
  by GUID; newest rev wins, equal revs the lower text; a departure on a complete read keeps a
  rev floor; at most 3 lines and 765 bytes a record; `AQ <topic>` asks, one coalesced answer
  per client after a 10 min cooldown; everything on GUILD at BULK, checked again as it leaves
  (the topic's rev included), nothing sent or handled in combat or a loading screen (lines held,
  200 at most). **`ShareLive.lua`** builds it on the client, at load; a feature registers its
  topic with `ShareLive.Topic(spec)` (`saved`: its `ParsePartoutDB` key) and owns its switch.
  `Comm.Send` takes a priority, and a ChatThrottleLib whose queue isn't v32's is never handed a
  message: Comm's own pacer sends, one line per 0.5 s, each checked as it leaves
  (`tests\test_ctl.lua`).
- **The alts (#5), `docs/ALTS.md`:** each account's household, decided from its own evidence, and
  shared as an AL record on the shared records. **`Alts.lua`** (pure: `altsMine`'s rules, the
  sources `account`, `altstable`, `bnet`, `altown` and `via`, exclusion and revocation; the claim,
  `d` for this WoW account, `i` for another; the resolution into households, pairwise mutual
  cliques, and their mains), **`AltsLive.lua`** (the evidence: the logged-in character and
  `craftersOwn`, AltStable's kind (`API.AltStableKind`), Battle.net (`API.BnetMatch`, online only),
  a direct character's claim; checked on complete roster reads, friend events and 1/3/10/20 min
  after login, never in combat; `Live.Households()`, `Live.OnChange`). Its switch `alts`, on by
  default: off, one withdrawal per character that published. PR C2: the directory merges them
  (`Directory.Build(rows, links)`, `AltsLive.Links()`: a household's characters locked before the
  notes; the person's section and rank from its highest-ranked character, `p.lead`; listed in
  each team one of its characters names, `p.teamChar`; leadership only from a leader's own note,
  `c.leads`), `Roster.Relink()` rebuilds only when the households' signature changes, never in
  combat; raid invites anchor on the team's character, key a household by its lowest GUID and
  keep ticks and pending invites per GUID; an excluded character is never the player's
  (`CraftersLive.MineChar`); the tooltip's « Lien confirmé par l'addon ». PR D: the Options page
  **Alts et discussion** (#285; the switch, and last on the page the player's characters from `Live.Characters()`: source, state
  « détecté »/« confirmé », the main's round button with « Automatique », « Pas à moi » and
  « Annuler »), `/pp erreurs`' line (`Live.StateText()`).
  Tests: `tests\test_alts_core.lua`, and households in `test_directory`, `test_core_invite*`.
- **Mains in chat (#63, step E of #5), `docs/MAINS-IN-CHAT.md`:** a guildmate's main after their
  name when they speak on an alt, `[Ombrelune Vaillefer (Garance)]`. **`ChatMains.lua`** (pure:
  `MainOf`, sure links only: an addon household or an explicit note, never a guess, an unlinked
  root or the player; the formats `first`, `full`, `short`; the presence lines' patterns from the
  client's `ERR_FRIEND_ONLINE_SS`/`ERR_FRIEND_OFFLINE_S`), **`ChatMainsLive.lua`** (Blizzard's
  `ChatFrameUtil.AddSenderNameFilter` on an explicit list of chat events, GlassChat's Levels
  route, and a `CHAT_MSG_SYSTEM` message filter for the presence lines, never in a dedicated
  whisper window; both only on a complete newest read, added while the switch is on, removed
  when off). Its switch `chatMains`, **off by default**, its panel on the page « Alts et discussion » with
  `chatMainsWhere`, `chatMainsPresence`, `chatMainsFormat` and a preview. Tests:
  `tests\test_chat_mains.lua` (the stub's two registries, Blizzard-shaped, in `wow_stubs.lua`).
- **The banks (#189), `docs/CORE-BANK.md`:** a core's bank guild and Parse Partout's own guild
  bank, recorded, then (PR C) shared, then (PR D, after a trial) shown from anywhere. PR B, the
  recording: **`Bank.lua`** (pure: `DEFAULT_GUILD`, each core's own name; the `BG` record, a
  name percent-encoded, `-` for an explicit clear; `AuthorOf`, who may name a core's bank guild:
  a leader rank of its own and its team from its own note, never through a note link (F14);
  `Resolve`, the newest author's choice per team, else the default, Parse Partout and a guild two
  teams name refused; `ItemKey`, `StoreKey`, `Replaces`), **`BankRecord.lua`** (the `BG` topic
  on the shared records with Share's `ask` flag, a member who leads nothing still asks; the
  resolution saved account-wide as `bankSources`, at home with a complete directory, the only
  thing a bank alt in another guild reads; the consent question (`Annuaire.Box`, never a `StaticPopup`: #302), once per account, bound to the
  guild and its core, `bankConsent`; the recorder at the vault, out of combat: one viewable tab
  only (more records nothing until the two-tab probe run, FOREVER-PROBE.md B2), read once the
  window's own updates settle, an incomplete read tried again, an empty read never over one with
  items; `ParsePartoutDB.banks`, nothing sent). Its switch `bank`, on by default, its page
  « Banques » (the switch, the lead's field, the consents, the rank rule). PR C, the sharing:
  `Bank.lua`'s snapshot on the wire (`Payload`, `Identity`, `Chunks`, `Newer`, `ParseEntry`)
  and `MaySee` (the guild's bank to the same rank, a core's to its leads and raiders, never by a
  guessed link); **`BankLive.lua`** (the `BK` topic, the identities held; the background pull, a
  60-300 s delay, one pull every 10 min, never in combat, a loading screen, a raid or a
  battleground, `BQ` whispered to one holder at a time, the `BD` lines checked whole; the answer,
  to an asker our own directory allows, one per asker a minute, 4 a minute, 2 at once, each line
  checked as it leaves; `/pp banque texte` as text, its counters in `/pp erreurs`). PR D1, the
  window (section 7): **`BankTabs.lua`** (pure: AltStable's Warband tabs, the categories by
  classID, the fixed tabs and « Autre », `Distribute`, `Pages`, `RepairSelection`,
  `CombinedWindow`; `Entries`, `Match` through `Directory.Lower`, `ItemString`, a suffix as a
  bonus ID), **`BankPanel.lua`** (`ParsePartoutBank`, dressed as the game's guild bank,
  `Blizzard_GuildBankUI`'s textures and numbers: the crest (the live tabard on the player's own
  guild's bank, else our emblem on the default cloth), the plate, the slot columns, the side
  tabs as the rail, Un onglet and Côte à côte, the search dims, the money bar, one bottom tab per bank;
  everything from `BankLive.Banks()` on each redraw, never a copy; a cell's tooltip keyed by bank
  and item; Shift/Ctrl only with the client's full link; closed in combat and loading screens,
  never opened then), **`BankDemo.lua`** (`/pp demo banque`, dev builds); PR D2,
  **`BankGuildTab.lua`** (7.7: our side tab on the game's `GuildBankFrame`, drawn as its own
  tabs, under the lowest shown `GuildBankTab<n>` and kept there by its own throttled `OnUpdate`,
  HookScript only; on Parse Partout's vault or a core's bank guild's; its click opens the window
  on that vault's bank, `Panel.Open(key, true)`, that bank or its empty state, never another,
  docked beside the vault, `Panel.DockBeside`, never saved, undocked when it hides or is dragged;
  the vault closing closes a docked window); in BankLive,
  `Live.Banks()` (the window's and the text's one list), `Live.Want(key)` (the bank shown,
  pulled at once unless a pull runs or started in the last `WANT_GAP` s), `Live.OnChange`;
  `/pp banque` opens it, the Annuaire's « Banque » button too. Tests: `tests\test_bank.lua`,
  `tests\test_bank_record.lua` (the guild bank stubs in `wow_stubs.lua`),
  `tests\test_bank_live.lua`, `tests\test_bank_tabs.lua`, `tests\test_bank_panel.lua`,
  `tests\test_bank_guildtab.lua`.
- **`Levels.lua`** (#19): a guildmate reaching the level cap, in the player's chat with GuildSpy's
  fanfare (`PlaySound(888, "SFX")`), from the difference between two complete roster reads
  (`Roster.CompleteRows`): never the session's first read, so never back-dated. The line and the
  sound are two settings (`capChat`, `capSound`). Silent whenever GuildSpy is loaded
  (`API.AddOnLoaded`, checked when it would speak). A level gained fires no roster event, nor may
  the request, so it asks for the roster every 60 s and reads it 5 s later (GuildSpy's poll),
  also with both announcements off, to keep the levels current; not with GuildSpy loaded.
- **The core leads' plugin (#107), `docs/CORE-INVITE.md`:** a load-on-demand addon,
  `ParsePartout_CoreLead`, from **`Plugins\CoreLead\`** (`Contract.lua`, `CoreInvite.lua` the
  core, `CoreInviteLive.lua` the client's side, `CoreInviteTab.lua` the page on
  `SocialUIFrame`, its tab through `SocialTab.lua`, `CoreLead.lua`; its own TOC; `.pkgmeta`'s
  `move-folders` makes it a second folder in the same zip, the deploy copies it as one, and CI's
  package check lists its files and both TOCs' versions). Its settings and strings are Parse
  Partout's. **`CoreLeadGate.lua`** loads it: `PP.PLUGIN_API`, the start gate (`coreInvite` on,
  `Roster.Home()`, a complete read, the player's own row a leader rank, "lead", or the raider rank
  with a team, "raider"), out of combat, once (a refusal goes to `/pp erreurs`, never retried),
  then `PP.CoreLead.Refresh()` on every roster notification and switch change. The plugin's first
  file, `Contract.lua`, sets `ns.ok` only when the API matches; **every other plugin file starts
  `if not ns.ok then return end`**. `CoreLeadGate.LIVE` (on since PR D) offers it in a release;
  off, only a dev build would. `/pp meneur` (`/pp lead`) opens the page when the plugin has a
  mode, else says where it stands, as `/pp erreurs` does; in a dev build `/pp meneur essai meneur | raider
  <équipe> | non` makes the logged-in character that mode whatever its rank, for the session
  (the owner's characters aren't all leaders). The gate never loads while a roster event's read
  is queued (`Roster.Pending()`, Codex on #119).
- **The raid and dungeon helpers (#194), `docs/RAID-HELPERS.md`:** a third load-on-demand
  addon in the same zip, `ParsePartout_Raid`, from **`Plugins\Raid\`** (`Contract.lua`, as
  CoreLead's; `Raid.lua` the framework: `ns.Feature{ key, Enable(ctx), Disable }`,
  `PP.Raid.Refresh()` enables, disables, or both on a context change (raid A to raid B), each
  call pcall'd, an activation number per feature (`ns.Current`) for anything delayed, and
  `PP.Raid.Apply(key)` for a feature's finer setting or the language (`Gate.Apply`);
  `Repair.lua` and `RepairLive.lua`, the repair warning #195: one scan of the equipped
  durability per raid entry, strictly below `raidRepairThreshold` (25/50/75), our own large
  line, a chat line and the raid warning's sound, waiting for the end of combat;
  `BuffsData.lua` (generated by `Tools/raid_buffs.py [--check]` from SpellName, SpellEffect and
  the item tables: each class buff's ids by exact name, the combat food buffs; never edit it by
  hand), `Report.lua` (pure: the members read, who is missing what, the lines) and
  `ReportLive.lua`, the missing buffs in group chat #205 (docs/RAID-HELPERS.md section 9): at
  `READY_CHECK` on the player's own check and from the bar's « Buffs », leader or assistant,
  out of combat, a home group, RAID or PARTY through `API.GroupChat` (the chat lockdown before
  each line), in the addon's language (`PP.L`, the client's by default); its switch `raidReadyReport`, off by default;
  `Tools.lua` (pure) and `ToolsLive.lua`, the raid tools bar #206, `raidTools` **off by
  default**: the eight marks, « Effacer », « Suivante » (skull, cross, moon, square) as
  Blizzard's secure `raidtarget` action, « Appel » and « Pull » (`C_PartyInfo`), the game's
  pings (#234, `raidToolsPings`, off by default: a plain click shows #236's full-screen click
  layer, `/ping [@cursor]`, by a wrapped snippet; the modifier click, #240's
  `raidToolsPingModifier` (Shift) and `raidToolsPingInvert`, the secure
  `/ping [@target,exists] <n>` macro; with no target, `raidToolsPingNoTarget`: the layer, the
  player or nothing), each button's key in its corner (#238,
  `raidToolsKeybinds`), and Parse Partout's own keys for Suivante, Appel and Pull (#239: the
  root `Bindings.xml`, not in the TOC, `PP.RaidKey`, Suivante's an override click) and each
  mark (#241: the marks' and Suivante's keys click hidden `/tm [@mouseover,exists][] <n>`
  buttons), a mark's left click Blizzard's `raidtarget` `toggle` and its right click its ground
  marker (#242, `raidToolsGround`: the `worldmarker` `toggle` action, the client's own
  placement, `Tools.GROUND`, a gold line while it's down), shown by an
  `[@raid1,exists]`/`[@party1,exists]` driver in the content ticked (`raidToolsRaid`,
  `raidToolsDungeon`, `raidToolsWorld`, #229; in a party anyone marks), dimmed and greyed only
  without leader or assistant, never for
  combat; one `reconcile` changes the protected side, out of combat or at its end (Disable,
  Apply, a drag's stop); its place `raidToolsPos`). **`RaidGate.lua`**
  loads it: `Gate.FEATURES` (each feature's key, setting and instance types, a type's value
  `true` or the setting that chooses it, which the plugin reads), the switch `raidHelpers` on, a feature on and running in `IsInInstance`'s type,
  out of combat (the lockdown OR `UnitAffectingCombat("player")`: after a `/reload` in combat the
  lockdown reads false at the world entry, raidseul run #816), at every
  `PLAYER_ENTERING_WORLD` and switch change; a refusal recorded once, never retried;
  `Gate.Context()`, `Gate.Runs(key, kind)`, `StateText()` for `/pp erreurs`. Options page
  « Raid et donjons ». Tests: `tests\test_raid.lua`, `tests\test_raid_tools.lua`. Measured: the
  probe's `raidseul` (FOREVER-PROBE.md), its passive repair bot watcher (M6c, #196), and
  `outils` (M13, run #844, the bar's secure buttons and permissions).
- **The player's own consumables at a ready check (#197), `docs/RAID-HELPERS.md` section 10:** a
  private row of icons above the game's window: what runs, what waits in the bags, what's missing.
  **`ConsumablesData.lua`** (generated by `Tools/raid_consumables.py [--check]` from
  `Tools/consumable_guides.json`, Wowhead's 28 guides read by hand, Apotheca's items at a pinned
  commit and the client tables; never edit it by hand; the **`consumable-guides`** skill refreshes
  the guides), **`Consumables.lua`** (pure: `Lines`, `Specs` from the talents, `Tiles` and their
  states, unknown always beating missing), **`ConsumablesOwn.lua`** (the character's settings,
  `ParsePartoutDB.raidConsumables[guid]`, only what differs from the defaults; **on by default for a raider
  and above**, by the character's own rank, off for the others; both specs' lists on the page;
  the item names), and in the raid plugin **`ConsumablesRow.lua`** (the drawing),
  **`ConsumablesHead.lua`** (pure: the panel's header and the equipment's warnings, 10.9), **`BiomeData.lua`**
  (generated by `Tools/biome_data.py [--check]`: each instance's biomes and the biome gear; never edit it by hand),
  **`ConsumablesLive.lua`** (the row at `READY_CHECK`, nothing else registered while it's down) and
  **`ConsumablesDemo.lua`** (`/pp demo conso`, dev builds: every class and spec, invented reads,
  nothing saved); `/pp conso partout` (dev builds, the session only) shows it at a real check outside an
  instance. In `RaidGate.lua` its `setting` and its dungeon and world choices are functions. Tests:
  `tests\test_raid_consumables.lua`, `tests\test_raid_consumables_head.lua`, `tests\test_raid_consumables_live.lua`,
  `tests\test_theme.lua`.
- **The Real left on a dungeon boss (#201), `docs/RAID-HELPERS.md` section 11:** the currency's icon
  glowing at the top of the screen from the fight's end until the Real is looted. In the raid plugin,
  dungeons only: **`RealData.lua`** (generated by `Tools/real_bosses.py [--check]` from GlassPearls'
  list at a pinned commit; never edit it by hand), **`Real.lua`** (pure: what waits, what ends it, a
  cleared loot row paired with a gain, `tests\test_raid_real.lua`), **`RealLive.lua`** (the icon in the
  game's proc glow, the chat line and the sound; the icon alone while GlassPearls' own reminder is
  on). Per character in `ParsePartoutDB.raidReals[guid]`. Its switch `raidReal`, on by default;
  `/pp demo real` (dev builds).
- **The boss's loot (#213), `docs/RAID-HELPERS.md` section 14:** in a raid, what a boss dropped, on every client that
  has the plugin, from whoever opened the corpse; no election, a merge by the larger count per corpse and item. In the raid
  plugin: **`BossData.lua`** (generated by `Tools/boss_npcs.py` from public logs through `wcl.py`: each encounter's NPC ids,
  boss or add; never edit it by hand), **`Loot.lua`** (pure: whose loot a corpse is, the merge, the `BL` and `BP` messages, what isn't
  posted yet), **`LootPanel.lua`** (the drawing), **`LootLive.lua`** (the loot events, RAID/PARTY messages through `Comm.Send`, which
  checks the group there instead of the guild, the button: the only thing that writes in chat), **`LootDemo.lua`**
  (`/pp demo butin`, dev builds). `/pp butin` shows the newest list; `/pp butin partout` (dev builds, the session only) adds
  dungeons. Nothing is saved. Its switch `raidLoot`, on by default. Tests: `tests\test_raid_loot.lua`.
- **Who is missing the player's buffs (#198), `docs/RAID-HELPERS.md` section 12:** at a ready check in
  a raid or dungeon, a private panel for priests, druids, mages and paladins. In the raid plugin:
  **`MyBuffs.lua`** (pure: the learned buffs, who is missing, running out or unknown),
  **`MyBuffsPanel.lua`** (the drawing, in the consumables panel's dress), **`MyBuffsLive.lua`** (one
  throttled refresh per check; `Place()`, the one placement around the game's window and the
  consumables' panel, which calls it too), **`MyBuffsDemo.lua`** (`/pp demo buffs`, dev builds). The
  members come from `Report.Read` with `ReportLive.READS`; LibGroupBuffs isn't embedded. Its switch
  `raidMyBuffs`, off by default; `Gate.CanBuff()` keeps it from loading for the other classes.
  Tests: `tests\test_raid_mybuffs.lua`.
- **The leader's ready check panel (#205), `docs/RAID-HELPERS.md` section 13:** in a raid instance only,
  for whoever may start a check: each member's answer beside what they lack, then the frozen result. In
  the raid plugin: **`Lead.lua`** (pure: the answers by GUID, from `GetReadyCheckStatus` alone; who needs
  attention), **`LeadPanel.lua`** (the drawing, dragged, `raidLeadPos`), **`LeadLive.lua`** (the check's
  life: one end rule, `preempted` never read), **`LeadDemo.lua`** (`/pp demo appel`, dev builds). The
  missing buffs are the chat report's own rules (`Report.Checks`, `Report.Lacks`). `/pp appel` shows the
  last result. No button starts a check: with the chat report on, it would post. Its switch
  `raidLeadPanel`, off by default. Tests: `tests\test_raid_lead.lua`.
- **The guild on the world map (#173), `docs/GUILD-MAP.md`:** how many guildmates are online in
  each zone, from the roster's zone text alone (never a position; nothing sent). **`GuildMap.lua`**
  (the core, pure: places, a bubble per direct child of the map shown, the corner badge),
  **`GuildMapData.lua`** (generated by `Tools/guild_map_data.py` from UiMap and UiMapAssignment,
  `--check`; never edit it by hand: zone map → area id, as 11 French map names aren't the roster's
  zone names, so the client names the area), **`GuildMapLive.lua`** (frames of ours on
  `WorldMapFrame`'s canvas, no Blizzard field written, method hooked or pin acquired; a watcher's
  `OnUpdate` sees the map change, resize and zoom, and shows the bubbles' tooltips, which take no
  mouse). Its switch `guildMap`, and under it `guildMapShown`, the tick in the map's own filter menu
  (`Menu.ModifyMenu`, once a session), which a click on the corner badge also flips (#176: hidden,
  the badge stays, greyed out). Nothing with the gamepad UI.
- **The item names (#151), `docs/ITEM-NAMES.md`:** an item's name in the other language, a grey
  line in its tooltip (« En anglais : … » on a frFR client, "In French: …" on any other).
  The names are a second load-on-demand addon in the same zip, `ParsePartout_ItemNames`, from
  **`Plugins\ItemNames\`**: pure data, `en.lua` and `fr.lua`, each guarded by `GetLocale()` so
  only the other language's table is built, both generated by **`Tools\item_names.py`** from
  ItemSparse, enUS and frFR, each with the server's hotfixes from a client run in that
  language (#162; wow-dev-tools#163) (every name: the line is skipped when
  the client shows that name; never edit them by hand; `--check`).
  **`ItemNames.lua`** loads it at PLAYER_LOGIN or when turned on, checks its `FORMAT`/`LANG`,
  installs one `TooltipDataProcessor` Item post-call (once a session: the client can't remove
  one), and `PP.ItemNames.Other(id)` is the reusable lookup (a later search can use it). Its
  switch `itemNames` is **off by default** (opt-in), its own panel on the page « Artisans et objets »; off is inert, the
  loaded table stays (the client can't unload an addon). A refusal is recorded once, never
  retried; `/pp erreurs` says its state. Works outside the guild too: it reads and sends nothing.
- **`Dock.lua`** (#134): a drawer sliding out of a window's edge, what the crafters' drawer and
  the Armory sheet's share: its clip frame, a `DefaultPanelTemplate` panel with its background
  and close button, the slide, and the carry (`Dock.Carry`/`GiveBack`: whatever hangs beside a
  window's right edge, its side tabs, rides the drawer's outer edge, put back when it shuts,
  AltStable's Carry). Where it hangs stays each host's.
- **`ArmoryDrawer.lua`** (#134, the Armory sheet's drawer, on `Dock`): a left click on an
  Annuaire row shows the character the row shows (a person's row, the main; an alt's, the alt),
  the same row closes it, another switches; the chevron (`row.fold`) folds instead. Its look
  follows the owner's screenshots and Astra's review (2026-12-11): "Armurerie" in the title
  bar; the header in three lines, the name, "Niveau 30 Troll Voleur" (level, race, class:
  `InfoLine`, wrapping once) and "Membre · Orange" (the rank muted, the team led or raided in:
  `GuildLine`), every row under it placed from its height and none left empty (`Layout`); the
  group switch "1 · Givre" / "2 · Feu" after each group's primary tree
  (`GroupLabel`; only for the groups supplied), the one viewed edged in gold, the active one
  checked; three tree buttons sharing their row by their names' widths, with a summary
  tooltip, the shown one edged in gold; the
  equipment by section at the roster's text size, with the game's slim scroll bar
  (CraftersLive's item loading: asked once, redrawn on the next frame with a token); the
  footer "Mis à jour il y a 14 h" once when both snapshots say the same (`DateLine`), each on
  hover. On the window's right edge, the guild window's side tabs riding
  its outer edge as on the crafters' drawer (the owner, 2026-12-11); the left edge when the
  drawer and the tabs (`GuildTab.TabsRight`) would leave the screen, the tabs then left alone.
  Open, it checks its window's place every `WATCH` s and turns side when that changes. One
  drawer at a time with Équipes and Versions (`Drawers.Close(true)`, which also ends one
  sliding in). Its switch
  `armorySheet`, under `armory`; on only with a pack (`Drawer.On()`), else rows fold as before.
  Closed with the panel, a remount, either switch, the member leaving, the pack expiring. On only
  when the pack carries the sheet (`HasSheet`). Its in-game checklist: `docs/ARMORY-SHEET.md`.
  A tree button shows its tree in the body (`ShowTree`, « Équipement » back); a talent's tooltip
  is the client's text at its rank (`C_TooltipInfo.GetTraitEntry`; an unlearned one at rank 1),
  the name and rank alone until the text has loaded. Switching keeps the tree for the same class,
  else the primary tree; reopening starts on the equipment.
  **`ArmoryTalentTree.lua`**: the tree renderer, Classic's art (`Interface\TalentFrame`), the
  grid spread over its parent (`Tree.Layout`: icons 24 to 40 px, each rank "4/5" on a badge),
  the background's painted 296 x 332 stretched over all of it,
  laid out again on every size change; it knows nothing of Parse Partout (its tooltip
  injected), so AltStable can take it as is.
  **`ArmoryDemo.lua`**: `/pp demo armurerie [1-5]` (dev builds), invented people in real
  client items, their talents laid on the installed pack's trees.
- **`Window.lua`**: the standalone window (`ParsePartoutWindow`), a native `PortraitFrameTemplate`
  (a plain fallback when the template is missing), movable, its place saved, closed by Esc
  (`UISpecialFrames`). It hosts the Annuaire's panel; the guild tab borrows the same panel.
- **`WhatsNew.lua`** (#45): the Nouveautés / What's new window, once after an update (never a
  fresh install, a downgrade or `dev`; a `deploy.ps1 -Version` build opens it but never writes
  `notesSeen`, so testing can't hide a release's notes), in the communications' language (`PP.LComm`), at a quiet moment: 5 s after the last loading screen, out
  of combat, in Parse Partout. `ParsePartoutDB.notesSeen` is the newest version whose notes the
  account has had, written only when the window opens; the setting `whatsNew` (its "Ne plus
  afficher"). Its notes are **`Releases.lua`**, generated from `CHANGELOG.md` by
  `Tools\releases.lua`: **run `lua Tools\releases.lua` after every changelog edit**
  (`test_whatsnew` fails while they disagree). AtlasLoot Continued's changelog window (GPL v2:
  its behaviour only, never its code) was the model for the delay and the length.
- **`OptionsKit.lua`** (#285, `docs/OPTIONS.md`): the settings pages' widgets, adapted from Buffy's
  `Family/Settings.lua` (not its pinned copy): `Kit.Page` (the header, a body that scrolls), `Kit.Panel` (a
  titled box), `Kit.Split` (two columns, one when narrow) and the rows `Check`, `Grid`, `Dropdown`, `Slider`, `Buttons`, `Text`, placed from measured heights. A
  setting's explanation is its `tip` (a tooltip, greyed out or not); `note` is a line that stays
  visible: what others see or receive, why something is greyed out. A dropdown's menu is never rebuilt
  while it is open. Every page is on it. Tests: `tests\test_options.lua`.
- **`Options.lua`**: Esc > Options > AddOns > Parse Partout, built with the porting guide's recipe
  ("An Options page with sub-pages"): a main page (the window, What's new, the minimap button, the
  languages, the look, the versions) and **the feature modules' sub-pages**, one module or several to a
  page, each in its own panel with its kill switch first (#67, #285): Guilde (the directory, the Armory, the world map #173, level 60), Alts et discussion (#5, #63), Groupes, Invitations de raid (#107), Raid et donjons (#194; the ready check too, #205), Préparation au combat (#197), Barre d'outils de raid (#206), Artisans et objets (the crafters, the item names #151), Banques (#189). A new
  module adds its panel to the page it belongs with, or a page to `PAGES`. The list's names follow the
  language at login.
  The bank guild's draft belongs to the core it was typed for.
- **`Minimap.lua`** (#22): the minimap button and the addon compartment's entry, GuildSpy's
  recipe: a LibDataBroker launcher shown by LibDBIcon, its table `ParsePartoutDB.minimap` (made
  once, never replaced), `PP.Settings.SetMinimapButton`, the TOC's `AddonCompartmentFunc*`
  globals. Its label is the TOC title without colour, so a button collector shows it once.
  The board's count on it (a font string of ours) and in its tooltip; left-click opens what the
  count announces, else the Annuaire; Shift-left-click the board (#6, PR D).
- **`ParsePartout.lua`**: bootstrap, saved settings (only what the player set is saved),
  `PP.Settings` (every setting goes through it), `PP.IsDev()` (the deployed TOC's `X-Dev: 1`, or
  `dev`), `/pp` (`/partout`, `/parsepartout`).
- **`Libs\ChatThrottleLib`** (v32), **`Libs\LibStub`**, **`Libs\CallbackHandler-1.0`**,
  **`Libs\LibDataBroker-1.1`**, **`Libs\LibDBIcon-1.0`**: vendored unmodified from `..\GuildSpy`
  and committed, each with its notice (LICENSE lists them); `.gitignore` ignores only
  `Libs/LibGlass-1.0/`. Tests load none of them: `tests\harness.lua`'s `DOUBLES`, the fakes in
  `wow_stubs.lua`.
- **`Media\Logo.tga`**: the TOC icon, the guild tab's icon and the panel's emblem: 256×256, 32-bit
  uncompressed TGA, a crop of `docs/images/logo.png` without the lettering
  (`magick docs/images/logo.png -crop 900x900+177+40 +repage -resize 256x256 -alpha set -type TrueColorAlpha -compress none Media/Logo.tga`).
- **`Media\BankCrest.tga`** (#189): the bank window's crest where no live tabard shows: 256×256,
  32-bit uncompressed TGA with transparency, Astra's redraw of the logo (#220; `Logo.tga` is an
  opaque square), re-encoded with `magick <it> -alpha set -type TrueColorAlpha -compress none`.
- **`Media\Biome_<key>.tga`, `Media\Durability.tga`** (#197): the ready check panel's biome icons (the compass for none)
  and its anvil, 64×64, Astra's set, unmodified.
- **`Media\TabRaid.tga`**: the raid invites' tab on the Social window: the emblem as a flat gold bag, 64×64 with
  transparency, GPT's drawing for the owner (2026-12-30), its black background removed.
- **`Media\Bar_Frame_64.tga`, `Bar_RimLight_64.tga`, `Bar_Divider_8x64.tga`** (#231): the raid
  tools bar's icon frame, rim light and divider, unmodified from 123 (the owner's addon, MIT;
  LICENSE names them).
- **`Media\Portrait.tga`**: the window's round portrait: 128×128, a tighter crop on the ring and key
  (`magick docs/images/logo.png -crop 760x760+247+170 +repage -resize 128x128 -alpha set -type TrueColorAlpha -compress none Media/Portrait.tga`).
- A `/reload` loads a new texture, a new file or a TOC change (porting guide §5, #13). A full
  client exit is only for a persistence test.
- **The Armory pack (#36), `docs/ARMORY.md`:** a separate addon, `ParsePartout_Armory`, never
  inside Parse Partout's zip (`.pkgmeta` ignores `Pack`). **`Tools\armory_pack.py`** (Python,
  Pillow) builds it from Battle.net's API through the shared fetcher (`References\Tools\Armory`,
  the `armory` skill), with **`Tools\armory_pack.json`** (the pinned guild id, the recipe table's
  build, the CurseForge project 1851901 and Forever's game version 17053) and **`Pack\`** (its
  TOC template and README, the CurseForge page). `run` uploads it to CurseForge when it changed
  (or every 14 days); the daily task "Parse Partout Armory" runs the installed copy
  (`install`, `Tools\armory_run.ps1`). For the Armory sheet (#134) it can also carry each
  character's equipment and talents (`"sheet": true` in its configuration, on since
  2026-12-11; `build --sheet` locally) and the talent trees, **`Pack\Talents.lua`**, generated with
  `Tools\armory_talents.json` by **`Tools\armory_talents.py`** from the client's Trait tables at
  `talent_build` (never edit them by hand; docs/ARMORY.md, section 7); it also carries the guild's raid progress from Warcraft Logs
  (#165, `docs/PROGRESS.md`: **`Tools\armory_progress.py`** writes `Progress.lua`; `ProgressPanel.lua` shows it); **the `armory-pack` skill** (`.claude\skills`) is the
  routine: status, removals, the files to delete by hand, the first upload. Its work folder,
  `%LOCALAPPDATA%\ParsePartoutArmory`, holds the guild's data: none of it ever goes into the
  repo, an issue, a PR or a fixture. Parse Partout reads it with **`Armory.lua`**: loaded on
  the Annuaire's first show (after combat), its switch `armory`; joined by the GUID's hex id,
  never adding a character; the skills, secondaries and a recipe count in the tooltip, the
  portrait inside it (gone on `OnTooltipCleared`), the date in the footer; refused past 30 days
  on every read, or for an unknown format or another guild. `/pp erreurs` says what became of it.
  **`ArmorySheet.lua`** (#134, the Armory sheet's core, pure): decodes one character's `g` and
  `t` strings, the item link strings, the equipment rows by section, each talent group's trees
  (ranks, states, prerequisites met) from the pack's `Talents.lua` (`Armory.Definitions`), the
  primary tree; `tests\test_armory_sheet.lua`.

## Forever basics (shared with the siblings)

- One plain `ParsePartout.toc`, `## Interface: 16001` (**`11601` is a transposed-digit bug**). Never
  commit a literal version over `@project-version@`; the deploy script writes `dev` (or its
  `-Version`) and `## X-Dev: 1` into its copy.
- One global namespace, `ParsePartout`; files start `ParsePartout = ParsePartout or {}` and alias
  it `local PP = ParsePartout`. A `_test` seam table exposes file-local internals to tests.
- **Secret values:** test with `issecretvalue(v)` **before** any other use; never save one.
- **`RegisterEvent` throws on unknown names and returns `false` for refusals**: always
  `API.RegisterEvents`.
- `ReloadUI()` is protected. Options use `Settings.RegisterCanvasLayoutCategory`.
- SavedVariables persist; read them at `ADDON_LOADED` / `PLAYER_LOGIN`, cope when they're absent,
  and **verify persistence only with a full client exit**.
- **IDs, never names**: never compare against or save an English display string (localized
  clients: this addon's players are French first). Names are "First Surname", no realm (Forever);
  key characters by **GUID**. The guild's rank names are the exception: the guild master writes
  them, so every client reads the same text (`Directory.RANKS`).

## References: read these before touching an unfamiliar API

- `C:\Projects\WoW\References\Docs\PORTING-TBC-TO-FOREVER.md`: measured, addon-agnostic field notes.
  Treat them as fact. New addon-agnostic findings go there, not into a copy here.
- `C:\Projects\WoW\References\Forever\api\forever-api-<version>.<build>.md` (the highest build; it
  was `1.60.1.70790` at the scaffold): the API dump. **Presence is not a contract.**
- `C:\Projects\WoW\References\Docs\EMBEDDED-LIBRARIES.md`, `LIBGLASS-MIGRATION.md`: library rules.
- `C:\Projects\WoW\wow-ui-source` (branch `forever`): the client's own FrameXML.
- `..\GuildSpy`: the guild roster, its events and their quirks on Forever, already measured.

## Probes: ForeverProbe

Anything about the client that can be checked in game is measured, not reasoned, with a probe,
and **a probe is a ForeverProbe module** (`..\ForeverProbe`, private; read
`C:\Projects\WoW\References\Docs\PROBES.md` and `..\ForeverProbe\docs\GUIDE.md` first). Ours is
`Tools\PartoutProbe\` (`/fp partout`, procedures `/fp steps partout <name>`), deployed with
`Tools\deploy.ps1 -Probe` (or `-ProbeOnly`), through ForeverProbe's `deploy.ps1 -Module`, which
checks the module, lints its globals and stamps its TOC with the commit; what it measures and
what is still open is `docs/FOREVER-PROBE.md`. Its addon messages use the test prefix
`ParsePartoutT`, never the addon's own.
- Diagnostic output goes to the `/fp` console and the module's saved log, never to chat.
- When the owner has to do something in game, write a guided procedure (`Probe:Steps`), not a
  checklist in chat. After their `/reload`, read the SavedVariables yourself (the `probe-reader`
  agent can), never ask for a paste.
- Screenshots freely for visual questions; `..\ForeverProbe\Tools\screenshots.ps1` prints their
  paths and `-Remove` deletes only the recorded ones once the findings are written down.
- Results, with the build, go in `docs/FOREVER-PROBE.md`; addon-agnostic ones in the porting
  guide. Check the porting guide and ForeverProbe's facts before measuring again.
- Probe tests run locally only: ForeverProbe is private, so CI sets `FOREVERPROBE_OPTIONAL=1`
  and the harness's `loadForeverProbe` skips there (`tests\test_probe.lua`).

## Guild invite requests (#9)

**Shelved** (2026-12-02, label "on hold" on #9, #15, #16; the hand-off is on #9). `docs/PLAN.md`
is its approved plan (reviewed by Codex to consensus), to be delivered in four PRs
(`Part of #9`) when it resumes. Its transport would sit on the Annuaire's (`Comm.lua`).
Behaviour references: `C:\Projects\WoW\References\Addons\Guild\` (AutoGuildInvite, EasyGuildInvite:
All Rights Reserved; WOWForeverGuildInviter: no licence): never copy their code.

## Toolchain and commands

Lua 5.1 at `C:\Program Files (x86)\Lua\5.1\` (`lua.exe`, `luac.exe`). No build step.

```powershell
pwsh tests\run.ps1                                                  # luac -p on the TOC files, then every tests\test_*.lua, through WowTestKit at its pin (needs ..\LibGlass and ..\LibForeverRecipes, or $env:LIBGLASS and $env:LIBFOREVERRECIPES)
pwsh tests\run.ps1 -KitDev                                          # the same against the ..\WowTestKit working copy
& 'C:\Program Files (x86)\Lua\5.1\lua.exe' tests\test_boot.lua     # one test, from the repo root (once run.ps1 has fetched the kit)
pwsh Tools\deploy.ps1                                               # copy the addon (+ LibGlass, LibForeverRecipes at their .pkgmeta pins, #101) into the _forever_ AddOns folder
pwsh Tools\deploy.ps1 -SiblingLibs                                  # ...with ..\LibGlass and ..\LibForeverRecipes as they are (local library work)
pwsh Tools\deploy.ps1 -Probe                                        # ...and PartoutProbe (+ ForeverProbe), through ForeverProbe's deploy -Module
pwsh Tools\deploy.ps1 -Version 0.2.0                                # a test version instead of dev (the version check)
python Tools\armory_pack.py build                                   # the Armory pack (#36), in %LOCALAPPDATA%\ParsePartoutArmory\staging; no upload
pwsh Tools\deploy.ps1 -Pack <staging>\ParsePartout_Armory           # ...to look at it in game (-RemovePack takes it out)
python Tools\armory_talents.py [--check]                           # the talent trees (#134) from the Trait tables at talent_build
python Tools\guild_map_data.py [--check]                            # the world map's zones (#173) from UiMap and UiMapAssignment
python Tools\item_names.py [--check]                                # the item names plugin (#151) from ItemSparse enUS and frFR
python Tools\crafters_names.py [--check]                            # the names typed after !pp craft, from the item names plugin and SpellName; after item_names.py or a new library
python Tools\raid_buffs.py [--check]                                # the ready check report's buffs and foods (#205) from SpellName, SpellEffect, Item*
python Tools\real_bosses.py [--check]                               # the dungeon bosses with a Real (#201) from GlassPearls' list at a pinned commit
python Tools\boss_npcs.py                                           # the raid bosses' and adds' NPC ids (#213) from public logs, through wcl.py (its points are shared)
python Tools\biome_data.py [--check]                                # the instances' biomes and the biome gear (#197, #200) from six client tables
python Tools\raid_consumables.py [--check]                          # the consumables' lists (#197) from consumable_guides.json, Apotheca and the client tables
python Tools\armory_pack.py status                                  # the pack's runs, uploads, files to delete, task (the armory-pack skill)
```

- In game: `/console scriptErrors 1` first, then `/reload`.
- Shell heredocs in this environment can collapse `\\` to `\`: write files that contain Lua
  backslash escapes or Windows paths with the Write/Edit tools.

## Testing

The test scaffolding is WowTestKit (`C:\Projects\WoW\WowTestKit`; its README is the reference)
at the commit and client build `tests\kit.pin` names. `tests\run.ps1` puts that commit in
`%LOCALAPPDATA%\WowTestKit\<sha>` and hands off to the kit's runner; CI fetches it with
`tests\fetch_kit.sh`. `tests\kit.lua`, `kit.ps1` and `fetch_kit.sh` are the kit's bootstrap
copies: never edit them here. A kit need is an issue on the kit, worked around in
`tests\wow_stubs.lua` with a `-- WowTestKit #N:` comment meanwhile. `tests\run.ps1 -KitDev`
runs against the `..\WowTestKit` working copy instead of the pin.

`tests\wow_stubs.lua` adds the client APIs the addon touches (the stub client is **French**,
`WoW.locale = "frFR"`); `tests\harness.lua` has `loadAddon`, `newChat`, `chatHas`;
`test_methods.lua` checks every `Type:Method` called exists on that widget type in the pinned
build (`Kit.checkMethods`); `test_locale.lua` checks both languages have every key.
The pack builder's tests are Python, `Tools\tests\test_armory_pack.py` and
`test_armory_publish.py` (unittest, a fake fetcher, a fake CurseForge and scheduled task,
invented data): `tests\run.ps1` runs them when Python is here, CI always.
**Mutation-test every new test**: break the behaviour, confirm it goes red.

## Workflow and releasing

- The repo is public: `github.com/Spotnick2/ParsePartout`. **Every change goes through an issue
  and a pull request**: issue → branch off `main` → PR with `Closes #N`. Never commit to `main`;
  commit or push only when asked. `luac -p` clean and tests green before committing; check the
  PR's `package-check` run after pushing.
- **The owner merges and closes PRs and launches reviews.**
- **Plans** get an adversarial review before coding (the `codex-consult` skill). Hand it this
  file and the porting guide. Verify its claims; push back on complexity.
- **Releasing**: `C:\Projects\WoW\References\Docs\RELEASING.md`. CurseForge project **1787925**
  (the TOC's `X-Curse-Project-ID`), built by CurseForge's packager from the tag webhook through
  `.pkgmeta`. CI's `release` job makes the GitHub Release. **CurseForge and GitHub only** (the
  owner, 2026-12-02, #35): no Wago project, so the TOC has no `X-Wago-ID` and the workflow no
  `wago` job (the template's, left out).
- `CHANGELOG.md`: one `## vX.Y.Z` section per release, French then English. The next release's
  section is written as work lands. It is also the What's new window's text, so write it for
  players, and regenerate `Releases.lua` after each edit (`lua Tools\releases.lua`), the release
  prep's version change included.

## Conventions

- **Right-size for a single maintainer.** The simplest thing that works; no speculative
  abstraction.
- **Measured beats reasoned.** If a claim about the client can be checked in game, check it.
- **The plugins are opt-in** (the owner, 2026-12-23, #291): `coreInvite`, `raidHelpers` and `itemNames` are off by
  default, turned on in the main options page's « Modules à activer » panel or on their own page. A new
  plugin follows: off by default, its tick in that panel.
- Match the surrounding code's idiom. Keep pure refactors in their own commit.
- **Every feature module has a kill switch** (the owner, 2026-12-03): one setting in Options, through
  `PP.Settings`, first in the module's own panel on its Options page (a page may hold several modules, #285), that turns the module off so a player can opt out. Off is inert: no entry point,
  nothing sent, received, recorded or alerted; live state is ended first (the board's: GROUPES.md,
  Settings). The module's finer settings sit under it. Planned with the module, not after; the
  Annuaire predates the rule.
