#!/bin/bash
# Builds build/Blobkin.app for this Mac. For other people use scripts/release.sh, which signs it and has Apple check it.
set -euo pipefail
cd "$(dirname "$0")/.."
arch=(); [ -z "${BLOBKIN_UNIVERSAL:-}" ] || arch=(--arch arm64 --arch x86_64)
for p in Blobkin blobkin-helper; do swift build -c release ${arch[@]+"${arch[@]}"} --product $p; done
out="$(swift build -c release ${arch[@]+"${arch[@]}"} --show-bin-path)"; bin="$out/Blobkin"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
app="$work/Blobkin.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Helpers" "$work/pictures" "$work/Blobkin.iconset"
cp "$bin" "$app/Contents/MacOS/Blobkin"
cp "$out/blobkin-helper" "$app/Contents/Helpers/blobkin-helper"
"$bin" --pictures "$work/pictures"
for s in 16 32 128 256 512; do
  sips -z $s $s "$work/pictures/icon.png" --out "$work/Blobkin.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$work/pictures/icon.png" --out "$work/Blobkin.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$work/Blobkin.iconset" -o "$app/Contents/Resources/Blobkin.icns"
cat > "$app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.hailq.blobkin</string>
<key>CFBundleName</key><string>Blobkin</string>
<key>CFBundleExecutable</key><string>Blobkin</string>
<key>CFBundleIconFile</key><string>Blobkin</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>${BLOBKIN_VERSION:-0.1}</string>
<key>CFBundleVersion</key><string>$(git rev-list --count HEAD 2>/dev/null || echo 1)</string>
<key>LSMinimumSystemVersion</key><string>12.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
codesign --force --options runtime --identifier io.github.hailq.blobkin.helper --sign "${BLOBKIN_SIGN:--}" "$app/Contents/Helpers/blobkin-helper"
codesign --force --options runtime --sign "${BLOBKIN_SIGN:--}" "$app"
mkdir -p build && rm -rf build/Blobkin.app && mv "$app" build/Blobkin.app
echo "Built build/Blobkin.app"
