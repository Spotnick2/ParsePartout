"""Tools/crafters_needs.py: the stations and tools read from LibForeverRecipes
records (r4's shape: station the 12th field, tools the 13th, toolitems the
14th), and the names block (both languages, or the run stops)."""
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
import crafters_needs as cn  # noqa: E402


class FieldsOf(unittest.TestCase):
    def test_a_braced_field_stays_whole(self):
        self.assertEqual(cn.fields_of('202,150,nil,{4382,1,4375,1},"t",nil,1,{162,14}'),
                         ['202', '150', 'nil', '{4382,1,4375,1}', '"t"', 'nil', '1', '{162,14}'])


class LibraryNeeds(unittest.TestCase):
    def test_reads_the_station_and_the_tools(self):
        text = ('[3955]={202,150,150,175,187,200,4384,nil,{4382,1,4375,1,4377,2,2592,2},"t",nil,1,{162,14}},\n'
                '[20023]={333,295,295,315,335,355,nil,nil,{16203,8},"d",1,nil,{376}},\n'
                '[1229737]={185,1,1,1,3,5,279981,nil,{4470,1},"t",nil,nil,nil,{4471}},\n'
                '[3308]={186,155,155,170,177,185,3577,nil,{2776,1},"t",nil,3},\n'
                '[7418]={333,20,0,20,22,25,nil,nil,{247786,1},nil,1},\n')
        with tempfile.NamedTemporaryFile('w', suffix='.lua', delete=False, encoding='utf-8') as f:
            f.write(text)
        try:
            # The tool item (4471) is an item, named by the client: not a tool category.
            self.assertEqual(cn.library_needs(f.name), ({1, 3}, {162, 14, 376}))
        finally:
            os.unlink(f.name)


class Block(unittest.TestCase):
    def test_both_names_or_missing(self):
        lines, missing = cn.block('TOOLS', {14, 162, 999}, {14: 'Arclight Spanner', 162: 'Blacksmith Hammer', 999: 'X'},
                                  {14: 'Clé plate', 162: 'Marteau de forgeron'})
        self.assertEqual(missing, [999])
        self.assertIn('        [14] = { en = "Arclight Spanner", fr = "Clé plate" },', lines)
        self.assertEqual(len(lines), 4)

    def test_quotes_escaped(self):
        self.assertEqual(cn.lua_string('Anarchist\'s "Bench"'), '"Anarchist\'s \\"Bench\\""')


if __name__ == '__main__':
    unittest.main()
