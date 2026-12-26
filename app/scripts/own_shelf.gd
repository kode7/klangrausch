class_name OwnShelf
extends VBoxContainer
## The field in the menu with the listener's own files, in the window only: two ways to bring some,
## and the table. As high as the one of Audius, so that the leaf keeps its size between them.

const MORE := 58.0  # the row of genres is missing here
const LONG := 90.0  # the column with the length

var menu: Menu
var own: OwnMusic
var table: OwnTable
var _body := Control.new()
var _head := UI.row(0)
var _clear: UI.Tap
var _sure := 0.0  # seconds left to confirm that all of them go


func _init(m: Menu) -> void:
	menu = m
	own = m.own
	own.look_again()
	add_theme_constant_override("separation", 10)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := UI.row(8)
	var said := menu._key(Vector2(200, 56), func(k: UI.Tap) -> void:
		var look := Look.now
		var words := own.word.split("\n") if own.word != "" else PackedStringArray(["Dateien und Ordner einfach ins Fenster ziehen"])
		for n in words.size() if own.word != "" or not Audio.own.is_empty() else 0:
			look.write(k, Vector2(8, 36 + (n * 2 - words.size() + 1) * 13), words[n], 22, look.lit2 if own.word != "" else look.dim, look.text, k.size.x - 16.0))
	said.alive = true
	said.mouse_filter = Control.MOUSE_FILTER_IGNORE
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(said)
	_clear = menu._key(Vector2(190, 56), func(k: UI.Tap) -> void:
		var look := Look.now
		k.chosen = _sure > 0.0
		look.write(k, Vector2(0, 36), "Wirklich leeren?" if _sure > 0.0 else "Alles leeren", 22, look.dim.lerp(look.lit, maxf(k.heat, k.on)),
			look.text, k.size.x, HORIZONTAL_ALIGNMENT_CENTER), _empty)
	_clear.alive = true
	top.add_child(_clear)
	for way: Array in [["Dateien öffnen", false], ["Ordner öffnen", true]]:
		var k := UI.word_key(way[0], Vector2(190, 56), menu.files_wanted.emit.bind(way[1]), 22)
		k.mouse_entered.connect(menu.touched.emit)
		top.add_child(k)
	add_child(top)
	_body.clip_contents = true
	add_child(_body)
	_head.add_child(_heading(func() -> String: return "Titel  ·  %d" % Audio.own.size(), 0.0))
	_head.add_child(_heading(func() -> String: return "Länge", LONG))
	_body.add_child(_head)
	_head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_head.offset_right = -TrackTable.KEEP - TrackTable.BAR
	table = OwnTable.new(menu)
	_body.add_child(table)
	table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	table.offset_top = AudiusShelf.HEAD
	_process(0.0)


func _process(delta: float) -> void:
	_sure = maxf(_sure - delta, 0.0)
	var some := not Audio.own.is_empty()
	_body.custom_minimum_size.y = menu.body + MORE if some else 180.0
	_head.visible = some
	_clear.visible = some
	table.get_child(2).visible = some  # the arrows


## The first press only asks.
func _empty() -> void:
	if _sure > 0.0:
		own.clear()
		_sure = 0.0
	else:
		_sure = 4.0


func _heading(text: Callable, wide: float) -> UI.Tap:
	var k := menu._key(Vector2(wide, AudiusShelf.HEAD), func(k: UI.Tap) -> void:
		var look := Look.now
		look.write(k, Vector2(k.size.x - 14.0 - look.wide(text.call(), 22) if wide > 0.0 else TrackTable.LEFT, 25), text.call(), 22, look.dim))
	k.alive = true
	k.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wide == 0.0:
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return k


class OwnTable:
	extends TrackTable

	func _count() -> int:
		return Audio.own.size()

	func _which() -> int:
		return 1  # always the same one, whatever comes and goes

	func _near_end() -> void:
		pass

	func _instead() -> String:
		return "Noch leer. Zieh Musik oder ganze Ordner ins Fenster, oder drück %s O." % ("Cmd" if OS.get_name() == "macOS" else "Strg") if Audio.own.is_empty() else ""

	func _below() -> String:
		return ""

	func _choose(i: int) -> void:
		menu.picked.emit({"own": i})

	func _keep(i: int) -> void:
		menu.own.remove(i)

	func _paint_keep(k: UI.Tap, _i: int) -> void:
		var look := Look.now
		look.ring(k, k.size * 0.5, 17.0, look.faint.lerp(look.lit2, k.heat), 1.5, k.heat)
		UI.symbol(k, "minus", k.size * 0.5, 7.0, look.dim.lerp(look.ink, k.heat))

	func _paint(k: UI.Tap, i: int) -> void:
		var look := Look.now
		var path := Audio.own[i]
		var t := menu.own.about(path)
		var trouble: String = "Nicht abspielbar" if t.trouble == "" and Audio.deck.is_refused(path) else t.trouble
		k.chosen = Audio.own_current == i
		_paint_line(k, i)
		if t.seconds > 0.0:
			var long := Audius.clock(t.seconds)
			look.write(k, Vector2(k.size.x - 14.0 - look.wide(long, 22), 37), long, 22, look.dim)
		_paint_names(k, t.title, trouble if trouble != "" else t.artist, k.size.x - OwnShelf.LONG - LEFT - 8.0, trouble != "")
