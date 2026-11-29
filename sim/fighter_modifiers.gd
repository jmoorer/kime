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
