#!/bin/bash
# Starts Klangrausch in SteamVR. SteamVR must already be running with the headset connected.
# Extra arguments go to Godot. --xr-mode off stays in the window, --rendering-method gl_compatibility is the light fallback.
cd "$(dirname "$(readlink -f "$0")")"
[ -e stats ] && export KR_STATS=1  # frame rate and particle count go to klangrausch.log; deploy-steamos.sh asks for it
# SteamVR writes down where it is. That may be on another disk than Steam.
told=$(tr -d '\n' 2> /dev/null < "${XDG_CONFIG_HOME:-$HOME/.config}/openvr/openvrpaths.vrpath" | sed -n 's/.*"runtime"[^[]*\[[^"]*"\([^"]*\)".*/\1/p')
for d in "$told" {"$HOME/.local/share/Steam","$HOME/.steam/steam","$HOME/.steam/debian-installation"}/steamapps/common/SteamVR; do
  j="$d/steamxr_linux64.json"
  [ -f "$j" ] && export XR_RUNTIME_JSON="$j" && break
done
[ -n "${XR_RUNTIME_JSON:-}" ] || echo "SteamVR nicht im Standardordner gefunden, nutze die System-Einstellung" >&2
S=$PWD  # where the log goes: beside the app, unless that lies somewhere only the administrator may write
[ -w "$S" ] || { S="${XDG_STATE_HOME:-$HOME/.local/state}/klangrausch"; mkdir -p "$S"; }
export KR_QUIT_FILE="$S/quit"
rm -f "$KR_QUIT_FILE"
[ -f "$S/klangrausch.log" ] && mv -f "$S/klangrausch.log" "$S/klangrausch.prev.log"  # keeps the reason for the last exit
# Never kill the app directly: that takes SteamVR down with it.
trap 'touch "$KR_QUIT_FILE"' TERM INT HUP
./klangrausch.x86_64 --display-driver x11 --rendering-method forward_plus "$@" > "$S/klangrausch.log" 2>&1 &
APP=$!
while kill -0 $APP 2>/dev/null; do wait $APP; done
rm -f "$KR_QUIT_FILE"
