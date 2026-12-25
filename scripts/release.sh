#!/bin/bash
# Makes build/Blobkin-<version>.dmg, ready for other people's Macs: Apple silicon and Intel, signed, and checked by Apple.
#   scripts/release.sh 0.1            everything; uploads the app to Apple's notary service
#   scripts/release.sh 0.1 --no-send  stops before the upload, to try the rest
# Needs a "Developer ID Application" certificate in the keychain and, once, your sign-in for the notary service:
#   xcrun notarytool store-credentials blobkin --apple-id <your Apple ID> --team-id <your team ID>
set -euo pipefail
cd "$(dirname "$0")/.."
version="${1:-}"; send="${2:-}"
[[ "$version" =~ ^[0-9]+(\.[0-9]+){1,2}$ ]] || { echo "Usage: scripts/release.sh <version> [--no-send]"; exit 1; }
[ -z "$send" ] || [ "$send" = --no-send ] || { echo "Unknown option: $send"; exit 1; }

[ -f "notes/$version.md" ] || { echo "Write what is new in notes/$version.md first."; exit 1; }

# The certificate decides whose name people see, so never guess between two.
if [ -z "${BLOBKIN_SIGN:-}" ]; then
  found="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | sort -u)"
  [ -n "$found" ] || { echo "No Developer ID Application certificate in the keychain."; exit 1; }
  [ "$(wc -l <<<"$found")" -eq 1 ] || { echo "More than one certificate. Choose with BLOBKIN_SIGN:"; echo "$found"; exit 1; }
  BLOBKIN_SIGN="$found"
fi
echo "Signing as: $BLOBKIN_SIGN"
if [ -z "$send" ]; then
  [ -z "$(git status --porcelain)" ] || { echo "Commit your changes first, so the release matches the code."; exit 1; }
  xcrun notarytool history --keychain-profile blobkin >/dev/null 2>&1 || { echo "Apple sign-in 'blobkin' is missing or not accepted. See the top of this file."; exit 1; }
fi

BLOBKIN_SIGN="$BLOBKIN_SIGN" BLOBKIN_UNIVERSAL=1 BLOBKIN_VERSION="$version" scripts/build-app.sh
codesign --verify --deep --strict build/Blobkin.app

work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
dmg="build/Blobkin-$version.dmg"
mkdir "$work/Blobkin"
ditto build/Blobkin.app "$work/Blobkin/Blobkin.app"
ln -s /Applications "$work/Blobkin/Applications"
hdiutil create -quiet -ov -volname Blobkin -srcfolder "$work/Blobkin" -format UDZO "$dmg"
codesign --timestamp --sign "$BLOBKIN_SIGN" "$dmg"
if [ -n "$send" ]; then echo "Built $dmg, signed but not sent to Apple. Other Macs will still warn about it."; exit; fi

# Apple's answer usually takes a few minutes. When it says no, the log says why.
xcrun notarytool submit "$dmg" --keychain-profile blobkin --wait | tee "$work/answer"
if ! grep -q "status: Accepted" "$work/answer"; then
  xcrun notarytool log "$(awk '/ id:/{print $2; exit}' "$work/answer")" --keychain-profile blobkin; exit 1
fi
xcrun stapler staple "$dmg"
spctl --assess --type open --context context:primary-signature --verbose "$dmg"
scripts/appcast.sh "$version" "$dmg" "https://github.com/hailq/blobkin/releases/download/v$version" docs/appcast.xml
echo "Ready: $dmg"
echo "Publish the download first. Then commit and push docs/appcast.xml: from that moment installed copies find $version."
