"""Mechanical visual audit for the four 2.1 screenshots.

No semantic vision model is available in this session, so the checks are
geometric/colourimetric: gutters, tab-bar band, masthead contrast, and the
before/after difference heatmaps. Every number printed here comes from pixels.
"""

import json
import os

from PIL import Image

ROOT = r"F:\Between-Us"
AFTER = os.path.join(ROOT, "docs", "ui-redesign-2.1", "screenshots", "after")
BEFORE = os.path.join(ROOT, "docs", "ui-redesign-2.1", "screenshots", "before")
OUT = os.path.join(ROOT, "docs", "ui-redesign-2.1", "screenshots", "compare")
PAGES = ["01-home", "02-calendar", "03-plans", "04-us"]
DPI = 2.625  # 1080 / 411dp


def lin(c):
    c = c / 255
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def luminance(rgb):
    r, g, b = rgb
    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)


def ratio(a, b):
    la, lb = luminance(a), luminance(b)
    hi, lo = max(la, lb), min(la, lb)
    return (hi + 0.05) / (lo + 0.05)


def content_box(im, tolerance=18):
    """Bounding box of rows/cols that differ from the dominant edge colour."""
    w, h = im.size
    px = im.load()
    edge = px[w // 2, 4]
    top = 0
    for y in range(h):
        row = [px[x, y] for x in range(0, w, 8)]
        if any(
            abs(c[0] - edge[0]) + abs(c[1] - edge[1]) + abs(c[2] - edge[2]) > tolerance
            for c in row
        ):
            top = y
            break
    bottom = h - 1
    for y in range(h - 1, 0, -1):
        row = [px[x, y] for x in range(0, w, 8)]
        if any(
            abs(c[0] - edge[0]) + abs(c[1] - edge[1]) + abs(c[2] - edge[2]) > tolerance
            for c in row
        ):
            bottom = y
            break
    left, right = 0, w - 1
    for x in range(w):
        col = [px[x, y] for y in range(0, h, 8)]
        if any(sum(c) > 0 for c in col):
            left = x
            break
    return top, bottom, left, right


def masthead_contrast(im, top, bottom):
    """Approximate text contrast in the top 220px band: darkest decile vs the
    median background of the same band."""
    w = im.width
    band = im.crop((0, top, w, min(bottom, top + int(220 * DPI / 1.0))))
    small = band.resize((120, max(1, int(120 * band.height / band.width))))
    px = list(small.getdata())
    lum = sorted(luminance(p) for p in px)
    dark = lum[int(len(lum) * 0.02)]
    median = lum[len(lum) // 2]
    fg = dark * 255
    bg = median * 255
    return round((max(fg, bg) + 5) / (min(fg, bg) + 5), 2)


def nav_band(im):
    """Find the bottom band whose colour matches the opaque paper tab bar."""
    w, h = im.size
    px = im.load()
    y = h - 1
    base = px[w // 2, y]
    top = y
    while top > 0:
        c = px[w // 2, top - 1]
        if abs(c[0] - base[0]) + abs(c[1] - base[1]) + abs(c[2] - base[2]) > 10:
            break
        top -= 1
    return top, h, base


def main():
    result = {}
    for page in PAGES:
        im = Image.open(os.path.join(AFTER, page + ".png")).convert("RGB")
        top, bottom, left, right = content_box(im)
        nav_top, nav_bottom, nav_color = nav_band(im)
        entry = {
            "size": list(im.size),
            "content_top_px": top,
            "content_bottom_px": bottom,
            "nav_band_px": [nav_top, nav_bottom],
            "nav_height_px": nav_bottom - nav_top,
            "nav_height_dp": round((nav_bottom - nav_top) / DPI, 1),
            "nav_color": "#%02X%02X%02X" % nav_color,
            "masthead_contrast_approx": masthead_contrast(im, top, bottom),
        }
        result[page] = entry
        print(page, json.dumps(entry, ensure_ascii=False))

    # difference heatmap, both pages normalised to the same height
    for page in PAGES:
        b = Image.open(os.path.join(BEFORE, page + ".png")).convert("RGB")
        a = Image.open(os.path.join(AFTER, page + ".png")).convert("RGB")
        h = 900
        b = b.resize((int(b.width * h / b.height), h))
        a = a.resize((int(a.width * h / a.height), h))
        w = min(b.width, a.width)
        b = b.crop((0, 0, w, h))
        a = a.crop((0, 0, w, h))
        bp, ap = b.load(), a.load()
        diff = Image.new("L", (w, h))
        dp = diff.load()
        changed = 0
        for y in range(0, h, 2):
            for x in range(0, w, 2):
                d = sum(abs(bp[x, y][i] - ap[x, y][i]) for i in range(3)) // 3
                dp[x, y] = min(255, d * 3)
                if d > 12:
                    changed += 1
        total = (h // 2) * (w // 2)
        diff.save(os.path.join(OUT, page + "-diff.png"))
        print(f"{page} changed_pixels={100.0 * changed / total:.1f}%")

    with open(os.path.join(OUT, "audit.json"), "w", encoding="utf-8") as f:
        json.dump(result, f, ensure_ascii=False, indent=2)


if __name__ == "__main__":
    main()