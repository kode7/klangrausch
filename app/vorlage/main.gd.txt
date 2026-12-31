extends Visual
## What it shows, in one line.

var _time := 0.0
var _breath := 0.0


func build() -> void:
	sharpness = 0.8 if rich else 1.0
	lasting = ["_time", "_breath"]
	mesh(ball(40.0), "look")


## Follows the music slowly, so that no beat turns into a flash.
func step(delta: float) -> void:
	_time += delta
	_breath += (clampf(Audio.energy * 1.3, 0.0, 1.0) - _breath) * (1.0 - exp(-delta / 0.9))
	mats[0].set_shader_parameter("clock", _time)
	mats[0].set_shader_parameter("breath", _breath)
