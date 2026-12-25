#!/bin/bash
# Builds what others can install: build/release/klangrausch-<version>-windows.zip
set -euo pipefail
cd "$(dirname "$0")/.."
G=.tools/godot/Godot.app/Contents/MacOS/Godot; A=app/addons/godotopenxrvendors
V=$(sed -n 's/^config\/version="\(.*\)"/\1/p' app/project.godot)
D=build/windows/Klangrausch; rm -rf build/windows; mkdir -p $D build/release
$G --headless --path app --export-release Windows "$PWD/$D/klangrausch.exe" > build/windows.log 2>&1
grep -E "SCRIPT ERROR|SHADER ERROR" build/windows.log && exit 1
for f in START.bat LIESMICH.txt; do sed $'s/$/\r/' tools/windows/$f > $D/$f; done
{ $G --headless --path app --script "$PWD/tools/licences.gd" 2>/dev/null | grep -v '^Godot Engine v'
  for f in $A/*/LICENSE* app/fonts/OFL-*.txt; do printf '\n=== %s ===\n\n' "${f#app/}"; cat "$f"; done; } | tr -d '\r' | sed $'s/$/\r/' > $D/LIZENZEN.txt
sed $'s/$/\r/' LICENSE > $D/LICENSE.txt
Z="$PWD/build/release/klangrausch-$V-windows.zip"; rm -f "$Z"
(cd build/windows; zip -qr -X "$Z" Klangrausch)
ls -l $D "$Z"; shasum -a 256 "$Z"
