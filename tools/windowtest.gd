extends SceneTree
## Klangrausch in the window, with a made-up mouse and keyboard; see tools/windowtest.sh.
## The scripts are loaded late: when this one is read the autoloads are not there yet.

var app: Node3D
var audio: Node
var bad := 0
var _said: Array[String] = []  # of the step under way
var _lost := false  # another window came to the front meanwhile
var _held := 0  # buttons of the mouse


func _init() -> void:
	_run.call_deferred()


func expect(what: String, good: bool) -> void:
	_said.append("FENSTERTEST %s: %s" % ["ok" if good else "FEHLER", what])


# --- Hands on the desk

func frames(n: int) -> void:
	for i in n:
		await process_frame


func wait(seconds: float) -> void:
	await create_timer(seconds).timeout


## Waits for it, at the longest so many seconds.
func until(true_now: Callable, seconds := 8.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not true_now.call() and Time.get_ticks_msec() < end:
		await process_frame
	return true_now.call()


func mouse(at: Vector2, button := MOUSE_BUTTON_NONE, down := false, double := false) -> void:
	var e: InputEventMouse = InputEventMouseMotion.new()
	if button != MOUSE_BUTTON_NONE:
		var press := InputEventMouseButton.new()
		press.button_index = button
		press.pressed = down
		press.double_click = double
		if button <= MOUSE_BUTTON_MIDDLE:
			_held = _held | 1 << (button - 1) if down else _held & ~(1 << (button - 1))
		e = press
	e.button_mask = _held
	e.shift_pressed = Input.is_key_pressed(KEY_SHIFT)
	e.position = at
	e.global_position = at
	Input.parse_input_event(e)
	await frames(2)


func click(at: Vector2) -> void:
	await mouse(at)
	await mouse(at, MOUSE_BUTTON_LEFT, true)
	await mouse(at, MOUSE_BUTTON_LEFT, false)


func roll(at: Vector2, way: MouseButton, notches: int) -> void:
	for i in notches:
		await mouse(at, way, true)
		await mouse(at, way, false)


func drag(from: Vector2, to: Vector2, steps := 15) -> void:
	await mouse(from)
	await mouse(from, MOUSE_BUTTON_LEFT, true)
	for i in steps:
		await mouse(from.lerp(to, (i + 1.0) / steps))
	await mouse(to, MOUSE_BUTTON_LEFT, false)


func press(code: Key, down := true, echo := false, with := 0, letter := 0) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.unicode = letter
	e.pressed = down
	e.echo = echo
	e.ctrl_pressed = with & KEY_MASK_CTRL
	e.shift_pressed = with & KEY_MASK_SHIFT
	Input.parse_input_event(e)
	await process_frame


func key(code: Key, with := 0, letter := 0) -> void:
	await press(code, true, false, with, letter)
	await press(code, false, false, with, letter)


func write(what: String) -> void:
	for letter in what:
		await key(KEY_SPACE if letter == " " else OS.find_keycode_from_string(letter.to_upper()), 0, letter.unicode_at(0))


## The middle of something on the screen, in pixels of the window.
func middle(c: Control, across := 0.5) -> Vector2:
	var r := c.get_global_rect()
	return Vector2(r.position.x + r.size.x * across, r.get_center().y) * root.content_scale_factor


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SHOT_DIR").path_join("window_%s.png" % name))


# --- What is tried

func _run() -> void:
	root.focus_exited.connect(func() -> void: _lost = true)
	audio = root.get_node("Audio")
	app = load("res://scripts/main.gd").new()
	app._frozen = true
	root.add_child(app)
	await _try(_opening, 1)
	app.desk.zoom = 1.0
	audio.volume = 1.0
	audio.muted = false
	app.desk._can.clear()
	for step: Callable in [_hiding, _typing, _playing, _loudness, _keys, _hand, _catalogue, _workshop, _lacking, _hauls, _files, _window, _sizes, _twin, _thrift]:
		if OS.get_environment("ONLY") == "" or step.get_method().trim_prefix("_") in OS.get_environment("ONLY").split(" "):
			await _try(step, 3)
	print("FENSTERTEST fertig, %d Fehler" % bad)
	audio.net.close()
	quit(bad)


## A window that loses the focus lets go of everything, as it should. That is no fault of the
## step, so it gets another chance.
func _try(step: Callable, chances: int) -> void:
	for n in chances:
		_said.clear()
		_lost = false
		await step.call()
		if not _lost or not _said.any(func(s: String) -> bool: return "FEHLER" in s):
			break
		print("FENSTERTEST   ein anderes Fenster kam dazwischen, nochmal")
		root.grab_focus()
		await wait(1.0)
	for s in _said:
		print(s)
		bad += int("FEHLER" in s)


func _opening() -> void:
	expect("Erst kommt der Hinweis, mit Mauszeiger und ohne Pult", await until(func() -> bool: return app._notice != null, 10.0)
		and not app.desk.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	await wait(0.3)
	await shot("hinweis")
	await click(middle(app._notice.sheet.find_children("*", "BaseButton", true, false)[0]))
	await until(func() -> bool: return app._intro != null, 5.0)
	expect("Vorspann verdeckt das Pult", app._notice == null and app._intro != null and not app.desk.visible)
	await until(func() -> bool: return app._intro.visible, 60.0)
	await wait(1.0)
	await click(Vector2(640, 300))
	expect("Klick überspringt den Vorspann", await until(func() -> bool: return app._intro == null, 6.0) and app.desk.visible)


func _hiding() -> void:
	var desk: Node = app.desk
	audio.play_net(OS.get_environment("KR_SONG"), 60.0)
	expect("Musik läuft", await until(func() -> bool: return audio.energy > 0.05 and app.menu.playing, 20.0))
	await mouse(Vector2(600, 300))
	expect("Pult kommt mit der Maus", await until(func() -> bool: return desk._shown == 1.0, 1.0) and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	expect("Pult und Mauszeiger gehen nach drei Sekunden", await until(func() -> bool: return desk._shown == 0.0 and Input.mouse_mode == Input.MOUSE_MODE_HIDDEN, 5.0))
	await shot("leer")
	root.propagate_notification(Node.NOTIFICATION_WM_MOUSE_EXIT)
	expect("Neben dem Fenster ist der Mauszeiger da", await until(func() -> bool: return Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, 0.5) and desk._shown == 0.0)
	await mouse(Vector2(640, 780))
	await wait(4.5)
	expect("bleibt, solange die Maus darauf liegt", desk._shown == 1.0)
	await mouse(Vector2(600, 300))
	await key(KEY_3)
	await wait(4.5)
	expect("bleibt, solange ein Blatt offen ist", desk._shown == 1.0 and app.menu.section == 2)
	var before: Basis = app.visuals._now.grab
	await click(Vector2(1200, 100))
	await wait(0.6)
	expect("Klick daneben schließt das Blatt und greift nichts", app.menu.section < 0 and app.visuals._now.grab.is_equal_approx(before))


func _typing() -> void:
	var menu: Node = app.menu
	await key(KEY_F, KEY_MASK_CTRL)
	expect("Strg F führt ins Suchfeld", await until(func() -> bool: return root.gui_get_focus_owner() is LineEdit, 4.0))
	var was: bool = menu.playing
	await write("max müller 1")
	expect("getippt: %s" % app.audius.words, app.audius.words == "max müller 1")
	expect("Leertaste und Ziffern gehen dabei ins Feld", menu.playing == was and menu.section == 0)
	await shot("suche")
	await key(KEY_ENTER)
	await wait(0.5)
	expect("Eingabe sucht", app.audius.shelf == -1 and app.audius.list.size() == 24)
	var table: Node = menu.find_child("*", true, false)
	for found in app.desk.find_children("*", "ScrollContainer", true, false):
		if found.get_parent().get_script() == load("res://scripts/track_table.gd"):
			table = found.get_parent()
	await click(middle(table._lines[0]))
	await wait(0.3)
	expect("Klick wählt einen Titel: %s" % menu.heard(), app.audius.current.get("id", "") == "probe0" and "Gezeiten" in menu.heard())
	var rolled: int = table.roll.scroll_vertical
	await roll(middle(table._lines[0]), MOUSE_BUTTON_WHEEL_DOWN, 3)
	await wait(0.3)
	expect("Mausrad rollt die Liste", table.roll.scroll_vertical > rolled)
	await key(KEY_F, KEY_MASK_CTRL)
	await until(func() -> bool: return root.gui_get_focus_owner() is LineEdit, 4.0)
	await key(KEY_ESCAPE)
	expect("Esc verlässt das Feld, danach sind Tasten wieder Tasten", root.gui_get_focus_owner() == null)
	if menu.section >= 0:
		await key(KEY_ESCAPE)
	await wait(0.6)
	expect("Esc schließt das Blatt", menu.section < 0)
	menu.choose(1)
	for page in 4:  # the playlist with its name is on one of them
		menu.show_page(page)
		await wait(0.4)
		var pages := root.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_method("_name_done"))
		if pages.is_empty():
			continue
		pages[0]._name()
		await wait(0.4)
		await key(KEY_BACKSPACE)
		expect("Der Name ist gelöscht", menu.playlists.now.name == "")
		menu.fold_up()
		await wait(1.0)
		expect("Blatt zu, und die Playlist hat wieder einen: %s" % menu.playlists.now.name, menu.playlists.now.name != "")
		break


## The track chosen before is one that does not exist: the song takes its place.
func _playing() -> void:
	audio.play_net(OS.get_environment("KR_SONG"), 60.0)
	await until(func() -> bool: return audio.where() > 0.5, 15.0)
	var line: Control = app.desk.bar.get_child(1)
	await click(middle(line))
	await until(func() -> bool: return audio.where() > 29.0, 12.0)
	var at: float = audio.where()
	expect("Klick auf die Mitte springt zu %.1f von %.0f s" % [at, audio.length()], absf(at - audio.length() * 0.5) < 2.0)
	expect("danach ist wieder Ton da", await until(func() -> bool: return audio.energy > 0.05 and audio.where() > at + 0.5, 8.0))
	at = audio.where()
	await key(KEY_LEFT, KEY_MASK_SHIFT)
	await until(func() -> bool: return audio.where() < at - 5.0, 8.0)
	expect("Umschalt Links springt 10 s zurück: %.1f auf %.1f" % [at, audio.where()], absf(audio.where() - at + 10.0) < 2.5)
	await until(func() -> bool: return audio.energy > 0.05, 8.0)
	await key(KEY_SPACE)
	await wait(0.3)
	expect("Leertaste hält an", not app.menu.playing)
	await wait(3.6)
	expect("Pult bleibt in der Pause", app.desk._shown == 1.0)
	await key(KEY_MEDIAPLAY)
	expect("Medientaste spielt weiter", await until(func() -> bool: return app.menu.playing, 2.0))


func _loudness() -> void:
	var bar: Node = app.desk.bar
	var heard := func() -> float: return AudioServer.get_bus_volume_db(0) + AudioServer.get_bus_volume_db(audio.player.bus if audio.player.bus is int else AudioServer.get_bus_index(audio.player.bus))
	await until(func() -> bool: return audio.energy > 0.05, 8.0)
	var loud: float = heard.call()
	var at: Vector2 = (bar._loud.get_global_rect().position + Vector2(lerpf(bar.KNOB.x, bar.KNOB.y, 0.5), bar._loud.size.y * 0.5)) * root.content_scale_factor
	await click(at)
	expect("Klick in die Mitte des Reglers: %.2f" % audio.volume, absf(audio.volume - 0.5) < 0.03)
	await roll(at, MOUSE_BUTTON_WHEEL_UP, 1)
	expect("Mausrad darüber: %.2f" % audio.volume, absf(audio.volume - 0.55) < 0.03)
	await wait(1.0)
	expect("leiser um %.1f dB, die Messung merkt nichts: energy %.2f" % [loud - heard.call(), audio.energy], loud - heard.call() > 3.0 and audio.energy > 0.05)
	await key(KEY_0)
	await wait(1.0)
	expect("0 macht stumm, das Visual tanzt weiter: energy %.2f" % audio.energy, audio.muted and audio.energy > 0.05)
	audio.muted = false
	audio.volume = 0.5
	await press(KEY_UP)
	await press(KEY_UP, true, true)
	await press(KEY_UP, true, true)
	await press(KEY_UP, false)
	expect("Hoch gehalten geht weiter: %.2f" % audio.volume, is_equal_approx(audio.volume, 0.65))
	audio.volume = 1.0


func _keys() -> void:
	app._auto_clock = -100.0
	var trips := [0]
	app.desk.travelled.connect(func(_by: int) -> void: trips[0] += 1)
	await press(KEY_RIGHT)
	for i in 5:
		await press(KEY_RIGHT, true, true)
	await press(KEY_RIGHT, false)
	expect("Rechts gehalten ist ein Visual, nicht sechs: %d" % trips[0], trips[0] == 1)
	await key(KEY_H)
	await wait(0.8)
	expect("H zeigt die Tasten", app.menu.section == 2 and app.menu._keys.open)
	await shot("tasten")
	await key(KEY_1)
	await wait(0.6)
	expect("1 öffnet die Musik", app.menu.section == 0)
	await key(KEY_1)
	await wait(0.6)
	expect("nochmal 1 schließt sie", app.menu.section < 0)
	await key(KEY_PLUS, KEY_MASK_CTRL)
	await frames(3)
	expect("Strg + macht größer: %.2f" % app.desk.zoom, is_equal_approx(app.desk.zoom, 1.1))
	await key(KEY_0, KEY_MASK_CTRL)
	expect("Strg 0 wieder wie vorher, nicht stumm", app.desk.zoom == 1.0 and not audio.muted)
	await key(KEY_3)
	await wait(0.6)
	var sizes: Array = app.menu._sheet.find_children("*", "HBoxContainer", true, false)[0].get_children()
	await click(middle(sizes[-1]))
	await wait(0.3)
	expect("Einstellungen, Größe, sehr groß: %.1f" % app.desk.zoom, app.desk.zoom == 1.6 and root.content_scale_factor == 1.0 and app.menu.most < 1.6)
	await shot("sehr_gross")
	app.menu.zoom_set.emit(1.0)
	await key(KEY_ESCAPE)
	await wait(0.5)


## The mouse grips and turns, points a lamp, pulls closer and lifts two hands.
func _hand() -> void:
	var visuals: Node3D = app.visuals
	visuals.show_visual(visuals.ids.find("oszilloskop-baender"))
	await until(func() -> bool: return visuals._old == null, 6.0)
	await wait(0.5)
	var before: Basis = visuals._now.grab
	await drag(Vector2(400, 350), Vector2(800, 350), 20)
	var turned: float = (visuals._now.grab * before.inverse()).get_euler().y
	expect("Ziehen um 400 Punkte dreht um %.0f Grad" % rad_to_deg(turned), absf(turned) > 0.15)
	await wait(4.5)
	before = visuals._now.grab
	await drag(Vector2(800, 350), Vector2(400, 350), 20)
	var back: float = (visuals._now.grab * before.inverse()).get_euler().y
	expect("andersherum andersherum: %.0f Grad" % rad_to_deg(back), back * turned < 0.0)
	await until(func() -> bool: return app.desk._shown == 0.0, 6.0)
	await mouse(Vector2(500, 300))
	await until(func() -> bool: return app.desk._shown == 0.0, 6.0)
	await mouse(Vector2(500, 300), MOUSE_BUTTON_LEFT, true)
	for i in 20:
		await mouse(Vector2(500 + i * 8, 300))
	expect("wer greift, holt das Pult nicht zurück", app.desk._shown == 0.0)
	await mouse(Vector2(660, 300), MOUSE_BUTTON_LEFT, false)
	await mouse(Vector2(700, 300), MOUSE_BUTTON_RIGHT, true)
	await wait(0.8)
	expect("rechte Taste macht Licht", visuals.lamps[1].w > 0.5)
	await mouse(Vector2(700, 300), MOUSE_BUTTON_RIGHT, false)
	var click_with_ctrl := InputEventMouseButton.new()  # what a Mac makes of the left button with Ctrl
	click_with_ctrl.button_index = MOUSE_BUTTON_RIGHT
	click_with_ctrl.ctrl_pressed = true
	click_with_ctrl.pressed = true
	click_with_ctrl.position = Vector2(700, 300)
	Input.parse_input_event(click_with_ctrl)
	await frames(2)
	expect("mit Strg sieht sie sich um", app.mouse._look and not app.mouse.trigger)
	await mouse(Vector2(700, 300), MOUSE_BUTTON_RIGHT, false)
	var near: float = visuals._now.pull
	await roll(Vector2(700, 300), MOUSE_BUTTON_WHEEL_UP, 3)
	await wait(0.8)
	expect("Mausrad holt näher: %.2f m" % (visuals._now.pull - near), visuals._now.pull - near > 0.1)
	await press(KEY_SHIFT)
	await mouse(Vector2(900, 300))
	await mouse(Vector2(905, 300))
	expect("Umschalt hebt beide Hände", app.mouse.live(0) and app.mouse.live(1))
	var apart: float = app.hands[0].global_position.distance_to(app.hands[1].global_position)
	await mouse(Vector2(1200, 300))
	await frames(3)
	expect("weiter außen, weiter auseinander: %.2f auf %.2f m" % [apart, app.hands[0].global_position.distance_to(app.hands[1].global_position)],
		app.hands[0].global_position.distance_to(app.hands[1].global_position) > apart + 0.1)
	await press(KEY_SHIFT, false)
	await frames(2)
	expect("losgelassen ist es wieder eine", not app.mouse.live(0))


func _catalogue() -> void:
	await key(KEY_2)
	await wait(0.8)
	app.menu.show_page(1)
	await wait(0.8)
	var gallery: Node
	for c in app.desk.find_children("*", "Control", true, false):
		if c.get_script() == load("res://scripts/gallery.gd"):
			gallery = c
	var n: int = gallery._all.find_custom(func(m: Dictionary) -> bool: return m.id == "tunnel") + gallery._first
	for page in n / gallery.PAGE - gallery._page:
		await click(middle(gallery._pages[1]))
		await wait(0.3)
	await click(middle(gallery._cards[n % gallery.PAGE]))
	await wait(0.5)
	var visuals: Node3D = app.visuals
	expect("Klick im Katalog zeigt das Modul sofort, das Blatt bleibt", visuals.ids[visuals.shown()] == "tunnel" and app.menu.section == 1)
	await until(func() -> bool: return visuals._next < 0 and visuals._old == null, 12.0)
	await shot("katalog")
	await key(KEY_ESCAPE)
	await wait(0.6)


## A module of somebody else's: dropped, asked about, let in, broken, mended, removed.
func _workshop() -> void:
	var menu: Node = app.menu
	var shop: Node = app.visuals.modules.workshop
	var music := OS.get_environment("MUSIC")
	load("res://scripts/workshop.gd").wastebasket = func(path: String) -> Error: return DirAccess.rename_absolute(path, music + "/weg-%d" % Time.get_ticks_usec())
	root.files_dropped.emit(PackedStringArray([music + "/kaputt.zip"]))
	await wait(0.8)
	expect("Kein Modul: %s" % shop.word, "kein Modul" in shop.word)
	await shot("module_leer")
	root.files_dropped.emit(PackedStringArray([music + "/wolke.zip"]))
	await wait(0.8)
	expect("Es fragt erst", shop.offered.size() == 1 and shop.entries.is_empty() and menu.section == 1)
	await shot("module_frage")
	shop.accept()
	expect("Eingespielt und zu sehen", await until(func() -> bool: return app.visuals.ids[app.visuals.shown()] == "wolke" and app.visuals._old == null and app.visuals._next < 0, 25.0))
	await shot("module_laeuft")
	var code := music + "/module/wolke/main.gd"
	var good := FileAccess.get_file_as_string(code)
	FileAccess.open(code, FileAccess.WRITE).store_string(good.replace("func step(", "func step(:"))
	expect("Kaputt steht es da: %s" % [shop.entries], await until(func() -> bool: return shop.entries[0].trouble != "", 10.0))
	await wait(0.4)
	await shot("module_kaputt")
	FileAccess.open(code, FileAccess.WRITE).store_string(good)
	await until(func() -> bool: return shop.entries[0].trouble == "", 10.0)
	menu.show_page(1)
	await wait(0.8)
	await shot("module_katalog")
	menu.module_pictured.emit("wolke")
	expect("Ein Bild davon", await until(func() -> bool: return FileAccess.file_exists(music + "/module/wolke/preview.png"), 10.0))
	menu.module_removed.emit("wolke")
	expect("Und wieder weg", await until(func() -> bool: return shop.entries.is_empty() and "wolke" not in app.visuals.ids, 8.0))
	await key(KEY_ESCAPE)
	await wait(0.6)


## Without ffmpeg it says why there is neither radio nor Audius.
func _lacking() -> void:
	OS.set_environment("KR_QUEST", "1")
	app.menu.choose(0)
	await wait(1.0)
	var said: Array = app.desk.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return "ffmpeg" in l.text and l.is_visible_in_tree())
	expect("Ohne ffmpeg steht da, was fehlt: %s" % [said.map(func(l: Label) -> String: return l.text)], said.size() == 1)
	await shot("ohne_ffmpeg")
	OS.unset_environment("KR_QUEST")
	await key(KEY_ESCAPE)
	await wait(0.6)


## What is found in folders and lists, and what is said about the rest.
func _hauls() -> void:
	var music := OS.get_environment("MUSIC")
	var find := func(what: Array) -> Array:
		var haul: RefCounted = load("res://scripts/haul.gd").new()
		haul.gather(PackedStringArray(what.map(func(p: String) -> String: return music + p)))
		var short := func(p: String) -> String: return p.get_file()
		return [haul.found.map(short), haul.odd.map(short), haul.lost]
	var found: Array = find.call(["/Sammlung"])
	expect("Sammlung, tief, mit Kreisen: %s" % [found], found == [["Grün & Co.mp3", "ganz unten.ogg", "2.flac", "3 ohne Namen.m4a", "kaputt.mp3"], ["alt.wma"], 0])
	found = find.call(["/Listen/von früher.m3u"])
	expect("Alte Liste aus Windows: %s" % [found], found == [["Grün & Co.mp3", "set.mp3"], ["live.mp3"], 1])
	found = find.call(["/Listen/neu.m3u8", "/zettel.txt"])
	expect("Neue Liste, dazu ein Zettel: %s" % [found], found == [["2.flac", "Grün & Co.mp3", "set.mp3"], ["alt.wma", "zettel.txt"], 0])
	expect("Ein Ordner nur mit Listen: %s" % [find.call(["/Listen"])], find.call(["/Listen"]) == [["2.flac", "Grün & Co.mp3", "set.mp3"], ["alt.wma", "live.mp3"], 1])


## Files of one's own: dropped, listed, played, taken out, and there again after a restart.
func _files() -> void:
	var own: Node = app.own
	var menu: Node = app.menu
	var music := OS.get_environment("MUSIC")
	var lost := music + "/Ordner/3 ohne Namen.m4a"
	DirAccess.rename_absolute(lost + ".weg", lost)  # should this be the second try
	own.note = music + "/liste.json"
	own.clear()
	audio.deck.refused.clear()
	app.radio.leave()
	app.audius.leave()
	audio.play_net(OS.get_environment("KR_SONG"), 60.0)
	if menu.section != 0:
		await key(KEY_1)
	await wait(0.6)
	if not menu._folds[2].open:
		menu._swing(menu._folds[2])
	await wait(0.8)
	var shelf: Node = menu._folds[2].inside.get_child(0)
	expect("Eigene Musik liegt neben Radio und Audius, noch leer: %s" % shelf.table._instead(), menu._folds.size() == 3 and "ins Fenster" in shelf.table._instead())
	await shot("eigene_leer")
	root.files_dropped.emit(PackedStringArray([music + "/zettel.txt", music + "/Ordner", music + "/1 eins.mp3"]))
	await until(func() -> bool: return audio.own.size() == 4, 3.0)
	expect("Abgelegt: %s" % own.word.c_escape(), own.word == "4 Stücke hinzugefügt\nnicht abspielbar: zettel.txt")
	await until(func() -> bool: return "3" in own.word, 3.0)
	expect("Einmal gelesen: %s" % own.word.c_escape(), own.word == "3 Stücke hinzugefügt\n2 nicht abspielbar" and app.desk._card._lines == ["3 Stücke hinzugefügt, 2 nicht abspielbar"])
	await until(func() -> bool: return menu.playing and audio.energy > 0.05 and "Die Probe" in menu.heard(), 6.0)
	expect("Es lief etwas anderes, also spielt das erste sofort: %s, %.0f s lang" % [menu.heard(), audio.length()], menu.heard() == "Die Probe  ·  Über den Dächern" and absf(audio.length() - 30.0) < 1.0)
	var about := func() -> Array: return audio.own.map(func(p: String) -> String: return "%s|%s|%.0f|%s" % [own.about(p).title, own.about(p).artist, own.about(p).seconds, own.about(p).trouble])
	var right := ["Über den Dächern|Die Probe|30|", "Zweites Stück|Björk & Söhne|45|", "3 ohne Namen||40|", "kaputt||0|Nicht abspielbar"]
	await until(func() -> bool: return about.call() == right, 8.0)
	expect("Namen und Längen: %s" % [about.call()], about.call() == right)
	await shot("eigene")
	await _find_own(shelf)
	var line := func(i: int, part: int) -> Vector2: return middle(shelf.table._lines[shelf.table._shows.find(i)].get_child(part))
	await click(line.call(1, 0))
	expect("Klick spielt das zweite", await until(func() -> bool: return "Zweites" in menu.title and menu.playing and not audio.seeking(), 4.0) and audio.own_current == 1)
	await wait(0.5)
	await key(KEY_RIGHT, KEY_MASK_SHIFT)
	expect("Umschalt Rechts springt: %.1f s" % audio.where(), await until(func() -> bool: return audio.where() > 10.0 and not audio.seeking(), 4.0))
	await key(KEY_N)
	await until(func() -> bool: return not audio.seeking(), 4.0)
	expect("N: das nächste ohne Namen heißt wie die Datei: %s" % menu.title, menu.title == "3 ohne Namen")
	await key(KEY_N)
	await until(func() -> bool: return audio.own_current == 0 and not audio.seeking(), 5.0)
	expect("N: %s, danach das erste" % own.word, audio.own_current == 0 and own.word == "Nicht abspielbar: kaputt")
	await key(KEY_P)
	await until(func() -> bool: return audio.own_current == 2 and not audio.seeking(), 5.0)
	expect("P: zurück, am kaputten vorbei", audio.own_current == 2 and audio.energy > 0.05)
	own.tell("")
	await click(line.call(0, 1))
	await wait(0.3)
	expect("Eins davor entfernt, die Musik läuft weiter", audio.own.size() == 3 and audio.own_current == 1 and menu.title == "3 ohne Namen" and menu.playing)
	await click(line.call(1, 1))
	await until(func() -> bool: return menu.title == "Zweites Stück" and not audio.seeking(), 5.0)
	expect("Das laufende entfernt, das nächste, das geht, folgt: %s" % menu.title, menu.title == "Zweites Stück" and audio.own.size() == 2 and own.word == "")
	# The next start. What is gone meanwhile is shown and passed over.
	app.desk._make_files()  # as if chosen in the system's dialog, which nobody here can click
	app.desk._files.files_selected.emit(PackedStringArray([lost, music + "/set.mp3"]))
	await until(func() -> bool: return audio.own.size() == 4, 3.0)
	expect("Aus dem Dateidialog kommen zwei dazu, das Lied läuft weiter: %s" % own.word, audio.own.slice(2) == [lost, music + "/set.mp3"] and own.word == "2 Stücke hinzugefügt")
	await wait(0.7)
	expect("auch danach noch", menu.title == "Zweites Stück" and audio.own_current == 0 and not audio.seeking() and audio.sounding())
	own.tell("")
	root.files_dropped.emit(PackedStringArray([lost]))
	await until(func() -> bool: return own.word != "", 3.0)
	expect("Nochmal dasselbe: %s" % own.word, audio.own.size() == 4 and own.word == "Schon in der Liste")
	audio.toggle()
	root.files_dropped.emit(PackedStringArray([lost]))
	expect("In der Pause spielt es", await until(func() -> bool: return audio.own[audio.own_current] == lost and audio.sounding(), 3.0))
	app.jukebox.pick({"own": 3})
	await until(func() -> bool: return audio.length() > 1300.0 and not audio.seeking(), 5.0)
	audio.seek(700.0)
	await until(func() -> bool: return not audio.seeking() and audio.where() > 700.5, 6.0)
	var cfg := ConfigFile.new()
	app.last.note(app.radio, app.audius, "tunnel", 100.0)
	app.last.write(cfg)
	DirAccess.rename_absolute(lost, lost + ".weg")
	audio.deck.close()
	audio.own.clear()
	audio._own = -1
	own.read(app._cfg)
	own._known.clear()
	app.last.read(cfg)
	expect("Neustart: %d Stücke, gespeichert sind nur Pfade" % audio.own.size(), audio.own.size() == 4 and JSON.parse_string(FileAccess.get_file_as_string(own.note)) == Array(audio.own))
	app.jukebox.begin()
	expect("Es geht weiter bei %.0f s im Set" % audio.where(), await until(func() -> bool: return audio.net.has_begun() and menu.title == "Langes Set", 6.0) and absf(audio.where() - 700.0) < 4.0)
	await until(func() -> bool: return "fehlt" in about.call()[2], 4.0)
	await wait(0.3)
	await shot("eigene_fehlt")
	expect("Was fehlt, steht da: %s" % [about.call()[2]], about.call()[2] == "3 ohne Namen||0|Datei fehlt")
	own.tell("")
	await click(line.call(2, 0))
	await until(func() -> bool: return audio.own_current != 2 and not audio.seeking(), 4.0)
	expect("und wird übergangen, ohne ein Wort: %s" % menu.title, audio.own_current == 3 and own.word == "")
	await click(middle(shelf._clear))
	await wait(0.3)
	expect("Alles leeren fragt erst", audio.own.size() == 4 and shelf._sure > 0.0)
	await click(middle(shelf._clear))
	await wait(0.3)
	expect("Dann ist die Liste leer, das Stück spielt aus", audio.own.is_empty() and audio.sounding() and JSON.parse_string(FileAccess.get_file_as_string(own.note)) == [])
	own.note = ""
	await key(KEY_ESCAPE)
	await wait(0.5)


## Searching and sorting the four files, while the first one is playing.
func _find_own(shelf: Node) -> void:
	var own: Node = app.own
	var names := func() -> Array: return own.list.map(func(p: String) -> String: return p.get_file().left(1))
	await key(KEY_F, KEY_MASK_CTRL)
	expect("Strg F sucht in der eigenen Liste", await until(func() -> bool: return shelf.field.has_focus(), 3.0))
	var found := {}
	for what: String in ["dachern", "daechern", "söhne", "zweites nacht", "namen", "flac", "xqz"]:
		await write(what)
		found[what] = names.call()
		await frames(2)
		if what == "daechern":
			await shot("eigene_suche")
		if what != "xqz":
			shelf.field.select_all()
	expect("Gefunden: %s" % found, found == {"dachern": ["1"], "daechern": ["1"], "söhne": ["2"], "zweites nacht": ["2"], "namen": ["3"], "flac": ["2"], "xqz": []})
	await key(KEY_ENTER)
	await until(func() -> bool: return app.audius.list.size() == 24, 3.0)
	expect("Nichts dabei: Die Eingabetaste sucht es bei Audius: %s" % app.audius.words, app.audius.words == "xqz" and app.menu._folds[1].open and app.audius.shelf == -1)
	await wait(0.4)
	app.menu.open_shelf(shelf.get_script())
	shelf.field.clear()
	own.sought = ""
	await wait(0.4)
	var heads: Array = shelf._head.get_children()
	var sorted := []
	for i: int in [2, 2, 2, 0, 1, 3]:
		await click(middle(heads[i], 0.9 if i == 3 else 0.25 if i != 0 else 0.5))
		await wait(0.1)
		sorted.append("".join(names.call()))
		if sorted.size() == 1:
			await shot("eigene_album")
	expect("Nach Album auf, ab, wie vorher, Titel, Künstler, Länge: %s" % [sorted], sorted == ["213k", "123k", "123k", "3k12", "213k", "132k"])
	expect("Gespielt wird in dieser Reihenfolge", audio.own.find(audio.own_line.step(audio.own[0], 1, func(_p: String) -> bool: return true)) == 2 and audio.own[0].ends_with("1 eins.mp3"))
	own.sort_by("seconds")
	own.sort_by("seconds")
	await _mix_own(shelf)
	await _announce_own()


var read_after := -1  # milliseconds until title and artist were known


## Over the bare visual a new track is announced by its real names, and by that of the file only if
## those take too long.
func _announce_own() -> void:
	var desk: Node = app.desk
	var told := func(i: int) -> Array:
		desk._card._left = 0.0
		desk._sent = true
		await until(func() -> bool: return desk._shown == 0.0 and desk._card.modulate.a == 0.0, 3.0)
		app.own._known.clear()
		audio.play_own(i)
		var seen := []
		var end := Time.get_ticks_msec() + 2500
		read_after = -1
		while Time.get_ticks_msec() < end:
			if desk._card.busy() and (seen.is_empty() or seen[-1] != desk._card._lines[0]):
				seen.append(desk._card._lines[0])
			if read_after < 0 and app.own._is_read(audio.own[i]):
				read_after = Time.get_ticks_msec() - end + 2500
			if seen.size() == 1:
				app.own.process_mode = Node.PROCESS_MODE_INHERIT
			await process_frame
		return seen
	var quick: Array = await told.call(1)
	await shot("eigene_karte")
	# On a busy computer reading takes longer than the card waits.
	expect("Die Karte zeigt gleich den Titel: %s, gelesen nach %d ms" % [quick, read_after], quick == ["Zweites Stück"] or read_after > 900 and quick == ["2", "Zweites Stück"])
	app.own.process_mode = Node.PROCESS_MODE_DISABLED
	var slow: Array = await told.call(0)
	expect("Dauert das Lesen zu lange, erst die Datei, dann der Titel: %s, gelesen nach %d ms" % [slow, read_after], slow == ["1 eins", "Über den Dächern"])
	desk._stir()
	await wait(0.4)


## Mixed and repeated by click, and kept for the next start.
func _mix_own(shelf: Node) -> void:
	var own: Node = app.own
	var keys: Array = shelf.field.get_parent().get_children()
	await click(middle(keys[1]))
	for i in 2:
		await click(middle(keys[2]))
	await wait(0.4)
	await shot("eigene_zufall")
	expect("Zufällig an, Wiederholen aus", audio.own_line.mixed and audio.own_line.again == 0 and audio.own_line._mix[0] == audio.own[audio.own_current])
	audio.own_line.mix(false, "")
	audio.own_line.again = 1
	own.read(app._cfg)
	expect("Nach einem Neustart immer noch", audio.own_line.mixed and audio.own_line.again == 0 and audio.own_line._mix.size() == audio.own.size() and own.order == "")
	await click(middle(keys[1]))
	await click(middle(keys[2]))
	expect("und wieder wie vorher", not audio.own_line.mixed and audio.own_line.again == 1)


func _window() -> void:
	var full := func() -> bool: return root.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
	await key(KEY_F)
	expect("F füllt den Bildschirm", await until(full, 4.0))
	await wait(1.5)
	await key(KEY_ESCAPE)
	expect("Esc verlässt ihn und beendet nichts", await until(func() -> bool: return not full.call(), 4.0))
	await wait(1.5)
	await mouse(Vector2(600, 300))
	for double: bool in [false, true]:
		await mouse(Vector2(600, 300), MOUSE_BUTTON_LEFT, true, double)
		await mouse(Vector2(600, 300), MOUSE_BUTTON_LEFT, false)
	expect("Doppelklick auch", await until(full, 4.0))
	await wait(1.5)
	await key(KEY_F11)
	expect("F11 zurück", await until(func() -> bool: return not full.call(), 4.0))
	await wait(1.5)
	var kept := {}
	app.desk.kept.connect(func(what: String, v: Variant) -> void: kept[what] = v)
	var size := Vector2i(1100, 760) if root.size.x != 1100 else Vector2i(1120, 770)  # another one at the next try, too
	audio.volume = 0.8 if audio.volume != 0.8 else 0.7
	root.size = size
	await wait(3.5)
	expect("gemerkt: Lautstärke %s, Fenster %s" % [kept.get("laut"), kept.get("rahmen")], kept.get("laut") == audio.volume and kept.get("rahmen", Rect2i()).size == size)
	audio.volume = 1.0
	audio.play_net(OS.get_environment("KR_SONG"), 60.0)
	await until(func() -> bool: return audio.where() > 0.5, 15.0)
	root.mode = Window.MODE_MINIMIZED
	await wait(3.0)
	var at: float = audio.where()
	var asleep := not RenderingServer.render_loop_enabled
	await wait(1.0)
	expect("minimiert: nichts wird gezeichnet, die Musik läuft weiter (%.1f auf %.1f s)" % [at, audio.where()], asleep and audio.where() > at + 0.5)
	root.mode = Window.MODE_WINDOWED
	await wait(2.0)
	expect("wieder da: es wird gezeichnet", RenderingServer.render_loop_enabled)


## Nothing sticks out of the window or lies on something else, and nothing is too small to read.
func _sizes() -> void:
	for size: Vector2i in [Vector2i(860, 560), Vector2i(1280, 800), Vector2i(1280, 802), Vector2i(1920, 1080), Vector2i(2560, 1440)]:
		app.menu.zoom_set.emit(1.6 if size.y == 802 else 1.0)  # once as large as it gets
		root.size = size
		await wait(1.0)
		var scale: float = root.content_scale_factor
		var room := Rect2(Vector2.ZERO, Vector2(root.size) / scale).grow(1.0)
		var faults: PackedStringArray = []
		if root.size != size:
			faults.append("Fenster ist %s" % root.size)
		if 22.0 * scale < 15.0:
			faults.append("Schrift %.1f" % (22.0 * scale))
		await mouse(Vector2(size) * 0.3)
		await wait(0.4)
		var bar: Control = app.desk.bar
		var line: Control = bar.get_child(0)
		var right := 0.0
		for part: Control in line.get_children().filter(func(c: Control) -> bool: return c.visible):
			if part.position.x < right - 0.5:
				faults.append("Pult überlappt bei %.0f" % part.position.x)
			right = part.position.x + part.size.x
		if not room.encloses(bar.get_global_rect()) or right > line.size.x + 0.5:
			faults.append("Pult ragt hinaus")
		var names: Control = bar._title.get_parent()
		if bar._title.size.x < 280.0 or bar._seen.size.x < 200.0 or bar._title.position.x + bar._title.size.x > names.size.x or bar._seen.position.x + bar._seen.size.x > names.size.x:
			faults.append("Titel %.0f und Visual %.0f von %.0f" % [bar._title.size.x, bar._seen.size.x, names.size.x])
		var side := Rect2(Vector2.ZERO, bar._side.size).grow(0.5)
		var time := Rect2(bar._time.position, bar._time.size)
		var loud := Rect2(bar._loud.position, bar._loud.size)
		if not side.encloses(time) or not side.encloses(loud) or time.intersects(loud) or time.size.x < 176.0 or loud.size.x < 196.0:
			faults.append("Zeit und Lautstärke: %s, %s" % [time, loud])
		for tab in 3:
			if app.menu.section != tab:
				await key([KEY_1, KEY_2, KEY_3][tab])
			await wait(0.7)
			if tab == 0:
				await key(KEY_F, KEY_MASK_CTRL)
				await wait(1.0)
			var leaf: Control = app.menu.leaf
			var here := Rect2(leaf.position, leaf.size * leaf.scale)
			if not room.encloses(here) or here.end.y > bar.position.y:
				faults.append("Blatt %d ragt hinaus: %s" % [tab, here])
			if leaf.scale.x < 0.99:
				faults.append("Blatt %d auf %.2f verkleinert" % [tab, leaf.scale.x])
			await shot("%d_%d%s" % [size.x, tab, "_gross" if size.y == 802 else ""])
			if tab == 0:
				var shelf: Control = leaf.find_children("*", "AudiusShelf", true, false)[0]
				shelf.turn(shelf.FILTER)
				await wait(0.3)
				var needed: float = shelf._body.get_child(0).get_combined_minimum_size().y
				if needed > shelf._body.size.y or not is_equal_approx(leaf.size.y * leaf.scale.y, here.size.y):
					faults.append("Filter brauchen %.0f von %.0f, Blatt %.0f statt %.0f" % [needed, shelf._body.size.y, leaf.size.y * leaf.scale.y, here.size.y])
				await shot("%d_filter" % size.x)
				shelf.turn(shelf.LIST)
				await wait(0.1)
			var writing := root.gui_get_focus_owner()
			if writing:
				writing.release_focus()
		await key(KEY_ESCAPE)
		await wait(0.5)
		expect("%d x %d: %s" % [size.x, size.y, "passt" if faults.is_empty() else ", ".join(faults)], faults.is_empty())


## Two pictures next to each other: bar, leaf and pointer in both, and the mouse as if there were one.
func _twin() -> void:
	root.size = Vector2i(1280, 720)
	await wait(0.5)
	await key(KEY_B)
	await until(func() -> bool: return app.twin != null and app.desk.twin == app.twin, 2.0)
	await wait(0.3)
	var twin: Node = app.twin
	expect("B teilt das Bild, jedes Auge bekommt 16:9", twin != null and app.desk.get_viewport() == twin.stage and twin.eyes[0].size == Vector2i(1280, 720) and root.disable_3d)
	var apart: float = twin.eyes[0].get_child(0).global_position.distance_to(twin.eyes[1].get_child(0).global_position)
	expect("Augen %.0f mm auseinander" % (apart * 1000.0), absf(apart - 0.064) < 0.001)
	# The tab lies at this place of the picture, and there the pointer goes, wherever the mouse came in.
	var tab: Control = app.desk.bar.get_child(0).get_child(-2)
	var there := tab.get_global_rect().get_center() / Vector2(twin.stage.size_2d_override) * Vector2(root.size)
	await click(there)
	expect("Klick auf Einstellungen öffnet sie", await until(func() -> bool: return app.menu.section == 2, 1.0))
	await wait(0.5)
	await shot("zwei_bilder")
	await key(KEY_ESCAPE)
	await wait(0.4)
	var before: Basis = app.visuals.global_basis
	await key(KEY_F, KEY_MASK_CTRL)
	await wait(0.6)
	await write("abc")
	expect("Tippen geht auch dort", app.desk.get_viewport().gui_get_focus_owner() is LineEdit)
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	await mouse(Vector2(-3, 300))
	for i in 12:
		await mouse(Vector2(1270, 300) if i % 2 else Vector2(10, 300))
	expect("Der Zeiger kommt an beide Ränder: %d" % twin._at.x, twin._at.x > 1200)
	# On a screen of 16:10 the picture is wider than the window seen by the system's pointer.
	root.size = Vector2i(1280, 800)
	await wait(0.4)
	await mouse(Vector2(-3, 300))
	await mouse(Vector2(2, 2))
	await mouse(Vector2(1278, 798))
	expect("Auch bei 16:10: %s von %s" % [twin._at, twin.picture()], twin._at.x > twin.picture().x - 8 and twin._at.y > twin.picture().y - 8)
	# Two fingers on the trackpad, with the pointer over the list.
	audio.clear_own()
	app.audius.play(0)
	await key(KEY_M)
	app.menu.open_shelf(load("res://scripts/audius_shelf.gd"))
	await wait(0.6)
	var list: ScrollContainer = app.desk.find_children("*", "ScrollContainer", true, false).filter(func(c: ScrollContainer) -> bool: return c.is_visible_in_tree() and c.get_v_scroll_bar().max_value > c.size.y)[0]
	var over := list.get_global_rect().get_center() / Vector2(twin.stage.size_2d_override) * Vector2(root.size)
	await mouse(Vector2(-3, 300))
	await mouse(over)
	for i in 10:
		var pan := InputEventPanGesture.new()
		pan.position = over
		pan.delta = Vector2(0, 1)
		Input.parse_input_event(pan)
		await process_frame
	expect("Zwei Finger rollen die Liste: %d" % list.scroll_vertical, list.scroll_vertical > 5)
	list.scroll_vertical = 0
	app.menu.fold_up()
	await key(KEY_B)
	await until(func() -> bool: return app.twin == null, 2.0)
	await wait(0.3)
	expect("Noch einmal B, und es ist wieder ein Bild", app.twin == null and app.desk.get_viewport() == root and not root.disable_3d and before.is_finite())
	# This computer has no such screen. If the two pictures were on one, they go when it does.
	app._show_twin(true)
	app._cfg.set_value("fenster", "zwei_bilder", true)
	await wait(1.3)
	expect("Zwei Bilder auf einem gewöhnlichen Bildschirm bleiben", app.twin != null)
	app._cfg.set_value("fenster", "auf_brille", true)
	expect("Ohne die Brille, auf der sie waren, ist es eins", await until(func() -> bool: return app.twin == null, 2.0))
	app._cfg.set_value("fenster", "zwei_bilder", false)
	app._cfg.set_value("fenster", "auf_brille", false)


func _thrift() -> void:
	var t: RefCounted = load("res://scripts/thrift.gd").new()
	var said := []
	var feed := func(gpu: float, frame: float, seconds: float) -> void:
		for i in int(seconds / 0.7):
			t.weigh("a", gpu, frame, 0.7, 1000.0 / 60.0)
		said.append(t.scale("a"))
	feed.call(12.0, 40.0, 10.0)  # something else is slow
	feed.call(30.0, 33.0, 2.8)
	feed.call(14.0, 16.7, 100.0)  # that will do
	feed.call(6.0, 16.7, 40.0)
	expect("Gröber nur, wenn die Grafikkarte bremst, feiner erst nach einer Weile: %s, andere Visuals: %.1f" % [said, t.scale("b")],
		said == [1.0, 0.85, 0.85, 1.0] and t.scale("b") == 1.0)
