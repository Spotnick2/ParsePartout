"""Tools/biome_data.py (#197): each instance's biomes, a raid's wings, the items,
and each reason to stop. Invented rows only."""
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
import biome_data as data  # noqa: E402

GROUP = dict(data.BIOMES)


def world(areas, maps, items=()):
    """areas: {id: (map, parent, [keys])}; maps: {id: (type, link)};
    items: [(item, trigger, group)]. One spare area keeps every biome alive."""
    areas = dict(areas)
    areas[999999] = (0, 0, list(GROUP))
    t = {k: [] for k in data.TABLES}
    for a, (m, parent, keys) in areas.items():
        t['areatable'].append({'ID': str(a), 'ContinentID': str(m), 'ParentAreaID': str(parent)})
        t['areagroupmember'] += [{'AreaID': str(a), 'AreaGroupID': str(GROUP[k])} for k in keys]
    for i, (kind, link) in maps.items():
        t['map'].append({'ID': str(i), 'InstanceType': kind, 'AreaTableID': str(link), 'MapName_lang': 'Map %d' % i})
    for n, (item, trigger, group) in enumerate(items, 1):
        t['itemxitemeffect'].append({'ItemID': str(item), 'ItemEffectID': str(n)})
        t['itemeffect'].append({'ID': str(n), 'TriggerType': trigger, 'SpellID': str(500 + n)})
        t['spellcastingrequirements'].append({'SpellID': str(500 + n), 'RequiredAreasID': str(group)})
    return t


def read(t):
    whole, parts, _ = data.instances(t, data.area_biomes(t))
    return whole, parts


class Instances(unittest.TestCase):
    def test_the_maps_own_area_wins(self):
        # Blackrock Depths' case: the zone on its map isn't the one it names.
        t = world({1: (0, 0, ['CAVERN']), 2: (50, 0, [])}, {50: ('1', 1)})
        self.assertEqual(read(t), ({50: {'CAVERN'}}, {}))

    def test_else_the_zone_on_the_map(self):
        t = world({2: (50, 0, ['HAUNTED', 'FOREST'])}, {50: ('2', 0), 51: ('2', 0)})
        self.assertEqual(read(t), ({50: {'HAUNTED', 'FOREST'}}, {}))

    def test_a_named_area_without_a_biome_leaves_it_to_the_zone(self):
        t = world({1: (0, 0, []), 2: (50, 0, ['DESERT'])}, {50: ('1', 1)})
        self.assertEqual(read(t)[0], {50: {'DESERT'}})

    def test_the_world_and_battlegrounds_are_left_out(self):
        t = world({2: (50, 0, ['DESERT']), 3: (51, 0, ['DESERT'])}, {50: ('0', 0), 51: ('3', 0)})
        self.assertEqual(read(t), ({}, {}))

    def test_a_wing_has_its_own(self):
        t = world({2: (50, 0, ['CAVERN']), 3: (50, 2, ['SNOWY']), 4: (50, 2, [])}, {50: ('2', 0)})
        self.assertEqual(read(t), ({50: {'CAVERN'}}, {50: {3: {'SNOWY'}}}))

    def test_zones_that_disagree_stop_it(self):
        with self.assertRaises(SystemExit):
            read(world({2: (50, 0, ['CAVERN']), 3: (50, 0, [])}, {50: ('1', 0)}))

    def test_unless_named_by_hand(self):
        t = world({1581: (36, 0, ['CAVERN']), 3: (36, 0, [])}, {36: ('1', 0)})
        self.assertEqual(read(t)[0], {36: {'CAVERN'}})
        t = world({3: (2832, 0, ['DESERT']), 4: (2832, 0, [])}, {2832: ('2', 0)})
        self.assertEqual(read(t)[0], {})

    def test_a_biome_with_no_area_left_stops_it(self):
        t = world({}, {})
        t['areagroupmember'] = [r for r in t['areagroupmember'] if r['AreaGroupID'] != str(GROUP['SNOWY'])]
        with self.assertRaises(SystemExit):
            data.area_biomes(t)


class Items(unittest.TestCase):
    def test_only_an_equip_bonus_in_a_biome(self):
        t = world({}, {}, [(1, '1', GROUP['SNOWY']), (2, '0', GROUP['SNOWY']), (3, '1', 77)])
        self.assertEqual(data.items(t), {1: 'SNOWY'})

    def test_two_biomes_stop_it(self):
        with self.assertRaises(SystemExit):
            data.items(world({}, {}, [(1, '1', GROUP['SNOWY']), (1, '1', GROUP['DESERT'])]))

    def test_the_file_is_in_the_shown_order(self):
        text = data.build_text(world({2: (50, 0, ['HAUNTED', 'FOREST'])}, {50: ('2', 0)}), 'x')
        self.assertIn('[50] = { "FOREST", "HAUNTED" },  -- Map 50', text)


if __name__ == '__main__':
    unittest.main()
