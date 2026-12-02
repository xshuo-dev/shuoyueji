#!/usr/bin/env python3
"""Byte-safe ADB + uiautomator driver for 烁悦纪 device checks.

Why this exists
---------------
`adb` emits UTF-8 XML. On a zh-CN Windows host Python's default text decode
is cp936 (GBK), so ``subprocess.run(..., text=True)`` or ``bytes.decode()``
raises ``UnicodeDecodeError: 'gbk' codec can't decode byte ...`` as soon as a
node carries Chinese text. The fix is to keep everything as ``bytes`` and let
``xml.etree.ElementTree.fromstring`` honour the XML declaration.

Rules kept here on purpose:
  * never decode adb output as text;
  * never pass ``errors='ignore'`` (that silently corrupts the tree);
  * bounded retries for empty/failed dumps, with the raw XML kept on failure;
  * locate widgets by text / content-desc / resource-id / class + bounds,
    never by hard-coded pixels alone.

Usage (from repo root):
  python tools/device_ui/adb_ui.py -s emulator-5554 dump
  python tools/device_ui/adb_ui.py -s emulator-5554 find --desc 添加照片
  python tools/device_ui/adb_ui.py -s emulator-5554 tap --desc 添加照片
  python tools/device_ui/adb_ui.py -s emulator-5554 shot out.png
  python tools/device_ui/adb_ui.py -s emulator-5554 wait --desc 管理封面
"""

from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from pathlib import Path

CREATE_NO_WINDOW = 0x08000000
BOUNDS_RE = re.compile(r"\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]")


class UiError(RuntimeError):
    """A device interaction failed; the message is safe to log."""


def default_adb() -> str:
    env = os.environ.get("ADB")
    if env and Path(env).exists():
        return env
    local = os.environ.get("LOCALAPPDATA", "")
    candidate = Path(local) / "Android" / "Sdk" / "platform-tools" / "adb.exe"
    if candidate.exists():
        return str(candidate)
    return "adb"


def _decode_xml(raw: bytes) -> ET.Element:
    if not raw.strip():
        raise UiError("uiautomator dump returned an empty document")
    try:
        return ET.fromstring(raw)
    except ET.ParseError as error:
        raise UiError(f"uiautomator XML is not parseable: {error}") from error


@dataclass
class Node:
    """One uiautomator node, with bounds parsed leniently."""

    element: ET.Element

    @property
    def text(self) -> str:
        return self.element.get("text", "")

    @property
    def desc(self) -> str:
        return self.element.get("content-desc", "")

    @property
    def resource_id(self) -> str:
        return self.element.get("resource-id", "")

    @property
    def short_id(self) -> str:
        return self.resource_id.split("/")[-1]

    @property
    def cls(self) -> str:
        return self.element.get("class", "")

    @property
    def short_cls(self) -> str:
        return self.cls.split(".")[-1]

    @property
    def clickable(self) -> bool:
        return self.element.get("clickable") == "true"

    @property
    def bounds(self) -> tuple[int, int, int, int] | None:
        match = BOUNDS_RE.search(self.element.get("bounds", ""))
        if not match:
            return None
        return tuple(int(value) for value in match.groups())  # type: ignore[return-value]

    @property
    def center(self) -> tuple[int, int]:
        bounds = self.bounds
        if not bounds:
            raise UiError("node has no bounds")
        x1, y1, x2, y2 = bounds
        return (x1 + x2) // 2, (y1 + y2) // 2

    def label(self) -> str:
        parts = []
        if self.text:
            parts.append(f"text={self.text!r}")
        if self.desc:
            parts.append(f"desc={self.desc!r}")
        if self.resource_id:
            parts.append(f"id={self.short_id!r}")
        parts.append(f"cls={self.short_cls}")
        parts.append(f"bounds={self.bounds}")
        return " ".join(parts)


class Device:
    """One adb serial."""

    def __init__(self, serial: str, adb: str | None = None, timeout: float = 30) -> None:
        self.serial = serial
        self.adb = adb or default_adb()
        self.timeout = timeout
        self._dump_path = "/sdcard/window_dump.xml"

    # -- process plumbing -------------------------------------------------
    def run(self, args: list[str], timeout: float | None = None) -> subprocess.CompletedProcess:
        command = [self.adb, "-s", self.serial, *args]
        try:
            result = subprocess.run(
                command,
                capture_output=True,
                timeout=timeout or self.timeout,
                creationflags=CREATE_NO_WINDOW,
            )
        except FileNotFoundError as error:
            raise UiError(f"adb not found at {self.adb}") from error
        except subprocess.TimeoutExpired as error:
            raise UiError(f"adb timed out: {' '.join(args)}") from error
        if result.returncode != 0:
            detail = result.stderr.decode("utf-8", "replace").strip()
            raise UiError(f"adb failed ({result.returncode}): {' '.join(args)} :: {detail}")
        return result

    def shell(self, command: str, timeout: float | None = None) -> bytes:
        return self.run(["shell", command], timeout=timeout).stdout

    def describe(self) -> str:
        return self.shell("getprop ro.product.model").decode("utf-8", "replace").strip()

    # -- UI tree ----------------------------------------------------------
    def dump_bytes(self, retries: int = 3, settle: float = 0.4) -> bytes:
        """Dump the hierarchy and return the raw UTF-8 XML bytes."""
        last_error = "no attempt"
        for attempt in range(1, retries + 1):
            try:
                out = self.shell(f"uiautomator dump {self._dump_path}", timeout=20)
                marker = out.decode("utf-8", "replace")
                if "dumped to" not in marker:
                    last_error = marker.strip() or "no 'dumped to' marker"
                else:
                    raw = self.run(["exec-out", "cat", self._dump_path], timeout=20).stdout
                    if not raw.strip():
                        last_error = "dump file was empty"
                    else:
                        _decode_xml(raw)  # parse check only
                        return raw
            except UiError as error:
                last_error = str(error)
            time.sleep(settle * attempt)
        raise UiError(f"uiautomator dump failed after {retries} attempts: {last_error}")

    def dump(self, retries: int = 3) -> ET.Element:
        return _decode_xml(self.dump_bytes(retries=retries))

    def nodes(self) -> list[Node]:
        return [Node(element) for element in self.dump().iter("node")]

    def screens(self) -> list[Node]:
        """Nodes that carry user-visible labels, in document order."""
        return [node for node in self.nodes() if node.text or node.desc or node.resource_id]

    # -- queries ----------------------------------------------------------
    def find(
        self,
        *,
        text: str | None = None,
        desc: str | None = None,
        rid: str | None = None,
        cls: str | None = None,
        exact: bool = False,
    ) -> list[Node]:
        hits: list[Node] = []
        for node in self.nodes():
            if text is not None and not _match(node.text, text, exact):
                continue
            if desc is not None and not _match(node.desc, desc, exact):
                continue
            if rid is not None and not _match(node.resource_id, rid, exact) and not _match(
                node.short_id, rid, exact
            ):
                continue
            if cls is not None and not _match(node.cls, cls, exact) and not _match(
                node.short_cls, cls, exact
            ):
                continue
            hits.append(node)
        return hits

    def wait(
        self,
        *,
        text: str | None = None,
        desc: str | None = None,
        rid: str | None = None,
        timeout: float = 20,
        interval: float = 0.8,
        exact: bool = False,
    ) -> Node:
        deadline = time.monotonic() + timeout
        last: UiError | None = None
        while time.monotonic() < deadline:
            try:
                hits = self.find(text=text, desc=desc, rid=rid, exact=exact)
            except UiError as error:  # transient dump failure while animating
                last = error
                hits = []
            if hits:
                return hits[0]
            time.sleep(interval)
        target = text or desc or rid
        suffix = f" (last dump error: {last})" if last else ""
        raise UiError(f"timed out after {timeout}s waiting for {target!r}{suffix}")

    def exists(self, **kwargs) -> bool:
        try:
            return bool(self.find(**kwargs))
        except UiError:
            return False

    # -- actions ----------------------------------------------------------
    def tap_node(self, node: Node) -> None:
        x, y = node.center
        self.tap_xy(x, y)

    def tap_xy(self, x: int, y: int) -> None:
        self.shell(f"input tap {x} {y}")

    def tap(
        self,
        *,
        text: str | None = None,
        desc: str | None = None,
        rid: str | None = None,
        exact: bool = False,
    ) -> Node:
        node = self.wait(text=text, desc=desc, rid=rid, timeout=15, exact=exact)
        self.tap_node(node)
        return node

    def swipe(self, start: tuple[int, int], end: tuple[int, int], duration_ms: int = 300) -> None:
        self.shell(f"input swipe {start[0]} {start[1]} {end[0]} {end[1]} {duration_ms}")

    def keyevent(self, key: str) -> None:
        self.shell(f"input keyevent {key}")

    # -- artifacts --------------------------------------------------------
    def screenshot(self, path: str | os.PathLike[str]) -> Path:
        raw = self.run(["exec-out", "screencap", "-p"], timeout=30).stdout
        if not raw.startswith(b"\x89PNG"):
            raise UiError(f"screencap did not return a PNG ({len(raw)} bytes)")
        target = Path(path)
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(raw)
        return target

    def logcat_dump(self, path: str | os.PathLike[str], lines: int = 400) -> Path:
        raw = self.run(["logcat", "-d", "-t", str(lines)], timeout=30).stdout
        target = Path(path)
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(raw)
        return target

    def save_dump(self, path: str | os.PathLike[str]) -> Path:
        target = Path(path)
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(self.dump_bytes())
        return target

    # -- app lifecycle ----------------------------------------------------
    def start_app(self, package: str = "com.peakvision.between_us") -> None:
        self.shell(f"am start -n {package}/.MainActivity")

    def stop_app(self, package: str = "com.peakvision.between_us") -> None:
        self.shell(f"am force-stop {package}")

    def top_activity(self) -> str:
        out = self.shell("dumpsys activity activities")
        text = out.decode("utf-8", "replace")
        for line in text.splitlines():
            if "topResumedActivity" in line or "mResumedActivity" in line:
                match = re.search(r"([\w.]+/[\w.$]+)", line)
                if match:
                    return match.group(1)
        return ""


def _match(value: str, needle: str, exact: bool) -> bool:
    return value == needle if exact else needle in value


def _print_tree(root: ET.Element, show_all: bool) -> None:
    def walk(element: ET.Element, depth: int) -> None:
        node = Node(element)
        has_label = bool(node.text or node.desc or node.resource_id)
        if show_all or has_label:
            print(f"{'  ' * depth}{node.label()}")
        for child in element:
            if child.tag == "node":
                walk(child, depth + 1)

    walk(root, 0)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Byte-safe adb/uiautomator driver")
    parser.add_argument("-s", "--serial", default=os.environ.get("ANDROID_SERIAL", "emulator-5554"))
    parser.add_argument("--adb", default=None)
    sub = parser.add_subparsers(dest="command", required=True)

    dump = sub.add_parser("dump", help="print the current hierarchy")
    dump.add_argument("--all", action="store_true", help="include unlabeled nodes")

    find = sub.add_parser("find", help="print matching nodes")
    find.add_argument("--text")
    find.add_argument("--desc")
    find.add_argument("--rid")
    find.add_argument("--cls")
    find.add_argument("--exact", action="store_true")

    tap = sub.add_parser("tap", help="tap the first matching node")
    tap.add_argument("--text")
    tap.add_argument("--desc")
    tap.add_argument("--rid")
    tap.add_argument("--exact", action="store_true")
    tap.add_argument("--xy", help="x,y fallback when no selector is given")

    shot = sub.add_parser("shot", help="save a PNG screenshot")
    shot.add_argument("path")

    wait = sub.add_parser("wait", help="wait for a node")
    wait.add_argument("--text")
    wait.add_argument("--desc")
    wait.add_argument("--timeout", type=float, default=20)

    swipe = sub.add_parser("swipe", help="swipe between two points")
    swipe.add_argument("start", help="x,y")
    swipe.add_argument("end", help="x,y")
    swipe.add_argument("--ms", type=int, default=300)

    key = sub.add_parser("key", help="send a keyevent")
    key.add_argument("code")

    shell = sub.add_parser("shell", help="run a raw device shell command")
    shell.add_argument("cmd")

    launch = sub.add_parser("launch", help="force-stop and start the app")
    launch.add_argument("--package", default="com.peakvision.between_us")

    stop = sub.add_parser("stop", help="force-stop the app")
    stop.add_argument("--package", default="com.peakvision.between_us")

    logcat = sub.add_parser("logcat", help="save recent logcat")
    logcat.add_argument("path")
    logcat.add_argument("--lines", type=int, default=400)

    args = parser.parse_args(argv)
    device = Device(args.serial, adb=args.adb)
    try:
        if args.command == "dump":
            _print_tree(device.dump(), args.all)
        elif args.command == "find":
            for node in device.find(
                text=args.text, desc=args.desc, rid=args.rid, cls=args.cls, exact=args.exact
            ):
                print(node.label())
        elif args.command == "tap":
            if args.xy:
                x, y = (int(part) for part in args.xy.split(","))
                device.tap_xy(x, y)
                print(f"tapped {x},{y}")
            else:
                node = device.tap(
                    text=args.text, desc=args.desc, rid=args.rid, exact=args.exact
                )
                print(f"tapped {node.label()}")
        elif args.command == "shot":
            print(device.screenshot(args.path))
        elif args.command == "wait":
            node = device.wait(text=args.text, desc=args.desc, timeout=args.timeout)
            print(f"found {node.label()}")
        elif args.command == "swipe":
            device.swipe(_point(args.start), _point(args.end), args.ms)
            print("swiped")
        elif args.command == "key":
            device.keyevent(args.code)
            print(f"keyevent {args.code}")
        elif args.command == "shell":
            sys.stdout.write(device.shell(args.cmd).decode("utf-8", "replace"))
        elif args.command == "launch":
            device.stop_app(args.package)
            device.start_app(args.package)
            print("launched")
        elif args.command == "stop":
            device.stop_app(args.package)
            print("stopped")
        elif args.command == "logcat":
            print(device.logcat_dump(args.path, args.lines))
    except UiError as error:
        print(f"ERROR: {error}", file=sys.stderr)
        return 2
    return 0


def _point(value: str) -> tuple[int, int]:
    x, y = value.split(",")
    return int(x), int(y)


if __name__ == "__main__":
    raise SystemExit(main())
