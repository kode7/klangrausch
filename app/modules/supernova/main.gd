extends Visual
## A glowing gas around the listener that both hands stir.


func build() -> void:
	feels_grip = true
	simulate(preload("sim.gd").new())
