#!/bin/bash
# Installs the whole toolchain below .tools; delete that folder to remove it. For Macs with
# Apple silicon. Accepts the licences of the Android SDK on your behalf.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .tools/dl
cd .tools
T="$PWD"
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
G=https://github.com/godotengine/godot/releases/download/4.8-stable
V=https://github.com/GodotVR/godot_openxr_vendors/releases/download/5.2.1-stable
get(){ [ -f "dl/$2" ] || { curl -fL --retry 3 -sS -o "dl/$2.part" "$1/$2"; mv "dl/$2.part" "dl/$2"; }; echo "got $2"; }
get $G SHA512-SUMS.txt
get $G Godot_v4.8-stable_macos.arm64.zip
get $V godotopenxrvendorsaddon.zip
curl -fsSL https://dl.google.com/android/repository/repository2-3.xml -o dl/repo.xml
read -r CLT SHA < <(python3 -I - dl/repo.xml <<'PY'
import sys,re
import xml.etree.ElementTree as E
best=None
for p in E.parse(sys.argv[1]).getroot().iter('remotePackage'):
    if p.get('path')!='cmdline-tools;latest': continue
    for a in p.iter('archive'):
        u=a.findtext('.//url') or ''
        if 'mac' in u: 
            n=int(re.search(r'-(\d+)_',u).group(1))
            if not best or n>best[0]: best=(n,u,a.findtext('.//checksum'))
print(best[1],best[2])
PY
)
get https://dl.google.com/android/repository "$CLT"
echo "$SHA  dl/$CLT" | shasum -a 1 -c -
get $G Godot_v4.8-stable_export_templates.tpz
(cd dl; grep -E ' (Godot_v4.8-stable_macos.arm64.zip|Godot_v4.8-stable_export_templates.tpz)$' SHA512-SUMS.txt | shasum -a 512 -c -)
unzip -qo dl/Godot_v4.8-stable_macos.arm64.zip -d godot
touch godot/_sc_
unzip -qo dl/godotopenxrvendorsaddon.zip -d vendors
TP=godot/editor_data/export_templates; mkdir -p $TP
[ -d $TP/4.8.stable ] || { unzip -qo dl/Godot_v4.8-stable_export_templates.tpz -d $TP; mv $TP/templates $TP/4.8.stable; }
mkdir -p sdk/cmdline-tools
[ -d sdk/cmdline-tools/latest ] || { unzip -qo "dl/$CLT" -d sdk/cmdline-tools; mv sdk/cmdline-tools/cmdline-tools sdk/cmdline-tools/latest; }
S=sdk/cmdline-tools/latest/bin/sdkmanager
(set +o pipefail; yes | $S --sdk_root="$T/sdk" --licenses >/dev/null)
$S --sdk_root="$T/sdk" platform-tools >/dev/null
unzip -p $TP/4.8.stable/android_source.zip config.gradle | head -60
echo TOOLCHAIN_READY
