class_name TrackTable
extends Control
## The tracks of Audius, one to a line. Only the lines in sight exist: they wander along as the
## list rolls. It rolls by pulling, with the stick, with the arrows on the right, or by pressing
## on the bar between them. What is below under "Which tracks" is another one for own files, see
## own_shelf.gd.

const LINE := 58.0
const LEFT := 58.0  # room for the rank
const KEEP := 56.0  # the key that puts a track into the playlist
const BAR := 58.0
const FOOT := 44.0

var menu: Menu
var audius: Audius
var roll := ScrollContainer.new()
var _inside := Control.new()
var _lines: Array[Control] = []
var _shows: Array[int] = []  # which track each line shows
var _foot: UI.Tap
var _goal := -1.0  # where the arrows lead
var _at := 0.0
var _shown := 0  # tells one list from another


func _init(m: Menu) -> void:
	menu = m
	audius = m.audius
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	add_child(roll)
	roll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	roll.offset_right = -BAR
	_inside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roll.add_child(_inside)
	_enough_lines()
	_foot = menu._note(_below())
	_inside.add_child(_foot)
	var said := menu._key(Vector2.ZERO, func(k: UI.Tap) -> void:
		Look.now.write(k, Vector2(0, k.size.y * 0.5), _instead(), 25, Look.now.dim, Look.now.text, k.size.x, HORIZONTAL_ALIGNMENT_CENTER))
	said.alive = true
	said.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(said)
	said.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var side := UI.column(4)
	add_child(side)
	side.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	side.offset_left = 10.0 - BAR
	side.add_child(_arrow(-1))
	side.add_child(_bar())
	side.add_child(_arrow(1))


## As many as fit into the table, which grows with the window.
func _enough_lines() -> void:
	for n in range(_lines.size(), ceili(menu.body / LINE) + 2):
		_shows.append(-1)
		_lines.append(_line(n))
		_inside.add_child(_lines[n])


func _process(delta: float) -> void:
	_enough_lines()
	var n := _count()
	var which := _which()
	if _shown != which:
		_shown = which
		_goal = -1.0
		roll.scroll_vertical = 0
	_inside.custom_minimum_size.y = n * LINE + FOOT if n > 0 else 0.0
	_foot.visible = n > 0
	_foot.position = Vector2(0, n * LINE)
	_foot.size = Vector2(_inside.size.x, FOOT)
	if _goal >= 0.0:
		if absf(roll.scroll_vertical - _at) > 1.5:
			_goal = -1.0  # somebody pulls
		else:
			_at = move_toward(lerpf(_at, _goal, 1.0 - exp(-delta * 14.0)), _goal, 1.0)
			roll.scroll_vertical = roundi(_at)
			if _at == _goal:
				_goal = -1.0
	var first := int(roll.scroll_vertical / LINE)
	for i in range(first, first + _lines.size()):
		var line := _lines[i % _lines.size()]
		line.visible = i < n
		_shows[i % _lines.size()] = i if i < n else -1
		line.position = Vector2(0, i * LINE)
		line.size = Vector2(_inside.size.x, LINE)
	if first + _lines.size() * 2 > n:
		_near_end()


## Rolls by so many lines, gently.
func turn(by: float) -> void:
	_at = roll.scroll_vertical
	go((_goal if _goal >= 0.0 else _at) + by * LINE)


func go(to: float) -> void:
	_at = roll.scroll_vertical
	_goal = clampf(to, 0.0, _farthest())


func _farthest() -> float:
	return maxf(_inside.custom_minimum_size.y - roll.size.y, 0.0)


func _arrow(way: int) -> UI.Tap:
	var k := menu._key(Vector2(BAR - 10.0, 64), func(k: UI.Tap) -> void:
		var look := Look.now
		var ends := roll.scroll_vertical <= 0 if way < 0 else roll.scroll_vertical >= _farthest() - 1.0
		var r := Rect2(Vector2(2, 2), k.size - Vector2(4, 4))
		look.fill(k, r, look.tile.lerp(look.tile_hot, k.heat), 10.0)
		look.line(k, look.field(r, 10.0), look.faint.lerp(look.lit2, 0.0 if ends else maxf(k.heat, 0.35)), 1.5, k.heat)
		UI.chevron(k, k.size * 0.5, 9.0, look.faint if ends else look.dim.lerp(look.lit2, k.heat), float(way < 0)),
		func() -> void: turn(way * (floorf(roll.size.y / LINE) - 1.0)))
	k.alive = true
	return k


## Shows how far down one is. Pressing or pulling leads there.
func _bar() -> UI.Tap:
	var k := menu._key(Vector2(BAR - 10.0, 40), func(k: UI.Tap) -> void:
		var look := Look.now
		var x := k.size.x * 0.5
		k.draw_rect(Rect2(x - 1, 4, 2, k.size.y - 8), look.faint)
		var far := _farthest()
		if far > 0.0:
			var tall := maxf((k.size.y - 8.0) * roll.size.y / (far + roll.size.y), 28.0)
			var y := 4.0 + (k.size.y - 8.0 - tall) * clampf(roll.scroll_vertical / far, 0.0, 1.0)
			look.line(k, PackedVector2Array([Vector2(x, y), Vector2(x, y + tall)]), look.lit2, 5.0, maxf(k.heat, 0.4)))
	k.size_flags_vertical = Control.SIZE_EXPAND_FILL
	k.alive = true
	k.gui_input.connect(func(e: InputEvent) -> void:
		var pressed: bool = e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT
		var pulled: bool = e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT
		if pressed or pulled:
			go(_farthest() * clampf((e.position.y - 24.0) / (k.size.y - 48.0), 0.0, 1.0)))
	return k


func _line(n: int) -> Control:
	var k := menu._key(Vector2(200, LINE), func(k: UI.Tap) -> void:
		if _shows[n] >= 0 and _shows[n] < _count():
			_paint(k, _shows[n]), func() -> void:
		if _shows[n] >= 0:
			_choose(_shows[n]))
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k.alive = true
	var keep := menu._key(Vector2(KEEP, LINE), func(k: UI.Tap) -> void:
		if _shows[n] >= 0 and _shows[n] < _count():
			_paint_keep(k, _shows[n]), func() -> void:
		if _shows[n] >= 0:
			_keep(_shows[n]))
	keep.alive = true
	var line := UI.row(0)
	line.add_child(k)
	line.add_child(keep)
	return line


# --- Which tracks

func _count() -> int:
	return audius.list.size()


## Another number, another list: it begins at the top.
func _which() -> int:
	return hash([audius.asked, audius.order, audius.upwards, audius.sieve])


func _near_end() -> void:
	audius.further()


## Stands there while the list is empty.
func _instead() -> String:
	return audius.note


## Stands under the last one.
func _below() -> String:
	return "Musik von audius.co. Es gelten die Bedingungen und Datenschutzhinweise unter audius.co/legal"


func _choose(i: int) -> void:
	menu.picked.emit({"audius": i})


func _keep(i: int) -> void:
	menu.track_kept.emit(audius.list[i].id)


func _paint_keep(k: UI.Tap, i: int) -> void:
	var look := Look.now
	var c := k.size * 0.5
	k.chosen = audius.list[i].id in menu.playlists.now.tracks
	look.ring(k, c, 17.0, look.faint.lerp(look.lit2, maxf(k.heat, k.on * 0.7)), 1.5, k.heat)
	if k.chosen and audius.shelf != Audius.KEPT and k.heat < 0.5:
		UI.icon(k, "check", c, 9.0, look.lit2, 0.4)
	else:
		UI.symbol(k, "minus" if k.chosen else "plus", c, 7.0, look.dim.lerp(look.ink, k.heat))


func _paint(k: UI.Tap, i: int) -> void:
	var look := Look.now
	var t := audius.list[i]
	k.chosen = audius.current.get("id", "") == t.id
	_paint_line(k, i)
	var x := k.size.x
	for c in range(AudiusShelf.COLUMNS.size() - 1, -1, -1):
		var what: String = AudiusShelf.COLUMNS[c][0]
		var text := said(what, t[what])
		var sorted := audius.order == what
		look.write(k, Vector2(x - 14.0 - look.wide(text, 22), 37), text, 22, look.lit2 if sorted else look.dim)
		x -= AudiusShelf.COLUMNS[c][2]
	_paint_names(k, t.title, t.artist, x - LEFT - 8.0)


# --- Drawing

## Its number, or that it is the one being played.
func _paint_line(k: UI.Tap, i: int) -> void:
	var look := Look.now
	look.fill(k, Rect2(0, 2, k.size.x, k.size.y - 4), Color(look.tile_hot, k.heat), 10.0)
	k.draw_rect(Rect2(8, k.size.y - 1, k.size.x - 16, 1), look.faint)
	if k.chosen:
		menu.pulse(k, Vector2(15, 39))
	else:
		var rank := str(i + 1)
		look.write(k, Vector2(42.0 - look.wide(rank, 22), 37), rank, 22, look.dim)


func _paint_names(k: UI.Tap, title: String, artist: String, room: float, dull := false) -> void:
	var look := Look.now
	var font := look.strong if k.chosen else look.text
	look.write(k, Vector2(LEFT, 26 if artist != "" else 37), look.fit(title, 24, font, room), 24,
		look.dim if dull else look.lit2 if k.chosen else look.ink, font)
	look.write(k, Vector2(LEFT, 50), look.fit(artist, 22, look.text, room), 22, look.dim)


## A number as people write it.
static func said(what: String, v: Variant) -> String:
	if what == "date":
		var d := str(v).split("-")
		return "%s.%s.%s" % [d[2], d[1], d[0].right(2)] if d.size() == 3 else "–"
	if what == "seconds":
		return Audius.clock(v)
	if what == "bpm":
		return str(roundi(v)) if v > 0.0 else "–"
	if v >= 1000000.0:
		return ("%.1f Mio" % (v / 1000000.0)).replace(".", ",")
	return "%d.%03d" % [int(v) / 1000, int(v) % 1000] if v >= 1000.0 else str(int(v))
