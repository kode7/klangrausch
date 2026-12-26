class_name OwnMusic
extends Node
## The listener's own files, in the window only. The list itself is Audio.own; here it is kept from
## one start to the next, as mere paths. What a file is called and how long it lasts comes from
## ffmpeg when somebody looks at it: for a whole collection at once that would take minutes.

const NOTE := "user://eigene.json"
const MOST := 40  # files that wait to be read; who scrolls past more of them does not need those
const PATIENCE := 5000  # milliseconds for one file

var note := NOTE  # tests keep it elsewhere, or nowhere
var word := ""  # what became of the files brought last, for a while; up to two lines
var _word_left := 0.0
var _known := {}  # path -> title, artist, seconds, trouble
var _wanted: Array[String] = []  # to be read, the last one first
var _reading := ""
var _answer := {}
var _task := -1
var _leaving := false


func read() -> void:
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string(note)) if FileAccess.file_exists(note) else null
	if list is Array:
		Audio.own.assign(list.filter(func(p: Variant) -> bool: return p is String))


func _keep() -> void:
	var file := FileAccess.open(note, FileAccess.WRITE) if note != "" else null
	if file:
		file.store_string(JSON.stringify(Audio.own))


## Files and folders that somebody drops or opens, in the order of their names: the system hands them
## over in any. Returns the place of the first one that can be played, or -1.
func take(paths: PackedStringArray) -> int:
	var sorted := Array(paths)
	sorted.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	var before := Audio.own.size()
	var first := Audio.add_own(PackedStringArray(sorted))
	var fresh := Audio.own.size() - before
	var bad := sorted.filter(func(p: String) -> bool: return not DirAccess.dir_exists_absolute(p) and not Audio._plays(p))
	var words: PackedStringArray = []
	if fresh > 0:
		words.append("1 Stück hinzugefügt" if fresh == 1 else "%d Stücke hinzugefügt" % fresh)
	if not bad.is_empty():
		words.append("Nicht abspielbar: " + bad[0].get_file() + (" und %d weitere" % (bad.size() - 1) if bad.size() > 1 else ""))
	elif first < 0:
		words.append("Darin ist keine Musik")
	tell("\n".join(words))
	_keep()
	return first


func tell(what: String) -> void:
	word = what
	_word_left = 6.0


func remove(i: int) -> void:
	Audio.drop_own(i)
	_keep()


func clear() -> void:
	Audio.clear_own()
	_keep()


## What is known about a file. The first time that is only its name, the rest follows in a moment.
func about(path: String) -> Dictionary:
	if not _known.has(path):
		_known[path] = _named(path)
		_wanted.append(path)
		if _wanted.size() > MOST:
			_known.erase(_wanted.pop_front())
	return _known[path]


## Files that were missing may be back.
func look_again() -> void:
	for path: String in _known.keys():
		if _known[path].trouble != "" and path != _reading:
			_known.erase(path)


func _named(path: String) -> Dictionary:
	return {"title": Audio.title_of(path), "artist": "", "seconds": 0.0, "trouble": ""}


func _process(delta: float) -> void:
	_word_left -= delta
	if _word_left <= 0.0:
		word = ""
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_finish()
		_known[_reading] = _answer
		_reading = ""
	if _task < 0 and not _wanted.is_empty():
		_reading = _wanted.pop_back()
		_task = WorkerThreadPool.add_task(_look_into.bind(_reading))


func _finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## On another thread, for starting a program can take longer than a frame.
func _look_into(path: String) -> void:
	_answer = _named(path)
	if not FileAccess.file_exists(path):
		_answer.trouble = "Datei fehlt"
	elif NetPlayer.program() != "":
		_answer.merge(understand(_ask(path)), true)


func _ask(path: String) -> String:
	var pipe := OS.execute_with_pipe(NetPlayer.program(), ["-hide_banner", "-nostdin", "-format_whitelist", NetPlayer.FORMATS,
		"-protocol_whitelist", "file", "-i", "file:" + path], false)
	if pipe.is_empty():
		return ""
	var said := PackedByteArray()
	var end := Time.get_ticks_msec() + PATIENCE
	while not _leaving and Time.get_ticks_msec() < end:
		var alive := OS.is_process_running(pipe.pid)  # asked first: what it left behind is still read
		var part: PackedByteArray = (pipe.stderr as FileAccess).get_buffer(4096)
		said.append_array(part)
		if part.is_empty():
			if not alive:
				return said.get_string_from_utf8()
			OS.delay_msec(3)
	OS.kill(pipe.pid)
	return said.get_string_from_utf8()


## Reads what ffmpeg says about a file. Chapters and pictures have titles too, which are not meant.
static func understand(said: String) -> Dictionary:
	var out := {}
	var ours := true
	var sound := false
	for line in said.split("\n"):
		var start := line.strip_edges()
		if start.begins_with("Stream #"):
			ours = "Audio:" in start
			sound = sound or ours
		elif start.begins_with("Chapter"):
			ours = false
		elif start.begins_with("Duration: "):
			out.seconds = NetPlayer.duration(start)
		elif ours:
			var key := line.get_slice(": ", 0).strip_edges().to_lower()  # FLAC writes it in capitals
			var what := Audius._clean(line.substr(line.find(": ") + 2)) if ": " in line else ""
			if key in ["title", "artist"] and what != "" and not out.has(key):
				out[key] = what
	if not sound:
		return {"trouble": "Nicht abspielbar"}
	return out


func _exit_tree() -> void:
	_leaving = true
	_finish()
