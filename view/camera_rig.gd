class_name CameraRig
extends Camera3D
## Over-the-shoulder lock-on camera behind fighter 0 (GDD §5.8), with shake,
## a super close-up and a KO orbit.

var shake := 0.0
var punch := 0.0
var cine_focus := -1 ## fighter index to close up on
var cine_time := 0.0
var cine_length := 0.0
var orbit_demo := false
var side_view := false ## hotseat: both players watch from the side
var _side := Vector3.BACK ## which way the side camera stands off the fighters
var _yaw := 0.0
var _focus := Vector3(0, 1, 0)
var _pos := Vector3(0, 3, 6)
var _clock := 0.0
var _noise := FastNoiseLite.new()


func _ready() -> void:
	fov = 62.0
	_noise.frequency = 2.2
	current = true


func add_shake(amount: float) -> void:
	shake = minf(1.0, shake + amount)


func close_up(index: int, seconds: float) -> void:
	cine_focus = index
	cine_time = seconds
	cine_length = seconds


func snap(a: Vector3, b: Vector3) -> void:
	var d := b - a
	_yaw = atan2(d.x, d.z)
	cine_time = 0.0
	# each round starts with the first fighter on the left
	if Vector2(d.x, d.z).length() > 0.1:
		_side = Vector3(d.x, 0, d.z).normalized().cross(Vector3.UP)
	follow([a, b], 100.0)


func follow(p: Array, delta: float) -> void:
	_clock += delta
	var a: Vector3 = p[0]
	var b: Vector3 = p[1]
	var flat := Vector3(b.x - a.x, 0, b.z - a.z)
	var sep := flat.length()
	if sep > 0.4:
		# swings smoothly when the fighters swap sides
		_yaw = lerp_angle(_yaw, atan2(flat.x, flat.z), 1.0 - exp(-delta * 7.0))
	var dir := Vector3(sin(_yaw), 0, cos(_yaw))
	var right := dir.cross(Vector3.UP)
	var height := maxf(maxf(a.y, b.y), 0.0)
	var back := 3.1 + sep * 0.22 + height * 0.5
	var want := a + dir * -back + right * (2.0 + sep * 0.07)
	want.y = maxf(a.y, 0.0) * 0.55 + 2.4 + sep * 0.07 + height * 0.15
	var look := a.lerp(b, 0.6)
	look.y = maxf(look.y, -0.5) * 0.7 + 1.05
	var fov_want := 62.0

	if side_view:
		if sep > 0.4:
			var across := flat.normalized().cross(Vector3.UP)
			# take the nearer of the two sides, so crossing fighters never flip the view
			_side = across if across.dot(_side) >= 0.0 else -across
		var mid := (a + b) * 0.5
		mid.y = maxf(mid.y, 0.0)
		want = mid + _side * (4.6 + sep * 0.6 + height * 0.5) + Vector3.UP * (1.9 + sep * 0.1 + height * 0.2)
		look = mid + Vector3.UP * 1.0
	if orbit_demo:
		var angle := _clock * 0.18
		var mid := (a + b) * 0.5
		want = mid + Vector3(sin(angle), 0, cos(angle)) * (5.0 + sep * 0.4) + Vector3.UP * 2.1
		look = mid + Vector3.UP * 0.9
	if cine_time > 0.0 and cine_focus >= 0:
		cine_time -= delta
		var u := 1.0 - cine_time / cine_length
		var who: Vector3 = p[cine_focus]
		var to: Vector3 = (p[1 - cine_focus] - who)
		to.y = 0
		to = to.normalized() if to.length() > 0.1 else dir
		var side := to.cross(Vector3.UP)
		want = who + to.rotated(Vector3.UP, 0.9 - u * 0.7) * (3.9 - u * 0.6) + Vector3.UP * (1.1 + u * 0.6)
		want += side * 0.9
		look = who + Vector3.UP * 1.15
		fov_want = 50.0

	var rate := 1.0 - exp(-delta * (22.0 if cine_time > 0.0 else 11.0))
	_pos = _pos.lerp(want, rate)
	_focus = _focus.lerp(look, rate)
	shake = maxf(0.0, shake - delta * 2.6)
	punch = maxf(0.0, punch - delta * 3.0)
	var s := shake * shake
	var jitter := Vector3(_noise.get_noise_1d(_clock * 22.0), _noise.get_noise_1d(_clock * 22.0 + 40.0),
		_noise.get_noise_1d(_clock * 22.0 + 80.0)) * s * 0.55
	look_at_from_position(_pos + jitter, _focus + jitter * 0.5, Vector3.UP)
	rotation.z += _noise.get_noise_1d(_clock * 18.0 + 10.0) * s * 0.08
	fov = lerpf(fov, fov_want - punch * 7.0, 1.0 - exp(-delta * 18.0))
