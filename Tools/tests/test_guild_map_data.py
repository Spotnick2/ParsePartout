"""Tools/guild_map_data.py (#173): which maps are kept, and the two refusals (a
map with no single area, one area on two maps). Invented rows only."""
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
import guild_map_data as data  # noqa: E402


def a_map(i, parent, kind='3', system='0'):
    return {'ID': i, 'ParentUiMapID': parent, 'Type': kind, 'System': system, 'Name_lang': 'Map ' + i}


def area(m, a):
    return {'UiMapID': m, 'AreaID': a}


WORLD = [a_map('947', '0', '1'), a_map('10', '947', '2')]


class Zones(unittest.TestCase):
    def test_the_worlds_zones_by_id(self):
        maps = WORLD + [a_map('12', '10'), a_map('11', '10')]
        rows = [area('11', '1'), area('11', '0'), area('12', '2'), area('12', '2')]
        self.assertEqual(data.zones(maps, rows), [(11, 1, 'Map 11'), (12, 2, 'Map 12')])

    def test_a_taxi_copy_and_a_map_elsewhere_are_left_out(self):
        maps = WORLD + [a_map('11', '10'), a_map('13', '10', system='1'), a_map('14', '99'), a_map('15', '15')]
        rows = [area('11', '1'), area('13', '1'), area('14', '4'), area('15', '5')]
        self.assertEqual(data.zones(maps, rows), [(11, 1, 'Map 11')])

    def test_no_single_area_is_refused(self):
        maps = WORLD + [a_map('11', '10')]
        for rows in ([], [area('11', '1'), area('11', '2')]):
            with self.assertRaises(SystemExit):
                data.zones(maps, rows)

    def test_one_area_on_two_maps_is_refused(self):
        with self.assertRaises(SystemExit):
            data.zones(WORLD + [a_map('11', '10'), a_map('12', '10')], [area('11', '1'), area('12', '1')])


if __name__ == '__main__':
    unittest.main()
