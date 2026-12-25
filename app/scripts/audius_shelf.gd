class_name AudiusShelf
extends VBoxContainer
## The field in the menu that shows Audius: genres in a row, and below them the tracks or,
## while searching, a keyboard.

const BODY := 372.0  # five and a half tracks: the cut row tells there is more
const LINE := 66.0

var menu: Menu
var audius: Audius
var typing := false
var _body := Control.new()
var _field: UI.Tap


func _init(m: Menu) -> void:
	menu = m
	audius = m.audius
	add_theme_constant_override("separation", 12)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pills := UI.row(8)
	pills.add_child(_pill("Suche", func() -> bool: return typing or (audius.shelf < 0 and audius.words != ""), _start_typing))
	for i in Audius.SHELVES.size():
		pills.add_child(_pill(Audius.SHELVES[i][0], func() -> bool: return not typing and audius.shelf == i, func() -> void:
			typing = false
			audius.browse(i)))
	add_child(pills)
	_body.custom_minimum_size.y = BODY
	_body.clip_contents = true
	add_child(_body)
	_fill()
	audius.changed.connect(_fill)


func _start_typing() -> void:
	typing = not typing
	_fill()


func _pill(text: String, active: Callable, action: Callable) -> UI.Tap:
	var k := menu._key(Vector2(40, 48), func(k: UI.Tap) -> void:
		var look := Look.now
		k.chosen = active.call()
		var r := Rect2(Vector2(2, 2), k.size - Vector2(4, 4))
		look.fill(k, r, look.tile.lerp(look.tile_hot, maxf(k.heat, k.on)), 10.0)
		if look.neon:
			look.line(k, look.field(r, 10.0), look.faint.lerp(look.lit2, maxf(k.heat * 0.7, k.on)), 1.5, maxf(k.heat * 0.5, k.on))
		else:
			k.draw_rect(Rect2(r.position.x + 10, r.end.y - 3, (r.size.x - 20) * k.on, 3), look.lit)
		look.write(k, Vector2(0, 31), text, 20, look.dim.lerp(look.ink, maxf(k.heat, k.on)), look.text, k.size.x,
			HORIZONTAL_ALIGNMENT_CENTER), action)
	k.alive = true
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k.size_flags_stretch_ratio = Look.now.wide(text, 20) + 20.0  # they share the row by the length of their words
	return k


func _fill() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var what := _pad() if typing else _tracks() if audius.note == "" else _message()
	_body.add_child(what)
	what.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _message() -> Control:
	var k := UI.Tap.new(Vector2(200, 80), func(k: UI.Tap) -> void:
		Look.now.write(k, Vector2(0, k.size.y * 0.5), audius.note, 25, Look.now.dim, Look.now.text, k.size.x,
			HORIZONTAL_ALIGNMENT_CENTER))
	k.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return k


func _tracks() -> Control:
	var grid := menu._grid()
	for i in audius.list.size():
		grid.add_child(_track(i, audius.list[i]))
	var col := UI.column(6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(grid)
	col.add_child(menu._note("Musik von audius.co. Es gelten die Bedingungen und Datenschutzhinweise unter audius.co/legal"))
	var roll := ScrollContainer.new()
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	roll.add_child(col)
	return roll


func _track(i: int, t: Dictionary) -> UI.Tap:
	var k := menu._key(Vector2(200, LINE), func(k: UI.Tap) -> void:
		var look := Look.now
		k.chosen = audius.current.get("id", "") == t.id
		k.alive = k.chosen
		look.fill(k, Rect2(0, 3, k.size.x, k.size.y - 6), Color(look.tile_hot, k.heat), 10.0)
		k.draw_rect(Rect2(8, k.size.y - 1, k.size.x - 16, 1), look.faint)
		if k.chosen:
			menu.pulse(k, Vector2(15, 43))
		else:
			look.write(k, Vector2(12, 42), "%02d" % (i + 1), 21, look.dim)
		var time := Audius.clock(t.seconds)
		var need := look.wide(time, 20)
		look.write(k, Vector2(k.size.x - 14 - need, 41), time, 20, look.dim)
		var room := k.size.x - 90.0 - need
		look.write(k, Vector2(58, 31), t.title, 24, look.lit2 if look.neon and k.chosen else look.ink,
			look.strong if k.chosen else look.text, room)
		look.write(k, Vector2(58, 54), t.artist, 19, look.dim, look.text, room),
		menu.picked.emit.bind({"audius": i}))
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return k


func _pad() -> Control:
	var col := UI.column(8)
	_field = UI.Tap.new(Vector2(200, 56), func(k: UI.Tap) -> void:
		var look := Look.now
		var r := Rect2(Vector2(2, 2), k.size - Vector2(4, 4))
		look.fill(k, r, look.tile, 10.0)
		if look.neon:
			look.line(k, look.field(r, 10.0), look.lit2, 1.5, 0.5)
		var s := audius.words
		while look.wide(s, 26) > k.size.x - 60.0:
			s = s.substr(1)  # the end is what is being written
		look.write(k, Vector2(20, 38), s if s != "" else "Titel oder Künstler", 26, look.ink if s != "" else look.dim)
		if s != "" and fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.6:
			k.draw_rect(Rect2(24 + look.wide(s, 26), 14, 2, 30), look.lit))
	_field.alive = true
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_field)
	col.add_child(UI.keyboard(_typed))
	return col


func _typed(what: String) -> void:
	match what:
		"\b": audius.words = audius.words.left(-1)
		"\n":
			if audius.words.strip_edges() != "":
				typing = false
				audius.search()
		_: audius.words = (audius.words + what).left(80)
