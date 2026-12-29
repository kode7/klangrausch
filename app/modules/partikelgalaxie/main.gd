extends Visual
## Two galaxies passing each other. The desktop computes every star, the light version draws a spiral.
## Open sounds spread them out, before a drop they draw together. When the listener dances, the arms
## slowly unwind and take on other colours. A fist is a mass: stars stream to it and circle it until it
## opens, and two of them stir the whole thing. A pulled trigger makes new stars.

var _burst := 0.0
var _room := 1.0
var _groove := 0.0
var _wells: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO]
var _rest: Transform3D  # how it lies when nothing moves it


func build() -> void:
	peaks = true
	lasting = ["_room", "_groove"]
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
	var fists: Array[bool] = [false, false]
	for i in 2:
		fists[i] = host != null and host.grips[i] and host.leading(self)
	if rich:
		sim.fills = maxf(_room, 1.0)
		sim.groove = _groove
		sim.fists = fists
	else:
		mats[0].set_shader_parameter("groove", _groove)
		_burst += (Audio.kick * 0.9 - _burst) * (1.0 - exp(-delta * 8.0))
		mats[0].set_shader_parameter("burst", _burst)
		_draw_near(fists, delta)


## A grip never turns the galaxies: it draws their stars.
func catch(_hand: int) -> bool:
	return true


func holding(hand: int) -> bool:
	return host.grips[hand]


## The light version: what the fists gather, see sim.gd for the real thing.
func _draw_near(fists: Array[bool], delta: float) -> void:
	var inv := (get_child(0) as Node3D).global_transform.affine_inverse()
	for i in mini(GpuSim.hands.size(), 2):
		var h := GpuSim.hands[i]
		var on: bool = fists[i] and h.on > 0.0
		var well := _wells[i]
		if on:
			var from: Vector3 = h.from
			var at := inv * (from + ((h.to as Vector3) - from).normalized() * 0.75)
			well = Vector4(at.x, at.y, at.z, well.w)
		well.w = lerpf(well.w, float(on), 1.0 - exp(-delta / 0.8))
		_wells[i] = well
	mats[0].set_shader_parameter("wells", PackedVector4Array(_wells))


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
