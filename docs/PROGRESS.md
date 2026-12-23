# The guild's raid progress, from Warcraft Logs (#165)

Asked by the owner on 2026-12-16, started on 2026-12-23. The data's plan was reviewed with Codex. Two
deliveries:

1. **The data, in the Armory pack** (this plan). Nothing shows in game yet.
2. **The view**, a tab beside Annuaire and Aperçu (#294), once #294 has merged. Planned then.

The data ships first, so that every installed pack has it the day the view is released. The owner's
call (2026-12-16): these are the guild's own public results, credited and linked. Members' own parses
are #166, not here.

## Measured (2026-12-23, the owner's API client, read only)

- The guild is 835737 on us/normal. Its teams on Warcraft Logs: Bleu, Gris, Mauve, Noir, Orange and
  Rouge. **There is no Vert.** Only Gris (4 reports) and Orange (6) have reports.
- **`guild(id).zoneRanking(zoneId).progress`** gives the world, region and server rank, each a number and
  a colour name. A team's is null.
- **A team's reports** (`reports(guildID: <team>)`) aren't in the guild's own list, which is empty. Their
  fights give kills, pulls and the boss's health at the end. About 1 point a report.
- **The teams' reports don't hold every kill.** They add up to 10 of Hyjal's 13 bosses; the guild has 12.
  The other two are in a public report uploaded with no guild, which Warcraft Logs credits to the guild
  from who was in the raid. So the guild's count comes from the rankings, and a team's row says only what
  was logged under the team.
- **`encounter(id).fightRankings(serverRegion, serverSlug, metric: progress, page)`**: 50 guilds a page, 1
  point a page, `hasMorePages`. Found means killed. A boss nobody of ours killed is read to its last page
  (8 pages today).
- Every kill so far is at difficulty 3 (Normal), the only one these raids have.

## The rules

- **A boss is killed** for the guild when a team's report has the kill, or the rankings list the guild. Once
  killed it stays killed, by guild, server and boss, whatever happens to the report, the teams or the zones:
  it's kept in the work folder and not asked again. So a day costs the teams' lists, the new reports, the
  ranks, and the pages of the bosses left: about 40 points today, of 3,000 an hour.
- **Everything read is checked before it's used:** each team is a team of the guild, a kill is a literal
  `true`, on a boss of the zone, at a difficulty the zone has, each field is there and of its type, a number is finite. Anything
  else fails the read. An empty list is empty only when the field says so.
- **Unknown is never "not killed".** The data is replaced only by a whole read. A boss not found in a whole
  read is "no kill as of `at`": the view always shows that date. (The guild could slip across a page while it's
  read; the next day finds it.)
- **A failure never blocks the pack.** One boundary around the whole part, its import, its state file and its
  text included, catches any exception: the last whole read is used, else there is no `Progress.lua` nor its
  TOC line. It's said in the log and in the checks, as a skip.
- **The last whole read is used** only when the configuration is the same, when it's no more than 14 days
  old, and when no report it counts has gone from a list read since. 14 days, and the renewal's 14: what is
  hosted is never past the 30 days. The view checks `at` itself, not `built`.
- **Five minutes at most.** The transport given to `wcl.py` refuses to send past it, retries included, so a
  slow site costs about six minutes of the task's thirty.
- **A report withdrawn** (deleted, private) leaves the teams' data at the next run that can read the lists. The
  lists are asked each time, never from the cache, and read before any fight. If the rest then fails, the last
  whole read is deleted, so a later failure can't bring the report back. Only the fights are cached, by the
  report's revision and end time, and only once checked: a report edited since is read again.
- **A team, per raid:** its reports, the last one's date, and per boss the first kill's time, or the pulls,
  the lowest boss health and the last pull's time. Two people's logs of one night count once: pulls of the
  same boss, from two reports, that overlap in time are one pull. (Two groups of one team on the same boss at
  the same minute would count once: an estimate.) Pulls in one report are always distinct.
  A team or a raid with no report isn't there: the view says « Aucun log », never 0/13.
- **Every page of a team's list is read.** The fights stay cached 30 days, so a first read too large for one
  day's points goes on the next day from where it stopped.
- **Teams** are matched by id in the configuration, never by name. Rouge is left out (merged into Vert, #159).
- **No player's name or id**, no report code in the pack: bosses, ranks, dates and counts.

## The pack

`Progress.lua`, after `Data.lua` in the TOC, left out with its line when there is no data, as `Talents.lua`.
Format 1 stays: an older Parse Partout ignores the key.

```lua
if type(ParsePartoutArmoryData) ~= "table" then return end
ParsePartoutArmoryData.progress = {
    rev = 1,
    at = 1798055399,                         -- when Warcraft Logs was read
    guild = 835737,                          -- for the link to the guild's page
    zones = {
        { id = 3002, bosses = { 3337, ... },  -- in Warcraft Logs' order
          killed = { [3337] = true, ... },
          world = { 3039, "uncommon" }, region = { ... }, server = { ... } },   -- each may be absent
    },
    teams = {
        ["orange"] = { id = 835750, zones = {
            [3003] = { reports = 2, last = 1797992460, bosses = {
                [3491] = { kill = 1797470000 },
                [3490] = { pulls = 9, best = 21.03, last = 1797992000 } } } } },
    },
}
```

`at` doesn't count in the content hash, as `built` doesn't: the same progress isn't a reason to upload.
Boss names aren't in it: the view takes them from the client's tables, in both languages.

## The builder

- `Tools/armory_progress.py`: the reading, the rules and the text, given a client. `armory_pack.py` calls it
  when the configuration has `warcraft_logs` (`guild`, `region`, `server`, `zones`, `teams`: key to id).
- The shared `wcl.py` is the only way in (its cache, its points, its key). `install` copies both into `app\`.
- The state is one file, `progress.json`, in the work folder, written whole or not at all, and before the
  pack uses what it holds: the kills, and the last whole read with its configuration and its reports' codes.
- `_LUA_CHECK` checks that the file loads and its shape. What is written was checked in Python first, value by
  value, a saved read too.
- The budget of a run is 200 points, and wcl.py leaves 500 to the key's other users.
- The pack's README says what it now holds, and credits and links Warcraft Logs, French first.

## Tests

Invented ids only. A whole read; the teams' overlap; a private report; the rankings adding a kill; a boss
read to its last page; kept kills not asked again; each failure keeping the last read and its date; 30 days;
the hash without `at`; the TOC with and without the file; a malformed file refused; `install`'s copy.

## Not here

Speed, realm rank per boss, players, the view, and a link to a report.
