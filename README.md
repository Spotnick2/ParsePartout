<p align="center">
  <img src="https://raw.githubusercontent.com/Spotnick2/ParsePartout/main/docs/images/logo.png" alt="Parse Partout : un sac de verre fermé par un anneau doré, une clé dorée suspendue" width="320">
</p>

# Parse Partout

L'addon de la guilde **Parse Partout**, pour **World of Warcraft: Forever**.
*The Parse Partout guild's addon, for World of Warcraft: Forever. [English below](#english).*

> La première fonction est l'**annuaire de la guilde**. D'autres arriveront une à une.

## Ce que fait Parse Partout

- **L'annuaire de la guilde** : qui est le main de ce personnage, dans quelle équipe de raid il
  joue, qui est en ligne et sur quel alt.
- **Versions**, pour la direction : qui a quelle version de l'addon, et qui relancer.
- **Le niveau 60** : quand un membre l'atteint, une ligne dans votre discussion et une fanfare.

Tout cela ne fonctionne que pour les membres de la guilde **Parse Partout** : ailleurs, pas
d'onglet, rien n'est lu ni envoyé, et `/pp` le dit.

<p align="center">
  <img src="https://raw.githubusercontent.com/Spotnick2/ParsePartout/main/docs/screenshots/annuaire.jpg" alt="L'annuaire dans la fenêtre Guilde et communautés : la direction, puis une équipe de raid, avec le niveau, le rang et l'équipe, la zone et les métiers de chacun" width="780">
</p>

## L'annuaire

L'annuaire s'ouvre à deux endroits :
- l'onglet **Annuaire** sur le côté de la fenêtre Guilde et communautés, juste sous celui de la
  discussion (ou sous le dernier onglet, avec une interface qui dispose les onglets à sa façon),
  quand la guilde est sélectionnée ;
- sa propre fenêtre, avec `/pp`, le bouton de la minicarte ou la page d'options. Elle se déplace,
  se ferme avec Échap et s'agrandit avec son bouton d'agrandissement.

**Les sections.** La liste groupe les joueurs : **Direction**, les cinq équipes (**Parse Gris**,
**Parse Orange**, **Parse Bleu**, **Parse Mauve**, **Parse Noir**), **Raideurs sans équipe**, **Amis
de la guilde**, puis, s'il y en a, **Rangs non reconnus** et **Alts à relier**. Au premier
affichage, seule votre équipe est ouverte (celle de votre main si vous jouez un alt). Ce que vous
ouvrez ou fermez est gardé d'une session à l'autre.

**Les colonnes** : **Niv.**, **Personnage**, **Rang · Équipe** (pour la direction : « Conclave ·
Orange »), **Zone** et **Métiers** (les deux métiers de chacun, en icônes, avec leur nom quand la
fenêtre est agrandie). La classe se lit à l'icône et à la couleur du nom. Au survol, chaque ligne
décrit son personnage : sa classe, le main d'un alt, ses alts, ses métiers, sa note. Les noms de
zones, de rangs et de métiers restent ceux du jeu, dans sa langue.

**Trier.** Cliquez sur l'en-tête **Niv.**, **Personnage**, **Rang · Équipe** ou **Zone** pour
trier chaque section par cette colonne : le niveau et le rang du plus haut au plus bas, le nom et
la zone de A à Z. Un second clic inverse l'ordre ; une flèche le montre. Un joueur se classe par
son main (par sa zone, l'alt qu'il joue en ce moment), et ses alts restent dessous, triés eux
aussi. Le tri ne touche pas la Direction : elle reste dans l'ordre des rangs, ou des noms quand
**Afficher les mains** est décoché. Par défaut, la liste est par nom ; votre choix est gardé d'une
session à l'autre.

**Les mains et leurs alts.** Avec **Afficher les mains** (coché par défaut), chaque joueur montre
son main. L'alt qu'il joue en ce moment est juste dessous, avec sa zone, et la flèche déplie les
autres. Le main s'affiche alors en ligne, et son clic droit vise cet alt. Décoché, chaque
personnage a sa propre ligne.

**Chercher et filtrer.** La recherche trouve un personnage, un alt ou un métier (« alchimie »).
Les filtres : **Joueurs en ligne**, **Afficher les mains** et **Niveau 60 uniquement** ; les
en-têtes comptent alors les joueurs en ligne.

**Le clic droit** sur un joueur ouvre le menu du jeu (chuchoter, inviter, copier le nom...).

**Équipes.** Le bouton ouvre un tiroir : choisissez une équipe, et voyez son **Encadrement** et ses
**Raideurs**.

**Le bas de la liste** compte la guilde : ses **personnages**, ses **mains** et leurs **alts** (et
les alts à relier, s'il y en a), et dit quand la liste a été lue. Les mains sont les **comptes**
de la guilde, que seul le serveur connaît : l'annuaire lui pose la question de `/guildinfo` chaque
fois qu'il s'affiche, sans rien écrire dans votre discussion, et de nouveau quand quelqu'un
rejoint ou quitte la guilde. Entre parenthèses, les alts que les notes relient à leur main.

**La vue par défaut.** Cochez **Ouvrir la fenêtre de guilde sur l'annuaire** dans les options : la
fenêtre Guilde et communautés s'ouvre alors sur l'annuaire. Décochée (par défaut), elle s'ouvre
comme d'habitude, et l'onglet de l'annuaire reste à sa place, sous celui de la discussion ou sous
le dernier onglet. Les onglets du jeu restent toujours à un clic.

## Les notes publiques : comment l'annuaire lit la guilde

L'annuaire lit la liste de la guilde et ses **notes publiques**. Rien n'est envoyé ailleurs.

| Note publique | Sens |
|---|---|
| `Parse Orange` (ou `orange`, `Parse Mauve - Tank`, …) | l'équipe du personnage |
| `Main: Prénom Nom` | ce personnage est un alt de *Prénom Nom* (la forme la plus sûre) |
| `Alt de Prénom`, `Alt of Nom`, `Reroll de …` | la même chose, avec le prénom, le nom, ou leur début |
| `Prénom` ou `Nom` seul (`Karuzo`, `Karuzo - alch`) | probablement un alt de ce membre |

- Une note d'équipe doit nommer **une seule** équipe : `Parse Orange/Bleu` ne compte pas.
- `Parse Vert`, l'ancien nom de Parse Orange, compte encore pour Parse Orange, le temps que les
  notes changent.
- Les accents et les majuscules ne comptent pas : `alt de elodie` trouve *Élodie*.
- Une note `Main:` ou `Alt de` qui ne trouve personne, ou plusieurs membres, met l'alt dans
  **Alts à relier**. Une note qui n'est qu'un nom et ne trouve personne (le nom d'un autre jeu)
  reste une simple note.
- Sans la forme `Main: Prénom Nom`, le lien est **deviné** et l'infobulle le dit : en cas
  d'erreur, corrigez la note.
- Seul le main compte pour l'équipe et le rang : un alt suit son main.

| Rang de la guilde | Section |
|---|---|
| Guild Master, Conclave, Officier, Core Lead | **Direction** (et l'Encadrement de l'équipe de leur note) |
| Raider | son équipe, ou **Raideurs sans équipe** |
| Member | **Amis de la guilde**, même avec une note d'équipe |
| un autre rang | **Rangs non reconnus**, jamais classé au hasard |

## Versions (la direction)

Le bouton **Versions** n'apparaît que pour les rangs de la direction. **Vérifier** demande sa
version à chaque membre en ligne qui a l'addon ; chacun répond en privé, par un message d'addon
qui n'apparaît pas dans la discussion. La liste montre **À jour**, **À mettre à jour**, **Sans
réponse** ou la **Dernière version connue**. **À relancer** ne garde que les joueurs en ligne à
relancer : d'abord ceux dont la version est à mettre à jour, puis ceux qui n'ont pas répondu,
à qui demander s'ils ont l'addon.

La version attendue vient du texte **Informations de guilde** : ajoutez-y une ligne
`Annuaire=1.0.0` (ou `ParsePartout=1.0.0`). Sans cette ligne, l'annuaire montre les versions sans
les juger.

## Le niveau 60

Quand un membre de la guilde atteint le **niveau 60**, Parse Partout le dit dans votre
discussion, avec une fanfare : « Nom a atteint le niveau 60, le niveau maximum ! ». Seulement ce
qui se passe pendant que vous jouez : un niveau pris en votre absence n'est jamais annoncé comme
une nouvelle. La ligne et le son se coupent chacun depuis la page d'options. Avec GuildSpy
chargé, c'est lui qui l'annonce : Parse Partout se tait, pour ne pas le dire deux fois.

## Options et commandes

La page d'options : Échap > Options > AddOns > Parse Partout, ou `/pp options`.

| Option | Par défaut |
|---|---|
| **Ouvrir l'annuaire** | un bouton : ouvre sa fenêtre |
| **Bouton de la minicarte** | coché |
| **Annoncer dans la discussion qui atteint le niveau 60** | coché |
| **Jouer un son quand un membre atteint le niveau 60** | coché |
| **Langue** : Celle du jeu, Français ou English | celle du jeu |
| **Afficher les mains** (aussi dans l'annuaire) | coché |
| **Ouvrir la fenêtre de guilde sur l'annuaire** | décoché |

| Commande | |
|---|---|
| `/pp` (ou `/partout`) | ouvrir ou fermer l'annuaire |
| `/pp langue auto/fr/en` | la langue de l'addon (`auto` : celle du jeu) |
| `/pp options` | ouvrir la page d'options |
| `/pp version` | la version de l'addon et celle du jeu |
| `/pp erreurs` | ce qui n'a pas pu se construire ou s'enregistrer (utile dans un rapport de bogue) |
| `/pp aide` | toutes les commandes |

Chaque commande a aussi son nom anglais (`help`, `language`, `failures`).

Le **bouton de la minicarte** (aussi dans la liste des addons de la minicarte) : clic gauche ouvre
ou ferme l'annuaire, clic droit la page d'options. Son info-bulle compte les joueurs en ligne et
la guilde.

**La langue.** Le français est la langue principale de l'addon ; l'anglais est pris en charge
aussi. Par défaut, l'addon suit la langue du jeu : un client français l'affiche en français, tout
autre client en anglais.

## Bon à savoir

- **Seulement dans Parse Partout.** Dans une autre guilde, ou sans guilde, l'addon ne lit et
  n'envoie rien ; `/pp` le dit.
- **Une liste complète, ou la dernière.** L'annuaire n'utilise qu'une liste complète de la
  guilde. Si le jeu n'en donne qu'une partie, il garde la dernière liste complète et le signale.
  La case **Afficher les membres hors ligne** de l'onglet Membres ne change que la liste de
  Blizzard.
- **Les notes sont la source, pas une source sûre.** Selon les droits d'un rang, un membre peut
  parfois réécrire sa propre note publique ; ce point est en cours de mesure. Une version future
  laissera la direction diffuser les équipes et les alts par l'addon.
- **Les liens devinés se trompent parfois.** L'infobulle les signale ; `Main: Prénom Nom` dans la
  note de l'alt règle la question.
- **Les métiers, sans leur niveau** : le jeu ne le donne pas. En combat dans une instance, le jeu
  les cache : l'annuaire garde ceux de la dernière lecture et les relit à la fin du combat.
- **Les mains après une arrivée ou un départ.** Jusqu'à la réponse suivante du serveur, le bas de
  la liste ne montre que les alts reliés. Un `/guildinfo` tapé à la main s'affiche toujours.
- **« Sans réponse » ne veut pas dire « sans l'addon ».** L'annuaire ne dit jamais qu'un joueur
  n'a pas l'addon : il dit seulement qu'il n'a pas répondu à temps.
- **Le niveau 60, à une minute près.** Le jeu ne prévient pas quand un membre prend un niveau :
  l'addon relit la liste de la guilde chaque minute, donc l'annonce peut venir environ une minute
  après.

## Installer

Installez **Parse Partout** depuis [CurseForge](https://www.curseforge.com/projects/1787925) avec
l'application CurseForge, ou téléchargez le zip depuis les
[Releases GitHub](https://github.com/Spotnick2/ParsePartout/releases) et décompressez-le dans le
dossier `Interface\AddOns` de votre dossier de jeu Forever. Puis `/reload`, ou lancez le jeu.

## Bogues et idées

Ouvrez une [issue](https://github.com/Spotnick2/ParsePartout/issues/new/choose), en français ou en
anglais. Pour un bogue, dites ce que vous faisiez, et joignez l'erreur Lua si le jeu en a montré
une, et ce que dit `/pp erreurs`.

## Crédits

Par Spotnick, pour la guilde Parse Partout. L'emblème est l'œuvre de la guilde. Les bibliothèques
incluses gardent leurs auteurs : ChatThrottleLib (Mikk), LibStub, CallbackHandler-1.0 (l'équipe
Ace3), LibDataBroker-1.1 (tekkub), LibDBIcon-1.0 (funkydude) et LibGlass-1.0.

---

## English

The **Parse Partout** guild's addon, for **World of Warcraft: Forever**.

> The first feature is the **guild directory**. Others will land one at a time.

### What Parse Partout does

- **The guild directory**: who is this character's main, which raid team they're on, who's online
  and on which alt.
- **Versions**, for the leadership: who has which version of the addon, and who to follow up.
- **Level 60**: when a guildmate reaches it, a line in your chat and a fanfare.

All of it works only for members of the **Parse Partout** guild: anywhere else there's no tab,
nothing is read or sent, and `/pp` says so.

### The directory

The directory opens in two places:
- the **Annuaire** side tab of the Guild & Communities window, right under the Chat tab (or under
  the last tab, with a UI skin that lays out the tabs its own way), while the guild is selected;
- its own window, with `/pp`, the minimap button or the options page. It moves, closes with Esc,
  and maximizes with its maximize button.

**Sections.** Players are grouped into **Leadership**, the five teams (**Parse Gris**, **Parse
Orange**, **Parse Bleu**, **Parse Mauve**, **Parse Noir**), **Raiders without a team**, **Friends of
the guild**, then, when there are any, **Unrecognized ranks** and **Alts to link**. On first open
only your team is open (your main's, when you play an alt). What you open or close is kept
between sessions.

**Columns**: **Lvl**, **Character**, **Rank · Team** (for the leadership: "Conclave · Orange"),
**Zone** and **Professions** (everyone's two, as icons, with their names when the window is
maximized). The class shows by its icon and the name's colour. Hovering a row describes its
character: its class, an alt's main, its alts, its professions, its note. Zone, rank and
profession names stay the game's, in its language.

**Sorting.** Click the **Lvl**, **Character**, **Rank · Team** or **Zone** header to sort each
section by that column: level and rank highest first, name and zone A to Z. A second click
reverses the order; an arrow shows it. A player sorts by their main (for the zone, by the alt they
play now), and their alts stay under them, sorted too. Sorting leaves Leadership alone: it stays
in rank order, or in name order with **Show mains** unticked. By default the list is by name; your
choice is kept from one session to the next.

**Mains and their alts.** With **Show mains** (ticked by default), each player shows their main.
The alt they play right now sits just under it, with its zone, and the arrow unfolds the others.
The main then shows online, and right-click on it acts on that alt. Unticked, every character has
its own row.

**Search and filters.** The search finds a character, an alt or a profession ("alchemy"). The
filters: **Online players**, **Show mains** and **Level 60 only**; the headers then count the
players online.

**Right-click** a player for the game's own menu (whisper, invite, copy the name...).

**Teams.** The button opens a drawer: pick a team, and see its **Leadership** and its **Raiders**.

**At the bottom**, the directory counts the guild: its **characters**, **mains** and their
**alts** (and the alts to link, if any), and says when the roster was read. The mains are the
guild's **accounts**, which only the server knows: the directory asks it `/guildinfo`'s question
each time it shows, without writing anything in your chat, and again when someone joins or leaves
the guild. In brackets, the alts the notes link to their main.

**The default view.** Tick **Open the guild window on the directory** in the options: the Guild &
Communities window then opens on the directory. Unticked (the default), it opens as usual, and the
directory's tab stays in its place, under the Chat tab or under the last tab. The game's tabs are
always one click away.

### Public notes: how the directory reads the guild

The directory reads the guild roster and its **public notes**. Nothing is sent anywhere else.

| Public note | Meaning |
|---|---|
| `Parse Orange` (or `orange`, `Parse Mauve - Tank`, …) | the character's team |
| `Main: First Surname` | this character is an alt of *First Surname* (the surest form) |
| `Alt de First`, `Alt of Surname`, `Reroll de …` | the same, with the first name, the surname, or their start |
| `First` or `Surname` alone (`Karuzo`, `Karuzo - alch`) | probably an alt of that member |

- A team note must name **exactly one** team: `Parse Orange/Bleu` doesn't count.
- `Parse Vert`, Parse Orange's former name, still counts for Parse Orange while the notes change.
- Accents and case don't count: `alt de elodie` finds *Élodie*.
- A `Main:` or `Alt de` note that finds no one, or several members, puts the alt in **Alts to
  link**. A note that is only a name and finds no one (a name from another game) stays a plain
  note.
- Without the `Main: First Surname` form, the link is **guessed**, and the tooltip says so: if
  it's wrong, fix the note.
- Only the main's team and rank count: an alt follows its main.

| Guild rank | Section |
|---|---|
| Guild Master, Conclave, Officier, Core Lead | **Leadership** (and the Leadership of their note's team) |
| Raider | their team, or **Raiders without a team** |
| Member | **Friends of the guild**, even with a team note |
| any other rank | **Unrecognized ranks**, never sorted by guesswork |

### Versions (the leadership)

The **Versions** button shows only for the leadership's ranks. **Check** asks every online member
who has the addon for their version; each answers privately, by an addon message that doesn't
show in chat. The list shows **Up to date**, **Needs updating**, **No answer** or the **Last known
version**. **To follow up** keeps only the online players to chase: first those whose version
needs updating, then those who didn't answer, to ask whether they have the addon.

The expected version comes from the **Guild Information** text: add a line `Annuaire=1.0.0` (or
`ParsePartout=1.0.0`). Without that line, the directory shows the versions without judging them.

### Level 60

When a guildmate reaches **level 60**, Parse Partout says so in your chat, with a fanfare: "Name
reached level 60, the level cap!". Only what happens while you play: a level gained while you
were away is never announced as news. The line and the sound each turn off on the options page.
With GuildSpy loaded, GuildSpy announces it and Parse Partout stays silent, so it's never said
twice.

### Options and commands

The options page: Esc > Options > AddOns > Parse Partout, or `/pp options`.

| Option | Default |
|---|---|
| **Open the directory** | a button: opens its window |
| **Minimap button** | ticked |
| **Say in chat who reaches level 60** | ticked |
| **Play a sound when a guildmate reaches level 60** | ticked |
| **Language**: The game's, Français or English | the game's |
| **Show mains** (also in the directory) | ticked |
| **Open the guild window on the directory** | unticked |

| Command | |
|---|---|
| `/pp` (or `/partout`) | open or close the directory |
| `/pp language auto/fr/en` | the addon's language (`auto`: the game's) |
| `/pp options` | open the options page |
| `/pp version` | the addon's version and the game's build |
| `/pp failures` | what failed to build or register (useful in a bug report) |
| `/pp help` | every command |

Each command also has its French name (`aide`, `langue`, `erreurs`).

The **minimap button** (also in the minimap's addon list): left-click opens or closes the
directory, right-click the options page. Its tooltip counts the players online and the guild.

**Language.** French is the addon's main language, and English is supported. By default it
follows the game: a French client shows French, any other client English.

### Good to know

- **Only in Parse Partout.** In another guild, or with none, the addon reads and sends nothing;
  `/pp` says so.
- **A complete roster, or the last one.** The directory uses only a complete guild roster. When
  the game gives part of it, it keeps the last complete one and says so. The Roster tab's **Show
  offline members** box only changes Blizzard's own list.
- **Notes are the source, not an authoritative one.** Depending on a rank's permissions, a member
  may be able to rewrite their own public note; that is being measured. A later version will let
  the leadership share teams and alts through the addon.
- **Guessed links can be wrong.** The tooltip flags them; `Main: First Surname` in the alt's note
  settles it.
- **Professions, without their skill level**: the game doesn't give it. In combat in an
  instance the game hides them: the directory keeps the last ones it read and reads them again
  when the fight ends.
- **Mains after someone joins or leaves.** Until the server's next answer, the bottom line shows
  only the linked alts. A `/guildinfo` you type yourself always shows.
- **"No answer" doesn't mean "no addon".** The directory never says a player lacks the addon:
  only that they didn't answer in time.
- **Level 60, within a minute.** The game doesn't tell when a guildmate levels: the addon reads
  the roster again every minute, so the announcement can come about a minute later.

### Install

Install **Parse Partout** from [CurseForge](https://www.curseforge.com/projects/1787925) with the
CurseForge app, or download the zip from
[GitHub Releases](https://github.com/Spotnick2/ParsePartout/releases) and unzip it into the
`Interface\AddOns` folder inside your Forever game folder. Then `/reload`, or start the game.

### Bugs and ideas

Open an [issue](https://github.com/Spotnick2/ParsePartout/issues/new/choose), in French or
English. For a bug, say what you were doing, and add the Lua error if the game showed one, and
what `/pp failures` says.

### Credits

By Spotnick, for the Parse Partout guild. The emblem is the guild's own artwork. The bundled
libraries keep their authors: ChatThrottleLib (Mikk), LibStub, CallbackHandler-1.0 (the Ace3
team), LibDataBroker-1.1 (tekkub), LibDBIcon-1.0 (funkydude) and LibGlass-1.0.

## Développement / Development

Lua 5.1, no build step. The directory uses Blizzard's own templates; [LibGlass](https://github.com/Spotnick2/LibGlass)
stays embedded for a later glass skin. Guild messages go through ChatThrottleLib (v32, vendored
in `Libs\ChatThrottleLib`); the minimap button is LibDataBroker-1.1 and LibDBIcon-1.0, vendored in
`Libs\` with LibStub and CallbackHandler-1.0. Tests: `pwsh tests/run.ps1` (needs `..\LibGlass`; the scaffolding is
[WowTestKit](https://github.com/Spotnick2/WowTestKit)). The directory's rules and the in-game
checklist: [docs/ANNUAIRE.md](docs/ANNUAIRE.md).

## Licence / License

MIT, except the libraries vendored in `Libs\`, which keep their own licences (listed in
LICENSE). The guild's emblem is the guild's own artwork. See [LICENSE](LICENSE).
