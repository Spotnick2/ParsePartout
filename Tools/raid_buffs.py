"""Generates Plugins/Raid/BuffsData.lua: the spell ids the ready check's
report looks for (#205; docs/RAID-HELPERS.md section 9.1).

Reads Forever's client tables from References/Forever/db (saved by the shared
wago.py, never the site), all of one build: SpellName, SpellEffect, Item,
ItemEffect and ItemXItemEffect.

    python Tools/raid_buffs.py [--build 1.60.1.71542] [--check]

The class buffs: every spell whose English name is exactly one of NAMES' or MINE's (a
name with no id stops the generator: a rename to look at). A spell sharing
the name that isn't the buff can only make a member look buffed, never
missing.

The food (the owner, 2026-12-19: combat food only). Candidates from three
sources:
  - every spell named exactly "Well Fed";
  - every spell a food's spell triggers (SpellEffect's EffectTriggerSpell,
    three levels deep). A food is an item of the Food & Drink subclass
    (class 0, subclass 5), or any item whose spell eats or drinks (an aura
    84 or 85), whatever its subclass (Windblossom Berries, subclass 8);
  - HAND, the foods whose buff the server applies with no link in the tables.
A candidate stays when one of its auras is a combat stat (COMBAT) above 0.
Every candidate's auras must be known (COMBAT or OTHER), or the generator
stops: a new build's food is looked at, not guessed. A HAND id that is gone
or has neither a combat aura nor armour stops it too.

--check exits 1 when BuffsData.lua differs from what it would write.
"""
import argparse
import csv
import os
import re
import sys

DB = 'C:/Projects/WoW/References/Forever/db'
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(REPO, 'Plugins', 'Raid', 'BuffsData.lua')
TABLES = ('spellname', 'spelleffect', 'item', 'itemeffect', 'itemxitemeffect')

# The class buffs, in the report's order: key, the class that casts it, names.
NAMES = [
    ('fortitude', 'PRIEST', ['Power Word: Fortitude', 'Prayer of Fortitude']),
    ('wild', 'DRUID', ['Mark of the Wild', 'Gift of the Wild']),
    ('intellect', 'MAGE', ['Arcane Intellect', 'Arcane Brilliance']),
    ('blessing', 'PALADIN', ['Blessing of Might', 'Blessing of Wisdom', 'Blessing of Kings',
                             'Greater Blessing of Might', 'Greater Blessing of Wisdom',
                             'Greater Blessing of Kings']),
]
# Only for the player's own buffs (#198): the chat report keeps to NAMES.
MINE = [
    ('spirit', 'PRIEST', ['Divine Spirit', 'Prayer of Spirit']),
]
WELL_FED = 'Well Fed'
FOOD_CLASS, FOOD_SUBCLASS = '0', '5'
EATS = {'84', '85'}           # SPELL_AURA_MOD_REGEN, MOD_POWER_REGEN: eating, drinking
DEPTH = 3
# Foods whose buff the server applies with no link in the tables.
HAND = {
    18192: 'Grilled Squid, Increased Agility',
    18194: 'Nightfin Soup, Mana Regeneration',
    22730: 'Runn Tum Tuber Surprise, Increased Intellect',
    29040: 'Fizzy Energy Drink, mana per 5 (#197)',
    1319310: 'Plated Armorfish, 150 armour, its amount set by the server (#197)',
}
# A stat, mana per 5, spell damage, healing, attack power, ranged attack
# power, crit.
COMBAT = {'29', '24', '13', '135', '99', '124', '290'}
# Forever's armour (the defence elixirs have it). A candidate with it alone is
# looked at by hand: 1319310 has no amount in the tables.
ARMOR = {'674'}
# Known and not a combat stat: none, a dummy, a trigger, a skill, speed,
# eating and drinking.
OTHER = {'0', '4', '23', '30', '42', '84', '85', '129', '226', '227'} | ARMOR


def table(name, build):
    with open(os.path.join(DB, 'forever-%s-%s.csv' % (name, build)), encoding='utf-8', newline='') as f:
        return list(csv.DictReader(f))


def newest_build():
    have = {}
    for f in os.listdir(DB):
        m = re.match(r'forever-([a-z]+)-(\d+\.\d+\.\d+\.(\d+))\.csv$', f)
        if m and m.group(1) in TABLES:
            have.setdefault((int(m.group(3)), m.group(2)), set()).add(m.group(1))
    complete = [k for k, v in have.items() if v == set(TABLES)]
    if not complete:
        sys.exit('no build with all of %s in %s' % (', '.join(TABLES), DB))
    return max(complete)[1]


def effects_by_spell(rows):
    out = {}
    for r in rows:
        out.setdefault(int(r['SpellID']), []).append(r)
    return out


def value(e):
    try:
        return float(e.get('EffectBasePointsF') or e.get('EffectBasePoints') or 0)
    except ValueError:
        return 0.0


def combat(effects):
    return any(e['EffectAura'] in COMBAT and value(e) > 0 for e in effects)


def food_spells(items, item_effects, links, effects):
    """The spells of every food item."""
    spell_of = {r['ID']: int(r['SpellID']) for r in item_effects}
    food_items = {r['ID'] for r in items if r['ClassID'] == FOOD_CLASS and r['SubclassID'] == FOOD_SUBCLASS}
    out = set()
    for r in links:
        s = spell_of.get(r['ItemEffectID'])
        if s is None:
            continue
        if r['ItemID'] in food_items or any(e['EffectAura'] in EATS for e in effects.get(s, [])):
            out.add(s)
    return out


def triggered(spells, effects):
    found, frontier = set(), set(spells)
    for _ in range(DEPTH):
        nxt = set()
        for s in frontier:
            for e in effects.get(s, []):
                t = int(e.get('EffectTriggerSpell') or 0)
                if t and t not in found:
                    found.add(t)
                    nxt.add(t)
        frontier = nxt
    return found


def compute(build):
    return compute_rows({t: table(t, build) for t in TABLES}, build)


def compute_rows(t, build):
    """The class buffs [(key, class, ids)], NAMES' then MINE's, the food ids, and each id's name,
    from the tables' rows (`t`, by table name)."""
    names = {}
    for r in t['spellname']:
        names.setdefault(r['Name_lang'], []).append(int(r['ID']))
    name_of = {i: n for n, ids in names.items() for i in ids}
    effects = effects_by_spell(t['spelleffect'])

    buffs = []
    for key, cls, wanted in NAMES + MINE:
        ids = set()
        for n in wanted:
            if not names.get(n):
                sys.exit('no spell named %r at %s' % (n, build))
            ids.update(names[n])
        buffs.append((key, cls, sorted(ids)))

    eats = food_spells(t['item'], t['itemeffect'], t['itemxitemeffect'], effects)
    candidates = set(names.get(WELL_FED, [])) | triggered(eats, effects)
    for i in HAND:
        if i not in effects or not (combat(effects[i]) or any(e['EffectAura'] in ARMOR for e in effects[i])):
            sys.exit('HAND id %d (%s) is gone or has no combat aura at %s' % (i, HAND[i], build))
    food, unknown = set(HAND), []
    for c in sorted(candidates):
        eff = effects.get(c, [])
        auras = {e['EffectAura'] for e in eff}
        if auras - COMBAT - OTHER:
            # A triggered spell that isn't a buff (a poison, a cleanse) is no
            # candidate unless it has a combat aura; a Well Fed always is.
            if name_of.get(c) == WELL_FED or combat(eff):
                unknown.append('%d %s: auras %s' % (c, name_of.get(c, '?'), ', '.join(sorted(auras - COMBAT - OTHER))))
            continue
        if combat(eff):
            food.add(c)
    if unknown:
        sys.exit('candidates with auras not classified (COMBAT or OTHER):\n  ' + '\n  '.join(unknown))
    return buffs, sorted(food), name_of


def build_text(build):
    buffs, food, name_of = compute(build)
    lines = [
        '-- BuffsData.lua: generated by Tools/raid_buffs.py, never edited by hand.',
        '-- The spell ids the ready check\'s report looks for (#205, docs/RAID-HELPERS.md',
        '-- section 9.1): each class buff\'s, by exact name, and the combat food buffs.',
        '-- Sources: Forever\'s client tables SpellName, SpellEffect, Item, ItemEffect and',
        '-- ItemXItemEffect, ' + build + '.',
        '',
        'local _, ns = ...',
        'if not ns.ok then return end',
        '',
        'ns.BuffsData = {',
        '    BUILD = "' + build + '",',
        '    -- In the report\'s order: the key, the class that casts it, its ids.',
        '    BUFFS = {',
    ]
    for n, (key, cls, ids) in enumerate(buffs):
        if n == len(NAMES):
            lines += ['    },', "    -- The player's own buffs besides (#198): never in the report.", '    MINE = {']
        lines.append('        { key = "%s", class = "%s", ids = {' % (key, cls))
        for i in ids:
            lines.append('            [%d] = true,  -- %s' % (i, name_of.get(i, '?')))
        lines.append('        } },')
    lines.append('    },')
    lines.append('    FOOD = {')
    for i in food:
        lines.append('        [%d] = true,  -- %s' % (i, name_of.get(i, '?')))
    lines.append('    },')
    lines.append('}')
    return '\n'.join(lines) + '\n'


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--build', help='the client build (default: the newest with every table)')
    ap.add_argument('--check', action='store_true', help='exit 1 if BuffsData.lua is out of date')
    args = ap.parse_args()
    build = args.build or newest_build()
    text = build_text(build)
    if args.check:
        try:
            with open(OUT, encoding='utf-8', newline='') as f:
                have = f.read().replace('\r\n', '\n')  # a CRLF checkout is current too
        except FileNotFoundError:
            have = ''
        if have != text:
            print('BuffsData.lua is out of date (build %s): run python Tools/raid_buffs.py' % build)
            sys.exit(1)
        print('BuffsData.lua is up to date (build %s)' % build)
        return
    with open(OUT, 'w', encoding='utf-8', newline='') as f:
        f.write(text)
    print('wrote %s (build %s)' % (OUT, build))


if __name__ == '__main__':
    main()
