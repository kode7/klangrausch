#!/bin/bash
# Films visuals and counts flashes: tools/flash.sh "2 6 12" [bpm ...]; needs the desktop renderer.
cd "$(dirname "$0")/.."; T=$(mktemp -d); vis=$1; shift
export KR_CHANCE=${KR_CHANCE:-0}  # the same beginning each time
n=0; for b in "${@:-120}"; do for v in $vis; do mkdir -p $T/$b
  SHOT_DIR=$T/$b ONLY=$v KR_BPM=$b KR_CHUNKS=${CHUNKS:-1} perl -e 'alarm 80; exec @ARGV' .tools/godot/Godot.app/Contents/MacOS/Godot --path app --xr-mode off \
    --audio-driver Dummy --rendering-method forward_plus --fixed-fps 60 --resolution 640x400 -- --flash > $T/$b/$v.log 2>&1 || echo "ABGEBROCHEN: Visual $v bei $b BPM, Ergebnis ungültig" &
  n=$((n+1)); [ $((n % 3)) = 0 ] && wait  # more at once exhausts Metal
done; done; wait
for b in "${@:-120}"; do echo "== $b BPM"; grep -hE "SCRIPT|SHADER" $T/$b/*.log | sort | uniq -c; python3 tools/flashcheck.py $T/$b/*.lum; done; rm -rf "$T"
