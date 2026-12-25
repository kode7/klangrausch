extends Visual
## The paths of Lorenz and Aizawa, one changing into the other.


## Half a second of arithmetic.
func ahead() -> Dictionary:
	return {"paths": _attractor_mesh()}


func build() -> void:
	settles = 1.2
	pinned = mesh(once("paths", _attractor_mesh), "attractor")
	pinned.position = Vector3(0, 0, -2.2)
	mats[0].set_shader_parameter("thin", 0.55 if rich else 1.0)


func step(_delta: float) -> void:
	var cycle := pingpong(Audio.phase * 0.045, 1.0)
	mats[0].set_shader_parameter("morph", clampf(cycle * 1.8 - 0.4, 0.0, 1.0))


func _attractor_mesh() -> ArrayMesh:
	var n := 60000 if rich else 12000
	var fineness := 3.0 if rich else 1.0
	var a := _trace(n, 0.006 / fineness, Vector3(0.1, 0, 0), func(p: Vector3) -> Vector3:  # Lorenz
		return Vector3(10.0 * (p.y - p.x), p.x * (28.0 - p.z) - p.y, p.x * p.y - 8.0 / 3.0 * p.z))
	var b := _trace(n, 0.012 / fineness, Vector3(0.1, 0, 0), func(p: Vector3) -> Vector3:  # Aizawa
		return Vector3((p.z - 0.7) * p.x - 3.5 * p.y, 3.5 * p.x + (p.z - 0.7) * p.y,
			0.6 + 0.95 * p.z - p.z ** 3 / 3.0 - (p.x * p.x + p.y * p.y) * (1.0 + 0.25 * p.z)
			+ 0.1 * p.z * p.x ** 3))
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var custom := PackedFloat32Array()
	for i in n:
		for c in CORNERS:
			v.append(a[i])
			uv.append(c)
			uv2.append(Vector2(float(i) / n, 0))
			custom.append_array([b[i].x, b[i].y, b[i].z])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_CUSTOM0] = custom
	arr[Mesh.ARRAY_INDEX] = quad_indices(n)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {},
		Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


## Integrates a flow (RK2), then centres and scales it to a radius of about 1.5 m.
func _trace(n: int, h: float, p: Vector3, f: Callable) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var centre := Vector3.ZERO
	for i in n + 500:
		p += h * (f.call(p + h * 0.5 * f.call(p)) as Vector3)
		if i >= 500:
			pts.append(p)
			centre += p / n
	var reach := 0.0
	for q in pts:
		reach = maxf(reach, q.distance_to(centre))
	for i in n:
		var q := (pts[i] - centre) * 1.5 / reach
		pts[i] = Vector3(q.x, q.z, q.y)
	return pts
