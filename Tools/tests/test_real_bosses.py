"""Tools/real_bosses.py (#201): the list read and written, and each reason to stop."""
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
import real_bosses as data  # noqa: E402

HEAD = 'key,encounters,npcs,count,map,evidence\n'


class List(unittest.TestCase):
    def test_a_boss_with_two_encounters_and_two_corpses(self):
        rows = data.parse(HEAD + 'pair,5 9,70 71,1,109,reference\nsolo,6,80,3,230,measured\n')
        self.assertEqual(rows[0], {'key': 'pair', 'map': 109, 'encounters': [5, 9], 'npcs': [70, 71]})
        text = data.render(rows)
        for line in ('[5] = "pair",', '[9] = "pair",', '[71] = "pair",', 'solo = 230,', '[109] = true,', 'pair = true,'):
            self.assertIn('        ' + line, text)
        self.assertNotIn('solo = true', text)

    def test_what_stops_it(self):
        for rows in ('', 'Bad Key,1,2,1,230,x\n', 'a,,2,1,230,x\n', 'a,1,,1,230,x\n',
                     'a,1,2,1,230,x\nb,1,3,1,230,x\n', 'a,1,2,1,230,x\nb,3,2,1,230,x\n',
                     'a,1,2,1,230,x\na,3,4,1,230,x\n'):
            with self.assertRaises(SystemExit, msg=rows):
                data.parse(HEAD + rows)

    def test_what_the_client_showed_is_added(self):
        rows = data.complete(data.parse(HEAD + 'balnazzar,478,10813,1,329,reference\n'))
        text = data.render(rows)
        for line in ('[10812] = "balnazzar",', '[10813] = "balnazzar",', '[3503] = "cinder",', '[272561] = "vitrix",'):
            self.assertIn('        ' + line, text)
        self.assertNotIn('balnazzar = true', text)      # two ids, one corpse

    def test_the_list_catching_up_stops_it(self):
        base = 'balnazzar,478,10813,1,329,x\n'
        for rows in ('a,1,2,1,230,x\n', 'balnazzar,478,10813 10812,1,329,x\n', base + 'cinder,1,2,1,3001,x\n',
                     base + 'a,3503,2,1,3001,x\n', base + 'a,1,261974,1,3001,x\n'):
            with self.assertRaises(SystemExit, msg=rows):
                data.complete(data.parse(HEAD + rows))


if __name__ == '__main__':
    unittest.main()
