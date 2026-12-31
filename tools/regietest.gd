extends SceneTree
## See tools/regietest.sh. The pieces: eight seconds of beat, six of break, and the beat again, louder;
## and a chord that swells and fades without a single stroke.

const RATE := 48000.0
const GAP := 0.4
const BREAK := 8.0
const DROP := 14.0
const LONG := 30.0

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
	m.jukebox.picks = 1
	root.add_child(m)
	m._lay_line([0, 1, 2, 3, 4, 5, 6] as Array[int])
	m.visuals.show_visual(m.visuals.ids.find(id))
	while m.visuals.shown() != m.visuals.index or m.visuals.blending():
		await process_frame


func _play(piece: String) -> void:
	m.jukebox.picks += 1  # what Audius answers later does not matter any more
	m.audius.leave()
	audio.play_net(OS.get_environment("SITE") + "/" + piece, LONG)


# --- Without the app

func _paper() -> void:
	_save("drop.wav", _drop_piece())
	_save("soft.wav", _soft_piece())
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
func _tour() -> void:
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
	quit(mini(bad, 1))


# --- With the app

## Thirty frames a second, where a beat was never bright enough for the old rule.
func _drop() -> void:
	await _open("metaballs", 30)
	m.visuals._now.peaks = false  # one that has nothing to say to a drop
	_play("drop.wav")
	m._auto_clock = 18.0
	var before: int = m.visuals.index
	var began := 0.0
	while audio.clock.time < LONG - 4.0:
		await process_frame
		if m.visuals.index != before and began == 0.0:
			began = audio.clock.time
		if began > 0.0 and not m.visuals.blending():
			break
	expect("Neues Bild fertig bei %.2f s, der Drop fällt bei %.0f s, Beginn %.2f s" % [audio.clock.time, DROP, began], absf(audio.clock.time - DROP) < 0.15 and began > DROP - 3.3)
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
	m._auto_clock = 50.0
	while m._auto_clock > 1.0 and audio.clock.time < LONG - 1.0:
		await process_frame
	expect("Der Tunnel bleibt über den Drop und geht mit der nächsten Phrase: bei %.2f s, erwartet %.2f s" % [audio.clock.time, DROP + 32 * GAP], absf(audio.clock.time - DROP - 32 * GAP) < 0.3)
	quit(mini(bad, 1))


func _soft() -> void:
	await _open("metaballs", 30)
	_play("soft.wav")
	while audio.clock.time < 1.0:
		await process_frame
	m._auto_clock = m.director.pace
	var late := 0.0
	while m._auto_clock > 1.0 and late < 12.0:
		await process_frame
		late = maxf(m._auto_clock - m.director.pace, late)
	expect("Ohne einen Schlag geht es %.1f s nach Ablauf weiter, %d Schläge" % [late, audio.beat_count], absf(late - 6.0) < 0.2)
	expect("Wie es gleich klingt: %s" % m.director.sound(), m.director.sound() == "ruhig")
	while m.visuals.blending():
		await process_frame
	# A hand holds on.
	OS.set_environment("KR_GRAB", "0.1,0,0")
	m._puppet = load("res://scripts/puppet.gd").new(m.camera, m.visuals)
	m._auto_clock = m.director.pace
	while m._auto_clock > 1.0 and m._auto_clock < m.director.pace + 7.0:
		await process_frame
	expect("Solange eine Hand hält, bleibt es", m._auto_clock > 1.0)
	OS.unset_environment("KR_GRAB")
	m._puppet = null
	await _wait(0.3)
	expect("Losgelassen geht es weiter", m._auto_clock < 1.0)
	while m.visuals.blending():
		await process_frame
	OS.set_environment("KR_GRAB", "0.1,0,0")
	m._puppet = load("res://scripts/puppet.gd").new(m.camera, m.visuals)
	m._auto_clock = m.director.pace
	await _wait(0.2)
	m.director._held = 89.0
	await _wait(0.5)
	var stays: bool = m._auto_clock > 1.0
	m.director._late = 6.0
	await _wait(1.0)
	expect("Aber höchstens 90 s", stays and m._auto_clock < 1.0)
	OS.unset_environment("KR_GRAB")
	m._puppet = null
	while m.visuals.blending():
		await process_frame
	m._auto_clock = m.director.pace
	await _wait(0.5)
	stays = m._auto_clock > 1.0
	m.director._part = -1  # as if the music had just turned a page
	await _wait(0.2)
	expect("Beginnt ein Abschnitt, geht es gleich weiter", stays and m._auto_clock < 1.0)
	audio.net.toggle()
	m._auto_clock = m.director.pace
	await _wait(7.0)
	expect("Ruht die Musik, ruht auch der Wechsel", m._auto_clock == m.director.pace)
	quit(mini(bad, 1))


## Somebody goes on twice, quickly, and the second visual is not ready yet: getting it ready waits for
## the end of the blend, so the blend must not wait for it.
func _hasty() -> void:
	await _open("metaballs", 60)
	var v: Node3D = m.visuals
	v.show_visual(v.ids.find("kaleidoskop"))
	while not v.blending():
		await process_frame
	v._fit.erase("oszilloskop-baender")
	v.show_visual(v.ids.find("oszilloskop-baender"))
	var began := Time.get_ticks_msec()
	while (v.index != v.ids.find("oszilloskop-baender") or v.blending()) and Time.get_ticks_msec() - began < 20000:
		await process_frame
	expect("Zweimal schnell weiter, das zweite noch nicht vorbereitet: %.1f s" % [(Time.get_ticks_msec() - began) * 0.001], v.names[v.index] == v.names[v.ids.find("oszilloskop-baender")] and not v.blending())
	quit(mini(bad, 1))


## Leaving takes its time once, not twice.
func _quit() -> void:
	await _open("metaballs", 60)
	var t0 := Time.get_ticks_msec()
	m._quit("Test")
	await _wait(1.25)
	var dark: float = m._curtain._cloth.albedo_color.a
	var loud := AudioServer.get_bus_volume_db(0)
	expect("Nach der Hälfte: Ton %.0f dB, Bild zu %.0f %% dunkel" % [loud, dark * 100.0], loud < -8.0 and loud > -20.0 and dark > 0.6 and dark < 0.9)
	m._curtain.down.disconnect(quit)
	var down := [0]
	m._curtain.down.connect(func() -> void: down[0] = Time.get_ticks_msec())
	await _wait(1.6)
	expect("Schluss nach %.1f s, dann still und dunkel" % ((down[0] - t0) / 1000.0), absi(down[0] - t0 - 2500) < 200 and AudioServer.get_bus_volume_db(0) < -70.0 and m._curtain._cloth.albedo_color.a == 1.0)
	_remember()
	var t1 := Time.get_ticks_msec()
	m.tree_exiting.connect(func() -> void: expect("Der zweite Druck beendet sofort", Time.get_ticks_msec() - t1 < 300))
	m._ask_quit()


## What is saved for the next start, and what a playlist keeps.
func _remember() -> void:
	var cfg := ConfigFile.new()
	var last: Node = m.last
	var radio: Node = m.radio
	var said := func() -> String: return "%s|%s|%s|%.0f" % [last.station, last.track, last.genre, last.place]
	radio.current = 1
	var fresh: bool = last.note(radio, m.audius, "tunnel", 0.0)
	last.write(cfg)
	last.station = ""
	last.read(cfg)
	expect("Sender gemerkt: %s, einmal gespeichert" % last.station, fresh and last.station == "FM4" and last.visual == "tunnel" and not last.note(radio, m.audius, "tunnel", 0.0))
	radio.current = -1
	last.genre = "Trance"
	m.audius.current = {"id": "abc", "title": "Geheim", "artist": "Wer", "seconds": 300.0}
	last.note(radio, m.audius, "tunnel", 0.0)
	last.write(cfg)
	last.read(cfg)
	expect("Titel gemerkt: %s" % said.call(), said.call() == "|abc|Trance|0" and "Geheim" not in cfg.encode_to_text())
	m.audius.current = {}
	var list: Array[Dictionary] = [{"id": "x"}, {"id": "abc"}]
	expect("Steht er in der Liste, geht es dort weiter, sonst ist er weg", last.find_in(list) == 1 and last.find_in([{"id": "x"}] as Array[Dictionary]) == -1)
	last._found = {"id": "abc", "title": "Geheim"}
	var other: Array[Dictionary] = [{"id": "x"}]
	expect("Sonst kommt er vornan", last.find_in(other) == 0 and other.size() == 2)
	cfg.set_value("zuletzt", "stelle", NAN)
	last.read(cfg)
	expect("Verdorbene Einträge stören nicht", last.place == 0.0)
