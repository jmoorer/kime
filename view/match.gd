class_name Match
extends Node3D
## Runs the sim at a fixed 60 ticks per second and turns state and events into
## animation, camera, effects and sound. Never writes into the sim state.

signal finished(winner: int)

const TICK_SEC := 1.0 / Sim.TICKS_PER_SECOND
const MAX_TICKS_PER_FRAME := 4 ## avoid a spiral of death after a stall
const A := FighterState.Action
const KIME_GOLD := Color(1.0, 0.84, 0.22)
## Every technique's on-screen name and one-line description (move list, announcer).
const MOVE_INFO := {
	"ren_step": ["Afterimage Step", "short teleport dodge"],
	"ren_burst": ["Palm Burst", "ki ball, hold to charge; off the ring it kicks you back up"],
	"ren_fang": ["Rising Fang", "anti-air uppercut"],
	"ren_super": ["HUNDRED FIST RUSH", "rush super"],
	"mei_flicker": ["Flicker", "teleport behind the rival"],
	"mei_rush": ["Mirror Rush", "multi-hit dash strike"],
	"mei_dive": ["Needle Dive", "air dive kick"],
	"mei_super": ["THOUSAND IMAGE BARRAGE", "rush super"],
	"gr_iron": ["Iron Body", "armored lunging punch"],
	"gr_stomp": ["Earth Stomp", "ground shockwave around you"],
	"gr_kiai": ["Kiai Shout", "huge push, no damage, wipes out nearby shots"],
	"throw_giant": ["Giant Swing", "long-reach grab that can't be broken"],
	"gr_super": ["AVALANCHE PRESS", "armored rush super"],
	"ct_stance": ["Still Water", "parry stance: answers strikes, sends shots back"],
	"ct_riposte": ["Riposte", "invincible lunge"],
	"ct_tide": ["Low Tide", "low launcher"],
	"ct_super": ["TEN THOUSAND RIPPLES", "rush super"],
	"pool_flash": ["Flash", "blinding burst at close range, can't be blocked"],
	"pool_bait": ["Afterimage Bait", "hop back; a strike that reaches you is answered from behind"],
	"pool_shot": ["Counter Shot", "fast thin shot that cancels enemy shots"],
	"pool_palm": ["Ember Palm", "point-blank ki blast from the palm, knocks down"],
}


static func move_name(move: String) -> String:
	return MOVE_INFO[move][0] if MOVE_INFO.has(move) else move
## limbs that leave a ribbon while attacking: clip -> [tip bone, base bone]
const LIMBS := {
	"jab": ["LeftHand", "LeftForeArm"], "cross": ["RightHand", "RightForeArm"],
	"hook_r": ["RightHand", "RightForeArm"], "hook_body": ["LeftHand", "LeftForeArm"],
	"uppercut": ["LeftHand", "LeftForeArm"], "box_upper": ["RightHand", "RightForeArm"],
	"rising": ["RightHand", "RightForeArm"], "combo": ["LeftHand", "LeftForeArm"],
	"roundhouse": ["LeftFoot", "LeftLeg"], "flying_kick": ["LeftFoot", "LeftLeg"],
	"armada": ["LeftFoot", "LeftLeg"], "butterfly": ["LeftFoot", "LeftLeg"],
	"spin_kick": ["RightFoot", "RightLeg"], "sweep": ["RightFoot", "RightLeg"],
	"crescent": ["RightFoot", "RightLeg"], "flip_kick": ["RightFoot", "RightLeg"],
	"mma_kick": ["RightFoot", "RightLeg"], "low_kick": ["RightFoot", "RightLeg"],
	"knee": ["RightFoot", "RightLeg"], "knee_combo": ["RightLeg", "RightUpLeg"],
	"snap_kick": ["LeftFoot", "LeftLeg"], "thrust_kick": ["RightFoot", "RightLeg"],
	"bencao": ["RightFoot", "RightLeg"], "chapa": ["RightFoot", "RightLeg"],
	"chapa_gira": ["RightFoot", "RightLeg"], "martelo": ["LeftFoot", "LeftLeg"],
	"meia_lua_c": ["RightFoot", "RightLeg"], "meia_lua_f": ["LeftFoot", "LeftLeg"],
	"elbow": ["RightForeArm", "RightArm"], "shackle": ["LeftFoot", "LeftLeg"],
	"hook_lead": ["LeftHand", "LeftForeArm"], "hook_back": ["RightHand", "RightForeArm"],
	"upper_lead": ["LeftHand", "LeftForeArm"], "snap_double": ["RightFoot", "RightLeg"],
}

var config := {"chars": [0, 1], "difficulty": 1, "seed": 1, "demo": false}
var state: GameState
var prev_state: GameState
var ai: Array[AIController] = []
var sfx: Sfx
var hud := Hud.new()
var camera := CameraRig.new()
var vfx := Vfx.new()
var hitboxes := HitboxView.new()
var views: Array[FighterView] = []
var _trails: Array = []
var _auras: Array[CPUParticles3D] = []
var _aura_mats: Array[StandardMaterial3D] = []
var _orbs := {}
var _accum := 0.0
var _clock := [0.0, 0.0]
var _slow := 0.0
var _ghost_timer := [0.0, 0.0]
var _ghost_left := [0.0, 0.0]
var _charge_seen := [0, 0] ## last ki charge value that got its effects
var _done := false
## Learn by watching: how often the rival used each of its techniques this fight.
var watched := {}
var _stage := Stage.new()


func _ready() -> void:
	state = _new_state()
	prev_state = state
	var demo: bool = config.demo
	for i in 2:
		var c := DummyController.new() if i == 1 and _training() else AIController.new()
		c.fighter_index = i
		c.difficulty = config.difficulty
		c.rng = config.seed * 31 + 17 * i + 5
		c.personality = config.get("personality", [0, 0])[i]
		ai.append(c)
	_stage.training = _training()
	add_child(_stage)
	add_child(vfx)
	for i in 2:
		var v := FighterView.create(config.chars[i], i == 1 and config.chars[0] == config.chars[1],
			config.get("looks", [{}, {}])[i])
		add_child(v)
		views.append(v)
		var trail := Vfx.Trail.new()
		trail.color = v.glow
		add_child(trail)
		_trails.append(trail)
		_auras.append(_make_aura(v))
	add_child(hitboxes)
	hitboxes.visible = HitboxView.shown and not demo
	add_child(camera)
	camera.orbit_demo = demo
	camera.side_view = _hotseat()
	hud.demo = demo
	hud.hotseat = _hotseat()
	hud.training = _training()
	hud.names = config.get("names", ["", ""])
	hud.bar_max = config.get("bar_max", [0, 0])
	add_child(hud)
	camera.snap(_world(state.fighters[0]), _world(state.fighters[1]))
	if _training():
		hud.announce("TRAINING", "Esc for dummy settings and reset", 1.2)
	elif not demo:
		_announce_round()


static func state_from_config(cfg: Dictionary) -> GameState:
	return GameState.create(cfg.seed, cfg.chars, cfg.get("mods", []),
		cfg.get("training", false), cfg.get("rounds_to_win", Sim.ROUNDS_TO_WIN))


func _new_state() -> GameState:
	return state_from_config(config)


## No rounds, the rival is a dummy (DummyController) and health and Ki refill.
func _training() -> bool:
	return config.get("training", false)


## Training only: both fighters back on their marks with a fresh state.
func reset() -> void:
	state = _new_state()
	prev_state = state
	_clear_view_fx()
	camera.snap(_world(state.fighters[0]), _world(state.fighters[1]))


func _clear_view_fx() -> void:
	for v in views:
		v.primed = false
		v.flash = 0.0
		v.update_materials(0.0)


## Two humans on one keyboard.
func _hotseat() -> bool:
	return config.get("hotseat", false)


func _make_aura(v: FighterView) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.03, 0.28, 0.03)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(v.glow, 0.8)
	_aura_mats.append(m)
	mesh.material = m
	p.mesh = mesh
	p.amount = 36
	p.lifetime = 0.55
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.55
	p.emission_ring_inner_radius = 0.3
	p.emission_ring_height = 0.2
	p.direction = Vector3.UP
	p.spread = 4.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.5
	p.gravity = Vector3.ZERO
	p.emitting = false
	add_child(p)
	return p


func _world(f: FighterState) -> Vector3:
	return world_pos(Vector3i(f.pos_x, f.pos_y, f.pos_z))


## Sim millimetres to view metres. Long ring-outs carry past the stands in the sim, so
## they are drawn stopping a body length short, or the KO close-up ends up in the crowd.
static func world_pos(mm: Vector3i) -> Vector3:
	var p := Vector3(mm) * 0.001
	var limit := Stage.stand_front() - 0.95
	return Vector3(clampf(p.x, -limit, limit), p.y, clampf(p.z, -limit, limit))


static func round_label(s: GameState) -> String:
	var a := s.fighters[0].rounds_won
	var b := s.fighters[1].rounds_won
	if a >= s.rounds_to_win - 1 and b >= s.rounds_to_win - 1:
		return "FINAL ROUND"
	return "ROUND %d" % s.round_num


func _announce_round() -> void:
	hud.announce(round_label(state), config.get("title", ""), 1.1)
	sfx.play("gong", -4.0, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_boxes") and not config.demo:
		HitboxView.shown = not HitboxView.shown
		hitboxes.visible = HitboxView.shown


func _process(delta: float) -> void:
	var scale := 1.0
	if _slow > 0.0:
		_slow -= delta
		scale = 0.28
	_accum += delta * scale
	var steps := 0
	while _accum >= TICK_SEC and steps < MAX_TICKS_PER_FRAME:
		var p1: InputFrame = ai[0].decide(state) if config.demo else KbmInput.sample()
		var p2: InputFrame = KbmInput.sample(1) if _hotseat() else ai[1].decide(state)
		var inputs: Array[InputFrame] = [p1, p2]
		prev_state = state
		state = Sim.step(state, inputs)
		for e in state.events:
			_on_event(e)
		_accum -= TICK_SEC
		steps += 1
	if steps == MAX_TICKS_PER_FRAME:
		_accum = 0.0
	_render(delta * scale, _accum / TICK_SEC)
	if state.phase == GameState.Phase.MATCH_END and state.phase_tick > 200 and not _done:
		_done = true
		finished.emit(state.match_winner)


func _render(delta: float, alpha: float) -> void:
	var positions := []
	var frozen := state.hitstop > 0
	for i in 2:
		var f := state.fighters[i]
		var a := _world(prev_state.fighters[i])
		var b := _world(f)
		# teleports and round resets must not smear across the ring
		var pos := b if a.distance_to(b) > 1.0 else a.lerp(b, alpha)
		positions.append(pos)
		var v := views[i]
		var shown := pos
		if frozen and f.action in [A.HITSTUN, A.LAUNCHED, A.BLOCKSTUN]:
			shown += Vector3(randf_range(-0.04, 0.04), 0, randf_range(-0.04, 0.04))
		v.position = shown
		var facing := atan2(float(f.face_x), float(f.face_z))
		v.rotation.y = lerp_angle(v.rotation.y, facing, 1.0 - exp(-delta * 30.0))
		var dive: bool = f.action == A.ATTACK and Moves.get_move(f.move_id).dive and f.move_tick > 12
		v.rotation.x = lerpf(v.rotation.x, 0.65 if dive else 0.0, 1.0 - exp(-delta * 25.0))
		if not frozen:
			_clock[i] += delta
		var pose := AnimMap.pose(state, i, _clock[i])
		v.apply(pose, 0.0 if frozen else delta, f.pos_y > 0)
		var kime_active := f.kime_primed > 0 or f.kime_read > 0 or f.kime_strike != 0 or f.action == A.CHARGE
		var super_freeze := state.freeze > 0 and state.freeze_owner == i
		var super_move: bool = f.action == A.ATTACK and Moves.get_move(f.move_id).super
		var ki_charging := _update_charge(i, pos)
		v.primed = kime_active
		v.update_materials(delta)
		_update_trail(i, pose, delta)
		_aura_mats[i].albedo_color = Color(KIME_GOLD, 0.85) \
			if kime_active and not super_move and not super_freeze and not ki_charging else Color(v.glow, 0.8)
		_auras[i].emitting = ki_charging or kime_active or super_freeze or super_move
		_auras[i].position = pos
		_ghost_timer[i] -= delta
		_ghost_left[i] -= delta
		var rushing: bool = f.action == A.AIRDASH or f.action == A.DASH or super_move \
			or (f.action == A.ATTACK and (Moves.get_move(f.move_id).dive or Moves.get_move(f.move_id).name == "mei_rush"))
		if (rushing or _ghost_left[i] > 0.0) and _ghost_timer[i] <= 0.0 and not frozen:
			_ghost_timer[i] = 0.08
			v.spawn_ghost(vfx, v.glow, 0.25)
	_update_orbs(delta)
	if hitboxes.visible:
		hitboxes.update(state)
	camera.follow(positions, delta)
	hud.update(state, delta)


## Pulses while a ki attack is held. Returns true while the fighter is charging one.
func _update_charge(i: int, pos: Vector3) -> bool:
	var f := state.fighters[i]
	var m := Moves.get_move(f.move_id)
	var held := f.charge_held
	if f.action != A.ATTACK or m.charge == 0 or held == 0 or f.move_tick != m.startup - 6:
		_charge_seen[i] = 0
		return false
	var seen: int = _charge_seen[i]
	var k: float = float(held) / m.charge
	# compare buckets, not remainders: one frame can cover several ticks
	if held / 6 != seen / 6:
		var size: float = 0.4 + 1.1 * k
		vfx.quad(_hands(i, pos), views[i].glow, 0, size * 0.6, size, 0.12)
	if held / 20 != seen / 20:
		vfx.shockwave(pos, views[i].glow, 1.2 + 1.4 * k)
	_charge_seen[i] = held
	return true


func _hands(i: int, pos: Vector3) -> Vector3:
	var f := state.fighters[i]
	return pos + Vector3(f.face_x, 0, f.face_z) * 0.0007 + Vector3.UP * 1.25


func _update_trail(i: int, pose: Dictionary, delta: float) -> void:
	var f := state.fighters[i]
	var trail: Vfx.Trail = _trails[i]
	trail.color = KIME_GOLD if f.kime_strike != 0 else views[i].glow
	if f.action == A.ATTACK and state.hitstop == 0 and LIMBS.has(pose.clip):
		var m := Moves.get_move(f.move_id)
		if f.move_tick >= m.startup - 5 and f.move_tick <= m.startup + m.active + 4:
			var bones: Array = LIMBS[pose.clip]
			var tip := views[i].bone_position(bones[0])
			var base := views[i].bone_position(bones[1])
			trail.points.append([tip + (tip - base) * 0.25, base.lerp(tip, 0.3), 0.0])
	trail.step(delta)


func _update_orbs(delta: float) -> void:
	for k in GameState.MAX_PROJECTILES:
		var at := k * GameState.PROJECTILE_STRIDE
		var live := state.projectiles[at] != 0
		if live and not _orbs.has(k):
			var orb := Node3D.new()
			vfx.add_child(orb)
			var color := views[state.projectiles[at + 1]].glow
			var core := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.28
			sphere.height = 0.56
			core.mesh = sphere
			var m := ShaderMaterial.new()
			m.shader = FighterView.GHOST
			m.set_shader_parameter("color", color.lerp(Color.WHITE, 0.45))
			core.material_override = m
			orb.add_child(core)
			var halo := MeshInstance3D.new()
			var quad := QuadMesh.new()
			quad.size = Vector2(1.6, 1.6)
			halo.mesh = quad
			var hm := ShaderMaterial.new()
			hm.shader = Vfx.FLARE
			hm.set_shader_parameter("color", color)
			hm.set_shader_parameter("shape", 2)
			halo.material_override = hm
			orb.add_child(halo)
			var light := OmniLight3D.new()
			light.light_color = color
			light.omni_range = 4.0
			light.light_energy = 2.5
			orb.add_child(light)
			orb.scale = Vector3.ONE * (1.0 + state.projectiles[at + 8] / 120.0)
			orb.position = Vector3(state.projectiles[at + 2], state.projectiles[at + 3], state.projectiles[at + 4]) * 0.001
			_orbs[k] = orb
		if live:
			var orb: Node3D = _orbs[k]
			var to := Vector3(state.projectiles[at + 2], state.projectiles[at + 3], state.projectiles[at + 4]) * 0.001
			orb.position = orb.position.lerp(to, 1.0 - exp(-delta * 40.0))
			if Engine.get_process_frames() % 2 == 0:
				vfx.particles(orb.position, views[state.projectiles[at + 1]].glow, 4, 2.0,
					Vector3(0.07, 0.07, 0.07), 0.3, 0.0, false)
		elif _orbs.has(k):
			vfx.hit(_orbs[k].position, Color(1.0, 0.6, 0.2), 2)
			_orbs[k].queue_free()
			_orbs.erase(k)


func _on_event(e: Dictionary) -> void:
	var who: int = e.get("who", 0)
	var pos := world_pos(e.pos) if e.has("pos") else Vector3.ZERO
	var demo: bool = config.demo
	var quiet := -14.0 if demo else 0.0
	match e.type:
		&"hit":
			var s: int = e.strength
			var attacker := views[1 - who]
			var color: Color = attacker.glow if e.get("tech", false) else Color(1.0, 0.78, 0.3)
			vfx.hit(pos, color, s)
			views[who].flash = 0.5
			views[who].flash_color = Color.WHITE
			camera.add_shake([0.2, 0.42, 0.75][s - 1])
			if s >= 2:
				camera.punch = 0.4 * (s - 1)
				_stage.excitement = minf(1.0, _stage.excitement + 0.25 * s)
			if s >= 3:
				hud.lines = 0.9
				hud.flash = 0.2
			sfx.play(["hit_light", "hit_mid", "hit_heavy"][s - 1], quiet)
			var f := state.fighters[who]
			hud.combo(1 - who, f.combo_hits, f.combo_damage)
		&"block":
			vfx.block(pos, e.strength)
			views[who].flash = 0.5
			views[who].flash_color = Color(0.35, 0.65, 1.0)
			camera.add_shake(0.12 * e.strength)
			sfx.play("block", quiet)
		&"parry":
			views[who].spawn_ghost(vfx, Color(1.0, 0.95, 0.7), 0.6)
			hud.announce("COUNTER", "", 0.45, Color(1.0, 0.92, 0.6))
			sfx.play("perfect", quiet)
		&"perfect":
			views[who].spawn_ghost(vfx, Color(0.6, 0.9, 1.0), 0.8)
			vfx.quad(pos + Vector3.UP, Color(0.5, 0.85, 1.0), 1, 0.4, 4.0, 0.4)
			_ghost_left[who] = 0.35
			hud.dim = 0.6
			_slow = 0.3
			hud.announce("PERFECT", "", 0.35, Color(0.55, 0.9, 1.0))
			sfx.play("perfect", quiet)
		&"swing":
			var m := Moves.get_move(Moves.id_of(e.move))
			var tech: int = Sim.techs_of(state, who).find(e.move)
			if tech >= 0 and who == 1:
				watched[e.move] = watched.get(e.move, 0) + 1
			if tech >= 0:
				views[who].flash = 0.8
				views[who].flash_color = views[who].glow
				vfx.quad(_world(state.fighters[who]) + Vector3.UP, views[who].glow, 2, 0.6, 3.0, 0.3)
				if not demo:
					hud.announce("", move_name(e.move), 0.6)
			sfx.play("whoosh_heavy" if m.heavy or m.tech else "whoosh", quiet - 4.0, 0.15)
		&"super":
			camera.close_up(who, Sim.SUPER_FREEZE / 60.0 + 0.15)
			hud.dim = 1.2
			hud.lines = 1.4
			hud.announce(move_name(Sim.techs_of(state, who)[3]), "", 0.7, views[who].glow.lightened(0.35))
			vfx.pillar(_world(state.fighters[who]), views[who].glow)
			_stage.excitement = 1.0
			sfx.play("super", quiet)
		&"burst":
			vfx.quad(_world(state.fighters[who]) + Vector3.UP * 1.1, views[who].glow, 0, 0.6, 2.5, 0.25)
			camera.add_shake(0.3)
			sfx.play("burst", quiet)
		&"recoil":
			vfx.quad(_world(state.fighters[who]) + Vector3.DOWN * 0.2, views[who].glow, 0, 0.7, 2.5, 0.3)
			views[who].spawn_ghost(vfx, views[who].glow, 0.4)
		&"shot_cleared":
			vfx.quad(pos, Color.WHITE, 0, 0.6, 2.0, 0.25)
			sfx.play("burst", quiet - 4.0)
		&"charge_full":
			vfx.quad(_hands(who, _world(state.fighters[who])), Color.WHITE, 0, 0.8, 1.6, 0.25)
			views[who].flash = 1.0
			views[who].flash_color = Color.WHITE
			camera.add_shake(0.15)
			sfx.play("perfect", quiet - 6.0)
		&"teleport":
			views[who].spawn_ghost(vfx, views[who].glow, 0.6)
			vfx.quad(Vector3(e.from) * 0.001 + Vector3.UP, views[who].glow, 0, 0.5, 2.0, 0.2)
			_ghost_left[who] = 0.2
			sfx.play("teleport", quiet)
		&"dash", &"dodge":
			vfx.dust(_world(state.fighters[who]), 8)
			sfx.play("dash", quiet - 4.0)
		&"airdash", &"double_jump", &"recover":
			var at := _world(state.fighters[who])
			vfx.quad(at + Vector3.UP * 0.4, Color(0.85, 0.95, 1.0), 1, 0.3, 2.0, 0.25, true)
			sfx.play("dash" if e.type == &"airdash" else "jump", quiet)
		&"jump":
			vfx.dust(_world(state.fighters[who]), 8)
			sfx.play("jump", quiet - 3.0)
		&"land":
			vfx.dust(pos, 7, 2.0)
			sfx.play("land", quiet - 5.0)
		&"knockdown":
			vfx.shockwave(pos, Color(0.95, 0.85, 0.7), 2.6)
			camera.add_shake(0.35)
			sfx.play("thud", quiet)
		&"bounce":
			vfx.crater(pos, 1.5)
			vfx.shockwave(pos, Color(1.0, 0.85, 0.5), 4.0)
			camera.add_shake(0.65)
			sfx.play("thud", quiet + 2.0)
		&"grab":
			sfx.play("block", quiet)
		&"throw_try":
			if who == 1 and Sim.techs_of(state, 1).find(e.move) >= 0:
				watched[e.move] = watched.get(e.move, 0) + 1
			sfx.play("whoosh", quiet - 6.0)
		&"throw_tech":
			vfx.block(pos, 3)
			hud.announce("", "THROW BREAK", 0.5)
			sfx.play("perfect", quiet - 3.0)
		&"kime_prime":
			var at := _world(state.fighters[who])
			views[who].flash = 0.9
			views[who].flash_color = KIME_GOLD
			vfx.quad(at + Vector3.UP * 1.1, KIME_GOLD, 0, 0.5, 2.8, 0.28)
			vfx.quad(at + Vector3.UP * 0.9, Color(1.0, 0.96, 0.7), 1, 0.3, 3.0, 0.32)
			vfx.particles(at + Vector3.UP, KIME_GOLD, 14, 5.5, Vector3(0.03, 0.18, 0.03), 0.3, 2.0)
			sfx.play("charge", quiet - 1.0, 0.06)
			sfx.play("burst", quiet - 6.0)
		&"kime_hit":
			vfx.quad(pos, KIME_GOLD, 0, 0.8, 3.6, 0.24)
			vfx.quad(pos, Color(1.0, 0.96, 0.72), 1, 0.35, 4.8, 0.32)
			vfx.particles(pos, KIME_GOLD, 22, 8.0, Vector3(0.035, 0.26, 0.035), 0.35)
			views[1 - who].flash = 0.9
			views[1 - who].flash_color = KIME_GOLD
			views[who].flash = maxf(views[who].flash, 0.4)
			views[who].flash_color = KIME_GOLD
			camera.add_shake(0.55)
			camera.punch = maxf(camera.punch, 0.75)
			hud.lines = maxf(hud.lines, 0.85)
			hud.flash = maxf(hud.flash, 0.18)
			hud.announce("", "KIME!", 0.45, KIME_GOLD)
			sfx.play("burst", quiet - 1.0)
			sfx.play("hit_heavy", quiet)
		&"guard_shatter":
			vfx.shockwave(_world(state.fighters[who]), KIME_GOLD, 3.4)
			vfx.quad(pos, Color(1.0, 0.72, 0.2), 0, 0.8, 3.8, 0.3)
			vfx.quad(pos, Color(0.5, 0.85, 1.0), 1, 0.3, 4.5, 0.35)
			vfx.particles(pos, Color(0.55, 0.88, 1.0), 26, 8.5, Vector3(0.08, 0.08, 0.08), 0.5, -11.0, false)
			views[who].flash = 1.0
			views[who].flash_color = Color(1.0, 0.72, 0.22)
			camera.add_shake(0.65)
			camera.punch = maxf(camera.punch, 0.65)
			hud.lines = maxf(hud.lines, 0.9)
			hud.flash = maxf(hud.flash, 0.25)
			hud.announce("GUARD SHATTER!", "", 0.65, KIME_GOLD)
			sfx.play("burst", quiet)
			sfx.play("thud", quiet + 1.0)
		&"just_guard":
			vfx.quad(pos, Color(0.6, 0.95, 1.0), 1, 0.35, 3.2, 0.28)
			vfx.quad(pos, KIME_GOLD, 0, 0.45, 2.0, 0.2)
			views[who].flash = 0.85
			views[who].flash_color = Color(0.75, 0.96, 1.0)
			hud.announce("", "JUST GUARD", 0.45, Color(0.65, 0.95, 1.0))
			sfx.play("perfect", quiet - 1.0)
		&"counter_hit":
			vfx.quad(pos, Color(1.0, 0.42, 0.2), 0, 0.6, 2.8, 0.22)
			vfx.particles(pos, Color(1.0, 0.52, 0.2), 16, 7.5, Vector3(0.03, 0.22, 0.03), 0.28)
			camera.add_shake(0.25)
			hud.announce("", "COUNTER!", 0.45, Color(1.0, 0.55, 0.25))
			sfx.play("burst", quiet - 8.0)
		&"no_ki":
			if (who == 0 or _hotseat()) and not demo:
				hud.announce("", ("P%d: " % (who + 1) if _hotseat() else "") + "not enough Focus", 0.35)
				sfx.play("no_ki")
		&"fight":
			if not demo:
				hud.announce("FIGHT!", "", 0.45)
				sfx.play("gong", -2.0)
		&"training_reset":
			_clear_view_fx()
			camera.snap(_world(state.fighters[0]), _world(state.fighters[1]))
		&"round_start":
			_clear_view_fx()
			camera.snap(_world(state.fighters[0]), _world(state.fighters[1]))
			if not demo:
				_announce_round()
		&"round_end":
			_slow = 1.1
			camera.add_shake(0.8)
			hud.flash = 0.45
			hud.lines = 1.0
			_stage.excitement = 1.0
			if e.who != 2:
				camera.close_up(1 - e.who, 1.2)
			var title: String = ["K.O.", "RING OUT!", "TIME"][e.reason]
			var sub := "DRAW"
			if e.who != 2:
				sub = "You take the round" if e.who == 0 else "Rival takes the round"
				if _hotseat():
					sub = "Player %d takes the round" % (e.who + 1)
			hud.announce(title, sub, 1.4)
			sfx.play("ko", quiet)
		&"match_end":
			camera.close_up(e.who, 3.5)
			var verdict := "VICTORY" if e.who == 0 else "DEFEAT"
			if _hotseat():
				verdict = "PLAYER %d" % (e.who + 1)
			hud.announce(verdict, "", 2.2)
