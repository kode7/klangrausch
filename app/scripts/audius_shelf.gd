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


func _init(m: Menu) -> void:
	menu = m
	audius = m.audius
	add_theme_constant_override("separation", 12)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pills := UI.row(8)
	pills.add_child(menu.pill("Playlist", func() -> bool: return not typing and audius.shelf == Audius.KEPT, func() -> void:
		typing = false
		audius.browse_kept(menu.playlists.now.tracks)))
	pills.add_child(menu.pill("Suche", func() -> bool: return typing or (audius.shelf == -1 and audius.words != ""), _start_typing))
	for i in Audius.SHELVES.size():
		pills.add_child(menu.pill(Audius.SHELVES[i][0], func() -> bool: return not typing and audius.shelf == i, func() -> void:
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


## The track, and beside it the key that puts it into the playlist or takes it out.
func _track(i: int, t: Dictionary) -> Control:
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
		look.write(k, Vector2(58, 31), t.title, 24, look.lit2 if k.chosen else look.ink,
			look.strong if k.chosen else look.text, room)
		look.write(k, Vector2(58, 54), t.artist, 19, look.dim, look.text, room),
		menu.picked.emit.bind({"audius": i}))
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var keep := menu._key(Vector2(56, LINE), func(k: UI.Tap) -> void:
		var look := Look.now
		var c := k.size * 0.5
		k.chosen = t.id in menu.playlists.now.tracks
		look.ring(k, c, 17.0, look.faint.lerp(look.lit2, maxf(k.heat, k.on * 0.7)), 1.5, k.heat)
		if k.chosen and audius.shelf != Audius.KEPT and k.heat < 0.5:
			UI.icon(k, "check", c, 9.0, look.lit2, 0.4)
		else:
			UI.symbol(k, "minus" if k.chosen else "plus", c, 7.0, look.dim.lerp(look.ink, k.heat)),
		menu.track_kept.emit.bind(t.id))
	keep.alive = true
	var line := UI.row(0)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(k)
	line.add_child(keep)
	return line


func _pad() -> Control:
	var col := UI.column(8)
	col.add_child(menu.field(func() -> String: return audius.words, "Titel oder Künstler"))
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
