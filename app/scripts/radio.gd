class_name Radio
extends Node
## Internet radio on the PC: ffmpeg plays the station's public stream through the normal
## sound output, and the visuals listen there. No browser and no account involved.

const STATIONS: Array[Array] = [
	["ByteFM", "https://bytefm.cast.addradio.de/bytefm/main/high/stream"],
	["FM4", "https://orf-live.ors-shoutcast.at/fm4-q2a"],
	["NTS 1", "https://stream-relay-geo.ntslive.net/stream"],
	["NTS 2", "https://stream-relay-geo.ntslive.net/stream2"],
	["Ibiza Global Radio · House", "https://listenssl.ibizaglobalradio.com:8024/ibizaglobalradio.mp3"],
	["FIP Electro", "https://icecast.radiofrance.fr/fipelectro-hifi.aac"],
	["FluxFM Electronic Chillout", "https://fluxmusic.api.radiosphere.io/channels/electronic-chillout/stream.mp3?quality=10"],
	["SomaFM The Trip · Progressive House", "https://ice2.somafm.com/thetrip-128-mp3"],
	["SomaFM Space Station · Electronica", "https://ice2.somafm.com/spacestation-320-mp3"],
	["SomaFM Groove Salad · Downtempo", "https://ice2.somafm.com/groovesalad-256-mp3"],
	["SomaFM Deep Space One · Ambient", "https://ice2.somafm.com/deepspaceone-128-mp3"],
	["Radio Paradise · Rock, Mix", "http://stream-uk1.radioparadise.com/aac-320"],
]

var current := -1  # chosen station, also while paused
var song := ""

var _pipe := {}
var _tail := ""
var _retry := 0.0


static func available() -> bool:
	return OS.get_name() == "Linux" and FileAccess.file_exists("/usr/bin/ffmpeg")


func playing() -> bool:
	return not _pipe.is_empty()


func play(i: int) -> void:
	stop()
	current = posmod(i, STATIONS.size())
	song = ""
	# The comment marks the process, so the launcher can clean up after a crash.
	_pipe = OS.execute_with_pipe("/usr/bin/ffmpeg", ["-hide_banner", "-nostdin", "-nostats",
		"-loglevel", "verbose", "-rw_timeout", "10000000", "-reconnect", "1", "-reconnect_streamed", "1",
		"-reconnect_delay_max", "5", "-i", STATIONS[current][1], "-vn", "-metadata", "comment=klangrausch-radio",
		"-f", "pulse", "-name", "Klangrausch Radio", "Radio"], false)


func stop() -> void:
	if playing():
		OS.kill(_pipe.pid)
		_pipe = {}
	_tail = ""
	_retry = 0.0


func title() -> String:
	if current < 0:
		return ""
	return STATIONS[current][0] + ("  ·  " + song if song != "" else "")


func _process(delta: float) -> void:
	if not playing():
		return
	for stream: String in ["stderr", "stdio"]:  # both must be drained, or ffmpeg stalls
		var part: PackedByteArray = (_pipe[stream] as FileAccess).get_buffer(4096)
		if stream == "stderr" and part.size() > 0:
			_read(part.get_string_from_utf8())
	if not OS.is_process_running(_pipe.pid):
		_retry += delta
		song = "Verbindung verloren, neuer Versuch …"
		if _retry > 4.0:
			_pipe = {}
			play(current)


func _read(text: String) -> void:
	_tail += text
	var lines := _tail.split("\n")
	_tail = lines[-1].right(2000)
	for i in lines.size() - 1:
		var at := lines[i].find("StreamTitle")
		if at >= 0:
			song = lines[i].substr(at).get_slice(":", 1) if lines[i].count(":") == 1 \
				else lines[i].substr(lines[i].find(":", at) + 1)
			song = song.strip_edges().trim_prefix("-").strip_edges()


func _exit_tree() -> void:
	stop()
