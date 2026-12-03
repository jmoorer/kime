class_name FighterModifiers
extends RefCounted
## The ONLY way upgrades (Tournament Run or otherwise) reach combat (HANDOFF rule 7).
## Read once at match start. Defaults are neutral. Percentages are integers (100 = x1.0).

var damage_pct: int = 100
var heavy_damage_pct: int = 100
var knockback_dealt_pct: int = 100
var knockback_taken_pct: int = 100
var extra_air_dashes: int = 0
var dash_pct: int = 100
var perfect_dodge_window_bonus: int = 0 ## ticks
var perfect_dodge_ki: int = 50
var charge_pct: int = 100
var wakeup_invuln_bonus: int = 0 ## ticks
var start_round_ki: int = 0
var max_health_bonus: int = 0
var light_fourth_hit: int = 0
var launcher_armor: int = 0
var max_ki_bonus: int = 0 ## added to MAX_KI, 100 per segment
## Added percent, so 0 is neutral: walk and dash speed in round 1 and from round 2, Ki gain in round 1.
var round1_move_pct: int = 0
var later_move_pct: int = 0
var round1_ki_gain_pct: int = 0
## Q, R, F overrides: move names, "" keeps the kit's move. Learned techniques (tournament run).
var techs: Array = []

## Event hooks (GDD §8.1), empty by default. Called as hook.call(state, fighter_index).
## A hook may only write to the state, and anything it remembers must be a state
## field listed in FIELDS, or save/load and rollback will diverge.
var on_round_start := Callable() ## each fighter, when the intro ends
var on_perfect_dodge := Callable() ## the dodger, once per dodge
var on_launcher_hit := Callable() ## the attacker, when a launcher lands unblocked
var on_ring_out_knockback := Callable() ## the attacker, when their victim is knocked past the edge
