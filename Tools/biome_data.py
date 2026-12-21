"""Generates Plugins/Raid/BiomeData.lua: the biomes of each dungeon and raid, and
the items with a bonus in one (#197; docs/RAID-HELPERS.md section 10.9).

There's no biome API. A biome is an AreaGroup: the areas an item's on-equip
spell requires (SpellCastingRequirements.RequiredAreasID), as GlassPanel's
Biome plugin found. The row only shows in an instance, so the instance's own
map id says where the player is, in any language.

Reads Forever's client tables from References/Forever/db (saved by the shared
wago.py, never the site), all of one build: the newest that has all six.

    python Tools/biome_data.py [--build 1.60.1.71427] [--check]

An instance's area: the one its Map row names (AreaTableID) when that area has
a biome, else the zones on its map. Zones that disagree stop the generator
unless HAND says which one is the instance's. A subzone with biomes of its own
(the Barrow Deeps' wings) is listed too: the row adds it by its name.

--check exits 1 when BiomeData.lua differs from what it would write.
"""
import argparse
import csv
import os
import re
import sys
from collections import defaultdict

DB = 'C:/Projects/WoW/References/Forever/db'
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(REPO, 'Plugins', 'Raid', 'BiomeData.lua')
TABLES = ('spellcastingrequirements', 'areagroupmember', 'areatable', 'map', 'itemeffect', 'itemxitemeffect')

# The biomes, in the order shown, by the AreaGroup their items require. The
# last two in the items' texts, volcanic and strongholds, have no group their
# spells require: the server decides them.
BIOMES = [('FOREST', 9161), ('DESERT', 9097), ('SWAMP', 9162), ('WASTELAND', 9163),
          ('SNOWY', 9164), ('MOUNTAIN', 9165), ('HAUNTED', 9202), ('CAVERN', 9324)]

# Maps that carry other places' zones too: the instance's own zone, 0 for none.
HAND = {
    36: 1581,      # Deadmines: The Deadmines, not Westfall
    3001: 16667,   # The Shaper's Terrace, not Bael Modan
    2832: 0,       # Nightmare Grove: ten outdoor zones
    2853: 0,       # Deadwind Pass: seven outdoor zones
}
INSTANCES = ('1', '2')      # Map.InstanceType: a dungeon, a raid
ON_EQUIP = '1'              # ItemEffect.TriggerType


def builds_of(table):
    out = set()
    for f in os.listdir(DB):
        m = re.match(r'forever-%s-(\d+\.\d+\.\d+\.\d+)\.csv$' % table, f)
        if m:
            out.add(m.group(1))
    return out


def newest_build():
    common = set.intersection(*(builds_of(t) for t in TABLES))
    if not common:
        sys.exit('no build has all of ' + ', '.join(TABLES))
    return max(common, key=lambda b: int(b.rsplit('.', 1)[1]))


def load(build):
    out = {}
    for t in TABLES:
        with open(os.path.join(DB, 'forever-%s-%s.csv' % (t, build)), encoding='utf-8', newline='') as f:
            out[t] = list(csv.DictReader(f))
    return out


def area_biomes(t):
    """{area id: {biome keys}}; a group with no area stops it."""
    keys = {str(g): k for k, g in BIOMES}
    out, seen = defaultdict(set), set()
    for r in t['areagroupmember']:
        if r['AreaGroupID'] in keys:
            out[int(r['AreaID'])].add(keys[r['AreaGroupID']])
            seen.add(keys[r['AreaGroupID']])
    gone = [k for k, _ in BIOMES if k not in seen]
    if gone:
        sys.exit('no area left in ' + ', '.join(gone) + ': the biome moved?')
    return out


def instances(t, biomes):
    """({map: keys}, {map: {subzone: keys}}, {map: name})."""
    on_map = defaultdict(list)
    for r in t['areatable']:
        on_map[int(r['ContinentID'])].append((int(r['ID']), int(r['ParentAreaID'])))
    whole, parts, names = {}, {}, {}
    for r in t['map']:
        if r['InstanceType'] not in INSTANCES:
            continue
        i, link = int(r['ID']), int(r['AreaTableID'])
        here = on_map[i]
        if i in HAND:
            keys = biomes.get(HAND[i], set())
        elif biomes.get(link):
            keys = biomes[link]
        else:
            sets = {frozenset(biomes.get(a, ())) for a, parent in here if parent == 0}
            if len(sets) > 1:
                sys.exit('map %d (%s): its zones have different biomes; say which is its own in HAND'
                         % (i, r['MapName_lang']))
            keys = set(sets.pop()) if sets else set()
        sub = {a: biomes[a] for a, parent in here if parent != 0 and biomes.get(a)}
        if keys:
            whole[i] = keys
        if sub:
            parts[i] = sub
        if keys or sub:
            names[i] = r['MapName_lang']
    return whole, parts, names


def items(t):
    """{item id: biome key}: an on-equip spell that needs a biome."""
    keys = {str(g): k for k, g in BIOMES}
    spells = {r['SpellID']: keys[r['RequiredAreasID']] for r in t['spellcastingrequirements']
              if r['RequiredAreasID'] in keys}
    effects = {r['ID']: r for r in t['itemeffect']}
    out = {}
    for r in t['itemxitemeffect']:
        e = effects.get(r['ItemEffectID'])
        if not e or e['TriggerType'] != ON_EQUIP or e['SpellID'] not in spells:
            continue
        item, key = int(r['ItemID']), spells[e['SpellID']]
        if out.get(item, key) != key:
            sys.exit('item %d needs two biomes' % item)
        out[item] = key
    return out


def build_text(t, build):
    biomes = area_biomes(t)
    whole, parts, names = instances(t, biomes)

    def text(keys):
        return '{ ' + ', '.join('"%s"' % k for k, _ in BIOMES if k in keys) + ' }'
    out = ['-- BiomeData.lua: generated by Tools/biome_data.py, never edited by hand.',
           '-- The biomes of each dungeon and raid, by its map id, those of a raid\'s',
           '-- wings, by their area id, and the items with a bonus in a biome (#197,',
           '-- docs/RAID-HELPERS.md section 10.9). Pure data.',
           '-- Sources: Forever\'s client tables SpellCastingRequirements, AreaGroupMember,',
           '-- AreaTable, Map, ItemEffect and ItemXItemEffect, ' + build + '.',
           '', 'local _, ns = ...', 'if not ns.ok then return end', '',
           'ns.BiomeData = {',
           '    BUILD = "%s",' % build,
           '    ORDER = ' + text({k for k, _ in BIOMES}) + ',',
           '    MAPS = {']
    out += ['        [%d] = %s,  -- %s' % (i, text(whole[i]), names[i]) for i in sorted(whole)]
    out += ['    },', '    WINGS = {']
    for i in sorted(parts):
        out.append('        [%d] = {  -- %s' % (i, names[i]))
        out += ['            [%d] = %s,' % (a, text(parts[i][a])) for a in sorted(parts[i])]
        out.append('        },')
    out += ['    },', '    ITEMS = {']
    found = items(t)
    out += ['        [%d] = "%s",' % (i, found[i]) for i in sorted(found)]
    return '\n'.join(out + ['    },', '}', ''])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--build', help='the tables\' build (default: the newest that has all six)')
    ap.add_argument('--check', action='store_true', help='exit 1 if BiomeData.lua is out of date')
    args = ap.parse_args()
    build = args.build or newest_build()
    text = build_text(load(build), build)
    if args.check:
        try:
            current = open(OUT, encoding='utf-8', newline='').read().replace('\r\n', '\n')
        except FileNotFoundError:
            current = ''
        if current != text:
            print('BiomeData.lua is out of date: run python Tools/biome_data.py')
            sys.exit(1)
        print('BiomeData.lua is current')
        return
    with open(OUT, 'w', encoding='utf-8', newline='\n') as f:
        f.write(text)
    print('wrote', OUT)


if __name__ == '__main__':
    main()
