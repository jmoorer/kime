class_name Stage
extends Node3D
## The Tournament Ring: raised stone platform, temple grounds, a bouncing crowd.

const FLOOR := preload("res://view/shaders/floor.gdshader")
const CROWD := preload("res://view/shaders/crowd.gdshader")

var crowd_material := ShaderMaterial.new()
var excitement := 0.0
var training := false ## the White Hall: an endless pale room instead of the temple grounds
var _mats := {}


func _ready() -> void:
	if training:
		_white_hall()
		_merge_static()
		return
	_environment()
	_ring()
	_grounds()
	_crowd()
	_merge_static()


func _white_hall() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.9, 0.91, 0.94)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.87, 0.92)
	env.ambient_light_energy = 0.35
	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.glow_hdr_threshold = 1.3 ## the pale room sits near 1.0: keep it from blooming out
	env.fog_enabled = true
	env.fog_light_color = env.background_color
	env.fog_density = 0.025
	env.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, 30, 0)
	sun.light_energy = 0.4
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 30.0
	add_child(sun)
	var tile := func(half: float) -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = FLOOR
		m.set_shader_parameter("stone", Color(0.74, 0.75, 0.79))
		m.set_shader_parameter("groove", Color(0.5, 0.53, 0.6))
		m.set_shader_parameter("accent", Color(0.36, 0.42, 0.56))
		m.set_shader_parameter("half_size", half)
		return m
	var half := Sim.RING_HALF * 0.001 + 0.35
	var top := PlaneMesh.new()
	top.size = Vector2(half, half) * 2.0
	_mesh(top, Vector3(0, 0.002, 0), tile.call(half))
	# a flat ring painted on a floor that runs on into the fog; the edge is a wall in training
	var floor := PlaneMesh.new()
	floor.size = Vector2(400, 400)
	_mesh(floor, Vector3.ZERO, tile.call(1000.0))


func _process(delta: float) -> void:
	excitement = maxf(0.0, excitement - delta * 0.5)
	crowd_material.set_shader_parameter("excitement", excitement)


func _environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.28, 0.62)
	sky_mat.sky_horizon_color = Color(0.99, 0.66, 0.43)
	sky_mat.ground_horizon_color = Color(0.85, 0.55, 0.42)
	sky_mat.ground_bottom_color = Color(0.22, 0.18, 0.2)
	sky_mat.sky_curve = 0.12
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.55, 0.72)
	env.ambient_light_energy = 0.45
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.9, 0.62, 0.5)
	env.fog_density = 0.006
	env.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_color = Color(1.0, 0.9, 0.76)
	sun.light_energy = 0.78
	sun.shadow_enabled = true
	# one split: the default four redraw both 49k-triangle bots four times
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 30.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, -140, 0)
	fill.light_color = Color(0.45, 0.55, 1.0)
	fill.light_energy = 0.35
	add_child(fill)


func mat(color: Color, emission: float = 0.0) -> StandardMaterial3D:
	var key := "%s%f" % [color.to_html(), emission]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		if emission > 0.0:
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = emission
		_mats[key] = m
	return _mats[key]


func _mesh(mesh: Mesh, pos: Vector3, material: Material, parent: Node = self) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	parent.add_child(node)
	return node


func _box(size: Vector3, pos: Vector3, color: Color, parent: Node = self, emission := 0.0) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(b, pos, mat(color, emission), parent)


func _cyl(top: float, bottom: float, height: float, pos: Vector3, color: Color,
		sides: int = 12, parent: Node = self) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = sides
	c.rings = 1
	return _mesh(c, pos, mat(color), parent)


## Bakes the hundreds of scenery meshes into one per material to keep draw calls low on web.
func _merge_static() -> void:
	var tools := {}
	var nodes := find_children("*", "MeshInstance3D", true, false)
	for node: MeshInstance3D in nodes:
		var m := node.material_override
		if not m is StandardMaterial3D:
			continue
		if not tools.has(m):
			tools[m] = SurfaceTool.new()
		var xf := node.transform
		var parent := node.get_parent() as Node3D
		while parent != self:
			xf = parent.transform * xf
			parent = parent.get_parent() as Node3D
		(tools[m] as SurfaceTool).append_from(node.mesh, 0, xf)
		node.free()
	for m: Material in tools:
		var merged := _mesh((tools[m] as SurfaceTool).commit(), Vector3.ZERO, m)
		merged.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _ring() -> void:
	var half := Sim.RING_HALF * 0.001 + 0.35
	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = FLOOR
	floor_mat.set_shader_parameter("half_size", half)
	var top := PlaneMesh.new()
	top.size = Vector2(half, half) * 2.0
	_mesh(top, Vector3(0, 0.001, 0), floor_mat)
	_box(Vector3(half * 2, 0.62, half * 2), Vector3(0, -0.32, 0), Color(0.55, 0.47, 0.42))
	_box(Vector3(half * 2 + 0.5, 0.2, half * 2 + 0.5), Vector3(0, -0.7, 0), Color(0.4, 0.32, 0.3))
	for x in [-1, 1]:
		for z in [-1, 1]:
			var at := Vector3(x * (half + 0.55), 0, z * (half + 0.55))
			_cyl(0.18, 0.24, 2.0, at + Vector3(0, 0.2, 0), Color(0.62, 0.1, 0.08))
			_box(Vector3(0.55, 0.5, 0.55), at + Vector3(0, 1.45, 0), Color(1.0, 0.7, 0.3), self, 1.8)
			_cyl(0.05, 0.55, 0.4, at + Vector3(0, 1.9, 0), Color(0.18, 0.12, 0.16), 4)


## Distance from the ring centre to the near face of the first crowd riser, in metres.
static func stand_front() -> float:
	return 11.0 + _outset() - 0.55


## How far scenery sits beyond where it was authored, for a 13 m ring.
static func _outset() -> float:
	return (Sim.RING_HALF - 6500) * 0.001


func _grounds() -> void:
	var out := _outset()
	var ground := PlaneMesh.new()
	ground.size = Vector2(220, 220)
	_mesh(ground, Vector3(0, -0.8, 0), mat(Color(0.34, 0.46, 0.24)))
	var sand := CylinderMesh.new()
	sand.top_radius = 12.5 + out
	sand.bottom_radius = 12.5 + out
	sand.height = 0.02
	_mesh(sand, Vector3(0, -0.79, 0), mat(Color(0.76, 0.62, 0.42)))
	# temple halls on two sides, gates on the others
	for side in 4:
		var pivot := Node3D.new()
		pivot.rotation.y = side * PI * 0.5
		add_child(pivot)
		if side % 2 == 0:
			_temple(pivot, Vector3(0, -0.8, -24 - out))
		else:
			_gate(pivot, Vector3(0, -0.8, -19 - out))
		var banner_z := -17.2 - out
		for k in 9:
			var x := (-4 + k) * (5.0 + out * 0.25)
			_cyl(0.06, 0.06, 4.0, Vector3(x, 1.2, banner_z), Color(0.25, 0.16, 0.12), 6, pivot)
			var color: Color = [Color(0.75, 0.12, 0.1), Color(0.95, 0.75, 0.2), Color(0.12, 0.45, 0.55)][k % 3]
			_box(Vector3(0.9, 1.9, 0.05), Vector3(x + 0.5, 2.1, banner_z), color, pivot)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for k in 70:
		var a := rng.randf() * TAU
		var r := rng.randf_range(27, 48) + out
		var at := Vector3(cos(a) * r, -0.8, sin(a) * r)
		var h := rng.randf_range(2.0, 5.0)
		_cyl(0.2, 0.3, h * 0.5, at + Vector3(0, h * 0.25, 0), Color(0.3, 0.2, 0.14), 6)
		var leaf := Color(0.95, 0.55, 0.65) if k % 3 == 0 else Color(0.18, 0.4, 0.24)
		for j in 3:
			_cyl(0.0, h * (0.45 - j * 0.1), h * 0.4, at + Vector3(0, h * (0.55 + j * 0.2), 0), leaf, 7)
	for k in 18:
		var a := k / 18.0 * TAU + rng.randf() * 0.2
		var h := rng.randf_range(14, 34)
		var at := Vector3(cos(a) * 85, h * 0.5 - 3, sin(a) * 85)
		_cyl(0.0, rng.randf_range(18, 30), h, at, Color(0.34, 0.3, 0.5), 7)


func _temple(parent: Node, at: Vector3) -> void:
	_box(Vector3(18, 1.0, 6), at + Vector3(0, 0.5, 0), Color(0.5, 0.42, 0.38), parent)
	for k in 7:
		_cyl(0.25, 0.28, 4.0, at + Vector3(-7.5 + k * 2.5, 3.0, 2.2), Color(0.66, 0.12, 0.08), 10, parent)
	_box(Vector3(16, 4.0, 3), at + Vector3(0, 3.0, 0), Color(0.85, 0.74, 0.58), parent)
	for tier in 3:
		var w := 19.0 - tier * 5.0
		var y := 5.4 + tier * 2.5
		var roof := _cyl(w * 0.36, w * 0.74, 1.1, at + Vector3(0, y, 0), Color(0.14, 0.22, 0.3), 4, parent)
		roof.rotation.y = PI * 0.25
		roof.scale.z = 0.42
		_box(Vector3(w * 0.45, 1.4, 2.0), at + Vector3(0, y + 1.1, 0), Color(0.66, 0.12, 0.08), parent)
	_box(Vector3(3.2, 1.0, 0.15), at + Vector3(0, 4.4, 2.6), Color(0.95, 0.76, 0.25), parent, 0.4)


func _gate(parent: Node, at: Vector3) -> void:
	for x in [-3.2, 3.2]:
		_cyl(0.32, 0.38, 6.0, at + Vector3(x, 3.0, 0), Color(0.72, 0.13, 0.08), 12, parent)
	_box(Vector3(9.4, 0.5, 0.8), at + Vector3(0, 6.1, 0), Color(0.14, 0.1, 0.12), parent)
	_box(Vector3(8.2, 0.35, 0.5), at + Vector3(0, 5.1, 0), Color(0.72, 0.13, 0.08), parent)


func _crowd() -> void:
	crowd_material.shader = CROWD
	var seats: Array[Transform3D] = []
	var out := _outset()
	var extra := roundi(out / 0.72) ## more seats per half row, to fill the longer risers
	for side in 4:
		for row in 4:
			var basis := Basis(Vector3.UP, side * PI * 0.5)
			var z := -(11.0 + out + row * 1.15)
			_box(Vector3(2.0 * (11.0 + out + row * 0.8), 0.45, 1.1),
				basis * Vector3(0, -0.8 + row * 0.45 + 0.2, z), Color(0.36, 0.24, 0.18)).basis = basis
			for k in range(-14 - extra - row, 15 + extra + row):
				if (k * 7 + row * 3 + side) % 11 == 0 or absi(k) < 2:
					continue
				var p := Vector3(k * 0.72 + 0.1 * sin(k * 12.9 + row), -0.8 + row * 0.45 + 0.85, z)
				seats.append(Transform3D(basis, basis * p))
	var body := CapsuleMesh.new()
	body.radius = 0.24
	body.height = 0.85
	body.radial_segments = 8
	body.rings = 2
	var head := SphereMesh.new()
	head.radius = 0.17
	head.height = 0.34
	head.radial_segments = 8
	head.rings = 4
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for layer in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = body if layer == 0 else head
		mm.instance_count = seats.size()
		for k in seats.size():
			var t := seats[k]
			t.origin.y += 0.58 * layer
			mm.set_instance_transform(k, t)
			var c := Color.from_hsv(rng.randf(), 0.5, 0.45) if layer == 0 \
				else Color.from_hsv(0.07, rng.randf_range(0.35, 0.65), rng.randf_range(0.3, 0.65))
			mm.set_instance_color(k, c)
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = crowd_material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
