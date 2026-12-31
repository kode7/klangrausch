class_name Desk
extends CanvasLayer
## Klangrausch in a window: the visual fills it, the bar lies along the lower edge and the leaf of
## the menu above it. Both leave when the mouse rests, and the pointer with them. Keys, full screen
## and what is remembered of the window live here too. The mouse as a hand: mouse_hand.gd.

signal travelled(by: int)  # to another visual
signal twin_asked(on: bool)  # a picture for each eye
signal kept(key: String, value: Variant)  # to be there again at the next start
signal put_away(on: bool)  # the window is minimised or covered: nobody sees anything
signal brought(paths: PackedStringArray)  # files or folders, dropped or chosen

const REST := 3.0  # seconds without the mouse until the bar leaves
const LEAST := Vector2(1228, 800)  # what bar and leaf need, in pixels of the menu
const DENSE := 0.7  # the menu is drawn for the headset, on a screen it may be smaller
const DENSE_TWIN := 0.9  # but not that small in display glasses
const GAP := 24.0
const ABOVE := 296.0  # what stands above a table on the leaf
const WIDE := 1680.0  # from here on the leaf lies to the left and leaves the visual free
const HINTS := {"grab": "Ziehen: greifen", "light": "Rechte Taste: Licht", "near": "Mausrad: näher", "full": "Doppelklick: Vollbild"}
const ZOOM := Vector2(0.8, 1.6)
const LOUD := 0.1  # at least, at the start: nobody should think the app is broken
const HINT_TIME := 25.0  # seconds, each time the app starts

var menu: Menu
var mouse := MouseHand.new()
var bar: DeskBar
var zoom := 1.0
var asks := false  # something else waits for a click, so the pointer stays
var away := false  # minimised or covered
var twin: SideBySide  # while there is a picture for each eye
var _root := Control.new()
var _back := ColorRect.new()  # the glass of the bar
var _card := Card.new()
var _hint := Card.new()
var _credit := Card.new()
var _can: Array = []  # the hints already followed
var _hinted := 0.0
var _shown := 1.0  # the bar: 0 gone, 1 there
var _idle := 0.0
var _stays := false  # M holds it
var _sent := false  # M sent it away
var _pointer := Vector2(-1, -1)  # outside
var _heard := ""
var _wondering := 0.0  # seconds since something else is heard, whose names are not known yet
var _guessed := false  # the card shows the name of a file for want of a better one
var _level := -1
var _before := Window.MODE_WINDOWED
var _frame := Rect2i()  # the window while it does not fill the screen
var _choosing := false  # files, in the dialog
var _let_go := false  # Esc gave the mouse back to the system
var _told_mouse := false
var _noted := {}  # what has been kept
var _settled := {}  # what it was a moment ago
var _clock := 0.0
var _files: FileDialog


## `saved` is what was kept the last time.
func open(m: Menu, saved: Dictionary) -> void:
	menu = m
	_noted = saved.duplicate()
	_zoom_to(saved.get("zoom", 1.0), true)
	_frame = saved.get("rahmen", Rect2i())
	Audio.volume = clampf(saved.get("laut", 1.0), LOUD, 1.0)
	_can.assign(saved.get("gekonnt", []))
	_place_window(saved)
	if Rect2i(get_window().position, get_window().size).has_point(DisplayServer.mouse_get_position()):
		_pointer = Vector2.ZERO
	_fit()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.material = ShaderMaterial.new()
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar = DeskBar.new(menu)
	for c: Control in [_card, _credit, _hint, menu.leaf, _back, bar]:
		_root.add_child(c)
	bar.travelled.connect(travelled.emit)
	bar.full_pressed.connect(turn_full)
	_hint.side = 0.5
	_credit.side = 1.0
	_credit.plain = true
	add_child(mouse)
	visibility_changed.connect(func() -> void: mouse.process_mode = Node.PROCESS_MODE_INHERIT if visible else Node.PROCESS_MODE_DISABLED)
	mouse.clicked.connect(menu.fold_up)
	mouse.double_clicked.connect(turn_full)
	mouse.did.connect(_did)
	get_window().files_dropped.connect(brought.emit)
	menu.files_wanted.connect(open_files)
	menu.package_wanted.connect(open_package)
	menu.zoom_set.connect(_zoom_to.bind(true))


func _process(delta: float) -> void:
	if away == (DisplayServer.window_can_draw() or DisplayServer.get_name() == "headless"):
		away = not away
		put_away.emit(away)
	_fit()
	_show_pointer(asks or (visible and _shown > 0.0))
	if not visible:  # during the opening
		return
	var room := _root.size
	_idle += delta
	var needed := _stays or menu.section >= 0 or not menu.playing or bar.get_global_rect().has_point(_pointer)
	var goal := 0.0 if _sent else 1.0 if needed or _idle < REST else 0.0
	_shown = move_toward(_shown, goal, delta / (0.18 if goal > 0.0 else 0.4))
	var eased := smoothstep(0.0, 1.0, _shown)
	bar.size = Vector2(room.x, DeskBar.TALL)
	bar.position = Vector2(0, room.y - DeskBar.TALL * eased)
	bar.visible = _shown > 0.0
	_back.visible = bar.visible
	_back.position = bar.position - Vector2(0, PaneFlat.MARGIN)
	_back.size = bar.size + Vector2(0, PaneFlat.MARGIN)
	(_back.material as ShaderMaterial).set_shader_parameter("px", _back.size)
	_place_leaf(room)
	_tell(room, room.y - DeskBar.TALL * eased, delta)
	_remember(delta)
	if menu.level != _level:
		_level = menu.level
		var glass := PaneFlat.glass(_level > 0)
		(_back.material as ShaderMaterial).shader = glass
		(_back.material as ShaderMaterial).set_shader_parameter("bar", true)
		menu.leaf.dress(glass)


func _place_leaf(room: Vector2) -> void:
	var free := room.x - Menu.W
	menu.body = floorf(clampf(room.y - DeskBar.TALL - GAP * 2.0 - ABOVE, 240.0, 900.0))
	menu.leaf.place(Vector2(GAP if room.x >= WIDE else free * 0.5, room.y - DeskBar.TALL - GAP + 20.0 * (1.0 - menu.leaf.fade)),
		room.y - DeskBar.TALL - GAP * 2.0)


## Glasses are a screen of their own. A mouse that slips out of it is lost to whoever wears them, so it
## is held while they fill the picture: until Esc, or until another program comes to the front.
func _holds_mouse() -> bool:
	return twin != null and _full() and not _let_go and not _choosing and get_window().has_focus() and DisplayServer.get_screen_count() > 1


## Hidden is hidden everywhere on a Mac. So never outside the window, or in the system's own dialog.
func _show_pointer(on: bool) -> void:
	var free := twin != null and (_let_go or not get_window().has_focus())
	var how := Input.MOUSE_MODE_VISIBLE if on and not twin or free or _choosing or _pointer.x < 0.0 else Input.MOUSE_MODE_HIDDEN
	if twin:
		twin.holds = _holds_mouse()
		twin.pointer.visible = on and not free
		if twin.holds:
			how = Input.MOUSE_MODE_CAPTURED
			if visible and not _told_mouse:
				_told_mouse = true
				_card.say(["Die Maus bleibt in der Brille, Esc gibt sie frei"], 5.0)
	var was := Input.mouse_mode
	if was != how:
		Input.mouse_mode = how
		if was == Input.MOUSE_MODE_CAPTURED and free:
			_hand_back_mouse()


## Onto the other screen, where it can be seen.
func _hand_back_mouse() -> void:
	for i in DisplayServer.get_screen_count():
		if i != get_window().current_screen:
			DisplayServer.warp_mouse(DisplayServer.screen_get_position(i) + DisplayServer.screen_get_size(i) / 2 - get_window().position)
			return


## The system's own dialog. It cannot offer files and folders at the same time.
func open_files(folder := false) -> void:
	if asks or _choosing:
		return
	var kinds := Audio.EXTENSIONS + (Audio.MORE if NetPlayer.program() != "" else []) + Haul.LISTS
	_choose("Ordner mit Musik öffnen" if folder else "Musik öffnen", kinds, "Musik", Audio.music_dir(), folder)


func open_package() -> void:
	if not asks and not _choosing:
		_choose("Modul öffnen", ["zip"], "Module", OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS))


func _choose(title: String, kinds: Array, name: String, at: String, folder := false) -> void:
	if _files == null:
		_make_files()
	if _files.filters.is_empty() or not _files.filters[0].ends_with(name):  # otherwise it stays where it was last
		_files.current_dir = at
	_files.title = title
	_files.file_mode = FileDialog.FILE_MODE_OPEN_DIR if folder else FileDialog.FILE_MODE_OPEN_FILES
	_files.clear_filters()
	_files.add_filter(", ".join(kinds.map(func(kind: String) -> String: return "*." + kind)), name)
	_choosing = true
	_files.popup_centered_ratio(0.7)


func _make_files() -> void:
	_files = FileDialog.new()
	_files.use_native_dialog = true
	_files.access = FileDialog.ACCESS_FILESYSTEM
	_files.canceled.connect(func() -> void: _choosing = false)
	_files.files_selected.connect(_chosen)
	_files.dir_selected.connect(func(path: String) -> void: _chosen([path]))
	add_child(_files)


func _chosen(paths: PackedStringArray) -> void:
	_choosing = false
	brought.emit(paths)


## A line over the visual. Where the leaf leaves no room beside it, the leaf has to say it.
func tell(what: String) -> void:
	_stir()
	_card.say([what.replace("\n", ", ")], 5.0)


## Whose work the visual builds on, see licence.gd: small, in the corner across from the title.
func credit(lines: PackedStringArray) -> void:
	_credit.say(Array(lines), Credit.STAYS if not lines.is_empty() else 0.0)


## When everything ends.
func leave(seconds: float) -> void:
	create_tween().tween_property(_root, "modulate:a", 0.0, seconds)


# --- What is said over the visual

## Of a file of one's own only its name is known so far.
func _vague() -> bool:
	return Audio.own_current >= 0 and menu.own != null and not menu.own.about(Audio.own[Audio.own_current]).read


## A new track is announced when the bar is not there to show it. Title and artist of a file have to
## be read first; if that takes longer than a second its name will do until then.
func _tell(room: Vector2, floor_y: float, delta: float) -> void:
	var vague := _vague()
	_wondering = _wondering + delta if vague else 0.0
	if menu.playing and menu.heard() != _heard and (not vague or _wondering > 1.0):
		_heard = menu.heard()
		if _shown < 0.5 and (not _card.busy() or _guessed):
			_card.say([menu.title, menu.over, menu.seen()], 5.0)
			_guessed = vague
	_card.position = Vector2(48.0 + (GAP + Menu.W if menu.leaf.visible and room.x >= WIDE else 0.0), floor_y - 40.0 - 40.0 * _hint.modulate.a)
	var left := HINTS.keys().filter(func(what: String) -> bool: return what not in _can)
	if _hinted < HINT_TIME and not left.is_empty() and menu.section < 0 and _shown == 1.0:
		_hinted += delta
		_hint.say(["      ".join(left.map(func(what: String) -> String: return HINTS[what]))], 0.1)
	_hint.position = Vector2(room.x * 0.5, floor_y - 34.0)
	_credit.position = Vector2(room.x - 48.0, floor_y - 40.0 - 40.0 * _hint.modulate.a)


func _did(what: String) -> void:
	if what not in _can:
		_can.append(what)


## Words over the visual, the lowest at its position. They come and go softly.
class Card:
	extends Control
	var side := 0.0  # 0 begins at its position, 0.5 has it in the middle, 1 ends there
	var plain := false  # no line is a title
	var _lines: Array = []
	var _left := 0.0

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		modulate.a = 0.0

	func say(lines: Array, seconds: float) -> void:
		_left = seconds
		lines = lines.filter(func(s: String) -> bool: return s != "")
		if lines != _lines:
			_lines = lines
			queue_redraw()

	func busy() -> bool:
		return _left > 0.0

	func _process(delta: float) -> void:
		_left -= delta
		modulate.a = move_toward(modulate.a, 1.0 if _left > 0.0 else 0.0, delta / (0.5 if _left > 0.0 else 1.2))
		visible = modulate.a > 0.0 or _left > 0.0

	func _draw() -> void:
		var look := Look.now
		var y := 0.0
		for i in range(_lines.size() - 1, -1, -1):
			var first := i == 0 and _lines.size() > 1 and not plain
			var points := 44 if first else 20 if plain else 26
			var font := look.title if first else look.text
			var at := Vector2(-look.wide(_lines[i], points, font) * side, y)
			draw_string_outline(font, at, _lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, points, 14, Color("0a0618", 0.8))
			if first:
				look.shine(self, at, _lines[i], points, look.lit, font)
			else:
				look.write(self, at, _lines[i], points, look.lit2 if i == 2 else look.dim if plain and i > 0 else look.ink, font)
			y -= points * 1.35


# --- Mouse and keys

func _input(e: InputEvent) -> void:
	if not visible:
		if e is InputEventMouseMotion:
			_pointer = e.position
		return
	if e is InputEventMouseMotion:
		if e.position.distance_to(_pointer) > 1.0 and not mouse.busy():  # who grabs the visual wants to see it
			_stir()
		_pointer = e.position
	elif e is InputEventMouseButton and e.pressed:
		_let_go = false
		var writing := get_viewport().gui_get_focus_owner()
		if writing and not writing.get_global_rect().has_point(e.position):
			writing.release_focus()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		_pointer = Vector2(-1, -1)
	elif what == NOTIFICATION_WM_MOUSE_ENTER:
		_pointer = Vector2.ZERO  # its place comes when it moves
	elif what == NOTIFICATION_EXIT_TREE:
		_settled = _state()
		_keep_now()


func _stir() -> void:
	_idle = 0.0
	_sent = false


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if not visible or not k.pressed or not _obey(k):
		return
	get_viewport().set_input_as_handled()


## True if the key means something.
func _obey(k: InputEventKey) -> bool:
	if k.ctrl_pressed or k.meta_pressed:
		return not k.echo and _obey_with_ctrl(k)
	match k.keycode:  # these two go on while they are held
		KEY_UP: bar.louder(DeskBar.STEP)
		KEY_DOWN: bar.louder(-DeskBar.STEP)
		_: return not k.echo and _obey_once(k)
	_stir()
	return true


func _obey_with_ctrl(k: InputEventKey) -> bool:
	match k.keycode:
		KEY_F: menu.search()
		KEY_O: open_files(k.shift_pressed)
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD: _zoom_to(zoom + 0.1)
		KEY_MINUS, KEY_KP_SUBTRACT: _zoom_to(zoom - 0.1)
		KEY_0, KEY_KP_0: _zoom_to(1.0)
		_: return false
	_stir()
	return true


func _obey_once(k: InputEventKey) -> bool:
	var stirs := true
	match k.keycode:
		KEY_SPACE, KEY_MEDIAPLAY: menu.play_pressed.emit()
		KEY_LEFT, KEY_RIGHT:
			var way := 1 if k.keycode == KEY_RIGHT else -1
			if k.shift_pressed:
				bar.seek(Audio.where() + 10.0 * way)
			else:
				travelled.emit(way)
		KEY_N, KEY_MEDIANEXT: menu.skipped.emit(1)
		KEY_P, KEY_MEDIAPREVIOUS: menu.skipped.emit(-1)
		KEY_0: Audio.muted = not Audio.muted
		KEY_1, KEY_2, KEY_3: menu.choose(k.keycode - KEY_1)
		KEY_H: menu.show_keys()
		KEY_A:
			menu.auto_set.emit(not menu.auto)
			_card.say(["Automatisch weiter: %s" % ("aus" if menu.auto else "an")], 2.0)
		KEY_HOME: mouse.look_ahead()
		KEY_B: twin_asked.emit(twin == null)
		KEY_F, KEY_F11:
			turn_full()
			stirs = false
		KEY_ESCAPE:
			if menu.section >= 0:
				menu.fold_up()
			elif twin and (twin.holds or _let_go):
				_let_go = not _let_go
				_card.say(["Maus frei, noch einmal Esc holt sie zurück" if _let_go else "Die Maus ist wieder hier"], 4.0)
			elif _full():
				turn_full()
			stirs = false
		KEY_M:
			_hold_or_send()
			return true
		_:
			if k.unicode != 47:  # the slash lies elsewhere on every keyboard
				return false
			menu.search()
	if stirs:
		_stir()
	return true


## Holds the bar, or sends it away until the mouse moves.
func _hold_or_send() -> void:
	_sent = _shown > 0.5
	_stays = not _sent
	if _sent:
		menu.fold_up()


# --- The window

## A picture for each eye from now on, or a single one again: then in `home`. Glasses that show
## both are another screen, twice as wide as others, and the window goes there by itself.
func wear(glasses: SideBySide, home: Node = null) -> void:
	twin = glasses
	_let_go = false
	reparent(twin.stage if twin else home, false)
	if twin and SideBySide.screen() >= 0:
		_fill(SideBySide.screen())


## A Mac takes its time to leave the full screen, and forgets what it is told meanwhile.
func _fill(screen: int) -> void:
	var w := get_window()
	if w.current_screen != screen:
		if _full():
			var was := w.size
			w.mode = _before
			var end := Time.get_ticks_msec() + 2000
			while w.size == was and Time.get_ticks_msec() < end:
				await get_tree().process_frame
			await get_tree().create_timer(0.5).timeout
			if twin == null:
				return
		w.current_screen = screen
	if not _full():
		turn_full()


func _full() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]


func turn_full() -> void:
	var w := get_window()
	if _full():
		w.mode = _before
	else:
		_before = w.mode
		w.mode = Window.MODE_FULLSCREEN
	_did("full")


func _zoom_to(to: float, quietly := false) -> void:
	zoom = clampf(snappedf(to, 0.1), ZOOM.x, ZOOM.y)
	menu.zoom = zoom
	if not quietly:
		_card.say(["Größe %d %%" % roundi(zoom * 100.0)], 1.5)


## How much finer than usual the screen is. KR_UI says it for tests.
func _density() -> float:
	if OS.has_environment("KR_UI"):
		return float(OS.get_environment("KR_UI"))
	var screen := get_window().current_screen
	if OS.get_name() == "Windows":  # there it is told as dots per inch
		return clampf(DisplayServer.screen_get_dpi(screen) / 96.0, 1.0, 3.0)
	if OS.get_name() == "macOS":  # a Mac counts on every screen in the pixels of the finest one
		return DisplayServer.screen_get_max_scale()
	return DisplayServer.screen_get_scale(screen)


## Bar and leaf in a readable size, and never larger than there is room.
func _fit() -> void:
	var w := get_window()
	var room := Vector2(twin.picture() if twin else w.size)
	var dense := DENSE_TWIN * room.y / 1080.0 if twin else DENSE * _density()
	var least := Vector2i(LEAST * DENSE * _density()).min(DisplayServer.screen_get_usable_rect(w.current_screen).size)
	if w.min_size != least and DisplayServer.get_name() != "headless":  # another screen, another size
		w.min_size = least
	var most := minf(room.x / LEAST.x, room.y / LEAST.y)
	var scale := minf(dense * zoom, most)
	menu.most = most / dense
	if twin:
		twin.fit(scale)
	elif scale > 0.0 and not is_equal_approx(w.content_scale_factor, scale):
		w.content_scale_factor = scale


func _place_window(saved: Dictionary) -> void:
	var w := get_window()
	var density := _density()
	var first := Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width"), ProjectSettings.get_setting("display/window/size/viewport_height"))
	var asked := w.size != first
	if asked or DisplayServer.get_name() == "headless":
		return  # somebody asked for a size at the start
	var here: Rect2i = saved.get("rahmen", Rect2i())
	if here.size == Vector2i.ZERO or not range(DisplayServer.get_screen_count()).any(func(i: int) -> bool:
			return DisplayServer.screen_get_usable_rect(i).grow(8).encloses(here)):
		var free := DisplayServer.screen_get_usable_rect(w.current_screen)
		here.size = Vector2i(Vector2(first) * density).min(free.size)
		here.position = free.position + (free.size - here.size) / 2
	w.size = here.size
	w.position = here.position
	if saved.get("voll", false) == true:
		turn_full()


## Written down once it has been the same for a second, not while something is being pulled.
func _remember(delta: float) -> void:
	_clock += delta
	if _clock < 1.0:
		return
	_clock = 0.0
	var w := get_window()
	if w.mode == Window.MODE_WINDOWED:
		_frame = Rect2i(w.position, w.size)
	var now := _state()
	if now == _settled:
		_keep_now()
	_settled = now


func _state() -> Dictionary:
	return {"laut": Audio.volume, "zoom": zoom, "gekonnt": _can.duplicate(), "rahmen": _frame, "voll": _full()}


func _keep_now() -> void:
	for key: String in _settled:
		if _noted.get(key) != _settled[key]:
			_noted[key] = _settled[key]
			kept.emit(key, _settled[key])
