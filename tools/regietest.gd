extends SceneTree
## See tools/regietest.sh. The pieces: ten seconds of beat, ten of break, and the beat again, louder;
## and a chord that swells and fades without a single stroke.

const RATE := 48000.0
const GAP := 0.4
const BREAK := 10.0
const DROP := 20.0
const LONG := 38.0

var m: Node3D  # the app
var audio: Node
var bad := 0


func expect(what: String, good: bool) -> void:
	print("REGIETEST %s: %s" % ["ok" if good else "FEHLER", what])
	bad += int(not good)


func _init() -> void:
	call_deferred("_" + OS.get_environment("PART"))


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


## The app as it starts, with nothing playing, showing this visual at so many frames per second.
func _open(id: String, fps: int) -> void:
	Engine.max_fps = fps
	audio = root.get_node("Audio")
	m = load("res://scripts/main.gd").new()
	m._frozen = true
	m._picks = 1
	root.add_child(m)
	m._lay_line([0, 1, 2, 3, 4, 5, 6] as Array[int])
	m.visuals.show_visual(m.visuals.ids.find(id))
	while m.visuals.shown() != m.visuals.index or m.visuals.blending():
		await process_frame


func _play(piece: String) -> void:
	m.audius.leave()
	audio.play_net(OS.get_environment("SITE") + "/" + piece, LONG)


# --- Without the app

func _paper() -> void:
	_save("drop.wav", _drop_piece())
	_save("soft.wav", _soft_piece())
	_mixed()
	quit(mini(bad, 1))


func _drop_piece() -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var out := PackedVector2Array()
	out.resize(int(LONG * RATE))
	for n in int(LONG / GAP) - 1:
		var t := 0.02 + n * GAP
		if t > BREAK and t < DROP:
			continue
		var loud := 0.45 if t < BREAK else 0.7
		for i in int(0.2 * RATE):
			var x := i / RATE
			out[int(t * RATE) + i] += Vector2.ONE * (loud * exp(-x * 14.0) * sin(TAU * (48.0 * x + 5.0 * (1.0 - exp(-x * 35.0)))) + 0.1 * exp(-x * 300.0) * rng.randf_range(-1, 1))
			if i < 2400:
				out[int((t + GAP * 0.5) * RATE) + i] += Vector2.ONE * 0.09 * exp(-x * 70.0) * rng.randf_range(-1, 1)
	for i in range(int(BREAK * RATE), int(DROP * RATE)):
		out[i] += _chord(i / RATE) * 0.05 * minf((i / RATE - BREAK) * 3.0, 1.0) * minf((DROP - i / RATE) * 5.0, 1.0)
	return out


func _soft_piece() -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(int(LONG * RATE))
	for i in out.size():
		out[i] = _chord(i / RATE) * (0.06 + 0.03 * sin(i / RATE * 0.9))
	return out


func _chord(x: float) -> Vector2:
	var sum := Vector2.ZERO
	for hz: float in [220.0, 331.0, 441.0, 1760.0]:
		sum += Vector2(sin(TAU * hz * x), sin(TAU * hz * x + 2.0))
	return sum


func _save(name: String, piece: PackedVector2Array) -> void:
	var bytes := PackedByteArray()
	bytes.resize(piece.size() * 4)
	for i in piece.size():
		bytes.encode_s16(i * 4, int(clampf(piece[i].x, -1, 1) * 32767))
		bytes.encode_s16(i * 4 + 2, int(clampf(piece[i].y, -1, 1) * 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = true
	wav.mix_rate = int(RATE)
	wav.data = bytes
	wav.save_to_wav(OS.get_environment("PIECES") + "/" + name)


## A thousand visuals in mixed order: nine that drive and five that are calm, as in the app.
func _mixed() -> void:
	var line: Array[int] = []
	line.assign(range(14))
	for sound: String in ["treibend", "ruhig", ""]:
		var tour := Tour.new()
		tour.mood = func(i: int) -> String: return "ruhig" if i in [2, 5, 8, 10, 12] else "treibend"
		tour.lay(line, true)
		var seen: Array[int] = [tour.first()]
		tour.arrive(seen[0])
		var again := 0
		var row := 0
		var most := 0
		var fits := 0
		for n in 1000:
			var i := tour.step(1, sound)
			tour.arrive(i)
			again += int(i in seen.slice(-5))
			row = row + 1 if tour.mood.call(i) == "treibend" else 0
			most = maxi(most, row)
			fits += int(tour.mood.call(i) == sound)
			seen.append(i)
		var kinds := {}
		for i in seen:
			kinds[i] = true
		expect("Gemischt, die Musik ist %s: %d-mal zu früh wieder, höchstens %d treibende am Stück, %d %% passen, %d verschiedene" % [
			sound if sound != "" else "unbekannt", again, most, fits / 10, kinds.size()],
			again == 0 and most <= 2 and kinds.size() == 14 and (sound == "" or fits > 600))
	var tour := Tour.new()
	tour.gone = func(i: int) -> bool: return i == 1
	tour.lay([3, 1, 2] as Array[int], false)
	tour.arrive(3)
	var next := tour.step(1)
	tour.arrive(next)
	tour.arrive(9)
	expect("Auf der Linie: abgelaufenes wird übersprungen, nach einem Abstecher geht es weiter", next == 2 and tour.step(1) == 3 and tour.step(-1) == 2)
	tour.lay([4] as Array[int], true)
	expect("Eine Linie mit einem Visual bleibt dabei", tour.step(1) == 4)


# --- With the app

## Thirty frames a second, where a beat was never bright enough for the old rule.
func _drop() -> void:
	await _open("metaballs", 30)
	_play("drop.wav")
	m._auto_clock = 12.0
	var before: int = m.visuals.index
	var began := 0.0
	while audio.clock.time < LONG - 4.0:
		await process_frame
		if m.visuals.index != before and began == 0.0:
			began = audio.clock.time
		if began > 0.0 and not m.visuals.blending():
			break
	expect("Neues Bild fertig bei %.2f s, der Drop fällt bei %.0f s, Beginn %.2f s" % [audio.clock.time, DROP, began], absf(audio.clock.time - DROP) < 0.15 and began > 17.0)
	expect("Wie es gleich klingt: %s" % m.director.sound(), m.director.sound() == "treibend")
	m._auto_clock = 100.0  # long enough, but the drop has just fallen
	while audio.clock.time < DROP + 6.5:
		await process_frame
	expect("Solange er nachklingt, bleibt es", m.visuals.shown() == m.visuals.index and m._auto_clock > 100.0)
	while m._auto_clock > 100.0 and audio.clock.time < LONG - 1.0:
		await process_frame
	expect("Das nächste kommt nach 32 Schlägen: bei %.2f s, erwartet %.2f s" % [audio.clock.time, DROP + 32 * GAP], absf(audio.clock.time - DROP - 32 * GAP) < 0.25)
	quit(mini(bad, 1))


## This one bursts with the drop by itself. And even fewer frames.
func _peaks() -> void:
	await _open("tunnel", 13)
	_play("drop.wav")
	m._auto_clock = 45.0
	while m._auto_clock > 1.0 and audio.clock.time < LONG - 1.0:
		await process_frame
	expect("Der Tunnel bleibt über den Drop und geht mit der nächsten Phrase: bei %.2f s, erwartet %.2f s" % [audio.clock.time, DROP + 32 * GAP], absf(audio.clock.time - DROP - 32 * GAP) < 0.3)
	quit(mini(bad, 1))


func _soft() -> void:
	await _open("metaballs", 30)
	_play("soft.wav")
	while audio.clock.time < 1.0:
		await process_frame
	var t0: float = audio.clock.time
	m._auto_clock = m.director.pace
	while m._auto_clock > 1.0 and audio.clock.time < t0 + 12.0:
		await process_frame
	expect("Ohne einen Schlag geht es %.1f s nach Ablauf weiter, %d Schläge" % [audio.clock.time - t0, audio.beat_count], absf(audio.clock.time - t0 - 6.0) < 0.4)
	expect("Wie es gleich klingt: %s" % m.director.sound(), m.director.sound() == "ruhig")
	while m.visuals.blending():
		await process_frame
	# A hand holds on.
	OS.set_environment("KR_GRAB", "0.1,0,0")
	m._auto_clock = m.director.pace
	t0 = audio.clock.time
	while m._auto_clock > 1.0 and audio.clock.time < t0 + 9.0:
		await process_frame
	expect("Solange eine Hand hält, bleibt es", m._auto_clock > 1.0)
	OS.unset_environment("KR_GRAB")
	await _wait(0.3)
	expect("Losgelassen geht es weiter", m._auto_clock < 1.0)
	while m.visuals.blending():
		await process_frame
	OS.set_environment("KR_GRAB", "0.1,0,0")
	m._auto_clock = m.director.pace
	await _wait(0.2)
	m.director._held = 89.0
	await _wait(0.5)
	var stays: bool = m._auto_clock > 1.0
	m.director._late = 6.0
	await _wait(1.0)
	expect("Aber höchstens 90 s", stays and m._auto_clock < 1.0)
	OS.unset_environment("KR_GRAB")
	audio.net.toggle()
	m._auto_clock = m.director.pace
	await _wait(7.0)
	expect("Ruht die Musik, ruht auch der Wechsel", m._auto_clock == m.director.pace)
	quit(mini(bad, 1))


func _quit() -> void:
	quit(mini(bad, 1))
