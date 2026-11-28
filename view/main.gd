extends Node3D
## Runs the sim at a fixed 60 ticks per second, separate from rendering,
## and positions greybox fighters from sim state. Visuals never write back.

const TICK_SEC := 1.0 / Sim.TICKS_PER_SECOND
const MAX_TICKS_PER_FRAME := 4 ## avoid a spiral of death after a stall

var state: GameState
var prev_state: GameState
var ai := AIController.new()
var _accum := 0.0

@onready var _fighters: Array[Node3D] = [$Fighter0, $Fighter1]
@onready var _camera: Camera3D = $Camera3D
@onready var _debug: Label = $HUD/Debug


func _ready() -> void:
	state = GameState.create(12345)
	prev_state = state


func _process(delta: float) -> void:
	_accum += delta
	var steps := 0
	while _accum >= TICK_SEC and steps < MAX_TICKS_PER_FRAME:
		var inputs: Array[InputFrame] = [KbmInput.sample(), ai.decide(state)]
		prev_state = state
		state = Sim.step(state, inputs)
		_accum -= TICK_SEC
		steps += 1
	if steps == MAX_TICKS_PER_FRAME:
		_accum = 0.0
	_render(_accum / TICK_SEC)


func _render(alpha: float) -> void:
	for i in _fighters.size():
		var a := prev_state.fighters[i]
		var b := state.fighters[i]
		_fighters[i].position = Vector3(
			lerpf(a.pos_x, b.pos_x, alpha),
			lerpf(a.pos_y, b.pos_y, alpha),
			lerpf(a.pos_z, b.pos_z, alpha)) * 0.001
	var mid := (_fighters[0].position + _fighters[1].position) * 0.5
	_camera.look_at(mid + Vector3.UP, Vector3.UP)
	_debug.text = "tick %d  fps %d\n%s" % [state.tick, Engine.get_frames_per_second(), state.hash_hex().left(16)]
