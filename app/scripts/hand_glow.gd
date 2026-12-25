class_name HandGlow
extends Node3D
## What bare hands see of themselves. A light sits where the fingers meet as soon as a gesture is
## understood, and a ring closes around it while the one for the menu is being held. With the
## menu open a faint one marks the fingertip that can press. And until it has been done once, a
## line tells how the menu opens.

const HINT := 9.0  # seconds

var knows := false  # has opened the menu with a gesture before
var _lights: Array[MeshInstance3D] = []
var _glow: Array[float] = [0.0, 0.0]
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


func follow(g: Gestures, menu_open: bool, quiet: bool, eye: Transform3D, delta: float) -> void:
	for i in 2:
		var l := _lights[i]
		var does := g.shape[i] != "" and g.shape[i] in g.uses.values() and not g.ceded(i) and g.bare[i]
		var goal := 1.0 if does else (0.3 if menu_open and g.bare[i] else 0.0)
		_glow[i] = lerpf(_glow[i], goal, 1.0 - exp(-delta * 12.0))
		l.visible = _glow[i] > 0.01
		if not l.visible:
			continue
		if g.bare[i]:
			l.global_position = g.spots[i] if does else g.tips[i]
		var m := l.material_override as ShaderMaterial
		m.set_shader_parameter("color", Look.now.lit2 if g.shape[i] == g.uses.grab else Look.now.lit)
		m.set_shader_parameter("glow", _glow[i])
		m.set_shader_parameter("fill", g.progress(i))
	_tell(g, not knows and not quiet and not menu_open and (g.bare[0] or g.bare[1]), eye, delta)


func _tell(g: Gestures, wanted: bool, eye: Transform3D, delta: float) -> void:
	if wanted and _told < HINT:
		if not _hint.visible:
			var name: String = Gestures.NAMES[g.uses.menu]
			_hint.text = "Menü: " + name + ("" if g.uses.menu == "clap" else " halten")
			_hint.visible = true
			_hint.modulate.a = 0.0
			_hint.global_position = _below(eye)
		_told += delta
	if not _hint.visible:
		return
	var goal := 1.0 if wanted and _told < HINT else 0.0
	_hint.modulate.a = move_toward(_hint.modulate.a, goal, delta * 1.5)
	_hint.outline_modulate.a = _hint.modulate.a
	_hint.global_position = _hint.global_position.lerp(_below(eye), 1.0 - exp(-delta * 2.0))
	_hint.global_basis = eye.basis.orthonormalized()
	_hint.visible = _hint.modulate.a > 0.0 or goal > 0.0


static func _below(eye: Transform3D) -> Vector3:
	return eye.origin + eye.basis.orthonormalized() * Vector3(0, -0.38, -1.5)
