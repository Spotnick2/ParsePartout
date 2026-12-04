"""PartoutProbe's dummy Armory pack (#36, docs/ARMORY.md): a ParsePartout_Armory
folder laid out like the real pack, for the `armurerie` procedure.

Everything in it is invented: character ids from 900001, random recipe spell ids,
and a synthetic test picture (no character's render). It measures two things:
  - the portrait candidates the client may draw (Portraits/), each made from the
    same 84x84 test picture: a gold band on top and a red column on the left show
    a flipped or mirrored image, the checker row shows blur;
  - load on demand with a realistic amount of data (Data.lua: about 400
    characters, as many recipes as the real guild's), timed and weighed in game.

Usage (Pillow needed):
    python Tools/PartoutProbe/dummy_pack.py <out dir>
    pwsh Tools/deploy.ps1 -ProbeOnly -Pack <out dir>/ParsePartout_Armory
Take it out with `pwsh Tools/deploy.ps1 -RemovePack`.
"""
import os
import random
import re
import shutil
import sys
import time

from PIL import Image, ImageDraw, ImageFont

PACK = "ParsePartout_Armory"
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GOLD = (232, 176, 58)
PRIMARIES = [164, 165, 171, 182, 186, 197, 202, 333, 393]   # SkillLine ids
SECONDARIES = [185, 129, 356]
CHARS = 400
FIRST_ID = 900001


def interface():
    with open(os.path.join(REPO, "ParsePartout.toc"), encoding="utf-8") as f:
        m = re.search(r"^## Interface:\s*(\d+)", f.read(), re.M)
    if not m:
        sys.exit("no ## Interface: in ParsePartout.toc")
    return m.group(1)


def picture():
    """The 84x84 test picture, the size of the Armory's avatar."""
    im = Image.new("RGB", (84, 84))
    px = im.load()
    for y in range(84):
        for x in range(84):
            px[x, y] = (40 + y, 60, 140 + y)          # a blue-to-purple gradient
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 83, 9], fill=GOLD)              # the top
    d.rectangle([0, 10, 5, 83], fill=(200, 30, 30))    # the left
    d.ellipse([16, 16, 67, 67], outline=(255, 255, 255), width=2)
    try:
        font = ImageFont.load_default(size=24)
    except TypeError:                                  # an older Pillow: the bitmap font
        font = ImageFont.load_default()
    d.text((42, 42), "PP", fill=(0, 0, 0), font=font, anchor="mm")
    for x in range(8, 84, 2):                          # the checker row: blur shows here
        d.point((x, 76), fill=(255, 255, 255))
        d.point((x + 1, 77), fill=(255, 255, 255))
    return im


def portraits(folder):
    os.makedirs(folder)
    src = picture()
    small = src.resize((64, 64), Image.LANCZOS)
    small.save(os.path.join(folder, "t64.tga"))
    small.save(os.path.join(folder, "t64rle.tga"), compression="tga_rle")
    small.quantize(256).save(os.path.join(folder, "b64.blp"))  # its own base name: the client ignores the extension (run #855)
    padded = Image.new("RGB", (128, 128))
    padded.paste(src, (0, 0))
    padded.save(os.path.join(folder, "t128.tga"))
    src.save(os.path.join(folder, "t84.tga"))
    return {name: os.path.getsize(os.path.join(folder, name)) for name in sorted(os.listdir(folder))}


def data(path):
    rng = random.Random(36)
    out = ["-- PartoutProbe's dummy pack: invented data, the real pack's format (docs/ARMORY.md).",
           "ParsePartoutArmoryData = {",
           "    format = 1,",
           "    built = %d," % int(time.time()),
           "    guild = 0,",
           "    chars = {"]
    recipes = 0
    for i in range(CHARS):
        profs = []
        for skill in rng.sample(PRIMARIES, 2) + rng.sample(SECONDARIES, rng.randint(0, 3)):
            n = rng.randint(10, 80) if skill in PRIMARIES else rng.randint(1, 30)
            spells = sorted(rng.sample(range(1000, 30000), n))
            recipes += n
            top = rng.randint(1, 300)
            profs.append("{ %d, %d, %d, { %s } }" % (skill, top, 300, ", ".join(map(str, spells))))
        out.append("        [%d] = { p = { %s }, a = 1 }," % (FIRST_ID + i, ", ".join(profs)))
    out += ["    },", "}", ""]
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(out))
    return recipes


def main():
    if len(sys.argv) != 2:
        sys.exit("usage: dummy_pack.py <out dir>")
    root = os.path.join(os.path.abspath(sys.argv[1]), PACK)
    if os.path.exists(root):
        shutil.rmtree(root)
    os.makedirs(root)
    with open(os.path.join(root, PACK + ".toc"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join([
            "## Interface: " + interface(),
            "## Title: Parse Partout Armurerie (probe dummy)",
            "## Notes: PartoutProbe's dummy Armory pack (#36): invented data and test portraits. Not for players.",
            "## Author: Spotnick",
            "## Version: probe",
            "## Dependencies: ParsePartout",
            "## LoadOnDemand: 1",
            "",
            "Data.lua",
            ""]))
    recipes = data(os.path.join(root, "Data.lua"))
    sizes = portraits(os.path.join(root, "Portraits"))
    print("%s: %d characters, %d recipes, Data.lua %d KB" % (
        root, CHARS, recipes, os.path.getsize(os.path.join(root, "Data.lua")) // 1024))
    for name, size in sizes.items():
        print("  Portraits/%s  %d bytes" % (name, size))


if __name__ == "__main__":
    main()
