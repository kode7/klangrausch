class_name SideBySide
extends CanvasLayer
## Two pictures next to each other, the left one for the left eye: for display glasses like those
## of XREAL in their 3D mode, for 3D projectors and televisions. A picture as wide as two screens
## (3840x1080) is shown as it is. On an ordinary one both are squeezed, as such devices expect.
## Whatever lies flat in the window goes on the `stage`, which both eyes see. The mouse too: the
## system would draw its pointer for one eye only, and let it slip out onto the screen next to it.

const APART := 0.064  # metres between the eyes
## How far the horizon lies apart, in widths of the picture. More would force the eyes outwards,
## less would pull it out of the distance. Everything about a metre away then lies in the screen.
const HORIZON := 0.018
const NEARER := 0.01  # the same for the stage, which floats in front of the screen
const WIDE := 2.4  # from this shape on there is room for two whole pictures
const DEPTHS: Array[float] = [0.0, 0.6, 1.0, 1.5]  # to choose from; the first stands for a single picture

var head: Camera3D
var depth := 1.0  # as if the eyes were that much farther apart
var eyes: Array[SubViewport] = []
var stage := SubViewport.new()
var pointer := Arrow.new()
var holds := false  # the mouse belongs to this alone, see desk.gd; then only its steps are told
var _halves: Array[Control] = []
var _at := Vector2.ZERO  # the pointer, in pixels of a picture
var _was := Vector2.INF  # and the one of the system
var _held := false
var _size := Vector2i(1920, 1080)


func _init(of: Camera3D) -> void:
	head = of
	layer = -100
	process_priority = 100  # after everything that moves the head


func _ready() -> void:
	stage.transparent_bg = true
	stage.disable_3d = true
	stage.size_2d_override_stretch = true
	stage.oversampling = true
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)
	var top := CanvasLayer.new()
	top.layer = 100
	top.add_child(pointer)
	stage.add_child(top)
	for i in 2:
		var eye := SubViewport.new()
		eye.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		eye.msaa_3d = get_viewport().msaa_3d
		eye.add_child(Camera3D.new())
		add_child(eye)
		eyes.append(eye)
		var half := Control.new()
		half.clip_contents = true
		half.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(half)
		_halves.append(half)
		half.add_child(_frame(eye))
		half.add_child(_frame(stage))
		var over := CanvasItemMaterial.new()
		over.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
		half.get_child(1).material = over
	get_viewport().disable_3d = true  # nobody sees the middle
	get_window().content_scale_factor = 1.0
	_process(0.0)
	_at = get_viewport().get_mouse_position() / get_viewport().get_visible_rect().size * Vector2(stage.size)


func _exit_tree() -> void:
	get_viewport().disable_3d = false


func _frame(of: SubViewport) -> TextureRect:
	var frame := TextureRect.new()
	frame.texture = of.get_texture()
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return frame


## Two whole pictures next to each other, or two squeezed ones?
static func whole(room: Vector2i) -> bool:
	return room.x > room.y * WIDE


## The screen of such glasses, or -1.
static func screen() -> int:
	for i in DisplayServer.get_screen_count():
		if whole(DisplayServer.screen_get_size(i)):
			return i
	return -1


## How large a picture is for one eye.
func picture() -> Vector2i:
	return _size


## `scale` pixels for each one the menu is drawn with.
func fit(scale: float) -> void:
	stage.size_2d_override = Vector2i(Vector2(stage.size) / scale)
	pointer.scale = _on_stage(Vector2.ONE) * _size.y / 1080.0
	pointer.position = _at * _on_stage(Vector2.ONE)


func _process(_delta: float) -> void:
	var room := get_window().size
	_size = Vector2i(room.x / 2 if whole(room) else roundi(room.y * 16.0 / 9.0), room.y)
	stage.size = Vector2i(ceili(_size.x * (1.0 + NEARER)), _size.y)  # wider, so that no edge shows a gap
	var half := get_viewport().get_visible_rect().size * Vector2(0.5, 1.0)
	var tall := 2.0 * head.near * tan(deg_to_rad(head.fov) * 0.5)
	for i in 2:
		var side := i * 2.0 - 1.0
		eyes[i].size = _size
		_halves[i].position = Vector2(half.x * i, 0.0)
		_halves[i].size = half
		_halves[i].get_child(0).size = half
		# Pixel by pixel where there is room for both pictures. A hair wider or beside it, and writing goes soft.
		_halves[i].get_child(1).size = half * Vector2(stage.size) / Vector2(_size)
		_halves[i].get_child(1).position.x = (half.x - _halves[i].get_child(1).size.x) * i
		var eye: Camera3D = eyes[i].get_child(0)
		eye.global_transform = head.global_transform.translated_local(Vector3.RIGHT * side * APART * depth * 0.5)
		eye.set_frustum(tall, Vector2(-side * HORIZON * 0.5 * tall * _size.x / _size.y, 0.0), head.near, head.far)


## Passes everything on to the stage, the mouse as if there were only one picture.
func _input(e: InputEvent) -> void:
	var given := e
	if e is InputEventMouse:
		var before := _at
		var seen := get_viewport().get_visible_rect().size
		var step := Vector2.ZERO
		if holds or _held:
			if not _was.is_finite():
				stage.notify_mouse_entered()
			if holds and _held and e is InputEventMouseMotion:
				step = e.relative * maxf(_size.x / seen.x, 1.0)
			_at = (_at + step).clamp(Vector2.ZERO, Vector2(stage.size) - Vector2.ONE)
			_held = holds
		elif not _was.is_finite():  # it has just come in
			_at = e.position / seen * Vector2(stage.size)
			before = _at
			stage.notify_mouse_entered()
		else:
			# The system's pointer stops at the edge, by then this one has to be there too.
			_at = (_at + (e.position - _was) * maxf(_size.x / seen.x, 1.0)).clamp(Vector2.ZERO, Vector2(stage.size) - Vector2.ONE)
		_was = e.position
		var small := _on_stage(Vector2.ONE)
		given = e.duplicate()
		given.position = _at * small
		given.global_position = given.position
		if given is InputEventMouseMotion:
			given.relative = (step if holds else _at - before) * small  # to look around there is no edge
	elif e is InputEventPanGesture:
		given = e.duplicate()
		given.position = _at * _on_stage(Vector2.ONE)
	elif not e is InputEventKey:
		return
	stage.push_input(given, true)
	if stage.is_input_handled():
		get_viewport().set_input_as_handled()


func _on_stage(pixels: Vector2) -> Vector2:
	return pixels * Vector2(stage.size_2d_override) / Vector2(stage.size) if stage.size_2d_override.x > 0 else pixels


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT and _was.is_finite():
		_was = Vector2.INF
		stage.notify_mouse_exited()


class Arrow:
	extends Node2D

	func _draw() -> void:
		var shape := PackedVector2Array([Vector2.ZERO, Vector2(0, 26), Vector2(6.5, 20.5), Vector2(11, 30), Vector2(15.5, 28), Vector2(11.2, 18.8), Vector2(19, 18.4)])
		draw_colored_polygon(shape, Color("0a0618"))
		shape.append(shape[0])
		draw_polyline(shape, Look.now.lit2, 2.0, true)
