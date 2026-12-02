"""Encode real Ambient 3.0 frame sequences and measure visual evidence."""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
DOCS = ROOT / "docs" / "ambient-background-3"
SHOTS = DOCS / "screenshots"
BEFORE = SHOTS / "before-2.1.1"
FRAMES = SHOTS / "frames"
VIDEOS = DOCS / "videos"
COMPARE = SHOTS / "compare"
PAGES = ["home", "calendar", "plans", "us"]


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def metrics(path: Path) -> dict:
    im = Image.open(path).convert("RGB")
    w, h = im.size
    small = im.resize((90, max(1, round(90 * h / w))))
    px = np.asarray(small, dtype=np.float32)
    lum = px[:, :, 0] * 0.2126 + px[:, :, 1] * 0.7152 + px[:, :, 2] * 0.0722
    bands = [round(float(part.mean()), 1) for part in np.array_split(lum, 5)]
    return {
        "size": [w, h],
        "meanLum": round(float(lum.mean()), 1),
        "varLum": round(float(lum.var()), 1),
        "bands": bands,
    }


def changed_ratio(a: Path, b: Path) -> float:
    ia = cv2.imread(str(a))
    ib = cv2.imread(str(b))
    if ia is None or ib is None or ia.shape != ib.shape:
        return -1.0
    ia = cv2.resize(ia, (180, 320), interpolation=cv2.INTER_AREA)
    ib = cv2.resize(ib, (180, 320), interpolation=cv2.INTER_AREA)
    diff = cv2.absdiff(ia, ib)
    mask = diff.sum(axis=2) > 24
    return float(mask.mean() * 100)


def sheet(before: Path, after: Path, out: Path, page: str) -> None:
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
    draw.text((pad, 10), f"UI 2.1.1 - {page}", fill=(90, 76, 79))
    draw.text((pad * 2 + a.width, 10), f"Ambient 3.0 - {page}", fill=(122, 53, 67))
    canvas.save(out, optimize=True)


def encode(page: str) -> dict:
    files = sorted((FRAMES / page).glob("*.png"))
    if len(files) != 24:
        raise RuntimeError(f"{page}: expected 24 frames, got {len(files)}")
    first = cv2.imread(str(files[0]))
    height, width = first.shape[:2]
    VIDEOS.mkdir(parents=True, exist_ok=True)
    out = VIDEOS / f"{page}-motion.mp4"
    writer = cv2.VideoWriter(
        str(out), cv2.VideoWriter_fourcc(*"mp4v"), 4.0, (width, height)
    )
    for path in files:
        writer.write(cv2.imread(str(path)))
    writer.release()
    ratios = [changed_ratio(a, b) for a, b in zip(files, files[1:])]
    return {
        "frames": len(files),
        "fps": 4,
        "seconds": 6,
        "video": str(out.relative_to(ROOT)).replace("\\", "/"),
        "videoBytes": out.stat().st_size,
        "meanChangedPixelsPct": round(float(np.mean(ratios)), 3),
        "maxChangedPixelsPct": round(float(np.max(ratios)), 3),
        "nonzeroTransitions": sum(r > 0 for r in ratios),
    }


def main() -> None:
    result = {"pages": {}, "motion": {}, "motionOff": {}, "compare": {}}
    for page in PAGES:
        result["pages"][page] = {}
        for mode in ("light", "dark"):
            after = SHOTS / f"{page}-{mode}.png"
            before = BEFORE / f"{page}-{mode}.png"
            result["pages"][page][mode] = {
                "before": metrics(before),
                "after": metrics(after),
            }
            out = COMPARE / f"{page}-{mode}.png"
            out.parent.mkdir(parents=True, exist_ok=True)
            sheet(before, after, out, f"{page} {mode}")
        off = SHOTS / f"{page}-motion-off.png"
        later = SHOTS / f"{page}-motion-off-later.png"
        result["motionOff"][page] = {
            "identicalBytes": sha(off) == sha(later),
            "changedPixelsPct": round(changed_ratio(off, later), 4),
            "screenshot": str(off.relative_to(ROOT)).replace("\\", "/"),
        }
        result["motion"][page] = encode(page)
        result["compare"][page] = str((COMPARE / f"{page}-light.png").relative_to(ROOT)).replace("\\", "/")

    out = DOCS / "verification.json"
    out.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(result, ensure_ascii=False, indent=2))
    print("wrote", out)


if __name__ == "__main__":
    main()
