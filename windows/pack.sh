#!/bin/bash
# Builds the test version for Windows: one folder in a zip, with the checklist on top and the app with its helper in "App".
cd "$(dirname "$0")" || exit 1
set -e -o pipefail
name=Blobkin-0.15-windows-test
for p in Blobkin.Helper Blobkin; do
  rm -rf "artifacts/win/publish/$p"
  dotnet publish $p -c Release -r win-x64 --self-contained --artifacts-path artifacts/win --nologo 2>&1 | { grep -E 'warn|error' || true; }
done
cd artifacts/win
rm -rf "$name" "$name.zip"; mkdir "$name"
cp -R publish/Blobkin/release_win-x64 "$name/App"
cp publish/Blobkin.Helper/release_win-x64/blobkin-helper.exe "$name/App/"
cp ../../checklist.html "$name/Checklist.html"
cp ../../checklist.html "$name-checklist.html"
# Nothing in it may name a folder of this computer.
if grep -rlaF -e "$HOME" -e "$PWD" "$name"; then echo "These files name a private folder" >&2; exit 1; fi
zip -qrX9 "$name.zip" "$name"
ls -l "$name.zip" "$name-checklist.html"
shasum -a 256 "$name.zip" "$name-checklist.html"
