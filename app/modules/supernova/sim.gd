extends GpuSim
## Supernova: a GPU fluid (stable fluids with vorticity confinement) carrying the particles.

const DOMAIN := 10.0
const FAR := 2.7  # metres from the listener to where the gas gathers before a drop
const DISC := Vector3(0.25, 0.75, 0.61)  # axis of the disc it forms there, tilted towards the listener
const REACH := 5.0  # metres the ring runs when the drop falls
const RUN := 2.2  # seconds in which it covers two thirds of that
const GRIDS: Array[Vector2i] = [Vector2i(96, 12), Vector2i(128, 16), Vector2i(160, 24)]  # cells along each side; rounds of pressure, even: the result ends in prs[0]

static var _relief := 0  # steps down because the graphics card could not keep up
static var _relieved := 2  # at this effect strength

var level := 2:  # see Visual
	set(i):
		level = i
		if i != _relieved:
			_relieved = i
			_relief = 0
var _grid := Vector2i.ZERO
var _vel: RID
var _fluid: Array[RID] = []  # what belongs to this grid
var _load := 0.0  # share of the time for one picture that the gas takes, smoothed
var _late := 0.0  # how long pictures take, as a share of that time
var _strained := 0.0  # seconds of too much of it, less than 0: of plenty to spare
var _bursts: Array[Dictionary] = []
var _seen_beats := 0
var _burst_i := 0
var _since_burst := 9.0
var _share := PackedFloat32Array()
var _core := Vector3(0, 0, -FAR)  # where the gas gathers
var _drawn := 0.0  # how strongly
var _gathered := 0.0  # how much of it is there by now
var _fallen := Audio.drop
var _wave := 99.0  # seconds since the last drop
var _hard := 0.0  # and how much had gathered for it
var _moved := MAX_CHUNKS  # chunks that took part in the last picture
var _dance := 0.0  # the listener moves along: then there is more of it, and more colour


func _init() -> void:
	draw_shader = "nova"
	params_size = 16 * 62
	render_scale = 0.72
	brightness = 4.0
	_share.resize(12)
	for i in 4:
		_bursts.append({"p": Vector3.FORWARD, "d": Vector3.UP, "t": 9.0, "h": 0.0, "last": 0.25})


func _build() -> void:
	for p: String in ["curl", "advect", "div", "jacobi", "project", "particles", "resize"]:
		_pipeline("fluid_" + p)
	var pos := _sheet(RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT)
	var look := _sheet(RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	_pos_tex.texture_rd_rid = pos
	_look_tex.texture_rd_rid = look
	_lay_out(_wanted())


func _wanted() -> Vector2i:
	return GRIDS[_finest() - _relief]


## Low effect strength begins one step down.
func _finest() -> int:
	return 1 if level == 0 else 2


## Render thread: the grid on which the gas flows. A new one takes over the flow of the old one.
func _lay_out(grid: Vector2i) -> void:
	var before := _fluid
	var first := _owned.size()
	var g := Vector3i.ONE * grid.x
	var t3 := RenderingDevice.TEXTURE_TYPE_3D
	var rgba16 := RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	var r32 := RenderingDevice.DATA_FORMAT_R32_SFLOAT
	var vel := [_texture(t3, g, rgba16), _texture(t3, g, rgba16)]
	var curl := _texture(t3, g, rgba16)
	var prs := [_texture(t3, g, r32), _texture(t3, g, r32)]
	var dvg := _texture(t3, g, r32)
	_bind("curl", "fluid_curl", [vel[0]], [curl])
	_bind("advect", "fluid_advect", [vel[0], curl], [vel[1]])
	_bind("div", "fluid_div", [vel[1]], [dvg])
	_bind("jacobi0", "fluid_jacobi", [prs[0], dvg], [prs[1]])
	_bind("jacobi1", "fluid_jacobi", [prs[1], dvg], [prs[0]])
	_bind("project", "fluid_project", [vel[1], prs[0]], [vel[0]])
	_bind("particles", "fluid_particles", [vel[0]], [_pos_tex.texture_rd_rid, _look_tex.texture_rd_rid])
	_fluid = _owned.slice(first)
	if not before.is_empty():
		_bind("resize", "fluid_resize", [_vel], [vel[0]])
		before.append(_owned.pop_back())
		var list := _rd.compute_list_begin()
		_run(list, "fluid_resize", "resize", grid.x / 8, grid.x / 8, grid.x / 8)
		_rd.compute_list_end()
		_owned = _owned.filter(func(rid: RID) -> bool: return rid not in before)
		before.reverse()  # what depends on something goes first
		for rid in before:
			_rd.free_rid(rid)
	_vel = vel[0]
	_grid = grid


func _simulate(data: PackedByteArray, n: int) -> void:
	super(data, n)
	if _wanted() != _grid:
		_lay_out(_wanted())


## Fewer particles do not help a card that is too slow for the flow itself. When the pictures come
## late because of it the grid gets coarser, and finer again when that would easily fit.
func _watch(dt: float) -> void:
	var hz := 60.0
	var xr := XRServer.primary_interface
	if xr and xr.is_initialized() and float(xr.get("display_refresh_rate")) > 30.0:
		hz = xr.get("display_refresh_rate")
	_load = lerpf(_load, gpu_ms * hz / 1000.0, 1.0 - exp(-dt / 0.5))
	_late = lerpf(_late, dt * hz, 1.0 - exp(-dt / 0.5))
	if _late > 1.1 and _load > (0.4 if chunks == 1 else 0.9):
		_strained = maxf(_strained, 0.0) + dt
	elif _load < 0.15:
		_strained = minf(_strained, 0.0) - dt
	else:
		_strained = 0.0
	if _strained > 2.0 or _strained < -20.0:
		_relief = clampi(_relief + int(signf(_strained)), 0, _finest())
		_strained = 0.0


func _dispatch(list: int, n: int) -> void:
	var g := _grid.x / 8
	_run(list, "fluid_curl", "curl", g, g, g)
	_run(list, "fluid_advect", "advect", g, g, g)
	_run(list, "fluid_div", "div", g, g, g)
	for i in _grid.y:
		_run(list, "fluid_jacobi", "jacobi%d" % (i % 2), g, g, g)
	_run(list, "fluid_project", "project", g, g, g)
	_run(list, "fluid_particles", "particles", 4096 / 64, CHUNK / 4096 * n / 4, 1)


## With the tension the gas is drawn together in front of the listener, and a drop throws it apart.
## Without any notice there is only a soft wave through what is there.
func _gather(dt: float) -> void:
	_drawn = lerpf(_drawn, Audio.tension * (0.5 if Visual.gentle else 1.0), 1.0 - exp(-dt / 0.3))
	_gathered = lerpf(_gathered, _drawn, 1.0 - exp(-dt / (1.0 if _drawn > _gathered else 2.5)))
	# While it is drawn together or the ring runs, its middle stays, wherever one looks.
	if _drawn < 0.02 and _gathered < 0.02 and _wave > 3.0 * RUN and Body.on("head.looks"):
		var looks := global_basis.inverse() * (Body.read("head.looks") as Vector3)
		looks.y = clampf(looks.y, -0.3, 0.3)
		if Vector2(looks.x, looks.z).length() > 0.3:
			_core = looks.normalized() * FAR
	_wave += dt
	if Audio.drop > _fallen + 0.05:
		_wave = 0.0
		_hard = clampf(0.3 + _gathered * 1.2, 0.0, 1.0) * Audio.drop * (0.6 if Visual.gentle else 1.0)
		_rise()
	_fallen = Audio.drop
	_dance = lerpf(_dance, Body.groove, 1.0 - exp(-dt / 2.5))
	_mat.set_shader_parameter("dance", _dance)
	_mat.set_shader_parameter("core", Vector4(_core.x, _core.y, _core.z, maxf(_drawn, _gathered)))


## Two plumes go up on both sides of the core, and nothing else for a while.
func _rise() -> void:
	var side := _core.cross(Vector3.UP).normalized()
	for i in 2:
		_burst_i = (_burst_i + 1) % 4
		var to := side * (i * 2.0 - 1.0)
		_bursts[_burst_i] = {"p": _core + to * 0.7 + Vector3.DOWN * 0.7, "d": (Vector3.UP + to * 0.25).normalized(),
			"t": 0.0, "h": 0.15 + 0.5 * i, "last": 0.9}
	_since_burst = -1.5


func _pack(dt: float) -> PackedByteArray:
	_watch(dt)
	_gather(dt)
	var f := PackedFloat32Array([dt, _time, Audio.beat, Audio.energy,
		Audio.bass, Audio.mid, Audio.treb, 0.0, _grid.x, DOMAIN, _frame, 7.0 * _grid.x / 160.0])  # eddies as strong on every grid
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
			- p.normalized() * 0.5 * cos(ph * 0.31 + i * 0.7)).normalized() * (3.0 + 42.0 * e * gentle * (0.55 + 0.9 * gentle * Audio.beat)) * (1.0 - 0.6 * _drawn)
		sum += 0.10 + _share[i]  # light follows slowly, only the push is instant
		f.append_array([p.x, p.y, p.z, 0.30 + 0.4 * _drawn + 0.2 * _dance, d.x, d.y, d.z, sum, i / 12.0 * 0.75, e, 0, 0])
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
		b.last = 0.25
	for b in _bursts:
		b.t += dt
		var k := exp(-float(b.t) / b.last)
		var d: Vector3 = b.d * 70.0 * gentle * k * (0.25 / b.last)
		sum += 0.7 * k
		f.append_array([b.p.x, b.p.y, b.p.z, 0.36 + 0.2 * _dance, d.x, d.y, d.z, sum, b.h, k * 2.0, 0, 0])
	f.append_array(_pack_hands(4.5, 9.0, 34.0))
	var axis := DISC.normalized().rotated(Vector3.UP, atan2(-_core.x, -_core.z))
	var run := REACH * exp(-_wave / RUN) / RUN * smoothstep(0.0, 0.15, _wave) * _hard
	f.append_array([_core.x, _core.y, _core.z, _drawn, axis.x, axis.y, axis.z, REACH * (1.0 - exp(-_wave / RUN)), run * 1.15, run * 0.4,
		_moved * CHUNK / 4096, 0])
	_moved = chunks
	return f.to_byte_array()
