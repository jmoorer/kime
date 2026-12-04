class_name AnimMap
extends RefCounted
## Chooses a clip and a time from sim state. Attack clips are remapped so the
## contact frame lands exactly on the first active tick.

const A := FighterState.Action
const I := preload("res://sim/input_frame.gd")

## [clip, start, contact, end, contact_end?] in clip seconds. One entry per fighter.
const MOVES := {
	# Ren is Karate, Mei Capoeira, Sora Boxing (index 3). Goro's own normals are the gr_ rows below.
	"l1": [["jab", 0.3, 0.57, 0.95], ["bencao", 0.15, 0.65, 1.15]],
	"l2": [["snap_kick", 0.7, 1.1, 1.45], ["chapa", 0.15, 0.6, 1.1]],
	"l3": [["cross", 0.75, 1.13, 1.6], ["martelo", 0.45, 0.88, 1.4]],
	"l4": [["thrust_kick", 0.55, 1.0, 1.4], ["armada", 0.55, 1.27, 1.6], null,
		["uppercut", 0.12, 0.47, 1.1]],
	"heavy": [["roundhouse", 0.4, 1.0, 1.75], ["meia_lua_c", 0.6, 1.2, 1.55]],
	"heavy_f": [["spin_kick", 0.95, 1.87, 2.8], ["chapa_gira", 0.9, 1.82, 2.25], null,
		["hook_r", 0.1, 0.4, 0.9]],
	"launcher": [["snap_double", 0.5, 0.87, 1.3], ["meia_lua_f", 0.45, 0.92, 1.6]],
	"sweep": [["sweep", 0.3, 0.87, 1.8], ["sweep", 0.3, 0.87, 1.8]],
	"air1": [["flying_kick", 0.12, 0.43, 0.8], ["knee", 0.5, 0.9, 1.35]],
	"air2": [["knee", 0.5, 0.9, 1.35], ["flying_kick", 0.12, 0.43, 0.8]],
	"air_heavy": [["crescent", 0.75, 1.33, 1.9], ["crescent", 0.75, 1.33, 1.9]],
	"spike": [["flip_kick", 0.55, 1.33, 1.85], ["flip_kick", 0.55, 1.33, 1.85]],
	"ren_step": [["dodge_r", 0.1, 0.5, 1.0], null],
	"ren_burst": [["fireball", 0.9, 2.23, 3.0], null],
	"ren_fang": [["rising", 2.5, 2.93, 3.85, 3.4], null],
	"ren_super": [["combo", 0.15, 0.55, 2.95, 2.4], null],
	"mei_flicker": [null, ["au", 0.9, 1.6, 2.6]],
	"mei_rush": [null, ["butterfly", 1.25, 1.9, 3.1, 2.7]],
	"mei_dive": [null, ["flying_kick", 0.05, 0.43, 0.8, 0.47]],
	"mei_super": [null, ["knee_combo", 0.55, 1.07, 4.6, 3.9]],
	# addendum kits: one entry each, normals fall back to kit % 2
	"gr_iron": [["hook_body", 0.62, 1.0, 1.55]],
	"gr_stomp": [["knee", 0.5, 0.9, 1.35]],
	"gr_super": [["combo", 0.15, 0.55, 2.95, 2.4]],
	"ct_stance": [["inward_block", 0.2, 0.55, 1.2, 0.95]],
	"ct_answer": [["shackle", 2.0, 2.48, 3.1]],
	"ct_riposte": [["cross", 0.75, 1.13, 1.6]],
	"ct_tide": [["upper_lead", 0.5, 0.7, 1.2]],
	"ct_super": [["combo", 0.15, 0.55, 2.95, 2.4]],
	"gr_kiai": [["charge", 0.2, 0.9, 1.6]],
	"pool_flash": [["fireball", 1.3, 2.23, 3.0]],
	"pool_bait": [["dodge_r", 0.1, 0.5, 1.0]],
	"pool_bait_hit": [["roundhouse", 0.4, 1.0, 1.75]],
	"pool_shot": [["jab", 0.3, 0.57, 0.95]],
	"pool_palm": [["cross", 0.75, 1.13, 1.6]],
	# style normals: Goro (Wrestling with Muay Thai clinch) and Sora (Boxing)
	"gr_l1": [["elbow", 0.35, 0.65, 1.1]],
	"gr_l2": [["hook_body", 0.62, 1.0, 1.55]],
	"gr_l3": [["knee", 0.5, 0.9, 1.35]],
	"gr_heavy": [["mma_kick", 0.2, 0.67, 1.3]],
	"gr_heavy_f": [["takedown", 0.15, 0.6, 1.1]],
	"bx_l1": [["jab", 0.3, 0.57, 0.95]],
	"bx_l2": [["cross", 0.75, 1.13, 1.6]],
	"bx_l3": [["hook_lead", 0.2, 0.48, 0.85]],
	"bx_heavy": [["hook_back", 0.45, 0.7, 1.2]],
	"bx_launcher": [["box_upper", 0.3, 0.7, 1.4]],
	"bx_sweep": [["hook_body", 0.62, 1.0, 1.55]],
}

## Dodges that a style plays its own way: char_id -> {direction: [clip, start, speed]}.
## Mei slips like a capoeirista (esquiva, macaco, ginga), Sora pivots like a boxer.
const DODGES := {
	1: {"back": ["esquiva_2", 0.4, 3.2], "right": ["macaco", 0.9, 3.8], "left": ["ginga_s", 0.3, 2.8]},
	3: {"left": ["pivot_l", 0.0, 3.0]},
}

## Each kit's stance, by char_id: Karate, Capoeira, Wrestling, Boxing.
const IDLES := ["idle_karate", "idle_capo", "idle_mma", "idle_box"]

## Connected throws, keyed by the thrower's move. Clip seconds: attacker plays start to
## contact until the release tick then on to end; victim plays start to end until release.
const THROWS := {
	"throw_neutral": {"attacker": ["throw", 1.9, 2.95, 3.6], "victim": ["thrown", 1.9, 2.95]},
	"throw_slam": {"attacker": ["takedown", 0.15, 1.45, 2.3], "victim": ["taken_down", 0.15, 1.3]},
	"throw_fwd": {"attacker": ["mma_kick", 0.2, 0.67, 1.3], "victim": ["hit_body", 0.0, 0.45]},
	"throw_left": {"attacker": ["spin_kick", 0.95, 1.9, 2.8], "victim": ["hit_body", 0.0, 0.45]},
	"throw_right": {"attacker": ["roundhouse", 0.4, 1.05, 1.75], "victim": ["hit_body", 0.0, 0.45]},
	"throw_giant": {"attacker": ["slammer", 4.5, 5.7, 6.3], "victim": ["slammed", 4.5, 5.9]},
}


## Returns {clip, time, blend, speed_key}. `clock` is a free-running view time for loops.
static func pose(s: GameState, i: int, clock: float) -> Dictionary:
	var f := s.fighters[i]
	var t := f.action_tick / 60.0
	var idle: String = IDLES[f.char_id]
	if s.freeze > 0 and s.freeze_owner == i:
		return _p("charge", 0.2 + (Sim.SUPER_FREEZE - s.freeze) / float(Sim.SUPER_FREEZE) * 1.1, 0.08)
	if s.phase == GameState.Phase.INTRO and s.phase_tick < 80:
		return _p("bow", 0.15 + s.phase_tick / 80.0 * 2.2)
	var over := s.phase == GameState.Phase.MATCH_END \
		or (s.phase == GameState.Phase.ROUND_END and s.phase_tick > 100)
	if over and f.action in [A.IDLE, A.BLOCK, A.CHARGE]:
		var won := s.round_winner == i or s.match_winner == i
		var since := s.phase_tick / 60.0
		if won:
			return _p("victory", fmod(since, 4.4), 0.25)
		return _p("defeat", minf(since, 4.9), 0.25)

	match f.action:
		A.IDLE:
			if f.walk_x > 0:
				if f.char_id == 1: ## Mei steps in with the capoeira ginga
					return _loop("ginga_f", clock)
				return _loop("walk_f", clock * 1.5)
			if f.walk_x < 0:
				return _loop("walk_b", clock * 1.4)
			if f.walk_z != 0:
				return _loop("walk_r" if f.walk_z > 0 else "walk_l", clock * 1.35)
			return _loop(idle, clock)
		A.BLOCK:
			if f.walk_x != 0 or f.walk_z != 0:
				return _p("block", 1.0 + 0.08 * sin(clock * 9.0), 0.08)
			return _p("block", 1.05 + 0.04 * sin(clock * 3.0), 0.08)
		A.BLOCKSTUN:
			return _p("block_hit", minf(1.3, 0.2 + t * 2.0), 0.04)
		A.AIR:
			if f.jumps_used >= 2 and f.vel_y > -80 and f.action_tick < 34:
				return _p("flip", 0.25 + f.action_tick / 34.0 * 1.2)
			if f.vel_y > 20:
				return _p("jump", 0.8 + minf(0.45, t))
			return _loop("fall", clock, 0.18)
		A.LAND:
			return _p("land", 0.35 + t * 2.5, 0.05)
		A.DASH:
			var fwd := int(f.dodge_dir & I.FORWARD != 0) - int(f.dodge_dir & I.BACK != 0)
			if fwd > 0:
				return _loop("run", clock * 1.2, 0.05)
			if fwd < 0:
				return _p("dash_b", 0.25 + t * 3.0, 0.05)
			return _loop("walk_r" if f.dodge_dir & I.RIGHT != 0 else "walk_l", clock * 3.0, 0.05)
		A.AIRDASH:
			return _p("flying_kick", 0.2, 0.06)
		A.DODGE:
			var dir := "back" if f.dodge_dir & I.BACK != 0 else "fwd" if f.dodge_dir & I.FORWARD != 0 \
				else "right" if f.dodge_dir & I.RIGHT != 0 else "left"
			var own: Array = DODGES.get(f.char_id, {}).get(dir, [])
			if not own.is_empty():
				return _p(own[0], own[1] + t * own[2], 0.05)
			if f.dodge_dir & I.BACK != 0:
				return _p("dash_b", 0.15 + t * 3.2, 0.05)
			if f.dodge_dir & I.FORWARD != 0:
				return _p("dash_f", 0.2 + t * 3.2, 0.05)
			if f.dodge_dir & I.RIGHT != 0:
				return _p("dodge_r", 0.15 + t * 2.8, 0.05)
			return _p("walk_l", fmod(t * 2.2, 0.76), 0.05)
		A.CHARGE:
			return _p("charge", 0.7 + 0.35 * sin(clock * 5.0), 0.15)
		A.HITSTUN:
			var clip: String = ["hit_light", "hit_mid", "hit_big"][f.react]
			if f.react == 0 and f.combo_hits % 2 == 0:
				clip = "hit_body"
			return _p(clip, minf(1.1, 0.12 + t * 1.7), 0.035)
		A.LAUNCHED:
			if f.pos_y > 250:
				return _p("launched", minf(0.62, 0.14 + t * 1.1), 0.05)
			return _p("launched", 0.7, 0.08)
		A.KNOCKDOWN:
			return _p("launched", minf(3.0, 0.9 + t * 1.6), 0.08)
		A.GETUP:
			return _p("getup", 3.9 + minf(1.0, f.action_tick / 28.0) * 2.2, 0.15)
		A.KO:
			if f.pos_y > 100:
				return _p("launched", 0.62, 0.08)
			if s.round_reason == 2:
				return _p("defeat", minf(t, 4.9), 0.25)
			return _p("launched", minf(3.0, 0.9 + t * 1.2), 0.1)
		A.THROWING:
			if f.stun == 0:
				return _p("knee_combo", 0.2 + minf(0.5, t * 1.8), 0.05)
			var m := Moves.get_move(f.move_id)
			var c: Array = THROWS[m.name].attacker
			var time: float = lerpf(c[1], c[2], f.action_tick / float(m.startup)) if f.action_tick <= m.startup \
				else lerpf(c[2], c[3], minf(1.0, (f.action_tick - m.startup) / float(m.recovery)))
			return _p(c[0], time, 0.08)
		A.THROWN:
			var m := Moves.get_move(s.fighters[1 - i].move_id)
			var c: Array = THROWS[m.name].victim
			return _p(c[0], lerpf(c[1], c[2], minf(1.0, f.action_tick / float(m.startup))), 0.08)
		A.ATTACK:
			var m := Moves.get_move(f.move_id)
			var e := clip_for(m.name, f.char_id)
			var at := f.move_tick
			var contact: float = e[2]
			var contact_end: float = e[4] if e.size() > 4 else contact + 0.1
			var time: float
			if at <= m.startup:
				time = lerpf(e[1], contact, pow(at / float(m.startup), 1.6))
			elif at <= m.startup + m.active:
				time = lerpf(contact, contact_end, (at - m.startup) / float(maxi(1, m.active)))
			else:
				time = lerpf(contact_end, e[3],
					ease((at - m.startup - m.active) / float(m.recovery), 0.7))
			return _p(e[0], time, 0.05)
	return _loop(idle, clock)


## A kit's clip for a move. Kits without their own use kit % 2, then any entry the
## move has, so a learned technique plays its owner's clip.
static func clip_for(move_name: String, char_id: int) -> Array:
	var row: Array = MOVES[move_name]
	for k in [char_id, char_id % 2]:
		if k < row.size() and row[k] != null:
			return row[k]
	for e in row:
		if e != null:
			return e
	return []


static func _p(clip: String, time: float, blend: float = 0.1) -> Dictionary:
	return {"clip": clip, "time": time, "blend": blend, "loop": false}


static func _loop(clip: String, time: float, blend: float = 0.12) -> Dictionary:
	return {"clip": clip, "time": time, "blend": blend, "loop": true}
