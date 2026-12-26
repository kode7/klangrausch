extends Visual
## A fractal ball between mirrors.

var _time := float(OS.get_environment("KR_FRACTAL"))


func build() -> void:
	sharpness = 0.7 if rich else 1.0
	lasting = ["_time"]
	mesh(ball(40.0), "fractal")


## One ball at first; after a few seconds mirrors close in from all sides until twelve of
## them, merging and parting, surround the listener. They stay, withdraw and come back.
func step(delta: float) -> void:
	_time += delta
	var t := fposmod(_time, 60.0)
	var shut := smoothstep(4.0, 11.0, t) * (1.0 - smoothstep(44.0, 54.0, t))
	mats[0].set_shader_parameter("mirror", shut)
	mats[0].set_shader_parameter("clock", _time)
