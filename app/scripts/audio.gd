extends Node
## Plays local music and turns whichever source is active into shader inputs.
## Music from the net arrives long before it is heard, and is written down in the meantime
## (score.gd). Drums then land exactly, and the visuals know of a drop before it falls.
## Sources: LOCAL (the bus "Music": files, Audius, radio) and SYNTH (screenshots).

signal track_changed(title: String)
signal opening_over  # time for the first music
signal own_failed(path: String)  # is no music after all, the next one follows

enum Source { LOCAL, SYNTH }
const BANDS := 64
const WAVE := 128
const PHRASE := 32  # beats; dance music builds everything from blocks of that length
const MIN_HZ := 35.0
const MAX_HZ := 14000.0
const LAG := 0.03  # seconds until a stroke shows in the spectrum
const EXTENSIONS := ["mp3", "ogg", "wav"]
const MORE := ["flac", "m4a", "aac", "opus", "oga"]  # with ffmpeg
const SKIP := 0.3  # seconds in which a file makes way for something else
const OPEN := 0.48  # of the mix rate: nothing is taken away. From half of it on the filter howls.
const UNDER := 380.0  # hertz: what is left under water
const GLIDE := 9.0  # octaves per second at most, so that nothing clicks

var source := Source.LOCAL
var tracks: Array[String] = []
var current := -1
var player := AudioStreamPlayer.new()
var deck := Deck.new()  # everything that comes through ffmpeg, on the same bus
var net: NetPlayer:  # the one that is heard
	get: return deck.net

var bands := PackedFloat32Array()
var wave := PackedFloat32Array()
var bass := 0.0
var mid := 0.0
var treb := 0.0
var energy := 0.0
var beat := 0.0
var beat_count := 0
var phase := 0.0
static var _told := {}
var clock: BeatClock  # of what is being heard
var score: Score
# Strokes: 1 when struck hard, gone within a few tenths of a second. For motion, not for light.
var kick := 0.0
var snare := 0.0
var hat := 0.0
# What lasts for seconds, all 0..1
var pad := 0.0  # a pad has just set in
var tension := 0.0  # rises while a drop is coming, only with music that is known ahead
var drop := 0.0  # 1 when everything breaks loose, gone after some seconds
var wide := 0.5  # tight and dry .. open and spacious
var bright := 0.5  # dark .. bright
var surge := 1.0  # speed factor: races on the beat, rests before the next; averages 1
var _opening := false
var offset := 0.0  # seconds the listener wants the visuals earlier
var latency := 0.0  # seconds from the mixer to the ear, as far as the system knows
var part := 0  # counts the sections of the track: goes up where the music turns a page
var own: Array[String] = []  # files the listener has chosen
var own_current: int:  # which of them is playing, or -1
	get: return _own
var own_line := OwnLine.new()  # how they follow one another
var frozen := false:  # nothing the visuals see moves on, and later it goes on from there
	set(on):
		frozen = on
		_capture.clear_buffer()
# What is heard. It is measured before that, so the visuals dance on when it is quiet or silent.
var volume := 1.0:
	set(v):
		volume = clampf(sane(v, 1.0, "volume"), 0.0, 1.0)
		_set_loudness()
var veil := 0.0:  # 1: as if under water, for the ears alone; hands may press the music together
	set(v): veil = clampf(sane(v, 0.0, "veil"), 0.0, 1.0)
var muted := false:
	set(on):
		muted = on
		_set_loudness()
var _curtain := 1.0  # see fade()
var _pulling: Tween
var _gate := AudioEffectAmplify.new()  # turns smoothly by itself, unlike the volume of a bus
var _water := AudioEffectLowPassFilter.new()
var _level := Level.new()  # of `player`
var _measured := 0  # tenths of a second of its score that went into that
var _going: Tween  # `player` makes way
var _own_score := Score.new()  # of `player`; what comes through ffmpeg brings its own
var _own_clock := BeatClock.new()
var _own := -1  # which of our own files is playing
var _ticks := 0
var texture: ImageTexture
var history: ImageTexture

var _spectrum: AudioEffectSpectrumAnalyzerInstance
var _capture: AudioEffectCapture
var _asked := INF  # seconds since the system was asked for the latency
var _recent := PackedVector2Array()  # samples that were mixed last
var _unread := PackedVector2Array()  # of a file, still to be written down
var _spectra: Array[Array] = []  # when, and the bands: those that are not heard yet
var _now := 0.0
var _low_slow := 0.0
var _rise_avg := 0.02
var _cooldown := 0.0
var _hist_clock := 0.0
var _hist_data := PackedByteArray()
var _data := PackedByteArray()
var _slow_bands := PackedFloat32Array()
var calm := 0.0  # slow bass
var _synth_gap := 60.0 / (float(OS.get_environment("KR_BPM")) if OS.has_environment("KR_BPM") else 120.0)
var _synth_t := 0.0
var _fed := 0.0  # seconds that went through the bus since the track began
var _seen := 0.0  # strokes up to here have been shown
var _pad_goal := 0.0
var _usual := Vector3(0.5, 0.5, -20.0)  # width, brightness and loudness of this track so far
var _judged := 0.0  # seconds it was listened to for that
var _page := NAN  # the beat that phrases are counted from
var _phrases := 0  # since then
var _turned := 0.0  # seconds since `part` went up
var _groups := [[0, 7, 0.05, 0.0, 0.02, 0.0], [30, 46, 0.03, 0.0, 0.02, 0.0], [54, 64, 0.02, 0.0, 0.02, 0.0]]  # bands, least rise, slow, usual rise, rest


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	bands.resize(BANDS)
	wave.resize(WAVE)
	_data.resize(WAVE * 4)
	_slow_bands.resize(BANDS)
	_hist_data.resize(BANDS * 128)
	score = _own_score
	clock = _own_clock
	AudioServer.add_bus()
	var bus := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus, "Music")
	var limit := AudioEffectHardLimiter.new()  # for what is raised, and where two tracks meet
	limit.ceiling_db = -0.5
	AudioServer.add_bus_effect(bus, limit)
	var analyzer := AudioEffectSpectrumAnalyzer.new()
	analyzer.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_2048
	analyzer.buffer_length = 0.1
	AudioServer.add_bus_effect(bus, analyzer)
	_capture = AudioEffectCapture.new()
	AudioServer.add_bus_effect(bus, _capture)
	# From here on it is for the ears alone.
	_water.cutoff_hz = OPEN * AudioServer.get_mix_rate()
	_water.resonance = 0.5
	_water.db = AudioEffectFilter.FILTER_12DB
	AudioServer.add_bus_effect(bus, _water)
	AudioServer.add_bus_effect(bus, _gate)
	_spectrum = AudioServer.get_bus_effect_instance(bus, 1)  # last, since every new effect replaces them all
	player.bus = "Music"
	add_child(player)
	player.finished.connect(func() -> void:
		if _opening:
			end_opening()
		elif _own >= 0:
			_go_on()
		else:
			next(1))
	add_child(deck)
	deck.begun.connect(func(same: bool) -> void:
		_make_way(SKIP)
		_begin(net.position(), net, same))
	deck.soon.connect(func() -> void:
		var i := _after(1, true) if _own >= 0 else -1
		if i >= 0:
			prepare(own[i], 0.0))
	deck.moved_on.connect(func() -> void:
		if _own >= 0:
			_own = own.find(net.url)
			track_changed.emit(title_of(own[_own])))
	deck.ended.connect(func(how: int) -> void:
		if _own < 0:
			return
		if how != NetPlayer.WHOLE and FileAccess.file_exists(own[_own]):
			track_changed.emit("Nicht lesbar: " + title_of(own[_own]))
			own_failed.emit(own[_own])
		_go_on())
	texture = ImageTexture.create_from_image(
		Image.create_from_data(WAVE, 4, false, Image.FORMAT_R8, _data))
	history = ImageTexture.create_from_image(
		Image.create_from_data(BANDS, 128, false, Image.FORMAT_R8, _hist_data))


func music_dir() -> String:
	if OS.get_name() == "Android":
		return "/sdcard/Music"
	return OS.get_system_dir(OS.SYSTEM_DIR_MUSIC)


func scan() -> void:
	var playing := tracks[current] if current >= 0 and current < tracks.size() else ""
	tracks = ["res://demo/klangrausch_demo.mp3"]
	if NetPlayer.program() == "":  # with ffmpeg there are radio and Audius instead
		_scan_dir(music_dir(), 0, tracks)
	current = tracks.find(playing)


func _scan_dir(path: String, depth: int, into: Array[String]) -> void:
	var dir := DirAccess.open(path)
	if dir == null or depth > 4:
		return
	var files := Array(dir.get_files())
	files.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	for f: String in files:
		if _plays(f):
			into.append(path.path_join(f))
	for d in dir.get_directories():
		if not d.begins_with(".") and not d.ends_with("library"):
			_scan_dir(path.path_join(d), depth + 1, into)


static func _plays(path: String) -> bool:
	var kind := path.get_extension().to_lower()
	return not path.get_file().begins_with(".") and (kind in EXTENSIONS or kind in MORE and NetPlayer.program() != "")


static func title_of(path: String) -> String:
	if path.begins_with("res://"):
		return "Eingebautes Stück"
	return path.get_file().get_basename()


func play_index(i: int) -> bool:
	return i >= 0 and i < tracks.size() and _play_file(tracks[i], i)


func _play_file(path: String, i: int) -> bool:
	var stream: AudioStream
	if path.begins_with("res://"):
		stream = load(path)
	else:
		match path.get_extension().to_lower():
			"mp3": stream = AudioStreamMP3.load_from_file(path)
			"ogg": stream = AudioStreamOggVorbis.load_from_file(path)
			"wav": stream = AudioStreamWAV.load_from_file(path)
	if stream == null:
		track_changed.emit("Nicht lesbar: " + title_of(path))
		return false
	source = Source.LOCAL
	deck.close()
	_own = own.find(path) if i < 0 else -1
	current = i
	_play_here(stream)
	track_changed.emit(title_of(path))
	return true


func _play_here(stream: AudioStream) -> void:
	if _going:
		_going.kill()
	_level = Level.new()
	_measured = 0
	_own_score.begin()
	_own_clock.reset()
	_begin(0.0)
	player.stream = stream
	player.stream_paused = false
	player.play()


## The file being played goes, softly.
func _make_way(seconds: float) -> void:
	if not player.playing or player.stream_paused:
		player.stop()
	elif not (_going and _going.is_running()):
		_going = create_tween()
		_going.tween_property(player, "volume_db", -60.0, seconds)
		_going.tween_callback(player.stop)


## The opening's own sound. What is chosen meanwhile loads, and is heard when the opening is over.
func play_opening(stream: AudioStream) -> void:
	_opening = true
	deck.held = true
	source = Source.LOCAL
	current = -1
	_own = -1
	_play_here(stream)


## Whether music of our own is playing, from a file or from the net.
func sounding() -> bool:
	return net.sounding() or (player.playing and not player.stream_paused)


## A track from the net, `at` a place in it. It counts as local music, only that it is still
## arriving. What was heard before goes on until it is here.
func play_net(url: String, seconds: float, at := 0.0) -> void:
	_own = -1
	_fetch(url, seconds, at)


func _fetch(url: String, seconds: float, at := 0.0) -> void:
	source = Source.LOCAL
	current = -1
	deck.play(url, seconds, at, player.playing and not player.stream_paused)


## What is to follow the track from the net or the file that is playing. Deck.soon asks for it.
func prepare(url: String, seconds: float) -> void:
	deck.prepare(url, seconds)


func _set_loudness() -> void:
	var bus := AudioServer.get_bus_index("Music")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, linear_to_db(0.0 if muted else volume * volume))


## Lets the music go or come back within so many seconds, whatever `volume` says: 0 silent, 1 as it was.
func fade(to: float, seconds: float) -> void:
	if _pulling:
		_pulling.kill()
	_pulling = create_tween()
	_pulling.tween_method(func(v: float) -> void:
		_curtain = v
		_gate.volume_db = maxf(linear_to_db(v * v), -80.0), _curtain, clampf(to, 0.0, 1.0), maxf(seconds, 0.0))


## Seconds of the track that have been heard, or the place that has been asked for.
func where() -> float:
	if deck.asked:
		return deck.place
	return net.position() if net.is_open() else player.get_playback_position()


## Seconds the track lasts, 0 for a station or while nothing plays.
func length() -> float:
	var long := deck.length() if net.is_open() or deck.asked else (player.stream.get_length() if player.stream and player.playing else 0.0)
	return long if is_finite(long) else 0.0


## Whether what has been chosen cannot be heard yet: a track, a jump, or a connection that broke.
func seeking() -> bool:
	return deck.seeking()


## Jumps to this second of the track. Stations cannot. Until the sound from there is here, what
## was heard before goes on.
func seek(to: float) -> void:
	if length() <= 0.0:
		return
	to = clampf(to, 0.0, maxf(length() - 1.0, 0.0))
	if net.is_open() or deck.asked:
		deck.jump(to)
	else:
		player.seek(to)
		_own_score.begin(to)
		_own_clock.reset()
		_begin(to, null, true)


## Takes files along, and whole folders. Returns the place of the first one in `own`, -1 if none can be played.
func add_own(paths: PackedStringArray) -> int:
	var found: Array[String] = []
	for p in paths:
		if OS.get_name() == "Windows":  # so that the same file is known by the same name
			p = p.replace("\\", "/")
		if DirAccess.dir_exists_absolute(p):
			_scan_dir(p, 1, found)
		elif _plays(p):
			found.append(p)
	var known := {}
	for p in own:
		known[p] = true
	for p in found:
		if not known.has(p):
			known[p] = true
			own.append(p)
	lay_own(own)
	return own.find(found[0]) if not found.is_empty() else -1


## The same files, in the order in which they are to be heard.
func lay_own(line: Array[String]) -> void:
	if not own_line.is_laid(line):
		own_line.lay(line, own[_own] if _own >= 0 else "")
		deck.settle()


## Takes one out of the list. If it was playing the next one follows, and the very last plays to its end.
func drop_own(i: int) -> void:
	deck.settle()
	var was := i == _own
	var goes_on := "" if _own < 0 else own_line.step(own[i], 1, _playable) if was else own[_own]
	var line := own_line.without(own[i])
	own.remove_at(i)
	_own = own.find(goes_on)
	lay_own(line)
	if was and _own >= 0:
		if sounding():
			play_own(_own)
		else:  # in a pause it stays quiet
			deck.close()
			player.stop()
			player.stream_paused = false


## What is playing still plays to its end.
func clear_own() -> void:
	deck.settle()
	own.clear()
	_own = -1
	lay_own(own)


## False if none can be played. One that is no longer there is passed over without a word.
func play_own(i: int, at := 0.0) -> bool:
	if i < 0 or i >= own.size():
		return false
	own_line.choose(own[i], own[_own] if _own >= 0 else "")
	_own = i
	if not FileAccess.file_exists(own[i]):
		_own = _after(1)
		at = 0.0
		if _own < 0:
			return false
	var path := own[_own]
	if NetPlayer.program() != "":
		_fetch(path, 0.0, at)
		track_changed.emit(title_of(path))
		return true
	if _play_file(path, -1):
		if at > 0.0:
			seek(at)
		return true
	deck.refused[path] = true
	own_failed.emit(path)
	return play_own(_after(1))


func _playable(path: String) -> bool:
	return not deck.is_refused(path) and FileAccess.file_exists(path)


## The next one of our own files that can be played, or the one before. -1 if there is none.
func _after(step: int, by_itself := false) -> int:
	return own.find(own_line.step(own[_own], step, _playable, by_itself))


## One of them is over.
func _go_on() -> void:
	var i := _after(1, true)
	if i >= 0:
		_own = i
		play_own(i)


func end_opening() -> void:
	if _opening:
		_opening = false
		deck.held = false
		player.stop()
		opening_over.emit()


func next(step: int) -> void:
	if _own >= 0:
		var i := _after(step)
		if i >= 0:
			_own = i
			play_own(i)
	elif not tracks.is_empty():
		play_index(posmod(current + step, tracks.size()))


func toggle() -> void:
	if net.is_open():
		deck.toggle()
	elif player.playing or player.stream_paused:
		player.stream_paused = not player.stream_paused
	elif not play_own(_own):
		play_index(maxi(current, 0))


func _exit_tree() -> void:
	_own_clock.finish()
	_own_score.finish()


## Another track, or another place in the `same` one. With one from the net comes what it knows of the music ahead.
func _begin(at: float, with: NetPlayer = null, same := false) -> void:
	var beats := clock.position  # the visuals count along
	score = with.score if with else _own_score
	clock = with.clock if with else _own_clock
	clock.position = beats
	clock.time = at
	_fed = at
	_unread.clear()
	_seen = at
	_page = NAN
	if not same:
		_judged = 0.0


## What concerns the ear, once a frame.
func _tend(delta: float) -> void:
	if player.playing and not _opening and not net.is_open():
		for i in range(maxi(_measured, score.first_mood), score.first_mood + score.moods.size()):
			_level.note(score.start + i * 0.1, score.moods[i - score.first_mood].z + 6.0)  # about what EBU R 128 says
			_measured = i + 1
		_level.follow(delta, _fed)
	if not _going or not _going.is_running():
		player.volume_db = 0.0 if _opening else _level.gain
	var open := OPEN * AudioServer.get_mix_rate()  # another headset, another rate
	var octaves := log(open / UNDER) / log(2.0) * veil
	var now := maxf(log(open / _water.cutoff_hz) / log(2.0), 0.0)
	var step := absf(octaves - now) * (1.0 - exp(-delta * 9.0)) + delta * 0.2
	_water.cutoff_hz = open * pow(2.0, -move_toward(now, octaves, minf(step, minf(delta, 0.02) * GLIDE)))


## Sums that run on forever would keep a single broken number (NaN) forever, and everything
## drawn from them turns black. Sound from other programs can contain such numbers.
## Returns `v`, or `instead` when `v` is broken.
static func sane(v: float, instead: float, what: String) -> float:
	if is_finite(v):
		return v
	if not _told.has(what):
		_told[what] = true
		print("%s UNGÜLTIGER WERT in %s, ersetzt" % [Time.get_time_string_from_system(), what])
	return instead


## Seconds of the track that reach the ear just now. The mixer works in blocks and ahead of time.
func _heard() -> float:
	return (net.position() if net.is_open() else _fed) + AudioServer.get_time_since_last_mix() - latency


func _process(delta: float) -> void:
	_tend(delta)
	if frozen:
		return
	_asked += delta
	if _asked > 1.0:  # not every time, some systems take long to answer
		_asked = 0.0
		latency = clampf(sane(AudioServer.get_output_latency(), 0.0, "latency"), 0.0, 0.5)
	var target := PackedFloat32Array()
	target.resize(BANDS)
	match source:
		Source.LOCAL:
			_read_local(target)
			target = _when_heard(target, delta)
		Source.SYNTH: _read_synth(target, delta)
	energy = sane(energy, 0.0, "energy")
	calm = sane(calm, 0.0, "calm")
	phase = sane(phase, 0.0, "phase")
	_low_slow = sane(_low_slow, 0.0, "low_slow")
	_rise_avg = sane(_rise_avg, 0.0, "rise_avg")
	var up := 1.0 - exp(-delta * 45.0)
	var down := 1.0 - exp(-delta * 9.0)
	var sums := [0.0, 0.0, 0.0]
	for i in BANDS:
		target[i] = sane(target[i], 0.0, "target")
		bands[i] = sane(bands[i], 0.0, "bands")
		_slow_bands[i] = sane(_slow_bands[i], 0.0, "slow_bands")
		bands[i] += (target[i] - bands[i]) * (up if target[i] > bands[i] else down)
		sums[0 if i < 14 else (1 if i < 40 else 2)] += bands[i]
	bass = sums[0] / 14.0
	var ease := 1.0 - exp(-delta / 0.7)
	for i in BANDS:
		_slow_bands[i] += (bands[i] - _slow_bands[i]) * ease
	calm = lerpf(calm, bass, ease)
	mid = sums[1] / 26.0
	treb = sums[2] / 24.0
	energy = lerpf(energy, bass * 0.45 + mid * 0.35 + treb * 0.2, 1.0 - exp(-delta * 4.0))
	# A beat is a sudden rise in the kick range, so loud sustained bass cannot mask it.
	var low := 0.0
	for i in 7:
		low += target[i] * target[i] / 7.0
	var rise := maxf(low - _low_slow, 0.0)
	_cooldown -= delta
	_count(delta)
	_look_ahead(delta, target)
	_turn_pages(delta)
	beat *= exp(-delta * 4.5)
	var due := rise > maxf(0.05, _rise_avg * 1.6)
	if clock.confidence > 0.35:  # counting along beats waiting for the kick
		due = floori(clock.position) != _ticks
	_ticks = floori(clock.position)
	if due and _cooldown <= 0.0:
		beat = 1.0
		beat_count += 1
		_cooldown = 0.26
	_low_slow = lerpf(_low_slow, low, 1.0 - exp(-delta * 10.0))
	_rise_avg = lerpf(_rise_avg, rise, 1.0 - exp(-delta * 1.5))
	# Integrated speed: louder music runs faster without ever jumping.
	phase = fmod(phase + delta * (0.25 + energy * 1.6) * surge, 3600.0)
	_publish(delta)


func _count(delta: float) -> void:
	if source == Source.SYNTH:
		clock.position = _synth_t / _synth_gap
		clock.period = _synth_gap
		clock.confidence = 1.0
	else:
		if not sounding():
			clock.reset()
		clock.lead = offset
		var heard := _heard()
		if sounding():
			score.work(heard, AudioServer.get_mix_rate(), net.ahead())
			clock.advance(delta, heard, score)
	clock.position = sane(clock.position, 0.0, "clock.position")
	clock.confidence = sane(clock.confidence, 0.0, "clock.confidence")
	clock.period = maxf(sane(clock.period, 0.5, "clock.period"), 0.1)
	var x := fposmod(clock.position, 1.0)
	surge = lerpf(1.0, 0.35 + 0.65 * 4.0 * exp(-4.0 * x) / (1.0 - exp(-4.0)),
		smoothstep(0.25, 0.6, clock.confidence))


## Turns what is written down into values that rise and fall at the right moment.
func _look_ahead(delta: float, target: PackedFloat32Array) -> void:
	kick *= exp(-delta * 7.0)
	snare *= exp(-delta * 9.0)
	hat *= exp(-delta * 16.0)
	drop *= exp(-delta / 2.5)
	_pad_goal *= exp(-delta / 4.0)
	var now := clock.time + offset
	var far := score.until - now
	var goal := 0.0
	var mood := Vector2.ONE * 0.5
	if source == Source.SYNTH:
		_act()
		return
	if sounding():
		if absf(now - _seen) > 0.5:
			_seen = now
		if far > 0.3:
			for e in score.struck(_seen, now):
				_strike(int(e.y), e.z)
			for e in score.struck(_seen + 0.3, now + 0.3):
				if int(e.y) == Score.PAD:
					_pad_goal = e.z
		else:
			_strike_live(delta, target)
		_seen = maxf(_seen, now)
		var wait := score.coming(Score.DROP, now)
		if wait < 8.0:
			goal = pow(1.0 - wait / 8.0, 2.0)
		var m := score.mood(now + 0.3, now + 3.0) if far > 1.5 else score.mood(now - 2.5, now)
		if m.z > -52.0:
			_judged += delta
			_usual = _usual.lerp(m, 1.0 - exp(-delta / clampf(_judged, 0.1, 40.0)))
			# Half of it is how the track sounds, half how this passage differs from the rest.
			var raw := Vector2(m.x, m.y)
			mood = raw * 0.6 + (Vector2.ONE * 0.5 + (raw - Vector2(_usual.x, _usual.y)) * 1.5) * 0.4
			# A drop is mostly bass, which sounds dark and tight. It still has to open up first.
			mood += Vector2.ONE * 0.4 * drop
			mood.y += 0.15 * clampf((m.z - _usual.z) / 6.0, -1.0, 1.0)
	pad = lerpf(pad, _pad_goal, 1.0 - exp(-delta / 0.5))
	tension = lerpf(tension, goal, 1.0 - exp(-delta / (0.4 if goal > 0.0 else 0.15)))
	wide = sane(lerpf(wide, clampf(mood.x, 0.0, 1.0), 1.0 - exp(-delta / 1.6)), 0.5, "wide")
	bright = sane(lerpf(bright, clampf(mood.y, 0.0, 1.0), 1.0 - exp(-delta / 2.4)), 0.5, "bright")


## Beats until the next section begins: where a phrase ends, or at the drop if one is due by then.
## INF without a steady beat.
func phrase() -> float:
	if clock.confidence <= 0.35 or is_nan(_page):
		return INF
	var rest := PHRASE - fposmod(clock.position - _page, PHRASE)
	var fall := _till_drop()
	return fall if fall < rest + 8.0 else rest


func _till_drop() -> float:
	return score.coming(Score.DROP, clock.time + offset) / clock.period


## Counts phrases from the last drop on, and until there is one from the beginning of the track.
func _turn_pages(delta: float) -> void:
	_turned += delta
	if clock.confidence <= 0.35:
		return
	if is_nan(_page):
		_page = roundf(clock.position - clock.time / clock.period)
		_phrases = floori((clock.position - _page) / PHRASE)
	var n := floori((clock.position - _page) / PHRASE)
	if n > _phrases:
		_phrases = n
		if _turned > 4.0:
			_turn()


func _turn() -> void:
	if _till_drop() >= 8.0:  # or else the drop turns the page
		part += 1
		_turned = 0.0


func _strike(what: int, hard: float) -> void:
	# The bass between two beats is easily taken for a drum, and a soft drum on the beat for bass.
	var on := absf(wrapf(clock.position, -0.5, 0.5)) * clock.period < 0.06
	if what in [Score.KICK, Score.THUMP] and not score.is_deep(clock.time + offset - 4.0, clock.time + offset + 0.5):
		hard *= 0.35  # somebody speaks
	match what:
		Score.KICK: kick = maxf(kick, hard * (1.0 if clock.confidence < 0.5 or on else 0.5))
		Score.THUMP: kick = maxf(kick, hard if clock.confidence >= 0.5 and on else 0.0)
		Score.SNARE: snare = maxf(snare, hard)
		Score.HAT: hat = maxf(hat, hard)
		Score.PAD:  # mostly it begins with a phrase, which counts already
			var rest := phrase()
			if hard > 0.3 and _turned > 8.0 and (rest == INF or rest > 8.0 and rest < PHRASE - 8.0):
				_turn()
		Score.DROP:
			drop = maxf(drop, hard)
			_page = roundf(clock.position)
			_phrases = 0
			part += 1
			_turned = 0.0


## Nothing is known ahead: a stroke is then a sudden rise in its own bands, seen when it is there.
func _strike_live(delta: float, target: PackedFloat32Array) -> void:
	for what in 3:
		var g: Array = _groups[what]
		var loud := 0.0
		for i in range(g[0], g[1]):
			loud += target[i] * target[i] / (g[1] - g[0])
		var rise := maxf(loud - g[3], 0.0)
		g[5] -= delta
		if rise > maxf(g[2], g[4] * 1.8) and g[5] <= 0.0:
			_strike(what, clampf(rise / maxf(g[4] * 4.0, 0.01), 0.35, 1.0))
			g[5] = [0.26, 0.2, 0.09][what]
		g[3] = sane(lerpf(g[3], loud, 1.0 - exp(-delta * 10.0)), 0.0, "live")
		g[4] = sane(lerpf(g[4], rise, 1.0 - exp(-delta * 1.5)), 0.0, "live")


## For pictures and measurements: a plain beat, and a mood from outside.
func _act() -> void:
	var fell := drop > 0.0
	var x := _synth_t / _synth_gap
	kick = exp(-fposmod(x, 1.0) * _synth_gap * 7.0)
	snare = exp(-fposmod(x - 1.0, 2.0) * _synth_gap * 9.0)
	hat = exp(-fposmod(x - 0.5, 1.0) * _synth_gap * 16.0)
	var given := func(key: String, instead: float) -> float:
		return float(OS.get_environment(key)) if OS.has_environment(key) else instead
	wide = given.call("KR_WIDE", 0.5)
	bright = given.call("KR_BRIGHT", 0.5)
	tension = given.call("KR_TENSION", 0.0)
	drop = given.call("KR_DROP", 0.0)
	pad = given.call("KR_PAD", 0.0)
	if OS.has_environment("KR_SHOW"):  # a drop every six seconds, and the mood from one end to the other
		var t := fposmod(_synth_t, 6.0)
		tension = pow(t / 3.0, 2.0) if t < 3.0 else exp(-(t - 3.0) * 6.7)
		if t >= 3.0 and not fell:
			part += 1
		drop = exp(-(t - 3.0) / 2.5) if t >= 3.0 else 0.0
		wide = 0.5 - 0.5 * cos(t / 6.0 * TAU)
		bright = wide
		pad = wide
	for key in OS.get_environment("KR_WITHOUT").split(",", false):  # to find out which of them does what
		set(key, 0.5 if key in ["wide", "bright"] else 0.0)


func _publish(delta: float) -> void:
	for i in WAVE:
		var b := i * 0.5
		var lo := mini(int(b), BANDS - 1)
		var v := lerpf(bands[lo], bands[mini(lo + 1, BANDS - 1)], b - lo)
		_data[i] = int(clampf(v, 0.0, 1.0) * 255.0)
		# Rows 3 and 4: the same spectrum, too slow to flash. For brightness, not motion.
		v = lerpf(_slow_bands[lo], _slow_bands[mini(lo + 1, BANDS - 1)], b - lo)
		_data[WAVE * 2 + i] = int(clampf(v, 0.0, 1.0) * 255.0)
		_data[WAVE * 3 + i] = _data[WAVE * 2 + i]
		_data[WAVE + i] = int(clampf(wave[i] * 0.5 + 0.5, 0.0, 1.0) * 255.0)
	texture.update(Image.create_from_data(WAVE, 4, false, Image.FORMAT_R8, _data))
	_hist_clock += delta
	if _hist_clock > 1.0 / 30.0:
		_hist_clock = fmod(_hist_clock, 1.0 / 30.0)
		var row := PackedByteArray()
		row.resize(BANDS)
		for i in BANDS:
			row[i] = int(clampf(bands[i], 0.0, 1.0) * 255.0)
		_hist_data = row + _hist_data.slice(0, BANDS * 127)
		history.update(Image.create_from_data(BANDS, 128, false, Image.FORMAT_R8, _hist_data))
	var rs := RenderingServer
	rs.global_shader_parameter_set("a_bass", bass)
	rs.global_shader_parameter_set("a_mid", mid)
	rs.global_shader_parameter_set("a_treb", treb)
	rs.global_shader_parameter_set("a_beat", beat)
	rs.global_shader_parameter_set("a_energy", energy)
	rs.global_shader_parameter_set("a_calm", calm)
	rs.global_shader_parameter_set("a_phase", phase)
	rs.global_shader_parameter_set("a_kick", kick)
	rs.global_shader_parameter_set("a_snare", snare)
	rs.global_shader_parameter_set("a_hat", hat)
	rs.global_shader_parameter_set("a_pad", pad)
	rs.global_shader_parameter_set("a_tension", tension)
	rs.global_shader_parameter_set("a_drop", drop)
	rs.global_shader_parameter_set("a_wide", wide)
	rs.global_shader_parameter_set("a_bright", bright)


func _read_local(target: PackedFloat32Array) -> void:
	if not sounding():
		wave.fill(0.0)
		_recent.clear()
		_capture.clear_buffer()
		return
	_read_bands(target, _spectrum)
	var frames := _capture.get_buffer(_capture.get_frames_available())
	_recent.append_array(frames)
	if not net.is_open():
		_fed += frames.size() / AudioServer.get_mix_rate()
		_unread.append_array(frames)
		if _unread.size() >= 1024:
			score.feed(_unread)
			_unread = PackedVector2Array()
	_read_wave()


## The last 1024 samples that were heard. In between two blocks of the mixer they move on with the time.
func _read_wave() -> void:
	var late := int(maxf(latency - offset - AudioServer.get_time_since_last_mix(), 0.0) * AudioServer.get_mix_rate())
	var from := _recent.size() - late - 1024
	if from < 0:
		return
	for i in WAVE:
		var f := _recent[from + i * 8]
		wave[i] = clampf((f.x + f.y) * 1.3, -1.0, 1.0)
	if from > 48000:
		_recent = _recent.slice(from)


## Keeps the bands back until their sound is heard, or as long as the listener wants. They cannot come
## earlier than they are.
func _when_heard(target: PackedFloat32Array, delta: float) -> PackedFloat32Array:
	_now += delta
	_spectra.append([_now, target])
	while _spectra.size() > 1 and _spectra[1][0] <= _now - maxf(latency - offset - LAG, 0.0):
		_spectra.pop_front()
	return _spectra[0][1]


func _read_bands(target: PackedFloat32Array, from: AudioEffectSpectrumAnalyzerInstance) -> void:
	for i in BANDS:
		var lo := MIN_HZ * pow(MAX_HZ / MIN_HZ, float(i) / BANDS)
		var hi := MIN_HZ * pow(MAX_HZ / MIN_HZ, float(i + 1) / BANDS)
		var m := from.get_magnitude_for_frequency_range(lo, hi).length()
		# Tilt: music carries far less energy per band towards the top. All tracks come in at Level.GOAL.
		target[i] = clampf((linear_to_db(m + 1e-7) + 67.0 + i * 0.3) / 56.0, 0.0, 1.0)


func _read_synth(target: PackedFloat32Array, delta: float) -> void:
	_synth_t += delta
	var kick := exp(-fmod(_synth_t, _synth_gap) * 7.0)
	for i in BANDS:
		var x := float(i) / BANDS
		target[i] = clampf((0.35 + 0.6 * kick) * exp(-x * 5.0)
			+ 0.4 * absf(sin(x * 19.0 + _synth_t * 2.0)) * (1.0 - x * 0.5), 0.0, 1.0)
	for i in WAVE:
		var x := float(i) / WAVE * TAU
		wave[i] = 0.55 * sin(x * 3.0 + _synth_t * 47.0) + 0.25 * sin(x * 11.0 - _synth_t * 83.0)  # as restless as music
