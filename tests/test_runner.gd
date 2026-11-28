# godot --headless --path . --script res://tests/test_runner.gd
extends SceneTree

const TESTS := [
	"test_serialize_roundtrip",
	"test_rng_deterministic",
	"test_replay_hash_10000_ticks",
	"test_jump_lands",
]

var passed := 0
var failed := 0


func _initialize() -> void:
	for t: String in TESTS:
		if call(t) != true:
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


## Seeded pseudo-random input stream so replays are reproducible.
func _make_inputs(seed: int, ticks: int) -> Array:
	var out := []
	var r := seed
	for i in ticks:
		r = SimRng.next(r)
		var a := r & 0x1FFF
		r = SimRng.next(r)
		var b := r & 0x1FFF
		out.append([a, b])
	return out


func _run(seed: int, inputs: Array) -> GameState:
	var s := GameState.create(seed)
	for pair: Array in inputs:
		var frame: Array[InputFrame] = [InputFrame.new(pair[0]), InputFrame.new(pair[1])]
		s = Sim.step(s, frame)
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
	var h1 := _run(1, inputs).hash_hex()
	var h2 := _run(1, inputs).hash_hex()
	assert_eq(h1, h2, "replay hash after 10000 ticks")
	# Save mid-match, load, and continue: must match an uninterrupted run.
	var s := GameState.create(1)
	for i in 5000:
		var f: Array[InputFrame] = [InputFrame.new(inputs[i][0]), InputFrame.new(inputs[i][1])]
		s = Sim.step(s, f)
	s = GameState.deserialize(s.serialize())
	for i in range(5000, 10000):
		var f: Array[InputFrame] = [InputFrame.new(inputs[i][0]), InputFrame.new(inputs[i][1])]
		s = Sim.step(s, f)
	assert_eq(s.hash_hex(), h1, "save/load mid-replay hash")
	return true


func test_jump_lands() -> bool:
	var s := GameState.create(1)
	var jump: Array[InputFrame] = [InputFrame.new(InputFrame.JUMP), InputFrame.new()]
	var none: Array[InputFrame] = [InputFrame.new(), InputFrame.new()]
	s = Sim.step(s, jump)
	assert_eq(s.fighters[0].pos_y > 0, true, "jump leaves ground")
	for i in 200:
		s = Sim.step(s, none)
	assert_eq(s.fighters[0].pos_y, 0, "jump lands")
	return true
