class_name FighterState
extends RefCounted
## Plain data for one fighter. Integers only: positions in mm, velocities in mm/tick.

enum Action {
	IDLE, AIR, DASH, ATTACK, BLOCK, BLOCKSTUN, DODGE, HITSTUN, LAUNCHED, KNOCKDOWN,
	GETUP, THROWING, THROWN, CHARGE, AIRDASH, LAND, KO,
}

const MAX_HEALTH := 1000
const MAX_KI := 300 ## 3 Focus pips of 100; FighterModifiers.max_ki_bonus raises it in 100-point increments

## Everything that serializes, in order. A new var must be listed here.
const FIELDS: Array[StringName] = [
	&"char_id", &"pos_x", &"pos_y", &"pos_z", &"vel_x", &"vel_y", &"vel_z", &"face_x", &"face_z",
	&"health", &"ki", &"action", &"action_tick", &"move_id", &"move_tick", &"stun",
	&"jumps_used", &"air_dashes_used", &"prev_buttons", &"buf", &"buf_age", &"tap_dir",
	&"tap_age", &"dodge_age", &"dodge_count", &"dodge_dir", &"no_invuln", &"perfect",
	&"hits_done", &"connected", &"combo_hits", &"combo_damage", &"juggle", &"spike_used",
	&"bounce", &"invuln", &"charge_held", &"react", &"rounds_won", &"walk_x", &"walk_z",
	&"block_ticks", &"kime_primed", &"kime_read", &"kime_strike",
]

var char_id: int = 0 ## 0 = Ren, 1 = Mei
var pos_x: int = 0
var pos_y: int = 0 ## height above the ring floor
var pos_z: int = 0
var vel_x: int = 0
var vel_y: int = 0
var vel_z: int = 0
var face_x: int = 1000 ## unit vector * 1000
var face_z: int = 0
var health: int = MAX_HEALTH
var ki: int = 0
var action: int = Action.IDLE
var action_tick: int = 0
var move_id: int = 0 ## indexes Moves.TABLE
var move_tick: int = 0
var stun: int = 0 ## remaining hitstun or blockstun
var jumps_used: int = 0
var air_dashes_used: int = 0
var prev_buttons: int = 0
var buf: int = 0 ## buttons pressed but not yet used
var buf_age: int = 0
var tap_dir: int = 0
var tap_age: int = 0
var dodge_age: int = 999
var dodge_count: int = 0
var dodge_dir: int = 0
var no_invuln: int = 0
var perfect: int = 0
var hits_done: int = 0
var connected: int = 0 ## 0 whiff, 1 hit, 2 blocked
var combo_hits: int = 0 ## hits taken in the current combo
var combo_damage: int = 0
var juggle: int = 0
var spike_used: int = 0
var bounce: int = 0
var invuln: int = 0
var charge_held: int = 0
var react: int = 0 ## 0 light, 1 heavy, 2 big: picks the hit reaction clip
var rounds_won: int = 0
var walk_x: int = 0 ## last walk intent, own frame (forward, right): view only
var walk_z: int = 0
var block_ticks: int = 0 ## ticks I.BLOCK has been held continuously (Just Guard window)
var kime_primed: int = 0 ## paid Kime Prime ticks remaining (up to 150)
var kime_read: int = 0 ## free Read Kime ticks remaining (up to 20)
var kime_strike: int = 0 ## 0 none, 1 paid Kime latched, 2 free Read Kime latched


func to_array() -> PackedInt64Array:
	var a := PackedInt64Array()
	a.resize(FIELDS.size())
	for i in FIELDS.size():
		a[i] = get(FIELDS[i])
	return a


func from_array(a: PackedInt64Array) -> void:
	for i in FIELDS.size():
		set(FIELDS[i], a[i])


func airborne() -> bool:
	# Outside the ring the ground is lower than the ring floor.
	return vel_y > 0 or pos_y > (0 if Sim._inside(pos_x, pos_z) else Sim.OUT_FLOOR)
