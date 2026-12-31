#!/bin/bash
# Builds what others download, into build/release: Windows, Linux, Mac and Quest. Or only some of
# them: tools/release.sh linux quest. They go into a draft release. From the Windows ZIP there,
# .github/workflows/windows.yml makes the installer with ffmpeg inside, and packages.yml tries the others.
set -euo pipefail
cd "$(dirname "$0")/.."
G=.tools/godot/Godot.app/Contents/MacOS/Godot; A=app/addons/godotopenxrvendors; R="$PWD/build/release"
V=$(sed -n 's/^config\/version="\(.*\)"/\1/p' app/project.godot)
mkdir -p "$R"
{ $G --headless --path app --script "$PWD/tools/licences.gd" 2>/dev/null | grep -v '^Godot Engine v'
  for f in $A/*/LICENSE* app/fonts/OFL-*.txt; do printf '\n=== %s ===\n\n' "${f#app/}"; cat "$f"; done; } | tr -d '\r' > "$R/LIZENZEN.txt"

export_app() { # <preset> <file>
  $G --headless --path app --export-release "$1" "$PWD/$2" > "build/$1.log" 2>&1 || { tail -20 "build/$1.log"; exit 1; }
  if grep -E "SCRIPT ERROR|SHADER ERROR" "build/$1.log"; then exit 1; fi
}
papers() { # <folder> <readme>
  cp "$2" "$1/LIESMICH.txt"; cp LICENSE "$1/LICENSE.txt"; cp "$R/LIZENZEN.txt" "$1/"
}
windows() {
  local D=build/windows/Klangrausch Z="$R/klangrausch-$V-windows.zip"
  rm -rf build/windows "$Z"; mkdir -p $D
  export_app Windows $D/klangrausch.exe
  papers $D tools/windows/LIESMICH.txt; cp tools/windows/register.ps1 app/icon.png $D/
  for f in $D/*.txt $D/*.ps1; do sed $'s/$/\r/' "$f" > "$f.crlf"; mv "$f.crlf" "$f"; done
  (cd build/windows; zip -qr -X "$Z" Klangrausch)
}
linux() { # as .tar.gz, because it keeps what may be run
  local D=build/linux-release/Klangrausch
  rm -rf build/linux-release; mkdir -p $D
  export_app Linux $D/klangrausch.x86_64
  papers $D tools/linux/LIESMICH.txt; cp tools/linux/*.sh tools/klangrausch.sh tools/register.py app/icon.png $D/
  COPYFILE_DISABLE=1 tar --no-xattrs --no-mac-metadata --uid 0 --gid 0 --uname "" --gname "" -czf "$R/klangrausch-$V-linux.tar.gz" -C build/linux-release Klangrausch
}
mac() {
  local D=build/mac-release/Klangrausch Z="$R/klangrausch-$V-mac.zip"
  tools/mac.sh
  rm -rf build/mac-release "$Z"; mkdir -p $D
  ditto build/mac/Klangrausch.app $D/Klangrausch.app; papers $D tools/mac/LIESMICH.txt
  ditto -c -k --norsrc --noextattr --keepParent $D "$Z"  # zip would break the signature
}
quest() {
  mkdir -p app/lizenzen; cp LICENSE app/lizenzen/LICENSE.txt; cp "$R/LIZENZEN.txt" app/lizenzen/  # there is no folder beside an APK
  ./build.sh > build/Quest.log 2>&1 || { rm -r app/lizenzen; tail -20 build/Quest.log; exit 1; }
  rm -r app/lizenzen
  unzip -l build/klangrausch.apk | grep "lizenzen/LIZENZEN.txt" > /dev/null || { echo "Die Lizenzen fehlen im APK"; exit 1; }
  cp build/klangrausch.apk "$R/klangrausch-$V-quest.apk"
}
[ $# -gt 0 ] || set -- windows linux mac quest
for what; do case $what in windows|linux|mac|quest) $what; echo "$what fertig" ;; *) echo "Unbekannt: $what"; exit 1 ;; esac; done
cd "$R"; ls -l "klangrausch-$V-"*; shasum -a 256 "klangrausch-$V-"*
