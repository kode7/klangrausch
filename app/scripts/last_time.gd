class_name LastTime
extends Node
## What was on when the app was last used, so that it goes on with that. Of Audius only the number
## of the track is kept, see audius.gd, and the place only in long sets: a song begins anew.

const SECTION := "zuletzt"
const LONG := 1200.0  # seconds from which on a track counts as a set
const LEAST := 0.1  # nobody should think the app is broken

var station := ""
var track := ""
var genre := ""  # where it came from, and where it goes on
var place := 0.0
var volume := 1.0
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
	visual = word.call("visual")
	place = maxf(number.call("stelle", 0.0), 0.0)
	volume = clampf(number.call("lautstaerke", 1.0), LEAST, 1.0)


func write(cfg: ConfigFile) -> void:
	for pair: Array in [["sender", station], ["titel", track], ["genre", genre], ["stelle", place], ["lautstaerke", volume], ["visual", visual]]:
		cfg.set_value(SECTION, pair[0], pair[1])


## Looks at what is on now. True when it is worth saving: something else plays, or a minute has passed.
func note(radio: Radio, audius: Audius, shown: String, delta: float) -> bool:
	var before := [station, track, genre, volume]
	if radio.current >= 0:
		station = Radio.STATIONS[radio.current][0]
		track = ""
		place = 0.0
	elif not audius.current.is_empty():
		station = ""
		track = audius.current.id
		var here := snappedf(Audio.where(), 1.0)
		place = here if audius.current.seconds >= LONG and here < audius.current.seconds - 60.0 else 0.0
	volume = maxf(Audio.volume, LEAST)
	visual = shown
	_clock += delta
	if before == [station, track, genre, volume] and _clock < 60.0:
		return false
	_clock = 0.0
	return true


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
