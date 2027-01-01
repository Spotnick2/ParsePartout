# Parse Partout memory audit and Claude handoff

> **Status, 2027-01-01: the fixes are in.** The audit below is kept as written, so its line numbers and its
> "before" figures are those of `6e581ba`. What was done with it:
>
> | Item | Done |
> | --- | --- |
> | 1. Category paths | One path per placement, copied only for a better match |
> | 2. Guild chat | `CraftersLive.Unplaced`: a question places nothing |
> | 3. List counts | `Crafters.Counter`, checked against `Crafters.People` on random guilds |
> | 4. Idle club scan (#93) | `Roster.CLUB_GAP`: about once a minute, and at once for someone new or after a scan that failed. A profession learned or dropped usually shows after about a minute, longer with no roster event. Measured: idle garbage 39.6 to 6.1 MB in 2 minutes |
> | 5. Drawer and references | A pick draws the drawer once and keeps the list; the index, the counts and the drawer's rows are let go |
> | Lower: bank, settings, directory, timers, board count | Done: the bank's fit once per snapshot, settings refreshed only on screen, the directory's list kept on an unchanged read, one expiry timer per deadline, one model per board redraw and recount, no buffs read for a closed leader's panel |
> | Lower: Quick Join's read, the open ready check panels, the board's redraw each second | **Not changed**: the audit asks for a measure first |
> | Measurement pass | The `memoire` procedure extended (rev 3). Run in game before (rev 2) and after (rev 3): [FOREVER-PROBE.md](FOREVER-PROBE.md). It found two more costs, fixed: the list's tooltips, and the counts read at each comparison of a sort |
>
> Reviewed by Claude Fable 5.2 (design and code) and by gpt-6.3-astra (code).
>
> The desktop benchmark, same inputs (the December 31 pack), gross allocation:
>
> | Workload | Before | After |
> | --- | ---: | ---: |
> | First UI catalogue and tree | 24.97 MiB | 4.32 MiB |
> | Known filter, each pass after a roster change | 35.80 MiB | 0.62 MiB |
> | Linked craft question, preparation only | 24.96 MiB, 2,000 placements | 2.82 MiB, none |
> | Armory off: kept after collection | ~0 freed | 2.50 MiB freed |

Audited 2027-01-01 at `6e581ba5e33fb09d67c3e69307e46eb232f49c15` (v1.18.0 code, WoW Forever 1.60.1, Interface 16001, Lua 5.1). The latest local client reference was build 71619. Line numbers refer to this revision. No shipping code was changed.

## What could explain 60 MB and 113 MB?

Both readings are plausible during normal play. The strongest explanation to check first is temporary Lua allocation between collections. **We have no matching post-collection reading from either report.** The 53 MB difference cannot be attributed to a particular feature or called a leak from those numbers alone.

- **Windows closed.** Every nonempty home-guild roster read still scans the guild club. A guildmate's craft question can also trigger the first catalogue build in the background, even on a listening client that never answers.
- **Crafters open.** Sorting by crafter counts or filtering for known or online recipes can build details for the entire catalogue again after a roster change. The default name sort is much cheaper. This is the biggest repeatable spike I reproduced offline.
- **After closing a window.** Some memory is expected to stay for reuse. There are also avoidable references to old models, the pack index and UI rows. Test whether the settled footprint rises across identical warmed cycles.

Start with the measurement pass below. If idle dominates, follow [#93](https://github.com/Spotnick2/ParsePartout/issues/93). For a first optimization with no data freshness trade-off, start with category placement. If the high number returns on every filtered refresh, prioritize the counts path.

## Evidence and limits

### Earlier client measurements

[PartoutProbe results](FOREVER-PROBE.md#memoire-parse-partouts-memory-pr-82-2026-12-05-build-71309), build 71309, 2026-12-05, 443 guild members. The first three rows predate the roster optimization. The last row comes from the locally saved #909 probe log. Values use the probe's MB label (KiB divided by 1024).

| Phase | Before collection | After collection |
| --- | ---: | ---: |
| Start | 7.6 MB | 5.5 MB |
| Two minutes idle | 66.1 MB | 5.5 MB |
| After using Crafters | 160.2 MB | 11.4 MB |
| Later run #909, after using Crafters | 81.2 MB | 12.1 MB |

Run #905 after #89 measured 23.5 MB discarded in two idle minutes. `Roster.ReadClient` allocated 23.2 MB across 20 reads, with zero `Directory.Build` calls. Run #909 after #92 showed three redraws for three changed reads out of seven. Preserve those wins. A full collection took 240–390 ms in the earlier client runs. **Never force collection, stop the collector or tune GC in the shipped addon.**

These are historical comparisons. I found no equivalent fresh v1.18.0 run. The two local core SavedVariables files were about 49–53 KiB on disk. File size does not measure live Lua memory or describe the other player's installation.

### Current code measured outside WoW

Run [the desktop benchmark](../Tools/memory_bench.lua) from the repository root with stock Lua 5.1 and the sibling LibForeverRecipes checkout at the [.pkgmeta](../.pkgmeta) pin r11. `LIBFOREVERRECIPES` can point to its directory. The first command needs no player data. The second is optional.

```powershell
lua Tools\memory_bench.lua
lua Tools\memory_bench.lua 'C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\ParsePartout_Armory\Data.lua'
```

The tool uses the real catalogue, list, count and index functions. It supplies synthetic people, one character per person, every fifth one online, no ownership or alt links, immediate names and one representative item category. It creates no WoW widgets. The optional input reads numeric profession records as text and assigns new sequential IDs. It never executes the pack. Keep the same recipe revision and input for comparisons.

| Workload | Synthetic gross | Dec 31 pack gross | Dec 31 pack net after GC |
| --- | ---: | ---: | ---: |
| First UI catalogue and tree, 2,170 rows | 24.97 MiB | 24.97 MiB | +1.49 MiB |
| Repeat catalogue lookup | ~0 | ~0 | ~0 |
| Build recipe index | 2.31 MiB | 2.07 MiB | +2.07 MiB |
| All items, names cached | 0.31 MiB | 0.31 MiB | ~0 |
| Known filter, first count pass | 37.37 MiB | 35.80 MiB | +0.34 MiB |
| Same filter, cached counts | 0.31 MiB | 0.20 MiB | ~0 |
| Same filter after invalidation, each of four passes | 37.37 MiB | 35.80 MiB | ~0 |
| Armory off, index unavailable | ~0 | ~0 | ~0 |
| Crafters off, without UI widgets | <0.01 MiB | <0.01 MiB | −4.11 MiB |
| Linked craft question, fresh catalogue, preparation only | 24.96 MiB | 24.96 MiB | +1.48 MiB |

Each run simulated 532 people. Synthetic data has 46,816 character/recipe pairs and 2,170 known rows. The optional 2026.12.31 input had 46,887 pairs and 1,593 known rows. The roster-change phase sends the same invalidation as a changed read, without simulating roster traffic. The chat phase starts again after releasing the catalogue.

**Gross** measures global desktop Lua heap growth with collection paused for one operation. **Net** measures the change from just before that operation to after collection, including replacement or release of previous caches. Numbers are rounded. Do not sum rows to predict a WoW meter, infer the client's object sizes, or claim that either player performed this workload. The benchmark isolates allocation costs and misses client APIs, event cadence, frame pools, other addons and real player relationships.

## Measurement pass for Claude

1. Read `CLAUDE.md`, `docs/FOREVER-PROBE.md`, the shared porting guide's `GetAddOnMemoryUsage` section, `..\References\Docs\PROBES.md` and `..\ForeverProbe\docs\GUIDE.md`. The 71619 dump declares the memory functions and club reads. Check the actual test build and record it. The test kit's 70790 pin is separate.
2. Start with the existing guided `/fp steps partout memoire` in [Memoire.lua](../Tools/PartoutProbe/Memoire.lua#L118-L149). Its current steps wrap functions from the start, cover two idle minutes, Crafters, one minute open and Annuaire. Capture a comparable baseline before changing behavior. Use the project’s developer deployment workflow only on the designated test install. Do not deploy to another player's install or require a guild message.
3. For the missing comparisons extend that **developer-only** procedure, bump its revision and adjust `tests/test_probe_memoire.lua`. Add a separate unwrapped run before any wrapping. Use a fresh UI session between modes because wrappers survive until reload. Log build, addon revision, locale, guild size, elapsed seconds, enabled and loaded modules, pack revision and acceptance, GuildSpy/AltStable presence, active filter/sort, counts of reads, changed reads and redraws. Use aggregate counters only. Keep names, GUIDs, notes, links, chat and raw SavedVariables out of the report.
4. At each checkpoint call `UpdateAddOnMemoryUsage()`, then read `GetAddOnMemoryUsage(name)` for the core and each loaded sibling separately. In a safe, out-of-combat probe step only, time a full collection, refresh the counters again, then repeat the reads. Keep unloaded entries distinct from zero. Record the meter name, units and grouping used by each reporter. The sibling names are `ParsePartout_Armory`, `ParsePartout_ItemNames`, `ParsePartout_CoreLead` and `ParsePartout_Raid`. The client can charge library allocations to the active LibStub copy's owner. Compare matching configurations.
5. Repeat the following phases with the same build, pack and settings. Separate first use from warm repeats. Use a fresh session for each cold path.

| Phase | What to isolate |
| --- | --- |
| Idle | Two minutes with windows closed, then the same after opening and closing Settings. Count full club scans and calls per scan. |
| Chat only | Use the offline prepare fixture or an isolated developer probe, never live guild spam. Compare a link with a typed name, and confirm whether placement ran before showing the UI. |
| Crafters | First open with default sorting. Then known, online and count sort separately. Hold each for a minute. Record actual invalidations and rows returned. Compare pack accepted and unavailable. |
| Drawer and directory | Switch between the same two popular recipes 10 times, scroll, close, then repeat the same Annuaire and character-sheet cycle. Allow name requests and short timers to settle. Repeat after disabling Armory, then Crafters. |
| Conditional | If reported during social or raid use, compare Quick Join toast off/on with the same queue, or capture a ready check with the same enabled raid panels. Take collection samples only after leaving combat. |

6. In the attribution run, add targeted counters for `API.ClubProfessions`, `CraftersData.Place`, `Crafters.CraftersOf`, `Crafters.People`, `CraftersAsk.Index`, `Bank.Chunks`, `Options.Refresh` and `QuickJoinLive.Read`. Use an allowlist for API functions. Avoid wrapping every secret check or every API call. The current wrapper measures **inclusive** global heap differences, can miss previously captured callbacks and changes collector timing. Never add parent and child costs. Track counts separately from the top 12 and recheck any apparent win unwrapped.
7. Compare at least three runs per candidate. Report median gross per operation, idle allocation per minute and per read, peak observed raw memory, settled post-GC memory and elapsed time. Compare warmed cycles 1, 5 and 10 at identical UI state. A plateau after first use suggests bounded caches. A repeatable post-GC climb under identical conditions calls for tracing retained references before changing algorithms. Record the results in `docs/FOREVER-PROBE.md` with build and commit. Use the saved probe log after `/reload`. A client persistence claim would require a full exit and relaunch.

## Optimization instructions for Claude

Take one numbered item at a time. Use the project’s issue and branch workflow, preserve the French and English UI, and keep the profiling code out of the shipped TOCs. The percentages below are feasibility measurements from isolated, in-memory experiments. The committed application code was used for the baseline. The experimental algorithms are not installed or proven equivalent.

### 1. Stop copying paths for every category node

**Where** — [CraftersData.Place](../CraftersData.lua#L169-L191), [CraftersLive.place and Catalogue](../CraftersLive.lua#L135-L194).

The r11 catalogue has 2,000 item rows and 170 enchantments. For every item with class information, placement visits all 137 nodes and copies the ancestor path for each. With complete item data this builds **274,000 temporary path tables**. An isolated desktop pass over 2,000 identical cloth robes went from 21.73 to 1.08 MiB gross with a traversal stack. Both passes returned 6,000 total path elements. The result concerns placement alone.

1. Keep the current depth-first traversal and filter scores. Use one local path table per call, write `path[depth] = node`, and recurse with `depth + 1`. Copy only entries 1 through `depth` when a score **strictly beats** the current best. Never return the mutable stack or copy stale deeper entries. Keep the first equal-scoring match.
2. Preserve the `node, path` return shape, nil misses, inventory slot mapping, fallback to Miscellaneous, per-node ancestor counts, enchantment handling and per-revision invalidation. Avoid a second permanent category index.
3. Extend `tests/test_crafters_data.lua` with equal-score siblings, deep then shallow winners, a miss, and returned paths that survive subsequent placements. Exercise the existing robe/chest, cloak and generic filters. Verify `tests/test_crafters_ui.lua` still shows the same categories and counts.
4. **Accept** when r11 still produces 2,170 rows, warm lookup stays cheap, and the complete cold UI catalogue benchmark drops at least 70% from 24.97 MiB on the same setup. This is a proposed desktop target. Confirm first-open time and memory separately in the client.

### 2. Keep guild chat out of UI category placement

**Where** — [Ask.lua](../Ask.lua#L168-L188), [CraftersAsk.lua](../CraftersAsk.lua#L71-L123), [CraftersLive.lua](../CraftersLive.lua#L177-L200), [defaults](../ParsePartout.lua#L26-L42).

A valid, new, eligible guild question reaches `prepare` before the availability check and election. The listening defaults are on. A link can reach `row(key)` even if the client ultimately cannot answer. Current cold `prepare("i118")` alone made 2,000 placements. The benchmark stubs out pack loading and sends nothing.

- Factor the existing revision-aware, guarded catalogue retrieval into one unplaced accessor. Use it for **both** chat row lookup and the command's `enabled` check. Leave UI callers on the accessor that ensures placement. Use one underlying catalogue. Do not put a second copy in chat or change the library contract.
- Preserve the existing item/link warmup, combat and pack gates, typed-name ambiguity, unknown-item fallback and answer election. The bilingual typed-name index is already lazy. Keep it lazy for link-only questions.
- **Accept** with counters in `tests/test_crafters_ask.lua` and `tests/test_ask.lua`. Link, typed, ambiguous and unknown questions must do zero placements before first UI use. The UI must place once per revision, including after a chat-first start. Keep the same answers and behavior when the pack is absent, expired or disabled. The benchmark's final row should show zero placements.

### 3. Compute list counts without constructing drawer details

**Where** — [Live.Counts](../CraftersLive.lua#L427-L444), [generation](../CraftersLive.lua#L92-L101), [CraftersOf](../Crafters.lua#L96-L118), [People](../Crafters.lua#L185-L258), [List](../Crafters.lua#L340-L409), [row display](../CraftersPanel.lua#L397-L404).

A cache miss builds sorted character and person records, spell lists, skills, targets and sort keys just to retain two numbers. Known/online filtering and the two count sorts can touch the whole catalogue. A changed roster, pack or ownership generation invalidates counts. Unchanged reads already have a fast path. An isolated pass over the pack-shaped model went from **35.59 to 2.42 MiB gross** in a direct-count prototype. Both returned 45,652 total and 8,913 online summed across rows. Those totals include repeat people across items. This simple fixture has no real households.

1. Add a pure count helper beside `Crafters.People`. Iterate the existing flat (id, skill) lists at odd indices for every spell in the row. Skip IDs absent from `d.rowOf`. Deduplicate within the row across all recipes using the same grouping key as `People` (one proven-own bucket, otherwise person or row). Distinguish unseen from seen-offline. Allow a later character to upgrade the bucket to online exactly once.
2. Use `d.latest` for online state. A non-own person can be online via any character including a non-crafter alt. For the own bucket consider its crafters and current self, without borrowing presence from a guessed link. Unknown or missing latest rows cannot supply an online match. Reuse the current ownership and exclusion rules. Keep the detailed path for names, whispers, Share and drawer skills.
3. Preserve the pack check on every access, nil with no eligible index, zero counts for an eligible empty row and caching of just the two numbers. Key by the current index and generation. Invalidate on library revision or changed recipe membership too if a row key can survive a revision with different spells. Avoid a persistent per-item list of players.
4. In `tests/test_crafters.lua` compare **each row's two fields** against the second return of `People(CraftersOf(row, index), d)`. Include a duplicate recipe, missing character, unrelated people, two crafters on one account, online non-crafter alt, incomplete roster, unknown presence, guessed links, excluded alt and self. Exercise sorting, ownership change, expired pack and unchanged reads in `tests/test_crafters_ui.lua`.
5. **Accept** with exact count and order parity, no calls to full `People` for count-only work, no progressive warm growth and a proposed 80% reduction in the benchmark's known-after-change gross allocation. Recheck default name sort, known, online and count sorts separately in game.

### 4. Reduce the idle club scan without delaying roster updates

**Where** — [Roster.ReadClient and Update](../Roster.lua#L85-L195), [restriction recovery](../Roster.lua#L294-L320), [API.ClubProfessions](../Compat.lua#L342-L374), [Levels.lua](../Levels.lua#L89-L101), [open issue #93](https://github.com/Spotnick2/ParsePartout/issues/93).

The club lookup runs before the unchanged-row check. Each read requests a member table per club member and constructs another set of profession lists. The old ~1.2 MB/read is the entire historical read. It is not a current measurement of the club API alone.

- **Safe first pass.** Count club scans, members and changed profession lists. Validate slots with scalar locals. Compare the second ID against the first accepted one. Reuse previous immutable profession lists only when ordered IDs and names match. Avoid empty per-member lists and dedup tables. Preserve secret-before-use checks, nil for a secret snapshot, omission of individual secret fields, and a real profession removal. Never mutate a row or a previous complete snapshot. This saves addon allocations but still pays for the client calls.
- **Owner decision for #93.** If the measured idle cost is mostly the client calls, propose a 60-second interval for profession/race metadata only. Document the display delay for newly learned or dropped professions. A timestamp checked only on roster events cannot promise a one-minute bound, especially with GuildSpy loaded. For a strict bound, use a single coalesced due refresh while eligible and cancel or invalidate it on guild change. Keep all ordinary roster reads, rank checks, presence, notes, fresh timestamps, and `same` notifications on their current schedule.
- Detect joins and leaves by GUID membership, including a same-size replacement. Since the existing club call precedes the row loop, either collect eligible GUIDs before enrichment or perform a single forced reconciliation before publishing changed membership. Do not interpret missing rows in an incomplete read as confirmed departures. Force the first useful read, guild reset, membership change, and pending retries on restriction lift or combat end. Do not advance a successful-scan deadline on secret or failed reads. Distinguish a failed API call from a readable empty result before introducing negative caching. The club events in the API dump alone are insufficient evidence for sole invalidation. [A prior logout/switch sample](FOREVER-PROBE.md#alts-5-the-comptes-procedure-2026-12-17-71427) saw no member-update events.
- **Accept** with call counters and simulated time in `tests/test_roster.lua`. Cover reordered rows, same-size replacement, incomplete-to-complete recovery, both profession slots, changed race, guild change, secret list/member/GUID, repeated secret retries, no-event recovery with GuildSpy and no change in model identity on `same`. Check `tests/test_levels.lua`, `tests/test_groupes_live.lua` and bank authorization cases. For the interval option document actual scans per minute and worst observed staleness before merging.

### 5. Remove duplicate drawer builds, then release stale references

**Redraw work.** [Panel.Select](../CraftersPanel.lua#L334-L338) redraws the whole list and already-open drawer. [OpenDrawer](../CraftersTab.lua#L287-L298) then notifies the panel to draw again. Each [DrawDrawer](../CraftersPanel.lua#L1306-L1356) builds merged people for one Share visibility check, then rebuilds details by spell. A one-spell switch can build four people lists before counting visible rows.

- Update selection highlights in place, following `Annuaire.MarkSelection`. Keep the docking notification and one draw. Compute `Live.Detail` once. The Share button needs an accepted pack and any recipe with a positive total. Do not add recipe totals together. Keep fresh merged results for an actual share.
- In `tests/test_crafters_ui.lua` count one detail build per ordinary switch. Cover first open, changing while open, closing mid-slide, same-pick scroll retention, new-pick reset, multi-recipe Share, tooltip and language refresh. Profile [WholeRows](../CraftersPanel.lua#L1387-L1404) during a held thumb before optimizing it. A reverse pass with the next row's visibility can avoid a fresh boolean array. Preserve heading clipping and snapping.

**Retained references.** [NewCache.index(nil)](../Crafters.lua#L423-L446) returns nil but leaves the old index and pack reference in its closure. [Live.Changed](../CraftersLive.lua#L92-L101) can also leave `countsFor` and a [model captured by `people`](../CraftersLive.lua#L378-L438) until another query. The desktop run showed no net release when Armory was switched off and the index queried. Disabling Crafters then released 4.11 MiB across **all** its model caches. This is bounded retention, and the benchmark does not include widgets.

- Clear index, pair count and pack reference on refusal. Clear all owners of that index, including `countsFor`, on pack-off or observed expiry. Drop stale people and counts on invalidation even when hidden. Preserve valid catalogue reuse. Do not load a pack to invalidate it, clear global pack data, or discard the ordinary warm cache on every window close.
- [Pooled drawer rows](../CraftersPanel.lua#L849-L869) retain `f.el` and possibly `f.whisper.target`. Clear bindings when released, release active rows on actual drawer hide and reset stale drawer arrays. Keep reusable frames. On Crafters disable, also empty the [list and node providers](../CraftersPanel.lua#L1519-L1554) using the existing `setItems(box, {}, true)` helper, clear custom row references and reset the query. The Forever `ScrollBoxListViewMixin:SetDataProvider` rejects nil. Preserve ordinary hide/reopen scroll behavior.
- Use `tests/test_crafters.lua` and `tests/test_crafters_ui.lua` to prove immediate refusal, valid re-enable, no stale click or whisper, empty providers after disable and no monotonic growth. A desktop weak-reference check can prove old index/row objects become collectible after **all** fixture references are dropped. Keep GC assertions out of shipping code. The separate Armory addon remains loaded for the UI session.

### Lower priorities if the matching phase is expensive

| Area | What to change and verify |
| --- | --- |
| Bank announcements | [BankLive.holdings](../BankLive.lua#L126-L165) rebuilds [Bank.Chunks](../Bank.lua#L362-L409) just to check fit. A changed roster and [delayed resolution](../BankRecord.lua#L130-L148) can both reach it. Isolated 98 and 784 distinct-key examples allocated about 65 and 493 KiB per first call. Cache only the boolean, including false, by the already memoized identity. Preserve all access, assignment, stamp, money and per-line rechecks. Use `test_bank.lua` and `test_bank_live.lua` including demotion during send. |
| Settings and directory | [Options.refreshShown](../Options.lua#L342-L349) uses `IsShown` while [Relayout](../Options.lua#L797-L826) documents hidden parents. Guard background refreshes, including `BankRecord.resolveSoon`, by actual visibility. Refresh on show and preserve unsaved drafts. [Annuaire](../Annuaire.lua#L1211-L1319) can re-flatten on `same` while visible. Isolate age, expiry, view fallback and button updates before skipping work. Count redraws with Settings open and closed. |
| Expiry timers | [ArmoryDrawer](../ArmoryDrawer.lua#L865-L874) and [CraftersLive](../CraftersLive.lua#L607-L644) enqueue long delays per selection or show. Tokens suppress stale effects but do not cancel scheduled callbacks. Measure pending callbacks after 100 switches. Reuse a single deadline per surface if material. Preserve the first refused second at `built + TTL + 1` and verify one expiry notification. |
| Groups and optional panels | [GroupesPanel](../GroupesPanel.lua#L2477-L2493) redraws each visible second. [Recount](../GroupesLive.lua#L250-L254) and [Unseen](../Groupes.lua#L1265-L1268) can build the model twice in one recount. Reuse a single synchronous snapshot while preserving seen ordering. Measure `QuickJoinLive.Read` with toast enabled and `Plugins/Raid/LeadLive.lua` and `MyBuffsLive.lua` during ready checks before changing them. Keep intentional session history and fresh combat, secret and permission checks. |

## Completion criteria and next prompt

For each code change, add focused regression tests, deliberately break the new behavior to confirm the tests fail, restore it, then run `pwsh tests\run.ps1` including syntax checks. Probe coverage requires the private ForeverProbe checkout locally. Repeat the relevant benchmarks with the same inputs. Report the before and after figures, logic unchanged, any unverified client behavior and the next single step. Do not change dependency pins, persisted schemas, default switches or communication protocols as a memory shortcut.

**Suggested prompt for Claude**

> Read CLAUDE.md and docs/MEMORY-AUDIT.md. Start with the measurement pass only. Run the desktop benchmark and check whether a comparable current-build memoire run exists. Extend the developer-only PartoutProbe procedure just enough to separate idle club scans, chat-first catalogue placement, filtered count rebuilds and retained memory after repeated close cycles. Use the local probe workflow and aggregate-only logs. Keep shipping Lua unchanged. Report what you measured, what still needs a live client, and which one optimization should go first. Stop before implementation.
