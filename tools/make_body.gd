extends SceneTree
## Turns the numbers of make_body.py into app/meshes/*.res; see tools/make_body.sh.


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("res://meshes")
	for name: String in ["hand", "arm"]:
		_pack(OS.get_cmdline_user_args()[0].path_join(name + ".bin"), "res://meshes/%s.res" % name)
	quit()


func _pack(source: String, to: String) -> void:
	var from := FileAccess.open(source, FileAccess.READ)
	var count := from.get_32()
	var faces := from.get_32()
	var joints := from.get_32()
	var floats := func(n: int) -> PackedFloat32Array: return from.get_buffer(n * 4).to_float32_array()
	var vectors := func(n: int) -> PackedVector3Array:
		var raw: PackedFloat32Array = floats.call(n * 3)
		var out := PackedVector3Array()
		out.resize(n)
		for i in n:
			out[i] = Vector3(raw[i * 3], raw[i * 3 + 1], raw[i * 3 + 2])
		return out
	var parts := []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = vectors.call(count)
	parts[Mesh.ARRAY_NORMAL] = vectors.call(count)
	var uv: PackedFloat32Array = floats.call(count * 2)
	var nails := PackedVector2Array()
	for i in count:
		nails.append(Vector2(uv[i * 2], uv[i * 2 + 1]))
	parts[Mesh.ARRAY_TEX_UV] = nails
	for part: Array in [[Mesh.ARRAY_CUSTOM0, 1.0], [Mesh.ARRAY_CUSTOM1, 255.0]]:  # which bones, and how much of each
		var raw: PackedFloat32Array = floats.call(count * 4)
		var bytes := PackedByteArray()
		bytes.resize(count * 4)
		for i in count * 4:
			bytes[i] = roundi(raw[i] * float(part[1]))
		parts[part[0]] = bytes
	parts[Mesh.ARRAY_INDEX] = from.get_buffer(faces * 12).to_int32_array()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts, [], {},
		(Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
	mesh.set_meta("joints", vectors.call(joints))
	print("NETZ %s: %s, %d KB" % [to, error_string(ResourceSaver.save(mesh, to, ResourceSaver.FLAG_COMPRESS)), FileAccess.get_file_as_bytes(to).size() / 1024])
