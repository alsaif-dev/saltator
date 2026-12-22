#!/usr/bin/env python3
"""saltator installer: a small full-screen TUI (stdlib only).

  python3 installer/install.py              interactive
  python3 installer/install.py --install    no TUI, install with the defaults
  python3 installer/install.py --uninstall  no TUI, uninstall
  add --ru or --en to pick the language (default: from $LANG; L switches it in the TUI)
"""
import os
import re
import select
import shutil
import signal
import subprocess
import sys
import tarfile
import tomllib
import termios
import time
import tty
import urllib.parse
import urllib.request
import json

# ---------------------------------------------------------------- language
# Russian from lang_ru.py (next to this file); English is the text in the code
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
try:
    import lang_ru
    _RU_PATTERNS = [(re.compile(a, re.S), b) for a, b in lang_ru.PATTERNS]
except Exception:
    lang_ru = None
LANG = "ru" if lang_ru and "--en" not in sys.argv and ("--ru" in sys.argv or os.environ.get("LANG", "").startswith("ru")) else "en"


def T(s):
    """s in the installer's language"""
    if LANG != "ru" or not s:
        return s
    hit = lang_ru.EXACT.get(s)
    if hit is not None:
        return hit
    for rx, rep in _RU_PATTERNS:
        if rx.search(s):
            return rx.sub(rep, s)
    return s

HOME = os.path.expanduser("~")
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONF = f"{HOME}/.config"
BIN = f"{HOME}/.local/bin"
DATA = f"{HOME}/.local/share/saltator"
STATE = f"{HOME}/.local/state/saltator"
WALLS = f"{HOME}/Pictures/Wallpapers"   # the picker only lists this folder, not subfolders
OLD_WALLS = f"{HOME}/Pictures/Wallpapers/saltator"   # before 0.1.1
FONTS = f"{HOME}/.local/share/fonts/cozette"

# ---------------------------------------------------------------- look
# two tones, like the shell itself: one warm ink on a dark ground, selection = inverted block
BG = (27, 20, 16)
ALT = (44, 32, 25)
FG = (238, 198, 166)
BRIGHT = (255, 240, 228)
DIM = (128, 102, 86)
FAINT = (74, 58, 48)
WARN = (232, 128, 104)
# names the action output uses
A, B, TEXT, GREEN, RED = FG, BRIGHT, FG, BRIGHT, WARN


def fg(c):
    return f"\033[38;2;{c[0]};{c[1]};{c[2]}m"


def bg(c):
    return f"\033[48;2;{c[0]};{c[1]};{c[2]}m"


R = "\033[0m"
BOLD = "\033[1m"
ANSI = re.compile(r"\033\[[0-9;]*m")


def vlen(s):
    return len(ANSI.sub("", s))


def mix(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def pad(s, w):
    return s + " " * max(0, w - vlen(s))


def clip(s, w):
    """cut plain text to w columns with an ellipsis"""
    return s if len(s) <= w else s[: max(0, w - 1)] + "…"


# ---------------------------------------------------------------- the bird mark
# 12x8 pixels -> 12 columns x 4 rows of half blocks; # = ink, b = beak, = = branch
MARK = [
    "....###.....",
    "..b#o###....",
    "....######..",
    ".....#######",
    "......###..#",
    "......|.|...",
    "============",
    "............",
]


# the saltator logo (docs/logo.png), pixel for pixel, except its black: a terminal background is close
# to black (and foot with alpha draws 0,0,0 as the background), so black is drawn in FAINT, the frame's own
# dark brown. needs LOGO_ROWS rows of sidebar, else the small MARK above is drawn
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
LOGO_PAL = {k: (FAINT if v == "000000" else tuple(int(v[i:i + 2], 16) for i in (0, 2, 4))) for k, v in LOGO_PAL.items()}
LOGO_ROWS = len(LOGO) // 2


def logo_lines():
    return half_blocks(LOGO, LOGO_PAL)


def half_blocks(grid, col):
    out = []
    for y in range(0, len(grid), 2):
        line = ""
        for t, b in zip(grid[y], grid[y + 1]):
            ct, cb = col.get(t), col.get(b)
            if ct is None and cb is None:
                line += " "
            elif cb is None:
                line += fg(ct) + "▀" + R
            elif ct is None:
                line += fg(cb) + "▄" + R
            elif ct == cb:
                line += fg(ct) + "█" + R
            else:
                line += fg(ct) + bg(cb) + "▀" + R
        out.append(line)
    return out


def mark_lines():
    return half_blocks(MARK, {"#": FG, "b": BRIGHT, "o": BG, "|": DIM, "=": DIM})


def spaced(s):
    return " ".join(s)


# ---------------------------------------------------------------- packages
# (package, group, why). group: core | umbriel | hyprland | extras | sddm
PACKAGES = [
    ("quickshell", "core", "the shell: bar, panels, lock, desktop widgets"),
    ("awww", "core", "wallpaper daemon"),
    ("matugen", "core", "colors from the wallpaper"),
    ("python-pillow", "core", "duotone wallpapers, palettes"),
    ("imagemagick", "core", "image work (thumbnails, icons, blur)"),
    ("jq", "core", "settings in scripts"),
    ("grim", "core", "screenshots"),
    ("slurp", "core", "area picking, color picker"),
    ("psmisc", "core", "fuser: the privacy widget's camera check"),
    ("wl-clipboard", "core", "clipboard"),
    ("cliphist", "core", "clipboard history"),
    ("ffmpeg", "core", "video frames, recordings"),
    ("foot", "core", "terminal"),
    ("btop", "core", "system monitor"),
    ("networkmanager", "core", "wifi panel"),
    ("upower", "core", "battery widget: laptop, mouse, keyboard, gamepad..."),
    ("wireplumber", "core", "volume"),
    ("libpulse", "core", "sound devices, alarm sound"),
    ("playerctl", "core", "media keys"),
    ("libnotify", "core", "notify-send"),
    ("pacman-contrib", "core", "checkupdates: the updates widget"),
    ("zenity", "core", "file picker (pfp)"),
    ("glib2", "core", "gdbus: lock on suspend"),
    ("gtk3", "core", "gtk-launch for apps"),
    ("xdg-utils", "core", "open links and folders"),
    ("qt6-svg", "core", "svg icons"),
    ("qt6-imageformats", "core", "webp / gif images"),
    ("qt6-multimedia", "core", "sounds in the shell"),
    ("noto-fonts", "core", "fallback font"),
    ("noto-fonts-emoji", "core", "emoji"),
    ("umbriel-git", "umbriel", "Umbriel compositor"),
    ("hyprland", "hyprland", "Hyprland compositor"),
    ("niri", "niri", "niri compositor"),
    ("xwayland-satellite", "niri", "X11 apps and games on niri"),
    ("sway", "sway", "sway compositor"),
    ("polkit-gnome", "polkit", "password prompts for apps"),
    ("cava", "extras", "audio visualizer"),
    ("mpvpaper", "extras", "animated wallpapers"),
    ("wf-recorder", "extras", "screen recording"),
    ("satty", "extras", "screenshot annotation"),
    ("tesseract", "extras", "text from screenshots (OCR)"),
    ("tesseract-data-eng", "extras", "OCR: english"),
    ("zbar", "extras", "QR codes"),
    ("ddcutil", "extras", "monitor brightness"),
    ("wl-gammarelay-rs", "extras", "night light"),
    ("spotify-player", "extras", "music in the terminal"),
    ("fastfetch", "extras", "system info in the terminal, saltator-styled"),
    ("sptlrx-bin", "extras", "synced lyrics"),
    ("sddm", "sddm", "login screen"),
    ("fish", "terminal", "shell, with saltator's abbreviations and colors"),
    ("starship", "terminal", "prompt in saltator's colors"),
    ("zoxide", "terminal", "cd that learns your folders"),
    ("eza", "terminal", "ls with icons"),
]


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


# ---------------------------------------------------------------- distros
def detect_distro():
    try:
        osr = dict(l.split("=", 1) for l in open("/etc/os-release").read().splitlines() if "=" in l)
    except OSError:
        osr = {}
    ids = (osr.get("ID", "") + " " + osr.get("ID_LIKE", "")).replace('"', "").split()
    if "void" in ids or shutil.which("xbps-install"):
        return "void"
    if "fedora" in ids or shutil.which("dnf"):
        return "fedora"
    if "arch" in ids or shutil.which("pacman"):
        return "arch"
    return ""


DISTRO = detect_distro()

# Void names for PACKAGES (Arch names). None = not in Void's repos: built or downloaded by the installer
# (umbriel-git, sptlrx-bin) or not offered there (hyprland).
VOID_NAMES = {
    "python-pillow": "python3-Pillow", "imagemagick": "ImageMagick", "networkmanager": "NetworkManager",
    "libpulse": "pulseaudio-utils", "glib2": "glib", "gtk3": "gtk+3", "noto-fonts": "noto-fonts-ttf",
    "tesseract": "tesseract-ocr", "tesseract-data-eng": "tesseract-ocr-eng",
    "umbriel-git": None, "hyprland": None, "sptlrx-bin": None, "fish": "fish-shell", "pacman-contrib": None,
}
# what systemd + Arch's dependencies brought along: session plumbing, and headers to build Umbriel
VOID_SESSION = ["dbus", "elogind", "polkit", "polkit-gnome", "pipewire", "alsa-pipewire", "mesa-dri", "xorg-server-xwayland",
                "xdg-desktop-portal", "xdg-desktop-portal-gtk", "xdg-user-dirs", "fontconfig"]
VOID_BUILD = ["base-devel", "git", "meson", "ninja", "pkg-config", "wlroots0.20-devel", "wayland-devel",
              "wayland-protocols", "libxkbcommon-devel", "libinput-devel", "libei-devel", "pixman-devel",
              "tomlplusplus-devel", "json-c++", "cairo-devel", "pango-devel", "libdrm-devel", "libdisplay-info-devel",
              "lcms2-devel", "libxcb-devel", "xcb-util-wm-devel", "jemalloc-devel", "hwids"]
# commands that stand for a package the installer builds or downloads
PROVIDES_CMD = {"umbriel-git": "umbriel", "sptlrx-bin": "sptlrx", "awww": "awww-daemon", "satty": "satty",
                "wl-gammarelay-rs": "wl-gammarelay-rs", "spotify-player": "spotify_player", "mpvpaper": "mpvpaper",
                "starship": "starship"}


# Fedora names for PACKAGES; None = not in Fedora's repos (built, downloaded or from a COPR, see FEDORA_EXTRA)
FEDORA_NAMES = {
    "python-pillow": "python3-pillow", "imagemagick": "ImageMagick", "ffmpeg": "ffmpeg-free",
    "networkmanager": "NetworkManager", "libpulse": "pulseaudio-utils", "noto-fonts": "google-noto-sans-mono-fonts",
    "noto-fonts-emoji": "google-noto-color-emoji-fonts", "qt6-svg": "qt6-qtsvg", "qt6-imageformats": "qt6-qtimageformats",
    "qt6-multimedia": "qt6-qtmultimedia", "tesseract-data-eng": "tesseract-langpack-eng",
    # not in Fedora: built from source (BUILDERS) or not offered (hyprland, polkit-gnome)
    "umbriel-git": None, "awww": None, "satty": None, "wl-gammarelay-rs": None, "spotify-player": None,
    "mpvpaper": None, "sptlrx-bin": None, "hyprland": None, "polkit-gnome": None, "starship": None, "pacman-contrib": None,
}
# a minimal Fedora (cloud / server / netinstall) lacks the desktop plumbing Workstation has
FEDORA_SESSION = ["pipewire", "pipewire-pulseaudio", "xdg-desktop-portal", "xdg-desktop-portal-gtk",
                  "xorg-x11-server-Xwayland", "mesa-dri-drivers", "fontconfig", "xdg-user-dirs"]
FEDORA_BUILD = ["gcc-c++", "meson", "ninja-build", "pkgconf", "git", "wlroots-devel", "wayland-devel",
                "wayland-protocols-devel", "libxkbcommon-devel", "libinput-devel", "libei-devel", "pixman-devel",
                "libeis-devel", "tomlplusplus-devel", "json-devel", "cairo-devel", "pango-devel", "libdrm-devel", "libdisplay-info-devel",
                "lcms2-devel", "libxcb-devel", "xcb-util-wm-devel", "jemalloc-devel", "systemd-devel", "hwdata"]

NAMES = {"void": VOID_NAMES, "fedora": FEDORA_NAMES}
SESSION = {"void": VOID_SESSION, "fedora": FEDORA_SESSION}
BUILD_DEPS = {"void": VOID_BUILD, "fedora": FEDORA_BUILD}
NATIVE = DISTRO in ("void", "fedora")   # no AUR: what the repos lack is built / downloaded by us
COMPOSITORS = ["umbriel", "hyprland", "niri", "sway"]
COMP_EXE = {"umbriel": "umbriel", "hyprland": "Hyprland", "niri": "niri", "sway": "sway"}
COMP_NAME = {"umbriel": "Umbriel", "hyprland": "Hyprland", "niri": "niri", "sway": "sway"}


def pkg_name(p):
    """the distro's name for an Arch-named package ("" = none there)"""
    if DISTRO in NAMES:
        v = NAMES[DISTRO].get(p, p)
        return v or ""
    return p


def xbps_sets():
    def names(text, col):
        out = set()
        for line in text.splitlines():
            parts = line.split()
            if len(parts) > col:
                out.add(parts[col].rsplit("-", 1)[0])
        return out
    try:
        installed = names(run(["xbps-query", "-l"]).stdout, 1)
        repo = names(run(["xbps-query", "-Rs", ""]).stdout, 1)
    except FileNotFoundError:
        installed, repo = set(), set()
    return installed, repo


def rpm_sets():
    try:
        installed = set(run(["rpm", "-qa", "--qf", "%{NAME}\\n"]).stdout.split())
        repo = set(run(["dnf", "repoquery", "--quiet", "--available", "--qf", "%{name}\\n"]).stdout.split())
    except FileNotFoundError:
        installed, repo = set(), set()
    return installed, repo


def pkg_sets():
    return {"void": xbps_sets, "fedora": rpm_sets}.get(DISTRO, pacman_sets)()


def pacman_sets():
    try:
        installed = set(run(["pacman", "-Qq"]).stdout.split())
        # provides count too (e.g. a -git build of quickshell)
        for line in run(["pacman", "-Qi"]).stdout.splitlines():
            if line.startswith("Provides"):
                installed |= {p.split("=")[0] for p in line.split(":", 1)[1].split() if p != "None"}
        repo = set(run(["pacman", "-Slq"]).stdout.split())
    except FileNotFoundError:
        installed, repo = set(), set()
    return installed, repo


# ---------------------------------------------------------------- system info
def sysinfo():
    info = {"User": os.environ.get("USER", "?")}
    try:
        osr = dict(line.split("=", 1) for line in open("/etc/os-release").read().splitlines() if "=" in line)
        info["OS"] = osr.get("PRETTY_NAME", "?").strip('"')
    except OSError:
        info["OS"] = "?"
    cpu = "?"
    try:
        for line in open("/proc/cpuinfo"):
            if line.startswith("model name"):
                cpu = re.sub(r"\s+", " ", line.split(":", 1)[1]).strip()
                break
    except OSError:
        pass
    info["CPU"] = cpu
    gpu = "?"
    try:
        for line in run(["lspci"]).stdout.splitlines():
            if re.search(r"VGA|3D controller|Display controller", line):
                gpu = re.sub(r"^.*?: ", "", line)
                gpu = re.sub(r"\s*\(rev .*\)$", "", gpu)
                break
    except FileNotFoundError:
        pass
    info["GPU"] = gpu
    return info


def repo_url():
    try:
        u = run(["git", "-C", REPO, "remote", "get-url", "origin"]).stdout.strip()
    except FileNotFoundError:
        u = ""
    u = re.sub(r"^(https://|git@)", "", u).replace("github.com:", "github.com/")
    return re.sub(r"\.git$", "", u) or "github.com/…/saltator"


def version():
    v = open(f"{REPO}/VERSION").read().strip() if os.path.exists(f"{REPO}/VERSION") else "0"
    try:
        h = run(["git", "-C", REPO, "rev-parse", "--short", "HEAD"]).stdout.strip()
    except FileNotFoundError:
        h = ""
    return v, h


def installed_version():
    try:
        return open(f"{CONF}/saltator/.version").read().split()[0]
    except (OSError, IndexError):
        return ""


# ---------------------------------------------------------------- state
class Opt:
    def __init__(self, key, label, choices, value=0, desc=()):
        self.key, self.label, self.choices, self.value, self.desc = key, label, choices, value, desc


class App:
    def __init__(self):
        self.info = sysinfo()
        self.url = repo_url()
        self.ver, self.hash = version()
        self.refresh()
        comps = COMPOSITORS if not NATIVE else [c for c in COMPOSITORS if c != "hyprland"]
        found = [c for c in comps if shutil.which(COMP_EXE[c])]
        # the ones saltator already sits on (Umbriel first); "all" only if that's every one you have, so an
        # update never swaps out a niri / sway / Hyprland config you didn't give saltator
        ours = [c for c in found if c == "umbriel" or saltator_configured(c)]
        comp = (comps + ["all"]).index("all" if len(ours) > 1 and ours == found
                                       else ours[0] if ours else found[0] if found else "umbriel")
        sddm_on = os.path.exists("/usr/lib/systemd/system/sddm.service") or shutil.which("sddm") is not None
        self.opts = [
            Opt("packages", "packages", [], desc=(
                "Everything saltator runs on, for the choices on the left.",
                "Missing ones are installed with pacman; AUR ones with yay or paru.") if not NATIVE else (
                "Everything saltator runs on, for the choices on the left.",
                f"Missing ones are installed with {PM[DISTRO]['name']}; what the repos lack (*) is built",
                "from source (Umbriel ~5 min into /usr/local, Rust tools into ~/.local).")),
            Opt("compositor", "compositor", comps + ["all"], comp,
                desc=("The window manager saltator sits on. Umbriel is the main target;",
                      "Hyprland (0.57+, Lua config), niri and sway work too.") if not NATIVE else (
                      "The window manager saltator sits on. Umbriel is the main target;",
                      f"niri and sway work too. No Hyprland: it isn't in {DISTRO.capitalize()}'s official repos.")),
            Opt("config", "config", ["saltator's", "keep mine"], 0, desc=(
                "Use saltator's compositor config, or leave yours alone.",
                "Yours is saved first and comes back on uninstall.")),
            Opt("sddm", "login", ["install", "skip"], 0 if sddm_on else 1, desc=(
                "An SDDM theme that follows your wallpaper and colors.",
                "Needs sudo once; it updates itself after that.")),
            Opt("walls", "wallpapers", ["all", "generated", "classics", "coast", "skip"], 0, desc=(
                "generated: 6 original pictures made on your machine.",
                "classics: 16 public-domain paintings and NASA photos (Hokusai,",
                "Van Gogh, Friedrich, Earthrise, Webb...), downloaded from Wikimedia",
                "Commons with a credits file.",
                "coast: 3 photos of the Mediterranean shore by saltator's author.",
                "All go to ~/Pictures/Wallpapers.")),
            Opt("font", "font", ["install", "skip"], 0, desc=(
                "Cozette, the bitmap-style font the whole shell is set in.",
                "Downloaded from its GitHub release into ~/.local/share/fonts.")),
            Opt("cursor", "cursor", ["catppuccin", "keep mine"], 0, desc=(
                "Catppuccin's Frappé cursors (github.com/catppuccin/cursors): on every",
                "theme change saltator picks the one nearest your colors. Downloaded",
                "into ~/.local/share/icons; your cursor setting comes back on uninstall.")),
            Opt("terminal", "terminal", ["fish + configs", "configs only", "keep mine"], 0, desc=(
                "foot, fish and starship set up saltator's way, recolored with every",
                "wallpaper: git and ls abbreviations, a two-line prompt, zoxide, eza.",
                "fish + configs also makes fish your login shell (asks your password).",
                "Your foot.ini and starship.toml are kept as *.pre-saltator and come back",
                "on uninstall; your config.fish is never touched.")),
            Opt("extras", "extras", ["include", "skip"], 0, desc=(
                "Visualizer, recording, OCR, QR codes, night light, monitor",
                "brightness, synced lyrics, a terminal music player and fastfetch",
                "in saltator's colors (yours is kept as config.pre-saltator.jsonc).")),
        ]
        self.focus = 0          # sidebar row; len(opts) = the "go" row
        self.button = 0
        self.message = ""

    def refresh(self):
        self.installed, self.repo = pkg_sets()
        self.inst_ver = installed_version()

    def opt(self, key):
        return next(o for o in self.opts if o.key == key)

    def on(self, key):
        return self.opt(key).value == 0

    def comps(self):
        """the compositors chosen: a list out of COMPOSITORS"""
        o = self.opt("compositor")
        c = o.choices[o.value]
        return o.choices[:-1] if c == "all" else [c]

    def wanted(self):
        groups = {"core"} | set(self.comps())
        if groups & {"hyprland", "niri", "sway"}:
            groups.add("polkit")
        if self.on("extras"):
            groups.add("extras")
        if self.opt("terminal").value in (0, 1):
            groups.add("terminal")
        if self.on("sddm"):
            groups.add("sddm")
        pk = [p for p in PACKAGES if p[1] in groups]
        if NATIVE:
            pk = [p for p in pk if pkg_name(p[0]) or p[0] in PROVIDES_CMD]
            pk += [(n, DISTRO, "session") for n in SESSION[DISTRO]]
            if "umbriel" in groups and not shutil.which("umbriel"):
                pk += [(n, DISTRO, "to build Umbriel") for n in BUILD_DEPS[DISTRO]]
        return pk

    def have(self, name):
        if name in PROVIDES_CMD and shutil.which(PROVIDES_CMD[name]):
            return True
        n = pkg_name(name) or name
        return n in self.installed or (n.endswith("-git") and n[:-4] in self.installed)

    def missing(self):
        return [p[0] for p in self.wanted() if not self.have(p[0])]

    def buttons(self):
        return ["update" if self.inst_ver else "install", "reinstall", "uninstall", "exit"]

    # ------------------------------------------------------------ drawing
    def block(self, text, on, warn=False):
        """the shell's Block: inverted when on, plain otherwise"""
        if on:
            return bg(WARN if warn else FG) + fg(BG) + BOLD + f" {text} " + R
        return fg(WARN if warn else DIM) + f" {text} " + R

    def sidebar(self, h, w):
        rows = []
        miss = self.missing()
        for i, o in enumerate(self.opts):
            if o.key == "packages":
                state = "ok" if not miss else str(len(miss))
            else:
                state = {"saltator's": "ours", "keep mine": "mine", "generated": "gen", "classics": "art", "coast": "sea", "include": "yes",
                         "install": "yes", "skip": "no", "fish + configs": "fish",
                         "configs only": "configs"}.get(o.choices[o.value], o.choices[o.value])
            rows.append((f"{i + 1:02d} {T(o.label)}", T(state), i))
        rows.append(("", "", None))
        rows.append((T("→  go"), "", len(self.opts)))
        out = []
        for name, state, idx in rows:
            if idx is None:
                out.append(" " * w)
                continue
            body = " " + name.ljust(w - 3 - len(state)) + state + " "
            if idx == self.focus:
                out.append(bg(FG) + fg(BG) + BOLD + pad(body[:w], w) + R)
            else:
                out.append(" " + fg(FG) + name.ljust(w - 3 - len(state)) + R + fg(DIM) + state + R + " ")
        big = h >= len(out) + LOGO_ROWS + 2
        mark, mw = (logo_lines(), len(LOGO[0])) if big else (mark_lines(), len(MARK[0]))
        while len(out) < h - len(mark) - 1:
            out.append(" " * w)
        out = out[: h - len(mark) - 1]
        out += [" " * ((w - mw) // 2) + m for m in mark] + [" " * w]
        return out

    def pane(self, w):
        out = []
        if self.focus < len(self.opts):
            o = self.opts[self.focus]
            out += [fg(BRIGHT) + BOLD + spaced(T(o.label).upper()) + R, ""]
            out += [fg(DIM) + clip(d, w) + R for d in T("\n".join(o.desc)).split("\n")]
            out.append("")
            if o.key == "packages":
                out += self.pkg_grid(w)
            else:
                out.append("".join(self.block(T(c), j == o.value) + " " for j, c in enumerate(o.choices)))
                out += ["", fg(FAINT) + T("←→ change   ↑↓ step   enter next") + R]
        else:
            out += [fg(BRIGHT) + BOLD + spaced(T("READY")) + R, ""]
            plan = [("packages", f"{len(self.wanted())} needed, {len(self.missing())} to install"),
                    ("compositor", ", ".join(self.comps())
                     + ("" if self.on("config") else ", your config kept")),
                    ("login", "saltator theme" if self.on("sddm") else "unchanged"),
                    ("wallpapers", ["6 generated + 16 classics + 3 coast", "6 generated", "16 classics", "3 coast photos", "none"][self.opt("walls").value]),
                    ("font", "cozette" if self.on("font") else "skipped"),
                    ("cursor", "catppuccin, follows the colors" if self.on("cursor") else "yours"),
                    ("terminal", ["foot + fish + starship, fish as shell", "foot + fish + starship configs",
                                  "yours"][self.opt("terminal").value]),
                    ("extras", "yes" if self.on("extras") else "no")]
            for k, v in plan:
                out.append(fg(DIM) + T(k).ljust(12) + R + fg(FG) + T(v) + R)
            out.append("")
            out.append(fg(DIM) + T("system").ljust(12) + R + fg(FG) + clip(self.info.get("OS", "?"), w - 12) + R)
            out.append(fg(DIM) + "".ljust(12) + R + fg(FG) + clip(self.info.get("CPU", "?"), w - 12) + R)
            out.append(fg(DIM) + "".ljust(12) + R + fg(FG) + clip(self.info.get("GPU", "?"), w - 12) + R)
            out.append(fg(DIM) + T("backups").ljust(12) + R + fg(FG) + "~/.local/share/saltator/backups" + R)
            out.append("")
            out.append("".join(self.block(T(b), j == self.button, warn=(b == "uninstall")) + " "
                               for j, b in enumerate(self.buttons())))
            out += ["", fg(FAINT) + T("←→ pick   enter run") + R]
        return out

    def pkg_grid(self, w):
        pk = self.wanted()
        have = sum(1 for p in pk if self.have(p[0]))
        cells = 24
        filled = round(cells * have / max(1, len(pk)))
        out = [fg(FG) + "█" * filled + R + fg(FAINT) + "░" * (cells - filled) + R + fg(DIM) + T(f"  {have}/{len(pk)} installed") + R, ""]
        colw = 22
        ncol = max(1, w // colw)
        nrow = -(-len(pk) // ncol)
        for r in range(nrow):
            line = ""
            for c in range(ncol):
                i = c * nrow + r
                if i < len(pk):
                    name = pk[i][0]
                    ok = self.have(name)
                    tag = "" if (pkg_name(name) or name) in self.repo else "*"
                    line += (fg(DIM) + "· " if ok else fg(BRIGHT) + BOLD + "+ ") + clip(name + tag, colw - 3).ljust(colw - 2) + R
            out.append(line)
        out += ["", fg(FAINT) + ("+ поставить   * " if LANG == "ru" else "+ to install   * ")
                + T("built / downloaded" if NATIVE else "from the AUR") + R]
        return out

    def render(self):
        cols, rows = shutil.get_terminal_size((100, 40))
        W = min(cols - 2, 96)
        side = 24
        pw = W - side - 5
        pane = self.pane(pw)
        H = max(len(pane) + 2, 22)
        # room for the big logo under the options (top bar, borders and the hint take 5 rows)
        if rows >= len(self.opts) + 3 + LOGO_ROWS + 1 + 5:
            H = max(H, len(self.opts) + 3 + LOGO_ROWS + 1)
        bar_l = bg(FG) + fg(BG) + BOLD + " saltator " + R + fg(FG) + f"  v{self.ver}" + R + fg(DIM) + "  " + T("installer") + R
        state = T(("installed v" + self.inst_ver) if self.inst_ver else "not installed")
        bar_r = fg(DIM) + self.url + "   " + R + fg(FG) + state + " " + R
        top = bar_l + " " * max(1, W - vlen(bar_l) - vlen(bar_r)) + bar_r
        lines = [top, fg(FAINT) + "┌" + "─" * side + "┬" + "─" * (W - side - 3) + "┐" + R]
        sb = self.sidebar(H, side)
        for i in range(H):
            p = pane[i - 1] if 0 < i <= len(pane) else ""
            lines.append(fg(FAINT) + "│" + R + pad(sb[i], side) + fg(FAINT) + "│ " + R + pad(p, pw) + fg(FAINT) + " │" + R)
        lines.append(fg(FAINT) + "└" + "─" * side + "┴" + "─" * (W - side - 3) + "┘" + R)
        hint = fg(DIM) + T("↑↓ step   ←→ change   tab go   L русский   q quit") + R
        if self.message:
            hint = fg(WARN) + self.message + R
        lines.append(" " + hint)
        left = max(0, (cols - W) // 2)
        topn = max(0, (rows - len(lines)) // 2)
        buf = "\033[H\033[2J" + "\n" * topn + "".join(" " * left + l + "\n" for l in lines)
        sys.stdout.write(buf.rstrip("\n"))
        sys.stdout.flush()

    # ------------------------------------------------------------ keys
    def key(self, k):
        n = len(self.opts)
        self.message = ""
        if k in ("q", "й", "\x1b", "\x03"):
            return "exit"
        if k in ("L", "д", "Д") and lang_ru:   # (lowercase l is "right"; д is L on a Russian layout)
            global LANG
            LANG = "en" if LANG == "ru" else "ru"
            return None
        if k in ("UP", "k"):
            self.focus = max(0, self.focus - 1)
        elif k in ("DOWN", "j"):
            self.focus = min(n, self.focus + 1)
        elif k == "\t":
            self.focus = n if self.focus < n else 0
        elif k in ("LEFT", "RIGHT", "h", "l"):
            d = -1 if k in ("LEFT", "h") else 1
            if self.focus == n:
                self.button = (self.button + d) % len(self.buttons())
            else:
                o = self.opts[self.focus]
                if o.choices:
                    o.value = (o.value + d) % len(o.choices)
        elif k in ("\r", " "):
            if self.focus == n:
                return self.buttons()[self.button]
            self.focus += 1
        return None


# ---------------------------------------------------------------- terminal
def read_key(fd):
    ch = os.read(fd, 1).decode(errors="ignore")
    if ch != "\x1b":
        return ch
    if not select.select([fd], [], [], 0.03)[0]:
        return "\x1b"
    seq = os.read(fd, 8).decode(errors="ignore")
    return {"[A": "UP", "[B": "DOWN", "[C": "RIGHT", "[D": "LEFT", "OA": "UP", "OB": "DOWN",
            "OC": "RIGHT", "OD": "LEFT", "[Z": "\t"}.get(seq[:2], "")


class Screen:
    def __enter__(self):
        self.fd = sys.stdin.fileno()
        self.old = termios.tcgetattr(self.fd)
        tty.setcbreak(self.fd)
        attrs = termios.tcgetattr(self.fd)
        attrs[3] &= ~termios.ISIG    # ctrl-c comes in as a key
        termios.tcsetattr(self.fd, termios.TCSADRAIN, attrs)
        sys.stdout.write("\033[?1049h\033[?25l")
        sys.stdout.flush()
        return self

    def __exit__(self, *a):
        termios.tcsetattr(self.fd, termios.TCSADRAIN, self.old)
        sys.stdout.write("\033[?25h\033[?1049l")
        sys.stdout.flush()


# ---------------------------------------------------------------- actions
def say(msg, c=A):
    print(fg(c) + BOLD + "==> " + R + fg(TEXT) + BOLD + T(msg) + R, flush=True)


def note(msg, c=DIM):
    print("    " + fg(c) + T(msg) + R, flush=True)


def sh(cmd, check=False, **kw):
    print(fg(FAINT) + "    $ " + " ".join(cmd) + R, flush=True)
    r = subprocess.run(cmd, **kw)
    if check and r.returncode:
        raise SystemExit(f"failed: {' '.join(cmd)}")
    return r.returncode == 0


def backup(tag):
    paths = [f"{CONF}/saltator", f"{BIN}/saltator", f"{BIN}/saltator-hypr", f"{BIN}/saltator-wm", f"{CONF}/umbriel",
             f"{CONF}/hypr", f"{CONF}/niri", f"{CONF}/sway", STATE]
    paths = [p for p in paths if os.path.exists(p)]
    if not paths:
        return
    os.makedirs(f"{DATA}/backups", exist_ok=True)
    out = f"{DATA}/backups/{tag}-{time.strftime('%Y-%m-%d_%H%M%S')}.tar.gz"
    with tarfile.open(out, "w:gz") as t:
        for p in paths:
            t.add(p, arcname=os.path.relpath(p, HOME))
    note(f"backup: {out.replace(HOME, '~')}")


def aur_helper():
    return next((h for h in ("paru", "yay") if shutil.which(h)), None)


def install_packages(app):
    if NATIVE:
        return install_packages_native(app)
    say("Packages")
    miss = app.missing()
    if not miss:
        note("everything is installed")
        return
    repo = [p for p in miss if p in app.repo]
    aur = [p for p in miss if p not in app.repo]
    if repo:
        sh(["sudo", "pacman", "-S", "--needed", *repo])
    if aur:
        h = aur_helper()
        if h:
            # the helper's build-script review opens a pager (press q) per package: people read it as a hang
            note(f"building from the AUR with {h}: " + " ".join(aur))
            skip = ["--skipreview"] if h == "paru" else ["--answerdiff", "None", "--answerclean", "None"]
            sh([h, "-S", "--needed", *skip, *aur])
        else:
            note("no AUR helper (yay / paru) found; install these yourself: " + " ".join(aur), B)
    app.refresh()


BUILD = f"{HOME}/.cache/saltator-build"


PM = {
    "void": {"name": "xbps", "sync": ["sudo", "xbps-install", "-Sy"], "add": ["sudo", "xbps-install", "-y"]},
    "fedora": {"name": "dnf", "sync": ["sudo", "dnf", "makecache", "-q"], "add": ["sudo", "dnf", "install", "-y"]},
}


def install_packages_native(app):
    pm = PM[DISTRO]
    say(f"Packages ({pm['name']})")
    if DISTRO == "fedora":
        fedora_repos(app)
    sh(pm["sync"])
    app.refresh()
    miss = app.missing()
    names = sorted({pkg_name(p) for p in miss if pkg_name(p)})
    repo = [n for n in names if n in app.repo]
    gone = [n for n in names if n not in app.repo]
    if repo and not sh([*pm["add"], *repo]):
        # one broken package shouldn't stop the rest
        for n in repo:
            sh([*pm["add"], n], stdout=subprocess.DEVNULL)
    if gone:
        note(f"not in your {pm['name']} repos (skipped): " + " ".join(gone), B)
    app.refresh()
    for p in miss:
        if p in BUILDERS and not app.have(p):
            BUILDERS[p]()
    app.refresh()


def build_umbriel():
    say("Umbriel (from source)")
    src = f"{BUILD}/umbriel"
    os.makedirs(BUILD, exist_ok=True)
    if os.path.isdir(f"{src}/.git"):
        sh(["git", "-C", src, "pull", "--ff-only"])
    elif not sh(["git", "clone", "--depth", "1", "https://github.com/noctalia-dev/umbriel.git", src]):
        note("couldn't clone Umbriel", RED)
        return
    # -Dinit=none: no systemd / dinit user units, start-umbriel runs it directly. werror off: newer
    # libinput / compilers than upstream tests with shouldn't stop the build
    # Fedora has systemd: keep Umbriel's session units (graphical-session.target for portals etc.)
    opts = ["--prefix=/usr/local", "--buildtype=release", "-Db_ndebug=true", "-Dwerror=false",
            "-Dinit=" + ("systemd" if DISTRO == "fedora" else "none"), "-Dtests=disabled", "-Dharness=disabled"]
    bdir = f"{src}/build"
    ok = sh(["meson", "setup", *(["--reconfigure"] if os.path.isdir(bdir) else []), bdir, src, *opts])
    if not (ok and sh(["meson", "compile", "-C", bdir]) and sh(["sudo", "meson", "install", "-C", bdir, "--no-rebuild"])):
        note(f"Umbriel didn't build; output above, sources in {BUILD.replace(HOME, '~')}/umbriel", RED)
        return
    sh(["sudo", "ldconfig"])
    # login managers only look in /usr/share
    sess = "/usr/local/share/wayland-sessions/umbriel.desktop"
    if os.path.exists(sess):
        sh(["sudo", "mkdir", "-p", "/usr/share/wayland-sessions"])
        sh(["sudo", "ln", "-sf", sess, "/usr/share/wayland-sessions/umbriel.desktop"])
    note("Umbriel installed to /usr/local")


def get_sptlrx():
    try:
        rel = json.load(urllib.request.urlopen(
            urllib.request.Request("https://api.github.com/repos/raitonoberu/sptlrx/releases/latest", headers=UA), timeout=20))
        url = next(a["browser_download_url"] for a in rel["assets"] if a["name"].endswith("linux_amd64.tar.gz"))
        os.makedirs(BUILD, exist_ok=True)
        tgz = f"{BUILD}/sptlrx.tar.gz"
        urllib.request.urlretrieve(url, tgz)
        with tarfile.open(tgz) as t:
            m = t.getmember("sptlrx")
            os.makedirs(BIN, exist_ok=True)
            with t.extractfile(m) as f, open(f"{BIN}/sptlrx", "wb") as out:
                shutil.copyfileobj(f, out)
        os.chmod(f"{BIN}/sptlrx", 0o755)
        note(f"sptlrx {rel.get('tag_name', '')} -> ~/.local/bin")
    except Exception as e:
        note(f"couldn't get sptlrx ({e}); synced lyrics in the terminal won't work", B)


def get_starship():
    """Fedora has no starship package: the official static build from its GitHub release"""
    try:
        rel = json.load(urllib.request.urlopen(
            urllib.request.Request("https://api.github.com/repos/starship/starship/releases/latest", headers=UA), timeout=20))
        url = next(a["browser_download_url"] for a in rel["assets"]
                   if a["name"] == "starship-x86_64-unknown-linux-musl.tar.gz")
        os.makedirs(BUILD, exist_ok=True)
        tgz = f"{BUILD}/starship.tar.gz"
        urllib.request.urlretrieve(url, tgz)
        with tarfile.open(tgz) as t:
            os.makedirs(BIN, exist_ok=True)
            with t.extractfile(t.getmember("starship")) as f, open(f"{BIN}/starship", "wb") as out:
                shutil.copyfileobj(f, out)
        os.chmod(f"{BIN}/starship", 0o755)
        note(f"starship {rel.get('tag_name', '')} -> ~/.local/bin")
    except Exception as e:
        note(f"couldn't get starship ({e}); fish keeps its own prompt", B)


def fedora_repos(app):
    """nothing extra yet: Fedora's own repos carry quickshell and matugen"""


def need(pkgs):
    """build dependencies, only when a build actually runs"""
    app_pkgs = pkg_sets()[0]
    miss = [p for p in pkgs if p not in app_pkgs]
    if miss:
        sh([*PM[DISTRO]["add"], *miss], stdout=subprocess.DEVNULL)


def cargo_build(title, args, deps=()):
    """cargo install into ~/.local (bin/ is on PATH), no sudo"""
    say(f"{title} (cargo)")
    need(["cargo", *deps])
    if not sh(["cargo", "install", "--locked", "--root", f"{HOME}/.local", *args]):
        note(f"{title} didn't build; output above", RED)


def build_mpvpaper():
    say("mpvpaper (from source)")
    need(["meson", "ninja-build", "gcc", "git", "mpv-devel", "wayland-devel", "wayland-protocols-devel"])
    src = f"{BUILD}/mpvpaper"
    if not os.path.isdir(f"{src}/.git") and not sh(["git", "clone", "--depth", "1", "https://github.com/GhostNaN/mpvpaper", src]):
        return
    bdir = f"{src}/build"
    if not (sh(["meson", "setup", *(["--reconfigure"] if os.path.isdir(bdir) else []), bdir, src, "--prefix=/usr/local"])
            and sh(["meson", "compile", "-C", bdir]) and sh(["sudo", "meson", "install", "-C", bdir, "--no-rebuild"])):
        note("mpvpaper didn't build; animated wallpapers won't play", RED)


# packages the distro lacks -> how we get them (checked after the repo install)
BUILDERS = {
    "umbriel-git": build_umbriel,
    "sptlrx-bin": get_sptlrx,
    # the release tag: master doesn't always build
    "awww": lambda: cargo_build("awww", ["--git", "https://codeberg.org/LGFae/awww", "--tag", "v0.12.1", "awww", "awww-daemon"],
                                ["lz4-devel", "libdav1d-devel", "wayland-devel"]),
    "satty": lambda: cargo_build("satty", ["satty"], ["gtk4-devel", "libadwaita-devel", "libepoxy-devel"]),
    "wl-gammarelay-rs": lambda: cargo_build("wl-gammarelay-rs", ["wl-gammarelay-rs"]),
    "spotify-player": lambda: cargo_build("spotify-player", ["spotify_player"],
                                          ["alsa-lib-devel", "openssl-devel", "dbus-devel", "libxcb-devel"]),
    "mpvpaper": build_mpvpaper,
    "starship": get_starship,
}


# ---- runit services, pipewire, groups: what systemd did on Arch
NET_SERVICES = ("dhcpcd", "wpa_supplicant", "iwd", "connmand", "NetworkManager")
DM_SERVICES = ("sddm", "lightdm", "gdm", "lxdm", "emptty", "greetd", "ly", "slim")


def sv_enabled(name):
    return os.path.exists(f"/var/service/{name}")


def sv_enable(name):
    if sv_enabled(name):
        return True
    if not os.path.isdir(f"/etc/sv/{name}"):
        note(f"no runit service {name}", B)
        return False
    ok = sh(["sudo", "ln", "-s", f"/etc/sv/{name}", "/var/service/"])
    if ok:
        note(f"service {name} enabled")
    return ok


def void_setup(app):
    say("Void: services, sound, groups")
    for s in ("dbus", "elogind", "polkitd"):
        sv_enable(s)
    if not sv_enabled("NetworkManager"):
        other = [s for s in NET_SERVICES if sv_enabled(s)]
        if other:
            # switching mid-install would drop the connection the installer may still need
            note("the bar's wifi panel needs NetworkManager; you use " + ", ".join(other) + ". To switch:", B)
            note("  sudo rm " + " ".join(f"/var/service/{s}" for s in other) + " && sudo ln -s /etc/sv/NetworkManager /var/service/", B)
        else:
            sv_enable("NetworkManager")
    # pipewire the Void way: pipewire starts wireplumber + pipewire-pulse itself, saltator starts pipewire
    sh(["sudo", "mkdir", "-p", "/etc/pipewire/pipewire.conf.d", "/etc/alsa/conf.d"])
    for f in ("/usr/share/examples/wireplumber/10-wireplumber.conf", "/usr/share/examples/pipewire/20-pipewire-pulse.conf"):
        if os.path.exists(f):
            sh(["sudo", "ln", "-sf", f, "/etc/pipewire/pipewire.conf.d/"])
    for f in ("50-pipewire.conf", "99-pipewire-default.conf"):
        if os.path.exists(f"/usr/share/alsa/alsa.conf.d/{f}"):
            sh(["sudo", "ln", "-sf", f"/usr/share/alsa/alsa.conf.d/{f}", "/etc/alsa/conf.d/"])
    note("pipewire: wireplumber + pulse config linked")
    groups = ["video", "input", "audio"]
    if app.on("extras"):
        # ddcutil (monitor brightness) talks to /dev/i2c-*
        if run(["getent", "group", "i2c"]).returncode:
            sh(["sudo", "groupadd", "-r", "i2c"])
        sh(["sh", "-c", "echo i2c-dev | sudo tee /etc/modules-load.d/i2c-dev.conf >/dev/null"])
        groups.append("i2c")
    have = [g for g in groups if not run(["getent", "group", g]).returncode]
    if have:
        sh(["sudo", "usermod", "-aG", ",".join(have), os.environ.get("USER", "")])
        note("groups: " + " ".join(have) + " (log out and in)")


PROFILE_LINE = 'export PATH="$HOME/.local/bin:$PATH"  # saltator'
FISH_PATH = f"{CONF}/fish/conf.d/saltator-path.fish"


def copy_tree(src, dst):
    for root, dirs, files in os.walk(src):
        dirs[:] = [d for d in dirs if d != "__pycache__"]
        rel = os.path.relpath(root, src)
        os.makedirs(os.path.join(dst, rel), exist_ok=True)
        for f in files:
            shutil.copy2(os.path.join(root, f), os.path.join(dst, rel, f))


def add_line_once(path, line, top=False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    old = open(path).read() if os.path.exists(path) else ""
    if line in old.splitlines():
        return
    new = line + "\n" + old if top else old.rstrip("\n") + ("\n\n" if old else "") + line + "\n"
    with open(path, "w") as f:
        f.write(new)


def remove_line(path, line):
    if os.path.exists(path):
        keep = [l for l in open(path).read().splitlines() if l != line]
        with open(path, "w") as f:
            f.write("\n".join(keep) + ("\n" if keep else ""))


FOOT_INC = "include=~/.config/foot/saltator.ini"
FF = f"{CONF}/fastfetch"


def setup_fastfetch():
    """config.jsonc -> saltator.jsonc (gen.py rewrites that one on every theme); yours is kept aside"""
    os.makedirs(FF, exist_ok=True)
    cur = f"{FF}/config.jsonc"
    if os.path.islink(cur) and os.readlink(cur) == "saltator.jsonc":
        return
    if os.path.exists(cur) and not os.path.exists(f"{FF}/config.pre-saltator.jsonc"):
        shutil.move(cur, f"{FF}/config.pre-saltator.jsonc")
        note("your fastfetch config: ~/.config/fastfetch/config.pre-saltator.jsonc")
    elif os.path.lexists(cur):
        os.remove(cur)
    os.symlink("saltator.jsonc", cur)
    note("fastfetch: ~/.config/fastfetch/config.jsonc -> saltator.jsonc")


def remove_fastfetch():
    cur = f"{FF}/config.jsonc"
    if os.path.islink(cur) and os.readlink(cur) == "saltator.jsonc":
        os.remove(cur)
        if os.path.exists(f"{FF}/config.pre-saltator.jsonc"):
            shutil.move(f"{FF}/config.pre-saltator.jsonc", cur)
            note("fastfetch: your old config.jsonc is back")
    for f in ("saltator.jsonc", "saltator-logo.txt"):
        if os.path.exists(f"{FF}/{f}"):
            os.remove(f"{FF}/{f}")
KITTY_INC = "include saltator.conf"

# (shipped file, where it goes, where yours is kept, a line only saltator's version has)
TERM_FILES = [("foot.ini", f"{CONF}/foot/foot.ini", f"{CONF}/foot/foot.pre-saltator.ini", "foot, saltator's way"),
              ("starship.toml", f"{CONF}/starship.toml", f"{CONF}/starship.pre-saltator.toml", ">>> saltator palette >>>")]
FISH_CONF = f"{CONF}/fish/conf.d/saltator.fish"


def install_terminal(app):
    say("Terminal")
    for name, dst, kept, mark in TERM_FILES:
        cur = open(dst).read() if os.path.exists(dst) else ""
        if mark in cur:
            continue                       # already saltator's (with your edits): an update leaves it
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        if cur and not os.path.exists(kept):
            shutil.move(dst, kept)
            note(f"your {name}: {kept.replace(HOME, '~')}")
        shutil.copy2(f"{REPO}/config/terminal/{name}", dst)
    os.makedirs(os.path.dirname(FISH_CONF), exist_ok=True)
    shutil.copy2(f"{REPO}/config/terminal/saltator.fish", FISH_CONF)
    note("foot.ini, starship.toml, fish conf.d/saltator.fish")
    fish = shutil.which("fish")
    if app.opt("terminal").value == 0 and fish:
        try:
            import pwd
            shell = pwd.getpwuid(os.getuid()).pw_shell
        except (KeyError, ImportError):
            shell = ""
        if os.path.basename(shell) != "fish":
            if fish not in open("/etc/shells").read().split():
                sh(["sudo", "sh", "-c", f"echo {fish} >> /etc/shells"])
            user = os.environ.get("USER") or pwd.getpwuid(os.getuid()).pw_name
            if sh(["sudo", "chsh", "-s", fish, user]):
                note("fish is your login shell from your next login")
            else:
                note(f"couldn't change your shell; `chsh -s {fish}` does it", B)


def remove_terminal():
    for name, dst, kept, mark in TERM_FILES:
        if os.path.exists(dst) and mark in open(dst).read():
            os.remove(dst)
            if os.path.exists(kept):
                shutil.move(kept, dst)
                note(f"your {name} is back")
    for p in (FISH_CONF, f"{CONF}/fish/conf.d/saltator-colors.fish"):
        if os.path.exists(p):
            os.remove(p)
    if os.path.basename(os.environ.get("SHELL", "")) == "fish":
        note("your login shell is still fish; `chsh -s /bin/bash` switches back")


# yours in ~/.config/saltator: kept through reinstall, saved to ~/.local/share/saltator on uninstall
USER_FILES = ("settings.json", "keys.json")
# yours in ~/.local/state/saltator: trophies, launcher history, the wallpaper and its colors
USER_STATE = ("achievements.json", "launcher.json", "source", "source.color", "hue", "style", "night", "agenda.json")


def install_files(app, clean):
    say("Files")
    backup("before-install")
    dst = f"{CONF}/saltator"
    if clean and os.path.isdir(dst):
        keep = {n: open(f"{dst}/{n}").read() for n in USER_FILES if os.path.exists(f"{dst}/{n}")}
        shutil.rmtree(dst)
        os.makedirs(dst)
        for n, t in keep.items():
            open(f"{dst}/{n}", "w").write(t)
    copy_tree(f"{REPO}/config/saltator", dst)
    # back after an uninstall: what it saved comes back
    back = [n for n in USER_FILES if not os.path.exists(f"{dst}/{n}") and os.path.exists(f"{DATA}/{n}")]
    for n in back:
        shutil.copy2(f"{DATA}/{n}", f"{dst}/{n}")
    os.makedirs(STATE, exist_ok=True)
    for n in USER_STATE:
        if not os.path.exists(f"{STATE}/{n}") and os.path.exists(f"{DATA}/state/{n}"):
            shutil.copy2(f"{DATA}/state/{n}", f"{STATE}/{n}")
            back.append(n)
    if back:
        note("your settings, keybinds, achievements and wallpaper from before the uninstall are back")
    with open(f"{dst}/.version", "w") as f:
        f.write(f"{app.ver} {app.hash}\n")
    note("~/.config/saltator")
    # the shell speaks the installer's language (settings > About > Language changes it later)
    sp = f"{dst}/settings.json"
    try:
        st = json.load(open(sp)) if os.path.exists(sp) else {}
        if LANG == "ru" and st.get("lang") in (None, "auto"):
            st["lang"] = "ru"
            with open(sp, "w") as f:
                f.write(json.dumps(st, indent=2) + "\n")
            note("shell language: Russian")
    except (OSError, ValueError):
        pass
    os.makedirs(BIN, exist_ok=True)
    for b in ("saltator", "saltator-hypr", "saltator-wm"):
        shutil.copy2(f"{REPO}/bin/{b}", f"{BIN}/{b}")
        os.chmod(f"{BIN}/{b}", 0o755)
    note("~/.local/bin/saltator, saltator-hypr, saltator-wm")
    # compositors started by systemd / sddm don't read your shell's PATH
    envd = f"{CONF}/environment.d/50-saltator.conf"
    os.makedirs(os.path.dirname(envd), exist_ok=True)
    with open(envd, "w") as f:
        f.write("# saltator: ~/.local/bin on PATH for the compositor and everything it starts\nPATH=$HOME/.local/bin:$PATH\n")
    if DISTRO == "void":
        # no systemd to read environment.d: start-umbriel goes through your login shell's profile instead
        for rc in (f"{HOME}/.profile", f"{HOME}/.bash_profile"):
            if rc.endswith(".profile") or os.path.exists(rc):
                add_line_once(rc, PROFILE_LINE)
        if shutil.which("fish"):
            os.makedirs(os.path.dirname(FISH_PATH), exist_ok=True)
            open(FISH_PATH, "w").write("fish_add_path -g ~/.local/bin  # saltator\n")
        note("~/.local/bin on PATH in ~/.profile" + (" and fish" if shutil.which("fish") else ""))
    # app configs the theme writes into
    os.makedirs(f"{CONF}/foot", exist_ok=True)
    add_line_once(f"{CONF}/foot/foot.ini", FOOT_INC, top=True)
    if os.path.isdir(f"{CONF}/kitty"):
        add_line_once(f"{CONF}/kitty/kitty.conf", KITTY_INC)
    if app.on("extras"):
        cava = f"{CONF}/cava/config"
        if not os.path.exists(cava):
            os.makedirs(os.path.dirname(cava), exist_ok=True)
            open(cava, "w").write("[color]\ntheme = 'saltator'\n")
        os.makedirs(f"{CONF}/spotify-player", exist_ok=True)
        setup_fastfetch()


def install_compositors(app):
    say("Compositor")
    comps = app.comps()
    replace = app.on("config")
    if "umbriel" in comps:
        u = f"{CONF}/umbriel"
        os.makedirs(u, exist_ok=True)
        old = umbriel_old_config(u)
        shutil.copy2(f"{REPO}/config/umbriel/config.saltator.toml", f"{u}/config.saltator.toml")
        if old:
            umbriel_carry_over(u, old)
        umbriel_workspace_syntax(f"{u}/config.saltator.toml")
        # settings > Fun > upside down: screen effects the config includes
        shutil.copy2(f"{REPO}/config/umbriel/saltator-fun.toml", f"{u}/saltator-fun.toml")
        copy_tree(f"{REPO}/config/umbriel/effects/saltator-flip", f"{u}/effects/saltator-flip")
        if replace:
            cur = f"{u}/config.toml"
            if os.path.exists(cur) and not os.path.exists(f"{u}/config.pre-saltator.toml") \
                    and '"saltator session"' not in open(cur).read():
                shutil.copy2(cur, f"{u}/config.pre-saltator.toml")
                note("your Umbriel config: ~/.config/umbriel/config.pre-saltator.toml")
            shutil.copy2(f"{u}/config.saltator.toml", cur)
            note("Umbriel: ~/.config/umbriel/config.toml")
        else:
            note("Umbriel: kept your config.toml; saltator's is config.saltator.toml (autostart `saltator session`)")
        # keybinds / mouse / keyboard changed in saltator's settings survive the fresh config
        if os.path.exists(f"{CONF}/saltator/keys.json"):
            sh(["python3", "-I", f"{CONF}/saltator/binds.py", "apply"])
            note("your keybind and mouse changes from settings are back")
    for c in ("niri", "sway"):
        if c in comps:
            install_simple_comp(c, replace)
    if "hyprland" in comps:
        h = f"{CONF}/hypr"
        if replace:
            if os.path.isdir(h) and not os.path.exists(f"{h}/.saltator"):
                old = f"{CONF}/hypr.pre-saltator"
                if not os.path.exists(old):
                    shutil.move(h, old)
                    note("your Hyprland config: ~/.config/hypr.pre-saltator")
            mon = f"{h}/config/monitors.lua"
            mine = open(mon).read() if os.path.exists(f"{h}/.saltator") and os.path.exists(mon) else \
                open(f"{DATA}/hypr-monitors.lua").read() if os.path.exists(f"{DATA}/hypr-monitors.lua") else None
            copy_tree(f"{REPO}/config/hypr", h)
            if mine is not None:
                open(mon, "w").write(mine)
                note("Hyprland: kept your monitors.lua")
            open(f"{h}/.saltator", "w").write("installed by saltator\n")
            note("Hyprland: ~/.config/hypr")
        else:
            copy_tree(f"{REPO}/config/hypr", f"{CONF}/saltator/hypr-example")
            note("Hyprland: kept your config; saltator's is in ~/.config/saltator/hypr-example", B)


# niri / sway: main config, its saltator copy, the user's own part; and how a monitor is set in it
SIMPLE_COMP = {
    "niri": ("config.kdl", "config.saltator.kdl", "saltator-local.kdl"),
    "sway": ("config", "config.saltator", "saltator-local"),
}


def top_level_blocks(text, name):
    """niri KDL / sway: the top-level `name ...` statements (one line, or a { } block) in text"""
    out, lines, i = [], text.split("\n"), 0
    while i < len(lines):
        ln = lines[i]
        if re.match(rf"^{name}\b", ln):
            block, depth = [ln], ln.count("{") - ln.count("}")
            while depth > 0 and i + 1 < len(lines):
                i += 1
                block.append(lines[i])
                depth += lines[i].count("{") - lines[i].count("}")
            out.append("\n".join(block))
        i += 1
    return out


def with_includes(path, seen=None):
    """a niri / sway config's text with the files it includes after it (followed down, each file once)"""
    import glob
    seen = seen if seen is not None else set()
    path = os.path.realpath(path)
    if path in seen or not os.path.isfile(path):
        return ""
    seen.add(path)
    text = open(path, errors="replace").read()
    out = [text]
    for m in re.finditer(r'^include(?:\s+optional=\w+)?\s+"?([^"\n]+?)"?\s*$', text, re.M):
        inc = os.path.expandvars(os.path.expanduser(m.group(1).strip()))
        inc = inc if os.path.isabs(inc) else os.path.join(os.path.dirname(path), inc)
        for f in sorted(glob.glob(inc)):
            out.append(with_includes(f, seen))
    return "\n".join(out)


def saltator_configured(c):
    """does c's config come from saltator already?"""
    if c == "hyprland":
        return os.path.exists(f"{CONF}/hypr/.saltator")
    if c in SIMPLE_COMP:
        f = f"{CONF}/{c}/{SIMPLE_COMP[c][0]}"
        return os.path.exists(f) and "saltator session" in open(f, errors="replace").read()
    return False


def install_simple_comp(c, replace):
    """niri or sway: saltator's config (yours saved first), with your monitors in saltator-local"""
    d = f"{CONF}/{c}"
    main, mine, local = SIMPLE_COMP[c]
    os.makedirs(d, exist_ok=True)
    cur = f"{d}/{main}"
    old = open(cur).read() if os.path.exists(cur) else ""
    shutil.copy2(f"{REPO}/config/{c}/{main}", f"{d}/{mine}")
    if not os.path.exists(f"{d}/{local}"):
        if os.path.exists(f"{DATA}/{c}-{local}"):
            shutil.copy2(f"{DATA}/{c}-{local}", f"{d}/{local}")
            note(f"{COMP_NAME[c]}: your ~/.config/{c}/{local} is back")
        else:
            outs = top_level_blocks(with_includes(cur), "output") if old and "saltator session" not in old else []
            com = "//" if c == "niri" else "#"
            with open(f"{d}/{local}", "w") as f:
                f.write(f"{com} yours: monitors, input, window rules. saltator's installer never overwrites this file;\n"
                        f"{com} {main} includes it last, so what you set here wins\n\n" + "\n\n".join(outs) + ("\n" if outs else ""))
            if outs:
                note(f"{COMP_NAME[c]}: your monitors moved to ~/.config/{c}/{local}")
    if not replace:
        note(f"{COMP_NAME[c]}: kept your {main}; saltator's is {mine} (autostart `saltator session`)", B)
        return
    if old and "saltator session" not in old and not os.path.exists(f"{d}/{main}.pre-saltator"):
        shutil.copy2(cur, f"{d}/{main}.pre-saltator")
        note(f"your {COMP_NAME[c]} config: ~/.config/{c}/{main}.pre-saltator")
    shutil.copy2(f"{d}/{mine}", cur)
    note(f"{COMP_NAME[c]}: ~/.config/{c}/{main}")


def remove_simple_comp(c, keep_settings):
    d = f"{CONF}/{c}"
    main, mine, local = SIMPLE_COMP[c]
    if keep_settings and os.path.exists(f"{d}/{local}"):
        os.makedirs(DATA, exist_ok=True)
        shutil.copy2(f"{d}/{local}", f"{DATA}/{c}-{local}")
    if os.path.exists(f"{d}/{main}.pre-saltator"):
        shutil.move(f"{d}/{main}.pre-saltator", f"{d}/{main}")
        note(f"{COMP_NAME[c]}: your old {main} is back")
    elif os.path.exists(f"{d}/{main}") and "saltator session" in open(f"{d}/{main}").read():
        os.remove(f"{d}/{main}")
    colors = "saltator-colors.kdl" if c == "niri" else "saltator-colors"
    for f in (mine, colors):
        if os.path.exists(f"{d}/{f}"):
            os.remove(f"{d}/{f}")


def umbriel_old_config(u):
    """text of the saltator Umbriel config this install replaces (the live one first), "" if none"""
    for f in (f"{u}/config.toml", f"{u}/config.saltator.toml", f"{DATA}/umbriel-config.toml"):
        if os.path.exists(f):
            t = open(f).read()
            if '"saltator session"' in t:
                return t
    return ""


# tables / rule lists of yours that live in saltator-local.toml (the template has only comments for them)
LOCAL_HEADS = re.compile(r"^\[(output\.[^\]]+|input\.(mouse|touchpad|tablet)|\[(window_rule|layer_rule|security_context_rule|workspace)\])\]\s*$")


def umbriel_carry_over(u, old):
    """what the old config had of yours survives the fresh one: monitors, mouse, window / security rules go to
    saltator-local.toml (included last, never overwritten), extra autostart lines into the new config,
    hand-edited keybinds into keys.json (binds.py adopt; the apply below puts them in)"""
    fresh_path = f"{u}/config.saltator.toml"
    fresh = open(fresh_path).read()
    local = f"{u}/saltator-local.toml"
    if not os.path.exists(local):
        blocks, cur = [], None
        lines = old.split("\n")
        for i, ln in enumerate(lines):
            if ln.startswith("["):
                if cur:
                    blocks.append(cur)
                cur = None
                if LOCAL_HEADS.match(ln.strip()):
                    # the comment lines right above belong to it
                    j = i
                    while j > 0 and lines[j - 1].startswith("#"):
                        j -= 1
                    cur = lines[j:i + 1]
            elif cur is not None:
                cur.append(ln)
        if cur:
            blocks.append(cur)
        keep = []
        for b in blocks:
            # comments / blank lines at the end belong to whatever comes next
            while b and (not b[-1].strip() or b[-1].startswith("#")):
                b.pop()
            head = next(i for i, ln in enumerate(b) if ln.startswith("["))
            body = "\n".join(b[head:]).strip()
            # a table / rule the template already has isn't yours
            if body and body not in fresh:
                keep.append("\n".join(b).strip())
        if keep:
            with open(local, "w") as f:
                f.write("# yours: monitors, mouse, window and security rules. saltator's installer never overwrites\n"
                        "# this file; config.saltator.toml includes it (its own settings win where both set one)\n\n"
                        + "\n\n".join(keep) + "\n")
            note("your monitors / rules: ~/.config/umbriel/saltator-local.toml")
    try:
        was = tomllib.loads(old).get("general", {}).get("autostart", [])
        now = tomllib.loads(fresh).get("general", {}).get("autostart", [])
    except tomllib.TOMLDecodeError:
        was, now = [], []
    extra = [a for a in was if a not in now]
    if extra and '  "saltator session",' in fresh:
        fresh = fresh.replace('  "saltator session",', "".join(f"  {json.dumps(a)},\n" for a in extra) + '  "saltator session",', 1)
        open(fresh_path, "w").write(fresh)
        note("kept your autostart: " + ", ".join(os.path.basename(a.split()[0]) for a in extra))
    tmp = f"{u}/.config.old.toml"
    open(tmp, "w").write(old)
    sh(["python3", "-I", f"{CONF}/saltator/binds.py", "adopt", tmp])
    os.remove(tmp)


def umbriel_workspace_syntax(path):
    """newer Umbriel reads `workspace-switch 1` as a workspace NAMED "1" (so the keys do nothing):
    numbers need --index there. Older builds don't know --index. Match the installed one."""
    exe = shutil.which("umbriel")
    if not exe:
        return
    try:
        with open(exe, "rb") as f:
            new = b"--index <1-64>" in f.read()
    except OSError:
        return
    if not new:
        return
    s = open(path).read()
    s2 = re.sub(r'"(workspace-switch|window-move-to-workspace) (\d+)"', r'"\1 --index \2"', s)
    if s2 != s:
        open(path, "w").write(s2)
        note("Umbriel: workspace keys use --index (newer Umbriel)")


def install_font():
    say("Font")
    if run(["fc-list", "CozetteVector"]).stdout.strip():
        note("Cozette is already installed")
    else:
        os.makedirs(FONTS, exist_ok=True)
        try:
            rel = json.load(urllib.request.urlopen(
                "https://api.github.com/repos/the-moonwitch/Cozette/releases/latest", timeout=20))
            for a in rel["assets"]:
                if a["name"] in ("CozetteVector.ttf", "CozetteVectorBold.ttf"):
                    note(f"downloading {a['name']}")
                    urllib.request.urlretrieve(a["browser_download_url"], f"{FONTS}/{a['name']}")
        except Exception as e:
            note(f"couldn't download Cozette ({e}); the shell falls back to another font", B)
    conf = f"{REPO}/config/60-cozette-bold.conf"
    if os.path.exists(conf):
        os.makedirs(f"{CONF}/fontconfig/conf.d", exist_ok=True)
        shutil.copy2(conf, f"{CONF}/fontconfig/conf.d/60-cozette-bold.conf")
    sh(["fc-cache", "-f"], stdout=subprocess.DEVNULL)


CURSOR_TAG = "v2.0.0"   # github.com/catppuccin/cursors release
CURSOR_COLORS = ("rosewater", "flamingo", "pink", "mauve", "red", "maroon", "peach", "yellow", "green",
                 "teal", "sky", "sapphire", "blue", "lavender", "light", "dark")
ICONS = f"{HOME}/.local/share/icons"
CURSOR_DEFAULT = f"{HOME}/.icons/default/index.theme"
CURSOR_MARK = "# saltator: gen.py points Inherits at the Frappé cursor nearest the colors"


def unzip_theme(path, dest, name):
    """a cursor zip, symlinks kept (zipfile writes them as text files): ~150 cursor names are links"""
    import stat
    import zipfile
    root = os.path.realpath(dest)
    with zipfile.ZipFile(path) as z:
        for i in z.infolist():
            out = os.path.realpath(os.path.join(dest, i.filename))
            if not out.startswith(f"{root}/{name}"):
                continue   # only the theme's own folder
            if i.is_dir():
                os.makedirs(out, exist_ok=True)
            elif stat.S_ISLNK(i.external_attr >> 16):
                target = z.read(i).decode()
                if os.path.isabs(target) or not os.path.realpath(
                        os.path.join(os.path.dirname(out), target)).startswith(f"{root}/{name}"):
                    continue
                os.makedirs(os.path.dirname(out), exist_ok=True)
                if os.path.lexists(out):
                    os.remove(out)
                os.symlink(target, out)
            else:
                os.makedirs(os.path.dirname(out), exist_ok=True)
                with z.open(i) as src, open(out, "wb") as f:
                    shutil.copyfileobj(src, f)


def install_cursor():
    say("Cursor")
    have = {n for d in (ICONS, f"{HOME}/.icons", "/usr/share/icons") if os.path.isdir(d) for n in os.listdir(d)}
    get = [c for c in CURSOR_COLORS if f"catppuccin-frappe-{c}-cursors" not in have]
    if get:
        note(f"downloading {len(get)} Catppuccin Frappé cursors (~1.3 MB each)")
        os.makedirs(ICONS, exist_ok=True)
        base = f"https://github.com/catppuccin/cursors/releases/download/{CURSOR_TAG}"
        tmp = f"{BUILD}/cursors"
        os.makedirs(tmp, exist_ok=True)
        for c in get:
            name = f"catppuccin-frappe-{c}-cursors"
            try:
                urllib.request.urlretrieve(f"{base}/{name}.zip", f"{tmp}/{name}.zip")
                unzip_theme(f"{tmp}/{name}.zip", ICONS, name)
            except Exception as e:
                note(f"couldn't get {name} ({e})", B)
        shutil.rmtree(tmp, ignore_errors=True)
    else:
        note("Catppuccin Frappé cursors are already installed")
    # XCURSOR_THEME=default reads ~/.icons/default: saltator owns that file from now on (gen.py recolors it)
    os.makedirs(os.path.dirname(CURSOR_DEFAULT), exist_ok=True)
    cur = open(CURSOR_DEFAULT).read() if os.path.exists(CURSOR_DEFAULT) else ""
    if cur and CURSOR_MARK not in cur and not os.path.exists(CURSOR_DEFAULT + ".pre-saltator"):
        shutil.copy2(CURSOR_DEFAULT, CURSOR_DEFAULT + ".pre-saltator")
        note("your cursor setting: ~/.icons/default/index.theme.pre-saltator")
    if CURSOR_MARK not in cur:
        with open(CURSOR_DEFAULT, "w") as f:
            f.write(f"{CURSOR_MARK}\n[Icon Theme]\nName=Default\nComment=Default Cursor Theme\n"
                    "Inherits=catppuccin-frappe-lavender-cursors\n")
    note("the cursor follows the colors from the next theme change")


def remove_cursor():
    """the cursors stay in ~/.local/share/icons (other themes may use them); the setting goes back"""
    if not os.path.exists(CURSOR_DEFAULT) or CURSOR_MARK not in open(CURSOR_DEFAULT).read():
        return
    if os.path.exists(CURSOR_DEFAULT + ".pre-saltator"):
        shutil.move(CURSOR_DEFAULT + ".pre-saltator", CURSOR_DEFAULT)
        note("cursor: your old ~/.icons/default/index.theme is back")
    else:
        os.remove(CURSOR_DEFAULT)


BATTERY_RULE = "/etc/udev/rules.d/70-saltator-batteries.rules"


def install_battery_rule():
    """lets the battery widget ask MCHOSE mice / headsets and 2.4G keyboard dongles (hidbattery.py)"""
    src = f"{CONF}/saltator/70-saltator-batteries.rules"
    if not os.path.exists(src):
        return
    if os.path.exists(BATTERY_RULE) and open(BATTERY_RULE).read() == open(src).read():
        return
    say("Battery access")
    if sh(["sudo", "install", "-m", "644", src, BATTERY_RULE]):
        sh(["sudo", "udevadm", "control", "--reload"])
        sh(["sudo", "udevadm", "trigger", "--subsystem-match=hidraw", "--action=change"])
        note("wireless mice / headsets / keyboards can report their battery to the bar")


def screen_size():
    for line in run(["sh", "-c", "cat /sys/class/drm/*/modes 2>/dev/null | head -1"]).stdout.splitlines():
        m = re.match(r"(\d+)x(\d+)", line)
        if m:
            return max(1920, int(m.group(1))), max(1080, int(m.group(2)))
    return 2560, 1440


def ours(name):
    return name.startswith(("saltator-", "classic-", "coast-"))


def install_coast():
    """the author's own photos, shipped in the repo (installer/coast), copied as they are"""
    src = f"{REPO}/installer/coast"
    for f in sorted(os.listdir(src)) if os.path.isdir(src) else []:
        if f.endswith(".jpg") and not os.path.exists(f"{WALLS}/{f}"):
            shutil.copy(f"{src}/{f}", f"{WALLS}/{f}")


def move_old_walls():
    """0.1.0 put the packs in Wallpapers/saltator(/classics), where the picker never looked"""
    if not os.path.isdir(OLD_WALLS):
        return
    moved = 0
    for root, _, files in os.walk(OLD_WALLS):
        for f in files:
            src = os.path.join(root, f)
            name = f if root == OLD_WALLS else ("classic-" + f if f.endswith(".jpg") else "saltator-classics-" + f)
            if f == "CREDITS.md":
                name = "saltator-classics-CREDITS.md"
            if not os.path.exists(f"{WALLS}/{name}"):
                shutil.move(src, f"{WALLS}/{name}")
                moved += 1
    shutil.rmtree(OLD_WALLS, ignore_errors=True)
    if moved:
        note(f"moved {moved} files from ~/Pictures/Wallpapers/saltator up to ~/Pictures/Wallpapers")


def install_walls(app):
    say("Wallpapers")
    os.makedirs(WALLS, exist_ok=True)
    move_old_walls()
    w, h = screen_size()
    which = app.opt("walls").value          # 0 all, 1 generated, 2 classics, 3 coast
    if which in (0, 1):
        sh([sys.executable, "-I", f"{REPO}/installer/walls.py", WALLS, str(w), str(h)], stdout=subprocess.DEVNULL)
    if which in (0, 2):
        install_classics(w)
    if which in (0, 3):
        install_coast()
    n = sum(1 for f in os.listdir(WALLS) if ours(f) and not f.endswith(".md"))
    note(f"{n} saltator wallpapers in ~/Pictures/Wallpapers")


UA = {"User-Agent": "saltator-installer (https://github.com/ignatiliya1/saltator)"}


def install_classics(width):
    """public-domain paintings + NASA photos, fetched from Wikimedia Commons at screen width.
    The license is checked again at download time: anything not public domain / CC0 is skipped."""
    out = WALLS
    os.makedirs(out, exist_ok=True)
    items = json.load(open(f"{REPO}/installer/classics.json"))
    credits = ["# saltator classics", "", "Public-domain pictures from Wikimedia Commons.", ""]
    for i, it in enumerate(items, 1):
        dst = f"{out}/classic-{i:02d}-{it['name']}.jpg"
        page = "https://commons.wikimedia.org/wiki/" + urllib.parse.quote(it["file"].replace(" ", "_"))
        if not os.path.exists(dst):
            try:
                q = urllib.parse.urlencode({"action": "query", "format": "json", "prop": "imageinfo",
                                            "iiprop": "url|extmetadata", "iiurlwidth": width, "titles": it["file"]})
                req = urllib.request.Request("https://commons.wikimedia.org/w/api.php?" + q, headers=UA)
                pg = next(iter(json.load(urllib.request.urlopen(req, timeout=20))["query"]["pages"].values()))
                ii = pg["imageinfo"][0]
                lic = ii.get("extmetadata", {}).get("LicenseShortName", {}).get("value", "")
                if lic not in ("Public domain", "CC0"):
                    note(f"skipped {it['title']}: license is now {lic or 'unknown'}", B)
                    continue
                url = ii.get("thumburl") or ii["url"]
                with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r, open(dst + ".part", "wb") as f:
                    shutil.copyfileobj(r, f)
                os.replace(dst + ".part", dst)
                note(f"{it['title']}, {it['artist']}")
                time.sleep(0.3)    # be gentle with Commons
            except Exception as e:
                note(f"couldn't get {it['title']}: {e}", B)
                continue
        credits.append(f"- **{it['title']}** ({it['year']}), {it['artist']}. Public domain. {page}")
    with open(f"{out}/saltator-classics-CREDITS.md", "w") as f:
        f.write("\n".join(credits) + "\n")


def first_theme():
    say("Colors")
    src = open(f"{STATE}/source").read().strip() if os.path.exists(f"{STATE}/source") else ""
    if not src or not os.path.exists(src):
        cands = sorted(f"{WALLS}/{f}" for f in os.listdir(WALLS) if ours(f) and f.endswith((".png", ".jpg"))) \
            if os.path.isdir(WALLS) else []
        pick = [c for c in cands if "ridges" in c or "great-wave" in c]
        src = (pick or cands or [""])[0]
    if not src:
        note("no wallpaper yet: run `saltator theme <image>` later", B)
        return
    env = dict(os.environ, PATH=f"{BIN}:{os.environ.get('PATH', '')}")
    sh([f"{BIN}/saltator", "theme", src], env=env, stderr=subprocess.DEVNULL)


def install_sddm():
    say("Login screen")
    if not shutil.which("sddm"):
        note("sddm isn't installed, skipped", B)
        return
    sh([f"{CONF}/saltator/sddm/sync", "install"])
    if DISTRO == "void":
        if not sv_enabled("sddm"):
            other = [s for s in DM_SERVICES if sv_enabled(s)]
            # enabling it starts it at once and takes over the screen: leave that to you
            note("sddm isn't your login screen yet: " + (f"sudo rm /var/service/{other[0]} && " if other else "")
                 + "sudo ln -s /etc/sv/sddm /var/service/  (starts it right away)", B)
    elif run(["systemctl", "is-enabled", "sddm"]).stdout.strip() != "enabled":
        note("sddm isn't your display manager yet: sudo systemctl enable sddm (after disabling the current one)", B)


def do_install(app, clean=False):
    t0 = time.time()
    install_packages(app)
    if DISTRO == "void":
        void_setup(app)
    if app.opt("terminal").value in (0, 1):
        install_terminal(app)
    install_files(app, clean)
    install_compositors(app)
    if app.on("font"):
        install_font()
    if app.on("cursor"):
        install_cursor()
    if app.opt("walls").value != 4:
        install_walls(app)
    first_theme()
    if app.on("sddm"):
        install_sddm()
    install_battery_rule()
    app.refresh()
    print()
    say(f"Done in {time.time() - t0:.0f}s", GREEN)
    comp = " or ".join(COMP_NAME[c] for c in app.comps())
    if DISTRO == "void":
        note("reboot once (services, groups), then pick Umbriel in your login screen or run start-umbriel on a tty")
    elif os.environ.get("WAYLAND_DISPLAY"):
        note("in a running session: `saltator on` switches to it now (or log out and back in)")
    note(f"log in to {comp}: saltator starts with it.  Keys: Super+R launcher, Super+S panel, Super+, settings")
    return True


def offer_reboot():
    """after an install: new groups, services and the login session only take effect after a reboot"""
    print()
    if not confirm("Reboot now? Groups, services and the login session take effect after it"):
        note("ok, reboot when you're ready")
        return
    for cmd in (["loginctl", "reboot"], ["systemctl", "reboot"], ["sudo", "reboot"]):
        if shutil.which(cmd[0]) and sh(cmd, stderr=subprocess.DEVNULL):
            return
    note("couldn't reboot from here: run `sudo reboot`", B)


def stop_shell():
    for qml in (f"{CONF}/saltator/bar/shell.qml",):
        out = run(["quickshell", "list", "-p", qml]).stdout if shutil.which("quickshell") else ""
        for pid in re.findall(r"Process ID:\s*(\d+)", out):
            try:
                os.kill(int(pid), signal.SIGTERM)
            except OSError:
                pass


def do_uninstall(app, keep_settings=True):
    say("Uninstall")
    backup("before-uninstall")
    stop_shell()
    u = f"{CONF}/umbriel"
    old = umbriel_old_config(u) if os.path.isdir(u) else ""
    if old and keep_settings:
        # monitors, rules, autostart and keybinds in it come back with the next install
        os.makedirs(DATA, exist_ok=True)
        open(f"{DATA}/umbriel-config.toml", "w").write(old)
    if os.path.exists(f"{u}/config.pre-saltator.toml"):
        shutil.move(f"{u}/config.pre-saltator.toml", f"{u}/config.toml")
        note("Umbriel: your old config.toml is back")
    elif os.path.exists(f"{u}/config.toml") and '"saltator session"' in open(f"{u}/config.toml").read():
        os.remove(f"{u}/config.toml")   # there was none before saltator
    for f in ("config.saltator.toml", "saltator-colors.toml", "saltator-fun.toml"):
        if os.path.exists(f"{u}/{f}"):
            os.remove(f"{u}/{f}")
    shutil.rmtree(f"{u}/effects/saltator-flip", ignore_errors=True)
    for c in SIMPLE_COMP:
        remove_simple_comp(c, keep_settings)
    h = f"{CONF}/hypr"
    if os.path.exists(f"{h}/.saltator"):
        if keep_settings and os.path.exists(f"{h}/config/monitors.lua"):
            os.makedirs(DATA, exist_ok=True)
            shutil.copy2(f"{h}/config/monitors.lua", f"{DATA}/hypr-monitors.lua")
        shutil.rmtree(h)
        if os.path.isdir(f"{CONF}/hypr.pre-saltator"):
            shutil.move(f"{CONF}/hypr.pre-saltator", h)
            note("Hyprland: your old ~/.config/hypr is back")
    if os.path.isdir("/usr/share/sddm/themes/saltator") and os.path.exists(f"{CONF}/saltator/sddm/sync"):
        sh([f"{CONF}/saltator/sddm/sync", "uninstall"])
    for p in (f"{BIN}/saltator", f"{BIN}/saltator-hypr", f"{BIN}/saltator-wm", f"{CONF}/environment.d/50-saltator.conf",
              f"{CONF}/kitty/saltator.conf", f"{CONF}/foot/saltator.ini", f"{CONF}/hypr/config/saltator-colors.lua",
              f"{CONF}/cava/themes/saltator", f"{CONF}/cava/themes/saltator-blocks", f"{CONF}/cava/themes/saltator-bands",
              f"{CONF}/vesktop/themes/saltator-colors.theme.css"):
        if os.path.exists(p):
            os.remove(p)
    # colors apps.py wrote for ski, at serpantinum's path (serpantinum's own file stays)
    ski = f"{HOME}/.local/state/serpantinum/qs_colors.json"
    if os.path.exists(ski) and not os.path.isdir(f"{HOME}/.local/share/serpantinum"):
        os.remove(ski)
        if not os.listdir(os.path.dirname(ski)):
            os.rmdir(os.path.dirname(ski))
    remove_terminal()      # first: a foot.ini that comes back can still carry the include below
    remove_line(f"{CONF}/foot/foot.ini", FOOT_INC)
    remove_cursor()
    remove_fastfetch()
    if os.path.exists(BATTERY_RULE):
        sh(["sudo", "rm", "-f", BATTERY_RULE])
    for rc in (f"{HOME}/.profile", f"{HOME}/.bash_profile"):
        remove_line(rc, PROFILE_LINE)
    if os.path.exists(FISH_PATH):
        os.remove(FISH_PATH)
    remove_line(f"{CONF}/kitty/kitty.conf", KITTY_INC)
    if keep_settings:
        saved = [n for n in USER_FILES if os.path.exists(f"{CONF}/saltator/{n}")]
        os.makedirs(DATA, exist_ok=True)
        for n in saved:
            shutil.copy2(f"{CONF}/saltator/{n}", f"{DATA}/{n}")
        os.makedirs(f"{DATA}/state", exist_ok=True)
        for n in USER_STATE:
            if os.path.exists(f"{STATE}/{n}"):
                shutil.copy2(f"{STATE}/{n}", f"{DATA}/state/{n}")
                saved.append(n)
        if saved:
            note("your settings, keybinds, achievements and wallpaper: ~/.local/share/saltator (installing again puts them back)")
    for d in (f"{CONF}/saltator", STATE, f"{HOME}/.cache/saltator"):
        shutil.rmtree(d, ignore_errors=True)
    app.refresh()
    say("Removed. Packages, fonts and wallpapers stay; backups in ~/.local/share/saltator/backups", GREEN)


def pause():
    print()
    print(fg(DIM) + "    " + T("press Enter to go back") + R, end="", flush=True)
    try:
        input()
    except EOFError:
        pass


def confirm(question):
    print(fg(B) + BOLD + "==> " + R + T(question) + fg(DIM) + (" [д/Н] " if LANG == "ru" else " [y/N] ") + R, end="", flush=True)
    try:
        return input().strip().lower() in ("y", "yes", "д", "да")
    except EOFError:
        return False


def act(app, what):
    print("\033[2J\033[H", end="")
    print(bg(FG) + fg(BG) + BOLD + " saltator " + R + fg(DIM) + f"  {T(what)}" + R + "\n")
    try:
        if what in ("install", "update"):
            if do_install(app):
                offer_reboot()
        elif what == "reinstall":
            if confirm("Reinstall: wipe ~/.config/saltator (settings.json is kept) and install again?"):
                if do_install(app, clean=True):
                    offer_reboot()
        elif what == "uninstall":
            if confirm("Remove saltator (configs, commands, login theme) and put your old configs back?"):
                do_uninstall(app)
    except (SystemExit, Exception) as e:
        print(fg(RED) + f"\n    {e}" + R)
    except KeyboardInterrupt:
        print(fg(RED) + "\n    " + T("stopped") + R)
    pause()


def tui():
    if not sys.stdin.isatty():
        sys.exit("saltator installer: run it in a terminal")
    app = App()
    while True:
        with Screen() as s:
            redraw = True
            signal.signal(signal.SIGWINCH, lambda *_: None)
            while True:
                if redraw:
                    app.render()
                r, _, _ = select.select([s.fd], [], [], 0.5)
                if not r:
                    redraw = False
                    # resize: SIGWINCH interrupts select; just redraw on the next tick
                    size = shutil.get_terminal_size()
                    if getattr(app, "_size", None) != size:
                        app._size, redraw = size, True
                    continue
                res = app.key(read_key(s.fd))
                redraw = True
                if res:
                    break
        if res == "exit":
            return
        act(app, res)


def main():
    if not DISTRO and not ({"--help", "-h", "--uninstall"} & set(sys.argv)):
        sys.exit("saltator installer: Arch (pacman), Void (xbps) and Fedora (dnf) only for now")
    if os.geteuid() == 0:
        sys.exit("saltator installer: run it as your user, it asks for sudo when it needs it")
    if "--install" in sys.argv:
        if do_install(App()) and sys.stdin.isatty():
            offer_reboot()
    elif "--uninstall" in sys.argv:
        do_uninstall(App())
    elif "--help" in sys.argv or "-h" in sys.argv:
        print(__doc__)
    else:
        tui()


if __name__ == "__main__":
    main()
