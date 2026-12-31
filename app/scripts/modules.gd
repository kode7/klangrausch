class_name Modules
extends Node
## Visuals that come as packages. The ones shipped with the app lie in res://modules/<id>/,
## fetched ones in user://modules/<id>/<version>/, and the newest that fits is shown. Those of the
## listener's own go before them all, see workshop.gd.
## A module is code and may do whatever the app may. So a catalog counts only with the signature
## of the key below, and it holds the checksum of every package and picture. The one exception is
## a server on this very computer, for building modules.

signal changed  # a catalog arrived, or a module was installed
signal failed(why: String)

const API := 5  # what modules may expect from Visual, Audio and common.gdshaderinc; 2 brought link(), 3 strokes, tension and mood, 4 Visual.room, 5 Visual.made_of
const OLDEST := 1  # modules made for this one still run
const OWN := "res://modules/"
const LARGEST := 64 * 1024 * 1024
const SITE := "https://kode7.github.io/klangrausch/"
const NEAR := "http://127.0.0.1:"
## The public half. tools/pages.sh signs with the other one, which is not in the repository.
const KEY := """-----BEGIN PUBLIC KEY-----
MIIBojANBgkqhkiG9w0BAQEFAAOCAY8AMIIBigKCAYEAzV+HxiTNN4DrrxnUf2br
u5kcBZG0Ayfyi2c8t3Di1vlZGyWFlAccc5wZNlvYXvz+epmHQJIH6243KD9cLY36
DgOpXq22gbUzcCN199Y47yCuRUXU2FY+5wc/ny3VRMw1A2ybY82QXtBXUDSbq8N4
199YKWVknJleo/qwcq91D4DeP7Q1q0epRbF1ZwxPnv0b2PsvPEcvXTcxA9Undm3z
utsJtuS21DV4tqdGoyToRcEjgX8cGVTq6RBo5dxPY7YWELRusf5vPO7s7wmf/Y+r
jtECwvAsZm22fsVFYFo52nKnIoU/K5SNDd70ylPnn7FIkKTRwdjeBGh34Arz7h3d
sTyHV2Zm7oEVfOtyq3UW/Po0/rWMnNcahXNkD0kQSsRcprR/vdkhe1veeZ7rvOMQ
gptWvjkeXoga3uQM9vSnjZ8Y7jJ7dam8sTKuEEJlTMXDESFT+/Dd1myZz8fWOX6R
MZ9ujrO30um3DSuRbw6qv+8oz2d8OZY+M/ksJTp1HQGfAgMBAAE=
-----END PUBLIC KEY-----
"""

var catalog: Array[Dictionary] = []  # newest first, only what this app can show
# Both can be moved elsewhere for tests.
var shop := OS.get_environment("KR_SHOP") if OS.has_environment("KR_SHOP") else SITE
var fetched := OS.get_environment("KR_MODULES") if OS.has_environment("KR_MODULES") else "user://modules/"
var keys: Array[String] = [KEY]  # any of them will do; another one only in tests
var workshop := Workshop.new()
var _here := {}  # id -> Array of manifests with "at" (folder), newest first. Packages have "pack" and "inside", too
var _open := {}  # packages already loaded; Godot cannot unload them
var _http := HTTPRequest.new()
var _asking := false
var _pictures := {}  # "id-version" -> Texture2D, or null while it is on its way or missing


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(fetched)
	workshop.begin()
	look_around()


func _ready() -> void:
	_http.use_threads = true
	_http.timeout = 20.0
	_http.body_size_limit = LARGEST
	add_child(_http)
	add_child(workshop)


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
	for id: String in workshop.ready_made:
		_here[id] = workshop.ready_made[id] + _here.get(id, [])


func _note(folder: String) -> void:
	folder = folder.trim_suffix("/")
	var info := read(FileAccess.get_file_as_string(folder + "/module.json"))
	if info.is_empty():
		push_warning("Modul %s: %s" % [folder.trim_prefix(OWN), Workshop.manifest(FileAccess.get_file_as_string(folder + "/module.json")).trouble])
	if info.is_empty() or not fits(info):
		return
	for key: String in ["pack", "inside", "own", "stamp"]:  # not for a manifest to say
		info.erase(key)
	info.at = folder
	if folder.begins_with(fetched):
		info.pack = folder + "/module.pck"
		info.inside = OWN + "%s/%s" % [info.id, info.version]
	if not _here.has(info.id):
		_here[info.id] = []
	_here[info.id].append(info)


func ids() -> Array:
	return _here.keys()


## The manifest of the version that would be shown, {} if there is none.
func info(id: String) -> Dictionary:
	return _here[id][0] if _here.has(id) else {}


## What would be shown if the listener's own, or the fetched ones, were gone: {} if nothing.
func stands_in(id: String) -> Dictionary:
	var own: bool = info(id).has("own")
	for m: Dictionary in _here.get(id, []):
		if not m.has("own") and (own or not m.has("pack")):
			return m
	return {}


## A manifest, or {} if something is wrong with it.
static func read(text: String) -> Dictionary:
	var found: Variant = JSON.parse_string(text) if text != "" else null
	return found if found is Dictionary and sound(found) else {}


static func sound(m: Dictionary) -> bool:
	return wrong(m) == ""


## What a manifest lacks, "" if nothing. Id and version become folder names, so nothing else may be in them.
static func wrong(m: Dictionary) -> String:
	for key: String in ["id", "name", "description", "author", "version", "published", "engine"]:
		if not m.get(key) is String:
			return "%s fehlt oder steht nicht in Anführungszeichen" % key
	if not _is("^[a-z][a-z0-9-]{1,39}$", m.id):
		return "id: nur Kleinbuchstaben, Ziffern und Bindestrich, vorn ein Buchstabe, 2 bis 40 Zeichen"
	if not _is("^\\d{1,4}\\.\\d{1,4}\\.\\d{1,4}$", m.version):
		return "version: drei Zahlen wie 1.0.0"
	if not _is("^\\d{4}-\\d\\d-\\d\\d$", m.published):
		return "published: ein Datum wie 2026-12-25"
	if not (m.get("expires") == null or (m.expires is String and _is("^\\d{4}-\\d\\d-\\d\\d$", m.expires))):
		return "expires: ein Datum wie 2026-12-25 oder null"
	if not m.get("api") is float:
		return "api: eine Zahl, zurzeit %d" % API
	if not m.get("needs") is Array:
		return "needs: eine Liste, meist []"
	return "" if Licence.sound(m) else "license oder sources: siehe „Lizenz und Vorlagen“ in der Anleitung"


static func _is(pattern: String, text: String) -> bool:
	return RegEx.create_from_string(pattern).search(text) != null


static func fits(m: Dictionary) -> bool:
	return misfit(m) == ""


## Why this app cannot show it, "" if it can.
static func misfit(m: Dictionary) -> String:
	var v := Engine.get_version_info()
	if int(m.api) < OLDEST or int(m.api) > API:
		return "Es braucht eine neuere Fassung von Klangrausch (Schnittstelle %d, hier %d)" % [int(m.api), API]
	if m.engine != "%d.%d" % [v.major, v.minor]:
		return "Es ist für Godot %s gebaut, hier läuft %d.%d" % [m.engine, v.major, v.minor]
	return "Es braucht Compute-Shader, die kann diese Grafik nicht" if "compute" in m.needs and not GpuSim.supported() else ""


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
		var folder: String = m.get("inside", m.at)
		if m.has("pack") and not _load(m):
			continue
		var script := load(folder + "/main.gd") as GDScript
		var visual: Object = script.new() if script and script.can_instantiate() else null
		if visual is Visual:
			return visual
		if visual is Node:
			visual.free()
		push_warning("Modul %s %s lässt sich nicht starten" % [m.id, m.version])
		m.broken = true
	return null


func _load(m: Dictionary) -> bool:
	var file: String = m.pack
	if _open.has(file):
		return true
	if not m.has("own") and FileAccess.get_sha256(file) != m.get("sha256"):
		push_warning("Modul %s %s ist beschädigt" % [m.id, m.version])
		return false
	# false: a package can add files, but never replace one of the app.
	_open[file] = ProjectSettings.load_resource_pack(ProjectSettings.globalize_path(file), false)
	return _open[file]


# --- Fetching

func browse() -> void:
	var near := shop.begins_with(NEAR)
	var got := await _ask("catalog.json" if near else "catalog.signed")
	if got.is_empty():
		failed.emit("Der Katalog ist nicht erreichbar")
		return
	if not near:
		got = unsealed(got, keys)
	var found: Variant = JSON.parse_string(got.get_string_from_utf8()) if not got.is_empty() else null
	if not found is Array:
		failed.emit("Der Katalog trägt keine gültige Unterschrift")
		return
	catalog.clear()
	for m: Variant in found:
		if m is Dictionary and sound(m) and fits(m) and m.get("sha256") is String and m.get("picture") is String:
			catalog.append(m)
	changed.emit()


## What a signed file says, or nothing if none of the keys has signed it. The first line is the
## signature. Both travel in one file, so that a cache never pairs an old one with a new one.
static func unsealed(file: PackedByteArray, by: Array[String]) -> PackedByteArray:
	var cut := file.find(10)
	if cut < 1:
		return PackedByteArray()
	var seal := Marshalls.base64_to_raw(file.slice(0, cut).get_string_from_ascii())
	var text := file.slice(cut + 1)
	if seal.is_empty() or text.is_empty():
		return PackedByteArray()
	for pem in by:
		var key := CryptoKey.new()
		if key.load_from_string(pem, true) == OK and Crypto.new().verify(HashingContext.HASH_SHA256, _sum(text), seal, key):
			return text
	return PackedByteArray()


static func _sum(data: PackedByteArray) -> PackedByteArray:
	var sum := HashingContext.new()
	sum.start(HashingContext.HASH_SHA256)
	sum.update(data)
	return sum.finish()


func has(m: Dictionary) -> bool:
	return _here.get(m.id, []).any(func(h: Dictionary) -> bool: return h.version == m.version)


## True once it is here. The manifest is written last: without it a folder does not count.
func install(m: Dictionary) -> bool:
	if has(m):
		return true
	var name := "%s-%s" % [m.id, m.version]
	var pack := await _ask(name + ".pck", m.sha256)
	var picture := await _ask(name + ".png", m.picture)
	if pack.is_empty() or picture.is_empty():
		failed.emit("%s ist nicht richtig angekommen" % m.name)
		return false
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


## Takes a fetched one off the disk, all its versions. What is shown of it goes on until it is left.
func forget(id: String) -> void:
	for version in DirAccess.get_directories_at(fetched + id):
		for file in DirAccess.get_files_at(fetched + "%s/%s" % [id, version]):
			DirAccess.remove_absolute(fetched + "%s/%s/%s" % [id, version, file])
		DirAccess.remove_absolute(fetched + "%s/%s" % [id, version])
	DirAccess.remove_absolute(fetched + id)
	look_around()


# --- Pictures

func picture_of(m: Dictionary) -> Texture2D:
	return _pictures.get(_name(m))


static func _name(m: Dictionary) -> String:
	return "%s-%s" % [m.id, m.get("stamp", m.version)]


## One after the other, so that the headset never waits for them.
func load_pictures(list: Array[Dictionary]) -> void:
	for m in list.duplicate():
		var name := _name(m)
		if _pictures.has(name):
			continue
		_pictures[name] = null
		var path := str(m.get("at", "")) + "/preview.png"
		if path.begins_with(OWN):
			ResourceLoader.load_threaded_request(path)
			while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await get_tree().process_frame
			_pictures[name] = ResourceLoader.load_threaded_get(path)
			continue
		var data := FileAccess.get_file_as_bytes(path) if m.has("at") else await _ask(name + ".png", m.picture)
		var image := Image.new()
		if data.is_empty() or image.load_png_from_buffer(data) != OK:
			if not m.has("at"):
				_pictures.erase(name)  # the server may come back
			continue
		image.generate_mipmaps()
		_pictures[name] = ImageTexture.create_from_image(image)
		await get_tree().process_frame


## Nothing comes back if the checksum is another one.
func _ask(file: String, sum := "") -> PackedByteArray:
	while _asking:
		await get_tree().process_frame
	_asking = true
	var answer: Array = [-1, 0]
	if _http.request(shop + file) == OK:
		answer = await _http.request_completed
	_asking = false
	if answer[0] != HTTPRequest.RESULT_SUCCESS or answer[1] != 200 or answer[3].is_empty():
		return PackedByteArray()
	return answer[3] if sum == "" or _sum(answer[3]).hex_encode() == sum else PackedByteArray()
