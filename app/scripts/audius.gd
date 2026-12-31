class_name Audius
extends Node
## Music from Audius, an open network where artists publish whole tracks: charts by genre and
## search. Its API is free and needs no account. Its terms (audius.co/legal/api-terms) allow
## keeping content only while the app runs, so nothing here is ever written to disk.

signal changed  # the list, or why there is none

const API := "https://api.audius.co/v1/tracks/"
const APP := "app_name=Klangrausch"
const PAGE := 100  # tracks in one answer
const PAGES := 3  # Audius tells no more of its charts
const SHELVES: Array[Array] = [["Charts", ""], ["Techno", "Techno"], ["Trance", "Trance"],
	["Psytrance", "Trance", "psytrance"], ["Progressive", "Progressive House"], ["Deep House", "Deep House"], ["Drum & Bass", "Drum & Bass"],
	["Downtempo", "Downtempo"], ["Ambient", "Ambient"],
	["Klassik", "Classical"], ["Jazz", "Jazz"]]  # name, genre, and the word to look for in it where Audius has no such genre

const WAITS: Array[float] = [4.0, 8.0, 15.0, 30.0]  # seconds until a lost connection is tried again
const KEPT := -2  # the shelf with the tracks of the playlist
const SPANS: Array[Array] = [["Woche", "week"], ["Monat", "month"], ["Immer", "allTime"]]
# What a list can be narrowed down to: from, up to. There are no ratings at Audius, only hearts.
const SIEVES := {
	"seconds": ["Länge", [["Alle", 0.0, INF], ["Bis 10 Minuten", 1.0, 600.0], ["Sets ab 20 Minuten", 1200.0, INF]]],
	"bpm": ["Tempo", [["Alle", 0.0, INF], ["Bis 100", 1.0, 100.0], ["100 bis 125", 100.0, 125.0], ["125 bis 140", 125.0, 140.0], ["Ab 140", 140.0, INF]]],
	"plays": ["Gehört", [["Alle", 0.0, INF], ["Ab 1.000", 1000.0, INF], ["Ab 10.000", 10000.0, INF], ["Ab 50.000", 50000.0, INF]]],
	"hearts": ["Herzen", [["Alle", 0.0, INF], ["Ab 50", 50.0, INF], ["Ab 200", 200.0, INF], ["Ab 500", 500.0, INF]]],
	"comments": ["Kommentare", [["Alle", 0.0, INF], ["Mit Kommentar", 1.0, INF], ["Ab 5", 5.0, INF], ["Ab 20", 20.0, INF]]],
}

var shelf := -1  # -1: search results
var words := ""  # what is being searched for
var all: Array[Dictionary] = []  # id, title, artist, seconds, plays, hearts, comments, bpm, date
var list: Array[Dictionary] = []  # those that pass the sieve, in the order asked for
var span := "month"  # of the charts
var order := ""  # what it is sorted by, empty: as Audius ranks them
var upwards := false
var sieve := {}  # the choice in SIEVES, where it is not all
var more := false  # Audius has further ones
var loading := false
var asked := 0  # counts the questions: another number, another list
var note := ""  # shown when the list is empty
var current := {}  # the track being played, or empty

var _queue: Array[Dictionary] = []  # the list it was chosen from
var _at := 0
var _misses := 0  # tracks in a row that cannot be had
var _tries := 0  # in vain, since something was heard last
var _blame := false  # Audius has just answered, so if the track fails now, it is the track
var _wait := 0.0  # seconds until the next one
var _http := HTTPRequest.new()
var _probe := HTTPRequest.new()  # finds out whether Audius answers at all
var _ticket := 0
var _what := ""  # the last question, for its further pages
var _pages := 0  # that have come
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
			_failed("Zu viele Anfragen, gleich nochmal versuchen" if code == 429 else "Audius ist gerade nicht erreichbar"))
	_probe.use_threads = true
	_probe.timeout = 10.0
	add_child(_probe)
	_probe.request_completed.connect(_on_answer)
	Audio.deck.ended.connect(_on_ended)
	Audio.deck.soon.connect(func() -> void:
		if not current.is_empty():
			var t := _queue[_after()]
			Audio.prepare(_address(t), t.seconds))
	Audio.deck.moved_on.connect(func() -> void:
		if not current.is_empty():
			_at = _after()
			current = _queue[_at])


## Fetches the charts the first time someone looks.
func wake() -> void:
	if all.is_empty() and note != "Lädt …":
		browse(maxi(shelf, 0))


func browse(i: int) -> void:
	shelf = i
	var genre: String = SHELVES[i][1]
	var narrower := "&genre=" + genre.uri_encode() if genre != "" else ""
	_ask("trending?time=" + span + narrower if has_span() else "search?query=" + SHELVES[i][2] + narrower + "&sort_method=popular")


## The charts are made for a week, a month or ever. What is searched for is not.
func has_span() -> bool:
	return shelf >= 0 and SHELVES[shelf].size() == 2


## The tracks with these numbers, in this order. What else there is to know about them is
## asked for each time, since only the numbers may be kept.
func browse_kept(ids: Array) -> void:
	shelf = KEPT
	if ids.is_empty():
		_ticket += 1
		_http.cancel_request()
		asked += 1
		loading = false
		more = false
		all = []
		list = []
		_say("Noch leer: Das Plus neben einem Titel legt ihn hierher")
		return
	_ask("?" + "&".join(ids.map(func(id: String) -> String: return "id=" + id.uri_encode())))


func search() -> void:
	words = words.strip_edges()
	if words != "":
		shelf = -1
		_ask("search?query=%s&sort_method=%s" % [words.uri_encode(),
			"popular" if order in ["plays", "hearts", "comments"] else "recent" if order == "date" else "relevant"])


## Sorts by a column. The same once more turns it round, and a third time brings back the order
## of Audius.
func sort_by(what: String) -> void:
	var first := what in ["title", "seconds"]  # upwards comes first
	if order != what:
		order = what
		upwards = first
	elif upwards == first:
		upwards = not first
	else:
		order = ""
	if shelf == -1 and words != "":
		search()  # Audius then looks for others
	else:
		_sift_again()


func narrow(what: String, choice: int) -> void:
	if choice == 0:
		sieve.erase(what)
	else:
		sieve[what] = choice
	_sift_again()


## Everything again, in the order of Audius.
func clear_view() -> void:
	sieve.clear()
	order = ""
	span = "month"


func set_span(which: String) -> void:
	span = which
	if shelf >= 0:
		browse(shelf)


## The next hundred. The list asks for it near its end, and so does whoever sorts or narrows down,
## since that means little for the first hundred alone.
func further() -> void:
	if more and not loading:
		_request(_what, _pages * PAGE)


func _sift_again() -> void:
	_view()
	_say(_why_empty())


func _why_empty() -> String:
	if not list.is_empty():
		return ""
	if loading and (all.is_empty() or more):
		return "Lädt …"
	return "Nichts gefunden" if all.is_empty() else "Kein Titel passt zu den Filtern"


func _view() -> void:
	list = all.filter(func(t: Dictionary) -> bool:
		return sieve.keys().all(func(what: String) -> bool:
			var choice: Array = SIEVES[what][1][sieve[what]]
			return t[what] >= choice[1] and t[what] <= choice[2]))
	if order != "":
		var rank := {}  # sorting is not stable by itself
		for i in all.size():
			rank[all[i].id] = i
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var x: Variant = a[order]
			var y: Variant = b[order]
			if x is String:
				x = x.to_lower()
				y = y.to_lower()
			if x == y:
				return rank[a.id] < rank[b.id]
			return x < y if upwards else x > y)
	if order != "" or not sieve.is_empty():
		further()


func _ask(what: String) -> void:
	_ticket += 1
	asked += 1
	_http.cancel_request()
	_what = what
	loading = false
	more = false
	all = []
	_pages = 0
	if _kept.has(what):
		all = _kept[what].all
		more = _kept[what].more
		_pages = _kept[what].pages
	else:
		_request(what, 0)
	_sift_again()


func _request(what: String, from: int) -> void:
	loading = true
	_http.set_meta("what", what)
	if OS.has_environment("KR_AUDIUS"):  # test hook: a file with an answer
		_parse(FileAccess.get_file_as_bytes(OS.get_environment("KR_AUDIUS")))
		return
	var pages := "" if what.begins_with("?") else "&limit=%d&offset=%d" % [PAGE, from]
	if _http.request(API + what + pages + "&" + APP) != OK:
		_failed("Audius ist gerade nicht erreichbar")


## What is there already stays.
func _failed(why: String) -> void:
	loading = false
	more = false
	_say(why if all.is_empty() else _why_empty())


func _say(what: String) -> void:
	note = what
	changed.emit()


## Half a megabyte of JSON would be a visible hitch in the headset, so a worker reads it.
func _parse(body: PackedByteArray) -> void:
	var ticket := _ticket
	var what: String = _http.get_meta("what")
	_tidy()
	_task = WorkerThreadPool.add_task(func() -> void:
		var answer: Variant = JSON.parse_string(body.get_string_from_utf8())
		var full: bool = answer is Dictionary and answer.get("data") is Array and answer.data.size() >= PAGE
		var found := sift(answer)
		if what.begins_with("?"):  # they come in any order
			var ids := Array(what.trim_prefix("?").split("&")).map(func(s: String) -> String: return s.trim_prefix("id=").uri_decode())
			found = found.filter(func(t: Dictionary) -> bool: return t.id in ids)
			found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return ids.find(a.id) < ids.find(b.id))
		_show.call_deferred(ticket, what, found, full and not what.begins_with("?")))


func _show(ticket: int, what: String, found: Array[Dictionary], full: bool) -> void:
	if ticket != _ticket:
		return
	loading = false
	var known := {}
	for t in all:
		known[t.id] = true
	all = all + found.filter(func(t: Dictionary) -> bool: return not known.has(t.id))  # `all` may lie in _kept
	_pages += 1
	more = full and _pages < PAGES
	if not all.is_empty():
		_kept[what] = {"all": all, "more": more, "pages": _pages}
	_sift_again()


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
		var number := func(key: String) -> float: return float(t[key]) if t.get(key) is float or t.get(key) is int else 0.0
		var date: Variant = t.get("release_date")
		out.append({"id": t.id, "title": title if title != "" else "Ohne Titel", "artist": artist, "seconds": number.call("duration"),
			"plays": number.call("play_count"), "hearts": number.call("favorite_count"), "comments": number.call("comment_count"),
			"bpm": number.call("bpm"), "date": date.left(10) if date is String else ""})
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


## `mixed`: whatever follows comes in random order. `at`: where in it to begin.
func play(i: int, mixed := false, at := 0.0) -> void:
	if i >= 0 and i < list.size():
		_queue = list.duplicate()
		_at = i
		if mixed:
			var first: Dictionary = _queue.pop_at(i)
			_queue.shuffle()
			_queue.push_front(first)
			_at = 0
		_anew(at)


func step(by: int) -> void:
	if not _queue.is_empty():
		_at = posmod(_at + by, _queue.size())
		_anew()


## The numbers of the track being played and of those that come after it, as many as Audius tells about at once.
func coming() -> Array:
	return _queue.slice(_at, _at + 100).map(func(t: Dictionary) -> String: return t.id)


func toggle() -> void:
	if Audio.net.is_open():
		Audio.toggle()
	else:
		_wait = 0.0
		_start(Audio.where() if Audio.seeking() else 0.0)


## Another source takes over. It also ends what is playing.
func leave() -> void:
	current = {}
	_wait = 0.0


func _anew(at := 0.0) -> void:
	_misses = 0
	_tries = 0
	_blame = false
	_wait = 0.0
	_probe.cancel_request()
	_start(at)


func _start(at := 0.0) -> void:
	current = _queue[_at]
	if OS.has_environment("KR_AUDIUS"):
		return  # these tracks do not exist
	Audio.play_net(_address(current), current.seconds, at)


func _address(t: Dictionary) -> String:
	return _about(t) + "/stream?" + APP


func _about(t: Dictionary) -> String:
	return API + str(t.id).uri_encode()


## The place in the queue of the next one that can be had, as far as anyone knows.
func _after() -> int:
	var i := _at
	for n in _queue.size():
		i = posmod(i + 1, _queue.size())
		if not Audio.deck.is_refused(_address(_queue[i])):
			break
	return i


func _go_on() -> void:
	_at = _after()
	_start()


## The next track only if this one is over or cannot be had. If the connection is gone, that is
## no reason to give the track up: it goes on where it broke off.
func _on_ended(how: int) -> void:
	if current.is_empty():
		return
	if how == NetPlayer.WHOLE:
		_go_on()
	elif (_blame or how == NetPlayer.REFUSED) and _misses < 2:
		_misses += 1
		_go_on()
	else:
		_try_later()


func _try_later() -> void:
	_wait = WAITS[mini(_tries, WAITS.size() - 1)]
	_tries += 1


func _process(delta: float) -> void:
	if not Audio.seeking() and Audio.net.sounding():
		_misses = 0
		_tries = 0
		_blame = false
	if _wait <= 0.0 or Audio.net.is_open() and not Audio.net.sounding():  # a pause is a pause
		return
	_wait -= delta
	if _wait <= 0.0 and _probe.request(_about(current) + "?" + APP) != OK:
		_try_later()


func _on_answer(result: int, code: int, _head: PackedStringArray, _body: PackedByteArray) -> void:
	if current.is_empty() or _tries == 0:
		return  # somebody has chosen something else meanwhile
	_blame = result == HTTPRequest.RESULT_SUCCESS and code < 500 and code != 429
	if not _blame:
		_try_later()
	elif _misses < 2:
		_start(Audio.where())
	else:
		_go_on()


## What to show next to the artist's name.
func title() -> String:
	return "Verbindung verloren, neuer Versuch …" if _tries > 0 else str(current.get("title", ""))


func _exit_tree() -> void:
	_tidy()
