extends Node
## Plays local music and turns whichever source is active into shader inputs.
## Sources: LOCAL (the bus "Music": files, Audius, radio) and SYNTH (screenshots).

signal track_changed(title: String)
signal opening_over  # time for the first music

enum Source { LOCAL, SYNTH }
const BANDS := 64
const WAVE := 128
const MIN_HZ := 35.0
const MAX_HZ := 14000.0
const EXTENSIONS := ["mp3", "ogg", "wav"]

var source := Source.LOCAL
var tracks: Array[String] = []
var current := -1
var player := AudioStreamPlayer.new()
var net := NetPlayer.new()  # tracks from the net, on the same bus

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
var clock := BeatClock.new()
var surge := 1.0  # speed factor: races on the beat, rests before the next; averages 1
var _opening := false
var offset := 0.0  # seconds the listener wants the visuals earlier
var _ticks := 0
var texture: ImageTexture
var history: ImageTexture

var _spectrum: AudioEffectSpectrumAnalyzerInstance
var _capture: AudioEffectCapture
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


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	bands.resize(BANDS)
	wave.resize(WAVE)
	_data.resize(WAVE * 4)
	_slow_bands.resize(BANDS)
	_hist_data.resize(BANDS * 128)
	AudioServer.add_bus()
	var bus := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus, "Music")
	var analyzer := AudioEffectSpectrumAnalyzer.new()
	analyzer.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_2048
	analyzer.buffer_length = 0.1
	AudioServer.add_bus_effect(bus, analyzer)
	_capture = AudioEffectCapture.new()
	AudioServer.add_bus_effect(bus, _capture)
	_spectrum = AudioServer.get_bus_effect_instance(bus, 0)
	player.bus = "Music"
	add_child(player)
	player.finished.connect(func() -> void:
		if _opening:
			end_opening()
		else:
			next(1))
	net.bus = "Music"
	add_child(net)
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
		_scan_dir(music_dir(), 0)
	current = tracks.find(playing)


func _scan_dir(path: String, depth: int) -> void:
	var dir := DirAccess.open(path)
	if dir == null or depth > 4:
		return
	for f in dir.get_files():
		if f.get_extension().to_lower() in EXTENSIONS and not f.begins_with("."):
			tracks.append(path.path_join(f))
	for d in dir.get_directories():
		if not d.begins_with(".") and not d.ends_with("library"):
			_scan_dir(path.path_join(d), depth + 1)


static func title_of(path: String) -> String:
	if path.begins_with("res://"):
		return "Eingebautes Stück"
	return path.get_file().get_basename()


func play_index(i: int) -> bool:
	if i < 0 or i >= tracks.size():
		return false
	var path := tracks[i]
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
	net.close()
	current = i
	player.stream = stream
	player.stream_paused = false
	player.play()
	track_changed.emit(title_of(path))
	return true


## The opening's own sound.
func play_opening(stream: AudioStream) -> void:
	_opening = true
	source = Source.LOCAL
	current = -1
	player.stream = stream
	player.play()


## Whether music of our own is playing, from a file or from the net.
func sounding() -> bool:
	return net.sounding() or (player.playing and not player.stream_paused)


## A track from the net. It counts as local music, only that it is still arriving.
func play_net(url: String, seconds: float) -> void:
	source = Source.LOCAL
	current = -1
	player.stop()
	net.open(url, seconds)


func end_opening() -> void:
	if _opening:
		_opening = false
		player.stop()
		opening_over.emit()


func next(step: int) -> void:
	if not tracks.is_empty():
		play_index(posmod(current + step, tracks.size()))


func toggle() -> void:
	if player.playing or player.stream_paused:
		player.stream_paused = not player.stream_paused
	else:
		play_index(maxi(current, 0))


func _exit_tree() -> void:
	clock.finish()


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


func _process(delta: float) -> void:
	var target := PackedFloat32Array()
	target.resize(BANDS)
	match source:
		Source.LOCAL: _read_local(target)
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
	beat *= exp(-delta * 4.5)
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
		clock.advance(delta)
	clock.position = sane(clock.position, 0.0, "clock.position")
	clock.confidence = sane(clock.confidence, 0.0, "clock.confidence")
	clock.period = maxf(sane(clock.period, 0.5, "clock.period"), 0.1)
	var x := fposmod(clock.position, 1.0)
	surge = lerpf(1.0, 0.35 + 0.65 * 4.0 * exp(-4.0 * x) / (1.0 - exp(-4.0)),
		smoothstep(0.25, 0.6, clock.confidence))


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


func _read_local(target: PackedFloat32Array) -> void:
	var available := _capture.get_frames_available()
	if not sounding():
		wave.fill(0.0)
		_capture.clear_buffer()
		return
	_read_bands(target, _spectrum)
	if available >= 1024:
		var frames := _capture.get_buffer(available)
		var mono := PackedFloat32Array()
		mono.resize(frames.size())
		for i in frames.size():
			mono[i] = (frames[i].x + frames[i].y) * 0.5
		clock.feed(mono, AudioServer.get_mix_rate())
		var start := frames.size() - 1024
		for i in WAVE:
			var f := frames[start + i * 8]
			wave[i] = clampf((f.x + f.y) * 0.75, -1.0, 1.0)


func _read_bands(target: PackedFloat32Array, from: AudioEffectSpectrumAnalyzerInstance) -> void:
	for i in BANDS:
		var lo := MIN_HZ * pow(MAX_HZ / MIN_HZ, float(i) / BANDS)
		var hi := MIN_HZ * pow(MAX_HZ / MIN_HZ, float(i + 1) / BANDS)
		var m := from.get_magnitude_for_frequency_range(lo, hi).length()
		# Tilt: music carries far less energy per band towards the top.
		target[i] = clampf((linear_to_db(m + 1e-7) + 62.0 + i * 0.3) / 56.0, 0.0, 1.0)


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
