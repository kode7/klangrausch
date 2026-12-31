extends SceneTree
## See tools/playertest.sh. What leaves the bus "Master" is written down and measured afterwards.

const BLOCK := 480  # ten milliseconds
# Audius with our own server. It names the autoload Audio, which is not there yet when this script is read.
const SHOP := """extends Audius
func _address(t: Dictionary) -> String: return OS.get_environment("SITE") + t.id
func _about(_t: Dictionary) -> String: return OS.get_environment("SITE") + "/one.wav"
"""

var audio: Node
var shop: Node
var site := OS.get_environment("SITE")
var part := OS.get_environment("PART")
var tap := AudioEffectCapture.new()
var heard := PackedVector2Array()
var bad := 0


func expect(what: String, good: bool) -> void:
	print("PLAYERTEST %s %s: %s" % ["ok" if good else "FEHLER", part, what])
	bad += int(not good)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.max_fps = 90
	audio = root.get_node("Audio")
	tap.buffer_length = 2.0
	AudioServer.add_bus_effect(0, tap)
	process_frame.connect(func() -> void: heard.append_array(tap.get_buffer(tap.get_frames_available())))
	var script := GDScript.new()
	script.source_code = SHOP
	script.reload()
	shop = script.new()
	root.add_child(shop)
	await process_frame
	await call("_" + part)
	shop.leave()
	audio.deck.close()
	await wait(0.3)
	quit(mini(bad, 1))


func wait(seconds: float) -> void:
	await create_timer(seconds).timeout


## Until it is so, or too late. Returns the seconds it took.
func until(what: Callable, most: float) -> float:
	var t := Time.get_ticks_msec()
	while not what.call() and Time.get_ticks_msec() - t < most * 1000.0:
		await process_frame
	return (Time.get_ticks_msec() - t) / 1000.0


func queue(files: Array) -> void:
	shop.list.assign(files.map(func(f: Array) -> Dictionary: return {"id": f[0], "title": f[0], "artist": "", "seconds": float(f[1])}))
	shop.play(0)


## Loudness of a stretch in decibels, all of it or around one tone.
func loud(from: int, to: int, tone := 0.0) -> float:
	var sum := 0.0
	var turn := Vector2.ZERO
	from = clampi(from, 0, heard.size())
	to = clampi(to, from, heard.size())
	for i in range(from, to):
		var v := (heard[i].x + heard[i].y) * 0.5
		sum += v * v
		if tone > 0.0:
			turn += Vector2.from_angle(TAU * tone * i / AudioServer.get_mix_rate()) * v
	var n := maxf(to - from, 1.0)
	return 10.0 * log((2.0 * turn.length_squared() / (n * n) if tone > 0.0 else sum / n) + 1e-10) / log(10.0)


## The longest hole in seconds.
func hole(from: int, to: int) -> float:
	var worst := 0
	var now := 0
	for at in range(from, to - BLOCK, BLOCK):
		now = now + 1 if loud(at, at + BLOCK) < -50.0 else 0
		worst = maxi(worst, now)
	return worst * 0.01


## Bass drums known ahead that do not fall on this beat.
func strays(gap: float) -> Vector2i:
	var kicks: Array = audio.score.events.filter(func(e: Vector3) -> bool: return int(e.y) == Score.KICK)
	return Vector2i(kicks.filter(func(e: Vector3) -> bool: return absf(wrapf(e.x, -gap * 0.5, gap * 0.5)) > 0.04).size(), kicks.size())


func _follow() -> void:
	queue([["/one.wav", 10], ["/two.wav", 40], ["/fades.wav", 11]])
	await until(func() -> bool: return audio.net.has_begun(), 5.0)
	var steps := [0.0, audio.clock.position]  # largest, last
	process_frame.connect(func() -> void:
		steps[0] = maxf(steps[0], absf(audio.clock.position - steps[1]))
		steps[1] = audio.clock.position)
	await until(func() -> bool: return audio.net.position() > 1.0, 3.0)
	var began := heard.size()
	await until(func() -> bool: return audio.net.position() > 6.0, 9.0)
	var beat: float = audio.clock.period
	await until(func() -> bool: return shop._at == 1, 9.0)
	var turned := heard.size()
	var a := strays(0.6)
	expect("Zweiter Titel läuft ab %.1f s, Vorausschau %.0f s, %d von %d Schlägen neben seinem Takt" % [audio.net.position(), audio.score.until - audio.net.position(), a.x, a.y],
		absf(audio.net.position() - 2.4) < 0.3 and audio.score.until - audio.net.position() > 15.0 and a.x == 0 and a.y > 20)
	await wait(1.5)
	expect("Taktuhr 1,5 s danach %.3f statt %.3f s je Schlag, Vertrauen %.2f, größter Sprung %.2f Schläge" % [audio.clock.period, beat, audio.clock.confidence, steps[0]],
		absf(beat - 0.5) < 0.02 and absf(audio.clock.period - 0.6) < 0.02 and audio.clock.confidence > 0.4 and steps[0] < 0.8)
	await until(func() -> bool: return audio.net.position() > 5.0, 4.0)
	var skipped := heard.size()
	shop.step(1)
	expect("Weiter: der alte läuft, bis der neue da ist", audio.seeking() and audio.where() == 0.0 and audio.net.url.ends_with("two.wav") and shop.current.id == "/fades.wav")
	var took: float = await until(func() -> bool: return not audio.seeking(), 6.0)
	await wait(1.0)
	expect("Er kommt nach %.1f s" % took, audio.net.url.ends_with("fades.wav"))
	await until(func() -> bool: return shop._at == 0, 14.0)
	var ends := heard.size()
	await wait(0.6)
	# Only now, since all this takes longer than the sound card can wait.
	var both := 0
	for at in range(turned - 96000, turned + 96000, 4800):
		both += int(loud(at, at + 4800, 440.0) > -40.0 and loud(at, at + 4800, 1100.0) > -40.0)
	expect("Übergang: längste Stille %.2f s, beide zusammen %.1f s" % [hole(began, skipped), both * 0.1], hole(began, skipped) < 0.1 and both > 12 and both < 30)
	var fall := loud(began, began + 48000) - loud(ends - 24000, ends - 9600)
	expect("Nach dem Sprung und bis in den nächsten, der einsetzt, wenn der alte um %.0f dB ausgeklungen ist: längste Stille %.2f s" % [fall, hole(skipped, heard.size())],
		fall > 9.0 and hole(skipped, heard.size()) < 0.1)


func _jump() -> void:
	audio.play_net(site + "/long.wav", 90.0)
	await until(func() -> bool: return audio.net.ahead() > 28.0 and audio.net.position() > 1.0, 12.0)
	var pid: int = audio.net._pipe.get("pid", 0)
	var from := heard.size()
	audio.net.level.gain = 7.0
	audio.seek(20.25)
	expect("Dabei bleibt es so laut: %+.1f dB" % audio.net.level.gain, audio.net.level.gain > 6.5)
	var at_once: bool = not audio.seeking() and absf(audio.where() - 20.25) < 0.1
	await until(func() -> bool: return audio.where() > 22.0, 5.0)
	var on := 0
	for e: Vector3 in audio.score.struck(audio.clock.time - 1.0, audio.clock.time + 3.0):
		on += int(int(e.y) == Score.KICK)
	expect("Innerhalb des Vorrats: sofort und ohne neue Verbindung, %d Schläge aus 4 s sind bekannt" % on,
		at_once and pid == audio.net._pipe.get("pid", 0) and on >= 7 and on <= 9)
	var rest := 32.0 - fposmod(audio.clock.time * 2.0, 32.0)
	expect("Bis zur neuen Phrase %.1f Schläge, richtig %.1f" % [audio.phrase(), rest], absf(audio.phrase() - rest) < 1.0)
	audio.seek(19.0)
	expect("Ein Stück zurück auch", not audio.seeking() and pid == audio.net._pipe.get("pid", 0) and absf(audio.where() - 19.0) < 0.1)
	await wait(0.7)
	audio.seek(75.0)
	var goes_on: bool = audio.seeking() and audio.where() == 75.0 and audio.net.position() < 30.0 and audio.net.sounding()
	var took: float = await until(func() -> bool: return not audio.seeking(), 6.0)
	expect("Weit nach vorn: der alte Ton läuft %.1f s weiter, dann %.1f s" % [took, audio.where()], goes_on and absf(audio.where() - 75.0) < 0.5)
	await wait(1.0)
	var to := heard.size()
	audio.toggle()
	audio.seek(40.0)
	await wait(2.0)
	var still: bool = not audio.net.sounding() and absf(audio.where() - 40.0) < 0.1
	audio.toggle()
	await until(func() -> bool: return audio.net.position() > 40.5, 3.0)
	expect("Springen in der Pause bleibt still, danach %.1f s" % audio.where(), still and absf(audio.where() - 40.6) < 0.3)
	expect("Längste Stille über alle Sprünge %.2f s" % hole(from, to), hole(from, to) < 0.1)


func _broken() -> void:
	queue([["/slow/long.wav", 90], ["/two.wav", 40]])
	await until(func() -> bool: return audio.net.position() > 4.0, 8.0)
	await _tell("off")
	var lasted: float = await until(func() -> bool: return shop._tries > 0, 25.0)
	var place: float = audio.where()
	expect("Netz weg: noch %.1f s Musik, dann \"%s\" bei %.1f s" % [lasted, shop.title(), place], shop._at == 0 and place > 5.0 and audio.seeking() and shop._tries == 1)
	await wait(5.0)
	await _tell("on")
	var took: float = await until(func() -> bool: return not audio.seeking() and audio.net.sounding(), 16.0)
	expect("Netz wieder da: nach %.1f s geht derselbe Titel bei %.1f s weiter" % [took, audio.where()],
		shop._at == 0 and absf(audio.where() - place) < 0.5 and audio.net.url.contains("long.wav"))
	queue([["/gibtsnicht.wav", 30], ["/two.wav", 40]])
	took = await until(func() -> bool: return audio.net.url.ends_with("two.wav") and audio.net.has_begun(), 6.0)
	expect("Titel, den es nicht gibt: nach %.1f s läuft der nächste" % took, shop._at == 1 and shop.title() == "/two.wav")


## Files that cannot be read, a net that is gone, and a computer that is busy.
func _amiss() -> void:
	var dir := OS.get_environment("DIR")
	audio.play_net(site + "/long.wav", 90.0)
	await until(func() -> bool: return not audio.seeking() and audio.net.ahead() > 25.0, 9.0)
	await _tell("off")
	audio.seek(80.0)
	await until(func() -> bool: return audio.deck.asked and audio.deck.next == null, 9.0)
	audio.seek(20.0)
	expect("Ohne Netz zurück in den Vorrat: sofort bei %.1f s" % audio.where(), not audio.seeking() and absf(audio.where() - 20.0) < 0.3)
	audio.seek(80.0)
	await until(func() -> bool: return audio.deck.asked and audio.deck.next == null, 9.0)
	audio.seek(70.0)
	expect("Und weiter weg merkt es sich den neuen Ort: %.1f s" % audio.where(), audio.seeking() and absf(audio.where() - 70.0) < 0.1)
	await _tell("on")
	# Slow work in the background, as when files are read from a slow disk.
	var busy: Array[int] = []
	for i in 12:
		busy.append(WorkerThreadPool.add_task(func() -> void: OS.delay_msec(1500)))
	var longest := 0.0
	for file: String in ["/one.wav", "/two.wav", "/one.wav"]:
		audio.play_net(site + file, 40.0)
		var end := Time.get_ticks_msec() + 1000
		while Time.get_ticks_msec() < end:
			var t := Time.get_ticks_usec()
			await process_frame
			longest = maxf(longest, (Time.get_ticks_usec() - t) * 1e-3)
	expect("Weiter, während der Rechner beschäftigt ist: längstes Bild %.0f ms" % longest, longest < 200.0)
	for task in busy:
		while not WorkerThreadPool.is_task_completed(task):
			await process_frame
		WorkerThreadPool.wait_for_task_completion(task)
	# A file that is broken, and later is not.
	var file := dir + "/wird.mp3"
	FileAccess.open(file, FileAccess.WRITE).store_string("kein Ton")
	audio.own.assign([file])
	audio.lay_own(audio.own)
	audio.play_own(0)
	await until(func() -> bool: return audio.deck.is_refused(file), 4.0)
	await wait(0.2)
	expect("Nichts Lesbares da: es sucht nicht ewig weiter", not audio.seeking())
	DirAccess.copy_absolute("res://demo/klangrausch_demo.mp3", file)
	audio.play_own(0)
	await until(func() -> bool: return not audio.seeking() and audio.net.sounding(), 4.0)
	expect("Heil geworden spielt sie und gilt nicht mehr als kaputt", audio.net.url == file and not audio.deck.is_refused(file))
	audio.deck.close()
	# Without ffmpeg.
	OS.set_environment("KR_QUEST", "1")
	audio._own = -1
	FileAccess.open(dir + "/kaputt.mp3", FileAccess.WRITE).store_string("kein Ton")
	audio.tracks.assign([dir + "/one.wav", dir + "/kaputt.mp3", dir + "/two.wav"])
	audio.play_index(0)
	audio.next(1)
	expect("Ohne ffmpeg geht es an einer kaputten Datei vorbei: Titel %d" % audio.current, audio.current == 2 and audio.player.playing)
	audio.next(-1)
	expect("Auch zurück: Titel %d" % audio.current, audio.current == 0)
	OS.unset_environment("KR_QUEST")
	_kept_safe(dir)
	# A slow disk: ffmpeg is stopped after two files each time, and at "4" before it has said anything.
	var slow := GDScript.new()
	slow.source_code = """extends OwnMusic
func _ask(paths: Array[String], in_time: Array) -> String:
	in_time[0] = false
	var told := paths.slice(0, 2 if not paths[0].ends_with("fades.wav") else 0)
	return "ffmpeg" + "".join(told.map(func(p: String) -> String: return "\\nInput #0, wav, from '%s':\\n  Duration: 00:00:10.00, start: 0\\n  Stream #0:0: Audio: pcm" % p))
"""
	slow.reload()
	var own: Node = slow.new()
	var files: Array[String] = []
	for name in ["one", "two", "long", "loud", "fades", "soft"]:
		files.append(dir + "/%s.wav" % name)
	own._look_into(files)
	expect("Von einer langsamen Platte: %d gelesen, kaputt %s" % [own._answer.size(), own._answer.values().filter(func(t: Dictionary) -> bool: return t.trouble != "").size()],
		own._answer.size() == 6 and own._answer.values().all(func(t: Dictionary) -> bool: return t.trouble == ""))
	own.free()


func _kept_safe(dir: String) -> void:
	var safe: GDScript = load("res://scripts/safe.gd")
	var note := dir + "/liste.json"
	expect("Geschrieben und ersetzt", safe.write(note, "alt") and safe.write(note, "neu") and FileAccess.get_file_as_string(note) == "neu" and not FileAccess.file_exists(note + ".neu"))
	DirAccess.make_dir_absolute(note + ".neu")  # as if nothing more could be written
	expect("Geht es nicht, bleibt das Alte", not safe.write(note, "weg") and FileAccess.get_file_as_string(note) == "neu")
	var haul: GDScript = load("res://scripts/haul.gd")
	for case: Array in [["\\\\fremd\\teil\\x.mp3", "C:/Musik", true], ["//fremd/teil/x.mp3", "/Users/x", true], ["//nas/musik/x.mp3", "//NAS/musik/listen", false], ["//nas2/x.mp3", "//nas/musik", true], ["/Users/x/y.mp3", "/Users/x", false], ["C:/Musik/y.mp3", "C:/Musik", false]]:
		expect("%s in einer Liste aus %s: %s" % [case[0], case[1], "fremd" if case[2] else "erlaubt"], haul._strange(case[0], case[1]) == case[2])
	var here := dir + "/sammlung"
	for folder: String in ["library", "Bilder.photoslibrary"]:
		DirAccess.make_dir_recursive_absolute(here.path_join(folder))
		DirAccess.copy_absolute(dir + "/kaputt.mp3", here.path_join(folder) + "/a.mp3")
	var all: RefCounted = haul.new()
	all.gather([here])
	expect("Ein Ordner namens library zählt, eine Fotomediathek nicht: %s" % [all.found.size()], all.found.size() == 1 and "/library/" in all.found[0])


func _tell(what: String) -> void:
	var http := HTTPRequest.new()
	root.add_child(http)
	http.request(site + "/ctl/" + what)
	await http.request_completed
	http.queue_free()


func _level() -> void:
	var got := {}
	for file: String in ["loud", "soft"]:
		audio.play_net(site + "/%s.wav" % file, 45.0)
		await until(func() -> bool: return not audio.seeking() and audio.net.position() > 4.0, 9.0)
		var from := heard.size()
		var sum := Vector3.ZERO
		var n := 0.0
		while audio.net.position() < 14.0:
			await process_frame
			sum += Vector3(audio.energy, audio.bass, audio.treb)
			n += 1.0
		got[file] = [loud(from, heard.size()), sum / n, audio.net.level]
	var a: Array = got.loud
	var b: Array = got.soft
	expect("Laut %.1f LUFS, leise %.1f LUFS: gestellt um %+.1f und %+.1f dB, zu hören %.1f und %.1f dB" % [a[2].usual, b[2].usual, a[2].gain, b[2].gain, a[0], b[0]],
		a[2].usual - b[2].usual > 7.0 and absf(a[0] - b[0]) < 2.0)
	expect("Bilder: energy %.2f und %.2f, bass %.2f und %.2f, treb %.2f und %.2f" % [a[1].x, b[1].x, a[1].y, b[1].y, a[1].z, b[1].z], (a[1] - b[1]).length() < 0.08)
	audio.volume = 0.3
	await wait(1.5)
	var from := heard.size()
	var before: float = audio.energy
	await wait(1.0)
	expect("Leiser gedreht: %+.0f dB für das Ohr, energy bleibt (%.2f)" % [loud(from, heard.size()) - b[0], audio.energy], loud(from, heard.size()) < b[0] - 15.0 and audio.energy > before - 0.2 and audio.energy > 0.2)
	audio.volume = 1.0


func _own() -> void:
	var names := []
	audio.track_changed.connect(func(t: String) -> void: names.append(t))
	var haul: RefCounted = load("res://scripts/haul.gd").new()
	haul.gather([OS.get_environment("DIR") + "/own"])
	audio.add_own(haul.found)
	var files: Array = audio.own.map(func(p: String) -> String: return p.get_file())
	expect("Ordner aufgenommen: %s" % [files], files == ["1.flac", "2.m4a", "9.mp3", "10.opus"])
	audio.add_own(haul.found.slice(1, 2))
	audio.play_own(0)
	await until(func() -> bool: return audio.net.has_begun(), 3.0)
	await wait(1.5)
	expect("FLAC: %.1f s lang, Vorausschau bis %.1f s" % [audio.length(), audio.score.until], absf(audio.length() - 9.0) < 0.2 and audio.score.until > 8.0 and audio.own.size() == 4)
	var from := heard.size()
	await until(func() -> bool: return names.size() > 3, 34.0)
	await wait(1.0)
	expect("Alle nacheinander und von vorn: %s, längste Stille %.2f s" % [names, hole(from, heard.size())], names == ["1", "2", "10", "1"] and hole(from, heard.size()) < 0.1)
	names.clear()
	audio.play_own(2)
	await until(func() -> bool: return names.size() > 2 and not audio.seeking(), 6.0)
	expect("Was keine Musik ist, wird genannt und übergangen: %s" % [names], names == ["9", "Nicht lesbar: 9", "10"] and audio.net.url.ends_with("10.opus"))
	_line()
	for how: int in [2, 0]:  # the same again, or silence at the end of the list
		audio.own_line.again = how
		audio.play_own(3)
		await until(func() -> bool: return audio.length() > 5.0 and not audio.seeking(), 4.0)
		names.clear()
		audio.seek(audio.length() - 4.0)
		await wait(6.0)
		if how == 2:
			expect("Ein Titel immer wieder: %s, steht bei %.1f s" % [names, audio.where()], names == ["10"] and audio.sounding() and audio.where() < 6.0)
		else:
			expect("Ohne Wiederholen ist am Ende Ruhe: %s" % [names], names.is_empty() and not audio.sounding() and audio.own_current == 3)
	audio.toggle()
	expect("Play beginnt den letzten noch einmal", await until(func() -> bool: return audio.sounding() and not audio.seeking(), 4.0) and audio.own_current == 3)
	audio.next(1)
	expect("Von Hand geht es trotzdem mit dem ersten weiter", audio.own_current == 0)
	audio.own_line.again = 1


## The order alone, with made-up names.
func _line() -> void:
	var line: RefCounted = load("res://scripts/own_line.gd").new()
	var good := func(p: String) -> bool: return p != "d"
	var all: Array[String] = ["a", "b", "c", "d", "e"]
	line.lay(all, "")
	expect("Der Reihe nach: %s, davor %s, am Ende %s" % [line.step("c", 1, good), line.step("a", -1, good), line.step("e", 1, good, true)],
		line.step("c", 1, good) == "e" and line.step("a", -1, good) == "e" and line.step("e", 1, good, true) == "a")
	var faults: PackedStringArray = []
	for round in 200:
		line.mix(true, "c")
		var heard: Array[String] = ["c"]
		for n in 7:
			heard.append(line.step(heard[-1], 1, good, true))
		if heard.slice(0, 4).any(func(p: String) -> bool: return heard.slice(0, 4).count(p) > 1) or heard.slice(3, 7).any(func(p: String) -> bool: return heard.slice(3, 7).count(p) > 1):
			faults.append("doppelt %s" % [heard])
		line.mix(true, "c")
		var x: String = line.step("c", 1, good)
		var y: String = line.step(x, 1, good)
		if line.step(y, -1, good) != x or line.step(x, -1, good) != "c" or line.step("c", -1, good) != "c":
			faults.append("zurück")
		line.choose("e" if y != "e" else "a", y)  # one may have been heard already
		if line.step("e" if y != "e" else "a", -1, good) != y:
			faults.append("ausgesucht")
		var more: Array[String] = ["f", "a", "b", "c", "e"]
		line.lay(more, y)
		if line._mix.size() != 5 or line._mix.find("f") < line._mix.find(y) or "d" in line._mix:
			faults.append("dazu %s" % [line._mix])
		all.assign(["a", "b", "c", "d", "e"])
		line.lay(all, y)
	line.mix(true, "c")
	line.again = 0
	var last: String = line._mix[-1] if line._mix[-1] != "d" else line._mix[-2]
	expect("Gemischt 200-mal: jedes einmal je Runde, zurück zum vorigen, ausgesuchtes und neues reihen sich ein, dann Schluss. %s" % "; ".join(faults), faults.is_empty() and line.step(last, 1, good, true) == "")


func _guess() -> void:
	var haul: RefCounted = load("res://scripts/haul.gd").new()
	haul.gather([OS.get_environment("DIR") + "/guess"])
	audio.add_own(haul.found)
	audio.play_own(0)
	await until(func() -> bool: return audio.net.has_begun() and audio.length() > 0.0, 5.0)
	var said: float = audio.length()
	audio.seek(said - 4.0)
	await until(func() -> bool: return not audio.seeking(), 4.0)
	await wait(6.0)
	expect("Angeblich %.0f s lang, wirklich 50: läuft bei %.1f s noch" % [said, audio.where()], said < 40.0 and audio.where() > said and audio.own_current == 0)
	audio.play_own(1)
	await until(func() -> bool: return audio.net.url.ends_with("lang.mp3") and audio.length() > 0.0, 5.0)
	said = audio.length()
	audio.seek(said - 5.0)
	await until(func() -> bool: return audio.own_current == 0 and not audio.seeking(), 6.0)
	expect("Angeblich %.0f s lang, wirklich 30: Wer dahinter klickt, hört das nächste, und kaputt ist nichts" % said, said > 40.0 and audio.own_current == 0 and audio.deck.refused.is_empty())


## The first track loads while the opening plays.
func _opening() -> void:
	audio.play_opening(AudioStreamWAV.load_from_file(OS.get_environment("DIR") + "/one.wav"))  # 8.7 seconds with sound
	await wait(1.0)
	audio.play_net(site + "/two.wav", 40.0)
	await until(func() -> bool: return audio.player.get_playback_position() > 7.0, 9.0)
	expect("Der erste Titel ist geladen (%.0f s) und noch nicht zu hören" % audio.deck.next.ahead(),
		audio.deck.asked and audio.deck.next.ready_to_start() and not audio.net.is_open() and audio.player.playing and audio.clock.time > 5.0)
	audio.end_opening()
	var from := heard.size()
	await until(func() -> bool: return not audio.seeking(), 3.0)
	await wait(1.0)
	expect("Vorspann vorbei: längste Stille %.2f s, der Titel steht bei %.1f s" % [hole(from, heard.size()), audio.where()],
		hole(from, heard.size()) < 0.1 and absf(audio.where() - 2.2) < 0.4 and not audio.player.playing)


func _ear() -> void:
	audio.play_net(site + "/two.wav", 40.0)
	await until(func() -> bool: return audio.net.position() > 5.0, 9.0)
	var tone := func() -> float:  # of the last second, as loud as it would be without levelling
		return loud(heard.size() - 48000, heard.size(), 1100.0) - audio.net.level.gain
	var open: float = tone.call()
	var before: float = audio.mid
	audio.veil = 1.0
	await wait(2.2)
	var under: float = tone.call()
	expect("Unter Wasser: Ton bei 1100 Hz %+.0f dB, Bass bleibt (%.0f dB), das Bild sieht davon nichts (mid %.2f, %.2f)" % [under - open, loud(heard.size() - 48000, heard.size()), before, audio.mid],
		under < open - 15.0 and loud(heard.size() - 48000, heard.size()) > -30.0 and audio.mid > before - 0.1 and audio.mid > 0.05)
	audio.veil = 0.0
	await wait(2.0)
	under = tone.call()
	expect("Wieder offen: %+.1f dB" % (under - open), absf(under - open) < 1.0)
	before = audio.energy
	audio.fade(0.0, 0.5)
	await wait(1.6)
	under = loud(heard.size() - 38400, heard.size())
	expect("Ausgeblendet: %.0f dB, Regler bleibt bei %.1f, energy %.2f und %.2f" % [under, audio.volume, before, audio.energy], under < -60.0 and audio.volume == 1.0 and audio.energy > before - 0.1 and audio.energy > 0.05)
	audio.fade(1.0, 0.5)
	await wait(2.0)
	under = tone.call()
	expect("Wieder eingeblendet: %+.1f dB" % (under - open), absf(under - open) < 1.0)
	var most := 0.0
	for v in heard:
		most = maxf(most, maxf(absf(v.x), absf(v.y)) if v.is_finite() else INF)
	expect("Der Filter bleibt zahm: Spitze %.2f" % most, most > 0.05 and most < 1.0)
