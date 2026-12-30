#!/bin/bash
# Builds build/Blobkin.app for this Mac. For other people use scripts/release.sh, which signs it and has Apple check it.
set -euo pipefail
cd "$(dirname "$0")/.."
arch=(); [ -z "${BLOBKIN_UNIVERSAL:-}" ] || arch=(--arch arm64 --arch x86_64)
for p in Blobkin blobkin-helper; do swift build -c release ${arch[@]+"${arch[@]}"} --product $p; done
out="$(swift build -c release ${arch[@]+"${arch[@]}"} --show-bin-path)"; bin="$out/Blobkin"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
app="$work/Blobkin.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Helpers" "$app/Contents/Frameworks" "$work/pictures" "$work/Blobkin.iconset"
cp "$bin" "$app/Contents/MacOS/Blobkin"
cp "$out/blobkin-helper" "$app/Contents/Helpers/blobkin-helper"
sparkle=.build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework
ditto "$sparkle" "$app/Contents/Frameworks/Sparkle.framework"
rm -rf "$app/Contents/Frameworks/Sparkle.framework/"{Headers,PrivateHeaders,Modules} "$app/Contents/Frameworks/Sparkle.framework/Versions/B/"{Headers,PrivateHeaders,Modules}
mkdir -p "$app/Contents/Resources"
cp .build/artifacts/sparkle/Sparkle/LICENSE "$app/Contents/Resources/Sparkle License.txt"
# Those services are only for sandboxed apps.
rm -rf "$app/Contents/Frameworks/Sparkle.framework/XPCServices" "$app/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices"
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
<key>CFBundleIdentifier</key><string>${BLOBKIN_ID:-io.github.hailq.blobkin}</string>
<key>CFBundleName</key><string>Blobkin</string>
<key>CFBundleExecutable</key><string>Blobkin</string>
<key>CFBundleIconFile</key><string>Blobkin</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>${BLOBKIN_VERSION:-0.1}</string>
<key>CFBundleVersion</key><string>${BLOBKIN_BUILD:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}</string>
<key>LSMinimumSystemVersion</key><string>12.0</string>
<key>LSUIElement</key><true/>
<key>NSLocationWhenInUseUsageDescription</key><string>Pip shows the weather and air where you are, and dresses for it. You can also type a city instead.</string>
<key>NSLocationUsageDescription</key><string>Pip shows the weather and air where you are, and dresses for it. You can also type a city instead.</string>
<key>SUFeedURL</key><string>${BLOBKIN_FEED:-https://hailq.github.io/blobkin/appcast.xml}</string>
<key>SUPublicEDKey</key><string>9jTw89OklVwI0+idUY/8TmXBp8hWTE+BAHEnREMOtk8=</string>
<key>SURequireSignedFeed</key><true/>
<key>SUVerifyUpdateBeforeExtraction</key><true/>
<key>SUEnableAutomaticChecks</key><false/>
<key>SUAllowsAutomaticUpdates</key><false/>
${BLOBKIN_PLIST:-}
</dict></plist>
P
# From the inside out. Without a certificate the hardened runtime would refuse to load Sparkle.
sign() { if [ -n "${BLOBKIN_SIGN:-}" ]; then codesign --force --options runtime --timestamp --sign "$BLOBKIN_SIGN" "$@"; else codesign --force --sign - "$@"; fi; }
inside="$app/Contents/Frameworks/Sparkle.framework"
sign "$inside/Versions/B/Autoupdate"
sign "$inside/Versions/B/Updater.app"
sign "$inside"
sign --identifier io.github.hailq.blobkin.helper "$app/Contents/Helpers/blobkin-helper"
# The hardened runtime only lets an app ask for the location when its signature says so.
sign --entitlements scripts/Blobkin.entitlements "$app"
mkdir -p build && rm -rf build/Blobkin.app && mv "$app" build/Blobkin.app
echo "Built build/Blobkin.app"
