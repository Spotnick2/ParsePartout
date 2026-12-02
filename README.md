<p align="center">
  <img src="https://raw.githubusercontent.com/Spotnick2/ParsePartout/main/docs/images/logo.png" alt="Parse Partout : un sac de verre fermé par un anneau doré, une clé dorée suspendue" width="320">
</p>

# Parse Partout

L'addon de la guilde **Parse Partout**, pour **World of Warcraft: Forever**.
*The Parse Partout guild's addon, for World of Warcraft: Forever. [English below](#english).*

> **En construction.** La première fonction est l'**annuaire de la guilde**. Les autres arrivent
> une à une.

## L'annuaire

L'annuaire répond vite à trois questions : **qui est le main de ce personnage**, **dans quelle
équipe de raid il joue**, et **qui doit mettre l'addon à jour**.

Il ne fonctionne que pour les membres de la guilde **Parse Partout** : ailleurs, pas d'onglet, rien
n'est lu ni envoyé, et `/pp` le dit. Il s'ouvre à deux endroits :
- l'onglet **Annuaire** sur le côté de la fenêtre Guilde et communautés, juste sous celui de la
  discussion, quand la guilde est sélectionnée ;
- sa propre fenêtre, avec `/pp`.

La liste groupe les joueurs par section : **Direction**, les cinq équipes (**Parse Gris**,
**Parse Vert**, **Parse Bleu**, **Parse Mauve**, **Parse Noir**), **Raideurs sans équipe**, **Amis
de la guilde**, puis, s'il y en a, **Rangs non reconnus** et **Alts à relier**. Les colonnes :
**Niv.**, **Personnage**, **Rang · Équipe** (la direction : « Conclave · Vert »), **Zone** et
**Métiers** (les deux métiers de chacun, en icônes, avec leur nom quand la fenêtre est agrandie ;
le jeu ne donne pas leur niveau). Avec **Afficher les mains** (coché par défaut), chaque joueur
montre son main ; l'alt qu'il joue en ce moment est juste dessous, avec sa zone, et la flèche
déplie les autres. Le main s'affiche alors en ligne, et son clic droit vise cet alt. Décoché,
chaque personnage a sa propre ligne. Au survol, chaque ligne décrit son personnage (le main d'un
alt, ses métiers...). La recherche trouve les alts, et aussi les métiers (« alchimie »). Les
filtres : **Joueurs en ligne**, **Afficher les mains** et **Niveau 60 uniquement** ; les en-têtes
comptent alors les joueurs en ligne. Les noms de zones, de rangs et de métiers restent ceux du jeu,
dans sa langue ; la classe se lit à l'icône et à la couleur du nom (et en entier au survol).

Au premier affichage, seule votre équipe est ouverte (celle de votre main si vous jouez un alt).
Ce que vous ouvrez ou fermez est gardé d'une session à l'autre. Le clic droit sur un joueur ouvre
le menu du jeu (chuchoter, inviter, copier le nom...). **Afficher les mains** est aussi sur la
page d'options (Échap > Options > AddOns > Parse Partout). La fenêtre `/pp` s'agrandit avec son
bouton d'agrandissement.

En bas de la liste, l'annuaire compte la guilde : ses **personnages**, ses **mains** et leurs
**alts** (et les alts à relier, s'il y en a), et dit quand la liste a été lue. Les mains sont les
**comptes** de la guilde, que seul le serveur connaît : l'annuaire lui pose la question de
`/guildinfo` chaque fois qu'il s'affiche, sans rien écrire dans votre discussion, et de nouveau
quand quelqu'un rejoint ou quitte la guilde. Entre parenthèses, les alts que les notes relient à
leur main.

Pour en faire la vue par défaut de la guilde, cochez **Ouvrir la fenêtre de guilde sur
l'annuaire** dans les options : la fenêtre Guilde et communautés s'ouvre alors sur l'annuaire. Les
onglets du jeu restent à un clic.

Le bouton **Équipes** ouvre un tiroir par équipe : son **Encadrement** et ses **Raideurs**.

### Les notes publiques : comment l'annuaire lit la guilde

L'annuaire lit seulement la liste de la guilde et les **notes publiques**. Rien n'est envoyé
ailleurs.

| Note publique | Sens |
|---|---|
| `Parse Vert` (ou `vert`, `Parse Mauve - Tank`, …) | l'équipe du personnage |
| `Main: Prénom Nom` | ce personnage est un alt de *Prénom Nom* (la forme la plus sûre) |
| `Alt de Prénom`, `Alt of Nom`, `Reroll de …` | la même chose, avec le prénom, le nom, ou leur début |
| `Prénom` ou `Nom` seul (`Karuzo`, `Karuzo - alch`) | probablement un alt de ce membre |

- Une note d'équipe doit nommer **une seule** équipe : `Parse Vert/Bleu` ne compte pas.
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

L'annuaire n'utilise qu'une liste complète de la guilde. Si le jeu n'en donne qu'une partie, il
garde la dernière liste complète et le signale. La case **Afficher les membres hors ligne** de
l'onglet Membres ne change que l'affichage de Blizzard, pas l'annuaire.

> **Pour la direction.** Selon les droits d'un rang, un membre peut parfois réécrire sa propre
> note publique. Ce point est en cours de mesure. En attendant, les notes servent de base au
> prototype, mais pas de source sûre. Une version future laissera la direction diffuser les
> équipes et les alts par l'addon.

### Versions (la direction)

Le bouton **Versions** sert à la direction : **Vérifier** demande sa version à chaque membre en
ligne qui a l'addon. Chacun répond en privé, discrètement. La liste montre **À jour**, **À mettre à
jour**, **Sans réponse** ou la **Dernière version connue**. **À relancer** ne garde que les
joueurs en ligne à relancer.

La version attendue vient du texte **Informations de guilde** : ajoutez-y une ligne
`Annuaire=0.2.0` (ou `ParsePartout=0.2.0`). Sans cette ligne, l'annuaire montre les versions sans
les juger.

## Installer

Installez **Parse Partout** depuis [CurseForge](https://www.curseforge.com/projects/1787925) avec
l'application CurseForge, ou téléchargez le zip depuis les
[Releases GitHub](https://github.com/Spotnick2/ParsePartout/releases) et décompressez-le dans le
dossier `Interface\AddOns` de votre dossier de jeu Forever. Puis `/reload`, ou lancez le jeu.

## Commandes

| Commande | |
|---|---|
| `/pp` (ou `/partout`) | ouvrir ou fermer l'annuaire |
| `/pp langue auto/fr/en` | la langue de l'addon (`auto` : celle du jeu) |
| `/pp options` | ouvrir la page d'options (Échap > Options > AddOns > Parse Partout) |
| `/pp aide` | toutes les commandes |

Chaque commande a aussi son nom anglais (`help`, `language`, `failures`).

Le **bouton de la minicarte** (aussi dans la liste des addons de la minicarte) : clic gauche ouvre
ou ferme l'annuaire, clic droit la page d'options. Son info-bulle compte les joueurs en ligne et
la guilde. Pour le cacher : **Bouton de la minicarte**, sur la page d'options.

Quand un membre de la guilde atteint le **niveau 60**, Parse Partout le dit dans votre
discussion, avec une fanfare : « Nom a atteint le niveau 60, le niveau maximum ! ». Seulement ce
qui se passe pendant que vous jouez : un niveau pris en votre absence n'est jamais annoncé comme
une nouvelle. La ligne et le son se coupent chacun depuis la page d'options. Avec GuildSpy
chargé, c'est lui qui l'annonce : Parse Partout se tait, pour ne pas le dire deux fois.

## Langue

Le français est la langue principale de l'addon ; l'anglais est pris en charge aussi. Par défaut,
l'addon suit la langue du jeu : un client français l'affiche en français, tout autre client en
anglais. `/pp langue fr` ou `en` impose une langue, quelle que soit celle du jeu.

## Bogues et idées

Ouvrez une [issue](https://github.com/Spotnick2/ParsePartout/issues/new/choose), en français ou en
anglais.

---

## English

The **Parse Partout** guild's addon, for **World of Warcraft: Forever**.

> **Work in progress.** The first feature is the **guild directory**. The others land one at a
> time.

**The directory** answers three questions fast: **who is this character's main**, **which raid team
they're on**, and **who needs to update the addon**. It works only for members of the **Parse
Partout** guild: anywhere else there's no tab, nothing is read or sent, and `/pp` says so. It
opens in two places: the **Annuaire** side
tab of the Guild & Communities window (while the guild is selected), and its own window with
`/pp`.

Players are grouped into **Leadership**, the five teams (**Parse Gris**, **Vert**, **Bleu**,
**Mauve**, **Noir**), **Raiders without a team**, **Friends of the guild**, then, when there are
any, **Unrecognized ranks** and **Alts to link**. The columns: **Lvl**, **Character**, **Rank ·
Team** (the leadership: "Conclave · Vert"), **Zone** and **Professions** (everyone's two, as
icons, with their names when the window is maximized; the game doesn't give their skill level).
With **Show mains** (ticked by default), each player shows their main; the alt they play right
now sits just under it, with its zone, and the arrow unfolds the others. The main then shows
online, and right-click on it acts on that alt. Unticked, every character has its own row.
Hovering a row describes its character (an alt's main, its professions...). The search finds
alts, and professions too ("alchemy"). The filters: **Online players**, **Show mains** and
**Level 60 only**; the headers then count the players online. Zone, rank and profession names stay
the game's, in its language; the class shows by its icon and the name's colour (spelled out on
hover). The **Teams** drawer lists a team's leaders and
raiders.

On first open only your team is open (your main's, when you play an alt); what you open or close
is kept between sessions. Right-click a player for the game's own menu (whisper, invite, copy the
name...). **Show mains** is on the options page too (Esc > Options > AddOns > Parse Partout). The
`/pp` window maximizes with its maximize button. At the bottom, the directory counts the guild:
its **characters**, **mains** and their **alts** (and the alts to link, if any), and says when the
roster was read. The mains are the guild's **accounts**, which only the server knows: the directory
asks it `/guildinfo`'s question each time it shows, without writing anything in your chat, and
again when someone joins or leaves the guild. In brackets, the alts the notes link to their main.
To make it the guild's default view, tick **Open the guild window on the
directory** in the options: the Guild & Communities window then opens on the directory. The game's
tabs stay one click away.

**Public notes** are the only source: `Parse Vert` (exactly one team word) sets the team, and
`Main: First Surname` makes the character an alt. The directory also reads the notes members
actually write: `Alt de X`, `Alt of X`, `Reroll de X`, and a note that is only a name (`Karuzo`,
`Karuzo - alch`), where X is a first name, a surname, or their start; accents and case don't
count. A `Main:` or `Alt de` note that finds no one, or several members, goes to **Alts to
link**; a note that is only a name and finds no one stays a plain note. Any link that isn't
`Main: First Surname` is a **guess**, and the tooltip says so. Only the main's rank and note
count.
Ranks: Guild Master, Conclave, Officier and Core Lead lead; Raider goes to their team; Member is a
friend of the guild; any other rank is shown apart. The directory uses only a complete roster:
when the game gives part of it, it keeps the last complete one and says so. Blizzard's **Show
offline members** box only changes Blizzard's own list.

> **For the leadership.** Depending on a rank's permissions, a member may be able to rewrite
> their own public note. That is being measured. Until then, notes are the prototype's source,
> not an authoritative one. A later version will let the leadership share teams and alts through
> the addon.

**Versions** (for the leadership): **Check** asks every online member who has the addon for their
version, by a quiet whisper. The list shows **Up to date**, **Needs updating**, **No answer** or the
**Last known version**. **To follow up** keeps only the online players to chase. The expected
version comes from the **Guild Information** text: add a line `Annuaire=0.2.0` (or
`ParsePartout=0.2.0`).

**Install** from [CurseForge](https://www.curseforge.com/projects/1787925) with the CurseForge app, or
download the zip from [GitHub Releases](https://github.com/Spotnick2/ParsePartout/releases) and
unzip it into the `Interface\AddOns` folder inside your Forever game folder.

**Commands:** `/pp` (or `/partout`) opens or closes the directory, `/pp language auto/fr/en` sets
the addon's language, `/pp options` opens the options page, `/pp help` lists them all. Each
command also has its French name (`aide`, `langue`, `erreurs`).

**Minimap button** (also in the minimap's addon list): left-click opens or closes the directory,
right-click the options page. Its tooltip counts the players online and the guild. To hide it:
**Minimap button**, on the options page.

When a guildmate reaches **level 60**, Parse Partout says so in your chat, with a fanfare: "Name
reached level 60, the level cap!". Only what happens while you play: a level gained while you
were away is never announced as news. The line and the sound each turn off on the options page.
With GuildSpy loaded, GuildSpy announces it and Parse Partout stays silent, so it's never said
twice.

**Language:** French is the addon's main language, and English is supported. By default it
follows the game: a French client shows French, any other client English. `/pp language fr` or
`en` forces one.

**Bugs and ideas:** open an [issue](https://github.com/Spotnick2/ParsePartout/issues/new/choose),
in French or English.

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
