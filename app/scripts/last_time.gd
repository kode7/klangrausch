class_name LastTime
extends Node
## What was on when the app was last used, so that it goes on with that. A file of the listener's own
## does not replace the station or the track: the headset plays no files and goes on with those.
## Of Audius only the number of the track is kept, see audius.gd, and the place only in long sets: a
## song begins anew.

const SECTION := "zuletzt"
const LONG := 1200.0  # seconds from which on a track counts as a set

var station := ""
var track := ""
var genre := ""  # where it came from, and where it goes on
var file := ""  # one of the listener's own, in the window
var place := 0.0  # in the file, or else in the track
var visual := ""
var asking := false

var _found := {}  # what Audius says about the track today
var _http := HTTPRequest.new()
var _clock := 0.0


func _ready() -> void:
	_http.timeout = 8.0
	add_child(_http)


func read(cfg: ConfigFile) -> void:
	var word := func(key: String) -> String: return str(cfg.get_value(SECTION, key, ""))
	var number := func(key: String, instead: float) -> float:
		var v: Variant = cfg.get_value(SECTION, key, instead)
		return float(v) if (v is float or v is int) and is_finite(v) else instead
	station = word.call("sender")
	track = word.call("titel")
	genre = word.call("genre")
	file = word.call("datei")
	visual = word.call("visual")
	place = maxf(number.call("stelle", 0.0), 0.0)


func forget_music() -> void:
	station = ""
	track = ""
	file = ""


func write(cfg: ConfigFile) -> void:
	for pair: Array in [["sender", station], ["titel", track], ["genre", genre], ["datei", file], ["stelle", place], ["visual", visual]]:
		cfg.set_value(SECTION, pair[0], pair[1])


## Looks at what is on now. True when it is worth saving: something else plays, or a minute has passed.
func note(radio: Radio, audius: Audius, shown: String, delta: float) -> bool:
	var before := [station, track, genre, file]
	if radio.current >= 0:
		station = Radio.STATIONS[radio.current][0]
		track = ""
		file = ""
		place = 0.0
	elif not audius.current.is_empty():
		station = ""
		track = audius.current.id
		file = ""
		place = _place_in(audius.current.seconds)
	elif Audio.own_current >= 0:
		file = Audio.own[Audio.own_current]
		place = _place_in(Audio.length())
	visual = shown
	_clock += delta
	if before == [station, track, genre, file] and _clock < 60.0:
		return false
	_clock = 0.0
	return true


func _place_in(seconds: float) -> float:
	var here := snappedf(Audio.where(), 1.0)
	return here if seconds >= LONG and here < seconds - 60.0 else 0.0


## Asks Audius about the track, for its name and length may not be kept.
func look_up() -> void:
	if track == "" or not Audius.available() or OS.has_environment("KR_AUDIUS"):
		return
	asking = true
	if _http.request(Audius.API + "?id=" + track.uri_encode() + "&" + Audius.APP) == OK:
		var answer: Array = await _http.request_completed
		if answer[1] == 200:
			for t in Audius.sift(JSON.parse_string(answer[3].get_string_from_utf8())):
				_found = t
	asking = false


## Where the track is in the list, which it joins if need be. -1 if it is gone.
func find_in(list: Array[Dictionary]) -> int:
	var at := list.find_custom(func(t: Dictionary) -> bool: return t.id == track)
	if at < 0 and _found.get("id") == track and track != "":
		list.push_front(_found)
		at = 0
	return at
