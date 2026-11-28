class_name MoveData
extends Resource
## One move's frame data. Hitboxes are authored per tick here, never read from bones.

@export var id: StringName
@export var startup: int = 6
@export var active: int = 3
@export var recovery: int = 10
@export var damage: int = 30
@export var hitstun: int = 12
@export var blockstun: int = 8
@export var hitstop: int = 4
@export var juggle_points: int = 1
@export var ki_on_hit: int = 8
## Each entry: {"tick": int, "x": int, "y": int, "z": int, "r": int} in mm,
## relative to the fighter, facing +X.
@export var hitboxes: Array[Dictionary] = []


func total_ticks() -> int:
	return startup + active + recovery
