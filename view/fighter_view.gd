class_name FighterView
extends Node3D
## One bot on screen. Samples the baked clips by hand so the pose always matches
## the sim tick, and cross-fades from the previous pose when the clip changes.

const LIB: AnimationLibrary = preload("res://assets/baked/anims.res")
const BODIES := [preload("res://assets/baked/xbot.scn"), preload("res://assets/baked/ybot.scn")]
const TOON := preload("res://view/shaders/toon.gdshader")
const OUTLINE := preload("res://view/shaders/outline.gdshader")
const GHOST := preload("res://view/shaders/ghost.gdshader")
## per fighter: surface, joints, signature glow
const PALETTES := [
	[Color(0.92, 0.9, 0.86), Color(0.78, 0.1, 0.08), Color(1.0, 0.55, 0.15)],
	[Color(0.1, 0.55, 0.62), Color(0.98, 0.78, 0.25), Color(0.35, 0.85, 1.0)],
	[Color(0.42, 0.3, 0.22), Color(0.95, 0.5, 0.1), Color(1.0, 0.6, 0.2)],
	[Color(0.85, 0.88, 0.92), Color(0.2, 0.3, 0.55), Color(0.7, 0.8, 1.0)],
]

const MAX_GHOSTS := 4 ## each one is a full copy of the bot
const DEFAULT_RIM_COLOR := Color(1.0, 0.9, 0.75, 1.0)
const DEFAULT_RIM := 0.35
const PRIMED_RIM_COLOR := Color(1.0, 0.84, 0.2, 1.0)

var skeleton: Skeleton3D
var char_id := 0
var body_id := 0
var glow := Color.WHITE
var materials: Array[ShaderMaterial] = []
var flash := 0.0
var flash_color := Color.WHITE
var primed := false
var _primed_time := 0.0
var _clip := ""
var _blend_left := 0.0
var _blend_total := 0.1
var _from_rot: Array[Quaternion] = []
var _from_hips := Vector3.ZERO
var _hips := 0
var _tracks := {}


## `look` (tournament contestants) may set "body" and "palette" [surface, joints, glow].
static func create(p_char: int, alt: bool = false, look: Dictionary = {}) -> FighterView:
	var v := FighterView.new()
	v.char_id = p_char
	v.body_id = look.get("body", p_char % BODIES.size())
	if look.has("palette"):
		alt = false
	var body: Node3D = BODIES[v.body_id].instantiate()
	v.add_child(body)
	v.skeleton = body.find_children("*", "Skeleton3D", true, false)[0]
	v._hips = v.skeleton.find_bone("mixamorig_Hips")
	v._from_rot.resize(v.skeleton.get_bone_count())
	var palette: Array = look.get("palette", PALETTES[p_char])
	v.glow = palette[2]
	var meshes := body.find_children("*", "MeshInstance3D", true, false)
	for mesh: MeshInstance3D in meshes:
		var color: Color = palette[1] if String(mesh.name).ends_with("Joints") else palette[0]
		if alt:
			color = Color.from_hsv(fmod(color.h + 0.42, 1.0), color.s, color.v * 0.75)
		var mat := ShaderMaterial.new()
		mat.shader = TOON
		mat.set_shader_parameter("albedo", color)
		var line := ShaderMaterial.new()
		line.shader = OUTLINE
		mat.next_pass = line
		v.materials.append(mat)
		for k in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(k, mat)
	if alt:
		v.glow = Color.from_hsv(fmod(v.glow.h + 0.42, 1.0), 0.75, 1.0)
	v._add_headband(v.glow if p_char == 1 or look.has("palette") else Color(0.85, 0.08, 0.05))
	return v


func _add_headband(color: Color) -> void:
	var attach := BoneAttachment3D.new()
	skeleton.add_child(attach)
	attach.bone_name = "mixamorig_Head"
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color * 0.35
	var band := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.092
	torus.outer_radius = 0.118
	band.mesh = torus
	band.material_override = mat
	band.position = Vector3(0, 0.115, 0.012)
	attach.add_child(band)
	for k in 2:
		var tail := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.03, 0.01, 0.17)
		tail.mesh = box
		tail.material_override = mat
		tail.position = Vector3(-0.04 + 0.08 * k, 0.095 - 0.035 * k, -0.17)
		tail.rotation = Vector3(-0.35 - 0.2 * k, 0.25 - 0.5 * k, 0)
		attach.add_child(tail)


func apply(pose: Dictionary, delta: float, airborne: bool) -> void:
	var anim := LIB.get_animation(pose.clip)
	var time: float = pose.time
	time = fposmod(time, anim.length) if pose.loop else clampf(time, 0.0, anim.length)
	if pose.clip != _clip:
		_clip = pose.clip
		_blend_total = maxf(0.001, pose.blend)
		_blend_left = _blend_total
		for b in skeleton.get_bone_count():
			_from_rot[b] = skeleton.get_bone_pose_rotation(b)
		_from_hips = skeleton.get_bone_pose_position(_hips)
	_blend_left = maxf(0.0, _blend_left - delta)
	var w := 1.0 - _blend_left / _blend_total
	if not _tracks.has(pose.clip):
		_tracks[pose.clip] = _map_tracks(anim)
	for pair: Vector2i in _tracks[pose.clip]:
		var track := pair.x
		var bone := pair.y
		if anim.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			var q := anim.rotation_track_interpolate(track, time)
			if w < 1.0:
				q = _from_rot[bone].slerp(q, w)
			skeleton.set_bone_pose_rotation(bone, q)
		elif bone == _hips:
			var p := anim.position_track_interpolate(track, time)
			# The sim owns height while airborne; the clip may only add a little.
			if airborne:
				p.y = clampf(p.y, 0.8, 1.0)
			if w < 1.0:
				p = _from_hips.lerp(p, w)
			skeleton.set_bone_pose_position(bone, p)


func _map_tracks(anim: Animation) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for t in anim.get_track_count():
		var bone := skeleton.find_bone(anim.track_get_path(t).get_subname(0))
		var kind := anim.track_get_type(t)
		if bone >= 0 and (kind == Animation.TYPE_ROTATION_3D
				or (kind == Animation.TYPE_POSITION_3D and bone == _hips)):
			out.append(Vector2i(t, bone))
	return out


func bone_position(bone: String) -> Vector3:
	var id := skeleton.find_bone("mixamorig_" + bone)
	return skeleton.global_transform * skeleton.get_bone_global_pose(id).origin


func update_materials(delta: float) -> void:
	flash = maxf(0.0, flash - delta * 7.0)
	var rim_c := DEFAULT_RIM_COLOR
	var rim_v := DEFAULT_RIM
	var show_flash := flash
	var show_flash_color := flash_color
	if primed:
		_primed_time += delta
		var pulse := 0.5 + 0.5 * sin(_primed_time * 14.0)
		rim_c = PRIMED_RIM_COLOR.lerp(Color(1.0, 0.96, 0.65, 1.0), pulse * 0.45)
		rim_v = 1.25 + 0.85 * pulse
		if show_flash <= 0.01:
			show_flash = 0.07 + 0.05 * pulse
			show_flash_color = PRIMED_RIM_COLOR
	else:
		_primed_time = 0.0
	for m in materials:
		m.set_shader_parameter("flash", show_flash)
		m.set_shader_parameter("flash_color", show_flash_color)
		m.set_shader_parameter("rim_color", rim_c)
		m.set_shader_parameter("rim", rim_v)


## A frozen, glowing copy of the current pose that fades out.
func spawn_ghost(parent: Node, color: Color, life: float = 0.35) -> void:
	if get_tree().get_nodes_in_group(&"ghosts").size() >= MAX_GHOSTS:
		return
	var body: Node3D = BODIES[body_id].instantiate()
	parent.add_child(body)
	body.add_to_group(&"ghosts")
	body.global_transform = (get_child(0) as Node3D).global_transform
	var sk: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	for b in sk.get_bone_count():
		sk.set_bone_pose_rotation(b, skeleton.get_bone_pose_rotation(b))
		sk.set_bone_pose_position(b, skeleton.get_bone_pose_position(b))
	var mat := ShaderMaterial.new()
	mat.shader = GHOST
	mat.set_shader_parameter("color", color)
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tween := body.create_tween()
	tween.tween_method(func(a: float) -> void: mat.set_shader_parameter("alpha", a), 0.8, 0.0, life)
	tween.tween_callback(body.queue_free)
