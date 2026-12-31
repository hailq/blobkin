#!/bin/sh
# Lets the Mac app's code and the Windows version draw the same lists of pictures, and compares them.
# Run compare.sh once before, it builds the Mac app's logic. Needs a Mac with Xcode, and dotnet.
set -e
cd "$(dirname "$0")/.."
out="$PWD/artifacts/compare"; to="$PWD/artifacts/pictures"
rm -rf "$to"; mkdir -p "$to"
python3 compare/make-pictures.py "$to"
dotnet build Blobkin -c Release -v q --nologo &
if [ ! -x "$out/pictures" ] || [ -n "$(find compare/MacPictures.swift ../Sources/Blobkin -newer "$out/pictures" -type f)" ]; then
  rm -f "$out/pictures"
  swiftc -O -parse-as-library -I "$out" -L "$out" -lBlobkinCore -lBlobkinNotes -o "$out/pictures" compare/MacPictures.swift \
    $(ls ../Sources/Blobkin/*.swift | grep -v -E '/(main|Updates)\.swift') 2>&1 | { grep -A4 'error:' || true; }
fi
wait
one() {
  "$out/pictures" draw "$1.txt" "$1-mac.png"
  dotnet Blobkin/bin/Release/net10.0/Blobkin.dll --draw "$1.txt" "$1-windows.png"
  "$out/pictures" compare "$1.txt" "$1-mac.png" "$1-windows.png" "$1-wrong.png" || case "$1" in *look-stickers) ;; *) touch "$to/failed" ;; esac # some stickers have numbers, and every system has its own letters
}
n=0
for f in "$to"/*.txt; do
  one "${f%.txt}" &
  n=$((n + 1)); [ $((n % 4)) -ne 0 ] || wait
done
wait
for f in blob cat robot new stickers; do "$out/pictures" beside "$to/look-$f-mac.png" "$to/look-$f-windows.png" "$to/$f.png"; done
[ ! -e "$to/failed" ] && echo "All pictures match"
