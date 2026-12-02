import os
from collections import Counter
from PIL import Image

def analyze(path, label):
    im = Image.open(path).convert('RGB')
    w, h = im.size
    small = im.resize((120, int(120 * h / w)))
    px = list(small.getdata())
    q = [(r // 16 * 16, g // 16 * 16, b // 16 * 16) for r, g, b in px]
    top = Counter(q).most_common(6)
    lum = [0.2126 * r + 0.7152 * g + 0.0722 * b for r, g, b in px]
    mean = sum(lum) / len(lum)
    var = sum((v - mean) ** 2 for v in lum) / len(lum)
    # row-band luminance profile (top / upper / middle / lower / bottom)
    bands = []
    for i in range(5):
        seg = lum[i * len(lum) // 5:(i + 1) * len(lum) // 5]
        bands.append(round(sum(seg) / len(seg)))
    print(f"{label}: {w}x{h} mean={mean:.0f} var={var:.0f} bands={bands}")
    print("   top:", " ".join("#%02X%02X%02X(%.0f%%)" % (r, g, b, 100 * c / len(px)) for (r, g, b), c in top))
    return px

print("== AFTER (this redesign, 1080x2400) ==")
after = {}
for f in sorted(os.listdir('reports/ui21-after')):
    if f.endswith('.png') and f[0].isdigit():
        after[f] = analyze(os.path.join('reports/ui21-after', f), "AFTER " + f)

print()
print("== BEFORE (snapshot of the rejected UI, 720x1280) ==")
for f in sorted(os.listdir('reports/ui21-before')):
    if f.endswith('.png'):
        analyze(os.path.join('reports/ui21-before', f), "BEFORE " + f)

# cross-page similarity: identical pages would signal a mis-tap
def dist(a, b):
    n = min(len(a), len(b))
    return sum(abs(a[i][k] - b[i][k]) for i in range(n) for k in range(3)) / (n * 3)

names = list(after)
print()
for i in range(len(names)):
    for j in range(i + 1, len(names)):
        print(f"mean abs diff {names[i]} vs {names[j]}: {dist(after[names[i]], after[names[j]]):.1f}")