<p align="center">
  <img src="https://raw.githubusercontent.com/Spotnick2/ParsePartout/main/docs/images/logo.png" alt="Parse Partout : un sac de verre fermé par un anneau doré, une clé dorée suspendue" width="320">
</p>

# Parse Partout

L'addon de la guilde **Parse Partout**, pour **World of Warcraft: Forever**.
*The Parse Partout guild's addon, for World of Warcraft: Forever. [English below](#english).*

> L'**annuaire de la guilde**, les **groupes de la guilde**, les **artisans de la guilde**, les
> **invitations de raid** et les **banques de la guilde**, dans les fenêtres du jeu, et la
> **barre d'outils de raid**. D'autres fonctions arriveront une à une.

## Ce que fait Parse Partout

- **L'annuaire de la guilde** : qui est le main de ce personnage, dans quelle équipe de raid il
  joue, qui est en ligne et sur quel alt.
- **L'Armurerie**, avec un second addon à installer : dans l'annuaire, les vrais niveaux de métier,
  les recettes et le portrait de chaque membre, et d'un clic, sa fiche : son équipement et ses
  talents, même hors ligne. Tout vient de l'Armurerie de Blizzard.
- **Les artisans de la guilde** : un onglet dans la fenêtre des métiers, pour savoir qui, dans la
  guilde, sait fabriquer un objet, et lui chuchoter.
- **Les groupes de la guilde** : un onglet dans la recherche de groupe du jeu, pour monter un
  groupe entre membres de la guilde avant d'aller chercher ailleurs.
- **Rejoindre un ami ou un membre de la guilde** : un onglet dans la fenêtre Social montre ceux qui
  sont inscrits dans la recherche de groupe du jeu, pour demander à les rejoindre.
- **Les invitations de raid** : un onglet dans la fenêtre Social, pour qu'un meneur avertisse puis
  invite son core, et qu'un raider invite les siens d'un clic.
- **Les banques** : la banque de la guilde et celle de votre core, de n'importe où, dans le décor
  du coffre de guilde du jeu.
- **Les aides de raid et de donjon** : une extension chargée seulement là où l'une de ses aides
  est active. Le rappel de réparer en entrant dans un raid ; la **barre d'outils de raid**
  (marques, marqueurs au sol, appel, pull, signaux) ; les **buffs manquants**, annoncés à
  l'appel ; **vos buffs**, et à qui ils manquent ; **qui n'est pas prêt**, pour le chef de raid ; **vos consommables**, vérifiés à l'appel ; le **Réal de Terremine terni** laissé sur
  un boss de donjon ; le **butin des boss** de raid, montré à tous.
- **Versions**, pour la direction : qui a quelle version de l'addon, et qui relancer.
- **Le niveau 60** : quand un membre l'atteint, une ligne dans votre discussion et une fanfare.
- **La guilde sur la carte du monde** : combien de membres sont en ligne dans chaque zone, et qui.
- **Les noms d'objets**, sur demande : dans l'infobulle d'un objet, son nom en anglais (ou en
  français, si votre jeu est en anglais).
- **Les mises à jour** : une ligne quand une version plus récente est sortie, et une fenêtre des
  nouveautés après chaque mise à jour.

Tout cela ne fonctionne que pour les membres de la guilde **Parse Partout** : ailleurs, pas
d'onglet, rien n'est lu ni envoyé, et `/pp` le dit. Seuls les noms d'objets et les aides de raid
marchent partout, et, sur tout personnage hors de Parse Partout, les relevés de banque que votre
compte a faits ou reçus.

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

**Les sections.** La liste groupe les joueurs : **Direction**, les six équipes (**Parse Gris**,
**Parse Orange**, **Parse Bleu**, **Parse Mauve**, **Parse Noir**, **Parse Vert**), **Raideurs sans équipe**, **Amis
de la guilde**, puis, s'il y en a, **Rangs non reconnus** et **Alts à relier**. Au premier
affichage, seule votre équipe est ouverte (celle de votre main si vous jouez un alt). Ce que vous
ouvrez ou fermez est gardé d'une session à l'autre.

**Les colonnes** : **Niv.**, **Personnage**, **Rang · Équipe** (pour la direction : « Conclave ·
Orange »), **Zone** et **Métiers** (les deux métiers de chacun, en icônes, avec leur nom quand la
fenêtre est agrandie). La classe se lit à l'icône et à la couleur du nom. Au survol, chaque ligne
décrit son personnage : sa race et sa classe, le main d'un alt, ses alts, ses métiers, sa note. Les noms de
zones, de races, de rangs et de métiers restent ceux du jeu, dans sa langue.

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
Les filtres : **Joueurs en ligne**, **Afficher les mains**, **Niveau 60 uniquement** (« Niveau 60 » quand la
place manque) et **Mon niveau ±5** : ceux qui jouent en ce moment un personnage à cinq niveaux du vôtre
ou moins, alts compris. Les en-têtes comptent alors les joueurs en ligne.

**Le clic droit** sur un joueur ouvre le menu du jeu (chuchoter, inviter, copier le nom...). Il marche
aussi dans les tiroirs **Équipes** et **Versions**, en haut de la fiche de l'Armurerie, sur les artisans
et dans les **Invitations de raid**.

**Équipes.** Le bouton ouvre un tiroir : choisissez une équipe, et voyez son **Encadrement** et ses
**Raideurs**.

**L'aperçu.** Une seconde vue de l'annuaire : l'onglet **Aperçu** sous la fenêtre de `/pp`, ou le
menu des vues dans la fenêtre de guilde. Un tableau donne, pour chaque classe, le nombre de
joueurs dans la guilde et dans chaque équipe ; dessous, combien de personnages ont chaque métier.
Cliquez sur un nombre : l'annuaire montre ces personnages, et **Tout afficher** revient à la liste
complète. Un joueur compte par la classe de son main ; dans une équipe, par le personnage qui en
fait partie. Un alt que rien ne relie à son main compte comme un joueur.
Les alts à relier ne comptent pas parmi les joueurs.
Cochez **Niveau 60 uniquement** pour ne compter que les personnages de niveau 60 dans le tableau.

**La progression.** Une autre vue de l'annuaire, quand **Parse Partout Armurerie** est installé
(« L'Armurerie », plus bas) : l'onglet **Progression** sous la fenêtre de `/pp`, ou le menu des vues dans la fenêtre
de guilde. Pour chaque raid, les boss tués par la guilde et ses rangs (monde, région, serveur). Cliquez sur
un raid : le tableau montre la guilde et chaque équipe, un carré par boss, et le dernier boss que
l'équipe a tenté sans le tuer. Survolez un carré pour le nom du boss. Les données viennent de
[Warcraft Logs](https://forever.warcraftlogs.com/guild/id/835737), une fois par jour. **Une équipe
compte seulement les logs publics envoyés sous son nom** ; sans log, elle dit « Aucun log ».
**Voir sur Warcraft Logs**, ou un clic sur le nom d'une équipe, donne l'adresse de la page à copier.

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

L'annuaire lit la liste de la guilde et ses **notes publiques**, et les liens que l'addon partage
dans la guilde (« Vos alts », plus bas). Rien n'est envoyé ailleurs.

| Note publique | Sens |
|---|---|
| `Parse Orange` (ou `orange`, `Parse Mauve - Tank`, …) | l'équipe du personnage |
| `Main: Prénom Nom` | ce personnage est un alt de *Prénom Nom* (la forme la plus sûre) |
| `Alt de Prénom`, `Alt of Nom`, `Reroll de …` | la même chose, avec le prénom, le nom, ou leur début |
| `Prénom` ou `Nom` seul (`Karuzo`, `Karuzo - alch`) | probablement un alt de ce membre |

- Une note d'équipe doit nommer **une seule** équipe : `Parse Orange/Bleu` ne compte pas.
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

## Vos alts, reconnus par l'addon

Parse Partout reconnaît vos personnages tout seul, sans note :
- ceux du **même compte** : chaque personnage sur lequel vous vous connectez ;
- ceux de vos **autres comptes WoW du même Battle.net**, quand deux de vos comptes sont en ligne
  en même temps (le jeu ne le dit que pour un personnage connecté).

**À faire :** connectez-vous une minute ou deux sur chacun de vos personnages, hors combat. Chacun
confirme le lien lui-même, et un membre ne reçoit cette confirmation que s'il est en ligne en même
temps que ce personnage : les liens arrivent donc peu à peu. S'il en manque un, repassez sur les
autres : ils ne le connaissaient pas encore à leur dernière connexion.

Il les partage avec la guilde : dans l'annuaire d'un membre qui a la 1.9.0 ou une version plus
récente, ils deviennent une seule personne dès qu'il a reçu la confirmation de chacun, et l'infobulle dit **« Lien confirmé par l'addon »**.
Un lien ne compte que si chaque personnage le confirme lui-même : personne ne peut s'ajouter à vous.

- Votre personnage principal, et ceux qui ne sont pas à vous : Options > Parse Partout >
  **Alts et discussion**. Le bouton rond choisit le principal (**Automatique** : le rang le plus élevé) ;
  **Pas à moi** retire un personnage pour de bon, **Annuler** le ramène.
- Un joueur dans deux équipes (un raideur Bleu et un meneur Orange, par exemple) paraît une seule
  fois dans l'annuaire, et dans ses deux équipes au tiroir **Équipes**. Les invitations de raid
  invitent le personnage de l'équipe.
- Le rang et la section d'une personne viennent de son personnage le plus haut gradé, quel que
  soit le principal choisi.
- Rien n'est envoyé ni lu en combat. AltStable, s'il est installé, aide aussi, mais l'addon n'en
  a pas besoin.
- Décochez **Partager mes personnages avec la guilde** pour arrêter. Le lien de ce personnage
  est retiré tout de suite, celui de chacun des autres **de ce compte WoW** à sa prochaine connexion,
  et votre annuaire revient aux notes. Le réglage est propre à chaque compte WoW : décochez la case
  sur chacun de ceux où vous voulez arrêter. Un membre hors ligne à ce moment garde l'ancien lien jusqu'à ce qu'un plus
  récent lui parvienne.
- Les notes publiques restent la règle pour tous ceux qui n'ont pas l'addon.

## Le main dans la discussion

Optionnel : Options > Parse Partout > **Alts et discussion**, **Afficher le main d'un membre qui parle
sur un alt**. Quand un membre parle sur un alt, son main suit son nom :
`[Ombrelune Vaillefer (Garance)] : on part dans 5 ?`

- Seulement les liens sûrs : ceux que l'addon a confirmés, et les notes `Main: Prénom Nom`.
  Jamais un lien deviné, jamais vos propres messages.
- Partout (guilde, chuchotements, groupe, raid, dire, crier, canaux) ou seulement la guilde et
  les officiers ; aussi quand un membre se connecte ou se déconnecte, quitte la guilde ou en est
  renvoyé. Pour un nouveau membre, une ligne dit de qui il est l'alt dès que le lien est sûr (son
  addon l'a confirmé, ou sa note le dit), jusqu'à 30 minutes après son arrivée.
- Le nom du main : son prénom, son nom complet, ou les deux prénoms, avec un aperçu.

## L'Armurerie

Le jeu ne donne ni le niveau d'un métier ni les recettes d'un membre. L'Armurerie de Blizzard,
si : **Parse Partout Armurerie** est un second addon, à installer en plus, qui les apporte à
l'annuaire. **Il n'apparaît pas dans la recherche de CurseForge** : ouvrez [sa page](https://www.curseforge.com/wow/addons/parse-partout-armurerie) et
installez-le de là.

Avec lui, au survol d'un membre, l'infobulle de l'annuaire donne aussi :
- ses métiers avec leur niveau (« Métiers : Alchimie 300/300, Herboristerie 300/300 »), et ses
  métiers secondaires (cuisine, secourisme, pêche) ;
- le nombre de recettes qu'il connaît ;
- son portrait, celui de l'Armurerie.

**La fiche.** Un clic sur un membre ouvre sa fiche à côté de la fenêtre : celle du personnage que
montre la ligne (le main pour un joueur, l'alt pour la ligne d'un alt). Un clic sur une autre
ligne passe à ce membre, un second clic sur la même la ferme ; la flèche d'un joueur déplie
toujours ses alts.
- En haut, son nom, « Niveau 60 Troll Voleur » (les noms du jeu, dans sa langue), puis son rang et
  son équipe.
- **L'équipement** par section (armure, accessoires, armes), avec les enchantements : l'infobulle
  de chaque objet est celle du jeu, Maj-clic le met dans la discussion, Ctrl-clic l'essaie.
- **Les talents** : ses trois arbres et leurs points. Au survol, les talents appris ; un clic
  dessine l'arbre comme dans Classic, chaque talent à son rang, avec son texte au survol.
  « Équipement » y ramène. Un membre qui a deux spécialisations a un bouton pour chacune, l'active
  cochée.
- En bas, l'âge des relevés de l'Armurerie, celui de l'équipement et celui des talents (un seul
  quand ils sont pareils).

Il faut le pack du 11 décembre 2026 ou plus récent ; sans lui, un clic replie la ligne comme
avant. L'option **Fiche de l'Armurerie** (page Guilde) la désactive.

<p align="center">
  <img src="https://raw.githubusercontent.com/Spotnick2/ParsePartout/main/docs/screenshots/armory-sheet.png" alt="La fiche de l'Armurerie à côté de l'annuaire (un client anglais, noms cachés) : un paladin mort-vivant de niveau 60, raider d'Orange, ses deux spécialisations, et son arbre Vindicte dessiné, chaque talent à son rang" width="780">
</p>

**Ses données** viennent de l'Armurerie de Blizzard, par l'API de Battle.net. Le pack est refait
chaque jour, et une nouvelle version sort quand ses données ont changé, au moins tous les 14
jours ; sa version est leur date (`2026.12.04` : le 4 décembre 2026). Le bas de la liste dit de
quand elles datent (« Armurerie : 4 déc. »). Après 15 jours, la mention passe à l'orange
(« Armurerie : il y a 16 jours ») : votre copie, ou le pack lui-même, n'est plus à jour. Après 30
jours, Parse Partout ne l'affiche plus.

**Sans le pack,** l'annuaire fonctionne comme avant. Parse Partout le charge la première fois que
l'annuaire s'affiche (à la fin du combat si vous êtes en combat), et `/pp erreurs` dit ce qu'il en
est (« Armurerie : pack non installé », « pack du 4 déc. chargé »). L'option **Données de
l'Armurerie** (page Guilde) le laisse de côté.

**Ce que publie le pack.** N'importe qui peut télécharger un addon sur CurseForge. Pour chaque
membre de la guilde de niveau 10 ou plus, le pack contient son numéro sur l'Armurerie, ses métiers
et leur niveau, ses recettes connues, le portrait que l'Armurerie fait de lui, et son équipement
(sans la chemise ni le tabard) et ses talents, ceux de ses deux spécialisations, avec la date de
chacun de ces deux relevés. Il ne contient
aucun nom. Mais chaque numéro mène à un personnage sur l'Armurerie publique : lu avec l'API
publique, le pack dit qui fait partie de Parse Partout et ce qu'il fabrique. Tout cela est déjà
public sur l'Armurerie, un personnage à la fois ; le pack le rassemble pour la guilde.
- **Pour ne plus y figurer,** chuchotez à un officier ou écrivez-lui sur le Discord. Vos
  personnages sont retirés du prochain pack, le jour même, et les versions qui les contenaient
  sont supprimées de CurseForge.
- Les copies déjà téléchargées ne peuvent pas être reprises, mais Parse Partout cesse de montrer
  un pack après 30 jours.
- Seule la version la plus récente reste en ligne.

## Les artisans de la guilde

<p align="center">
  <img src="https://raw.githubusercontent.com/Spotnick2/ParsePartout/main/docs/screenshots/crafters.png" alt="Les artisans de la guilde dans la fenêtre des métiers (un client anglais, les noms masqués) : les enchantements de collier, et le tiroir de l'un d'eux, avec ses composants et ses cinq artisans, dont un en ligne avec Chuchoter" width="780">
</p>

Qui, dans la guilde, sait fabriquer cet objet ? L'onglet **Artisans de la guilde**, sur le côté de
la fenêtre des métiers du jeu, sous ceux de Blizzard, répond avec le pack **Parse Partout
Armurerie** (plus haut).

**La liste** contient tout ce que les métiers fabriquent, rangé par catégories comme à l'hôtel des
ventes (armes, armures par matière puis par emplacement, consommables…) ; **Enchantements** se
range par emplacement (bottes, cape, arme…). Au-dessus : une recherche, le choix d'un métier et les
**Filtres** : **Connu dans la guilde**, **Disponible maintenant** (un artisan en ligne, ou sur un
autre de ses personnages) et **J'ai les composants** (vos sacs, sans la banque). Chaque colonne
trie la liste (par nom au départ). Une autre catégorie, une recherche, un métier, un filtre ou un
tri repart du haut de la liste. Un clic droit ajoute un objet aux **Favoris**.

**Cliquez sur un objet** : un tiroir sort du bord de la fenêtre, avec ses **Composants** (ce que
vos sacs en contiennent, et ce qu'il faut) et ses artisans, avec leur compétence :
- **Vos personnages** d'abord, si l'un d'eux sait le fabriquer : celui que vous jouez, ceux de ce
  compte qui ont déjà ouvert l'onglet, ceux que l'annuaire relie à vous, et, avec AltStable, ceux
  de vos autres comptes ;
- puis les **Artisans de la guilde** : ceux en ligne, avec **Chuchoter** (la discussion s'ouvre
  sur `/w Nom`, rien n'est envoyé tout seul) ; ceux qui jouent un autre de leurs personnages
  (« En ligne sur … » : Chuchoter s'adresse à ce personnage) ; puis ceux hors ligne, que
  **Masquer hors ligne** cache. Au survol d'un artisan, sa zone (« Zone : Cœur du Magma ») : pas
  besoin de chuchoter à quelqu'un en plein raid.

**Partager**, en haut du tiroir, met dans la discussion qui peut le fabriquer : « [Potion de
soins majeure] : 2 en ligne : Aline Dubois (300), Bastien Roy (295, alt). 12 dans la guilde. »
Rien n'est envoyé : vous choisissez le canal et appuyez sur Entrée. **Maj-clic** sur un objet
(dans la liste ou sur l'icône du tiroir) met son lien dans la discussion, **Ctrl-clic** l'essaie
dans la cabine d'essayage, comme partout dans le jeu.

**Sans l'addon aussi : `!pp artisan`.** N'importe quel membre peut écrire dans la discussion de
guilde `!pp artisan` (ou `!pp craft`) suivi du lien d'un objet (Maj-clic dessus), ou de son nom
complet, en français ou en anglais, sans se soucier des majuscules ni des accents. Un seul
utilisateur de Parse Partout lui répond, en chuchotement, avec la même ligne que Partager ; si vous
avez vous-même l'addon et le pack, la réponse s'affiche dans votre propre discussion. Rien n'est
jamais écrit dans la discussion de guilde. Personne ne répond depuis un combat, un donjon ou un
raid, et la même question posée deux fois en une minute n'a qu'une réponse. L'option **Répondre aux !pp artisan de la
guilde** (page Artisans et objets, cochée) retire votre addon des répondants.

**Les liens de l'addon : `!pp info`.** De la même façon, un membre qui écrit `!pp info` dans la discussion de guilde
reçoit en chuchotement les pages de Parse Partout et de Parse Partout Armurerie. L'option **Répondre aux !pp
info de la guilde** (page Parse Partout, cochée) retire votre addon des répondants.

Avant les composants, le tiroir dit ce que fait la recette (sa description, quand le jeu en a une :
les enchantements, la fonte) et ce qu'elle **requiert** en plus : le poste (enclume, forge, métier
à tisser…) et les outils (« Requiert : Enclume, Marteau de forgeron »). Les outils ne comptent pas
dans les composants : ils ne s'usent pas. L'option **Description et outils des recettes** (page
Artisans et objets) les retire.

Les recettes viennent de l'Armurerie, relue une fois par jour : une recette apprise depuis n'y est
pas encore, ni un personnage que l'Armurerie ne montre pas. Sans le pack, la liste montre quand
même les objets et leurs composants, sans les artisans. La liste elle-même compte les recettes
connues au 10 décembre 2026 (celles ajoutées à Forever comprises) : une recette que le jeu ajoute
après n'y sera qu'avec une prochaine version. L'option **Artisans de la guilde** (page
Artisans et objets) retire l'onglet : rien n'est lu.

## Les groupes de la guilde

<p align="center">
  <img src="https://raw.githubusercontent.com/Spotnick2/ParsePartout/main/docs/screenshots/groupes.jpg" alt="Les groupes de la guilde dans la recherche de groupe du jeu (la démo, des noms inventés) : sept groupes en recrutement, avec l'instance, la taille, le niveau minimum, les rôles recherchés et l'ancienneté, et l'état des candidatures envoyées" width="460">
</p>

Le tableau des groupes est un onglet de plus dans la recherche de groupe du jeu, sous les trois
de Blizzard, avec l'emblème de la guilde. Il s'ouvre aussi avec le bouton **Groupes** de
l'annuaire, avec `/pp groupes`, ou en Maj + clic gauche sur le bouton de la minicarte.

**Publier une annonce.** Seul ou chef de votre groupe, choisissez l'activité (l'instance, ou
**Autre**), le niveau minimum, les rôles recherchés et une note. Les rôles sont suggérés d'après
l'instance et les membres déjà là ; cliquez sur l'icône du rôle d'un membre pour la corriger.
L'annonce dure une heure, et **Prolonger** la relance dans ses dix dernières minutes.

**Postuler.** Choisissez un rôle que le groupe recherche et que votre classe peut tenir, ajoutez
une note si vous voulez, et **Postuler**. La ligne du groupe montre où en est votre candidature :
en attente, invitation reçue, ou refusée. **Retirer** l'annule.

**Inviter.** Les candidatures arrivent sous **Mon groupe**. **Inviter** envoie l'invitation du
jeu ; **Refuser** prévient le joueur. Quand un joueur invité rejoint le groupe, son rôle sort des
rôles recherchés, et l'annonce se retire d'elle-même quand le groupe est complet.

**Me rendre disponible.** Sans groupe, dites à la guilde ce que vous cherchez (une activité, une
instance si vous voulez, vos rôles et une note) pendant une heure. Vous apparaissez sous
**Joueurs disponibles** : un membre peut vous chuchoter, et un chef qui recrute vous inviter.
Rejoindre un groupe ou publier une annonce y met fin.

**Ce qui est nouveau.** Un nombre sur l'onglet et sur le bouton de la minicarte compte les
candidatures à votre groupe, les réponses aux vôtres et les groupes que vous pouvez rejoindre,
jusqu'à ce que vous les voyiez. Un clic gauche sur le bouton ouvre ce qu'il annonce. Quand
quelqu'un postule à votre groupe, une ligne dans la discussion le dit, avec **[Voir]** pour
ouvrir sa candidature, et un son la signale.

**Quand un groupe est publié.** Si vous le voulez, une ligne dans la discussion, avec **[Voir]**,
ou une petite fenêtre au-dessus de la discussion vous avertit quand un membre publie un groupe que
vous pouvez rejoindre. La fenêtre montre l'instance, qui recrute (son portrait de l'Armurerie s'il
y est) et les rôles recherchés, à la couleur de son équipe de raid : cliquez dessus pour voir le
groupe, n'importe où ailleurs pour la fermer. Rien quand vous êtes déjà en groupe, rien pendant un
chargement, rien en combat (une option), jamais de son, et au plus un avis par minute : les
suivants sont regroupés (« Et 2 autres groupes »). Vous choisissez de quels rangs de la guilde.
Les deux sont désactivés par défaut.

**Les filtres.** **Activité** (donjons, raids, autres) et vos rôles. **Groupes compatibles**
(coché par défaut) ne garde que les groupes que vous pouvez rejoindre : votre niveau, un rôle
recherché, une place libre, et pas déjà dans un groupe. Un groupe où vous avez postulé reste
toujours en vue. Les colonnes **Taille**, **Min.** et **Depuis** trient la liste, et une
nouvelle annonce attend que la souris quitte la liste, pour ne pas déplacer les lignes sous
votre curseur. La liste se met à jour toute seule ; sous elle, **Mis à jour il y a 2 min** dit
quand elle l'a été pour la dernière fois.

Tout reste dans la guilde : rien n'apparaît dans la recherche de groupe publique, et seuls les
membres qui ont l'addon voient le tableau. L'option **Tableau des groupes de la guilde** arrête
tout : rien n'est envoyé ni reçu.

## Rejoindre un ami ou un membre de la guilde

Un onglet de la fenêtre **Social**, sous ceux de Blizzard, montre vos amis et les membres de la guilde qui sont **inscrits en
ce moment dans la recherche de groupe du jeu**, sans que vous ayez à chercher. Eux n'ont pas besoin de l'addon. Un nombre
sur l'onglet dit combien de groupes il y a ; `/pp rejoindre` l'ouvre aussi.

Chaque ligne montre les gens que vous connaissez dans le groupe, l'activité, la taille du groupe et depuis quand il est
inscrit. Passez la souris dessus pour voir le chef, son commentaire et les membres. Choisissez un groupe, puis
**S'inscrire** : le jeu demande à le rejoindre, et le chef décide. Une demande par minute au même groupe. Un clic droit
permet de chuchoter à ceux que vous connaissez.

**Être averti.** À la première ouverture, l'onglet vous demande si vous voulez une bannière au-dessus de la boîte de
discussion quand quelqu'un s'inscrit, ou rejoint un groupe inscrit qui a encore de la place. Au plus une par minute, et une par
dix minutes pour le même groupe ; jamais en combat, en groupe ou dans une instance ; elle
s'efface après dix secondes, et un clic dessus ouvre l'onglet sur ce groupe. Le choix se change en tout temps dans
Options > Parse Partout > **Groupes**, où un son peut l'accompagner.

Rien n'est envoyé avant votre clic. L'option **Voir les amis et les membres en recherche de groupe** retire l'onglet.

## Les invitations de raid

<p align="center">
  <img src="https://raw.githubusercontent.com/Spotnick2/ParsePartout/main/docs/screenshots/raid-invites.png" alt="Les invitations de raid dans la fenêtre Social (un client anglais, les noms masqués) : le core Parse Orange choisi dans le menu, 13 membres, 3 sélectionnés ; En ligne, avec les cases, les icônes de classe et un alt qui sera seulement averti ; Hors ligne ; en bas, les réglages et Lancer les invitations" width="430">
</p>

Pour monter le raid d'un core sans tout faire à la main. Un onglet Parse Partout dans la fenêtre
**Social** (touche O), sous les onglets de Blizzard, ou `/pp meneur`. Il n'apparaît que pour un
rang de la direction (Guild Master, Conclave, Officier, Core Lead) ou un **Raider** dont la note
nomme une équipe.

**La page.** Le core : le nom de l'équipe, son nombre de membres, puis **En ligne** et **Hors
ligne**, deux sections qui se replient. Chaque ligne a l'icône de classe et le nom ; un membre sur
un alt montre l'alt, avec « Alt de *son main* » dessous. Vous n'y êtes pas.

**Un meneur.** Un rang de la direction voit le core que nomme sa note (`Parse Orange`), sinon il
le choisit dans un menu, retenu pour ce personnage. Les mains en ligne sont cochés ; cliquez sur
une ligne pour la cocher ou la décocher, ou **Tout sélectionner**. En haut à droite, ce que fera
le départ : « 3 sélectionné(s) · 1 rappel ». **Lancer les invitations** :
- une ligne dans la discussion de guilde (« Invitations pour Parse Orange dans 5 s : quittez vos
  groupes. »), dans la langue des communications de la guilde ;
- un chuchotement à chaque personne cochée ;
- quelques secondes d'attente (0, 3, 5 ou 10), le compte à rebours en bas de la page ;
- les invitations, avec le passage en raid quand le groupe en a besoin, jamais plus que la place
  qui reste.

Un membre sur un alt non coché reçoit un **rappel** : se connecter sur son main et vous chuchoter
**inv**, qui l'invite aussitôt pendant quelques minutes. Un alt coché est invité tel quel. Chaque
ligne dit ce qui est arrivé : **Dans le groupe** (tant qu'il y est), **Refusé ou expiré**, **Pas
de réponse**, **Déjà dans un groupe**, avec **Réinviter**. Ensuite, **Inviter les restants** reprend ceux que
le départ n'a pas invités. **Annuler** arrête le départ : plus rien n'est envoyé, mais les
invitations déjà parties restent valables jusqu'à leur réponse ou leur expiration. Le combat met
les avertissements en pause.
Pour une seule personne, tout de suite et sans annonce : **Inviter** apparaît au survol de sa
ligne.

**Un raider.** Son propre core, avec **Inviter** sur chaque ligne et **Tout inviter**, qui invite
les mains en ligne d'un coup, sans annonce ni chuchotement. Quand un membre est sur un alt, le
bouton dit **Inviter les principaux** : l'alt s'invite par sa propre ligne.

**Sans le droit d'inviter.** Seul, chef du groupe ou assistant d'un raid, on invite. Ailleurs
(dans le groupe de quelqu'un d'autre), meneur ou raider, chaque ligne a **Suggérer** : la
suggestion va au chef du groupe, une à la fois.

Le module est désactivé par défaut : activez-le dans Options > **Parse Partout**, sous **Modules à
activer**. Les réglages d'un meneur (la ligne de guilde, les chuchotements, le délai, le rappel aux alts)
sont sur la page d'options **Invitations de raid**, avec l'option qui arrête tout : décochée,
rien n'est chargé ni envoyé.

## Les banques de la guilde

La banque de la guilde et celle de votre core, de n'importe où : `/pp banque`, le bouton
**Banque** de l'annuaire, ou l'onglet Parse Partout sous ceux du coffre de guilde.

**Qui voit quoi.** La banque de Parse Partout, à votre rang : les onglets du coffre se voient
selon le rang, alors un relevé n'est montré qu'aux personnages du même rang que celui qui l'a
fait. La banque d'un core, à ses meneurs et à ses raiders.

**D'où viennent les relevés.** Quand un membre ouvre le coffre de Parse Partout, son addon note ce
qu'il contient et son or. La banque d'un core est dans sa **guilde de banque** : par défaut, celle
qui porte son nom (Parse Orange pour Orange) ; son meneur peut en choisir une autre sur la page
d'options **Banques**. Sur un personnage banquier de cette guilde, Parse Partout demande une seule
fois par compte s'il peut relever la banque pour le core ; la réponse se change sur la même page.
Chaque relevé passe ensuite, en arrière-plan, aux membres qui peuvent voir cette banque : jamais en
combat, ni en raid ou en champ de bataille.

**La fenêtre** a le décor du coffre de guilde du jeu, en lecture seule.
- Le contenu est rangé par onglets : Matériaux, Consommables, Équipement, Recettes, et Autre pour
  le reste. **Un onglet** en montre un seul ; **Côte à côte**, le choix par défaut, en montre
  trois, avec des flèches quand il y en a plus.
- **Rechercher** assombrit ce qui ne correspond pas.
- L'infobulle d'un objet dit combien la banque en a ; Maj-clic le met dans la discussion,
  Ctrl-clic l'essaie.
- En bas, l'or de la banque et l'âge du relevé ; au survol, qui l'a fait. Sous la fenêtre, un
  onglet par banque.
- Un relevé plus récent, annoncé par un membre, est demandé dès que vous ouvrez la banque.
- Au-dessus, le blason de votre guilde sur sa propre banque, sinon l'emblème de Parse Partout.
- Elle se déplace et garde sa place. Elle ne s'ouvre pas en combat ni pendant un écran de
  chargement, et s'y ferme.

**Au coffre de guilde**, l'onglet Parse Partout ouvre la fenêtre à côté du coffre : la banque de
la guilde à votre rang au coffre de Parse Partout, celle du core au coffre de sa guilde de banque.
Fermer le coffre la ferme aussi.

**Hors de Parse Partout**, sur tout personnage, même sans guilde, `/pp banque` montre les relevés
que votre compte a faits ou reçus. Relever la banque d'un core demande un personnage banquier dans
sa guilde de banque. `/pp banque texte` donne la même liste en texte.

Pas encore pris en charge : une banque dont vous voyez plus d'un onglet. Décochez **Relever les
banques de guilde** (page **Banques**) pour tout arrêter : rien n'est alors relevé, envoyé ni
reçu.

## Les aides de raid et de donjon

Une extension dans le même zip, `ParsePartout_Raid`, **désactivée par défaut** : activez-la dans
Options > **Parse Partout**, sous **Modules à activer**. Elle ne se charge que là où l'une de ses
aides est cochée et doit servir ; ailleurs, rien ne se charge. D'autres aides arriveront une à
une.

**Réparez avant le raid.** En entrant dans un raid, si votre objet le plus usé est sous le seuil
(50 % par défaut, ou 25 % ou 75 %), un grand message, une ligne dans la discussion qui nomme
l'objet et un son vous le rappellent. En combat, le rappel attend la fin du combat. Rien n'est
envoyé, et cela marche aussi hors de la guilde. Tout se règle sur la page d'options **Raid et
donjons**.

**La barre d'outils de raid.** Une petite barre de verre doré pour le meneur et ses assistants,
désactivée par défaut (sa propre page d'options, **Barre d'outils de raid**). Ce sont les
marques, l'appel et le compte à rebours du jeu : tout le groupe les voit, même sans Parse
Partout.
- **Les huit marques** sur votre cible (un second clic l'enlève). Clic droit : son **marqueur au
  sol**, à l'endroit que vous cliquez ensuite. **Effacer** (Maj-clic : toutes les marques ; clic
  droit : tous les marqueurs au sol) et **Suivante**, qui va du crâne à la croix, à la lune puis
  au carré, hors combat (en combat, elle garde sa marque).
- **Appel** et **Pull** (10 secondes, ou 5 ou 15) : son chronomètre compte les secondes, et un
  clic l'annule. Ils restent au meneur et aux assistants ; en groupe, tout le monde peut
  marquer.
- **Buffs** : les buffs manquants hors combat, sans lancer d'appel (voir ci-dessous), quand
  l'annonce est cochée.
- **Les signaux du jeu** (**Attaquer**, **Aider**, **Avertissement**, **J'arrive**), si vous
  les cochez : à tout le groupe, sauf si le meneur les a réservés. Un clic, puis l'endroit à
  signaler ; Maj-clic, sur votre cible (le modificateur se choisit, et les deux s'inversent).
- **Les raccourcis** : dans les raccourcis du jeu, sous « Parse Partout », la marque suivante,
  l'appel, le pull et chaque marque, qui marque la créature sous la souris, sinon votre cible,
  même en combat ; avec Maj, son marqueur au sol. Les boutons montrent leur touche.
- Elle se montre en groupe dans les raids, et dans les donjons ou le monde extérieur si vous
  les cochez. Elle reste en combat ; sans les droits nécessaires, elle s'estompe et dit
  pourquoi. Glissez-la par le logo, ou verrouillez-la. Horizontale ou verticale, une à quatre
  rangées, la taille et l'espacement des icônes à votre goût.

**Les buffs manquants à l'appel.** Quand vous lancez un appel comme meneur ou assistant, Parse
Partout écrit dans la discussion du raid (ou du groupe), dans la langue de l'addon, qui n'a pas
ses buffs de classe (Robustesse, Marque du fauve, Intelligence, une Bénédiction, chacun
seulement si sa classe est dans le groupe) ou une nourriture de combat (pas celle de pêche ou
d'expérience) : `PP :: Buffs manquants : 3`, puis une ligne par buff, chaque nom suivi de son
groupe dans un raid. Le bouton **Buffs** de la barre fait de même hors combat, sans lancer
d'appel. Jamais en combat ; un membre dont les buffs ne se lisent pas est compté à part, jamais nommé. Désactivé
par défaut : page **Raid et donjons**.

**Vos buffs à l'appel.** Prêtres, druides, mages et paladins : à chaque appel, en raid et en donjon, un
petit panneau près de la fenêtre du jeu vous dit à qui il manque un buff que vous savez lancer
(Robustesse et Esprit divin, Marque du fauve, Intelligence, une Bénédiction), par groupe, celui qui
en manque le plus d'abord, et à qui il reste moins de 10 minutes. Un membre dont les buffs ne se lisent
pas est compté à part ; les noms complets sont au survol. Le panneau se met à jour pendant que vous
buffez. Vous seul le voyez, et rien n'est lancé à votre place. Un clic droit le masque jusqu'au prochain
appel, Alt + clic gauche le déplace, Alt + clic droit le remet à sa place. Désactivé par défaut : page
**Raid et donjons**.

**Qui n'est pas prêt, et pourquoi.** Pour le chef de raid et ses assistants, dans un raid : à chaque
appel, un panneau compte les prêts et répond à deux questions. Qui retient le raid : pas prêt, mort,
hors ligne, en attente. Et ce qui manque : les buffs de classe, la nourriture de combat et le flacon, par joueur puis
par buff, les noms au survol. Vous choisissez dans les options ce qu'il vérifie en plus des réponses. Si tout va bien, une seule ligne le dit. **Tous les joueurs** montre tout le
monde, par groupe. Une réponse ou des buffs qui ne se lisent pas sont dits illisibles, jamais manquants. À la fin de l'appel, le
résultat reste affiché avec son heure, sans changer, jusqu'à ce que vous le fermiez ou qu'un combat
commence ; `/pp appel` le rouvre. Le panneau se glisse où vous voulez, et un clic droit le ferme. Vous seul le voyez, et rien n'est
envoyé. Désactivé par défaut : page **Raid et donjons**.

**Le Réal de Terremine terni.** Les Profondeurs et le pic Rochenoire, Hache-Tripes, la
Scholomance, Stratholme, le Temple englouti, le Repaire des Noiregueules et la terrasse du Façonneur : chaque boss y
donne un Réal par jour à chaque personnage. À partir du niveau 52, si vous n'avez pas encore pris le vôtre, l'icône de la monnaie
brille en haut de l'écran dès la fin du combat, avec le nom du boss, jusqu'à ce que vous le
preniez. Après 8 secondes, une ligne dans la discussion et un son. Elle s'efface pendant les combats
suivants ; un clic droit la masque, Alt + clic gauche la déplace. Si GlassPearls vous le rappelle déjà, vous n'avez que l'icône en
plus. Rien n'est ramassé à votre place, ni envoyé. Pour l'éteindre : page **Raid et donjons**.

**Le butin du boss.** Dans un raid, dès qu'un membre qui a cette aide ouvre le butin d'un boss, une petite fenêtre montre à tous
ceux qui l'ont ce qui est tombé, de qualité rare ou mieux : l'icône, le nom, et combien. Survolez un objet
pour le voir ; Maj + clic le lie, Ctrl + clic l'essaie. La liste se complète quand d'autres corps sont ouverts, et avec ce que chacun
reçoit, même si le maître du butin a tout pris avant : c'est ce qui a été **vu jusqu'ici**. **Publier dans le raid** l'écrit dans la discussion, une fois pour tout le monde ; rien n'y est
écrit sans ce clic. Ce qu'un autre addon, comme Gargul, ou un joueur y a déjà lié n'est pas répété. La fenêtre se ferme au boss suivant ou d'un clic droit ; Alt + clic gauche la déplace, et `/pp butin` la rouvre.
Elle ne ramasse rien et ne change rien aux jets ni à l'attribution. Pour l'éteindre : page **Raid et donjons**.

**Votre préparation à l'appel.** Dans un raid, à chaque appel, un panneau au-dessus de la
fenêtre du jeu vous dit ce qui est actif et pour combien de temps, ce qui attend dans vos sacs, et
ce qui manque : flacon, nourriture, élixirs, huile, pierre ou poison sur chaque arme. La Pierre
de soins se coche dans les options : elle n'est alors vérifiée que si un démoniste est dans le groupe. Tout est prêt ? Une seule ligne le dit. Vous seul le
voyez, et rien n'est dit dans la discussion. Un clic droit le masque jusqu'au prochain appel,
Alt + clic gauche le déplace, Alt + clic droit le remet à sa place.
- En haut : votre spécialisation, le biome du raid et votre durabilité la plus basse, le détail au
  survol.
- Il vous avertit d'un objet cassé, d'un emplacement vide au niveau maximal, ou d'un objet qui n'est
  pas pour le combat : la carotte de la monture, une canne à pêche, des gants d'herboriste. Et, si
  vous le cochez, d'un bonus de biome inactif là où vous êtes, aile par aile.
- La liste est celle de votre spécialisation, d'après les guides de Wowhead ; un élixir plus
  faible du même genre compte aussi. Sur la page d'options **Préparation au combat**, cochez
  ou décochez ce que vous voulez vérifier. Avec la double spécialisation, les deux listes y sont.
- L'élixir d'intelligence quitte le panneau quand vous avez l'Intelligence des Arcanes, celui
  d'esprit avec l'Esprit divin : ils ne se cumulent pas.
- Activé d'office pour les raiders et les rangs au-dessus ; les autres peuvent l'activer. Ces réglages
  sont ceux de chaque personnage. Dans les donjons aussi, si vous le cochez.

## Versions (la direction)

Le bouton **Versions** n'apparaît que pour les rangs de la direction. **Vérifier** demande sa
version à chaque membre en ligne qui a l'addon ; chacun répond en privé, par un message d'addon
qui n'apparaît pas dans la discussion. La liste montre **À jour**, **À mettre à jour**, **Sans
réponse** ou la **Dernière version connue**. **À relancer** ne garde que les joueurs en ligne à
relancer : d'abord ceux dont la version est à mettre à jour, puis ceux qui n'ont pas répondu,
à qui demander s'ils ont l'addon. Sans même vérifier, la liste connaît la version que chaque
addon annonce à sa connexion (**Dernière version connue**).

La version attendue vient du texte **Informations de guilde** : ajoutez-y une ligne
`Annuaire=1.0.0` (ou `ParsePartout=1.0.0`). Sans cette ligne, l'annuaire montre les versions sans
les juger.

## Le niveau 60

Quand un membre de la guilde atteint le **niveau 60**, Parse Partout le dit dans votre
discussion, avec une fanfare : « Nom a atteint le niveau 60, le niveau maximum ! ». Seulement ce
qui se passe pendant que vous jouez : un niveau pris en votre absence n'est jamais annoncé comme
une nouvelle. La ligne et le son se coupent chacun sur la page d'options **Guilde**. Avec GuildSpy
chargé, c'est lui qui l'annonce : Parse Partout se tait, pour ne pas le dire deux fois.

## La guilde sur la carte du monde

Ouvrez la carte du monde : une pastille dorée sur chaque zone où des membres sont en ligne, avec leur
nombre. Au survol, leur nom, leur niveau et leur équipe. Sur la carte d'Azeroth, une pastille par
continent.

- **Dans le coin de la carte** : « 3 ici » sur la carte d'une zone ; « 38 en ligne » sur les autres,
  et au survol, les lieux les plus fréquentés, donjons et raids compris.
- **Une zone, jamais une position** : le jeu ne dit rien de plus précis. La pastille est au milieu de
  la zone, et l'addon n'envoie rien.
- Votre personnage n'est pas compté.
- **Pour masquer les pastilles** : cliquez sur ce coin de la carte, ou décochez **Membres de la guilde**
  dans le menu de ses filtres. Le coin reste, en gris : un autre clic les ramène. L'option **La
  guilde sur la carte du monde** (page **Guilde**) éteint tout, coin et menu compris.

## Les noms d'objets

Le jeu est en français, mais un guide, un site ou un coéquipier parle de « Robe of Winter
Night » ? Cochez **Nom de l'objet dans l'autre langue** sur la page d'options **Artisans et
objets**, et l'infobulle d'un objet ajoute une ligne grise : « En anglais : Robe of Winter
Night ». Sur un jeu en anglais, c'est l'inverse : « In French: Robe de la nuit hivernale ».

- **Décoché par défaut.** Les noms sont un petit addon à part, `ParsePartout_ItemNames`, dans le
  même zip : il ne se charge que quand l'option est cochée, et il pèse environ 2 Mo en mémoire.
- Un objet qui porte déjà ce nom dans votre jeu n'a pas de ligne.
- Les noms sont ceux du jeu, à sa version du moment ; un nom que Blizzard change après
  attend la version suivante de l'addon.
- Marche partout, dans la guilde ou non, et n'envoie rien.

## Les mises à jour

**Une version plus récente est sortie.** À la connexion, chaque addon dit sa version à la guilde.
Quand un membre a une version plus récente que la vôtre, une ligne dans votre discussion vous le
dit, une fois par session. Si vous vous connectez avec une ancienne version, un seul membre à
jour vous répond, pour que vous le sachiez tout de suite. **Prévenir quand une version plus
récente de l'addon est sortie** coupe la ligne ; **Partager la version de l'addon avec la
guilde** arrête ces annonces : l'addon ne dit plus sa version à la connexion et n'écoute plus
celle des autres. Il répond encore quand la direction clique sur **Vérifier**.

**Les nouveautés.** Après une mise à jour, une fenêtre montre ce qui change : une fois, à la
première connexion avec la nouvelle version, hors combat, et jamais après une première
installation. Avec plusieurs versions sautées, elle les montre toutes, la plus récente en haut.
**Ne plus afficher** l'arrête ; `/pp nouveautes` ou le bouton **Nouveautés** des options la
rouvre.

La ligne et la fenêtre s'écrivent dans la **langue des communications** de la guilde : le
français par défaut, ou l'anglais, quelle que soit la langue de l'addon.

## Options et commandes

Les options : Échap > Options > AddOns > Parse Partout, ou `/pp options`. La page **Parse
Partout** garde ce qui touche tout l'addon, et les fonctions ont leurs pages juste dessous. Survolez
une option pour savoir ce qu'elle fait.

| Page | Option | Par défaut |
|---|---|---|
| Parse Partout | **Ouvrir l'annuaire**, **Nouveautés** | deux boutons : l'annuaire, les nouveautés |
| | **Bouton de la minicarte** | coché |
| | **Langue de l'interface** : Celle du jeu, Français ou English | celle du jeu |
| | **Apparence** : Automatique (celle du jeu, ou le verre avec Glass UI), WoW Forever ou Verre ; pour le panneau de l'appel | automatique |
| | **Langue des communications de la guilde** : Français ou English | Français |
| | **Afficher les nouveautés après une mise à jour** | coché |
| | **Partager la version de l'addon avec la guilde** | coché |
| | **Prévenir quand une version plus récente de l'addon est sortie** | coché |
| | **Répondre aux !pp info de la guilde** | coché |
| Guilde | **Afficher les mains** (aussi dans l'annuaire) | coché |
| | **Afficher l'aperçu de la guilde** | coché |
| | **Ouvrir la fenêtre de guilde sur l'annuaire** | décoché |
| | **Données de l'Armurerie** | coché |
| | **Fiche de l'Armurerie** (sous la précédente) | coché |
| | **Afficher la progression des raids** (sous les données de l'Armurerie) | coché |
| | **La guilde sur la carte du monde** | coché |
| | **Afficher les membres de la guilde** (aussi dans le coin de la carte et le menu de ses filtres) | coché |
| | **Annoncer dans la discussion qui atteint le niveau 60** | coché |
| | **Jouer un son quand un membre atteint le niveau 60** | coché |
| Alts et discussion | **Partager mes personnages avec la guilde** | coché |
| | **Afficher le main d'un membre qui parle sur un alt** | décoché |
| | **Où** : Partout, ou Guilde et officiers | partout |
| | **Aussi aux connexions et déconnexions, arrivées et départs** | coché |
| | **Le nom du main** : son prénom, son nom complet, ou les deux prénoms | son prénom |
| | vos personnages : le principal (**Automatique**), **Pas à moi** | automatique |
| Groupes | **Voir les amis et les membres en recherche de groupe** | coché |
| | **Tableau des groupes de la guilde** | coché |
| | **Annoncer chaque nouvelle candidature dans la discussion** | coché |
| | **Jouer un son à chaque nouvelle candidature** | coché |
| | **Quand un groupe est publié** : **Une ligne dans la discussion**, **Une petite fenêtre** | décochées |
| | **Attendre la fin du combat** | coché |
| | **Venant des rangs :** une case par rang de la guilde | cochées |
| Invitations de raid | **Activer les invitations de raid** (aussi sur la page Parse Partout) | décoché |
| | **Annoncer les invitations dans la discussion de guilde** (un meneur) | coché |
| | **Chuchoter aux joueurs sélectionnés avant de les inviter** (un meneur) | coché |
| | **Délai avant les invitations** : 0, 3, 5 ou 10 secondes (un meneur) | 5 secondes |
| | **Demander à ceux sur un alt de passer sur leur personnage principal** (un meneur) | coché |
| Raid et donjons | **Activer les aides de raid et de donjon** (aussi sur la page Parse Partout) | décoché |
| | **Avertir de réparer** en entrant dans un raid | coché |
| | **Seuil d'usure** : sous 25 %, 50 % ou 75 % | sous 50 % |
| | **Me rappeler le Réal laissé sur un boss** | coché |
| | **Montrer le butin du boss**, dans un raid | coché |
| | **Annoncer les buffs manquants au groupe**, à l'appel | décoché |
| | **Me montrer à qui il manque mes buffs**, à l'appel | décoché |
| | **Me montrer qui n'est pas prêt, et pourquoi** : le panneau du chef de raid et des assistants | décoché |
| | **Vérifications en plus des réponses** : chaque buff de classe, la nourriture, le flacon | cochées |
| Préparation au combat | **Vérifier ma préparation à l'appel** (par personnage) | coché pour les raiders et les rangs au-dessus |
| | **Aussi dans les donjons** | décoché |
| | **Équipement** : un objet cassé, un emplacement vide, un objet qui n'est pas pour le combat ; un bonus de biome inactif | coché ; décoché |
| | **La liste de chaque spécialisation**, une case par besoin | la liste de Wowhead |
| Barre d'outils de raid | **Activer la barre d'outils de raid** | décoché |
| | **Afficher dans :** Raids, Donjons, Monde extérieur | Raids |
| | **Les marques (Effacer, Suivante)** ; **Marqueurs au sol sur le clic droit d'une marque** | cochées |
| | **L'appel et le pull** ; **Durée du pull** : 5, 10 ou 15 secondes | coché ; 10 secondes |
| | **Les signaux du jeu (pings)** ; le modificateur, l'inversion, et sans cible | décoché ; Maj |
| | **Afficher les raccourcis clavier sur les boutons**, **Verrouiller la barre** | coché, décoché |
| | **Disposition** : horizontale ou verticale, 1 à 4 rangées, la taille et l'espacement des icônes | horizontale, 1 rangée, 32 px, 6 px |
| Artisans et objets | **Artisans de la guilde** | coché |
| | **Masquer les artisans hors ligne** (aussi dans le tiroir) | décoché |
| | **Description et outils des recettes** | coché |
| | **Répondre aux !pp artisan de la guilde** | coché |
| | **Nom de l'objet dans l'autre langue** | décoché |
| Banques | **Relever les banques de guilde** | coché |
| | **Guilde de banque du core** (le meneur d'un core) | le nom du core |
| | **Vos guildes de banque** : une case par guilde dont vous avez accepté de relever la banque | cochées |

| Commande | |
|---|---|
| `/pp` (ou `/partout`) | ouvrir ou fermer l'annuaire |
| `/pp langue auto/fr/en` | la langue de l'addon (`auto` : celle du jeu) |
| `/pp options` | ouvrir la page d'options |
| `/pp groupes` | ouvrir les groupes de la guilde, dans la recherche de groupe |
| `/pp rejoindre` | les amis et les membres en recherche de groupe, dans la fenêtre Social |
| `/pp meneur` | ouvrir les invitations de raid, dans la fenêtre Social |
| `/pp appel` | revoir le dernier appel, ou fermer son panneau (chef de raid et assistants) |
| `/pp butin` | revoir le butin du dernier boss de raid, ou fermer sa fenêtre |
| `/pp banque` | ouvrir ou fermer la fenêtre des banques |
| `/pp banque texte` | les mêmes banques, en texte |
| `/pp nouveautes` | rouvrir la fenêtre des nouveautés |
| `/pp version` | la version de l'addon et celle du jeu |
| `/pp erreurs` | ce qui n'a pas pu se construire ou s'enregistrer, et l'état de l'Armurerie (utile dans un rapport de bogue) |
| `/pp aide` | toutes les commandes |

Chaque commande a aussi son nom anglais (`help`, `language`, `groups`, `join`, `lead`, `bank`, `text`, `whatsnew`, `failures`).

Le **bouton de la minicarte** (aussi dans la liste des addons de la minicarte) : clic gauche ouvre
ou ferme l'annuaire, ou, quand un nombre s'y affiche, ce qu'il annonce dans les groupes de la
guilde ; Maj + clic gauche ouvre les groupes de la guilde ; clic droit les options. Son info-bulle
compte les joueurs en ligne et la guilde, et ce qui est nouveau dans les groupes.

**La langue.** Le français est la langue principale de l'addon ; l'anglais est pris en charge
aussi. Par défaut, l'addon suit la langue du jeu : un client français l'affiche en français, tout
autre client en anglais. Les noms des pages d'options changent de langue au `/reload` suivant.

## Bon à savoir

- **Seulement dans Parse Partout.** Dans une autre guilde, ou sans guilde, l'addon ne lit et
  n'envoie rien ; `/pp` le dit. Sauf les noms d'objets, les aides de raid, le relevé de la banque
  d'un core sur un personnage banquier, et les relevés de banque que votre compte a faits ou reçus.
- **L'âge en bas de la fenêtre est celui du relevé montré.** Un relevé se fait à l'ouverture du
  coffre par un membre qui en voit au plus un onglet ; un personnage qui en voit plusieurs ne relève
  rien, et le relevé précédent reste.
- **Une liste complète, ou la dernière.** L'annuaire n'utilise qu'une liste complète de la
  guilde. Si le jeu n'en donne qu'une partie, il garde la dernière liste complète et le signale.
  La case **Afficher les membres hors ligne** de l'onglet Membres ne change que la liste de
  Blizzard.
- **Les notes sont la source, pas une source sûre.** Selon les droits d'un rang, un membre peut
  parfois réécrire sa propre note publique ; ce point est en cours de mesure. Une version future
  laissera la direction diffuser les équipes et les alts par l'addon.
- **Les liens devinés se trompent parfois.** L'infobulle les signale ; `Main: Prénom Nom` dans la
  note de l'alt règle la question.
- **Les métiers, sans leur niveau** : le jeu ne le donne pas (l'Armurerie, si). En combat dans une instance, le jeu
  les cache : l'annuaire garde ceux de la dernière lecture et les relit à la fin du combat.
- **Les mains après une arrivée ou un départ.** Jusqu'à la réponse suivante du serveur, le bas de
  la liste ne montre que les alts reliés. Un `/guildinfo` tapé à la main s'affiche toujours.
- **« Sans réponse » ne veut pas dire « sans l'addon ».** L'annuaire ne dit jamais qu'un joueur
  n'a pas l'addon : il dit seulement qu'il n'a pas répondu à temps.
- **Le niveau 60, à une minute près.** Le jeu ne prévient pas quand un membre prend un niveau :
  l'addon relit la liste de la guilde chaque minute, donc l'annonce peut venir environ une minute
  après.
- **Les groupes passent par la recherche de groupe du jeu.** Elle ne s'ouvre pas en combat, et un
  personnage à qui le jeu ne l'offre pas n'a pas de tableau.
- **Le tableau vit en mémoire.** Rien n'est enregistré : après un `/reload`, il se remplit de
  nouveau auprès des membres en ligne quand vous l'ouvrez. Le groupe d'un chef qui se déconnecte
  disparaît quand la liste de la guilde le montre hors ligne, et au plus tard sept minutes après.
- **Postuler a ses limites** : cinq candidatures ouvertes à la fois, dix secondes entre deux
  candidatures au même chef, et une candidature sans réponse se ferme après 30 minutes.
- **Les invitations de raid lisent les notes et les rangs.** Le core d'un meneur ou d'un raider
  vient de sa note ; un changement de rang ou d'équipe arrête un départ en cours, et une ligne le
  dit.
- **« Refusé ou expiré ».** Le jeu dit la même chose pour un refus et pour une invitation laissée
  sans réponse (environ une minute) : l'addon ne peut pas les distinguer.
- **Après un `/reload`, un instant d'attente.** Une invitation envoyée reste valable après un
  `/reload` ; pour ne pas inviter deux fois, un nouveau départ attend jusqu'à 90 secondes après
  la dernière invitation, et la page compte les secondes.
- **Pas en combat.** Les avertissements s'arrêtent pendant un combat et reprennent à sa fin ; la
  fenêtre Social ne s'ouvre pas en combat avec `/pp meneur`.

## Installer

Installez **Parse Partout** depuis [CurseForge](https://www.curseforge.com/projects/1787925) avec
l'application CurseForge, ou téléchargez le zip depuis les
[Releases GitHub](https://github.com/Spotnick2/ParsePartout/releases) et décompressez-le dans le
dossier `Interface\AddOns` de votre dossier de jeu Forever. Puis `/reload`, ou lancez le jeu.

Pour l'Armurerie, installez aussi **Parse Partout Armurerie**. Il n'apparaît pas dans la
recherche de CurseForge : ouvrez [sa page](https://www.curseforge.com/wow/addons/parse-partout-armurerie) et installez-le de là.

## Bogues et idées

Ouvrez une [issue](https://github.com/Spotnick2/ParsePartout/issues/new/choose), en français ou en
anglais. Pour un bogue, dites ce que vous faisiez, et joignez l'erreur Lua si le jeu en a montré
une, et ce que dit `/pp erreurs`.

## Crédits

Par Spotnick, pour la guilde Parse Partout. L'emblème est l'œuvre de la guilde. Les bibliothèques
incluses gardent leurs auteurs : ChatThrottleLib (Mikk), LibStub, CallbackHandler-1.0 (l'équipe
Ace3), LibDataBroker-1.1 (tekkub), LibDBIcon-1.0 (funkydude), LibGlass-1.0 et
LibForeverRecipes-1.0. Les données de
l'Armurerie viennent de l'API de Battle.net de Blizzard, et la progression des raids de Warcraft Logs, dont
l'emblème appartient à RPGLogs, sans lien avec Parse Partout ; Parse Partout n'est ni fait ni approuvé
par Blizzard Entertainment.

---

## English

The **Parse Partout** guild's addon, for **World of Warcraft: Forever**.

> The **guild directory**, **guild groups**, **guild crafters**, **raid invites** and the
> **guild's banks**, in the game's own windows, and the **raid tools bar**. Other features will
> land one at a time.

### What Parse Partout does

- **The guild directory**: who is this character's main, which raid team they're on, who's online
  and on which alt.
- **The Armory**, with a second addon to install: each guildmate's real profession skill, recipes
  and portrait in the directory, and in one click their sheet: their equipment and talents,
  offline too. All of it from Blizzard's Armory.
- **Guild crafters**: a tab in the profession window, to find who in the guild can make an item,
  and whisper them.
- **Guild groups**: a tab in the game's group finder, to fill a group within the guild before
  looking anywhere else.
- **Joining a friend or a guildmate**: a tab in the Social window shows who is listed in the
  game's group finder, to ask to join them.
- **Raid invites**: a tab in the Social window, for a core lead to warn then invite their core,
  and for a raider to invite theirs in one click.
- **The banks**: the guild's bank and your core's, from anywhere, dressed as the game's guild
  vault.
- **The raid and dungeon helpers**: an extension loaded only where one of its helpers is on.
  The reminder to repair when you enter a raid; the **raid tools bar** (marks, ground markers,
  ready check, pull, pings); the **missing buffs**, announced at the ready check; **your
  buffs**, and who is missing them; **who isn't ready**, for the raid leader; **your consumables**, checked at the ready check; the **Tarnished Undermine Real** left on a dungeon
  boss; the **loot** of raid bosses, shown to everyone.
- **Versions**, for the leadership: who has which version of the addon, and who to follow up.
- **Level 60**: when a guildmate reaches it, a line in your chat and a fanfare.
- **The guild on the world map**: how many guildmates are online in each zone, and who.
- **Item names**, if you want them: in an item's tooltip, its name in French (or in English,
  when your game is in French).
- **Updates**: a line when a newer version is out, and a What's new window after each update.

All of it works only for members of the **Parse Partout** guild: anywhere else there's no tab,
nothing is read or sent, and `/pp` says so. Only the item names and the raid helpers work
anywhere, and, on any character outside Parse Partout, the bank records your account made or
received.

### The directory

The directory opens in two places:
- the **Annuaire** side tab of the Guild & Communities window, right under the Chat tab (or under
  the last tab, with a UI skin that lays out the tabs its own way), while the guild is selected;
- its own window, with `/pp`, the minimap button or the options page. It moves, closes with Esc,
  and maximizes with its maximize button.

**Sections.** Players are grouped into **Leadership**, the six teams (**Parse Gris**, **Parse
Orange**, **Parse Bleu**, **Parse Mauve**, **Parse Noir**, **Parse Vert**), **Raiders without a team**, **Friends of
the guild**, then, when there are any, **Unrecognized ranks** and **Alts to link**. On first open
only your team is open (your main's, when you play an alt). What you open or close is kept
between sessions.

**Columns**: **Lvl**, **Character**, **Rank · Team** (for the leadership: "Conclave · Orange"),
**Zone** and **Professions** (everyone's two, as icons, with their names when the window is
maximized). The class shows by its icon and the name's colour. Hovering a row describes its
character: its race and class, an alt's main, its alts, its professions, its note. Zone, race,
rank and profession names stay the game's, in its language.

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
filters: **Online players**, **Show mains**, **Level 60 only** ("Level 60" when room is short) and
**My level ±5**: whoever is playing a character within five levels of yours right now, alts included.
The headers then count the players online.

**Right-click** a player for the game's own menu (whisper, invite, copy the name...). It also works in
the **Teams** and **Versions** drawers, at the top of the Armory sheet, on crafters and in **Raid invites**.

**Teams.** The button opens a drawer: pick a team, and see its **Leadership** and its **Raiders**.

**The overview.** A second view of the directory: the **Overview** tab under the `/pp` window, or the
menu of views in the guild window. A table gives, for each class, how many players the guild
and each team have; below it, how many characters have each profession. Click a number: the directory
shows those characters, and **Show everyone** goes back to the whole list. A player counts by their
main's class; in a team, by the character that is in it. An alt that nothing links to its main counts
as a player. The alts to link don't count among the
players. Tick **Level 60 only** to count only level 60 characters in the table.

**The raid progress.** Another view of the directory, when **Parse Partout Armurerie** is installed
("The Armory", below): the **Progress** tab under the `/pp` window, or the menu of views in the guild
window. For each raid, the bosses the guild has killed and its ranks (world, region, server). Click a
raid: the table shows the guild and each team, a square per boss, and the last boss the team tried
without killing it. Hover over a square for the boss's name. The data comes from
[Warcraft Logs](https://forever.warcraftlogs.com/guild/id/835737), once a day. **A team counts only
the public logs uploaded under its name**; without a log, it says "No log". **See on Warcraft Logs**, or a click
on a team's name, gives the address of the page to copy.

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

The directory reads the guild roster and its **public notes**, and the links the addon shares within
the guild ("Your alts", below). Nothing is sent anywhere else.

| Public note | Meaning |
|---|---|
| `Parse Orange` (or `orange`, `Parse Mauve - Tank`, …) | the character's team |
| `Main: First Surname` | this character is an alt of *First Surname* (the surest form) |
| `Alt de First`, `Alt of Surname`, `Reroll de …` | the same, with the first name, the surname, or their start |
| `First` or `Surname` alone (`Karuzo`, `Karuzo - alch`) | probably an alt of that member |

- A team note must name **exactly one** team: `Parse Orange/Bleu` doesn't count.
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

### Your alts, recognised by the addon

Parse Partout recognises your characters by itself, without a note:
- those on the **same account**: each character you log in on;
- those on your **other WoW accounts on the same Battle.net**, when two of your accounts are
  online at the same time (the game only says so for a character that's logged in).

**To do:** log in on each of your characters for a minute or two, out of combat. Each one confirms
the link itself, and a guildmate only receives that while online at the same time as the character,
so the links come in bit by bit. If one is missing, log in on the others again:
they didn't know it yet the last time.

It shares them with the guild: in the directory of a guildmate with 1.9.0 or newer, they become one
person once it has received each one's confirmation, and the tooltip says **"Link confirmed by the addon"**. A link only counts when each
character confirms it itself: nobody can add themselves to you.

- Your main, and the characters that aren't yours: Options > Parse Partout > **Alts and chat**. The round
  button picks the main (**Automatic**: the highest rank); **Not mine** removes a character for
  good, **Undo** brings it back.
- A player in two teams (a Bleu raider and an Orange core lead, say) shows once in the directory,
  and in both teams in the **Teams** drawer. Raid invites invite that team's character.
- A person's rank and section come from their highest-ranked character, whichever main they
  chose.
- Nothing is sent or read in combat. AltStable, when installed, helps too, but the addon doesn't
  need it.
- Untick **Share my characters with the guild** to stop. This character's link is withdrawn at
  once, each other one's **on this WoW account** at its next login, and your directory goes back to
  the notes. Each WoW account has its own setting: untick the box on each one where you want to stop. A guildmate
  who was offline keeps the old link until a newer one reaches them.
- Public notes stay the rule for everyone without the addon.

### The main in chat

Optional: Options > Parse Partout > **Alts and chat**, **Show a guildmate's main when they speak on an
alt**. When a guildmate speaks on an alt, their main follows their name:
`[Ombrelune Vaillefer (Garance)]: leaving in 5?`

- Sure links only: those the addon confirmed, and `Main: First Surname` notes. Never a guessed
  link, never your own messages.
- Everywhere (guild, whispers, party, raid, say, yell, channels) or guild and officer chat only;
  also when a guildmate logs in or out, leaves the guild or is removed from it. For a new member, a
  line says whose alt they are once the link is sure (their addon confirmed it, or their note says
  so), up to 30 minutes after they join.
- The main's name: their first name, their full name, or both first names, with a preview.

### The Armory

The game gives neither a profession's skill nor a guildmate's recipes. Blizzard's Armory does:
**Parse Partout Armurerie** is a second addon, installed alongside, that brings them to the
directory. **It doesn't show up in CurseForge's search**: open [its page](https://www.curseforge.com/wow/addons/parse-partout-armurerie) and install it
from there.

With it, hovering a guildmate in the directory also shows:
- their professions with their skill ("Professions: Alchemy 300/300, Herbalism 300/300"), and
  their secondary professions (cooking, first aid, fishing);
- how many recipes they know;
- their portrait, the Armory's.

**The sheet.** Clicking a guildmate opens their sheet beside the window: the character the row
shows (a player's main, or the alt on an alt's row). Clicking another row switches to them,
clicking the same one again closes it; a player's arrow still unfolds their alts.
- At the top, their name, "Level 60 Troll Rogue" (the game's names, in its language), then their
  rank and team.
- **Equipment** by section (armor, accessories, weapons), with enchantments: each item's tooltip
  is the game's, Shift-click puts it in chat, Ctrl-click tries it on.
- **Talents**: their three trees and their points. Hovering lists the talents learned; a click
  draws the tree the Classic way, each talent at its rank, with its text on hover. "Equipment"
  goes back. A guildmate with two specs has a button for each, the active one checked.
- At the bottom, how old the Armory's equipment and talent snapshots are (one age when they
  match).

It needs the pack of December 11, 2026 or newer; without it, a click folds the row as before.
The **Armory sheet** option (Guild page) turns it off.

<p align="center">
  <img src="https://raw.githubusercontent.com/Spotnick2/ParsePartout/main/docs/screenshots/armory-sheet.png" alt="The Armory sheet beside the directory (an English client, names hidden): a level 60 Undead Paladin, an Orange raider, both specs, and the Retribution tree drawn, each talent at its rank" width="780">
</p>

**Its data** comes from Blizzard's Armory, through Battle.net's API. The pack is rebuilt every
day, and a new version comes out when its data changed, at least every 14 days; its version is
the data's date (`2026.12.04`: December 4, 2026). The foot of the list says how old the data is
("Armory: Dec 4"). Past 15 days it turns orange ("Armory: 16 days old"): your copy, or the pack
itself, is out of date. Past 30 days, Parse Partout no longer shows it.

**Without the pack,** the directory works as before. Parse Partout loads it the first time the
directory shows (when the fight ends, if you're in combat), and `/pp failures` says how that went
("Armory: pack not installed", "pack of Dec 4 loaded"). The **Armory data** option (Guild
page) leaves it out.

**What the pack publishes.** Anyone can download an addon from CurseForge. For each guild member
at level 10 or up, the pack holds their Armory id, their professions and skill, their known
recipes, the Armory's portrait of them, and their equipment (without the shirt or tabard) and
talents, both specs', with the date of each of these two snapshots. It holds no names. But each id leads to a character on
the public Armory: read with the public API, the pack says who is in Parse Partout and what they
craft. All of it is already public on the Armory, one character at a time; the pack gathers it
for the guild.
- **To be left out,** whisper an officer or message one on the Discord. Your characters leave the
  next pack, that day, and the versions that held them are deleted from CurseForge.
- Copies already downloaded can't be recalled, but Parse Partout stops showing a pack after 30
  days.
- Only the newest version stays online.

### Guild crafters

<p align="center">
  <img src="https://raw.githubusercontent.com/Spotnick2/ParsePartout/main/docs/screenshots/crafters.png" alt="Guild crafters in the profession window (an English client, names hidden): the necklace enchantments, and one of them in the drawer, with its materials and its five crafters, one online with Whisper" width="780">
</p>

Who in the guild can make this item? The **Guild crafters** tab, on the side of the game's
profession window, under Blizzard's, answers with the **Parse Partout Armurerie** pack (above).

**The list** holds everything the professions make, sorted into categories as at the auction house
(weapons, armor by material then by slot, consumables…); **Enchantments** are sorted by slot
(boots, cloak, weapon…). Above it: a search, a profession choice and the **Filters**: **Known in
the guild**, **Available now** (a crafter online, or on another of their characters) and **I have
the reagents** (your bags, not the bank). Each column sorts
the list (by name at first). Another category, a search, a profession, a filter or a sort starts
at the top of the list. A right-click adds an item to your **Favorites**.

**Click an item**: a drawer slides out of the window's edge, with its **Materials** (what your bags
hold, and what it takes) and its crafters, with their skill:
- **Your characters** first, when one of them can make it: the one you're playing, those on this
  account that have opened the tab before, those the directory links to you, and, with AltStable,
  those on your other accounts;
- then the **Guild crafters**: those online, with **Whisper** (the chat box opens on `/w Name`;
  nothing is sent by itself); those playing another of their characters ("Online as …": Whisper
  goes to that character); then those offline, which **Hide offline** hides. Hovering a crafter
  shows their zone ("Zone: Molten Core"): no need to whisper someone in the middle of a raid.

**Share**, at the top of the drawer, puts who can make it into the chat box: "[Major Healing
Potion]: 2 online: Aline Dubois (300), Bastien Roy (295, alt). 12 in the guild." Nothing is sent:
you pick the channel and press Enter. **Shift-click** an item (in the list or the drawer's icon)
to link it in chat, **Ctrl-click** to try it on in the dressing room, as anywhere in the game.

**Without the addon too: `!pp craft`.** Any guildmate can type `!pp craft` (or `!pp artisan`) in
guild chat followed by an item's link (Shift-click it), or its full name, in French or English,
capitals and accents aside. One Parse Partout user answers, by a
whisper, with the same line as Share; if you have the addon and the pack yourself, the answer
shows in your own chat. Nothing is ever written in guild chat. Nobody answers from combat, a
dungeon or a raid, and the same question asked twice in a minute gets one answer. The **Answer the guild's !pp craft**
option (Crafters and items page, ticked) takes your addon out of the answerers.

**The addon's links: `!pp info`.** In the same way, a guildmate who types `!pp info` in guild chat is whispered the
pages of Parse Partout and Parse Partout Armurerie. The **Answer the guild's !pp info** option (Parse Partout
page, ticked) takes your addon out of the answerers.

Before the materials, the drawer says what the recipe does (its description, when the game has
one: enchantments, smelting) and what else it **requires**: the station (anvil, forge, loom…) and
the tools ("Requires: Anvil, Blacksmith Hammer"). The tools don't count among the materials: they
aren't used up. The **Recipe descriptions and tools** option (Crafters and items page) removes them.

The recipes come from the Armory, read once a day: a recipe learned since isn't there yet, nor a
character the Armory doesn't show. Without the pack, the list still shows the items and their
materials, without the crafters. The list itself holds the recipes known on December 10, 2026
(Forever's own additions included): a recipe the game adds later only appears with a future
version. The **Guild crafters** option (Crafters and items page) removes the tab: nothing is read.

### Guild groups

<p align="center">
  <img src="https://raw.githubusercontent.com/Spotnick2/ParsePartout/main/docs/screenshots/groupes.jpg" alt="Guild groups in the game's group finder (the demo, with invented names): seven groups recruiting, each with its instance, size, minimum level, roles wanted and age, and the state of the applications sent" width="460">
</p>

The group board is one more tab in the game's group finder, under Blizzard's three, with the
guild's emblem. It also opens with the directory's **Groups** button, with `/pp groups`, or with
Shift + left-click on the minimap button.

**Post a listing.** Solo or as your group's leader, pick the activity (the instance, or
**Other**), the minimum level, the roles wanted and a note. The roles are suggested from the
instance and the members already there; click a member's role icon to correct it. A listing
lasts an hour, and **Extend** renews it in its last ten minutes.

**Apply.** Pick a role the group wants and your class can play, add a note if you like, and
**Apply**. The group's row shows where your application stands: pending, invite received, or
declined. **Withdraw** cancels it.

**Invite.** Applications arrive under **My group**. **Invite** sends the game's invite;
**Decline** lets the player know. When an invited player joins the group, their role comes off the
roles wanted, and the listing takes itself down when the group is full.

**List myself.** Without a group, tell the guild what you're looking for (an activity, an
instance if you like, your roles and a note) for an hour. You show under **Available players**:
anyone can whisper you, and a leader who is recruiting can invite you. Joining a group or posting
a listing ends it.

**What's new.** A number on the tab and on the minimap button counts the applications to your
group, the answers to yours and the groups you can join, until you see them. Left-click the button
to open what it announces. When someone applies to your group, a line in chat says so, with
**[View]** to open their application, and a sound plays.

**When a group is listed.** If you want it, a line in chat, with **[View]**, or a small window
above the chat tells you when a guildmate posts a group you can join. The window shows the
instance, who is recruiting (their Armory portrait when it has one) and the roles wanted, in their
raid team's colour: click it to see the group, anywhere else to close it. Nothing while you're
already in a group, nothing during a loading screen, nothing in combat (an option), never a sound,
and at most one notice a minute: later ones are merged ("And 2 more groups"). You choose which
guild ranks. Both are off by default.

**Filters.** **Activity** (dungeons, raids, other) and your roles. **Groups I can join** (ticked
by default) keeps only the groups you can join: your level, a role wanted, a free spot, and not
already in a group. A group you applied to always stays in view. The **Size**, **Min.** and
**Age** columns sort the list, and a new listing waits for the pointer to leave the list, so
rows never move under your cursor. The list updates itself; under it, **Updated 2 min ago** says
when it last did.

Everything stays in the guild: nothing shows in the public group finder, and only members with
the addon see the board. The option **Guild group board** turns it all off: nothing is sent or
received.

### Joining a friend or a guildmate

A tab in the **Social** window, under Blizzard's own, shows your friends and guildmates who are **listed in the game's group
finder right now**, without a search. They don't need the addon. A number on the tab says how many groups there are;
`/pp join` opens it too.

Each row shows the people you know in the group, the activity, the group's size and how long it has been listed. Hover it
for the leader, their comment and the members. Pick a group, then **Sign Up**: the game asks to join it, and the leader
decides. One request a minute to the same group. A right-click lets you whisper the people you know.

**Being told.** The first time you open it, the tab asks whether you want a banner over the chat box when someone gets
listed, or joins a listed group that still has room. At most one a minute, and one every ten minutes for the same group; never in combat, in a group or in an instance; it fades after ten seconds, and a click on it
opens the tab on that group. Change your mind at any time in Options > Parse Partout > **Groups**, where it can also
play a sound.

Nothing is sent before your click. The option **Show friends and guildmates looking for a group** removes the tab.

### Raid invites

<p align="center">
  <img src="https://raw.githubusercontent.com/Spotnick2/ParsePartout/main/docs/screenshots/raid-invites.png" alt="Raid invites in the Social window (an English client, names hidden): the Parse Orange core picked from the menu, 13 members, 3 selected; Online, with the boxes, the class icons and an alt to be notified only; Offline; at the bottom, the settings and Start invites" width="430">
</p>

To get a core's raid together without doing it all by hand. A Parse Partout tab in the **Social**
window (the O key), under Blizzard's tabs, or `/pp lead`. It shows only for a leadership rank
(Guild Master, Conclave, Officier, Core Lead) or a **Raider** whose note names a team.

**The page.** The core: the team's name, how many members it has, then **Online** and
**Offline**, two sections that fold. Each row has the class icon and the name; a member on an alt
shows the alt, with "Alt of *their main*" under it. You aren't listed.

**A lead.** A leadership rank sees the core their note names (`Parse Orange`), else picks it from
a menu, remembered for that character. The online mains are ticked; click a row to tick or
untick it, or **Select all**. At the top right, what a start will do: "3 selected · 1 reminder".
**Start invites**:
- a line in guild chat ("Invites for Parse Orange in 5 s: leave your groups."), in the guild's
  communications language;
- a whisper to each ticked player;
- a few seconds' wait (0, 3, 5 or 10), the countdown at the bottom of the page;
- the invites, with the convert to a raid when the group needs it, never more than the room
  left.

A member on an unticked alt gets a **reminder**: log on to their main and whisper you **inv**,
which invites them at once for a few minutes. A ticked alt is invited as it is. Each row says
what happened: **In the group** (while they're in it), **Declined or expired**, **No answer**,
**Already in a group**, with **Invite again**. Then **Invite the rest** takes up those the start didn't invite.
**Cancel** ends the start: nothing more is sent, but invites already out stay valid until
answered or expired. Combat pauses the warnings. For one person, right away and with no
announcement: **Invite** shows when you hover their row.

**A raider.** Their own core, with **Invite** on each row and **Invite all**, which invites the
online mains at once, with no announcement or whisper. When a member is on an alt, the button
says **Invite mains**: the alt is invited from its own row.

**Without invite rights.** Solo, leading the group or a raid assistant, you invite. Anywhere else
(in someone else's group), lead or raider, each row has **Suggest**: the suggestion goes to the
group's leader, one at a time.

The module is off by default: turn it on in Options > **Parse Partout**, under **Modules to turn
on**. A lead's settings (the guild line, the whispers, the delay, the alts' reminder) are on the
**Raid invitations** options page, with the option that turns it all off: unticked, nothing is
loaded or sent.

### The guild's banks

The guild's bank and your core's, from anywhere: `/pp bank`, the directory's **Bank** button, or
the Parse Partout tab under the guild vault's own tabs.

**Who sees what.** Parse Partout's bank, at your rank: the vault's tabs are seen by rank, so a
record is shown only to characters of the same rank as the one that made it. A core's bank, to its
leads and raiders.

**Where the records come from.** When a guildmate opens Parse Partout's vault, their addon notes
its contents and gold. A core's bank is in its **bank guild**: by default, the one named after it
(Parse Orange for Orange); its lead can choose another on the **Banks** options page. On a bank
character in that guild, Parse Partout asks only once per account whether it may record the bank
for the core; you can change the answer on the same page. Each record is then passed on, in the
background, to the guildmates who may see that bank: never in combat, nor in a raid or a
battleground.

**The window** is dressed as the game's guild vault, read only.
- The contents are sorted into tabs: Materials, Consumables, Equipment, Recipes, and Other for the
  rest. **Single** shows one; **Combined**, the default, shows three, with arrows when there are
  more.
- **Search** dims what doesn't match.
- An item's tooltip says how many the bank holds; Shift-click puts it in chat, Ctrl-click tries it
  on.
- At the bottom, the bank's gold and the record's age; hover it for who made it. Under the window,
  one tab per bank.
- A newer record, announced by a guildmate, is asked for as soon as you open the bank.
- Above, your guild's tabard on its own bank, else Parse Partout's emblem.
- It moves and keeps its place. It doesn't open in combat or during a loading screen, and closes
  then.

**At the guild vault**, the Parse Partout tab opens the window beside the vault: the guild's bank
at your rank at Parse Partout's vault, the core's bank at its bank guild's vault. Closing the vault
closes it too.

**Outside Parse Partout**, on any character, even one without a guild, `/pp bank` shows the
records your account made or received. Recording a core's bank takes a bank character in its bank
guild. `/pp bank text` gives the same list as text.

Not supported yet: a bank where you see more than one tab. Untick **Record the guild banks** (the
**Banks** page) to stop it all: nothing is then recorded, sent or received.

### The raid and dungeon helpers

An extension in the same zip, `ParsePartout_Raid`, **off by default**: turn it on in Options >
**Parse Partout**, under **Modules to turn on**. It loads only where one of its helpers is
ticked and needed; anywhere else, nothing loads. More helpers will come one at a time.

**Repair before the raid.** When you enter a raid and your most worn item is below the threshold
(50% by default, or 25% or 75%), a large message, a chat line naming the item and a sound remind
you. In combat, the reminder waits until the combat ends. Nothing is sent, and it works outside the
guild too. Everything is on the **Raids and dungeons** options page.

**The raid tools bar.** A small golden glass bar for the leader and assistants, off by default
(its own options page, **Raid tools bar**). They're the game's own marks, ready check and
countdown: the whole group sees them, even without Parse Partout.
- **The eight marks** on your target (a second click takes it off). Right-click: its **ground
  marker**, where you click next. **Clear** (Shift-click: every mark; right-click: every ground
  marker) and **Next**, which goes from the skull to the cross, the moon and the square, out of
  combat (in combat it keeps its mark).
- **Ready** and **Pull** (10 seconds, or 5 or 15): its stopwatch counts the seconds down, and a
  click cancels it. They stay the leader's and assistants'; in a party anyone can mark.
- **Buffs**: the missing buffs out of combat, without a ready check (see below), when the
  announcement is ticked.
- **The game's pings** (**Attack**, **Assist**, **Warning**, **On My Way**), if you tick them:
  the whole group's, unless the leader restricted them. A click, then the spot to ping;
  Shift-click, on your target (the modifier is yours to choose, and the two can be swapped).
- **Keys**: in the game's Key Bindings, under "Parse Partout", the next mark, the ready check,
  the pull and each mark, which marks the creature under the mouse, else your target, even in
  combat; with Shift, its ground marker. The buttons show their keys.
- It shows in a group in raids, and in dungeons or the open world if you tick them. It stays in
  combat; without the rights it needs it fades and says why. Drag it by the logo, or lock it.
  Horizontal or vertical, one to four rows, the icons' size and spacing to your taste.

**Missing buffs at the ready check.** When you start a ready check as leader or assistant, Parse
Partout writes in raid (or party) chat, in the addon's language, who lacks their class buffs
(Fortitude, Mark of the Wild, Intellect, a Blessing, each only when its class is in the group)
or a combat food (not the fishing or experience one): `PP :: Missing buffs: 3`, then one line
per buff, each name followed by its group in a raid. The bar's **Buffs** button does the same out
of combat, without a ready check. Never in combat; a member whose buffs can't be read is counted apart, never named. Off
by default: the **Raids and dungeons** page.

**Your buffs at the ready check.** Priests, druids, mages and paladins: at each ready check, in raids
and dungeons, a small panel by the game's window tells you who is missing a buff you can cast
(Fortitude and Divine Spirit, Mark of the Wild, Intellect, a Blessing), by group, the one missing
the most first, and who has less than 10 minutes left. A member whose buffs can't be read is counted
apart; every name is on hover. The panel updates as you buff. Only you see it, and nothing is cast for
you. A right-click hides it until the next ready check, Alt + left-click moves it, Alt + right-click puts
it back. Off by default: the **Raids and dungeons** page.

**Who isn't ready, and why.** For the raid leader and assistants, in a raid: at each ready check, a
panel counts the ready and answers two questions. Who is holding the raid up: not ready, dead,
offline, waiting. And what's missing: class buffs, combat food and a flask, by player then by buff, the names
on hover. You choose in the options what it checks besides the answers. When all is well, a single line says so. **All players** lists everyone, by group. An answer or buffs that
can't be read are called unreadable, never missing. When the check ends, the result stays up with its
time, unchanged, until you close it or a fight starts; `/pp check` opens it again. Drag the panel
where you like; a right-click closes it. Only you see it, and nothing is sent. Off by default: the **Raids and dungeons** page.

**The Tarnished Undermine Real.** Blackrock Depths and Spire, Dire Maul, Scholomance, Stratholme,
the Sunken Temple, Blackmaw Hold and The Shaper's Terrace: each boss there gives every character one
Real a day. From level 52, if you haven't taken yours yet, the currency's icon glows at the top of
the screen as soon as the fight ends, with the boss's name, until you loot it. After 8 seconds, a
chat line and a sound. It leaves during the next fights; a right click hides it, Alt + left-click moves it. If GlassPearls
already reminds you, you only get the icon on top. Nothing is looted for you, nor sent. To turn it off: the
**Raids and dungeons** page.

**The boss's loot.** In a raid, as soon as a member with this helper opens a boss's loot, a small window shows everyone who has it
what dropped, rare or better: the icon, the name, and how many. Hover an item to see it;
Shift-click links it, Ctrl-click tries it on. The list fills in as other corpses are opened, and with what anyone
receives, even if the master looter took it all first: it's what was **seen so far**. **Post to raid** writes it in chat, once for everyone; nothing is written there without that click. What another addon, such as
Gargul, or a player already linked there isn't repeated. The window
closes at the next boss or with a right click; Alt + left-click moves it, and `/pp loot` opens it again. It loots nothing and
changes nothing about rolls or who gets what. To turn it off: the **Raids and dungeons** page.

**Your preparation at the ready check.** In a raid, at each ready check, a panel above the
game's window tells you what is active and for how long, what is waiting in your bags and what is
missing: flask, food, elixirs, an oil, stone or poison on each weapon. The Healthstone can be
ticked in the options: it's then checked only when a warlock is in the group. Everything ready? One line says so. Only you see it, and nothing is said in
chat. A right-click hides it until the next ready check, Alt + left-click moves it, Alt + right-click
puts it back.
- At the top: your specialization, the raid's biome and your lowest durability, the detail on hover.
- It warns you of a broken item, an empty slot at the level cap, or an item that isn't for a fight:
  the mount's carrot, a fishing pole, herbalist's gloves. And, if you tick it, of a biome bonus that
  is inactive where you are, wing by wing.
- The list is your specialization's, from Wowhead's guides; a weaker elixir of the same kind
  counts too. On the **Raid preparation** options page, tick or untick what you want checked. With dual
  spec, both lists are there.
- The intellect elixir leaves the panel when you have Arcane Intellect, the spirit one with Divine
  Spirit: they don't stack.
- On by default for raiders and the ranks above; the others can turn it on. These settings are each
  character's own. In dungeons too, if you tick it.

### Versions (the leadership)

The **Versions** button shows only for the leadership's ranks. **Check** asks every online member
who has the addon for their version; each answers privately, by an addon message that doesn't
show in chat. The list shows **Up to date**, **Needs updating**, **No answer** or the **Last known
version**. **To follow up** keeps only the online players to chase: first those whose version
needs updating, then those who didn't answer, to ask whether they have the addon. Without even a
check, the list knows the version each addon announces at login (**Last known version**).

The expected version comes from the **Guild Information** text: add a line `Annuaire=1.0.0` (or
`ParsePartout=1.0.0`). Without that line, the directory shows the versions without judging them.

### Level 60

When a guildmate reaches **level 60**, Parse Partout says so in your chat, with a fanfare: "Name
reached level 60, the level cap!". Only what happens while you play: a level gained while you
were away is never announced as news. The line and the sound each turn off on the **Guild**
options page.
With GuildSpy loaded, GuildSpy announces it and Parse Partout stays silent, so it's never said
twice.

### The guild on the world map

Open the world map: a gold badge on each zone with guildmates online, with how many. Hover it for
their names, levels and teams. On the map of Azeroth, one badge per continent.

- **In the map's corner**: "3 here" on a zone's map; "38 online" on the others, and on hover, the
  busiest places, dungeons and raids included.
- **A zone, never a position**: the game says nothing finer. The badge sits in the middle of the zone,
  and the addon sends nothing.
- Your own character isn't counted.
- **To hide the badges**: click that corner of the map, or untick **Guildmates** in its filter menu.
  The corner stays, in grey: another click brings them back. **The guild on the world map**
  (**Guild** page) turns everything off, the corner and the menu's entry included.

### Item names

Your game is in English, but a guide, a site or a guildmate says « Robe de la nuit
hivernale »? Tick **The item's name in the other language** on the **Crafters and items**
options page, and an item's tooltip gets a grey line: "In French: Robe de la nuit hivernale". On a
French game it's the other way round: « En anglais : Robe of Winter Night ».

- **Unticked by default.** The names are a small addon of their own, `ParsePartout_ItemNames`,
  in the same zip: it loads only when the option is ticked, and takes about 2 MB of memory.
- An item your game already calls by that name gets no line.
- The names are the game's, as of its current version; a name Blizzard changes later waits
  for the addon's next version.
- Works anywhere, in the guild or not, and sends nothing.

### Updates

**A newer version is out.** At login, each addon tells the guild its version. When a guildmate
has a newer version than yours, a line in your chat tells you, once a session. Log in with an old
version and a single up-to-date guildmate answers, so you know right away. **Tell me when a newer
version of the addon is out** turns the line off; **Share the addon's version with the guild**
stops these announcements: the addon no longer tells its version at login or listens to others'.
It still answers when the leadership clicks **Check**.

**What's new.** After an update, a window shows what changed: once, at the first login with the
new version, out of combat, and never after a first install. If you skipped several versions, it
shows them all, newest first. **Don't show this again** stops it; `/pp whatsnew` or the options'
**What's new** button opens it again.

The line and the window are written in the **Guild communications language**: French by
default, or English, whatever the addon's language.

### Options and commands

The options: Esc > Options > AddOns > Parse Partout, or `/pp options`. The **Parse Partout** page
keeps what belongs to the whole addon, and the features have their pages right under it. Hover an
option to learn what it does.

| Page | Option | Default |
|---|---|---|
| Parse Partout | **Open the directory**, **What's new** | two buttons: the directory, What's new |
| | **Minimap button** | ticked |
| | **Interface language**: The game's, Français or English | the game's |
| | **Look**: Automatic (the game's, or glass with Glass UI), WoW Forever or Glass; for the ready check's panel | automatic |
| | **Guild communications language**: Français or English | Français |
| | **Show what's new after an update** | ticked |
| | **Share the addon's version with the guild** | ticked |
| | **Tell me when a newer version of the addon is out** | ticked |
| | **Answer the guild's !pp info** | ticked |
| Guild | **Show mains** (also in the directory) | ticked |
| | **Show the guild overview** | ticked |
| | **Open the guild window on the directory** | unticked |
| | **Armory data** | ticked |
| | **Armory sheet** (under the previous one) | ticked |
| | **Show the raid progress** (under the Armory data) | ticked |
| | **The guild on the world map** | ticked |
| | **Show guildmates** (also in the map's corner and its filter menu) | ticked |
| | **Say in chat who reaches level 60** | ticked |
| | **Play a sound when a guildmate reaches level 60** | ticked |
| Alts and chat | **Share my characters with the guild** | ticked |
| | **Show a guildmate's main when they speak on an alt** | unticked |
| | **Where**: Everywhere, or Guild and officer chat | everywhere |
| | **Also when they log in or out, join or leave the guild** | ticked |
| | **The main's name**: their first name, full name, or both first names | first name |
| | your characters: the main (**Automatic**), **Not mine** | automatic |
| Groups | **Show friends and guildmates looking for a group** | ticked |
| | **Guild group board** | ticked |
| | **Say each new application in chat** | ticked |
| | **Play a sound for each new application** | ticked |
| | **When a group is listed**: **A line in chat**, **A small window** | unticked |
| | **Wait until combat ends** | ticked |
| | **From the ranks:** one box per guild rank | ticked |
| Raid invitations | **Enable raid invitations** (also on the Parse Partout page) | unticked |
| | **Announce the invites in guild chat** (a lead) | ticked |
| | **Whisper the selected players before inviting them** (a lead) | ticked |
| | **Delay before the invites**: 0, 3, 5 or 10 seconds (a lead) | 5 seconds |
| | **Ask players on an alt to switch to their main** (a lead) | ticked |
| Raids and dungeons | **Turn on the raid and dungeon helpers** (also on the Parse Partout page) | unticked |
| | **Warn me to repair** when you enter a raid | ticked |
| | **Durability threshold**: below 25%, 50% or 75% | below 50% |
| | **Remind me of a Real left on a boss** | ticked |
| | **Show the boss's loot**, in a raid | ticked |
| | **Announce missing buffs to the group**, at the ready check | unticked |
| | **Show me who is missing my buffs**, at the ready check | unticked |
| | **Show me who isn't ready, and why**: the raid leader's and assistants' panel | unticked |
| | **Checked besides the answers**: each class buff, food, the flask | ticked |
| Raid preparation | **Check my preparation at the ready check** (per character) | ticked for raiders and the ranks above |
| | **In dungeons too** | unticked |
| | **Equipment**: a broken item, an empty slot, an item that isn't for a fight; an inactive biome bonus | ticked; unticked |
| | **Each specialization's list**, one box per need | Wowhead's list |
| Raid tools bar | **Turn on the raid tools bar** | unticked |
| | **Show in:** Raids, Dungeons, Open world | Raids |
| | **The marks (Clear, Next)**; **Ground markers on a mark's right click** | ticked |
| | **The ready check and the pull**; **Pull length**: 5, 10 or 15 seconds | ticked; 10 seconds |
| | **The game's pings**; the modifier, the swap, and with no target | unticked; Shift |
| | **Show the key bindings on the buttons**, **Lock the bar** | ticked, unticked |
| | **Layout**: horizontal or vertical, 1 to 4 rows, the icons' size and spacing | horizontal, 1 row, 32 px, 6 px |
| Crafters and items | **Guild crafters** | ticked |
| | **Hide offline crafters** (also in the drawer) | unticked |
| | **Recipe descriptions and tools** | ticked |
| | **Answer the guild's !pp craft** | ticked |
| | **The item's name in the other language** | unticked |
| Banks | **Record the guild banks** | ticked |
| | **The core's bank guild** (a core's lead) | the core's name |
| | **Your bank guilds**: one box per guild whose bank you agreed to record | ticked |

| Command | |
|---|---|
| `/pp` (or `/partout`) | open or close the directory |
| `/pp language auto/fr/en` | the addon's language (`auto`: the game's) |
| `/pp options` | open the options page |
| `/pp groups` | open guild groups, in the group finder |
| `/pp join` | the friends and guildmates looking for a group, in the Social window |
| `/pp lead` | open raid invites, in the Social window |
| `/pp check` | see the last ready check again, or close its panel (raid leader and assistants) |
| `/pp loot` | see the last raid boss's loot again, or close its window |
| `/pp bank` | open or close the bank window |
| `/pp bank text` | the same banks, as text |
| `/pp whatsnew` | open the What's new window again |
| `/pp version` | the addon's version and the game's build |
| `/pp failures` | what failed to build or register, and the Armory's state (useful in a bug report) |
| `/pp help` | every command |

Each command also has its French name (`aide`, `langue`, `groupes`, `meneur`, `banque`, `texte`, `nouveautes`, `erreurs`).

The **minimap button** (also in the minimap's addon list): left-click opens or closes the
directory, or, when it shows a number, what that number announces in guild groups; Shift +
left-click opens guild groups; right-click the options. Its tooltip counts the players online
and the guild, and what's new in guild groups.

**Language.** French is the addon's main language, and English is supported. By default it
follows the game: a French client shows French, any other client English. The options pages'
names change language at the next `/reload`.

### Good to know

- **Only in Parse Partout.** In another guild, or with none, the addon reads and sends nothing;
  `/pp` says so. Except the item names, the raid helpers, recording a core's bank on a bank
  character, and the bank records your account made or received.
- **The age at the bottom of the window is the shown record's.** A record is made when a guildmate
  who sees at most one of the vault's tabs opens it; a character who sees several records nothing,
  and the previous record stays.
- **A complete roster, or the last one.** The directory uses only a complete guild roster. When
  the game gives part of it, it keeps the last complete one and says so. The Roster tab's **Show
  offline members** box only changes Blizzard's own list.
- **Notes are the source, not an authoritative one.** Depending on a rank's permissions, a member
  may be able to rewrite their own public note; that is being measured. A later version will let
  the leadership share teams and alts through the addon.
- **Guessed links can be wrong.** The tooltip flags them; `Main: First Surname` in the alt's note
  settles it.
- **Professions, without their skill level**: the game doesn't give it (the Armory does). In combat in an
  instance the game hides them: the directory keeps the last ones it read and reads them again
  when the fight ends.
- **Mains after someone joins or leaves.** Until the server's next answer, the bottom line shows
  only the linked alts. A `/guildinfo` you type yourself always shows.
- **"No answer" doesn't mean "no addon".** The directory never says a player lacks the addon:
  only that they didn't answer in time.
- **Level 60, within a minute.** The game doesn't tell when a guildmate levels: the addon reads
  the roster again every minute, so the announcement can come about a minute later.
- **Guild groups go through the game's group finder.** It doesn't open in combat, and a
  character the game doesn't offer it to has no board.
- **The board lives in memory.** Nothing is saved: after a `/reload`, it fills again from the
  online members when you open it. A leader who logs off has their group disappear once the guild
  roster shows them offline, and at the latest seven minutes later.
- **Applying has limits**: five open applications at a time, ten seconds between two applications
  to the same leader, and an unanswered application closes after 30 minutes.
- **Raid invites read the notes and ranks.** A lead's or raider's core comes from their note; a
  change of rank or team stops a start in progress, and a line says so.
- **"Declined or expired".** The game says the same for a decline and for an invite left
  unanswered (about a minute): the addon can't tell them apart.
- **After a `/reload`, a short wait.** An invite sent stays valid across a `/reload`; so as not to
  invite twice, a new start waits up to 90 seconds after the last invite, and the page counts the
  seconds.
- **Not in combat.** The warnings pause during a fight and resume when it ends; `/pp lead` doesn't
  open the Social window in combat.

### Install

Install **Parse Partout** from [CurseForge](https://www.curseforge.com/projects/1787925) with the
CurseForge app, or download the zip from
[GitHub Releases](https://github.com/Spotnick2/ParsePartout/releases) and unzip it into the
`Interface\AddOns` folder inside your Forever game folder. Then `/reload`, or start the game.

For the Armory, also install **Parse Partout Armurerie**. It doesn't show up in CurseForge's
search: open [its page](https://www.curseforge.com/wow/addons/parse-partout-armurerie) and install it from there.

### Bugs and ideas

Open an [issue](https://github.com/Spotnick2/ParsePartout/issues/new/choose), in French or
English. For a bug, say what you were doing, and add the Lua error if the game showed one, and
what `/pp failures` says.

### Credits

By Spotnick, for the Parse Partout guild. The emblem is the guild's own artwork. The bundled
libraries keep their authors: ChatThrottleLib (Mikk), LibStub, CallbackHandler-1.0 (the Ace3
team), LibDataBroker-1.1 (tekkub), LibDBIcon-1.0 (funkydude), LibGlass-1.0 and
LibForeverRecipes-1.0. The Armory data
comes from Blizzard's Battle.net API, and the raid progress from Warcraft Logs, whose emblem belongs
to RPGLogs, not affiliated with Parse Partout; Parse Partout is not made or endorsed by Blizzard
Entertainment.

## Développement / Development

Lua 5.1, no build step. The directory uses Blizzard's own templates; [LibGlass](https://github.com/Spotnick2/LibGlass)
stays embedded for a later glass skin. Guild messages go through ChatThrottleLib (v32, vendored
in `Libs\ChatThrottleLib`); the minimap button is LibDataBroker-1.1 and LibDBIcon-1.0, vendored in
`Libs\` with LibStub and CallbackHandler-1.0. The crafters' recipe data is
[LibForeverRecipes](https://github.com/Spotnick2/LibForeverRecipes), embedded. Tests: `pwsh tests/run.ps1`
(needs `..\LibGlass` and `..\LibForeverRecipes`; the scaffolding is
[WowTestKit](https://github.com/Spotnick2/WowTestKit)). Deploy: `pwsh Tools/deploy.ps1`,
the libraries at their `.pkgmeta` pins (`-SiblingLibs` for the local checkouts). The directory's rules and the in-game
checklist: [docs/ANNUAIRE.md](docs/ANNUAIRE.md). The group board's: [docs/GROUPES.md](docs/GROUPES.md).
The guild crafters': [docs/CRAFTERS.md](docs/CRAFTERS.md). The Armory pack: [docs/ARMORY.md](docs/ARMORY.md).

## Licence / License

MIT, except the libraries vendored in `Libs\`, which keep their own licences (listed in
LICENSE). The guild's emblem is the guild's own artwork. See [LICENSE](LICENSE).
