class_name Hud
extends CanvasLayer
## Health, Focus, timer, round pips, combo counter, announcer and screen effects.

const SCREEN := preload("res://view/shaders/screen.gdshader")
const NAMES := ["REN", "MEI", "GORO", "SORA"]

var names := ["", ""] ## overrides NAMES, e.g. tournament contestants
## Health a full bar stands for (0 = the fighter's max). Above the max, the gap shows as wounds.
var bar_max := [0, 0]
var screen_mat := ShaderMaterial.new()
var lines := 0.0
var dim := 0.0
var flash := 0.0
var _bars := Control.new()
var _announce := Label.new()
var _sub := Label.new()
var _combos: Array[Label] = []
var _combo_time := [0.0, 0.0]
var _hint := Label.new()
var _state: GameState
var _ghost := [1.0, 1.0]
var _time := 0.0
var demo := false
var hotseat := false
var training := false
var _readout := Label.new()
var _last_move := 0
var _last_combo := [0, 0] ## hits, damage the dummy took in the latest combo


static func focus_status_info(state: GameState, i: int, hotseat_mode: bool = false,
		pulse: float = 0.0) -> Dictionary:
	var f := state.fighters[i]
	if f.kime_primed > 0:
		return {"text": "KIME PRIMED",
			"color": Color(1.0, 0.86, 0.25).lerp(Color.WHITE, 0.2 + 0.3 * pulse), "pulse": true}
	if f.kime_read > 0:
		return {"text": "READ KIME",
			"color": Color(1.0, 0.92, 0.45).lerp(Color.WHITE, 0.15 + 0.25 * pulse), "pulse": true}
	if f.ki >= Sim.super_cost(state, i):
		return {"text": "SUPER READY  " + ("U+I" if hotseat_mode and i == 1 else "Q+R"),
			"color": Color(1.0, 0.78, 0.22), "pulse": false}
	if f.ki >= Sim.KIME_PRIME_COST:
		return {"text": "KIME READY  " + ("M" if hotseat_mode and i == 1 else "C"),
			"color": Color(1.0, 0.88, 0.48), "pulse": false}
	return {"text": "FOCUS", "color": Color(0.7, 0.9, 1.0), "pulse": false}


static func focus_status(state: GameState, i: int, hotseat_mode: bool = false) -> String:
	return focus_status_info(state, i, hotseat_mode).text


static func label(text: String, size: int, color: Color = Color.WHITE, outline: int = 8) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.06, 0.02, 0.08))
	l.add_theme_constant_override("outline_size", outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _ready() -> void:
	var fx := ColorRect.new()
	fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_mat.shader = SCREEN
	fx.material = screen_mat
	add_child(fx)
	_bars.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bars.draw.connect(_draw_bars)
	add_child(_bars)
	_announce = label("", 92, Color(1.0, 0.86, 0.3), 18)
	_announce.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_announce.offset_top = 120
	_announce.offset_bottom = 250
	_announce.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_announce)
	_sub = label("", 30)
	_sub.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_sub.offset_top = 245
	_sub.offset_bottom = 290
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_sub)
	for i in 2:
		var c := label("", 40, Color(1.0, 0.72, 0.2), 10)
		c.set_anchors_preset(Control.PRESET_CENTER_LEFT if i == 0 else Control.PRESET_CENTER_RIGHT)
		c.offset_left = 40 if i == 0 else -340
		c.offset_right = 340 if i == 0 else -40
		c.offset_top = -120
		c.offset_bottom = 0
		c.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		add_child(c)
		_combos.append(c)
	_hint = label("", 14, Color(1, 1, 1, 0.8), 5)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -24
	_hint.offset_bottom = -4
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_hint)
	_readout = label("", 18, Color.WHITE, 6)
	_readout.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_readout.position = Vector2(36, 120)
	_readout.visible = false
	add_child(_readout)


func announce(text: String, sub: String = "", hold: float = 1.0, color := Color(1.0, 0.86, 0.3)) -> void:
	if demo:
		return
	_announce.text = text
	_sub.text = sub
	_announce.add_theme_color_override("font_color", color)
	_sub.add_theme_color_override("font_color", color if text == "" else Color.WHITE)
	_announce.pivot_offset = _announce.size * 0.5
	_announce.scale = Vector2.ONE * 1.8
	_announce.modulate.a = 1.0
	_sub.modulate.a = 1.0
	var tween := _announce.create_tween()
	tween.tween_property(_announce, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(hold)
	tween.tween_property(_announce, "modulate:a", 0.0, 0.25)
	tween.parallel().tween_property(_sub, "modulate:a", 0.0, 0.25)


func combo(attacker: int, hits: int, damage: int) -> void:
	if hits < 2 or demo:
		return
	var c := _combos[attacker]
	c.text = "%d HITS\n%d damage" % [hits, damage]
	_combo_time[attacker] = 1.6
	c.pivot_offset = Vector2(0 if attacker == 0 else c.size.x, 60)
	c.scale = Vector2.ONE * 1.3
	c.create_tween().tween_property(c, "scale", Vector2.ONE, 0.15)


func update(state: GameState, delta: float) -> void:
	_state = state
	_time += delta
	for i in 2:
		var ratio := state.fighters[i].health / float(_full(state, i))
		if state.fighters[i].combo_hits == 0:
			_ghost[i] = move_toward(_ghost[i], ratio, delta * 0.8)
		_ghost[i] = maxf(_ghost[i], ratio)
		_combo_time[i] -= delta
		_combos[i].modulate.a = clampf(_combo_time[i] * 3.0, 0.0, 1.0)
	lines = move_toward(lines, 0.0, delta * 2.2)
	dim = move_toward(dim, 0.0, delta * 1.4)
	flash = move_toward(flash, 0.0, delta * 4.0)
	screen_mat.set_shader_parameter("lines", lines)
	screen_mat.set_shader_parameter("dim", dim)
	screen_mat.set_shader_parameter("flash", flash)
	_bars.visible = not demo
	_hint.visible = not demo
	_readout.visible = training
	_hint.offset_top = -44 if hotseat else -24
	_hint.text = "WASD move (double-tap dash) · LMB light · RMB heavy +W/S/A/D · Space jump · Shift block/dodge · E throw · Q R F, Q+R super · C Kime · Esc"
	if hotseat:
		_hint.text = "P1  WASD · LMB/V light · RMB/B heavy · Space jump · Left Shift block · E throw · Q R F, Q+R super · C Kime\nP2  Arrows · J light · K heavy · L jump · Right Shift block · P throw · U I O, U+I super · M Kime"
	if training:
		_update_readout(state)
	_bars.queue_redraw()


## Training: frame data of your last move and what the latest combo did to the dummy.
func _update_readout(state: GameState) -> void:
	var me := state.fighters[0]
	var dummy := state.fighters[1]
	if me.action == FighterState.Action.ATTACK:
		_last_move = me.move_id
	if dummy.combo_hits > 0:
		_last_combo = [dummy.combo_hits, dummy.combo_damage]
	var text := "LAST MOVE  —"
	if _last_move != 0:
		var m := Moves.get_move(_last_move)
		text = "LAST MOVE  %s\nstartup %d · active %d · recovery %d · total %d\nhitstun %d · blockstun %d · damage %d · Focus cost %d" % [
			m.name, m.startup, m.active, m.recovery, Moves.total(m), m.hitstun, m.blockstun, m.damage, m.cost]
	if me.kime_primed > 0:
		text += "\nKIME PRIMED  %d ticks" % me.kime_primed
	elif me.kime_read > 0:
		text += "\nREAD KIME  %d ticks" % me.kime_read
	text += "\n\nCOMBO  %d hits · %d damage" % _last_combo
	_readout.text = text


func _full(state: GameState, i: int) -> int:
	return maxi(bar_max[i], Sim.max_health(state, i))


func _quad(x0: float, x1: float, y: float, h: float, color: Color, skew: float, mirror: bool, width: float) -> void:
	if x1 - x0 < 0.5:
		return
	var pts := PackedVector2Array([Vector2(x0 + skew, y), Vector2(x1 + skew, y),
		Vector2(x1, y + h), Vector2(x0, y + h)])
	if mirror:
		for k in pts.size():
			pts[k].x = width - pts[k].x
	_bars.draw_colored_polygon(pts, color)


func _draw_bars() -> void:
	if _state == null:
		return
	var size := _bars.size
	var font := ThemeDB.fallback_font
	var bar := size.x * 0.5 - 120.0
	for i in 2:
		var f := _state.fighters[i]
		var m := i == 1
		var ratio := f.health / float(_full(_state, i))
		_quad(32, 40 + bar, 22, 34, Color(0.05, 0.02, 0.08, 0.85), 12, m, size.x)
		var wounded := 1.0 - Sim.max_health(_state, i) / float(_full(_state, i))
		_quad(36, 36 + bar * wounded, 26, 26, Color(0.3, 0.06, 0.1, 0.95), 9, m, size.x)
		# bars drain toward the screen edge side, away from the timer
		_quad(36 + bar * (1.0 - _ghost[i]), 36 + bar, 26, 26, Color(0.95, 0.3, 0.15), 9, m, size.x)
		var color := Color(1.0, 0.82, 0.2) if ratio > 0.3 else Color(1.0, 0.45, 0.2).lerp(Color.WHITE, 0.25 + 0.25 * sin(_time * 12.0))
		_quad(36 + bar * (1.0 - ratio), 36 + bar, 26, 26, color, 9, m, size.x)
		_quad(36 + bar * (1.0 - ratio), 36 + bar, 26, 8, Color(1, 1, 1, 0.35), 3, m, size.x)
		for k in (0 if training else _state.rounds_to_win):
			var x := 36 + bar - 18 - k * 30
			var at := Vector2(size.x - x if m else x, 74)
			_bars.draw_circle(at, 11, Color(0.05, 0.02, 0.08, 0.9))
			_bars.draw_circle(at, 7, Color(1.0, 0.55, 0.1) if f.rounds_won > k else Color(0.3, 0.27, 0.32))
		var name: String = ("P%d " % (i + 1) if hotseat else "") + (names[i].to_upper() if names[i] != "" else NAMES[f.char_id])
		var nx := 44.0 if not m else size.x - 244.0
		var align := HORIZONTAL_ALIGNMENT_LEFT if not m else HORIZONTAL_ALIGNMENT_RIGHT
		_bars.draw_string_outline(font, Vector2(nx, 86), name, align, 200, 26, 8, Color(0.05, 0.02, 0.08))
		_bars.draw_string(font, Vector2(nx, 86), name, align, 200, 26, Color.WHITE)
		# Focus: one pip per 100 (3 base, up to 5 with scrolls) in the bottom corners
		var pips: int = Sim.max_ki(_state, i) / 100
		var seg_w := 74.0
		var seg_stride := 80.0
		var kime_gold := f.kime_primed > 0 or f.kime_read > 0
		var pulse := 0.5 + 0.5 * sin(_time * 14.0)
		if kime_gold:
			_quad(26.0, 34.0 + pips * seg_stride - 6.0, size.y - 70, 32,
				Color(1.0, 0.82, 0.2, 0.35 + 0.25 * pulse), 12, m, size.x)
		for k in pips:
			var x := 30.0 + k * seg_stride
			var fill := clampf((f.ki - k * 100) / 100.0, 0.0, 1.0)
			_quad(x, x + seg_w, size.y - 66, 24, Color(0.05, 0.02, 0.08, 0.88), 10, m, size.x)
			var kc := Color(0.2, 0.6, 1.0)
			if kime_gold:
				kc = Color(1.0, 0.78, 0.2).lerp(Color(1.0, 0.97, 0.7), 0.25 + 0.35 * pulse)
			elif fill >= 1.0:
				kc = Color(0.35, 0.85, 1.0).lerp(Color.WHITE, 0.2 + 0.2 * sin(_time * 6.0 + k))
			_quad(x + 4, x + 4 + (seg_w - 8.0) * fill, size.y - 62, 16, kc, 7, m, size.x)
		var status := focus_status_info(_state, i, hotseat, pulse)
		var kx := 36.0 if not m else size.x - 336.0
		_bars.draw_string_outline(font, Vector2(kx, size.y - 74), status.text, align, 300, 18, 6, Color(0.05, 0.02, 0.08))
		_bars.draw_string(font, Vector2(kx, size.y - 74), status.text, align, 300, 18, status.color)
	if training:
		return
	var secs := str(ceili(_state.timer / 60.0))
	var c := Vector2(size.x * 0.5, 46)
	_bars.draw_circle(c, 40, Color(0.05, 0.02, 0.08, 0.9))
	_bars.draw_string(font, c + Vector2(-50, 14), secs, HORIZONTAL_ALIGNMENT_CENTER, 100, 38, Color.WHITE)
