class_name NetPlayer
extends AudioStreamPlayer
## Plays a sound file or a radio stream while it is still arriving. ffmpeg fetches and decodes
## it, the samples go through the same bus as local music. Up to half a minute is kept in
## memory, so that a slow server is not heard. Nothing is written to disk.
## One of them plays one piece. What it knows of the music ahead belongs to that piece alone, so
## the next one can wait beside it (deck.gd) without the two getting mixed up.

enum { WHOLE, BROKEN, REFUSED }  # how it ended: played to its end, cut off, or not to be had at all

signal ended(how: int, url: String, place: float)
signal told(line: String)  # what ffmpeg says, such as the song a station is playing

const PROGRAMS: Array[String] = ["/usr/bin/ffmpeg", "/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/opt/local/bin/ffmpeg"]
const AHEAD := 1.0  # seconds handed to the sound card, so that a slow frame is not heard
const RESERVE := 30.0  # seconds kept in memory
const BACK := 12.0  # seconds kept of what was heard, for a small jump back
const CUSHION := 0.6  # seconds gathered before the first sound, and again after a gap
const TRIES := 3
const LONG := 900.0  # seconds; in longer files a place is guessed instead of read up to
const FRAME := 8  # bytes: two channels of 32-bit samples
const QUIET := 0.003  # -50 dB: what is softer at both ends of a track is left out
# Playlists would let a server send us anywhere, so only plain sound is taken.
const FORMATS := "mp3,aac,ogg,flac,wav,mov,mp4,m4a"
const PROTOCOLS := "http,https,httpproxy,tcp,tls,crypto"

var url := ""  # or the path of a file
var from := 0.0  # where in the file it was to begin
var score := Score.new()
var clock := BeatClock.new()
var level := Level.new()
var leads := false  # it is the one that is shown; until then it writes down the music by itself
var fader := 1.0  # 0..1
## Samples a second, the same from beginning to end: with other headphones the mixer may take another.
var rate := AudioServer.get_mix_rate()

var _length := 0.0
var _waits := false  # it loads, but stays silent until start()
var _pipe := {}
var _out: AudioStreamGeneratorPlayback
var _room := 0  # frames that fit in
var _store: Array[PackedByteArray] = []  # arrived, but not handed over yet
var _stored := 0  # bytes
var _past: Array[PackedByteArray] = []  # handed over
var _passed := 0  # bytes
var _split := PackedByteArray()  # a frame that arrived only in part
var _gathering := true
var _said := ""
var _begin := 0.0  # where in the file the first sound came from
var _frames := 0  # handed over since then
var _since := 0  # bytes that arrived since the last connection
var _place := 0.0  # where that one began
var _any := false  # sound has arrived
var _dull := false  # nothing but silence so far
var _hush := 0  # bytes of silence at the end of what has arrived
var _cut := -1  # the server has hung up in the middle, after so many bytes
var _refused := false
var _end := -1  # how it will end, once that is known
var _tries := 0
var _wait := 0.0
var _goal := 1.0  # of the fader
var _speed := 0.0  # per second
var _was := 0.0  # the place one frame before
var _goes := false  # for good, once it is silent


static var _found := ""


static func program() -> String:
	if OS.has_environment("KR_QUEST"):  # test hook: as on the headset alone
		return ""
	if _found == "" or not FileAccess.file_exists(_found):
		_found = ""
		for p: String in _on_windows() if OS.get_name() == "Windows" else PROGRAMS + _in_the_path(":", "ffmpeg"):
			if FileAccess.file_exists(p):
				_found = p
				break
	return _found


## How to get it, for whoever has neither radio nor Audius without knowing why.
static func missing() -> String:
	var how: String = {"Windows": "Eingabeaufforderung öffnen und eintippen: winget install ffmpeg", "macOS": "Im Terminal: brew install ffmpeg"} \
		.get(OS.get_name(), "Es steckt in der Paketverwaltung, etwa: sudo apt install ffmpeg")
	return "Für Radio, Audius und die meisten Dateien fehlt das Programm ffmpeg. %s. Danach Klangrausch neu starten." % how


## Next to the app, where winget puts it, or somewhere in the search path.
static func _on_windows() -> Array[String]:
	var found: Array[String] = [OS.get_executable_path().get_base_dir().path_join("ffmpeg.exe")]
	if OS.has_environment("LOCALAPPDATA"):
		found.append(OS.get_environment("LOCALAPPDATA").replace("\\", "/") + "/Microsoft/WinGet/Links/ffmpeg.exe")
	return found + _in_the_path(";", "ffmpeg.exe")


static func _in_the_path(between: String, name: String) -> Array[String]:
	var found: Array[String] = []
	for folder in OS.get_environment("PATH").split(between, false):
		if folder.is_absolute_path():
			found.append(folder.replace("\\", "/").path_join(name))
	return found


func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = rate
	gen.buffer_length = AHEAD
	stream = gen


## `seconds` is INF for a station that never ends, and 0 if the file has to tell. If it `waits`, it only loads.
func open(what: String, seconds: float, at := 0.0, waits := false) -> void:
	close()
	url = what
	from = at
	_length = seconds
	_dull = at == 0.0 and is_finite(seconds)
	score.begin(at)
	clock.time = at
	_begin_to_play(at, waits)
	_connect(at)


func _begin_to_play(at: float, waits: bool) -> void:
	_begin = at
	_waits = waits
	play()
	stream_paused = waits
	_out = get_stream_playback()
	_room = _out.get_frames_available()


## Lets a waiting one be heard, within so many seconds.
func start(seconds: float, paused := false) -> void:
	if _waits:
		_waits = false
		level.settle()
		stream_paused = paused
		fader = 0.0 if seconds > 0.0 else 1.0
		_was = position()
	fade(1.0, seconds)


func fade(to: float, seconds: float) -> void:
	_goal = to
	_speed = 1.0 / maxf(seconds, 0.001)


## Fades out within so many seconds and is gone then. Without that it goes on as it was.
func leave(seconds := INF) -> void:
	_goes = true
	if is_finite(seconds):
		fade(0.0, seconds)
		if seconds < AHEAD * 0.5:  # the sound card has enough
			_kill()
			_end = WHOLE
	if not sounding():
		queue_free()


## Carries on for another player of the same piece, at a place that one can reach.
func take_over(old: NetPlayer, to: float) -> void:
	close()
	url = old.url
	from = old.from
	_length = old._length
	if rate != old.rate:
		rate = old.rate
		(stream as AudioStreamGenerator).mix_rate = rate
	_begin_to_play(to, true)
	var at := old._loaded() - _seconds(old._passed)
	for part: PackedByteArray in old._past + old._store:
		var cut := clampi(roundi((to - at) * rate) * FRAME, 0, part.size())
		at += _seconds(part.size())
		if cut > 0:
			_past.append(part.slice(0, cut) if cut < part.size() else part)
			_passed += cut
		if cut < part.size():
			_store.append(part.slice(cut) if cut > 0 else part)
			_stored += part.size() - cut
	for what: String in ["_pipe", "_split", "_said", "_since", "_place", "_any", "_hush", "_cut", "_refused", "_end", "_tries", "_wait", "score", "clock", "level"]:
		set(what, old.get(what))
	old._pipe = {}
	old._store.clear()
	old._stored = 0
	old._end = WHOLE
	old.score = Score.new()
	old.clock = BeatClock.new()
	old.level = Level.new()
	old.level.gain = level.gain
	_feed()


## Whether this place can be had without a new connection.
func reaches(to: float) -> bool:
	return is_open() and to >= _loaded() - _seconds(_passed) and to < _loaded() + _seconds(_stored) - (0.0 if _end == WHOLE else CUSHION)


func length() -> float:
	return _length


func close() -> void:
	_kill()
	url = ""
	_store.clear()
	_past.clear()
	_stored = 0
	_passed = 0
	_frames = 0
	_any = false
	_hush = 0
	_tries = 0
	_end = -1
	_gathering = true
	_waits = false
	stop()
	stream_paused = false


func is_open() -> bool:
	return url != ""


func sounding() -> bool:
	return is_open() and not stream_paused


func toggle() -> void:
	stream_paused = not stream_paused


## Seconds of the file that have been heard.
func position() -> float:
	return maxf(_loaded() - _queued(), 0.0) if is_open() else 0.0


## Seconds that have arrived and are still to be heard.
func ahead() -> float:
	return _seconds(_stored) + _queued() if is_open() else 0.0


## Seconds until it is over, INF for a station and for what has not told yet.
func left() -> float:
	if _end >= 0 or not is_open():
		return ahead()
	return _length - position() if _length > 0.0 and _from_net() else INF  # what a file says may be a guess


## Whether enough has arrived to be heard without a gap.
func ready_to_start() -> bool:
	return _any and (ahead() >= CUSHION or _end >= 0)


## Whether something of it can be heard already.
func has_begun() -> bool:
	return sounding() and not _gathering


func _connect(at: float) -> void:
	_kill()
	_since = 0
	_place = at
	_wait = 0.0
	_said = ""
	_cut = -1
	_refused = false
	var how: Array[String] = ["-hide_banner", "-nostdin", "-nostats", "-loglevel", "verbose", "-format_whitelist", FORMATS]
	if _from_net():
		how.append_array(["-protocol_whitelist", PROTOCOLS,
			"-rw_timeout", "10000000", "-reconnect", "1", "-reconnect_streamed", "1", "-reconnect_delay_max", "5"])
	else:
		how.append_array(["-protocol_whitelist", "file"])
	if at > 0.0:  # takes seconds, since ffmpeg reads all that comes before
		if _from_net() and _length > LONG:
			how.append_array(["-fflags", "+fastseek"])
		how.append_array(["-ss", "%.3f" % at])
	how.append_array(["-i", url if _from_net() else "file:" + url, "-vn", "-af", "ebur128=framelog=verbose",
		"-ac", "2", "-ar", str(roundi(rate)),
		"-flush_packets", "0", "-f", "f32le", "-"])  # in large parts: a pipe of Windows holds only one at a time
	_pipe = OS.execute_with_pipe(program(), how, false)


func _from_net() -> bool:
	return url.begins_with("http://") or url.begins_with("https://")


func _kill() -> void:
	if not _pipe.is_empty():
		OS.kill(_pipe.pid)
		_pipe = {}
	_split.clear()


## Seconds of the file handed to the sound card.
func _loaded() -> float:
	return _begin + _frames / rate


func _queued() -> float:
	return (_room - _out.get_frames_available()) / rate


func _seconds(bytes: int) -> float:
	return bytes / (FRAME * rate)


func _process(delta: float) -> void:
	if not is_open() or stream_paused and not _waits:
		return  # ffmpeg waits by itself while nobody takes its samples
	if not _waits:
		var now := position()
		fader = move_toward(fader, _goal, maxf(now - _was, 0.0) * _speed)  # by what is heard, so that two that cross stay together
		_was = now
		level.follow(delta, now)
		volume_db = level.gain + linear_to_db(maxf(sin(fader * PI * 0.5), 1e-4))  # two that cross are as loud as one
	if not _pipe.is_empty():
		_listen()
		var alive := OS.is_process_running(_pipe.pid)  # asked first: what it left behind is still read
		for n in 4:  # a window that is put away has few frames
			if _seconds(_stored) >= RESERVE:
				break
			var got := _fetch()
			if got == 0 and n == 0 and not alive:
				_judge(OS.get_process_exit_code(_pipe.pid))
			if got == 0 or got > 32768:
				break
	elif _end < 0:
		_try_again(delta)
	_feed()
	if not leads:
		var heard := position() + AudioServer.get_time_since_last_mix() - Audio.latency
		clock.lead = Audio.offset
		score.work(heard, rate, ahead())
		clock.advance(delta, heard, score)
	if _goes and fader <= 0.0:
		queue_free()
	elif _end >= 0 and _stored == 0 and _queued() < 0.05 and (not _waits or not _any):
		if _goes:
			queue_free()
		else:
			var place := _loaded()
			var how := _end
			var what := url
			close()
			ended.emit(how, what, place)


## Nothing more comes from this connection: is that the end of the file, or has it broken?
func _judge(code: int) -> void:
	_kill()
	var place := _loaded() + _seconds(_stored)
	var clean := code == 0 and (_cut < 0 or _seconds(_since - _cut) > 1.0)  # after a cut it may have found its way back
	if not _from_net() or clean and is_finite(_length) and (_length - place < 4.0 or _seconds(_since) < 0.5):
		_end = WHOLE if _any or code == 0 and _place > 0.0 else REFUSED  # nothing beyond a place: it ends before
		_length = place
		_leave_out_silence()
	elif _refused and _since == 0:  # single bad frames are called invalid as well
		_end = BROKEN if _any else REFUSED


## With luck the reserve lasts until the next connection is there, and nobody notices.
func _try_again(delta: float) -> void:
	_wait += delta
	if _tries >= (TRIES if _any else 1) and ahead() < 1.0:
		_end = BROKEN
	elif _wait > minf(0.5 + _tries, 5.0):
		_tries += 1
		_connect(_loaded() + _seconds(_stored) if is_finite(_length) else 0.0)


## Must be read in any case, or ffmpeg stalls.
func _listen() -> void:
	var part: PackedByteArray = (_pipe.stderr as FileAccess).get_buffer(4096)
	if part.is_empty():
		return
	var lines := (_said + part.get_string_from_utf8()).split("\n")
	_said = lines[-1].right(2000)
	for i in lines.size() - 1:
		_understand(lines[i])


func _understand(line: String) -> void:
	var loud := line.find(" M:")
	if loud > 0 and line.contains("TARGET:"):
		level.note(_place + line.get_slice(" t: ", 1).to_float(), line.substr(loud + 3, 6).to_float())
		return
	if line.contains("ends prematurely") or line.contains("Will reconnect"):
		_cut = _since
	elif line.contains("Server returned 4") and not line.contains("429") or line.contains("Invalid data found"):
		_refused = true
	elif _length == 0.0:
		_length = duration(line)
	told.emit(line)


## The seconds a file lasts, if this line tells it, else 0.
static func duration(line: String) -> float:
	line = line.strip_edges()
	var t := line.trim_prefix("Duration: ").get_slice(",", 0).split_floats(":")
	return t[0] * 3600.0 + t[1] * 60.0 + t[2] if line.begins_with("Duration: ") and t.size() == 3 else 0.0


## A third of a second at most per frame: fast enough to get ahead, and never a hitch.
func _fetch() -> int:
	var part: PackedByteArray = (_pipe.stdio as FileAccess).get_buffer(65536)
	var got := part.size()
	if got == 0:
		return 0
	if not _split.is_empty():
		part = _split + part
	var whole := part.size() - part.size() % FRAME
	_split = part.slice(whole)
	_since += got
	if _seconds(_since) > 5.0:
		_tries = 0
	if whole == 0:
		return got
	part = part.slice(0, whole)
	var frames := part.to_vector2_array()
	score.feed(frames)
	if _dull:
		var first := _first_sound(frames)
		_dull = first < 0 and _begin < 10.0
		if _dull:
			first = frames.size()
		_begin += first / rate
		part = part.slice(first * FRAME)
	if not part.is_empty():
		_store.append(part)
		_stored += part.size()
		_any = true
		var hushed := _last_silence(frames) * FRAME
		_hush = hushed if hushed < part.size() else _hush + part.size()
	return got


## Its number, or -1.
static func _first_sound(frames: PackedVector2Array) -> int:
	for i in range(0, frames.size(), 4):
		if absf(frames[i].x) > QUIET or absf(frames[i].y) > QUIET:
			return maxi(i - 480, 0)
	return -1


## How many frames at its end are silent.
static func _last_silence(frames: PackedVector2Array) -> int:
	var last := frames.size() - 1
	while last >= 0 and absf(frames[last].x) < QUIET and absf(frames[last].y) < QUIET:
		last -= 16
	return frames.size() - 1 - maxi(last, -1)


## Many files end with seconds of nothing.
func _leave_out_silence() -> void:
	var cut := mini(_hush, _stored)
	_stored -= cut
	while cut > 0:
		var size := _store[-1].size()
		if size <= cut:
			_store.pop_back()
		else:
			_store[-1] = _store[-1].slice(0, size - cut)
		cut -= size


func _feed() -> void:
	if _queued() < 0.02:
		_gathering = true
	if _gathering and _seconds(_stored) < CUSHION and _end < 0:
		return
	while not _store.is_empty() and _out.get_frames_available() * FRAME >= _store[0].size():
		var part: PackedByteArray = _store.pop_front()
		_out.push_buffer(part.to_vector2_array())
		_stored -= part.size()
		_frames += part.size() / FRAME
		_past.append(part)
		_passed += part.size()
		_gathering = false
	while not _past.is_empty() and _seconds(_passed - _past[0].size()) > BACK:
		_passed -= _past.pop_front().size()


func _exit_tree() -> void:
	_kill()
	clock.finish()
	score.finish()
