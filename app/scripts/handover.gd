class_name Handover
## From the window into the headset. Vulkan needs OpenXR when the program starts, so the app
## starts once more, and takes along what is seen and what plays.

const NOTE := "user://weiter.json"


## Does it lead anywhere? For tests KR_BRILLE=off tries the way without a headset.
static func possible() -> bool:
	return OnWindows.has_steamvr() or OS.has_environment("KR_BRILLE")


## Starts the other one. True: quit now.
static func leave(what: Dictionary) -> bool:
	var note := FileAccess.open(NOTE, FileAccess.WRITE)
	if note == null:
		return false
	note.store_string(JSON.stringify(what))
	note.close()
	var args := ["--xr-mode", OS.get_environment("KR_BRILLE") if OS.has_environment("KR_BRILLE") else "on",
		"--rendering-method", RenderingServer.get_current_rendering_method()]
	if OS.has_feature("editor"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	OnlyOne.let_go()
	return OS.create_process(OS.get_executable_path(), args) > 0


## What was left here, once: the next start is an ordinary one again.
static func take() -> Dictionary:
	if not FileAccess.file_exists(NOTE):
		return {}
	var what: Variant = JSON.parse_string(FileAccess.get_file_as_string(NOTE))
	DirAccess.remove_absolute(NOTE)
	return what if what is Dictionary else {}
