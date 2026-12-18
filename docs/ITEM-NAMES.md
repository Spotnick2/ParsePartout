# Item names in the other language (#151)

The plan for #151. An item's tooltip gets one more line, the item's name in the other language:
« En anglais : Robe of Winter Night » on a French client, "In French: Robe de la nuit hivernale"
on any other. Off by default: a player turns it on. The names are also an API that Parse Partout
can search later, for example the crafters' list.

**Status:** built as planned (the branch `item-names`); section 7, the in-game measures, is still
open.

## 1. Decisions (the owner, 2026-12-15)

- **Only the name needs data.** The game builds every item tooltip from the item id, in the
  client's language. A link shows whatever name it carries, but its tooltip is the client's. So
  the plan ships names only, never stat lines or descriptions, which would need the other client's
  own strings (#151, comment of 2026-12-15).
- **The names can't be had in game.** The client installs only its own language's text, and no API
  in the 71427 dump takes a locale for game text (`C_Intl.CreateLocaleContext` only formats).
- **A load-on-demand plugin in Parse Partout's zip**, like `ParsePartout_CoreLead` (#107), not a
  shared library: loaded only when the option is on, so nobody pays for it otherwise.
- **Off by default** (opt-in), under its own kill switch.

## 2. The data

- **Source:** the client's `ItemSparse` in enUS and frFR (`Display_lang`), from
  `References/Forever/db` through the shared `wago.py`, at a pinned build (1.60.1.71542 today, #221).
- **Measured at 71427:** 19,466 rows in each language, every one named in both. 1,395 have the
  same name in both (`Scholomance`-style proper names); 18,071 differ. Names take 417 KB in
  English and 513 KB in French as UTF-8.
- **Kept:** every name, the ones the same in both languages included (1,395 at 71427): the
  addon skips the line when the other name is the one the client shows
  (`C_Item.GetItemNameByID`), and a German client calls `Malachite` (774) `Malachit`, so it still
  needs the French line (Codex on #153, P3).
- **Not filtered further:** unused or test items (`Monster -`, `Deprecated`) are never hovered,
  and a filter would have to guess. Reconsider only if the size matters (section 7).
- **Hotfixes (Codex on #153, P2):** the server sends items the build's table lacks: at 71427 the
  client's cache adds about **5,800** (Conjurer's Bracers, 9846, and the Eye of Orgrimmar, 12545,
  among them), and renames none. Both languages come from the build's table with the hotfixes
  of a client run in that language (wow-dev-tools#157, and #163 for the locale):
  `wago.py where ItemSparse --hotfix [--locale frFR]`. At 71427, hotfix 115108: **25,273**
  English names and **25,278** French ones (#162: the owner ran the client in French once on
  2026-12-16, and one login filled its cache; a copy is kept in
  `References/Forever/db/frFR/cache/`). Every English id has its French name. At 71542, hotfix
  115169 (#221, the owner's French login of 2026-12-17, its cache copied there too): **25,287**
  in each language, 14 English names and 9 French ones more (Felbrand, 278985, « Gangrebrant »,
  among them); the other 5 new English ids were the French-only ones below.
- **A cache also holds the rows its client asked for**, items it has seen, so two clients'
  caches differ a little: at 71427, 5 items only the French one had (Feast of Winter Veil's
  « Déguisement pour le Voile d'hiver », 17712, among them) were kept in `fr.lua` with no
  English line; at 71542 both caches have them. `Tools/item_names.py` checks the build's own French rows against the English
  names, never these.
- **Size at 71427, hotfix 115108:** `en.lua` 832 KB, `fr.lua` 955 KB; loaded in stock Lua 5.1,
  about 2.0 MB and 2.1 MB after a collect (section 7 measures it in the client, before #162).

## 3. The plugin

- **Folder:** `Plugins/ItemNames/`, packaged as **`ParsePartout_ItemNames`** by `.pkgmeta`'s
  `move-folders`, beside `ParsePartout_CoreLead`. Its TOC: `## LoadOnDemand: 1`,
  `## Dependencies: ParsePartout`, a French `Notes-frFR`.
- **Pure data, no code that calls Parse Partout.** Two files, generated, never edited by hand:
  - `en.lua`: the English names, for a `frFR` client. It starts with
    `if GetLocale() ~= "frFR" then return end`.
  - `fr.lua`: the French names, for any other client. It starts with
    `if GetLocale() == "frFR" then return end`.
  - Each sets `ParsePartout.ItemNamesData = { FORMAT = 1, BUILD = "...", LANG = "en" | "fr",
    NAMES = { [14136] = "Robe of Winter Night", ... } }`.
  - So one client builds one table, about 650 KB (English) or 740 KB (French) of source. The
    other file is still compiled and dropped at its first line. That cost is measured in
    section 7. Codex compiled a 947 KB synthetic chunk of 18,071 keyed entries in stock Lua 5.1:
    well within the constant limits, and the guard returns cleanly (F1). Two separate addons would
    avoid compiling the unused file, and earn their packaging cost only if the measure shows a
    problem.
- **No contract file** (`PLUGIN_API`): the plugin runs no code and calls nothing. Parse Partout
  checks `FORMAT` before reading the table, and refuses another format (`/pp erreurs`).

## 4. Parse Partout's side: `ItemNames.lua`

Loaded in the main TOC, after `Compat.lua` and `Locale.lua`.

- **The switch:** `ParsePartoutDB.itemNames`, **off by default** (the only switch off by default
  so far; `PP.Settings`). Its own Options page, « Noms d'objets » / "Item names", with the switch
  first, as every module's page.
- **Loading:** at `PLAYER_LOGIN` (after the saved settings are read) when the switch is on, and
  when the player turns it on. No combat deferral: `LoadAddOn` has no combat restriction in the
  API documentation and the plugin only assigns a table (Codex, F3). The probe checks a first load
  in combat (section 7), and a deferral comes back only if the client refuses or the hitch shows.
  A refused load (missing, disabled), or a load that didn't publish usable data, is recorded once
  in `/pp erreurs` with a localized reason and not tried again this session. Usable data means
  `ParsePartout.ItemNamesData` is a table with `FORMAT == 1`, `LANG` the language this client
  needs (`"en"` on `frFR`, else `"fr"`) and a `NAMES` table (Codex, F5). A loaded plugin stays
  loaded: turning the switch off makes it inert, not unloaded (the client can't unload an addon).
- **The API:** `PP.ItemNames.Other(itemID)` returns the other language's name and its language
  (`"en"` or `"fr"`), or nil when the plugin isn't loaded, the switch is off, the id is secret
  (`API.IsSecret` first, before any other use), the id isn't a number, or no name is shipped for
  it. Later features (a search) call it, so nothing reads the table directly, and they all get
  the secret check.
- **The tooltip:** once, after the first load that published usable data,
  `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, fn)` (the porting guide:
  it works and fires on Forever). Blizzard calls an addon's post-calls through
  `securecallfunction`, after the tooltip's lines and before its own `Show()`
  (`TooltipDataHandler.lua`), so `AddLine` needs no `Show()`. `fn(tooltip, data)`:
  - returns at once when the switch is off (a post-call can't be removed; off is inert);
  - returns when the tooltip is forbidden (`tooltip:IsForbidden()`);
  - `Other(data.id)` (`data.id` is the item id for Item data: `TooltipUtil.GetDisplayedItem`),
    then `tooltip:AddLine(label, 0.7, 0.7, 0.7)`;
  - the label is `OTHER_LANG_EN` « En anglais : %s » / "In English: %s", or `OTHER_LANG_FR`
    « En français : %s » / "In French: %s", in the addon's language (`PP.L`). These are #149's
    `GROUPS_OTHER_EN` / `GROUPS_OTHER_FR`, renamed so the group board and this line share them;
  - its body in `pcall`, with `API.Fail` under one stable key (which records the first error
    only): an error never breaks the tooltip. `pcall` catches errors, not taint.
- **Which tooltips:** every tooltip that dispatches **Item** data through Blizzard's tooltip data
  handler. That covers GameTooltip, ItemRefTooltip (a clicked link: `GetHyperlink`), the gear
  comparison tooltips (`GetItemByGUID` / `GetHyperlink`), and other addons' tooltips that use
  `SetItemByID` or `SetHyperlink`. A tooltip an addon builds by hand from text gets nothing.
- **`/pp erreurs`** says where it stands: off, not loaded yet, loaded (how many names, their
  language and build), or why it was refused.

## 5. Generator and packaging

- **`Tools/item_names.py`** writes `Plugins/ItemNames/en.lua` and `fr.lua` from the two
  `ItemSparse` CSVs at `--build` (default: the pinned build in the script), sorted by id. It stops
  on a duplicate id, an empty name, a French id with no English row, or an enUS table whose
  hotfixes weren't read at that build (`where --hotfix` answering `unchecked`: the server-only
  items would quietly go; Codex on #153; `--en` names a table on purpose), so a bad input
  can't silently shrink the output (Codex, F5). Names are written as Lua 5.1 strings: `\`, `"`,
  newlines and other control bytes escaped, a control byte as a three-digit decimal escape
  (`\010`), so a following digit can't join it. `--check` exits 1 when a file would change, like
  `crafters_needs.py`. The generated files are committed, so CI lints and packages them without
  the CSVs. A Python test (`Tools/tests/`) covers the escapes, same-name dropping, the guard
  lines and the input checks on invented rows.
- **The plugin's TOC:** `## Interface: 16001`, `## Version: @project-version@`,
  `## Dependencies: ParsePartout`, `## LoadOnDemand: 1`, `Notes` and `Notes-frFR`, then `en.lua`
  and `fr.lua`.
- **`.pkgmeta`:** `move-folders` gains `ParsePartout/Plugins/ItemNames: ParsePartout_ItemNames`.
- **`Tools/deploy.ps1`** copies both plugin folders (a two-entry list of `{ source, folder }`).
- **CI's package check** lists both plugins' files and checks both TOCs' versions (today it
  names CoreLead).
- **`tests/test_toc.lua`** checks both plugins' TOCs: each field above, and `en.lua` and `fr.lua`
  named in the ItemNames TOC (the deploy and the zip's inventory read the files from the TOC, so
  only this test catches a TOC that drops one). Both `move-folders` lines in the same block, in
  any order (Codex, F4).

## 6. Tests (Lua, the stub client)

- `Other`: nil before the load, with the switch off, for a secret id, for a non-number, for a
  missing id; the name and `"en"` on a `frFR` stub, `"fr"` on an `enUS` stub.
- The data files: on a `frFR` stub `en.lua` builds the table and `fr.lua` returns at once; the
  reverse on `enUS`. A missing table, a wrong `FORMAT`, the wrong `LANG` or no `NAMES` is refused,
  recorded once and leaves the feature inert (no post-call registered).
- The tooltip post-call: with a stub `TooltipDataProcessor`, the line is added with the right
  label in both addon languages, nothing is added with the switch off, on a forbidden tooltip,
  for a secret id, or for an id with no name. A raising body is caught and recorded once.
- Loading: at login with the switch on, never with it off, refused once and recorded, the switch
  turned on later loads it. One off → on → off → on cycle registers the post-call once, and each
  tooltip built afterwards follows the switch.
- Every new test is mutation-tested.

## 7. To measure in game (a ForeverProbe step, `docs/FOREVER-PROBE.md`)

- The post-call fires for GameTooltip, ItemRefTooltip and a comparison tooltip, `data.id` is
  plain there, the line shows once in each, and a long name fits.
- The cost, in a fresh session: the time the first `LoadAddOn` takes, and
  `UpdateAddOnMemoryUsage` / `GetAddOnMemoryUsage("ParsePartout_ItemNames")` right after it and
  again after a `collectgarbage()`, on the owner's enUS client (the French names, the bigger
  file; the English file is compiled and dropped too).
- A first load with the switch turned on in combat: loaded, no error, no blocked action.
- If the cost is too high: drop names of items no player sees (a quality, flag or level filter),
  or split by id range. Decided on the measures, not before.

## 8. Not in this issue

- Searching by the other language's name (the crafters' list, the group board). This plan's
  `Other` and the loaded table are what it will use.
- Sending a link renamed into the other language: not measured, so links sent to chat keep the
  client's name (#136).
- Spells and enchantments: the same idea with `SpellName`, later if wanted.
