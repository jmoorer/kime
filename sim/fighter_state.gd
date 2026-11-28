class_name FighterState
extends RefCounted
## Plain data for one fighter. Integers only: positions in mm, velocities in mm/tick.

const MAX_HEALTH := 1000
const MAX_KI := 300

var pos_x: int = 0
var pos_y: int = 0 ## height above the floor
var pos_z: int = 0
var vel_x: int = 0
var vel_y: int = 0
var vel_z: int = 0
var health: int = MAX_HEALTH
var ki: int = 0
var move_id: int = 0 ## 0 = idle; indexes the fighter's move table
var move_tick: int = 0
var hitstun: int = 0
var blockstun: int = 0
var air_dashes_used: int = 0
var jumps_used: int = 0


func to_array() -> PackedInt64Array:
	return PackedInt64Array([
		pos_x, pos_y, pos_z, vel_x, vel_y, vel_z,
		health, ki, move_id, move_tick, hitstun, blockstun,
		air_dashes_used, jumps_used,
	])


func from_array(a: PackedInt64Array) -> void:
	pos_x = a[0]; pos_y = a[1]; pos_z = a[2]
	vel_x = a[3]; vel_y = a[4]; vel_z = a[5]
	health = a[6]; ki = a[7]; move_id = a[8]; move_tick = a[9]
	hitstun = a[10]; blockstun = a[11]
	air_dashes_used = a[12]; jumps_used = a[13]
