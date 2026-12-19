#!/usr/bin/env python3
# achievement trophies in the theme's colors: bar/trophy-{bronze,gold,diamond,locked}.png are pixel art whose
# grey pixels take the palette (lightness picks a spot on dark -> accent -> light); the colored star keeps its own
# colors. locked is a silhouette, drawn flat in the dim color. scaled 3x, nearest, so it stays crisp.
# args: <bar dir> <out dir> <outer> <fg> <bright> <dim>   (hex, # optional)
# writes <out dir>/<tier>-<colors>.png: a new palette is a new file name (Qt caches images by path),
# existing files are kept, other palettes' files are removed
import os, sys
from PIL import Image

bar, out, *tones = sys.argv[1:7]
key = "".join(t.lstrip("#").lower() for t in tones)

def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))

def mix(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))

outer, acc, light, dim = map(rgb, tones)
dark = mix(outer, acc, 0.25)  # the outline still shows on a dark card

def grey(p):
    return p[3] and max(p[:3]) - min(p[:3]) <= 8

def tint(src, flat=None):
    im = Image.open(src).convert("RGBA")
    vals = [p[0] for p in im.get_flattened_data() if grey(p)]
    lo, hi = (min(vals), max(vals)) if vals else (0, 255)
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            p = px[x, y]
            if not grey(p):
                continue
            if flat:
                c = flat
            else:
                t = (p[0] - lo) / max(1, hi - lo)
                c = mix(dark, acc, t / 0.6) if t < 0.6 else mix(acc, light, (t - 0.6) / 0.4)
            px[x, y] = (*c, p[3])
    return im.resize((im.width * 3, im.height * 3), Image.NEAREST)

os.makedirs(out, exist_ok=True)
keep = set()
for tier in ("bronze", "gold", "diamond", "locked"):
    name = f"{tier}-{key}.png"
    keep.add(name)
    dest = os.path.join(out, name)
    if os.path.exists(dest):
        continue
    src = os.path.join(bar, f"trophy-{tier}.png")
    if not os.path.exists(src):
        continue
    tint(src, mix(outer, dim, 0.7) if tier == "locked" else None).save(dest + ".tmp.png")
    os.replace(dest + ".tmp.png", dest)
for f in os.listdir(out):
    if f.endswith(".png") and f not in keep:
        os.remove(os.path.join(out, f))
