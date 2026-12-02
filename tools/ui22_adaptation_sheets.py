from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
S = ROOT / "docs" / "ui-2.2.1" / "screenshots"
OUT = S / "compare"
PAGES = ["home", "calendar", "plans", "us"]


def sheet(page: str) -> None:
    entries = [
        (S / f"{page}-light.png", "1.0x / 411dp"),
        (S / f"{page}-1.3x.png", "1.3x"),
        (S / f"{page}-1.5x.png", "1.5x"),
        (S / f"{page}-1.6x.png", "1.6x"),
        (S / f"{page}-360dp.png", "1.0x / 360dp"),
    ]
    height = 720
    tiles = []
    for path, label in entries:
        im = Image.open(path).convert("RGB")
        im = im.resize((round(im.width * height / im.height), height))
        tiles.append((im, label))
    pad, label_h = 12, 30
    width = sum(im.width for im, _ in tiles) + pad * (len(tiles) + 1)
    canvas = Image.new("RGB", (width, height + label_h + pad * 2), (246, 242, 238))
    draw = ImageDraw.Draw(canvas)
    x = pad
    for im, label in tiles:
        canvas.paste(im, (x, pad + label_h))
        draw.text((x, 8), label, fill=(90, 76, 79))
        x += im.width + pad
    out = OUT / f"{page}-adaptation.png"
    canvas.save(out, optimize=True)
    print("wrote", out, canvas.size)


for page in PAGES:
    sheet(page)
