"""Final metrics for the 2.1.1 evidence set (device + offscreen renders)."""

import json
import os

from PIL import Image

ROOT = r"F:\Between-Us"
SHOTS = os.path.join(ROOT, "docs", "ui-redesign-2.1.1", "screenshots")
RENDERED = os.path.join(SHOTS, "rendered")
BASE = os.path.join(ROOT, "docs", "ui-redesign-2.1", "screenshots", "after")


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
    return {"size": [w, h], "meanLum": round(mean, 1), "varLum": round(var), "bands": bands}


out = {"device": {}, "rendered": {}}
for name in sorted(os.listdir(SHOTS)):
    if name.endswith(".png"):
        out["device"][name] = metrics(os.path.join(SHOTS, name))
for name in sorted(os.listdir(RENDERED)):
    if name.endswith(".png"):
        out["rendered"][name] = metrics(os.path.join(RENDERED, name))

for group, items in out.items():
    print(f"## {group}")
    for k, v in items.items():
        print(f"  {k}: {v}")

with open(os.path.join(SHOTS, "metrics.json"), "w", encoding="utf-8") as f:
    json.dump(out, f, ensure_ascii=False, indent=2)
print("wrote metrics.json")