extends Visual
## Sand on a sounding ball; see sim.gd.


func build() -> void:
	peaks = true
	whole = true
	settles = 2.6
	var sand := preload("sim.gd").new()
	sand.begin(chance)
	simulate(sand)
