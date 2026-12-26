class_name OnWindows
## What only Windows needs: SteamVR instead of another OpenXR runtime, and a place in its library.


## Another runtime, such as Meta's, may be the default on this PC. Then the app starts itself once
## more with SteamVR's, because the choice has to be made before the engine starts. True: quit now.
## With --fenster nobody wants the headset. The engine's own --xr-mode cannot be asked for.
static func restarted() -> bool:
	if OS.get_name() != "Windows" or OS.has_environment("XR_RUNTIME_JSON") or "--fenster" in OS.get_cmdline_args():
		return false
	var runtime := _steamvr("runtime").path_join("steamxr_win64.json")
	if not FileAccess.file_exists(runtime):
		return false
	var said := []
	OS.execute("reg", ["query", "HKLM\\SOFTWARE\\Khronos\\OpenXR\\1", "/v", "ActiveRuntime"], said)
	if "steamxr" in "".join(said).to_lower():
		return false
	print("Nicht SteamVR ist als OpenXR eingestellt, starte mit SteamVR neu")
	OS.set_environment("XR_RUNTIME_JSON", runtime.replace("/", "\\"))
	# Godot keeps its own options to itself, so the ones that matter are read off their effect.
	var args := OS.get_cmdline_args()
	if DisplayServer.get_name() == "headless":
		args.append("--headless")
	else:
		args.append_array(["--rendering-method", RenderingServer.get_current_rendering_method()])
	if not OS.get_cmdline_user_args().is_empty():
		args.append("--")
		args.append_array(OS.get_cmdline_user_args())
	return OS.create_process(OS.get_executable_path(), args) > 0


## Into SteamVR's library, so that the app can be started inside the headset. The installer does
## the same, but SteamVR may have come later or the folder may have moved.
static func register() -> void:
	var here := OS.get_executable_path().get_base_dir()
	var script := here.path_join("register.ps1")
	var list := _steamvr("config").path_join("appconfig.json")
	if OS.get_name() != "Windows" or not FileAccess.file_exists(script) or not FileAccess.file_exists(list):
		return
	var known: Variant = JSON.parse_string(FileAccess.get_file_as_string(list))
	if known is Dictionary and known.get("manifest_paths") is Array:
		for path: Variant in known.manifest_paths:
			if str(path).replace("\\", "/").to_lower() == here.path_join("klangrausch.vrmanifest").to_lower():
				return
	print("Trage Klangrausch in die SteamVR-Bibliothek ein")
	OS.create_process("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden", "-File", script])


static func has_steamvr() -> bool:
	return OS.get_name() == "Windows" and _steamvr("runtime") != ""


## A folder from the list that SteamVR keeps of its own places.
static func _steamvr(what: String) -> String:
	var file := OS.get_environment("LOCALAPPDATA").replace("\\", "/") + "/openvr/openvrpaths.vrpath"
	if not FileAccess.file_exists(file):
		return ""
	var paths: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if paths is Dictionary and paths.get(what) is Array and not paths[what].is_empty():
		return str(paths[what][0]).replace("\\", "/")
	return ""
