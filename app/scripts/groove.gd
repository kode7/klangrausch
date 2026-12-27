class_name Groove
extends RefCounted
## How much head and hands go along with the beat. Every movement pushes wheels that turn with the
## music: one that turns once per beat, one half as fast, one twice as fast. Whoever is in time
## pushes them the same way again and again, at whatever point of the beat; everybody else pushes
## to and fro, and it comes to nothing.

const WHEELS: Array[float] = [0.5, 1.0, 2.0]  # turns per beat
const MEMORY := 2.4  # seconds
const HEAD_LEAST := 0.006  # metres to and fro that begin to count
const HAND_LEAST := 0.025
const NECK := 0.15  # metres: makes a way out of a nod
const TRUST := 30.0  # seconds that a beat is remembered: through the pause before a drop people dance on
const WALK := Vector2(0.2, 0.4)  # metres a second that lead somewhere are steps, not a dance

var now := 0.0
var _parts: Array[Dictionary] = [{}, {}, {}]  # head, hands
var _drift := Vector3.ZERO
var _walks := 0.0
var _trust := 0.0


## `head` and each hand as in Body.feed, {} for what is not there. `beats` counts them, `sure` is
## how certain the music is about that. Call once a frame; returns 0 to 1.
func follow(head: Dictionary, hands: Array[Dictionary], beats: float, period: float, sure: float, delta: float) -> float:
	var most := maxf(_share(0, head, HEAD_LEAST, beats, period, delta),
		maxf(_share(1, hands[0], HAND_LEAST, beats, period, delta), _share(2, hands[1], HAND_LEAST, beats, period, delta)))
	var way: Vector3 = _parts[0].get("way", Vector3.ZERO)
	_drift = _drift.lerp(Vector3(way.x, 0, way.z), 1.0 - exp(-delta / 0.8))
	_walks = lerpf(_walks, _drift.length(), 1.0 - exp(-delta / 1.5))
	# Aimless movement fits by chance too, the more so the slower the music: up to 0.36 at 80 beats
	# a minute and 0.10 at 174. People who nod unevenly reach 0.6 and 0.4.
	_trust = maxf(smoothstep(0.15, 0.35, sure), _trust * exp(-delta / TRUST))
	var goal := smoothstep(0.5 * period, 0.5 * period + 0.2, most) * minf(_trust * 1.6, 1.0) * (1.0 - smoothstep(WALK.x, WALK.y, _walks))
	now = lerpf(now, goal, 1.0 - exp(-delta / 1.2))
	return now


## What share of its movement goes along with one of the wheels.
func _share(which: int, thing: Dictionary, least: float, beats: float, period: float, delta: float) -> float:
	var p := _parts[which]
	if thing.is_empty() or delta <= 0.0:
		p.clear()
		return 0.0
	var at: Vector3 = thing.at
	var up: Vector3 = (thing.basis as Basis).y  # tells nodding and tilting, but not looking around
	if p.is_empty() or at.distance_to(p.at) > 0.3:
		p.merge({"at": at, "up": up, "way": Vector3.ZERO, "nod": Vector3.ZERO, "power": 0.0, "sums": PackedVector3Array()}, true)
		p.sums.resize(WHEELS.size() * 4)
	# Nobody nods as evenly as a wheel. Smoothed to about the beat, the jerks count for less.
	var soft := 1.0 - exp(-delta * 4.4 / period)
	p.way = (p.way as Vector3).lerp((at - p.at) / delta, soft)
	p.nod = (p.nod as Vector3).lerp((up - p.up) * (NECK if which == 0 else 0.0) / delta, soft)
	p.at = at
	p.up = up
	var ease := 1.0 - exp(-delta / MEMORY)
	var sums: PackedVector3Array = p.sums
	var got := 0.0
	var power := 0.0
	var i := 0
	for s: Vector3 in [p.way * period * 0.28, p.nod * period * 0.28]:  # about metres, so fast and slow music ask for the same
		power += s.length_squared()
		for turns in WHEELS:
			var wheel := Vector2.from_angle(beats * turns * TAU)
			for push in [wheel.x, wheel.y]:
				sums[i] = sums[i].lerp(s * push, ease)
				got += 2.0 * sums[i].length_squared()
				i += 1
	p.sums = sums
	p.power = lerpf(p.power, power, ease)
	return got / (p.power + least * least * 0.5)
