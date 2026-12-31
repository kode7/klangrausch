#!/bin/bash
# Modules of one's own: begin, change, break, pass on, take in, remove, and what happens after a crash. A window
# opens for each part, three at a time, for about a minute. RM=gl_compatibility tries the light version. APP=<finished app> takes that instead of the project.
cd "$(dirname "$0")/.."; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME="$PWD/build/workshoptest" KR_ZIPS="$T" KR_SOURCES="$PWD/app/modules" KR_CHUNKS=1; mkdir -p "$HOME"
python3 -I - "$T" <<'P'
import json, sys, zipfile
to, sample = sys.argv[1], "app/vorlage/"
code = {n: open(sample + n + ".txt").read() for n in ["main.gd", "look.gdshader", "module.json"]}
def module(id, **more):
    m = json.loads(code["module.json"]); m.update(id=id, name=id.title(), author="Jemand", published="2026-12-31"); m.update(more); return json.dumps(m)
def zipped(name, files):
    with zipfile.ZipFile(f"{to}/{name}", "w") as z:
        for path, text in files: z.writestr(path, text)
def whole(at, id, **more): return [(at + "module.json", module(id, **more)), (at + "main.gd", code["main.gd"]), (at + "look.gdshader", code["look.gdshader"])]
zipped("leer.zip", [("lies.txt", "nichts")])
open(f"{to}/kaputt.zip", "w").write("kein ZIP")
zipped("zwei.zip", whole("", "eins") + whole("repo-main/zwei/", "zwei") + [("__MACOSX/._module.json", "x"), ("__MACOSX/repo-main/zwei/module.json", "x")])
bad = "\n\nfunc never() -> void:\n\tOS.execute(\"rm\", [])\n\tFileAccess.open(\"x\", 1)\n\tHTTPRequest.new()\n"
zipped("boese.zip", [("a/module.json", module("gliter")), ("a/main.gd", code["main.gd"] + bad), ("a/look.gdshader", code["look.gdshader"]),
    ("a/../raus.gd", "extends Node"), ("../raus.gd", "extends Node"), ("a/unter/raus.gd", "extends Node"), ("a/start.sh", "echo"), ("a/.versteckt.gd", "x")])
zipped("alt.zip", whole("x/", "spaeter", api=99))
zipped("weg.zip", whole("x/", "../../weg"))
P
run() {  # step, folder
  STEP="$1" KR_OWN="$T/$2/" timeout 100 "${APP:-.tools/godot/Godot.app/Contents/MacOS/Godot}" $([ -n "${APP:-}" ] || echo --path app) --xr-mode off --audio-driver Dummy --rendering-method "${RM:-forward_plus}" --resolution 640x400 -- --test-workshop > "$T/$1.log" 2>&1
  [ $? != 124 ] || echo "WERKSTATT FEHLER: $1 wurde nicht fertig" >> "$T/$1.log"
}
(run bauen a; run sterben a 2> /dev/null; run danach a) & run einspielen b & run ersetzen c &
wait
for step in bauen sterben danach einspielen ersetzen; do echo "== $step"; grep -E "WERKSTATT|SCRIPT ERROR|at: GDS|WARNING: Modul" "$T/$step.log"; done
[ -z "${LOG:-}" ] || cat "$T"/*.log > "$LOG"
