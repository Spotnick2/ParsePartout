"""Generates GroupesData.lua: the group finder's activities, each one's name in
English and in French, and its loading screen's file id (#6; docs/GROUPES.md,
"Instance art" and "Names in both languages").

Reads Forever's client tables from References/Forever/db (saved by the shared
wago.py, never the site): GroupFinderActivity (enUS, and frFR in its frFR
folder), Map, LoadingScreens and ManifestInterfaceData, all of one build:

    python Tools/groupes_data.py [--build 1.60.1.71139] [--check]

The name is the client's own choice (LFGUtil_GetActivityInfoName: the short
name, else the full one). The art: the activity's MapID -> Map.LoadingScreenID
-> LoadingScreens.NarrowScreenFileDataID, kept only when the client has the
file: ManifestInterfaceData lists the interface files the client ships, and
it matches P9 on 71139 exactly (every loading screen that rendered is in it,
the 7 that drew the missing texture, Forever's own instances, are not).
Without art: the icon of the instance's zone or of a related instance
(RELATED, for Forever's own instances), else its category's icon (ICONS:
Blizzard's own LFG icons), else a generic one. Every icon is checked in the
manifest; a missing one stops the generator. --check exits 1 when
GroupesData.lua differs from what it would write.
"""
import argparse
import csv
import os
import re
import sys

DB = 'C:/Projects/WoW/References/Forever/db'
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(REPO, 'GroupesData.lua')

# Forever's own instances have no loading screen the client draws: the icon of
# where they are (their zone) or of the instance they belong to. Krol'dok
# Stronghold's place isn't known here: its category's icon.
RELATED = {
    1607: 'Interface\\ICONS\\Achievement_Zone_Ashenvale_01.blp',             # Demon Fall Canyon, Ashenvale
    1608: 'Interface\\ICONS\\Achievement_Zone_Azshara_01.blp',               # Storm Cliffs, Azshara
    1609: 'Interface\\ICONS\\Achievement_Zone_BlastedLands_01.blp',          # The Tainted Scar, Blasted Lands
    1610: 'Interface\\LFGFRAME\\LFGICON-EMERALDDREAM.BLP',                  # Nightmare Grove, the Emerald Dream
    1611: 'Interface\\ICONS\\Achievement_Zone_Silithus_01.blp',              # The Crystal Vale, Silithus
    1693: 'Interface\\LFGFRAME\\LFGICON-KARAZHAN.BLP',                      # Karazhan Crypts, under Karazhan
    1710: 'Interface\\ICONS\\Achievement_Zone_EasternPlaguelands.blp',       # Scarlet Enclave, Eastern Plaguelands
}
# A category's icon (GroupFinderCategory: 2 dungeons, 114 raids, 116 quests,
# 118 battlegrounds, 120 custom), Blizzard's own LFG icons; OTHER for an
# activity of no instance, GENERIC when nothing else is known.
ICONS = {
    2: 'Interface\\LFGFRAME\\LFGICON-DUNGEON.BLP',
    114: 'Interface\\LFGFRAME\\LFGICON-RAID.BLP',
    116: 'Interface\\LFGFRAME\\LFGICON-QUEST.BLP',
    118: 'Interface\\LFGFRAME\\LFGICON-BATTLEGROUND.BLP',
    120: 'Interface\\ICONS\\INV_Misc_Map_01.blp',
}
OTHER = 'Interface\\ICONS\\INV_Misc_Map_01.blp'
GENERIC = 'Interface\\ICONS\\INV_Misc_QuestionMark.blp'


def table(name, build, locale=None):
    folder = os.path.join(DB, locale) if locale else DB
    path = os.path.join(folder, 'forever-%s-%s.csv' % (name, build))
    with open(path, encoding='utf-8', newline='') as f:
        return list(csv.DictReader(f))


def newest_build():
    builds = []
    for f in os.listdir(os.path.join(DB, 'frFR')):
        m = re.match(r'forever-groupfinderactivity-(\d+\.\d+\.\d+\.(\d+))\.csv$', f)
        if m:
            builds.append((int(m.group(2)), m.group(1)))
    if not builds:
        sys.exit('no French GroupFinderActivity table in ' + os.path.join(DB, 'frFR'))
    return max(builds)[1]


def shown(row):
    return row['ShortName_lang'] or row['FullName_lang']


def lua_string(s):
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'


def build_text(build):
    en = table('groupfinderactivity', build)
    fr = {r['ID']: r for r in table('groupfinderactivity', build, 'frFR')}
    maps = {r['ID']: r for r in table('map', build)}
    screens = {r['ID']: r for r in table('loadingscreens', build)}
    manifest = table('manifestinterfacedata', build)
    shipped = {int(r['ID']) for r in manifest}
    by_path = {(r['FilePath'] + r['FileName']).lower(): int(r['ID']) for r in manifest}

    def file_id(path):
        fid = by_path.get(path.lower())
        if not fid:
            sys.exit('not in the client\'s manifest (%s): %s' % (build, path))
        return fid

    lines = []
    for row in sorted(en, key=lambda r: int(r['ID'])):
        aid = row['ID']
        fields = ['en = ' + lua_string(shown(row))]
        if aid in fr:
            fields.append('fr = ' + lua_string(shown(fr[aid])))
        m = maps.get(row['MapID'])
        screen = m and screens.get(m['LoadingScreenID'])
        art = int(screen['NarrowScreenFileDataID']) if screen else 0
        if art in shipped:
            fields.append('art = %d' % art)
        elif int(aid) in RELATED:
            fields.append('icon = %d' % file_id(RELATED[int(aid)]))
        lines.append('        [%s] = { %s },' % (aid, ', '.join(fields)))
    icons = ', '.join('[%d] = %d' % (cat, file_id(path)) for cat, path in sorted(ICONS.items()))
    return '\n'.join([
        '-- GroupesData.lua: generated by Tools/groupes_data.py, never edited by hand.',
        '-- The group finder\'s activities (#6): each one\'s name in English and in',
        '-- French (the short name, else the full one, as the client shows it) and,',
        '-- where the client has the file, its loading screen\'s file id (art), else',
        '-- the icon of its zone or of a related instance (icon). ICONS: each',
        '-- category\'s icon; OTHER: no instance; GENERIC: nothing known. Pure data.',
        '-- Sources: Forever\'s client tables GroupFinderActivity (enUS, frFR), Map,',
        '-- LoadingScreens and ManifestInterfaceData, ' + build + '.',
        '',
        'ParsePartout = ParsePartout or {}',
        'ParsePartout.GroupesData = {',
        '    BUILD = "' + build + '",',
        '    ICONS = { ' + icons + ' },',
        '    OTHER = %d,' % file_id(OTHER),
        '    GENERIC = %d,' % file_id(GENERIC),
        '    ACTIVITIES = {',
    ] + lines + [
        '    },',
        '}',
        '',
    ])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--build', help='the tables\' build, e.g. 1.60.1.71139 (default: the newest French one)')
    ap.add_argument('--check', action='store_true', help='exit 1 if GroupesData.lua is out of date')
    args = ap.parse_args()
    text = build_text(args.build or newest_build())
    if args.check:
        try:
            current = open(OUT, encoding='utf-8', newline='').read().replace('\r\n', '\n')
        except FileNotFoundError:
            current = ''
        if current != text:
            print('GroupesData.lua is out of date: run python Tools/groupes_data.py')
            sys.exit(1)
        print('GroupesData.lua is current')
        return
    with open(OUT, 'w', encoding='utf-8', newline='\n') as f:
        f.write(text)
    print('wrote', OUT)


if __name__ == '__main__':
    main()
