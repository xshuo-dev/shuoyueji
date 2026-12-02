"""Capture the four main tabs on the running emulator.

Pure adb (screencap) + fixed tab-bar geometry, no uiautomator text decoding, so
the Chinese UI never hits a cp936 encoding trap.
"""

from __future__ import annotations

import os
import pathlib
import subprocess
import sys
import time

ADB = os.path.join(
    os.environ.get("LOCALAPPDATA", ""),
    "Android", "Sdk", "platform-tools", "adb.exe",
)
SERIAL = os.environ.get("EMU_SERIAL", "emulator-5556")
PKG = "com.peakvision.between_us"


def adb(*args: str, timeout: int = 120) -> bytes:
    return subprocess.run(
        [ADB, "-s", SERIAL, *args],
        capture_output=True,
        timeout=timeout,
    ).stdout


def shot(path: pathlib.Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    data = adb("exec-out", "screencap", "-p")
    path.write_bytes(data)
    print(f"shot {path} {len(data)} bytes")


def tap(x: int, y: int) -> None:
    adb("shell", "input", "tap", str(x), str(y))


def size() -> tuple[int, int]:
    out = adb("shell", "wm", "size").decode("utf-8", "replace")
    w = h = 0
    for token in out.split():
        if "x" in token and token.replace("x", "").isdigit():
            w, h = (int(v) for v in token.split("x"))
    return w, h


def main() -> int:
    out = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "reports/ui21-after")
    prefix = sys.argv[2] if len(sys.argv) > 2 else ""
    w, h = size()
    print(f"screen {w}x{h}")
    # 4-tab bar: equal quarters, tap 46dp above the bottom edge.
    y = h - int(h * 0.055)
    xs = [int(w * (i + 0.5) / 4) for i in range(4)]
    names = ["01-home", "02-calendar", "03-plans", "04-us"]
    adb("shell", "am", "force-stop", PKG)
    adb("shell", "am", "start", "-n", f"{PKG}/.MainActivity")
    time.sleep(18)
    for i, (x, name) in enumerate(zip(xs, names)):
        if i > 0:
            tap(x, y)
            time.sleep(3.0)
        shot(out / f"{prefix}{name}.png")
    # a second pass for the plans notes sub-tab and settings is done separately
    return 0


if __name__ == "__main__":
    raise SystemExit(main())