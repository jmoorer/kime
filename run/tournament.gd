class_name Tournament
extends RefCounted
## Tournament Run (GDD §8.1). Builds match configs and reads results. The sim never
## imports this, so the whole mode can be deleted without touching combat.

const ROUNDS := ["Preliminary 1", "Preliminary 2", "Quarterfinal", "Semifinal", "Final"]
const DIFFICULTY := [0, 1, 1, 2, 2]
const OPPONENT_UPGRADES := [0, 1, 1, 2, 3]
const SAVE := "user://best_run.cfg"

var seed_value: int
var rng: int
var fighter: int
var fight := 0
var taken: Array[int] = []
var opponent := 0
var opponent_taken: Array[int] = []
var picks_left := 0


func _init(p_fighter: int, p_seed: int) -> void:
	fighter = p_fighter
	seed_value = p_seed
	rng = p_seed if p_seed != 0 else 1
	_roll_opponent()


func _next(n: int) -> int:
	rng = SimRng.next(rng)
	return rng % n


func _roll_opponent() -> void:
	# never the same opponent twice in a row (two fighters, so they alternate)
	opponent = _next(2) if fight == 0 else 1 - opponent
	opponent_taken.clear()
	for k in OPPONENT_UPGRADES[fight]:
		opponent_taken.append(_draw(opponent_taken))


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


func match_config() -> Dictionary:
	return {
		"chars": [fighter, opponent], "difficulty": DIFFICULTY[fight], "seed": seed_value + fight,
		"mods": [Upgrades.build(taken), Upgrades.build(opponent_taken)],
	}


## Returns true if the run goes on.
func finish_fight(won: bool) -> bool:
	if not won:
		_save_best(fight)
		return false
	fight += 1
	if fight >= ROUNDS.size():
		_save_best(fight)
		return false
	picks_left = 2 if fight == 4 else 1
	_roll_opponent()
	return true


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
