class_name Tournament
extends RefCounted
## Tournament Run (GDD §8.1). Builds match configs and reads results. The sim never
## imports this, so the whole mode can be deleted without touching combat.
## Addendum experiment: opponents are generated contestants (kit, body, palette, AI
## personality, scrolls, name) and the last three fights are an 8-person bracket.

const ROUNDS := ["Preliminary 1", "Preliminary 2", "Quarterfinal", "Semifinal", "Final"]
const DIFFICULTY := [0, 1, 1, 2, 2]
const OPPONENT_UPGRADES := [0, 1, 1, 2, 3]
const QUALIFIERS := 2 ## fights before the bracket
const SAVE := "user://best_run.cfg"
## Attrition (addendum experiment): half of a fight's lost health stays as wounds,
## which lower max health for the next fight. Rest cuts them to a quarter.
const WOUND_CAP := 600
## Learn by watching: a rival technique seen this many times in one fight can be learned.
const WATCH_TIMES := 2
## Signature techniques rivals carry in one slot, so there is something new to learn.
const POOL := ["pool_flash", "pool_bait", "pool_shot", "gr_stomp"]
const PREP := ["Rest", "Train", "Scout"]
const PREP_TEXT := ["Heal most of your wounds.", "Pick one extra scroll.",
	"Learn how your next rival fights."]
const FIRST := ["Ka", "Ro", "Shi", "Ta", "Mi", "Ze", "Ha", "Ku", "Ri", "So", "Ya", "No", "Fu", "Ga", "To", "Ise", "Ura", "Ken"]
const END := ["n", "ra", "ki", "to", "ya", "ro", "shi", "ma", "ru", "zo", "ji", "ko", "dai", "ne"]
## Titles name a school, never the personality, so the player has to read it from play.
const SCHOOLS := ["Red Pine School", "Hollow Reed Dojo", "Ninefold Gate", "Salt Wind Hall",
	"Lantern Hill", "Copper Bell Temple", "Low River Dojo", "Ash Crane School", "Far Cliff Hall",
	"Stone Orchard", "White Kite Dojo", "Ember Valley"]

var seed_value: int
var rng: int
var fighter: int
var fight := 0
var taken: Array[int] = []
var qualifiers: Array[Dictionary] = []
## Bracket entrants. Slot 0 is the player.
var field: Array[Dictionary] = []
## Field slots still alive at each stage of the bracket: 8, then 4, 2, 1.
var stages: Array = []
var opponent: Dictionary = {}
var opponent_taken: Array = []
var picks_left := 0
var wounds := 0
var techs: Array = ["", "", ""] ## the player's learned techniques over Q, R, F
var learnable: Array[String] = []
var scouted := false


func _init(p_fighter: int, p_seed: int) -> void:
	fighter = p_fighter
	seed_value = p_seed
	rng = p_seed if p_seed != 0 else 1
	for k in QUALIFIERS:
		qualifiers.append(_contestant())
	field.append({"name": "You", "title": "", "player": true})
	for k in 7:
		field.append(_contestant())
	stages.append(range(8))
	_roll_opponent()


func _next(n: int) -> int:
	rng = SimRng.next(rng)
	return rng % n


func _contestant() -> Dictionary:
	var name := ""
	while name == "" or _taken_name(name):
		name = FIRST[_next(FIRST.size())] + END[_next(END.size())]
	var hue := _next(1000) / 1000.0
	var accent := fmod(hue + 0.2 + _next(600) / 1000.0, 1.0)
	var kit := _next(Moves.TECHS.size())
	var signature: Array = ["", "", ""]
	signature[_next(3)] = POOL[_next(POOL.size())]
	return {
		"name": name,
		"title": SCHOOLS[_next(SCHOOLS.size())],
		"kit": kit,
		"techs": signature,
		"body": _next(2),
		"personality": _next(AIController.PERSONALITIES.size()),
		"palette": [Color.from_hsv(hue, 0.1 + _next(55) / 100.0, 0.4 + _next(55) / 100.0),
			Color.from_hsv(accent, 0.8, 0.85), Color.from_hsv(accent, 0.7, 1.0)],
		"taken": [],
	}


func _taken_name(name: String) -> bool:
	for c in qualifiers + field:
		if c.name == name:
			return true
	return false


func _roll_opponent() -> void:
	if fight < QUALIFIERS:
		opponent = qualifiers[fight]
	else:
		opponent = field[stages[fight - QUALIFIERS][1]]
	# scrolls they won on the way here
	for k in OPPONENT_UPGRADES[fight]:
		opponent.taken.append(_draw(opponent.taken))
	opponent_taken = opponent.taken
	scouted = false


## One random upgrade id, rares about 20% of the time, respecting stack caps.
func _draw(owned: Array, exclude: Array = []) -> int:
	var rare := _next(100) < 20
	var pool: Array[int] = []
	for id in Upgrades.LIST.size():
		if Upgrades.LIST[id].rare == rare and owned.count(id) < Upgrades.MAX_STACKS and id not in exclude:
			pool.append(id)
	if pool.is_empty():
		return _next(Upgrades.LIST.size())
	return pool[_next(pool.size())]


func offers() -> Array[int]:
	var out: Array[int] = []
	for k in 3:
		out.append(_draw(taken, out))
	return out


## Q, R, F and super for a kit with technique overrides.
static func loadout(kit: int, over: Array) -> Array:
	var out: Array = Moves.TECHS[kit].duplicate()
	for k in 3:
		if over[k] != "":
			out[k] = over[k]
	return out


func my_moves() -> Array:
	return loadout(fighter, techs)


## Counts of rival techniques used in the fight just played.
func watch(counts: Dictionary) -> void:
	for move: String in counts:
		if counts[move] >= WATCH_TIMES and move not in my_moves() and move not in learnable:
			learnable.append(move)


## A watched technique the player could learn now, or "".
func technique_offer() -> String:
	for move in learnable:
		if move not in my_moves():
			return move
	return ""


func learn(move: String, slot: int) -> void:
	techs[slot] = move
	learnable.erase(move)


## Max health the player starts the next fight with.
func max_health() -> int:
	return FighterState.MAX_HEALTH + Upgrades.build(taken).max_health_bonus - wounds


func prep(action: String) -> void:
	match action:
		"Rest": wounds /= 4
		"Train": picks_left += 1
		"Scout": scouted = true


func match_config() -> Dictionary:
	var mine := Upgrades.build(taken)
	mine.max_health_bonus -= wounds
	mine.techs = techs.duplicate()
	var theirs := Upgrades.build(opponent_taken)
	theirs.techs = opponent.techs.duplicate()
	return {
		"chars": [fighter, opponent.kit], "difficulty": DIFFICULTY[fight], "seed": seed_value + fight,
		"mods": [mine, theirs],
		"looks": [{}, {"body": opponent.body, "palette": opponent.palette}],
		"personality": [0, opponent.personality], "names": ["", opponent.name],
		"bar_max": [max_health() + wounds, 0], ## the bar shows wounds as a locked part
	}


## Returns true if the run goes on. `health_left` is the player's health as the fight ended.
func finish_fight(won: bool, health_left: int = -1) -> bool:
	if won and health_left >= 0:
		wounds = mini(WOUND_CAP, (wounds + max_health() - health_left) / 2)
	if not won:
		_save_best(fight)
		return false
	if fight >= QUALIFIERS:
		_advance_bracket()
	fight += 1
	if fight >= ROUNDS.size():
		_save_best(fight)
		return false
	picks_left = 2 if fight == 4 else 1
	_roll_opponent()
	return true


## The player won their pair; the other pairs are decided by a seeded coin flip.
func _advance_bracket() -> void:
	var alive: Array = stages[-1]
	var next := [0]
	for k in range(2, alive.size(), 2):
		next.append(alive[k + _next(2)])
	stages.append(next)


func champion() -> bool:
	return fight >= ROUNDS.size()


func best() -> int:
	var cfg := ConfigFile.new()
	cfg.load(SAVE)
	return cfg.get_value("best", str(fighter), 0)


func _save_best(wins: int) -> void:
	if wins <= best():
		return
	var cfg := ConfigFile.new()
	cfg.load(SAVE)
	cfg.set_value("best", str(fighter), wins)
	cfg.save(SAVE)
