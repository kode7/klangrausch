extends SceneTree
## What cannot be provoked from outside: an exchange that breaks off half way, and notes that are signed but wrong.

const AT := "user://tauschtest/"

var _bad := 0


func _initialize() -> void:
	var U: GDScript = load("res://scripts/updater.gd")
	var good := {"app": "klangrausch", "version": "1.2.3", "news": ["Neu"], "files": {"linux": {"name": "a-1.tar.gz", "sha256": "a".repeat(64), "size": 5.0}}}
	_tell("Ein richtiger Zettel gilt", not U.read(_bytes(good)).is_empty())
	_tell("Leer oder kein JSON", U.read(PackedByteArray()).is_empty() and U.read("quatsch".to_utf8_buffer()).is_empty())
	for wrong: Array in [["app", "anderes"], ["version", "1.2"], ["version", "../1.2.3"], ["version", 1], ["news", "Neu"], ["news", [1]], ["files", []]]:
		var note := good.duplicate(true)
		note[wrong[0]] = wrong[1]
		_tell("Abgelehnt: %s = %s" % wrong, U.read(_bytes(note)).is_empty())
	for wrong: Array in [["name", "../a"], ["name", "a/b"], ["name", ""], ["sha256", "A".repeat(64)], ["sha256", "a"], ["size", 0.0], ["size", 1e12], ["size", "5"]]:
		var note := good.duplicate(true)
		note.files.linux[wrong[0]] = wrong[1]
		_tell("Abgelehnt: Datei mit %s = %s" % wrong, U.read(_bytes(note)).is_empty())

	var from := AT + "neu"
	var to := AT + "hier"
	var old := AT + "alt"
	var lay := func() -> void:
		U._wipe(ProjectSettings.globalize_path(AT))
		for file: Array in [["neu/lies", "neu"], ["neu/dazu", "neu"], ["neu/app", "neu"], ["hier/lies", "alt"], ["hier/umbenannt", "alt"], ["hier/meins", "meins"]]:
			DirAccess.make_dir_recursive_absolute((AT + file[0]).get_base_dir())
			FileAccess.open(AT + file[0], FileAccess.WRITE).store_string(file[1])
	lay.call()
	_tell("Getauscht", U.swap(from, to, old, {"lies": "lies", "dazu": "dazu", "umbenannt": "app"}))
	_tell("Alles neu, unter den Namen von hier", _files(to) == {"dazu": "neu", "lies": "neu", "meins": "meins", "umbenannt": "neu"})
	_tell("Das Alte liegt beiseite", _files(old) == {"lies": "alt", "umbenannt": "alt"})
	lay.call()
	_tell("Das Programm fehlt: kein Tausch", not U.swap(from, to, old, {"lies": "lies", "dazu": "dazu", "umbenannt": "gibtsnicht"}))
	_tell("Und hier ist alles wie vorher", _files(to) == {"lies": "alt", "meins": "meins", "umbenannt": "alt"} and _files(old) == {})
	_tell("Auch das Neue liegt wieder da", _files(from) == {"app": "neu", "dazu": "neu", "lies": "neu"})
	U._wipe(ProjectSettings.globalize_path(AT))
	_tell("Aufgeräumt", not DirAccess.dir_exists_absolute(AT))
	quit(1 if _bad else 0)


func _tell(what: String, good: bool) -> void:
	_bad += 0 if good else 1
	print("TAUSCHTEST %s: %s" % ["ok" if good else "FEHLER", what])


static func _bytes(what: Variant) -> PackedByteArray:
	return JSON.stringify(what).to_utf8_buffer()


static func _files(folder: String) -> Dictionary:
	var out := {}
	for name in DirAccess.get_files_at(folder):
		out[name] = FileAccess.get_file_as_string(folder.path_join(name))
	return out
