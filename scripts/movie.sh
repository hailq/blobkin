#!/bin/bash
# Draws the moving picture for the README again: docs/pip.webp for the pages, build/pip.gif for places that only take GIFs.
# Needs macOS 13, img2webp (brew install webp) and Python with Pillow.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
swift build --product Blobkin
"$(swift build --show-bin-path)/Blobkin" --movie "$work" --scale 1.6
img2webp -loop 0 -lossy -q 72 -m 4 -d 50 "$work"/*.png -o docs/pip.webp
mkdir -p build
python3 - "$work" build/pip.gif <<'P'
import glob, sys
from PIL import Image
# White behind the round corners, and one set of colors for the whole film, so nothing flickers.
def load(f):
    i = Image.open(f).convert("RGBA").resize((900, 420), Image.LANCZOS)
    b = Image.new("RGBA", i.size, "white"); b.alpha_composite(i); return b.convert("RGB")
frames = [load(f) for f in sorted(glob.glob(sys.argv[1] + "/*.png"))]
some = frames[::24]; sheet = Image.new("RGB", (900, 420 * len(some)))
for n, f in enumerate(some): sheet.paste(f, (0, 420 * n))
colors = sheet.quantize(255, method=Image.Quantize.MEDIANCUT)
out = [f.quantize(palette=colors, dither=Image.Dither.NONE) for f in frames]
out[0].save(sys.argv[2], save_all=True, append_images=out[1:], duration=50, loop=0, optimize=False)
P
ls -lh docs/pip.webp build/pip.gif
