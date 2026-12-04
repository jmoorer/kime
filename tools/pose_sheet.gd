extends SceneTree
## Visual check of every attack at its contact tick and every throw as a pair, side view.
## godot --path . --script res://tools/pose_sheet.gd -- <out.png> <fighter 0-3> [phase 0 startup half, 1 contact]

var _frame := 0
var _views: Array[FighterView] = []
var _names: Array = []
var _sheet: Image
var _out := ""
var _char := 0
var _phase := 1.0
var _state := GameState.create(1)
const COLS := 5
const CELL := Vector2i(256, 240)
const THROW_TICKS := [8, 28, 46]


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0]
	_char = int(a[1])
	_phase = float(a[2])
	# every move this kit plays: its normals (with style overrides) and its techniques
	for slot: String in ["l1", "l2", "l3", "l4", "heavy", "heavy_f", "launcher", "sweep", "air1", "air2",
			"air_heavy", "spike"] + Moves.TECHS[_char]:
		var n := Moves.normal(_char, slot)
		if AnimMap.MOVES.has(n):
			_names.append(n)
	_names.append_array(["idle", "block", "hit", "launched", "knockdown", "getup"])
	for n: String in AnimMap.THROWS:
		for tick: int in THROW_TICKS:
			_names.append("%s:%d" % [n, tick])
	var stage := Stage.new()
	root.add_child(stage)
	for i in 2:
		var v := FighterView.create(i if i == 0 else 1 - _char)
		if i == 0:
			v.free()
			v = FighterView.create(_char)
		root.add_child(v)
		_views.append(v)
	var cam := Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.1, 1.3, 4.6), Vector3(0.1, 1.05, 0))
	cam.current = true
	_sheet = Image.create(COLS * CELL.x, ceili(_names.size() / float(COLS)) * CELL.y, false, Image.FORMAT_RGBA8)


func _process(_d: float) -> bool:
	var k := _frame / 4
	if _frame % 4 == 3:
		var im := root.get_texture().get_image()
		im.convert(Image.FORMAT_RGBA8)
		var h := im.get_height()
		var w := h * CELL.x / CELL.y
		var crop := im.get_region(Rect2i((im.get_width() - w) / 2, 0, w, h))
		crop.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
		_sheet.blit_rect(crop, Rect2i(Vector2i.ZERO, CELL), Vector2i(k % COLS, k / COLS) * CELL)
	if k >= _names.size():
		_sheet.save_png(_out)
		return true
	var n: String = _names[k]
	_state.phase = GameState.Phase.FIGHT
	var f := _state.fighters[0]
	f.char_id = _char
	f.pos_x = -650
	f.face_x = 1000
	f.pos_y = 0
	f.vel_y = 0
	f.stun = 0
	f.action = FighterState.Action.IDLE
	f.action_tick = 10
	var actions := {"block": FighterState.Action.BLOCK, "hit": FighterState.Action.HITSTUN,
		"launched": FighterState.Action.LAUNCHED, "knockdown": FighterState.Action.KNOCKDOWN,
		"getup": FighterState.Action.GETUP}
	var throwing := n.begins_with("throw_")
	var rival := _state.fighters[1]
	if throwing:
		f.action = FighterState.Action.THROWING
		f.stun = 1
		f.move_id = Moves.id_of(n.get_slice(":", 0))
		f.action_tick = int(n.get_slice(":", 1))
		rival.action = FighterState.Action.THROWN
		rival.action_tick = f.action_tick
	elif AnimMap.MOVES.has(n):
		var m := Moves.get_move(Moves.id_of(n))
		f.action = FighterState.Action.ATTACK
		f.move_id = Moves.id_of(n)
		f.move_tick = int(m.startup * _phase)
		if m.air:
			f.pos_y = 800
	elif actions.has(n):
		f.action = actions[n]
		if n == "knockdown":
			f.action_tick = 36
		if n == "launched":
			f.pos_y = 900
	for i in 2:
		var v := _views[i]
		# throws hold the pair at the sim's 800 mm
		var x := -0.4 if throwing else -0.65
		if i == 1:
			x = 0.4 if throwing else 0.85
		v.position = Vector3(x, f.pos_y * 0.001 if i == 0 else 0.0, 0)
		v.rotation.y = PI * 0.5 if i == 0 else -PI * 0.5
		var pose := AnimMap.pose(_state, i, 0.3) if i == 0 or throwing \
			else {"clip": "idle", "time": 0.2, "blend": 0.0, "loop": true}
		v.apply(pose, 1.0, i == 0 and f.pos_y > 0)
	if _frame % 4 == 0:
		var old := root.get_node_or_null("tag")
		if old:
			old.free()
		var tag := Hud.label(n, 44)
		tag.name = "tag"
		tag.position = Vector2(300, 20)
		root.add_child(tag)
	_frame += 1
	return false
