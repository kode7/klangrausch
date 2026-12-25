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

	# Mistakes are told and hurt nobody.
	d.size = 0.5
	print("LINKTEST Gleich folgen vier gewollte Warnungen.")
	play([made(d, ["hands.nase"]).to("size"), made(d, ["hands.apart"]).to("gibtsnicht"), made(d, ["hands.middle"]).to("size"),
		made(d, ["hands.apart", "head.x"]).to("size")], 0.5)
	play([made(d, ["hands.apart"], func(_a: float) -> float: return NAN).to("size")], 0.5)
	expect("falsche Verknüpfungen ändern nichts", d.size == 0.5, d.size)
	quit(mini(bad, 1))
