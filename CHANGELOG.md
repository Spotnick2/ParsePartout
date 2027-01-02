# Changelog

Les notes de version sont en français d'abord, puis en anglais.
Release notes are in French first, then English.

## v1.18.1

- **Le butin des boss :** ce que le maître du butin ramasse avant que quelqu'un d'autre ouvre le corps est maintenant dans la
  liste, et dans ce que **Publier dans le raid** écrit.
- **Moins de mémoire :** l'addon en gaspille beaucoup moins dans la page des artisans, et relit moins souvent la liste de la
  guilde. Un métier appris ou abandonné apparaît dans l'annuaire après environ une minute, parfois un peu plus.

---

- **Boss loot:** what the master looter picks up before anyone else opens the corpse is now in the list, and in what
  **Post to raid** writes.
- **Less memory:** the addon wastes much less of it on the crafters' page, and reads the guild's list less often. A
  profession learned or dropped shows in the directory after about a minute, sometimes a little more.

## v1.18.0

- **Rejoindre un ami ou un membre de la guilde :** un nouvel onglet dans la fenêtre **Social** montre ceux qui sont
  inscrits en ce moment dans la recherche de groupe du jeu, qu'ils aient l'addon ou non. Choisissez un groupe, puis
  **S'inscrire** pour demander à le rejoindre. Aussi avec `/pp rejoindre`. Pour le retirer : Options > **Groupes**.
- **Soyez averti :** à la première ouverture de cet onglet, on vous demande si vous voulez une bannière au-dessus de la discussion
  quand un ami ou un membre de la guilde cherche un groupe, ou en rejoint un qui a encore de la place. Vous pouvez changer d'avis en tout temps dans Options > **Groupes**.
- **Les onglets de l'addon** ne paraissent plus sélectionnés avant votre premier clic, et un seul onglet à la fois l'est dans la
  fenêtre Social. Celui des invitations de raid a sa propre icône, un sac doré.

---

- **Join a friend or a guildmate:** a new tab in the **Social** window shows who is listed in the game's group finder
  right now, whether they have the addon or not. Pick a group, then **Sign Up** to ask to join it. Also with
  `/pp join`. To remove it: Options > **Groups**.
- **Be told:** the first time you open that tab, it asks whether you want a banner over the chat when a friend or a
  guildmate looks for a group, or joins one that still has room. You can change your mind at any time in Options > **Groups**.
- **The addon's tabs** no longer look selected before your first click, and only one tab at a time does in the Social window.
  The raid invites' has its own icon, a gold bag.

## v1.17.0

- **Des joueurs de votre niveau :** dans l'annuaire, cochez **Mon niveau ±5** pour voir qui joue en ce moment un
  personnage proche du vôtre, alts compris. Pratique pour une quête ou un donjon en montant de niveau.
- **Le clic droit sur un joueur, partout :** le menu du jeu (chuchoter, inviter, copier le nom...) s'ouvre aussi
  dans le panneau **Équipes**, sur la fiche de l'**Armurerie**, sur les **artisans** d'un objet et dans les
  **Invitations de raid**. Si le joueur est sur un alt, le menu vise cet alt.
- **`!pp info` :** écrivez-le dans la discussion de guilde, et un utilisateur de Parse Partout vous chuchote les liens de
  l'addon et de l'Armurerie. Pratique pour qui ne l'a pas encore. Pour ne pas répondre : Options > **Parse Partout**.

---

- **Players around your level:** in the directory, tick **My level ±5** to see who is playing a character
  close to yours right now, alts included. Handy for a quest or a dungeon while levelling.
- **Right-click a player, everywhere:** the game's menu (whisper, invite, copy the name...) now also opens in the
  **Teams** panel, on the **Armory** sheet, on an item's **crafters** and in **Raid invites**. If the player is on
  an alt, the menu acts on that alt.
- **`!pp info`:** type it in guild chat, and one Parse Partout user whispers you the links to the addon and the
  Armory pack. Handy for anyone who doesn't have it yet. Not to answer: Options > **Parse Partout**.

## v1.16.0

- **La progression de la guilde en raid :** une nouvelle vue de l'annuaire. Les boss tués par la guilde dans chaque
  raid, ses rangs (monde, région, serveur), et où en est chaque équipe, d'après **Warcraft Logs**. C'est l'onglet
  **Progression** sous la fenêtre de `/pp`. Elle demande l'addon **Parse Partout Armurerie**, mis à jour
  chaque jour. Pour la masquer : Options > Parse Partout > **Guilde**.
- **Une équipe compte les logs envoyés sous son nom :** choisissez votre équipe en envoyant un log à Warcraft
  Logs, sinon il ne compte que pour la guilde.
- **Dans la fenêtre de guilde,** le bouton **Aperçu** devient un menu : **Annuaire**, **Aperçu**, **Progression**.
- **Demander un artisan sans lien :** après `!pp artisan`, le nom complet de l'objet suffit, en français ou en
  anglais, avec ou sans majuscules et accents. Un nom inconnu reçoit une réponse qui le dit.
- **Le butin des boss de raid :** dès qu'un membre du raid ouvre le butin d'un boss, une petite fenêtre montre ce
  qui est tombé à tous ceux qui ont activé les **aides de raid et de donjon**. Un bouton le publie dans la discussion du raid,
  jamais de lui-même, et sans répéter ce que Gargul y a déjà annoncé. La commande `/pp butin` la rouvre.
  Pour la masquer : Options > Parse Partout > **Raid et donjons**.
- **Corrigé :** après la question sur le partage de la banque d'un core, **Quitter le jeu** pouvait être bloqué.

---

- **The guild's raid progress:** a new view of the directory. The bosses the guild has killed in each raid, its
  ranks (world, region, server), and where each team stands, from **Warcraft Logs**. It's the **Progress** tab
  under the `/pp` window. It needs the **Parse Partout Armurerie** addon, updated every day. To hide it:
  Options > Parse Partout > **Guild**.
- **A team counts the logs uploaded under its name:** pick your team when you upload a log to Warcraft Logs,
  or it counts only for the guild.
- **In the guild window,** the **Overview** button is now a menu: **Directory**, **Overview**, **Progress**.
- **Ask for a crafter without a link:** after `!pp craft`, the item's full name is enough, in
  French or English, with or without capitals and accents. A name it doesn't know gets an answer saying so.
- **Raid bosses' loot:** as soon as a raid member opens a boss's loot, a small window shows what dropped to
  everyone who turned on the **raid and dungeon helpers**. A button posts it in raid chat, never by
  itself, and without repeating what Gargul already announced. The command `/pp loot` opens it again. To hide it: Options > Parse Partout > **Raids and dungeons**.
- **Fixed:** after the question about sharing a core's bank, **Exit Game** could be blocked.

## v1.15.0

- **Un addon plus léger, avec des modules à activer :** les **invitations de raid** et les **aides de
  raid et de donjon** (la vérification des consommables à l'appel, le rappel de réparer, le Réal oublié
  sur un boss, la barre d'outils…) sont maintenant **désactivées pour tout le monde**, même si vous vous
  en serviez. **Pour les activer :** Options > **Parse Partout**, sous **Modules à activer**. Vos
  réglages sont gardés.
- **Les options font peau neuve :** des encadrés titrés, une option par ligne, des menus déroulants,
  et les explications au survol.
- **L'aperçu de la guilde :** une seconde vue de l'annuaire. Combien de joueurs
  sont en ligne, les classes de la guilde et de chaque équipe dans un même tableau, et les métiers.
  **Cliquez sur un nombre** du tableau ou d'un métier pour voir qui. **Niveau 60 uniquement** ne garde
  que les niveaux 60 dans le tableau. C'est l'onglet **Aperçu** sous la
  fenêtre de `/pp`, et le bouton **Aperçu** dans la fenêtre de guilde. Pour le masquer : Options > Parse
  Partout > **Guilde**.
- **Moins de pages :** **Guilde** réunit l'annuaire, l'Armurerie, la carte du monde et le niveau 60.
  **Artisans et objets** réunit les artisans et les noms d'objets. **Raid et donjons** reprend la page
  **Appel**. **Alts et discussion** réunit vos personnages et les mains dans la discussion. Les
  versions sont sur la page **Parse Partout**.
- **La guilde de banque d'un core :** si vous cessez de mener un core pendant que vous tapez son nom, le
  texte est abandonné au lieu d'être enregistré pour votre nouveau core.

---

- **A lighter addon, with modules to turn on:** the **raid invites** and the **raid and dungeon
  helpers** (the consumables check at a ready check, the repair reminder, the Real left on a boss, the
  tools bar…) are now **off for everyone**, even if you were using them. **To turn them on:** Options >
  **Parse Partout**, under **Modules to turn on**. Your settings are kept.
- **The options have a new look:** titled panels, one option a line, dropdown menus, and the
  explanations on hover.
- **The guild overview:** a second view of the directory. How many players are online,
  the classes of the guild and of each team in one table, and the professions. **Click a number** in
  the table or beside a profession to see who. **Level 60 only** keeps the table to level 60s. It's the **Overview** tab under the `/pp` window, and the **Overview**
  button in the guild window. To hide it: Options > Parse Partout > **Guild**.
- **Fewer pages:** **Guild** brings together the directory, the Armory, the world map and level 60.
  **Crafters and items** brings together the crafters and the item names. **Raids and dungeons** takes
  in the **Ready check** page. **Alts and chat** brings together your characters and the mains in chat.
  The versions are on the **Parse Partout** page.
- **A core's bank guild:** if you stop leading a core while typing its name, the text is dropped
  instead of being saved for your new core.

## v1.14.0

- **Les panneaux de l'appel se déplacent et se masquent :** vos consommables et vos buffs. Alt + clic
  gauche pour les déplacer (leur place est gardée), clic droit pour les masquer jusqu'au prochain
  appel, Alt + clic droit pour les remettre à leur place. Le panneau du chef de raid se ferme aussi
  d'un clic droit.
- **Le panneau du chef de raid montre les flacons :** qui n'en a pas, avec les buffs et la
  nourriture ; le survol d'un joueur nomme le sien. Et vous choisissez ce qu'il montre : chaque buff
  de classe, la nourriture, le flacon. Dans Options > Parse Partout > **Appel**.
- **Le panneau du chef de raid :** il attend la vraie fin de l'appel. Une réponse donnée à la toute
  dernière seconde pouvait s'afficher « sans réponse ».
- **Votre préparation à l'appel :** la Pierre de soins n'est plus vérifiée par défaut, les démonistes
  les créant une à une. Pour la vérifier, cochez-la dans Options > Parse Partout > **Préparation au
  combat**.
- **Le main dans la discussion :** le main d'un alt suit aussi son nom quand il quitte la guilde ou
  en est renvoyé. Et quand un alt arrive, une ligne dit de qui il est l'alt dès que le lien est sûr.
  Pour ceux qui ont coché l'option, dans Options > Parse Partout > **Discussion**.

---

- **The ready check panels move and hide:** your consumables and your buffs. Alt + left-click to move
  them (their place is kept), right-click to hide them until the next ready check, Alt + right-click
  to put them back. The raid leader's panel closes with a right-click too.
- **The raid leader's panel shows flasks:** who has none, with the buffs and the food; hover
  a player for the name of theirs. And you choose what it shows: each class buff, food, the flask. In
  Options > Parse Partout > **Ready check**.
- **The raid leader's panel:** it waits for the ready check's real end. An answer given at the very
  last second could show as "no answer".
- **Your preparation at the ready check:** the Healthstone is no longer checked by default, as
  warlocks make them one at a time. To check it, tick it in Options > Parse Partout > **Raid
  preparation**.
- **The main in chat:** an alt's main also follows their name when they leave the guild or are
  removed from it. And when an alt joins, a line says whose alt they are once the link is sure. For
  those who ticked the option, in Options > Parse Partout > **Chat**.

## v1.13.0

- **Nouveau : n'oubliez plus vos Réals de Terremine ternis.** Dans les donjons dont chaque boss
  en donne un par jour, à partir du niveau 52, l'icône de la monnaie, en grand, brille en haut de l'écran dès
  la fin du combat, jusqu'à ce que vous preniez le vôtre. Un clic droit la masque, Alt + clic gauche la déplace. Pour ne plus la
  voir du tout : Options > Parse Partout > **Raid et donjons**.
- **Nouveau : à qui il manque vos buffs.** Prêtres, druides, mages et paladins : à chaque appel, en
  raid et en donjon, un petit panneau vous dit à qui il manque un buff que vous savez lancer, par
  groupe, et chez qui il se termine bientôt. Il se met à jour pendant que vous buffez. Vous seul le voyez. À activer
  dans Options > Parse Partout > **Appel**.
- **Nouveau : qui n'est pas prêt, et pourquoi.** Chef de raid et assistants : dans un raid, à chaque
  appel, un panneau montre ceux qui retiennent le raid (pas prêts, morts, hors ligne, en attente) et
  les buffs et la nourriture qui manquent, par joueur et par buff. Le résultat reste affiché ; `/pp appel` le rouvre. Vous
  seul le voyez. À activer dans Options > Parse Partout > **Appel**.
- **Apparence Verre :** les panneaux de l'appel sont presque opaques (95 %), lisibles quel que soit le
  décor derrière.
- **Options :** les trois aides de l'appel ont maintenant leur page, **Appel**.
- **Buffs manquants à l'appel :** un chasseur qui feint la mort n'est plus compté comme mort.
- **Préparation au combat :** la liste du chasseur Survie ne propose plus l'Huile des ténèbres,
  affaiblie par Blizzard le 22 décembre.
- **Le nom d'un objet dans l'autre langue :** 17 noms anglais de plus, ajoutés par le serveur.

---

- **New: no more forgotten Tarnished Undermine Reals.** In the dungeons whose bosses each give one
  a day, from level 52, the currency's icon, large, glows at the top of the screen as soon as the fight ends,
  until you loot yours. A right click hides it, Alt + left-click moves it. To turn it off for good: Options > Parse Partout >
  **Raids and dungeons**.
- **New: who is missing your buffs.** Priests, druids, mages and paladins: at each ready check, in
  raids and dungeons, a small panel tells you who is missing a buff you can cast, by group, and
  whose is running out. It updates as you buff. Only you see it. Turn it on in Options > Parse
  Partout > **Ready check**.
- **New: who isn't ready, and why.** Raid leaders and assistants: in a raid, at each ready check, a
  panel shows who is holding the raid up (not ready, dead, offline, waiting) and the missing buffs
  and food, by player and by buff. The result stays up; `/pp check` opens it again. Only you see it. Turn it on in
  Options > Parse Partout > **Ready check**.
- **Glass look:** the ready check panels are nearly opaque (95%), readable whatever is behind them.
- **Options:** the three ready check helpers now have their own page, **Ready check**.
- **Missing buffs at the ready check:** a hunter feigning death no longer counts as dead.
- **Raid preparation:** the Survival hunter's list no longer offers Shadow Oil, which Blizzard
  weakened on December 22.
- **An item's name in the other language:** 17 more English names, added by the server.

## v1.12.0

- **Nouveau : votre préparation à l'appel.** Dans un raid, à chaque appel, un panneau
  au-dessus de la fenêtre du jeu vous montre ce qui est actif et pour combien de temps, ce qui
  attend dans vos sacs et ce qui manque : flacon, nourriture, élixirs, armes, Pierre de soins.
  Il donne aussi votre spécialisation, le biome du raid et votre durabilité, et vous avertit d'un
  objet cassé, d'un emplacement vide au niveau maximal ou de la carotte de la monture
  restée en place.
  Vous seul le voyez. La liste est celle de votre spécialisation, d'après les guides de Wowhead :
  cochez ce que vous voulez vérifier dans Options > Parse Partout > **Préparation au combat**. Activé
  d'office pour les raiders et les rangs au-dessus ; les autres peuvent l'activer. Chaque
  personnage a ses réglages.
- **Une option d'apparence** pour ce panneau : en **Automatique**, le verre de Glass UI quand
  Glass UI habille Parse Partout, l'apparence du jeu sinon ; **WoW Forever**, toujours celle du
  jeu ; **Verre**, toujours le verre, celui de Glass UI ou le nôtre.
- **Buffs manquants à l'appel :** le Poisson cuirassé et la Fizzy Energy Drink
  comptent maintenant comme nourriture de combat.

---

- **New: your preparation at the ready check.** In a raid, at each ready check, a panel
  above the game's window shows you what is active and for how long, what is waiting in your bags
  and what is missing: flask, food, elixirs, weapons, Healthstone. It also gives your
  specialization, the raid's biome and your durability, and warns you of a broken item, an empty
  slot at the level cap or the mount's carrot left on. Only you see it. The list is
  your specialization's, from Wowhead's guides: tick what you want checked in Options > Parse
  Partout > **Raid preparation**. On by default for raiders and the ranks above; the others can turn it
  on. Each character has its own settings.
- **A look option** for this panel: on **Automatic**, Glass UI's glass when Glass UI dresses
  Parse Partout, the game's look otherwise; **WoW Forever** is always the game's; **Glass** is
  always glass, Glass UI's or our own.
- **Missing buffs at the ready check:** Plated Armorfish and Fizzy Energy Drink now count as
  combat food.

## v1.11.0

- **Nouveau : la barre d'outils de raid**, une petite barre de verre doré pour le meneur du raid
  et ses assistants. Les huit
  marques sur votre cible (un second clic l'enlève ; clic droit : son **marqueur au sol**, à
  l'endroit que vous cliquez ensuite, souligné d'or tant qu'il y est), **Effacer** (Maj-clic :
  toutes les marques ; clic droit : tous les marqueurs au sol), **Suivante**, qui
  passe d'elle-même du crâne à la croix, à la lune puis au carré (hors combat ; en combat, elle
  garde sa marque), un **Appel** et un **Pull**
  de 10 secondes (5 ou 15 à votre choix) : son chronomètre compte les secondes, et un clic
  l'annule.
  Ce sont les marques, l'appel et le compte à rebours du jeu : tout le raid les voit, même sans
  Parse Partout. Elle se montre en groupe dans le contenu que vous choisissez : les raids par
  défaut, les donjons ou le monde extérieur si vous les cochez. Elle reste en combat ; sans les
  droits nécessaires, elle s'estompe et dit pourquoi (en groupe, tout le monde peut marquer,
  mais l'appel et le pull restent au meneur). Glissez-la par le logo, ou verrouillez-la.
  Horizontale ou verticale, sur une à quatre rangées (chacune centrée, un séparateur entre
  ses groupes de boutons), la taille et l'espacement des icônes à
  votre goût, sur sa propre page d'options. Elle peut aussi porter les signaux du jeu
  (**Attaquer**, **Aider**, **Avertissement**, **J'arrive**) : une case à cocher. Ceux-là sont
  à tout le groupe, meneur ou non, sauf si le meneur les a réservés (Restreindre les
  signaux : ils grisent alors, et leur info-bulle le dit) : un clic, puis un clic sur l'endroit à signaler ;
  Maj-clic, sur votre cible (le modificateur se choisit, et les deux s'inversent). Comme sur les barres d'action, chaque bouton montre son
  raccourci clavier ; la marque suivante, l'appel et le pull ont les leurs dans les
  raccourcis du jeu, sous « Parse Partout ». Chaque marque y a aussi le sien : il marque
  la créature sous la souris, sinon votre cible, même en combat, comme celui de la marque
  suivante ; avec Maj, son marqueur au sol sous la souris.
  Désactivée par défaut : Options > Parse Partout > **Barre d'outils de raid**.
- **Nouveau : les buffs manquants à l'appel.** Quand vous lancez un appel comme meneur ou
  assistant, Parse Partout écrit dans la discussion du raid (ou du groupe) qui n'a pas ses buffs
  de classe (Robustesse, Marque du fauve, Intelligence, une Bénédiction, chacun seulement si sa
  classe est dans le groupe) ou une nourriture de combat (pas celle de pêche ou d'expérience) :
  `PP :: Buffs manquants : 3`, puis une ligne par buff avec les noms et leur groupe. Le bouton
  **Buffs** de la barre d'outils fait de même hors combat, sans lancer d'appel. Jamais en
  combat, et un membre
  dont les buffs ne se lisent pas n'est jamais nommé. Désactivé par défaut : Options > Parse
  Partout > Raid et donjons.
- **Artisans :** les données des recettes nettoyées de sept sorts qui ne sont pas des recettes.
  La liste ne change pas.

---

- **New: the raid tools bar**, a small golden glass bar for the raid's leader and assistants.
  The eight marks on your
  target (a second click takes it off; right-click: its **ground marker**, where you click
  next, underlined in gold while it's down), **Clear** (Shift-click: every mark; right-click:
  every ground marker), **Next**, which moves on by itself from the skull
  to the cross, the moon and the square (out of combat; in combat it keeps its mark), a **Ready** check and a 10-second **Pull** (5 or 15 if
  you prefer): its stopwatch counts the seconds down, and a click cancels it. They're the game's
  own marks,
  ready check and countdown: the whole raid sees them, even without Parse Partout. It shows in a
  group in the content you choose: raids by default, dungeons or the open world if you tick
  them. It stays in combat; without the rights it needs it fades and says why (in a party anyone
  can mark, but the ready check and pull stay the leader's). Drag it by the logo, or lock it.
  Horizontal or vertical, on one to four rows (each centred, a divider between its groups of
  buttons), with the icons' size and spacing to your taste,
  on its own options page. It can also carry the game's pings (**Attack**, **Assist**,
  **Warning**, **On My Way**): one tick box. Those are the whole group's, leader or not,
  unless the leader restricted them (Restrict Pings To: they then grey out, and their tooltip
  says so): a
  click, then a click on the spot to ping; Shift-click, on your target (the modifier is yours
  to choose, and the two can be swapped). As on
  action bars, each button shows its key binding; the next mark, the ready check and the pull
  have their own in the game's Key Bindings, under "Parse Partout". Each mark has one there
  too: it marks the creature under the mouse, else your target, even in combat, as the next
  mark's does; with Shift, its ground marker under the mouse.
  Off by default: Options > Parse Partout > **Raid tools bar**.
- **New: missing buffs at the ready check.** When you start a ready check as leader or
  assistant, Parse Partout writes in raid (or party) chat who lacks their class buffs
  (Fortitude, Mark of the Wild, Intellect, a Blessing, each only when its class is in the group)
  or a combat food (not the fishing or experience one): `PP :: Missing buffs: 3`, then one line
  per buff with the names and their group. The tools bar's **Buffs** button does the same out
  of combat, without a ready check. Never in combat, and a member whose buffs can't be read is never named. Off by
  default: Options > Parse Partout > Raids and dungeons.
- **Crafters:** the recipe data cleaned of seven spells that aren't recipes. The list doesn't
  change.

## v1.10.0

- **Nouveau : les banques de guilde, relevées et partagées.** Quand vous ouvrez le coffre de
  Parse Partout, ou celui de la guilde de banque d'un core sur un personnage banquier, Parse
  Partout note ce qu'il contient et son or. Il passe ensuite ce relevé, en arrière-plan, aux
  membres qui peuvent voir cette banque : celle de la guilde à votre rang, celle d'un core à ses
  meneurs et à ses raiders. Rien en combat, ni en raid ou en champ de bataille.
- **La fenêtre des banques** : **/pp banque**, ou le bouton **Banque** de l'Annuaire, ouvre
  les banques que vous pouvez voir, de n'importe où, dans le décor du coffre de guilde du jeu. Leur contenu est rangé par onglets
  (Matériaux, Consommables, Équipement, Recettes, Autre), un seul ou trois côte à côte, avec une
  recherche, leur or et l'âge du relevé. Un relevé plus récent annoncé est demandé dès que vous
  ouvrez la banque. Lecture seule ; jamais en combat ni pendant un écran de chargement.
- **Au coffre de guilde**, un onglet de plus sous ceux du coffre, au logo de Parse Partout,
  ouvre la fenêtre des banques à côté : la banque de la guilde à votre rang au coffre de Parse
  Partout, celle du core au coffre de sa guilde de banque.
- **/pp banque texte** donne la même liste en texte. Hors de Parse Partout, sur tout personnage,
  même sans guilde, la fenêtre et le texte montrent les relevés que votre compte a faits ou reçus.
- La guilde de banque d'un core est, par défaut, celle qui porte son nom (Parse Orange pour
  Orange). Son meneur peut en choisir une autre dans Options > Parse Partout > **Banques**.
- Sur un personnage banquier, Parse Partout demande une seule fois s'il peut relever la banque
  pour le core. Votre réponse se change sur la même page.
- Pas encore pris en charge : une banque dont vous voyez plus d'un onglet.
- **Artisans et What's Training** : avec What's Training 12.1.0 ou plus récent, passer de sa
  page à celle des artisans de la guilde, ou l'inverse, n'en laisse plus qu'une à l'écran dans la
  fenêtre des métiers.
- **Noms d'objets** : les objets que Blizzard a ajoutés le 17 décembre (Gangrebrant, Élan
  druidique gris, …) ont aussi leur nom dans l'autre langue.
- **Nouveau : les aides de raid et de donjon**, une extension chargée seulement dans une instance
  où l'une d'elles sert, jamais ailleurs. La première : **réparez avant le raid.** En entrant dans
  un raid, si votre objet le plus usé est sous 50 % (ou 25 %, ou 75 %, à votre choix), un grand
  message, une ligne dans la discussion qui nomme l'objet et un son vous le rappellent. Si vous
  entrez en combat, le rappel attend la fin du combat. Rien n'est envoyé. Options > Parse
  Partout > **Raid et donjons**.

---

- **New: the guild banks, recorded and shared.** When you open Parse Partout's vault, or the
  vault of a core's bank guild on a bank character, Parse Partout notes its contents and gold. It
  then passes that record, in the background, to the guildmates who may see that bank: the
  guild's to your rank, a core's to its leads and raiders. Nothing in combat, nor in a raid or a
  battleground.
- **The bank window**: **/pp bank**, or the Directory's **Bank** button, opens the banks you
  may see, from anywhere, dressed as the game's guild vault. Their contents are sorted into tabs (Materials, Consumables, Equipment,
  Recipes, Other), one or three side by side, with a search, their gold and the record's age. A
  newer record announced is asked for as soon as you open the bank. Read only; never in combat or
  during a loading screen.
- **At the guild vault**, one more tab under the vault's own, with Parse Partout's logo, opens
  the bank window beside it: the guild's bank at your rank at Parse Partout's vault, the core's
  bank at its bank guild's vault.
- **/pp bank text** gives the same list as text. Outside Parse Partout, on any character, even one
  without a guild, the window and the text show the records your account made or received.
- A core's bank guild is, by default, the one named after it (Parse Orange for Orange). Its lead
  can choose another in Options > Parse Partout > **Banks**.
- On a bank character, Parse Partout asks only once whether it may record the bank for the core.
  You can change your answer on the same page.
- Not supported yet: a bank where you see more than one tab.
- **Crafters and What's Training**: with What's Training 12.1.0 or newer, switching from its page
  to the guild crafters' page, or back, now leaves only one of them shown in the profession
  window.
- **Item names**: the items Blizzard added on December 17 (Felbrand, Gray Druid Moose Mount, …)
  have their name in the other language too.
- **New: the raid and dungeon helpers**, an extension loaded only in an instance where one of them
  is useful, never elsewhere. The first: **repair before the raid.** When you enter a raid and
  your most worn item is below 50% (or 25%, or 75%, your choice), a large message, a chat line
  naming the item and a sound remind you. If you're in combat, the reminder waits until the
  fight ends. Nothing is sent. Options > Parse Partout > **Raids and dungeons**.

## v1.9.0

- **Nouveau : vos alts, reconnus par l'addon.** Parse Partout reconnaît vos personnages : ceux
  du même compte, et ceux de vos autres comptes WoW du même Battle.net quand deux sont en ligne en
  même temps. Il les partage avec la guilde, et l'annuaire d'un membre qui a cette version les montre
  comme une seule personne dès qu'il a reçu la confirmation de chacun, avec « Lien confirmé par
  l'addon » dans l'infobulle. Sans note, et personne ne peut s'ajouter à vous : chaque personnage confirme le lien lui-même.
- **À faire** : connectez-vous une minute ou deux sur chacun de vos personnages, hors combat, pour
  qu'il confirme. Il en manque un ? Repassez sur les autres : ils ne le connaissaient pas encore.
- Une nouvelle page d'options, **Alts**, liste vos personnages : choisissez votre principal, ou
  retirez un personnage qui n'est pas le vôtre avec **Pas à moi**. Rien n'est envoyé en combat.
  Vous ne voulez pas partager ? Décochez la case en haut de la page, sur chacun de
  vos comptes WoW.
- **Invitations de raid** : un joueur dans deux équipes est invité sur le personnage de
  l'équipe, même quand son principal est un autre.
- **Nouveau, optionnel : le main dans la discussion.** Quand un membre parle sur un alt, son
  main suit son nom : « [Ombrelune Vaillefer (Garance)] ». Seulement les liens sûrs, jamais vos
  propres messages. À cocher dans Options > Parse Partout > **Discussion**, avec un aperçu.

---

- **New: your alts, recognised by the addon.** Parse Partout recognises your characters: this
  account's, and those on your other WoW accounts on the same Battle.net when two are online at the
  same time. It shares them with the guild, and the directory of a guildmate with this version shows
  them as one person once it has received each one's confirmation, with "Link confirmed by the addon"
  in the tooltip. No note needed, and
  nobody can add themselves to you: each character confirms the link itself.
- **To do**: log in on each of your characters for a minute or two, out of combat, so it confirms.
  One still missing? Log in on the others again: they didn't know it yet.
- A new options page, **Alts**, lists your characters: pick your main, or remove a character
  that isn't yours with **Not mine**. Nothing is sent in combat. Don't want to share? Untick the
  box at the top of the page, on each of your WoW accounts.
- **Raid invites**: a player in two teams is invited on that team's character, even when their
  main is another one.
- **New, optional: the main in chat.** When a guildmate speaks on an alt, their main follows
  their name: "[Ombrelune Vaillefer (Garance)]". Sure links only, never your own messages. Tick
  it in Options > Parse Partout > **Chat**, with a preview.

## v1.8.0

- **Nouveau : la guilde sur la carte du monde.** Ouvrez la carte : une pastille dorée dit combien
  de membres sont en ligne dans chaque zone, et les nomme au survol, avec leur niveau et leur
  équipe. Dans le coin de la carte, le nombre de membres en ligne, et au survol, les lieux les
  plus fréquentés, donjons et raids compris ; sur la carte d'une zone, ceux qui y sont. Le jeu donne leur
  zone, jamais leur position. Un clic sur ce coin masque les pastilles, un autre les ramène ; le
  menu des filtres de la carte a le même choix, **Membres de la guilde**.
- **Noms d'objets** : les quelque 5 800 objets que le serveur ajoute lui-même ont maintenant
  leur nom français, comme l'« Oeil d'Orgrimmar » ; sur un jeu en anglais, leur infobulle
  montre enfin la ligne « In French ».

---

- **New: the guild on the world map.** Open the map: a gold badge says how many guildmates are
  online in each zone, and names them when you hover it, with their level and team. In the map's
  corner, how many are online, and on hover, the busiest places, dungeons and raids included;
  on a zone's map, who is there. The game gives their zone, never their
  position. Click that corner to hide the badges, and again to bring them back; the map's filter
  menu has the same choice, **Guildmates**.
- **Item names**: the 5,800 or so items the server adds itself now have their French names,
  like the Eye of Orgrimmar (« Oeil d'Orgrimmar »); on an English game, their tooltip finally
  shows the "In French" line.

## v1.7.1

- **Annuaire** : Parse Rouge rejoint Parse Vert, et sa section disparaît. Un raideur dont la note
  dit encore « Rouge » se range dans les raideurs sans équipe, jusqu'à ce qu'un officier change
  sa note pour « Vert ».

---

- **Directory**: Parse Rouge joins Parse Vert, and its section is gone. A raider whose note
  still says "Rouge" shows among the raiders without a team until an officer changes their note
  to "Vert".

## v1.7.0

- **Nouveau : les noms d'objets**, sur demande. Cochez **Nom de l'objet dans l'autre langue**
  (Options > Parse Partout > Noms d'objets) : l'infobulle d'un objet ajoute son nom en anglais
  (« En anglais : Robe of Winter Night »), ou en français si votre jeu est en anglais, quand la
  traduction existe. Décoché par défaut ; les noms ne se chargent qu'une fois l'option cochée, et
  marchent partout.
- Artisans : au survol d'un artisan en ligne, sa zone, pour ne pas chuchoter à quelqu'un en
  plein donjon ou raid.
- Artisans : **Partager**, en haut du tiroir, met dans la discussion qui peut fabriquer l'objet
  (« [objet] : 2 en ligne : … 12 dans la guilde. ») ; vous choisissez le canal et appuyez sur
  Entrée. Maj-clic sur un objet met son lien dans la discussion, Ctrl-clic l'essaie.
- **Nouveau : `!pp artisan`.** Un membre, même sans l'addon, écrit `!pp artisan` (ou `!pp craft`)
  et le lien d'un objet dans la discussion de guilde : un seul utilisateur de Parse Partout qui a
  le pack de l'Armurerie lui répond en chuchotement, avec qui peut le fabriquer ; si c'est votre
  propre addon qui répond, la ligne s'affiche dans votre discussion. Rien n'est écrit dans la
  discussion de guilde. L'option **Répondre aux !pp artisan de la guilde** (page Artisans) est cochée par défaut.

---

- **New: item names**, if you want them. Tick **The item's name in the other language**
  (Options > Parse Partout > Item names): an item's tooltip adds its name in French ("In French:
  Robe de la nuit hivernale"), or in English when your game is in French, when a translation is
  available. Unticked by default; the names load only once the option is ticked, and work
  anywhere.
- Crafters: hovering an online crafter shows their zone, so you don't whisper someone in the
  middle of a dungeon or raid.
- Crafters: **Share**, at the top of the drawer, puts who can make the item into the chat box
  ("[item]: 2 online: … 12 in the guild."); you pick the channel and press Enter. Shift-click an
  item to link it in chat, Ctrl-click to try it on.
- **New: `!pp craft`.** A guildmate, even without the addon, types `!pp craft` (or `!pp artisan`)
  and an item's link in guild chat: one Parse Partout user with the Armory pack whispers them
  who can make it; when your own addon answers, the line shows in your own chat. Nothing is
  written in guild chat. The **Answer the guild's !pp craft** option (Crafters page)
  is ticked by default.

## v1.6.1

- **Annuaire** : bienvenue à **Parse Vert**, le nouveau core de la guilde ! Une note « Parse Vert »
  range son raideur dans sa section, en vert, après Parse Rouge.
- Artisans : les composants suivent le correctif de Blizzard sur 217 recettes, dont 26
  d'alchimie (un flacon demande maintenant 20 et 6 au lieu de 30 et 10). Six nouvelles
  recettes, une par métier, et le niveau requis de l'objet fabriqué sur 71 autres.
- Groupes : l'infobulle d'une annonce nomme la bonne langue pour le nom de l'activité dans
  l'autre langue (« En anglais » ou « En français »), quand le jeu et l'addon ne sont pas dans la
  même langue.

---

- **Directory**: welcome to **Parse Vert**, the guild's new core! A "Parse Vert" note puts its
  raider in its section, in green, after Parse Rouge.
- Crafters: materials follow Blizzard's hotfix to 217 recipes, 26 of them Alchemy (a flask
  now takes 20 and 6 instead of 30 and 10). Six new recipes, one per profession, and the
  crafted item's required level on 71 more.
- Groups: a listing's tooltip names the right language for the activity's name in the other
  language ("In English" or "In French") when the game and the addon use different languages.

## v1.6.0

- **Nouveau : la fiche de l'Armurerie.** Un clic sur un membre dans l'annuaire ouvre, à côté de
  la fenêtre, son équipement et ses talents, même hors ligne, tirés du pack Parse Partout
  Armurerie (www.curseforge.com/wow/addons/parse-partout-armurerie).
  - L'équipement par section (armure, accessoires, armes), chaque objet avec son info-bulle ;
    Maj-clic le met dans la discussion.
  - Les trois arbres de talents et leurs points ; un clic dessine l'arbre comme dans Classic, et
    l'info-bulle d'un talent donne son texte au rang appris. Les deux spécialisations, quand le
    membre en a deux.
  - La flèche d'un membre déplie maintenant ses alts (le clic sur la ligne ouvre la fiche).
  - Il faut le pack du 11 décembre ou plus récent ; sans lui, rien ne change.
  - Une option la désactive : Options > Parse Partout > Annuaire, « Fiche de l'Armurerie ».
- **Le pack Parse Partout Armurerie contient maintenant l'équipement et les talents** de chaque
  membre de niveau 10 ou plus, en plus de ses métiers, recettes et portrait. Tout cela est déjà
  public sur l'Armurerie de Blizzard ; le pack le rassemble pour la guilde. **Pour ne pas y
  figurer**, chuchotez à un officier ou écrivez-lui sur le Discord : vos personnages sont retirés
  du prochain pack, et les versions qui les contenaient sont supprimées de CurseForge.

---

- **New: the Armory sheet.** Clicking a member in the directory opens their equipment and talents
  beside the window, offline members included, from the Parse Partout Armory pack
  (www.curseforge.com/wow/addons/parse-partout-armurerie).
  - Equipment by section (armor, accessories, weapons), each item with its tooltip; Shift-click
    puts it in chat.
  - The three talent trees and their points; a click draws the tree the Classic way, and a
    talent's tooltip gives its text at the learned rank. Both specs, when the member has two.
  - A member's arrow now unfolds their alts (clicking the row opens the sheet).
  - It needs the pack of December 11 or newer; without it, nothing changes.
  - An option turns it off: Options > Parse Partout > Annuaire, "Armory sheet".
- **The Parse Partout Armory pack now holds each guildmate's equipment and talents**, at level 10
  or up, besides their professions, recipes and portrait. All of it is already public on
  Blizzard's Armory; the pack gathers it for the guild. **To be left out**, whisper an officer or
  message one on the Discord: your characters leave the next pack, and the versions that held
  them are deleted from CurseForge.

## v1.5.2

- Artisans : les recettes ajoutées à Forever depuis la fin septembre sont dans la liste, dont
  l'enchantement de bottes qui donne 8 % de vitesse de déplacement (Enchantements > Bottes) et
  une nouvelle recette de travail du cuir.

---

- Crafters: recipes Forever added since late September are in the list, including the boots
  enchantment that gives 8% movement speed (Enchantments > Boots) and a new Leatherworking recipe.

## v1.5.1

- Invitations de raid : un membre invité lors d'un départ précédent n'est plus dit « Dans le
  groupe » une fois qu'il a quitté le groupe.

---

- Raid invites: a member invited in an earlier start is no longer shown "In the group" once
  they've left the group.

## v1.5.0

- **Nouveau : les invitations de raid.** Dans la fenêtre Social (touche O), un onglet Parse
  Partout pour les meneurs de core et les raiders d'un core (`/pp meneur`). Le core en ligne
  d'abord, les hors ligne dans une section qu'on replie.
  - Un meneur coche les siens (ou « Tout sélectionner ») et clique sur « Lancer les
    invitations » : une ligne en guilde, un chuchotement à chacun, quelques secondes d'attente,
    puis les invitations, avec le passage en raid. Chaque ligne dit ce qui est arrivé (dans le
    groupe, refusé, pas de réponse), avec « Réinviter » et « Inviter les restants ».
  - Ceux qui jouent un alt reçoivent un mot : ils se connectent sur leur perso principal et
    chuchotent « inv » pour être invités. Un alt coché est invité tel quel. Un meneur peut aussi
    inviter une seule personne tout de suite : « Inviter » apparaît au survol de sa ligne.
  - Un raider d'un core invite d'un clic les mains en ligne de son core (« Tout inviter », ou
    « Inviter les principaux » quand quelqu'un joue un alt), sans annonce ni chuchotement, ou un à
    la fois. Sans le droit d'inviter (dans le groupe d'un autre,
    sauf assistant d'un raid), on suggère au chef du groupe.
  - Les avertissements et le délai se règlent dans Options > Parse Partout > Invitations de raid,
    qui permet aussi de tout désactiver.
- **Annuaire** : dans la colonne Rang · Équipe, Gris et Noir ne se ressemblent plus : Gris en gris,
  Noir en argent.

---

- **New: raid invites.** In the Social window (the O key), a Parse Partout tab for core leads
  and a core's raiders (`/pp lead`). The core online first, the offline ones in a section that
  folds.
  - A lead ticks their people (or "Select all") and clicks "Start invites": a guild line, a
    whisper to each, a few seconds' wait, then the invites, with the convert to a raid. Each row
    says what happened (in the group, declined, no answer), with "Invite again" and "Invite the
    rest".
  - Those playing an alt get a word: they log on to their main and whisper "inv" to be invited. A
    ticked alt is invited as it is. A lead can also invite one person right away: "Invite"
    shows when hovering their row.
  - A core's raider invites their core's online mains in one click ("Invite all", or "Invite
    mains" when someone is on an alt), with no announcement or whisper, or one at a time. Without invite rights (in someone else's group,
    unless a raid assistant), you suggest to its leader.
  - The warnings and the delay are set in Options > Parse Partout > Raid invitations, which can
    also turn it all off.
- **Directory**: in the Rank · Team column, Gris and Noir no longer look alike: Gris in grey, Noir
  in silver.

## v1.4.0

- **Annuaire** : bienvenue à **Parse Rouge**, le nouveau core de la guilde ! Une note « Parse
  Rouge » range son raideur dans sa section, en rouge, après Parse Noir.
- **Annuaire** : les équipes prennent les couleurs des parses de Warcraft Logs : Parse Gris en
  gris, Parse Bleu en bleu, Parse Mauve en mauve, Parse Orange en orange. Parse Noir passe au
  presque noir.
- **Artisans** : les détails d'une recette disent ce qu'elle fait (sa description, quand le jeu
  en a une : les enchantements, la fonte) et ce qu'elle requiert en plus des composants :
  l'enclume, la forge, le métier à tisser, le marteau de forgeron, le bâtonnet runique… Une
  option les masque (Options > Artisans).
- **Artisans** : le niveau de compétence où s'apprend une recette vient maintenant des données
  du jeu lui-même. Beaucoup sont plus bas qu'avant.

---

- **Directory**: welcome to **Parse Rouge**, the guild's new core! A "Parse Rouge" note puts its
  raider in its section, in red, after Parse Noir.
- **Directory**: the teams wear Warcraft Logs' parse colours: Parse Gris in grey, Parse Bleu in
  blue, Parse Mauve in purple, Parse Orange in orange. Parse Noir turns near-black.
- **Crafters**: a recipe's details say what it does (its description, when the game has one:
  enchantments, smelting) and what it needs besides its materials: the anvil, the forge, the
  loom, the blacksmith hammer, the runed rod… An option hides them (Options > Crafters).
- **Crafters**: the skill a recipe is learned at now comes from the game's own data. Many are
  lower than before.

## v1.3.1

- **Plus léger, encore** : la page des artisans ouverte ne se redessine plus chaque fois que le
  jeu relit la liste de la guilde sans que rien n'ait changé.
- **Artisans** : une autre catégorie, une recherche, un métier, un filtre ou un tri repartent du
  haut de la liste, au lieu de garder la position de la précédente. Dans le volet, tenir la
  barre de défilement entre deux lignes ne les fait plus clignoter.

---

- **Lighter still**: an open crafters page no longer redraws each time the game reads the guild
  list again with nothing changed.
- **Crafters**: another category, a search, a profession, a filter or a sort starts at the top
  of the list, instead of keeping the previous one's place. In the drawer, holding the scroll
  thumb between two rows no longer makes them blink.

## v1.3.0

- **L'Armurerie** : un second addon à installer, **Parse Partout Armurerie**. Avec lui,
  l'infobulle de l'annuaire montre les vrais niveaux de métier de chaque membre (ses métiers
  secondaires aussi), le nombre de recettes qu'il connaît et son portrait, tirés de l'Armurerie
  de Blizzard. **Il n'apparaît pas dans la recherche de CurseForge** : ouvrez sa page,
  www.curseforge.com/wow/addons/parse-partout-armurerie, et installez-le de là. Un nouveau pack
  sort quand les données changent, et le bas de l'annuaire dit de quand elles datent. Sans le
  pack, rien ne change. Pour ne pas y figurer, chuchotez à un officier ou écrivez-lui sur le
  Discord : vos personnages sont retirés le jour même.
- **Artisans de la guilde** : un nouvel onglet dans la fenêtre des métiers montre qui, dans la
  guilde, sait fabriquer un objet. Les objets sont rangés par catégories, comme à l'hôtel des
  ventes (les enchantements par emplacement : bottes, cape, arme…), avec une recherche, un choix
  de métier et des filtres (connu dans la guilde, disponible maintenant, j'ai les composants).
  Cliquez sur un objet pour voir ses composants, avec ce que vos sacs en contiennent, et ses
  artisans avec leur compétence : ceux en ligne d'abord, ceux qui jouent un autre de leurs
  personnages (« En ligne sur … »), puis ceux hors ligne, avec un bouton **Chuchoter**. Vos
  propres personnages artisans sont à part, en tête (avec AltStable, ceux de vos autres comptes
  aussi). Un clic droit ajoute un objet aux favoris. Les artisans viennent du pack Parse Partout
  Armurerie ; sans lui, la liste montre quand même les objets et leurs composants. Pour le
  désactiver : page Artisans des options.
- **La race dans l'annuaire** : l'infobulle d'un personnage donne maintenant sa race avec son
  niveau et sa classe (« 60 Humain Paladin »), dans la langue du jeu.
- **Groupes de la guilde** : sous la liste, **Mis à jour il y a 2 min** dit quand le tableau a
  été mis à jour pour la dernière fois : un message reçu de la guilde, ou la demande d'annonces
  que la page envoie quand elle s'ouvre. La liste se met à jour toute seule : un groupe publié
  apparaît aussitôt, sans bouton à cliquer.
- **Quand un groupe est publié** : si vous le voulez, une ligne dans la discussion, avec
  **[Voir]**, ou une petite fenêtre au-dessus de la discussion, vous avertit quand un membre de
  la guilde publie un groupe que vous pouvez rejoindre. La fenêtre montre l'instance, qui
  recrute (son portrait de l'Armurerie s'il y est), les rôles recherchés, et prend la couleur de
  son équipe de raid. Cliquez dessus pour voir le groupe, n'importe où ailleurs pour la fermer.
  Rien quand vous êtes déjà en groupe, rien pendant un chargement, rien en combat (une option),
  jamais de son, et au plus un avis par minute : les suivants sont regroupés (« Et 2 autres
  groupes »). Vous choisissez de quels rangs de la guilde. Les deux options sont désactivées par
  défaut : page Groupes des options.
- **Plus léger** : dans une grande guilde, le jeu met à jour la liste des membres toutes les
  quelques secondes. L'addon ne refait plus son annuaire à chaque fois, seulement quand quelque
  chose a changé ; pour une connexion ou un changement de zone, il met juste à jour ce membre.

---

- **The Armory**: a second addon to install, **Parse Partout Armurerie**. With it, the
  directory's tooltip shows each guildmate's real profession skill (their secondary professions
  too), how many recipes they know, and their portrait, from Blizzard's Armory. **It doesn't show
  up in CurseForge's search**: open its page,
  www.curseforge.com/wow/addons/parse-partout-armurerie, and install it from there. A new pack
  comes out when the data changes, and the foot of the directory says how old it is. Without the
  pack, nothing changes. To be left out, whisper an officer or message one on the Discord: your
  characters leave the pack that day.
- **Guild crafters**: a new tab in the profession window shows who in the guild can make an item.
  Items are sorted into categories, as at the auction house (enchantments by slot: boots, cloak,
  weapon…), with a search, a profession choice and filters (known in the guild, available now, I
  have the reagents). Click an item to see its reagents, with how many your bags hold, and its
  crafters with their skill: those online first, those playing another of their characters
  ("Online as …"), then those offline, with a **Whisper** button. Your own crafter characters are
  listed apart, first (with AltStable, those on your other accounts too). A right-click adds an
  item to your favorites. The crafters come from the Parse Partout Armory pack; without it, the
  list still shows the items and their reagents. To turn it off: the Crafters page of the options.
- **The race in the directory**: a character's tooltip now gives their race with their level and
  class ("60 Human Paladin"), in the game's language.
- **Guild groups**: under the list, **Updated 2 min ago** says when the board was last brought
  up to date: a message received from the guild, or the request for listings the page sends when
  it opens. The list updates itself: a posted group shows up at once, with no button to click.
- **When a group is listed**: if you want it, a line in chat, with **[View]**, or a small window
  above the chat tells you when a guildmate posts a group you can join. The window shows the
  instance, who is recruiting (their Armory portrait when it has one), the roles sought, and
  takes the colour of their raid team. Click it to see the group, anywhere else to close it.
  Nothing while you're already in a group, nothing during a loading screen, nothing in combat
  (an option), never a sound, and at most one notice a minute: later ones are merged ("And 2
  more groups"). You choose which guild ranks. Both options are off by default: the options'
  Groups page.
- **Lighter**: in a big guild, the game updates the member list every few seconds. The addon no
  longer rebuilds its directory each time, only when something changed; for a login or a zone
  change, it just updates that member.

## v1.2.0

- **Groupes de la guilde** : un onglet de plus dans la recherche de groupe du jeu, sous les trois
  de Blizzard (aussi le bouton **Groupes** de l'annuaire, ou `/pp groupes`). Un chef y publie son
  groupe : l'instance, les rôles recherchés (suggérés d'après l'instance et le groupe), le niveau
  minimum et une note. Les membres de la guilde postulent avec un rôle et une note, et le chef
  invite d'un clic, avec l'invitation du jeu. Sans groupe, vous pouvez vous rendre disponible
  pendant une heure. Par défaut, seuls les groupes que vous pouvez rejoindre sont affichés, et un
  groupe où vous avez postulé reste toujours en vue. Quand quelqu'un postule à votre groupe, une
  ligne dans la discussion le dit, avec **[Voir]** pour ouvrir sa candidature, et un son la
  signale (chacun a son option). Un nombre sur l'onglet et sur le bouton de la minicarte compte
  ce qui est nouveau : les candidatures, les réponses aux vôtres et les groupes que vous pouvez
  rejoindre. Un clic gauche sur le bouton l'ouvre ; Maj + clic gauche ouvre Groupes de la guilde.
  Tout reste dans la guilde : rien n'apparaît dans la recherche de groupe publique. L'option
  **Tableau des groupes de la guilde** arrête tout : rien n'est envoyé ni reçu.
- **Nouveautés** : après une mise à jour, une fenêtre montre ce qui change, en français, ou en
  anglais avec l'option **Langue des communications**, quelle que soit la langue de l'addon.
  Elle s'ouvre une fois, à la première connexion avec la nouvelle version, hors combat et dans la
  guilde Parse Partout ; jamais après une première installation. Avec plusieurs versions
  sautées, elle les montre toutes, la plus récente en haut. **Ne plus afficher** l'arrête,
  l'option **Afficher les nouveautés après une mise à jour** la remet, et `/pp nouveautes` (ou
  le bouton **Nouveautés** des options) la rouvre quand vous voulez.
- **Une version plus récente est sortie** : chaque addon dit sa version à la guilde à la
  connexion. Quand un membre a une version plus récente que la vôtre, une ligne dans la
  discussion vous le dit, une fois par session ; si vous vous connectez avec une ancienne
  version, un seul membre à jour vous répond pour que vous le sachiez tout de suite. L'option
  **Prévenir quand une version plus récente de l'addon est sortie** arrête l'avertissement, et
  **Partager la version de l'addon avec la guilde** arrête ces annonces (l'addon répond encore
  quand la direction clique sur **Vérifier**). Pour la direction, le tiroir **Versions** connaît
  désormais la version de chacun sans même vérifier.
- **Les options en pages** : la page **Parse Partout** garde ce qui touche tout l'addon
  (l'annuaire, les nouveautés, le bouton de la minicarte, les langues), et chaque fonction a sa
  page juste dessous : **Annuaire**, **Groupes**, **Versions** et **Niveau 60**.

---

- **Guild groups**: one more tab in the game's group finder, under Blizzard's three (also the
  directory's **Groups** button, or `/pp groups`). A leader posts their group there: the
  instance, the roles wanted (suggested from the instance and the group), the minimum level and a
  note. Guildmates apply with a role and a note, and the leader invites with one click, with the
  game's own invite. Without a group, you can list yourself as available for an hour. By default
  only the groups you can join are shown, and a group you applied to always stays in view. When
  someone applies to your group, a line in chat says so, with **[View]** to open their
  application, and a sound plays (each has its option). A number on the tab and on the minimap
  button counts what's new: applications, answers to yours, and groups you can join. Left-click
  the button to open it; Shift + left-click opens Guild groups.
  Everything stays in the guild: nothing shows in the public group finder. The option **Guild
  group board** turns it all off: nothing is sent or received.
- **What's new**: after an update, a window shows what changes, in French, or in English with the
  **Communications language** option, whatever the addon's language. It opens once, at the first
  login with the new version, out of combat and in the Parse Partout guild; never
  after a first install. If you skipped several versions, it shows them all, newest first.
  **Don't show this again** stops it, the option **Show what's new after an update** brings it
  back, and `/pp whatsnew` (or the options page's **What's new** button) opens it whenever you
  like.
- **A newer version is out**: each addon tells the guild its version at login. When a guildmate
  has a newer version than yours, a line in chat tells you, once a session; log in with an old
  version and a single up-to-date guildmate answers so you know right away. The option **Tell
  me when a newer version of the addon is out** turns the notice off, and **Share the addon's
  version with the guild** stops these announcements (the addon still answers when the leadership
  clicks **Check**). For the leadership, the **Versions** drawer now knows everyone's version
  without even checking.
- **Options in pages**: the **Parse Partout** page keeps what belongs to the whole addon (the
  directory, What's new, the minimap button, the languages), and each feature has its own page
  right under it: **Directory**, **Groups**, **Versions** and **Level 60**.

## v1.1.0

- **Trier l'annuaire** : un clic sur l'en-tête **Niv.**, **Personnage**, **Rang · Équipe** ou
  **Zone** trie chaque section par cette colonne (le niveau et le rang du plus haut au plus bas,
  le nom et la zone de A à Z), un second clic inverse l'ordre ; une flèche le montre. Une
  personne se classe par son main, ses alts restent dessous, triés eux aussi. Le tri ne touche pas
  la Direction : elle reste dans l'ordre des rangs, ou des noms quand **Afficher les mains** est
  décoché. Le choix est gardé d'une session à l'autre.
- `/pp version` donne la version de l'addon et celle du jeu, sans plus nommer le client sur
  lequel l'addon a été vérifié.
- **Correction** : en combat dans une instance, l'addon levait une erreur à chaque lecture de la
  liste de guilde (la liste des membres du club de guilde y est secrète). Plus d'erreur : les
  métiers restent ceux de la dernière lecture jusqu'à la fin du combat, et le clic droit ouvre le
  menu du nom de discussion.

---

- **Sort the directory**: clicking the **Lvl**, **Character**, **Rank · Team** or **Zone** header
  sorts each section by that column (level and rank highest first, name and zone A to Z), and a
  second click reverses the order; an arrow shows it. A person sorts by their main, with their
  alts kept under them, sorted too. Sorting leaves Leadership alone: it stays in rank order, or
  in name order with **Show mains** unticked. The choice is kept from one session to the next.
- `/pp version` gives the addon's version and the game's build, no longer the build the addon
  was checked on.
- **Fix**: in combat in an instance, the addon raised an error on every guild roster read (the
  guild club's member list is secret there). No more error: the professions stay as last read
  until the fight ends, and a right-click opens the chat name's menu.

## v1.0.1

- L'équipe Parse Vert devient **Parse Orange**, avec sa couleur. Une note qui dit encore
  `Parse Vert` compte pour Parse Orange, le temps que les notes changent, et la section reste
  ouverte ou fermée comme vous l'aviez laissée.

---

- The Parse Vert team is now **Parse Orange**, in its colour. A note that still says `Parse Vert`
  counts for Parse Orange while the notes change, and the section stays open or closed as you
  left it.

## v1.0.0

La première version de Parse Partout.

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
  **À relancer** liste les membres en ligne à relancer : ceux qui doivent mettre l'addon à jour,
  puis ceux qui n'ont pas répondu. La version attendue se lit dans
  les Informations de guilde (`Annuaire=1.0.0`).
- La commande `/pp` (aussi `/partout` et `/parsepartout`), et une fenêtre à l'allure du jeu, avec
  l'emblème de la guilde en portrait.
- Français d'abord, anglais aussi : l'addon suit la langue du jeu, ou celle choisie avec
  `/pp langue` ou sur la page d'options (Échap > Options > AddOns > Parse Partout).
- En bas de l'annuaire : le nombre de personnages, de mains et d'alts de la guilde. Les mains
  sont ses comptes, demandés au serveur comme le fait `/guildinfo`, sans rien écrire dans la
  discussion.
- Un bouton sur la minicarte, aussi dans la liste des addons de la minicarte : clic gauche,
  l'annuaire ; clic droit, les options. Son info-bulle compte les joueurs en ligne. Il se cache
  depuis les options.
- L'onglet de l'annuaire vient juste sous celui de la discussion, aussi avec EllesmereUI ou
  ElvUI, qui gardent leur disposition des onglets ; avec une interface qui place les onglets
  autrement, sous le dernier onglet. **Ouvrir la fenêtre de guilde
  sur l'annuaire** (option, décochée par défaut) en fait la vue par défaut de la fenêtre Guilde et
  communautés.
- Un membre qui atteint le niveau 60 est annoncé dans votre discussion, avec une fanfare ; la
  ligne et le son se coupent chacun dans les options. Rien quand GuildSpy est chargé : il
  l'annonce déjà.

---

The first release of Parse Partout.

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
  follow up** lists the online members to chase: those who need to update, then those who didn't
  answer. The expected version is read from the Guild Information
  (`Annuaire=1.0.0`).
- The `/pp` command (also `/partout` and `/parsepartout`), and a window that looks like the
  game's, with the guild's emblem as its portrait.
- French first, English too: the addon follows the game's language, or the one chosen with
  `/pp language` or on the options page (Esc > Options > AddOns > Parse Partout).
- At the bottom of the directory: the guild's number of characters, mains and alts. The mains are
  its accounts, asked of the server as `/guildinfo` does, without writing anything in chat.
- A minimap button, also in the minimap's addon list: left-click the directory, right-click the
  options. Its tooltip counts the players online. Hide it from the options.
- The directory's tab comes right under the Chat tab, also with EllesmereUI or ElvUI, which keep
  their tab layout; with a skin that places the tabs some other way, under the last tab. **Open
  the guild window on the directory**
  (an option, off by default) makes it the Guild & Communities window's default view.
- A guildmate reaching level 60 is announced in your chat, with a fanfare; the line and the sound
  each turn off in the options. Nothing when GuildSpy is loaded: it announces it already.
