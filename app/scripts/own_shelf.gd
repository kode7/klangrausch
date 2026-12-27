class_name OwnShelf
extends VBoxContainer
## The field in the menu with the listener's own files, in the window only: the search, two ways to
## bring some, and the table. As high as the one of Audius, so that the leaf keeps its size between them.

const ALBUM := 280.0  # the columns with album and length
const LONG := 90.0

var menu: Menu
var own: OwnMusic
var table: OwnTable
var field: LineEdit
var _body := Control.new()
var _head := UI.row(0)
var _clear: UI.Tap
var _sure := 0.0  # seconds left to confirm that all of them go


func _init(m: Menu) -> void:
	menu = m
	own = m.own
	own.sought = ""
	own.look_again()
	add_theme_constant_override("separation", 10)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field = UI.typed_field("", "Titel, Künstler, Album oder Datei suchen", func(what: String) -> void: own.sought = what, _sought, "search")
	var top := UI.row(8)
	top.add_child(field)
	top.add_child(_how(176, "shuffle", func() -> String: return "Zufällig", func() -> bool: return Audio.own_line.mixed, func() -> void:
		own.mix(not Audio.own_line.mixed)))
	top.add_child(_how(262, "again", func() -> String: return "Wiederholen: " + ["aus", "Liste", "Titel"][Audio.own_line.again], func() -> bool: return Audio.own_line.again != OwnLine.OFF, func() -> void:
		own.repeat((Audio.own_line.again + 1) % 3)))
	add_child(top)
	var ways := UI.row(8)
	var said := menu._key(Vector2(200, 48), func(k: UI.Tap) -> void:
		var look := Look.now
		var words := own.word.split("\n") if own.word != "" else PackedStringArray(["Dateien und Ordner einfach ins Fenster ziehen"])
		for n in words.size() if own.word != "" or not Audio.own.is_empty() else 0:
			look.write(k, Vector2(8, 32 + (n * 2 - words.size() + 1) * 13), words[n], 22, look.lit2 if own.word != "" else look.dim, look.text, k.size.x - 16.0))
	said.alive = true
	said.mouse_filter = Control.MOUSE_FILTER_IGNORE
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ways.add_child(said)
	_clear = menu._key(Vector2(190, 48), func(k: UI.Tap) -> void:
		var look := Look.now
		k.chosen = _sure > 0.0
		look.write(k, Vector2(0, 32), "Wirklich leeren?" if _sure > 0.0 else "Alles leeren", 22, look.dim.lerp(look.lit, maxf(k.heat, k.on)),
			look.text, k.size.x, HORIZONTAL_ALIGNMENT_CENTER), _empty)
	_clear.alive = true
	ways.add_child(_clear)
	for way: Array in [["Dateien öffnen", false], ["Ordner öffnen", true]]:
		var k := UI.word_key(way[0], Vector2(190, 48), menu.files_wanted.emit.bind(way[1]), 22)
		k.mouse_entered.connect(menu.touched.emit)
		ways.add_child(k)
	add_child(ways)
	_body.clip_contents = true
	add_child(_body)
	for column: Array in [["title", 0.0], ["artist", 0.0], ["album", ALBUM], ["seconds", LONG]]:
		_head.add_child(_heading(column[0], column[1]))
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
	_body.custom_minimum_size.y = menu.body if some else 180.0
	field.get_parent().visible = some
	_head.visible = some
	_clear.visible = some
	table.get_child(2).visible = some  # the arrows


## How one follows the other.
func _how(wide: float, icon: String, text: Callable, on: Callable, action: Callable) -> UI.Tap:
	var k := menu._key(Vector2(wide, 56), func(k: UI.Tap) -> void:
		var look := Look.now
		k.chosen = on.call()
		var strong := maxf(k.heat * 0.7, k.on)
		var r := Rect2(Vector2(2, 2), k.size - Vector2(4, 4))
		look.fill(k, r, look.tile.lerp(look.tile_hot, maxf(k.heat, k.on)), 10.0)
		look.line(k, look.field(r, 10.0), look.faint.lerp(look.lit2, strong), 1.5, strong * 0.6)
		UI.icon(k, icon, Vector2(32, 28), 11.0, look.dim.lerp(look.lit2, strong))
		look.write(k, Vector2(58, 36), text.call(), 22, look.dim.lerp(look.ink, maxf(strong, 0.4)))
		UI.mark(k, Vector2(58.0 + look.wide(text.call(), 22) * 0.5, 45), look.lit2, 28.0), action)
	k.alive = true
	return k


## The first press only asks.
func _empty() -> void:
	if _sure > 0.0:
		own.clear()
		_sure = 0.0
	else:
		_sure = 4.0


## Nothing of one's own is called like that: perhaps something at Audius is.
func _sought() -> void:
	if own.list.is_empty() and own.sought.strip_edges() != "" and Audius.available():
		menu.audius.words = own.sought
		menu.audius.search()
		(menu.open_shelf(AudiusShelf) as AudiusShelf).field.text = own.sought


## Sorts by its column. Title and artist share one, there the words follow each other.
func _heading(what: String, wide: float) -> UI.Tap:
	var text := func() -> String:
		var n := Audio.own.size()
		return {"title": "Titel  ·  " + (str(n) if own.sought.strip_edges() == "" else "%d von %d" % [own.list.size(), n]),
			"artist": "Künstler", "album": "Album", "seconds": "Länge"}[what]
	var k := menu._key(Vector2(wide, AudiusShelf.HEAD), func(k: UI.Tap) -> void:
		var look := Look.now
		k.chosen = own.order == what
		var room := look.wide(text.call(), 22)
		if what == "title":
			k.custom_minimum_size.x = TrackTable.LEFT + room + 44.0
		var x := TrackTable.LEFT if what == "title" else k.size.x - 14.0 - room if what == "seconds" else 0.0
		look.write(k, Vector2(x, 25), text.call(), 22, look.dim.lerp(look.lit2, maxf(k.heat, k.on)))
		if k.chosen:
			UI.chevron(k, Vector2(x - 12.0 if what == "seconds" else x + room + 16.0, 18), 5.0, look.lit2, float(own.upwards)), own.sort_by.bind(what))
	k.alive = true
	if what == "artist":
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return k


class OwnTable:
	extends TrackTable

	func _count() -> int:
		return menu.own.list.size()

	func _which() -> int:
		return hash([menu.own.sought, menu.own.order, menu.own.upwards])

	func _near_end() -> void:
		pass

	func _instead() -> String:
		if Audio.own.is_empty():
			return "Noch leer. Zieh Musik oder ganze Ordner ins Fenster, oder drück %s O." % ("Cmd" if OS.get_name() == "macOS" else "Strg")
		return "Nichts davon in deiner Liste.  Eingabetaste: bei Audius suchen" if menu.own.list.is_empty() else ""

	func _below() -> String:
		return ""

	func _choose(i: int) -> void:
		menu.picked.emit({"own": Audio.own.find(menu.own.list[i])})

	func _keep(i: int) -> void:
		menu.own.remove(menu.own.list[i])

	func _paint_keep(k: UI.Tap, _i: int) -> void:
		var look := Look.now
		look.ring(k, k.size * 0.5, 17.0, look.faint.lerp(look.lit2, k.heat), 1.5, k.heat)
		UI.symbol(k, "minus", k.size * 0.5, 7.0, look.dim.lerp(look.ink, k.heat))

	func _paint(k: UI.Tap, i: int) -> void:
		var look := Look.now
		var path := menu.own.list[i]
		var t := menu.own.about(path)
		var trouble: String = "Nicht abspielbar" if t.trouble == "" and Audio.deck.is_refused(path) else t.trouble
		k.chosen = Audio.own_current >= 0 and Audio.own[Audio.own_current] == path
		_paint_line(k, i)
		if t.seconds > 0.0:
			var long := Audius.clock(t.seconds)
			look.write(k, Vector2(k.size.x - 14.0 - look.wide(long, 22), 37), long, 22, look.dim)
		var x := k.size.x - OwnShelf.LONG - OwnShelf.ALBUM
		_paint_names(k, t.title, trouble if trouble != "" else t.artist, x - LEFT - 16.0, trouble != "")
		look.write(k, Vector2(x, 26 if t.track > 0 else 37), look.fit(t.album, 22, look.text, OwnShelf.ALBUM - 16.0), 22, look.dim)
		if t.track > 0:
			look.write(k, Vector2(x, 50), "Titel %d" % t.track if t.disc == 0 else "CD %d, Titel %d" % [t.disc, t.track], 22, look.dim)
