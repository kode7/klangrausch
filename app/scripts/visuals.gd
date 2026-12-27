class_name Visuals
extends Node3D
## Shows the visuals, each of them a module. Two exist only while one dissolves into the next.
## Within a session a visual is addressed by its place in `ids`; what is saved are the ids.

## The order in which they appear until someone lays their own line.
const FIRST: Array[String] = [
	"supernova", "strange-attractor", "quallen", "tunnel", "partikelgalaxie", "trance", "lichtrenner",
	"kaleidoskop", "metaballs", "fadenspiel", "fraktal", "oszilloskop-baender", "funkenflug", "chladni-figuren",
]

signal plopped(hand: int)  # something thrown has arrived
signal appeared(info: Dictionary)  # the manifest of what is on its way in

# The elastic band of a grip, see hold().
const SHARE := 0.5  # of the way of the hand
const BAND := 5.0  # its strength: radians per second it would swing with
const CALM := 0.5  # 1: without swinging over

var modules := Modules.new()
var ids: Array[String] = []
var names: Array[String] = []
var rich := GpuSim.supported()
var sim: GpuSim:
	get: return _now.sim if _now else null
var index := -1  # the one that is shown or on its way in
var grips: Array[bool] = [false, false]
var worst_ms := 0.0  # longest frame of the last blend
var _next := -1
var _anew := false  # the one that is shown gives way to its own new version
var _mix := 1.0
var _lands := 0.0  # place in the music where the new one has to stand, 0 if that does not matter
var _warm := 0  # visuals prepared so far
var _warm_goal := 0
var _warm_frames := 0
var _warming := false
var _now: Visual
var _old: Visual
var _kept := {}  # folder of a module -> what it keeps
var _lasting := {}  # id -> what it goes on with
var _tasks := {}  # folder of a module -> its arithmetic on another thread


func _init() -> void:
	for id: String in FIRST + modules.ids():
		if id not in ids and not modules.info(id).is_empty():
			ids.append(id)
			names.append(modules.info(id).name)
	_warm_goal = ids.size() * 2 if rich else 0


func _ready() -> void:
	add_child(modules)
	for id in ids:
		_think_ahead(id)


func _exit_tree() -> void:
	for folder: String in _tasks:
		WorkerThreadPool.wait_for_task_completion(_tasks[folder].task)
		_tasks[folder].by.free()
	_tasks.clear()


## `lands`: the blend is over after exactly so many seconds, because a drop falls then.
func show_visual(i: int, lands := 0.0) -> void:
	_next = posmod(i, count())
	_lands = Audio.clock.time + lands if lands > 0.0 else 0.0


func count() -> int:
	return ids.size()


## A module that arrived while the app runs. Its place, -1 if it cannot be shown.
func take_in(id: String) -> int:
	var i := ids.find(id)
	if modules.info(id).is_empty():
		return i
	if i < 0:
		i = ids.size()
		ids.append(id)
		names.append("")
	names[i] = modules.info(id).name
	_anew = _anew or i == index
	return i


## Everything has been drawn once, so nothing stalls from here on.
func warmed_up() -> bool:
	return _warm >= _warm_goal


func shown() -> int:
	return _next if _next >= 0 else index


## A new instance with everything it may count on, not built yet.
func _make(id: String) -> Visual:
	var v := modules.make(id)
	if v == null:
		v = Visual.new()  # rather nothing to see than a crash
	v.host = self
	v.title = modules.info(id).name
	v.rich = rich
	v.level = level
	v.rays = rays
	v.chance = float(OS.get_environment("KR_CHANCE")) if OS.has_environment("KR_CHANCE") else randf()
	if not _kept.has(v.folder()):
		_kept[v.folder()] = {}
	v.kept = _kept[v.folder()]
	return v


func _think_ahead(id: String) -> void:
	var v := _make(id)
	if _tasks.has(v.folder()):
		v.free()
		return
	var job := {"by": v, "result": {}}
	job.task = WorkerThreadPool.add_task(func() -> void: job.result = v.ahead())
	_tasks[v.folder()] = job


func _build(i: int) -> Visual:
	var v := _make(ids[i])
	var folder := v.folder()
	if _tasks.has(folder):
		var job: Dictionary = _tasks[folder]
		WorkerThreadPool.wait_for_task_completion(job.task)
		v.kept.merge(job.result)
		job.by.free()
		_tasks.erase(folder)
	add_child(v)
	v.build()
	v.set_meta("began", _values(v))
	for name: String in _lasting.get(ids[i], {}):
		if name in v.lasting:
			v.set(name, _lasting[ids[i]][name])
	v.light()
	return v


static func _values(v: Visual) -> Dictionary:
	var out := {}
	for name in v.lasting:
		out[name] = v.get(name)
	return out


## Draws every visual once, invisibly and with both kinds of edge smoothing, before the
## first one appears. Otherwise the first switch to each would stall the headset.
func _prepare() -> void:
	if _warm_frames == 0:
		RenderingServer.global_shader_parameter_set("a_mix", 0.0)
		_now = _build(_warm % ids.size())
		_side(_now, 1.0)
	_warm_frames += 1
	if _warm_frames > 3:
		_now.queue_free()
		_now = null
		_warm_frames = 0
		_warm += 1


## Makes a module that has just been fetched ready, while another visual goes on: the graphics
## card gets its shaders and has time to translate them, then it is drawn once unseen.
func ready_up(id: String) -> void:
	var i := ids.find(id)
	if i < 0:
		return
	_think_ahead(id)
	var v := _make(id)
	for file in ResourceLoader.list_directory(v.folder()):
		var path := v.folder().path_join(file)
		if file.get_extension() != "gdshader":
			continue
		ResourceLoader.load_threaded_request(path)
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		v.kept[file] = ResourceLoader.load_threaded_get(path)
	v.free()
	await get_tree().create_timer(2.0).timeout
	while blending() or _now == null or not warmed_up():
		await get_tree().process_frame
	_warming = true
	v = _build(i)
	_side(v, -1.0)  # as if it had already left
	for frame in 4:
		await get_tree().process_frame
	v.queue_free()
	_warming = false


## See Audio.sane.
func _mend(v: Visual) -> void:
	for name in v.lasting:
		if v.get(name) is float:
			v.set(name, Audio.sane(v.get(name), v.get_meta("began")[name], v.title + " " + name))


func blending() -> bool:
	return _mix < 1.0


## About four beats.
static func blend_time() -> float:
	return clampf(Audio.clock.period * 4.0, 2.0, 3.2)


## It answers a drop by itself, see Visual.peaks.
func peaks() -> bool:
	return _now != null and _now.peaks


## Do hands hold on to it, or to something in it?
func gripped() -> bool:
	return _now != null and (_now.held or true in grips or _now.holding(0) or _now.holding(1) or _now.links.any(func(l: Link) -> bool: return l.led()))


## How far one can walk about in it, see Visual.roam.
func roam() -> float:
	return _now.roam if _now else 2.0


## Is this the visual that is staying, not the one on its way out?
func leading(v: Visual) -> bool:
	return v == _now


func _process(delta: float) -> void:
	if not position.is_finite():
		position = Vector3(Audio.sane(position.x, 0.0, "Mitte x"), Audio.sane(position.y, 0.0, "Mitte y"), Audio.sane(position.z, 0.0, "Mitte z"))
	_mix = Audio.sane(_mix, 1.0, "mix")
	if not warmed_up():
		_prepare()
		return
	if _next == index and not _anew:
		_next = -1
	if _next >= 0 and not blending() and not _warming:
		_begin(_next)
		_next = -1
	elif blending():
		worst_ms = maxf(worst_ms, delta * 1000.0)
		if _lands > 0.0 and _next < 0:
			# By the music, not by the frames. Should it stop or jump, the blend still comes to an end.
			var left := maxf(_lands - Audio.clock.time, delta)
			_mix = minf(_mix + delta * maxf((1.0 - _mix) / left, 0.2), 1.0)
		else:  # pushed on by each beat; hurried when the next is waiting
			var time := blend_time() / (3.0 if _next >= 0 else 1.0)
			_mix = minf(_mix + minf(delta, 0.05) / time * lerpf(1.0, Audio.surge, 0.6), 1.0)
		if not blending():
			_finish()
	var rs := RenderingServer
	rs.global_shader_parameter_set("a_mix", _mix)
	rs.global_shader_parameter_set("a_centre", global_position)
	for i in 2:
		rs.global_shader_parameter_set("a_lamp%d" % i, lamps[i])
	for v: Visual in [_old, _now]:
		if v:
			_mend(v)
			if v == _now:  # the one on its way out stays as the body left it
				for l in v.links:
					l.follow(delta)
			v.step(delta)
			_step_hands(v, minf(delta, 0.05))


func _begin(i: int) -> void:
	_old = _now
	if _old:
		_lasting[ids[index]] = _values(_old)
	_anew = false
	index = i
	_now = _build(i)
	appeared.emit(modules.info(ids[i]))
	_mix = 0.0
	worst_ms = 0.0
	_side(_now, 1.0)
	if _old:
		_side(_old, -1.0)
		# Both share the graphics card for a moment, so both bring fewer particles.
		if _old.sim:
			_old.sim.thin_out(maxi(_old.sim.chunks / 2, 1))
		if sim:
			sim.thin_out(2)


func _finish() -> void:
	_side(_now, 0.0)
	if _old:
		print("BLENDE %s -> %s, laengstes Bild %.1f ms" % [_old.title, _now.title, worst_ms])
		_old.queue_free()
		_old = null


func _side(v: Visual, side: float) -> void:
	for m in v.mats:
		m.set_shader_parameter("mix_side", side)
	if v.sim:
		v.sim.mix_side(side)


## Heavy pixel shaders without hard edges look the same at a lower resolution.
func render_scale() -> float:
	if not warmed_up():
		return 0.7 if _warm < ids.size() else 1.0
	var least := 1.0
	for v: Visual in [_old, _now]:
		if v:
			least = minf(least, v.sim.render_scale if v.sim else v.sharpness)
	return least


## Do outlines have to be smoothed in the finished picture? While warming up in the first round.
func edges() -> bool:
	if not warmed_up():
		return _warm < ids.size()
	return (_now != null and _now.edges) or (_old != null and _old.edges)


## Has the visual come to an end of its own? Null if it has none.
func ended() -> Variant:
	return _now.ended() if _now and _now.tells else null


## For the log.
func state() -> Dictionary:
	return _values(_now) if _now else {}


## Ray-traced mirror images where a visual has them: the light-cycle city and the metaballs.
var traced := false:
	set(on):
		traced = on
		_light()
var rays: bool:
	get: return traced and rich
var level := 1:  # effect strength: 0 low, 1 medium, 2 ultra
	set(i):
		level = clampi(i, 0, 2)
		_light()


func _light() -> void:
	for v: Visual in [_old, _now]:
		if v:
			v.level = level
			v.rays = rays
			v.light()


# --- Hands --------------------------------------------------------------------------------

## Where hands that pull a trigger or move point (seen from the listener) and how strongly.
var lamps: Array[Vector4] = [Vector4(0, 0, -1, 0), Vector4(0, 0, -1, 0)]


## Slow on and off, so that hammering the trigger cannot turn into flashes. The faint light of a
## hand that merely moves (`on` up to 0.5) is pulled along as if on a leash: a sweep takes it
## with it, but a hand that swings in time does not make everything near it swing and flicker.
func shine(i: int, dir: Vector3, on: float, delta: float) -> void:
	if not dir.is_finite() or dir.length_squared() < 0.01:
		return
	var old := Vector3(lamps[i].x, lamps[i].y, lamps[i].z)
	var pace := maxf(lerpf(0.8, 18.0, smoothstep(0.5, 1.0, on)), 8.0 * smoothstep(0.4, 0.9, old.angle_to(dir)))
	var now := dir.normalized() if lamps[i].w < 0.02 else old.lerp(dir.normalized(), 1.0 - exp(-delta * pace)).normalized()
	if not now.is_finite() or now == Vector3.ZERO:
		now = dir.normalized()
	lamps[i] = Vector4(now.x, now.y, now.z, lerpf(lamps[i].w, on, 1.0 - exp(-delta / 0.28)))


## A held grip pulls at what is in front as if by an elastic band: it gathers speed, catches up,
## swings a little too far and comes to rest, half as far as the hand has gone. `by` is this
## frame's rotation in radians, `nearer` how far the hand came towards the listener in metres.
func hold(by: Vector3, nearer: float) -> void:
	if _now == null or not by.is_finite() or not is_finite(nearer):
		return
	_now.held = true
	_now.band = (_now.band + by * SHARE).limit_length(1.6)
	_now.band_pull = clampf(_now.band_pull + nearer * 3.0 * SHARE, -1.0, 1.0)


## This one stays where it is and turns around its own middle, like a globe on its stand.
func pinned() -> bool:
	return _now != null and _now.pinned != null


func middle() -> Vector3:
	return _now.pinned.global_position


func feels_grip() -> bool:
	return _now != null and _now.feels_grip


func hand_light() -> float:
	return _now.hand_light if _now else 0.0


func claims(what: String, hand: int) -> bool:
	return _now != null and _now.claims(what, hand)


func steer(side: int) -> bool:
	return _now != null and _now.steer(side)


func catch(hand: int) -> bool:
	return _now != null and (_now.claims("grip", hand) or _now.catch(hand))


func holding(hand: int) -> bool:
	return _now != null and (_now.claims("grip", hand) or _now.holding(hand))


func _step_hands(v: Visual, delta: float) -> void:
	if v.held:
		v.spin = (v.spin + (v.band * BAND * BAND - v.spin * 2.0 * CALM * BAND) * delta).limit_length(6.0)
		v.band -= v.spin * delta
		v.pull_speed += (v.band_pull * BAND * BAND - v.pull_speed * 2.0 * CALM * BAND) * delta
		v.band_pull -= v.pull_speed * delta
	else:  # let go: it runs on by itself
		v.band = Vector3.ZERO
		v.band_pull = 0.0
		v.spin *= exp(-delta * v.settles)
		v.pull_speed *= exp(-delta * 3.0)
		v.pull *= exp(-delta / 6.0)
	v.pull = clampf(v.pull + v.pull_speed * delta, -1.0, 1.0)
	v.held = false
	if v.spin.length() > 0.0005:
		v.grab = (Basis(v.spin.normalized(), v.spin.length() * delta) * v.grab).orthonormalized()
		if not v.grab.is_finite():
			v.grab = Basis.IDENTITY
			v.spin = Vector3.ZERO
	for m in v.mats:
		m.set_shader_parameter("grab", v.grab)
		m.set_shader_parameter("pull", v.pull)
	if v.whole:
		v.basis = v.grab
	elif v.pinned:
		v.pinned.basis = v.grab
	v.turned(delta)
