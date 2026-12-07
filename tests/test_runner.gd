# godot --headless --path . --script res://tests/test_runner.gd
extends SceneTree

const A := FighterState.Action
const I := preload("res://sim/input_frame.gd")

var passed := 0
var failed := 0
var _events: Array[StringName] = []
var _raw_events: Array[Dictionary] = []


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
	_raw_events.clear()
	return s


## Holds the given buttons for `ticks` ticks.
func _go(s: GameState, a: int, b: int = 0, ticks: int = 1) -> GameState:
	for i in ticks:
		var f: Array[InputFrame] = [I.new(a), I.new(b)]
		s = Sim.step(s, f)
		for e in s.events:
			_events.append(e.type)
			_raw_events.append(e)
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
	assert_eq(s.fighters[0].ki, 30, "Focus from three lights")
	assert_eq(s.fighters[1].ki, 3, "defender Focus from three 30-dmg lights (dmg/20)")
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
	assert_eq(s.fighters[1].ki, 60, "perfect dodge Focus")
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


func test_no_passive_charge() -> bool:
	var s := _go(_fight(4000), I.CHARGE, 0, 120)
	assert_eq(s.fighters[0].ki, 0, "holding charge awards 0 Focus")
	assert_eq(s.fighters[0].action, A.IDLE, "holding charge stays idle")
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
	for c in Moves.TECHS.size():
		for buttons: int in [I.TECH_1, I.TECH_2, I.TECH_3, I.TECH_1 | I.TECH_2]:
			var close: bool = buttons == I.TECH_3 or Moves.TECHS[c][1] == "gr_kiai"
			var gap := 1300 if close else 2200
			var s := _fight(gap, [c, c])
			s.fighters[0].ki = FighterState.MAX_KI
			s = _go(s, buttons)
			s = _go(s, 0, 0, 200)
			var label := "fighter %d buttons %d" % [c, buttons]
			assert_eq(s.fighters[0].ki < FighterState.MAX_KI, true, label + " spends ki")
			assert_eq(s.fighters[0].action, A.IDLE, label + " recovers")
			if buttons != I.TECH_1:
				assert_eq(s.fighters[1].health < Sim.max_health(s, 1), true, label + " damages")
			if buttons == I.TECH_1 | I.TECH_2:
				assert_eq(Sim.max_health(s, 1) - s.fighters[1].health > 300, true, label + " super hurts: %d" % s.fighters[1].health)
	return true


func test_counter_stance_and_armor() -> bool:
	# Sora parries a heavy and answers from behind
	var s := _fight(1300, [0, 3])
	s.fighters[1].ki = 100
	s = _go(s, 0, I.TECH_1, 1)
	s = _go(s, I.HEAVY, 0, 1)
	s = _go(s, 0, 0, 60)
	assert_eq(s.fighters[1].health, Sim.max_health(s, 1), "parry takes no damage")
	assert_eq(s.fighters[0].health < 1000, true, "parry answers: %d" % s.fighters[0].health)
	# Goro's Iron Body keeps going through a light
	s = _fight(2000, [2, 0])
	s.fighters[0].ki = 100
	s = _go(s, I.TECH_1, 0, 1)
	s = _go(s, 0, 0, 8)
	s = _go(s, 0, I.LIGHT, 1)
	s = _go(s, 0, 0, 40)
	assert_eq(s.fighters[0].health < Sim.max_health(s, 0) and s.fighters[1].health < 1000, true,
		"armor trades: %d %d" % [s.fighters[0].health, s.fighters[1].health])
	return true


func test_learned_techniques_and_ki_tricks() -> bool:
	# a learned technique replaces the kit's Q
	var m := FighterModifiers.new()
	m.techs = ["pool_shot", "", ""]
	var s := GameState.create(1, [1, 0], [m, FighterModifiers.new()])
	assert_eq(Sim.techs_of(s, 0), ["pool_shot", "mei_rush", "mei_dive", "mei_super"], "loadout swaps Q")
	s.phase = GameState.Phase.FIGHT
	s.fighters[0].pos_x = -1500
	s.fighters[1].pos_x = 1500
	s.fighters[0].ki = 100
	s = _go(s, I.TECH_1)
	s = _go(s, 0, 0, 60)
	assert_eq(s.fighters[1].health < 1000, true, "learned shot hits: %d" % s.fighters[1].health)
	# two shots that meet cancel out when one of them clashes
	s = _fight(4000, [0, 0])
	var shooter := FighterModifiers.new()
	shooter.techs = ["pool_shot", "", ""]
	s.mods = [shooter, FighterModifiers.new()]
	s.fighters[0].ki = 100
	s.fighters[1].ki = 200
	s = _go(s, 0, I.TECH_2)
	s = _go(s, 0, 0, 14)
	s = _go(s, I.TECH_1)
	s = _go(s, 0, 0, 80)
	assert_eq(_events.has(&"shot_cleared"), true, "shots clash")
	assert_eq(s.fighters[0].health == 1000 and s.fighters[1].health == 1000, true, "nobody hit after the clash")
	# Sora's stance sends a shot back
	s = _fight(3000, [0, 3])
	s.fighters[0].ki = 200
	s.fighters[1].ki = 100
	s = _go(s, I.TECH_2)
	s = _go(s, 0, 0, 8)
	s = _go(s, 0, I.TECH_1)
	s = _go(s, 0, 0, 90)
	assert_eq(_events.has(&"parry"), true, "stance catches the shot")
	assert_eq(s.fighters[1].health, Sim.max_health(s, 1), "reflector unhurt")
	assert_eq(s.fighters[0].health < 1000, true, "shooter eats own shot: %d" % s.fighters[0].health)
	# Flash ignores block
	m = FighterModifiers.new()
	m.techs = ["pool_flash", "", ""]
	s = _fight(1300, [0, 1])
	s.mods = [m, FighterModifiers.new()]
	s.fighters[0].ki = 100
	s = _go(s, I.TECH_1, I.BLOCK)
	s = _go(s, 0, I.BLOCK, 20)
	assert_eq(s.fighters[1].action, A.HITSTUN, "flash goes through block")
	# Palm Burst off the ring kicks Ren back up
	s = _fight(1300, [0, 1])
	s.fighters[0].pos_x = -Sim.RING_HALF - 600
	s.fighters[0].pos_y = 1500
	s.fighters[0].ki = 200
	s.fighters[0].action = A.AIR
	s = _go(s, I.TECH_2)
	assert_eq(_events.has(&"recoil") and s.fighters[0].vel_y > 0 and s.fighters[0].vel_x > 0, true,
		"recoil pushes up and in")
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


func test_training_never_ends_and_refills() -> bool:
	var s := GameState.create(1, [0, 1], [], true)
	assert_eq(s.phase, GameState.Phase.FIGHT, "training skips the intro")
	s.fighters[0].ki = 0
	s = _go(s, 0, 0, Sim.ROUND_TIME + 10)
	assert_eq(s.phase, GameState.Phase.FIGHT, "no timer in training")
	assert_eq(s.fighters[0].ki, FighterState.MAX_KI, "Ki refills")
	assert_eq(s.duplicate_state().training, true, "flag survives a step")
	s.fighters[0].pos_x = -650
	s.fighters[1].pos_x = 650
	s = _go(s, I.LIGHT, 0, 4)
	s = _go(s, 0, 0, 6)
	assert_eq(s.fighters[1].health < FighterState.MAX_HEALTH, true, "damage shows during the combo")
	s = _go(s, 0, 0, 60)
	assert_eq(s.fighters[1].health, FighterState.MAX_HEALTH, "health refills after the combo")
	s.fighters[1].health = 1
	s.fighters[1].combo_hits = 1
	s.fighters[0].pos_x = -650
	s.fighters[1].pos_x = 650
	_events.clear()
	s = _go(s, I.LIGHT, 0, 12)
	assert_eq(_events.has(&"training_reset"), true, "a KO resets")
	assert_eq([s.fighters[0].pos_x, s.fighters[1].pos_x, s.phase], [-Sim.START_X, Sim.START_X, GameState.Phase.FIGHT], "back on the marks, still fighting")
	s.fighters[0].pos_x = Sim.RING_HALF - 1500
	s.fighters[1].pos_x = Sim.RING_HALF - 200
	_events.clear()
	s = _go(s, I.FORWARD | I.HEAVY)
	s = _go(s, I.FORWARD, 0, 90)
	assert_eq(_events.has(&"hit"), true, "ring-out blow lands")
	assert_eq([s.fighters[1].pos_x <= Sim.RING_HALF, s.fighters[1].pos_y >= 0, _events.has(&"training_reset")],
		[true, true, false], "no ring-out: the edge is a wall")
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
	var s := GameState.create(seed, [seed % 4, (seed / 2) % 4])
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
			_raw_events.append(e)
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
	assert_eq(run.stages.map(func(a: Array) -> int: return a.size()), [8, 4, 2], "bracket narrows")
	assert_eq(run.opponent == run.field[run.stages[2][1]], true, "final rival survived the other half")
	assert_eq(again.qualifiers[0].name, run.qualifiers[0].name, "contestants are seeded")
	var hurt := Tournament.new(0, 99)
	hurt.finish_fight(true, 400)
	assert_eq(hurt.wounds, 300, "half the lost health stays as wounds")
	assert_eq(hurt.match_config().mods[0].max_health_bonus, -300, "wounds lower max health")
	hurt.prep("Rest")
	assert_eq(hurt.wounds, 75, "rest heals most wounds")
	var picks := hurt.picks_left
	hurt.prep("Train")
	assert_eq(hurt.picks_left, picks + 1, "train adds a pick")
	hurt.prep("Scout")
	assert_eq(hurt.scouted, true, "scout")
	hurt.finish_fight(true, 925)
	assert_eq(hurt.scouted, false, "scouting lasts one fight")
	var learner := Tournament.new(1, 55)
	learner.watch({"pool_flash": 1, "pool_shot": 2, "mei_rush": 5})
	assert_eq(learner.learnable, ["pool_shot"] as Array[String], "learn what you saw twice, not your own moves")
	assert_eq(learner.technique_offer(), "pool_shot", "offered")
	learner.learn("pool_shot", 2)
	assert_eq(learner.my_moves(), ["mei_flicker", "mei_rush", "pool_shot", "mei_super"], "replaces F")
	assert_eq(learner.match_config().mods[0].techs, ["", "", "pool_shot"], "loadout reaches the match")
	assert_eq(learner.technique_offer(), "", "nothing left to learn")
	assert_eq(learner.opponent.tags.count("signature"), 1, "rivals carry one signature technique")
	var config := run.match_config()
	assert_eq(config.personality[1], run.opponent.personality, "rival personality reaches the match")
	assert_eq(Upgrades.build([0, 0]).heavy_damage_pct, 140, "upgrades stack")
	return true


func test_run_ki_attack_rules() -> bool:
	for move: String in ["ren_burst", "gr_kiai", "pool_shot", "pool_palm"]:
		assert_eq(Tournament.is_ki(move), true, move + " is a ki attack")
	assert_eq(Tournament.is_ki("pool_flash"), false, "flash is not a ki attack")
	for move: String in Tournament.STARTERS + Tournament.POOL:
		assert_eq(Match.MOVE_INFO.has(move) and AnimMap.MOVES.has(move), true, move + " has a name and a clip")
	# Ember Palm lands at close range
	var m := FighterModifiers.new()
	m.techs = ["", "pool_palm", ""]
	var s := _fight(1300, [1, 0])
	s.mods = [m, FighterModifiers.new()]
	s.fighters[0].ki = 100
	s = _go(s, I.TECH_2)
	s = _go(s, 0, 0, 40)
	assert_eq(s.fighters[1].health < 1000 and s.fighters[0].ki < 100, true, "ember palm hits: %d" % s.fighters[1].health)
	# the player: Ren and Goro already have one, Mei and Sora pick a starter
	assert_eq([0, 1, 2, 3].map(func(k: int) -> bool: return Tournament.new(k, 7).needs_starter()),
		[false, true, false, true], "who needs a starter")
	var mei := Tournament.new(1, 7)
	mei.pick_starter("pool_palm", 1)
	assert_eq(mei.needs_starter(), false, "starter picked")
	assert_eq(mei.match_config().mods[0].techs, ["", "pool_palm", ""], "starter reaches the match")
	assert_eq(mei.learn("pool_flash", 1), false, "only ki slot refuses a non-ki move")
	assert_eq(mei.my_moves()[1], "pool_palm", "refused learn changes nothing")
	assert_eq(mei.learn("pool_flash", 0), true, "other slots take it")
	assert_eq(mei.learn("pool_shot", 1), true, "only ki slot takes another ki attack")
	assert_eq(mei.tags, ["learned", "learned", ""], "tags follow the slots")
	assert_eq(Tournament.new(0, 7).learn("pool_bait", 1), false, "Ren keeps Palm Burst")
	# rivals: always a ki attack, one signature, and one learned technique from the Quarterfinal on
	var bad: Array[String] = []
	for seed in 40:
		var run := Tournament.new(seed % 4, seed + 1)
		for c: Dictionary in run.qualifiers + run.field.slice(1):
			if Tournament.ki_slots(Tournament.loadout(c.kit, c.techs)).is_empty():
				bad.append("%d %s no ki attack" % [seed, c.name])
			if c.tags.count("signature") != 1 or c.tags.has("learned"):
				bad.append("%d %s tags %s" % [seed, c.name, c.tags])
		for fight in 5:
			var c := run.opponent
			var moves := Tournament.loadout(c.kit, c.techs)
			if c.tags.count("learned") != (1 if fight >= Tournament.RIVAL_LEARNS_FROM else 0):
				bad.append("%d fight %d learned %s" % [seed, fight, c.tags])
			if Tournament.ki_slots(moves).is_empty() or moves.count(moves[c.tags.find("learned")]) > 1:
				bad.append("%d fight %d loadout %s" % [seed, fight, moves])
			for k in 3: ## learning never replaced a ki attack of the kit
				if Tournament.is_ki(Moves.TECHS[c.kit][k]) and moves[k] != Moves.TECHS[c.kit][k]:
					bad.append("%d fight %d lost %s" % [seed, fight, Moves.TECHS[c.kit][k]])
			if fight < 4:
				run.finish_fight(true)
		assert_eq(run.match_config().mods[1].techs, run.opponent.techs, "rival loadout reaches the match")
	assert_eq(bad, [] as Array[String], "rival ki rules")
	return true


## Ember Palm reaches about 1.6 m: the AI must not fire it from zoning range.
func test_ai_palm_only_up_close() -> bool:
	var palm := FighterModifiers.new()
	palm.techs = ["", "pool_palm", ""]
	var uses := 0
	var far := 0
	for k in 4:
		var s := GameState.create(k + 3, [k % 4, [1, 3][k % 2]], [FighterModifiers.new(), palm])
		var ais := [AIController.new(), AIController.new()]
		for i in 2:
			ais[i].fighter_index = i
			ais[i].difficulty = AIController.Difficulty.NORMAL
			ais[i].rng = k * 17 + i + 5
			ais[i].personality = 3 if i == 1 else 0 ## evasive zones the most
		assert_eq(ais[0]._close_ki_key(s), 0, "kit moves never count as a learned palm")
		var last := -1
		for t in 60 * 90:
			var f: Array[InputFrame] = [ais[0].decide(s), ais[1].decide(s)]
			s = Sim.step(s, f)
			var me := s.fighters[1]
			if me.action == A.ATTACK and me.move_id == Moves.id_of("pool_palm") and last != me.move_id:
				uses += 1
				if Sim._dist(me, s.fighters[0]) > AIController.CLOSE_KI_RANGE + 200:
					far += 1
			last = me.move_id if me.action == A.ATTACK else -1
			if s.phase == GameState.Phase.MATCH_END:
				break
	print("  ember palm: %d uses, %d from afar" % [uses, far])
	assert_eq(uses > 0, true, "the AI uses Ember Palm")
	assert_eq(far, 0, "never from afar")
	return true


func test_focus_bar_three_to_five() -> bool:
	assert_eq(FighterState.MAX_KI, 300, "base Focus cap is 3 pips (300)")
	for c in Moves.TECHS.size():
		var super_id := Moves.id_of(Moves.TECHS[c][3])
		assert_eq(Moves.get_move(super_id).cost, 300, "kit %d super costs 300" % c)
	var super_id := Moves.id_of("ren_super")
	for ki in [200, 300]:
		var s := _fight(2200)
		s.fighters[0].ki = ki
		s = _go(s, I.TECH_1 | I.TECH_2)
		assert_eq(s.fighters[0].move_id == super_id, ki >= 300, "super at %d Focus" % ki)
		if ki >= 300:
			assert_eq(s.fighters[0].ki, 0, "a super spends all 3 pips")
	var id := Upgrades.LIST.map(func(u: Dictionary) -> String: return u.name).find("Deep Well")
	var well := Upgrades.build([id, id])
	assert_eq(well.max_ki_bonus, 200, "two Deep Wells")
	assert_eq(Upgrades.MAX_STACKS, 2, "so the bar tops out at 5 pips")
	var s := _fight(1300)
	s.mods = [well, FighterModifiers.new()]
	assert_eq([Sim.max_ki(s, 0), Sim.max_ki(s, 1)], [500, 300], "Deep Well raises only its owner's cap")
	# Gain Focus past 300 via clean heavy hits: owner caps at 500, rival's damage-taken caps at 300.
	s.fighters[0].ki = 490
	s.fighters[1].ki = 299
	s = _go(s, I.HEAVY)
	s = _go(s, 0, 0, 30)
	assert_eq([s.fighters[0].ki, s.fighters[1].ki], [500, 300], "Focus gain clamps at 500 vs 300")
	return true


## Between 2 segments and the super's cost the AI may save: techniques and Kime Prime are held back, the super is not.
func test_ai_saves_for_super() -> bool:
	var s := _fight(2200)
	var ai := AIController.new()
	ai.fighter_index = 0
	ai._saving = true
	assert_eq(ai._out(s, I.TECH_2, 2200).buttons, 0, "saving drops a technique press")
	assert_eq(ai._out(s, I.CHARGE, 1300).buttons, 0, "saving drops Kime Prime press")
	assert_eq(ai._out(s, I.TECH_1 | I.TECH_2, 2200).buttons, I.TECH_1 | I.TECH_2, "but not the super")
	ai._saving = false
	ai._last_out = 0
	assert_eq(ai._out(s, I.TECH_2, 2200).buttons, I.TECH_2, "not saving: technique fires")
	ai._last_out = 0
	assert_eq(ai._out(s, I.CHARGE, 1300).buttons, I.CHARGE, "not saving: Kime Prime fires")
	# the roll happens once on reaching 2 segments and ends at the super's cost (300)
	s.fighters[0].ki = 250
	ai._save_rolled = false
	ai.decide(s)
	assert_eq(ai._save_rolled, true, "rolled at 2 segments")
	s.fighters[0].ki = 300
	ai.decide(s)
	assert_eq(ai._saving or ai._save_rolled, false, "done saving at 3")
	return true


func test_weighted_gi() -> bool:
	var id := Upgrades.LIST.map(func(u: Dictionary) -> String: return u.name).find("Weighted Gi")
	assert_eq(Upgrades.LIST[id].rare, true, "weighted gi is rare")
	var gi := Upgrades.build([id])
	var s := _fight(1300)
	s.mods = [gi, FighterModifiers.new()]
	s = _go(s, I.HEAVY)
	s = _go(s, 0, 0, 30)
	var s_base := _fight(1300)
	s_base = _go(s_base, I.HEAVY)
	s_base = _go(s_base, 0, 0, 30)
	assert_eq([s.fighters[0].ki, s_base.fighters[0].ki], [30, 20], "round 1: Focus 50% faster")
	var walk := func(mods: FighterModifiers, round_num: int) -> int:
		var w := _fight(6000)
		w.mods = [mods, FighterModifiers.new()]
		w.round_num = round_num
		var x := w.fighters[0].pos_x
		w = _go(w, I.FORWARD, 0, 30)
		return w.fighters[0].pos_x - x
	var base: int = walk.call(FighterModifiers.new(), 1)
	var heavy: int = walk.call(gi, 1)
	var light: int = walk.call(gi, 2)
	assert_eq(heavy * 100 / base, 79, "round 1 walk about 20%% slower (%d of %d)" % [heavy, base])
	assert_eq(light * 100 / base, 114, "round 2 walk about 15%% faster (%d of %d)" % [light, base])
	s = _fight(1300)
	s.mods = [gi, FighterModifiers.new()]
	s.round_num = 2
	s = _go(s, I.HEAVY)
	s = _go(s, 0, 0, 30)
	assert_eq(s.fighters[0].ki, 20, "round 2: Focus back to normal")
	# deterministic with the scroll on
	var runs := []
	for k in 2:
		var r := GameState.create(5, [0, 1], [gi, FighterModifiers.new()])
		r = _run(r, _make_inputs(9, 1200), 0, 1200)
		runs.append(r.serialize())
	assert_eq(runs[0] == runs[1], true, "weighted gi replays the same")
	return true


func test_meditation_scales_combat_focus_gains() -> bool:
	var id := Upgrades.LIST.map(func(u: Dictionary) -> String: return u.name).find("Meditation")
	assert_eq(id >= 0, true, "Meditation scroll exists")
	assert_eq(Upgrades.LIST[id].text, "Focus gains from combat are 50% faster.", "Meditation copy reflects Focus")
	var med := Upgrades.build([id])
	# Heavy hit: base 20 -> Meditation 30
	var s := _fight(1300)
	s.mods = [med, FighterModifiers.new()]
	s = _go(s, I.HEAVY)
	s = _go(s, 0, 0, 30)
	assert_eq(s.fighters[0].ki, 30, "Meditation scales heavy hit Focus gain (+50%)")
	# Just Guard: base 35 -> Meditation 52 (35 * 150 / 100)
	s = _fight(1300)
	s.mods = [FighterModifiers.new(), med]
	s = _go(s, I.HEAVY)
	s = _go(s, 0, 0, 13)
	s = _go(s, 0, I.BLOCK, 2)
	assert_eq(_events.count(&"just_guard"), 1, "Meditation defender just guarded")
	assert_eq(s.fighters[1].ki, 52, "Meditation scales Just Guard Focus gain (35 -> 52)")
	# 2 stacks of Meditation (charge_pct = 200): heavy hit gives 40
	var med2 := Upgrades.build([id, id])
	s = _fight(1300)
	s.mods = [med2, FighterModifiers.new()]
	s = _go(s, I.HEAVY)
	s = _go(s, 0, 0, 30)
	assert_eq(s.fighters[0].ki, 40, "two Meditation stacks double combat Focus gain (20 -> 40)")
	return true


## Each personality must play visibly differently, or the player cannot read it.
func test_personalities_differ() -> bool:
	var rows := []
	for p in AIController.PERSONALITIES.size():
		var counts := {"attack": 0, "block": 0, "dodge": 0, "throw": 0, "dist": 0, "ticks": 0}
		for k in 3:
			var s := GameState.create(k + 7, [k % 2, (k + 1) % 2])
			var ais := [AIController.new(), AIController.new()]
			for i in 2:
				ais[i].fighter_index = i
				ais[i].difficulty = AIController.Difficulty.NORMAL
				ais[i].rng = k * 13 + i + 3
			ais[1].personality = p
			var last := -1
			for t in 60 * 90:
				var f: Array[InputFrame] = [ais[0].decide(s), ais[1].decide(s)]
				s = Sim.step(s, f)
				var me := s.fighters[1]
				if s.phase == GameState.Phase.FIGHT:
					counts.ticks += 1
					counts.dist += Sim._dist(me, s.fighters[0]) / 100
					if me.action != last:
						match me.action:
							FighterState.Action.ATTACK: counts.attack += 1
							FighterState.Action.BLOCK: counts.block += 1
							FighterState.Action.DODGE: counts.dodge += 1
							FighterState.Action.THROWING: counts.throw += 1
				last = me.action
				if s.phase == GameState.Phase.MATCH_END:
					break
		var per_min := func(n: int) -> int: return n * 3600 / maxi(1, counts.ticks)
		rows.append([per_min.call(counts.attack), per_min.call(counts.block), per_min.call(counts.dodge),
			per_min.call(counts.throw), counts.dist / maxi(1, counts.ticks)])
		print("  %-11s attacks/min %3d  blocks/min %3d  dodges/min %3d  throws/min %3d  avg dist %d dm" % (
			[AIController.PERSONALITY_NAMES[p]] + rows[-1]))
	# aggressive attacks most, defensive blocks most, evasive dodges most, opportunist throws most
	assert_eq(rows[1][0] > rows[0][0] and rows[1][0] > rows[2][0], true, "aggressive attacks more")
	assert_eq(rows[2][1] > rows[0][1] and rows[2][1] > rows[1][1], true, "defensive blocks more")
	assert_eq(rows[3][2] > rows[0][2] and rows[3][2] > rows[1][2], true, "evasive dodges more")
	assert_eq(rows[4][3] > rows[0][3] and rows[4][3] > rows[1][3], true, "opportunist throws more")
	return true


func test_boxes_default_expansion() -> bool:
	var bad: Array[String] = []
	var lists := []
	for id in Moves.TABLE.size():
		var m := Moves.get_move(id)
		var boxes: Array = m.get("boxes", [])
		var expected := [[m.reach * 550 / 1000, m.y, m.r], [m.reach, m.y, m.r]]
		# a short or long list silently drops or ignores ticks, authored or not
		if boxes.size() != m.active:
			bad.append(m.name + " box count")
		if not Moves.TABLE[id].has("boxes") and boxes.any(func(b: Array) -> bool: return b != expected):
			bad.append(m.name)
		for list in lists:
			if is_same(list, boxes):
				bad.append(m.name + " shares boxes")
		lists.append(boxes)
	assert_eq(bad, [] as Array[String], "every active tick has the default boxes")
	return true


func test_authored_boxes_drive_hits() -> bool:
	var m := Moves.get_move(Moves.id_of("heavy"))
	var original: Array = m.boxes
	# out of reach on every active tick but the last
	var far := [[-3000, 1250, 100]]
	var near := [[1100, 1250, 320]]
	m.boxes = [far, far, far, near]
	var s := _go(_fight(), I.HEAVY)
	s = _go(s, 0, 0, m.startup + m.active - 1)
	assert_eq(s.fighters[1].health, 1000, "no hit before the authored tick")
	s = _go(s, 0, 0, 1)
	assert_eq(s.fighters[1].health, 930, "hit on the authored tick")
	m.boxes = original
	assert_eq(Sim.attack_spheres(s.fighters[0], m, m.startup - 1).size(), 0, "nothing during startup")
	assert_eq(Sim.attack_spheres(s.fighters[0], m, m.startup + m.active).size(), 0, "nothing in recovery")
	return true


## Modifiers whose `hook` field records the fighter index it fired for.
func _spy(hook: StringName, log: Array) -> Array:
	var mods := []
	for i in 2:
		var m := FighterModifiers.new()
		m.set(hook, func(s: GameState, who: int) -> void:
			log.append(who)
			s.rng_state += 1)
		mods.append(m)
	return mods


func _spied(hook: StringName, log: Array, gap: int = 1300) -> GameState:
	var s := _fight(gap)
	s.mods.assign(_spy(hook, log))
	return s


func test_hooks_are_empty_by_default() -> bool:
	var m := FighterModifiers.new()
	for hook: Callable in [m.on_round_start, m.on_perfect_dodge, m.on_launcher_hit, m.on_ring_out_knockback]:
		assert_eq(hook.is_valid(), false, "hook starts empty")
	return true


func test_hook_round_start() -> bool:
	var log := []
	var s := GameState.create(1, [0, 1], _spy(&"on_round_start", log))
	s = _go(s, 0, 0, Sim.INTRO_TICKS - 1)
	assert_eq(log, [], "not during the intro")
	s = _go(s, 0, 0, 10)
	assert_eq(log, [0, 1], "once per fighter when round 1 begins")
	assert_eq(s.rng_state, 3, "the hook's state write survives later ticks")
	s.fighters[1].health = 0
	s = _go(s, 0, 0, Sim.ROUND_END_TICKS + Sim.INTRO_TICKS + 40)
	assert_eq(log, [0, 1, 0, 1], "fires again in round 2")
	return true


func test_hook_perfect_dodge() -> bool:
	var log := []
	var s := _spied(&"on_perfect_dodge", log)
	s = _go(s, I.HEAVY)
	s = _go(s, 0, 0, 9)
	s = _go(s, 0, I.BLOCK | I.LEFT)
	s = _go(s, 0, I.BLOCK, 40)
	assert_eq(log, [1], "once, for the dodger")
	return true


func test_hook_launcher_hit() -> bool:
	var log := []
	var s := _spied(&"on_launcher_hit", log)
	s = _go(s, I.BACK | I.HEAVY)
	s = _go(s, 0, 0, 40)
	assert_eq(log, [0], "once, for the attacker")
	log.clear()
	s = _spied(&"on_launcher_hit", log)
	s = _go(s, 0, I.BLOCK, 5)
	s = _go(s, I.BACK | I.HEAVY, I.BLOCK)
	s = _go(s, 0, I.BLOCK, 40)
	assert_eq(log, [], "not on a blocked launcher")
	return true


func test_hook_ring_out_knockback() -> bool:
	var log := []
	var s := _spied(&"on_ring_out_knockback", log)
	s.fighters[0].pos_x = Sim.RING_HALF - 1500
	s.fighters[1].pos_x = Sim.RING_HALF - 200
	s = _go(s, I.FORWARD | I.HEAVY)
	s = _go(s, I.FORWARD, 0, 90)
	assert_eq(log, [0], "once, for the attacker")
	log.clear()
	s = _spied(&"on_ring_out_knockback", log)
	s.fighters[0].pos_x = Sim.RING_HALF - 3000
	s.fighters[1].pos_x = Sim.RING_HALF - 100
	s = _go(s, 0, I.BACK | I.JUMP)
	s = _go(s, 0, I.BACK, 30)
	assert_eq(s.fighters[1].pos_x > Sim.RING_HALF, true, "jumped over the edge")
	assert_eq(log, [], "not when a fighter jumps out")
	return true


func test_hooks_replay_after_save_load() -> bool:
	var mods := []
	for i in 2:
		var m := FighterModifiers.new()
		var grant := func(s: GameState, who: int) -> void:
			s.fighters[who].ki = mini(FighterState.MAX_KI, s.fighters[who].ki + 40)
		for hook in [&"on_round_start", &"on_perfect_dodge", &"on_launcher_hit", &"on_ring_out_knockback"]:
			m.set(hook, grant)
		mods.append(m)
	var inputs := _make_inputs(99, 4000)
	var straight := _run(GameState.create(1, [0, 1], mods), inputs, 0, 4000)
	var s := _run(GameState.create(1, [0, 1], mods), inputs, 0, 2000)
	s = GameState.deserialize(s.serialize(), s.mods)
	assert_eq(_run(s, inputs, 2000, 4000).hash_hex(), straight.hash_hex(), "save/load with hooks")
	assert_eq(straight.hash_hex() != _run(GameState.create(1), inputs, 0, 4000).hash_hex(), true,
		"the hooks changed the match")
	return true


## Fighter 1 dodges twice, waits `pause` ticks, then dodges a timed heavy.
func _third_dodge(pause: int) -> GameState:
	var s := _fight()
	s = _go(s, 0, I.BLOCK | I.LEFT)
	s = _go(s, 0, I.BLOCK, 22)
	s = _go(s, 0, I.BLOCK | I.RIGHT)
	s = _go(s, 0, I.BLOCK, 12 + pause)
	# put both back in range: the first two dodges drift the defender away
	s.fighters[0].pos_x = -650
	s.fighters[1].pos_x = 650
	s.fighters[1].pos_z = 0
	s = _go(s, I.HEAVY, I.BLOCK)
	# late enough that the dodge's movement alone cannot clear the hitbox
	s = _go(s, 0, I.BLOCK, 11)
	s = _go(s, 0, I.BLOCK | I.LEFT)
	assert_eq(s.fighters[1].action, A.DODGE, "third dodge starts (pause %d)" % pause)
	return _go(s, 0, I.BLOCK, 12)


func test_third_dodge_has_no_invuln() -> bool:
	var s := _third_dodge(0)
	assert_eq(s.fighters[1].health < 1000, true, "third dodge inside 60 ticks is hit")
	s = _third_dodge(40)
	assert_eq(s.fighters[1].health, 1000, "after 60 ticks the dodge protects again")
	return true


## Fighter 1 juggled high in the air with `hits` taken and `stun` ticks left.
func _juggled(hits: int, stun: int) -> GameState:
	var s := _fight(4000)
	var f := s.fighters[1]
	f.action = A.LAUNCHED
	f.pos_y = 3000
	f.combo_hits = hits
	f.stun = stun
	return s


func test_air_recovery_from_third_hit() -> bool:
	for hits in [1, 2]:
		var s := _go(_juggled(hits, 1), 0, I.JUMP, 3)
		assert_eq(s.fighters[1].action, A.LAUNCHED, "no recovery on hit %d" % hits)
	var s := _go(_juggled(3, 20), 0, I.JUMP, 3)
	assert_eq(s.fighters[1].action, A.LAUNCHED, "no recovery during hitstun")
	s = _go(_juggled(3, 1), 0, I.JUMP, 1)
	assert_eq(s.fighters[1].action, A.AIR, "recovers on hit 3 when hitstun ends")
	return true


func _getting_up(held: int) -> GameState:
	var s := _fight()
	s.fighters[1].action = A.KNOCKDOWN
	for t in 120:
		s = _go(s, 0, held)
		if s.fighters[1].action == A.GETUP:
			break
	assert_eq(s.fighters[1].action, A.GETUP, "gets up")
	return s


func test_wakeup_invuln_and_roll() -> bool:
	var s := _getting_up(0)
	var start := Vector2i(s.fighters[1].pos_x, s.fighters[1].pos_z)
	var protected := 0
	while s.fighters[1].invuln > 0 and protected < 100:
		s = _go(s, I.LIGHT if protected % 12 == 0 else 0)
		protected += 1
	assert_eq(protected, 30, "30 ticks of wake-up invulnerability")
	assert_eq(s.fighters[1].health, 1000, "attacks miss during wake-up")
	assert_eq(Vector2i(s.fighters[1].pos_x, s.fighters[1].pos_z), start, "no input stands in place")
	s = _getting_up(I.LEFT)
	start = Vector2i(s.fighters[1].pos_x, s.fighters[1].pos_z)
	s = _go(s, 0, 0, 30)
	assert_eq(absi(s.fighters[1].pos_z - start.y) > 500, true, "holding a direction rolls")
	return true


func test_double_jump_once() -> bool:
	var s := _go(_fight(4000), I.JUMP)
	for k in 3:
		s = _go(s, 0, 0, 12)
		s = _go(s, I.JUMP)
	assert_eq(_events.count(&"double_jump"), 1, "one double jump per airtime")
	return true


func test_one_air_dash_per_airtime() -> bool:
	var s := _go(_fight(9000), I.JUMP)
	s = _go(s, 0, 0, 12)
	var x := s.fighters[0].pos_x
	s = _go(s, I.JUMP | I.FORWARD)
	assert_eq(s.fighters[0].action, A.AIRDASH, "jump plus direction air dashes")
	s = _go(s, 0, 0, Sim.AIRDASH_TICKS - 1)
	var covered := s.fighters[0].pos_x - x
	assert_eq(covered > 3500 and covered < 4500, true, "about 4 m (%d)" % covered)
	s = _go(s, 0, 0, 2)
	s = _go(s, I.JUMP | I.FORWARD)
	assert_eq(_events.count(&"airdash"), 1, "only one in the same airtime")
	s = _go(s, 0, 0, 200)
	s = _go(s, I.JUMP)
	s = _go(s, 0, 0, 12)
	s = _go(s, I.JUMP | I.BACK)
	assert_eq(_events.count(&"airdash"), 2, "restored after landing")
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


func test_ring_size_and_ring_out_reach() -> bool:
	assert_eq(Sim.RING_HALF, 9000, "18 m ring")
	var s := _fight()
	s.fighters[0].pos_x = Sim.RING_HALF - 4300
	s.fighters[1].pos_x = Sim.RING_HALF - 3000
	s = _go(s, I.FORWARD | I.HEAVY)
	s = _go(s, 0, 0, 100)
	assert_eq(s.round_reason, 1, "forward heavy rings out from 3 m inside")
	s = _fight()
	s = _go(s, I.FORWARD | I.HEAVY)
	s = _go(s, 0, 0, 100)
	assert_eq(s.phase, GameState.Phase.FIGHT, "no ring out from the centre")
	assert_eq(s.fighters[1].health < 1000, true, "centre heavy connected")
	return true


## Presses R, keeps holding for `hold` ticks, then lets the orb fly.
func _burst(hold: int) -> GameState:
	var s := _fight(4000)
	s.fighters[0].ki = 200
	s = _go(s, I.TECH_2, 0, 1 + hold)
	return _go(s, 0, 0, 150)


func test_palm_burst_charge() -> bool:
	assert_eq(_burst(0).fighters[1].health, 870, "tapped damage")
	_events.clear()
	var s := _fight(4000)
	s.fighters[0].ki = 200
	s = _go(s, I.TECH_2, 0, 120)
	s = _go(s, 0, 0, 150)
	assert_eq(s.fighters[1].health, 766, "full charge damage")
	assert_eq(_events.count(&"charge_full"), 1, "full charge announced once")
	var half := _burst(45).fighters[1].health
	assert_eq(half < 870 and half > 766, true, "partial charge in between (%d)" % half)
	return true


func test_charge_interrupted_and_reset() -> bool:
	var s := _fight()
	s.fighters[0].ki = 200
	s = _go(s, I.TECH_2, 0, 30)
	s = _go(s, I.TECH_2, I.LIGHT)
	s = _go(s, I.TECH_2, 0, 60)
	assert_eq(_events.has(&"burst"), false, "hit cancels the orb")
	assert_eq(s.fighters[0].ki < 100, true, "ki stays spent")
	s.fighters[0].charge_held = 40
	s.fighters[1].health = 0
	s = _go(s, 0, 0, Sim.ROUND_END_TICKS + 60)
	assert_eq(s.fighters[0].charge_held, 0, "new round starts uncharged")
	return true


func test_ai_charges_by_difficulty() -> bool:
	for d: int in [0, 1, 2]:
		var ai := AIController.new()
		ai.difficulty = d
		ai._zone(GameState.create(1).fighters[0])
		assert_eq(ai._plan.count(I.TECH_2), [1, 50, 90][d], "hold ticks at difficulty %d" % d)
	return true


func _throw(dir: int) -> GameState:
	var s := _go(_fight(), I.THROW | dir)
	return _go(s, 0, 0, 100)


func test_directional_throws() -> bool:
	var cases := {0: 880, I.FORWARD: 900, I.BACK: 850, I.LEFT: 890, I.RIGHT: 890}
	for dir: int in cases:
		assert_eq(_throw(dir).fighters[1].health, cases[dir], "damage for dir %d" % dir)
	var s := _throw(0)
	assert_eq(s.fighters[1].pos_x < s.fighters[0].pos_x, true, "neutral switches sides")
	s = _throw(I.FORWARD)
	assert_eq(s.fighters[1].pos_x - s.fighters[0].pos_x > 3500, true, "forward hurls far")
	s = _throw(I.BACK)
	assert_eq(Sim._dist(s.fighters[0], s.fighters[1]) < 1500, true, "slam stays close")
	assert_eq(_throw(I.RIGHT).fighters[1].pos_z > 1500, true, "right swing")
	assert_eq(_throw(I.LEFT).fighters[1].pos_z < -1500, true, "left swing")
	return true


func test_forward_throw_ring_out() -> bool:
	var s := _fight()
	s.fighters[0].pos_x = Sim.RING_HALF - 3000
	s.fighters[1].pos_x = Sim.RING_HALF - 1700
	s = _go(s, I.THROW | I.FORWARD)
	s = _go(s, 0, 0, 130)
	assert_eq(s.round_reason, 1, "rings out")
	assert_eq(s.fighters[0].rounds_won, 1, "thrower wins")
	return true


func test_directional_throw_can_be_broken() -> bool:
	for dir: int in [I.FORWARD, I.BACK, I.LEFT, I.RIGHT]:
		var s := _go(_fight(), I.THROW | dir)
		s = _go(s, 0, 0, 7)
		s = _go(s, 0, I.THROW)
		s = _go(s, 0, 0, 90)
		assert_eq([s.fighters[0].health, s.fighters[1].health], [1000, 1000], "broken, dir %d" % dir)
	return true


func test_buffered_throw_reads_held_direction() -> bool:
	for held: int in [I.FORWARD, 0]:
		var s := _go(_fight(4000), I.LIGHT) # whiffed jab, 19 ticks
		s = _go(s, 0, 0, 13)
		s = _go(s, I.FORWARD | I.THROW)
		s = _go(s, held, 0, 7)
		var want := "throw_fwd" if held != 0 else "throw_neutral"
		assert_eq(s.fighters[0].action, A.THROWING, "buffered throw started")
		assert_eq(Moves.get_move(s.fighters[0].move_id).name, want, "held %d" % held)
	return true


func test_ai_throws_toward_the_edge() -> bool:
	var ai := AIController.new()
	var s := _fight()
	var me := s.fighters[0]
	var opp := s.fighters[1]
	me.pos_x = Sim.RING_HALF - 3000
	opp.pos_x = Sim.RING_HALF - 1700
	assert_eq(ai._throw_mask(me, opp), I.FORWARD, "hurl out")
	me.pos_x = Sim.RING_HALF - 800
	opp.pos_x = Sim.RING_HALF - 2100
	me.face_x = -1000
	assert_eq(ai._throw_mask(me, opp), 0, "toss over the shoulder and out")
	s = _fight()
	assert_eq(ai._throw_mask(s.fighters[0], s.fighters[1]) in [0, I.BACK], true, "centre")
	return true


func test_every_throw_has_animation() -> bool:
	var lib: AnimationLibrary = load("res://assets/baked/anims.res")
	for n: String in ["throw_neutral", "throw_fwd", "throw_slam", "throw_left", "throw_right"]:
		assert_eq(AnimMap.THROWS.has(n), true, n)
		for who: String in ["attacker", "victim"]:
			assert_eq(lib.has_animation(AnimMap.THROWS.get(n, {}).get(who, ["?"])[0]), true, n + " " + who)
	return true


## Fighting style pass: every kit's normals, idle and techniques reach a baked clip.
func test_every_kit_move_has_a_clip() -> bool:
	var lib: AnimationLibrary = load("res://assets/baked/anims.res")
	for c in Moves.TECHS.size():
		assert_eq(lib.has_animation(AnimMap.IDLES[c]), true, "kit %d idle" % c)
		var slots: Array = ["l1", "l2", "l3", "l4", "heavy", "heavy_f", "launcher", "sweep", "air1", "air2",
			"air_heavy", "spike"] + Moves.TECHS[c]
		for slot: String in slots:
			var move := Moves.normal(c, slot)
			if move.begins_with("throw_"):
				assert_eq(AnimMap.THROWS.has(move), true, "kit %d %s has a throw clip" % [c, slot])
				for who: String in ["attacker", "victim"]:
					assert_eq(lib.has_animation(AnimMap.THROWS.get(move, {}).get(who, ["?"])[0]), true,
						"kit %d %s %s clip" % [c, slot, who])
				continue
			var e: Array = AnimMap.clip_for(move, c) if AnimMap.MOVES.has(move) else []
			assert_eq(e.size() >= 4 and lib.has_animation(e[0]), true, "kit %d %s (%s) has a clip" % [c, slot, move])
	return true


## Style dodges and Mei's ginga walk play real clips.
func test_style_dodges_and_walk() -> bool:
	var lib: AnimationLibrary = load("res://assets/baked/anims.res")
	for c: int in AnimMap.DODGES:
		for dir: String in AnimMap.DODGES[c]:
			assert_eq(lib.has_animation(AnimMap.DODGES[c][dir][0]), true, "kit %d %s dodge" % [c, dir])
	var s := _fight(3000, [1, 0])
	s = _go(s, I.FORWARD, 0, 10)
	assert_eq(AnimMap.pose(s, 0, 0.0).clip, "ginga_f", "Mei walks in with the ginga")
	s = _fight(3000, [3, 0])
	s = _go(s, I.BLOCK, 0, 2)
	s = _go(s, I.BLOCK | I.LEFT, 0, 3)
	assert_eq(AnimMap.pose(s, 0, 0.0).clip, "pivot_l", "Sora pivots out to the left")
	return true


## Fighting style pass: kits differ in health, knockback taken and normals.
func test_kit_stats_and_style_normals() -> bool:
	var s := _fight(1300, [2, 3])
	assert_eq([s.fighters[0].health, s.fighters[1].health], [1050, 950], "Goro and Sora start at their kit health")
	s = _go(s, I.LIGHT, I.LIGHT)
	assert_eq([Moves.get_move(s.fighters[0].move_id).name, Moves.get_move(s.fighters[1].move_id).name],
		["gr_l1", "bx_l1"], "lights use the kit's own normals")
	s = _fight(1300, [0, 1])
	s = _go(s, I.LIGHT)
	assert_eq(Moves.get_move(s.fighters[0].move_id).name, "l1", "Ren keeps the shared normals")
	# the same heavy pushes Goro less than Ren
	var pushed := []
	for target: int in [0, 2]:
		s = _fight(1300, [0, target])
		s = _go(s, I.HEAVY | I.FORWARD, 0, 1)
		s = _go(s, 0, 0, 40)
		pushed.append(s.fighters[1].pos_x)
	assert_eq(pushed[1] < pushed[0], true, "Goro takes less knockback: %s" % [pushed])
	# Sora's light string chains through her own rows
	s = _fight(1000, [3, 0])
	for k in 3:
		s = _go(s, I.LIGHT, 0, 1)
		s = _go(s, 0, 0, 7)
	assert_eq(Moves.get_move(s.fighters[0].move_id).name, "bx_l3", "Sora's string reaches her l3")
	return true


func test_ringed_out_fighter_is_drawn_short_of_the_stands() -> bool:
	var front := Stage.stand_front()
	for buttons: int in [I.THROW | I.FORWARD, I.FORWARD | I.HEAVY]:
		var s := _fight()
		s.fighters[0].pos_x = Sim.RING_HALF - 1150
		s.fighters[1].pos_x = Sim.RING_HALF - 150
		s = _go(s, buttons)
		s = _go(s, 0, 0, 150)
		var f := s.fighters[1]
		assert_eq(f.pos_x * 0.001 > front, true, "sim carries the loser past the stand front")
		var drawn := Match.world_pos(Vector3i(f.pos_x, f.pos_y, f.pos_z))
		assert_eq(drawn.x <= front - 0.9, true, "drawn short of the stands (%.2f)" % drawn.x)
		var mirrored := Match.world_pos(Vector3i(-f.pos_z, f.pos_y, -f.pos_x))
		assert_eq(mirrored.z >= -(front - 0.9), true, "other sides too (%.2f)" % mirrored.z)
	var edge := Vector3i(Sim.RING_HALF + 1000, -800, -Sim.RING_HALF)
	assert_eq(Match.world_pos(edge), Vector3(edge) * 0.001, "near the ring is drawn where it is")
	return true


func test_walking_never_pushes_a_rival_off_the_ring() -> bool:
	for blocking: int in [0, I.BLOCK]:
		var s := _fight()
		s.fighters[0].pos_x = Sim.RING_HALF - 1000
		s.fighters[1].pos_x = Sim.RING_HALF - 10
		s = _go(s, I.FORWARD, blocking, 120)
		assert_eq(s.phase, GameState.Phase.FIGHT, "no ring out from a shove (rival %d)" % blocking)
		assert_eq(s.fighters[1].pos_x <= Sim.RING_HALF, true, "rival stays on the ring")
	return true


func test_exchange_focus_gains() -> bool:
	# Clean light hit: +10 attacker, dmg/20 (30/20 = 1) defender
	var s := _go(_fight(), I.LIGHT)
	s = _go(s, 0, 0, 20)
	assert_eq([s.fighters[0].ki, s.fighters[1].ki], [10, 1], "clean light Focus (+10 / dmg/20)")
	# Clean heavy hit (Ren, Goro, Sora): +20 attacker, dmg/20 defender
	for pair: Array in [[[0, 1], 3], [[2, 0], 4], [[3, 0], 3]]:
		s = _go(_fight(1300, pair[0]), I.HEAVY)
		s = _go(s, 0, 0, 35)
		assert_eq([s.fighters[0].ki, s.fighters[1].ki], [20, pair[1]], "clean heavy Focus kit %d" % pair[0][0])
	# Throw damage taken: dmg/20 (120/20 = 6)
	s = _go(_fight(), I.THROW)
	s = _go(s, 0, 0, 100)
	assert_eq(s.fighters[1].ki, 6, "throw damage-taken Focus (120/20 = 6)")
	return true


func test_counter_hit_startup_and_recovery() -> bool:
	# Startup counter-hit: light (startup 6) beats heavy (startup 14) -> 10 + 30 = 40 Focus
	var s := _go(_fight(), I.LIGHT, I.HEAVY)
	s = _go(s, 0, 0, 20)
	assert_eq(s.fighters[0].ki, 40, "startup counter-hit light awards +10 + 30 = 40 Focus")
	var ch := _raw_events.filter(func(e: Dictionary) -> bool: return e.type == &"counter_hit")
	assert_eq(ch.size(), 1, "startup counter_hit event emitted once")
	if ch.size() > 0:
		assert_eq(ch[0].who, 0, "counter_hit who is attacker")
		assert_eq(ch[0].has("pos"), true, "counter_hit carries pos")
	# Startup counter-hit with heavy (startup 14) vs heavy_f (startup 18) -> 20 + 30 = 50 Focus
	s = _go(_fight(), I.HEAVY, I.FORWARD | I.HEAVY)
	s = _go(s, 0, 0, 30)
	assert_eq(s.fighters[0].ki, 50, "startup counter-hit heavy awards +20 + 30 = 50 Focus")
	assert_eq(_events.count(&"counter_hit"), 1, "heavy startup counter_hit event")
	# Recovery counter-hit: rival whiffs heavy from 2500mm, attacker dashes in after active ends and punishes recovery
	s = _fight(2500)
	s = _go(s, 0, I.HEAVY)
	s = _go(s, 0, 0, 17)
	s = _go(s, I.FORWARD)
	s = _go(s, 0)
	s = _go(s, I.FORWARD)
	s = _go(s, 0, 0, 5)
	s = _go(s, I.LIGHT)
	s = _go(s, 0, 0, 20)
	assert_eq(s.fighters[0].health, 1000, "attacker avoided the whiffed heavy")
	assert_eq(_events.count(&"hit"), 1, "recovery punish connected")
	assert_eq(_events.count(&"counter_hit"), 1, "recovery counter_hit event emitted")
	assert_eq(s.fighters[0].ki, 40, "recovery counter-hit light awards +10 + 30 = 40 Focus")
	# Simultaneous active-vs-active trade is NOT a counter-hit
	s = _go(_fight(1300, [0, 0]), I.LIGHT, I.LIGHT)
	s = _go(s, 0, 0, 20)
	assert_eq(_events.count(&"hit"), 2, "simultaneous lights trade")
	assert_eq(_events.count(&"counter_hit"), 0, "active-vs-active trade is not a counter-hit")
	assert_eq([s.fighters[0].ki, s.fighters[1].ki], [11, 11], "trade gives only base +10 and dmg/20")
	# Clean hit on idle rival is NOT a counter-hit
	s = _go(_fight(), I.LIGHT)
	s = _go(s, 0, 0, 20)
	assert_eq(_events.count(&"counter_hit"), 0, "idle hit is not a counter-hit")
	return true


func test_just_guard() -> bool:
	# Boundary test: heavy hits on tick 16 (startup 14).
	# Block started on tick 16 (1 tick held) and tick 11 (6 ticks held) -> Just Guard (+35, stun 12-4=8).
	# Block started on tick 10 (7 ticks held) -> Normal block (+5, stun 12).
	for hold_before_hit: int in [1, 6, 7]:
		var s := _fight()
		s = _go(s, I.HEAVY)
		var wait := 15 - hold_before_hit
		if wait > 0:
			s = _go(s, 0, 0, wait)
		s = _go(s, 0, I.BLOCK, hold_before_hit)
		var want_jg := hold_before_hit <= 6
		var jg := _raw_events.filter(func(e: Dictionary) -> bool: return e.type == &"just_guard")
		assert_eq(jg.size(), 1 if want_jg else 0, "just_guard event at hold=%d" % hold_before_hit)
		if want_jg and jg.size() > 0:
			assert_eq(jg[0].who, 1, "just_guard who is defender")
			assert_eq(jg[0].has("pos"), true, "just_guard carries pos")
		assert_eq(s.fighters[1].ki, 35 if want_jg else 5, "Focus at block hold=%d" % hold_before_hit)
		assert_eq(s.fighters[1].stun, 8 if want_jg else 12, "blockstun at block hold=%d" % hold_before_hit)
	# 0 chip damage on Just Guard vs chip damage on normal block (melee tech ren_fang, damage 100)
	var s := _fight()
	s.fighters[0].ki = 100
	s = _go(s, I.TECH_3)
	s = _go(s, 0, 0, 4)
	s = _go(s, 0, I.BLOCK, 4)
	assert_eq(_events.count(&"just_guard"), 1, "melee tech just guarded")
	assert_eq([s.fighters[1].health, s.fighters[1].ki, s.fighters[1].stun], [1000, 35, 10],
		"just guard negates tech chip, grants +35 Focus, reduces blockstun by 4")
	s = _fight()
	s.fighters[0].ki = 100
	s = _go(s, 0, I.BLOCK, 6)
	s = _go(s, I.TECH_3, I.BLOCK)
	s = _go(s, 0, I.BLOCK, 12)
	assert_eq(_events.count(&"just_guard"), 0, "held block is not just guard")
	assert_eq([s.fighters[1].health, s.fighters[1].ki], [990, 5], "normal block takes tech chip and +5 Focus")
	# Projectile Just Guard (ren_burst, damage 130) -> 0 chip and +35 Focus
	s = _fight(2500)
	s.fighters[0].ki = 200
	s = _go(s, I.TECH_2)
	# Advance until projectile spawns and approaches defender, then tap block right before impact
	for t in 60:
		var proj_x := s.projectiles[2]
		var near := s.projectiles[0] != 0 and absi(s.fighters[1].pos_x - proj_x) <= 950
		s = _go(s, 0, I.BLOCK if near else 0)
		if _events.has(&"just_guard"):
			break
	assert_eq(_events.count(&"just_guard"), 1, "projectile just guarded")
	assert_eq([s.fighters[1].health, s.fighters[1].ki], [1000, 35], "projectile just guard: 0 chip and +35 Focus")
	# Continuous block hold across BLOCKSTUN -> BLOCK does NOT re-trigger Just Guard
	s = _fight()
	s = _go(s, I.LIGHT)
	s = _go(s, 0, 0, 5)
	s = _go(s, 0, I.BLOCK, 2) # l1 hits on tick 8 (hold=2 -> Just Guard #1, stun=4)
	s = _go(s, I.LIGHT, I.BLOCK) # buffer l2 chain while defender keeps holding block
	s = _go(s, 0, I.BLOCK, 20) # l2 hits while block was NEVER released
	assert_eq(_events.count(&"just_guard"), 1, "continuous block hold cannot re-trigger just guard")
	assert_eq(s.fighters[1].ki, 40, "second hit on same hold is normal block (+35 + 5 = 40)")
	# Releasing block and re-pressing freshly CAN Just Guard again
	s = _fight()
	s = _go(s, I.LIGHT)
	s = _go(s, 0, 0, 5)
	s = _go(s, 0, I.BLOCK, 2) # Just Guard #1
	s = _go(s, 0, 0, 20) # release block and return to idle
	s = _go(s, I.LIGHT)
	s = _go(s, 0, 0, 5)
	s = _go(s, 0, I.BLOCK, 2) # Just Guard #2
	assert_eq(_events.count(&"just_guard"), 2, "fresh block press triggers just guard again")
	assert_eq(s.fighters[1].ki, 70, "two fresh just guards award 70 Focus")
	# Block hold age survives serialize/deserialize cleanly
	s = _fight()
	s = _go(s, I.HEAVY)
	s = _go(s, 0, 0, 8)
	s = _go(s, 0, I.BLOCK, 4) # held for 4 ticks so far
	var restored := GameState.deserialize(s.serialize())
	assert_eq(restored.hash_hex(), s.hash_hex(), "block hold state serializes identically")
	s = _go(s, 0, I.BLOCK, 3) # total 7 ticks -> normal block
	restored = _go(restored, 0, I.BLOCK, 3)
	assert_eq(restored.hash_hex(), s.hash_hex(), "deserialized block hold resolves identically")
	assert_eq(restored.fighters[1].ki, 5, "7th tick after deserialize is normal block")
	return true


func test_just_guard_no_blockstun_retrigger() -> bool:
	# 1. Multi-hit tech (mei_rush): Just Guard hit 1, then release+re-press I.BLOCK inside A.BLOCKSTUN.
	# Hit 2 & 3 connect during A.BLOCKSTUN and MUST NOT grant free repeated Just Guards.
	var s := _fight(1300, [1, 0])
	s.fighters[0].ki = 200
	s = _go(s, I.TECH_2) # mei_rush: startup 14, 3 hits every 8 ticks, blockstun 14
	for t in 13:
		s = _go(s, 0, 0)
	s = _go(s, 0, I.BLOCK, 2) # Hit 1 lands while block held 2 ticks -> Just Guard #1
	assert_eq(_events.count(&"just_guard"), 1, "mei_rush hit 1 just guarded")
	assert_eq(s.fighters[1].action, A.BLOCKSTUN, "defender in BLOCKSTUN after hit 1")
	# Wait out hitstop, stay in BLOCKSTUN until just before hit 2, then tap release+block inside A.BLOCKSTUN
	while s.hitstop > 0:
		s = _go(s, 0, I.BLOCK)
	s = _go(s, 0, I.BLOCK, 4)
	assert_eq(s.fighters[1].action, A.BLOCKSTUN, "still in BLOCKSTUN before tap")
	s = _go(s, 0, 0) # 1-tick release inside BLOCKSTUN right before hit 2
	assert_eq(s.fighters[1].action, A.BLOCKSTUN, "1-tick release stays auto-blocking in BLOCKSTUN")
	s = _go(s, 0, I.BLOCK, 30) # re-press I.BLOCK inside BLOCKSTUN and absorb hits 2 & 3
	assert_eq(_events.count(&"block") >= 3, true, "all 3 hits of mei_rush blocked")
	assert_eq(_events.count(&"just_guard"), 1, "tapping release+block inside BLOCKSTUN cannot re-trigger Just Guard")
	assert_eq(s.fighters[1].ki, 45, "hits 2 & 3 award normal block Focus only (35 + 5 + 5 = 45)")
	# 2. Normal block on hit 1, then release+re-press inside A.BLOCKSTUN right before hit 2 -> still 0 Just Guards.
	s = _fight(1300, [1, 0])
	s.fighters[0].ki = 200
	s = _go(s, 0, I.BLOCK, 8) # held block > 6 ticks
	s = _go(s, I.TECH_2, I.BLOCK)
	for t in 20:
		s = _go(s, 0, I.BLOCK)
		if _events.has(&"block"):
			break
	assert_eq(_events.count(&"just_guard"), 0, "held block hit 1 is not Just Guard")
	while s.hitstop > 0:
		s = _go(s, 0, I.BLOCK)
	s = _go(s, 0, I.BLOCK, 4)
	assert_eq(s.fighters[1].action, A.BLOCKSTUN, "normal block still in BLOCKSTUN")
	s = _go(s, 0, 0) # 1-tick release inside BLOCKSTUN right before hit 2
	s = _go(s, 0, I.BLOCK, 30) # re-press inside BLOCKSTUN before hits 2 & 3
	assert_eq(_events.count(&"block") >= 3, true, "all 3 hits blocked after held hit 1")
	assert_eq(_events.count(&"just_guard"), 0, "cannot fish for Just Guard inside BLOCKSTUN after normal block")
	assert_eq(s.fighters[1].ki, 15, "3 normal blocks award 15 Focus")
	return true


func test_throw_break_and_parry_focus() -> bool:
	# Defender breaks throw -> +50 Focus to breaker only
	var s := _go(_fight(), I.THROW)
	s = _go(s, 0, 0, 7)
	s = _go(s, 0, I.THROW)
	s = _go(s, 0, 0, 20)
	assert_eq(_events.count(&"throw_tech"), 1, "throw broken")
	assert_eq([s.fighters[0].ki, s.fighters[1].ki], [0, 50], "throw break awards +50 Focus to defender")
	# Reverse direction: P0 breaks P1's throw -> +50 to P0 only
	s = _go(_fight(), 0, I.THROW)
	s = _go(s, 0, 0, 7)
	s = _go(s, I.THROW)
	s = _go(s, 0, 0, 20)
	assert_eq([s.fighters[0].ki, s.fighters[1].ki], [50, 0], "throw break awards +50 Focus to P0")
	# Simultaneous throw clash -> +50 Focus to both
	s = _go(_fight(), I.THROW, I.THROW)
	s = _go(s, 0, 0, 20)
	assert_eq(_events.count(&"throw_tech"), 1, "simultaneous throws clash")
	assert_eq([s.fighters[0].ki, s.fighters[1].ki], [50, 50], "simultaneous grab clash awards +50 Focus to both")
	# Melee parry (Sora ct_stance) -> +50 Focus immediately upon parry
	s = _fight(1300, [0, 3])
	s.fighters[1].ki = 100
	s = _go(s, 0, I.TECH_1)
	s = _go(s, I.HEAVY)
	for t in 30:
		s = _go(s, 0)
		if _events.has(&"parry"):
			break
	assert_eq(_events.count(&"parry"), 1, "melee parry triggered")
	assert_eq(s.fighters[1].ki, 50, "melee parry awards +50 Focus to defender")
	# Projectile parry (Sora ct_stance reflects ren_burst) -> +50 Focus immediately upon parry
	s = _fight(3000, [0, 3])
	s.fighters[0].ki = 200
	s.fighters[1].ki = 100
	s = _go(s, I.TECH_2)
	s = _go(s, 0, 0, 8)
	s = _go(s, 0, I.TECH_1)
	for t in 40:
		s = _go(s, 0)
		if _events.has(&"parry"):
			break
	assert_eq(_events.count(&"parry"), 1, "projectile parry triggered")
	assert_eq(s.fighters[1].ki, 50, "projectile parry awards +50 Focus to defender")
	return true


func test_rounds_to_win_serialization() -> bool:
	var def := GameState.create(7)
	assert_eq(def.rounds_to_win, 2, "default rounds_to_win is 2")
	var one := GameState.create(7, [0, 1], [], false, 1)
	assert_eq(one.rounds_to_win, 1, "custom rounds_to_win = 1")
	assert_eq(one.hash_hex() != def.hash_hex(), true, "rounds_to_win affects state hash")
	var from_bytes := GameState.deserialize(one.serialize())
	assert_eq(from_bytes.rounds_to_win, 1, "deserialize preserves rounds_to_win")
	assert_eq(from_bytes.hash_hex(), one.hash_hex(), "deserialize hash matches")
	var dup := one.duplicate_state()
	assert_eq(dup.rounds_to_win, 1, "duplicate_state preserves rounds_to_win")
	assert_eq(dup.hash_hex(), one.hash_hex(), "duplicate_state hash matches")
	var clamped := GameState.create(7, [0, 1], [], false, 0)
	assert_eq(clamped.rounds_to_win, 1, "rounds_to_win clamps below 1")
	return true


func test_rounds_to_win_match_end() -> bool:
	# 1-round KO ends match immediately after round-end pause
	var s := GameState.create(1, [0, 1], [], false, 1)
	s.phase = GameState.Phase.FIGHT
	_events.clear()
	s.fighters[1].health = 0
	s = _go(s, 0, 0, Sim.ROUND_END_TICKS + 30)
	assert_eq(s.phase, GameState.Phase.MATCH_END, "1-round KO reaches MATCH_END")
	assert_eq(s.match_winner, 0, "1-round KO sets match_winner")
	assert_eq(_events.has(&"match_end"), true, "1-round KO emits match_end")
	# 1-round ring-out ends match
	s = GameState.create(1, [0, 1], [], false, 1)
	s.phase = GameState.Phase.FIGHT
	s.fighters[0].pos_x = Sim.RING_HALF - 1500
	s.fighters[1].pos_x = Sim.RING_HALF - 200
	_events.clear()
	s = _go(s, I.FORWARD | I.HEAVY)
	s = _go(s, I.FORWARD, 0, 90)
	assert_eq(s.round_reason, 1, "1-round ring-out reason")
	s = _go(s, 0, 0, Sim.ROUND_END_TICKS + 30)
	assert_eq(s.phase, GameState.Phase.MATCH_END, "1-round ring-out reaches MATCH_END")
	assert_eq(s.match_winner, 0, "1-round ring-out sets match_winner")
	assert_eq(_events.has(&"match_end"), true, "1-round ring-out emits match_end")
	# 1-round timeout ends match
	s = GameState.create(1, [0, 1], [], false, 1)
	s.phase = GameState.Phase.FIGHT
	s.fighters[0].health = 400
	s.timer = 1
	_events.clear()
	s = _go(s, 0, 0, Sim.ROUND_END_TICKS + 30)
	assert_eq(s.round_reason, 2, "1-round timeout reason")
	assert_eq(s.phase, GameState.Phase.MATCH_END, "1-round timeout reaches MATCH_END")
	assert_eq(s.match_winner, 1, "1-round timeout sets match_winner")
	assert_eq(_events.has(&"match_end"), true, "1-round timeout emits match_end")
	# 1-round draw goes to tiebreaker round instead of ending in a tie
	s = GameState.create(1, [0, 1], [], false, 1)
	s.phase = GameState.Phase.FIGHT
	s.fighters[0].health = 0
	s.fighters[1].health = 0
	_events.clear()
	s = _go(s, 0, 0, Sim.ROUND_END_TICKS + 30)
	assert_eq(s.phase, GameState.Phase.INTRO, "1-round draw advances to tiebreaker")
	assert_eq(s.round_num, 2, "1-round draw starts round 2")
	assert_eq(s.match_winner, -1, "1-round draw has no match_winner yet")
	# Default (rounds_to_win == 2) still requires 2 round wins
	s = GameState.create(1)
	s.phase = GameState.Phase.FIGHT
	s.fighters[1].health = 0
	_events.clear()
	s = _go(s, 0, 0, Sim.ROUND_END_TICKS + 30)
	assert_eq(s.phase, GameState.Phase.INTRO, "default 2-round match continues after 1 KO")
	assert_eq(s.round_num, 2, "default 2-round match advances to round 2")
	assert_eq(_events.has(&"match_end"), false, "default 2-round match does not emit match_end after 1 KO")
	return true


func test_match_round_label_scales_with_rounds_to_win() -> bool:
	var one := GameState.create(1, [0, 1], [], false, 1)
	assert_eq(Match.round_label(one), "FINAL ROUND", "1-round match opens on FINAL ROUND")
	one.round_num = 2
	one.fighters[0].rounds_won = 1
	one.fighters[1].rounds_won = 1
	assert_eq(Match.round_label(one), "FINAL ROUND", "1-round tiebreaker stays FINAL ROUND")
	var two := GameState.create(1)
	assert_eq(Match.round_label(two), "ROUND 1", "2-round match opens on ROUND 1")
	two.round_num = 2
	two.fighters[0].rounds_won = 1
	assert_eq(Match.round_label(two), "ROUND 2", "2-round match at 1-0 announces ROUND 2")
	two.round_num = 3
	two.fighters[1].rounds_won = 1
	assert_eq(Match.round_label(two), "FINAL ROUND", "2-round match at 1-1 announces FINAL ROUND")
	var three := GameState.create(1, [0, 1], [], false, 3)
	three.round_num = 3
	three.fighters[0].rounds_won = 1
	three.fighters[1].rounds_won = 1
	assert_eq(Match.round_label(three), "ROUND 3", "3-round match at 1-1 is not final yet")
	three.round_num = 5
	three.fighters[0].rounds_won = 2
	three.fighters[1].rounds_won = 2
	assert_eq(Match.round_label(three), "FINAL ROUND", "3-round match at 2-2 announces FINAL ROUND")
	var def_cfg := Match.state_from_config({"seed": 1, "chars": [0, 1]})
	assert_eq(def_cfg.rounds_to_win, 2, "match config defaults rounds_to_win to 2")
	var one_cfg := Match.state_from_config({"seed": 1, "chars": [0, 1], "rounds_to_win": 1})
	assert_eq(one_cfg.rounds_to_win, 1, "match config forwards rounds_to_win = 1")
	return true


func test_kime_prime_activation() -> bool:
	# Activate from IDLE with 100 Focus: spends 100, 8-tick A.CHARGE flash -> A.IDLE, kime_primed = 150, emits kime_prime
	var s := _fight(4000)
	s.fighters[0].ki = 100
	s = _go(s, I.CHARGE)
	assert_eq(s.fighters[0].ki, 0, "kime prime spends 100 Focus")
	assert_eq(s.fighters[0].action, A.CHARGE, "kime prime enters A.CHARGE flash")
	assert_eq(s.fighters[0].kime_primed, 150, "kime prime sets 150 primed ticks")
	var kp := _raw_events.filter(func(e: Dictionary) -> bool: return e.type == &"kime_prime")
	assert_eq(kp.size(), 1, "kime_prime event emitted once")
	if kp.size() > 0:
		assert_eq(kp[0].who, 0, "kime_prime who is activating fighter")
	s = _go(s, 0, 0, 7)
	assert_eq(s.fighters[0].action, A.CHARGE, "still in A.CHARGE on tick 8 of flash")
	s = _go(s, 0, 0, 1)
	assert_eq(s.fighters[0].action, A.IDLE, "returns to A.IDLE after 8-tick flash")
	# Ticks down to 0 over 150 active FIGHT ticks (8 have passed since activation, 142 left)
	assert_eq(s.fighters[0].kime_primed, 142, "kime_primed counts down each active FIGHT tick")
	s = _go(s, 0, 0, 141)
	assert_eq(s.fighters[0].kime_primed, 1, "1 primed tick left before expiry")
	s = _go(s, 0, 0, 1)
	assert_eq(s.fighters[0].kime_primed, 0, "kime_primed expires after 150 ticks")
	# Activate from BLOCK
	s = _fight(4000)
	s.fighters[0].ki = 100
	s = _go(s, I.BLOCK, 0, 3)
	assert_eq(s.fighters[0].action, A.BLOCK, "in block before priming")
	s = _go(s, I.BLOCK | I.CHARGE)
	assert_eq([s.fighters[0].action, s.fighters[0].ki, s.fighters[0].kime_primed], [A.CHARGE, 0, 150],
		"kime prime activates from A.BLOCK")
	assert_eq(_events.count(&"kime_prime"), 1, "kime_prime emitted from block")
	# Activate from connected light hit (buffered during hitstop)
	s = _fight(1300)
	s.fighters[0].ki = 100
	s = _go(s, I.LIGHT)
	s = _go(s, 0, 0, 7) # l1 hits on tick 7 -> hitstop active
	assert_eq(s.fighters[0].connected, 1, "light connected")
	assert_eq(s.hitstop > 0, true, "in hitstop after light hit")
	s = _go(s, I.CHARGE) # press during hitstop
	s = _go(s, 0, 0, 4) # clear hitstop -> should cancel directly into A.CHARGE
	assert_eq(s.fighters[0].action, A.CHARGE, "connected light cancels into kime prime")
	assert_eq(s.fighters[0].kime_primed > 140, true, "kime primed from light cancel")
	assert_eq(_events.count(&"kime_prime"), 1, "kime_prime emitted from light cancel")
	# Activate from connected light on block
	s = _fight(1300)
	s.fighters[0].ki = 100
	s = _go(s, 0, I.BLOCK, 5)
	s = _go(s, I.LIGHT, I.BLOCK)
	s = _go(s, 0, I.BLOCK, 7)
	assert_eq(s.fighters[0].connected, 2, "light blocked")
	s = _go(s, I.CHARGE, I.BLOCK)
	s = _go(s, 0, I.BLOCK, 4)
	assert_eq(s.fighters[0].action, A.CHARGE, "blocked light cancels into kime prime")
	# Rejected on < 100 Focus
	s = _fight(4000)
	s.fighters[0].ki = 99
	s = _go(s, I.CHARGE)
	assert_eq([s.fighters[0].action, s.fighters[0].ki, s.fighters[0].kime_primed], [A.IDLE, 99, 0],
		"kime prime rejected below 100 Focus")
	assert_eq(_events.count(&"kime_prime"), 0, "no kime_prime below 100 Focus")
	assert_eq(_events.count(&"no_ki"), 1, "no_ki emitted below 100 Focus")
	# Rejected when already primed
	s = _fight(4000)
	s.fighters[0].ki = 200
	s = _go(s, I.CHARGE)
	s = _go(s, 0, 0, 10)
	assert_eq(s.fighters[0].action, A.IDLE, "back to idle while still primed")
	s = _go(s, I.CHARGE)
	assert_eq(s.fighters[0].action, A.IDLE, "cannot re-prime while already primed")
	assert_eq(s.fighters[0].ki, 100, "second prime does not spend Focus")
	assert_eq(_events.count(&"kime_prime"), 1, "still only one kime_prime event")
	# Rejected on whiffed light
	s = _fight(4000)
	s.fighters[0].ki = 100
	s = _go(s, I.LIGHT)
	s = _go(s, 0, 0, 7)
	assert_eq(s.fighters[0].connected, 0, "light whiffed")
	s = _go(s, I.CHARGE)
	s = _go(s, 0, 0, 2)
	assert_eq(s.fighters[0].action, A.ATTACK, "whiffed light refuses kime prime cancel")
	assert_eq([s.fighters[0].ki, s.fighters[0].kime_primed], [100, 0], "whiffed light spends no Focus")
	return true


## Steps until the first `&"hit"` event is recorded, returning the exact impact state.
func _until_hit(s: GameState, max_ticks: int = 120) -> GameState:
	for t in max_ticks:
		s = _go(s, 0)
		if _events.has(&"hit"):
			return s
	return s


func test_kime_strike_heavy_throw_tech_and_guardrail() -> bool:
	# Helper to compare a primed vs unprimed move at exact impact tick
	var cases := [
		["heavy", 1300, [0, 1], 0, I.HEAVY, 70, 98, 7, 13],
		["heavy_f", 1300, [0, 1], 0, I.FORWARD | I.HEAVY, 80, 112, 9, 15],
		["throw", 1300, [0, 1], 0, I.THROW, 120, 168, 8, 14],
		["ren_fang", 1300, [0, 1], 100, I.TECH_3, 100, 140, 10, 16],
		["ren_burst", 2500, [0, 1], 200, I.TECH_2, 130, 182, 9, 15],
	]
	for c: Array in cases:
		var label: String = c[0]
		var gap: int = c[1]
		var chars: Array = c[2]
		var tech_cost: int = c[3]
		var btn: int = c[4]
		var base_dmg: int = c[5]
		var kime_dmg: int = c[6]
		var base_hs: int = c[7]
		var kime_hs: int = c[8]
		# Unprimed baseline
		var base := _fight(gap, chars)
		base.fighters[0].ki = tech_cost
		base = _go(base, btn)
		base = _until_hit(base)
		var base_vel := [base.fighters[1].vel_x, base.fighters[1].vel_y, base.fighters[1].vel_z]
		assert_eq(1000 - base.fighters[1].health, base_dmg, label + " baseline damage")
		assert_eq(base.hitstop, base_hs, label + " baseline hitstop")
		assert_eq(_events.count(&"kime_hit"), 0, label + " baseline emits no kime_hit")
		# Primed Kime Strike
		var ks := _fight(gap, chars)
		ks.fighters[0].ki = 100 + tech_cost
		ks = _go(ks, I.CHARGE)
		ks = _go(ks, 0, 0, 8) # finish prime flash
		assert_eq(ks.fighters[0].action, A.IDLE, label + " ready after prime flash")
		_events.clear()
		_raw_events.clear()
		ks = _go(ks, btn)
		ks = _until_hit(ks)
		var kime_vel := [ks.fighters[1].vel_x, ks.fighters[1].vel_y, ks.fighters[1].vel_z]
		assert_eq(1000 - ks.fighters[1].health, kime_dmg, label + " kime +40% damage")
		assert_eq(ks.hitstop, kime_hs, label + " kime +6 hitstop")
		assert_eq(kime_vel, base_vel, label + " kime knockback matches non-kime exactly")
		assert_eq(ks.fighters[0].kime_primed, 0, label + " consumes kime_primed")
		var kh := _raw_events.filter(func(e: Dictionary) -> bool: return e.type == &"kime_hit")
		assert_eq(kh.size(), 1, label + " emits kime_hit")
		if kh.size() > 0:
			assert_eq([kh[0].who, kh[0].damage, kh[0].has("pos")], [0, kime_dmg, true],
				label + " kime_hit payload")
	# Projectile tech pool_shot: consumes kime_primed on spawn and carries kime flag in flight
	var ps := _fight(3000, [0, 1])
	var m_shot := FighterModifiers.new()
	m_shot.techs = ["pool_shot", "", ""]
	ps.mods = [m_shot, FighterModifiers.new()]
	ps.fighters[0].ki = 200
	ps = _go(ps, I.CHARGE)
	ps = _go(ps, 0, 0, 8)
	_events.clear()
	_raw_events.clear()
	ps = _go(ps, I.TECH_1)
	for t in 15:
		ps = _go(ps, 0)
		if ps.projectiles[0] != 0:
			break
	assert_eq(ps.projectiles[0] != 0, true, "pool_shot projectile spawned")
	assert_eq(ps.projectiles[9], 1, "pool_shot carries kime=1 in flight")
	assert_eq(ps.fighters[0].kime_primed, 0, "projectile spawn consumes kime_primed")
	ps = _until_hit(ps)
	assert_eq(1000 - ps.fighters[1].health, 84, "kime pool_shot deals 60*140/100=84 damage")
	assert_eq(ps.hitstop, 12, "kime pool_shot deals 6+6=12 hitstop")
	assert_eq(_events.count(&"kime_hit"), 1, "kime pool_shot emits kime_hit")
	# Light normal does NOT consume kime_primed
	var s := _fight(1300)
	s.fighters[0].ki = 100
	s = _go(s, I.CHARGE)
	s = _go(s, 0, 0, 8)
	_events.clear()
	s = _go(s, I.LIGHT)
	s = _until_hit(s)
	assert_eq(1000 - s.fighters[1].health, 30, "light deals normal damage while primed")
	assert_eq(s.fighters[0].kime_primed > 100, true, "light does not consume kime_primed")
	assert_eq(_events.count(&"kime_hit"), 0, "light emits no kime_hit")
	# Super does NOT consume kime_primed
	s = _fight(1300)
	var well := FighterModifiers.new()
	well.max_ki_bonus = 100
	s.mods = [well, FighterModifiers.new()]
	s.fighters[0].ki = 400
	s = _go(s, I.CHARGE)
	s = _go(s, 0, 0, 8)
	_events.clear()
	s = _go(s, I.TECH_1 | I.TECH_2)
	s = _go(s, 0, 0, 160)
	assert_eq(_events.has(&"super"), true, "super activated while primed")
	assert_eq(_events.count(&"kime_hit"), 0, "super does not trigger kime_hit")
	assert_eq(s.fighters[0].kime_primed > 0, true, "super does not consume kime_primed")
	# Pure utility techs (ren_step teleport, ct_stance) do NOT consume kime_primed
	s = _fight(3000, [0, 1])
	s.fighters[0].ki = 200
	s = _go(s, I.CHARGE)
	s = _go(s, 0, 0, 8)
	s = _go(s, I.TECH_1) # ren_step teleport
	s = _go(s, 0, 0, 20)
	assert_eq(s.fighters[0].kime_primed > 100, true, "teleport utility tech does not consume kime_primed")
	s = _fight(3000, [3, 0])
	s.fighters[0].ki = 200
	s = _go(s, I.CHARGE)
	s = _go(s, 0, 0, 8)
	s = _go(s, I.TECH_1) # ct_stance
	s = _go(s, 0, 0, 50)
	assert_eq(s.fighters[0].kime_primed > 70, true, "counter stance utility tech does not consume kime_primed")
	# Whiffed melee heavy does NOT waste kime_primed
	s = _fight(4000)
	s.fighters[0].ki = 100
	s = _go(s, I.CHARGE)
	s = _go(s, 0, 0, 8)
	s = _go(s, I.HEAVY)
	s = _go(s, 0, 0, 45)
	assert_eq(s.fighters[0].action, A.IDLE, "whiffed heavy recovered")
	assert_eq(s.fighters[0].kime_primed > 80, true, "whiffed heavy preserves kime_primed")
	return true


func test_kime_multihit_mei_rush() -> bool:
	# Unprimed mei_rush baseline: 3 hits (48, 48, 70 = 166), hitstops (4, 4, 10)
	var base := _fight(1300, [1, 0])
	base.fighters[0].ki = 200
	base = _go(base, I.TECH_2)
	var base_hs: Array[int] = []
	for t in 80:
		var before := _events.count(&"hit")
		base = _go(base, 0)
		if _events.count(&"hit") > before:
			base_hs.append(base.hitstop)
	assert_eq(base_hs, [4, 4, 10] as Array[int], "baseline mei_rush per-hit hitstops")
	assert_eq(1000 - base.fighters[1].health, 166, "baseline mei_rush total damage (48+48+70)")
	assert_eq(_events.count(&"kime_hit"), 0, "baseline mei_rush emits no kime_hit")
	# Primed Kime mei_rush: all 3 hits deal +40% (67, 67, 98 = 232),
	# but +6 hitstop and kime_hit emit ONLY once (on hit 1).
	var ks := _fight(1300, [1, 0])
	ks.fighters[0].ki = 300
	ks = _go(ks, I.CHARGE)
	ks = _go(ks, 0, 0, 8)
	_events.clear()
	_raw_events.clear()
	ks = _go(ks, I.TECH_2)
	var kime_hs: Array[int] = []
	var hit_dmgs: Array[int] = []
	for t in 90:
		var before := _raw_events.size()
		ks = _go(ks, 0)
		for k in range(before, _raw_events.size()):
			if _raw_events[k].type == &"hit":
				hit_dmgs.append(_raw_events[k].damage)
				kime_hs.append(ks.hitstop)
	assert_eq(hit_dmgs, [67, 67, 98] as Array[int], "kime mei_rush applies +40% damage to all 3 hits")
	assert_eq(1000 - ks.fighters[1].health, 232, "kime mei_rush total damage (67+67+98)")
	assert_eq(kime_hs, [10, 4, 10] as Array[int], "kime mei_rush applies +6 hitstop only on first connecting hit")
	assert_eq(_events.count(&"kime_hit"), 1, "kime mei_rush emits kime_hit exactly once")
	assert_eq([ks.fighters[0].kime_primed, ks.fighters[0].kime_strike], [0, 0],
		"kime mei_rush consumes kime_primed and clears latch")
	return true


func _until_event(s: GameState, target: StringName, b_input: int = 0, max_ticks: int = 120) -> GameState:
	for t in max_ticks:
		s = _go(s, 0, b_input)
		if _events.has(target):
			return s
	return s


func test_guard_shatter_melee_and_projectile() -> bool:
	# Blocked Kime melee strikes (heavy, heavy_f) trigger Guard Shatter with less pushback than normal block
	for pair: Array in [["heavy", I.HEAVY], ["heavy_f", I.FORWARD | I.HEAVY]]:
		var label: String = pair[0]
		var btn: int = pair[1]
		# Normal block baseline
		var nb := _fight(1300)
		nb = _go(nb, 0, I.BLOCK, 8)
		nb = _go(nb, btn, I.BLOCK)
		nb = _until_event(nb, &"block", I.BLOCK)
		var normal_push := nb.fighters[1].vel_x
		assert_eq(nb.fighters[1].action, A.BLOCKSTUN, label + " normal block enters BLOCKSTUN")
		# Kime Strike into held block -> Guard Shatter
		var gs := _fight(1300)
		gs.fighters[0].ki = 100
		gs = _go(gs, I.CHARGE, I.BLOCK)
		gs = _go(gs, 0, I.BLOCK, 8)
		_events.clear()
		_raw_events.clear()
		gs = _go(gs, btn, I.BLOCK)
		gs = _until_event(gs, &"guard_shatter", I.BLOCK, 40)
		assert_eq(gs.fighters[1].action, A.HITSTUN, label + " guard shatter enters HITSTUN")
		assert_eq(gs.fighters[1].stun, 28, label + " guard shatter stun is 28 ticks")
		assert_eq(gs.fighters[1].health, 1000, label + " guard shatter deals no direct damage")
		assert_eq(gs.fighters[0].kime_primed, 0, label + " guard shatter consumes kime_primed")
		assert_eq(gs.fighters[1].vel_x < normal_push, true,
			label + " guard shatter pushback (%d) < normal block (%d)" % [gs.fighters[1].vel_x, normal_push])
		assert_eq(_events.count(&"block"), 0, label + " guard shatter does not emit block")
		assert_eq(_events.count(&"just_guard"), 0, label + " guard shatter does not emit just_guard")
		var evs := _raw_events.filter(func(e: Dictionary) -> bool: return e.type == &"guard_shatter")
		assert_eq(evs.size(), 1, label + " emits guard_shatter once")
		if evs.size() > 0:
			assert_eq([evs[0].who, evs[0].has("pos")], [1, true], label + " guard_shatter payload")
	# Guard Shatter beats Just Guard timing (block held only 2 ticks on impact)
	var jg := _fight(1300)
	jg.fighters[0].ki = 100
	jg = _go(jg, I.CHARGE)
	jg = _go(jg, 0, 0, 8)
	_events.clear()
	_raw_events.clear()
	jg = _go(jg, I.HEAVY)
	jg = _go(jg, 0, 0, 13)
	jg = _go(jg, 0, I.BLOCK, 2) # heavy hits on tick 16, block held 2 ticks (Just Guard window)
	assert_eq(jg.fighters[1].action, A.HITSTUN, "kime strike shatters even on just-guard timing")
	assert_eq(jg.fighters[1].stun, 28, "just-guard timing still suffers 28-tick stagger")
	assert_eq(jg.fighters[1].ki, 0, "shattered guard grants no just-guard Focus")
	assert_eq(_events.count(&"guard_shatter"), 1, "guard_shatter emitted over just_guard")
	assert_eq(_events.count(&"just_guard"), 0, "just_guard suppressed by guard shatter")
	# Blocked Kime projectile (ren_burst) triggers Guard Shatter with reduced pushback
	var nb_p := _fight(2500)
	nb_p.fighters[0].ki = 200
	nb_p = _go(nb_p, 0, I.BLOCK, 8)
	nb_p = _go(nb_p, I.TECH_2, I.BLOCK)
	nb_p = _until_event(nb_p, &"block", I.BLOCK)
	var proj_normal_push := nb_p.fighters[1].vel_x
	var gs_p := _fight(2500)
	gs_p.fighters[0].ki = 300
	gs_p = _go(gs_p, I.CHARGE, I.BLOCK)
	gs_p = _go(gs_p, 0, I.BLOCK, 8)
	_events.clear()
	_raw_events.clear()
	gs_p = _go(gs_p, I.TECH_2, I.BLOCK)
	gs_p = _until_event(gs_p, &"guard_shatter", I.BLOCK)
	assert_eq(gs_p.fighters[1].action, A.HITSTUN, "kime projectile guard shatter enters HITSTUN")
	assert_eq(gs_p.fighters[1].stun, 28, "kime projectile guard shatter stun is 28")
	assert_eq(gs_p.fighters[1].health, 1000, "kime projectile guard shatter deals 0 chip")
	assert_eq(gs_p.fighters[1].vel_x < proj_normal_push, true,
		"kime projectile shatter pushback (%d) < normal (%d)" % [gs_p.fighters[1].vel_x, proj_normal_push])
	assert_eq(_events.count(&"guard_shatter"), 1, "kime projectile emits guard_shatter")
	return true


func _after_perfect_dodge(chars: Array = [0, 0]) -> GameState:
	var s := _fight(1300, chars)
	s = _go(s, I.HEAVY)
	s = _go(s, 0, 0, 9)
	s = _go(s, 0, I.BLOCK | I.LEFT)
	for t in 15:
		s = _go(s, 0, I.BLOCK)
		if _events.has(&"perfect"):
			return s
	return s


func _after_just_guard(chars: Array = [0, 0]) -> GameState:
	var s := _fight(1300, chars)
	s = _go(s, I.HEAVY)
	s = _go(s, 0, 0, 13)
	s = _go(s, 0, I.BLOCK, 2)
	return s


func test_read_kime_perfect_dodge_and_just_guard() -> bool:
	# 1. Perfect Dodge grants 20-tick kime_read, paused during A.DODGE, lands free Kime Heavy with Focus < 100
	var s := _after_perfect_dodge([0, 0])
	assert_eq(_events.has(&"perfect"), true, "perfect dodge triggered")
	assert_eq(s.fighters[1].kime_read, 20, "perfect dodge grants 20-tick kime_read")
	assert_eq(s.fighters[1].ki, 60, "perfect dodge Focus is 60 (< 100)")
	for t in 40:
		if s.fighters[1].action == A.IDLE:
			break
		s = _go(s, 0)
	assert_eq(s.fighters[1].action, A.IDLE, "dodger returned to idle")
	assert_eq(s.fighters[1].kime_read, 20, "kime_read paused during hitstop and A.DODGE")
	# Move close so counter-heavy connects cleanly
	s.fighters[0].pos_x = -500
	s.fighters[0].pos_z = 0
	s.fighters[1].pos_x = 500
	s.fighters[1].pos_z = 0
	_events.clear()
	_raw_events.clear()
	s = _go(s, 0, I.HEAVY)
	s = _until_hit(s)
	assert_eq(1000 - s.fighters[0].health, 98, "perfect dodge read kime heavy deals +40% (98)")
	assert_eq(s.fighters[1].ki, 80, "read kime spent 0 Focus (60 + 20 heavy gain)")
	assert_eq(s.fighters[1].kime_read, 0, "read kime consumed on hit")
	var kh := _raw_events.filter(func(e: Dictionary) -> bool: return e.type == &"kime_hit")
	assert_eq(kh.size(), 1, "perfect dodge read kime emits kime_hit")
	if kh.size() > 0:
		assert_eq([kh[0].who, kh[0].damage], [1, 98], "perfect dodge read kime_hit who is P1")
	# 2. Perfect Dodge -> Read Kime Throw started on tick 20 (last actionable tick) still latches across startup
	s = _after_perfect_dodge([0, 0])
	for t in 40:
		if s.fighters[1].action == A.IDLE:
			break
		s = _go(s, 0)
	s = _go(s, 0, 0, 19) # 19 actionable ticks pass -> 1 tick left
	assert_eq(s.fighters[1].kime_read, 1, "1 tick of kime_read left on actionable tick 20")
	s.fighters[0].pos_x = -450
	s.fighters[0].pos_z = 0
	s.fighters[1].pos_x = 450
	s.fighters[1].pos_z = 0
	_events.clear()
	s = _go(s, 0, I.THROW)
	assert_eq(s.fighters[1].kime_strike, 2, "read kime latched onto throw on tick 20")
	s = _until_hit(s)
	assert_eq(1000 - s.fighters[0].health, 168, "latched read kime throw deals 168 damage")
	assert_eq(_events.count(&"kime_hit"), 1, "latched read kime throw emits kime_hit")
	# 3. Perfect Dodge -> Read Kime Technique (ren_fang, costs 100, no extra 100 Kime cost)
	s = _after_perfect_dodge([0, 0])
	for t in 40:
		if s.fighters[1].action == A.IDLE:
			break
		s = _go(s, 0)
	s.fighters[1].ki = 100
	s.fighters[0].pos_x = -450
	s.fighters[0].pos_z = 0
	s.fighters[1].pos_x = 450
	s.fighters[1].pos_z = 0
	_events.clear()
	s = _go(s, 0, I.TECH_3)
	s = _until_hit(s)
	assert_eq(1000 - s.fighters[0].health, 140, "read kime ren_fang deals 140 damage")
	assert_eq(s.fighters[1].ki, 0, "read kime tech spends only tech cost")
	assert_eq(_events.count(&"kime_hit"), 1, "read kime tech emits kime_hit")
	# 4. Just Guard grants 20-tick kime_read, paused during A.BLOCKSTUN, lands free Kime Heavy on tick 20
	s = _after_just_guard([0, 0])
	assert_eq(_events.has(&"just_guard"), true, "just guard triggered")
	assert_eq(s.fighters[1].kime_read, 20, "just guard grants 20-tick kime_read")
	assert_eq(s.fighters[1].ki, 35, "just guard Focus is 35 (< 100)")
	for t in 30:
		if s.fighters[1].action == A.IDLE:
			break
		s = _go(s, 0)
	assert_eq(s.fighters[1].action, A.IDLE, "just-guard defender exited BLOCKSTUN to IDLE")
	assert_eq(s.fighters[1].kime_read, 20, "kime_read paused during hitstop and A.BLOCKSTUN")
	s = _go(s, 0, 0, 19)
	assert_eq(s.fighters[1].kime_read, 1, "just guard gives full 20 actionable ticks")
	s.fighters[0].pos_x = -500
	s.fighters[1].pos_x = 500
	_events.clear()
	s = _go(s, 0, I.HEAVY)
	s = _until_hit(s)
	assert_eq(1000 - s.fighters[0].health, 98, "just guard read kime heavy deals 98 damage with Focus < 100")
	assert_eq(_events.count(&"kime_hit"), 1, "just guard read kime emits kime_hit")
	# Waiting 20 actionable ticks expires kime_read -> tick 21 heavy is normal (70 dmg)
	s = _after_just_guard([0, 0])
	for t in 30:
		if s.fighters[1].action == A.IDLE:
			break
		s = _go(s, 0)
	s = _go(s, 0, 0, 20)
	assert_eq(s.fighters[1].kime_read, 0, "kime_read expires after 20 actionable ticks")
	s.fighters[0].pos_x = -500
	s.fighters[1].pos_x = 500
	_events.clear()
	s = _go(s, 0, I.HEAVY)
	s = _until_hit(s)
	assert_eq(1000 - s.fighters[0].health, 70, "expired kime_read deals normal heavy damage")
	assert_eq(_events.count(&"kime_hit"), 0, "expired kime_read emits no kime_hit")
	# 5. Free Read Kime is preferred over paid Kime Prime when both are active
	s = _fight(1300, [0, 0])
	s.fighters[1].ki = 100
	s = _go(s, 0, I.CHARGE)
	s = _go(s, 0, 0, 8)
	assert_eq(s.fighters[1].kime_primed > 130, true, "P1 has paid kime_primed active")
	s = _go(s, I.HEAVY)
	s = _go(s, 0, 0, 13)
	s = _go(s, 0, I.BLOCK, 2) # P1 Just Guards while already kime_primed
	assert_eq(s.fighters[1].kime_read, 20, "P1 also gained free kime_read")
	assert_eq(s.fighters[1].kime_primed > 100, true, "P1 still has paid kime_primed")
	for t in 30:
		if s.fighters[1].action == A.IDLE:
			break
		s = _go(s, 0)
	s.fighters[0].pos_x = -500
	s.fighters[1].pos_x = 500
	_events.clear()
	s = _go(s, 0, I.HEAVY)
	s = _until_hit(s)
	assert_eq(1000 - s.fighters[0].health, 98, "combined read+primed heavy lands as kime strike")
	assert_eq(s.fighters[1].kime_read, 0, "free kime_read consumed first")
	assert_eq(s.fighters[1].kime_primed > 50, true, "paid kime_primed preserved when kime_read was active")
	return true


func test_kime_serialization_and_round_reset() -> bool:
	# 1. Serialize/deserialize while primed and mid-startup of a Kime Heavy
	var s := _fight(1300)
	s.fighters[0].ki = 100
	s = _go(s, I.CHARGE)
	s = _go(s, 0, 0, 8)
	s = _go(s, I.HEAVY)
	s = _go(s, 0, 0, 5)
	assert_eq(s.fighters[0].kime_primed > 0, true, "primed before serialize")
	assert_eq(s.fighters[0].kime_strike, 1, "latched kime_strike before serialize")
	var copy := GameState.deserialize(s.serialize())
	assert_eq(copy.hash_hex(), s.hash_hex(), "primed + latched hash matches")
	assert_eq([copy.fighters[0].kime_primed, copy.fighters[0].kime_strike],
		[s.fighters[0].kime_primed, s.fighters[0].kime_strike], "kime fields preserved")
	s = _go(s, 0, 0, 20)
	copy = _go(copy, 0, 0, 20)
	assert_eq(copy.hash_hex(), s.hash_hex(), "post-impact hash matches after deserialize")
	assert_eq(copy.fighters[1].health, 902, "deserialized latched heavy still deals 98 kime damage")
	# 2. Serialize/deserialize with a Kime projectile in flight (both hit and guard shatter)
	for defend_btn: int in [0, I.BLOCK]:
		var p := _fight(3000)
		p.fighters[0].ki = 300
		p = _go(p, I.CHARGE, defend_btn)
		p = _go(p, 0, defend_btn, 8)
		p = _go(p, I.TECH_2, defend_btn)
		for t in 30:
			p = _go(p, 0, defend_btn)
			if p.projectiles[0] != 0:
				break
		assert_eq(p.projectiles[9], 1, "kime projectile in flight (def %d)" % defend_btn)
		var p_copy := GameState.deserialize(p.serialize())
		assert_eq(p_copy.hash_hex(), p.hash_hex(), "in-flight kime projectile hash matches")
		assert_eq(p_copy.projectiles[9], 1, "deserialized projectile keeps kime=1")
		p = _go(p, 0, defend_btn, 30)
		_events.clear()
		p_copy = _go(p_copy, 0, defend_btn, 30)
		assert_eq(p_copy.hash_hex(), p.hash_hex(), "kime projectile resolution hash matches (def %d)" % defend_btn)
		if defend_btn == 0:
			assert_eq(p_copy.fighters[1].health, 818, "deserialized kime projectile deals 182 damage")
			assert_eq(_events.count(&"kime_hit"), 1, "deserialized kime projectile emits kime_hit")
		else:
			assert_eq(_events.count(&"guard_shatter"), 1, "deserialized kime projectile triggers guard_shatter")
	# 3. Serialize/deserialize while kime_read > 0
	var r := _after_just_guard([0, 0])
	var r_copy := GameState.deserialize(r.serialize())
	assert_eq(r_copy.hash_hex(), r.hash_hex(), "kime_read hash matches")
	assert_eq(r_copy.fighters[1].kime_read, 20, "deserialized kime_read preserved")
	# 4. Kime fields reset cleanly on new round
	var rn := _fight(4000)
	rn.fighters[0].kime_primed = 120
	rn.fighters[0].kime_read = 15
	rn.fighters[0].kime_strike = 1
	rn.fighters[1].health = 0
	rn = _go(rn, 0, 0, Sim.ROUND_END_TICKS + 40)
	assert_eq([rn.fighters[0].kime_primed, rn.fighters[0].kime_read, rn.fighters[0].kime_strike],
		[0, 0, 0], "kime state resets between rounds")
	return true


func test_ai_no_passive_charge() -> bool:
	# 1. Long range (dist > 3400): AI never presses/holds I.CHARGE to passively build Focus.
	var long_range_charges := 0
	for p in AIController.PERSONALITIES.size():
		for kit in [0, 2]: # Ren and Goro (Goro previously had style charge weight)
			var s := _fight(5600, [kit, 0])
			s.fighters[0].ki = 50
			var ai := AIController.new()
			ai.fighter_index = 0
			ai.difficulty = AIController.Difficulty.NORMAL
			ai.personality = p
			ai.rng = 100 + p * 17 + kit * 5
			for t in 180:
				# Keep fighters past 3400 mm so AI stays in long-range neutral
				if Sim._dist(s.fighters[0], s.fighters[1]) < 4000:
					s.fighters[0].pos_x = -2600
					s.fighters[1].pos_x = 2600
				var inp := ai.decide(s)
				if inp.held(I.CHARGE):
					long_range_charges += 1
				var frames: Array[InputFrame] = [inp, I.new(0)]
				s = Sim.step(s, frames)
	assert_eq(long_range_charges, 0, "AI never charges passively at long range (dist > 3400)")
	# 2. Opponent knocked down at range: AI never holds I.CHARGE passively.
	var kd_charges := 0
	for seed in 8:
		var s := _fight(4400, [seed % 4, 0])
		s.fighters[0].ki = 50
		s.fighters[1].action = A.KNOCKDOWN
		var ai := AIController.new()
		ai.fighter_index = 0
		ai.difficulty = seed % 3
		ai.personality = seed % AIController.PERSONALITIES.size()
		ai.rng = 500 + seed * 19
		for t in 60:
			var inp := ai.decide(s)
			if inp.held(I.CHARGE):
				kd_charges += 1
			var frames: Array[InputFrame] = [inp, I.new(0)]
			s = Sim.step(s, frames)
	assert_eq(kd_charges, 0, "AI never holds I.CHARGE passively during opponent knockdown")
	return true


func test_ai_purposeful_kime_prime() -> bool:
	# 1. Guard pressure: Hard AI primes Kime (single tap) against a blocking opponent and shatters guard.
	var guard_primes := 0
	var guard_shatters := 0
	var held_charge_ticks := 0
	for seed in 8:
		var s := _fight(1300, [0, 0])
		s.fighters[0].ki = 150
		# Let opponent establish block so AI's reaction-delayed history sees A.BLOCK
		s = _go(s, 0, I.BLOCK, 12)
		var ai := AIController.new()
		ai.fighter_index = 0
		ai.difficulty = AIController.Difficulty.HARD
		ai.rng = 300 + seed * 29
		var prev_charge := false
		var saw_prime := false
		var saw_shatter := false
		for t in 80:
			var inp := ai.decide(s)
			if s.hitstop == 0 and s.freeze == 0:
				var cur_charge := inp.held(I.CHARGE)
				if cur_charge and prev_charge:
					held_charge_ticks += 1
				prev_charge = cur_charge
			var frames: Array[InputFrame] = [inp, I.new(I.BLOCK)]
			s = Sim.step(s, frames)
			for e in s.events:
				if e.type == &"kime_prime" and e.who == 0:
					saw_prime = true
				elif e.type == &"guard_shatter" and e.who == 1:
					saw_shatter = true
		if saw_prime:
			guard_primes += 1
		if saw_shatter:
			guard_shatters += 1
	assert_eq(held_charge_ticks, 0, "Kime Prime is always a single tap, never held")
	assert_eq(guard_primes >= 5, true, "Hard AI primes Kime against blocking opponent (%d/8)" % guard_primes)
	assert_eq(guard_shatters >= 4, true, "Hard AI follows Kime Prime into Guard Shatter (%d/8)" % guard_shatters)

	# 2. Light-hit cancel: Hard AI cancels a connected light hit into Kime Prime + Kime Strike.
	var light_cancel_primes := 0
	var light_cancel_hits := 0
	for seed in 8:
		var s := _fight(950, [0, 0])
		s.fighters[0].ki = 150
		s = _go(s, I.LIGHT)
		for t in 15:
			if s.fighters[0].connected == 1 and s.hitstop == 0:
				break
			s = _go(s, 0)
		var ai := AIController.new()
		ai.fighter_index = 0
		ai.difficulty = AIController.Difficulty.HARD
		ai.personality = 1 # Aggressive
		ai.rng = 700 + seed * 37
		var canceled_from_light := false
		var landed_kime := false
		for t in 60:
			var was_light := s.fighters[0].action == A.ATTACK and s.fighters[0].connected == 1
			var inp := ai.decide(s)
			var frames: Array[InputFrame] = [inp, I.new(0)]
			s = Sim.step(s, frames)
			for e in s.events:
				if e.type == &"kime_prime" and e.who == 0 and was_light:
					canceled_from_light = true
				elif e.type == &"kime_hit" and e.who == 0:
					landed_kime = true
		if canceled_from_light:
			light_cancel_primes += 1
		if landed_kime:
			light_cancel_hits += 1
	assert_eq(light_cancel_primes >= 4, true, "Hard AI cancels connected light into Kime Prime (%d/8)" % light_cancel_primes)
	assert_eq(light_cancel_hits >= 4, true, "Hard AI converts light-cancel Kime Prime into Kime Strike (%d/8)" % light_cancel_hits)

	# 3. Difficulty scaling: Hard AI primes decisively more often than Easy AI against a blocker.
	var primes_by_diff := [0, 0]
	for idx in 2:
		var diff: int = [AIController.Difficulty.EASY, AIController.Difficulty.HARD][idx]
		for seed in 12:
			var s := _fight(1300, [0, 0])
			s.fighters[0].ki = 150
			s = _go(s, 0, I.BLOCK, 30)
			var ai := AIController.new()
			ai.fighter_index = 0
			ai.difficulty = diff
			ai.rng = 900 + seed * 41
			for t in 45:
				var inp := ai.decide(s)
				var frames: Array[InputFrame] = [inp, I.new(I.BLOCK)]
				s = Sim.step(s, frames)
				var primed := false
				for e in s.events:
					if e.type == &"kime_prime" and e.who == 0:
						primed = true
				if primed:
					primes_by_diff[idx] += 1
					break
	assert_eq(primes_by_diff[1] > primes_by_diff[0], true,
		"Hard AI primes more than Easy AI (%d vs %d)" % [primes_by_diff[1], primes_by_diff[0]])
	return true


func test_ai_kime_prime_before_throw_and_close_neutral() -> bool:
	# 1. Against a blocking opponent at close range, Hard Opportunist AI can Kime Prime -> Throw (kime_hit via grab).
	var kime_throws := 0
	for seed in 8:
		var s := _fight(1150, [0, 0])
		s.fighters[0].ki = 150
		s = _go(s, 0, I.BLOCK, 12)
		var ai := AIController.new()
		ai.fighter_index = 0
		ai.difficulty = AIController.Difficulty.HARD
		ai.personality = 4 # Opportunist (high throw weight)
		ai.rng = 1700 + seed * 31
		var saw_prime := false
		var saw_grab := false
		var saw_kime_hit := false
		for t in 120:
			var inp := ai.decide(s)
			var frames: Array[InputFrame] = [inp, I.new(I.BLOCK)]
			s = Sim.step(s, frames)
			for e in s.events:
				if e.type == &"kime_prime" and e.who == 0:
					saw_prime = true
				elif e.type == &"grab" and e.who == 0 and saw_prime:
					saw_grab = true
				elif e.type == &"kime_hit" and e.who == 0 and saw_grab:
					saw_kime_hit = true
		if saw_kime_hit:
			kime_throws += 1
	assert_eq(kime_throws >= 3, true, "Hard Opportunist AI primes Kime before Throw against blocker (%d/8)" % kime_throws)
	# 2. Close-range neutral (non-blocking opponent): Hard AI can Kime Prime -> Heavy/Throw directly.
	var neutral_primes := 0
	var neutral_kime_hits := 0
	for seed in 16:
		var s := _fight(1150, [0, 0])
		s.fighters[0].ki = 150
		var ai := AIController.new()
		ai.fighter_index = 0
		ai.difficulty = AIController.Difficulty.HARD
		ai.rng = 2100 + seed * 37
		var saw_neutral_prime := false
		var saw_kime_hit := false
		for t in 100:
			var was_idle := s.fighters[0].action == A.IDLE
			var inp := ai.decide(s)
			var frames: Array[InputFrame] = [inp, I.new(0)]
			s = Sim.step(s, frames)
			for e in s.events:
				if e.type == &"kime_prime" and e.who == 0 and was_idle:
					saw_neutral_prime = true
				elif e.type == &"kime_hit" and e.who == 0 and saw_neutral_prime:
					saw_kime_hit = true
		if saw_neutral_prime:
			neutral_primes += 1
		if saw_kime_hit:
			neutral_kime_hits += 1
	assert_eq(neutral_primes >= 3, true, "Hard AI primes Kime in close-range neutral (%d/16)" % neutral_primes)
	assert_eq(neutral_kime_hits >= 2, true, "Hard AI converts close-range neutral Kime Prime (%d/16)" % neutral_kime_hits)
	return true


func _scan_ai_kime_converts(setup: Callable, ai_index: int, base_seed: int, stride: int,
		runs: int = 6) -> Array[int]:
	var converts := 0
	var charges := 0
	for seed in runs:
		var s: GameState = setup.call()
		var ai := AIController.new()
		ai.fighter_index = ai_index
		ai.difficulty = AIController.Difficulty.HARD
		ai.rng = base_seed + seed * stride
		var hit_kime := false
		for t in 80:
			var inp := ai.decide(s)
			if inp.held(I.CHARGE):
				charges += 1
			var frames: Array[InputFrame] = [I.new(0), I.new(0)]
			frames[ai_index] = inp
			s = Sim.step(s, frames)
			for e in s.events:
				if e.type == &"kime_hit" and e.who == ai_index:
					hit_kime = true
		if hit_kime:
			converts += 1
	return [converts, charges]


func test_ai_converts_read_kime_and_primed() -> bool:
	# 1. Free Read Kime after Just Guard (ki == 35 < 100): Hard AI converts immediately into Kime Strike,
	# even if it was mid-block plan, and never presses I.CHARGE.
	var jg := _scan_ai_kime_converts(func() -> GameState:
		var s := _after_just_guard([0, 0])
		s.fighters[0].pos_x = -500
		s.fighters[1].pos_x = 500
		return s, 1, 1100, 31)
	assert_eq(jg[1], 0, "Just Guard Read Kime never presses I.CHARGE")
	assert_eq(jg[0], 6, "Hard AI converts every Just Guard Read Kime into Kime Strike (%d/6)" % jg[0])

	# 2. Free Read Kime after Perfect Dodge (ki == 60 < 100): Hard AI converts into Kime Strike.
	var pd := _scan_ai_kime_converts(func() -> GameState:
		var s := _after_perfect_dodge([0, 0])
		s.fighters[0].pos_x = -500
		s.fighters[0].pos_z = 0
		s.fighters[1].pos_x = 500
		s.fighters[1].pos_z = 0
		return s, 1, 1300, 43)
	assert_eq(pd[1], 0, "Perfect Dodge Read Kime never presses I.CHARGE")
	assert_eq(pd[0], 6, "Hard AI converts every Perfect Dodge Read Kime into Kime Strike (%d/6)" % pd[0])

	# 3. Already paid-primed (kime_primed > 0, ki == 0): Hard AI prioritizes converting into Kime Strike.
	var primed := _scan_ai_kime_converts(func() -> GameState:
		var s := _fight(1200, [0, 0])
		s.fighters[0].kime_primed = 100
		s.fighters[0].ki = 0
		return s, 0, 1500, 47)
	assert_eq(primed[0] >= 5, true, "Hard AI prioritizes converting kime_primed into Kime Strike (%d/6)" % primed[0])
	return true
