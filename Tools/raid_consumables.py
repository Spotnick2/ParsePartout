"""Generates ConsumablesData.lua: each spec's consumables, for the row at the
ready check and its settings page (#197; docs/RAID-HELPERS.md section 10.4).

Reads:
  - Tools/consumable_guides.json: what Wowhead's 28 guides list, by hand;
  - Apotheca's ApothecaItems.lua at the commit pinned below (git show, loaded
    with Lua 5.1, never by regex): the weaker items of each need, the flask
    spells, stones, poisons, oils, scrolls and Healthstones;
  - Forever's client tables in References/Forever/db (the shared wago.py), at
    the build of Plugins/Raid/BuffsData.lua: ItemSparse, Item, ItemEffect,
    ItemXItemEffect, SpellEffect and SpellName.

    python Tools/raid_consumables.py [--check]

It stops when an item is gone, no longer has its name in the guides' file, or
doesn't do what its need asks (NEEDS' kinds): an aura, a combat food, a weapon
enchant. An item the file names in `excluded` is dropped, with its reason there.
--check exits 1 when ConsumablesData.lua differs (text, not line endings).
"""
import argparse
import json
import os
import re
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import raid_buffs as buffs  # noqa: E402
from armory_talents import BACKGROUNDS  # noqa: E402

REPO = buffs.REPO
OUT = os.path.join(REPO, 'ConsumablesData.lua')
GUIDES = os.path.join(REPO, 'Tools', 'consumable_guides.json')
APOTHECA = os.environ.get('APOTHECA', 'C:/Projects/WoW/Apotheca')
APOTHECA_COMMIT = 'c5abc3699b838f4575e985cb7cf37dfefc7f61c9'   # v2.15.0
LUA = os.environ.get('PARSEPARTOUT_LUA', 'C:/Program Files (x86)/Lua/5.1/lua.exe')

# Every need: its key, its kind (what its items must do), and whether it is
# ticked by default. The settings page's and the row's order: flask, food and
# weapon, then the elixirs in the guide's own order, the Healthstone, the extras.
NEEDS = [
    ('flask', 'flask', True), ('food', 'food', True), ('weapon', 'weapon', True),
    ('spellpower', 'aura', True), ('firepower', 'aura', True), ('naturepower', 'aura', True),
    ('shadowpower', 'aura', True), ('holypower', 'aura', True), ('healing', 'aura', True),
    ('crit', 'aura', True), ('agility', 'aura', True), ('strength', 'aura', True),
    ('attackpower', 'aura', True), ('mp5', 'aura', True), ('health', 'aura', True),
    ('intellect', 'aura', True), ('spirit', 'aura', True),
    ('healthstone', 'bags', False),
    ('blasted', 'aura', False), ('alcohol', 'aura', False), ('chili', 'aura', False),
    ('enemy', 'aura', False), ('minorforce', 'aura', False), ('hp5', 'aura', False),
    ('armor', 'aura', False), ('potion', 'bags', False), ('rune', 'bags', False),
    ('gem', 'bags', False), ('energy', 'bags', False),
]
KIND = {k: kind for k, kind, _ in NEEDS}
ORDER = {k: i for i, (k, _, _) in enumerate(NEEDS)}
ELIXIRS = range(ORDER['spellpower'], ORDER['healthstone'])
# The Apotheca stat an elixir need is met by.
STAT = {'spellpower': 'spellDmg', 'firepower': 'spellDmgFire', 'naturepower': 'spellDmgNature',
        'shadowpower': 'spellDmgShadow', 'holypower': 'spellDmgHoly', 'healing': 'healing', 'crit': 'crit',
        'agility': 'agility', 'strength': 'strength', 'attackpower': 'attackPower', 'mp5': 'mp5',
        'health': 'maxHealth', 'intellect': 'intellect', 'spirit': 'spirit', 'hp5': 'hp5', 'armor': 'armor'}
# A class buff that covers a need, by exact name (intellect's ids are BuffsData's).
SPIRIT = ['Divine Spirit', 'Prayer of Spirit']
# Oils a guide names that Apotheca's in-game scan never found, and their group.
UNSCANNED = {20746: 'oil_wizard', 20747: 'oil_mana'}
NOT_A_FLASK = 17624            # Petrification: a flask's aura nobody raids with
ENCHANTS = {'54', '360'}       # a use spell that enchants the weapon
# The guide's spec for each talent tree, by armory_talents' tree names.
TREES = {
    'WarriorArms': 'arms', 'WarriorFury': 'fury', 'WarriorProtection': 'protection',
    'PaladinHoly': 'holy', 'PaladinProtection': 'protection', 'PaladinCombat': 'retribution',
    'HunterBeastMastery': 'beastmastery', 'HunterMarksmanship': 'marksmanship', 'HunterSurvival': 'survival',
    'RogueAssassination': 'assassination', 'RogueCombat': 'combat', 'RogueSubtlety': 'subtlety',
    'PriestDiscipline': 'discipline', 'PriestHoly': 'holy', 'PriestShadow': 'shadow',
    'ShamanElementalCombat': 'elemental', 'ShamanEnhancement': 'enhancement', 'ShamanRestoration': 'restoration',
    'MageArcane': 'arcane', 'MageFire': 'fire', 'MageFrost': 'frost',
    'WarlockCurses': 'affliction', 'WarlockSummoning': 'demonology', 'WarlockDestruction': 'destruction',
    'DruidBalance': 'balance', 'DruidFeralCombat': 'feral', 'DruidRestoration': 'restoration',
}
CLASSES = ('WARRIOR', 'PALADIN', 'HUNTER', 'ROGUE', 'PRIEST', 'SHAMAN', 'MAGE', 'WARLOCK', 'DRUID')
TABLES = ('itemsparse', 'item', 'itemeffect', 'itemxitemeffect', 'spelleffect', 'spellname')

DUMP = r"""
local function out(v)
    local t = type(v)
    if t == "table" then
        local n, list = 0, true
        for k in pairs(v) do n = n + 1; if type(k) ~= "number" then list = false end end
        if list and n == #v then
            local p = {}
            for i, x in ipairs(v) do p[i] = out(x) end
            return "[" .. table.concat(p, ",") .. "]"
        end
        local p = {}
        for k, x in pairs(v) do p[#p + 1] = string.format("%q", tostring(k)) .. ":" .. out(x) end
        return "{" .. table.concat(p, ",") .. "}"
    elseif t == "string" then return string.format("%q", v)
    else return tostring(v) end
end
dofile(arg[1])
local D, keep = Apotheca.DATA, {}
for _, k in ipairs({ "ELIXIR_CATALOG", "BUFF_FOOD_BY_STAT", "ALL_FLASK_SPELLS", "OILS", "STONES", "POISONS",
    "MAGE_SCROLLS", "HEALTHSTONE_ITEMS", "MANA_ITEMS", "ZONE_RESTRICTED_ITEMS" }) do
    assert(D[k], "Apotheca has no " .. k)
    keep[k] = D[k]
end
io.write(out(keep))
"""


def apotheca():
    src = subprocess.run(['git', '-C', APOTHECA, 'show', APOTHECA_COMMIT + ':ApothecaItems.lua'],
                         capture_output=True, check=True).stdout
    with tempfile.TemporaryDirectory() as d:
        items, dump = os.path.join(d, 'items.lua'), os.path.join(d, 'dump.lua')
        with open(items, 'wb') as f:
            f.write(src)
        with open(dump, 'w', encoding='utf-8') as f:
            f.write(DUMP)
        text = subprocess.run([LUA, dump, items], capture_output=True, check=True).stdout.decode('utf-8')
    return json.loads(text)


def buffs_data():
    """BuffsData.lua's build and FOOD ids."""
    with open(buffs.OUT, encoding='utf-8') as f:
        text = f.read()
    build = re.search(r'BUILD = "([^"]+)"', text).group(1)
    return build, {int(i) for i in re.findall(r'\[(\d+)\] = true', text.split('FOOD = {')[1])}


class Client:
    """What the client's tables say of an item."""

    def __init__(self, t, food):
        self.sparse = {int(r['ID']): r for r in t['itemsparse']}
        self.items = {int(r['ID']) for r in t['item']}
        self.effects = buffs.effects_by_spell(t['spelleffect'])
        self.food = food
        spell_of = {r['ID']: r for r in t['itemeffect']}
        self.uses = {}
        for r in t['itemxitemeffect']:
            e = spell_of.get(r['ItemEffectID'])
            if e and e.get('TriggerType', '0') == '0':
                self.uses.setdefault(int(r['ItemID']), []).append(int(e['SpellID']))
        self.names = {}
        for r in t['spellname']:
            self.names.setdefault(r['Name_lang'], []).append(int(r['ID']))

    def level(self, item):
        return int(self.sparse[item]['RequiredLevel'])

    def aura(self, item):
        """The use spell that applies an aura."""
        for s in self.uses.get(item, []):
            if any(e['Effect'] == '6' and e['EffectAura'] != '0' for e in self.effects.get(s, [])):
                return s
        return None

    def why_not(self, item, kind):
        """Why an item doesn't do what a need of this kind asks, or None."""
        if item not in self.items or item not in self.sparse:
            return 'is not in the client'
        uses = self.uses.get(item, [])
        if kind in ('aura', 'flask') and not self.aura(item):
            return 'applies no aura'
        if kind == 'food' and not buffs.triggered(uses, self.effects) & self.food:
            return 'gives no combat food buff'
        if kind == 'weapon' and not any(e['Effect'] in ENCHANTS for s in uses for e in self.effects.get(s, [])):
            return 'enchants no weapon'
        return None


def groups(apo):
    """The weaker items, by group: {name: [ids]}, best first, and which weapon
    each coating fits: {id: "sharp", "blunt", "any", "staff", "dagger", "sword"}."""
    out, fits = {}, {}
    pvp = {int(k) for k in apo['ZONE_RESTRICTED_ITEMS']}
    for need, stat in STAT.items():
        rows = [e for e in apo['ELIXIR_CATALOG'] if not e['flask'] and stat in e['stats']]
        out[need] = [e['id'] for e in sorted(rows, key=lambda e: (-e['stats'][stat], -e['level'], e['id']))]
    for stat, rows in apo['BUFF_FOOD_BY_STAT'].items():
        out['food_' + stat.lower()] = [e['id'] for e in rows if e['id'] not in pvp]
    for kind in ('wizard', 'mana'):
        out['oil_' + kind] = [e['id'] for e in apo['OILS'] if e['kind'] == kind]
    out['stone'] = [e['id'] for k in ('sharp', 'blunt', 'any') for e in apo['STONES'][k]]
    for k, rows in apo['STONES'].items():
        fits.update({e['id']: k for e in rows})
    for family, rows in apo['POISONS'].items():
        out['poison_' + family] = [e['id'] for e in rows]
    scrolls = [e for e in apo['MAGE_SCROLLS'] if e['kind'] == 'imbue']
    out['scroll'] = [e['id'] for e in scrolls]
    fits.update({e['id']: e['weapon'] for e in scrolls})
    out['mana'] = [i for i in apo['MANA_ITEMS'] if i not in pvp]
    out['healthstone'] = [e['id'] for e in apo['HEALTHSTONE_ITEMS']]
    return out, fits


def groups_of(need, ids, weaker):
    """The groups that hold a need's weaker items. A flask has none: a tank's
    flask isn't a weaker one of a mage's."""
    if need in STAT:
        return [need]
    prefixes = {'food': ('food_',), 'weapon': ('oil_', 'stone', 'poison_', 'scroll'), 'potion': ('mana',)}
    if need not in prefixes:
        return []
    names = [n for n in weaker if n.startswith(prefixes[need])]
    out = [n for i in ids for n in names if i in weaker[n] or UNSCANNED.get(i) == n]
    if need == 'food' and not out:
        sys.exit('a food list with no stat: %s' % ids)
    return list(dict.fromkeys(out))


def compute(guides, apo, client, build):
    excluded = {int(i) for i in guides['excluded']}
    names = {int(i): n for i, n in guides['names'].items()}
    weaker, fits = groups(apo)
    problems = []

    def checked(ids, kind, where):
        for i in ids:
            why = client.why_not(i, kind)
            if why:
                problems.append('%s: %d %s %s' % (where, i, names.get(i, ''), why))
        return ids

    trees = {bg: line for line, bg in BACKGROUNDS.items()}
    tree_of = {}
    for bg, spec in TREES.items():
        cls = next(c for c in CLASSES if bg.upper().startswith(c))
        tree_of['%s.%s' % (cls, spec)] = trees[bg]

    lists, used = [], set()
    for s in guides['specs']:
        key = '%s.%s' % (s['class'], s['spec'])
        extras = set(s.get('extras', []))
        rows = []
        for need, ids in s['needs'].items():
            if need not in KIND:
                sys.exit('%s: no need named %s' % (key, need))
            ids = [i for i in ids if i not in excluded]
            for i in ids:
                have = client.sparse.get(i, {}).get('Display_lang')
                if have != names.get(i):
                    problems.append('%s %s: %d is %s, not %s' % (key, need, i, have, names.get(i)))
            checked(ids, KIND[need], key + ' ' + need)
            more = groups_of(need, ids, weaker)
            used.update(more)
            rows.append((need, ids, more, need in extras))
        if not any(r[0] == 'healthstone' for r in rows):
            rows.append(('healthstone', [], ['healthstone'], False))
            used.add('healthstone')
        guide = list(s['needs'])

        def place(r):
            i = ORDER[r[0]]
            on = dict((k, d) for k, _, d in NEEDS)[r[0]] and not r[3]
            elixir = i in ELIXIRS
            return (not on, ORDER['spellpower'] if elixir else i, guide.index(r[0]) if elixir else 0)
        rows.sort(key=place)
        lists.append((key, rows))
    have, want = {k for k, _ in lists}, set(tree_of) | {'DRUID.feraltank'}
    if have != want:
        sys.exit('lists missing or unknown: %s' % ', '.join(sorted(have ^ want)))

    for g in used:
        kind = ('food' if g.startswith('food_') else 'weapon' if g.startswith(('oil_', 'stone', 'poison_', 'scroll'))
                else 'bags' if g in ('mana', 'healthstone') else KIND[g])
        checked(weaker[g], kind, 'Apotheca ' + g)
    if problems:
        sys.exit('items to look at:\n  ' + '\n  '.join(problems))

    # Any combat food, for a character whose spec can't be read.
    any_food = []
    for _, rows in lists:
        for need, ids, more, _ in rows:
            if need == 'food':
                any_food += ids + [i for g in more for i in weaker[g]]
    any_food = sorted(set(any_food), key=lambda i: (-client.level(i), i))
    weaker['food_any'] = any_food
    used.add('food_any')

    items = set()
    for _, rows in lists:
        for _, ids, _, _ in rows:
            items.update(ids)
    for g in used:
        items.update(weaker[g])
    spirit = []
    for n in SPIRIT:
        if not client.names.get(n):
            sys.exit('no spell named %r at %s' % (n, build))
        spirit += client.names[n]
    return {
        'build': build, 'read': guides['read'],
        'items': [(i, client.level(i), client.aura(i), fits.get(i), client.sparse[i]['Display_lang'])
                  for i in sorted(items)],
        'flasks': sorted(s for s in apo['ALL_FLASK_SPELLS'] if s != NOT_A_FLASK),
        'spirit': sorted(spirit),
        'groups': [(g, weaker[g]) for g in sorted(used)],
        'trees': sorted((line, key) for key, line in tree_of.items()),
        'lists': lists,
    }


def lua_list(ids):
    return '{ ' + ', '.join(str(i) for i in ids) + ' }' if ids else '{}'


def wrap(head, ids, indent='        '):
    """`head = { ids }`, 16 ids a line."""
    if len(ids) <= 16:
        return ['    %s = %s,' % (head, lua_list(ids))]
    out = ['    %s = {' % head]
    for i in range(0, len(ids), 16):
        out.append(indent + ', '.join(str(x) for x in ids[i:i + 16]) + ',')
    return out + ['    },']


def text_of(d):
    L = [
        '-- ConsumablesData.lua: generated by Tools/raid_consumables.py, never edited by hand.',
        '-- Each spec\'s consumables (#197, docs/RAID-HELPERS.md section 10.4): what Wowhead\'s',
        '-- guides list (Tools/consumable_guides.json), then the weaker items of the same kind',
        '-- from Apotheca\'s data, checked against Forever\'s client tables, ' + d['build'] + '.',
        '',
        'ParsePartout = ParsePartout or {}',
        '',
        'ParsePartout.ConsumablesData = {',
        '    BUILD = "%s",' % d['build'],
        '    READ = "%s",   -- when the guides were last read' % d['read'],
        '    -- Every need: its kind (aura, flask, food, weapon, bags) and its default tick.',
        '    NEEDS = {',
    ]
    for k, kind, on in NEEDS:
        L.append('        %s = { kind = "%s", on = %s },' % (k, kind, 'true' if on else 'false'))
    L += ['    },', '    FLASKS = ' + '{ ' + ', '.join('[%d] = true' % i for i in d['flasks']) + ' },',
          '    -- Divine Spirit and Prayer of Spirit: a spirit elixir adds nothing to them.',
          '    SPIRIT = ' + '{ ' + ', '.join('[%d] = true' % i for i in d['spirit']) + ' },',
          '    -- [item] = { required level, the aura of its use spell or false, the weapon it fits }.',
          '    ITEMS = {']
    for i, level, aura, fit, name in d['items']:
        L.append('        [%d] = { %d, %s%s },  -- %s' % (i, level, aura or 'false', ', "%s"' % fit if fit else '', name))
    L += ['    },', '    -- The weaker items by group, best first.', '    MORE = {']
    for g, ids in d['groups']:
        L += ['    ' + x for x in wrap(g, ids)]
    L += ['    },', '    -- A talent tree\'s skill line, and its list.', '    TREES = {']
    for line, key in d['trees']:
        L.append('        [%d] = "%s",' % (line, key))
    L += ['    },', '    -- Each list\'s needs, in order: the need, the guide\'s items, the groups of weaker',
          '    -- ones, and true for a need that is only an extra on this list.', '    LISTS = {']
    for key, rows in d['lists']:
        L.append('        ["%s"] = {' % key)
        for need, ids, more, extra in rows:
            L.append('            { "%s", %s, { %s }%s },' % (need, lua_list(ids), ', '.join('"%s"' % m for m in more),
                                                             ', true' if extra else ''))
        L.append('        },')
    return '\n'.join(L + ['    },', '}']).replace('{  }', '{}') + '\n'


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--check', action='store_true', help='exit 1 if ConsumablesData.lua is out of date')
    args = ap.parse_args()
    build, food = buffs_data()
    with open(GUIDES, encoding='utf-8') as f:
        guides = json.load(f)
    text = text_of(compute(guides, apotheca(), Client({t: buffs.table(t, build) for t in TABLES}, food), build))
    if args.check:
        try:
            with open(OUT, encoding='utf-8') as f:
                have = f.read()
        except FileNotFoundError:
            have = ''
        if have != text:
            print('ConsumablesData.lua is out of date (build %s): run python Tools/raid_consumables.py' % build)
            sys.exit(1)
        print('ConsumablesData.lua is up to date (build %s)' % build)
        return
    with open(OUT, 'w', encoding='utf-8', newline='') as f:
        f.write(text)
    print('wrote %s (build %s)' % (OUT, build))


if __name__ == '__main__':
    main()
