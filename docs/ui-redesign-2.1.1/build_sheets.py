"""Contact sheets for human visual acceptance of UI 2.1.1."""

import os

from PIL import Image, ImageDraw

ROOT = r"F:\Between-Us"
S = os.path.join(ROOT, "docs", "ui-redesign-2.1.1", "screenshots")
R = os.path.join(S, "rendered")
C = os.path.join(S, "compare")
os.makedirs(C, exist_ok=True)


def sheet(items, out, height=760):
    tiles = []
    for path, label in items:
        im = Image.open(path).convert("RGB")
        im = im.resize((int(im.width * height / im.height), height))
        tiles.append((im, label))
    pad, label_h = 12, 30
    width = sum(t[0].width for t in tiles) + pad * (len(tiles) + 1)
    canvas = Image.new("RGB", (width, height + label_h + pad * 2), (246, 242, 238))
    draw = ImageDraw.Draw(canvas)
    x = pad
    for im, label in tiles:
        canvas.paste(im, (x, pad + label_h))
        draw.text((x, 8), label, fill=(90, 76, 79))
        x += im.width + pad
    canvas.save(out, optimize=True)
    print("wrote", out, canvas.size)


sheet(
    [
        (os.path.join(S, "light-home.png"), "DEVICE light 1.0x"),
        (os.path.join(R, "home-1.3x.png"), "render 1.3x"),
        (os.path.join(R, "home-1.5x.png"), "render 1.5x"),
    ],
    os.path.join(C, "home-fontscale.png"),
)

sheet(
    [
        (os.path.join(R, "home-dark.png"), "home dark"),
        (os.path.join(R, "calendar-dark.png"), "calendar dark"),
        (os.path.join(R, "plans-dark.png"), "plans dark"),
        (os.path.join(R, "us-dark.png"), "us dark"),
    ],
    os.path.join(C, "dark-all-tabs.png"),
)

sheet(
    [
        (os.path.join(S, "light-calendar.png"), "DEVICE light 1.0x"),
        (os.path.join(R, "calendar-1.3x.png"), "render 1.3x"),
        (os.path.join(R, "calendar-1.5x.png"), "render 1.5x"),
        (os.path.join(R, "calendar-360dp.png"), "render 360dp"),
    ],
    os.path.join(C, "calendar-adaptation.png"),
)

sheet(
    [
        (os.path.join(R, "home-light.png"), "home 411dp"),
        (os.path.join(R, "home-360dp.png"), "home 360dp"),
    ],
    os.path.join(C, "home-widths.png"),
)