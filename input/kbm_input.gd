class_name KbmInput
extends RefCounted
## Samples Godot's InputMap into an InputFrame. The only place gameplay touches Input.

const ACTIONS := {
	&"move_forward": InputFrame.FORWARD,
	&"move_back": InputFrame.BACK,
	&"move_left": InputFrame.LEFT,
	&"move_right": InputFrame.RIGHT,
	&"light": InputFrame.LIGHT,
	&"heavy": InputFrame.HEAVY,
	&"jump": InputFrame.JUMP,
	&"block": InputFrame.BLOCK,
	&"throw": InputFrame.THROW,
	&"tech_1": InputFrame.TECH_1,
	&"tech_2": InputFrame.TECH_2,
	&"tech_3": InputFrame.TECH_3,
	&"charge": InputFrame.CHARGE,
}


static func sample() -> InputFrame:
	var b := 0
	for action: StringName in ACTIONS:
		# just_pressed catches clicks shorter than one frame
		if Input.is_action_pressed(action) or Input.is_action_just_pressed(action):
			b |= ACTIONS[action]
	return InputFrame.new(b)
