extends SceneTree
## Links with a made-up body; see tools/linktest.sh.

const DT := 1.0 / 90.0


## Stands in for a visual: Link asks for no more than this.
class Dummy:
	var title := "Probe"
	var mats: Array[ShaderMaterial] = []
	var host: Variant = null
	var size := 1.0
	var place := Vector3(0, 0, -1)
	var angle := 0.0


var bad := 0
var head := Vector3(0, 1.6, 0)
var turn := Basis.IDENTITY
var at: Array[Vector3] = [Vector3(-0.3, 1.4, -0.4), Vector3(0.3, 1.4, -0.4)]
var bases: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var press: Array[float] = [0.0, 0.0]
var there := true


func expect(what: String, good: bool, seen: Variant = null) -> void:
	print("LINKTEST %s: %s%s" % ["ok" if good else "FEHLER", what, "" if seen == null else " (" + str(seen) + ")"])
	bad += int(not good)


func feed() -> void:
	var hands: Array[Dictionary] = [{}, {}]
	for i in 2:
		if there:
			hands[i] = {"at": at[i], "basis": bases[i], "trigger": press[i], "grip": press[i]}
	Body.feed({"at": head, "basis": turn}, hands, Vector3(0, 1.6, 0), DT)


func play(links: Array, seconds: float, move := Callable()) -> void:
	for n in ceili(seconds / DT):
		if move.is_valid():
			move.call(n * DT)
		feed()
		for l: Link in links:
			l.follow(DT)


func close(a: float, b: float, by := 0.02) -> bool:
	return absf(a - b) <= by


func made(d: Dummy, sources: Array, formula := Callable()) -> Link:
	return Link.new(d, PackedStringArray(sources), formula)


## How much of it counts as going along with the music, after twelve seconds. `move` gets the
## time and sets head, turn and at. From `until` on the beat is out of hearing.
func grooves(bpm: float, move: Callable, sure := 0.9, until := INF) -> float:
	var g := Groove.new()
	var last := 0.0
	var mean := 0.0
	for n in 12 * 90:
		var t := n * DT
		head = Vector3(0, 1.6, 0)
		turn = Basis.IDENTITY
		at = [Vector3(-0.2, 1.0, -0.2), Vector3(0.2, 1.0, -0.2)]
		move.call(t)
		for i in 2:
			at[i] += Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 0.0004  # as the cameras see it
		var hands: Array[Dictionary] = [{"at": at[0], "basis": bases[0]}, {"at": at[1], "basis": bases[1]}]
		last = g.follow({"at": head, "basis": turn}, hands, t * bpm / 60.0, 60.0 / bpm, sure if t < until else 0.08, DT)
		mean += last / 360.0 if n >= 8 * 90 else 0.0
	return mean


## How many steps the floor notices in four seconds of that.
func steps(move: Callable) -> int:
	var many := 0
	Body._steps.clear()
	Body._foot = Vector3(INF, 0, 0)
	for n in 4 * 90:
		head = Vector3(0, 1.6, 0) + (move.call(n * DT) as Vector3)
		var before: float = Body.steps[0].z if Body.steps[0].w > 0.0 else 99.0
		Body.feed({"at": head, "basis": Basis.IDENTITY}, [{}, {}] as Array[Dictionary], Vector3(0.5, 1.6, 0), DT)
		if Body.steps[0].w > 0.0 and Body.steps[0].z < before:
			many += 1
	return many


func _steps() -> void:
	expect("Schritte: wer still steht, macht keine", steps(func(t: float) -> Vector3: return Vector3(0.004 * sin(t), 0.004 * sin(t * 1.4), 0)) <= 1)
	var walked := steps(func(t: float) -> Vector3: return Vector3(0.5 * t, 0, 0))
	expect("Schritte: zwei Meter weit gehen", walked >= 7 and walked <= 10, walked)
	expect("sie liegen dort, wo man ist, von der Mitte aus", absf(Body.steps[0].x - 1.5) < 0.4 and Body.steps[0].z < 0.5, Body.steps[0])
	var bobbed := steps(func(t: float) -> Vector3: return Vector3(0, 0.02 * sin(t * 2.0 * TAU), 0))
	expect("Schritte: zweimal je Sekunde auf der Stelle wippen", bobbed >= 6 and bobbed <= 9, bobbed)
	expect("der Boden liegt so tief wie die Mitte hoch ist", close(Body.ground, -1.6), Body.ground)


func _dance() -> void:
	seed(4)
	for bpm: float in [80.0, 120.0, 174.0]:
		var w := bpm / 60.0 * TAU
		var nod := func(speed: float, deep: float) -> Callable:
			return func(t: float) -> void:
				turn = Basis(Vector3.RIGHT, deep * sin(t * w * speed + 1.0))
				head += Vector3(0, 0.05 * deep * cos(t * w * speed), 0)
		var in_time := [grooves(bpm, nod.call(1.0, 0.12)),
			grooves(bpm, func(t: float) -> void: head.y += 0.015 * sin(t * w + 2.0)),
			grooves(bpm, func(t: float) -> void: head.x += 0.05 * sin(t * w * 0.5)),
			grooves(bpm, func(t: float) -> void: at[1] += Vector3(0.10, 0.12, 0) * sin(t * w * 0.5 + 0.7))]
		expect("%d Schläge: im Takt nicken, wippen, wiegen, eine Hand schwingen" % bpm, in_time.min() > 0.75, in_time)
		var aim := [0.0, Vector3.ZERO, Vector3.ZERO]  # until when, where to, where now
		var off := [grooves(bpm, nod.call(1.27, 0.12)), grooves(bpm, nod.call(0.8, 0.12)),
			grooves(bpm, func(t: float) -> void: at[1] += Vector3(0.10, 0.12, 0) * sin(t * w * 0.68)),
			grooves(bpm, func(t: float) -> void:
				if t > aim[0] or t == 0.0:
					aim.assign([t + randf_range(0.25, 1.2), Vector3(randfn(0, 0.15), randfn(0, 0.15), randfn(0, 0.1)), aim[2] if t > 0.0 else Vector3.ZERO])
				aim[2] = (aim[2] as Vector3).lerp(aim[1], 1.0 - exp(-DT * 8.0))
				at[0] += aim[2])]
		expect("%d Schläge: neben dem Takt nicken, Hand schwingen, herumfuchteln" % bpm, off.max() < 0.25, off)  # a little by chance is fine
	var late := [0.0, 1.0, 1.0]  # beat, how late and how deep this time
	var human := grooves(120.0, func(t: float) -> void:
		if floorf(t * 2.0 + 0.5) != late[0]:  # while the head is up
			late.assign([floorf(t * 2.0 + 0.5), randf_range(-0.06, 0.06), randf_range(0.6, 1.4)])
		head.y -= 0.02 * late[2] * pow(maxf(cos((t - late[1]) * 2.0 * TAU), 0.0), 2.0))
	expect("wippt ungenau, mal tiefer, mal flacher, bis zu 60 ms daneben", human > 0.6, human)
	var still := grooves(120.0, func(t: float) -> void:
		head += Vector3(0.002 * sin(t * 1.5), 0.0008 * sin(t * 12.6), 0)
		at[0].y += 0.003 * sin(t * 12.6))
	expect("still, nur Atmen und Zittern", still < 0.05, still)
	var walk := func(t: float) -> void:  # up and down the room, two steps a second just like the music
		var there := 1.2 * sin(t * 0.7)
		head += Vector3(there, 0.02 * sin(t * 2.0 * TAU), 0)
		for i in 2:
			at[i] += Vector3(there, 0, 0.15 * sin(t * TAU + i * PI))
	expect("Umhergehen, zufällig im Tempo der Musik", grooves(120.0, walk) < 0.2, grooves(120.0, walk))
	expect("wer durch die Pause weitertanzt, tanzt", grooves(120.0, func(t: float) -> void: head.y += 0.03 * sin(t * 2.0 * TAU), 0.9, 4.0) > 0.7)
	expect("ohne sicheren Takt zählt nichts", grooves(120.0, func(t: float) -> void: head.y += 0.03 * sin(t * 2.0 * TAU), 0.1) < 0.02)
	head = Vector3(0, 1.6, 0)
	turn = Basis.IDENTITY
	at = [Vector3(-0.3, 1.4, -0.4), Vector3(0.3, 1.4, -0.4)]
	press = [0.0, 0.0]


func _busy() -> void:
	var low: Array[Vector3] = [Vector3(-0.2, 0.9, -0.2), Vector3(0.2, 0.9, -0.2)]
	at = low.duplicate()
	press = [0.0, 0.0]
	play([], 3.0)
	expect("Hände im Schoß: nicht beschäftigt", not Body.busy())
	press[0] = 1.0
	play([], 0.1)
	var pressing := Body.busy()
	press[0] = 0.0
	play([], 1.0)
	var just := Body.busy()
	play([], 1.0)
	expect("drückt: beschäftigt, kurz danach noch, dann nicht mehr", pressing and just and not Body.busy())
	at[1].y = 1.3
	play([], 1.0)
	expect("eine Hand erhoben: beschäftigt", Body.busy())
	at = low.duplicate()
	play([], 4.0)
	var calm := not Body.busy()
	play([], 1.0, func(t: float) -> void: at[1] = low[1] + Vector3(0.2 * sin(t * 6.0), 0, 0))
	expect("schwenkt die Hand unten: beschäftigt", calm and Body.busy())
	at = low.duplicate()
	play([], 4.0)
	at[1].x += 0.05
	play([], 0.2)
	expect("ein Zucken nicht", not Body.busy())
	there = false
	play([], 2.0)
	expect("Hände außer Sicht: nicht beschäftigt", not Body.busy())
	there = true
	at = [Vector3(-0.3, 1.4, -0.4), Vector3(0.3, 1.4, -0.4)]
	play([], 0.5)


func _init() -> void:
	feed()
	feed()
	var broken: Array[String] = []
	for name: String in Body.names():
		var x: Variant = Body.read(name)
		var vector: bool = name.get_slice(".", 1) in Body.VECTORS
		if not Body.on(name) or (x is Vector3) != vector or (not vector and not x is float) or not is_finite(x.length() if vector else x):
			broken.append(name)
	expect("alle %d Quellen lesbar" % Body.names().size(), broken.is_empty(), broken if broken else null)

	# Directions
	bases[1] = Basis(Vector3.FORWARD, 0.5)  # clockwise, as its owner sees it
	bases[0] = Basis(Vector3.UP, -0.4)
	turn = Basis(Vector3.RIGHT, 0.3)
	at[1].y += 0.2
	feed()
	expect("rechtsherum gedreht ist positiv", close(Body.read("right.roll"), 0.5), Body.read("right.roll"))
	expect("nach rechts gezeigt ist positiv", close(Body.read("left.yaw"), 0.4), Body.read("left.yaw"))
	expect("Blick nach oben ist positiv", close(Body.read("head.pitch"), 0.3), Body.read("head.pitch"))
	expect("rechte Hand höher ist positiv", close(Body.read("hands.tilt"), atan2(0.2, 0.6)), Body.read("hands.tilt"))
	expect("Winkel zwischen den Händen", close(Body.read("hands.angle"), 0.4), Body.read("hands.angle"))
	expect("Abstand der Hände", close(Body.read("hands.apart"), Vector2(0.6, 0.2).length()), Body.read("hands.apart"))
	turn = Basis.IDENTITY
	bases[0] = Basis.IDENTITY

	# A wrist that goes on past half a turn
	play([], 1.0, func(t: float) -> void:
		Body.read("right.roll")
		bases[1] = Basis(Vector3.FORWARD, 0.5 + 3.5 * t))
	expect("Drehung läuft über die halbe Umdrehung hinaus", close(Body.read("right.roll"), 4.0, 0.06), Body.read("right.roll"))
	var kept: float = Body.read("right.roll")
	bases[1] = Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.FORWARD, 1.0)
	feed()
	expect("senkrecht nach oben gezeigt: der letzte Winkel bleibt", close(Body.read("right.roll"), kept, 0.001))
	bases[1] = Basis.IDENTITY

	# The head
	play([], 0.5, func(t: float) -> void: head.x = 0.4 * t)
	expect("Lehnen", close(Body.read("head.x"), 0.2, 0.01), Body.read("head.x"))
	head.x += 1.5
	feed()
	expect("neu zentriert ist keine Bewegung", close(Body.read("head.x"), 0.2, 0.01), Body.read("head.x"))
	play([], 90.0)
	expect("wer so bleibt, steht dort gerade", absf(Body.read("head.x")) < 0.01, Body.read("head.x"))
	head = Vector3(0, 1.6, 0)
	play([], 90.0)

	# Steps
	var d := Dummy.new()
	at = [Vector3(-0.5, 1.4, -0.4), Vector3(0.5, 1.4, -0.4)]
	play([made(d, ["hands.apart"]).span(0.0, 2.0, 10.0, 20.0).to("size")], 2.0)
	expect("umrechnen", close(d.size, 15.0), d.size)
	play([made(d, ["hands.apart"]).span(0.0, 2.0).curve(2.0).to("size")], 2.0)
	expect("Kurve", close(d.size, 0.25), d.size)
	play([made(d, ["hands.apart"]).dead(0.4).to("size")], 2.0)
	expect("toter Bereich", close(d.size, 0.6), d.size)
	play([made(d, ["hands.apart", "head.y"], func(a: float, y: float) -> float: return a * 3.0 + y).then(func(x: float) -> float: return x - 1.0).to("size")], 2.0)
	expect("eigene Formeln aus zwei Quellen", close(d.size, 2.0), d.size)
	play([made(d, ["hands.middle"]).to("place")], 2.0)
	expect("Vektor", d.place.distance_to(Vector3(0, -0.2, -0.4)) < 0.02, d.place)
	d.angle = 5.0
	press[1] = 1.0
	play([made(d, ["right.trigger"]).sum(2.0).to("angle")], 1.0)
	expect("aufsummieren, vom Stand des Ziels aus", close(d.angle, 7.0, 0.35), d.angle)
	var snap := made(d, ["right.trigger"]).snap(0.7, 0.3).to("size")
	var saw: Array[float] = []
	for p: float in [0.5, 0.8, 0.5, 0.2]:
		press[1] = p
		play([snap], 1.0)
		saw.append(snappedf(d.size, 0.1))
	expect("ab einer Schwelle, mit Abstand zurück", saw == [0.0, 1.0, 1.0, 0.0], saw)

	# How it gets there
	d.size = 0.0
	press[1] = 0.0
	var spring := made(d, ["right.trigger"]).spring(1.5, 0.3).to("size")
	play([spring], 1.0)
	press[1] = 1.0
	var most := [0.0]
	play([spring], 6.0, func(_t: float) -> void: most[0] = maxf(most[0], d.size))
	expect("federt über und kommt zur Ruhe", most[0] > 1.2 and most[0] < 1.6 and close(d.size, 1.0), "%.2f, dann %.2f" % [most[0], d.size])
	d.size = 0.0
	var light := made(d, ["right.trigger"]).light().to("size")
	var last := [0.0, 0.0]
	play([light], 6.0, func(t: float) -> void:
		press[1] = float(fposmod(t * 5.0, 1.0) < 0.5)
		if t > 0.5:
			last[1] += absf(d.size - last[0])
		last[0] = d.size)
	expect("Helligkeit: hämmern auf dem Trigger blitzt nicht", last[1] / 5.5 < 0.6, "%.2f Weg je Sekunde" % (last[1] / 5.5))
	var quick := [0.0, 0.0]
	at[1].x = 0.5
	var apart := made(d, ["hands.apart"]).to("size")
	play([apart], 1.0)
	quick[0] = d.size
	at[1].x = 2.5
	play([apart], DT)
	expect("nichts springt", d.size - quick[0] < 0.25, d.size - quick[0])
	at[1].x = 0.5
	play([apart], 2.0)

	# When it rests
	there = false
	play([apart], 1.0)
	expect("Hände weg: bleibt, wie es ist", close(d.size, 1.0), d.size)
	there = true
	d.size = 0.3
	var home := made(d, ["hands.apart"]).back().to("size")
	play([home], 1.5)
	var held := d.size
	there = false
	play([home], 1.5)
	expect("back(): kehrt zurück", close(held, 1.0) and close(d.size, 0.3), "%.2f, dann %.2f" % [held, d.size])
	there = true
	at = [Vector3(-0.3, 0.9, -0.2), Vector3(0.3, 0.9, -0.2)]
	play([made(d, ["hands.apart"]).only("hands.raised").to("size")], 1.0)
	expect("Hände im Schoß tun nichts", close(d.size, 0.3, 0.001), d.size)
	d.host = {"grips": [false, true]}
	at = [Vector3(-0.3, 1.4, -0.4), Vector3(0.3, 1.4, -0.4)]
	play([made(d, ["hands.apart"]).unless_held().to("size")], 1.0)
	expect("ruht, während ein Griff das Ganze dreht", close(d.size, 0.3, 0.001), d.size)
	d.host = null

	# The ball between the hands turns exactly as they do.
	d.place = Vector3.ZERO
	var way := [0.0]
	var spin := made(d, ["hands.spin"]).back().smooth(0.07).to("place")
	play([spin], 0.5)
	play([spin], 1.5, func(t: float) -> void:
		var a := minf(t, 1.0) * 1.2
		at = [Vector3(-0.3 * cos(a), 1.4 - 0.3 * sin(a), -0.4), Vector3(0.3 * cos(a), 1.4 + 0.3 * sin(a), -0.4)]
		way[0] += d.place.z * DT)
	expect("dreht sich so weit wie die Hände", close(way[0], 1.2, 0.05), way[0])

	_dance()
	_steps()
	_busy()

	# Mistakes are told and hurt nobody.
	d.size = 0.5
	print("LINKTEST Gleich folgen vier gewollte Warnungen.")
	play([made(d, ["hands.nase"]).to("size"), made(d, ["hands.apart"]).to("gibtsnicht"), made(d, ["hands.middle"]).to("size"),
		made(d, ["hands.apart", "head.x"]).to("size")], 0.5)
	play([made(d, ["hands.apart"], func(_a: float) -> float: return NAN).to("size")], 0.5)
	expect("falsche Verknüpfungen ändern nichts", d.size == 0.5, d.size)
	quit(mini(bad, 1))
