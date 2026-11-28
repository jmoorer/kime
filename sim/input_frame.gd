class_name InputFrame
extends RefCounted
## One tick of input for one fighter. Players and the AI both produce this;
## the sim never knows which one it came from.

const FORWARD := 1 << 0
const BACK := 1 << 1
const LEFT := 1 << 2
const RIGHT := 1 << 3
const LIGHT := 1 << 4
const HEAVY := 1 << 5
const JUMP := 1 << 6
const BLOCK := 1 << 7
const THROW := 1 << 8
const TECH_1 := 1 << 9
const TECH_2 := 1 << 10
const TECH_3 := 1 << 11
const CHARGE := 1 << 12

## Bitmask of held buttons. An int keeps the frame trivially serializable
## and cheap to send over the network later.
var buttons: int = 0


func _init(p_buttons: int = 0) -> void:
	buttons = p_buttons


func held(mask: int) -> bool:
	return (buttons & mask) != 0
