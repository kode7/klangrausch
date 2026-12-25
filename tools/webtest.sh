#!/bin/bash
# Tests the SoundCloud panel on the gaming PC, outside VR, with a throwaway profile. Plays a few seconds of sound there.
cd "$(dirname "$0")/.."
.tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --export-release Linux "$PWD/build/linux/klangrausch.x86_64" 2>&1 | grep -E "SCRIPT|Parse|SHADER"
cat build/linux/klangrausch.x86_64 | tools/pc.sh 'mkdir -p /tmp/krweb && cat > /tmp/krweb/krw && chmod +x /tmp/krweb/krw'
tools/pc.sh 'export XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus DISPLAY=:1 SHOT_DIR=/tmp/krweb KR_PROFILE=krwebtest; cd /tmp/krweb
timeout 50 ./krw --display-driver x11 --xr-mode off --audio-driver Dummy --rendering-method forward_plus --resolution 1600x1000 -- --test-web > log 2>&1 < /dev/null
grep -E "WEBTEST|SCRIPT|ERROR" log | grep -vE "dbus|vendors" | head -20; sleep 1; echo "Chromium-Reste: $(pgrep -fc "[u]ser-data-dir=.*krwebtest")"'
for n in 1_start 2_suche 3_musik; do tools/pc.sh "cat /tmp/krweb/web_$n.png" > shots/web_$n.png; done
tools/pc.sh 'pkill -TERM -f "[u]ser-data-dir=.*krwebtest"; rm -rf /tmp/krweb ~/.var/app/org.chromium.Chromium/data/krwebtest'
