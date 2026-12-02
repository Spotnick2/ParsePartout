# Changelog

Les notes de version sont en français d'abord, puis en anglais.
Release notes are in French first, then English.

## v0.2.0

- **L'annuaire de la guilde** : qui est le main de ce personnage, dans quelle équipe de raid il
  joue. Dans l'onglet **Annuaire** de la fenêtre Guilde et communautés, ou dans sa propre fenêtre
  avec `/pp`. Réservé aux membres de la guilde Parse Partout.
- Les sections : Direction, Parse Gris, Vert, Bleu, Mauve, Noir, Raideurs sans équipe, Amis de la
  guilde, et à part les rangs non reconnus et les alts à relier. Lues des rangs et des notes
  publiques (`Parse Vert`, `Main: Prénom Nom`). Les alts sont repliés sous leur main, et
  « Sur *alt* » montre où joue un main hors ligne.
- La recherche (alts compris), les filtres **Joueurs en ligne** et **Niveau 60 uniquement**, et le
  tiroir **Équipes** (Encadrement, Raideurs).
- **Versions**, pour la direction : **Vérifier** demande sa version à chaque membre en ligne, et
  **À relancer** liste ceux qui doivent mettre l'addon à jour. La version attendue se lit dans
  les Informations de guilde (`Annuaire=0.2.0`).
- `/pp` est la commande principale ; `/partout` et `/parsepartout` marchent toujours.
- La fenêtre a maintenant l'allure du jeu, avec l'emblème de la guilde en portrait.

---

- **The guild directory**: who is this character's main, which raid team they're on. In the
  **Annuaire** tab of the Guild & Communities window, or in its own window with `/pp`. For
  members of the Parse Partout guild only.
- Sections: Leadership, the five teams, Raiders without a team, Friends of the guild, and apart
  the unrecognized ranks and the alts to link. Read from ranks and public notes (`Parse Vert`,
  `Main: First Surname`). Alts fold under their main, and "On *alt*" shows where an offline main
  plays.
- Search (alts included), the **Online players** and **Level 60 only** filters, and the **Teams**
  drawer (leaders, raiders).
- **Versions**, for the leadership: **Check** asks every online member for their version, and **To
  follow up** lists who needs to update. The expected version is read from the Guild Information
  (`Annuaire=0.2.0`).
- `/pp` is the main command; `/partout` and `/parsepartout` still work.
- The window now looks like the game's, with the guild's emblem as its portrait.

## v0.1.0

- Premier squelette : l'addon se charge, `/partout` ouvre sa fenêtre de verre (vide pour
  l'instant), `/partout aide` liste les commandes, et une page d'options (Échap > Options >
  AddOns > Parse Partout).
- Français d'abord, anglais aussi : l'addon suit la langue du jeu, ou celle choisie avec
  `/partout langue fr/en` ou sur la page d'options.

---

- First skeleton: the addon loads, `/partout` opens its glass window (empty for now),
  `/partout help` lists the commands, and an options page (Esc > Options > AddOns > Parse Partout).
- French first, English too: the addon follows the game's language, or the one chosen with
  `/partout language fr/en` or on the options page.
