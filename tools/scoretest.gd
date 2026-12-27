extends SceneTree
## See tools/scoretest.sh. The piece: eight seconds of dry, dark beat, eight seconds of break
## with a wide, bright pad, and the beat again, louder.

const RATE := 48000.0
const GAP := 0.5
const BREAK := 8.0
const DROP := 16.0
const LONG := 25.0

var kicks: Array[float] = []
var snares: Array[float] = []
var hats: Array[float] = []
var bad := 0
var audio: Node


func expect(what: String, good: bool) -> void:
	print("SCORETEST %s: %s" % ["ok" if good else "FEHLER", what])
	bad += int(not good)


func _init() -> void:
	for n in int(LONG / GAP) - 1:
		var t := 0.02 + n * GAP
		if t < BREAK or t > DROP:
			kicks.append(t)
			hats.append(t + GAP * 0.5)
			if n % 2 == 1:
				snares.append(t)
	match OS.get_environment("PART"):
		"paper": _paper()
		"break": _break()
		"net": _heard.call_deferred(true)
		"file": _heard.call_deferred(false)


func _kick(x: float) -> float:
	return 0.7 * exp(-x * 14.0) * sin(TAU * (48.0 * x + 5.0 * (1.0 - exp(-x * 35.0))))


func _make() -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var out := PackedVector2Array()
	out.resize(int(LONG * RATE))
	var add := func(times: Array[float], seconds: float, sound: Callable) -> void:
		for t in times:
			for i in int(seconds * RATE):
				out[int(t * RATE) + i] += Vector2.ONE * sound.call(i / RATE)
	add.call(kicks, 0.25, func(x: float) -> float: return _kick(x) + 0.1 * exp(-x * 300.0) * rng.randf_range(-1, 1))
	add.call(snares, 0.2, func(x: float) -> float:
		return 0.28 * exp(-x * 18.0) * rng.randf_range(-1, 1) + 0.2 * exp(-x * 25.0) * sin(TAU * 190.0 * x))
	add.call(hats, 0.06, func(x: float) -> float: return 0.09 * exp(-x * 70.0) * rng.randf_range(-1, 1))
	for i in range(int(BREAK * RATE), int(DROP * RATE)):
		var x := i / RATE
		var loud := 0.05 * minf((x - BREAK) * 3.0, 1.0) * minf((DROP - x) * 5.0, 1.0)
		for hz: float in [220.0, 331.0, 1760.0, 2640.0, 5280.0]:
			out[i] += Vector2(sin(TAU * hz * x), sin(TAU * hz * x + 2.0)) * loud
	for i in out.size():
		out[i] += Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 0.0004
	return out


func _paper() -> void:
	var piece := _make()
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
	wav.save_to_wav(OS.get_environment("PIECE"))
	var score := Score.new()
	score.threaded = false
	score.begin()
	var t0 := Time.get_ticks_usec()
	for a in range(0, piece.size(), 8192):
		score.feed(piece.slice(a, a + 8192))
		score.work(0.0, RATE, 10.0)
	expect("Rechenzeit %.0f ms je Sekunde Musik" % ((Time.get_ticks_usec() - t0) / 1000.0 / LONG), true)
	for kind: Array in [["Bassdrum", Score.KICK, kicks], ["Snare", Score.SNARE, snares], ["Hi-Hat", Score.HAT, hats]]:
		var got: Array[float] = []
		for e in score.events:
			if int(e.y) == kind[1]:
				got.append(e.x)
		_compare(kind[0], kind[2].filter(func(t: float) -> bool: return t < score.until - 3.0), got, 0.02)
	var bass := func(at: float) -> float:
		var loudest := Score.FLOOR
		for i in 50:
			loudest = maxf(loudest, score.tones[int(at * Score.HOPS) + i].x)
		return loudest
	expect("Lautstärke je Tonbereich: Bass im Beat %.0f dB, in der Pause %.0f" % [bass.call(4.0), bass.call(12.0)],
		score.tones.size() == score.low.size() and bass.call(4.0) > bass.call(12.0) + 15.0)
	var turns := score.events.filter(func(e: Vector3) -> bool: return int(e.y) in [Score.PAD, Score.DROP])
	expect("Fläche ab %.0f s und Drop bei %.0f s erkannt: %s" % [BREAK, DROP, turns], turns.size() == 2
		and int(turns[0].y) == Score.PAD and absf(turns[0].x - BREAK) < 0.4 and int(turns[1].y) == Score.DROP and absf(turns[1].x - DROP) < 0.15)
	quit(mini(bad, 1))


## A break that sets traps: a single stroke at 14 s, and from 22 s on a quiet bass that swells and
## stumbles into the drop at 24 s.
func _break() -> void:
	var piece := PackedVector2Array()
	piece.resize(int(36.0 * RATE))
	for i in piece.size():
		var t := i / RATE
		var bass := 0.004
		if t < 8.0 or t >= 24.0:
			bass = 0.15
			piece[i] += Vector2.ONE * _kick(fmod(t, 0.5))
		elif t >= 14.0 and t < 14.4:
			piece[i] += Vector2.ONE * _kick(t - 14.0)
		elif t >= 22.0:
			bass = 0.02 + 0.02 * int((t - 22.0) / 0.7)
		piece[i] += Vector2.ONE * (bass * sin(TAU * 62.0 * t) + 0.05 * sin(TAU * 440.0 * t))
	for far: float in [30.0, 1.8]:
		var score := Score.new()
		score.threaded = false
		score.begin()
		for a in range(0, piece.size(), 8192):
			score.feed(piece.slice(a, a + 8192))
			score.work(0.0, RATE, far)
		var drops := score.events.filter(func(e: Vector3) -> bool: return int(e.y) == Score.DROP)
		expect("%.1f s vorausgehört, Einsatz bei 24 s nach leisem Bass%s: %s" % [far, ", ein einzelner Schlag bei 14 s" if far > 8.0 else "", drops],
			not drops.is_empty() and absf(drops[-1].x - 24.0) < 0.1 and (drops.size() == 1 or far < 8.0))
	_soft.call_deferred()


## Every other bass drum comes without the loud snare that lifts the first, over a bass that never rests.
func _soft() -> void:
	audio = root.get_node("Audio")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var piece := PackedVector2Array()
	piece.resize(int(16.0 * RATE))
	for i in piece.size():
		var t := i / RATE
		var x := fmod(t, 1.0)
		piece[i] = Vector2.ONE * (0.8 * _kick(fmod(t, 0.5)) + 0.16 * sin(TAU * 58.0 * t)
			+ 0.6 * exp(-x * 18.0) * rng.randf_range(-1, 1) + 0.002 * rng.randf_range(-1, 1))
	_write_down(piece)
	var truth := range(4, 24).map(func(n: int) -> float: return n * 0.5)
	for sure: float in [1.0, 0.0]:
		audio.clock.confidence = sure
		audio.clock.period = 0.5
		var got: Array[float] = []
		for e: Vector3 in audio.score.struck(1.8, 12.0):
			audio.clock.time = e.x
			audio.clock.position = e.x / 0.5
			audio.kick = 0.0
			audio._strike(int(e.y), e.z)
			if audio.kick > 0.3 and (got.is_empty() or e.x - got[-1] > 0.1):
				got.append(e.x)
		if sure > 0.5:
			_compare("Bassdrum ohne Snare", truth, got, 0.02)
		else:
			expect("ohne Takt nur die deutlichen: %d von %d" % [got.size(), truth.size()], got.size() >= 9 and got.size() < 16)
	_speak()
	_trust(true)
	_trust(false)
	quit(mini(bad, 1))


func _write_down(piece: PackedVector2Array) -> void:
	var score := Score.new()
	score.threaded = false
	score.begin()
	for a in range(0, piece.size(), 8192):
		score.feed(piece.slice(a, a + 8192))
		score.work(0.0, RATE, 10.0)
	audio.score = score


## A voice: syllables of uneven length on a tone of 115 Hz with its overtones. They look like drums, but nothing is deep.
func _speak() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var piece := PackedVector2Array()
	while piece.size() < 14.0 * RATE:
		var long := int(rng.randf_range(0.14, 0.34) * RATE)
		var loud := rng.randf_range(0.1, 0.25)
		for i in long:
			var t := piece.size() / RATE
			var v := 0.0
			for n in range(1, 8):
				v += sin(TAU * 115.0 * n * t) / n
			piece.append(Vector2.ONE * loud * v * minf(i / 700.0, 1.0) * maxf(1.0 - i / float(long) * 1.2, 0.0))
	_write_down(piece)
	audio.clock.confidence = 0.0
	var hard: Array[float] = []
	for e: Vector3 in audio.score.struck(1.0, 12.0):
		audio.clock.time = e.x
		audio.kick = 0.0
		audio._strike(int(e.y), e.z)
		if audio.kick > 0.0:
			hard.append(audio.kick)
	expect("Sprache: %d vermeintliche Bassdrums, stärkste %.2f" % [hard.size(), 0.0 if hard.is_empty() else hard.max()], hard.size() > 5 and hard.max() < 0.4)


## A bass that rolls in sixteenths hides the beat, which has to be believed all the same. A pad
## that merely quivers has none.
func _trust(rolling: bool) -> void:
	var score := Score.new()
	score.begin()
	var clock := BeatClock.new()
	clock.threaded = false
	for i in 3000:
		var t := i / 100.0
		if rolling:
			score.low.append(0.02 + 0.5 * exp(-fmod(t, 0.12) * 25.0) + 0.3 * exp(-fmod(t, 0.48) * 25.0))
			if i % 48 == 0:
				score.events.append(Vector3(t, Score.KICK, 1.0))
		else:
			score.low.append(0.02 + 0.015 * sin(TAU * 20.0 * t))
		score.snap.append(1e-6)
		score.deep.append(0.01)
	for i in 1200:
		clock.advance(1.0 / 60.0, i / 60.0, score)
	if rolling:
		expect("rollender Bass: Takt %.0f/min (%.2f)" % [60.0 / clock.period, clock.confidence], absf(clock.period - 0.48) < 0.01 and clock.confidence > 0.5)
	else:
		expect("Fläche ohne Schlag: kein Takt (%.2f)" % clock.confidence, clock.confidence < 0.35)


func _compare(what: String, truth: Array, got: Array[float], tolerance: float) -> void:
	var hit := 0
	var off := 0.0
	var worst := 0.0
	for t: float in truth:
		var best := 9.0
		for g in got:
			best = g - t if absf(g - t) < absf(best) else best
		if absf(best) <= tolerance:
			hit += 1
			off += best * 1000.0
			worst = maxf(worst, absf(best) * 1000.0)
	expect("%s: %d von %d getroffen, %d gemeldet, im Mittel %+.0f ms, höchstens %.0f ms daneben" % [what, hit, truth.size(), got.size(), off / maxi(hit, 1), worst],
		hit >= truth.size() - 1 and got.size() <= truth.size() * (1.35 if what != "Hi-Hat" else 2.2))


## The place moves in steps, and the silent sound card runs a little slow: a line through half a
## second on both sides tells what was heard at that moment.
func _place(places: PackedVector2Array, wall: float) -> float:
	var mean := Vector2.ZERO
	var near := PackedVector2Array()
	for p in places:
		if absf(p.x - wall) < 0.5:
			near.append(p)
			mean += p
	mean /= maxi(near.size(), 1)
	var up := 0.0
	var along := 1e-9
	for p in near:
		up += (p.x - mean.x) * (p.y - mean.y)
		along += (p.x - mean.x) * (p.x - mean.x)
	return mean.y + (wall - mean.x) * up / along


## The picture waits until the sound is heard, and longer if the listener wants it later.
func _shift() -> void:
	audio.latency = 0.1
	var shown := []
	for late: float in [0.0, 0.2, -0.3]:
		audio.offset = -late
		audio._spectra.clear()
		var i := 0
		while audio._when_heard(PackedFloat32Array([i]), 0.01)[0] < 100.0:
			i += 1
		shown.append((i - 100) * 10)
	expect("Bänder bei Versatz 0, 200 und -300 ms: %s ms später" % [shown], absi(shown[0] - 70) < 15 and absi(shown[1] - 270) < 15 and shown[2] == 0)
	var rate := AudioServer.get_mix_rate()
	audio._recent.resize(int(rate))
	for i in audio._recent.size():
		audio._recent[i] = Vector2.ONE * i / rate * 0.3  # a slope that starts at 0
	audio.offset = -0.2
	audio._read_wave()
	var due: float = 1.0 - 0.3 + AudioServer.get_time_since_last_mix()
	var end: float = audio.wave[127] / (audio.wave[127] - audio.wave[0]) * 127 * 8 / rate
	expect("Wellenform endet bei %.3f s statt %.3f s" % [end, due], absf(end - due) < 0.003)
	audio._recent.clear()
	audio._spectra.clear()


## Plays it, and notes when each value jumps.
func _heard(from_net: bool) -> void:
	audio = root.get_node("Audio")
	Engine.max_fps = 90
	await process_frame
	_shift()
	# The driver used here reports no latency, so say there was one. And the listener wants it even later.
	audio._asked = -INF
	audio.latency = 0.1
	audio.offset = -0.05
	var path := OS.get_environment("SITE") + "/piece.wav" if from_net else OS.get_environment("PIECE")
	var t0 := Time.get_ticks_msec()
	if from_net:
		audio.play_net(path, LONG)
	else:
		audio.tracks.assign([path])
		audio.play_index(0)
	var before := [0.0, 0.0, 0.0]
	var got: Array = [[] as Array[float], [] as Array[float], [] as Array[float]]
	var said := {}
	var tops: Array[float] = []  # how high the beat jumps
	var beat := 0.0
	var began := -1.0
	var known := INF
	var slowest := 0.0
	var last := Time.get_ticks_usec()
	var places := PackedVector2Array()  # clock on the wall, place in the piece
	while Time.get_ticks_msec() - t0 < LONG * 1000.0 - 500.0 and not said.has(23.0):
		await process_frame
		slowest = maxf(slowest, (Time.get_ticks_usec() - last) / 1000.0)
		last = Time.get_ticks_usec()
		var mixed: float = audio.net.position() if from_net else audio._fed
		if mixed > 0.0 and began < 0.0:
			began = (Time.get_ticks_msec() - t0) / 1000.0
		var wall := (Time.get_ticks_usec() - t0 * 1000) / 1e6
		var now := mixed + AudioServer.get_time_since_last_mix() - 0.15
		if now > 0.0:
			places.append(Vector2(wall, now))
		var values := [audio.kick, audio.snare, audio.hat]
		for k in 3:
			if values[k] > before[k] + 0.2:
				got[k].append(wall)
			before[k] = values[k]
		if audio.beat > beat:
			tops.append(audio.beat)
		beat = audio.beat
		if now > 2.0 and now < 3.0:
			known = minf(known, audio.score.until - now)
		for t: float in [7.0, 12.0, 15.8, 16.4, 23.0]:
			if now >= t and not said.has(t):
				said[t] = {"wide": audio.wide, "bright": audio.bright, "tension": audio.tension, "drop": audio.drop,
					"pad": audio.pad, "beat": 60.0 / audio.clock.period, "sure": audio.clock.confidence, "part": audio.part, "phrase": audio.phrase()}
	for list: Array[float] in got:
		for i in list.size():
			list[i] = _place(places, list[i])
	var name := "Netz" if from_net else "Datei"
	expect("%s: Ton nach %.2f s, %.1f s vorausgehört, längstes Bild %.0f ms" % [name, began, known, slowest], began < 1.5 and (known > 10.0 or not from_net))
	expect("%d Schläge, im Bild des Schlags genau %.2f" % [tops.size(), tops.min()], tops.size() > 20 and tops.min() == 1.0)
	var kinds := [["Bassdrum", kicks], ["Snare", snares], ["Hi-Hat", hats]]
	for k in 3:
		if from_net:
			_compare(kinds[k][0], kinds[k][1].filter(func(t: float) -> bool: return t > 0.3 and t < LONG - 2.0), got[k], 0.035)
		elif k == 0:  # nobody looks ahead: seen when it is there, and this driver mixes 93 ms at once
			_compare(kinds[k][0], kinds[k][1].filter(func(t: float) -> bool: return t > 1.0 and t < LONG - 2.0), got[k], 0.13)
	var a: Dictionary = said[7.0]
	var b: Dictionary = said[12.0]
	var c: Dictionary = said[23.0]
	expect("Takt %.0f/min (%.2f)" % [a.beat, a.sure], absf(a.beat - 60.0 / GAP) < 2.0 and a.sure > 0.5)
	expect("Weite %.2f, in der Fläche %.2f, danach %.2f" % [a.wide, b.wide, c.wide], b.wide > a.wide + 0.2 and b.wide > c.wide + 0.2)
	expect("Helligkeit %.2f, in der Fläche %.2f, danach %.2f" % [a.bright, b.bright, c.bright], b.bright > a.bright + 0.15 and b.bright > c.bright + 0.15)
	if from_net:
		expect("Spannung mitten in der Pause %.2f, kurz vor dem Drop %.2f, danach %.2f; Drop %.2f; Fläche %.2f" % [b.tension, said[15.8].tension, said[16.4].tension, said[16.4].drop, b.pad],
			b.tension > 0.05 and said[15.8].tension > 0.7 and said[16.4].tension < 0.25 and said[16.4].drop > 0.5 and b.pad > 0.1)
		# The pad sets in after 16 beats, the drop after 32. That is where the phrase ends too, but it is one section.
		var parts := [a, b, said[15.8], said[16.4], c].map(func(at: Dictionary) -> int: return at.part)
		expect("Abschnitte %s, Schläge bis zum nächsten bei 7, 12, 15.8 und 23 s: %.1f %.1f %.1f %.1f" % [parts, a.phrase, b.phrase, said[15.8].phrase, c.phrase],
			parts == [0, 1, 1, 2, 2] and absf(a.phrase - 18.0) < 0.6 and absf(b.phrase - 8.0) < 0.6 and absf(said[15.8].phrase - 0.4) < 0.4 and absf(c.phrase - 18.0) < 0.6)
	audio.player.stop()
	audio.net.close()
	await process_frame
	quit(mini(bad, 1))
