class_name Modules
extends Node
## Visuals that come as packages. The ones shipped with the app lie in res://modules/<id>/,
## fetched ones in user://modules/<id>/<version>/, and the newest that fits is shown.
## A module is code and may do whatever the app may. So the catalog comes from this very
## computer only, and other people's modules need signatures first.

signal changed  # a catalog arrived, or a module was installed
signal failed(why: String)

const API := 1  # what modules may expect from Visual and common.gdshaderinc
const OWN := "res://modules/"
const LARGEST := 64 * 1024 * 1024

var catalog: Array[Dictionary] = []  # newest first, only what this app can show
# Both can be moved elsewhere for tests.
var shop := OS.get_environment("KR_SHOP") if OS.has_environment("KR_SHOP") else "http://127.0.0.1:8750/"
var fetched := OS.get_environment("KR_MODULES") if OS.has_environment("KR_MODULES") else "user://modules/"
var _here := {}  # id -> Array of manifests with "at" (folder), newest first
var _open := {}  # packages already loaded; Godot cannot unload them
var _http := HTTPRequest.new()


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(fetched)
	look_around()


func _ready() -> void:
	_http.use_threads = true
	_http.timeout = 20.0
	_http.body_size_limit = LARGEST
	add_child(_http)


# --- What is here

func look_around() -> void:
	_here.clear()
	for id in ResourceLoader.list_directory(OWN):
		_note(OWN + id)
	for id in DirAccess.get_directories_at(fetched):
		for version in DirAccess.get_directories_at(fetched + id):
			_note(fetched + id + "/" + version)
	for id: String in _here:
		(_here[id] as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return newer(a.version, b.version))


func _note(folder: String) -> void:
	folder = folder.trim_suffix("/")
	var info := read(FileAccess.get_file_as_string(folder + "/module.json"))
	if info.is_empty() or not fits(info):
		return
	info.at = folder
	if not _here.has(info.id):
		_here[info.id] = []
	_here[info.id].append(info)


func ids() -> Array:
	return _here.keys()


## The manifest of the version that would be shown, {} if there is none.
func info(id: String) -> Dictionary:
	return _here[id][0] if _here.has(id) else {}


## A manifest, or {} if something is wrong with it.
static func read(text: String) -> Dictionary:
	var found: Variant = JSON.parse_string(text) if text != "" else null
	return found if found is Dictionary and sound(found) else {}


## Id and version become folder names, so nothing else may be in them.
static func sound(m: Dictionary) -> bool:
	for key: String in ["id", "name", "description", "author", "version", "published", "engine"]:
		if not m.get(key) is String:
			return false
	return _is("^[a-z][a-z0-9-]{1,39}$", m.id) and _is("^\\d{1,4}\\.\\d{1,4}\\.\\d{1,4}$", m.version) \
		and _is("^\\d{4}-\\d\\d-\\d\\d$", m.published) and m.get("api") is float and m.get("needs") is Array \
		and (m.get("expires") == null or (m.expires is String and _is("^\\d{4}-\\d\\d-\\d\\d$", m.expires)))


static func _is(pattern: String, text: String) -> bool:
	return RegEx.create_from_string(pattern).search(text) != null


static func fits(m: Dictionary) -> bool:
	var v := Engine.get_version_info()
	return int(m.api) == API and m.engine == "%d.%d" % [v.major, v.minor] and ("compute" not in m.needs or GpuSim.supported())


## The last day still counts.
static func expired(m: Dictionary) -> bool:
	return m.expires != null and str(m.expires) < Time.get_date_string_from_system()


static func newer(a: String, b: String) -> bool:
	var x := a.split(".")
	var y := b.split(".")
	for i in 3:
		if int(x[i]) != int(y[i]):
			return int(x[i]) > int(y[i])
	return false


# --- Showing it

## Builds the visual, from the newest version that works. Null if none does.
func make(id: String) -> Visual:
	for m: Dictionary in _here.get(id, []):
		if m.get("broken", false):
			continue
		var folder: String = m.at
		if folder.begins_with(fetched):
			if not _load(m):
				continue
			folder = OWN + "%s/%s" % [m.id, m.version]
		var script := load(folder + "/main.gd") as GDScript
		var visual: Object = script.new() if script and script.can_instantiate() else null
		if visual is Visual:
			return visual
		if visual is Node:
			visual.free()
		push_warning("Modul %s %s lässt sich nicht starten" % [m.id, m.version])
		m.broken = true
	return null


## The shaders of the version that would be shown.
func shaders(id: String) -> Array:
	var visual := make(id)
	if visual == null:
		return []
	var folder := (visual.get_script() as Script).resource_path.get_base_dir()
	visual.free()
	return Array(ResourceLoader.list_directory(folder)).filter(func(f: String) -> bool:
		return f.ends_with(".gdshader")).map(func(f: String) -> String: return folder.path_join(f))


func _load(m: Dictionary) -> bool:
	var file: String = m.at + "/module.pck"
	if _open.has(file):
		return true
	if FileAccess.get_sha256(file) != m.get("sha256"):
		push_warning("Modul %s %s ist beschädigt" % [m.id, m.version])
		return false
	# false: a package can add files, but never replace one of the app.
	_open[file] = ProjectSettings.load_resource_pack(ProjectSettings.globalize_path(file), false)
	return _open[file]


# --- Fetching

func browse() -> void:
	var got := await _ask("catalog.json")
	var found: Variant = JSON.parse_string(got.get_string_from_utf8()) if not got.is_empty() else null
	if not found is Array:
		failed.emit("Der Katalog ist nicht erreichbar")
		return
	catalog.clear()
	for m: Variant in found:
		if m is Dictionary and sound(m) and fits(m) and m.get("sha256") is String:
			catalog.append(m)
	changed.emit()


func has(m: Dictionary) -> bool:
	return _here.get(m.id, []).any(func(h: Dictionary) -> bool: return h.version == m.version)


## True once it is here. The manifest is written last: without it a folder does not count.
func install(m: Dictionary) -> bool:
	if has(m):
		return true
	var name := "%s-%s" % [m.id, m.version]
	var pack := await _ask(name + ".pck")
	var sum := HashingContext.new()
	sum.start(HashingContext.HASH_SHA256)
	if not pack.is_empty():
		sum.update(pack)
	if sum.finish().hex_encode() != m.sha256:
		failed.emit("%s ist nicht richtig angekommen" % m.name)
		return false
	var picture := await _ask(name + ".png")
	var folder := fetched + "%s/%s" % [m.id, m.version]
	DirAccess.make_dir_recursive_absolute(folder)
	for file: Array in [["module.pck", pack], ["preview.png", picture], ["module.json", JSON.stringify(m, "\t").to_utf8_buffer()]]:
		var f := FileAccess.open(folder + "/" + file[0], FileAccess.WRITE)
		if f == null or not f.store_buffer(file[1]):
			failed.emit("%s ließ sich nicht speichern" % m.name)
			return false
		f.close()
	look_around()
	changed.emit()
	return true


func _ask(file: String) -> PackedByteArray:
	while _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		await get_tree().process_frame
	if _http.request(shop + file) != OK:
		return PackedByteArray()
	var answer: Array = await _http.request_completed
	return answer[3] if answer[0] == HTTPRequest.RESULT_SUCCESS and answer[1] == 200 else PackedByteArray()
