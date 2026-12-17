#!/usr/bin/env python3
"""saltator theme for Telegram Desktop / AyuGram -> ~/.local/state/saltator/saltator.tdesktop-theme

Telegram's own Night theme (telegram/night-base.tdesktop-theme, every key set) recolored onto the
wallpaper's Material You scheme: its blue-gray neutrals map by lightness onto M3 surfaces/text,
its blues onto the primary tones; other hues (green/red/userpic colors) stay. Chat background is
the wallpaper on screen, blurred and darkened.

  telegram.py <matugen.json>     (apps.py passes ~/.local/state/saltator/swiftify-colors.json)
"""
import colorsys
import io
import json
import os
import re
import sys
import zipfile
from pathlib import Path

from PIL import Image, ImageEnhance, ImageFilter

HOME = Path.home()
BASE = HOME / ".config/saltator/telegram/night-base.tdesktop-theme"
OUT = HOME / ".local/state/saltator/saltator.tdesktop-theme"
WALL = HOME / ".local/state/saltator/wall.png"


def rgb(h):
    return [int(h[i:i + 2], 16) for i in (1, 3, 5)]


def hexa(c, alpha=""):
    return "#" + "".join(f"{max(0, min(255, round(x))):02x}" for x in c) + alpha


def lum(c):
    return colorsys.rgb_to_hls(*(x / 255 for x in c))[1]


def ramp(anchors, l):
    """piecewise-linear color for lightness l over [(l, rgb), ...] sorted by l"""
    if l <= anchors[0][0]:
        return anchors[0][1]
    for (l0, c0), (l1, c1) in zip(anchors, anchors[1:]):
        if l <= l1:
            t = (l - l0) / (l1 - l0) if l1 > l0 else 0
            return [a + (b - a) * t for a, b in zip(c0, c1)]
    return anchors[-1][1]


def build(m3):
    c = lambda k: rgb(m3[k])
    # night theme lightness -> M3 role (anchors measured on night: chat bg .07, windowBg .13,
    # over .19, ripple/borders .27, subtext .52, text .96)
    neutral = [
        (0.00, [0, 0, 0]),
        (0.07, c("surface_container_lowest")),
        (0.13, c("surface")),
        (0.17, c("surface_container")),
        (0.21, c("surface_container_high")),
        (0.28, c("surface_container_highest")),
        (0.38, c("outline_variant")),
        (0.52, c("outline")),
        (0.70, c("on_surface_variant")),
        (0.96, c("on_surface")),
        (1.00, [255, 255, 255]),
    ]
    # night blues (out bubble .32, buttons .42, active .54, links .68) -> primary tones
    accent = [
        (0.20, c("on_primary")),
        (0.32, c("primary_container")),
        (0.45, [(a + b) / 2 for a, b in zip(c("primary_container"), c("primary"))]),
        (0.58, c("primary")),
        (0.75, c("primary_fixed")),
        (1.00, [255, 255, 255]),
    ]

    def remap(value):
        base, alpha = value[:7], value[7:]
        col = rgb(base)
        h, l, s = colorsys.rgb_to_hls(*(x / 255 for x in col))
        deg = h * 360
        if col in ([0, 0, 0], [255, 255, 255]) and alpha:
            return value  # plain black/white overlays & shadows
        if s > 0.42 and 185 <= deg <= 230 and 0.15 < l < 0.95:
            return hexa(ramp(accent, l), alpha)
        if s <= 0.42 or (185 <= deg <= 230):
            return hexa(ramp(neutral, l), alpha)
        return value  # greens, reds, userpic / name colors

    src = BASE.read_text()
    out = re.sub(r"^(\w+)(\s*:\s*)(#[0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?)",
                 lambda m: m.group(1) + m.group(2) + remap(m.group(3)), src, flags=re.M)
    # buttons with light accent backgrounds need dark text; give the important ones explicit roles
    fixed = {
        "activeButtonBg": m3["primary"], "activeButtonBgOver": m3["primary_fixed_dim"],
        "activeButtonFg": m3["on_primary"], "activeButtonFgOver": m3["on_primary"],
        "activeButtonSecondaryFg": m3["on_primary"], "activeButtonSecondaryFgOver": m3["on_primary"],
        "dialogsUnreadBg": m3["primary"], "dialogsUnreadFg": m3["on_primary"],
        "dialogsUnreadBgActive": m3["on_primary_container"], "dialogsUnreadFgActive": m3["primary_container"],
        "dialogsBgActive": m3["primary_container"], "dialogsNameFgActive": m3["on_primary_container"],
        "dialogsTextFgActive": m3["on_primary_container"], "dialogsDateFgActive": m3["on_primary_container"],
        "msgOutBg": m3["primary_container"], "msgOutFg": m3["on_primary_container"],
        "msgFileInBg": m3["primary"], "msgFileOutBg": m3["on_primary_container"],
        "historyFileInIconFg": m3["on_primary"], "historyFileOutIconFg": m3["primary_container"],
        "sideBarBadgeBg": m3["primary"], "sideBarBadgeFg": m3["on_primary"],
        "windowBgActive": m3["primary"], "windowFgActive": m3["on_primary"],
        "attentionButtonFg": m3["error"],
        # these follow windowFgActive in the base theme (white there), but sit on dark see-through pills /
        # overlays, not on the primary color: dark on_primary made them unreadable
        "msgServiceFg": m3["on_surface"], "toastFg": m3["on_surface"], "radialFg": m3["on_surface"],
        "historyForwardChooseFg": m3["on_surface"], "youtubePlayIconFg": m3["on_surface"],
        "mediaviewMenuFg": m3["on_surface"], "mediaviewControlFg": m3["on_surface"],
        "historyPeerUserpicFg": "#ffffff", "stickerPanDeleteFg": "#ffffff", "titleButtonCloseFgOver": "#ffffff",
    }
    for k, v in fixed.items():
        if re.search(rf"^{k}\s*:", out, re.M):
            out = re.sub(rf"^({k}\s*:\s*)[^;]+;", lambda m: m.group(1) + v + ";", out, flags=re.M)
        else:
            out += f"\n{k}: {v};"
    return "// saltator (generated by ~/.config/saltator/telegram.py from the wallpaper)\n" + out + "\n"


# "see-through" chat: Telegram can't be transparent, so the chat background is the exact piece of the
# wallpaper behind the chat area (screen px on a 1920x1080 monitor: AyuGram tiled full-size, chat list
# at its usual width). Telegram fits the picture to the area, so with matching aspect it lines up.
# settings.json telegram_glass: false brings back the blurred, darkened wallpaper
GLASS_AREA = (712, 46, 1900, 1033)


def glass_on():
    try:
        return json.loads((HOME / ".config/saltator/settings.json").read_text()).get("telegram_glass", True)
    except (OSError, ValueError):
        return True


def background():
    im = Image.open(WALL).convert("RGB")
    if glass_on():
        # wall.png is drawn scaled to cover each 1920x1080 output
        k = max(im.width / 1920, im.height / 1080)
        ox, oy = (im.width - 1920 * k) / 2, (im.height - 1080 * k) / 2
        x0, y0, x1, y1 = GLASS_AREA
        im = im.crop((round(ox + x0 * k), round(oy + y0 * k), round(ox + x1 * k), round(oy + y1 * k)))
        im = im.resize((x1 - x0, y1 - y0), Image.LANCZOS)
        im = ImageEnhance.Brightness(im).enhance(0.85)   # a touch darker so bubbles stay readable
        buf = io.BytesIO()
        im.save(buf, "JPEG", quality=92)
        return buf.getvalue()
    im.thumbnail((1920, 1920))
    im = im.filter(ImageFilter.GaussianBlur(18))
    im = ImageEnhance.Brightness(im).enhance(0.45)
    buf = io.BytesIO()
    im.save(buf, "JPEG", quality=88)
    return buf.getvalue()


def main():
    data = json.loads(Path(sys.argv[1]).read_text())
    m3 = {k: v["dark"]["color"] if isinstance(v["dark"], dict) else v["dark"] for k, v in data["colors"].items()}
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("colors.tdesktop-theme", build(m3))
        if WALL.exists():
            # glass: "tiled" = drawn 1:1 from the chat area's top-left, so it stays lined up when the
            # sticker panel / a side column narrows the chat (a fitted one gets rescaled and jumps)
            z.writestr("tiled.jpg" if glass_on() else "background.jpg", background())
    write_live(buf.getvalue())
    print(OUT)


def write_live(data):
    """Telegram watches the theme file it was applied from and re-applies it on change, but only that
    file (inode): replacing it with a new one, or truncating it, drops the theme / the watch. so the
    new zip is written over the old one in place, never shorter: a smaller one gets an extra stored
    "pad" entry (Telegram ignores it; a zip comment instead breaks Telegram's zip reader)"""
    old = OUT.stat().st_size if OUT.exists() else 0
    if len(data) < old:
        src = zipfile.ZipFile(io.BytesIO(data))
        pad = old - len(data)
        for _ in range(3):   # entry headers cost a few bytes: settle on the exact size
            out = io.BytesIO()
            with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as w:
                for info in src.infolist():
                    w.writestr(info, src.read(info.filename))
                w.writestr(zipfile.ZipInfo("pad"), b"\0" * max(0, pad), compress_type=zipfile.ZIP_STORED)
            pad -= len(out.getvalue()) - old
            if len(out.getvalue()) == old:
                break
        data = out.getvalue()
    fd = os.open(OUT, os.O_WRONLY | os.O_CREAT, 0o644)
    try:
        view = memoryview(data)
        while view:
            view = view[os.write(fd, view):]
        if os.fstat(fd).st_size > len(data):   # padding couldn't match (tiny gap): trim the tail
            os.ftruncate(fd, len(data))
    finally:
        os.close(fd)


if __name__ == "__main__":
    main()
