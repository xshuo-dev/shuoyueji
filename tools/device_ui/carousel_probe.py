#!/usr/bin/env python3
"""Sample the home hero while the cover carousel runs and report switch times.

The carousel has no semantics label for the active page, so identity is read
from pixels: crop a stable band of the hero, average its RGB, and treat a
sustained colour jump as a page switch. Test photos are flat pastel images
(pink / green / blue), so this is far less brittle than diffing whole frames
that also carry petals and text animations.

Usage:
  python tools/device_ui/carousel_probe.py -s emulator-5554 --seconds 17 \
      --out docs/agent_handoff/v016c_evidence/carousel_5554_auto.csv
"""

from __future__ import annotations

import argparse
import csv
import io
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from adb_ui import Device  # noqa: E402


def mean_rgb(png: bytes, crop: tuple[int, int, int, int]) -> tuple[float, float, float]:
    with Image.open(io.BytesIO(png)) as image:
        band = image.convert("RGB").crop(crop)
        array = np.asarray(band, dtype=np.float32)
    return tuple(float(v) for v in array.reshape(-1, 3).mean(axis=0))  # type: ignore[return-value]


def distance(a, b) -> float:
    return float(np.linalg.norm(np.subtract(a, b)))


def segments(samples, threshold: float, min_gap: float):
    """Merge consecutive frames of the same photo into (start, end, rgb) runs."""
    runs = []
    for stamp, rgb in samples:
        if runs and distance(runs[-1]["rgb"], rgb) < threshold:
            run = runs[-1]
            run["end"] = stamp
            run["count"] += 1
            run["rgb"] = tuple(
                (run["rgb"][i] * (run["count"] - 1) + rgb[i]) / run["count"] for i in range(3)
            )
        else:
            runs.append({"start": stamp, "end": stamp, "rgb": rgb, "count": 1})
    # A switch shows up as a very short run between two stable ones; drop those.
    stable = [run for run in runs if run["end"] - run["start"] >= min_gap]
    return stable


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("-s", "--serial", default="emulator-5554")
    parser.add_argument("--seconds", type=float, default=17)
    parser.add_argument("--interval", type=float, default=0.35)
    parser.add_argument("--crop", default="120,620,960,900")
    parser.add_argument("--out", default="")
    parser.add_argument("--shots", default="", help="optional directory for every frame")
    parser.add_argument("--threshold", type=float, default=18)
    parser.add_argument("--min-run", type=float, default=0.9)
    args = parser.parse_args()

    crop = tuple(int(part) for part in args.crop.split(","))
    device = Device(args.serial)
    shots = Path(args.shots) if args.shots else None
    if shots:
        shots.mkdir(parents=True, exist_ok=True)

    started = time.monotonic()
    samples: list[tuple[float, tuple[float, float, float]]] = []
    saved: list[str] = []
    while time.monotonic() - started < args.seconds:
        stamp = round(time.monotonic() - started, 2)
        png = device.run(["exec-out", "screencap", "-p"]).stdout
        rgb = mean_rgb(png, crop)
        samples.append((stamp, rgb))
        if shots:
            name = shots / f"t{stamp:05.2f}.png"
            name.write_bytes(png)
            saved.append(str(name))
        print(f"{stamp:6.2f}s  rgb=({rgb[0]:5.1f},{rgb[1]:5.1f},{rgb[2]:5.1f})", flush=True)
        time.sleep(max(0.0, args.interval - (time.monotonic() - started - stamp)))

    runs = segments(samples, args.threshold, args.min_run)
    print("\n=== stable segments ===")
    for index, run in enumerate(runs, 1):
        r, g, b = run["rgb"]
        print(
            f"{index}: {run['start']:5.2f}s → {run['end']:5.2f}s "
            f"({run['end'] - run['start']:4.1f}s) rgb=({r:5.1f},{g:5.1f},{b:5.1f})"
        )
    if len(runs) > 1:
        print("\n=== switch times ===")
        for previous, current in zip(runs, runs[1:]):
            print(f"{previous['end']:5.2f}s → {current['start']:5.2f}s")

    if args.out:
        target = Path(args.out)
        target.parent.mkdir(parents=True, exist_ok=True)
        with target.open("w", newline="", encoding="utf-8") as handle:
            writer = csv.writer(handle)
            writer.writerow(["seconds", "r", "g", "b", "screenshot"])
            for (stamp, rgb), name in zip(samples, saved or [""] * len(samples)):
                writer.writerow([stamp, f"{rgb[0]:.1f}", f"{rgb[1]:.1f}", f"{rgb[2]:.1f}", name])
        print(f"\nwrote {target}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
