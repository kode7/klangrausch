class_name Updater
extends Node
## Finds out whether there is a newer Klangrausch, fetches it and puts it in place of this one. A note on the
## website says what is new. It counts only with the signature that the catalog of modules needs, too, and holds
## the checksum of every package. The new one has to start once before anything of the old one is touched, and
## what is replaced is only moved aside. Whoever makes a release writes the note with tools/pages.sh.

enum { NOTHING, THERE, LOADING, TRYING, READY, FAILED }

const NOTE := "update.signed"
const PACKAGES := "https://github.com/kode7/klangrausch/releases/download/v%s/"
const KIND := {"Windows": "windows", "Linux": "linux", "macOS": "mac", "Android": "quest"}
const LOAD := "user://update/"
# Beside the app, since a file can only be moved at once within the same disk.
const FRESH := ".klangrausch-neu"
const OLD := ".klangrausch-alt"
const LARGEST := 1024 * 1024 * 1024
const TRIES := 20  # on Windows something else may look into a file just now
const STALLED := 30.0  # seconds without a single byte
const PATIENCE := 60.0  # seconds the new one has to start
const ALIVE := "--alive="
const AFTER := "--after="
const LISTED := "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\{6E0C4F5B-3A0D-4C39-9B53-0B7B0B6C5D21}_is1"  # see setup.iss

## Asked once: the system's answer follows a program that is moved aside.
static var _program := OS.get_executable_path()

var stage := NOTHING
var version := ""  # of the newer one
var news: Array[String] = []  # what it brings
var trouble := ""  # why it did not work
var share := 0.0  # of the package that has arrived
var bytes := 0
var looking := false
var looked := false  # and got an answer
## Another place and another key only for tests, and only on this very computer.
var near := OS.get_environment("KR_UPDATE") if OS.get_environment("KR_UPDATE").begins_with(Modules.NEAR) else ""
var keys: Array[String] = [Modules.KEY]
var _package := {}  # name and sha256
var _http: HTTPRequest


static func here() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


## For whoever tries a new one before it takes over: it says who it is, and leaves. True: quit now.
static func said_hello() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(ALIVE):
			var file := FileAccess.open(arg.trim_prefix(ALIVE), FileAccess.WRITE)
			if file:
				file.store_string(here())
			return true
	return false


## On Windows, for the one that starts the next: waits until the old one is gone. True: quit now.
static func waited() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(AFTER):
			OnlyOne.wait()
			OS.create_process(_program, arg.trim_prefix(AFTER).split(" "))
			return true
	return false


func _ready() -> void:
	if near != "" and OS.has_environment("KR_PROBE_KEY"):
		keys = [FileAccess.get_file_as_string(OS.get_environment("KR_PROBE_KEY"))]


# --- Is there one?

## True if a newer one is there.
func look() -> bool:
	if looking or stage in [LOADING, TRYING, READY]:
		return false
	looking = true
	var answer := await _ask((near if near != "" else Modules.SITE) + NOTE, "", 64 * 1024, 15.0)
	looking = false
	var note := read(Modules.unsealed(answer, keys))
	looked = not note.is_empty()
	var mine := OS.get_environment("KR_VERSION") if near != "" and OS.has_environment("KR_VERSION") else here()
	if not looked or not Modules.newer(note.version, mine):
		return false
	version = note.version
	news.assign(note.news)
	_package = note.files.get(KIND.get(OS.get_name(), ""), {})
	if _package.is_empty():
		return false
	stage = THERE
	return true


## For the settings.
func says() -> String:
	if looking:
		return "Sieht nach …"
	if stage != NOTHING:
		return "%s ist da – einspielen" % version
	return here() + (" – die neueste" if looked else " – nach einer neueren sehen")


## What a note says, or {} if something is wrong with it. A signed catalog is no note.
static func read(text: PackedByteArray) -> Dictionary:
	var note: Variant = JSON.parse_string(text.get_string_from_utf8()) if not text.is_empty() else null
	if not note is Dictionary or note.get("app") != "klangrausch" or not note.get("version") is String \
			or not Modules._is("^\\d{1,4}\\.\\d{1,4}\\.\\d{1,4}$", note.version) \
			or not note.get("news") is Array or not note.get("files") is Dictionary:
		return {}
	for what: Variant in note.news:
		if not what is String:
			return {}
	for kind: Variant in note.files:
		var f: Variant = note.files[kind]
		if not f is Dictionary or not f.get("name") is String or not f.get("sha256") is String or not f.get("size") is float \
				or not Modules._is("^[A-Za-z0-9._-]+$", f.name) or not Modules._is("^[0-9a-f]{64}$", f.sha256) or f.size <= 0.0 or f.size > LARGEST:
			return {}
	return note


# --- Fetching it

## Why this one cannot replace itself, or "".
static func hindrance() -> String:
	if OS.get_name() == "Android":
		return ""
	if OS.has_feature("editor"):
		return "Diese hier läuft aus dem Quelltext"
	var folder := _folder()
	if "/AppTranslocation/" in folder:
		return "Zieh Klangrausch zuerst in den Ordner Programme und starte es dort"
	if DirAccess.make_dir_recursive_absolute(folder.path_join(FRESH)) != OK:
		return "In den Ordner von Klangrausch darf nicht geschrieben werden"
	return ""


## Fetches it, checks it, unpacks it and lets it start once. True once it lies ready.
func fetch() -> bool:
	trouble = hindrance()
	if trouble != "":
		return _give_up(trouble)
	stage = LOADING
	share = 0.0
	bytes = int(_package.size)
	var file: String = LOAD + _package.name
	DirAccess.make_dir_recursive_absolute(LOAD)
	var disk := DirAccess.open(LOAD if OS.get_name() == "Android" else _folder())
	if disk and disk.get_space_left() < bytes * 5:
		return _give_up("Auf der Festplatte ist zu wenig Platz")
	await _ask((near if near != "" else PACKAGES % version) + _package.name, file, bytes)
	if stage != LOADING:  # somebody has changed their mind
		return false
	stage = TRYING
	var good: bool = await _aside(func() -> bool: return FileAccess.get_sha256(file) == _package.sha256)
	if not good:
		return _give_up("Die neue Fassung ist nicht richtig angekommen")
	if OS.get_name() == "Android":  # the system asks, puts it in place and offers to open it
		stage = THERE
		if OS.shell_open(ProjectSettings.globalize_path(file)) != OK:
			return _give_up("Die Brille will die neue Fassung nicht öffnen. Vom Computer aus geht es wie beim ersten Mal")
		return false
	var unpacked := _folder().path_join(FRESH)
	good = await _aside(_unpack.bind(ProjectSettings.globalize_path(file), unpacked))
	if not good or not await _starts(unpacked):
		return _give_up("Die neue Fassung läuft auf diesem Gerät nicht")
	DirAccess.remove_absolute(file)
	stage = READY
	return true


func stop() -> void:
	if stage == LOADING:
		stage = THERE
		_http.cancel_request()
		_http.request_completed.emit(HTTPRequest.RESULT_REQUEST_FAILED, 0, PackedStringArray(), PackedByteArray())


func _give_up(why: String) -> bool:
	trouble = why
	stage = FAILED
	print("Update auf %s: %s" % [version, why])
	clear()
	return false


## Into `file`, or what came back if there is none. `patience`: seconds for all of it, 0 for as long as something comes.
func _ask(url: String, file: String, most: int, patience := 0.0) -> PackedByteArray:
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.timeout = patience
	_http.body_size_limit = most
	_http.download_file = file
	add_child(_http)
	var http := _http
	var answer := [HTTPRequest.RESULT_CANT_CONNECT, 0, null, PackedByteArray()]
	if http.request(url) == OK:
		_watch(http)
		answer = await http.request_completed
	http.queue_free()
	return answer[3] if answer[0] == HTTPRequest.RESULT_SUCCESS and answer[1] == 200 else PackedByteArray()


func _watch(http: HTTPRequest) -> void:
	var had := 0
	var quiet := 0.0
	while is_instance_valid(http) and not http.is_queued_for_deletion() and stage == LOADING:
		var now := http.get_downloaded_bytes()
		quiet = quiet + get_process_delta_time() if now == had else 0.0
		had = now
		share = clampf(float(now) / maxf(bytes, 1.0), 0.0, 1.0)
		if quiet > STALLED:
			http.cancel_request()
			http.request_completed.emit(HTTPRequest.RESULT_TIMEOUT, 0, PackedStringArray(), PackedByteArray())
			return
		await get_tree().process_frame


## On another thread, so that music and picture go on.
func _aside(work: Callable) -> Variant:
	var out := []
	var task := WorkerThreadPool.add_task(func() -> void: out.append(work.call()))
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	return out[0]


## With what each system brings along, because that keeps what may be run and what is only a link.
static func _unpack(file: String, to: String) -> bool:
	_wipe(to)
	DirAccess.make_dir_recursive_absolute(to)
	match OS.get_name():
		"macOS": return OS.execute("/usr/bin/ditto", ["-x", "-k", file, to]) == 0
		"Linux": return OS.execute("tar", ["-xzf", file, "-C", to]) == 0
	var zip := ZIPReader.new()
	if zip.open(file) != OK:
		return false
	for name in zip.get_files():
		if name.ends_with("/"):
			continue
		var there := to.path_join(name)
		DirAccess.make_dir_recursive_absolute(there.get_base_dir())
		var out := FileAccess.open(there, FileAccess.WRITE)
		if out == null or not out.store_buffer(zip.read_file(name)):
			return false
	return true


func _starts(unpacked: String) -> bool:
	var word := ProjectSettings.globalize_path(LOAD + "hallo")
	DirAccess.remove_absolute(word)
	var program := unpacked.path_join("Klangrausch").path_join(_items().values().back() if OS.get_name() != "macOS" else "Klangrausch.app/Contents/MacOS/Klangrausch")
	var pid := OS.create_process(program, ["--headless", "--xr-mode", "off", "--audio-driver", "Dummy", "--log-file", word + ".log", "--", ALIVE + word])
	var until := Time.get_ticks_msec() + PATIENCE * 1000.0
	while pid > 0 and OS.is_process_running(pid):
		if Time.get_ticks_msec() > until:
			OS.kill(pid)
			return false
		await get_tree().process_frame
	return FileAccess.file_exists(word) and FileAccess.get_file_as_string(word) == version


# --- Taking over

## The folder with the program in it, on a Mac the one with the app.
static func _folder() -> String:
	var at := _program.get_base_dir()
	return at.get_base_dir().get_base_dir().get_base_dir() if OS.get_name() == "macOS" else at


## What is replaced: its name here -> its name in the package. The program comes last, and either may have another name here.
static func _items() -> Dictionary:
	if OS.get_name() == "macOS":
		return {_program.get_base_dir().get_base_dir().get_base_dir().get_file(): "Klangrausch.app"}
	var program := "klangrausch.exe" if OS.get_name() == "Windows" else "klangrausch.x86_64"
	var out := {}
	var from := _folder().path_join(FRESH).path_join("Klangrausch")
	for name in DirAccess.get_files_at(from) + DirAccess.get_directories_at(from):
		if name != program:
			out[name] = name
	out[_program.get_file()] = program
	return out


## Only right before the end: whatever this one loads afterwards comes out of the new files.
func take_over() -> bool:
	var folder := _folder()
	var items := _items()
	var good := false
	for n in TRIES:
		good = swap(folder.path_join(FRESH).path_join("Klangrausch"), folder, folder.path_join(OLD), items)
		if good:
			break
		OS.delay_msec(100)
	return good or _give_up("Die alte Fassung ließ sich nicht ersetzen")


## What the system's list of programs says about it, if the installer has put it there.
static func enlist() -> void:
	if OS.get_name() == "Windows" and FileAccess.file_exists(_folder().path_join("unins000.exe")):
		OS.create_process("reg", ["add", LISTED, "/v", "DisplayVersion", "/d", here(), "/f"])


## All of it or nothing.
static func swap(from: String, to: String, old: String, items: Dictionary) -> bool:
	_wipe(old)
	DirAccess.make_dir_recursive_absolute(old)
	var moved: Array[Array] = []
	for name: String in items:
		var steps: Array[Array] = [[from.path_join(items[name]), to.path_join(name)]]
		if _is_there(to.path_join(name)):
			steps.push_front([to.path_join(name), old.path_join(name)])
		for step in steps:
			if not _is_there(step[0]) or DirAccess.rename_absolute(step[0], step[1]) != OK:
				moved.reverse()
				for back in moved:
					DirAccess.rename_absolute(back[1], back[0])
				return false
			moved.append(step)
	return true


## The next one, in the headset or in the window like this one. It waits until this one is gone, because
## SteamVR knows only one at a time. Quit right after it.
static func start(worn: bool) -> void:
	var args := PackedStringArray(["--xr-mode", "on" if worn else "off", "--rendering-method", RenderingServer.get_current_rendering_method()])
	if DisplayServer.get_name() == "headless":
		args.append("--headless")
	if AudioServer.get_driver_name() == "Dummy":
		args.append_array(["--audio-driver", "Dummy"])
	if OS.get_name() == "Windows":
		if not worn:
			args.append("--fenster")
		# Once its own file has been moved, a program can no longer start anything of the system's there, not even
		# cmd. The new one it can.
		OS.create_process(_program, ["--headless", "--xr-mode", "off", "--audio-driver", "Dummy", "--", AFTER + " ".join(args)])
		return
	var words := PackedStringArray([_program])
	var script := _folder().path_join("klangrausch.sh")
	if OS.get_name() == "macOS":
		words = ["/usr/bin/open", "-n", _folder().path_join(_items().keys()[0]), "--args"]
		for name: String in ["HOME", "KR_QUIT_FILE"] if OS.has_environment("KR_UPDATE") else []:  # it hands on none by itself
			words.insert(2, "--env")
			words.insert(3, "%s=%s" % [name, OS.get_environment(name)])
	elif OS.has_environment("KR_QUIT_FILE") and FileAccess.file_exists(script):  # it finds SteamVR
		words = ["/bin/bash", script]
	# Gone is who is no longer the parent of the one that waits.
	OS.create_process("/bin/sh", PackedStringArray(["-c", "while [ \"$(ps -o ppid= -p $$ | tr -d ' ')\" = $0 ]; do sleep 0.1; done; exec \"$@\"", str(OS.get_process_id())]) + words + args)


## What an update has left behind. On Windows the old program cannot go before it has ended.
static func clear() -> void:
	_wipe(ProjectSettings.globalize_path(LOAD).trim_suffix("/"))
	if OS.has_feature("editor") or OS.get_name() == "Android":
		return
	for name: String in [FRESH, OLD]:
		_wipe(_folder().path_join(name))


static func _is_there(path: String) -> bool:
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path)


## A folder with all that is in it. Of a link only the link goes.
static func _wipe(folder: String) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	dir.include_hidden = true
	for name in dir.get_directories():
		if dir.is_link(name):
			dir.remove(name)
		else:
			_wipe(folder.path_join(name))
	for name in dir.get_files():
		dir.remove(name)
	DirAccess.remove_absolute(folder)
