class_name HandGlow
extends Node3D
## What the hands see of themselves, bare or with a controller: a point of light that breathes with
## the beat. It lights up while something is pressed or a gesture is understood, and a ring closes
## around it while one is being held. Until the menu has been opened once, a line at the lower
## edge of the view tells how.

const IDLE := 0.3
const FIRST := 3.0  # seconds before the line appears
const HINT := 10.0  # that it stays
const AGAIN := 90.0  # until it comes back

var knows := {"hand": false, "button": false}  # has opened the menu that way
var _lights: Array[MeshInstance3D] = []
var _glow: Array[float] = [0.0, 0.0]
var _off: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # from the tip of the index finger to the light
var _hint := Label3D.new()
var _told := 0.0


func _init() -> void:
	var shape := QuadMesh.new()
	shape.size = Vector2.ONE * 0.08
	for i in 2:
		var l := MeshInstance3D.new()
		l.mesh = shape
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/touch.gdshader")
		m.render_priority = 112
		l.material_override = m
		l.visible = false
		add_child(l)
		_lights.append(l)
	_hint.font = Look.now.text
	_hint.font_size = 64
	_hint.pixel_size = 0.0009
	_hint.outline_size = 18
	_hint.outline_modulate = Color(0, 0, 0, 1)
	_hint.outline_render_priority = 111
	_hint.no_depth_test = true
	_hint.render_priority = 112
	_hint.visible = false
	add_child(_hint)


## `held`: for each hand {} or where its controller is, and whether it pulls or grabs.
func follow(g: Gestures, held: Array[Dictionary], menu_open: bool, quiet: bool, eye: Transform3D, delta: float) -> void:
	var breath := 1.0 + 0.35 * cos(TAU * Audio.clock.position) * smoothstep(0.25, 0.6, Audio.clock.confidence)
	for i in 2:
		var l := _lights[i]
		var bare := g.bare[i]
		var does: bool = g.shape[i] != "" and g.shape[i] in g.uses.values() and not g.ceded(i) if bare else held[i].get("does", false)
		var idle := IDLE if bare or (not held[i].is_empty() and not menu_open) else 0.0
		_glow[i] = lerpf(_glow[i], 0.0 if quiet else (1.0 if does else idle), 1.0 - exp(-delta * 12.0))
		l.visible = _glow[i] > 0.01
		if bare:
			_off[i] = _off[i].lerp(g.spots[i] - g.tips[i] if does else Vector3.ZERO, 1.0 - exp(-delta * 18.0))
			l.global_position = g.tips[i] + _off[i]
		elif not held[i].is_empty():
			l.global_position = held[i].at
		var grabs: bool = g.shape[i] == g.uses.grab if bare else held[i].get("grabs", false)
		var m := l.material_override as ShaderMaterial
		m.set_shader_parameter("color", Look.now.lit2 if grabs else Look.now.lit)
		m.set_shader_parameter("glow", _glow[i] * breath)
		m.set_shader_parameter("fill", g.progress(i))
	var way := "hand" if g.bare[0] or g.bare[1] else ("button" if not (held[0].is_empty() and held[1].is_empty()) else "")
	_tell(g, way if not quiet and not menu_open and not knows.get(way, true) else "", eye, delta)


func _tell(g: Gestures, way: String, eye: Transform3D, delta: float) -> void:
	_told += delta if way != "" else 0.0
	var due := way != "" and _told > FIRST and fmod(_told - FIRST, AGAIN) < HINT
	if due:
		if not _hint.visible:
			_hint.visible = true
			_hint.modulate.a = 0.0
			_hint.global_position = _below(eye)
		var name: String = Gestures.NAMES[g.uses.menu]
		_hint.text = "Menü: B oder Y drücken" if way == "button" else "Menü: " + name + ("" if g.uses.menu == "clap" else " halten")
	if not _hint.visible:
		return
	_hint.modulate.a = move_toward(_hint.modulate.a, float(due), delta * 1.5)
	_hint.outline_modulate.a = _hint.modulate.a
	_hint.global_position = _hint.global_position.lerp(_below(eye), 1.0 - exp(-delta * 2.0))
	_hint.global_basis = eye.basis.orthonormalized()
	_hint.visible = _hint.modulate.a > 0.0 or due


static func _below(eye: Transform3D) -> Vector3:
	return eye.origin + eye.basis.orthonormalized() * Vector3(0, -0.55, -1.5)
