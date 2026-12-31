#!/usr/bin/env python3
"""What the app reads to find out about a new version: update_note.py 0.3.1 release.json > update.json

release.json comes from "gh release view v0.3.1 --json assets,isDraft", so the checksums are those of the packages
as they lie at GitHub. What is new comes from NEUES.md. tools/pages.sh signs the note and puts it on the website.
"""
import json
import pathlib
import re
import sys

ENDS = {"windows": "windows.zip", "linux": "linux.tar.gz", "mac": "mac.zip", "quest": "quest.apk"}

version, release = sys.argv[1], json.load(open(sys.argv[2]))
if release["isDraft"]:
    sys.exit(f"{version} ist noch ein Entwurf")
part = re.search(rf"^## {re.escape(version)}\n(.*?)(?=^## |\Z)", (pathlib.Path(__file__).parent.parent / "NEUES.md").read_text("utf-8"), re.M | re.S)
news = re.findall(r"^- (.+)$", part[1], re.M) if part else []
if not 1 <= len(news) <= 4 or max(map(len, news)) > 60:
    sys.exit(f"NEUES.md braucht für {version} einen bis vier Punkte, je höchstens 60 Zeichen")
there = {asset["name"]: asset for asset in release["assets"]}
files = {}
for kind, end in ENDS.items():
    name = f"klangrausch-{version}-{end}"
    if name not in there:
        sys.exit(f"Der Fassung {version} fehlt {name}")
    way, digest = there[name]["digest"].split(":")
    if way != "sha256":
        sys.exit(f"Unbekannte Prüfsumme: {way}")
    files[kind] = {"name": name, "sha256": digest, "size": there[name]["size"]}
json.dump({"app": "klangrausch", "version": version, "news": news, "files": files}, sys.stdout, ensure_ascii=False)
