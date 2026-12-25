class_name NetPlayer
extends AudioStreamPlayer
## Plays a sound file from the net while it is still arriving. ffmpeg fetches and decodes
## it, the samples go through the same bus as local music. Nothing is written to disk.

signal ended(well: bool)  # over; `well` is false when not a single sound arrived

const PROGRAMS: Array[String] = ["/usr/bin/ffmpeg", "/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"]
const AHEAD := 1.0  # seconds kept ready, so that a slow frame is not heard
const TRIES := 3

var _url := ""
var _length := 0.0
var _pipe := {}
var _out: AudioStreamGeneratorPlayback
var _room := 0  # frames that fit in
var _rest := PackedByteArray()
var _begin := 0.0  # where in the file ffmpeg started
var _frames := 0  # handed over since then
var _heard := false
var _tries := 0
var _wait := 0.0


static func program() -> String:
	for p in PROGRAMS:
		if FileAccess.file_exists(p):
			return p
	return ""


func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = AudioServer.get_mix_rate()
	gen.buffer_length = AHEAD
	stream = gen


func open(url: String, length: float) -> void:
	close()
	_url = url
	_length = length
	_heard = false
	_tries = 0
	_launch(0.0)


func close() -> void:
	_kill()
	_url = ""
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


func _launch(from: float) -> void:
	_kill()
	stream_paused = false
	play()
	_out = get_stream_playback()
	_room = _out.get_frames_available()
	_begin = from
	_frames = 0
	_wait = 0.0
	var how: Array[String] = ["-hide_banner", "-nostdin", "-loglevel", "error",
		"-rw_timeout", "10000000", "-reconnect", "1", "-reconnect_streamed", "1", "-reconnect_delay_max", "5"]
	if from > 0.0:  # takes seconds, since ffmpeg reads all that comes before
		how.append_array(["-ss", "%.2f" % from])
	how.append_array(["-i", _url, "-vn", "-ac", "2", "-ar", str(roundi(AudioServer.get_mix_rate())), "-f", "f32le", "-"])
	_pipe = OS.execute_with_pipe(program(), how, false)


func _kill() -> void:
	if not _pipe.is_empty():
		OS.kill(_pipe.pid)
		_pipe = {}
	_rest.clear()


func _loaded() -> float:
	return _begin + _frames / AudioServer.get_mix_rate()


func _queued() -> float:
	return (_room - _out.get_frames_available()) / AudioServer.get_mix_rate()


func _process(delta: float) -> void:
	if not sounding():
		return  # ffmpeg waits by itself while nobody takes its samples
	if not _pipe.is_empty():
		(_pipe.stderr as FileAccess).get_buffer(4096)
		var alive := OS.is_process_running(_pipe.pid)  # asked first: what it left behind is still read
		if _fill() == 0 and not alive:
			_kill()
		return
	# ffmpeg is done. Too early means the connection broke: go on from there.
	if _length - _loaded() > 4.0 and _tries < (TRIES if _heard else 1):
		_wait += delta
		if _wait > 0.5 + _tries and _queued() < 0.05:
			_tries += 1
			_launch(_loaded())
	elif _queued() < 0.05:
		close()
		ended.emit(_heard)


func _fill() -> int:
	var got := 0
	while _out.get_frames_available() > 0:
		var part := (_pipe.stdio as FileAccess).get_buffer(mini(_out.get_frames_available() * 8, 65536) - _rest.size())
		if part.is_empty():
			break
		got += part.size()
		_rest.append_array(part)
		var whole := _rest.size() - _rest.size() % 8
		_out.push_buffer(_rest.slice(0, whole).to_vector2_array())
		_frames += whole >> 3
		_rest = _rest.slice(whole)
	if got > 0:
		_heard = true
		if _frames > AudioServer.get_mix_rate() * 5.0:
			_tries = 0
	return got


func _exit_tree() -> void:
	_kill()
