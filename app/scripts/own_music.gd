class_name OwnMusic
extends Node
## The listener's own files, in the window only. The list itself is Audio.own; here it is kept from
## one start to the next, as mere paths, and sorted and searched. What a file is called and how long
## it lasts comes from ffmpeg: first for those somebody looks at, then for all the others.

signal told(what: String)
signal kept(key: String, value: Variant)  # to be there again at the next start

const NOTE := "user://eigene.json"
const SECTION := "eigene"  # of the settings
const AT_ONCE := 40  # files; ffmpeg tells about that many nearly as fast as about a single one
const PATIENCE := 5000  # milliseconds for them
const LAST := "\uffff"  # ranks what is not known

var note := NOTE  # tests keep it elsewhere, or nowhere
var word := ""  # what became of the files brought last, for a while; up to two lines
var sought := "":
	set(what):
		sought = what
		_sift()
var order := ""  # what the list is sorted by: title, artist, album or seconds. Empty: as they came.
var upwards := true
var list: Array[String] = []  # what the shelf shows
var _line: Array[String] = []  # all of them, sorted
var _word_left := 0.0
var _known := {}  # path -> title, artist, album, disc, track, seconds, trouble, and how to find and sort it
var _wanted: Array[String] = []  # somebody looks at these; the last one is read first
var _rest: Array[String] = []  # and these after them
var _reading: Array[String] = []
var _due := false  # something is to be done once all are read
var _answer := {}
var _task := -1
var _hauls: Array[Haul] = []  # on their way
var _brought: Haul  # the last one
var _fresh: Array[String] = []  # what it added, until all of that is read
var _leaving := false


func read(cfg: ConfigFile) -> void:
	Audio.own_line.mixed = cfg.get_value(SECTION, "zufall", false) == true
	Audio.own_line.again = clampi(int(cfg.get_value(SECTION, "wiederholen", OwnLine.LIST)), OwnLine.OFF, OwnLine.ONE)
	upwards = cfg.get_value(SECTION, "aufwaerts", true) == true
	order = str(cfg.get_value(SECTION, "sortiert", ""))
	if order not in ["title", "artist", "album", "seconds"]:
		order = ""
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(note)) if FileAccess.file_exists(note) else null
	if saved is Array:
		Audio.own.assign(saved.filter(func(p: Variant) -> bool: return p is String))
	_arrange()
	if order != "":
		look_again()


func _keep() -> void:
	_arrange()
	if note != "" and not Safe.write(note, JSON.stringify(Audio.own)):
		tell("Die Liste ließ sich nicht speichern. Ist die Festplatte voll?")


## Files, folders and lists that somebody drops or opens, in the order of their names: the system hands
## them over in any. Returns the place of the first one that can be played, or -1.
func take(paths: PackedStringArray) -> int:
	var haul := Haul.new()
	_hauls.append(haul)
	haul.task = WorkerThreadPool.add_task(haul.gather.bind(Haul.in_order(paths)))
	var began := Time.get_ticks_msec()
	while not WorkerThreadPool.is_task_completed(haul.task):
		await get_tree().process_frame
		if _leaving:
			return -1
		if Time.get_ticks_msec() - began > 500:
			tell("Sehe nach, was darin ist …  %d" % haul.found.size())
	WorkerThreadPool.wait_for_task_completion(haul.task)
	_hauls.erase(haul)
	var before := Audio.own.size()
	Audio.add_own(haul.found)
	_fresh = Audio.own.slice(before)
	_brought = haul
	_report()
	_keep()
	look_again()
	return Audio.own.find(haul.found[0]) if not haul.found.is_empty() else -1


## What became of the files brought last. Some turn out to be no music only when they are read, then
## it says so once more.
func _report(broken := 0) -> void:
	var good := _fresh.size() - broken
	var bad := _brought.odd.size() + broken
	var said: PackedStringArray = []
	if good > 0:
		said.append("1 Stück hinzugefügt" if good == 1 else "%d Stücke hinzugefügt" % good)
	elif bad + _brought.lost == 0:
		said.append("Darin ist keine Musik" if _brought.found.is_empty() else "Schon in der Liste")
	var amiss: PackedStringArray = []
	if bad == 1 and broken == 0:
		amiss.append("nicht abspielbar: " + _brought.odd[0].get_file())
	elif bad > 0:
		amiss.append("%d nicht abspielbar" % bad)
	if _brought.lost > 0:
		amiss.append("%d nicht gefunden" % _brought.lost)
	if not amiss.is_empty():
		said.append(", ".join(amiss))
	tell(said[0].left(1).to_upper() + "\n".join(said).substr(1))


func tell(what: String) -> void:
	word = what
	_word_left = 6.0
	told.emit(what)


func remove(path: String) -> void:
	Audio.drop_own(Audio.own.find(path))
	_keep()


func clear() -> void:
	Audio.clear_own()
	_keep()


func mix(on: bool) -> void:
	Audio.own_line.mix(on, Audio.own[Audio.own_current] if Audio.own_current >= 0 else "")
	Audio.deck.settle()
	kept.emit("zufall", on)


func repeat(how: int) -> void:
	Audio.own_line.again = how
	Audio.deck.settle()
	kept.emit("wiederholen", how)


# --- Sorted and searched

## The same once more turns it round, and a third time brings back the order in which they came.
func sort_by(what: String) -> void:
	if order != what:
		order = what
		upwards = true
	elif upwards:
		upwards = false
	else:
		order = ""
	kept.emit("sortiert", order)
	kept.emit("aufwaerts", upwards)
	_arrange()


func _arrange() -> void:
	_line = Audio.own.duplicate()
	if order != "":
		var rows := []  # an array sorts itself many times faster than sort_custom does
		var unknown := []  # come last in both directions
		for i in _line.size():
			var rank: String = _known[_line[i]].ranks[order] if _is_read(_line[i]) else LAST
			(unknown if rank.begins_with(LAST) else rows).append([rank, i])
		rows.sort()
		unknown.sort()
		if not upwards:
			rows.reverse()
		_line.assign((rows + unknown).map(func(row: Array) -> String: return Audio.own[row[1]]))
	Audio.lay_own(_line)
	_sift()


func _sift() -> void:
	var asked := Array(sought.split(" ", false)).map(func(w: String) -> Array: return [_plain(w), _plain(_spelt_out(w))])
	list = _line if asked.is_empty() else _line.filter(func(p: String) -> bool:
		var hay: String = _known[p].hay if _is_read(p) else _plain(p.get_file())
		return asked.all(func(w: Array) -> bool: return w[0] in hay or w[1] in hay))


## Without accents, dots and capitals.
static func _plain(s: String) -> String:
	return TextServerManager.get_primary_interface().strip_diacritics(s.to_lower().replace("ß", "ss"))


static func _spelt_out(s: String) -> String:
	return s.to_lower().replace("ä", "ae").replace("ö", "oe").replace("ü", "ue")


## For sorting: 2 comes before 10.
static func _rank(s: String) -> String:
	if s == "":
		return LAST
	var out := ""
	var digits := ""
	for ch in _plain(s) + " ":
		if ch >= "0" and ch <= "9":
			digits += ch
		else:
			out += digits.lpad(6, "0") + ch if digits != "" else ch
			digits = ""
	return out


# --- What is known about a file

## The first time that is only its name, the rest follows in a moment.
func about(path: String) -> Dictionary:
	if not _known.has(path):
		_known[path] = _complete(path, {})
		_known[path].read = false
		_wanted.append(path)
	return _known[path]


func _is_read(path: String) -> bool:
	return _known.has(path) and _known[path].read


## Reads all of them. Files that were missing may be back.
func look_again() -> void:
	for path in Audio.own:
		if _is_read(path) and _known[path].trouble != "":
			_known.erase(path)
		Audio.deck.refused.erase(path)
	_rest = Audio.own.filter(func(p: String) -> bool: return not _is_read(p))
	_rest.reverse()
	_due = not _rest.is_empty()


static func _complete(path: String, told: Dictionary) -> Dictionary:
	var t := {"title": Audio.title_of(path), "artist": "", "album": "", "disc": 0, "track": 0, "seconds": 0.0, "trouble": "", "read": true}
	t.merge(told, true)
	var said := " ".join([t.title, t.artist, t.album, path.get_file()])
	t.hay = _plain(said) + " " + _plain(_spelt_out(said))
	var title := _rank(t.title)
	var album := "%s\t%03d%04d\t%s" % [_rank(t.album), t.disc, t.track, title]
	t.ranks = {"title": title, "artist": _rank(t.artist) + "\t" + album, "album": album, "seconds": "%09.1f" % t.seconds if t.seconds > 0.0 else LAST}
	return t


func _process(delta: float) -> void:
	_word_left -= delta
	if _word_left <= 0.0:
		word = ""
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_finish()
		_known.merge(_answer, true)
		_reading = []
		if sought != "":
			_sift()
	if _task < 0 and not (_wanted.is_empty() and _rest.is_empty()):
		while _reading.size() < AT_ONCE and not (_wanted.is_empty() and _rest.is_empty()):
			var path: String = (_rest if _wanted.is_empty() else _wanted).pop_back()
			if not _is_read(path) and path not in _reading:
				_reading.append(path)
		if not _reading.is_empty():
			_task = WorkerThreadPool.add_task(_look_into.bind(_reading.duplicate()))
	if _task < 0 and _due:
		_due = false
		if order != "":
			_arrange()
		var broken := _fresh.filter(func(p: String) -> bool: return _is_read(p) and _known[p].trouble != "").size()
		if broken > 0:
			_report(broken)
		_fresh = []


func _finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## On another thread, for starting a program can take longer than a frame.
func _look_into(paths: Array[String]) -> void:
	_answer = {}
	var left: Array[String] = []
	for path in paths:
		if not FileAccess.file_exists(path):
			_answer[path] = _complete(path, {"trouble": "Datei fehlt"})
		elif NetPlayer.program() == "":
			_answer[path] = _complete(path, {})
		else:
			left.append(path)
	while not left.is_empty() and not _leaving:
		var in_time := [true]
		var parts := _ask(left, in_time).split("\nInput #")
		for i in range(1, mini(parts.size(), left.size() + 1)):
			_answer[left[i - 1]] = _complete(left[i - 1], understand(parts[i]))
		left = left.slice(parts.size() - 1)
		if left.is_empty() or not in_time[0] and parts.size() > 1:  # a slow disk: the others are asked about anew
			continue
		# ffmpeg gives up at the first one it cannot read. One that only takes long may still play.
		_answer[left[0]] = _complete(left[0], {"trouble": "Nicht abspielbar"} if in_time[0] else {})
		left.pop_front()


## What ffmpeg says about them. in_time[0] becomes false if it was stopped before it was through.
func _ask(paths: Array[String], in_time: Array) -> String:
	var how: PackedStringArray = ["-hide_banner", "-nostdin"]
	for path in paths:
		how.append_array(["-format_whitelist", NetPlayer.FORMATS, "-protocol_whitelist", "file", "-i", "file:" + path])
	var pipe := OS.execute_with_pipe(NetPlayer.program(), how, false)
	if pipe.is_empty():
		return ""
	var said := PackedByteArray([10])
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
	in_time[0] = false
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
			if key in ["title", "artist", "album"] and what != "" and not out.has(key):
				out[key] = what
			elif key in ["track", "disc"] and not out.has(key):
				out[key] = what.get_slice("/", 0).to_int()  # of 7/12
	if not sound:
		return {"trouble": "Nicht abspielbar"}
	return out


func _exit_tree() -> void:
	_leaving = true
	for haul in _hauls:
		haul.stop = true
		WorkerThreadPool.wait_for_task_completion(haul.task)
	_finish()
