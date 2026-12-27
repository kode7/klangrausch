extends Visual
## Two galaxies passing each other. The desktop computes every star, the light version draws a spiral.
## Open sounds spread them out, before a drop they draw together. When the listener dances, the arms
## slowly unwind and take on other colours.

var _burst := 0.0
var _room := 1.0
var _groove := 0.0
var _rest: Transform3D  # how it lies when nothing moves it


func build() -> void:
	peaks = true
	whole = true
	lasting = ["_room", "_groove"]
	settles = 2.6
	if rich:
		var stars := preload("sim.gd").new()
		stars.begin(chance)
		simulate(stars)
		_rest = sim.transform
	else:
		_rest = Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(0, -0.6, -3.8))
		mesh(once("quads", _quads.bind(14000)), "galaxy")


func step(delta: float) -> void:
	var goal := lerpf(0.76, 1.24, Audio.wide) * (1.0 - 0.18 * Audio.tension) * (1.0 + 0.1 * Audio.drop)
	_room = lerpf(_room, goal, 1.0 - exp(-delta / 0.35))
	(sim if rich else get_child(0) as Node3D).transform = _rest * Transform3D(Basis.from_scale(Vector3.ONE * _room))
	_groove = lerpf(_groove, Body.groove, 1.0 - exp(-delta / 3.0))
	if rich:
		sim.fills = maxf(_room, 1.0)
		sim.groove = _groove
	else:
		mats[0].set_shader_parameter("groove", _groove)
		_burst += (Audio.kick * 0.9 - _burst) * (1.0 - exp(-delta * 8.0))
		mats[0].set_shader_parameter("burst", _burst)


static func _quads(n: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	for i in n:
		var p := Vector3(float(i) / n, rng.randf(), rng.randf())
		for c in CORNERS:
			v.append(p)
			uv.append(c)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = quad_indices(n)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
