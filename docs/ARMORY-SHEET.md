# La fiche de l'Armurerie : à vérifier en jeu / The Armory sheet: what to check in game

*L'équipement et les talents d'un membre de la guilde, à côté de l'annuaire (#134). Un point qui
ne marche pas : un [rapport de bogue](https://github.com/Spotnick2/ParsePartout/issues), avec ce
que dit `/pp erreurs`. English below.*

**Avant de commencer.** `/console scriptErrors 1`, puis l'une des deux sources :
- le pack de la guilde construit avec la fiche (`python Tools\armory_pack.py build --sheet`, puis
  `pwsh Tools\deploy.ps1 -Pack <staging>\ParsePartout_Armory`) et un `/reload` ;
- ou, sans pack, la démo d'une version de développement : `/pp demo armurerie 1` à `5`.

## L'annuaire

1. **Le clic.** Un clic gauche sur la ligne d'un membre ouvre la fiche, qui glisse hors du bord
   droit de la fenêtre. Un clic sur une autre ligne change de personnage, la même ligne la
   referme. La ligne choisie est surlignée en or.
2. **Le personnage affiché.** La ligne d'une personne montre son main : la fiche est celle du
   main, même quand il joue un alt. La ligne d'un alt montre cet alt.
3. **La flèche.** La flèche d'une personne qui a des alts les déplie et les replie ; le clic sur
   la ligne ne replie plus rien. Les en-têtes de section se replient toujours d'un clic.
4. **Rien d'autre ne bouge.** Recherche, filtres, tri, sections et défilement restent comme ils
   étaient. Le clic droit ouvre toujours le menu du membre.
5. **Les deux fenêtres.**
   - Dans la fenêtre de Parse Partout (`/pp`), la fiche sort à droite, ou à gauche quand la
     fenêtre est trop près du bord droit de l'écran.
   - Dans la fenêtre de guilde (onglet Annuaire), elle sort du bord de la fenêtre et les onglets
     de côté glissent avec elle, sur son bord extérieur (comme le tiroir des artisans) ; fermée,
     ils reviennent sur la fenêtre.
   - Ouverte, déplacez ou agrandissez la fenêtre : la fiche suit, et change de côté quand l'autre
     côté n'a plus la place.
6. **Un tiroir à la fois.** **Équipes** ou **Versions** ferme la fiche ; la fiche ferme Équipes
   ou Versions.
7. **Ce qui la ferme.** La croix, la fenêtre fermée, un onglet de Blizzard (fenêtre de guilde),
   l'option décochée, un membre qui quitte la guilde.

## L'équipement

8. **Les sections.** Armure, Accessoires, Armes ; chaque objet dans la couleur de sa qualité, un
   « + » vert quand il est enchanté, « Vide » pour un emplacement vide, « Arme à deux mains » dans
   la main gauche derrière une arme à deux mains.
9. **L'info-bulle.** Celle du jeu : le suffixe (« …de l'Aigle »), la ligne d'enchantement, les
   caractéristiques.
10. **Les clics.** Maj-clic met le lien dans la zone de discussion ; Ctrl-clic l'essaie dans la
    cabine d'essayage.
11. **Un objet pas encore vu.** « Chargement… », puis son nom une fraction de seconde plus tard.
11b. **La lecture.** Les noms d'objets à la taille des noms de l'annuaire ; une barre de
    défilement fine quand la liste dépasse (les anneaux, les bijoux, les armes). En bas, « Mis à
    jour il y a 14 h » une seule fois quand l'équipement et les talents ont le même âge ; au
    survol, l'âge de chacun.

## Les talents

12. **Les arbres.** Trois boutons avec l'icône, le nom (en français dans un client français) et
    les points. L'info-bulle d'un arbre liste ses talents appris, en or au rang maximal, en vert
    en partie, puis « Cliquer pour voir l'arbre ».
13. **Les deux spécialisations.** Deux boutons n'apparaissent qu'avec deux groupes, nommés
    d'après leur arbre principal (« 1 · Givre », « 2 · Feu » ; « Spé 1 » sans arbre principal) ;
    celle qu'on regarde est bordée d'or, l'active porte une coche (son info-bulle le dit). Le
    bouton de l'arbre affiché est bordé d'or aussi. L'en-tête en trois lignes : le nom,
    « Niveau 30 Troll Voleur », puis « Membre · Orange » (le rang en gris, l'équipe dans sa
    couleur) ; un long nom de race passe à la ligne et pousse le reste. Avec une seule
    spécialisation, aucun vide sous l'en-tête. « Assassinat » tient en entier à côté de
    « Combat » et « Finesse ». « Armurerie » dans la barre de titre.
14. **L'arbre.** Un clic sur un arbre le dessine à la manière de Classic, sur toute la largeur du
    tiroir : le fond de l'arbre jusque derrière le dernier palier, les talents à leur place, chacun avec son rang (« 4/5 »), appris
    en or ou en vert, non appris en gris, les branches et flèches
    allumées quand le prérequis est rempli. **« Équipement »** revient à la liste.
15. **L'info-bulle d'un talent.** Son nom, « Rang 2/5 », puis le texte du jeu à ce rang. À
    vérifier sur :
    - un talent à un rang **intermédiaire** (2 sur 3, 3 sur 5) : le texte de ce rang-là ;
    - un talent à **un seul rang** ;
    - un talent **non appris** : « Rang 0/N » et le texte du rang 1.
    Le texte peut arriver une seconde après le nom : l'info-bulle se complète toute seule.
16. **Changer de personnage sur un arbre.** La même classe garde le même arbre ; une autre classe
    passe à son arbre principal ; sans talents, la liste d'équipement revient. Rouvrir la fiche
    commence toujours par l'équipement.
17. **Trois classes au moins**, dont un chasseur et un druide (leurs arbres ont des liens
    inhabituels) : les branches tombent juste.

## Le reste

18. **L'anglais.** `/pp langue en` : la fiche ouverte passe en anglais, noms d'arbres compris.
19. **Les options.** Options > AddOns > Parse Partout > Annuaire : **Fiche de l'Armurerie** sous
    « Données de l'Armurerie », grisée quand celle-ci est décochée. Décochée : plus de fiche, et
    le clic sur une ligne replie les alts comme avant.
20. **Sans fiche dans le pack.** Avec le pack quotidien tant que la fiche n'y est pas : le clic
    sur une ligne replie comme avant, aucune fiche vide.
21. **Les artisans** (la fenêtre des métiers, onglet Guilde) : leur tiroir glisse comme avant.

---

*Checking a guildmate's equipment and talents beside the directory (#134). Something that
doesn't work: a [bug report](https://github.com/Spotnick2/ParsePartout/issues) with what
`/pp failures` says.*

**Before you start.** `/console scriptErrors 1`, then one of two sources:
- the guild's pack built with the sheet (`python Tools\armory_pack.py build --sheet`, then
  `pwsh Tools\deploy.ps1 -Pack <staging>\ParsePartout_Armory`) and a `/reload`;
- or, without a pack, a development build's demo: `/pp demo armory 1` to `5`.

## The directory

1. **The click.** Left-clicking a member's row opens the sheet, sliding out of the window's right
   edge. Clicking another row switches character; the same row closes it. The chosen row is
   highlighted in gold.
2. **The character shown.** A person's row shows their main: the sheet is the main's, even
   while they play an alt. An alt's row shows that alt.
3. **The arrow.** The arrow of a person with alts folds and unfolds them; clicking the row no
   longer folds anything. Section headers still fold on a click.
4. **Nothing else moves.** Search, filters, sort, sections and scroll stay as they were.
   Right-click still opens the member's menu.
5. **Both windows.**
   - In Parse Partout's window (`/pp`), the sheet comes out on the right, or on the left when
     the window is too close to the screen's right edge.
   - In the guild window (Annuaire tab), it comes out of the window's edge and the side tabs
     slide with it, on its outer edge (like the crafters' drawer); closed, they go back on the
     window.
   - Open, move or maximize the window: the sheet follows, and changes side when its side no
     longer has the room.
6. **One drawer at a time.** **Équipes** or **Versions** closes the sheet; the sheet closes
   them.
7. **What closes it.** Its close button, the window closing, a Blizzard tab (guild window), the
   option unticked, a member leaving the guild.

## Equipment

8. **Sections.** Armor, Accessories, Weapons; each item in its quality's colour, a green "+"
   when enchanted, "Empty" for an empty slot, "Two-handed weapon" in the off hand behind one.
9. **The tooltip.** The game's own: the suffix ("…of the Eagle"), the enchant line, the stats.
10. **Clicks.** Shift-click puts the link in the chat box; Ctrl-click previews it in the
    dressing room.
11. **An item not seen yet.** "Loading…", then its name a moment later.
11b. **Reading it.** Item names at the directory's names' size; a slim scroll bar when the list
    runs past (rings, trinkets, weapons). At the bottom, "Updated 14 h ago" once when equipment
    and talents are the same age; on hover, each one's age.

## Talents

12. **The trees.** Three buttons with the icon, the name and the points. A tree's tooltip lists
    its learned talents, gold at max rank, green partly, then "Click to see the tree".
13. **Both specs.** Two buttons show only with two groups, named after their primary tree
    ("1 · Frost", "2 · Fire"; "Spec 1" without one); the one viewed is edged in gold, the
    active one has a check mark (its tooltip says so). The shown tree's button is edged in gold
    too. The header in three lines: the name, "Level 30 Troll Rogue", then "Member · Orange"
    (the rank greyed, the team in its colour); a long race name wraps and pushes the rest down.
    With one spec, no gap under the header. "Assassination" fits whole beside "Combat" and
    "Subtlety". "Armory" in the title bar.
14. **The tree.** Clicking a tree draws it the Classic way, across the drawer's width: the tree's
    background down behind the last tier, talents in place, each with its rank ("4/5"), learned in gold or green,
    unlearned greyed, branches and arrows lit when the
    prerequisite is met. **"Equipment"** goes back to the list.
15. **A talent's tooltip.** Its name, "Rank 2/5", then the game's text at that rank. Check:
    - a talent at an **intermediate** rank (2 of 3, 3 of 5): that rank's text;
    - a **single-rank** talent;
    - an **unlearned** talent: "Rank 0/N" and rank 1's text.
    The text may arrive a second after the name: the tooltip fills itself in.
16. **Switching character on a tree.** The same class keeps the same tree; another class goes to
    its primary tree; without talents the equipment list comes back. Reopening the sheet always
    starts on the equipment.
17. **At least three classes**, a hunter and a druid among them (their trees have unusual
    links): the branches land right.

## The rest

18. **English.** `/pp language en`: the open sheet switches, tree names included.
19. **Options.** Options > AddOns > Parse Partout > Annuaire: **Armory sheet** under "Armory
    data", greyed while that is unticked. Unticked: no sheet, and a row click folds alts as
    before.
20. **A pack without the sheet.** With the daily pack while it doesn't carry the sheet: a row
    click folds as before, never an empty sheet.
21. **Crafters** (the profession window, Guild tab): their drawer slides as before.
