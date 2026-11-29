extends SceneTree
## Average primitives and draw calls over an AI match, with optional features off.
## godot --path . --script res://tools/perf.gd -- <full|noshadow|nooutline|nocrowd>

var _frame := 0
var _m: Match
var _sum := Vector2.ZERO
var _n := 0


func _initialize() -> void:
	var sfx := Sfx.new()
	root.add_child(sfx)
	_m = Match.new()
	_m.sfx = sfx
	_m.config = {"chars": [0, 1], "difficulty": 2, "seed": 5, "demo": true}
	root.add_child(_m)


func _process(_d: float) -> bool:
	_frame += 1
	var mode := OS.get_cmdline_user_args()[0]
	if _frame == 2:
		if mode == "noshadow":
			for l: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", true, false):
				l.shadow_enabled = false
		if mode == "nooutline":
			for v in _m.views:
				for mat in v.materials:
					mat.next_pass = null
		if mode == "nocrowd":
			for c: Node3D in root.find_children("*", "MultiMeshInstance3D", true, false):
				c.visible = false
	if _frame % 600 == 130:
		for f in _m.state.fighters:
			f.ki = FighterState.MAX_KI
	if _frame > 60:
		_sum += Vector2(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		_n += 1
	if _frame >= 900:
		print("%s: primitives %d, draw calls %d" % [mode, _sum.x / _n, _sum.y / _n])
		return true
	return false
