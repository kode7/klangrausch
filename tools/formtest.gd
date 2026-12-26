extends SceneTree
## Plays loud and quiet music to three visuals without a window; see tools/formtest.sh.

const DT := 1.0 / 60.0

var bad := 0
var audio: Node


func expect(what: String, good: bool, seen := "") -> void:
	print("FORMTEST %s: %s%s" % ["ok" if good else "FEHLER", what, " (%s)" % seen if seen else ""])
	bad += int(not good)


func _init() -> void:
	go.call_deferred()


func go() -> void:
	await process_frame
	audio = root.get_node("Audio")
	audio.set_process(false)
	trance()
	threads()
	story()
	quit(bad)


## Seconds until this comes true, in music this loud; INF if it never does.
func until(v: Node3D, energy: float, longest: float, done: Callable) -> float:
	audio.energy = energy
	for n in int(longest / DT):
		v.step(DT)
		if done.call():
			return n * DT
	return INF


func start(id: String) -> Node3D:
	var v: Node3D = load("res://modules/%s/main.gd" % id).new()
	root.add_child(v)
	v.build()
	v.set_process(false)
	return v


func trance() -> void:
	audio.part = 0
	var v := start("trance")
	var next := func(from: int) -> Callable: return func() -> bool: return v._form != from
	until(v, 0.5, 5.0, func() -> bool: return false)
	audio.part = 1
	expect("Trance hält eine Form, auch wenn der Teil gleich wechselt", until(v, 0.5, 12.0, next.call(v._form)) == INF)
	var late := until(v, 0.5, 60.0, next.call(v._form)) + 17.0
	expect("ohne neuen Teil wechselt sie nach 40 s", absf(late + 12.0 - 40.0) < 0.5, "%.1f s" % (late + 12.0))
	until(v, 0.5, 25.0, func() -> bool: return false)
	audio.part = 2
	expect("nach 25 s bringt ein neuer Teil sofort die nächste", until(v, 0.5, 5.0, next.call(v._form)) < 0.05)
	var least := 1.0
	var leap := 0.0
	var before := Vector4.ZERO
	for n in int(14.0 / DT):
		v.step(DT)
		var form: Vector4 = v.mats[0].get_shader_parameter("form")
		least = minf(least, form.x + form.y + form.z + form.w)
		leap = maxf(leap, (form - before).length() if n > 0 else 0.0)
		before = form
	expect("der Übergang bleibt weich", least > 0.999 and leap < 0.004, "höchstens %.4f je Bild" % leap)
	# The same loudness is a deep breath in a quiet piece and a shallow one in a loud piece.
	until(v, 0.25, 90.0, func() -> bool: return false)
	until(v, 0.5, 4.0, func() -> bool: return false)
	var deep: float = v._breath
	until(v, 0.9, 90.0, func() -> bool: return false)
	until(v, 0.5, 4.0, func() -> bool: return false)
	expect("der Atem folgt dem Stück", deep > 0.9 and v._breath < 0.2, "%.2f und %.2f" % [deep, v._breath])
	v.free()
	falls("Drop 20 s vorher bekannt", 20.0, INF)
	falls("Drop 5 s vorher bekannt", 5.0, INF)
	falls("Drop abgesagt", 20.0, 3.0)


## Trance with a drop that comes in sight so many seconds before it falls, or is called off that long before.
func falls(what: String, seen: float, off: float) -> void:
	var v := start("trance")
	until(v, 0.5, 10.0, func() -> bool: return false)  # so the first form has stood long enough
	audio.clock.time = 100.0
	var at: float = audio.clock.time + seen
	audio.score.events.append(Vector3(at, load("res://scripts/score.gd").DROP, 1.0))
	var old: int = v._form
	var most := {}  # the fastest change of each value per second
	var before := {}
	var slowest := INF
	var ready := 0.0
	for n in int((seen + 14.0) / DT):
		audio.clock.time += DT
		var wait: float = at - audio.clock.time
		if off < INF and wait < off:
			audio.score.events.clear()
			wait = INF
		if wait <= 0.0 and wait > -DT:
			audio.drop = 1.0
			audio.part += 1
			ready = v._melt if v._form != old else 0.0
		audio.tension = pow(1.0 - wait / 8.0, 2.0) if wait > 0.0 and wait < 8.0 else 0.0
		audio.drop *= exp(-DT / 2.5)
		var drift: float = v._drift
		v.step(DT)
		var now := {"Form": smoothstep(0.0, 1.0, v._melt), "Atem": v._breath, "Tiefe": v._deep, "Fluss": (v._drift - drift) / DT}
		slowest = minf(slowest, now.Fluss)
		for key: String in before:
			most[key] = maxf(most.get(key, 0.0), absf(now[key] - before[key]) / DT if absf(now[key] - before[key]) < 0.9 else 0.0)
		before = now
	expect("Trance, %s: nichts ändert sich schneller als in 1 s" % what, most.values().max() < 1.0, str(most))
	if off < INF:
		expect("Trance, %s: die neue Form wird trotzdem fertig, der Fluss geht weiter" % what, v._form != old and v._melt == 1.0 and before.Fluss > 0.08, "%.2f" % before.Fluss)
	elif seen > 12.0:
		expect("Trance, %s: die neue Form ist da, wenn er fällt" % what, ready > 0.98 and ready <= 1.0, "%.3f" % ready)
	else:
		expect("Trance, %s: die neue Form beginnt erst mit ihm" % what, ready == 0.0 and v._form != old)
	if off == INF:
		expect("Trance, %s: vorher steht der Fluss fast still" % what, slowest < 0.04, "%.3f" % slowest)
	audio.score.events.clear()
	audio.drop = 0.0
	v.free()


func threads() -> void:
	audio.energy = 0.5
	var v := start("fadenspiel")
	var day := func() -> bool: return v._day
	var night := func() -> bool: return not v._day
	until(v, 0.5, 10.0, day)
	expect("Fadenspiel bleibt in leiser Musik dunkel", until(v, 0.2, 25.0, day) == INF)
	var dawn := until(v, 0.8, 30.0, day)
	expect("laute Musik bringt den Tag", dawn > 1.0 and dawn < 12.0, "nach %.1f s" % dawn)
	expect("und hält ihn", until(v, 0.8, 25.0, night) == INF)
	var dusk := until(v, 0.2, 30.0, night)
	expect("leise Musik bringt die Nacht", dusk > 1.0 and dusk < 12.0, "nach %.1f s" % dusk)
	var turns: int = v._turns
	until(v, 0.5, 240.0, func() -> bool: return false)
	expect("ohne Wechsel in der Musik tut es die Uhr", v._turns - turns >= 6, "%d mal in vier Minuten" % (v._turns - turns))
	v.free()


## How long the story is dark between the burst of the heart and the next crystals.
func story() -> void:
	audio.energy = 0.5
	var v := start("funkenflug")
	v.host = load("res://scripts/visuals.gd").new()  # outside the tree it only answers
	until(v, 0.5, 40.0, func() -> bool: return v._story >= 26.0)
	var gap := until(v, 0.5, 20.0, func() -> bool: return v._told > 0 and v._story >= 5.2) - 2.6
	expect("Funkenflug ist zwischen Sternen und Kristallen kurz dunkel", gap < 4.0, "%.1f s" % gap)
	var titles := 0
	for n in int(40.0 / DT):
		v.step(DT)
		titles += int(v._title.visible)
	expect("ein Titel, nur am Anfang", titles == 0)
	v.host.free()
	v.free()
