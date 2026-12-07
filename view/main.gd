extends Node
## Game flow: title, fighter select, matches, results, pause and the Tournament Run.

const NAMES := ["Ren", "Mei", "Goro", "Sora"]
const BLURB := [
	"All-rounder\nQ Afterimage Step · 1 Focus\nR Palm Burst (hold) · 2 Focus\nF Rising Fang · 1 Focus\nSuper: Hundred Fist Rush",
	"Speed and rushdown\nQ Flicker · 1 Focus\nR Mirror Rush · 2 Focus\nF Needle Dive · 1 Focus\nSuper: Thousand Image Barrage",
	"Grappler\nQ Iron Body (armor) · 1 Focus\nR Kiai Shout · 1 Focus\nF Giant Swing (grab) · 2 Focus\nSuper: Avalanche Press",
	"Counterfighter\nQ Still Water (parry) · 1 Focus\nR Riposte · 2 Focus\nF Low Tide (launcher) · 1 Focus\nSuper: Ten Thousand Ripples",
]
## Kit names as tournament styles (addendum §06), one per entry in Moves.TECHS.
const STYLES := ["Striker", "Rushdown", "Grappler", "Counterfighter"]
const DIFFICULTY := ["Easy", "Normal", "Hard"]
const HOW_TO := """GOAL  Win 2 rounds. Empty the health bar or knock your rival out of the ring.

MOVE  WASD around your rival · tap a direction twice to dash
ATTACK  Left click or V ×3 string · Right click or B heavy
VARIANTS  W+heavy ring-out blow · S+heavy launcher (hold Space to chase) · A/D+heavy sweep
AIR  Space jump, again to double jump · Space + direction air dash · S+heavy spike
DEFEND  Hold Shift to block (late block = JUST GUARD) · Shift + direction to dodge (late dodge = PERFECT)
THROW  E beats block · W, S, A or D with E: hurl, slam, swing left or right · press E when grabbed to break free
FOCUS  Earned in combat (strikes, counter-hits, Just Guard, Perfect Dodge, parries, throw breaks) · Q R F techniques · Q+R super
KIME  Press C (1 Focus) to prime your next strike (+40% damage, Guard Shatter vs block) · free Read Kime after Perfect or Just Guard
RECOVER  Knocked off the ring? Press Space in the air to get back

Throws beat blocks. Blocks beat strikes. Strikes beat throws. Kime Strike shatters block."""
const HOTSEAT_HELP := """PLAYER 2  Arrows move · J light · K heavy · L jump · Right Shift block
P throw · U I O techniques · U+I super · M Kime"""

var _match: Match
var _sfx := Sfx.new()
var _ui := CanvasLayer.new()
var _page: Control
var _run: Tournament
var _chosen := 0
var _rival := 1
var _difficulty := 1
var _mode := "versus"
var _config := {}
var _paused := false
var _reads := [0, 0] ## personalities guessed right, guesses made (addendum experiment)
var _health_left := -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("web"):
		# HiDPI canvases are fill-rate bound: cap the 3D render width, keep the UI sharp.
		var fit := func() -> void:
			get_viewport().scaling_3d_scale = clampf(1600.0 / DisplayServer.window_get_size().x, 0.5, 1.0)
		get_window().size_changed.connect(fit)
		fit.call()
	add_child(_sfx)
	_ui.layer = 5
	add_child(_ui)
	_show_title()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ui_cancel") or _match == null or _match.config.demo:
		return
	if _paused:
		_resume()
	elif _page == null:
		_pause()


# --- matches -----------------------------------------------------------------

func _start_match(config: Dictionary) -> void:
	if _match != null:
		_match.queue_free()
	_match = Match.new()
	_match.config = config
	_match.sfx = _sfx
	_match.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_match)
	_match.finished.connect(_on_finished)


## A background AI match. With a config (tournament preview), it shows that pairing instead.
func _demo(config: Dictionary = {}) -> void:
	if config.is_empty():
		if _match != null and _match.config.demo and not _match.config.get("preview", false):
			return
		config = {"chars": [0, 1], "difficulty": 2, "seed": randi() % 100000 + 1, "demo": true}
	_start_match(config)


func _on_finished(winner: int) -> void:
	if _match.config.demo:
		_match.config.demo = false ## let _demo build a fresh one
		_demo.call_deferred()
		return
	_match.hud.visible = false
	if _mode == "run":
		_health_left = _match.state.fighters[0].health
		_run.watch(_match.watched)
		_show_guess(winner == 0)
		return
	var title := "YOU WIN" if winner == 0 else "YOU LOSE"
	if _mode == "hotseat":
		title = "PLAYER %d WINS" % (winner + 1)
	var box := _new_page(title, 0.45)
	_button(box, "Rematch", func() -> void:
		_config.seed += 1
		_play(_config))
	_button(box, "Change fighter", _show_select.bind(_mode))
	_button(box, "Main menu", _show_title)


func _play(config: Dictionary) -> void:
	_clear_page()
	_config = config
	_start_match(config)


# --- pages -------------------------------------------------------------------

func _clear_page() -> void:
	if _page != null:
		_page.queue_free()
		_page = null


func _new_page(title: String, shade: float = 0.35) -> VBoxContainer:
	_clear_page()
	_page = ColorRect.new()
	(_page as ColorRect).color = Color(0.04, 0.02, 0.09, shade)
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(_page)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	var head := Hud.label(title, 56, Color(1.0, 0.84, 0.28), 14)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	return box


func _text(box: Node, text: String, size: int = 20) -> Label:
	var l := Hud.label(text, size, Color.WHITE, 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(l)
	return l


func _button(box: Node, text: String, action: Callable, width: int = 320) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 50)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 22)
	for style: String in ["normal", "hover", "pressed", "focus"]:
		var s := StyleBoxFlat.new()
		s.bg_color = {"normal": Color(0.1, 0.06, 0.16, 0.88), "hover": Color(0.65, 0.14, 0.1, 0.95),
			"pressed": Color(0.85, 0.45, 0.1), "focus": Color(0, 0, 0, 0)}[style]
		s.border_color = Color(1.0, 0.8, 0.3)
		s.set_border_width_all(3 if style == "focus" else 1)
		s.set_corner_radius_all(6)
		s.set_content_margin_all(10)
		b.add_theme_stylebox_override(style, s)
	b.pressed.connect(func() -> void:
		_sfx.play("ui")
		action.call())
	box.add_child(b)
	if box.find_children("*", "Button", true, false).size() == 1:
		b.grab_focus.call_deferred()
	return b


func _show_title() -> void:
	get_tree().paused = false
	_paused = false
	_run = null
	_demo()
	var box := _new_page("KIME", 0.18)
	(box.get_child(0) as Label).add_theme_font_size_override("font_size", 130)
	_text(box, "one strike, total focus", 22)
	_button(box, "Tournament Run", _show_select.bind("run"))
	_button(box, "Versus", _show_select.bind("versus"))
	_button(box, "Training", _show_select.bind("training"))
	# local versus is post-beta (BETA_SCOPE); this is for the M1 feel test
	_button(box, "Hotseat test", _show_select.bind("hotseat"))
	_button(box, "How to play", _show_how_to)


func _show_how_to() -> void:
	var box := _new_page("HOW TO PLAY", 0.75)
	var l := _text(box, HOW_TO, 20)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_button(box, "Back", _show_title)


func _show_select(mode: String) -> void:
	_mode = mode
	_demo()
	var box := _new_page("CHOOSE YOUR FIGHTER", 0.62)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	for i in NAMES.size():
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 10)
		row.add_child(col)
		_button(col, ("> %s <" % NAMES[i]) if _chosen == i else NAMES[i], func() -> void:
			_chosen = i
			_rival = (i + 1) % NAMES.size()
			_show_select(mode), 290)
		_text(col, BLURB[i], 16)
		if mode == "run":
			var probe := Tournament.new(i, 1)
			_text(col, "Best run: %d of 5 wins" % probe.best(), 16)
	if mode == "versus":
		_button(box, "Rival: %s" % NAMES[_rival], func() -> void:
			_rival = (_rival + 1) % NAMES.size()
			_show_select(mode))
		_button(box, "Difficulty: %s" % DIFFICULTY[_difficulty], func() -> void:
			_difficulty = (_difficulty + 1) % 3
			_show_select(mode))
		_button(box, "FIGHT", func() -> void:
			_play({"chars": [_chosen, _rival], "difficulty": _difficulty,
				"seed": randi() % 100000 + 1, "demo": false})).grab_focus.call_deferred()
	elif mode == "training":
		_button(box, "Dummy: %s" % NAMES[_rival], func() -> void:
			_rival = (_rival + 1) % NAMES.size()
			_show_select(mode))
		_button(box, "START", func() -> void:
			_play({"chars": [_chosen, _rival], "difficulty": _difficulty,
				"seed": randi() % 100000 + 1, "demo": false, "training": true})).grab_focus.call_deferred()
	elif mode == "hotseat":
		_button(box, "Player 2: %s" % NAMES[_rival], func() -> void:
			_rival = (_rival + 1) % NAMES.size()
			_show_select(mode))
		_text(box, HOTSEAT_HELP, 16)
		_button(box, "FIGHT", func() -> void:
			_play({"chars": [_chosen, _rival], "difficulty": _difficulty,
				"seed": randi() % 100000 + 1, "demo": false, "hotseat": true})).grab_focus.call_deferred()
	else:
		_button(box, "ENTER THE TOURNAMENT", func() -> void:
			_run = Tournament.new(_chosen, randi() % 900000 + 100000)
			if _run.needs_starter():
				_show_starter()
			else:
				_show_prefight()).grab_focus.call_deferred()
	_button(box, "Back", _show_title)


func _upgrade_names(ids: Array) -> String:
	var names := ids.map(func(id: int) -> String: return Upgrades.LIST[id].name)
	return ", ".join(names) if names.size() > 0 else "none"


func _show_prefight() -> void:
	var preview := _run.match_config()
	preview.demo = true
	preview.preview = true ## you against your next rival, behind the page
	_demo(preview)
	var box := _new_page(Tournament.ROUNDS[_run.fight].to_upper(), 0.7)
	_text(box, "Fight %d of 5" % (_run.fight + 1), 24)
	if _run.fight >= Tournament.QUALIFIERS:
		_text(box, _bracket_text(), 18)
	var opp := _run.opponent
	_text(box, "%s  vs  %s" % [NAMES[_run.fighter], opp.name], 40)
	_text(box, "of the %s  ·  %s style" % [opp.title, STYLES[opp.kit]], 22).modulate = opp.palette[2].lightened(0.3)
	if _run.scouted:
		_text(box, "Scouted: fights %s" % AIController.PERSONALITY_NAMES[opp.personality], 24)
	_text(box, "Your health: %d" % _run.max_health(), 22)
	_text(box, "Rival difficulty: %s" % DIFFICULTY[Tournament.DIFFICULTY[_run.fight]])
	_text(box, "Rival scrolls: %s" % _upgrade_names(_run.opponent_taken))
	_text(box, "Your scrolls: %s" % _upgrade_names(_run.taken))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	_button(row, "FIGHT", func() -> void:
		var config := _run.match_config()
		config.demo = false
		config.title = Tournament.ROUNDS[_run.fight]
		_play(config), 240)
	_button(row, "Move lists", _show_moves, 240)
	_button(row, "Give up", _show_title, 240)


## The 8-person bracket as text: one line per stage, the player's pair first.
func _bracket_text() -> String:
	var lines: Array[String] = []
	for alive: Array in _run.stages:
		var names: Array[String] = []
		for k in range(0, alive.size(), 2):
			var pair: Array = alive.slice(k, k + 2).map(func(i: int) -> String: return _run.field[i].name)
			names.append(" v ".join(pair))
		lines.append("   |   ".join(names))
	return "\n".join(lines)


## Addendum experiment: guess the rival's personality before it is revealed.
func _show_guess(won: bool) -> void:
	if _run.scouted: ## nothing to guess
		_after_run_fight(won)
		return
	var opp := _run.opponent
	var box := _new_page("HOW DID %s FIGHT?" % opp.name.to_upper(), 0.78)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	for k in AIController.PERSONALITY_NAMES.size():
		_button(row, AIController.PERSONALITY_NAMES[k], func() -> void:
			_reads[1] += 1
			var right: bool = k == opp.personality
			if right:
				_reads[0] += 1
			var reveal := _new_page("RIGHT" if right else "WRONG", 0.78)
			_text(reveal, "%s fought %s." % [opp.name, AIController.PERSONALITY_NAMES[opp.personality]], 30)
			_text(reveal, "Rivals read so far: %d of %d" % [_reads[0], _reads[1]])
			_button(reveal, "Continue", _after_run_fight.bind(won)), 180)


## One line per technique key: name, Focus cost, and why it is there (starter, signature, learned).
func _move_lines(moves: Array, tags: Array) -> String:
	var keys := ["Q", "R", "F", "Q+R"]
	var lines: Array[String] = []
	for k in 4:
		var m := Moves.get_move(Moves.id_of(moves[k]))
		var tag: String = tags[k] if k < 3 else ""
		lines.append("%s  %s · %d Focus%s%s" % [keys[k], Match.move_name(moves[k]), m.cost / 100,
			" · ki attack" if m.ki_attack else "", "  (%s)" % tag if tag != "" else ""])
	return "\n".join(lines)


## Your moves and the rival's, side by side, with what each technique does.
## Tags say per Q, R, F slot why a technique is there; "" is the kit's own move.
func _move_columns(box: Node, mine: Array, my_tags: Array, theirs: Array, their_tags: Array, rival: String) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 40)
	box.add_child(row)
	for side in [["YOU", mine, my_tags], [rival.to_upper(), theirs, their_tags]]:
		var col := VBoxContainer.new()
		row.add_child(col)
		_text(col, side[0], 22)
		var l := _text(col, _move_lines(side[1], side[2]), 17)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var notes: Array[String] = []
		for k in 3:
			notes.append("%s: %s" % [Match.move_name(side[1][k]), Match.MOVE_INFO.get(side[1][k], ["", ""])[1]])
		var n := _text(col, "\n".join(notes), 14)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		n.custom_minimum_size.x = 520
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _show_moves() -> void:
	var opp := _run.opponent
	var box := _new_page("MOVE LISTS", 0.8)
	_move_columns(box, _run.my_moves(), _run.tags, Tournament.loadout(opp.kit, opp.techs), opp.tags, opp.name)
	_button(box, "Back", _show_prefight)


func _after_run_fight(won: bool) -> void:
	if _run.finish_fight(won, _health_left):
		_show_prep()
		return
	var champion := _run.champion()
	var box := _new_page("TOURNAMENT CHAMPION" if champion else "RUN OVER", 0.75)
	_text(box, "Fights won: %d of 5" % _run.fight, 30)
	_text(box, "Scrolls: %s" % _upgrade_names(_run.taken))
	_text(box, "Rivals read: %d of %d" % _reads)
	_text(box, "Seed %d" % _run.seed_value, 16)
	_button(box, "New run", _show_select.bind("run"))
	_button(box, "Main menu", _show_title)


## Attrition (addendum experiment): one preparation action between fights.
func _show_prep() -> void:
	var box := _new_page("BETWEEN BOUTS", 0.78)
	var full := Sim.BASE_HEALTH[_run.fighter] + Upgrades.build(_run.taken).max_health_bonus
	_text(box, "Wounds %d  ·  next fight at %d of %d health" % [_run.wounds, _run.max_health(), full], 26)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	box.add_child(row)
	for k in Tournament.PREP.size():
		var action: String = Tournament.PREP[k]
		var b := _button(row, "%s\n\n%s" % [action, Tournament.PREP_TEXT[k]], func() -> void:
			_run.prep(action)
			_show_upgrades(), 260)
		b.custom_minimum_size = Vector2(260, 160)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _show_upgrades(offers: Array[int] = []) -> void:
	if offers.is_empty():
		offers = _run.offers()
	var box := _new_page("TRAINING", 0.78)
	_text(box, "Pick a scroll%s" % (" (%d left)" % _run.picks_left if _run.picks_left > 1 else ""), 24)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	box.add_child(row)
	for id: int in offers:
		var u: Dictionary = Upgrades.LIST[id]
		var b := _button(row, "%s%s\n\n%s" % [u.name, "  (rare)" if u.rare else "", u.text], func() -> void:
			_run.taken.append(id)
			_run.picks_left -= 1
			if _run.picks_left > 0:
				_show_upgrades()
			else:
				_show_prefight(), 300)
		b.custom_minimum_size = Vector2(300, 220)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var tech := _run.technique_offer()
	if tech != "":
		row.get_child(-1).queue_free() ## a watched technique takes the third card
		var m := Moves.get_move(Moves.id_of(tech))
		var t := _button(row, "Learn: %s\n%d Focus\n\n%s\n\n(you watched a rival use it)" % [
			Match.move_name(tech), m.cost / 100, Match.MOVE_INFO[tech][1]],
			_show_learn.bind(tech, offers), 300)
		t.custom_minimum_size = Vector2(300, 220)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## Before fight 1, a fighter with no ki attack picks a starter and the key it goes on.
func _show_starter() -> void:
	var box := _new_page("CHOOSE A KI TECHNIQUE", 0.8)
	_text(box, "Your style has no ki attack. Pick one to carry through the run.", 22)
	var moves := _run.my_moves()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 30)
	box.add_child(row)
	for move: String in Tournament.STARTERS:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 10)
		row.add_child(col)
		var m := Moves.get_move(Moves.id_of(move))
		_text(col, "%s · %d Focus\n%s" % [Match.move_name(move), m.cost / 100, Match.MOVE_INFO[move][1]], 18)
		for k in 3:
			var slot := k
			_button(col, "%s over %s: %s" % [Match.move_name(move), ["Q", "R", "F"][k], Match.move_name(moves[k])],
				func() -> void:
					_run.pick_starter(move, slot)
					_show_prefight(), 420)


## Pick which of Q, R, F a learned technique replaces. The super never changes.
func _show_learn(tech: String, offers: Array[int]) -> void:
	var box := _new_page("LEARN %s" % Match.move_name(tech).to_upper(), 0.8)
	_text(box, Match.MOVE_INFO[tech][1], 22)
	_text(box, "It replaces one of your techniques for the rest of the run.", 18)
	var moves := _run.my_moves()
	for k in 3:
		var slot := k
		if not Tournament.can_learn(moves, tech, k):
			_text(box, "%s: %s stays, it is your only ki attack" % [["Q", "R", "F"][k], Match.move_name(moves[k])], 18)
			continue
		_button(box, "Replace %s: %s" % [["Q", "R", "F"][k], Match.move_name(moves[k])], func() -> void:
			if not _run.learn(tech, slot):
				return
			_run.picks_left -= 1
			if _run.picks_left > 0:
				_show_upgrades()
			else:
				_show_prefight(), 460)
	_button(box, "Back to the scrolls", _show_upgrades.bind(offers), 460)


func _pause() -> void:
	_paused = true
	get_tree().paused = true
	_match.hud.visible = false
	var box := _new_page("PAUSED", 0.6)
	_button(box, "Resume", _resume)
	if _match.config.get("training", false):
		var dummy: DummyController = _match.ai[1]
		_button(box, "Dummy: %s" % DummyController.MODE_NAMES[dummy.mode], func() -> void:
			dummy.mode = ((dummy.mode + 1) % DummyController.MODE_NAMES.size()) as DummyController.Mode
			_pause())
		_button(box, "Reset positions", func() -> void:
			_match.reset()
			_resume())
	var s := _match.state
	var rival: String = _match.config.get("names", ["", ""])[1]
	var in_run := _mode == "run" and _run != null
	_move_columns(box, Sim.techs_of(s, 0), _run.tags if in_run else ["", "", ""], Sim.techs_of(s, 1),
		_run.opponent.tags if in_run else ["", "", ""], rival if rival != "" else NAMES[s.fighters[1].char_id])
	_button(box, "Controls", _show_pause_help)
	_button(box, "Quit to menu", _show_title)


func _show_pause_help() -> void:
	var box := _new_page("CONTROLS", 0.75)
	var help := HOW_TO
	if _match.config.get("hotseat", false):
		help += "\n\n" + HOTSEAT_HELP
	var l := _text(box, help, 16)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_button(box, "Back", _pause)


func _resume() -> void:
	_paused = false
	get_tree().paused = false
	_match.hud.visible = true
	_clear_page()
