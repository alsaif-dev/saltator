"""saltator palette generator: wallpaper + hue -> duotone wallpaper and app colors.

Usage: gen.py <wallpaper> <hue> [duotone|original]   (hue: degrees, a preset name, or "auto")
       gen.py --preview <image> <hue> <out.png>
"""
import colorsys
import json
import os
import re
import subprocess
import sys

HOME = os.path.expanduser("~")
SALTATOR = f"{HOME}/.config/saltator"
STATE = f"{HOME}/.local/state/saltator"

DEFAULT_HUE = 258


def light_mode():
    """settings > Wallpaper & colors > Mode: light flips the shell / terminal / apps palette (the wallpaper stays)"""
    try:
        with open(f"{SALTATOR}/settings.json") as f:
            return json.load(f).get("light_mode") is True
    except Exception:
        return False


LIGHT = light_mode()
MODE = "light" if LIGHT else "dark"

# the palettes (the user's swatches, then more in the same shape): dark, gray, six-step ramp
# dark -> light, neutral. chosen with --hue <name>; they set every color. pastel ones first, then muted
PALETTES = {
    "violet": ["#381b66", "#7f768e", "#B9A3DB", "#C1AEDF", "#C7B6E2", "#D7CCEA", "#E3DAF0", "#F7F5FA", "#cdc6d8"],
    "wine":   ["#6a2433", "#937b80", "#DBA3B1", "#E1B1BD", "#E4BBC4", "#EFD7DC", "#F2DDE1", "#FBF7F8", "#d9c8cc"],
    "denim":  ["#253d69", "#7b8393", "#A1B3D9", "#B2C1DF", "#B9C7E2", "#CDD7EA", "#DCE3F0", "#F4F6FA", "#c8ced9"],
    "slate":  ["#151e31", "#646b7a", "#60738B", "#768AA2", "#8A9EB6", "#9AB0C8", "#AEC4DC", "#BBD2EA", "#c4c6cb"],
    "moss":   ["#111f0d", "#61715c", "#68795B", "#707F60", "#788565", "#8F9774", "#9DA17D", "#A1A47F", "#c3c7c2"],
    "sand":   ["#271b10", "#75695f", "#AD9C82", "#B6A58A", "#C8B699", "#D1BEA1", "#D8C5A6", "#EAD6B5", "#c9c6c3"],
    "mint":   ["#225946", "#788c85", "#A3DCC9", "#AFDFCF", "#B7E1D3", "#CCEAE0", "#DBF0E9", "#F5FAF8", "#c8d5d1"],
    "peach":  ["#623318", "#8c7f78", "#DCB8A3", "#DFC0AF", "#E1C6B7", "#EAD7CC", "#F0E3DB", "#FAF7F5", "#d5cdc8"],
    "sky":    ["#1c4e5f", "#78878c", "#A3CEDC", "#AFD3DF", "#B7D7E1", "#CCE3EA", "#DBEBF0", "#F5F9FA", "#c8d2d5"],
    "plum":   ["#592259", "#8c788c", "#DCA3DC", "#DFAFDF", "#E1B7E1", "#EACCEA", "#F0DBF0", "#FAF5FA", "#d5c8d5"],
    "lemon":  ["#5f561c", "#8c8978", "#DCD4A3", "#DFD9AF", "#E1DCB7", "#EAE6CC", "#F0EDDB", "#FAF9F5", "#d5d4c8"],
    "ocean":  ["#0f2b2e", "#637274", "#5A888C", "#67999E", "#79A5A9", "#8CB2B5", "#9FBEC1", "#AEC9CB", "#c1c7c8"],
    "rust":   ["#2f180e", "#746863", "#8F6756", "#A17663", "#AD8676", "#B89789", "#C4A89C", "#CDB6AC", "#c8c3c1"],
    "ash":    ["#1d1e20", "#636874", "#6E7177", "#7D8087", "#8D9096", "#9D9FA4", "#ADAFB3", "#BABCBF", "#c1c3c8"],
    "forest": ["#112c1a", "#637468", "#60856D", "#6E967B", "#80A38C", "#92B09C", "#A3BDAC", "#B2C7B9", "#c1c8c3"],
    "dusk":   ["#16122b", "#656374", "#635C8A", "#71699B", "#837BA7", "#948EB4", "#A5A0C0", "#B4AFCA", "#c2c1c8"],
    "amber":  ["#594522", "#8c8578", "#E0C89F", "#E3CEAB", "#E4D2B4", "#ECE0CA", "#F2E9D9", "#FAF8F5", "#d6d0c7"],
    "coral":  ["#592b22", "#8c7b78", "#DFABA0", "#E1B5AD", "#E3BDB5", "#EBD0CB", "#F1DEDA", "#FAF6F5", "#d6cac7"],
    "teal":   ["#225957", "#788c8b", "#A0DFDD", "#ADE1E0", "#B5E3E2", "#CBEBEA", "#DAF1F0", "#F5FAFA", "#c7d6d5"],
}


def matugen_conf():
    """serpantinum's matugen config when it's installed (same colors as its app theming); matugen's own otherwise"""
    c = f"{HOME}/.local/share/serpantinum/src/assets/matugen/config.toml"
    return ["-c", c] if os.path.exists(c) else []



def run_matugen(what, check=False):
    """matugen's JSON on stdout. matugen 3.x (Fedora 45) has no --source-color-index: it takes the first
    color itself, so retry without it. stdin closed: never wait for an interactive pick"""
    cmd = lambda w: ["matugen", *w, *matugen_conf(), "-m", MODE, "-t", "scheme-tonal-spot", "-j", "hex", "--dry-run"]
    r = subprocess.run(cmd(what), capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if r.returncode and "--source-color-index" in what:
        i = what.index("--source-color-index")
        r = subprocess.run(cmd(what[:i] + what[i + 2:]), capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if check and r.returncode:
        raise subprocess.CalledProcessError(r.returncode, cmd(what), r.stdout, r.stderr)
    return r.stdout


def mcolor(v):
    """one color from matugen JSON: 4.x {"dark": {"color": "#.."}}, 3.x {"dark": "#.."}"""
    d = v[MODE]
    return d["color"] if isinstance(d, dict) else d


def shade(hex_color, k):
    """hex_color with lightness scaled by k (<1 darker)"""
    r, g, b = (int(hex_color[i:i + 2], 16) / 255 for i in (1, 3, 5))
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    r, g, b = colorsys.hls_to_rgb(h, max(0, min(1, l * k)), s)
    return "#{:02x}{:02x}{:02x}".format(round(r * 255), round(g * 255), round(b * 255))


def lum(hex_color):
    return colorsys.rgb_to_hls(*(int(hex_color[i:i + 2], 16) / 255 for i in (1, 3, 5)))[1]


def named_palette(name):
    """saltator palette from one of PALETTES: the dark swatch (darkened) is the background, the ramp the text"""
    dark, gray, *ramp, neutral = PALETTES[name]
    bright = max(ramp[-1], neutral, key=lum)
    # a dark that's still light-ish (wine) gets pushed down more so text stays readable on it
    k = min(1.0, 0.16 / max(lum(dark), 0.01))
    bg = shade(dark, k * 0.75)
    r, g, b = (int(ramp[4][i:i + 2], 16) / 255 for i in (1, 3, 5))
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    if LIGHT:
        # the ramp's lightest steps are the paper, the dark swatch is the ink
        ink = shade(dark, min(1.0, 0.3 / max(lum(dark), 0.01)))
        return {
            "bg": max(ramp[-1], neutral, key=lum), "bg_alt": ramp[-2], "outer": ramp[-3],
            "mid": shade(ramp[1], 0.6), "dim": gray, "fg": ink, "bright": shade(ink, 0.6),
            "w0": shade(dark, k * 1.1), "w1": ramp[2], "w2": bright,
            "_h": round(h * 360), "_s": round(s * 100),
        }
    return {
        "bg": bg,
        "bg_alt": shade(dark, k),
        "outer": shade(dark, k * 0.5),
        "mid": ramp[1],
        "dim": gray,
        "fg": ramp[4],
        "bright": bright,
        "w0": shade(dark, k * 1.1),
        "w1": ramp[2],
        "w2": bright,
        "_h": round(h * 360),
        "_s": round(s * 100),
    }


def hsl(h, s, l):
    r, g, b = colorsys.hls_to_rgb((h % 360) / 360, l / 100, s / 100)
    return "#{:02x}{:02x}{:02x}".format(round(r * 255), round(g * 255), round(b * 255))


def auto_hue(path):
    """Most common reasonably saturated color in the image, else the default."""
    out = subprocess.run(
        ["magick", path + "[0]", "-resize", "120x120", "-colors", "8", "-format", "%c", "histogram:info:-"],
        capture_output=True, text=True, check=True,
    ).stdout
    best = None
    for line in out.splitlines():
        m = re.match(r"\s*(\d+):.*#([0-9A-Fa-f]{6})", line)
        if not m:
            continue
        count, hexc = int(m.group(1)), m.group(2)
        r, g, b = (int(hexc[i:i + 2], 16) / 255 for i in (0, 2, 4))
        h, l, s = colorsys.rgb_to_hls(r, g, b)
        if s < 0.18 or l < 0.08 or l > 0.92:
            continue
        weight = count * s
        if best is None or weight > best[0]:
            best = (weight, round(h * 360))
    return best[1] if best else DEFAULT_HUE


# wallpapers are named by their color (green-02.png): with hue auto that name wins over whatever color
# covers the most pixels (a small green picture on a big navy background is still "green")
NAME_HUES = {"red": 0, "orange": 25, "brown": 28, "yellow": 50, "green": 120, "teal": 178, "blue": 220,
             "purple": 275, "pink": 330}


def name_source(path):
    """(hue, hex) for a color-named wallpaper: the image's own most common color near that hue, else the
    named hue itself. None for black / white / gray / unnamed ones (those keep the image's colors)"""
    m = re.match(r"([a-z]+)-", os.path.basename(path).lower())
    if not m or m.group(1) not in NAME_HUES:
        return None
    want = NAME_HUES[m.group(1)]
    out = subprocess.run(
        ["magick", path + "[0]", "-resize", "160x160", "-colors", "32", "-format", "%c", "histogram:info:-"],
        capture_output=True, text=True,
    ).stdout
    best = None
    for line in out.splitlines():
        mm = re.match(r"\s*(\d+):.*#([0-9A-Fa-f]{6})", line)
        if not mm:
            continue
        r, g, b = (int(mm.group(2)[i:i + 2], 16) / 255 for i in (0, 2, 4))
        h, l, s = colorsys.rgb_to_hls(r, g, b)
        h = h * 360
        dist = min(abs(h - want), 360 - abs(h - want))
        if s < 0.15 or l < 0.1 or l > 0.93 or dist > 35:
            continue
        # closer to the named hue counts more, so "green" doesn't drift to the yellowish light in it
        weight = int(mm.group(1)) * s * (1 - dist / 45)
        if best is None or weight > best[0]:
            # keep its shade, but no further than 15deg from the name and colorful enough to read as it
            d = (h - want + 180) % 360 - 180
            h = round(want + max(-15, min(15, d))) % 360
            best = (weight, h, hsl(h, max(s, 0.4) * 100, min(max(l, 0.3), 0.7) * 100))
    return (best[1], best[2]) if best else (want, hsl(want, 60, 50))


def palette(h):
    if h is None:  # pure gray
        h, sat = 0, 0
    else:
        # purples/blues take saturation well, greens/teals look better muted
        sat = 48 if 215 <= h <= 330 else 30
    if LIGHT:
        return {
            "bg": hsl(h, sat * 0.6, 93), "bg_alt": hsl(h, sat * 0.6, 87), "outer": hsl(h, sat * 0.6, 80),
            "mid": hsl(h, sat * 0.9, 42), "dim": hsl(h, sat * 0.4, 52),
            "fg": hsl(h, sat * 1.2, 30), "bright": hsl(h, sat * 1.2, 16),
            "w0": hsl(h, sat, 22), "w1": hsl(h, sat * 0.85, 55), "w2": hsl(h, sat * 0.35, 94),
            "_h": h, "_s": sat,
        }
    return {
        "bg": hsl(h, sat, 14),
        "bg_alt": hsl(h, sat, 20),
        "outer": hsl(h, sat, 9),
        "mid": hsl(h, sat * 0.8, 48),
        "dim": hsl(h, sat * 0.5, 40),
        "fg": hsl(h, sat * 0.6, 84),
        "bright": hsl(h, sat * 0.4, 94),
        # duotone wallpaper ramp: dark -> mid -> almost white
        "w0": hsl(h, sat, 22),
        "w1": hsl(h, sat * 0.85, 55),
        "w2": hsl(h, sat * 0.35, 94),
        "_h": h,
        "_s": sat,
    }


def ansi(p):
    if "_ansi" in p:
        return p["_ansi"]
    h, s = p["_h"], p["_s"]
    # muted hue-shifted accents so syntax stays readable without breaking the duotone look
    acc = lambda dh, l=72: hsl(h + dh, max(s * 0.4, 12) if s else 0, l)
    if LIGHT:
        # dark accents on the light background; black / white swap ends
        return [
            p["bright"], acc(-60, 38), acc(100, 32), acc(60, 34), acc(-20, 38), acc(30, 38), acc(150, 32), p["dim"],
            p["mid"], acc(-60, 30), acc(100, 26), acc(60, 28), acc(-20, 30), acc(30, 30), acc(150, 26), p["bg_alt"],
        ]
    return [
        p["bg_alt"], acc(-60), acc(100), acc(60), acc(-20), acc(30), acc(150), p["fg"],
        p["dim"], acc(-60, 80), acc(100, 80), acc(60, 80), acc(-20, 80), acc(30, 80), acc(150, 80), p["bright"],
    ]


def matugen_palette(path, source=None):
    """Material You palette straight from the image (same scheme as the matugen app theming), or from
    one source color when given"""
    what = ["color", "hex", source] if source else ["image", path, "--source-color-index", "0"]
    out = run_matugen(what, check=True)
    c = {k: mcolor(v) for k, v in json.loads(out[out.index("{"):])["colors"].items()}
    r, g, b = (int(c["primary"][i:i + 2], 16) / 255 for i in (1, 3, 5))
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    if LIGHT:
        return {
            "bg": c["surface"], "bg_alt": c["surface_container_high"], "outer": c["surface_dim"],
            "mid": c["secondary"], "dim": c["outline"], "fg": c["primary"], "bright": c["on_primary_container"],
            "text": c["on_surface"],
            "_h": round(h * 360), "_s": round(s * 100),
            "_ansi": [
                c["on_surface"], c["error"], c["tertiary"], c["secondary"],
                c["primary"], c["on_tertiary_container"], c["on_secondary_container"], c["outline"],
                c["on_surface_variant"], c["on_error_container"], c["on_tertiary_container"], c["on_secondary_container"],
                c["on_primary_container"], c["tertiary"], c["secondary"], c["surface_container_highest"],
            ],
        }
    return {
        "bg": c["surface"],
        "bg_alt": c["surface_container_high"],
        "outer": c["surface_container_lowest"],
        "mid": c["secondary"],
        "dim": c["outline"],
        "fg": c["primary"],
        "bright": c["primary_fixed"],
        "text": c["on_surface"],   # terminal body text: neutral, the accents carry the color
        "_h": round(h * 360),
        "_s": round(s * 100),
        "_ansi": [
            c["surface_container_highest"], c["error"], c["tertiary"], c["secondary"],
            c["primary"], c["tertiary_fixed_dim"], c["secondary_fixed_dim"], c["on_surface_variant"],
            c["outline"], c["on_error_container"], c["tertiary_fixed"], c["secondary_fixed"],
            c["primary_fixed"], c["tertiary_fixed"], c["secondary_fixed"], c["on_surface"],
        ],
    }


def write(path, text):
    # app themes (~/.config/<app>/...) only for apps that are set up: no stray kitty/hypr/cava dirs
    rel = os.path.relpath(path, f"{HOME}/.config").split(os.sep)
    if rel[0] not in ("..", "saltator") and not os.path.isdir(f"{HOME}/.config/{rel[0]}"):
        return
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        f.write(text)
    os.replace(tmp, path)


def duotone(src, p, out, size):
    """recolor, not a gradient map: every pixel keeps its lightness, its hue becomes the palette's and its
    saturation is halved (+ a light tint in the midtones, capped near the palette's own). whites and blacks
    stay white and black, only the colored parts change."""
    h = p["_h"] % 360 / 360
    cap = max(p["_s"] / 100 * 1.3, 0.22) if p["_s"] else 0
    subprocess.run([
        "magick", src + "[0]", "-resize", size + "^", "-gravity", "center", "-extent", size,
        # flatten transparency first: an alpha channel makes -separate emit a 4th plane and shifts every index below
        "-background", "black", "-alpha", "remove", "-alpha", "off",
        # channel math, not -fx (6x faster): H S L planes, S = min(S*0.5 + tint, cap), H = palette
        "-colorspace", "HSL", "-separate",
        # [0]=H [1]=S [2]=L ; tint = 0.15*(1-|2L-1|)
        "(", "-clone", "2", "-evaluate", "multiply", "2", "-evaluate", "subtract", "100%", "-evaluate", "abs", "0",
        "-negate", "-evaluate", "multiply", "0.15", ")",
        "(", "-clone", "1", "-evaluate", "multiply", "0.5", "-clone", "3", "-compose", "plus", "-composite",
        "-evaluate", "min", f"{cap * 100}%", ")",
        "(", "-clone", "0", "-evaluate", "set", f"{h * 100}%", ")",
        "-delete", "0,1,3", "-swap", "0,2",  # L S H -> H S L
        "-combine", "-set", "colorspace", "HSL", "-colorspace", "sRGB",
        "-define", "png:compression-level=1", out,
    ], check=True)


def wall_palette(p):
    """what the duotone picture is tinted with: a chosen preset / hue tints with itself (_tint); matugen palettes
    are vivid (their saturation would oversaturate the picture), so auto tints with saltator's ramp at their hue"""
    if "_tint" in p:
        return p["_tint"]
    return palette(p["_h"]) if "_ansi" in p else p


def picked(src, hue_arg):
    """shell palette for a preset (violet, wine...) or a hue: the picture is tinted with the preset / hue itself,
    the shell gets matugen's Material colors from that color, the same kind auto gives. gray stays gray.
    returns (palette, matugen source color)"""
    if hue_arg in PALETTES:
        tint = named_palette(hue_arg)
        source = PALETTES[hue_arg][2]    # the ramp's most colorful step: the preset's hue, clearly
        r, g, b = (int(source[i:i + 2], 16) / 255 for i in (1, 3, 5))
        if colorsys.rgb_to_hls(r, g, b)[2] < 0.12:
            return tint, ""              # a gray preset (ash): matugen would make it blue
    else:
        hue = resolve_hue(src, hue_arg)
        tint = palette(hue)
        if hue is None:
            return tint, ""
        source = hsl(hue, 60, 55)
    p = matugen_palette(src, source)
    p["_tint"] = tint
    return p, source


def resolve_hue(path, hue_arg):
    if hue_arg == "auto":
        named = name_source(path)
        return named[0] if named else auto_hue(path)
    try:
        return int(hue_arg)
    except ValueError:   # an old preset name (lavender, teal ... were removed): colors from the image
        return resolve_hue(path, "auto")


def terminal_theme(p, a):
    """fish and starship, only when the installer set them up (saltator.fish / the palette markers)"""
    h = lambda c: c.lstrip("#")
    text, alert = p.get("text", p["fg"]), a[1]
    if os.path.exists(f"{HOME}/.config/fish/conf.d/saltator.fish"):
        sel = p.get("bg_alt", p["bg"])
        write(f"{HOME}/.config/fish/conf.d/saltator-colors.fish", "\n".join([
            "# generated by saltator — do not edit (new shells pick it up)",
            f"set -g fish_color_normal {h(text)}",
            f"set -g fish_color_command {h(p['fg'])}",
            f"set -g fish_color_keyword {h(p['bright'])}",
            f"set -g fish_color_quote {h(p['bright'])}",
            f"set -g fish_color_redirection {h(p['bright'])}",
            f"set -g fish_color_end {h(p['dim'])}",
            f"set -g fish_color_error {h(alert)}",
            f"set -g fish_color_param {h(text)}",
            f"set -g fish_color_option {h(text)}",
            f"set -g fish_color_comment {h(p['dim'])} --italics",
            f"set -g fish_color_operator {h(p['bright'])}",
            f"set -g fish_color_escape {h(p['bright'])}",
            f"set -g fish_color_autosuggestion {h(p['dim'])}",
            "set -g fish_color_valid_path --underline",
            f"set -g fish_color_selection --background={h(sel)}",
            f"set -g fish_color_search_match --background={h(sel)}",
            f"set -g fish_color_cancel {h(p['dim'])}",
            f"set -g fish_pager_color_prefix {h(p['fg'])} --bold",
            f"set -g fish_pager_color_completion {h(text)}",
            f"set -g fish_pager_color_description {h(p['dim'])}",
            f"set -g fish_pager_color_progress {h(p['dim'])}",
            f"set -g fish_pager_color_selected_background --background={h(sel)}",
        ]) + "\n")
    star = f"{HOME}/.config/starship.toml"
    try:
        cur = open(star).read()
    except OSError:
        return
    block = "\n".join(["# >>> saltator palette >>>", "[palettes.saltator]",
                       f'fg = "{p["fg"]}"', f'bright = "{p["bright"]}"', f'dim = "{p["dim"]}"',
                       f'text = "{text}"', f'alert = "{alert}"', "# <<< saltator palette <<<"])
    new = re.sub(r"# >>> saltator palette >>>.*?# <<< saltator palette <<<", lambda m: block, cur, flags=re.S)
    if new != cur:   # not write(): starship.toml sits right in ~/.config, not in an app folder
        with open(star + ".tmp", "w") as f:
            f.write(new)
        os.replace(star + ".tmp", star)


# the saltator logo (repo docs/logo.png), pixel for pixel; drawn with half blocks, two pixels a cell
LOGO_PAL = {'a': '000000', 'b': '031722', 'c': '212121', 'd': 'd74e3f', 'e': 'f88500', 'f': 'fdf8f7'}
LOGO = [
    ".....aaaaaaaa......",
    "...aaaaccccbaaa....",
    ".aadddaacccbbbaa...",
    "addddddaccaabbbaa..",
    "aaaadddaacaaebbbaa.",
    ".addddddaccebbbbba.",
    "..aaaaaafccccccbba.",
    "....aafffccccccbba.",
    ".....afffccccccbba.",
    ".....afccccccbbbba.",
    "...aaafbbbbbbbbbba.",
    "..aabbbbbbbbbbbbba.",
    "..abbabbbbbfffbbbaa",
    "..abbaffffffffabbba",
    "..abbaffffffffabbba",
    "..acbaffffffffaccba",
    "..accaffffffffaacca",
    "..accabffffffbbacca",
    "..acaabbbbbbbbbacca",
    "..acabbbbbbbbbbaaca",
    "..acaffbbbbbbbffaca",
    "..acafffffffffffaca",
    "..aaafffffffffffaaa",
    "..aaffffffffaaaffaa",
    "...afffaaaffa.affaa",
    "...aaafa.affa.affa.",
    ".....afa.affa.aaaa.",
    ".....aaa.affa......",
    ".........aaaa......",
    "...................",
]


def logo_ansi(p):
    """the logo as true-color half blocks. Its black goes a dark theme tone: a terminal background is close
    to black (and foot with alpha draws 0,0,0 as the background), so black lines would vanish"""
    def rgb(h):
        h = h.lstrip("#")
        return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
    dark = tuple(round(a + (b - a) * 0.4) for a, b in zip(rgb(p["bg"]), rgb(p["dim"])))
    col = {k: dark if v == "000000" else rgb(v) for k, v in LOGO_PAL.items()}
    fg = lambda c: "\033[38;2;%d;%d;%dm" % c
    bg = lambda c: "\033[48;2;%d;%d;%dm" % c
    lines = []
    for y in range(0, len(LOGO), 2):
        line = ""
        for t, b in zip(LOGO[y], LOGO[y + 1]):
            ct, cb = col.get(t), col.get(b)
            if ct is None and cb is None:
                line += " "
            elif cb is None:
                line += fg(ct) + "\u2580\033[0m"
            elif ct is None:
                line += fg(cb) + "\u2584\033[0m"
            elif ct == cb:
                line += fg(ct) + "\u2588\033[0m"
            else:
                line += fg(ct) + bg(cb) + "\u2580\033[0m"
        lines.append(line)
    return "\n".join(lines) + "\n"


def fastfetch_theme(p):
    """~/.config/fastfetch/saltator.jsonc (the installer points config.jsonc at it)"""
    text = p.get("text", p["fg"])
    key = lambda k, t, **kw: {"type": t, "key": k, "keyColor": p["fg"], **kw}
    conf = {
        "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/master/doc/json_schema.json",
        # the saltator bird (saltator-logo.txt, written below): raw ANSI, so fastfetch needs its size
        "logo": {
            "type": "file-raw",
            "source": f"{HOME}/.config/fastfetch/saltator-logo.txt",
            "width": len(LOGO[0]),
            "height": len(LOGO) // 2,
            "padding": {"top": 1, "left": 2, "right": 4},
        },
        "display": {
            "separator": "  ",
            "key": {"width": 8},
            "color": {"keys": p["fg"], "separator": p["dim"], "output": text, "title": p["bright"]},
            # meters like the bar's: solid cells in the theme color on dim ones, no brackets
            "bar": {"char": {"elapsed": "\u25a0", "total": "\u25a0"}, "border": {"left": "", "right": ""},
                    "color": {"elapsed": p["fg"], "total": p["bg_alt"]}, "width": 12},
            "percent": {"type": 2, "color": {"green": p["fg"], "yellow": p["fg"], "red": p["bright"]}},
        },
        "modules": [
            {"type": "title", "format": "{user-name}", "color": {"user": p["bright"]}},
            {"type": "custom", "format": "\u2500" * 26, "outputColor": p["dim"]},
            key("OS", "os", format="{name}"),
            key("KERNEL", "kernel", format="{release}"),
            key("UP", "uptime"),
            key("PKGS", "packages", format="{all}"),
            key("WM", "wm", format="{pretty-name}"),
            key("TERM", "terminal", format="{pretty-name}"),
            key("SHELL", "shell", format="{pretty-name}"),
            key("CPU", "cpu", format="{name}"),
            key("GPU", "gpu", format="{name}"),
            key("RAM", "memory", format="{percentage-bar} {used} / {total}"),
            key("DSK", "disk", folders="/", format="{size-percentage-bar} {size-used} / {size-total}"),
            "break",
            {"type": "colors", "symbol": "block", "paddingLeft": 0},
        ],
    }
    write(f"{HOME}/.config/fastfetch/saltator-logo.txt", logo_ansi(p))
    write(f"{HOME}/.config/fastfetch/saltator.jsonc",
          "// generated by saltator — do not edit (`saltator theme` rewrites it)\n" + json.dumps(conf, indent=2, ensure_ascii=False) + "\n")


# Catppuccin Frappé cursors (github.com/catppuccin/cursors, installed by the installer's cursor option):
# each theme change picks the one nearest the palette's main color
FRAPPE = {
    "rosewater": "#f2d5cf", "flamingo": "#eebebe", "pink": "#f4b8e4", "mauve": "#ca9ee6",
    "red": "#e78284", "maroon": "#ea999c", "peach": "#ef9f76", "yellow": "#e5c890",
    "green": "#a6d189", "teal": "#81c8be", "sky": "#99d1db", "sapphire": "#85c1dc",
    "blue": "#8caaee", "lavender": "#babbf1", "light": "#eff1f5", "dark": "#303446",
}
CURSOR_DIRS = (f"{HOME}/.local/share/icons", f"{HOME}/.icons", "/usr/share/icons")
CURSOR_DEFAULT = f"{HOME}/.icons/default/index.theme"


def oklab(hex_color):
    def lin(c):
        c /= 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (lin(int(hex_color[i:i + 2], 16)) for i in (1, 3, 5))
    l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3)
    m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3)
    s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3)
    return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


def cursor_theme(p):
    """point the "default" cursor (~/.icons/default, what XCURSOR_THEME=default reads) at the nearest Frappé
    color. Only once the installer set it up: a cursor someone picked themselves is left alone."""
    try:
        cur = open(CURSOR_DEFAULT).read()
    except OSError:
        return
    if not re.search(r"^Inherits=catppuccin-frappe-\w+-cursors\s*$", cur, re.M):
        return
    have = {n for d in CURSOR_DIRS if os.path.isdir(d) for n in os.listdir(d)}
    colors = [k for k in FRAPPE if f"catppuccin-frappe-{k}-cursors" in have]
    if not colors:
        return
    def key(c):   # lightness weighs less: the hue decides (matugen colors are pastel)
        l, a, b = oklab(c)
        return (l * 0.4, a, b)
    t = key(p["fg"])
    theme = f"catppuccin-frappe-{min(colors, key=lambda k: sum((x - y) ** 2 for x, y in zip(t, key(FRAPPE[k]))))}-cursors"
    new = re.sub(r"^Inherits=.*$", f"Inherits={theme}", cur, flags=re.M)
    if new == cur:
        return
    with open(CURSOR_DEFAULT, "w") as f:
        f.write(new)
    quiet = dict(stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    # GTK apps take the name live; the compositors re-read their config / take a command
    try:
        subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "cursor-theme", theme], **quiet)
    except FileNotFoundError:
        pass
    for gtk in ("gtk-3.0", "gtk-4.0"):
        ini = f"{HOME}/.config/{gtk}/settings.ini"
        if os.path.isfile(ini):
            text = open(ini).read()
            t2 = re.sub(r"^gtk-cursor-theme-name=.*$", f"gtk-cursor-theme-name={theme}", text, flags=re.M)
            if t2 != text:
                write(ini, t2)
    # Umbriel live-reloads config.toml: only `theme` inside [input.cursor]. config.saltator.toml too,
    # `saltator on` copies it over config.toml
    for name in ("config.toml", "config.saltator.toml"):
        path = f"{HOME}/.config/umbriel/{name}"
        if os.path.isfile(path):
            text = open(path).read()
            t2 = re.sub(r'(^\[input\.cursor\][^\[]*?^theme\s*=\s*)"[^"]*"', rf'\g<1>"{theme}"', text, flags=re.M | re.S)
            if t2 != text:
                write(path, t2)
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        try:
            subprocess.run(["hyprctl", "setcursor", theme, os.environ.get("XCURSOR_SIZE", "24")], **quiet)
        except FileNotFoundError:
            pass
    elif os.environ.get("SWAYSOCK"):
        try:
            subprocess.run(["swaymsg", "seat", "*", "xcursor_theme", theme, os.environ.get("XCURSOR_SIZE", "24")], **quiet)
        except FileNotFoundError:
            pass


def main():
    if sys.argv[1] == "--preview":  # gen.py --preview <image> <hue> <out.png> [style]: picker preview only
        # prints {"r": [4 colors], "auto": [4 colors]}: the palette this choice gives and the one "auto" would,
        # for the picker's color strip / auto chip
        src, hue_arg, out = sys.argv[2:5]
        original = len(sys.argv) > 5 and sys.argv[5] == "original"

        def auto():
            # both styles: the image's own colors (the name color, else matugen's pick), like a real apply
            named = name_source(src)
            return matugen_palette(src, named[1] if named else None)
        a = auto()
        p = a if hue_arg == "auto" else picked(src, hue_arg)[0]
        if original:
            subprocess.run(["magick", src + "[0]", "-resize", "960x540^", "-gravity", "center", "-extent", "960x540", out], check=True)
        else:
            duotone(src, wall_palette(p), out, "960x540")
        ramp = lambda q: [q["bg_alt"], q["mid"], q["fg"], q["bright"]]
        print(json.dumps({"r": ramp(p), "auto": ramp(a)}))
        return
    wall, hue_arg = sys.argv[1], sys.argv[2]
    style = sys.argv[3] if len(sys.argv) > 3 else "duotone"
    # source color for every matugen run of this theme (saltator matugen, apps.py); empty = from the image
    source = ""
    if hue_arg == "auto":
        # no hue forced: the image's real colors (the named one, if it has a name), for both styles, so
        # switching duotone / original never changes the shell; duotone tints the picture to that hue
        named = name_source(wall)
        source = named[1] if named else ""
        p = matugen_palette(wall, source or None)
        how = f"name color {source}" if source else "matugen"
        write(f"{STATE}/hue.resolved", f"auto -> wallpaper colors ({how}, primary {p['fg']})\n")
    else:
        # a preset or a hue: it tints the picture, the shell + apps get Material colors from it
        p, source = picked(wall, hue_arg)
        write(f"{STATE}/hue.resolved", f"{hue_arg} -> " + (f"source {source}, primary {p['fg']}" if source else "gray") + "\n")
    write(f"{STATE}/source.color", source)

    if style == "original":
        subprocess.run(["magick", wall + "[0]", "-resize", "1920x1080^", "-gravity", "center",
                        "-extent", "1920x1080", f"{STATE}/wall.png"], check=True)
    else:
        duotone(wall, wall_palette(p), f"{STATE}/wall.png", "1920x1080")

    colors = {k: v for k, v in p.items() if not k.startswith("_")}
    write(f"{SALTATOR}/colors.json", json.dumps(colors, indent=2) + "\n")

    a = ansi(p)
    write(f"{HOME}/.config/kitty/saltator.conf", "\n".join([
        "# generated by saltator — do not edit",
        "font_family CozetteVector",
        "font_size 9.75",   # 13px = cozette's native size (19.5 = 2x)
        "background_opacity 1.0",
        "cursor_shape block",
        "cursor_trail 0",
        "window_padding_width 10",
        f"background {p['bg']}",
        f"foreground {p.get('text', p['fg'])}",
        f"cursor {p['fg']}",
        f"cursor_text_color {p['bg']}",
        f"selection_background {p['fg']}",
        f"selection_foreground {p['bg']}",
        f"url_color {p['bright']}",
        *[f"color{i} {c}" for i, c in enumerate(a)],
    ]) + "\n")

    # foot reads this at the end of foot.ini; only new windows pick it up (foot has no config reload)
    h = lambda c: c.lstrip("#")
    write(f"{HOME}/.config/foot/saltator.ini", "\n".join([
        "# generated by saltator — do not edit",
        "[main]",
        "font=CozetteVector:size=13",
        "pad=10x10",
        "[cursor]",
        "style=block",
        "[colors-dark]",
        "alpha=1.0",
        f"background={h(p['bg'])}",
        f"foreground={h(p.get('text', p['fg']))}",
        f"cursor={h(p['bg'])} {h(p['fg'])}",
        f"selection-foreground={h(p['bg'])}",
        f"selection-background={h(p['fg'])}",
        f"urls={h(p['bright'])}",
        *[f"regular{i}={h(c)}" for i, c in enumerate(a[:8])],
        *[f"bright{i}={h(c)}" for i, c in enumerate(a[8:])],
    ]) + "\n")

    fastfetch_theme(p)
    terminal_theme(p, a)
    cursor_theme(p)

    # spotify-player reads theme.toml at startup
    names = ["black", "red", "green", "yellow", "blue", "magenta", "cyan", "white"]
    write(f"{HOME}/.config/spotify-player/theme.toml", "\n".join([
        "# generated by saltator — do not edit",
        "[[themes]]",
        'name = "saltator"',
        "[themes.palette]",
        f'background = "{p["bg"]}"',
        f'foreground = "{p.get("text", p["fg"])}"',
        *[f'{n} = "{c}"' for n, c in zip(names, a[:8])],
        *[f'bright_{n} = "{c}"' for n, c in zip(names, a[8:])],
        "[themes.component_style]",
        'block_title = { fg = "White", modifiers = ["Bold"] }',
        'border = { fg = "BrightBlack" }',
        'playback_track = { fg = "BrightWhite", modifiers = ["Bold"] }',
        'playback_artists = { fg = "White" }',
        'playback_album = { fg = "BrightBlack" }',
        'playback_metadata = { fg = "BrightBlack" }',
        'playback_progress_bar = { fg = "White", bg = "Black" }',
        'current_playing = { fg = "BrightWhite", modifiers = ["Bold"] }',
        f'selection = {{ fg = "{p["bg"]}", bg = "{a[7]}", modifiers = ["Bold"] }}',
        'like = { fg = "BrightWhite" }',
        'page_desc = { fg = "BrightBlack" }',
        'table_header = { fg = "White", modifiers = ["Bold", "Underlined"] }',
    ]) + "\n")

    write(f"{HOME}/.config/umbriel/saltator-colors.toml", f"""# generated by saltator — do not edit
[colors]
background = "{p['bg']}FF"
text_primary = "{p['fg']}FF"
text_muted = "{p['mid']}FF"
accent_primary = "{p['bright']}FF"
accent_secondary = "{p['fg']}FF"
backdrop = "{p['outer']}FF"
insert_hint = "{p['fg']}55"

[colors.border]
focused = "{p['fg']}FF"
unfocused = "{p['mid']}FF"
outer = "{p['outer']}FF"

[colors.overview]
background_tint = "{p['outer']}60"
badge = "{p['fg']}FF"
""")

    # Hyprland (Lua config): borders + outer ring; reload it live when it's running
    hx = lambda k: "rgb(" + p[k].lstrip("#") + ")"
    write(f"{HOME}/.config/hypr/config/saltator-colors.lua", f"""-- generated by saltator (gen.py) — do not edit
saltator_colors = {{
  bg = "{hx('bg')}", outer = "{hx('outer')}", mid = "{hx('mid')}",
  dim = "{hx('dim')}", fg = "{hx('fg')}", bright = "{hx('bright')}",
}}
""")
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        subprocess.run(["hyprctl", "reload"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    # niri: border colors (niri reloads its config, includes too, on its own)
    write(f"{HOME}/.config/niri/saltator-colors.kdl", f"""// generated by saltator (gen.py) — do not edit
layout {{
    border {{
        active-color "{p['fg']}"
        inactive-color "{p['mid']}"
        urgent-color "{p['bright']}"
    }}
    background-color "{p['outer']}"
}}
overview {{
    backdrop-color "{p['outer']}"
}}
""")

    # sway: client colors (border, background, text, indicator, child border)
    write(f"{HOME}/.config/sway/saltator-colors", f"""# generated by saltator (gen.py) — do not edit
client.focused          {p['fg']} {p['fg']} {p['bg']} {p['bright']} {p['fg']}
client.focused_inactive {p['mid']} {p['mid']} {p['fg']} {p['mid']} {p['mid']}
client.unfocused        {p['mid']} {p['bg']} {p['dim']} {p['mid']} {p['mid']}
client.urgent           {p['bright']} {p['bright']} {p['bg']} {p['bright']} {p['bright']}
client.background       {p['outer']}
""")
    if os.environ.get("SWAYSOCK"):
        subprocess.run(["swaymsg", "reload"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    # cava: themes usable from any cava config (theme = 'saltator' / 'saltator-blocks') + the two saltator configs
    write(f"{HOME}/.config/cava/themes/saltator", f"""; generated by saltator — solid light bars
[color]
background = 'default'
foreground = '{p['fg']}'
gradient = 0
horizontal_gradient = 0
""")
    h, sat = p["_h"], p["_s"]
    shades = [hsl(h, sat * 0.5, l) for l in (52, 58, 64, 70, 76, 82, 88)]
    write(f"{HOME}/.config/cava/themes/saltator-blocks", "; generated by saltator — one shade per bar, dark to light\n[color]\n"
          "background = 'default'\ngradient = 0\nhorizontal_gradient = 1\n"
          + "".join(f"horizontal_gradient_color_{i + 1} = '{c}'\n" for i, c in enumerate(shades)))

    # saltator-bands: vertical gradient like the desktop cava card — fg at the bottom fading to white at the top
    def to_white(c, t):
        rgb = [int(c.lstrip('#')[i:i + 2], 16) for i in (0, 2, 4)]
        return '#' + ''.join(f"{round(v + (255 - v) * t):02x}" for v in rgb)
    bands = [to_white(p['fg'], i / 7) for i in range(8)]
    write(f"{HOME}/.config/cava/themes/saltator-bands", "; generated by saltator — vertical bands, fg bottom -> white top\n[color]\n"
          "background = 'default'\nhorizontal_gradient = 0\ngradient = 1\ngradient_count = 8\n"
          + "".join(f"gradient_color_{i + 1} = '{c}'\n" for i, c in enumerate(bands)))

    cava_common = """
[input]
method = pipewire
source = auto

[output]
method = noncurses
channels = mono
mono_option = average
"""
    write(f"{SALTATOR}/cava.conf", f"""; generated by saltator — tall spiky bars, no gaps
[general]
framerate = 60
bars = 0
bar_width = 3
bar_spacing = 0
autosens = 1
{cava_common}
[color]
theme = 'saltator'

[smoothing]
monstercat = 0
noise_reduction = 70
""")
    write(f"{SALTATOR}/cava-blocks.conf", f"""; generated by saltator — 7 fat shaded blocks
[general]
framerate = 60
bars = 7
bar_spacing = 0
autosens = 1
{cava_common}
[color]
theme = 'saltator-blocks'

[smoothing]
monstercat = 1
noise_reduction = 85
""")

    write(f"{SALTATOR}/cava-bands.conf", f"""; generated by saltator — chunky gapless bars with vertical color bands (desktop card look)
[general]
framerate = 60
bars = 0
bar_width = 2
bar_spacing = 0
autosens = 1
{cava_common}
[color]
theme = 'saltator-bands'

[smoothing]
monstercat = 1
noise_reduction = 77
""")

    write(f"{SALTATOR}/rofi.rasi", f"""/* generated by saltator — do not edit */
* {{
    font: "CozetteVector 13px";
    bg: {p['bg']}; fg: {p['fg']}; mid: {p['dim']}; outer: {p['outer']};
    background-color: transparent;
    text-color: @fg;
}}
window {{
    width: 560px;
    background-color: @bg;
    border: 2px;
    border-color: @fg;
    border-radius: 0;
    padding: 4px;
}}
mainbox {{ padding: 10px; spacing: 8px; }}
inputbar {{ children: [prompt, entry]; spacing: 10px; }}
prompt {{ text-color: @mid; }}
entry {{ placeholder: ""; }}
listview {{ lines: 10; scrollbar: false; }}
element {{ padding: 2px 6px; }}
element selected {{ background-color: @fg; text-color: @bg; }}
element-text {{ text-color: inherit; }}
element-icon {{ size: 0; }}
""")



if __name__ == "__main__":
    main()
