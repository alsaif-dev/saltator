#!/usr/bin/env python3
# auto erase for desktop / lock cards: what's in front on the wallpaper, as a mask, so the bar can draw it over
# clocks like the iOS depth effect. cutout.py <wall.png> <out.png> [kind]
#   anime    = isnet-anime: drawn characters
#   photo    = isnet-general-use: anything that clearly stands out (people, a train, a car)
#   depth:N  = Depth Anything v2 small: everything nearer than N (0 = only the very front .. 100 = almost all);
#              depth alone picks N itself (Otsu: where near and far split). For landscapes, where nothing stands out
#   auto     = anime, else photo, else depth
# Runs in its own venv (`saltator cutout-setup`); models land in ~/.rembg (~170 MB each, depth ~100 MB).
# out.png = white with the mask as alpha, same size as wall.png. Prints {"used": kind, "level": N} on stdout.
# Exit 4 = nothing found (empty mask)
import hashlib
import json
import os
import sys
import urllib.request

DEPTH_URL = "https://huggingface.co/onnx-community/depth-anything-v2-small/resolve/main/onnx/model.onnx"
VERSION = 2
CACHE = os.path.expanduser("~/.cache/saltator/cutout")


def depth_map(img, src):
    """near = 1.0, float32 at the model's size (~1036 wide), cached per wall.png: the slider only re-cuts it"""
    import numpy as np
    key = os.path.join(CACHE, "depth-" + hashlib.md5(os.path.abspath(src).encode()).hexdigest() + ".npy")
    if os.path.exists(key) and os.path.getmtime(key) >= os.path.getmtime(src):
        return np.load(key)
    from PIL import Image
    import onnxruntime as ort
    model = os.path.expanduser("~/.rembg/models/depth/model.onnx")
    if not os.path.exists(model):
        os.makedirs(os.path.dirname(model), exist_ok=True)
        urllib.request.urlretrieve(DEPTH_URL, model + ".part")
        os.replace(model + ".part", model)
    sess = ort.InferenceSession(model, providers=["CPUExecutionProvider"])
    # sides multiples of 14 at about the wall's shape; bigger = finer edges, ~1.5 s on a laptop CPU
    w = 1036
    h = max(14, round(w * img.height / img.width / 14) * 14)
    x = np.asarray(img.resize((w, h), Image.BICUBIC), dtype=np.float32) / 255
    x = ((x - [0.485, 0.456, 0.406]) / [0.229, 0.224, 0.225]).transpose(2, 0, 1)[None].astype(np.float32)
    d = sess.run(None, {sess.get_inputs()[0].name: x})[0][0]
    d = ((d - d.min()) / (d.max() - d.min() + 1e-6)).astype(np.float32)
    os.makedirs(CACHE, exist_ok=True)
    np.save(key + ".tmp.npy", d)
    os.replace(key + ".tmp.npy", key)
    return d


def otsu(gray):
    hist = gray.histogram()
    total = sum(hist)
    sum_all = sum(i * h for i, h in enumerate(hist))
    best, best_t, w_b, sum_b = 0, 128, 0, 0
    for t in range(256):
        w_b += hist[t]
        if not w_b or w_b == total:
            continue
        sum_b += t * hist[t]
        m_b = sum_b / w_b
        m_f = (sum_all - sum_b) / (total - w_b)
        between = w_b * (total - w_b) * (m_b - m_f) ** 2
        if between > best:
            best, best_t = between, t
    return best_t


def by_depth(img, src, level):
    import numpy as np
    from PIL import Image, ImageFilter
    d = depth_map(img, src)
    if level is None:
        level = round(100 - otsu(Image.fromarray((d * 255).astype(np.uint8))) * 100 / 255)
    # level 0 = only the very front .. 100 = nearly everything
    t = 1 - level / 100
    # cut at the model's size from the float depth (no 8-bit steps), a soft ramp a few depth units wide
    lo = np.clip((d - t) / 0.03 + 0.5, 0, 1)
    m = Image.fromarray((lo * 255).astype(np.uint8)).resize(img.size, Image.LANCZOS)
    # round the outline: blur, then pull it back to a crisp but antialiased edge
    m = m.filter(ImageFilter.GaussianBlur(3))
    m = m.point(lambda v: max(0, min(255, (v - 128) * 3 + 128)))
    return m, level


def by_model(img, model):
    from rembg import new_session, remove
    mask = remove(img, session=new_session(model), only_mask=True).convert("L")
    hist = mask.histogram()
    # a model that's sure marks its subject near-white; a grey haze is a guess that would only fade the clock
    if sum(hist[220:]) / sum(hist) < 0.01:
        return None
    return mask.point(lambda v: max(0, min(255, (v - 90) * 255 // 70)))


def with_ink(mask, img, reach=8):
    """drawn characters: the model often stops in the middle of the black outline, which leaves it dashed on top of a
    bright clock. Take in the dark line pixels right next to the mask, a few steps outwards"""
    import numpy as np
    from PIL import Image, ImageFilter
    m = np.asarray(mask, dtype=np.float32) / 255
    lum = np.asarray(img.convert("L"), dtype=np.float32)
    # a line is darker than what's on both sides of it (closing minus the picture); a dark background is not
    closed = np.asarray(img.convert("L").filter(ImageFilter.MaxFilter(11)).filter(ImageFilter.MinFilter(11)), dtype=np.float32)
    ink = np.clip((80 - lum) / 52, 0, 1) * np.clip((closed - lum - 14) / 16, 0, 1)
    for _ in range(reach):
        p = np.pad(m, 1, mode="edge")
        near = np.max([p[1:-1, 1:-1], p[:-2, 1:-1], p[2:, 1:-1], p[1:-1, :-2], p[1:-1, 2:]], axis=0)
        m = np.maximum(m, np.where(near > 0.2, ink, 0))
    return Image.fromarray((m * 255).astype(np.uint8))


def main():
    src, out = sys.argv[1], sys.argv[2]
    kind = sys.argv[3] if len(sys.argv) > 3 else "auto"
    meta = out + ".json"
    if os.path.exists(out) and os.path.exists(meta) and os.path.getmtime(out) >= os.path.getmtime(src):
        info = json.load(open(meta))
        # drawn characters cut before the outline fix: once more
        if info.get("used") != "anime" or info.get("v") == VERSION:
            print(json.dumps(info))
            return 0 if info.get("used") else 4
    try:
        from PIL import Image
        import rembg  # noqa: F401
    except ImportError:
        print("rembg missing: run saltator cutout-setup", file=sys.stderr)
        return 3
    try:
        os.nice(10)
    except OSError:
        pass
    img = Image.open(src).convert("RGB")
    mask, used, level = None, "", None
    if kind.startswith("depth"):
        n = kind.split(":", 1)[1] if ":" in kind else ""
        mask, level = by_depth(img, src, max(0, min(100, int(n))) if n.isdigit() else None)
        used = "depth"
    else:
        for k, model in (("anime", "isnet-anime"), ("photo", "isnet-general-use")):
            if kind in (k, "auto"):
                mask = by_model(img, model)
                if mask is not None:
                    used = k
                    if k == "anime":
                        mask = with_ink(mask, img)
                    break
        if mask is None and kind == "auto":
            mask, level = by_depth(img, src, None)
            used = "depth"
    if mask is None:
        mask = Image.new("L", img.size, 0)
    res = Image.new("RGBA", img.size, (255, 255, 255, 0))
    res.putalpha(mask)
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    res.save(out + ".tmp.png")
    os.replace(out + ".tmp.png", out)
    info = {"used": used, "level": level, "v": VERSION}
    with open(meta, "w") as f:
        json.dump(info, f)
    print(json.dumps(info))
    return 0 if used else 4


if __name__ == "__main__":
    sys.exit(main())
