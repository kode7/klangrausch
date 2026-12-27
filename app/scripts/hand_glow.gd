class_name HandGlow
extends Node3D
## What the hands see of themselves, bare or with a controller: a point of light that breathes with
## the beat. It lights up while something is pressed or a gesture is understood, and a ring closes
## around it while one is being held. What they have not done yet, a line at the lower edge of the
## view tells, one thing at a time and never for long: words pull people out of the music.

signal learned(what: String)  # "hand grab", "button menu" ...

const IDLE := 0.3
const FIRST := 3.0  # seconds before the first line appears
const HINT := 8.0  # that it stays
const PAUSE := 30.0  # until the next one
# As in Gestures.uses, what it is good for, and what a controller has for it.
const LESSONS: Array[Array] = [["menu", "Menü", "B oder Y drücken"], ["grab", "Greifen und drehen", "Griff halten"],
	["trigger", "Licht machen", "Trigger ziehen"], ["next", "Nächstes Visual", "Griff kurz drücken"]]

var knows: Array[String] = []
var _lights: Array[MeshInstance3D] = []
var _glow: Array[float] = [0.0, 0.0]
var _off: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # from the tip of the index finger to the light
var _hint := Label3D.new()
var _told := {}  # lesson -> how often since the start
var _now := ""  # the one that is being told
var _wait := FIRST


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
		if does and _glow[i] > 0.9:
			learn(("hand " if bare else "button ") + ("grab" if grabs else "trigger" if not bare or g.shape[i] == g.uses.trigger else "menu"))
		var m := l.material_override as ShaderMaterial
		m.set_shader_parameter("color", Look.now.lit2 if grabs else Look.now.lit)
		m.set_shader_parameter("glow", _glow[i] * breath)
		m.set_shader_parameter("fill", g.progress(i))
	var way := "hand" if g.bare[0] or g.bare[1] else ("button" if not (held[0].is_empty() and held[1].is_empty()) else "")
	_tell(g, way if not quiet and not menu_open else "", eye, delta)


## Has been done, so it need not be told any more.
func learn(what: String) -> void:
	if what not in knows and LESSONS.any(func(l: Array) -> bool: return what.ends_with(" " + l[0])):
		knows.append(what)
		learned.emit(what)


## What to tell next: everything once, the menu a second time, for without it there is no music to choose.
func _lesson(g: Gestures, way: String) -> Array:
	for round in 2:
		for l in LESSONS:
			var key: String = way + " " + l[0]
			if key not in knows and _told.get(key, 0) == round and (round == 0 or l[0] == "menu") and (way == "button" or g.uses[l[0]] != ""):
				return l
	return []


func _tell(g: Gestures, way: String, eye: Transform3D, delta: float) -> void:
	_wait -= delta if way != "" else 0.0
	if _wait <= 0.0 and _now == "":
		var l := _lesson(g, way)
		if not l.is_empty():
			_now = way + " " + l[0]
			_told[_now] = _told.get(_now, 0) + 1
			_hint.text = "%s: %s" % [l[1], l[2] if way == "button" else Gestures.NAMES[g.uses[l[0]]] + (" halten" if l[0] == "menu" and g.uses.menu != "clap" else "")]
			_hint.visible = true
			_hint.modulate.a = 0.0
			_hint.global_position = _below(eye)
	if _now != "" and (_now in knows or not _now.begins_with(way) or way == "" or _wait < -HINT):
		_now = ""
		_wait = PAUSE
	var due := _now != ""
	if not _hint.visible:
		return
	_hint.modulate.a = move_toward(_hint.modulate.a, float(due), delta * 1.5)
	_hint.outline_modulate.a = _hint.modulate.a
	_hint.global_position = _hint.global_position.lerp(_below(eye), 1.0 - exp(-delta * 2.0))
	_hint.global_basis = eye.basis.orthonormalized()
	_hint.visible = _hint.modulate.a > 0.0 or due


static func _below(eye: Transform3D) -> Vector3:
	return eye.origin + eye.basis.orthonormalized() * Vector3(0, -0.55, -1.5)
