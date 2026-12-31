class_name Gallery
extends Control
## The catalog in the menu: every module with its picture. Above, the chosen one with what
## there is to know about it, below all of them. The page in the browser looks the same.
## It decides nothing: "Ansehen" leaves as menu.module_viewed. In the window the first card leads to
## the modules of one's own.

const AREA := Vector2(1108, 556)
const PICTURE := Rect2(2, 2, 384, 240)
const TEXT := 420.0
const SHELF := 256.0
const CARD := Vector2(152, 138)
const ACROSS := 7
const PAGE := 14

var menu: Menu
var chosen := ""
var _all: Array[Dictionary] = []
var _cards: Array[UI.Tap] = []
var _pages: Array[UI.Tap] = []
var _view: UI.Tap
var _page := 0
var _first := 0  # cards before the first module
var _away: UI.Tap
var _sure := 0.0  # seconds left to confirm that it goes


func build() -> void:
	custom_minimum_size = AREA
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_first = 1 if menu.flat else 0
	for n in PAGE:
		var k := menu._key(CARD, _paint_card.bind(n), func() -> void: _choose(n))
		k.alive = true
		k.position = Vector2(n % ACROSS * (AREA.x - CARD.x) / (ACROSS - 1), SHELF + n / ACROSS * (CARD.y + 6.0))
		_cards.append(k)
	for by: int in [-1, 1]:
		_pages.append(menu._key(Vector2(52, 44), func(k: UI.Tap) -> void:
			UI.chevron_side(k, k.size * 0.5, 9.0, Look.now.dim.lerp(Look.now.lit2, k.heat), by), func() -> void: _turn(by)))
		_pages[-1].position = Vector2(AREA.x - 122.0 + 35.0 * (by + 1), 194)
	_view = menu._key(Vector2(184, 52), _paint_view, func() -> void: menu.module_viewed.emit(_now()))
	_view.position = Vector2(TEXT, 190)
	var on := menu._key(Vector2(236, 52), _paint_on, _switch_on)
	on.position = Vector2(TEXT + 198, 190)
	_away = menu._key(Vector2(112, 52), func(k: UI.Tap) -> void:
		var look := Look.now
		look.write(k, Vector2(0, 33), "Wirklich?" if _sure > 0.0 else "Entfernen", 22, look.lit if _sure > 0.0 else look.dim.lerp(look.lit2, k.heat)), _remove)
	_away.alive = true
	_away.position = Vector2(TEXT + 446, 190)
	var back := menu._key(Vector2(166, 44), func(k: UI.Tap) -> void:
		var tone := Look.now.dim.lerp(Look.now.lit2, k.heat)
		UI.icon(k, "loop", Vector2(22, 22), 11.0, tone, k.heat)
		Look.now.write(k, Vector2(46, 29), "Zur Linie", 22, tone), func() -> void: menu.show_page(Menu.LINE))
	back.position = Vector2(AREA.x - 150, 0)
	for k: UI.Tap in _cards + _pages + [_view, on, back, _away]:
		k.size = k.custom_minimum_size
		add_child(k)
	stock()


## What is here and what the catalog has, the newest of each. Those that ran out stay to be seen.
func stock() -> void:
	var best := {}
	for id: String in menu.modules.ids():
		best[id] = menu.modules.info(id)
	for m in menu.modules.catalog:
		if not best.has(m.id) or not best[m.id].has("own") and (Modules.newer(m.version, best[m.id].version) and (not Modules.expired(m) or Modules.expired(best[m.id]))):
			best[m.id] = m
	_all.assign(best.values())
	_all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.published > b.published or (a.published == b.published and a.name.naturalnocasecmp_to(b.name) < 0))
	if not best.has(chosen):
		chosen = menu.modules_id(menu.shown) if best.has(menu.modules_id(menu.shown)) else (_all[0].id if not _all.is_empty() else "")
		_page = (maxi(_all.find_custom(func(m: Dictionary) -> bool: return m.id == chosen), 0) + _first) / PAGE
	_page = clampi(_page, 0, _pages_there() - 1)
	menu.modules.load_pictures(_all)
	_deal()


func _pages_there() -> int:
	return maxi(ceili((_all.size() + _first) / float(PAGE)), 1)


## Which module a card shows; -1 is the way to one's own.
func _on_card(n: int) -> int:
	return _page * PAGE + n - _first


func _deal() -> void:
	for n in PAGE:
		_cards[n].visible = _on_card(n) < _all.size()
	for k in _pages:
		k.visible = _pages_there() > 1
	queue_redraw()


func _turn(by: int) -> void:
	_page = posmod(_page + by, _pages_there())
	_deal()


func _choose(n: int) -> void:
	if _on_card(n) < 0:
		menu.show_page(Menu.OWN)
		return
	_sure = 0.0
	chosen = _all[_on_card(n)].id
	menu.trouble = ""
	menu.looked_at = chosen
	queue_redraw()
	if menu.flat and menu.modules.has(_now()):  # the visual plays beside the leaf: it is its own preview
		menu.module_viewed.emit(_now())


func _now() -> Dictionary:
	for m in _all:
		if m.id == chosen:
			return m
	return {}


func _place(m: Dictionary) -> int:
	return menu.ids.find(m.get("id", ""))


func _process(delta: float) -> void:
	_sure = maxf(_sure - delta, 0.0)
	_away.visible = _now().has("pack") and menu.fetching == ""
	_view.disabled = _now().is_empty() or Modules.expired(_now()) or menu.fetching != ""
	queue_redraw()


## The first press only asks.
func _remove() -> void:
	if _sure > 0.0:
		menu.module_removed.emit(chosen)
		_sure = 0.0
	else:
		_sure = 4.0


## Into the line, or out of it. The last station stays.
func _switch_on() -> void:
	var i := _place(_now())
	if i < 0:
		return
	var fresh := menu.line.duplicate()
	if i not in fresh:
		fresh.append(i)
	elif fresh.size() > 1:
		fresh.erase(i)
	menu.line_laid.emit(fresh)


# --- Drawing

func _draw() -> void:
	var look := Look.now
	var m := _now()
	if m.is_empty():
		return
	var picture: Texture2D = menu.modules.picture_of(m)
	draw_rect(PICTURE, Color("0a0618"))
	if picture:
		draw_texture_rect(picture, PICTURE, false, Color(0.45, 0.45, 0.5) if Modules.expired(m) else Color.WHITE)
	else:
		UI.icon(self, "swirl", PICTURE.get_center(), 44.0, look.faint)
	look.line(self, look.field(PICTURE, 0.0), look.lit2, 2.0, 0.6)
	look.shine(self, Vector2(TEXT, 40), look.fit(m.name, 42, look.title, 510.0), 42, look.lit, look.title)
	var font := look.text
	var tall := func(points: int, lines: int) -> float:
		return font.get_multiline_string_size(m.description, HORIZONTAL_ALIGNMENT_LEFT, AREA.x - TEXT, points, lines).y
	var points := 22  # smaller only if three lines are not enough
	while points > 17 and tall.call(points, -1) > tall.call(points, 3):
		points -= 1
	draw_multiline_string(font, Vector2(TEXT, 78), m.description, HORIZONTAL_ALIGNMENT_LEFT, AREA.x - TEXT, points, 3, look.ink)
	var facts := "%s   ·   Version %s   ·   %s" % [Licence.by(m), m.version, _day(m.published)]
	facts += "   ·   " + Licence.name_of(m.get("license", ""))
	if m.expires != null:
		facts += "   ·   %s %s" % ["abgelaufen am" if Modules.expired(m) else "läuft ab am", _day(m.expires)]
	look.write(self, Vector2(TEXT, 170), facts, 22, look.dim, look.text, AREA.x - TEXT)
	if menu.trouble != "":
		look.write(self, Vector2(2, AREA.y - 4), menu.trouble, 22, look.lit, look.text, AREA.x)


static func _day(date: String) -> String:
	var p := date.split("-")
	return "%d.%d.%s" % [int(p[2]), int(p[1]), p[0]]


func _paint_view(k: UI.Tap) -> void:
	var look := Look.now
	var m := _now()
	var word := "Ansehen"
	if menu.fetching != "":
		word = "Wird geholt …"
	elif not m.is_empty() and Modules.expired(m):
		word = "Abgelaufen"
	elif menu.shown >= 0 and _place(m) == menu.shown and menu.modules.has(m):
		word = "Läuft gerade"
	var r := Rect2(Vector2.ONE * 3.0, k.size - Vector2.ONE * 6.0)
	var tone := look.faint if k.disabled else look.lit
	look.fill(k, r, Color(tone, 0.18 + 0.25 * k.heat), 10.0)
	look.line(k, look.field(r, 10.0), tone, 2.0, 0.0 if k.disabled else 0.5 + 0.5 * k.heat)
	look.write(k, Vector2(0, 34), word, 23, look.dim if k.disabled else look.ink, look.strong, k.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	k.alive = true


func _paint_on(k: UI.Tap) -> void:
	var look := Look.now
	k.alive = true
	var i := _place(_now())
	if i < 0:
		look.write(k, Vector2(10, 33), "Noch nicht geholt", 22, look.dim)
		return
	k.chosen = i in menu.line
	look.write(k, Vector2(10, 33), "In der Linie", 22, look.dim.lerp(look.ink, maxf(k.heat, k.on * 0.6)))
	UI.switch(k, Vector2(178, 26), k.on)


func _paint_card(k: UI.Tap, n: int) -> void:
	var at := _on_card(n)
	if at >= _all.size():
		return
	var look := Look.now
	if at < 0:
		_paint_own(k)
		return
	var m := _all[at]
	var i := _place(m)
	var old := Modules.expired(m)
	var r := Rect2(2, 2, CARD.x - 4, 84)
	k.chosen = m.id == chosen
	k.draw_rect(r, Color("0a0618"))
	var picture: Texture2D = menu.modules.picture_of(m)
	if picture:
		k.draw_texture_rect(picture, r, false, Color(0.32, 0.32, 0.36) if old else Color.WHITE * lerpf(0.72, 1.0, maxf(k.heat, k.on)))
	else:
		UI.icon(k, "swirl", r.get_center(), 18.0, look.faint)
	look.line(k, look.field(r, 0.0), look.faint.lerp(look.lit2, k.heat).lerp(look.lit, k.on), 2.0, maxf(k.heat, k.on))
	UI.mark(k, Vector2(r.get_center().x, r.end.y - 9.0), look.lit)
	var word := ""
	if old:
		word = "Abgelaufen"
	elif i < 0:
		word = "Neu"
	elif not menu.modules.has(m):
		word = "Neue Fassung"
	elif m.has("own"):
		word = "Eigenes"
	if word != "":
		var wide := look.wide(word, 20) + 12.0
		k.draw_rect(Rect2(CARD.x - 2 - wide, 2, wide, 26), Color("0a0618", 0.85))
		look.write(k, Vector2(CARD.x + 4 - wide, 22), word, 20, look.dim if old else look.lit2)
	if i >= 0 and i == menu.shown:
		k.draw_rect(Rect2(6, 54, 36, 30), Color("0a0618", 0.85))
		menu.pulse(k, Vector2(12, 80))
	var words: PackedStringArray = [m.name]
	if look.wide(m.name, 22) > CARD.x - 2:
		words = (m.name as String).replace("-", "- ").split(" ", true, 1)
	for line in words.size():
		look.write(k, Vector2(2, 108 + line * 24), words[line], 22, look.dim.lerp(look.ink, maxf(k.heat, k.on)),
			look.strong if k.chosen else look.text, CARD.x - 2)


func _paint_own(k: UI.Tap) -> void:
	var look := Look.now
	var r := Rect2(2, 2, CARD.x - 4, 84)
	var tone := look.dim.lerp(look.lit2, k.heat)
	look.fill(k, r, look.tile.lerp(look.tile_hot, k.heat), 0.0)
	look.line(k, look.field(r, 0.0), look.faint.lerp(look.lit2, k.heat), 2.0, k.heat)
	UI.symbol(k, "plus", r.get_center(), 16.0, tone)
	for line in 2:
		look.write(k, Vector2(2, 108 + line * 24), ["Eigene", "Module"][line], 22, look.dim.lerp(look.ink, k.heat))
