"""Capture the four main tabs with measured phase timings.

Replaces the old fixed-sleep sequence:
  * waits until the shell is actually visible instead of sleeping 20-45s,
  * uses a 1.2s settle per tab instead of 4s,
  * prints startup / tap / screenshot timings.

Usage:
  python tools/device_ui/capture_scene_pages.py -s emulator-5554 -o docs/.../art_final
"""

from __future__ import annotations

import argparse
import os
import pathlib
import shutil
import subprocess
import time

PKG = "com.peakvision.between_us"
ACTIVITY = f"{PKG}/.MainActivity"


def adb_path() -> str:
    override = os.environ.get("ADB")
    if override:
        return override
    found = shutil.which("adb")
    if found:
        return found
    local = os.environ.get("LOCALAPPDATA", "")
    candidate = pathlib.Path(local) / "Android" / "Sdk" / "platform-tools" / "adb.exe"
    return str(candidate)


ADB = adb_path()


def adb(serial: str, *args: str, timeout: int = 120) -> subprocess.CompletedProcess:
    return subprocess.run(
        [ADB, "-s", serial, *args],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
    )


def screen_size(serial: str) -> tuple[int, int]:
    out = adb(serial, "shell", "wm", "size").stdout
    # Physical size: 1080x2400
    for token in out.split():
        if "x" in token and token.replace("x", "").isdigit():
            width, height = token.split("x")
            return int(width), int(height)
    return 1080, 2400


def shell_visible(serial: str) -> bool:
    adb(serial, "shell", "uiautomator", "dump", "/sdcard/ui.xml", timeout=20)
    xml = adb(serial, "shell", "cat", "/sdcard/ui.xml", timeout=20).stdout
    return "首页" in xml and "计划笔记" in xml


def wait_for_shell(serial: str, timeout: float = 90) -> float:
    started = time.time()
    while time.time() - started < timeout:
        if shell_visible(serial):
            return time.time() - started
        time.sleep(1.0)
    raise SystemExit(f"shell not visible after {timeout:.0f}s on {serial}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--serial", "-s", default="emulator-5554")
    parser.add_argument("--output", "-o", required=True)
    parser.add_argument("--timeout", type=float, default=90)
    args = parser.parse_args()

    output = pathlib.Path(args.output)
    output.mkdir(parents=True, exist_ok=True)
    width, height = screen_size(args.serial)
    labels = ["home", "calendar", "notes", "us"]
    start_y = int(height * 0.94)

    launch_started = time.time()
    adb(args.serial, "shell", "am", "start", "-n", ACTIVITY, timeout=30)
    startup = wait_for_shell(args.serial, args.timeout)
    print(f"startup_s={startup:.1f} total_from_launch={time.time() - launch_started:.1f}")

    for index, label in enumerate(labels):
        x = int(width * (2 * index + 1) / (2 * len(labels)))
        tap_started = time.time()
        adb(args.serial, "shell", "input", "tap", str(x), str(start_y))
        time.sleep(1.2)
        shot_started = time.time()
        path = output / f"{label}.png"
        with path.open("wb") as handle:
            subprocess.run(
                [ADB, "-s", args.serial, "exec-out", "screencap", "-p"],
                stdout=handle,
                timeout=30,
            )
        print(
            f"{label}: settle_s={1.2:.1f} "
            f"screenshot_s={time.time() - shot_started:.2f} "
            f"round_s={time.time() - tap_started:.1f}"
        )


if __name__ == "__main__":
    main()
