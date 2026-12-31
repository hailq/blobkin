#!/bin/bash
# Builds everything for this computer and runs all tests, then plays through the app twice: with made-up data and with the real helper.
cd "$(dirname "$0")" || exit 1
rid=$(dotnet --info | tr -d '\r' | awk '/^ RID:/{print $2}')
quiet() { "$@" -v q --nologo 2>&1 | grep -E 'error|warn' | sort -u; }
quiet dotnet publish Blobkin.Helper -c Release -r "$rid" --self-contained false -o artifacts/helper
quiet dotnet build Blobkin.Tests -c Release
quiet dotnet build Blobkin.Trial -c Release
export BLOBKIN_HELPER; BLOBKIN_HELPER=$PWD/artifacts/helper/blobkin-helper
# Git Bash on Windows also says yes to the name without .exe.
# And a program that starts "bash" may get the one for Linux, so the tests are told where Git Bash is.
if [ "$OS" = Windows_NT ]; then
  BLOBKIN_HELPER=$(cygpath -m "$BLOBKIN_HELPER.exe")
  export BLOBKIN_BASH; BLOBKIN_BASH=$(cygpath -m /bin/bash.exe)
fi
out=$(mktemp -d); jobs=()
dotnet Blobkin.Tests/bin/Release/net10.0/Blobkin.Tests.dll > "$out/1" 2>&1 & jobs+=($!)
dotnet Blobkin.Trial/bin/Release/net10.0/Blobkin.Trial.dll artifacts/trial > "$out/2" 2>&1 & jobs+=($!)
dotnet Blobkin.Trial/bin/Release/net10.0/Blobkin.Trial.dll artifacts/trial --live > "$out/3" 2>&1 & jobs+=($!)
bad=0; for j in "${jobs[@]}"; do wait "$j" || bad=1; done
cat "$out"/[123]; rm -r "$out"; exit $bad
