#!/bin/bash
# The opening for two eyes without a headset, with the finished app on the gaming PC, in an invisible window and
# without SteamVR noticing. "tools/stereotest.sh alle" also takes every visual there: what AMD draws differs from
# the Mac. Pictures: shots/stereo/. Not on the Mac: Metal cannot smooth edges for two eyes.
cd "$(dirname "$0")/.."; mkdir -p shots/stereo; rm -f shots/stereo/*.png
tools/pc.sh 'pgrep -f "^./klangrausch.x86_64" >/dev/null' && { echo "Klangrausch läuft dort, nichts getestet"; exit 1; }
.tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --export-release Linux "$PWD/build/linux/klangrausch.x86_64" 2>&1 | grep -E "SCRIPT|Parse|SHADER"
tools/pc.sh 'rm -rf /tmp/krstereo; mkdir -p /tmp/krstereo; cat > /tmp/krstereo/app; chmod +x /tmp/krstereo/app' < build/linux/klangrausch.x86_64
# No runtime file, so that it cannot reach SteamVR.
run() { tools/pc.sh "cd /tmp/krstereo; export XDG_RUNTIME_DIR=/run/user/1000 SHOT_DIR=/tmp/krstereo XR_RUNTIME_JSON=/tmp/krstereo/none.json XDG_DATA_HOME=/tmp/krstereo/data
  timeout 58 gamescope --backend headless -W 800 -H 800 -- timeout 55 env $2 ./app --display-driver x11 --audio-driver Dummy --rendering-method forward_plus --resolution 800x500 -- $1 > log 2>&1 < /dev/null
  grep -aE 'STEREOTEST|SHOT|SCRIPT|SHADER|at: GDS|Intro' log" < /dev/null; }
run --test-stereo KR_INTRO=1
[ "${1:-}" = alle ] && run --shots "KR_CHUNKS=1 KR_GRAB=0.4,0.5,0.2,0.1 KR_HAND=1"
tools/pc.sh 'cd /tmp/krstereo; tar -cf - *.png 2>/dev/null; cd /; rm -rf /tmp/krstereo' | tar -C shots/stereo -xf -
