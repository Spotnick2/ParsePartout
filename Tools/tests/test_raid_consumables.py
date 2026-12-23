"""Tools/raid_consumables.py (#197): the lists, their order, the weaker items,
the levels, and each reason to stop. The real guides' file for the lists,
invented tables and an invented Apotheca for the rest."""
import copy
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
import raid_consumables as data  # noqa: E402

FOOD_BUFF = 900
# id: (name, level, effects of its use spell: [(Effect, EffectAura, trigger)])
AURA, ENCHANT, NOTHING = [('6', '29', 0)], [('54', '0', 0)], [('30', '0', 0)]
ITEMS = {
    1: ('Best Agility', 46, AURA), 2: ('Weaker Agility', 18, AURA), 3: ('Weakest Agility', 2, AURA),
    4: ('Big Steak', 45, [('6', '227', FOOD_BUFF)]), 5: ('Small Steak', 5, [('6', '227', FOOD_BUFF)]),
    6: ('Wizard Oil', 40, ENCHANT), 7: ('Sharp Stone', 35, ENCHANT), 8: ('Blunt Stone', 35, ENCHANT),
    9: ('Rune', 0, NOTHING), 10: ('Healthstone', 48, NOTHING), 11: ('Biscuit', 5, NOTHING),
    12: ('Flask', 50, AURA), 13: ('Other Flask', 50, AURA), 14: ('Battleground Steak', 1, NOTHING),
    20747: ('Lesser Mana Oil', 40, ENCHANT), 15: ('Minor Mana Oil', 20, ENCHANT),
}
APO = {
    'ELIXIR_CATALOG': [
        {'id': 3, 'flask': False, 'level': 2, 'stats': {'agility': 4}},
        {'id': 1, 'flask': False, 'level': 46, 'stats': {'agility': 25}},
        {'id': 2, 'flask': False, 'level': 18, 'stats': {'agility': 8}},
        {'id': 12, 'flask': True, 'level': 50, 'stats': {'agility': 99}},
        {'id': 13, 'flask': True, 'level': 50, 'stats': {'maxMana': 1}}],
    'BUFF_FOOD_BY_STAT': {'agility': [{'id': 4}, {'id': 5}, {'id': 14}]},
    'ALL_FLASK_SPELLS': [17624, 1012],
    'OILS': [{'id': 6, 'kind': 'wizard'}, {'id': 15, 'kind': 'mana'}],
    'STONES': {'sharp': [{'id': 7}], 'blunt': [{'id': 8}], 'any': []},
    'POISONS': {}, 'MAGE_SCROLLS': [], 'HEALTHSTONE_ITEMS': [{'id': 10}], 'MANA_ITEMS': [],
    'ZONE_RESTRICTED_ITEMS': {'14': 'pvp'},
}
with open(data.GUIDES, encoding='utf-8') as f:
    REAL = json.load(f)


def tables(items):
    t = {k: [] for k in data.TABLES}
    for i, (name, level, effects) in items.items():
        spell = 1000 + i
        t['itemsparse'].append({'ID': str(i), 'Display_lang': name, 'RequiredLevel': str(level)})
        t['item'].append({'ID': str(i)})
        t['itemeffect'].append({'ID': str(i), 'SpellID': str(spell), 'TriggerType': '0'})
        t['itemxitemeffect'].append({'ItemID': str(i), 'ItemEffectID': str(i)})
        for e, a, trigger in effects:
            t['spelleffect'].append({'SpellID': str(spell), 'Effect': e, 'EffectAura': a, 'EffectTriggerSpell': str(trigger)})
    t['spellname'] = [{'ID': str(700 + n), 'Name_lang': s} for n, s in enumerate(data.SPIRIT)]
    return t


class Lists(unittest.TestCase):
    def setUp(self):
        # Every real list, all with one invented need, then the one under test.
        self.guides = {'read': '2026-01-01', 'excluded': {}, 'names': {str(i): v[0] for i, v in ITEMS.items()},
                       'specs': [{'class': s['class'], 'spec': s['spec'], 'needs': {'agility': [1]}} for s in REAL['specs']]}
        self.items, self.apo = copy.deepcopy(ITEMS), copy.deepcopy(APO)
        self.food = {FOOD_BUFF}
        self.set({'food': [4]})

    def set(self, needs, **more):
        self.guides['specs'][0].update(needs=needs, **more)

    def run_it(self):
        return data.compute(self.guides, self.apo, data.Client(tables(self.items), self.food), 'test')

    def rows(self):
        return self.run_it()['lists'][0][1]

    def refused(self, part):
        with self.assertRaises(SystemExit) as c:
            self.run_it()
        self.assertIn(part, str(c.exception))

    def test_the_real_file_has_every_list(self):
        keys = {'%s.%s' % (s['class'], s['spec']) for s in REAL['specs']}
        self.assertEqual((len(REAL['specs']), len(keys)), (28, 28))
        self.assertIn('DRUID.feraltank', keys)
        self.assertIn('ROGUE.combat', keys)
        self.assertEqual(len(self.run_it()['trees']), 27)

    def test_a_missing_list_is_refused(self):
        gone = self.guides['specs'].pop()
        self.refused('%s.%s' % (gone['class'], gone['spec']))

    def test_the_order_and_the_healthstone(self):
        self.set({'rune': [9], 'strength': [1], 'agility': [1], 'weapon': [6], 'food': [4], 'flask': [12]})
        # Flask, food, weapon; the elixirs as the guide has them; then what isn't ticked: Healthstone, extras.
        self.assertEqual([r[0] for r in self.rows()],
                         ['flask', 'food', 'weapon', 'strength', 'agility', 'healthstone', 'rune'])

    def test_a_lists_own_extra_goes_last(self):
        self.set({'agility': [1], 'strength': [1]}, extras=['agility'])
        self.assertEqual([(r[0], r[3]) for r in self.rows()],
                         [('strength', False), ('agility', True), ('healthstone', False)])

    def test_the_weaker_items(self):
        self.set({'agility': [2], 'food': [4], 'weapon': [7], 'flask': [12]})
        out = self.run_it()
        more = dict(out['groups'])
        rows = {r[0]: r for r in out['lists'][0][1]}
        self.assertEqual(rows['agility'][2], ['agility'])
        self.assertEqual(more['agility'], [1, 2, 3])          # best first, no flask
        self.assertEqual(more['food_agility'], [4, 5])        # no battleground food
        self.assertEqual(more['stone'], [7, 8])               # every kind, by weapon
        self.assertEqual(rows['flask'][2], [])                # another flask isn't a weaker one
        self.assertEqual(more['food_any'], [4, 5])
        fits = {i[0]: i[3] for i in out['items']}
        self.assertEqual((fits[7], fits[8], fits[1]), ('sharp', 'blunt', None))
        self.assertEqual({i[0]: i[1] for i in out['items']}[2], 18)

    def test_an_oil_the_scan_missed_has_its_weaker_ones(self):
        self.set({'weapon': [20747], 'food': [4]})
        self.assertEqual({r[0]: r[2] for r in self.rows()}['weapon'], ['oil_mana'])

    def test_petrification_is_no_flask(self):
        self.assertEqual(self.run_it()['flasks'], [1012])

    def test_an_excluded_item_is_dropped(self):
        self.set({'food': [4, 11]})
        self.refused('11 Biscuit gives no combat food buff')
        self.guides['excluded'] = {'11': 'restores health'}
        self.assertEqual({r[0]: r[1] for r in self.rows()}['food'], [4])

    def test_each_reason_to_stop(self):
        for needs, why in (({'agility': [6]}, 'applies no aura'), ({'flask': [9]}, 'applies no aura'),
                           ({'food': [4], 'weapon': [1]}, 'enchants no weapon'), ({'luck': [1]}, 'no need named luck')):
            self.set(needs)
            self.refused(why)

    def test_a_gone_or_renamed_item_is_refused(self):
        self.guides['names']['4'] = 'Old Steak'
        self.refused('4 is Big Steak, not Old Steak')
        del self.items[4]
        self.refused('4 Old Steak is not in the client')

    def test_a_weaker_item_is_checked_too(self):
        self.items[5] = ('Small Steak', 5, NOTHING)
        self.refused('Apotheca food_agility: 5 Small Steak gives no combat food buff')

    def test_a_spirit_name_gone_is_refused(self):
        t = tables(self.items)
        t['spellname'] = t['spellname'][:1]
        with self.assertRaises(SystemExit):
            data.compute(self.guides, self.apo, data.Client(t, self.food), 'test')


if __name__ == '__main__':
    unittest.main()
