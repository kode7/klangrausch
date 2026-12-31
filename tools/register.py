#!/usr/bin/env python3
"""Puts Klangrausch into the VR library, on the gaming PC. Two ways, because either may fail:
tells a running SteamVR about it, and ticks "Include in VR library" in Steam's own shortcut
(Steam reads that when it starts). With --launch it also starts Klangrausch through SteamVR."""
import ctypes, glob, json, os, shutil, struct, sys

HOME = os.path.expanduser("~")
DIR = os.path.dirname(os.path.abspath(__file__))
KEY = "klangrausch.visualizer"

manifest = DIR + "/klangrausch.vrmanifest"
json.dump({"source": "builtin", "applications": [{
    "app_key": KEY, "launch_type": "binary", "binary_path_linux": DIR + "/klangrausch.sh",
    "working_directory": DIR, "arguments": "--xr-mode on", "image_path": DIR + "/icon.png",
    "is_dashboard_overlay": False,
    "strings": {"en_us": {"name": "Klangrausch", "description": "Musik-Visuals in VR"},
                "de_de": {"name": "Klangrausch", "description": "Musik-Visuals in VR"}}}]},
    open(manifest, "w"), indent=1)


def tick(path):
    raw = open(path, "rb").read()
    at = raw.find(b"klangrausch.sh")
    flag = raw.find(b"\x02OpenVR\x00", at)
    if at < 0 or flag < 0:
        return "kein Eintrag"
    if raw.find(b"\x02appid\x00", at, flag) >= 0:
        return "Aufbau unklar, nichts geändert"
    flag += 8
    if raw[flag:flag + 4] == struct.pack("<I", 1):
        return "Haken gesetzt"
    shutil.copy2(path, path + ".vor-klangrausch")
    new = raw[:flag] + struct.pack("<I", 1) + raw[flag + 4:]
    with open(path + ".neu", "wb") as f:
        f.write(new)
    shutil.copymode(path, path + ".neu")
    os.replace(path + ".neu", path)
    return "Haken jetzt gesetzt, wirkt nach dem nächsten Start von Steam"


for f in glob.glob(HOME + "/.local/share/Steam/userdata/*/config/shortcuts.vdf"):
    print("Steam:", tick(f))

library = HOME + "/.local/share/Steam/steamapps/common/SteamVR/bin/linux64/libopenvr_api.so"
if not os.path.exists(library):
    print("SteamVR: nicht gefunden, Anmeldung übersprungen")
    sys.exit(0)
vr = ctypes.CDLL(library)
err = ctypes.c_int(0)
vr.VR_InitInternal2.argtypes = [ctypes.POINTER(ctypes.c_int), ctypes.c_int, ctypes.c_char_p]
vr.VR_InitInternal2(ctypes.byref(err), 4, None)  # 4: a utility, which never starts SteamVR
if err.value:
    print("SteamVR: läuft nicht (Code %d), Anmeldung übersprungen" % err.value)
    sys.exit(0)
vr.VR_GetGenericInterface.restype = ctypes.c_void_p
vr.VR_GetGenericInterface.argtypes = [ctypes.c_char_p, ctypes.POINTER(ctypes.c_int)]
table = vr.VR_GetGenericInterface(b"FnTable:IVRApplications_007", ctypes.byref(err))
if not table:
    print("SteamVR: Schnittstelle fehlt, Code", err.value)
    sys.exit(1)
fn = ctypes.cast(table, ctypes.POINTER(ctypes.c_void_p))
text = ctypes.c_char_p
add = ctypes.CFUNCTYPE(ctypes.c_int, text, ctypes.c_bool)(fn[0])
known = ctypes.CFUNCTYPE(ctypes.c_bool, text)(fn[2])
count = ctypes.CFUNCTYPE(ctypes.c_uint32)(fn[3])
key_at = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.c_uint32, text, ctypes.c_uint32)(fn[4])
launch = ctypes.CFUNCTYPE(ctypes.c_int, text)(fn[6])
print("SteamVR: anmelden, Code", add(manifest.encode(), False), "- bekannt:", known(KEY.encode()))
for i in range(count()):
    buf = ctypes.create_string_buffer(256)
    key_at(i, buf, 256)
    if not buf.value.startswith((b"openvr.", b"system.")):
        print("   ", buf.value.decode())
if "--launch" in sys.argv:
    print("SteamVR: starten, Code", launch(KEY.encode()))
vr.VR_ShutdownInternal()
