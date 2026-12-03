# Changelog

Les notes de version sont en français d'abord, puis en anglais.
Release notes are in French first, then English.

## v0.2.0

- **L'annuaire de la guilde** : qui est le main de ce personnage, dans quelle équipe de raid il
  joue. Dans l'onglet **Annuaire** de la fenêtre Guilde et communautés, ou dans sa propre fenêtre
  avec `/pp`. Réservé aux membres de la guilde Parse Partout.
- Les sections : Direction, Parse Gris, Vert, Bleu, Mauve, Noir, Raideurs sans équipe, Amis de la
  guilde, et à part les rangs non reconnus et les alts à relier. Lues des rangs et des notes
  publiques (`Parse Vert`, `Main: Prénom Nom`, mais aussi `Alt de Prénom`, ou un nom seul : le
  lien est alors deviné, accents et majuscules ignorés). Les alts sont repliés sous leur main,
  sauf celui qu'il joue en ce moment, qui reste dessous avec sa zone ; le main s'affiche alors en
  ligne. **Afficher les mains** décoché : une ligne par personnage.
- Les colonnes Niv., Personnage, Rang · Équipe, Zone et Métiers, une ligne par personnage :
  l'icône et la couleur de classe, le nom en entier, le rang et l'équipe de la direction, les deux
  métiers de chacun (leur nom quand la fenêtre est agrandie). Au survol, la fiche du personnage.
  Au premier affichage, seule votre équipe est ouverte ; ce que vous ouvrez ou fermez est gardé
  d'une session à l'autre.
- Le clic droit ouvre le menu du jeu pour ce membre (chuchoter, inviter, copier le nom...) ; pour
  un main qui joue un alt, celui de l'alt.
- La fenêtre `/pp` s'agrandit avec son bouton d'agrandissement.
- La recherche (alts et métiers compris), les filtres **Joueurs en ligne**, **Afficher les mains** et
  **Niveau 60 uniquement**, et le tiroir **Équipes** (Encadrement, Raideurs).
- **Versions**, pour la direction : **Vérifier** demande sa version à chaque membre en ligne, et
  **À relancer** liste ceux qui doivent mettre l'addon à jour. La version attendue se lit dans
  les Informations de guilde (`Annuaire=0.2.0`).
- `/pp` est la commande principale ; `/partout` et `/parsepartout` marchent toujours.
- La fenêtre a maintenant l'allure du jeu, avec l'emblème de la guilde en portrait.
- En bas de l'annuaire : le nombre de personnages, de mains et d'alts de la guilde. Les mains
  sont ses comptes, demandés au serveur comme le fait `/guildinfo`, sans rien écrire dans la
  discussion.
- Un bouton sur la minicarte, aussi dans la liste des addons de la minicarte : clic gauche,
  l'annuaire ; clic droit, les options. Son info-bulle compte les joueurs en ligne. Il se cache
  depuis les options.
- L'onglet de l'annuaire vient juste sous celui de la discussion, aussi avec EllesmereUI ou
  ElvUI, qui gardent leur disposition des onglets. **Ouvrir la fenêtre de guilde
  sur l'annuaire** (option, décochée par défaut) en fait la vue par défaut de la fenêtre Guilde et
  communautés.
- Un membre qui atteint le niveau 60 est annoncé dans votre discussion, avec une fanfare ; la
  ligne et le son se coupent chacun dans les options. Rien quand GuildSpy est chargé : il
  l'annonce déjà.

---

- **The guild directory**: who is this character's main, which raid team they're on. In the
  **Annuaire** tab of the Guild & Communities window, or in its own window with `/pp`. For
  members of the Parse Partout guild only.
- Sections: Leadership, the five teams, Raiders without a team, Friends of the guild, and apart
  the unrecognized ranks and the alts to link. Read from ranks and public notes (`Parse Vert`,
  `Main: First Surname`, but also `Alt of First`, or a name alone: the link is then a guess,
  accents and case ignored). Alts fold under their main, but the one being played stays under it
  with its zone, and the main then shows online. **Show mains** unticked: one row per character.
- The Lvl, Character, Rank · Team, Zone and Professions columns, one line per character: the
  class icon and colour, the whole name, the leadership's rank and team, everyone's two
  professions (their names when the window is maximized). Hovering shows the character's card.
  On first open only your team is open; what you open or close is kept between sessions.
- Right-click opens the game's own menu for that member (whisper, invite, copy the name...); for
  a main playing an alt, the alt's.
- The `/pp` window maximizes with its maximize button.
- Search (alts and professions included), the **Online players**, **Show mains** and **Level 60 only** filters,
  and the **Teams** drawer (leaders, raiders).
- **Versions**, for the leadership: **Check** asks every online member for their version, and **To
  follow up** lists who needs to update. The expected version is read from the Guild Information
  (`Annuaire=0.2.0`).
- `/pp` is the main command; `/partout` and `/parsepartout` still work.
- The window now looks like the game's, with the guild's emblem as its portrait.
- At the bottom of the directory: the guild's number of characters, mains and alts. The mains are
  its accounts, asked of the server as `/guildinfo` does, without writing anything in chat.
- A minimap button, also in the minimap's addon list: left-click the directory, right-click the
  options. Its tooltip counts the players online. Hide it from the options.
- The directory's tab comes right under the Chat tab, also with EllesmereUI or ElvUI, which keep
  their tab layout. **Open the guild window on the directory**
  (an option, off by default) makes it the Guild & Communities window's default view.
- A guildmate reaching level 60 is announced in your chat, with a fanfare; the line and the sound
  each turn off in the options. Nothing when GuildSpy is loaded: it announces it already.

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
