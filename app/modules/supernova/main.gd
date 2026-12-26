extends Visual
## A glowing gas around the listener that both hands stir. Before a drop it gathers in a turning
## disc, which then bursts into a ring. Whoever moves along with the beat makes it larger.


func build() -> void:
	peaks = true
	feels_grip = true
	var gas := preload("sim.gd").new()
	gas.level = level
	simulate(gas)


func light() -> void:
	sim.set("level", level)
