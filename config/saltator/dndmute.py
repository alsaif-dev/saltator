#!/usr/bin/env python3
"""Do not disturb, for sounds: while this runs, messaging apps' audio streams (and system event sounds)
are muted, unless that app is in a call (it has a microphone stream open). The bar starts it when DND
turns on and stops it when DND turns off; on exit it unmutes exactly what it muted.

Apps don't hear about DND themselves: Telegram only asks KDE's Inhibited property, which Quickshell's
notification server lacks, and Discord clients play pings through the same stream as calls. Muting the
stream between calls is the one thing that works for all of them.

  dndmute.py           run until SIGTERM / SIGINT
  dndmute.py --once    one pass, print what it would mute (no changes)
  dndmute.py --undo    unmute what a run that was killed hard left muted
"""
import json
import os
import signal
import subprocess
import sys

APPS = ("telegram", "kotatogram", "ayugram", "64gram", "materialgram", "yapfast", "discord", "vesktop",
        "webcord", "legcord", "armcord", "dissent", "abaddon", "signal", "slack", "element", "fractal",
        "nheko", "teams", "whatsapp", "zapzap", "wasistlos", "thunderbird", "betterbird", "evolution",
        "geary", "dino", "gajim", "ferdium", "franz", "caprine", "beeper", "skype", "zulip", "mattermost",
        "rocket.chat", "viber", "wire", "session", "simplex", "deltachat", "revolt", "chatterino")
ROLES = ("event", "notification", "alert")
STATE = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "saltator-dndmute.json")


def pactl(*args):
    return subprocess.run(["pactl", *args], capture_output=True, text=True, timeout=5).stdout


def listing(kind):
    try:
        return json.loads(pactl("-f", "json", "list", kind) or "[]")
    except (ValueError, subprocess.TimeoutExpired, OSError):
        return []


def who(props):
    return " ".join(str(props.get(k, "")) for k in
                    ("application.name", "application.process.binary", "application.id",
                     "node.name", "pipewire.access.portal.app_id")).lower()


def is_app(props):
    w = who(props)
    return any(a in w for a in APPS)


def targets():
    """sink-input indexes that should be muted now"""
    talking = set()   # apps with a microphone open: in a call, leave them be
    for s in listing("source-outputs"):
        p = s.get("properties", {})
        if p.get("media.class", "Stream/Input/Audio").startswith("Stream/Input") and not s.get("corked"):
            talking.update(x for x in (p.get("application.process.id"), p.get("application.name")) if x)
    out = {}
    for s in listing("sink-inputs"):
        p = s.get("properties", {})
        role = str(p.get("media.role", "")).lower()
        in_call = p.get("application.process.id") in talking or p.get("application.name") in talking
        if role in ROLES or (is_app(p) and not in_call):
            out[s["index"]] = (s.get("mute", False), p.get("application.name", "?"))
    return out


muted = {}   # index -> app name, the ones this run muted


def save():
    try:
        json.dump(sorted(muted), open(STATE, "w"))
    except OSError:
        pass


def sync():
    want = targets()
    present = {s["index"] for s in listing("sink-inputs")}
    for idx, (already, _name) in want.items():
        if not already and idx not in muted:
            pactl("set-sink-input-mute", str(idx), "1")
            muted[idx] = _name
    for idx in list(muted):
        if idx not in present:
            del muted[idx]          # stream ended
        elif idx not in want:
            pactl("set-sink-input-mute", str(idx), "0")   # a call started: give it its sound back
            del muted[idx]
    save()


def restore(*_):
    for idx in muted:
        pactl("set-sink-input-mute", str(idx), "0")
    muted.clear()
    try:
        os.remove(STATE)
    except OSError:
        pass
    sys.exit(0)


def undo():
    """a previous run killed hard (SIGKILL) left its mutes behind"""
    try:
        for idx in json.load(open(STATE)):
            pactl("set-sink-input-mute", str(idx), "0")
        os.remove(STATE)
    except (OSError, ValueError):
        pass


def main():
    if "--once" in sys.argv:
        for idx, (already, name) in targets().items():
            print(idx, name, "(already muted)" if already else "")
        return
    undo()
    if "--undo" in sys.argv:
        return
    signal.signal(signal.SIGTERM, restore)
    signal.signal(signal.SIGINT, restore)
    signal.signal(signal.SIGHUP, restore)
    sync()
    sub = subprocess.Popen(["pactl", "subscribe"], stdout=subprocess.PIPE, text=True)
    for line in sub.stdout:
        if "sink-input" in line or "source-output" in line:
            sync()
    restore()


if __name__ == "__main__":
    main()
