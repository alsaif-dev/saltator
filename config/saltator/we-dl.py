#!/usr/bin/env python3
"""Pull video wallpapers from the Wallpaper Engine Steam Workshop into ~/Pictures/Wallpapers/Animated.

Only "video" type items (mp4/webm) work as plain files; "scene" and "web" ones need the
Wallpaper Engine renderer (see linux-wallpaperengine) and are skipped.

Usage:
  we-dl.py <workshop url or id> [...]      download with steamcmd (needs a Steam account that
                                           owns Wallpaper Engine; anonymous login can't fetch it)
  we-dl.py --import                        copy video items the Steam client already downloaded
                                           (subscribe on the workshop page in Steam)
  we-dl.py --user NAME ...                 steam login name (else $STEAM_USER, else asked)
  we-dl.py --all ...                       also take items rated Questionable / Mature
                                           (by default only "Everyone" items are copied)
"""
import json
import os
import re
import shutil
import subprocess
import sys

APP = "431960"  # Wallpaper Engine
HOME = os.path.expanduser("~")
DEST = f"{HOME}/Pictures/Wallpapers/Animated"
ALL_RATINGS = False
VIDEO_EXT = (".mp4", ".webm", ".mkv", ".mov", ".gif")
# where steamcmd / the Steam client keep workshop content
ROOTS = [
    f"{HOME}/.local/share/Steam",
    f"{HOME}/.steam/steam",
    f"{HOME}/.steam/steamcmd",
    f"{HOME}/.steam/SteamApps/..",
    f"{HOME}/Steam",
    f"{HOME}/.var/app/com.valvesoftware.Steam/.local/share/Steam",
]


def content_dirs():
    seen = set()
    for r in ROOTS:
        for sub in ("steamapps", "SteamApps"):
            d = os.path.realpath(f"{r}/{sub}/workshop/content/{APP}")
            if os.path.isdir(d) and d not in seen:
                seen.add(d)
                yield d


def item_id(arg):
    m = re.search(r"id=(\d+)", arg) or re.fullmatch(r"\s*(\d+)\s*", arg)
    if not m:
        sys.exit(f"not a workshop id/url: {arg}")
    return m.group(1)


def slug(s):
    s = re.sub(r"[^\w\s-]", "", s, flags=re.UNICODE).strip().lower()
    return re.sub(r"[\s_-]+", "-", s)[:60] or "wallpaper"


def take(folder, wid):
    """Copy one downloaded item's video into DEST. Returns the new path or None."""
    meta = {}
    try:
        with open(f"{folder}/project.json", encoding="utf-8") as f:
            meta = json.load(f)
    except (OSError, ValueError):
        pass
    kind = str(meta.get("type", "")).lower()
    title = meta.get("title") or wid
    video = meta.get("file", "")
    rating = str(meta.get("contentrating", "")).strip() or "?"
    if not ALL_RATINGS and rating.lower() != "everyone":
        print(f"  skip {wid} '{title}': rated {rating}")
        return None
    if kind and kind != "video":
        print(f"  skip {wid} '{title}': {kind} wallpaper, not a video")
        return None
    if not video.lower().endswith(VIDEO_EXT):
        # some items don't fill in project.json: fall back to any video file in the folder
        video = next((f for f in sorted(os.listdir(folder)) if f.lower().endswith(VIDEO_EXT)), "")
        if not video:
            print(f"  skip {wid} '{title}': no video file")
            return None
    src = f"{folder}/{video}"
    ext = os.path.splitext(video)[1].lower()
    dst = f"{DEST}/{slug(title)}-{wid}{ext}"
    if os.path.exists(dst) and os.path.getsize(dst) == os.path.getsize(src):
        print(f"  have {os.path.basename(dst)}")
        return dst
    shutil.copy2(src, dst)
    print(f"  got  {os.path.basename(dst)}  ({os.path.getsize(dst) // 1048576} MB)")
    return dst


def steamcmd(ids, user):
    exe = shutil.which("steamcmd")
    if not exe:
        sys.exit("steamcmd not installed: paru -S steamcmd  (or use --import with the Steam client)")
    cmd = [exe, "+login", user]
    for i in ids:
        cmd += ["+workshop_download_item", APP, i, "validate"]
    cmd += ["+quit"]
    # interactive so steamcmd can ask for the password / Steam Guard code
    subprocess.run(cmd)


def main():
    args = sys.argv[1:]
    if not args or args[0] in ("-h", "--help"):
        print(__doc__.strip())
        return
    global ALL_RATINGS
    if "--all" in args:
        ALL_RATINGS = True
        args.remove("--all")
    os.makedirs(DEST, exist_ok=True)
    got = []

    if args[0] == "--import":
        for d in content_dirs():
            print(f"from {d}")
            for wid in sorted(os.listdir(d)):
                if os.path.isdir(f"{d}/{wid}"):
                    got.append(take(f"{d}/{wid}", wid))
    else:
        user = os.environ.get("STEAM_USER", "")
        if args[0] == "--user":
            user, args = args[1], args[2:]
        user = user or input("steam login: ").strip()
        ids = [item_id(a) for a in args]
        steamcmd(ids, user)
        for wid in ids:
            folder = next((f"{d}/{wid}" for d in content_dirs() if os.path.isdir(f"{d}/{wid}")), None)
            if not folder:
                print(f"  fail {wid}: not downloaded (wrong account / doesn't own Wallpaper Engine?)")
                continue
            got.append(take(folder, wid))

    if any(got):
        # thumbnails for the picker's animated tab
        subprocess.run(["saltator", "thumbs"])
        print(f"done -> {DEST}  (open the picker: Mod+Shift+W, then C or the 'animated' button)")


if __name__ == "__main__":
    main()
