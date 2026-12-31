extends SceneTree
## Bakes the border along which one visual gives way to the next: front() in common.gdshaderinc, by direction.
## Every pixel of every layer asks for it while two visuals are on, so it has to cost next to nothing.
## .tools/godot/Godot.app/Contents/MacOS/Godot --path app --script "$PWD/tools/make_front.gd"  (needs a window)

const SIZE := 128  # pixels of a side; the pattern has about seven bumps on it


func _init() -> void:
	_bake.call_deferred()


func hash3(p: Vector3) -> float:
	p = (p * Vector3(0.1031, 0.1030, 0.0973))
	p -= p.floor()
	p += Vector3.ONE * p.dot(Vector3(p.y, p.x, p.z) + Vector3.ONE * 33.33)
	return fposmod((p.x + p.y) * p.z, 1.0)


func noise3(p: Vector3) -> float:
	var i := p.floor()
	var f := p - i
	f = f * f * (Vector3.ONE * 3.0 - 2.0 * f)
	var out := 0.0
	for n in 8:
		var c := Vector3(n & 1, n >> 1 & 1, n >> 2)
		out += hash3(i + c) * absf(1.0 - c.x - f.x) * absf(1.0 - c.y - f.y) * absf(1.0 - c.z - f.z)
	return out


func front(way: Vector3) -> float:
	var d := way.normalized() * 1.6 + Vector3.ONE * 20.0
	d += 0.7 * Vector3(noise3(d + Vector3.ONE * 5.0), noise3(d + Vector3.ONE * 9.0), noise3(d + Vector3.ONE * 13.0))
	return clampf((noise3(d) * 0.72 + noise3(d * 3.1) * 0.28 - 0.18) / 0.64, 0.0, 1.0)


func _bake() -> void:
	var sides: Array[Image] = []
	var least := 1.0
	var most := 0.0
	for side in 6:
		var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RH)
		for y in SIZE:
			for x in SIZE:
				var u := (x + 0.5) / SIZE * 2.0 - 1.0
				var v := (y + 0.5) / SIZE * 2.0 - 1.0
				var way: Vector3 = [Vector3(1, -v, -u), Vector3(-1, -v, u), Vector3(u, 1, v), Vector3(u, -1, -v), Vector3(u, -v, 1), Vector3(-u, -v, -1)][side]
				var f := front(way)
				least = minf(least, f)
				most = maxf(most, f)
				img.set_pixel(x, y, Color(f, 0, 0))
		sides.append(img)
	var cube := Cubemap.new()
	cube.create_from_images(sides)
	print("GEBACKEN %s, von %.2f bis %.2f" % [error_string(ResourceSaver.save(cube, "res://shaders/front.res", ResourceSaver.FLAG_COMPRESS)), least, most])
	quit()
