class_name PlaylistPage
extends VBoxContainer
## The page of the playlist that runs: its name, the order, when the next visual comes and what
## there is to hear. It decides nothing: every choice leaves through a signal of the menu.


var menu: Menu
var _naming: UI.Fold
var _line: LineEdit  # for its name, in the window
var _genres: UI.Fold
var _tracks: UI.Fold
var _gone: UI.Tap
var _sure := 0.0  # seconds left to confirm the removal


func _init(m: Menu) -> void:
	menu = m
	add_theme_constant_override("separation", 0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_head())
	var pad := UI.column(8)
	if menu.flat:
		_line = UI.typed_field(_list().name, "Name der Playlist", func(what: String) -> void: menu.list_set.emit("name", what), _name_done)
		_line.max_length = Playlists.LONGEST
		pad.add_child(_line)
	else:
		pad.add_child(menu.field(func() -> String: return _list().name, "Name der Playlist"))
		pad.add_child(UI.keyboard(_typed, "Fertig"))
	_naming = UI.Fold.new(UI.inset(pad, 0, 14))
	add_child(_naming)
	add_child(_choice("Reihenfolge", [["Wie auf der Linie", "shuffle", false], ["Zufällig", "shuffle", true]]))
	var next := _row("Nächstes Visual")
	next.add_child(menu.pill("Von Hand", func() -> bool: return not menu.auto, func() -> void: menu.auto_set.emit(false), true))
	for c: Array in [["Nach Zeit", false], ["Mit jedem Titel", true]]:
		next.add_child(menu.pill(c[0], func() -> bool: return menu.auto and _list().by_track == c[1], func() -> void:
			menu.list_set.emit("by_track", c[1])
			menu.auto_set.emit(true), true))
	add_child(next.get_parent())
	if Audius.available():
		var music := _row("Musik")
		music.add_child(_music_pill("Frei wählen", func() -> bool: return _list().music == Playlists.FREE, func() -> String: return Playlists.FREE, true))
		music.add_child(_music_pill("Genre von Audius", func() -> bool: return Playlists.genre(_list().music) >= 0,
			func() -> String: return _list().music if Playlists.genre(_list().music) >= 0 else Audius.SHELVES[0][0], true))
		music.add_child(_music_pill("Feste Titel", func() -> bool: return _list().music == Playlists.TRACKS, func() -> String: return Playlists.TRACKS, true))
		add_child(music.get_parent())
		var pills: Array[UI.Tap] = []
		for s: Array in Audius.SHELVES:
			pills.append(_music_pill(s[0], func() -> bool: return _list().music == s[0], func() -> String: return s[0]))
		_genres = UI.Fold.new(UI.inset(Menu.two_rows(pills), 0, 8), Playlists.genre(_list().music) >= 0)
		add_child(_genres)
		var kept := UI.row(16)
		kept.add_child(_said())
		kept.add_child(UI.word_key("Titel aussuchen", Vector2(230, 48), menu.choose_tracks, 22))
		_tracks = UI.Fold.new(UI.inset(kept, 0, 8), _list().music == Playlists.TRACKS)
		add_child(_tracks)


func _list() -> Dictionary:
	return menu.playlists.now


func _process(delta: float) -> void:
	_sure = maxf(_sure - delta, 0.0)
	if _naming.open and menu.section < 0:  # the sheet was shut without "Fertig"
		_name_done()
	if _gone:
		_gone.visible = not _naming.open  # the keyboard has a key of that name
	if _genres:
		_genres.open = Playlists.genre(_list().music) >= 0 and not _naming.open
		_tracks.open = _list().music == Playlists.TRACKS and not _naming.open


func _head() -> Control:
	var line := UI.row(14)
	var name := menu._key(Vector2(200, 72), func(k: UI.Tap) -> void:
		var look := Look.now
		look.shine(k, Vector2(0, 46), look.fit(_list().name, 42, look.title, k.size.x), 42, look.lit, look.title))
	name.alive = true
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name)
	line.add_child(_word(186, func() -> String: return "Fertig" if _naming.open else "Umbenennen", "pencil", func() -> void: _name_done() if _naming.open else _name()))
	if menu.playlists.all.size() > 1:
		_gone = _word(196, func() -> String: return "Wirklich löschen?" if _sure > 0.0 else "Löschen", "", _remove)
		line.add_child(_gone)
	line.add_child(_word(150, func() -> String: return "Zur Linie", "loop", func() -> void:
		_name_done()
		menu.show_page(Menu.LINE)))
	return line


func _word(wide: float, text: Callable, icon: String, action: Callable) -> UI.Tap:
	var k := menu._key(Vector2(wide, 52), func(k: UI.Tap) -> void:
		var look := Look.now
		var tone := look.dim.lerp(look.lit2, k.heat)
		var left := 0.0
		if icon != "":
			UI.icon(k, icon, Vector2(18, 28), 11.0, tone, k.heat)
			left = 40.0
		look.write(k, Vector2(left, 35), text.call(), 22, look.lit if text.call().ends_with("?") else tone), action)
	k.alive = true
	return k


func _exit_tree() -> void:
	_name_done()


func _name() -> void:
	_naming.open = true
	if _line:
		_naming.throw_open()
		_line.grab_focus()
		_line.select_all()


func _name_done() -> void:
	_naming.open = false
	if (_list().name as String).strip_edges() == "":
		menu.list_set.emit("name", "Playlist")


func _typed(what: String) -> void:
	var name: String = _list().name
	match what:
		"\b": menu.list_set.emit("name", name.left(-1))
		"\n": _name_done()
		_: menu.list_set.emit("name", (name + what).left(Playlists.LONGEST))


## The first press only asks.
func _remove() -> void:
	if _sure > 0.0:
		menu.list_removed.emit()
		menu.show_page(Menu.LINE)
	else:
		_sure = 4.0


func _row(text: String) -> HBoxContainer:
	var line := menu.labelled(text)
	UI.inset(line, 0, 8)
	return line


func _choice(text: String, choices: Array) -> Control:
	var line := _row(text)
	for c: Array in choices:
		line.add_child(menu.pill(c[0], func() -> bool: return _list()[c[1]] == c[2], func() -> void: menu.list_set.emit(c[1], c[2]), true))
	return line.get_parent()


func _music_pill(text: String, active: Callable, value: Callable, even := false) -> UI.Tap:
	return menu.pill(text, active, func() -> void: menu.list_set.emit("music", value.call()), even)


func _said() -> Control:
	var k := menu._key(Vector2(200, 48), func(k: UI.Tap) -> void:
		var n: int = _list().tracks.size()
		var text := "Noch kein Titel. Unter Audius legt das Plus neben einem Titel ihn hierher." if n == 0 else "1 Titel in dieser Playlist" if n == 1 else "%d Titel, mehr passen nicht hinein" % n if n >= Playlists.MOST_TRACKS else "%d Titel in dieser Playlist" % n
		Look.now.write(k, Vector2(218, 32), text, 22, Look.now.dim, Look.now.text, k.size.x - 218))
	k.alive = true
	k.mouse_filter = Control.MOUSE_FILTER_IGNORE
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return k
