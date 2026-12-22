class_name LessonGesture
extends RefCounted

## Tells when the player has done a lesson's input once (#29). ENTER and a left
## click close every kind, on their release. A lesson stays up until everything
## pressed under it is let go, so what closes it never acts in the game. A
## release can still reach the game alone, if its press came before the lesson.

const KINDS: Array[String] = [
	"click", "space", "steer", "type", "swipe", "nod", "circle", "glide",
]
const STEER_KEYS: Array[Key] = [KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT]
const ENTER_KEYS: Array[Key] = [KEY_ENTER, KEY_KP_ENTER]
const STROKES := 2

var _kind: String
var _swipe_pixels: float
var _circle_turns: float
var _glide_pixels: float
var _across: GestureTracker
var _up_down: GestureTracker
## How far the hand has got from where it started, so jitter adds up to nothing.
var _net := Vector2.ZERO
var _turned := 0.0
var _heading := Vector2.ZERO
## What was pressed under the lesson and is still held, by id: a physical
## keycode, or minus a mouse button's index. True for one that closes.
var _down := {}
var _done := false


func _init(
		kind: String, swipe_pixels: float, circle_turns: float, glide_pixels: float) -> void:
	_glide_pixels = glide_pixels
	_kind = kind
	_swipe_pixels = swipe_pixels
	_circle_turns = circle_turns
	_across = GestureTracker.new(GestureTracker.AXIS_X, swipe_pixels)
	_up_down = GestureTracker.new(GestureTracker.AXIS_Y, swipe_pixels)


## True on the event that leaves the input done and nothing held. Before the
## lesson's beat (`live` false) presses are only remembered, never counted, and
## motion counts from when `moves` is true. A second closing input always closes,
## in case a release was lost.
func feed(event: InputEvent, live := true, moves := true) -> bool:
	if event is InputEventMouseMotion:
		if not moves or not _move(event.relative):
			return false
		_done = true
	elif event is InputEventMouseButton:
		_hold(-event.button_index, event.pressed, live and event.button_index == MOUSE_BUTTON_LEFT)
	elif event is InputEventKey and not event.echo:
		_hold(event.physical_keycode, event.pressed, live and _is_closing_key(event))
	return _done and _down.is_empty()


## Forgets what is held, for a window that lost focus.
func let_go() -> void:
	_down.clear()


func _hold(id: int, pressed: bool, closes: bool) -> void:
	if pressed:
		_down[id] = closes
		return
	if _down.get(id, false):
		if _done:
			_down.clear()
		_done = true
	_down.erase(id)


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
	_net += relative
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
			return _net.length() >= _glide_pixels
	return false
