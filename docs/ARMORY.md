# The Armory data pack (#36): plan

Parse Partout can show what the game can't tell about a guildmate: real profession levels,
known recipes and a portrait. In game, every guildmate's profession rank reads 1 and no
character but your own can be rendered. Battle.net's profile API has both for Forever (porting
guide, "The Armory: Battle.net's profile API answers for Forever"). A tool on the owner's machine
reads the guild from it once a day and publishes the result as its own CurseForge addon, the
**pack**. Parse Partout reads the pack when it is installed and works as today when it isn't.

**Status: delivered.** Agreed with Codex (6 rounds) and approved by the owner (2026-12-03),
together with the reading of Blizzard's API terms (below). A measurement that contradicts a rule
here wins: the rule changes in the same PR, and the plan goes back to review. Delivered: the
probe (PR A, #57), the shared fetcher (wow-dev-tools #112), the builder (PR B, #58), the reader
(PR C, #59), publishing, the task and the skill (PR D, #61). The first upload (2026-12-04, file
10044415, the owner having waived the notice week) and CurseForge's approval of the project
(2026-12-05), after which the owner installed the pack from CurseForge; the daily task runs it.
Announced in Parse Partout's v1.3.0 notes and README (PR E; written as v1.2.1, released as
v1.3.0, #94).

## Decided (the owner)

- **The Armory is the source, not in-game sharing** (2026-12-02). One writer, no traffic between
  clients, no stale or duplicate reports (GuildSpy #59). Sharing your own characters in game can
  come later, for freshness.
- **Its own addon on CurseForge** (2026-12-02), so addon managers keep it current.
- **v1 is professions (with their recipes) and portraits** (2026-12-03). Gear, item level and
  spec wait for v2.
- **A portrait for every character the Armory renders**, so level 10 and up (2026-12-03).
- **The end goal is a guildmate's character sheet** (2026-12-04): the game's character window
  rebuilt in 2D from the Armory's data, with the full render (`/character-media`'s `main-raw`),
  the equipment and the stats. Not v1, but v1 leaves room for it. **64x64 is the first portrait
  size, not the only one:** each size has its own folder (`Portraits\64\` today), so a larger
  render is added beside it in a later format, not in place of it. The render will drive the
  pack's size, so its encoding (a compressed BLP, under its own base name: the client ignores a
  path's extension) is measured when it comes. **If it is too big for everyone, the render may be
  kept for some guild ranks** (the owner, 2026-12-04; the roster's `rank` index says which),
  while every 10+ character keeps the 64x64.
- **Published through CurseForge's upload API**, with a token in `~\.secrets` (2026-12-03). No
  guild data in any git repo.
- **The tools are split** (2026-12-03): a shared, cached Battle.net fetcher in
  `References\Tools\Armory\`, and the pack's builder and publisher in this repo's `Tools\`.
- **The goal is unattended** (2026-12-03): a scheduled task at a set hour each day regenerates
  the pack and uploads it. The skill is the same run by hand.

## Measured (2026-12-03, from this session, the owner's API client)

On top of the porting guide's five requests (2026-12-02):
- **The roster has 433 members, 393 of them level 10 or up, 63 at 60.**
- **`known_recipes` ids are SkillLineAbility ids, not spell ids.** All 349 recipes of the three
  highest characters are rows of `SkillLineAbility` (71139), and each row's `Spell` is a spell
  with the recipe's name (`SpellName`, 71139). Recipe 1816, "Lesser Mana Potion", is that table's
  row 1816. The answer's `key.href` names the static namespace `static-1.60.1_70399-forever-us`.
- **A profession is a SkillLine id** (`171` Alchemy, `182` Herbalism, `185` Cooking, `356`
  Fishing, `129` First Aid). Each has one tier (`tiers[1]`, its own id, e.g. 2937) with
  `skill_points`, `max_skill_points` and `known_recipes`. Gathering professions list a few
  recipes too (Herbalism: 5).
- **Every answer names its character.** `/professions` and `/character-media` both carry
  `character` with `id`, `name`, `surname` and `slug`, so a child answer can be checked against
  the roster's id.
- **Conditional requests work.** Each answer carries `Last-Modified`, and the same request with
  `If-Modified-Since` returns **304**. The roster says `Cache-Control: public, max-age=10800`
  (3 hours). So a daily run asks for everything and gets a body only for what changed.
- **`/character-media`** lists `avatar` (84x84 JPEG), `avatar-sd`, `main-raw` and `main-sd-raw`,
  on `render.worldofwarcraft.com`, under a path with a render number
  (`.../character/<a>/<b>/<n>-avatar.jpg`).
- The in-game profession ids (`C_Club.GetMemberInfo`'s `profession1ID`, read by
  `API.ClubProfessions`) are SkillLine ids too, so the two sources join by id. **Measured on the
  same character** (probe run #855, 71139): the GUID's last field, read as hex, is the roster's
  `character.id`; the club's two profession ids and all five skills (`C_SkillInfo`, ranks and
  maximums) equal the Armory's `/professions`. The club's `professionRank` reads 1 for skills
  of 256 and 198 (as GuildSpy measured): the skill comes only from the pack.
- **A character's path is the roster's `slug`** (`<first>-<surname>`, the porting guide's
  rule; the roster's `name` is the first name alone, and a path built from it answers 404). The
  fetcher takes the path from the roster's `slug`, never builds it.

## Blizzard's API terms

The [Blizzard Developer API Terms of Use](https://www.blizzard.com/en-us/legal/a2989b50-5f16-43b1-abec-2ae17cc09dd6/blizzard-developer-api-terms-of-use)
(last updated 2019-10-01, read 2026-12-03) bind the owner's API client. Section numbers are
counted on the page.
- **What they allow:** the licence covers "distribut[ing] the Data to end users for their
  personal use via Your Application", for "Applications that benefit the Blizzard player
  community". The pack is that application. It is free, with no ads and no donation prompt
  (2.2, 2.8).
- **What they require, and where this plan meets it:**
  - **A 30-day TTL (2.19):** data is kept "for no longer than 30 days", and a character that no
    longer exists has its data deleted and "not display[ed]". Met three ways:
    - the daily run revalidates every character;
    - the fetcher's cache drops what it hasn't revalidated in 30 days;
    - **Parse Partout shows nothing from a pack older than 30 days.**
  - **A privacy policy (2.16)** that players are told about. It goes on the pack's CurseForge
    page and README ("What a public pack publishes", below).
  - **Deletion on request (11.3):** "immediately cease using" and "delete all copies of the
    individual's Data in your possession or under your control". The removal procedure is below.
  - **Blizzard credited as the source (2.13),** with no Blizzard trademark in the title or URL.
    The pack's name says "Parse Partout", not "World of Warcraft".
  - **The API key never ships (2.12).** It stays in `~\.secrets`.
  - **The application must be registered (2.1):** the owner's API client is registered, and its
    description on the developer portal should name this use.
- **What they leave unclear:**
  - whether hosting on CurseForge is a "transfer to a third party" (2.9);
  - whether the avatar renders (Blizzard-owned API output, 9.1) count as "Data" that the licence
    lets the pack distribute.

  This plan reads the grant as covering both: CurseForge is how the application reaches its end
  users. **The owner accepted that reading** (2026-12-03).

## The parts

```
References\Tools\Armory\armory.py     shared: token, cached conditional GETs, media download
  └─ used by
ParsePartout\Tools\armory_pack.py     build, run, status, remove, deleted, install, enable, ...
ParsePartout\Tools\armory_run.ps1     what the scheduled task runs (installed as app\run.ps1)
ParsePartout\.claude\skills\armory-pack   the routine
ParsePartout\Pack\                    the pack's skeleton (TOC, README), no data
ParsePartout\Armory.lua               Parse Partout's reader: load the pack, join by id, the kill switch
```

### 1. The shared fetcher, `References\Tools\Armory\armory.py`

A module like `wowhead.py` and `wago.py`, standard library only. Its CLI is one debugging
command, `get <path>`, plus `status`. Other callers add commands when they need them.
- **Credentials:** `~\.secrets\battlenet-client.txt`, read by the tool, never printed or logged.
  It keeps the token in memory, gets a new one on a 401 (once), and never writes it to the cache.
- **Cache:** `%LOCALAPPDATA%\WowArmory\cache\`, outside every repo and outside `References` (a
  guild's data is the guild's).
  - **An entry is its body and validator, written together** (a temporary file, then a rename),
    with the time it was last validated.
  - A GET goes out with `If-Modified-Since` when an entry exists. A 304 whose entry is missing
    or unreadable is asked again once without the validator.
  - A 404 deletes the entry.
  - An entry not validated in 30 days is deleted (the TTL, 2.19).
  - `purge <character-id>` deletes every entry for that character (removal requests).
- **Politeness:** one request at a time, at most 20 per second (Blizzard allows 36,000/h),
  each with a 30 s timeout.
  - On a 429 or a 5xx it honours `Retry-After`, then gives up after three tries and reports the
    path.
  - AltStableCompanion's `BlizzardApi.cs` handles these the same way.
- **Media:** an asset downloads to the cache, keyed by its URL. A new render gets a new URL.
- **A root skill, `armory`** (`C:\Projects\WoW\.claude\skills\armory\SKILL.md`, with its
  `~\.claude\skills` junction), like `wowhead-forever`. It says the tool is the only way to query
  the API, and that guild data never goes into a repo, an issue or a PR.
- Tests next to it (`tests\`), with a fake transport, as `curseforge.py` has.

It shipped in wow-dev-tools #112 (`C:\Projects\WoW`, which tracks `References`), reviewed by
Codex over four rounds. Beyond the above: a request that carries credentials follows no
redirect, a lock file serializes the cache's writes across processes, and a purge is recorded so
that a request already in flight can't cache the purged character again.

### 2. The builder, `Tools\armory_pack.py`

Python, because of the fetcher, the images and the zip. Its tests are in
`Tools\tests\test_armory_pack.py` (unittest), run by `tests\run.ps1` when Python is present and
by CI.

**Its configuration,** `Tools\armory_pack.json`, is committed. It holds no guild data, only:
- the guild's slug and **its Armory guild id**, measured once by hand and pinned (no run picks
  it): `212003`, measured 2026-12-04;
- the minimum level, 10;
- the pack's CurseForge project id, `1851901` ("Parse Partout Armurerie", created by the owner
  2026-12-04; `null` would leave the TOC without `X-Curse-Project-ID`);
- Forever's CurseForge game version, **17053** ("1.60.1", the only version of type 88568,
  "WoW Forever"; measured 2026-12-04 with `versions` and the API's version types);
- the required dependency, by slug and project: `parse-partout`, 1787925;
- **the `SkillLineAbility` build** the recipe map was verified on (71139 today). A newer table is
  adopted by changing this line in a PR, after a check like the one above.

**`build`** writes into an empty staging folder:
1. **The roster.** Its `guild.id` must be the pinned one.
2. **Each member at level 10 or up, minus `exclude.txt`:** `/professions` and
   `/character-media`. Below 10 the Armory has neither, so nothing is asked. An excluded
   character is never fetched.
3. **Identity.** Each answer's `character.id` must be the roster's id. If it isn't (a slug now
   names someone else), the answer is dropped and the character counts as failed. The cache
   isn't purged (changed in PR B): `purge` is the removal procedure's tool, which also deletes
   every roster naming the id and records a removal. The cached answer is the API's current one
   for that path, revalidated like any other and gone after 30 days unasked.
4. **Recipes** become spell ids through the pinned `SkillLineAbility` table (installed with the
   tool). An id missing from the table is dropped and counted. The client's `GetSpellInfo` gives
   names in the player's language.
5. **The avatar** becomes a texture ("Portraits", below). It is redone only when its URL or the
   conversion settings changed.
6. **The pack:** the skeleton from `Pack\` (the TOC's `## Interface:` from `ParsePartout.toc`,
   read at install), `Data.lua`, and `Portraits\64\`.

**The pack's data** (`Data.lua`), keyed by the Armory id, **with no names**:

```lua
ParsePartoutArmoryData = {
    format = 1,            -- the reader refuses a format it doesn't know
    built = 1764806400,    -- when this pack was built, Unix seconds (UTC)
    guild = 12345,         -- the Armory's guild id
    chars = {
        [678282] = {
            p = {           -- professions, primaries then secondaries
                { 171, 300, 300, { 2330, 2332, ... } },   -- skill line, skill, max, recipe spells
                { 185, 300, 300, { ... } },
            },
            a = 1,          -- 1 when Portraits\64\678282.tga is in the pack
        },
    },
}
```

`chars` is written in id order and each list in a fixed order, so the same data gives the same
bytes. **The first build (2026-12-04) measured it:** 395 characters with professions, 30,529
recipes, a **255 KB `Data.lua`**; 394 portraits, 4.7 MB; a **4.3 MB zip** (uncompressed TGAs
barely compress). The probe's dummy, a little larger
(400 characters, 45,513 recipes, a 343 KB `Data.lua`) weighs **3,576 KB in memory** once
loaded (run #855), 1,768 KB after a garbage collect (run #857). **The real pack (run #863):**
a 14.6 ms first load, 2,050 KB once loaded, 1,518 KB after a collect.

**The checks** run on the finished staging folder and on the exact zip that would be uploaded,
in `run`. A bad answer must not ship unattended:
- **The roster:** its distinct members are at least 90 % of the last published run's. A truncated
  roster can't pass by making everyone else a "departure".
- **Coverage, against the eligible ids** (the roster's 10+, distinct, minus exclusions):
  - at least 95 % have professions data;
  - at least 95 % have a portrait;
  - at least 99 % of all recipe ids mapped.

  Only a valid answer counts:
  - a 200 whose `character.id` matches;
  - with `primaries` and `secondaries` as lists, each tier with numeric skills and a
    `known_recipes` list;
  - and an `avatar` asset for a portrait.

  **Measured on the whole guild (2026-12-04, 397 characters at 10+):** a character with no
  primary profession has no `primaries` key at all (3), and one with no secondary no
  `secondaries` key (6); the API never sent an empty list. So an absent key means none of that
  tier. Every one of the 1,730 professions had exactly one tier, and every tier a non-empty
  `known_recipes`. Still unmeasured, so still misses: a character with neither key, an empty
  list, a tier with no recipe, a profession with more or fewer than one tier. A shape not
  measured is a miss, never an empty list. A 404 is a miss like any failure, so 393 404s fail
  the check. The first build had 2 `/professions` and 3 `/character-media` 404s.
- **Against the last published pack:** the characters with data are at least 90 % of the last
  pack's, after its exclusions and its departures (ids no longer in the roster) are taken out.
- **The pack loads:** `Data.lua` runs in Lua 5.1, has `format`, `built` and `guild`, and its
  `a = 1` entries are exactly the zip's `Portraits\64\` files.
- **Something changed, or the pack needs renewing:** a hash of the pack's content (the data
  without `built`, the portraits, the TOC without `## Version`) differs from the newest hosted
  file's, **or that file is 14 days old**, **or no file is hosted** (the owner deleted the newest:
  a replacement is due at once). Parse Partout refuses a pack after 30 days, so an
  unchanged guild still gets a fresh pack, built from a full revalidation, well before that.
  Otherwise nothing is uploaded, the run succeeds, and `state.json` records the check.

A failed check uploads nothing, logs why and exits non-zero. A real large change (the guild
pruned its roster) is accepted with `run --rebaseline`, by the owner, by hand. An accepted
rebaseline is kept (`state.json`'s `baseline`), uploaded or not: the next runs check against
that build until the next upload replaces it. The first release's baseline is the build the
owner checked in game.

### 3. Publishing, the daily task and the skill

**`run`** is `build`, the checks, then the upload:
- **The zip** has one root folder, `ParsePartout_Armory\`.
- **The upload** is a multipart POST to
  `https://wow.curseforge.com/api/projects/<id>/upload-file`. The header is `X-Api-Token`, read
  from `~\.secrets\curseforge-armory-upload-token.txt`. The `metadata` part holds:
  - `changelog`, with `changelogType: markdown`;
  - `displayName`, with `releaseType: release`;
  - `gameVersions`, Forever's id;
  - `relations`: a required dependency on Parse Partout's project. The API names a relation by
    `slug` (`parse-partout`), with `projectID` (1787925) for an exact match (its documentation,
    checked in PR D).
  - It never follows a redirect while it carries the token. An error's text is shown with the
    token masked.
- **The version** is the build date, `YYYY.MM.DD` (`.2` on a second upload that day). It goes in
  the TOC's `## Version` and in `displayName`.
- **The changelog** is one line, French then English: "Données du 3 décembre 2026 : 380
  personnages, 375 portraits. / Data from December 3, 2026: ...".
- **After a 2xx,** it records the returned file id, the hash, the version and the counts in
  `state.json`.
- **A failed or timed-out POST** isn't retried in the same run. Its version is recorded as used
  even so (before the POST goes), and the next run (or a manual one the same day) takes the next
  suffix. CurseForge rejects a duplicate file, so one that did land isn't uploaded twice under
  two names. A timeout, a dropped connection, a 5xx (a gateway may answer after CurseForge took
  the file) or a 2xx without a file id is **uncertain**: the file may be up, so `status` lists
  it until `deleted <version>`. A 4xx is a refusal.
- **Exclusions are read again** after the build, before the upload: an id excluded meanwhile
  (by hand: `remove` waits for the run), or an `exclude.txt` that can't be read again, fails the
  run, and the run empties `staging\`, so
  `deploy.ps1 -Pack` can't install that build either.
- **`run` uploads only by hand until the first upload is recorded** (`run --first`, which the
  owner runs after the guild's notice week). Before that, `run` builds and checks, then stops.

**The work folder** is `%LOCALAPPDATA%\ParsePartoutArmory\`. It holds:
- `state.json`;
- `exclude.txt` (character ids, one per line);
- `log\YYYY-MM-DD.log`, kept 14 days;
- `staging\`: the pack's folder and its zip, emptied by each build;
- `portraits\`: the converted avatars (`64\<id>.tga`) and `index.json` (each one's URL and
  conversion settings). A build deletes those of characters it didn't give a portrait;
- `app\`, the installed copy (below).

A lock keeps a manual run, the task, `remove`, `install` and `deleted` from running at the same
time. **Changed in PR D:** it is an OS lock on `run.lock` (as the fetcher's cache lock), not a
process id in a file. The system releases it with its process, so a run killed by the time limit
can't block the next, and no process id can be reused into a false "still running".

**Other commands:** `deleted <file id or version>` records files the owner deleted on
CurseForge; `versions` lists CurseForge's game versions (how 17053 was found); `test-upload`
sends a pack with no character, as an alpha named "Test (no data, to delete)", for Delivery 5.1.
Exit codes: 0 done, 1 a check failed, 2 stopped, 3 the upload failed, 4 busy.

**`install`** copies everything the task runs into `app\`, so a branch switch or an edit in the
checkout can't change it:
- `armory_pack.py` and its configuration;
- the shared `armory.py`;
- the pinned `SkillLineAbility` CSV;
- `Pack\`, and the Interface value read from `ParsePartout.toc`;
- `run.ps1`.

It refuses a dirty tree or a branch other than `main`. Then it registers or updates the
scheduled task, **"Parse Partout Armory"**, **disabled** the first time:
- `enable` turns it on, and refuses until `state.json` records the first upload;
- a later `install` keeps the task's enabled state.

The task:
- at the owner's hour;
- with absolute paths to `pwsh`, `run.ps1` and Python, and `app\` as the working folder;
- interactive: it runs while the owner is logged on;
- `StartWhenAvailable`, so a missed run (the machine off) runs at the next logon;
- a 30-minute limit.

`run.ps1` passes the exit code back.

**Seeing that it runs.** A failed run shows a Windows notification with the log's last line.
A task that never starts can't notify, so the in-game footer is the backstop: the owner plays
most days, and a pack older than the 14-day renewal turns the footer orange ("Freshness",
below). `status` prints the last run, the last check, the last upload and its file id, and the
next run.

**The skill,** `.claude\skills\armory-pack\SKILL.md` in this repo, covers:
- `build` to look at a pack;
- `run` by hand;
- `status`;
- `install` after a change merges, and `enable` once;
- what each failed check means;
- the removal procedure.

The first upload is by hand, with the owner's OK. Then the owner checks that the CurseForge app
installs it as a Forever update.

### 4. Portraits

- The source is the `avatar` JPEG (84x84). The client reads BLP and TGA. **The plan's format is
  a 64x64, 24-bit uncompressed TGA** (12 KB, about 4.7 MB for 393 characters, less zipped), made
  with Pillow (installed: 12.2.0). **Measured (run #855):** the client draws it upright and
  sharp, square and round. An 84x84 TGA and a 128x128 one with the 84 px picture in a corner
  draw right square, but smeared under the round mask: so 64x64 it is.
- An RLE TGA draws right too. A smaller encoding is probed only if the zip's measured size
  calls for it. The client ignores a texture path's extension (`t64.tga` and `t64.blp` got the
  same file id), so a probe of a BLP needs its own base name.
- **Shown round,** like the game's portraits: `SetMask` with
  `Interface\CharacterFrame\TempPortraitAlphaMask` (measured on the 64x64 TGA). It sits inside
  the member's tooltip, top right, clear of its text with `SetPadding` (measured, with a
  screenshot).
- **A missing portrait file can't be told by `SetTexture`** (it returns true, and
  `IsObjectLoaded` is true): only `GetTextureFileID()` is nil, and nothing draws. The pack
  lists its portraits in `Data.lua` (`a = 1`), so the reader never asks for one it lacks.
- A character without a portrait (no `a`, or below 10) shows no portrait.

### 5. The pack addon, `Pack\` → `ParsePartout_Armory`

- **`ParsePartout_Armory.toc`:**
  - `## Interface:` from `ParsePartout.toc`;
  - `## Title: Parse Partout |cffe8b03aArmurerie|r`;
  - `## Notes` and `## Notes-frFR`;
  - `## Version`;
  - `## Dependencies: ParsePartout`;
  - **`## LoadOnDemand: 1`**;
  - its own `X-Curse-Project-ID`.

  It loads `Data.lua`, then `Talents.lua` when the pack has talents (section 7: the builder
  drops its line otherwise).
- **Load on demand,** so a player who never opens the directory pays no memory for it. The probe
  checks the whole path on Forever (section 6).
- **`README.md` (the CurseForge page, and in the pack too)** is French first, then English. It
  says:
  - what the pack is, and that it needs Parse Partout;
  - that its data comes from Blizzard's Armory, through Blizzard's API (2.13);
  - how old its data is (the version);
  - the privacy policy ("What a public pack publishes").
- No `CHANGELOG.md` in the pack: the upload's changelog line says it.
- `.pkgmeta` gains `Pack` in `ignore`, so the skeleton never ships inside Parse Partout.

### 6. Reading it in Parse Partout, `Armory.lua`

**Loading:**
- `Armory.lua` comes after `Roster.lua` in the TOC.
- `Armory.Shown()` runs from the Annuaire's redraw: the first time it shows, and only with the setting on, it loads the pack (once a session).
- **In combat it waits** (`PLAYER_REGEN_ENABLED`), then loads.
- It reads `C_AddOns.LoadAddOn`'s own results (`loaded`, `reason`: missing, disabled, ...), not
  only a `pcall`, and keeps the outcome for `/pp erreurs`. **Measured** (runs #855 and #857,
  71139): a pack not installed gives `false, "MISSING"`; one disabled for the character gives
  `false, "DISABLED"`; the pack gives `true, nil`, and again once loaded.
- **Its cost, measured** on the dummy of the guild's size (400 characters, 45,513 recipes): the
  first load takes **38 ms**, once a session, when the Annuaire first shows; it weighs
  3,576 KB right after, **1,768 KB** once the load's garbage is collected. That is what load
  on demand spares a player who never opens the directory.
- No pack is normal, not a failure. `/pp erreurs` gives the outcome in a line of its own ("Armurerie : pack non installé", "pack du 3 déc. chargé", ...). Only `LoadAddOn` raising is recorded as a failure (`armory`).
- **It refuses** a `format` it doesn't know, a `guild` other than the constant (the pinned
  Armory guild id, also in `Armory.lua`), and **a pack built more than 30 days ago** (the TTL).
  The age is checked on every read (`ForGuid`), not only at load, so a session left open past
  the limit stops showing it.

**Join by id, never by name.**
- The Armory id is the GUID's last field, read as hex (`Player-<server>-000A598A` is 678282).
- `Armory.ForGuid(guid)` gives that character's entry or nil.
- The pack is only looked up for rows the Annuaire already shows. It never adds a character.
  Names, levels, classes and ranks stay the live roster's.
- The Annuaire shows the last complete roster while a read is incomplete. A departed member can
  be in that view, and can then show pack data, until the next complete read.

**Professions:**
- The live list (`r.profs`, `API.ClubProfessions`) says which primaries a character has. The
  pack adds the skill (`Alchimie 300/300`) where the profession id matches.
- The pack's secondaries (Cooking, First Aid, Fishing) are added after them, with their names
  from `C_TradeSkillUI.GetTradeSkillDisplayName(skillLineID)` (in the 71139 dump; the probe checks
  that it answers for a profession the player doesn't have).
- A primary in the pack but no longer in the live list isn't shown.
- The tooltip line reads "Métiers : Alchimie 300/300, Herboristerie 300/300".

**Portrait:** in the member's tooltip. It is removed when the tooltip is cleared or changes owner
(`OnTooltipCleared`), not only on hide. The probe's recipe (A2, A3): the 64x64 file drawn at 40 on `GameTooltip`, `TOPRIGHT` at -8,-8, with the round mask, and `SetPadding(48, 0)` so the lines keep clear of it. A tooltip of a few lines, shorter than the portrait and its margins (56), gets the missing height as bottom padding and is shown again to resize (#59's review). The hook resets the padding we set, since Blizzard resets it only on hide. Only a character the pack lists with `a = 1` gets one.

**Freshness:**
- The Annuaire's footer gains "Armurerie : 3 déc." (the pack's build date) when the pack is
  loaded.
- Past 15 days it turns orange ("Armurerie : il y a 16 jours"). An unchanged guild gets a new
  pack every 14 days, so an older one means something stalled: the task, the upload, or the
  player's own update.
- Past 30 days the pack is refused, and the footer says so.
- The date follows the stamp ("Liste lue … · Armurerie : 3 déc."). Over an incomplete roster, whose notice takes the whole left, it stands alone on the right.

**Recipes:** v1 carries them in the pack and only counts them in the tooltip ("69 recettes").
The search is **#8**, which then reads the pack instead of sharing in game. The pack's format
doesn't change for it.

**The kill switch, `armory`** (on by default), in the Annuaire's section of Options: "Données de
l'Armurerie".
- **Off:** `Armory.Load` is never called. There is no line, portrait or footer text, and
  `ForGuid` returns nil.
- Turning it off clears the footer and any Armory tooltip at once.
- Turning it on with the Annuaire open loads and refreshes it.
- A pack already loaded this session stays in memory until the next `/reload` (an addon can't be
  unloaded), but is never read.

Every string is in `Locale.lua`, French then English.

### 7. The sheet (#134): equipment and talents

The Armory sheet (`docs/ARMORY-SHEET.md`, once written; the plan is #134) shows a guildmate's
equipment and talents in a drawer beside the directory. The pack carries them as **optional
keys of format 1**: `Armory.lua`'s `refusal` checks only `format`, `built` and `guild`, so an
older Parse Partout reads the professions and portraits and ignores the rest.

**On since 2026-12-11** (the owner, for the release that shows it). `"sheet": true` in
`Tools\armory_pack.json` turns it on for
`run`; off (the default), nothing is fetched and no key or file is in the pack. Before the
first upload with it on, the owner tells the guild what it adds and checks the API
application's description (section "What a public pack publishes"). `build --sheet` builds it
locally whatever the configuration says, never uploaded.

**Per character**, next to `p` and `a`, from two more answers (measured 2026-12-10), each **one
string** the reader decodes for the character it shows:

```lua
g = "11001:254;;11003:0:13093;...",   -- 17 slots, Battle.net's order (SHEET_SLOTS), joined by
                                      -- ";": empty, or item:PERMANENT enchant or 0[:bonus ids]
ug = 1796126400,                      -- /equipment's Last-Modified (Blizzard's freshness)
t = "1;5,0,1,1000,3,1001,2;x,0,31,20", -- the active group (1 or 2), then each group: spent
                                      -- points per tree, then node,rank pairs; "x," first:
                                      -- its totals only (its talents couldn't be placed)
ut = 1796126400,                      -- /specializations' Last-Modified
```

**Strings, not tables** (measured): as tables (17 per character's gear, one per talent group)
the sheet cost **2.4 MB** in game after a garbage collect (`chargement`, run #696: 28.2 ms to load,
5,514 KB right after, 3,927 KB after a collect, against 14.6 ms and 1,518 KB without it, run
#863). In Lua 5.1 on the same data, the tables weigh 963 KB, the gear flattened into one table
774 KB, and strings **230 KB**: a quarter. **The string pack in game** (`chargement`, run #1097,
433 characters): **24.0 ms** to load, 3,168 KB right after, **2,223 KB** after a collect, so
about 0.7 MB for the sheet (#863's guild was a little smaller).

- **`/equipment`** (`equipment_of`): `equipped_items`, each `slot.type`, `item.id`,
  `enchantments[]` (`enchantment_slot.type` `PERMANENT` is the enchant) and `bonus_list` (a random
  suffix is a bonus id). The shirt and tabard are left out (the owner's spec), and the ammo
  (a hunter's arrows: 106 of 431 characters, the first dry run's only shape miss). Enchantments
  whose `enchantment_slot` has no `type` (its id 8: Windfury, Spellstone, poisons) are temporary
  imbues, ignored like `TEMPORARY`. A slot type not in the 17 + 3 measured, a slot twice, two permanent enchants or no item list is a miss, never an
  empty set. The client's link is rebuilt from it (`item:id:enchant:` and the bonus count in
  field 13; PartoutProbe's `fiche`, F4: 17 of 17 the same name and tooltip).
- **`/specializations`** (`talents_of`): `specialization_groups`, each `is_active` and its
  `specializations`: `specialization.id` (the class tree's SkillLine), `spent_points`, `talents`
  (`talent.id`, a **TraitDefinition id**, and `talent_rank`). **A tree with no point is absent**
  (read as 0), and **a character may have one group** (measured: both on the owner's mage).
  A group's talents are placed on nodes through `Tools\armory_talents.json`. One that isn't
  the class's, a rank above the node's max, a node twice, or ranks that don't add up to the
  tree's points mark the whole group `x = 1`, keeping its totals: never a guessed build.
- Each answer's `character.id` must be the roster's, as for professions; a mismatch drops that
  key only.

**The definitions, `Pack\Talents.lua`** (committed, game data only): generated by
`Tools\armory_talents.py` from the client's Trait tables at `talent_build` (pinned in
`armory_pack.json`, read from `References\Forever\db`, saved by `wago.py`), with the builder's
join, `Tools\armory_talents.json`. It sets `ParsePartoutArmoryData.talents = { rev, build,
classes = { [classID] = { three trees } } }`, each tree its display group, SkillLine, names in
English and French (the client's SkillLine `DisplayName_lang`, enUS and frFR), icon, Classic
background, nodes (`[TraitNodeID] = { tier, column, max, entry, spell }`) and edges (`{ from,
to, type }`: 2 a prerequisite, 3 required, 0 drawn only). The generator stops on any surprise:
off the grid (50 px of tolerance: two warlock nodes sit 10 px off), two nodes on a cell, a block
that isn't one group or one SkillLine, a node without exactly one entry, a definition in two
nodes, an edge across trees, a class its spells' ClassMask contradicts. At 71346: 9 classes,
467 nodes, 74 edges, 36 KB; at 71542 (#221) the same, but Iron Will (node 113570) has 3 ranks,
no longer 5. `--check` tells whether the committed files are current
(`test_armory_talents` runs it where the tables are). A new build's tables are adopted by
changing `talent_build` in a PR, as the recipe table is.

Talent and item names and descriptions are not in the pack: the client gives them, in the
player's language (`fiche2`, F3: 19 of 19 ranks' text once the spell is asked for).

**The checks.** The professions and portraits gate the upload as before. The sheet's coverage
**gates only its own keys**: under 90 % of the eligible characters, that key leaves the pack
(every `g`, or every `t` and `Talents.lua`), `checks` reports it `skip` and the log says why;
the pack still ships. None at all (an outage) is under the floor too. **The talent definitions
must agree** (Codex on #137): `armory_talents.json`, `Talents.lua` and `talent_build` name one
build and one rev, or the talents are left out (`skip`) and `/specializations` isn't asked;
`test_armory_talents` checks the committed pair node by node, in CI too. `pack loads` loads the
zip's Lua files **in its TOC's order** in one sandbox, and checks each `g` (17 slots, each empty
or `item:enchant[:bonus]`) and `t` (an active group, 1 or 2, that exists, 1 or 2 groups, each 3 totals
then pairs, or `x,` and 3 totals);
`sheet in the pack` checks the zip holds exactly the characters built with each key, and
`Talents.lua` exactly when talents are there. The TOC lists `Talents.lua` only then.

**The dry run (2026-12-10, `build --sheet`, the whole guild, nothing uploaded):** 436 eligible;
equipment and talents on 433 each (99.3 %, the same 3 404s as the professions), all 564 talent
groups placed node by node (no `x`): 302 characters with one group, 131 with two. `Data.lua` 513 KB
(300 KB of it without the sheet), `Talents.lua` 36 KB, a 4.8 MB zip; 12 min for the build,
inside the task's 30-minute limit. The first try left equipment out (75 %): the ammo slot, now
skipped. Load time and memory in game: above ("Strings, not tables").

**Removal** needs nothing new: `purge` deletes every cached answer whose body names the id,
`/equipment` and `/specializations` included.

## What a public pack publishes (the privacy policy's substance)

Anyone can download a CurseForge addon, and every version stays downloadable until it's deleted.
The pack holds, for each guild member at level 10 or up:
- the Armory id;
- their professions and skill;
- their known recipes;
- the Armory's own avatar render;
- **with the sheet on** (section 7), their equipment (no shirt, no tabard) and both talent
  groups, with the dates Blizzard last changed each; and the game's talent trees, the same for
  everyone.

**Before the first upload with the sheet**, the owner tells the guild what it adds and how to
opt out (as below), and checks that the API application's description covers it. The pack's
README has listed it since PR B (#134), ahead of the switch.

**What happened (2026-12-11).** The owner asked that day's daily build to carry the sheet, so
that v1.6.0 would show it on release; the installed configuration was switched by hand before
the 12:00 run, and #141 put the switch in the repo. That build, `2026.12.11` (CurseForge file
10220733), was the first upload with equipment and talents, ahead of the guild notice. Its own
README still called them "soon" (the corrected text ships from the next build). The guild
notice and the API application's description are the owner's, before v1.6.0 is announced.

It holds no names. But each id resolves to a character on the public Armory, so the pack, read
with the public API, says who is in Parse Partout and what they craft. Its dated versions are a
history of that.

All of it is already public on the Armory, one character at a time. The pack gathers it per
guild. So:
- **Before the first upload,** the owner tells the guild (a guild message, the Discord):
  - what the pack holds;
  - that anyone can opt out;
  - how to ask (a whisper or a Discord message to an officer);
  - that copies already downloaded can't be recalled, but Parse Partout stops showing a pack
    after 30 days.

  The first upload waits a week after that message.
- **The removal procedure** (2.19, 11.3), on a request. Each step stands alone, so a failed
  build never leaves a version public:
  1. **`armory_pack.py remove <id>`**. It takes the run lock, so it waits for a run that is
     uploading. Then:
     - it adds the id to `exclude.txt`, and the removal to `state.json` (so `status` lists the
       files to withdraw whatever happens next);
     - it purges the fetcher's cache (`armory.py purge <id>`);
     - it purges the work folder (`staging\`, converted portraits);
     - it purges any pack `deploy.ps1` copied into the game folder;
     - it releases the lock.

     A cleanup step that fails (a busy file) doesn't stop the others: `remove` says which,
     exits 2, and `status` shows the cleanup incomplete until `remove <id>` again finishes it.
     The files to withdraw are listed either way.

     Every run after it leaves the character out: `run` re-reads `exclude.txt` under the lock,
     before the upload.
  2. **Withdraw:** the owner deletes from CurseForge every version that holds the character,
     including any uploaded while `remove` waited, and any attempt `state.json` records as
     uncertain, whatever the next build does. `status` lists those files; `deleted` records
     each one gone.
  3. `run` uploads a pack without them, that day, by hand.
- **Only the newest version stays hosted** (the owner, 2026-12-03). Each new version replaces
  the one before, which is deleted, so the project holds one file almost every day.
  - **The old file goes only once the new one is live.** A new file CurseForge holds for review
    (or that never appears) keeps the old one up, so players are never left without a pack.
  - **CurseForge can't delete a file by API** (checked in PR D, 2026-12-04: its upload API's
    documented endpoints are the upload, a metadata update, game versions and dependencies).
    So `status` lists the files to delete, the owner deletes them from the project's Files
    page, and `deleted <file id or version>` records it.
  - **The 30-day cap still holds when renewal stalls** (an outage, a failed check, a rejected
    upload). `status` flags every hosted version 21 days old or more, the newest included. The
    owner fixes the run and publishes a replacement, or **deletes the newest before day 30
    anyway**. Parse Partout works without the pack.
- **A condition of the first upload:** CurseForge lets an author delete a file so that its
  download link stops working, not only archive it (CurseForge describes archiving as removal
  from general view). The owner expects to delete daily (2026-12-03). PR D checks that a deleted
  file's link stops working, on the new project, before the first upload. If only archiving is
  possible, the plan comes back here before anything is uploaded.
  **Checked 2026-12-05,** once CurseForge approved the project (before approval it serves no file
  at all): the deleted test file reads `deleted` on CurseForge's API (file status 7, not 8,
  `archived`), and its download links answer 403. A script gets 403 from the live file's links
  too, so the owner's install from CurseForge is what shows a live file is served.
- The README carries this section, French first.
- No pack data, raw answers or names ever go into a repo, a test fixture, an issue or a PR.
  Tests use invented ids and invented data (the fixture rule).

## Delivery (`Part of #36` until the last)

0. **The owner:**
   - creates the CurseForge project "Parse Partout Armurerie", whose id goes into
     `Tools\armory_pack.json`;
   - creates a CurseForge upload token in `~\.secrets\curseforge-armory-upload-token.txt` (CurseForge >
     Account > API Tokens). It is not the `CURSEFORGE_API_KEY` that `curseforge.py` reads.
   - updates the API client's description on the developer portal.

   CurseForge may review the first file of a new project by hand.
1. **PR A:** this document, plus the probe for the pack (`Tools\PartoutProbe`,
   `docs/FOREVER-PROBE.md`):
   - a dummy `ParsePartout_Armory` (`Tools\PartoutProbe\dummy_pack.py`: invented data, a
     synthetic test picture), deployed by `deploy.ps1`'s new `-Pack DIR` and taken out by
     `-RemovePack`;
   - with it, `C_AddOns.LoadAddOn`'s results for a missing name, the pack disabled and the pack
     itself, and the load's time and memory out of combat;
   - the portrait candidates (64x64 TGA, the same with RLE, a palettized BLP, a padded 128 TGA,
     an 84x84 TGA, a missing file), square and with the round mask, and on the tooltip, inside
     and beside, with screenshots, and what fires `OnTooltipCleared`;
   - `C_TradeSkillUI.GetTradeSkillDisplayName` for a profession the player doesn't have;
   - whether `C_Club`'s profession ids are the Armory's, on the owner's own characters only.
2. **The shared fetcher** in `References\Tools\Armory\` and its root skill (wow-dev-tools #112,
   merged).
3. **PR B:** `build`, the checks, `Tools\armory_pack.json`, `Pack\`, and their tests. Nothing is
   published. A local build is checked in game through `deploy.ps1 -Pack DIR`.
4. **PR C:** `Armory.lua`: the reader, the tooltip, the footer, the kill switch, Options, Locale,
   and the tests.
5. **PR D:** the upload, `run`, `install`, `enable`, `status`, `remove`, the scheduled task
   (installed disabled) and the `armory-pack` skill. Then, in order:
   1. a test file with no guild data is uploaded and deleted on the new project, and its link
      stops working (above);
   2. the guild is told;
   3. a week later, `run --first`, with the owner's OK;
   4. the CurseForge app is checked;
   5. `enable`.
6. **PR E:** Parse Partout's release prep (`README`, `CHANGELOG`, `Releases.lua`), `Closes #36`.

## What the tests will cover

- **The fetcher:**
  - a 304 returns the cached copy;
  - a 304 without a readable copy asks again once without the validator;
  - a 404 deletes the entry;
  - an entry older than 30 days is deleted;
  - `purge` deletes all of one character's entries;
  - a 401 gets a new token once;
  - 429 and `Retry-After`, and giving up after three failures;
  - a secret is never in a log line or the cache.
- **The builder:**
  - recipe ids map to spells through a fixture table, and an unknown id is dropped and counted;
  - below level 10 nothing is asked;
  - an excluded id is never fetched and never in the pack;
  - an answer whose `character.id` differs from the roster's is dropped;
  - the guild id must be the pinned one;
  - `Data.lua` loads in Lua 5.1 and is byte-identical for the same data;
  - each check blocks the upload:
    - coverage;
    - against the last pack;
    - the portrait files against `a`;
    - all 404s;
  - a truncated roster blocks the upload;
  - an answer of an unmeasured shape is a miss;
  - an unchanged pack uploads nothing and succeeds, until the last upload is 14 days old;
  - a failed POST uses up its version, and the next run takes `.2`;
  - `run` without `--first` never uploads before the first upload is recorded;
  - `enable` refuses before it;
  - `install` refuses a dirty tree or another branch and keeps the task's state;
  - the lock stops a second run, and a dead run's lock is stale;
  - `remove` waits for the lock, then excludes the id and removes it from the cache, staging,
    the converted portraits and a deployed copy.
- **Parse Partout:**
  - the GUID → id conversion (hex; malformed GUIDs give nil);
  - the join adds no character;
  - a primary absent from the live list is hidden;
  - the secondaries are added;
  - the age text, its 15-day threshold, and the refusal after 30 days, checked on every read;
  - an unknown `format` and a foreign `guild` are refused;
  - the load waits for the end of combat;
  - `LoadAddOn`'s refusals are kept, not failures;
  - the kill switch keeps the pack unloaded and clears every display;
  - the portrait goes with `OnTooltipCleared`;
  - both languages have every new key (`test_locale`).
- Mutation-tested, as every new test.

## Settled with the review

1. **Daily,** uploading whenever the content changed. A threshold could hold back an opt-out
   or a departure.
2. **Portraits for every character at 10+,** as a 64x64 TGA. A smaller encoding only if the
   measured zip calls for it.
3. **Load on demand,** if the probe's end-to-end test passes. It also lets the kill switch keep
   the pack from loading at all.
4. **The installed copy,** with everything it runs, rather than a clone that pulls `main`.
