#!/bin/bash
# Builds build/Pip.app for this Mac. For other people it still needs a Developer ID signature and notarization:
#   PIP_SIGN="Developer ID Application: ..." scripts/build-app.sh
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product Pip
swift build -c release --product pip-helper
out="$(swift build -c release --show-bin-path)"; bin="$out/Pip"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
app="$work/Pip.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Helpers" "$work/pictures" "$work/Pip.iconset"
cp "$bin" "$app/Contents/MacOS/Pip"
cp "$out/pip-helper" "$app/Contents/Helpers/pip-helper"
"$bin" --pictures "$work/pictures"
for s in 16 32 128 256 512; do
  sips -z $s $s "$work/pictures/icon.png" --out "$work/Pip.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$work/pictures/icon.png" --out "$work/Pip.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$work/Pip.iconset" -o "$app/Contents/Resources/Pip.icns"
cat > "$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>app.pip.menubar</string>
<key>CFBundleName</key><string>Pip</string>
<key>CFBundleExecutable</key><string>Pip</string>
<key>CFBundleIconFile</key><string>Pip</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
codesign --force --options runtime --identifier app.pip.helper --sign "${PIP_SIGN:--}" "$app/Contents/Helpers/pip-helper"
codesign --force --options runtime --sign "${PIP_SIGN:--}" "$app"
mkdir -p build && rm -rf build/Pip.app && mv "$app" build/Pip.app
echo "Built build/Pip.app"
