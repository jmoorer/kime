# godot --headless --path . --script res://tests/test_runner.gd
extends SceneTree

const A := FighterState.Action
const I := preload("res://sim/input_frame.gd")

var passed := 0
var failed := 0
var _events: Array[StringName] = []


func _initialize() -> void:
	for m in get_method_list():
		var t: String = m.name
		if t.begins_with("test_") and call(t) != true:
			failed += 1
			push_error("FAIL %s: did not finish (runtime error?)" % t)
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func assert_eq(actual, expected, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		push_error("FAIL %s: expected %s, got %s" % [label, expected, actual])


## A match already past the intro, fighters `gap` mm apart.
func _fight(gap: int = 1300, chars: Array = [0, 1]) -> GameState:
	var s := GameState.create(1, chars)
	s.phase = GameState.Phase.FIGHT
	s.fighters[0].pos_x = -gap / 2
	s.fighters[1].pos_x = gap / 2
	_events.clear()
	return s


## Holds the given buttons for `ticks` ticks.
func _go(s: GameState, a: int, b: int = 0, ticks: int = 1) -> GameState:
	for i in ticks:
		var f: Array[InputFrame] = [I.new(a), I.new(b)]
		s = Sim.step(s, f)
		for e in s.events:
			_events.append(e.type)
	return s


## Seeded pseudo-random input stream so replays are reproducible.
func _make_inputs(seed: int, ticks: int) -> Array:
	var out := []
	var r := seed
	var pair := [0, 0]
	for i in ticks:
		if i % 4 == 0:
			for k in 2:
				r = SimRng.next(r)
				pair[k] = r & 0x1FFF & (r >> 13)
		out.append(pair.duplicate())
	return out


func _run(s: GameState, inputs: Array, from: int, to: int) -> GameState:
	for i in range(from, to):
		s = _go(s, inputs[i][0], inputs[i][1])
	return s


func test_serialize_roundtrip() -> bool:
	var s := GameState.create(7)
	s.fighters[0].pos_x = -1234
	s.fighters[1].health = 555
	var copy := GameState.deserialize(s.serialize())
	assert_eq(copy.hash_hex(), s.hash_hex(), "roundtrip hash")
	assert_eq(copy.fighters[1].health, 555, "roundtrip field")
	return true


func test_rng_deterministic() -> bool:
	var a := 42
	var b := 42
	for i in 1000:
		a = SimRng.next(a)
		b = SimRng.next(b)
	assert_eq(a, b, "rng same seed")
	assert_eq(a >= 0 and a <= SimRng.MASK, true, "rng in 32-bit range")
	return true


func test_replay_hash_10000_ticks() -> bool:
	var inputs := _make_inputs(99, 10000)
	var h1 := _run(GameState.create(1), inputs, 0, 10000).hash_hex()
	var h2 := _run(GameState.create(1), inputs, 0, 10000).hash_hex()
	assert_eq(h1, h2, "replay hash after 10000 ticks")
	# Save mid-match, load, and continue: must match an uninterrupted run.
	var s := _run(GameState.create(1), inputs, 0, 5000)
	s = GameState.deserialize(s.serialize())
	assert_eq(_run(s, inputs, 5000, 10000).hash_hex(), h1, "save/load mid-replay hash")
	assert_eq(_events.has(&"hit"), true, "random replay actually lands hits")
	return true


func test_jump_lands() -> bool:
	var s := _go(_fight(4000), I.JUMP)
	s = _go(s, 0, 0, 5)
	assert_eq(s.fighters[0].pos_y > 0, true, "jump leaves ground")
	s = _go(s, 0, 0, 200)
	assert_eq(s.fighters[0].pos_y, 0, "jump lands")
	return true


func test_light_string_hits() -> bool:
	var s := _fight()
	for i in 3:
		s = _go(s, I.LIGHT)
		s = _go(s, 0, 0, 11)
	s = _go(s, 0, 0, 30)
	assert_eq(_events.count(&"hit"), 3, "three lights connect")
	assert_eq(s.fighters[1].health, 910, "light string damage")
	assert_eq(s.fighters[0].ki, 24, "ki from lights")
	return true


func test_block_negates() -> bool:
	var s := _fight()
	s = _go(s, 0, I.BLOCK, 5)
	s = _go(s, I.HEAVY, I.BLOCK)
	s = _go(s, 0, I.BLOCK, 40)
	assert_eq(_events.has(&"block"), true, "blocked")
	assert_eq(s.fighters[1].health, 1000, "no chip from normals")
	return true


func test_throw_beats_block_and_can_be_teched() -> bool:
	var s := _fight()
	s = _go(s, 0, I.BLOCK, 5)
	s = _go(s, I.THROW, I.BLOCK)
	s = _go(s, 0, I.BLOCK, 90)
	assert_eq(s.fighters[1].health, 880, "throw damage through block")
	s = _fight()
	s = _go(s, I.THROW)
	s = _go(s, 0, 0, 7)
	s = _go(s, 0, I.THROW)
	s = _go(s, 0, 0, 90)
	assert_eq(s.fighters[1].health, 1000, "teched throw")
	assert_eq(_events.has(&"throw_tech"), true, "tech event")
	return true


func test_perfect_dodge() -> bool:
	var s := _fight()
	s = _go(s, I.HEAVY)
	s = _go(s, 0, 0, 9)
	s = _go(s, 0, I.BLOCK | I.LEFT)
	s = _go(s, 0, I.BLOCK, 40)
	assert_eq(_events.has(&"perfect"), true, "perfect dodge")
	assert_eq(s.fighters[1].health, 1000, "dodge avoids damage")
	assert_eq(s.fighters[1].ki, 50, "perfect dodge ki")
	return true


func test_launcher_air_combo_and_spike() -> bool:
	var s := _fight()
	s = _go(s, I.BACK | I.HEAVY)
	s = _go(s, I.JUMP, 0, 28)
	assert_eq(s.fighters[1].action, A.LAUNCHED, "launched")
	assert_eq(s.fighters[0].pos_y > 500, true, "attacker follows up")
	s = _go(s, I.LIGHT)
	s = _go(s, 0, 0, 14)
	s = _go(s, I.LIGHT)
	s = _go(s, 0, 0, 14)
	s = _go(s, I.BACK | I.HEAVY)
	s = _go(s, I.BACK, 0, 40)
	assert_eq(_events.count(&"hit") >= 4, true, "air combo lands %d" % _events.count(&"hit"))
	assert_eq(_events.has(&"bounce"), true, "spike ground bounce")
	return true


func test_combo_scaling_and_juggle_limit() -> bool:
	var s := _fight()
	s.fighters[1].combo_hits = 5
	s = _go(s, I.LIGHT)
	s = _go(s, 0, 0, 20)
	assert_eq(s.fighters[1].health, 1000 - 30 * 72 / 100, "6th hit scales to 72%")
	s = _fight()
	s.fighters[1].action = A.LAUNCHED
	s.fighters[1].juggle = Sim.JUGGLE_LIMIT
	s.fighters[1].pos_y = 300
	s = _go(s, I.LIGHT)
	s = _go(s, 0, 0, 10)
	assert_eq(s.fighters[1].health, 1000, "juggle limit drops the victim")
	return true


func test_charge_ki() -> bool:
	var s := _go(_fight(4000), I.CHARGE, 0, 91)
	assert_eq(s.fighters[0].ki, 100, "one segment per 90 ticks")
	return true


func test_walk_and_orbit() -> bool:
	var s := _go(_fight(4000), I.RIGHT, 0, 40)
	var d := Sim._dist(s.fighters[0], s.fighters[1])
	assert_eq(absi(d - 4000) < 60, true, "strafe keeps range (%d)" % d)
	assert_eq(s.fighters[0].pos_z != 0, true, "strafe moves on z")
	s = _go(_fight(4000), I.LEFT, 0, 1)
	s = _go(s, 0)
	s = _go(s, I.LEFT)
	assert_eq(s.fighters[0].action, A.DASH, "double tap dashes")
	return true


func test_every_tech_and_super() -> bool:
	for c in 2:
		for buttons: int in [I.TECH_1, I.TECH_2, I.TECH_3, I.TECH_1 | I.TECH_2]:
			var gap := 1300 if buttons == I.TECH_3 else 2200
			var s := _fight(gap, [c, c])
			s.fighters[0].ki = 300
			s = _go(s, buttons)
			s = _go(s, 0, 0, 200)
			var label := "fighter %d buttons %d" % [c, buttons]
			assert_eq(s.fighters[0].ki < 300, true, label + " spends ki")
			assert_eq(s.fighters[0].action, A.IDLE, label + " recovers")
			if buttons != I.TECH_1:
				assert_eq(s.fighters[1].health < 1000, true, label + " damages")
			if buttons == I.TECH_1 | I.TECH_2:
				assert_eq(1000 - s.fighters[1].health > 300, true, label + " super hurts: %d" % s.fighters[1].health)
	return true


func test_super_blockable() -> bool:
	var s := _fight(2200)
	s.fighters[0].ki = 300
	s = _go(s, 0, I.BLOCK, 5)
	s = _go(s, I.TECH_1 | I.TECH_2, I.BLOCK)
	s = _go(s, 0, I.BLOCK, 220)
	assert_eq(s.fighters[1].health > 900, true, "blocked super only chips: %d" % s.fighters[1].health)
	return true


func test_ring_out_and_match_flow() -> bool:
	var s := _fight()
	s.fighters[0].pos_x = Sim.RING_HALF - 1500
	s.fighters[1].pos_x = Sim.RING_HALF - 200
	s = _go(s, I.FORWARD | I.HEAVY)
	s = _go(s, I.FORWARD, 0, 90)
	assert_eq(s.round_reason, 1, "ring out")
	assert_eq(s.fighters[0].rounds_won, 1, "round to attacker")
	s = _go(s, 0, 0, Sim.ROUND_END_TICKS)
	assert_eq(s.round_num, 2, "next round")
	s = _go(s, 0, 0, Sim.INTRO_TICKS + 1)
	s.fighters[1].health = 0
	s = _go(s, 0, 0, Sim.ROUND_END_TICKS + 40)
	assert_eq(s.match_winner, 0, "best of 3")
	return true


func test_walking_stays_in_ring_and_timer() -> bool:
	var s := _fight(4000)
	s = _go(s, I.BACK, 0, 200)
	assert_eq(s.fighters[0].pos_x, -Sim.RING_HALF, "cannot walk off")
	s.timer = 1
	s.fighters[0].health = 400
	s = _go(s, 0)
	assert_eq(s.round_winner, 1, "timer: higher health wins")
	return true


func test_modifiers_apply() -> bool:
	var m := FighterModifiers.new()
	m.start_round_ki = 100
	m.heavy_damage_pct = 200
	var s := GameState.create(1, [0, 1], [m, FighterModifiers.new()])
	assert_eq(s.fighters[0].ki, 100, "start ki")
	s.phase = GameState.Phase.FIGHT
	s.fighters[0].pos_x = -650
	s.fighters[1].pos_x = 650
	s = _go(s, I.HEAVY)
	s = _go(s, 0, 0, 30)
	assert_eq(s.fighters[1].health, 860, "heavy damage modifier survives duplication")
	return true


func _ai_match(da: int, db: int, seed: int) -> GameState:
	var s := GameState.create(seed, [seed % 2, (seed / 2) % 2])
	var ais := [AIController.new(), AIController.new()]
	for k in 2:
		ais[k].fighter_index = k
		ais[k].difficulty = [da, db][k]
		ais[k].rng = seed * 31 + k + 1
	for t in 60 * 400:
		var f: Array[InputFrame] = [ais[0].decide(s), ais[1].decide(s)]
		s = Sim.step(s, f)
		for e in s.events:
			_events.append(e.type)
		if s.phase == GameState.Phase.MATCH_END:
			break
	return s


func test_ai_finishes_matches_and_difficulty_matters() -> bool:
	_events.clear()
	var hard_wins := 0
	var finished := 0
	for k in 8:
		var hard_side := k % 2
		var s := _ai_match(2 if hard_side == 0 else 0, 2 if hard_side == 1 else 0, k + 1)
		if s.match_winner >= 0:
			finished += 1
		if s.match_winner == hard_side:
			hard_wins += 1
		print("ai match %d: winner %d (hard %d) rounds %d ticks %d" % [k, s.match_winner, hard_side, s.round_num, s.tick])
	assert_eq(finished, 8, "every AI match ends")
	assert_eq(hard_wins >= 6, true, "hard beats easy (%d/8)" % hard_wins)
	for kind in [&"hit", &"block", &"perfect", &"grab", &"super", &"burst", &"teleport", &"bounce"]:
		print("  %s x%d" % [kind, _events.count(kind)])
	return true


func test_run_bracket() -> bool:
	var run := Tournament.new(0, 1234)
	var again := Tournament.new(0, 1234)
	assert_eq(run.offers(), again.offers(), "offers are seeded")
	assert_eq(run.opponent_taken.size(), 0, "first opponent has no upgrades")
	for k in 4:
		assert_eq(run.finish_fight(true), true, "advances")
	assert_eq(run.picks_left, 2, "two picks before the final")
	assert_eq(run.opponent_taken.size(), 3, "final opponent upgrades")
	assert_eq(Upgrades.build([0, 0]).heavy_damage_pct, 140, "upgrades stack")
	return true


func test_ring_out_victim_lands_and_stops() -> bool:
	var s := _fight()
	var f := s.fighters[1]
	f.pos_x = Sim.RING_HALF + 100
	f.pos_y = 300
	f.vel_x = 120
	f.action = A.LAUNCHED
	s = _go(s, 0, 0, 90)
	assert_eq(s.fighters[1].action, A.KO, "ring-out victim lands")
	assert_eq(s.fighters[1].vel_x, 0, "ring-out victim stops sliding")
	var x := s.fighters[1].pos_x
	s = _go(s, 0, 0, 60)
	assert_eq(s.fighters[1].pos_x, x, "stays put")
	return true
