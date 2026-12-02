"""Build UI 2.2.1 refinement evidence and metrics."""

from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
BEFORE = ROOT / "docs" / "ui-2.2" / "screenshots"
AFTER = ROOT / "docs" / "ui-2.2.1" / "screenshots"
COMPARE = AFTER / "compare"
PAGES = ["home", "calendar", "plans", "us"]


def metrics(path: Path) -> dict:
    im = Image.open(path).convert("RGB")
    w, h = im.size
    small = im.resize((90, max(1, round(90 * h / w))))
    px = np.asarray(small, dtype=np.float32)
    lum = px[:, :, 0] * 0.2126 + px[:, :, 1] * 0.7152 + px[:, :, 2] * 0.0722
    return {
        "size": [w, h],
        "meanLum": round(float(lum.mean()), 1),
        "varLum": round(float(lum.var()), 1),
        "bands": [round(float(part.mean()), 1) for part in np.array_split(lum, 5)],
    }


def sheet(before: Path, after: Path, out: Path, page: str, mode: str) -> None:
    height = 900
    a = Image.open(before).convert("RGB")
    b = Image.open(after).convert("RGB")
    a = a.resize((round(a.width * height / a.height), height))
    b = b.resize((round(b.width * height / b.height), height))
    pad, label = 16, 34
    canvas = Image.new("RGB", (a.width + b.width + pad * 3, height + label + pad * 2), (245, 241, 236))
    canvas.paste(a, (pad, pad + label))
    canvas.paste(b, (pad * 2 + a.width, pad + label))
    draw = ImageDraw.Draw(canvas)
    draw.text((pad, 10), f"UI 2.2 baseline - {page} {mode}", fill=(90, 76, 79))
    draw.text((pad * 2 + a.width, 10), f"UI 2.2.1 - {page} {mode}", fill=(122, 53, 67))
    canvas.save(out, optimize=True)


def main() -> None:
    result = {}
    for page in PAGES:
        result[page] = {}
        for mode in ("light", "dark"):
            before = BEFORE / f"{page}-{mode}.png"
            after = AFTER / f"{page}-{mode}.png"
            if not before.exists() or not after.exists():
                raise FileNotFoundError(f"missing evidence: {before} / {after}")
            result[page][mode] = {
                "before": metrics(before),
                "after": metrics(after),
            }
            out = COMPARE / f"{page}-{mode}.png"
            out.parent.mkdir(parents=True, exist_ok=True)
            sheet(before, after, out, page, mode)
    out = AFTER / "metrics.json"
    out.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(result, ensure_ascii=False, indent=2))
    print("wrote", out)


if __name__ == "__main__":
    main()
