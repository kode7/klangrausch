#!/bin/bash
# The whole way of a module: pack, serve, fetch, show. With broken and tampered ones too.
# On the Mac; "tools/moduletest.sh pc" does it with the finished app on the gaming PC, but not while SteamVR runs there.
cd "$(dirname "$0")/.."; T=$(mktemp -d); trap 'kill $SERVER 2>/dev/null; rm -rf "$T"' EXIT
make() {  # version, key=value for module.json
  cp -R app/modules/kaleidoskop "$T/from/kaleidoskop@$1"
  python3 - "$T/from/kaleidoskop@$1/module.json" "$1" "${@:2}" <<'P'
import json, sys
p, v, *more = sys.argv[1:]; m = json.load(open(p)); m["version"] = v
for x in more: k, w = x.split("="); m[k] = json.loads(w)
json.dump(m, open(p, "w"))
P
}
mkdir -p "$T/from"
make 9.0.1 'expires="2020-01-01"'; make 9.1.0; make 9.2.0; make 9.3.0; make 9.4.0 api=99; make 9.5.0 'engine="9.9"'
# New code in the shader, so that no cache knows it.
echo "vec3 fresh(vec3 c) { return c.gbr * $(date +%s).0 / $(date +%s).0; }" >> "$T/from/kaleidoskop@9.1.0/look.gdshader"
echo "this is not a script" >> "$T/from/kaleidoskop@9.2.0/main.gd"
cp -R app/modules/quallen "$T/from/probe"; sed -i '' 's/"id": "quallen"/"id": "probe"/; s/"name": "[^"]*"/"name": "Probe"/' "$T/from/probe/module.json"
mkdir "$T/shop"; KR_FROM="$T/from" KR_TO="$T/shop" tools/modules.sh | grep -v " KB"
printf 'x' >> "$T/shop/kaleidoskop-9.3.0.pck"
openssl genrsa -out "$T/key.pem" 3072 2>/dev/null; openssl rsa -in "$T/key.pem" -pubout > "$T/shop.pub" 2>/dev/null
tools/sign.sh "$T/shop/catalog.json" "$T/key.pem" > "$T/shop/catalog.signed"
if [ "${1:-}" = pc ]; then
  tools/pc.sh 'pgrep -x vrserver >/dev/null' && { echo "SteamVR läuft, nichts getestet"; exit 1; }
  .tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --export-release Linux "$PWD/build/linux/klangrausch.x86_64" 2>&1 | grep -E "SCRIPT|Parse|SHADER"
  cp build/linux/klangrausch.x86_64 tools/serve_modules.py "$T/"; rm -rf "$T/from" "$T/key.pem"
  COPYFILE_DISABLE=1 tar -C "$T" -cf - . | tools/pc.sh 'rm -rf /tmp/krmod; mkdir -p /tmp/krmod && tar -C /tmp/krmod -xf -'
  tools/pc.sh 'cd /tmp/krmod; python3 serve_modules.py shop 8759 & S=$!; sleep 0.5
    export XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus DISPLAY=:1 XDG_DATA_HOME=/tmp/krmod/data KR_SHOP=http://127.0.0.1:8759/ KR_MODULES=/tmp/krmod/here/ KR_PROBE_KEY=/tmp/krmod/shop.pub
    for run in 1 2; do timeout 60 ./klangrausch.x86_64 --display-driver x11 --xr-mode off --audio-driver Dummy --rendering-method forward_plus --resolution 1600x1000 -- --test-modules 2>&1 < /dev/null | grep -E "MODULTEST|SCRIPT|at: GDS|WARNING: Modul"; done
    kill $S; cd /; rm -rf /tmp/krmod'
  exit
fi
python3 tools/serve_modules.py "$T/shop" 8759 & SERVER=$!; disown
sleep 0.5
for path in / /../module.json /%2e%2e/etc/passwd /catalog.json; do
  echo "Server $path: $(curl -s -o /dev/null -w '%{http_code}' --path-as-is "http://127.0.0.1:8759$path")"; done
export KR_SHOP=http://127.0.0.1:8759/ KR_MODULES="$T/here/" KR_PROBE_KEY="$T/shop.pub" SHOT_DIR="${SHOT_DIR:-$PWD/shots}"
for run in 1 2; do timeout 60 .tools/godot/Godot.app/Contents/MacOS/Godot --path app --xr-mode off --audio-driver Dummy --rendering-method forward_plus --resolution 1000x640 -- --test-modules 2>&1 \
  | grep -E "MODULTEST|SCRIPT|at: GDS|WARNING: Modul"; done
