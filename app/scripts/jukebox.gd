class_name Jukebox
extends Node
## What is heard: a station, a track from Audius, a file of one's own or the built-in one. Only one of them at a
## time, so whoever wants another asks here.

signal genre_chosen(name: String)

var radio := Radio.new()
var audius := Audius.new()
var last := LastTime.new()
var own: OwnMusic  # in the window
var playlists: Playlists
var picks := 0  # how often somebody chose music
var genre := 0  # the one last looked at on Audius
var heard := ""  # what plays, to notice the next track
var next_track := false  # it has come, and no visual for it yet
var _title := ""


func _init(lists: Playlists) -> void:
	playlists = lists


func _ready() -> void:
	add_child(radio)
	add_child(audius)
	add_child(last)
	Audio.track_changed.connect(func(t: String) -> void: _title = t)
	audius.changed.connect(_note_genre)


## `usual`: the genre chosen in the menu some time.
func read(cfg: ConfigFile, usual: String) -> void:
	last.read(cfg)
	genre = maxi(Playlists.genre(last.genre if last.track != "" and last.genre != "" else usual), 0)


## Whether somebody has chosen some.
func has_any() -> bool:
	return radio.current >= 0 or not audius.current.is_empty() or Audio.current >= 0 or Audio.own_current >= 0


## What the playlist wants to hear. Without a wish, or without a track, it is the genre chosen last.
func ask() -> void:
	var p := playlists.now
	audius.clear_view()  # filters are for looking, not for this
	if p.music == Playlists.TRACKS and not p.tracks.is_empty():
		audius.browse_kept(p.tracks)
	else:
		var wish := Playlists.genre(p.music)
		audius.browse(wish if wish >= 0 else genre)


## Plays what ask() wanted, once it is here. False if nothing came, true too if somebody
## was quicker and chose or looked for something else. `again`: first the track of last time.
func _play_asked(again := false) -> bool:
	var p := playlists.now
	var before := picks
	var shelf := audius.shelf
	var until := Time.get_ticks_msec() + 8000
	while (audius.note == "Lädt …" or (again and last.asking)) and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	if picks != before or audius.shelf != shelf or not is_same(p, playlists.now):
		return true
	var known := last.find_in(audius.list) if again else -1
	if audius.list.is_empty():
		return false
	var mixed: bool = p.shuffle or shelf != Audius.KEPT
	radio.leave()
	audius.play(known if known >= 0 else _any_song() if mixed else 0, mixed, last.place if known >= 0 and last.file == "" else 0.0)
	last.genre = Audius.SHELVES[shelf][0] if shelf >= 0 else ""
	heard = audius.current.id  # this one belongs to the visual that is on
	return true


## To begin with, no set of two hours, and in Trance or Techno nothing that has slipped in there from hip-hop.
func _any_song() -> int:
	var fast: bool = audius.shelf >= 0 and Audius.SHELVES[audius.shelf][0] in ["Trance", "Techno"]
	var fit := range(audius.list.size()).filter(func(i: int) -> bool:
		var t := audius.list[i]
		return t.seconds >= 150 and t.seconds <= 720 and (not fast or t.bpm >= 118.0))
	return randi() % audius.list.size() if fit.is_empty() else fit.pick_random()


## What was on last time. Without the net or ffmpeg the built-in track. While the opening runs it
## only loads.
func begin() -> void:
	if has_any() or own and Audio.play_own(Audio.own.find(last.file), last.place):
		return
	var station := Radio.STATIONS.find_custom(func(s: Array) -> bool: return s[0] == last.station)
	if station >= 0 and Radio.available():
		pick({"radio": station})
	elif not Audius.available() or not await _play_asked(true):
		if Audio.deck.held:
			await Audio.opening_over
		if not has_any():
			Audio.play_index(0)


func _note_genre() -> void:
	if audius.shelf >= 0 and audius.shelf != genre:
		genre = audius.shelf
		genre_chosen.emit(Audius.SHELVES[genre][0])


func begin_list() -> void:
	var p := playlists.now
	if p.music != Playlists.FREE and not (p.music == Playlists.TRACKS and p.tracks.is_empty()) and Audius.available():
		picks += 1  # whoever still waits for an earlier list gives up
		ask()
		await _play_asked()


func pick(what: Dictionary) -> void:
	picks += 1
	if what.has("audius"):
		radio.leave()
		audius.play(what.audius)
		last.genre = Audius.SHELVES[audius.shelf][0] if audius.shelf >= 0 else last.genre
	elif what.has("radio"):
		audius.leave()
		radio.play(what.radio)
	elif what.has("track"):
		audius.leave()
		radio.leave()
		Audio.play_index(what.track)
	elif what.has("own"):
		audius.leave()
		radio.leave()
		Audio.play_own(what.own)


func skip(by: int) -> void:
	if not audius.current.is_empty():
		audius.step(by)
	elif radio.current >= 0:
		radio.play(radio.current + by)
	else:
		Audio.next(by)


## Notices when another track begins.
func listen() -> void:
	var what := ""
	if not audius.current.is_empty():
		what = audius.current.id
	elif radio.current >= 0:
		what = "%d %s" % [radio.current, radio.song] if radio.song != "" and radio.playing() else ""
	elif Audio.current >= 0:
		what = Audio.tracks[Audio.current]
	elif Audio.own_current >= 0:
		what = Audio.own[Audio.own_current]
	if what != heard:
		next_track = heard != "" and what != ""
		heard = what


func toggle() -> void:
	if not audius.current.is_empty():
		audius.toggle()
	elif radio.current >= 0:
		if radio.playing():
			radio.stop()
		else:
			radio.play(radio.current)
	else:
		Audio.toggle()


## The headset was off for a while. A station is far ahead by now.
func go_on(anew: bool) -> void:
	if anew and radio.current >= 0:
		radio.play(radio.current)
	else:
		Audio.toggle()


## Tells the menu what is on.
func show_in(menu: Menu) -> void:
	menu.radio = radio.current
	menu.track = Audio.current
	if not audius.current.is_empty():
		menu.playing = Audio.net.sounding()
		menu.over = audius.current.artist
		menu.title = audius.title()
	elif radio.current >= 0:
		menu.playing = radio.playing()
		menu.over = (Radio.STATIONS[radio.current][0] as String).get_slice(" · ", 0) + ("" if menu.playing else "  ·  Pause")
		menu.title = radio.song if radio.song != "" else "Livestream"
	elif Audio.own_current >= 0 and own:
		var about := own.about(Audio.own[Audio.own_current])
		menu.playing = Audio.sounding()
		menu.over = about.artist
		menu.title = about.title
	else:
		menu.playing = Audio.sounding()
		menu.over = ""
		menu.title = _title if _title != "" else "Nichts ausgewählt"


## What there is to take along into the headset. Of Audius only numbers, more of it may not be kept.
func pack() -> Dictionary:
	var with := {"stelle": Audio.where()}
	if radio.current >= 0:
		with.sender = radio.current
	elif not audius.current.is_empty():
		with.titel = audius.coming()
	return with


## And what the window handed over.
func unpack(brought: Dictionary) -> void:
	if brought.has("sender"):
		radio.play(int(brought.sender))
		return
	var until := Time.get_ticks_msec() + 8000
	while audius.note == "Lädt …" and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	if has_any():
		return  # somebody was quicker
	if brought.has("titel") and not audius.list.is_empty():
		audius.play(0, false, brought.get("stelle", 0.0))
	else:
		begin()
