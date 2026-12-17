#!/usr/bin/env python3
"""name wallpapers by their main color: blue-01.jpg, blue-02.png, ... (darkest first within a color)

  wallsort.py plan [dir]     print the plan (old -> new), changes nothing
  wallsort.py apply [dir]    rename; writes an undo map to ~/rice-backups/wallsort-<date>.tsv
  wallsort.py undo <map>     rename back using a map
"""
import colorsys
import datetime as dt
import os
import subprocess
import sys
import tempfile
from collections import Counter
from pathlib import Path

from PIL import Image

EXTS = {".jpg", ".jpeg", ".png", ".webp", ".gif", ".bmp", ".mp4", ".webm", ".mkv"}
VIDEO = {".mp4", ".webm", ".mkv"}
# hue families in degrees (upper bound exclusive), checked in order
HUES = [(15, "red"), (40, "orange"), (66, "yellow"), (160, "green"), (195, "teal"), (255, "blue"),
        (290, "purple"), (345, "pink"), (361, "red")]


def load(path):
    if path.suffix.lower() in VIDEO:
        with tempfile.TemporaryDirectory() as d:
            out = Path(d) / "f.png"
            subprocess.run(["ffmpeg", "-v", "error", "-ss", "1", "-i", str(path), "-frames:v", "1", str(out)],
                           check=True)
            return Image.open(out).convert("RGB")
    im = Image.open(path)
    im.seek(0)
    return im.convert("RGB")


def family(h, s, v):
    # dark slate / desaturated darks read as black, not as a color
    if v < 0.16 or (v < 0.3 and s < 0.25) or (s < 0.15 and v < 0.3):
        return "black"
    if s < 0.15 or (s < 0.22 and v < 0.6):
        return "white" if v > 0.82 else "gray"
    deg = h * 360
    name = next(n for top, n in HUES if deg < top)
    if name == "yellow" and v < 0.55:
        return "green"  # olive
    if name in ("orange", "red") and v < 0.5 and s > 0.3:
        return "brown"
    return name


def main_color(path):
    """(family, lightness): the color family covering most of the image, preferring real colors
    over neutrals unless the picture is mostly black/white/gray"""
    im = load(path)
    im.thumbnail((200, 200))
    q = im.quantize(colors=12, method=Image.Quantize.MEDIANCUT)
    pal = q.getpalette()
    counts = q.getcolors()
    total = sum(c for c, _ in counts)
    fam, light = Counter(), 0.0
    for c, idx in counts:
        r, g, b = (x / 255 for x in pal[idx * 3: idx * 3 + 3])
        h, s, v = colorsys.rgb_to_hsv(r, g, b)
        fam[family(h, s, v)] += c / total
        light += (0.2126 * r + 0.7152 * g + 0.0722 * b) * c / total
    neutral = {"black", "white", "gray"}
    chroma = Counter({k: w for k, w in fam.items() if k not in neutral})
    # a color covering at least ~a sixth of the picture wins over the neutral background
    if chroma and chroma.most_common(1)[0][1] >= 0.15:
        return chroma.most_common(1)[0][0], light
    if chroma and sum(chroma.values()) >= 0.35:
        return chroma.most_common(1)[0][0], light
    return Counter({k: w for k, w in fam.items() if k in neutral}).most_common(1)[0][0], light


def plan(d):
    files = sorted(p for p in d.iterdir() if p.is_file() and p.suffix.lower() in EXTS)
    info = []
    for p in files:
        try:
            info.append((p, *main_color(p)))
        except Exception as e:
            print(f"skip {p.name}: {e}", file=sys.stderr)
    out = []
    for name in sorted({f for _, f, _ in info}):
        group = sorted((x for x in info if x[1] == name), key=lambda x: x[2])
        for i, (p, _, _) in enumerate(group, 1):
            out.append((p.name, f"{name}-{i:02d}{p.suffix.lower().replace('.jpeg', '.jpg')}"))
    return out


def rename(d, pairs):
    pairs = [(a, b) for a, b in pairs if a != b]
    tmp = [(a, f".wallsort-{i}.tmp{Path(a).suffix}", b) for i, (a, b) in enumerate(pairs)]
    for a, t, _ in tmp:
        os.rename(d / a, d / t)
    for _, t, b in tmp:
        assert not (d / b).exists(), b
        os.rename(d / t, d / b)


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd in ("plan", "apply"):
        d = Path(sys.argv[2] if len(sys.argv) > 2 else Path.home() / "Pictures/Wallpapers").expanduser()
        pairs = plan(d)
        if cmd == "plan":
            for a, b in pairs:
                print(f"{a}\t{b}")
        else:
            bk = Path.home() / f"rice-backups/wallsort-{dt.datetime.now():%Y-%m-%d_%H%M%S}.tsv"
            bk.parent.mkdir(exist_ok=True)
            bk.write_text(f"# dir\t{d}\n" + "".join(f"{a}\t{b}\n" for a, b in pairs))
            rename(d, pairs)
            print(f"renamed {sum(a != b for a, b in pairs)} files, undo map: {bk}")
    elif cmd == "undo" and len(sys.argv) > 2:
        lines = Path(sys.argv[2]).read_text().splitlines()
        d = Path(lines[0].split("\t")[1])
        rename(d, [(b, a) for a, b in (l.split("\t") for l in lines[1:] if l)])
        print("restored")
    else:
        print(__doc__)
        sys.exit(1)
