"""The Armory data pack's builder and publisher (#36, docs/ARMORY.md sections 2 and 3).

Reads the guild from Battle.net's profile API through the shared fetcher
(References\\Tools\\Armory\\armory.py, the `armory` skill) and writes the pack,
ParsePartout_Armory: Data.lua (professions and recipe spells, keyed by the Armory id, no
names) and Portraits\\64\\<id>.tga. Then it checks the result, and `run` uploads it to
CurseForge. The `armory-pack` skill (.claude/skills/armory-pack) is the routine.

    python Tools/armory_pack.py build [--sheet]   # staging\\ParsePartout_Armory and its zip, no upload
    python Tools/armory_pack.py run [--first] [--rebaseline]   # build, check, upload when due
    python Tools/armory_pack.py status         # the last run, the hosted files, the task
    python Tools/armory_pack.py remove <id>    # a removal request (then delete its files)
    python Tools/armory_pack.py deleted <file id or version>...   # files deleted on CurseForge
    python Tools/armory_pack.py install --at HH:MM   # the installed copy and the daily task
    python Tools/armory_pack.py enable         # the task, once the first upload is recorded
    python Tools/armory_pack.py versions       # CurseForge's game versions (to pin Forever's)
    python Tools/armory_pack.py test-upload    # a pack with no data, to check the project
    pwsh Tools/deploy.ps1 -Pack <staging>\\ParsePartout_Armory    # to look at it in game

Its work folder is %LOCALAPPDATA%\\ParsePartoutArmory (PARSEPARTOUT_ARMORY_WORK overrides):
exclude.txt (character ids, one per line: they are never fetched), state.json (the runs,
uploads, hosted files and removals), log\\, staging\\, portraits\\ (the converted avatars)
and app\\ (the installed copy the task runs). Guild data stays there: never in a repo, an
issue, a PR or a test fixture.

Exit codes: 0 done, 1 a check failed, 2 stopped (an input, the configuration), 3 the upload
failed, 4 busy (another run holds the lock).
"""
import argparse
import collections
import csv
import datetime
import email.utils
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
import uuid
import zipfile
from pathlib import Path

FORMAT = 1
PACK = "ParsePartout_Armory"
HERE = Path(__file__).resolve().parent
REPO = HERE.parent
CONFIG = HERE / "armory_pack.json"
WORK = Path(os.environ.get("PARSEPARTOUT_ARMORY_WORK")
            or Path(os.environ.get("LOCALAPPDATA") or Path.home()) / "ParsePartoutArmory")

# The checks (docs/ARMORY.md, "The checks").
COVER_PROFESSIONS = 0.95
COVER_PORTRAITS = 0.95
COVER_RECIPES = 0.99
COVER_GEAR = 0.90       # the sheet (#134): below, the pack ships without equipment, never stalls
COVER_TALENTS = 0.90    # ... or without talents (Talents.lua and every t)
ROSTER_FLOOR = 0.90
LAST_PACK_FLOOR = 0.90
RENEW_DAYS = 14

PORTRAIT = 64
# Part of each converted portrait's record: a change here converts every avatar again.
PORTRAIT_SETTINGS = "avatar 64x64 LANCZOS RGB, TGA uncompressed, v1"
LUA_WINDOWS = r"C:\Program Files (x86)\Lua\5.1\lua.exe"

# Publishing (docs/ARMORY.md section 3).
UPLOAD_HOST = "https://wow.curseforge.com"
TOKEN_FILE = Path.home() / ".secrets" / "curseforge-armory-upload-token.txt"
ADDONS = Path(os.environ.get("PARSEPARTOUT_ADDONS")
              or r"C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns")
TASK = "Parse Partout Armory"
LOG_DAYS = 14
FLAG_DAYS = 21          # a hosted version this old is flagged: shown no longer than 30 days (2.19)
LOCK_WAIT = 40 * 60     # `remove` waits out a run (the task stops one at 30 minutes)
UPLOAD_TIMEOUT = 300
EXIT_OK, EXIT_CHECK, EXIT_STOPPED, EXIT_UPLOAD, EXIT_BUSY = 0, 1, 2, 3, 4


class BuildError(Exception):
    """The build can't go on: nothing is written past this point."""


_log = None             # the day's log file, while `run` or `remove` runs


def say(*a):
    text = " ".join(str(x) for x in a)
    print(text, file=sys.stderr, flush=True)
    if _log is not None:
        try:
            with open(_log, "a", encoding="utf-8") as f:
                f.write(time.strftime("%H:%M:%S ") + text + "\n")
        except OSError:
            pass


def open_log(work, now):
    """log\\YYYY-MM-DD.log, appended to; logs LOG_DAYS days old are deleted."""
    global _log
    d = Path(work) / "log"
    d.mkdir(parents=True, exist_ok=True)
    today = datetime.date.fromtimestamp(now)
    for f in d.glob("*.log"):
        try:
            day = datetime.date.fromisoformat(f.stem)
        except ValueError:
            continue
        if (today - day).days >= LOG_DAYS:
            f.unlink(missing_ok=True)
    _log = d / ("%s.log" % today.isoformat())
    return _log


# --------------------------------------------------------------------------- inputs

def load_config(path=CONFIG):
    try:
        c = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise BuildError("the configuration %s: %s" % (path, e))
    want = {"guild_slug": str, "guild_id": int, "skill_line_ability_build": str, "min_level": int}
    for k, t in want.items():
        if not isinstance(c.get(k), t) or isinstance(c.get(k), bool):
            raise BuildError("the configuration's %s is missing or not a %s" % (k, t.__name__))
    for k in ("curseforge_project", "curseforge_game_version"):
        v = c.get(k)
        if v is not None and (not isinstance(v, int) or isinstance(v, bool)):
            raise BuildError("the configuration's %s is not a number" % k)
    if c.get("talent_build") is not None and not isinstance(c["talent_build"], str):
        raise BuildError("the configuration's talent_build is not a build")
    if not isinstance(c.get("sheet", False), bool):
        raise BuildError("the configuration's sheet is not true or false")
    r = c.get("curseforge_requires")
    if r is not None and not (isinstance(r, dict) and isinstance(r.get("slug"), str)
                              and isinstance(r.get("project"), int)):
        raise BuildError("the configuration's curseforge_requires needs a slug and a project")
    return c


def read_exclusions(path):
    """The excluded character ids. A file that can't be read, or a line that isn't an id, is a
    BuildError: an opt-out that can't be read must never be published."""
    ids = set()
    try:
        text = Path(path).read_text(encoding="utf-8-sig")
    except FileNotFoundError:
        return ids
    except (OSError, UnicodeDecodeError) as e:   # held by an editor, saved as UTF-16 (Codex on #61)
        raise BuildError("%s can't be read: %s" % (path, e))
    for n, line in enumerate(text.splitlines(), 1):
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        if not re.fullmatch(r"[0-9]+", line):
            raise BuildError("%s line %d is not a character id" % (path, n))
        ids.add(int(line))
    return ids


def locate(name, rel):
    """A shared file: next to this script (the installed copy), else under References,
    found by walking up from here (a checkout or a worktree)."""
    if (HERE / name).is_file():
        return HERE / name
    for d in [HERE] + list(HERE.parents):
        p = d / "References" / rel
        if p.is_file():
            return p
    raise BuildError("can't find %s (References\\%s)" % (name, rel))


def sla_csv(build):
    name = "forever-skilllineability-%s.csv" % build
    return locate(name, "Forever/db/" + name)


def load_recipe_map(path):
    """SkillLineAbility: a known_recipes id is that table's ID; its Spell is the recipe."""
    out = {}
    try:
        with open(path, encoding="utf-8", newline="") as f:
            for row in csv.DictReader(f):
                try:
                    out[int(row["ID"])] = int(row["Spell"])
                except (KeyError, TypeError, ValueError):
                    raise BuildError("%s: not a SkillLineAbility table" % path)
    except OSError as e:
        raise BuildError("the recipe table: %s" % e)
    if not out:
        raise BuildError("%s is empty" % path)
    return out


def interface(toc=REPO / "ParsePartout.toc"):
    """Parse Partout's Interface: from its TOC, or the installed copy's interface.txt (read
    from the TOC at install)."""
    installed = HERE / "interface.txt"
    if installed.is_file():
        text = installed.read_text(encoding="utf-8").strip()
        if re.fullmatch(r"\d+", text):
            return text
        raise BuildError("%s holds no Interface" % installed)
    try:
        m = re.search(r"^## Interface:\s*(\d+)\s*$", Path(toc).read_text(encoding="utf-8"), re.M)
    except OSError as e:
        raise BuildError("Parse Partout's TOC: %s" % e)
    if not m:
        raise BuildError("no ## Interface: in %s" % toc)
    return m.group(1)


def read_state(work):
    try:
        s = json.loads((Path(work) / "state.json").read_text(encoding="utf-8"))
    except FileNotFoundError:
        return {}
    except ValueError as e:
        raise BuildError("state.json: %s" % e)
    return s if isinstance(s, dict) else {}


def write_state(work, state):
    """Whole or not at all: a temporary file, then a rename."""
    p = Path(work) / "state.json"
    p.parent.mkdir(parents=True, exist_ok=True)
    tmp = p.with_name("state.json.tmp")
    tmp.write_text(json.dumps(state, indent=1, sort_keys=True), encoding="utf-8")
    os.replace(tmp, p)


# --------------------------------------------------------------------------- answers

def _field(d, key):
    """d[key] when d is a dict and that is a dict, else {}: a malformed answer is a shape miss,
    never an exception (Codex on #58)."""
    v = d.get(key) if isinstance(d, dict) else None
    return v if isinstance(v, dict) else {}


def _num(v):
    return isinstance(v, int) and not isinstance(v, bool) and v >= 0


def professions_of(body, cid):
    """(professions, None) or (None, why). Only measured shapes count (docs/ARMORY.md,
    "Measured"): a tier's key is absent when the character has none of it, never an empty
    list; each profession has one tier with numeric skills and a non-empty known_recipes.
    A shape not measured is a miss, never an empty list."""
    if not isinstance(body, dict):
        return None, "shape"
    if _field(body, "character").get("id") != cid:
        return None, "someone else"
    if "primaries" not in body and "secondaries" not in body:
        return None, "shape"                    # never seen: a character with neither
    out = []
    for group in ("primaries", "secondaries"):
        if group not in body:
            continue
        v = body[group]
        if not isinstance(v, list) or not v:
            return None, "shape"
        mine = []
        for prof in v:
            if not isinstance(prof, dict):
                return None, "shape"
            skill_line = _field(prof, "profession").get("id")
            tiers = prof.get("tiers")
            if not _num(skill_line) or not isinstance(tiers, list) or len(tiers) != 1:
                return None, "shape"
            t = tiers[0]
            known = t.get("known_recipes") if isinstance(t, dict) else None
            if (not isinstance(t, dict) or not _num(t.get("skill_points"))
                    or not _num(t.get("max_skill_points")) or not isinstance(known, list)
                    or not known):
                return None, "shape"
            ids = [r.get("id") if isinstance(r, dict) else None for r in known]
            if not all(_num(i) for i in ids):
                return None, "shape"
            mine.append((skill_line, t["skill_points"], t["max_skill_points"], ids))
        out += sorted(mine, key=lambda p: p[0])       # primaries, then secondaries
    return out, None


def avatar_of(body, cid):
    """(url, None) or (None, why)."""
    if not isinstance(body, dict):
        return None, "shape"
    if _field(body, "character").get("id") != cid:
        return None, "someone else"
    assets = body.get("assets")
    for a in assets if isinstance(assets, list) else []:
        if isinstance(a, dict) and a.get("key") == "avatar":
            url = a.get("value")
            if isinstance(url, str) and url.startswith("https://"):
                return url, None
    return None, "shape"


# --------------------------------------------------------------------------- the sheet (#134)

# The gear slots the sheet shows, in its order: Battle.net's slot types (measured
# 2026-12-10). The shirt and the tabard are left out on purpose (the owner's spec), and the
# ammo (a hunter's or warrior's arrows, measured on 106 of 431 characters): not gear to inspect.
SHEET_SLOTS = ("HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS",
               "FEET", "FINGER_1", "FINGER_2", "TRINKET_1", "TRINKET_2", "MAIN_HAND", "OFF_HAND",
               "RANGED")
SHEET_SKIP = ("SHIRT", "TABARD", "AMMO")


def stamp(answer):
    """An answer's Last-Modified in Unix seconds (Blizzard's freshness, not the pack's), or
    None."""
    v = answer.get("last_modified") if isinstance(answer, dict) else None
    if not isinstance(v, str):
        return None
    try:
        return int(email.utils.parsedate_to_datetime(v).timestamp())
    except (TypeError, ValueError, IndexError, OverflowError):
        return None


def equipment_of(body, cid):
    """([17 slots], None) or (None, why). A slot is None (empty) or (item, enchant, bonus...):
    the PERMANENT enchantment's id or 0, then the bonus list (a random suffix is a bonus).
    Only measured shapes count: a slot type not seen, a slot twice, two permanent enchants,
    or no item list is a miss, never an empty set."""
    if not isinstance(body, dict):
        return None, "shape"
    if _field(body, "character").get("id") != cid:
        return None, "someone else"
    items = body.get("equipped_items")
    if not isinstance(items, list) or not items:
        return None, "shape"
    slots = {}
    for it in items:
        if not isinstance(it, dict):
            return None, "shape"
        kind = _field(it, "slot").get("type")
        if kind in SHEET_SKIP:
            continue
        if kind not in SHEET_SLOTS or kind in slots:
            return None, "shape"
        item = _field(it, "item").get("id")
        if not _num(item) or not item:
            return None, "shape"
        enchant = 0
        enchants = it.get("enchantments", [])
        if not isinstance(enchants, list):
            return None, "shape"
        for e in enchants:
            if not isinstance(e, dict):
                return None, "shape"
            if _field(e, "enchantment_slot").get("type") != "PERMANENT":
                continue
            if enchant or not _num(e.get("enchantment_id")):
                return None, "shape"
            enchant = e["enchantment_id"]
        bonus = it.get("bonus_list", [])
        if not isinstance(bonus, list) or not all(_num(b) for b in bonus):
            return None, "shape"
        slots[kind] = (item, enchant) + tuple(bonus)
    return [slots.get(k) for k in SHEET_SLOTS], None


def talents_of(body, cid, defs):
    """({"active": i, "groups": [...]}, None) or (None, why). defs: the class's entry of
    armory_talents.json ({"skills": [3 SkillLines], "defs": {definition: [node, tree, max]}}).

    A group is {"spent": [3], "nodes": [(node, rank)...]}, or "nodes": None when its talents
    can't all be placed: a talent no node or another tree holds, a rank above the node's
    max, a node twice, or ranks that don't add up to the tree's points (Codex F1). Its totals
    are kept, never a guessed build. A tree with no point is absent from the answer (measured:
    read as 0)."""
    if not isinstance(body, dict):
        return None, "shape"
    if _field(body, "character").get("id") != cid:
        return None, "someone else"
    if defs is None:
        return None, "class"
    groups = body.get("specialization_groups")
    if not isinstance(groups, list) or not 1 <= len(groups) <= 2:
        return None, "shape"
    skills = defs["skills"]
    active, out = None, []
    for i, g in enumerate(groups, 1):
        if not isinstance(g, dict) or not isinstance(g.get("is_active"), bool):
            return None, "shape"
        if g["is_active"]:
            if active:
                return None, "shape"
            active = i
        specs = g.get("specializations", [])
        if not isinstance(specs, list):
            return None, "shape"
        spent, nodes, placed, seen = [0, 0, 0], [], True, set()
        for s in specs:
            if not isinstance(s, dict) or not _num(s.get("spent_points")):
                return None, "shape"
            sid = _field(s, "specialization").get("id")
            if sid not in skills or spent[skills.index(sid)]:
                placed = False
                continue
            tree = skills.index(sid)
            spent[tree] = s["spent_points"]
            ranks = 0
            for t in s.get("talents", []) if isinstance(s.get("talents", []), list) else [None]:
                d = defs["defs"].get(str(_field(t, "talent").get("id"))) if isinstance(t, dict) else None
                rank = t.get("talent_rank") if isinstance(t, dict) else None
                if not d or d[1] != tree or not _num(rank) or not 1 <= rank <= d[2] or d[0] in seen:
                    placed = False
                    continue
                seen.add(d[0])
                nodes.append((d[0], rank))
                ranks += rank
            if ranks != s["spent_points"]:
                placed = False
        out.append({"spent": spent, "nodes": sorted(nodes) if placed else None})
    if active is None:
        if len(out) != 1:
            return None, "shape"
        active = 1
    return {"active": active, "groups": out}, None


def talents_mismatch(config, talents, lua):
    """Why the talent definitions can't be used together, or None (Codex on #137): the join map
    (armory_talents.json), the trees (Talents.lua's bytes) and the configuration's talent_build
    must name one build and one rev, or the pack could place talents on nodes its trees lack."""
    want = config.get("talent_build")
    if lua is None:
        return "Pack\\Talents.lua is missing"
    m = re.search(rb'^\s*rev = (\d+),\s*$.*?^\s*build = "([^"]*)",', lua, re.M | re.S)
    if not m:
        return "Pack\\Talents.lua has no rev and build"
    rev, build = int(m.group(1)), m.group(2).decode("utf-8")
    if not (talents.get("build") == build == want):
        return "talent builds differ: armory_talents.json %s, Talents.lua %s, talent_build %s" % (
            talents.get("build"), build, want)
    if talents.get("rev") != rev:
        return "talent revs differ: armory_talents.json %s, Talents.lua %s" % (talents.get("rev"), rev)
    return None


def load_talents(path=None):
    """armory_talents.json (Tools/armory_talents.py): next to this script."""
    p = Path(path or HERE / "armory_talents.json")
    try:
        t = json.loads(p.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise BuildError("the talent definitions %s: %s" % (p, e))
    if not isinstance(t, dict) or not isinstance(t.get("classes"), dict) or not isinstance(t.get("rev"), int):
        raise BuildError("the talent definitions %s are not armory_talents.py's" % p)
    return t


def roster_of(answer, config):
    """{id: character} of the roster, after checking it is the pinned guild's."""
    if answer["status"] not in (200, 304) or not isinstance(answer.get("body"), dict):
        raise BuildError("the roster: HTTP %s" % answer["status"])
    body = answer["body"]
    gid = _field(body, "guild").get("id")
    if gid != config["guild_id"]:
        raise BuildError("the roster's guild id is %r, not the pinned %d"
                         % (gid, config["guild_id"]))
    members = body.get("members")
    if not isinstance(members, list):
        raise BuildError("the roster has no member list")
    out = {}
    for m in members:
        c = m.get("character") if isinstance(m, dict) else None
        if (not isinstance(c, dict) or not _num(c.get("id")) or not _num(c.get("level"))
                or not isinstance(c.get("slug"), str) or not re.fullmatch(r"[^/?#]+", c["slug"])):
            raise BuildError("the roster's shape changed (a member without id, level or slug)")
        out[c["id"]] = c
    return out


# --------------------------------------------------------------------------- portraits

class Portraits:
    """The converted avatars, kept in the work folder: one is converted again only when its
    URL or PORTRAIT_SETTINGS changed."""

    def __init__(self, work):
        self.dir = Path(work) / "portraits" / str(PORTRAIT)
        self.index_path = Path(work) / "portraits" / "index.json"
        try:
            self.index = json.loads(self.index_path.read_text(encoding="utf-8"))
        except (FileNotFoundError, ValueError):
            self.index = {}

    def get(self, cid, url, armory):
        """The converted file, or None when the render is gone."""
        dest = self.dir / ("%d.tga" % cid)
        if self.index.get(str(cid)) == {"url": url, "settings": PORTRAIT_SETTINGS} and dest.is_file():
            return dest
        src = armory.media(url, cid)
        if src is None:
            return None
        convert(src, dest)
        self.index[str(cid)] = {"url": url, "settings": PORTRAIT_SETTINGS}
        return dest

    def keep_only(self, ids):
        """Deletes every converted portrait not in ids (departures, exclusions, misses)."""
        keep = {str(i) for i in ids}
        for k in list(self.index):
            if k not in keep:
                del self.index[k]
        if self.dir.is_dir():
            for f in self.dir.glob("*.tga"):
                if f.stem not in keep:
                    f.unlink()
        self.save()

    def drop(self, cid):
        """A removal: the character's converted portrait and its record go."""
        self.index.pop(str(cid), None)
        (self.dir / ("%d.tga" % cid)).unlink(missing_ok=True)
        self.save()

    def save(self):
        self.index_path.parent.mkdir(parents=True, exist_ok=True)
        self.index_path.write_text(json.dumps(self.index, sort_keys=True), encoding="utf-8")


def convert(src, dest):
    """The avatar JPEG to a 64x64 24-bit uncompressed TGA (measured upright and sharp, square
    and round, probe run #855)."""
    from PIL import Image
    dest.parent.mkdir(parents=True, exist_ok=True)
    with Image.open(src) as im:
        im.convert("RGB").resize((PORTRAIT, PORTRAIT), Image.LANCZOS).save(dest, format="TGA")


# --------------------------------------------------------------------------- the pack

def gear_text(g):
    """g as one string (#134: a string per character weighs a quarter of its tables, measured
    in Lua 5.1): 17 slots joined by ";", each "item:enchant[:bonus...]", empty when empty."""
    return ";".join("" if s is None else ":".join(map(str, s)) for s in g)


def talent_text(t):
    """t as one string: the active group's index, then each group, joined by ";". A group is
    "s1,s2,s3" then its "node,rank" pairs, or "x,s1,s2,s3" when only its totals are known."""
    groups = [",".join(map(str, (["x"] if g["nodes"] is None else []) + g["spent"]
                               + [v for nr in (g["nodes"] or ()) for v in nr]))
              for g in t["groups"]]
    return ";".join([str(t["active"])] + groups)


def data_lua(chars, built, guild):
    """Data.lua's text. chars: {id: {"p": [(line, skill, max, [spells])], "a": bool, and for
    the sheet (#134) "g": [17 slots], "ug": unix, "t": talents_of's, "ut": unix}}.
    Ids in order and every list in a fixed order: the same data gives the same bytes."""
    out = ["-- Parse Partout Armurerie: data from Blizzard's Armory, through Battle.net's API.",
           "-- Generated by Tools/armory_pack.py (ParsePartout, docs/ARMORY.md): never edit it.",
           "ParsePartoutArmoryData = {",
           "    format = %d," % FORMAT,
           "    built = %d," % built,
           "    guild = %d," % guild,
           "    chars = {"]
    for cid in sorted(chars):
        c = chars[cid]
        parts = []
        if c.get("p") is not None:
            profs = ", ".join("{ %d, %d, %d, { %s } }" % (line, skill, top, ", ".join(map(str, spells)))
                              for line, skill, top, spells in c["p"])
            parts.append("p = { %s }" % profs)
        if c.get("a"):
            parts.append("a = 1")
        if c.get("g") is not None:
            parts.append('g = "%s"' % gear_text(c["g"]))
            if c.get("ug"):
                parts.append("ug = %d" % c["ug"])
        if c.get("t") is not None:
            parts.append('t = "%s"' % talent_text(c["t"]))
            if c.get("ut"):
                parts.append("ut = %d" % c["ut"])
        out.append("        [%d] = { %s }," % (cid, ", ".join(parts)))
    out += ["    },", "}", ""]
    return "\n".join(out)


def toc_text(template, iface, version, project, talents=False, progress=False):
    """talents, progress: Talents.lua (#134), Progress.lua (#165) is in the pack; else its line is left out."""
    absent = {"Talents.lua": not talents, "Progress.lua": not progress}
    lines = []
    for line in template.splitlines():
        if absent.get(line.strip()):
            continue
        if "@curse-project@" in line:
            if project is None:
                continue                         # no project yet (docs/ARMORY.md, step 0)
            line = line.replace("@curse-project@", str(project))
        lines.append(line.replace("@interface@", iface).replace("@version@", version))
    text = "\n".join(lines) + "\n"
    left = re.findall(r"@[a-z-]+@", text)
    if left:
        raise BuildError("the TOC template has unknown tokens: %s" % ", ".join(sorted(set(left))))
    return text


def content_hash(folder):
    """The pack's content, for "something changed": every file, Data.lua without `built`,
    Progress.lua without `at`, the TOC without `## Version`."""
    h = hashlib.sha256()
    folder = Path(folder)
    for f in sorted(p for p in folder.rglob("*") if p.is_file()):
        rel = f.relative_to(folder).as_posix()
        data = f.read_bytes()
        if rel == "Data.lua":
            data = re.sub(rb"(?m)^    built = \d+,$", b"    built = 0,", data)
        elif rel == "Progress.lua":
            data = re.sub(rb"(?m)^    at = \d+,$", b"    at = 0,", data)
        elif rel.endswith(".toc"):
            data = re.sub(rb"(?m)^## Version:.*\n", b"", data)
        h.update(rel.encode("utf-8") + b"\0" + hashlib.sha256(data).digest())
    return h.hexdigest()


def write_zip(folder, path):
    """One root folder, entries sorted and dated 1980: the same pack gives the same zip."""
    folder = Path(folder)
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for f in sorted(p for p in folder.rglob("*") if p.is_file()):
            info = zipfile.ZipInfo("%s/%s" % (PACK, f.relative_to(folder).as_posix()),
                                   date_time=(1980, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            z.writestr(info, f.read_bytes())


def clear_staging(work):
    """The last pack goes first: a build that stops, on any input, must not leave it where
    deploy.ps1 -Pack finds it, holding someone excluded since (Codex on #58)."""
    staging = Path(work) / "staging"
    if staging.exists():
        shutil.rmtree(staging)


def read_progress(config, work, now):
    """(Progress.lua's text or None, what became of it), or (None, None) without the configuration's
    warcraft_logs (#165). Nothing here stops the pack, a missing module included."""
    if config.get("warcraft_logs") is None:
        return None, None
    def known(folder):
        if str(folder) not in sys.path:
            sys.path.insert(0, str(folder))

    def client():                       # looked for inside refresh(): missing, the last read still serves
        known(locate("wcl.py", "Tools/WarcraftLogs/wcl.py").parent)
        return armory_progress.shared_client()
    try:
        known(HERE)
        import armory_progress
        return armory_progress.refresh(config["warcraft_logs"], Path(work) / "progress.json", now, client)
    except Exception as e:
        return None, "none (%s: %s)" % (type(e).__name__, str(e)[:200])


def version_of(now):
    return datetime.datetime.fromtimestamp(now).strftime("%Y.%m.%d")


def build(armory, config, work, recipe_map, iface, template, now=None, fetch_errors=(),
          version=None, sheet=None, talents=None):
    """Builds staging\\ParsePartout_Armory and its zip. Returns the build's record. version:
    the TOC's (`run` picks the day's next free one), else the day's date. sheet: fetch each
    character's equipment and talents (#134); None reads the configuration's `sheet`, off
    until the pack's notice lists them (docs/ARMORY.md, "The sheet"). talents:
    armory_talents.json's content (load_talents)."""
    now = int(now if now is not None else time.time())
    sheet = config.get("sheet", False) if sheet is None else sheet
    if sheet and talents is None:
        talents = load_talents()
    unusable = sheet and talents_mismatch(config, talents, template.get("talents"))
    work = Path(work)
    clear_staging(work)
    excluded = read_exclusions(work / "exclude.txt")
    try:
        answer = armory.get("/data/wow/guild/%s/roster" % config["guild_slug"])
    except fetch_errors as e:
        raise BuildError("the roster: %s" % e)
    roster = roster_of(answer, config)
    eligible = sorted(i for i, c in roster.items()
                      if c["level"] >= config["min_level"] and i not in excluded)
    misses = collections.Counter()
    chars, with_profs, with_portrait = {}, set(), set()
    with_gear, with_talents = set(), set()
    groups = placed = 0
    recipes = mapped = 0
    portraits = Portraits(work)

    def fetch(path):
        try:
            return armory.get(path)
        except fetch_errors as e:
            say("  %s" % e)
            return None

    for n, cid in enumerate(eligible, 1):
        base = "/profile/wow/character/%s" % roster[cid]["slug"]
        entry = {}
        a = fetch(base + "/professions")
        if a is None or a["status"] == 404:
            misses["professions: %s" % ("404" if a else "error")] += 1
        else:
            profs, why = professions_of(a["body"], cid)
            if why:
                misses["professions: " + why] += 1
            else:
                out = []
                for line, skill, top, ids in profs:
                    recipes += len(ids)
                    spells = sorted({recipe_map[i] for i in ids if i in recipe_map})
                    mapped += sum(1 for i in ids if i in recipe_map)
                    out.append((line, skill, top, spells))
                entry["p"] = out
                with_profs.add(cid)
        m = fetch(base + "/character-media")
        if m is None or m["status"] == 404:
            misses["portrait: %s" % ("404" if m else "error")] += 1
        else:
            url, why = avatar_of(m["body"], cid)
            if why:
                misses["portrait: " + why] += 1
            else:
                try:
                    got = portraits.get(cid, url, armory)
                except fetch_errors as e:
                    say("  %s" % e)
                    got = None
                    misses["portrait: error"] += 1
                except OSError:                  # Pillow can't read it
                    got = None
                    misses["portrait: unreadable"] += 1
                else:
                    if got is None:
                        misses["portrait: render gone"] += 1
                if got is not None:
                    entry["a"] = got
                    with_portrait.add(cid)
        if sheet:
            e = fetch(base + "/equipment")
            if e is None or e["status"] == 404:
                misses["equipment: %s" % ("404" if e else "error")] += 1
            else:
                gear, why = equipment_of(e["body"], cid)
                if why:
                    misses["equipment: " + why] += 1
                else:
                    entry["g"], entry["ug"] = gear, stamp(e)
                    with_gear.add(cid)
            t = None if unusable else fetch(base + "/specializations")
            if unusable:
                pass
            elif t is None or t["status"] == 404:
                misses["talents: %s" % ("404" if t else "error")] += 1
            else:
                cls = _field(roster[cid], "playable_class").get("id")
                tal, why = talents_of(t["body"], cid, talents["classes"].get(str(cls)))
                if why:
                    misses["talents: " + why] += 1
                else:
                    entry["t"], entry["ut"] = tal, stamp(t)
                    with_talents.add(cid)
                    groups += len(tal["groups"])
                    placed += sum(1 for g in tal["groups"] if g["nodes"] is not None)
        if entry:
            chars[cid] = entry
        if n % 50 == 0:
            say("  %d/%d characters" % (n, len(eligible)))
    portraits.keep_only(with_portrait)
    # The sheet's keys gate only themselves (Codex, simplification): below its floor a key
    # leaves the pack, said in the log, and the professions and portraits still ship.
    dropped = []
    n_eligible = len(eligible)
    # An outage (none at all) is under the floor too (Codex on #137).
    if sheet and len(with_gear) < COVER_GEAR * n_eligible:
        dropped.append("equipment: %s, under %d %%" % (_ratio(len(with_gear), n_eligible), COVER_GEAR * 100))
        with_gear = set()
    if unusable:
        dropped.append("talents: %s" % unusable)
    elif sheet and len(with_talents) < COVER_TALENTS * n_eligible:
        dropped.append("talents: %s, under %d %%" % (_ratio(len(with_talents), n_eligible), COVER_TALENTS * 100))
        with_talents = set()
    for cid, c in chars.items():
        if cid not in with_gear:
            c.pop("g", None)
            c.pop("ug", None)
        if cid not in with_talents:
            c.pop("t", None)
            c.pop("ut", None)
    chars = {cid: c for cid, c in chars.items() if c}

    staging = work / "staging"                # emptied when the build began
    folder = staging / PACK
    (folder / "Portraits" / str(PORTRAIT)).mkdir(parents=True)
    version = version or version_of(now)
    data = data_lua({i: dict(c, a="a" in c) for i, c in chars.items()}, now, config["guild_id"])
    (folder / "Data.lua").write_bytes(data.encode("utf-8"))
    if with_talents:
        if template.get("talents") is None:
            raise BuildError("Pack\\Talents.lua is missing (python Tools/armory_talents.py)")
        (folder / "Talents.lua").write_bytes(template["talents"])
    progress, progress_said = read_progress(config, work, now)
    if progress is not None:
        (folder / "Progress.lua").write_bytes(progress.encode("utf-8"))
    for cid, c in chars.items():
        if "a" in c:
            shutil.copyfile(c["a"], folder / "Portraits" / str(PORTRAIT) / ("%d.tga" % cid))
    (folder / (PACK + ".toc")).write_bytes(
        toc_text(template["toc"], iface, version, config.get("curseforge_project"),
                 talents=bool(with_talents), progress=progress is not None).encode("utf-8"))
    (folder / "README.md").write_bytes(template["readme"])
    zip_path = staging / ("%s-%s.zip" % (PACK, version))
    write_zip(folder, zip_path)
    return {"version": version, "built": now, "guild": config["guild_id"],
            "folder": folder, "zip": zip_path,
            "members": len(roster), "roster_ids": set(roster), "eligible": eligible,
            "excluded": len([i for i in roster if i in excluded]),
            "professions": with_profs, "portraits": with_portrait, "with_data": set(chars),
            "recipes": recipes, "mapped": mapped, "misses": misses,
            "hash": content_hash(folder), "exclusions": excluded,
            "sheet": sheet, "gear": with_gear, "talents": with_talents, "dropped": dropped,
            "groups": groups, "placed": placed,
            "progress": progress is not None, "progress_said": progress_said}


def read_template(pack_dir=None):
    """Pack\\: the installed copy's, next to this script, else the repo's."""
    pack_dir = Path(pack_dir or (HERE / "Pack" if (HERE / "Pack").is_dir() else REPO / "Pack"))
    talents = pack_dir / "Talents.lua"
    return {"toc": (pack_dir / (PACK + ".toc")).read_text(encoding="utf-8"),
            "readme": (pack_dir / "README.md").read_bytes(),
            "talents": talents.read_bytes() if talents.is_file() else None}


# --------------------------------------------------------------------------- the checks

_LUA_CHECK = r"""
-- The pack's Lua files, in its TOC's order, in one environment (#134: Talents.lua
-- writes into the data Data.lua made).
local env = setmetatable({}, { __index = { type = type } })   -- WoW's, read only
for i = 1, #arg do
    local name = arg[i]:match("[^/\\]+$")
    local chunk, err = loadfile(arg[i])
    if not chunk then print("ERR " .. name .. " doesn't load: " .. tostring(err)) os.exit(1) end
    setfenv(chunk, env)
    local ok, err2 = pcall(chunk)
    if not ok then print("ERR " .. name .. " fails: " .. tostring(err2)) os.exit(1) end
end
for k in pairs(env) do
    if k ~= "ParsePartoutArmoryData" then print("ERR it sets the global " .. tostring(k)) os.exit(1) end
end
local d = env.ParsePartoutArmoryData
if type(d) ~= "table" or type(d.chars) ~= "table" then print("ERR no ParsePartoutArmoryData.chars") os.exit(1) end
print("VERSION " .. _VERSION)
print("FORMAT " .. tostring(d.format))
print("BUILT " .. tostring(d.built))
print("GUILD " .. tostring(d.guild))
local function num(v) return type(v) == "number" end
local function bad(what) print("ERR a malformed " .. what) os.exit(1) end
for id, c in pairs(d.chars) do
    if type(id) ~= "number" or type(c) ~= "table" or (c.a ~= nil and c.a ~= 1) then bad("character entry") end
    local sid = string.format("%d", id)
    if c.a == 1 then print("A " .. sid) end
    if c.g ~= nil then
        if type(c.g) ~= "string" or (c.ug ~= nil and not num(c.ug)) then bad("equipment") end
        local n = 0
        for slot in (c.g .. ";"):gmatch("([^;]*);") do
            n = n + 1
            if slot ~= "" and (not slot:match("^%d+:%d+[:%d]*$") or slot:find("::") or slot:sub(-1) == ":") then
                bad("equipment slot")
            end
        end
        if n ~= 17 then bad("equipment") end
        print("G " .. sid)
    end
    if c.t ~= nil then
        if type(c.t) ~= "string" or (c.ut ~= nil and not num(c.ut)) then bad("talents") end
        local parts = {}
        for part in (c.t .. ";"):gmatch("([^;]*);") do parts[#parts + 1] = part end
        local active = tonumber(parts[1] or "")
        if not parts[1]:match("^[12]$") or #parts < 2 or #parts > 3 or not parts[active + 1] then bad("talents") end
        for i = 2, #parts do
            local g = parts[i]
            local totals = g:match("^x,(.*)$")
            local body = totals or g
            if not body:match("^%d[,%d]*$") or body:match(",,") or body:sub(-1) == "," then bad("talent group") end
            local count = select(2, body:gsub(",", "")) + 1
            if (totals and count ~= 3) or (not totals and (count < 3 or (count - 3) % 2 ~= 0)) then
                bad("talent group")
            end
        end
        print("T " .. sid)
    end
end
if d.talents ~= nil then
    if type(d.talents) ~= "table" or type(d.talents.classes) ~= "table" then bad("Talents.lua") end
    print("TALENTS " .. tostring(d.talents.rev))
end
if d.progress ~= nil then
    local p = d.progress
    if type(p) ~= "table" or not num(p.at) or type(p.zones) ~= "table" or type(p.teams) ~= "table" then
        bad("Progress.lua")
    end
    for _, z in ipairs(p.zones) do
        if not num(z.id) or type(z.bosses) ~= "table" or type(z.killed) ~= "table" then bad("raid") end
    end
    for _, t in pairs(p.teams) do
        if type(t) ~= "table" or type(t.zones) ~= "table" then bad("team") end
    end
    print("PROGRESS " .. tostring(p.rev))
end
"""


def find_lua():
    for cand in (os.environ.get("PARSEPARTOUT_LUA"), shutil.which("lua5.1"), LUA_WINDOWS,
                 shutil.which("lua")):
        if cand and Path(cand).is_file():
            return cand
    return None


def toc_files(toc):
    """The Lua files a TOC loads, in order."""
    return [l.strip() for l in toc.splitlines()
            if l.strip() and not l.startswith("#") and l.strip().lower().endswith(".lua")]


def pack_check(zip_path, guild, lua=None):
    """Loads the zip's Lua files in its TOC's order, in Lua 5.1: {"fails", "a", "files", "g",
    "t", "talents", "progress"}: the ids with a = 1, the portrait files, the ids with equipment and
    with talents, Talents.lua's and Progress.lua's rev (None without it)."""
    lua = lua or find_lua()
    out = {"fails": [], "a": set(), "files": set(), "g": set(), "t": set(), "talents": None, "progress": None}
    with zipfile.ZipFile(zip_path) as z:
        names = z.namelist()
        toc = z.read("%s/%s.toc" % (PACK, PACK)).decode("utf-8") if "%s/%s.toc" % (PACK, PACK) in names else None
        luas = toc_files(toc) if toc is not None else ["Data.lua"]
        sources = [(n, z.read("%s/%s" % (PACK, n)) if "%s/%s" % (PACK, n) in names else None) for n in luas]
    prefix = "%s/Portraits/%d/" % (PACK, PORTRAIT)
    bad_names = []
    for n in names:
        if n.startswith(prefix):
            m = re.fullmatch(r"([0-9]+)\.tga", n[len(prefix):])
            if m:
                out["files"].add(int(m.group(1)))
            else:
                bad_names.append(n)
    fails = out["fails"]
    fails += ["the zip holds %s" % n for n in bad_names]
    if not names or any(not n.startswith(PACK + "/") for n in names):
        fails.append("the zip's root isn't %s/" % PACK)
    missing = [n for n, data in sources if data is None]
    if "Data.lua" not in luas or missing:
        fails += ["the zip has no %s" % n for n in (missing or ["Data.lua"])]
        return out
    for n in names:
        if n.endswith(".lua") and n[len(PACK) + 1:] not in luas:
            fails.append("the TOC doesn't load %s" % n)
    if lua is None:
        fails.append("no Lua 5.1 to load Data.lua (PARSEPARTOUT_LUA)")
        return out
    with tempfile.TemporaryDirectory() as tmp:
        paths = []
        for n, data in sources:
            (Path(tmp) / n).write_bytes(data)
            paths.append(str(Path(tmp) / n))
        (Path(tmp) / "check.lua").write_text(_LUA_CHECK, encoding="utf-8")
        r = subprocess.run([lua, str(Path(tmp) / "check.lua")] + paths,
                           capture_output=True, text=True, timeout=120)
    lines = r.stdout.splitlines()
    errs = [l[4:] for l in lines if l.startswith("ERR ")]
    if r.returncode or errs:
        fails += errs or ["Lua exited %d: %s" % (r.returncode, r.stderr.strip()[:200])]
        return out
    head = dict(l.split(" ", 1) for l in lines if l.split(" ", 1)[0] not in ("A", "G", "T"))
    if head.get("VERSION") != "Lua 5.1":
        fails.append("%s is %s, not Lua 5.1" % (lua, head.get("VERSION")))
    if head.get("FORMAT") != str(FORMAT):
        fails.append("its format is %s" % head.get("FORMAT"))
    if not re.fullmatch(r"[0-9]+", head.get("BUILT") or ""):
        fails.append("its built is %s" % head.get("BUILT"))
    if head.get("GUILD") != str(guild):
        fails.append("its guild is %s, not %d" % (head.get("GUILD"), guild))
    for key in ("A", "G", "T"):
        out[key.lower()] = {int(l[2:]) for l in lines if l.startswith(key + " ")}
    out["talents"], out["progress"] = head.get("TALENTS"), head.get("PROGRESS")
    return out


def load_check(zip_path, guild, lua=None):
    """(failures, ids with a = 1, portrait file ids): pack_check's first three."""
    c = pack_check(zip_path, guild, lua)
    return c["fails"], c["a"], c["files"]


def _ratio(n, d):
    return "%d/%d (%.1f %%)" % (n, d, 100.0 * n / d) if d else "%d/0" % n


def checks(b, last, lua=None):
    """[(name, "ok" | "FAIL" | "skip", detail)]. last: state.json's last published pack."""
    out = []

    def add(name, ok, detail):
        out.append((name, "ok" if ok else "FAIL", detail))

    if last:
        add("roster", b["members"] >= ROSTER_FLOOR * last["members"],
            "%d members, last published %d (at least %d %%)"
            % (b["members"], last["members"], ROSTER_FLOOR * 100))
    else:
        out.append(("roster", "skip", "no published pack yet"))
    n = len(b["eligible"])
    add("professions", n > 0 and len(b["professions"]) >= COVER_PROFESSIONS * n,
        _ratio(len(b["professions"]), n))
    add("portraits", n > 0 and len(b["portraits"]) >= COVER_PORTRAITS * n,
        _ratio(len(b["portraits"]), n))
    add("recipes", b["recipes"] > 0 and b["mapped"] >= COVER_RECIPES * b["recipes"],
        "%s mapped to spells" % _ratio(b["mapped"], b["recipes"]))
    if last:
        before = set(last["ids"])
        remaining = before - b["exclusions"] - (before - b["roster_ids"])
        kept = len(b["with_data"] & remaining)
        add("last pack", kept >= LAST_PACK_FLOOR * len(remaining),
            "%s of the last pack's characters still in the roster have data" % _ratio(kept, len(remaining)))
    else:
        out.append(("last pack", "skip", "no published pack yet"))
    c = pack_check(b["zip"], b["guild"], lua)
    fails, a_ids, files = c["fails"], c["a"], c["files"]
    add("pack loads", not fails, "; ".join(fails) or "its Lua runs in Lua 5.1, in the TOC's order")
    if not fails:
        add("portrait files", a_ids == files == b["portraits"],
            "a = 1 on %d, %d files, %d built" % (len(a_ids), len(files), len(b["portraits"])))
    if b.get("sheet"):
        # The sheet's coverage gates only its own keys: reported, never a FAIL.
        n = len(b["eligible"])
        for name, ids in (("equipment", b["gear"]), ("talents", b["talents"])):
            gone = [d for d in b["dropped"] if d.startswith(name + ": ")]
            out.append((name, "skip" if gone else "ok",
                        ("left out of the pack: " + gone[0][len(name) + 2:]) if gone else _ratio(len(ids), n)))
        if b["talents"]:
            out.append(("talent detail", "ok", "%s groups placed node by node"
                        % _ratio(b["placed"], b["groups"])))
        if not fails:
            add("sheet in the pack", c["g"] == b["gear"] and c["t"] == b["talents"]
                and (c["talents"] is not None) == bool(b["talents"]),
                "g on %d, t on %d, Talents.lua %s" % (len(c["g"]), len(c["t"]),
                                                      "rev %s" % c["talents"] if c["talents"] else "absent"))
    elif not fails and (c["g"] or c["t"] or c["talents"]):
        add("sheet in the pack", False, "equipment or talents in a pack built without the sheet")
    if b.get("progress_said") is not None:      # Warcraft Logs' (#165): said, never a FAIL
        out.append(("raid progress", "ok" if b["progress"] else "skip", b["progress_said"]))
    if not fails and (c["progress"] is not None) != bool(b.get("progress")):
        add("progress loads", False, "the pack and its Progress.lua don't agree")
    return out


def upload_due(content, last, now):
    """(due, why): the content changed, or the last upload is RENEW_DAYS old. last: the newest
    hosted file's record (`run`), None when nothing is hosted."""
    if not last:
        return True, "no pack hosted"
    if content != last.get("hash"):
        return True, "the content changed"
    age = (now - last.get("uploaded", 0)) / 86400
    if age >= RENEW_DAYS:
        return True, "unchanged, but the last upload is %d days old" % age
    return False, "unchanged since the upload %d days ago" % age


# --------------------------------------------------------------------------- the run lock

class Busy(Exception):
    """Another run (or `remove`, `install`) holds the work folder."""


if os.name == "nt":
    import msvcrt

    def _lock(f):
        f.seek(0)
        msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)

    def _unlock(f):
        f.seek(0)
        msvcrt.locking(f.fileno(), msvcrt.LK_UNLCK, 1)
else:
    import fcntl

    def _lock(f):
        fcntl.flock(f.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)

    def _unlock(f):
        fcntl.flock(f.fileno(), fcntl.LOCK_UN)


class RunLock:
    """One run at a time in the work folder: the task, a manual run, `remove`, `install`. An
    OS lock on run.lock, which the system releases with its process: a run killed at the
    task's time limit leaves no lock behind (the plan's "a dead run's lock is stale")."""

    def __init__(self, work, wait=0, sleep=time.sleep, clock=time.monotonic):
        self.path = Path(work) / "run.lock"
        self.wait, self.sleep, self.clock = wait, sleep, clock
        self.f = None

    def __enter__(self):
        self.path.parent.mkdir(parents=True, exist_ok=True)
        f = open(self.path, "a+b")
        deadline = self.clock() + self.wait
        told = False
        while True:
            try:
                _lock(f)
                break
            except OSError:
                if self.clock() >= deadline:
                    f.close()
                    raise Busy("another run holds %s" % self.path)
                if not told:
                    say("waiting for the run in progress to finish...")
                    told = True
                self.sleep(5)
        self.f = f
        return self

    def __exit__(self, *exc):
        try:
            _unlock(self.f)
        finally:
            self.f.close()
            self.f = None


# --------------------------------------------------------------------------- publishing

USER_AGENT = "ParsePartout-armory-pack/1.0"
MONTHS_FR = ("janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août",
             "septembre", "octobre", "novembre", "décembre")
MONTHS_EN = ("January", "February", "March", "April", "May", "June", "July", "August",
             "September", "October", "November", "December")


# An attempt that may have put a file up: status lists it until `deleted` (or it's found).
UNCERTAIN = ("uncertain", "sending")


class UploadError(Exception):
    """CurseForge refused the file, or no clear answer came. uncertain: it may have landed."""

    def __init__(self, message, uncertain=False):
        super().__init__(message)
        self.uncertain = uncertain


def next_version(state, now):
    """The day's date, then .2, .3...: a version already uploaded or tried is never reused
    (CurseForge refuses a duplicate, and one that did land is never sent twice)."""
    base = version_of(now)
    used = set(state.get("versions_used") or [])
    if base not in used:
        return base
    n = 2
    while "%s.%d" % (base, n) in used:
        n += 1
    return "%s.%d" % (base, n)


def changelog(now, chars, portraits):
    """The upload's one line, French then English."""
    d = datetime.date.fromtimestamp(now)
    return ("Données du %s %s %d : %d personnages, %d portraits. / "
            "Data from %s %d, %d: %d characters, %d portraits."
            % ("1er" if d.day == 1 else d.day, MONTHS_FR[d.month - 1], d.year, chars, portraits,
               MONTHS_EN[d.month - 1], d.day, d.year, chars, portraits))


def metadata(config, version, text, release="release", name=None):
    """The upload's metadata part (CurseForge's upload API)."""
    m = {"changelog": text, "changelogType": "markdown",
         "displayName": name or "Parse Partout Armurerie %s" % version,
         "releaseType": release, "gameVersions": [config["curseforge_game_version"]]}
    r = config.get("curseforge_requires")
    if r:
        m["relations"] = {"projects": [{"slug": r["slug"], "projectID": r["project"],
                                        "type": "requiredDependency"}]}
    return m


def read_token(path=None):
    """The upload token, never printed nor logged."""
    path = Path(path or TOKEN_FILE)
    try:
        t = path.read_text(encoding="utf-8-sig").strip()
    except OSError:
        raise BuildError("no upload token in %s" % path)
    if not re.fullmatch(r"[A-Za-z0-9-]{16,128}", t):
        raise BuildError("%s doesn't hold one upload token" % path)
    return t


def multipart(meta, filename, data):
    """(content type, body): the metadata part, then the file."""
    boundary = "ParsePartoutArmory" + uuid.uuid4().hex
    b = boundary.encode("ascii")
    body = (b"--" + b + b"\r\nContent-Disposition: form-data; name=\"metadata\"\r\n"
            b"Content-Type: application/json\r\n\r\n" + json.dumps(meta).encode("utf-8") + b"\r\n"
            b"--" + b + b"\r\nContent-Disposition: form-data; name=\"file\"; filename=\""
            + filename.encode("ascii") + b"\"\r\nContent-Type: application/zip\r\n\r\n"
            + data + b"\r\n--" + b + b"--\r\n")
    return "multipart/form-data; boundary=" + boundary, body


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **kw):
        return None                     # the token never follows a redirect elsewhere


def http(method, url, headers, data=None, timeout=UPLOAD_TIMEOUT):
    """(status, body). A timeout or a dropped connection may have delivered the request:
    UploadError(uncertain=True). No answer at all (no route, refused) didn't."""
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.build_opener(_NoRedirect).open(req, timeout=timeout) as r:
            return r.status, r.read()
    except urllib.error.HTTPError as e:
        try:
            return e.code, e.read(2000)
        finally:
            e.close()
    except (TimeoutError, ConnectionResetError) as e:
        raise UploadError("no answer: %s" % e, uncertain=True)
    except urllib.error.URLError as e:
        uncertain = isinstance(e.reason, (TimeoutError, ConnectionResetError))
        raise UploadError("no answer: %s" % e.reason, uncertain=uncertain)


def _short(body, token):
    text = body.decode("utf-8", "replace") if isinstance(body, bytes) else str(body)
    return re.sub(r"\s+", " ", text.replace(token, "***")).strip()[:300]


def upload(zip_path, project, meta, token, transport=http):
    """Posts the zip to the project: CurseForge's new file id."""
    ctype, body = multipart(meta, Path(zip_path).name, Path(zip_path).read_bytes())
    status, answer = transport("POST", "%s/api/projects/%d/upload-file" % (UPLOAD_HOST, project),
                               {"X-Api-Token": token, "Content-Type": ctype,
                                "User-Agent": USER_AGENT}, body)
    if not 200 <= status < 300:
        # A 5xx may come from a gateway after CurseForge took the file: uncertain (Codex on #61).
        raise UploadError("CurseForge answered HTTP %d: %s" % (status, _short(answer, token)),
                          uncertain=status >= 500)
    try:
        fid = json.loads(answer.decode("utf-8"))["id"]
    except (ValueError, KeyError, TypeError, AttributeError):
        fid = None
    if not _num(fid):                   # a 2xx without an id: it may well be up
        raise UploadError("HTTP %d without a file id: %s" % (status, _short(answer, token)),
                          uncertain=True)
    return fid


def game_versions(token, transport=http):
    status, body = transport("GET", UPLOAD_HOST + "/api/game/versions",
                             {"X-Api-Token": token, "User-Agent": USER_AGENT})
    if status != 200:
        raise UploadError("game versions: HTTP %d: %s" % (status, _short(body, token)))
    return json.loads(body.decode("utf-8"))


def _prune(state, now):
    """Keeps state.json small: versions used in the last days, the last attempts and every
    uncertain one (status lists those)."""
    floor = version_of(now - 3 * 86400)
    state["versions_used"] = [v for v in state.get("versions_used") or [] if v[:10] >= floor]
    att = state.get("attempts") or []
    keep = set(range(max(0, len(att) - 20), len(att)))
    state["attempts"] = [a for i, a in enumerate(att)
                         if i in keep or a.get("outcome") in UNCERTAIN]


def newest_hosted(state):
    """The newest file still hosted, the renewal's reference: none (the owner deleted it, or
    nothing went up yet) makes an upload due at once (Codex on #61)."""
    files = state.get("files") or []
    return files[-1] if files else None


def baseline_of(state):
    """What the roster and last-pack checks compare with: the last upload's build, or the
    build a --rebaseline accepted since."""
    return state.get("baseline") or state.get("published")


def baseline_record(b, now):
    return {"members": b["members"], "ids": sorted(b["with_data"]), "at": now}


def run(armory, config, work, recipe_map, iface, template, first=False, rebaseline=False,
        now=None, fetch_errors=(), lua=None, token=None, transport=None):
    """build, the checks, then the upload when it is due. Called under the run lock.
    Returns the exit code; state.json records the run."""
    now = int(now if now is not None else time.time())
    work = Path(work)
    state = read_state(work)
    version = next_version(state, now)
    b = build(armory, config, work, recipe_map, iface, template, now=now,
              fetch_errors=fetch_errors, version=version)
    results = checks(b, None if rebaseline else baseline_of(state), lua)
    if rebaseline:
        results.append(("rebaseline", "skip", "the roster and last-pack checks waived by hand"))
    try:
        leaked = read_exclusions(work / "exclude.txt") & b["with_data"]
        if leaked:
            results.append(("exclusions", "FAIL", "%d character(s) excluded since the build began"
                            % len(leaked)))
    except BuildError as e:             # edited mid-run and unreadable: this build is unverified
        leaked = True
        results.append(("exclusions", "FAIL", "exclude.txt can't be read again: %s" % e))
    due = upload_due(b["hash"], newest_hosted(state), now)
    report(b, results, due)
    record = {"at": now, "version": version, "due": due[1],
              "checks": [[n, s, d] for n, s, d in results]}
    state["last_run"] = record

    def done(result, code):
        record["result"] = result
        _prune(state, now)
        write_state(work, state)
        say(result)
        return code

    if any(s == "FAIL" for _, s, _ in results):
        if leaked:                      # deploy.ps1 -Pack must not find it either (Codex on #61)
            clear_staging(work)
        return done("a check failed: nothing uploaded", EXIT_CHECK)
    if rebaseline:                      # accepted: the next runs check against this build
        state["baseline"] = baseline_record(b, now)
    if not due[0]:
        return done("nothing to upload: " + due[1], EXIT_OK)
    if not state.get("first_upload") and not first:
        return done("checked; the first upload is by hand: run --first", EXIT_OK)
    for k in ("curseforge_project", "curseforge_game_version"):
        if not config.get(k):
            return done("stopped: the configuration has no %s" % k, EXIT_STOPPED)
    try:
        tok = (token or read_token)()   # looked up now: a patched read_token is the one read
    except BuildError as e:
        return done("stopped: %s" % e, EXIT_STOPPED)
    meta = metadata(config, version, changelog(now, len(b["with_data"]), len(b["portraits"])))
    attempt = {"version": version, "at": now, "outcome": "sending"}
    state.setdefault("versions_used", []).append(version)
    state.setdefault("attempts", []).append(attempt)
    write_state(work, state)            # the version is used before the POST goes
    try:
        fid = upload(b["zip"], config["curseforge_project"], meta, tok, transport or http)
    except UploadError as e:
        attempt["outcome"] = "uncertain" if e.uncertain else "failed"
        attempt["error"] = str(e)
        return done("upload %s: %s" % (attempt["outcome"], e), EXIT_UPLOAD)
    attempt.update(outcome="uploaded", file=fid)
    ids = sorted(b["with_data"])
    state["published"] = {"version": version, "file": fid, "uploaded": now, "hash": b["hash"],
                          "members": b["members"], "ids": ids,
                          "characters": len(ids), "portraits": len(b["portraits"])}
    state.setdefault("files", []).append({"file": fid, "version": version, "uploaded": now,
                                          "hash": b["hash"], "ids": ids})
    state["baseline"] = baseline_record(b, now)
    state.setdefault("first_upload", {"version": version, "file": fid, "at": now})
    return done("uploaded %s as file %d" % (version, fid), EXIT_OK)


def test_upload(config, work, iface, template, now, token=None, transport=None):
    """A pack with no character, as an alpha, to check the project before any guild data goes
    (docs/ARMORY.md, Delivery 5.1). status lists it until `deleted` records it."""
    for k in ("curseforge_project", "curseforge_game_version"):
        if not config.get(k):
            raise BuildError("the configuration has no %s" % k)
    tok = (token or read_token)()
    folder = Path(work) / "test-upload" / PACK
    if folder.parent.exists():
        shutil.rmtree(folder.parent)
    folder.mkdir(parents=True)
    (folder / "Data.lua").write_bytes(data_lua({}, now, config["guild_id"]).encode("utf-8"))
    (folder / (PACK + ".toc")).write_bytes(
        toc_text(template["toc"], iface, "test", config.get("curseforge_project")).encode("utf-8"))
    (folder / "README.md").write_bytes(template["readme"])
    zip_path = folder.parent / ("%s-test.zip" % PACK)
    write_zip(folder, zip_path)
    meta = metadata(config, "test",
                    "Fichier de test, sans données : supprimé après la vérification. / "
                    "Test file, no data: deleted after the check.",
                    release="alpha", name="Test (no data, to delete)")
    state = read_state(work)
    try:
        fid = upload(zip_path, config["curseforge_project"], meta, tok, transport or http)
    except UploadError as e:
        state.setdefault("test_files", []).append({"file": None, "at": now, "error": str(e)})
        write_state(work, state)
        raise
    state.setdefault("test_files", []).append({"file": fid, "at": now})
    write_state(work, state)
    return fid


# --------------------------------------------------------------------------- the files hosted

def _day(t):
    return datetime.datetime.fromtimestamp(t).strftime("%Y-%m-%d %H:%M")


def status_lines(state, now, task=None):
    """What `status` prints: the last run, the uploads, what to delete, the task."""
    out = []
    lr = state.get("last_run")
    if lr:
        out.append("Last run: %s, version %s: %s" % (_day(lr["at"]), lr["version"],
                                                     lr.get("result", "unfinished")))
        out += ["  FAIL %s: %s" % (n, d) for n, s, d in lr.get("checks", []) if s == "FAIL"]
    else:
        out.append("No run yet.")
    pub = state.get("published")
    if pub:
        out.append("Last upload: %s, file %d, %s (%d days ago): %d characters, %d portraits"
                   % (pub["version"], pub["file"], _day(pub["uploaded"]),
                      (now - pub["uploaded"]) // 86400, pub["characters"], pub["portraits"]))
    out.append("First upload: %s" % (
        "%s, file %d" % (state["first_upload"]["version"], state["first_upload"]["file"])
        if state.get("first_upload") else "not yet (run --first, after the guild's notice week)"))
    files = state.get("files") or []
    if files:
        out.append("Hosted files (delete each older one once the newest is live on CurseForge):")
        for i, f in enumerate(files):
            age = (now - f["uploaded"]) // 86400
            note = "newest" if i == len(files) - 1 else "DELETE once the newest is live"
            if age >= FLAG_DAYS:
                note += "; %d DAYS OLD: replace or delete it before day 30" % age
            out.append("  file %d, %s, %s: %s" % (f["file"], f["version"], _day(f["uploaded"]), note))
    for a in state.get("attempts") or []:
        if a.get("outcome") in UNCERTAIN:
            out.append("Upload of %s on %s %s: it may be on CurseForge; delete it if it is, then "
                       "`deleted %s`" % (a["version"], _day(a["at"]), a["outcome"], a["version"]))
    for t in state.get("test_files") or []:
        if t.get("file"):
            out.append("Test file %d (%s): delete it, then `deleted %d`" % (t["file"], _day(t["at"]), t["file"]))
    for r in state.get("removals") or []:
        holders = [f for f in files if r["id"] in f["ids"]]
        if holders:
            out.append("Removal of %d (%s): delete file(s) %s, then run, today"
                       % (r["id"], _day(r["at"]), ", ".join(str(f["file"]) for f in holders)))
        if r.get("cleanup", "done") != "done":
            out.append("Removal of %d: local cleanup incomplete (%s): run `remove %d` again"
                       % (r["id"], r["cleanup"], r["id"]))
    if task is None:
        out.append("Task: not installed (install --at HH:MM)")
    else:
        out.append("Task: %s, next run %s, last run %s (result %s)"
                   % (task.get("state"), task.get("next") or "-", task.get("last") or "-",
                      task.get("result")))
    return out


def mark_deleted(state, keys, now):
    """Records files the owner deleted on CurseForge, by file id or version. Returns the keys
    nothing matched."""
    unmatched = []
    for k in keys:
        hit = False
        kept = []
        for f in state.get("files") or []:
            if k in (str(f["file"]), f["version"]):
                hit = True
                state.setdefault("deleted", []).append(
                    {"file": f["file"], "version": f["version"], "deleted": now})
            else:
                kept.append(f)
        state["files"] = kept
        for a in state.get("attempts") or []:
            if a["version"] == k and a.get("outcome") in UNCERTAIN:
                a["outcome"] = "deleted"
                hit = True
        tests = [t for t in state.get("test_files") or [] if str(t.get("file")) != k]
        if len(tests) != len(state.get("test_files") or []):
            hit = True
            state["test_files"] = tests
        if not hit:
            unmatched.append(k)
    return unmatched


def remove(work, cid, armory, addons=None, now=None, wait=LOCK_WAIT):
    """A removal request (docs/ARMORY.md, "The removal procedure", step 1): under the run lock,
    so after any run in progress, the id is excluded and purged from the fetcher's cache, the
    staging folder, the converted portraits and a pack deployed in the game."""
    now = int(now if now is not None else time.time())
    work = Path(work)
    with RunLock(work, wait=wait):
        p = work / "exclude.txt"
        if cid not in read_exclusions(p):
            lead = ""
            if p.is_file() and p.read_bytes() and not p.read_bytes().endswith(b"\n"):
                lead = "\n"
            with open(p, "a", encoding="utf-8") as f:
                f.write("%s%d  # removed %s\n" % (lead, cid, _day(now)[:10]))
        # On record before any cleanup can fail, so status keeps the files to withdraw whatever
        # happens next; a second `remove` finishes the cleanup (Codex on #61).
        state = read_state(work)
        removals = state.setdefault("removals", [])
        rec = next((r for r in removals if r["id"] == cid), None)
        if rec is None:
            rec = {"id": cid, "at": now}
            removals.append(rec)
        rec["cleanup"] = "pending"
        write_state(work, state)
        errors = []

        def step(what, fn):
            try:
                return fn()
            except Exception as e:      # any of them: recorded, the others still run
                errors.append("%s: %s" % (what, e))
                return None

        purged = step("the fetcher's cache", lambda: armory.purge(cid))
        step("staging", lambda: clear_staging(work))
        step("the converted portrait", lambda: Portraits(work).drop(cid))
        deployed = Path(addons or ADDONS) / PACK
        had_deployed = deployed.is_dir()
        if had_deployed:
            step("the deployed pack", lambda: shutil.rmtree(deployed))
        rec["cleanup"] = "; ".join(errors) if errors else "done"
        write_state(work, state)
    return {"cache": purged or {"api": 0, "media": 0}, "deployed": had_deployed and not deployed.exists(),
            "files": [f["file"] for f in state.get("files") or [] if cid in f["ids"]],
            "errors": errors}


# --------------------------------------------------------------------------- install and the task

def git(args, cwd=REPO):
    r = subprocess.run(["git"] + list(args), cwd=cwd, capture_output=True, text=True)
    if r.returncode:
        raise BuildError("git %s: %s" % (" ".join(args), r.stderr.strip()))
    return r.stdout.strip()


class Tasks:
    """The scheduled task, through PowerShell's ScheduledTasks module. Values go through the
    environment, never through a command line to quote."""

    def _ps(self, script, **env):
        e = dict(os.environ, PPA_TASK=TASK, **{"PPA_" + k.upper(): str(v) for k, v in env.items()})
        r = subprocess.run(["pwsh", "-NoProfile", "-NonInteractive", "-Command",
                            "$ErrorActionPreference = 'Stop'\n" + script],
                           capture_output=True, text=True, env=e)
        if r.returncode:
            raise BuildError("the scheduled task: %s" % (r.stderr.strip() or r.stdout.strip()))
        return r.stdout.strip()

    def state(self):
        """None when absent, else {state, next, last, result}."""
        out = self._ps(
            "$t = Get-ScheduledTask -TaskName $env:PPA_TASK -ErrorAction SilentlyContinue\n"
            "if ($t) { $i = $t | Get-ScheduledTaskInfo\n"
            "  $f = { param($d) if ($d -and $d.Year -gt 2000) { $d.ToString('yyyy-MM-dd HH:mm') } else { '' } }\n"
            "  @{ state = [string]$t.State; next = (& $f $i.NextRunTime); last = (& $f $i.LastRunTime);"
            " result = $i.LastTaskResult } | ConvertTo-Json -Compress }\n"
            "exit 0")                   # a missing task, silenced, would still exit 1
        return json.loads(out) if out else None

    def register(self, app, python, at, enabled):
        self._ps(
            "$pwsh = (Get-Process -Id $PID).Path\n"
            "$arg = '-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File \"' + "
            "(Join-Path $env:PPA_APP 'run.ps1') + '\" -Python \"' + $env:PPA_PYTHON + '\"'\n"
            "$a = New-ScheduledTaskAction -Execute $pwsh -Argument $arg -WorkingDirectory $env:PPA_APP\n"
            "$t = New-ScheduledTaskTrigger -Daily -At $env:PPA_AT\n"
            "$s = New-ScheduledTaskSettingsSet -StartWhenAvailable -MultipleInstances IgnoreNew "
            "-ExecutionTimeLimit (New-TimeSpan -Minutes 30)\n"
            "$p = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) "
            "-LogonType Interactive\n"
            "Register-ScheduledTask -TaskName $env:PPA_TASK -Action $a -Trigger $t -Settings $s "
            "-Principal $p -Force | Out-Null\n"
            "if ($env:PPA_ENABLED -ne 'True') { Disable-ScheduledTask -TaskName $env:PPA_TASK | Out-Null }",
            app=app, python=python, at=at, enabled=enabled)

    def enable(self):
        self._ps("Enable-ScheduledTask -TaskName $env:PPA_TASK | Out-Null")


def install(work, at=None, git=git, tasks=None, python=None, now=None):
    """Copies what the task runs into app\\ (from a clean main only) and registers the task:
    disabled the first time, its enabled state kept after."""
    now = int(now if now is not None else time.time())
    work = Path(work)
    branch = git(["rev-parse", "--abbrev-ref", "HEAD"])
    if branch != "main":
        raise BuildError("install runs from main, not %s" % branch)
    if git(["status", "--porcelain"]):
        raise BuildError("the checkout has uncommitted changes")
    state = read_state(work)
    at = at or state.get("task_at")
    if not at or not re.fullmatch(r"([01][0-9]|2[0-3]):[0-5][0-9]", at):
        raise BuildError("the task's hour: install --at HH:MM")
    config = load_config(CONFIG)
    files = {"armory_pack.py": HERE / "armory_pack.py", "armory_pack.json": CONFIG,
             "armory.py": locate("armory.py", "Tools/Armory/armory.py"),
             "run.ps1": HERE / "armory_run.ps1",
             "armory_talents.json": HERE / "armory_talents.json",
             "armory_progress.py": HERE / "armory_progress.py",      # the raid progress (#165)
             "wcl.py": locate("wcl.py", "Tools/WarcraftLogs/wcl.py")}
    csv_path = sla_csv(config["skill_line_ability_build"])
    files[csv_path.name] = csv_path
    iface = interface()
    commit = git(["rev-parse", "HEAD"])
    tasks = tasks or Tasks()
    with RunLock(work):                 # never while a run uses app\
        new, app = work / "app.new", work / "app"
        if new.exists():
            shutil.rmtree(new)
        new.mkdir(parents=True)
        for name, src in files.items():
            shutil.copyfile(src, new / name)
        shutil.copytree(REPO / "Pack", new / "Pack")
        (new / "interface.txt").write_text(iface + "\n", encoding="utf-8")
        (new / "installed.json").write_text(json.dumps({"commit": commit, "at": now}), encoding="utf-8")
        if app.exists():
            shutil.rmtree(app)
        os.replace(new, app)
        current = tasks.state()
        enabled = current is not None and current.get("state") != "Disabled"
        tasks.register(app, python or sys.executable, at, enabled)
        state = read_state(work)
        state["task_at"] = at
        state["installed"] = {"commit": commit, "at": now}
        write_state(work, state)
    return {"app": app, "commit": commit, "enabled": enabled, "at": at}


def enable(work, tasks=None):
    """Turns the task on, once the first upload is recorded."""
    if not read_state(work).get("first_upload"):
        raise BuildError("no first upload recorded yet: run --first comes before enable")
    tasks = tasks or Tasks()
    if tasks.state() is None:
        raise BuildError("the task isn't installed: install --at HH:MM")
    tasks.enable()


# --------------------------------------------------------------------------- the command

def report(b, results, due):
    size = lambda p: os.path.getsize(p) // 1024
    portraits = sum(f.stat().st_size for f in (b["folder"] / "Portraits").rglob("*.tga")) // 1024
    say("Pack %s: %d eligible (%d members, %d excluded)" % (
        b["version"], len(b["eligible"]), b["members"], b["excluded"]))
    if b["misses"]:
        say("  misses: " + ", ".join("%s %d" % kv for kv in sorted(b["misses"].items())))
    say("  Data.lua %d KB, portraits %d KB, zip %d KB" % (
        size(b["folder"] / "Data.lua"), portraits, size(b["zip"])))
    if b.get("sheet"):
        say("  sheet: equipment on %d, talents on %d (%d of %d groups placed)%s" % (
            len(b["gear"]), len(b["talents"]), b["placed"], b["groups"],
            "; left out: " + "; ".join(b["dropped"]) if b["dropped"] else ""))
    say("  %s" % b["folder"])
    for name, state, detail in results:
        say("  %-4s %-15s %s" % (state, name, detail))
    say("  upload %s: %s" % ("due" if due[0] else "not due", due[1]))


def fetcher():
    """The shared fetcher: (Armory(), its errors)."""
    sys.path.insert(0, str(locate("armory.py", "Tools/Armory/armory.py").parent))
    import armory as f
    return f.Armory(), (f.ArmoryError,)


def _build_or_run(args, armory, transport, now):
    with RunLock(WORK):                 # a build empties staging: never under a run
        if args.cmd == "run":
            open_log(WORK, now)
        clear_staging(WORK)             # before any input is read
        config = load_config(CONFIG)
        fetch_errors = ()
        if armory is None:
            armory, fetch_errors = fetcher()
        WORK.mkdir(parents=True, exist_ok=True)
        recipes = load_recipe_map(sla_csv(config["skill_line_ability_build"]))
        iface, template = interface(), read_template()
        if args.cmd == "run":
            return run(armory, config, WORK, recipes, iface, template, first=args.first,
                       rebaseline=args.rebaseline, now=now, fetch_errors=fetch_errors,
                       transport=transport)
        state = read_state(WORK)
        b = build(armory, config, WORK, recipes, iface, template, now=now,
                  fetch_errors=fetch_errors, sheet=True if args.sheet else None)
        results = checks(b, baseline_of(state))
        report(b, results, upload_due(b["hash"], newest_hosted(state), b["built"]))
        return EXIT_CHECK if any(state == "FAIL" for _, state, _ in results) else EXIT_OK


def main(argv=None, armory=None, transport=None, tasks=None, git_run=None, now=None):
    global _log
    p = argparse.ArgumentParser(prog="armory_pack.py", description=__doc__.split("\n\n")[0])
    sub = p.add_subparsers(dest="cmd", required=True)
    bp = sub.add_parser("build", help="build the pack in the work folder and check it (no upload)")
    bp.add_argument("--sheet", action="store_true",
                    help="with the equipment and talents (#134), whatever the configuration says")
    r = sub.add_parser("run", help="build, check, and upload when due (the task's command)")
    r.add_argument("--first", action="store_true", help="the first upload, by hand, with the owner's OK")
    r.add_argument("--rebaseline", action="store_true",
                   help="accept a real large change: waive the roster and last-pack checks")
    sub.add_parser("status", help="the last run, the hosted files, what to delete, the task")
    rm = sub.add_parser("remove", help="a removal request: exclude and purge a character id")
    rm.add_argument("character_id", type=int)
    d = sub.add_parser("deleted", help="record files deleted on CurseForge (file ids or versions)")
    d.add_argument("keys", nargs="+")
    i = sub.add_parser("install", help="the installed copy and the scheduled task (from a clean main)")
    i.add_argument("--at", help="the task's daily hour, HH:MM (kept from the last install)")
    sub.add_parser("enable", help="turn the task on (after the first upload)")
    v = sub.add_parser("versions", help="CurseForge's game versions, to pin Forever's id")
    v.add_argument("--match", default="1.60", help="a part of the name (default 1.60)")
    sub.add_parser("test-upload", help="upload a pack with no data, to check the project")
    args = p.parse_args(argv)
    now = int(now if now is not None else time.time())
    transport = transport or http
    try:
        if args.cmd in ("build", "run"):
            return _build_or_run(args, armory, transport, now)
        if args.cmd == "status":
            try:
                task = (tasks or Tasks()).state()
            except (BuildError, OSError) as e:
                task = {"state": "unknown (%s)" % e}
            print("\n".join(status_lines(read_state(WORK), now, task)))
            return EXIT_OK
        if args.cmd == "remove":
            open_log(WORK, now)
            if armory is None:
                armory, _ = fetcher()
            out = remove(WORK, args.character_id, armory, now=now)
            say("removed %d: excluded, %d cached answer(s) and %d render(s) purged%s"
                % (args.character_id, out["cache"]["api"], out["cache"]["media"],
                   ", the deployed pack deleted" if out["deployed"] else ""))
            say("next: delete file(s) %s on CurseForge, `deleted` them, then run, today"
                % (", ".join(map(str, out["files"])) or "(none hosted)"))
            if out["errors"]:
                say("local cleanup incomplete: %s. Run remove %d again."
                    % ("; ".join(out["errors"]), args.character_id))
                return EXIT_STOPPED
            return EXIT_OK
        if args.cmd == "deleted":
            with RunLock(WORK, wait=LOCK_WAIT):
                state = read_state(WORK)
                unmatched = mark_deleted(state, args.keys, now)
                write_state(WORK, state)
            if unmatched:
                say("not hosted nor tried: %s" % ", ".join(unmatched))
                return EXIT_STOPPED
            return EXIT_OK
        if args.cmd == "install":
            out = install(WORK, args.at, git=git_run or git, tasks=tasks, now=now)
            say("installed %s at %s; the task runs daily at %s, %s"
                % (out["commit"][:7], out["app"], out["at"], "enabled" if out["enabled"] else "disabled"))
            return EXIT_OK
        if args.cmd == "enable":
            enable(WORK, tasks)
            say("the task is enabled")
            return EXIT_OK
        if args.cmd == "versions":
            for g in game_versions(read_token(), transport):
                name = str(g.get("name", ""))
                if args.match.lower() in name.lower():
                    print("%s  type %s  %s" % (g.get("id"), g.get("gameVersionTypeID"), name))
            return EXIT_OK
        if args.cmd == "test-upload":
            with RunLock(WORK):
                fid = test_upload(load_config(CONFIG), WORK, interface(), read_template(), now,
                                  transport=transport)
            say("uploaded the test file as file %d: delete it on CurseForge, then `deleted %d`"
                % (fid, fid))
            return EXIT_OK
    except Busy as e:
        say("busy: %s" % e)
        return EXIT_BUSY
    except UploadError as e:
        say("%s failed: %s" % (args.cmd, e))
        return EXIT_UPLOAD
    except BuildError as e:
        say("%s stopped: %s" % (args.cmd, e))
        return EXIT_STOPPED
    finally:
        _log = None


if __name__ == "__main__":
    sys.exit(main())
