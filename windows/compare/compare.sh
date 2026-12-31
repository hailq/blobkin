#!/bin/sh
# Builds the Mac app's logic and the Windows version, and compares their answers. Needs a Mac with Xcode, and dotnet.
set -e
cd "$(dirname "$0")/.."
out="$PWD/artifacts/compare"; core=../Sources/BlobkinCore; notes=../Sources/BlobkinNotes
mkdir -p "$out"
swiftc -O -parse-as-library -emit-library -static -emit-module -module-name BlobkinNotes -emit-module-path "$out/BlobkinNotes.swiftmodule" -o "$out/libBlobkinNotes.a" $notes/*.swift
swiftc -O -parse-as-library -emit-library -static -emit-module -module-name BlobkinCore -emit-module-path "$out/BlobkinCore.swiftmodule" -I "$out" -o "$out/libBlobkinCore.a" $core/*.swift
cp compare/Mac.swift "$out/main.swift"
swiftc -O -I "$out" -L "$out" -lBlobkinCore -lBlobkinNotes -o "$out/mac" "$out/main.swift"
dotnet build Blobkin -c Release -v q --nologo
python3 compare/compare.py "$out/mac" Blobkin/bin/Release/net10.0/Blobkin.dll "${1:-200}"
