class_name SideBySide
extends CanvasLayer
## Two pictures next to each other, the left one for the left eye: for display glasses like those
## of XREAL in their 3D mode, for 3D projectors and televisions. A picture as wide as two screens
## (3840x1080) is shown as it is. On an ordinary one both are squeezed, as such devices expect.

const APART := 0.064  # metres between the eyes
## How far the horizon lies apart, in widths of the picture. More would force the eyes outwards,
## less would pull it out of the distance. Everything about a metre away then lies in the screen.
const HORIZON := 0.018

var head: Camera3D
var depth := 1.0  # as if the eyes were that much farther apart
var eyes: Array[SubViewport] = []
var _frames: Array[TextureRect] = []


func _init(of: Camera3D) -> void:
	head = of
	layer = -100
	process_priority = 100  # after everything that moves the head


func _ready() -> void:
	for i in 2:
		var eye := SubViewport.new()
		eye.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		eye.msaa_3d = get_viewport().msaa_3d
		eye.add_child(Camera3D.new())
		add_child(eye)
		eyes.append(eye)
		var frame := TextureRect.new()
		frame.texture = eye.get_texture()
		frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(frame)
		_frames.append(frame)
	get_viewport().disable_3d = true  # nobody sees the middle
	_process(0.0)


func _exit_tree() -> void:
	get_viewport().disable_3d = false


func _process(_delta: float) -> void:
	var room := get_window().size
	var size := Vector2i(room.x / 2 if room.x > room.y * 2.4 else roundi(room.y * 16.0 / 9.0), room.y)
	var half := get_viewport().get_visible_rect().size * Vector2(0.5, 1.0)
	var tall := 2.0 * head.near * tan(deg_to_rad(head.fov) * 0.5)
	for i in 2:
		var side := i * 2.0 - 1.0
		eyes[i].size = size
		_frames[i].position = Vector2(half.x * i, 0.0)
		_frames[i].size = half
		var eye: Camera3D = eyes[i].get_child(0)
		eye.global_transform = head.global_transform.translated_local(Vector3.RIGHT * side * APART * depth * 0.5)
		eye.set_frustum(tall, Vector2(-side * HORIZON * 0.5 * tall * size.x / size.y, 0.0), head.near, head.far)
