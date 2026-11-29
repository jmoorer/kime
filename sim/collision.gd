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


## Upright capsule (feet at base_y) vs sphere, for hurtboxes.
static func capsule_sphere(cx: int, base_y: int, cz: int, radius: int, height: int,
		sx: int, sy: int, sz: int, sr: int) -> bool:
	var y := clampi(sy, base_y + radius, base_y + maxi(radius, height - radius))
	return spheres_overlap(cx, y, cz, radius, sx, sy, sz, sr)


## Integer square root (floor).
static func isqrt(n: int) -> int:
	if n <= 0:
		return 0
	var x := n
	var y := (x + 1) >> 1
	while y < x:
		x = y
		y = (x + n / x) >> 1
	return x
