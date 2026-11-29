# Clicks through the real menus: godot --headless --path . --fixed-fps 60 --script res://tests/flow_runner.gd
# Pass `-- <dir>` without --headless to also save a screenshot of each page.
extends SceneTree

class _Idle extends AIController:
	func decide(_s: GameState) -> InputFrame:
		return InputFrame.new()


var _main: Node
var _failed := 0
var _shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_shots = args[0] if args.size() > 0 else ""
	_main = load("res://view/main.tscn").instantiate()
	root.add_child(_main)
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failed += 1
		push_error("FAIL " + label)


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _shot(name: String) -> void:
	await _wait(20)
	if _shots != "":
		root.get_texture().get_image().save_png("%s/%s.png" % [_shots, name])


func _press(text: String) -> bool:
	for b: Button in _main.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion() and not b.get_parent().is_queued_for_deletion() and b.text.contains(text):
			b.pressed.emit()
			await _wait(3)
			return true
	_check(false, "button '%s' exists" % text)
	return false


func _run() -> void:
	await _wait(90)
	await _shot("title")
	await _press("How to play")
	await _shot("howto")
	await _press("Back")
	await _press("Versus")
	await _press("Mei")
	await _press("Difficulty")
	await _shot("select")
	await _press("FIGHT")
	var m: Match = _main._match
	_check(m.config.chars == [1, 0] and not m.config.demo, "versus starts as Mei")
	await _wait(Sim.INTRO_TICKS + 10)
	# a real key press must reach the sim; park the rival so it cannot interrupt
	m.ai[1] = _Idle.new()
	var x := m.state.fighters[0].pos_x
	Input.action_press(&"move_forward")
	await _wait(20)
	Input.action_release(&"move_forward")
	_check(m.state.fighters[0].pos_x > x, "W walks toward the rival")
	Input.action_press(&"light")
	await _wait(3)
	Input.action_release(&"light")
	_check(m.state.fighters[0].action == FighterState.Action.ATTACK, "click attacks")
	# pause freezes the match
	var esc := InputEventAction.new()
	esc.action = &"ui_cancel"
	esc.pressed = true
	_main._unhandled_input(esc)
	var tick := m.state.tick
	await _wait(10)
	_check(m.state.tick == tick, "pause stops the sim")
	await _shot("pause")
	await _press("Resume")
	await _wait(10)
	_check(m.state.tick > tick, "resume continues")
	m.finished.emit(1)
	await _wait(3)
	await _shot("lose")
	await _press("Main menu")

	await _press("Tournament Run")
	await _press("ENTER THE TOURNAMENT")
	await _shot("prefight")
	for fight in 5:
		await _press("FIGHT")
		await _wait(5)
		_check(not _main._match.config.demo, "run fight %d starts" % fight)
		_main._match.finished.emit(0)
		await _wait(3)
		var picks: int = _main._run.picks_left
		while fight < 4 and picks > 0:
			if fight == 0:
				await _shot("upgrade")
			var offers: Array = _main.find_children("*", "Button", true, false).filter(
				func(b: Button) -> bool: return not b.is_queued_for_deletion() and b.text.contains("\n"))
			_check(offers.size() >= 3, "three scrolls offered")
			offers[offers.size() - 3].pressed.emit()
			await _wait(3)
			picks -= 1
	_check(_main._run.champion() and _main._run.taken.size() == 5, "champion with 5 scrolls")
	await _shot("champion")
	await _press("Main menu")
	# a full AI-vs-AI match through the view layer, to catch runtime errors in effects
	var demo: Match = _main._match
	for f in demo.state.fighters:
		f.ki = 300
	Engine.time_scale = 1.0
	await _wait(5000 if _shots == "" else 60)
	print("Flow: %s" % ("passed" if _failed == 0 else "%d failures" % _failed))
	quit(1 if _failed > 0 else 0)
