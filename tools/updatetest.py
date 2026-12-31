#!/usr/bin/env python3
"""The whole way of an update with a finished package, silent and without a window:
updatetest.py build/release/klangrausch-0.3.1-mac.zip

The app takes itself for an older one, finds the same package on a server on this computer, asks, puts it in
place and starts again. Before that it is offered all kinds of bad ones. Runs on Windows, Linux and Macs, with
a profile and a key that are thrown away.
"""
import base64
import functools
import hashlib
import http.server
import io
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import threading
import time
import zipfile

package = pathlib.Path(sys.argv[1]).resolve()
version = re.search(r"-(\d+\.\d+\.\d+)-", package.name)[1]
kind, program = {
    "win32": ("windows", "klangrausch.exe"),
    "darwin": ("mac", "Klangrausch.app/Contents/MacOS/Klangrausch"),
}.get(sys.platform, ("linux", "klangrausch.x86_64"))
failed = []


def tell(what, good):
    print(f"UPDATETEST {'ok' if good else 'FEHLER'}: {what}", flush=True)
    if not good:
        failed.append(what)


def until(what, seconds):
    end = time.time() + seconds
    while time.time() < end:
        if what():
            return True
        time.sleep(0.2)
    return False


def unpack(to):
    to.mkdir()
    if kind == "mac":
        subprocess.run(["ditto", "-x", "-k", package, to], check=True)
    elif kind == "linux":
        subprocess.run(["tar", "-xzf", package, "-C", to], check=True)
    else:
        zipfile.ZipFile(package).extractall(to)


def fake(path, script):
    """A package whose program does something else."""
    name = "Klangrausch/" + program
    if kind == "linux":
        with tarfile.open(path, "w:gz") as out:
            entry = tarfile.TarInfo(name)
            entry.size, entry.mode = len(script), 0o755
            out.addfile(entry, io.BytesIO(script))
    else:
        with zipfile.ZipFile(path, "w") as out:
            entry = zipfile.ZipInfo(name)
            entry.external_attr = 0o100755 << 16
            entry.create_system = 3
            out.writestr(entry, script)


T = pathlib.Path(tempfile.mkdtemp()).resolve()
try:
    shop, home, quit_file = T / "shop", T / "home", T / "quit"
    shop.mkdir(), home.mkdir()
    for key in ("key", "other"):
        subprocess.run(["openssl", "genrsa", "-out", T / f"{key}.pem", "3072"], check=True, capture_output=True)
    subprocess.run(["openssl", "rsa", "-in", T / "key.pem", "-pubout", "-out", T / "key.pub"], check=True, capture_output=True)

    def offer(name, what, key="key", said=version, there=True):
        folder = shop / name
        folder.mkdir()
        digest = hashlib.sha256(what.read_bytes()).hexdigest()
        if there:
            os.link(what, folder / package.name) if what.parent == T else shutil.copy(what, folder / package.name)
        write(folder, {"app": "klangrausch", "version": said, "news": ["Nur ein Test"],
                       "files": {kind: {"name": package.name, "sha256": digest, "size": what.stat().st_size}}}, key)

    def write(folder, note, key="key"):
        text = json.dumps(note).encode()
        (T / "note").write_bytes(text)
        seal = subprocess.run(["openssl", "dgst", "-sha256", "-sign", T / f"{key}.pem", T / "note"], check=True, capture_output=True).stdout
        (folder / "update.signed").write_bytes(base64.b64encode(seal) + b"\n" + text)

    offer("gut", package)
    offer("fremd", package, key="other")
    offer("alt", package, said="0.0.1")
    (shop / "ohne").mkdir()
    (shop / "katalog").mkdir()
    write(shop / "katalog", [{"id": "tunnel", "version": "9.0.0"}])
    offer("gekuerzt", package)
    with open(shop / "gekuerzt" / package.name, "r+b") as file:
        file.truncate(package.stat().st_size - 1000)
    offer("fehlt", package, there=False)
    fake(T / "stumm", b"#!/bin/sh\nexit 0\n")
    offer("startet-nicht", T / "stumm")
    fake(T / "falsch", b"#!/bin/sh\nfor a; do case $a in --alive=*) printf 0.0.9 > \"${a#--alive=}\";; esac; done\n")
    offer("luegt", T / "falsch")

    class Quiet(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *_):
            pass

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Quiet, directory=str(shop)))
    threading.Thread(target=server.serve_forever, daemon=True).start()

    unpack(T / "app")
    folder = T / "app" / "Klangrausch"
    listed = r"HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\{6E0C4F5B-3A0D-4C39-9B53-0B7B0B6C5D21}_is1"
    installed = kind == "windows" and "CI" in os.environ  # it changes this computer's list of programs
    if installed:
        (folder / "unins000.exe").write_text("as if the installer had been here")
    (folder / "meins.txt").write_text("bleibt")  # somebody else's file beside it
    before = (folder / program).stat()
    env = os.environ | {"HOME": str(home), "XDG_DATA_HOME": str(home), "XDG_CONFIG_HOME": str(home), "APPDATA": str(home), "LOCALAPPDATA": str(home),
                        "KR_UPDATE": f"http://127.0.0.1:{server.server_port}/", "KR_PROBE_KEY": str(T / "key.pub"),
                        "KR_VERSION": "0.0.1", "KR_QUIT_FILE": str(quit_file), "XR_RUNTIME_JSON": "none"}

    def log():
        """What the one that was started last has said."""
        return "".join(f.read_text("utf-8", "replace") for f in [*home.rglob("godot.log"), folder / "klangrausch.log"] if f.exists())

    try:
        with open(T / "said", "wb") as said:  # a pipe would stay open as long as the next one runs
            old = subprocess.run([folder / program, "--headless", "--xr-mode", "off", "--audio-driver", "Dummy", "--", "--test-update"],
                                 env=env, timeout=240, stdout=said, stderr=said)
        said = [T / "said"] if (T / "said").stat().st_size else sorted(home.rglob("godot*.log"))  # Windows says nothing here
        lines = [line for file in said for line in file.read_text("utf-8", "replace").splitlines() if re.search("UPDATETEST|SCRIPT ERROR|updater?.*gd|Update auf", line)]
        print("\n".join(lines), flush=True)
        tell(f"Die alte Fassung ist zu Ende gegangen ({old.returncode})", old.returncode == 0 and any("bereit" in line for line in lines) and "FEHLER" not in "".join(lines))
        renewed = f"Klangrausch {version} ist eingespielt"
        tell("Die neue ist von selbst gestartet und meldet sich", until(lambda: renewed in log(), 60))
        after = (folder / program).stat()
        tell("Das Programm ist ein anderes", (before.st_ino, before.st_ctime_ns) != (after.st_ino, after.st_ctime_ns))
        ran = re.search(renewed + ", läuft aus (.*)", log())
        tell("Sie läuft dort, wo die alte war", ran and pathlib.Path(ran[1].strip()).resolve() == folder / program)
        tell("Fremde Dateien daneben sind noch da", (folder / "meins.txt").exists())
        tell("Nichts bleibt liegen", until(lambda: not [*folder.glob(".klangrausch-*")] and not [*home.rglob("update")], 45))
        if installed:
            tell("In der Programmliste steht die neue", until(lambda: version in subprocess.run(["reg", "query", listed, "/v", "DisplayVersion"], capture_output=True, text=True).stdout, 10))
            subprocess.run(["reg", "delete", listed, "/f"], capture_output=True)
        if kind == "mac":
            tell("Die Unterschrift der App gilt", subprocess.run(["codesign", "--verify", "--deep", "--strict", folder / "Klangrausch.app"]).returncode == 0)
    finally:
        quit_file.touch()
        (folder / "quit").touch()  # where klangrausch.sh wants it
        gone = until(lambda: "Programmende" in log(), 20)
        if failed or not gone:
            print(log()[-3000:])
        tell("Sie beendet sich auf Wunsch", gone)
        server.shutdown()
finally:
    shutil.rmtree(T, ignore_errors=True)
sys.exit(1 if failed else 0)
