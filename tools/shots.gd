extends SceneTree
## Visual check: plays an AI match and saves screenshots.
## godot --path . --script res://tools/shots.gd -- <out dir> [demo]

var _frame := 0
var _match: Match
var _out := ""
var _taken := {}
var _count := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	var sfx := Sfx.new()
	root.add_child(sfx)
	_match = Match.new()
	_match.sfx = sfx
	# AI drives both fighters, but with the real third-person camera and HUD.
	_match.config = {"chars": [0, 1], "difficulty": 2, "seed": 5, "demo": true}
	root.add_child(_match)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		_match.camera.orbit_demo = false
		_match.hud.demo = false
	if _frame % 600 == 130:
		for f in _match.state.fighters:
			f.ki = FighterState.MAX_KI
	var shot := ""
	if _frame == 60:
		shot = "intro"
	elif _frame % 240 == 200:
		shot = "t%05d" % _frame
	for e in _match.state.events:
		if e.type in [&"super", &"perfect", &"teleport", &"bounce", &"burst", &"round_end", &"grab"] \
				and _count.get(e.type, 0) < 2:
			_count[e.type] = _count.get(e.type, 0) + 1
			_taken[_frame + (14 if e.type != &"super" else 24)] = "%s%d" % [e.type, _count[e.type]]
			if e.type == &"super":
				_taken[_frame + 75] = "superhit%d" % _count[e.type]
		if e.type == &"hit" and e.strength >= 2 and _count.get(&"hit", 0) < 3 and _frame > 300:
			_count[&"hit"] = _count.get(&"hit", 0) + 1
			_taken[_frame + 2] = "hit%d" % _count[&"hit"]
	if _taken.has(_frame):
		shot = _taken[_frame]
	if shot != "":
		root.get_texture().get_image().save_png("%s/%s.png" % [_out, shot])
	if _frame % 600 == 599:
		print("fps %d draw calls %d primitives %d" % [Engine.get_frames_per_second(),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	return _frame > 3600 or _match.state.phase == GameState.Phase.MATCH_END
