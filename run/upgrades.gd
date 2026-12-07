class_name Upgrades
extends RefCounted
## Run upgrades ("Scrolls"). Each one only adds numbers to FighterModifiers.

const MAX_STACKS := 2
const LIST := [
	{"name": "Iron Fists", "text": "Heavy attacks deal +20% damage.", "rare": false, "mods": {"heavy_damage_pct": 20}},
	{"name": "Conditioning", "text": "+150 maximum health.", "rare": false, "mods": {"max_health_bonus": 150}},
	{"name": "Deep Breath", "text": "Start every round with 1 Focus pip.", "rare": false, "mods": {"start_round_ki": 100}},
	{"name": "Swift Feet", "text": "Dashes and air dashes go 25% faster.", "rare": false, "mods": {"dash_pct": 25}},
	{"name": "Sky Walker", "text": "+1 air dash, and recover one hit earlier.", "rare": false, "mods": {"extra_air_dashes": 1}},
	{"name": "Mind's Eye", "text": "Perfect dodge window +3 ticks, +25 Focus.", "rare": false, "mods": {"perfect_dodge_window_bonus": 3, "perfect_dodge_ki": 25}},
	{"name": "Boulder Stance", "text": "Knockback taken -25%.", "rare": false, "mods": {"knockback_taken_pct": -25}},
	{"name": "Ring Sweeper", "text": "Knockback dealt +25%.", "rare": false, "mods": {"knockback_dealt_pct": 25}},
	{"name": "Meditation", "text": "Focus gains from combat are 50% faster.", "rare": false, "mods": {"charge_pct": 50}},
	{"name": "Phoenix Rise", "text": "+20 ticks of wake-up invulnerability.", "rare": false, "mods": {"wakeup_invuln_bonus": 20}},
	{"name": "Fourth Strike", "text": "Light strings gain a 4th knockdown hit.", "rare": true, "mods": {"light_fourth_hit": 1}},
	{"name": "Unshaken", "text": "Your launcher has armor during startup.", "rare": true, "mods": {"launcher_armor": 1}},
	{"name": "Tiger Spirit", "text": "All attacks deal +12% damage.", "rare": true, "mods": {"damage_pct": 12}},
	{"name": "Weighted Gi", "text": "Round 1: move 20% slower, gain Focus 50% faster. Then shed it: move 15% faster.",
		"rare": true, "mods": {"round1_move_pct": -20, "round1_ki_gain_pct": 50, "later_move_pct": 15}},
	{"name": "Deep Well", "text": "+1 Focus pip (up to 5).", "rare": false, "mods": {"max_ki_bonus": 100}},
]


static func build(ids: Array) -> FighterModifiers:
	var m := FighterModifiers.new()
	for id: int in ids:
		var mods: Dictionary = LIST[id].mods
		for key: String in mods:
			m.set(key, m.get(key) + mods[key])
	return m
