#!/bin/bash
# Renders visuals on the gaming PC without touching a running VR session.
# Usage: tools/pcshot.sh "12" [chunks] [seconds]; images land in shots/pc_NN.png
cd "$(dirname "$0")/.."
.tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --export-release Linux "$PWD/build/linux/klangrausch.x86_64" 2>&1 | grep -E "SCRIPT|Parse|SHADER"
cat build/linux/klangrausch.x86_64 | tools/pc.sh 'mkdir -p /tmp/krtest && rm -f /tmp/krtest/*.png && cat > /tmp/krtest/qd && chmod +x /tmp/krtest/qd'
tools/pc.sh "export XDG_RUNTIME_DIR=/run/user/1000 DISPLAY=:1 SHOT_DIR=/tmp/krtest KR_STATS=1 ONLY=$1 WAIT=${3:-8} KR_CHUNKS=${2:-12} KR_HAND=$KR_HAND; [ -n "\$KR_HAND" ] || unset KR_HAND; cd /tmp/krtest
timeout 60 ./qd --display-driver x11 --xr-mode off --audio-driver Dummy --rendering-method forward_plus --resolution 1600x1000 -- --shots > log 2>&1
grep -E 'SCRIPT|SHADER|error' log | head; grep STATS log | awk '{k=\$2} k!=p&&l{print l} {p=k;l=\$0} END{print l}'"
rm -f shots/pc_*; for n in ${1//,/ }; do f=$(printf %02d $n); tools/pc.sh "cat /tmp/krtest/$f.png" > shots/pc_$f.png; done
