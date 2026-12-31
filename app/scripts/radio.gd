class_name Radio
extends Node
## Internet radio from the stations' public streams. No browser and no account involved.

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
	["Radio Swiss Classic · Klassik", "https://stream.srg-ssr.ch/srgssr/rsc_de/mp3/128"],
	["BR-Klassik", "https://dispatcher.rndfnk.com/br/brklassik/live/mp3/high"],
	["Radio Swiss Jazz", "https://stream.srg-ssr.ch/srgssr/rsj/mp3/128"],
	["FIP Jazz", "https://icecast.radiofrance.fr/fipjazz-hifi.aac"],
]
const AGAIN: Array[float] = [4.0, 8.0, 15.0, 30.0]  # seconds before a lost station is tried again

var current := -1  # chosen station, also while paused
var song := ""

var _on := false
var _retry := 0.0
var _tries := 0


static func available() -> bool:
	return NetPlayer.program() != ""


func _ready() -> void:
	Audio.deck.told.connect(_read)
	Audio.deck.ended.connect(func(how: int) -> void:
		if _on:
			Audio.deck.close()
			song = "Der Sender antwortet nicht, neuer Versuch …" if how == NetPlayer.REFUSED else "Verbindung verloren, neuer Versuch …"
			_retry = AGAIN[mini(_tries, AGAIN.size() - 1)]
			_tries += 1)


func playing() -> bool:
	return _on


func play(i: int) -> void:
	current = posmod(i, STATIONS.size())
	song = ""
	_on = true
	_retry = 0.0
	_tries = 0
	Audio.play_net(STATIONS[current][1], INF)


## A pause leaves the station: what is broadcast meanwhile is gone.
func stop() -> void:
	if _on:
		_on = false
		_retry = 0.0
		Audio.deck.close()


## Another source takes over.
func leave() -> void:
	_on = false
	_retry = 0.0
	current = -1


func title() -> String:
	if current < 0:
		return ""
	return STATIONS[current][0] + ("  ·  " + song if song != "" else "")


func _process(delta: float) -> void:
	if _retry > 0.0:
		_retry -= delta
		if _retry <= 0.0:
			var tries := _tries
			play(current)
			_tries = tries
	elif _on and Audio.net.sounding() and not Audio.seeking():
		_tries = 0


func _read(line: String) -> void:
	var at := line.find("StreamTitle")
	if not _on or at < 0:
		return
	song = line.substr(at).get_slice(":", 1) if line.count(":") == 1 else line.substr(line.find(":", at) + 1)
	song = song.strip_edges().trim_prefix("-").strip_edges()
