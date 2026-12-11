"""The Armory sheet's part of the pack (#134): equipment and talents from Battle.net, their
coverage gating only themselves, Talents.lua in the TOC, and the pack's Lua loaded in the
TOC's order. Every id, slug and guild is invented (the fixture rule); the answers' shapes
are those measured on 2026-12-10 (docs/ARMORY.md, "The sheet")."""
import sys
import unittest
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import armory_pack as ap  # noqa: E402
from test_armory_pack import Base, FakeError, GUILD, NOW, RECIPES, TEMPLATE, config, lua_or_skip  # noqa: E402

# An invented priest-like class 5: Discipline 613 (nodes 1000, 1001), Holy 56 (1010),
# Shadow 78 (1020). defs: definition -> [node, tree, max].
TALENTS = {"rev": 1, "build": "test", "classes": {"5": {
    "skills": [613, 56, 78],
    "defs": {"700": [1000, 0, 3], "701": [1001, 0, 2], "710": [1010, 1, 5], "720": [1020, 2, 1]}}}}
DEFS = TALENTS["classes"]["5"]
# Its trees, as armory_talents.py writes them (their content isn't read by the builder).
TALENTS_LUA = (b'if type(ParsePartoutArmoryData) ~= "table" then return end\n'
               b'ParsePartoutArmoryData.talents = {\n    rev = 1,\n    build = "test",\n    classes = {\n'
               b'        [5] = { {}, {}, {} },\n    },\n}\n')
SHEET_TEMPLATE = dict(TEMPLATE, talents=TALENTS_LUA)


def item(slot, iid, enchants=(), bonus=None):
    it = {"slot": {"type": slot, "name": slot.title()}, "item": {"id": iid}, "quality": {"type": "RARE"}}
    if enchants:
        it["enchantments"] = [{"display_string": "Enchanted", "enchantment_id": e,
                               "enchantment_slot": {"id": 0 if kind == "PERMANENT" else 1, "type": kind}}
                              for e, kind in enchants]
    if bonus is not None:
        it["bonus_list"] = bonus
    return it


def equipment(cid, items=None):
    return {"character": {"id": cid}, "equipped_items": items if items is not None else [
        item("HEAD", 11001, [(254, "PERMANENT")]),
        item("SHIRT", 11002),
        item("HANDS", 11003, bonus=[13093]),
        item("MAIN_HAND", 11004, [(30, "TEMPORARY"), (803, "PERMANENT"), (77, "BONUS_SOCKETS")], bonus=[1, 2]),
        item("TABARD", 11005),
        item("AMMO", 11006),
    ]}


def talent(did, rank):
    return {"talent": {"id": did, "name": "Talent"}, "spell_tooltip": {"spell": {"id": 1}, "description": "x"},
            "talent_rank": rank}


def spec(sid, points, talents):
    return {"specialization": {"id": sid, "name": "Arbre"}, "spent_points": points, "talents": talents}


def specializations(cid, groups=None):
    return {"character": {"id": cid}, "specialization_groups": groups if groups is not None else [
        {"is_active": True, "specializations": [
            spec(613, 5, [talent(700, 3), talent(701, 2)]), spec(78, 1, [talent(720, 1)])]},
        {"is_active": False, "specializations": [spec(56, 4, [talent(710, 4)])]},
    ]}


class Equipment(unittest.TestCase):
    def test_slots(self):
        g, why = ap.equipment_of(equipment(7), 7)
        self.assertIsNone(why)
        self.assertEqual(len(g), 17)
        self.assertEqual(g[0], (11001, 254), "the head with its permanent enchant")
        self.assertEqual(g[ap.SHEET_SLOTS.index("HANDS")], (11003, 0, 13093), "a suffix is a bonus")
        self.assertEqual(g[ap.SHEET_SLOTS.index("MAIN_HAND")], (11004, 803, 1, 2),
                         "the permanent enchant, not the temporary one nor another slot's")
        self.assertIsNone(g[ap.SHEET_SLOTS.index("NECK")], "an empty slot")
        self.assertNotIn(11002, [s and s[0] for s in g], "no shirt")
        self.assertNotIn(11005, [s and s[0] for s in g], "no tabard")
        self.assertNotIn(11006, [s and s[0] for s in g], "no ammo")

    def test_misses(self):
        self.assertEqual(ap.equipment_of(equipment(7), 8), (None, "someone else"))
        self.assertEqual(ap.equipment_of({"character": {"id": 7}}, 7), (None, "shape"), "no item list")
        self.assertEqual(ap.equipment_of(equipment(7, []), 7), (None, "shape"), "an empty one isn't nothing equipped")
        self.assertEqual(ap.equipment_of(equipment(7, [item("HEAD", 1), item("HEAD", 2)]), 7)[1], "shape")
        self.assertEqual(ap.equipment_of(equipment(7, [item("SHOULDERS", 1)]), 7)[1], "shape", "a slot never seen")
        self.assertEqual(ap.equipment_of(equipment(7, [item("HEAD", 1, [(1, "PERMANENT"), (2, "PERMANENT")])]), 7)[1],
                         "shape")
        self.assertEqual(ap.equipment_of(equipment(7, [item("HEAD", 1, bonus=["x"])]), 7)[1], "shape")
        self.assertEqual(ap.equipment_of("nope", 7), (None, "shape"))


class Talents(unittest.TestCase):
    def test_two_groups(self):
        t, why = ap.talents_of(specializations(7), 7, DEFS)
        self.assertIsNone(why)
        self.assertEqual(t["active"], 1)
        self.assertEqual(t["groups"][0], {"spent": [5, 0, 1], "nodes": [(1000, 3), (1001, 2), (1020, 1)]},
                         "a tree without points is absent: read as 0")
        self.assertEqual(t["groups"][1], {"spent": [0, 4, 0], "nodes": [(1010, 4)]})

    def test_the_inactive_group_first(self):
        g = specializations(7)["specialization_groups"]
        t, _ = ap.talents_of(specializations(7, [g[1], g[0]]), 7, DEFS)
        self.assertEqual(t["active"], 2)

    def test_one_group(self):
        g = specializations(7)["specialization_groups"][1]
        t, _ = ap.talents_of(specializations(7, [g]), 7, DEFS)
        self.assertEqual((t["active"], len(t["groups"])), (1, 1), "one group, not active: it is the one")

    def placed(self, *specs):
        t, why = ap.talents_of(specializations(7, [{"is_active": True, "specializations": list(specs)}]), 7, DEFS)
        self.assertIsNone(why)
        return t["groups"][0]

    def test_totals_only(self):
        for what, s in (("a rank above the node's max", spec(613, 4, [talent(701, 4)])),
                        ("a talent of another tree", spec(613, 4, [talent(710, 4)])),
                        ("a talent no node holds", spec(613, 1, [talent(999, 1)])),
                        ("ranks that don't add up", spec(613, 5, [talent(700, 3)])),
                        ("a node twice", spec(613, 4, [talent(701, 2), talent(701, 2)])),
                        ("a talent without a rank", spec(613, 3, [{"talent": {"id": 700}}]))):
            g = self.placed(s)
            self.assertIsNone(g["nodes"], what)
            self.assertEqual(g["spent"][0], s["spent_points"], what + ": the totals kept")
        g = self.placed(spec(999, 3, []))
        self.assertEqual((g["nodes"], g["spent"]), (None, [0, 0, 0]), "a specialization not the class's")

    def test_misses(self):
        self.assertEqual(ap.talents_of(specializations(7), 8, DEFS), (None, "someone else"))
        self.assertEqual(ap.talents_of(specializations(7), 7, None), (None, "class"))
        self.assertEqual(ap.talents_of(specializations(7, []), 7, DEFS), (None, "shape"))
        g = specializations(7)["specialization_groups"]
        self.assertEqual(ap.talents_of(specializations(7, g + g[1:]), 7, DEFS)[1], "shape", "three groups")
        both = [dict(g[0]), dict(g[1], is_active=True)]
        self.assertEqual(ap.talents_of(specializations(7, both), 7, DEFS)[1], "shape", "two active")
        none = [dict(g[0], is_active=False), g[1]]
        self.assertEqual(ap.talents_of(specializations(7, none), 7, DEFS)[1], "shape", "two groups, none active")
        self.assertEqual(ap.talents_of({"character": {"id": 7}}, 7, DEFS)[1], "shape")


class Stamp(unittest.TestCase):
    def test_last_modified(self):
        self.assertEqual(ap.stamp({"last_modified": "Tue, 01 Dec 2026 12:00:00 GMT"}), 1796126400)
        self.assertIsNone(ap.stamp({"last_modified": None}))
        self.assertIsNone(ap.stamp({"last_modified": "hier"}))
        self.assertIsNone(ap.stamp(None))


class SheetFixture(Base):
    """Base's 20 characters, each a class-5 character with equipment and two talent groups."""
    def setUp(self):
        super().setUp()
        for m in self.net.members:
            cid = m["character"]["id"]
            m["character"]["playable_class"] = {"id": 5}
            self.net.answers[self.path(cid, "equipment")] = equipment(cid)
            self.net.answers[self.path(cid, "specializations")] = specializations(cid)

    def build(self, sheet=None, cfg=None, talents=TALENTS, template=SHEET_TEMPLATE):
        return ap.build(self.net, cfg or config(talent_build="test"), self.work, RECIPES, "16001", template,
                        now=NOW, fetch_errors=(FakeError,), sheet=sheet, talents=talents)


class SheetBuild(SheetFixture):
    def test_off_by_default(self):
        b = self.build()
        self.assertFalse(any(c.endswith(("/equipment", "/specializations")) for c in self.net.calls),
                         "nothing fetched without the sheet")
        self.assertFalse((b["folder"] / "Talents.lua").exists())
        self.assertNotIn("Talents.lua", (b["folder"] / "ParsePartout_Armory.toc").read_text(encoding="utf-8"))
        self.assertNotIn(" g = ", self.data(b))
        lua_or_skip(self)
        self.assertNotIn("FAIL", self.status(ap.checks(b, None)).values())

    def test_the_configuration_turns_it_on(self):
        b = self.build(cfg=config(sheet=True, talent_build="test"))
        self.assertTrue(b["sheet"])
        self.assertEqual(len(b["gear"]), 20)

    def test_on(self):
        b = self.build(sheet=True)
        data = self.data(b)
        self.assertIn('g = "11001:254;;;;;;11003:0:13093;;;;;;;;11004:803:1:2;;"', data)
        self.assertIn('t = "1;5,0,1,1000,3,1001,2,1020,1;0,4,0,1010,4"', data)
        self.assertTrue((b["folder"] / "Talents.lua").exists())
        self.assertIn("Talents.lua", (b["folder"] / "ParsePartout_Armory.toc").read_text(encoding="utf-8"))
        self.assertEqual((b["groups"], b["placed"]), (40, 40))
        lua = lua_or_skip(self)
        r = self.status(ap.checks(b, None, lua))
        self.assertEqual((r["equipment"], r["talents"], r["sheet in the pack"]), ("ok", "ok", "ok"))
        self.assertNotIn("FAIL", r.values())

    def test_an_excluded_character(self):
        cid = self.net.members[0]["character"]["id"]
        (self.work / "exclude.txt").write_text("%d\n" % cid, encoding="utf-8")
        b = self.build(sheet=True)
        self.assertNotIn(self.path(cid, "equipment"), self.net.calls)
        self.assertNotIn(self.path(cid, "specializations"), self.net.calls)
        self.assertNotIn(cid, b["gear"] | b["talents"])
        self.assertNotIn("[%d]" % cid, self.data(b))

    def test_totals_only_in_lua(self):
        cid = self.net.members[0]["character"]["id"]
        self.net.answers[self.path(cid, "specializations")] = specializations(cid, [
            {"is_active": True, "specializations": [spec(613, 9, [talent(700, 3)])]}])
        b = self.build(sheet=True)
        self.assertIn('t = "1;x,9,0,0"', self.data(b))
        self.assertEqual((b["groups"], b["placed"]), (39, 38))
        lua = lua_or_skip(self)
        self.assertNotIn("FAIL", self.status(ap.checks(b, None, lua)).values())

    def test_gear_under_its_floor_leaves_alone(self):
        for m in self.net.members[:3]:                  # 17 of 20: under 90 %
            del self.net.answers[self.path(m["character"]["id"], "equipment")]
        b = self.build(sheet=True)
        self.assertEqual(b["gear"], set())
        self.assertEqual(len(b["talents"]), 20, "the talents ship")
        self.assertNotIn(" g = ", self.data(b))
        self.assertIn(" t = ", self.data(b))
        self.assertEqual(b["misses"]["equipment: 404"], 3)
        lua = lua_or_skip(self)
        r = self.status(ap.checks(b, None, lua))
        self.assertEqual(r["equipment"], "skip")
        self.assertNotIn("FAIL", r.values(), "a key under its floor never stalls the pack")

    def test_an_outage(self):
        for m in self.net.members:
            cid = m["character"]["id"]
            del self.net.answers[self.path(cid, "equipment")]
            del self.net.answers[self.path(cid, "specializations")]
        b = self.build(sheet=True)
        self.assertEqual(b["dropped"], ["equipment: 0/20 (0.0 %), under 90 %", "talents: 0/20 (0.0 %), under 90 %"])
        lua = lua_or_skip(self)
        r = self.status(ap.checks(b, None, lua))
        self.assertEqual((r["equipment"], r["talents"]), ("skip", "skip"), "0 % is under the floor (Codex on #137)")
        self.assertNotIn("FAIL", r.values())

    def test_definitions_from_two_builds(self):
        lua = lua_or_skip(self)
        for what, kw, cfg in (
                ("the join map", {"talents": dict(TALENTS, build="other")}, None),
                ("the trees", {"template": dict(TEMPLATE, talents=TALENTS_LUA.replace(b'"test"', b'"other"'))}, None),
                ("the configuration", {}, config(talent_build="other")),
                ("the revs", {"talents": dict(TALENTS, rev=2)}, None),
                ("no trees", {"template": dict(TEMPLATE, talents=None)}, None)):
            with self.subTest(what):
                self.net.calls.clear()
                b = self.build(sheet=True, cfg=cfg, **kw)
                self.assertEqual(b["talents"], set(), what)
                self.assertEqual(len(b["gear"]), 20, "the equipment still ships")
                self.assertFalse(any(c.endswith("/specializations") for c in self.net.calls), "not fetched")
                self.assertFalse((b["folder"] / "Talents.lua").exists())
                self.assertTrue(b["dropped"][0].startswith("talents: "), b["dropped"])
                r = self.status(ap.checks(b, None, lua))
                self.assertEqual(r["talents"], "skip")
                self.assertNotIn("FAIL", r.values())

    def test_talents_under_their_floor(self):
        for m in self.net.members[:3]:
            m["character"]["playable_class"] = {"id": 8}    # no definitions for class 8
        b = self.build(sheet=True)
        self.assertEqual(b["talents"], set())
        self.assertFalse((b["folder"] / "Talents.lua").exists(), "no Talents.lua without talents")
        self.assertNotIn("Talents.lua", (b["folder"] / "ParsePartout_Armory.toc").read_text(encoding="utf-8"))
        self.assertEqual(b["misses"]["talents: class"], 3)
        lua = lua_or_skip(self)
        self.assertNotIn("FAIL", self.status(ap.checks(b, None, lua)).values())


class PackLoad(SheetFixture):
    def rezip(self, b, change):
        """The built zip with change(name, data) -> data or None (left out), plus extra files."""
        out = self.tmp / "changed.zip"
        with zipfile.ZipFile(b["zip"]) as z, zipfile.ZipFile(out, "w") as o:
            for n in z.namelist():
                data = change(n, z.read(n))
                if data is not None:
                    o.writestr(n, data)
        return out

    def test_toc_order(self):
        b = self.build(sheet=True)
        lua = lua_or_skip(self)
        toc = "%s/%s.toc" % (ap.PACK, ap.PACK)
        swapped = self.rezip(b, lambda n, d: d.replace(b"Data.lua\nTalents.lua", b"Talents.lua\nData.lua")
                             if n == toc else d)
        c = ap.pack_check(swapped, GUILD, lua)
        self.assertIsNone(c["talents"], "Talents.lua before Data.lua sets nothing")
        b2 = dict(b, zip=swapped)
        self.assertEqual(self.status(ap.checks(b2, None, lua))["sheet in the pack"], "FAIL")
        unlisted = self.rezip(b, lambda n, d: d.replace(b"Talents.lua\n", b"") if n == toc else d)
        self.assertIn("the TOC doesn't load %s/Talents.lua" % ap.PACK, ap.pack_check(unlisted, GUILD, lua)["fails"])
        broken = self.rezip(b, lambda n, d: d.replace(b"classes = {", b"classes = ", 1) if n.endswith("Talents.lua") else d)
        self.assertTrue(any("Talents.lua" in f for f in ap.pack_check(broken, GUILD, lua)["fails"]))

    def test_malformed_equipment(self):
        b = self.build(sheet=True)
        lua = lua_or_skip(self)
        for old, new, what in ((b'g = "11001:254;;', b'g = "11001:254;', "equipment"),
                               (b'g = "11001:254;', b'g = "11001;', "equipment slot"),
                               (b'g = "11001:254;', b'g = "11001:x;', "equipment slot"),
                               (b'g = "11001:254;', b'g = "11001:254:;', "equipment slot"),
                               (b'g = "11001:254;', b'g = "11001::254;', "equipment slot"),
                               (b't = "1;5,0,1,1000,3,', b't = "1;5,0,1,1000,', "talent group"),
                               (b't = "1;5,0,1,', b't = "3;5,0,1,', "talents"),
                               (b't = "1;5,0,1,', b't = "0;5,0,1,', "talents"),     # Codex on #137
                               (b't = "1;5,0,1,1000,3,1001,2,1020,1;0,4,0,1010,4"',
                                b't = "2;5,0,1,1000,3,1001,2,1020,1"', "talents"),     # no group 2
                               (b't = "1;5,0,1,', b't = "1;x,5,0,1,', "talent group"),
                               (b't = "1;5,0,1,', b't = "1;5,,1,', "talent group")):
            bad = self.rezip(b, lambda n, d: d.replace(old, new, 1) if n.endswith("Data.lua") else d)
            self.assertIn("a malformed " + what, ap.pack_check(bad, GUILD, lua)["fails"], new)

    def test_text(self):
        self.assertEqual(ap.gear_text([(1, 0)] + [None] * 15 + [(2, 3, 4, 5)]), "1:0" + ";" * 16 + "2:3:4:5")
        self.assertEqual(ap.talent_text({"active": 2, "groups": [{"spent": [0, 0, 0], "nodes": []},
                                                                  {"spent": [1, 2, 0], "nodes": None}]}),
                         "2;0,0,0;x,1,2,0")


if __name__ == "__main__":
    unittest.main()
