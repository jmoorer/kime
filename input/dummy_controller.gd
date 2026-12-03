class_name DummyController
extends AIController
## The training dummy. Emits an InputFrame like any player; CPU falls back to the AI.

enum Mode { STAND, BLOCK, JUMP, DODGE, CPU }
const MODE_NAMES := ["Stand", "Block", "Jump", "Dodge", "CPU"]

var mode: Mode = Mode.STAND


func decide(state: GameState) -> InputFrame:
	# the sim reads presses as edges, so jump and dodge pulse their button
	var opp := state.fighters[1 - fighter_index]
	match mode:
		Mode.BLOCK:
			return InputFrame.new(I.BLOCK)
		Mode.JUMP:
			return InputFrame.new(I.JUMP if state.tick % 40 < 2 else 0)
		Mode.DODGE:
			var seen := opp.action == A.ATTACK and opp.move_tick < 2
			return InputFrame.new(I.BLOCK | (I.LEFT if seen else 0))
		Mode.CPU:
			return super.decide(state)
	return InputFrame.new()
