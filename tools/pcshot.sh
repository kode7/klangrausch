#!/bin/bash
# Renders visuals on the gaming PC without touching a running VR session.
# Usage: tools/pcshot.sh "12" [chunks] [seconds]; images land in shots/pc_NN.png
cd "$(dirname "$0")/.."
.tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --export-release Linux "$PWD/build/linux/questdrop.x86_64" 2>&1 | grep -E "SCRIPT|Parse|SHADER"
cat build/linux/questdrop.x86_64 | tools/pc.sh 'mkdir -p /tmp/qdtest && rm -f /tmp/qdtest/*.png && cat > /tmp/qdtest/qd && chmod +x /tmp/qdtest/qd'
tools/pc.sh "export XDG_RUNTIME_DIR=/run/user/1000 DISPLAY=:1 SHOT_DIR=/tmp/qdtest QD_STATS=1 ONLY=$1 WAIT=${3:-8} QD_CHUNKS=${2:-12} QD_HAND=$QD_HAND; [ -n "\$QD_HAND" ] || unset QD_HAND; cd /tmp/qdtest
timeout 60 ./qd --display-driver x11 --xr-mode off --audio-driver Dummy --rendering-method forward_plus --resolution 1600x1000 -- --shots > log 2>&1
grep -E 'SCRIPT|SHADER|error' log | head; grep STATS log | awk '{k=\$2} k!=p&&l{print l} {p=k;l=\$0} END{print l}'"
rm -f shots/pc_*; for n in ${1//,/ }; do f=$(printf %02d $n); tools/pc.sh "cat /tmp/qdtest/$f.png" > shots/pc_$f.png; done
