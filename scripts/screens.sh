#!/bin/bash
# Takes the pictures of the window again: docs/home.webp, rain.webp and outfits.webp and pip-still.webp for the website, and blobkin.png for the README.
# docs/share.png, the picture for links, is drawn by hand and also set as the social preview on GitHub.
# Run it when the window changes. Needs cwebp (brew install webp) and Python with Pillow. The data in the pictures is made up.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"; mkdir "$work/film"; trap 'rm -rf "$work"; defaults delete Blobkin 2>/dev/null || true' EXIT
swift build --product Blobkin
app="$(swift build --show-bin-path)/Blobkin"
shot() { local name="$1"; shift; "$app" -welcome 9 -askedNotify YES -askedPet YES --look light --after 1.2 --selfie "$work/$name.png" "$@" >/dev/null; }
defaults delete Blobkin 2>/dev/null || true
shot home --demo wave --weather sun --feels 22 --air 40 -friend blob -coat mint
shot rain --demo focus --weather rain --air 60 -friend cat -coat butter --workout lift
shot outfits --demo cheer --weather snow --air 30 --days 30 -friend robot -coat sky -hat beanie --trained 12 --click 170,20
# One still moment of the film, for people who asked their computer for less motion.
"$app" --movie "$work/film" --scale 1.6 >/dev/null
stills=("$work"/film/*.png); cwebp -quiet -q 84 "${stills[$((${#stills[@]} / 8))]}" -o docs/pip-still.webp
for n in home rain outfits; do cwebp -quiet -q 86 "$work/$n.png" -o "docs/$n.webp"; done
python3 - "$work" <<'P'
import sys
from PIL import Image
work = sys.argv[1]
shots = [Image.open(f"{work}/{n}.png").convert("RGBA") for n in ("home", "rain", "outfits")]
w, h = shots[0].size
row = Image.new("RGBA", (3 * w + 80, h))
for i, s in enumerate(shots): row.paste(s, (i * (w + 40), 0), s)
row.save("docs/blobkin.png", optimize=True)
P
ls -lh docs/*.webp docs/blobkin.png
