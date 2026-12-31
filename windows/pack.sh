#!/bin/bash
# Builds the Windows download: artifacts/win/Blobkin.zip with the app and its helper.
cd "$(dirname "$0")" || exit 1
set -e -o pipefail
for p in Blobkin.Helper Blobkin; do
  rm -rf "artifacts/win/publish/$p"
  dotnet publish $p -c Release -r win-x64 --self-contained --artifacts-path artifacts/win --nologo 2>&1 | { grep -E 'warn|error' || true; }
done
cp artifacts/win/publish/Blobkin.Helper/release_win-x64/blobkin-helper.exe artifacts/win/publish/Blobkin/release_win-x64/
cd artifacts/win/publish/Blobkin
rm -f ../../Blobkin.zip
zip -qr9 ../../Blobkin.zip release_win-x64
ls -l ../../Blobkin.zip release_win-x64/blobkin-helper.exe release_win-x64/Blobkin.exe
