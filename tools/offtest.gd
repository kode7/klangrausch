extends SceneTree
## See tools/offtest.sh.

const STEP := 0.05
# The app in a headset that a test can take off.
const APP := """extends "res://scripts/main.gd"
var off := false
func _at_desk() -> bool: return false
func _taken_off() -> bool: return off
"""
const STATION := """extends "res://scripts/radio.gd"
var entered := 0
func play(i: int) -> void:
	current = i
	_on = true
	entered += 1
	Audio.play_net(OS.get_environment("DIR") + "/long.wav", INF)
"""
# As much of OpenXR as is asked for.
const HEADSET := """extends XRInterfaceExtension
var knows := true
var worn := true
func is_user_presence_supported() -> bool: return knows
func is_user_present() -> bool: return worn
func get_session_state() -> int: return OpenXRInterface.SESSION_STATE_VISIBLE
"""

var audio: Node
var m: Node3D
var tap := AudioEffectCapture.new()
var bad := 0


func _init() -> void:
	_run.call_deferred()


func expect(what: String, good: bool) -> void:
	print("ABSETZTEST %s: %s" % ["ok" if good else "FEHLER", what])
	bad += int(not good)


func wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func script(code: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = code
	s.reload()
	return s


## Lets time pass and writes down what is decided, and after how many seconds.
func feed(o: Object, off: bool, plays: bool, seconds: float) -> Array:
	var said := []
	for i in roundi(seconds / STEP):
		var what: int = o.follow(off, plays, STEP)
		if what != o.NOTHING:
			said.append([["", "leiser", "halt", "lauter", "weiter", "neu"][what], snappedf((i + 1) * STEP, 0.01)])
	return said


func _run() -> void:
	audio = root.get_node("Audio")
	_decide()
	_headset()
	await _app()
	audio.deck.close()
	await wait(0.2)
	quit(mini(bad, 1))


func _decide() -> void:
	var OffHead: GDScript = load("res://scripts/off_head.gd")
	var o: Object = OffHead.new()
	expect("Verrutscht für 1,4 s, dreimal: nichts", range(3).all(func(_i: int) -> bool:
		return feed(o, true, true, 1.4).is_empty() and feed(o, false, true, 0.2).is_empty()))
	var said := feed(o, true, true, 10.0)
	expect("Abgesetzt: %s" % [said], said == [["leiser", 1.5], ["halt", 3.5]] and o.waits())
	said = feed(o, false, false, 5.0)
	expect("Nach 10 s wieder auf: %s" % [said], said == [["weiter", 0.05]] and not o.waits())
	feed(o, true, true, 2.5)
	said = feed(o, false, true, 5.0)
	expect("Mitten im Ausblenden wieder auf: %s" % [said], said == [["lauter", 0.05]])
	feed(o, true, true, 3.5)
	feed(o, true, false, 19.0)
	said = feed(o, false, false, 1.0)
	feed(o, true, true, 3.5)
	feed(o, true, false, 21.0)
	said += feed(o, false, false, 1.0)
	expect("Nach 19 und 21 s Warten: %s" % [said], said == [["weiter", 0.05], ["neu", 0.05]])
	expect("Vorher selbst auf Pause gedrückt: nichts", (feed(o, true, false, 30.0) + feed(o, false, false, 5.0)).is_empty())
	said = feed(o, true, true, 2.0) + feed(o, true, false, 5.0) + feed(o, false, false, 5.0)
	expect("Im Ausblenden auf Pause gedrückt, sie bleibt: %s" % [said], said == [["leiser", 1.5], ["lauter", 0.05]])
	said = feed(o, true, false, 8.0) + feed(o, true, true, 3.0)
	expect("Die Musik kommt erst, als niemand die Brille aufhat: %s" % [said], said == [["leiser", 0.05], ["halt", 2.05]])
	expect("Trotzdem Play gedrückt: es geht weiter und bleibt an, bis die Brille wieder auf war", o.press() == OffHead.GO_ON
		and feed(o, true, true, 30.0).is_empty() and feed(o, false, true, 1.0).is_empty() and feed(o, true, true, 4.0).size() == 2)


## Not every runtime tells, and an open SteamVR menu is no reason.
func _headset() -> void:
	var app: Node3D = load("res://scripts/main.gd").new()
	expect("Im Fenster ist nie etwas abgesetzt", not app._taken_off())
	app.xr = script(HEADSET).new()
	var menu_open: bool = app._taken_off()
	app.xr.worn = false
	var off: bool = app._taken_off()
	app.xr.knows = false
	expect("Menü von SteamVR offen: nein. Abgesetzt: ja. Eine Laufzeit, die nichts meldet: nein", not menu_open and off and not app._taken_off())
	app.xr = null
	app.free()


## Loudness in decibels since it was asked for last, of half a second at most. Only of the steady
## tone: with the beat it would depend on whether one fell into that time.
func loud() -> float:
	var heard := tap.get_buffer(tap.get_frames_available())
	var turn := TAU * 440.0 / AudioServer.get_mix_rate()
	var sum := Vector2.ZERO
	for i in heard.size():
		sum += Vector2.from_angle(turn * i) * heard[i].x
	return 20.0 * log(sum.length() * 2.0 / maxf(heard.size(), 1.0) + 1e-5) / log(10.0)


func _app() -> void:
	tap.buffer_length = 0.5
	AudioServer.add_bus_effect(0, tap)
	m = script(APP).new()
	m._frozen = true
	root.add_child(m)
	m.jukebox.picks = 1  # nothing of its own comes in between
	var station: Node = script(STATION).new()
	m.jukebox.radio.queue_free()
	m.jukebox.radio = station
	m.add_child(station)
	await create_timer(1.0).timeout
	audio.play_net(OS.get_environment("DIR") + "/long.wav", 90.0)
	while audio.where() < 4.0:
		await process_frame
	loud()
	await wait(0.5)
	var usual := loud()
	m.off = true
	await wait(1.0)
	m.off = false
	await wait(0.6)
	expect("Verrutscht: die Musik läuft weiter, %.0f dB" % loud(), audio.sounding() and audio.where() > 5.4 and audio.net.url.ends_with("long.wav") and usual > -25.0)
	m.off = true
	await wait(4.0)
	loud()
	var place: float = audio.where()
	var state := func() -> Array: return [audio.phase, audio.clock.position, audio.part, audio.bass, m._auto_clock, audio.where()]
	var before: Array = state.call()
	m._auto = true
	await wait(1.2)
	expect("Abgesetzt: Stille (%.0f dB statt %.0f), Musik, Takt, Bilder und Automatik stehen bei %.2f s" % [loud(), usual, place],
		loud() < -70.0 and not audio.sounding() and state.call() == before and not m.visuals.can_process())
	m.off = false
	var from := tap.get_pushed_frames()  # the silent driver is slower than the clock when the computer is busy
	await wait(0.4)
	var soft := loud()
	await wait(0.9)
	loud()
	await wait(0.5)
	var back := loud()
	var went := (tap.get_pushed_frames() - from) / AudioServer.get_mix_rate()
	expect("Aufgesetzt: weiter ab %.2f s, jetzt %.2f, zu hören waren %.2f s, erst %.0f dB, dann %.0f" % [place, audio.where(), went, soft, back],
		went > 0.5 and absf(audio.where() - place - went) < 0.25 and soft < back - 3.0 and absf(back - usual) < 2.0 and m.visuals.can_process())
	expect("Der Takt geht weiter: Vertrauen %.2f, %.1f Schläge in %.2f s" % [audio.clock.confidence, audio.clock.position - before[1], went],
		audio.clock.confidence > 0.35 and absf(audio.clock.position - before[1] - went * 2.0) < 0.6)
	m._toggle_play()
	await wait(0.2)
	m.off = true
	await wait(4.0)
	m.off = false
	await wait(0.5)
	expect("Selbst auf Pause gedrückt: bleibt still", not audio.sounding() and m.visuals.can_process())
	m.jukebox.pick({"radio": 0})
	for long: float in [1.0, 25.0]:
		await wait(2.0)
		m.off = true
		await wait(4.0)
		var was: bool = audio.sounding()
		m._off_head._long += long
		m.off = false
		var now := -100.0
		for i in 12:  # a busy computer takes its time to enter a station
			await wait(0.4)
			now = loud()
			if i > 3 and now > usual - 6.0:
				break
		expect("Radio nach %.0f s: %s, %.0f dB, sonst %.0f, vorher %s, %d-mal eingestiegen" % [long, "neu eingestiegen" if station.entered > 1 else "aus dem Vorrat", now, usual, "still" if not was else "nicht still", station.entered],
			not was and audio.sounding() and station.entered == (2 if long > 20.0 else 1) and now > usual - 6.0)
	m.off = true
	await wait(4.0)
	m._toggle_play()
	await wait(3.0)
	expect("Ohne Brille Play gedrückt: sie spielt", audio.sounding() and m.visuals.can_process())
	m.off = false
	# What was on last was a file, in the window. Here nobody knows of it.
	m.radio.leave()
	audio.deck.close()
	m.last.file = OS.get_environment("DIR") + "/long.wav"
	m.last.station = "FM4"
	m.jukebox.begin()
	m.menu.choose(0)
	await wait(0.3)
	expect("Zuletzt lief im Fenster eine eigene Datei: hier geht es mit dem Radio weiter, und im Menü steht nichts davon", station.current == 1 and audio.own_current < 0 and m.own == null and m.menu._folds.size() == 2)
