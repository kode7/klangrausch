extends Visual
## Sand on a sounding ball; see sim.gd.


func build() -> void:
	peaks = true
	whole = true
	settles = 2.6
	simulate(preload("sim.gd").new())
