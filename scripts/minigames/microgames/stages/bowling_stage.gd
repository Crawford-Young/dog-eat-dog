extends MicroStage

## A lane seen from above, with the team standing in for the pins. They shuffle
## from side to side; the ball sits under the pointer and rolls straight up. A
## strike clears the lane: they have all gone home.

## Kept clear on both sides, so the pins never leave the lane.
const EDGE := 0.16
const PINS_Y := 0.2
const BALL_Y := 0.86
const PIN_COUNT := 3

var _pins: Array[Control] = []
var _ball: Control


func _set_up() -> void:
	_block(Rect2(0.0, 0.0, 1.0, 1.0), Color("9aa3b5"))
	_block(Rect2(0.04, 0.0, 0.92, 1.0), Color("f0cf9b"))
	for i in 5:
		_block(Rect2(0.04 + 0.92 * (i + 1) / 6.0, 0.0, 0.003, 1.0), Color("d9b27a"))
	_block(Rect2(0.04, 0.68, 0.92, 0.008), BAD)
	for i in PIN_COUNT:
		_pins.append(_prop("pins", 84, Vector2.ZERO))
	_ball = _prop("ball", 76, Vector2.ZERO)


func to_verb(at: Vector2) -> Vector2:
	return Vector2(inverse_lerp(EDGE, 1.0 - EDGE, at.x), at.y)


func from_verb(at: Vector2) -> Vector2:
	return Vector2(lerpf(EDGE, 1.0 - EDGE, at.x), at.y)


func show_state(verb: MicroVerb, pointer: Vector2) -> void:
	var aim := verb as AimVerb
	var width: float = _spec.params.width * (1.0 - 2.0 * EDGE)
	var middle := from_verb(Vector2(aim.target_x(), 0.0)).x
	for i in PIN_COUNT:
		var across := (i + 0.5) / PIN_COUNT - 0.5
		_put(_pins[i], Vector2(middle + across * width, PINS_Y))
		_pins[i].visible = not aim.won()
	var ball_x := aim.aim_x() if aim.is_rolling() else pointer.x
	_put(_ball, Vector2(from_verb(Vector2(ball_x, 0.0)).x,
			lerpf(BALL_Y, PINS_Y, aim.progress())))
	_ball.rotation = aim.progress() * TAU
