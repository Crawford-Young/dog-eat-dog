class_name AimVerb
extends MicroVerb

## Aim at a moving target: it slides from side to side, the press sends one shot
## straight up the stage from the pointer, and the target keeps moving until the
## shot arrives. Only across counts, so aim from anywhere up or down the stage.
##
## Params: speed (stage widths per second), width (how wide the target counts),
## travel (seconds the shot takes). Where the target starts is a roll.

## A floor under the travel time, so a zero cannot divide progress().
const MIN_TRAVEL := 0.001

var _target: BeatTimer
var _width: float
var _travel: float
## Seconds until the shot arrives; only counts down once it is rolling.
var _left: float
var _aim_x: float = 0.5
var _rolling: bool = false


func _init(params: Dictionary, rng: RandomNumberGenerator) -> void:
	_width = params.width
	_travel = maxf(params.travel, MIN_TRAVEL)
	_left = _travel
	_target = BeatTimer.new(params.speed, _width, rng.randf_range(0.0, 2.0))


## The middle of the target, across the stage.
func target_x() -> float:
	return _target.position


## Where the shot was sent; mid-stage until there is one.
func aim_x() -> float:
	return _aim_x


func is_rolling() -> bool:
	return _rolling


## How far up the stage the shot is.
func progress() -> float:
	return 1.0 - _left / _travel


func _on_press(at: Vector2) -> void:
	if _rolling:
		return
	_rolling = true
	_aim_x = at.x


func _on_tick(delta: float) -> void:
	if not _rolling:
		_target.tick(delta)
		return
	# Stops the target on the instant the shot arrives, however long the frame.
	var step := minf(delta, _left)
	_target.tick(step)
	_left -= step
	if _left <= 0.0:
		_settle(absf(_target.position - _aim_x) <= _width / 2.0)


## A shot already on its way still lands: the roll is not the player's time.
func _on_time_up() -> void:
	if _rolling:
		_on_tick(_left)
	else:
		super()
