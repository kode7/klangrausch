class_name Credit
extends Label3D
## Whose work a visual builds on, for a few seconds after it appeared: a small line at the lower
## edge of the view. In the window the desk says it.

const STAYS := 7.0  # seconds

var _left := 0.0


func _init() -> void:
	font = Look.now.text
	font_size = 48
	pixel_size = 0.0009
	outline_size = 14
	outline_modulate = Color(0, 0, 0, 1)
	outline_render_priority = 111
	no_depth_test = true
	render_priority = 112
	visible = false


func say(lines: PackedStringArray) -> void:
	_left = STAYS if not lines.is_empty() else 0.0
	if not lines.is_empty():
		text = "\n".join(lines).strip_edges()


## `quiet`: something else is being read just now, so it waits.
func follow(eye: Transform3D, quiet: bool, delta: float) -> void:
	if quiet and _left > 0.0 and not visible:
		return
	_left -= delta
	var due := _left > 0.0 and not quiet
	if due and not visible:
		modulate.a = 0.0
		global_position = _below(eye)
	modulate.a = move_toward(modulate.a, 0.75 if due else 0.0, delta)
	outline_modulate.a = modulate.a
	visible = modulate.a > 0.0 or due
	if visible:
		global_position = global_position.lerp(_below(eye), 1.0 - exp(-delta * 2.0))
		global_basis = eye.basis.orthonormalized()


## Lower than the hints of the hands, which may come at the same time.
static func _below(eye: Transform3D) -> Vector3:
	return eye.origin + eye.basis.orthonormalized() * Vector3(0, -0.68, -1.5)
