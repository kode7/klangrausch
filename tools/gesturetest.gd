extends SceneTree
## Gestures with made-up hands; see tools/gesturetest.sh.

const DT := 1.0 / 90.0
const HEAD := Vector3(0, 1.6, 0)
var g := Gestures.new()
var bad := 0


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


func play(left: Variant, right: Variant, seconds: float) -> Dictionary:
	var got := {"menu": 0, "next": 0}
	for n in ceili(seconds / DT):
		g.feed(0, left if left is Dictionary else {}, HEAD, DT)
		g.feed(1, right if right is Dictionary else {}, HEAD, DT)
		g.settle(DT)
		for a: String in got:
			got[a] += int(g.fired(a))
	return got


## Both hands towards each other and apart again, at so many metres a second.
func clap(speed: float, lost := false) -> int:
	var count := 0
	var up := Basis(Vector3.FORWARD, PI * 0.5)
	for way: float in [-1.0, 1.0]:
		for n in ceili(0.36 / speed / DT):
			var half := 0.20 - n * DT * speed * 0.5 if way < 0.0 else 0.02 + n * DT * speed * 0.5
			var gone := lost and half < 0.09
			count += play(null if gone else hand(0, "", Vector3(-half, 1.3, -0.4), up), null if gone else hand(1, "", Vector3(half, 1.3, -0.4), up.inverse()), DT).next
	return count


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
		expect("%s zum Gesicht (%.2f): nichts löst aus" % [["links", "rechts"][i], turned], turned > 0.8 and not pinched and got.menu == 0)
	play(null, null, 1.5)
	expect("einmal klatschen reicht nicht", clap(1.6) == 0)
	play(null, null, 1.5)
	expect("zweimal klatschen", clap(1.6) + clap(1.6) == 1)
	play(null, null, 1.5)
	expect("auch wenn die Kameras die Hände dabei verlieren", clap(1.6, true) + clap(1.6, true) == 1)
	play(null, null, 1.5)
	expect("Hände langsam zusammenführen ist kein Klatschen", clap(0.3) + clap(0.3) == 0)
	var c := ConfigFile.new()
	c.set_value("gesten", "trigger", "clap")
	c.set_value("gesten", "menu", "fist")
	g.read(c)
	expect("unmögliche und doppelte Wahl wird verworfen", g.uses.trigger == "" and g.uses.menu == "" and g.uses.grab == "fist")
	var met := {}
	for n in 12:
		g.change("menu")
		met[g.uses.menu] = true
	expect("Auswahl überspringt Vergebenes: %s" % ", ".join(met.keys().map(func(k: String) -> String: return Gestures.NAMES[k])), met.size() == 5 and not met.has("fist") and not met.has("clap"))
	quit(mini(bad, 1))
