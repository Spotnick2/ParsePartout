"""Generates the Armory sheet's talent definitions (#134, docs/ARMORY.md, "Talents"):
Pack/Talents.lua (the pack's static trees, one copy for every character) and
Tools/armory_talents.json (the builder's join: Battle.net's talent.id, a
TraitDefinition id, to its node).

Reads the client's Trait tables from References/Forever/db (saved by the shared
wago.py, never the site) at the build `talent_build` pins in armory_pack.json.
Forever's talents are one C_Traits tree per class, its three Classic trees
column blocks of node groups (AltStable, docs/forever-api-notes.md; measured in
game by PartoutProbe's fiche procedure, docs/FOREVER-PROBE.md). Everything the
probe and step 0 measured is checked again here, and any surprise stops it:

- each class tree has three blocks of 4 columns, 600 apart, and 7 tiers; a node
  within TOLERANCE of a cell is on it (two warlock nodes sit 10 px off, in game
  too), and no two nodes share a cell;
- each block is exactly one node group (its display group), whose spells'
  SkillLineAbility rows name one class SkillLine: Battle.net's specialization id;
- each node has one entry, its definition one spell, and every definition is in
  one node;
- an edge joins two nodes of one block.

    python Tools/armory_talents.py [--build 1.60.1.71346] [--check]

--check exits 1 when either file differs from what it would write.
"""
import argparse
import collections
import csv
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
LUA_OUT = os.path.join(REPO, 'Pack', 'Talents.lua')
JSON_OUT = os.path.join(HERE, 'armory_talents.json')
CONFIG = os.path.join(HERE, 'armory_pack.json')
REV = 1

# The class trees (TraitTree id -> class id), measured in game (fiche, F1).
# The class is checked against the spells' SkillLineAbility ClassMask.
TREES = {1117: 1, 1100: 2, 1091: 3, 1111: 4, 1114: 5, 1082: 7, 1112: 8, 1116: 9, 1089: 11}
BLOCKS = (1020, 5020, 9080)     # each block's first column (PosX)
TOP = 2130                      # the first tier (PosY)
STEP = 600
COLUMNS, TIERS = 4, 7
TOLERANCE = 50
CLASS_SKILL = 7                 # SkillLine.CategoryID of class trees

# Each tree's Classic background, by SkillLine: the manifest's names, all 27
# rendered in game (fiche, F5).
BACKGROUNDS = {
    26: 'WarriorArms', 256: 'WarriorFury', 257: 'WarriorProtection',
    594: 'PaladinHoly', 267: 'PaladinProtection', 184: 'PaladinCombat',
    50: 'HunterBeastMastery', 163: 'HunterMarksmanship', 51: 'HunterSurvival',
    253: 'RogueAssassination', 38: 'RogueCombat', 39: 'RogueSubtlety',
    613: 'PriestDiscipline', 56: 'PriestHoly', 78: 'PriestShadow',
    375: 'ShamanElementalCombat', 373: 'ShamanEnhancement', 374: 'ShamanRestoration',
    237: 'MageArcane', 8: 'MageFire', 6: 'MageFrost',
    355: 'WarlockCurses', 354: 'WarlockSummoning', 593: 'WarlockDestruction',
    574: 'DruidBalance', 134: 'DruidFeralCombat', 573: 'DruidRestoration',
}

TABLES = ('traitnode', 'traitnodeentry', 'traitdefinition', 'traitedge',
          'traitnodegroupxtraitnode', 'traitnodextraitnodeentry', 'skilllineability', 'skillline')


class TalentError(Exception):
    pass


def db_dir():
    """References/Forever/db, found by walking up from here (a checkout or a worktree)."""
    d = HERE
    while True:
        p = os.path.join(d, 'References', 'Forever', 'db')
        if os.path.isdir(p):
            return p
        up = os.path.dirname(d)
        if up == d:
            raise TalentError('no References/Forever/db above %s' % HERE)
        d = up


def read_table(name, build, sub=''):
    path = os.path.join(db_dir(), sub, 'forever-%s-%s.csv' % (name, build))
    if not os.path.isfile(path):
        raise TalentError('%s is missing: python References/Tools/Wago/wago.py get %s --build %s%s'
                          % (path, name, build, ' --locale frFR' if sub else ''))
    with open(path, encoding='utf-8', newline='') as f:
        return list(csv.DictReader(f))


def load(build):
    t = {name: read_table(name, build) for name in TABLES}
    t['skilllinefr'] = read_table('skillline', build, 'frFR')
    return t


def cell(x, y):
    """(block 0-2, tier 1-7, column 1-4) of a position, or None off the grid."""
    for b, first in enumerate(BLOCKS):
        c = round((x - first) / STEP)
        t = round((y - TOP) / STEP)
        if (0 <= c < COLUMNS and 0 <= t < TIERS and abs(x - first - STEP * c) <= TOLERANCE
                and abs(y - TOP - STEP * t) <= TOLERANCE):
            return b, t + 1, c + 1
    return None


def _int(r, k):
    try:
        return int(r[k])
    except (KeyError, TypeError, ValueError):
        raise TalentError('a %s value is not a number: %r' % (k, r.get(k)))


def model(t):
    """{class id: {"tree", "trees": [three trees], "defs": {definition: (node, tree index, max)}}}.
    A tree: {"group", "skill", "name", "nameFr", "icon", "bg", "nodes": {node: (tier, col,
    max, entry, spell)}, "edges": [(from, to, type)]}."""
    nodes = collections.defaultdict(list)
    for r in t['traitnode']:
        nodes[_int(r, 'TraitTreeID')].append(r)
    entry = {_int(r, 'ID'): r for r in t['traitnodeentry']}
    defn = {_int(r, 'ID'): r for r in t['traitdefinition']}
    groups_of = collections.defaultdict(set)
    for r in t['traitnodegroupxtraitnode']:
        groups_of[_int(r, 'TraitNodeID')].add(_int(r, 'TraitNodeGroupID'))
    entries_of = collections.defaultdict(list)
    for r in t['traitnodextraitnodeentry']:
        entries_of[_int(r, 'TraitNodeID')].append(_int(r, 'TraitNodeEntryID'))
    sla_skill = collections.defaultdict(set)
    sla_mask = collections.defaultdict(set)
    for r in t['skilllineability']:
        sla_skill[_int(r, 'Spell')].add(_int(r, 'SkillLine'))
        if _int(r, 'ClassMask'):
            sla_mask[_int(r, 'Spell')].add(_int(r, 'ClassMask'))
    skill = {_int(r, 'ID'): r for r in t['skillline']}
    skill_fr = {_int(r, 'ID'): r for r in t['skilllinefr']}

    out = {}
    for tree_id, class_id in sorted(TREES.items()):
        tn = nodes.get(tree_id)
        if not tn:
            raise TalentError('tree %d has no node' % tree_id)
        blocks = collections.defaultdict(list)
        cells = {}
        masks = collections.Counter()
        for n in tn:
            nid = _int(n, 'ID')
            c = cell(_int(n, 'PosX'), _int(n, 'PosY'))
            if not c:
                raise TalentError('tree %d node %d is off the grid (%s, %s)'
                                  % (tree_id, nid, n['PosX'], n['PosY']))
            if c in cells:
                raise TalentError('tree %d nodes %d and %d share a cell' % (tree_id, cells[c], nid))
            cells[c] = nid
            es = entries_of.get(nid, [])
            if len(es) != 1:
                raise TalentError('tree %d node %d has %d entries' % (tree_id, nid, len(es)))
            e = entry.get(es[0])
            d = e and defn.get(_int(e, 'TraitDefinitionID'))
            spell = d and _int(d, 'SpellID')
            if not spell:
                raise TalentError('tree %d node %d has no spell' % (tree_id, nid))
            for m in sla_mask.get(spell, ()):
                masks[m] += 1
            blocks[c[0]].append((nid, c, es[0], _int(e, 'TraitDefinitionID'), _int(e, 'MaxRanks'), spell))
        mask = masks.most_common(1)[0][0] if masks else 0
        if mask != 1 << (class_id - 1):
            raise TalentError('tree %d is class %d, but its spells say mask %d' % (tree_id, class_id, mask))
        trees, defs, where = [], {}, {}
        for b in range(len(BLOCKS)):
            bn = blocks.get(b)
            if not bn:
                raise TalentError('tree %d has no node in block %d' % (tree_id, b + 1))
            ids = {x[0] for x in bn}
            common = set.intersection(*(groups_of[i] for i in ids))
            exact = [g for g in common
                     if all(i in ids for i in (_int(n, 'ID') for n in tn) if g in groups_of[i])]
            if len(exact) != 1:
                raise TalentError('tree %d block %d: %d groups hold exactly its nodes' % (tree_id, b + 1, len(exact)))
            skills = collections.Counter(s for x in bn for s in sla_skill.get(x[5], ())
                                         if s in skill and _int(skill[s], 'CategoryID') == CLASS_SKILL)
            top = skills.most_common(2)
            if not top or (len(top) > 1 and top[1][1] * 2 >= top[0][1]):
                raise TalentError('tree %d block %d: no one SkillLine (%s)' % (tree_id, b + 1, top))
            sid = top[0][0]
            if sid not in BACKGROUNDS:
                raise TalentError('SkillLine %d has no background' % sid)
            fr = skill_fr.get(sid, {}).get('DisplayName_lang') or skill[sid]['DisplayName_lang']
            tnodes = {}
            for nid, c, eid, did, mx, spell in sorted(bn):
                if not 1 <= mx <= 5:
                    raise TalentError('node %d has %d ranks' % (nid, mx))
                if did in defs:
                    raise TalentError('definition %d is in two nodes' % did)
                defs[did] = (nid, b, mx)
                where[nid] = b
                tnodes[nid] = (c[1], c[2], mx, eid, spell)
            trees.append({'group': exact[0], 'skill': sid, 'name': skill[sid]['DisplayName_lang'],
                          'nameFr': fr, 'icon': _int(skill[sid], 'SpellIconFileID'),
                          'bg': BACKGROUNDS[sid], 'nodes': tnodes, 'edges': []})
        if len({tr['skill'] for tr in trees}) != 3:
            raise TalentError('tree %d: two blocks have one SkillLine' % tree_id)
        out[class_id] = {'tree': tree_id, 'trees': trees, 'defs': defs, 'where': where}
    for r in t['traitedge']:
        a, b, kind = _int(r, 'LeftTraitNodeID'), _int(r, 'RightTraitNodeID'), _int(r, 'Type')
        for c in out.values():
            if a in c['where'] or b in c['where']:
                if c['where'].get(a) is None or c['where'].get(a) != c['where'].get(b):
                    raise TalentError('edge %s joins nodes %d and %d of two trees' % (r.get('ID'), a, b))
                if kind not in (0, 2, 3):
                    raise TalentError('edge %s has type %d' % (r.get('ID'), kind))
                c['trees'][c['where'][a]]['edges'].append((a, b, kind))
    for c in out.values():
        for tr in c['trees']:
            tr['edges'].sort()
        del c['where']
    return out


def _lua_str(s):
    return '"%s"' % s.replace('\\', '\\\\').replace('"', '\\"')


def lua_text(m, build):
    lines = [
        '-- Parse Partout Armurerie: the talent trees (#134), one copy for every character.',
        '-- Generated by Tools/armory_talents.py from the client\'s Trait tables %s: never edit it.' % build,
        '-- nodes: [TraitNodeID] = { tier, column, max rank, entry, spell }; edges: { from, to, type }.',
        'if type(ParsePartoutArmoryData) ~= "table" then return end',
        'ParsePartoutArmoryData.talents = {',
        '    rev = %d,' % REV,
        '    build = "%s",' % build,
        '    classes = {',
    ]
    for class_id in sorted(m):
        lines.append('        [%d] = {' % class_id)
        for tr in m[class_id]['trees']:
            lines.append('            {')
            lines.append('                group = %d, skill = %d, icon = %d, bg = %s,'
                         % (tr['group'], tr['skill'], tr['icon'], _lua_str(tr['bg'])))
            lines.append('                name = %s, nameFr = %s,' % (_lua_str(tr['name']), _lua_str(tr['nameFr'])))
            lines.append('                nodes = {')
            for nid, n in sorted(tr['nodes'].items()):
                lines.append('                    [%d] = { %d, %d, %d, %d, %d },' % ((nid,) + n))
            lines.append('                },')
            lines.append('                edges = { %s },' % ', '.join('{ %d, %d, %d }' % e for e in tr['edges']))
            lines.append('            },')
        lines.append('        },')
    lines += ['    },', '}', '']
    return '\n'.join(lines)


def json_text(m, build):
    data = {'rev': REV, 'build': build, 'classes': {
        str(cid): {'skills': [tr['skill'] for tr in c['trees']],
                   'defs': {str(d): list(v) for d, v in sorted(c['defs'].items())}}
        for cid, c in sorted(m.items())}}
    return json.dumps(data, indent=1, sort_keys=True) + '\n'


def pinned_build():
    with open(CONFIG, encoding='utf-8') as f:
        b = json.load(f).get('talent_build')
    if not isinstance(b, str):
        raise TalentError('armory_pack.json has no talent_build')
    return b


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument('--build')
    ap.add_argument('--check', action='store_true')
    a = ap.parse_args(argv)
    try:
        build = a.build or pinned_build()
        m = model(load(build))
    except TalentError as e:
        print('stopped: %s' % e)
        return 2
    texts = {LUA_OUT: lua_text(m, build), JSON_OUT: json_text(m, build)}
    if a.check:
        stale = []
        for path, text in texts.items():
            try:
                with open(path, encoding='utf-8', newline='') as f:
                    if f.read().replace('\r\n', '\n') != text:
                        stale.append(path)
            except OSError:
                stale.append(path)
        for p in stale:
            print('%s is OUT OF DATE' % os.path.relpath(p, REPO))
        if not stale:
            print('the talent definitions are current (%s)' % build)
        return 1 if stale else 0
    for path, text in texts.items():
        with open(path, 'w', encoding='utf-8', newline='\n') as f:
            f.write(text)
    nodes = sum(len(tr['nodes']) for c in m.values() for tr in c['trees'])
    edges = sum(len(tr['edges']) for c in m.values() for tr in c['trees'])
    print('%d classes, %d nodes, %d edges, Trait tables %s' % (len(m), nodes, edges, build))
    return 0


if __name__ == '__main__':
    sys.exit(main())
