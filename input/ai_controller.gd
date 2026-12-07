class_name AIController
extends RefCounted
## Produces the same InputFrame a player does (GDD §7). Reads state, never writes it.
## It sees the opponent late (reaction delay) and plays short button plans.

enum Difficulty { EASY, NORMAL, HARD }
const REACTION_TICKS := { Difficulty.EASY: 24, Difficulty.NORMAL: 14, Difficulty.HARD: 8 }
## percent chances per difficulty
const DEFEND := [18, 52, 78]
const COMBO := [25, 70, 95]
const TECH_THROW := [5, 30, 65]
const IDLE_GAP := [55, 12, 3]
const KIME_PRIME := [10, 40, 75]
## Personalities (tournament addendum): percent multipliers on action weights and rolls.
## Missing keys are 100, so BALANCED plays exactly like the AI did before personalities.
const PERSONALITY_NAMES := ["Balanced", "Aggressive", "Defensive", "Evasive", "Opportunist"]
const PERSONALITIES := [
	{},
	{"idle": 20, "defend": 45, "dodge": 30, "walk": 160, "dash": 300, "back": 0, "guard": 20,
		"circle": 30, "light": 170, "smash": 160, "launcher": 150, "combo": 130,
		"rush": 45, "save": 50, "kime": 135},
	{"idle": 160, "defend": 175, "punish": 1, "guard": 450, "back": 260, "dash": 30, "walk": 50,
		"jump": 20, "light": 50, "launcher": 40, "throw": 40, "poke": 160, "save": 140, "kime": 75},
	{"dodge": 500, "circle": 450, "jump": 260, "back": 220, "dash": 160, "zone": 250, "guard": 30,
		"light": 70, "walk": 40, "defend": 120, "sidestep": 90, "kime": 85},
	{"throw": 450, "smash": 300, "sweep": 220, "light": 60, "launcher": 60, "edge": 220,
		"walk": 150, "tech_throw": 200, "kime": 130},
]

## Fighting styles: per-kit percent multipliers, layered on the personality the same way.
## Ren (Karate) and Mei (Capoeira) have none, so Versus AI plays them as before.
const STYLES := [
	{},
	{},
	## Goro, Wrestling: walks in, shoots the double-leg takedown (forward heavy), throws and grabs.
	{"walk": 220, "dash": 40, "zone": 40, "circle": 40, "back": 20, "jump": 40,
		"light": 80, "poke": 300, "smash": 260, "throw": 320, "tech_throw": 150, "dodge": 50},
	## Sora, Boxing counter-puncher: keeps distance, slips and parries, then punishes with fast hands.
	{"defend": 140, "parry": 150, "punish": 1, "dodge": 250, "sidestep": 14, "guard": 160,
		"back": 170, "circle": 200, "dash": 60, "jump": 40, "light": 140, "smash": 50, "throw": 60,
		"sweep": 150},
]

## From 2 segments up to the super's cost, the AI often holds its techniques back to save
## for the super. Rolled once each time it reaches 2 segments, per difficulty.
const SAVE_FROM := 200
const SAVE := [30, 60, 70]

## Close-range ki attacks (Ember Palm) only fire inside this distance; farther they whiff.
const CLOSE_KI_RANGE := 1500

## [direction, mm travelled] for the throws that can carry someone out; the slam cannot.
const THROW_TRAVEL := [[I.FORWARD, 5500], [0, 2600], [I.LEFT, 3800], [I.RIGHT, 3800]]

const A := FighterState.Action
const I := preload("res://sim/input_frame.gd")

var difficulty: Difficulty = Difficulty.NORMAL
var personality := 0 ## index into PERSONALITIES
var _kit := 0 ## the fighter's char_id, for STYLES
var fighter_index: int = 1
var rng := 977
var _history: Array[Dictionary] = []
var _plan: Array[int] = []
var _seen_attack := -1
var _combo_step := -1
var _grab_rolled := false
var _saving := false
var _save_rolled := false
var _last_out := 0


func _roll(pct: int) -> bool:
	rng = SimRng.next(rng)
	return rng % 100 < pct


## A percent chance or weight scaled by the personality.
func _pct(key: String, base: int) -> int:
	return base * PERSONALITIES[personality].get(key, 100) / 100 * STYLES[_kit].get(key, 100) / 100


## A weight only some personalities have (0 for the rest), so BALANCED is unchanged.
func _bonus(key: String) -> int:
	return PERSONALITIES[personality].get(key, 0) + STYLES[_kit].get(key, 0)


## A personality-scaled chance, capped so no rival always defends or always idles.
func _chance(key: String, base: int) -> int:
	return mini(_pct(key, base), 60 if key == "idle" else 90)


func _pick(weights: Dictionary) -> StringName:
	var total := 0
	for k: StringName in weights:
		weights[k] = _pct(k, weights[k])
		total += weights[k]
	rng = SimRng.next(rng)
	var r := rng % maxi(1, total)
	for k: StringName in weights:
		r -= weights[k]
		if r < 0:
			return k
	return weights.keys()[0]


func _press(mask: int, then_wait: int = 1) -> void:
	_plan.append(mask)
	_hold(mask & I.BLOCK, then_wait)


func _hold(mask: int, ticks: int) -> void:
	for i in ticks:
		_plan.append(mask)


func decide(state: GameState) -> InputFrame:
	if state.phase != GameState.Phase.FIGHT:
		_plan.clear()
		_history.clear()
		_last_out = 0
		return InputFrame.new()
	var me := state.fighters[fighter_index]
	var opp := state.fighters[1 - fighter_index]
	_kit = me.char_id
	var attack_key := -1
	if opp.action == A.ATTACK:
		attack_key = state.tick - opp.action_tick
	_history.append({"action": opp.action, "tick": opp.move_tick, "move": opp.move_id, "key": attack_key})
	var delay: int = REACTION_TICKS[difficulty]
	if _history.size() > delay + 1:
		_history.pop_front()
	var seen: Dictionary = _history[0]
	var dist := Sim._dist(me, opp)
	var cost := Sim.super_cost(state, fighter_index)
	if me.ki < SAVE_FROM or me.ki >= cost:
		_save_rolled = false
		_saving = false
	elif not _save_rolled:
		_save_rolled = true
		_saving = _roll(_chance("save", SAVE[difficulty]))
	if state.hitstop > 0 or state.freeze > 0:
		return _out(state, _plan[0] if not _plan.is_empty() else 0, dist)

	_react(state, me, opp, seen, dist)
	if _plan.is_empty():
		_think(state, me, opp, seen, dist)
	return _out(state, _plan.pop_front() if not _plan.is_empty() else 0, dist)


func _out(state: GameState, buttons: int, dist: int) -> InputFrame:
	buttons = _guard_close_ki(state, buttons, dist)
	# saving for the super: a fresh technique or Kime Prime press (not the super itself) is dropped, and the AI replans
	var fresh := buttons & ~_last_out & (I.TECH_1 | I.TECH_2 | I.TECH_3 | I.CHARGE)
	if _saving and fresh != 0 and buttons & (I.TECH_1 | I.TECH_2) != I.TECH_1 | I.TECH_2:
		_plan.clear()
		buttons &= ~fresh
	_last_out = buttons
	return InputFrame.new(buttons)


## The key of a learned close-range ki attack (Ember Palm), or 0. Kit moves are left
## out, so Versus AI plays exactly as before.
func _close_ki_key(state: GameState) -> int:
	var techs := Sim.techs_of(state, fighter_index)
	var kit: Array = Moves.TECHS[state.fighters[fighter_index].char_id]
	for k in 3:
		var m := Moves.get_move(Moves.id_of(techs[k]))
		if techs[k] != kit[k] and m.ki_attack and not m.projectile:
			return Sim.TECH_BUTTONS[k]
	return 0


## Drops a planned close-range ki attack while the rival is out of reach, and replans.
func _guard_close_ki(state: GameState, buttons: int, dist: int) -> int:
	var key := _close_ki_key(state)
	if key == 0 or buttons & key == 0 or dist <= CLOSE_KI_RANGE \
			or buttons & (I.TECH_1 | I.TECH_2) == I.TECH_1 | I.TECH_2: ## the super stays
		return buttons
	_plan.clear()
	return buttons & ~key


func _toward_center(me: FighterState) -> int:
	var cx := -me.pos_x
	var cz := -me.pos_z
	var fwd := (me.face_x * cx + me.face_z * cz) / 1000
	var right := (-me.face_z * cx + me.face_x * cz) / 1000
	if absi(fwd) > absi(right):
		return I.FORWARD if fwd > 0 else I.BACK
	return I.RIGHT if right > 0 else I.LEFT


## Interrupts that override whatever was planned.
func _react(state: GameState, me: FighterState, opp: FighterState, seen: Dictionary, dist: int) -> void:
	if me.action == A.THROWN:
		if not _grab_rolled:
			_grab_rolled = true
			if _roll(_chance("tech_throw", TECH_THROW[difficulty])):
				_plan.clear()
				_press(I.THROW)
		return
	_grab_rolled = false

	var offstage := not Sim._inside(me.pos_x, me.pos_z)
	if me.action == A.LAUNCHED:
		_combo_step = -1
		_plan.clear()
		if me.stun <= 0 and _roll(([12, 40, 85][difficulty]) if offstage else 4 + difficulty * 5):
			_press(I.JUMP | _toward_center(me))
		return
	if offstage and me.action == A.AIR and me.vel_y < 0:
		_plan.clear()
		_press(I.JUMP | _toward_center(me), 6)
		return

	# keep a connected string going (also allow Kime Prime cancel on a blocked light)
	if me.action == A.ATTACK and me.connected != 0:
		_follow_up(state, me, opp, dist)
		return

	# free Read Kime after Perfect Dodge / Just Guard: drop stale guard/dodge plans so _think converts immediately
	if _can_read_kime(me, opp, dist):
		var multi_hit: bool = seen.action == A.ATTACK and Moves.get_move(seen.move).hits > 1
		if not multi_hit:
			if not _plan.is_empty() and _plan[0] & (I.HEAVY | I.THROW | I.TECH_1 | I.TECH_2 | I.TECH_3) == 0:
				_plan.clear()
			return

	# anything swinging at us?
	if seen.action == A.ATTACK and seen.key != _seen_attack and dist < 2600:
		var m := Moves.get_move(seen.move)
		if seen.tick <= m.startup + 4 and not m.projectile \
				and me.action in [A.IDLE, A.BLOCK, A.DASH]:
			_seen_attack = seen.key
			if _roll(_chance("defend", DEFEND[difficulty])):
				_plan.clear()
				_combo_step = -1
				if me.char_id == 3 and not m.super and me.ki >= 100 and _roll(_chance("parry", 45)):
					_press(I.TECH_1, 30) ## Sora's parry stance
				elif not m.super and _roll(_chance("dodge", [4, 14, 32][difficulty])):
					_press(I.BLOCK | (I.LEFT if _roll(50) else I.RIGHT), 6)
				elif m.super:
					_hold(I.BLOCK, 100)
				else:
					_hold(I.BLOCK, 16 + m.active + (24 if m.hits > 1 else 0))
					if difficulty == Difficulty.HARD or _bonus("punish") > 0:
						_press(I.LIGHT, 8)
	for k in GameState.MAX_PROJECTILES:
		var at := k * GameState.PROJECTILE_STRIDE
		if state.projectiles[at] == 0 or state.projectiles[at + 1] == fighter_index:
			continue
		var dx := state.projectiles[at + 2] - me.pos_x
		var dz := state.projectiles[at + 4] - me.pos_z
		if Collision.isqrt(dx * dx + dz * dz) < 1900 and me.action in [A.IDLE, A.BLOCK] \
				and _roll(_chance("defend", DEFEND[difficulty]) / 5):
			_plan.clear()
			if _roll(50):
				_press(I.BLOCK | I.LEFT, 10)
			else:
				_hold(I.BLOCK, 24)


func _follow_up(state: GameState, me: FighterState, opp: FighterState, dist: int) -> void:
	var m := Moves.get_move(me.move_id)
	if _combo_step == me.move_id or me.move_tick < m.startup:
		return
	_combo_step = me.move_id
	var is_ground_light: bool = not m.heavy and not m.tech and not m.super and not m.air and not me.airborne()
	if is_ground_light and me.ki >= Sim.KIME_PRIME_COST and me.kime_primed == 0 \
			and me.kime_read == 0 and not _saving and _roll(_chance("kime", KIME_PRIME[difficulty])):
		_plan.clear()
		_plan_kime_prime(state, me, opp, dist, me.connected == 2, false)
		return
	if me.connected != 1:
		return
	if is_ground_light and m.chain_heavy and (me.kime_primed > 0 or me.kime_read > 0):
		_plan.clear()
		_press(I.BACK | I.HEAVY if _roll(55) else I.HEAVY, 18)
		return
	if not _roll(_pct("combo", COMBO[difficulty])):
		return
	_plan.clear()
	if m.launcher:
		_hold(I.JUMP, 22)
		_press(I.LIGHT, 11)
		_press(I.LIGHT, 11)
		_press(I.BACK | I.HEAVY if _roll(50) else I.HEAVY, 8)
	elif m.chain_light != "" and m.chain_light != "l4": ## l3 of any kit chains into l4
		_press(I.LIGHT, 8)
	elif m.chain_light == "l4":
		if me.ki >= 200 and _roll(35):
			_press(I.TECH_2, 6)
		else:
			_press(I.BACK | I.HEAVY, 8)
	elif m.heavy and me.ki >= 100 and not m.air and _roll(30):
		_press([I.TECH_3, I.TECH_2, I.TECH_1, I.TECH_3][me.char_id], 8)
	elif opp.action == A.LAUNCHED and me.airborne():
		_press(I.LIGHT, 8)


func _think(state: GameState, me: FighterState, opp: FighterState, seen: Dictionary, dist: int) -> void:
	_combo_step = -1
	var dodge_cancel := _can_dodge_cancel(me, opp)
	if me.action not in [A.IDLE, A.BLOCK, A.AIR] and not dodge_cancel:
		return
	if _can_read_kime(me, opp, dist):
		if _roll([45, 80, 100][difficulty]):
			_queue_kime_strike(state, me, opp, dist, seen.action == A.BLOCK, 0, true)
			return
	if dodge_cancel:
		return
	if _roll(_chance("idle", IDLE_GAP[difficulty])):
		_hold(0, 8)
		return
	var strafe := I.LEFT if _roll(50) else I.RIGHT
	if me.action == A.AIR:
		if dist < 1600 and absi(me.pos_y - opp.pos_y) < 900:
			_press(I.LIGHT if _roll(60) else I.HEAVY, 8)
		else:
			_hold(I.FORWARD, 6)
		return

	var edge := Sim.RING_HALF - maxi(absi(me.pos_x), absi(me.pos_z))
	if edge < 2600 and edge_of(opp) > edge and _roll(25 + difficulty * 32):
		var dir := _toward_center(me)
		_press(dir)
		_hold(0, 1)
		_press(dir, 14)
		return

	if me.ki >= Sim.super_cost(state, fighter_index) and dist < 3200 and seen.action != A.BLOCK and not opp.airborne() and _roll(40):
		_press(I.TECH_1 | I.TECH_2, 20)
		return
	if opp.action in [A.KNOCKDOWN, A.GETUP]:
		if dist > 1500:
			_hold(I.FORWARD, 8)
		else:
			_hold(strafe if _roll(50) else I.BLOCK, 12)
		return
	if opp.airborne() and dist < 2000:
		if me.char_id == 0 and me.ki >= 100 and _roll(25 + difficulty * 15):
			_press(I.TECH_3, 20)
		else:
			_press(I.JUMP, 8)
			_press(I.LIGHT, 10)
		return

	if me.kime_primed > 0 and dist <= 2400 and not opp.airborne() \
			and _roll([55, 85, 95][difficulty]):
		_queue_kime_strike(state, me, opp, dist, seen.action == A.BLOCK, 0, true)
		return

	if seen.action == A.BLOCK and dist <= 2200 and not opp.airborne() \
			and me.ki >= Sim.KIME_PRIME_COST and me.kime_primed == 0 and me.kime_read == 0 \
			and not _saving and _roll(_chance("kime", KIME_PRIME[difficulty])):
		_plan_kime_prime(state, me, opp, dist, true, true)
		return

	var tech := difficulty > Difficulty.EASY
	if dist > 3400:
		match _pick({&"walk": 40, &"dash": 30, &"zone": 25 if me.ki >= 200 else 0, &"circle": 10}):
			&"walk": _hold(I.FORWARD, 18)
			&"dash":
				_press(I.FORWARD)
				_hold(0, 1)
				_press(I.FORWARD, 12)
			&"zone": _zone(me)
			&"circle": _hold(strafe, 20)
	elif dist > 1700:
		match _pick({&"walk": 40, &"dash": 20, &"jump": 15, &"circle": 15, &"poke": 10,
				&"tech": 12 if tech and me.ki >= 100 else 0, &"rush": _bonus("rush"),
				&"sidestep": _bonus("sidestep")}):
			&"walk": _hold(I.FORWARD, 10)
			&"dash":
				_press(I.FORWARD)
				_hold(0, 1)
				_press(I.FORWARD, 8)
				_press(I.LIGHT, 6)
			&"jump":
				_press(I.JUMP | I.FORWARD, 18)
				_hold(I.FORWARD, 8)
				_press(I.HEAVY, 8)
			&"circle": _hold(strafe, 16)
			&"poke": _press(I.FORWARD | I.HEAVY, 20)
			&"rush":
				_press(I.FORWARD)
				_hold(0, 1)
				_press(I.FORWARD, 8)
				_press(I.LIGHT, 8)
				_press(I.LIGHT, 8)
				_press(I.LIGHT, 8)
			&"sidestep": _sidestep(strafe)
			&"tech":
				if me.char_id == 2:
					_press(I.TECH_3 if me.ki >= 200 and dist < 2300 else I.TECH_1, 20)
				elif me.char_id == 3:
					_press(I.TECH_2 if me.ki >= 200 else I.TECH_3, 20)
				elif me.char_id == 1:
					_press(I.TECH_1 if _roll(40) else I.TECH_2, 12)
				else:
					_press(I.TECH_2 if me.ki >= 200 else I.TECH_1, 20)
	else:
		var blocking: bool = seen.action == A.BLOCK
		var palm := _close_ki_key(state) if me.ki >= 100 and not _saving and dist <= CLOSE_KI_RANGE else 0
		var can_kime := me.ki >= Sim.KIME_PRIME_COST and me.kime_primed == 0 and me.kime_read == 0 \
			and not _saving and not opp.airborne()
		match _pick({&"palm": 24 if palm != 0 else 0, &"light": 40, &"launcher": 12, &"sweep": 8, &"smash": 8 + (_pct("edge", 18) if edge_of(opp) < 2500 else 0),
				&"throw": 8 + (30 if blocking else 0), &"guard": 8 + difficulty * 3, &"back": 8, &"circle": 6,
				&"kime": [3, 9, 16][difficulty] if can_kime else 0,
				&"sidestep": _bonus("sidestep")}):
			&"light":
				_press(I.LIGHT, 9)
				if _roll(_pct("combo", COMBO[difficulty])):
					_press(I.LIGHT, 9)
			&"launcher": _press(I.BACK | I.HEAVY, 18)
			&"sweep": _press(strafe | I.HEAVY, 22)
			&"smash": _press(I.FORWARD | I.HEAVY, 24)
			&"throw": _queue_throw(me, opp)
			&"guard": _hold(I.BLOCK, 20)
			&"palm": _press(palm, 24)
			&"kime": _plan_kime_prime(state, me, opp, dist, blocking, true)
			&"sidestep":
				_sidestep(strafe)
				_press(I.LIGHT, 9)
			&"back":
				_press(I.BACK)
				_hold(0, 1)
				_press(I.BACK, 12)
			&"circle": _hold(strafe, 14)


## True when a free Read Kime punish can be converted right now.
func _can_read_kime(me: FighterState, opp: FighterState, dist: int) -> bool:
	return me.kime_read > 0 and dist <= 2400 and not opp.airborne() \
		and opp.action not in [A.KNOCKDOWN, A.GETUP] \
		and (me.action in [A.IDLE, A.BLOCK] or _can_dodge_cancel(me, opp))


## True when a Perfect Dodge can safely cancel into a Read Kime punish without walking into active frames.
func _can_dodge_cancel(me: FighterState, opp: FighterState) -> bool:
	if me.action != A.DODGE or me.perfect != 1 or me.action_tick < 6 or me.kime_read <= 0:
		return false
	if opp.action == A.ATTACK:
		var om := Moves.get_move(opp.move_id)
		if opp.move_tick < om.startup + om.active:
			return false
	return true


## An affordable grounded offensive non-super technique in range, or 0.
func _kime_tech(state: GameState, me: FighterState, dist: int, reserve_ki: int = 0) -> int:
	if _saving:
		return 0
	var avail := me.ki - reserve_ki
	var techs := Sim.techs_of(state, fighter_index)
	var choices: Array[int] = []
	for k in 3:
		var m := Moves.get_move(Moves.id_of(techs[k]))
		if m.super or m.air or m.damage < 50 or avail < m.cost:
			continue
		if m.ki_attack and not m.projectile:
			if dist > CLOSE_KI_RANGE:
				continue
		elif m.projectile:
			if dist > 4000:
				continue
		elif m.grab_range > 0:
			if dist > m.grab_range:
				continue
		elif dist > m.reach + m.lunge * 12 + 400:
			continue
		choices.append(Sim.TECH_BUTTONS[k])
	if choices.is_empty():
		return 0
	rng = SimRng.next(rng)
	return choices[rng % choices.size()]


func _queue_throw(me: FighterState, opp: FighterState, reserve_ki: int = 0) -> void:
	if reserve_ki == 0 and me.char_id == 2 and me.ki >= 200 and not _saving:
		_press(I.TECH_3, 30) ## Goro's command grab
		return
	var mask := _throw_mask(me, opp)
	_press(mask | I.THROW, 0)
	_hold(mask, 3) ## a buffered throw reads the held direction
	_hold(0, 17)


## Queues a Kime-eligible finisher (Heavy, Throw, or offensive non-super Technique).
func _queue_kime_strike(state: GameState, me: FighterState, opp: FighterState, dist: int,
		blocking: bool, reserve_ki: int = 0, allow_throw: bool = true) -> void:
	var tech_btn := _kime_tech(state, me, dist, reserve_ki)
	if allow_throw and dist <= 1300 and opp.action != A.HITSTUN \
			and _roll(_chance("throw", 18 if blocking else 20)):
		_queue_throw(me, opp, reserve_ki)
		return
	if blocking:
		if tech_btn != 0 and _roll(35):
			_press(tech_btn, 18)
		elif dist <= 1350 and _roll(55):
			_press(I.HEAVY, 20)
		else:
			_press(I.FORWARD | I.HEAVY, 24)
		return
	if tech_btn != 0 and _roll(30):
		_press(tech_btn, 18)
	elif dist <= 1350 and _roll(55):
		_press(I.BACK | I.HEAVY if _roll(55) else I.HEAVY, 18)
	else:
		_press(I.FORWARD | I.HEAVY, 24)


## Single-tap Kime Prime flash followed immediately by a Kime-eligible strike.
func _plan_kime_prime(state: GameState, me: FighterState, opp: FighterState, dist: int,
		blocking: bool, allow_throw: bool = true) -> void:
	_press(I.CHARGE, Sim.KIME_PRIME_FLASH)
	_queue_kime_strike(state, me, opp, dist, blocking, Sim.KIME_PRIME_COST, allow_throw)


## Block, then a fresh direction press: the sim only dodges on a new press.
func _sidestep(dir: int) -> void:
	_hold(I.BLOCK, 2)
	_press(I.BLOCK | dir, 22)


## Direction that drops the rival farthest outside the ring, else slam or neutral.
func _throw_mask(me: FighterState, opp: FighterState) -> int:
	var x := me.pos_x + me.face_x * 800 / 1000
	var z := me.pos_z + me.face_z * 800 / 1000
	var best := 0
	var best_out := 0
	for option: Array in THROW_TRAVEL:
		var move := Moves.get_move(Moves.id_of(Sim.throw_variant(option[0])))
		var toss: Array = move.toss
		var lx: int = x + (me.face_x * toss[0] - me.face_z * toss[1]) * option[1] / 1000000
		var lz: int = z + (me.face_z * toss[0] + me.face_x * toss[1]) * option[1] / 1000000
		var outside := maxi(absi(lx), absi(lz)) - Sim.RING_HALF
		if outside > best_out:
			best = option[0]
			best_out = outside
	if best_out > 0:
		return best
	return I.BACK if _roll(50) else 0


## Ranged tech. Ren above Easy holds the key to charge the orb.
func _zone(me: FighterState) -> void:
	if me.char_id == 2:
		_press(I.TECH_1, 20) ## armored approach, the stomp is short
	elif me.char_id != 0:
		_press(I.TECH_2, 20)
	elif difficulty == Difficulty.EASY:
		_press(I.TECH_2, 40)
	else:
		_hold(I.TECH_2, 50 if difficulty == Difficulty.NORMAL else 90)


func edge_of(f: FighterState) -> int:
	return Sim.RING_HALF - maxi(absi(f.pos_x), absi(f.pos_z))
