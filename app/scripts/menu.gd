class_name Menu
extends Node3D
## The menu: a narrow dock that shows what plays, and one leaf that folds up from it for
## music, visuals or settings. Only one thing is ever unfolded. It decides nothing itself:
## presses leave as signals, and main.gd keeps the state below up to date.
## In the window the leaf lies flat and the bar of desk.gd takes the place of the dock.

signal picked(what: Dictionary)  # {"radio": i}, {"audius": i}, {"own": i} or {"track": i}
signal skipped(by: int)
signal play_pressed
signal hide_pressed
signal visual_picked(i: int)
signal auto_set(on: bool)
signal pace_set(seconds: float)  # how long a visual stays
signal line_laid(line: Array[int])
signal offset_moved(by: float)
signal level_set(i: int)
signal traced_set(on: bool)
signal headset_pressed  # in the window: go on in there
signal update_pressed  # look for a newer version, or put it in place
signal seeks_set(on: bool)
signal twin_asked(on: bool, depth: int)  # there too: a picture for each eye
signal quit_pressed
signal gesture_changed(action: String)
signal standing_set(on: bool)
signal figure_set(i: int)
signal pulse_set(i: int)
signal gentle_set(on: bool)
signal dimmed(i: int)
signal module_viewed(m: Dictionary)  # its manifest; it may have to be fetched first
signal module_removed(id: String)  # one's own, or a fetched one
signal module_pictured(id: String)  # what is to be seen of it now becomes its preview
signal list_started(i: int)  # playlists
signal list_set(key: String, value: Variant)
signal list_added
signal list_removed
signal track_kept(id: String)  # into the playlist or out of it
signal files_wanted(folder: bool)  # to be chosen in the system's own dialog
signal package_wanted  # there too: a module as a ZIP file
signal zoom_set(to: float)  # in the window
signal touched  # the pointer reached something new

const W := 1180
const DOCK := 128
const LEAF := 720
const EDGE := 36
const TABS: Array[Array] = [["Musik", 122.0], ["Visuals", 122.0], ["Einstellungen", 162.0]]  # name, width
enum { LINE, CATALOG, LIST, OWN }  # the pages under Visuals
const SIZES: Array[Array] = [["Klein", 0.8], ["Normal", 1.0], ["Groß", 1.3], ["Sehr groß", 1.6]]
const ICONS: Array[String] = ["bars", "swirl", "sliders"]
const BY_HAND := [[["Griff kurz drücken", "nächstes Visual"], ["Griff halten", "festhalten, heranziehen, wegschieben; im Lichtrenner mit beiden: lenken"],
	["Trigger halten", "Energie geben: Teilchen, Licht, Fäden, Kugeln"], ["Stick zur Seite", "vor und zurück"], ["B oder Y", "Menü; auch beide Griffe eine Sekunde, Hände unten"],
	["Handfläche zum Gesicht, kneifen", "gehört SteamVR, hier passiert dann nichts"]]]
const KEYS := [[["Ziehen", "greifen, drehen, werfen"], ["Rechte Maustaste", "Licht, Teilchen, Kugeln"], ["Mausrad", "näher und weiter"],
	["Umschalt und Maus", "beide Hände"], ["Mittlere Maustaste", "umsehen, Pos1 zurück"], ["Doppelklick, F", "Vollbild"], ["Links, Rechts", "Visual"], ["A", "automatisch weiter"], ["M", "Leiste halten oder weg"], ["B", "3D-Brille an und aus"], ["Dateien ablegen", "Musik oder Module einspielen"]],
	[["Leertaste", "Pause"], ["N, P", "nächster, voriger Titel"], ["Umschalt, Links, Rechts", "10 Sekunden"], ["Hoch, Runter", "Lautstärke, 0 stumm"],
	["1, 2, 3", "das Menü öffnen"], ["Strg F", "suchen"], ["Strg O", "eigene Musik öffnen"], ["Strg + und –", "Größe der Schrift"], ["H", "diese Liste"], ["Esc", "schließen, Maus frei, Vollbild aus"]]]

var flat := false  # in the window
var dock: Panel3D
var leaf: Node  # Panel3D, or PaneFlat in the window
var hinge := Node3D.new()

# What main.gd keeps up to date.
var over := ""  # where the music comes from
var title := ""
var playing := false
var shown := 0  # visual
var names: Array[String] = []  # of all visuals
var ids: Array[String] = []  # of all visuals, too
var modules: Modules
var fetching := ""  # id of the module on its way here
var trouble := ""  # what went wrong with the catalog
var line: Array[int] = []  # the visuals that take turns, in their order; the others rest
var auto := true
var pace := 60.0
var radio := -1
var audius: Audius
var own: OwnMusic  # only in the window
var playlists: Playlists
var track := -1
var quit_asked := false
var level := 1  # effect strength
var traced := false
var light := 0  # see LIGHT in main.gd
var gestures: Gestures
var standing := true  # see _centre in main.gd
var figure := Figure.HANDS  # how much of the listener's own body is to be seen
var knock := 1  # see Pulse.NAMES
var updater: Updater
var seeks := true  # whether it looks for updates at the start
var body := 416.0  # height of the tables; in the window as much as there is
var twin := false  # a picture for each eye
var depth := 2  # see SideBySide.DEPTHS
var zoom := 1.0  # of bar and leaf in the window
var most := INF  # there is no room for more than that

var section := -1
var _wanted := -1
var _lid := 0.0  # 0 folded away, 1 upright
var _here := 1.0  # the whole menu fading in and out
var _leaving := false
var _sheet: Control
var _title: UI.Ticker
var _seen: UI.Ticker
var _folds: Array[UI.Fold] = []
var _keys: UI.Fold  # among the settings: what hands or keys do
var _page := LINE  # what is open under Visuals
var looked_at := ""  # id of the one chosen in the catalog
var _marked := ""  # what the lists show as being played


func _ready() -> void:
	add_child(hinge)
	if flat:
		leaf = PaneFlat.new()
	else:
		leaf = Panel3D.new()
		dock = Panel3D.new()
		add_child(dock)
		hinge.add_child(leaf)
		dock.setup(Vector2i(W, DOCK))
		dock.position = Vector3(0, -0.53, 0.12)
		dock.rotation.x = -0.36
		hinge.position = Vector3(0, -0.355, 0.03)
		dock.fill(_dock())
		leaf.pane.set_shader_parameter("solid", 1.0)  # small letters stand on it
	leaf.setup(Vector2i(W, LEAF))
	leaf.fade = 0.0


func targets() -> Array[Node3D]:
	return [] if flat else [leaf, dock]


## Fades in, or away. The dock always comes back alone.
func appear(on: bool) -> void:
	_leaving = not on
	if on:
		visible = true
		_here = 0.0


func choose(i: int) -> void:
	_wanted = -1 if _wanted == i else i


## Only the dock stays.
func fold_up() -> void:
	_wanted = -1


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
	if dock:
		dock.fade = soft
		dock.scale = Vector3.ONE * lerpf(0.94, 1.0, soft)
		_title.text = heard()
		_seen.text = seen()
	leaf.fade = soft * smoothstep(0.05, 0.6, _lid)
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


func heard() -> String:
	return title if over == "" else "%s  ·  %s" % [over, title]


func seen() -> String:
	return names[shown] if shown >= 0 else ""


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
	add_playing_keys(line)
	var words := Control.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(words)
	# What is heard, and below it what is seen.
	for i in 2:
		var mark := living_mark(i)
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
	add_tabs(line)
	line.add_child(sign_key("close", 60, 12.0, hide_pressed.emit))
	return root


func add_playing_keys(line: Control) -> void:
	line.add_child(sign_key("back", 64, 13.0, skipped.emit.bind(-1)))
	var play := _key(Vector2(88, DOCK), func(k: UI.Tap) -> void:
		var look := Look.now
		var c := k.size * 0.5
		look.ring(k, c, 34.0, look.lit2.lerp(look.ink, k.heat * 0.4), 2.5, 0.6 + 0.4 * k.heat)
		UI.symbol(k, "pause" if playing else "play", c + Vector2(1, 0), 14.0,
			look.ink), play_pressed.emit)
	play.alive = true
	line.add_child(play)
	line.add_child(sign_key("next", 64, 13.0, skipped.emit.bind(1)))


## Stands before what is heard (0) and what is seen (1).
func living_mark(i: int) -> UI.Tap:
	var mark := _key(Vector2(34, 40), func(k: UI.Tap) -> void:
		var look := Look.now
		UI.icon(k, ICONS[i], k.size * 0.5, 13.0, look.lit if i == 0 else look.lit2, 0.4))
	mark.alive = true
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return mark


func add_tabs(line: Control) -> void:
	for i in TABS.size():
		var tab := _key(Vector2(TABS[i][1], DOCK), _paint_tab.bind(i), choose.bind(i))
		tab.alive = true
		line.add_child(tab)


func sign_key(what: String, wide: float, r: float, action: Callable) -> UI.Tap:
	return _key(Vector2(wide, DOCK), func(k: UI.Tap) -> void:
		var look := Look.now
		UI.symbol(k, what, k.size * 0.5, r, look.dim.lerp(look.ink, k.heat)), action)


func _paint_tab(k: UI.Tap, i: int) -> void:
	var look := Look.now
	k.chosen = _wanted == i
	var power := maxf(k.heat * 0.6, k.on)
	var wide := k.size.x
	var y := k.size.y * 0.5 + 36.0
	var tone := look.dim.lerp(look.lit if i % 2 == 0 else look.lit2, power)
	UI.icon(k, ICONS[i], Vector2(wide * 0.5, 47), 19.0, tone, power)
	var color := look.lit if i % 2 == 0 else look.lit2
	look.shine(k, Vector2(0, y), TABS[i][0], 22, look.dim.lerp(color, power), look.title, power, wide,
		HORIZONTAL_ALIGNMENT_CENTER)
	UI.mark(k, Vector2(wide * 0.5, y + 13.0), color)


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


func modules_id(i: int) -> String:
	return ids[i] if i >= 0 and i < ids.size() else ""


## From the line to the catalog or the page of a playlist, or back.
func show_page(which: int) -> void:
	_page = which
	trouble = ""
	looked_at = modules_id(shown)
	if which == CATALOG:
		modules.browse()
	_unfold(1)


## The same from anywhere.
func open_page(which: int) -> void:
	_wanted = 1
	show_page(which)


## To the music, with the tracks of the playlist in front, or the charts to choose the first from.
func choose_tracks() -> void:
	if playlists.now.tracks.is_empty():
		audius.browse(maxi(audius.shelf, 0))
	else:
		audius.browse_kept(playlists.now.tracks)
	_page = LINE
	_wanted = 0
	_unfold(0)
	for f in _folds:
		f.open = f.inside.get_child(0) is AudiusShelf


## Into the search field, for the keyboard in the window: that of one's own files if they are playing
## or in sight, or else that of Audius.
func search() -> void:
	var in_sight := section == 0 and _wanted == 0 and _folds.any(func(f: UI.Fold) -> bool: return f.open and f.inside.get_child(0) is OwnShelf)
	var mine := own != null and not Audio.own.is_empty() and (in_sight or Audio.own_current >= 0)
	if not mine and not Audius.available():
		return
	if not mine:
		audius.wake()
	var shelf := open_shelf(OwnShelf if mine else AudiusShelf)
	while is_instance_valid(shelf) and _wanted == 0 and not shelf.field.is_visible_in_tree():
		await get_tree().process_frame  # the leaf is still on its way
	if is_instance_valid(shelf) and _wanted == 0:
		shelf.field.grab_focus()
		(shelf.field as LineEdit).select_all()


## Unfolds the field with own files or with Audius at once.
func open_shelf(kind: Script) -> Control:
	_open_leaf(0)
	var shelf: Control
	for f in _folds:
		if is_instance_of(f.inside.get_child(0), kind):
			shelf = f.inside.get_child(0)
			f.throw_open()
		else:
			f.open = false
	return shelf


## The list of all keys.
func show_keys() -> void:
	_open_leaf(2)
	for f in _folds:
		f.open = f == _keys


func _open_leaf(i: int) -> void:
	_wanted = i
	if section != i:
		_unfold(i)


## Modules came or went.
func refresh() -> void:
	var page := _sheet.get_child(0) if section == 1 and _sheet else null
	if page is Gallery:
		(page as Gallery).stock()
	elif page is LoopMap and (page as LoopMap)._keys.size() != names.size():
		_unfold(1)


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
	if Radio.available():
		var stations := _fold(_radio_list(), radio >= 0)
		chips.add_child(_chip("radio", "Radio", "%d Sender" % Radio.STATIONS.size(), stations, func() -> bool: return radio >= 0))
	if Audius.available():
		var net := _fold(UI.inset(AudiusShelf.new(self), 0, 14), not audius.current.is_empty())
		var chip := _chip("wave", "Audius", "Charts, Suche", net, func() -> bool: return not audius.current.is_empty())
		chip.pressed.connect(audius.wake)
		chips.add_child(chip)
	if own:
		var mine := _fold(UI.inset(OwnShelf.new(self), 0, 14), Audio.own_current >= 0)
		chips.add_child(_chip("disc", "Eigene Musik", "Dateien, Ordner", mine, func() -> bool: return Audio.own_current >= 0))
	if _folds.is_empty():  # the headset alone has no ffmpeg, there it is files
		var there := _fold(_track_list(), track >= 0 and Audio.tracks.size() > 1)
		var n := Audio.tracks.size()
		chips.add_child(_chip("disc", "Eigene Musik", "1 Titel" if n == 1 else "%d Titel" % n, there, func() -> bool: return track >= 0))
	for f in _folds:
		col.add_child(f)
	if flat and NetPlayer.program() == "":
		var why := Label.new()
		why.text = NetPlayer.missing()
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		why.custom_minimum_size.x = 1100
		why.add_theme_font_override("font", Look.now.text)
		why.add_theme_font_size_override("font_size", 22)
		why.add_theme_color_override("font_color", Look.now.dim)
		col.add_child(UI.inset(why, 0, 14))
	return col


func _chip(icon: String, text: String, small: String, fold: UI.Fold, active: Callable, action := Callable()) -> UI.Tap:
	var k := _key(Vector2(120, 92), func(k: UI.Tap) -> void:
		var look := Look.now
		var opened := _is_open(fold)
		k.chosen = active.call()
		var r := Rect2(Vector2(3, 3), k.size - Vector2(6, 6))
		look.fill(k, r, look.tile.lerp(look.tile_hot, k.heat), 14.0)
		look.line(k, look.field(r, 14.0), look.faint.lerp(look.lit2, maxf(k.heat * 0.7, k.on)), 2.0, maxf(k.heat * 0.6, k.on))
		var power := maxf(k.heat * 0.6, k.on)
		UI.icon(k, icon, Vector2(36, k.size.y * 0.5), 17.0, look.dim.lerp(look.lit2, power), power)
		look.write(k, Vector2(64, 43), text, 24, look.ink, look.strong, k.size.x - (106 if fold else 74))
		look.write(k, Vector2(64, 71), small, 22, look.dim, look.text, k.size.x - 74)
		UI.mark(k, Vector2(36, 77), look.lit2, 28.0)
		if fold:
			UI.chevron(k, Vector2(k.size.x - 28, 36), 8.0, look.dim.lerp(look.ink, k.heat), 1.0 if opened else 0.0))
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Wide enough for its words, whatever the look and however many there are.
	k.size_flags_stretch_ratio = maxf(Look.now.wide(text, 24, Look.now.strong) + (108.0 if fold else 76.0), Look.now.wide(small, 22) + 76.0)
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
			return track == i, picked.emit.bind({"track": i})))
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
		Look.now.write(k, Vector2(8, 28), text, 22, Look.now.dim, Look.now.text, k.size.x - 16))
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
			look.write(k, Vector2(12, 38), "%02d" % (i + 1), 22, look.dim)
		var room := k.size.x - 80.0
		if small != "":
			var need := look.wide(small, 22)
			look.write(k, Vector2(k.size.x - 14 - need, 38), small, 22, look.dim)
			room -= need + 16.0
		look.write(k, Vector2(58, 38), text, 25, look.lit2 if k.chosen else look.ink,
			look.strong if k.chosen else look.text, room), action)
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return k


## A row that begins with a word. What is added to it comes after.
func labelled(text: String) -> HBoxContainer:
	var line := UI.row(8)
	var label := _key(Vector2(210, 48), func(k: UI.Tap) -> void:
		Look.now.write(k, Vector2(0, 32), text, 23, Look.now.dim))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(label)
	return line


## More pills than fit beside each other.
static func two_rows(pills: Array[UI.Tap]) -> VBoxContainer:
	var both := UI.column(4)
	var half := ceili(pills.size() * 0.5)
	for some: Array in [pills.slice(0, half), pills.slice(half)]:
		var line := UI.row(8)
		for k: UI.Tap in some:
			line.add_child(k)
		both.add_child(line)
	return both


## A small key with a word, one of several to choose from. They share the row by the length of
## their words, or evenly.
func pill(text: String, active: Callable, action: Callable, even := false) -> UI.Tap:
	var k := _key(Vector2(40, 48), func(k: UI.Tap) -> void:
		var look := Look.now
		k.chosen = active.call()
		var r := Rect2(Vector2(2, 2), k.size - Vector2(4, 4))
		look.fill(k, r, look.tile.lerp(look.tile_hot, maxf(k.heat, k.on)), 10.0)
		look.line(k, look.field(r, 10.0), look.faint.lerp(look.lit2, maxf(k.heat * 0.7, k.on)), 1.5, maxf(k.heat * 0.5, k.on))
		look.write(k, Vector2(0, 32), text, 22, look.dim.lerp(look.ink, maxf(k.heat, k.on)), look.text, k.size.x,
			HORIZONTAL_ALIGNMENT_CENTER)
		UI.mark(k, Vector2(k.size.x * 0.5, 41.5), look.lit2, 28.0), action)
	k.alive = true
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k.size_flags_stretch_ratio = 1.0 if even else Look.now.wide(text, 22) + 20.0
	return k


## A line of text being written. `words` returns it, `hint` stands there while it is empty.
func field(words: Callable, hint: String) -> UI.Tap:
	var k := UI.Tap.new(Vector2(200, 56), func(k: UI.Tap) -> void:
		var look := Look.now
		var r := Rect2(Vector2(2, 2), k.size - Vector2(4, 4))
		look.fill(k, r, look.tile, 10.0)
		look.line(k, look.field(r, 10.0), look.lit2, 1.5, 0.5)
		var s: String = words.call()
		while look.wide(s, 26) > k.size.x - 60.0:
			s = s.substr(1)  # the end is what is being written
		look.write(k, Vector2(20, 38), s if s != "" else hint, 26, look.ink if s != "" else look.dim)
		if s != "" and fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.6:
			k.draw_rect(Rect2(24 + look.wide(s, 26), 14, 2, 30), look.lit))
	k.alive = true
	k.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return k


func _visuals() -> Control:
	if _page == LIST:
		return PlaylistPage.new(self)
	if _page == CATALOG:
		var g := Gallery.new()
		g.menu = self
		g.chosen = looked_at
		g.build()
		return g
	if _page == OWN:
		return WorkshopPage.new(self)
	var map := LoopMap.new()
	map.menu = self
	map.build()
	return map


## The visuals as stations of a circle line; those switched off wait in the depot below, and
## above it lie the playlists, each of them a line of its own.
## A press travels there. While the line is being changed, a press takes a station out or
## puts it back, and pulling moves it.
class LoopMap:
	extends Control
	const HEAD := 62.0  # the playlists
	const AREA := Vector2(1108, HEAD + 376)
	const TRACK := Rect2(56, HEAD + 92, 996, 192)
	const TURN := 74.0
	const STATION := Vector2(164, 104)
	const CROWDED := 150.0  # stops nearer to each other write their names on two levels
	const PARKED := Vector2(265, 44)
	const ROW := 4  # parked side by side
	const DEPOT := HEAD + 412.0
	const PULL := 34.0  # pixels before a press becomes a pull
	const SHAKY := 80.0  # and so far a tap may slip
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
		# Clockwise from the start of the upper side. The corners are cut.
		for q in 4:
			var middle := Vector2(r.end.x - TURN if q in [0, 1] else r.position.x + TURN,
				r.end.y - TURN if q in [1, 2] else r.position.y + TURN)
			for i in 2:
				_curve.add_point(middle + Vector2.from_angle((q - 1 + i) * PI * 0.5) * TURN)
		_curve.add_point(_curve.get_point_position(0))
		_path = PackedVector2Array(
			range(_curve.point_count).map(func(i: int) -> Vector2: return _curve.get_point_position(i)))
		_laid = menu.line.duplicate()
		for i in menu.names.size():
			var k := menu._key(STATION, _paint_stop.bind(i))
			k.alive = true
			k.gui_input.connect(_touch.bind(i))
			_keys.append(k)
			_at.append(_place_of(i))
			add_child(k)
		add_child(_lists())
		var x := AREA.x * 0.5 - 456.0
		for part: Array in [[170.0, _word.bind("grid", "Katalog"), func() -> void: menu.show_page(CATALOG)], [170.0, _word.bind("shuffle", "Mischen"), _shuffle], [170.0, _change_word, _change],
				[330.0, _auto_word, func() -> void: menu.auto_set.emit(not menu.auto)]]:
			var k := menu._key(Vector2(part[0], 52), part[1], part[2])
			k.position = Vector2(x, HEAD + 218)
			k.size = k.custom_minimum_size
			x += float(part[0]) + 24.0
			add_child(k)
		_settle(1.0)

	## A press starts a playlist. On the one that runs it opens its page.
	func _lists() -> Control:
		var look := Look.now
		var row := UI.row(8)
		row.size = Vector2(AREA.x, 48)
		var all := menu.playlists.all
		var last := "" if all.size() > 2 else "Neue Playlist"
		var need := 60.0 + look.wide(last, 22)
		for p in all:
			need += look.wide(p.name, 22) + 78.0
		var tight := minf(AREA.x / need, 1.0)
		for i in all.size():
			var k := menu._key(Vector2((look.wide(all[i].name, 22) + 70.0) * tight, 48), _paint_list.bind(i), func() -> void:
				if menu.playlists.at == i:
					menu.show_page(LIST)
				else:
					menu.list_started.emit(i))
			k.alive = true
			row.add_child(k)
		if all.size() < Playlists.MOST:
			row.add_child(menu._key(Vector2(52.0 + look.wide(last, 22), 48), func(k: UI.Tap) -> void:
				var tone := Look.now.dim.lerp(Look.now.lit2, k.heat)
				UI.symbol(k, "plus", Vector2(26, 24), 8.0, tone)
				Look.now.write(k, Vector2(46, 32), last, 22, tone), func() -> void:
				menu.list_added.emit()
				menu.show_page(LIST)))
		return row

	func _paint_list(k: UI.Tap, i: int) -> void:
		var look := Look.now
		if i >= menu.playlists.all.size():
			return
		k.chosen = menu.playlists.at == i
		var r := Rect2(Vector2(2, 2), k.size - Vector2(4, 4))
		var tone := look.dim.lerp(look.ink, maxf(k.heat, k.on))
		look.fill(k, r, look.tile.lerp(look.tile_hot, maxf(k.heat, k.on)), 10.0)
		look.line(k, look.field(r, 10.0), look.faint.lerp(look.lit, maxf(k.heat * 0.7, k.on)), 1.5, maxf(k.heat * 0.5, k.on))
		var room := k.size.x - (52.0 if k.chosen else 28.0)
		look.write(k, Vector2(14, 32), look.fit(menu.playlists.all[i].name, 22, look.text, room), 22, tone)
		if k.chosen:
			UI.icon(k, "pencil", Vector2(k.size.x - 24, 24), 9.0, look.dim.lerp(look.lit2, k.heat), k.heat)
		UI.mark(k, Vector2(14.0 + room * 0.5, 41.5), look.lit, 28.0)

	func _parked() -> Array[int]:
		var out: Array[int] = []
		for i in menu.names.size():
			if i not in _laid:
				out.append(i)
		return out

	static func _gap(n: int) -> float:
		return minf((TRACK.size.x - TURN * 2.0) / maxf(ceili(n / 2.0) - 1, 1.0), 260.0)

	static func _slot(k: int, n: int) -> Vector2:
		var top := ceili(n / 2.0)
		var gap := _gap(n)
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
			_keys[i].custom_minimum_size = Vector2(_wide(), STATION.y) if on else PARKED  # never on top of its neighbour
			_keys[i].size = _keys[i].custom_minimum_size
			_keys[i].position = _at[i] - _ring(i)

	## Where the ring sits within its key.
	func _ring(i: int) -> Vector2:
		return Vector2(_wide() * 0.5, lerpf(82.0, 22.0, _low(i))) if i in _laid else Vector2(24, 22)

	func _wide() -> float:
		return minf(_gap(_laid.size()), STATION.x)

	func _low(i: int) -> float:
		return clampf((_at[i].y - TRACK.position.y) / TRACK.size.y, 0.0, 1.0)

	func _process(delta: float) -> void:
		if not _pulling:
			_laid = menu.line.duplicate()
		var rows := (2 if menu.names.size() - _laid.size() <= 10 else 3) if changing else ceili((menu.names.size() - _laid.size()) / float(ROW))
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
		var i := _held
		_keys[i].z_index = 0
		_held = -1
		if _pulling and keep and i not in menu.line and i not in _laid and _hand.distance_to(_from) < SHAKY:
			_pulling = false
			_pressed(i)  # a finger in the air is never quite still: this was a tap
			return
		if _pulling and keep and not _laid.is_empty():
			menu.line_laid.emit(_laid.duplicate())
		_pulling = false

	func _pressed(i: int) -> void:
		if not changing:
			if i not in menu.line:  # one tap is enough to have it back
				menu.line_laid.emit(menu.line + ([i] as Array[int]))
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
		look.line(self, _path, look.lit2.lerp(look.faint, 0.35), 3.0, 0.45)
		if changing or _laid.size() < menu.names.size():
			draw_rect(Rect2(8, DEPOT - 32.0, AREA.x - 16.0, 1), look.faint)
			var text := "Antippen: ausschalten oder zurückholen      Ziehen: verschieben" if changing else "Ausgeschaltet, Antippen holt es zurück"
			look.write(self, Vector2(24, DEPOT - 6.0), text, 22, look.lit2 if changing else look.dim)
		if menu.shown < 0:
			return
		var name: String = menu.names[menu.shown]
		look.shine(self, Vector2(0, HEAD + 186), name, 54, look.lit, look.title, 1.0, AREA.x, HORIZONTAL_ALIGNMENT_CENTER)

	func _word(k: UI.Tap, icon: String, text: String) -> void:
		var look := Look.now
		var tone := look.dim.lerp(look.lit2, maxf(k.heat, k.on))
		var left := (k.size.x - look.wide(text, 22) - 38.0) * 0.5
		UI.icon(k, icon, Vector2(left + 12.0, 26), 11.0, tone, maxf(k.heat, k.on))
		look.write(k, Vector2(left + 38.0, 33), text, 22, tone)

	func _change_word(k: UI.Tap) -> void:
		k.chosen = changing
		_word(k, "check" if changing else "pencil", "Fertig" if changing else "Ändern")

	func _auto_word(k: UI.Tap) -> void:
		var look := Look.now
		k.chosen = menu.auto
		var room := look.wide("Automatisch weiter", 22)
		var left := (k.size.x - room - 74.0) * 0.5
		look.write(k, Vector2(left, 33), "Automatisch weiter", 22, look.dim.lerp(look.ink, maxf(k.heat, k.on * 0.6)))
		UI.switch(k, Vector2(left + room + 45.0, 26), k.on)

	func _paint_stop(k: UI.Tap, i: int) -> void:
		var look := Look.now
		var on := i in _laid
		k.chosen = menu.shown == i
		var c := _ring(i)
		var power := maxf(k.heat, k.on)
		var r := (13.0 if changing else (10.0 if on else 8.0)) + 2.5 * k.heat
		var tone := look.lit2.lerp(look.lit, k.on) if on else look.dim.lerp(look.ink, power)
		k.draw_circle(c, r, Color("0a0618"), true, -1.0, true)
		look.ring(k, c, r, tone, 2.5, (0.35 if on else 0.0) + 0.65 * power)
		# The train passes underneath the rings, so it is drawn with each stop it is near.
		var train := _curve.sample_baked(_train) - k.position if _train >= 0.0 else (c if k.chosen else Vector2(-999, 0))
		if train.distance_to(c) < STATION.x and (on or k.chosen):
			var big := 9.0 + 2.0 * Audio.calm
			for ring: Array in [[3.0, 0.06], [2.0, 0.14], [1.4, 0.3]]:
				k.draw_circle(train, big * ring[0], Color(look.lit, ring[1]), true, -1.0, true)
			k.draw_circle(train, big * 0.8, look.lit.lerp(Color.WHITE, 0.6), true, -1.0, true)
		if changing:
			UI.symbol(k, "minus" if on else "plus", c, 7.0, Color("141518") if k.chosen else look.ink)
		var name: String = menu.names[i]
		if not on:
			look.write(k, Vector2(48, 30), name, 22, look.dim.lerp(look.ink, power), look.text, PARKED.x - 50.0)
			return
		var ink := look.dim.lerp(look.ink, power)
		var font: Font = look.strong if k.chosen else look.text
		var low := smoothstep(0.3, 0.7, _low(i))
		var gap := _gap(_laid.size())
		if gap < CROWDED:  # every other one a line farther out
			var nth := _laid.find(i) % ceili(_laid.size() / 2.0)
			var out := 27.0 * (nth % 2)
			var room := gap * 2.0 - 10.0
			var small := 20 if look.wide(name, 20, font) <= room else 17
			look.write(k, Vector2(c.x - gap + 5.0, c.y + lerpf(-28.0 - out, 42.0 + out, low)), name, small, ink, font, room, HORIZONTAL_ALIGNMENT_CENTER)
			return
		var lines := name.replace("-", "-\n").replace(" ", "\n").split("\n")
		var y := c.y + lerpf(-30.0 - (lines.size() - 1) * 24.0, 44.0, low)
		for n in lines.size():
			look.write(k, Vector2(0, y + n * 24.0), lines[n], 20, ink, font, k.size.x, HORIZONTAL_ALIGNMENT_CENTER)


## In the window one below the other. In the headset tiles, two or three side by side: a hand that points
## needs more room than a mouse, and all of them have to fit on one page.
func _settings() -> Control:
	var col := UI.column(0 if flat else 8)
	if flat:
		col.add_child(_sizes())
	var beat := _fold(_ruler())
	var match_it := _setting("Bild an Musik angleichen", func() -> String: return "%+d ms" % roundi(-Audio.offset * 1000.0), beat)
	var finer := _setting("Bildqualität", func() -> String: return ["Niedrig", "Mittel", "Ultrahoch"][level],
		null, func() -> void: level_set.emit((level + 1) % 3))
	var mirrors := _setting("Echte Spiegelungen", func() -> String: return ("An" if traced else "Aus") + " – braucht einen starken PC",
		null, func() -> void: traced_set.emit(not traced))
	var on := _setting("Automatisch weiter", _pace_said, null, _change_pace)
	var soft := _setting("Ruhige Fahrt", func() -> String: return "An – sanftere Kurven, nichts rast vorbei" if Visual.gentle else "Aus",
		null, func() -> void: gentle_set.emit(not Visual.gentle))
	var bright := _setting("Licht", func() -> String: return ["Voll", "Gedämpft", "Dunkel"][light], null, func() -> void: dimmed.emit((light + 1) % 3))
	_keys = _fold(UI.inset(_help(KEYS if flat else BY_HAND), 0, 10))
	var steer := _setting("Steuerung", func() -> String: return "Maus und Tasten" if flat else "Hände und Controller", _keys)
	var newer := _setting("Version", func() -> String: return updater.says() if updater else "", null, update_pressed.emit)
	var seek := _setting("Nach Updates fragen", func() -> String: return "Beim Start" if seeks else "Aus", null, func() -> void: seeks_set.emit(not seeks))
	var stop := _setting("Klangrausch beenden", func() -> String: return "Nochmal drücken" if quit_asked else "",
		null, quit_pressed.emit, true)
	if flat:
		for part: Control in [match_it, beat, finer, mirrors, on, soft, bright, steer, _keys]:
			col.add_child(part)
		col.add_child(_setting("3D-Brille wie XREAL", func() -> String: return ["", "sanfte Tiefe", "normale Tiefe", "starke Tiefe"][depth] + ", zwei Bilder nebeneinander" if twin else "Aus",
			null, func() -> void: twin_asked.emit(not twin or depth + 1 < SideBySide.DEPTHS.size(), depth + 1 if twin and depth + 1 < SideBySide.DEPTHS.size() else 1)))
		if Handover.possible():
			col.add_child(_setting("In die VR-Brille", func() -> String: return "startet neu, die Musik geht dort weiter", null, headset_pressed.emit))
		var update := UI.row(8)
		for part: Control in [newer, seek]:
			update.add_child(part)
		col.add_child(update)
		col.add_child(stop)
		return Roll.new(col, LEAF - 52.0, _folds)
	var stance := _setting("Haltung", func() -> String: return "Stehen – im Raum bewegen" if standing else "Sitzen – das Bild bleibt bei dir",
		null, func() -> void: standing_set.emit(not standing))
	var body := _setting("Eigener Körper", func() -> String: return Figure.NAMES[figure],
		null, func() -> void: figure_set.emit((figure + 1) % Figure.NAMES.size()))
	var beating := _setting("Puls in den Händen", func() -> String: return Pulse.NAMES[knock],
		null, func() -> void: pulse_set.emit((knock + 1) % Pulse.NAMES.size()))
	var deeds := UI.column(8)
	var pair: HBoxContainer
	for n in Gestures.ACTIONS.size():
		if n % 2 == 0:
			pair = UI.row(8)
			deeds.add_child(pair)
		var a: Array = Gestures.ACTIONS[n]
		pair.add_child(_setting(a[1], func() -> String: return Gestures.NAMES[gestures.uses[a[0]]], null, gesture_changed.emit.bind(a[0])))
	var by_hand := _fold(UI.inset(deeds, 0, 6))
	var gestic := _setting("Handgesten", func() -> String: return "für bloße Hände", by_hand)
	for part: Variant in [[body, stance], [finer, mirrors], [on, beating, seek], [soft, bright], [match_it, gestic], beat, by_hand, [steer, newer, stop], _keys]:
		if part is Array:
			var line := UI.row(8)
			for k: Control in part:
				line.add_child(k)
			part = line
		col.add_child(part)
	return Roll.new(col, LEAF - 52.0, _folds)


## How large bar and leaf are. Whoever needs that does not go looking for a key for it.
func _sizes() -> Control:
	var line := UI.row(8)
	var label := _key(Vector2(470, 48), func(k: UI.Tap) -> void:
		var look := Look.now
		look.write(k, Vector2(20, 34), "Größe", 27, look.ink)
		if zoom > most + 0.05:
			look.write(k, Vector2(118, 33), "mehr passt nicht ins Fenster", 22, look.dim))
	label.alive = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(label)
	for s: Array in SIZES:
		line.add_child(pill(s[0], func() -> bool: return absf(zoom - s[1]) < 0.05, func() -> void: zoom_set.emit(s[1]), true))
	return UI.inset(line, 0, 2)


func _pace_said() -> String:
	if not auto:
		return "Aus"
	if playlists.now.by_track:
		return "mit jedem Titel"
	return "etwa jede Minute" if pace == 60.0 else "etwa alle %d Sekunden" % pace if pace < 60.0 else "etwa alle %d Minuten" % (pace / 60.0)


## Longer and longer, then off.
func _change_pace() -> void:
	var i := Director.PACES.find(pace) if auto else -1
	if auto and playlists.now.by_track:
		list_set.emit("by_track", false)
	elif i + 1 < Director.PACES.size():
		pace_set.emit(Director.PACES[i + 1])
		auto_set.emit(true)
	else:
		auto_set.emit(false)


## What hands or keys do while the menu is closed, in as many columns as there are lists.
func _help(lists: Array) -> Control:
	const LINE := 34.0
	var sheet := Control.new()
	sheet.custom_minimum_size = Vector2(200, lists.map(func(l: Array) -> int: return l.size()).max() * LINE + 6.0)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet.draw.connect(func() -> void:
		var look := Look.now
		var wide := (sheet.size.x - 20.0) / lists.size()
		for n in lists.size():
			var first: float = lists[n].map(func(l: Array) -> float: return look.wide(l[0], 22)).max() + 24.0
			for i in lists[n].size():
				var at := Vector2(20.0 + n * wide, 26.0 + i * LINE)
				look.write(sheet, at, lists[n][i][0], 22, look.ink)
				look.write(sheet, at + Vector2(first, 0), lists[n][i][1], 22, look.dim, look.text, wide - first - 16.0))
	return sheet


func _setting(text: String, value: Callable, fold: UI.Fold, action := Callable(), quits := false) -> UI.Tap:
	var k := _key(Vector2(200, 48.0 if flat else 92.0), func(k: UI.Tap) -> void:
		var look := Look.now
		var warn := quits and quit_asked
		var ink := look.lit if warn else look.ink
		var middle := k.size.y * 0.5
		if flat:
			look.fill(k, Rect2(0, 4, k.size.x, k.size.y - 8), Color(look.tile_hot, k.heat), 12.0)
			if fold:
				k.draw_rect(Rect2(14, k.size.y - 1, k.size.x - 28, 1), look.faint)
			look.write(k, Vector2(20, middle + 10), text, 27, ink, look.strong if warn else look.text)
			look.write(k, Vector2(k.size.x - 640, middle + 9), value.call(), 23, look.lit if warn else look.dim, look.text, 570.0,
				HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			var r := Rect2(Vector2(2, 2), k.size - Vector2(4, 4))
			look.fill(k, r, look.tile.lerp(look.tile_hot, k.heat), 12.0)
			look.line(k, look.field(r, 12.0), look.faint.lerp(look.lit2, k.heat), 1.5, 0.5 * k.heat)
			var said: String = value.call()
			look.write(k, Vector2(22, middle - 5 if said != "" else middle + 10), text, 27, ink, look.strong if warn else look.text)
			look.write(k, Vector2(22, middle + 27), look.fit(said, 22, look.text, k.size.x - 80.0), 22, look.lit if warn else look.dim.lerp(look.lit2, 0.35))
		if fold:
			UI.chevron(k, Vector2(k.size.x - 34, middle + 1), 9.0, look.dim.lerp(look.ink, k.heat), 1.0 if fold.open else 0.0))
	k.set_meta("text", text)
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k.alive = true
	k.pressed.connect(_swing.bind(fold) if fold else action)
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
		look.ring(k, c, 32.0, look.faint.lerp(look.lit2, 0.4 + 0.6 * k.heat), 2.0, k.heat)
		UI.symbol(k, what, c, 13.0, look.ink), offset_moved.emit.bind(by))
