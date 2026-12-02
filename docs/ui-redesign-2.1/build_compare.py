"""Build before/after comparison sheets and numeric visual metrics."""

import json
import os
from PIL import Image, ImageDraw

ROOT = r"F:\Between-Us"
BEFORE = os.path.join(ROOT, "docs", "ui-redesign-2.1", "screenshots", "before")
AFTER = os.path.join(ROOT, "docs", "ui-redesign-2.1", "screenshots", "after")
OUT = os.path.join(ROOT, "docs", "ui-redesign-2.1", "screenshots", "compare")
os.makedirs(OUT, exist_ok=True)

PAGES = ["01-home", "02-calendar", "03-plans", "04-us"]


def metrics(path):
    im = Image.open(path).convert("RGB")
    w, h = im.size
    small = im.resize((90, max(1, int(90 * h / w))))
    px = list(small.getdata())
    lum = [0.2126 * r + 0.7152 * g + 0.0722 * b for r, g, b in px]
    mean = sum(lum) / len(lum)
    var = sum((v - mean) ** 2 for v in lum) / len(lum)
    # unique quantised colours = how busy the frame is
    uniq = len({(r // 8, g // 8, b // 8) for r, g, b in px})
    return {"size": [w, h], "meanLum": round(mean, 1), "varLum": round(var), "uniqueColors": uniq}


report = {}
for page in PAGES:
    b = os.path.join(BEFORE, page + ".png")
    a = os.path.join(AFTER, page + ".png")
    report[page] = {"before": metrics(b), "after": metrics(a)}

    bi = Image.open(b).convert("RGB")
    ai = Image.open(a).convert("RGB")
    target_h = 900
    bi = bi.resize((int(bi.width * target_h / bi.height), target_h))
    ai = ai.resize((int(ai.width * target_h / ai.height), target_h))
    pad, label_h = 16, 34
    canvas = Image.new(
        "RGB",
        (bi.width + ai.width + pad * 3, target_h + label_h + pad * 2),
        (245, 241, 236),
    )
    canvas.paste(bi, (pad, pad + label_h))
    canvas.paste(ai, (pad * 2 + bi.width, pad + label_h))
    draw = ImageDraw.Draw(canvas)
    draw.text((pad, 10), "BEFORE (rejected 2.0/2.1 UI)", fill=(90, 76, 79))
    draw.text((pad * 2 + bi.width, 10), "AFTER (2.1 redesign)", fill=(122, 53, 67))
    canvas.save(os.path.join(OUT, page + "-compare.png"), optimize=True)
    print(page, report[page])

with open(os.path.join(OUT, "metrics.json"), "w", encoding="utf-8") as f:
    json.dump(report, f, ensure_ascii=False, indent=2)
print("wrote", os.path.join(OUT, "metrics.json"))