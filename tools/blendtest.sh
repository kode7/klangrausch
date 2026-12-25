#!/bin/bash
# Tests the blends between visuals on the gaming PC, outside VR, with a throwaway profile. Plays a few seconds of sound there.
cd "$(dirname "$0")/.."
.tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --export-release Linux "$PWD/build/linux/klangrausch.x86_64" 2>&1 | grep -E "SCRIPT|Parse|SHADER"
cat build/linux/klangrausch.x86_64 | tools/pc.sh 'mkdir -p /tmp/krblend && cat > /tmp/krblend/krw && chmod +x /tmp/krblend/krw'
tools/pc.sh 'export XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus DISPLAY=:1 SHOT_DIR=/tmp/krblend KR_PROFILE=krblendtest; cd /tmp/krblend
timeout 75 ./krw --display-driver x11 --xr-mode off --audio-driver Dummy --rendering-method forward_plus --resolution 1600x1000 -- --test-blend > log 2>&1 < /dev/null
grep -E "BLENDTEST|SCRIPT|ERROR" log | grep -vE "dbus|vendors" | head -20; sleep 1; echo "Chromium-Reste: $(pgrep -fc "[u]ser-data-dir=.*krblendtest")"'
for n in blend0 blend1 blend2 blend3 blend4 blend5 blend6 blend7 blend8; do tools/pc.sh "cat /tmp/krblend/$n.png" > shots/$n.png; done
tools/pc.sh 'pkill -TERM -f "[u]ser-data-dir=.*krblendtest"; rm -rf /tmp/krblend ~/.var/app/org.chromium.Chromium/data/krblendtest'
