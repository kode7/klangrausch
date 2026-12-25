#!/bin/bash
# Starts Klangrausch in SteamVR. SteamVR must already be running with the headset connected.
# Extra arguments go to Godot. --rendering-method gl_compatibility is the light fallback.
cd "$(dirname "$0")"
export KR_STATS=1  # frame rate and particle count go to klangrausch.log
for d in "$HOME/.local/share/Steam" "$HOME/.steam/steam"; do
  j="$d/steamapps/common/SteamVR/steamxr_linux64.json"
  [ -f "$j" ] && export XR_RUNTIME_JSON="$j" && break
done
[ -n "${XR_RUNTIME_JSON:-}" ] || echo "SteamVR nicht im Standardordner gefunden, nutze die System-Einstellung" >&2
export KR_QUIT_FILE="$PWD/quit"
rm -f "$KR_QUIT_FILE"
[ -f klangrausch.log ] && mv -f klangrausch.log klangrausch.prev.log  # keeps the reason for the last exit
python3 serve_modules.py modules 2>/dev/null &  # the catalog; ends at once if another one runs already
SHOP=$!
# Never kill the app directly: that takes SteamVR down with it.
trap 'touch "$KR_QUIT_FILE"' TERM INT HUP
./klangrausch.x86_64 --display-driver x11 --rendering-method forward_plus "$@" > klangrausch.log 2>&1 &
APP=$!
while kill -0 $APP 2>/dev/null; do wait $APP; done
kill $SHOP 2>/dev/null
rm -f "$KR_QUIT_FILE"
