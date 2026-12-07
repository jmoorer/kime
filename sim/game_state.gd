class_name GameState
extends RefCounted
## The entire match state. Must be fully serializable and hashable every tick.

enum Phase { INTRO, FIGHT, ROUND_END, MATCH_END }

const FIELDS: Array[StringName] = [
	&"tick", &"rng_state", &"phase", &"phase_tick", &"round_num", &"rounds_to_win", &"timer", &"hitstop",
	&"freeze", &"freeze_owner", &"round_winner", &"round_reason", &"match_winner",
]
const PROJECTILE_STRIDE := 10 ## active, owner, x, y, z, vx, vz, life, damage, kime
const MAX_PROJECTILES := 4

var tick: int = 0
var rng_state: int = 1
var phase: int = Phase.INTRO
var phase_tick: int = 0
var round_num: int = 1
var rounds_to_win: int = Sim.ROUNDS_TO_WIN
var timer: int = 99 * 60
var hitstop: int = 0
var freeze: int = 0 ## super flash
var freeze_owner: int = 0
var round_winner: int = -1 ## 0, 1, or 2 for a draw
var round_reason: int = 0 ## 0 KO, 1 ring out, 2 time
var match_winner: int = -1
var fighters: Array[FighterState] = [FighterState.new(), FighterState.new()]
var projectiles := PackedInt64Array()

## Match config, fixed at creation. Not part of the hashed state.
var mods: Array[FighterModifiers] = [FighterModifiers.new(), FighterModifiers.new()]
## Training: no rounds or timer, health and Ki refill, KO and ring-out reset positions.
var training := false
## What happened during the last step, for visuals and audio. Never read by the sim.
var events: Array[Dictionary] = []


static func create(seed: int, chars: Array = [0, 1], p_mods: Array = [],
		p_training := false, p_rounds_to_win: int = Sim.ROUNDS_TO_WIN) -> GameState:
	var s := GameState.new()
	s.rng_state = seed if seed != 0 else 1
	s.training = p_training
	s.rounds_to_win = maxi(1, p_rounds_to_win)
	if p_training:
		s.phase = Phase.FIGHT
	s.projectiles.resize(PROJECTILE_STRIDE * MAX_PROJECTILES)
	if p_mods.size() == 2:
		s.mods = [p_mods[0], p_mods[1]]
	for i in 2:
		s.fighters[i].char_id = chars[i]
		Sim.reset_fighter(s, i)
	return s


func serialize() -> PackedByteArray:
	var data := PackedInt64Array()
	for field in FIELDS:
		data.append(get(field))
	for f in fighters:
		data.append_array(f.to_array())
	data.append_array(projectiles)
	return data.to_byte_array()


static func deserialize(bytes: PackedByteArray, p_mods: Array[FighterModifiers] = [],
		p_training := false) -> GameState:
	var data := bytes.to_int64_array()
	var s := GameState.new()
	for i in FIELDS.size():
		s.set(FIELDS[i], data[i])
	var at := FIELDS.size()
	var stride := FighterState.FIELDS.size()
	for f in s.fighters:
		f.from_array(data.slice(at, at + stride))
		at += stride
	s.projectiles = data.slice(at)
	if p_mods.size() == 2:
		s.mods = p_mods
	s.training = p_training
	return s


func duplicate_state() -> GameState:
	return GameState.deserialize(serialize(), mods, training)


func hash_hex() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(serialize())
	return ctx.finish().hex_encode()
