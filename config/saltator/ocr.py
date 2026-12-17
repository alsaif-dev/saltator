#!/usr/bin/env python3
# text from an image for `saltator scan text` / `saltator ocr`: tesseract with every installed language, run on a few
# prepared copies at once (as is, 2x gray, white-text-on-dark inverted, un-slanted for italic thumbnail
# fonts); keeps the copy whose words tesseract is most sure of. models: ~/.local/share/tessdata if there
import csv
import io
import os
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

# name -> magick operators
VARIANTS = {
    "plain": [],
    "gray": ["-resize", "200%", "-colorspace", "gray"],
    "dark": ["-resize", "200%", "-colorspace", "gray", "-threshold", "70%", "-negate"],
    "light": ["-resize", "200%", "-colorspace", "gray", "-threshold", "50%"],
    "slant": ["-resize", "200%", "-colorspace", "gray", "-background", "black", "-shear", "15x0", "-threshold", "70%", "-negate"],
    "slant-big": ["-resize", "300%", "-colorspace", "gray", "-background", "black", "-shear", "12x0", "-threshold", "60%", "-negate"],
}
# how much each copy was enlarged (line positions are mapped back to the source)
SCALE = {"plain": 1, "slant-big": 3}


def env():
    e = dict(os.environ)
    user = os.path.expanduser("~/.local/share/tessdata")
    if os.path.isdir(user) and any(f.endswith(".traineddata") for f in os.listdir(user)):
        e["TESSDATA_PREFIX"] = user
    return e


def langs(e):
    out = subprocess.run(["tesseract", "--list-langs"], capture_output=True, text=True, env=e).stdout
    have = [l.strip() for l in out.splitlines()[1:] if l.strip() and l.strip() != "osd"]
    return "+".join(have) or "eng"


def good(word, conf):
    """a word that counts: 3+ letters, one alphabet ("BPAY3EP"-style mixes are misreads)"""
    letters = sum(c.isalnum() for c in word)
    cyr = any("\u0400" <= c <= "\u04ff" for c in word)
    lat = any("a" <= c.lower() <= "z" for c in word)
    return letters >= 3 and not (cyr and lat)


class Line:
    def __init__(self, top, bottom, words, confs):
        self.top, self.bottom, self.words = top, bottom, words
        self.conf = sum(confs) / len(confs)
        self.score = sum((c / 100) ** 2 * sum(ch.isalnum() for ch in w) ** 1.3 for w, c in zip(words, confs) if good(w, c))


def read(src, ops, scale, tmp, name, lang, e):
    """best page layout for one prepared copy: (score, [(top, conf, [words])]) with top in source px"""
    img = src
    if ops:
        img = os.path.join(tmp, name + ".png")
        if subprocess.run(["magick", src, *ops, img], capture_output=True).returncode:
            return 0, []
    best = (0, [])
    for psm in ("3", "6"):
        tsv = subprocess.run(["tesseract", img, "-", "-l", lang, "--psm", psm, "-c", "tessedit_create_tsv=1"],
                             capture_output=True, text=True, env=e).stdout
        lines, score = {}, 0.0
        for row in csv.DictReader(io.StringIO(tsv), delimiter="\t", quoting=csv.QUOTE_NONE):
            word, conf = (row.get("text") or "").strip(), float(row.get("conf") or -1)
            letters = sum(c.isalnum() for c in word)
            # crumbs (stray marks read as "|", "ь", "©", "[=]") stay out of the text
            if not word or conf < 0 or not letters or (conf < 45 and letters < 3):
                continue
            key = (row["block_num"], row["par_num"], row["line_num"])
            top, h = int(row["top"]) / scale, int(row["height"]) / scale
            ln = lines.setdefault(key, [top, top + h, [], []])
            ln[0], ln[1] = min(ln[0], top), max(ln[1], top + h)
            ln[2].append(word)
            ln[3].append(conf)
            # long, sure words decide which copy wins
            if good(word, conf):
                score += (conf / 100) ** 2 * letters ** 1.3
        out = [Line(t, b, ws, cs) for t, b, ws, cs in lines.values()]
        if score > best[0]:
            best = (score, out)
    return best


def main():
    if len(sys.argv) < 2:
        sys.exit("ocr.py IMAGE")
    src, e = sys.argv[1], env()
    lang = langs(e)
    with tempfile.TemporaryDirectory() as tmp, ThreadPoolExecutor(len(VARIANTS)) as pool:
        jobs = [pool.submit(read, src, ops, SCALE.get(name, 2 if ops else 1), tmp, name, lang, e)
                for name, ops in VARIANTS.items()]
        runs = sorted((j.result() for j in jobs), key=lambda r: -r[0])
    if not runs or runs[0][0] <= 0:
        return
    # lines from every copy compete by position: where lines overlap, the better read wins (a big slanted
    # headline and a small caption usually read best from different copies). no real words + unsure = noise
    picked = []
    for _, lines in runs:
        for ln in lines:
            # no real words: only short numbers / times etc. that it's sure of
            if ln.score <= 0 and not (ln.conf >= 85 and any(ch.isdigit() for w in ln.words for ch in w)):
                continue
            # a piece of a word already there ("НЫЙ" of "ИДЕАЛЬНЫЙ")
            have = " ".join(w for p in picked for w in p.words).lower()
            if all(w.lower().strip(",.!?:;«»\"'‚") in have for w in ln.words if good(w, 0)) and ln.score > 0:
                continue
            # same line read by another copy: centers close together (slanted big text has tall, overlapping boxes)
            mid = (ln.top + ln.bottom) / 2
            clash = [p for p in picked
                     if abs((p.top + p.bottom) / 2 - mid) < 0.35 * min(p.bottom - p.top, ln.bottom - ln.top)]
            if all(ln.score > p.score for p in clash):
                picked = [p for p in picked if p not in clash] + [ln]
    picked.sort(key=lambda l: l.top)
    # stray marks at line edges ("‚ИДЕАЛЬНЫЙ", "word |")
    print("\n".join(" ".join(l.words).strip("‚„|_~ ") for l in picked))


main()
