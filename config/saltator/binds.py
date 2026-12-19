#!/usr/bin/env python3
"""Keybinds and mouse / keyboard settings for the settings app (Umbriel).

Every change is written to ~/.config/umbriel/config.toml (Umbriel reloads it live) and to
config.saltator.toml (`saltator on` copies that one over config.toml), and also recorded in
~/.config/saltator/keys.json. After an update replaces those configs, the installer runs
`binds.py apply` to put your changes back.

  binds.py list                          JSON: binds (grouped, with labels) + input settings
  binds.py bind ORIG ACTION NEWKEY [--force]   move a bind ("" = unbind); ORIG = the key it had originally
  binds.py add KEY COMMAND [--force]     a new shortcut that runs COMMAND
  binds.py delete KEY                    remove a shortcut made with `add`
  binds.py input SECTION.KEY VALUE       e.g. mouse.sensitivity 0.3 (VALUE is JSON: 0.3, true, "flat")
  binds.py apply                         re-apply keys.json to the Umbriel configs
  binds.py adopt OLDCONFIG               record what an old config did differently (hand edits too) in
                                         keys.json, before an update replaces it; `apply` puts it back
"""
import json
import os
import re
import sys
import tomllib

HOME = os.path.expanduser("~")
UMB = f"{HOME}/.config/umbriel"
FILES = [f"{UMB}/config.toml", f"{UMB}/config.saltator.toml"]
JOURNAL = f"{HOME}/.config/saltator/keys.json"
KEYLINE = re.compile(r'^(\s*)(#\s*)?"([^"]+)"(\s*=\s*)(.+)$')

# what a bind does, in words (the rest are worded from the action itself)
LABELS = {
    "spawn saltator launcher": "launcher", "spawn saltator lock": "lock the screen",
    "spawn saltator settings": "these settings", "spawn saltator panel": "control panel",
    "spawn saltator notifs": "notifications", "spawn saltator clip": "clipboard history",
    "spawn saltator wall": "wallpaper picker", "submap game": "game mode",
    "cheatsheet-toggle": "show all keybinds", "spawn saltator shot area": "screenshot an area",
    "spawn saltator shot edit": "screenshot into the editor", "spawn saltator shot full": "screenshot everything",
    "spawn saltator capture": "capture bar", "spawn saltator rec": "record an area",
    "spawn saltator rec full": "record the screen", "spawn saltator restart": "restart the shell",
    "spawn saltator pick": "color picker", "spawn saltator ocr": "copy text from the screen",
    "spawn saltator qr": "read a QR code", "spawn saltator night": "night light",
    "spawn saltator awake": "keep awake", "spawn saltator lyrics": "lyrics",
    "spawn saltator music": "music player", "spawn saltator files": "file manager",
    "spawn saltator cava": "visualizer", "spawn saltator cava blocks": "visualizer (blocks)",
    "spawn saltator cava bands": "visualizer (bands)",
    "spawn saltator bright -5": "brightness down", "spawn saltator bright +5": "brightness up",
    "spawn playerctl play-pause": "play / pause", "spawn playerctl next": "next track",
    "spawn playerctl previous": "previous track", "spawn foot": "terminal",
    "spawn xdg-open https://": "browser", "window-close": "close window",
    "overview-toggle": "overview", "session-quit": "log out",
    "shortcuts-inhibit-toggle": "pass all keys to the app",
    "window-toggle-floating": "float / tile window", "window-toggle-maximize-to-edges": "maximize window",
    "workspace-set-layout toggle": "switch tiling layout",
    "column-move-to-workspace-next": "move column to the next workspace",
    "column-move-to-workspace-previous": "move column to the previous workspace",
}
GROUPS = ["apps & shell", "screenshots & recording", "media & volume", "windows", "workspaces", "custom"]


def group(action):
    if re.match(r"spawn saltator (shot|capture|rec|ocr|qr)\b", action):
        return "screenshots & recording"
    if re.match(r"spawn (playerctl|wpctl|saltator bright)\b", action):
        return "media & volume"
    if re.match(r"(workspace-switch|window-move-to-workspace) ", action):
        return "workspaces"
    if re.match(r"(window-|column-|overview|workspace-set-layout)", action):
        return "windows"
    return "apps & shell"


def label(action):
    if action in LABELS:
        return LABELS[action]
    if "set-volume" in action:
        return "volume up" if action.endswith("+") else "volume down"
    if "set-mute" in action:
        return "mute"
    m = re.match(r"(workspace-switch|window-move-to-workspace) (?:--index )?(\d+)$", action)
    if m:
        return ("go to workspace " if m.group(1) == "workspace-switch" else "move window to workspace ") + m.group(2)
    m = re.match(r"window-(focus|move)-or-(?:output|workspace)-(\w+)$", action)
    if m:
        return ("focus " if m.group(1) == "focus" else "move window ") + m.group(2)
    m = re.match(r"window-modify-(primary|secondary)-extent ([+-])", action)
    if m:
        return {("primary", "+"): "wider", ("primary", "-"): "narrower",
                ("secondary", "+"): "taller", ("secondary", "-"): "shorter"}[m.groups()] + " window"
    if action.startswith("spawn "):
        return "run " + action[6:]
    return action.replace("-", " ")


def norm(key):
    """compare keys whatever the modifier order / case: Mod+Shift+W == shift+mod+w"""
    parts = [p.strip().lower() for p in key.split("+")]
    return "+".join(sorted(parts[:-1]) + parts[-1:])


def value_action(v):
    """the action of a bind's value: "spawn x" or { action = "spawn x", ... }"""
    try:
        x = tomllib.loads("x = " + v)["x"]
    except tomllib.TOMLDecodeError:
        return None
    return x.get("action") if isinstance(x, dict) else x if isinstance(x, str) else None


def section(lines, name):
    """[start, end) of a table's lines (header excluded), or None"""
    for i, ln in enumerate(lines):
        if ln.strip() == f"[{name}]":
            j = i + 1
            while j < len(lines) and not lines[j].lstrip().startswith("["):
                j += 1
            return i + 1, j
    return None


def binds(lines):
    """[(index, key, action, off, group)] in [keybinds]; game-mode submap binds left out"""
    span = section(lines, "keybinds")
    if not span:
        return []
    out = []
    for i in range(*span):
        m = KEYLINE.match(lines[i])
        if m:
            key, act = m.group(3), value_action(m.group(5))
            if act and not key.startswith("submap["):
                out.append((i, key, act, bool(m.group(2)), group(act)))
    return out


def load_journal():
    try:
        j = json.load(open(JOURNAL))
    except (OSError, ValueError):
        j = {}
    j.setdefault("rebind", {})    # "ORIG\tACTION" -> new key ("" = unbound)
    j.setdefault("custom", [])    # [{"key", "cmd"}]
    j.setdefault("input", {})     # "mouse.sensitivity" -> value
    return j


def save_journal(j):
    os.makedirs(os.path.dirname(JOURNAL), exist_ok=True)
    with open(JOURNAL + ".tmp", "w") as f:
        json.dump(j, f, indent=2)
    os.replace(JOURNAL + ".tmp", JOURNAL)


def read(path):
    return open(path).read().split("\n")


def write(path, lines):
    with open(path + ".tmp", "w") as f:
        f.write("\n".join(lines))
    os.replace(path + ".tmp", path)


def set_key(lines, i, new):
    m = KEYLINE.match(lines[i])
    indent, _, _, eq, val = m.groups()
    lines[i] = f'{indent}# "{m.group(3)}"{eq}{val}' if not new else f'{indent}"{new}"{eq}{val}'


def taken(lines, new, skip=-1):
    return [b for b in binds(lines) if not b[3] and b[0] != skip and norm(b[1]) == norm(new)]


def find(lines, keys, action):
    """line of the bind doing `action` under one of `keys`; else a switched-off line doing it"""
    bs = [b for b in binds(lines) if b[2] == action]
    for k in keys:
        for b in bs:
            if b[1] == k and not b[3]:
                return b[0]
    for k in keys:
        for b in bs:
            if b[1] == k:
                return b[0]
    off = [b for b in bs if b[3]]
    return off[0][0] if off else None


def move(lines, keys, action, new, force):
    """the bind doing `action` (now under one of `keys`) gets `new`; returns an error string or None"""
    i = find(lines, keys, action)
    if i is None:
        return "missing"
    if new:
        clash = taken(lines, new, i)
        if clash and not force:
            return f"{new} is already {label(clash[0][2])}"
        for b in clash:
            set_key(lines, b[0], "")
    set_key(lines, i, new)
    return None


def add_custom(lines, key, cmd, force):
    span = section(lines, "keybinds")
    if not span:
        return "no [keybinds] in the config"
    clash = taken(lines, key)
    if clash and not force:
        return f"{key} is already {label(clash[0][2])}"
    for b in clash:
        set_key(lines, b[0], "")
    if any(b[1] == key and b[2] == f"spawn {cmd}" and not b[3] for b in binds(lines)):
        return None
    end = span[1]
    while end > span[0] and not lines[end - 1].strip():
        end -= 1
    new = [f'"{key}" = {{ action = {json.dumps("spawn " + cmd)}, repeat = false }}']
    if not any(re.match(r"^#\s*Custom\b", ln) for ln in lines[span[0]:end]):
        new = ["", "# Custom (from saltator settings)"] + new
    lines[end:end] = new
    return None


def set_input(lines, path, value):
    sect, key = path.rsplit(".", 1)
    name = f"input.{sect}"
    val = json.dumps(value) if not isinstance(value, bool) else str(value).lower()
    span = section(lines, name)
    if span:
        for i in range(*span):
            if re.match(rf"^\s*#?\s*{re.escape(key)}\s*=", lines[i]):
                lines[i] = f"{key} = {val}"
                return
        lines.insert(span[0], f"{key} = {val}")
        return
    # a new [input.x] table after the last [input.*] one (or before [keybinds])
    last = None
    for i, ln in enumerate(lines):
        if ln.strip().startswith("[input."):
            last = section(lines, ln.strip()[1:-1])
    at = last[1] if last else (section(lines, "keybinds") or (len(lines), 0))[0] - 1
    while at > 0 and (not lines[at - 1].strip() or lines[at - 1].lstrip().startswith("#")):
        at -= 1
    lines[at:at] = ["", f"[{name}]", f"{key} = {val}"]


def configs():
    return [p for p in FILES if os.path.exists(p)]


def each(fn):
    """run fn(lines) on every Umbriel config; the first error (from config.toml) wins"""
    err = None
    for p in configs():
        lines = read(p)
        e = fn(lines)
        if e == "missing" and p != FILES[0]:
            continue   # config.saltator.toml may not have that bind
        if e:
            err = err or e
            if p == FILES[0]:
                return err
            continue
        write(p, lines)
    return None if err == "missing" else err


def cmd_list():
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return {"compositor": "hyprland"}
    if os.environ.get("NIRI_SOCKET"):
        return {"compositor": "niri"}
    if os.environ.get("SWAYSOCK"):
        return {"compositor": "sway"}
    if not os.path.exists(FILES[0]):
        return {"compositor": "none"}
    lines = read(FILES[0])
    j = load_journal()
    back = {(v, k.split("\t", 1)[1]): k.split("\t", 1)[0] for k, v in j["rebind"].items()}
    customs = {(c["key"], "spawn " + c["cmd"]) for c in j["custom"]}
    out = []
    for i, key, act, off, grp in binds(lines):
        orig = back.get(("" if off else key, act), key)
        out.append({"key": "" if off else key, "orig": orig, "action": act, "label": label(act),
                    "group": "custom" if (key, act) in customs else grp, "custom": (key, act) in customs})
    try:
        conf = tomllib.loads("\n".join(lines))
    except tomllib.TOMLDecodeError:
        conf = {}
    inp = conf.get("input", {})
    out.sort(key=lambda b: GROUPS.index(b["group"]))   # stable: config order inside a group
    try:
        names = re.findall(r"^N: Name=\"(.*)\"$", open("/proc/bus/input/devices").read(), re.M)
    except OSError:
        names = []
    return {"compositor": "umbriel", "binds": out, "touchpad": any("touchpad" in x.lower() for x in names),
            "input": {s: inp.get(s, {}) for s in ("mouse", "touchpad", "keyboard")}}


def main():
    a = sys.argv[1:]
    force = "--force" in a
    a = [x for x in a if x != "--force"]
    if not a or a[0] == "list":
        print(json.dumps(cmd_list()))
        return
    j = load_journal()
    err = None
    if a[0] == "bind":
        orig, action, new = a[1], a[2], a[3]
        cur = j["rebind"].get(f"{orig}\t{action}", orig)
        err = each(lambda lines: move(lines, [k for k in (cur, orig) if k], action, new, force))
        if not err:
            if new == orig:
                j["rebind"].pop(f"{orig}\t{action}", None)
            else:
                j["rebind"][f"{orig}\t{action}"] = new
    elif a[0] == "add":
        key, cmd = a[1], a[2].strip()
        err = "empty command" if not cmd else each(lambda lines: add_custom(lines, key, cmd, force))
        if not err:
            j["custom"] = [c for c in j["custom"] if c["key"] != key] + [{"key": key, "cmd": cmd}]
    elif a[0] == "delete":
        key = a[1]
        mine = [c for c in j["custom"] if c["key"] == key]
        if mine:
            act = "spawn " + mine[0]["cmd"]
            def drop(lines):
                for b in binds(lines):
                    if b[1] == key and b[2] == act:
                        del lines[b[0]]
                        return None
                return "missing"
            err = each(drop)
            j["custom"] = [c for c in j["custom"] if c["key"] != key]
    elif a[0] == "input":
        path, value = a[1], json.loads(a[2])
        err = each(lambda lines: set_input(lines, path, value))
        if not err:
            j["input"][path] = value
    elif a[0] == "adopt":
        # the fresh config (config.saltator.toml) against the one it replaces: a key that now runs something
        # else becomes a custom shortcut, a bind switched off there stays off, an action on another key moves
        fresh, old = binds(read(FILES[1])), binds(read(a[1]))
        on = {(norm(b[1]), b[2]) for b in fresh if not b[3]}
        for _, key, act, off, _ in old:
            if (norm(key), act) in on and not off:
                continue
            now = [b for b in fresh if b[2] == act and not b[3]]
            if off:
                # switched off in the old config: unbind it here too (only if it's still on under that key)
                if any(norm(b[1]) == norm(key) for b in now):
                    j["rebind"][f"{now[0][1]}\t{act}"] = ""
            elif now and not act.startswith("spawn "):
                j["rebind"].setdefault(f"{now[0][1]}\t{act}", key)
            elif act.startswith("spawn ") and not any(c["key"] == key for c in j["custom"]):
                j["custom"].append({"key": key, "cmd": act[len("spawn "):]})
        save_journal(j)
        return
    elif a[0] == "apply":
        # after an update put fresh configs in place: rebinds, customs and input again
        def replay(lines):
            for k, new in j["rebind"].items():
                orig, action = k.split("\t", 1)
                if not any(b[1] == new and b[2] == action and not b[3] for b in binds(lines)):
                    move(lines, [orig], action, new, True)
            for c in j["custom"]:
                add_custom(lines, c["key"], c["cmd"], True)
            for path, value in j["input"].items():
                set_input(lines, path, value)
            return None
        each(replay)
        return
    else:
        sys.exit(__doc__)
    if err:
        print(json.dumps({"error": err}))
        sys.exit(1)
    save_journal(j)
    print(json.dumps({"ok": True}))


if __name__ == "__main__":
    main()
