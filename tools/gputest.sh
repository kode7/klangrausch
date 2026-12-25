#!/bin/bash
# GPU time of visuals on the gaming PC, outside VR, at 3840x2400: about half of what both eyes have (18 MP), so double it.
# tools/gputest.sh "3 5 8" [ENV=value ...]   Uses the deployed build and a throwaway profile. Not while somebody plays.
cd "$(dirname "$0")/.."; vis=$1; shift
tools/pc.sh "pgrep -x vrserver >/dev/null && { echo 'SteamVR läuft, Messung wäre falsch'; exit 1; }
export XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus DISPLAY=:1 KR_PROFILE=krgputest KR_STATS=1 KR_SCALE=2 WAIT=6 $*
D=\$(mktemp -d); cd ~/Games/Klangrausch; export SHOT_DIR=\$D ONLY=$(echo $vis | tr ' ' ,)
timeout 55 ./klangrausch.x86_64 --display-driver x11 --xr-mode off --audio-driver Dummy --rendering-method forward_plus --resolution 1920x1200 -- --shots > \$D/log 2>&1 < /dev/null
grep -E 'SCRIPT|SHADER ERROR' \$D/log | sort | uniq -c | head
awk '/^STATS/ { n=\$2; for(i=3;i<=NF;i++) { if (\$i ~ /=/) break; n=n\" \"\$i } match(\$0, /gpu=[0-9.]+/); g=substr(\$0, RSTART+4, RLENGTH-4)+0; if (g>m[n]) m[n]=g; l[n]=g; c[n]++ } END { for (n in m) printf \"%-20s zuletzt %5.2f ms, hoechstens %5.2f ms (%d Werte)\n\", n, l[n], m[n], c[n] }' \$D/log
rm -rf \$D"
