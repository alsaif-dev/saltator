#!/usr/bin/env python3
# two-tone palette icons for the bar (bar/TintIcon.qml). the bar renders in software
# (QT_QUICK_BACKEND=software) where MultiEffect colorization doesn't run, so icons are recolored here once:
# each pixel's lightness picks a color between the dark and light tone, the icon keeps its own transparency.
# args: triples  <spec> <dark>-<light> <out>  (hex without #); spec is a file path or an icon name ("name?path=dir")
import configparser, os, subprocess, sys
from urllib.parse import parse_qs

HOME = os.path.expanduser("~")

BASES = [f"{HOME}/.local/share/icons", f"{HOME}/.icons"] + [
    os.path.join(d, "icons") for d in os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":") if d]

def themes():
    # qt6ct theme (what the bar uses), then the gtk one, each followed by what it inherits, hicolor last
    picked = []
    qt = configparser.ConfigParser()
    qt.read(f"{HOME}/.config/qt6ct/qt6ct.conf")
    gtk = configparser.ConfigParser()
    gtk.read(f"{HOME}/.config/gtk-3.0/settings.ini")
    todo = [qt.get("Appearance", "icon_theme", fallback=""), gtk.get("Settings", "gtk-icon-theme-name", fallback="")]
    while todo:
        t = todo.pop(0)
        if not t or t in picked or t == "hicolor":
            continue
        picked.append(t)
        for base in BASES:
            idx = configparser.ConfigParser(interpolation=None)
            try:
                idx.read(os.path.join(base, t, "index.theme"))
                inherits = idx.get("Icon Theme", "Inherits", fallback="")
            except configparser.Error:
                continue
            if inherits:
                todo[0:0] = [x.strip() for x in inherits.split(",")]
                break
    return picked + ["hicolor"]

INDEX = None

def index():
    # name -> best file, first theme that has it wins; scalable svg beats the biggest png
    global INDEX
    if INDEX is None:
        INDEX = {}
        for theme in themes():
            found = {}
            for base in BASES:
                root = os.path.join(base, theme)
                for d, _, files in os.walk(root):
                    nums = [int(x) for x in d.replace("x", "/").replace("@", "/").split("/") if x.isdigit()]
                    for f in files:
                        name, ext = os.path.splitext(f)
                        if ext not in (".svg", ".png"):
                            continue
                        size = 10000 if ext == ".svg" else max(nums, default=0)
                        if size > found.get(name, ("", -1))[1]:
                            found[name] = (os.path.join(d, f), size)
            for name, (path, _) in found.items():
                INDEX.setdefault(name, path)
    return INDEX

def find(name, extra=None):
    if extra:
        for ext in ("svg", "png", "xpm"):
            p = os.path.join(extra, f"{name}.{ext}")
            if os.path.isfile(p):
                return p
    if name in index():
        return INDEX[name]
    for ext in ("svg", "png", "xpm"):
        p = f"/usr/share/pixmaps/{name}.{ext}"
        if os.path.isfile(p):
            return p
    return None

def one(spec, tones, out):
    if spec.startswith("/"):
        src = spec
    else:
        name, _, query = spec.partition("?")
        src = find(name, (parse_qs(query).get("path") or [None])[0])
    if not src or not os.path.isfile(src):
        return
    os.makedirs(os.path.dirname(out), exist_ok=True)
    tmp = out + ".tmp.png"
    dark, _, light = tones.partition("-")
    r = subprocess.run(["magick", "-background", "none", "-density", "192", src, "-resize", "48x48",
                        "(", "-clone", "0", "-alpha", "extract", ")",
                        "(", "-clone", "0", "-alpha", "off", "-colorspace", "gray", "+level-colors", f"#{dark},#{light}", ")",
                        "-delete", "0", "+swap", "-alpha", "off", "-compose", "CopyOpacity", "-composite", tmp],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if r.returncode == 0 and os.path.exists(tmp):
        os.replace(tmp, out)
    elif os.path.exists(tmp):
        os.remove(tmp)

# one at a time: magick's svg reader drops files when several run in parallel
args = sys.argv[1:]
for i in range(0, len(args) - 2, 3):
    one(*args[i:i + 3])
