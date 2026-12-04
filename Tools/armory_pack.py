"""The Armory data pack's builder (#36, docs/ARMORY.md section 2).

Reads the guild from Battle.net's profile API through the shared fetcher
(References\\Tools\\Armory\\armory.py, the `armory` skill) and writes the pack,
ParsePartout_Armory: Data.lua (professions and recipe spells, keyed by the Armory id, no
names) and Portraits\\64\\<id>.tga. Then it checks the result. Nothing is uploaded here.

    python Tools/armory_pack.py build          # staging\\ParsePartout_Armory and its zip
    pwsh Tools/deploy.ps1 -Pack <staging>\\ParsePartout_Armory    # to look at it in game

Its work folder is %LOCALAPPDATA%\\ParsePartoutArmory (PARSEPARTOUT_ARMORY_WORK overrides):
exclude.txt (character ids, one per line: they are never fetched), state.json (the last
published pack, written by `run`), staging\\ and portraits\\ (the converted avatars).
Guild data stays there: never in a repo, an issue, a PR or a test fixture.

Exit codes: 0 built and every check passed, 1 a check failed, 2 the build stopped.
"""
import argparse
import collections
import csv
import datetime
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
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
ROSTER_FLOOR = 0.90
LAST_PACK_FLOOR = 0.90
RENEW_DAYS = 14

PORTRAIT = 64
# Part of each converted portrait's record: a change here converts every avatar again.
PORTRAIT_SETTINGS = "avatar 64x64 LANCZOS RGB, TGA uncompressed, v1"
LUA_WINDOWS = r"C:\Program Files (x86)\Lua\5.1\lua.exe"


class BuildError(Exception):
    """The build can't go on: nothing is written past this point."""


def say(*a):
    print(*a, file=sys.stderr, flush=True)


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
    p = c.get("curseforge_project")
    if p is not None and (not isinstance(p, int) or isinstance(p, bool)):
        raise BuildError("the configuration's curseforge_project is not a number")
    return c


def read_exclusions(path):
    """The excluded character ids. A line that isn't an id stops the build: an opt-out that
    can't be read must never be published."""
    ids = set()
    try:
        text = Path(path).read_text(encoding="utf-8-sig")
    except FileNotFoundError:
        return ids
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
    m = re.search(r"^## Interface:\s*(\d+)\s*$", Path(toc).read_text(encoding="utf-8"), re.M)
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

def data_lua(chars, built, guild):
    """Data.lua's text. chars: {id: {"p": [(line, skill, max, [spells])], "a": bool}}.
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
        out.append("        [%d] = { %s }," % (cid, ", ".join(parts)))
    out += ["    },", "}", ""]
    return "\n".join(out)


def toc_text(template, iface, version, project):
    lines = []
    for line in template.splitlines():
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
    the TOC without `## Version`."""
    h = hashlib.sha256()
    folder = Path(folder)
    for f in sorted(p for p in folder.rglob("*") if p.is_file()):
        rel = f.relative_to(folder).as_posix()
        data = f.read_bytes()
        if rel == "Data.lua":
            data = re.sub(rb"(?m)^    built = \d+,$", b"    built = 0,", data)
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


def version_of(now):
    return datetime.datetime.fromtimestamp(now).strftime("%Y.%m.%d")


def build(armory, config, work, recipe_map, iface, template, now=None, fetch_errors=()):
    """Builds staging\\ParsePartout_Armory and its zip. Returns the build's record."""
    now = int(now if now is not None else time.time())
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
        if entry:
            chars[cid] = entry
        if n % 50 == 0:
            say("  %d/%d characters" % (n, len(eligible)))
    portraits.keep_only(with_portrait)

    staging = work / "staging"                # emptied when the build began
    folder = staging / PACK
    (folder / "Portraits" / str(PORTRAIT)).mkdir(parents=True)
    version = version_of(now)
    data = data_lua({i: {"p": c.get("p"), "a": "a" in c} for i, c in chars.items()},
                    now, config["guild_id"])
    (folder / "Data.lua").write_bytes(data.encode("utf-8"))
    for cid, c in chars.items():
        if "a" in c:
            shutil.copyfile(c["a"], folder / "Portraits" / str(PORTRAIT) / ("%d.tga" % cid))
    (folder / (PACK + ".toc")).write_bytes(
        toc_text(template["toc"], iface, version, config.get("curseforge_project")).encode("utf-8"))
    (folder / "README.md").write_bytes(template["readme"])
    zip_path = staging / ("%s-%s.zip" % (PACK, version))
    write_zip(folder, zip_path)
    return {"version": version, "built": now, "guild": config["guild_id"],
            "folder": folder, "zip": zip_path,
            "members": len(roster), "roster_ids": set(roster), "eligible": eligible,
            "excluded": len([i for i in roster if i in excluded]),
            "professions": with_profs, "portraits": with_portrait, "with_data": set(chars),
            "recipes": recipes, "mapped": mapped, "misses": misses,
            "hash": content_hash(folder), "exclusions": excluded}


def read_template(pack_dir=REPO / "Pack"):
    pack_dir = Path(pack_dir)
    return {"toc": (pack_dir / (PACK + ".toc")).read_text(encoding="utf-8"),
            "readme": (pack_dir / "README.md").read_bytes()}


# --------------------------------------------------------------------------- the checks

_LUA_CHECK = r"""
local chunk, err = loadfile(arg[1])
if not chunk then print("ERR it doesn't load: " .. tostring(err)) os.exit(1) end
local env = {}
setfenv(chunk, env)
local ok, err2 = pcall(chunk)
if not ok then print("ERR it fails: " .. tostring(err2)) os.exit(1) end
for k in pairs(env) do
    if k ~= "ParsePartoutArmoryData" then print("ERR it sets the global " .. tostring(k)) os.exit(1) end
end
local d = env.ParsePartoutArmoryData
if type(d) ~= "table" or type(d.chars) ~= "table" then print("ERR no ParsePartoutArmoryData.chars") os.exit(1) end
print("VERSION " .. _VERSION)
print("FORMAT " .. tostring(d.format))
print("BUILT " .. tostring(d.built))
print("GUILD " .. tostring(d.guild))
for id, c in pairs(d.chars) do
    if type(id) ~= "number" or type(c) ~= "table" or (c.a ~= nil and c.a ~= 1) then
        print("ERR a malformed character entry") os.exit(1)
    end
    if c.a == 1 then print("A " .. string.format("%d", id)) end
end
"""


def find_lua():
    for cand in (os.environ.get("PARSEPARTOUT_LUA"), shutil.which("lua5.1"), LUA_WINDOWS,
                 shutil.which("lua")):
        if cand and Path(cand).is_file():
            return cand
    return None


def load_check(zip_path, guild, lua=None):
    """Loads the zip's Data.lua in Lua 5.1: (failures, ids with a = 1, portrait file ids)."""
    lua = lua or find_lua()
    with zipfile.ZipFile(zip_path) as z:
        names = z.namelist()
        data = z.read("%s/Data.lua" % PACK) if "%s/Data.lua" % PACK in names else None
    prefix = "%s/Portraits/%d/" % (PACK, PORTRAIT)
    files = set()
    bad_names = []
    for n in names:
        if n.startswith(prefix):
            m = re.fullmatch(r"([0-9]+)\.tga", n[len(prefix):])
            if m:
                files.add(int(m.group(1)))
            else:
                bad_names.append(n)
    fails = ["the zip holds %s" % n for n in bad_names]
    if not names or any(not n.startswith(PACK + "/") for n in names):
        fails.append("the zip's root isn't %s/" % PACK)
    if data is None:
        return fails + ["the zip has no Data.lua"], set(), files
    if lua is None:
        return fails + ["no Lua 5.1 to load Data.lua (PARSEPARTOUT_LUA)"], set(), files
    with tempfile.TemporaryDirectory() as tmp:
        (Path(tmp) / "Data.lua").write_bytes(data)
        (Path(tmp) / "check.lua").write_text(_LUA_CHECK, encoding="utf-8")
        r = subprocess.run([lua, str(Path(tmp) / "check.lua"), str(Path(tmp) / "Data.lua")],
                           capture_output=True, text=True, timeout=120)
    out = r.stdout.splitlines()
    errs = [l[4:] for l in out if l.startswith("ERR ")]
    if r.returncode or errs:
        return fails + (errs or ["Lua exited %d: %s" % (r.returncode, r.stderr.strip()[:200])]), set(), files
    head = dict(l.split(" ", 1) for l in out if not l.startswith("A "))
    if head.get("VERSION") != "Lua 5.1":
        fails.append("%s is %s, not Lua 5.1" % (lua, head.get("VERSION")))
    if head.get("FORMAT") != str(FORMAT):
        fails.append("its format is %s" % head.get("FORMAT"))
    if not re.fullmatch(r"[0-9]+", head.get("BUILT") or ""):
        fails.append("its built is %s" % head.get("BUILT"))
    if head.get("GUILD") != str(guild):
        fails.append("its guild is %s, not %d" % (head.get("GUILD"), guild))
    return fails, {int(l[2:]) for l in out if l.startswith("A ")}, files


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
    fails, a_ids, files = load_check(b["zip"], b["guild"], lua)
    add("pack loads", not fails, "; ".join(fails) or "Data.lua runs in Lua 5.1")
    if not fails:
        add("portrait files", a_ids == files == b["portraits"],
            "a = 1 on %d, %d files, %d built" % (len(a_ids), len(files), len(b["portraits"])))
    return out


def upload_due(content, last, now):
    """(due, why): the content changed, or the last upload is RENEW_DAYS old."""
    if not last:
        return True, "no published pack yet"
    if content != last.get("hash"):
        return True, "the content changed"
    age = (now - last.get("uploaded", 0)) / 86400
    if age >= RENEW_DAYS:
        return True, "unchanged, but the last upload is %d days old" % age
    return False, "unchanged since the upload %d days ago" % age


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
    say("  %s" % b["folder"])
    for name, state, detail in results:
        say("  %-4s %-15s %s" % (state, name, detail))
    say("  upload %s: %s" % ("due" if due[0] else "not due", due[1]))


def main(argv=None, armory=None):
    p = argparse.ArgumentParser(prog="armory_pack.py", description=__doc__.split("\n\n")[0])
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("build", help="build the pack in the work folder and check it (no upload)")
    args = p.parse_args(argv)
    try:
        clear_staging(WORK)                     # before any input is read
        config = load_config(CONFIG)
        fetch_errors = ()
        if armory is None:
            sys.path.insert(0, str(locate("armory.py", "Tools/Armory/armory.py").parent))
            import armory as fetcher
            armory, fetch_errors = fetcher.Armory(), (fetcher.ArmoryError,)
        WORK.mkdir(parents=True, exist_ok=True)
        last = read_state(WORK).get("published")
        b = build(armory, config, WORK, load_recipe_map(sla_csv(config["skill_line_ability_build"])),
                  interface(), read_template(), fetch_errors=fetch_errors)
    except BuildError as e:
        say("build stopped: %s" % e)
        return 2
    results = checks(b, last)
    report(b, results, upload_due(b["hash"], last, b["built"]))
    return 1 if any(state == "FAIL" for _, state, _ in results) else 0


if __name__ == "__main__":
    sys.exit(main())
