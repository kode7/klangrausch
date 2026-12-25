extends GpuSim
## Supernova: a GPU fluid (stable fluids with vorticity confinement) carrying the particles.

const GRID := 160
const DOMAIN := 10.0
const JACOBI := 24  # even: the result ends in prs[0]

var _bursts: Array[Dictionary] = []
var _seen_beats := 0
var _burst_i := 0
var _since_burst := 9.0
var _share := PackedFloat32Array()


func _init() -> void:
	draw_shader = "nova"
	params_size = 16 * 59
	render_scale = 0.72
	brightness = 4.0
	_share.resize(12)
	for i in 4:
		_bursts.append({"p": Vector3.FORWARD, "d": Vector3.UP, "t": 9.0, "h": 0.0})


func _build() -> void:
	var g := Vector3i.ONE * GRID
	var t3 := RenderingDevice.TEXTURE_TYPE_3D
	var rgba16 := RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	var r32 := RenderingDevice.DATA_FORMAT_R32_SFLOAT
	var vel := [_texture(t3, g, rgba16), _texture(t3, g, rgba16)]
	var curl := _texture(t3, g, rgba16)
	var prs := [_texture(t3, g, r32), _texture(t3, g, r32)]
	var dvg := _texture(t3, g, r32)
	var pos := _sheet(RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT)
	var look := _sheet(rgba16)
	for p: String in ["curl", "advect", "div", "jacobi", "project", "particles"]:
		_pipeline("fluid_" + p)
	_bind("curl", "fluid_curl", [vel[0]], [curl])
	_bind("advect", "fluid_advect", [vel[0], curl], [vel[1]])
	_bind("div", "fluid_div", [vel[1]], [dvg])
	_bind("jacobi0", "fluid_jacobi", [prs[0], dvg], [prs[1]])
	_bind("jacobi1", "fluid_jacobi", [prs[1], dvg], [prs[0]])
	_bind("project", "fluid_project", [vel[1], prs[0]], [vel[0]])
	_bind("particles", "fluid_particles", [vel[0]], [pos, look])
	_pos_tex.texture_rd_rid = pos
	_look_tex.texture_rd_rid = look


func _dispatch(list: int, n: int) -> void:
	var g := GRID / 8
	_run(list, "fluid_curl", "curl", g, g, g)
	_run(list, "fluid_advect", "advect", g, g, g)
	_run(list, "fluid_div", "div", g, g, g)
	for i in JACOBI:
		_run(list, "fluid_jacobi", "jacobi%d" % (i % 2), g, g, g)
	_run(list, "fluid_project", "project", g, g, g)
	_run(list, "fluid_particles", "particles", 4096 / 64, CHUNK / 4096 * n / 4, 1)


func _pack(dt: float) -> PackedByteArray:
	var f := PackedFloat32Array([dt, _time, Audio.beat, Audio.energy,
		Audio.bass, Audio.mid, Audio.treb, 0.0, GRID, DOMAIN, _frame, 7.0])
	var ph := Audio.phase
	var sum := 0.0
	# At a fast tempo every push is weaker, or the bright threads flicker past.
	var gentle := clampf(Audio.clock.period / 0.55, 0.6, 1.0)
	# Twelve jets orbit the listener, one per slice of the spectrum.
	for i in 12:
		var e := Audio.bands[2 + i * 4]
		e *= e
		_share[i] = lerpf(_share[i], e, 1.0 - exp(-dt / 0.7))
		var turn := 1.0 if i % 2 == 0 else -1.0
		var a := TAU * i / 12.0 + ph * 0.10 * turn
		var r := 2.7 + 0.7 * sin(ph * 0.23 + i * 1.3)
		var p := Vector3(cos(a) * r, 1.5 * sin(ph * 0.17 + i * 2.1), sin(a) * r)
		var tangent := Vector3(-sin(a), 0, cos(a)) * turn
		var d := (tangent + Vector3.UP * sin(ph * 0.4 + i) * 0.9
			- p.normalized() * 0.5 * cos(ph * 0.31 + i * 0.7)).normalized() * (3.0 + 42.0 * e * gentle * (0.55 + 0.9 * gentle * Audio.beat))
		sum += 0.10 + _share[i]  # light follows slowly, only the push is instant
		f.append_array([p.x, p.y, p.z, 0.30, d.x, d.y, d.z, sum, i / 12.0 * 0.75, e, 0, 0])
	# Beats fire one of four strong plumes, never more than about one a second.
	_since_burst += dt
	var on_beat := Audio.beat_count != _seen_beats
	_seen_beats = Audio.beat_count
	if on_beat and _since_burst > 0.9:  # on a beat or not at all
		_since_burst = 0.0
		_burst_i = (_burst_i + 1) % 4
		var b := _bursts[_burst_i]
		var a := randf_range(-1.1, 1.1) - PI * 0.5 if randf() < 0.7 else randf() * TAU
		b.p = Vector3(cos(a) * 2.6, randf_range(-1.3, 0.6), sin(a) * 2.6)
		b.d = (Vector3.UP * randf_range(0.2, 1.0) + Vector3(-sin(a), 0, cos(a)) * randf_range(-1, 1)
			- (b.p as Vector3).normalized() * 0.3).normalized()
		b.t = 0.0
		b.h = randf()
	for b in _bursts:
		b.t += dt
		var k := exp(-float(b.t) * 4.0)
		var d: Vector3 = b.d * 70.0 * gentle * k
		sum += 0.7 * k
		f.append_array([b.p.x, b.p.y, b.p.z, 0.36, d.x, d.y, d.z, sum, b.h, k * 2.0, 0, 0])
	f.append_array(_pack_hands(4.5, 9.0, 34.0))
	return f.to_byte_array()
