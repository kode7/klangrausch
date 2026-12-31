#!/bin/bash
# What a frame costs with each visual: graphics card, engine and scripts, in milliseconds. Nothing else should run.
#   tools/perftest.sh [visual,visual ...]      here; "leer" is the picture without any visual
#   tools/perftest.sh pc [visual,visual ...]   on the gaming PC for two eyes of the headset, in an invisible window
#                                              and without SteamVR noticing. FRESH=0 takes the build of last time
# SONG=1 with music that is analysed, MENU=0..2 with the menu open, RM=gl_compatibility, SIZE=2560x1600, EYES=3072x3216,
# BLEND=1 changes from each to the next instead, and measures the longest frames on the way,
# SHOTS=<folder> also brings the picture of the left eye,
# KR_TRY="glow0" also measures it without glow, see measure.gd
cd "$(dirname "$0")/.."
G=.tools/godot/Godot.app/Contents/MacOS/Godot
export KR_INTRO=0 KR_CHANCE=0 KR_CHUNKS=${KR_CHUNKS:-4}
if [ "${1:-}" = pc ]; then
  tools/pc.sh 'pgrep -x vrserver >/dev/null || pgrep -f "^./klangrausch.x86_64|^./app --display-driver x11" >/dev/null' && { echo "Dort läuft SteamVR, Klangrausch oder schon eine Messung, nichts gemessen"; exit 1; }
  if [ "${FRESH:-1}" = 1 ]; then
    $G --headless --path app --export-release Linux "$PWD/build/linux/klangrausch.x86_64" 2>&1 | grep -E "SCRIPT|Parse|SHADER"
    tools/pc.sh 'mkdir -p /tmp/krperf; cat > /tmp/krperf/app; chmod +x /tmp/krperf/app' < build/linux/klangrausch.x86_64
  fi
  SET="${SHOTS:+SHOT_DIR=/tmp/krperf} ONLY=${2:-} EYES=${EYES:-3072x3216}"; for v in KR_INTRO KR_CHANCE KR_CHUNKS KR_TRY BLEND SONG MENU KR_BODY KR_LEVEL KR_RAYS; do [ -n "${!v:-}" ] && SET="$SET $v='${!v}'"; done
  tools/pc.sh "cd /tmp/krperf; export XDG_RUNTIME_DIR=/run/user/1000 XR_RUNTIME_JSON=/tmp/krperf/none.json XDG_DATA_HOME=/tmp/krperf/data
    timeout ${LONG:-110} gamescope --backend headless -W 3200 -H 1600 -r $([ -n "${BLEND:-}" ] && echo 90 || echo 240) -- timeout ${LONG:-108} env $SET ./app --display-driver x11 --audio-driver Dummy --rendering-method forward_plus --resolution 3200x1600 -- --measure > log 2>&1 < /dev/null
    [ -n '${SHOTS:-}' ] || rm -f *.png; grep -aE 'PERF|WECHSEL|SCRIPT|SHADER|at: GDS' log" < /dev/null
  [ -n "${SHOTS:-}" ] && tools/pc.sh 'cd /tmp/krperf; tar -cf - *.png; rm -f *.png' | tar -C "$SHOTS" -xf -
  exit
fi
export HOME="$PWD/build/perftest"; mkdir -p "$HOME"
ONLY="${1:-}" timeout ${LONG:-110} $G --path app --xr-mode off --disable-vsync --audio-driver Dummy \
  --rendering-method "${RM:-forward_plus}" --resolution "${SIZE:-1920x1200}" -- --measure 2>&1 | grep -E "PERF|WECHSEL|SCRIPT|at: .*gd"
