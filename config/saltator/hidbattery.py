#!/usr/bin/env python3
"""Battery levels of wireless devices that don't report them to the kernel (so UPower can't see them):
they answer on their own HID channels, the way their Windows / web apps ask. Read-only queries.

  hidbattery.py     JSON: {"devices": [{id, name, kind, pct, charging, full, asleep}], "denied": [names]}

Supported (protocols from github.com/alexfrih/mchose-linux, github.com/emanoelqueiroz/mchosectl and
github.com/krisgfx9/Wireless-Device-Battery-Monitor):
  * MCHOSE mice (5253:*, L7 / M7 / A7 / K7 family; 3837:100x receivers): feature report 0x12 / 0x11,
    command 0x06, every payload byte inverted; level at payload[9], charging at payload[10]
  * MCHOSE headsets V9 Turbo / Turbo+ (3837:600a / 600d / 6009), X9 (3837:6045), V9 / V9 Pro / S9 Pro /
    G9 Pro (291d:385d): report 0x55 [65 01] -> [65 level state], state 3 charging, 4 full, 26 asleep
  * any headset HeadsetControl (github.com/Sapd/HeadsetControl) supports, if it's installed
  * keyboards on the shared "Wireless 2.4G Dongle" 36b0:3002 (Epomaker, URX, PMO, CIDOO...): the raw HID
    channel (usage page FF60): PMO Hub session (AA 10 / AA 30 / AA 11) or VIA custom value 7

The device nodes are root-only until saltator's udev rule (70-saltator-batteries.rules) lets the
logged-in user open just these vendor channels.
"""
import fcntl
import glob
import json
import os
import select
import shutil
import subprocess
import time

RUNTIME = os.environ.get("XDG_RUNTIME_DIR") or f"/tmp/saltator-{os.getuid()}"
CACHE = f"{RUNTIME}/saltator-hidbattery.json"
KEEP = 1800   # a device that stopped answering (asleep) keeps its last level this long


def ioc(nr, size):
    return (3 << 30) | (size << 16) | (ord("H") << 8) | nr   # _IOC(READ|WRITE, 'H', nr, size)


def set_feature(fd, data):
    fcntl.ioctl(fd, ioc(0x06, len(data)), bytes(data))


def get_feature(fd, report, size):
    buf = bytearray(size)
    buf[0] = report
    fcntl.ioctl(fd, ioc(0x07, size), buf, True)
    return bytes(buf)


def reports(fd, timeout):
    """input reports arriving within `timeout` seconds"""
    end = time.monotonic() + timeout
    while (left := end - time.monotonic()) > 0:
        if not select.select([fd], [], [], left)[0]:
            return
        try:
            yield os.read(fd, 256)
        except (BlockingIOError, OSError):
            return


def drain(fd):
    while select.select([fd], [], [], 0)[0]:
        try:
            os.read(fd, 256)
        except (BlockingIOError, OSError):
            return


def descriptor(node):
    try:
        return open(f"/sys/class/hidraw/{node}/device/report_descriptor", "rb").read()
    except OSError:
        return b""


def pages(desc):
    """top-level collections: {page, ids, in, out, feat, rep: {report id: {in, out, feat}}} (bytes)"""
    out, page, rid, size, count, cur = [], 0, 0, 0, 0, None
    i = 0
    while i < len(desc):
        h = desc[i]
        n = [0, 1, 2, 4][h & 3]
        v = int.from_bytes(desc[i + 1:i + 1 + n], "little")
        typ, tag = (h >> 2) & 3, h >> 4
        i += 1 + n
        if typ == 1 and tag == 0:
            page = v
        elif typ == 1 and tag == 8:
            rid = v
            if cur is not None:
                cur["ids"].add(v)
        elif typ == 1 and tag == 7:
            size = v
        elif typ == 1 and tag == 9:
            count = v
        elif typ == 0 and tag == 10 and v == 1:
            cur = {"page": page, "ids": set(), "in": 0, "out": 0, "feat": 0, "rep": {}}
            rid = 0
            out.append(cur)
        elif typ == 0 and tag in (8, 9, 11) and cur is not None:
            key = {8: "in", 9: "out", 11: "feat"}[tag]
            r = cur["rep"].setdefault(rid, {"in": 0, "out": 0, "feat": 0})
            r[key] += size * count // 8
            cur[key] = max(cur[key], r[key])
    return out


def info(node):
    ue = open(f"/sys/class/hidraw/{node}/device/uevent").read()
    hid = next(x.split("=", 1)[1] for x in ue.splitlines() if x.startswith("HID_ID="))
    name = next((x.split("=", 1)[1] for x in ue.splitlines() if x.startswith("HID_NAME=")), "")
    _, vid, pid = hid.split(":")
    return int(vid, 16), int(pid, 16), name


def clean(name, fallback):
    for pre in ("RealTek ", "Realtek ", "C-Media Electronics Inc ", "RDMCTMZT "):
        if name.startswith(pre):
            name = name[len(pre):]
    return fallback if not name or "Dongle" in name else name


# ------------------------------------------------------------------ MCHOSE mice
MCHOSE_MOUSE_3837 = {0x100C, 0x100B, 0x100A, 0x1009, 0x1001, 0x1012}


def mchose_mouse(fd, cols):
    """1 + (level, charging), 0 asleep, None not this protocol"""
    feats = {rid: r["feat"] for c in cols if c["page"] == 0xFF01 for rid, r in c["rep"].items() if r["feat"]}
    asleep = False
    for rid in (0x12, 0x11):
        if rid not in feats:
            continue
        size = feats[rid] + 1
        req = bytearray([0xFF] * size)
        req[0], req[1] = rid, 0x06 ^ 0xFF
        for _ in range(4):
            set_feature(fd, req)
            time.sleep(0.12)
            r = get_feature(fd, rid, size)
            if r[0] != rid or r[1] != 0x06 ^ 0xFF:
                continue
            p = bytes(b ^ 0xFF for b in r[2:13])
            if not any(p):
                asleep = True   # the receiver echoes, the mouse itself is asleep
                continue
            if p[9] <= 100:
                return p[9], bool(p[10])
    return 0 if asleep else None


# ------------------------------------------------------------------ MCHOSE headsets
HEADSETS = {(0x3837, 0x600A), (0x3837, 0x600D), (0x3837, 0x6009), (0x3837, 0x6045), (0x291D, 0x385D)}


def mchose_headset(fd, cols):
    """(level, charging, full) | 0 asleep | None"""
    if not any(c["page"] in (0xFF90, 0xFF82) and 0x55 in c["ids"] for c in cols):
        return None
    drain(fd)
    for _ in range(2):
        os.write(fd, bytes([0x55, 0x65, 0x01]) + bytes(61))
        for r in reports(fd, 1.0):
            if len(r) >= 4 and r[0] == 0x55 and r[1] == 0x65:
                if r[3] == 26:
                    return 0
                if r[2] <= 100:
                    return r[2], r[3] == 3, r[3] == 4
    return None


# ------------------------------------------------------------------ keyboards on 36b0:3002
def ask(fd, frame, echo, timeout=0.6):
    drain(fd)
    os.write(fd, bytes([0]) + frame)   # report id 0 + 32 bytes
    for r in reports(fd, timeout):
        if r[:len(echo)] == echo and len(r) >= len(echo) + 6:
            return r
    return None


def dongle_keyboard(fd, cols):
    raw = [c for c in cols if c["page"] == 0xFF60]
    if not raw:
        return None
    size = raw[0]["out"] or 32

    def pmo(cmd, ln):
        f = bytearray(size)
        f[0], f[1], f[4] = 0xAA, cmd, ln
        return bytes(f)
    # PMO Hub firmware: START, GET_BATTERY, STOP
    ln = size - 8
    start = ask(fd, pmo(0x10, ln), bytes([0xAA, 0x10, 0, 0])) or ask(fd, pmo(0x10, ln), bytes([0xAA, 0x10, 0, 0]))
    if start and start[7] == 0x55:
        bat = ask(fd, pmo(0x30, 0x18), bytes([0xAA, 0x30, 0, 0]))
        ask(fd, pmo(0x11, ln), bytes([0xAA, 0x11, 0, 0]))
        if bat and bat[7] == 0x55 and bat[8] <= 100:
            return bat[8], False
    elif start is not None:
        ask(fd, pmo(0x11, ln), bytes([0xAA, 0x11, 0, 0]), 0.3)
    # VIA firmware: custom value 7 on channel 0
    req = bytearray(size)
    req[0], req[1], req[2] = 0x08, 0x00, 0x07
    for _ in range(2):
        r = ask(fd, bytes(req), bytes([0x08, 0x00, 0x07]))
        if r:
            return (r[3], False) if 1 <= r[3] <= 100 else None
    return None


def probe(node):
    """(entry, denied_name) for one hidraw node"""
    try:
        vid, pid, name = info(node)
    except (OSError, StopIteration, ValueError):
        return None, None
    cols = pages(descriptor(node))
    if vid == 0x5253 or (vid == 0x3837 and pid in MCHOSE_MOUSE_3837):
        if not any(c["page"] == 0xFF01 for c in cols):
            return None, None
        kind, fn, fallback = "MOUSE", mchose_mouse, "MCHOSE mouse"
    elif (vid, pid) in HEADSETS:
        if not any(c["page"] in (0xFF90, 0xFF82) for c in cols):
            return None, None
        kind, fn, fallback = "HEAD", mchose_headset, "MCHOSE headset"
    elif (vid, pid) == (0x36B0, 0x3002):
        if not any(c["page"] == 0xFF60 for c in cols):
            return None, None
        kind, fn, fallback = "KBD", dongle_keyboard, "wireless keyboard"
    else:
        return None, None
    label = clean(name, fallback)
    try:
        fd = os.open(f"/dev/{node}", os.O_RDWR | os.O_NONBLOCK)
    except PermissionError:
        return None, label
    except OSError:
        return None, None
    try:
        res = fn(fd, cols)
    except OSError:
        res = None
    finally:
        os.close(fd)
    key = f"hid-{vid:04x}:{pid:04x}"
    if res is None:
        return None, None
    if res == 0:
        return {"id": key, "name": label, "kind": kind, "asleep": True}, None
    pct, charging, *rest = res
    return {"id": key, "name": label, "kind": kind, "pct": int(pct), "charging": bool(charging),
            "full": bool(rest and rest[0]), "asleep": False}, None


def headsetcontrol():
    """headsets HeadsetControl knows (SteelSeries, HyperX, Logitech G, Corsair, Razer...), when it's installed"""
    if not shutil.which("headsetcontrol"):
        return []
    try:
        r = subprocess.run(["headsetcontrol", "-o", "json"], capture_output=True, text=True, timeout=5)
        data = json.loads(r.stdout)
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return []
    out = []
    for d in data.get("devices", []):
        b = d.get("battery") or {}
        level, status = b.get("level"), str(b.get("status", ""))
        if not isinstance(level, (int, float)) or level < 0 or "UNAVAILABLE" in status:
            continue
        name = d.get("device") or d.get("product") or "headset"
        out.append({"id": "hsc-" + str(d.get("id_vendor", "")) + ":" + str(d.get("id_product", name)),
                    "name": name, "kind": "HEAD", "pct": int(level), "charging": "CHARGING" in status,
                    "full": False, "asleep": False})
    return out


def main():
    try:
        cache = json.load(open(CACHE))
    except (OSError, ValueError):
        cache = {}
    now = time.time()
    out, denied, seen = [], [], set()
    for node in sorted(os.path.basename(p) for p in glob.glob("/sys/class/hidraw/hidraw*")):
        entry, no = probe(node)
        if no and no not in denied:
            denied.append(no)
        if not entry or entry["id"] in seen:
            continue
        seen.add(entry["id"])
        if entry["asleep"]:
            old = cache.get(entry["id"])
            if not old or now - old["at"] > KEEP:
                continue
            entry = dict(old["entry"], asleep=True)
        else:
            cache[entry["id"]] = {"at": now, "entry": entry}
        out.append(entry)
    for entry in headsetcontrol():
        if not any(e["name"].lower() == entry["name"].lower() for e in out):
            out.append(entry)
    try:
        os.makedirs(os.path.dirname(CACHE), exist_ok=True)
        json.dump(cache, open(CACHE, "w"))
    except OSError:
        pass
    print(json.dumps({"devices": out, "denied": denied}))


if __name__ == "__main__":
    main()
