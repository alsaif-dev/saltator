#!/usr/bin/env python3
"""saltator calendar data -> ~/.cache/saltator/cal/events.json (read by the bar's CalPopup / desktop calendar)

  cal.py sync     refresh: jewish holidays (hebcal.com, cached per year), international days (built in)

events.json: {"updated": iso, "days": {"YYYY-MM-DD": [item, ...]}, "hebdate": {"YYYY-MM-DD": "..."}}
item: {"kind": "jewish"|"intl", "title", "sub"?, "hot"?}
"""
import datetime as dt
import json
import sys
import urllib.request
from pathlib import Path

CACHE = Path.home() / ".cache/saltator/cal"
OUT = CACHE / "events.json"
UA = {"User-Agent": "Mozilla/5.0 (saltator calendar)"}


def fetch(url, timeout=20):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=timeout) as r:
        return r.read().decode("utf-8", "replace")


# ---------------------------------------------------------------- jewish (hebcal)
def jewish(year):
    f = CACHE / f"hebcal-{year}.json"
    fresh = f.exists() and (dt.datetime.now().timestamp() - f.stat().st_mtime) < 30 * 86400
    if not fresh:
        try:
            data = fetch(f"https://www.hebcal.com/hebcal?v=1&cfg=json&maj=on&min=on&mod=on&nx=on&d=on&year={year}&lg=s")
            json.loads(data)
            f.write_text(data)
        except Exception as e:
            print(f"hebcal {year}: {e}", file=sys.stderr)
    if not f.exists():
        return {}, {}
    days, heb = {}, {}
    for i in json.loads(f.read_text()).get("items", []):
        d = i["date"][:10]
        if i["category"] == "hebdate":
            heb[d] = i["title"] + ("  ·  " + i["hebrew"] if i.get("hebrew") else "")
            continue
        days.setdefault(d, []).append({
            "kind": "jewish", "title": i["title"], "sub": i.get("hebrew", ""),
            "hot": i["category"] == "holiday" and i.get("subcat") == "major",
        })
    return days, heb


# ---------------------------------------------------------------- international days
FIXED = {
    (1, 1): "New Year's Day", (1, 7): "Orthodox Christmas", (2, 14): "Valentine's Day",
    (3, 8): "International Women's Day", (4, 1): "April Fools' Day", (4, 22): "Earth Day",
    (5, 1): "International Workers' Day", (5, 9): "Victory Day", (6, 1): "International Children's Day",
    (10, 31): "Halloween", (12, 24): "Christmas Eve", (12, 25): "Christmas", (12, 31): "New Year's Eve",
}


def easter(y):  # anonymous gregorian algorithm
    a, b, c = y % 19, y // 100, y % 100
    d, e = b // 4, b % 4
    g = (8 * b + 13) // 25
    h = (19 * a + b - d - g + 15) % 30
    i, k = c // 4, c % 4
    l = (32 + 2 * e + 2 * i - h - k) % 7
    m = (a + 11 * h + 22 * l) // 451
    n = h + l - 7 * m + 114
    return dt.date(y, n // 31, n % 31 + 1)


def orthodox_easter(y):  # julian computus + 13 days
    a, b, c = y % 4, y % 7, y % 19
    d = (19 * c + 15) % 30
    e = (2 * a + 4 * b - d + 34) % 7
    m = (d + e + 114) // 31
    return dt.date(y, m, (d + e + 114) % 31 + 1) + dt.timedelta(days=13)


def intl(year):
    days = {}
    add = lambda d, t, hot=True: days.setdefault(d.isoformat(), []).append({"kind": "intl", "title": t, "hot": hot})
    for (m, d), t in FIXED.items():
        add(dt.date(year, m, d), t, t not in ("April Fools' Day", "Earth Day"))
    add(easter(year), "Easter")
    oe = orthodox_easter(year)
    add(oe, "Orthodox Easter" if oe != easter(year) else "Easter (Orthodox too)")
    # mother's day (2nd sunday of may), father's day (3rd sunday of june)
    may = dt.date(year, 5, 1)
    add(may + dt.timedelta(days=(6 - may.weekday()) % 7 + 7), "Mother's Day", False)
    jun = dt.date(year, 6, 1)
    add(jun + dt.timedelta(days=(6 - jun.weekday()) % 7 + 14), "Father's Day", False)
    return days


def sync():
    CACHE.mkdir(parents=True, exist_ok=True)
    today = dt.date.today()

    days, heb = {}, {}
    for y in (today.year - 1, today.year, today.year + 1):
        j, h = jewish(y)
        for d, lst in j.items():
            days.setdefault(d, []).extend(lst)
        heb.update(h)
        for d, lst in intl(y).items():
            days.setdefault(d, []).extend(lst)

    out = {
        "updated": dt.datetime.now().isoformat(timespec="seconds"),
        "days": dict(sorted(days.items())),
        "hebdate": heb,
    }
    tmp = OUT.with_suffix(".tmp")
    tmp.write_text(json.dumps(out, ensure_ascii=False))
    tmp.replace(OUT)
    print(f"cal: {len(days)} days")


if __name__ == "__main__":
    if sys.argv[1:] == ["sync"]:
        sync()
    else:
        print(__doc__)
        sys.exit(1)
