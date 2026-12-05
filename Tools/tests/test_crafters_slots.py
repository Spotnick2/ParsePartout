"""Tools/crafters_slots.py: the slot rule on SpellEquippedItems rows (the
masks are the client's, the spells' shapes those of Forever 71309)."""
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
import crafters_slots as cs  # noqa: E402


class SlotOf(unittest.TestCase):
    def test_weapons(self):
        # Two-handed subclasses only (axe, mace, polearm, sword, staff): 2H.
        self.assertEqual(cs.slot_of(2, 0, 1378), 'weapon2h')
        # Any weapon, one-handed among them: Weapon.
        self.assertEqual(cs.slot_of(2, 0, 189939), 'weapon')
        self.assertEqual(cs.slot_of(2, 0, 58867), 'weapon')
        # No subclass at all isn't two-handed.
        self.assertEqual(cs.slot_of(2, 0, 0), 'weapon')

    def test_armour_by_inventory_type(self):
        self.assertEqual(cs.slot_of(4, 256, 31), 'boots')
        self.assertEqual(cs.slot_of(4, 512, 30), 'bracers')
        self.assertEqual(cs.slot_of(4, 1024, 0), 'gloves')
        self.assertEqual(cs.slot_of(4, 1048608, 31), 'chest')     # chest and robe
        self.assertEqual(cs.slot_of(4, 65536, 30), 'cloak')
        self.assertEqual(cs.slot_of(4, 4, 1), 'neck')
        self.assertEqual(cs.slot_of(4, 8388608, 0), 'offhand')
        self.assertEqual(cs.slot_of(4, 16384, 0), 'shield')
        self.assertEqual(cs.slot_of(4, 2048, 0), 'ring')

    def test_shield_by_subclass(self):
        self.assertEqual(cs.slot_of(4, 0, 64), 'shield')

    def test_unplaced(self):
        self.assertIsNone(cs.slot_of(4, 0, 31))
        self.assertIsNone(cs.slot_of(0, 0, 0))


class LibraryEnchants(unittest.TestCase):
    def test_reads_the_eleventh_field(self):
        import tempfile
        text = ('[7418]={333,20,0,20,22,25,nil,nil,{247786,1},nil,1},\n'
                '[13836]={333,215,215,235,255,275,nil,nil,{11137,2},"t",1},\n'
                '[43308]={356,1,0,1,1,1},\n'
                '[1257418]={197,130,0,130,130,130,253985,25,{4305,8,2321,4}},\n')
        with tempfile.NamedTemporaryFile('w', suffix='.lua', delete=False, encoding='utf-8') as f:
            f.write(text)
        try:
            self.assertEqual(cs.library_enchants(f.name), {7418, 13836})
        finally:
            os.unlink(f.name)


if __name__ == '__main__':
    unittest.main()
