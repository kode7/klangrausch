class_name Haul
extends RefCounted
## Looks through what somebody brought: sound files, folders, and lists of files (M3U). It notes what
## cannot be played or is not where a list says, so that nothing goes missing without a word.

const DEEP := 12  # folders within folders
const LISTS := ["m3u", "m3u8"]
# Music as well, but in kinds the player does not take. What else lies in a folder is not worth a word.
const ODD := ["wma", "aif", "aiff", "aifc", "ape", "wv", "mpc", "tta", "tak", "dsf", "dff", "mka", "mp2", "ac3", "dts", "ra", "caf", "m4b", "m4p", "mid", "midi"]

var found: Array[String] = []
var odd: Array[String] = []
var lost := 0  # named in a list, but not there
var stop := false  # for whoever has it done on another thread
var task := -1
var _known := {}
var _seen := {}  # folders by their true path: links can lead round in circles


func gather(paths: PackedStringArray) -> void:
	for path in paths:
		if OS.get_name() == "Windows":  # so that the same file is known by the same name
			path = path.replace("\\", "/")
		if DirAccess.dir_exists_absolute(path):
			_folder(path, _true_path(path), 1)
		elif path.get_extension().to_lower() in LISTS:
			_list(path)
		else:
			_file(path)


func _file(path: String) -> void:
	if not Audio._plays(path):
		odd.append(path)
	elif not _known.has(path):
		_known[path] = true
		found.append(path)


func _folder(path: String, true_path: String, depth: int) -> void:
	var dir := DirAccess.open(path)
	if stop or dir == null or depth > DEEP or _seen.has(true_path):
		return
	_seen[true_path] = true
	var before := found.size()
	var lists: Array[String] = []
	for f in in_order(dir.get_files()):
		var kind := f.get_extension().to_lower()
		if f.begins_with("."):
			continue
		elif kind in Audio.EXTENSIONS or kind in Audio.MORE or kind in ODD:
			_file(path.path_join(f))
		elif kind in LISTS:
			lists.append(path.path_join(f))
	for d in in_order(dir.get_directories()):
		if not d.begins_with(".") and not d.get_extension().ends_with("library"):
			_folder(path.path_join(d), _true_path(path.path_join(d)) if dir.is_link(d) else true_path.path_join(d), depth + 1)
	if found.size() == before:  # otherwise they name what has been found, and often what the files were called long ago
		for list in lists:
			_list(list)


static func in_order(names: PackedStringArray) -> PackedStringArray:
	var out := Array(names)
	out.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return out


## Where it lies once all links on the way are followed.
static func _true_path(path: String) -> String:
	var dir := DirAccess.open(path)
	var out := "/" if path.begins_with("/") else ""
	var ahead := path.simplify_path().split("/", false)
	var links := 0
	while dir and not ahead.is_empty():
		var here := out.path_join(ahead[0])
		ahead.remove_at(0)
		if links < 40 and dir.is_link(here):
			links += 1
			var to := dir.read_link(here).replace("\\", "/")
			to = (to if to.is_absolute_path() else out.path_join(to)).simplify_path()
			ahead = to.split("/", false) + ahead
			out = "/" if to.begins_with("/") else ""
		else:
			out = here
	return out


# --- Lists

func _list(path: String) -> void:
	for line in _text(FileAccess.get_file_as_bytes(path)).trim_prefix("\ufeff").split("\n"):
		line = line.strip_edges()
		if stop:
			return
		if line == "" or line.begins_with("#"):
			continue
		var file := _named(line, path.get_base_dir())
		if file == "":
			lost += 1
		elif "://" in file:  # this player is for what lies on the disk
			odd.append(file)
		elif DirAccess.dir_exists_absolute(file):
			_folder(file, _true_path(file), 1)
		else:
			_file(file)


## The file a line means, seen from the folder of the list. Some write addresses, some come from Windows.
static func _named(line: String, base: String) -> String:
	if line.begins_with("file://"):
		line = line.trim_prefix("file://").trim_prefix("localhost").uri_decode()
		if line.substr(2, 1) == ":":  # /C:/
			line = line.substr(1)
	elif "://" in line:
		return line
	for way: String in [line, line.replace("\\", "/"), line.uri_decode()]:
		var file := way if way.is_absolute_path() else base.path_join(way).simplify_path()
		if _strange(file, base):
			continue
		if FileAccess.file_exists(file) or DirAccess.dir_exists_absolute(file):
			return file
	return ""


## On another computer than the list? Looking for it there would tell a stranger's server who is asking.
static func _strange(file: String, base: String) -> bool:
	file = file.replace("\\", "/")
	return file.begins_with("//") and not base.replace("\\", "/").to_lower().begins_with("//%s/" % file.get_slice("/", 2).to_lower())


## Old lists are not in UTF-8.
static func _text(raw: PackedByteArray) -> String:
	var due := 0  # bytes a letter still needs
	for b in raw:
		if due > 0 and b >> 6 == 2:
			due -= 1
		elif due > 0 or b >> 6 == 2 or b > 244:
			return "".join(Array(raw).map(func(letter: int) -> String: return String.chr(letter)))
		elif b > 127:
			due = 3 if b > 239 else 2 if b > 223 else 1
	return raw.get_string_from_utf8()
