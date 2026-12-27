class_name AudiusShelf
extends VBoxContainer
## The field in the menu that shows Audius: the search, the genres, and below them the tracks as
## a table, a keyboard or the filters.

enum { LIST, SEARCH, FILTER }
const HEAD := 34.0  # titles of the columns
const COLUMNS: Array[Array] = [["plays", "Gehört", 100.0], ["hearts", "Herzen", 94.0], ["comments", "Komm.", 88.0],
	["bpm", "BPM", 66.0], ["seconds", "Länge", 90.0], ["date", "Datum", 104.0]]

var menu: Menu
var audius: Audius
var page := LIST
var table: TrackTable
var field: Control
var _fresh := false  # the first letter replaces the last search
var _genres: Control
var _body := Control.new()


func _init(m: Menu) -> void:
	menu = m
	audius = m.audius
	add_theme_constant_override("separation", 10)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := UI.row(8)
	field = _typed_field() if menu.flat else _field()
	top.add_child(field)
	top.add_child(_filter_key())
	add_child(top)
	var pills: Array[UI.Tap] = [menu.pill("Playlist", func() -> bool: return audius.shelf == Audius.KEPT, func() -> void:
		audius.browse_kept(menu.playlists.now.tracks)
		turn(LIST))]
	for i in Audius.SHELVES.size():
		pills.append(menu.pill(Audius.SHELVES[i][0], func() -> bool: return audius.shelf == i, func() -> void:
			audius.browse(i)
			turn(LIST)))
	_genres = Menu.two_rows(pills)
	add_child(_genres)
	_body.clip_contents = true
	add_child(_body)
	turn(LIST)


func _process(_delta: float) -> void:
	_measure()


## The filters need the room of the genres as well in a small window. The leaf stays as high as it is.
func _measure() -> void:
	_genres.visible = page != FILTER
	_body.custom_minimum_size.y = menu.body + (58.0 if page == FILTER else -52.0)


## To the tracks, the keyboard or the filters.
func turn(to: int) -> void:
	page = to
	_measure()
	table = null
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var what: Control
	match to:
		LIST: what = _list()
		SEARCH: what = UI.keyboard(_typed, "Suchen")
		FILTER: what = _filters()
	_body.add_child(what)
	what.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# --- Search

func _typed_field() -> Control:
	return UI.typed_field(audius.words, "Titel oder Künstler suchen", func(what: String) -> void: audius.words = what.left(80), func() -> void:
		if audius.words.strip_edges() != "":
			audius.search()
			turn(LIST), "search")


func _field() -> UI.Tap:
	var k := menu._key(Vector2(200, 56), func(k: UI.Tap) -> void:
		var look := Look.now
		k.chosen = page == SEARCH or audius.shelf == -1 and audius.words != ""
		var r := Rect2(Vector2(2, 2), k.size - Vector2(4, 4))
		var tone := look.faint.lerp(look.lit2, maxf(k.heat * 0.7, k.on))
		look.fill(k, r, look.tile.lerp(look.tile_hot, k.heat), 10.0)
		look.line(k, look.field(r, 10.0), tone, 1.5, maxf(k.heat * 0.5, k.on * 0.6))
		UI.icon(k, "search", Vector2(32, 28), 11.0, look.dim.lerp(look.lit2, maxf(k.heat, k.on)), k.on)
		var s := audius.words
		while look.wide(s, 26) > k.size.x - 100.0:
			s = s.substr(1)  # the end is what is being written
		look.write(k, Vector2(62, 38), s if s != "" else "Titel oder Künstler suchen", 26, look.ink if k.chosen and s != "" and not (page == SEARCH and _fresh) else look.dim)
		if page == SEARCH and fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.6:
			k.draw_rect(Rect2(66 + look.wide(s, 26), 14, 2, 30), look.lit), func() -> void:
		_fresh = true
		turn(LIST if page == SEARCH else SEARCH))
	k.alive = true
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return k


func _typed(what: String) -> void:
	if _fresh and what != "\n":
		audius.words = ""
	_fresh = false
	match what:
		"\b": audius.words = audius.words.left(-1)
		"\n":
			if audius.words.strip_edges() != "":
				audius.search()
				turn(LIST)
		_: audius.words = (audius.words + what).left(80)


# --- Filters

func _filter_key() -> UI.Tap:
	var k := menu._key(Vector2(190, 56), func(k: UI.Tap) -> void:
		var look := Look.now
		k.chosen = page == FILTER
		var n := audius.sieve.size()
		var strong := maxf(k.heat * 0.7, maxf(k.on, float(n > 0)))
		var r := Rect2(Vector2(2, 2), k.size - Vector2(4, 4))
		look.fill(k, r, look.tile.lerp(look.tile_hot, maxf(k.heat, k.on)), 10.0)
		look.line(k, look.field(r, 10.0), look.faint.lerp(look.lit2, strong), 1.5, strong * 0.6)
		UI.icon(k, "sliders", Vector2(34, 28), 11.0, look.dim.lerp(look.lit2, strong), 0.0)
		look.write(k, Vector2(62, 37), "Filter" if n == 0 else "Filter  ·  %d" % n, 24, look.dim.lerp(look.ink, maxf(strong, 0.4)))
		UI.mark(k, Vector2(96, 46), look.lit2, 28.0),
		func() -> void: turn(LIST if page == FILTER else FILTER))
	k.alive = true
	return k


func _filters() -> Control:
	var col := UI.column(8)
	if audius.has_span():
		var line := menu.labelled("Zeitraum")
		for s: Array in Audius.SPANS:
			line.add_child(menu.pill(s[0], func() -> bool: return audius.span == s[1], func() -> void: audius.set_span(s[1]), true))
		col.add_child(line)
	for what: String in Audius.SIEVES:
		var line := menu.labelled(Audius.SIEVES[what][0])
		var choices: Array = Audius.SIEVES[what][1]
		for i in choices.size():
			line.add_child(menu.pill(choices[i][0], func() -> bool: return audius.sieve.get(what, 0) == i, func() -> void: audius.narrow(what, i), true))
		col.add_child(line)
	var last := UI.row(16)
	var said := menu._key(Vector2(200, 48), func(k: UI.Tap) -> void:
		Look.now.write(k, Vector2(0, 32), "Titel:  " + _count(), 22, Look.now.dim))
	said.alive = true
	said.mouse_filter = Control.MOUSE_FILTER_IGNORE
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	last.add_child(said)
	last.add_child(UI.word_key("Zurücksetzen", Vector2(200, 48), func() -> void:
		audius.sieve.clear()
		audius.set_span("month")
		audius._sift_again(), 22))
	last.add_child(UI.word_key("Titel zeigen", Vector2(200, 48), turn.bind(LIST), 22))
	col.add_child(last)
	return col


func _count() -> String:
	return ("" if audius.sieve.is_empty() else "%d von " % audius.list.size()) + str(audius.all.size()) + (", lädt weiter …" if audius.loading else "")


# --- The table

func _list() -> Control:
	var all := Control.new()
	var head := UI.row(0)
	head.size = Vector2(100, HEAD)
	var title := _heading("title", 0.0)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	for c in COLUMNS:
		head.add_child(_heading(c[0], c[2]))
	all.add_child(head)
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	head.offset_right = -TrackTable.KEEP - TrackTable.BAR
	table = TrackTable.new(menu)
	all.add_child(table)
	table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	table.offset_top = HEAD
	return all


## Sorts by its column.
func _heading(what: String, wide: float) -> UI.Tap:
	var k := menu._key(Vector2(wide, HEAD), func(k: UI.Tap) -> void:
		var look := Look.now
		k.chosen = audius.order == what
		var tone := look.dim.lerp(look.lit2, maxf(k.heat, k.on))
		var text := "Titel  ·  " + _count() if what == "title" else COLUMNS[COLUMNS.find_custom(func(c: Array) -> bool: return c[0] == what)][1] as String
		var x := TrackTable.LEFT if what == "title" else k.size.x - 14.0 - look.wide(text, 22)
		look.write(k, Vector2(x, 25), text, 22, tone)
		if k.chosen:
			var at := Vector2(x + look.wide(text, 22) + 16.0 if what == "title" else x - 12.0, 18)
			UI.chevron(k, at, 5.0, look.lit2, float(audius.upwards)), audius.sort_by.bind(what))
	k.alive = true
	return k
