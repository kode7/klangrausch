class_name NetPlayer
extends AudioStreamPlayer
## Plays a sound file or a radio stream from the net while it is still arriving. ffmpeg
## fetches and decodes it, the samples go through the same bus as local music. Up to half a
## minute is kept in memory, so that a slow server is not heard. Nothing is written to disk.

signal ended(well: bool)  # over; `well` is false when not a single sound arrived
signal begun(at: float)  # another sound, from this second on
signal decoded(frames: PackedVector2Array)  # arrived, long before it is heard; one part follows the other
signal told(line: String)  # what ffmpeg says, such as the song a station is playing

const PROGRAMS: Array[String] = ["/usr/bin/ffmpeg", "/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"]
const AHEAD := 1.0  # seconds handed to the sound card, so that a slow frame is not heard
const RESERVE := 30.0  # seconds kept in memory
const CUSHION := 0.6  # seconds gathered before the first sound, and again after a gap
const TRIES := 3
const FRAME := 8  # bytes: two channels of 32-bit samples

var _url := ""
var _length := 0.0
var _pipe := {}
var _out: AudioStreamGeneratorPlayback
var _room := 0  # frames that fit in
var _store: Array[PackedByteArray] = []  # arrived, but not handed over yet
var _stored := 0  # bytes
var _split := PackedByteArray()  # a frame that arrived only in part
var _gathering := true
var _said := ""
var _begin := 0.0  # where in the file the first sound came from
var _frames := 0  # handed over since then
var _since := 0  # bytes that arrived since the last connection
var _heard := false
var _tries := 0
var _wait := 0.0


static func program() -> String:
	if OS.has_environment("KR_QUEST"):  # test hook: as on the headset alone
		return ""
	for p: String in _on_windows() if OS.get_name() == "Windows" else PROGRAMS:
		if FileAccess.file_exists(p):
			return p
	return ""


## Next to the app, where winget puts it, or somewhere in the search path.
static func _on_windows() -> Array[String]:
	var found: Array[String] = []
	var folders := [OS.get_executable_path().get_base_dir(), OS.get_environment("LOCALAPPDATA") + "/Microsoft/WinGet/Links"]
	folders.append_array(OS.get_environment("PATH").split(";", false))
	for folder: String in folders:
		if folder.is_absolute_path():
			found.append(folder.replace("\\", "/").path_join("ffmpeg.exe"))
	return found


func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = AudioServer.get_mix_rate()
	gen.buffer_length = AHEAD
	stream = gen


## `length` in seconds, INF for a station that never ends.
func open(url: String, length: float, from := 0.0) -> void:
	close()
	_url = url
	_length = length
	_begin = from
	_frames = 0
	_heard = false
	_tries = 0
	_gathering = true
	play()
	_out = get_stream_playback()
	_room = _out.get_frames_available()
	begun.emit(from)
	_connect(from)


func length() -> float:
	return _length


func jump(to: float) -> void:
	open(_url, _length, to)


func close() -> void:
	_kill()
	_url = ""
	_store.clear()
	_stored = 0
	stop()
	stream_paused = false


func is_open() -> bool:
	return _url != ""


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


func _connect(from: float) -> void:
	_kill()
	_since = 0
	_wait = 0.0
	_said = ""
	var how: Array[String] = ["-hide_banner", "-nostdin", "-nostats", "-loglevel", "verbose",
		"-rw_timeout", "10000000", "-reconnect", "1", "-reconnect_streamed", "1", "-reconnect_delay_max", "5"]
	if from > 0.0:  # takes seconds, since ffmpeg reads all that comes before
		how.append_array(["-ss", "%.3f" % from])
	how.append_array(["-i", _url, "-vn", "-ac", "2", "-ar", str(roundi(AudioServer.get_mix_rate())), "-f", "f32le", "-"])
	_pipe = OS.execute_with_pipe(program(), how, false)


func _kill() -> void:
	if not _pipe.is_empty():
		OS.kill(_pipe.pid)
		_pipe = {}
	_split.clear()


## Seconds of the file handed to the sound card.
func _loaded() -> float:
	return _begin + _frames / AudioServer.get_mix_rate()


func _queued() -> float:
	return (_room - _out.get_frames_available()) / AudioServer.get_mix_rate()


func _seconds(bytes: int) -> float:
	return bytes / (FRAME * AudioServer.get_mix_rate())


func _process(delta: float) -> void:
	if not sounding():
		return  # ffmpeg waits by itself while nobody takes its samples
	if not _pipe.is_empty():
		_listen()
		var alive := OS.is_process_running(_pipe.pid)  # asked first: what it left behind is still read
		if _seconds(_stored) < RESERVE and _fetch() == 0 and not alive:
			_kill()
	# Too early an end means that the connection broke. With luck the reserve lasts until
	# the next one is there, and nobody notices.
	var missing := _length - _loaded() - _seconds(_stored)
	var again := _pipe.is_empty() and missing > 4.0 and _tries < (TRIES if _heard else 1)
	if again:
		_wait += delta
		if _wait > 0.5 + _tries:
			_tries += 1
			_connect(_loaded() + _seconds(_stored) if is_finite(_length) else 0.0)
	_feed(_pipe.is_empty() and not again)
	if _pipe.is_empty() and not again and _stored == 0 and _queued() < 0.05:
		close()
		ended.emit(_heard)


## Must be read in any case, or ffmpeg stalls.
func _listen() -> void:
	var part: PackedByteArray = (_pipe.stderr as FileAccess).get_buffer(4096)
	if part.is_empty():
		return
	var lines := (_said + part.get_string_from_utf8()).split("\n")
	_said = lines[-1].right(2000)
	for i in lines.size() - 1:
		told.emit(lines[i])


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
	if whole > 0:
		_store.append(part.slice(0, whole))
		_stored += whole
		decoded.emit(_store[-1].to_vector2_array())
	_since += got
	if _seconds(_since) > 5.0:
		_tries = 0
	return got


func _feed(last: bool) -> void:
	if _queued() < 0.02:
		_gathering = true
	if _gathering and _seconds(_stored) < CUSHION and not last:
		return
	while not _store.is_empty() and _out.get_frames_available() * FRAME >= _store[0].size():
		var part: PackedByteArray = _store.pop_front()
		_out.push_buffer(part.to_vector2_array())
		_stored -= part.size()
		_frames += part.size() / FRAME
		_gathering = false
		_heard = true


func _exit_tree() -> void:
	_kill()
