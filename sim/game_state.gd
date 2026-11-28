class_name GameState
extends RefCounted
## The entire match state. Must be fully serializable and hashable every tick.

var tick: int = 0
var rng_state: int = 1
var fighters: Array[FighterState] = [FighterState.new(), FighterState.new()]


static func create(seed: int) -> GameState:
	var s := GameState.new()
	s.rng_state = seed if seed != 0 else 1
	s.fighters[0].pos_x = -2000
	s.fighters[1].pos_x = 2000
	return s


func serialize() -> PackedByteArray:
	var data := PackedInt64Array([tick, rng_state])
	for f in fighters:
		data.append_array(f.to_array())
	return data.to_byte_array()


static func deserialize(bytes: PackedByteArray) -> GameState:
	var data := bytes.to_int64_array()
	var s := GameState.new()
	s.tick = data[0]
	s.rng_state = data[1]
	var stride := s.fighters[0].to_array().size()
	for i in s.fighters.size():
		s.fighters[i].from_array(data.slice(2 + i * stride, 2 + (i + 1) * stride))
	return s


func duplicate_state() -> GameState:
	return GameState.deserialize(serialize())


func hash_hex() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(serialize())
	return ctx.finish().hex_encode()
