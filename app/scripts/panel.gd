class_name Panel3D
extends MeshInstance3D
## A Control tree on a pane in space, usable with a controller ray. Its origin is the
## middle of the lower edge, and only the lowest `height` pixels are unfolded.

const METRES := 0.0012  # per pixel
const MARGIN := 90  # room around the pane for its light
const SHARP := 1.5  # rendered finer than laid out
const SLIDE := 26.0  # pixels: a press that moves farther pulls the list along instead of clicking

var viewport := SubViewport.new()
var pane := ShaderMaterial.new()
var height := 0.0:
	set(v):
		height = v
		pane.set_shader_parameter("height", v)
var fade := 1.0:
	set(v):
		fade = v
		pane.set_shader_parameter("fade", v)
		visible = v > 0.004
var _px: Vector2i
var _content: Control
var _last := Vector2.ZERO
var _down := false
var _from := Vector2.ZERO  # where it was pressed
var _roll: ScrollContainer  # the list under it
var _pulling := false
var _pulled := 0.0  # how far that list is scrolled, with fractions
var _glide := 0.0  # pixels per second, once let go
var _let_go := 0  # when, in milliseconds


func setup(px: Vector2i) -> void:
	_px = px
	viewport.size = Vector2i(Vector2(px) * SHARP)
	viewport.size_2d_override = px
	viewport.size_2d_override_stretch = true
	viewport.disable_3d = true
	viewport.transparent_bg = true
	if GpuSim.supported():
		viewport.msaa_2d = Viewport.MSAA_4X
	add_child(viewport)
	var q := QuadMesh.new()
	q.size = Vector2(px + Vector2i.ONE * MARGIN * 2) * METRES
	q.center_offset.y = px.y * 0.5 * METRES
	mesh = q
	pane.shader = preload("res://shaders/panel.gdshader")
	pane.render_priority = 100
	pane.set_shader_parameter("tex", viewport.get_texture())
	pane.set_shader_parameter("px", Vector2(px))
	pane.set_shader_parameter("metres", METRES)
	material_override = pane
	height = px.y


## Replaces what is on the pane.
func fill(content: Control) -> void:
	if _content:
		viewport.remove_child(_content)
		_content.queue_free()
	_content = content
	_down = false
	_roll = null
	_pulling = false
	content.size = _px
	viewport.add_child(content)
	pane.set_shader_parameter("lit", Look.now.lit)
	pane.set_shader_parameter("lit2", Look.now.lit2)


func _process(delta: float) -> void:
	if not _pulling and absf(_glide) > 15.0:
		_slide(_glide * delta)
		_glide *= exp(-delta * 4.0)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() \
		else SubViewport.UPDATE_DISABLED


## A fingertip at the pane: 0 away, 1 close by, 2 pressing. It can only press after it came
## close from the front, and lets go a little later than it began, much later while it pulls a list:
## a finger that wipes moves in a curve.
func poke(tip: Vector3, was: int) -> int:
	if not is_visible_in_tree():
		return 0
	var o := global_transform.affine_inverse() * tip
	var p := o / METRES
	var depth := o.z * global_basis.z.length()
	if absf(p.x) > _px.x * 0.5 or p.y < 0.0 or p.y > height or depth > 0.06 or depth < -0.08 or (was == 0 and depth < 0.0):
		return 0
	return 2 if was > 0 and depth < ((0.05 if _pulling else 0.018) if was == 2 else 0.006) else 1


func point(origin: Vector3, dir: Vector3, pressed: bool) -> float:
	if not is_visible_in_tree():
		return -1.0
	var o := global_transform.affine_inverse() * origin
	var d := global_basis.inverse() * dir
	var t := -o.z / d.z if absf(d.z) > 1e-5 else -1.0
	var p := (o + d * t) / METRES
	if t <= 0.0 or absf(p.x) > _px.x * 0.5 or p.y < 0.0 or p.y > height:
		leave()
		_pulling = _pulling and pressed
		return -1.0
	var at := Vector2(p.x + _px.x * 0.5, _px.y - p.y)
	if _pulling and pressed:
		_slide(_from.y - at.y)
		_glide = lerpf(_glide, (_from.y - at.y) / maxf(get_process_delta_time(), 0.004), 0.3)
		_from = at
		return t
	if _pulling:
		_pulling = false
		_let_go = Time.get_ticks_msec()
	# Cameras lose a pinch for a moment, and a list on the move is stopped by touching it.
	# Neither is meant for the track that happens to be there.
	elif pressed and not _down and is_instance_valid(_roll) and (absf(_glide) > 60.0 or Time.get_ticks_msec() - _let_go < 200):
		_pulling = true
		_from = at
		_glide = 0.0
		return t
	if at.distance_to(_last) > 0.5:
		_move(at)
	if pressed != _down:
		_down = pressed
		_button(MOUSE_BUTTON_LEFT, pressed)
		if pressed:
			_from = at
			_roll = _list_at(at)
			_glide = 0.0
	elif _down and _roll and absf(at.y - _from.y) > SLIDE:
		leave()  # nothing is clicked
		_pulling = true
		_pulled = _roll.scroll_vertical
		_from = at
	return t


## Rolls the list under the pointer by so many pixels, or the one there is.
func wheel(by: float) -> void:
	var under := _list_at(_last)
	if under == null:
		for other: ScrollContainer in _lists():
			under = other if other.is_visible_in_tree() else under
	if under == null or _pulling:
		return
	_roll = under
	_pulled = under.scroll_vertical
	_glide = 0.0
	_slide(by)


## None before anything has been unfolded.
func _lists() -> Array[Node]:
	return _content.find_children("*", "ScrollContainer", true, false) if _content else []


func _list_at(at: Vector2) -> ScrollContainer:
	for roll: ScrollContainer in _lists():
		if roll.is_visible_in_tree() and roll.get_global_rect().has_point(at):
			return roll
	return null


func _slide(by: float) -> void:
	if not is_instance_valid(_roll):
		_glide = 0.0
		return
	var bar := _roll.get_v_scroll_bar()
	var to := clampf(_pulled + by, 0.0, maxf(bar.max_value - bar.page, 0.0))
	if to == _pulled:
		_glide = 0.0
	_pulled = to
	_roll.scroll_vertical = roundi(to)


## The pointer moved on: let go outside, so that a held button does not fire,
## and nothing stays lit.
func leave() -> void:
	if _last.x < 0.0:
		return
	_move(Vector2(-50, -50))
	if _down:
		_down = false
		_button(MOUSE_BUTTON_LEFT, false)


## When the window loses the focus, Godot drops a press that is being held. In the headset
## that must not cost a click: forget the state, and the next frame presses again.
func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_WM_MOUSE_EXIT] and _last.x >= 0.0:
		_last = Vector2(-1000, -1000)
		_down = false


func _move(at: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	mv.relative = at - _last
	mv.button_mask = MOUSE_BUTTON_MASK_LEFT if _down else 0
	_last = at
	viewport.push_input(mv, true)


func _button(which: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = which
	e.pressed = down
	e.position = _last
	e.global_position = _last
	viewport.push_input(e, true)
