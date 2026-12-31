class_name UI
extends RefCounted
## The parts the menu is made of. How they look comes from Look.now.


## Something to press. `paint` draws it and gets the key itself: `heat` rises while it is
## pointed at, `on` while it is the chosen one.
class Tap:
	extends BaseButton
	var paint: Callable
	var chosen := false
	var alive := false  # redrawn every frame
	var heat := 0.0
	var on := 0.0

	func _init(area: Vector2, painter: Callable, action := Callable()) -> void:
		custom_minimum_size = area
		focus_mode = Control.FOCUS_NONE
		paint = painter
		if action.is_valid():
			pressed.connect(action)

	func _process(delta: float) -> void:
		var h := move_toward(heat, 1.0 if is_hovered() and not disabled else 0.0, delta * 8.0)
		var o := move_toward(on, 1.0 if chosen else 0.0, delta * 5.0)
		if h != heat or o != on or alive:
			heat = h
			on = o
			queue_redraw()

	func _draw() -> void:
		paint.call(self)


## Unfolds what is inside by growing, and takes no room while closed.
class Fold:
	extends Control
	var open := false
	var inside: Control
	var _amount := 0.0

	func _init(content: Control, opened := false) -> void:
		inside = content
		open = opened
		_amount = 1.0 if open else 0.0
		clip_contents = true
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(content)
		_lay()
		content.minimum_size_changed.connect(_lay)  # what is inside may finish later, or change

	## Without the gliding.
	func throw_open() -> void:
		open = true
		_amount = 1.0
		_lay()

	func _process(delta: float) -> void:
		var goal := 1.0 if open else 0.0
		if _amount != goal:
			_amount = move_toward(_amount, goal, delta / 0.32)
			_lay()
		inside.size.x = size.x

	func _lay() -> void:
		var eased := 1.0 - pow(1.0 - _amount, 3.0) if open else pow(_amount, 3.0)
		var full := inside.get_combined_minimum_size().y
		visible = _amount > 0.0
		inside.size = Vector2(size.x, full)
		custom_minimum_size.y = full * eased
		inside.modulate.a = clampf(eased * 1.6 - 0.6, 0.0, 1.0)


## One line of text that travels when it is too long, like the display in a train.
class Ticker:
	extends Control
	var text := "":
		set(v):
			if v != text:
				text = v
				_clock = 0.0
				queue_redraw()
	var points := 30
	var second := false  # quieter than the line above it
	var _clock := 0.0

	func _init(area: Vector2, font_size: int) -> void:
		custom_minimum_size = area
		size = area
		points = font_size
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if Look.now.wide(text, points) > size.x:
			_clock += delta
			queue_redraw()

	func _draw() -> void:
		var look := Look.now
		var y := size.y * 0.5 + points * 0.36
		var tone := look.ink if not second else look.lit2
		var long := look.wide(text, points)
		if long <= size.x:
			look.write(self, Vector2(0, y), text, points, tone)
			return
		var lap := long + 90.0
		var x := fposmod(maxf(_clock - 2.5, 0.0) * 46.0, lap)
		look.write(self, Vector2(-x, y), text, points, tone)
		look.write(self, Vector2(lap - x, y), text, points, tone)


static func column(gap: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	return box


static func row(gap: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	return box


static func inset(content: Control, x: int, y: int) -> MarginContainer:
	var m := MarginContainer.new()
	for side: String in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, x)
	for side: String in ["top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, y)
	m.add_child(content)
	return m


## A plain key with a word on it.
static func word_key(text: String, area: Vector2, action: Callable, size := 24) -> Tap:
	var key := Tap.new(area, func(k: Tap) -> void:
		var look := Look.now
		var r := Rect2(Vector2.ONE * 2.0, k.size - Vector2.ONE * 4.0)
		look.fill(k, r, look.tile.lerp(look.tile_hot, k.heat), 10.0)
		look.line(k, look.field(r, 10.0), look.faint.lerp(look.lit2, k.heat), 1.5, k.heat)
		look.write(k, Vector2(0, k.size.y * 0.5 + size * 0.36), k.get_meta("text"), size,
			look.ink, look.text, k.size.x, HORIZONTAL_ALIGNMENT_CENTER), action)
	key.set_meta("text", text)
	return key


## A line of text for a real keyboard. Caret, selection, clipboard and accents come from LineEdit.
static func typed_field(text: String, hint: String, changed: Callable, done: Callable, icon_name := "") -> LineEdit:
	var look := Look.now
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = hint
	e.context_menu_enabled = false
	e.custom_minimum_size = Vector2(200, 56)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.add_theme_font_override("font", look.text)
	e.add_theme_font_size_override("font_size", 26)
	for part: Array in [["font_color", look.ink], ["font_placeholder_color", look.dim], ["caret_color", look.lit], ["selection_color", Color(look.lit2, 0.35)]]:
		e.add_theme_color_override(part[0], part[1])
	var pad := StyleBoxEmpty.new()
	pad.content_margin_left = 62 if icon_name != "" else 20
	pad.content_margin_right = 20
	for state: String in ["normal", "focus", "read_only"]:
		e.add_theme_stylebox_override(state, pad)
	var back := Control.new()
	back.show_behind_parent = true
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	e.add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.draw.connect(func() -> void:
		var on := float(e.has_focus())
		var r := Rect2(Vector2(2, 2), back.size - Vector2(4, 4))
		look.fill(back, r, look.tile, 10.0)
		look.line(back, look.field(r, 10.0), look.faint.lerp(look.lit2, on), 1.5, on * 0.6)
		if icon_name != "":
			icon(back, icon_name, Vector2(32, 28), 11.0, look.dim.lerp(look.lit2, on), on))
	e.focus_entered.connect(back.queue_redraw)
	e.focus_exited.connect(back.queue_redraw)
	e.text_changed.connect(changed)
	e.editing_toggled.connect(func(on: bool) -> void:
		if not on and e.has_focus():  # Esc: without this the next letters would be shortcuts
			e.release_focus())
	e.text_submitted.connect(func(_said: String) -> void:
		e.release_focus()
		done.call())
	return e


## Emits single characters, or "\b" / "\n", to `typed`. `done` is what the last key says.
static func keyboard(typed: Callable, done := "Enter") -> VBoxContainer:
	var box := column(6)
	var letters: Array[Tap] = []
	var shift := [false]
	for line: String in ["1234567890-_", "qwertzuiopü@", "asdfghjklöä.", "yxcvbnm,/:?&"]:
		var h := row(6)
		for ch in line:
			var b := word_key(ch, Vector2(40, 56), Callable(), 27)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.pressed.connect(func() -> void: typed.call(b.get_meta("text")))
			letters.append(b)
			h.add_child(b)
		box.add_child(h)
	var last := row(6)
	last.add_child(word_key("Umschalt", Vector2(170, 56), func() -> void:
		shift[0] = not shift[0]
		for b in letters:
			var t: String = b.get_meta("text")
			b.set_meta("text", t.to_upper() if shift[0] else t.to_lower())
			b.queue_redraw()))
	var space := word_key("Leerzeichen", Vector2(200, 56), func() -> void: typed.call(" "))
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	last.add_child(space)
	last.add_child(word_key("Löschen", Vector2(150, 56), func() -> void: typed.call("\b")))
	last.add_child(word_key(done, Vector2(150, 56), func() -> void: typed.call("\n")))
	box.add_child(last)
	return box


## Symbols, drawn around `at` with half-width `r`.
static func symbol(c: CanvasItem, what: String, at: Vector2, r: float, color: Color) -> void:
	match what:
		"play":
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.62, -0.9) * r,
				at + Vector2(0.98, 0) * r, at + Vector2(-0.62, 0.9) * r]), color)
		"pause":
			for x: float in [-0.68, 0.18]:
				c.draw_rect(Rect2(at + Vector2(x, -0.85) * r, Vector2(0.5, 1.7) * r), color)
		"next", "back":
			var s := 1.0 if what == "next" else -1.0
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.8 * s, -0.8) * r,
				at + Vector2(0.5 * s, 0) * r, at + Vector2(-0.8 * s, 0.8) * r]), color)
			c.draw_line(at + Vector2(0.72 * s, -0.8) * r, at + Vector2(0.72 * s, 0.8) * r, color, r * 0.24, true)
		"close":
			for s: float in [-1.0, 1.0]:
				c.draw_line(at + Vector2(-0.7, -0.7 * s) * r, at + Vector2(0.7, 0.7 * s) * r, color, 2.5, true)
		"minus", "plus":
			c.draw_line(at + Vector2(-0.8, 0) * r, at + Vector2(0.8, 0) * r, color, 3.0, true)
			if what == "plus":
				c.draw_line(at + Vector2(0, -0.8) * r, at + Vector2(0, 0.8) * r, color, 3.0, true)
		"speaker":
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.9, -0.38) * r, at + Vector2(-0.4, -0.38) * r, at + Vector2(0.15, -0.9) * r,
				at + Vector2(0.15, 0.9) * r, at + Vector2(-0.4, 0.38) * r, at + Vector2(-0.9, 0.38) * r]), color)
		"full", "small":  # the corners point out, or back in
			for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var tip := 1.0 if what == "full" else 0.35
				var end := 0.35 if what == "full" else 1.0
				c.draw_polyline(PackedVector2Array([at + s * Vector2(end, tip) * r, at + s * tip * r, at + s * Vector2(tip, end) * r]), color, 2.5, true)


## Pictograms of thin glowing tubes. Some live: the bars follow the music and the
## swirl turns with it.
static func icon(c: CanvasItem, what: String, at: Vector2, r: float, color: Color, power := 0.0) -> void:
	var look := Look.now
	var w := 2.6
	var arc := func(centre: Vector2, radius: float, from: float, to: float) -> void:
		var p := PackedVector2Array()
		for i in 25:
			p.append(at + (centre + Vector2.from_angle(lerpf(from, to, i / 24.0)) * radius) * r)
		look.line(c, p, color, w, power)
	var path := func(points: Array) -> void:
		var p := PackedVector2Array()
		for q: Vector2 in points:
			p.append(at + q * r)
		look.line(c, p, color, w, power)
	match what:
		"bars":
			for i in 5:
				var tall := 0.22 + 0.78 * clampf(Audio.bands[3 + i * 9] * 1.15, 0.0, 1.0)
				path.call([Vector2(-0.96 + i * 0.48, tall), Vector2(-0.96 + i * 0.48, -tall)])
		"swirl":
			for half in 2:
				var p := PackedVector2Array()
				for i in 40:
					var x := i / 39.0
					p.append(at + Vector2.from_angle(half * PI + x * 5.0 + Audio.phase * 0.5) * r * (0.10 + 0.95 * x))
				look.line(c, p, color, w, power)
		"sliders":
			for i in 3:
				var y := (i - 1) * 0.72
				var knob: float = [0.4, -0.45, 0.1][i] * (1.0 - 1.6 * power)
				path.call([Vector2(-1.05, y), Vector2(knob - 0.24, y)])
				path.call([Vector2(knob + 0.24, y), Vector2(1.05, y)])
				arc.call(Vector2(knob, y), 0.22, 0.0, TAU)
		"shuffle":
			for s: float in [-1.0, 1.0]:
				path.call([Vector2(-1.0, 0.55 * s), Vector2(-0.45, 0.55 * s), Vector2(0.3, -0.55 * s), Vector2(0.95, -0.55 * s)])
				path.call([Vector2(0.62, -0.55 * s - 0.32), Vector2(0.98, -0.55 * s), Vector2(0.62, -0.55 * s + 0.32)])
		"grid":
			for x: float in [-1.0, 0.18]:
				for y: float in [-1.0, 0.18]:
					path.call([Vector2(x, y), Vector2(x + 0.82, y), Vector2(x + 0.82, y + 0.82), Vector2(x, y + 0.82), Vector2(x, y)])
		"loop":
			path.call([Vector2(-0.4, -0.8), Vector2(0.4, -0.8), Vector2(1.0, -0.2), Vector2(1.0, 0.2), Vector2(0.4, 0.8), Vector2(-0.4, 0.8), Vector2(-1.0, 0.2), Vector2(-1.0, -0.2), Vector2(-0.4, -0.8)])
			arc.call(Vector2(0, -0.8), 0.22, 0.0, TAU)
		"again":
			for half in 2:
				var s := 1.0 - 2.0 * half
				path.call([Vector2(-1.0, 0.1) * s, Vector2(-1.0, -0.25) * s, Vector2(-0.65, -0.6) * s, Vector2(0.95, -0.6) * s])
				path.call([Vector2(0.62, -0.95) * s, Vector2(0.98, -0.6) * s, Vector2(0.62, -0.25) * s])
		"pencil":
			path.call([Vector2(-0.95, 0.95), Vector2(-0.78, 0.3), Vector2(0.45, -0.93), Vector2(0.93, -0.45), Vector2(-0.3, 0.78), Vector2(-0.95, 0.95)])
			path.call([Vector2(0.18, -0.66), Vector2(0.66, -0.18)])
		"check":
			path.call([Vector2(-0.85, 0.05), Vector2(-0.25, 0.65), Vector2(0.9, -0.6)])
		"search":
			arc.call(Vector2(-0.2, -0.2), 0.72, 0.0, TAU)
			path.call([Vector2(0.34, 0.34), Vector2(1.0, 1.0)])
		"radio":
			arc.call(Vector2(0, -0.35), 0.16, 0.0, TAU)
			path.call([Vector2(-0.5, 1.05), Vector2(0, -0.15), Vector2(0.5, 1.05)])
			for side in 2:
				for ring: float in [0.58, 1.0]:
					arc.call(Vector2(0, -0.35), ring, side * PI - 0.75, side * PI + 0.75)
		"disc":
			arc.call(Vector2.ZERO, 1.05, 0.0, TAU)
			arc.call(Vector2.ZERO, 0.28, 0.0, TAU)
			for side in 2:
				arc.call(Vector2.ZERO, 0.68, side * PI + 0.35, side * PI + 1.35)
		"wave":
			var p := PackedVector2Array()
			for i in 41:
				var x := i / 40.0 * 2.0 - 1.0
				p.append(at + Vector2(x * 1.05, -0.85 * cos(x * 5.5 * PI * 0.5) * (1.0 - x * x)) * r)
			look.line(c, p, color, w, power)


## The short glowing stroke below a key that is the chosen one: not everybody tells that by its color.
static func mark(k: Tap, middle: Vector2, color: Color, wide := 40.0) -> void:
	if k.on > 0.0:
		var half := Vector2(wide * 0.5 * k.on, 0)
		Look.now.line(k, PackedVector2Array([middle - half, middle + half]), color, 3.0, k.on)


## An arrow that turns over as its field unfolds.
static func chevron(c: CanvasItem, at: Vector2, r: float, color: Color, turned: float) -> void:
	var y := lerpf(0.45, -0.45, turned) * r
	c.draw_polyline(PackedVector2Array([at + Vector2(-r, -y), at + Vector2(0, y), at + Vector2(r, -y)]), color, 2.5, true)


## Points to the side: -1 left, 1 right.
static func chevron_side(c: CanvasItem, at: Vector2, r: float, color: Color, side: int) -> void:
	c.draw_polyline(PackedVector2Array([at + Vector2(-0.45 * side, -1) * r, at + Vector2(0.45 * side, 0) * r, at + Vector2(-0.45 * side, 1) * r]), color, 2.5, true)


static func switch(c: CanvasItem, at: Vector2, on: float) -> void:
	var look := Look.now
	var r := Rect2(at - Vector2(29, 15), Vector2(58, 30))
	var color := look.faint.lerp(look.lit, on)
	look.fill(c, r, Color(color, 0.25), 8.0)
	look.line(c, look.field(r, 8.0), color, 2.0, on)
	c.draw_circle(at + Vector2(lerpf(-14.0, 14.0, on), 0), 9.0, look.ink if on > 0.5 else look.dim, true, -1.0, true)
