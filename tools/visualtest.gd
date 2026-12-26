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


func made(id: String) -> Node3D:
	var v: Node3D = load("res://modules/%s/main.gd" % id).new()
	v.host = host
	v.rich = true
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
	print("VISUALTEST %s" % ("bestanden" if bad == 0 else "%d FEHLER" % bad))
	host.free()
	quit(int(bad > 0))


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
