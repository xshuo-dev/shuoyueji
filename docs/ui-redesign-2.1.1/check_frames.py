"""Compare two screenshots taken 4s apart.

Splash screens are static; real pages carry the ambient petal/moon animation, so
a live page differs. Prints OK / STATIC.
"""

import sys

from PIL import Image, ImageChops

a = Image.open(sys.argv[1]).convert("RGB")
b = Image.open(sys.argv[2]).convert("RGB")
if a.size != b.size:
    print("SIZE-MISMATCH")
    raise SystemExit(0)
small_a = a.resize((160, max(1, int(160 * a.height / a.width))))
small_b = b.resize((160, max(1, int(160 * b.height / b.width))))
diff = ImageChops.difference(small_a, small_b)
px = list(diff.getdata())
changed = sum(1 for r, g, b in px if (r + g + b) > 24)
ratio = changed / len(px)
print(f"changed={100 * ratio:.2f}%", end=" ")
print("OK" if ratio > 0.004 else "STATIC")