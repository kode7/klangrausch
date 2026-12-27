class_name DeskBar
extends Control
## The bar along the lower edge of the window: what plays and what is seen, how far the track is,
## how loud, and the ways into the menu.

signal travelled(by: int)  # to another visual
signal full_pressed

const TALL := 128.0
const ROOMY := 1400.0  # narrower than this, the time stands above the loudness and the tabs move together
const TIGHT: Array[float] = [84.0, 98.0, 148.0]  # their widths then
const STEP := 0.05  # of the loudness
const KNOB := Vector2(56, 176)  # where the loudness begins and ends

var menu: Menu
var _title := UI.Ticker.new(Vector2(300, 42), 27)
var _seen := UI.Ticker.new(Vector2(300, 42), 27)
var _time: UI.Tap
var _loud: UI.Tap
var _side := Control.new()  # holds both
var _tabs: Array[Node]
var _goal := -1.0  # seconds: jumping there
var _goal_until := 0
var _pulling := false  # at the progress
var _aim := 0.0  # where the mouse is along it, 0..1


func _init(m: Menu) -> void:
	menu = m
	var line := UI.row(0)
	add_child(line)
	line.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	line.offset_left = 20
	line.offset_right = -20
	line.offset_top = 8
	menu.add_playing_keys(line)
	line.add_child(_names())
	_time = _still(Vector2(176, TALL), _paint_time)
	_loud = menu._key(Vector2(196, TALL), _paint_loudness)
	_loud.alive = true
	_loud.gui_input.connect(_turn_loudness)
	_side.mouse_filter = MOUSE_FILTER_IGNORE
	_side.add_child(_time)
	_side.add_child(_loud)
	line.add_child(_side)
	menu.add_tabs(line)
	_tabs = line.get_children().slice(-Menu.TABS.size())
	line.add_child(menu.sign_key("full", 72, 13.0, full_pressed.emit))
	add_child(_progress())


## What is only looked at.
func _still(area: Vector2, painter: Callable) -> UI.Tap:
	var k := UI.Tap.new(area, painter)
	k.alive = true
	k.mouse_filter = MOUSE_FILTER_IGNORE
	return k


func _names() -> Control:
	var words := Control.new()
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.mouse_filter = MOUSE_FILTER_IGNORE
	for i in 2:
		var mark := menu.living_mark(i)
		mark.position = Vector2(18, 15 + i * 45)
		words.add_child(mark)
	words.add_child(_title)
	words.add_child(_seen)
	_title.position = Vector2(64, 14)
	_seen.position = Vector2(144, 59)
	_seen.second = true
	for text: UI.Ticker in [_title, _seen]:
		text.custom_minimum_size.x = 0.0  # as wide as there is room
	for by: int in [-1, 1]:  # both before the name, so that they stay in place whatever it is
		var k := menu._key(Vector2(38, 44), func(k: UI.Tap) -> void:
			UI.chevron_side(k, k.size * 0.5, 8.0, Look.now.dim.lerp(Look.now.lit2, k.heat), by), travelled.emit.bind(by))
		k.position = Vector2(79 + 19 * by, 58)
		words.add_child(k)
		k.size = k.custom_minimum_size
	words.resized.connect(func() -> void:
		_title.size.x = words.size.x - 72.0
		_seen.size.x = words.size.x - 152.0)
	return words


func _paint_time(k: UI.Tap) -> void:
	var long := Audio.length()
	var text := "Live" if menu.radio >= 0 else "" if long <= 0.0 else "Springt …" if _goal >= 0.0 else "%s / %s" % [Audius.clock(Audio.where()), Audius.clock(long)]
	Look.now.write(k, Vector2(0, k.size.y * 0.5 + 7.0), text, 21, Look.now.dim, Look.now.text, k.size.x, HORIZONTAL_ALIGNMENT_CENTER if size.x > ROOMY else HORIZONTAL_ALIGNMENT_RIGHT)


# --- Loudness

func _paint_loudness(k: UI.Tap) -> void:
	var look := Look.now
	var y := k.size.y * 0.5
	var loud := 0.0 if Audio.muted else Audio.volume
	var tone := look.dim.lerp(look.ink, k.heat)
	UI.symbol(k, "speaker", Vector2(24, y), 14.0, tone)
	if loud == 0.0:
		k.draw_line(Vector2(34, y - 6), Vector2(46, y + 6), tone, 2.5, true)
		k.draw_line(Vector2(34, y + 6), Vector2(46, y - 6), tone, 2.5, true)
	else:
		for ring in 1 + int(loud > 0.5):
			k.draw_arc(Vector2(26, y), 11.0 + ring * 7.0, -0.75, 0.75, 12, tone, 2.5, true)
	var at := Vector2(lerpf(KNOB.x, KNOB.y, loud), y)
	k.draw_rect(Rect2(KNOB.x, y - 1, KNOB.y - KNOB.x, 2), look.faint)
	look.line(k, PackedVector2Array([Vector2(KNOB.x, y), at + Vector2(0.1, 0)]), look.lit2, 3.0, maxf(k.heat, 0.4))
	k.draw_circle(at, 6.0 + 2.0 * k.heat, look.ink, true, -1.0, true)


## Pressing the speaker silences it, the line beside it and the wheel set how loud it is.
func _turn_loudness(e: InputEvent) -> void:
	var press := e as InputEventMouseButton
	if press and press.pressed and press.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		louder(STEP if press.button_index == MOUSE_BUTTON_WHEEL_UP else -STEP)
	elif press and press.pressed and press.button_index == MOUSE_BUTTON_LEFT and e.position.x < KNOB.x - 10.0:
		Audio.muted = not Audio.muted
	elif press and press.pressed and press.button_index == MOUSE_BUTTON_LEFT or e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT and e.position.x > KNOB.x - 30.0:
		_set_loudness((e.position.x - KNOB.x) / (KNOB.y - KNOB.x))


func louder(by: float) -> void:
	_set_loudness((0.0 if Audio.muted else Audio.volume) + by)


func _set_loudness(to: float) -> void:
	Audio.volume = snappedf(clampf(to, 0.0, 1.0), 0.01)
	Audio.muted = false


# --- Progress

## How far the track is, along the upper edge. Pressing or pulling leads there.
func _progress() -> Control:
	var k := menu._key(Vector2(200, 24), _paint_progress)
	k.alive = true
	k.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	k.offset_bottom = 24
	k.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouse:
			_aim = clampf(e.position.x / k.size.x, 0.0, 1.0)
		var press := e as InputEventMouseButton
		if press and press.button_index == MOUSE_BUTTON_LEFT and Audio.length() > 0.0:
			if _pulling and not press.pressed:
				seek(_aim * Audio.length())
			_pulling = press.pressed)
	return k


func _paint_progress(k: UI.Tap) -> void:
	var long := Audio.length()
	if long <= 0.0:
		return
	var look := Look.now
	var at := _aim * long if _pulling else _goal if _goal >= 0.0 else Audio.where()
	var x := k.size.x * clampf(at / long, 0.0, 1.0)
	var thick := 3.0 + 3.0 * k.heat
	k.draw_rect(Rect2(0, 0, k.size.x, thick), Color(look.faint, 0.7))
	k.draw_rect(Rect2(0, 0, x, thick), look.lit)
	if k.heat > 0.0:
		k.draw_circle(Vector2(x, thick * 0.5), 8.0 * k.heat, look.ink, true, -1.0, true)
		var word := Audius.clock(_aim * long)
		var wide := look.wide(word, 22)
		var left := clampf(k.size.x * _aim - wide * 0.5, 16.0, k.size.x - wide - 16.0)
		look.fill(k, Rect2(left - 12.0, -46, wide + 24.0, 36), Color("0a0618", 0.9 * k.heat), 8.0)
		look.write(k, Vector2(left, -20), word, 22, Color(look.ink, k.heat))


func seek(to: float) -> void:
	if Audio.length() <= 0.0:
		return
	_goal = clampf(to, 0.0, Audio.length() - 1.0)
	_goal_until = Time.get_ticks_msec() + 12000
	Audio.seek(_goal)


func _put(k: UI.Tap, there: Rect2) -> void:
	k.custom_minimum_size = there.size
	k.size = there.size
	k.position = there.position


func _process(_delta: float) -> void:
	_title.text = menu.heard()
	_seen.text = menu.seen()
	var roomy := size.x > ROOMY
	_side.custom_minimum_size.x = 372.0 if roomy else 196.0
	for i in _tabs.size():
		(_tabs[i] as Control).custom_minimum_size.x = Menu.TABS[i][1] if roomy else TIGHT[i]
	_put(_time, Rect2(0, 0, 176, TALL) if roomy else Rect2(0, 14, 184, 42))
	_put(_loud, Rect2(176, 0, 196, TALL) if roomy else Rect2(0, 58, 196, 44))
	if _goal >= 0.0 and (absf(Audio.where() - _goal) > 0.1 or Time.get_ticks_msec() > _goal_until):
		_goal = -1.0  # it is heard again from there
