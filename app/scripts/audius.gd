class_name Audius
extends Node
## Music from Audius, an open network where artists publish whole tracks: charts by genre and
## search. Its API is free and needs no account. Its terms (audius.co/legal/api-terms) allow
## keeping content only while the app runs, so nothing here is ever written to disk.

signal changed  # the list, or why there is none

const API := "https://api.audius.co/v1/tracks/"
const APP := "app_name=Klangrausch"
const MANY := 60
const SHELVES: Array[Array] = [["Charts", ""], ["Techno", "Techno"], ["Trance", "Trance"],
	["Progressive", "Progressive House"], ["Deep House", "Deep House"], ["Drum & Bass", "Drum & Bass"],
	["Downtempo", "Downtempo"], ["Ambient", "Ambient"]]  # name, genre

const KEPT := -2  # the shelf with the tracks of the playlist

var shelf := -1  # -1: search results
var words := ""  # what is being searched for
var list: Array[Dictionary] = []  # id, title, artist, seconds
var note := ""  # shown when the list is empty
var current := {}  # the track being played, or empty

var _queue: Array[Dictionary] = []  # the list it was chosen from
var _at := 0
var _misses := 0
var _http := HTTPRequest.new()
var _ticket := 0
var _task := -1
var _kept := {}  # lists fetched since the start


static func available() -> bool:
	return NetPlayer.program() != ""


func _ready() -> void:
	_http.use_threads = true
	_http.timeout = 12.0
	add_child(_http)
	_http.request_completed.connect(func(result: int, code: int, _head: PackedStringArray, body: PackedByteArray) -> void:
		if result == HTTPRequest.RESULT_SUCCESS and code == 200:
			_parse(body)
		else:
			print("%s Audius: Ergebnis %d, Antwort %d" % [Time.get_time_string_from_system(), result, code])
			_say("Zu viele Anfragen, gleich nochmal versuchen" if code == 429 else "Audius ist gerade nicht erreichbar"))
	Audio.net.ended.connect(_on_ended)


## Fetches the charts the first time someone looks.
func wake() -> void:
	if list.is_empty() and note != "Lädt …":
		browse(maxi(shelf, 0))


func browse(i: int) -> void:
	shelf = i
	var genre: String = SHELVES[i][1]
	_ask("trending?time=month&limit=%d%s" % [MANY, "&genre=" + genre.uri_encode() if genre != "" else ""])


## The tracks with these numbers, in this order. What else there is to know about them is
## asked for each time, since only the numbers may be kept.
func browse_kept(ids: Array) -> void:
	shelf = KEPT
	if ids.is_empty():
		_ticket += 1
		_http.cancel_request()
		list = []
		_say("Noch leer: Das Plus neben einem Titel legt ihn hierher")
		return
	_ask("?" + "&".join(ids.map(func(id: String) -> String: return "id=" + id.uri_encode())))


func search() -> void:
	words = words.strip_edges()
	if words != "":
		shelf = -1
		_ask("search?limit=%d&query=%s" % [MANY, words.uri_encode()])


func _ask(what: String) -> void:
	_ticket += 1
	_http.cancel_request()
	if _kept.has(what):
		list = _kept[what]
		_say("")
		return
	list = []
	_say("Lädt …")
	_http.set_meta("what", what)
	if OS.has_environment("KR_AUDIUS"):  # test hook: a file with an answer
		_parse(FileAccess.get_file_as_bytes(OS.get_environment("KR_AUDIUS")))
	elif _http.request(API + what + "&" + APP) != OK:
		_say("Audius ist gerade nicht erreichbar")


func _say(what: String) -> void:
	note = what
	changed.emit()


## Half a megabyte of JSON would be a visible hitch in the headset, so a worker reads it.
func _parse(body: PackedByteArray) -> void:
	var ticket := _ticket
	var what: String = _http.get_meta("what")
	_tidy()
	_task = WorkerThreadPool.add_task(func() -> void:
		var found := sift(JSON.parse_string(body.get_string_from_utf8()))
		if what.begins_with("?"):  # they come in any order
			var ids := Array(what.trim_prefix("?").split("&")).map(func(s: String) -> String: return s.trim_prefix("id=").uri_decode())
			found = found.filter(func(t: Dictionary) -> bool: return t.id in ids)
			found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return ids.find(a.id) < ids.find(b.id))
		_show.call_deferred(ticket, what, found))


func _show(ticket: int, what: String, found: Array[Dictionary]) -> void:
	if not found.is_empty():
		_kept[what] = found
	if ticket == _ticket:
		list = found
		_say("Nichts gefunden" if found.is_empty() else "")


func _tidy() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## What can be played in full by anyone, with only what the menu needs to know.
static func sift(answer: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if answer is not Dictionary or answer.get("data") is not Array:
		return out
	for t: Variant in answer.data:
		if t is not Dictionary or t.get("id") is not String or t.get("user") is not Dictionary:
			continue
		var access: Variant = t.get("access")
		if t.get("is_streamable") == false or t.get("is_delete") == true or (access is Dictionary and access.get("stream") == false):
			continue
		var artist := _clean(str(t.user.get("name", "")))
		var title := _clean(str(t.get("title", "")))
		# Many write their name into the title as well.
		for dash: String in [" - ", " – ", " — "]:
			if title.to_lower().begins_with((artist + dash).to_lower()):
				title = title.substr(artist.length() + dash.length()).strip_edges()
		var seconds: Variant = t.get("duration")
		out.append({"id": t.id, "title": title if title != "" else "Ohne Titel", "artist": artist,
			"seconds": float(seconds) if seconds is float or seconds is int else 0.0})
	return out


## Without emojis and control characters, which the menu's typefaces lack.
static func _clean(s: String) -> String:
	var out := ""
	for ch in s:
		var u := ch.unicode_at(0)
		if u >= 32 and u < 0x1F000 and not (u >= 0x2190 and u < 0x2C00) and not (u >= 0xFE00 and u < 0xFE10) and u != 0x200D:
			out += ch
	return " ".join(out.split(" ", false))


static func clock(seconds: float) -> String:
	var s := roundi(seconds)
	return "%d:%02d:%02d" % [s / 3600, s / 60 % 60, s % 60] if s >= 3600 else "%d:%02d" % [s / 60, s % 60]


## `mixed`: whatever follows comes in random order.
func play(i: int, mixed := false) -> void:
	if i >= 0 and i < list.size():
		_queue = list.duplicate()
		_at = i
		if mixed:
			var first: Dictionary = _queue.pop_at(i)
			_queue.shuffle()
			_queue.push_front(first)
			_at = 0
		_misses = 0
		_start()


func step(by: int) -> void:
	if not _queue.is_empty():
		_at = posmod(_at + by, _queue.size())
		_start()


func toggle() -> void:
	if Audio.net.is_open():
		Audio.net.toggle()
	else:
		_misses = 0
		_start()


## Another source takes over.
func leave() -> void:
	current = {}
	Audio.net.close()


func _start() -> void:
	current = _queue[_at]
	if OS.has_environment("KR_AUDIUS"):
		return  # these tracks do not exist
	Audio.play_net(API + str(current.id).uri_encode() + "/stream?" + APP, current.seconds)


func _on_ended(well: bool) -> void:
	if current.is_empty():
		return
	_misses = 0 if well else _misses + 1
	if _misses < 3:  # otherwise Audius itself is the problem, and trying on would only pester it
		step(1)


## What to show next to the artist's name.
func title() -> String:
	return "Audius spielt gerade nicht" if _misses >= 3 else str(current.get("title", ""))


func _exit_tree() -> void:
	_tidy()
