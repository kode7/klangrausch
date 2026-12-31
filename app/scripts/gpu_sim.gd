class_name GpuSim
extends Node3D
## Base for compute-driven particle visuals: textures, pipelines, point chunks, timing.
## Needs a RenderingDevice, so it exists only with the Vulkan/Metal renderers.
## Subclasses set the exported-style fields in _init, then implement _build and _step.

const CHUNK := 1 << 20
const MAX_CHUNKS := 16

## World-space beams of both hands: from, to, v_from, v_to, on, grab. Set by main.gd.
static var hands: Array[Dictionary] = []

static var _points: ArrayMesh  # a million blank vertices, shared by all

var chunks := 4
var gpu_ms := 0.0
var brightness := 4.6
var render_scale := 1.0
var draw_shader := ""
var params_size := 0

var _rd: RenderingDevice
var _pipes := {}
var _shaders := {}
var _sets := {}
var _owned: Array[RID] = []
var _params: RID
var _linear: RID
var _pos_tex := Texture2DRD.new()
var _look_tex := Texture2DRD.new()
var _mat: ShaderMaterial
var _meshes: Array[MeshInstance3D] = []
var _frame := 0
var _gain := 0.5
var _time := 0.0
var _ready_gpu := false


func thin_out(n: int) -> void:
	if not OS.has_environment("KR_CHUNKS"):
		_gain *= float(chunks) / n
		chunks = n


## Its shaders lie next to the script.
func _folder() -> String:
	return (get_script() as Script).resource_path.get_base_dir()


func mix_side(side: float) -> void:
	_mat.set_shader_parameter("mix_side", side)


static func supported() -> bool:
	return RenderingServer.get_rendering_device() != null


## Render thread: create textures, pipelines and uniform sets.
func _build() -> void:
	pass


## Main thread: advance CPU-side state and return the uniform block.
func _pack(_dt: float) -> PackedByteArray:
	return PackedByteArray()


func _pack_hands(top_speed: float, wind: float, jet: float) -> PackedFloat32Array:
	var f := PackedFloat32Array()
	var inv := global_transform.affine_inverse()
	for h in hands:
		var a := inv * (h.from as Vector3)
		var b := inv * (h.to as Vector3)
		var va := (inv.basis * (h.v_from as Vector3)).limit_length(top_speed)
		var vb := (inv.basis * (h.v_to as Vector3)).limit_length(top_speed)
		f.append_array([a.x, a.y, a.z, h.on, b.x, b.y, b.z, h.grab, va.x, va.y, va.z, wind, vb.x, vb.y, vb.z, jet])
	f.resize(32)
	return f


## Render thread: record the compute passes for n chunks.
func _dispatch(_list: int, _n: int) -> void:
	pass


static func _make_points() -> ArrayMesh:
	var blank := PackedVector3Array()
	blank.resize(CHUNK)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = blank
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arr)
	return mesh


func _ready() -> void:
	if OS.has_environment("KR_CHUNKS"):
		chunks = int(OS.get_environment("KR_CHUNKS"))
	_mat = ShaderMaterial.new()
	_mat.shader = load(_folder().path_join(draw_shader + ".gdshader"))
	_mat.set_shader_parameter("audio_tex", Audio.texture)
	_mat.set_shader_parameter("pos_tex", _pos_tex)
	_mat.set_shader_parameter("look_tex", _look_tex)
	if _points == null:
		_points = _make_points()
	var mesh := _points
	for i in MAX_CHUNKS:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = _mat
		mi.custom_aabb = AABB(Vector3.ONE * -200.0, Vector3.ONE * 400.0)
		mi.set_instance_shader_parameter("chunk", i)
		mi.visible = false
		add_child(mi)
		_meshes.append(mi)
	RenderingServer.call_on_render_thread(_setup)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		_pos_tex.texture_rd_rid = RID()
		_look_tex.texture_rd_rid = RID()
		var rd := _rd
		var rids := _owned.duplicate()
		RenderingServer.call_on_render_thread(func() -> void:
			for i in range(rids.size() - 1, -1, -1):
				if rids[i].is_valid():
					rd.free_rid(rids[i]))


func _own(rid: RID) -> RID:
	_owned.append(rid)
	return rid


func _texture(type: RenderingDevice.TextureType, size: Vector3i, format: RenderingDevice.DataFormat) -> RID:
	var f := RDTextureFormat.new()
	f.texture_type = type
	f.width = size.x
	f.height = size.y
	f.depth = size.z
	f.format = format
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT \
		| RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	var t := _own(_rd.texture_create(f, RDTextureView.new()))
	_rd.texture_clear(t, Color(0, 0, 0, 0), 0, 1, 0, 1)
	return t


func _setup() -> void:
	_rd = RenderingServer.get_rendering_device()
	var ss := RDSamplerState.new()
	ss.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	ss.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_linear = _own(_rd.sampler_create(ss))
	_params = _own(_rd.uniform_buffer_create(params_size))
	_build()
	_ready_gpu = true


## One RGBA texel per particle.
func _sheet(format: RenderingDevice.DataFormat) -> RID:
	return _texture(RenderingDevice.TEXTURE_TYPE_2D, Vector3i(4096, CHUNK / 4096 * MAX_CHUNKS, 1), format)


func _pipeline(shader: String) -> void:
	var path := _folder().path_join(shader)
	# A fetched module brings it already translated, see tools/pack_modules.gd.
	var file: RDShaderFile = load(path + (".glsl" if ResourceLoader.exists(path + ".glsl") else ".res"))
	_shaders[shader] = _own(_rd.shader_create_from_spirv(file.get_spirv()))
	_pipes[shader] = _own(_rd.compute_pipeline_create(_shaders[shader]))


## Binding 0 is the uniform block, then sampled textures, then storage images.
func _bind(key: String, shader: String, sampled: Array, stored: Array) -> void:
	var list: Array[RDUniform] = []
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER
	u.binding = 0
	u.add_id(_params)
	list.append(u)
	for t: RID in sampled + stored:
		u = RDUniform.new()
		u.binding = list.size()
		if u.binding <= sampled.size():
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
			u.add_id(_linear)
		else:
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u.add_id(t)
		list.append(u)
	_sets[key] = _own(_rd.uniform_set_create(list, _shaders[shader], 0))


func _run(list: int, shader: String, key: String, x: int, y: int, z: int) -> void:
	_rd.compute_list_bind_compute_pipeline(list, _pipes[shader])
	_rd.compute_list_bind_uniform_set(list, _sets[key], 0)
	_rd.compute_list_dispatch(list, x, y, z)
	_rd.compute_list_add_barrier(list)


func _process(delta: float) -> void:
	if not _ready_gpu or not is_visible_in_tree():
		return
	var dt := minf(delta, 0.03)
	_time += dt
	_frame += 1
	for i in MAX_CHUNKS:
		_meshes[i].visible = i < chunks
	# Constant total light, however many particles share it.
	_gain = lerpf(_gain, brightness / chunks, 1.0 - exp(-dt * 2.5))
	_mat.set_shader_parameter("gain", _gain)
	RenderingServer.call_on_render_thread(_simulate.bind(_pack(dt), chunks))


func _simulate(data: PackedByteArray, n: int) -> void:
	_measure()
	_rd.buffer_update(_params, 0, data.size(), data)
	_rd.capture_timestamp("sim_begin")
	var list := _rd.compute_list_begin()
	_dispatch(list, n)
	_rd.compute_list_end()
	_rd.capture_timestamp("sim_end")


func _measure() -> void:
	var begin := 0
	for i in _rd.get_captured_timestamps_count():
		match _rd.get_captured_timestamp_name(i):
			"sim_begin": begin = _rd.get_captured_timestamp_gpu_time(i)
			"sim_end": gpu_ms = (_rd.get_captured_timestamp_gpu_time(i) - begin) / 1e6
