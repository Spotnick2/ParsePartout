# Artisans de la guilde (#8): who in the guild can craft an item

**Status: plan, before code.** It gets an adversarial review first (CLAUDE.md, "Plans"). Its
inputs are the decisions on #8 (comments of 2026-12-04), the owner's mockup below, and what was
read or measured while writing it, each with its source.

![The owner's mockup](images/crafters-mockup.jpg)

## 1. What it is

A catalogue of everything the game's professions make. Each item shows **who in the guild can
make it**, online first, and a click whispers them. It lives in **Parse Partout's own tab of
Forever's profession window**, and its detail panel is a **drawer** on that window's right edge.

The data comes from two places:
- **Who knows which recipe:** the Armory pack (#36), every guild character's professions and
  recipe spells, built daily from Battle.net's API. There is no opt-in, no sharing between
  clients, and the crafter doesn't need to be online.
- **What a recipe makes and needs:** a new shared library, **LibForeverRecipes-1.0** (§3). The same
  data is in AltStable and Skilled today, so all three addons get it from one place.

Not in scope: crafting orders (#78, built on this catalogue later), recipe sources, and skill-up
guides (Skilled's job).

## 2. The owner's decisions (#8, 2026-12-04)

| Decision | Source |
|---|---|
| An own tab in the profession window, not the Annuaire or the guild window | #8, the main session's hand-off and the owner's answer ("extend the profession UI") |
| Its own module, with a kill switch first on its own Options page | CLAUDE.md, "Every feature module has a kill switch" |
| The layout: Retail's "Place Crafting Order" browser, a category tree, a list, a detail panel | #8, the owner's screenshots and mockup |
| The categories: Forever's auction house tree | #8 ("the AH UI has most of those categories already") |
| The detail panel docks like Skilled's drawer | #8 ("the dock is copied from ..\Skilled") |
| Enchantments are found by their own name | #8 |
| The recipe data lives in a common library | this session's question, answered "Common library now" |
| Reuse AltStable's code, not its UI | #8, the hand-off |

## 3. The recipe data: LibForeverRecipes-1.0

**Why a library:**
- AltStable's `Plugins/Professions/RecipeData.lua` (267 KB) and Skilled's `Data/RecipeData.lua`
  (98 KB) are two copies of the same facts, in two formats, both generated from
  `References\Forever\recipes\forever-recipes-<date>.tsv`. Parse Partout would add a third.
- `EMBEDDED-LIBRARIES.md` §1: two addons running the same code make a library.
- **Coverage, measured on the day's pack:** AltStable's table has 1,341 of the guild's 1,367 recipe
  spells. The other 26 are gathering skills (Herb Gathering 2366, Mining 2575, Fishing 7620...),
  which make nothing. 1,207 make an item, and 1,340 list their reagents.

**The repo** follows `EMBEDDED-LIBRARIES.md`:
- **Public**, `Spotnick2/LibForeverRecipes`, MIT (AltStable's licence; the facts are the game's).
- **No TOC.** `LibForeverRecipes-1.0.xml` loads `LibStub\LibStub.lua`, then one runtime file.
- **Tags `rN`.** Consumers pin `tag: rN` in `.pkgmeta`, and repeat the library's `ignore` list there.

**The runtime file:**
- `MAJOR, MINOR = "LibForeverRecipes-1.0", N`. An older or equal copy loading second does nothing:
  `NewLibrary` returns nil before any table is built, so the data is in memory once, however many
  addons carry it.
- **The data is facts only:** spell, item and skill ids and numbers. No names. Names come from the
  client in the player's language, and a rename can't leave them stale (AltStable's rule).
- One record per recipe spell, **only the fields its sources really supply** (Codex F6):
  `[spell] = { line, learn, orange, yellow, green, grey, makes, level, reagents, src, enchant }`
  - `line`: the skill line id. The TSV gives the profession's English name, so the generator maps
    it through a fixed table of the nine professions and three secondaries (Skilled's generator
    does the same);
  - `learn`: the skill the recipe is learned at;
  - `orange` to `grey`: the four difficulty thresholds;
  - `makes`: the item it makes, or nil;
  - `level`: that item's required level, from the client's ItemSparse (`RequiredLevel`, the newest
    build), so the list's "Niveau" needs no item cache;
  - `reagents`: `{ item, count, item, count, ... }`;
  - `src`: where it's learned (trainer, vendor, drop, quest...);
  - `enchant`: true when the spell enchants an item, from the client's own SpellEffect table
    (effect 53, `References\Forever\db`, the newest build). A blank `makes` isn't enough: 211
    recipes make no item, and 42 of them aren't enchantments (Disenchant, campfires, Draught of
    Tongues, Ironvine pieces). Measured with r1's generator: 169 enchantments, all in Enchanting,
    and Disenchant the only Enchanting recipe left out.

  **r4 (#112) appends three fields**, nil when the recipe needs none: `station` (the client's
  SpellFocusObject id: the anvil, the forge...), `tools` (`{ TotemCategory id, ... }`, in the
  client's order) and `toolitems` (`{ item, ... }`: only Flint and Tinder, 4471). Ids only:
  Parse Partout names them (the detail drawer, below). r3 took `learn` and the thresholds from
  the client's own tables.

  **r5 (#121) appends `yield`** (how many of `makes` one craft makes; 1,993 of the 2,000 item
  recipes) **and `yieldrange`** (`{ min, max }`, on the 7 whose count varies). Nothing here
  reads them yet; Glass House's craft cost reads the copy Parse Partout loads, so the pin
  matters to it.

  **r6 and r7 (#131) change data only, not the format.** The recipe list used to come from
  Wowhead pages cached on 2026-09-29, so recipes Forever added since then were missing
  (AltStable#664). r6 adds Enchant Boots - Speed (1328948, under Bottes once `CraftersSlots.lua`
  is regenerated) and Centaur Hoofwarmers (1294289). It drops 28 unreleased recipes.
  27 are the "Adaptive" sets (1252979-1253006), which have no reagents in the client. The other
  is Disorienting Smog Potion (1251750): at 71346 it still has reagents and makes item 250952,
  but no SkillLineAbility row makes it a recipe, and the new list leaves it out. r6 also lost the "drop"
  source of 20 recipes, and r7 puts it back (AltStable#666). Parse Partout went from r5 to r7.

  **r8 and r9 (#144) change data only too.** A Blizzard server hotfix (no new build) changed
  the reagents of 217 recipes. The hotfixes live in the client's `DBCache.bin`, not in the
  build's tables (wow-dev-tools#157), and r8 reads them (AltStable#668, LibForeverRecipes#16).
  r8 also adds build 71427's six new recipes (1277779 to 1277784). r9 reads SpellEffect and
  ItemSparse with their hotfixes too, which gives 71 recipes their crafted item's required
  `level` (LibForeverRecipes#18). Two of the new recipes need stations `CraftersNeeds.lua`
  didn't name (843 and 2284), so it and `CraftersSlots.lua` are regenerated at 71427.
  Parse Partout went from r7 to r9.

  **r10 and r11 (#251).** r10 adds four optional fields (LibForeverRecipes#20): `items` (the
  recipe items that teach it), `ilearn`, `favor` (its price in Merchant's Favor) and `cd` (a
  fixed key for its shared cooldown, not a text to show). Parse Partout reads none of them yet.
  r11 removes seven spells the client files under no trade-skill category, so no profession
  window lists them (LibForeverRecipes#24): 818 (the old Basic Campfire; 1229737 stays), 1213638
  Smelt Obsidian-Infused Thorium Bar, 13262 Disenchant, 43308 Find Fish, and 1235230, 1235236
  and 1235244. That leaves 2184 recipes, and no field r9 has changes on them. r11's data is
  build 1.60.1.71542's SpellEffect and ItemSparse with their hotfixes, and the 2026-12-19
  recipe list. None of the seven has an item it makes or an enchantment, so the catalogue
  (`Crafters.Catalogue`) never listed them: the crafters' list doesn't change. Mining's own spell
  (1235230) was the only recipe needing a Mining Pick (tool 165), so `CraftersNeeds.lua` drops it,
  regenerated at 71427; `CraftersSlots.lua` doesn't change. Parse Partout went from r9 to r11.

  Not in r1: how many items one craft makes, the teaching items, Merchant's Favor prices,
  cooldown groups. AltStable keeps those until its own move to the library, whose contract is
  settled then. Positional fields keep the file small. The API hides the layout.
- **The API:**
  - `lib:Recipe(spell)` returns one record's fields;
  - `lib:Makers(item)` returns the spells that make an item;
  - `lib:Recipes()` iterates over every recipe;
  - `lib:Source()` returns the TSV's date and the SpellEffect build;
  - `lib:Revision()` returns the active MINOR.

  `Makers` builds its index the first time it's called. Every function dispatches at call time
  (§5.2).
- **The upgrade** (Codex F9):
  - a newer copy refills `lib.data` in place, so the table keeps its identity, removes ids it no
    longer has, drops the `Makers` index, and sets `lib.ready = MINOR` on its last line;
  - **ready** means `lib.ready` equals LibStub's active MINOR, checked on every call;
  - results are **borrowed**: valid for one revision. A consumer keeps nothing it got from the
    library past a change of `Revision()`; Parse Partout rebuilds its catalogue when it changes;
  - a newer copy is newer data only. Within 1.0 the API only grows.

**The generator** (`Tools/gen.py` in the library): reads the newest `forever-recipes-*.tsv` (as
Skilled's does) and the newest SpellEffect and ItemSparse CSVs, checks them, and writes the runtime file. The TSV
stays the work of AltStable's generator, which reads Wowhead through the shared tool and the
client tables through `wago.py`. One source, one generator per output.

**Its tests:**
- Lua: loads through the XML; a second, older copy is a no-op; the marker check. **A real
  upgrade after `Makers` was built**, with one recipe removed and another moved to another item:
  the removed one is gone, the index follows, `Revision()` changes.
- Python: the generator against a fixture TSV, and `--check` against the committed file.

**Consumers:** Parse Partout first, as the pilot. AltStable and Skilled move in their own issues, on
their own schedules (§4 of the guide: lazy pin bumps). Their data differs a little today (Skilled's
is from 2026-10-24), so each move compares its old table with the library's.

## 4. The catalogue

### What is listed

- **Every item a recipe in the library makes,** whether or not someone in the guild knows it. The
  mockup lists items with 0 crafters. The Filters menu has "Connu dans la guilde" (known in the
  guild) to hide those.
- **Enchantments** (`enchant` in the library), each listed under its spell's name, in their own
  branch. A recipe that makes no item and isn't an enchantment (Disenchant, campfires) isn't
  listed.
- **An item several recipes make is one row** (Gold Bar: Transmute: Iron to Gold in Alchemy, Smelt
  Gold in Mining; Codex F5). Its crafters are the union, each person once. The drawer **groups
  them by recipe**: each recipe with its profession, its materials, and the characters who know
  it. The profession filter and "J'ai les composants" test each recipe; an item shows when one
  of its recipes passes both.

### The categories: the auction house's tree

- **The source:** `wow-ui-source` (forever)
  `Blizzard_AuctionHouseUI/Camelot/Blizzard_AuctionData.lua`. Its top level is Weapons
  (One-Handed, Two-Handed, Ranged, Miscellaneous), Armor, Containers, Consumables, Trade Goods,
  Projectile, Recipes, Quest Items and Miscellaneous. **Its details matter** (Codex F4):
  - Armor nests by material first (Plate, Mail, Leather, Cloth, Miscellaneous), then by slot;
    robes fold into chest; Relic and miscellaneous armor have their own branches. The **Cloak**
    node sits under Miscellaneous armor, while its filter matches the Cloth subclass and the cloak
    slot (`Blizzard_AuctionData.lua:100-110`): where a node sits and what it matches are separate
    properties of each node, and the most specific filter wins over a generic subclass match;
  - Consumables takes its subclasses from `C_AuctionHouse.GetAuctionItemSubClasses`, an auction
    API we don't call: their list is copied as data, with Item Enhancement after Bandages.
- **Its shape is copied as data:** `CraftersData.lua`, written by hand from that file, with a test
  that compares it with the file when the clone is present. A node holds its class, subclass and
  slot ids; the most specific node matching an item wins. Blizzard's auction house addon is
  load-on-demand, and we never load it.
- **Names come from the client:**
  - the `AUCTION_CATEGORY_*` and `AUCTION_SUBCATEGORY_*` strings. The client's GlobalStrings
    aren't in `wow-ui-source`, so whether they exist before the auction house loads is unknown:
    probe step 5. If they don't, the class nodes use `C_Item.GetItemClassInfo` (Weapon, Armor...)
    and the few named groupings (One-Handed, Two-Handed, Ranged) become Locale keys;
  - `C_Item.GetItemSubClassInfo` and `C_Item.GetItemClassInfo`;
  - the slot names.

  Every name is in the player's language, and the tree needs no Locale entry, unless step 5
  says otherwise.
- **Placing an item:** `C_Item.GetItemInfoInstant(item)` returns its class and subclass, and its
  slot as an **equip-location string** (`INVTYPE_CHEST`), while the tree's filters use
  `Enum.InventoryType`. An explicit string-to-enum table converts it (Codex F4). It may return
  nothing: the probe checks cold items, and `C_Item.GetItemInventoryTypeByID` too. An item it
  can't place goes in Miscellaneous. Each item is placed once per catalogue build.
- **Added on top:** Tous les objets (all items) and Favoris first, Enchantements last (Locale
  keys). An item that fits no node goes in Miscellaneous. Favourites are a right-click on a row,
  saved per account (`craftersFavorites`).
- **Enchantements opens on the slots** its enchantments go on (#82's third review): Arme à deux
  mains, Arme, Bouclier, Main gauche, Collier, Cape, Plastron, Bracelets, Gants, Bottes, Anneau,
  and Autres for one the client's table doesn't place. The slot is the client's own:
  `SpellEquippedItems` (the item class an enchantment's target must be, and its inventory types
  or weapon subclasses), read by `Tools\crafters_slots.py` into the generated
  **`CraftersSlots.lua`** (never edited by hand; regenerate it when the library or the table
  changes: `test_crafters` goes red while an Enchanting enchantment of the library has no slot).
  Under Enchantements a row's name loses the "Enchant" its slot already says: its slot and what
  it does ("Bottes - Agilité"); under a slot, only what it does ("Agilité"). The cut is at the
  name's first " - "; a name without one stays whole. The full name stays in the drawer, the
  tooltip and the search. A node opened scrolls the tree to its last child, then back to itself
  if that pushed it out (`ScrollToNearest`): Enchantements opened at the tree's bottom edge
  showed no slot (#82's third review).
- **In the mockup**, Consumables opens on Potions, Elixirs, Flasks, Food & Drink and Bandages: the
  client's consumable subclasses, read by `GetItemSubClassInfo`. The plan follows the auction
  house where it nests, and otherwise the client's subclasses.

### The list

- **Columns:**
  - **Objet** (Item): the icon and the name in its quality colour;
  - **Niveau** (Level): the item's required level (the library's `level`, §3), while a listed
    row has one. Otherwise (the Enchantements) the column is **Compétence** (Skill): the lowest
    skill the row's recipes are learned at (the library's `learn`, the catalogue's `row.learn`),
    sortable; a sort by the one gone moves to the one shown. With neither, the column goes and
    the names take its room (the owner's mockup, #82's second review);
  - **Disponibles** (Available): the number of crafters reachable now, playing the crafter or
    another of their characters (the drawer's summary breaks it down);
  - **Artisans** (Crafters): the number in the guild.

  Columns sort. The default is by name, A to Z (the owner, 2026-12-05); a column's first click
  puts the highest number first, the second the lowest. Each header's tooltip says what its
  column holds. A zero is dimmed, an online count above zero green, the crafters' count
  neutral; a favourite has the auction house's gold star on its icon's corner. Under the list,
  the number of items matching ("12 objets").
- **Whole rows** (#82, the owner's review): each list's box is as tall as a whole number of
  rows (`Panel.Snap`, again when its inset's size changes). The wheel moves a list one row at a
  time (the view's pan extent is the row's), so at either end no row shows cut in half; only a
  dragged scroll thumb can stop between two.
- **A new list starts at the top** (#97): another category, a search, a profession, a filter or
  a sort (`Panel.ListQuery`). The same list redrawn (a roster read, a name come in, a
  favourite) keeps its place. Before, Enchantements opened at its bottom when Tous les objets
  had been scrolled down. Niveau and Compétence are one column there: the redraw switching
  between them as the rows change keeps the place too (#99, Codex on #98).
- **Item names are there at once, mostly** (run #645: all 24 high-level crafted items named by
  `GetItemNameByID` without a request, seven minutes into a session; enchantment spell names
  too). So the rows have their names from the first draw. What follows is the fallback for an
  item that has none (Codex F10):
  - Each id is marked pending **before** it's requested (`ITEM_DATA_LOAD_RESULT` can arrive
    synchronously), at most a bounded number at a time. A failure or no answer within a timeout
    retires it: the row shows the item's id link, and it's never asked again this session.
  - Each name is folded once when it arrives, and redraws are coalesced (one per frame at most).
  - The search matches the names loaded so far. While some are missing it says "N noms en
    attente", and the count reaches 0, since every request ends as a name, a failure or a
    timeout. An enchantment's spell name has the same end state.
  - AltStable's `Search.lua` (a catalogue-wide search) is the precedent to reuse.
- **The hover tooltip** (the owner's "probably on the tooltip", #8): hovering a row shows the
  game's own tooltip, `GameTooltip:SetItemByID` for an item row and `SetSpellByID` for an
  enchantment row (it has only a spell id; Codex F14), then our lines: the number of crafters
  online and in the guild, and the first few online names. It's our own tooltip owner, not a
  global hook on every item tooltip.
- **The top bar:**
  - **Recherche** (a search box), folded: no case, no accents, as the Annuaire's search;
  - **the profession dropdown:** Toutes les professions, or one, named by the client, each with
    its icon (`C_TradeSkillUI.GetTradeSkillTexture`, the guild roster's own call; none when the
    client has none). The list is the catalogue's professions, never a fixed one: Forever's
    library has a few Herbalism, Skinning and Fishing recipes, so they're there;
  - **Filtres:** two groups, each titled: *Dans la guilde* (Connu dans la guilde; Disponible
    maintenant, a crafter online or on an alt) and *Pour moi* (J'ai les composants, which
    compares the reagents with `GetItemCount`, bags only, so it's cheap and needs no cache). The
    button counts them ("Filtres (2)"), and Blizzard's own reset button sits on its corner while
    one is on (`WowDropdownFilterBehaviorMixin`).
  - **The menus' look is Blizzard's** (#82): the profession and filter menus are the client's
    own menu frames, translucent as every dropdown in Forever. Making them opaque would mean
    writing Blizzard's pooled menu frame, which the module never does.
  - **The date** reads "Armurerie mise à jour le 4 déc." and its tooltip says where the data
    comes from (Battle.net's Armory, once a day), that presence is read live, and what it
    can't know (a recipe learned since, a character the Armory doesn't show).

### The detail drawer

The drawer is the "Recipe details" panel of the mockup, on the page's own dark background,
its details in the list's inset:
- **The item:** its icon, name and profession (with its icon). The name wraps on two lines at
  most, and what follows moves down with it (`Panel.LayoutHeader`). With one recipe, its
  details from the library come under the profession: the skill it's learned at and where
  (trainer, vendor, drop, quest...); with several, under each one's title. Its tooltip is the
  game's own (the item's, or the spell's for an enchantment).
- **What the recipe does and needs (#112)**, per recipe just before its Composants (with
  several, under each one's title), each line wrapping to its own height (`Panel.WrapHeight`):
  - **its description**, the recipe spell's own text in the game's gold, when the game has one
    (enchantments, smelting: about 280 recipes; most that make an item have none, the item's
    tooltip being theirs). `C_Spell.GetSpellDescription` answers "" while the spell's data
    isn't loaded, even with its name known (the API's documentation; AltStable #643's review):
    then the load is asked for once (`IsSpellDataCached` false, `RequestLoadSpellData`), and
    `SPELL_TEXT_UPDATE` or `SPELL_DATA_LOAD_RESULT` for it draws the drawer again, alone, on the
    next frame and once for both: the client can answer inside the request, which the drawer
    makes while it draws (Codex on #113).
    Nothing shows meanwhile: no blank row, no "Chargement…";
  - **Requiert :** the station, the tools in the library's order, then the tool items by their
    item names (`Live.ItemName`), e.g. "Requiert : Enclume, Marteau de forgeron, Clé plate".
    The station and tool names are the client's own, in the addon's language, from
    `CraftersNeeds.lua`: generated by `Tools/crafters_needs.py` from SpellFocusObject and
    TotemCategory in enUS and frFR (`wago.py --locale frFR`), only the ids the library uses;
    `test_crafters` fails when the library uses one it doesn't name. An id it doesn't name
    says "Poste nº N" / "Outil nº N". Not `C_TradeSkillUI.GetRecipeRequirements` (Blizzard's
    profession window's source of the names): whether it answers for a recipe the player
    doesn't know is unmeasured, and the tables answer for every recipe, offline.

  The tools aren't counted in Possédé / Requis: they aren't used up. The option **Description et
  outils des recettes** (`craftersNeeds`, on by default, under the module's switch) turns both
  lines off. The tooltips stay the game's own. Not done: whether the player carries the tool, a
  "needs a forge" filter, where the stations are.
- **Composants** (Materials): one row per reagent with the game's own item tooltip, its name
  asked for like the list's (`Live.ItemName`: the same batches and timeout), "Chargement…" while
  it comes and its id only once the client gave up (#82's third review: "#4361" in game),
  **Possédé / Requis** (Have / Need): what the bags hold green when enough, amber when some,
  a muted red when none, the need neutral. The header's tooltip says the bank doesn't count.
  The counts follow `BAG_UPDATE_DELAYED`, redrawing the drawer alone unless the list is
  filtered by them.
- **Vos personnages** (Your characters), first, when the player is a crafter. One highlighted
  line per crafter character: its name, its skill, and "Vous" or "Votre alt" where Chuchoter
  would be; no dot, no button (the owner's mockup). It answers "can I make it myself, on another
  character?" (#82's second review). Each character is judged on its own evidence (Codex on
  #82): the core takes the proven ones out of their person into one entry of their own
  (`d.mine`, `Live.MineChar`), so a character joined to them by a guessed note stays a guild
  crafter with its own presence and Chuchoter. That entry, none of it online, is reachable
  through the character playing (`d.self`: counted in Disponibles, never whispered). A character
  is the player's (#82's third
  review), for sure when it is:
  1. the one playing;
  2. one this account has played: each character that opens the page with the module on is
     recorded, `craftersOwn` (`{ [GUID] = true }`, per account);
  3. one **AltStable** says is theirs, when it's installed: its public API version 1,
     `GetCharacterProvenance` (`self`, scanned on this account, or `own-account`, one of the
     player's other accounts, proven by LibAccountSync). Optional: no TOC dependency, read under
     `pcall` at draw time (`API.AltStableOwns`);
  4. linked to the player by the Annuaire for sure.

  A **guessed** link counts only when Chuchoter would reach the player (the person's character
  online is the one playing), and says so: "Votre alt" and the gold "?", the tooltip saying it's
  a guess. A guess that doesn't reach the player stays in the guild's list, with Chuchoter.
- **Artisans de la guilde (N)**, or **Autres artisans de la guilde (N)** under Vos personnages:
  mine left out of the count and the summary; a recipe only mine says "Aucun autre artisan
  connu dans la guilde."
  - a summary without its zeros: "3 en ligne · 1 sur un autre perso", "1 en ligne", or nothing;
    with no crafter at all, "Aucun artisan connu dans la guilde." and no summary;
  - a **Masquer hors ligne** checkbox (hide offline), saved;
  - **the online crafters:** a green dot, the name in class colour, and **Chuchoter**, which opens
    the chat box prefilled with `/w Name`. Nothing is sent by itself. Counts and lists are of
    **people**, not characters: two alts of one player who both know the recipe are one crafter,
    reached through the same target (Codex F8);
  - **a crafter who is offline while the same player plays another character:** an orange dot
    and "En ligne sur <character>". The crafter may be the main or an alt; the person is
    `model.personOf[guid]` and the character online is any other of theirs (main or alt), so
    `Directory.ActiveAlt` (main-centric) gains a sibling for this. With several online, the
    first by the Annuaire's order. A link the Annuaire guessed (`c.linkGuess`) shows a gold
    "?" after it, the tooltip saying "Lien possible": inferred from the guild's notes, not
    confirmed. Chuchoter goes to the character online, never to the player (a guessed link to
    the player's own character is under Vos personnages, above);
  - **unknown presence** (a secret flag: both `online` and `offline` false) is shown as unknown,
    neither online nor offline;
  - **Hors ligne (N)**, their names in their class colour dimmed (`Panel.DIM`, 0.9), with no
    button. With Masquer hors ligne, a muted line in its place, "N artisans hors ligne masqués",
    not an empty section (#82's third review).
  - Nobody reachable: the summary says "Personne en ligne" (#82's fourth review), or
    "Personne en ligne confirmé" while someone's presence is unknown (Codex on #82).
  - The same recipe redrawn (a roster read, a name come in, the bags) keeps the reader's place,
    clamped to a row's top; a new pick starts at the top (Codex on #82).
  - The drawer's bottom edge cuts nothing (`Panel.WholeRows`): a row that doesn't fit waits for
    the scroll, and so does a heading (a section or its summary) with no row fitting under it.
    A crafter's name too long for its column ends in "..."; its tooltip's first line is the
    whole name.
  - **The scroll stops on a row's top** (#82's third review): a two-line crafter never shows
    half. Going down, the next top at or past the offset; up, the last at or before it; the
    content is padded so its end is a stop too (`Panel.SnapOffset`, `Panel.PadContent`).
    While the thumb is held (`IsThumbMouseDown`), the nearest top instead (`Panel.NearestTop`):
    the bar sets the cursor's offset again every frame, and by direction a thumb held still
    between two rows flipped between them each frame (#97).
  - **The skill** in its own column (headed Compétence), the character's own in that
    profession, from the pack. **Chuchoter** is the Groupes board's secondary button (dark,
    gold text), not the red one.
  - **A crafter's tooltip:** each of the person's crafter characters with its skill, where
    they play now ("En ligne sur …"), the zone of the character Chuchoter reaches ("Zone :
    Cœur du Magma", from the newest roster read, as the client names it; #154: not to whisper
    someone in a raid), and who Chuchoter reaches.
  - **Partager** (#136, `docs/CRAFTERS-CHAT.md` sections 2 and 3): once per item, at the right
    of the profession line, with the pack and someone (or one of mine) who has the recipe. It
    puts the line (`Crafters.Line`, in the communications' language: "[link] : 2 en ligne :
    Aline Dubois (300), Bastien Roy (295, alt). 12 dans la guilde.") into the chat box: an
    active box gets it at the end of its draft, after a space (never at the caret), when both fit in 255 bytes (else nothing, and a chat
    note), otherwise the main chat frame's box opens with it. Never `InsertLink`, which could
    fill the macro editor or a search box. Nothing is sent.
  - **Shift and Ctrl** on a list row or the drawer's icon (a Button): Shift puts the link where
    the client's Shift-click does (`ChatFrameUtil.InsertLink`), Ctrl shows an item in the
    dressing room (`DressUpLink`). Either is consumed even when nothing happens (no link yet,
    an enchantment's look): no selection, no favourite. Not `HandleModifiedItemClick`, whose
    `EXPANDITEM` can open another profession.
  - **`!pp craft` / `!pp artisan`** (#90, `docs/CRAFTERS-CHAT.md` sections 4 and 5): a
    guildmate, with or without the addon, links an item after it in guild chat, and one Parse
    Partout client whispers back the same line, then " (Parse Partout)". `Ask.lua` (the pure
    core of the `!pp` commands: the claim, the window, the winner), `CraftersAsk.lua` (the
    command: the link's key, the answer), `AskLive.lua` (the client: `CHAT_MSG_GUILD` read only
    while a command listens). Its switch, `craftersAnswer`, under the crafters'. Nothing in
    guild chat; the guarantee of one answer is bounded (5.1).

The order: online first, then on an alt, then unknown, then offline; by name within each (the
owner's review, #82: every one of them knows the recipe, and the skill has its column), the
name the drawer shows: online, the character playing (Codex on #82).

## 5. Joining the data

- **The pack is keyed by Armory id.** `Armory.IdOf(guid)` turns a roster GUID into one, and
  nothing else joins (Armory.lua's rule: never by name, never adding a character). A pack
  character missing from the roster (gone from the guild, or not read yet) isn't shown.
- **The index:** spell → a flat list `{ Armory id, skill, Armory id, skill, ... }`, built once per
  accepted pack. One small table per pair cost 4.8 MB for 30,841 pairs (run #645, about 10 ms);
  flat lists are one table per spell (1,367), measured again in the core. About 30,500 entries
  for 395 characters (the first build, ARMORY.md). Then, for each item: its spells' crafters,
  each character once. Its cost is measured first (probe step 7); it's split across frames only
  if the measure says so.
- **The 30-day rule holds for everything derived** (Codex F7): the index is keyed to the pack
  table it came from, and **every read goes through `Armory.Data()`**: a nil answer (the setting
  off, the pack past 30 days) makes the crafter columns "—" and empties the drawer's lists, at
  once if the tab is open (a check on each redraw, and a timer while it shows that fires on the
  first refused second: `Armory.Data()` still accepts `built + TTL`, so at `built + TTL + 1`).
  `Armory.StateText` gains the "past 30 days" reason it lacks today, so the drawer says why.
- **Presence comes from the latest read, links from the model** (Codex F8): online state and
  whisper targets come from the newest roster rows (`Roster.ByGuid`), a character with no row
  there being unknown; `Roster.Model()`, which may be the last complete snapshot, supplies only
  the alt links.
- **Presence is live:** every roster read that changed something redraws the counts and the
  drawer, and the whisper targets with them. A read that changed nothing (Roster's `same`, #89)
  keeps the counts and the list: an open page redraws only its drawer, and only while the read
  is incomplete, for its notice's age (#92); AltStable's `ProvenanceChanged` (which
  characters are the player's) reads the counts again. While the roster read is incomplete (`Roster.Model()`'s reason), the
  drawer says so.
- **Online state** comes from the roster read (`Roster.lua`, `online`); "on another character"
  comes from `Roster.Model()`'s people (`personOf`, the Annuaire's alt links, which are guesses
  when a note isn't a whole name: `c.linkGuess`, shown as such).
- **The pack is loaded on the tab's first show,** after combat, as the Annuaire does. `Armory.Shown`
  generalises to any surface that wants it: today it refreshes only the Annuaire after combat. A
  wait for the end of combat started by our tab is dropped when our switch goes off (Codex F11):
  the waiter asks whoever is still waiting, and loads only for a surface still on. A call with
  no surface keeps today's behaviour (#75's group toast calls `Armory.Shown()` and
  `Armory.PortraitFile`, which branch `group-listed-notify` adds).
- **Without the pack** (not installed, refused, past 30 days), the catalogue still lists every item
  with its materials. The crafter columns say "—", and the drawer says why
  (`Armory.StateText`).

## 6. The tab and the drawer in the profession window

**What Forever's window is** (`wow-ui-source` forever, `Blizzard_Professions/Camelot`):
- `ProfessionsFrame`, load-on-demand. It opens on its overview tab even without a profession.
- The side tabs are `ProfessionsOverviewTab` (`LargeSideTabButtonTemplate`), then
  `Professions1Tab` to `Professions7Tab`, each hung 2 px under the previous. Unused ones are
  hidden (`RefreshRightTabs`).
- The pages are `CraftingPage` and `BookPage` (`frameLevel="100"`).
- A selection runs `ProfessionsMixin:RightTabSelected(frame)`, a method on Blizzard's frame: no
  global like the group finder's `PanelTemplates_SetTab`.

**The tab, following FinderTab's rules** (never a field of Blizzard's frames, never a hook on their
methods: the taint log):
- our own `LargeSideTabButtonTemplate`, 2 px under the lowest shown side tab **of the chain**:
  Blizzard's or another addon's, as long as its anchors lead to `ProfessionsOverviewTab`, never
  one hung from ours, with a guild-banner icon. So ours moves with the chain when a drawer moves
  it. Measured (run #645): AltStable hangs its Skills tab under the last profession tab (the
  probe's first test tab, placed under Blizzard's tabs only, sat on top of it and AltStable's
  took the clicks); WhatsTraining anchors its "?" tab to the window's bottom right, outside the
  chain, and the probe's tab hung under it stayed behind when the drawer moved the chain;
- **our page covers the content and never hides Blizzard's.** It's a child of the window, above
  its pages' highest frame level (the walk FinderTab uses), and under the window's
  `PortraitContainer`, so the portrait and title stay on top (WhatsTraining's level: the
  container's - 10). It takes the mouse and the wheel;
- **covers over the rank bars** (run #645). The crafting page's `RankBar` and the overview's five
  status bars (`BookPage.ProfessionsContentFrame`'s `PrimaryProfession1`, `2`,
  `SecondaryProfession1` to `3`, each `.StatusBar`) are HIGH strata, so no level of our page
  covers them. WhatsTraining's recipe (MIT, `WhatsTraining\Crafting\Crafting.lua`): one frame of
  ours per bar, on the bar's `Border` with 2 px to spare, HIGH, its level the bar's + 10, clipped
  and painted like our page, mouse on. The probe lists every shown frame above our page's strata
  on each show, so a cover goes over whatever it finds. The covers are opaque, so the page's
  content (its title, controls and lists, everything but its background) is a frame of its own,
  HIGH too, one level above the highest cover: in MEDIUM, the covers painted bands across the list
  and the title (Codex on #82, seen in game 2026-12-05). None of it reaches the portrait: the
  title starts right of it, the controls below it;
- **another addon's page in this window.** WhatsTraining shows its own page from its own tab, as
  we do. Ours closes when WhatsTraining's page shows (`WhatsTrainingCraftingPage`'s `OnShow`, a
  `HookScript` on another addon's frame, when it exists: measured, run #647). The other order
  didn't work: our tab's click left WhatsTraining's page shown, above ours (run #647), since
  it closes only on the native tabs and its own tab. WhatsTraining fixed it on our request
  (fusionpit/WhatsTraining#81): its public API, version 2 (12.1.0-beta2), has
  `WT_API.CloseCraftingPage()` and a `CraftingPageShown` callback (#193). So our page's show
  calls `CloseCraftingPage()`, which hides only its page and touches no native tab, so nothing
  closes ours back; its `CraftingPageShown` closes ours, registered while our switch is on, the
  `OnShow` hook kept alongside. The TOC's `## OptionalDeps: WhatsTraining` loads it first. With an
  older WhatsTraining (no API, or version 1), we never hide or move its frames: ours goes one
  level above its page, without covering the window's portrait. Every call into its API is
  guarded, an error recorded once (`/pp erreurs`, `whatstraining`);
- **our tab's own native signals.** A native tab's click fires `TRADE_SKILL_SHOW` before our
  `OnMouseUp` hook runs (run #647): both dismiss our page, so the order doesn't matter;
- **a native selection hides ours.** No single hook sees them all (Codex F1, F2):
  - the side tabs are Frames (`LargeSideTabButtonTemplate`, `SharedUIPanelTemplates.xml:1008`),
    whose `OnMouseUp` calls the Lua method `tab:OnClick()`: there is no `OnClick` script to hook.
    So `HookScript("OnMouseUp")` on each native tab, with Blizzard's own test (left button, the
    pointer still over the tab);
  - `RefreshRightTabs` calls `RightTabSelected` directly, and `SelectBookPage` can select the
    overview while `BookPage` is already shown: neither shows a page. And `TRADE_SKILL_SHOW`
    (a profession opened by a spell, a link or another addon) refreshes the tabs behind ours.
    So our page also closes on `TRADE_SKILL_SHOW`, `TRADE_SKILL_CLOSE` and the skill-line
    events (`SKILL_LINES_CHANGED`), and on `HookScript("OnShow")` of both pages;
  - **the probe has to show every path dismisses our page** (§8), the already-visible pages and
    the external opens included, a link among them. A path it finds uncaught gets its own hook or
    event before any UI code;
  - while ours shows, the native tabs are unchecked (`SetChecked(false)`, a method call, as
    FinderTab does), and a covered edit box loses its focus;
  - **when ours closes without a native selection** (the kill switch, the window's own close and
    reopen, `/reload`), the native tab of the page underneath gets its checkmark back
    (FinderTab's `Hide(restore)`, Codex F13). A native selection sets its own.

**The drawer, on Skilled's model** (`Skilled/UI/Window.lua`, "docking", from line 607; the
owner's own code, reused):
- **it opens when a row is picked** (the owner, on #82: not with the page), and closes with the
  page; the pick goes with the page, so the next show starts with none;
- **it slides out of the window's right edge** over 0.2 s, easing out (AltStable's dock: a clip
  frame whose left edge is the window's, so nothing shows left of it), and its close button
  slides it back in; the page or the window going shuts it at once;
- **the side tabs ride its outer edge: the window, the drawer, the tabs** (the owner, on #82, "like
  Skilled"). Each of the window's children hung beside its right edge (a point whose own side is
  LEFT, on the window's RIGHT at the same height: AltStable's `Beside`) is hung beside the
  drawer's instead, its points' shape and offsets kept (AltStable's `Carry`, #607): the overview
  tab (the profession tabs hang from it, and AltStable's tab and ours under the last), and an
  addon's tab hung on the window's edge (WhatsTraining's "?"). One laid out elsewhere (a row
  along the window's bottom) stays. Each goes back as found when the drawer is in, unless its
  owner has placed it since;
- its close button shuts it (the page stays); picking a row opens it again. The plan's handle,
  remembered per character, is left out as more than the drawer needs;
- **it shows only while our tab is selected.** The other tabs keep the window as Blizzard drew it.

**Living with the other drawers** (Codex F3). Two of the owner's addons move
`ProfessionsOverviewTab` for a drawer of their own: Skilled's, whenever its drawer is pulled out;
AltStable's Skills drawer, while it is docked (`AltStable/Drawers.lua`, the `profession` host).
Two addons saving and restoring the same anchor would put a stale point back, so:
- **another drawer out** (the overview tab no longer hangs on the window): Parse Partout moves
  nothing, and its drawer hangs on the tab column's outer edge (the window, the other drawer, the
  tabs, ours);
- **AltStable's drawer docking while ours is out** (a post-hook on `AltStable.Drawers.Open`, the
  owner's addon, not Blizzard's): ours shuts at once, the tabs go back on the window, and
  `AltStable.Drawers.Place` lays them out on its sheet. One drawer on the window at a time;
- Skilled's drawer coming out while ours is out isn't handled (the owner, 2026-12-04: Skilled
  "don't care until we pick Skilled back up").

## 7. The module

- **`Crafters.lua`**, a pure core: the index, the catalogue model, the search and sort, the
  crafters for an item. Every client dependency is injected, as in `Groupes.lua` and
  `Versions.lua`, so it's testable alone.
- **`CraftersLive.lua`:** the core on the client: the library (`Live.LIB`), the catalogue placed
  in the tree (`GetItemInfoInstant`, `CraftersData.EQUIP`), the names in bounded batches, the
  pack's index through `Armory.Data`, the people from the roster, the counts (`Crafters.Counter`, kept until the roster or the pack changes), the
  rows for a category, a search, a profession and the filters, the kill switch.
- **`CraftersTab.lua`:** the tab, the page and the drawer in `ProfessionsFrame`, after
  `Blizzard_Professions` loads (`ADDON_LOADED`, or already loaded at login).
- **`CraftersPanel.lua`:** what the page and the drawer draw, on the owner's mockup (2026-12-05)
  in the game's own art: the auction house's navigation buttons for the categories
  (`auctionhouse-nav-button`, `-secondary`, `-tertiary-filterline`, their select and highlight
  atlases, `Blizzard_AuctionHouseCategoriesList.lua`'s recipe), its striped rows
  (`auctionhouse-rowstripe-1`/`-2`) and sort arrow; `InsetFrameTemplate` for the two lists,
  `DefaultPanelTemplate` for the drawer, `SearchBoxTemplate`, `WowStyle1DropdownTemplate` for the
  professions and `WowStyle1FilterDropdownTemplate` for the filters.
- **`CraftersData.lua`:** the auction house tree's shape (§4).
- **The kill switch, `crafters`,** is first in its own panel, "Artisans", on the Options page "Artisans et objets" (#285). Its
  finer setting sits under it: Masquer hors ligne (also in the drawer). **Off is inert** (Codex F11).
  Turning it off:
  - hides the page and the drawer, and puts the tab anchor back if we hold it;
  - hides the tab;
  - unregisters our events, drops a pending wait for the pack, stops name loading and any queued
    redraw;
  - releases the index and the catalogue.

  Hooks already installed (`HookScript` can't be removed) return at once while off. **What stays
  loaded:** the library's static data, which the TOC loads at startup for whichever addon carries
  it. That's data, not activity: nothing runs, nothing is sent or received.
- **No global item tooltip hook in this issue** (Codex F12). A line on every item tooltip anywhere
  ("Artisans : 3 en ligne") would need `TooltipDataProcessor.AddTooltipPostCall`, which can't be
  removed once installed, so a kill switch couldn't fully stop it. It can be its own issue later.
  The catalogue's own hover tooltip (§4) covers the owner's idea inside the tab.
- **Strings:** French first, then English, in `Locale.lua`. The client's names (items, professions,
  categories, classes) stay as the client gives them.
- **The TOC:** `Libs\LibForeverRecipes-1.0\LibForeverRecipes-1.0.xml` before Parse Partout's own
  files; `.pkgmeta` gains the external and its ignores; `.gitignore` ignores only that folder.
  The deploy copies the library at its pin as it does LibGlass (#101; `-SiblingLibs` for
  `..\LibForeverRecipes`).

## 8. The probe (PartoutProbe, `/fp steps partout artisans`), before any UI code

1. **The tab:** a test tab of ours under the lowest side tab, with no profession, one, and two
   primaries plus secondaries.
2. **Selections:** for each way of selecting a native page, which of `OnMouseUp` on each side
   tab, `OnShow` on `BookPage` and `CraftingPage`, the window's `OnShow`, `TRADE_SKILL_SHOW`,
   `TRADE_SKILL_CLOSE` and the skill-line events fire:
   - a click on each tab, the selected one again included;
   - opening from the micro button, from a profession spell, and from a tradeskill link;
   - a recast after a profession is learned or abandoned.

   With our test page shown, each path must dismiss it. That includes the already-visible page and
   the external opens.
3. **The page:** the highest frame level under Blizzard's pages, and whether covering them leaves
   Blizzard's actions working afterwards (craft, search, the overview's buttons). Taint: none in
   the log, before and after.
4. **The drawer:** moving `ProfessionsOverviewTab`'s anchor and putting it back, through
   `RefreshRightTabs` (learn and abandon). With Skilled or AltStable loaded: our drawer on the tab column's
   edge, Skilled's drawer pulled out and slid shut while ours shows.
5. **Names outside the auction house:** the `AUCTION_CATEGORY_*` globals at login without opening
   it, and `GetItemSubClassInfo` for every node.
6. **`GetItemInfoInstant` on an uncached item** (one nobody has seen this session): class,
   subclass and equip location come back at once; `GetItemInventoryTypeByID` too.
   `ITEM_DATA_LOAD_RESULT`: synchronous answers, failures, and how long a cold request takes.
7. **Cost:** building the index from the real pack (time and memory, as runs #855 and #863), and
   loading the library.
8. **Combat:** the window and our tab when combat starts with it open, and after.

Results go in `docs/FOREVER-PROBE.md`, and addon-agnostic ones in the porting guide.

## 9. The owner's answers (2026-12-04) and what stays open

1. **"Niveau" is the item's required level.** It comes from the library's `level` (the client's
   ItemSparse, §3), so it needs no item cache and sorts from the start. Enchantment rows leave it
   blank.
2. **The library is LibForeverRecipes-1.0** (repo `Spotnick2/LibForeverRecipes`).
3. **Offline crafters have no action**, as in the mockup.
4. **Skilled: not now.** "I wouldn't care about it until we pick up Skilled's development." The
   simple rule of §6 stands (Skilled or AltStable loaded: we never move the anchor), and nothing
   changes in Skilled.
5. **The default sort is by name** (the owner, 2026-12-05: "sort by name is fine").
6. **Still open:** a crafters line on every item tooltip (§7), its own issue later or never.

## 10. The PRs

1. **The library** (its own repo): the runtime file from the newest TSV, the generator, the tests,
   r1. Its README says what it holds and how to embed it.
2. **Parse Partout, the probe** (`Tools/PartoutProbe`): §8, with its results in
   `docs/FOREVER-PROBE.md`.
3. **Parse Partout, the core:** `Crafters.lua` and `CraftersData.lua`, the library embedded (pinned
   by `commit:` while testing, `tag: r1` before any release: EMBEDDED-LIBRARIES §3), and tests.
4. **Parse Partout, the UI:** the tab, the page, the drawer, the Options page, the Locale strings,
   the tests (methods against the dump), and the in-game checklist.
5. **AltStable and Skilled:** move to the library, in their own issues, each comparing its old
   table with the library's. A shared drawer rule in Skilled only if the owner wants it (§9).

Each Parse Partout PR has `Part of #8`, and the last one `Closes #8`.

## 11. In game: the checklist (the UI PR)

Deployed with `Tools\deploy.ps1`, the Armory pack installed (`-Pack`), `/reload`:

1. **The tab:** under the lowest side tab, with no profession, one, and two primaries plus
   secondaries; with AltStable, under its Skills tab; WhatsTraining's "?" never in the way.
2. **The page:** over Blizzard's, the portrait and title above it, the rank bars covered (the
   crafting page's and the overview's five), no band over our list or title, and the rows where
   the overview's bars are take the pointer. Blizzard's actions work after it closes (craft,
   search, the overview's buttons). No taint in the log.
3. **Every native path closes it:** each side tab, the selected one again; a profession spell, a
   tradeskill link, the micro button; Esc and the window's close. The native tab underneath is
   checked again when the switch turns it off.
4. **WhatsTraining:** with 12.1.0-beta2 or later (#193), switching between its page and ours,
   both ways, leaves only one shown. With an older one: its page shown, ours above it and under
   the portrait; its tab's click closes ours; its list (level +1000) may still draw over ours.
5. **The drawer:** shut until a row is picked, then sliding out of the window's right edge, the
   side tabs (AltStable's, ours, WhatsTraining's "?") riding its outer edge; its close slides it
   back in and the tabs return. With AltStable's Skills drawer out, ours hangs outside the tab
   column; AltStable's opening while ours is out takes ours away and lays the tabs on its sheet.
   The portrait whole above our page, the corner under it Blizzard's.
6. **The look against the mockup:** the categories' buttons, the stripes, the sort arrow, the
   counts, the drawer's sections and dots, at the owner's UI scale (0.64).
7. **The data:** the counts against the Annuaire (a crafter on an alt, a guessed link, one
   offline), Chuchoter on the character playing and that one named with its own skill, Possédé / Requis against the
   bags and again after moving a reagent out (the reagents filter too), the search with
   accents, the profession and the three filters, a favourite kept after `/reload`.
8. **The switch:** off in Options > Artisans et objets, the tab, the page and the drawer go at once; on, the
   tab is back. The Armory switch off: the page says why, the counts read "—". The language
   changed with the page open: the tab's tooltip, the page and the drawer follow.
9. **Combat:** the window open when combat starts, our page shown; the pack loaded after combat
   when the page first showed in combat.
10. **The polish (#82, the owner's review):** a long name (Flask of Chromatic Resistance) on two
   lines and the details under it; the drawer as dark as the list; the professions' icons in
   the menu and on its button (an icon missing means `GetTradeSkillTexture` gave none for that
   line); "Filtres (2)" and the reset button on its corner; no category cut in half at the top
   or bottom after scrolling with the wheel; the tooltips on the column headers, the date, a
   reagent, a crafter; an item most of the guild can make (a First Aid
   bandage) scrolls smoothly with Masquer hors ligne off.
11. **What a recipe needs (#112)**, at the owner's UI scale (0.64), in French, then with the
   addon in English on the French client:
   - Goblin Land Mine (recipe 3968): "Requiert : Enclume, Marteau de forgeron, Clé plate";
   - Gold Bar: Smelt Gold under its title with Forge, the transmute with Pierre philosophale;
   - an enchantment (Enchant Boots - Greater Agility, 20023): its description, then its rod;
     one whose description wasn't loaded appears in the drawer a moment after it opens;
   - a long description wraps and the rows under it move down; the scroll still stops on rows;
   - the option off in Options > Artisans et objets: neither line; on: both back.
12. **Partager and the clicks (#136):**
   - Partager with no chat box open: the box opens on the main chat frame with the line, the
     link clickable; with a box open and a short draft: the line after it; with a long draft:
     nothing inserted, the chat note;
   - the line sent in guild chat reads right for a guildmate (the link, the names, "alt ?");
   - Shift-click on a row and on the drawer's icon: the link in the chat box, no row selected;
     with the profession window's recipe search focused, the client fills the search (its own
     Shift-click);
   - Ctrl-click on a piece of armour: the dressing room; on an enchantment: nothing;
   - Partager hidden without the pack.
13. **`!pp craft` (#90)**, with two guildmates running Parse Partout and a third without it:
   - the third types `!pp artisan` and a potion's link in guild chat: one whisper, from one of
     the two, the line and " (Parse Partout)"; nothing in guild chat;
   - the same question again within a minute: nothing; after it: one answer;
   - one of the two asks: the line in their own chat, no whisper;
   - an answerer in a dungeon: the other answers;
   - the option off on both: nothing; on again: nothing for a minute, then answers.
