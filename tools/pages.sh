#!/bin/bash
# Puts the website (web/) on GitHub Pages (branch gh-pages), with the overview of all modules, to look at only: no packages.
# What is public then is what lies in app/modules here, so commit and push that first.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -z "$(git status --porcelain app/modules web)" ] || { echo "app/modules oder web hat Änderungen, die noch nicht gesichert sind"; exit 1; }
V=$(sed -n 's/^config\/version="\(.*\)"/\1/p' app/project.godot)
curl -sfIL -o /dev/null "https://github.com/kode7/klangrausch/releases/download/v$V/Klangrausch-Setup.exe" || { echo "Den Installer $V gibt es noch nicht, der Download ginge ins Leere"; exit 1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
KR_TO="$T/site" tools/modules.sh
[ "$(ls app/modules | wc -l)" -eq "$(ls "$T/site"/*.pck | wc -l)" ] || { echo "Nicht alle Module gepackt, nichts veröffentlicht"; exit 1; }
rm "$T/site"/*.pck; cp app/fonts/*.txt "$T/site/"; touch "$T/site/.nojekyll"
export GIT_INDEX_FILE="$T/index"
repo=$(git rev-parse --absolute-git-dir)
(cd "$T/site" && git --git-dir="$repo" --work-tree=. add -A -f .)
tree=$(git write-tree)
git fetch -q origin gh-pages 2>/dev/null && old=$(git rev-parse FETCH_HEAD) || old=
new=$(git commit-tree "$tree" ${old:+-p $old} -m "Website from $(git rev-parse --short HEAD)")
git push -q origin "$new:refs/heads/gh-pages"
echo "Veröffentlicht: https://kode7.github.io/klangrausch/"
