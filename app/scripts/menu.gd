class_name Menu
extends Node3D
## The menu: a narrow dock that shows what plays, and one leaf that folds up from it for
## music, visuals or settings. Only one thing is ever unfolded. It decides nothing itself:
## presses leave as signals, and main.gd keeps the state below up to date.

signal picked(what: Dictionary)  # {"radio": i}, {"audius": i}, {"track": i}, {"pc": true} or {"web": true}
signal skipped(by: int)
signal play_pressed
signal hide_pressed
signal visual_picked(i: int)
signal auto_set(on: bool)
signal line_laid(line: Array[int])
signal offset_moved(by: float)
signal look_set(i: int)
signal level_set(i: int)
signal traced_set(on: bool)
signal quit_pressed
signal web_called(method: String, args: Array)
signal web_closed
signal touched  # the pointer reached something new

const W := 1180
const DOCK := 128
const LEAF := 640
const BAR := 410
const EDGE := 36
const TABS: Array[Array] = [["Musik", 122.0], ["Visuals", 122.0], ["Einstellungen", 162.0]]  # name, width
const ICONS: Array[String] = ["bars", "swirl", "sliders"]

var dock := Panel3D.new()
var leaf := Panel3D.new()
var bar := Panel3D.new()
var hinge := Node3D.new()

# What main.gd keeps up to date.
var over := ""  # where the music comes from
var title := ""
var playing := false
var shown := 0  # visual
var visuals_count := 0
var line: Array[int] = []  # the visuals that take turns, in their order; the others rest
var auto := true
var radio := -1
var audius: Audius
var track := -1
var on_pc := false
var web_ready := false
var pc_ready := false
var web_status := ""
var quit_asked := false
var level := 1  # effect strength
var traced := false

var section := -1
var _wanted := -1
var _lid := 0.0  # 0 folded away, 1 upright
var _here := 1.0  # the whole menu fading in and out
var _leaving := false
var _browsing := false
var _dressing := false
var _sheet: Control
var _title: UI.Ticker
var _seen: UI.Ticker
var _status: UI.Ticker
var _folds: Array[UI.Fold] = []
var _marked := ""  # what the lists show as being played


func _ready() -> void:
	add_child(dock)
	add_child(hinge)
	add_child(bar)
	hinge.add_child(leaf)
	dock.setup(Vector2i(W, DOCK))
	leaf.setup(Vector2i(W, LEAF))
	bar.setup(Vector2i(W, BAR))
	dock.position = Vector3(0, -0.53, 0.12)
	dock.rotation.x = -0.36
	hinge.position = Vector3(0, -0.355, 0.03)
	bar.position = Vector3(0, -0.84, 0.36)
	bar.rotation.x = -0.5
	leaf.fade = 0.0
	bar.visible = false
	dress()


## Builds everything anew in the current look.
func dress() -> void:
	dock.fill(_dock())
	bar.fill(_bar())
	if section >= 0:
		_dressing = true  # the choice of looks stays open while one is tried
		_unfold(section)
		_dressing = false


func targets() -> Array[Node3D]:
	return [leaf, dock, bar]


## Fades in, or away. The dock always comes back alone.
func appear(on: bool) -> void:
	_leaving = not on
	if on:
		visible = true
		_here = 0.0


func browse(on: bool) -> void:
	_browsing = on
	if on:
		_wanted = -1
	bar.fade = 1.0 if on else 0.0


func choose(i: int) -> void:
	_wanted = -1 if _wanted == i else i


func _process(delta: float) -> void:
	_here = move_toward(_here, 0.0 if _leaving else 1.0, delta / (0.16 if _leaving else 0.3))
	if _leaving and _here == 0.0:
		visible = false
		_wanted = -1
		section = -1
		_lid = 0.0
	if _wanted >= 0 and _wanted != section:
		_unfold(_wanted)
	_lid = move_toward(_lid, 1.0 if _wanted >= 0 else 0.0, delta / (0.42 if _wanted >= 0 else 0.22))
	if _lid == 0.0:
		section = -1
	# Up with a little swing, down without.
	var x := 1.0 - _lid
	var up := 1.0 - x * x * x * (1.0 + 1.6 * _lid) if _wanted >= 0 else 1.0 - x * x
	hinge.rotation.x = lerpf(-1.45, -0.06, up)
	var soft := _here * _here * (3.0 - 2.0 * _here)
	dock.fade = soft if not _browsing else 0.0
	dock.scale = Vector3.ONE * lerpf(0.94, 1.0, soft)
	leaf.fade = soft * smoothstep(0.05, 0.6, _lid)
	if _browsing:
		bar.fade = soft
	if section >= 0 and _sheet:
		var goal := _sheet.get_combined_minimum_size().y
		_sheet.size = Vector2(W, goal)
		leaf.height = lerpf(leaf.height, goal, 1.0 - exp(-delta * 16.0)) if absf(leaf.height - goal) > 0.5 else goal
		_sheet.position.y = LEAF - leaf.height
		_sheet.modulate.a = move_toward(_sheet.modulate.a, 1.0, delta * 5.0)
	var mark := "%d %d %s" % [radio, track, audius.current.get("id", "") if audius else ""]
	if mark != _marked and _sheet:  # the music moved on by itself: the mark moves too
		_marked = mark
		for k: Node in _sheet.find_children("*", "BaseButton", true, false):
			(k as Control).queue_redraw()
	_title.text = title if over == "" else "%s  ·  %s" % [over, title]
	_seen.text = Visuals.NAMES[shown] if shown >= 0 else ""
	_status.text = web_status


## Key with haptics: the hand feels each one the pointer reaches.
func _key(area: Vector2, painter: Callable, action := Callable()) -> UI.Tap:
	var k := UI.Tap.new(area, painter, action)
	k.mouse_entered.connect(func() -> void: touched.emit())
	return k


# --- Dock ---------------------------------------------------------------------------------

func _dock() -> Control:
	var root := Control.new()
	var line := UI.row(0)
	line.position = Vector2(20, 0)
	line.size = Vector2(W - 40, DOCK)
	root.add_child(line)
	line.add_child(_sign_key("back", 64, 13.0, skipped.emit.bind(-1)))
	var play := _key(Vector2(88, DOCK), func(k: UI.Tap) -> void:
		var look := Look.now
		var c := k.size * 0.5
		if look.neon:
			look.ring(k, c, 34.0, look.lit2.lerp(look.ink, k.heat * 0.4), 2.5, 0.6 + 0.4 * k.heat)
		else:
			k.draw_circle(c, 35.0, Color(look.ink, lerpf(0.0, 1.0, k.heat)), true, -1.0, true)
			k.draw_circle(c, 35.0, look.ink, false, 2.0, true)
		UI.symbol(k, "pause" if playing else "play", c + Vector2(1, 0), 14.0,
			look.ink if look.neon else look.ink.lerp(Color("101113"), k.heat)), play_pressed.emit)
	play.alive = true
	line.add_child(play)
	line.add_child(_sign_key("next", 64, 13.0, skipped.emit.bind(1)))
	var words := Control.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(words)
	# What is heard, and below it what is seen.
	for i in 2:
		var mark := _key(Vector2(34, 40), func(k: UI.Tap) -> void:
			var look := Look.now
			UI.icon(k, ICONS[i], k.size * 0.5, 13.0, look.lit if look.neon and i == 0 else (look.lit2 if look.neon else look.dim), 0.4))
		mark.alive = true
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.position = Vector2(18, 21 + i * 45)
		words.add_child(mark)
		var text := UI.Ticker.new(Vector2(388, 42), 27)
		text.position = Vector2(64, 20 + i * 45)
		text.second = i == 1
		words.add_child(text)
		if i == 0:
			_title = text
		else:
			_seen = text
	for i in TABS.size():
		var tab := _key(Vector2(TABS[i][1], DOCK), _paint_tab.bind(i), choose.bind(i))
		tab.alive = true
		line.add_child(tab)
	line.add_child(_sign_key("close", 60, 12.0, hide_pressed.emit))
	return root


func _sign_key(what: String, wide: float, r: float, action: Callable) -> UI.Tap:
	return _key(Vector2(wide, DOCK), func(k: UI.Tap) -> void:
		var look := Look.now
		UI.symbol(k, what, k.size * 0.5, r, look.dim.lerp(look.ink, k.heat)), action)


func _paint_tab(k: UI.Tap, i: int) -> void:
	var look := Look.now
	k.chosen = _wanted == i
	var power := maxf(k.heat * 0.6, k.on)
	var wide := k.size.x
	var y := k.size.y * 0.5 + 36.0
	var tone := look.dim.lerp((look.lit if i % 2 == 0 else look.lit2) if look.neon else look.ink, power)
	UI.icon(k, ICONS[i], Vector2(wide * 0.5, 47), 19.0, tone, power)
	if look.neon:
		var color := look.lit if i % 2 == 0 else look.lit2
		look.shine(k, Vector2(0, y), TABS[i][0], 22, look.dim.lerp(color, power), look.title, power, wide,
			HORIZONTAL_ALIGNMENT_CENTER)
	else:
		look.write(k, Vector2(0, y), TABS[i][0], 21, look.dim.lerp(look.ink, power), look.text, wide,
			HORIZONTAL_ALIGNMENT_CENTER)
		# The line that leads up into the leaf.
		var half := (wide * 0.5 - 14.0) * k.on
		if half > 0.5:
			k.draw_rect(Rect2(wide * 0.5 - half, 0, half * 2.0, 5), look.lit)


# --- Leaf ---------------------------------------------------------------------------------

func _unfold(i: int) -> void:
	var fresh := section < 0
	section = i
	_folds = []
	var box: Control = [_music, _visuals, _settings][i].call()
	_sheet = UI.inset(box, EDGE, 26)
	_sheet.modulate.a = 0.0
	var root := Control.new()
	root.add_child(_sheet)
	leaf.fill(root)
	_sheet.size = Vector2(W, 0)
	if fresh:
		leaf.height = _sheet.get_combined_minimum_size().y
	_sheet.position.y = LEAF - leaf.height


## A field that folds open below its key; opening one closes the others.
func _fold(content: Control, opened := false) -> UI.Fold:
	var f := UI.Fold.new(content, opened)
	_folds.append(f)
	return f


func _swing(f: UI.Fold) -> void:
	for other in _folds:
		other.open = other == f and not f.open


func _is_open(f: UI.Fold) -> bool:
	return f != null and f.open


func _music() -> Control:
	Audio.scan()
	var col := UI.column(0)
	var chips := UI.row(12)
	col.add_child(chips)
	if Radio.available() or OS.has_environment("KR_UI"):
		var stations := _fold(_radio_list(), radio >= 0)
		chips.add_child(_chip("radio", "Radio", "%d Sender" % Radio.STATIONS.size(), stations, func() -> bool: return radio >= 0))
	if Audius.available() or OS.has_environment("KR_UI"):
		var net := _fold(UI.inset(AudiusShelf.new(self), 0, 14), not audius.current.is_empty())
		var chip := _chip("wave", "Audius", "Charts, Suche", net, func() -> bool: return not audius.current.is_empty())
		chip.pressed.connect(audius.wake)
		chips.add_child(chip)
	var own := _fold(_track_list(), radio < 0 and track >= 0 and not on_pc and Audio.tracks.size() > 1)
	var n := Audio.tracks.size()
	chips.add_child(_chip("disc", "Eigene Musik", "1 Titel" if n == 1 else "%d Titel" % n, own,
		func() -> bool: return radio < 0 and track >= 0 and not on_pc))
	if pc_ready:
		chips.add_child(_chip("speaker", "PC-Ton", "hört mit", null, func() -> bool: return radio < 0 and on_pc,
			picked.emit.bind({"pc": true})))
	if web_ready:
		chips.add_child(_chip("cloud", "SoundCloud", "Webseite", null, func() -> bool: return false,
			picked.emit.bind({"web": true})))
	for f in _folds:
		col.add_child(f)
	return col


func _chip(icon: String, text: String, small: String, fold: UI.Fold, active: Callable, action := Callable()) -> UI.Tap:
	var k := _key(Vector2(120, 92), func(k: UI.Tap) -> void:
		var look := Look.now
		var opened := _is_open(fold)
		k.chosen = active.call()
		var r := Rect2(Vector2(3, 3), k.size - Vector2(6, 6))
		look.fill(k, r, look.tile.lerp(look.tile_hot, k.heat), 14.0)
		if look.neon:
			look.line(k, look.field(r, 14.0), look.faint.lerp(look.lit2, maxf(k.heat * 0.7, k.on)), 2.0, maxf(k.heat * 0.6, k.on))
		else:
			k.draw_rect(Rect2(r.position.x + 14, r.end.y - 3, (r.size.x - 28) * k.on, 3), look.lit)
		var power := maxf(k.heat * 0.6, k.on)
		UI.icon(k, icon, Vector2(36, k.size.y * 0.5), 17.0, look.dim.lerp(look.lit2 if look.neon else look.ink, power), power)
		look.write(k, Vector2(64, 43), text, 24, look.ink, look.strong, k.size.x - (106 if fold else 74))
		look.write(k, Vector2(64, 70), small, 19, look.dim, look.text, k.size.x - 74)
		if fold:
			UI.chevron(k, Vector2(k.size.x - 28, 36), 8.0, look.dim.lerp(look.ink, k.heat), 1.0 if opened else 0.0))
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Wide enough for its words, whatever the look and however many there are.
	k.size_flags_stretch_ratio = maxf(Look.now.wide(text, 24, Look.now.strong) + (108.0 if fold else 76.0), Look.now.wide(small, 19) + 76.0)
	k.alive = true
	if fold:
		k.pressed.connect(_swing.bind(fold))
	else:
		k.pressed.connect(action)
	return k


func _radio_list() -> Control:
	var grid := _grid()
	# Down the first column, then down the second.
	var half := ceili(Radio.STATIONS.size() / 2.0)
	for at in half * 2:
		var i := (at >> 1) + (at & 1) * half
		if i >= Radio.STATIONS.size():
			continue
		var parts := (Radio.STATIONS[i][0] as String).split(" · ")
		grid.add_child(_entry(i, parts[0], parts[1] if parts.size() > 1 else "", func() -> bool: return radio == i,
			picked.emit.bind({"radio": i})))
	return UI.inset(grid, 0, 14)


func _track_list() -> Control:
	var grid := _grid()
	for i in Audio.tracks.size():
		grid.add_child(_entry(i, Audio.title_of(Audio.tracks[i]), "", func() -> bool:
			return radio < 0 and not on_pc and track == i, picked.emit.bind({"track": i})))
	var col := UI.column(8)
	if Audio.tracks.size() > 12:
		var roll := ScrollContainer.new()
		roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		roll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		roll.custom_minimum_size.y = 6.4 * 58.0  # the cut row tells there is more
		roll.add_child(grid)
		col.add_child(roll)
	else:
		col.add_child(grid)
	if Audio.tracks.size() == 1:
		col.add_child(_note("Eigene Titel (MP3, OGG, WAV) gehören in den Ordner " + Audio.music_dir()))
	return UI.inset(col, 0, 14)


func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 0)
	return grid


func _note(text: String) -> UI.Tap:
	var k := _key(Vector2(200, 40), func(k: UI.Tap) -> void:
		Look.now.write(k, Vector2(8, 27), text, 20, Look.now.dim, Look.now.text, k.size.x - 16))
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return k


## Three bars that move with the music, standing on `at`: this one is being played.
func pulse(k: UI.Tap, at: Vector2) -> void:
	var h: Array[float] = [Audio.bass, Audio.mid, Audio.treb]
	for b in 3:
		var tall := 5.0 + 17.0 * clampf(h[b], 0.0, 1.0) * float(playing)
		k.draw_rect(Rect2(at.x + b * 8, at.y - tall, 5, tall), Look.now.lit)


func _entry(i: int, text: String, small: String, active: Callable, action: Callable) -> UI.Tap:
	var k := _key(Vector2(200, 58), func(k: UI.Tap) -> void:
		var look := Look.now
		k.chosen = active.call()
		k.alive = k.chosen
		look.fill(k, Rect2(0, 3, k.size.x, k.size.y - 6), Color(look.tile_hot, k.heat), 10.0)
		k.draw_rect(Rect2(8, k.size.y - 1, k.size.x - 16, 1), look.faint)
		if k.chosen:
			pulse(k, Vector2(15, 39))
		else:
			look.write(k, Vector2(12, 38), "%02d" % (i + 1), 21, look.dim)
		var room := k.size.x - 80.0
		if small != "":
			var need := look.wide(small, 20)
			look.write(k, Vector2(k.size.x - 14 - need, 37), small, 20, look.dim)
			room -= need + 16.0
		look.write(k, Vector2(58, 38), text, 25, look.lit2 if look.neon and k.chosen else look.ink,
			look.strong if k.chosen else look.text, room), action)
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return k


func _visuals() -> Control:
	var map := LoopMap.new()
	map.menu = self
	map.build()
	return map


## The visuals as stations of a circle line; those switched off wait in the depot below.
## A press travels there. While the line is being changed, a press takes a station out or
## puts it back, and pulling moves it.
class LoopMap:
	extends Control
	const AREA := Vector2(1108, 376)
	const TRACK := Rect2(56, 92, 996, 192)
	const TURN := 74.0
	const STATION := Vector2(164, 104)
	const PARKED := Vector2(212, 44)
	const ROW := 5  # parked side by side
	const DEPOT := 412.0
	const PULL := 34.0  # pixels before a press becomes a pull
	var menu: Menu
	var changing := false
	var _curve := Curve2D.new()
	var _path: PackedVector2Array
	var _keys: Array[UI.Tap] = []
	var _at: Array[Vector2] = []  # where each ring is now
	var _train := -1.0
	var _laid: Array[int] = []  # the line as drawn: while pulling, already as it would become
	var _held := -1
	var _from := Vector2.ZERO
	var _hand := Vector2.ZERO
	var _pulling := false
	var _loose := 0

	func build() -> void:
		var look := Look.now
		var r := TRACK
		# Clockwise from the start of the upper side. Neon bends sharply, lacquer softly.
		for q in 4:
			var middle := Vector2(r.end.x - TURN if q in [0, 1] else r.position.x + TURN,
				r.end.y - TURN if q in [1, 2] else r.position.y + TURN)
			var steps := 1 if look.neon else 14
			for i in steps + 1:
				_curve.add_point(middle + Vector2.from_angle((q - 1 + float(i) / steps) * PI * 0.5) * TURN)
		_curve.add_point(_curve.get_point_position(0))
		_path = _curve.get_baked_points() if not look.neon else PackedVector2Array(
			range(_curve.point_count).map(func(i: int) -> Vector2: return _curve.get_point_position(i)))
		_laid = menu.line.duplicate()
		for i in menu.visuals_count:
			var k := menu._key(STATION, _paint_stop.bind(i))
			k.alive = true
			k.gui_input.connect(_touch.bind(i))
			_keys.append(k)
			_at.append(_place_of(i))
			add_child(k)
		var x := AREA.x * 0.5 - 371.0
		for part: Array in [[170.0, _word.bind("shuffle", "Mischen"), _shuffle], [170.0, _change_word, _change],
				[330.0, _auto_word, func() -> void: menu.auto_set.emit(not menu.auto)]]:
			var k := menu._key(Vector2(part[0], 52), part[1], part[2])
			k.position = Vector2(x, 218)
			k.size = k.custom_minimum_size
			x += float(part[0]) + 36.0
			add_child(k)
		_settle(1.0)

	func _parked() -> Array[int]:
		var out: Array[int] = []
		for i in menu.visuals_count:
			if i not in _laid:
				out.append(i)
		return out

	static func _slot(k: int, n: int) -> Vector2:
		var top := ceili(n / 2.0)
		var gap := minf((TRACK.size.x - TURN * 2.0) / maxf(top - 1, 1.0), 260.0)
		var middle := TRACK.get_center().x
		if k < top:
			return Vector2(middle + gap * (k - (top - 1) * 0.5), TRACK.position.y)
		return Vector2(middle - gap * (k - top - (n - top - 1) * 0.5), TRACK.end.y)

	func _place_of(i: int) -> Vector2:
		var k := _laid.find(i)
		if k >= 0:
			return _slot(k, _laid.size())
		k = _parked().find(i)
		return Vector2(24.0 + (AREA.x - PARKED.x * ROW) * 0.5 + (k % ROW) * PARKED.x, DEPOT + 26.0 + (k / ROW) * PARKED.y)

	## Moves every key towards its place.
	func _settle(ease: float) -> void:
		for i in _keys.size():
			var on := i in _laid
			_at[i] = _hand if _pulling and i == _held else _at[i].lerp(_place_of(i), ease)
			_keys[i].size = STATION if on else PARKED
			_keys[i].custom_minimum_size = _keys[i].size
			_keys[i].position = _at[i] - _ring(i)

	## Where the ring sits within its key.
	func _ring(i: int) -> Vector2:
		return Vector2(STATION.x * 0.5, lerpf(82.0, 22.0, _low(i))) if i in _laid else Vector2(24, 22)

	func _low(i: int) -> float:
		return clampf((_at[i].y - TRACK.position.y) / TRACK.size.y, 0.0, 1.0)

	func _process(delta: float) -> void:
		if not _pulling:
			_laid = menu.line.duplicate()
		var rows := (2 if menu.visuals_count - _laid.size() <= 10 else 3) if changing else ceili((menu.visuals_count - _laid.size()) / float(ROW))
		if not _pulling:
			custom_minimum_size = Vector2(AREA.x, AREA.y if rows == 0 else DEPOT + 4.0 + rows * PARKED.y)
		_settle(1.0 - exp(-delta * 10.0))
		var k := _laid.find(menu.shown)
		if k < 0:
			_train = -1.0
		else:
			var length := _curve.get_baked_length()
			var goal := _curve.get_closest_offset(_slot(k, _laid.size()))
			if _train < 0.0:
				_train = goal
			var way := fposmod(goal - _train + length * 0.5, length) - length * 0.5
			var pace := minf(absf(way) * 3.2 + 12.0, 900.0) * delta
			_train = fposmod(_train + clampf(way, -pace, pace), length)
		queue_redraw()

	# --- Changing the line

	func _change() -> void:
		changing = not changing

	func _shuffle() -> void:
		var fresh := menu.line.duplicate()
		for attempt in 8:
			fresh.shuffle()
			if fresh != menu.line:
				break
		menu.line_laid.emit(fresh)

	func _touch(e: InputEvent, i: int) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed and not _pulling:
			_held = i
			_loose = 0
			_from = get_global_transform().affine_inverse() * (_keys[i].get_global_transform() * (e.position as Vector2))

	## What follows the press is caught here, whichever key lies below. When the window loses
	## the focus, Godot forgets the press without a word and Panel3D presses again: a pull
	## must survive that, and must not press what it is passing over.
	func _input(e: InputEvent) -> void:
		if _held < 0 or not e is InputEventMouse:
			return
		_hand = get_global_transform().affine_inverse() * (e as InputEventMouse).position
		var press := e as InputEventMouseButton
		if press:
			if press.button_index != MOUSE_BUTTON_LEFT:
				return
			_loose = 0
			if press.pressed:
				if _pulling:
					get_viewport().set_input_as_handled()
			elif _pulling:
				_let_go(Rect2(Vector2(-60, -60), size + Vector2(120, 120)).has_point(_hand))
			else:
				var i := _held
				_held = -1
				if Rect2(_keys[i].position, _keys[i].size).has_point(_hand):
					_pressed(i)
			return
		# The trigger was released unnoticed; one such move alone comes before each new press.
		_loose = 0 if (e as InputEventMouse).button_mask & MOUSE_BUTTON_MASK_LEFT else _loose + 1
		if _loose > 2:
			_let_go(false)
		elif changing and not _pulling and _loose == 0 and _hand.distance_to(_from) > PULL:
			_pulling = true
			_keys[_held].z_index = 1
		if _pulling:
			_laid = _line_with(_held, _hand)

	func _let_go(keep: bool) -> void:
		_keys[_held].z_index = 0
		_held = -1
		if _pulling and keep and not _laid.is_empty():
			menu.line_laid.emit(_laid.duplicate())
		_pulling = false

	func _pressed(i: int) -> void:
		if not changing:
			menu.visual_picked.emit(i)
			return
		var fresh := menu.line.duplicate()
		if i not in fresh:
			fresh.append(i)
		elif fresh.size() > 1:  # an empty line leads nowhere
			fresh.erase(i)
		menu.line_laid.emit(fresh)

	## The line if station `i` were let go at `hand`.
	func _line_with(i: int, hand: Vector2) -> Array[int]:
		var out := menu.line.duplicate()
		out.erase(i)
		if hand.y > DEPOT - 32.0 and not out.is_empty():
			return out
		var best := 0
		for k in out.size() + 1:
			if _slot(k, out.size() + 1).distance_to(hand) < _slot(best, out.size() + 1).distance_to(hand):
				best = k
		out.insert(best, i)
		return out

	# --- Drawing

	func _draw() -> void:
		var look := Look.now
		if look.neon:
			look.line(self, _path, look.lit2.lerp(look.faint, 0.35), 3.0, 0.45)
		else:
			draw_polyline(_path, Color(look.ink, 0.85), 5.0, true)
		if changing or _laid.size() < menu.visuals_count:
			draw_rect(Rect2(8, DEPOT - 32.0, AREA.x - 16.0, 1), look.faint)
			var text := "Antippen: ausschalten oder zurückholen      Ziehen: verschieben" if changing else "Ausgeschaltet"
			look.write(self, Vector2(24, DEPOT - 6.0), text, 18, look.lit2 if changing and look.neon else look.dim)
		if menu.shown < 0:
			return
		var name: String = Visuals.NAMES[menu.shown]
		if look.neon:
			look.shine(self, Vector2(0, 186), name, 54, look.lit, look.title, 1.0, AREA.x, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			look.write(self, Vector2(0, 184), name, 52, look.ink, look.title, AREA.x, HORIZONTAL_ALIGNMENT_CENTER)

	func _word(k: UI.Tap, icon: String, text: String) -> void:
		var look := Look.now
		var tone := look.dim.lerp(look.lit2 if look.neon else look.ink, maxf(k.heat, k.on))
		var left := (k.size.x - look.wide(text, 21) - 38.0) * 0.5
		UI.icon(k, icon, Vector2(left + 12.0, 26), 11.0, tone, maxf(k.heat, k.on))
		look.write(k, Vector2(left + 38.0, 33), text, 21, tone)

	func _change_word(k: UI.Tap) -> void:
		k.chosen = changing
		_word(k, "check" if changing else "pencil", "Fertig" if changing else "Ändern")

	func _auto_word(k: UI.Tap) -> void:
		var look := Look.now
		k.chosen = menu.auto
		var room := look.wide("Automatisch weiter", 21)
		var left := (k.size.x - room - 74.0) * 0.5
		look.write(k, Vector2(left, 33), "Automatisch weiter", 21, look.dim.lerp(look.ink, maxf(k.heat, k.on * 0.6)))
		UI.switch(k, Vector2(left + room + 45.0, 26), k.on)

	func _paint_stop(k: UI.Tap, i: int) -> void:
		var look := Look.now
		var on := i in _laid
		k.chosen = menu.shown == i
		var c := _ring(i)
		var power := maxf(k.heat, k.on)
		var r := (13.0 if changing else (10.0 if on else 8.0)) + 2.5 * k.heat
		var tone := (look.lit2.lerp(look.lit, k.on) if look.neon else look.ink) if on else look.dim.lerp(look.ink, power)
		if look.neon:
			k.draw_circle(c, r, Color("0a0618"), true, -1.0, true)
			look.ring(k, c, r, tone, 2.5, (0.35 if on else 0.0) + 0.65 * power)
		else:
			k.draw_circle(c, r, Color("141518"), true, -1.0, true)
			k.draw_circle(c, r, tone, false, 4.0 if on else 2.5, true)
		# The train passes underneath the rings, so it is drawn with each stop it is near.
		var train := _curve.sample_baked(_train) - k.position if _train >= 0.0 else (c if k.chosen else Vector2(-999, 0))
		if train.distance_to(c) < STATION.x and (on or k.chosen):
			var big := 9.0 + 2.0 * Audio.calm
			if look.neon:
				for ring: Array in [[3.0, 0.06], [2.0, 0.14], [1.4, 0.3]]:
					k.draw_circle(train, big * ring[0], Color(look.lit, ring[1]), true, -1.0, true)
				k.draw_circle(train, big * 0.8, look.lit.lerp(Color.WHITE, 0.6), true, -1.0, true)
			else:
				k.draw_circle(train, big + 6.0, look.ink, true, -1.0, true)
				k.draw_circle(train, big + 2.0, look.lit, true, -1.0, true)
		if changing:
			UI.symbol(k, "minus" if on else "plus", c, 7.0, Color("141518") if k.chosen else look.ink)
		var name: String = Visuals.NAMES[i]
		if not on:
			look.write(k, Vector2(48, 29), name, 18, look.dim.lerp(look.ink, power), look.text, PARKED.x - 50.0)
			return
		var lines := name.replace("-", "-\n").replace(" ", "\n").split("\n")
		var y := c.y + lerpf(-30.0 - (lines.size() - 1) * 24.0, 44.0, smoothstep(0.3, 0.7, _low(i)))
		for n in lines.size():
			look.write(k, Vector2(0, y + n * 24.0), lines[n], 20, look.dim.lerp(look.ink, power),
				look.strong if k.chosen else look.text, k.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _settings() -> Control:
	var col := UI.column(0)
	var cards := UI.row(20)
	for i in Look.NAMES.size():
		cards.add_child(_card(i))
	var style := _fold(UI.inset(cards, 0, 16), _dressing)
	var beat := _fold(_ruler())
	col.add_child(_setting("Menü-Stil", func() -> String: return Look.NAMES[Look.now.id], style))
	col.add_child(style)
	col.add_child(_setting("Takt", func() -> String: return "%+d ms" % roundi(-Audio.offset * 1000.0), beat))
	col.add_child(beat)
	col.add_child(_setting("Effektstärke", func() -> String: return ["Niedrig", "Mittel", "Ultrahoch"][level],
		null, func() -> void: level_set.emit((level + 1) % 3)))
	col.add_child(_setting("Raytracing", func() -> String: return "An – Lichtrenner, Metaballs, Funkenflug" if traced else "Aus",
		null, func() -> void: traced_set.emit(not traced)))
	var help := _fold(UI.inset(_help(), 0, 10))
	col.add_child(_setting("Steuerung", func() -> String: return "", help))
	col.add_child(help)
	col.add_child(_setting("Klangrausch beenden", func() -> String: return "Zum Bestätigen nochmal drücken" if quit_asked else "",
		null, quit_pressed.emit, true))
	return col


## What the hands can do while the menu is closed.
func _help() -> Control:
	const LINES := [["Griff kurz drücken", "nächstes Visual"], ["Griff halten und bewegen", "greifen, drehen, Kugeln werfen; im Lichtrenner: abbiegen"],
		["Trigger halten", "Teilchen, Licht, Fäden oder Kugeln hinzufügen"], ["Stick zur Seite", "vor und zurück"], ["Beide Griffe eine Sekunde", "Menü"]]
	var sheet := Control.new()
	sheet.custom_minimum_size = Vector2(200, LINES.size() * 40.0 + 6.0)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet.draw.connect(func() -> void:
		for i in LINES.size():
			Look.now.write(sheet, Vector2(20, 30 + i * 40), LINES[i][0], 23, Look.now.ink, Look.now.text)
			Look.now.write(sheet, Vector2(350, 30 + i * 40), LINES[i][1], 23, Look.now.dim, Look.now.text))
	return sheet


func _setting(text: String, value: Callable, fold: UI.Fold, action := Callable(), quits := false) -> UI.Tap:
	var k := _key(Vector2(200, 76), func(k: UI.Tap) -> void:
		var look := Look.now
		look.fill(k, Rect2(0, 4, k.size.x, k.size.y - 8), Color(look.tile_hot, k.heat), 12.0)
		if fold:
			k.draw_rect(Rect2(14, k.size.y - 1, k.size.x - 28, 1), look.faint)
		var warn := quits and quit_asked
		look.write(k, Vector2(20, 48), text, 27, look.lit if warn else look.ink, look.strong if warn else look.text)
		look.write(k, Vector2(k.size.x - 640, 47), value.call(), 23, look.lit if warn else look.dim, look.text, 570.0,
			HORIZONTAL_ALIGNMENT_RIGHT)
		if fold:
			UI.chevron(k, Vector2(k.size.x - 34, 39), 9.0, look.dim.lerp(look.ink, k.heat), 1.0 if fold.open else 0.0))
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k.alive = true
	k.pressed.connect(_swing.bind(fold) if fold else action)
	return k


## A theme, shown in its own clothes.
func _card(i: int) -> UI.Tap:
	var own := Look.new(i)
	var k := _key(Vector2(200, 140), func(k: UI.Tap) -> void:
		k.chosen = Look.now.id == i
		var r := Rect2(Vector2(8, 8), k.size - Vector2(16, 16))
		var edge := maxf(k.heat * 0.7, k.on)
		if own.neon:
			own.fill(k, r, Color("0d0720"), 22.0)
			own.line(k, own.field(r, 22.0), own.lit.lerp(own.lit2, 0.0), 2.5, 0.35 + 0.65 * edge)
			own.shine(k, Vector2(38, r.get_center().y + 13), Look.NAMES[i], 36, own.lit, own.title, 0.7)
		else:
			own.fill(k, r, Color("17181b"), 14.0)
			own.fill(k, Rect2(r.position + Vector2(1, 1), Vector2(r.size.x - 2, r.size.y * 0.4)), Color("202226"), 14.0)
			k.draw_polyline(own.field(r, 14.0), Color(own.ink, 0.25 + 0.75 * edge), 2.0, true)
			own.write(k, Vector2(38, r.get_center().y + 12), Look.NAMES[i], 34, own.ink, own.text)
		# A piece of line with the station that is in use.
		var y := r.get_center().y
		var from := r.end.x - 190.0
		own.line(k, PackedVector2Array([Vector2(from, y), Vector2(r.end.x - 36, y)]), own.lit2 if own.neon else own.ink, 3.5, 0.5)
		for n in 3:
			var c := Vector2(from + 26 + n * 56.0, y)
			k.draw_circle(c, 9.0, Color("0d0720") if own.neon else Color("17181b"), true, -1.0, true)
			k.draw_circle(c, 9.0, own.lit2 if own.neon else own.ink, false, 3.0, true)
		k.draw_circle(Vector2(from + 26 + 56.0 * k.on, y), 13.0, own.lit, true, -1.0, true),
		look_set.emit.bind(i))
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return k


## Shifts the visuals against the sound. The mark beats along, to compare with the ear.
func _ruler() -> Control:
	var col := UI.column(4)
	var line := UI.row(24)
	col.add_child(line)
	line.add_child(_step_key("minus", 0.02))
	var scale := _key(Vector2(200, 96), func(k: UI.Tap) -> void:
		var look := Look.now
		var w := k.size.x - 40.0
		var y := 62.0
		for ms: int in range(-300, 301, 20):
			var tall := 22.0 if ms % 100 == 0 else 10.0
			var x := 20.0 + w * (ms + 300) / 600.0
			k.draw_rect(Rect2(x - 1, y - tall, 2, tall), look.dim if ms % 100 == 0 else look.faint)
		k.draw_rect(Rect2(20, y, w, 2), look.dim)
		var needle: float = 20.0 + w * (0.5 - Audio.offset / 0.6)
		look.line(k, PackedVector2Array([Vector2(needle, y - 34), Vector2(needle, y + 2)]), look.lit, 4.0, 1.0)
		k.draw_circle(Vector2(needle, y + 18), 6.0 + 7.0 * Audio.beat, look.lit, true, -1.0, true))
	scale.alive = true
	scale.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scale.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(scale)
	line.add_child(_step_key("plus", -0.02))
	col.add_child(_note("Bewegung kommt zu früh: +     Bewegung kommt zu spät: –"))
	return UI.inset(col, 14, 14)


func _step_key(what: String, by: float) -> UI.Tap:
	return _key(Vector2(84, 84), func(k: UI.Tap) -> void:
		var look := Look.now
		var c := k.size * 0.5
		if look.neon:
			look.ring(k, c, 32.0, look.faint.lerp(look.lit2, 0.4 + 0.6 * k.heat), 2.0, k.heat)
		else:
			k.draw_circle(c, 32.0, look.tile.lerp(look.tile_hot, k.heat), true, -1.0, true)
		UI.symbol(k, what, c, 13.0, look.ink), offset_moved.emit.bind(by))


# --- Keys below the web page --------------------------------------------------------------

func _bar() -> Control:
	var col := UI.column(8)
	var top := UI.row(8)
	top.add_child(UI.word_key("Zurück", Vector2(110, 56), web_called.emit.bind("goBack", [])))
	top.add_child(UI.word_key("Start", Vector2(100, 56), web_called.emit.bind("loadUrl", [Browser.SOUNDCLOUD])))
	top.add_child(UI.word_key("Neu laden", Vector2(140, 56), web_called.emit.bind("reload", [])))
	_status = UI.Ticker.new(Vector2(200, 56), 22)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_status)
	top.add_child(UI.word_key("Menü", Vector2(110, 56), web_closed.emit))
	top.add_child(UI.word_key("Ausblenden", Vector2(160, 56), hide_pressed.emit))
	col.add_child(top)
	col.add_child(UI.keyboard(func(t: String) -> void: web_called.emit("typeText", [t])))
	var m := UI.inset(col, 26, 22)
	return m
