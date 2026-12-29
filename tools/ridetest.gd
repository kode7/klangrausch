extends SceneTree
## Rides the light cycle without a window; see tools/ridetest.sh.

const DT := 1.0 / 90.0

var bad := 0
var audio: Node
var Ride: GDScript  # loaded late, as it needs Audio


func expect(what: String, good: bool, seen := "") -> void:
	print("FAHRTTEST %s: %s%s" % ["ok" if good else "FEHLER", what, " (%s)" % seen if seen else ""])
	bad += int(not good)


func _init() -> void:
	go.call_deferred()


func go() -> void:
	await process_frame
	audio = root.get_node("Audio")
	audio.set_process(false)
	Ride = load("res://modules/lichtrenner/main.gd")
	if OS.get_environment("PART") == "bars":
		for gentle: bool in [false, true]:
			bars(gentle)
		quit(bad)
		return
	for gentle: bool in [false, true]:
		ride(gentle, 120.0)
	calm()
	steer()
	drop()
	quit(bad)


func ready_ride(gentle := false) -> Node3D:
	var r: Node3D = Ride.new()
	r.gentle = gentle
	root.add_child(r)
	r.build()
	r.set_process(false)
	return r


## Two minutes with music that swells and fades. Writes down how fast the listener is turned.
func ride(gentle: bool, seconds: float) -> void:
	seed(7)
	var r := ready_ride(gentle)
	var most := 0.0
	var jerk := 0.0
	var turned := 0.0
	var busy := 0.0  # seconds in which it turns
	var slowest := INF
	var fastest := 0.0
	var room := INF
	var before := 0.0
	var way: float = r._world.basis.get_euler().y
	var place: Vector2 = Vector2.ZERO
	var file := FileAccess.open(OS.get_environment("RIDE") + ("-ruhig" if gentle else "") + ".csv", FileAccess.WRITE) if OS.has_environment("RIDE") else null
	for n in int(seconds / DT):
		audio.energy = 0.45 + 0.35 * sin(n * DT * 0.3)
		var origin: Vector2i = r._origin
		r._process(DT)
		var now: float = r._world.basis.get_euler().y
		var rate := rad_to_deg(wrapf(now - way, -PI, PI)) / DT
		way = now
		var back: Vector3 = r._world.transform.affine_inverse().origin
		var at: Vector2 = Vector2(back.x, back.z) + Vector2(r._origin) * Ride.BLOCK
		var pace: float = at.distance_to(place) / DT
		place = at
		if n > 1:
			jerk = maxf(jerk, absf(rate - before))
			slowest = minf(slowest, pace)
			fastest = maxf(fastest, pace)
		before = rate
		most = maxf(most, absf(rate))
		turned += absf(rate) * DT
		busy += DT * float(absf(rate) > 1.0)
		for rider: Object in [r._me] + r._others.slice(0, Ride.RIVALS):
			room = minf(room, next_house(r, rider.trail[-1] + rider.facing * 1.25))
		if file:
			file.store_line("%.4f,%.3f,%.3f" % [n * DT, rate, pace])
	var crossings: float = seconds * 13.0 / Ride.BLOCK
	print("FAHRT %s: höchstens %.0f Grad/s, größter Sprung %.1f Grad/s je Bild, %d Kurven in %d s, %.0f %% der Zeit in Drehung, Tempo %.1f bis %.1f m/s, nächstes Haus %.2f m" % [
		"ruhig" if gentle else "normal", most, jerk, roundi(turned / 90.0), seconds, 100.0 * busy / seconds, slowest, fastest, room])
	expect("nie schneller gedreht als erlaubt", most <= (30.5 if gentle else 60.5), "%.1f Grad/s" % most)
	expect("die Drehung setzt weich ein", jerk < 2.5, "%.2f Grad/s je Bild" % jerk)
	expect("etwa jede dritte Kreuzung" if not gentle else "nur geradeaus", turned < 0.1 if gentle else turned / 90.0 < crossings * 0.45 and turned / 90.0 > 3.0, "%d von etwa %d" % [roundi(turned / 90.0), roundi(crossings)])
	expect("niemand streift ein Haus", room > 0.5, "%.2f m" % room)
	r.free()


## Metres from this spot in the city to the wall of the closest house.
func next_house(r: Node3D, at: Vector2) -> float:
	var lot: float = Ride.BLOCK - Ride.STREET * 2.0
	var x: int = floori(at.x / Ride.BLOCK)
	var z: int = floori(at.y / Ride.BLOCK)
	var least := INF
	for q in 4:
		var c: float = ((hash(Vector3i(r._origin.x + x, r._origin.y + z, q)) >> 20) & 1023) / 1023.0
		var middle: Vector2 = Vector2((x + 0.5) * Ride.BLOCK + (float(q & 1) - 0.5) * lot * 0.5, (z + 0.5) * Ride.BLOCK + (float(q >> 1) - 0.5) * lot * 0.5)
		var beside: Vector2 = (at - middle).abs() - Vector2.ONE * lerpf(0.22, 0.44, c) * lot * 0.5
		least = minf(least, maxf(beside.x, beside.y) if beside.x < 0.0 or beside.y < 0.0 else beside.length())
	return least


## Whoever switches to the gentle ride on the way is not turned any more after the bends already begun,
## unless by a choice of one's own, and then only once.
func calm() -> void:
	audio.energy = 0.5
	var late := 0.0
	var own := 0.0
	for k in 8:
		seed(40 + k)
		var r := ready_ride()
		var turned := func(seconds: float) -> float:
			var sum := 0.0
			var way: float = r._world.basis.get_euler().y
			for n in int(seconds / DT):
				r._process(DT)
				var now: float = r._world.basis.get_euler().y
				sum += absf(wrapf(now - way, -PI, PI))
				way = now
			return rad_to_deg(sum)
		turned.call(2.0 + k)
		r.gentle = true
		turned.call(10.0)
		late = maxf(late, turned.call(30.0))
		r.steer(1 if k % 2 else -1)
		own = maxf(own, absf(turned.call(40.0) - 90.0))
		r.gentle = false
		r.free()
	expect("unterwegs auf ruhig gestellt: danach nur noch geradeaus", late < 0.1, "%.1f Grad" % late)
	expect("selbst abbiegen geht weiter, einmal", own < 1.0, "%.1f Grad daneben" % own)


## A held grip chooses the way: the road lights up at once but softly, and the ride goes there.
func steer() -> void:
	audio.energy = 0.5
	var right := 0
	var soon := INF
	var leap := 0.0
	var dark := 0.0
	for k in 12:
		seed(k)
		var r := ready_ride()
		for n in 200 + k * 37:
			r._process(DT)
		var side := -1 if k % 2 == 0 else 1
		var taken: bool = r.steer(side)
		var choice: Object = r._choices[0]
		var goal: Vector2i = Vector2i(choice.crossing) + r._origin
		var wanted: Vector2 = Ride.WAYS[choice.out]
		var light := 0.0
		for n in 90 * 9:
			r._process(DT)
			leap = maxf(leap, absf(choice.light - light))
			light = choice.light
			if n == 45:
				soon = minf(soon, light)
			if Vector2i(r._me.legs[0].x, r._me.legs[0].y) + r._origin == goal and r._me.along > Ride.BEND * 0.5:
				right += int(taken and r._me.facing.dot(wanted) > 0.999)
				break
		for n in 90 * 5:
			r._process(DT)
		dark = maxf(dark, choice.light)
		r.free()
	expect("die gewählte Straße wird genommen", right == 12, "%d von 12" % right)
	expect("sie leuchtet nach einer halben Sekunde", soon > 0.8, "%.2f" % soon)
	expect("das Licht springt nicht", leap < 0.06, "%.3f je Bild" % leap)
	expect("und geht danach wieder aus", dark < 0.05, "%.3f" % dark)


## A drop known in time finds the sun ahead, whatever the route was, and nobody is turned faster for it.
func drop() -> void:
	audio.energy = 0.5
	var facing := 0
	var calm := 0
	var kept := 0
	var most := 0.0
	var seen := 0
	var ducks := 1.0
	var rises := 1.0
	const RIDES := 24
	for k in RIDES:
		seed(100 + k)
		var gentle := k % 4 == 3
		var r := ready_ride(gentle)
		for n in 300 + k * 61:
			r._process(DT)
		audio.score.events.assign([Vector3(20.0, Score.DROP, 1.0)])
		audio.clock.time = -audio.offset
		var goal := Vector2i.ZERO
		var wanted := Vector2.ZERO
		if k % 3 == 0 and not gentle:  # the listener has just chosen a way; with few bends it may then be too late for the sun
			r.steer(1)
			goal = Vector2i(r._choices[0].crossing) + r._origin
			wanted = Ride.WAYS[r._choices[0].out]
			seen += 1
		var ahead := true
		var straight := true
		var way: float = r._world.basis.get_euler().y
		for n in int(25.0 / DT):
			var t := n * DT - 20.0
			audio.clock.time += DT
			audio.tension = pow(clampf(1.0 + t / 8.0, 0.0, 1.0), 2.0) if t < 0.0 else 0.0
			audio.drop = exp(-t / 2.5) if t >= 0.0 else 0.0
			r._process(DT)
			var now: float = r._world.basis.get_euler().y
			var rate := rad_to_deg(wrapf(now - way, -PI, PI)) / DT
			most = maxf(most, absf(rate) * (2.0 if gentle else 1.0))
			way = now
			if not gentle and n == int(20.0 / DT) - 1:
				ducks = minf(ducks, r._crouch)
				rises = minf(rises, 0.15 - r._high)
			if not gentle and n == int(22.0 / DT):
				rises = minf(rises, r._high - 0.15)
			ahead = ahead and (t < -1.5 or r._me.facing.y < -0.99)
			straight = straight and (t < -1.5 or t > 3.0 or absf(rate) < 1.0)
			if wanted != Vector2.ZERO and Vector2i(r._me.legs[0].x, r._me.legs[0].y) + r._origin == goal and r._me.along > Ride.BEND * 0.5:
				kept += int(r._me.facing.dot(wanted) > 0.999)
				wanted = Vector2.ZERO
		facing += int(ahead)
		calm += int(straight)
		audio.score.events.clear()
		audio.tension = 0.0
		audio.drop = 0.0
		r.free()
	expect("zum Drop steht die Sonne voraus", facing == RIDES, "%d von %d" % [facing, RIDES])
	expect("und der Weg ist um ihn herum gerade", calm == RIDES, "%d von %d" % [calm, RIDES])
	expect("die Stadt duckt sich, die Sonne sinkt und steigt mit dem Drop", ducks > 0.5 and rises > 0.08, "%.2f und %.2f" % [ducks, rises])
	expect("eine gewählte Straße gilt trotzdem", kept == seen, "%d von %d" % [kept, seen])
	expect("niemand wird dafür schneller gedreht", most <= 60.5, "%.1f Grad/s" % most)


## Both fists hold the bars for a minute and a half and turn them now and then, for longer than one
## crossing: as fast as the others, right angles only, one corner for each time, never into a house.
func bars(gentle: bool) -> void:
	seed(11)
	audio.energy = 0.5
	# Classes of the app are loaded here, for to name them would load them before the app is there.
	var sim: GDScript = load("res://scripts/gpu_sim.gd")
	var body: GDScript = load("res://scripts/body.gd")
	var host: Node3D = load("res://scripts/visuals.gd").new()
	var r := ready_ride(gentle)
	r.host = host
	host._now = r
	host.grips.assign([true, true])
	body.forced = {"left.raised": 1.0, "right.raised": 1.0}
	var hold := func(turned_by: float) -> void:
		var across := Vector3(0.2, 0, 0).rotated(Vector3.UP, -turned_by)
		var one := {"dir": Vector3.FORWARD, "on": 1.0, "grab": 1.0, "push": 0.0}
		sim.hands.assign([one.merged({"from": Vector3(0, -0.3, -0.4) - across}), one.merged({"from": Vector3(0, -0.3, -0.4) + across})])
	hold.call(0.0)
	for n in 270:
		r._process(DT)
	var asked := 0
	var corners := 0
	var side := 0
	var last := 0
	var askew := 0.0  # radians off the grid, as it rides
	var room := INF
	var way: Vector2 = r._spot.way
	var place: Vector2 = r._spot.at + Vector2(r._origin) * Ride.BLOCK
	var ridden := 0.0
	var others := 0.0
	var theirs := {}
	var view: float = r._world.basis.get_euler().y
	var turning := 0  # pictures in a row in which the view turns
	var longest := 0
	const SECONDS := 90
	for n in SECONDS * 90:
		var t := fmod(n * DT, 9.0)  # turned for five seconds: at this pace that is two or three crossings
		var to := (1 if int(n * DT / 9.0) % 3 else -1) if t > 1.0 and t < 6.0 else 0
		asked += int(to != 0 and to != side)
		side = to
		if to != 0:
			last = to
		hold.call(to * 0.6)
		r._process(DT)
		var at: Vector2 = r._spot.at + Vector2(r._origin) * Ride.BLOCK
		ridden += at.distance_to(place)
		place = at
		for i: int in Ride.RIVALS:
			var o: Object = r._others[i]
			var there: Vector2 = o.trail[-1] + Vector2(r._origin) * Ride.BLOCK
			if theirs.has(i):
				others += there.distance_to(theirs[i]) / Ride.RIVALS
			theirs[i] = there
		if r._spot.way.dot(way) < 0.5:
			corners += int(way.angle_to(r._spot.way) * last > 0.0)  # to the side the bars were turned to
		way = r._spot.way
		askew = maxf(askew, minf(absf(way.x), absf(way.y)))
		room = minf(room, next_house(r, r._spot.at))
		var now: float = r._world.basis.get_euler().y
		turning = turning + 1 if absf(wrapf(now - view, -PI, PI)) > 1e-4 else 0
		longest = maxi(longest, turning)
		view = now
	var kind := "ruhig, " if gentle else ""
	expect(kind + "am Lenker so schnell wie die anderen", ridden / others > 0.9 and ridden / others < 1.1, "%.1f und %.1f m/s" % [ridden / SECONDS, others / SECONDS])
	expect(kind + "nur rechte Winkel", askew < 0.001, "%.4f daneben" % askew)
	expect(kind + "eine Ecke zur gewünschten Seite, wie lange man den Lenker auch gedreht hält", corners == asked and asked >= 9, "%d Ecken, %d mal gedreht" % [corners, asked])
	expect(kind + "nie durch ein Haus", room > 0.5, "%.2f m" % room)
	expect(kind + ("die Sicht springt, statt zu schwenken" if gentle else "die Sicht schwenkt höchstens eine Fünftelsekunde"), longest <= (1 if gentle else 18), "%d Bilder" % longest)
	# The cameras lose a fist for a moment, then for good.
	host.grips[0] = false
	for n in 18:
		r._process(DT)
	var kept: bool = r._bars
	for n in 90:
		r._process(DT)
	expect(kind + "eine kurz verlorene Faust behält den Lenker, losgelassen fährt es von selbst weiter", kept and not r._bars)
	body.forced = {}
	sim.hands.clear()
	host._now = null
	r.free()
	host.free()
