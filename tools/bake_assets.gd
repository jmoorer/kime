extends SceneTree
## Bakes X Bot, Y Bot and the Mixamo clips into Godot resources under assets/baked/.
## Raw FBX files stay outside the repo.
## godot --headless --path . --script res://tools/bake_assets.gd

const LOOPS := ["idle", "idle_b", "idle_karate", "idle_capo", "idle_mma", "idle_box", "walk_f", "walk_b", "walk_l", "walk_r", "run", "fall", "block"]
## clip key -> Mixamo animation id prefix
const CLIPS := {
	"idle": "c9ca582c", "idle_b": "c9c63ce7", "walk_f": "c9cb1b52", "walk_b": "c9cadc5e",
	"walk_l": "c9cae725", "walk_r": "c9caea63", "run": "c9cbfef5", "jump": "c9ccee21",
	"flip": "c9cab793", "fall": "c9c991b1", "land": "c9c9a7e8", "dash_f": "c9c61914",
	"dash_b": "c9c619e3", "dodge_r": "c9c8f4cc", "jab": "c9c5f7e1", "cross": "c9c7f89a",
	"hook_r": "c9c5fab8", "hook_body": "c9cb0f38", "roundhouse": "c9c63db2",
	"spin_kick": "c9c62610", "uppercut": "c9c9c626", "sweep": "c9c6429a",
	"flying_kick": "c9cd423b", "crescent": "c9c626e0", "knee": "c9cae0e3",
	"flip_kick": "c9ca9f2f", "mma_kick": "c9cd385b", "armada": "c9cb9d65",
	"low_kick": "c9cd28fc", "rising": "c9c7a617", "box_upper": "c9c70319",
	"fireball": "c9c69cbf", "combo": "c9caf5b4", "butterfly": "c9c62882",
	"knee_combo": "c9c7a323", "throw": "c9c7a795", "thrown": "c9c7a914",
	# newer downloads are named by an export hash, not the id (c9cd05cf and c9cd0691)
	"takedown": "010c87dd0118392d13cd", "taken_down": "0319eefd70f9564c8b32",
	"hit_light": "c9cb033b", "hit_mid": "c9cb06f7", "hit_body": "c9cafdf9",
	"hit_big": "c9cb01c1", "launched": "c9cdb4c8", "knockdown": "c9c725f7",
	"getup": "c9c7276e", "block": "c9c71e73", "block_hit": "c9caf317",
	"cast": "beb8aa59", "charge": "c9cee10b", "victory": "c9cb3a87",
	"defeat": "c9c71abe", "bow": "c9c9f57a",
	# fighting style pass: Karate (Ren), Capoeira (Mei), Wrestling and clinch (Goro), Boxing (Sora)
	"idle_karate": "c9c63c12", "snap_kick": "c9c61f91", "thrust_kick": "c9c63f53",
	"idle_capo": "c9c6f2d7", "bencao": "c9cba193", "chapa": "c9cba31a", "chapa_gira": "c9cba4b1",
	"martelo": "c9cbb918", "meia_lua_c": "c9cbc42a", "meia_lua_f": "c9cbc81c",
	"elbow": "c9c71ff7",
	"shackle": "c9c7a3e0", "inward_block": "c9c7f41f", "idle_mma": "c9cd050b", "idle_box": "c9c70517",
	"ginga_f": "c9cbadb8", "ginga_b": "c9cbac50", "ginga_s": "c9cbaf32", "au": "c9cb9ec4",
	"esquiva_1": "c9cbde6b", "esquiva_2": "c9cbdfd3", "macaco": "c9cbb628", "hook_lead": "c9c717c6",
	"upper_lead": "c9c71880", "hook_back": "c9c70b4b", "pivot_l": "c9cb0b78", "slammer": "c9c7a9d4",
	"slammed": "c9c7f035", "snap_double": "c9c62472",
}


func _initialize() -> void:
	var root := OS.get_environment("HOME") + "/game_assets/"
	_bake_character(root + "Mixamo/x-bot/X Bot.fbx", "res://assets/baked/xbot.scn")
	_bake_character(root + "Mixamo/y-bot/Y Bot.fbx", "res://assets/baked/ybot.scn")
	var dir := root + "mixamo-library/animations/"
	var files := DirAccess.get_files_at(dir)
	var lib := AnimationLibrary.new()
	var failed := 0
	for key: String in CLIPS:
		var path := ""
		for f in files:
			if f.contains(CLIPS[key]) and f.ends_with(".fbx"):
				path = dir + f
		var scene := _load_fbx(path)
		if scene == null:
			push_error("missing clip %s" % key)
			failed += 1
			continue
		var ap: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
		var anim: Animation = ap.get_animation(&"mixamo_com").duplicate(true)
		_lock_hips(anim)
		anim.loop_mode = Animation.LOOP_LINEAR if key in LOOPS else Animation.LOOP_NONE
		lib.add_animation(key, anim)
		scene.free()
	ResourceSaver.save(lib, "res://assets/baked/anims.res", ResourceSaver.FLAG_COMPRESS)
	print("baked %d clips, %d missing" % [lib.get_animation_list().size(), failed])
	quit(1 if failed > 0 else 0)


func _load_fbx(path: String) -> Node:
	var doc := FBXDocument.new()
	var state := FBXState.new()
	if path == "" or doc.append_from_file(path, state) != OK:
		return null
	return doc.generate_scene(state)


## The sim owns position, so the hips may bob but never travel.
func _lock_hips(anim: Animation) -> void:
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		if not String(anim.track_get_path(t)).ends_with("mixamorig_Hips"):
			continue
		for k in anim.track_get_key_count(t):
			var v: Vector3 = anim.track_get_key_value(t, k)
			anim.track_set_key_value(t, k, Vector3(0, v.y, 0))


func _bake_character(src: String, dst: String) -> void:
	var scene := _load_fbx(src)
	for ap in scene.find_children("*", "AnimationPlayer", true, false):
		ap.get_parent().remove_child(ap)
		ap.free()
	_own(scene, scene)
	var packed := PackedScene.new()
	packed.pack(scene)
	ResourceSaver.save(packed, dst, ResourceSaver.FLAG_COMPRESS)
	scene.free()


func _own(node: Node, owner_node: Node) -> void:
	for c in node.get_children():
		c.owner = owner_node
		_own(c, owner_node)
