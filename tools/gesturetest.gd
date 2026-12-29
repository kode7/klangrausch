extends SceneTree
## Gestures with made-up hands; see tools/gesturetest.sh.

const DT := 1.0 / 90.0
const HEAD := Vector3(0, 1.6, 0)
var g := Gestures.new()
var bad := 0
var beat := 0.5  # of the music


## A hand before the chest. `turn` rolls it about its length: 0 palm down, PI palm up.
func hand(i: int, kind: String, at: Vector3, basis := Basis.IDENTITY) -> Dictionary:
	var s := -1.0 if i == 0 else 1.0  # the thumb of the left hand is on its right
	var out := {"wrist": Vector3.ZERO, "palm": Vector3(0, 0, -0.05), "thumb": Vector3(-0.05 * s, -0.01, -0.09), "tips": [], "knuckles": []}
	for f in 4:
		var x := (-0.035 + 0.022 * f) * s
		out.knuckles.append(Vector3(x, 0, -0.09))
		out.tips.append(Vector3(x, -0.035, -0.055) if kind == "fist" else Vector3(x, -0.02, -0.165))
	if kind in Gestures.FINGERS:
		var f := Gestures.FINGERS.find(kind)
		out.tips[f] = Vector3(-0.03 * s, -0.045, -0.115)
		out.thumb = out.tips[f] + Vector3(0.008, 0.004, 0.006)
	for key: String in ["wrist", "palm", "thumb"]:
		out[key] = at + basis * (out[key] as Vector3)
	for key: String in ["knuckles", "tips"]:
		out[key] = (out[key] as Array).map(func(v: Vector3) -> Vector3: return at + basis * v)
	return out


## Measured on the real thing, in centimetres; see the HAND lines of a session.
func told(thumb: Array, palm: Array, size: float, before := "", pinch := false) -> String:
	var gaps: Array[float] = []
	var curls: Array[float] = []
	for f in 4:
		gaps.append(thumb[f] / size)
		curls.append(palm[f] / size)
	return Gestures.tell(gaps, curls, before, pinch)


func play(left: Variant, right: Variant, seconds: float) -> Dictionary:
	var got := {"menu": 0, "next": 0, "back": 0}
	for n in ceili(seconds / DT):
		g.feed(0, left if left is Dictionary else {}, HEAD, DT)
		g.feed(1, right if right is Dictionary else {}, HEAD, DT)
		g.settle(DT, beat)
		for a: String in got:
			got[a] += int(g.fired(a))
	return got


## Both hands towards each other and apart again, at so many metres a second. `wide` is how far
## they are from each other before and after.
func clap(speed: float, lost := false, wide := 0.40) -> int:
	var count := 0
	var up := Basis(Vector3.FORWARD, PI * 0.5)
	for way: float in [-1.0, 1.0]:
		for n in ceili((wide - 0.04) / speed / DT):
			var half := wide * 0.5 - n * DT * speed * 0.5 if way < 0.0 else 0.02 + n * DT * speed * 0.5
			var gone := lost and half < 0.09
			count += play(null if gone else hand(0, "", Vector3(-half, 1.3, -0.4), up), null if gone else hand(1, "", Vector3(half, 1.3, -0.4), up.inverse()), DT).next
	return count


## Claps, one every `gap` seconds, and then silence. How often that meant "next".
func row(gap: float, times: int, missed := -1) -> int:
	var apart := func(seconds: float) -> int:
		return play(hand(0, "", Vector3(-0.13, 1.3, -0.4)), hand(1, "", Vector3(0.13, 1.3, -0.4)), seconds).next
	var count: int = apart.call(3.0)
	for n in times:
		if n == missed:  # the cameras did not see it
			count += apart.call(gap)
			continue
		var before := g.claps
		count += clap(1.7, false, 0.26)
		if g.claps != before + 1:
			print("GESTENTEST FEHLER: Klatscher nicht erkannt")
			bad += 1
		count += apart.call(gap - 2.0 * ceili(0.22 / 1.7 / DT) * DT)
	return count + apart.call(3.0)


## A right hand whose thumb is so far from index and middle finger, in lengths of the hand.
func near(index: float, middle := 0.75, pinch := false) -> Dictionary:
	var h := hand(1, "", Vector3(0.2, 1.25, -0.35))
	var size := clampf((h.wrist as Vector3).distance_to(h.knuckles[1]), 0.06, 0.13)
	h.tips[0] = (h.thumb as Vector3) + Vector3(0, 0, -index * size)
	h.tips[1] = (h.thumb as Vector3) + Vector3(0, middle * size, 0)
	h.pinch = pinch
	return h


## How many clicks this row of moments makes, each a tenth of a second long.
func clicks(row: Array) -> int:
	var count := 0
	play(null, near(0.9), 0.3)
	for moment: Array in row:
		for n in 9:
			var before := g.tap[1]
			g.feed(1, near(moment[0], moment[1], moment[2]), HEAD, DT)
			count += int(g.tap[1] and not before)
	return count


## The numbers are from a session in which the menu was hard to use.
func _test_clicks() -> void:
	expect("Zeigen mit fast geschlossenen Fingern ist kein Klick", clicks([[0.79, 0.41, false], [0.43, 0.47, false], [0.36, 0.45, false], [0.41, 0.43, false], [0.44, 0.44, false]]) == 0)
	expect("Kneifen, kaum geöffnet, nochmal: zwei Klicks", clicks([[0.42, 0.47, false], [0.24, 0.37, true], [0.37, 0.44, false], [0.40, 0.46, false], [0.25, 0.37, true], [0.39, 0.45, false]]) == 2)
	expect("Der Mittelfinger liegt mit an: ein Klick", clicks([[0.5, 0.52, false], [0.22, 0.23, true], [0.21, 0.23, true], [0.23, 0.24, true], [0.42, 0.40, false]]) == 1)
	expect("Kneifen mit dem Mittelfinger ist keiner", clicks([[0.6, 0.5, false], [0.40, 0.18, false], [0.38, 0.17, false], [0.6, 0.5, false]]) == 0)
	# The beam: trembling, a hand that gives way while it pinches, and pulling a list.
	var beam := Steady.new()
	var at := Vector3(0.2, 1.2, -0.3)
	var way := func(right: float, up := 0.0) -> Vector3: return (Basis(Vector3.UP, deg_to_rad(-right)) * Basis(Vector3.RIGHT, deg_to_rad(up)) * Vector3.FORWARD)
	var worst := 0.0
	for n in 180:
		beam.follow(at, way.call(0.6 * sin(n * 1.9), 0.6 * cos(n * 1.3)), at, 0.45, false, DT)
		worst = maxf(worst, rad_to_deg(beam.dir.angle_to(way.call(0.0)))) if n > 60 else 0.0
	expect("Zittern um 0,8 Grad, der Strahl um %.2f" % worst, worst < 0.35)
	for n in 14:  # the fingers close, and the hand sinks by 3 degrees
		beam.follow(at, way.call(0.0, -3.0 * n / 13.0), at, lerpf(0.45, 0.22, n / 13.0), n > 10, DT)
	var off := rad_to_deg(beam.dir.angle_to(way.call(0.0)))
	expect("Hand sinkt beim Kneifen um 3 Grad, der Strahl um %.2f" % off, off < 0.4)
	for n in 45:
		beam.follow(at, way.call(0.0, -3.0 + 15.0 * n / 44.0), at, 0.22, true, DT)
	var pulled := rad_to_deg(beam.dir.angle_to(way.call(0.0)))
	expect("Festhalten und ziehen: %.1f Grad mitgezogen" % pulled, pulled > 10.0)
	for n in 30:
		beam.follow(at, way.call(20.0 + 0.0 * n), at, 0.45, false, DT)
	expect("Losgelassen folgt er wieder", beam.dir.angle_to(way.call(20.0)) < deg_to_rad(0.5))


func expect(what: String, good: bool) -> void:
	print("GESTENTEST %s: %s" % ["ok" if good else "FEHLER", what])
	bad += int(not good)


func _init() -> void:
	var at := Vector3(0.2, 1.25, -0.35)
	var open := hand(1, "", at)
	for i in 2:
		var side := Vector3(-0.2 if i == 0 else 0.2, 1.25, -0.35)
		var out := Gestures.outward(i, hand(i, "", side))
		expect("Handfläche %s zeigt nach unten" % ["links", "rechts"][i], out.y < -0.95)
	play(null, open, 0.3)
	expect("offene Hand tut nichts", not g.on("trigger", 1) and not g.on("grab", 1))
	for pair: Array in [["index", "trigger"], ["fist", "grab"]]:
		play(null, open, 0.2)
		play(null, hand(1, pair[0], at), 0.2)
		expect("%s: %s" % [Gestures.NAMES[pair[0]], pair[1]], g.on(pair[1], 1) and not g.on("grab" if pair[1] == "trigger" else "trigger", 1) and not g.on(pair[1], 0))
	play(null, open, 0.2)
	expect("losgelassen", not g.on("grab", 1))
	play(null, hand(1, "index", at), 0.03)
	play(null, open, 0.1)
	expect("kurzes Zucken zählt nicht", not g.on("trigger", 1))
	expect("Menü nicht schon beim Antippen", play(null, hand(1, "middle", at), 0.3).menu == 0)
	expect("Menü nach halber Sekunde, nur einmal", play(null, hand(1, "middle", at), 2.0).menu == 1)
	play(null, open, 0.2)
	expect("und beim nächsten Mal wieder", play(null, hand(1, "middle", at), 0.8).menu == 1)
	# The palm looks at the face: that is SteamVR's.
	for i in 2:
		var where := Vector3(-0.15 if i == 0 else 0.15, 1.45, -0.4)
		var to_face := Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.FORWARD, PI)
		var mine := func(kind: String) -> Array:
			var h := hand(i, kind, where, to_face)
			return [h, null] if i == 0 else [null, h]
		play(null, null, 0.1)
		play(mine.call("")[0], mine.call("")[1], 0.2)
		var turned := g.facing[i]
		var got := play(mine.call("index")[0], mine.call("index")[1], 0.8)
		var pinched := g.on("trigger", i)
		play(mine.call("")[0], mine.call("")[1], 0.2)
		got.menu += play(mine.call("middle")[0], mine.call("middle")[1], 0.8).menu
		expect("%s zum Gesicht (%.2f): Daumen und Zeigefinger gehören der Brille, die Menügeste geht" % [["links", "rechts"][i], turned], turned > 0.8 and not pinched and got.menu == 1)
	var little := func(hold: float) -> Dictionary: return play(null, hand(1, "pinky", at), hold)
	play(null, open, 0.2)
	expect("kleiner Finger: kurz berührt tut nichts", little.call(0.3).back == 0)
	play(null, open, 0.2)
	var was: Dictionary = little.call(2.0)
	expect("gehalten heißt zurück, einmal, und sonst nichts", was.back == 1 and was.menu == 0 and was.next == 0 and not g.on("trigger", 1) and not g.on("grab", 1))
	play(null, null, 1.5)
	var rest := func(count: int) -> int: return count + play(null, null, 3.0).next
	expect("einmal klatschen reicht nicht", rest.call(clap(1.6)) == 0)
	expect("zweimal klatschen, erst nach kurzer Ruhe", clap(1.6) + clap(1.6) == 0 and rest.call(0) == 1)
	expect("auch wenn die Kameras die Hände dabei verlieren", rest.call(clap(1.6, true) + clap(1.6, true)) == 1)
	expect("schnell hintereinander, nur 12 cm auseinander", rest.call(clap(1.6) + clap(1.2, false, 0.12)) == 1)
	for bpm: float in [90.0, 105.0, 120.0, 128.0, 140.0, 174.0]:
		beat = 60.0 / bpm
		var pair := row(0.33, 2)
		var along := [row(beat, 16), row(beat * 2.0, 8), row(beat, 3), row(beat, 16, 7)]
		expect("%d Schläge je Minute: zweimal schnell schaltet %d mal, Mitklatschen %s (jeder Schlag, jeder zweite, nur drei, einer übersehen)" % [bpm, pair, along], pair == 1 and along == [0, 0, 0, 0])
	beat = 0.5
	expect("dreimal schnell ist kein Zeichen", row(0.33, 3) == 0)
	expect("erst mitklatschen, dann zweimal: schaltet einmal", row(0.5, 8) + row(0.33, 2) == 1)
	play(null, null, 1.5)
	var beside := func(half: float) -> int: return play(hand(0, "", Vector3(-half, 1.3, -0.4)), hand(1, "", Vector3(half, 1.3, -0.4)), DT).next
	var leaps := 0
	for half: float in [0.6, 0.2, 0.2, 0.055, 0.055, 0.2, 0.2, 0.055]:
		leaps += beside.call(half)
	expect("Sprünge der Kameras sind kein Klatschen", rest.call(leaps) == 0)
	play(null, null, 1.5)
	expect("Hände langsam zusammenführen ist kein Klatschen", rest.call(clap(0.3) + clap(0.3)) == 0)
	expect("gemessen: Zeigefinger", told([2.1, 6.8, 7.1, 7.6], [9.4, 11.8, 10.7, 9.2], 10.3) == "index")
	expect("gemessen: Mittelfinger", told([6.2, 2.5, 3.3, 6.6], [11.1, 9.5, 8.8, 8.8], 10.4) == "middle")
	# From a session in which the menu often opened only at the second or third try.
	expect("gemessen: Mittelfinger, scheinbar zu weit weg", told([4.4, 3.1, 4.4, 8.1], [10.0, 9.5, 8.8, 8.9], 10.4) == "middle")
	expect("gemessen: Mittelfinger, Ringfinger geht mit", told([4.1, 2.2, 2.5, 6.0], [10.3, 9.5, 8.5, 8.6], 10.4) == "middle")
	expect("gemessen: Mittelfinger, Zeigefinger fast so nah", told([3.7, 3.4, 4.8, 7.8], [10.0, 9.9, 9.4, 9.0], 10.4) == "middle")
	expect("gemessen: Ringfinger", told([7.6, 7.3, 1.9, 3.1], [11.2, 11.4, 6.8, 5.8], 10.4) == "ring")
	expect("gemessen: kleiner Finger", told([7.0, 5.4, 2.2, 0.8], [10.4, 9.5, 7.2, 6.4], 10.4) == "pinky")
	expect("gemessen: Faust, von hinten gesehen", told([6.5, 7.4, 8.7, 10.4], [6.9, 6.1, 4.7, 5.0], 10.3) == "fist")
	expect("gemessen: lockere Faust ist kein Kneifen", told([2.9, 3.2, 4.3, 6.0], [8.4, 8.2, 5.8, 5.6], 10.2) == "fist")
	expect("gemessen: Faust mit gestrecktem Zeigefinger", told([3.6, 4.8, 6.3, 7.9], [8.0, 6.1, 4.2, 4.2], 10.2) == "fist")
	expect("Kneifen mit geschlossener Hand", told([2.0, 4.6, 5.9, 7.0], [8.4, 5.2, 4.6, 4.9], 10.2) == "index")
	expect("Zeigen ist keine Faust", told([6.8, 3.0, 3.6, 5.0], [11.2, 4.6, 4.2, 4.6], 10.2) != "fist")
	expect("gemessen: ruhige Hand", told([9.5, 11.3, 11.6, 11.6], [11.3, 12.5, 11.5, 9.6], 10.3) == "")
	expect("die Brille sieht das Kneifen besser", told([3.6, 9.4, 10.2, 11.0], [8.6, 12.1, 11.2, 9.8], 10.2) == "" and told([3.6, 9.4, 10.2, 11.0], [8.6, 12.1, 11.2, 9.8], 10.2, "", true) == "index")
	_test_clicks()
	var c := ConfigFile.new()
	c.set_value("gesten", "trigger", "clap")
	c.set_value("gesten", "menu", "fist")
	g.read(c)
	expect("unmögliche und doppelte Wahl wird verworfen", g.uses.trigger == "" and g.uses.grab == "fist")
	expect("das Menü behält immer eine Geste: %s" % Gestures.NAMES[g.uses.menu], g.uses.menu != "" and g.uses.menu != "fist")
	var met := {}
	for n in 12:
		g.change("menu")
		met[g.uses.menu] = true
	expect("Auswahl überspringt Vergebenes: %s" % ", ".join(met.keys().map(func(k: String) -> String: return Gestures.NAMES[k])), met.size() == 3 and not met.has("fist") and not met.has("clap") and not met.has("pinky") and not met.has(""))
	quit(mini(bad, 1))
