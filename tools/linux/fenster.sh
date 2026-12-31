#!/bin/bash
# Klangrausch as a player in a window, without a headset and without SteamVR.
cd "$(dirname "$(readlink -f "$0")")"
exec ./klangrausch.x86_64 --xr-mode off --rendering-method forward_plus "$@"
