#!/bin/bash
# Puts Klangrausch into the start menu, and into SteamVR's library if there is one. Changes nothing
# else and needs no administrator. To undo it: ./einrichten.sh --weg
cd "$(dirname "$(readlink -f "$0")")"; HERE=$PWD
MENU="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
if [ "${1:-}" = --weg ]; then
  rm -f "$MENU/klangrausch.desktop" "$MENU/klangrausch-vr.desktop"; echo "Aus dem Startmenü entfernt"
  command -v python3 > /dev/null && python3 register.py --weg
  exit 0
fi
mkdir -p "$MENU"
entry() { printf '[Desktop Entry]\nType=Application\nName=%s\nComment=%s\nExec="%s"\nIcon=%s\nCategories=AudioVideo;\n' "$2" "$3" "$HERE/$4" "$HERE/icon.png" > "$MENU/$1.desktop"; }
entry klangrausch "Klangrausch" "Musik-Visuals im Fenster" fenster.sh
entry klangrausch-vr "Klangrausch in der Brille" "Musik-Visuals in SteamVR" klangrausch.sh
echo "Im Startmenü: Klangrausch und Klangrausch in der Brille"
command -v python3 > /dev/null && python3 register.py
command -v ffmpeg > /dev/null || echo "ffmpeg fehlt: Ohne gibt es weder Radio noch Audius. Es steckt in der Paketverwaltung, etwa: sudo apt install ffmpeg"
exit 0
