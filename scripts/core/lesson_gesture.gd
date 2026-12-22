class_name LessonGesture
extends RefCounted

## Tells when the player has done a lesson's input once (#29). ENTER and a left
## click close every kind. Anything pressed closes on its release, and only if
## the press was seen here, so neither half ever reaches the game underneath.

const KINDS: Array[String] = [
	"click", "space", "steer", "type", "swipe", "nod", "circle", "glide",
]
const STEER_KEYS: Array[Key] = [KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT]
const ENTER_KEYS: Array[Key] = [KEY_ENTER, KEY_KP_ENTER]
const STROKES := 2
const MOUSE := -1

var _kind: String
var _swipe_pixels: float
var _circle_turns: float
var _across: GestureTracker
var _up_down: GestureTracker
var _travelled := 0.0
var _turned := 0.0
var _heading := Vector2.ZERO
## Closing inputs now held down: physical keycodes, or MOUSE.
var _down := {}


func _init(kind: String, swipe_pixels: float, circle_turns: float) -> void:
	_kind = kind
	_swipe_pixels = swipe_pixels
	_circle_turns = circle_turns
	_across = GestureTracker.new(GestureTracker.AXIS_X, swipe_pixels)
	_up_down = GestureTracker.new(GestureTracker.AXIS_Y, swipe_pixels)


## True on the event that completes the input.
func feed(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		return _move(event.relative) and _down.is_empty()
	if event is InputEventMouseButton:
		return event.button_index == MOUSE_BUTTON_LEFT and _press(MOUSE, event.pressed)
	if event is InputEventKey and not event.echo:
		if event.pressed and not _is_closing_key(event):
			return false
		return _press(event.physical_keycode, event.pressed)
	return false


func _press(id: int, pressed: bool) -> bool:
	if pressed:
		_down[id] = true
		return false
	return _down.erase(id)


func _is_closing_key(event: InputEventKey) -> bool:
	if event.physical_keycode in ENTER_KEYS:
		return true
	match _kind:
		"space":
			return event.physical_keycode == KEY_SPACE
		"steer":
			return event.physical_keycode in STEER_KEYS
		"type":
			return event.unicode != 0
	return false


func _move(relative: Vector2) -> bool:
	_across.feed(relative)
	_up_down.feed(relative)
	_travelled += relative.length()
	# A turn sharper than a right angle is a reversal, not part of a circle.
	var turn := _heading.angle_to(relative)
	if absf(turn) < PI / 2.0:
		_turned += turn
	_heading = relative
	match _kind:
		"swipe":
			return _across.stroke_count >= STROKES
		"nod":
			return maxi(_across.stroke_count, _up_down.stroke_count) >= STROKES
		"circle":
			return absf(_turned) >= TAU * _circle_turns
		"glide":
			return _travelled >= _swipe_pixels
	return false
