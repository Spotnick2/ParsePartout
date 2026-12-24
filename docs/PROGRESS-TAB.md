# The raid progress tab (#165)

Plan, 2026-12-23, reviewed with Codex, built. The data is `docs/PROGRESS.md`'s: `ParsePartoutArmoryData.progress`, in the Armory pack
since the run of 2026-12-24. This is its view.

## 1. What the player gets

A third view of the directory's panel, **Progression** (Progress), beside Annuaire and Aperçu.

```
 +---------------------+ +=====================+ +---------------------+
 | Repaire d'Onyxia    | | Sommet d'Hyjal      | | Les profondeurs...  |
 | ############## 1/1  | | ############# 12/13 | | ##########     7/9  |
 | Monde 88            | | Monde 3039          | | Monde 3427          |
 | Région 68  Serveur 26 | | Région 1216  Serv. 437 | | Région 1447  ... |
 +---------------------+ +=====================+ +---------------------+
 Équipe      Boss tués                               Dernier boss tenté
 Guilde      [][][][][][][][][][][][]..   12/13
 Orange      [][][][][][][][][][]......   10/13      -
 Gris        [][][][][][][][]..........    8/13      -
 Bleu        Aucun log
 Mauve       Aucun log
 Noir        Aucun log
 Vert        Aucun log
 Warcraft Logs, lu le 23 déc.                              [(logo) Voir sur Warcraft Logs]
```

- **A card per raid:** its name, a bar and "12/13", the world rank large, the region's and the server's under it,
  each in Warcraft Logs' own colour. A rank Warcraft Logs doesn't give isn't shown.
- **A click on a card** shows that raid in the table. First shown: the raid with the newest team log, ties
  and no log at all going to the first card. The choice is kept by raid id for the session.
- **The table:** the guild, then the six teams, most bosses killed first, then the lowest health left on the last
  boss tried (a team with one before a team without), then the directory's order. Teams with no log for this raid come last: « Aucun log ».
- **One square per boss,** in the raid's order: filled when killed, half-lit when tried, dim when neither. Its
  tooltip: the boss's name; "Tué le 17 déc." or "9 essais, meilleur : 21 % de vie restante" or "Pas de kill
  connu au 23 déc.". The guild's squares have no kill date (the pack has none).
- **Dernier boss tenté:** the boss the team pulled last among those with no kill in its logs, with its best attempt and its
  pulls. Its tooltip says these come from the team's public logs, and that the pulls
  are an estimate (two logs of one night are counted once). The guild's own row has none.
- **What the numbers are,** in the Équipe header's tooltip: a team counts only the logs uploaded under its name on Warcraft
  Logs (Vert has no team there yet), so it can show less than it killed; the guild also counts the others, and a kill
  seen once stays counted. The ranks are Warcraft Logs' own.
- **« Voir sur Warcraft Logs »** opens a small box with the address, selected, to copy with Ctrl+C (an addon can't
  open a browser). A click on a team's name gives that team's page, on this raid, when the pack has
  its id (a team with no log at all isn't in it: not clickable). The box closes with the view.
- **The Warcraft Logs emblem** (the owner, 2026-12-23) on the tab, in the menu's entry and on that button: the icon-only
  colour one from RPGLogs' branding page, which asks not to recolour or edit it. So it's only converted to a texture, its
  proportions kept, and never tinted, greyed or cropped. `LICENSE` names its owner.
- **Terms:** RPGLogs' API terms, section 5(d), cover add-ons showing their content; the owner's call to go ahead for the guild's own
  results is on #165 (2026-12-16). Section 6(b) lets an API user display the logo to say so, and 6(c) forbids suggesting a
  partnership: so it always goes with "Warcraft Logs" as the source, in the view and in the tab's and the menu entry's tooltip.

Not in it: speed, players, parses (#166), a link to a report, the date of the guild's kills.

## 2. When it's there

- The tab shows only while there is something to show: `progress` on, `armory` on, the pack loaded, its
  progress of a known `rev`, of the right shape, for the guild Warcraft Logs knows (835737), and read no more than
  30 days ago. `at` is checked on each read, not only the pack's `built`. Otherwise there's no tab, as the Armory
  sheet without a pack. A tab that goes away while shown gives way to the list.
- The date is always shown, orange past 15 days, as the footer does. Both ages are read on each redraw, as the footer's:
  no timer, so a window left open and idle over that very moment follows at its next redraw.
- One accessor, `Armory.Progress(now)`, says all of that. The shape is checked once, when the pack loads (one malformed
  raid or team refuses the whole); the switches and the age on each read.

## 3. Where: three views in two windows

- **`/pp`:** a third bottom tab.
- **The guild window:** five buttons are already in the top row and a sixth doesn't fit (510 of 634, the emblem 48).
  The Aperçu button becomes a **menu**, a little wider (116), that reads the current
  view's name (« Annuaire ») and lists those available, worked out as it opens; a choice gone meanwhile does nothing. The rest of the row
  doesn't move. With a single view left, it isn't shown.
- `Annuaire.View(kind)` returns `list`, `overview` or `progress`; `view.shown[kind]` replaces `view.overview[kind]`.
  One table of views, `{ key, label, on }`, read by the tabs, the menu and `ShowView`.
- **One place for what's available:** `Annuaire.Refresh` begins, before its visibility test (and again once `Armory.Shown()`
  has loaded the pack), by dropping from both windows a
  view that is no longer on (so it doesn't come back by itself), and redraws the tabs when the set changed. The pack
  loading, now or after combat, the `armory` switch and the expiry all come through it. The overview's switch
  ends its who list and leaves this view alone.
- Everything APERCU.md's section 4 says of the overview (the drawers, the sheet, the search, a who list) holds for this
  view, by the same code: "not the list", rather than "the overview".

## 4. Size

The guild window leaves 626 x 333. Cards 74, table header 18, seven rows of 22 (154), source line 22, gaps 24: **292**. Rows
grow with the room, up to 30 (27 in the guild window). Squares: 14 wide and 2 apart, 13 bosses = 206; a raid of more than 16 narrows them, 8 at the least;
past 26 bosses, only the count is shown.
Columns: team 90, squares 262, count 50, the last boss tried the rest (about 200 at the least), cut with an ellipsis and whole in
the tooltip. Cards share the width equally; up to four fit. A fifth raid is a change to make then.

## 5. Names

- **Bosses:** `ProgressData.lua`, a small table of the 23, French and English, from the client's DungeonEncounter table at 71619. A
  test compares it with the saved tables when they're there, and with the configuration's raids. Warcraft Logs' ids are
  the client's (3337...), except 251084, which is 1084 (Onyxia). The names are the client's: some differ from Warcraft
  Logs' (3340, 3341, 3342).
- **Raids:** an id map to `GroupesData.lua`'s names (activities 1612, 1987, 1988).
- A raid or boss the installed Parse Partout doesn't know (a newer pack): "Raid 3004", "Boss 3501", the numbers right.

## 6. Code

- **`Progress.lua`**, pure: `Progress.Check(p, now)` (the shape), `Progress.Build(p, zone)` → the cards, the rows, their squares.
- **`ProgressPanel.lua`**: the drawing, OverviewPanel's way: built on the first visit, redrawn by `Annuaire.Refresh`, no
  event, no timer. The copy box is a frame of ours, a child of the view, its text
  selected on show: never a `StaticPopup`, whose shared pool an addon's use taints, breaking Quit (Codex on #299).
- **`Armory.lua`**: `Armory.Progress`.
- **The switch:** `progress`, on by default, Options > Guilde, in the Armory's panel (the data is its pack's), greyed out while
  `armory` is off. It alerts nobody, sends nothing, and costs nothing closed.

## 7. Delivery and checks

One PR, `Closes #165`, in the release after v1.15.0. French first; README, ANNUAIRE.md, CHANGELOG, `Releases.lua`.

- **Tests, pure:** the shape refused piece by piece; 30 days on `at` with a fresh `built`; the order of the rows with ties; the boss in
  progress with several tried; a team absent, a raid absent from a team; unknown raid, boss and colour.
- **Tests, panel:** three views in both windows, each way; the tab appearing with the pack (at the first `/pp`, and after a fight) and going with the switch, the
  `armory` switch and the expiry, also while shown and with the window hidden; the overview off and progress on, and the
  reverse; the menu; both languages; everything inside its area at both sizes; the addresses,
  the box closing with the view; a team with no id; the emblem never tinted.
- **In game:** with the day's pack; the menu in the guild window; the copy box, then Quit and its Cancel still working; the French names' lengths; EllesmereUI.
