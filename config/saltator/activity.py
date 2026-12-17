#!/usr/bin/env python3
"""saltator activity graph data for the bar's date popup.

  activity.py local            hours the PC was on per day (from /var/log/wtmp boots)
  activity.py github USER      public contribution graph + avatar from github.com

Prints JSON: {source, name, avatar, total, unit, weeks: [[{d, n, l} | null] * 7] * 53, error?}
GitHub results are cached for an hour in ~/.cache/saltator/activity/.
"""
import datetime as dt
import json
import os
import re
import struct
import subprocess
import sys
import time
import urllib.request

CACHE = os.path.expanduser("~/.cache/saltator/activity")
UA = {"User-Agent": "saltator-bar"}


def grid(counts, level):
    """53 GitHub-style columns (Sunday first), ending with the week of today."""
    today = dt.date.today()
    start = today - dt.timedelta(days=(today.weekday() + 1) % 7 + 52 * 7)
    weeks = []
    for w in range(53):
        col = []
        for r in range(7):
            d = start + dt.timedelta(days=w * 7 + r)
            if d > today:
                col.append(None)
            else:
                n = counts.get(d.isoformat(), 0)
                col.append({"d": d.isoformat(), "n": n, "l": level(d.isoformat(), n)})
        weeks.append(col)
    return weeks, start


# ---- local: wtmp boot -> shutdown intervals, split by day
REC = struct.Struct("<hxxi32s4s32s256shhiii4i20s")  # glibc utmp, 384 bytes


def wtmp_records(path="/var/log/wtmp"):
    with open(path, "rb") as f:
        data = f.read()
    for off in range(0, len(data) - REC.size + 1, REC.size):
        r = REC.unpack_from(data, off)
        yield r[0], r[4].split(b"\0")[0].decode(errors="replace"), r[9]


def boot_intervals():
    recs = list(wtmp_records())
    boots, cur, last = [], None, None
    for typ, user, ts in recs:
        if typ == 2:  # BOOT_TIME
            if cur is not None:  # crashed: end at the last thing it logged
                boots.append((cur, last))
            cur = last = ts
        elif cur is not None:
            last = max(last, ts)
            if typ == 1 and user == "shutdown":  # RUN_LVL shutdown
                boots.append((cur, ts))
                cur = None
    if cur is not None:
        boots.append((cur, int(time.time())))
    # crashed boots only log their start in wtmp; the journal knows when they really stopped
    jb = journal_boots()
    return [(a, max(b, next((e for s, e in jb if abs(s - a) < 300), b))) for a, b in boots]


def journal_boots():
    try:
        out = subprocess.run(["journalctl", "--list-boots", "-o", "json", "--no-pager"],
                             capture_output=True, text=True, timeout=10).stdout
        return [(b["first_entry"] // 1_000_000, b["last_entry"] // 1_000_000) for b in json.loads(out)]
    except Exception:
        return []


def local():
    mins = {}
    for a, b in boot_intervals():
        t = a
        while t < b:
            day = dt.datetime.fromtimestamp(t).date()
            nxt = dt.datetime.combine(day + dt.timedelta(days=1), dt.time()).timestamp()
            end = min(b, nxt)
            mins[day.isoformat()] = mins.get(day.isoformat(), 0) + (end - t) / 60
            t = end
    mins = {k: round(v) for k, v in mins.items()}

    def level(_d, n):
        return 0 if n < 1 else 1 if n < 120 else 2 if n < 300 else 3 if n < 540 else 4

    weeks, start = grid(mins, level)
    total = sum(v for k, v in mins.items() if k >= start.isoformat())
    return {"source": "local", "name": os.environ.get("USER", ""), "avatar": "",
            "total": total, "unit": "min", "weeks": weeks}


# ---- github: public contributions page, no token needed
def fetch(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=15) as r:
        return r.read()


def github(user):
    if not re.fullmatch(r"[A-Za-z0-9-]{1,39}", user or ""):
        return {"source": "github", "error": "no GitHub username set"}
    os.makedirs(CACHE, exist_ok=True)
    cache = os.path.join(CACHE, f"github-{user.lower()}.json")
    avatar = os.path.join(CACHE, f"avatar-{user.lower()}.png")
    if os.path.exists(cache) and time.time() - os.path.getmtime(cache) < 3600:
        with open(cache) as f:
            return json.load(f)
    try:
        page = fetch(f"https://github.com/users/{user}/contributions").decode()
    except Exception as e:
        if os.path.exists(cache):
            with open(cache) as f:
                old = json.load(f)
            old["error"] = f"offline, showing cached ({e})"
            return old
        return {"source": "github", "error": f"couldn't load {user}: {e}"}

    counts, levels = {}, {}
    tips = {}
    for m in re.finditer(r'<tool-tip[^>]*for="([^"]+)"[^>]*>([^<]*)</tool-tip>', page):
        n = re.match(r"\s*(\d[\d,]*) contribution", m.group(2))
        tips[m.group(1)] = int(n.group(1).replace(",", "")) if n else 0
    for m in re.finditer(r"<td[^>]*>", page):
        td = m.group(0)
        d = re.search(r'data-date="([\d-]+)"', td)
        lv = re.search(r'data-level="(\d)"', td)
        if not d or not lv:
            continue
        i = re.search(r'id="([^"]+)"', td)
        counts[d.group(1)] = tips.get(i.group(1), 0) if i else 0
        levels[d.group(1)] = int(lv.group(1))
    if not levels:
        return {"source": "github", "error": f"no graph for {user} (wrong name?)"}

    try:
        with open(avatar, "wb") as f:
            f.write(fetch(f"https://github.com/{user}.png?size=128"))
    except Exception:
        pass

    weeks, start = grid(counts, lambda d, n: levels.get(d, 0))
    total = sum(v for k, v in counts.items() if k >= start.isoformat())
    out = {"source": "github", "name": user, "avatar": avatar if os.path.exists(avatar) else "",
           "total": total, "unit": "contrib", "weeks": weeks}
    with open(cache, "w") as f:
        json.dump(out, f)
    return out


if __name__ == "__main__":
    src = sys.argv[1] if len(sys.argv) > 1 else "local"
    try:
        res = github(sys.argv[2] if len(sys.argv) > 2 else "") if src == "github" else local()
    except Exception as e:
        res = {"source": src, "error": str(e)}
    print(json.dumps(res))
