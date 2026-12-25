#!/bin/bash
# (Re)starts Klangrausch in the running SteamVR session on the gaming PC.
"$(dirname "$0")/pc.sh" 'export XDG_RUNTIME_DIR=/run/user/1000
if pgrep -f "^./klangrausch.x86_64" >/dev/null; then
  touch ~/Games/Klangrausch/quit
  for i in $(seq 20); do pgrep -f "^./klangrausch.x86_64" >/dev/null || break; sleep .5; done
  pgrep -f "^./klangrausch.x86_64" >/dev/null && { echo "Beendet sich nicht, breche ab"; exit 1; }; sleep 2
fi
P=$(pgrep -x vrserver|head -1); [ -z "$P" ] && { echo "SteamVR ist aus"; exit 1; }
D=$(tr "\0" "\n" </proc/$P/environ | sed -n "s/^DISPLAY=//p")
systemd-run --user --quiet --collect --property=KillMode=mixed --unit=klangrausch-$(date +%s) --setenv=DISPLAY=$D --setenv=KR_INTRO=0 ~/Games/Klangrausch/klangrausch.sh
sleep 16; pgrep -af "^./klangrausch.x86_64" || echo "NICHT AKTIV"
grep -vE "^STATS" ~/Games/Klangrausch/klangrausch.log | head -30; grep STATS ~/Games/Klangrausch/klangrausch.log | awk "NR%3==1" | tail -12
grep -E "frames, outcomes" ~/.local/share/Steam/logs/driver_vrlink.txt | tail -2 | cut -c1-200
for i in 1 2 3; do cat /sys/class/drm/card0/device/gpu_busy_percent; sleep .4; done'
