"""Fast four-tab capture, resilient to emulator restarts.

Usage:
  python capture_fast.py <out_dir> [tab_index ...]

tab_index: 0=home 1=calendar 2=plans 3=us. Omit to capture all four.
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
NAMES = ["01-home", "02-calendar", "03-plans", "04-us"]


def adb(*args: str, timeout: int = 90) -> bytes:
    try:
        return subprocess.run(
            [ADB, "-s", SERIAL, *args], capture_output=True, timeout=timeout
        ).stdout
    except subprocess.TimeoutExpired:
        print(f"  timeout: adb {' '.join(args)}")
        return b""


def alive() -> bool:
    return SERIAL.encode() in adb("devices")


def size() -> tuple[int, int]:
    out = adb("shell", "wm", "size").decode("utf-8", "replace")
    for token in out.split():
        if "x" in token and token.replace("x", "").isdigit():
            w, h = (int(v) for v in token.split("x"))
            return w, h
    return 720, 1280


def shot(path: pathlib.Path) -> bool:
    data = adb("exec-out", "screencap", "-p")
    if len(data) < 20000:
        print(f"  EMPTY shot {path.name} ({len(data)} bytes)")
        return False
    path.write_bytes(data)
    print(f"  shot {path.name} {len(data)} bytes")
    return True


def main() -> int:
    out = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "reports/ui21-after")
    wanted = [int(v) for v in sys.argv[2:]] or [0, 1, 2, 3]
    w, h = size()
    y = h - int(h * 0.055)
    xs = [int(w * (i + 0.5) / 4) for i in range(4)]
    print(f"screen {w}x{h}, tabs at {xs} y={y}")

    adb("shell", "am", "force-stop", PKG)
    adb("shell", "am", "start", "-n", f"{PKG}/.MainActivity")
    time.sleep(9)

    current = 0
    for idx in wanted:
        if not alive():
            print("device lost, stopping")
            return 2
        if idx != current:
            adb("shell", "input", "tap", str(xs[idx]), str(y))
            current = idx
            time.sleep(1.4)
        shot(out / f"{NAMES[idx]}.png")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())