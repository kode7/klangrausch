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
signal delayed(what: String)  # is wanted, but not ready yet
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
var _late := -1  # one that is wanted, but not ready yet
var _anew := false  # the one that is shown gives way to its own new version
var _mix := 1.0
var _lands := 0.0  # place in the music where the new one has to stand, 0 if that does not matter
var all_first := false  # nothing is shown before every visual is ready, see _get_ready()
var resting := false  # none but the first is made ready: something is on that must not jerk
var _fit := {}  # ids of those that are
var _pace := -1.0  # how long the graphics card takes: seconds for each shader
var _cooking := ""  # the one that is being made ready
var _urgent := ""  # and this one comes next, see ready_up()
var _warming := false  # and is drawn just now
var _trying := 0  # with edges smoothed in the finished picture (1) or before (2)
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
	if not rich:
		for id in ids:
			if not _own(id):
				_fit[id] = true


func _ready() -> void:
	add_child(modules)
	for id in ids:
		if not _own(id):  # those wait until it is written down that they run, see workshop.gd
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


func _own(id: String) -> bool:
	return modules.info(id).has("own")


## A module that arrived while the app runs, or only what is said about it. Its place, -1 if it cannot be shown.
func take_in(id: String, fresh := true) -> int:
	var i := ids.find(id)
	if modules.info(id).is_empty():
		return i
	if i < 0:
		i = ids.size()
		ids.append(id)
		names.append("")
	names[i] = modules.info(id).name
	_anew = _anew or (fresh and i == index)
	return i


## A module that is gone for good. Nobody may see it any more: the places behind it move up.
func drop(i: int) -> void:
	_fit.erase(ids[i])
	_lasting.erase(ids[i])
	ids.remove_at(i)
	names.remove_at(i)
	index -= int(index > i)
	_next = -1 if _next == i else _next - int(_next > i)
	_late = -1 if _late == i else _late - int(_late > i)


## Is it on stage, or being made ready?
func busy_with(i: int) -> bool:
	return index == i or _next == i or blending() or _cooking == ids[i]


## Everything has been drawn once, so nothing stalls from here on.
func warmed_up() -> bool:
	return ids.all(func(id: String) -> bool: return id in _fit)


func is_ready(i: int) -> bool:
	return ids[i] in _fit


## Is there something to see, or could there be?
func begun() -> bool:
	return _now != null or warmed_up()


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


## Gets one visual ready: the graphics card translates its shaders, and it is drawn once unseen.
## Otherwise it would stall everything when it is needed. On a machine that has not seen this version
## yet all of them together take about a minute, later a few seconds. So whoever sits at a window
## waits only for the first one. The others are built out of sight while it plays: nothing waits for
## the translation of what is not drawn, it runs on threads of its own.
func _get_ready(id: String) -> void:
	_cooking = id
	var inside: String = modules.info(id).get("inside", "")
	modules.workshop.risk(inside, true)
	_think_ahead(id)
	var folder := await _fetch_shaders(id)
	while _tasks.has(folder) and not WorkerThreadPool.is_task_completed(_tasks[folder].task):
		await _frame()
	while blending():  # building takes a moment
		await _frame()
	var at_once := _now == null and (all_first or _pace < 0.0)
	var v := _build(ids.find(id))
	_side(v, -1.0)  # as if it had already left
	var kinds := {}
	for m in v.mats:
		kinds[m.shader] = true
	var weight := 0.5 + kinds.size()
	if not at_once:
		v.visible = false
		await get_tree().create_timer(clampf(_pace * weight * 1.2, 0.2, 10.0)).timeout
		while blending() or not can_process():
			await _frame()
		v.visible = true
	_warming = true
	var t := Time.get_ticks_usec()
	var longest := 0.0
	for turn in (2 if at_once else 1):  # with both kinds of edge smoothing, if nobody is watching
		_trying = turn + 1 if at_once else 0
		for i in 4:
			var before := Time.get_ticks_usec()
			await _frame()
			longest = maxf(longest, (Time.get_ticks_usec() - before) * 1e-6)
		if at_once and turn == 0:
			_pace = maxf(_pace, (Time.get_ticks_usec() - t) * 1e-6 / weight)
	if not at_once and longest > 0.12:  # it was not given enough time
		_pace += longest / weight
	_trying = 0
	v.queue_free()
	await _frame()
	_fit[id] = true
	modules.workshop.risk(inside, false)
	_warming = false
	_cooking = ""
	if warmed_up():
		print("Visuals vorbereitet nach %.1f s" % (Time.get_ticks_msec() * 0.001))


## The next frame that is drawn. A window that is covered draws none.
func _frame() -> void:
	await get_tree().process_frame
	while not can_process():
		await get_tree().process_frame


func _fetch_shaders(id: String) -> String:
	var v := _make(id)
	for file in ResourceLoader.list_directory(v.folder()):
		var path := v.folder().path_join(file)
		if file.get_extension() != "gdshader" or v.kept.has(file):
			continue
		ResourceLoader.load_threaded_request(path)
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await _frame()
		v.kept[file] = ResourceLoader.load_threaded_get(path)
	var folder := v.folder()
	v.free()
	return folder


## What is wanted comes first, then what follows in the line.
func _unready() -> String:
	if _urgent in ids and _urgent not in _fit:
		return _urgent
	if _next >= 0 and ids[_next] not in _fit:
		return ids[_next]
	for k in ids.size():
		var id := ids[(maxi(index, 0) + k) % ids.size()]
		if id not in _fit:
			return id
	return ""


## Makes a module that has just been fetched ready, while another visual goes on.
func ready_up(id: String) -> void:
	if id not in ids:
		return
	_fit.erase(id)
	_urgent = id
	while id in ids and id not in _fit:
		await get_tree().process_frame


## How many are ready, for whoever waits for all of them.
func ready_count() -> int:
	return ids.size() - ids.filter(func(id: String) -> bool: return id not in _fit).size()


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
	if _cooking == "" and not warmed_up() and not (resting and is_ready(0)):
		_get_ready(_unready())
	if _now == null and not warmed_up() and (all_first or _next < 0 or ids[_next] not in _fit):
		return
	if _next == index and not _anew:
		_next = -1
	var begins := false
	if _next >= 0 and ids[_next] not in _fit:
		if _late != _next and _now:
			delayed.emit(names[_next])
		_late = _next
	elif _next >= 0 and not blending() and not _warming:
		if _late == _next:
			_lands = 0.0
		_late = -1
		_begin(_next)
		_next = -1
		begins = true
	# Also while the next one is not ready yet: getting it ready waits for the end of the blend.
	if blending() and not begins:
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
	modules.workshop.risk(modules.info(ids[i]).get("inside", ""), true)
	_now = _build(i)
	if _old == null:
		print("Erstes Visual nach %.1f s: %s" % [Time.get_ticks_msec() * 0.001, names[i]])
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
		modules.workshop.risk(_old.folder(), false)
		_old.queue_free()
		_old = null


func _side(v: Visual, side: float) -> void:
	for m in v.mats:
		m.set_shader_parameter("mix_side", side)
	if v.sim:
		v.sim.mix_side(side)


## Heavy pixel shaders without hard edges look the same at a lower resolution.
func render_scale() -> float:
	if _trying > 0:
		return 0.7 if _trying == 1 else 1.0
	var least := 1.0
	for v: Visual in [_old, _now]:
		if v:
			least = minf(least, v.sim.render_scale if v.sim else v.sharpness)
	return least


## Do outlines have to be smoothed in the finished picture? While warming up in the first round.
func edges() -> bool:
	if _trying > 0:
		return _trying == 1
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
var worn := false  # seen in a headset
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
	if worn and _now.room:
		by = Vector3.ZERO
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
	if worn and v.room:  # nor does it run on, if one has only just come to stand in it
		v.spin *= exp(-delta * 6.0)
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
