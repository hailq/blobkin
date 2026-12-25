#!/bin/bash
# Writes the signed list that tells installed copies about a new version. release.sh runs it.
#   scripts/appcast.sh <version> <dmg> <where the dmg will be online> <appcast file>
# What is new comes from notes/<version>.md. The signing key is "blobkin" in the keychain (made once with Sparkle's
# generate_keys --account blobkin). Without it installed copies refuse every update, so keep a backup of it.
set -euo pipefail
cd "$(dirname "$0")/.."
version="$1"; dmg="$2"; online="$3"; list="$4"
feed="$(mktemp -d)"; trap 'rm -rf "$feed"' EXIT
cp "$dmg" "$feed/Blobkin-$version.dmg"
cp "notes/$version.md" "$feed/Blobkin-$version.md"
.build/artifacts/sparkle/Sparkle/bin/generate_appcast --account blobkin --embed-release-notes --maximum-deltas 0 \
  --link https://hailq.github.io/blobkin/ --download-url-prefix "$online/" -o "$feed/appcast.xml" "$feed"
grep -q "sparkle:edSignature" "$feed/appcast.xml" || { echo "The update was not signed."; exit 1; }
mv "$feed/appcast.xml" "$list"
echo "Wrote $list"
