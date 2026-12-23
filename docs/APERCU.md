# Aperçu: the guild and each core at a glance (#294)

Plan, 2026-12-23. Status: **reviewed with Codex (gpt-6.3-astra) to consensus, approved by the owner, built**. The idea comes from Guildy's overview page
(GPL-3.0: the idea only, never its code).

## 1. What the player gets

A second view of the directory's panel, **Aperçu** (Overview). One table answers "what is the guild made
of, and what is my core short of?", and a strip of professions answers "who has what?". A click on a
class, team or profession count shows who; the summary and the coverage line are only information.

```
 Joueurs en ligne : 28     Au niveau 60 : 41     Niveau moyen : 43
 +-----------------------------------------------------------------------+
 | Classe        Joueurs                Gris Orange Bleu Mauve Noir Vert |
 | # Guerrier    ==========      21       3     4    2     3    1    2   |
 | # Paladin     ==============  28       2     3    -     4    2    1   |
 |   ... nine classes, always all nine                                    |
 |   Total                      182      21    24   18    22   12   15   |
 +-----------------------------------------------------------------------+
 Métiers                               connus pour 398 personnages sur 412
 # Alchimie         20    # Forge            15    # Enchantement     13
 # Ingénierie        6    # Herboristerie    24    # Travail du cuir  24 ...
```

(Every number and name here is invented. Class names are the client's.)

- **One table for classes and teams**, not two blocks: a class is a row, its bar and count are the
  guild's, then one column per team. A team without a class shows a dim dash: that hole is what a lead looks for.
- The nine classes always show, in the client's order, even at zero.
- **The footer is unchanged** (characters, mains, alts, unlinked, the roster's age, the pack's date), so
  the summary line doesn't repeat it or contradict its account-based count of mains.

Not in it: level charts, last online, joins and departures (#294 says why); roles or specializations; the highest skill of a
profession (a second source, partial and expiring, for what a row's tooltip already says).

## 2. What is counted

From `Roster.Model()`, whatever the list's filters. Pure rules, in `Overview.lua`:

- **A player** is a person of the model (a main and its linked alts), outside the "unlinked" section: a
  character there names a main that can't be found or is ambiguous, so it may be someone already counted. The
  Joueurs header's tooltip says how many are left out, and that the minimap's count and the account count can differ. The
  footer and the minimap don't change.
- **Classes, the Joueurs column:** each person of the model, by their main's class. An alt that no note and no addon links
  is a person of its own, so the total can be above the account count (one roster, 2026-12-23: 494 for 384
  accounts). The header's tooltip gives the rule, without comparing the two.
- **Missing data:** a complete roster read can still lack a class or a level (`Roster.lua` requires a name, rank and GUID). A player of
  unknown class counts in the totals and in no class row, and the same tooltip says how many. An average uses known positive
  levels only; with none, a dash. A class count never fills in for another.
- **Teams:** exactly the people the Équipes drawer lists (`model.teams[key]`, leaders and raiders), by the class of the
  character that is in that team: `p.teamChar[key]` for a household, else the main. Someone in two teams with two
  characters counts in both. So a row's teams don't add up to its Joueurs number, and aren't meant to.
- **The summary:** players with a character online (`Directory.Stats`' `online` rule, without the unlinked), players whose main
  is at the level cap, and the average level of the mains, rounded.
- **« Niveau 60 uniquement »** (the owner, 2026-12-23), at the right of the summary: the table counts only the characters at the level cap
  (a player's main; in a team, the character in it), and so do the lists its counts open (`what.level`). The summary and the
  professions don't change. For the session, unticked at first.
- **Professions:** characters, not players, because an alt's profession counts too. The nine primaries, from the roster's
  `c.profs`, as the list shows them, from every character of the model (`model.charOf`), unlinked ones
  and their alts included. "Connus pour N personnages sur M" says how many characters show at least one profession.
  Cooking, First Aid and Fishing are left out: the roster doesn't give them. The Armory pack isn't read.

## 3. A click shows who

A click on a class name or its count, a cell, a team's name or total, or a profession, goes back to the list showing **only
those characters**.

- `view.who` holds what was clicked, `{ class, team, prof }`, never a list of people: the set is worked out again on each
  refresh, so a roster change keeps it right. For the session only, never saved.
- **One effective state, made once** in `Annuaire.ViewState`: `who` = the set of GUIDs, `mains`, `online` and `cap` false, the sort
  kept. `Directory.Flatten` requires membership of `who` on its existing one-row-per-character path. Whatever reads
  `ShowMains()` for the list shown (the sort tooltip) reads the effective state.
- **The number clicked is the number of character rows**, before any search, for the same roster read.
- **The search:** entering clears it, its box included, so an old one can't hide the people clicked; one typed there narrows the result; leaving
  clears it again. The list starts at the top.
- **Section headers** keep the people in order but are passive: always open, no plus or minus, no online count, no empty section.
  A click never reaches `ToggleSection` or `TogglePerson`, so nothing saved is written, nor `view.lastTeam`. A character stays in its
  person's usual section: one of Orange's leaders is under Direction, and the who line says what is listed.
- The filters' row then shows, in place of the three ticks, that line ("Mage · Parse Orange : 4": the client gives no plural) and a button **Tout
  afficher** that ends it. Going back to Aperçu also ends it, as does a guild change. The saved filters and open sections come back untouched.
- **The Armory sheet** closes whenever this list ends, and when a roster read takes its character out of the set: its selection is
  by row kind, so it would point at no row.
- A zero isn't clickable.
- The rows are the list's own: right-click menu, tooltip, Armory sheet.

## 4. Switching views

- **`/pp` window:** the game's own bottom tabs, **Annuaire** and **Aperçu** (`PanelTabButtonTemplate`, as the bank window). The window's
  clamp insets grow so the tabs stay on screen.
- **Guild window** (since #165 a menu of the views, `docs/PROGRESS-TAB.md` section 3)**:** one more button in the panel's top row, **Aperçu**, which reads **Annuaire** while the overview shows (the owner, 2026-12-23:
  kept over bottom tabs there, to look at again when there are more views). No tab on Blizzard's frame.
- **Each window keeps its own view for the session** (the owner, 2026-12-23; one shared view at first), in `Annuaire`, never saved: each starts on the
  directory. A who list ends when the panel changes window. Both hosts derive their
  controls from it on mount, view change, setting change and language change, the tabs' widths measured again; the hidden host too.
  `openOnDirectory` is unchanged.
- In the overview, the search, the ticks and the list are hidden; Banque, Groupes, Équipes and Versions stay.
- **The guild window's title** is hidden when it doesn't fit beside the buttons; the emblem stays.
- **Switching a view never remounts the panel** (`Mount` closes every drawer, as today):

| Action | Result |
|---|---|
| To Aperçu, `/pp` window | the Armory sheet closes; Équipes or Versions stays, outside |
| To Aperçu, guild window | the sheet closes, and `Drawers.Close(true)`, also for one still sliding shut |
| Équipes or Versions clicked in the overview, guild window | the list, then the drawer, in the same click (Versions reads the Guild Information, which only a click may) |
| Closed and reopened | the window's view kept; the drawers reset by the mount, as today |
| Opened in the other window | that window's own view; a who list ends |
| The switch off, the host hidden or not | the who list and the overview end, the sheet closes, the plain list; the tabs and the button go, the clamp insets back. On again: the list |

## 5. Size

Everything fits without scrolling in both hosts, so there is no scroll frame. The overview's frame is a sibling of `panel.body`
(which starts lower and follows the inside drawer), from `CONTROLS_Y` to `FOOTER_H`. The room, under the top row and above the footer:

- `/pp` window, 640 x 560: about 634 x 470. Maximized, 874 x 610.
- Guild window: `CommunitiesFrame` is 814 x 426, our host 634 x 399, so 634 x 333.

At the least: summary 20, table header 20, nine rows and a total at 18 (180), title and three rows of professions 78, gaps 24:
**322**, 11 to spare in the guild window. Rows grow up to 30 with the room. Across 610: class 120, bar 130, count 40, six teams at 52 (312). Wider, the bar takes
the rest. Team names in the header are the short ones (Gris, Orange...), in the team's text colour.

## 6. Code

- **`Overview.lua`**, pure, loaded alone in tests, after `Versions.lua`: `Overview.Build(model, cap)` → the numbers;
  `Overview.Who(model, what)` → the set of GUIDs. Build counts from the same predicate as Who, so the two can't disagree.
- **`OverviewPanel.lua`**, after `Annuaire.lua`: draws it in the panel's body area, from Blizzard's templates and the roster's art. Its frame is
  built on the first visit.
- **`Annuaire.lua`**: the view state, `Annuaire.ShowView("list" | "overview")`, the who line, the button. **`Window.lua`**: the two tabs.
  **`GuildTab.lua`**: nothing but its refresh. **`Directory.lua`**: `st.who` in `Flatten`. **`ParsePartout.lua`**: the default and `Settings.SetOverview`.
- **Cost:** one pass over the model, on each `Annuaire.Refresh` while the overview shows, instead of `Flatten` and the list's
  provider. No cache, no timer, no event of its own. Nothing is sent or saved but the switch.
- **States:** no model, the list's own notice (loading, offline shown off...); an old complete read, the numbers with the footer's warning.

## 7. The switch

`overview`, **on by default**: it is a view the player chooses to open, it alerts nobody and costs nothing closed. It is one of the Annuaire's
display options, not a module of its own: in Options > Guilde, the Annuaire panel, beside « Afficher les mains » and the default view: « Afficher l'aperçu de la guilde ». Off: no tabs, no button, and the panel goes back to the list.

## 8. Delivery and checks

One PR, in v1.15.0. French first, then English, in `Locale.lua`; README, `docs/ANNUAIRE.md`, CHANGELOG and `Releases.lua` with it.

- **Tests, pure:** every rule of section 2 (a household in two teams, two of its characters naming the same team, an unlinked character and a
  note's alt under it, a class at zero, a missing class, a missing level, nobody to average, no professions); for every cell, the number equals the size of its set and the rows `Flatten` gives, with the online
  and level filters saved on.
- **Tests, panel:** the view in both hosts and moving between them; every row of the table above, a drawer still sliding shut included; a search typed before and during a who list; a passive
  header clicked; the sheet open on an alt when the who list ends; the who line ending each way, the saved filters and sections intact; the
  switch off while the overview or a who list shows; the language changed; everything inside its area at both sizes, in both languages. Mutation-tested.
- **In game:** `/pp`, normal and maximized; the guild window; the longest French labels; another skin (EllesmereUI) on the bottom tabs; an actual
  core's numbers against the Équipes drawer.
