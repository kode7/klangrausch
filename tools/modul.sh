#!/bin/bash
# Makes and checks a module of one's own; docs/module.md explains what goes into it.
#   tools/modul.sh neu <id> "<Name>" [author]   a new one from tools/vorlage, in app/modules/<id>
#   tools/modul.sh test <id>                    errors, pictures and flashes, as the finished package; under a minute
#   tools/modul.sh bild <id> [seconds]          takes the preview anew, that long after it appeared
#   tools/modul.sh pc <id>                      onto the gaming PC, without building the app again
cd "$(dirname "$0")/.."
export KR_CHANCE=${KR_CHANCE:-0}
G=.tools/godot/Godot.app/Contents/MacOS/Godot; what=${1:-}; id=${2:-}; M="app/modules/$id"
[[ "$id" =~ ^[a-z][a-z0-9-]{1,39}$ ]] || { sed -n 2,6p "$0"; exit 1; }
[ "$what" = neu ] || [ -f "$M/module.json" ] || { echo "$M/module.json gibt es nicht"; exit 1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
ERR="SCRIPT ERROR|SHADER ERROR|Parse Error|ERROR: res://|ERROR: Failed|WARNING: Modul|at: .*res://modules/"
version() { python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' "$M/module.json"; }
import() { timeout 50 $G --headless --path app --import 2>&1 | grep -E "$ERR"; }
# Unpacks a module into the folder where the app looks for fetched ones.
put() {  # shop, folder
  python3 -I - "$1" "$2" "$id" <<'P'
import json, os, shutil, sys
shop, here, id = sys.argv[1:]
m = max((m for m in json.load(open(shop + "/catalog.json")) if m["id"] == id), key=lambda m: [int(x) for x in m["version"].split(".")])
name, to = f"{shop}/{id}-{m['version']}", f"{here}/{id}/{m['version']}"
os.makedirs(to); shutil.copy(name + ".pck", to + "/module.pck"); shutil.copy(name + ".png", to + "/preview.png")
json.dump(m, open(to + "/module.json", "w"), indent="\t", ensure_ascii=False)
P
}
shot() {  # name, renderer, settings ...
  mkdir -p "$T/$1"
  local ended=0
  for try in 1 2; do  # now and then a window never draws anything, then once more
    env SHOT_DIR="$T/$1" ONLY="$id" KR_CHUNKS=1 "${@:3}" timeout $((25 + ${LATE:-0})) $G --path app --xr-mode off --audio-driver Dummy --rendering-method "$2" --resolution 1280x800 -- --shots > "$T/$1.log" 2>&1
    ended=$?; [ $ended = 124 ] || break; touch "$T/$1.hing"; [ -n "${ONCE:-}" ] && return
  done
  [ $ended = 124 ] || rm -f "$T/$1.hing"
  grep -E "$ERR" "$T/$1.log" | sort -u | head -12
}
picture() { sips -z 320 512 "$(ls "$T/$1"/*.png | head -1)" --out "$M/preview.png" > /dev/null && echo "Vorschaubild: $M/preview.png"; }

case $what in
neu)
  [ -e "$M" ] && { echo "$M gibt es schon"; exit 1; }
  cp -R tools/vorlage "$M"
  python3 -I - "$M/module.json" "$id" "${3:-$id}" "${4:-$(git config user.name)}" <<'P'
import datetime, json, sys
p, id, name, author = sys.argv[1:]; m = json.load(open(p))
m.update(id=id, name=name, author=author or "unbekannt", published=datetime.date.today().isoformat())
json.dump(m, open(p, "w"), indent="\t", ensure_ascii=False); open(p, "a").write("\n")
P
  echo "$M ist angelegt. Prüfen mit: tools/modul.sh test $id" ;;
bild)
  import; LATE="${3:-4}" shot voll forward_plus WAIT="${3:-4}"; [ -e "$T/voll.hing" ] && { echo "Das Fenster hing, bitte nochmal"; exit 1; }; picture voll ;;
test)
  bad=0; fail() { echo "FEHLER: $*"; bad=1; }
  grep -nE "^class_name" "$M"/*.gd && fail "class_name geht nicht: Zwei Versionen eines Moduls hätten denselben Namen."
  grep -nE "res://modules/" "$M"/*.{gd,gdshader,gdshaderinc,glsl} 2>/dev/null && fail "Dateien des Moduls relativ laden (preload(\"sim.gd\"), folder()): Im Paket liegen sie woanders."
  grep -nE "exp\(-pow\(" "$M"/*.{gdshader,gdshaderinc,glsl} 2>/dev/null && fail "pow() mit negativer Zahl lässt auf AMD ganze Formen verschwinden: bump(x) nehmen."
  grep -hoE "https?://(www\.)?shadertoy\.com/view/[A-Za-z0-9]+" "$M"/*.{gd,gdshader,gdshaderinc,glsl} 2>/dev/null | sort -u | while read -r u; do grep -q "$u" "$M/module.json" || echo "$u"; done | grep . && fail "Diese Vorlagen stehen im Code, aber nicht unter \"sources\" in module.json."
  light=1; grep -q '"compute"' "$M/module.json" && light=0
  # With a simpler version for those without compute shaders it needs nothing; "leicht" then shows whether that is true.
  ls "$M"/*.glsl > /dev/null 2>&1 && [ $light = 1 ] && ! grep -qE "^[^#]*\brich\b" "$M/main.gd" && fail "Compute-Shader brauchen \"needs\": [\"compute\"] in module.json, oder eine einfache Fassung für alle, bei denen rich nicht gilt."
  import
  # As a package, and newer than the one lying in the project: this is what others will get.
  mkdir "$T/from"; cp -R "$M" "$T/from/$id"; [ -f "$M/preview.png" ] || cp app/icon.png "$T/from/$id/preview.png"
  sed -i '' -E 's/("version": *)"[^"]*"/\1"9999.0.0"/' "$T/from/$id/module.json"
  KR_FROM="$T/from" KR_TO="$T/shop" tools/modules.sh | grep -E "^MODUL .*falsch|SCRIPT ERROR"
  [ -f "$T/shop/$id-9999.0.0.pck" ] || { fail "Es ließ sich nicht packen."; exit 1; }
  put "$T/shop" "$T/here"; export KR_MODULES="$T/here/"
  take() { case $1 in
    voll) shot voll forward_plus WAIT=4 ;;
    hand) shot hand forward_plus WAIT=4 KR_GRAB=0.4,0.5,0.2,0.1 KR_HAND=1 ;;
    koerper) shot koerper forward_plus WAIT=5 KR_BODY=1 ;;
    leicht) shot leicht gl_compatibility WAIT=4 ;;
  esac; }
  body=0; grep -qE "^[^#]*\blink\(" "$M/main.gd" && body=1
  ONCE=1 take voll & ONCE=1 take hand & [ $light = 1 ] && ONCE=1 take leicht &
  wait
  [ $body = 1 ] && ONCE=1 take koerper
  for n in voll hand koerper leicht; do [ -e "$T/$n.hing" ] && { echo "$n: Das Fenster hing, zweiter Versuch"; take $n; }; done
  mkdir -p "shots/$id"; rm -f "shots/$id"/*.{png,log}
  for n in voll hand koerper leicht; do
    [ $n = leicht ] && [ $light = 0 ] && continue
    [ $n = koerper ] && { [ $body = 0 ] && continue; grep "^VERKNÜPFT" "$T/$n.log"; grep -q "^VERKNÜPFT.*FEHLER" "$T/$n.log" && fail "Eine Verknüpfung bewegt ihr Ziel nicht, obwohl sich alles am Körper bewegt."; }
    line=$(grep "^SHOT" "$T/$n.log"); cp "$T/$n"/*.png "shots/$id/$n.png" 2>/dev/null; cp "$T/$n.log" "shots/$id/"
    [ -e "$T/$n.hing" ] && { fail "$n: Das Fenster hing auch beim zweiten Mal. Einfach nochmal prüfen."; continue; }
    grep -q "modules/$id/9999.0.0" <<<"$line" || fail "$n: Das Paket startet nicht, siehe shots/$id/$n.log."
    grep -q "fast schwarz" <<<"$line" && fail "$n: Das Bild ist fast schwarz. Ohne weitere Meldung ist es oft eine Wurzel oder Potenz aus etwas Negativem."
    grep -qE "$ERR" "$T/$n.log" && fail "$n: siehe Meldungen oben."
    [[ $n = hand || $n = koerper ]] || echo "$n: $(grep -oE "fps=[0-9]+" <<<"$line") auf diesem Rechner, nur ein grober Anhalt"
  done
  [ $bad = 0 ] || { echo "Blitztest ausgelassen, erst die Fehler beheben. Bilder: shots/$id/"; exit 1; }
  flashes=$(tools/flash.sh "$id" 90 128 174); grep -E "^==|Blitze|UNGÜLTIG|ABGEBROCHEN" <<<"$flashes"
  if [ $body = 1 ]; then  # and with a body that never stops moving and hammers on every button
    moved=$(KR_BODY=1 tools/flash.sh "$id" 128); echo "== mit bewegtem Körper"; grep -E "Blitze|UNGÜLTIG|ABGEBROCHEN" <<<"$moved"
    [ "$(grep -c " ok$" <<<"$moved")" = 1 ] || fail "Mit bewegtem Körper blitzt es. Verknüpfungen, die heller oder dunkler machen, brauchen .light()."
  fi
  if grep -qE "a_(kick|snare|hat|pad|tension|drop|wide|bright)|attuned\(|Audio\.(kick|snare|hat|pad|tension|drop|wide|bright)" "$M"/*.{gd,gdshader,gdshaderinc,glsl} 2>/dev/null; then  # a drop and a full change of mood every six seconds
    shown=$(KR_SHOW=1 tools/flash.sh "$id" 90 128); echo "== mit Drops und wechselnder Stimmung"; grep -E "Blitze|UNGÜLTIG|ABGEBROCHEN" <<<"$shown"
    [ "$(grep -c " ok$" <<<"$shown")" = 2 ] || fail "Mit Drops und wechselnder Stimmung blitzt es: weniger Weite oder schwächere Wellen."
  fi
  [ "$(grep -c " ok$" <<<"$flashes")" = 3 ] || fail "Blitztest bei 90, 128 oder 174 BPM nicht bestanden."
  [ -f "$M/preview.png" ] || picture voll
  echo "Bilder: shots/$id/"; [ $bad = 0 ] && echo "ALLES OK: $id $(version)"; exit $bad ;;
pc)
  tools/modules.sh | grep -E "^MODUL .*falsch|SCRIPT ERROR"; put build/modules "$T/here"
  [ -f tools/pc.env ] && . tools/pc.env; H="${PC:-deck@steamdeck.local}"
  SSH="ssh -o ConnectTimeout=6 -o StrictHostKeyChecking=yes ${PC_KEY:+-o HostKeyAlias=$PC_KEY}"
  to=".local/share/godot/app_userdata/Klangrausch/modules"
  $SSH "$H" "mkdir -p $to" && rsync -a -e "$SSH" "$T/here/" "$H:$to/" && echo "$id $(version) liegt auf dem PC und erscheint beim nächsten Start von Klangrausch." ;;
*) sed -n 2,6p "$0"; exit 1 ;;
esac
