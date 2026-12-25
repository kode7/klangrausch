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
# Never kill the app directly: that takes SteamVR down with it.
trap 'touch "$KR_QUIT_FILE"' TERM INT HUP
./klangrausch.x86_64 --display-driver x11 --rendering-method forward_plus "$@" > klangrausch.log 2>&1 &
while kill -0 $! 2>/dev/null; do wait $!; done
pkill -TERM -f "[c]omment=klangrausch-radio"
# Only Klangrausch's own hidden browser, in case the app could not close it itself.
pkill -TERM -f "[u]ser-data-dir=$HOME/.var/app/org.chromium.Chromium/data/klangrausch"
rm -f "$KR_QUIT_FILE"
