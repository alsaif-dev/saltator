#!/usr/bin/env python3
# achievement icon: bar/trophy-base.png is pixel art whose grey pixels take the theme's colors
# (lightness picks a spot on dark -> accent -> light); colored pixels (the gold star) stay as drawn.
# args: <base.png> <out.png> <dark> <accent> <light>   (hex, # optional). scaled 3x, nearest, stays crisp
import os, sys
from PIL import Image

src, out, *tones = sys.argv[1:6]
def mix(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))

dark, acc, light = [tuple(int(h.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)) for h in tones]
dark = mix(dark, acc, 0.25)  # the outline still shows on a dark card

im = Image.open(src).convert("RGBA")
grey = [p[0] for p in im.get_flattened_data() if p[3] and max(p[:3]) - min(p[:3]) <= 8]
lo, hi = (min(grey), max(grey)) if grey else (0, 255)
px = im.load()
for y in range(im.height):
    for x in range(im.width):
        r, g, b, a = px[x, y]
        if not a or max(r, g, b) - min(r, g, b) > 8:
            continue
        t = (r - lo) / max(1, hi - lo)
        c = mix(dark, acc, t / 0.6) if t < 0.6 else mix(acc, light, (t - 0.6) / 0.4)
        px[x, y] = (*c, a)
os.makedirs(os.path.dirname(out), exist_ok=True)
for f in os.listdir(os.path.dirname(out)):  # earlier toasts' icons
    if f.startswith("trophy") and f.endswith(".png"):
        os.remove(os.path.join(os.path.dirname(out), f))
im.resize((im.width * 3, im.height * 3), Image.NEAREST).save(out + ".tmp.png")
os.replace(out + ".tmp.png", out)
