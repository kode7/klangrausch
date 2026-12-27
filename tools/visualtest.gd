extends SceneTree
## What single visuals do with the music and the hands, without a window; see tools/visualtest.sh.
## `Audio` is not there yet when this script is translated, so nothing here is named that needs it.

const DT := 1.0 / 60.0

var bad := 0
var host: Node3D
var audio: Node


func expect(what: String, good: bool, seen: Variant = null) -> void:
	print("VISUALTEST %s: %s%s" % ["ok" if good else "FEHLER", what, "" if seen == null else " (" + str(seen) + ")"])
	bad += int(not good)


func made(id: String, rich := true) -> Node3D:
	var v: Node3D = load("res://modules/%s/main.gd" % id).new()
	v.host = host
	v.rich = rich
	host._now = v
	root.add_child(v)
	v.build()
	return v


## Runs it for so many seconds; `each` is called before every step with the time.
func play(v: Node3D, seconds: float, each := Callable()) -> void:
	for n in ceili(seconds / DT):
		if each.is_valid():
			each.call(n * DT)
		for l in v.links:
			l.follow(DT)
		v.step(DT)


func uniform(v: Node3D, name: String) -> float:
	return v.mats[0].get_shader_parameter(name)


## Tension for eight seconds, then the drop at 0, or nothing at all when it is called off, and
## after `again` seconds a second one. `each` is called after every step with the time.
func toward_drop(v: Node3D, after: float, each: Callable, falls := true, again := INF, hard := 1.0) -> void:
	audio.drop = 0.0
	var next := [0.0, again] if falls else []
	for n in ceili((8.0 + after) / DT):
		var t := n * DT - 8.0
		var goal := 0.0
		if not next.is_empty() and next[0] < INF or (t < 0.0 and not falls):
			goal = pow(1.0 - minf((next[0] if falls else 0.0) - t, 8.0) / 8.0, 2.0)
		audio.tension = lerpf(audio.tension, goal, 1.0 - exp(-DT / (0.4 if goal > 0.0 else 0.15)))
		audio.drop *= exp(-DT / 2.5)
		if not next.is_empty() and t >= next[0]:
			next.pop_front()
			audio.drop = hard
			audio.part += 1
		play(v, DT)
		each.call(t)
	audio.tension = 0.0
	audio.drop = 0.0


## What every answer to a drop has in common. `open` tells how far the visual is open; `begin`
## brings a new one to where it is to be looked at.
func gesture(id: String, open: Callable, begin := Callable()) -> void:
	var seen := {}
	for how: String in ["fällt", "ruhig", "abgesagt", "doppelt", "schwach", "plötzlich"]:
		var v := made(id)
		audio.energy = 0.5
		v.gentle = how == "ruhig"
		if begin.is_valid():
			begin.call(v)
		play(v, 1.0)
		var rest: float = open.call(v)
		var s := {"rest": rest, "least": INF, "most": -INF, "late": 0.0, "jump": 0.0, "jerk": 0.0, "at": rest, "speed": 0.0}
		var watch := func(t: float) -> void:
			var now: float = open.call(v)
			var speed: float = (now - s.at) / DT / rest
			s.jump = maxf(s.jump, absf(speed))
			s.jerk = maxf(s.jerk, absf(speed - s.speed))
			s.at = now
			s.speed = speed
			if t < 0.05:
				s.least = minf(s.least, now)
			else:
				s.most = maxf(s.most, now)
		if how == "plötzlich":
			audio.drop = 1.0
			for n in 180:
				play(v, DT)
				audio.drop *= exp(-DT / 2.5)
				watch.call(n * DT)
			audio.drop = 0.0
		else:
			toward_drop(v, 4.0, watch, how != "abgesagt", 2.0 if how == "doppelt" else INF, 0.25 if how == "schwach" else 1.0)
		play(v, 14.0)
		s.late = open.call(v)
		seen[how] = s
		v.gentle = false
		v.free()
	audio.energy = 0.0
	var f: Dictionary = seen["fällt"]
	expect("%s: zieht sich vor dem Drop zusammen und geht dann weiter auf als sonst" % id, f.least < f.rest * 0.75 and f.most > f.rest * 1.1,
		"%.2f, %.2f, %.2f" % [f.rest, f.least, f.most])
	expect("%s: danach wieder wie zuvor" % id, absf(f.late / f.rest - 1.0) < 0.1, "%.2f" % f.late)
	var g: Dictionary = seen["ruhig"]
	expect("%s: bei ruhiger Fahrt schwächer" % id, g.most - g.least < (f.most - f.least) * 0.7, "%.2f bis %.2f" % [g.least, g.most])
	var c: Dictionary = seen["abgesagt"]
	expect("%s: ein abgesagter Drop löst sich langsam" % id, c.most < c.rest * 1.1 and c.jump < f.jump * 0.6, "höchstens %.2f, Tempo %.2f statt %.2f" % [c.most, c.jump, f.jump])
	var w: Dictionary = seen["schwach"]
	expect("%s: auch ein schwacher Drop öffnet es, aber nicht so weit" % id, w.most > w.rest * 0.98 and w.most < f.most, "%.2f" % w.most)
	for how: String in seen:
		expect("%s: kein Sprung, Drop %s" % [id, how], seen[how].jerk < 0.8, "%.2f" % seen[how].jerk)


func _init() -> void:
	go.call_deferred()


func go() -> void:
	audio = root.get_node("Audio")
	audio.set_process(false)
	host = load("res://scripts/visuals.gd").new()
	mirrors()
	gesture("fraktal", func(v: Node3D) -> float: return uniform(v, "size"))
	globe()
	pace()
	gesture("metaballs", func(v: Node3D) -> float: return v._reach)
	juggle()
	light()
	gesture("oszilloskop-baender", func(v: Node3D) -> float: return uniform(v, "spread"))
	pluck()
	squeeze()
	gesture("kaleidoskop", func(v: Node3D) -> float: return pow(2.0, -uniform(v, "narrow")))
	outlines()
	sand()
	jellies()
	arms()
	print("VISUALTEST %s" % ("bestanden" if bad == 0 else "%d FEHLER" % bad))
	host.free()
	quit(int(bad > 0))


## Alone it turns on the spot like a globe. Behind mirrors all of it turns, and when they go the ball is ahead again.
func globe() -> void:
	var v := made("fraktal")
	var spin := func(seconds: float) -> void:
		for n in ceili(seconds / DT):
			v.spin = Vector3(0.4, 1.0, 0.3)
			play(v, DT)
			v.turned(DT)
	spin.call(2.0)
	expect("Fraktal: allein dreht sich die Kugel auf der Stelle", v.pinned != null and v._room.is_equal_approx(Basis.IDENTITY) and not v._own.is_equal_approx(Basis.IDENTITY))
	expect("Fraktal: und zwar vor einem", v.pinned.position.distance_to(Vector3(0, 0, -2.15)) < 0.01, v.pinned.position)
	spin.call(14.0)
	var own: Basis = v._own
	spin.call(2.0)
	expect("Fraktal: mit Spiegeln dreht sich der ganze Raum", v.pinned == null and v._own.is_equal_approx(own) and not v._room.is_equal_approx(Basis.IDENTITY))
	v.spin = Vector3.ZERO
	var all: Array = v.once("same", v._alike)
	var near: Basis = v._nearest(v._room)
	expect("Fraktal: sechzig Drehungen zeigen dasselbe, eine davon ist nah", all.size() == 60 and near.get_rotation_quaternion().get_angle() < 0.8, "%d, %.0f Grad" % [all.size(), rad_to_deg(near.get_rotation_quaternion().get_angle())])
	play(v, 14.0)
	audio.part += 1
	var fastest := 0.0
	for n in int(11.0 / DT):
		var before: Basis = v._room
		play(v, DT)
		v.turned(DT)
		if v._shut < 0.89:  # the change to the nearest one is not to be seen
			fastest = maxf(fastest, before.get_rotation_quaternion().angle_to(v._room.get_rotation_quaternion()) / DT)
	expect("Fraktal: gehen sie, kommt die Kugel sanft wieder nach vorn", v.pinned != null and v._room.is_equal_approx(Basis.IDENTITY) and fastest < 0.5, "%.0f Grad/s" % rad_to_deg(fastest))
	v.free()


## Whoever gets sick easily flies slowly, and no beat pushes.
func pace() -> void:
	var v := made("tunnel")
	audio.energy = 0.7
	var slowest := INF
	var fastest := 0.0
	for gentle: bool in [false, true]:
		v.gentle = gentle
		play(v, 8.0)
		slowest = INF
		fastest = 0.0
		for n in 120:
			audio.surge = 0.35 + 2.65 * exp(-4.0 * fposmod(n * DT * 2.0, 1.0))
			var from: float = v._travel
			play(v, DT)
			var by := fposmod(v._travel - from, 1024.0) / DT
			slowest = minf(slowest, by)
			fastest = maxf(fastest, by)
		expect("Tunnel: %s" % ("ruhige Fahrt ist langsam und gleichmäßig" if gentle else "sonst schiebt der Takt"),
			(fastest < 2.0 and fastest - slowest < 0.05) if gentle else fastest > slowest * 1.8, "%.2f bis %.2f m/s" % [slowest, fastest])
	v.gentle = false
	audio.surge = 1.0
	v.free()


## Loud passages are the bright ones, and it takes a while from one to the other.
func light() -> void:
	var v := made("tunnel")
	audio.energy = 0.68
	play(v, 10.0)
	var loud := uniform(v, "glow")
	audio.energy = 0.42
	var before := loud
	var steepest := 0.0
	play(v, 10.0, func(_t: float) -> void:
		steepest = maxf(steepest, absf(uniform(v, "glow") - before) / DT)
		before = uniform(v, "glow"))
	expect("Tunnel: laut ist hell, die Pause dunkel", loud > 0.8 and uniform(v, "glow") < 0.3, "%.2f und %.2f" % [loud, uniform(v, "glow")])
	audio.tension = 1.0
	play(v, 6.0)
	expect("Tunnel: vor dem Drop am dunkelsten", uniform(v, "glow") < 0.1, uniform(v, "glow"))
	audio.tension = 0.0
	v.free()
	# A drop out of the dark: it shall not dazzle, least of all with a gentle ride.
	for gentle: bool in [false, true]:
		v = made("tunnel")
		v.gentle = gentle
		audio.energy = 0.68
		play(v, 2.0)
		audio.energy = 0.42
		var glow := {}
		var rooms := [INF, 0.0]
		toward_drop(v, 8.0, func(t: float) -> void:
			audio.energy = 0.42 if t < 0.0 else 0.68
			glow[roundi(t * 60.0)] = uniform(v, "glow")
			rooms[0] = minf(rooms[0], uniform(v, "room"))
			rooms[1] = maxf(rooms[1], uniform(v, "room")))
		expect("Tunnel%s: nach dem Drop wird es über Sekunden hell" % (", ruhig" if gentle else ""),
			glow[120] < 0.4 and glow[470] > glow[180] and (glow[470] < 0.6 if gentle else glow[470] > 0.85), "%.2f, nach 2 s %.2f, nach 8 s %.2f" % [glow[0], glow[120], glow[470]])
		expect("Tunnel%s: und weit" % (", ruhig" if gentle else ""), rooms[1] > rooms[0] * (1.2 if gentle else 1.5), "%.2f bis %.2f" % rooms)
		v.gentle = false
		v.free()
	audio.energy = 0.0


## A ball in the hand stays there while the others melt and burst, and one that is thrown arrives.
func juggle() -> void:
	var v := made("metaballs")
	var hand := {"from": Vector3(0.2, 1.4, -0.4), "to": Vector3(0.2, 1.4, -5.0), "v_from": Vector3.ZERO, "v_to": Vector3.ZERO, "on": 1.0, "grab": 1.0}
	var sims: GDScript = load("res://scripts/gpu_sim.gd")
	sims.hands = [hand] as Array[Dictionary]
	audio.tension = 1.0
	play(v, 1.0)
	hand.grab = 0.0
	play(v, 0.5)
	expect("Metaballs: unter Spannung lässt sich eine Kugel aufblasen und greifen", v._thrown.size() == 1 and v.catch(0) and v.holding(0))
	host.grips[0] = true
	audio.tension = 0.0
	audio.drop = 1.0
	play(v, 1.0)
	var away: float = v._thrown[0].at.distance_to(v._tip(0, v._thrown[0].size))
	expect("Metaballs: am Drop bleibt sie in der Hand", v.holding(0) and away < 0.02, "%.3f m" % away)
	audio.tension = 1.0
	audio.drop = 0.0
	play(v, 0.2, func(t: float) -> void: hand.from = Vector3(0.2, 1.4 + 0.6 * t, -0.4 - 3.0 * t))
	host.grips[0] = false
	play(v, 6.0)
	expect("Metaballs: geworfen kommt sie auch in der einen Kugel an", v._thrown[0].state == v.Ball.MERGED and v._thrown[0].at.length() < 0.4, v._thrown[0].at.length())
	sims.hands = [] as Array[Dictionary]
	# Whoever has stepped forward does not get one in the face.
	var least := [INF]
	var Body: GDScript = load("res://scripts/body.gd")
	var ahead := Vector3(0, 0, -0.9)
	for n in 6:
		audio.phase = n * 7.3
		toward_drop(v, 4.0, func(t: float) -> void:
			Body.feed({"at": Vector3(0, 1.6, 0) + ahead, "basis": Basis.IDENTITY}, [{}, {}] as Array[Dictionary], Vector3(0, 1.6, 0), DT)
			if t > 0.0:
				for b: Vector4 in v._balls.slice(0, 8 + v._thrown.size()):
					least[0] = minf(least[0], (v.pinned.position + v.grab.inverse() * Vector3(b.x, b.y, b.z)).distance_to(ahead) - b.w))
	Body.feed({}, [{}, {}] as Array[Dictionary], Vector3.ZERO, DT)
	expect("Metaballs: beim Drop kommt keine Kugel näher als %.2f m" % least[0], least[0] > 0.5)
	audio.tension = 0.0
	v.free()


## The ribbons follow a hand a little way, slip off and swing until they rest.
func pluck() -> void:
	var v := made("oszilloskop-baender")
	var hand := {"from": Vector3.ZERO, "to": Vector3.FORWARD * 4.5, "v_from": Vector3.ZERO, "v_to": Vector3.ZERO, "on": 1.0, "grab": 0.0}
	var sims: GDScript = load("res://scripts/gpu_sim.gd")
	sims.hands = [hand] as Array[Dictionary]
	var drawn := func() -> Vector3:
		var sum := Vector3.ZERO
		for p: Object in v._plucks:
			sum += p.drawn
		return sum
	play(v, 1.0)
	expect("Bänder: eine ruhige Hand lässt sie in Ruhe", drawn.call() == Vector3.ZERO)
	hand.grab = 1.0
	play(v, 1.0, func(t: float) -> void: hand.to = Vector3.FORWARD.rotated(Vector3.UP, -0.4 * t) * 4.5)
	expect("Bänder: sie folgen der Hand", drawn.call().x > 0.3, "%.2f" % drawn.call().x)
	hand.grab = 0.0
	var seen := {"back": 0.0, "leap": 0.0, "last": drawn.call().x}
	play(v, 1.0, func(_t: float) -> void:
		var x: float = drawn.call().x
		seen.back = minf(seen.back, x)
		seen.leap = maxf(seen.leap, absf(x - seen.last))
		seen.last = x)
	expect("Bänder: losgelassen schwingen sie zurück und darüber hinaus", seen.back < -0.15 and seen.leap < 0.08, "%.2f, höchstens %.3f je Bild" % [seen.back, seen.leap])
	play(v, 5.0)
	expect("Bänder: und kommen zur Ruhe", drawn.call().length() < 0.02, "%.3f" % drawn.call().length())
	var most := [0.0]
	host.lamps[0].w = 0.5  # the light of a hand that merely moves
	play(v, 2.0, func(t: float) -> void:
		hand.to = Vector3.FORWARD.rotated(Vector3.UP, -1.2 * t) * 4.5
		most[0] = maxf(most[0], v._plucks.map(func(p: Object) -> float: return p.drawn.length()).max()))
	expect("Bänder: eine bloße Hand zupft eines nach dem anderen", v._plucks.filter(func(p: Object) -> bool: return p.swings()).size() > 1 and most[0] < 0.75, "%.2f" % most[0])
	host.lamps[0].w = 0.0
	sims.hands = [] as Array[Dictionary]
	v.free()


## Two fists that come together press the music down, one alone does not.
func squeeze() -> void:
	var v := made("strange-attractor")
	var hold := func(apart: float, left: float, right: float, seconds: float) -> void:
		play(v, seconds, func(_t: float) -> void:
			var hands: Array[Dictionary] = []
			for i in 2:
				hands.append({"at": Vector3(apart * (i - 0.5), 1.4, -0.4), "basis": Basis.IDENTITY, "trigger": 0.0, "grip": [left, right][i]})
			Body.feed({"at": Vector3(0, 1.6, 0), "basis": Basis.IDENTITY}, hands, Vector3(0, 1.6, 0), DT))
	hold.call(0.6, 0.0, 0.0, 0.5)
	hold.call(0.15, 0.0, 1.0, 1.0)
	expect("Attractor: eine Faust allein dämpft nichts", audio.veil == 0.0, audio.veil)
	hold.call(0.6, 0.0, 0.0, 0.5)
	hold.call(0.6, 1.0, 1.0, 0.7)
	expect("Attractor: zwei Fäuste, die stillhalten, auch nicht", audio.veil < 0.01 and not v.holding(0), audio.veil)
	hold.call(0.2, 1.0, 1.0, 1.0)
	expect("Attractor: zusammengedrückt klingt es wie unter Wasser", audio.veil > 0.95 and v.holding(0), audio.veil)
	hold.call(0.2, 1.0, 0.0, 0.4)
	expect("Attractor: losgelassen nach 0,4 s wieder offen", audio.veil < 0.08, audio.veil)
	hold.call(0.6, 1.0, 1.0, 0.5)
	hold.call(0.2, 1.0, 1.0, 1.0)
	host._now = null  # another visual takes over
	hold.call(0.2, 1.0, 1.0, 0.1)
	v.free()
	expect("Attractor: der Wechsel macht die Musik wieder frei", audio.veil == 0.0, audio.veil)


## Only what draws its outlines in the shader asks for the filter over the picture.
func outlines() -> void:
	host._warm = host._warm_goal
	var wanted := {"metaballs": true, "kaleidoskop": true, "fraktal": true, "strange-attractor": false, "tunnel": false}
	for id: String in wanted:
		var v := made(id)
		expect("Kantenglättung: %s" % id, host.edges() == wanted[id], host.edges())
		v.free()
	host._now = null


## A drop as Audio tells it: the tension rises for so many seconds, then it falls, or it does not.
func drop(seconds: float, falls: bool, frame: Callable) -> void:
	for n in int(seconds / DT):
		audio.tension = lerpf(audio.tension, pow(1.0 - (seconds - n * DT) / 8.0, 2.0), 1.0 - exp(-DT / 0.4))
		audio.drop *= exp(-DT / 2.5)
		frame.call()
	audio.drop = 1.0 if falls else audio.drop
	for n in int(1.0 / DT):
		frame.call()
		audio.tension *= exp(-DT / 0.15)
		audio.drop *= exp(-DT / 2.5)
	audio.tension = 0.0


## Before a drop the sand lies still on a few lines, then it flies up and falls into another figure.
func sand() -> void:
	var sim: Node = load("res://modules/chladni-figuren/sim.gd").new()
	var seen := {"air": 0.0, "leap": 0.0, "plain": -1}
	var frame := func() -> void:
		var hush: float = sim._hush
		var air: float = sim._air
		sim._follow_drop(DT)
		sim._choose(true, DT)
		sim._change = minf(sim._change + DT / sim._takes, 1.0)
		if audio.tension > 0.5 and audio.drop < 0.5:
			seen.plain = sim.figure
		seen.air = maxf(seen.air, sim._air)
		seen.leap = maxf(seen.leap, maxf(absf(sim._hush - hush), absf(sim._air - air)))
	drop(8.0, false, frame)
	expect("Chladni: ein abgesagter Drop wirbelt nichts auf und löst sich langsam", seen.air == 0.0 and sim._hush > 0.3, sim._hush)
	drop(8.0, true, frame)
	expect("Chladni: vor dem Drop eine Figur aus wenigen Linien", seen.plain in range(sim.PLAIN), seen.plain)
	expect("Chladni: der Drop wirbelt den Sand in eine andere", seen.air > 0.9 and sim.figure != seen.plain, sim.figure)
	drop(3.0, true, frame)
	for n in int(3.0 / DT):
		frame.call()
	expect("Chladni: nach dem zweiten liegt er wieder", sim._air < 0.01, sim._air)
	expect("Chladni: nichts davon springt", seen.leap < 0.15, seen.leap)
	audio.drop = 0.0
	# A hand that holds on tunes the ball, wherever it happens to be, and the music waits.
	var hold := func(y: float, grip: float) -> float:
		for n in 60:
			Body.feed({"at": Vector3(0, 1.6, 0), "basis": Basis.IDENTITY},
				[{}, {"at": Vector3(0.2, y, -0.4), "basis": Basis.IDENTITY, "trigger": 0.0, "grip": grip}] as Array[Dictionary], Vector3.ZERO, DT)
			sim._tune(DT)
			sim._choose(true, DT)
			if grip == 0.0:
				sim._change = minf(sim._change + DT / sim._takes, 1.0)
		return sim._old + sim._change
	sim.figure = 3
	sim._change = 1.0
	sim.pitch = 0.9
	var same: float = hold.call(1.3, 1.0)
	var up: float = hold.call(1.3 + 3.6 * sim.NOTCH, 1.0)
	expect("Chladni: ein fester Griff ändert nichts, höher macht er die Figur feiner", absf(same - 3.0) < 0.02 and absf(up - 6.6) < 0.05, "%.2f und %.2f" % [same, up])
	hold.call(1.0, 0.0)
	expect("Chladni: losgelassen bleibt die nächste stehen, die Musik wartet", sim.figure == 7 and sim._change == 1.0, sim.figure)
	hold.call(1.0, 1.0)
	expect("Chladni: ganz unten sind es wenige Linien", hold.call(-0.5, 1.0) < 0.02)
	Body.feed({}, [{}, {}] as Array[Dictionary], Vector3.ZERO, DT)
	sim.free()


## Before a drop they pause with open bells and sink, then they all strike at once.
func jellies() -> void:
	var v := made("quallen")
	audio.energy = 0.5
	var seen := {}
	var frame := func() -> void:
		var before: Array = v._jellies.map(func(j: Object) -> Vector2: return Vector2(j.y, j.squeeze))
		v.step(DT)
		v.turned(DT)
		var strike := 0
		for i in before.size():
			var j: Object = v._jellies[i]
			seen.leap = maxf(seen.leap, absf(j.squeeze - before[i].y))
			if absf(j.y - before[i].x) < 1.0 and (audio.tension == 0.0 or audio.tension > 0.2):
				seen.sunk -= (j.y - before[i].x) / before.size()
			strike += int(j.squeeze > 0.6)
			seen.light = maxf(seen.light, absf(v._glow(Vector3(sin(i), 0, cos(i)))))
		seen.most = maxf(seen.most, float(strike) / before.size())
		if audio.tension > 0.6 and audio.drop == 0.0:
			seen.least = minf(seen.least, float(strike) / before.size())
	var clear := func() -> void: seen.merge({"leap": 0.0, "sunk": 0.0, "most": 0.0, "least": 1.0, "light": 0.0}, true)
	clear.call()
	for n in 600:
		frame.call()
	var usual: float = seen.leap
	expect("Quallen: sonst schlägt jede für sich und steigt", seen.most < 0.5 and seen.sunk < 0.0, "%.2f zugleich" % seen.most)
	clear.call()
	drop(8.0, false, frame)
	expect("Quallen: vor dem Drop ruhen alle und sinken", seen.least == 0.0 and seen.sunk > 0.2 and seen.sunk < 1.5, "%.2f m" % seen.sunk)
	for n in 240:
		frame.call()
	expect("Quallen: kommt er nicht, schwimmen sie einfach weiter", seen.most < 0.7 and seen.light == 0.0, "%.2f zugleich" % seen.most)
	for run: Array in [["mit Anlauf", 8.0], ["ohne Anlauf", 0.0], ["kurz danach", 3.0]]:
		clear.call()
		drop(run[1], true, frame)
		expect("Quallen: Drop %s, alle schlagen zugleich, ohne Sprung" % run[0], seen.most > 0.85 and seen.leap < usual * 1.3 and seen.light > 0.3,
			"%.2f zugleich, Ruck %.2f statt %.2f" % [seen.most, seen.leap, usual])
	audio.drop = 0.0
	# The usual music, once without and once with a dancer.
	var beat := func() -> void:
		audio.clock.position += DT / audio.clock.period
		frame.call()
	for dances: float in [0.0, 1.0]:
		Body.groove = dances
		for n in 900:
			beat.call()
		clear.call()
		var strokes := 0
		var most := 0.0
		for n in 600:
			seen.most = 0.0
			beat.call()
			strokes += int(seen.most > 0.8 and most <= 0.8)
			most = seen.most
		expect("Quallen: %s" % ("mit dem Tänzer schlagen sie zusammen" if dances else "ohne Tänzer nicht"),
			strokes in range(4, 9) if dances else strokes == 0, "%d mal in 10 s" % strokes)
	Body.groove = 0.0
	audio.energy = 0.0
	v.free()


## The galaxy opens its arms for a dancer, over seconds, and closes them as slowly.
func arms() -> void:
	var v := made("partikelgalaxie", false)
	play(v, 5.0)
	var still := uniform(v, "groove")
	Body.groove = 1.0
	play(v, 1.0)
	var soon := uniform(v, "groove")
	play(v, 9.0)
	var open := uniform(v, "groove")
	Body.groove = 0.0
	play(v, 1.0)
	expect("Partikelgalaxie: die Arme öffnen sich langsam und nur für Tänzer",
		still == 0.0 and soon < 0.35 and open > 0.9 and uniform(v, "groove") > 0.6, "%.2f, %.2f" % [soon, open])
	v.free()


## They close in soon, and come and go where the music turns a page.
func mirrors() -> void:
	var v := made("fraktal")
	play(v, 3.5)
	expect("Fraktal: erst die Kugel allein", uniform(v, "mirror") == 0.0)
	play(v, 8.5)
	expect("Fraktal: Spiegel nach 12 s da", uniform(v, "mirror") == 1.0, uniform(v, "mirror"))
	audio.part += 1
	play(v, 1.0)
	expect("Fraktal: ein Abschnitt gleich danach schickt sie nicht fort", uniform(v, "mirror") == 1.0)
	play(v, 18.0)
	audio.part += 1
	play(v, 11.0)
	expect("Fraktal: der nächste Abschnitt schon", uniform(v, "mirror") == 0.0, uniform(v, "mirror"))
	play(v, 2.0)
	audio.part += 1
	play(v, 8.0)
	expect("Fraktal: und der übernächste holt sie zurück", uniform(v, "mirror") == 1.0, uniform(v, "mirror"))
	play(v, 70.0)
	expect("Fraktal: ohne Abschnitte gehen sie von allein", uniform(v, "mirror") == 0.0, uniform(v, "mirror"))
	var least := [1.0]  # a function only shares what is not a plain number
	var watch := func(_t: float) -> void: least[0] = minf(least[0], uniform(v, "mirror"))
	toward_drop(v, 5.0, func(t: float) -> void:
		if t >= 0.0:
			watch.call(t))
	expect("Fraktal: ein Drop ruft sie, und sie sind da, wenn er fällt", least[0] > 0.95 and least[0] < 1.0, least[0])
	play(v, 20.0)
	least[0] = 1.0
	toward_drop(v, 5.0, watch)
	expect("Fraktal: um einen Drop bleiben sie da", least[0] > 0.95, least[0])
	v.free()
