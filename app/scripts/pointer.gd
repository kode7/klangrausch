class_name Pointer
extends Node3D
## The beams with which hands operate the panels in space, and the spots where they meet one. Bare hands may
## also press with a fingertip.

const IDLE := 1.2  # metres a beam is long that meets nothing

var lead := 1  # the hand that operates
var _rays: Array[MeshInstance3D] = []
var _dots: Array[MeshInstance3D] = []
var _was_pressed: Array[bool] = [false, false]
var _poke: Array[int] = [0, 0]  # see Panel3D.poke
var _beams: Array[Steady] = [Steady.new(), Steady.new()]


func _init() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.003, 0.003, 1.0)
	var ball := SphereMesh.new()
	ball.radius = 0.009
	ball.height = 0.018
	for i in 2:
		_rays.append(_part(box, _light()))
		_dots.append(_part(ball, _paint()))


func _part(mesh: Mesh, look: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = look
	part.visible = false
	add_child(part)
	return part


## Bright at the hand and gone halfway, so the beam never lies across what it points at.
func _light() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_test_disabled, shadows_disabled, fog_disabled;
uniform vec3 color : source_color = vec3(1.0);
varying float z;
void vertex() { z = VERTEX.z + 0.5; }
void fragment() { ALBEDO = color * 0.7 * smoothstep(0.25, 1.0, z); }"""
	m.set_shader_parameter("color", Look.now.lit2)
	m.render_priority = 110
	return m


func _paint() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Look.now.lit
	m.no_depth_test = true
	m.render_priority = 110
	return m


## Does one of them meet a panel?
func meets() -> bool:
	return _dots[0].visible or _dots[1].visible


func put_away() -> void:
	for part: MeshInstance3D in _rays + _dots:
		part.visible = false


## `states`: for each hand whether it is active, where its beam starts (from) and goes (dir), and whether it is pressed.
func follow(states: Array[Dictionary], gestures: Gestures, panes: Array, delta: float) -> void:
	for i in 2:
		var was := _poke[i]
		_poke[i] = 0
		if not states[i].active or not gestures.bare[i]:
			_beams[i].forget()
			continue
		_calm(i, states[i], gestures, delta)
		for target: Panel3D in panes:
			var near := target.poke(_beams[i].tip, was)
			if near > 0:
				_poke[i] = near
				var out := target.global_basis.z.normalized()
				# Pressed with the fingertip, or pinched right there as if to pick it up.
				states[i] = {"active": true, "from": _beams[i].tip + out * 0.1, "dir": -out, "pressed": near == 2 or states[i].pressed, "touch": true}
				if _poke[1 - i] < 2:
					lead = i
				break
	point(states, panes)


## The beam of a bare hand: calmer than the hand, and a pinch clicks what was pointed at before it.
func _calm(i: int, state: Dictionary, gestures: Gestures, delta: float) -> void:
	var beam := _beams[i]
	if gestures.uses.trigger == "index":
		state.pressed = gestures.tap[i]
	beam.follow(state.from, state.dir, gestures.tips[i], gestures.gap[i], state.pressed, delta)
	state.from = beam.from
	state.dir = beam.dir


## Only one hand operates the panels: the one that pulled its trigger last. With two,
## the idle hand would release the other's click in every single frame.
func point(states: Array[Dictionary], panes: Array) -> void:
	for i in 2:
		var other: Dictionary = states[1 - i]
		if states[i].active and ((states[i].pressed and not _was_pressed[i]
				and not (_was_pressed[1 - i] and other.pressed)) or not other.active):
			lead = i
	for i in 2:
		_was_pressed[i] = states[i].active and states[i].pressed
		var h := states[i]
		_rays[i].visible = h.active and i == lead and not h.get("touch", false)
		_dots[i].visible = false
		if not h.active or i != lead:
			continue
		var hit := -1.0
		for target: Node3D in panes:
			if hit > 0.0:
				target.leave()
				continue
			hit = target.point(h.from, h.dir, h.pressed)
		_draw(i, h.from, h.dir, hit)


func _draw(i: int, from: Vector3, dir: Vector3, hit: float) -> void:
	var length := hit if hit > 0.0 else IDLE
	var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
	_rays[i].global_transform = Transform3D(Basis.looking_at(dir, up), from + dir * length * 0.5).scaled_local(Vector3(1, 1, length))
	if hit > 0.0:
		_dots[i].visible = true
		_dots[i].global_position = from + dir * hit
