class_name SimRng
extends RefCounted
## Deterministic xorshift32 RNG. Its whole state is one int stored in GameState,
## so save/load/rollback restores it exactly. Never use randi()/RandomNumberGenerator in sim/.
## Values are masked to 32 bits so GDScript's signed 64-bit ints never go negative.

const MASK := 0xFFFFFFFF


static func next(state: int) -> int:
	var x := state & MASK
	if x == 0:
		x = 0x6D2B79F5
	x ^= (x << 13) & MASK
	x ^= x >> 17
	x ^= (x << 5) & MASK
	return x


## Returns [new_state, value in 0..n-1].
static func range_int(state: int, n: int) -> Array[int]:
	var s := next(state)
	return [s, s % n]
