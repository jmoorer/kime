class_name HitboxView
extends Node3D
## Debug overlay (backquote). Draws what the sim tests: live attack spheres (red),
## hurt capsules (green, grey while unhittable), projectiles (orange) and the throw
## reach (yellow). Reads the sim's own functions, never writes state.

const RED := Color(1.0, 0.1, 0.1, 0.45)
const GREEN := Color(0.1, 1.0, 0.35, 0.22)
const GREY := Color(0.7, 0.7, 0.7, 0.18)
const ORANGE := Color(1.0, 0.55, 0.0, 0.45)
const YELLOW := Color(1.0, 0.9, 0.1, 0.25)

static var shown := false ## kept across matches

var attack_meshes: Array[MeshInstance3D] = []
var _hurt: Array[MeshInstance3D] = []
var _orbs: Array[MeshInstance3D] = []
var _throws: Array[MeshInstance3D] = []


func _ready() -> void:
	for i in 2:
		_hurt.append(_add(CapsuleMesh.new()))
		var disc := CylinderMesh.new()
		disc.top_radius = Sim.THROW_RANGE * 0.001
		disc.bottom_radius = disc.top_radius
		disc.height = 0.04
		_throws.append(_add(disc))
		_paint(_throws[i], YELLOW)
	for k in GameState.MAX_PROJECTILES:
		_orbs.append(_add(_sphere()))
		_paint(_orbs[k], ORANGE)


func _sphere() -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	return mesh


func _add(mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true ## boxes sit inside the fighters
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	return node


func _paint(node: MeshInstance3D, color: Color) -> void:
	(node.material_override as StandardMaterial3D).albedo_color = color


func update(state: GameState) -> void:
	var used := 0
	for i in 2:
		var f := state.fighters[i]
		var capsule := _hurt[i].mesh as CapsuleMesh
		var height := Sim._hurt_height(f) * 0.001
		capsule.radius = Sim.BODY_RADIUS * 0.001
		capsule.height = maxf(height, capsule.radius * 2.0)
		_hurt[i].position = Vector3(f.pos_x, f.pos_y, f.pos_z) * 0.001 + Vector3.UP * capsule.height * 0.5
		_paint(_hurt[i], GREEN if Sim._hittable(f) else GREY)
		_hurt[i].visible = true
		_throws[i].visible = f.action == FighterState.Action.THROWING and f.stun == 0
		_throws[i].position = Vector3(f.pos_x, f.pos_y, f.pos_z) * 0.001
		if f.action != FighterState.Action.ATTACK:
			continue
		var m := Moves.get_move(f.move_id)
		if m.damage == 0 or m.projectile:
			continue
		for sphere in Sim.attack_spheres(f, m, Sim.attack_tick(f)):
			if used == attack_meshes.size():
				attack_meshes.append(_add(_sphere()))
				_paint(attack_meshes[used], RED)
			var node := attack_meshes[used]
			node.position = Vector3(sphere.x, sphere.y, sphere.z) * 0.001
			node.scale = Vector3.ONE * (sphere.w * 0.001)
			node.visible = true
			used += 1
	for n in range(used, attack_meshes.size()):
		attack_meshes[n].visible = false
	for k in GameState.MAX_PROJECTILES:
		var at := k * GameState.PROJECTILE_STRIDE
		_orbs[k].visible = state.projectiles[at] != 0
		if _orbs[k].visible:
			_orbs[k].position = Vector3(state.projectiles[at + 2], state.projectiles[at + 3],
				state.projectiles[at + 4]) * 0.001
			_orbs[k].scale = Vector3.ONE * (Sim.projectile_radius(state, k) * 0.001)
