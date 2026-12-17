#!/usr/bin/env python3
"""Generate saltator's starter wallpapers (original, grayscale: saltator recolors them two-tone).

  walls.py OUTDIR [WIDTH HEIGHT]
"""
import math
import os
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageOps

W, H = 2560, 1440


def smooth_noise(w, h, cells, seed):
    """smooth hills: a tiny random grid scaled up bicubic, then blurred (no 8-bit staircase)"""
    rnd = random.Random(seed)
    gw, gh = cells, max(2, round(cells * h / w))
    small = Image.new("L", (gw, gh))
    small.putdata([rnd.randint(0, 255) for _ in range(gw * gh)])
    big = small.resize((w // 2, h // 2), Image.BICUBIC).filter(ImageFilter.GaussianBlur(w / 80))
    return ImageOps.autocontrast(big).resize((w, h), Image.BICUBIC)


def vgrad(w, h, top, bottom):
    g = Image.linear_gradient("L").resize((w, h))
    return ImageOps.autocontrast(g).point(lambda v: int(top + (bottom - top) * v / 255))


def grain(img, amount=10):
    n = Image.effect_noise(img.size, 40).point(lambda v: int((v - 128) * amount / 64 + 128))
    return ImageChops.add(img, n, 1, -128)


def contours():
    field = smooth_noise(W, H, 9, 4)
    bands = field.point(lambda v: (v // 16) * 16)
    lines = bands.filter(ImageFilter.FIND_EDGES).point(lambda v: 255 if v > 0 else 0)
    lines = ImageOps.crop(lines, 2).resize((W, H)).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(0.7))
    base = field.point(lambda v: 16 + v // 5)
    return grain(Image.composite(Image.new("L", (W, H), 225), base, lines), 6)


def ridges():
    rnd = random.Random(7)
    img = vgrad(W, H, 235, 120)
    d = ImageDraw.Draw(img)
    layers = 7
    for i in range(layers):
        y0 = H * (0.38 + i * 0.085)
        amp = 140 - i * 12
        ph = [rnd.uniform(0, 6.28) for _ in range(3)]
        pts = [(0, H)]
        for x in range(0, W + 8, 8):
            t = x / W
            y = y0 - amp * (0.55 * math.sin(t * 5.1 + ph[0]) + 0.3 * math.sin(t * 11.3 + ph[1])
                            + 0.15 * math.sin(t * 27.7 + ph[2]))
            pts.append((x, y))
        pts.append((W, H))
        d.polygon(pts, fill=int(200 - i * (190 / layers)))
    d.ellipse((W * 0.66, H * 0.12, W * 0.66 + 260, H * 0.12 + 260), fill=250)
    return grain(img.filter(ImageFilter.GaussianBlur(0.8)), 8)


def halftone():
    img = Image.new("L", (W, H), 20)
    d = ImageDraw.Draw(img)
    step = 26
    cx, cy = W * 0.3, H * 0.65
    for y in range(-step, H + step, step):
        for x in range(-step, W + step, step):
            ox = x + (step / 2 if (y // step) % 2 else 0)
            r = math.hypot(ox - cx, y - cy) / math.hypot(W, H)
            s = max(0.0, 1 - r * 1.6) ** 1.4 * step * 0.62
            if s > 0.8:
                d.ellipse((ox - s, y - s, ox + s, y + s), fill=230)
    return img


def flock():
    rnd = random.Random(3)
    img = vgrad(W, H, 60, 215)
    d = ImageDraw.Draw(img)
    sx, sy, sr = W * 0.5, H * 0.78, 330
    d.ellipse((sx - sr, sy - sr, sx + sr, sy + sr), fill=250)
    for _ in range(46):
        x = rnd.gauss(W * 0.62, W * 0.14)
        y = rnd.gauss(H * 0.34, H * 0.1)
        s = rnd.uniform(9, 26)
        lift = rnd.uniform(0.25, 0.6)
        wing = [(x - s, y - s * lift), (x - s * 0.45, y - s * 0.15), (x, y + s * 0.12),
                (x + s * 0.45, y - s * 0.15), (x + s, y - s * lift)]
        d.line(wing, fill=12, width=max(2, int(s / 6)), joint="curve")
    d.rectangle((0, H * 0.86, W, H), fill=12)
    return grain(img, 9)


def dunes():
    img = Image.new("L", (W, H), 30)
    d = ImageDraw.Draw(img)
    for i in range(160):
        y0 = -60 + i * (H + 120) / 160
        pts = []
        for x in range(0, W + 10, 10):
            t = x / W
            pts.append((x, y0 + 70 * math.sin(t * 3.2 + i * 0.11) + 30 * math.sin(t * 9.1 - i * 0.07)))
        shade = int(60 + 170 * (0.5 + 0.5 * math.sin(i * 0.19)))
        d.line(pts, fill=shade, width=3)
    return grain(img.filter(ImageFilter.GaussianBlur(1.2)), 7)


def orbit():
    img = Image.new("L", (W, H), 14)
    d = ImageDraw.Draw(img)
    cx, cy = W * 0.5, H * 0.5
    for i in range(26):
        r = 90 + i * 34
        d.ellipse((cx - r * 1.7, cy - r, cx + r * 1.7, cy + r), outline=int(40 + i * 7), width=2)
    rnd = random.Random(11)
    for _ in range(420):
        x, y = rnd.uniform(0, W), rnd.uniform(0, H)
        s = rnd.choice((1, 1, 1, 2, 3))
        d.ellipse((x - s, y - s, x + s, y + s), fill=rnd.randint(120, 255))
    d.ellipse((cx - 110, cy - 110, cx + 110, cy + 110), fill=235)
    return grain(img, 6)


STYLES = [("contours", contours), ("ridges", ridges), ("halftone", halftone),
          ("flock", flock), ("dunes", dunes), ("orbit", orbit)]


def main():
    global W, H
    out = sys.argv[1] if len(sys.argv) > 1 else "."
    if len(sys.argv) > 3:
        W, H = int(sys.argv[2]), int(sys.argv[3])
    os.makedirs(out, exist_ok=True)
    for i, (name, fn) in enumerate(STYLES, 1):
        path = os.path.join(out, f"saltator-{i:02d}-{name}.png")
        fn().convert("L").save(path, optimize=True)
        print(path, flush=True)


if __name__ == "__main__":
    main()
