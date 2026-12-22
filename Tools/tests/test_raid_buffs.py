"""Tools/raid_buffs.py (#205): the class buffs by exact name, the food from its
three sources and its combat filter, and the refusals (a name with no id, a
hand-listed id gone or without a combat aura, an aura not classified).
Invented rows only."""
import contextlib
import io
import os
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
import raid_buffs as data  # noqa: E402


def spell(i, name):
    return {'ID': str(i), 'Name_lang': name}


def effect(s, aura, points='10', trigger='0', misc='0'):
    return {'SpellID': str(s), 'EffectAura': str(aura), 'EffectBasePointsF': points,
            'EffectTriggerSpell': str(trigger), 'EffectMiscValue_0': misc}


def item(i, cls, sub):
    return {'ID': str(i), 'ClassID': str(cls), 'SubclassID': str(sub)}


def tables(spells, effects, items=(), links=()):
    """`links`: (item id, spell id): an ItemEffect each, and its ItemXItemEffect row."""
    t = {'spellname': list(spells), 'spelleffect': list(effects), 'item': list(items),
         'itemeffect': [], 'itemxitemeffect': []}
    for n, (it, sp) in enumerate(links, start=1):
        t['itemeffect'].append({'ID': str(n), 'SpellID': str(sp)})
        t['itemxitemeffect'].append({'ID': str(n), 'ItemEffectID': str(n), 'ItemID': str(it)})
    return t


# One spell per class buff name, so none is missing.
BASE = [spell(1000 + i, n) for i, n in enumerate(n for _, _, names in data.NAMES + data.MINE for n in names)]
HAND = {9001: 'a hand-listed food'}
HAND_ROWS = ([spell(9001, 'Increased Agility')], [effect(9001, 29)])


class Run(unittest.TestCase):
    def setUp(self):
        self.hand = data.HAND
        data.HAND = HAND

    def tearDown(self):
        data.HAND = self.hand

    def run_rows(self, spells=(), effects=(), items=(), links=()):
        t = tables(BASE + HAND_ROWS[0] + list(spells), HAND_ROWS[1] + list(effects), items, links)
        return data.compute_rows(t, 'test')


class ClassBuffs(Run):
    def test_every_id_of_each_exact_name(self):
        buffs, _, _ = self.run_rows([spell(2001, 'Prayer of Fortitude'), spell(2002, 'Prayer of Fortitude Rank')])
        fort = dict((k, ids) for k, _, ids in buffs)['fortitude']
        self.assertIn(2001, fort)
        self.assertNotIn(2002, fort)
        self.assertEqual([(k, c) for k, c, _ in buffs],
                         [('fortitude', 'PRIEST'), ('wild', 'DRUID'), ('intellect', 'MAGE'), ('blessing', 'PALADIN'),
                          ('spirit', 'PRIEST')])

    def test_a_name_with_no_id_is_refused(self):
        t = tables([s for s in BASE if s['Name_lang'] != 'Gift of the Wild'] + HAND_ROWS[0], HAND_ROWS[1])
        with self.assertRaises(SystemExit):
            data.compute_rows(t, 'test')


class Food(Run):
    def test_a_combat_well_fed_stays_a_skill_one_goes(self):
        _, food, _ = self.run_rows(
            [spell(3001, 'Well Fed'), spell(3002, 'Well Fed'), spell(3003, 'Well Fed')],
            [effect(3001, 29), effect(3002, 30), effect(3003, 29, points='0')])
        self.assertIn(3001, food)
        self.assertNotIn(3002, food)          # a skill alone (the fishing food)
        self.assertNotIn(3003, food)          # a stat worth 0

    def test_a_food_items_trigger_with_another_name(self):
        # Chimaerok Chops: a Food & Drink item, its spell triggers the buff.
        _, food, _ = self.run_rows(
            [spell(4001, 'Food'), spell(4002, 'Increased Stamina')],
            [effect(4001, 84), effect(4001, 23, trigger=4002), effect(4002, 29)],
            [item(50, 0, 5)], [(50, 4001)])
        self.assertIn(4002, food)

    def test_any_item_that_eats_whatever_its_subclass(self):
        # Windblossom Berries: subclass 8, its spell eats then triggers.
        _, food, _ = self.run_rows(
            [spell(5001, 'Food'), spell(5002, 'Increased Stamina')],
            [effect(5001, 84), effect(5001, 0, trigger=5002), effect(5002, 29)],
            [item(51, 0, 8)], [(51, 5001)])
        self.assertIn(5002, food)

    def test_an_item_that_neither_eats_nor_is_food_brings_nothing(self):
        # An elixir: its spell triggers a stat, but it isn't food.
        _, food, _ = self.run_rows(
            [spell(6001, 'Elixir'), spell(6002, 'Increased Agility')],
            [effect(6001, 0, trigger=6002), effect(6002, 29)],
            [item(52, 0, 2)], [(52, 6001)])
        self.assertNotIn(6002, food)

    def test_a_trigger_two_levels_deep(self):
        _, food, _ = self.run_rows(
            [spell(7001, 'Food'), spell(7002, 'Step'), spell(7003, 'Increased Spirit')],
            [effect(7001, 84, trigger=7002), effect(7002, 0, trigger=7003), effect(7003, 29)],
            [item(53, 0, 5)], [(53, 7001)])
        self.assertIn(7003, food)

    def test_the_hand_list_is_kept(self):
        _, food, _ = self.run_rows()
        self.assertIn(9001, food)

    def test_a_hand_id_gone_or_without_a_combat_aura_is_refused(self):
        for spells, effects in (([], []), ([spell(9001, 'x')], [effect(9001, 4)])):
            t = tables(BASE + spells, effects)
            with self.assertRaises(SystemExit):
                data.compute_rows(t, 'test')

    def test_a_hand_id_with_armour_alone_is_kept(self):
        # 1319310: armour, no amount in the tables (#197).
        t = tables(BASE + [spell(9001, 'x')], [effect(9001, 674, points='0')])
        self.assertIn(9001, data.compute_rows(t, 'test')[1])

    def test_an_armour_well_fed_is_looked_at_by_hand(self):
        _, food, _ = self.run_rows([spell(3004, 'Well Fed')], [effect(3004, 674, points='0')])
        self.assertNotIn(3004, food)

    def test_an_aura_not_classified_is_refused(self):
        with self.assertRaises(SystemExit):
            self.run_rows([spell(8001, 'Well Fed')], [effect(8001, 29), effect(8001, 999)])

    def test_a_triggered_non_buff_is_no_candidate(self):
        # A poison a food triggers (aura 3): neither food nor a refusal.
        _, food, _ = self.run_rows(
            [spell(8101, 'Food'), spell(8102, 'Scorpid Poison')],
            [effect(8101, 84, trigger=8102), effect(8102, 3)],
            [item(54, 0, 5)], [(54, 8101)])
        self.assertNotIn(8102, food)


class Check(unittest.TestCase):
    def check(self, content):
        with tempfile.TemporaryDirectory() as d:
            out = os.path.join(d, 'BuffsData.lua')
            with open(out, 'wb') as f:
                f.write(content)
            with mock.patch.object(data, 'OUT', out), \
                    mock.patch.object(data, 'build_text', return_value='a\nb\n'), \
                    mock.patch.object(sys, 'argv', ['raid_buffs.py', '--build', '1.60.1.1', '--check']), \
                    contextlib.redirect_stdout(io.StringIO()):
                data.main()

    def test_a_crlf_checkout_is_current(self):
        self.check(b'a\nb\n')
        self.check(b'a\r\nb\r\n')

    def test_another_text_is_out_of_date(self):
        with self.assertRaises(SystemExit) as e:
            self.check(b'a\r\nc\r\n')
        self.assertEqual(e.exception.code, 1)


if __name__ == '__main__':
    unittest.main()
