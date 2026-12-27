"""Tools/boss_npcs.py (#213): what a kill's enemies become, all invented."""
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
import boss_npcs as data  # noqa: E402


def report(*fights):
    actors = [{'id': 1, 'gameID': 500, 'subType': 'Boss'}, {'id': 2, 'gameID': 600, 'subType': 'NPC'},
              {'id': 3, 'gameID': 700, 'subType': 'NPC'}, {'id': 4, 'gameID': 0, 'subType': 'NPC'}]
    return {'masterData': {'actors': actors},
            'fights': [{'encounterID': e, 'enemyNPCs': n and [{'id': i} for i in n]} for e, n in fights]}


class Npcs(unittest.TestCase):
    def test_bosses_and_most_kills_adds(self):
        reports = [report((9, [1, 2, 3]), (9, [1, 2])), report((9, [1]), (77, [1]))]
        npcs, kills = data.tally(reports, {9})
        self.assertEqual(kills, {9: 3})
        self.assertEqual(data.pick(npcs, kills), {9: {500: True, 600: False}})      # 700: one kill of three

    def test_half_the_kills_is_not_most(self):
        npcs, kills = data.tally([report((9, [1, 2]), (9, [1]))], {9})
        self.assertEqual(data.pick(npcs, kills), {9: {500: True}})

    def test_the_clients_id_and_what_cannot_be_read(self):
        npcs, kills = data.tally([report((251084, [1, 4, 99]), (1084, None))], {1084})
        self.assertEqual(kills, {1084: 2})
        self.assertEqual(npcs[1084], {500: [1, True]})                             # no game id, no actor: out

    def test_the_file(self):
        text = data.render({9: {600: False, 500: True}, 3: {5: True}})
        self.assertIn('    [3] = { [5] = true },\n    [9] = { [500] = true, [600] = false },\n}\n', text)


if __name__ == '__main__':
    unittest.main()
