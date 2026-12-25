extends Visual
## Mirrors folded in 3D, all around the listener.


func build() -> void:
	sharpness = 0.7 if rich else 1.0
	roam = 0.4  # from the side the ridges fray
	mesh(ball(40.0), "look")
