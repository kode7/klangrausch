extends Visual
## Mirrors folded in 3D, all around the listener. Turning a raised hand turns the mirrors
## against each other, as in the tube of a real one: the left one the large shapes, the right
## one what is inside them.


func build() -> void:
	sharpness = 0.7 if rich else 1.0
	edges = true
	roam = 0.4  # from the side the ridges fray
	mesh(ball(40.0), "look")
	link("left.roll").only("left.raised").unless_held().dead(0.1).spring(0.7, 0.8).to("outer")
	link("right.roll").only("right.raised").unless_held().dead(0.1).spring(0.7, 0.8).to("inner")
