extends Visual
## A glowing gas around the listener that both hands stir.


func build() -> void:
	feels_grip = true
	var gas := preload("sim.gd").new()
	gas.level = level
	simulate(gas)


func light() -> void:
	sim.set("level", level)
