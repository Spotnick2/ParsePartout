# The guild on the world map (#173)

The plan for #173: on the world map, how many guildmates are online in each zone, and who.

**Status:** plan reviewed with Codex to consensus (gpt-6.3-astra, 2 rounds, 2026-12-16). Built
as planned (#175). In game on 2026-12-16 (enUS, with Questie): « it works well » (the owner); the rest
of section 7 is open. The corner badge became a switch in #176.

## 1. Decisions

- **The owner, 2026-12-16:** build it; it can be turned off from the map's own options menu.
- **Zones, never positions.** The roster gives a zone name, nothing finer. Nothing is sent between
  players, and nothing is asked of the server but the roster.
- **No library and no pin of Blizzard's.** A few frames of ours on the map's canvas. No
  HereBeDragons (not shipped today, and these bubbles need no coordinates in a zone), no data
  provider, no `AcquirePin`, no field of `WorldMapFrame` written, no hook on its methods.
- **Off with the gamepad UI**: that map has its own cursor and focus, and other addons had taint there.

## 2. What the player sees

- **Bubbles.** On the map shown, one round gold badge with a count for each **direct child map**
  that has guildmates: on a continent, its zones; on Azeroth, the two continents and Zephras
  Isle (its parent is Azeroth). A zone is counted on the child of the shown map it descends from.
  - It sits at the centre of the child's rectangle on the shown map (`C_Map.GetMapRectOnMap`).
  - No usable rectangle (the function may return nothing): no bubble for that child, its people
    stay in the corner's count, and the others are drawn. Zephras Isle is the one to measure: its
    parent is Azeroth, but Azeroth's table has no region for its world (2991).
  - Its size on screen is constant, whatever the zoom: 2.3 % of the map area's width, from 16 to
    24 units. The closest centres are 2.27 % of that width apart (Mulgore and Thunder Bluff, then
    Dun Morogh and Ironforge, Tirisfal Glades and Undercity): side by side at any window size,
    touching at the smallest (about 697 units wide, minimized). No collision system.
- **The corner badge**, bottom right of the map, just above the quest log's toggle. It is what a zone
  map shows (no bubble there: one at the zone's centre would read as a position), and it holds
  whoever is nowhere on the map:
  - on a zone's map: « 3 ici », with the names in its tooltip;
  - on any other map (Azeroth, the continents, a battleground, a floor): « 38 en ligne », with
    the places and their counts in its tooltip, the most crowded first, **dungeons and raids
    included** by the roster's own zone text. Places without a map are listed apart, under
    « Ailleurs », so a zone that failed to match shows. Someone online with no readable zone counts
    under « Lieu inconnu ».
  - nobody: « 0 ici », « 0 en ligne ». The badge is also a switch (#176), so it never goes while
    the module is on;
  - **a left click hides the counts, another shows them** (the owner, 2026-12-16; rather than a button
    in the top-left stack, which the pin button and other addons' buttons share through
    Krowi_WorldMapButtons, a library hooking the map). Hidden, the badge stays, greyed out, as
    « Membres de la guilde ». Its tooltip says what the click does.
  - "A zone's map" is one of section 4's table, never the map's type (a taxi copy is a zone too).
- **Tooltips.** A zone: its name, then each guildmate (level, name in the class colour, team), by
  level then name, 15 at most, then « et N autres ». A continent: its zones and their counts. The
  name is the character's own (`Annuaire.Name`); the team is its person's in the directory's model
  (`personOf[guid]`, `team or leads`), and nothing when there is none.
- **Who counts:** every online character but the player's own. No one is added from the Armory pack.
- **A bubble takes no mouse at all:** clicks, the zone's highlight and name, the coordinates and
  the waypoint cursor work through it as if it weren't there. Its tooltip comes from the watcher
  (section 5), and Blizzard's pins and tooltips keep priority.

## 3. The switches

- `guildMap`, on by default: the module's kill switch, first in its own panel, « Carte du monde », on the
  Options page « Guilde » (#285).
  Off is inert: nothing drawn or counted, and no entry in the map's menu.
- `guildMapShown`, on by default, under it: what the map's menu ticks, « Membres de la guilde ».
  Unticked, nothing is counted or asked for; the entry, and the corner badge in grey, stay there to
  bring it back. A click on the badge is the same setting, as is the Options page's tick.
- The menu entry comes from `Menu.ModifyMenu("MENU_WORLD_MAP_TRACKING", fn)`, installed once a
  session, the first time the module is on in Parse Partout, and kept (it could be unregistered,
  but a guard is simpler): a divider, then one `CreateCheckbox`. `fn` adds nothing while the
  module is off, outside Parse Partout, or with the gamepad UI (`InputUtil.IsGamepadUIEnabled()`).
  Blizzard's "reset" leaves our tick alone.
- **Both setters call the same `Refresh`,** which decides from the current state, also with the map
  open:
  - **inactive** (`guildMap` off, not Parse Partout): the watcher, every bubble, the corner badge
    and our tooltip are hidden. With the gamepad UI too, but the watcher stays, to see the mouse
    come back;
  - **unticked** (`guildMapShown` off): only the greyed corner badge;
  - **active:** the watcher is shown, and everything is drawn at once when the map is visible
    (never counting on an `OnShow` to come).

## 4. Zone names to maps

- `GetGuildRosterInfo`'s zone is text in the client's language.
- **A map's name isn't always the zone's name.** Compared in the client's tables at 1.60.1.71427,
  `UiMap` against the `AreaTable` row its `UiMapAssignment` names: the same for all 54 in
  English, different for 11 in French (« Sombrivage » and « Sombrivage (Darkshore) »).
- So the match goes by **area id, named by the client**: `GuildMapData.lua`, generated by
  `Tools/guild_map_data.py` from `UiMap` and `UiMapAssignment`, has one line per zone map under
  Azeroth: `[uiMapID] = areaID` (50 of them). At the first show, the live file builds zone
  text → map, once a session, with `C_Map.GetAreaInfo(areaID)`, and the map's own name
  (`C_Map.GetMapInfo(id).name`) as a second key when it is free.
- A zone text in neither is a place without a map: the corner badge's list only.
- Parents come from `C_Map.GetMapInfo(id).parentMapID`, at run time.

## 5. The code

- **`GuildMap.lua`**, pure, every client call injected:
  - `Places(rows, self, mapOf)`: the online rows by place, `{ text, map or nil, people }`;
  - `Bubbles(places, shown, parentOf)`: per direct child of `shown`, its count and places;
  - `Corner(places, shown, isZone)`: the corner's count and list;
  - the orders and the 15-line cut.
- **`GuildMapLive.lua`**: the frames, the menu entry, the tooltips, the switches.
  - **The watcher:** one frame of ours, a child of `WorldMapFrame`, so its `OnUpdate` runs only
    while the map shows. Each frame it compares `GetMapID()`, `GetCanvasScale()` and the sizes of the
    canvas and its container with the last ones, and the input style (`gamepad()`, as Blizzard's map
    reads it: no event to wait for). A new map, size or style redraws. A new scale **sets
    scale and position again** for the bubbles shown, from their saved centres (below). No
    Blizzard method is hooked; panning moves the canvas, and the bubbles with it.
  - **The tooltip:** while `WorldMapFrame:IsCanvasMouseFocus()`, the bubble under the cursor
    (`IsMouseOver()`) shows its tooltip, updated only when the bubble or its content changes. It
    hides when neither holds, and only while `GameTooltip` is owned by our bubble.
  - **Its `OnShow`**, and a change of input style, ask for the roster (`Roster.Request`, which keeps
    its own gap; never with the gamepad UI, nor unticked) and redraw
    from `Roster.CompleteRows()`; its `OnHide` hides our tooltip.
  - **`Roster.OnChange`** redraws while the map shows, except on `"same"` (nothing changed, #89).
    Hidden, it does nothing: opening the map always counts again. On `"guild"`, the display is
    cleared first.
  - **Bubbles:** an array of reused frames on `WorldMapFrame:GetCanvas()`, mouse off. With
    `s = 1 / GetCanvasScale()`: `SetScale(s)`, then `CENTER` on the canvas's `TOPLEFT` at
    `(width * x / s, -height * y / s)`, as Blizzard's `ApplyPinPosition` does. Level:
    `GetFrameLevelStart("PIN_FRAME_LEVEL_MAP_HIGHLIGHT") + 1`, read and never redefined, so under
    Blizzard's icons.
  - **The corner badge:** a child of `WorldMapFrame` anchored to `GetCanvasContainer()`'s bottom
    right, at (-4, 37), the same place in all three layouts. Beside the toggle, it covered RestedXP
    Guides' orphaned quests button (`RXPQuestLogCleanupButton`; seen in game, 2026-12-17). A
    button of ours, for the left click: nothing of the map's is hovered there.
- **In combat** nothing is special: our frames aren't protected, and the map can be opened then.
- **An unreadable roster.** No bubble and no count while the newest read is incomplete
  (`Roster.CompleteRows()` is nil), or while another member's presence can't be told (a row neither
  `online` nor `offline`, which a secret flag would give: possible in an instance in combat, not
  measured). No count is better than a wrong one. The corner badge stays, as it is the switch
  (Codex on #177): « Membres de la guilde » in gold, « En attente de la liste de la guilde » in its
  tooltip. The next roster read brings the counts back: no extra poll, no last-known position.
- **Language:** every text is in `Locale.lua`, French first, read again on `Settings.SetLanguage`. The
  zone names stay the client's.
- Everything runs in `pcall` at its entry points, a failure recorded once (`API.Fail`).
- `.toc` order: data, core and live after `Roster.lua` and `Annuaire.lua`, before `Options.lua`.

## 6. Tests

`tests/test_guild_map.lua`:
- the core: zones, continents, Zephras Isle under Azeroth, a place without a map, the player left
  out, offline and unknown rows, the orders, the cut at 15;
- French names that differ from the map's, through the area id and through the map's name;
- the live file on stubs: the menu's entry and its toggle, both switches turned off and on with the map
  open, not Parse Partout, a guild change, the gamepad UI (also taken up and put down with the map open), an error
  halfway through a draw, a map change, a roster change (`"same"`
  draws nothing), an unknown presence and its recovery, a missing rectangle;
- a zoom: at two canvas scales, each bubble keeps its centre's point **on the canvas** and its diameter
  **on screen**;
- the corner badge's click: hidden and back, on a zone with nobody too, the menu's tick following,
  no roster asked for while hidden, the roster unreadable, the gamepad and the module's switch removing it;
- the tooltip: shown only with the canvas under the mouse, never taken from another owner;
- `Tools/guild_map_data.py --check`: each area has one map, and the file is up to date.

## 7. To check in game (the owner)

1. The roster's zone text matches for every guildmate: nobody in an open-world zone is listed under
   « Ailleurs ». On a French client too, if someone can: that is where names differ.
2. Azeroth (Zephras Isle's bubble, if any, on the island), both continents and a zone; minimized,
   maximized, with the quest log; zooming. The three closest pairs with real counts.
3. Over a bubble: both clicks, dragging, the zone's highlight and name, the coordinates, placing a
   waypoint, and a Blizzard icon overlapping it.
4. The menu entry ticks and unticks, and Blizzard's own filters still work, reset included.
5. In combat: the session's first opening of the map, then both switches; no "action blocked" in Bugsy.
6. With Questie's icons, and whether its map button meets the corner badge.
7. The corner badge's click (#176): hides and shows, in combat too; greyed out while hidden.

## 8. Not in this plan

- Exact positions, the minimap, the flight map.
- A filter by team or level, and a click on a name to whisper (both can come later).
- Instance entrances as bubbles: they are in the corner's list.
