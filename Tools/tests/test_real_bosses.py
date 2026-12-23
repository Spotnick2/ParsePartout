"""Tools/real_bosses.py (#201): the list read and written, and each reason to stop."""
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
import real_bosses as data  # noqa: E402

HEAD = 'key,encounters,npcs,count,map,evidence,forms\n'


class List(unittest.TestCase):
    def test_a_boss_with_two_encounters_and_two_corpses(self):
        rows = data.parse(HEAD + 'pair,5 9,70 71,1,109,reference,\nsolo,6,80,3,230,measured,\n')
        self.assertEqual(rows[0], {'key': 'pair', 'map': 109, 'encounters': [5, 9], 'npcs': [70, 71], 'forms': []})
        text = data.render(rows)
        for line in ('[5] = "pair",', '[9] = "pair",', '[71] = "pair",', 'solo = 230,', '[109] = true,', 'pair = true,'):
            self.assertIn('        ' + line, text)
        self.assertNotIn('solo = true', text)

    def test_what_stops_it(self):
        for rows in ('', 'Bad Key,1,2,1,230,x,\n', 'a,,2,1,230,x,\n', 'a,1,,1,230,x,\n',
                     'a,1,2,1,230,x,\nb,1,3,1,230,x,\n', 'a,1,2,1,230,x,\nb,3,2,1,230,x,\n',
                     'a,1,2,1,230,x,\na,3,4,1,230,x,\n', 'a,1,2,1,230,x\n',
                     'a,1,2,1,230,x,2\n', 'a,1,2,1,230,x,\nb,3,4,1,230,x,2\n'):
            with self.assertRaises(SystemExit, msg=rows):
                data.parse(HEAD + rows)

    def test_another_id_of_one_corpse(self):
        rows = data.parse(HEAD + 'balnazzar,478,10813,1,329,measured,10812\n')
        self.assertEqual(rows[0]['forms'], [10812])
        text = data.render(rows)
        for line in ('[10812] = "balnazzar",', '[10813] = "balnazzar",'):
            self.assertIn('        ' + line, text)
        self.assertNotIn('balnazzar = true', text)      # two ids, one corpse


if __name__ == '__main__':
    unittest.main()
