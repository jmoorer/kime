class_name Vfx
extends Node3D
## One-shot effects. Everything frees itself.

const FLARE := preload("res://view/shaders/flare.gdshader")


func _flare_mat(color: Color, shape: int, billboard: bool = true) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FLARE
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("shape", shape)
	m.set_shader_parameter("billboard", billboard)
	m.set_shader_parameter("seed", randf() * TAU)
	return m


func quad(pos: Vector3, color: Color, shape: int, from: float, to: float, life: float,
		flat: bool = false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE
	if flat:
		mesh.orientation = PlaneMesh.FACE_Y
	node.mesh = mesh
	var m := _flare_mat(color, shape, not flat)
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.position = pos
	node.scale = Vector3.ONE * from
	var tween := node.create_tween().set_parallel()
	tween.tween_property(node, "scale", Vector3.ONE * to, life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	tween.tween_method(func(a: float) -> void: m.set_shader_parameter("alpha", a), 1.0, 0.0, life) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.chain().tween_callback(node.queue_free)
	return node


func particles(pos: Vector3, color: Color, count: int, speed: float, size: Vector3,
		life: float, gravity: float = -9.0, streak: bool = true, spread: float = 180.0) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = m
	p.mesh = mesh
	p.amount = count
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, gravity, 0)
	p.damping_min = speed * 0.8
	p.damping_max = speed * 1.6
	p.particle_flag_align_y = streak
	p.color = color
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


func hit(pos: Vector3, color: Color, strength: int) -> void:
	var k := float(strength)
	quad(pos, color, 0, 0.5 * k, 0.9 + 0.75 * k, 0.1 + 0.05 * k)
	quad(pos, color, 2, 0.55 * k, 0.3, 0.12)
	particles(pos, color.lerp(Color.WHITE, 0.4), 8 + strength * 9, 4.0 + 3.5 * k,
		Vector3(0.025, 0.2 + 0.07 * k, 0.025), 0.2 + 0.07 * k)
	if strength >= 2:
		quad(pos, color, 1, 0.3, 0.8 + k * 0.7, 0.2)
	if strength >= 3:
		quad(pos, Color.WHITE, 1, 0.2, 7.0, 0.4)
		particles(pos, color, 20, 7.0, Vector3(0.1, 0.1, 0.1), 0.7, -12.0, false)
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = 3.0 + k
	light.light_energy = 0.8 * k
	add_child(light)
	light.position = pos
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.18)
	tween.tween_callback(light.queue_free)


func block(pos: Vector3, strength: int) -> void:
	var c := Color(0.35, 0.65, 1.0)
	quad(pos, c, 1, 0.4, 1.2 + 0.4 * strength, 0.22)
	quad(pos, c, 2, 1.0, 0.5, 0.15)
	particles(pos, c, 10, 5.0, Vector3(0.03, 0.14, 0.03), 0.22)


func dust(pos: Vector3, amount: int = 12, speed: float = 3.0) -> void:
	var p := particles(pos + Vector3(0, 0.08, 0), Color(0.85, 0.77, 0.65, 0.75), amount, speed,
		Vector3(0.14, 0.14, 0.14), 0.45, 1.0, false, 90.0)
	p.flatness = 0.85
	p.direction = Vector3.RIGHT
	p.spread = 180.0


func shockwave(pos: Vector3, color: Color, size: float) -> void:
	quad(pos + Vector3(0, 0.05, 0), color, 1, 0.4, size, 0.4, true)
	dust(pos, 24, size * 1.2)


## Cracked-tile decal and flying rubble where a body lands hard.
func crater(pos: Vector3, size: float) -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = Vector3(pos.x, maxf(pos.y, 0.0) + 0.012, pos.z)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.14, 0.12, 0.8)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for k in 9:
		var crack := MeshInstance3D.new()
		var box := BoxMesh.new()
		var length := size * randf_range(0.35, 1.0)
		box.size = Vector3(length, 0.004, randf_range(0.02, 0.07))
		crack.mesh = box
		crack.material_override = m
		var a := k / 9.0 * TAU + randf() * 0.4
		crack.rotation.y = -a
		crack.position = Vector3(cos(a), 0, sin(a)) * length * 0.5
		root.add_child(crack)
	particles(root.position, Color(0.6, 0.52, 0.45), 22, 6.0, Vector3(0.12, 0.12, 0.12), 0.8, -14.0, false, 60.0)
	var tween := root.create_tween()
	tween.tween_interval(3.0)
	tween.tween_property(m, "albedo_color:a", 0.0, 1.5)
	tween.tween_callback(root.queue_free)


func pillar(pos: Vector3, color: Color) -> void:
	particles(pos, color, 40, 9.0, Vector3(0.05, 0.5, 0.05), 0.6, 4.0, true, 18.0)
	quad(pos + Vector3(0, 0.05, 0), color, 1, 0.5, 5.0, 0.5, true)
	quad(pos + Vector3(0, 1.1, 0), color, 2, 1.0, 5.0, 0.45)


## Fading ribbon that follows a fist or foot during an attack.
class Trail extends MeshInstance3D:
	var points: Array = [] ## [tip, base, age]
	var color := Color.WHITE
	const LIFE := 0.13

	func _init() -> void:
		mesh = ImmediateMesh.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		material_override = m
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	func step(delta: float) -> void:
		for p: Array in points:
			p[2] += delta
		while points.size() > 0 and points[0][2] > LIFE:
			points.pop_front()
		var im := mesh as ImmediateMesh
		im.clear_surfaces()
		if points.size() < 2:
			return
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for p: Array in points:
			var a: float = clampf(1.0 - p[2] / LIFE, 0.0, 1.0)
			im.surface_set_color(Color(color, a * 0.85))
			im.surface_add_vertex(p[0])
			im.surface_set_color(Color(color, 0.0))
			im.surface_add_vertex(p[1])
		im.surface_end()
