"""Tools/armory_talents.py: the talent definitions' model on an invented tree (its ids
made up, its shapes those of Forever's Trait tables at 71346), every check that
stops it, and the Lua and JSON it writes."""
import json
import os
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
import armory_talents as at  # noqa: E402
import armory_pack as ap  # noqa: E402

SKILLS = (613, 56, 78)
TREE, CLASS, MASK = 900, 5, 16


def tables(nodes=None, edges=None, extra_entries=()):
    """An invented class tree: two nodes per block (tiers 1 and 2, column 1), a display
    group per block and a gate group over two blocks (as the tier gates are)."""
    nodes = nodes if nodes is not None else [
        (1000 + 10 * b + k, at.BLOCKS[b], at.TOP + at.STEP * k) for b in range(3) for k in range(2)]
    t = {name: [] for name in at.TABLES}
    t['skilllinefr'] = []
    for nid, x, y in nodes:
        b = (nid - 1000) // 10
        t['traitnode'].append({'ID': str(nid), 'TraitTreeID': str(TREE), 'PosX': str(x), 'PosY': str(y)})
        t['traitnodegroupxtraitnode'].append({'TraitNodeGroupID': str(50 + b), 'TraitNodeID': str(nid)})
        if b < 2:
            t['traitnodegroupxtraitnode'].append({'TraitNodeGroupID': '99', 'TraitNodeID': str(nid)})
        t['traitnodextraitnodeentry'].append({'TraitNodeID': str(nid), 'TraitNodeEntryID': str(nid + 5000)})
        t['traitnodeentry'].append({'ID': str(nid + 5000), 'TraitDefinitionID': str(nid + 6000), 'MaxRanks': '3'})
        t['traitdefinition'].append({'ID': str(nid + 6000), 'SpellID': str(nid + 7000)})
        t['skilllineability'].append({'Spell': str(nid + 7000), 'SkillLine': str(SKILLS[b]),
                                      'ClassMask': str(MASK if nid % 10 == 0 else 0)})
    for nid, entry in extra_entries:
        t['traitnodextraitnodeentry'].append({'TraitNodeID': str(nid), 'TraitNodeEntryID': str(entry)})
    for i, s in enumerate(SKILLS):
        t['skillline'].append({'ID': str(s), 'DisplayName_lang': 'Tree %d' % i, 'CategoryID': '7',
                               'SpellIconFileID': str(130000 + i)})
        t['skilllinefr'].append({'ID': str(s), 'DisplayName_lang': 'Arbre %d' % i})
    for i, (a, b, kind) in enumerate(edges if edges is not None else [(1000, 1001, 2)]):
        t['traitedge'].append({'ID': str(i + 1), 'LeftTraitNodeID': str(a), 'RightTraitNodeID': str(b),
                               'Type': str(kind)})
    return t


class Model(unittest.TestCase):
    def setUp(self):
        self.trees = at.TREES
        at.TREES = {TREE: CLASS}

    def tearDown(self):
        at.TREES = self.trees

    def test_the_tree(self):
        m = at.model(tables())
        c = m[CLASS]
        self.assertEqual(c['tree'], TREE)
        self.assertEqual([tr['group'] for tr in c['trees']], [50, 51, 52], 'each block its display group, not the gate')
        self.assertEqual([tr['skill'] for tr in c['trees']], list(SKILLS))
        self.assertEqual(c['trees'][0]['nameFr'], 'Arbre 0')
        self.assertEqual(c['trees'][2]['bg'], 'PriestShadow')
        self.assertEqual(c['trees'][1]['nodes'][1011], (2, 1, 3, 6011, 8011), 'tier, column, max, entry, spell')
        self.assertEqual(c['defs'][7020], (1020, 2, 3), "a definition's node, tree and max")
        self.assertEqual(c['trees'][0]['edges'], [(1000, 1001, 2)])

    def test_tolerance(self):
        n = [(1000, at.BLOCKS[0] + 10, at.TOP + 10)] + [
            (1000 + 10 * b + k, at.BLOCKS[b], at.TOP + at.STEP * k) for b in range(3) for k in range(2) if (b, k) != (0, 0)]
        self.assertEqual(at.model(tables(n))[CLASS]['trees'][0]['nodes'][1000][:2], (1, 1), '10 px off is on the cell')
        n[0] = (1000, at.BLOCKS[0] + 60, at.TOP)
        with self.assertRaisesRegex(at.TalentError, 'off the grid'):
            at.model(tables(n))

    def test_collision(self):
        n = [(1000 + 10 * b + k, at.BLOCKS[b], at.TOP) for b in range(3) for k in range(2)]
        with self.assertRaisesRegex(at.TalentError, 'share a cell'):
            at.model(tables(n, edges=[]))

    def test_two_entries(self):
        with self.assertRaisesRegex(at.TalentError, '2 entries'):
            at.model(tables(extra_entries=[(1000, 9999)]))

    def test_edges(self):
        with self.assertRaisesRegex(at.TalentError, 'two trees'):
            at.model(tables(edges=[(1000, 1010, 2)]))
        with self.assertRaisesRegex(at.TalentError, 'type 4'):
            at.model(tables(edges=[(1000, 1001, 4)]))

    def test_wrong_class(self):
        at.TREES = {TREE: 8}
        with self.assertRaisesRegex(at.TalentError, 'mask 16'):
            at.model(tables())

    def test_a_block_without_its_own_group(self):
        t = tables()
        t['traitnodegroupxtraitnode'] = [r for r in t['traitnodegroupxtraitnode'] if r['TraitNodeGroupID'] != '51']
        with self.assertRaisesRegex(at.TalentError, 'block 2: 0 groups'):
            at.model(t)

    def test_one_skill_line_for_two_blocks(self):
        t = tables()
        for r in t['skilllineability']:
            if r['SkillLine'] == '56':
                r['SkillLine'] = '613'
        with self.assertRaisesRegex(at.TalentError, 'two blocks have one SkillLine'):
            at.model(t)

    def test_a_block_split_between_two_skill_lines(self):
        t = tables()
        t['skilllineability'].append({'Spell': '8000', 'SkillLine': '56', 'ClassMask': '0'})
        with self.assertRaisesRegex(at.TalentError, 'block 1: no one SkillLine'):
            at.model(t)

    def test_a_definition_in_two_nodes(self):
        t = tables()
        for r in t['traitnodeentry']:
            if r['ID'] == '6001':
                r['TraitDefinitionID'] = '7000'
        with self.assertRaisesRegex(at.TalentError, 'two nodes'):
            at.model(t)


class Output(unittest.TestCase):
    def setUp(self):
        self.trees = at.TREES
        at.TREES = {TREE: CLASS}
        self.m = at.model(tables())

    def tearDown(self):
        at.TREES = self.trees

    def test_json(self):
        j = json.loads(at.json_text(self.m, '1.2.3.4'))
        self.assertEqual(j['rev'], at.REV)
        self.assertEqual(j['classes']['5']['skills'], list(SKILLS))
        self.assertEqual(j['classes']['5']['defs']['7011'], [1011, 1, 3])

    def test_lua_loads(self):
        lua = ap.find_lua()
        if not lua:
            self.skipTest('no Lua 5.1')
        text = at.lua_text(self.m, '1.2.3.4')
        probe = ('ParsePartoutArmoryData = {} dofile(arg[1]) local t = ParsePartoutArmoryData.talents '
                 'local tr = t.classes[5][2] print(t.rev, t.build, #t.classes[5], tr.skill, tr.nameFr, '
                 'tr.nodes[1011][2], tr.nodes[1011][3], #t.classes[5][1].edges)')
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, 'Talents.lua')
            with open(p, 'w', encoding='utf-8') as f:
                f.write(text)
            out = subprocess.run([lua, '-e', probe.replace('arg[1]', repr(p.replace('\\', '/'))).replace("'", '"')],
                                 capture_output=True, text=True).stdout.split()
            self.assertEqual(out, ['%d' % at.REV, '1.2.3.4', '3', '56', 'Arbre', '1', '1', '3', '1'])
            # Without the pack's data first, it sets nothing and raises nothing.
            r = subprocess.run([lua, '-e', 'dofile(%r) print(ParsePartoutArmoryData == nil)'.replace('%r', repr(p.replace('\\', '/')).replace("'", '"'))],
                               capture_output=True, text=True)
            self.assertEqual(r.stdout.strip(), 'true')


class Committed(unittest.TestCase):
    def test_the_pair_agrees(self):
        """Runs in CI, without the client's tables (Codex on #137): the committed join map and
        trees name one build and rev, the pinned one, and every definition's node, tree and max
        is the trees' own."""
        with open(at.JSON_OUT, encoding='utf-8') as f:
            j = json.load(f)
        with open(at.LUA_OUT, 'rb') as f:
            lua_bytes = f.read()
        self.assertIsNone(ap.talents_mismatch({'talent_build': at.pinned_build()}, j, lua_bytes))
        lua = ap.find_lua()
        if not lua:
            self.skipTest('no Lua 5.1')
        dump = ('ParsePartoutArmoryData = {} dofile(%s) for c, trees in pairs(ParsePartoutArmoryData.talents.classes) do '
                'for i, tr in ipairs(trees) do for n, v in pairs(tr.nodes) do print(c, i - 1, n, v[3]) end end end'
                % json.dumps(at.LUA_OUT.replace('\\', '/')))
        out = subprocess.run([lua, '-e', dump], capture_output=True, text=True).stdout.split()
        nodes = {(int(out[i]), int(out[i + 2])): (int(out[i + 1]), int(out[i + 3])) for i in range(0, len(out), 4)}
        joined = {(int(c), n): (tree, mx) for c, cl in j['classes'].items() for n, tree, mx in cl['defs'].values()}
        self.assertEqual(len(nodes), 467)
        self.assertEqual(joined, nodes)

    def test_current(self):
        try:
            at.db_dir()
            at.load(at.pinned_build())
        except at.TalentError as e:
            self.skipTest('no Trait tables here (CI): %s' % e)
        self.assertEqual(at.main(['--check']), 0, 'Pack/Talents.lua and armory_talents.json are current')


if __name__ == '__main__':
    unittest.main()
