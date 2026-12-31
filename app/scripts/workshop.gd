class_name Workshop
extends Node
## Modules without a catalog: one's own, and those somebody has passed on. Each is a folder with its
## sources in `folder`. The app packs it by itself, and again as soon as something in it is saved. What
## does not work never takes the stage: then the version before goes on, and the page says why.
##
## The finished app is not as patient as the editor: a call on nothing ends it. So it is written down
## which of these modules is running. If the app dies, that one stays away until it has been changed.

signal changed  # there is something new to say about one of them

const GUIDE := "https://github.com/kode7/klangrausch/blob/main/docs/module.md"
const SAMPLE := "res://vorlage/"
const NOBODY := "Dein Name"  # the author in the sample
const LARGEST := 16 * 1024 * 1024
const PAUSE := "Klangrausch ist beim letzten Mal abgestürzt, während es lief. Es ruht, bis du etwas änderst"

## Tests bring their own folder, or have none.
static var folder := OS.get_environment("KR_OWN") if OS.has_environment("KR_OWN") \
	else "" if not OS.get_cmdline_user_args().is_empty() \
	else "/sdcard/Android/data/org.klangrausch.app/files/Module/" if OS.get_name() == "Android" else "user://eigene-module/"

static var wastebasket := func(path: String) -> Error: return OS.move_to_trash(path)  # another one in tests

var ready_made := {}  # id -> manifests of what has proved to work, newest first; read by modules.gd
var entries: Array[Dictionary] = []  # what lies there: {"id", "info", "trouble", "hint"}
var offered: Array[Dictionary] = []  # brought, and not agreed to yet: {"info", "files", "from", "trouble"}
var word := ""  # the last thing there was to say
## Set by main.gd, both may take their time.
var arrived := func(_id: String, _fresh: bool) -> void: pass
var left := func(_id: String) -> void: pass

var _stamps := {}  # folder name -> what its files looked like when it was last read
var _failed := {}  # package -> why. A shader that failed once says so only once
var _good: Array = []  # packages that have worked, also from earlier days
var _crashed: Array = []
var _running := {}  # package -> how often
var _ear := Ear.new()
var _looking := false
var _clock := 0.0


## Hears what the engine has to complain about, with file and line. It may come from any thread.
class Ear:
	extends Logger
	var _said: Array[Array] = []
	var _lock := Mutex.new()

	func _log_error(_function: String, file: String, line: int, code: String, reason: String, _notify: bool, kind: int, _traces: Array[ScriptBacktrace]) -> void:
		if kind != ERROR_TYPE_SHADER and not file.begins_with(Modules.OWN):
			return
		_lock.lock()
		if _said.size() < 200:
			_said.append([file, line, (reason if reason != "" else code).trim_prefix("Parse Error: ")])
		_lock.unlock()

	func clear() -> void:
		_lock.lock()
		_said.clear()
		_lock.unlock()

	## The first complaint about a package, or about a shader that belongs to nobody else.
	func about(inside: String) -> String:
		_lock.lock()
		var found := ""
		for s in _said:
			if found == "" and (s[0].begins_with(inside) or not s[0].begins_with(Modules.OWN)):
				found = "%s, Zeile %d: %s" % [s[0].get_file(), s[1], s[2]]
		_lock.unlock()
		return found


static func _packs() -> String:
	return folder.path_join(".gepackt/")


## Before the first visual: what has worked before is there from the start. The rest comes with _look().
func begin() -> void:
	if folder == "":
		return
	DirAccess.make_dir_recursive_absolute(_packs())
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(_packs() + "stand.json")) if FileAccess.file_exists(_packs() + "stand.json") else null
	if kept is Dictionary:
		_good = kept.get("gut", []) if kept.get("gut") is Array else []
		_crashed = kept.get("abgestürzt", []) if kept.get("abgestürzt") is Array else []
		for pack: Variant in kept.get("lief", []) if kept.get("lief") is Array else []:
			if pack not in _crashed:
				_crashed.append(pack)
				push_warning("Eigenes Modul %s lief, als Klangrausch abstürzte" % pack)
	var used: Array = []
	for name in _folders():
		var m := _read(name)
		var pack: String = m.info.get("pack", "")
		used.append(pack.get_file())
		if m.trouble == "" and pack.get_file() in _good and pack.get_file() not in _crashed and FileAccess.file_exists(pack):
			ready_made[name] = [m.info]
			entries.append(m)
			_stamps[name] = _stamp(name)[0]
	for file in DirAccess.get_files_at(_packs()):
		if file != "stand.json" and file not in used:
			DirAccess.remove_absolute(_packs() + file)
	for list: Array in [_good, _crashed]:
		list.assign(list.filter(func(pack: Variant) -> bool: return pack in used))
	_write()


func _ready() -> void:
	OS.add_logger(_ear)


func _exit_tree() -> void:
	OS.remove_logger(_ear)
	rest()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:  # a headset of its own ends apps without a word
		_write([])
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_write()


func _process(delta: float) -> void:
	_clock += delta
	if _clock >= 1.0:
		_clock = 0.0
		look()


# --- What is running, in case the app dies

## Said by visuals.gd with the folder of a module while it is built, and as long as it is on stage.
func risk(inside: String, on: bool) -> void:
	if not inside.get_file().begins_with("eigen-"):
		return
	var pack := inside.get_file() + ".pck"
	var before := _running.size()
	_running[pack] = int(_running.get(pack, 0)) + (1 if on else -1)
	if _running[pack] <= 0:
		_running.erase(pack)
	if _running.size() != before:
		_write()


## The app ends as it should, or makes way for its successor.
func rest() -> void:
	_running.clear()
	_write()


func _write(running: Array = _running.keys()) -> void:
	if folder == "":
		return
	var f := FileAccess.open(_packs() + "stand.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"gut": _good, "abgestürzt": _crashed, "lief": running}))


# --- Looking after the folder

static func _folders() -> Array[String]:
	var out: Array[String] = []
	for name in DirAccess.get_directories_at(folder):
		if not name.begins_with(".") and not DirAccess.get_files_at(folder.path_join(name)).is_empty():
			out.append(name)
	return out


static func _belongs(file: String) -> bool:
	return not file.begins_with(".") and (file.get_extension() in ModulePack.CODE + ModulePack.COMPUTE + ModulePack.BESIDE or file == "LICENSE")


## [what the files look like, when the last one was written]
static func _stamp(name: String) -> Array:
	var all := ""
	var newest := 0
	for file in DirAccess.get_files_at(folder.path_join(name)):
		if _belongs(file):
			var path := folder.path_join(name).path_join(file)
			var at := FileAccess.get_modified_time(path)
			newest = maxi(newest, at)
			all += "%s %d %d\n" % [file, at, FileAccess.get_size(path)]
	return [all, newest]


## The manifest with everything Modules needs to show it, or what is wrong. Not tried out yet.
func _read(name: String) -> Dictionary:
	var at := folder.path_join(name)
	var out := {"id": name, "info": {}, "trouble": "", "hint": ""}
	if not FileAccess.file_exists(at + "/module.json"):
		out.trouble = "module.json fehlt"
		return out
	var told := manifest(FileAccess.get_file_as_string(at + "/module.json"))
	out.info = told.info
	out.trouble = told.trouble
	if out.trouble == "" and told.info.id != name:
		out.trouble = "Der Ordner heißt %s, id in module.json ist %s. Beides muss gleich sein" % [name, told.info.id]
	if out.trouble == "" and not FileAccess.file_exists(at + "/main.gd"):
		out.trouble = "main.gd fehlt"
	if out.trouble != "":
		return out
	var sum := HashingContext.new()
	sum.start(HashingContext.HASH_SHA256)
	sum.update((name + Engine.get_version_info().string).to_utf8_buffer())
	for file in DirAccess.get_files_at(at):
		if file.get_extension() in ModulePack.CODE + ModulePack.COMPUTE:
			sum.update((file + "\n").to_utf8_buffer())
			sum.update(FileAccess.get_file_as_bytes(at.path_join(file)) + PackedByteArray([0]))
	var mark := "eigen-" + sum.finish().hex_encode().left(16)
	out.info.merge({"at": at, "own": true, "expires": null, "pack": _packs() + mark + ".pck", "inside": Modules.OWN + name + "/" + mark, "stamp": str(_stamp(name)[0].hash())}, true)
	return out


## A manifest as text -> {"info", "trouble"}.
static func manifest(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"info": {}, "trouble": "module.json, Zeile %d: %s" % [json.get_error_line() + 1, json.get_error_message()]}
	if not json.data is Dictionary:
		return {"info": {}, "trouble": "module.json: Es fehlen die geschweiften Klammern"}
	var trouble := Modules.wrong(json.data)
	if trouble != "":
		trouble = "module.json, " + trouble
	return {"info": json.data, "trouble": trouble if trouble != "" else Modules.misfit(json.data)}


## Once a second, and after everything that changes the folder.
func look() -> void:
	if _looking or folder == "":
		return
	_looking = true
	var there := _folders()
	for name in there:
		var stamp := _stamp(name)
		if _stamps.get(name) == stamp[0] or absf(Time.get_unix_time_from_system() - stamp[1]) < 1.0:  # perhaps somebody is still writing
			continue
		_stamps[name] = stamp[0]
		await _renew(name)
	for e: Dictionary in entries.duplicate():
		if e.id not in there:
			entries.erase(e)
			_stamps.erase(e.id)
			if ready_made.has(e.id):
				await left.call(e.id)
			changed.emit()
	_looking = false


func _renew(name: String) -> void:
	var e := _read(name)
	var i := entries.find_custom(func(old: Dictionary) -> bool: return old.id == name)
	if i < 0:
		entries.append(e)
	else:
		entries[i] = e
	var versions: Array = ready_made.get(name, [])
	var same: bool = not versions.is_empty() and versions[0].inside == e.info.get("inside")
	if e.trouble == "":
		var hints := ModulePack.complaints(e.info.at)
		e.hint = "" if hints.is_empty() else hints[0]
		if not same:
			e.trouble = await _try(e.info)
	if e.trouble == "":
		# The one before stays behind it, should this one not start after all.
		ready_made[name] = [e.info] + (versions.slice(1) if same else versions.filter(func(m: Dictionary) -> bool: return m.inside != e.info.inside).slice(0, 1))
		await arrived.call(name, not same)
	else:
		push_warning("Eigenes Modul %s: %s" % [name, e.trouble])
	changed.emit()


## Packs it and lets the engine read all of it. Returns the first complaint.
func _try(m: Dictionary) -> String:
	var pack: String = m.pack
	if pack.get_file() in _crashed:
		return PAUSE
	if _failed.has(pack):
		return _failed[pack]
	var broken := ModulePack.complaints(m.at, true)
	if not broken.is_empty():
		return broken[0]
	if not FileAccess.file_exists(pack):
		var trouble := ModulePack.pack(m.at, m.inside, pack + ".neu", ModulePack.translate)
		if trouble != "":
			return trouble
		DirAccess.rename_absolute(pack + ".neu", pack)
	if not ProjectSettings.load_resource_pack(ProjectSettings.globalize_path(pack), false):
		return "Das Paket lässt sich nicht öffnen"
	_ear.clear()
	for file in ResourceLoader.list_directory(m.inside):
		if file.get_extension() != "gdshader":
			continue
		ResourceLoader.load_threaded_request(m.inside.path_join(file))
		while ResourceLoader.load_threaded_get_status(m.inside.path_join(file)) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		var shader := ResourceLoader.load_threaded_get(m.inside.path_join(file)) as Shader
		if shader:
			shader.get_rid()  # only now it is translated
	var script := load(m.inside + "/main.gd") as GDScript
	for i in 3:  # the graphics card complains a little later
		await get_tree().process_frame
	var said := _ear.about(m.inside)
	if said == "" and (script == null or not script.can_instantiate()):
		said = "main.gd lässt sich nicht starten"
	if said == "" and not _is_visual(script):
		said = "main.gd muss mit „extends Visual“ beginnen"
	if said != "":
		_failed[pack] = said
		return said
	if pack.get_file() not in _good:
		_good.append(pack.get_file())
		_write()
	return ""


static func _is_visual(script: Script) -> bool:
	while script:
		if script == Visual:
			return true
		script = script.get_base_script()
	return false


func entry(id: String) -> Dictionary:
	var i := entries.find_custom(func(e: Dictionary) -> bool: return e.id == id)
	return entries[i] if i >= 0 else {}


## Once more, although the app died with it.
func pardon(id: String) -> void:
	_crashed.erase((entry(id).info.get("pack", "") as String).get_file())
	_stamps.erase(id)
	_write()
	look()


# --- What somebody brings

## Takes the modules out of dropped paths: folders with a module.json, or folders of such folders, and
## ZIP files with either in them. What it leaves over is something else.
func bring(paths: PackedStringArray) -> PackedStringArray:
	var others: PackedStringArray = []
	var found: Array[Dictionary] = []
	word = ""
	for path in paths:
		path = path.replace("\\", "/") if OS.get_name() == "Windows" else path
		var at := path.trim_suffix("/module.json")
		if path.get_extension().to_lower() == "zip":
			var some := _unzip(path)
			if some.is_empty():
				word = "In %s ist kein Modul" % path.get_file()
			found.append_array(some)
		elif FileAccess.file_exists(at + "/module.json"):
			found.append(_gather(at))
		elif DirAccess.dir_exists_absolute(path):
			var before := found.size()
			for name in DirAccess.get_directories_at(path):
				if FileAccess.file_exists(path.path_join(name) + "/module.json"):
					found.append(_gather(path.path_join(name)))
			if found.size() == before:
				others.append(path)
		else:
			others.append(path)
	if not found.is_empty():
		offered = found
	if not found.is_empty() or word != "":
		changed.emit()
	return others


func _gather(at: String) -> Dictionary:
	var files := {}
	for file in DirAccess.get_files_at(at):
		if _belongs(file) and FileAccess.get_size(at.path_join(file)) <= LARGEST:
			files[file] = FileAccess.get_file_as_bytes(at.path_join(file))
	return _offer(files, at)


## A ZIP file may hold several, each around its own module.json. Mac and Windows pack them in various ways.
func _unzip(path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var zip := ZIPReader.new()
	if FileAccess.get_size(path) > LARGEST or zip.open(path) != OK:
		return out
	var names := zip.get_files()
	for name in names:
		if name.get_file() != "module.json" or name.begins_with("__MACOSX") or out.size() >= 50:
			continue
		var files := {}
		for other in names:
			if other.get_base_dir() == name.get_base_dir() and not other.ends_with("/") and _belongs(other.get_file()):
				files[other.get_file()] = zip.read_file(other)
		out.append(_offer(files, path))
	zip.close()
	return out


func _offer(files: Dictionary, from: String) -> Dictionary:
	var told := manifest((files["module.json"] as PackedByteArray).get_string_from_utf8())
	if told.trouble == "" and not files.has("main.gd"):
		told.trouble = "main.gd fehlt"
	for file: String in files:  # they become names on this disk
		if not file.is_valid_filename():
			told.trouble = "Ein Dateiname geht hier nicht: " + file
	return {"info": told.info, "trouble": told.trouble, "files": files, "from": from}


## What their code reaches for, see ModulePack.REACHES.
func reaches() -> PackedStringArray:
	var code := ""
	for o in offered:
		for file: String in o.files:
			if file.get_extension() == "gd":
				code += (o.files[file] as PackedByteArray).get_string_from_utf8() + "\n"
	return ModulePack.reaches(code)


## The listener has agreed. What lay there under the same name goes to the wastebasket.
func accept() -> void:
	var some := offered
	offered = []
	for o in some:
		if o.trouble != "":
			continue
		var at: String = folder.path_join(o.info.id)
		if ProjectSettings.globalize_path(at).simplify_path() == (o.from as String).simplify_path():
			word = "%s liegt schon in deinem Ordner" % o.info.name
			continue
		if DirAccess.dir_exists_absolute(at) and not _throw_away(at):
			word = "%s ließ sich nicht ersetzen" % o.info.name
			continue
		DirAccess.make_dir_recursive_absolute(at)
		for file: String in o.files:
			var f := FileAccess.open(at.path_join(file), FileAccess.WRITE)
			if f == null or not f.store_buffer(o.files[file]):
				word = "%s ließ sich nicht speichern" % o.info.name
				break
	changed.emit()


func decline() -> void:
	offered = []
	changed.emit()


static func _throw_away(at: String) -> bool:
	return wastebasket.call(ProjectSettings.globalize_path(at)) == OK and not DirAccess.dir_exists_absolute(at)


## Into the wastebasket. look() then notices that it is gone.
func remove(id: String) -> void:
	word = "" if _throw_away(folder.path_join(id)) else "Der Papierkorb nimmt %s nicht. Lösch den Ordner von Hand" % id
	look()
	changed.emit()


# --- Making one, and passing it on

## A new one that already runs. Returns its id, "" if it could not be written.
func begin_new() -> String:
	var n := 1
	var id := "mein-modul"
	while DirAccess.dir_exists_absolute(folder.path_join(id)):
		n += 1
		id = "mein-modul-%d" % n
	var at := folder.path_join(id)
	DirAccess.make_dir_recursive_absolute(at)
	for file in DirAccess.get_files_at(SAMPLE):
		var text := FileAccess.get_file_as_string(SAMPLE + file)
		if file.begins_with("module.json"):
			text = text.replace("ID", id).replace("NAME", "Mein Modul" if n == 1 else "Mein Modul %d" % n).replace("AUTOR", NOBODY).replace("DATUM", Time.get_date_string_from_system())
		var f := FileAccess.open(at.path_join(file.trim_suffix(".txt")), FileAccess.WRITE)
		if f == null or not f.store_string(text):
			word = "In %s lässt sich nichts schreiben" % ProjectSettings.globalize_path(folder)
			changed.emit()
			return ""
	word = ""
	return id


## Everything in one ZIP file, as bring() takes it. Returns where it lies, "" if it must not be passed on.
func hand_out(id: String) -> String:
	var m: Dictionary = entry(id).info
	word = Licence.trouble(m)
	if word == "" and m.author == NOBODY:
		word = "Schreib erst deinen Namen in module.json, bei author"
	if word == "" and not FileAccess.file_exists(m.at + "/preview.png"):
		word = "Es fehlt noch ein Bild: „Bild machen“"
	var to := ProjectSettings.globalize_path("user://weitergeben/")
	DirAccess.make_dir_recursive_absolute(to)
	to += "%s-%s.zip" % [id, m.version]
	var zip := ZIPPacker.new()
	if word == "" and zip.open(to) != OK:
		word = "%s lässt sich nicht schreiben" % to
	if word != "":
		changed.emit()
		return ""
	for file in DirAccess.get_files_at(m.at):
		if _belongs(file):
			zip.start_file(id.path_join(file))
			zip.write_file(FileAccess.get_file_as_bytes(m.at.path_join(file)))
			zip.close_file()
	zip.close()
	word = "%s liegt bereit" % to.get_file()
	changed.emit()
	return to
