"""Tests for the publishing half of Tools/armory_pack.py (#36, docs/ARMORY.md section 3):
run and the upload, versions, the lock, status and deleted, remove, install, enable, the
test upload. Every id here is invented (the fixture rule); CurseForge and the scheduled task
are fakes. Run:
    python -m unittest discover -s Tools/tests
"""
import email.parser
import email.policy
import importlib.util
import io
import json
import os
import subprocess
import sys
import threading
import time
import unittest
import zipfile
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import armory_pack as ap  # noqa: E402
import test_armory_pack as tb  # noqa: E402  (a module: its tests aren't collected twice)

TOKEN = "0a1b2c3d-4e5f-6789-abcd-ef0123456789"
DAY = 86400


def cfg(**kw):
    c = tb.config(curseforge_project=777001, curseforge_game_version=17053,
                  curseforge_requires={"slug": "parse-partout", "project": 1787925})
    c.update(kw)
    return c


class FakeCurseForge:
    """Records each request; answers from a list (status, body) or raises."""

    def __init__(self, *answers):
        self.answers = list(answers) or [(200, b'{"id": 5550001}')]
        self.calls = []

    def __call__(self, method, url, headers, data=None):
        self.calls.append({"method": method, "url": url, "headers": headers, "data": data})
        a = self.answers.pop(0) if len(self.answers) > 1 else self.answers[0]
        if isinstance(a, Exception):
            raise a
        return a

    def parts(self, i=-1):
        """The multipart's parts: {name: (filename, bytes)}."""
        c = self.calls[i]
        raw = b"Content-Type: " + c["headers"]["Content-Type"].encode() + b"\r\n\r\n" + c["data"]
        msg = email.parser.BytesParser(policy=email.policy.default).parsebytes(raw)
        return {p.get_param("name", header="content-disposition"): (p.get_filename(), p.get_content())
                for p in msg.iter_parts()}

    def meta(self, i=-1):
        m = self.parts(i)["metadata"][1]
        return json.loads(m if isinstance(m, str) else m.decode("utf-8"))


class PurgingArmory(tb.FakeArmory):
    def __init__(self, tmp):
        super().__init__(tmp)
        self.purged = []

    def purge(self, cid):
        self.purged.append(cid)
        return {"api": 3, "media": 1}


class FakeTasks:
    def __init__(self, state=None):
        self.current = state
        self.registered = []
        self.enabled = 0

    def state(self):
        return self.current

    def register(self, app, python, at, enabled):
        self.registered.append({"app": app, "python": python, "at": at, "enabled": enabled})
        self.current = {"state": "Ready" if enabled else "Disabled"}

    def enable(self):
        self.enabled += 1
        self.current = {"state": "Ready"}


class Publish(tb.Base):
    def setUp(self):
        super().setUp()
        # No test ever reads the owner's real token: a token comes only from the fakes.
        guard = mock.patch.object(ap, "TOKEN_FILE", self.tmp / "no-token-here.txt")
        guard.start()
        self.addCleanup(guard.stop)
        self.net = PurgingArmory(self.tmp)
        self.net.members = []
        for i in range(20):
            self.add(900001 + i)
        self.lua = tb.lua_or_skip(self)

    def run_(self, now=tb.NOW, first=False, rebaseline=False, cf=None, config=None, token=None):
        self.cf = cf or FakeCurseForge()
        return ap.run(self.net, config or cfg(), self.work, tb.RECIPES, "16001", tb.TEMPLATE,
                      first=first, rebaseline=rebaseline, now=now, fetch_errors=(tb.FakeError,),
                      lua=self.lua, token=token or (lambda: TOKEN), transport=self.cf)

    def state(self):
        return ap.read_state(self.work)

    def quiet(self):
        return mock.patch("sys.stderr", io.StringIO())


class TestRun(Publish):
    def test_run_never_uploads_before_the_first_upload_is_recorded(self):
        with self.quiet():
            self.assertEqual(self.run_(), ap.EXIT_OK)
        self.assertEqual(self.cf.calls, [])
        self.assertIn("run --first", self.state()["last_run"]["result"])
        self.assertNotIn("first_upload", self.state())
        with self.quiet():
            self.assertEqual(self.run_(first=True), ap.EXIT_OK)
        self.assertEqual(len(self.cf.calls), 1)
        s = self.state()
        self.assertEqual(s["first_upload"]["file"], 5550001)
        self.assertEqual(s["published"]["ids"], list(range(900001, 900021)))
        self.add(900100)                              # it changed: later runs need no --first
        with self.quiet():
            self.assertEqual(self.run_(now=tb.NOW + DAY), ap.EXIT_OK)
        self.assertEqual(len(self.cf.calls), 1)

    def test_the_upload(self):
        with self.quiet():
            self.run_(first=True)
        c = self.cf.calls[0]
        self.assertEqual((c["method"], c["url"]),
                         ("POST", "https://wow.curseforge.com/api/projects/777001/upload-file"))
        self.assertEqual(c["headers"]["X-Api-Token"], TOKEN)
        version = ap.version_of(tb.NOW)
        m = self.cf.meta()
        self.assertEqual(m["gameVersions"], [17053])
        self.assertEqual((m["releaseType"], m["changelogType"]), ("release", "markdown"))
        self.assertEqual(m["displayName"], "Parse Partout Armurerie " + version)
        self.assertEqual(m["relations"], {"projects": [
            {"slug": "parse-partout", "projectID": 1787925, "type": "requiredDependency"}]},
            "an integer: CurseForge answers 400 to a string (measured 2026-12-04)")
        self.assertIn(": 20 personnages, 20 portraits. / Data from ", m["changelog"])
        self.assertTrue(m["changelog"].startswith("Données du "))
        name, data = self.cf.parts()["file"]
        self.assertEqual(name, "ParsePartout_Armory-%s.zip" % version)
        with zipfile.ZipFile(io.BytesIO(data)) as z:
            toc = z.read("ParsePartout_Armory/ParsePartout_Armory.toc").decode("utf-8")
        self.assertIn("## Version: %s\n" % version, toc)
        self.assertIn("## X-Curse-Project-ID: 777001\n", toc)

    def test_a_failed_post_uses_up_its_version_and_the_next_run_takes_2(self):
        with self.quiet():
            code = self.run_(first=True, cf=FakeCurseForge((400, b"invalid game version")))
        self.assertEqual(code, ap.EXIT_UPLOAD)
        s = self.state()
        version = ap.version_of(tb.NOW)
        self.assertIn(version, s["versions_used"])
        self.assertEqual(s["attempts"][-1]["outcome"], "failed")
        self.assertNotIn("first_upload", s)
        with self.quiet():
            self.assertEqual(self.run_(now=tb.NOW + 60, first=True), ap.EXIT_OK)
        self.assertEqual(self.cf.meta()["displayName"], "Parse Partout Armurerie %s.2" % version)
        self.assertEqual(self.state()["published"]["version"], version + ".2")

    def test_a_timeout_is_uncertain_status_lists_it_and_deleted_clears_it(self):
        cf = FakeCurseForge(ap.UploadError("no answer: timed out", uncertain=True))
        with self.quiet():
            self.assertEqual(self.run_(first=True, cf=cf), ap.EXIT_UPLOAD)
        version = ap.version_of(tb.NOW)
        s = self.state()
        self.assertEqual(s["attempts"][-1]["outcome"], "uncertain")
        lines = "\n".join(ap.status_lines(s, tb.NOW))
        self.assertIn("Upload of %s" % version, lines)
        self.assertEqual(ap.mark_deleted(s, [version], tb.NOW), [])
        self.assertNotIn("Upload of", "\n".join(ap.status_lines(s, tb.NOW)))

    def test_a_5xx_is_uncertain_a_4xx_is_not(self):
        version = ap.version_of(tb.NOW)
        with self.quiet():
            self.assertEqual(self.run_(first=True, cf=FakeCurseForge((504, b"gateway"))), ap.EXIT_UPLOAD)
        s = self.state()
        self.assertEqual(s["attempts"][-1]["outcome"], "uncertain")
        self.assertIn("Upload of %s" % version, "\n".join(ap.status_lines(s, tb.NOW)))
        with self.quiet():
            self.run_(now=tb.NOW + 60, first=True, cf=FakeCurseForge((403, b"forbidden")))
        s = self.state()
        self.assertEqual(s["attempts"][-1]["outcome"], "failed")
        self.assertNotIn("Upload of %s.2" % version, "\n".join(ap.status_lines(s, tb.NOW)))

    def test_deleting_the_newest_file_makes_an_upload_due(self):
        with self.quiet():
            self.run_(first=True)
        s = self.state()
        self.assertEqual(ap.mark_deleted(s, ["5550001"], tb.NOW), [])
        ap.write_state(self.work, s)
        with self.quiet():
            self.assertEqual(self.run_(now=tb.NOW + DAY), ap.EXIT_OK)
        self.assertEqual(len(self.cf.calls), 1, "unchanged, but nothing is hosted any more")
        self.assertIn("no pack hosted", self.state()["last_run"]["due"])

    def test_an_accepted_rebaseline_holds_when_nothing_changed(self):
        for i in range(3):                            # three below the minimum level: no data
            self.add(900200 + i, level=5)
        with self.quiet():
            self.run_(first=True)
        self.net.members = [m for m in self.net.members if m["character"]["level"] >= 10]
        with self.quiet():                            # 20 of 23: the roster check fails
            self.assertEqual(self.run_(now=tb.NOW + DAY), ap.EXIT_CHECK)
            self.assertEqual(self.run_(now=tb.NOW + DAY, rebaseline=True), ap.EXIT_OK)
            self.assertEqual(self.cf.calls, [], "the pack is unchanged: nothing to upload")
            self.assertEqual(self.state()["baseline"]["members"], 20)
            self.assertEqual(self.run_(now=tb.NOW + 2 * DAY), ap.EXIT_OK, "the next run passes")

    def test_an_upload_replaces_an_accepted_rebaseline(self):
        for i in range(3):
            self.add(900200 + i, level=5)
        with self.quiet():
            self.run_(first=True)
            self.net.members = [m for m in self.net.members if m["character"]["level"] >= 10]
            self.run_(now=tb.NOW + DAY, rebaseline=True)      # accepted at 20 members
            for i in range(5):
                self.add(900300 + i)
            self.assertEqual(self.run_(now=tb.NOW + 2 * DAY), ap.EXIT_OK)
            self.assertEqual(len(self.cf.calls), 1, "25 members, new data: uploaded")
            self.net.members = [m for m in self.net.members
                                if not 900300 <= m["character"]["id"] < 900305]
            self.assertEqual(self.run_(now=tb.NOW + 3 * DAY), ap.EXIT_CHECK,
                             "20 of the upload's 25: compared with the upload, not the old rebaseline")

    def test_a_2xx_without_a_file_id_is_uncertain(self):
        with self.quiet():
            self.assertEqual(self.run_(first=True, cf=FakeCurseForge((200, b"<html>"))), ap.EXIT_UPLOAD)
        self.assertEqual(self.state()["attempts"][-1]["outcome"], "uncertain")

    def test_an_unchanged_pack_uploads_nothing_until_fourteen_days(self):
        with self.quiet():
            self.run_(first=True)
            self.assertEqual(self.run_(now=tb.NOW + 13 * DAY), ap.EXIT_OK)
        self.assertEqual(self.cf.calls, [])
        self.assertIn("nothing to upload", self.state()["last_run"]["result"])
        with self.quiet():
            self.assertEqual(self.run_(now=tb.NOW + 14 * DAY), ap.EXIT_OK)
        self.assertEqual(len(self.cf.calls), 1)

    def test_a_failed_check_uploads_nothing(self):
        for i in range(2):
            del self.net.answers[self.path(900001 + i, "professions")]
        with self.quiet():
            self.assertEqual(self.run_(first=True), ap.EXIT_CHECK)
        self.assertEqual(self.cf.calls, [])
        self.assertIn(["professions", "FAIL"], [c[:2] for c in self.state()["last_run"]["checks"]])

    def test_rebaseline_waives_the_roster_and_last_pack_checks(self):
        with self.quiet():
            self.run_(first=True)
        self.net.members = self.net.members[:17]       # the guild pruned its roster
        with self.quiet():
            self.assertEqual(self.run_(now=tb.NOW + DAY), ap.EXIT_CHECK)
            self.assertEqual(self.run_(now=tb.NOW + DAY, rebaseline=True), ap.EXIT_OK)
        self.assertEqual(len(self.cf.calls), 1)
        self.assertEqual(self.state()["published"]["members"], 17)

    def test_an_exclusion_added_during_the_run_blocks_the_upload(self):
        with mock.patch.object(ap, "read_exclusions", side_effect=[set(), {900001}]), self.quiet():
            self.assertEqual(self.run_(first=True), ap.EXIT_CHECK)
        self.assertEqual(self.cf.calls, [])
        self.assertFalse((self.work / "staging").exists(), "nor the pack nor its zip stay staged")

    def test_an_exclusion_file_saved_as_utf16_during_the_build_blocks_and_clears_staging(self):
        real = ap.read_exclusions
        reads = []

        def saved_meanwhile(path):
            reads.append(path)
            if len(reads) == 1:                       # the build's read, then the owner saves
                out = real(path)
                Path(path).write_text("900001  # removed\n", encoding="utf-16")
                return out
            return real(path)                         # the real decoder meets UTF-16
        with mock.patch.object(ap, "read_exclusions", saved_meanwhile), self.quiet():
            self.assertEqual(self.run_(first=True), ap.EXIT_CHECK)
        self.assertEqual((len(reads), self.cf.calls), (2, []))
        self.assertFalse((self.work / "staging").exists())
        self.assertTrue(any(c[0] == "exclusions" and c[1] == "FAIL" and "can't be read" in c[2]
                            for c in self.state()["last_run"]["checks"]))

    def test_an_exclusion_file_held_by_an_editor_is_a_build_error(self):
        p = self.work / "exclude.txt"
        p.write_text("900001\n", encoding="utf-8")
        with mock.patch.object(Path, "read_text", side_effect=PermissionError(13, "in use")):
            with self.assertRaisesRegex(ap.BuildError, "can't be read: .*in use"):
                ap.read_exclusions(p)
        self.assertEqual(ap.read_exclusions(self.work / "absent.txt"), set(), "absent: none")

    def test_an_exclusion_file_unreadable_after_the_build_blocks_and_clears_staging(self):
        late = ap.BuildError("exclude.txt line 2 is not a character id")
        with mock.patch.object(ap, "read_exclusions", side_effect=[set(), late]), self.quiet():
            self.assertEqual(self.run_(first=True), ap.EXIT_CHECK)
        self.assertEqual(self.cf.calls, [])
        self.assertFalse((self.work / "staging").exists(), "an unverified build isn't left to deploy")
        run = self.state()["last_run"]
        self.assertIn(["exclusions", "FAIL", "exclude.txt can't be read again: " + str(late)], run["checks"])
        self.assertEqual(run["result"], "a check failed: nothing uploaded")

    def test_no_token_or_no_game_version_stops_without_a_request(self):
        def none():
            raise ap.BuildError("no upload token in x")
        with self.quiet():
            self.assertEqual(self.run_(first=True, token=none), ap.EXIT_STOPPED)
            self.assertEqual(self.run_(first=True, config=cfg(curseforge_game_version=None)),
                             ap.EXIT_STOPPED)
        self.assertEqual(self.cf.calls, [])
        self.assertFalse(self.state().get("versions_used"))

    def test_the_token_is_never_written(self):
        echo = FakeCurseForge((400, ("bad token %s" % TOKEN).encode()))
        err = io.StringIO()
        ap.open_log(self.work, tb.NOW)
        try:
            with mock.patch("sys.stderr", err):
                self.run_(first=True, cf=echo)
        finally:
            ap._log = None
        self.assertIn("***", self.state()["attempts"][-1]["error"])
        for text in (err.getvalue(), (self.work / "state.json").read_text(encoding="utf-8"),
                     next((self.work / "log").glob("*.log")).read_text(encoding="utf-8")):
            self.assertNotIn(TOKEN, text)


class TestVersionsAndText(unittest.TestCase):
    def test_next_version(self):
        v = ap.version_of(tb.NOW)
        self.assertEqual(ap.next_version({}, tb.NOW), v)
        self.assertEqual(ap.next_version({"versions_used": [v]}, tb.NOW), v + ".2")
        self.assertEqual(ap.next_version({"versions_used": [v, v + ".2"]}, tb.NOW), v + ".3")

    def test_the_changelog_is_french_then_english(self):
        import datetime
        first = int(datetime.datetime(2026, 12, 1, 12).timestamp())
        self.assertEqual(ap.changelog(first, 380, 375),
                         "Données du 1er décembre 2026 : 380 personnages, 375 portraits. / "
                         "Data from December 1, 2026: 380 characters, 375 portraits.")
        self.assertIn("Données du 3 décembre", ap.changelog(first + 2 * DAY, 1, 1))

    def test_the_token_file(self):
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "token.txt"
            p.write_bytes(b"\xef\xbb\xbf" + TOKEN.encode() + b"\r\n")     # as Notepad saves it
            self.assertEqual(ap.read_token(p), TOKEN)
            for bad in ("", "two tokens here", "x" * 5):
                with self.subTest(bad):
                    p.write_text(bad, encoding="utf-8")
                    with self.assertRaises(ap.BuildError):
                        ap.read_token(p)
            with self.assertRaises(ap.BuildError):
                ap.read_token(Path(tmp) / "none.txt")

    def test_versions_prints_the_matching_ones(self):
        cf = FakeCurseForge((200, json.dumps([
            {"id": 17053, "gameVersionTypeID": 88568, "name": "1.60.1"},
            {"id": 9999, "gameVersionTypeID": 1, "name": "1.15.7"}]).encode()))
        out = io.StringIO()
        with mock.patch.object(ap, "read_token", return_value=TOKEN), mock.patch("sys.stdout", out):
            self.assertEqual(ap.main(["versions"], transport=cf), 0)
        self.assertEqual(out.getvalue().strip(), "17053  type 88568  1.60.1")
        self.assertEqual(cf.calls[0]["url"], "https://wow.curseforge.com/api/game/versions")


class TestLock(Publish):
    def test_the_lock_stops_a_second_run(self):
        with ap.RunLock(self.work):
            with self.assertRaises(ap.Busy):
                with ap.RunLock(self.work):
                    pass
            err = io.StringIO()
            with mock.patch.object(ap, "WORK", self.work), mock.patch("sys.stderr", err):
                self.assertEqual(ap.main(["run"], armory=self.net), ap.EXIT_BUSY)
        with ap.RunLock(self.work):                   # free again
            pass

    def test_a_dead_runs_lock_is_released_with_it(self):
        code = ("import sys, time; sys.path.insert(0, %r); import armory_pack as ap\n"
                "l = ap.RunLock(%r); l.__enter__(); print('locked', flush=True); time.sleep(60)"
                % (str(Path(ap.__file__).parent), str(self.work)))
        p = subprocess.Popen([sys.executable, "-c", code], stdout=subprocess.PIPE, text=True)
        try:
            self.assertEqual(p.stdout.readline().strip(), "locked")
            with self.assertRaises(ap.Busy):
                with ap.RunLock(self.work):
                    pass
        finally:
            p.kill()
            p.wait()
            p.stdout.close()
        self.assertTrue((self.work / "run.lock").exists())
        with ap.RunLock(self.work):                   # the file is left; the lock went with it
            pass


class TestRemove(Publish):
    def test_remove_waits_for_the_lock_then_excludes_and_purges_everywhere(self):
        with self.quiet():
            self.run_(first=True)
        self.build()                                  # a staged pack, converted portraits
        addons = self.tmp / "AddOns"
        (addons / "ParsePartout_Armory").mkdir(parents=True)
        (addons / "ParsePartout_Armory" / "Data.lua").write_text("x", encoding="utf-8")
        portrait = self.work / "portraits" / "64" / "900003.tga"
        self.assertTrue(portrait.is_file())

        out = {}
        held = ap.RunLock(self.work).__enter__()
        with mock.patch.object(ap.RunLock, "__init__",
                               lambda s, work, wait=0, sleep=time.sleep, clock=time.monotonic:
                               (setattr(s, "path", Path(work) / "run.lock"), setattr(s, "wait", wait),
                                setattr(s, "sleep", lambda _: time.sleep(0.02)),
                                setattr(s, "clock", clock), setattr(s, "f", None)) and None), \
                self.quiet():
            t = threading.Thread(target=lambda: out.update(
                ap.remove(self.work, 900003, self.net, addons=addons, now=tb.NOW + 60, wait=30)))
            t.start()
            time.sleep(0.3)
            self.assertFalse((self.work / "exclude.txt").exists(), "it waits for the run")
            held.__exit__(None, None, None)
            t.join(10)
        self.assertEqual(ap.read_exclusions(self.work / "exclude.txt"), {900003})
        self.assertEqual(self.net.purged, [900003])
        self.assertFalse((self.work / "staging").exists())
        self.assertFalse(portrait.exists())
        self.assertNotIn("900003", json.loads((self.work / "portraits" / "index.json").read_text()))
        self.assertTrue((self.work / "portraits" / "64" / "900004.tga").is_file())
        self.assertFalse((addons / "ParsePartout_Armory").exists())
        self.assertEqual(out["files"], [5550001])
        s = self.state()
        self.assertIn("Removal of 900003", "\n".join(ap.status_lines(s, tb.NOW + 60)))
        # Again: no second line in exclude.txt. The file deleted: no longer to withdraw.
        with self.quiet():
            ap.remove(self.work, 900003, self.net, addons=addons, now=tb.NOW + 120)
        self.assertEqual((self.work / "exclude.txt").read_text(encoding="utf-8").count("900003"), 1)
        s = self.state()
        self.assertEqual(ap.mark_deleted(s, ["5550001"], tb.NOW), [])
        self.assertNotIn("Removal of", "\n".join(ap.status_lines(s, tb.NOW + 60)))
        # The next run leaves it out.
        with self.quiet():
            self.run_(now=tb.NOW + 180)
        self.assertNotIn(900003, self.state()["published"]["ids"])


class TestRemoveFailing(Publish):
    def test_a_failed_cleanup_keeps_the_withdrawal_on_record_and_remove_again_finishes(self):
        with self.quiet():
            self.run_(first=True)

        def broken(cid):
            raise OSError("the cache is busy")
        addons = self.tmp / "AddOns"
        err = io.StringIO()
        with mock.patch.object(self.net, "purge", broken), mock.patch.object(ap, "WORK", self.work), \
                mock.patch.object(ap, "ADDONS", addons), mock.patch("sys.stderr", err):
            self.assertEqual(ap.main(["remove", "900005"], armory=self.net, now=tb.NOW + 60),
                             ap.EXIT_STOPPED)
        self.assertIn("delete file(s) 5550001", err.getvalue())
        self.assertEqual(ap.read_exclusions(self.work / "exclude.txt"), {900005})
        lines = "\n".join(ap.status_lines(self.state(), tb.NOW + 60))
        self.assertIn("Removal of 900005 (", lines)
        self.assertIn("delete file(s) 5550001", lines)
        self.assertIn("local cleanup incomplete (the fetcher's cache: the cache is busy)", lines)
        with self.quiet():
            out = ap.remove(self.work, 900005, self.net, addons=addons, now=tb.NOW + 120)
        self.assertEqual((out["errors"], self.net.purged), ([], [900005]))
        s = self.state()
        self.assertEqual([(r["id"], r["at"], r["cleanup"]) for r in s["removals"]],
                         [(900005, tb.NOW + 60, "done")], "one record, kept from the first try")
        self.assertNotIn("cleanup incomplete", "\n".join(ap.status_lines(s, tb.NOW + 120)))


class TestStatus(unittest.TestCase):
    def test_files_to_delete_and_the_twenty_one_day_flag(self):
        s = {"files": [{"file": 1, "version": "a", "uploaded": tb.NOW, "ids": []},
                       {"file": 2, "version": "b", "uploaded": tb.NOW + DAY, "ids": []}],
             "test_files": [{"file": 9, "at": tb.NOW}]}
        lines = ap.status_lines(s, tb.NOW + 2 * DAY)
        text = "\n".join(lines)
        self.assertIn("file 1, a", text)
        self.assertTrue(any("file 1" in l and "DELETE once the newest is live" in l for l in lines))
        self.assertTrue(any("file 2" in l and l.endswith("newest") for l in lines))
        self.assertIn("Test file 9", text)
        self.assertIn("Task: not installed", text)
        lines = ap.status_lines(s, tb.NOW + 22 * DAY)
        self.assertTrue(any("file 2" in l and "21 DAYS OLD" in l for l in lines),
                        "the newest is flagged too")
        self.assertFalse(any("file 2" in l and "DAYS OLD" in l for l in ap.status_lines(s, tb.NOW + 21 * DAY)))
        self.assertEqual(ap.mark_deleted(s, ["1", "9", "nope"], tb.NOW), ["nope"])
        self.assertEqual([f["file"] for f in s["files"]], [2])
        self.assertEqual(s["test_files"], [])


class TestInstall(Publish):
    def setUp(self):
        super().setUp()
        self.csv = self.tmp / "forever-skilllineability-test.csv"
        self.csv.write_text("ID,Spell\n101,5001\n", encoding="utf-8")
        self.fetcher = self.tmp / "armory.py"
        self.fetcher.write_text("# the shared fetcher\n", encoding="utf-8")
        self.config = self.tmp / "armory_pack.json"
        self.config.write_text(json.dumps(cfg()), encoding="utf-8")

    def install(self, at="06:30", branch="main", dirty="", tasks=None):
        def git(args):
            return {"rev-parse --abbrev-ref HEAD": branch, "status --porcelain": dirty,
                    "rev-parse HEAD": "c0ffee" * 6}[" ".join(args)]
        self.tasks = tasks or FakeTasks()
        with mock.patch.object(ap, "CONFIG", self.config), \
                mock.patch.object(ap, "sla_csv", return_value=self.csv), \
                mock.patch.object(ap, "locate", return_value=self.fetcher):
            return ap.install(self.work, at, git=git, tasks=self.tasks, python="py.exe", now=tb.NOW)

    def test_install_refuses_another_branch_or_a_dirty_tree(self):
        for kw in ({"branch": "armory-publish"}, {"dirty": " M Tools/armory_pack.py"}):
            with self.subTest(kw), self.assertRaises(ap.BuildError):
                self.install(**kw)
            self.assertFalse((self.work / "app").exists())

    def test_install_copies_what_the_task_runs(self):
        out = self.install()
        app = self.work / "app"
        for name in ("armory_pack.py", "armory_pack.json", "armory.py", "run.ps1",
                     "forever-skilllineability-test.csv", "interface.txt",
                     "Pack/ParsePartout_Armory.toc", "Pack/README.md",
                     "armory_talents.json", "Pack/Talents.lua",      # the sheet's (#134)
                     "armory_progress.py", "wcl.py"):               # the raid progress's (#165)
            self.assertTrue((app / name).is_file(), name)
        self.assertEqual((app / "interface.txt").read_text().strip(), ap.interface())
        self.assertEqual(out["commit"], "c0ffee" * 6)
        self.assertEqual(self.tasks.registered, [{"app": app, "python": "py.exe", "at": "06:30",
                                                  "enabled": False}])
        # The installed copy reads its own interface.txt and Pack\.
        spec = importlib.util.spec_from_file_location("installed_pack", app / "armory_pack.py")
        installed = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(installed)
        (app / "interface.txt").write_text("99999\n", encoding="utf-8")
        self.assertEqual(installed.interface(), "99999")
        self.assertEqual(installed.read_template()["toc"], tb.TEMPLATE["toc"])
        self.assertEqual(installed.load_talents()["rev"], ap.load_talents()["rev"],
                         "and its own talent definitions")

    def test_install_keeps_the_tasks_state_and_its_hour(self):
        self.install(tasks=FakeTasks({"state": "Ready"}))
        self.assertTrue(self.tasks.registered[0]["enabled"])
        self.install(at=None, tasks=FakeTasks({"state": "Disabled"}))
        self.assertEqual(self.tasks.registered[0], {"app": self.work / "app", "python": "py.exe",
                                                    "at": "06:30", "enabled": False})

    def test_the_first_install_needs_an_hour(self):
        for at in (None, "25:00", "6h"):
            with self.subTest(at), self.assertRaises(ap.BuildError):
                self.install(at=at)

    def test_enable_refuses_before_the_first_upload(self):
        tasks = FakeTasks({"state": "Disabled"})
        with self.assertRaises(ap.BuildError):
            ap.enable(self.work, tasks)
        ap.write_state(self.work, {"first_upload": {"version": "v", "file": 1, "at": tb.NOW}})
        with self.assertRaises(ap.BuildError):
            ap.enable(self.work, FakeTasks(None))      # not installed
        ap.enable(self.work, tasks)
        self.assertEqual(tasks.enabled, 1)


class TestTestUpload(Publish):
    def test_a_pack_with_no_data_as_an_alpha(self):
        cf = FakeCurseForge((200, b'{"id": 5559999}'))
        fid = ap.test_upload(cfg(), self.work, "16001", tb.TEMPLATE, tb.NOW,
                             token=lambda: TOKEN, transport=cf)
        self.assertEqual(fid, 5559999)
        m = cf.meta()
        self.assertEqual((m["releaseType"], m["displayName"]), ("alpha", "Test (no data, to delete)"))
        with zipfile.ZipFile(io.BytesIO(cf.parts()["file"][1])) as z:
            data = z.read("ParsePartout_Armory/Data.lua").decode("utf-8")
        self.assertIn("    chars = {\n    },", data)
        self.assertEqual(self.net.calls, [], "no guild data fetched")
        s = self.state()
        self.assertIn("Test file 5559999", "\n".join(ap.status_lines(s, tb.NOW)))
        self.assertNotIn("first_upload", s)


class TestCommand(Publish):
    def test_run_end_to_end_with_its_log(self):
        csv = self.tmp / "sla.csv"
        csv.write_text("ID,SkillLine,Spell\n" + "".join("%d,1,%d\n" % kv for kv in tb.RECIPES.items()),
                       encoding="utf-8")
        config = self.tmp / "armory_pack.json"
        config.write_text(json.dumps(cfg()), encoding="utf-8")
        old = self.work / "log" / "2000-01-01.log"
        old.parent.mkdir(parents=True)
        old.write_text("old", encoding="utf-8")
        cf = FakeCurseForge()
        with mock.patch.object(ap, "WORK", self.work), mock.patch.object(ap, "CONFIG", config), \
                mock.patch.object(ap, "sla_csv", return_value=csv), \
                mock.patch.object(ap, "read_token", return_value=TOKEN), self.quiet():
            code = ap.main(["run", "--first"], armory=self.net, transport=cf, now=tb.NOW)
        self.assertEqual(code, ap.EXIT_OK)
        self.assertFalse(old.exists(), "a log 14 days old goes")
        log = (self.work / "log" / ("%s.log" % ap.datetime.date.fromtimestamp(tb.NOW).isoformat()))
        self.assertIn("uploaded %s as file 5550001" % ap.version_of(tb.NOW), log.read_text(encoding="utf-8"))
        self.assertIsNone(ap._log)


if __name__ == "__main__":
    unittest.main()
