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


func _init() -> void:
	go.call_deferred()


func go() -> void:
	audio = root.get_node("Audio")
	audio.set_process(false)
	host = load("res://scripts/visuals.gd").new()
	mirrors()
	pace()
	light()
	squeeze()
	outlines()
	sand()
	jellies()
	arms()
	print("VISUALTEST %s" % ("bestanden" if bad == 0 else "%d FEHLER" % bad))
	host.free()
	quit(int(bad > 0))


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
	audio.energy = 0.0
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
	v.free()
