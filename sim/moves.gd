class_name Moves
extends RefCounted
## Every move's frame data (GDD §5). Ticks at 60/s, distances mm, speeds mm/tick.
## Hitboxes are authored here, never read from bones. `boxes` holds one entry per
## active tick, each a list of [forward, height, radius] spheres. A move that does
## not author it gets two spheres from the `reach`, `y` and `r` shorthand.

const DEFAULTS := {
	"startup": 6, "active": 3, "recovery": 10, "damage": 0, "hitstun": 18, "blockstun": 8,
	"hitstop": 4, "juggle": 1, "ki": 8, "reach": 950, "y": 1250, "r": 320,
	"kb": 55, "launch": 0, "pop": 75, "knockdown": 0, "spike": false, "track": false,
	"air": false, "heavy": false, "tech": false, "cost": 0, "lunge": 0, "chain_light": "",
	"chain_heavy": false, "cancel_tech": true, "hits": 1, "hit_every": 0,
	"finisher": "", "projectile": false, "teleport": "", "rise": 0, "dive": false,
	"invuln": 0, "super": false, "launcher": false, "armor": 0,
	"charge": 0, "charge_pct": 0, ## max hold ticks (0 = not chargeable), extra damage at full
	"toss": [0, 0], ## throws: [forward, right] launch direction in thousandths, thrower's frame
	"grab_range": 0, "no_tech": false, ## command grabs: reach in mm (0 = normal), cannot be broken
	"counter": "", ## counter stance: the move that answers a hit taken during the active ticks
	"shot_speed": 170, "clash": false, ## projectiles: mm per tick; a clashing shot cancels enemy shots
	"clears_shots": false, ## active ticks wipe out enemy shots close by
	"unblockable": false, "backstep": 0, ## backstep: mm per tick hopped back as the move starts
	"recoil": false, ## a shot fired off the ring pushes the shooter back toward it
	"ki_attack": false, ## counts as a ki attack (run rule: every fighter keeps one)
	"guard_damage": 0, ## guard meter drain on block (0 = derive from move class and damage)
}

const TABLE := [
	{"name": "none"},
	{"name": "l1", "damage": 30, "lunge": 35, "chain_light": "l2", "chain_heavy": true},
	{"name": "l2", "damage": 30, "lunge": 40, "chain_light": "l3", "chain_heavy": true},
	{"name": "l3", "damage": 30, "startup": 8, "recovery": 14, "lunge": 50, "chain_light": "l4",
		"chain_heavy": true, "hitstun": 22, "hitstop": 5, "kb": 75},
	{"name": "l4", "damage": 45, "startup": 9, "recovery": 16, "lunge": 55, "hitstop": 6,
		"knockdown": 80, "kb": 110},
	{"name": "heavy", "startup": 14, "active": 4, "recovery": 20, "damage": 70, "hitstun": 24,
		"blockstun": 12, "hitstop": 7, "kb": 110, "heavy": true, "ki": 15, "lunge": 40, "juggle": 3, "reach": 1100},
	{"name": "heavy_f", "startup": 18, "active": 5, "recovery": 24, "damage": 80, "hitstun": 30,
		"blockstun": 12, "hitstop": 9, "kb": 300, "knockdown": 110, "heavy": true, "ki": 15,
		"lunge": 70, "juggle": 4, "reach": 1200},
	{"name": "launcher", "startup": 12, "active": 4, "recovery": 22, "damage": 50, "hitstun": 40,
		"blockstun": 12, "hitstop": 8, "kb": 12, "launch": 150, "heavy": true, "ki": 15,
		"juggle": 2, "launcher": true, "lunge": 35, "reach": 1000, "r": 450},
	# Guard-crush pressure: sweep drains heavy guard on block (3 sweeps shatter full guard).
	{"name": "sweep", "startup": 16, "active": 5, "recovery": 20, "damage": 60, "hitstun": 24,
		"blockstun": 12, "hitstop": 7, "kb": 70, "knockdown": 90, "heavy": true, "ki": 15,
		"track": true, "juggle": 4, "reach": 1200, "y": 700, "r": 520, "lunge": 25,
		"guard_damage": 350},
	{"name": "air1", "air": true, "startup": 5, "active": 4, "recovery": 8, "damage": 25,
		"chain_light": "air2", "chain_heavy": true, "hitstun": 24, "reach": 900, "y": 1000, "r": 480, "kb": 22},
	{"name": "air2", "air": true, "startup": 5, "active": 4, "recovery": 10, "damage": 25,
		"chain_heavy": true, "hitstun": 26, "reach": 950, "y": 1000, "r": 480, "kb": 22},
	# Air heavy overhead: elevated guard drain to punish passive blocking.
	{"name": "air_heavy", "air": true, "startup": 10, "active": 5, "recovery": 14, "damage": 55,
		"hitstun": 30, "hitstop": 7, "kb": 150, "pop": 60, "heavy": true, "ki": 15, "juggle": 3,
		"reach": 1100, "y": 950, "r": 520, "guard_damage": 280},
	{"name": "spike", "air": true, "startup": 14, "active": 5, "recovery": 18, "damage": 60,
		"hitstun": 36, "hitstop": 10, "kb": 40, "spike": true, "heavy": true, "ki": 15, "juggle": 3,
		"reach": 950, "y": 600, "r": 600},
	# Ren
	{"name": "ren_step", "tech": true, "cost": 100, "startup": 6, "active": 0, "recovery": 10,
		"teleport": "side", "invuln": 14},
	{"name": "ren_burst", "tech": true, "cost": 200, "startup": 22, "active": 1, "recovery": 24,
		"damage": 130, "hitstun": 34, "blockstun": 18, "hitstop": 9, "kb": 190, "knockdown": 110,
		"projectile": true, "charge": 60, "charge_pct": 80, "juggle": 4, "r": 380, "recoil": true,
		"ki_attack": true},
	{"name": "ren_fang", "tech": true, "cost": 100, "startup": 6, "active": 14, "recovery": 24,
		"damage": 100, "hitstun": 40, "blockstun": 14, "hitstop": 10, "launch": 165, "kb": 15,
		"rise": 160, "invuln": 10, "reach": 800, "y": 1500, "r": 600, "juggle": 3},
	{"name": "ren_super", "tech": true, "super": true, "cost": 400, "startup": 10, "active": 54,
		"recovery": 30, "damage": 34, "hits": 10, "hit_every": 5, "finisher": "ren_final",
		"hitstun": 30, "blockstun": 12, "hitstop": 2, "kb": 0, "lunge": 230, "invuln": 14,
		"reach": 1100, "y": 1100, "r": 600, "juggle": 0},
	{"name": "ren_final", "tech": true, "damage": 180, "hitstun": 50, "blockstun": 20,
		"hitstop": 22, "kb": 240, "knockdown": 150, "juggle": 0},
	# Mei
	{"name": "mei_flicker", "tech": true, "cost": 100, "startup": 8, "active": 0, "recovery": 8,
		"teleport": "behind", "invuln": 14},
	{"name": "mei_rush", "tech": true, "cost": 200, "startup": 14, "active": 24, "recovery": 20,
		"damage": 48, "hits": 3, "hit_every": 8, "finisher": "mei_rush_end", "hitstun": 28,
		"blockstun": 14, "hitstop": 4, "kb": 20, "lunge": 190, "reach": 1100, "r": 550, "juggle": 1},
	{"name": "mei_rush_end", "tech": true, "damage": 70, "hitstun": 34, "blockstun": 16,
		"hitstop": 10, "kb": 150, "knockdown": 120, "juggle": 3},
	{"name": "mei_dive", "tech": true, "cost": 100, "air": true, "startup": 12, "active": 40,
		"recovery": 12, "damage": 90, "hitstun": 30, "blockstun": 14, "hitstop": 8, "kb": 100,
		"knockdown": 90, "dive": true, "reach": 800, "y": 500, "r": 600, "juggle": 3},
	{"name": "mei_super", "tech": true, "super": true, "cost": 400, "startup": 8, "active": 56,
		"recovery": 28, "damage": 30, "hits": 13, "hit_every": 4, "finisher": "mei_final",
		"hitstun": 30, "blockstun": 12, "hitstop": 2, "kb": 0, "lunge": 260, "invuln": 12,
		"reach": 1100, "y": 1100, "r": 600, "juggle": 0},
	{"name": "mei_final", "tech": true, "damage": 180, "hitstun": 50, "blockstun": 20,
		"hitstop": 22, "kb": 140, "launch": 220, "juggle": 0},
	# Grappler (tournament addendum experiment)
	{"name": "gr_iron", "tech": true, "cost": 100, "startup": 18, "active": 5, "recovery": 22,
		"damage": 95, "hitstun": 30, "blockstun": 16, "hitstop": 10, "kb": 230, "knockdown": 100,
		"armor": 1, "lunge": 90, "reach": 1150, "r": 450, "juggle": 3},
	{"name": "gr_stomp", "tech": true, "cost": 200, "startup": 20, "active": 4, "recovery": 26,
		"damage": 90, "hitstun": 40, "blockstun": 18, "hitstop": 10, "kb": 160, "launch": 120,
		"reach": 300, "y": 300, "r": 1700, "juggle": 3},
	{"name": "throw_giant", "tech": true, "cost": 200, "startup": 40, "active": 0, "recovery": 16,
		"damage": 190, "kb": 280, "pop": 120, "toss": [1000, 0], "grab_range": 2100, "no_tech": true,
		"lunge": 110},
	{"name": "gr_super", "tech": true, "super": true, "cost": 400, "startup": 10, "active": 50,
		"recovery": 34, "damage": 70, "hits": 4, "hit_every": 12, "finisher": "gr_final",
		"hitstun": 34, "blockstun": 14, "hitstop": 6, "kb": 0, "lunge": 200, "invuln": 14,
		"armor": 1, "reach": 1100, "y": 1100, "r": 600, "juggle": 0},
	{"name": "gr_final", "tech": true, "damage": 220, "hitstun": 50, "blockstun": 20,
		"hitstop": 24, "kb": 280, "knockdown": 150, "juggle": 0},
	# Counterfighter (tournament addendum experiment)
	{"name": "ct_stance", "tech": true, "cost": 100, "startup": 3, "active": 26, "recovery": 18,
		"counter": "ct_answer"},
	{"name": "ct_answer", "tech": true, "startup": 7, "active": 4, "recovery": 18, "damage": 140,
		"hitstun": 36, "blockstun": 16, "hitstop": 14, "kb": 220, "knockdown": 110,
		"teleport": "behind", "reach": 1100, "r": 520, "juggle": 3},
	{"name": "ct_riposte", "tech": true, "cost": 200, "startup": 10, "active": 6, "recovery": 20,
		"damage": 115, "hitstun": 32, "blockstun": 14, "hitstop": 9, "kb": 180, "knockdown": 100,
		"invuln": 12, "lunge": 210, "track": true, "reach": 1200, "r": 520, "juggle": 3},
	{"name": "ct_tide", "tech": true, "cost": 100, "startup": 9, "active": 4, "recovery": 22,
		"damage": 70, "hitstun": 40, "blockstun": 12, "hitstop": 8, "kb": 15, "launch": 160,
		"launcher": true, "reach": 1300, "y": 450, "r": 520, "juggle": 2},
	{"name": "ct_super", "tech": true, "super": true, "cost": 400, "startup": 8, "active": 52,
		"recovery": 28, "damage": 32, "hits": 12, "hit_every": 4, "finisher": "ct_final",
		"hitstun": 30, "blockstun": 12, "hitstop": 2, "kb": 0, "lunge": 250, "invuln": 12,
		"reach": 1100, "y": 1100, "r": 600, "juggle": 0},
	{"name": "ct_final", "tech": true, "damage": 190, "hitstun": 50, "blockstun": 20,
		"hitstop": 22, "kb": 240, "knockdown": 150, "juggle": 0},
	# Goro's ki move (Earth Stomp stays in the table as a learnable technique)
	{"name": "gr_kiai", "tech": true, "cost": 100, "startup": 10, "active": 4, "recovery": 22,
		"damage": 10, "hitstun": 20, "blockstun": 14, "hitstop": 8, "kb": 420, "reach": 600,
		"y": 1100, "r": 1100, "clears_shots": true, "juggle": 2, "ki_attack": true},
	# Learnable pool (shonen research: early-tournament ki tricks, original names)
	{"name": "pool_flash", "tech": true, "cost": 100, "startup": 12, "active": 3, "recovery": 20,
		"damage": 5, "hitstun": 45, "hitstop": 6, "kb": 0, "reach": 500, "y": 1300, "r": 1300,
		"unblockable": true, "juggle": 1},
	{"name": "pool_bait", "tech": true, "cost": 100, "startup": 2, "active": 30, "recovery": 14,
		"backstep": 90, "counter": "pool_bait_hit"},
	{"name": "pool_bait_hit", "tech": true, "startup": 6, "active": 4, "recovery": 18, "damage": 110,
		"hitstun": 34, "blockstun": 16, "hitstop": 12, "kb": 200, "knockdown": 100,
		"teleport": "behind", "reach": 1100, "r": 520, "juggle": 3},
	{"name": "pool_shot", "tech": true, "cost": 100, "startup": 8, "active": 1, "recovery": 16,
		"damage": 60, "hitstun": 24, "blockstun": 12, "hitstop": 6, "kb": 120, "projectile": true,
		"shot_speed": 260, "r": 220, "clash": true, "juggle": 2, "recoil": true, "ki_attack": true},
	# Throws: `startup` is the release tick of a connected grab, not a hitbox delay.
	{"name": "throw_neutral", "startup": 30, "active": 0, "recovery": 12, "damage": 120, "kb": 130,
		"pop": 90, "toss": [-1000, 0]},
	{"name": "throw_fwd", "startup": 28, "active": 0, "recovery": 12, "damage": 100, "kb": 220,
		"pop": 110, "toss": [1000, 0]},
	{"name": "throw_slam", "startup": 32, "active": 0, "recovery": 12, "damage": 150, "kb": 20,
		"pop": -60, "toss": [1000, 0]},
	{"name": "throw_left", "startup": 28, "active": 0, "recovery": 12, "damage": 110, "kb": 160,
		"pop": 90, "toss": [0, -1000]},
	{"name": "throw_right", "startup": 28, "active": 0, "recovery": 12, "damage": 110, "kb": 160,
		"pop": 90, "toss": [0, 1000]},
	# Run starter ki attack: a point-blank palm blast, short reach, no shot
	{"name": "pool_palm", "tech": true, "cost": 100, "startup": 9, "active": 3, "recovery": 20,
		"damage": 80, "hitstun": 30, "blockstun": 14, "hitstop": 9, "kb": 210, "knockdown": 90,
		"reach": 800, "r": 480, "juggle": 3, "ki_attack": true},
	# Style normals (fighting style pass). Chains name slots ("l2"), which Moves.normal maps per kit.
	# Goro, Wrestling with Muay Thai clinch strikes: slower, heavier, short elbows and knees.
	{"name": "gr_l1", "damage": 34, "startup": 8, "recovery": 12, "lunge": 30, "reach": 850,
		"chain_light": "l2", "chain_heavy": true},
	{"name": "gr_l2", "damage": 34, "startup": 8, "recovery": 12, "lunge": 35, "reach": 850,
		"chain_light": "l3", "chain_heavy": true},
	{"name": "gr_l3", "damage": 38, "startup": 10, "recovery": 16, "lunge": 45, "reach": 850,
		"chain_light": "l4", "chain_heavy": true, "hitstun": 24, "hitstop": 6, "kb": 85},
	{"name": "gr_heavy", "startup": 16, "active": 4, "recovery": 22, "damage": 82, "hitstun": 26,
		"blockstun": 14, "hitstop": 8, "kb": 130, "heavy": true, "ki": 15, "lunge": 40, "juggle": 3,
		"reach": 1100},
	{"name": "gr_heavy_f", "startup": 20, "active": 6, "recovery": 26, "damage": 90, "hitstun": 30,
		"blockstun": 14, "hitstop": 10, "kb": 320, "knockdown": 120, "heavy": true, "ki": 15,
		"lunge": 95, "juggle": 4, "reach": 1250, "y": 900},
	# Sora, Boxing counter-puncher: fast hands, short recovery, less damage per hit, no kicks.
	{"name": "bx_l1", "damage": 26, "startup": 5, "recovery": 8, "lunge": 40, "chain_light": "l2",
		"chain_heavy": true},
	{"name": "bx_l2", "damage": 28, "startup": 5, "recovery": 9, "lunge": 40, "chain_light": "l3",
		"chain_heavy": true},
	{"name": "bx_l3", "damage": 30, "startup": 7, "recovery": 12, "lunge": 45, "chain_light": "l4",
		"chain_heavy": true, "hitstun": 22, "hitstop": 5, "kb": 75},
	{"name": "bx_heavy", "startup": 12, "active": 4, "recovery": 16, "damage": 62, "hitstun": 24,
		"blockstun": 12, "hitstop": 7, "kb": 100, "heavy": true, "ki": 15, "lunge": 45, "juggle": 3,
		"reach": 1050},
	{"name": "bx_launcher", "startup": 10, "active": 4, "recovery": 20, "damage": 46, "hitstun": 40,
		"blockstun": 12, "hitstop": 8, "kb": 12, "launch": 150, "heavy": true, "ki": 15,
		"juggle": 2, "launcher": true, "lunge": 35, "reach": 950, "r": 450},
	{"name": "bx_sweep", "startup": 14, "active": 5, "recovery": 18, "damage": 55, "hitstun": 26,
		"blockstun": 12, "hitstop": 7, "kb": 90, "heavy": true, "ki": 15, "track": true, "juggle": 3,
		"reach": 1050, "y": 1050, "r": 520, "lunge": 30, "guard_damage": 320},
]

## Per-kit normal overrides: char_id -> {slot: move}. Kits not listed use the shared normals.
const NORMALS := {
	2: {"l1": "gr_l1", "l2": "gr_l2", "l3": "gr_l3", "heavy": "gr_heavy", "heavy_f": "gr_heavy_f"},
	3: {"l1": "bx_l1", "l2": "bx_l2", "l3": "bx_l3", "heavy": "bx_heavy", "launcher": "bx_launcher",
		"sweep": "bx_sweep"},
}

## Q, R, F, super per fighter.
const TECHS := [
	["ren_step", "ren_burst", "ren_fang", "ren_super"],
	["mei_flicker", "mei_rush", "mei_dive", "mei_super"],
	["gr_iron", "gr_kiai", "throw_giant", "gr_super"],
	["ct_stance", "ct_riposte", "ct_tide", "ct_super"],
]

static var _moves: Array[Dictionary] = _build()
static var _ids: Dictionary = _build_ids()


static func _build() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in TABLE:
		var move := m.merged(DEFAULTS)
		if not move.has("boxes"):
			move.boxes = _default_boxes(move)
		out.append(move)
	return out


## Expands the reach/y/r shorthand into one list of spheres per active tick.
static func _default_boxes(m: Dictionary) -> Array:
	var out := []
	for tick in m.active:
		out.append([[m.reach * 550 / 1000, m.y, m.r], [m.reach, m.y, m.r]])
	return out


static func _build_ids() -> Dictionary:
	var out := {}
	for i in TABLE.size():
		out[TABLE[i].name] = i
	return out


## The move a kit plays for a normal slot (or any other move name, unchanged).
static func normal(char_id: int, slot: String) -> String:
	return NORMALS.get(char_id, {}).get(slot, slot)


static func get_move(id: int) -> Dictionary:
	return _moves[id]


static func id_of(move_name: String) -> int:
	return _ids[move_name]


static func total(m: Dictionary) -> int:
	return m.startup + m.active + m.recovery
