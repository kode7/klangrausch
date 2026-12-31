class_name WorkshopPage
extends VBoxContainer
## The listener's own modules in the window: bring one, begin one, and what each of them is up to.
## Somebody else's module is a program, so there is a question before it is let in.

const ROW := 100.0

var menu: Menu
var shop: Workshop
var _ask := UI.column(12)
var _rest := UI.column(10)
var _roll := ScrollContainer.new()
var _list := UI.column(0)
var _said := _text("", Color.WHITE)  # the last thing that happened, if there is anything to say
var _sure := ""  # the one whose removal has been asked for
var _patience := 0.0


func _init(m: Menu) -> void:
	menu = m
	shop = m.modules.workshop
	add_theme_constant_override("separation", 10)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_head())
	add_child(_ask)
	add_child(_rest)
	_rest.add_child(_text("Module von anderen: ZIP-Datei oder Ordner ins Fenster ziehen. Eigene: „Neues Modul“ legt eins an, das schon läuft. Bei jedem Speichern siehst du sofort, was sich geändert hat."))
	var keys := UI.row(8)
	for way: Array in [["ZIP öffnen", menu.package_wanted.emit], ["Neues Modul", _begin], ["Ordner zeigen", func() -> void: OS.shell_open(ProjectSettings.globalize_path(Workshop.folder))],
			["Anleitung", func() -> void: OS.shell_open(Workshop.GUIDE)]]:
		var k := UI.word_key(way[0], Vector2(200, 50), way[1], 22)
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		k.mouse_entered.connect(menu.touched.emit)
		keys.add_child(k)
	_rest.add_child(keys)
	_rest.add_child(_said)
	_roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_roll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roll.add_child(_list)
	_rest.add_child(_roll)
	shop.changed.connect(_lay)
	_lay()


func _process(delta: float) -> void:
	_patience -= delta
	if _patience <= 0.0:
		_sure = ""
	_said.visible = shop.word != "" or shop.entries.is_empty()
	_said.text = shop.word if shop.word != "" else "Noch keins da."
	_said.modulate = Look.now.lit2 if shop.word != "" else Look.now.dim
	_roll.custom_minimum_size.y = minf(_list.get_combined_minimum_size().y, maxf(menu.body - 110.0, ROW * 2.4))


func _lay() -> void:
	for c in _ask.get_children() + _list.get_children():
		c.queue_free()
	_rest.visible = shop.offered.is_empty()
	if not shop.offered.is_empty():
		_ask_for(shop.offered)
	for e in shop.entries:
		_list.add_child(_entry(e))
	menu.modules.load_pictures(_known())


func _known() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in shop.entries:
		if e.info.has("stamp"):
			out.append(e.info)
	return out


# --- The question

func _ask_for(some: Array[Dictionary]) -> void:
	var good := some.filter(func(o: Dictionary) -> bool: return o.trouble == "")
	for o in some.slice(0, 5):
		var m: Dictionary = o.info
		if o.trouble != "":
			_ask.add_child(_text("%s lässt sich nicht einspielen. %s" % [m.get("name", (o.from as String).get_file()), o.trouble], Look.now.lit))
			continue
		var there := shop.entry(m.id)
		var stands := menu.modules.info(m.id)
		_ask.add_child(_text("„%s“ von %s, Version %s, %s%s" % [m.name, m.author, m.version, Licence.name_of(m.get("license", "")),
			". Ersetzt deine Fassung, die alte kommt in den Papierkorb" if not there.is_empty() else ". Läuft dann anstelle von „%s“, bis du es entfernst" % stands.name if not stands.is_empty() else ""], Look.now.ink))
	if some.size() > 5:
		_ask.add_child(_text("und %d weitere" % (some.size() - 5), Look.now.ink))
	if not good.is_empty():
		_ask.add_child(_text("Ein Modul ist ein Programm und darf alles, was Klangrausch darf: auch deine Dateien lesen und ins Netz gehen. Nimm es nur von jemandem, dem du vertraust. Ob es zu stark blitzt, hat hier niemand geprüft."))
		var reach := shop.reaches()
		if not reach.is_empty():
			_ask.add_child(_text("Im Code kommt vor: %s. Für Bilder zur Musik braucht es das nicht." % ", ".join(reach), Look.now.lit))
	var keys := UI.row(16)
	if not good.is_empty():
		keys.add_child(UI.word_key("Einspielen", Vector2(260, 60), shop.accept, 26))
	keys.add_child(UI.word_key("Lieber nicht" if not good.is_empty() else "Gut", Vector2(260, 60), shop.decline, 26))
	_ask.add_child(keys)


# --- What is there

func _head() -> Control:
	var line := UI.row(14)
	var name := menu._key(Vector2(200, 60), func(k: UI.Tap) -> void:
		Look.now.shine(k, Vector2(0, 42), "Eigene Module", 42, Look.now.lit, Look.now.title))
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name)
	for way: Array in [["grid", "Katalog", Menu.CATALOG], ["loop", "Zur Linie", Menu.LINE]]:
		line.add_child(menu._key(Vector2(150, 52), func(k: UI.Tap) -> void:
			var tone := Look.now.dim.lerp(Look.now.lit2, k.heat)
			UI.icon(k, way[0], Vector2(18, 28), 11.0, tone, k.heat)
			Look.now.write(k, Vector2(42, 35), way[1], 22, tone), menu.show_page.bind(way[2])))
	return line


func _text(what: String, color := Look.now.dim) -> Label:
	var l := Label.new()
	l.text = what
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 1100
	l.add_theme_font_override("font", Look.now.text)
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", color)
	return l


func _entry(e: Dictionary) -> Control:
	var line := UI.row(6)
	line.custom_minimum_size.y = ROW
	var m: Dictionary = e.info
	var works := func() -> bool: return shop.ready_made.has(e.id)
	var picture := menu._key(Vector2(140, ROW), func(k: UI.Tap) -> void:
		var r := Rect2(2, 6, 134, 84)
		k.draw_rect(r, Color("0a0618"))
		var seen: Texture2D = menu.modules.picture_of(m) if m.has("stamp") else null
		if seen:
			k.draw_texture_rect(seen, r, false)
		else:
			UI.icon(k, "swirl", r.get_center(), 20.0, Look.now.faint)
		Look.now.line(k, Look.now.field(r, 0.0), Look.now.faint, 2.0)
		if menu.modules_id(menu.shown) == e.id:
			menu.pulse(k, Vector2(12, 84)))
	picture.alive = true
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(picture)
	var words := UI.column(0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var name := _text(str(m.get("name", e.id)), Look.now.ink)
	name.add_theme_font_size_override("font_size", 26)
	name.custom_minimum_size.x = 200
	name.autowrap_mode = TextServer.AUTOWRAP_OFF
	name.clip_text = true
	words.add_child(name)
	var state: String = e.trouble.trim_suffix(".") if e.trouble != "" else "Hinweis: " + e.hint if e.hint != "" else "Version %s, läuft" % m.version
	if e.trouble != "" and works.call():
		state += ". Bis dahin läuft die Fassung davor"
	var said := _text(state, Look.now.lit if e.trouble != "" else Look.now.dim)
	said.custom_minimum_size.x = 200
	said.max_lines_visible = 2
	said.add_theme_constant_override("line_spacing", -2)
	words.add_child(said)
	line.add_child(words)
	if e.trouble == Workshop.PAUSE:
		line.add_child(_word(120, func() -> String: return "Nochmal", shop.pardon.bind(e.id)))
	if works.call():
		line.add_child(_word(110, func() -> String: return "Ansehen", func() -> void: menu.module_viewed.emit(menu.modules.info(e.id))))
		line.add_child(_word(134, func() -> String: return "Bild machen", menu.module_pictured.emit.bind(e.id)))
		line.add_child(_word(130, func() -> String: return "Weitergeben", _hand_out.bind(e.id)))
	line.add_child(_word(116, func() -> String: return "Wirklich?" if _sure == e.id else "Entfernen", _remove.bind(e.id)))
	return line


func _word(wide: float, text: Callable, action: Callable) -> UI.Tap:
	var k := menu._key(Vector2(wide, ROW), func(k: UI.Tap) -> void:
		var look := Look.now
		look.write(k, Vector2(0, 57), text.call(), 22, look.lit if text.call().ends_with("?") else look.dim.lerp(look.lit2, 0.45 + 0.55 * k.heat), look.text, wide, HORIZONTAL_ALIGNMENT_CENTER), action)
	k.alive = true
	return k


func _begin() -> void:
	var id := shop.begin_new()
	if id != "":
		OS.shell_open(ProjectSettings.globalize_path(Workshop.folder.path_join(id)))


func _hand_out(id: String) -> void:
	var file := shop.hand_out(id)
	if file != "":
		OS.shell_show_in_file_manager(file)


## The first press only asks.
func _remove(id: String) -> void:
	if _sure == id:
		menu.module_removed.emit(id)
	_sure = "" if _sure == id else id
	_patience = 4.0
