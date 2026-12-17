#!/usr/bin/env python3
"""saltator installer: a small full-screen TUI (stdlib only).

  python3 installer/install.py              interactive
  python3 installer/install.py --install    no TUI, install with the defaults
  python3 installer/install.py --uninstall  no TUI, uninstall
"""
import os
import re
import select
import shutil
import signal
import subprocess
import sys
import tarfile
import termios
import time
import tty
import urllib.request
import json

HOME = os.path.expanduser("~")
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONF = f"{HOME}/.config"
BIN = f"{HOME}/.local/bin"
DATA = f"{HOME}/.local/share/saltator"
STATE = f"{HOME}/.local/state/saltator"
WALLS = f"{HOME}/Pictures/Wallpapers/saltator"
FONTS = f"{HOME}/.local/share/fonts/cozette"

# ---------------------------------------------------------------- look
A = (143, 211, 199)    # mint
B = (242, 179, 143)    # peach
TEXT = (222, 222, 228)
DIM = (112, 114, 126)
FAINT = (62, 64, 74)
SEL = (34, 42, 50)
RED = (232, 124, 134)
GREEN = (152, 214, 150)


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


def grad(s, a=A, b=B, bold=False):
    n = max(1, len(s) - 1)
    return "".join(fg(mix(a, b, i / n)) + (BOLD if bold else "") + ch for i, ch in enumerate(s)) + R


def pad(s, w):
    return s + " " * max(0, w - vlen(s))


def clip(s, w):
    """cut plain text to w columns with an ellipsis"""
    return s if len(s) <= w else s[: max(0, w - 1)] + "…"


# ---------------------------------------------------------------- pixel art: bird + title
BIRD = [
    "........................",
    "........####............",
    "......#######...........",
    "....bb#o######..........",
    "...bbb#########.........",
    ".....###########........",
    "......############......",
    ".......#############....",
    "........##############..",
    ".........######...######",
    "..........####.......###",
    "...........|.|..........",
    "...........|.|..........",
    "..======================",
    "........................",
    "........................",
]

FONT = {
    "S": [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
    "A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    "L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
    "T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
    "O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    "R": ["####.", "#...#", "#...#", "####.", "#..#.", "#...#", "#...#"],
}


def canvas(w, h):
    return [[None] * w for _ in range(h)]


def draw_bird(cv, ox, oy):
    h = len(BIRD)
    for y, row in enumerate(BIRD):
        for x, ch in enumerate(row):
            c = {"#": mix(A, B, y / (h - 4)), "b": B, "o": (20, 20, 24), "|": DIM, "=": FAINT}.get(ch)
            if c:
                cv[oy + y][ox + x] = c


def draw_title(cv, ox, oy, word="SALTATOR", gap=1):
    w = len(word) * 5 + (len(word) - 1) * gap
    # shadow first, one pixel down-right, then the letters over it
    for shadow in (True, False):
        x0 = ox + (1 if shadow else 0)
        for ch in word:
            for y, row in enumerate(FONT[ch]):
                for x, p in enumerate(row):
                    if p == "#":
                        cx, cy = x0 + x, oy + y + (1 if shadow else 0)
                        cv[cy][cx] = FAINT if shadow else mix(A, B, (cx - ox) / max(1, w - 1))
            x0 += 5 + gap
    return w


def scale(cv, k):
    return [[c for c in row for _ in range(k)] for row in cv for _ in range(k)]


def halfblocks(cv):
    """two pixel rows per text row: square pixels with ▀ ▄ █"""
    out = []
    for y in range(0, len(cv), 2):
        top, bot = cv[y], cv[y + 1] if y + 1 < len(cv) else [None] * len(cv[y])
        line = ""
        for t, b in zip(top, bot):
            if t is None and b is None:
                line += " "
            elif b is None:
                line += fg(t) + "▀" + R
            elif t is None:
                line += fg(b) + "▄" + R
            elif t == b:
                line += fg(t) + "█" + R
            else:
                line += fg(t) + bg(b) + "▀" + R
        out.append(line)
    return out


def header(cols, rows, right_lines):
    """bird on the left; title + the given lines on the right, vertically centered on the bird.
    big terminals get the 2x title and bird, narrow ones drop the bird"""
    big = cols >= 140
    title_w = 8 * 5 + 7 * 1
    tcv = canvas(title_w + 1, 8)
    draw_title(tcv, 0, 0)
    title = halfblocks(scale(tcv, 2)) if big else halfblocks(tcv)
    right = title + [""] + right_lines
    if cols < 80:
        return right
    bird = halfblocks(scale(BIRD_CV, 2) if big and rows >= 52 else BIRD_CV)
    bw = vlen(bird[0])
    h = max(len(bird), len(right))
    bt, rt = (h - len(bird)) // 2, (h - len(right)) // 2
    out = []
    for i in range(h):
        bl = bird[i - bt] if 0 <= i - bt < len(bird) else " " * bw
        rl = right[i - rt] if 0 <= i - rt < len(right) else ""
        out.append(bl + "    " + rl)
    return out


BIRD_CV = canvas(len(BIRD[0]), len(BIRD))
draw_bird(BIRD_CV, 0, 0)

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
    ("wl-clipboard", "core", "clipboard"),
    ("cliphist", "core", "clipboard history"),
    ("ffmpeg", "core", "video frames, recordings"),
    ("foot", "core", "terminal"),
    ("btop", "core", "system monitor"),
    ("networkmanager", "core", "wifi panel"),
    ("wireplumber", "core", "volume"),
    ("libpulse", "core", "sound devices, alarm sound"),
    ("playerctl", "core", "media keys"),
    ("libnotify", "core", "notify-send"),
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
    ("polkit-gnome", "hyprland", "password prompts for apps"),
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
    ("sptlrx-bin", "extras", "synced lyrics"),
    ("sddm", "sddm", "login screen"),
]


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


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
    def __init__(self, key, label, choices, value=0, enter="Toggle"):
        self.key, self.label, self.choices, self.value, self.enter = key, label, choices, value, enter


class App:
    def __init__(self):
        self.info = sysinfo()
        self.url = repo_url()
        self.ver, self.hash = version()
        self.refresh()
        has_umb = shutil.which("umbriel") is not None
        has_hypr = shutil.which("Hyprland") is not None
        comp = 2 if has_umb and has_hypr else 1 if has_hypr else 0
        sddm_on = os.path.exists("/usr/lib/systemd/system/sddm.service") or shutil.which("sddm") is not None
        self.opts = [
            Opt("packages", "Package overview", [], enter="Inspect"),
            Opt("compositor", "Compositor", ["Umbriel", "Hyprland", "Both"], comp, enter="Switch"),
            Opt("config", "Compositor config", ["Use saltator's", "Keep mine"], 0),
            Opt("sddm", "SDDM login screen", ["Install", "Skip"], 0 if sddm_on else 1),
            Opt("walls", "Wallpaper pack", ["Generate 6", "Skip"], 0),
            Opt("font", "Cozette font", ["Install", "Skip"], 0),
            Opt("extras", "Extras", ["Include", "Skip"], 0),
        ]
        self.focus = 0          # config rows, then len(opts) = buttons
        self.button = 0
        self.view = "main"
        self.scroll = 0
        self.message = ""

    def refresh(self):
        self.installed, self.repo = pacman_sets()
        self.inst_ver = installed_version()

    def opt(self, key):
        return next(o for o in self.opts if o.key == key)

    def on(self, key):
        return self.opt(key).value == 0

    def wanted(self):
        comp = self.opt("compositor").value
        groups = {"core"}
        if comp in (0, 2):
            groups.add("umbriel")
        if comp in (1, 2):
            groups.add("hyprland")
        if self.on("extras"):
            groups.add("extras")
        if self.on("sddm"):
            groups.add("sddm")
        return [p for p in PACKAGES if p[1] in groups]

    def have(self, name):
        return name in self.installed or (name.endswith("-git") and name[:-4] in self.installed)

    def missing(self):
        return [p[0] for p in self.wanted() if not self.have(p[0])]

    def buttons(self):
        first = "Update" if self.inst_ver else "Install"
        return [(first, GREEN), ("Reinstall", B), ("Uninstall", RED), ("Exit", TEXT)]

    # ------------------------------------------------------------ drawing
    def box(self, title, rows, w, color=A):
        """rounded box with the title in the top edge; rows are (label, value) or raw strings"""
        t = f" {title} "
        top = fg(color) + "╭─" + R + fg(color) + BOLD + t + R + fg(color) + "─" * (w - 3 - len(t)) + "╮" + R
        out = [top]
        for r in rows:
            out.append(fg(color) + "│" + R + pad(r, w - 2) + fg(color) + "│" + R)
        out.append(fg(color) + "╰" + "─" * (w - 2) + "╯" + R)
        return out

    def kv(self, rows, w, keyw=9, colors=None):
        out = []
        for i, (k, v) in enumerate(rows):
            c = (colors or {}).get(k, TEXT)
            out.append(" " + fg(DIM) + k.ljust(keyw) + R + fg(c) + clip(v, w - keyw - 4) + R)
        return out

    def main_lines(self, cols, rows):
        W = min(max(84, cols - 8), 100)
        hv = f" ({self.hash})" if self.hash else ""
        if self.inst_ver and self.inst_ver != self.ver:
            vl = fg(GREEN) + BOLD + "Update  " + R + fg(DIM) + f"v{self.inst_ver} → " + R + fg(B) + BOLD + f"v{self.ver}" + R + fg(DIM) + hv + R
        elif self.inst_ver:
            vl = fg(GREEN) + BOLD + "Installed  " + R + fg(B) + BOLD + f"v{self.ver}" + R + fg(DIM) + hv + R
        else:
            vl = fg(A) + BOLD + "Install  " + R + fg(B) + BOLD + f"v{self.ver}" + R + fg(DIM) + hv + R
        head = header(cols, rows, [fg(TEXT) + "a two-tone desktop for Wayland" + R, vl])

        half = (W - 2) // 2
        sysbox = self.box("System", self.kv(list(self.info.items()), half), half)
        links = [("GitHub", self.url), ("Issues", self.url + "/issues"), ("Wiki", "README.md in the repo"),
                 ("License", "MIT")]
        linkbox = self.box("Links", self.kv(links, W - half - 2, colors={"GitHub": GREEN, "Issues": B}), W - half - 2)
        boxes = [a + "  " + b for a, b in zip(sysbox, linkbox)]

        rows = []
        for i, o in enumerate(self.opts):
            sel = self.focus == i
            if o.key == "packages":
                miss = self.missing()
                n = len(self.wanted())
                val = fg(DIM) + f"{n} pkgs · " + R + (fg(GREEN) + "All installed" + R if not miss
                                                         else fg(B) + BOLD + f"{len(miss)} to install" + R)
            else:
                parts = []
                for j, c in enumerate(o.choices):
                    if j == o.value:
                        parts.append(fg(GREEN) + "● " + BOLD + c + R)
                    else:
                        parts.append(fg(DIM) + "○ " + c + R)
                val = "  ".join(parts)
            act = (fg(A) + BOLD + f"{o.enter} ›" + R) if sel else (fg(DIM) + f"{o.enter} ›" + R if o.enter != "Toggle" else fg(DIM) + "Toggle" + R)
            label = (fg(TEXT) + BOLD if sel else fg(TEXT)) + o.label.ljust(20) + R
            body = " " + label + "  " + val
            line = pad(body, W - 4 - vlen(act)) + act + " "
            if sel:
                line = fg(A) + "▌" + R + bg(SEL) + line.replace(R, R + bg(SEL)) + R
            else:
                line = " " + line
            rows.append(line[:])
        cfg = self.box("Configuration", rows, W)

        btns = []
        for j, (name, c) in enumerate(self.buttons()):
            if self.focus == len(self.opts) and self.button == j:
                btns.append(fg(c) + BOLD + "[ ▸ " + name + " ]" + R)
            else:
                btns.append(fg(FAINT) + "[ " + R + fg(c) + name + R + fg(FAINT) + " ]" + R)
        brow = "   ".join(btns)
        hints = (fg(A) + BOLD + "↑↓" + R + fg(DIM) + " Navigate   " + R + fg(A) + BOLD + "←→" + R + fg(DIM) + " Switch / toggle   " + R
                 + fg(A) + BOLD + "Enter" + R + fg(DIM) + " Select   " + R + fg(A) + BOLD + "q" + R + fg(DIM) + " Quit" + R)

        body = boxes + [""] + cfg + [""]
        body.append(" " * max(0, (W - vlen(brow)) // 2) + brow)
        body.append("")
        body.append(" " * max(0, (W - vlen(hints)) // 2) + hints)
        if self.message:
            body += ["", " " * max(0, (W - len(self.message)) // 2) + fg(B) + self.message + R]
        return [(head + [""], max(vlen(l) for l in head)), (body, W)]

    def pkg_lines(self, rows_avail):
        W = 84
        out = [grad("PACKAGES", bold=True) + fg(DIM) + "   what saltator needs for your choices" + R, ""]
        names = {"core": "Core", "umbriel": "Umbriel", "hyprland": "Hyprland", "extras": "Extras", "sddm": "Login screen"}
        body = []
        last = None
        for name, group, why in self.wanted():
            if group != last:
                body.append("")
                body.append(fg(A) + BOLD + names[group] + R)
                last = group
            ok = self.have(name)
            src = "repo" if name in self.repo else "AUR"
            mark = fg(GREEN) + "✓" + R if ok else fg(B) + "✗" + R
            body.append(f"  {mark} " + fg(TEXT) + name.ljust(22) + R + fg(DIM) + src.ljust(6) + why + R)
        h = max(3, rows_avail - 5)
        self.scroll = max(0, min(self.scroll, len(body) - h))
        out += body[self.scroll:self.scroll + h]
        out += ["", fg(DIM) + "AUR packages need yay or paru.   " + R + fg(A) + BOLD + "↑↓" + R + fg(DIM) + " scroll   " + R
                + fg(A) + BOLD + "Esc" + R + fg(DIM) + " back" + R]
        return [(out, W)]

    def render(self):
        cols, rows = shutil.get_terminal_size((100, 40))
        blocks = self.main_lines(cols, rows) if self.view == "main" else self.pkg_lines(rows)
        total = sum(len(b) for b, _ in blocks)
        buf = ["\033[H\033[2J"] + ["\n"] * max(0, (rows - total) // 2)
        for lines, w in blocks:
            left = max(0, (cols - w) // 2)
            buf += [" " * left + l + "\n" for l in lines]
        sys.stdout.write("".join(buf).rstrip("\n"))
        sys.stdout.flush()

    # ------------------------------------------------------------ keys
    def key(self, k):
        n = len(self.opts)
        self.message = ""
        if self.view == "pkgs":
            if k in ("\x1b", "q", "\r", "\x7f"):
                self.view = "main"
            elif k in ("UP", "k"):
                self.scroll -= 1
            elif k in ("DOWN", "j"):
                self.scroll += 1
            return None
        if k in ("q", "\x1b", "\x03"):
            return "exit"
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
                return self.buttons()[self.button][0].lower()
            o = self.opts[self.focus]
            if o.key == "packages":
                self.view, self.scroll = "pkgs", 0
            elif o.choices:
                o.value = (o.value + 1) % len(o.choices)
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
    print(fg(c) + BOLD + "==> " + R + fg(TEXT) + BOLD + msg + R, flush=True)


def note(msg, c=DIM):
    print("    " + fg(c) + msg + R, flush=True)


def sh(cmd, check=False, **kw):
    print(fg(FAINT) + "    $ " + " ".join(cmd) + R, flush=True)
    r = subprocess.run(cmd, **kw)
    if check and r.returncode:
        raise SystemExit(f"failed: {' '.join(cmd)}")
    return r.returncode == 0


def backup(tag):
    paths = [f"{CONF}/saltator", f"{BIN}/saltator", f"{BIN}/saltator-hypr", f"{CONF}/umbriel", f"{CONF}/hypr"]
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
            sh([h, "-S", "--needed", *aur])
        else:
            note("no AUR helper (yay / paru) found; install these yourself: " + " ".join(aur), B)
    app.refresh()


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
KITTY_INC = "include saltator.conf"


def install_files(app, clean):
    say("Files")
    backup("before-install")
    dst = f"{CONF}/saltator"
    if clean and os.path.isdir(dst):
        keep = {n: open(f"{dst}/{n}").read() for n in ("settings.json",) if os.path.exists(f"{dst}/{n}")}
        shutil.rmtree(dst)
        os.makedirs(dst)
        for n, t in keep.items():
            open(f"{dst}/{n}", "w").write(t)
    copy_tree(f"{REPO}/config/saltator", dst)
    with open(f"{dst}/.version", "w") as f:
        f.write(f"{app.ver} {app.hash}\n")
    note("~/.config/saltator")
    os.makedirs(BIN, exist_ok=True)
    for b in ("saltator", "saltator-hypr"):
        shutil.copy2(f"{REPO}/bin/{b}", f"{BIN}/{b}")
        os.chmod(f"{BIN}/{b}", 0o755)
    note("~/.local/bin/saltator, saltator-hypr")
    # compositors started by systemd / sddm don't read your shell's PATH
    envd = f"{CONF}/environment.d/50-saltator.conf"
    os.makedirs(os.path.dirname(envd), exist_ok=True)
    with open(envd, "w") as f:
        f.write("# saltator: ~/.local/bin on PATH for the compositor and everything it starts\nPATH=$HOME/.local/bin:$PATH\n")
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


def install_compositors(app):
    say("Compositor")
    comp = app.opt("compositor").value
    replace = app.on("config")
    if comp in (0, 2):
        u = f"{CONF}/umbriel"
        os.makedirs(u, exist_ok=True)
        shutil.copy2(f"{REPO}/config/umbriel/config.saltator.toml", f"{u}/config.saltator.toml")
        if replace:
            cur = f"{u}/config.toml"
            if os.path.exists(cur) and not os.path.exists(f"{u}/config.pre-saltator.toml") \
                    and open(cur).read() != open(f"{u}/config.saltator.toml").read():
                shutil.copy2(cur, f"{u}/config.pre-saltator.toml")
                note("your Umbriel config: ~/.config/umbriel/config.pre-saltator.toml")
            shutil.copy2(f"{u}/config.saltator.toml", cur)
            note("Umbriel: ~/.config/umbriel/config.toml")
        else:
            note("Umbriel: kept your config.toml; saltator's is config.saltator.toml (autostart `saltator session`)")
    if comp in (1, 2):
        h = f"{CONF}/hypr"
        if replace:
            if os.path.isdir(h) and not os.path.exists(f"{h}/.saltator"):
                old = f"{CONF}/hypr.pre-saltator"
                if not os.path.exists(old):
                    shutil.move(h, old)
                    note("your Hyprland config: ~/.config/hypr.pre-saltator")
            copy_tree(f"{REPO}/config/hypr", h)
            open(f"{h}/.saltator", "w").write("installed by saltator\n")
            note("Hyprland: ~/.config/hypr")
        else:
            copy_tree(f"{REPO}/config/hypr", f"{CONF}/saltator/hypr-example")
            note("Hyprland: kept your config; saltator's is in ~/.config/saltator/hypr-example", B)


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


def screen_size():
    for line in run(["sh", "-c", "cat /sys/class/drm/*/modes 2>/dev/null | head -1"]).stdout.splitlines():
        m = re.match(r"(\d+)x(\d+)", line)
        if m:
            return max(1920, int(m.group(1))), max(1080, int(m.group(2)))
    return 2560, 1440


def install_walls():
    say("Wallpapers")
    w, h = screen_size()
    sh([sys.executable, "-I", f"{REPO}/installer/walls.py", WALLS, str(w), str(h)], stdout=subprocess.DEVNULL)
    note(f"{len(os.listdir(WALLS))} wallpapers in ~/Pictures/Wallpapers/saltator")


def first_theme():
    say("Colors")
    src = open(f"{STATE}/source").read().strip() if os.path.exists(f"{STATE}/source") else ""
    if not src or not os.path.exists(src):
        cands = sorted(os.listdir(WALLS)) if os.path.isdir(WALLS) else []
        src = f"{WALLS}/{cands[1 if len(cands) > 1 else 0]}" if cands else ""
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
    if run(["systemctl", "is-enabled", "sddm"]).stdout.strip() != "enabled":
        note("sddm isn't your display manager yet: sudo systemctl enable sddm (after disabling the current one)", B)


def do_install(app, clean=False):
    t0 = time.time()
    install_packages(app)
    install_files(app, clean)
    install_compositors(app)
    if app.on("font"):
        install_font()
    if app.on("walls"):
        install_walls()
    first_theme()
    if app.on("sddm"):
        install_sddm()
    app.refresh()
    print()
    say(f"Done in {time.time() - t0:.0f}s", GREEN)
    comp = ["Umbriel", "Hyprland", "Umbriel or Hyprland"][app.opt("compositor").value]
    if os.environ.get("WAYLAND_DISPLAY"):
        note("in a running session: `saltator on` switches to it now (or log out and back in)")
    note(f"log in to {comp}: saltator starts with it.  Keys: Super+R launcher, Super+S panel, Super+, settings")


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
    if os.path.exists(f"{u}/config.pre-saltator.toml"):
        shutil.move(f"{u}/config.pre-saltator.toml", f"{u}/config.toml")
        note("Umbriel: your old config.toml is back")
    elif os.path.exists(f"{u}/config.toml") and '"saltator session"' in open(f"{u}/config.toml").read():
        os.remove(f"{u}/config.toml")   # there was none before saltator
    for f in ("config.saltator.toml", "saltator-colors.toml"):
        if os.path.exists(f"{u}/{f}"):
            os.remove(f"{u}/{f}")
    h = f"{CONF}/hypr"
    if os.path.exists(f"{h}/.saltator"):
        shutil.rmtree(h)
        if os.path.isdir(f"{CONF}/hypr.pre-saltator"):
            shutil.move(f"{CONF}/hypr.pre-saltator", h)
            note("Hyprland: your old ~/.config/hypr is back")
    if os.path.isdir("/usr/share/sddm/themes/saltator") and os.path.exists(f"{CONF}/saltator/sddm/sync"):
        sh([f"{CONF}/saltator/sddm/sync", "uninstall"])
    for p in (f"{BIN}/saltator", f"{BIN}/saltator-hypr", f"{CONF}/environment.d/50-saltator.conf",
              f"{CONF}/kitty/saltator.conf", f"{CONF}/foot/saltator.ini", f"{CONF}/hypr/config/saltator-colors.lua",
              f"{CONF}/cava/themes/saltator", f"{CONF}/cava/themes/saltator-blocks", f"{CONF}/cava/themes/saltator-bands",
              f"{CONF}/vesktop/themes/saltator-colors.theme.css"):
        if os.path.exists(p):
            os.remove(p)
    remove_line(f"{CONF}/foot/foot.ini", FOOT_INC)
    remove_line(f"{CONF}/kitty/kitty.conf", KITTY_INC)
    if keep_settings and os.path.exists(f"{CONF}/saltator/settings.json"):
        os.makedirs(DATA, exist_ok=True)
        shutil.copy2(f"{CONF}/saltator/settings.json", f"{DATA}/settings.json")
        note("your settings: ~/.local/share/saltator/settings.json")
    for d in (f"{CONF}/saltator", STATE, f"{HOME}/.cache/saltator"):
        shutil.rmtree(d, ignore_errors=True)
    app.refresh()
    say("Removed. Packages, fonts and wallpapers stay; backups in ~/.local/share/saltator/backups", GREEN)


def pause():
    print()
    print(fg(DIM) + "    press Enter to go back" + R, end="", flush=True)
    try:
        input()
    except EOFError:
        pass


def confirm(question):
    print(fg(B) + BOLD + "==> " + R + question + fg(DIM) + " [y/N] " + R, end="", flush=True)
    try:
        return input().strip().lower() in ("y", "yes")
    except EOFError:
        return False


def act(app, what):
    print("\033[2J\033[H", end="")
    print(grad("SALTATOR", bold=True) + fg(DIM) + f"  {what}" + R + "\n")
    try:
        if what in ("install", "update"):
            do_install(app)
        elif what == "reinstall":
            if confirm("Reinstall: wipe ~/.config/saltator (settings.json is kept) and install again?"):
                do_install(app, clean=True)
        elif what == "uninstall":
            if confirm("Remove saltator (configs, commands, login theme) and put your old configs back?"):
                do_uninstall(app)
    except (SystemExit, Exception) as e:
        print(fg(RED) + f"\n    {e}" + R)
    except KeyboardInterrupt:
        print(fg(RED) + "\n    stopped" + R)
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
    if "--install" in sys.argv:
        do_install(App())
    elif "--uninstall" in sys.argv:
        do_uninstall(App())
    elif "--help" in sys.argv or "-h" in sys.argv:
        print(__doc__)
    else:
        tui()


if __name__ == "__main__":
    main()
