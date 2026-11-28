class_name AIController
extends RefCounted
## Produces the same InputFrame a player does (GDD §7). Reads state, never writes it.

enum Difficulty { EASY, NORMAL, HARD }
const REACTION_TICKS := { Difficulty.EASY: 24, Difficulty.NORMAL: 14, Difficulty.HARD: 8 }

var difficulty: Difficulty = Difficulty.NORMAL
var fighter_index: int = 1


func decide(state: GameState) -> InputFrame:
	# TODO(M2): utility scoring with reaction delay. Placeholder: walk toward the opponent.
	var me := state.fighters[fighter_index]
	var opp := state.fighters[1 - fighter_index]
	if absi(opp.pos_x - me.pos_x) > 1200:
		return InputFrame.new(InputFrame.FORWARD)
	return InputFrame.new()
