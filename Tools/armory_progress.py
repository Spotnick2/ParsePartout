"""The guild's raid progress from Warcraft Logs, for the Armory pack (#165, docs/PROGRESS.md).

armory_pack.py calls refresh() when its configuration has `warcraft_logs`; the shared wcl.py is
the only way to the site. The guild's kills come from its teams' reports and the realm's
rankings, a team's row from that team's own public reports. No player and no report code goes in
the pack; the codes stay in the work folder's progress.json.
"""
import json
import math
import os
import re
import time
from pathlib import Path

REV = 1
BUDGET = 200                    # points a run
SECONDS = 5 * 60                # nothing is sent past it
KEEP = 14 * 86400               # the last whole read serves this long; with the renewal's 14 days, under 30
SETTLED = 6 * 3600              # a log that ended longer ago isn't being uploaded any more (wcl.py's rule)
PAGES = 100                     # of one list or one boss: a stop for an answer that never ends

TEAM = """query($id: Int, $page: Int) {
 guildData { guild(id: $id) { parentGuild { id } } }
 reportData { reports(guildID: $id, limit: 100, page: $page) { has_more_pages
  data { code visibility revision endTime } } } }"""
FIGHTS = """query($code: String) { reportData { report(code: $code) { startTime endTime
 fights(killType: Encounters) { encounterID difficulty kill bossPercentage startTime endTime } } } }"""
RANKS = """query($id: Int, $zone: Int) { guildData { guild(id: $id) { zoneRanking(zoneId: $zone) {
 progress { worldRank { number color } regionRank { number color } serverRank { number color } } } } } }"""
ZONES = """{ worldData { expansions { zones { id difficulties { id } encounters { id } } } } }"""
BOSS = """query($id: Int, $region: String, $server: String, $page: Int) { worldData { encounter(id: $id) {
 fightRankings(serverRegion: $region, serverSlug: $server, metric: progress, page: $page) } } }"""


class ProgressError(Exception):
    """The read can't be used: an answer of another shape, or no time left."""


def need(v, kind, what):
    """v, when it is a kind (bool is never a number)."""
    kinds = kind if isinstance(kind, tuple) else (kind,)
    if not isinstance(v, kinds) or (isinstance(v, bool) and bool not in kinds) \
            or (isinstance(v, float) and not math.isfinite(v)):
        raise ProgressError("Warcraft Logs: %s isn't as expected" % what)
    return v


def field(d, key, kind):
    return need(need(d, dict, "the parent of %s" % key).get(key), kind, key)


NUMBER = (int, float)


def config_of(config):
    """The configuration's warcraft_logs, checked."""
    w = need(config, dict, "the configuration's warcraft_logs")
    out = {"guild": field(w, "guild", int), "region": field(w, "region", str), "server": field(w, "server", str),
           "zones": [need(z, int, "a zone") for z in field(w, "zones", list)],
           "teams": {k: need(v, int, "a team") for k, v in field(w, "teams", dict).items()}}
    if any(not re.fullmatch(r"[a-z]+", k) for k in out["teams"]) or not out["zones"]:
        raise ProgressError("the configuration's warcraft_logs has no zone, or a team key isn't a word")
    return out


def limited(transport, seconds, clock=time.monotonic):
    """The transport, refusing to send once the time is over: each retry comes here too."""
    end = clock() + seconds

    def send(*a):
        if clock() >= end:
            raise ProgressError("Warcraft Logs: over %d minutes" % (seconds // 60))
        return transport(*a)
    return send


class Reader:
    """One whole read. client: a wcl.Client."""

    def __init__(self, client, config, kills, now):
        self.c, self.w, self.now = client, config, now
        self.kills = set(kills)             # the guild's, kept from before
        self.lists = {}                     # team key -> its public reports, {code: its version}, as each is read

    def team_list(self, key):
        """A team's public reports, from the site, never the cache (a withdrawal shows today)."""
        tid, codes = self.w["teams"][key], {}
        for page in range(1, PAGES + 1):
            d = self.c.data(TEAM, {"id": tid, "page": page}, 0, 2, 1)
            guild = field(field(d, "guildData", dict), "guild", dict)
            if field(field(guild, "parentGuild", dict), "id", int) != self.w["guild"]:
                raise ProgressError("Warcraft Logs: %d isn't a team of the guild" % tid)
            r = field(field(d, "reportData", dict), "reports", dict)
            for x in field(r, "data", list):
                if field(x, "visibility", str) == "public":
                    codes[field(x, "code", str)] = "%d %d" % (field(x, "revision", int), field(x, "endTime", NUMBER))
            if not field(r, "has_more_pages", bool):
                self.lists[key] = codes
                return
        raise ProgressError("Warcraft Logs: a team's list never ends")

    def zones(self):
        """[(zone, its bosses in order, its difficulties)], the configuration's."""
        d = self.c.data(ZONES, {}, 7 * 86400)
        found = {}
        for x in field(field(d, "worldData", dict), "expansions", list):
            for z in field(x, "zones", list):
                found[field(z, "id", int)] = z
        out = []
        for zid in self.w["zones"]:
            z = need(found.get(zid), dict, "zone %d" % zid)
            bosses = [field(e, "id", int) for e in field(z, "encounters", list)]
            if not bosses:
                raise ProgressError("Warcraft Logs: zone %d has no boss" % zid)
            out.append((zid, bosses, {field(x, "id", int) for x in field(z, "difficulties", list)}))
        return out

    def report(self, code, version):
        """(start, end, fights): the fights from the cache only while the list gives the same
        version, and cached only once checked (the lifetime is asked before the answer is kept)."""
        def checked(d):
            r = field(field(d, "reportData", dict), "report", dict)
            fights = []
            for f in field(r, "fights", list):
                kill = field(f, "kill", bool)
                health = 0 if kill else field(f, "bossPercentage", NUMBER)
                if not 0 <= health <= 100:
                    raise ProgressError("Warcraft Logs: a boss at %s %%" % health)
                fights.append((field(f, "encounterID", int), field(f, "difficulty", int), kill, health,
                               field(f, "startTime", NUMBER), field(f, "endTime", NUMBER)))
            return field(r, "startTime", NUMBER), field(r, "endTime", NUMBER), fights

        def lifetime(d):
            return 30 * 86400 if self.now - checked(d)[1] / 1000 > SETTLED else 300
        return checked(self.c.data("%s\n# %s" % (FIGHTS, version), {"code": code}, lifetime, 2, 1))

    def team(self, key, zones):
        """{zone: {"reports", "last", "bosses": {boss: {"kill"} or {"pulls", "best", "last"}}}}"""
        where = {b: (zid, diffs) for zid, bosses, diffs in zones for b in bosses}
        pulls, out = {}, {}                 # boss -> [(start, end, report, kill, health)]
        for code, version in sorted(self.lists[key].items()):
            start, end, fights = self.report(code, version)
            seen = set()
            for boss, difficulty, kill, health, began, ended in fights:
                zid, diffs = where.get(boss, (None, ()))
                if difficulty in diffs:
                    pulls.setdefault(boss, []).append((start + began, start + ended, code, kill, health))
                    seen.add(zid)
            for zid in seen:
                z = out.setdefault(zid, {"reports": 0, "last": 0, "bosses": {}})
                z["reports"] += 1
                z["last"] = max(z["last"], int(end / 1000))
        for boss, all_ in pulls.items():
            kills = [p for p in all_ if p[3]]
            if kills:
                self.kills.add(boss)
                entry = {"kill": int(min(p[1] for p in kills) / 1000)}
            else:
                once = []                   # each pull, {report: its interval}: two people's logs of
                for p in sorted(all_):      # one pull are one, two pulls of one log never are
                    for q in once:
                        if p[2] not in q and any(p[0] < o[1] and o[0] < p[1] for o in q.values()):
                            q[p[2]] = p
                            break
                    else:
                        once.append({p[2]: p})
                entry = {"pulls": len(once), "best": round(min(p[4] for p in all_), 2),
                         "last": int(max(p[1] for p in all_) / 1000)}
            out[where[boss][0]]["bosses"][boss] = entry
        return out

    def ranked(self, boss):
        """Whether the realm's ranking of a boss lists the guild: read to its last page."""
        for page in range(1, PAGES + 1):
            d = self.c.data(BOSS, {"id": boss, "region": self.w["region"], "server": self.w["server"],
                                   "page": page}, 3600, 2, 2)
            r = field(field(field(d, "worldData", dict), "encounter", dict), "fightRankings", dict)
            for row in field(r, "rankings", list):
                if "guild" not in need(row, dict, "a ranking"):
                    raise ProgressError("Warcraft Logs: a ranking with no guild field")
                guild = row["guild"]        # null: a group that is no guild's
                if guild is not None and field(guild, "id", int) == self.w["guild"]:
                    return True
            if not field(r, "hasMorePages", bool):
                return False
        raise ProgressError("Warcraft Logs: a ranking never ends")

    def ranks(self, zid):
        """{"world": [number, colour], ...}: the ones the guild has."""
        d = self.c.data(RANKS, {"id": self.w["guild"], "zone": zid}, 3600, 2)
        z = field(field(field(d, "guildData", dict), "guild", dict), "zoneRanking", dict)
        if "progress" not in z:
            raise ProgressError("Warcraft Logs: no progress field")
        if z["progress"] is None:           # not ranked in this raid
            return {}
        out, p = {}, need(z["progress"], dict, "progress")
        for name in ("world", "region", "server"):
            if name + "Rank" not in p:
                raise ProgressError("Warcraft Logs: no %sRank field" % name)
            r = p[name + "Rank"]
            if r is not None:
                out[name] = [field(r, "number", int), field(r, "color", str)]
        return out

    def read(self):
        for key in self.w["teams"]:         # every list first: what was withdrawn is known early
            self.team_list(key)
        zones = self.zones()
        teams = {key: {"id": tid, "zones": self.team(key, zones)} for key, tid in self.w["teams"].items()}
        teams = {key: t for key, t in teams.items() if t["zones"]}      # no log: not there, never 0
        out = []
        for zid, bosses, _ in zones:
            for b in bosses:
                if b not in self.kills and self.ranked(b):
                    self.kills.add(b)
            out.append(dict({"id": zid, "bosses": bosses, "killed": [b for b in bosses if b in self.kills]},
                            **self.ranks(zid)))
        return {"at": self.now, "guild": self.w["guild"], "zones": out, "teams": teams}


# --------------------------------------------------------------------------- the text

def lua_text(p):
    """Progress.lua's text. Every value is checked here, a saved read's too: what isn't a number
    or a plain word raises, so the file always loads. Fixed order: the same data, the same bytes."""
    def n(v):
        return "%d" % need(v, int, "a number")

    def ranks(z):
        out = []
        for name in ("world", "region", "server"):
            if name in z:
                number, color = need(z[name], list, "a rank")
                if not re.fullmatch(r"[a-z]+", need(color, str, "a colour")):
                    raise ProgressError("Warcraft Logs: a colour that isn't a word")
                out.append('%s = { %s, "%s" }' % (name, n(number), color))
        return out

    out = ["-- Parse Partout Armurerie: the guild's raid progress, from Warcraft Logs",
           "-- (https://forever.warcraftlogs.com). Generated by Tools/armory_progress.py: never edit it.",
           'if type(ParsePartoutArmoryData) ~= "table" then return end',
           "ParsePartoutArmoryData.progress = {",
           "    rev = %d," % REV,
           "    at = %s," % n(p["at"]),
           "    guild = %s," % n(p["guild"]),
           "    zones = {"]
    for z in p["zones"]:
        out.append("        { %s }," % ", ".join(
            ["id = " + n(z["id"]), "bosses = { %s }" % ", ".join(map(n, z["bosses"])),
             "killed = { %s }" % ", ".join("[%s] = true" % n(b) for b in z["killed"])] + ranks(z)))
    out += ["    },", "    teams = {"]
    for key in sorted(p["teams"]):
        if not re.fullmatch(r"[a-z]+", key):
            raise ProgressError("a team key that isn't a word")
        t = p["teams"][key]
        out.append('        ["%s"] = { id = %s, zones = {' % (key, n(t["id"])))
        for zid, z in sorted((int(k), v) for k, v in t["zones"].items()):
            bosses = []
            for boss, b in sorted((int(k), v) for k, v in z["bosses"].items()):
                bosses.append("[%d] = { kill = %s }" % (boss, n(b["kill"])) if "kill" in b else
                              "[%d] = { pulls = %s, best = %.2f, last = %s }"
                              % (boss, n(b["pulls"]), need(b["best"], NUMBER, "a health"), n(b["last"])))
            out.append("            [%d] = { reports = %s, last = %s, bosses = { %s } },"
                       % (zid, n(z["reports"]), n(z["last"]), ", ".join(bosses)))
        out.append("        } },")
    return "\n".join(out + ["    },", "}", ""])


# --------------------------------------------------------------------------- the state

def load_state(path):
    try:
        s = json.loads(Path(path).read_text(encoding="utf-8"))
    except FileNotFoundError:
        return {}
    return need(s, dict, "progress.json")


def save_state(path, state):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_text(json.dumps(state, indent=1, sort_keys=True), encoding="utf-8")
    os.replace(tmp, path)


def shared_client():
    """The shared tool's client, under this run's points and time."""
    import wcl
    return wcl.Client(budget=BUDGET, transport=limited(wcl.http, SECONDS))


def refresh(config, path, now, client=shared_client):
    """(Progress.lua's text or None, one line for the log and the checks). Never raises: whatever
    fails, the last whole read serves while it may, else the pack ships without."""
    state, reader, w = {}, None, None
    try:
        w = config_of(config)
        state = load_state(path)
        home = "%s/%s/%d" % (w["region"], w["server"], w["guild"])
        kills = need(state.get("kills", {}), dict, "progress.json's kills")
        reader = Reader(client(), w, kills.get(home, []), now)
        got = reader.read()
        text = lua_text(got)
        kept = dict(kills, **{home: sorted(reader.kills)})
        save_state(path, {"kills": kept, "last": {"config": w, "codes": {str(w["teams"][k]): sorted(v) for k, v in reader.lists.items()}, "data": got}})
        return text, "read: %s" % ", ".join("%d/%d" % (len(z["killed"]), len(z["bosses"])) for z in got["zones"])
    except Exception as e:                  # the pack ships whatever happens here
        why = "%s: %s" % (type(e).__name__, str(e)[:200])
    try:
        last = state.get("last")
        if not last:
            return None, "none (%s)" % why
        if any(set(last["codes"].get(str(w["teams"][k]), ())) - set(codes) for k, codes in (reader.lists if reader else {}).items()):
            save_state(path, dict(state, last=None))        # forgotten for good: the next run may read no list
            return None, "none: a report of the last read was withdrawn (%s)" % why
        if last["config"] != w:
            return None, "none: the last read is another configuration's (%s)" % why
        age = now - last["data"]["at"]
        if age > KEEP:
            return None, "none: the last read is %d days old (%s)" % (age // 86400, why)
        return lua_text(last["data"]), "from %d day(s) ago (%s)" % (age // 86400, why)
    except Exception as e:
        return None, "none: the last read is unreadable, %s (%s)" % (type(e).__name__, why)
