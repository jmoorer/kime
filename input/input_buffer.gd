class_name InputBuffer
extends RefCounted
## Ring buffer of the last SIZE InputFrames for one fighter, used for press
## detection, buffered inputs and double-tap dashes.

const SIZE := 8

var _frames: Array[int] = []
var _head := 0


func _init() -> void:
	_frames.resize(SIZE)
	_frames.fill(0)


func push(frame: InputFrame) -> void:
	_head = (_head + 1) % SIZE
	_frames[_head] = frame.buttons


## Buttons held `ago` ticks back (0 = newest).
func buttons_at(ago: int) -> int:
	return _frames[(_head - ago + SIZE * 2) % SIZE]


## True if `mask` went from released to pressed within the last `window` ticks.
func pressed_within(mask: int, window: int = SIZE - 1) -> bool:
	for ago in mini(window, SIZE - 1):
		if (buttons_at(ago) & mask) != 0 and (buttons_at(ago + 1) & mask) == 0:
			return true
	return false
