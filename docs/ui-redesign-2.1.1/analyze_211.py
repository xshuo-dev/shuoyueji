"""2.1.1 screenshot sanity metrics + 2.1 vs 2.1.1 comparison sheets."""

import json
import os

from PIL import Image, ImageDraw

ROOT = r"F:\Between-Us"
NEW = os.path.join(ROOT, "docs", "ui-redesign-2.1.1", "screenshots")
OLD = os.path.join(ROOT, "docs", "ui-redesign-2.1", "screenshots", "after")
CMP = os.path.join(NEW, "compare")
os.makedirs(CMP, exist_ok=True)


def metrics(path):
    im = Image.open(path).convert("RGB")
    w, h = im.size
    small = im.resize((90, max(1, int(90 * h / w))))
    px = list(small.getdata())
    lum = [0.2126 * r + 0.7152 * g + 0.0722 * b for r, g, b in px]
    mean = sum(lum) / len(lum)
    var = sum((v - mean) ** 2 for v in lum) / len(lum)
    bands = []
    for i in range(5):
        seg = lum[i * len(lum) // 5:(i + 1) * len(lum) // 5]
        bands.append(round(sum(seg) / len(seg)))
    return {
        "size": [w, h],
        "meanLum": round(mean, 1),
        "varLum": round(var),
        "bands": bands,
    }


def sheet(a_path, b_path, out_path, left_label, right_label, height=900):
    a = Image.open(a_path).convert("RGB")
    b = Image.open(b_path).convert("RGB")
    a = a.resize((int(a.width * height / a.height), height))
    b = b.resize((int(b.width * height / b.height), height))
    pad, label = 16, 34
    canvas = Image.new("RGB", (a.width + b.width + pad * 3, height + label + pad * 2), (245, 241, 236))
    canvas.paste(a, (pad, pad + label))
    canvas.paste(b, (pad * 2 + a.width, pad + label))
    draw = ImageDraw.Draw(canvas)
    draw.text((pad, 10), left_label, fill=(90, 76, 79))
    draw.text((pad * 2 + a.width, 10), right_label, fill=(122, 53, 67))
    canvas.save(out_path, optimize=True)


result = {}
for f in sorted(os.listdir(NEW)):
    if f.endswith(".png"):
        result[f] = metrics(os.path.join(NEW, f))
        print(f, result[f])

pairs = [
    ("01-home.png", "light-home.png", "home-2.1-vs-2.1.1.png", "2.1", "2.1.1"),
    ("02-calendar.png", "light-calendar.png", "calendar-2.1-vs-2.1.1.png", "2.1", "2.1.1"),
]
for old, new, out, ll, rl in pairs:
    sheet(os.path.join(OLD, old), os.path.join(NEW, new), os.path.join(CMP, out), ll, rl)
    print("sheet", out)

with open(os.path.join(NEW, "metrics.json"), "w", encoding="utf-8") as f:
    json.dump(result, f, ensure_ascii=False, indent=2)