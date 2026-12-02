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
- l'onglet **Annuaire** sur le côté de la fenêtre Guilde et communautés, quand la guilde est
  sélectionnée ;
- sa propre fenêtre, avec `/pp`.

La liste groupe les joueurs par section : **Direction**, les cinq équipes (**Parse Gris**,
**Parse Vert**, **Parse Bleu**, **Parse Mauve**, **Parse Noir**), **Raideurs sans équipe**, **Amis
de la guilde**, puis, s'il y en a, **Rangs non reconnus** et **Alts à relier**. Chaque joueur
montre son main, avec ses alts repliés dessous. Un main hors ligne dont un alt est en ligne
affiche « Sur *l'alt* » et sa zone. La recherche trouve aussi les alts. Deux filtres : **Joueurs
en ligne** et **Niveau 60 uniquement**. Les noms de classes, de zones et de rangs restent ceux du
jeu, dans sa langue.

Le bouton **Équipes** ouvre un tiroir par équipe : son **Encadrement** et ses **Raideurs**.

### Les notes publiques : comment l'annuaire lit la guilde

L'annuaire lit seulement la liste de la guilde et les **notes publiques**. Rien n'est envoyé
ailleurs.

| Note publique | Sens |
|---|---|
| `Parse Vert` (ou `vert`, `Parse Mauve - Tank`, …) | l'équipe du personnage |
| `Main: Prénom Nom` | ce personnage est un alt de *Prénom Nom* |

- Une note d'équipe doit nommer **une seule** équipe : `Parse Vert/Bleu` ne compte pas.
- Une note d'alt doit nommer exactement un membre de la guilde, avec son nom complet. Sinon
  l'alt va dans **Alts à relier** : l'annuaire ne devine jamais.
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
any, **Unrecognized ranks** and **Alts to link**. Each player shows their main, with their alts
folded under it. An offline main with an online alt shows "On *the alt*" and its zone. The search
finds alts too. There are two filters: **Online players** and **Level 60 only**. Class, zone and
rank names stay the game's, in its language. The **Teams** drawer lists a team's leaders and
raiders.

**Public notes** are the only source: `Parse Vert` (exactly one team word) sets the team,
`Main: First Surname` (exactly one guild member, full name) makes the character an alt. Anything
else goes to **Alts to link**: the directory never guesses. Only the main's rank and note count.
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

**Language:** French is the addon's main language, and English is supported. By default it
follows the game: a French client shows French, any other client English. `/pp language fr` or
`en` forces one.

**Bugs and ideas:** open an [issue](https://github.com/Spotnick2/ParsePartout/issues/new/choose),
in French or English.

## Développement / Development

Lua 5.1, no build step. The directory uses Blizzard's own templates; [LibGlass](https://github.com/Spotnick2/LibGlass)
stays embedded for a later glass skin. Guild messages go through ChatThrottleLib (v32, vendored
in `Libs\ChatThrottleLib`). Tests: `pwsh tests/run.ps1` (needs `..\LibGlass`; the scaffolding is
[WowTestKit](https://github.com/Spotnick2/WowTestKit)). The directory's rules and the in-game
checklist: [docs/ANNUAIRE.md](docs/ANNUAIRE.md).

## Licence / License

MIT, except `Libs\ChatThrottleLib`, which its author released into the public domain. The guild's
emblem is the guild's own artwork. See [LICENSE](LICENSE).
