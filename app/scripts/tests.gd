class_name Tests
extends Main
## The app under test: `-- --test-…`, `--shots` and `--flash` start it instead of Main, see start.gd.


## The menu in space, as in the headset. The window has a test of its own: tools/windowtest.sh.
func _at_desk() -> bool:
	return false


func _run_test(asked: PackedStringArray) -> bool:
	_frozen = true
	last.read(ConfigFile.new())  # whatever was on before, every test begins the same
	if "--test-hands" in asked:
		_test_hands.call_deferred()
	if "--test-quit" in asked:
		_test_quit.call_deferred()
	elif "--test-stereo" in asked:
		_test_stereo.call_deferred()
	elif "--test-blend" in asked:
		_test_blend.call_deferred()
	elif "--test-radio" in asked:
		_test_radio.call_deferred()
	elif "--test-modules" in asked:
		_test_modules.call_deferred()
	elif "--test-workshop" in asked:
		_test_workshop.call_deferred()
	elif "--test-audius" in asked:
		_test_audius.call_deferred()
	elif "--test-pointer" in asked:
		_test_pointer.call_deferred()
	elif "--test-clicks" in asked or "--test-lists" in asked or "--test-shelf" in asked:
		_test_clicks.call_deferred()
	elif "--test-ui" in asked:
		_test_ui.call_deferred()
	elif "--test-long" in asked:
		_test_long.call_deferred()
	elif "--test-notice" in asked:
		_test_notice.call_deferred()
	elif "--test-menu" in asked:
		_test_menu.call_deferred()
	elif "--flash" in asked:
		_film_flashes.call_deferred()
	elif "--test-update" in asked:
		_test_update.call_deferred()
	elif "--measure" in asked:
		add_child(Measure.new(self))
	elif "--shots" in asked:
		_shoot.call_deferred()
	elif "--test-intro" in asked:
		_test_intro.call_deferred()
	elif "--test-opening" in asked:
		_test_opening.call_deferred()
	else:
		return false
	return true


## Presses the quit button like a user would: once, twice too fast, then deliberately.
func _test_quit() -> void:
	menu.quit_pressed.emit()
	menu.quit_pressed.emit()
	await get_tree().create_timer(0.3).timeout
	print("QUITTEST nach Doppelklick: läuft, nachgefragt=", menu.quit_asked)
	await get_tree().create_timer(5.2).timeout
	print("QUITTEST nach 5 s: nachgefragt=", menu.quit_asked)
	menu.quit_pressed.emit()
	await get_tree().create_timer(1.0).timeout
	menu.quit_pressed.emit()
	await get_tree().create_timer(1.2).timeout
	print("QUITTEST nach 1,2 s: Ton bei %.0f dB, Bild zu %.0f %% dunkel" % [AudioServer.get_bus_volume_db(0), 100.0 * _curtain._cloth.albedo_color.a])
	await get_tree().create_timer(2.5).timeout
	print("QUITTEST FEHLER: läuft noch")
	get_tree().quit(1)


## The whole way of an update, with a packed app and what tools/updatetest.py serves. Ends in the new version.
func _test_update() -> void:
	var tell := func(what: String, good: bool) -> void: print("UPDATETEST %s: %s" % ["ok" if good else "FEHLER", what])
	while not visuals.begun():
		await get_tree().process_frame
	var shop := updater.near
	for bad: String in ["fremd", "alt", "ohne", "katalog"]:
		updater.near = shop + bad + "/"
		tell.call("Kein Angebot: " + bad, not await updater.look() and updater.stage == Updater.NOTHING)
	for bad: Array in [["gekuerzt", "nicht richtig angekommen"], ["fehlt", "nicht richtig angekommen"], ["startet-nicht", "läuft auf diesem Gerät nicht"], ["luegt", "läuft auf diesem Gerät nicht"]]:
		updater.near = shop + bad[0] + "/"
		var found: bool = await updater.look()
		var put: bool = found and await updater.fetch()
		tell.call("%s: %s" % [bad[0], updater.trouble], found and not put and bad[1] in updater.trouble and updater.stage == Updater.FAILED)
		updater.stage = Updater.NOTHING
	updater.near = shop + "gut/"
	tell.call("Angebot: " + updater.version, await updater.look())
	_offer_update()
	await get_tree().create_timer(0.5).timeout
	tell.call("Es fragt, und nichts lädt vorher", _notice is UpdateNotice and updater.stage == Updater.THERE)
	(_notice as UpdateNotice)._yes.pressed.emit()
	var seen := []
	while _notice:
		if updater.stage not in seen:
			seen.append(updater.stage)
		if updater.stage == Updater.FAILED:
			tell.call(updater.trouble, false)
			get_tree().quit(1)
			return
		await get_tree().process_frame
	tell.call("Geladen, geprüft, bereit: %s" % [seen], updater.stage == Updater.READY)


## Pictures from the middle of a blend, and the longest frame on the way there.
func _test_blend() -> void:
	_auto = false
	Audio.source = Audio.Source.SYNTH
	ui_open = false
	menu.visible = false
	while visuals.index < 0 or not visuals.warmed_up():
		await get_tree().process_frame
	print("BLENDTEST bereit nach %.1f s" % (Time.get_ticks_msec() / 1000.0))
	var n := 0
	for pair: Array in [[0, 13], [13, 6], [6, 7], [7, 11], [11, 3], [3, 4], [4, 9], [9, 8], [8, 12]]:
		visuals.show_visual(pair[0])
		await get_tree().create_timer(3.6).timeout
		visuals.show_visual(pair[1])
		while visuals._mix >= 1.0 or visuals._mix < 0.5:
			await get_tree().process_frame
		var worst := visuals.worst_ms
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/blend%d.png" % [OS.get_environment("SHOT_DIR"), n])
		print("BLENDTEST %s + %s, laengstes Bild bis zur Mitte %.1f ms" % [visuals.names[pair[0]], visuals.names[pair[1]], worst])
		n += 1
		while visuals.blending():
			await get_tree().process_frame
	get_tree().quit()


## Plays real stations: sound, song title, pause, a broken connection, and leaving.
func _test_radio() -> void:
	_auto = false
	_frozen = true
	var expect := func(what: String, good: bool) -> void:
		print("RADIOTEST %s: %s" % ["ok" if good else "FEHLER", what])
	var pause := func(seconds: float) -> void: await get_tree().create_timer(seconds).timeout
	var sounds := func() -> float:  # seconds until something is heard
		var t := Time.get_ticks_msec()
		while (Audio.seeking() or Audio.net.position() <= 0.0 or Audio.bass + Audio.mid < 0.02) and Time.get_ticks_msec() - t < 15000:
			await get_tree().process_frame
		return (Time.get_ticks_msec() - t) / 1000.0
	var stations: Array = range(Radio.STATIONS.size())
	if OS.has_environment("ONLY"):
		stations = Array(OS.get_environment("ONLY").split(",")).map(func(s: String) -> int: return int(s))
	for i: int in stations:
		jukebox.pick({"radio": i})
		var first: float = await sounds.call()
		var skips: int = Audio.net._out.get_skips()
		await pause.call(4.0)
		_inform()
		expect.call("%s: Ton nach %.1f s, Lücken %d, energy=%.2f" % [radio.title(), first, Audio.net._out.get_skips() - skips, Audio.energy],
			first < 12.0 and menu.playing and menu.over != "" and Audio.net._out.get_skips() == skips)
	_toggle_play()
	await pause.call(0.5)
	_inform()
	var silent: bool = not Audio.net.is_open() and not menu.playing and radio.current == stations[-1]
	_toggle_play()
	await sounds.call()
	expect.call("Pause trennt, Play verbindet wieder", silent and Audio.net.sounding() and radio.playing())
	OS.execute("kill", ["-9", str(Audio.net._pipe.pid)])
	var t0 := Time.get_ticks_msec()
	while Audio.net._tries == 0 and Time.get_ticks_msec() - t0 < 6000:
		await get_tree().process_frame
	await sounds.call()
	await pause.call(1.0)
	expect.call("Verbindung gekappt: läuft nach %.1f s wieder" % ((Time.get_ticks_msec() - t0) / 1000.0), Audio.net.sounding() and Audio.bass + Audio.mid > 0.02)
	jukebox.pick({"track": 0})
	await pause.call(0.5)
	_inform()
	expect.call("Eingebautes Stück gewählt, Sender zu: %s" % menu.title, not Audio.net.is_open() and radio.current < 0 and Audio.player.playing)
	get_tree().quit()


## Modules of one's own, from the first line to the ZIP file for a friend; see tools/workshoptest.sh,
## which starts it once for each STEP. One of them dies with a module on stage.
func _test_workshop() -> void:
	_auto = false
	ui_open = false
	menu.visible = false
	Audio.source = Audio.Source.SYNTH
	var shop := visuals.modules.workshop
	var expect := func(what: String, good: bool) -> void:
		print("WERKSTATT %s: %s" % ["ok" if good else "FEHLER", what])
	var until := func(true_now: Callable, seconds := 25.0) -> bool:
		var end := Time.get_ticks_msec() + int(seconds * 1000.0)
		while not true_now.call() and Time.get_ticks_msec() < end:
			await get_tree().process_frame
		return true_now.call()
	var seen := func() -> String: return visuals._now.folder() if visuals._now and not visuals.blending() else ""
	var write := func(id: String, file: String, from: String, to: String) -> void:
		var path := Workshop.folder.path_join(id).path_join(file)
		var text := FileAccess.get_file_as_string(path)
		if from != "" and from not in text:
			expect.call("%s enthält nicht: %s" % [file, from], false)
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(text.replace(from, to) if from != "" else to)
	var copy := func(from: String, id: String) -> void:
		DirAccess.make_dir_recursive_absolute(Workshop.folder.path_join(id))
		for file in DirAccess.get_files_at(from):
			DirAccess.copy_absolute(from.path_join(file), Workshop.folder.path_join(id).path_join(file))
	var waste := Workshop.folder.path_join(".weg")
	Workshop.wastebasket = func(path: String) -> Error:
		DirAccess.make_dir_recursive_absolute(waste)
		return DirAccess.rename_absolute(path, waste.path_join("%s-%d" % [path.get_file(), Time.get_ticks_usec()]))
	for i in range(visuals.count() - 1, -1, -1):  # a few are enough, and the others take their time
		if i != visuals.shown() and visuals.ids[i] not in ["trance", "kaleidoskop", "chladni-figuren", "mein-modul", "mein-modul-2"]:
			visuals.drop(i)
			tour.drop(i)
	_take_list()
	while not visuals.warmed_up() or visuals.index < 0 or visuals.blending():
		await get_tree().process_frame
	match OS.get_environment("STEP"):
		"sterben":
			expect.call("Nach dem Neustart gleich dabei: %s" % [visuals.names], "mein-modul" in visuals.ids and "mein-modul-2" in visuals.ids)
			visuals.show_visual(visuals.ids.find("mein-modul"))
			await until.call(func() -> bool: return "mein-modul/eigen-" in seen.call())
			print("WERKSTATT ok: stirbt jetzt mit %s auf der Bühne" % seen.call())
			OS.kill(OS.get_process_id())
			return
		"danach":
			await until.call(func() -> bool: return not shop.entry("mein-modul").is_empty())
			expect.call("Nach dem Absturz ruht es, die anderen nicht: %s" % shop.entry("mein-modul").trouble, shop.entry("mein-modul").trouble == Workshop.PAUSE
				and "mein-modul" not in visuals.ids and "mein-modul-2" in visuals.ids)
			write.call("mein-modul", "main.gd", "What it shows", "What it shows now")
			expect.call("Geändert läuft es wieder", await until.call(func() -> bool: return "mein-modul/eigen-" in seen.call()))
		"bauen":
			var count := visuals.count()
			var id := shop.begin_new()
			expect.call("Neues Modul läuft: %s" % id, await until.call(func() -> bool: return "mein-modul/eigen-" in seen.call()))
			expect.call("Es steht hinten auf der Linie", visuals.count() == count + 1 and _line[-1] == count and visuals.names[-1] == "Mein Modul")
			var before: String = seen.call()
			var t := Time.get_ticks_msec()
			write.call(id, "look.gdshader", "vec3 sum = vec3(0.0);", "vec3 sum = vec3(0.0, 0.02, 0.05);")
			var fresh: bool = await until.call(func() -> bool: return "mein-modul/eigen-" in seen.call() and seen.call() != before)
			expect.call("Gespeichert und %.1f s später ganz zu sehen" % ((Time.get_ticks_msec() - t) / 1000.0), fresh)
			before = seen.call()
			for bad: Array in [["look.gdshader", "vec3 sum = vec3(0.0, 0.02, 0.05);", "vec3 sum = nix;", "look.gdshader, Zeile"],
					["main.gd", "mats[0].set_shader_parameter(\"clock\", _time)", "gibts_nicht()", "main.gd, Zeile"], ["main.gd", "extends Visual", "extends Node3D", "main.gd"],
					["module.json", "\"api\": 4,", "\"api\": 4", "module.json, Zeile"], ["module.json", "\"1.0.0\"", "\"eins\"", "version"],
					["module.json", "\"4.8\"", "\"9.9\"", "Godot 9.9"]]:
				write.call(id, bad[0], bad[1], bad[2])
				var told: bool = await until.call(func() -> bool: return shop.entry(id).trouble != "")
				expect.call("Kaputt: %s" % shop.entry(id).trouble, told and bad[3] in shop.entry(id).trouble and seen.call() == before)
				write.call(id, bad[0], bad[2], bad[1])
				expect.call("Wieder heil", await until.call(func() -> bool: return shop.entry(id).trouble == "") and seen.call() == before)
			expect.call("Ohne Namen gibt es nichts weiterzugeben", shop.hand_out(id) == "" and "author" in shop.word)
			write.call(id, "module.json", Workshop.NOBODY, "Die Probe")
			Image.create_empty(512, 320, false, Image.FORMAT_RGB8).save_png(Workshop.folder.path_join(id) + "/preview.png")
			await until.call(func() -> bool: return shop.entry(id).info.get("author") == "Die Probe")
			var file := shop.hand_out(id)
			expect.call("Zum Weitergeben: %s" % shop.word, FileAccess.file_exists(file) and seen.call() == before)
			shop.remove(id)
			expect.call("Entfernt, die Linie ist wie vorher", await until.call(func() -> bool: return visuals.count() == count) and _line.size() == count and visuals.ids[visuals.shown()] != id)
			expect.call("Die ZIP-Datei wird erkannt, Musik nicht", shop.bring([file, "/tmp/lied.mp3"]) == PackedStringArray(["/tmp/lied.mp3"]) and shop.offered.size() == 1 and shop.offered[0].trouble == "")
			await get_tree().create_timer(1.5).timeout
			expect.call("Ohne Ja kommt nichts", not DirAccess.dir_exists_absolute(Workshop.folder.path_join(id)))
			shop.accept()
			expect.call("Eingespielt und zu sehen", await until.call(func() -> bool: return "mein-modul/eigen-" in seen.call()))
			expect.call("Noch eins: %s" % shop.begin_new(), await until.call(func() -> bool: return "mein-modul-2/eigen-" in seen.call()))
		"einspielen":
			# From others: packed in other ways, broken, or up to no good.
			var zips := OS.get_environment("KR_ZIPS")
			for z: Array in [["leer.zip", 0, ""], ["kaputt.zip", 0, ""], ["zwei.zip", 2, ""], ["boese.zip", 1, ""], ["alt.zip", 1, "Schnittstelle"], ["weg.zip", 1, "id"]]:
				shop.offered = []
				shop.bring([zips.path_join(z[0])])
				var said: String = shop.offered[0].trouble if not shop.offered.is_empty() else shop.word
				expect.call("%s: %d Module, %s" % [z[0], shop.offered.size(), said if said != "" else "in Ordnung"], shop.offered.size() == z[1] and ("kein Modul" in said if z[1] == 0 else said == "" if z[2] == "" else z[2] in said))
				if z[0] == "boese.zip":
					expect.call("Sein Code greift nach: %s" % [", ".join(shop.reaches())], shop.reaches() == PackedStringArray(["Dateien", "Netz", "andere Programme"]))
					shop.accept()
					expect.call("Alles bleibt in seinem Ordner", not FileAccess.file_exists(Workshop.folder.path_join("../raus.gd")) and not FileAccess.file_exists(Workshop.folder.path_join("raus.gd"))
						and DirAccess.get_directories_at(Workshop.folder.path_join("gliter")).is_empty())
			shop.accept()  # with nothing but refused ones it does nothing
			expect.call("Verweigertes liegt nicht im Ordner", Workshop._folders().all(func(name: String) -> bool: return name == "gliter"))
			await until.call(func() -> bool: return "gliter/eigen-" in seen.call())
		"ersetzen":
			# In place of one the app brings along, and with compute shaders the app has to translate by itself.
			var sources := OS.get_environment("KR_SOURCES")
			var mirrors := visuals.ids.find("kaleidoskop")
			copy.call(sources.path_join("kaleidoskop"), "kaleidoskop")
			expect.call("Eigene Fassung geht vor", await until.call(func() -> bool: return "kaleidoskop/eigen-" in seen.call()) and visuals.ids.find("kaleidoskop") == mirrors)
			shop.remove("kaleidoskop")
			expect.call("Entfernt, die mitgelieferte ist zurück", await until.call(func() -> bool: return seen.call() == "res://modules/kaleidoskop") and visuals.ids.find("kaleidoskop") == mirrors)
			if GpuSim.supported():
				copy.call(sources.path_join("chladni-figuren"), "chladni-figuren")
				var ran: bool = await until.call(func() -> bool: return "chladni-figuren/eigen-" in seen.call())
				await get_tree().create_timer(1.0).timeout
				expect.call("Compute-Shader selbst übersetzt: %s" % [shop.entry("chladni-figuren").trouble], ran and visuals.sim and visuals.sim._ready_gpu)
				write.call("chladni-figuren", "chladni_sand.glsl", "void main() {", "void main() { nix = 1;")
				await until.call(func() -> bool: return shop.entry("chladni-figuren").trouble != "")
				expect.call("Kaputt: %s" % shop.entry("chladni-figuren").trouble, "chladni_sand.glsl, Zeile" in shop.entry("chladni-figuren").trouble)
				shop.remove("chladni-figuren")
				await until.call(func() -> bool: return seen.call() == "res://modules/chladni-figuren")
	get_tree().quit()


## Fetches modules from a local server, good and bad ones; see tools/moduletest.sh.
func _test_modules() -> void:
	_auto = false
	_frozen = true
	ui_open = false
	menu.visible = false
	Audio.source = Audio.Source.SYNTH
	var shelf := visuals.modules
	var expect := func(what: String, good: bool) -> void:
		print("MODULTEST %s: %s" % ["ok" if good else "FEHLER", what])
	var mine := Visual.new()
	mine.link("right.grip").to("pull")
	mine.link("trigger").to("roam")
	expect.call("Belegt sind nur der rechte Griff und beide Trigger", mine.claims("grip", 1) and not mine.claims("grip", 0) and mine.claims("trigger", 0) and mine.claims("trigger", 1))
	mine.free()
	expect.call("Module für Schnittstelle 1 bis %d laufen, spätere nicht" % Modules.API, [1, Modules.API, Modules.API + 1].map(func(api: int) -> bool:
		var m := shelf.info("tunnel").duplicate()
		m.api = float(api)
		return Modules.fits(m)) == [true, true, false])
	var said: Array[String] = []
	shelf.failed.connect(func(why: String) -> void: said.append(why))
	var mirrors := visuals.ids.find("kaleidoskop")
	var look := func() -> Array:  # which version is seen, and the longest frame on the way
		visuals.show_visual(0)
		while visuals.shown() != 0 or visuals.blending() or visuals.index != 0:
			await get_tree().process_frame
		await get_tree().create_timer(1.0).timeout
		visuals.show_visual(mirrors)
		var worst := 0.0
		var last := Time.get_ticks_usec()
		while visuals.index != mirrors or visuals.blending():
			await get_tree().process_frame
			worst = maxf(worst, (Time.get_ticks_usec() - last) / 1000.0)
			last = Time.get_ticks_usec()
		var from := (visuals._now.get_script() as Script).resource_path
		return [from, worst]
	var own := FileAccess.get_md5("res://shaders/common.gdshaderinc")
	while not visuals.warmed_up() or visuals.index < 0:
		await get_tree().process_frame
	if shelf.info("kaleidoskop").version.begins_with("9."):  # second start: what was fetched is still here
		var there: Array = await look.call()
		expect.call("Nach dem Neustart noch da: %s, längstes Bild %.0f ms" % there, "9.1.0" in there[0])
		get_tree().quit()
		return
	var seen: Array = await look.call()
	expect.call("Mitgeliefert: %s, längstes Bild %.0f ms" % seen, seen[0].begins_with("res://modules/kaleidoskop/main."))
	await shelf.browse()
	var versions := shelf.catalog.map(func(m: Dictionary) -> String: return m.version)
	expect.call("Katalog: %s (falsche Schnittstelle und falsches Godot fehlen)" % [versions], versions.size() == 5 and "9.4.0" not in versions and "9.5.0" not in versions)
	# The same server under a name that counts as far away: now only the signature opens it.
	var near := shelf.shop
	shelf.shop = near.replace("127.0.0.1", "localhost")
	var probe_key := FileAccess.get_file_as_string(OS.get_environment("KR_PROBE_KEY"))
	shelf.catalog.clear()
	await shelf.browse()
	expect.call("Fremder Schlüssel: %s" % [said], shelf.catalog.is_empty() and said.size() == 1 and "Unterschrift" in said[0])
	shelf.keys = [probe_key]
	await shelf.browse()
	expect.call("Richtiger Schlüssel: %d Module" % shelf.catalog.size(), shelf.catalog.size() == 5 and said.size() == 1)
	var file: PackedByteArray = await shelf._ask("catalog.signed")
	var forged := file.duplicate()
	forged[-40] ^= 1
	var plain: PackedByteArray = await shelf._ask("catalog.json")
	var nothing := func(data: PackedByteArray) -> bool: return Modules.unsealed(data, [probe_key] as Array[String]).is_empty()
	expect.call("Ein Bit verändert, abgeschnitten, ohne Unterschrift, leer: alles abgelehnt", Modules.unsealed(file, shelf.keys) == plain
		and nothing.call(forged) and nothing.call(file.slice(0, -1)) and nothing.call(plain) and nothing.call("\n".to_utf8_buffer() + plain) and nothing.call(PackedByteArray()))
	expect.call("Der Schlüssel der App ist lesbar", CryptoKey.new().load_from_string(Modules.KEY, true) == OK)
	var swapped: Dictionary = shelf.catalog[0].duplicate()
	expect.call("Vertauschtes Bild abgelehnt", (await shelf._ask("%s-%s.png" % [swapped.id, swapped.version], swapped.sha256)).is_empty()
		and not (await shelf._ask("%s-%s.png" % [swapped.id, swapped.version], swapped.picture)).is_empty())
	said.clear()
	shelf.shop = near
	var by := func(version: String) -> Dictionary:
		return shelf.catalog.filter(func(m: Dictionary) -> bool: return m.id == "kaleidoskop" and m.version == version)[0]
	expect.call("Ablaufdatum: 9.0.1 abgelaufen, 9.1.0 nicht", Modules.expired(by.call("9.0.1")) and not Modules.expired(by.call("9.1.0")))
	var t := Time.get_ticks_msec()
	var got: bool = await shelf.install(by.call("9.1.0"))
	expect.call("9.1.0 geholt in %d ms" % (Time.get_ticks_msec() - t), got and shelf.info("kaleidoskop").version == "9.1.0")
	var slow := [0.0]
	var watch := func() -> void:
		var d := get_process_delta_time() * 1000.0
		if d > 25.0:
			print("MODULTEST Vorwärmen: Bild mit %.0f ms, %s" % [d, "gebaut" if visuals._warming else "Shader lädt oder wartet"])
		slow[0] = maxf(slow[0], d)
	get_tree().process_frame.connect(watch)
	await visuals.ready_up("kaleidoskop")
	get_tree().process_frame.disconnect(watch)
	expect.call("Vorgewärmt, längstes Bild dabei %.0f ms" % slow[0], slow[0] < 250.0)  # once, right after fetching
	seen = await look.call()
	expect.call("Neue Fassung zu sehen: %s, längstes Bild %.0f ms" % seen, "9.1.0" in seen[0])
	if OS.has_environment("SHOT_DIR"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/modul.png")
	seen = await look.call()
	expect.call("Zweites Mal: längstes Bild %.0f ms" % seen[1], "9.1.0" in seen[0])
	got = await shelf.install(by.call("9.3.0"))
	expect.call("Verändertes Paket abgelehnt: %s" % [said], not got and said.size() == 1 and shelf.info("kaleidoskop").version == "9.1.0")
	got = await shelf.install(by.call("9.2.0"))
	seen = await look.call()
	expect.call("Kaputtes Modul geholt, die Fassung davor springt ein: %s" % seen[0], got and shelf.info("kaleidoskop").version == "9.2.0" and "9.1.0" in seen[0])
	var evil: Dictionary = by.call("9.1.0").duplicate()
	evil.id = "../../weg"
	expect.call("Id mit Pfad abgelehnt", not Modules.sound(evil))
	expect.call("Dateien der App unverändert", FileAccess.get_md5("res://shaders/common.gdshaderinc") == own)
	# Through the menu: a module nobody had yet.
	var count := visuals.count()
	var probe: Dictionary = shelf.catalog.filter(func(m: Dictionary) -> bool: return m.id == "probe")[0]
	shelf.load_pictures([probe] as Array[Dictionary])
	_inform()
	menu.choose(1)
	await get_tree().create_timer(0.6).timeout
	await _view(probe)
	expect.call("Neues Modul %s: an Platz %d, am Ende der Linie, Bild da" % [visuals.names[-1], visuals.count()], visuals.count() == count + 1
		and _line[-1] == count and visuals.shown() == count and shelf.picture_of(probe) != null)
	while visuals.index != count or visuals.blending():
		await get_tree().process_frame
	expect.call("Zu sehen: %s" % visuals._now.folder(), "probe/%s" % probe.version in visuals._now.folder())
	_travel(1)
	expect.call("Danach geht es am Anfang der Linie weiter", visuals.shown() == _line[0])
	shelf._here["probe"][0].expires = "2020-01-01"
	_travel(-1)
	expect.call("Abgelaufenes wird übersprungen", visuals.shown() != count)
	shelf.shop = "http://127.0.0.1:1/"
	await shelf.browse()
	expect.call("Ohne Server: %s, Katalog bleibt" % said[-1], said.size() == 2 and shelf.catalog.size() == 5)
	DirAccess.remove_absolute(shelf.info("kaleidoskop").at + "/module.json")
	get_tree().quit()


## Plays real tracks from Audius: lists, sound, pause, a broken connection, the end of a track.
func _test_audius() -> void:
	_auto = false
	_frozen = true
	var expect := func(what: String, good: bool) -> void:
		print("AUDIUSTEST %s: %s" % ["ok" if good else "FEHLER", what])
	var pause := func(seconds: float) -> void: await get_tree().create_timer(seconds).timeout
	var fetched := func() -> float:  # waits for the list and returns the worst frame meanwhile
		var worst := 0.0
		var until := Time.get_ticks_msec() + 15000
		while audius.note == "Lädt …" and Time.get_ticks_msec() < until:
			var t := Time.get_ticks_usec()
			await get_tree().process_frame
			worst = maxf(worst, (Time.get_ticks_usec() - t) / 1000.0)
		return worst
	var sounds := func() -> float:  # seconds until something is heard
		var t := Time.get_ticks_msec()
		while (Audio.seeking() or not Audio.net.is_open() or Audio.net.position() <= 0.0 or Audio.bass + Audio.mid < 0.02) and Time.get_ticks_msec() - t < 12000:
			await get_tree().process_frame
		return (Time.get_ticks_msec() - t) / 1000.0
	audius.wake()
	var hitch: float = await fetched.call()
	expect.call("Charts: %d Titel, längstes Bild %.1f ms" % [audius.list.size(), hitch], audius.list.size() > 30)
	for t: Dictionary in audius.list.slice(0, 6):
		print("    %s  ·  %s  (%s)" % [t.artist, t.title, Audius.clock(t.seconds)])
	audius.sort_by("comments")
	var t1 := Time.get_ticks_msec()
	while (audius.loading or audius.more) and Time.get_ticks_msec() - t1 < 30000:
		await get_tree().process_frame
	expect.call("Nach Kommentaren sortiert, dafür alles geladen: %d Titel in %.1f s, oben %d Kommentare, unten %d" % [audius.list.size(),
		(Time.get_ticks_msec() - t1) / 1000.0, audius.list[0].comments, audius.list[-1].comments], audius.list.size() > 200 and audius.list[0].comments > audius.list[-1].comments)
	audius.clear_view()
	audius.words = "progressive house "
	audius.search()
	await fetched.call()
	expect.call("Suche: %d Titel, z. B. %s" % [audius.list.size(), audius.list[0].title if audius.list else "-"], audius.list.size() > 10)
	audius.words = "xqzvwkjhq zzqx"
	audius.search()
	await fetched.call()
	print("    Unsinn gesucht: %d Titel, \"%s\"" % [audius.list.size(), audius.note])
	audius.browse(3)
	await fetched.call()
	var heard := audius.list.map(func(t: Dictionary) -> float: return t.bpm).filter(func(bpm: float) -> bool: return bpm > 0.0)
	heard.sort()
	expect.call("Psytrance: %d Titel, meist %.0f Schläge" % [audius.list.size(), heard[heard.size() / 2] if heard else 0.0],
		audius.list.size() > 60 and heard and heard[heard.size() / 2] > 132.0 and heard[heard.size() / 2] < 160.0)
	for t: Dictionary in audius.list.slice(0, 6):
		print("    %s  ·  %s  (%s)" % [t.artist, t.title, Audius.clock(t.seconds)])
	audius.browse(4)
	await fetched.call()
	audius.browse(0)
	expect.call("Charts sofort wieder da (gemerkt)", audius.list.size() > 30 and audius.note == "")
	jukebox.pick({"audius": 0})
	_inform()
	var first: float = await sounds.call()
	expect.call("Ton nach %.1f s: %s · %s" % [first, menu.over, menu.title], first < 8.0)
	var from := Audio.net.position()
	var beats := Audio.beat_count
	var skips: int = Audio.net._out.get_skips()
	await pause.call(10.0)
	_inform()
	expect.call("10 s gespielt: Stelle %+.2f s, Lücken %d, %d Schläge, Takt %.0f/min (%.2f)" % [Audio.net.position() - from,
		Audio.net._out.get_skips() - skips, Audio.beat_count - beats, 60.0 / Audio.clock.period, Audio.clock.confidence],
		absf(Audio.net.position() - from - 10.0) < 0.8 and menu.playing and Audio.net._out.get_skips() == skips and Audio.beat_count > beats + 5)
	_toggle_play()
	await pause.call(0.3)
	from = Audio.net.position()
	await pause.call(3.0)
	_inform()
	var still := absf(Audio.net.position() - from) < 0.05 and not menu.playing
	_toggle_play()
	await pause.call(2.0)
	expect.call("Pause hält die Stelle, danach %+.1f s" % (Audio.net.position() - from), still and absf(Audio.net.position() - from - 2.0) < 0.4)
	# A server that delivers nothing for eight seconds, and then a connection that breaks.
	from = Audio.net.position()
	skips = Audio.net._out.get_skips()
	var kept := Audio.net._seconds(Audio.net._stored)
	OS.execute("kill", ["-STOP", str(Audio.net._pipe.pid)])
	await pause.call(8.0)
	OS.execute("kill", ["-CONT", str(Audio.net._pipe.pid)])
	expect.call("8 s Aussetzer: Vorrat %.0f s, gespielt %+.1f s, Lücken %d" % [kept, Audio.net.position() - from, Audio.net._out.get_skips() - skips],
		kept > 25.0 and absf(Audio.net.position() - from - 8.0) < 0.8 and Audio.net._out.get_skips() == skips)
	from = Audio.net.position()
	OS.execute("kill", ["-9", str(Audio.net._pipe.pid)])
	await pause.call(5.0)
	expect.call("Verbindung gekappt: gespielt %+.1f s, Lücken %d, neu verbunden %s" % [Audio.net.position() - from, Audio.net._out.get_skips() - skips, not Audio.net._pipe.is_empty()],
		absf(Audio.net.position() - from - 5.0) < 0.8 and Audio.net._out.get_skips() == skips and not Audio.net._pipe.is_empty())
	audius.list = audius.list.filter(func(t: Dictionary) -> bool: return t.seconds > 90.0 and t.seconds < 200.0)
	audius.play(0)
	Audio.play_net(audius._address(audius.current), audius.current.seconds, audius.current.seconds - 6.0)
	var before: String = audius.current.id
	var t0 := Time.get_ticks_msec()
	while audius.current.id == before and Time.get_ticks_msec() - t0 < 30000:  # ffmpeg first reads all that comes before
		await get_tree().process_frame
	expect.call("Titel zu Ende nach %.1f s, nächster läuft: %s" % [(Time.get_ticks_msec() - t0) / 1000.0, audius.title()],
		audius.current.id != before and audius._at == 1)
	await sounds.call()
	jukebox.skip(-1)
	expect.call("Zurück zum ersten", audius._at == 0 and audius.current.id == before)
	# What does not exist is passed over, and never ends the music.
	var good: Dictionary = audius.current
	audius._queue = [good, {"id": "gibtsnicht", "title": "Kaputt", "artist": "", "seconds": 100.0}, good]
	audius._at = 0
	jukebox.skip(1)
	t0 = Time.get_ticks_msec()
	while audius._at == 1 and Time.get_ticks_msec() - t0 < 20000:
		await get_tree().process_frame
	expect.call("Kaputter Titel nach %.1f s übergangen" % ((Time.get_ticks_msec() - t0) / 1000.0), audius._at == 2 and audius.title() == good.title)
	await sounds.call()
	audius.leave()
	Audio.current = -1
	Audio.player.stop()
	audius.browse(2)
	jukebox.begin()
	t0 = Time.get_ticks_msec()
	while audius.current.is_empty() and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	expect.call("Erste Musik kommt aus dem gemerkten Genre: %s" % audius.title(), jukebox.genre == 2 and audius.current in audius.list)
	# A playlist with tracks of its own.
	var wanted: Array[String] = [audius.list[7].id, audius.list[3].id]
	var titles: Array = [audius.list[7].title, audius.list[3].title]
	audius.browse(0)
	playlists.add(visuals.ids)
	playlists.now.tracks = wanted
	playlists.now.music = Playlists.TRACKS
	_start_list(playlists.at)
	t0 = Time.get_ticks_msec()
	while audius.current.get("id") != wanted[0] and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	await sounds.call()
	expect.call("Playlist mit festen Titeln: %s, danach %s" % [audius.title(), audius._queue[-1].title],
		audius._queue.map(func(t: Dictionary) -> String: return t.title) == titles and audius._at == 0 and Audio.net.position() > 0.0)
	_set_list("music", "Techno")
	t0 = Time.get_ticks_msec()
	while audius.current.id == wanted[0] and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	await sounds.call()
	expect.call("Auf Techno umgestellt, läuft sofort: %s" % audius.title(), audius.shelf == 1 and audius._queue.size() > 30 and Audio.net.position() > 0.0)
	jukebox.pick({"audius": 2})
	await sounds.call()
	var pid: int = Audio.net._pipe.pid
	jukebox.pick({"track": 0})
	await pause.call(0.5)
	_inform()
	expect.call("Eigene Musik gewählt, ffmpeg beendet: %s" % menu.title, not Audio.net.is_open() and audius.current.is_empty()
		and Audio.player.playing and OS.execute("kill", ["-0", str(pid)]) != 0)
	get_tree().quit()


## One click must arrive as one click, whatever the other hand is pointing at.
func _test_pointer() -> void:
	set_process(false)
	_frozen = true
	_place_ui()
	(menu.leaf as Panel3D).wheel(10.0)  # crashed while nothing had been unfolded
	print("ZEIGERTEST ok: Scrollen, bevor ein Blatt offen war")
	menu.choose(2)
	await get_tree().create_timer(1.2).timeout
	var eye := camera.global_position
	var ray := func(at: Vector3, pressed: bool) -> Dictionary:
		return {"active": true, "from": eye, "dir": (at - eye).normalized(), "pressed": pressed}
	var log: Array[String] = []
	var spot := func(panel: Panel3D, n: int, name: String) -> Vector3:
		var k := panel._content.find_children("*", "BaseButton", true, false).filter(func(b: Node) -> bool: return (b as Control).is_visible_in_tree())[n] as BaseButton
		k.button_down.connect(func() -> void: log.append(name + " druck"))
		k.pressed.connect(func() -> void: log.append(name + " klick"))
		var at := k.get_global_rect().get_center()
		return panel.global_transform * (Vector3(at.x - panel._px.x * 0.5, panel._px.y - at.y, 0) * Panel3D.METRES)
	var play: Vector3 = spot.call(menu.dock, 1, "Play")
	var key: Vector3 = spot.call(menu.leaf, 2, "Stärke")  # folds nothing open, so it stays where it is
	var away := eye + Vector3(-3, -2, -1)
	for case: Array in [["Leiste, andere Hand weg", play, away, "Play"], ["Leiste, andere Hand auf dem Blatt", play, key, "Play"],
			["Leiste, andere Hand auch drauf", play, play, "Play"], ["Blatt, andere Hand auf der Leiste", key, play, "Stärke"]]:
		for right: bool in [true, false]:
			log.clear()
			for frame in 30:
				var use: Dictionary = ray.call(case[1], frame >= 8 and frame < 20)
				var idle: Dictionary = ray.call(case[2], false)
				var pair: Array[Dictionary] = [idle, use]
				if not right:
					pair = [use, idle]
				pointer.point(pair, _panes())
				await get_tree().process_frame
			print("ZEIGERTEST %s: %s, Klick mit %s -> %s" % ["ok" if log == ([case[3] + " druck", case[3] + " klick"] as Array[String]) else "FEHLER",
				case[0], "rechts" if right else "links", log])
	# Changing hands: the second trigger takes over once the first is released.
	log.clear()
	for frame in 60:
		var pair: Array[Dictionary] = [ray.call(key, frame >= 5 and frame < 15), ray.call(play, frame >= 25 and frame < 35)]
		pointer.point(pair, _panes())
		await get_tree().process_frame
	print("ZEIGERTEST %s: Handwechsel -> %s" % ["ok" if log == (["Stärke druck", "Stärke klick", "Play druck", "Play klick"] as Array[String]) else "FEHLER", log])
	get_tree().quit()


## The question before the very first picture, answered with the mouse, a ray and a fingertip.
func _test_notice() -> void:
	_frozen = true
	_place_ui()
	var key := func(n: int) -> Control: return _notice.sheet.find_children("*", "BaseButton", true, false)[n]
	var spot := func(n: int) -> Vector3:
		var at: Vector2 = (key.call(n) as Control).get_global_rect().get_center()
		return _notice.pane.global_transform * (Vector3(at.x - Notice.AREA.x * 0.5, Notice.AREA.y - at.y, 0) * Panel3D.METRES)
	var tell := func(what: String, good: bool) -> void: print("HINWEISTEST %s: %s" % ["ok" if good else "FEHLER", what])
	var shoot := func(name: String) -> void:
		if OS.has_environment("SHOT_DIR"):
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR").path_join(name + ".png"))
	_forewarn(false)
	await get_tree().create_timer(0.8).timeout
	await shoot.call("fenster")
	_on_button("by_button")
	tell.call("kein Menü, auch nicht auf Knopfdruck", _notice != null and not menu.visible and not ui_open)
	var there: Vector2 = key.call(1).get_global_transform_with_canvas() * (key.call(1).size * 0.5)
	for step in 3:  # there, down, up
		var e: InputEventMouse = InputEventMouseButton.new() if step > 0 else InputEventMouseMotion.new()
		if step > 0:
			(e as InputEventMouseButton).button_index = MOUSE_BUTTON_LEFT
			(e as InputEventMouseButton).pressed = step == 1
		e.position = there
		Input.parse_input_event(e)
		await get_tree().create_timer(0.1).timeout
	tell.call("Maus auf „Lieber ruhig“", _notice == null and Visual.gentle and _cfg.get_value("fahrt", "ruhig") and _cfg.get_value("hinweis", "gelesen"))
	tell.call("dazu die Playlist „Ruhe“, wenig Licht und keine alte Musik", playlists.now.name == "Ruhe" and _air.adjustment_brightness < 0.8 and last.track == "")
	set_process(false)  # from here on the hands are made up
	_forewarn(true)
	await get_tree().create_timer(0.3).timeout
	await shoot.call("brille")
	var eye := camera.global_position
	var at: Vector3 = spot.call(0)
	for frame in 20:
		if _notice:
			pointer.point([{"active": false, "pressed": false}, {"active": true, "from": eye, "dir": (at - eye).normalized(), "pressed": frame > 5 and frame < 12}] as Array[Dictionary], _panes())
		await get_tree().process_frame
	tell.call("Strahl auf „Los“", _notice == null and not pointer.meets() and not Visual.gentle)
	_forewarn(true)
	await get_tree().create_timer(0.3).timeout
	at = spot.call(1)
	var out := _notice.global_basis.z.normalized()
	var was := 0
	for frame in 30:  # a finger comes from the front, touches and leaves again
		if _notice:
			var tip := at + out * absf(frame - 15.0) * 0.004
			was = _notice.pane.poke(tip, was)
			pointer.point([{"active": false, "pressed": false}, {"active": was > 0, "from": tip + out * 0.1, "dir": -out, "pressed": was == 2, "touch": true}] as Array[Dictionary], _panes())
		await get_tree().process_frame
	tell.call("Fingerspitze auf „Lieber ruhig“", _notice == null and Visual.gentle)
	_forewarn(true)
	await get_tree().process_frame
	var here := camera.global_transform
	var turned := here.rotated_local(Vector3.UP, 1.5)
	var still := _notice.lost(here, false, 5.0)
	var glance := _notice.lost(turned, false, 0.5)
	tell.call("kommt nach, wenn man wegsieht oder die Hände wechselt", not still and not glance and _notice.lost(turned, false, 0.6)
		and not _notice.lost(here, false, 0.1) and _notice.lost(here, true, 0.1))
	get_tree().quit()


## 32 x 20 means of a picture. Without mipmaps resize() would pick a single pixel for each, and a
## thin line that drifts across it would count as a flash.
static func _shrunk(img: Image) -> PackedByteArray:
	img.convert(Image.FORMAT_RGB8)
	img.generate_mipmaps()
	img.resize(32, 20, Image.INTERPOLATE_TRILINEAR)
	img.clear_mipmaps()
	return img.get_data()


## The body of somebody 1.80 m tall who stands, squats and loses a hand.
func _test_figure() -> void:
	var body := Figure.new()
	add_child(body)
	var eye := Transform3D(Basis(), Vector3(0.4, 1.68, -0.3))
	var palm := Transform3D(Basis.from_euler(Vector3(0.3, 0.2, 0)), Vector3(0.65, 1.35, -0.75))
	var hands: Array[PackedVector3Array] = [Figure.gripped(0, Transform3D(Basis(), Vector3(0.15, 1.3, -0.7))), Figure.gripped(1, palm)]
	var quiet: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
	var counts: Array[int] = []
	for level in Figure.NAMES.size():
		body.level = level
		for i in 90:
			body.follow(eye, hands, quiet, 0.0, true, 1.0 / 90.0)
		counts.append((body.multimesh.visible_instance_count if body.visible else -2) + (([] as Array) + body._skins + body._arms).filter(func(h: Node3D) -> bool: return h.is_visible_in_tree()).size())
	var rising := true
	for i in 4:
		rising = rising and counts[i] < counts[i + 1]
	print("MENUTEST %s: Körper in fünf Stufen, Glieder %s" % ["ok" if rising and counts[0] == -2 and counts[1] == 2 and counts[4] < Figure.LIMBS else "FEHLER", counts])
	# The skin stays on the bones: thumb and fingertips are where the headset sees them.
	var off := 0.0
	for curl: float in [0.0, 0.3, 0.7, 1.15]:
		for i in 2:
			var joints := Figure._open_hand(i, curl)
			var skin := Hand.new(i)
			skin.wear(joints)
			for n in 5:  # the last bone of each finger, and the joint at its end
				var bone: int = [3, 7, 11, 15, 19][n]
				var tip := XRHandTracker.HAND_JOINT_THUMB_TIP + n * 5
				var rest: Vector3 = Hand.SKIN.get_meta("joints")[tip]
				var at := Vector3.ZERO
				for row in 3:
					var r := skin._rows[bone * 3 + row]
					at[row] = r.x * rest.x + r.y * rest.y + r.z * rest.z + r.w
				off = maxf(off, (skin.transform * at).distance_to(joints[tip]))
			skin.free()
	print("MENUTEST %s: Haut sitzt auf den Gelenken, Fingerspitzen höchstens %.1f mm daneben" % ["ok" if off < 0.002 else "FEHLER", off * 1000.0])
	var worst := INF
	for i in 2:
		worst = minf(worst, body._feet[i].y)
	var knees := func(from: Transform3D) -> float:  # how far the knees stand out before the head
		for i in 300:
			body.follow(from, hands, quiet, 0.0, true, 1.0 / 90.0)
		worst = minf(worst, minf(body._feet[0].y, body._feet[1].y))
		return from.origin.z - minf(body._knees[0].z, body._knees[1].z)
	var tall: float = knees.call(eye)
	var low: float = knees.call(eye.translated(Vector3.DOWN * 0.63))
	print("MENUTEST %s: Größe %.2f m, Knie stehend %.2f m, in der Hocke %.2f m voraus, tiefster Punkt %.2f m" % [
		"ok" if absf(body.tall - 1.80) < 0.03 and low > tall + 0.15 and worst > -0.01 else "FEHLER", body.tall, tall, low, worst])
	hands[1] = PackedVector3Array()
	knees.call(eye)
	var hangs := body._wrists[1].origin
	print("MENUTEST %s: eine verlorene Hand hängt herab" % ["ok" if body._seen[1] == 0.0 and hangs.is_finite() else "FEHLER"])
	body.queue_free()


func _test_menu() -> void:
	set_process(false)
	var walk := func(leash: float, head: Vector3) -> Vector3:
		var at := Vector3(0, 1.6, 0)
		for n in 450:
			at = _centre(at, head, leash, 1.0 / 90.0)
		return at
	var near := Vector3(1.2, 1.3, -0.8)
	print("MENUTEST %s: Stehen: Bild bleibt im Raum, Sitzen: es kommt mit" % ["ok" if walk.call(2.0, near) == Vector3(0, 1.6, 0)
		and (walk.call(0.0, near) as Vector3).distance_to(near) < 0.01 else "FEHLER"])
	var far := (walk.call(2.0, Vector3(5, 1.6, 0)) as Vector3).distance_to(Vector3(5, 1.6, 0))
	print("MENUTEST %s: weit weggegangen: Mitte %.2f m entfernt" % ["ok" if absf(far - 2.0) < 0.05 else "FEHLER", far])
	# From the desk to the middle of the room and still there; leaning over moves nothing.
	var stands := camera.position
	visuals.global_position = camera.global_position
	_was_at = camera.global_position
	var go := func(to: Vector3, seconds: float) -> void:
		var from := camera.position
		for n in int(seconds * 90.0):
			camera.position = from.lerp(to, (n + 1) / (seconds * 90.0))
			visuals.global_position = _centre(visuals.global_position, camera.global_position, 0.0 if _walks(1.2, 1.0 / 90.0) else 1.2, 1.0 / 90.0, 2.0)
	go.call(stands + Vector3(0.9, 0, 0), 1.0)
	go.call(stands, 1.0)
	var leant := visuals.global_position.distance_to(camera.global_position)
	go.call(stands + Vector3(3, 0, 0), 3.0)
	go.call(stands + Vector3(3, 0, 0), 3.0)
	var arrived := visuals.global_position.distance_to(camera.global_position)
	print("MENUTEST %s: vorgebeugt %.2f m, nach dem Gang durchs Zimmer %.2f m neben der Mitte" % ["ok" if leant < 0.01 and arrived < 0.1 else "FEHLER", leant, arrived])
	camera.position = stands
	visuals.global_position = Vector3.ZERO
	_test_figure()
	var play := func(down: int, seconds: float, low := true, calm := true) -> void:
		for i in int(seconds * 90.0):
			if not ui_open:
				_menu_gesture(1.0 / 90.0, down, low, calm)
	ui_open = true
	_place_ui()
	_toggle_menu()
	for step: Array in [["Geste schon beim Schließen gehalten", 2, 3.0, false], ["losgelassen", 0, 0.5, false],
			["ein Griff 5 s", 1, 5.0, false], ["beide nur 0,6 s", 2, 0.6, false],
			["losgelassen", 0, 0.2, false], ["beide 3 s mit erhobenen Händen", 2, 3.0, false, false], ["sinken gelassen, ohne loszulassen", 2, 3.0, false],
			["losgelassen", 0, 0.2, false], ["beide 3 s, Hände in Bewegung", 2, 3.0, false, true, false], ["dann ruhig, 1,2 s", 2, 1.2, true]]:
		play.call(step[1], step[2], step[4] if step.size() > 4 else true, step[5] if step.size() > 5 else true)
		print("MENUTEST %s: %s, %s" % ["ok" if ui_open == step[3] else "FEHLER",
			step[0], "offen" if ui_open else "zu"])
	for step: Array in [["ein kurzer Druck", [[1.0, 0.0, 6], [0.0, 0.0, 40]], 1], ["lange gehalten (greift)", [[0.0, 1.0, 300], [0.0, 0.0, 40]], 0],
			["zweimal", [[0.0, 1.0, 20], [0.0, 0.0, 20], [0.0, 1.0, 20], [0.0, 0.0, 20]], 2],
			["beide, leicht versetzt", [[1.0, 0.0, 9], [1.0, 1.0, 120], [0.0, 1.0, 9], [0.0, 0.0, 40]], 0],
			["nur angetippt", [[0.5, 0.0, 60], [0.0, 0.0, 20]], 0], ["zitternd um die Schwelle", [[0.75, 0.0, 7], [0.6, 0.0, 7], [0.75, 0.0, 7], [0.0, 0.0, 20]], 1]]:
		var n := 0
		for part: Array in step[1]:
			for i in int(part[2]):
				var pull: Array[float] = [part[0], part[1]]
				n += int(grips.squeezed(1.0 / 90.0, pull))
		print("MENUTEST %s: Griff %s -> %d mal weiter" % ["ok" if n == step[2] and grips.held == -1 else "FEHLER", step[0], n])
	for step: Array in [["ruhig, 0,2 s", 0.2, 0.0, -1], ["ruhig, 0,5 s", 0.5, 0.0, 1], ["bewegt, 0,1 s", 0.1, 1.5, 1]]:
		for i in int(step[1] * 90.0):
			grips.squeezed(1.0 / 90.0, [0.0, 1.0] as Array[float], step[2])
		print("MENUTEST %s: Griff %s -> %s" % ["ok" if grips.held == step[3] else "FEHLER", step[0], "greift" if grips.held >= 0 else "greift nicht"])
		grips.squeezed(1.0 / 90.0, [0.0, 0.0] as Array[float])
	# Pitch, yaw and roll of the head in degrees, and how far the menu may be tilted in the view.
	for pose: Array in [["geradeaus", 0, 0, 0, 1], ["nach hinten", 0, 180, 0, 1], ["Kopf leicht schief", 5, 30, 12, 13],
			["schräg nach unten", -40, -70, 0, 1], ["halb liegend", 50, 20, 8, 1], ["auf dem Rücken", 89, 0, 0, 1],
			["auf dem Rücken, gedreht", 85, 130, 40, 1], ["auf der Seite", 0, 45, 90, 1], ["auf der anderen Seite", 10, -120, -80, 1],
			["Bauchlage", -88, 10, 0, 1]]:
		if ui_open:
			camera.global_basis = ui_root.global_basis
			_toggle_menu()
		camera.global_basis = Basis.from_euler(Vector3(pose[1], pose[2], pose[3]) * PI / 180.0)
		_toggle_menu()
		await get_tree().create_timer(0.4).timeout
		var seen := camera.global_transform.affine_inverse() * menu.dock.global_position
		var below := rad_to_deg(atan2(-seen.y, -seen.z))
		var aside := rad_to_deg(atan2(absf(seen.x), -seen.z))
		var tilt := rad_to_deg(absf((camera.global_basis.inverse() * ui_root.global_basis).get_euler().z))
		var hit := menu.dock.point(camera.global_position, menu.dock.global_transform * Vector3(0, 0.07, 0) - camera.global_position, false)
		var good: bool = ui_open and below > 20.0 and below < 32.0 and aside < 6.0 and tilt <= pose[4] and hit > 0.0
		print("MENUTEST %s: Blick %s -> Leiste %.0f Grad unter der Blickmitte, %.0f seitlich, %.0f gekippt" % ["ok" if good else "FEHLER", pose[0], below, aside, tilt])
	camera.global_basis = Basis.IDENTITY
	_place_ui()
	camera.global_basis = Basis(Vector3.UP, PI * 0.6)
	_toggle_menu()
	print("MENUTEST %s: offen, aber außer Sicht -> kommt her" % ["ok" if ui_open and _menu_in_view() else "FEHLER"])
	_toggle_menu()
	print("MENUTEST %s: offen und in Sicht -> geht zu" % ["ok" if not ui_open else "FEHLER"])
	get_tree().quit()


## The opening as at a real start: once to its end, once skipped with a key.
func _test_opening() -> void:
	for skipped: bool in [false, true]:
		_open()
		var began := Time.get_ticks_msec()
		while not _intro.visible:
			await get_tree().process_frame
		var shown := Time.get_ticks_msec()
		await get_tree().create_timer(1.0).timeout
		var closed := not ui_open and not menu.visible
		var playing := Audio.player.playing and Audio.current < 0
		if skipped:
			var key := InputEventKey.new()
			key.keycode = KEY_SPACE
			key.pressed = true
			Input.parse_input_event(key)
		while _intro:
			await get_tree().process_frame
		var took := (Time.get_ticks_msec() - shown) / 1000.0
		await get_tree().create_timer(0.5).timeout
		var good: bool = closed and playing and not ui_open and Audio.current == 0 and Audio.player.playing and not Audio.player.stream_paused \
			and visuals.index == maxi(visuals.ids.find("supernova"), 0) and (took < 4.0 if skipped else took > 11.7 and took < 12.9)  # it waits up to two beats for the sound
		print("INTROTEST %s: %s, %.1f s, gewartet %.1f s, Titel %d, Visual %d, Menü %s" % ["ok" if good else "FEHLER",
			"übersprungen" if skipped else "ganz", took, (shown - began) / 1000.0, Audio.current, visuals.index, "offen" if ui_open else "zu"])
	await _offer_menu(0.3)
	var left_alone := not ui_open
	Audio.player.stop()
	await _offer_menu(0.3)
	print("INTROTEST %s: mit Musik bleibt das Menü zu, ohne geht es auf" % ("ok" if left_alone and ui_open else "FEHLER"))
	get_tree().quit()


## Films the opening for tools/flashcheck.py and takes pictures at the beats in KR_BEATS.
## Run with --fixed-fps 60; there is no sound, and time does not depend on the computer.
func _test_intro() -> void:
	var out := OS.get_environment("SHOT_DIR")
	Audio.source = Audio.Source.SYNTH
	_auto = false
	ui_open = false
	menu.visible = false
	while not visuals.warmed_up():
		await get_tree().process_frame
	var intro := Intro.new(visuals.rich)
	add_child(intro)
	intro.global_position = camera.global_position
	intro.handover.connect(_first_visual)
	var beats := OS.get_environment("KR_BEATS").split_floats(" ", false)
	var film: FileAccess
	for f in 720:
		await RenderingServer.frame_post_draw
		if f % 360 == 0:
			film = FileAccess.open("%s/%02d.lum" % [out, 1 + f / 360], FileAccess.WRITE)
		var img: Image
		if not beats.is_empty() and is_instance_valid(intro) and intro.t >= beats[0]:
			img = get_viewport().get_texture().get_image()
			img.save_png("%s/intro_%04.1f.png" % [out, beats[0]])
			beats.remove_at(0)
		if f % 2:
			continue
		img = get_viewport().get_texture().get_image()
		film.store_buffer(_shrunk(img))
	film.close()
	print("INTROTEST Ende bei Schlag %.1f, Übergabe %s" % [intro.t, "ja" if visuals.index >= 0 else "NEIN"])
	get_tree().quit()


## What one eye gets to see, while both views are drawn at once.
func eye_picture(eye: int) -> Image:
	await RenderingServer.frame_post_draw
	var rd := RenderingServer.get_rendering_device()
	var rid := RenderingServer.texture_get_rd_texture(RenderingServer.viewport_get_texture(get_viewport().get_viewport_rid()))
	var f := rd.texture_get_format(rid)
	var img := Image.create_from_data(f.width, f.height, false, Image.FORMAT_RGBA8, rd.texture_get_data(rid, eye))
	img.convert(Image.FORMAT_RGB8)
	return img


## The opening for two eyes, on the way it takes in the headset, but without one: this interface
## draws both views at once just as OpenXR does. Pictures of each eye. Needs a shell without
## SteamVR, see tools/stereotest.sh.
func _test_stereo() -> void:
	var pair := XRServer.find_interface("Native mobile")
	if pair == null or not pair.initialize():
		print("STEREOTEST FEHLER: kein Zwei-Augen-Bild")
		get_tree().quit()
		return
	XRServer.primary_interface = pair
	get_viewport().use_xr = true
	Audio.source = Audio.Source.SYNTH
	_open()
	while _intro == null or not _intro.visible:
		await get_tree().process_frame
	for beat: float in [3.0, 8.0, 16.3, 23.9]:
		while _intro and _intro.t < beat:
			await get_tree().process_frame
		for eye in 2:
			var img: Image = await eye_picture(eye)
			img.save_png("%s/auge_%04.1f_%d.png" % [OS.get_environment("SHOT_DIR"), beat, eye])
			img.resize(64, 64, Image.INTERPOLATE_TRILINEAR)
			var lit := 0
			for at in 4096:
				lit += int(img.get_pixel(at % 64, at / 64).get_luminance() > 0.02)
			print("STEREOTEST %s: Schlag %.1f, Auge %d, %d von 4096 Feldern hell" % ["ok" if lit > (8 if beat > 4.0 else 0) else "FEHLER", beat, eye, lit])
	get_tree().quit()


## ONLY names visuals for a test, by number (from 1) or id.
func _asked_for(i: int) -> bool:
	var only := OS.get_environment("ONLY").split(",", false)
	return only.is_empty() or str(i + 1) in only or visuals.ids[i] in only


## Records tiny luminance films for tools/flashcheck.py. Run with --fixed-fps 60.
func _film_flashes() -> void:
	_auto = false
	Audio.source = Audio.Source.SYNTH
	ui_open = false
	menu.visible = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for i in visuals.count():
		if not _asked_for(i):
			continue
		visuals.show_visual(i)
		for f in 240:
			await get_tree().process_frame
		var film := FileAccess.open(OS.get_environment("SHOT_DIR") + "/%02d.lum" % (i + 1), FileAccess.WRITE)
		for f in 360:
			await RenderingServer.frame_post_draw
			if f % 2:
				continue
			var img := get_viewport().get_texture().get_image()
			film.store_buffer(_shrunk(img))
		film.close()
		print("FILM %d %s" % [i + 1, visuals.names[i]])
	get_tree().quit()


func _shoot() -> void:
	_auto = false
	Audio.source = Audio.Source.SYNTH
	ui_open = false
	menu.visible = false
	var out := ProjectSettings.globalize_path("res://").path_join("../shots")
	if OS.has_environment("SHOT_DIR"):
		out = OS.get_environment("SHOT_DIR")
	if OS.has_environment("KR_HEAD"):  # somebody who has walked away from the middle
		var v := OS.get_environment("KR_HEAD").split_floats(",")
		camera.position += Vector3(v[0], v[1], v[2])
	for pair in OS.get_environment("KR_POSE").split(",", false):  # single values of the body: head.x=0.3,right.roll=1
		Body.forced[pair.get_slice("=", 0)] = float(pair.get_slice("=", 1))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DirAccess.make_dir_recursive_absolute(out)
	for i in visuals.names.size():
		if not _asked_for(i):
			continue
		seed(i + 1)
		visuals.show_visual(i)
		while visuals.index != i or visuals._now == null:  # still warming up
			await get_tree().process_frame
		await get_tree().create_timer(float(OS.get_environment("WAIT")) if OS.has_environment("WAIT") else 2.5).timeout
		var a := Performance.get_monitor(Performance.TIME_FPS)
		await RenderingServer.frame_post_draw
		var picture := get_viewport().get_texture().get_image()
		picture.save_png("%s/%02d.png" % [out, i + 1])
		picture.resize(16, 10, Image.INTERPOLATE_TRILINEAR)
		var light := 0.0
		for at in 160:
			light = maxf(light, picture.get_pixel(at % 16, at / 16).get_luminance())
		print("SHOT %d %s fps=%d %s%s" % [i + 1, visuals.names[i], a, visuals._now.folder(), "" if light > 0.02 else "  FEHLER: fast schwarz"])
		for l in visuals._now.links:
			print("VERKNÜPFT %s: bewegt sich um %.2f%s" % [l, l.stirred, "" if l.stirred > 0.001 or not OS.has_environment("KR_BODY") else "  FEHLER: nichts tut sich"])
	get_tree().quit()


## Pulls a list with the pointer, as a pinch does; and what the hands see of themselves.
func _test_hands() -> void:
	_frozen = true
	_auto = false
	ui_open = false
	menu.visible = false
	var expect := func(what: String, good: bool, seen: Variant) -> void:
		print("HANDTEST %s: %s (%s)" % ["ok" if good else "FEHLER", what, seen])
	var clicked: Array[int] = []
	var panel := Panel3D.new()
	add_child(panel)
	panel.setup(Vector2i(600, 500))
	var rolls := ScrollContainer.new()
	var col := UI.column(4)
	for i in 40:
		var b := Button.new()
		b.text = "Titel %d" % i
		b.custom_minimum_size = Vector2(560, 54)
		b.pressed.connect(func() -> void: clicked.append(i))
		col.add_child(b)
	rolls.add_child(col)
	rolls.size = Vector2(600, 500)
	var sheet := Control.new()
	sheet.add_child(rolls)
	panel.fill(sheet)
	panel.global_position = camera.global_position + Vector3(0, -0.3, -1)
	var aim := func(way: Array) -> void:  # heights to pass through while pressing
		for n in way.size() + 4:
			var y: float = way[clampi(n - 2, 0, way.size() - 1)]
			panel.point(panel.global_transform * Vector3(0, (500.0 - y) * Panel3D.METRES, 1), Vector3.FORWARD, n >= 2 and n < way.size() + 2)
			await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout  # a new window loses and gets the focus, which costs a short press
	await aim.call([200.0, 206.0, 211.0, 204.0])
	expect.call("Klick mit unruhiger Hand", clicked == [3], clicked)
	await aim.call(range(400, 90, -10).map(func(y: int) -> float: return float(y)))
	var after := rolls.scroll_vertical
	expect.call("Ziehen schiebt die Liste und klickt nichts", clicked == [3] and after > 200 and after < 340, after)
	for n in 60:
		await get_tree().process_frame
	expect.call("sie läuft kurz nach und bleibt stehen", rolls.scroll_vertical > after and absf(panel._glide) < 400.0, rolls.scroll_vertical)
	panel._glide = 0.0
	rolls.scroll_vertical = 580
	await aim.call([200.0, 200.0, 200.0])
	expect.call("danach geht ein Klick auf das Richtige", clicked == [3, 13], clicked)
	panel.queue_free()
	# The elastic band: the hand turns by one radian within half a second and then stays.
	var v := Visual.new()
	var kept := visuals._now
	visuals._now = v
	var turned: Array[float] = []
	for n in 450:
		visuals.hold(Vector3.UP / 45.0 if n < 45 else Vector3.ZERO, 0.2 / 45.0 if n < 45 else 0.0)
		visuals._step_hands(v, 1.0 / 90.0)
		turned.append(v.grab.get_rotation_quaternion().get_angle())
	expect.call("Das Band zieht erst an", turned[9] < 0.04, "%.3f nach 0,1 s" % turned[9])
	expect.call("schwingt leicht über", turned.max() > 0.52 and turned.max() < 0.62, "%.3f" % turned.max())
	expect.call("und kommt nach dem halben Weg zur Ruhe", absf(turned[-1] - 0.5) < 0.01 and v.spin.length() < 0.01, "%.3f" % turned[-1])
	expect.call("auch beim Heranziehen", absf(v.pull - 0.3) < 0.01, "%.3f" % v.pull)
	for n in 20:
		visuals.hold(Vector3.UP / 45.0, 0.0)
		visuals._step_hands(v, 1.0 / 90.0)
	var pace := v.spin.length()
	visuals._step_hands(v, 1.0 / 90.0)
	expect.call("losgelassen läuft es von selbst weiter", v.spin.length() > pace * 0.95 and pace > 0.3, "%.2f rad/s" % pace)
	visuals._now = kept
	v.free()
	await _test_knocks(expect)
	await _test_glow(expect)
	if not DisplayServer.get_name() == "headless":
		for i in 2:
			gestures.bare[i] = true
			gestures.tips[i] = camera.global_position + Vector3(0.12 * (i * 2 - 1), -0.05, -0.45)
			gestures.spots[i] = gestures.tips[i]
		gestures.shape = ["fist", "middle"]
		_glows.knows.clear()
		_glows._wait = 0.0
		for n in 50:
			gestures._age[1] = 0.33
			await get_tree().process_frame
		await get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/haende.png")
	get_tree().quit()


## The bass drum in the hands, with strokes written down by hand.
func _test_knocks(expect: Callable) -> void:
	Audio.play_index(0)
	await get_tree().process_frame
	Audio.set_process(false)
	var strokes := func(share: float, tension: float) -> Array:  # what is felt within four seconds
		var p := Pulse.new()
		p.level = _pulse.level
		Audio.calm = 0.6
		Audio.tension = tension
		Audio.clock.confidence = 0.9
		Audio.score.until = 1000.0
		Audio.score.events.assign([Vector3(10.5, Score.KICK, 0.35), Vector3(11.0, Score.SNARE, 1.0), Vector3(11.5, Score.KICK, 1.0),
			Vector3(12.0, Score.DROP, 0.8), Vector3(12.02, Score.KICK, 1.0), Vector3(12.5, Score.KICK, 1.0)])
		var out := []
		for n in 360:
			Audio.clock.time = 10.0 + n / 90.0
			var now := p.beat(1.0 / 90.0)
			Audio.calm = 0.6 * share
			if now.x > 0.0:
				out.append([snappedf(Audio.clock.time, 0.01), snappedf(now.x, 0.01), now.y])
		return out
	var felt: Array = strokes.call(1.0, 0.0)
	expect.call("Bassdrum kurz vor dem Schlag, der Drop lang, Snare gar nicht", felt.map(func(f: Array) -> bool: return f[2] > 0.1) == [false, false, true, false]
		and absf(felt[0][0] - 10.46) < 0.02 and is_equal_approx(felt[0][1], 0.12) and is_equal_approx(felt[1][1], 0.4), felt)
	expect.call("in der Pause der Musik still, nur der Drop kommt", strokes.call(0.3, 0.0).size() == 1, strokes.call(0.3, 0.0))
	expect.call("kurz vor dem Drop fast still", strokes.call(1.0, 0.8).size() == 1, strokes.call(1.0, 0.8))
	_pulse.level = 2
	felt = strokes.call(1.0, 0.0)
	expect.call("kräftig ist stärker", is_equal_approx(felt[1][1], 0.68), felt[1][1])
	_pulse.level = 0
	expect.call("aus ist aus", strokes.call(1.0, 0.0).is_empty(), "nichts")
	_pulse.level = 1
	Audio.player.stream_paused = true
	expect.call("angehalten: still", strokes.call(1.0, 0.0).is_empty(), "nichts")
	var p := Pulse.new()
	var rests := [0.0, 0.0]
	for n in 1800:  # one lies on the table, the other in a calm hand
		rests[0] += float(p.held(0, Vector3(1, 0.7, 0), 1.0 / 90.0)) / 90.0
		rests[1] += float(p.held(1, Vector3(0, 0.6 + 0.004 * sin(n / 90.0), 0), 1.0 / 90.0)) / 90.0
	expect.call("ein weggelegter Controller verstummt, ein ruhig gehaltener nicht", absf(rests[0] - Pulse.PATIENCE) < 0.1 and rests[1] > 19.9, rests)
	Audio.set_process(true)
	Audio.play_index(0)


var _given: Array[Dictionary] = []


func _held_things() -> Array[Dictionary]:
	return super() if _given.is_empty() else _given


## The light at the hands, and the line that tells how the menu opens.
func _test_glow(expect: Callable) -> void:
	set_process(false)
	Audio.source = Audio.Source.SYNTH
	var eye := camera.global_transform
	_given = [{"at": eye * Vector3(-0.2, -0.15, -0.5), "does": false, "grabs": false}, {"at": eye * Vector3(0.2, -0.15, -0.5), "does": true, "grabs": true}]
	var glow := func(i: int) -> float: return (_glows._lights[i].material_override as ShaderMaterial).get_shader_parameter("glow")
	var follow := func(seconds: float, menu_open := false) -> Array:
		var seen := []
		for n in int(seconds * 90.0):
			Audio.clock.position = n / 45.0
			Audio.clock.confidence = 1.0
			_glows.follow(gestures, _given, menu_open, false, eye, 1.0 / 90.0)
			seen.append(glow.call(0))
		return seen
	_glows.knows.clear()
	_given[1].does = false
	follow.call(1.0)
	var idle: Array = follow.call(1.0)
	expect.call("Controller tragen einen Lichtpunkt, der im Takt atmet", idle.min() > 0.15 and idle.max() < 0.45 and idle.max() - idle.min() > 0.15, "%.2f bis %.2f" % [idle.min(), idle.max()])
	expect.call("noch keine Zeile", not _glows._hint.visible, _glows._told)
	follow.call(3.0)
	expect.call("dann sagt eine, wie das Menü aufgeht", _glows._hint.visible and _glows._hint.modulate.a > 0.9 and _glows._hint.text.begins_with("Menü"), _glows._hint.text)
	if not DisplayServer.get_name() == "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/controller.png")
	follow.call(10.0)
	var gone := not _glows._hint.visible
	follow.call(30.0)
	expect.call("sie geht nach acht Sekunden, später kommt die nächste", gone and _glows._hint.visible and _glows._hint.text.begins_with("Greifen"), _glows._hint.text)
	_given[1].does = true
	follow.call(1.0)
	expect.call("beim Drücken leuchtet er auf", glow.call(1) > 0.6, glow.call(1))
	expect.call("wer es getan hat, liest es nie wieder", not _glows._hint.visible and "button grab" in _glows.knows, _glows.knows)
	_given[1].does = false
	var lines: Array[String] = []
	for n in 300:
		follow.call(1.0)
		if _glows._hint.visible and (lines.is_empty() or lines[-1] != _glows._hint.text):
			lines.append(_glows._hint.text)
	expect.call("jede einmal, das Menü zweimal, dann ist Ruhe", lines.size() == 3 and lines[-1].begins_with("Menü") and not _glows._hint.visible, lines)
	expect.call("bei offenem Menü reicht der Strahl", follow.call(1.0, true)[-1] < 0.01, glow.call(0))
	gestures.bare = [true, true]
	follow.call(4.0)
	follow.call(30.0)
	expect.call("die Handgeste muss man eigens lernen", _glows._hint.visible and "Mittelfinger" in _glows._hint.text, _glows._hint.text)
	gestures.bare = [false, false]
	_given = []
	set_process(true)


## Works through the whole menu with a controller ray, the other hand idling on the dock.
func _test_clicks() -> void:
	_frozen = true
	Audio.play_index(0)
	_place_ui()
	set_process(false)
	var done: Array[String] = []
	var note := func(what: Variant) -> void: done.append(str(what))
	for link: Array in [[menu.picked, "picked"], [menu.skipped, "skipped"], [menu.visual_picked, "visual"],
			[menu.auto_set, "auto"], [menu.offset_moved, "takt"]]:
		(link[0] as Signal).connect(func(v: Variant) -> void: note.call("%s %s" % [link[1], v]))
	for link: Array in [[menu.play_pressed, "play"], [menu.hide_pressed, "zu"], [menu.quit_pressed, "beenden"]]:
		(link[0] as Signal).connect(func() -> void: note.call(link[1]))
	menu.quit_pressed.disconnect(_ask_quit)
	var eye := camera.global_position + Vector3(0.2, -0.35, -0.2)
	var spot := func(panel: Panel3D, at: Vector2) -> Vector3:
		return panel.global_transform * (Vector3(at.x - panel._px.x * 0.5, panel._px.y - at.y, 0) * Panel3D.METRES)
	var click := func(panel: Panel3D, at: Vector2) -> void:
		for frame in 12:
			_inform()
			var use := {"active": true, "from": eye, "dir": ((spot.call(panel, at) as Vector3) - eye).normalized(),
				"pressed": frame >= 4 and frame < 8}
			var idle := {"active": true, "from": eye, "pressed": false,
				"dir": ((spot.call(menu.dock, Vector2(500, 60)) as Vector3) - eye).normalized()}
			var pair: Array[Dictionary] = [idle, use]
			pointer.point(pair, _panes())
			if frame == 5 and OS.has_environment("KR_BLUR"):  # the window loses the focus in mid-click
				get_window().propagate_notification(NOTIFICATION_WM_WINDOW_FOCUS_OUT)
			await get_tree().process_frame
	var expect := func(what: String, good: bool) -> void:
		print("KLICKTEST %s: %s %s" % ["ok" if good else "FEHLER", what, done.slice(-1)])
	var wait := func() -> void:
		for i in 20:
			_inform()
			await get_tree().create_timer(0.04).timeout
	var keys := func() -> Array[Node]:
		return menu.leaf._content.find_children("*", "BaseButton", true, false).filter(func(k: Node) -> bool:
			return (k as Control).is_visible_in_tree() and (k as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE)
	await wait.call()
	var dock := menu.dock._content.find_children("*", "BaseButton", true, false).filter(func(k: Node) -> bool:
		return (k as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE)
	var middle := func(k: Control) -> Vector2: return k.get_global_rect().get_center()
	for step: Array in [[0, "skipped -1"], [1, "play"], [2, "skipped 1"]]:
		await click.call(menu.dock, middle.call(dock[step[0]]))
		expect.call(step[1], done.size() > 0 and done[-1] == step[1])
	# Visuals: every station.
	await click.call(menu.dock, middle.call(dock[4]))
	await wait.call()
	expect.call("Visuals aufgeklappt", menu.section == 1)
	if "--test-shelf" in OS.get_cmdline_user_args():
		await _test_shelf(click, wait, expect, spot, eye)
		get_tree().quit()
		return
	if "--test-lists" in OS.get_cmdline_user_args():
		await _test_lists(click, wait, keys, expect)
		get_tree().quit()
		return
	var stops: Array[Node] = keys.call()
	var hits := 0
	for i in visuals.count():
		await click.call(menu.leaf, middle.call(stops[i]))
		hits += int(done[-1] == "visual %d" % i)
	expect.call("%d von %d Stationen" % [hits, visuals.count()], hits == visuals.count())
	var before := _auto
	await click.call(menu.leaf, middle.call(stops[-1]))
	expect.call("Automatik umgeschaltet", _auto != before)
	await click.call(menu.leaf, middle.call(stops[-1]))
	# The line: out, in again, moved, into the depot, out of it, and shuffled.
	var all: Array[int] = []
	all.assign(range(visuals.count()))
	_lay_line(all.duplicate())
	var map: Menu.LoopMap = menu._sheet.find_children("*", "Control", true, false).filter(func(k: Node) -> bool: return k is Menu.LoopMap)[0]
	var on_map := func(at: Vector2) -> Vector2: return map.get_global_transform() * at
	var ring := func(i: int) -> Vector2: return on_map.call(map._at[i])
	var pull := func(i: int, to: Vector2) -> void:
		var from: Vector2 = ring.call(i)
		for frame in 40:
			_inform()
			var at: Vector2 = from.lerp(on_map.call(to), smoothstep(8.0, 28.0, frame))
			var use := {"active": true, "from": eye, "dir": ((spot.call(menu.leaf, at) as Vector3) - eye).normalized(),
				"pressed": frame >= 4 and frame < 34}
			if frame == 18 and OS.has_environment("KR_BLUR"):
				get_window().propagate_notification(NOTIFICATION_WM_WINDOW_FOCUS_OUT)
			var pair: Array[Dictionary] = [{"active": false, "from": eye, "dir": Vector3.UP, "pressed": false}, use]
			pointer.point(pair, _panes())
			await get_tree().process_frame
		_inform()
		await wait.call()
	await pull.call(0, Menu.LoopMap._slot(3, all.size()))
	expect.call("Ziehen ohne \"Ändern\" verschiebt nichts", _line == all)
	await click.call(menu.leaf, middle.call(stops[-2]))
	await wait.call()
	expect.call("Ändern an, Depot sichtbar", map.changing and map.size.y > 480.0)
	await click.call(menu.leaf, ring.call(3))
	await wait.call()
	expect.call("Station 3 raus", 3 not in _line and _line.size() == all.size() - 1)
	visuals.show_visual(2)
	_inform()
	_travel(1)
	expect.call("Weiter überspringt sie", visuals.shown() == 4)
	await click.call(menu.leaf, ring.call(3))
	await wait.call()
	expect.call("Station 3 wieder drin, am Ende", _line.size() == all.size() and _line[-1] == 3)
	_lay_line(all.duplicate())
	await wait.call()
	await pull.call(0, Menu.LoopMap._slot(3, all.size()))
	expect.call("0 an Platz 3 gezogen", _line.find(0) == 3 and _line.size() == all.size())
	await pull.call(0, Vector2(500, -400))
	expect.call("Neben dem Menü losgelassen ändert nichts", _line.find(0) == 3 and not map._pulling)
	await pull.call(5, Vector2(500, Menu.LoopMap.DEPOT + 30))
	expect.call("5 ins Depot gezogen", 5 not in _line)
	await pull.call(5, Menu.LoopMap._slot(1, all.size()))
	expect.call("5 aus dem Depot an Platz 1 gezogen", _line.find(5) == 1)
	var later := Playlists.new()
	later.read(_cfg, visuals.ids, visuals.names)
	expect.call("Reihenfolge übersteht einen Neustart", later.line(visuals.ids) == _line)
	var line := _line.duplicate()
	await click.call(menu.leaf, middle.call(stops[-3]))
	var a := line.duplicate()
	var b := _line.duplicate()
	a.sort()
	b.sort()
	expect.call("Gemischt, nichts verloren", line != _line and a == b)
	_lay_line([7] as Array[int])
	await wait.call()
	await click.call(menu.leaf, ring.call(7))
	expect.call("Die letzte Station bleibt", _line == ([7] as Array[int]))
	_lay_line(all.duplicate())
	await wait.call()  # the stations glide across the key on their way
	await click.call(menu.leaf, middle.call(stops[-2]))
	await wait.call()
	expect.call("Fertig", not map.changing)
	# The catalog: every module, chosen, switched off and on, shown.
	visuals.modules.shop = "http://127.0.0.1:1/"
	menu.module_viewed.connect(func(m: Dictionary) -> void: note.call("ansehen " + m.id))
	await click.call(menu.leaf, middle.call(stops[-4]))
	await wait.call()
	var shelf: Array[Node] = keys.call()
	var gallery := menu._sheet.get_child(0) as Gallery
	expect.call("Katalog: %d Karten, ohne Server: %s" % [gallery._all.size(), menu.trouble], gallery._all.size() == visuals.count() and menu.trouble != "")
	expect.call("Katalog passt aufs Blatt: %d" % menu._sheet.get_combined_minimum_size().y, menu._sheet.get_combined_minimum_size().y <= Menu.LEAF)
	var found := 0
	for n in mini(gallery._all.size(), Gallery.PAGE):
		await click.call(menu.leaf, middle.call(shelf[n]))
		found += int(gallery.chosen == gallery._all[n].id and gallery._all[n].has("at"))
	expect.call("%d Karten gewählt" % found, found == mini(gallery._all.size(), Gallery.PAGE))
	var place := visuals.ids.find(gallery.chosen)
	await click.call(menu.leaf, middle.call(gallery._cards[0].get_parent().get_child(Gallery.PAGE + 3)))
	expect.call("Aus der Linie", place not in _line and _line.size() == all.size() - 1)
	await click.call(menu.leaf, middle.call(gallery._cards[0].get_parent().get_child(Gallery.PAGE + 3)))
	expect.call("Wieder drin", place in _line)
	_lay_line(all.duplicate())
	expect.call("Alle Bilder da", gallery._all.all(func(m: Dictionary) -> bool: return visuals.modules.picture_of(m) != null))
	await click.call(menu.leaf, middle.call(gallery._view))
	await wait.call()
	expect.call("Ansehen: %s läuft, Blatt zu" % visuals.names[place], done[-1] == "ansehen " + visuals.ids[place] and visuals.shown() == place and menu.section == -1)
	await click.call(menu.dock, middle.call(dock[4]))
	await wait.call()
	expect.call("Katalog kommt wieder, mit derselben Wahl", menu._sheet.get_child(0) is Gallery and (menu._sheet.get_child(0) as Gallery).chosen == visuals.ids[place])
	await click.call(menu.leaf, middle.call((menu._sheet.get_child(0) as Gallery).get_child(Gallery.PAGE + 4)))
	await wait.call()
	expect.call("Zurück zur Linie", menu._sheet.get_child(0) is Menu.LoopMap)
	# Music: the fields open and close, one at a time.
	await click.call(menu.dock, middle.call(dock[3]))
	await wait.call()
	var chips: Array[Node] = keys.call()
	var few := chips.size()
	await click.call(menu.leaf, middle.call(chips[0]))
	await wait.call()
	var many: Array[Node] = keys.call()
	expect.call("Radio aufgeklappt, %d Tasten" % many.size(), menu._folds[0].open and many.size() == few + Radio.STATIONS.size())
	menu.picked.disconnect(jukebox.pick)
	await click.call(menu.leaf, middle.call(many[few]))
	expect.call("ByteFM", done[-1] == 'picked { "radio": 0 }')
	await click.call(menu.leaf, middle.call(many[few + 1]))
	expect.call("rechte Spalte oben", done[-1] == 'picked { "radio": %d }' % ceili(Radio.STATIONS.size() / 2.0))
	menu.picked.connect(jukebox.pick)
	await click.call(menu.leaf, middle.call(many[0]))
	await wait.call()
	expect.call("alles zugeklappt", keys.call().size() == few)
	# Settings.
	await click.call(menu.dock, middle.call(dock[5]))
	await wait.call()
	var tile := func(text: String) -> Node:
		return keys.call().filter(func(k: Node) -> bool: return k.get_meta("text", "") == text)[0]
	var sizes: Array = keys.call().map(func(k: Node) -> float: return (k as Control).size.y * Panel3D.METRES * 0.6 / 1.7)
	expect.call("%d Felder, für die Hand mindestens %.0f mm hoch" % [sizes.size(), sizes.min() * 1000.0], sizes.size() == 14 and sizes.min() > 0.035)
	await click.call(menu.leaf, middle.call(tile.call("Bild an Musik angleichen")))
	await wait.call()
	var offset := Audio.offset
	var steps: Array[Node] = keys.call().filter(func(k: Node) -> bool: return (k as Control).size.x == 84.0)
	await click.call(menu.leaf, middle.call(steps[1]))
	expect.call("Takt +", absf(Audio.offset - offset + 0.02) < 0.001)
	await click.call(menu.leaf, middle.call(steps[0]))
	expect.call("Takt –", absf(Audio.offset - offset) < 0.001)
	var level := visuals.level
	await click.call(menu.leaf, middle.call(tile.call("Bildqualität")))
	expect.call("Bildqualität %d -> %d" % [level, visuals.level], visuals.level == (level + 1) % 3)
	await click.call(menu.leaf, middle.call(tile.call("Bildqualität")))
	await click.call(menu.leaf, middle.call(tile.call("Bildqualität")))
	var traced := visuals.traced
	await click.call(menu.leaf, middle.call(tile.call("Echte Spiegelungen")))
	expect.call("Spiegelungen umgeschaltet", visuals.traced != traced and visuals._now.rays == (visuals.traced and visuals.rich))
	await click.call(menu.leaf, middle.call(tile.call("Echte Spiegelungen")))
	expect.call("Spiegelungen zurück, Bildqualität wie vorher", visuals.traced == traced and visuals.level == level)
	await click.call(menu.leaf, middle.call(tile.call("Haltung")))
	expect.call("Haltung: Sitzen", not _standing and not menu.standing)
	await click.call(menu.leaf, middle.call(tile.call("Haltung")))
	expect.call("Haltung: Stehen", _standing)
	var bodies: Array[int] = []
	figure.level = Figure.HANDS
	menu.figure = Figure.HANDS
	for i in Figure.NAMES.size():
		await click.call(menu.leaf, middle.call(tile.call("Eigener Körper")))
		bodies.append(figure.level)
	expect.call("Eigener Körper durchgeschaltet: %s" % [bodies], bodies == ([2, 3, 4, 0, 1] as Array[int]) and menu.figure == figure.level)
	var paces: Array[String] = []
	_auto = true
	menu.pace_set.emit(60.0)
	for i in 6:
		await click.call(menu.leaf, middle.call(tile.call("Automatisch weiter")))
		paces.append(menu._pace_said())
	expect.call("Automatisch weiter: %s" % [paces], paces == (["etwa alle 2 Minuten", "etwa alle 4 Minuten", "Aus", "etwa alle 30 Sekunden", "etwa jede Minute", "etwa alle 2 Minuten"] as Array[String])
		and _auto and director.pace == 120.0)
	await click.call(menu.leaf, middle.call(tile.call("Puls in den Händen")))
	expect.call("Puls in den Händen: kräftig", _pulse.level == 2 and menu.knock == 2)
	await click.call(menu.leaf, middle.call(tile.call("Ruhige Fahrt")))
	expect.call("Ruhige Fahrt an", Visual.gentle)
	await click.call(menu.leaf, middle.call(tile.call("Ruhige Fahrt")))
	expect.call("Ruhige Fahrt aus", not Visual.gentle)
	await click.call(menu.leaf, middle.call(tile.call("Steuerung")))
	await wait.call()
	expect.call("Steuerung passt aufs Blatt: %d von %d" % [menu._sheet.get_combined_minimum_size().y, Menu.LEAF], menu._sheet.get_combined_minimum_size().y <= Menu.LEAF)
	await click.call(menu.leaf, middle.call(tile.call("Bild an Musik angleichen")))  # folded up again, everything is on one page
	await wait.call()
	var whole := (keys.call()[-1] as Control).get_global_rect().end.y
	expect.call("Alle Einstellungen auf einer Seite: %d" % whole, whole <= Menu.LEAF - 20.0)
	await click.call(menu.leaf, middle.call(tile.call("Handgesten")))
	await wait.call()
	expect.call("Handgesten passen aufs Blatt: %d" % menu._sheet.get_combined_minimum_size().y, menu._sheet.get_combined_minimum_size().y <= Menu.LEAF)
	gestures.uses = {"trigger": "index", "grab": "fist", "menu": "middle", "next": "clap", "back": "pinky"}
	await click.call(menu.leaf, middle.call(tile.call("Nächstes Visual")))
	expect.call("Geste abgeschaltet, dann die nächste freie", gestures.uses.next == "")
	await click.call(menu.leaf, middle.call(tile.call("Nächstes Visual")))
	expect.call("Ringfinger", gestures.uses.next == "ring")
	await click.call(menu.leaf, middle.call(tile.call("Voriges Visual (kurz halten)")))
	expect.call("Zurück nimmt das Klatschen, das jetzt frei ist", gestures.uses.back == "clap")
	await click.call(menu.leaf, middle.call(tile.call("Klangrausch beenden")))
	expect.call("Beenden", done[-1] == "beenden")
	dock = menu.dock._content.find_children("*", "BaseButton", true, false).filter(func(k: Node) -> bool:
		return (k as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE)
	await click.call(menu.dock, middle.call(dock[5]))
	await wait.call()
	expect.call("Kapitel zu", menu.section == -1)
	await click.call(menu.dock, middle.call(dock[6]))
	await wait.call()
	expect.call("ausgeblendet", not ui_open and not menu.visible)
	_toggle_menu()
	await wait.call()
	expect.call("wieder da, nur die Leiste", menu.visible and menu.section == -1)
	get_tree().quit()


## Winds Trance through the first minutes and looks for stretches in which it goes dark.
func _test_long() -> void:
	_auto = false
	_frozen = true
	Audio.source = Audio.Source.SYNTH
	ui_open = false
	menu.visible = false
	var trance := visuals.ids.find("trance")
	visuals.show_visual(trance)
	while not visuals.warmed_up() or visuals.index != trance or visuals.blending():
		await get_tree().process_frame
	var bright: Array[float] = []
	var set_breath := float(OS.get_environment("KR_BREATH"))
	for i in 60:
		if OS.has_environment("KR_POISON") and i > 10:
			await RenderingServer.frame_post_draw
			var small := get_viewport().get_texture().get_image()
			small.resize(8, 8, Image.INTERPOLATE_BILINEAR)
			bright.append(small.get_pixel(1, 4).get_luminance() + small.get_pixel(6, 4).get_luminance())
			continue
		visuals._now._time = i * 4.0
		visuals._now._drift = i * 4.0 * 0.14
		visuals._now._breath = set_breath
		if i == 10 and OS.has_environment("KR_POISON"):  # one broken number, as from a bad sample
			Audio.surge = NAN
			Audio.energy = NAN
			Audio.phase = NAN
			Audio.bands[5] = NAN
			visuals._now._drift = NAN
			visuals.position.x = NAN
		for k in 2:
			await RenderingServer.frame_post_draw
		var picture := get_viewport().get_texture().get_image()
		picture.resize(32, 20, Image.INTERPOLATE_BILINEAR)
		var sum := 0.0
		for y in 20:
			for x in 32:
				sum += picture.get_pixel(x, y).get_luminance()
		bright.append(sum / 640.0)
		if OS.has_environment("SHOT_DIR") and i in [2, 8, 13, 17, 19, 21]:
			get_viewport().get_texture().get_image().save_png("%s/lang_%03d.png" % [OS.get_environment("SHOT_DIR"), i * 4])
	print("LANGTEST Trance: ", " ".join(bright.map(func(b: float) -> String: return "%.2f" % b)))
	get_tree().quit()


## The tracks of Audius: played, kept, rolled in every way there is, sorted, narrowed down, searched.
func _test_shelf(click: Callable, wait: Callable, expect: Callable, spot: Callable, eye: Vector3) -> void:
	var middle := func(k: Control) -> Vector2: return k.get_global_rect().get_center()
	var picked: Array[int] = []
	menu.picked.disconnect(jukebox.pick)
	menu.picked.connect(func(what: Dictionary) -> void: picked.append(what.get("audius", -1)))
	menu.choose(0)
	await wait.call()
	audius.wake()
	menu._swing(menu._folds[1])
	await wait.call()
	var shelf: AudiusShelf = menu._sheet.find_children("*", "VBoxContainer", true, false).filter(func(k: Node) -> bool: return k is AudiusShelf)[0]
	var press := func(k: Control) -> void:
		await click.call(menu.leaf, middle.call(k))
		await wait.call()
	var pill := func(i: int) -> Control: return shelf.get_child(1).find_children("*", "BaseButton", true, false)[i]  # Playlist, then the genres
	var line := func(i: int) -> Control: return shelf.table._lines[shelf.table._shows.find(i)]
	var ids := func() -> Array: return audius.list.map(func(t: Dictionary) -> String: return t.id)
	var rolled := func() -> int: return shelf.table.roll.scroll_vertical
	var n := audius.list.size()
	expect.call("Audius auf, %d Titel, passt aufs Blatt: %d" % [n, menu._sheet.get_combined_minimum_size().y],
		menu._folds[1].open and n == 24 and menu._sheet.get_combined_minimum_size().y <= Menu.LEAF)
	expect.call("Titel bereinigt", audius.list[0].title == "Gezeiten" and audius.list[3].title == "Sommerset 2026")
	await press.call(line.call(1).get_child(0))
	expect.call("Zweiter Titel gewählt", picked == [1])
	# Rolling: pulled, wiped with a finger, with the stick, the arrows and the bar.
	var steer := func(from: Vector2, to: Vector2, pressed: Callable) -> void:
		for frame in 40:
			_inform()
			var at := from.lerp(to, smoothstep(8.0, 28.0, frame))
			var pair: Array[Dictionary] = [{"active": false, "from": eye, "dir": Vector3.UP, "pressed": false},
				{"active": true, "from": eye, "dir": ((spot.call(menu.leaf, at) as Vector3) - eye).normalized(), "pressed": pressed.call(frame)}]
			pointer.point(pair, _panes())
			await get_tree().process_frame
	var centre: Vector2 = middle.call(shelf.table.roll) - Vector2(100, 0)
	await steer.call(centre + Vector2(0, 120), centre - Vector2(0, 120), func(f: int) -> bool: return f >= 4 and f < 34)
	expect.call("Gezogen: %d" % rolled.call(), rolled.call() > 150 and picked.size() == 1)
	await wait.call()
	shelf.table.roll.scroll_vertical = 0
	await steer.call(centre + Vector2(0, 120), centre - Vector2(0, 120), func(f: int) -> bool: return f >= 4 and f < 34 and f not in [18, 19, 20])
	expect.call("Gezogen, Kniff kurz verloren: %d, nichts gewählt" % rolled.call(), rolled.call() > 100 and picked.size() == 1)
	await wait.call()
	shelf.table.roll.scroll_vertical = 0
	menu.leaf._glide = 0.0
	menu.leaf.leave()
	for i in 20:
		menu.leaf.wheel(10.0)
		await get_tree().process_frame
	expect.call("Mit dem Stick, ohne hinzuzeigen: %d" % rolled.call(), rolled.call() == 200)
	shelf.table.roll.scroll_vertical = 0
	var side: Node = shelf.table.get_child(2)
	await press.call(side.get_child(2))
	expect.call("Pfeil blättert: %d" % rolled.call(), rolled.call() == int(4 * TrackTable.LINE))
	await press.call(line.call(8).get_child(0))
	expect.call("Der neunte Titel lässt sich wählen", picked == [1, 8])
	for i in 4:
		await press.call(side.get_child(2))
	expect.call("Bis ans Ende: %d, letzter Titel in Sicht" % rolled.call(), rolled.call() == int(shelf.table._farthest()) and line.call(23).visible)
	var bar: Rect2 = (side.get_child(1) as Control).get_global_rect()
	await click.call(menu.leaf, Vector2(bar.get_center().x, bar.position.y + 10))
	await wait.call()
	expect.call("Druck auf den Balken oben führt zum Anfang", rolled.call() == 0)
	# Sorting. The titles of the columns: title, plays, hearts, comments, tempo, length, date.
	var heads: Node = shelf._body.get_child(0).get_child(0)
	var ranks: Array = ids.call()
	shelf.table.roll.scroll_vertical = 500
	await press.call(heads.get_child(1))
	expect.call("Sortiert beginnt die Liste oben", rolled.call() == 0)
	var plays := audius.list.map(func(t: Dictionary) -> float: return t.plays)
	var falling := plays.duplicate()
	falling.sort()
	falling.reverse()
	expect.call("Nach Wiedergaben: %s zuerst" % plays[0], plays == falling and plays[0] > 70000)
	await press.call(heads.get_child(1))
	falling.reverse()
	expect.call("Umgekehrt", audius.list.map(func(t: Dictionary) -> float: return t.plays) == falling)
	await press.call(heads.get_child(1))
	expect.call("Beim dritten Mal wieder wie bei Audius", ids.call() == ranks and audius.order == "")
	await press.call(heads.get_child(0))
	expect.call("Nach Titel: %s" % audius.list[0].title, audius.list[0].title.to_lower() <= audius.list[1].title.to_lower() and audius.order == "title")
	audius.clear_view()
	audius._sift_again()
	# Filters.
	await press.call(shelf.get_child(0).get_child(1))
	expect.call("Filter offen, passen aufs Blatt", shelf.page == AudiusShelf.FILTER and shelf._body.get_child(0).get_combined_minimum_size().y <= shelf._body.size.y)
	var rows: Array[Node] = shelf._body.get_child(0).get_children()  # time, length, tempo, plays, hearts, comments, keys
	await press.call(rows[3].get_child(3))
	expect.call("Ab 10.000 mal gehört: %d" % audius.list.size(), audius.list.size() > 0 and audius.list.size() < n and audius.list.all(func(t: Dictionary) -> bool: return t.plays >= 10000))
	await press.call(rows[2].get_child(2))
	expect.call("Dazu ruhiges Tempo: keiner, und es wird gesagt: %s" % audius.note, audius.list.is_empty() and "Filter" in audius.note)
	await press.call(rows[2].get_child(1))
	await press.call(rows[0].get_child(3))
	expect.call("Zeitraum immer, der Filter bleibt", audius.span == "allTime" and "allTime" in audius._what and audius.sieve.size() == 1)
	await press.call(rows[6].get_child(2))
	expect.call("Zu den Titeln", shelf.page == AudiusShelf.LIST and shelf.table != null)
	await press.call(shelf.get_child(0).get_child(1))
	await press.call((shelf._body.get_child(0).get_child(6) as Node).get_child(1))
	expect.call("Zurückgesetzt", audius.list.size() == n and audius.sieve.is_empty() and audius.span == "month")
	# The plus beside a track.
	await press.call(shelf.get_child(0).get_child(1))
	for i: int in [4, 1]:
		await press.call(line.call(i).get_child(1))
	expect.call("Zwei Titel in die Playlist: %s" % [playlists.now.tracks], playlists.now.tracks == ([ranks[4], ranks[1]] as Array[String]) and playlists.now.music == Playlists.TRACKS)
	await press.call(pill.call(0))
	expect.call("Fach Playlist, in dieser Reihenfolge", audius.shelf == Audius.KEPT and ids.call() == Array(playlists.now.tracks))
	await press.call(line.call(0).get_child(1))
	expect.call("Einer raus, bleibt zum Zurücklegen stehen", playlists.now.tracks.size() == 1 and audius.list.size() == 2)
	await press.call(line.call(0).get_child(1))
	expect.call("Wieder drin", playlists.now.tracks.size() == 2)
	for i in 2:
		await press.call(line.call(i).get_child(1))
	expect.call("Ohne Titel wieder freie Musik", playlists.now.music == Playlists.FREE)
	await press.call(pill.call(0))
	expect.call("Leeres Fach sagt, was zu tun ist", audius.list.is_empty() and "Plus" in audius.note)
	await press.call(pill.call(2))
	expect.call("Techno", audius.shelf == 1 and audius.list.size() == n)
	await press.call(pill.call(4))
	await press.call(shelf.get_child(0).get_child(1))
	expect.call("Psytrance wird gesucht, ohne Zeitraum: %s" % audius._what, audius.shelf == 3 and "query=psytrance&genre=Trance" in audius._what
		and shelf._body.get_child(0).get_child_count() == 6)
	await press.call(shelf.get_child(0).get_child(1))
	# Searching.
	audius.words = "alt"
	await press.call(shelf.get_child(0).get_child(0))
	var key := func(word: String) -> Control:
		return shelf._body.find_children("*", "BaseButton", true, false).filter(func(k: Node) -> bool: return k.has_meta("text") and k.get_meta("text") == word)[0]
	for word: String in ["ü", "y", "q", "Löschen"]:
		await press.call(key.call(word))
	expect.call("Getippt und gelöscht, die alte Suche ist weg: %s" % audius.words, audius.words == "üy")
	await press.call(key.call("Suchen"))
	expect.call("Gesucht: %s" % audius._what, audius.shelf == -1 and shelf.page == AudiusShelf.LIST and "relevant" in audius._what)
	await press.call(shelf._body.get_child(0).get_child(0).get_child(2))
	expect.call("Nach Herzen: Audius sucht nach Beliebtheit", "popular" in audius._what and audius.list[0].hearts == 622.0)
	jukebox.ask()
	expect.call("Für die Playlist gelten Filter und Reihenfolge nicht", audius.order == "" and audius.sieve.is_empty())


## Playlists: a new one, its page, its name, switching, music, and what is left after a restart.
func _test_lists(click: Callable, wait: Callable, keys: Callable, expect: Callable) -> void:
	var all: Array[int] = []
	all.assign(range(visuals.count()))
	var middle := func(k: Control) -> Vector2: return k.get_global_rect().get_center()
	var tabs := func() -> Array[Node]:
		return menu._sheet.get_child(0).get_children().filter(func(k: Node) -> bool: return k is HBoxContainer)[0].get_children()
	var tab := func(i: int) -> void:
		await click.call(menu.leaf, middle.call((tabs.call() as Array)[i]))
		await wait.call()
	var press := func(at: int) -> void:
		await click.call(menu.leaf, middle.call((keys.call() as Array)[at]))
		await wait.call()
	var page := func() -> PlaylistPage: return menu._sheet.get_child(0) as PlaylistPage
	var file := ConfigFile.new()  # an old one, with names, as it was until the end of 2026
	file.set_value("visuals", "strecke", [visuals.names[3], visuals.ids[1]])
	file.set_value("visuals", "aus", [visuals.ids[0], visuals.names[5]])
	var lists := Playlists.new()
	lists.read(file, visuals.ids, visuals.names)
	var old := lists.line(visuals.ids)
	expect.call("Alte Linie übernommen: %s" % [old], lists.all.size() == 3 and old.slice(0, 2) == ([3, 1] as Array[int])
		and 0 not in old and 5 not in old and old.size() == visuals.count() - 2)
	file.set_value("playlists", "alle", [{"name": 7, "line": "x", "music": "Polka"}, 3, {"line": [visuals.ids[2], "gibt.es.nicht", 4]}])
	file.set_value("playlists", "jetzt", 99)
	lists.read(file, visuals.ids, visuals.names)
	expect.call("Verdorbene Einträge stören nicht", lists.all.size() == 4 and lists.at == 1 and lists.line(visuals.ids) == ([2] as Array[int])
		and lists.all[0].music == Playlists.FREE and lists.all[0].name == "7")
	var places: Array[int] = [1, 0]
	lists.now.off = ["fort"] as Array[String]
	lists.lay(places, visuals.ids)
	expect.call("Fehlende Module behalten ihren Platz: %s" % [lists.now.line], lists.now.line == ([visuals.ids[1], "gibt.es.nicht", visuals.ids[0]] as Array[String])
		and lists.line(visuals.ids) == places and "fort" in lists.now.off and lists.now.off.size() == visuals.count() - 1)
	lists.write(file)
	lists.at = lists.all.size() - 1
	lists.remove()
	lists.write(file)
	lists.read(file, visuals.ids, visuals.names)
	expect.call("Fertige Playlists werden nur einmal angeboten", lists.all.size() == 3)
	playlists.read(ConfigFile.new(), visuals.ids, visuals.names)
	expect.call("Ruhe und Abtauchen stehen bereit: %s" % [playlists.all[-1].line], playlists.all.size() == 3 and playlists.at == 0 and playlists.calm() == 1 and playlists.all[1].music == "Ambient" and playlists.all[2].shuffle)
	for list: Dictionary in [Playlists.REST, Playlists.DIVE]:
		expect.call("%s nennt nur Visuals, die es gibt" % list.name, list.line.all(func(id: String) -> bool: return DirAccess.dir_exists_absolute("res://modules/" + id)))
	playlists.at = 2
	menu.list_removed.emit()
	playlists.at = 1
	menu.list_removed.emit()
	menu.show_page(Menu.LINE)
	expect.call("Ruhe lässt sich löschen", playlists.all.size() == 1 and playlists.at == 0)
	await wait.call()
	_lay_line([4, 2, 6, 1] as Array[int])
	visuals.show_visual(2)
	await wait.call()
	await tab.call(1)
	expect.call("Neue Playlist, ihre Seite ist offen", playlists.all.size() == 2 and playlists.at == 1 and page.call() != null)
	expect.call("Sie beginnt als Kopie, das Visual bleibt", _line == ([4, 2, 6, 1] as Array[int]) and visuals.shown() == 2)
	# Keys of the page: name, delete, line; order 3 4; next 5 6 7; music 8 9 10.
	await press.call(0)
	var key := func(word: String) -> Control:
		return (keys.call() as Array).filter(func(k: Node) -> bool: return k.has_meta("text") and k.get_meta("text") == word)[0]
	for i in 10:
		await click.call(menu.leaf, middle.call(key.call("Löschen")))
	expect.call("Name gelöscht", playlists.now.name == "")
	for ch in "tee":
		await click.call(menu.leaf, middle.call(key.call(ch)))
	expect.call("Neuer Name %s" % playlists.now.name, playlists.now.name == "tee")
	await press.call(0)
	expect.call("Tastatur wieder zu", not page.call()._naming.open)
	expect.call("Seite passt aufs Blatt: %d" % menu._sheet.get_combined_minimum_size().y, menu._sheet.get_combined_minimum_size().y <= Menu.LEAF)
	await press.call(4)
	expect.call("Zufällig, die Linie bleibt", playlists.now.shuffle and tour.mixed and _line == ([4, 2, 6, 1] as Array[int]))
	var seen := {}
	for i in _line.size():
		seen[visuals.shown()] = true
		var before := visuals.shown()
		_travel(1)
		if visuals.shown() == before:
			seen.clear()
	expect.call("Eine Runde zeigt jedes einmal", seen.size() == _line.size())
	await press.call(3)
	expect.call("Wieder wie auf der Linie", not playlists.now.shuffle and not tour.mixed)
	await press.call(5)
	expect.call("Von Hand", not _auto)
	await press.call(7)
	expect.call("Mit jedem Titel, schaltet die Automatik ein", _auto and playlists.now.by_track)
	visuals.show_visual(2)
	audius.current = {"id": "eins"}
	jukebox.heard = ""
	jukebox.listen()
	_auto_clock = director.pace + 1.0
	expect.call("Derselbe Titel: kein Wechsel, auch nach langer Zeit", _wish() == Director.Wish.NONE)
	audius.current = {"id": "zwei"}
	jukebox.listen()
	expect.call("Nächster Titel: Wechsel", _wish() == Director.Wish.NOW)
	_travel(1)
	jukebox.listen()
	expect.call("Nur einmal", _wish() == Director.Wish.NONE)
	audius.current = {}
	jukebox.listen()
	_auto_clock = director.pace + 1.0
	expect.call("Ohne Titel geht es nach der Zeit", visuals.ended() != null or _wish() == Director.Wish.SOON or jukebox.heard != "")
	await press.call(6)
	expect.call("Nach Zeit", _auto and not playlists.now.by_track)
	await press.call(5)
	# Music of its own.
	await press.call(9)
	expect.call("Genre %s läuft: %s" % [playlists.now.music, audius.current.get("title")], playlists.now.music == "Charts" and audius.shelf == 0 and not audius.current.is_empty())
	await press.call(12)
	expect.call("Techno", playlists.now.music == "Techno" and audius.shelf == 1 and audius._queue.size() == 24)
	var ids := audius.list.map(func(t: Dictionary) -> String: return t.id)
	await press.call(10)
	expect.call("Feste Titel, noch keine: die Musik läuft weiter", playlists.now.music == Playlists.TRACKS and not audius.current.is_empty())
	_keep_track(ids[5])
	_keep_track(ids[2])
	await press.call(2)
	expect.call("Zur Linie", menu._sheet.get_child(0) is Menu.LoopMap)
	await tab.call(0)
	expect.call("Erste Playlist läuft mit ihrem ersten Visual", playlists.at == 0 and visuals.shown() == _line[0])
	_lay_line(all.duplicate())
	expect.call("Die Linien sind getrennt", playlists.all[1].line.size() == 4)
	await wait.call()  # without the depot the page is lower
	await tab.call(1)
	expect.call("Zweite: Visual %d, ihr erster Titel" % visuals.shown(), playlists.at == 1 and visuals.shown() == 4 and audius.current.get("id") == ids[5])
	audius.step(1)
	expect.call("Dann ihr zweiter", audius.current.id == ids[2])
	audius.step(1)
	expect.call("Und wieder von vorn", audius.current.id == ids[5])
	var text := _cfg.encode_to_text()
	var back := ConfigFile.new()
	expect.call("Datei lesbar", back.parse(text) == OK)
	lists.read(back, visuals.ids, visuals.names)
	expect.call("Übersteht einen Neustart", lists.all == playlists.all and lists.at == 1)
	expect.call("Von den Titeln stehen nur die Nummern darin", audius.list.all(func(t: Dictionary) -> bool: return t.title not in text and t.artist not in text))
	# Deleting asks first.
	await tab.call(1)
	expect.call("Zweiter Druck öffnet ihre Seite", page.call() != null)
	await press.call(1)
	expect.call("Löschen fragt nach", playlists.all.size() == 2)
	await press.call(1)
	expect.call("Gelöscht, die erste läuft", playlists.all.size() == 1 and playlists.at == 0 and _line == all and menu._sheet.get_child(0) is Menu.LoopMap)
	for i in Playlists.MOST + 1:
		menu.list_added.emit()
	menu.show_page(Menu.LINE)
	await wait.call()
	for p in playlists.all.slice(1):
		p.name = "MMMMMMMMMMMMMMMMMM"
	menu.show_page(Menu.LINE)
	await wait.call()
	expect.call("%d Playlists, mehr nicht, alle auf dem Blatt" % playlists.all.size(), playlists.all.size() == Playlists.MOST
		and (tabs.call() as Array).size() == Playlists.MOST and ((tabs.call() as Array)[-1] as Control).get_global_rect().end.x <= (menu._sheet.get_child(0) as Control).get_global_rect().end.x + 1.0)
	while playlists.all.size() > 1:
		playlists.at = playlists.all.size() - 1
		menu.list_removed.emit()
	audius.leave()
	audius.shelf = 0
	audius.list = []
	_lay_line(all.duplicate())
	menu.show_page(Menu.LINE)
	await wait.call()


func _test_ui() -> void:
	_frozen = true
	_auto = false
	Audio.play_index(0)
	camera.fov = 58.0
	if OS.has_environment("KR_POSE"):  # pitch, yaw, roll of the head, seen as wide as in the headset
		var pose := OS.get_environment("KR_POSE").split_floats(",")
		camera.rotation_degrees = Vector3(pose[0], pose[1], pose[2])
		camera.fov = 96.0
	_place_ui()
	if not OS.has_environment("KR_POSE"):
		camera.rotation.x = -0.06
	visuals.show_visual(1)
	var snap := func(n: String) -> void:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/ui_%s.png" % [OS.get_environment("SHOT_DIR"), n])
	await get_tree().create_timer(4.0).timeout
	await get_tree().create_timer(0.8).timeout
	await snap.call("0_leiste")
	for section in 3:
		menu.choose(section)
		if section == 1:
			visuals.show_visual(4)
		await get_tree().create_timer(0.16).timeout
		if section == 1 and OS.has_environment("KR_LINE"):  # three taken out, then being changed
			await get_tree().create_timer(0.9).timeout
			await snap.call("linie")
			_lay_line([10, 4, 11, 1, 6, 5, 3, 7, 9] as Array[int])
			await get_tree().create_timer(1.2).timeout
			await snap.call("linie_kurz")
			(menu._sheet.find_children("*", "Control", true, false).filter(func(k: Node) -> bool: return k is Menu.LoopMap)[0] as Menu.LoopMap)._change()
		if section == 0:
			await snap.call("auf")
		await get_tree().create_timer(0.9).timeout
		if section != 1:
			await snap.call("%d_zu" % (section + 1))
			menu._swing(menu._folds[0])
			await get_tree().create_timer(0.8).timeout
		await snap.call("%d_offen" % (section + 1))
		if section == 1:
			menu.show_page(Menu.CATALOG)
			await get_tree().create_timer(1.6).timeout
			await snap.call("katalog")
			for name: String in ["Kopfkino", "Ruhig ausklingen", "Nur Kugeln"]:
				playlists.add(visuals.ids)
				playlists.now.name = name
			playlists.at = playlists.all.size() - 1
			menu.show_page(Menu.LINE)
			await get_tree().create_timer(1.2).timeout
			await snap.call("listen")
			menu.show_page(Menu.LIST)
			await get_tree().create_timer(0.8).timeout
			await snap.call("playlist")
			playlists.now.merge({"music": "Techno", "shuffle": true}, true)
			await get_tree().create_timer(0.8).timeout
			await snap.call("playlist_genre")
			playlists.now.merge({"music": Playlists.TRACKS, "tracks": ["a", "b", "c"], "by_track": true}, true)
			(menu._sheet.get_child(0) as PlaylistPage)._name()
			await get_tree().create_timer(0.8).timeout
			await snap.call("playlist_name")
			(menu._sheet.get_child(0) as PlaylistPage)._name_done()
			await get_tree().create_timer(0.8).timeout
			await snap.call("playlist_titel")
			menu.show_page(Menu.LINE)
		if section == 0:
			Audio.current = -1
			audius.wake()
			menu._swing(menu._folds[1])
			var until := Time.get_ticks_msec() + 8000
			while audius.note != "" and Time.get_ticks_msec() < until:
				await get_tree().process_frame
			audius.current = audius.list[2] if audius.list.size() > 2 else {}
			if audius.list.size() > 4:
				playlists.now.tracks.assign([audius.list[1].id, audius.list[4].id])
			await get_tree().create_timer(0.8).timeout
			_inform()
			await snap.call("1_audius")
			audius.words = "Progressive"
			var shelf := (menu._sheet.find_children("*", "Control", true, false).filter(func(k: Node) -> bool: return k is AudiusShelf)[0] as AudiusShelf)
			audius.sort_by("plays")
			shelf.table.turn(3.0)
			await get_tree().create_timer(0.8).timeout
			await snap.call("1_sortiert")
			audius.narrow("bpm", 3)
			audius.narrow("plays", 1)
			shelf.turn(AudiusShelf.FILTER)
			await get_tree().create_timer(0.8).timeout
			await snap.call("1_filter")
			audius.clear_view()
			shelf.turn(AudiusShelf.SEARCH)
			await get_tree().create_timer(0.4).timeout
			await snap.call("1_suche")
			audius.current = {}
	menu._swing(menu._folds[0])
	await get_tree().create_timer(0.8).timeout
	await snap.call("4_takt")
	menu._swing(menu._folds[1])
	await get_tree().create_timer(0.8).timeout
	await snap.call("5_steuerung")
	menu.choose(2)
	await get_tree().create_timer(0.5).timeout
	get_tree().quit()
