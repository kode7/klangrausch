#!/bin/bash
# Tests internet radio on the gaming PC, outside VR, with a throwaway profile. Plays a few seconds of sound there.
cd "$(dirname "$0")/.."
.tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --export-release Linux "$PWD/build/linux/questdrop.x86_64" 2>&1 | grep -E "SCRIPT|Parse|SHADER"
cat build/linux/questdrop.x86_64 | tools/pc.sh 'mkdir -p /tmp/qdradio && cat > /tmp/qdradio/qdw && chmod +x /tmp/qdradio/qdw'
tools/pc.sh 'export XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus DISPLAY=:1 SHOT_DIR=/tmp/qdradio QD_PROFILE=qdradiotest; cd /tmp/qdradio
timeout 50 ./qdw --display-driver x11 --xr-mode off --audio-driver Dummy --rendering-method forward_plus --resolution 1600x1000 -- --test-radio > log 2>&1 < /dev/null
grep -E "RADIOTEST|SCRIPT|ERROR" log | grep -vE "dbus|vendors" | head -20; sleep 1; echo "Chromium-Reste: $(pgrep -fc "[u]ser-data-dir=.*qdradiotest")"'
for n in radio; do tools/pc.sh "cat /tmp/qdradio/$n.png" > shots/$n.png; done
tools/pc.sh 'pkill -TERM -f "[u]ser-data-dir=.*qdradiotest"; rm -rf /tmp/qdradio ~/.var/app/org.chromium.Chromium/data/qdradiotest'
