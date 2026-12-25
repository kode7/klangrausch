extends Visual
## Two galaxies passing each other. The desktop computes every star, the light version draws a spiral.

var _burst := 0.0


func build() -> void:
	whole = true
	settles = 2.6
	if rich:
		simulate(preload("sim.gd").new())
	else:
		mesh(once("quads", _quads.bind(14000)), "galaxy").transform = Transform3D(
			Basis(Vector3.RIGHT, 0.5), Vector3(0, -0.6, -3.8))


func step(delta: float) -> void:
	if not rich:
		_burst += (Audio.beat * 0.9 - _burst) * (1.0 - exp(-delta * 8.0))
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
