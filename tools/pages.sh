#!/bin/bash
# Puts the website (web/) on GitHub Pages (branch gh-pages), with all modules for the app to fetch.
# The catalog is signed here: whoever holds the key decides what runs on everybody's computer, so look at
# other people's modules before. What becomes public is what lies in app/modules, so commit and push that first.
set -euo pipefail
cd "$(dirname "$0")/.."
KEY="${KR_KEY:-$HOME/.config/klangrausch/unterschrift.pem}"; SITE=https://kode7.github.io/klangrausch
[ -z "$(git status --porcelain app/modules web NEUES.md)" ] || { echo "app/modules, web oder NEUES.md hat Änderungen, die noch nicht gesichert sind"; exit 1; }
[ -f "$KEY" ] || { echo "Der Schlüssel fehlt: $KEY"; exit 1; }
[ "$(openssl rsa -in "$KEY" -pubout 2>/dev/null)" = "$(sed -n '/^const KEY/,/END PUBLIC KEY/p' app/scripts/modules.gd | sed 's/^const KEY := """//')" ] \
  || { echo "Der Schlüssel passt nicht zu dem in app/scripts/modules.gd"; exit 1; }
V=$(sed -n 's/^config\/version="\(.*\)"/\1/p' app/project.godot)
curl -sfIL -o /dev/null "https://github.com/kode7/klangrausch/releases/download/v$V/Klangrausch-Setup.exe" || { echo "Den Installer $V gibt es noch nicht, der Download ginge ins Leere"; exit 1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
KR_TO="$T/site" tools/modules.sh
[ "$(ls app/modules | wc -l)" -eq "$(ls "$T/site"/*.pck | wc -l)" ] || { echo "Nicht alle Module gepackt, nichts veröffentlicht"; exit 1; }
# Whoever has a version keeps it, so what changed needs a new number.
curl -sf "$SITE/catalog.json" > "$T/old.json" || { echo "Der alte Katalog ist nicht erreichbar"; exit 1; }
python3 - "$T/old.json" "$T/site/catalog.json" <<'P' || exit 1
import json, sys
old, new = ({(m["id"], m["version"]): m["sha256"] for m in json.load(open(f))} for f in sys.argv[1:])
same = [" ".join(k) for k in new if old.get(k, new[k]) != new[k]]
sys.exit("Geändert, aber mit alter Version: " + ", ".join(same) if same else 0)
P
tools/sign.sh "$T/site/catalog.json" "$KEY" > "$T/site/catalog.signed"
# What the apps out there ask for at every start, see app/scripts/updater.gd.
gh release view "v$V" --repo kode7/klangrausch --json assets,isDraft > "$T/release.json"
python3 tools/update_note.py "$V" "$T/release.json" > "$T/update.json" || exit 1
tools/sign.sh "$T/update.json" "$KEY" > "$T/site/update.signed"
[ "${1:-}" = probe ] && { ls -l "$T/site" | awk '{print $5, $9}'; echo "Nur geprobt, nichts veröffentlicht"; exit 0; }
cp app/fonts/*.txt "$T/site/"; touch "$T/site/.nojekyll"
export GIT_INDEX_FILE="$T/index"
repo=$(git rev-parse --absolute-git-dir)
(cd "$T/site" && git --git-dir="$repo" --work-tree=. add -A -f .)
tree=$(git write-tree)
git fetch -q origin gh-pages 2>/dev/null && old=$(git rev-parse FETCH_HEAD) || old=
new=$(git commit-tree "$tree" ${old:+-p $old} -m "Website from $(git rev-parse --short HEAD)")
git push -q origin "$new:refs/heads/gh-pages"
echo "Veröffentlicht: $SITE/"
