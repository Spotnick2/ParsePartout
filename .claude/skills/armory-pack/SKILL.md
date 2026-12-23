---
name: armory-pack
description: Build, check, publish and look after Parse Partout's Armory data pack (ParsePartout_Armory, issue #36), the CurseForge addon rebuilt daily on the owner's machine from Battle.net's API by Tools\armory_pack.py. Use when the owner asks to build or look at a pack, run or upload it, check the daily task ("did the pack go out", "status"), install the task after a merge, enable it, act on a failed check, delete old files on CurseForge, or handle a removal request ("remove me from the pack"). Not for Parse Partout's own release.
---

# The Armory pack

`docs/ARMORY.md` is the plan and the reference: what the pack holds, the checks, Blizzard's
API terms (data shown no longer than 30 days, removal on request), the privacy policy.
`Tools\armory_pack.py` is the only tool. It reads Battle.net through the shared fetcher (the
`armory` skill) and uploads to CurseForge project **1851901** ("Parse Partout Armurerie").

**Guild data never leaves the work folder,** `%LOCALAPPDATA%\ParsePartoutArmory`: no pack,
answer, name, character id or log line in the repo, an issue, a PR, a test fixture or a chat
paste to anyone. The upload token is `~\.secrets\curseforge-armory-upload-token.txt`: the tool
reads it, never prints it, and neither do you.

## Commands

From the repo (`python Tools\armory_pack.py ...`) or the installed copy (`app\armory_pack.py`):

| Command | What it does |
|---|---|
| `build` | builds and checks a pack in `staging\`, uploads nothing |
| `run` | build, checks, and the upload when it's due (the task's command) |
| `run --first` | the first upload, by hand, with the owner's OK |
| `run --rebaseline` | accepts a real large change (see below), by the owner's decision |
| `status` | the last run, the uploads, the files to delete, uncertain uploads, removals, the task |
| `remove <id>` | a removal request (below) |
| `deleted <file id or version>...` | records files the owner deleted on CurseForge |
| `install --at HH:MM` | copies what the task runs into `app\` and registers the task |
| `enable` | turns the task on, once the first upload is recorded |
| `versions` | CurseForge's game versions (Forever 1.60.1 is **17053**, type 88568) |
| `test-upload` | a pack with no data, as an alpha, to check the project |

Exit codes: 0 done, 1 a check failed, 2 stopped (an input, the configuration, the token),
3 the upload failed, 4 busy (another run holds the lock). A run writes `log\YYYY-MM-DD.log`.

To look at a pack in game: `pwsh Tools\deploy.ps1 -Pack <work>\staging\ParsePartout_Armory`,
then `/reload` (`-RemovePack` takes it out).

## The daily task

**"Parse Partout Armory"** runs `app\run.ps1` daily at the owner's hour, while they're logged on,
catching up at the next logon after a missed day, stopped at 30 minutes. A failed run shows a
Windows notification with the log's last line. It uploads only when the content changed, when
the newest hosted file is 14 days old, or when none is hosted (`deleted` the newest).

- **After a change to the builder merges:** on `main`, clean, `python Tools\armory_pack.py install`.
  It refuses another branch or a dirty tree. It keeps the task's hour and its enabled state.
- `enable` once, after the first upload is recorded (it refuses before).
- **Did it run?** `status`. The in-game footer is the backstop: orange past 15 days.

## What a failed check means

| Check | Means | Do |
|---|---|---|
| `roster` | fewer than 90 % of the last pack's members | an API problem: run again later. A real pruning: `run --rebaseline`, the owner's call |
| `professions`, `portraits` | under 95 % of the eligible characters have one | the log's `misses` line: 404s (renamed, deleted characters), errors (the API) |
| `recipes` | under 99 % of the recipe ids map to spells | a new build added recipes: a newer `SkillLineAbility` table, adopted in a PR (`wago-tools`, `docs/ARMORY.md`) |
| `last pack` | under 90 % of the last pack's characters still have data | as `roster` |
| `pack loads`, `portrait files` | `Data.lua` doesn't load in Lua 5.1, or the portraits don't match it | a builder bug: never rebaseline it |
| `raid progress` (a skip, never a failure) | Warcraft Logs couldn't be read (#165, `docs/PROGRESS.md`): the last read serves up to 14 days, else the pack ships without | nothing for a day or two. Then the reason it gives: the points, the key, an answer of another shape |
| `exclusions` | someone was excluded while the run built, or `exclude.txt` became unreadable (staging is emptied) | fix `exclude.txt` if the log says it's unreadable, then run again |

## Hosted files: only the newest stays

CurseForge's upload API can't delete a file (checked 2026-12-04: its documented endpoints
upload and update metadata only). So the owner deletes by hand, on the project's Files page:
- each older file, **once the newest is live** (approved and public), never before;
- any file `status` flags **21 days old**, the newest included: renew it (`run`) or delete it
  before day 30, whatever is wrong;
- an upload `status` calls uncertain (a timeout, a 5xx, no file id): it may be there under
  its version.

Then `deleted <file id or version>` so `status` stops listing it.

## A removal request

A guildmate asks (a whisper, Discord) to leave the pack: same day.
1. Find their character id(s): the Armory (`armory` skill, the character's `/profile` path),
   from the name they gave. Each of their characters.
2. `python Tools\armory_pack.py remove <id>` for each. It waits for a run in progress, then
   excludes the id, purges the fetcher's cache, `staging\`, the converted portrait and a pack
   deployed in the game, and prints the hosted files that hold it. If a cleanup step fails
   (exit 2, `status` says "local cleanup incomplete"), the withdrawal still stands: go on with
   step 3, and run `remove <id>` again once the file is free.
3. The owner deletes those files on CurseForge (`status` lists them, plus any uncertain upload),
   then `deleted` them.
4. `run` uploads a pack without them, that day (it's due: the content changed).

## The first upload (docs/ARMORY.md, Delivery 5)

In order, each with the owner:
1. `test-upload`, then the owner deletes that file on CurseForge, and we check its download
   link stops working (an archived file that still downloads means the plan goes back to
   review before anything else is uploaded). `deleted <file id>`.
2. The guild is told (what the pack holds, how to opt out). Then a week.
3. `run --first`, with the owner's OK.
4. The owner checks the CurseForge app installs it as a Forever update.
5. `install --at HH:MM` (if not yet), then `enable`.
