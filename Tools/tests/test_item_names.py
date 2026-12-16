"""Tools/item_names.py (#151): the Lua 5.1 escapes, the input checks (a duplicate
id, an empty name, a French id with no English row), every name kept and the two
files' guards, the French cache's own rows (#162). Invented rows only."""
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
import item_names as names  # noqa: E402


def csv_file(rows):
    """An ItemSparse-like CSV of (id, name) rows; the caller deletes it."""
    f = tempfile.NamedTemporaryFile('w', suffix='.csv', delete=False, encoding='utf-8', newline='')
    f.write('ID,Description_lang,Display_lang,OverallQualityID\n')
    for i, name in rows:
        f.write('%d,,"%s",1\n' % (i, name.replace('"', '""')))
    f.close()
    return f.name


class LuaString(unittest.TestCase):
    def test_quotes_backslashes_and_newlines(self):
        self.assertEqual(names.lua_string('a "b" \\c\nd'), '"a \\"b\\" \\\\c\\nd"')

    def test_a_control_byte_is_three_digits(self):
        # \0011 would read as byte 1 then "1"; \1 then "1" would read as byte 11.
        self.assertEqual(names.lua_string('x\x011'), '"x\\0011"')
        self.assertEqual(names.lua_string('\x7f'), '"\\127"')

    def test_utf8_stays(self):
        self.assertEqual(names.lua_string('Étoffe de lin'), '"Étoffe de lin"')


class ReadNames(unittest.TestCase):
    def read(self, rows):
        path = csv_file(rows)
        try:
            return names.read_names(path)
        finally:
            os.unlink(path)

    def test_reads_display_lang(self):
        self.assertEqual(self.read([(1, 'Bâton tordu'), (2, 'Épée, "usée"')]),
                         {1: 'Bâton tordu', 2: 'Épée, "usée"'})

    def test_a_duplicate_id_stops(self):
        with self.assertRaises(SystemExit):
            self.read([(1, 'A'), (1, 'B')])

    def test_an_empty_name_stops(self):
        with self.assertRaises(SystemExit):
            self.read([(1, 'A'), (2, '')])


class Texts(unittest.TestCase):
    EN = {10: 'Bent Staff', 11: 'Scholomance', 12: 'Robe of Winter Night', 13: 'Conjurer\'s Bracers'}
    FR = {10: 'Bâton tordu', 11: 'Scholomance', 12: 'Robe de la nuit hivernale'}

    def test_every_name_both_files(self):
        out, missing, only_fr = names.texts('1.2.3.4', self.EN, self.FR)
        self.assertEqual((missing, only_fr), (1, 0))   # 13: a hotfix row, no French name
        self.assertIn('[10]="Bent Staff",\n[11]="Scholomance",\n[12]="Robe of Winter Night",\n'
                      '[13]="Conjurer\'s Bracers",', out['en'])
        # The same name in both languages stays: a German client needs it (Codex on #153).
        self.assertIn('[10]="Bâton tordu",\n[11]="Scholomance",\n[12]="Robe de la nuit hivernale",\n},', out['fr'])

    def test_each_file_its_guard_and_header(self):
        out, _, _ = names.texts('1.2.3.4', self.EN, self.FR, 'enUS, hotfix 9', 'frFR, hotfix 9')
        self.assertIn('(enUS, hotfix 9)', out['en'].splitlines()[0])
        self.assertIn('(frFR, hotfix 9)', out['fr'].splitlines()[0])
        self.assertIn('\nif GetLocale() ~= "frFR" then return end\n', out['en'])
        self.assertIn('\nif GetLocale() == "frFR" then return end\n', out['fr'])
        for lang in ('en', 'fr'):
            self.assertIn('FORMAT = 1,\nBUILD = "1.2.3.4",\nLANG = "%s",\nNAMES = {\n' % lang, out[lang])
            self.assertTrue(out[lang].endswith('},\n}\n'))

    def test_a_french_id_with_no_english_row_stops(self):
        with self.assertRaises(SystemExit):
            names.texts('1.2.3.4', {1: 'A'}, {1: 'Â', 2: 'B'})

    # #162: each cache also holds the rows its client requested, so the French cache can have
    # an item the English one hasn't seen. Kept and counted; the build's own rows stay checked.
    def test_a_row_only_the_french_cache_added_is_kept(self):
        out, missing, only_fr = names.texts('1.2.3.4', {1: 'A'}, {1: 'Â', 2: 'Bé'}, fr_base={1: 'Â'})
        self.assertEqual((missing, only_fr), (0, 1))
        self.assertIn('[2]="Bé",', out['fr'])
        self.assertNotIn('[2]=', out['en'])

    def test_a_build_row_with_no_english_row_still_stops(self):
        with self.assertRaises(SystemExit):
            names.texts('1.2.3.4', {1: 'A'}, {1: 'Â', 2: 'Bé'}, fr_base={1: 'Â', 2: 'Bé'})


class HotfixSource(unittest.TestCase):
    """What `wago.py where ItemSparse --hotfix` answered (Codex on #153): only a cache read
    at the build counts, else every server-only item would quietly go."""

    def test_changed_is_the_hotfix_file(self):
        res = {'outcome': 'changed', 'path': 'h.csv', 'push': 114994}
        self.assertEqual(names.hotfix_source(res, '1.2.3.4'), ('h.csv', 'enUS, hotfix 114994'))

    def test_unchanged_is_the_build_file_checked(self):
        res = {'outcome': 'unchanged', 'path': 'b.csv'}
        self.assertEqual(names.hotfix_source(res, '1.2.3.4'), ('b.csv', 'enUS, no hotfix'))

    def test_unchecked_stops(self):
        with self.assertRaises(SystemExit) as stop:
            names.hotfix_source({'outcome': 'unchecked', 'path': 'b.csv'}, '1.2.3.4')
        self.assertIn('wago.py hotfixes ItemSparse --build 1.2.3.4', str(stop.exception.code))

    def test_no_outcome_stops(self):
        with self.assertRaises(SystemExit):
            names.hotfix_source({'path': 'b.csv'}, '1.2.3.4')

    # The French table's hotfixes (#162, wow-dev-tools#163): the same rule, its own label.
    def test_french_changed_is_its_hotfix_file(self):
        res = {'outcome': 'changed', 'path': 'f.csv', 'push': 115108}
        self.assertEqual(names.hotfix_source(res, '1.2.3.4', 'frFR'), ('f.csv', 'frFR, hotfix 115108'))

    def test_french_unchecked_names_its_command(self):
        with self.assertRaises(SystemExit) as stop:
            names.hotfix_source({'outcome': 'unchecked', 'path': 'b.csv'}, '1.2.3.4', 'frFR')
        self.assertIn('hotfixes ItemSparse --build 1.2.3.4 --locale frFR', str(stop.exception.code))
        self.assertIn('--fr', str(stop.exception.code))


if __name__ == '__main__':
    unittest.main()
