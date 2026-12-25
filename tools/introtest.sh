#!/bin/bash
# Pictures and flash test of the opening: tools/introtest.sh "1 3 5 8 12 16.3 18 22"; pictures land in shots/intro_*.png
cd "$(dirname "$0")/.."; T=$(mktemp -d); mkdir -p shots; G=.tools/godot/Godot.app/Contents/MacOS/Godot
SHOT_DIR=$T KR_BEATS=${1:-"1 3 5 8 12 16.3 18 22"} KR_CHUNKS=1 perl -e 'alarm 80; exec @ARGV' $G --path app --xr-mode off --audio-driver Dummy \
  --rendering-method ${2:-forward_plus} --fixed-fps 60 --resolution ${RES:-1200x900} -- --test-intro > $T/log 2>&1 || echo "ABGEBROCHEN"
grep -E "SCRIPT|SHADER|INTROTEST|at: " $T/log | sort | uniq -c | head; python3 tools/flashcheck.py $T/*.lum; rm -f shots/intro_*.png; mv $T/*.png shots/ 2>/dev/null; rm -rf "$T"
