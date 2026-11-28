class_name Sim
extends RefCounted
## Pure gameplay step. No Node, no physics engine, no floats, no globals.
## step(state, inputs) -> new state. Called at a fixed 60 ticks per second.

const TICKS_PER_SECOND := 60
const WALK_SPEED := 70 ## mm per tick (~4.2 m/s)
const GRAVITY := 3 ## mm per tick^2
const JUMP_VELOCITY := 120 ## mm per tick; ~2.4 m apex with GRAVITY 3
const MAX_JUMPS := 2


static func step(prev: GameState, inputs: Array[InputFrame]) -> GameState:
	var s := prev.duplicate_state()
	s.tick += 1
	for i in s.fighters.size():
		var opp := s.fighters[1 - i]
		_step_fighter(s.fighters[i], opp, inputs[i])
	return s


static func _step_fighter(f: FighterState, opp: FighterState, input: InputFrame) -> void:
	# Movement is relative to the opponent (GDD §4). M1 keeps it on the X axis;
	# circle-strafe on Z comes with the lock-on camera.
	var toward := 1 if opp.pos_x >= f.pos_x else -1
	var grounded := f.pos_y <= 0

	if grounded:
		f.vel_x = 0
		f.vel_z = 0
		if input.held(InputFrame.FORWARD):
			f.vel_x += WALK_SPEED * toward
		if input.held(InputFrame.BACK):
			f.vel_x -= WALK_SPEED * toward
		if input.held(InputFrame.LEFT):
			f.vel_z -= WALK_SPEED
		if input.held(InputFrame.RIGHT):
			f.vel_z += WALK_SPEED

	# TODO(M1): edge-triggered jump via the input buffer instead of "held".
	if input.held(InputFrame.JUMP) and f.jumps_used < MAX_JUMPS and (grounded or f.vel_y <= 0):
		f.vel_y = JUMP_VELOCITY
		f.jumps_used += 1

	f.pos_x += f.vel_x
	f.pos_y += f.vel_y
	f.pos_z += f.vel_z

	if f.pos_y > 0 or f.vel_y > 0:
		f.vel_y -= GRAVITY
	if f.pos_y <= 0:
		f.pos_y = 0
		f.vel_y = 0
		f.jumps_used = 0
		f.air_dashes_used = 0
