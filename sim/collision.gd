class_name Collision
extends RefCounted
## Custom integer overlap tests (no Godot physics in gameplay). Units: mm.


## Sphere vs sphere. Uses squared distances so no sqrt/float is needed.
static func spheres_overlap(ax: int, ay: int, az: int, ar: int,
		bx: int, by: int, bz: int, br: int) -> bool:
	var dx := ax - bx
	var dy := ay - by
	var dz := az - bz
	var r := ar + br
	return dx * dx + dy * dy + dz * dz <= r * r

# TODO(M1): capsule (vertical segment + radius) vs sphere for hurtboxes.
