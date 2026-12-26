class_name PaneFlat
extends Control
## The leaf of the menu lying flat in the window; in the headset it is a Panel3D. Mouse and
## keyboard reach the content by themselves. Only the lowest `height` pixels are unfolded.

const MARGIN := Panel3D.MARGIN  # room around the pane for its light

var height := 0.0
var fade := 0.0
var _px: Vector2i
var _content: Control
var _back := ColorRect.new()
var _box := Control.new()  # cuts off what is not unfolded yet


## What bar and leaf are made of. `clear` lets the visual shine through, blurred.
static func glass(clear: bool) -> Shader:
	var whole: Shader = preload("res://shaders/pane_flat.gdshader")
	if clear:
		return whole
	var plain := Shader.new()
	plain.code = whole.code.replace("#define GLASS", "")
	return plain


func setup(px: Vector2i) -> void:
	_px = px
	mouse_filter = MOUSE_FILTER_IGNORE
	_back.material = ShaderMaterial.new()
	_back.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_back)
	_box.clip_contents = true
	add_child(_box)


## Replaces what is on the pane.
func fill(content: Control) -> void:
	if _content:
		_box.remove_child(_content)
		_content.queue_free()
	_content = content
	content.size = _px
	_box.add_child(content)


## Its lower left corner, and how high it may be: a leaf that is higher shrinks as a whole.
func place(at: Vector2, room: float) -> void:
	visible = fade > 0.01
	if not visible:
		return
	size = Vector2(_px.x, height)
	scale = Vector2.ONE * minf(room / maxf(height, 1.0), 1.0)
	position = at - Vector2(0, height * scale.y)
	_box.size = size
	_box.modulate.a = fade
	_back.position = -Vector2.ONE * MARGIN
	_back.size = size + Vector2.ONE * MARGIN * 2.0
	(_back.material as ShaderMaterial).set_shader_parameter("px", _back.size)
	(_back.material as ShaderMaterial).set_shader_parameter("fade", fade)
	if _content:
		_content.position.y = height - _px.y


func dress(shader: Shader) -> void:
	(_back.material as ShaderMaterial).shader = shader
