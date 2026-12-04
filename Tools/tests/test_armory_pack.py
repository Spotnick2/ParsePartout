"""Tests for Tools/armory_pack.py (#36, docs/ARMORY.md "What the tests will cover").

Every id, slug, guild and recipe here is invented (the fixture rule): no guild data. The
fetcher is a fake that records what was asked. Run:
    python -m unittest discover -s Tools/tests
"""
import io
import json
import os
import shutil
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import armory_pack as ap  # noqa: E402

from PIL import Image  # noqa: E402

NOW = 1764806400
GUILD = 4242
RECIPES = {101: 5001, 102: 5002, 103: 5003, 201: 6001, 202: 6002}
TEMPLATE = ap.read_template()


class FakeError(Exception):
    pass


def config(**kw):
    c = {"guild_slug": "guilde-test", "guild_id": GUILD, "min_level": 10,
         "skill_line_ability_build": "test", "curseforge_project": None}
    c.update(kw)
    return c


def tier(skill_line, skill, top, recipes):
    return {"profession": {"id": skill_line, "name": "Métier"},
            "tiers": [{"tier": {"id": 2900 + skill_line}, "skill_points": skill,
                       "max_skill_points": top,
                       "known_recipes": [{"id": r, "name": "Recette", "key": {}} for r in recipes]}]}


def professions(cid, primaries="default", secondaries="default"):
    b = {"character": {"id": cid}}
    b["primaries"] = [tier(171, 150, 225, [101, 102]), tier(164, 75, 150, [103])] \
        if primaries == "default" else primaries
    b["secondaries"] = [tier(185, 60, 75, [201])] if secondaries == "default" else secondaries
    return {k: v for k, v in b.items() if v is not None}


def render_url(cid, n=1):
    return "https://render.invalid/forever/%d/%d-avatar.jpg" % (cid, n)


def jpeg(seed):
    out = io.BytesIO()
    Image.new("RGB", (84, 84), (seed % 256, 80, 140)).save(out, format="JPEG")
    return out.getvalue()


class FakeArmory:
    def __init__(self, tmp):
        self.tmp = Path(tmp)
        self.members = []
        self.guild = GUILD
        self.answers = {}
        self.renders = {}
        self.calls = []
        self.media_calls = []

    def get(self, path, **kw):
        self.calls.append(path)
        if path == "/data/wow/guild/guilde-test/roster":
            return {"status": 200, "body": {"guild": {"id": self.guild}, "members": self.members}}
        a = self.answers.get(path)
        if isinstance(a, Exception):
            raise a
        if a is None:
            return {"status": 404, "body": None}
        return {"status": 200, "body": a}

    def media(self, url, cid):
        self.media_calls.append(url)
        data = self.renders.get(url)
        if isinstance(data, Exception):
            raise data
        if data is None:
            return None
        p = self.tmp / "renders" / ("%d-%d.jpg" % (cid, len(self.media_calls)))
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(data)
        return p


def lua_or_skip(test):
    lua = ap.find_lua()
    if lua is None:
        if os.environ.get("CI"):
            test.fail("no Lua 5.1 in CI")
        test.skipTest("no Lua 5.1 here")
    return lua


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.work = self.tmp / "work"
        self.work.mkdir()
        self.net = FakeArmory(self.tmp)
        for i in range(20):
            self.add(900001 + i)

    def add(self, cid, level=60, slug=None):
        slug = slug or "perso-%d" % cid
        self.net.members.append({"character": {"id": cid, "level": level, "slug": slug}, "rank": 4})
        base = "/profile/wow/character/" + slug
        self.net.answers[base + "/professions"] = professions(cid)
        self.net.answers[base + "/character-media"] = {
            "character": {"id": cid}, "assets": [{"key": "avatar", "value": render_url(cid)}]}
        self.net.renders[render_url(cid)] = jpeg(cid)

    def path(self, cid, what):
        return "/profile/wow/character/perso-%d/%s" % (cid, what)

    def build(self, now=NOW, cfg=None, recipes=RECIPES):
        return ap.build(self.net, cfg or config(), self.work, recipes, "16001", TEMPLATE,
                        now=now, fetch_errors=(FakeError,))

    def data(self, b):
        return (b["folder"] / "Data.lua").read_text(encoding="utf-8")

    def status(self, results):
        return {name: state for name, state, _ in results}


class TestFetching(Base):
    def test_below_the_minimum_level_nothing_is_asked(self):
        self.add(900100, level=9)
        b = self.build()
        self.assertNotIn(900100, b["eligible"])
        self.assertFalse([c for c in self.net.calls if "perso-900100" in c])
        self.assertNotIn("[900100]", self.data(b))

    def test_an_excluded_id_is_never_fetched_nor_in_the_pack(self):
        self.build()                                   # converted once
        (self.work / "exclude.txt").write_text("# opt-outs\n900003\n\n900004  # asked by whisper\n",
                                               encoding="utf-8")
        self.net.calls.clear()
        b = self.build()
        for cid in (900003, 900004):
            self.assertFalse([c for c in self.net.calls if "perso-%d" % cid in c])
            self.assertNotIn("[%d]" % cid, self.data(b))
            self.assertFalse((self.work / "portraits" / "64" / ("%d.tga" % cid)).exists())
            self.assertFalse((b["folder"] / "Portraits" / "64" / ("%d.tga" % cid)).exists())
        self.assertEqual((b["excluded"], len(b["eligible"])), (2, 18))

    def test_a_stopped_rebuild_leaves_no_pack_behind(self):
        # Codex on #58: the last pack, with someone excluded since, stayed in staging.
        self.build()
        self.assertTrue((self.work / "staging" / "ParsePartout_Armory").is_dir())
        (self.work / "exclude.txt").write_text("900003\n", encoding="utf-8")
        self.net.guild = 9999                         # the roster check stops this build
        with self.assertRaises(ap.BuildError):
            self.build()
        self.assertFalse((self.work / "staging").exists())

    def test_an_unreadable_exclusion_stops_the_build(self):
        (self.work / "exclude.txt").write_text("900003\nPerso Inventé\n", encoding="utf-8")
        with self.assertRaises(ap.BuildError):
            self.build()
        self.assertFalse((self.work / "staging").exists())

    def test_the_guild_must_be_the_pinned_one(self):
        self.net.guild = 9999
        with self.assertRaises(ap.BuildError):
            self.build()
        self.assertEqual(self.net.calls, ["/data/wow/guild/guilde-test/roster"])

    def test_a_roster_of_another_shape_stops_the_build(self):
        del self.net.members[0]["character"]["slug"]
        with self.assertRaises(ap.BuildError):
            self.build()

    def test_a_roster_that_fails_stops_the_build(self):
        real = self.net.get

        def get(path, **kw):
            if path.endswith("/roster"):
                raise FakeError("gave up")
            return real(path, **kw)
        self.net.get = get
        with self.assertRaises(ap.BuildError):
            self.build()

    def test_an_answer_about_someone_else_is_dropped(self):
        self.net.answers[self.path(900002, "professions")]["character"]["id"] = 900999
        self.net.answers[self.path(900005, "character-media")]["character"]["id"] = 900999
        b = self.build()
        self.assertNotIn(900002, b["professions"])
        self.assertNotIn(900005, b["portraits"])
        self.assertEqual((b["misses"]["professions: someone else"],
                          b["misses"]["portrait: someone else"]), (1, 1))
        self.assertIn("[900002] = { a = 1 }", self.data(b))

    def test_a_failed_character_is_a_miss_and_the_build_goes_on(self):
        self.net.answers[self.path(900002, "professions")] = FakeError("gave up")
        self.net.renders[render_url(900003)] = FakeError("gave up")
        self.net.renders[render_url(900004)] = None              # the render is gone
        self.net.renders[render_url(900005)] = b"not a picture"
        b = self.build()
        self.assertEqual(len(b["professions"]), 19)
        self.assertEqual(len(b["portraits"]), 17)
        self.assertEqual(dict(b["misses"]), {"professions: error": 1, "portrait: error": 1,
                                             "portrait: render gone": 1, "portrait: unreadable": 1})


class TestRecipes(Base):
    def test_recipes_become_spells_and_an_unknown_id_is_dropped_and_counted(self):
        self.net.answers[self.path(900001, "professions")] = professions(
            900001, primaries=[tier(171, 300, 300, [102, 101, 777])], secondaries=None)
        b = self.build()
        self.assertIn("[900001] = { p = { { 171, 300, 300, { 5001, 5002 } } }, a = 1 }", self.data(b))
        self.assertEqual((b["recipes"], b["mapped"]), (20 * 4 - 4 + 3, 20 * 4 - 4 + 2))

    def test_primaries_come_first_each_in_skill_line_order(self):
        b = self.build()
        self.assertIn("[900001] = { p = { { 164, 75, 150, { 5003 } }, { 171, 150, 225, { 5001, 5002 } }, "
                      "{ 185, 60, 75, { 6001 } } }, a = 1 }", self.data(b))

    def test_the_recipe_table_is_read_by_id_and_spell(self):
        csv = self.tmp / "sla.csv"
        csv.write_text("AbilityVerb_lang,AbilityAllVerb_lang,ID,SkillLine,Spell,MinSkillLineRank\n"
                       ",,101,171,5001,1\n,,201,185,6001,1\n", encoding="utf-8")
        self.assertEqual(ap.load_recipe_map(csv), {101: 5001, 201: 6001})
        csv.write_text("ID,Name\n1,x\n", encoding="utf-8")
        with self.assertRaises(ap.BuildError):
            ap.load_recipe_map(csv)


class TestShapes(Base):
    """Only measured shapes count; anything else is a miss, never an empty list."""

    def miss(self, body):
        profs, why = ap.professions_of(body, 900001)
        self.assertIsNone(profs)
        return why

    def test_a_tier_absent_is_measured_and_means_none(self):
        profs, why = ap.professions_of(professions(900001, primaries=None), 900001)
        self.assertEqual((why, [p[0] for p in profs]), (None, [185]))
        profs, why = ap.professions_of(professions(900001, secondaries=None), 900001)
        self.assertEqual((why, [p[0] for p in profs]), (None, [164, 171]))

    def test_unmeasured_shapes_are_misses(self):
        two_tiers = tier(171, 1, 1, [101])
        two_tiers["tiers"].append(two_tiers["tiers"][0])
        no_recipes = tier(171, 1, 1, [101])
        del no_recipes["tiers"][0]["known_recipes"]
        cases = {
            "neither tier": professions(900001, primaries=None, secondaries=None),
            "an empty list": professions(900001, primaries=[]),
            "a dict": professions(900001, primaries={"171": tier(171, 1, 1, [101])}),
            "two tiers": professions(900001, primaries=[two_tiers]),
            "no tier": professions(900001, primaries=[{"profession": {"id": 171}, "tiers": []}]),
            "no known_recipes": professions(900001, primaries=[no_recipes]),
            "no recipe": professions(900001, primaries=[tier(171, 1, 1, [])]),
            "a text skill": professions(900001, primaries=[tier(171, "1", 1, [101])]),
            "a recipe without id": professions(900001, primaries=[
                {"profession": {"id": 171}, "tiers": [{"skill_points": 1, "max_skill_points": 1,
                                                       "known_recipes": [{"name": "x"}]}]}]),
            "not a dict": [],
        }
        for name, body in cases.items():
            with self.subTest(name):
                self.assertEqual(self.miss(body), "shape")

    def test_malformed_nested_fields_are_misses_not_errors(self):
        # Codex on #58: these raised and stopped the whole build.
        bad_prof = professions(900001)
        bad_prof["primaries"][0]["profession"] = "inconnu"
        cases = {
            "professions: character a list": dict(professions(900001), character=[1]),
            "professions: profession a text": bad_prof,
        }
        for name, body in cases.items():
            with self.subTest(name):
                self.assertEqual(self.miss(body), ("someone else" if "character" in name else "shape"))
        for name, body in {"media: character a list": {"character": [1], "assets": []},
                           "media: assets a number": {"character": {"id": 900001}, "assets": 1}}.items():
            with self.subTest(name):
                self.assertIsNone(ap.avatar_of(body, 900001)[0])

    def test_one_malformed_character_doesnt_stop_the_build(self):
        self.net.answers[self.path(900001, "professions")]["character"] = [1]
        self.net.answers[self.path(900002, "character-media")]["assets"] = 1
        b = self.build()
        self.assertEqual((len(b["professions"]), len(b["portraits"])), (19, 19))

    def test_a_malformed_roster_guild_stops_the_build_cleanly(self):
        real = self.net.get

        def get(path, **kw):
            a = real(path, **kw)
            if path.endswith("/roster"):
                a["body"]["guild"] = [GUILD]
            return a
        self.net.get = get
        with self.assertRaises(ap.BuildError):
            self.build()

    def test_an_unmeasured_shape_counts_against_coverage(self):
        for i in range(2):
            self.net.answers[self.path(900001 + i, "professions")] = professions(
                900001 + i, primaries=None, secondaries=None)
        b = self.build()
        self.assertEqual((len(b["professions"]), b["misses"]["professions: shape"]), (18, 2))

    def test_a_media_answer_without_an_avatar_is_a_miss(self):
        body = {"character": {"id": 900001}, "assets": [{"key": "main-raw", "value": "https://x/y.png"}]}
        self.assertEqual(ap.avatar_of(body, 900001), (None, "shape"))
        body["assets"].append({"key": "avatar", "value": "http://render.invalid/a.jpg"})
        self.assertEqual(ap.avatar_of(body, 900001), (None, "shape"))


class TestPack(Base):
    def test_data_lua_loads_in_lua_5_1(self):
        lua = lua_or_skip(self)
        b = self.build()
        fails, a_ids, files = ap.load_check(b["zip"], GUILD, lua)
        self.assertEqual(fails, [])
        self.assertEqual(a_ids, files)
        self.assertEqual(len(files), 20)

    def test_the_same_data_gives_the_same_bytes(self):
        one = self.build()
        data1, zip1, hash1 = self.data(one), one["zip"].read_bytes(), one["hash"]
        self.net.members.reverse()                    # another order, the same data
        two = self.build()
        self.assertEqual((self.data(two), two["zip"].read_bytes()), (data1, zip1))
        later = self.build(now=NOW + 2 * 86400)       # only `built` and the version differ
        self.assertNotEqual(self.data(later), data1)
        self.assertNotEqual(later["version"], one["version"])
        self.assertEqual(later["hash"], hash1)
        self.add(900500)
        self.assertNotEqual(self.build()["hash"], hash1)

    def test_data_lua_writes_ids_in_order(self):
        text = ap.data_lua({900002: {"p": None, "a": True}, 900001: {"p": [(171, 1, 75, [5001])], "a": False}},
                           NOW, GUILD)
        self.assertLess(text.index("[900001] = { p = { { 171, 1, 75, { 5001 } } } }"),
                        text.index("[900002] = { a = 1 }"))

    def test_the_zip_has_one_root_folder_and_the_toc(self):
        b = self.build()
        with zipfile.ZipFile(b["zip"]) as z:
            names = z.namelist()
            toc = z.read("ParsePartout_Armory/ParsePartout_Armory.toc").decode("utf-8")
        self.assertTrue(all(n.startswith("ParsePartout_Armory/") for n in names))
        self.assertIn("ParsePartout_Armory/README.md", names)
        self.assertIn("ParsePartout_Armory/Portraits/64/900001.tga", names)
        self.assertIn("## Interface: 16001\n", toc)
        self.assertIn("## LoadOnDemand: 1\n", toc)
        self.assertIn("## Version: %s\n" % ap.version_of(NOW), toc)
        self.assertNotIn("X-Curse-Project-ID", toc)
        self.assertNotIn("@", toc)

    def test_the_toc_names_its_project_once_there_is_one(self):
        toc = ap.toc_text(TEMPLATE["toc"], "16001", "2026.12.04", 123456)
        self.assertIn("## X-Curse-Project-ID: 123456\n", toc)
        with self.assertRaises(ap.BuildError):
            ap.toc_text(TEMPLATE["toc"] + "## X-Other: @other@\n", "16001", "v", None)

    def test_the_build_writes_into_an_empty_staging_folder(self):
        (self.work / "staging" / "ParsePartout_Armory").mkdir(parents=True)
        (self.work / "staging" / "ParsePartout_Armory" / "stale.lua").write_text("x", encoding="utf-8")
        b = self.build()
        self.assertFalse((b["folder"] / "stale.lua").exists())


class TestPortraits(Base):
    def test_a_portrait_is_a_64x64_tga(self):
        b = self.build()
        with Image.open(b["folder"] / "Portraits" / "64" / "900001.tga") as im:
            self.assertEqual((im.format, im.size, im.mode), ("TGA", (64, 64), "RGB"))

    def test_a_portrait_is_converted_again_only_when_its_url_or_settings_change(self):
        self.build()
        self.assertEqual(len(self.net.media_calls), 20)
        self.net.media_calls.clear()
        self.build()
        self.assertEqual(self.net.media_calls, [])
        new = render_url(900001, 2)
        self.net.answers[self.path(900001, "character-media")]["assets"][0]["value"] = new
        self.net.renders[new] = jpeg(7)
        self.build()
        self.assertEqual(self.net.media_calls, [new])
        self.net.media_calls.clear()
        with mock.patch.object(ap, "PORTRAIT_SETTINGS", "another conversion"):
            self.build()
        self.assertEqual(len(self.net.media_calls), 20)

    def test_a_departed_characters_portrait_leaves_the_work_folder(self):
        self.build()
        self.net.members = [m for m in self.net.members if m["character"]["id"] != 900007]
        self.build()
        self.assertFalse((self.work / "portraits" / "64" / "900007.tga").exists())
        index = json.loads((self.work / "portraits" / "index.json").read_text(encoding="utf-8"))
        self.assertNotIn("900007", index)


class TestChecks(Base):
    def last(self, **kw):
        last = {"members": 20, "ids": list(range(900001, 900021)), "hash": "h", "uploaded": NOW}
        last.update(kw)
        return last

    def checks(self, b, last=None):
        return self.status(ap.checks(b, last, lua_or_skip(self)))

    def test_a_good_build_passes_every_check(self):
        b = self.build()
        self.assertEqual(self.checks(b), {"roster": "skip", "professions": "ok", "portraits": "ok",
                                          "recipes": "ok", "last pack": "skip", "pack loads": "ok",
                                          "portrait files": "ok"})
        self.assertEqual(set(self.checks(b, self.last()).values()), {"ok"})

    def test_missing_professions_block(self):
        for i in range(2):                            # 18/20 = 90 %
            del self.net.answers[self.path(900001 + i, "professions")]
        self.assertEqual(self.checks(self.build())["professions"], "FAIL")

    def test_one_miss_in_twenty_passes(self):
        del self.net.answers[self.path(900001, "professions")]
        del self.net.answers[self.path(900002, "character-media")]
        s = self.checks(self.build())
        self.assertEqual((s["professions"], s["portraits"]), ("ok", "ok"))

    def test_missing_portraits_block(self):
        for i in range(2):
            self.net.renders[render_url(900001 + i)] = None
        self.assertEqual(self.checks(self.build())["portraits"], "FAIL")

    def test_unmapped_recipes_block(self):
        recipes = dict(RECIPES)
        del recipes[201]                              # 20 of 80
        self.assertEqual(self.checks(self.build(recipes=recipes))["recipes"], "FAIL")

    def test_all_404s_block(self):
        for path in list(self.net.answers):
            del self.net.answers[path]
        s = self.checks(self.build())
        self.assertEqual((s["professions"], s["portraits"], s["recipes"]), ("FAIL", "FAIL", "FAIL"))

    def test_a_truncated_roster_blocks(self):
        self.net.members = self.net.members[:17]       # 17 of the last 20
        s = self.checks(self.build(), self.last())
        self.assertEqual(s["roster"], "FAIL")

    def test_departures_and_exclusions_dont_count_against_the_last_pack(self):
        self.net.members = self.net.members[:18]       # two departures...
        self.add(900100)
        self.add(900101)                              # ...two arrivals...
        (self.work / "exclude.txt").write_text("900001\n900002\n", encoding="utf-8")   # ...two opt-outs
        s = self.checks(self.build(), self.last())
        self.assertEqual((s["roster"], s["last pack"]), ("ok", "ok"))

    def test_no_eligible_character_blocks(self):
        for m in self.net.members:
            m["character"]["level"] = 5
        self.assertEqual(self.checks(self.build())["professions"], "FAIL")

    def test_losing_the_last_packs_characters_blocks(self):
        for i in range(3):                            # 17 of the last 20...
            del self.net.answers[self.path(900001 + i, "professions")]
            del self.net.answers[self.path(900001 + i, "character-media")]
        for i in range(60):                           # ...while coverage holds (77 of 80)
            self.add(900100 + i)
        s = self.checks(self.build(), self.last())
        self.assertEqual((s["professions"], s["last pack"]), ("ok", "FAIL"))

    def test_portrait_files_must_match_the_data(self):
        lua = lua_or_skip(self)
        b = self.build()
        tampered = self.tmp / "tampered.zip"
        with zipfile.ZipFile(b["zip"]) as src, zipfile.ZipFile(tampered, "w") as dst:
            for n in src.namelist():
                if not n.endswith("/900004.tga"):
                    dst.writestr(n, src.read(n))
        b["zip"] = tampered
        self.assertEqual(self.status(ap.checks(b, None, lua))["portrait files"], "FAIL")

    def test_a_pack_that_doesnt_load_blocks(self):
        lua = lua_or_skip(self)
        b = self.build()
        cases = {
            "a syntax error": b"ParsePartoutArmoryData = {",
            "another guild": self.data(b).replace("guild = %d" % GUILD, "guild = 7").encode("utf-8"),
            "an unknown format": self.data(b).replace("format = 1", "format = 2").encode("utf-8"),
            "a stray global": (self.data(b) + "\nOther = 1\n").encode("utf-8"),
        }
        for name, data in cases.items():
            with self.subTest(name):
                bad = self.tmp / ("bad-%s.zip" % name.replace(" ", "-"))
                with zipfile.ZipFile(bad, "w") as z:
                    z.writestr("ParsePartout_Armory/Data.lua", data)
                fails, _, _ = ap.load_check(bad, GUILD, lua)
                self.assertTrue(fails)

    def test_no_lua_fails_the_check(self):
        b = self.build()
        with mock.patch.object(ap, "find_lua", return_value=None):
            fails, _, _ = ap.load_check(b["zip"], GUILD)
        self.assertTrue(any("Lua 5.1" in f for f in fails))


class TestUploadDue(unittest.TestCase):
    def test_an_unchanged_pack_is_due_only_after_fourteen_days(self):
        last = {"hash": "h", "uploaded": NOW}
        self.assertFalse(ap.upload_due("h", last, NOW + 13 * 86400)[0])
        self.assertTrue(ap.upload_due("h", last, NOW + 14 * 86400)[0])
        self.assertTrue(ap.upload_due("other", last, NOW + 60)[0])
        self.assertTrue(ap.upload_due("h", None, NOW)[0])


class TestCommand(Base):
    def test_build_end_to_end(self):
        lua_or_skip(self)
        csv = self.tmp / "sla.csv"
        csv.write_text("ID,SkillLine,Spell\n" + "".join("%d,1,%d\n" % kv for kv in RECIPES.items()),
                       encoding="utf-8")
        cfg = self.tmp / "armory_pack.json"
        cfg.write_text(json.dumps(config()), encoding="utf-8")
        err = io.StringIO()
        with mock.patch.object(ap, "WORK", self.work), mock.patch.object(ap, "CONFIG", cfg), \
                mock.patch.object(ap, "sla_csv", return_value=csv), mock.patch("sys.stderr", err):
            code = ap.main(["build"], armory=self.net)
        self.assertEqual(code, 0, err.getvalue())
        self.assertIn("upload due: no published pack yet", err.getvalue())
        self.assertTrue((self.work / "staging" / "ParsePartout_Armory" / "Data.lua").is_file())

    def test_a_stopped_build_exits_2(self):
        cfg = self.tmp / "armory_pack.json"
        cfg.write_text(json.dumps(config()), encoding="utf-8")
        for name, csv in (("no recipe table", self.tmp / "none.csv"), ("another guild", None)):
            with self.subTest(name):
                self.net.guild = GUILD
                self.build()                          # a previous pack, then a new exclusion
                (self.work / "exclude.txt").write_text("900003\n", encoding="utf-8")
                if csv is None:
                    csv = self.tmp / "sla.csv"
                    csv.write_text("ID,Spell\n101,5001\n", encoding="utf-8")
                    self.net.guild = 1
                err = io.StringIO()
                with mock.patch.object(ap, "WORK", self.work), mock.patch.object(ap, "CONFIG", cfg), \
                        mock.patch.object(ap, "sla_csv", return_value=csv), mock.patch("sys.stderr", err):
                    self.assertEqual(ap.main(["build"], armory=self.net), 2)
                self.assertIn("build stopped:", err.getvalue())
                self.assertFalse((self.work / "staging").exists())   # Codex on #58


if __name__ == "__main__":
    unittest.main()
