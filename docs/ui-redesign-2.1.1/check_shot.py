"""Return OK / SPLASH for a screenshot so capture loops can retry."""

import sys

from PIL import Image

path = sys.argv[1]
im = Image.open(path).convert("RGB")
small = im.resize((60, max(1, int(60 * im.height / im.width))))
px = list(small.getdata())
lum = [0.2126 * r + 0.7152 * g + 0.0722 * b for r, g, b in px]
mean = sum(lum) / len(lum)
var = sum((v - mean) ** 2 for v in lum) / len(lum)
print(f"mean={mean:.1f} var={var:.0f}", end=" ")
if mean > 246 and var < 900:
    print("SPLASH")
elif mean < 25 and var < 900:
    print("BLACK")
else:
    print("OK")