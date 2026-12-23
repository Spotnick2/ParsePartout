"""The guild's raid progress in the pack (#165, docs/PROGRESS.md): what counts as a kill, the
teams' pulls, and a failure that never blocks the pack nor publishes something false. Every id,
code and rank is invented; the answers' shapes are those measured on 2026-12-23."""
import copy
import json
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import armory_pack as ap  # noqa: E402
import armory_progress as pr  # noqa: E402
import test_armory_pack as tb  # noqa: E402

DAY, NOW = 86400, tb.NOW
W = {"guild": 900, "region": "us", "server": "normal", "zones": [31, 32],
     "teams": {"orange": 901, "gris": 902}}
T0 = (NOW - 5 * DAY) * 1000                 # a raid night's start, in Warcraft Logs' milliseconds


def fight(boss, at, kill=False, health=50, difficulty=3, length=100):
    return {"encounterID": boss, "startTime": at * 1000, "endTime": (at + length) * 1000, "kill": kill,
            "bossPercentage": 0.01 if kill else health, "difficulty": difficulty}


class Site:
    """Warcraft Logs, as a wcl.Client: what it keeps, it keeps by document and variables."""

    def __init__(self):
        self.parents = {901: 900, 902: 900}
        self.lists = {901: ["o1", "o2"], 902: []}
        self.private = set()
        self.heads = {
            "o1": {"startTime": T0, "endTime": T0 + 9000000, "fights": [
                fight(311, 0, True), fight(321, 500, health=40), fight(321, 900, health=20.126),
                fight(0, 1200), fight(777, 1300, True)]},
            # Another player's log of the same night, its clock a little off, and one more pull.
            "o2": {"startTime": T0 + 3000, "endTime": T0 + 9500000, "fights": [
                fight(321, 500, health=41), fight(321, 2000, health=30)]}}
        self.ranked = {322: 2}              # boss -> the page the guild is on
        self.pages = 3
        self.progress = {"worldRank": {"number": 12, "color": "rare"}, "regionRank": None,
                         "serverRank": {"number": 3, "color": "epic"}}
        self.asked, self.fail = [], None
        self.revision, self.kept = {}, {}

    def data(self, doc, v, ttl=0, cost=1, db_cost=0):
        what = {pr.TEAM: "team", pr.RANKS: "ranks", pr.ZONES: "zones", pr.BOSS: "boss"}.get(doc, "head")
        if (doc, str(v)) in self.kept:
            return self.kept[doc, str(v)]
        self.asked.append((what, v.get("code") or v.get("id"), v.get("page"), ttl))
        if self.fail and self.fail(what, v):
            raise RuntimeError("no points left")
        if what == "head":
            d = {"reportData": {"report": copy.deepcopy(self.heads[v["code"]])}}
            if ttl(d) > 3600:
                self.kept[doc, str(v)] = d
            return d
        if what == "team":
            codes = self.lists[v["id"]]
            return {"guildData": {"guild": {"parentGuild": {"id": self.parents[v["id"]]}}},
                    "reportData": {"reports": {"has_more_pages": v["page"] < len(codes), "data": [
                        {"code": c, "visibility": "private" if c in self.private else "public", "endTime": self.heads[c]["endTime"],
                         "revision": self.revision.get(c, 1)}
                        for c in codes[v["page"] - 1:v["page"]]]}}}
        if what == "zones":
            z = lambda i, b: {"id": i, "difficulties": [{"id": 3}], "encounters": [{"id": x} for x in b]}
            return {"worldData": {"expansions": [{"zones": [z(32, [322, 321, 323]), z(31, [311]), z(99, [777])]}]}}
        if what == "ranks":
            return {"guildData": {"guild": {"zoneRanking": {"progress": self.progress}}}}
        here = self.ranked.get(v["id"]) == v["page"]
        return {"worldData": {"encounter": {"fightRankings": {"hasMorePages": v["page"] < self.pages, "rankings": [
            {"guild": {"id": 5}}, {"guild": None}] + ([{"guild": {"id": 900}}] if here else [])}}}}


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.path = Path(self.tmp.name) / "work" / "progress.json"
        self.site = Site()

    def refresh(self, now=NOW, w=W):
        self.site.asked = []
        return pr.refresh(w, self.path, now, lambda: self.site)

    def got(self):
        return json.loads(self.path.read_text(encoding="utf-8"))["last"]["data"]

    def asked(self, what):
        return [a[1] for a in self.site.asked if a[0] == what]


class Read(Base):
    def test_the_guilds_kills_and_ranks(self):
        text, said = self.refresh()
        self.assertEqual(said, "read: 1/1, 1/3")
        z = self.got()["zones"]
        self.assertEqual(z[0], {"id": 31, "bosses": [311], "killed": [311], "world": [12, "rare"], "server": [3, "epic"]})
        self.assertEqual((z[1]["bosses"], z[1]["killed"]), ([322, 321, 323], [322]),
                         "a kill only the rankings know, in the site's order")
        self.assertEqual(self.asked("boss"), [322, 322, 321, 321, 321, 323, 323, 323],
                         "to the page that has it, else to the last; never a boss a team killed")
        self.assertIn("server = { 3, \"epic\" }", text)
        self.assertNotIn("region", text)

    def test_a_teams_row(self):
        self.refresh()
        teams = self.got()["teams"]
        self.assertEqual(list(teams), ["orange"], "no log: not there, never 0")
        z = teams["orange"]["zones"]
        self.assertEqual(sorted(z), ["31", "32"], "another raid's boss isn't counted")
        self.assertEqual(z["31"], {"reports": 1, "last": T0 // 1000 + 9000, "bosses": {"311": {"kill": T0 // 1000 + 100}}})
        self.assertEqual((z["32"]["reports"], z["32"]["last"]), (2, T0 // 1000 + 9503 - 3))
        self.assertEqual(z["32"]["bosses"], {"321": {"pulls": 3, "best": 20.13, "last": T0 // 1000 + 2103}},
                         "two logs of one pull count once")

    def test_the_fights_are_kept_until_the_report_changes(self):
        self.refresh()
        self.refresh()
        self.assertEqual(self.asked("head"), [])
        self.site.heads["o2"]["fights"], self.site.revision["o2"] = [], 2
        self.refresh()
        self.assertEqual(self.asked("head"), ["o2"])
        self.assertEqual(self.got()["teams"]["orange"]["zones"]["32"]["bosses"]["321"]["pulls"], 2)

    def test_a_log_still_being_uploaded_isnt_kept(self):
        self.site.heads["o2"]["endTime"] = (NOW - 3600) * 1000
        self.refresh()
        self.refresh()
        self.assertEqual(self.asked("head"), ["o2"])

    def test_two_pulls_of_one_log_are_two(self):
        self.site.heads["o1"]["fights"] = [fight(321, 0), fight(321, 50)]
        self.site.lists[901] = ["o1"]
        self.refresh()
        self.assertEqual(self.got()["teams"]["orange"]["zones"]["32"]["bosses"]["321"]["pulls"], 2)

    def test_one_long_pull_doesnt_hide_two(self):
        self.site.heads["o1"]["fights"] = [fight(321, 10, length=10), fight(321, 30, length=10)]
        self.site.heads["o2"]["fights"] = [fight(321, -3, length=60)]
        self.refresh()
        self.assertEqual(self.got()["teams"]["orange"]["zones"]["32"]["bosses"]["321"]["pulls"], 2)

    def test_the_first_kill_counts(self):
        self.site.heads["o2"]["fights"] = [fight(311, -4000, True)]
        self.refresh()
        self.assertEqual(self.got()["teams"]["orange"]["zones"]["31"]["bosses"]["311"]["kill"], T0 // 1000 + 3 - 3900)

    def test_a_private_report_and_another_difficulty_dont_count(self):
        self.site.private = {"o1"}
        self.site.heads["o2"]["fights"].append(fight(323, 4000, True, difficulty=4))
        self.refresh()
        self.assertEqual(self.asked("head"), ["o2"], "a private one isn't even read")
        self.assertEqual(self.got()["zones"][0]["killed"], [])
        self.assertNotIn("323", self.got()["teams"]["orange"]["zones"]["32"]["bosses"])

    def test_the_lists_come_first_and_never_from_the_cache(self):
        self.refresh()
        self.assertEqual([a[:3] for a in self.site.asked[:3]], [("team", 901, 1), ("team", 901, 2), ("team", 902, 1)])
        self.assertEqual({a[3] for a in self.site.asked if a[0] == "team"}, {0})

    def test_a_kill_is_kept_and_not_asked_again(self):
        self.refresh()
        self.site.ranked, self.site.lists[901] = {}, []     # the logs are gone
        self.refresh(NOW + DAY)
        self.assertEqual([z["killed"] for z in self.got()["zones"]], [[311], [322]])
        self.assertNotIn(322, self.asked("boss"))
        self.assertEqual(self.got()["teams"], {}, "the team's row follows its logs")

    def test_kills_outlive_a_raid_taken_out_of_the_configuration(self):
        self.refresh()
        self.refresh(w=dict(W, zones=[31]))
        self.site.ranked = {}
        self.refresh()
        self.assertEqual(self.got()["zones"][1]["killed"], [322])

    def test_another_guilds_kills_arent_ours(self):
        self.refresh()
        self.site.ranked, self.site.lists, self.site.parents = {}, {901: [], 902: []}, {901: 990, 902: 990}
        self.refresh(w=dict(W, guild=990))
        self.assertEqual([z["killed"] for z in self.got()["zones"]], [[], []])


class Malformed(Base):
    def none(self):
        text, said = self.refresh()
        self.assertIsNone(text)
        self.assertTrue(said.startswith("none"), said)
        self.assertFalse(self.path.exists(), "and nothing is kept of it")

    def test_a_team_of_another_guild(self):
        self.site.parents[902] = 77
        self.none()

    def test_a_kill_that_isnt_true(self):
        for bad in ("false", 1, None):
            with self.subTest(bad):
                self.site.heads["o1"]["fights"][1]["kill"] = bad
                self.none()

    def test_missing_fields(self):
        whole = copy.deepcopy(self.site.heads)
        for spoil in (lambda s: s.heads["o1"].pop("fights"),
                      lambda s: s.heads["o1"]["fights"][1].pop("bossPercentage"),
                      lambda s: s.heads["o1"]["fights"][1].update(bossPercentage=250),
                      lambda s: s.heads["o1"]["fights"][1].update(startTime=float("inf")),
                      lambda s: s.progress["worldRank"].update(number="12"),
                      lambda s: s.progress["worldRank"].update(color='"}'),
                      lambda s: s.progress.pop("worldRank"),
                      lambda s: s.progress.update(worldRank=False),
                      lambda s: setattr(s, "progress", {}), lambda s: setattr(s, "progress", False)):
            self.site = Site()
            self.site.heads = copy.deepcopy(whole)
            spoil(self.site)
            self.none()
            if self.site.heads != whole:
                self.assertNotIn("'o1'", str(list(self.site.kept)), "nor kept by the tool")

    def test_a_ranking_without_its_last_page_flag(self):
        real = self.site.data

        def data(doc, v, *a):
            d = real(doc, v, *a)
            if doc == pr.BOSS:
                d["worldData"]["encounter"]["fightRankings"].pop("hasMorePages")
            return d
        self.site.data = data
        self.site.ranked = {}
        self.none()

    def test_a_ranking_row_without_its_guild(self):
        real = self.site.data

        def data(doc, v, *a):
            d = real(doc, v, *a)
            if doc == pr.BOSS:
                d["worldData"]["encounter"]["fightRankings"]["rankings"][-1].pop("guild")
            return d
        self.site.data = data
        self.none()

    def test_a_guild_with_no_rank_yet(self):
        self.site.progress = None
        text, _ = self.refresh()
        self.assertIn("{ id = 31, bosses = { 311 }, killed = { [311] = true } }", text)


class Fallback(Base):
    def setUp(self):
        super().setUp()
        self.first, _ = self.refresh()
        self.site.fail = lambda what, v: what == "ranks"

    def test_the_last_whole_read_with_its_own_date(self):
        text, said = self.refresh(NOW + 3 * DAY)
        self.assertEqual(text, self.first)
        self.assertIn("at = %d," % NOW, text)
        self.assertIn("from 3 day(s) ago (RuntimeError", said)
        self.assertEqual(self.got()["at"], NOW, "a failed read keeps nothing")

    def test_fourteen_days(self):
        self.assertIsNotNone(self.refresh(NOW + 14 * DAY)[0])
        self.assertIsNone(self.refresh(NOW + 14 * DAY + 1)[0])

    def test_not_for_another_configuration(self):
        text, said = self.refresh(w=dict(W, teams={"orange": 902, "gris": 901}))
        self.assertIsNone(text)
        self.assertIn("another configuration", said)

    def test_never_with_a_report_withdrawn_since(self):
        self.site.private = {"o2"}
        text, said = self.refresh()
        self.assertIsNone(text)
        self.assertIn("withdrawn", said)
        # Even when the read stops at the next team's list.
        self.setUp()
        self.site.private = {"o2"}
        self.site.fail = lambda what, v: what == "team" and v["id"] == 902
        self.assertIsNone(self.refresh()[0])
        # Nor the day after, when no list can be read at all.
        self.site.fail = lambda what, v: True
        self.assertIsNone(self.refresh()[0])
        self.assertEqual(json.loads(self.path.read_text())["kills"], {"us/normal/900": [311, 322]}, "the kills stay")

    def test_nor_under_another_configuration(self):
        self.site.private = {"o2"}
        self.assertIsNone(self.refresh(w=dict(W, zones=[31], teams={"ambre": 901}))[0])
        self.site.fail = lambda what, v: True
        self.assertIsNone(self.refresh()[0], "back to the first one, the site down")

    def test_a_new_report_is_no_reason_to_drop_it(self):
        self.site.lists[902] = ["o1"]
        self.assertEqual(self.refresh()[0], self.first)

    def test_an_unreadable_state(self):
        for bad in ("{", "[]", '{"kills": 3}', '{"last": {"config": %s}}' % json.dumps(W)):
            with self.subTest(bad):
                self.path.write_text(bad, encoding="utf-8")
                self.assertIsNone(self.refresh()[0])

    def test_a_saved_value_that_isnt_a_number(self):
        s = json.loads(self.path.read_text(encoding="utf-8"))
        s["last"]["data"]["zones"][0]["id"] = "os.exit()"
        self.path.write_text(json.dumps(s), encoding="utf-8")
        self.assertIsNone(self.refresh()[0])
        s["last"]["data"]["zones"][0]["id"] = 31
        s["last"]["data"]["teams"]["orange"]["zones"]["32"]["bosses"]["321"]["best"] = float("nan")
        self.path.write_text(json.dumps(s), encoding="utf-8")
        self.assertIsNone(self.refresh()[0])

    def test_what_cant_be_saved_isnt_published(self):
        self.site.fail = None
        self.site.ranked[323] = 1
        with mock.patch.object(pr.os, "replace", side_effect=PermissionError):
            text, said = self.refresh(NOW + DAY)
        self.assertEqual(text, self.first)
        self.assertIn("PermissionError", said)


class Deadline(unittest.TestCase):
    def test_nothing_is_sent_past_it(self):
        t, sent = [0], []
        send = pr.limited(lambda *a: sent.append(a) or "ok", 300, lambda: t[0])
        self.assertEqual(send("u", {}, b""), "ok")
        t[0] = 300
        with self.assertRaises(pr.ProgressError):
            send("u", {}, b"")
        self.assertEqual(len(sent), 1)

    def test_the_shared_tool_goes_through_it(self):
        # A stand-in for wcl.py: CI has no References folder.
        wcl = mock.Mock(http="its transport")
        with mock.patch.dict(sys.modules, wcl=wcl), \
                mock.patch.object(pr, "limited", side_effect=lambda t, s: ("limited", t, s)):
            pr.shared_client()
        wcl.Client.assert_called_once_with(budget=200, transport=("limited", "its transport", 300))


class InThePack(tb.Base):
    def pack(self, text, said="read", now=NOW):
        with mock.patch.object(pr, "refresh", return_value=(text, said)), \
                mock.patch.object(ap, "locate", return_value=Path(pr.__file__)):
            return self.build(cfg=tb.config(warcraft_logs=W), now=now)

    def text(self, at=NOW):
        site = Site()
        r = pr.Reader(site, pr.config_of(W), [], at)
        return pr.lua_text(r.read())

    def names(self, b):
        with zipfile.ZipFile(b["zip"]) as z:
            return {n.split("/", 1)[1] for n in z.namelist()}, z.read("ParsePartout_Armory/ParsePartout_Armory.toc").decode()

    def test_with_it(self):
        lua = tb.lua_or_skip(self)
        b = self.pack(self.text())
        names, toc = self.names(b)
        self.assertIn("Progress.lua", names)
        self.assertLess(toc.index("Data.lua"), toc.index("Progress.lua"))
        c = ap.pack_check(b["zip"], tb.GUILD, lua)
        self.assertEqual((c["fails"], c["progress"]), ([], "1"))
        self.assertIn(("raid progress", "ok", "read"), ap.checks(b, None, lua))

    def test_what_lua_reads(self):
        lua = tb.lua_or_skip(self)
        with tempfile.TemporaryDirectory() as d:
            f = Path(d) / "p.lua"
            f.write_text("ParsePartoutArmoryData = {}\n" + self.text() + '''
local p = ParsePartoutArmoryData.progress
local z, o = p.zones[2], p.teams.orange.zones[32]
print(p.at, z.id, #z.bosses, tostring(z.killed[322]), tostring(z.killed[321]), z.world[1], z.world[2], tostring(z.region),
    o.reports, o.bosses[321].pulls, o.bosses[321].best, tostring(p.teams.gris), p.teams.orange.zones[31].bosses[311].kill)
''', encoding="utf-8")
            out = subprocess.run([lua, str(f)], capture_output=True, text=True)
        self.assertEqual(out.stdout.split(), [str(NOW), "32", "3", "true", "nil", "12", "rare", "nil", "2", "3", "20.13",
                                              "nil", str(T0 // 1000 + 100)], out.stderr)

    def test_without_it_the_pack_is_whole(self):
        lua = tb.lua_or_skip(self)
        b = self.pack(None, "none (GaveUp: no points)")
        names, toc = self.names(b)
        self.assertNotIn("Progress.lua", names)
        self.assertNotIn("Progress.lua", toc)
        results = ap.checks(b, None, lua)
        self.assertIn(("raid progress", "skip", "none (GaveUp: no points)"), results)
        self.assertEqual([r for r in results if r[0] in ("pack loads", "progress loads") and r[1] == "FAIL"], [])

    def test_not_configured_nothing_is_asked_or_said(self):
        with mock.patch.object(pr, "refresh", side_effect=AssertionError):
            b = self.build()
        self.assertEqual((b["progress"], b["progress_said"]), (False, None))
        self.assertNotIn("raid progress", [r[0] for r in ap.checks(b, None)])

    def test_the_tool_missing_doesnt_stop_the_pack(self):
        with mock.patch.object(ap, "locate", side_effect=ap.BuildError("can't find wcl.py")):
            b = self.build(cfg=tb.config(warcraft_logs=W))
        self.assertIn("can't find wcl.py", b["progress_said"])

    def test_our_own_module_missing_doesnt_stop_the_pack(self):
        with mock.patch.dict(sys.modules, armory_progress=None):
            b = self.build(cfg=tb.config(warcraft_logs=W))
        self.assertTrue(b["progress_said"].startswith("none (ModuleNotFoundError"), b["progress_said"])

    def test_the_tool_missing_the_last_read_still_serves(self):
        text, _ = pr.refresh(W, self.work / "progress.json", NOW - DAY, Site)
        with mock.patch.object(ap, "locate", side_effect=ap.BuildError("can't find wcl.py")):
            b = self.build(cfg=tb.config(warcraft_logs=W))
        self.assertEqual((b["folder"] / "Progress.lua").read_text(encoding="utf-8"), text)
        self.assertIn("from 1 day(s) ago", b["progress_said"])

    def test_a_new_date_alone_isnt_a_change(self):
        a = self.pack(self.text(NOW))["hash"]
        self.assertEqual(self.pack(self.text(NOW + DAY))["hash"], a)
        self.assertNotEqual(self.pack(self.text().replace("[322] = true", "[323] = true"))["hash"], a)

    def test_a_malformed_file_fails_the_check(self):
        lua = tb.lua_or_skip(self)
        b = self.pack(self.text().replace("zones = {\n        { id", "zones = {\n        { idd", 1))
        self.assertIn("a malformed raid", " ".join(ap.pack_check(b["zip"], tb.GUILD, lua)["fails"]))

    def test_a_file_that_sets_nothing_fails_the_check(self):
        lua = tb.lua_or_skip(self)
        self.assertIn("progress loads", [r[0] for r in ap.checks(self.pack("local x = 1\n"), None, lua) if r[1] == "FAIL"])

    def test_a_team_key_lua_reserves(self):
        site = Site()
        text = pr.lua_text(pr.Reader(site, pr.config_of(dict(W, teams={"end": 901})), [], NOW).read())
        c = ap.pack_check(self.pack(text)["zip"], tb.GUILD, tb.lua_or_skip(self))
        self.assertEqual((c["fails"], c["progress"]), ([], "1"))

    def test_the_repos_configuration(self):
        w = pr.config_of(ap.load_config()["warcraft_logs"])
        self.assertEqual(sorted(w["teams"]), ["bleu", "gris", "mauve", "noir", "orange"], "no Rouge (#159)")
        for bad in ({}, dict(W, zones=[]), dict(W, teams={"a b": 1}), dict(W, guild="900")):
            with self.subTest(bad), self.assertRaises(pr.ProgressError):
                pr.config_of(bad)


if __name__ == "__main__":
    unittest.main()
