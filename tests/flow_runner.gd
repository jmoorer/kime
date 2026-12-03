# Clicks through the real menus: godot --headless --path . --fixed-fps 60 --script res://tests/flow_runner.gd
# Pass `-- <dir>` without --headless to also save a screenshot of each page.
extends SceneTree

## Picking Mei makes the rival kit 2; this many presses of Player 2 come back round to Mei.
const NAMES_AFTER_MEI := 3

class _Idle extends AIController:
	func decide(_s: GameState) -> InputFrame:
		return InputFrame.new()


var _main: Node
var _failed := 0
var _shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_shots = args[0] if args.size() > 0 else ""
	if _shots != "":
		root.always_on_top = true ## an occluded window stops rendering and every shot repeats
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


## Feeds a real key event and returns the buttons each player's sampler reads.
func _buttons_for(key: Key, location: KeyLocation = KEY_LOCATION_UNSPECIFIED) -> Array:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.location = location
	e.pressed = true
	Input.parse_input_event(e)
	await _wait(2)
	var out := [KbmInput.sample(0).buttons, KbmInput.sample(1).buttons]
	var up := e.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await _wait(2)
	return out


func _hold(action: StringName, frames: int) -> void:
	Input.action_press(action)
	await _wait(frames)
	Input.action_release(action)


func _hotseat() -> void:
	var I := InputFrame
	var p1 := {KEY_W: I.FORWARD, KEY_S: I.BACK, KEY_A: I.LEFT, KEY_D: I.RIGHT, KEY_V: I.LIGHT,
		KEY_B: I.HEAVY, KEY_SPACE: I.JUMP, KEY_E: I.THROW, KEY_Q: I.TECH_1, KEY_R: I.TECH_2,
		KEY_F: I.TECH_3, KEY_C: I.CHARGE}
	var p2 := {KEY_UP: I.FORWARD, KEY_DOWN: I.BACK, KEY_LEFT: I.LEFT, KEY_RIGHT: I.RIGHT,
		KEY_J: I.LIGHT, KEY_K: I.HEAVY, KEY_L: I.JUMP, KEY_P: I.THROW, KEY_U: I.TECH_1,
		KEY_I: I.TECH_2, KEY_O: I.TECH_3, KEY_M: I.CHARGE}
	for key: Key in p1:
		_check(await _buttons_for(key) == [p1[key], 0], "key %s drives only P1" % OS.get_keycode_string(key))
	for key: Key in p2:
		_check(await _buttons_for(key) == [0, p2[key]], "key %s drives only P2" % OS.get_keycode_string(key))
	_check(await _buttons_for(KEY_SHIFT, KEY_LOCATION_LEFT) == [I.BLOCK, 0], "left shift blocks for P1")
	_check(await _buttons_for(KEY_SHIFT, KEY_LOCATION_RIGHT) == [0, I.BLOCK], "right shift blocks for P2")

	await _press("Hotseat test")
	for k in NAMES_AFTER_MEI: ## cycle player 2 round to Mei
		await _press("Player 2")
	await _press("FIGHT")
	var m: Match = _main._match
	# Mei was picked earlier in the flow, so cycling player 2 back to her makes a mirror match
	_check(m.config.get("hotseat", false) and m.config.chars == [1, 1], "hotseat mirror match starts")
	await _wait(Sim.INTRO_TICKS + 10)
	var screen_order := func() -> float:
		return m.camera.global_basis.x.dot(m.views[1].position - m.views[0].position)
	_check(screen_order.call() > 0.0, "P1 starts on the left")
	var x := [m.state.fighters[0].pos_x, m.state.fighters[1].pos_x]
	await _hold(&"move_forward", 12)
	_check(m.state.fighters[0].pos_x > x[0] and m.state.fighters[1].pos_x == x[1], "W moves only P1")
	x = [m.state.fighters[0].pos_x, m.state.fighters[1].pos_x]
	await _hold(&"p2_move_forward", 12)
	_check(m.state.fighters[1].pos_x < x[1] and m.state.fighters[0].pos_x == x[0], "Up moves only P2")
	await _hold(&"p2_light", 3)
	_check(m.state.fighters[1].action == FighterState.Action.ATTACK
		and m.state.fighters[0].action != FighterState.Action.ATTACK, "J attacks for P2 only")
	await _shot("hotseat")
	await _wait(60)
	_check(not m.hitboxes.visible, "hitboxes start hidden")
	await _buttons_for(KEY_QUOTELEFT)
	_check(m.hitboxes.visible, "backquote shows the hitboxes")
	await _hold(&"light", 3)
	var expected := 0
	for i in 60:
		var f := m.state.fighters[0]
		expected = Sim.attack_spheres(f, Moves.get_move(f.move_id), Sim.attack_tick(f)).size()
		if f.action == FighterState.Action.ATTACK and expected > 0:
			break
		await process_frame
	var drawn: int = m.hitboxes.attack_meshes.filter(func(s: MeshInstance3D) -> bool: return s.visible).size()
	_check(expected > 0 and drawn == expected, "draws the live attack spheres (%d of %d)" % [drawn, expected])
	await _shot("hitboxes")
	# fighters trade places: the camera must stay on its side, never whip around
	var forward := -m.camera.global_basis.z
	m.state.fighters[0].pos_x = 2000
	m.state.fighters[1].pos_x = -2000
	await _wait(90)
	_check(forward.dot(-m.camera.global_basis.z) > 0.7, "camera does not flip when fighters cross")
	m.finished.emit(1)
	await _wait(3)
	_check(_has_label("PLAYER 2 WINS"), "hotseat names the winner")
	await _press("Rematch")
	_check(_main._match.config.hotseat, "rematch stays hotseat")
	_check(_main._match.hitboxes.visible, "hitbox view survives a rematch")
	await _buttons_for(KEY_QUOTELEFT)
	_check(not _main._match.hitboxes.visible, "backquote hides them again")
	var esc := InputEventAction.new()
	esc.action = &"ui_cancel"
	esc.pressed = true
	_main._unhandled_input(esc)
	await _wait(3)
	await _press("Quit to menu")
	await _press("Versus")
	await _press("FIGHT")
	m = _main._match
	_check(not m.config.get("hotseat", false) and not m.camera.side_view, "versus returns to the AI view")
	await _wait(Sim.INTRO_TICKS + 90)
	_check(m.state.fighters[1].pos_x != Sim.START_X or m.state.fighters[1].pos_z != 0, "the AI drives P2 again")
	esc.pressed = true
	_main._unhandled_input(esc)
	await _wait(3)
	await _press("Quit to menu")


func _has_button(text: String) -> bool:
	return _main.find_children("*", "Button", true, false).any(
		func(b: Button) -> bool: return not b.is_queued_for_deletion() and b.text.contains(text))


func _has_label(text: String) -> bool:
	return _main.find_children("*", "Label", true, false).any(
		func(l: Label) -> bool: return not l.is_queued_for_deletion() and l.text == text)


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
	_check(m.config.chars == [1, 2] and not m.config.demo, "versus starts as Mei")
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
	await _press("Controls")
	_check(_has_label("CONTROLS"), "controls page opens from pause")
	await _press("Back")
	await _press("Resume")
	await _wait(10)
	_check(m.state.tick > tick, "resume continues")
	m.finished.emit(1)
	await _wait(3)
	await _shot("lose")
	await _press("Main menu")

	await _press("Training")
	await _press("START")
	m = _main._match
	_check(m.config.get("training", false) and m.state.phase == GameState.Phase.FIGHT, "training starts fighting at once")
	_check(m.ai[1] is DummyController, "training rival is the dummy")
	await _wait(30)
	await _shot("training")
	_main._unhandled_input(esc)
	await _wait(3)
	await _press("Dummy: Stand")
	_check((m.ai[1] as DummyController).mode == DummyController.Mode.BLOCK, "pause cycles the dummy")
	m.state.fighters[0].pos_x = 0
	await _press("Reset positions")
	_check(m.state.fighters[0].pos_x == -Sim.START_X and not get_root().get_tree().paused, "reset puts fighters back")
	_main._unhandled_input(esc)
	await _wait(3)
	await _press("Quit to menu")

	await _press("Tournament Run")
	await _press("ENTER THE TOURNAMENT")
	await _shot("starter")
	await _press("Ember Palm over R") ## Mei has no ki attack, so she picks a starter first
	_check(_main._run.my_moves()[1] == "pool_palm" and not _main._run.needs_starter(), "starter over R")
	await _shot("prefight")
	await _press("Move lists")
	await _shot("moves")
	await _press("Back")
	for fight in 5:
		if fight == 4:
			await _shot("final")
		await _press("FIGHT")
		await _wait(5)
		_check(not _main._match.config.demo, "run fight %d starts" % fight)
		if fight == 2: ## Quarterfinal: pause shows your Flash and the rival's new technique as learned
			_main._unhandled_input(esc)
			await _wait(3)
			var tagged := _main.find_children("*", "Label", true, false).filter(func(l: Label) -> bool:
				return not l.is_queued_for_deletion() and l.text.contains("(learned)"))
			_check(tagged.size() == 2, "pause tags both learned techniques (%d)" % tagged.size())
			await _press("Resume")
		_main._match.finished.emit(0)
		await _wait(3)
		if fight == 0:
			await _shot("guess")
		await _press("Balanced")
		await _press("Continue")
		if fight < 4:
			if fight == 0:
				await _shot("prep")
				_main._run.learnable.append("pool_flash") ## as if the rival used it twice
			await _press("Rest")
		var picks: int = _main._run.picks_left
		while fight < 4 and picks > 0:
			if fight == 0:
				await _shot("upgrade")
				await _press("Learn: Flash")
				await _shot("learn")
				_check(not _has_button("Replace R"), "the only ki attack cannot be replaced")
				await _press("Replace Q")
				_check(_main._run.my_moves()[0] == "pool_flash", "learned Flash over Q")
				picks -= 1
				continue
			var offers: Array = _main.find_children("*", "Button", true, false).filter(
				func(b: Button) -> bool: return not b.is_queued_for_deletion() and b.text.contains("\n"))
			_check(offers.size() >= 3, "three scrolls offered")
			offers[offers.size() - 3].pressed.emit()
			await _wait(3)
			picks -= 1
	_check(_main._run.champion() and _main._run.taken.size() == 4, "champion with 4 scrolls and a technique")
	await _shot("champion")
	await _press("Main menu")
	await _hotseat()
	# a full AI-vs-AI match through the view layer, to catch runtime errors in effects
	var demo: Match = _main._match
	for f in demo.state.fighters:
		f.ki = 500
	Engine.time_scale = 1.0
	await _wait(5000 if _shots == "" else 60)
	print("Flow: %s" % ("passed" if _failed == 0 else "%d failures" % _failed))
	quit(1 if _failed > 0 else 0)
