#!/bin/bash
# Builds the Linux version and copies it to the SteamOS PC (adds a desktop icon).
# Usage: ./deploy-steamos.sh [user@host]
set -euo pipefail
cd "$(dirname "$0")"
[ -f tools/pc.env ] && . tools/pc.env  # see tools/pc.sh
H="${1:-${PC:-deck@steamdeck.local}}"
SSH=(ssh -o ConnectTimeout=6 -o StrictHostKeyChecking=yes ${PC_KEY:+-o HostKeyAlias=$PC_KEY})
"${SSH[@]}" "$H" 'mkdir -p ~/Games/Klangrausch ~/.local/share/applications'
mkdir -p build/linux
.tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --export-release Linux "$PWD/build/linux/klangrausch.x86_64"
tools/modules.sh
rm -rf build/linux/modules; cp -R build/modules build/linux/modules
cp tools/klangrausch.sh tools/register.py tools/serve_modules.py build/linux/; cp app/icon.png build/linux/
rsync -a -e "${SSH[*]}" build/linux/ "$H:Games/Klangrausch/"
"${SSH[@]}" "$H" 'cat > ~/.local/share/applications/klangrausch.desktop <<X
[Desktop Entry]
Type=Application
Name=Klangrausch
Comment=Musik-Visuals in SteamVR
Exec=$HOME/Games/Klangrausch/klangrausch.sh
Icon=$HOME/Games/Klangrausch/icon.png
Categories=AudioVideo;
X
command -v ffmpeg >/dev/null || echo "ffmpeg FEHLT: ohne gibt es weder Radio noch Audius"
grep -qa "Games/Klangrausch/klangrausch.sh" ~/.local/share/Steam/userdata/*/config/shortcuts.vdf 2>/dev/null \
  || steamos-add-to-steam ~/.local/share/applications/klangrausch.desktop >/dev/null 2>&1 || echo "Nicht in Steam eingetragen"
python3 ~/Games/Klangrausch/register.py
ls ~/Games/Klangrausch'
