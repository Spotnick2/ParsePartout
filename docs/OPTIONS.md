# The settings pages, redesigned (#285)

Plan, 2026-12-23, approved by the owner the same day. Reviewed with Codex to consensus, twice (the
second time gpt-6.3-astra). Status: **PR 1 merged** (#288: the kit, Raid et
donjons), **PR 2 merged** (#289: the plain pages), PR 3 in two parts: **merged** (#290: Alts et
discussion, Banques), then **built** (Préparation au combat, Barre d'outils de raid, the slider, the
final order), once #291 had settled that the raid helpers stay in this addon, off by default.

Asked by the owner on 2026-12-22: the settings in the style of Buffy's. Today there are 16 pages, each
a plain column of ticks placed by hand, with 47 grey lines of text under them.

## 1. What changes for the player

- **10 pages instead of 16**, each made of titled panels: a dark box with a bronze border, one setting
  a row, a faint line between rows.
- **The long texts move into tooltips.** Hovering a row, greyed out or not, explains it.
- **Dropdowns** replace the groups of round buttons, except where the choice is part of a list.
- **A click anywhere on a tick's row** ticks it, not only on the box.
- A page scrolls when it's longer than the window, and shows a scroll bar only then.
- **No setting is added, removed or renamed in the saved data, and no default changes** (#291 then
  changed two defaults, section 2, "Modules à activer").

### What stays visible

A tooltip explains. The page itself keeps what a player must see without hovering, in short lines.
Two under a row is the aim at the usual width; a warning is never cut to fit, it wraps:

| Page | Kept on the page |
|---|---|
| Parse Partout | the version and the author, under the title; the look in use (« Automatique » says which); what the guild communications' language covers: the news, the version notice, the raid invites' messages and the crafters' (Partager and the answers to `!pp`). Not the raid's buffs report, which follows the interface. Versions: « Même décoché, l'addon répond aux vérifications de la direction. » |
| Guilde | with GuildSpy loaded, that GuildSpy announces the levels |
| Alts | the links go to the guild. Unticked: this character's is withdrawn at once, the others of this WoW account at their next login, and **another WoW account must be unticked on its own**. The list's state: off, waiting for the roster, no other character found. What « Automatique » picks, and that « Pas à moi » lasts until Annuler |
| Alts, in chat | the preview line. This panel doesn't depend on the sharing switch |
| Groupes | the ranks' state: not read yet, or outside the guild |
| Invitations de raid | that a lead's settings show only for the leadership ranks |
| Raid et donjons | the report: what it posts and to whom. My buffs: why it's greyed out for a class without any. The leader's panel: raid only, for the leader and assistants. The bar turned off in combat: what still answers until the fight ends |
| Préparation au combat | whose settings these are; the lists' date; the raid helpers off. The demo's « rien n'est enregistré », right above the equipment and the lists: the two switches at the top still save, even during the demo |
| Barre d'outils | that the group sees marks, checks and pulls; the same combat warning as above |
| Banques | who receives the records, the same-rank rule, and that a change of rights makes old records wrong; beside the field, that empty means no bank and that the choice is shared with the guild; the core's current bank guild, a refusal, « aucune pour l'instant », the module off; for anyone but a core lead, that only the lead chooses it |

## 2. The pages

| Page | Panels | Replaces |
|---|---|---|
| **Parse Partout** | Général, Versions | Parse Partout, Versions |
| **Guilde** / Guild | Annuaire, Armurerie, Carte du monde, Niveau 60 | Annuaire, Carte du monde, Niveau 60 |
| **Alts et discussion** / Alts and chat | Partage, Personnages principaux dans la discussion, Vos personnages | Alts, Discussion |
| **Groupes** / Groups | Tableau, Candidatures, Quand un groupe est publié | Groupes |
| **Invitations de raid** / Raid invites | Général, Avant les invitations, Personnages secondaires | the same |
| **Raid et donjons** / Raids and dungeons | the module, En entrant dans un raid, Dans les donjons, À l'appel, Panneau du chef de raid et des assistants | Raid et donjons, Appel |
| **Préparation au combat** / Raid preparation | the check, Équipement, one panel per spec | the same |
| **Barre d'outils de raid** / Raid tools bar | the bar, Boutons, Disposition, Signaux | the same |
| **Artisans et objets** / Crafters and items | Artisans, Noms d'objets | Artisans, Noms d'objets |
| **Banques** / Banks | Relevés, Guilde de banque du core, Vos guildes de banque | Banques |

They are listed in that order. The main page also keeps its two buttons (Ouvrir l'annuaire, Nouveautés)
at the top and « Tapez /pp aide » at the foot; its languages become « Langue de l'interface » and « Langue
des communications de la guilde ». The alts' list comes last on its page, as it can be long. Invitations de raid is still listed only where its plugin may load.

**The kill-switch rule, adapted.** It said "first on the module's own page". It becomes: **first in the
module's own panel**, with the module's finer settings under it, greyed out while it is off. Every
module keeps its switch. CLAUDE.md's rule is reworded with the first PR.

### Modules à activer (#291, the owner, 2026-12-23)

The feedback was that the addon does too much, so its plugins are opt-in: `coreInvite` and
`raidHelpers` are off by default since v1.15.0, as `itemNames` already was. The main page has a
panel « Modules à activer » with the three switches, the same settings as on their own pages. The
plugins stay ticked in the client's AddOns list: our switches decide, so a player never has to go
there. While the raid helpers are off, Préparation au combat and Barre d'outils de raid say so at their
top. The Armory pack is a separate download and keeps its default.

**Off for everyone at the update**, those who used one included (the owner, 2026-12-23): What's new says
they are off and where to turn them on. An older version never saved the two switches on (it was their
default), so the new default reaches everyone. Everything under a switch is kept: turned on again, a
module comes back as the player had set it.

### Raid et donjons, the page that prompted this

```
[logo]  Parse Partout – Raid et donjons
        Des aides qui ne se chargent que là où elles servent.

 AIDES DE RAID ET DE DONJON ------------------------------------------
 +------------------------------------------------------------------+
 | [x] Activer les aides de raid et de donjon                        |
 +------------------------------------------------------------------+
 EN ENTRANT DANS UN RAID ---------------------------------------------
 +------------------------------------------------------------------+
 | [x] Avertir de réparer                                            |
 |------------------------------------------------------------------|
 |     Seuil d'usure                                 [ sous 50 %  v] |
 +------------------------------------------------------------------+
 DANS LES DONJONS ----------------------------------------------------
 +------------------------------------------------------------------+
 | [x] Me rappeler le Réal laissé sur un boss                        |
 +------------------------------------------------------------------+
 APRÈS UN BOSS DE RAID (#213) ---------------------------------------
 +------------------------------------------------------------------+
 | [x] Montrer le butin du boss                                      |
 |     Envoie au raid la liste du butin que vous ouvrez.             |
 +------------------------------------------------------------------+
 À L'APPEL -----------------------------------------------------------
 +------------------------------------------------------------------+
 | [ ] Annoncer les buffs manquants au groupe                        |
 |     Quand vous lancez l'appel : écrit dans la discussion du raid  |
 |     ou du groupe à qui il manque un buff ou sa nourriture.        |
 |------------------------------------------------------------------|
 | [ ] Me montrer à qui il manque mes buffs                          |
 +------------------------------------------------------------------+
 PANNEAU DU CHEF DE RAID ET DES ASSISTANTS ---------------------------
 +------------------------------------------------------------------+
 | [ ] Me montrer qui n'est pas prêt, et pourquoi                    |
 |     Dans les raids. Vous seul le voyez.                           |
 |------------------------------------------------------------------|
 |     Vérifications en plus des réponses :                          |
 |     [x] Robustesse        [x] Marque du fauve   [x] Intelligence  |
 |     [x] Bénédictions      [x] Nourriture        [x] Flacon        |
 +------------------------------------------------------------------+
```

A panel's title gives the context, so the labels under it get shorter. The leader's
panel has its own box, so its six ticks can't be read as the public report's. A last line points to Préparation au combat and Barre
d'outils de raid, which depend on this page's switch.

### The special pages

- **Alts:** the character list keeps its columns (main's round button, name, source, « Pas à moi »). It
  loses its own scroll frame: the page scrolls, never a list inside a page. The columns are sized
  from the panel's width, so a long source never runs under the button.
- **Préparation au combat:** one panel per spec, its icon and « Revenir à la liste de Wowhead » in the
  panel's title row, or under it when they don't both fit. Kept as today: which spec is active, or
  both; why a spec has no list; feral's Dégâts / Tank choice per talent group; the « En plus » heading
  before the optional ones; Revenir only when the list was changed, then usable even with the check off;
  each item row's own tooltip (equivalents, their count, special cases) and its quality colour; the demo's lists editable. The page
  scrolls as a whole.
- **Barre d'outils de raid:** two columns when the page is wide enough, else one under the other: the
  buttons on the left, the layout and the pings on the right. Buffy switches at a 520-wide content;
  ours is set from the French labels, in game. The three sliders use the game's slider with steppers,
  its value beside it. The range's two ends are no longer written: the arrow greys out there.
- **Banques:** the core's bank guild keeps its field and its two buttons, shown only to a core lead, and
  everything they do today (Enter, Escape, empty for none, Nom par défaut, a refusal's reason). What is
  being typed survives a refresh, as today. **The draft belongs to the core it was typed for:** saving
  checks that the player still leads that core. It is dropped when a complete roster says otherwise,
  and kept while the roster is only incomplete. Today it would be saved for the new core.
- **Groupes:** the ranks stay in two columns.

## 3. The widgets: our own file, from Buffy's

**Chosen:** a new `OptionsKit.lua` (`PP.OptionsKit`), adapted from Buffy's `Family/Settings.lua` (the
owner's, MIT; LICENSE and the file's header name the source and commit). It isn't the pinned copy
Priestly, Magely and Wildly carry.

Why not the pinned copy: `Family/Settings.lua` has no class in it, but it lacks two things every one of
our pages needs, and adding them there would be for Parse Partout alone:
- **Languages.** Its labels, titles and choices are fixed when a page is built. Ours change with the
  language while the page is open.
- **Greyed-out settings.** Its ticks and dropdowns have no "available while" condition (its sliders do).

Its export tool also requires a class and brings that class's recipe and sheet, so it would need a new
mode too.

The cost is that a later fix in Buffy's layer has to be brought over by hand.

What the kit holds, and nothing more:
- **`Column`, `Group`, `Section`, `Header`, `Page`:** Buffy's layout and look. A column places its rows
  from their measured heights, so nothing is offset by hand and nothing can step right again. Its `Add`
  takes any frame with a height function, which is all the lists need: they stay in `Options.lua`.
- **`Check`, `Dropdown`, `Slider`, `Button`, `Text`,** and **`Grid`** (the same tick, in two or three
  columns: the leader's six, the ranks, where the bar shows).
- Each takes only what it uses among locale keys, `get`, `set`, `enabled`, `shown` and `tip`, read again on
  every refresh. A text with an argument (`OPTIONS_CONSO_HINT`'s character name) passes a function.
- Left out of Buffy's: its host settings, its locked row, the class in its header, its control registry.
  Its copyright line (« Spotnick2 ») is kept beside ours.

How they behave:
- **Heights are measured, for every kind of row:** section titles, stacked controls, grid cells, status
  lines and the header too. Buffy's fixed heights and its 110 for a label suit short English. A label
  gets what is left beside its control, and wraps. A dropdown's choice can't wrap, so the long ones are
  shortened, the detail in the tooltip (« Partout », not the list of every channel).
- **A tick has one click target,** its row or its grid cell, following the same condition as the box.
  Rows with several actions (the alts, a spec's title, the bank guild) keep a target for each.
- **A tooltip shows over every part of a row, greyed out or not:** the label, the box, the dropdown, the
  slider's track and its two arrows each take the mouse, so each is hooked, with the same text (as built,
  no slider has an explanation, so none is hooked). Hooked,
  never set, and with hover kept on while disabled (`SetMotionScriptsWhileDisabled`). A dropdown whose
  choice is cut shows it whole in the game's own tooltip, which ours replaces: ours then names the
  whole choice first. No layer over the row, which would take the clicks.
- **A dropdown is never rebuilt while its menu is open.** Nearly every setter calls `Options.Refresh()`
  at once, from inside the menu's own click, and a roster read can do it while the player is choosing;
  `GenerateMenu` would then replace the open menu.
  - Only that dropdown's `GenerateMenu` waits, for its `OnMenuClose` and then a frame, and not if the
    menu was opened again. Everything else on the page refreshes at once.
  - A dropdown that gets hidden or greyed out closes its menu at once, and a choice checks the condition
    again before it writes.
  - A choice never returns the setter's result: several return `true`, which the game's menu reads as an
    instruction and stays open.
- **The slider's steps:** the game wants the number of steps, ours is the distance between two values, so
  it gets `(max - min) / step`: 3, 20 and 10. A refresh never writes; a greyed-out one never does either.
- The current fallbacks stay for a missing check button template. A missing dropdown template falls
  back to round buttons, as Raid invites does today.

`Options.lua` keeps the pages, `Options.Refresh`, `Register`, `Open(key)` and the `_test` names. The page
keys other files open (`OPTIONS_CORELEAD`, `OPTIONS_CONSO`, `OPTIONS_RAID`) stay.

**Refresh and layout.** The pages are still all built on the first show of any of them, as today (Buffy
builds each on its own), so the tests and the refresh order hold. Nothing is laid out until the build
ends: Buffy saw a texture resize its page half-built. `Options.Refresh()` re-reads every control as
today, then lays out the page that is visible (`IsVisible`: a page can stay shown inside a closed
Settings window). A page is laid out again one frame after it shows (Buffy measured that the canvas has no
size on the first one) and when its size changes; a page already left is skipped. An item name that
arrives late refreshes the open page, as today, and its height with it. A list that shrinks brings the
scroll back within the page.

## 4. Texts

- An existing `..._HINT` text becomes its setting's tooltip, as it is: they have been reviewed and are in
  both languages. Reworded: those that say "la page X", and the communications language's, which
  names only the news. One that covers a whole panel (the alerts, the ranks, the characters) goes on the
  panel's title, or stays visible when section 1 lists it. PR 1 starts with the list of the 47, each with
  its new place.
- New texts: the panel titles, the few visible lines of section 1, and shorter labels where the
  panel's title already says it. French first, then English, in `Locale.lua`.
- **Every text that names a page is corrected with it**: `/pp erreurs` (Alts, Banks, Raid, Item names),
  the bar's « verrouillée » message (it names the wrong page today), the crafters' Armory line, the buffs
  report's refusal and `/pp appel`'s empty answer (both send to the page Appel), the README and the
  in-game checklists. `README.curseforge.md` waits for the release's prep: it describes the version
  players can download.
- The list's page names follow the language at the next `/reload`, as today: the name is Blizzard's
  field.
- `OPTIONS_CHECK_MODULE`, `OPTIONS_RAID_TOOLS_ELSEWHERE` and any other text no page uses are removed.

## 5. Delivery

Three PRs, one release at the end (v1.15.0). Each corrects the README, texts and tests that name the
pages it moves. Nothing half-done ships: `main` isn't tagged in between.

1. **The kit (without the slider) and Raid et donjons**, with Appel merged into it. The owner looks at it
   in game, in French and English, before the rest is built on it. Also here: `OptionsKit.lua` just
   before `Options.lua` in the TOC, CLAUDE.md (the load order, the kill-switch rule), the test doubles.
2. **The plain pages:** Parse Partout, Guilde, Groupes, Invitations de raid, Artisans et objets.
3. **The special pages:** Alts et discussion, Banques, Préparation au combat, Barre d'outils de raid, with
   the slider. The old helpers go here.

## 6. Checks

- **Nothing lost** (a script run for each PR, not kept): the old and the new addon, each loaded on its
  own through its TOC, with the same saved data. Each control must have the same value, be shown and
  available in the same cases, and leave the same saved data when clicked, a key going back to its
  default included. It must also call the same setter with the same value: equal saved data can hide a
  switch that no longer does anything. Two are followed to their effect by a click: the alts' withdrawal
  is sent, and the bar's « Buffs » button follows the report's switch. Each visible line of section 1 must be there in its state. The states:
  - defaults, everything on, everything off, each module off alone;
  - a setting off with those under it saved on: the repair warning, the bar's marks (ground markers),
    pull and pings, the leader's panel;
  - one group notification on and the other off; alts not shared with the mains in chat on;
  - a changed preparation list with the check off, two feral groups, the demo against the real lists;
  - a slider value edited by hand, out of range, or in range but between two steps (an icon size of 33);
  - a core lead, a raider, a class without buffs, outside the guild.

  The one intended difference is the bank draft (section 2).
- **Kept tests:**
  - each control is on its page; each module's switch comes first in its panel; every label and tooltip
    has both languages; a language change redraws the open page;
  - at three widths and in both languages, on the sizes the widgets really have (not the kit's own row
    positions): nothing overlaps or runs past its cell or panel, and the page's height takes in the last row;
  - one click on the label or on the box writes once; greyed out, neither writes;
  - a dropdown: a setter that returns `true`, a refresh while choosing, a condition lost while choosing,
    closed then opened again at once, the page left before the delayed rebuild. This needs a closer test
    double of the game's menu (open, choose, close): ours only counts calls today;
  - the bank's draft across a refresh, an incomplete roster and a change of core; an item name arriving on
    an open page and on a hidden one; a list that shrinks, scrolled to its end.

  Each is broken on purpose once to see it fail, starting with the rebuild during a click. Each PR
  updates the tests of the pages it moves, the lists of page names included.
- **In game (the owner):**
  - each PR's pages in French and in English;
  - tooltips over each part of a row, greyed out or not;
  - the wheel over a list; a dropdown at the bottom of a page, then the wheel with its menu open: the
    game stops the scroll under a menu only for its newer scroll frames. If the menu comes loose, it
    will close on a scroll; nothing is written for that before it's seen;
  - the bar turned off in combat from both switches: the warning shows, then goes when the fight ends.

### The grey lines, and where each goes

| Today (`OPTIONS_...`) | New place |
|---|---|
| **PR 1, done** | |
| `RAID_HINT`, `RAID_REPAIR_HINT`, `RAID_REAL_HINT`, `RAID_REPORT_HINT`, `RAID_MYBUFFS_HINT`, `RAID_LEAD_HINT` | their setting's tooltip; the repair's on its threshold too |
| `RAID_TOOLS_ELSEWHERE` | visible at the foot, `RAID_ELSEWHERE` |
| `CHECK_MODULE` | removed: the module's switch is on the page |
| **PR 2, done** | |
| `HINT` (/pp aide), `COREINV_MEMBER`, `GROUP_RANKS_WAIT` | visible, as today |
| `COMM_LANGUAGE_HINT`, `HELLO_HINT` | reworded: a visible line, the rest in the tooltip |
| `CAP_HINT` | visible, with GuildSpy loaded only |
| `WHATSNEW_HINT`, `MAINS_HINT`, `OPEN_DIRECTORY_HINT`, `ARMORY_HINT`, `ARMORY_SHEET_HINT`, `MAP_HINT`, `MAP_SHOWN_HINT`, `GROUP_BOARD_HINT`, `GROUP_LISTED_TOAST_HINT`, `COREINV_HINT`, `COREINV_SWAP_HINT`, the four `CRAFTERS_..._HINT`, `ITEMNAMES_HINT`, `UPDATE_NOTICE_HINT` | their setting's tooltip |
| `GROUP_ALERTS_HINT` | the tooltip of both alerts |
| `GROUP_LISTED_HINT`, `GROUP_LISTED_RANKS_HINT`, `COREINV_BEFORE_HINT` | a visible line in their panel; the ranks' gives way to why there are none |
| **PR 3, done** | |
| `ALTS_HINT` | a visible line (`ALTS_NOTE`, section 1), the rest in the tooltip |
| `ALTS_CHARS_HINT`, `BANK_LEAD_HINT`, `BANK_CONSENTS_NONE`, `BANK_RIGHTS`, the bank guild's state | visible |
| `CHAT_HINT`, `BANK_HINT`, `BANK_CONSENTS_HINT` | the tooltip; what section 1 lists stays visible |
| `CONSO_SOURCE` | visible |
| `RAID_TOOLS_HINT`, `CONSO_HINT` | the tooltip; what section 1 lists stays visible |

## 7. Left out

- An overview page with every module's switch: a second place for each switch.
- A search field: the game's own Settings search doesn't read addon pages, and 10 pages are few.
- Following the glass look (`Theme.lua`): these pages sit in the game's Settings window.
- Any new setting.
