class_name Sim
extends RefCounted
## Pure gameplay step. No Node, no physics engine, no floats, no globals.
## step(state, inputs) -> new state. Called at a fixed 60 ticks per second.

const A := FighterState.Action
const I := preload("res://sim/input_frame.gd")
const P := GameState.Phase

const TICKS_PER_SECOND := 60
const RING_HALF := 9000
const OUT_FLOOR := -800 ## ground outside the raised ring
const START_X := 2000
const INTRO_TICKS := 110
const ROUND_END_TICKS := 220
const ROUND_TIME := 99 * 60
const ROUNDS_TO_WIN := 2

## Per-kit base stats, indexed by char_id: Ren (Karate), Mei (Capoeira), Goro (Wrestling), Sora (Boxing).
const WALK_SPEED: Array[int] = [64, 71, 56, 68]
const DASH_SPEED: Array[int] = [150, 150, 130, 160]
const BASE_HEALTH: Array[int] = [1000, 1000, 1050, 950]
const KB_TAKEN_PCT: Array[int] = [100, 100, 90, 100]
const DASH_TICKS := 14
const TAP_WINDOW := 13
const GRAVITY := 7 ## mm per tick^2
const LAUNCH_GRAVITY := 5
const JUMP_VELOCITY := 190 ## ~2.6 m apex
const DOUBLE_JUMP_VELOCITY := 165
const AIRDASH_SPEED := 300
const AIRDASH_TICKS := 13
const BODY_RADIUS := 350
const BODY_HEIGHT := 1750
const PUSH_DIST := 750
const BUFFER_TICKS := 8
const DODGE_TICKS := 22
const DODGE_SPEED := 100
const DODGE_GRACE := 600
const JUGGLE_LIMIT := 10
const THROW_RANGE := 1350
const THROW_TECH_TICKS := 10
const SUPER_FREEZE := 40
const COUNTER_HIT_KI := 30
const JUST_GUARD_TICKS := 6
const JUST_GUARD_KI := 35
const JUST_GUARD_STUN_REDUCE := 4
const THROW_BREAK_KI := 50
const PARRY_KI := 50
const KIME_PRIME_COST := 100
const KIME_PRIME_FLASH := 8
const KIME_PRIME_TICKS := 150
const KIME_READ_TICKS := 20
const KIME_DAMAGE_PCT := 140
const KIME_HITSTOP_BONUS := 6
const GUARD_SHATTER_STUN := 28

const DIRS := I.FORWARD | I.BACK | I.LEFT | I.RIGHT
const BUFFERED := I.LIGHT | I.HEAVY | I.JUMP | I.THROW | I.TECH_1 | I.TECH_2 | I.TECH_3 | I.CHARGE
const TECH_BUTTONS: Array[int] = [I.TECH_1, I.TECH_2, I.TECH_3]


static func step(prev: GameState, inputs: Array[InputFrame]) -> GameState:
	var s := prev.duplicate_state()
	s.tick += 1
	s.phase_tick += 1
	var pressed: Array[int] = [0, 0]
	for i in 2:
		var f := s.fighters[i]
		pressed[i] = inputs[i].buttons & ~f.prev_buttons
		f.prev_buttons = inputs[i].buttons

	match s.phase:
		P.INTRO:
			if s.phase_tick >= INTRO_TICKS:
				_set_phase(s, P.FIGHT)
				s.events.append({"type": &"fight"})
				for i in 2:
					_hook(s, i, s.mods[i].on_round_start)
			return s
		P.ROUND_END, P.MATCH_END:
			if s.hitstop > 0:
				s.hitstop -= 1
				return s
			var idle: Array[InputFrame] = [InputFrame.new(), InputFrame.new()]
			for i in 2:
				_control(s, i, idle[i], 0)
			_world(s)
			if s.phase == P.ROUND_END and s.phase_tick >= ROUND_END_TICKS:
				_next_round(s)
			return s

	for i in 2:
		_buffer_input(s.fighters[i], pressed[i])
	if s.hitstop > 0:
		s.hitstop -= 1
		return s
	if s.freeze > 0:
		s.freeze -= 1
		return s

	for i in 2:
		_control(s, i, inputs[i], pressed[i])
	_world(s)
	_resolve_attacks(s)
	_check_round(s)
	return s


static func reset_fighter(s: GameState, i: int) -> void:
	var f := s.fighters[i]
	var fresh := FighterState.new()
	for field in FighterState.FIELDS:
		if field not in [&"char_id", &"ki", &"rounds_won", &"prev_buttons"]:
			f.set(field, fresh.get(field))
	f.pos_x = -START_X if i == 0 else START_X
	f.face_x = 1000 if i == 0 else -1000
	f.health = max_health(s, i)
	f.ki = mini(max_ki(s, i), maxi(f.ki, s.mods[i].start_round_ki))


## Walk and dash speed percent for fighter i this round (Weighted Gi changes it by round).
static func _move_pct(s: GameState, i: int) -> int:
	var m := s.mods[i]
	return 100 + (m.round1_move_pct if s.round_num == 1 else m.later_move_pct)


static func _gain_ki(s: GameState, i: int, amount: int) -> void:
	var f := s.fighters[i]
	amount = amount * s.mods[i].charge_pct / 100
	var pct := 100 + (s.mods[i].round1_ki_gain_pct if s.round_num == 1 else 0)
	f.ki = mini(max_ki(s, i), f.ki + amount * pct / 100)


static func max_ki(s: GameState, i: int) -> int:
	return FighterState.MAX_KI + s.mods[i].max_ki_bonus


## Ki the fighter's super costs.
static func super_cost(s: GameState, i: int) -> int:
	return Moves.get_move(Moves.id_of(Moves.TECHS[s.fighters[i].char_id][3])).cost


static func max_health(s: GameState, i: int) -> int:
	return BASE_HEALTH[s.fighters[i].char_id] + s.mods[i].max_health_bonus


## Knockback fighter i's move deals to the rival: upgrades on both sides, then the rival's kit.
static func _knockback(s: GameState, i: int, m: Dictionary) -> int:
	return m.kb * s.mods[i].knockback_dealt_pct / 100 * s.mods[1 - i].knockback_taken_pct / 100 \
		* KB_TAKEN_PCT[s.fighters[1 - i].char_id] / 100


static func _hook(s: GameState, i: int, hook: Callable) -> void:
	if hook.is_valid():
		hook.call(s, i)


static func _set_phase(s: GameState, phase: int) -> void:
	s.phase = phase
	s.phase_tick = 0


static func _next_round(s: GameState) -> void:
	var a := s.fighters[0].rounds_won
	var b := s.fighters[1].rounds_won
	if maxi(a, b) >= s.rounds_to_win and a != b:
		s.match_winner = 0 if a > b else 1
		_set_phase(s, P.MATCH_END)
		s.events.append({"type": &"match_end", "who": s.match_winner})
		return
	s.round_num += 1
	s.timer = ROUND_TIME
	s.round_winner = -1
	s.hitstop = 0
	s.freeze = 0
	s.projectiles.fill(0)
	for i in 2:
		reset_fighter(s, i)
	_set_phase(s, P.INTRO)
	s.events.append({"type": &"round_start"})


static func _buffer_input(f: FighterState, pressed: int) -> void:
	var p := pressed & BUFFERED
	if p != 0:
		# Keep earlier presses so Q then R two ticks later still reads as the super.
		f.buf = (f.buf if f.buf_age < 4 else 0) | p
		f.buf_age = 0
	elif f.buf != 0:
		f.buf_age += 1
		if f.buf_age > BUFFER_TICKS:
			f.buf = 0


# --- per-fighter control -----------------------------------------------------

static func _enter(f: FighterState, action: int) -> void:
	f.action = action
	f.action_tick = 0
	if action not in [A.ATTACK, A.THROWING]:
		f.kime_strike = 0


static func _set_vel(f: FighterState, forward: int, right: int) -> void:
	f.vel_x = (f.face_x * forward - f.face_z * right) / 1000
	f.vel_z = (f.face_z * forward + f.face_x * right) / 1000


static func _friction(f: FighterState, pct: int = 84) -> void:
	f.vel_x = f.vel_x * pct / 100
	f.vel_z = f.vel_z * pct / 100


static func _dist(a: FighterState, b: FighterState) -> int:
	var dx := b.pos_x - a.pos_x
	var dz := b.pos_z - a.pos_z
	return Collision.isqrt(dx * dx + dz * dz)


static func _face(f: FighterState, opp: FighterState) -> void:
	var d := _dist(f, opp)
	if d > 100:
		f.face_x = (opp.pos_x - f.pos_x) * 1000 / d
		f.face_z = (opp.pos_z - f.pos_z) * 1000 / d


static func _axis(buttons: int) -> Vector2i:
	var fwd := int(buttons & I.FORWARD != 0) - int(buttons & I.BACK != 0)
	var side := int(buttons & I.RIGHT != 0) - int(buttons & I.LEFT != 0)
	return Vector2i(fwd, side)


static func _control(s: GameState, i: int, input: InputFrame, pressed: int) -> void:
	var f := s.fighters[i]
	var opp := s.fighters[1 - i]
	var mods := s.mods[i]
	f.dodge_age += 1
	f.tap_age += 1
	if input.held(I.BLOCK):
		f.block_ticks += 1
	elif f.action != A.BLOCKSTUN:
		f.block_ticks = 0
	if f.invuln > 0:
		f.invuln -= 1
	var dir_press := pressed & DIRS
	var double_tap := 0
	if dir_press != 0:
		if dir_press == f.tap_dir and f.tap_age <= TAP_WINDOW:
			double_tap = dir_press
		f.tap_dir = dir_press
		f.tap_age = 0
	var axis := _axis(input.buttons)
	f.walk_x = 0
	f.walk_z = 0
	var had_primed := f.kime_primed > 0
	var tick_read := f.kime_read > 0 and f.action not in [A.BLOCKSTUN, A.DODGE]

	match f.action:
		A.IDLE, A.BLOCK:
			_face(f, opp)
			var blocking := input.held(I.BLOCK)
			if _try_actions(s, i, input):
				pass
			elif _try_kime_prime(s, i):
				pass
			elif blocking and dir_press != 0:
				_start_dodge(s, i, dir_press)
			elif blocking:
				if f.action != A.BLOCK:
					_enter(f, A.BLOCK)
				_walk(f, opp, axis, WALK_SPEED[f.char_id] * _move_pct(s, i) / 100 / 2)
			elif double_tap != 0:
				_enter(f, A.DASH)
				f.dodge_dir = double_tap
				var d := _axis(double_tap)
				var speed := DASH_SPEED[f.char_id] * mods.dash_pct / 100 * _move_pct(s, i) / 100
				_set_vel(f, d.x * speed, d.y * speed)
				s.events.append({"type": &"dash", "who": i})
			else:
				if f.action != A.IDLE:
					_enter(f, A.IDLE)
				_walk(f, opp, axis, WALK_SPEED[f.char_id] * _move_pct(s, i) / 100)
		A.AIR:
			_face(f, opp)
			if not _try_actions(s, i, input):
				# light air drift
				if axis != Vector2i.ZERO:
					var tx := (f.face_x * axis.x - f.face_z * axis.y) * 55 / 1000
					var tz := (f.face_z * axis.x + f.face_x * axis.y) * 55 / 1000
					f.vel_x += clampi(tx - f.vel_x, -5, 5)
					f.vel_z += clampi(tz - f.vel_z, -5, 5)
		A.DASH:
			if f.action_tick >= 6 and _try_actions(s, i, input):
				pass
			elif f.action_tick >= DASH_TICKS:
				_enter(f, A.IDLE)
				_set_vel(f, 0, 0)
		A.AIRDASH:
			if f.action_tick >= 5 and _try_actions(s, i, input):
				pass
			elif f.action_tick >= AIRDASH_TICKS:
				_enter(f, A.AIR)
				_friction(f, 35)
		A.ATTACK:
			_control_attack(s, i, input)
		A.CHARGE:
			_set_vel(f, 0, 0)
			if f.action_tick >= KIME_PRIME_FLASH:
				_enter(f, A.IDLE)
		A.BLOCKSTUN:
			_friction(f)
			f.stun -= 1
			if f.stun <= 0:
				if input.held(I.BLOCK):
					_enter(f, A.BLOCK)
				else:
					_enter(f, A.IDLE)
					f.block_ticks = 0
		A.DODGE:
			if f.action_tick == 13:
				_friction(f, 25)
			elif f.action_tick > 13:
				_friction(f)
			if f.perfect == 1 and f.action_tick >= 6 and _try_actions(s, i, input):
				pass
			elif f.action_tick >= DODGE_TICKS:
				_enter(f, A.IDLE)
		A.HITSTUN:
			_friction(f)
			f.stun -= 1
			if f.stun <= 0:
				_end_combo(f)
				_enter(f, A.IDLE)
		A.LAUNCHED:
			f.stun -= 1
			var offstage := not _inside(f.pos_x, f.pos_z)
			if f.stun <= 0 and (offstage or f.combo_hits > 2 - mods.extra_air_dashes) and f.health > 0 \
					and (f.pos_y > 0 or offstage) and f.buf & I.JUMP != 0:
				f.buf = 0
				_end_combo(f)
				_enter(f, A.AIR)
				f.invuln = 16
				f.vel_y = 130 if offstage else 90
				f.jumps_used = 1
				f.air_dashes_used = 0
				_face(f, opp)
				s.events.append({"type": &"recover", "who": i})
		A.KNOCKDOWN:
			_friction(f)
			if f.action_tick >= 38:
				_enter(f, A.GETUP)
				f.invuln = 30 + mods.wakeup_invuln_bonus
				_face(f, opp)
				if axis != Vector2i.ZERO:
					_set_vel(f, axis.x * 70, axis.y * 70)
		A.GETUP:
			_friction(f, 93)
			if f.action_tick >= 28:
				_enter(f, A.IDLE)
				_set_vel(f, 0, 0)
		A.LAND:
			_friction(f, 70)
			if f.action_tick >= f.stun:
				_enter(f, A.IDLE)
		A.THROWING:
			_control_throw(s, i)
		A.KO:
			_friction(f, 90)

	if s.phase == P.FIGHT:
		if had_primed and f.kime_primed > 0:
			f.kime_primed -= 1
		if tick_read and f.kime_read > 0:
			f.kime_read -= 1


static func _walk(f: FighterState, opp: FighterState, axis: Vector2i, speed: int) -> void:
	var before := _dist(f, opp)
	var diag := 707 if axis.x != 0 and axis.y != 0 else 1000
	_set_vel(f, axis.x * speed * diag / 1000, axis.y * speed * diag / 1000)
	f.walk_x = axis.x
	f.walk_z = axis.y
	# Pure strafing orbits: correct the outward drift of a straight tangent step.
	if axis.x == 0 and axis.y != 0 and before > 600:
		var nx := f.pos_x + f.vel_x - opp.pos_x
		var nz := f.pos_z + f.vel_z - opp.pos_z
		var after := Collision.isqrt(nx * nx + nz * nz)
		if after > 0:
			f.vel_x = opp.pos_x + nx * before / after - f.pos_x
			f.vel_z = opp.pos_z + nz * before / after - f.pos_z


static func _end_combo(f: FighterState) -> void:
	f.combo_hits = 0
	f.combo_damage = 0
	f.juggle = 0
	f.spike_used = 0
	f.bounce = 0


static func _start_dodge(s: GameState, i: int, dir: int) -> void:
	var f := s.fighters[i]
	if f.dodge_age > 60:
		f.dodge_count = 0
		f.dodge_age = 0
	f.dodge_count += 1
	f.no_invuln = 1 if f.dodge_count >= 3 else 0
	f.perfect = 0
	f.dodge_dir = dir
	_enter(f, A.DODGE)
	var d := _axis(dir)
	_set_vel(f, d.x * DODGE_SPEED, d.y * DODGE_SPEED)
	s.events.append({"type": &"dodge", "who": i})


static func _try_kime_prime(s: GameState, i: int) -> bool:
	var f := s.fighters[i]
	if f.buf & I.CHARGE == 0 or f.airborne():
		return false
	if f.kime_primed > 0:
		f.buf &= ~I.CHARGE
		return false
	if f.ki < KIME_PRIME_COST:
		s.events.append({"type": &"no_ki", "who": i})
		f.buf &= ~I.CHARGE
		return false
	f.buf = 0
	f.ki -= KIME_PRIME_COST
	f.kime_primed = KIME_PRIME_TICKS
	_enter(f, A.CHARGE)
	_set_vel(f, 0, 0)
	s.events.append({"type": &"kime_prime", "who": i})
	return true


## Consumes a buffered press if the fighter can act on it right now.
static func _try_actions(s: GameState, i: int, input: InputFrame) -> bool:
	var f := s.fighters[i]
	var air := f.airborne()
	var techs: Array = techs_of(s, i)
	var qr := I.TECH_1 | I.TECH_2
	if not air and (f.buf | input.buttons) & qr == qr and f.buf & qr != 0 \
			and f.ki >= Moves.get_move(Moves.id_of(techs[3])).cost:
		_start_move(s, i, techs[3])
		return true
	for t in 3:
		var mask := TECH_BUTTONS[t]
		if f.buf & mask == 0:
			continue
		var m := Moves.get_move(Moves.id_of(techs[t]))
		if f.ki >= m.cost and (not air or m.air or (m.recoil and not _inside(f.pos_x, f.pos_z))):
			_start_move(s, i, techs[t])
			return true
		s.events.append({"type": &"no_ki", "who": i})
		f.buf &= ~mask
	if f.buf & I.THROW != 0 and not air:
		_start_move(s, i, throw_variant(input.buttons))
		return true
	if f.buf & I.HEAVY != 0:
		if air:
			_start_move(s, i, "spike" if input.held(I.BACK) else "air_heavy")
		elif input.held(I.BACK):
			_start_move(s, i, "launcher")
		elif input.held(I.FORWARD):
			_start_move(s, i, "heavy_f")
		elif input.held(I.LEFT) or input.held(I.RIGHT):
			_start_move(s, i, "sweep")
		else:
			_start_move(s, i, "heavy")
		return true
	if f.buf & I.LIGHT != 0:
		_start_move(s, i, "air1" if air else "l1")
		return true
	if f.buf & I.JUMP != 0:
		var axis := _axis(input.buttons)
		if not air:
			f.buf &= ~I.JUMP
			_enter(f, A.AIR)
			f.jumps_used = 1
			f.vel_y = JUMP_VELOCITY
			_set_vel(f, axis.x * 70, axis.y * 70)
			s.events.append({"type": &"jump", "who": i})
			return true
		if axis != Vector2i.ZERO and f.air_dashes_used < 1 + s.mods[i].extra_air_dashes:
			f.buf &= ~I.JUMP
			_enter(f, A.AIRDASH)
			f.air_dashes_used += 1
			f.dodge_dir = input.buttons & DIRS
			var speed := AIRDASH_SPEED * s.mods[i].dash_pct / 100 * _move_pct(s, i) / 100
			_set_vel(f, axis.x * speed, axis.y * speed)
			f.vel_y = 0
			s.events.append({"type": &"airdash", "who": i})
			return true
		if f.jumps_used < 2:
			f.buf &= ~I.JUMP
			_enter(f, A.AIR)
			f.jumps_used = 2
			f.vel_y = DOUBLE_JUMP_VELOCITY
			_set_vel(f, axis.x * 70, axis.y * 70)
			s.events.append({"type": &"double_jump", "who": i})
			return true
	return false


static func _kime_eligible(m: Dictionary) -> bool:
	if m.super or m.damage <= 0:
		return false
	return m.heavy or m.tech or m.name.begins_with("throw_")


static func _consume_kime(f: FighterState, clear_latch: bool = true) -> void:
	if f.kime_strike == 2:
		f.kime_read = 0
	elif f.kime_strike == 1:
		f.kime_primed = 0
	if clear_latch:
		f.kime_strike = 0


static func _start_move(s: GameState, i: int, move_name: String) -> void:
	var f := s.fighters[i]
	var opp := s.fighters[1 - i]
	f.buf = 0
	_face(f, opp)
	f.hits_done = 0
	f.connected = 0
	f.charge_held = 0
	f.perfect = 0
	f.kime_strike = 0
	move_name = Moves.normal(f.char_id, move_name)
	f.move_id = Moves.id_of(move_name)
	var m := Moves.get_move(f.move_id)
	if _kime_eligible(m):
		if f.kime_read > 0:
			f.kime_strike = 2
		elif f.kime_primed > 0:
			f.kime_strike = 1
	if move_name.begins_with("throw_"):
		f.ki -= m.cost ## command grabs are techniques
		_enter(f, A.THROWING)
		f.stun = 0 ## 0 = reaching, 1 = holding
		_set_vel(f, m.lunge if m.lunge > 0 else 45, 0)
		s.events.append({"type": &"throw_try", "who": i, "move": move_name})
		return
	f.move_tick = 0
	_enter(f, A.ATTACK)
	f.ki -= m.cost
	f.invuln = maxi(f.invuln, m.invuln)
	if not m.air and not f.airborne():
		_set_vel(f, 0, 0)
	if m.recoil and f.airborne() and not _inside(f.pos_x, f.pos_z):
		# a ki shot fired off the ring kicks the shooter back toward it
		f.vel_y = maxi(f.vel_y, 95)
		var len := maxi(1, Collision.isqrt(f.pos_x * f.pos_x + f.pos_z * f.pos_z))
		f.vel_x = -f.pos_x * 70 / len
		f.vel_z = -f.pos_z * 70 / len
		s.events.append({"type": &"recoil", "who": i})
	if m.backstep > 0:
		_set_vel(f, -m.backstep, 0)
	if m.super:
		s.freeze = SUPER_FREEZE
		s.freeze_owner = i
		s.events.append({"type": &"super", "who": i})
	else:
		s.events.append({"type": &"swing", "who": i, "move": move_name})


static func _control_attack(s: GameState, i: int, input: InputFrame) -> void:
	var f := s.fighters[i]
	var opp := s.fighters[1 - i]
	var m := Moves.get_move(f.move_id)
	var t := f.move_tick
	var active_end: int = m.startup + m.active

	# cancels
	if not m.super:
		var contact := f.connected != 0
		if m.chain_light != "" and f.buf & I.LIGHT != 0 and (contact and t >= m.startup or t >= active_end + 1):
			if m.chain_light != "l4" or s.mods[i].light_fourth_hit > 0:
				_start_move(s, i, m.chain_light)
				return
		if contact and t >= m.startup + 1:
			if not m.heavy and not m.tech and _try_kime_prime(s, i):
				return
			if m.chain_heavy and f.buf & I.HEAVY != 0:
				_try_actions(s, i, input)
				return
			if m.cancel_tech and not m.tech and f.buf & (I.TECH_1 | I.TECH_2 | I.TECH_3) != 0:
				if _try_actions(s, i, input):
					return
			if m.launcher and f.connected == 1 and input.held(I.JUMP) and t >= m.startup + 5:
				f.buf = 0
				_enter(f, A.AIR)
				f.jumps_used = 1
				f.vel_y = opp.vel_y + 55
				_face(f, opp)
				_set_vel(f, clampi((_dist(f, opp) - 800) / 12, 0, 80), 0)
				s.events.append({"type": &"jump", "who": i})
				return

	if t < m.startup and (m.track or m.super or t < m.startup / 2):
		_face(f, opp)

	if m.charge > 0 and t == m.startup - 6 and input.held(tech_button(s, i, m.name)) \
			and f.charge_held < m.charge:
		f.charge_held += 1
		if f.charge_held == m.charge:
			s.events.append({"type": &"charge_full", "who": i})
		return

	if m.teleport != "" and t == m.startup:
		_teleport(s, i, m.teleport, input)

	if m.dive:
		if t < m.startup:
			f.vel_y = 60 if f.pos_y < 1200 else 8
			_friction(f)
		else:
			_set_vel(f, 165, 0)
			f.vel_y = -105
	elif m.rise != 0:
		if t == m.startup:
			f.vel_y = m.rise
			_set_vel(f, 30, 0)
	elif m.super:
		# dash in until the first hit lands, then plant
		if t >= 2 and t < active_end and f.hits_done == 0 and _dist(f, opp) > 900:
			_face(f, opp)
			_set_vel(f, mini(m.lunge, _dist(f, opp) - 850), 0)
			f.vel_y = clampi((opp.pos_y - f.pos_y) / 6, -60, 60)
		else:
			_friction(f, 50)
			f.vel_y = 0
	elif not m.air and not f.airborne():
		if t >= m.startup / 3 and t < active_end and m.lunge > 0 and _dist(f, opp) > 900 and f.connected == 0:
			_set_vel(f, mini(m.lunge, _dist(f, opp) - 850), 0)
		else:
			_friction(f, 70)

	if m.projectile and t == m.startup:
		_spawn_projectile(s, i, m)
	if m.clears_shots and t >= m.startup and t < active_end:
		_clear_shots(s, i, 1800)

	f.move_tick += 1
	if f.move_tick >= Moves.total(m) and not m.dive:
		_enter(f, A.AIR if f.airborne() else A.IDLE)
	elif m.dive and f.move_tick >= m.startup + m.active:
		_enter(f, A.AIR)


## The throw picked by the direction held as it starts.
static func throw_variant(buttons: int) -> String:
	if buttons & I.FORWARD != 0:
		return "throw_fwd"
	if buttons & I.BACK != 0:
		return "throw_slam"
	if buttons & I.LEFT != 0:
		return "throw_left"
	if buttons & I.RIGHT != 0:
		return "throw_right"
	return "throw_neutral"


## The key that starts a technique, so holding that same key charges it.
static func tech_button(s: GameState, i: int, move_name: String) -> int:
	return TECH_BUTTONS[maxi(0, techs_of(s, i).find(move_name))]


## Q, R, F and super for fighter i: the kit's, with learned techniques swapped in.
static func techs_of(s: GameState, i: int) -> Array:
	var kit: Array = Moves.TECHS[s.fighters[i].char_id]
	var over: Array = s.mods[i].techs
	if over.is_empty():
		return kit
	var out := kit.duplicate()
	for k in mini(3, over.size()):
		if over[k] != "":
			out[k] = over[k]
	return out


static func _teleport(s: GameState, i: int, kind: String, input: InputFrame) -> void:
	var f := s.fighters[i]
	var opp := s.fighters[1 - i]
	s.events.append({"type": &"teleport", "who": i,
		"from": Vector3i(f.pos_x, f.pos_y, f.pos_z)})
	if kind == "behind":
		f.pos_x = opp.pos_x - opp.face_x * 1100 / 1000
		f.pos_z = opp.pos_z - opp.face_z * 1100 / 1000
	else:
		var axis := _axis(input.buttons)
		if axis == Vector2i.ZERO:
			axis = Vector2i(0, -1)
		f.pos_x += (f.face_x * axis.x - f.face_z * axis.y) * 2600 / 1000
		f.pos_z += (f.face_z * axis.x + f.face_x * axis.y) * 2600 / 1000
	f.pos_x = clampi(f.pos_x, -RING_HALF + 200, RING_HALF - 200)
	f.pos_z = clampi(f.pos_z, -RING_HALF + 200, RING_HALF - 200)
	f.pos_y = maxi(f.pos_y, 0)
	_face(f, opp)


static func _control_throw(s: GameState, i: int) -> void:
	var f := s.fighters[i]
	var opp := s.fighters[1 - i]
	var m := Moves.get_move(f.move_id)
	if f.stun == 0:
		# reaching: active on ticks 5-6, 25 ticks of recovery on a miss
		if f.action_tick >= 5 and f.action_tick <= 7 and _throwable(opp) and not f.airborne():
			_face(f, opp)
			var front := f.face_x * (opp.pos_x - f.pos_x) + f.face_z * (opp.pos_z - f.pos_z) > 0
			if front and _dist(f, opp) <= (m.grab_range if m.grab_range > 0 else THROW_RANGE):
				if opp.action == A.THROWING:
					_tech_throw(s, i, true)
					return
				f.stun = 1
				_enter(f, A.THROWING)
				_end_combo(opp)
				_enter(opp, A.THROWN)
				opp.face_x = -f.face_x
				opp.face_z = -f.face_z
				opp.pos_x = f.pos_x + f.face_x * 800 / 1000
				opp.pos_z = f.pos_z + f.face_z * 800 / 1000
				_set_vel(f, 0, 0)
				_set_vel(opp, 0, 0)
				opp.buf = 0
				s.events.append({"type": &"grab", "who": i})
				return
		_friction(f, 75)
		if f.action_tick >= 32:
			_enter(f, A.IDLE)
		return
	if opp.action != A.THROWN:
		if f.action_tick >= Moves.total(m):
			_enter(f, A.IDLE)
		return
	if f.action_tick <= THROW_TECH_TICKS and opp.buf & I.THROW != 0 and not m.no_tech:
		_tech_throw(s, i)
		return
	if f.action_tick == m.startup:
		var is_kime := f.kime_strike != 0
		if is_kime:
			_consume_kime(f)
		var dmg: int = m.damage * s.mods[i].damage_pct / 100
		if is_kime:
			dmg = dmg * KIME_DAMAGE_PCT / 100
		opp.health = maxi(0, opp.health - dmg)
		_gain_ki(s, i, 15)
		_gain_ki(s, 1 - i, dmg / 20)
		opp.combo_hits = 1
		opp.combo_damage = dmg
		opp.juggle = JUGGLE_LIMIT
		_enter(opp, A.LAUNCHED)
		opp.stun = 30
		opp.react = 2
		var kb := _knockback(s, i, m)
		var toss: Array = m.toss
		opp.vel_x = (f.face_x * toss[0] - f.face_z * toss[1]) * kb / 1000000
		opp.vel_z = (f.face_z * toss[0] + f.face_x * toss[1]) * kb / 1000000
		opp.vel_y = m.pop
		opp.pos_y = 600
		s.hitstop = 8 + (KIME_HITSTOP_BONUS if is_kime else 0)
		var hit_pos := Vector3i(opp.pos_x, opp.pos_y + 600, opp.pos_z)
		s.events.append({"type": &"hit", "who": 1 - i, "strength": 3, "damage": dmg, "pos": hit_pos})
		if is_kime:
			s.events.append({"type": &"kime_hit", "who": i, "pos": hit_pos, "damage": dmg})


static func _throwable(f: FighterState) -> bool:
	return f.invuln == 0 and not f.airborne() and f.action in [A.IDLE, A.BLOCK, A.BLOCKSTUN,
		A.ATTACK, A.DASH, A.CHARGE, A.THROWING, A.LAND, A.DODGE] \
		and not (f.action == A.DODGE and f.action_tick >= 3 and f.action_tick <= 14 and f.no_invuln == 0)


static func _tech_throw(s: GameState, i: int, clash: bool = false) -> void:
	for k in 2:
		var f := s.fighters[k]
		f.buf = 0
		_enter(f, A.BLOCKSTUN)
		f.stun = 18
		_face(f, s.fighters[1 - k])
		_set_vel(f, -120, 0)
	if clash:
		_gain_ki(s, 0, THROW_BREAK_KI)
		_gain_ki(s, 1, THROW_BREAK_KI)
	else:
		_gain_ki(s, 1 - i, THROW_BREAK_KI)
	s.events.append({"type": &"throw_tech", "who": i,
		"pos": Vector3i((s.fighters[0].pos_x + s.fighters[1].pos_x) / 2, 1200,
			(s.fighters[0].pos_z + s.fighters[1].pos_z) / 2)})


# --- physics -----------------------------------------------------------------

static func _inside(x: int, z: int) -> bool:
	return absi(x) <= RING_HALF and absi(z) <= RING_HALF


static func _world(s: GameState) -> void:
	for i in 2:
		_physics(s, i)
	_push_apart(s)
	_projectiles(s)
	for f in s.fighters:
		f.action_tick += 1


static func _physics(s: GameState, i: int) -> void:
	var f := s.fighters[i]
	if f.action == A.THROWN:
		return
	var m := Moves.get_move(f.move_id if f.action == A.ATTACK else 0)
	var was_air := f.airborne()
	var was_inside := _inside(f.pos_x, f.pos_z)
	f.pos_x += f.vel_x
	f.pos_y += f.vel_y
	f.pos_z += f.vel_z

	# Walking and dashing never step off the ring; only jumps and knockback can.
	# Training has no ring-outs: the edge is a wall for everything.
	if s.training or (not was_air and was_inside and f.action not in [A.HITSTUN, A.LAUNCHED, A.KO]):
		f.pos_x = clampi(f.pos_x, -RING_HALF, RING_HALF)
		f.pos_z = clampi(f.pos_z, -RING_HALF, RING_HALF)
	# Below the rim, the ring's side wall is solid.
	if f.pos_y < 0 and not was_inside and _inside(f.pos_x, f.pos_z):
		f.pos_x -= f.vel_x
		f.pos_z -= f.vel_z
	if s.phase == P.FIGHT and was_inside and not _inside(f.pos_x, f.pos_z) \
			and f.action in [A.HITSTUN, A.LAUNCHED]:
		_hook(s, 1 - i, s.mods[1 - i].on_ring_out_knockback)
	var floor_y := 0 if _inside(f.pos_x, f.pos_z) else OUT_FLOOR

	if f.pos_y > floor_y or f.vel_y > 0:
		var floats: bool = f.action == A.AIRDASH or m.super or m.dive
		if not floats:
			var g := GRAVITY
			if f.action == A.LAUNCHED:
				_friction(f, 97) ## air drag keeps ring-outs earned
				g = (LAUNCH_GRAVITY * (100 + 5 * f.combo_hits) + 50) / 100
			f.vel_y -= g
		if f.action in [A.IDLE, A.BLOCK, A.DASH, A.CHARGE, A.LAND]:
			_enter(f, A.AIR)
			f.jumps_used = maxi(f.jumps_used, 1)
		elif f.action == A.HITSTUN:
			_enter(f, A.LAUNCHED)
	if f.pos_y <= floor_y and f.vel_y <= 0:
		f.pos_y = floor_y
		f.vel_y = 0
		if was_air:
			_land(s, i, m)
		f.jumps_used = 0
		f.air_dashes_used = 0


static func _land(s: GameState, i: int, m: Dictionary) -> void:
	var f := s.fighters[i]
	if f.action == A.LAUNCHED:
		if f.bounce == 1:
			f.bounce = 0
			f.vel_y = 125
			f.pos_y += 1
			f.stun = maxi(f.stun, 30)
			s.events.append({"type": &"bounce", "who": i, "pos": Vector3i(f.pos_x, f.pos_y, f.pos_z)})
		else:
			_end_combo(f)
			_enter(f, A.KO if f.health <= 0 else A.KNOCKDOWN)
			if f.health <= 0:
				f.action_tick = 40 ## already down
			s.events.append({"type": &"knockdown", "who": i, "pos": Vector3i(f.pos_x, f.pos_y, f.pos_z)})
	elif f.action in [A.AIR, A.AIRDASH, A.ATTACK]:
		var lag := 4
		if f.action == A.ATTACK:
			if not m.air and m.rise == 0:
				return
			lag = 14 if m.dive or m.rise != 0 else 6
		_enter(f, A.LAND)
		f.stun = lag
		s.events.append({"type": &"land", "who": i, "pos": Vector3i(f.pos_x, f.pos_y, f.pos_z)})


static func _push_apart(s: GameState) -> void:
	var a := s.fighters[0]
	var b := s.fighters[1]
	if a.action == A.THROWN or b.action == A.THROWN or a.action == A.KO or b.action == A.KO:
		return
	if absi(a.pos_y - b.pos_y) > 1300:
		return
	var d := _dist(a, b)
	if d >= PUSH_DIST:
		return
	var nx := 1000
	var nz := 0
	if d > 0:
		nx = (b.pos_x - a.pos_x) * 1000 / d
		nz = (b.pos_z - a.pos_z) * 1000 / d
	var push := (PUSH_DIST - d + 1) / 2
	for k in 2:
		var f := s.fighters[k]
		var sgn := -1 if k == 0 else 1
		# decided before the push: once outside, the lower floor reads as airborne
		var held_in := _inside(f.pos_x, f.pos_z) and not f.airborne() \
			and f.action not in [A.HITSTUN, A.LAUNCHED]
		f.pos_x += sgn * nx * push / 1000
		f.pos_z += sgn * nz * push / 1000
		if held_in:
			f.pos_x = clampi(f.pos_x, -RING_HALF, RING_HALF)
			f.pos_z = clampi(f.pos_z, -RING_HALF, RING_HALF)


# --- combat ------------------------------------------------------------------

static func _hurt_height(f: FighterState) -> int:
	return 900 if f.action == A.LAUNCHED else BODY_HEIGHT


static func _hittable(f: FighterState) -> bool:
	if f.invuln > 0 or f.action in [A.KNOCKDOWN, A.GETUP, A.THROWN, A.KO]:
		return false
	if f.action == A.THROWING and f.stun == 1:
		return false
	return not (f.action == A.LAUNCHED and f.juggle >= JUGGLE_LIMIT)


## The move tick that hit resolution looks at: the one _control_attack just ran.
static func attack_tick(att: FighterState) -> int:
	return att.move_tick - 1


## World spheres (x, y, z, radius) of move `m` on move tick `tick`. Empty outside the
## active window. The debug view draws these, so it cannot drift from hit tests.
static func attack_spheres(att: FighterState, m: Dictionary, tick: int,
		slack: int = 0) -> Array[Vector4i]:
	var out: Array[Vector4i] = []
	var index: int = tick - m.startup
	if index < 0 or index >= m.boxes.size():
		return out
	for box: Array in m.boxes[index]:
		out.append(Vector4i(att.pos_x + att.face_x * box[0] / 1000, att.pos_y + box[1],
			att.pos_z + att.face_z * box[0] / 1000, box[2] + slack))
	return out


static func _attack_overlaps(att: FighterState, def: FighterState, m: Dictionary,
		slack: int = 0) -> bool:
	for sphere in attack_spheres(att, m, attack_tick(att), slack):
		if Collision.capsule_sphere(def.pos_x, def.pos_y, def.pos_z, BODY_RADIUS,
				_hurt_height(def), sphere.x, sphere.y, sphere.z, sphere.w):
			return true
	return false


static func _resolve_attacks(s: GameState) -> void:
	# Collect first, then apply, so simultaneous hits trade.
	var hits: Array = []
	for i in 2:
		var att := s.fighters[i]
		var def := s.fighters[1 - i]
		if att.action != A.ATTACK:
			continue
		var m := Moves.get_move(att.move_id)
		var t := attack_tick(att)
		if m.damage == 0 or m.projectile or t < m.startup or t >= m.startup + m.active:
			continue
		if att.hits_done >= m.hits:
			continue
		if m.hit_every > 0 and att.hits_done > 0 and t < m.startup + att.hits_done * m.hit_every:
			continue
		var super_lock: bool = m.hits > 1 and att.connected == 1
		if not super_lock:
			if not _hittable(def):
				continue
			# A dodge counts as "perfect" even if it already carried you just out of reach.
			if def.action == A.DODGE and _attack_overlaps(att, def, m, DODGE_GRACE) and _evades(s, 1 - i, m):
				continue
			if not _attack_overlaps(att, def, m):
				continue
		var hit := m
		if m.finisher != "" and att.hits_done == m.hits - 1:
			hit = Moves.get_move(Moves.id_of(m.finisher))
		hits.append([i, hit])
	for h: Array in hits:
		var att := s.fighters[h[0]]
		att.hits_done += 1
		att.connected = _apply_hit(s, h[0], h[1], att.face_x, att.face_z,
			Vector3i((att.pos_x + s.fighters[1 - h[0]].pos_x) / 2,
				s.fighters[1 - h[0]].pos_y + clampi(Moves.get_move(att.move_id).y, 500, 1400),
				(att.pos_z + s.fighters[1 - h[0]].pos_z) / 2))
		if att.connected == 1 and h[1].launcher: ## after this hit's own writes
			_hook(s, h[0], s.mods[h[0]].on_launcher_hit)


## True if the defender's dodge beats this attack. Handles the perfect dodge reward.
static func _evades(s: GameState, i: int, m: Dictionary) -> bool:
	var f := s.fighters[i]
	var t := f.action_tick - 1
	if f.no_invuln == 1 or t < 3 or t > 14:
		return false
	var bonus := s.mods[i].perfect_dodge_window_bonus
	if t <= 8 + bonus:
		if f.perfect == 0:
			f.perfect = 1
			f.kime_read = KIME_READ_TICKS
			_gain_ki(s, i, s.mods[i].perfect_dodge_ki)
			s.hitstop = 10
			s.events.append({"type": &"perfect", "who": i, "pos": Vector3i(f.pos_x, f.pos_y, f.pos_z)})
			_hook(s, i, s.mods[i].on_perfect_dodge)
		return true
	return not m.track or f.perfect == 1


## Returns 1 for a hit, 2 for a block.
static func _apply_hit(s: GameState, i: int, m: Dictionary, dir_x: int, dir_z: int,
		pos: Vector3i, bonus_damage: int = 0, from_projectile: bool = false,
		proj_kime: bool = false) -> int:
	var att := s.fighters[i]
	var def := s.fighters[1 - i]
	var amods := s.mods[i]
	var dmods := s.mods[1 - i]
	var is_kime := proj_kime if from_projectile else att.kime_strike != 0
	var base: int = (m.damage + bonus_damage) * amods.damage_pct / 100
	if m.heavy:
		base = base * amods.heavy_damage_pct / 100
	var kb := _knockback(s, i, m)
	var airborne := def.airborne() or def.action == A.LAUNCHED
	var front := def.face_x * dir_x + def.face_z * dir_z <= 0

	var countered: bool = _in_counter(def) and not m.super
	var blocked: bool = not countered and def.action in [A.BLOCK, A.BLOCKSTUN] and not airborne and front and not m.unblockable
	if is_kime and not from_projectile:
		_consume_kime(att, countered or blocked or m.hits <= 1)

	# counter stance: the hit is caught and answered (tournament addendum, Counterfighter)
	if countered:
		_gain_ki(s, 1 - i, PARRY_KI)
		s.hitstop = maxi(s.hitstop, 12)
		s.events.append({"type": &"parry", "who": 1 - i, "pos": pos})
		_start_move(s, 1 - i, Moves.get_move(def.move_id).counter)
		def.invuln = maxi(def.invuln, 16)
		return 2

	if blocked:
		if is_kime:
			_enter(def, A.HITSTUN)
			def.stun = GUARD_SHATTER_STUN
			def.react = 2
			def.buf = 0
			var shatter_push: int = mini(45, maxi(15, kb * 3 / 10))
			def.vel_x = dir_x * shatter_push / 1000
			def.vel_z = dir_z * shatter_push / 1000
			s.hitstop = maxi(s.hitstop, m.hitstop + KIME_HITSTOP_BONUS)
			s.events.append({"type": &"guard_shatter", "who": 1 - i, "pos": pos})
			return 2
		var just_guard := def.action == A.BLOCK and def.block_ticks > 0 and def.block_ticks <= JUST_GUARD_TICKS
		_enter(def, A.BLOCKSTUN)
		if just_guard:
			def.block_ticks = JUST_GUARD_TICKS + 1
			def.stun = maxi(1, m.blockstun - JUST_GUARD_STUN_REDUCE)
			def.kime_read = KIME_READ_TICKS
			_gain_ki(s, 1 - i, JUST_GUARD_KI)
		else:
			def.stun = m.blockstun
			if m.tech and def.health > 1:
				def.health = maxi(1, def.health - base / 10)
			_gain_ki(s, 1 - i, 5)
		var push: int = maxi(35, kb * 6 / 10)
		def.vel_x = dir_x * push / 1000
		def.vel_z = dir_z * push / 1000
		s.hitstop = maxi(s.hitstop, maxi(2, m.hitstop - 2))
		s.events.append({"type": &"block", "who": 1 - i, "pos": pos, "strength": 2 if m.heavy or m.tech else 1})
		if just_guard:
			s.events.append({"type": &"just_guard", "who": 1 - i, "pos": pos})
		return 2

	var counter_hit := false
	if def.action == A.ATTACK:
		var dm := Moves.get_move(def.move_id)
		var dt := attack_tick(def)
		counter_hit = dt < dm.startup or dt >= dm.startup + dm.active

	def.combo_hits += 1
	var scale := 100
	for n in range(4, def.combo_hits + 1):
		scale = maxi(30, scale * 90 / 100)
	var dmg := maxi(1, base * scale / 100)
	if is_kime:
		dmg = dmg * KIME_DAMAGE_PCT / 100
	var kime_fx := is_kime and (from_projectile or att.hits_done == 1)
	def.health = maxi(0, def.health - dmg)
	def.combo_damage += dmg
	if not m.super and m.cost == 0:
		_gain_ki(s, i, m.ki)
	if counter_hit:
		if not m.super:
			_gain_ki(s, i, COUNTER_HIT_KI)
		s.events.append({"type": &"counter_hit", "who": i, "pos": pos})
	_gain_ki(s, 1 - i, dmg / 20)
	var hs: int = m.hitstop + (KIME_HITSTOP_BONUS if kime_fx else 0)
	var strength := 1
	if m.heavy or m.tech:
		strength = 2
	if hs >= 9:
		strength = 3
	s.hitstop = maxi(s.hitstop, hs)
	s.events.append({"type": &"hit", "who": 1 - i, "strength": strength, "damage": dmg,
		"pos": pos, "tech": m.tech})
	if kime_fx:
		s.events.append({"type": &"kime_hit", "who": i, "pos": pos, "damage": dmg})

	# super armor: take the damage, keep acting
	if def.action == A.ATTACK and def.health > 0:
		var dm := Moves.get_move(def.move_id)
		if dm.launcher and dmods.launcher_armor > 0 and def.move_tick <= dm.startup and not m.super:
			return 1
		if dm.armor > 0 and def.move_tick < dm.startup + dm.active and not m.super:
			return 1

	if att.airborne() and not m.super and not m.dive and m.rise == 0:
		att.vel_y = maxi(att.vel_y, 55)
		att.vel_x = att.vel_x / 2
		att.vel_z = att.vel_z / 2

	def.stun = m.hitstun
	def.react = strength - 1
	def.buf = 0
	var vx: int = dir_x * kb / 1000
	var vz: int = dir_z * kb / 1000
	var lethal := def.health <= 0
	if airborne:
		def.juggle += m.juggle
	if m.launch > 0 or m.knockdown > 0 or airborne or lethal:
		var vy: int = m.pop
		if m.launch > 0:
			vy = m.launch
		elif m.knockdown > 0:
			vy = m.knockdown
		if m.spike and airborne:
			vy = -240
			if def.spike_used == 0:
				def.spike_used = 1
				def.bounce = 1
		# multi-hits hold the victim in place until the finisher
		if m.hits > 1:
			vy = 45
			vx = 0
			vz = 0
		if lethal:
			vy = maxi(vy, 120)
			vx = dir_x * maxi(kb, 110) / 1000
			vz = dir_z * maxi(kb, 110) / 1000
		_enter(def, A.LAUNCHED)
		def.vel_y = vy
		if vy > 0 and def.pos_y <= 0:
			def.pos_y = maxi(def.pos_y, 1)
	else:
		_enter(def, A.HITSTUN)
	def.vel_x = vx
	def.vel_z = vz
	return 1


# --- projectiles -------------------------------------------------------------

static func _spawn_projectile(s: GameState, i: int, m: Dictionary) -> void:
	var f := s.fighters[i]
	var opp := s.fighters[1 - i]
	var stride := GameState.PROJECTILE_STRIDE
	for k in GameState.MAX_PROJECTILES:
		var at := k * stride
		if s.projectiles[at] != 0:
			continue
		var d := maxi(1, _dist(f, opp))
		var bonus: int = m.damage * m.charge_pct * f.charge_held / (100 * m.charge) if m.charge > 0 else 0
		var speed: int = m.shot_speed + f.charge_held
		var kime := 1 if f.kime_strike != 0 else 0
		if kime != 0:
			_consume_kime(f)
		var values := [f.move_id, i, f.pos_x + f.face_x * 800 / 1000, f.pos_y + 1100,
			f.pos_z + f.face_z * 800 / 1000, f.face_x * speed / 1000,
			f.face_z * speed / 1000, mini(100, d / 60 + 60), bonus, kime]
		for v in stride:
			s.projectiles[at + v] = values[v]
		s.events.append({"type": &"burst", "who": i})
		return


## A charged orb grows with the bonus damage stored in its last slot.
## Slot 0 of a live projectile is the id of the move that fired it.
static func projectile_radius(s: GameState, k: int) -> int:
	return Moves.get_move(s.projectiles[k * GameState.PROJECTILE_STRIDE]).r \
		+ s.projectiles[k * GameState.PROJECTILE_STRIDE + 8] * 3


## Removes enemy shots within `reach` mm of fighter i.
static func _clear_shots(s: GameState, i: int, reach: int) -> void:
	var f := s.fighters[i]
	for k in GameState.MAX_PROJECTILES:
		var at := k * GameState.PROJECTILE_STRIDE
		if s.projectiles[at] == 0 or s.projectiles[at + 1] == i:
			continue
		var dx := s.projectiles[at + 2] - f.pos_x
		var dz := s.projectiles[at + 4] - f.pos_z
		if Collision.isqrt(dx * dx + dz * dz) <= reach:
			s.projectiles[at] = 0
			s.events.append({"type": &"shot_cleared", "who": i,
				"pos": Vector3i(s.projectiles[at + 2], s.projectiles[at + 3], s.projectiles[at + 4])})


## True while fighter f is in the active ticks of a counter stance.
static func _in_counter(f: FighterState) -> bool:
	if f.action != A.ATTACK:
		return false
	var cm := Moves.get_move(f.move_id)
	return cm.counter != "" and f.move_tick >= cm.startup and f.move_tick < cm.startup + cm.active


## A clashing shot cancels the first enemy shot it touches. Returns true if it did.
static func _clash(s: GameState, k: int) -> bool:
	var stride := GameState.PROJECTILE_STRIDE
	var at := k * stride
	for j in GameState.MAX_PROJECTILES:
		var bt := j * stride
		if j == k or s.projectiles[bt] == 0 or s.projectiles[bt + 1] == s.projectiles[at + 1]:
			continue
		var dx := s.projectiles[bt + 2] - s.projectiles[at + 2]
		var dz := s.projectiles[bt + 4] - s.projectiles[at + 4]
		if Collision.isqrt(dx * dx + dz * dz) <= projectile_radius(s, k) + projectile_radius(s, j):
			s.events.append({"type": &"shot_cleared", "who": s.projectiles[at + 1],
				"pos": Vector3i(s.projectiles[at + 2], s.projectiles[at + 3], s.projectiles[at + 4])})
			s.projectiles[at] = 0
			s.projectiles[bt] = 0
			return true
	return false


static func _projectiles(s: GameState) -> void:
	var stride := GameState.PROJECTILE_STRIDE
	for k in GameState.MAX_PROJECTILES:
		var at := k * stride
		if s.projectiles[at] == 0:
			continue
		var owner := s.projectiles[at + 1]
		s.projectiles[at + 2] += s.projectiles[at + 5]
		s.projectiles[at + 4] += s.projectiles[at + 6]
		s.projectiles[at + 7] -= 1
		var x := s.projectiles[at + 2]
		var y := s.projectiles[at + 3]
		var z := s.projectiles[at + 4]
		var def := s.fighters[1 - owner]
		var m := Moves.get_move(s.projectiles[at])
		if m.clash and _clash(s, k):
			continue
		if s.phase == P.FIGHT and _hittable(def) \
				and Collision.capsule_sphere(def.pos_x, def.pos_y, def.pos_z, BODY_RADIUS,
					_hurt_height(def), x, y, z, projectile_radius(s, k)):
			if def.action == A.DODGE and _evades(s, 1 - owner, m):
				continue
			if _in_counter(def):
				# a counter stance sends the shot back
				_gain_ki(s, 1 - owner, PARRY_KI)
				s.projectiles[at + 1] = 1 - owner
				s.projectiles[at + 5] = -s.projectiles[at + 5]
				s.projectiles[at + 6] = -s.projectiles[at + 6]
				s.projectiles[at + 7] = 60
				s.hitstop = maxi(s.hitstop, 8)
				s.events.append({"type": &"parry", "who": 1 - owner, "pos": Vector3i(x, y, z)})
				continue
			var vx := s.projectiles[at + 5]
			var vz := s.projectiles[at + 6]
			var len := maxi(1, Collision.isqrt(vx * vx + vz * vz))
			_apply_hit(s, owner, m, vx * 1000 / len, vz * 1000 / len, Vector3i(x, y, z),
				s.projectiles[at + 8], true, s.projectiles[at + 9] != 0)
			s.projectiles[at] = 0
		elif s.projectiles[at + 7] <= 0:
			s.projectiles[at] = 0


# --- rounds ------------------------------------------------------------------

static func _check_round(s: GameState) -> void:
	var out: Array[bool] = [false, false]
	for i in 2:
		var f := s.fighters[i]
		out[i] = f.pos_y <= OUT_FLOOR and not _inside(f.pos_x, f.pos_z)
	var dead: Array[bool] = [s.fighters[0].health <= 0, s.fighters[1].health <= 0]
	if s.training:
		_training(s, dead[0] or dead[1] or out[0] or out[1])
		return
	s.timer -= 1
	var winner := -1
	var reason := 0
	if dead[0] or dead[1] or out[0] or out[1]:
		var lost0 := dead[0] or out[0]
		var lost1 := dead[1] or out[1]
		winner = 2 if lost0 and lost1 else (1 if lost0 else 0)
		reason = 1 if out[0] or out[1] else 0
	elif s.timer <= 0:
		var h0 := s.fighters[0].health * 1000 / max_health(s, 0)
		var h1 := s.fighters[1].health * 1000 / max_health(s, 1)
		winner = 2 if h0 == h1 else (0 if h0 > h1 else 1)
		reason = 2
	if winner < 0:
		return
	s.round_winner = winner
	s.round_reason = reason
	for i in 2:
		var f := s.fighters[i]
		if winner == i or winner == 2:
			f.rounds_won += 1
		if (dead[i] or out[i]) and f.action not in [A.LAUNCHED, A.KO]:
			_enter(f, A.KO)
		f.buf = 0
		f.invuln = 0
	s.projectiles.fill(0)
	s.freeze = 0
	s.hitstop = maxi(s.hitstop, 24)
	_set_phase(s, P.ROUND_END)
	s.events.append({"type": &"round_end", "who": winner, "reason": reason})


## Training never ends a round: Ki stays full, health refills once a combo is over,
## and a KO puts both fighters back on their marks. Ring-outs cannot happen (_physics).
static func _training(s: GameState, reset: bool) -> void:
	if reset:
		s.projectiles.fill(0)
		for i in 2:
			reset_fighter(s, i)
		s.events.append({"type": &"training_reset"})
	for i in 2:
		var f := s.fighters[i]
		f.ki = max_ki(s, i)
		if f.combo_hits == 0:
			f.health = max_health(s, i)
