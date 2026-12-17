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
import urllib.parse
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


def mark_lines():
    out = []
    for y in range(0, len(MARK), 2):
        line = ""
        for t, b in zip(MARK[y], MARK[y + 1]):
            col = {"#": FG, "b": BRIGHT, "o": BG, "|": DIM, "=": DIM}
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
    def __init__(self, key, label, choices, value=0, desc=()):
        self.key, self.label, self.choices, self.value, self.desc = key, label, choices, value, desc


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
            Opt("packages", "packages", [], desc=(
                "Everything saltator runs on, for the choices on the left.",
                "Missing ones are installed with pacman; AUR ones with yay or paru.")),
            Opt("compositor", "compositor", ["umbriel", "hyprland", "both"], comp, desc=(
                "The window manager saltator sits on.",
                "Umbriel is the main target; Hyprland (0.57+, Lua config) works too.")),
            Opt("config", "config", ["saltator's", "keep mine"], 0, desc=(
                "Use saltator's compositor config, or leave yours alone.",
                "Yours is saved first and comes back on uninstall.")),
            Opt("sddm", "login", ["install", "skip"], 0 if sddm_on else 1, desc=(
                "An SDDM theme that follows your wallpaper and colors.",
                "Needs sudo once; it updates itself after that.")),
            Opt("walls", "wallpapers", ["both", "generated", "classics", "skip"], 0, desc=(
                "generated: 6 original pictures made on your machine.",
                "classics: 16 public-domain paintings and NASA photos (Hokusai,",
                "Van Gogh, Friedrich, Earthrise, Webb...), downloaded from Wikimedia",
                "Commons with a credits file. All go to ~/Pictures/Wallpapers/saltator.")),
            Opt("font", "font", ["install", "skip"], 0, desc=(
                "Cozette, the bitmap-style font the whole shell is set in.",
                "Downloaded from its GitHub release into ~/.local/share/fonts.")),
            Opt("extras", "extras", ["include", "skip"], 0, desc=(
                "Visualizer, recording, OCR, QR codes, night light, monitor",
                "brightness, synced lyrics and a terminal music player.")),
        ]
        self.focus = 0          # sidebar row; len(opts) = the "go" row
        self.button = 0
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
                state = {"saltator's": "ours", "keep mine": "mine", "generated": "gen", "classics": "art", "include": "yes",
                         "install": "yes", "skip": "no"}.get(o.choices[o.value], o.choices[o.value])
            rows.append((f"{i + 1:02d} {o.label}", state, i))
        rows.append(("", "", None))
        rows.append(("→  go", "", len(self.opts)))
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
        mark = mark_lines()
        while len(out) < h - len(mark) - 1:
            out.append(" " * w)
        out = out[: h - len(mark) - 1]
        out += [" " * ((w - 12) // 2) + m for m in mark] + [" " * w]
        return out

    def pane(self, w):
        out = []
        if self.focus < len(self.opts):
            o = self.opts[self.focus]
            out += [fg(BRIGHT) + BOLD + spaced(o.label.upper()) + R, ""]
            out += [fg(DIM) + clip(d, w) + R for d in o.desc]
            out.append("")
            if o.key == "packages":
                out += self.pkg_grid(w)
            else:
                out.append("".join(self.block(c, j == o.value) + " " for j, c in enumerate(o.choices)))
                out += ["", fg(FAINT) + "←→ change   ↑↓ step   enter next" + R]
        else:
            out += [fg(BRIGHT) + BOLD + spaced("READY") + R, ""]
            plan = [("packages", f"{len(self.wanted())} needed, {len(self.missing())} to install"),
                    ("compositor", self.opt("compositor").choices[self.opt("compositor").value]
                     + ("" if self.on("config") else ", your config kept")),
                    ("login", "saltator theme" if self.on("sddm") else "unchanged"),
                    ("wallpapers", ["6 generated + 16 classics", "6 generated", "16 classics", "none"][self.opt("walls").value]),
                    ("font", "cozette" if self.on("font") else "skipped"),
                    ("extras", "yes" if self.on("extras") else "no")]
            for k, v in plan:
                out.append(fg(DIM) + k.ljust(12) + R + fg(FG) + v + R)
            out.append("")
            out.append(fg(DIM) + "system".ljust(12) + R + fg(FG) + clip(self.info.get("OS", "?"), w - 12) + R)
            out.append(fg(DIM) + "".ljust(12) + R + fg(FG) + clip(self.info.get("CPU", "?"), w - 12) + R)
            out.append(fg(DIM) + "".ljust(12) + R + fg(FG) + clip(self.info.get("GPU", "?"), w - 12) + R)
            out.append(fg(DIM) + "backups".ljust(12) + R + fg(FG) + "~/.local/share/saltator/backups" + R)
            out.append("")
            out.append("".join(self.block(b, j == self.button, warn=(b == "uninstall")) + " "
                               for j, b in enumerate(self.buttons())))
            out += ["", fg(FAINT) + "←→ pick   enter run" + R]
        return out

    def pkg_grid(self, w):
        pk = self.wanted()
        have = sum(1 for p in pk if self.have(p[0]))
        cells = 24
        filled = round(cells * have / max(1, len(pk)))
        out = [fg(FG) + "█" * filled + R + fg(FAINT) + "░" * (cells - filled) + R + fg(DIM) + f"  {have}/{len(pk)} installed" + R, ""]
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
                    tag = "" if name in self.repo else "*"
                    line += (fg(DIM) + "· " if ok else fg(BRIGHT) + BOLD + "+ ") + clip(name + tag, colw - 3).ljust(colw - 2) + R
            out.append(line)
        out += ["", fg(FAINT) + "+ to install   * from the AUR" + R]
        return out

    def render(self):
        cols, rows = shutil.get_terminal_size((100, 40))
        W = min(cols - 2, 96)
        side = 24
        pw = W - side - 5
        pane = self.pane(pw)
        H = max(len(pane) + 2, 22)
        bar_l = bg(FG) + fg(BG) + BOLD + " saltator " + R + fg(FG) + f"  v{self.ver}" + R + fg(DIM) + "  installer" + R
        state = ("installed v" + self.inst_ver) if self.inst_ver else "not installed"
        bar_r = fg(DIM) + self.url + "   " + R + fg(FG) + state + " " + R
        top = bar_l + " " * max(1, W - vlen(bar_l) - vlen(bar_r)) + bar_r
        lines = [top, fg(FAINT) + "┌" + "─" * side + "┬" + "─" * (W - side - 3) + "┐" + R]
        sb = self.sidebar(H, side)
        for i in range(H):
            p = pane[i - 1] if 0 < i <= len(pane) else ""
            lines.append(fg(FAINT) + "│" + R + pad(sb[i], side) + fg(FAINT) + "│ " + R + pad(p, pw) + fg(FAINT) + " │" + R)
        lines.append(fg(FAINT) + "└" + "─" * side + "┴" + "─" * (W - side - 3) + "┘" + R)
        hint = fg(DIM) + "↑↓ step   ←→ change   tab go   q quit" + R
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


def install_walls(app):
    say("Wallpapers")
    w, h = screen_size()
    which = app.opt("walls").value          # 0 both, 1 generated, 2 classics
    if which in (0, 1):
        sh([sys.executable, "-I", f"{REPO}/installer/walls.py", WALLS, str(w), str(h)], stdout=subprocess.DEVNULL)
    if which in (0, 2):
        install_classics(w)
    n = sum(len(f) for _, _, f in os.walk(WALLS))
    note(f"{n} files in ~/Pictures/Wallpapers/saltator")


UA = {"User-Agent": "saltator-installer (https://github.com/ignatiliya1/saltator)"}


def install_classics(width):
    """public-domain paintings + NASA photos, fetched from Wikimedia Commons at screen width.
    The license is checked again at download time: anything not public domain / CC0 is skipped."""
    out = f"{WALLS}/classics"
    os.makedirs(out, exist_ok=True)
    items = json.load(open(f"{REPO}/installer/classics.json"))
    credits = ["# saltator classics", "", "Public-domain pictures from Wikimedia Commons.", ""]
    for i, it in enumerate(items, 1):
        dst = f"{out}/{i:02d}-{it['name']}.jpg"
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
    with open(f"{out}/CREDITS.md", "w") as f:
        f.write("\n".join(credits) + "\n")


def first_theme():
    say("Colors")
    src = open(f"{STATE}/source").read().strip() if os.path.exists(f"{STATE}/source") else ""
    if not src or not os.path.exists(src):
        cands = sorted(f"{r}/{f}" for r, _, fs in os.walk(WALLS) for f in fs if f.endswith((".png", ".jpg")))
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
    if run(["systemctl", "is-enabled", "sddm"]).stdout.strip() != "enabled":
        note("sddm isn't your display manager yet: sudo systemctl enable sddm (after disabling the current one)", B)


def do_install(app, clean=False):
    t0 = time.time()
    install_packages(app)
    install_files(app, clean)
    install_compositors(app)
    if app.on("font"):
        install_font()
    if app.opt("walls").value != 3:
        install_walls(app)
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
    print(bg(FG) + fg(BG) + BOLD + " saltator " + R + fg(DIM) + f"  {what}" + R + "\n")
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
