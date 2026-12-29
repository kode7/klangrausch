extends SceneTree
## Plays loud and quiet music to three visuals without a window; see tools/formtest.sh.

const DT := 1.0 / 60.0

var bad := 0
var audio: Node
var host: Node3D


func expect(what: String, good: bool, seen := "") -> void:
	print("FORMTEST %s: %s%s" % ["ok" if good else "FEHLER", what, " (%s)" % seen if seen else ""])
	bad += int(not good)


func _init() -> void:
	go.call_deferred()


func go() -> void:
	await process_frame
	audio = root.get_node("Audio")
	audio.set_process(false)
	host = load("res://scripts/visuals.gd").new()  # outside the tree it only answers
	trance()
	threads()
	story()
	gas()
	host.free()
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
	v.host = host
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
	# But a quiet piece stays a dark one, however it breathes, and a loud one streams faster.
	var pace := func(energy: float) -> Vector2:
		until(v, energy, 15.0, func() -> bool: return false)
		var from: float = v._drift
		until(v, energy, 5.0, func() -> bool: return false)
		return Vector2(v._full, (v._drift - from) / 5.0)
	var quiet: Vector2 = pace.call(0.35)
	var loud: Vector2 = pace.call(0.68)
	expect("Trance: leise ist dunkel, laut ist satt und fließt schneller", quiet.x < 0.05 and loud.x > 0.95 and loud.y > quiet.y * 1.8, "%s und %s" % [quiet, loud])
	v.free()
	eyes()
	falls("Drop 20 s vorher bekannt", 20.0, INF)
	falls("Drop 5 s vorher bekannt", 5.0, INF)
	falls("Drop abgesagt", 20.0, 3.0)


## Where a hand points, an eye opens, quickly but without a jump, and closes slowly.
func eyes() -> void:
	var v := start("trance")
	var hand := {"to": Vector3(3, 0, -3), "on": 1.0}
	var sims: GDScript = load("res://scripts/gpu_sim.gd")
	sims.hands = [hand, {"to": Vector3.ZERO, "on": 0.0}] as Array[Dictionary]
	var leap := [0.0]
	var turn := func(seconds: float) -> Vector4:
		for n in int(seconds / DT):
			var from: Vector4 = v._eyes[0]
			v.turned(DT)
			leap[0] = maxf(leap[0], absf(v._eyes[0].w - from.w))
		return v._eyes[0]
	expect("Trance: ohne Licht bleibt das Auge zu", turn.call(1.0).w == 0.0)
	host.lamps[0].w = 0.5  # a hand that merely moves
	var open: Vector4 = turn.call(0.6)
	expect("Trance: nach 0,6 s ist es offen, da, wohin die Hand zeigt", open.w > 0.8 and open.x > 0.7 and open.z < -0.7, str(open))
	expect("Trance: die andere Hand hat ihr eigenes", v._eyes[1].w == 0.0)
	hand.on = 0.0
	host.lamps[0].w = 0.0
	var late: Vector4 = turn.call(1.0)
	expect("Trance: es schließt sich langsam", late.w > 0.2 and late.w < 0.5 and leap[0] < 0.12, "%.2f, höchstens %.2f je Bild" % [late.w, leap[0]])
	sims.hands = [] as Array[Dictionary]
	v.free()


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
	# Drops known twenty seconds ahead, whatever the figures and the day are at by then.
	var dark := 0
	var dawns := 0
	var half := 0
	var tight := 1.0
	var past := -INF  # how far they swing to the other side at least
	for k in 12:
		until(v, 0.5, 23.0, func() -> bool: return false)
		audio.score.events.assign([Vector3(20.0, Score.DROP, 1.0)])
		audio.clock.time = -audio.offset
		var least := 0.0
		for n in int(25.0 / DT):
			var t := n * DT - 20.0
			audio.clock.time += DT
			audio.tension = pow(clampf(1.0 + t / 8.0, 0.0, 1.0), 2.0) if t < 0.0 else 0.0
			audio.drop = exp(-t / 2.5) if t >= 0.0 else 0.0
			v.step(DT)
			least = minf(least, v._taut)
			if n == int(20.0 / DT) - 1:
				dark += int(not v._day)
				tight = minf(tight, v._taut)
				half += int(fposmod(v._tied, v.STAY + v.WEAVE) > v.STAY + 0.1)
		past = maxf(past, least)
		dawns += int(v._day and v._breaks and absf(v._taut) < 0.1)
		audio.drop = 0.0
	expect("vor einem Drop ist Nacht, und kein Muster halb geknüpft", dark == 12 and half == 0, "%d und %d von 12" % [dark, half])
	expect("die Fäden sind dann straff", tight > 0.7, "%.2f" % tight)
	expect("mit dem Drop bricht der Tag an, und sie springen auf", dawns == 12, "%d von 12" % dawns)
	expect("dabei schwingen sie nach", past < -0.2, "%.2f" % past)
	audio.score.events.clear()
	v.host.lamps[0].w = 0.25
	until(v, 0.5, 6.0, func() -> bool: return false)
	var pinched: float = v._plucks[0].x
	v.host.lamps[0].w = 0.0
	until(v, 0.5, 6.0, func() -> bool: return false)
	# A fist takes hold of them, comes 20 cm nearer, and lets go.
	var fist := {"from": v.global_position + Vector3(0, 0, -0.6), "dir": Vector3.FORWARD, "on": 1.0, "grab": 1.0, "push": 0.0}
	var sim: GDScript = load("res://scripts/gpu_sim.gd")  # naming the class here would load it before the app
	sim.hands.assign([fist, {"from": Vector3.ZERO, "dir": Vector3.FORWARD, "on": 0.0, "grab": 0.0, "push": 0.0}])
	v.host.grips[0] = true
	v._from[0] = fist.from
	v._fists[0] = true
	until(v, 0.5, 6.0, func() -> bool: return false)
	var drawn: float = v._plucks[0].x
	var far: float = v._near[0]
	fist.from = v.global_position + Vector3(0, 0, -0.4)
	until(v, 0.5, 2.0, func() -> bool: return false)
	var near: float = v._near[0]
	v.host.grips[0] = false
	var back := until(v, 0.5, 2.0, func() -> bool: return v._plucks[0].x < -0.1)
	sim.hands.clear()
	expect("Kneifen zupft nur leicht an ihnen", absf(pinched - 0.125) < 0.02, "%.2f" % pinched)
	expect("eine Faust zieht sie heran, losgelassen schwingen sie zurück", drawn > 1.3 and near < far - 0.2 and back < 1.0 and not v._fists[0], "%.2f, Nähe %.2f auf %.2f, nach %.1f s" % [drawn, far, near, back])
	v.free()


## How long the story is dark between the burst of the heart and the next crystals.
func story() -> void:
	audio.energy = 0.5
	var v := start("funkenflug")
	until(v, 0.5, 40.0, func() -> bool: return v._story >= v.LIT)
	expect("das Herz brennt, solange kein Drop kommt", until(v, 0.5, 20.0, func() -> bool: return v._story >= v.BURST) == INF, "%.1f" % v._story)
	audio.drop = 1.0
	expect("der Drop sprengt es", until(v, 0.5, 1.0, func() -> bool: return v._story >= v.BURST) < 0.1)
	audio.drop = 0.0
	until(v, 0.5, 40.0, func() -> bool: return v._story >= 26.0)
	var gap := until(v, 0.5, 20.0, func() -> bool: return v._told > 0 and v._story >= 5.2) - 2.6
	expect("Funkenflug ist zwischen Sternen und Kristallen kurz dunkel", gap < 4.0, "%.1f s" % gap)
	var titles := 0
	for n in int(40.0 / DT):
		v.step(DT)
		titles += int(v._title.visible)
	expect("ein Titel, nur am Anfang", titles == 0)
	# Drops known in time, wherever the story is: the heart bursts with them, or the spark falls. `last` is cancelled.
	var met := 0
	var aimed := 0
	var hearts := 0
	var slowest := INF
	var fastest := 0.0
	const TIMES := 60
	for k in TIMES + 1:
		var fall := 8.0 + 22.0 * fmod(k * 0.618, 1.0)
		var last := k == TIMES
		v._story = 3.2 + 25.6 * k / TIMES if not last else 12.0
		v._pace = 1.0
		audio.clock.time = -audio.offset
		audio.score.events.assign([Vector3(fall, Score.DROP, 1.0)])
		var toward := false
		for n in int(fall / DT) + 6:
			var t := n * DT - fall
			audio.clock.time += DT
			audio.drop = exp(-t / 2.5) if t >= 0.0 else 0.0
			if last and t > -5.0:
				audio.score.events.clear()
				audio.drop = 0.0
			v.step(DT)
			toward = v.peaks if t < -0.1 else toward
			if t < -0.1 and t > -12.0:
				if toward and not last and (v._story < 3.0 or v._story > 5.3 and v._story < 25.0 or v._story > 26.0 and v._story < 28.8):
					slowest = minf(slowest, v._pace)
					fastest = maxf(fastest, v._pace)
		if last:
			expect("ein abgesagter Drop lässt die Geschichte normal weiterlaufen", not v.peaks and v._pace > 0.75 and v._pace < 1.3, "%.2f" % v._pace)
		else:
			aimed += int(toward)
			met += int(toward and minf(absf(v._story - 26.0), absf(v._story - 5.2)) < 0.25)
			hearts += int(toward and absf(v._story - 26.0) < 0.25)
		audio.drop = 0.0
	expect("das Herz platzt mit dem Drop, sonst fällt der Funke", met == aimed and aimed > TIMES * 0.9 and hearts > TIMES * 0.6, "%d von %d, %d mal das Herz" % [met, TIMES, hearts])
	expect("dafür läuft sie nur wenig schneller oder langsamer", slowest > 0.55 and fastest < 1.65, "%.2f bis %.2f" % [slowest, fastest])
	v.free()


## Music that rises towards a drop for eight seconds, as audio.gd tells it. `falls`: and then it comes.
func rise(each: Callable, falls: bool) -> void:
	for n in int(8.0 / DT):
		audio.tension = pow(n * DT / 8.0, 2.0)
		each.call()
	audio.drop = 1.0 if falls else audio.drop
	each.call()
	for n in int(5.0 / DT):
		audio.tension *= exp(-DT / 0.15)
		audio.drop *= exp(-DT / 2.5)
		each.call()


## The gas gathers before a drop and is thrown apart by it, and only by it. Without the graphics card.
func gas() -> void:
	var sim: Node3D = load("res://modules/supernova/sim.gd").new()
	sim._mat = ShaderMaterial.new()
	var most := [0.0]
	var each := func() -> void:
		sim._gather(DT)
		most[0] = maxf(most[0], sim._gathered)
	rise(each, false)
	expect("Supernova sammelt sich vor einem Drop", most[0] > 0.6, "%.2f" % most[0])
	expect("ein abgesagter Drop wirft nichts auseinander", sim._wave > 90.0)
	expect("und es löst sich wieder", sim._drawn < 0.01 and sim._gathered < 0.2, "%.2f" % sim._gathered)
	rise(each, true)
	expect("ein Drop mit Anlauf trifft voll", sim._hard > 0.95 and sim._wave < 5.1, "%.2f" % sim._hard)
	audio.drop = 0.0
	for n in int(20.0 / DT):
		each.call()
	audio.drop = 1.0
	each.call()
	expect("ein plötzlicher nur sanft", sim._hard < 0.35, "%.2f" % sim._hard)
	audio.drop = 0.0
	load("res://scripts/body.gd").groove = 1.0
	var slow := 0.0
	for n in int(8.0 / DT):
		each.call()
		if n == int(1.0 / DT):
			slow = sim._dance
	expect("wer mittanzt, macht die Wolke langsam größer", slow < 0.4 and sim._dance > 0.9, "%.2f nach 1 s, %.2f nach 8 s" % [slow, sim._dance])
	load("res://scripts/body.gd").groove = 0.0
	sim.free()
