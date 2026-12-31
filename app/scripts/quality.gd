class_name Quality
extends RefCounted
## How finely the visuals are drawn, how their edges are smoothed and how many particles there are:
## as much as the graphics card manages without a frame being late.

enum { PLAIN, FINER, FILTERED }  # edges as they come, drawn finer from the start, or smoothed in the finished picture
const FINENESS: Array[float] = [1.6, 2.0, 2.4]  # `a_quality` for low, medium, ultra; see fineness() in common.gdshaderinc
const SIZES: Array[float] = [0.75, 1.0, 1.2]
const RIM: Array[float] = [20.0, 40.0, 70.0]  # percent from the middle of the view that get every pixel, in the headset
const BARE := 1.2  # milliseconds for a picture without any visual
const USUAL := 6.0  # and with one, as long as nothing better is known

var visuals: Visuals
var xr: XRInterface  # null in the window
var desk: Desk
var twin: SideBySide
var resting := false  # nobody looks

var _thrift := Thrift.new()
var _gpu_ms := 0.0
var _frame_ms := 11.0
var _clock := 0.0
var _slow_checks := 0
var _slow := 0.0
var _light := 1.0  # the light renderer: 0 with fewer steps, 1 with all of them
var _size := -1.0
var _rim := -1.0
var _cost := {}  # id of a visual -> milliseconds it takes when it is alone
var _smooth := -1  # how edges are smoothed now
var _stats := OS.has_environment("KR_STATS")
var _fixed := OS.has_environment("KR_CHUNKS")  # the number of particles
var _zoom := float(OS.get_environment("KR_SCALE")) if OS.has_environment("KR_SCALE") else 1.0
## Makes many pixels of fewer without going soft. A Mac has a way of its own, which costs it least.
var _enlarger := Viewport.SCALING_3D_MODE_BILINEAR if RenderingServer.get_current_rendering_method() != "forward_plus" \
	else Viewport.SCALING_3D_MODE_METALFX_SPATIAL if OS.get_name() == "macOS" else Viewport.SCALING_3D_MODE_FSR


func _init(of: Visuals) -> void:
	visuals = of


## Whatever draws the visual at the moment.
func views() -> Array[Viewport]:
	return [twin.eyes[0], twin.eyes[1]] if twin else [visuals.get_viewport()]


## The views are others than before.
func start_over() -> void:
	_size = -1.0
	_smooth = -1


func follow(delta: float) -> void:
	if not visuals.rich:
		_follow_light(delta)
		return
	RenderingServer.global_shader_parameter_set("a_quality", FINENESS[visuals.level])
	if resting or desk and desk.away:  # nothing is drawn, and what was measured last says nothing
		_clock = -1.0
		return
	var sim := visuals.sim
	var draw := 0.0
	for view in views():
		draw += RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid())
	_gpu_ms = lerpf(_gpu_ms, draw + (sim.gpu_ms if sim else 0.0), 0.08)
	_frame_ms = lerpf(_frame_ms, delta * 1000.0, 0.08)
	if visuals.blending():
		_clock = -1.0
	var id := visuals.ids[maxi(visuals.shown(), 0)]
	_smooth_edges()
	if xr:
		_shade_rim()
	_resize(id)
	_clock += delta
	if _clock < 0.7:
		return
	_clock = 0.0
	_cost[id] = _gpu_ms
	if (not sim or sim.chunks == 1) and _thrift.weigh(id, _gpu_ms, _frame_ms, 0.7, _budget()):
		return
	if sim and not _fixed:
		_fill(sim)
	if _stats:
		_tell(sim)


## What has to be drawn once, so that nothing stalls later: with and without finer edges. The filter over
## the finished picture is only for the window, it has not been tried with two eyes.
static func ways(eyes: bool) -> Array[int]:
	return [PLAIN if eyes else FILTERED, FINER]


## The most demanding of what is to be seen, see Visual.made_of.
func _made_of() -> int:
	return visuals.on_stage().reduce(func(most: int, v: Visual) -> int:
		return mini(most, Visual.PIXELS if v.sharpness < 1.0 else v.made_of), Visual.PIXELS)


## Pictures without hard edges look the same with fewer pixels. In the headset _shade_rim() sees to that.
func _sharpness() -> float:
	return visuals.on_stage().reduce(func(least: float, v: Visual) -> float:
		return minf(least, v.sim.render_scale if v.sim else 1.0 if xr else v.sharpness), 1.0)


## Smoothing in the finished picture is for outlines that arise in a shader. Real edges are drawn finer.
## Where fewer pixels are enough there are none.
func _smooth_edges() -> void:
	var how := visuals.trying
	if how < 0:
		how = FINER if _sharpness() == 1.0 and _made_of() != Visual.PIXELS else PLAIN
		if xr == null and visuals.on_stage().any(func(v: Visual) -> bool: return v.edges):
			how = FILTERED
	if how == _smooth:
		return
	_smooth = how
	for view in views():
		RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
		view.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if how == FILTERED else Viewport.SCREEN_SPACE_AA_DISABLED
		view.msaa_3d = Viewport.MSAA_4X if how == FINER else Viewport.MSAA_DISABLED


## Towards the rim of the view, where lenses blur and nobody looks straight at, one shade does for
## several pixels. That saves up to half of the time. Thin lines would turn into stairs, so with them only
## for the moment in which two visuals are drawn at once. Another size of the picture would do too, but then
## the graphics card lays out its memory anew, and a frame is late.
func _shade_rim() -> void:
	var rim := RIM[0]
	if not visuals.blending():
		rim = 100.0 if _made_of() == Visual.LINES else RIM[visuals.level]
	for v in visuals.on_stage():  # soft pictures need fewer pixels, see _sharpness()
		rim = minf(rim, RIM[visuals.level] * v.sharpness * v.sharpness) if v.sharpness < 1.0 else rim
	if rim != _rim:
		_rim = rim
		xr.set("vrs_min_radius", rim)
		visuals.get_viewport().vrs_mode = Viewport.VRS_XR


## While one visual turns into the next both are drawn. Known from before is what each of them costs,
## so the picture is made just as much smaller for that time as it takes to be on time.
func _squeeze() -> float:
	if xr or not visuals.blending() or visuals.leaving == "":
		return 1.0
	var both := 0.0
	for id: String in [visuals.leaving, visuals.ids[visuals.index]]:
		both += maxf(_cost.get(id, USUAL) - BARE, 0.0)
	return clampf(sqrt((_budget() * 0.8 - BARE) / maxf(both, 0.1)), 0.6, 1.0)


func _resize(id: String) -> void:
	# What is meant for the many pixels of a headset looks jagged in a small window. What one eye
	# gets to see counts, not both together; if that is too much, see thrift.gd.
	var few := 1.0
	if desk:
		var seen := twin.picture() if twin else visuals.get_window().size
		few = maxf(sqrt(2560.0 * 1440.0 / maxf(seen.x * seen.y, 1.0)), 1.0)
	var size := minf(minf(snappedf(_sharpness() * few, 0.05), 1.0) * SIZES[visuals.level], 1.0)
	size = snappedf(size * _thrift.scale(id) * _squeeze(), 0.01)
	if size == _size:
		return
	_size = size
	for view in views():
		if desk:
			view.scaling_3d_mode = _enlarger if size < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
		view.scaling_3d_scale = size * _zoom
	_clock = -1.0


## Adds a million particles at a time while there is time for them. The rest is left for SteamVR's
## compositor and the video encoder. Wide dead band and two bad readings before shrinking, so the count
## settles. A long frame alone says nothing: it may only have waited for the screen.
func _fill(sim: GpuSim) -> void:
	var budget := 1000.0 / _refresh_rate()
	var idle: bool = _gpu_ms < budget * [0.30, 0.62, 0.74][visuals.level]
	var late: bool = _gpu_ms > budget * [0.45, 0.78, 0.88][visuals.level] or (_frame_ms > budget * 1.12 and not idle)
	_slow_checks = _slow_checks + 1 if late else 0
	if _slow_checks >= 2:
		sim.chunks = maxi(sim.chunks - 1, 1)
		_slow_checks = 0
		_clock = -2.0
	elif idle and _slow_checks == 0:
		sim.chunks = mini(sim.chunks + 1, GpuSim.MAX_CHUNKS)


## Milliseconds there are for a frame. In a window it has to be smooth, and a faster screen is no reason
## to draw less.
func _budget() -> float:
	return 1000.0 / (_refresh_rate() if xr else 60.0)


## Pictures per second to be reached: what headset or screen can show.
func _refresh_rate() -> float:
	var hz: Variant = xr.get("display_refresh_rate") if xr else DisplayServer.screen_get_refresh_rate(visuals.get_window().current_screen)
	if hz and hz > 30.0:
		return hz if xr else minf(hz, 120.0)
	return 90.0 if xr else 60.0


## The light renderer, as on the Quest: trades steps of the marched visuals for frame rate.
func _follow_light(delta: float) -> void:
	if xr == null:
		return
	_slow = lerpf(_slow, 1.0 if delta > 1.0 / 62.0 else 0.0, 0.03)
	var goal := -0.25 if _slow > 0.15 else (0.03 if _slow < 0.02 else 0.0)
	_light = clampf(_light + goal * delta, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set("a_quality", _light)


func _tell(sim: GpuSim) -> void:
	var at := visuals.get_viewport().get_camera_3d().global_position
	print("WERTE phase=%.1f energy=%.2f takt=%.2f mitte=%s kopf=%s %s" % [Audio.phase, Audio.energy, Audio.clock.confidence,
		visuals.global_position.snapped(Vector3.ONE * 0.01), at.snapped(Vector3.ONE * 0.01), visuals.state()])
	print("STATS %s chunks=%d gpu=%.2f sim=%.2f frame=%.2f size=%s" % [visuals.names[visuals.shown()], sim.chunks if sim else 0, _gpu_ms,
		sim.gpu_ms if sim else 0.0, _frame_ms, xr.get_render_target_size() if xr else Vector2(visuals.get_viewport().size)])
